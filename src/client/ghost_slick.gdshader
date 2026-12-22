shader_type spatial;
// The slick of ghostly liquid under a sliding hero's sneakers and the trail it leaves (see ghost_slick.gd): a flat
// ribbon on the ground whose outline is made here. UV: metres along the way (fixed to the ground, so the liquid
// stays where it was spilt) and metres across from the middle. Its surface shows the space the hero is made of. UV2: how dried up it is, 0 to 1, and metres behind
// the slick's front.
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

#include "res://src/client/hero_space.gdshaderinc"

uniform vec4 color : source_color = vec4(0.3, 0.85, 1.0, 1.0);
uniform float energy = 1.4;
// 0 to 1: the slick spreading out from under the hand that casts it.
uniform float grow : hint_range(0.0, 1.0) = 1.0;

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

void fragment() {
	vec2 p = UV + 100.0;  // the hash wants positive numbers
	float age = UV2.x;
	float behind = max(UV2.y, 0.0);
	// How far inside the outline, metres: round at the front, wider under each shoe, thinner as it dries ...
	float front = behind - 0.2;
	float back = behind - 0.8;
	float width = 0.24 * sqrt(clamp(behind / 0.3, 0.0, 1.0)) + 0.05 * exp(-front * front * 25.0)
			+ 0.08 * exp(-back * back * 11.0);
	width *= grow * (1.0 - 0.7 * age);
	float wobble = (vnoise(p * vec2(4.0, 5.0) + vec2(0.0, TIME * 0.6)) - 0.5) * 0.16 * smoothstep(0.0, 0.5, behind);
	// ... when it also breaks up into drops.
	float inside = width - abs(UV.y) + wobble * grow - 0.24 * age * vnoise(p * 9.0);
	float shape = smoothstep(0.0, max(fwidth(inside), 0.001) * 1.5, inside);
	if (shape < 0.01) {
		discard;
	}
	// The sky, wound round as the slick runs on; faint cel streaks drawn out along the way keep it liquid; a
	// glowing lip like the ghost leg's edge.
	float streak = vnoise(p * vec2(2.2, 17.0) + vec2(TIME * 2.5, 0.0)) * 0.6 + vnoise(p * vec2(6.0, 9.0) - vec2(0.0, TIME * 0.5)) * 0.4;
	float lip = 1.0 - smoothstep(0.018, 0.05, inside);
	float shine = cel(streak, 0.68) * smoothstep(0.05, 0.1, inside);
	float turn = UV.x * 0.9;
	vec3 c = hero_space(normalize(vec3(cos(turn), UV.y * 1.3, sin(turn)))) + color.rgb * 0.07 * cel(streak, 0.47);
	c = mix(c, color.rgb * 1.1, lip);
	c += color.rgb * shine * 0.25;
	ALBEDO = c * energy * (1.0 - 0.4 * age);
	ALPHA = shape * mix(0.92, 0.6, age);
}
