shader_type spatial;
// The light round an item lying in the world: a soft halo behind it, or (beam) a faint column over it. A quad that
// faces the camera; the halo is pushed away from it, so that it never washes out the item itself.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, world_vertex_coords;

uniform vec3 color : source_color = vec3(1.0);
uniform float strength = 0.5;
uniform vec2 size = vec2(1.6, 1.6);
uniform bool beam = false;
// Metres.
uniform float push = 0.45;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = beam ? vec3(0.0, 1.0, 0.0) : INV_VIEW_MATRIX[1].xyz;
	vec2 at = (UV - 0.5) * size * length(MODEL_MATRIX[0].xyz);
	if (!beam) {
		centre += normalize(centre - CAMERA_POSITION_WORLD) * push;
	}
	VERTEX = centre + right * at.x - up * at.y;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float breath = 0.88 + 0.12 * sin(TIME * 1.7);
	float a;
	if (beam) {
		a = pow(1.0 - p.x * p.x, 3.0) * pow(UV.y, 1.6) * smoothstep(1.0, 0.85, UV.y);
	} else {
		float d = max(1.0 - length(p), 0.0);
		a = d * d;
	}
	ALBEDO = color;
	ALPHA = a * strength * breath;
}
