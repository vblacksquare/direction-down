// A body burning away like a sheet of paper, shared by the dead body and its ink outline: holes open in
// places, their edges glow and char what is next to them, and they eat outwards until nothing is left.
// An instance's INSTANCE_CUSTOM.a is its elite index + burnt share (0..1) * BURN_SCALE (see EnemyBurn), which
// still rounds to the elite index.

const float BURN_SCALE = 0.49;

// The size of the body, metres: the holes are in proportion to it.
uniform float burn_size = 1.0;

varying flat float burnt;
varying flat float burn_kind;
varying vec3 burn_at;

float burn_hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float burn_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
			mix(mix(burn_hash(i), burn_hash(i + vec3(1.0, 0.0, 0.0)), f.x),
				mix(burn_hash(i + vec3(0.0, 1.0, 0.0)), burn_hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
			mix(mix(burn_hash(i + vec3(0.0, 0.0, 1.0)), burn_hash(i + vec3(1.0, 0.0, 1.0)), f.x),
				mix(burn_hash(i + vec3(0.0, 1.0, 1.0)), burn_hash(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

// For vertex(), which fills the varyings: the burnt share, the place on the body (`position` in the model's
// space) and a number that makes every body burn in its own way.
float burn_share(float custom) {
	return (custom - floor(custom + 0.5)) / BURN_SCALE;
}

vec3 burn_place(vec3 position, mat4 model) {
	return position * length(model[1].xyz) / burn_size;
}

float burn_seed(mat4 model) {
	return fract(dot(model[3].xz, vec2(0.37, 0.71)));
}

// In fragment(): how far this point is from the fire's edge; below zero it has burnt away.
float burn_left(vec3 at, float share, float seed) {
	vec3 p = at * (3.0 + burn_size) + vec3(seed * 17.0, seed * 5.0, seed * 11.0) + 50.0;
	float n = burn_noise(p) * 0.6 + burn_noise(p * 2.3) * 0.27 + burn_noise(p * 6.1) * 0.13;
	n = clamp((n - 0.22) / 0.56, 0.0, 1.0);
	// The fire climbs: the feet go somewhat earlier than the head.
	float when = mix(n, clamp(at.y, 0.0, 1.0), 0.25);
	return when - mix(-0.01, 1.01, share);
}
