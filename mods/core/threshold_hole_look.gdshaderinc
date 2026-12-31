// The black hole over the Threshold and the space round it, as a look sees them: `hole_look`. Drawn behind the level
// (threshold_hole.gdshader) and in the glass of the ship that leaves it (threshold_hole_window.gdshader). Light is bent
// as round a real hole that does not turn: the paths are in `lens` (threshold_hole_table.gd), so nothing is stepped
// here. The disk is met up to three times along a bent ray, which is what stands its far side up over the shadow and
// shows it again under it. The hole keeps its own clock (`clock`), not TIME: a pause holds it still.

uniform sampler2D lens : filter_linear, repeat_disable;
uniform sampler2D streaks : filter_linear_mipmap, repeat_enable;
uniform sampler3D cloud : filter_linear, repeat_enable;
// The way to the hole, and half the angle its shadow takes, radians.
uniform vec3 hole_dir = vec3(0.0, 0.22, -0.975);
uniform float radius = 0.22;
// The disk: how far above its plane we look from, and how it lies across the sky.
uniform float inclination = 0.105;
uniform float roll = -0.16;
// How far round the disk has gone, seconds (faster while the hole pulls). The ship's window has this clock already.
#ifndef SHIP_CLOCK
uniform float clock = 0.0;
#endif
uniform float boost = 0.0;
// How quiet the hole has gone (0 to 1: the watch relieved).
uniform float calm = 0.0;
// The low graphics setting: one layer of grain, no third image of the disk, plain dark under the decks.
uniform bool plain = false;

const float PI_F = 3.14159265;
// threshold_hole_table.gd.
const float REACH = 8.0;
const float TURNS = 9.42477796;
const float CRITICAL = 2.598076;
// The disk, in radii of the horizon.
const float INNER = 2.55;
const float OUTER = 13.0;
// The river far under the station: the middle it winds into (x, z) and how far below the decks it turns, metres.
const vec2 DRAIN = vec2(0.0, -3000.0);
const float DRAIN_DEPTH = 700.0;
// Seconds after which a layer of grain has wound too tight and starts anew (the other one covers it).
const float WIND = 26.0;

vec3 hash33(vec3 p) {
	uvec3 q = uvec3(ivec3(p)) * uvec3(1597334673u, 3812015801u, 2798796415u);
	uint n = (q.x ^ q.y ^ q.z) * 1597334673u;
	uvec3 m = uvec3(n, n * 16807u, n * 48271u);
	return vec3(m >> uvec3(8u)) / 16777215.0;
}

// One star a cell at most, on the sphere of directions; `spread` is how far the bent light has drawn a pixel out.
vec3 stars(vec3 dir, float scale, float share, float size, float spread) {
	vec3 p = dir * scale;
	vec3 cell = floor(p);
	vec3 h = hash33(cell + vec3(scale));
	if (h.x > share) {
		return vec3(0.0);
	}
	vec3 at = normalize(cell + 0.2 + 0.6 * hash33(cell + vec3(17.0, 59.0, 83.0))) * scale;
	float wide = spread * scale;
	float r = max(size, wide * 0.75);
	float d = length(p - at) / r;
	if (d >= 1.0) {
		return vec3(0.0);
	}
	float bright = h.y * h.y * h.y;
	vec3 tint = mix(vec3(0.62, 0.74, 1.0), vec3(1.0, 0.82, 0.6), smoothstep(0.55, 0.95, h.z));
	// Drawn out over more pixels than it has, a star dims; not all the way, or the arcs would not be seen.
	float kept = clamp(pow(max(size / r, 0.0), 0.9), 0.0, 1.0);
	float soft = 1.0 - d;
	return tint * soft * soft * (0.18 + 2.4 * bright) * kept;
}

// What lies behind the hole, seen along `dir`.
vec3 space(vec3 dir, float spread, float clouded) {
	// The faint band of a galaxy, slanting across the sky behind the hole.
	float band = dot(dir, normalize(vec3(0.45, 0.82, 0.35)));
	band = exp(-band * band * 7.0);
	float big = textureLod(cloud, dir * 0.55 + vec3(0.31, 0.07, 0.62), 0.0).r;
	float small = textureLod(cloud, dir * 1.7 + vec3(0.73, 0.55, 0.11), 0.0).r;
	float fine = textureLod(cloud, dir * 4.3 + vec3(0.2), 0.0).r;
	float body = smoothstep(0.42, 0.82, big * 0.55 + small * 0.3 + fine * 0.15);
	float lane = smoothstep(0.55, 0.72, small * 0.6 + fine * 0.4);
	vec3 col = vec3(0.0085, 0.0135, 0.03);
	col += vec3(0.017, 0.031, 0.068) * body * (0.45 + 0.9 * band) * clouded;
	col += vec3(0.028, 0.035, 0.06) * band * smoothstep(0.35, 0.75, small) * (1.0 - lane * 0.8) * clouded;
	col += stars(dir, 62.0, 0.20, 0.085, spread) * 0.55;
	col += stars(dir, 27.0, 0.07, 0.065, spread) * 1.1;
	if (!plain) {
		col += stars(dir, 140.0, 0.12 + 0.45 * band, 0.17, spread) * 0.16;
	}
	return col;
}

