class_name GhostSplash
extends MeshInstance3D
## Ghostly liquid splashing off a body: a blot that throws out tongues, tears and is gone (ghost_splash.gdshader), and
## drops thrown back from the blow. It frees itself. Only the look.

## Seconds it takes to be thrown out, hangs there and dries up.
const RUN := 0.09
const HOLD := 0.04
const DRY := 0.24
## Half the side of the quad it is drawn on, metres: about as far as the longest tongues get.
const SIZE := 1.4
const DROPS := 26

## The corners of the quad, the same for every splash.
static var _quad: ImmediateMesh

var _look: ShaderMaterial
var _time := 0.0


## Splashes at `at` (global) off something going along `dir`. power: its size, 1 is a spear's.
static func burst(parent: Node3D, at: Vector3, dir: Vector3, power: float = 1.0) -> GhostSplash:
	var splash := GhostSplash.new()
	parent.add_child(splash)
	splash.global_position = at
	splash._build(dir.normalized(), power)
	return splash


## A mod's colour (Fx).
func tint(color: Color) -> void:
	_look.set_shader_parameter("tint", color)
	for drops: CPUParticles3D in find_children("*", "CPUParticles3D", false, false):
		drops.material_override = Palette.unshaded(color)


func _build(dir: Vector3, power: float) -> void:
	var size := SIZE * power
	_look = ShaderMaterial.new()
	_look.shader = preload("res://src/client/ghost_splash.gdshader")
	_look.set_shader_parameter("size", size)
	_look.set_shader_parameter("seed", randf() * 20.0)
	material_override = _look
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader turns it to the camera and gives it its size: all it needs is the corners.
	if _quad == null:
		_quad = ImmediateMesh.new()
		_quad.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			_quad.surface_set_uv(corner)
			_quad.surface_add_vertex(Vector3(corner.x, corner.y, 0.0) * SIZE)
		_quad.surface_end()
	mesh = _quad
	custom_aabb = AABB(Vector3.ONE * -1.5 * size, Vector3.ONE * 3.0 * size)
	var drops := GhostLightning.drop_burst(self, roundi(DROPS * power), Vector3.UP * 0.5 - dir, 75.0,
		Vector2(2.0, 6.5) * power)
	drops.emitting = drops.visible
	_process(0.0)


func _process(delta: float) -> void:
	_time += delta
	if _time > maxf(RUN + HOLD + DRY, GhostLightning.DROPS_TIME):
		queue_free()
		return
	_look.set_shader_parameter("thrown", ease(minf(1.0, _time / RUN), 0.4))
	_look.set_shader_parameter("dry", clampf((_time - RUN - HOLD) / DRY, 0.0, 1.0))
	if _time > RUN + HOLD + DRY:
		mesh = null  # only the last drops are left
