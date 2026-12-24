extends Node
## Enemies that hide the hero from the camera are drawn see-through, the others whole (EnemyVeil), without a window: who
## counts as in the way, that such a body leaves its type's layer for the one that can leave out pixels and comes back,
## also out of a horde, that a dead one does the same, and that nobody is see-through when the camera follows no one.
## What the graphics card makes of it is not tested here.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/enemy_veil.gd

const EYE := Vector3(0.0, 1.8, 3.5)
const HERO := Vector3(0.0, 1.2, 0.0)
const DT := 1.0 / 30.0
const PEER := 1

var _world: World
var _view: EnemyView
var _player: Player
var _tick := 0
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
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
	_check_who_hides_him()
	_check_alpha()
	_set_up()
	_check_drawn()
	_check_in_a_horde()
	print("[test] enemy_veil: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _shown(feet: Vector3, radius := 0.55, height := 0.7) -> float:
	return snappedf(EnemyVeil.shown(EYE, HERO, 1.0, feet, radius, height), 0.0001)


func _check_who_hides_him() -> void:
	_check("one between the camera and the hero is see-through", _shown(Vector3(0.0, 1.0, 1.8)), snappedf(EnemyVeil.LEAST, 0.0001))
	_check("... and one the camera is in", _shown(Vector3(0.1, 1.5, 3.3)), snappedf(EnemyVeil.LEAST, 0.0001))
	_check("one before the hero is whole", _shown(Vector3(0.0, 0.0, -1.1)), 1.0)
	_check("... and one at his side", _shown(Vector3(1.1, 0.0, 0.0)), 1.0)
	_check("... and one well off the line", _shown(Vector3(2.6, 0.0, 1.8)), 1.0)
	_check("... and one behind the camera", _shown(Vector3(0.0, 1.5, 5.0)), 1.0)
	var last := 1.0
	var jump := 0.0
	for n in 301:
		var now := _shown(Vector3(3.0 - n * 0.01, 1.0, 1.8))
		jump = maxf(jump, absf(now - last))
		last = now
	_check("one that comes into the way fades (%.3f at most in a centimetre)" % jump, jump < 0.03 and last < 0.2, true)
	_check("a boss the camera is up against is see-through", _shown(Vector3(0.5, 0.0, 2.6), 2.4, 10.6) < 0.5, true)
	_check("... and one he faces is whole", _shown(Vector3(0.0, 0.0, -3.0), 2.4, 10.6), 1.0)
	_check("a camera in the hero hides nobody", EnemyVeil.shown(HERO, HERO, 1.0, HERO, 0.5, 1.0), 1.0)


func _check_alpha() -> void:
	# As veil.gdshaderinc reads it.
	var a := EnemyVeil.alpha(0.5, 1.5)
	_check("the instance's alpha tells both how much shows and how bright its lights are",
		[fmod(a, 2.0), floorf(a * 0.5) / 16.0], [0.5, 1.5])
	_check("... and a whole body stays whole", fmod(EnemyVeil.alpha(1.0, 2.4), 2.0), 1.0)


func _set_up() -> void:
	seed(1)
	_world.rng.seed = 1
	_flatten()
	var old := _world.enemies
	_world.enemies = EnemyWorld.new(_world)
	old.clear()
	_player = _world._create_player(PEER, "T", false, Vector3.ZERO)
	_player.position = Vector3.ZERO
	_player.set_physics_process(false)
	_player.set_process(false)
	_world.local_player = _player
	_world.director.max_enemies = 2000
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
	for at: Vector3 in [Vector3(0.0, 0.0, 1.8), Vector3(1.1, 0.0, 0.0), Vector3(0.0, 0.0, -1.5)]:
		_world.enemies.spawn("spider", at, {}, 1.0)


## [on the type's own layer, on the one that can leave out pixels]
func _drawn() -> Array:
	var t := _world.enemies.etype[0]
	return [_view._layers[t].multimesh.visible_instance_count, _view._burn_layers[t].multimesh.visible_instance_count]


func _check_drawn() -> void:
	# Its middle a little over the ground is well under the line from the camera: the hero lies lower.
	var low := Vector3(0.0, 0.4, 0.0)
	_run(60)
	_check("with nobody to look at all three are whole", _drawn(), [3, 0])
	_view.watch(low)
	_run(1)
	_check("the one in the way of the hero is see-through", _drawn(), [2, 1])
	_view.watch(null)
	_run(1)
	_check("... and whole again when the camera looks at no one", _drawn(), [3, 0])
	_view.watch(low)
	_view.die(0)
	_run(1)
	_check("a dead one in the way does not hide him either", _drawn(), [2, 1])
	_run(150)
	_check("... and burns away as ever", _drawn(), [2, 0])


func _check_in_a_horde() -> void:
	_view.watch(null)
	for k in 900:
		var a := k * 2.39996
		var r := sqrt(lerpf(9.0, 1600.0, fposmod(k * 0.618034, 1.0)))
		_world.enemies.spawn("spider", Vector3(cos(a) * r, 0.0, sin(a) * r), {}, 1.0)
	_world.enemies.spawn("spider", Vector3(0.0, 0.0, 1.8), {}, 1.0)
	_run(60)
	_check("nine hundred are a horde", _view.crowded(), true)
	var middle := -1
	for slot: int in _view.cur:
		if (_view.cur[slot][2] as Vector3).distance_to(Vector3(0.0, 0.0, 1.8)) < 0.2:
			middle = slot
	_check("... drawn by the horde's view, the one before the camera too", _view._horde.has(middle), true)
	_view.watch(Vector3(0.0, 0.4, 0.0))
	_run(1)
	_check("it leaves that view to be see-through", _view._horde.has(middle), false)
	var out: int = _drawn()[1]
	_check("... with few others (%d)" % out, out >= 1 and out < 12, true)
	_view.watch(null)
	_run(3)
	_check("... and is back after", [_view._horde.has(middle), _drawn()[1]], [true, 0])


# --- Helpers -----------------------------------------------------------------------------------------

## `n` snapshots, two frames each; the enemies stand where they are.
func _run(n: int) -> void:
	for k in n:
		_tick += NetConst.SNAPSHOT_EVERY
		_world.tick = _tick
		_world.replicator.prepare()
		for b in _world.replicator.packets_for(PEER, _player, _tick):
			_view.push(b, _tick, Time.get_ticks_msec() / 1000.0)
		for frame in 2:
			_view._process(1.0 / 60.0)


func _flatten() -> void:
	var level := _world.level
	for z in range(-50, 51):
		for x in range(-50, 51):
			var cx := floori((x + level.outer_half) / Level.HCELL)
			var cz := floori((z + level.outer_half) / Level.HCELL)
			level.heights[cz * level._hsize + cx] = 0.0


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	if not ok:
		_failed += 1
	print("  %s %s (got %s, want %s)" % ["ok  " if ok else "FAIL", what, got, want])
