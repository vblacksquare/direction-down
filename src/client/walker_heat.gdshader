// Barrels of the Walker grown hot (WalkerRig): dull red from their tips down, orange where they are hottest, laid over
// their own material. tip and root: the ends of the barrel along its mesh's z.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

uniform float heat : hint_range(0.0, 1.0) = 0.0;
uniform float tip = -0.6;
uniform float root = -0.2;

varying float along;

void vertex() {
	// 1 at the tip, 0 at the root.
	along = clamp((root - VERTEX.z) / max(root - tip, 0.001), 0.0, 1.0);
}

void fragment() {
	float h = clamp(heat * 1.35 - (1.0 - along) * 0.6, 0.0, 1.0);
	vec3 dull = vec3(0.55, 0.035, 0.01);
	vec3 bright = vec3(2.2, 0.6, 0.12);
	float facing = 0.55 + 0.45 * clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = mix(dull, bright, h * h) * h * facing;
}
