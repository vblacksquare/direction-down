extends Node3D
## Client: the hidden altar (void_altar.gd): the station's sealed door, a bowl on its steps, the motes of the void that
## drift out of it, and, once it has had its blood, the hole over the Threshold seen through it.

const Table := preload("threshold_hole_table.gd")
const Stone := preload("threshold_stone.gdshader")
const Door := preload("void_altar.gdshader")
const DOOR := "level/threshold/th_door_sealed.glb"
const BOWL := "level/threshold/th_brazier.glb"

## The door is modelled twelve metres wide for the station; here it is this share of it.
const SCALE := 0.45
## Its steps reach farther to the front than its back does: the middle of the whole is the middle of its body.
const BACK := -0.3
const BOWL_SCALE := 0.36
const BOWL_AT := Vector3(0.0, 0.3, 0.72)
## The opening: its middle and half its size, metres.
const GATE := Vector3(0.0, 1.92, -0.32)
const GATE_SIZE := Vector2(1.32, 1.42)
const BLOOD := Color(0.2, 0.004, 0.008)
const DUSK := Color(0.24, 0.13, 0.5)
const RIFT := Color(0.66, 0.46, 1.0)
const EMBER := Color(1.0, 0.7, 0.36)
## The materials of the models that are metal; `th_ember` and `th_void` are drawn otherwise.
const METAL := ["th_metal", "th_rust"]
const LAMP := 2.4
const OPENING := 2.4
## Shut, it is not to be seen from farther than this, metres from the camera, and comes out of the fog over so many.
const SEEN := 26.0
const SEEN_FADE := 9.0
## While it fades it is drawn with what is see-through: before the fog past the border, which has to cover it.
const UNDER_FOG := Level.BORDER_PRIORITY - 1
## The angle the shadow of the hole takes behind the door, radians.
const HOLE := 0.075

var _gate: MeshInstance3D
var _material: ShaderMaterial
var _light: OmniLight3D
var _motes: CPUParticles3D
var _blood: StandardMaterial3D
var _meshes: Array[MeshInstance3D] = []
var _clock := 0.0
var _known := false
var _open := false
var _leaving := false


func _init() -> void:
	var dir := (get_script() as Script).resource_path.get_base_dir()
	_blood = StandardMaterial3D.new()
	_blood.albedo_color = Color(0.02, 0.018, 0.022)
	_blood.roughness = 0.9
	_blood.render_priority = UNDER_FOG
	_piece(dir.path_join(DOOR), Vector3(0.0, 0.0, BACK), SCALE)
	_piece(dir.path_join(BOWL), BOWL_AT, BOWL_SCALE)
	_hide_beyond(SEEN, SEEN_FADE)
	_motes = _make_motes()
	add_child(_motes)
	_light = OmniLight3D.new()
	_light.position = GATE + Vector3(0.0, 0.0, 1.1)
	_light.light_color = EMBER
	_light.light_energy = 0.0
	_light.omni_range = 9.0
	_light.visible = false
	add_child(_light)


func _process(delta: float) -> void:
	if _gate == null:
		return
	_clock += delta * (3.0 if _leaving else 1.0)
	_material.set_shader_parameter("clock", _clock)
	_light.light_energy = LAMP * float(_material.get_shader_parameter("torn_open")) * (0.92 + 0.08 * sin(_clock * 1.7))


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
	# Behind the door as it stands: the way it is turned is known by now.
	_material.set_shader_parameter("hole_dir", (global_basis * Vector3(0.0, -0.02, -1.0)).normalized())
	add_child(_gate)
	_light.visible = true
	_hide_beyond(0.0, 0.0)
	_blood.albedo_color = BLOOD
	_blood.roughness = 0.12
	_motes.amount = 100
	_motes.initial_velocity_max = 2.8
	var hum := Sfx.loop("void_altar_hum", self)
	if hum:
		hum.position = GATE
	if at_once:
		_material.set_shader_parameter("torn_open", 1.0)
		return
	Sfx.play_at("void_altar_open", global_position)
	create_tween().tween_method(func(share: float) -> void: _material.set_shader_parameter("torn_open", share), 0.0, 1.0,
		OPENING).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## The window in the door, shut.
static func gate() -> MeshInstance3D:
	var material := ShaderMaterial.new()
	material.shader = Door
	material.set_shader_parameter("lens", Table.lens())
	material.set_shader_parameter("streaks", Table.streaks())
	material.set_shader_parameter("cloud", Table.cloud())
	material.set_shader_parameter("noise_tex", VoidFog.noise())
	material.set_shader_parameter("radius", HOLE)
	material.set_shader_parameter("plain", not bool(Settings.values.far_scenery))
	material.set_shader_parameter("torn_open", 0.0)
	var quad := QuadMesh.new()
	quad.size = GATE_SIZE * 2.0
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
	out.create_tween().tween_callback(out.queue_free).set_delay(1.0)


func _piece(path: String, at: Vector3, size: float) -> void:
	var piece := (load(path) as PackedScene).instantiate() as Node3D
	piece.position = at
	piece.scale = Vector3.ONE * size
	add_child(piece)
	for node: Node in piece.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		_meshes.append(mi)
		for i in mi.mesh.get_surface_count():
			var was := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if was:
				mi.set_surface_override_material(i, _paint(was))


## `metres` 0: seen from anywhere. Where the renderer cannot fade it, it is there at once.
func _hide_beyond(metres: float, fade: float) -> void:
	for mi in _meshes:
		mi.visibility_range_end = metres
		mi.visibility_range_end_margin = fade
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF if metres > 0.0 \
			else GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED


func _paint(was: BaseMaterial3D) -> Material:
	if was.resource_name == "th_void":
		return _blood
	var out := ShaderMaterial.new()
	out.shader = Stone
	out.render_priority = UNDER_FOG
	# No fire has burned in the bowl for ages: what lay in it is a crust.
	out.set_shader_parameter("albedo", Color(0.05, 0.03, 0.035) if was.resource_name == "th_ember" else was.albedo_color)
	out.set_shader_parameter("metal", 1.0 if was.resource_name in METAL else 0.0)
	return out


## Few and slow. No fog covers them: they drift up to the border of the map and are all there is to be seen from there.
static func _make_motes() -> CPUParticles3D:
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	soft.width = 32
	soft.height = 32
	soft.gradient = Gradient.new()
	soft.gradient.set_color(0, Color.WHITE)
	soft.gradient.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = soft
	material.disable_fog = true
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE * 0.42
	mesh.material = material
	var out := CPUParticles3D.new()
	out.mesh = mesh
	out.amount = 64
	out.lifetime = 15.0
	out.preprocess = 15.0
	out.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	out.emission_box_extents = Vector3(1.6, 1.4, 0.3)
	out.position = Vector3(0.0, 1.7, 0.4)
	out.direction = Vector3(0.0, 0.06, 1.0)
	out.spread = 14.0
	out.gravity = Vector3.ZERO
	out.initial_velocity_min = 0.5
	out.initial_velocity_max = 2.0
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
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out