// The colour of the disk at `l` (0 its inner edge to 1 its outer), before it is streaked.
vec3 heat(float l) {
	vec3 col = mix(vec3(3.1, 2.35, 1.45), vec3(1.65, 0.86, 0.27), smoothstep(0.0, 0.2, l));
	col = mix(col, vec3(0.82, 0.30, 0.052), smoothstep(0.16, 0.47, l));
	col = mix(col, vec3(0.27, 0.068, 0.017), smoothstep(0.42, 0.74, l));
	return mix(col, vec3(0.07, 0.017, 0.010), smoothstep(0.68, 1.0, l));
}

// The light and the cover of the disk where the ray meets it: `rad` from the middle, `az` round, `toward` how straight
// the matter there flies at us. `blur`: how wide a pixel is there, in the grain's texture.
vec4 disk(float rad, float az, float toward, vec2 blur) {
	float l = log(rad / INNER) / log(OUTER / INNER);
	if (l <= 0.0 || l >= 1.0) {
		return vec4(0.0);
	}
	// Inner rings go round sooner than outer ones (as Kepler has it), so the grain shears.
	float turn = 2.4 / (rad * sqrt(rad));
	float u = az / (2.0 * PI_F);
	float across = l * 0.97 + 0.015;
	vec2 dx = vec2(blur.x, 0.0);
	vec2 dy = vec2(0.0, blur.y);
	float t1 = fract(clock / WIND);
	float w1 = 1.0 - abs(2.0 * t1 - 1.0);
	vec3 grain = textureGrad(streaks, vec2(u - turn * (t1 - 0.5) * WIND / (2.0 * PI_F), across), dx, dy).rgb;
	if (!plain) {
		float t2 = fract(t1 + 0.5);
		float w2 = 1.0 - w1;
		vec3 other = textureGrad(streaks,
				vec2(u - turn * (t2 - 0.5) * WIND / (2.0 * PI_F) + 0.37, across), dx, dy).rgb;
		float keep = inversesqrt(w1 * w1 + w2 * w2);
		grain = vec3(0.5) + ((grain - vec3(0.5)) * w1 + (other - vec3(0.5)) * w2) * keep;
	}
	float ring = textureGrad(streaks, vec2(0.25, across), dx, dy).g;
	// Great slow lumps round it, so that the rings are not the grooves of a record.
	float lump = textureGrad(streaks, vec2(u - turn * clock * 0.04 + across * 0.35, across * 0.3), dx, dy * 0.3).b;
	float streak = smoothstep(0.18, 0.86, grain.r);
	float clot = smoothstep(0.3, 0.85, grain.b);
	// Calm broad rings with dark lanes between them, fine streaks over them.
	float rings = 0.5 + 1.0 * smoothstep(0.24, 0.72, ring);
	float lit = rings * (0.68 + 0.52 * streak) * (0.82 + 0.36 * clot) * (0.62 + 0.76 * smoothstep(0.25, 0.75, lump));
	// The side whose matter flies at us is brighter and paler, the other duller and redder.
	float speed = sqrt(0.5 / max(rad - 1.0, 0.6));
	float shift = sqrt(1.0 - speed * speed) / (1.0 - speed * toward * 0.92);
	float beam = pow(max(shift, 0.0), 2.1) * sqrt(1.0 - 1.0 / rad) * 1.12;
	vec3 col = heat(l) * lit * beam;
	col *= mix(vec3(1.0, 0.78, 0.6), vec3(0.98, 1.0, 1.08), smoothstep(0.72, 1.32, shift));
	float cover = smoothstep(0.0, 0.045, l) * (1.0 - smoothstep(0.62, 1.0, l));
	cover *= 0.62 + 0.38 * smoothstep(0.25, 0.7, ring) + 0.2 * (streak - 0.5);
	return vec4(col, clamp(cover, 0.0, 0.97));
}

