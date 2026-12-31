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

// The broken outlines of what was a length of deck and of what was a wall with arches: straight edges, sharp breaks.
const vec2 DECK[12] = vec2[](vec2(-0.66, 0.08), vec2(-0.55, 0.115), vec2(-0.5, 0.1), vec2(0.36, 0.1),
		vec2(0.41, 0.035), vec2(0.56, 0.075), vec2(0.49, -0.01), vec2(0.66, -0.055), vec2(0.43, -0.09),
		vec2(-0.47, -0.09), vec2(-0.55, -0.02), vec2(-0.71, -0.025));
const vec2 WALL[12] = vec2[](vec2(-0.55, 0.12), vec2(0.18, 0.12), vec2(0.22, 0.05), vec2(0.3, 0.09),
		vec2(0.34, -0.03), vec2(0.5, -0.08), vec2(0.4, -0.15), vec2(0.47, -0.3), vec2(-0.5, -0.3), vec2(-0.46, -0.13),
		vec2(-0.6, -0.04), vec2(-0.5, 0.02));

float deck_outline(vec2 p) {
	float d = dot(p - DECK[0], p - DECK[0]);
	float side = 1.0;
	for (int i = 0, j = 11; i < 12; j = i, i++) {
		vec2 e = DECK[j] - DECK[i];
		vec2 w = p - DECK[i];
		vec2 b = w - e * clamp(dot(w, e) / dot(e, e), 0.0, 1.0);
		d = min(d, dot(b, b));
		bvec3 c = bvec3(p.y >= DECK[i].y, p.y < DECK[j].y, e.x * w.y > e.y * w.x);
		if (all(c) || all(not(c))) {
			side = -side;
		}
	}
	return side * sqrt(d);
}

float wall_outline(vec2 p) {
	float d = dot(p - WALL[0], p - WALL[0]);
	float side = 1.0;
	for (int i = 0, j = 11; i < 12; j = i, i++) {
		vec2 e = WALL[j] - WALL[i];
		vec2 w = p - WALL[i];
		vec2 b = w - e * clamp(dot(w, e) / dot(e, e), 0.0, 1.0);
		d = min(d, dot(b, b));
		bvec3 c = bvec3(p.y >= WALL[i].y, p.y < WALL[j].y, e.x * w.y > e.y * w.x);
		if (all(c) || all(not(c))) {
			side = -side;
		}
	}
	return side * sqrt(d);
}

// A stump of a column: a box whose head broke off aslant.
float stump(vec2 p, vec2 foot, float half_wide, float tall, float aslant) {
	vec2 q = p - foot;
	float body = max(abs(q.x) - half_wide, max(-q.y, q.y - tall - q.x * aslant));
	// Its drum of a base.
	return min(body, slab(q - vec2(0.0, 0.015), vec2(half_wide * 1.5, 0.015)));
}

// A broken piece of the station, about 1 across: 0 a length of deck with what stood on it, 1 a wall with its arches,
// 2 a tower, 3 an arc of a great ring, its stones parting. The distance to its outline.
float piece(int kind, vec2 p) {
	if (kind == 0) {
		float deck = deck_outline(p);
		float columns = min(stump(p, vec2(-0.36, 0.09), 0.033, 0.27, 0.9),
				min(stump(p, vec2(-0.14, 0.09), 0.033, 0.16, -0.7), stump(p, vec2(0.16, 0.09), 0.033, 0.07, 0.5)));
		// The piers under it, ending where they tore.
		float piers = min(max(abs(p.x + 0.3) - 0.085 - p.y * 0.2, max(p.y + 0.08, -p.y - 0.31 + p.x * 0.5)),
				max(abs(p.x - 0.18) - 0.07 - p.y * 0.2, max(p.y + 0.08, -p.y - 0.2 - (p.x - 0.18) * 0.8)));
		return min(deck, min(columns, piers));
	}
	if (kind == 1) {
		float arches = min(length(p - vec2(-0.24, -0.2)) - 0.16, length(p - vec2(0.17, -0.2)) - 0.14);
		arches = min(arches, min(slab(p - vec2(-0.24, -0.3), vec2(0.16, 0.1)), slab(p - vec2(0.17, -0.3), vec2(0.14, 0.1))));
		float parapet = min(slab(p - vec2(-0.38, 0.14), vec2(0.075, 0.03)), slab(p - vec2(-0.13, 0.14), vec2(0.06, 0.03)));
		return min(max(wall_outline(p), -arches), parapet);
	}
	if (kind == 2) {
		float shaft = max(abs(p.x) - 0.085 + p.y * 0.035, max(-p.y - 0.66 + p.x * 0.6,
				p.y - 0.58 - abs(p.x - 0.03) * 1.6 + 0.1 * step(p.x, -0.02)));
		float ledges = min(slab(p - vec2(0.0, -0.34), vec2(0.15, 0.028)),
				min(slab(p - vec2(-0.012, 0.06), vec2(0.13, 0.026)), slab(p - vec2(0.03, 0.4), vec2(0.075, 0.024))));
		return min(shaft, ledges);
	}
	float r = length(p - vec2(0.0, -0.8));
	float a = atan(p.x, p.y + 0.8);
	float at = a * 9.0;
	float block = floor(at);
	vec3 h = hash33(vec3(block, 3.0, 7.0));
	// Each stone a little in or out of true, a gap between each and the next, some of them gone.
	float d = max(abs(r - 0.9 - (h.x - 0.5) * 0.05) - 0.085 - (h.y - 0.5) * 0.04,
			(abs(fract(at) - 0.5) - 0.455) / 9.0 * r);
	if (block == 5.0 || block == -7.0) {
		d = max(d, p.y + 0.8 - cos(a) * 0.9);
	}
	return max(d, abs(a) - 1.0);
}

