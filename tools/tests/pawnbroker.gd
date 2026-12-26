extends Node
## The mod mods_src/pawnbroker: the first planet's other boss on a real server-side World: her arrival, her leap, the graphs
## she plots from afar, the sums she sets everybody at once and what comes of a right answer, a wrong one and none, that the debt outlives death but not the
## planet, and that her fall frees whoever she holds. Also the sums themselves: whole numbers, one right answer among
## four. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/pawnbroker.gd

const Heads := preload("res://tools/tests/lib/heads.gd")
const DIR := "res://mods_src/pawnbroker"
const Pawnbroker := preload("res://mods_src/pawnbroker/boss.gd")
const Graph := preload("res://mods_src/pawnbroker/graph.gd")
const Sums := preload("res://mods_src/pawnbroker/sums.gd")
const DT := NetConst.PHYS_DT
const DEBT := "pawn_debt"

var _world: World
var _a: Player
var _b: Player
var _c: Player
var _boss := -1
var _at := Vector3.ZERO
var _frames := 0
var _failed := 0
## Player id -> what the last "pawnbroker.ask" was.
var _asks: Dictionary = {}
var _verdicts: Array = []


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	Mods._activate(ModInfo.from_file(DIR.path_join("mod.json")))
	# The checks act on what they spawn at once: nothing here waits for it to come into the world (enemy_appear.gd).
	Hooks.on("enemy.spawned", func(ctx: Dictionary) -> void: ctx.world.enemies.settle(ctx.enemy))
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	Hooks.on("boss.activate", func(ctx: Dictionary) -> void: ctx.def_id = Pawnbroker.ID)
	Hooks.on("pawnbroker.ask", func(ctx: Dictionary) -> void: _asks[ctx.player.id] = ctx.duplicate())
	# Each blow is checked where it is meant to land; with their heads bosses lead them (warband.gd).
	Heads.off()
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_a = _player(1)
	_b = _player(2)
	_c = _player(3)
	_check_data()
	_check_sums()
	_check_arrival()
	_check_leap()
	_check_graph()
	_check_audit()
	_check_silence()
	_check_debt_lasts()
	_check_hardness()
	_check_hook()
	_check_her_fall()
	_check_next_planet()
	print("[test] pawnbroker: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_data() -> void:
	_check("she waits on the first planet", Pawnbroker.ID in BossFight.bosses(""), true)
	_check("... and on no other", [Pawnbroker.ID in BossFight.bosses("ashen_coast"), Pawnbroker.ID in BossFight.bosses("native_city")],
		[false, false])
	var def: EnemyDef = Content.enemies[Pawnbroker.ID]
	_check("her name and line", [tr(def.name_key), tr(def.boss.line_key) != def.boss.line_key], ["Процентщица", true])
	var anim := EnemyAnim.of(def.model)
	for id: String in ["pawn_arrival", "pawn_lunge", "pawn_sine", "pawn_cosine", "pawn_coins", Pawnbroker.AUDIT]:
		var attack: EnemyAttackDef = Content.enemy_attacks[id]
		_check("%s has a clip" % id, anim.has_own(attack.anim), true)
		_check("... that strikes when the attack does", anim.socket_of(attack.anim).time, attack.windup, 0.05)
	_check("the audit has its loop and its end", [anim.has_own("audit_loop"), anim.has_own("audit_end")], [true, true])
	var coins: EnemyAttackDef = Content.enemy_attacks.pawn_coins
	_check("the coins too, a rap of the axe for each salvo", (anim.clips["coins_loop"] as EnemyAnim.Clip).duration(),
		coins.duration / (coins.salvos.size() - 1), 0.01)
	_check("... and the end of the last fills its recovery", (anim.clips["coins_end"] as EnemyAnim.Clip).duration(), coins.recover, 0.05)
	_check("she bellows, staggers and dies", [anim.has_own("roar"), anim.has_own("stagger"), anim.has_own("death")], [true, true, true])
	for phase: Dictionary in def.boss.phases:
		_check("phase %s is named" % phase.name_key, tr(phase.name_key) != phase.name_key, true)
	_check("the mods are in order", ModCheck.run([]).filter(func(s: String) -> bool: return "pawn" in s or "debt" in s), [])


func _check_sums() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var bad: Array = []
	var kinds := {}
	for hardness in Sums.HARDEST + 1:
		for i in 1500:
			var sum := Sums.make(rng, hardness)
			var offered := Sums.offered(rng, sum)
			kinds[sum.text] = true
			var once := {}
			for n in offered:
				once[n] = true
			if _solved(sum) != float(sum.answer) or offered.count(sum.answer) != 1 or once.size() != Sums.CHOICES \
					or offered.min() <= 0:
				bad.append([hardness, sum, offered])
	_check("4500 sums: whole, right, and answered once among four", bad.slice(0, 3), [])
	_check("... of every kind", kinds.size(), 7)
	for text: String in kinds:
		_check("%s is translated" % text, tr(text) != text, true)


## The same sum worked out from its text's numbers alone.
func _solved(sum: Dictionary) -> float:
	var v: Array = sum.values
	match sum.text:
		"PAWN_ASK_TIMES":
			return float(v[0] * v[1])
		"PAWN_ASK_SHARE":
			return float(v[0]) / v[1]
		"PAWN_ASK_PERCENT":
			return float(v[0]) * v[1] / 100.0
		"PAWN_ASK_WHAT_PERCENT":
			return float(v[0]) * 100.0 / v[1]
		"PAWN_ASK_DEARER":
			return v[0] + float(v[0]) * v[1] / 100.0
		"PAWN_ASK_CHEAPER":
			return v[0] - float(v[0]) * v[1] / 100.0
		"PAWN_ASK_DEBT":
			return float(v[0]) * v[1] / 100.0 * v[2]
	return -1.0


func _check_arrival() -> void:
	var fight := _world.boss_fight
	_at = fight.point()
	_place(_a, _at + Vector3(2.0, 0.0, 0.0))
	_place(_b, _at + Vector3(30.0, 0.0, 0.0))
	_place(_c, _at + Vector3(0.0, 0.0, 34.0))
	_check("activated", fight.try_activate(_a), true)
	_tick(3.6)
	_check("she has arrived", [fight.stage, fight.def_id, fight.phase], ["fight", Pawnbroker.ID, 1])
	_check("... and flung who stood there", _hurt(_a) and (_flat(_a.position - _at) > 4.0 or _a.velocity.length() > 5.0), true)
	_check("... and nobody else", [_hurt(_b), _hurt(_c)], [false, false])
	_boss = fight.slot
	_at = _world.enemies.pos[_boss]


func _check_leap() -> void:
	_rest()
	_place(_a, _at + Vector3(20.0, 0.0, 0.0))
	_cast("pawn_lunge")
	_tick(1.45)
	_check("she comes down where the nearest one stood", _flat(_world.enemies.pos[_boss] - (_at + Vector3(20.0, 0.0, 0.0))) < 1.5, true)
	_check("... and hurts and flings them", _hurt(_a) and _a.velocity.length() > 5.0, true)
	_rest()
	_place(_a, _at + Vector3(20.0, 0.0, 0.0))
	_cast("pawn_lunge")
	_tick(0.5)
	_place(_a, _at + Vector3(20.0, 0.0, 9.0))
	_tick(1.0)
	_check("... but not one who got out of the way", _hurt(_a), false)


func _check_graph() -> void:
	var bad: Array = []
	for d in range(9, 53):
		for fn: String in ["sin", "cos"]:
			var def: EnemyAttackDef = Content.enemy_attacks["pawn_sine" if fn == "sin" else "pawn_cosine"]
			var t := {"length": def.length, "width": def.width, "values": def.values.duplicate()}
			t.values.k = Graph.scale_for(d, def.values.amplitude, def.width)
			if Geometry2D.triangulate_polygon(Graph.outline(t)[0]).is_empty() or (fn == "sin" and absf(Graph.across(t, d)) > 0.01):
				bad.append([d, fn, t.values.k])
	_check("the sine goes through a target at any distance, both lines can be drawn", bad, [])
	_rest()
	_plot(0.7)
	_check("nobody is hurt while she draws", _hurt(_a), false)
	var first: Dictionary = _telegraph()
	_tick(0.1)
	_check("whoever stood still is hit by the sine", _hurt(_a), true)
	var second: Dictionary = _telegraph()
	_check("... and the cosine follows at once, in the same axes", [second.attack, second.values.k, second.yaw],
		["pawn_cosine", first.values.k, first.yaw])
	_tick(0.6)
	_check("... and that is all", _busy(), false)
	# Where the two lines are farthest from each other on the axis.
	var k: float = first.values.k
	_rest()
	_plot(0.3)
	_place(_a, _at + Vector3(20.0 + PI / k * 0.25, 0.0, 0.0))
	_tick(1.2)
	_check("two steps back, between the lines: safe from both", _hurt(_a), false)
	_rest()
	_plot(0.3)
	_place(_a, _on_graph(second, 20.0))
	_tick(0.5)
	_check("aside: the sine passes", _hurt(_a), false)
	_tick(0.6)
	_check("... and the cosine is there", _hurt(_a), true)
	_rest()
	_plot(0.72)
	_a.teleport(_a.position + Vector3(0.0, 1.3, 0.0))
	_tick(0.05)
	_check("a jump clears a line", [_telegraph().attack, _hurt(_a)], ["pawn_cosine", false])


## One player 20 m before her, the others behind her, and she has been plotting for this many seconds.
func _plot(seconds: float) -> void:
	_place(_a, _at + Vector3(20.0, 0.0, 0.0))
	_place(_b, _at + Vector3(-30.0, 0.0, 0.0))
	_cast("pawn_sine")
	_tick(seconds)


func _telegraph() -> Dictionary:
	return _world.enemy_attacks.casts[-1].telegraph


## The place on the graph `x` metres along its axis.
func _on_graph(t: Dictionary, x: float) -> Vector3:
	return (t.points[0] as Vector3) + PlayerMotor.aim_dir(t.yaw, 0.0) * x + PlayerMotor.aim_dir(t.yaw - PI / 2.0, 0.0) * Graph.across(t, x)


func _check_audit() -> void:
	_rest()
	_audit()
	_check("everybody is asked, however far", [_asks.size(), _held(1), _held(2), _held(3)], [3, true, true, true])
	_check("... out of harm's way", _world.ref_invulnerable({"kind": "player", "id": 1}), true)
	_check("the first round is the easiest", _asks[1].hardness, 0)
	var scene := _scene_of(2)
	var step: Dictionary = _world.scenes._playing[scene].steps[0]
	_check("four answers and a clock", [(step.choices as Array).size(), float(step.time) > 5.0], [4, true])
	_check("... that do not give the right one away", step.choices.any(func(c: Dictionary) -> bool: return c.size() != 2), false)
	_answer(1, true)
	_tick(0.1)
	_check("right: free at once, nothing owed", [_held(1), _owes(1)], [false, 0])
	_check("... and she still waits for the others", [_busy(), _held(2)], [true, true])
	var hp: float = _world.enemies.hp[_boss]
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": _boss}, 50.0, "pure", 0.0)
	_check("... and can be hit meanwhile", _world.enemies.hp[_boss] < hp, true)
	_answer(2, false)
	_tick(0.1)
	_check("wrong: a debt", [_held(2), _owes(2)], [false, 1])
	_check("... that takes a tenth of the damage", _stat(_b, "damage_pct"), -10.0, 0.01)
	_answer(3, true)
	_tick(0.1)
	_check("the last one answered: she lets go", _busy(), false)
	_check("... and is free after her recovery", _world.enemies.rooted[_boss] <= 1.01, true)


func _check_silence() -> void:
	_rest()
	_audit()
	var seconds: float = _asks[1].time
	_answer(1, true)
	_answer(3, true)
	_tick(seconds + 1.0)
	_check("a silent one is still held just after the time", _held(2), true)
	_tick(1.0)
	_check("... and then owes one more", [_held(2), _owes(2)], [false, 2])
	_check("... and she stops waiting", _busy(), false)
	for i in 6:
		_rest()
		_audit()
		_answer(1, true)
		_answer(2, false)
		_answer(3, true)
		_tick(0.1)
	_check("the debt has a limit", _owes(2), Pawnbroker.MOST_DEBT)


func _check_debt_lasts() -> void:
	_rest()
	_tick(30.0)
	_check("the debt does not run out", _owes(2), Pawnbroker.MOST_DEBT)
	Combat.deal(_world, {"kind": "none", "id": 0}, {"kind": "player", "id": 2}, 1.0e6, "pure", 0.0)
	_check("dead: no effects", [_b.alive, _owes(2)], [false, 0])
	_world.revive_player({"kind": "player", "id": 2})
	_tick(6.0)
	_check("back again: still in debt", [_b.alive, _owes(2)], [true, Pawnbroker.MOST_DEBT])
	_check("... and nobody else is", [_owes(1), _owes(3)], [0, 0])


func _check_hardness() -> void:
	_rest()
	_world.enemies.hp[_boss] = _world.enemies.max_hp[_boss] * 0.4
	_world.boss_fight.step(DT)
	_check("under half her health: the second phase", _world.boss_fight.phase, 2)
	_audit()
	_check("... harder sums and less time", [_asks[1].hardness > 0, float(_asks[1].time) < 16.0], [true, true])
	for peer in [1, 2, 3]:
		_answer(peer, true)
	_tick(0.1)


func _check_hook() -> void:
	_rest()
	var own := func(ctx: Dictionary) -> void:
		ctx.text = "MY_QUESTION"
		ctx.choices = ["yes", "no"]
		ctx.right = 1
		ctx.cancel = ctx.player.id == 3
	Hooks.on("pawnbroker.ask", own)
	var before := [_owes(1), _owes(3)]
	_audit()
	Hooks.off("pawnbroker.ask", own)
	_check("a mod may let somebody off", [_held(1), _held(3)], [true, false])
	_choose(1, "answer_0")
	_choose(2, "answer_1")
	_tick(0.1)
	_check("... and ask its own question", [_owes(1) - before[0], _owes(3) - before[1]], [1, 0])


func _check_her_fall() -> void:
	_rest()
	var before := [_owes(1), _owes(2), _owes(3)]
	_audit()
	Combat.deal(_world, {"kind": "none", "id": 0}, {"kind": "enemy", "id": _boss}, 1.0e7, "pure", 0.0)
	_tick(0.1)
	_check("she falls: everybody is free and nobody owes more", [_held(1), _held(2), _held(3), [_owes(1), _owes(2), _owes(3)]],
		[false, false, false, before])
	_check("... and the ship is called", _world.evacuation.stage != "idle", true)


func _check_next_planet() -> void:
	_check("somebody still owes", _owes(2) > 0, true)
	Hooks.emit("level.changed", {"world": _world})
	_b.reset_status()
	Hooks.emit("player.revived", {"world": _world, "player": {"kind": "player", "id": 2}, "by": {"kind": "none"}})
	_tick(2.0)
	_check("the next planet knows nothing of it", _owes(2), 0)


# --- Tools -------------------------------------------------------------------


func _player(peer: int) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, Vector3(0.0, 0.1, 0.0))
	_world.set_character(p, "")
	p.hp = p.stats.max_health
	_world.ready_peers[peer] = true
	return p


