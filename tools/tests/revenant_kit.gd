extends Node
## The revenant of core (mods/core/revenant.gd): what he starts with, the three blows of his combo and when the wide one
## comes, the half second nothing hurts him, the chain that brings the light ones to him and him to the heavy ones, the run
## that makes a ghost of him, and the debt he strikes back. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/revenant_kit.gd

const SKY := Vector3(0.0, 300.0, 0.0)
const DT := 1.0 / 60.0
const HP := 100000.0
const Revenant := preload("res://mods/core/revenant.gd")

var _world: World
var _frames := 0
var _failed := 0
var _peers := 1


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Net.args["settings"] = "user://revenant_kit.cfg"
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
	for check: Callable in [_check_character, _check_combo, _check_miss, _check_reach, _check_safe, _check_haste, _check_pull, _check_flight,
			_check_ghost, _check_ghost_blow, _check_ghost_ends, _check_rest, _check_debt, _check_debt_ends, _check_duel, _check_duel_lost, _check_levels]:
		check.call()
		_world.enemies.clear()
		_world.events.clear()
		_world._delayed.clear()
		for p: Player in _world.players.values():
			p.alive = false
	print("[test] revenant_kit: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_character() -> void:
	_check("the base game has no problems", Mods.problems, [])
	var def: CharacterDef = Content.characters.revenant
	_check("he can be picked", def.selectable, true)
	var p := _player()
	_check("he runs and jumps, and neither slides nor dashes", [p.stats.sprint > 0.0, p.items.has("skill_jump"), p.stats.slide, p.ability_state.has("dash")],
		[true, true, 0.0, false])
	_check("three abilities on their keys", p.ability_state.keys().map(func(id: String) -> String: return Content.abilities[id].bind),
		["mouse_left", "mouse_right", "F"])
	for id: String in ["revenant_blade", "revenant_chain", "revenant_run", "revenant_debt", "revenant_duel"]:
		_check("%s has an icon and texts" % id, [HudStyle.icon("core", id) != null, tr("ITEM_%s_DESC" % id.to_upper()).begins_with("ITEM_")], [true, false])
		_check("... with every number in its place", Describe.item_text(Content.items[id], 1).contains("{"), false)
	for clip: String in Revenant.CLIPS:
		_check("%s is a movement he has" % clip, _has_clip(Content.animations[clip].clip), true)
	_check("the duel is his special: last on the bar", (Content.abilities["revenant_duel"] as AbilityDef).special, true)
	var power := 0.0
	for id: String in p.items:
		power += Content.items[id].power * p.items[id]
	print("[test] revenant_kit: his power is %.1f with the advance, %.1f without" % [power + def.power, power + def.power + Revenant.MELEE_ADVANCE])


func _check_combo() -> void:
	var p := _player()
	var slot := _enemy(p, 3.0)
	var dealt: Array[float] = []
	var at: Array[float] = []
	var hp := HP
	var steps := 0
	while dealt.size() < 7 and steps < 1200:
		_tick(p, ["revenant_blade"])
		steps += 1
		if _world.enemies.hp[slot] < hp:
			dealt.append(snappedf((hp - _world.enemies.hp[slot]) / _armor(slot), 0.1))
			at.append(steps * DT)
			hp = _world.enemies.hp[slot]
	_check("two cuts and the wide blow, over and over", dealt, [48.0, 48.0, 80.0, 48.0, 48.0, 80.0, 48.0] as Array[float])
	if at.size() == 7:
		_check_near("a round takes 2.6 s", at[3] - at[0], 2.6, 0.08)


func _check_miss() -> void:
	var p := _player()
	var seen: Array[int] = []
	for i in roundi(4.0 / DT):
		_tick(p, ["revenant_blade"])
		if seen.is_empty() or seen[-1] != int(p.motor.combo):
			seen.append(int(p.motor.combo))
	_check("at the air only the two cuts come", seen.has(Revenant.Blow.WIDE), false)
	_check("... one after the other", seen.slice(0, 3), [0, 1, 0] as Array[int])
	_check("... and never make him safe", p.motor.invuln_time, 0.0)
	var slot := _enemy(p, 3.0)
	_run(p, 2.5)
	_run(p, 0.5, ["revenant_blade"])
	_run(p, 3.0)
	_check("a lull is met with the first cut again", [_lost(slot) > 0.0, int(p.motor.combo), p.motor.revenant_ripe], [true, -1, false])


func _check_reach() -> void:
	var p := _player()
	p.motor.revenant_ripe = false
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


func _check_safe() -> void:
	var p := _player()
	_enemy(p, 3.0)
	_run(p, 0.1, ["revenant_blade"])
	_check("a cut does not make him safe", _world.ref_invulnerable(_ref(p)), false)
	_next_is_wide(p)
	p.ability_state.revenant_blade[0] = 1
	p.ability_state.revenant_blade[1] = 0.0
	_tick(p, ["revenant_blade"])
	_check("the wide blow does", [int(p.motor.combo), _world.ref_invulnerable(_ref(p))], [Revenant.Blow.WIDE, true])
	var health: float = p.hp
	Combat.deal(_world, {"kind": "none", "id": 0}, _ref(p), 20.0, "physical", 1.0, {})
	_check("nothing hurts him through it", p.hp, health)
	var safe := 1
	while _world.ref_invulnerable(_ref(p)) and safe < 200:
		_tick(p, [])
		safe += 1
	_check_near("for half a second", safe * DT, 0.5, 0.04)


func _check_haste() -> void:
	var p := _player()
	p.stats["attack_speed_pct"] = 300.0
	_next_is_wide(p)
	_tick(p, ["revenant_blade"])
	_check_near("a faster blow is a shorter one: never safe for good", float(p.motor.invuln_time), Revenant.SAFE / p.attack_speed(), 0.03)
	_check("... and it is faster (%.2f)" % p.attack_speed(), p.attack_speed() > 1.5, true)


func _check_pull() -> void:
	for up: float in [0.0, 6.0, 7.0]:
		var p := _player()
		var slot := _enemy(p, 16.0, Vector3(0.0, up, 0.0), false, "wisp" if up == 7.0 else "spider")
		_check("it is light", _world.enemies.shoves.light(slot), true)
		_aim(p, slot)
		_tick(p, ["revenant_chain"])
		for i in roundi(1.2 / DT):
			_tick(p, [])
			if _world.enemies.tossed[slot] != 0:
				_world.enemies._sail(slot, _world.enemies.defs[_world.enemies.etype[slot]], DT)
		_check("the chain hurts it", _lost(slot) > 0.0, true)
		_check("it is drawn for the clients", _events("vfx").any(func(e: Array) -> bool: return e[1] == "revenant_chain"), true)
		var off := _world.enemies.pos[slot] - p.position
		_check("from %.0f m up it comes before him (%s)" % [up, off], off.length() < Revenant.REACH[0] - 1.0 and off.length() > 1.0, true)
		_check("he himself stays", float(p.motor.revenant_pull), 0.0)
		_world.enemies.clear()


## Heavy: he flies to it, stops before it, and is not carried on.
func _check_flight() -> void:
	var p := _player()
	var ground := _floor(p, p.position.y)
	_steps(p, 0.3)
	var slot := _enemy(p, 18.0, Vector3.ZERO, true)
	_aim(p, slot)
	var from := p.position
	_step(p, ["revenant_chain"])
	var most := 0.0
	for i in roundi(1.4 / DT):
		_step(p, [])
		most = maxf(most, Vector2(p.velocity.x, p.velocity.z).length())
	var left := p.position.distance_to(_world.enemies.pos[slot])
	_check("he flies to the heavy one (%.1f m, %.0f m/s)" % [p.position.distance_to(from), most], p.position.distance_to(from) > 12.0 and most > 25.0, true)
	_check("... into the reach of his sword (%.1f m)" % left, left < Revenant.REACH[0] + 1.0 and left > 1.0, true)
	_check("... and stops there", [float(p.motor.revenant_pull), Vector2(p.velocity.x, p.velocity.z).length() < 1.0], [0.0, true])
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
	_check("everybody sees it", p.effects.has(Effects.index_of("revenant_ghost")), true)
	var held := 0.0
	while _world.ref_invulnerable(_ref(p)) and held < 9.0:
		_step(p, [], NetConst.BTN_SPRINT, 1.0)
		held += DT
	_check_near("for four seconds at most", held, 4.0, 0.12)
	_world_tick()
	_step(p, [], NetConst.BTN_SPRINT, 1.0)
	_check("and they see it end", p.effects.has(Effects.index_of("revenant_ghost")), false)
	var rest := 0.0
	while not _world.ref_invulnerable(_ref(p)) and rest < 12.0:
		_step(p, [], NetConst.BTN_SPRINT, 1.0)
		rest += DT
	_check_near("running on, he is one again after six", rest, 6.0, 0.15)
	_steps(p, 0.5)
	_check("standing still ends it", _world.ref_invulnerable(_ref(p)), false)
	ground.free()


func _check_ghost_blow() -> void:
	var p := _player()
	var ground := _floor(p, p.position.y)
	_steps(p, 0.2)
	_steps(p, 2.3, NetConst.BTN_SPRINT, 1.0)
	_step(p, ["revenant_blade"], NetConst.BTN_SPRINT, 1.0)
	_check("out of the run comes the wide blow at once", [int(p.motor.combo), float(p.motor.revenant_ghost)], [Revenant.Blow.WIDE, 0.0])
	_check_near("and the wait for the next ghost begins", float(p.motor.revenant_rest), 6.0, 0.05)
	ground.free()


func _check_ghost_ends() -> void:
	var p := _player()
	p.motor.revenant_ghost = 3.0
	Hooks.emit("object.used", {"world": _world, "player": _ref(p), "id": 0, "def_id": "chest", "position": p.position, "won": true, "item": "", "cost": 0,
		"spent": true, "gold": 0, "health": 0, "rarities": {}})
	_check("a chest ends it", float(p.motor.revenant_ghost), 0.0)
	p.motor.revenant_ghost = 3.0
	_tick(p, ["revenant_chain"])
	_check("the chain ends it", float(p.motor.revenant_ghost), 0.0)


func _check_rest() -> void:
	var p := _player()
	_enemy(p, 3.0)
	p.motor.revenant_rest = 6.0
	_blow(p)
	_check_near("a blow that lands takes a second off", float(p.motor.revenant_rest), 6.0 - 1.0 - 0.4, 0.06)
	_world.enemies.clear()
	_run(p, 1.0)
	p.motor.revenant_rest = 6.0
	_blow(p)
	_check_near("one that misses does not", float(p.motor.revenant_rest), 6.0 - 0.4, 0.06)


func _check_debt() -> void:
	var p := _player()
	p.stats["health_regen"] = 0.0
	_enemy(p, 3.0)
	Combat.deal(_world, {"kind": "enemy", "id": 0}, _ref(p), 40.0, "physical", 1.0, {})
	var lost: float = float(p.stats.max_health) - p.hp
	var e := Effects.index_of("revenant_debt")
	_check("half of what he lost is owed (%.1f lost)" % lost, [lost > 20.0, int(p.effects[e][1]) if p.effects.has(e) else 0], [true, roundi(lost * 0.5)])
	var health: float = p.hp
	_blow(p)
	_check_near("a blow that lands brings a tenth of his health", p.hp - health, 10.0, 1.2)
	_run(p, 0.5)
	health = p.hp
	_run(p, 0.8, ["revenant_blade"])
	_check("the next the next part", p.hp - health > 7.0, true)


func _check_debt_ends() -> void:
	var p := _player()
	p.stats["health_regen"] = 0.0
	Combat.deal(_world, {"kind": "none", "id": 0}, _ref(p), 40.0, "physical", 1.0, {})
	_run(p, 3.2)
	_check("after three seconds it is lost", p.effects.has(Effects.index_of("revenant_debt")), false)
	_enemy(p, 3.0)
	var health: float = p.hp
	_blow(p)
	_check("... and a blow brings nothing", p.hp - health < 2.0, true)


## The strongest round him is bound, the others hurt him less, and its death makes every blow stronger for good.
func _check_duel() -> void:
	var p := _player()
	var weak := _enemy(p, 3.0)
	var strong := _enemy(p, 12.0)
	_world.enemies.max_hp[strong] = _world.enemies.max_hp[weak] * 5.0
	_enemy(p, 60.0)
	_world.enemies.max_hp[2] = _world.enemies.max_hp[weak] * 50.0
	_check("the strongest within reach is found", Revenant.strongest(_world, p.position), strong)
	_tick(p, ["revenant_duel"])
	_run(p, 0.3)
	_check("both are marked", [p.effects.has(Effects.index_of("revenant_duel")), Effects.stacks(_world, {"kind": "enemy", "id": strong}, "revenant_bound"),
		Effects.stacks(_world, {"kind": "enemy", "id": weak}, "revenant_bound")], [true, 1, 0])
	var lost: Array[float] = []
	for from: int in [weak, strong]:
		p.hp = 100.0
		Combat.deal(_world, {"kind": "enemy", "id": from}, _ref(p), 20.0, "physical", 1.0, {})
		lost.append(100.0 - p.hp)
	_check_near("all but the bound one hurt him by 70% less", lost[0] / lost[1], 0.3, 0.02)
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
	_check("its death is a win", int(p.items.get("revenant_won", 0)), 1)
	_check("... and five health more", p.stats["max_health"], full + 5.0)
	p.items["revenant_won"] = 10
	var hp: float = _world.enemies.hp[weak]
	_world.enemies.pos[weak] = p.position + Vector3(0.0, 0.0, -3.0)
	_blow(p)
	_check_near("ten wins are two damage a blow", (hp - _world.enemies.hp[weak]) / _armor(weak), 50.0, 0.15)
	_run(p, 2.0)
	p.stats["damage_pct"] = 100.0
	hp = _world.enemies.hp[weak]
	_blow(p)
	_check_near("... which cards multiply with the rest of the blow", (hp - _world.enemies.hp[weak]) / _armor(weak), 100.0, 0.3)
	_world_tick()
	_run(p, 0.1)
	_check("the duel is over", p.effects.has(Effects.index_of("revenant_duel")), false)


func _check_duel_lost() -> void:
	var p := _player()
	_tick(p, ["revenant_duel"])
	_run(p, 0.3)
	_check("with nobody there it costs nothing", [int(p.ability_state.revenant_duel[0]), p.mana >= float(p.stats.max_mana) - 0.5], [1, true])
	var slot := _enemy(p, 3.0)
	var other := _enemy(p, 5.0)
	_world.enemies.max_hp[slot] *= 3.0
	_tick(p, ["revenant_duel"])
	_run(p, 0.3)
	_world.enemies.hp[other] = 1.0
	Combat.deal(_world, _ref(p), {"kind": "enemy", "id": other}, 50.0, "physical", 1.0, {})
	_check("another's death is no win", p.items.has("revenant_won"), false)
	for i in roundi(8.2 / DT):
		_tick(p, [])
		_world_tick()
	_world.enemies.hp[slot] = 1.0
	Combat.deal(_world, _ref(p), {"kind": "enemy", "id": slot}, 50.0, "physical", 1.0, {})
	_check("nor its own after the eight seconds", p.items.has("revenant_won"), false)


func _check_levels() -> void:
	for id: String in Revenant.POWER:
		var def: ItemDef = Content.items[id]
		_check("%s says what a level raises" % id, Describe.item_text(def, 1) != "" and def.power > 0.0, true)
	_check("a level makes the cut stronger", Revenant._number("revenant_blade", "damage", 5) > Revenant._number("revenant_blade", "damage", 1), true)


# --- Helpers -----------------------------------------------------------------

func _has_clip(clip: String) -> bool:
	var scene: Node = load("res://mods/core/models/revenant.glb").instantiate()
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
	_world.set_character(p, "revenant")
	p.recompute_stats()
	p.stats["crit_chance"] = 0.0
	p.mana = float(p.stats.max_mana)
	return p


func _floor(p: Player, height: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(120.0, 1.0, 120.0)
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
	_tick(p, ["revenant_blade"])
	_run(p, 0.4 - DT)


func _wide(p: Player) -> void:
	_run(p, 1.0)
	_next_is_wide(p)
	_tick(p, ["revenant_blade"])
	_run(p, 0.5)


## Two cuts have come, and one has met somebody.
func _next_is_wide(p: Player) -> void:
	p.motor.combo = Revenant.Blow.BACK
	p.motor.revenant_ripe = true
	p.motor.revenant_lull = 1.0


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
