shader_type spatial;
// A dead enemy burning away like paper (see EnemyBurn). It looks like the materials of the living one, which
// EnemyBurn copies into the uniforms, plus holes with glowing edges. A shader of its own, because `discard` and
// drawing both sides would make every living enemy dearer too. A living one that hides the hero from the camera is
// drawn with it as well, not burnt and see-through (EnemyVeil).
render_mode cull_disabled;
#include "res://src/client/toon_light.gdshaderinc"
#include "res://src/client/vat.gdshaderinc"
#include "res://src/client/paper_burn.gdshaderinc"
#include "res://src/client/veil.gdshaderinc"
#include "res://src/client/elite_glow.gdshaderinc"
// Defined for a giant (GiantClearing): the body opens where it would cover the hero or the camera stands in it.
#ifdef CLEARS
#include "res://src/client/giant_clearing.gdshaderinc"
#endif

uniform bool use_vat = false;
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, hint_default_white;
uniform float albedo_strength = 1.0;
uniform bool use_color = false;  // times the vertex and instance colour
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;
uniform bool emission_use_color = false;
uniform bool charged = false;  // see toon_surface.gdshaderinc; here its share comes by veil.gdshaderinc
uniform bool elite_edges = false;  // an elite glows along its edges, while it lives

// The fire of the edges and how much of what is near them it blackens. A condensing body has a cold light there and
// no char (EnemyAppearView).
uniform vec3 ember = vec3(1.0, 0.27, 0.03);
uniform vec3 ember_core = vec3(1.0, 0.72, 0.28);
uniform float char_share = 1.0;

void vertex() {
	if (use_vat) {
		vec3 position;
		vec3 normal;
		vec3 outline_normal;
		vat_sample(UV.x, INSTANCE_CUSTOM, position, normal, outline_normal);
		VERTEX = position;
		NORMAL = normal;
	}
	veil_shown = veil_share(COLOR.a);
	veil_light = veil_lights(COLOR.a);
	elite_kind = int(INSTANCE_CUSTOM.a + 0.5);
	burnt = burn_share(INSTANCE_CUSTOM.a);
	burn_kind = burn_seed(MODEL_MATRIX);
	burn_at = burn_place(VERTEX, MODEL_MATRIX);
#ifdef CLEARS
	vec2 giant = giant_stands(MODEL_MATRIX, CAMERA_POSITION_WORLD);
	giant_outside = giant.x;
	giant_before = giant.y;
#endif
}

void fragment() {
	float left = burnt > 0.0 ? burn_left(burn_at, burnt, burn_kind) : 1.0;
	if (left < 0.0 || veiled(FRAGCOORD.xy, IN_SHADOW_PASS)) {
		discard;
	}
#ifdef CLEARS
	// From inside, a living body is not there, as when it is whole; a burning one shows its inside through its holes.
	if ((!IN_SHADOW_PASS && !FRONT_FACING && burnt <= 0.0) || in_clearing(VERTEX, FRAGCOORD.xy, VIEW_MATRIX, IN_SHADOW_PASS)) {
		discard;
	}
#endif
	vec3 c = albedo.rgb * albedo_strength * texture(albedo_texture, UV).rgb;
	vec3 e = emission.rgb * emission_energy;
	if (use_color) {
		c *= COLOR.rgb;
	}
	if (emission_use_color) {
		e *= COLOR.rgb;
	}
	if (charged) {
		e *= veil_light;
	}
	if (elite_edges && elite_kind > 0 && burnt <= 0.0) {
		float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		e += elite_colors[elite_kind].rgb * (0.08 + 1.4 * rim * rim);
	}
	// Bands with clear edges, like the rest of the picture: white-hot, ember, char.
	float charred = (1.0 - smoothstep(0.09, 0.15, left)) * char_share;
	float edge = 1.0 - smoothstep(0.045, 0.06, left);
	float core = 1.0 - smoothstep(0.014, 0.022, left);
	c = mix(c, vec3(0.012, 0.01, 0.01), charred);
	if (!FRONT_FACING) {
		c *= 0.4;
		e *= 0.2;
	}
	ALBEDO = c;
	EMISSION = mix(e * (1.0 - charred), mix(ember * 1.6, ember_core * 2.6, core), edge);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
