shader_type spatial;
// The image of himself a dashing hero leaves behind (see dash_trail.gd): a hollow figure of ghost light, its rim in
// cel bands with the stars of his space inside, eaten away from holes with glowing lips until nothing is left.
render_mode unshaded, blend_premul_alpha, depth_draw_always, cull_back, shadows_disabled;
#include "res://src/client/hero_space.gdshaderinc"

uniform vec4 color : source_color = vec4(0.3, 0.85, 1.0, 1.0);
// Below 1 for what lies in many layers (the hair) and would add up to a blaze.
uniform float strength : hint_range(0.0, 1.0) = 1.0;
// 1 just left behind, 0 gone.
instance uniform float left : hint_range(0.0, 1.0) = 0.0;

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Dashing ahead leaves them between his own camera and him: closer than he is they all but vanish.
	float room = smoothstep(2.7, 4.8, length(VERTEX));
	float n = space_noise(place * vec3(5.0, 8.0, 5.0) + vec3(0.0, -TIME * 1.5, 0.0)) * 0.65 + space_noise(place * 17.0) * 0.35;
	float inside = n - mix(0.85, 0.1, left);
	if (inside < 0.0 || left <= 0.0 || room <= 0.0) {
		discard;
	}
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float lip = 1.0 - smoothstep(0.0, 0.07, inside);
	vec3 look = normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz);
	vec3 c = color.rgb * (0.07 + 0.3 * space_cel(edge, 0.5) + 0.75 * space_cel(edge, 0.76));
	c += space_stars(look, 26.0, 0.86, 0.12, 5.0) * 0.6;
	c = mix(c, color.rgb * 1.3 + 0.12, lip * 0.85);
	float shown = left * room * strength;
	ALBEDO = c * shown;
	ALPHA = (0.1 + 0.22 * edge + 0.3 * lip) * shown;
}
