shader_type spatial;
// The hidden altar's door once it is open (void_altar_look.gd): a hole torn in the leaf, its rim never still, and
// through it the sky over the Threshold. The fog does not cover it: an open door is to be found.
render_mode unshaded, shadows_disabled, depth_draw_never, fog_disabled;

#include "res://mods/core/threshold_hole_look.gdshaderinc"

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
// 0 shut to 1 torn wide open.
uniform float torn_open : hint_range(0.0, 1.0) = 0.0;
uniform vec3 rim_color : source_color = vec3(0.42, 0.28, 0.78);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	// Whole turns of the noise round the rim, so that it has no seam.
	float round_it = atan(p.y, p.x) / (2.0 * PI_F);
	float torn = textureLod(noise_tex, vec2(round_it * 2.0, clock * 0.021), 0.0).r * 0.65
			+ textureLod(noise_tex, vec2(round_it * 5.0, 0.4 - clock * 0.034), 0.0).r * 0.35;
	float edge = torn_open * (1.0 - 0.34 * torn);
	// Looked at everywhere, so that the widths it takes off the screen are right at the rim too.
	vec3 sky = hole_look(normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz), vec3(0.0), 0.0);
	float depth = clamp((edge - d) / max(edge, 0.001), 0.0, 1.0);
	vec3 col = sky * smoothstep(0.0, 0.3, depth);
	col += rim_color * 0.55 * exp(-depth * 16.0);
	ALBEDO = col;
	ALPHA = smoothstep(0.0, 0.05, edge - d);
}
