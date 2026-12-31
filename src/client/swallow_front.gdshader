shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The front of a way off without a gun (SwallowFront): one quad over the whole screen that finds, from the depth, where
// in the world each pixel's surface is. Sky and whatever is far off the map are left as they are. Past the front the
// ground goes black and cracks into slabs whose edges catch the light it is falling into; along the front runs a thin
// hot line. Who stands past it has the edges of the screen drawn in.

uniform vec3 center = vec3(0.0);
uniform float front = 100000.0;
uniform float strength = 0.0;
uniform float rage = 0.0;
uniform float beyond = 0.0;
uniform float clock = 0.0;
// Where the feet of the one who watches are: they are never lost in the black, past the front or not.
uniform vec3 hero = vec3(0.0, -1000.0, 0.0);
// Where the light comes from: the hole.
uniform vec3 toward = vec3(0.0, 0.3, -0.95);
// Half the width of the map: nothing farther out is the land's.
uniform float outer = 200.0;
uniform vec3 ember : source_color = vec3(0.9, 0.64, 0.38);
uniform vec3 gold : source_color = vec3(1.0, 0.87, 0.62);
// The level's heights, one to a sample, in metres.
uniform sampler2D ground : filter_nearest, repeat_disable;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

// Metres of a slab the ground breaks into.
const float SLAB = 2.1;
const float NO_GROUND = -25.0;
// What belongs to the land stands over some of it or hangs from it: within these metres aside, this far under it and
// over it. Whatever drifts out in the void is left as it is.
const float ASIDE = 5.0;
const float LOWEST = -40.0;
const float ABOVE = 30.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

vec2 hash2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

// The distance to the nearest edge between two cells of a scattered grid, in cells (x), and which way it lies (yz).
vec3 cracks(vec2 x) {
	vec2 cell = floor(x);
	vec2 in_cell = fract(x);
	vec2 near_cell = vec2(0.0);
	vec2 near = vec2(8.0);
	float best = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 r = g + hash2(cell + g) - in_cell;
			float d = dot(r, r);
			if (d < best) {
				best = d;
				near = r;
				near_cell = g;
			}
		}
	}
	float edge = 8.0;
	vec2 way = vec2(1.0, 0.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = near_cell + vec2(float(i), float(j));
			vec2 r = g + hash2(cell + g) - in_cell;
			vec2 apart = r - near;
			if (dot(apart, apart) > 0.00001) {
				vec2 n = normalize(apart);
				float d = dot(0.5 * (near + r), n);
				if (d < edge) {
					edge = d;
					way = n;
				}
			}
		}
	}
	return vec3(edge, way);
}

vec3 view_of(vec2 uv, float depth, mat4 unproject) {
	// The OpenGL renderer's depth buffer runs from -1 to 1, the others' from 0 to 1.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(uv, depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(uv * 2.0 - 1.0, depth);
#endif
	vec4 seen = unproject * vec4(ndc, 1.0);
	return seen.xyz / seen.w;
}

// The embers standing low along the front, seen from any side and from afar: where the ray from the eye goes through
// the circle before it reaches anything, a little over ground.
float ground_at(vec2 xz) {
	return textureLod(ground, xz / (2.0 * outer) + 0.5, 0.0).r;
}

float embers(vec3 from, vec3 way, float as_far, float tall) {
	vec2 o = from.xz - center.xz;
	float a = max(dot(way.xz, way.xz), 0.000001);
	float b = dot(o, way.xz);
	float under = b * b - a * (dot(o, o) - front * front);
	if (under <= 0.0) {
		return 0.0;
	}
	float root = sqrt(under);
	float sum = 0.0;
	for (int i = 0; i < 2; i++) {
		float t = (-b + (i == 0 ? -root : root)) / a;
		if (t <= 0.0 || t >= as_far) {
			continue;
		}
		vec3 hit = from + way * t;
		float floor_at = ground_at(hit.xz);
		float up = (hit.y - floor_at) / tall;
		if (floor_at < NO_GROUND || up < -0.05 || up > 1.0 || max(abs(hit.x), abs(hit.z)) > outer) {
			continue;
		}
		float tongue = textureLod(noise_tex, vec2(atan(hit.z - center.z, hit.x - center.x) * front * 0.02,
			hit.y * 0.06 - clock * 0.11), 0.0).r;
		float flame = pow(clamp(1.0 - up / (0.15 + 2.0 * tongue * tongue), 0.0, 1.0), 2.0);
		// Not a wall before the nose of who stands in it.
		sum += flame * smoothstep(1.0, 7.0, t);
	}
	return sum;
}

