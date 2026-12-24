shader_type spatial;
// A window or a lamp of the last city (city_lights.gd): warm, flat, and in its own time dark.
render_mode unshaded;

#include "city_turn.gdshaderinc"

uniform vec3 warm : source_color = vec3(1.0, 0.6, 0.27);
uniform vec3 pale : source_color = vec3(1.0, 0.78, 0.5);
// What is seen when nobody is behind it: the sky in the glass.
uniform vec3 dark : source_color = vec3(0.055, 0.065, 0.11);
uniform float brightness = 1.25;

varying float turn;
varying float tone;

void vertex() {
	vec3 house = house_of(CUSTOM0, MODEL_MATRIX[3].xyz);
	turn = turn_of(COLOR.r, house);
	tone = fract(COLOR.r * 13.7 + hash(floor(house.xz * 0.1)) * 3.1);
}

void fragment() {
	// The flame gutters just before it goes.
	float left = (1.0 - gone) - turn;
	float lit = smoothstep(-0.004, 0.004, left);
	float gutter = 1.0 - 0.45 * (1.0 - smoothstep(0.0, 0.012, left)) * step(0.5, fract(TIME * 7.0 + tone * 9.0));
	vec3 light = mix(warm, pale, tone) * brightness * (0.62 + 0.5 * tone);
	ALBEDO = mix(dark, light * gutter, lit);
}
