shader_type spatial;
// Lightning made of ghostly liquid (see ghost_lightning.gd), the same space the hero's arm is a window into
// (hero_space.gdshaderinc): ribbons turned to the camera whose outline is made here. VERTEX is the middle of
// the ribbon, NORMAL the way it runs. UV: metres from the hand, and across, -1 to 1.
// UV2: half the width in metres, and how freely this point writhes (0 at the ends of the bolt).
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
#include "res://src/client/hero_space.gdshaderinc"

// Seconds since the strike, plus a random start so that no two bolts are alike.
uniform float clock = 0.0;
// How far from the hand the liquid has got, metres.
uniform float front = 1000.0;
// 1 as it strikes, 0 once the charge has gone out of it: the white-hot core.
uniform float charge : hint_range(0.0, 1.0) = 1.0;
// 0 to 1: it thins and breaks into drops.
uniform float dry : hint_range(0.0, 1.0) = 0.0;
// 0: a bolt, lumpy and torn; 1: an even thread (ThrowCharge).
uniform float even : hint_range(0.0, 1.0) = 0.0;
// How far the hand has moved since the strike: the near end stays on it.
uniform vec3 pull = vec3(0.0);

// The ribbon is this much wider than the liquid, with room for its wobble.
const float MARGIN = 1.7;
const float PULLED = 4.0;  // metres of the bolt that give when the hand moves
const float THINNEST = 0.004;  // half the width over the distance to the camera: a far bolt stays visible

// The galaxy's band in hero_space lies across this axis.
const vec3 BAND_AXIS = vec3(0.6193, 0.7791, -0.0999);

varying float across;  // metres from the middle of the ribbon

float ripple(float x, float y) {
	return space_noise(vec3(x, y, 0.5));
}

// A mod's colour (alpha 0: the liquid as it is).
uniform vec4 tint : source_color = vec4(0.0);

void vertex() {
	vec3 way = normalize(NORMAL);
	vec3 at = VERTEX + pull * (1.0 - smoothstep(0.0, PULLED, UV.x));
	at += vec3(sin(UV.x * 2.3 + clock * 41.0), sin(UV.x * 3.1 - clock * 33.0), sin(UV.x * 2.7 + clock * 37.0))
			* 0.05 * UV2.y * (1.0 - dry);
	at.y -= 0.35 * dry * dry * UV2.y;  // spent, it sags
	vec3 to_eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz - at;
	vec3 side = cross(way, to_eye);
	side = length(side) > 0.0001 ? normalize(side) : vec3(1.0, 0.0, 0.0);
	float taper = clamp(UV2.x / 0.02, 0.0, 1.0);  // the tips of the branches stay sharp
	float half_width = max(UV2.x, length(to_eye) * THINNEST * taper);
	across = UV.y * half_width * MARGIN;
	VERTEX = at + side * across;
}

void fragment() {
	float along = UV.x;
	float a = UV.y * MARGIN;  // across, in half-widths of the liquid
	float left = front - along;
	if (left <= 0.0) {
		discard;
	}
	// Lumps of liquid race along it; drying, it thins between them and only drops are left.
	float lumps = ripple(along * 3.2 - clock * 14.0, clock * 2.0 + 7.0);
	float edge = ripple(along * 9.0 - clock * 20.0, a * 0.8);
	float radius = mix(0.55 + 0.75 * lumps + 0.36 * (edge - 0.5), 0.85 + 0.2 * lumps, even);
	radius *= sqrt(clamp(left / 0.4, 0.0, 1.0));
	radius -= dry * (0.35 + 1.7 * ripple(along * 4.5, 3.0));
	float inside = radius - abs(a);
	float shape = smoothstep(0.0, max(fwidth(inside), 0.001) * 1.5, inside);
	if (shape < 0.01) {
		discard;
	}
	// The sky, its galaxy running the length of the bolt and racing to the target, with a glowing lip like the
	// rim of the hero's arm ...
	vec3 u = normalize(cross(BAND_AXIS, vec3(0.0, 0.0, 1.0)));
	float turn = along * 1.5 - clock * 2.5;
	vec3 sky = hero_space(normalize(u * cos(turn) + cross(BAND_AXIS, u) * sin(turn) + BAND_AXIS * across * 5.5));
	float lip = 1.0 - smoothstep(0.07, 0.17, inside);
	vec3 c = sky * 1.15 + SPACE_GLOW * 0.9 * lip;
	// ... and a thread of lightning wandering inside it while the charge lasts.
	float wander = (ripple(along * 5.0 - clock * 30.0, 11.0) - 0.5) * 0.9;
	float thread = 1.0 - space_cel(abs(a - wander), 0.03 + 0.13 * charge);
	c = mix(c, vec3(0.8, 0.98, 1.0) * (1.8 + 1.7 * charge), thread * smoothstep(0.0, 0.3, charge));
	c = mix(c, dot(c, vec3(0.3, 0.6, 0.1)) * tint.rgb * 1.6, tint.a);
	ALBEDO = c * (1.0 - 0.35 * dry);
	ALPHA = shape * mix(0.95, 0.65, dry);
}
