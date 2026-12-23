extends Node
## Shared by the enemy body tests (enemy_overlap, enemy_spires, enemy_hunting, stand_on_enemies): a server-side World with
## the base game, whose AI runs only when the test steps it, a piece of ground cleared of the level, and the checks.

const DT := 1.0 / 30.0
## The cleared ground: a flat strip AREA_X to either side of x = 0, from AREA_Z0 to AREA_Z1.
const AREA_X := 14.0
const AREA_Z0 := 2.0
const AREA_Z1 := 44.0

var _world: World
var _frames := 0
var _failed := 0


## Test enemies of a test: registered before the world, which fixes the enemy type table.
func _register() -> void:
	pass


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	# The checks act on what they spawn at once: nothing here waits for it to come into the world (enemy_appear.gd).
	Hooks.on("enemy.spawned", func(ctx: Dictionary) -> void: ctx.world.enemies.settle(ctx.enemy))
	_register()
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# Nothing moves on its own: no director, no AI but the steps run here, no snapshots.
	_world.set_physics_process(false)


## The level's collision is in the physics space from the second physics step on.
func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	set_physics_process(false)
	_run()


func _run() -> void:
	pass


func _finish(name: String) -> void:
	print("[test] %s: %s" % [name, "ok" if _failed == 0 else "%d failed" % _failed])
	get_tree().quit(1 if _failed > 0 else 0)


## Sets the height map over the cleared ground: 0, or what `tops` (x, z) says.
func _flatten(tops: Callable = Callable()) -> void:
	var level := _world.level
	var z := AREA_Z0 + Level.HCELL * 0.5
	while z < AREA_Z1:
		var x := -AREA_X + Level.HCELL * 0.5
		while x < AREA_X:
			var cx := floori((x + level.outer_half) / Level.HCELL)
			var cz := floori((z + level.outer_half) / Level.HCELL)
			level.heights[cz * level._hsize + cx] = tops.call(x, z) if tops.is_valid() else 0.0
			level._in_boxes.erase(cz * level._hsize + cx)
			x += Level.HCELL
		z += Level.HCELL


func _player(at: Vector3, peer: int = 1) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, at)
	p.position = at
	p.hp = p.stats.max_health
	return p


func _clear() -> void:
	_world.enemies.clear()
	for p: Player in _world.players.values():
		p.queue_free()
	_world.players.clear()


## An enemy that stands where it is put and does nothing.
func _frozen(def_id: String, at: Vector3) -> int:
	var i := _world.enemies.spawn(def_id, at, {}, 1.0)
	_world.enemies.speed[i] = 0.0
	_world.enemies.attack_cd[i] = 1000.0
	return i


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool
	if tolerance > 0.0:
		ok = absf(float(got) - float(want)) <= tolerance
	else:
		ok = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
