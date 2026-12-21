shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_lambert, specular_schlick_ggx;
// The water of the level: shallow, transparent, a little shimmering. One material for every pond and the river.
// Colour turns from clear teal in the shallows to deep blue; waves bend the normal (cheap sines, no textures);
// the edge is foamed where the water meets the ground (from the depth buffer); slope toward the eye adds reflection.

uniform vec3 shallow_color : source_color = vec3(0.13, 0.19, 0.17);
uniform vec3 deep_color : source_color = vec3(0.025, 0.045, 0.06);
uniform vec3 sky_color : source_color = vec3(0.45, 0.52, 0.6);
uniform float clarity = 0.9;
uniform float wave_strength = 0.35;
uniform float foam_width = 0.45;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 wave_normal(vec2 p, float t) {
	vec2 g = vec2(0.0);
	g += vec2(cos(p.x * 0.9 + t * 1.3), cos(p.y * 0.7 - t * 1.1)) * 0.5;
	g += vec2(cos((p.x + p.y) * 1.7 - t * 1.9), cos((p.x - p.y) * 1.3 + t * 1.6)) * 0.25;
	g += vec2(cos(p.x * 3.1 + p.y * 2.3 + t * 2.7), cos(p.y * 3.7 - p.x * 1.9 - t * 2.3)) * 0.12;
	return normalize(vec3(-g.x * wave_strength, 1.0, -g.y * wave_strength));
}

void fragment() {
	vec3 wn = wave_normal(world_pos.xz, TIME);
	// The normal is wanted in view space.
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);

	float depth = texture(depth_tex, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
	vec4 view_pos = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view_pos.xyz /= view_pos.w;
	float thickness = max(-view_pos.z + VERTEX.z, 0.0);

	float k = 1.0 - exp(-thickness * clarity);
	vec3 col = mix(shallow_color, deep_color, k);
	float foam = 1.0 - smoothstep(0.0, foam_width, thickness);
	float stripes = 0.6 + 0.4 * sin(world_pos.x * 5.0 + world_pos.z * 4.0 + TIME * 2.0 + thickness * 14.0);
	foam *= stripes;
	col = mix(col, vec3(0.55, 0.6, 0.62), clamp(foam * 0.6, 0.0, 1.0));

	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = col;
	ALPHA = clamp(mix(0.62, 0.96, k) + fresnel * 0.2 + foam * 0.3, 0.0, 1.0);
	ROUGHNESS = 0.04;
	METALLIC = 0.0;
	SPECULAR = 1.0;
	// A dark mirror: the sky shows in it at a low angle.
	EMISSION = sky_color * fresnel * 0.4;
}
