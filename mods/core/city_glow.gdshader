shader_type spatial;
// What a window or a lamp of the last city throws on the wall, the ground and the air round it: a soft warm card
// added over the picture, no real light. It is gone with its window (city_turn.gdshaderinc).
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "city_turn.gdshaderinc"

uniform vec3 warm : source_color = vec3(1.0, 0.55, 0.22);
uniform float strength = 0.3;

varying float fall;
varying float lit;

void vertex() {
	float left = (1.0 - gone) - turn_of(COLOR.r, house_of(CUSTOM0, MODEL_MATRIX[3].xyz));
	lit = smoothstep(-0.004, 0.004, left);
	fall = COLOR.g;
}

void fragment() {
	// A card seen edge on would be a bright line: it thins away first.
	vec3 face = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	float facing = smoothstep(0.015, 0.16, abs(dot(face, normalize(VIEW))));
	float away = -VERTEX.z;
	// The haze takes it at a distance, and it is not a wall of light before the eyes.
	float fade = (1.0 - smoothstep(70.0, 170.0, away)) * smoothstep(0.3, 2.5, away);
	ALBEDO = warm;
	ALPHA = strength * pow(max(fall, 0.0), 1.6) * facing * fade * lit;
}
