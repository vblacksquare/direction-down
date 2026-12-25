shader_type spatial;
// The glass of the ship's dome (ShipBayView): black space, a few stars and the planet the players have left, on fire.
// Everything is infinitely far away: it is painted by the way the eye looks through the panes, not on them. The fire
// starts at the sector the ship has shot at and eats its way over the lit and the dark side alike; behind its front
// the land is black with embers in the cracks. Flat bands and clean edges, like the rest of the world.
render_mode unshaded, shadows_disabled;

uniform vec3 land_color : source_color = vec3(0.25, 0.27, 0.2);
uniform vec3 sea_color : source_color = vec3(0.1, 0.18, 0.2);
uniform vec3 air_color : source_color = vec3(0.45, 0.55, 0.68);
uniform vec3 cloud_color : source_color = vec3(0.62, 0.67, 0.72);
uniform vec3 flame_core : source_color = vec3(1.0, 0.62, 0.16);
uniform vec3 flame_color : source_color = vec3(0.93, 0.27, 0.025);
uniform vec3 char_color : source_color = vec3(0.05, 0.035, 0.04);
uniform vec3 smoke_color : source_color = vec3(0.16, 0.105, 0.12);
// How much of the planet burns or has burned, 0 to 1.
uniform float burnt = 0.4;
// On the way home: its fires go out and it is left a dark ball of ash, 0 to 1.
uniform float dying = 0.0;
// Seconds; its own clock, so that a pause holds it.
uniform float clock = 0.0;
// Another number, other continents.
uniform float shape = 0.0;
// Where the planet hangs, and its radius in radians.
uniform vec3 planet_dir = vec3(0.56, 0.31, -0.8);
uniform float planet_radius = 0.25;
uniform vec3 sun_dir = vec3(-0.75, 0.5, 0.35);
// The panes themselves: what little of the hall's light shows in the glass, most where it is looked at aslant.
uniform vec3 glass_color : source_color = vec3(0.2, 0.3, 0.4);
// Where the shot struck, seen from the planet's middle.
uniform vec3 wound_dir = vec3(-0.22, 0.12, 1.0);

// Hashed in whole numbers: alike on every graphics card (see sky.gdshader).
float lattice(ivec3 c) {
	uint n = (uint(c.x) * 1597334673u) ^ (uint(c.y) * 3812015801u) ^ (uint(c.z) * 2798796415u);
	n *= 1597334673u;
	n ^= n >> 16u;
	n *= 2246822519u;
	n ^= n >> 13u;
	return float(n & 65535u) / 65535.0;
}

