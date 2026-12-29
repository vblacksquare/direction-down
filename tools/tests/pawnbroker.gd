extends Node
## The mod mods_src/pawnbroker: the first planet's other boss on a real server-side World. She has one phase; every attack
## of hers strikes and can be got away from: the sweep, the leap, the graphs and their sliding, the coins (up in the air
## too), the calling in of what lies and the sums. Her coins: where they come from, that they grow, what taking them pays.
## How she picks, that she walks while she plots, that the debt outlives death but not the planet, and that her fall frees
## whoever she holds and takes what she left. Also the sums themselves: whole numbers, one right answer among four.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/pawnbroker.gd

const Heads := preload("res://tools/tests/lib/heads.gd")
const DIR := "res://mods_src/pawnbroker"
const Pawnbroker := preload("res://mods_src/pawnbroker/boss.gd")
const Graph := preload("res://mods_src/pawnbroker/graph.gd")
const Coins := preload("res://mods_src/pawnbroker/coins.gd")
const Sums := preload("res://mods_src/pawnbroker/sums.gd")
const DT := NetConst.PHYS_DT
const DEBT := "pawn_debt"
## All she has a clip for, in the order she learnt them.
const CLIPPED := ["pawn_arrival", "pawn_sweep", "pawn_lunge", "pawn_sine", "pawn_cosine", "pawn_coins", "pawn_collect", "pawn_audit"]

var _world: World
var _a: Player
var _b: Player
var _c: Player
var _boss := -1
var _at := Vector3.ZERO
var _frames := 0
var _failed := 0
## She chooses nothing by herself: the checks cast what they are about. Off where her choosing is the check.
var _quiet := true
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
	Hooks.on("boss.choose", func(ctx: Dictionary) -> void:
		if _quiet:
			ctx.scores.clear())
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
	_check_sweep()
	_check_leap()
	_check_graph()
	_check_slide()
	_check_walk()
	_check_volley()
	_check_coins()
	_check_collect()
	_check_choice()
	_check_audit()
	_check_silence()
	_check_debt_lasts()
	_check_paying()
	_check_hardness()
	_check_hook()
	_check_one_phase()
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
	for id: String in CLIPPED:
		var attack: EnemyAttackDef = Content.enemy_attacks[id]
		_check("%s has a clip" % id, anim.has_own(attack.anim), true)
		_check("... that strikes when the attack does", anim.socket_of(attack.anim).time, attack.windup, 0.05)
	for id: String in ["pawn_sweep", "pawn_lunge", "pawn_collect"]:
		var attack: EnemyAttackDef = Content.enemy_attacks[id]
		_check("... and %s's is as long as the attack" % id, (anim.clips[attack.anim] as EnemyAnim.Clip).duration(),
			attack.windup + attack.recover, 0.05)
	_check("the audit has its loop and its end", [anim.has_own("audit_loop"), anim.has_own("audit_end")], [true, true])
	var coins: EnemyAttackDef = Content.enemy_attacks.pawn_coins
	_check("the coins too, a rap of the axe for each salvo", (anim.clips["coins_loop"] as EnemyAnim.Clip).duration(),
		coins.duration / (coins.salvos.size() - 1), 0.01)
	_check("... and the end of the last fills its recovery", (anim.clips["coins_end"] as EnemyAnim.Clip).duration(), coins.recover, 0.05)
	_check("she bellows, staggers and dies", [anim.has_own("roar"), anim.has_own("stagger"), anim.has_own("death")], [true, true, true])
	_check("one phase, without a name", [def.boss.phases.size(), def.boss.phases[0].has("name_key")], [1, false])
	var carried: Array = []
	for item: String in def.boss.phases[0].items:
		carried.append_array(Content.items[item].enemy_attacks)
	for id: String in ["pawn_sweep", "pawn_lunge", "pawn_sine", "pawn_coins", "pawn_collect", "pawn_audit"]:
		_check("... in which she has %s" % id, id in carried, true)
	var too_hard: Array = []
	for id: String in CLIPPED + [Graph.RUN]:
		var attack: EnemyAttackDef = Content.enemy_attacks[id]
		# Written without her own 30%, but for the one that is nobody's, where it is written in.
		var written := attack.damage / (1.3 if id == Graph.RUN else 1.0)
		if written > (25.0 if attack.windup <= 1.1 else 32.0):
			too_hard.append([id, written, attack.windup])
	_check("nothing of hers hits harder than the rules allow", too_hard, [])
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
	_check("... on a circle grown with her", Content.enemy_attacks.pawn_arrival.grows, true)
	_check("... and flung who stood there", _hurt(_a) and (_flat(_a.position - _at) > 4.0 or _a.velocity.length() > 5.0), true)
	_check("... and nobody else", [_hurt(_b), _hurt(_c)], [false, false])
	_boss = fight.slot
	_at = _world.enemies.pos[_boss]
	_check("coins lie round where she came down", _mod().coins.of(_boss).size() >= 3, true)


