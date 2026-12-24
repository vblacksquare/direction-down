extends Node
## Giants (GiantClearing), without a window: who counts as one; that near the camera its body moves to the layer whose
## shaders can leave out pixels, whole and never faded, and back again far off; that the ordinary ones do not; and that
## a dead boss goes as soon as it has fallen, instead of lying where the ship is to come down.
## What the graphics card makes of it is not tested here.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/giant_clearing.gd

const EYE := Vector3(0.0, 2.6, 6.0)
const HERO := Vector3(0.0, 1.2, 0.0)
const FAR := Vector3(30.0, 0.0, -20.0)
const PEER := 1

var _world: World
var _view: EnemyView
var _player: Player
var _tick := 0
var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	Settings.values = Settings.defaults()
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.set_process(false)
	_world.invulnerable = true
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	Hooks.on("enemy.spawned", func(ctx: Dictionary) -> void: ctx.world.enemies.settle(ctx.enemy))


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	set_physics_process(false)
	_set_up()
	_check_who()
	_check_sleeper()
	_check_sleeper_moves()
	_check_bodies()
	_check_dead_boss()
	print("[test] giant_clearing: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _set_up() -> void:
	seed(1)
	_world.rng.seed = 1
	var level := _world.level
	for z in range(-60, 61):
		for x in range(-60, 61):
			var cx := floori((x + level.outer_half) / Level.HCELL)
			var cz := floori((z + level.outer_half) / Level.HCELL)
			level.heights[cz * level._hsize + cx] = 0.0
	var old := _world.enemies
	_world.enemies = EnemyWorld.new(_world)
	old.clear()
	_player = _world._create_player(PEER, "T", false, Vector3.ZERO)
	_player.position = Vector3.ZERO
	_player.set_physics_process(false)
	_player.set_process(false)
	_world.local_player = _player
	_world.replicator.budget = 100000
	var camera := Camera3D.new()
	add_child(camera)
	camera.current = true
	camera.position = EYE
	camera.look_at(HERO)
	_view = EnemyView.new()
	_world.enemy_view = _view
	_world.add_child(_view)
	_view.setup(true, _world.level)
	_view.set_process(false)
	if _view._unloaded.has(_type("guardian")):  # the last planet's: its animation waits for one that comes there
		_view._load_animation(_type("guardian"))


func _type(id: String) -> int:
	var types := _view.types()
	for t in types.size():
		if types[t].id == id:
			return t
	return -1


## [on the type's own layer, on the one that can leave out pixels]
func _drawn(id: String) -> Array:
	var t := _type(id)
	return [_view._layers[t].multimesh.visible_instance_count, _view._burn_layers[t].multimesh.visible_instance_count]


func _check_who() -> void:
	_check("the bosses and the golem are giants",
		["rotten_treant", "drowned_keeper", "guardian", "golem"].map(func(id: String) -> bool:
			return _view._giants[_type(id)] > 0.0), [true, true, true, true])
	_check("... and the small ones are not", ["spider", "wisp", "army_bulwark"].map(func(id: String) -> bool:
		return _view._giants[_type(id)] > 0.0), [false, false, false])
	var giant := _view._burn_layers[_type("guardian")]
	var plain := _view._burn_layers[_type("spider")]
	_check("a giant's ink can open, a spider's is as it was",
		[(giant.material_overlay as ShaderMaterial).shader.code.contains("#define CLEARS"),
			(plain.material_overlay as ShaderMaterial).shader == EnemyBurn.OUTLINE], [true, true])


func _check_bodies() -> void:
	var boss := _world.enemies.spawn("guardian", Vector3(0.0, 0.0, -30.0), {}, 1.0)
	var golem := _world.enemies.spawn("golem", FAR, {}, 1.0)
	_world.enemies.spawn("spider", Vector3(1.5, 0.0, 0.0), {}, 1.0)
	_view.watch(HERO)
	_run(30)
	_check("thirty metres off, the guardian is on its own layer", _drawn("guardian"), [1, 0])
	_check("... and so is a golem", _drawn("golem"), [1, 0])
	_move(boss, Vector3(0.0, 0.0, 3.0))  # the camera is in its belly
	_move(golem, Vector3(0.0, 0.0, 3.5))
	_run(30)
	_check("round the camera, the guardian is on the layer that opens", _drawn("guardian"), [0, 1])
	_check("... and the golem in the way as well", _drawn("golem"), [0, 1])
	_check("... a spider beside the hero is not", _drawn("spider"), [1, 0])
	var layer := _view._burn_layers[_type("guardian")].multimesh
	_check("... and none of it is faded as a whole", fmod(layer.get_instance_color(0).a, 2.0), 1.0)


## The guardian asleep under its square is walked on: a camera over it opens nothing.
func _check_sleeper() -> void:
	_view.watch(HERO)
	var figure := _view.lie("guardian", "sleep", Vector3(0.0, 0.0, 3.0), 0.0)
	_run(2)
	_check("a sleeper round the camera stays whole", _drawn("guardian"), [1, 0])
	_view.casts.figures.erase(figure)


## The same planet played again (a new seed): its point lies elsewhere, and the sleeper with it.
func _check_sleeper_moves() -> void:
	var bosses := BossView.new()
	bosses.setup(_world)
	for at: Vector3 in [Vector3(40.0, 0.0, 0.0), Vector3(-40.0, 0.0, 0.0)]:
		_world.solids.clear()
		_world.solids.add({"center": at, "size": Vector3.ONE, "yaw": 0.0, "walkable": false,
			"data": {"sleeper": "guardian", "at": at}})
		bosses._keep_sleeper(0.016)
		var lying: Array = _view.casts.figures.filter(func(f: EnemyCasts.Figure) -> bool: return f.dormant)
		_check("the guardian lies at its point, once", lying.map(func(f: EnemyCasts.Figure) -> Vector3:
			return f.at), [at])
	_world.solids.clear()
	_view.casts.clear()
	bosses.free()


func _check_dead_boss() -> void:
	var slot := -1
	for s: int in _view.cur:
		if _view.cur[s][1] == _type("guardian"):
			slot = s
	_view.die(slot)
	var figure: EnemyCasts.Figure = _view.casts.figures[-1]
	var clip := _view._anims[_type("guardian")].clips[figure.cast.name] as EnemyAnim.Clip
	_check("a dead boss burns as soon as it has fallen", snappedf(figure.burn_from - clip.duration(), 0.01),
		EnemyView.BOSS_LIES)


func _move(slot: int, to: Vector3) -> void:
	_world.enemies.pos[slot] = to


func _run(n: int) -> void:
	for k in n:
		_tick += NetConst.SNAPSHOT_EVERY
		_world.tick = _tick
		_world.replicator.prepare()
		for b in _world.replicator.packets_for(PEER, _player, _tick):
			_view.push(b, _tick, Time.get_ticks_msec() / 1000.0)
		for frame in 2:
			_view._process(1.0 / 60.0)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	if not ok:
		_failed += 1
	print("  %s %s (got %s, want %s)" % ["ok  " if ok else "FAIL", what, got, want])
