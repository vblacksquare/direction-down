shader_type spatial;
// The light round an item lying in the world: a soft halo behind it, or (beam) a faint column over it. A quad that
// faces the camera, pushed away from it, so that it never washes out the item itself; it thins out in front of the
// ground, a slope or a wall instead of ending there in a hard line.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, world_vertex_coords;

uniform vec3 color : source_color = vec3(1.0);
uniform float strength = 0.5;
uniform vec2 size = vec2(1.6, 1.6);
uniform bool beam = false;
// Metres.
uniform float push = 0.45;
// Metres over which it thins out in front of a surface.
uniform float softness = 1.5;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = beam ? vec3(0.0, 1.0, 0.0) : INV_VIEW_MATRIX[1].xyz;
	vec2 at = (UV - 0.5) * size * length(MODEL_MATRIX[0].xyz);
	vec3 away = centre - CAMERA_POSITION_WORLD;
	if (beam) {
		// Level, so that it stays on its spot.
		away.y = 0.0;
	}
	centre += away / max(length(away), 0.001) * push;
	VERTEX = centre + right * at.x - up * at.y;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float breath = 0.88 + 0.12 * sin(TIME * 1.7);
	float a;
	if (beam) {
		// Antialiasing reads UV a little outside the quad, too. Past its side edges 1 - x² is below zero, and pow() of
		// that is NaN with Direct3D (Metal gives a number): a black dot, which the glow spreads into a white bar.
		float side = clamp(1.0 - p.x * p.x, 0.0, 1.0);
		float up = clamp(UV.y, 0.0, 1.0);
		a = pow(side, 3.0) * pow(up, 1.6) * smoothstep(1.0, 0.85, up);
	} else {
		float d = max(1.0 - length(p), 0.0);
		a = d * d;
	}
	float depth = texture(depth_tex, SCREEN_UV).r;
	// The OpenGL renderer's depth buffer runs from -1 to 1, the others' from 0 to 1.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#endif
	vec4 behind = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float soft = smoothstep(0.0, max(softness, 0.001), VERTEX.z - behind.z / behind.w);
	// Added onto the picture and then blurred by the glow: never below zero, whatever a mod sets.
	ALBEDO = max(color, vec3(0.0));
	ALPHA = clamp(a * strength * breath * soft, 0.0, 1.0);
}
