extends Node
## Minimap checks: which way things lie on it, when a crowd of enemies becomes a zone, the ground picture
## of a real level, and that the HUD draws it all from a client-side World without script errors.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/minimap.gd

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	InputSetup.apply()
	Mods.load_all("client")
	_check_directions()
	_check_zones()
	_world = World.new()
	add_child(_world)
	_world.set_physics_process(false)
	_world.set_process(false)
	_world.level.build(1, false)
	Effects.build_table()
	_world.enemy_view = EnemyView.new()
	_world.add_child(_world.enemy_view)
	_world.enemy_view.setup(false, _world.level)
	_check_ground()
	_world.local_player = _player(1, Vector3(10.0, 0.0, 5.0))
	_player(2, Vector3(300.0, 0.0, 0.0))
	_player(3, Vector3(12.0, 0.0, 0.0)).alive = false
	_world.chests = {0: {"id": 0, "pos": Vector3(20, 0, 5), "tier": "small", "opened": false},
		1: {"id": 1, "pos": Vector3(0, 0, 5), "tier": "rare", "opened": true}}
	for i in 40:
		# A horde in one place, and one enemy alone.
		var at := Vector3(30.0 + i % 6, 0.0, 5.0 + i / 6) if i < 39 else Vector3(-20.0, 0.0, 5.0)
		_world.enemy_view.cur[i] = [0, 0, at, 0.0, 1.0, at, 0.0, 0.0, 1.0, 0, 0, 0.0]
	_world.hud = Hud.new()
	_world.add_child(_world.hud)
	_world.hud.world = _world


func _process(_delta: float) -> void:
	_frames += 1
	if _frames != 10:
		return
	var map: Minimap = _world.hud._minimap
	_check("the map shows once there is a local player", map.is_visible_in_tree(), true)
	_check("every enemy in reach is on it", map._points.size(), 40)
	_check("the horde is a zone", Minimap.EnemyField.dot_alpha(map._field.crowding(Vector2(32, 8))), 0.0)
	_check("the lone enemy is a dot", Minimap.EnemyField.dot_alpha(map._field.crowding(Vector2(-20, 5))), 1.0)
	var strip: Control = _world.hud._difficulty_bar
	_check("the map is under the difficulty bar",
		map.get_global_rect().position.y >= strip.get_global_rect().end.y, true)
	_check("... at its full size", map.size, Vector2.ONE * Minimap.DIAMETER)
	print("[test] minimap: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## Whatever the player looks at is up, and what is on his right is on the right.
func _check_directions() -> void:
	var center := Vector2(7.0, -3.0)
	for yaw: float in [0.0, 1.0, -2.5]:
		var fwd := PlayerMotor.aim_dir(yaw, 0.0)
		var right := fwd.cross(Vector3.UP)
		var ahead := Minimap.to_map(center + Vector2(fwd.x, fwd.z) * 10.0, center, yaw)
		var side := Minimap.to_map(center + Vector2(right.x, right.z) * 10.0, center, yaw)
		_check("ahead is up at yaw %.1f" % yaw, ahead.is_equal_approx(Vector2(0, -10.0 * Minimap.SCALE)), true)
		_check("right is right at yaw %.1f" % yaw, side.is_equal_approx(Vector2(10.0 * Minimap.SCALE, 0)), true)
	_check("something far away stays on the rim",
		is_equal_approx(Minimap.on_rim(Vector2(900, 0), 7.0).x, Minimap.DIAMETER * 0.5 - 7.0), true)


func _check_zones() -> void:
	var field := Minimap.EnemyField.new()
	field.build(PackedVector2Array([Vector2(1, 1), Vector2(2, 1), Vector2(30, 4)]), Vector2.ZERO)
	_check("two enemies side by side are dots", Minimap.EnemyField.dot_alpha(field.crowding(Vector2(1, 1))), 1.0)
	_check("... with no zone", Minimap.EnemyField.zone_alpha(field.crowding(Vector2(1, 1))), 0.0)
	var crowd := PackedVector2Array()
	for i in 20:
		crowd.append(Vector2(i % 5, i / 5) * 1.5)
	field.build(crowd, Vector2.ZERO)
	_check("twenty together are a zone", Minimap.EnemyField.zone_alpha(field.crowding(Vector2(3, 2))) > 0.4, true)
	_check("... without dots", Minimap.EnemyField.dot_alpha(field.crowding(Vector2(3, 2))), 0.0)
	# The grid jumps by whole cells as the player walks; the crowding must not notice.
	var before := field.crowding(Vector2(3, 2))
	field.build(crowd, Vector2(13.0, -9.0))
	_check("the zone stays put when the player moves", is_equal_approx(field.crowding(Vector2(3, 2)), before), true)
	field.build(PackedVector2Array([Vector2(5000, 0)]), Vector2.ZERO)
	_check("an enemy off the grid is ignored", field.crowding(Vector2(5000, 0)), 0.0)


func _check_ground() -> void:
	var level := _world.level
	var img := Minimap.ground_image(level)
	_check("the ground picture covers the world", img.get_width(), int(level.outer_half * 2.0) / Minimap.GROUND_STEP + 1)
	var wet := 0
	var wrong := 0
	for j in range(0, img.get_height(), 3):
		for i in range(0, img.get_width(), 3):
			var x := i * Minimap.GROUND_STEP - level.outer_half
			var z := j * Minimap.GROUND_STEP - level.outer_half
			if maxf(absf(x), absf(z)) < level.map_half and level.is_water(x, z):
				wet += 1
				var c := img.get_pixel(i, j)
				if absf(c.b - Minimap.WATER.b) > 0.02:
					wrong += 1
	_check("the level has water to check", wet > 0, true)
	_check("water is drawn where it is", wrong, 0)


func _player(peer: int, at: Vector3) -> Player:
	var p := _world._create_player(peer, "P%d" % peer, false, at)
	p.recompute_stats()
	p.set_process(false)
	p.set_physics_process(false)
	p.position = at
	return p


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
