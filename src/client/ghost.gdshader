shader_type spatial;
// A ghostly body part: unlit light, bright at the silhouette, faint where the surface faces the camera,
// with slow bands drifting up it. presence says how much of it there is: 1 solid and glowing, 0.5 light
// you see through, 0 barely visible. The hero's arm and leg share it (Models.set_arm_presence).
render_mode unshaded, blend_premul_alpha, depth_prepass_alpha, cull_back;

uniform vec4 color : source_color = vec4(0.3, 0.85, 1.0, 1.0);
uniform float energy = 1.4;
uniform float presence : hint_range(0.0, 1.0) = 0.5;
// A burst of power through the part (the leg driving a dash): it turns solid and blazes.
uniform float surge : hint_range(0.0, 1.0) = 0.0;
// How much of the part is shown at all, 0 to 1 (the ghost hand that flies off with the polearm is 0 until then).
uniform float fade : hint_range(0.0, 1.0) = 1.0;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	if (fade < 0.01) {
		discard;
	}
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float bands = 0.5 + 0.5 * sin(local_pos.y * 70.0 - TIME * 3.0 + sin(local_pos.x * 45.0 + TIME * 1.3) * 1.5);
	float flicker = 0.85 + 0.15 * sin(TIME * 11.0 + local_pos.y * 9.0);
	// Below a half the light fades out; above it the part takes on a body and hides what is behind.
	float faded = mix(0.07, 1.0, clamp(presence * 2.0, 0.0, 1.0));
	float solid = max(clamp(presence * 2.0 - 1.0, 0.0, 1.0), surge);
	float light = (0.18 + 0.9 * edge) * (0.65 + 0.35 * bands) * faded;
	float body = (0.72 + 1.7 * edge) * (0.78 + 0.34 * bands);  // over 1 at the rim: it blooms
	ALBEDO = color.rgb * energy * mix(light, body, solid) * flicker * (1.0 + 2.2 * surge) * fade;
	ALPHA = solid * fade;
}
