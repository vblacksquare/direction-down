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
	float r = length(p);
	// torn into wisps: noise bent by more noise, streaming through the puff
	vec3 q = vec3(UV * 1.9 + fract(seed) * 17.0, seed + TIME * 0.35);
	vec3 bend = vec3(space_noise(q * 1.6 + 3.0), space_noise(q * 1.6 + 8.0), 0.0) - 0.5;
	q += bend * 1.5;
	float n = space_noise(q * 1.5) * 0.55 + space_noise(q * 3.4 + 4.0) * 0.3 + space_noise(q * 7.5 + 9.0) * 0.15;
	float puff = clamp((1.0 - r) * 1.15 + (n - 0.55) * 1.7, 0.0, 1.0) * smoothstep(1.0, 0.6, r);
	float haze = smoothstep(0.0, 0.5, puff);
	float body = smoothstep(0.3, 0.52, puff);
	float heart = smoothstep(0.6, 0.85, puff);
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_texture, SCREEN_UV).r, 1.0);
	float soft = clamp((VERTEX.z - behind.z / behind.w) / softness, 0.0, 1.0);
	float shown = COLOR.a * soft;
	vec3 c = mix(SPACE_GLOW * vec3(0.03, 0.12, 0.19), SPACE_GLOW * vec3(0.12, 0.34, 0.42), body);
	c = mix(c, SPACE_GLOW * vec3(0.55, 0.8, 0.85), heart * 0.6);
	c += space_stars(normalize(vec3(p * 0.8 + 0.7 * vec2(sin(seed * 9.0), cos(seed * 7.0)), 1.0)), 13.0, 0.9, 0.1, 5.0) * body * 0.8;
	float a = (0.16 * haze + 0.24 * body + 0.14 * heart) * shown;
	ALBEDO = c * a * energy * 2.6;
	ALPHA = a;
}
