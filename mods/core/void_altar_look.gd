extends Node3D
## Client: the hidden altar (void_altar.gd): stones of the planet's own, on their far side the altar under a broken ring
## and its round floor, the motes of the void that drift over it, the worn air round it (void_altar_air.gd) and, once it
## has had its blood, the blood that overflows the bowl and the hole that opens in the ring with the sky over the
## Threshold.

const Air := preload("void_altar_air.gd")
const Table := preload("threshold_hole_table.gd")
const Hole := preload("void_altar.gdshader")
const Blood := preload("void_altar_blood.gdshader")
const Stone := preload("void_altar_stone.gdshader")
const FLOOR := "models/void_altar_floor.glb"
const HEAP := "models/void_altar_rocks.glb"
## For planets built over by the ancients: there a heap is of their blocks (tools/blender/void_altar.py).
const RUIN := "models/void_altar_ruin.glb"
const BUILT_OVER: PackedStringArray = ["native_city"]

## The hole: its middle and half its size, metres.
const GATE := Vector3(0.0, 2.75, 0.4)
const GATE_SIZE := 1.55
## The materials of the blood in the models: what runs once it has had its own, and what always does.
const FLOW := "void_flow"
const WEEP := "void_weep"
## So far the blood runs from the bowl, metres, and in how many seconds.
const REACH := 8.0
const RUNNING := 4.5
## The stone that was hewn here (void_altar_stone.gdshader), in the colour of this layer of the level's textures.
const HEWN := "native_stone"
const HEWN_LAYER := "rock"
## Where drops fall from: the lip of the bowl, and the hands of the figures.
const LIPS: Array[Vector3] = [Vector3(0.0, 1.36, 1.62), Vector3(0.76, 1.36, 0.85), Vector3(-0.76, 1.36, 0.85)]
const HANDS: Array[Vector3] = [Vector3(1.26, 2.05, 0.86), Vector3(-1.26, 2.05, 0.86)]
const DROP := Color(0.35, 0.006, 0.015)
const DUSK := Color(0.24, 0.13, 0.5)
const RIFT := Color(0.66, 0.46, 1.0)
const EMBER := Color(1.0, 0.7, 0.36)
const LAMP := 2.4
## What lights the altar and its figures from before them, always: where, how strong.
const FACE := Vector3(0.0, 3.1, 3.4)
const FACE_LAMP := 2.6
const FACE_COLOR := Color(0.95, 0.72, 0.68)
## From how near the motes over the heap are seen, metres.
const MOTES_SEEN := 40.0
const OPENING := 2.4
## The share of the hole's width the shadow of the black hole takes, from wherever one looks, and how far under the middle
## it stands.
const SHADOW := 0.2
const LOW := 0.12

var _gate: MeshInstance3D
var _material: ShaderMaterial
var _light: OmniLight3D
var _motes: CPUParticles3D
var _air: Air
var _blood: ShaderMaterial
var _slabs: ShaderMaterial
var _floor: Node3D
var _laid := false
var _clock := 0.0
var _known := false
var _open := false
var _leaving := false