func _check_sweep() -> void:
	_rest()
	_place(_a, _at + Vector3(7.0, 0.0, 0.0))
	_cast("pawn_sweep")
	_tick(0.8)
	_check("the sweep is shown before it lands", _hurt(_a), false)
	_tick(0.2)
	_check("... and takes whoever stands by her", [_hurt(_a), _a.velocity.length() > 5.0], [true, true])
	_rest()
	_place(_a, _at + Vector3(7.0, 0.0, 0.0))
	_cast("pawn_sweep")
	_tick(0.87)
	_a.teleport(_a.position + Vector3(0.0, 1.3, 0.0))
	_tick(0.06)
	_check("... but not one who jumps it", _hurt(_a), false)
	_rest()
	_place(_a, _at + Vector3(7.0, 0.0, 0.0))
	_cast("pawn_sweep")
	_tick(0.3)
	_place(_a, _at + Vector3(-7.0, 0.0, 0.0))
	_tick(0.8)
	_check("... or gets behind her", _hurt(_a), false)
	_rest()
	_place(_a, _at + Vector3(7.0, 0.0, 0.0))
	_cast("pawn_sweep")
	_tick(0.3)
	_place(_a, _at + Vector3(13.0, 0.0, 0.0))
	_tick(0.8)
	_check("... or backs out of its reach", _hurt(_a), false)


func _check_leap() -> void:
	_rest()
	_place(_a, _at + Vector3(20.0, 0.0, 0.0))
	_cast("pawn_lunge")
	_tick(1.45)
	_check("coins come up round the crater", _mod().coins.of(_boss).size(), 3)
	_check("... where the blow itself does not reach", _mod().coins.of(_boss).all(func(id: int) -> bool:
		return _flat(_mod().coins.lying[id].at - (_at + Vector3(20.0, 0.0, 0.0))) > 5.5), true)
	_check("her axe is stuck: she stands for a while", _world.enemies.rooted[_boss] > 1.5, true)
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


## After the cosine both lines slide along their axis.
func _check_slide() -> void:
	_rest()
	_plot(0.3)
	var k: float = _telegraph().values.k
	var between := _at + Vector3(20.0 + PI / k * 0.25, 0.0, 0.0)
	_place(_a, between)
	_tick(1.2)
	_check("the lines go on: they slide", [_sliding(), _hurt(_a)], [1, false])
	_tick(0.55)
	_check("... showing where they are before they strike", _hurt(_a), false)
	_tick(3.6)
	_check("... and sweep over the place that was safe", _hurt(_a), true)
	_check("... and are gone after a few seconds", _sliding(), 0)
	_rest()
	_plot(0.3)
	_place(_a, between)
	_tick(1.2)
	for i in 260:
		_a.teleport(Vector3(between.x, _world.level.height_at(between.x, between.z) + 3.0, between.z))
		_tick(1.0 / 60.0)
	_check("... but not one who is above them", [_hurt(_a), _sliding()], [false, 0])


