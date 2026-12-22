shader_type spatial;
// A puff of the gas the hero's ghostly parts are made of (GhostGas): a camera-facing billow of cyan mist in a few
// cel bands, darker at the rim, with the stars of his space (hero_space.gdshaderinc) showing in its depth. It
// thins out where it meets the ground or a body. The particle's colour fades it in and out.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://src/client/hero_space.gdshaderinc"

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform float energy = 0.6;
uniform float softness = 0.35;  // metres over which it thins out in front of a surface

varying float seed;

void vertex() {
	seed = float(INSTANCE_ID) * 0.37;
	float size = length(MODEL_MATRIX[0].xyz);
	float spin = INSTANCE_CUSTOM.x;
	mat2 turn = mat2(vec2(cos(spin), -sin(spin)), vec2(sin(spin), cos(spin)));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	VERTEX.xy = turn * VERTEX.xy * size;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec3 q = vec3(UV * 2.6 + seed, seed * 3.1 + TIME * 0.3);
	float n = space_noise(q) * 0.6 + space_noise(q * 2.3 + 4.0) * 0.28 + space_noise(q * 5.1 + 9.0) * 0.12;
	float puff = smoothstep(1.0, 0.1, length(p) + (n - 0.5) * 1.1) * smoothstep(1.0, 0.7, length(p));
	float haze = smoothstep(0.03, 0.3, puff);
	float body = smoothstep(0.3, 0.42, puff);
	float heart = smoothstep(0.62, 0.74, puff);
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_texture, SCREEN_UV).r, 1.0);
	float soft = clamp((VERTEX.z - behind.z / behind.w) / softness, 0.0, 1.0);
	float shown = COLOR.a * soft;
	vec3 c = mix(SPACE_GLOW * vec3(0.05, 0.16, 0.24), SPACE_GLOW * vec3(0.16, 0.42, 0.5), body);
	c = mix(c, SPACE_GLOW * vec3(0.5, 0.8, 0.85), heart * 0.7);
	c += space_stars(normalize(vec3(p + seed, 1.3)), 13.0, 0.88, 0.12, 5.0) * body;
	float a = (0.25 * haze + 0.3 * body + 0.2 * heart) * shown;
	ALBEDO = c * energy * (0.35 * haze + 0.4 * body + 0.25 * heart) * shown * 1.6;
	ALPHA = a;
}
