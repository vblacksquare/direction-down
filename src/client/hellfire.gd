class_name Hellfire
extends MeshInstance3D
## Client, looks only: the planet burning after the ship's shot (Evacuation, EvacuationView). This node is the quad over
## the screen that draws the burning land, the flames, the smoke and the sky (hellfire.gdshader); under it are the sparks
## and ash in the air (hellfire_embers.gdshader). The colours and pictures are LOOK, which a mod changes with the hook
## "finale.look".

## Over the void fog, under the shot (OrbitalSight).
const PRIORITY := VoidFog.PRIORITY + 3
## Steps through the flames for every pixel, and with the volumetric fog switched off in the settings.
const STEPS := 28
const STEPS_LOW := 13
## Columns of smoke over the land, the same two ways (the shader has room for this many).
const COLUMNS := 24
const COLUMNS_LOW := 10
## Sparks and flakes of ash about the camera with the "particle amount" setting at its most.
const EMBERS := 2600
## Where the columns of smoke stand: no nearer to the centre than this, spread out to this, metres.
const COLUMNS_FROM := 75.0
const COLUMNS_TO := 470.0
## The ground's highest and lowest points are looked for this far apart, metres.
const GROUND_SAMPLE := 8.0

## The keys of LOOK that are pictures -> the uniform each goes to.
const PICTURES := {"noise": "noise_tex", "cracks": "crack_tex"}

## The pictures (made by tools/blender/fire_textures.py) and the colours; every key is a uniform of the shaders but the
## two pictures, "noise" and "cracks".
const LOOK := {
	"noise": "res://mods/core/textures/fire_noise.png",
	"cracks": "res://mods/core/textures/fire_cracks.png",
	"char_color": Color(0.085, 0.066, 0.064),
	"ash_color": Color(0.235, 0.205, 0.2),
	"ember_color": Color(1.0, 0.55, 0.16),
	"ember_deep": Color(0.56, 0.09, 0.02),
	"flame_core": Color(1.0, 0.47, 0.09),
	"flame_color": Color(0.76, 0.15, 0.025),
	"flame_edge": Color(0.37, 0.04, 0.015),
	"smoke_color": Color(0.12, 0.095, 0.1),
	"sky_color": Color(0.13, 0.085, 0.11),
	"horizon_color": Color(0.62, 0.2, 0.07),
	"dust_color": Color(0.4, 0.29, 0.22),
}

var _fire: ShaderMaterial
var _air: ShaderMaterial
var _embers: MultiMeshInstance3D
## The columns for _placed_at, as the shader takes them, and how many of them.
var _columns: Array[Vector4] = []
var _placed_at := Vector3.INF


func _init() -> void:
	var look := LOOK.duplicate()
	if Hooks.has_handlers("finale.look"):
		look = Hooks.emit("finale.look", {"part": "fire", "look": look}).look
	_fire = _material(preload("res://src/client/hellfire.gdshader"), look, PRIORITY)
	_air = _material(preload("res://src/client/hellfire_embers.gdshader"), look, PRIORITY + 1)
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	mesh = quad
	material_override = _fire
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader puts it before the camera: always in view.
	custom_aabb = AABB(Vector3.ONE * -5000.0, Vector3.ONE * 10000.0)
	_embers = MultiMeshInstance3D.new()
	_embers.multimesh = MultiMesh.new()
	_embers.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	var spark := QuadMesh.new()
	spark.size = Vector2.ONE
	_embers.multimesh.mesh = spark
	_count_embers(Graphics.particles(EMBERS))
	_embers.material_override = _air
	_embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_embers.custom_aabb = custom_aabb
	add_child(_embers)
	visible = false


## Takes the level's ground: `height` is func(x, z) of the world, `half` how far from the middle it reaches, metres.
## Flames are walked from over its highest point down to under its lowest.
func settle(height: Callable, half: float) -> void:
	var low := INF
	var high := -INF
	var steps := ceili((half - 1.0) * 2.0 / GROUND_SAMPLE)
	for i in steps + 1:
		for j in steps + 1:
			var h := float(height.call(lerpf(1.0 - half, half - 1.0, float(i) / steps),
				lerpf(1.0 - half, half - 1.0, float(j) / steps)))
			low = minf(low, h)
			high = maxf(high, h)
	_fire.set_shader_parameter("ground_low", low)
	_fire.set_shader_parameter("ground_high", high)


## The land burns out to `front` metres from `center` (the server's circle; what is seen is ragged, and later runs on
## to the horizon), `since` seconds after the shot; speed: how fast that circle widens, m/s.
func show_fire(center: Vector3, front: float, since: float, speed: float) -> void:
	visible = since >= 0.0
	if not visible:
		return
	var low: bool = not Settings.values.volumetric_fog
	if _placed_at != center:
		_place_columns(center, maxf(speed, 1.0))
	_count_embers(Graphics.particles(EMBERS))
	for m: ShaderMaterial in [_fire, _air]:
		m.set_shader_parameter("center", center)
		m.set_shader_parameter("front", front)
		m.set_shader_parameter("since", since)
		m.set_shader_parameter("speed", speed)
	_fire.set_shader_parameter("steps", STEPS_LOW if low else STEPS)
	_show_columns(COLUMNS_LOW if low else COLUMNS)


func _material(shader: Shader, look: Dictionary, priority: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.render_priority = priority
	for key: String in look:
		if not PICTURES.has(key):
			m.set_shader_parameter(key, look[key])
			continue
		var picture := ModFiles.texture(str(look[key]))
		if picture == null:
			push_warning("[finale] no picture %s" % look[key])
		m.set_shader_parameter(PICTURES[key], picture)
	# The terrain under the flames.
	GroundBlend.register(m)
	return m


func _count_embers(count: int) -> void:
	var mm := _embers.multimesh
	if mm.instance_count == count:
		return
	mm.instance_count = count
	# The shader places every one by its number: the transforms only have to be there.
	for i in count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)


## Columns of smoke at places of their own round `center`, each starting as the fire gets there.
func _place_columns(center: Vector3, speed: float) -> void:
	_placed_at = center
	_columns.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(roundi(center.x), roundi(center.z)))
	var turn := rng.randf() * TAU
	for i in COLUMNS:
		# The golden angle and a square root spread them evenly; the first are the nearest.
		var dist := lerpf(COLUMNS_FROM, COLUMNS_TO, sqrt(float(i) / COLUMNS)) + rng.randf_range(-14.0, 14.0)
		var angle := turn + i * 2.39996 + rng.randf_range(-0.3, 0.3)
		_columns.append(Vector4(center.x + cos(angle) * dist, center.z + sin(angle) * dist,
			rng.randf_range(8.0, 16.0) + dist * 0.025, dist / speed + rng.randf_range(0.15, 0.7)))


## The shader takes them nearest to the camera first; with fewer of them, every other one stays.
func _show_columns(count: int) -> void:
	var chosen: Array[Vector4] = []
	for i in count:
		chosen.append(_columns[i * _columns.size() / count])
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera:
		var eye := Vector2(camera.global_position.x, camera.global_position.z)
		chosen.sort_custom(func(a: Vector4, b: Vector4) -> bool:
			return eye.distance_squared_to(Vector2(a.x, a.y)) < eye.distance_squared_to(Vector2(b.x, b.y)))
	_fire.set_shader_parameter("column_count", chosen.size())
	_fire.set_shader_parameter("columns", PackedVector4Array(chosen))
