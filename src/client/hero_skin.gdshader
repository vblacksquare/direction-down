shader_type spatial;
// The hero's skin: cel shaded like toon.gdshader, but cut away on the head and where it turns into space at
// the neck (hero_space.gdshaderinc): the veil and neck_space.gdshader, its next pass, show there.
#include "res://src/client/toon_light.gdshaderinc"
#include "res://src/client/hero_space.gdshaderinc"
#include "res://src/client/hero_forming.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);

varying vec3 rest;

void vertex() {
	rest = CUSTOM0.xyz;
	VERTEX += forming_drift(rest, NORMAL);
}

void fragment() {
	float since = forming_since(rest);
	if (since < 0.0) {
		discard;
	}
	if (rest.y > SPACE_JAW || space_cel(space_on_neck(rest), 0.0) > 0.99) {
		discard;
	}
	ALBEDO = albedo.rgb * COLOR.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	EMISSION = SPACE_GLOW * 2.2 * forming_edge(since);
}
