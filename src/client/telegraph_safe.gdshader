// The red of a telegraphed attack with dry circles cut out of it (a telegraph's "safe"): nothing is drawn in them.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 color : source_color;
// x, z, radius of each circle, in world space; a radius of 0 ends the list.
uniform vec3 safe[24];

varying vec2 flat_at;

void vertex() {
	flat_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	for (int i = 0; i < 24; i++) {
		if (safe[i].z <= 0.0) {
			break;
		}
		if (distance(flat_at, safe[i].xy) <= safe[i].z) {
			discard;
		}
	}
	ALBEDO = color.rgb;
	ALPHA = color.a;
}
