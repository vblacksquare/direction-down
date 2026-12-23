shader_type spatial;
// The tint of a look on a body drawn as nodes (players, views): multiplies what is under it.
render_mode unshaded, blend_mul, depth_draw_never, shadows_disabled;

uniform vec3 tint : source_color = vec3(1.0);

void vertex() {
	VERTEX += NORMAL * 0.004;
}

void fragment() {
	ALBEDO = tint;
}
