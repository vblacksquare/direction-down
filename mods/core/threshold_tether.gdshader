shader_type spatial;
// A chain that runs from the station into the black hole: dark metal that the dust never pales, going to the black of
// the hole's shadow as it goes north, so that no end of it is ever seen.
render_mode cull_back, fog_disabled;

#include "res://src/client/painted_light.gdshaderinc"

uniform vec4 albedo : source_color = vec4(0.13, 0.117, 0.11, 1.0);
// Metres north of the middle of the station where it begins to go, and where nothing is left of it.
uniform float fade_from = 420.0;
uniform float fade_to = 860.0;

varying float north;

void vertex() {
	north = -(MODEL_MATRIX * vec4(VERTEX, 1.0)).z;
}

void fragment() {
	float left = 1.0 - smoothstep(fade_from, fade_to, north);
	ALBEDO = albedo.rgb * COLOR.rgb * left;
	ROUGHNESS = mix(1.0, 0.7, left);
	METALLIC = 0.3 * left;
	SPECULAR = 0.15 * left;
}
