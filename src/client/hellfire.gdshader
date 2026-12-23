shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The planet burning after the ship's shot (Hellfire). One quad over the whole screen. Under every pixel the land
// chars, its cracks glow and cool; before the front reaches it the ground already smoulders and takes the fire's
// light. Above it, along the ray: flames with tongues and holes, the smoke and dust in front of them, the wave of dust
// the shot throws out, and thick columns of smoke lit from below. Far land and sky sink into the same smoke, so that
// neither the map's end nor the flames' nor the horizon shows as a line.

#include "res://src/client/hellfire_front.gdshaderinc"

uniform int steps = 26;
uniform sampler2D crack_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
// The lowest and highest ground of the level (Hellfire.settle): flames stand on all of it.
uniform float ground_low = 0.0;
uniform float ground_high = 0.0;
// The columns of smoke, nearest first: where (world x, z), how thick, and the second after the shot it starts.
uniform int column_count = 0;
uniform vec4 columns[24];

uniform vec3 char_color : source_color = vec3(0.085, 0.066, 0.064);
uniform vec3 ash_color : source_color = vec3(0.235, 0.205, 0.2);
uniform vec3 ember_color : source_color = vec3(1.0, 0.55, 0.16);
uniform vec3 ember_deep : source_color = vec3(0.56, 0.09, 0.02);
uniform vec3 flame_core : source_color = vec3(1.0, 0.47, 0.09);
uniform vec3 flame_color : source_color = vec3(0.76, 0.15, 0.025);
uniform vec3 flame_edge : source_color = vec3(0.37, 0.04, 0.015);
uniform vec3 smoke_color : source_color = vec3(0.12, 0.095, 0.1);
uniform vec3 sky_color : source_color = vec3(0.13, 0.085, 0.11);
uniform vec3 horizon_color : source_color = vec3(0.62, 0.2, 0.07);
uniform vec3 dust_color : source_color = vec3(0.4, 0.29, 0.22);

// No flame or bank of smoke is higher over the ground than this, metres, nor seen further off.
const float TOP = 32.0;
const float REACH = 430.0;
const vec2 WIND = vec2(0.82, 0.57);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

vec4 noise(vec2 at, float lod) {
	return textureLod(noise_tex, at, lod);
}

// The smoke over the whole world, by the way one looks.
vec3 smoke_sky(vec3 dir) {
	float up = clamp(dir.y, 0.0, 1.0);
	vec2 over = dir.xz / (up + 0.22);
	vec4 broad = noise(over * 0.085 + vec2(TIME * 0.0035, TIME * 0.0017), 0.0);
	vec4 fine = noise(over * 0.23 + (broad.ra - 0.5) * 0.3 - vec2(TIME * 0.006, 0.0), 0.0);
	float banks = broad.r * 0.6 + fine.g * 0.4;
	// Far fires under the smoke, here and there round the horizon.
	float around = atan(dir.z, dir.x) / TAU;
	float fires = smoothstep(0.4, 0.82, noise(vec2(around * 3.0, TIME * 0.006), 0.0).r);
	float low = 1.0 - smoothstep(0.015, 0.34, up + (banks - 0.5) * 0.24);
	vec3 col = mix(sky_color, horizon_color * (0.42 + 1.0 * fires), low * low);
	col *= 0.72 + 0.62 * banks;
	// Banks of smoke lit from below.
	col += horizon_color * 0.55 * smoothstep(0.56, 0.82, banks) * (1.0 - smoothstep(0.04, 0.55, up));
	return col;
}

