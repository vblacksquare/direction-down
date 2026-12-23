shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// The mage's wave of fire (MageFx.wave): tongues that shoot up where a front passes as it runs out over the ground.
// Mesh (MageFx.flames_mesh): a tongue of height 1; UV: how far out it stands and its turn, 0 to 1; UV2: seed, height in it.

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/ground_blend.gdshaderinc"

uniform float radius = 10.0;
// 0 to 1: the whole of the wave.
uniform float time = 0.0;
// How many of the tongues burn.
uniform float share = 1.0;
uniform vec3 ember : source_color = vec3(0.75, 0.05, 0.015);
uniform vec3 flame : source_color = vec3(1.0, 0.27, 0.03);
uniform vec3 heart : source_color = vec3(1.0, 0.72, 0.24);

varying float heat;

// Where a corner at `at` (world) lies on the terrain, `lift` metres over it.
float ground_at(vec3 at) {
	return ground_size > 0.0 ? textureLod(ground_height, (at.xz + vec2(ground_origin)) / ground_size, 0.0).r : at.y;
}

void vertex() {
	float seed = UV2.x;
	// The front is at the rim at two thirds of the time; a tongue lives for a third of it.
	float age = clamp((time * 1.5 - UV.x) / 0.5 - seed * 0.12, 0.0, 1.0);
	float high = sin(PI * pow(age, 0.5)) * step(fract(seed * 91.7), share);
	float turn = (UV.y + 0.02 * sin(TIME * 3.0 + seed * 40.0)) * TAU;
	vec3 at = (MODEL_MATRIX * vec4(vec3(cos(turn), 0.0, sin(turn)) * UV.x * radius, 1.0)).xyz;
	at.y = ground_at(at);
	// Over a wide circle they are bigger, or they would stand apart.
	float big = sqrt(radius / 10.0);
	float tall = mix(0.7, 2.6, seed * seed) * mix(1.1, 0.9, UV.x) * high * big;
	float wide = mix(0.4, 0.8, fract(seed * 17.3)) * (0.35 + 0.65 * high) * step(0.001, high) * big;
	// The tips lick to and fro and lean the way the fire runs.
	vec2 lick = vec2(sin(TIME * 17.0 + seed * 60.0), cos(TIME * 14.0 + seed * 35.0)) * 0.12 + vec2(cos(turn), sin(turn)) * 0.35;
	at += vec3(VERTEX.x * wide, VERTEX.y * tall - 0.05, VERTEX.z * wide);
	at.xz += lick * UV2.y * UV2.y * tall;
	heat = (1.0 - UV2.y) * (1.0 - 0.55 * age);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
}

void fragment() {
	// Three flat tones, as the rest of the game's fire.
	float edge = max(fwidth(heat), 0.001);
	vec3 c = mix(ember, flame, smoothstep(0.22 - edge, 0.22 + edge, heat));
	c = mix(c, heart, smoothstep(0.62 - edge, 0.62 + edge, heat));
	ALBEDO = c * 1.7;
}
