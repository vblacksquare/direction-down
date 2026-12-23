shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// A shape made of light (OrbitalSight): the sight's rings, its guide rays, the shot, the wall of the landing zone.
// Its height is 1 in the mesh, from -0.5 to 0.5, so that all can fade along it.

uniform vec3 color : source_color = vec3(1.0, 0.72, 0.15);
uniform float gain = 3.0;
uniform float strength = 1.0;
// 1: bright in the middle and soft at the sides, like a shaft seen through; 0: evenly lit.
uniform float soft = 1.0;
// 1: a low wall of light, thinning out upwards.
uniform float wall = 0.0;
// How much of the top fades out, and how strong the pulses running down are.
uniform float fade_top = 0.0;
uniform float flow = 0.0;
// The shot's foot: over its lowest `foot` metres it spreads out by `flare` of its radius and dies into the ground.
uniform float foot = 0.0;
uniform float flare = 0.0;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

varying float height;
// Metres above the ground at its foot (only with `foot`).
varying float up;

void vertex() {
	height = VERTEX.y + 0.5;
	up = 0.0;
	if (foot > 0.0) {
		// The mesh starts a metre under the ground (OrbitalSight._stand).
		up = height * length(MODEL_MATRIX[1].xyz) - 1.0;
		VERTEX.xz *= 1.0 + flare * pow(clamp(1.0 - up / foot, 0.0, 1.0), 3.0);
	}
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float body = mix(1.0, facing * facing, soft);
	float pulse = 0.5 + 0.5 * sin(height * 90.0 + TIME * 40.0) * sin(height * 37.0 + TIME * 23.0);
	body *= mix(1.0, 0.55 + 0.9 * pulse, flow);
	body *= 1.0 - fade_top * smoothstep(0.4, 1.0, height);
	float lines = 0.6 + 0.4 * sin(height * 60.0 - TIME * 3.0);
	float fall = clamp(1.0 - height, 0.0, 1.0);
	body *= mix(1.0, fall * fall * fall * lines, wall);
	if (foot > 0.0) {
		body *= 0.1 + 0.9 * smoothstep(0.0, foot * 0.8, up);
		// No hard line where it goes into the ground: it thins out as the ground comes close behind it.
		float depth = texture(depth_tex, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec4 seen = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, depth) * 2.0 - 1.0, 1.0);
#else
		vec4 seen = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
#endif
		body *= smoothstep(0.0, foot * 0.6, VERTEX.z - seen.z / seen.w);
	}
	ALBEDO = color * gain;
	ALPHA = clamp(body * strength, 0.0, 1.0);
}
