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

varying float height;

void vertex() {
	height = VERTEX.y + 0.5;
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float body = mix(1.0, facing * facing, soft);
	float pulse = 0.5 + 0.5 * sin(height * 90.0 + TIME * 40.0) * sin(height * 37.0 + TIME * 23.0);
	body *= mix(1.0, 0.55 + 0.9 * pulse, flow);
	body *= 1.0 - fade_top * smoothstep(0.4, 1.0, height);
	float lines = 0.6 + 0.4 * sin(height * 60.0 - TIME * 3.0);
	body *= mix(1.0, pow(clamp(1.0 - height, 0.0, 1.0), 3.0) * lines, wall);
	ALBEDO = color * gain;
	ALPHA = clamp(body * strength, 0.0, 1.0);
}
