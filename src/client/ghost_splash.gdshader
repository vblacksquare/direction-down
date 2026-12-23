shader_type spatial;
// Ghostly liquid splashing off a body (see ghost_splash.gd): one quad turned to the camera, on which a blot throws
// out tongues that end in drops, tear off, and leave a ring that breaks up. Filled with the same space as the hero's
// arm (hero_space.gdshaderinc). VERTEX is the middle of the splash, UV: -1 to 1 across the quad.
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
#include "res://src/client/hero_space.gdshaderinc"

// Half the side of the quad, metres.
uniform float size = 1.4;
uniform float seed = 0.0;
// 0 to 1: how far it has been thrown out, and how far it has dried up since.
uniform float thrown : hint_range(0.0, 1.0) = 1.0;
uniform float dry : hint_range(0.0, 1.0) = 0.0;

const int TONGUES = 11;
const float NEARER = 0.25;  // metres towards the camera, so the body does not hide it

// The smaller of two distances, the corner between them filled as liquid would.
float melt(float a, float b, float k) {
	float h = max(k - abs(a - b), 0.0) / k;
	return min(a, b) - h * h * k * 0.25;
}

float roll(float i, float what) {
	return space_hash(vec3(i * 7.3 + 1.0, what * 3.1 + 2.0, seed + 5.0));
}

// A mod's colour (alpha 0: the liquid as it is).
uniform vec4 tint : source_color = vec4(0.0);

void vertex() {
	vec3 to_eye = normalize((inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz);
	vec3 side = cross(vec3(0.0, 1.0, 0.0), to_eye);
	side = length(side) > 0.001 ? normalize(side) : vec3(1.0, 0.0, 0.0);
	VERTEX = (side * UV.x + cross(to_eye, side) * UV.y) * size + to_eye * NEARER;
}

void fragment() {
	vec2 p = UV;
	float d = length(p) - 0.3 * sqrt(thrown);
	for (int i = 0; i < TONGUES; i++) {
		float n = float(i);
		float angle = (n + (roll(n, 1.0) - 0.5) * 0.9) * TAU / float(TONGUES);
		vec2 way = vec2(cos(angle), sin(angle));
		float reach = mix(0.4, 0.84, roll(n, 2.0)) * thrown * (1.0 + 0.12 * dry);
		vec2 tip = way * reach - vec2(0.0, 0.22 * dry * dry);  // it falls
		float bead = mix(0.045, 0.1, roll(n, 3.0)) * (1.0 - 0.75 * dry);
		// The neck from the blot to the drop: wide at its root, and it gives first.
		float t = clamp(dot(p, tip) / max(dot(tip, tip), 0.0001), 0.0, 1.0);
		float neck = mix(0.13, 0.02, sqrt(t)) - 0.16 * dry;
		d = melt(d, length(p - tip * t) - neck, 0.09);
		d = melt(d, length(p - tip) - bead, 0.06);
	}
	// It tears from the middle out.
	float torn = space_noise(vec3(p * 5.0, seed));
	float hole = dry * 0.62 - 0.12 + (torn - 0.5) * 0.35 * min(dry * 4.0, 1.0);
	float inside = min(-d, length(p) - hole) + (torn - 0.5) * 0.03;
	float shape = smoothstep(0.0, max(fwidth(inside), 0.001) * 1.5, inside);
	if (shape < 0.01) {
		discard;
	}
	vec3 sky = hero_space(normalize(vec3(p * 1.3 + vec2(seed, 0.3), 1.0)));
	float lip = 1.0 - smoothstep(0.015, 0.045, inside);
	// The liquid's shine: patches that lean outwards, none in the middle, where they would meet in a star.
	float from_middle = length(p);
	vec2 way = p / max(from_middle, 0.001);
	float streak = space_noise(vec3(way * 3.0 + 9.0, from_middle * 5.0 + seed));
	float shine = space_cel(streak, 0.6) * smoothstep(0.1, 0.16, from_middle) * smoothstep(0.03, 0.06, inside);
	vec3 c = sky * 1.2 + SPACE_GLOW * (0.12 + 0.9 * lip);
	c = mix(c, vec3(0.75, 0.97, 1.0) * 1.3, shine * 0.75 * (1.0 - dry));
	c = mix(c, dot(c, vec3(0.3, 0.6, 0.1)) * tint.rgb * 1.6, tint.a);
	ALBEDO = c;
	ALPHA = shape * mix(0.95, 0.7, dry);
}