func _place(p: Player, at: Vector3) -> void:
	p.teleport(Vector3(at.x, _world.level.height_at(at.x, at.z), at.z))


## Everybody whole, spread out round her, nothing under way, and she starts nothing by herself.
func _rest() -> void:
	_world.scenes.stop()
	_world.enemy_attacks.end_casts()
	for c: Dictionary in _world.enemy_attacks.carriers.values():
		c.busy = 0.0
		c.wait = 1000.0
	var e := _world.enemies
	e.pos[_boss] = _at
	e.rooted[_boss] = 0.0
	e.hp[_boss] = e.max_hp[_boss] if _world.boss_fight.phase < 2 else e.hp[_boss]
	var where := {_a: Vector3(10.0, 0.0, 0.0), _b: Vector3(0.0, 0.0, 30.0), _c: Vector3(-28.0, 0.0, 0.0)}
	for p: Player in where:
		_place(p, _at + where[p])
		p.velocity = Vector3.ZERO
		if p.alive:
			p.hp = p.stats.max_health


func _cast(id: String) -> void:
	_world.enemy_attacks.cast(Content.enemy_attacks[id], _boss, _world.enemies.pos[_boss])


## Calls the debts in and waits for the blow.
func _audit() -> void:
	_asks.clear()
	_cast(Pawnbroker.AUDIT)
	_tick(2.1)