## Lines that are on, nobody's casts.
func _sliding() -> int:
	return _world.enemy_attacks.casts.filter(func(c: Dictionary) -> bool: return c.telegraph.attack == Graph.RUN).size()


## She walks while she plots, and not while she winds up a leap.
func _check_walk() -> void:
	_rest()
	_place(_a, _at + Vector3(24.0, 0.0, 0.0))
	_place(_b, _at + Vector3(-40.0, 0.0, 0.0))
	_cast("pawn_sine")
	var yaw: float = _world.enemies.yaw[_boss]
	_tick(0.6)
	_check("she walks while she plots", _flat(_world.enemies.pos[_boss] - _at) > 0.4, true)
	_check("... looking where she began", absf(angle_difference(_world.enemies.yaw[_boss], yaw)) < 0.1, true)
	_rest()
	_place(_a, _at + Vector3(24.0, 0.0, 0.0))
	_cast("pawn_lunge")
	_tick(0.6)
	_check("... but stands to draw the axe back", _flat(_world.enemies.pos[_boss] - _at) < 0.2, true)


## A volley of her coins, one salvo, at one who hangs 12 m up.
func _check_volley() -> void:
	var def: EnemyAttackDef = Content.enemy_attacks.pawn_coins
	_rest()
	_hang(_a, Vector3(20.0, 12.0, 0.0), 0.0)
	_cast("pawn_coins")
	_hang(_a, Vector3(20.0, 12.0, 0.0), def.windup + def.duration + 2.0)
	_check("her coins reach one who hangs 12 m up", _hurt(_a), true)
	_rest()
	var lay := _mod().coins.of(_boss).size()
	_hang(_a, Vector3(20.0, 0.5, 0.0), 0.0)
	_cast("pawn_coins")
	_hang(_a, Vector3(20.0, 0.5, 0.0), def.windup + 0.05)
	# Each salvo is aimed at where one was as it left: a step aside, and it lands where one is no longer.
	var each: float = def.duration / (def.salvos.size() - 1)
	for i in def.salvos.size():
		_hang(_a, Vector3(20.0, 0.5, 14.0 * (i + 1)), each)
	_hang(_a, Vector3(20.0, 0.5, 60.0), 1.5)
	_check("... and miss one who changes their way", _hurt(_a), false)
	_check("... and what misses lies where it fell", _mod().coins.of(_boss).size() > lay, true)


## Keeps a player at `off` from her for `seconds`.
func _hang(p: Player, off: Vector3, seconds: float) -> void:
	var at := _at + off
	at.y = _world.level.height_at(at.x, at.z) + off.y
	p.teleport(at)
	for k in roundi(seconds / DT):
		p.teleport(at)
		_world._server_tick(DT)


func _check_coins() -> void:
	var coins: Coins = _mod().coins
	_rest()
	var there := _at + Vector3(12.0, 0.0, 6.0)
	var id := coins.drop(_world, _boss, there)
	_check("a coin lies, worth one", [id > 0, coins.lying[id].level, coins.worth(_boss)], [true, 0, 1])
	_check("... and the clients are told", coins.state.values().has(str(id)), true)
	_check("another does not come to lie on it", coins.drop(_world, _boss, there + Vector3(0.5, 0.0, 0.0)), 0)
	_tick(7.1)
	_check("after a while it is worth two", coins.worth(_boss), 2)
	_tick(8.0)
	_check("... and at last four", coins.worth(_boss), 4)
	_mod()._purses.clear()
	_place(_a, there)
	_tick(0.1)
	_check("whoever walks over it takes it", [coins.of(_boss).size(), coins.state.values().has(str(id))], [0, false])
	_check("... into their purse", _mod()._purses.get(_a.player_name, 0), 4)
	_rest()
	var many := 0
	for i in 20:
		many += 1 if coins.drop(_world, _boss, _at + PlayerMotor.aim_dir(TAU * i / 20.0, 0.0) * 18.0) > 0 else 0
	_check("only so many lie at once", [many, coins.lying.size()], [Coins.MOST, Coins.MOST])


