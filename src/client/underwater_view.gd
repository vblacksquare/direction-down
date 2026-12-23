class_name UnderwaterView
extends Node3D
## Client: what the camera sees once it is under water: the water tints and swallows what is further off, the waves
## throw their net of light on the bed, and the picture sways. Child of the camera; the surface seen from below is
## drawn by water.gdshader. Colour and clarity come from the air of the level (LevelAtmosphere: water_color, water_clarity).

## It is drawn from this high over the surface on: the corners of the near plane go under before the eye does.
const LENS := 0.15
## The picture sways in full this deep under the surface, metres.
const SWAY_DEPTH := 0.3

## How far the eye is under the surface, metres; 0 above it or where there is no water.
var depth := 0.0
var _dim := _material(preload("res://src/client/underwater_dim.gdshader"), 126)
var _haze := _material(preload("res://src/client/underwater_haze.gdshader"), 127)
var _lens := ShaderMaterial.new()
var _picture: CanvasLayer


func _init() -> void:
	name = "Underwater"
	visible = false
	add_child(_screen(_dim))
	add_child(_screen(_haze))
	_picture = CanvasLayer.new()
	_picture.layer = -1  # under the HUD
	_picture.visible = false
	_picture.add_child(_lens_rect(_lens))
	add_child(_picture)


## Every frame, once the camera stands. level: may be null.
func update(level: Level, camera: Camera3D) -> void:
	# The eye is off the camera by the shake.
	var eye := camera.global_transform * Vector3(camera.h_offset, camera.v_offset, 0.0)
	var surface := level.layout.water_at(eye.x, eye.z) if level and level.layout else LevelGenerator.WATER_NONE
	if level and level.layout and level.tide and level.height_at(eye.x, eye.z) < level.tide.height:
		surface = maxf(surface, level.tide.height)
	depth = maxf(surface - eye.y, 0.0)
	visible = surface > LevelGenerator.WATER_NONE and eye.y < surface + LENS
	_picture.visible = depth > 0.0
	if not visible:
		return
	for m: ShaderMaterial in [_dim, _haze]:
		m.set_shader_parameter("surface", surface)
		m.set_shader_parameter("clarity", level.air.water_clarity)
	_haze.set_shader_parameter("water_color", level.air.water_color)
	_lens.set_shader_parameter("strength", smoothstep(0.0, SWAY_DEPTH, depth) if Settings.values.distortions else 0.0)
	_lens.set_shader_parameter("sway", 1.0 if Settings.values.camera_shake else 0.0)


## For EffectWarmup: all of it as it is drawn under water, for a camera at `at` far under the map. A camera over the
## map draws nothing of it.
static func sample(parent: Node, at: Vector3) -> void:
	for shader: Shader in [preload("res://src/client/underwater_dim.gdshader"), preload("res://src/client/underwater_haze.gdshader")]:
		var m := _material(shader, 126)
		m.set_shader_parameter("surface", at.y + 50.0)
		var quad := _screen(m)
		quad.position = Vector3.ZERO
		quad.custom_aabb = AABB(-Vector3.ONE * 0.5, Vector3.ONE)
		parent.add_child(quad)
	var lens := ShaderMaterial.new()
	parent.add_child(_lens_rect(lens))


static func _material(shader: Shader, priority: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.render_priority = priority  # over everything see-through, the surface of the water too
	return m


## A square the shader stretches over the whole screen.
static func _screen(material: ShaderMaterial) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.z = -1.0
	# Never culled, wherever the camera looks.
	mi.custom_aabb = AABB(-Vector3.ONE * 10.0, Vector3.ONE * 20.0)
	return mi


static func _lens_rect(material: ShaderMaterial) -> ColorRect:
	material.shader = preload("res://src/client/underwater_lens.gdshader")
	var rect := ColorRect.new()
	rect.material = material
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect
