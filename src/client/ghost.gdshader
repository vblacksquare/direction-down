shader_type spatial;
// A ghostly part of the hero's body, his arm, his leg or the hand that flies off with the polearm: a window
// into the same space as his head (hero_space.gdshaderinc), as solid as his mana is full.
render_mode unshaded, blend_premul_alpha, depth_draw_always, depth_prepass_alpha, cull_back;
#include "res://src/client/hero_space.gdshaderinc"
#include "res://src/client/hero_forming.gdshaderinc"

// The middle of the part in the rest pose: the sky is centred on it.
uniform vec3 anchor = vec3(0.0, 1.0, 0.0);
uniform float presence : hint_range(0.0, 1.0) = 0.5;  // see Models.set_ghost_presence
// A burst of power through the part (the leg driving a dash): it turns solid and blazes.
uniform float surge : hint_range(0.0, 1.0) = 0.0;
// How much of the part is shown at all, 0 to 1 (the ghost hand that flies off with the polearm is 0 until then).
uniform float fade : hint_range(0.0, 1.0) = 1.0;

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
	if (fade < 0.01) {
		discard;
	}
	vec4 part = space_part(space_direction(rest - anchor, to_eye), dot(NORMAL, VIEW), presence, surge) * fade;
	ALBEDO = part.rgb + SPACE_GLOW * forming_edge(since) * fade;
	ALPHA = part.a;
}
