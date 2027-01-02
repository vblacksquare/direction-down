extends Node
## The six-legged machine of core (mods/core/hex.gd): what it starts with and does without, its guns, the stomp, the leap
## onto a wall, the three turrets of the ultimate and how one is chosen, its passives, and that a client draws every turret. Exits with
## code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/hex_kit.gd

const Hex := preload("res://mods/core/hex.gd")
const SKY := Vector3(0.0, 300.0, 0.0)
const DT := 1.0 / 60.0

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
	for check: Callable in [_check_character, _check_guns, _check_stomp, _check_rotary, _check_leap, _check_rail, _check_mortar,
			_check_choice, _check_wheel, _check_armor, _check_double, _check_gun_variations, _check_deeds, _check_trapper, _check_look,
			_check_menu]:
		check.call()
		_world.enemies.clear()
		_world.projectiles.clear()
		_world.events.clear()
	print("[test] hex_kit: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_character() -> void:
	var p := _player()
	_check("no sprint, no slide, no strafe", [p.stats.sprint, p.stats.slide, p.ability_state.has("dash")], [0.0, 0.0, false])
	_check("it jumps and holds on to walls", [p.stats.jump_height > 1.0, SurfaceWalk.can(p.stats)], [true, true])
	_check("four abilities", p.ability_state.keys(), ["twin_guns", "stomp", "wall_leap", "overrun"])
	_check_near("one pace", StatBlock.compute({}, p.items).move_speed * 1.2, 6.0, 0.01)
	var other := _world._create_player(99, "Other", false, SKY)
	_world.set_character(other, "archer")
	_check("the others keep theirs", other.items.has("skill_slide") and other.items.has("skill_dash"), true)
	for id: String in p.ability_state:
		_check("%s has an icon and a text" % id, [ResourceLoader.exists("res://mods/core/icons/%s.png" % id),
			tr("ABILITY_%s_NAME" % id.to_upper()).begins_with("ABILITY_")], [true, false])
	for choice in (Content.abilities.overrun as AbilityDef).choices:
		_check("... and so has its %s" % choice.id, [HudStyle.icon("core", choice.icon) != null, tr(choice.name_key) == choice.name_key], [true, false])


func _check_guns() -> void:
	var p := _player()
	var near := _enemy(p, 10.0)
	p.mana = 10.0
	_run(p, 1.0, ["twin_guns"])
	var shots := roundi(_lost(near) / 5.0)
	_check("a burst (%d hits in a second)" % shots, shots >= 6 and shots <= 7, true)
	_check("every hit gives mana back", p.mana > 10.0 + 0.4 * shots, true)
	# On a wall it hits harder.
	_world.enemies.hp[near] = 1000.0
	_run(p, 0.3)
	var g := SurfaceWalk.fresh()
	g[SurfaceWalk.NORMAL] = Vector3.RIGHT
	p.motor.grip = g
	Combat.deal(_world, _ref(p), {"kind": "enemy", "id": near}, 100.0, "pure", 0.0, {})
	_check_near("hanging it deals a twentieth more", _lost(near), 105.0, 0.1)


func _check_stomp() -> void:
	var p := _player()
	var close := _enemy(p, 3.0)
	var far := _enemy(p, 20.0)
	_tick(p, ["stomp"])
	_check("the legs are still up", _lost(close), 0.0)
	_check("it costs its mana", float(p.stats.max_mana) - p.mana > 14.0, true)
	_run(p, WalkerRig.SLAM_AT + 0.05)
	_check("the blow", [_lost(close), _lost(far)], [30.0, 0.0])
	_check_near("stuns for a second and a half", float(_world.enemies.fx_time[close * Effects.defs().size() + Effects.index_of("stun")]), 1.5, 0.1)
	_check_near("and is back in eight", float(p.ability_state.stomp[1]), 8.0 - WalkerRig.SLAM_AT, 0.1)
	_check("no turret comes up", Hex.armed(p), "")


func _check_rotary() -> void:
	var p := _player()
	var near := _enemy(p, 10.0)
	_choose(p, 0)
	_check("the rotary turret is up at once", [Hex.armed(p), _lost(near)], ["rotary", 0.0])
	_check_near("the cooldown runs from the press", float(p.ability_state.overrun[1]), 30.0, 0.05)
	var mana := p.mana
	_run(p, 1.0, ["twin_guns"])
	_check("it does twice what the guns do (%.0f in a second)" % _lost(near), _lost(near) > 55.0 and _lost(near) < 110.0, true)
	_check("and breaks armor", Effects.stacks(_world, {"kind": "enemy", "id": near}, "armor_break") >= 4, true)
	_check("its rounds cost nothing and bring what the guns bring (%.1f)" % (p.mana - mana), p.mana - mana > 2.0, true)
	_run(p, 9.1)
	_check("it goes down again", Hex.armed(p), "")


func _check_rail() -> void:
	var p := _player()
	_choose(p, 1)
	var line: Array[int] = [_enemy(p, 8.0), _enemy(p, 14.0), _enemy(p, 25.0)]
	var aside := _enemy(p, 14.0)
	_world.enemies.pos[aside].x += 4.0
	_world.events.clear()
	_tick(p, ["twin_guns"])
	_check("through all in line, and nobody else", line.map(_lost) + [_lost(aside)], [50.0, 50.0, 50.0, 0.0])
	_check("the others see its beam", _events("shot").map(func(e: Array) -> Variant: return e[4]), ["rail_beam"])
	_run(p, 2.5, ["twin_guns"])
	_check("held, it fires once a second", _lost(line[0]), 150.0)


func _check_mortar() -> void:
	var p := _player()
	p.position = Vector3(0.0, _world.level.height_at(0.0, 0.0), 0.0)
	p.pitch = -0.25
	_choose(p, 2)
	var at := _world.zone_point(_ref(p), 45.0)
	var close := _enemy(p, 5.0)
	_world.enemies.pos[close] = at + Vector3(1.0, 0.0, 0.0)
	p.mana = 10.0
	_tick(p, ["twin_guns"])
	_check("a shell is in the air", _world.projectiles.count, 1)
	for i in 300:
		_tick(p, [])
		_world.enemies.pos[close] = at + Vector3(1.0, 0.0, 0.0)
		if _world.projectiles.count == 0:
			break
	_check("it lands where it was aimed and hurts", _lost(close), 25.0)
	_check("and does not slow", Effects.stacks(_world, {"kind": "enemy", "id": close}, "slow"), 0)
	_check("its hit brings mana (%.1f)" % p.mana, p.mana > 10.0 + 2.6, true)


## Which turret it is travels in the frame; nonsense there does nothing.
func _check_choice() -> void:
	var p := _player()
	_tick(p, ["overrun"])
	_check("without a choice it is the first", Hex.armed(p), "rotary")
	_ready_again(p)
	_choose(p, 2)
	_check("one goes down as another comes up", [Hex.armed(p), Effects.stacks(_world, _ref(p), "rotary")], ["mortar", 0])
	_ready_again(p)
	_tick(p, ["overrun"])
	_check("the index alone is the last one again", [Hex.armed(p), p.ability_state.overrun[0]], ["mortar", 0])
	_ready_again(p)
	p.end_effect(Effects.index_of("hex_mortar_up"))
	for named: Variant in [Abilities.chosen("overrun", 3), Abilities.chosen("overrun", 100000), Abilities.chosen("stomp", 0), -Abilities.CHOICE_STEP,
			Abilities.CHOICE_STEP - 1, 1 << 62, "overrun", 1.0]:
		_frame(p, [named])
	_check("no such choice, nothing used", [Hex.armed(p), p.ability_state.overrun[0], p.ability_state.stomp[0]], ["", 1, 1])
	var frame := [0, 0.0, 0.0, 0.0, 0.0, 0, [Abilities.chosen("overrun", 1)], 0]
	_check("its key is down all the same", [Abilities.held(frame, "overrun"), Abilities.held(frame, "stomp")], [true, false])


## The wheel: a short press is the last choice, held it opens and a direction points.
func _check_wheel() -> void:
	var wheel := ChoiceWheel.new()
	add_child(wheel)
	var def: AbilityDef = Content.abilities.overrun
	var icons := def.choices.map(func(c: Dictionary) -> Texture2D: return HudStyle.icon(def.mod_id, c.icon))
	_check("every turret has a picture of its own", icons.all(func(t: Texture2D) -> bool: return t != null and icons.count(t) == 1), true)
	wheel.press(def, 2)
	wheel._process(0.05)
	_check("a short press opens nothing and takes the last", [wheel.is_open(), wheel.let_go(), wheel.ability], [false, 2, ""])
	wheel.press(def, 0)
	wheel._process(ChoiceWheel.TAP)
	_check("held it opens, and the camera stands", [wheel.is_open(), Gamepad.camera_held], [true, true])
	var at := []
	for way: Vector2 in [Vector2.UP, Vector2.RIGHT, Vector2(-1.0, 0.6)]:
		wheel.point(way)
		at.append(wheel.pointed)
	_check("the three lie round it", at, [0, 1, 2])
	_check("letting go takes what is pointed at", [wheel.let_go(), wheel.is_open(), Gamepad.camera_held], [2, false, false])
	wheel.press(def, 0)
	wheel._process(ChoiceWheel.TAP)
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	wheel._input(right)
	_check("the right button puts it away", [wheel.is_open(), wheel.ability], [false, ""])
	_check("... and that press is no stomp", [wheel.was_put_away(), wheel.was_put_away()], [true, false])
	wheel.free()


func _check_armor() -> void:
	var p := _player()
	p.items["hex_overrun"] = 2
	p.recompute_stats()
	var bare: float = p.stats.armor
	_choose(p, 1)
	_run(p, 0.5)
	_check_near("a raised ultimate is armored", float(p.stats.armor) - bare, 6.0, 0.01)
	_run(p, 11.0)
	_check_near("... only as long as it is up", float(p.stats.armor) - bare, 0.0, 0.01)


## "overrun_double" of a dead star: every shot of the turret goes off again.
func _check_double() -> void:
	var p := _player()
	_world.variations.vary(p, "hex_overrun", "overrun_double")
	p.stats["crit_chance"] = 0.0
	_frame(p, [Abilities.chosen("overrun_double", 1)])
	_check("it still asks for a turret", Hex.armed(p), "rail")
	var near := _enemy(p, 10.0)
	_tick(p, ["twin_guns"])
	_check("the shot", _lost(near), 50.0)
	_run(p, 0.3)
	_check_near("... and once more, weaker", _lost(near), 50.0 * 1.45, 0.01)


## Whatever a dead star has made of the guns, the turret fires on their button.
func _check_gun_variations() -> void:
	for id: String in Content.variations("hex_guns"):
		var p := _player()
		_world.variations.vary(p, "hex_guns", id)
		p.stats["crit_chance"] = 0.0
		_choose(p, 1)
		var near := _enemy(p, 10.0)
		_tick(p, [(Content.items[id] as ItemDef).ability])
		_check("%s: the rail fires" % id, [_lost(near), _world.projectiles.count], [50.0, 0])
		_check_near("... at its own pace", float(p.ability_state[(Content.items[id] as ItemDef).ability][1]), 1.0, 0.03)
		_world.enemies.clear()


func _check_leap() -> void:
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20.0, 20.0, 1.0)
	shape.shape = box
	wall.add_child(shape)
	_world.add_child(wall)
	var p := _player()
	wall.global_position = p.position + Vector3(0.0, 0.0, -9.0)
	PhysicsServer3D.body_set_state(wall.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, wall.global_transform)
	_step(p, ["wall_leap"])
	for i in 40:
		_step(p, [])
	_check("it leaps onto the wall and stays", SurfaceWalk.normal(p.motor).is_equal_approx(Vector3.BACK), true)
	_check("another cannot follow at once", int(p.ability_state.wall_leap[0]), 0)
	p.knock(Vector3(0.0, 5.0, 5.0))
	_check("a blow throws it off", SurfaceWalk.normal(p.motor), Vector3.ZERO)
	wall.free()


