shader_type spatial;
// Lightning made of ghostly liquid (see ghost_lightning.gd): ribbons turned to the camera whose outline is made
// here. VERTEX is the middle of the ribbon, NORMAL the way it runs. UV: metres from the hand, and across, -1 to 1.
// UV2: half the width in metres, and how freely this point writhes (0 at the ends of the bolt).
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

uniform vec4 color : source_color = vec4(0.3, 0.85, 1.0, 1.0);
uniform float energy = 1.4;
// Seconds since the strike, plus a random start so that no two bolts are alike.
uniform float clock = 0.0;
// How far from the hand the liquid has got, metres.
uniform float front = 1000.0;
// 1 as it strikes, 0 once the charge has gone out of it: the white-hot core.
uniform float charge : hint_range(0.0, 1.0) = 1.0;
// 0 to 1: it thins and breaks into drops.
uniform float dry : hint_range(0.0, 1.0) = 0.0;
// How far the hand has moved since the strike: the near end stays on it.
uniform vec3 pull = vec3(0.0);

// The ribbon is this much wider than the liquid, with room for its wobble.
const float MARGIN = 1.7;
const float PULLED = 4.0;  // metres of the bolt that give when the hand moves
const float THINNEST = 0.0022;  // half the width over the distance to the camera: a far bolt stays visible

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
			mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

// A hard step with a one-pixel soft edge: the cel look.
float cel(float x, float edge) {
	float w = max(fwidth(x), 0.001) * 1.5;
	return smoothstep(edge - w, edge + w, x);
}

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
	VERTEX = at + side * UV.y * half_width * MARGIN;
}

void fragment() {
	float along = UV.x;
	float a = UV.y * MARGIN;  // across, in half-widths of the liquid
	float left = front - along;
	if (left <= 0.0) {
		discard;
	}
	vec2 p = vec2(along, a) + 50.0;  // the hash wants positive numbers
	// Lumps of liquid race along it; drying, it thins between them and only drops are left.
	float lumps = vnoise(vec2(p.x * 3.2 - clock * 14.0, clock * 2.0 + 7.0));
	float edge = vnoise(vec2(p.x * 9.0 - clock * 20.0, p.y * 0.8));
	float radius = 0.55 + 0.75 * lumps + 0.36 * (edge - 0.5);
	radius *= sqrt(clamp(left / 0.4, 0.0, 1.0));
	radius -= dry * (0.35 + 1.7 * vnoise(vec2(p.x * 4.5, 3.0)));
	float inside = radius - abs(a);
	float shape = smoothstep(0.0, max(fwidth(inside), 0.001) * 1.5, inside);
	if (shape < 0.01) {
		discard;
	}
	// Dark glassy liquid with cel streaks and a glowing lip, like the slick under a slide ...
	float streak = vnoise(vec2(p.x * 2.6 - clock * 16.0, p.y * 3.4)) * 0.6
			+ vnoise(vec2(p.x * 7.0 - clock * 9.0, p.y * 2.0)) * 0.4;
	float lip = 1.0 - smoothstep(0.16, 0.34, inside);
	vec3 c = color.rgb * mix(0.16, 0.45, cel(streak, 0.47));
	c = mix(c, color.rgb * 1.25, lip);
	c = mix(c, vec3(0.75, 0.97, 1.0) * 1.2, cel(streak, 0.72) * (1.0 - lip) * 0.6);
	// ... and a thread of lightning wandering inside it while the charge lasts.
	float wander = (vnoise(vec2(p.x * 5.0 - clock * 30.0, 11.0)) - 0.5) * 0.9;
	float thread = 1.0 - cel(abs(a - wander), 0.03 + 0.1 * charge);
	c = mix(c, vec3(0.8, 0.98, 1.0) * (1.3 + 1.2 * charge), thread * smoothstep(0.0, 0.3, charge));
	ALBEDO = c * energy * (1.0 - 0.35 * dry);
	ALPHA = shape * mix(0.95, 0.65, dry);
}
