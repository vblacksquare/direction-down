shader_type spatial;
// The pale fire that stands over the great chest of the Frozen Reach: brightest low down and in its heart, soft at the
// edges, thinning away upwards, and gone for one who stands inside it.
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.62, 0.32);
uniform float strength = 1.0;

varying float up;

void vertex() {
	up = VERTEX.y + 0.5;
}

void fragment() {
	// Only the heart of it is seen: no edge where the air begins to glow.
	float middle = pow(abs(dot(normalize(NORMAL), VIEW)), 4.5);
	float fade = pow(max(1.0 - up, 0.0), 2.2) * smoothstep(0.0, 0.06, up);
	float near = smoothstep(2.0, 9.0, -VERTEX.z);
	// Slow knots of it climbing, never at an even step.
	float ripple = 0.78 + 0.22 * sin(up * 41.0 - TIME * 2.1 + 2.4 * sin(up * 11.0 - TIME * 0.6));
	ALBEDO = color;
	ALPHA = clamp(middle * fade * near * ripple * strength, 0.0, 1.0) * 0.6;
}
