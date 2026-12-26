extends RefCounted
## Client: the looks of the wandering lights (warm_mire_lights.gd). True and false are drawn alike: only what they do
## tells them apart. A pale, soft flame with no body, a few sparks falling behind it, a weak cold light on what it
## passes and a thin voice near it.

const Lights := preload("warm_mire_lights.gd")

const GLOW_SHADER := "
shader_type spatial;
render_mode blend_add, depth_draw_never, unshaded, shadows_disabled, cull_disabled, fog_disabled;
// A soft flame: a small heart, a wide faint halo, flickering like breath. It faces the eye.
uniform vec3 color : source_color = vec3(0.83, 0.95, 0.96);
uniform float shown = 1.0;
uniform float heart = 0.12;
uniform float strength = 1.5;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	// Drawn a little taller than wide, with an unsteady tip.
	q.y = q.y * (q.y < 0.0 ? 0.82 : 1.15) + 0.012 * sin(TIME * 7.0 + q.x * 9.0);
	float r = length(q);
	float beat = 0.86 + 0.09 * sin(TIME * 3.1) + 0.05 * sin(TIME * 8.7);
	float core = 1.0 - smoothstep(heart * 0.3, heart * beat * 1.6, r);
	float halo = pow(max(1.0 - r, 0.0), 2.2) * 0.42 * beat;
	ALBEDO = color * (core + halo) * strength;
	ALPHA = shown;
}
"


static func light(entity: Dictionary) -> Node3D:
	return Flame.new(entity)


class Flame extends Node3D:
	var _entity: Dictionary
	var _body := Node3D.new()
	var _glow: ShaderMaterial
	var _lamp := OmniLight3D.new()
	var _sparks := CPUParticles3D.new()
	var _voice: Node

	func _init(entity: Dictionary) -> void:
		_entity = entity

	func _ready() -> void:
		# The entity itself stays where its way begins; what is seen goes by the clock.
		_body.top_level = true
		add_child(_body)
		var shader := Shader.new()
		shader.code = GLOW_SHADER
		_glow = ShaderMaterial.new()
		_glow.shader = shader
		var quad := MeshInstance3D.new()
		var mesh := QuadMesh.new()
		mesh.size = Vector2(2.6, 2.6)
		quad.mesh = mesh
		quad.material_override = _glow
		quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_body.add_child(quad)
		_lamp.light_color = Color(0.74, 0.9, 1.0)
		_lamp.omni_range = 9.0
		_lamp.light_energy = 0.0
		_lamp.shadow_enabled = false
		_lamp.distance_fade_enabled = true
		_lamp.distance_fade_begin = 60.0
		_body.add_child(_lamp)
		_spark_setup()
		_body.add_child(_sparks)
		_process(0.0)
		_voice = Sfx.loop("mire_wisp", _body)

	func _spark_setup() -> void:
		var dot := QuadMesh.new()
		dot.size = Vector2(0.11, 0.11)
		var look := StandardMaterial3D.new()
		look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		look.vertex_color_use_as_albedo = true
		var soft := GradientTexture2D.new()
		soft.fill = GradientTexture2D.FILL_RADIAL
		soft.fill_from = Vector2(0.5, 0.5)
		soft.fill_to = Vector2(0.5, 0.0)
		var fade := Gradient.new()
		fade.set_color(0, Color.WHITE)
		fade.set_color(1, Color(1, 1, 1, 0))
		soft.gradient = fade
		look.albedo_texture = soft
		dot.material = look
		_sparks.mesh = dot
		_sparks.amount = 16
		_sparks.lifetime = 2.2
		# They stay where they were shed: a thin trail shows which way it went.
		_sparks.local_coords = false
		_sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		_sparks.emission_sphere_radius = 0.18
		_sparks.gravity = Vector3(0.0, -0.22, 0.0)
		_sparks.initial_velocity_min = 0.02
		_sparks.initial_velocity_max = 0.14
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.85, 0.95, 0.95, 0.85))
		ramp.set_color(1, Color(0.35, 0.55, 0.6, 0.0))
		_sparks.color_ramp = ramp
		_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	func _process(_delta: float) -> void:
		var world := _world()
		if world == null:
			return
		var state: Dictionary = _entity.state
		var now := Lights.where(state, world.run_time)
		var shown: float = now.shown
		_body.global_position = now.at
		_body.visible = shown > 0.01 or _sparks.emitting
		_glow.set_shader_parameter("shown", shown)
		_lamp.light_energy = 2.2 * shown
		_sparks.emitting = shown > 0.5
		if is_instance_valid(_voice):
			_voice.set("volume_linear", db_to_linear(-12.0) * shown)
		# The sigh of a false light going out, heard by those near when it happens.
		if state.has("sprung") and not has_meta("sighed"):
			set_meta("sighed", true)
			if world.run_time - float(state.sprung) < 1.0:
				Sfx.play_at("mire_wisp_gone", now.at)

	func _world() -> World:
		var node: Node = get_parent()
		while node:
			if node is World:
				return node
			node = node.get_parent()
		return null
