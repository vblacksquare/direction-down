extends Node3D
## Client: the void round the hidden altar (void_altar_look.gd), where the place is worn thin: small tears in the air that
## open and shut, a dark haze low over the ground and motes that rise out of it. It is seen only from near by, so that
## nobody finds the altar from across the map.

const Tear := preload("void_altar_tear.gdshader")

const TEARS := 9
## How far from the altar they hang, and how high over the ground there, metres.
const AWAY := Vector2(4.5, 17.0)
const HIGH := Vector2(1.1, 2.9)
const TRIES := 8
const HAZE := 46
const MOTES := 120
## How far round the altar the haze and the motes come, metres.
const WIDE := 17.0
## From how near all this is seen, metres, and over how many it comes.
const SEEN := 34.0
const COMES := 10.0
const DUSK := Color(0.2, 0.1, 0.44)
const RIFT := Color(0.66, 0.46, 1.0)
const SHADE := Color(0.075, 0.042, 0.165)


var _tears: Array[MeshInstance3D] = []


func _ready() -> void:
	var material := tear_material()
	for i in TEARS:
		_tears.append(tear_mesh(material))
		add_child(_tears[i])
	add_child(_haze())
	add_child(_motes())
	for node in get_children():
		var drawn := node as GeometryInstance3D
		drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		drawn.visibility_range_end = SEEN
		drawn.visibility_range_end_margin = COMES
		drawn.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	_settle.call_deferred()


## Once the altar has been put where it stands: particles already flying would stay where it was made.
func _settle() -> void:
	hang(ModMessages.world.level if ModMessages.world else null)
	for node in get_parent().find_children("*", "CPUParticles3D", true, false):
		(node as CPUParticles3D).restart()


## Hangs the tears all round the altar, each in a part of the circle of its own, over open ground.
func hang(level: Level) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(global_position.round())
	for i in TEARS:
		var at := global_position
		for k in TRIES:
			var away := Vector3(rng.randf_range(AWAY.x, AWAY.y), 0.0, 0.0)
			at = global_position + away.rotated(Vector3.UP, TAU * (i + rng.randf_range(0.1, 0.9)) / TEARS)
			if level == null:
				break
			at.y = level.layout.terrain_at(at.x, at.z)
			if level.height_at(at.x, at.z) < at.y + 0.5:
				break
		_tears[i].scale = Vector3(rng.randf_range(0.7, 1.1), rng.randf_range(1.1, 2.3), 1.0)
		_tears[i].global_position = at + Vector3.UP * rng.randf_range(HIGH.x, HIGH.y)


static func tear_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = Tear
	material.set_shader_parameter("noise_tex", VoidFog.noise())
	return material


static func tear_mesh(material: ShaderMaterial) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = QuadMesh.new()
	out.material_override = material
	return out


## Dark, flat and slow, lying on the ground.
static func _haze() -> CPUParticles3D:
	var out := _cloud(HAZE, 4.6, 1.0)
	out.lifetime = 14.0
	out.preprocess = 14.0
	out.emission_box_extents = Vector3(WIDE * 0.8, 0.25, WIDE * 0.8)
	out.position.y = 0.8
	out.initial_velocity_min = 0.1
	out.initial_velocity_max = 0.45
	out.direction = Vector3.RIGHT
	out.spread = 180.0
	out.flatness = 1.0
	out.scale_amount_min = 0.6
	out.scale_amount_max = 1.3
	out.color = SHADE
	out.color_ramp = _fade(0.42)
	return out


## Out of the ground and up.
static func _motes() -> CPUParticles3D:
	var out := _cloud(MOTES, 0.16, 0.0)
	out.lifetime = 9.0
	out.preprocess = 9.0
	out.emission_box_extents = Vector3(WIDE, 0.4, WIDE)
	out.direction = Vector3.UP
	out.spread = 25.0
	out.initial_velocity_min = 0.15
	out.initial_velocity_max = 0.6
	out.scale_amount_min = 0.4
	out.scale_amount_max = 1.4
	var tint := Gradient.new()
	tint.set_color(0, DUSK)
	tint.set_color(1, RIFT)
	out.color_initial_ramp = tint
	out.color_ramp = _fade(0.9)
	return out


## Round soft sprites `size` metres wide, melting into what they touch within `soft` metres.
static func _cloud(amount: int, size: float, soft: float) -> CPUParticles3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = spot()
	material.disable_fog = true
	material.proximity_fade_enabled = soft > 0.0
	material.proximity_fade_distance = maxf(soft, 0.01)
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE * size
	mesh.material = material
	var out := CPUParticles3D.new()
	out.mesh = mesh
	out.amount = amount
	out.gravity = Vector3.ZERO
	out.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	return out


static func spot() -> GradientTexture2D:
	var out := GradientTexture2D.new()
	out.fill = GradientTexture2D.FILL_RADIAL
	out.fill_from = Vector2(0.5, 0.5)
	out.fill_to = Vector2(0.5, 0.0)
	out.width = 32
	out.height = 32
	out.gradient = Gradient.new()
	out.gradient.set_color(0, Color.WHITE)
	out.gradient.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	return out


## Slowly in, slowly out, `most` in between.
static func _fade(most: float) -> Gradient:
	var out := Gradient.new()
	out.offsets = PackedFloat32Array([0.0, 0.25, 0.7, 1.0])
	out.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, most), Color(1, 1, 1, most), Color(1, 1, 1, 0)])
	return out
