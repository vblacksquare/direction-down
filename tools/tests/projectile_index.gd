extends Node
## With many projectiles in the air the enemies are sorted into squares (ProjectileWorld.index_enemies): whatever is hit that
## way is what looking at every enemy would hit. Exits with code 1 if a check fails.
##
## Usage: tools/tests/run_all.sh projectile_index

var _world: World
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_run()


func _run() -> void:
	var e := _world.enemies
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var ids := Content.enemies.keys()
	ids.sort()
	# A crowd dense enough to overlap, of every kind, some twice as big, some dead again.
	for n in 250:
		var slot := e.spawn(ids[n % ids.size()], Vector3(rng.randf_range(-25.0, 25.0), rng.randf_range(0.0, 3.0),
			rng.randf_range(-25.0, 25.0)), {}, 1.0)
		if n % 17 == 0:
			_world.set_body({"kind": "enemy", "id": slot}, {"size": 2.5})
		if n % 11 == 0:
			e.kill(slot)
	var shots := _world.projectiles
	var def_id: String = shots.defs[0].id
	shots.spawn(def_id, {"kind": "player", "id": 1}, Vector3.ZERO, Vector3.FORWARD, 1.0)
	var points: Array[Vector3] = []
	for n in 600:
		if n % 2 == 0:
			points.append(Vector3(rng.randf_range(-27.0, 27.0), rng.randf_range(0.0, 4.0), rng.randf_range(-27.0, 27.0)))
		else:  # inside somebody
			var at := rng.randi() % e.size
			points.append(e.center_of(at) + Vector3(rng.randf_range(-0.3, 0.3), 0.0, rng.randf_range(-0.3, 0.3)))
	var plain: Array = points.map(func(p: Vector3) -> Dictionary: return shots._body_at(0, p, 0.2, []))
	for n in ProjectileWorld.INDEX_FROM:
		shots.spawn(def_id, {"kind": "player", "id": 1}, Vector3.ZERO, Vector3.FORWARD, 1.0)
	_check("enough in the air to sort", shots.count >= ProjectileWorld.INDEX_FROM, true)
	var sorted: Array = points.map(func(p: Vector3) -> Dictionary: return shots._body_at(0, p, 0.2, []))
	var hits := plain.filter(func(b: Dictionary) -> bool: return not b.is_empty()).size()
	_check("the points meet somebody often enough to tell", hits > 100, true)
	_check("the same bodies are hit", sorted, plain)

	# One that appears after the sorting is met too.
	var late := e.spawn(ids[0], Vector3(60.0, 0.0, 60.0), {}, 1.0)
	_check("a newcomer is sorted in", shots._body_at(0, e.center_of(late), 0.2, []), {"kind": "enemy", "id": late})
	e.kill(late)
	_check("... and the dead are passed through", shots._body_at(0, Vector3(60.0, 0.5, 60.0), 0.2, []), {})
	print("[test] projectile_index: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		printerr("[test] projectile_index FAILED: %s: got %s, want %s" % [what, str(got).left(300), str(want).left(300)])
