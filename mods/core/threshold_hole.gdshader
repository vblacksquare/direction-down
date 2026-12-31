shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// The black hole over the Threshold and the space round it: one quad put at the far end of the view (threshold_hole_view.gd),
// behind everything.

#include "res://mods/core/threshold_hole_look.gdshaderinc"

// How far the station is swallowed, 0 to 1.
uniform float dusk = 0.0;

void vertex() {
	// The far end of a reversed depth buffer.
	POSITION = vec4(VERTEX.xy, 0.0, 1.0);
}

void fragment() {
	vec4 far = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 0.5, 1.0);
	vec3 dir = normalize(mat3(INV_VIEW_MATRIX) * (far.xyz / far.w));
	ALBEDO = hole_look(dir, CAMERA_POSITION_WORLD, dusk);
}
