shader_type spatial;
// The hero has no face: his head is a window into space (hero_space.gdshaderinc). This is the veil over it
// from the crown to the jaw (tools/blender/hero.py, face_liquid); below, the skin itself turns into space
// (hero_skin.gdshader). Nothing that reads as eyes, a nose or a mouth is ever drawn.
render_mode unshaded, cull_back;
#include "res://src/client/hero_space.gdshaderinc"

uniform float presence : hint_range(0.0, 1.0) = 0.5;  // brightens it with the ghost arm (Models.set_arm_presence)

varying vec3 rest;
varying vec3 to_eye;

void vertex() {
	rest = CUSTOM0.xyz;
	to_eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz - VERTEX;
}

void fragment() {
	if (rest.y < SPACE_JAW) {
		discard;
	}
	ALBEDO = space_face(rest, to_eye, dot(NORMAL, VIEW)) * (0.85 + 0.3 * presence);
}
