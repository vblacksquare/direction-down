shader_type spatial;
// The floor of the Threshold's decks, drawn on the ground itself: great worn slabs laid in rows, seams, a crack here
// and there, drifted dust, and on every slope the lines of broad steps.
render_mode cull_disabled;

#include "res://src/client/painted_light.gdshaderinc"

uniform vec3 stone : source_color = vec3(0.34, 0.355, 0.39);
uniform vec3 stone_warm : source_color = vec3(0.37, 0.345, 0.33);
uniform vec3 seam : source_color = vec3(0.13, 0.135, 0.165);
uniform vec3 dust : source_color = vec3(0.45, 0.435, 0.42);
uniform vec3 iron : source_color = vec3(0.185, 0.185, 0.205);
uniform vec3 rust : source_color = vec3(0.23, 0.19, 0.175);

varying vec3 at;
varying vec3 up;

float hash2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise2(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1, 0)), f.x), mix(hash2(i + vec2(0, 1)), hash2(i + vec2(1, 1)), f.x), f.y);
}

// A line of half width `half_width` where `d` is nothing, held a pixel wide far off and faded there. `px`: the metres a
// pixel covers, taken once for all of them outside any branch, where a derivative is nobody's guess.
float line_at(float d, float half_width, float px) {
	float thin = 1.0 - smoothstep(half_width - px, half_width + px, d);
	return thin * clamp(half_width * 2.5 / px, 0.0, 1.0);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// The writing cut into one slab in twenty: a long line and groups of strokes off it, to one side, to the other or
// through it, each group a letter; how deep the cut is at `from` (metres from the slab's middle).
float engraved(vec2 from, float seed, float px) {
	if (fract(seed * 7.0) > 0.5) {
		from = from.yx;
	}
	float cut = line_at(abs(from.y), 0.022, px) * step(abs(from.x), 0.86);
	float place = floor(from.x / 0.34 + 0.5);
	if (abs(place) <= 2.0) {
		float pick = fract(sin(place * 12.9898 + seed * 78.233) * 43758.5453);
		float side = mod(floor(pick * 3.0), 3.0) - 1.0;
		float reach = side == 0.0 ? abs(from.y) - 0.15 : max(from.y * side - 0.24, -from.y * side);
		float lean = side == 0.0 ? 0.55 : 0.0;
		float along = from.x - place * 0.34 - from.y * lean;
		float count = 1.0 + floor(fract(pick * 17.0) * 3.0);
		float stroke = 1000.0;
		for (float k = 0.0; k < count; k += 1.0) {
			stroke = min(stroke, abs(along - (k - (count - 1.0) * 0.5) * 0.075));
		}
		cut = max(cut, line_at(stroke, 0.017, px) * (1.0 - step(0.0, reach)));
	}
	return cut;
}

void fragment() {
	// Rows of slabs across the way north, every row of its own width and offset.
	const float DEEP = 3.6;
	float row = floor(at.z / DEEP);
	float wide = 4.2 + 2.6 * hash2(vec2(row, 3.0));
	float x = at.x + hash2(vec2(row, 11.0)) * wide;
	float column = floor(x / wide);
	vec2 in_slab = vec2(x - column * wide, at.z - row * DEEP);
	float tone = hash2(vec2(column, row));
	float size_x = wide;
	float deep_y = DEEP;
	// Half of them are laid as two shorter stones, and some of those as two shallower ones.
	if (hash2(vec2(column, row + 31.0)) > 0.4) {
		float split = wide * (0.38 + 0.24 * hash2(vec2(row, column)));
		float right = step(split, in_slab.x);
		in_slab.x -= split * right;
		size_x = mix(split, wide - split, right);
		tone = hash2(vec2(column + right * 57.0, row));
	}
	if (hash2(vec2(column + 71.0, row)) > 0.55) {
		float half_way = DEEP * (0.4 + 0.2 * hash2(vec2(row + 9.0, column)));
		float over = step(half_way, in_slab.y);
		in_slab.y -= half_way * over;
		deep_y = mix(half_way, DEEP - half_way, over);
		tone = fract(tone + over * 0.37);
	}
	float edge = min(min(in_slab.x, size_x - in_slab.x), min(in_slab.y, deep_y - in_slab.y));
	// How much of the small work shows: it melts away before it would shimmer.
	float foot = max(fwidth(at.x), fwidth(at.z));
	float near = 1.0 - smoothstep(0.018, 0.075, foot);
	float px = max(foot, 0.0001);
	// The edges are chipped: the joint opens here and there into a bite out of the stone.
	float bite = smoothstep(0.5, 0.78, noise2(at.xz * 2.3 + 5.0)) * (0.35 + 0.65 * noise2(at.xz * 7.0));
	float chip = near * step(0.02, bite) * (1.0 - smoothstep(bite * 0.2, bite * 0.2 + 0.025, edge));
	// A corner of some slabs is broken off along the seam.
	float corner = hash2(vec2(row, column * 7.0));
	if (corner > 0.7) {
		edge = min(edge, abs(in_slab.x + in_slab.y - 0.9 - corner * 0.6) + step(0.9 + corner * 0.6, in_slab.x + in_slab.y) * 9.0);
	}
	float broad = noise2(at.xz * 0.055);
	vec3 c = mix(stone, stone_warm, smoothstep(0.55, 0.8, noise2(at.xz * 0.021 + 7.0)));
	c *= 0.68 + 0.54 * tone + 0.16 * (broad - 0.5) + 0.1 * (noise2(at.xz * 1.3) - 0.3);
	// Not all from one quarry: some colder, some warmer.
	float quarry = fract(tone * 7.31);
	c *= mix(vec3(1.0), vec3(0.9, 0.96, 1.08), step(0.72, quarry));
	c *= mix(vec3(1.0), vec3(1.08, 1.0, 0.9), step(quarry, 0.2));
	// Grain and pits of old stone.
	c *= 1.0 + near * (0.08 * (noise2(at.xz * 9.0) - 0.5) - 0.11 * step(0.9, noise2(at.xz * 11.0 + 11.0)));
	// Where the stone gave out, whole slabs are the old dark metal of what is under it, ribbed and riveted.
	float mended = step(0.72, noise2(vec2(column, row) * 0.37 + 19.0)) * step(0.42, hash2(vec2(column + 5.0, row)));
	if (mended > 0.5) {
		vec3 plate = mix(iron, rust, smoothstep(0.62, 0.9, noise2(at.xz * 0.33 + 3.0)));
		plate *= 0.86 + 0.28 * tone + 0.1 * noise2(at.xz * 2.1);
		float rib = line_at(abs(fract(at.x / 0.62) - 0.5) * 0.62, 0.035, px);
		plate *= 1.0 - 0.3 * rib;
		vec2 stud = min(in_slab, vec2(size_x, deep_y) - in_slab) - vec2(0.24);
		plate *= 1.0 + 0.55 * (1.0 - smoothstep(0.04, 0.08, length(stud)));
		c = plate;
	}
	// A channel of iron runs east and west under every fifth row.
	float channel = step(mod(row, 5.0), 0.5) * line_at(abs(in_slab.y - DEEP * 0.5), 0.24, px);
	// Where feet have gone for an age there are scores, thin and pale, a few to a slab.
	if (near > 0.0 && tone < 0.7) {
		for (int i = 0; i < 3; i++) {
			float k = float(i);
			vec2 middle = vec2(hash2(vec2(tone * 91.0, k)), hash2(vec2(k, tone * 57.0))) * vec2(size_x, deep_y);
			float a = hash2(vec2(column + k, row)) * 0.9 - 0.45 + 1.571;
			vec2 from = in_slab - middle;
			float along = dot(from, vec2(cos(a), sin(a)));
			float aside = abs(dot(from, vec2(-sin(a), cos(a))) + 0.05 * (noise2(at.xz * 4.0) - 0.5));
			float score = line_at(aside, 0.011, px) * (1.0 - smoothstep(0.35, 0.95, abs(along))) * near;
			c *= 1.0 + 0.42 * score;
		}
	}
	// One slab in a dozen carries a mark of those who laid it.
	float marked = hash2(vec2(row * 3.0, column + 13.0));
	if (marked > 0.95 && mended < 0.5 && size_x > 2.4) {
		vec2 from = in_slab - vec2(size_x, deep_y) * 0.5;
		float cut = engraved(from, marked * 71.0, px) * near;
		float lip = engraved(from + vec2(0.0, 0.035), marked * 71.0, px) * near;
		c = mix(c, c * 1.3, lip * (1.0 - cut) * 0.7);
		c = mix(c, seam, cut * 0.7);
	}
	c = mix(c, iron * (0.8 + 0.3 * step(0.5, fract(at.x / 0.45))), channel);
	// The worn edge of a slab catches the light, the seam between two is dark.
	c *= 1.0 + 0.11 * smoothstep(0.26, 0.09, edge);
	float gap = line_at(edge, 0.052, px);
	// Cracks across a few of them.
	if (tone > 0.8) {
		vec2 from = in_slab - vec2(size_x, deep_y) * 0.5;
		float turn = tone * 31.0;
		float along = from.y * cos(turn) - from.x * sin(turn);
		// It runs straight and turns sharply, as stone breaks, and dies out before it has crossed far.
		float jag = abs(fract(along * 1.15 + tone * 9.0) - 0.5) * 0.3 + (noise2(at.xz * 4.0) - 0.5) * 0.16;
		float d = abs(from.x * cos(turn) + from.y * sin(turn) + jag);
		gap = max(gap, line_at(d, 0.011, px) * (1.0 - smoothstep(0.7, 1.5, abs(along))));
	}
	c = mix(c, seam, gap * 0.85);
	// A bite out of an edge shows the darker heart of the stone.
	c *= 1.0 - 0.3 * chip * (1.0 - gap);
	// Dust lies along the joints, thick in some and none in others.
	float silted = smoothstep(0.46, 0.04, edge) * smoothstep(0.4, 0.72, noise2(at.xz * 0.7 + 23.0));
	c = mix(c, dust * 1.08, silted * (0.42 + 0.3 * near * (noise2(at.xz * 14.0) - 0.3)));
	// Dust drifted against nothing in particular, over seams and all.
	float drift = smoothstep(0.55, 0.82, noise2(at.xz * 0.11) * 0.7 + noise2(at.xz * 0.47) * 0.3);
	c = mix(c, dust, drift * 0.5);
	// Slopes are broad stairs.
	float slope = smoothstep(0.012, 0.03, 1.0 - up.y);
	float tread = fract(at.y / 0.34);
	c *= 1.0 - slope * 0.38 * (1.0 - smoothstep(0.1, 0.2, tread));
	c *= 1.0 + slope * 0.14 * smoothstep(0.72, 0.9, tread);
	ALBEDO = c;
	ROUGHNESS = 0.94;
	SPECULAR = 0.12;
}