// The colour the eye sees looking along `dir` from `seen_from`, the station swallowed by `dusk` (0 to 1).
vec3 hole_look(vec3 dir, vec3 seen_from, float dusk) {
	vec3 h = hole_dir;
	float along = dot(dir, h);
	float theta = acos(clamp(along, -1.0, 1.0));
	vec3 perp = dir - h * along;
	perp /= max(length(perp), 1e-4);
	vec3 right = normalize(cross(h, vec3(0.0, 1.0, 0.0)));
	vec3 up = cross(right, h);
	vec2 across = vec2(dot(perp, right), dot(perp, up));
	// The disk lies a little askew; pulling leans it further.
	float lean = roll - 0.085 * boost;
	vec2 e = vec2(across.x * cos(lean) + across.y * sin(lean), -across.x * sin(lean) + across.y * cos(lean));

	// The shadow grows as the station is swallowed, and closes in at the very end.
	float size = radius * (1.0 + 2.0 * pow(max(dusk, 0.0), 1.25)) * (1.0 + 0.035 * boost) * (1.0 - 0.06 * calm);
	float x = theta / size;
	float pixel = max(fwidth(theta) / size, 0.0008);

	// Behind the hole: the sky its light comes from, bent. The bending goes with the size, so the picture grows whole.
	float bent = 2.0 / (max(x, 1.0) * CRITICAL);
	float incl = inclination;
	float si = sin(incl);
	float ci = cos(incl);
	float column = x < 1.0 ? -sqrt(max(1.0 - x, 0.0)) : sqrt(min((x - 1.0) / (REACH - 1.0), 1.0));
	float u_at = ((column * 0.5 + 0.5) * 319.0 + 0.5) / 320.0;
	if (x < REACH) {
		bent = textureLod(lens, vec2(u_at, 0.5), 0.0).g;
	}
	float beta = theta - bent * size / 0.22 * 1.05;
	vec3 from = h * cos(beta) + perp * sin(beta);
	float spread = length(fwidth(from));
	// (A seam of fwidth at the very edge of the shadow is under the ring.)
	// Close round the hole the cloud is drawn into rings; only a little of it, or the sky there is all ripples.
	vec3 col = space(normalize(from), min(spread, 0.05), smoothstep(1.1, 3.6, x));
	float open_sky = smoothstep(1.0 - pixel, 1.0 + pixel, x);
	col *= open_sky;

	// A wide warm breath round it all, drawn out along the disk.
	vec2 q = e * x;
	float breath = exp(-length(vec2(q.x * 0.34, q.y * 1.15)) * 1.15);
	col += vec3(0.16, 0.063, 0.017) * breath * (0.45 + 0.55 * smoothstep(1.0, 1.6, x)) * open_sky * (1.0 + 0.6 * boost);

	// The photon ring: light that has gone round once or more, a hair outside the shadow.
	float wide = max(0.011, pixel * 0.9);
	float off = (x - 1.022) / wide;
	float ring = exp(-off * off);
	off = (x - 1.0) / 0.09;
	float rim = exp(-off * off) * step(1.0, x);
	float side = 1.0 - 0.55 * across.x;
	col += vec3(3.4, 2.4, 1.3) * ring * side * (1.0 + 0.9 * boost) + vec3(0.34, 0.16, 0.05) * rim * side;

	// The disk, where the bent ray passes its plane: nearest first. Where it is met and how wide a pixel is there is
	// worked out for every pixel of the sky, disk or none: a derivative taken inside a branch is anybody's guess on some
	// drivers.
	float first = atan(-si, e.y * ci) + PI_F;
	int images = plain ? 2 : 3;
	float met[3];
	float rads[3];
	float azs[3];
	vec2 blurs[3];
	for (int k = 0; k < images; k++) {
		float phi = first + float(k) * PI_F;
		met[k] = textureLod(lens, vec2(u_at, (phi / TURNS * 191.0 + 0.5) / 192.0), 0.0).r;
		rads[k] = 1.0 / clamp(met[k], 1.0 / (OUTER * 1.02), 1.0 / INNER);
		// The point met, in the frame of the eye (z towards it), then round the plane of the disk.
		vec3 at = vec3(sin(phi) * e.x, sin(phi) * e.y, cos(phi));
		vec2 flat_at = vec2(at.x, at.y * si - at.z * ci);
		azs[k] = atan(flat_at.y, flat_at.x);
		vec2 round_it = normalize(flat_at + vec2(0.00001, 0.0));
		blurs[k] = vec2(length(fwidth(round_it)) / (2.0 * PI_F), fwidth(rads[k]) / (rads[k] * log(OUTER / INNER)));
	}
	if (x < REACH) {
		vec3 lit = vec3(0.0);
		float open = 1.0;
		for (int k = 0; k < images; k++) {
			// Outside the disk (or swallowed).
			if (met[k] < 1.0 / (OUTER * 1.02) || met[k] > 1.0 / INNER) {
				continue;
			}
			float toward = -ci * sin(first + float(k) * PI_F) * e.x;
			vec4 here = disk(rads[k], azs[k], toward, min(blurs[k], vec2(0.06, 0.12)));
			// Every image after the first is dimmer, as the eye takes it.
			here.rgb *= k == 0 ? 1.0 : (k == 1 ? 0.8 : 0.6);
			lit += open * here.a * here.rgb;
			open *= 1.0 - here.a;
		}
		float fade = 1.0 - smoothstep(REACH * 0.8, REACH, x);
		col = col * mix(1.0, open, fade) + lit * fade * (1.0 + 0.95 * boost);
	}

	// Under the decks there is something to be afraid of: far below, what has already been torn off runs north in one
	// great ember river that winds down and in under the hole.
	if (dir.y < -0.01) {
		float deep = smoothstep(0.01, 0.2, -dir.y);
		vec3 eye = seen_from;
		float reach = (eye.y + DRAIN_DEPTH) / max(-dir.y, 0.03);
		vec2 p = eye.xz + dir.xz * reach - DRAIN;
		float far_off = max(length(p), 1.0);
		float l = log(far_off / 1200.0);
		float a = atan(p.y, p.x) + l * 2.1 - clock * 0.016;
		vec2 round_it = vec2(cos(a), sin(a));
		float big = textureLod(cloud, vec3(round_it * 0.66, l * 0.6 - clock * 0.004), 0.0).r;
		// On low settings the river is its broad wisps only.
		float small = plain ? big : textureLod(cloud, vec3(round_it * 2.0, l * 1.7 - clock * 0.009 + 0.4), 0.0).r;
		float wisp = smoothstep(0.5, 0.82, big * 0.66 + small * 0.34);
		float near = exp(-far_off / 2200.0);
		vec3 stuff = mix(vec3(0.022, 0.026, 0.046), vec3(0.24, 0.074, 0.017), smoothstep(0.1, 0.75, near)) * wisp;
		stuff += vec3(0.62, 0.21, 0.04) * smoothstep(0.64, 0.86, big * 0.5 + small * 0.5) * near * near;
		// The middle is too far down to be seen: a dull breath of heat, no edge to it.
		stuff += vec3(0.16, 0.05, 0.012) * exp(-far_off / 500.0);
		float seen = deep * exp(-reach / 6500.0);
		col = mix(col, col * (0.62 - 0.3 * wisp) + stuff, seen);
	}

	// The watch relieved: the hole goes quiet, cooler and dimmer.
	float grey = dot(col, vec3(0.3, 0.55, 0.15));
	col = mix(col, vec3(grey) * vec3(0.82, 0.9, 1.05), calm * 0.6) * (1.0 - 0.45 * calm);
	// The end: gold turns to a dying ember, then everything goes out but a ring that closes.
	// (Only what is warm already: red laid over the cold sky would be purple.)
	float warm_already = smoothstep(0.9, 1.7, col.r / max(col.b, 0.001));
	col = mix(col, vec3(grey * 1.25, grey * 0.36, grey * 0.14), smoothstep(0.2, 0.85, dusk) * 0.75 * warm_already);
	col *= 1.0 - 0.35 * smoothstep(0.35, 0.9, dusk);
	float over = smoothstep(0.82, 0.985, dusk);
	if (over > 0.0) {
		float at = mix(1.35, 0.42, smoothstep(0.84, 1.0, dusk)) * radius * 2.6;
		float thin = (theta - at) / max(at * 0.006, fwidth(theta));
		col = col * (1.0 - over) + vec3(1.9, 0.62, 0.16) * exp(-thin * thin) * over;
	}
	return col;
}

// For the ship's glass: the far cloud would pass for violet through it beside the gold, so it is greyed.
vec3 through_dome(vec3 col) {
	float luma = dot(col, vec3(0.3, 0.55, 0.15));
	return mix(col, luma * vec3(0.8, 0.98, 1.18), 0.6 * (1.0 - smoothstep(0.03, 0.2, luma)));
}
