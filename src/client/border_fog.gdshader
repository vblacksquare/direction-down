shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The fog wall at the border of the playable map: layers of vertical curtains standing round it. Dense at the
// ground, thinning out upward, drifting slowly (cheap sine noise, no textures). Soft where it meets the ground
// (from the depth buffer) and fading out right in front of the camera, so a player walks into it, not through
// a sheet.

uniform vec3 color : source_color = vec3(0.6, 0.65, 0.7);
uniform float opacity = 0.5;
uniform float base_y = -10.0;
uniform float height = 70.0;
uniform float seed = 0.0;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float wisps(vec2 p, float t) {
	float n = 0.0;
	n += sin(p.x * 0.045 + t * 0.07 + seed) * 0.5;
	n += sin(p.x * 0.11 - p.y * 0.07 + t * 0.11 + seed * 1.7) * 0.3;
	n += sin(p.x * 0.23 + p.y * 0.15 - t * 0.17 + seed * 2.3) * 0.2;
	return n * 0.5 + 0.5;
}

void fragment() {
	float h = clamp((world_pos.y - base_y) / height, 0.0, 1.0);
	float vertical = 1.0 - smoothstep(0.25, 1.0, h);
	float along = world_pos.x + world_pos.z;
	float n = wisps(vec2(along, world_pos.y), TIME);
	float depth = texture(depth_tex, SCREEN_UV).r;
	// The OpenGL renderer's depth buffer runs from -1 to 1, the others' from 0 to 1.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#endif
	vec4 view_pos = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view_pos.xyz /= view_pos.w;
	float soft = clamp((VERTEX.z - view_pos.z) / 8.0, 0.0, 1.0);
	float near = smoothstep(3.0, 25.0, length(world_pos - CAMERA_POSITION_WORLD));
	ALBEDO = color;
	ALPHA = opacity * vertical * mix(0.55, 1.0, n) * soft * near;
}
