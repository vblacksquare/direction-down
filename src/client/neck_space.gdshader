shader_type spatial;
// The part of the hero's skin that has turned into space: the neck and the veins running from it onto the
// chest. The next pass of hero_skin.gdshader, which leaves this place empty, so that one can see through it.
render_mode unshaded, blend_premul_alpha, depth_draw_always, depth_prepass_alpha, cull_back;
#include "res://src/client/hero_space.gdshaderinc"
#include "res://src/client/hero_forming.gdshaderinc"

uniform float presence : hint_range(0.0, 1.0) = 0.5;  // see Models.set_ghost_presence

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
	float inside = space_on_neck(rest);
	float shown = space_cel(inside, 0.0);
	// over the jaw the veil shows the head
	if (rest.y > SPACE_JAW || shown < 0.01 || space_behind_head(rest, to_eye, 0.8)) {
		discard;
	}
	vec4 part = space_neck(space_direction(rest - SPACE_HEAD, to_eye), inside, presence) * shown;
	ALBEDO = part.rgb + SPACE_GLOW * forming_edge(since) * shown;
	ALPHA = part.a;
}