func _check_collect() -> void:
	var coins: Coins = _mod().coins
	var def: EnemyAttackDef = Content.enemy_attacks.pawn_collect
	var from := _at + Vector3(20.0, 0.0, 0.0)
	var halfway := _at + Vector3(10.0, 0.0, 0.0)
	_rest()
	coins.drop(_world, _boss, from)
	_place(_a, halfway)
	_cast("pawn_collect")
	_check("she calls them: a coin called cannot be taken", [coins.of(_boss).size(), coins.lying.size()], [0, 1])
	_tick(def.windup - 0.1)
	_check("... and the lines are shown before anything strikes", _hurt(_a), false)
	_tick(0.2)
	_check("... then whoever stands between a coin and her is hit", _hurt(_a), true)
	_check("... and the coin is hers again", coins.lying.size(), 0)
	var plain: float = _a.stats.max_health - _a.hp
	_rest()
	coins.drop(_world, _boss, from, 2)
	_place(_a, halfway)
	_cast("pawn_collect")
	_tick(def.windup + 0.1)
	_check("a grown coin hits harder", _a.stats.max_health - _a.hp > plain + 5.0, true)
	_rest()
	coins.drop(_world, _boss, from)
	_place(_a, halfway)
	_cast("pawn_collect")
	_tick(0.3)
	_place(_a, halfway + Vector3(0.0, 0.0, 5.0))
	_tick(def.windup)
	_check("a step out of the line and it misses", _hurt(_a), false)
	_rest()
	var id := coins.drop(_world, _boss, from)
	_cast("pawn_collect")
	_tick(0.3)
	_world.enemy_attacks.end_casts()
	_tick(0.1)
	_check("called off, the coin lies again", [coins.of(_boss), coins.lying.has(id)], [[id], true])


## What she is offered and what she makes of it (the hook "boss.choose").
func _check_choice() -> void:
	var coins: Coins = _mod().coins
	_rest()
	_place(_a, _at + Vector3(7.0, 0.0, 0.0))
	var born: float = _mod()._born[_boss]
	_mod()._born[_boss] = _world.run_time
	var scores := _offer()
	_check("she does not call the debts in at once", scores.has("pawn_audit"), false)
	_check("... nor coins that are not there", scores.has("pawn_collect"), false)
	_check("one at her legs gets the axe", scores.pawn_sweep > 1.5, true)
	_mod()._born[_boss] = _world.run_time - Pawnbroker.FIRST_AUDIT - 1.0
	for i in 3:
		coins.drop(_world, _boss, _at + Vector3(15.0, 0.0, 6.0 * i), 2)
	scores = _offer()
	_check("later she does, before anything else", scores.keys().all(func(id: String) -> bool:
		return id == "pawn_audit" or float(scores[id]) < float(scores.get("pawn_audit", 0.0))), true)
	_check("... and wants the coins back, the more the more they are worth", scores.get("pawn_collect", 0.0) > 1.5, true)
	_hang(_a, Vector3(20.0, 12.0, 0.0), 0.02)
	scores = _offer()
	_check("at one in the air she throws coins", scores.pawn_coins > 1.5, true)
	_mod()._born[_boss] = born


## Offers her every attack at 1, as her head would, and returns what is left of the offer.
func _offer() -> Dictionary:
	var scores := {}
	var targets := {}
	for id: String in ["pawn_sweep", "pawn_lunge", "pawn_sine", "pawn_coins", "pawn_collect", "pawn_audit"]:
		scores[id] = 1.0
		targets[id] = 1
	_quiet = false
	Hooks.emit("boss.choose", {"world": _world, "enemy": _boss, "def_id": Pawnbroker.ID, "last": "", "scores": scores,
		"targets": targets})
	_quiet = true
	return scores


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