// How one column of smoke looks along the ray: colour and how much it hides. t: how far off it is.
vec4 column_seen(vec4 c, vec3 eye, vec3 dir, float far, out float t) {
	t = 0.0;
	float age = since - c.w;
	if (age <= 0.0) {
		return vec4(0.0);
	}
	float flat_len = max(dot(dir.xz, dir.xz), 0.08);
	vec2 off = eye.xz - c.xy;
	t = max(-dot(off, dir.xz) / flat_len, 0.0);
	float base = ground_at(c.xy);
	float high = clamp(eye.y + dir.y * t - base, 0.0, 180.0);
	// It leans off with the wind the higher it gets.
	vec2 leaning = off - WIND * high * high * 0.0016;
	t = max(-dot(leaning, dir.xz) / flat_len, 0.0);
	high = eye.y + dir.y * t - base;
	float top = min(26.0 + age * 48.0, 170.0);
	float radius = c.z * (0.8 + 0.022 * clamp(high, 0.0, top)) * (0.6 + 0.4 * smoothstep(0.0, 1.6, age));
	if (high < -3.0 || high > top + radius || far < t - radius) {
		return vec4(0.0);
	}
	vec2 miss = leaning + dir.xz * t;
	float side = dot(miss, vec2(-dir.z, dir.x)) / sqrt(flat_len);
	float lod = clamp(log2(t / 90.0), 0.0, 4.0);
	vec2 uv = vec2(side / (radius * 3.4), high / (radius * 4.2) - since * 0.16) + c.w * 0.37 + c.xy * 0.011;
	vec4 lumps = noise(uv, lod);
	vec4 small = noise(uv * 2.6 + (lumps.ra - 0.5) * 0.3 - vec2(0.0, since * 0.11), lod);
	float edge = length(miss) / radius + (lumps.r - 0.5) * 1.5 + (small.g - 0.5) * 0.7;
	float dens = 1.0 - smoothstep(0.48, 0.98, edge);
	dens *= (1.0 - smoothstep(top * 0.6, top + radius, high + (lumps.b - 0.5) * 22.0)) * smoothstep(-3.0, 3.0, high);
	dens *= smoothstep(0.0, 0.6, age);
	// Never in one's face, nor cut off by the ground behind.
	dens *= smoothstep(14.0, 55.0, length(c.xy - eye.xz)) * smoothstep(t - radius, t + radius * 0.6, far);
	float under = exp(-max(high, 0.0) / (7.0 + radius * 0.6));
	vec3 col = smoke_color * (0.12 + 1.5 * small.r * small.r);
	col += ember_deep * under * (0.3 + 1.9 * smoothstep(0.45, 0.75, lumps.g)) + flame_color * under * under * 0.28;
	col += horizon_color * 0.14 * smoothstep(0.55, 0.9, edge + (small.b - 0.5) * 0.4);
	return vec4(col, clamp(dens * 1.05, 0.0, 0.97));
}

