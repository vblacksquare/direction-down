extends Node
## The natives' army: the alarm lets it into the director's picks; a shield covers those behind it; the herald
## heals and hurries; the mortar and the stinger announce and hit. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/native_army.gd

const HOME := Vector3(0.0, 0.1, 0.0)
const DT := 1.0 / 30.0

var _world: World
var _p: Player
## Where the player is kept.
var _stand := HOME
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	# The checks act on what they spawn at once: nothing here waits for it to come into the world (enemy_appear.gd).
	Hooks.on("enemy.spawned", func(ctx: Dictionary) -> void: ctx.world.enemies.settle(ctx.enemy))


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check("the base game has no problems", Mods.problems, [])
	_world = World.new()
	_world.is_server = true
	_world.name = "World"
	add_child(_world)
	_world.setup_server(1)
	_flatten()
	_p = _world._create_player(1, "T1", false, HOME)
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	_check_alarm()
	_check_guard()
	_check_herald()
	_check_mortar()
	_check_stinger()
	_check_heights()
	_check_client()
	print("[test] native army: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _flatten() -> void:
	_world.level.heights.fill(0.0)
	_world.enemies.level_changed()


func _check_alarm() -> void:
	var alarms := _world.director.alarms
	var bulwark: EnemyDef = Content.enemies["army_bulwark"]
	var spider: EnemyDef = Content.enemies["spider"]
	_check("the army waits for the alarm", [alarms.allows(bulwark), alarms.allows(spider)], [false, true])
	_world.difficulty = 2.1
	alarms.step(0.1)
	_check("no alarm below its difficulty", alarms.raised, [])
	var picked := {}
	for k in 400:
		var def := _world.director._pick()
		picked[def.id] = true
	_check("the director picks only fauna before it", picked.keys().filter(func(id: String) -> bool:
		return Content.enemies[id].faction == "army"), [])
	_world.difficulty = 2.3
	alarms.step(0.1)
	_check("the alarm goes up past its difficulty", alarms.raised, ["natives"])
	_check("then the army is allowed", alarms.allows(bulwark), true)
	_check("fauna is picked less often", alarms.weight(spider), 0.7)
	picked = {}
	for k in 400:
		picked[_world.director._pick().id] = true
	var army := picked.keys().filter(func(id: String) -> bool: return Content.enemies[id].faction == "army")
	_check("all four of the army are picked", army.size(), 4)
	_check("an alarm goes up once", alarms.raise("natives"), false)
	alarms.reset()
	_check("a new run is quiet again", [alarms.raised, alarms.allows(bulwark)], [[], false])
	_world.difficulty = 1.0


func _spawn(id: String, at: Vector3) -> int:
	return _world.enemies.spawn(id, at, {}, 1.0)


func _clear() -> void:
	_world.enemies.clear()
	_world.enemy_attacks.clear()
	_world.enemy_roles.clear()
	_p.position = HOME
	_p.hp = _p.stats["max_health"]
	_p.alive = true


## Steps the enemies, their attacks and their roles; the player stands still.
func _steps(seconds: float) -> void:
	for k in int(seconds / DT):
		_world.enemies.step(DT)
		_world.enemy_attacks.step(DT)
		_world.enemy_roles.step(DT)
		_world.projectiles.step(DT)
		_p.position = _stand


func _hit(i: int) -> float:
	var before := _world.enemies.hp[i]
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": i}, 10.0, "pure", 1.0, {})
	return before - _world.enemies.hp[i]


func _check_guard() -> void:
	_clear()
	_p.stats["crit_chance"] = 0.0
	# The shield at 8 m in front of the player (who is at 0), looking back at them (+Z is behind the player).
	var guard := _spawn("army_bulwark", Vector3(0.0, 0.0, -8.0))
	_world.enemies.yaw[guard] = PI  # faces +Z, towards the player
	var behind := _spawn("golem", Vector3(0.0, 0.0, -10.5))
	var beside := _spawn("golem", Vector3(5.0, 0.0, -9.0))
	var far := _spawn("golem", Vector3(0.0, 0.0, -16.0))
	_check("a hit from the front is mostly stopped", _hit(guard), 2.5)
	_check("... also at one behind the shield", _hit(behind), 2.5)
	_check("one beside the shield is not covered", _hit(beside), 10.0)
	_check("one far behind is not covered", _hit(far), 10.0)
	_world.enemies.yaw[guard] = 0.0  # turned away
	_check("its back is bare", _hit(guard), 10.0)
	_world.enemies.yaw[guard] = PI
	var before := _world.enemies.hp[guard]
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": guard}, 10.0, "pure", 0.0, {"dot": true})
	_check("damage over time goes through", before - _world.enemies.hp[guard], 10.0)
	_p.position = Vector3(0.0, 0.1, -20.0)
	_check("a hit from behind the line is whole", _hit(behind), 10.0)
	_p.position = HOME
	_world.enemies.kill(guard)
	_check("a fallen shield covers nobody", _hit(behind), 10.0)


func _check_herald() -> void:
	_clear()
	_spawn("army_herald", Vector3(0.0, 0.0, -16.0))
	var hurt := _spawn("golem", Vector3(3.0, 0.0, -16.0))
	_world.enemies.hp[hurt] -= 100.0
	var before := _world.enemies.hp[hurt]
	var rallied := Effects.index_of("rallied")
	var had := false
	for k in 40:
		_steps(0.2)
		had = had or (_world.enemies.fx_mask[hurt] & (1 << rallied)) != 0
	_check("the herald heals its own", _world.enemies.hp[hurt] > before, true)
	_check("... and rallies them", had, true)


func _check_mortar() -> void:
	_clear()
	var warned := [0]
	var on_warn := func(ctx: Dictionary) -> void:
		if ctx.attack == "army_lob":
			warned[0] += 1
	Hooks.on("enemy.telegraph", on_warn)
	var i := _spawn("army_mortar", Vector3(0.0, 0.0, -16.0))
	var hp := _p.hp
	_steps(4.0)
	_check("the mortar announces its shell", warned[0] > 0, true)
	_check("... which hurts who stays", _p.hp < hp, true)
	_check("the mortar keeps its distance", _world.enemies.pos[i].distance_to(_p.position) > 11.0, true)


func _check_stinger() -> void:
	_clear()
	var i := _spawn("army_stinger", Vector3(0.0, 0.0, -10.0))
	var hp := _p.hp
	var low := 99.0
	var high := 0.0
	for k in 150:
		_steps(DT * 2.0)
		low = minf(low, _world.enemies.pos[i].y)
		high = maxf(high, _world.enemies.pos[i].y)
	_check("the stinger flies", high > 3.0, true)
	_check("... comes down to strike", low < 0.6, true)
	_check("... and hurts who stays", _p.hp < hp, true)


## Flyers go as high as their target, strike there, and come down with it; one at its post stays low.
func _check_heights() -> void:
	for id: String in ["wisp", "army_stinger"]:
		var low: float = (Content.enemies[id] as EnemyDef).fly_height
		for high: float in [36.0, 90.0]:
			_clear()
			_stand = HOME + Vector3(0.0, high, 0.0)
			_p.position = _stand
			var i := _spawn(id, Vector3(0.0, 0.0, -10.0))
			var post := _spawn(id, Vector3(30.0, low, 0.0))
			_world.enemies.posts[post] = _world.enemies.pos[post]
			var hp := _p.hp
			var best := INF
			for k in 450:
				_steps(DT * 2.0)
				best = minf(best, absf(_world.enemies.pos[i].y - high - low))
			_check("%s rises to a hero %d m up" % [id, high], best < 1.0, true)
			_check("... and hurts them there", _p.hp < hp, true)
			_check("... one at its post stays low", _world.enemies.pos[post].y < low + 3.0, true)
			_stand = HOME
			_steps(high / EnemyWorld.FLY_MAX_SINK + 5.0)
			_check("... and comes down with them", _world.enemies.pos[i].y < low + 3.0, true)
	_clear()
	_world.enemies.posts.clear()


## What a client shows: the alarm's mark and flares, and the mortar's shell flying into its circle.
func _check_client() -> void:
	var client := World.new()
	client.name = "Client"
	add_child(client)
	client.hud = Hud.new()
	client.add_child(client.hud)
	var view := AlarmView.new()
	client.add_child(view)
	view.setup(client)
	client.alarm_view = view
	client._client_event(["alarm", "natives", false])
	_check("the alarm is shown", [view._marks.keys(), view._flares.size()], [["natives"], 9])
	_check("... and told in words", client.hud._toasts.get_child_count(), 1)
	view._process(0.5)
	view.reset()
	_check("a new run takes the mark away", view._marks.keys(), [])
	client._s_alarms(["natives"])
	_check("one who joins gets the mark alone", [view._marks.keys(), view._flares.size()], [["natives"], 0])

	_clear()
	var i := _spawn("army_mortar", Vector3(0.0, 0.0, -16.0))
	_world.enemy_attacks.cast(Content.enemy_attacks["army_lob"], i, _world.enemies.pos[i])
	var telegraph: Dictionary = _world.enemy_attacks.telegraphs()[0]
	client.boss_view = BossView.new()
	client.add_child(client.boss_view)
	client.boss_view.setup(client)
	client.boss_view.add_telegraph(telegraph)
	var lobs := client.boss_view.find_children("*", "Node3D", true, false).filter(func(n: Node) -> bool: return n is LobView)
	_check("the shell is seen flying", lobs.size(), 1)
	var lob: LobView = lobs[0]
	lob._process(float(telegraph.windup) * 0.5)
	_check("... high on the way", lob._balls[0].position.y > 3.0, true)
	lob._process(float(telegraph.windup))
	_check("... and lands in the circle", lob._balls[0].position.distance_to(telegraph.points[0]) < 0.1, true)


func _check(what: String, got: Variant, want: Variant) -> void:
	var same := str(got) == str(want) if not (got is float or want is float) else is_equal_approx(float(got), float(want))
	if not same:
		_failed += 1
		print("[test] FAILED %s: got %s, want %s" % [what, got, want])