## Her own coins pay the debts.
func _check_paying() -> void:
	var coins: Coins = _mod().coins
	_rest()
	_mod()._purses.clear()
	var owed := _owes(2)
	var there := _at + Vector3(14.0, 0.0, 8.0)
	coins.drop(_world, _boss, there, 1)
	_place(_b, there)
	_tick(0.1)
	_check("two of the four: nothing paid yet", [_owes(2), _mod()._purses.get(_b.player_name, 0)], [owed, 2])
	coins.drop(_world, _boss, there, 1)
	_tick(0.1)
	_check("four: one debt less", [_owes(2), _mod()._purses.get(_b.player_name, 0)], [owed - 1, 0])
	_check("... and the damage comes back with it", _stat(_b, "damage_pct"), -10.0 * (owed - 1), 0.01)
	coins.drop(_world, _boss, there, 2)
	coins.drop(_world, _boss, there + Vector3(3.0, 0.0, 0.0), 2)
	_tick(0.1)
	_place(_b, there + Vector3(3.0, 0.0, 0.0))
	_tick(0.1)
	_check("more pays more", _owes(2), owed - 3)
	_rest()
	var before := _owes(1)
	_mod()._purses[_a.player_name] = 4
	_audit()
	_answer(1, false)
	_answer(2, true)
	_answer(3, true)
	_tick(0.1)
	_check("a full purse pays a wrong answer", [_owes(1), _mod()._purses[_a.player_name]], [before, 0])


func _check_hardness() -> void:
	_rest()
	var born: float = _mod()._born[_boss]
	_mod()._born[_boss] = _world.run_time
	_check("a new fight: the easiest sums, but not for one deep in debt",
		[_mod().hardness_of(_world, _boss, 1), _mod().hardness_of(_world, _boss, 2)], [0, 1 if _owes(2) >= 2 else 0])
	_check("(who is deep in it)", _owes(2) >= 2, true)
	_mod()._born[_boss] = _world.run_time - 61.0
	_audit()
	_check("a minute in: harder sums and less time", [_asks[1].hardness, float(_asks[1].time) < 13.0], [1, true])
	for peer in [1, 2, 3]:
		_answer(peer, true)
	_tick(0.1)
	_mod()._born[_boss] = born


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


## From full health to none she has one phase.
func _check_one_phase() -> void:
	_rest()
	var seen := {}
	for share: float in [1.0, 0.75, 0.5, 0.3, 0.1, 0.01]:
		_world.enemies.hp[_boss] = _world.enemies.max_hp[_boss] * share
		_world.boss_fight.step(DT)
		seen[_world.boss_fight.phase] = true
	_check("one phase to the end", seen.keys(), [1])
	_world.enemies.hp[_boss] = _world.enemies.max_hp[_boss]


func _check_her_fall() -> void:
	_rest()
	var coins: Coins = _mod().coins
	coins.drop(_world, _boss, _at + Vector3(12.0, 0.0, 6.0))
	_plot(1.6)
	_check("(lines are sliding, coins lie)", [_sliding(), coins.lying.size() > 0], [1, true])
	_world.scenes.stop()
	var before := [_owes(1), _owes(2), _owes(3)]
	_audit()
	Combat.deal(_world, {"kind": "none", "id": 0}, {"kind": "enemy", "id": _boss}, 1.0e7, "pure", 0.0)
	_tick(0.1)
	_check("she falls: everybody is free and nobody owes more", [_held(1), _held(2), _held(3), [_owes(1), _owes(2), _owes(3)]],
		[false, false, false, before])
	_check("... and the ship is called", _world.evacuation.stage != "idle", true)
	_check("... and nothing of hers is left: no lines, no coins", [_sliding(), coins.lying.size(), coins.state.values()], [0, 0, {}])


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
	_mod().coins.clear()
	for c: Dictionary in _world.enemy_attacks.carriers.values():
		c.busy = 0.0
		c.wait = 1000.0
	var e := _world.enemies
	e.pos[_boss] = _at
	e.rooted[_boss] = 0.0
	e.hp[_boss] = e.max_hp[_boss]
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
