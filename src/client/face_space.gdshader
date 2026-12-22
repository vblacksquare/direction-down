shader_type spatial;
// The hero has no face: his head is a window into space (hero_space.gdshaderinc), see-through like his other
// ghostly parts. This is the veil over it from the crown to the jaw (tools/blender/hero.py, face_liquid);
// below, the skin itself turns into space (neck_space.gdshader). Nothing that reads as eyes, a nose or a
// mouth is ever drawn.
render_mode unshaded, blend_premul_alpha, depth_draw_always, depth_prepass_alpha, cull_back;
#include "res://src/client/hero_space.gdshaderinc"

uniform float presence : hint_range(0.0, 1.0) = 0.5;  // see Models.set_ghost_presence

varying vec3 rest;
varying vec3 to_eye;

void vertex() {
	rest = CUSTOM0.xyz;
	to_eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz - VERTEX;
}

void fragment() {
	if (rest.y < SPACE_JAW || space_behind_head(rest, to_eye, 0.8)) {
		discard;
	}
	vec4 part = space_part(space_direction(rest - SPACE_HEAD, to_eye), dot(NORMAL, VIEW), presence, 0.0);
	ALBEDO = part.rgb;
	ALPHA = part.a;
}