## What the achievements of its own count: kills from a wall or a ceiling, and four on one rail.
func _check_deeds() -> void:
	var p := _player()
	var fact := func(id: String) -> int:
		return _fact(p, id)
	var kill := func() -> void:
		var slot := _enemy(p, 6.0)
		_world.enemies.hp[slot] = 1.0
		Combat.deal(_world, _ref(p), {"kind": "enemy", "id": slot}, 50.0, "pure", 0.0, {})
	kill.call()
	_check("a kill from the ground is not one from above", fact.call("core:hex_high_kills"), 0)
	var grip := SurfaceWalk.fresh()
	grip[SurfaceWalk.NORMAL] = Vector3.DOWN
	p.motor.grip = grip
	kill.call()
	kill.call()
	_check("from a ceiling it is", fact.call("core:hex_high_kills"), 2)
	p.motor.grip = SurfaceWalk.fresh()
	_world.enemies.clear()
	for dist: float in [8.0, 14.0, 20.0]:
		_enemy(p, dist)
	_choose(p, 1)
	_tick(p, ["twin_guns"])
	_run(p, 1.1)
	_check("a rail through three is no deed", fact.call("core:hex_rail_line"), 0)
	_enemy(p, 26.0)
	_tick(p, ["twin_guns"])
	_check("through four it is", fact.call("core:hex_rail_line"), 1)


