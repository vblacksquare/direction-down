shader_type spatial;
// A dead enemy burning away like paper (see EnemyBurn). It looks like the materials of the living one, which
// EnemyBurn copies into the uniforms, plus holes with glowing edges. A shader of its own, because `discard` and
// drawing both sides would make every living enemy dearer too.
render_mode cull_disabled;
#include "res://src/client/toon_light.gdshaderinc"
#include "res://src/client/vat.gdshaderinc"
#include "res://src/client/paper_burn.gdshaderinc"

uniform bool use_vat = false;
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, hint_default_white;
uniform float albedo_strength = 1.0;
uniform bool use_color = false;  // times the vertex and instance colour
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;
uniform bool emission_use_color = false;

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
	burnt = burn_share(INSTANCE_CUSTOM.a);
	burn_kind = burn_seed(MODEL_MATRIX);
	burn_at = burn_place(VERTEX, MODEL_MATRIX);
}

void fragment() {
	float left = burn_left(burn_at, burnt, burn_kind);
	if (left < 0.0) {
		discard;
	}
	vec3 c = albedo.rgb * albedo_strength * texture(albedo_texture, UV).rgb;
	vec3 e = emission.rgb * emission_energy;
	if (use_color) {
		c *= COLOR.rgb;
	}
	if (emission_use_color) {
		e *= COLOR.rgb;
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
