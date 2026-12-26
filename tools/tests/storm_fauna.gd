extends Node
## The fauna of Storm Roost. The storm moth: a creature of that planet and no other, with its model, clips and sockets;
## it calls lightning on where its target stood, which a step aside dodges and a jump does not; moths take turns; struck
## while it calls it drops low; killed, it takes the call with it. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/storm_fauna.gd

const PLANET := "storm_roost"
const MOTH := "storm_moth"
const DT := 1.0 / 30.0
const SEED := 2

var _world: World
var _p: Player
var _spot := Vector3.ZERO
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")
	_world = World.new()
	_world.name = "World"
	add_child(_world)
	_world.setup_server(SEED)
	_world.set_physics_process(false)
	_world.set_process(false)
	_world.set_rule("enemy_mood_time", 0.0, "test")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	set_physics_process(false)
	_check("the mods have no problems", Mods.check(), [] as Array[String])
	_p = _world._create_player(1, "T1", false, Vector3(0.0, 0.1, 0.0))
	_p.set_process(false)
	_p.set_physics_process(false)
	_spot = _flat()
	_check_registry()
	_check_model()
	_check_call()
	_check_turns()
	_check_drop()
	print("[test] storm_fauna: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_registry() -> void:
	var def: EnemyDef = Content.enemies.get(MOTH)
	_check("the moth is a creature with a model, a name and a line", [def != null and def.faction == "fauna",
		def != null and ResourceLoader.exists(def.model), tr("ENEMY_STORM_MOTH") != "ENEMY_STORM_MOTH",
		tr("ENEMY_STORM_MOTH_LORE") != "ENEMY_STORM_MOTH_LORE"], [true, true, true, true])
	_check("its sounds say what they are", ["CAPTION_STORM_GATHER", "CAPTION_STORM_STRIKE"].filter(
		func(k: String) -> bool: return tr(k) == k), [])
	_check("it flies", def.fly_height > 0.0, true)
	_check("it lives on its planet, and not on the first", [Fauna.of(PLANET).get(MOTH, 0.0) > 0.0,
		Fauna.of("").has(MOTH)], [true, false])


func _check_model() -> void:
	var baked: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://mods/core/models/storm_moth.anim.json"))
	_check("the model has its clips", ["idle", "move", "call", "attack", "appear", "stagger"].filter(
		func(c: String) -> bool: return not (baked.clips as Dictionary).has(c)), [])
	var call: EnemyAttackDef = Content.enemy_attacks["storm_call"]
	_check("the call plays its clip and lands as the staff comes down", [call.anim,
		absf(float(baked.sockets.call.time) - call.windup) < 0.05], ["call", true])
	_check("there is a socket for the sweep", (baked.sockets as Dictionary).has("strike"), true)


func _check_call() -> void:
	# A step aside, a stand, and high in the air: who is hurt.
	for way: Array in [["stands", Vector3.ZERO], ["steps aside", Vector3(0.0, 0.0, 4.5)], ["is high in the air",
			Vector3(0.0, 12.0, 0.0)]]:
		_clear()
		_place(_spot)
		var slot := _spawn(_spot + Vector3(12.0, 0.0, 0.0))
		var t := _until_cast(slot)
		if way[0] == "stands":
			_check("it calls from afar, on where the player stands", [t.is_empty(),
				not t.is_empty() and (t.points[0] as Vector3).distance_to(_p.position) < 0.6], [false, true])
		if t.is_empty():
			continue
		var full := _p.hp
		_step(1.0)
		_check("nothing falls while it calls", _p.hp, full)
		_p.position += way[1]
		_step(1.0)
		_check("who %s is %s" % [way[0], "missed" if way[0] == "steps aside" else "hit"], _p.hp < full,
			way[0] != "steps aside")


func _check_turns() -> void:
	_clear()
	_place(_spot)
	for offset: Vector3 in [Vector3(12.0, 0.0, 0.0), Vector3(-12.0, 0.0, 0.0), Vector3(0.0, 0.0, 12.0)]:
		_spawn(_spot + offset)
	var seen := {}
	var starts: Array[float] = []
	var callers := {}
	_step(12.0, func() -> void:
		_p.hp = float(_p.stats["max_health"])
		for c: Dictionary in _world.enemy_attacks.casts:
			if c.def.id == "storm_call" and not seen.has(c.telegraph.id):
				seen[c.telegraph.id] = true
				starts.append(_world.run_time)
				callers[c.slot] = true)
	var closest := 1.0e6
	for i in range(1, starts.size()):
		closest = minf(closest, starts[i] - starts[i - 1])
	var windup: float = Content.enemy_attacks["storm_call"].windup
	_check("three moths all get to call", callers.size(), 3)
	_check("... one at a time, with a breath after each blow", closest >= windup + 1.0, true)


func _check_drop() -> void:
	_clear()
	_place(_spot)
	var slot := _spawn(_spot + Vector3(12.0, 0.0, 0.0))
	var t := _until_cast(slot)
	var e := _world.enemies
	var high := e.pos[slot].y - _world.level.height_at(e.pos[slot].x, e.pos[slot].z)
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": slot}, 5.0, "pure", 0.0)
	var full := _p.hp
	_step(0.8)
	var low := e.pos[slot].y - _world.level.height_at(e.pos[slot].x, e.pos[slot].z)
	_check("struck while it calls, it drops low", [t.is_empty(), high > 1.4, low < 0.5], [false, true, true])
	_step(0.8)
	_check("... and what it called still falls", _p.hp < full, true)
	_step(3.0)
	_check("... and it rises again", e.pos[slot].y - _world.level.height_at(e.pos[slot].x, e.pos[slot].z) > 1.4, true)

	_clear()
	_place(_spot)
	slot = _spawn(_spot + Vector3(12.0, 0.0, 0.0))
	t = _until_cast(slot)
	full = _p.hp
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": slot}, 1.0e6, "pure", 0.0)
	_step(2.0)
	_check("killed, it takes its call with it", [t.is_empty(), _p.hp], [false, full])


## A spot with level ground round it.
func _flat() -> Vector3:
	var level := _world.level
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for k in 20000:
		var p := Vector3(rng.randf_range(-60.0, 60.0), 0.0, rng.randf_range(-60.0, 60.0))
		p.y = level.height_at(p.x, p.z)
		var level_round := true
		for i in 16:
			var q := p + Vector3(cos(TAU * i / 16.0), 0.0, sin(TAU * i / 16.0)) * (6.0 if i % 2 == 0 else 13.0)
			level_round = level_round and absf(level.height_at(q.x, q.z) - p.y) < 0.4
		if level_round and not level.is_water(p.x, p.z):
			return p
	return Vector3(0.0, level.height_at(0.0, 0.0), 0.0)


func _spawn(at: Vector3) -> int:
	at.y = _world.level.height_at(at.x, at.z)
	return _world.enemies.spawn(MOTH, at, {}, 1.0)


## Steps until enemy `slot` begins an attack: its telegraph, {} if it began none in five seconds.
func _until_cast(slot: int) -> Dictionary:
	for k in int(5.0 / DT):
		_step(DT)
		for c: Dictionary in _world.enemy_attacks.casts:
			if c.slot == slot:
				return c.telegraph
	return {}


func _clear() -> void:
	_world.enemies.clear()
	_world.enemy_roles.clear()
	_world.enemy_attacks.clear()
	_world.projectiles.clear()
	_world.events.clear()


func _place(p: Vector3) -> void:
	_p.position = p
	_p.velocity = Vector3.ZERO
	_p.effects.clear()
	_p.hp = float(_p.stats["max_health"])


## Steps the enemies, as a tick of the server does; `watch` is called after each step.
func _step(seconds: float, watch: Callable = Callable()) -> void:
	for k in maxi(roundi(seconds / DT), 1):
		_world.tick += 1
		_world.run_time += DT
		_world.enemies.step(DT)
		_world.enemy_roles.step(DT)
		_world.enemy_attacks.step(DT)
		_world.projectiles.step(DT)
		if watch.is_valid():
			watch.call()


func _check(what: String, got: Variant, expected: Variant) -> void:
	if typeof(got) == typeof(expected) and got == expected:
		print("[test] ok    %s" % what)
		return
	_failed += 1
	print("[test] FAIL  %s: got %s, expected %s" % [what, got, expected])