## Its second starting kit (unlocks.gd): two leaps in a row, and each leaves a mine where it was from.
func _check_trapper() -> void:
	var p := _player()
	_world.unlocks.set_claim(p.peer_id, {"open": {"kit": ["hex_trapper"]},
		"loadout": {"hex": {"kit": "hex_trapper"}}})
	_world.set_character(p, "hex")
	p.stats["crit_chance"] = 0.0
	var near := _enemy(p, 2.0)
	_step(p, ["wall_leap"])
	_check("a second leap is ready", int(p.ability_state.wall_leap[0]), 1)
	for i in 70:
		_step(p, [])
	_check("the mine it left goes off (%.0f)" % _lost(near), _lost(near) >= 200.0, true)


## On a client: the model has its rig, every ability's play runs, the shots leave the muzzles.
func _check_look() -> void:
	var p := _player()
	p._build_visual()
	_check("a rig, and no animator", [p.rig != null, p.animator == null], [true, true])
	if p.rig == null:
		return
	_draw(p)
	_draw(p)
	for arm in Hex.ARMS:
		Effects.apply(_world, _ref(p), _ref(p), Hex.ARM_EFFECTS[arm], 10.0)
		for i in 150:  # no shot, and longer than a turret waits for the next one
			_draw(p)
		_check("the %s stays up" % arm, p.rig._shown, Hex.ARM_TURRETS[arm])
		Content.abilities.twin_guns.play.call(p)
		for i in 30:
			_draw(p)
		_check("... and fires", p.rig._shown, Hex.ARM_TURRETS[arm])
		p.end_effect(Effects.index_of(Hex.ARM_EFFECTS[arm]))
	for i in 30:
		_draw(p)
	_check("then the guns are back", p.rig._shown, "twin_guns")
	for id: String in p.ability_state:
		var def: AbilityDef = Content.abilities[id]
		if def.play.is_valid():
			def.play.call(p)
		for i in 30:
			_draw(p)
		if id != "overrun" and p.rig._turrets.has(id):
			_check("%s has its turret up" % id, p.rig._shown, id)
	var muzzle := p.muzzle(Vector3.ZERO)
	_check("shots leave the turret (%s)" % (muzzle - p.position), muzzle.distance_to(p.position + Vector3.UP * 1.4) < 1.3, true)
	p.play_hurt(30.0)
	_check_death(p)


