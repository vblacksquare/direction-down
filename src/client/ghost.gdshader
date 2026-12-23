shader_type spatial;
// A ghostly part of the hero's body, his arm, his leg or the hand that flies off with the polearm: a window
// into the same space as his head (hero_space.gdshaderinc), as solid as his mana is full.
render_mode unshaded, blend_premul_alpha, depth_draw_always, depth_prepass_alpha, cull_back;
#include "res://src/client/hero_space.gdshaderinc"
#include "res://src/client/hero_forming.gdshaderinc"

// The middle of the part in the rest pose: the sky is centred on it.
uniform vec3 anchor = vec3(0.0, 1.0, 0.0);
// Turns the sky inside the part. The hero is seen from behind, where the galaxy crosses him; a part that hangs any
// other way (GhostHand.turn_sky) would show the dark beside it.
uniform mat3 sky_turn = mat3(1.0);
uniform float presence : hint_range(0.0, 1.0) = 0.5;  // see Models.set_ghost_presence
// A burst of power through the part (the leg driving a dash): it turns solid and blazes.
uniform float surge : hint_range(0.0, 1.0) = 0.0;
// How much of the part is shown at all, 0 to 1 (the ghost hand that flies off with the polearm is 0 until then).
uniform float fade : hint_range(0.0, 1.0) = 1.0;
// A part that ends in nothing (GhostHand's forearm): whole at the first point, rest pose, torn away toward the second.
// The same point twice: it is whole.
uniform vec3 torn_from = vec3(0.0);
uniform vec3 torn_to = vec3(0.0);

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
	vec3 torn = torn_to - torn_from;
	float lip = 0.0;
	if (dot(torn, torn) > 0.0) {
		float along = dot(rest - torn_from, torn) / dot(torn, torn);
		float left = space_noise(rest * vec3(55.0, 16.0, 55.0) + vec3(0.0, TIME * 1.5, 0.0)) - along;
		if (along > 0.0 && left < 0.0) {
			discard;
		}
		lip = along > 0.0 ? 1.0 - smoothstep(0.0, 0.12, left) : 0.0;
	}
	vec4 part = space_part(space_direction(sky_turn * (rest - anchor), sky_turn * to_eye), dot(NORMAL, VIEW), presence, surge) * fade;
	ALBEDO = part.rgb + SPACE_GLOW * (forming_edge(since) + 0.6 * lip) * fade;
	ALPHA = part.a;
}
