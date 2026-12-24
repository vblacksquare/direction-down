// The burst of an area shot on the ground: a torn wave of dust that runs from the middle to the edge of what it hurt,
// streaks thrown out behind it, and for a moment a thin line round that edge. Nothing of it lies outside the radius.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 color : source_color = vec4(1.0);
// 0 at the blow, 1 when it is gone.
uniform float age = 0.0;
uniform float radius = 1.0;
uniform float seed = 0.0;

varying vec2 place;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	place = VERTEX.xz;
}

void fragment() {
	float r = length(place) / radius;
	// Round the circle the noise is read by direction, so that it has no seam.
	vec2 way = place / max(length(place), 0.001);
	float front = 1.0 - pow(max(1.0 - age / 0.45, 0.0), 2.6);
	float torn = noise(way * 3.5 + seed);
	float fine = noise(way * 13.0 - seed);
	// The wave's edge is torn inwards, never out over the radius.
	float edge = front * (1.0 - 0.2 * torn - 0.1 * fine);
	float wave = smoothstep(edge - 0.34, edge - 0.03, r) * (1.0 - smoothstep(edge - 0.03, edge + 0.04, r));
	// It comes apart into wisps as it ages.
	float cloud = noise(place * 2.6 + seed * 1.7) * 0.65 + noise(place * 7.0 - seed) * 0.35;
	wave *= smoothstep(0.15 + 0.5 * age, 0.5 + 0.5 * age, cloud);
	float streaks = smoothstep(0.6, 0.85, fine) * smoothstep(0.1, 0.45, r) * (1.0 - smoothstep(edge - 0.1, edge, r));
	float line = (1.0 - smoothstep(0.012, 0.035, abs(r - 0.965) * radius)) * smoothstep(0.85, 1.0, front)
		* smoothstep(0.25, 0.6, noise(way * 6.0 + seed * 0.3));
	float thin = 1.0 - smoothstep(0.35, 1.0, age);
	ALBEDO = color.rgb;
	ALPHA = clamp(wave * 0.62 + streaks * 0.3 + line * 0.5, 0.0, 0.7) * thin * color.a;
}
