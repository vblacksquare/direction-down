class_name SlideWard
extends MeshInstance3D
## The sign that the hero cannot be hurt: a thin shell of the ghostly liquid he slides on closes over him
## (slide_ward.gdshader). A child of the hero's model, so it lies along the way he slides. advance() it every
## frame.

## Seconds it takes to close over him and to clear.
const FADE := 0.12
## The shell's half sizes and its middle above the hero's feet, metres: room for him leaning back in a slide.
const SIZE := Vector3(0.6, 0.75, 1.0)
const HEIGHT := 0.6

## 0 gone, 1 fully there.
var strength := 0.0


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
	scale = SIZE * size
	position = Vector3(0.0, HEIGHT * size, 0.0)


func advance(delta: float, warded: bool) -> void:
	strength = move_toward(strength, 1.0 if warded else 0.0, delta / FADE)
	visible = strength > 0.0
	if visible:
		(material_override as ShaderMaterial).set_shader_parameter("strength", strength)
