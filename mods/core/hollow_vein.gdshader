shader_type spatial;
// The thread of light along a great root (hollow_shapes.gd): swells run down it, slowly, towards the boss's hall.
// UV.x is how far along the way it lies, metres.
render_mode cull_disabled;

uniform vec3 vein_color : source_color = vec3(0.44, 0.6, 0.74);
uniform vec3 vein_hot : source_color = vec3(0.95, 0.34, 0.22);
uniform float vein_energy = 1.1;
uniform float threat = 0.0;
uniform float beat = 0.0;

void fragment() {
	float pulse = pow(max(0.5 + 0.5 * cos(6.28318 * (beat - UV.x / 46.0)), 0.0), 3.0);
	// It comes and goes along the root: nowhere a ruled line.
	float seen = smoothstep(-0.3, 1.1, sin(UV.x * 0.9) + sin(UV.x * 0.37 + 2.0));
	ALBEDO = vec3(0.07, 0.05, 0.04);
	ROUGHNESS = 0.9;
	EMISSION = mix(vein_color, vein_hot, smoothstep(0.35, 1.0, threat)) * (0.4 + 0.6 * pulse) * vein_energy * seen;
}
