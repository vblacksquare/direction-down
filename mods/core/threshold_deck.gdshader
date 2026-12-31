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

// A line of half width `half_width` where `d` is nothing, held a pixel wide far off and faded there.
float line_at(float d, float half_width) {
	float px = max(fwidth(d), 0.0001);
	float thin = 1.0 - smoothstep(half_width - px, half_width + px, d);
	return thin * clamp(half_width * 2.5 / px, 0.0, 1.0);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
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
	float edge = min(min(in_slab.x, wide - in_slab.x), min(in_slab.y, DEEP - in_slab.y));
	// A corner of some slabs is broken off along the seam.
	float corner = hash2(vec2(row, column * 7.0));
	if (corner > 0.7) {
		edge = min(edge, abs(in_slab.x + in_slab.y - 0.9 - corner * 0.6) + step(0.9 + corner * 0.6, in_slab.x + in_slab.y) * 9.0);
	}
	float broad = noise2(at.xz * 0.055);
	vec3 c = mix(stone, stone_warm, smoothstep(0.55, 0.8, noise2(at.xz * 0.021 + 7.0)));
	c *= 0.74 + 0.4 * tone + 0.16 * (broad - 0.5) + 0.07 * noise2(at.xz * 1.3);
	// Where the stone gave out, whole slabs are the old dark metal of what is under it, ribbed and riveted.
	float mended = step(0.72, noise2(vec2(column, row) * 0.37 + 19.0)) * step(0.42, hash2(vec2(column + 5.0, row)));
	if (mended > 0.5) {
		vec3 plate = mix(iron, rust, smoothstep(0.62, 0.9, noise2(at.xz * 0.33 + 3.0)));
		plate *= 0.86 + 0.28 * tone + 0.1 * noise2(at.xz * 2.1);
		float rib = line_at(abs(fract(at.x / 0.62) - 0.5) * 0.62, 0.035);
		plate *= 1.0 - 0.3 * rib;
		vec2 stud = min(in_slab, vec2(wide, DEEP) - in_slab) - vec2(0.24);
		plate *= 1.0 + 0.55 * (1.0 - smoothstep(0.04, 0.08, length(stud)));
		c = plate;
	}
	// A channel of iron runs east and west under every fifth row.
	float channel = step(mod(row, 5.0), 0.5) * line_at(abs(in_slab.y - DEEP * 0.5), 0.24);
	c = mix(c, iron * (0.8 + 0.3 * step(0.5, fract(at.x / 0.45))), channel);
	// The worn edge of a slab catches the light, the seam between two is dark.
	c *= 1.0 + 0.11 * smoothstep(0.26, 0.09, edge);
	float gap = line_at(edge, 0.045);
	// Cracks across a few of them.
	if (tone > 0.8) {
		vec2 from = in_slab - vec2(wide, DEEP) * 0.5;
		float turn = tone * 31.0;
		float d = abs(from.x * cos(turn) + from.y * sin(turn) + (noise2(at.xz * 1.7) - 0.5) * 0.7);
		gap = max(gap, line_at(d, 0.02) * step(noise2(at.xz * 0.6), 0.62));
	}
	c = mix(c, seam, gap * 0.85);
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
