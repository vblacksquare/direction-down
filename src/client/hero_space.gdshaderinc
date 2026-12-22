// The space the hero's ghostly parts are made of: a band of the Milky Way in cyan. Shared by his head
// (face_space.gdshader), the neck, where it runs down into the body in veins (neck_space.gdshader), the arm,
// the leg and the flying hand (ghost.gdshader), the slick he slides on (ghost_slick.gdshader) and the hair,
// dusted with its stars (hair.gdshader).
// rest is a point of the model in its rest pose (CUSTOM0, see Models.with_rest_positions), so nothing here
// swims over the body when it is animated.

const vec3 SPACE_GLOW = vec3(0.3, 0.85, 1.0);  // the ghost colour, linear like everything here
const vec3 SPACE_HEAD = vec3(0.0, 1.6, 0.02);  // the middle of the head, rest pose
const float SPACE_JAW = 1.478;  // rest height where the veil over the head ends and the skin takes over

float space_hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float space_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
			mix(mix(space_hash(i), space_hash(i + vec3(1.0, 0.0, 0.0)), f.x),
					mix(space_hash(i + vec3(0.0, 1.0, 0.0)), space_hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
			mix(mix(space_hash(i + vec3(0.0, 0.0, 1.0)), space_hash(i + vec3(1.0, 0.0, 1.0)), f.x),
					mix(space_hash(i + vec3(0.0, 1.0, 1.0)), space_hash(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

// A hard step with a one-pixel soft edge: the cel look.
float space_cel(float x, float edge) {
	float w = max(fwidth(x), 0.001) * 1.5;
	return smoothstep(edge - w, edge + w, x);
}

// Which way into space a point of the surface looks. to_eye points at the camera, in the model's space; place,
// the point's own place from the middle of its part of the body, widens the view, so the sky slides behind
// the surface as the hero turns.
vec3 space_direction(vec3 place, vec3 to_eye) {
	return normalize(place * 2.6 - normalize(to_eye));
}

// Stars scattered on the sphere of directions, at most one in each cell of a grid of the given density;
// rarity is the share of cells left empty.
vec3 space_stars(vec3 d, float density, float rarity, float size, float seed) {
	vec3 c = vec3(0.0);
	vec3 id = floor(d * density);
	for (int k = 0; k < 27; k++) {
		vec3 o = id + vec3(float(k % 3 - 1), float((k / 3) % 3 - 1), float(k / 9 - 1));
		float h = space_hash(o + seed);
		if (h < rarity) {
			continue;
		}
		vec3 star = o + 0.2 + 0.6 * vec3(space_hash(o + 1.7), space_hash(o + 5.1), space_hash(o + 9.3));
		if (abs(length(star) - density) > 0.5) {  // off the sphere: another cell would draw it stretched
			continue;
		}
		float away = length(normalize(star) - d) * density;
		float big = (h - rarity) / (1.0 - rarity);
		float r = size * (0.4 + big * big);
		float twinkle = 0.75 + 0.25 * sin(TIME * 2.0 + h * 90.0);
		c += mix(vec3(0.25, 0.8, 1.0), vec3(0.6, 0.94, 1.0), fract(h * 57.0)) * twinkle
				* (1.0 - smoothstep(r, r * 1.35 + 0.01, away) + 0.22 * exp(-away * away / (r * r * 9.0)));
	}
	return c;
}

// The sky in a direction.
vec3 hero_space(vec3 d) {
	vec3 warp = vec3(space_noise(d * 2.3 + TIME * 0.02), space_noise(d * 2.3 + 5.2), space_noise(d * 2.3 + 9.7 - TIME * 0.015)) - 0.5;
	vec3 q = d + warp * 0.55;
	float cloud = space_noise(q * 3.2) * 0.6 + space_noise(q * 7.0) * 0.28 + space_noise(q * 15.0) * 0.12;
	float dust = space_noise(q * 2.7 + 13.0) * 0.65 + space_noise(q * 6.5 + 4.0) * 0.35;
	// the band of the galaxy, across the face from one temple to the other side of the jaw, split by a dark lane
	float x = dot(d, normalize(vec3(0.62, 0.78, -0.1))) + (cloud - 0.5) * 0.16;
	float band = exp(-x * x * 38.0);
	float lane = smoothstep(0.02, 0.09, abs(x + 0.015 + (dust - 0.5) * 0.13));
	vec3 c = vec3(0.001, 0.005, 0.01) + SPACE_GLOW * vec3(0.03, 0.12, 0.17) * exp(-x * x * 9.0);
	c += (SPACE_GLOW * vec3(0.4, 0.58, 0.64) * band + vec3(0.2, 0.34, 0.38) * exp(-x * x * 150.0))
			* mix(0.1, 1.0, lane) * (0.5 + cloud);
	c += space_stars(d, 15.0, 0.9, 0.09, 5.0) + space_stars(d, 34.0, 0.72, 0.13, 8.0) * (0.12 + band);
	return c;
}

// Over 0 where the skin at the neck has turned into space: a ragged edge under the jaw and veins that run
// down from it, thinning out on the chest.
float space_on_neck(vec3 rest) {
	// from the head: down from the jaw and out from the neck
	float away = max(0.0, SPACE_JAW - rest.y) + max(0.0, length(rest.xz - vec2(0.0, 0.02)) - 0.085) * 0.7;
	vec3 bend = vec3(space_noise(rest * 34.0), space_noise(rest * 34.0 + 7.0), space_noise(rest * 34.0 + 3.0)) - 0.5;
	float vein = 0.1 - away * 0.62 - abs(space_noise(rest * vec3(27.0, 9.0, 27.0) + bend * 0.9) - 0.5);
	return max(0.022 - away + (space_noise(rest * 26.0) - 0.5) * 0.03, vein * 0.12);
}

// Every ghostly part of the hero fades by the same rule. presence: 1 hides what is behind it, 0 is barely
// there. The sky thins out evenly; the glowing edge goes slower, so the outline is the last thing to vanish.
float space_opacity(float presence) {
	return mix(0.04, 1.0, presence);
}

float space_edge_light(float presence) {
	return mix(0.25, 1.0, presence);
}

// A part of the body in premultiplied colour and alpha: the sky in direction d with a rim of ghost light.
// facing is dot(normal, view); surge (0 to 1) turns the part solid and makes it blaze.
vec4 space_part(vec3 d, float facing, float presence, float surge) {
	float edge = 1.0 - clamp(facing, 0.0, 1.0);
	float opacity = max(space_opacity(presence), surge);
	float light = max(space_edge_light(presence), surge);
	vec3 rim = SPACE_GLOW * (0.1 * space_cel(edge, 0.56) + 0.5 * space_cel(edge, 0.77));
	vec3 blaze = SPACE_GLOW * surge * (0.35 + 0.9 * edge);
	return vec4(hero_space(d) * opacity * (1.0 + 1.5 * surge) + rim * light * (1.0 + surge) + blaze, opacity);
}

// The skin turned into space at the neck, premultiplied: the sky with a glowing lip. inside: space_on_neck.
vec4 space_neck(vec3 d, float inside, float presence) {
	float lip = 1.0 - smoothstep(0.0, 0.006, inside);
	float opacity = space_opacity(presence);
	return vec4(hero_space(d) * opacity + SPACE_GLOW * 0.6 * lip * space_edge_light(presence), opacity);
}

// True for a point the camera sees only through the head: the way from it to the eye crosses the skull, taken
// for an ellipsoid (scale 1: just inside the veil). The head is see-through, and the hair, the neck and the
// veil's own folds on its far side should not fill it.
bool space_behind_head(vec3 rest, vec3 to_eye, float scale) {
	vec3 size = vec3(0.092, 0.16, 0.122) * scale;
	vec3 from = (rest - vec3(0.0, 1.615, 0.012)) / size;
	vec3 way = normalize(to_eye / size);
	float along = max(-dot(from, way), 0.0);  // to the point of the way nearest to the middle
	return length(from + way * along) < 1.0;
}

// The hair, along 0 at the scalp to 1 at the tip: the ghost light it takes on towards the tips (0 to 1) ...
float space_hair_tip(vec3 rest, float along) {
	return smoothstep(0.55, 1.0, along + (space_noise(rest * 40.0) - 0.5) * 0.22);
}

// ... and the star dust caught in it.
vec3 space_hair_dust(vec3 rest) {
	vec3 g = rest * 170.0;
	float h = space_hash(floor(g));
	float grain = step(0.95, h) * (1.0 - smoothstep(0.22, 0.4, length(fract(g) - 0.5)));
	return vec3(0.6, 0.93, 1.0) * grain * (0.6 + 0.4 * sin(TIME * 2.0 + h * 900.0));
}
