shader_type spatial;
// The hero's skin: cel shaded like toon.gdshader, but at the neck it turns into the space inside his head,
// which runs down onto the chest in veins (hero_space.gdshaderinc).
#include "res://src/client/toon_light.gdshaderinc"
#include "res://src/client/hero_space.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);

varying vec3 rest;
varying vec3 to_eye;

void vertex() {
	rest = CUSTOM0.xyz;
	to_eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz - VERTEX;
}

void fragment() {
	vec4 space = space_skin(rest, to_eye);
	ALBEDO = albedo.rgb * COLOR.rgb * (1.0 - space.a);
	EMISSION = space.rgb * space.a;  // space is not lit
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
