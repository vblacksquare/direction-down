shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
// Grass, flowers and bushes of the level scatter: one mesh per kind in a MultiMesh. Vertex colour (dark at the
// root, light at the tip) times the instance colour; wind sways the upper part more than the root (sway grows
// with the vertex height); instances shrink away with distance so the edge of the scatter does not pop.

uniform float sway = 0.22;
uniform float wind_speed = 1.7;
uniform float fade_start = 55.0;
uniform float fade_end = 75.0;

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	float d = distance(base, CAMERA_POSITION_WORLD);
	float fade = 1.0 - smoothstep(fade_start, fade_end, d);
	float h = max(VERTEX.y, 0.0);
	float phase = base.x * 0.35 + base.z * 0.27;
	float gust = sin(TIME * wind_speed + phase) + 0.5 * sin(TIME * wind_speed * 2.3 + phase * 1.7);
	VERTEX.x += gust * sway * h * h;
	VERTEX.z += cos(TIME * wind_speed * 0.8 + phase) * sway * 0.6 * h * h;
	VERTEX *= fade;
}

void fragment() {
	// Vertex colours are linear (glTF). Both faces of a blade are lit like the ground under it (up-facing
	// normal): the back of a blade would otherwise be lit from below and come out nearly black.
	ALBEDO = COLOR.rgb;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 1.0;
}
