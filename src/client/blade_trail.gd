class_name BladeTrail
extends MeshInstance3D
## The light a striking blade leaves in the air: a ribbon between where the blade's base and point have been,
## brightest at the point and at its newest end, gone LIFE seconds after the blade has passed. push() it every
## frame of the strike, cut() it when the strike is over; fade() ages it.

const LIFE := 0.16
## The blade turns up to 40 degrees between two frames: the ribbon is rounded with this many steps in between.
const SMOOTH := 5
const SHADER := preload("res://src/client/blade_trail.gdshader")

## Oldest first: [base, point, age], in world space.
var _samples: Array[Array] = []
var _last_clock := -1.0
## Seconds a sample of this one lives; a heavy blade may leave its light for longer.
var life := LIFE
var _cut := true


func _init() -> void:
	mesh = ImmediateMesh.new()
	material_override = ShaderMaterial.new()
	(material_override as ShaderMaterial).shader = SHADER
	(material_override as ShaderMaterial).set_shader_parameter("color",
		Fx.color_of("blade_trail", Color(0.35, 0.75, 1.0)))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true
	visible = false


## The blade is here now. clock: the swing's own time; a held blade adds nothing.
func push(base: Vector3, point: Vector3, clock: float) -> void:
	if _cut:
		_samples.clear()
		_cut = false
	elif clock - _last_clock < 0.002:
		return
	_last_clock = clock
	_samples.append([base, point, 0.0])
	_draw()


## The strike is over: the next push starts a new ribbon.
func cut() -> void:
	_cut = true


func fade(delta: float) -> void:
	if _samples.is_empty():
		return
	for s in _samples:
		s[2] += delta
	while not _samples.is_empty() and _samples[0][2] >= life:
		_samples.pop_front()
	_draw()


## How many blade positions make the ribbon now (for tests).
func sample_count() -> int:
	return _samples.size()


func _draw() -> void:
	var im := mesh as ImmediateMesh
	im.clear_surfaces()
	var n := _samples.size()
	visible = n >= 2
	if n < 2:
		return
	global_transform = Transform3D.IDENTITY
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in n - 1:
		var before: Array = _samples[maxi(i - 1, 0)]
		var a: Array = _samples[i]
		var b: Array = _samples[i + 1]
		var after: Array = _samples[mini(i + 2, n - 1)]
		for k in SMOOTH + (1 if i == n - 2 else 0):
			var u := float(k) / SMOOTH
			var left := 1.0 - lerpf(a[2], b[2], u) / life  # 1 new, 0 gone
			for side in 2:
				im.surface_set_uv(Vector2(clampf(left, 0.0, 1.0), side))
				im.surface_add_vertex((a[side] as Vector3).cubic_interpolate(b[side], before[side], after[side], u))
	im.surface_end()
