shader_type spatial;
// The layer of ghostly liquid under a sliding hero's sneakers and the trail it leaves (see ghost_slick.gd): a
// ribbon (GroundRibbon) whose outline is made here, swollen in the middle so that the soles sit in it.
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

uniform vec4 color : source_color = vec4(0.3, 0.85, 1.0, 1.0);
uniform float energy = 1.4;
// 0 to 1: the liquid welling up under the shoes.
uniform float grow : hint_range(0.0, 1.0) = 1.0;
// Where the shoes stand: metres behind the slick's front, and metres to the right of the ribbon's middle.
uniform vec2 front_shoe = vec2(0.33, -0.12);
uniform vec2 rear_shoe = vec2(1.27, 0.14);
// How high the liquid stands round the soles, metres.
uniform float thickness = 0.05;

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

// Metres to the right of the ribbon's middle where the liquid's own middle runs, from shoe to shoe.
float middle(float behind) {
	return mix(front_shoe.y, rear_shoe.y, smoothstep(front_shoe.x, rear_shoe.x, behind));
}

// Half the width of the liquid: round at the front, a pool round each shoe, thinner as it dries.
float half_width(float behind, float age) {
	float front = behind - front_shoe.x;
	float back = behind - rear_shoe.x;
	float w = 0.17 * sqrt(clamp(behind / 0.25, 0.0, 1.0)) + 0.1 * exp(-front * front * 22.0)
			+ 0.13 * exp(-back * back * 14.0);
	return w * grow * (1.0 - 0.7 * age);
}

void vertex() {
	float behind = max(UV2.y, 0.0);
	float off = (UV.y - middle(behind)) / max(half_width(behind, UV2.x), 0.01);
	VERTEX.y += thickness * grow * (1.0 - UV2.x) * max(1.0 - off * off, 0.0);
}

void fragment() {
	vec2 p = UV + 100.0;  // the hash wants positive numbers
	float age = UV2.x;
	float behind = max(UV2.y, 0.0);
	float wobble = (vnoise(p * vec2(4.0, 5.0) + vec2(0.0, TIME * 0.6)) - 0.5) * 0.14 * smoothstep(0.0, 0.5, behind);
	// How far inside the outline, metres. Drying, it also breaks up into drops.
	float inside = half_width(behind, age) - abs(UV.y - middle(behind)) + wobble * grow - 0.24 * age * vnoise(p * 9.0);
	float shape = smoothstep(0.0, max(fwidth(inside), 0.001) * 1.5, inside);
	if (shape < 0.01) {
		discard;
	}
	// Glassy liquid, cel streaks drawn out along the way, a glowing lip like the ghost leg's edge.
	float streak = vnoise(p * vec2(2.2, 17.0) + vec2(TIME * 2.5, 0.0)) * 0.6 + vnoise(p * vec2(6.0, 9.0) - vec2(0.0, TIME * 0.5)) * 0.4;
	float lip = 1.0 - smoothstep(0.018, 0.05, inside);
	float shine = cel(streak, 0.68) * smoothstep(0.05, 0.1, inside);
	vec3 c = color.rgb * mix(0.25, 0.55, cel(streak, 0.47));
	c = mix(c, color.rgb * 1.15, lip);
	c = mix(c, vec3(0.75, 0.97, 1.0) * 1.2, shine * 0.8);
	ALBEDO = c * energy * (1.0 - 0.4 * age);
	ALPHA = shape * mix(0.92, 0.6, age);
}
