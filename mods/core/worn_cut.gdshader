shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Flames, sparks and leaves of light of what heroes wear, cut out of the cards' own pictures.

uniform sampler2D paint : source_color, filter_linear_mipmap, hint_default_white;
uniform float glow = 1.5;

void fragment() {
	vec4 c = texture(paint, UV);
	ALBEDO = c.rgb * glow;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
}
