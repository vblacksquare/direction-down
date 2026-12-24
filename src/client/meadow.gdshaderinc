// What the ground, the grass on it and the moss on the stones must agree about: the noise they read and the colour
// of the meadow at a spot. They all take it from here, so grass grows out of the ground instead of lying on it.

uniform vec3 green_color : source_color = vec3(0.27, 0.29, 0.185);
uniform vec3 moss_color : source_color = vec3(0.215, 0.26, 0.165);
uniform vec3 dry_color : source_color = vec3(0.385, 0.35, 0.245);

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

// The colour of the meadow at world (x, z) on ground with this much moss and straw (0..1): withered, in broad calm
// patches of a darker and a lighter tone with painted edges.
vec3 meadow_color(vec2 xz, float mossy, float straw) {
	float dry = clamp(straw + 0.6 * smoothstep(0.52, 0.62, vnoise(xz * 0.032 + 71.0) * 0.85 + vnoise(xz * 0.3) * 0.15), 0.0, 1.0);
	float patches = smoothstep(0.46, 0.56, vnoise(xz * 0.055 + 23.0) * 0.82 + vnoise(xz * 0.45 + 9.0) * 0.18);
	return mix(mix(green_color, moss_color, mossy), dry_color, dry) * mix(0.84, 1.08, patches);
}

// The colour of the meadow `c` on ground of this form (-1..1, TerrainView._relief_tone): a crest is lighter and
// drier, a hollow darker and greener.
vec3 meadow_relief(vec3 c, float form) {
	float up = max(form, 0.0);
	float down = max(-form, 0.0);
	c = mix(mix(c, dry_color * 1.08, up * 0.72), moss_color, down * 0.4);
	return c * (1.0 + 0.24 * up - 0.08 * down);
}

// The normal the land is lit by: gentle slopes are told more steeply than they are, so that the low sun finds the
// shape of every hill. Cliffs and rocks keep theirs.
vec3 relief_normal(vec3 n) {
	float k = mix(1.0, 1.5, smoothstep(0.72, 0.94, n.y));
	return normalize(vec3(n.x * k, n.y, n.z * k));
}

// Where grass stands (0..1): dense islands with ragged edges, and open glades between them.
float meadow_islands(vec2 xz) {
	return smoothstep(0.47, 0.57, vnoise(xz * 0.075 + 3.0) * 0.6 + vnoise(xz * 0.21 + 17.0) * 0.28 + vnoise(xz * 0.9) * 0.12);
}

// How tall the grass stands at a spot: long waves of tall and short grass; thin grass, and the edge of an island
// (both a low `density`), is low.
float meadow_height(vec2 xz, float density) {
	return mix(0.75, 1.55, vnoise(xz * 0.09)) * mix(0.8, 1.15, vnoise(xz * 0.55 + 31.0)) * mix(0.45, 1.0, density);
}

// Cloud shadows (graphics setting "cloud_shadows"): 1 on, 0 off.
global uniform float cloud_shade;

// The shade of the clouds that pass over the land, and the grouping of the picture's values, as a factor on the
// albedo at world position `at` seen from `eye`: broad patches, the lit ones colder and brighter, the shaded ones a
// deeper blue-green; the ground at the player's feet a tone darker than the land beyond. Call it in vertex(): the
// patches are far wider than any face of the world, so it costs nothing per pixel.
vec3 cloud_light(vec3 at, vec3 eye, float time) {
	if (cloud_shade <= 0.0) {
		return vec3(1.0);
	}
	vec2 p = at.xz + vec2(2.4, 1.3) * time;
	float n = vnoise(p * 0.034 + 5.0) * 0.74 + vnoise(p * 0.083 + 41.0) * 0.26;
	// The picture is composed round whoever looks: the ground at the feet leans into shade, the middle into light.
	float far = distance(at.xz, eye.xz);
	n += mix(-0.07, 0.06, smoothstep(9.0, 30.0, far));
	vec3 shaded = mix(vec3(0.55, 0.68, 0.79), vec3(1.6, 1.74, 1.95), smoothstep(0.45, 0.55, n));
	shaded *= mix(0.9, 1.0, smoothstep(5.0, 16.0, far));
	return mix(vec3(1.0), shaded, cloud_shade);
}

// The near ground in clumps (graphics setting "ground_clumps", LevelAtmosphere clump_depth): 1 full, 0 none.
global uniform float ground_clumps;

// How much of a spot is (tall pale tussock, low dark moss, bare earth), each 0..1: clumps a few metres wide.
vec3 meadow_clumps(vec2 xz, vec3 eye) {
	float bare = smoothstep(0.69, 0.76, vnoise(xz * 0.13 + 33.0) * 0.8 + vnoise(xz * 0.8 + 5.0) * 0.2);
	float low = smoothstep(0.57, 0.66, vnoise(xz * 0.17 + 57.0) * 0.8 + vnoise(xz * 0.7) * 0.2) * (1.0 - bare);
	float tall = smoothstep(0.6, 0.68, vnoise(xz * 0.29 + 91.0) * 0.78 + vnoise(xz * 0.95 + 13.0) * 0.22);
	// Near only: from afar clumps would turn the calm land into a patchwork.
	return vec3(tall * (1.0 - bare) * (1.0 - low), low, bare) * ground_clumps * (1.0 - smoothstep(20.0, 42.0, distance(xz, eye.xz)));
}

// The colour `c` of the meadow with these clumps.
vec3 clump_color(vec3 c, vec3 k) {
	c = mix(c, dry_color * 1.3, k.x * 0.75);
	return mix(c, moss_color * 0.6, k.y * 0.75);
}

// Mist lying low (LevelAtmosphere low_mist*): its colour and, in alpha, how thick it is; and the height it reaches.
global uniform vec4 low_mist : source_color;
global uniform float low_mist_top;

// How much of a spot is lost in it, 0 to 1. Near by there is none, so that a fight is never hidden.
float low_mist_at(vec3 at, vec3 eye) {
	if (low_mist.a <= 0.0) { return 0.0; }
	float over = at.y - low_mist_top + (vnoise(at.xz * 0.045) - 0.5) * 3.5;
	return low_mist.a * (1.0 - smoothstep(-1.6, 2.6, over)) * smoothstep(9.0, 60.0, distance(at.xz, eye.xz));
}