func _init() -> void:
	var dir := (get_script() as Script).resource_path.get_base_dir()
	var planet := PlanetDef.current.id if PlanetDef.current else ""
	_blood = _make_blood(false)
	var weeping := _make_blood(true)
	var hewn := _hewn(false)
	_slabs = _hewn(true)
	var heap := (load(dir.path_join(RUIN if planet in BUILT_OVER else HEAP)) as PackedScene).instantiate() as Node3D
	_floor = (load(dir.path_join(FLOOR)) as PackedScene).instantiate() as Node3D
	for part: Node3D in [heap, _floor]:
		add_child(part)
		# The stone of this planet, with its ground climbing up the feet.
		RelicMaterials.dress(part)
		for node: Node in part.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			for i in mi.mesh.get_surface_count():
				var was := mi.mesh.surface_get_material(i)
				if was and was.resource_name == HEWN:
					mi.set_surface_override_material(i, _slabs if part == _floor else hewn)
				elif was and was.resource_name in [FLOW, WEEP]:
					mi.set_surface_override_material(i, _blood if was.resource_name == FLOW else weeping)
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for at in HANDS:
		add_child(_drops(at, 7))
	var face := OmniLight3D.new()
	face.position = FACE
	face.light_color = FACE_COLOR
	face.light_energy = FACE_LAMP
	face.omni_range = 7.0
	face.distance_fade_enabled = true
	face.distance_fade_begin = 30.0
	add_child(face)
	_air = Air.new()
	add_child(_air)
	_motes = _make_motes(64, 2.0)
	add_child(_motes)
	_air.glows(_motes)
	_light = OmniLight3D.new()
	_light.position = GATE + Vector3(0.0, 0.0, 0.9)
	_light.light_color = EMBER
	_light.light_energy = 0.0
	_light.omni_range = 9.0
	_light.visible = false
	add_child(_light)


func _ready() -> void:
	_settle.call_deferred()


func _settle() -> void:
	hang(ModMessages.world.level if ModMessages.world else null)


## Lays the floor along the ground it stands on, once.
func hang(level: Level) -> void:
	if level == null or _laid:
		return
	_laid = true
	for node: Node in _floor.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var into := mi.global_transform
		var out := ArrayMesh.new()
		for i in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(i)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for k in points.size():
				var at := into * points[k]
				points[k].y += level.layout.terrain_at(at.x, at.z) - global_position.y - 0.05
			arrays[Mesh.ARRAY_VERTEX] = points
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			out.surface_set_material(i, mi.mesh.surface_get_material(i))
		mi.mesh = out


static func _hewn(flat_floor: bool) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = Stone
	out.set_shader_parameter("stone_tex", preload("textures/void_altar_stone.png"))
	out.set_shader_parameter("flat_floor", flat_floor)
	var tex := LevelTextures.terrain()
	if not tex.is_empty():
		out.set_shader_parameter("albedo_tex", tex.albedo)
		out.set_shader_parameter("layer", float(LevelTextures.LAYERS.find(HEWN_LAYER)))
	return out


static func _make_blood(falls: bool) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = Blood
	out.set_shader_parameter("noise_tex", VoidFog.noise())
	out.set_shader_parameter("falls", falls)
	return out


static func _drops(at: Vector3, amount: int) -> CPUParticles3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = DROP
	material.roughness = 0.1
	material.emission_enabled = true
	material.emission = DROP
	material.emission_energy_multiplier = 0.4
	var mesh := SphereMesh.new()
	mesh.radius = 0.028
	mesh.height = 0.1
	mesh.radial_segments = 6
	mesh.rings = 3
	mesh.material = material
	var out := CPUParticles3D.new()
	out.mesh = mesh
	out.position = at
	out.amount = amount
	out.lifetime = 0.62
	out.randomness = 1.0
	out.local_coords = true
	out.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	out.emission_sphere_radius = 0.07
	out.direction = Vector3.DOWN
	out.spread = 4.0
	out.initial_velocity_min = 0.2
	out.initial_velocity_max = 0.6
	out.gravity = Vector3(0.0, -8.0, 0.0)
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


func _run_blood(share: float) -> void:
	_blood.set_shader_parameter("reach", REACH * share)
	_slabs.set_shader_parameter("reach", REACH * share)


func _process(delta: float) -> void:
	if _gate == null:
		return
	_clock += delta * (3.0 if _leaving else 1.0)
	_material.set_shader_parameter("clock", _clock)
	_light.light_energy = LAMP * float(_material.get_shader_parameter("torn_open")) * (0.92 + 0.08 * sin(_clock * 1.7))
	var camera := get_viewport().get_camera_3d()
	if camera:
		var to := _gate.global_position - camera.global_position
		var wide := GATE_SIZE / maxf(to.length(), GATE_SIZE)
		_material.set_shader_parameter("hole_dir", (to.normalized() + Vector3.DOWN * LOW * wide).normalized())
		_material.set_shader_parameter("radius", SHADOW * wide)


