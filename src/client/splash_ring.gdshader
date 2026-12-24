// A torn wave that runs over the ground from the middle to the edge of its radius: the dust of an area shot's burst
// and of a shockwave, or (light) the front of light where an ability was used. Nothing of it lies outside the radius.
shader_type spatial;
// Premultiplied: dust covers what lies under it, light is added to it. No fog, which would be added whole.
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 color : source_color = vec4(1.0);
// 0 at the blow, 1 when it is gone.
uniform float age = 0.0;
uniform float radius = 1.0;
uniform float seed = 0.0;
// 0: dust; 1: light.
uniform float light = 0.0;
// How deep the wave is behind its front, as a share of the radius.
uniform float width = 0.34;
// The streaks thrown out behind the front, and the thin line left round the edge.
uniform float streaked = 0.3;
uniform float lined = 0.5;
// The pale lip of packed air (or the white thread of light) on the front itself.
uniform float lip = 0.0;
// How much its colour is muted towards dust.
uniform float dusty = 0.0;
// How far its front is torn inwards.
uniform float ragged = 1.0;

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
	float edge = front * (1.0 - (0.2 * torn + 0.1 * fine) * ragged);
	float wave = smoothstep(edge - width, edge - 0.03, r) * (1.0 - smoothstep(edge - 0.03, edge + 0.04, r));
	// It comes apart into wisps as it ages.
	float cloud = noise(place * 2.6 + seed * 1.7) * 0.65 + noise(place * 7.0 - seed) * 0.35;
	wave *= smoothstep(0.15 + 0.5 * age, 0.5 + 0.5 * age, cloud);
	float streaks = smoothstep(0.6, 0.85, fine) * smoothstep(0.1, 0.45, r) * (1.0 - smoothstep(edge - 0.1, edge, r));
	float line = (1.0 - smoothstep(0.012, 0.035, abs(r - 0.965) * radius)) * smoothstep(0.85, 1.0, front)
		* smoothstep(0.25, 0.6, noise(way * 6.0 + seed * 0.3));
	// Torn, but never gone: the front is what says how far it reaches.
	float crest = (1.0 - smoothstep(0.02, 0.09, abs(r - edge + 0.02) * radius)) * smoothstep(0.1, 0.5, noise(way * 8.0 + seed * 2.3))
		* (1.0 - smoothstep(0.3, 0.75, age));
	float thin = 1.0 - smoothstep(0.35, 1.0, age);
	float covered = clamp(wave * 0.62 + streaks * streaked + line * lined, 0.0, 0.7) * thin * color.a * (1.0 - 0.25 * dusty);
	float pale = crest * lip * color.a;
	vec3 base = mix(color.rgb, vec3(0.22, 0.22, 0.24), 0.3 * dusty) * (1.0 - 0.2 * dusty);
	vec3 white = mix(base, vec3(1.0), mix(0.2, 0.45, light));
	ALBEDO = base * covered + white * pale;
	ALPHA = clamp((covered + pale) * (1.0 - light), 0.0, 1.0);
}