float noise3(vec3 p) {
	vec3 whole = floor(p);
	ivec3 i = ivec3(whole);
	vec3 f = p - whole;
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(lattice(i), lattice(i + ivec3(1, 0, 0)), f.x),
			mix(lattice(i + ivec3(0, 1, 0)), lattice(i + ivec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(lattice(i + ivec3(0, 0, 1)), lattice(i + ivec3(1, 0, 1)), f.x),
			mix(lattice(i + ivec3(0, 1, 1)), lattice(i + ivec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

float fbm3(vec3 p) {
	float s = 0.0;
	float a = 0.5;
	for (int k = 0; k < 4; k++) {
		s += a * noise3(p);
		// Each octave is turned, so that no two lattices run along the same lines.
		p = mat3(vec3(0.0, 0.8, 0.6), vec3(-0.8, 0.36, -0.48), vec3(-0.6, -0.48, 0.64)) * p * 2.07 + vec3(11.3, 5.7, 7.9);
		a *= 0.5;
	}
	return s / 0.9375;
}

vec3 turned(vec3 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(c * p.x + s * p.z, p.y, c * p.z - s * p.x);
}

vec3 space(vec3 dir) {
	vec3 col = mix(vec3(0.003, 0.005, 0.011), vec3(0.012, 0.019, 0.034), smoothstep(0.42, 0.75, fbm3(dir * 2.6 + 4.0)));
	vec3 p = dir * 95.0;
	vec3 cell = floor(p);
	float seed = lattice(ivec3(cell));
	if (seed > 0.965) {
		vec3 mid = cell + 0.3 + 0.4 * vec3(lattice(ivec3(cell) + 7), lattice(ivec3(cell) + 19), lattice(ivec3(cell) + 31));
		float size = mix(0.1, 0.2, fract(seed * 613.0));
		col += vec3(0.62, 0.75, 0.95) * (1.0 - smoothstep(size * 0.5, size, length(p - mid))) * mix(0.25, 1.0, fract(seed * 97.0));
	}
	return col;
}

void fragment() {
	vec3 dir = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
	vec3 way = normalize(planet_dir);
	vec3 sun = normalize(sun_dir);
	// The planet: a ball of radius 1 at `far` along `way`.
	float far = 1.0 / sin(planet_radius);
	float along = dot(dir, way) * far;
	float off = sqrt(max(far * far - along * along, 0.0));  // how near its middle the look passes
	vec3 col = space(dir);
	// What still burns, and how much of the day is left to see it by.
	vec3 flame = flame_color * (1.0 - 0.93 * dying);
	vec3 white_hot = flame_core * (1.0 - 0.97 * dying);
	float daylight = 1.0 - 0.72 * dying;

	// The air round it, alight where the fire has got to the rim.
	vec3 beside = normalize(dir * along - way * far + vec3(0.0, 0.0001, 0.0));
	float halo = exp(-max(off - 1.0, 0.0) * 13.0) * step(0.0, along);
	float rim_fire = smoothstep(0.3, 0.75, burnt + 0.35 * (dot(beside, normalize(wound_dir)) - 0.1)
			+ 0.25 * (noise3(beside * 3.0 + clock * 0.05) - 0.5));
	vec3 rim = mix(air_color * (0.16 + 0.7 * smoothstep(-0.3, 0.7, dot(beside, sun))), flame * 0.9, rim_fire);
	// A dead planet has no air of its own left: only a thin cold edge where the far sun still finds it.
	rim = mix(rim, vec3(0.07, 0.11, 0.2) * (0.08 + 0.9 * smoothstep(-0.2, 0.9, dot(beside, sun))), dying);
	halo *= 1.0 - 0.45 * dying;

	if (off < 1.0 && along > 0.0) {
		vec3 n = normalize(dir * (along - sqrt(max(1.0 - off * off, 0.0))) - way * far);
		vec3 ground = turned(n, clock * 0.004) + shape;
		float height = fbm3(ground * 2.3);
		float is_land = smoothstep(0.49, 0.505, height);
		vec3 body = mix(sea_color, land_color * mix(0.72, 1.12, smoothstep(0.55, 0.68, height)), is_land);
		vec3 drift = turned(n, clock * 0.007) * vec3(1.6, 3.4, 1.6) + shape * 1.7;
		float cloud = smoothstep(0.56, 0.6, fbm3(drift + 0.6 * height));
		body = mix(body, cloud_color, cloud * 0.8);
		float day = dot(n, sun);
		float light = 0.05 + 0.4 * smoothstep(-0.12, -0.04, day) + 0.45 * smoothstep(0.16, 0.24, day);
		light *= daylight;
		body *= light;

		// How long the fire has been here: below 0 not yet. It runs ahead over land and lags over the sea.
		float from_wound = acos(clamp(dot(n, normalize(wound_dir)), -1.0, 1.0)) / PI;
		float ragged = fbm3(ground * 5.0) - 0.5;
		float fire = burnt * 1.12 - from_wound * 1.25 + ragged * 0.34 + (is_land - 0.5) * 0.05;
		// Single fires far ahead of the front.
		float ahead = smoothstep(0.69, 0.71, noise3(ground * 9.0)) * smoothstep(-0.3, -0.05, fire);
		float behind = smoothstep(0.0, 0.012, fire);
		float cracks = 1.0 - smoothstep(0.012, 0.034, abs(fbm3(ground * 8.0 + 3.0) - 0.5));
		float beat = 0.8 + 0.2 * sin(clock * 0.8 + ragged * 30.0);
		vec3 burned = char_color * (0.4 + light);
		burned = mix(burned, flame * 1.5 * beat, cracks * (0.35 + 0.65 * exp(-max(fire, 0.0) * 4.0)));
		// Smoke drifts over what has burned.
		float smoke = smoothstep(0.52, 0.57, fbm3(drift * 1.3 + vec3(clock * 0.012, 0.0, 0.0)));
		burned = mix(burned, smoke_color * (0.35 + light), smoke * smoothstep(0.03, 0.12, fire) * 0.85);
		burned = mix(burned, vec3(0.016, 0.019, 0.028) * (0.35 + 1.1 * light) + burned * 0.18, dying);
		body = mix(body, burned, behind);
		body = mix(body, flame * 1.8 * beat, ahead * (1.0 - behind));
		// The front itself: a white-hot line in a band of flame, and its light on the land before it.
		float flicker = noise3(ground * 22.0 + vec3(0.0, clock * 0.5, 0.0));
		float band = 1.0 - smoothstep(0.02, 0.05 + 0.03 * flicker, abs(fire - 0.012));
		float core = 1.0 - smoothstep(0.004, 0.02, abs(fire - 0.008));
		body += flame * 0.5 * exp(-abs(fire) * 11.0);
		body = mix(body, flame * 2.4, band);
		body = mix(body, white_hot * 3.4, core);
		// The hole the shot has left glows on.
		body = mix(body, mix(flame * 2.0, white_hot * 2.6, 1.0 - smoothstep(0.004, 0.016, from_wound + ragged * 0.05)),
				(1.0 - smoothstep(0.018, 0.026, from_wound + ragged * 0.05)) * beat);
		// The air lies thicker towards the rim.
		body = mix(body, rim, smoothstep(0.84, 1.0, off) * 0.6);
		col = mix(body, rim, smoothstep(0.985, 1.0, off));
	} else {
		col += rim * halo * 0.9;
	}
	float aslant = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	col += glass_color * (0.012 + 0.16 * aslant * aslant * aslant);
	ALBEDO = col;
}