void fragment() {
	if (since < 0.0) {
		discard;
	}
	float depth = texture(depth_tex, SCREEN_UV).r;
	// The OpenGL renderer's depth buffer runs from -1 to 1 with the far end at 1; the others' from 1 to 0 at the far end.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
	bool sky = depth >= 0.99999;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
	bool sky = depth <= 0.000001;
#endif
	vec4 seen = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	vec3 to_seen = mat3(INV_VIEW_MATRIX) * (seen.xyz / seen.w);
	float far = length(to_seen);
	vec3 dir = to_seen / max(far, 0.001);
	vec3 eye = CAMERA_POSITION_WORLD;
	if (sky) {
		far = 1.0e6;
	}
	// The metres one pixel covers for every metre of distance.
	float pixel = 2.0 / (max(abs(PROJECTION_MATRIX[1][1]), 0.05) * VIEWPORT_SIZE.y);
	float jitter = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));

	float run = reached();
	// How far the smoke has taken the sky.
	float dark = smoothstep(0.0, 0.5, since) * 0.55 + smoothstep(0.5, 2.8, since) * 0.45;
	float flash = exp(-since * 3.2);
	vec3 level_dir = normalize(vec3(dir.x, max(dir.y, 0.0), dir.z) + vec3(0.0, 0.0001, 0.0));
	vec3 sky_here = smoke_sky(level_dir);

	// ---- What stands behind: land or sky. `back` is premultiplied by `hides`. ----
	vec3 back = vec3(0.0);
	float hides = 0.0;
	if (sky) {
		hides = dark;
		back = sky_here * dark + horizon_color * flash * 0.9 * (1.0 - smoothstep(0.0, 0.6, dir.y)) * dark;
	} else {
		vec3 s = eye + to_seen;
		vec3 n = cross(dFdy(s), dFdx(s));
		n /= max(length(n), 1.0e-6);
		if (dot(n, dir) > 0.0) {
			n = -n;
		}
		vec2 q = s.xz - center.xz;
		float dist = length(q);
		float grain = noise(s.xz * 0.045 + vec2(s.y * 0.07), clamp(log2(far * pixel / 0.043), 0.0, 6.0)).g;
		float inside = run - arrival(q, ground_at(s.xz) - center.y) + (grain - 0.5) * 9.0;
		float burnt = smoothstep(-3.0, 6.0, inside);
		float ahead = smoothstep(-60.0, -1.0, inside) * (1.0 - burnt);
		float age = clamp(inside / speed, 0.0, 30.0);

		// Slabs and cracks of three sizes, seen from above on the ground and from the side on walls, bent by a broad noise
		// so that no repeat shows from high up.
		// Only what stands well over the ground is a wall: blades of grass and pebbles lie in it.
		float over_ground = s.y - ground_at(s.xz);
		float wall = (1.0 - smoothstep(0.35, 0.7, abs(n.y))) * smoothstep(0.7, 1.8, over_ground);
		vec4 bend = noise(s.xz / 195.0 + 0.71, 0.0);
		vec2 at = mix(s.xz, vec2(s.x + s.z, s.y * 1.3), step(0.5, wall)) + (bend.ra - 0.5) * 19.0;
		float lod = clamp(log2(far * pixel / (47.0 / 512.0)), 0.0, 9.0);
		vec4 slab = textureLod(crack_tex, at / 47.0, lod);
		vec4 wide = textureLod(crack_tex, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * at / 151.0 + 0.3, max(lod - 1.7, 0.0));
		// Where the ground stays hot longest.
		float kept = smoothstep(0.42, 0.72, wide.a * 0.65 + bend.g * 0.35);
		float cool = exp(-age * 0.62);
		float temper = clamp(cool * 1.05 + kept * 0.5 + (slab.b - 0.5) * 0.28 - 0.02, 0.0, 1.0);
		float breathe = 0.82 + 0.18 * sin(TIME * 1.1 + slab.b * 23.0 + bend.r * 11.0);
		float cracks = smoothstep(0.25, 0.95, slab.r) * (0.25 + 0.75 * temper)
				+ smoothstep(0.3, 0.9, slab.g) * smoothstep(0.42, 0.95, temper) * 0.8
				+ smoothstep(0.55, 0.98, wide.r) * (0.3 + 0.7 * kept) * 1.3;
		vec3 heat_col = mix(ember_deep, ember_color, smoothstep(0.38, 1.0, temper)) * (0.45 + 1.25 * temper * temper);
		// Far off single cracks blur to nothing: there the hot land is seen as a whole.
		float distant = smoothstep(130.0, 520.0, far);
		vec3 ground = mix(char_color * (0.45 + 1.1 * slab.a), ash_color, smoothstep(0.56, 0.82, grain * 0.5 + wide.a * 0.5) * 0.75);
		ground += heat_col * cracks * breathe * (1.0 - 0.6 * distant);
		ground += ember_deep * smoothstep(0.78, 1.0, temper) * 0.35 * slab.a;
		ground += heat_col * distant * smoothstep(0.55, 0.8, bend.b * 0.5 + wide.a * 0.5) * 0.75;
		// The standing fires light the ground about them.
		float fires = smoothstep(0.56, 0.78, noise(q / 88.0 + 0.31, 0.0).r + (noise(q / 260.0 + 0.83, 0.0).g - 0.5) * 0.6);
		ground += flame_color * fires * (0.04 + 0.1 * slab.a) * (0.45 + 0.55 * cool);
		// What rises from it lights the foot of what stands over it.
		ground += ember_deep * wall * exp(-over_ground / 9.0) * (0.35 + 0.65 * cool);

		// Before the fire: the ground darkens and catches in its finest cracks.
		float catching = smoothstep(0.45, 0.95, ahead + (grain - 0.5) * 0.7) * (1.0 - distant);
		float smoulder = ahead * ahead;
		vec3 early = char_color * 0.6;
		early += mix(ember_deep, ember_color, smoulder) * (smoothstep(0.35, 0.9, slab.g) * catching * 1.7
				+ smoothstep(0.55, 0.95, slab.r) * smoulder * 1.2 + distant * smoulder * 0.12) * breathe;

		float ground_hides = 0.95 * burnt;
		back = ground * ground_hides;
		float early_hides = smoulder * 0.62 * (1.0 - burnt);
		back += early * early_hides;
		hides = ground_hides + early_hides;
		// On what has not burnt: the world goes dim and cold, and the fire throws its light at it from where it is.
		float rest = (1.0 - hides) * dark * 0.34;
		back += vec3(0.004, 0.006, 0.016) * rest;
		hides += rest;
		vec2 to_fire = -q / max(dist, 1.0);
		// Far off the ground's slopes are only noise in the depth.
		float facing = mix(clamp(dot(n, normalize(vec3(to_fire.x, 0.45, to_fire.y))), 0.0, 1.0), 0.4, smoothstep(80.0, 260.0, far));
		float lit = exp(min(inside, 0.0) / 85.0) * smoothstep(0.0, 0.5, since) * (1.0 - burnt);
		back += horizon_color * lit * (0.05 + 0.55 * facing);
		// The flash of the shot itself.
		back += flame_color * flash * (0.08 + 0.3 * clamp(n.y, 0.0, 1.0)) * exp(-dist / 500.0);

		// The further, the more the smoke in the air takes it: at the end it is the sky's own colour.
		// Far off, the front is wrapped in its own smoke and glare: from there on the land has no line across it.
		float wrapped = exp(-abs(inside + 20.0) / 120.0) * smoothstep(90.0, 320.0, far) * smoothstep(0.0, 0.8, since)
				* (0.45 + 0.55 * smoothstep(0.3, 0.7, bend.b));
		float haze = 1.0 - (1.0 - dark * (1.0 - exp(-far / 950.0))) * (1.0 - wrapped * 0.8);
		back = back * (1.0 - haze) + sky_here * haze;
		hides = hides * (1.0 - haze) + haze;
	}

	// ---- Flames, banks of smoke and the wave of dust, walked through from the eye. ----
	vec3 fire = vec3(0.0);
	float open = 1.0;
	float weighed = 0.0;
	float wave = 540.0 * (1.0 - exp(-since / 1.3)) + 30.0 * since;
	float waving = smoothstep(0.0, 0.12, since) * (1.0 - smoothstep(1.8, 3.6, since));
	float limit = min(far, REACH);
	float start = 0.0;
	float roof = max(center.y, ground_high) + TOP;
	if (eye.y > roof) {
		start = dir.y < -0.0001 ? (roof - eye.y) / dir.y : limit;
	} else if (dir.y > 0.0001) {
		limit = min(limit, (roof - eye.y) / dir.y);
	}
	if (dir.y < -0.0001) {
		limit = min(limit, (min(center.y, ground_low) - 16.0 - eye.y) / dir.y);
	}
	if (start < limit) {
		// Level and rising rays are walked at the same distances whatever their slope, and cut where they leave the fire: steps
		// stretched to fit each ray would draw stripes. Looking down, the steps fill the ray and lie closer together towards
		// the ground, where the flames are.
		float level = smoothstep(-0.2, -0.02, dir.y);
		float len = mix(limit - start, REACH, level);
		float before = 0.0;
		for (int i = 0; i < steps; i++) {
			float part = (float(i) + 1.0) / float(steps);
			float after = mix(mix(part, part * (2.0 - part), 0.6), part * mix(part, 1.0, 0.35), level) * len;
			float way = after - before;
			float t = start + before + way * (0.5 + (jitter - 0.5) * 0.14);
			before = after;
			if (t > limit) {
				break;
			}
			vec3 p = eye + dir * t;
			vec2 q = p.xz - center.xz;
			float floor_here = ground_at(p.xz);
			float high = p.y - floor_here;
			if (high < -1.0 || high > 40.0) {
				continue;
			}
			float inside = run - arrival(q, floor_here - center.y);
			// A long step reads a blurrier picture and never turns solid at once: no grain between the pixels.
			float lod = clamp(log2(max(t * pixel, way * 0.45) / 0.05), 0.0, 5.5);
			float thick_way = min(way, 9.0);
			// Gone smoothly at the end of the walk: no edge out there.
			float fade = 1.0 - smoothstep(REACH * 0.55, REACH, t);
			if (inside > -34.0) {
				float wet = max(inside, 0.0);
				// The front is one wall of fire; behind it the fire stands only where there is much to burn.
				float patch_noise = noise(q / 88.0 + 0.31, 0.0).r;
				// Whole stretches burn hard, others are burnt out already.
				float clump = smoothstep(0.62, 0.8, patch_noise + (noise(q / 260.0 + 0.83, 0.0).g - 0.5) * 0.6);
				float young = smoothstep(-4.0, 9.0, inside) * exp(-wet / 30.0);
				// Here and there a great fire, twice as high as the rest and whole.
				float great = smoothstep(0.66, 0.8, noise(q / 170.0 + 0.62, 0.0).r) * smoothstep(4.0, 40.0, inside);
				float strength = max(max(young, great), clump * smoothstep(0.0, 30.0, inside) * (0.45 + 0.55 * exp(-wet / speed * 0.35)));
				float tall = 3.0 + young * (15.0 + 17.0 * smoothstep(0.35, 0.75, patch_noise)) + clump * 14.0 * strength + great * great * 20.0;
				// Below the roof of the walk, or the tops would be cut flat.
				tall = min(tall, TOP - 4.0);
				float rise = high / tall;
				if (strength > 0.04 && rise < 1.3) {
					// Tongues: a pattern over the ground, bent and carried along by another that climbs, so that they lean and
					// lick upwards whichever way they are seen.
					vec4 climb = noise(vec2((p.x + p.z * 0.6) / 39.0, p.y / 25.0 - since * 0.31 - TIME * 0.09), lod * 0.5);
					vec2 bent = p.xz + (climb.ra - 0.5) * (5.0 + high * 0.7) - WIND * (high * 0.55);
					vec4 slow = noise(bent / 43.0 + vec2(0.0, high / 190.0 - since * 0.05), lod);
					vec4 quick = noise(bent / 17.0 - WIND * (since * 0.19 + TIME * 0.07) + high / 67.0, lod + 0.8);
					float shape = quick.g * 0.45 + slow.b * 0.55;
					float body = smoothstep(0.02, 0.2, shape - rise * 0.66 - (1.0 - strength) * 0.3 - 0.25 + great * 0.03);
					// White-orange at the root, red above, the tips dying dark.
					float hot = clamp(0.82 - rise * 1.35 + (shape - 0.57) * 3.2, 0.0, 1.0);
					vec3 tone = mix(flame_edge * 0.45, flame_color * 0.85, smoothstep(0.05, 0.66, hot))
							+ flame_core * smoothstep(0.7, 1.0, hot) * (0.7 + 0.8 * great);
					tone *= 0.55 + 0.45 * strength;
					// Nor solid in one's face.
					float hidden = (1.0 - exp(-body * thick_way * (0.08 + 0.11 * hot))) * fade * (0.25 + 0.75 * smoothstep(2.0, 26.0, t));
					fire += open * hidden * tone;
					weighed += open * hidden * t;
					open *= 1.0 - hidden;
					// The smoke the flames give off, over them.
					float smoke_body = smoothstep(0.6, 1.05, rise) * (1.0 - smoothstep(1.05, 1.3, rise))
							* smoothstep(0.4, 0.68, climb.g) * strength;
					// Far off it would be only dark specks: the columns and the sky carry the smoke there.
					float smoky = (1.0 - exp(-smoke_body * thick_way * 0.09)) * fade * (1.0 - smoothstep(130.0, 280.0, t));
					fire += open * smoky * (smoke_color * 0.8 + ember_deep * 0.22 * (1.3 - rise));
					weighed += open * smoky * t;
					open *= 1.0 - smoky;
				}
				// A low bank of smoke rolls before the front and hides where it takes hold.
				float near_front = (inside + 9.0) / 17.0;
				float bank = exp(-near_front * near_front) * (1.0 - smoothstep(2.0, 15.0, high));
				if (bank > 0.02) {
					vec4 roll = noise(p.xz / 29.0 + vec2(since * 0.09, high * 0.04 - since * 0.21), lod);
					float thick = (1.0 - exp(-bank * smoothstep(0.4, 0.72, roll.r * 0.6 + roll.g * 0.4) * thick_way * 0.12)) * fade;
					fire += open * thick * (smoke_color * 0.9 + ember_deep * (0.4 + 0.8 * smoothstep(-20.0, 6.0, inside)) * roll.b);
					weighed += open * thick * t;
					open *= 1.0 - thick;
				}
			}
			if (open < 0.02) {
				break;
			}
		}
	}
	float fire_at = open < 0.999 ? weighed / max(1.0 - open, 0.001) : REACH;

	// ---- The wave of dust: a ring running out from the shot, taken where the ray crosses it (walking to it would cut it
	// into stripes). ----
	if (waving > 0.0) {
		vec2 off_centre = eye.xz - center.xz;
		float a = max(dot(dir.xz, dir.xz), 0.0001);
		float b = dot(off_centre, dir.xz);
		float disc = b * b - a * (dot(off_centre, off_centre) - wave * wave);
		float half_way = sqrt(max(disc, 0.0));
		float wide = 9.0 + wave * 0.055;
		vec3 dust = vec3(0.0);
		float dust_open = 1.0;
		float dust_at = 900.0;
		for (int i = 0; i < 2; i++) {
			// A ray that only passes by the ring is taken once, where it comes closest.
			float side = i == 0 ? -1.0 : 1.0;
			float t = (-b + side * half_way) / a;
			// It runs further and thicker some ways than others: no drawn circle. Where the ray meets it is found again.
			vec4 lobe = noise(normalize(off_centre + dir.xz * t + vec2(0.001, 0.0)) * 0.8 + 0.21, 0.0);
			float wave_here = wave * (0.82 + 0.36 * lobe.r);
			float disc_here = b * b - a * (dot(off_centre, off_centre) - wave_here * wave_here);
			t = (-b + side * sqrt(max(disc_here, 0.0))) / a;
			if (t <= 0.0 || t >= min(far, 900.0) || (i == 1 && disc_here <= 0.0)) {
				continue;
			}
			vec3 p = eye + dir * t;
			vec2 q = p.xz - center.xz;
			float high = p.y - ground_at(p.xz);
			vec4 puff = noise(p.xz / 47.0 + vec2(0.0, high * 0.03), clamp(log2(t * pixel / 0.09), 0.0, 5.0));
			float off = (length(q) - wave_here + (puff.r - 0.5) * wide * 3.0) / wide;
			float tall = 7.0 + 22.0 * puff.b * smoothstep(0.0, 1.2, since);
			float body = exp(-off * off) * (1.0 - smoothstep(0.25, 1.0, high / tall)) * smoothstep(-3.0, 0.0, high);
			float across = wide / max(abs(dot(q / max(length(q), 0.001), dir.xz)), 0.3);
			float thick = (1.0 - exp(-body * across * 0.085 * (0.2 + 1.4 * smoothstep(0.3, 0.75, lobe.g)))) * waving * (1.0 - smoothstep(500.0, 900.0, t));
			vec3 tone = dust_color * (0.35 + 0.9 * puff.g) + flame_color * (0.5 * flash + 0.14 * max(-off, 0.0));
			dust += dust_open * thick * tone;
			dust_open *= 1.0 - thick;
			dust_at = min(dust_at, t);
		}
		if (dust_at < fire_at) {
			fire = dust + dust_open * fire;
		} else {
			fire += open * dust;
		}
		fire_at = mix(fire_at, min(fire_at, dust_at), step(dust_open, 0.5));
		open *= dust_open;
	}

	// ---- The columns: those nearer than the flames over them, the others behind. ----
	vec3 near_col = vec3(0.0);
	float near_open = 1.0;
	vec3 far_col = vec3(0.0);
	float far_open = 1.0;
	for (int i = 0; i < column_count; i++) {
		float t;
		vec4 c = column_seen(columns[i], eye, dir, far, t);
		if (c.a <= 0.002) {
			continue;
		}
		float haze = dark * (1.0 - exp(-t / 950.0));
		c.rgb = mix(c.rgb, sky_here, haze);
		if (t < fire_at) {
			near_col += near_open * c.a * c.rgb;
			near_open *= 1.0 - c.a;
		} else {
			far_col += far_open * c.a * c.rgb;
			far_open *= 1.0 - c.a;
		}
	}

	vec3 behind = far_col + far_open * back;
	float behind_open = far_open * (1.0 - hides);
	vec3 col = near_col + near_open * (fire + open * behind);
	float alpha = 1.0 - near_open * open * behind_open;
	// Dithered, so that the slow gradients of the smoke make no bands.
	col += col * (jitter - 0.5) * 0.045 + (jitter - 0.5) * 0.0009 * alpha;
	ALBEDO = max(col, vec3(0.0)) / max(alpha, 0.001);
	ALPHA = clamp(alpha, 0.0, 1.0);
}
