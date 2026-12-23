shader_type spatial;
// Birds circling far off (AmbientLife): a flat silhouette, not lit and not lost in the fog, or it would not be
// seen at all. The instance stands at the middle of the flock's circle.
// INSTANCE_CUSTOM: phase, radius of the circle, turns a second (in radians, either way), height off the flock's.
render_mode unshaded, fog_disabled;

uniform vec4 tint : source_color = vec4(1.0);

void vertex() {
	float scale = max(length(MODEL_MATRIX[0].xyz), 0.001);
	float a = TIME * INSTANCE_CUSTOM.z + INSTANCE_CUSTOM.x * 6.283;
	vec3 off = vec3(cos(a) * INSTANCE_CUSTOM.y, INSTANCE_CUSTOM.w + 1.5 * sin(a * 2.0 + INSTANCE_CUSTOM.x * 9.0),
		sin(a) * INSTANCE_CUSTOM.y);
	// Nose (-z) along the way it flies.
	vec3 back = -vec3(-sin(a), 0.0, cos(a)) * sign(INSTANCE_CUSTOM.z);
	vec3 side = vec3(back.z, 0.0, -back.x);
	// Long glides between a few beats.
	float beat = smoothstep(0.2, 0.8, sin(TIME * 0.6 + INSTANCE_CUSTOM.x * 17.0));
	float lift = abs(VERTEX.x) * (0.12 + 0.4 * beat * sin(TIME * 6.0 + INSTANCE_CUSTOM.x * 31.0));
	VERTEX = side * VERTEX.x + vec3(0.0, VERTEX.y + lift, 0.0) + back * VERTEX.z + off / scale;
}

void fragment() {
	ALBEDO = COLOR.rgb * tint.rgb;
}
