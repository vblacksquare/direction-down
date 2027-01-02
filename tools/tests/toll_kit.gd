extends Node
## Toll of core (mods/core/toll.gd): what he starts with, the three blows of his combo and when the wide one
## comes, the chain that takes him to anybody and holds him there, the run that makes a ghost of him, the debt he strikes
## back, and the duel nobody else gets into. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/toll_kit.gd

const SKY := Vector3(0.0, 300.0, 0.0)
const DT := 1.0 / 60.0
const HP := 100000.0
## The time _blow() takes: a cut has landed by then.
const BLOW := 0.6
const Toll := preload("res://mods/core/toll.gd")

var _world: World
var _frames := 0
var _failed := 0
var _peers := 1


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Net.args["settings"] = "user://toll_kit.cfg"
	Settings.load_file()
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
	for check: Callable in [_check_character, _check_combo, _check_miss, _check_reach, _check_unsafe, _check_flight, _check_hang,
			_check_chain_kill, _check_chain_ends,
			_check_ghost, _check_ghost_jump, _check_ghost_blow, _check_ghost_ends, _check_rest, _check_debt, _check_debt_ends, _check_duel, _check_fence, _check_duel_lost, _check_tally, _check_levels]:
		check.call()
		_world.enemies.clear()
		_world.events.clear()
		_world._delayed.clear()
		for p: Player in _world.players.values():
			p.alive = false
	print("[test] toll_kit: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_character() -> void:
	_check("the base game has no problems", Mods.problems, [])
	var def: CharacterDef = Content.characters.toll
	_check("he can be picked", def.selectable, true)
	var p := _player()
	_check("he runs and jumps, and neither slides nor dashes", [p.stats.sprint > 0.0, p.items.has("skill_jump"), p.stats.slide, p.ability_state.has("dash")],
		[true, true, 0.0, false])
	_check("three abilities on their keys", p.ability_state.keys().map(func(id: String) -> String: return Content.abilities[id].bind),
		["mouse_left", "mouse_right", "F"])
	for id: String in ["toll_blade", "toll_chain", "toll_run", "toll_debt", "toll_levy", "toll_duel"]:
		_check("%s has an icon and texts" % id, [HudStyle.icon("core", id) != null, tr("ITEM_%s_DESC" % id.to_upper()).begins_with("ITEM_")], [true, false])
		_check("... with every number in its place", Describe.item_text(Content.items[id], 1).contains("{"), false)
	for clip: String in Toll.CLIPS:
		_check("%s is a movement he has" % clip, _has_clip(Content.animations[clip].clip), true)
	_check("the duel is his special: last on the bar", (Content.abilities["toll_duel"] as AbilityDef).special, true)
	var power := 0.0
	for id: String in p.items:
		power += Content.items[id].power * p.items[id]
	print("[test] toll_kit: his power is %.1f with the advance, %.1f without" % [power + def.power, power + def.power + Toll.MELEE_ADVANCE])


func _check_combo() -> void:
	var p := _player()
	var slot := _enemy(p, 3.0)
	var dealt: Array[float] = []
	var at: Array[float] = []
	var hp := HP
	var steps := 0
	while dealt.size() < 7 and steps < 1200:
		_tick(p, ["toll_blade"])
		steps += 1
		if _world.enemies.hp[slot] < hp:
			dealt.append(snappedf((hp - _world.enemies.hp[slot]) / _armor(slot), 0.1))
			at.append(steps * DT)
			hp = _world.enemies.hp[slot]
	_check("two cuts and the wide blow, over and over", dealt, [55.0, 55.0, 92.0, 55.0, 55.0, 92.0, 55.0] as Array[float])
	if at.size() == 7:
		_check_near("a round takes 3.2 s", at[3] - at[0], 3.2, 0.08)


func _check_miss() -> void:
	var p := _player()
	var seen: Array[int] = []
	for i in roundi(4.0 / DT):
		_tick(p, ["toll_blade"])
		if seen.is_empty() or seen[-1] != int(p.motor.combo):
			seen.append(int(p.motor.combo))
	_check("at the air only the two cuts come", seen.has(Toll.Blow.WIDE), false)
	_check("... one after the other", seen.slice(0, 3), [0, 1, 0] as Array[int])
	_check("... and never make him safe", p.motor.invuln_time, 0.0)
	var slot := _enemy(p, 3.0)
	_run(p, 2.5)
	_run(p, 0.5, ["toll_blade"])
	_run(p, 3.0)
	_check("a lull is met with the first cut again", [_lost(slot) > 0.0, int(p.motor.combo), p.motor.toll_ripe], [true, -1, false])


func _check_reach() -> void:
	var p := _player()
	p.motor.toll_ripe = false
	var near := _enemy(p, 3.5)
	var far := _enemy(p, 7.0)
	var above := _enemy(p, 1.5, Vector3(0.0, 3.0, 0.0))
	var behind := _enemy(p, -3.0)
	_blow(p)
	_check("a cut meets who is before him and over him, not behind or far off", [near, far, above, behind].map(func(i: int) -> bool: return _lost(i) > 0.0),
		[true, false, true, false])
	var beside := _enemy(p, 0.5, Vector3(4.0, 0.0, 0.0))
	_wide(p)
	_check("the wide blow meets who is beside him as well", [_lost(beside) > 0.0, _lost(behind)], [true, 0.0])


func _check_unsafe() -> void:
	var p := _player()
	_enemy(p, 3.0)
	_next_is_wide(p)
	_tick(p, ["toll_blade"])
	_check("nothing makes him safe while he strikes, the wide blow neither", [int(p.motor.combo), _world.ref_invulnerable(_ref(p))], [Toll.Blow.WIDE, false])


## Light, heavy or in the air: he flies to it, stops before it, and it stays where it is.
func _check_flight() -> void:
	for how: Array in [["light", 0.0, false, "spider"], ["heavy", 0.0, true, ""], ["flying", 7.0, false, "wisp"]]:
		var p := _player()
		var ground := _floor(p, p.position.y)
		_steps(p, 0.3)
		var slot := _enemy(p, 18.0, Vector3(0.0, how[1], 0.0), how[2], how[3])
		var stood := _world.enemies.pos[slot]
		_aim(p, slot)
		var from := p.position
		_step(p, ["toll_chain"])
		var most := 0.0
		for i in roundi(1.2 / DT):
			_step(p, [])
			_world_tick()
			most = maxf(most, p.velocity.length())
		var off := _world.enemies.center_of(slot) - p.middle()
		_check("he flies to the %s one (%.1f m, %.0f m/s)" % [how[0], p.position.distance_to(from), most], p.position.distance_to(from) > 12.0 and most > 25.0, true)
		_check("... into the reach of his sword (%s)" % off, off.length() < Toll.REACH[0] + 0.5 and off.length() > 1.0, true)
		_check("... which hurts it and does not move it", [_lost(slot) > 0.0, _world.enemies.pos[slot]], [true, stood])
		_check("... and it is drawn for the clients", _events("vfx").any(func(e: Array) -> bool: return e[1] == "toll_chain" and e[3].slot == slot), true)
		var hp := _world.enemies.hp[slot]
		_steps(p, 0.05)
		_step(p, ["toll_blade"])
		_steps(p, BLOW)
		_check("... and he can strike it from there", _world.enemies.hp[slot] < hp, true)
		ground.free()
		_world.enemies.clear()
		_world.events.clear()


## He hangs beside one in the air for two seconds, goes where it goes, and then falls.
func _check_hang() -> void:
	var p := _player()
	var ground := _floor(p, p.position.y)
	_steps(p, 0.3)
	var slot := _hang(p)
	var high := p.position.y
	_check("in the air he does not fall (%.1f m up)" % (high - SKY.y), high - SKY.y > 4.0, true)
	var held := 0.0
	var worst := 0.0
	while float(p.motor.toll_hold) > 0.0 and held < 5.0:
		_world.enemies.pos[slot] += Vector3(5.0, 1.0, 0.0) * DT
		_step(p, [])
		_world_tick()
		held += DT
		worst = maxf(worst, _world.enemies.center_of(slot).distance_to(p.middle()))
	_check_near("it holds him two seconds from when he is there", held, 2.0, 0.15)
	_check("... and takes him along (%.1f m at most)" % worst, worst < Toll.REACH[0], true)
	_steps(p, 0.5)
	_check("then he falls", p.velocity.y < -3.0, true)
	ground.free()


func _hang(p: Player) -> int:
	var slot := _enemy(p, 12.0, Vector3(0.0, 7.0, 0.0), false, "wisp")
	_aim(p, slot)
	_step(p, ["toll_chain"])
	for i in 90:
		_step(p, [])
		_world_tick()
		if i > 10 and float(p.motor.toll_pull) <= 0.0:
			break
	return slot


## Its death by his hand within the two seconds: the chain is ready, has cost nothing, and he has time for the next one.
func _check_chain_kill() -> void:
	var p := _player()
	var ground := _floor(p, p.position.y)
	_steps(p, 0.3)
	p.stats["mana_regen"] = 0.0
	var mana: float = p.mana
	var slot := _hang(p)
	_check("the chain has to rest and has cost its mana", [int(p.ability_state.toll_chain[0]), p.mana < mana - 5.0], [0, true])
	_world.enemies.hp[slot] = 1.0
	Combat.deal(_world, _ref(p), {"kind": "enemy", "id": slot}, 50.0, "physical", 1.0, {})
	_check("after the kill it is ready again", [int(p.ability_state.toll_chain[0]), p.mana >= mana - 1.0, float(p.motor.toll_hold)], [1, true, 0.0])
	_check("... and the clients see it", _events("vfx").any(func(e: Array) -> bool: return e[1] == "toll_loose"), true)
	var up := p.position.y
	_steps(p, 0.2)
	_check("he goes up a little", p.position.y > up, true)
	_steps(p, 0.8)
	_check("... and falls slowly (%.1f m/s)" % p.velocity.y, p.velocity.y >= -Toll.FLOAT_FALL - 0.1, true)
	var next := _enemy(p, 12.0, Vector3(0.0, 4.0, 0.0), false, "wisp")
	_aim(p, next)
	_step(p, ["toll_chain"])
	_steps(p, 0.3)
	_check("so he can go on to the next", float(p.motor.toll_hold) > 0.0, true)
	ground.free()


func _check_chain_ends() -> void:
	var p := _player()
	var ground := _floor(p, p.position.y)
	_steps(p, 0.3)
	_hang(p)
	_step(p, [], NetConst.BTN_JUMP)
	_check("a jump lets go", [float(p.motor.toll_hold), p.velocity.y > 4.0], [0.0, true])
	_steps(p, 3.0)
	p.ability_state.toll_chain[0] = 1
	var slot := _hang(p)
	_world.enemies.hp[slot] = 1.0
	Combat.deal(_world, {"kind": "none", "id": 0}, {"kind": "enemy", "id": slot}, 50.0, "physical", 1.0, {})
	_world_tick()
	_check("killed by another, it lets go and stays spent", [float(p.motor.toll_hold), int(p.ability_state.toll_chain[0])], [0.0, 0])
	ground.free()


func _check_ghost() -> void:
	var p := _player()
	var ground := _floor(p, p.position.y)
	_steps(p, 0.3)
	var ran := 0.0
	while not _world.ref_invulnerable(_ref(p)) and ran < 6.0:
		_step(p, [], NetConst.BTN_SPRINT, 1.0)
		ran += DT
	_check_near("two seconds of running make a ghost of him", ran, 2.0, 0.15)
	_world_tick()
	_check("everybody sees it", p.effects.has(Effects.index_of("toll_ghost")), true)
	var held := 0.0
	while _world.ref_invulnerable(_ref(p)) and held < 9.0:
		_step(p, [], NetConst.BTN_SPRINT, 1.0)
		held += DT
	_check_near("for four seconds at most", held, 4.0, 0.12)
	_world_tick()
	_step(p, [], NetConst.BTN_SPRINT, 1.0)
	_check("and they see it end", p.effects.has(Effects.index_of("toll_ghost")), false)
	var rest := 0.0
	while not _world.ref_invulnerable(_ref(p)) and rest < 12.0:
		_step(p, [], NetConst.BTN_SPRINT, 1.0)
		rest += DT
	_check_near("running on, he is one again after six", rest, 6.0, 0.15)
	_steps(p, 0.5)
	_check("standing still ends it", _world.ref_invulnerable(_ref(p)), false)
	ground.free()


## In a jump everybody sees him and can hurt him; the four seconds run on, and what is left of them is his again on the ground.
func _check_ghost_jump() -> void:
	var p := _player()
	var ground := _floor(p, p.position.y)
	_steps(p, 0.2)
	_steps(p, 2.3, NetConst.BTN_SPRINT, 1.0)
	_check("he is a ghost", _world.ref_invulnerable(_ref(p)), true)
	_step(p, [], NetConst.BTN_SPRINT | NetConst.BTN_JUMP, 1.0)
	_steps(p, Toll.AIR_GRACE + 0.05, NetConst.BTN_SPRINT, 1.0)
	_world_tick()
	_step(p, [], NetConst.BTN_SPRINT, 1.0)
	_check("in the air he is not, for himself and for everybody", [p.motor.grounded, _world.ref_invulnerable(_ref(p)), p.effects.has(Effects.index_of("toll_ghost"))], [false, false, false])
	var flew := 0.0
	while not p.motor.grounded and flew < 3.0:
		_step(p, [], NetConst.BTN_SPRINT, 1.0)
		flew += DT
	_steps(p, 0.05, NetConst.BTN_SPRINT, 1.0)
	_world_tick()
	_step(p, [], NetConst.BTN_SPRINT, 1.0)
	_check("back on the ground he is one again", [_world.ref_invulnerable(_ref(p)), p.effects.has(Effects.index_of("toll_ghost"))], [true, true])
	p = _player()
	ground.free()
	ground = _floor(p, p.position.y - 200.0)
	p.motor.toll_run = 3.0
	_steps(p, 0.5, NetConst.BTN_SPRINT, 1.0)
	_check("nobody becomes one in the air", _world.ref_invulnerable(_ref(p)), false)
	ground.free()


func _check_ghost_blow() -> void:
	var p := _player()
	var ground := _floor(p, p.position.y)
	_steps(p, 0.2)
	_steps(p, 2.3, NetConst.BTN_SPRINT, 1.0)
	_step(p, ["toll_blade"], NetConst.BTN_SPRINT, 1.0)
	_check("out of the run comes the wide blow at once", [int(p.motor.combo), float(p.motor.toll_ghost)], [Toll.Blow.WIDE, 0.0])
	_check_near("and the wait for the next ghost begins", float(p.motor.toll_rest), 6.0, 0.05)
	ground.free()


func _check_ghost_ends() -> void:
	var p := _player()
	p.motor.toll_ghost = 3.0
	Hooks.emit("object.used", {"world": _world, "player": _ref(p), "id": 0, "def_id": "chest", "position": p.position, "won": true, "item": "", "cost": 0,
		"spent": true, "gold": 0, "health": 0, "rarities": {}})
	_check("a chest ends it", float(p.motor.toll_ghost), 0.0)
	p.motor.toll_ghost = 3.0
	_tick(p, ["toll_chain"])
	_check("the chain ends it", float(p.motor.toll_ghost), 0.0)


func _check_rest() -> void:
	var p := _player()
	_enemy(p, 3.0)
	p.motor.toll_rest = 6.0
	_blow(p)
	_check_near("a blow that lands takes a second off", float(p.motor.toll_rest), 6.0 - 1.0 - BLOW, 0.06)
	_world.enemies.clear()
	_run(p, 1.0)
	p.motor.toll_rest = 6.0
	_blow(p)
	_check_near("one that misses does not", float(p.motor.toll_rest), 6.0 - BLOW, 0.06)


func _check_debt() -> void:
	var p := _player()
	p.stats["health_regen"] = 0.0
	_enemy(p, 3.0)
	Combat.deal(_world, {"kind": "enemy", "id": 0}, _ref(p), 40.0, "physical", 1.0, {})
	var lost: float = float(p.stats.max_health) - p.hp
	var e := Effects.index_of("toll_debt")
	_check("three fifths of what he lost is owed (%.1f lost)" % lost, [lost > 20.0, int(p.effects[e][1]) if p.effects.has(e) else 0], [true, roundi(lost * 0.6)])
	var owed := Toll.owed_to(p)
	var health: float = p.hp
	_blow(p)
	_check_near("a blow that lands levies a tenth of the debt and a quarter more", p.hp - health, ceilf(owed * 0.1) * 1.25, 0.01)
	_check("... and as much leaves it", Toll.owed_to(p), owed - ceili(owed * 0.1))
	owed = Toll.owed_to(p)
	health = p.hp
	_world.ref_heal(_ref(p), 6.0, _ref(p))
	var more := ceili(owed * 0.1)
	_check_near("any other healing brings a tenth of the debt on top", p.hp - health, 6.0 + more, 0.01)
	_check("... out of the debt", Toll.owed_to(p), owed - more)
	health = p.hp
	_world.ref_heal(_ref(p), 6.0, _ref(p))
	_check_near("... not twice within a second", p.hp - health, 6.0, 0.01)


func _check_debt_ends() -> void:
	var p := _player()
	var e := _enemy(p, 30.0)
	p.stats["health_regen"] = 0.0
	p.hp = float(p.stats.max_health)
	Combat.deal(_world, {"kind": "enemy", "id": e}, _ref(p), 60.0, "physical", 1.0, {})
	var owed := Toll.owed_to(p)
	for i in 5:
		Hooks.emit("run.tick", {"world": _world, "delta": 0.2})
	_check_near("it burns down evenly, a tenth of it a second (%d)" % owed, owed - Toll.owed_to(p), owed * 0.1, 1.01)
	var def: ItemDef = Content.items.toll_debt
	_check("its burning is something levels slow", [def.value("drain", 1), def.value("drain", 3), def.value("drain", 99)], [10.0, 9.0, 4.0])
	var full := float(p.stats.max_health)
	p.stats["max_health"] = 600.0
	for i in 3:
		p.hp = 600.0
		Combat.deal(_world, {"kind": "enemy", "id": e}, _ref(p), 590.0, "physical", 1.0, {})
		if i == 0:
			_check("more than an effect piles up by itself (%d)" % Toll.owed_to(p), Toll.owed_to(p) > 255, true)
	_check("never more than his health in full", Toll.owed_to(p), 600)
	p.stats["max_health"] = full
	p.effects.clear()


## The strongest round him is bound, and its death makes every blow stronger for good.
func _check_duel() -> void:
	var p := _player()
	var weak := _enemy(p, 3.0)
	var strong := _enemy(p, 12.0)
	_world.enemies.max_hp[strong] = _world.enemies.max_hp[weak] * 5.0
	_enemy(p, 60.0)
	_world.enemies.max_hp[2] = _world.enemies.max_hp[weak] * 50.0
	_check("the strongest within reach is found", Toll.strongest(_world, p.position), strong)
	_tick(p, ["toll_duel"])
	_run(p, 0.3)
	_check("both are marked", [p.effects.has(Effects.index_of("toll_duel")), Effects.stacks(_world, {"kind": "enemy", "id": strong}, "toll_bound"),
		Effects.stacks(_world, {"kind": "enemy", "id": weak}, "toll_bound")], [true, 1, 0])
	p.hp = 100.0
	Combat.deal(_world, {"kind": "enemy", "id": weak}, _ref(p), 20.0, "physical", 1.0, {})
	var lost: float = 100.0 - p.hp
	p.hp = 100.0
	Combat.deal(_world, {"kind": "enemy", "id": strong}, _ref(p), 20.0, "physical", 1.0, {})
	_check_near("it does not shield him from the others", lost, 100.0 - p.hp, 0.01)
	_check("a graveyard is drawn round them", _events("vfx").any(func(e: Array) -> bool: return e[1] == "toll_grave"), true)
	_world.enemies.pos[strong] = p.position + Vector3(0.0, 0.0, -20.0)
	for i in roundi(2.0 / DT):
		_tick(p, [])
		Hooks.emit("run.tick", {"world": _world, "delta": DT})
		if _world.enemies.tossed[strong] != 0:
			_world.enemies._sail(strong, _world.enemies.defs[_world.enemies.etype[strong]], DT)
	_check("who runs from it is taken back (%.1f m)" % _world.enemies.pos[strong].distance_to(p.position), _world.enemies.pos[strong].distance_to(p.position) < 4.0, true)
	_world.enemies.hp[strong] = 1.0
	var full: float = p.stats["max_health"]
	Combat.deal(_world, _ref(p), {"kind": "enemy", "id": strong}, 50.0, "physical", 1.0, {})
	_check("its death is a win", int(p.items.get("toll_won", 0)), 1)
	_check("... and two and a half health more", p.stats["max_health"], full + Toll.DUEL_HEALTH)
	p.items["toll_won"] = 10
	var hp: float = _world.enemies.hp[weak]
	_world.enemies.pos[weak] = p.position + Vector3(0.0, 0.0, -3.0)
	_blow(p)
	_check_near("ten wins are two damage a blow", (hp - _world.enemies.hp[weak]) / _armor(weak), 57.0, 0.15)
	_run(p, 2.0)
	p.stats["damage_pct"] = 100.0
	hp = _world.enemies.hp[weak]
	_blow(p)
	_check_near("... which cards multiply with the rest of the blow", (hp - _world.enemies.hp[weak]) / _armor(weak), 114.0, 0.3)
	_world_tick()
	_run(p, 0.1)
	_check("the duel is over", p.effects.has(Effects.index_of("toll_duel")), false)


## Nobody else is on the graveyard: who was there is thrown out, who comes back is held at the fence.
func _check_fence() -> void:
	var p := _player()
	var strong := _enemy(p, 5.0)
	_world.enemies.max_hp[strong] *= 5.0
	var inside := [_enemy(p, 1.0, Vector3(1.5, 0.0, 0.0)), _enemy(p, 0.5, Vector3(-1.5, 0.0, 0.0)), _enemy(p, 3.0, Vector3(1.5, 2.0, 0.0), false, "wisp")]
	var outside := _enemy(p, 9.0)
	var stood := _world.enemies.pos[outside]
	_tick(p, ["toll_duel"])
	_sail(p, 1.6)
	var middle: Vector3 = _middle_of_duel(p)
	var far := func(i: int) -> float: return Vector2(_world.enemies.pos[i].x - middle.x, _world.enemies.pos[i].z - middle.z).length()
	_check("all others are thrown out (%s)" % [inside.map(far)], inside.all(func(i: int) -> bool: return far.call(i) >= Toll.DUEL_FIELD - 0.05), true)
	_check("... unhurt", inside.map(func(i: int) -> float: return _lost(i)), [0.0, 0.0, 0.0])
	_check("who is far off is left alone", _world.enemies.pos[outside], stood)
	_check("the bound one stays (%.1f m)" % far.call(strong), far.call(strong) < 4.0, true)
	var back: int = inside[0]
	for i in 60:
		_world.enemies.pos[back] += ((middle - _world.enemies.pos[back]) * Vector3(1.0, 0.0, 1.0)).normalized() * 4.0 * DT
		_sail(p, DT)
	_check("walking back in, one gets to the fence and no further (%.1f m)" % far.call(back), absf(far.call(back) - Toll.DUEL_FIELD) < 0.4, true)
	_world.enemies.pos[strong] = middle + Vector3(-12.0, 0.0, 0.0)
	_sail(p, 2.0)
	_check("the bound one does not get out (%.1f m)" % far.call(strong), far.call(strong) < Toll.DUEL_FIELD, true)
	_sail(p, 6.0)
	_world.enemies.pos[back] = middle
	_sail(p, 0.5)
	_check("after the duel anybody may come in", far.call(back) < 0.5, true)


## The middle of his graveyard, as the clients are told.
func _middle_of_duel(_p: Player) -> Vector3:
	for e: Array in _events("vfx"):
		if e[1] == "toll_grave":
			return e[2]
	return Vector3.INF


## Ticks in which whoever is thrown flies.
func _sail(p: Player, seconds: float) -> void:
	for i in maxi(roundi(seconds / DT), 1):
		_tick(p, [])
		_world_tick()
		for slot in _world.enemies.size:
			if _world.enemies.alive[slot] == 1 and _world.enemies.tossed[slot] != 0:
				_world.enemies._sail(slot, _world.enemies.defs[_world.enemies.etype[slot]], DT)


func _check_tally() -> void:
	var p := _player()
	var def: AbilityDef = Content.abilities.toll_duel
	_check("no win, nothing to tell", def.tallied(p), [])
	p.items["toll_won"] = 6
	_check("six wins: damage and health", def.tallied(p).map(func(l: Dictionary) -> String: return l.text), ["Выиграно в дуэлях: +1.2 урона меча", "Выиграно в дуэлях: +15 здоровья"])
	for id: String in ["toll_duel", "duel_pit", "duel_verdict", "duel_hands", "duel_tourney", "duel_vassal"]:
		var one: AbilityDef = Content.abilities[id]
		_check("%s tells it in its tip" % id, one.tallied(p).size(), 2)
		var slot := HudWidgets.AbilitySlot.new(one, "F")
		slot.owner_player = p
		slot.update([1, 0.0, 1], 100.0, DT)
		_check("... and its icon shows none of it", slot._tally, [])
		slot.free()


func _check_duel_lost() -> void:
	var p := _player()
	_tick(p, ["toll_duel"])
	_run(p, 0.3)
	_check("with nobody there it costs nothing", [int(p.ability_state.toll_duel[0]), p.mana >= float(p.stats.max_mana) - 0.5], [1, true])
	var slot := _enemy(p, 3.0)
	var other := _enemy(p, 5.0)
	_world.enemies.max_hp[slot] *= 3.0
	_tick(p, ["toll_duel"])
	_run(p, 0.3)
	_world.enemies.hp[other] = 1.0
	Combat.deal(_world, _ref(p), {"kind": "enemy", "id": other}, 50.0, "physical", 1.0, {})
	_check("another's death is no win", p.items.has("toll_won"), false)
	for i in roundi(8.2 / DT):
		_tick(p, [])
		_world_tick()
	_world.enemies.hp[slot] = 1.0
	Combat.deal(_world, _ref(p), {"kind": "enemy", "id": slot}, 50.0, "physical", 1.0, {})
	_check("nor its own after the eight seconds", p.items.has("toll_won"), false)


func _check_levels() -> void:
	for id: String in Toll.POWER:
		var def: ItemDef = Content.items[id]
		_check("%s says what a level raises" % id, Describe.item_text(def, 1) != "" and def.power > 0.0, true)
	_check("a level makes the cut stronger", Toll._number("toll_blade", "damage", 5) > Toll._number("toll_blade", "damage", 1), true)


# --- Helpers -----------------------------------------------------------------

func _has_clip(clip: String) -> bool:
	var scene: Node = load("res://mods/core/models/toll.glb").instantiate()
	var players := scene.find_children("*", "AnimationPlayer", true, false)
	var has := players.any(func(a: AnimationPlayer) -> bool: return Array(a.get_animation_list()).any(func(n: String) -> bool: return n.get_file() == clip or n == clip))
	scene.free()
	return has


func _armor(slot: int) -> float:
	var hp := _world.enemies.hp[slot]
	var probe := _world.enemies.spawn(_world.enemies.defs[_world.enemies.etype[slot]].id, Vector3(500.0, 0.0, 0.0), {}, 100.0)
	_world.enemies.hp[probe] = HP
	Combat.deal(_world, {"kind": "none", "id": 0}, {"kind": "enemy", "id": probe}, 100.0, "physical", 1.0, {})
	var out := (HP - _world.enemies.hp[probe]) / 100.0
	_world.enemies.hp[slot] = hp
	return out


func _player() -> Player:
	_peers += 1
	var p := _world._create_player(_peers, "T%d" % _peers, false, SKY + Vector3(_peers % 5 * 60.0, 0.0, 0.0))
	_world.set_character(p, "toll")
	p.recompute_stats()
	p.stats["crit_chance"] = 0.0
	p.mana = float(p.stats.max_mana)
	return p


func _floor(p: Player, height: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(120.0, 1.0, 400.0)  # room for twelve seconds of running
	shape.shape = box
	body.add_child(shape)
	_world.add_child(body)
	body.global_position = Vector3(p.position.x, height - 0.5, p.position.z)
	PhysicsServer3D.body_set_state(body.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, body.global_transform)
	return body


func _ref(p: Player) -> Dictionary:
	return {"kind": "player", "id": p.peer_id}


## An enemy so many metres before him; heavy: one the chain can't move.
func _enemy(p: Player, dist: float, off := Vector3.ZERO, heavy := false, id := "spider") -> int:
	if heavy:
		for def: EnemyDef in Content.enemies.values():
			if def.boss.is_empty():
				var probe := _world.enemies.spawn(def.id, p.position, {}, 100.0)
				var light := _world.enemies.shoves.light(probe)
				_world.enemies.clear()
				if not light:
					id = def.id
					break
	var slot := _world.enemies.spawn(id, p.position, {}, 100.0)
	_world.enemies.hp[slot] = HP
	_world.enemies.pos[slot] = p.position + Vector3(0.0, 0.0, -dist) + off
	_world.enemies.vel[slot] = Vector3.ZERO
	_world.enemies.appearing[slot] = 0.0
	return slot


func _aim(p: Player, slot: int) -> void:
	var way := _world.enemies.center_of(slot) - p.eye()
	p.yaw = atan2(-way.x, -way.z)
	p.pitch = atan2(way.y, Vector2(way.x, way.z).length())


func _lost(slot: int) -> float:
	return snappedf(HP - _world.enemies.hp[slot], 0.01)


func _events(kind: String) -> Array:
	return _world.events.filter(func(e: Array) -> bool: return e[0] == kind)


## One cut and the time it takes to land.
func _blow(p: Player) -> void:
	_tick(p, ["toll_blade"])
	_run(p, BLOW - DT)


func _wide(p: Player) -> void:
	_run(p, 1.0)
	_next_is_wide(p)
	_tick(p, ["toll_blade"])
	_run(p, Toll.LANDS[Toll.Blow.WIDE] + 0.1)


## Two cuts have come, and one has met somebody.
func _next_is_wide(p: Player) -> void:
	p.motor.combo = Toll.Blow.BACK
	p.motor.toll_ripe = true
	p.motor.toll_lull = 1.0


func _world_tick() -> void:
	Hooks.emit("run.tick", {"world": _world, "delta": DT})


func _steps(p: Player, seconds: float, buttons := 0, ahead := 0.0) -> void:
	for i in roundi(seconds / DT):
		_step(p, [], buttons, ahead)


## A tick of the server; the player stays where he is.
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
