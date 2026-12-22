// What the terrain and the grass on it must agree about: the noise they read and the colour of the meadow at a
// spot. The terrain takes that colour where the blades end with the distance, so the carpet has no far edge.

uniform vec3 green_color : source_color = vec3(0.315, 0.37, 0.205);
uniform vec3 moss_color : source_color = vec3(0.265, 0.335, 0.175);
uniform vec3 dry_color : source_color = vec3(0.53, 0.485, 0.32);

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x), mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x), f.y);
}

// The colour of a blade's upper part at world (x, z) on ground with this much moss and straw; `tone` (0..1) is the
// blade's own.
vec3 meadow_color(vec2 xz, float mossy, float straw, float tone) {
	float dry = clamp(straw * 1.1 + 0.5 * smoothstep(0.45, 0.75, vnoise(xz * 0.06 + 71.0)) + 0.8 * (tone - 0.55), 0.0, 1.0);
	return mix(mix(green_color, moss_color, mossy), dry_color, dry) * (0.75 + 0.45 * tone);
}

// How tall the grass stands at a spot (about 0.15..1.5): long waves of tall and short grass, shorter ones inside
// them; thin grass is low.
float meadow_height(vec2 xz, float density) {
	return mix(0.4, 1.25, vnoise(xz * 0.09)) * mix(0.65, 1.2, vnoise(xz * 0.55 + 31.0)) * mix(0.55, 1.0, density);
}
