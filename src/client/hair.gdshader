shader_type spatial;
// The hero's hair: cel shaded near-black with star dust caught in it, the tips glowing in the ghost colour
// of his arm and leg (hero_space.gdshaderinc). UV.x is how far down its lock a point is, 0 at the scalp to 1
// at the tip (tools/blender/hero.py, _root_gradient).
#include "res://src/client/toon_light.gdshaderinc"
#include "res://src/client/hero_space.gdshaderinc"
#include "res://src/client/hero_forming.gdshaderinc"

uniform vec4 albedo : source_color = vec4(0.07, 0.115, 0.14, 1.0);
uniform float tip_glow = 0.9;

varying vec3 rest;
varying vec3 to_eye;

void vertex() {
	rest = CUSTOM0.xyz;
	VERTEX += forming_drift(rest, NORMAL);
	to_eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz - VERTEX;
}

void fragment() {
	float since = forming_since(rest);
	if (since < 0.0) {
		discard;
	}
	if (space_behind_head(rest, to_eye, 1.0)) {
		discard;
	}
	float tip = space_hair_tip(rest, UV.x);
	vec3 lit = SPACE_GLOW * vec3(0.1, 0.3, 0.36);
	ALBEDO = mix(albedo.rgb, lit, tip) * COLOR.rgb;
	EMISSION = lit * tip * tip * tip_glow + space_hair_dust(rest);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	EMISSION += SPACE_GLOW * 2.2 * forming_edge(since);
}
