extends Node
## The view under water: it comes on when the camera of the local player is under the surface of a pond or the river,
## stays off over it and on dry land, takes its colour from the air of the level, and its shaders compile. Exits with
## code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/underwater.gd

const DT := 1.0 / 60.0
const SHADERS := ["underwater_dim", "underwater_haze", "underwater_lens", "water"]

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(7)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	for id: String in SHADERS:
		var shader: Shader = load("res://src/client/%s.gdshader" % id)
		_check("%s compiles" % id, not shader.get_shader_uniform_list().is_empty())
	_check_view()
	print("[test] underwater: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_view() -> void:
	var level := _world.level
	level.air = LevelAtmosphere.complete({"water_color": Color.RED, "water_clarity": 2.0})
	var camera := Camera3D.new()
	_world.add_child(camera)
	var view := UnderwaterView.new()
	camera.add_child(view)
	var deep := _spot(true)
	var dry := _spot(false)
	var surface := level.layout.water_at(deep.x, deep.y)
	camera.global_position = Vector3(deep.x, surface + 1.0, deep.y)
	view.update(level, camera)
	_check("off over the water", not view.visible and not view._picture.visible)
	camera.global_position.y = surface + 0.02
	view.update(level, camera)
	_check("the waterline is drawn before the eye is under", view.visible and not view._picture.visible)
	camera.global_position.y = surface - 0.4
	view.update(level, camera)
	_check("on under the surface", view.visible and view._picture.visible and absf(view.depth - 0.4) < 0.001)
	_check("the colour of the level's air", view._haze.get_shader_parameter("water_color") == Color.RED)
	_check("... and its clarity", view._dim.get_shader_parameter("clarity") == 2.0)
	camera.v_offset = 0.6
	view.update(level, camera)
	_check("the shake counts", view.depth == 0.0)
	camera.v_offset = 0.0
	camera.global_position = Vector3(dry.x, level.layout.terrain_at(dry.x, dry.y) + 0.35, dry.y)
	view.update(level, camera)
	_check("off on dry land", not view.visible and not view._picture.visible)
	view.update(null, camera)
	_check("off without a level", not view.visible)
	_check_player(deep)


## The player's own camera, on its arm, gets there by looking up from the bottom.
func _check_player(deep: Vector2) -> void:
	var layout := _world.level.layout
	var p := Player.new()
	_world.add_child(p)
	p.setup(_world, 1, "T", true, true)
	p.set_process(false)
	_world.is_server = false
	p.teleport(Vector3(deep.x, layout.terrain_at(deep.x, deep.y), deep.y))
	var under := 0
	var wrong := 0
	for k in 64:
		p.yaw = TAU * k / 64.0
		p.pitch = 1.2
		p._process(DT)
		var eye := p.camera.global_position
		var is_under := eye.y < layout.water_at(eye.x, eye.z)
		under += int(is_under)
		wrong += int(is_under != p.underwater._picture.visible)
	print("  the player's eye was under water in %d of 64 views" % under)
	_check("the player's camera goes under", under > 0)
	_check("... and the view follows it", wrong == 0)
	_world.is_server = true


## The deepest water of the map, or somewhere without any.
func _spot(wet: bool) -> Vector2:
	var layout := _world.level.layout
	var best := Vector2.ZERO
	var most := 0.0
	var half := int(_world.level.map_half) - 5
	for x in range(-half, half, 2):
		for z in range(-half, half, 2):
			if not wet and layout.water_at(x, z) <= LevelGenerator.WATER_NONE:
				return Vector2(x, z)
			if layout.water_depth(x, z) > most:
				most = layout.water_depth(x, z)
				best = Vector2(x, z)
	return best


func _check(what: String, ok: bool) -> void:
	print("%s %s" % ["  ok  " if ok else "FAILED", what])
	if not ok:
		_failed += 1
