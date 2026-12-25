shader_type spatial;
render_mode cull_disabled;
// Cloth hanging from a hero (worn.gd), in the cel shading of everything else: fixed at y = 0, it waves the more the lower
// down, and streams behind as he runs.
#include "res://src/client/toon_light.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;
uniform float reach = 0.5;  // metres, from the fixed edge to the hem
// Where the air pushes the hem, metres.
instance uniform vec3 push = vec3(0.0);

void vertex() {
	float loose = clamp(-VERTEX.y / reach, 0.0, 1.0);
	float wide = loose * loose * reach;
	float streaming = min(length(push) * 4.0, 1.0);
	float wave = sin(TIME * (2.1 + streaming * 7.0) + VERTEX.y * 11.0 + VERTEX.x * 6.0);
	VERTEX += push * loose * loose * 1.6;
	VERTEX.y += dot(push, push) * loose * 1.4;
	VERTEX.z += (wave * 0.05 + 0.05) * wide * (1.0 + streaming);
	VERTEX.x += sin(TIME * 1.3 + VERTEX.y * 7.0) * 0.03 * wide;
}

void fragment() {
	ALBEDO = albedo.rgb * COLOR.rgb;
	EMISSION = emission.rgb * emission_energy;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
