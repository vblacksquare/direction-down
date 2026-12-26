extends Node
## The creatures of the Salt Waste (mods/core/salt_fauna.gd): they are registered with their models and clips, live on
## their planet only, and do what each is made for. The pincertail strikes along a lane: standing in it hurts, a step
## aside does not, and a strike that lands on nobody stays stuck. The gazer marks and comes for whoever stays in its look, and a body in the way breaks it. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/salt_fauna.gd

const PLANET := "salt_waste"
const SEED := 4
const DT := 1.0 / 30.0
const CLIPS := {"salt_pincer": ["idle", "move", "attack", "appear", "death", "sting", "sting_loop", "sting_end"],
	"salt_watcher": ["idle", "move", "attack", "appear", "death", "gaze", "gaze_end"]}
const SOCKETS := {"salt_pincer": ["strike", "sting"], "salt_watcher": ["strike", "gaze"]}

var _world: World
var _p: Player
var _flat := Vector3.ZERO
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
	# About what each one does by itself: no moods taking it round first (tools/tests/enemy_tactics.gd).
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
	_flat = _find_flat()
	for id: String in CLIPS:
		_check_registry(id)
	_check_pincer()
	_check_watcher()
	print("[test] salt_fauna: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_registry(id: String) -> void:
	var def: EnemyDef = Content.enemies.get(id)
	_check(id + " is a creature with a model, a name and a line", [def != null and def.faction == "fauna",
		def != null and ResourceLoader.exists(def.model), tr("ENEMY_" + id.to_upper()) != "ENEMY_" + id.to_upper(),
		tr("ENEMY_%s_LORE" % id.to_upper()) != "ENEMY_%s_LORE" % id.to_upper()], [true, true, true, true])
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://mods/core/models/%s.anim.json" % id))
	_check(id + " has its clips", CLIPS[id].filter(func(c: String) -> bool: return not meta.clips.has(c)), [])
	_check(id + " has its sockets", SOCKETS[id].filter(func(s: String) -> bool: return not meta.sockets.has(s)), [])
	_check(id + " is light enough", int(meta.vertices) <= 2900, true)
	_check(id + " lives on its planet and nowhere by itself", [Fauna.weight(def, PLANET) > 0.0,
		Fauna.weight(def, ""), def.weight], [true, 0.0, 0.0])


func _check_pincer() -> void:
	var enemies := _world.enemies
	# In the lane.
	_clear()
	_place(_flat + Vector3(4.5, 0.0, 0.0))
	var slot := enemies.spawn("salt_pincer", _flat, {}, 1.0)
	_until_cast(3.0)
	_check("a pincertail strikes from afar", _cast_id(), "salt_sting")
	var full: float = _p.hp
	_step(0.8)
	_check("... warning first", _p.hp, full)
	_step(0.5)
	_check("standing in the lane hurts", _p.hp < full, true)
	_step(0.2)
	_check("... and a pincer that found somebody does not stick", _world.enemy_attacks.casts.size(), 0)

	# A step aside.
	_clear()
	_place(_flat + Vector3(4.5, 0.0, 0.0))
	slot = enemies.spawn("salt_pincer", _flat, {}, 1.0)
	_until_cast(3.0)
	_place(_flat + Vector3(4.5, 0.0, 2.6))
	full = _p.hp
	_step(1.3)
	_check("a step aside and it takes nothing", _p.hp, full)
	_check("... and the pincer is stuck in the crust", [_world.enemy_attacks.casts.size(), enemies.rooted[slot] > 1.0],
		[1, true])
	_step(2.2)
	_check("... for a while", _world.enemy_attacks.casts.size(), 0)

	# Close up it only nips.
	_clear()
	_place(_flat + Vector3(1.4, 0.0, 0.0))
	slot = enemies.spawn("salt_pincer", _flat, {}, 1.0)
	full = _p.hp
	_step(3.5)  # a newcomer's first blow waits out its cooldown
	_check("too near for its tail, it nips", [_p.hp < full, _cast_id()], [true, ""])

	_clear()
	_place(_flat + Vector3(14.0, 0.0, 0.0))
	slot = enemies.spawn("salt_pincer", _flat, {}, 1.0)
	var from := enemies.pos[slot]
	_step(2.0)
	_check("far off, it comes", enemies.pos[slot].x - from.x > 2.0, true)


func _check_watcher() -> void:
	var enemies := _world.enemies
	var player := {"kind": "player", "id": 1}
	_clear()
	_place(_flat + Vector3(11.0, 0.0, 0.0))
	var slot := enemies.spawn("salt_watcher", _flat, {}, 1.0)
	var from := enemies.pos[slot]
	_until_cast(4.0)
	_check("a gazer looks at whom it can see", _cast_id(), "salt_gaze")
	var full: float = _p.hp
	_step(1.0, _tick)
	_check("... standing still, hurting nobody", [enemies.pos[slot].distance_to(from) < 0.3, _p.hp,
		Effects.stacks(_world, player, "salt_marked")], [true, full, 0])
	_step(1.0, _tick)
	_check("kept in its look, they are marked", Effects.stacks(_world, player, "salt_marked") > 0, true)
	_step(2.0, _tick)
	_check("... and it comes for them", enemies.pos[slot].x - from.x > 3.0, true)

	# Somebody's body breaks the look.
	_clear()
	_place(_flat + Vector3(11.0, 0.0, 0.0))
	slot = enemies.spawn("salt_watcher", _flat, {}, 1.0)
	_until_cast(4.0)
	var golem := enemies.spawn("golem", _flat + Vector3(5.0, 0.0, 0.0), {}, 1.0)
	enemies.rooted[golem] = 30.0
	_step(2.2, _tick)
	_check("a golem in the way, and nobody is marked", [Effects.stacks(_world, player, "salt_marked"),
		_world.enemy_attacks.casts.filter(func(c: Dictionary) -> bool: return c.slot == slot).size()], [0, 0])

	# One who falls under its eye is let go.
	_clear()
	_place(_flat + Vector3(11.0, 0.0, 0.0))
	slot = enemies.spawn("salt_watcher", _flat, {}, 1.0)
	_until_cast(4.0)
	_step(0.5, _tick)
	_p.alive = false
	_step(0.6, _tick)
	_check("it does not stare at one who has fallen", _world.enemy_attacks.casts.size(), 0)
	_p.alive = true

	# ... also one who falls as the look takes: up again, they are not being come for.
	_clear()
	_place(_flat + Vector3(11.0, 0.0, 0.0))
	slot = enemies.spawn("salt_watcher", _flat, {}, 1.0)
	_until_cast(4.0)
	_step(1.5, _tick)
	_p.alive = false
	_step(0.3, _tick)
	_p.alive = true
	from = enemies.pos[slot]
	_step(2.0, _tick)
	_check("... nor march after one who fell as its look took", enemies.pos[slot].distance_to(from) < 0.5, true)

	_clear()
	_place(_flat + Vector3(2.6, 0.0, 0.0))
	slot = enemies.spawn("salt_watcher", _flat, {}, 1.0)
	full = _p.hp
	var slammed := [false]
	_step(4.5, func() -> void:
		_tick()
		slammed[0] = slammed[0] or _cast_id() == "salt_mace")
	_check("up close it swings the mace", [slammed[0], _p.hp < full], [true, true])


## What the game says every tick of a run.
func _tick() -> void:
	Hooks.emit("run.tick", {"world": _world, "delta": DT, "time": _world.run_time})


## Open ground, flat for a good way towards +X.
func _find_flat() -> Vector3:
	var level := _world.level
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var best := Vector3.ZERO
	var best_rough := INF
	for k in 600:
		var p := Vector3(rng.randf_range(-60.0, 60.0), 0.0, rng.randf_range(-60.0, 60.0))
		p.y = level.height_at(p.x, p.z)
		var rough := 0.0
		for step in range(-1, 16):
			for side: float in [-2.6, 0.0, 2.6]:
				rough = maxf(rough, absf(level.height_at(p.x + step, p.z + side) - p.y))
		if rough < best_rough and not level.is_water(p.x, p.z):
			best_rough = rough
			best = p
	return best


func _clear() -> void:
	_world.enemies.clear()
	_world.enemy_roles.clear()
	_world.enemy_attacks.clear()
	_world.projectiles.clear()
	_world.events.clear()


func _place(p: Vector3) -> void:
	p.y = _world.level.height_at(p.x, p.z) + 0.05
	_p.position = p
	_p.velocity = Vector3.ZERO
	_p.effects.clear()
	_p.hp = float(_p.stats["max_health"])


## Steps the enemies, as a tick of the server does; `watch` is called after each step.
func _step(seconds: float, watch: Callable = Callable()) -> void:
	for k in int(seconds / DT):
		_world.tick += 1
		_world.run_time += DT
		_world.enemies.step(DT)
		_world.enemy_roles.step(DT)
		_world.enemy_attacks.step(DT)
		_world.projectiles.step(DT)
		if watch.is_valid():
			watch.call()


func _until_cast(seconds: float) -> void:
	for k in int(seconds / DT):
		if not _world.enemy_attacks.casts.is_empty():
			return
		_step(DT)


func _cast_id() -> String:
	var casts := _world.enemy_attacks.casts
	return "" if casts.is_empty() else str(casts[0].def.id)


func _check(what: String, got: Variant, want: Variant) -> void:
	if str(got) == str(want):
		return
	_failed += 1
	printerr("[test] salt_fauna: %s: got %s, want %s" % [what, got, want])
