extends Node
## Enemies spawn out of the players' sight: outside every view cone or behind cover, within the distance
## range; when everything is in sight they spawn all the same. The test judges sight itself. Exits with code
## 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/spawn_sight.gd

const PICKS := 200

var _world: World
var _frames := 0
var _failed := 0
var _wall_at := Vector3.ZERO


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# Ticked by hand.
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		_check_cones()
		_add_wall()
	if _frames == 6:
		_check_cover()
		print("[test] spawn_sight: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
		get_tree().quit(1 if _failed > 0 else 0)


func _check_cones() -> void:
	var a := _player(1, Vector3(0.0, 0.1, 0.0), 0.0)
	var picks := _picks()
	_check("one player: no spot in sight", picks.filter(_seen).size(), 0)
	_check("... all in the distance range", picks.all(_in_range.bind(a.position)), true)
	var b := _player(2, Vector3(3.0, 0.1, 0.0), PI)
	# Only two narrow arcs are unseen by both: the bounded tries miss them now and then.
	var seen := _picks().filter(_seen).size()
	print("  (two looking apart: %d of %d in sight)" % [seen, PICKS])
	_check("two looking apart: nearly no spot in either's sight", seen < PICKS / 8, true)

	# Six players looking every way, and more of them until nothing is left unseen but by cover.
	b.queue_free()
	_world.players.erase(2)
	for i in 5:
		_player(3 + i, Vector3.ZERO, (i + 1) * TAU / 6.0)
	picks = _picks()
	_check("seen from every side: enemies still come", picks.count(null), 0)
	_check("... in the distance range", picks.all(_in_range.bind(Vector3.ZERO)), true)
	_check("... also where they are seen", picks.filter(_seen).size() > 0, true)
	for peer: int in _world.players.keys():
		(_world.players[peer] as Player).queue_free()
	_world.players.clear()


## A wall well above the level, so that nothing of the level itself is in the way.
func _add_wall() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20.0, 20.0, 1.0)
	shape.shape = box
	body.add_child(shape)
	body.position = _wall_at + Vector3(0.0, 50.0, -10.0)
	_world.add_child(body)


func _check_cover() -> void:
	var a := _player(1, _wall_at + Vector3(0.0, 50.0, 0.0), 0.0)
	var behind := a.position + Vector3(0.0, 2.0, -30.0)
	var beside := a.position + Vector3(30.0, 2.0, -18.0)
	_check("in front and behind a wall: out of sight", SpawnSight.hidden(_world, behind, Dials.of("enemy_spawn_near")), true)
	_check("in front with nothing between: in sight", SpawnSight.hidden(_world, beside, Dials.of("enemy_spawn_near")), false)
	_check("too close is never preferred, even behind the player",
		SpawnSight.hidden(_world, a.position + Vector3(0.0, 2.0, 5.0), Dials.of("enemy_spawn_near")), false)
	a.alive = false
	_check("a dead player sees nothing", SpawnSight.hidden(_world, beside, Dials.of("enemy_spawn_near")), true)


func _player(peer: int, at: Vector3, yaw: float) -> Player:
	var p := _world._create_player(peer, "P%d" % peer, false, at)
	p.yaw = yaw
	return p


func _picks() -> Array:
	var out: Array = []
	for i in PICKS:
		out.append(_world.pick_enemy_spawn_point())
	return out


## In some living player's view: within half the widest screen of where they look, the level not between.
func _seen(point: Vector3) -> bool:
	var space := _world.get_world_3d().direct_space_state
	for p: Player in _world.players.values():
		var look := Basis(Vector3.UP, p.yaw) * Vector3.FORWARD
		var to := point - p.position
		if Vector2(to.x, to.z).angle_to(Vector2(look.x, look.z)) > deg_to_rad(69.0) \
				or Vector2(to.x, to.z).angle_to(Vector2(look.x, look.z)) < deg_to_rad(-69.0):
			continue
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(p.position + Vector3(0.0, 2.0, 0.0), point, 1)).is_empty():
			return true
	return false


func _in_range(point: Vector3, centre: Vector3) -> bool:
	var d := Vector2(point.x - centre.x, point.z - centre.z).length()
	# A second player may stand a few metres off the first.
	return d >= Dials.of("enemy_spawn_near") - 4.0 and d <= Dials.of("enemy_spawn_far") + 4.0


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
