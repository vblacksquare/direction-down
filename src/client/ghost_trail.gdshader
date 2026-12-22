shader_type spatial;
// The ghostly liquid behind a thrown weapon (see ghost_trail.gd): ribbons turned to the camera whose outline is
// made here, filled with the same space as the hero's arm (hero_space.gdshaderinc). VERTEX is the middle of the
// ribbon in the world, NORMAL the way it runs. UV: metres flown, and across, -1 to 1. UV2: half the width in
// metres, and the age, 0 to 1.
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
#include "res://src/client/hero_space.gdshaderinc"

uniform float seed = 0.0;

// The ribbon is this much wider than the liquid, with room for its wobble.
const float MARGIN = 1.6;
const float THINNEST = 0.0035;  // half the width over the distance to the camera: it stays visible far away
// The galaxy's band in hero_space lies across this axis.
const vec3 BAND_AXIS = vec3(0.6193, 0.7791, -0.0999);

float ripple(float x, float y) {
	return space_noise(vec3(x + 100.0, y + 100.0, seed));
}

void vertex() {
	vec3 way = normalize(NORMAL);
	vec3 to_eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz - VERTEX;
	vec3 side = cross(way, to_eye);
	side = length(side) > 0.0001 ? normalize(side) : vec3(1.0, 0.0, 0.0);
	float taper = clamp(UV2.x / 0.05, 0.0, 1.0);  // it stays sharp at the blade
	VERTEX += side * UV.y * MARGIN * max(UV2.x, length(to_eye) * THINNEST * taper);
}

void fragment() {
	float along = UV.x;
	float age = UV2.y;
	float a = UV.y * MARGIN;  // across, in half-widths of the liquid
	// Lumps stay where they were torn off; ageing, it thins between them until only drops are left.
	float lumps = ripple(along * 1.9, 3.0);
	float edge = ripple(along * 6.0, a * 1.2 + TIME * 4.0);
	float radius = 0.6 + 0.6 * lumps + 0.4 * (edge - 0.5);
	radius -= age * age * (0.35 + 1.3 * ripple(along * 3.4, 9.0));
	float inside = radius - abs(a);
	float shape = smoothstep(0.0, max(fwidth(inside), 0.001) * 1.5, inside);
	if (shape < 0.01) {
		discard;
	}
	// The sky drawn out along the flight, a glowing lip, and bright streaks where the liquid is fresh.
	vec3 u = normalize(cross(BAND_AXIS, vec3(0.0, 0.0, 1.0)));
	float turn = along * 0.7 + seed;
	vec3 sky = hero_space(normalize(u * cos(turn) + cross(BAND_AXIS, u) * sin(turn) + BAND_AXIS * a * 0.7));
	float lip = 1.0 - smoothstep(0.08, 0.2, inside);
	float streak = space_cel(ripple(along * 1.3, a * 4.0 + 20.0), 0.64) * (1.0 - age);
	vec3 c = sky * 1.15 + SPACE_GLOW * 0.95 * lip;
	c = mix(c, vec3(0.75, 0.97, 1.0) * 1.3, streak * 0.8);
	ALBEDO = c * (1.0 - 0.3 * age);
	ALPHA = shape * mix(0.9, 0.45, age);
}
