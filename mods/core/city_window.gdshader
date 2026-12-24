shader_type spatial;
// A window or a lamp of the last city (city_lights.gd): warm, flat, and in its own time dark. The vertex colour is
// its place in the queue: at or under `held` it is one of the few that stay longest (doors, the lamps of the square),
// and among those the smaller goes later; every other takes its turn by the house it is in as well.
render_mode unshaded;

uniform vec3 warm : source_color = vec3(1.0, 0.6, 0.27);
uniform vec3 pale : source_color = vec3(1.0, 0.78, 0.5);
// What is seen when nobody is behind it: the sky in the glass.
uniform vec3 dark : source_color = vec3(0.055, 0.065, 0.11);
uniform float brightness = 1.25;
// The share of the city's windows that have gone out, 0 to 1.
uniform float gone = 0.18;
const float held = 0.35;

varying float turn;
varying float tone;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	vec3 house = MODEL_MATRIX[3].xyz;
	float at = COLOR.r;
	float own = hash(floor(house.xz * 0.1) + vec2(floor(VERTEX.y * 0.5), floor((VERTEX.x + VERTEX.z) * 0.9)) * 0.37);
	turn = at <= held ? at : held + fract(at * 7.31 + own) * (1.0 - held);
	tone = fract(at * 13.7 + own * 3.1);
}

void fragment() {
	// The flame gutters just before it goes.
	float left = (1.0 - gone) - turn;
	float lit = smoothstep(-0.004, 0.004, left);
	float gutter = 1.0 - 0.45 * (1.0 - smoothstep(0.0, 0.012, left)) * step(0.5, fract(TIME * 7.0 + tone * 9.0));
	vec3 light = mix(warm, pale, tone) * brightness * (0.62 + 0.5 * tone);
	ALBEDO = mix(dark, light * gutter, lit);
}