## `open`: it has had its blood; `leaving`: somebody has stepped in. Whoever comes later finds it as it is.
func show_state(open: bool, leaving: bool) -> void:
	var at_once := not _known
	_known = true
	_leaving = leaving
	if not open or _open:
		return
	_open = true
	_gate = gate()
	_material = _gate.material_override
	add_child(_gate)
	_light.visible = true
	for at in LIPS:
		add_child(_drops(at, 14))
	# A new cloud: one whose amount is changed while it flies draws a black disc.
	_motes.queue_free()
	_motes = _make_motes(100, 2.8)
	add_child(_motes)
	_air.glows(_motes)
	var hum := Sfx.loop("void_altar_hum", self)
	if hum:
		hum.position = GATE
	if at_once:
		_material.set_shader_parameter("torn_open", 1.0)
		_run_blood(1.0)
		return
	create_tween().tween_method(_run_blood, 0.0, 1.0, RUNNING).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	Sfx.play_at("void_altar_open", global_position)
	create_tween().tween_method(func(share: float) -> void: _material.set_shader_parameter("torn_open", share), 0.0, 1.0,
		OPENING).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## The hole, shut.
static func gate() -> MeshInstance3D:
	var material := ShaderMaterial.new()
	material.shader = Hole
	material.set_shader_parameter("lens", Table.lens())
	material.set_shader_parameter("streaks", Table.streaks())
	material.set_shader_parameter("cloud", Table.cloud())
	material.set_shader_parameter("noise_tex", VoidFog.noise())
	material.set_shader_parameter("radius", SHADOW * 0.2)
	material.set_shader_parameter("plain", not bool(Settings.values.far_scenery))
	material.set_shader_parameter("torn_open", 0.0)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * GATE_SIZE * 2.0
	var out := MeshInstance3D.new()
	out.mesh = quad
	out.material_override = material
	out.position = GATE
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


## Drawn by nobody but the loading's warm-up (VfxDef.play).
static func warm(parent: Node3D, args: Dictionary) -> void:
	if not args.get("warmup", false):
		return
	var out := gate()
	(out.material_override as ShaderMaterial).set_shader_parameter("torn_open", 1.0)
	parent.add_child(out)
	var blood := _make_blood(false)
	blood.set_shader_parameter("reach", REACH)
	var pool := MeshInstance3D.new()
	pool.mesh = QuadMesh.new()
	pool.material_override = blood
	out.add_child(pool)
	var slab := MeshInstance3D.new()
	slab.mesh = pool.mesh
	slab.material_override = _hewn(true)
	out.add_child(slab)
	out.create_tween().tween_callback(out.queue_free).set_delay(1.0)


## Few and slow. No fog covers them: they drift over the heap towards the border of the map and are the first that is
## seen of it, though not from across the map.
static func _make_motes(amount: int, fastest: float) -> CPUParticles3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = Air.spot()
	material.disable_fog = true
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE * 0.42
	mesh.material = material
	var out := CPUParticles3D.new()
	out.mesh = mesh
	out.amount = amount
	out.lifetime = 15.0
	out.preprocess = 15.0
	out.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	out.emission_box_extents = Vector3(1.3, 0.5, 0.4)
	out.position = Vector3(0.0, 1.5, 0.7)
	out.direction = Vector3(0.0, 0.16, -1.0)
	out.spread = 14.0
	out.gravity = Vector3.ZERO
	out.initial_velocity_min = 0.5
	out.initial_velocity_max = fastest
	out.scale_amount_min = 0.35
	out.scale_amount_max = 1.2
	var tint := Gradient.new()
	tint.set_color(0, DUSK)
	tint.set_color(1, RIFT)
	out.color_initial_ramp = tint
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.12, 0.8, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	out.color_ramp = fade
	out.visibility_range_end = MOTES_SEEN
	out.visibility_range_end_margin = Air.COMES
	out.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out
