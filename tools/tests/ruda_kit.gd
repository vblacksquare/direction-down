extends Node
## The mage of core (mods/core/ruda.gd): what she starts with and does without, her flight, the fire round
## her, the beam of blood that runs on mana, defilement, the mana its victims leave, the sea of blood where one fire lights
## all, and that a client draws her in the air. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/ruda_kit.gd

const SKY := Vector3(0.0, 300.0, 0.0)
const DT := 1.0 / 60.0
const Ruda := preload("res://mods/core/ruda.gd")
const RudaFx := preload("res://mods/core/ruda_fx.gd")

var _world: World
var _frames := 0
var _failed := 0
var _peers := 1


func _ready() -> void:
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.ready_peers[1] = true  # events are only kept for someone


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	for check: Callable in [_check_character, _check_flight, _check_ceiling, _check_fire, _check_beam, _check_beam_grows,
			_check_beam_repeats, _check_defilement, _check_hoard, _check_field, _check_sea, _check_pyre,
			_check_thirst, _check_look]:
		check.call()
		_world.enemies.clear()
		_world.projectiles.clear()
		_world.events.clear()
	print("[test] ruda_kit: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_character() -> void:
	_check("the base game has no problems", Mods.problems, [])
	var p := _player()
	_check("no sprint, no slide, no strafe", [p.stats.sprint, p.stats.slide, p.ability_state.has("dash")], [0.0, 0.0, false])
	_check("she flies", PlayerMotor.flies(p.stats), true)
	_check("three abilities", p.ability_state.keys(), ["artery", "ignition", "blood_sea"])
	_check("the beam on the left button, the fire on the right", [Content.abilities.artery.bind, Content.abilities.ignition.bind],
		["mouse_left", "mouse_right"])
	for id: String in p.ability_state:
		_check("%s has an icon and a text" % id, [ResourceLoader.exists("res://mods/core/icons/%s.png" % id),
			tr("ABILITY_%s_NAME" % id.to_upper()).begins_with("ABILITY_")], [true, false])
	for id: String in p.items:
		if Content.items[id].pack == "innate" and id.begins_with("ruda_"):
			_check("%s has an icon" % id, ResourceLoader.exists("res://mods/core/icons/%s.png" % id), true)
	var other := _world._create_player(99, "Other", false, SKY)
	_world.set_character(other, "archer")
	_check("the others do not fly", PlayerMotor.flies(other.stats), false)


## Over a floor of its own: up while the jump key is held, still without keys, down with crouch, and never crouched.
func _check_flight() -> void:
	var p := _player()
	var floor_at := p.position.y - 3.0
	var ground := _floor(p, floor_at)
	_steps(p, 0.5, 0)
	var at := p.position.y
	_steps(p, 1.0, 0)
	_check_near("she hangs where she is", p.position.y - at, 0.0, 0.02)
	_steps(p, 1.0, NetConst.BTN_JUMP_HELD)
	var risen := p.position.y - at
	_check("the jump key takes her up (%.1f m)" % risen, risen > 5.4 and risen < 7.4, true)
	_steps(p, 6.0, NetConst.BTN_JUMP_HELD)
	var top := p.position.y - floor_at
	_check_near("to the ceiling and no higher", top, float(Ruda.BODY.flight_ceiling), 0.6)
	var from := p.position
	_steps(p, 1.0, 0, 1.0)
	var pace := Vector2(p.position.x - from.x, p.position.z - from.z).length()
	_check("she moves in the air as on the ground (%.1f m)" % pace, pace > float(p.stats.move_speed) * 0.8, true)
	p.position = Vector3(from.x, p.position.y, from.z)
	_steps(p, 1.0, NetConst.BTN_CROUCH)
	_check("crouch takes her down", from.y - p.position.y > 6.0, true)
	_steps(p, 4.0, NetConst.BTN_CROUCH)
	_check("onto the ground, and not crouched there", [bool(p.motor.grounded), bool(p.motor.crouching)], [true, false])
	_steps(p, 1.0, NetConst.BTN_JUMP | NetConst.BTN_JUMP_HELD)
	_check("and off it again", p.position.y - floor_at > 3.0, true)
	_steps(p, 0.5, 0)
	at = p.position.y
	Effects.apply(_world, _ref(p), _ref(p), "stun", 0.5, 1.0, 1, "test")
	_steps(p, 0.4, NetConst.BTN_JUMP_HELD)
	_check("a stun drops her", p.position.y < at - 0.3, true)
	ground.free()


func _check_ceiling() -> void:
	var p := _player()
	var at := p.position.y
	_steps(p, 2.0, NetConst.BTN_JUMP_HELD)
	_check("over nothing at all she sinks", p.position.y < at - 2.0, true)
	var layout := _world.level.layout
	var top := -INF
	var half := int(layout.map_half())
	for x in range(-half, half + 1):
		for z in range(-half, half + 1):
			top = maxf(top, layout.terrain_at(x, z))
	_check_near("the highest land of the map is known (%.1f m)" % top, layout.land_top, top, 0.01)
	# Over the arrival, then over a tower there: a building does not raise it.
	for tower: float in [0.0, 30.0]:
		p.position = Vector3(0.0, top + float(Ruda.BODY.flight_ceiling) - 3.0, 0.0)
		p.velocity = Vector3.ZERO
		var block := _floor(p, top + tower) if tower > 0.0 else null
		_steps(p, 4.0, NetConst.BTN_JUMP_HELD)
		_check_near("she rises to 36 m over the highest land, with %.0f m of building under her" % tower,
			p.position.y - top, float(Ruda.BODY.flight_ceiling), 0.6)
		if block:
			block.free()


func _check_fire() -> void:
	var p := _grounded(6.0)
	var bodies: Array[int] = [_enemy(p, 4.0), _enemy(p, 9.0), _enemy(p, 14.0)]
	for i in bodies:
		_world.enemies.pos[i].y = _world.level.height_at(p.position.x, p.position.z)
	var mana := p.mana
	_tick(p, ["ignition"])
	_check("the fire takes a moment, and no mana", [_lost(bodies[0]), p.mana >= mana], [0.0, true])
	_run(p, Ruda.FIRE_AT + 0.2)
	_check("it runs outward: first those who are near", bodies.map(func(i: int) -> bool: return _lost(i) > 5.0), [true, false, false])
	_run(p, RudaFx.front_time(Ruda.FIRE_RADIUS) - 0.1)
	_check("from the air it reaches all round her, no farther", bodies.map(func(i: int) -> bool: return _lost(i) > 5.0),
		[true, true, false])
	_check("little damage (%.1f)" % _lost(bodies[0]), _lost(bodies[0]) < 25.0, true)
	_check("they burn", bodies.map(func(i: int) -> int: return _stacks(i, "burn")), [Ruda.FIRE_BURN, Ruda.FIRE_BURN, 0])
	var held := _lost(bodies[0])
	_run(p, 1.0, ["ignition"])
	_check("held, it waits for its cooldown", _lost(bodies[0]) - held < Ruda.FIRE_DAMAGE, true)
	var before := _lost(bodies[0])
	_run(p, Ruda.FIRE_COOLDOWN - 0.5, ["ignition"])
	_check("and comes again", _lost(bodies[0]) >= before + Ruda.FIRE_DAMAGE, true)


func _check_beam() -> void:
	var p := _player()
	p.stats["mana_regen"] = 0.0
	var slot := _enemy(p, 12.0)
	_world.enemies.hp[slot] = 100000.0
	var mana := p.mana
	_hold(p, 2.0)
	var dealt := 100000.0 - _world.enemies.hp[slot]
	var spent := mana - p.mana
	var pulses := roundf(spent / (Ruda.BEAM_MANA * Ruda.BEAM_PULSE))
	_check("it runs without a pause (%d pulses in 2 s)" % pulses, pulses >= 20 and pulses <= 21, true)
	# Defilement makes it stronger by a tenth from its second pulse, by two from the second stack on.
	var each := (Ruda.BEAM_DAMAGE + float(p.stats.max_mana) * Ruda.BEAM_SHARE / 100.0) * Ruda.BEAM_PULSE
	var resist := 1.0 - float(_world.enemies.stats[slot].get("magic_resist", 0.0)) / 100.0
	var least := each * resist * pulses
	_check("50 and a fifth of her mana a second (%.0f of %.0f to %.0f)" % [dealt, least, least * 1.25],
		dealt > least and dealt < least * 1.25, true)
	_check("the others see it", _events("beam").size() > 10, true)
	_hold(p, 20.0)
	_check("it ends with the mana (%.2f left)" % p.mana, p.mana < Ruda.BEAM_MANA * Ruda.BEAM_PULSE, true)
	var hp: float = _world.enemies.hp[slot]
	_hold(p, 0.5)
	_check("and hurts nobody then", _world.enemies.hp[slot], hp)


## More mana, more damage: exactly a fifth of it a second.
func _check_beam_grows() -> void:
	var p := _player()
	var w: WeaponDef = Content.abilities["artery"].weapon
	var before := w.damage_of(p.stats)
	_world.give_item(p, "ruda_hoarded", 100)
	_check_near("a hundred mana more is 20 a second more", (w.damage_of(p.stats) - before) / w.interval, 20.0, 0.01)
	_check("the text says both", " ".join(Describe.weapon_parts(Content.abilities["artery"], 1)).contains("50 + 20%"), true)


## The card "spare_round" is about the left button's attack, now her beam: a second, weaker pulse after each, free.
func _check_beam_repeats() -> void:
	var dealt: Array[float] = []
	var spent: Array[float] = []
	for cards in [0, 1]:
		var p := _player()
		if cards > 0:
			_world.give_item(p, "spare_round", cards)
		p.stats["mana_regen"] = 0.0
		var slot := _enemy(p, 12.0)
		_world.enemies.hp[slot] = 100000.0
		var mana := p.mana
		_hold(p, 1.5)
		_run(p, 0.2)
		dealt.append(100000.0 - _world.enemies.hp[slot])
		spent.append(mana - p.mana)
		_check("... defiles no faster", _stacks(slot, "defiled"), 1)
		_world.enemies.clear()
	_check_near("a spare round adds 40%% to the beam (%.0f to %.0f)" % dealt, dealt[1] / dealt[0], 1.0 + Abilities.REPEAT_SHARE, 0.05)
	_check_near("... for the same mana", spent[1], spent[0], 0.01)


func _check_defilement() -> void:
	var p := _player()
	var slot := _enemy(p, 12.0)
	_world.enemies.hp[slot] = 100000.0
	_hold(p, 0.3)
	_check("her blood defiles", _stacks(slot, "defiled"), 1)
	_hold(p, 1.5)
	_check("not faster than every 2 s", _stacks(slot, "defiled"), 1)
	_hold(p, 0.5)
	_check("the second stack", _stacks(slot, "defiled"), 2)
	var body := {"kind": "enemy", "id": slot}
	var blow := func(type: String) -> float:
		_world.enemies.hp[slot] = 1000.0
		Combat.deal(_world, _ref(p), body, 100.0, type, 0.0, {})
		return _lost(slot)
	var magic: float = blow.call("magical")
	var steel: float = blow.call("physical")
	_clean(slot)
	_check_near("two stacks: a fifth more from magic", magic - float(blow.call("magical")), 20.0, 0.1)
	_check_near("and nothing from steel", steel, blow.call("physical"), 0.01)
	var pace := _world.enemies.fx_speed[slot]
	Effects.apply(_world, _ref(p), body, "defiled", -1.0, 1.0, 2, "test")
	_check_near("and it slows", pace - _world.enemies.fx_speed[slot], 2.0 * Ruda.DEFILED_SLOW / 100.0, 0.02)
	var other := _player()
	other.items.erase("ruda_defilement")
	var clean := _enemy(other, 10.0)
	Combat.deal(_world, _ref(other), {"kind": "enemy", "id": clean}, 10.0, "blood", 0.0, {})
	_check("without the passive blood is only blood", _stacks(clean, "defiled"), 0)


func _check_hoard() -> void:
	var p := _player()
	var before: float = p.stats.max_mana
	# What it bears as it dies, and what kills it: both effects count, the blow that kills brings its own.
	for how: Array in [[["defiled"], "burn"], [["defiled"], "touch"], [["burn"], "beam"], [["defiled", "burn"], "steel"],
			[["defiled"], "steel"], [["defiled"], "beam"], [["burn"], "steel"], [["burn"], "touch"], [[], "burn"], [[], "beam"]]:
		var slot := _enemy(p, 8.0)
		var body := {"kind": "enemy", "id": slot}
		_world.enemies.hp[slot] = 1.0
		for effect: String in how[0]:
			Effects.apply(_world, _ref(p), body, effect, -1.0, 1.0, 1, "test")
		var tags: Dictionary = {"burn": {"effect": "burn"}, "touch": {"source": "ruda_fire"}, "beam": {"source": "artery"},
			"steel": {}}[how[1]]
		Combat.deal(_world, _ref(p), body, 50.0, "blood" if how[1] == "beam" else "magical", 0.0, tags)
		_check("%s kills" % how[1], _world.enemies.alive[slot], 0)
	_run(p, Ruda.HOARD_EVERY + 0.1)
	# One for each.
	_check("four of the ten died with both", [int(p.items.get("ruda_hoarded", 0)), p.stats.max_mana - before], [4, 4.0])
	_check("it is seen flying to her", _drawn("ruda_hoard").size(), 4)
	_check("and she is told how much", _drawn("ruda_hoarded").map(func(e: Array) -> float: return e[3].mana), [4.0])
	_world.give_item(p, "ruda_hoard", 4)  # one and a half a kill
	_check("her icon counts them", Content.items["ruda_hoard"].counts, "ruda_hoarded")
	# Burning itself, not only the tags of it.
	var slot := _enemy(p, 8.0)
	var body := {"kind": "enemy", "id": slot}
	Effects.apply(_world, _ref(p), body, "defiled", -1.0, 1.0, 1, "test")
	Effects.apply(_world, _ref(p), body, "burn", -1.0, 1.0, 5, "test")
	_world.enemies.hp[slot] = 1.0
	for i in 90:
		if _world.enemies.alive[slot] == 1:
			_world.enemies._step_effects(slot, DT)
	_check("it burns to death", _world.enemies.alive[slot], 0)
	_run(p, Ruda.HOARD_EVERY + 0.1)
	_check("and that counts too, the half of it kept for the next", int(p.items.get("ruda_hoarded", 0)), 5)
	slot = _enemy(p, 8.0)
	Effects.apply(_world, _ref(p), {"kind": "enemy", "id": slot}, "defiled", -1.0, 1.0, 1, "test")
	_world.enemies.hp[slot] = 1.0
	Combat.deal(_world, _ref(p), {"kind": "enemy", "id": slot}, 50.0, "magical", 0.0, {"source": "ruda_fire"})
	_run(p, Ruda.HOARD_EVERY + 0.1)
	_check("... and given with it", int(p.items.get("ruda_hoarded", 0)), 7)
	_check("... and is counted for the achievement of the run", _fact(p, "core:ruda_hoard"), 7)


## Her field: an enemy's shot takes twice as long in it and keeps its path, her own do not mind it, and the hoard widens it.
func _check_field() -> void:
	var p := _player()
	_check_near("the field is there from the start", p.stats.shot_field, Ruda.FIELD, 0.001)
	_check("no number of the hoard on its icon", Content.items["ruda_field"].counts, "")
	_world.give_item(p, "ruda_hoarded", 50)
	_check_near("fifty mana hoarded: half a metre more", p.stats.shot_field, Ruda.FIELD + 0.5, 0.001)
	_world.give_item(p, "ruda_hoarded", 5000)
	_check_near("... and it has an end", p.stats.shot_field, 15.0, 0.001)
	_world.take_item(p, "ruda_hoarded", 5050)
	_check_near("... and goes with the hoard", p.stats.shot_field, Ruda.FIELD, 0.001)
	for other: Player in _world.players.values():
		other.alive = other == p  # the heroes of the other checks have fields of their own
	var foe := {"kind": "enemy", "id": _enemy(p, 30.0)}
	var from := p.middle() + Vector3(0.0, 0.0, -20.0)
	var took := func(field: float, shooter: Dictionary, velocity: Vector3) -> Array:
		_world.projectiles.clear()
		_world.events.clear()
		p.stats["shot_field"] = field
		p.hp = p.stats.max_health
		var hp := p.hp
		_world.projectiles.spawn("arrow", shooter, from, velocity, 5.0)
		var paces: Array = []
		for i in 240:
			_world.projectiles.step(DT)
			for e in _events("ppace"):
				paces.append(e[2])
			_world.events.clear()
			if _world.projectiles.count == 0 or p.hp < hp:
				return [i * DT, p.hp < hp, paces]
		return [INF, false, paces]
	var aim := ProjectileMotion.aim(from, p.middle(), 18.0, Content.projectiles.arrow.gravity * Dials.of("gravity"))
	var plain: Array = took.call(0.0, foe, aim)
	var slowed: Array = took.call(Ruda.FIELD, foe, aim)
	_check("without a field the shot hits", [plain[1], plain[2]], [true, []])
	_check("in the field it does too: its path is the same", [slowed[1], slowed[2]], [true, [0.5]])
	_check_near("... half a second later", slowed[0] - plain[0], (Ruda.FIELD - 0.5) / 18.0, 0.08)
	var whole := float(p.stats.max_health) - p.hp
	p.stats["shot_field_less"] = Ruda.LESS_END
	took.call(Ruda.FIELD, foe, aim)
	_check_near("a field that weakens shots: it deals that much less", float(p.stats.max_health) - p.hp, whole * (1.0 - Ruda.LESS_END / 100.0), 0.05)
	p.stats["shot_field_less"] = 0.0
	var past: Array = took.call(Ruda.FIELD, foe, aim + Vector3(8.0, 0.0, 0.0))
	_check("one that flies past is let go again", past[2], [0.5, 1.0])
	_check("her side's shots are not slowed", took.call(Ruda.FIELD, _ref(p), aim)[2], [])


func _check_sea() -> void:
	var p := _grounded(3.0)
	var bodies: Array[int] = [_enemy(p, 4.0), _enemy(p, 12.0), _enemy(p, 17.0), _enemy(p, 30.0)]
	for i in bodies:
		_world.enemies.pos[i].y = _world.level.height_at(p.position.x, p.position.z)
	var light := func(i: int) -> void:
		Effects.apply(_world, _ref(p), {"kind": "enemy", "id": i}, "burn", -1.0, 1.0, 1, "test")
	var burning := func() -> Array: return bodies.map(func(i: int) -> int: return _stacks(i, "burn"))
	light.call(bodies[0])
	_run(p, 0.1)
	_check("on dry ground a fire is one fire", burning.call(), [1, 0, 0, 0])
	_tick(p, ["blood_sea"])
	_run(p, Ruda.BURST_AT + 0.05)
	_check("the sea is seen", _drawn("ruda_sea").size(), 1)
	_check("it hurts nobody by itself", bodies.map(_lost), [0.0, 0.0, 0.0, 0.0])
	light.call(bodies[0])
	_run(p, 0.2)
	_check("in blood it runs on, not all at once", burning.call(), [2, 0, 0, 0])
	var runs := RudaFx.front_time(Ruda.SEA_RADIUS) + 0.05
	_run(p, runs)
	_check("to all the others", burning.call(), [2, Ruda.SEA_BURN, Ruda.SEA_BURN, 0])
	light.call(bodies[3])
	_run(p, runs)
	_check("a fire outside of it does not", burning.call(), [2, Ruda.SEA_BURN, Ruda.SEA_BURN, 1])
	_run(p, Ruda.SEA_WAVE)
	for i in bodies.slice(0, 3):
		_clean(i)
	_tick(p, ["ignition"])
	_run(p, Ruda.FIRE_AT + runs + 0.3)
	# Two of them stand in the circle of fire... of 10 m: one; the others get what runs over the blood.
	_check("her own fire lights them all, once", burning.call(), [Ruda.FIRE_BURN, Ruda.SEA_BURN, Ruda.SEA_BURN, 1])
	_check("a wave of fire is seen", _drawn("ruda_wave").is_empty(), false)
	_run(p, Ruda.SEA_TIME)
	for i in bodies:
		_clean(i)
	light.call(bodies[1])
	_run(p, runs)
	_check("it drains away", _stacks(bodies[2], "burn"), 0)


## The deed of the sea: one fire that lights a dozen at once. Eleven are one short of it.
func _check_pyre() -> void:
	for crowd: int in [Ruda.PYRE - 1, Ruda.PYRE]:
		_world.enemies.clear()
		var p := _grounded(3.0)
		var bodies: Array[int] = []
		for i in crowd:
			var slot := _enemy(p, 3.0 + i)
			_world.enemies.pos[slot].y = _world.level.height_at(p.position.x, p.position.z)
			bodies.append(slot)
		_tick(p, ["blood_sea"])
		_run(p, Ruda.BURST_AT + 0.05)
		Effects.apply(_world, _ref(p), {"kind": "enemy", "id": bodies[0]}, "burn", -1.0, 1.0, 1, "test")
		_run(p, RudaFx.front_time(Ruda.SEA_RADIUS) + 0.1)
		_check("%d burn" % crowd, bodies.filter(func(i: int) -> bool: return _stacks(i, "burn") > 0).size(), crowd)
		_check("... a deed from %d on" % Ruda.PYRE,
			_fact(p, "core:ruda_pyre") > 0, crowd >= Ruda.PYRE)
		_run(p, Ruda.SEA_TIME)


## Her second starting kit (unlocks.gd): no mana from the dead, her fire feeds her health.
func _check_thirst() -> void:
	var p := _grounded(3.0)
	_world.unlocks.set_claim(p.peer_id, {"open": {"kit": ["ruda_thirst"]},
		"loadout": {"ruda": {"kit": "ruda_thirst"}}})
	_world.set_character(p, "ruda")
	p.stats["crit_chance"] = 0.0
	# What a second and a bit gives back by itself, to tell it from what the fire does.
	p.hp = 40.0
	_run(p, Ruda.FIRE_AT + 1.0)
	var rest := p.hp - 40.0
	p.hp = 40.0
	var near := _enemy(p, 4.0)
	_world.enemies.pos[near].y = _world.level.height_at(p.position.x, p.position.z)
	_tick(p, ["ignition"])
	_run(p, Ruda.FIRE_AT + 1.0)
	_check("the fire burns (%.0f)" % _lost(near), _lost(near) >= Ruda.FIRE_DAMAGE, true)
	_check("... and gives her health back (%.1f over %.1f)" % [p.hp - 40.0, rest], p.hp - 40.0 > rest + 0.5, true)


## On a client: her own model and clips, in the air she flies, and every ability's play runs.
func _check_look() -> void:
	var p := _player()
	p._build_visual()
	_check("an animator", p.animator != null, true)
	if p.animator == null:
		return
	p.motor.grounded = false
	_draw(p, 30, 0.0)
	_check("still in the air she hovers", String(p.animator.player.current_animation), "hover")
	_draw(p, 40, 7.0)
	_check("on her way she flies", String(p.animator.player.current_animation), "fly")
	for id: String in p.ability_state:
		p.animator._over.stop()
		var def: AbilityDef = Content.abilities[id]
		def.play.call(p)
		_draw(p, 30, 0.0)
	for formed: float in [0.0, 0.5, 1.0]:
		Models.set_formed(p.visual, formed)
	p.play_hurt(30.0)
	_draw(p, 10, 0.0)


	var parent := Node3D.new()
	add_child(parent)
	for id: String in ["ruda_gather", "ruda_wave", "ruda_sea", "ruda_beam", "ruda_wake", "ruda_lift", "ruda_hoard"]:
		var drawn: Node = Fx.play(id, parent, {"position": p.position, "radius": 10.0, "duration": 4.0, "player": p, "color": Color.RED})
		_check("%s is drawn" % id, drawn != null, true)
	parent.free()


func _draw(p: Player, frames: int, speed: float) -> void:
	for i in frames:
		p.position.z -= speed * DT
		p.visual.global_transform = Transform3D(Basis(Vector3.UP, p.yaw), p.position)
		p._pose(DT)
		p.animator.player.advance(DT)


func _floor(p: Player, height: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 1.0, 60.0)
	shape.shape = box
	body.add_child(shape)
	_world.add_child(body)
	body.global_position = Vector3(p.position.x, height - 0.5, p.position.z)
	PhysicsServer3D.body_set_state(body.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, body.global_transform)
	return body


func _player() -> Player:
	_peers += 1
	var p := _world._create_player(_peers, "T%d" % _peers, false, SKY + Vector3(_peers % 5 * 40.0, 0.0, 0.0))
	_world.set_character(p, "ruda")
	p.recompute_stats()
	p.stats["crit_chance"] = 0.0
	p.mana = float(p.stats.max_mana)
	return p


## A player who hovers over the ground of the level.
func _grounded(height: float) -> Player:
	var p := _player()
	p.position = Vector3(0.0, _world.level.height_at(0.0, 0.0) + height, 0.0)
	return p


## The beam held, aimed level.
func _hold(p: Player, seconds: float) -> void:
	_run(p, seconds, ["artery"])


## The effects of this name the server has told the clients to draw.
func _drawn(id: String) -> Array:
	return _events("vfx").filter(func(e: Array) -> bool: return e[1] == id)


func _clean(slot: int) -> void:
	_world.enemies._clear_effects(slot)
	_world.enemies._refresh_effects(slot)


func _stacks(slot: int, effect: String) -> int:
	return Effects.stacks(_world, {"kind": "enemy", "id": slot}, effect)


## What the run has counted for the player's profile.
func _fact(p: Player, id: String) -> int:
	_world.stats.tick(DT)  # it has played
	return int(_world.stats.record_for(p.peer_id, false, false).facts.get(id, 0))


func _ref(p: Player) -> Dictionary:
	return {"kind": "player", "id": p.peer_id}


func _enemy(p: Player, dist: float) -> int:
	var slot := _world.enemies.spawn("spider", p.position, {}, 100.0)
	_world.enemies.hp[slot] = 1000.0
	_world.enemies.pos[slot] = p.eye() + Vector3(0.0, -0.35, -dist)
	_world.enemies.vel[slot] = Vector3.ZERO
	return slot


func _lost(slot: int) -> float:
	return snappedf(1000.0 - _world.enemies.hp[slot], 0.01)


func _events(kind: String) -> Array:
	return _world.events.filter(func(e: Array) -> bool: return e[0] == kind)


func _steps(p: Player, seconds: float, buttons: int, ahead := 0.0) -> void:
	for i in roundi(seconds / DT):
		_step(p, [], buttons, ahead)


## A tick of the server; the player stays where she is.
func _tick(p: Player, pressed: Array) -> void:
	var at := p.position
	_step(p, pressed)
	p.position = at
	p.velocity = Vector3.ZERO


func _step(p: Player, pressed: Array, buttons := 0, ahead := 0.0) -> void:
	p.last_received_seq += 1
	p.input_queue.append([p.last_received_seq, 0.0, -ahead, p.yaw, p.pitch, buttons,
		pressed.map(func(id: String) -> int: return Abilities.index_of(id)), 0])
	p.server_tick(DT)
	p.stats["crit_chance"] = 0.0
	_world._run_delayed(DT)
	_world.run_time += DT
	_world.tick += 1
	if _world.tick % 2 == 0:
		_world.projectiles.step(DT * 2.0)


func _run(p: Player, seconds: float, pressed: Array = []) -> void:
	for i in roundi(seconds / DT):
		_tick(p, pressed)


func _check_near(what: String, got: float, want: float, margin: float) -> void:
	_check("%s (%.3f)" % [what, got], absf(got - want) <= margin, true)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
