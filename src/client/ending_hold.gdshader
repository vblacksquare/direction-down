shader_type spatial;
// The colour going out of those who stayed (EndingHold), laid over what they are drawn with: stone creeping up from
// the floor until nothing of them is left but their shape, and dust settling on what faces up.

render_mode blend_mix, depth_draw_opaque, diffuse_lambert, specular_disabled;

uniform float stone = 0.0;
uniform float dust = 0.0;
uniform float floor_y = 0.0;

varying vec3 world;
varying vec3 way;

float speck(vec3 p) {
	uvec3 q = uvec3(ivec3(floor(p)) + 1024) * uvec3(1597334673u, 3812015801u, 2798796415u);
	uint n = (q.x ^ q.y ^ q.z) * 1597334673u;
	return float(n >> 8u) / 16777215.0;
}

float soft(vec3 p) {
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec3 i = floor(p);
	float a = mix(mix(speck(i), speck(i + vec3(1.0, 0.0, 0.0)), f.x),
			mix(speck(i + vec3(0.0, 1.0, 0.0)), speck(i + vec3(1.0, 1.0, 0.0)), f.x), f.y);
	float b = mix(mix(speck(i + vec3(0.0, 0.0, 1.0)), speck(i + vec3(1.0, 0.0, 1.0)), f.x),
			mix(speck(i + vec3(0.0, 1.0, 1.0)), speck(i + vec3(1.0)), f.x), f.y);
	return mix(a, b, f.z);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	way = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	float grain = soft(world * 5.0) * 0.65 + soft(world * 17.0) * 0.35;
	// It climbs ragged from the feet: a hero is under 2.5 m.
	float climbed = stone * 3.0 - max(world.y - floor_y, 0.0) - (grain - 0.5) * 0.7;
	float there = smoothstep(0.0, 0.18, climbed) * step(0.001, stone);
	vec3 rock = mix(vec3(0.23, 0.215, 0.19), vec3(0.46, 0.43, 0.38), smoothstep(0.25, 0.8, grain));
	float up = normalize(way).y;
	rock = mix(rock, vec3(0.62, 0.56, 0.47), dust * smoothstep(0.3, 0.85, up + (grain - 0.5) * 0.5));
	ALBEDO = rock;
	ROUGHNESS = 1.0;
	ALPHA = there;
}
