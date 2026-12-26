shader_type spatial;
// The pale fire that stands over the great chest of the Frozen Reach: brightest at its foot and its middle, gone at its
// top and edges, and gone too for one who stands inside it.
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.62, 0.32);
uniform float strength = 1.0;

varying float up;

void vertex() {
	up = VERTEX.y + 0.5;
}

void fragment() {
	float middle = pow(abs(dot(normalize(NORMAL), VIEW)), 1.8);
	float fade = pow(max(1.0 - up, 0.0), 1.2) * smoothstep(0.0, 0.02, up);
	float near = smoothstep(2.0, 9.0, -VERTEX.z);
	float ripple = 0.85 + 0.15 * sin(up * 70.0 - TIME * 3.0);
	ALBEDO = color;
	ALPHA = clamp(middle * fade * near * ripple * strength, 0.0, 1.0) * 0.8;
}
