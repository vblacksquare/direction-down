shader_type spatial;
// The light left in the seams of the ancients' machines: uneven along its length, most of it dead, breathing
// slowly out of step from place to place.

uniform vec3 glow_color : source_color = vec3(1.0, 0.42, 0.1);
uniform float glow_energy = 2.4;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float along = world_pos.x * 0.9 + world_pos.y * 0.7 + world_pos.z * 1.1;
	float patches = 0.5 + 0.5 * sin(along * 1.3) * sin(along * 0.37 + 1.7);
	float breath = 0.75 + 0.25 * sin(TIME * 0.7 + along * 0.15);
	float alive = smoothstep(0.25, 0.6, patches);
	ALBEDO = vec3(0.05, 0.035, 0.03);
	ROUGHNESS = 0.7;
	EMISSION = glow_color * glow_energy * (0.06 + 0.94 * alive) * breath;
}