void fragment() {
	vec3 seen = view_of(SCREEN_UV, textureLod(depth_tex, SCREEN_UV, 0.0).r, INV_PROJECTION_MATRIX);
	vec3 at = (INV_VIEW_MATRIX * vec4(seen, 1.0)).xyz;
	// How far past the front, metres; how many of them one pixel covers, and which way the surface looks. Taken for
	// every pixel, outside any branch.
	float past = length(at.xz - center.xz) - front;
	float foot = max(length(fwidth(at)), 0.001);
	// Held to a metre: across the edge of a thing against the far distance it is hundreds, and every outline would
	// pass for the front.
	float across = clamp(fwidth(past), 0.001, 1.0);
	vec3 across_x = dFdx(at);
	vec3 across_y = dFdy(at);
	vec3 normal = normalize(cross(across_y, across_x) + vec3(0.0, 0.000001, 0.0));
	normal *= dot(normal, at - CAMERA_POSITION_WORLD) > 0.0 ? -1.0 : 1.0;
	// The sky is left alone, and so is all that is clear of the front.
	bool land = max(abs(at.x), abs(at.z)) < outer && at.y > LOWEST && length(seen) < 800.0 && past > -2.0 - across * 2.0;
	if (land) {
		float under = max(ground_at(at.xz), max(max(ground_at(at.xz + vec2(ASIDE, 0.0)), ground_at(at.xz - vec2(ASIDE, 0.0))),
			max(ground_at(at.xz + vec2(0.0, ASIDE)), ground_at(at.xz - vec2(0.0, ASIDE)))));
		land = under > NO_GROUND && at.y < under + ABOVE;
	}

	float dark = 0.0;
	vec3 glow = vec3(0.0);
	float deadly = clamp(rage, 0.0, 1.0);
	float beat = 1.0 + 0.16 * deadly * sin(clock * 7.0 + past * 0.3);
	float half_width = max(0.22 + 0.12 * deadly, across * 1.6);
	if (land && strength > 0.0 && past > -half_width * 2.0) {
		// Floors crack across the ground, walls down their own face.
		vec2 flat_at = abs(normal.y) > 0.6 ? at.xz
			: vec2(at.x * abs(normal.z) + at.z * abs(normal.x), at.y * 1.2) + vec2(0.0, 17.0);
		float ragged = textureLod(noise_tex, flat_at * 0.021, 0.0).r - 0.5;
		float depth_in = smoothstep(0.0, 6.0, past + ragged * 5.0) * step(0.0, past);
		dark = depth_in * mix(0.6, 0.84, deadly);
		// The ground breaks, wider the farther back; far off, where a crack is thinner than a pixel, it fades out.
		if (depth_in > 0.0) {
			vec2 bent = vec2(ragged, textureLod(noise_tex, flat_at * 0.043 + vec2(0.37), 0.0).r - 0.5) * 0.9;
			vec3 crack = cracks((flat_at + bent) / SLAB);
			float wide = mix(0.008, 0.045, smoothstep(0.0, 45.0, past)) * (0.7 + 0.6 * deadly);
			float soft = foot / SLAB;
			float gap = 1.0 - smoothstep(wide, wide + soft, crack.x);
			// The lip of a slab that looks at the light burns, the other is in its own shade.
			float lip = (1.0 - smoothstep(wide + 0.008, wide + 0.035 + soft, crack.x)) * (1.0 - gap);
			float lit = smoothstep(0.15, 0.95, dot(-crack.yz, normalize(toward.xz + vec2(0.0001, 0.0))));
			float clear_enough = 1.0 - smoothstep(0.12, 0.55, soft);
			dark = mix(dark, 0.97, gap * depth_in * clear_enough);
			// Not every seam burns: here and there, more the nearer the front.
			float alive = smoothstep(0.38, 0.62, textureLod(noise_tex, flat_at * 0.031 + vec2(clock * 0.004), 0.0).r);
			glow += ember * lip * lit * depth_in * clear_enough * mix(0.22, 0.75, deadly) * (0.35 + 0.65 * alive);
		}
		// Faces that look at the hole keep a last warmth of it; where the land ends against something far behind,
		// on the side of the light, its edge catches gold.
		glow += ember * pow(max(dot(normal, toward), 0.0), 3.0) * depth_in * mix(0.008, 0.02, deadly);
		if (depth_in > 0.0) {
			vec2 side = (VIEW_MATRIX * vec4(toward, 0.0)).xy;
			side = normalize(side + vec2(0.0, 0.0001)) * vec2(1.0, -1.0);
			vec2 next = SCREEN_UV + side * 2.2 / VIEWPORT_SIZE;
			vec3 behind = view_of(next, textureLod(depth_tex, next, 0.0).r, INV_PROJECTION_MATRIX);
			float open = smoothstep(1.5, 4.0, length(behind) - length(seen));
			// Plain near by, a hint far off: all the far land outlined would look drawn over.
			float near_enough = mix(0.25, 1.0, 1.0 - smoothstep(25.0, 90.0, length(seen)));
			glow += ember * open * depth_in * near_enough * mix(0.55, 1.35, deadly);
		}
		// The front: a line with its middle where the server has it, and the last of its heat on the ground behind.
		float line = 1.0 - smoothstep(half_width - across, half_width + across, abs(past));
		float heat = exp(-max(past, 0.0) / mix(1.4, 2.6, deadly)) * step(0.0, past);
		glow += mix(ember * 2.6, gold * 5.5, deadly) * line * beat;
		glow += ember * heat * mix(0.1, 0.42, deadly) * (0.75 + 0.5 * ragged) * beat;
		dark *= strength;
		glow *= strength;
	}
	if (strength > 0.0 && front < 99999.0) {
		vec3 way = normalize(at - CAMERA_POSITION_WORLD);
		glow += mix(ember * 0.38, ember * 0.95, deadly) * embers(CAMERA_POSITION_WORLD, way, length(seen),
			mix(1.4, 2.2, deadly)) * strength * beat;
	}

	// The one who watches stays to be seen, wherever they stand.
	float own = 1.0 - smoothstep(0.55, 1.2, length(at.xz - hero.xz));
	own *= smoothstep(0.06, 0.2, at.y - hero.y) * (1.0 - smoothstep(2.4, 2.9, at.y - hero.y));
	dark *= 1.0 - 0.8 * own;
	glow *= 1.0 - 0.8 * own;

	// Past the front the screen itself is drawn in: dark from the edges, in slow streaks that run to the middle.
	if (beyond > 0.0) {
		vec2 from = (SCREEN_UV - 0.5) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
		float out_by = length(from) / length(vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0) * 0.5);
		vec2 way = from / max(length(from), 0.001);
		float streak = textureLod(noise_tex, way * 0.9 + vec2(out_by * 0.22 + clock * 0.13), 0.0).r;
		float shade = smoothstep(0.18, 0.92, out_by + (streak - 0.5) * 0.5) * beyond * mix(0.72, 0.96, deadly);
		dark = mix(dark, 1.0, shade);
		glow *= 1.0 - shade * 0.8;
	}

	float lum = max(glow.r, max(glow.g, glow.b));
	float cover = clamp(max(dark, lum * 1.4), 0.0, 1.0);
	// Black with a last breath of red in it, never grey.
	ALBEDO = (glow + vec3(0.0035, 0.0017, 0.0012) * dark) / max(cover, 0.001);
	ALPHA = cover;
}
