class_name SlideWard
extends MeshInstance3D
## The sign that the hero cannot be hurt: a thin shell of the ghostly liquid he slides on closes over him
## (slide_ward.gdshader). A child of the hero's model, so it lies along the way he slides; round one on his feet it
## stands up, as tall as he is. advance() it every frame.

## Seconds it takes to close over him and to clear.
const FADE := 0.12
## The shell's half sizes and its middle above the hero's feet, metres: room for him leaning back in a slide.
const SIZE := Vector3(0.6, 0.75, 1.0)
const HEIGHT := 0.6
## The same round a hero on his feet, and how many times a second it could go from one to the other.
const TALL := Vector3(0.72, 1.12, 0.72)
const TALL_HEIGHT := 1.0
const TURN := 8.0

## 0 gone, 1 fully there.
var strength := 0.0
var _upright := 0.0
var _size := 1.0


func _init() -> void:
	var shell := SphereMesh.new()
	shell.radius = 1.0
	shell.height = 2.0
	mesh = shell
	scale = SIZE
	position = Vector3(0.0, HEIGHT, 0.0)
	var look := ShaderMaterial.new()
	look.shader = preload("res://src/client/slide_ward.gdshader")
	look.set_shader_parameter("color", Fx.color_of("slide_ward", GroundRibbon.COLOR))
	material_override = look
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


## For a hero whose node is not scaled with his size (a rig draws itself as big as it is).
func fit(size: float) -> void:
	_size = size
	_shape()


## Its light, for a hero who has one of his own.
func tint(color: Color) -> void:
	(material_override as ShaderMaterial).set_shader_parameter("color", color)


func _shape() -> void:
	var k := smoothstep(0.0, 1.0, _upright)
	scale = SIZE.lerp(TALL, k) * _size
	position = Vector3(0.0, lerpf(HEIGHT, TALL_HEIGHT, k) * _size, 0.0)


## warded: he can't be hurt now. standing: on his feet, not lying along a slide.
func advance(delta: float, warded: bool, standing: bool = false) -> void:
	var goal := 1.0 if standing else 0.0
	if _upright != goal:
		_upright = goal if strength <= 0.0 else move_toward(_upright, goal, delta * TURN)
		_shape()
	strength = move_toward(strength, 1.0 if warded else 0.0, delta / FADE)
	visible = strength > 0.0
	if visible:
		(material_override as ShaderMaterial).set_shader_parameter("strength", strength)
