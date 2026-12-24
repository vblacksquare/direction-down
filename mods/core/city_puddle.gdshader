shader_type spatial;
// A puddle in a street of the last city (material "nc_puddle"): dark water that takes the sky, and in it the streak
// of a window's light while that window burns. Vertex colour: red the place of the window in the queue, green how
// much of its light lies here, blue how deep (0 at the edge).
render_mode blend_mix, depth_draw_never, shadows_disabled;

#include "city_turn.gdshaderinc"

uniform vec3 water : source_color = vec3(0.03, 0.04, 0.07);
// The sky in it, seen at a low angle.
uniform vec3 sky : source_color = vec3(0.3, 0.34, 0.52);
uniform vec3 warm : source_color = vec3(1.0, 0.6, 0.27);

varying float lit;
varying float streak;
varying float deep;
varying vec3 world_pos;

void vertex() {
	float left = (1.0 - gone) - turn_of(COLOR.r, house_of(CUSTOM0, MODEL_MATRIX[3].xyz));
	lit = smoothstep(-0.004, 0.004, left);
	streak = COLOR.g;
	deep = COLOR.b;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float ripple = sin(world_pos.x * 7.0 + TIME * 0.9) * sin(world_pos.z * 5.0 - TIME * 0.7);
	float low = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = water;
	// Wet, but dull to the moon: a sharper shine lit a whole puddle white, a lamp lying in the street.
	ROUGHNESS = 0.35;
	SPECULAR = 0.12;
	EMISSION = sky * (0.05 + 0.28 * pow(low, 4.0) + 0.015 * ripple)
			+ warm * lit * pow(max(streak, 0.0), 1.3) * (0.8 + 0.3 * ripple);
	ALPHA = smoothstep(0.0, 0.3, deep) * 0.9;
}