func _tick(seconds: float) -> void:
	for k in roundi(seconds / DT):
		_world._server_tick(DT)


func _scene_of(peer: int) -> int:
	var asked: Dictionary = _mod()._asked
	for id: int in asked:
		if asked[id].peer == peer:
			return id
	return 0


func _held(peer: int) -> bool:
	return _scene_of(peer) != 0 and _world.scenes.playing(_scene_of(peer))


func _answer(peer: int, right: bool) -> void:
	var asked: Dictionary = _mod()._asked[_scene_of(peer)]
	var answer := int(str(asked.answer).trim_prefix("answer_"))
	_choose(peer, "answer_%d" % (answer if right else (answer + 1) % Sums.CHOICES))


func _choose(peer: int, choice: String) -> void:
	var id := _scene_of(peer)
	_world.scenes.take_choice(peer, id, 0, choice)
	_world.scenes.finished(peer, id)


func _busy() -> bool:
	return _world.enemy_attacks.casts.any(func(c: Dictionary) -> bool: return c.slot == _boss)


func _owes(peer: int) -> int:
	return Effects.stacks(_world, {"kind": "player", "id": peer}, DEBT)


## What the effects on a player do to a stat.
func _stat(p: Player, key: String) -> float:
	var out := 0.0
	for e: int in p.effects:
		out += float(Effects.defs()[e].stats.get(key, 0.0)) * int(p.effects[e][1])
	return out


func _mod() -> Pawnbroker:
	for instance: ModBase in Mods._instances:
		if instance.info.id == "pawnbroker":
			return instance.boss
	return null


func _hurt(p: Player) -> bool:
	return p.hp < p.stats.max_health - 0.5


func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool
	if tolerance > 0.0:
		ok = absf(float(got) - float(want)) <= tolerance
	else:
		ok = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