// A point of the sky (radii from the hole's middle, less the piece's place) in a piece's own frame: drawn out along
// the way to the middle, turned as it tumbles.
vec2 in_piece(vec2 d, vec2 radial, float stretch, float squeeze, float size, float turn) {
	vec2 p = vec2(dot(d, radial) / stretch, dot(d, vec2(-radial.y, radial.x)) * squeeze) / size;
	return mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * p;
}

// A number that changes slowly over a piece: how brightly its edge happens to catch the light.
float caught(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = p - cell;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash33(vec3(cell, 1.0)).x, hash33(vec3(cell + vec2(1.0, 0.0), 1.0)).x, f.x),
			mix(hash33(vec3(cell + vec2(0.0, 1.0), 1.0)).x, hash33(vec3(cell + vec2(1.0), 1.0)).x, f.x), f.y);
}

// The courses and joints of its stone: 0 on a joint.
float masonry(vec2 p, float px) {
	vec2 at = p * vec2(9.0, 24.0);
	at.x += 0.5 * mod(floor(at.y), 2.0);
	vec2 f = abs(fract(at) - 0.5);
	float joint = max((f.x - 0.5) / 9.0, (f.y - 0.5) / 24.0);
	// Too small on the screen, the joints are left out rather than left to crawl.
	return mix(1.0, smoothstep(-0.006 - px, -0.006 + px, -joint), 1.0 - smoothstep(0.006, 0.014, px));
}

// Where the great pieces are as the picture opens, placed so that the dome shows them beside its frame and the rings
// of its gyroscope: radians round the hole, radii of the shadow out, size, and which piece it is.
const vec4 PIECES[7] = vec4[](vec4(0.2, 2.75, 1.25, 0.0), vec4(3.03, 3.9, 1.35, 1.0), vec4(0.62, 2.15, 0.85, 2.0),
		vec4(-0.04, 3.75, 1.1, 3.0), vec4(3.37, 1.6, 0.9, 0.0), vec4(-0.32, 1.45, 0.75, 1.0), vec4(2.98, 5.6, 1.2, 2.0));