## Dead it does not drop: it sinks slowly, short circuits jerking it, until its belly is on the ground; revived it gets up.
func _check_death(p: Player) -> void:
	for i in roundi(1.0 / DT):
		_draw(p)
	var down := [0]
	p.rig.collapsed.connect(func() -> void: down[0] += 1)
	var stood := _belly(p)
	p.alive = false
	p.motor["grounded"] = true
	var most := 0.0
	var last := stood
	for i in roundi(WalkerRig.FALL_TIME * 0.5 / DT):
		_draw(p)
		p.rig.short_out(0.5 if i % 20 == 0 else 0.0)
		most = maxf(most, last - _belly(p))
		last = _belly(p)
	_check("half way through its fall it is still up (m: %.2f of %.2f)" % [last, stood], last > stood * 0.35 and last < stood * 0.9, true)
	_check("... and has gone down without a drop (most in a frame, m: %.3f)" % most, most < 0.02, true)
	_check("... and has not come to lie", down[0], 0)
	for i in roundi((WalkerRig.FALL_TIME * 0.5 + 1.0) / DT):
		_draw(p)
	_check("dead it lies dark", [p.rig.fallen(), p.rig._light], [1.0, 0.0])
	_check("... on its belly (m over the ground: %.3f)" % _belly(p), absf(_belly(p)) < 0.06, true)
	_check("... and has come down once", down[0], 1)
	p.alive = true
	for i in roundi(2.0 / DT):
		_draw(p)
	_check("revived it stands again (m: %.2f)" % _belly(p), absf(_belly(p) - stood) < 0.05, true)


