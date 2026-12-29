shader_type spatial;
// Rime climbing what stands on the ground at base_y: at amount 0 none of it, at 1 all of it up to `high` metres.
render_mode blend_mix, depth_draw_never, cull_back;

uniform float amount = 0.0;
uniform float base_y = 0.0;
uniform float high = 2.7;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void fragment() {
	float ragged = noise(world * 3.1) * 0.65 + noise(world * 11.0) * 0.35;
	float up = (world.y - base_y) / high;
	float edge = amount * 1.25 - up - ragged * 0.35 - 0.08;
	float cover = smoothstep(0.0, 0.08, edge);
	ALBEDO = mix(vec3(0.45, 0.62, 0.85), vec3(0.82, 0.9, 1.0), noise(world * 7.0));
	ALPHA = cover * (0.55 + 0.4 * ragged) * step(0.001, amount);
	ROUGHNESS = 0.45;
	// The front of the frost is brightest, so that it is seen to climb.
	EMISSION = vec3(0.18, 0.32, 0.55) * cover * (1.0 - smoothstep(0.08, 0.35, edge));
}