// What of the station is still on its way in, over the sky at `q` (radii the shadow had as the picture opened, from the
// hole's middle). `grown`: how many of those the shadow reaches by now, so that it comes out to meet them.
vec3 wreck(vec3 col, vec2 q, float grown, float px) {
	// Great pieces, spiralling in and drawn out as they near it.
	for (int i = 0; i < 7; i++) {
		vec4 it = PIECES[i];
		// Each comes from a little further out, is gone into the shadow, and another comes after it.
		float outer = it.y + 1.2;
		float start = sqrt(1.2 / (outer - 0.9));
		float s = fract(start + clock / (64.0 + 9.0 * float(i % 3)));
		// Once the shadow has grown over where they were born, they come from as far again outside it.
		float far = mix(max(outer, grown + 1.4), 0.9, s * s);
		float a = it.x + (s * s - start * start) * 2.0;
		vec2 radial = vec2(cos(a), sin(a));
		vec2 d = q - radial * far;
		if (dot(d, d) > 9.0) {
			continue;
		}
		float near = 1.0 - smoothstep(grown, grown + 1.4, far);
		float stretch = 1.0 + 1.6 * near * near;
		float squeeze = 1.0 + 0.7 * near * near;
		float size = it.z * (1.0 - 0.3 * near);
		// Its own slow tumbling.
		float turn = float(i) * 1.9 + 0.3 + clock * (0.035 + 0.015 * float(i % 4)) * (i % 2 == 0 ? 1.0 : -1.0)
				- 0.3 * float(i % 3);
		int kind = int(it.w);
		vec2 p = in_piece(d, radial, stretch, squeeze, size, turn);
		float sd = piece(kind, p) * size;
		float there = (1.0 - smoothstep(-px, px, sd)) * smoothstep(0.0, 0.08, s);
		if (there <= 0.0) {
			continue;
		}
		// The side of it that the hole lights: what is not there a little way towards the middle. A bright thin edge,
		// and a dim warmth reaching further in.
		float lit = smoothstep(-px, px, piece(kind, in_piece(d - radial * 0.022 * size, radial, stretch, squeeze, size,
				turn)) * size);
		float warmed = smoothstep(-0.03, 0.03, piece(kind, in_piece(d - radial * 0.1 * size, radial, stretch, squeeze,
				size, turn)) * size);
		// Dark stone against the light, course over course; the paving on top of a deck or wall a shade paler.
		float top = kind == 0 ? smoothstep(0.035, 0.045, p.y) : (kind == 1 ? smoothstep(0.06, 0.07, p.y) : 0.0);
		vec3 stone = mix(vec3(0.014, 0.017, 0.028), vec3(0.062, 0.05, 0.048), top);
		stone *= 0.8 + 0.4 * hash33(vec3(floor(p.y * 24.0), float(i), 11.0)).x;
		stone *= 0.45 + 0.55 * masonry(p, px / size);
		stone += vec3(0.085, 0.036, 0.012) * warmed * (0.5 + 0.5 * near);
		stone = mix(stone, vec3(0.78, 0.38, 0.12) * (0.5 + 0.6 * near) * (0.6 + 0.8 * caught(p * 6.0)), lit);
		// Over the black of the shadow only the lit edge tells of it, dimmer and redder, until that too is gone.
		float deep = length(q) / grown;
		float outside = smoothstep(0.98, 1.12, deep);
		stone = mix(vec3(0.2, 0.06, 0.015) * lit, stone, outside);
		there *= smoothstep(0.6, 0.98, deep);
		col = mix(col, stone, there);
	}
	// And the small stuff, in a long stream: splinters of stone, turned every way.
	q /= grown;
	float r = max(length(q), 0.001);
	float a = atan(q.y, q.x);
	vec2 grid = vec2(a * 14.0 / PI_F - log(r) * 5.0, log(r) * 9.0 + clock * 0.22);
	vec2 cell = floor(grid);
	cell.x = mod(cell.x, 28.0);
	vec3 h = hash33(vec3(cell + vec2(3.0, 90.0), 5.0));
	if (h.x < 0.16 && r > 1.15 && r < 6.0) {
		vec2 f = fract(grid) - 0.3 - 0.4 * h.yz;
		float t = h.x * 40.0 + h.y * 7.0;
		f = mat2(vec2(cos(t), sin(t)), vec2(-sin(t), cos(t))) * f;
		vec2 half_size = vec2(0.05 + 0.13 * h.z * h.z, 0.025 + 0.05 * h.y);
		float shard = 1.0 - smoothstep(-0.02, 0.02, max(slab(f, half_size), dot(f, vec2(0.7, 0.7)) - half_size.x * 0.8));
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
	vec2 q = vec2(dot(perp, right), dot(perp, cross(right, hole_dir))) / max(length(perp), 1e-4) * theta / radius;
	// Through the glass the far cloud would pass for violet beside the gold: it is greyed.
	float luma = dot(col, vec3(0.3, 0.55, 0.15));
	col = mix(col, luma * vec3(0.8, 0.98, 1.18), 0.6 * (1.0 - smoothstep(0.03, 0.2, luma)));
	col = wreck(col, q, size / radius, max(fwidth(theta) / radius, 0.004));
	float aslant = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	col += glass_color * (0.012 + 0.16 * aslant * aslant * aslant);
	ALBEDO = col;
}
