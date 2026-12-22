shader_type canvas_item;
// Under water, over the finished picture and under the HUD (UnderwaterView): it sways, its colours part a little
// towards the sides and the corners darken.

uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float sway = 1.0;  // 0: the picture holds still
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

void fragment() {
	vec2 side = SCREEN_UV - 0.5;
	vec2 bend = vec2(sin(SCREEN_UV.y * 13.0 + TIME * 1.5) + 0.5 * sin(SCREEN_UV.y * 29.0 - TIME * 2.3),
			sin(SCREEN_UV.x * 11.0 - TIME * 1.2) + 0.5 * sin(SCREEN_UV.x * 23.0 + TIME * 1.9)) * 0.0016 * sway;
	// Nothing to fetch from past the edge: it holds still there.
	vec2 rim = smoothstep(vec2(0.0), vec2(0.05), SCREEN_UV) * smoothstep(vec2(0.0), vec2(0.05), 1.0 - SCREEN_UV);
	vec2 uv = SCREEN_UV + bend * rim * strength;
	vec2 split = -side * dot(side, side) * 0.008 * strength;
	vec3 c = vec3(textureLod(screen_texture, uv + split, 0.0).r, textureLod(screen_texture, uv, 0.0).g,
			textureLod(screen_texture, uv - split * 0.5, 0.0).b);
	COLOR = vec4(c * (1.0 - 0.6 * dot(side, side) * strength), 1.0);
}
