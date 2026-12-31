shader_type sky;
// The sky of the Threshold as the land is lit by it, never seen (threshold_hole.gdshader is drawn over the whole of it):
// cold blue from above, the warmth of the disk from the way of the hole and from far below. No TIME: rendered once. Its
// uniforms are those of the game's own sky, so that the air's colours reach it.

uniform vec3 zenith_color : source_color = vec3(0.16, 0.22, 0.38);
uniform vec3 horizon_color : source_color = vec3(0.2, 0.22, 0.3);
uniform vec3 ground_color : source_color = vec3(0.2, 0.14, 0.13);
uniform vec3 sun_color : source_color = vec3(1.0, 0.72, 0.45);
uniform vec3 sun_dir = vec3(0.0, 0.3, -0.95);

void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 col = mix(horizon_color, zenith_color, pow(clamp(d.y, 0.0, 1.0), 0.6));
	col = mix(col, ground_color, smoothstep(0.0, -0.5, d.y));
	float toward = max(dot(d, normalize(sun_dir)), 0.0);
	col += sun_color * (pow(toward, 4.0) * 0.5 + pow(toward, 40.0) * 1.2);
	COLOR = col;
}