## How high the middle of its belly is over the ground it stands on.
func _belly(p: Player) -> float:
	return p.rig.on_body(Vector3(0.0, 0.6, 0.0)).y - p.position.y


## On the pedestal of the menu it stands on its feet and shows off every turret.
func _check_menu() -> void:
	var stage := MenuStage.new()
	add_child(stage)
	stage.show_model(Models.path_of("hex"), (Content.characters["hex"] as CharacterDef).rig)
	_check("it stands on the pedestal", stage.rig != null, true)
	for i in 120:
		stage._process(DT)
	var floor_at: float = stage._pivot.global_position.y
	_check("all feet on it", stage.rig.legs.all(func(l: WalkerRig.Leg) -> bool:
		return not l.planted or absf(l.at.y - floor_at) < 0.01), true)
	for shown: Array in [["cast", "rail_shot"], ["cast", "mortar_shot"], ["attack", "twin_guns"], ["heavy", "overrun"]]:
		stage.preview(shown[0], shown[1])
		for i in 20:
			stage._process(DT)
		_check("shows off %s" % shown[1], stage.rig._shown, shown[1])
	stage.preview("heavy")
	stage.show_model(Models.PLAYER)
	_check("and makes way for another", [stage.rig == null, stage.animator != null], [true, true])
	stage.free()


func _draw(p: Player) -> void:
	p.visual.global_transform = Transform3D(Basis(Vector3.UP, p.yaw), p.position)
	p._pose(DT)
	p.rig.get_node("WalkerGear")._process(DT)


func _player() -> Player:
	_peers += 1
	var p := _world._create_player(_peers, "T%d" % _peers, false, SKY + Vector3(_peers % 5 * 40.0, 0.0, 0.0))
	_world.set_character(p, "hex")
	p.recompute_stats()
	p.stats["crit_chance"] = 0.0
	p.mana = float(p.stats.max_mana)
	return p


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


## A tick of the server; the player stays where it is.
func _tick(p: Player, pressed: Array) -> void:
	var at := p.position
	_step(p, pressed)
	p.position = at
	p.velocity = Vector3.ZERO


func _step(p: Player, pressed: Array) -> void:
	_send(p, pressed.map(func(id: String) -> int: return Abilities.index_of(id)))


## The ultimate with this of its choices.
func _choose(p: Player, choice: int) -> void:
	_frame(p, [Abilities.chosen("overrun", choice)])


## A tick with these in the frame, whatever they are.
func _frame(p: Player, named: Array) -> void:
	var at := p.position
	_send(p, named)
	p.position = at
	p.velocity = Vector3.ZERO


func _ready_again(p: Player) -> void:
	p.mana = float(p.stats.max_mana)
	p.ability_state.overrun[0] = 1
	p.ability_state.overrun[1] = 0.0


func _send(p: Player, named: Array) -> void:
	p.last_received_seq += 1
	p.input_queue.append([p.last_received_seq, 0.0, 0.0, p.yaw, p.pitch, 0, named, 0])
	p.server_tick(DT)
	Hooks.emit("run.tick", {"world": _world, "delta": DT})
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
