shader_type spatial;
render_mode unshaded, shadows_disabled;
// The glass of the ship's dome as it leaves the Threshold (ShipBayView, look "window"; threshold_ending.gd puts it
// there): not a burning planet but the hole, close, what is left of the station going into it, and still growing.

#include "res://mods/core/threshold_hole_look.gdshaderinc"

// ShipBayView's number for the way home, 0 to 1: here, how far the hole has got with the station.
uniform float dying = 0.0;
// The panes themselves, as in ship_window.gdshader.
uniform vec3 glass_color : source_color = vec3(0.2, 0.3, 0.4);

float slab(vec2 p, vec2 half_size) {
	vec2 d = abs(p) - half_size;
	return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0);
}

// A broken piece of the station, about 1 across: 0 an arc of a great ring with its spokes, 1 a torn deck with what
// stood on it, 2 a tower. The distance to its outline.
float piece(int kind, vec2 p) {
	if (kind == 0) {
		float r = length(p - vec2(0.0, -0.8));
		float a = atan(p.x, p.y + 0.8);
		float ring = max(abs(r - 0.9) - 0.09, abs(a) - 0.95 - 0.12 * sin(r * 40.0));
		float spokes = max(abs(fract(a * 3.2) - 0.5) / 3.2 * r - 0.022, max(r - 0.9, 0.55 - r));
		return min(ring, max(spokes, abs(a) - 0.95));
	}
	if (kind == 1) {
		float deck = max(slab(p, vec2(0.62, 0.11)), p.x + p.y * 1.7 - 0.5);
		float towers = min(slab(p - vec2(-0.34, 0.24), vec2(0.07, 0.17)), slab(p - vec2(-0.08, 0.19), vec2(0.05, 0.12)));
		float under = slab(p - vec2(-0.1, -0.2), vec2(0.3 - (-p.y - 0.11) * 1.1, 0.12));
		return min(deck, min(towers, under));
	}
	float shaft = slab(p, vec2(0.085 - p.y * 0.04, 0.72));
	float ledges = slab(vec2(p.x, mod(p.y + 0.1, 0.34) - 0.17), vec2(0.17 - p.y * 0.05, 0.028));
	return min(shaft, max(ledges, abs(p.y) - 0.68));
}

// Ragged where it was torn: a number that changes in small broken steps over a piece.
float torn(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = p - cell;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash33(vec3(cell, 1.0)).x, hash33(vec3(cell + vec2(1.0, 0.0), 1.0)).x, f.x),
			mix(hash33(vec3(cell + vec2(0.0, 1.0), 1.0)).x, hash33(vec3(cell + vec2(1.0), 1.0)).x, f.x), f.y);
}

// What of the station is still on its way in, over the sky at `q` (radii of the shadow from the hole's middle).
vec3 wreck(vec3 col, vec2 q, float px) {
	// Great pieces, spiralling in and drawn out as they near it.
	for (int i = 0; i < 6; i++) {
		float own = float(i) / 6.0;
		float s = fract(own * 0.618 * 5.0 + 0.3 + clock / (48.0 + 11.0 * float(i % 3)));
		float near = s * s;
		float far = mix(3.3, 0.95, near);
		float a = float(i) * 2.4 + 2.2 + near * 2.6;
		vec2 out_way = vec2(cos(a), sin(a) * 0.72);
		vec2 d = q - out_way * far;
		vec2 radial = normalize(out_way);
		vec2 round_way = vec2(-radial.y, radial.x);
		// Its own slow turning, then the drawing out along the way to the middle.
		float stretch = 1.0 + 2.2 * near * near;
		float size = (i < 2 ? 1.9 : 1.1) * (1.0 - 0.72 * near);
		vec2 p = vec2(dot(d, radial) / stretch, dot(d, round_way) * (1.0 + near * near)) / size;
		float turn = float(i) * 1.9 + clock * (0.03 + 0.012 * float(i % 4)) * (1.0 - near);
		p = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * p;
		int kind = i % 3;
		float rough = (torn(p * 16.0 + float(i) * 7.0) - 0.5) * 0.07;
		float sd = (piece(kind, p) + rough) * size;
		float there = (1.0 - smoothstep(-px, px, sd)) * smoothstep(0.0, 0.08, s) * (1.0 - smoothstep(0.86, 0.98, s));
		if (there <= 0.0) {
			continue;
		}
		// Black stone against the light, one edge of it caught by the hole's.
		vec2 toward = -radial * 0.035;
		vec2 p2 = vec2(dot(d + toward, radial) / stretch, dot(d + toward, round_way) * (1.0 + near * near)) / size;
		p2 = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * p2;
		float edge = smoothstep(-0.012, 0.02, (piece(kind, p2) + rough) * size);
		// Plates and ribs on it, barely told from one another, and the light along its edge broken as they are.
		float plate = hash33(vec3(floor(p * vec2(9.0, 15.0)) + vec2(40.0), 2.0)).y;
		vec3 stone = vec3(0.009, 0.013, 0.025) + vec3(0.03, 0.034, 0.046) * plate
				+ vec3(0.42, 0.2, 0.06) * edge * (0.25 + 0.75 * near) * (0.3 + 1.1 * torn(p * 7.0));
		// Before the black of the shadow there is no light behind to tell it by.
		there *= smoothstep(1.0, 1.45, length(q));
		col = mix(col, stone, there);
	}
	// And the small stuff, in a long stream.
	float r = max(length(q), 0.001);
	float a = atan(q.y, q.x);
	vec2 grid = vec2(a * 14.0 / PI_F - log(r) * 5.0, log(r) * 9.0 + clock * 0.22);
	vec2 cell = floor(grid);
	cell.x = mod(cell.x, 28.0);
	vec3 h = hash33(vec3(cell + vec2(3.0, 90.0), 5.0));
	if (h.x < 0.16 && r > 1.15 && r < 6.0) {
		vec2 f = fract(grid) - 0.3 - 0.4 * h.yz;
		float shard = 1.0 - smoothstep(0.05, 0.11, abs(f.x) * (0.6 + h.y) + abs(f.y) * (0.9 + h.z));
		vec3 lit = vec3(0.014, 0.018, 0.03) + vec3(0.55, 0.26, 0.08) * step(0.11, h.x);
		col = mix(col, lit, shard * smoothstep(1.15, 1.5, r) * (1.0 - smoothstep(4.0, 6.0, r)));
	}
	return col;
}

void fragment() {
	vec3 dir = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
	float gone = dying * 0.72;
	vec3 col = hole_look(dir, vec3(0.0), gone);
	float size = radius * (1.0 + 2.0 * pow(max(gone, 0.0), 1.25));
	float theta = acos(clamp(dot(dir, hole_dir), -1.0, 1.0));
	vec3 perp = dir - hole_dir * dot(dir, hole_dir);
	vec3 right = normalize(cross(hole_dir, vec3(0.0, 1.0, 0.0)));
	vec2 q = vec2(dot(perp, right), dot(perp, cross(right, hole_dir))) / max(length(perp), 1e-4) * theta / size;
	// Through the glass the far cloud would pass for violet beside the gold: it is greyed.
	float luma = dot(col, vec3(0.3, 0.55, 0.15));
	col = mix(col, luma * vec3(0.8, 0.98, 1.18), 0.6 * (1.0 - smoothstep(0.03, 0.2, luma)));
	col = wreck(col, q, max(fwidth(theta) / size, 0.004));
	float aslant = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	col += glass_color * (0.012 + 0.16 * aslant * aslant * aslant);
	ALBEDO = col;
}
