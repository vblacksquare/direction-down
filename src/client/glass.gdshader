shader_type canvas_item;
// Smoked glass for HUD strips: the blurred scene behind, darkened by a tint, with a thin light line
// along the top edge. The strip can fade out towards its ends instead of ending in a hard edge.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(0.024, 0.04, 0.1, 0.5);
// Mipmap level of the screen copy: higher is blurrier.
uniform float blur_lod = 2.5;
uniform float saturation = 1.5;
// 0: no fade, 1: fades to the right, 2: fades to the left, 3: fades to both ends.
uniform int fade_mode = 1;
// Part of the width that stays solid before the fade starts (for mode 3: on each side, from the centre).
uniform float solid = 0.72;
uniform vec4 line_color : source_color = vec4(1.0, 1.0, 1.0, 0.22);
uniform float line_px = 1.0;

void fragment() {
	vec3 behind = textureLod(screen_tex, SCREEN_UV, blur_lod).rgb;
	float luma = dot(behind, vec3(0.299, 0.587, 0.114));
	behind = max(mix(vec3(luma), behind, saturation), vec3(0.0));
	vec3 col = mix(behind, tint.rgb, tint.a);
	float line = step(UV.y, line_px * fwidth(UV.y));
	col = mix(col, line_color.rgb, line * line_color.a);
	float a = 1.0;
	if (fade_mode == 1) {
		a = 1.0 - smoothstep(solid, 1.0, UV.x);
	} else if (fade_mode == 2) {
		a = 1.0 - smoothstep(solid, 1.0, 1.0 - UV.x);
	} else if (fade_mode == 3) {
		float d = abs(UV.x - 0.5) * 2.0;
		a = 1.0 - smoothstep(solid, 1.0, d);
	}
	COLOR = vec4(col, a * COLOR.a);
}
