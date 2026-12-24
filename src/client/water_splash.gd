class_name WaterSplash
extends MeshInstance3D
## A body falls into water: a crown of it thrown up, drops, and rings running out over the surface
## (water_splash.gdshader). It frees itself. Only the look; WaterEntry says when.

## Seconds the crown stands, and the rings run.
const CROWN := 0.6
const RINGS := 1.6
## Of a splash of power 1, metres: the foot of the crown and its tallest tongue.
const RADIUS := 0.55
const HEIGHT := 1.15
const DROPS := 34
const COLOR := Color(0.78, 0.86, 0.9, 0.85)
## Over the surface, clear of its waves, metres.
const LIFT := 0.03
const AROUND := 48
const UP := 6

static var _shape: ArrayMesh

var _look := ShaderMaterial.new()
var _drops: CPUParticles3D
var _slow := 1.0
var _time := 0.0


## At `at` on the surface (global). power: 1 is an ordinary jump from the bank; duration: how many times as long as usual.
static func burst(parent: Node3D, at: Vector3, power: float = 1.0, color: Color = COLOR, duration: float = 1.0) -> WaterSplash:
	var splash := WaterSplash.new()
	parent.add_child(splash)
	splash.global_position = at + Vector3.UP * LIFT
	splash._build(power, color, duration)
	return splash


func _build(power: float, color: Color, duration: float) -> void:
	_slow = maxf(duration, 0.01)
	var radius := RADIUS * sqrt(power)
	_look.shader = preload("res://src/client/water_splash.gdshader")
	_look.set_shader_parameter("color", color)
	_look.set_shader_parameter("radius", radius)
	_look.set_shader_parameter("height", HEIGHT * power)
	_look.set_shader_parameter("seed", randf() * 20.0)
	material_override = _look
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _shape == null:
		_shape = _make_shape()
	mesh = _shape
	# The shader sizes it: far enough for the flat patch and the tallest tongue.
	custom_aabb = AABB(Vector3(-4.0 * radius, -0.1, -4.0 * radius), Vector3(8.0 * radius, HEIGHT * power + 0.2, 8.0 * radius))
	_drops = GhostLightning.drop_burst(self, roundi(DROPS * power), Vector3.UP, 32.0, Vector2(2.2, 5.6) * sqrt(power))
	_drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_drops.emission_sphere_radius = radius * 0.6
	var wet := StandardMaterial3D.new()
	wet.albedo_color = Color(color, 1.0)
	wet.roughness = 0.3
	_drops.material_override = wet
	_drops.emitting = _drops.visible
	_process(0.0)


func _process(delta: float) -> void:
	_time += delta / _slow
	if _time > RINGS:
		queue_free()
		return
	_look.set_shader_parameter("crown", minf(_time / CROWN, 1.0))
	_look.set_shader_parameter("spread", _time / RINGS)


## The crown and the flat patch, for every splash: the shader gives them their place.
static func _make_shape() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var add := func(uv: Vector2, upright: float) -> void:
		st.set_uv(uv)
		st.set_uv2(Vector2(upright, 0.0))
		st.add_vertex(Vector3(uv.x, 0.0, uv.y))
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		add.call(corner, 0.0)
	for i in AROUND:
		for j in UP:
			for step: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				add.call(Vector2((i + step.x) / AROUND, (j + step.y) / UP), 1.0)
	return st.commit()
