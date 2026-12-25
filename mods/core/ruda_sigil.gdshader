shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// The mage's sigil on a flat square, drawn in light or in blood (RudaFx.sigil). Texture ruda_sigil.png: r its lines, g the
// shine round them.

#include "ruda_common.gdshaderinc"

uniform sampler2D sigil : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 color = vec3(0.9, 0.01, 0.03);
uniform vec3 hot = vec3(2.6, 0.25, 0.2);
// 0 to 1: how much of it is drawn, from its middle outwards; and how bright it burns.
uniform float drawn = 1.0;
uniform float strength = 1.0;
uniform float turn = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	// The outer band turns one way, what is inside it the other.
	float a = r > 0.655 ? turn : -turn * 1.6;
	vec2 q = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * p;
	vec4 t = texture(sigil, q * 0.5 + 0.5);
	float torn = texture(noise, q * 0.8 + 0.3).r;
	float there = smoothstep(0.0, 0.12, drawn * 1.35 - r - torn * 0.25);
	float line = t.r * there;
	float fresh = (1.0 - smoothstep(0.0, 0.35, drawn * 1.35 - r - torn * 0.25)) * line;
	ALBEDO = mix(color, hot, clamp(fresh + (strength - 1.0) * 0.6, 0.0, 1.0)) * mix(0.55, 1.0, line);
	ALPHA = clamp((line + t.g * 0.38 * there) * min(strength, 1.0), 0.0, 1.0);
}
