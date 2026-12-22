shader_type spatial;
// Under water, second pass (UnderwaterView): adds the colour of the water itself, thicker with every metre and
// brighter towards the surface. Drawn over the whole screen.
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
#include "res://src/client/underwater.gdshaderinc"

uniform vec3 water_color : source_color = vec3(0.16, 0.3, 0.34);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	vec3 from = to_world(SCREEN_UV, 1.0, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	vec3 to = to_world(SCREEN_UV, max(texture(depth_texture, SCREEN_UV).r, 0.000001), INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	float level = lens_level(from, TIME);
	float under = 1.0 - smoothstep(level - 0.0008, level + 0.0008, from.y);
	vec3 filled = 1.0 - exp(-absorb.ggg * water_length(from, to) / max(clarity, 0.01));
	float up = normalize(to - from).y;
	ALBEDO = water_color * filled * mix(0.65, 1.35, smoothstep(-0.6, 0.7, up)) * under;
}
