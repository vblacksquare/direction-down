shader_type spatial;
// A shaft of cold light in the forest of the great roots (roots_view.gd): a sheet that stands up from the ground, turns
// its face to the camera round its own axis and leans a little, faint at its sides, its foot and its top.

render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 light_color : source_color = vec3(0.66, 0.8, 0.88);
uniform float strength = 0.075;
uniform float lean = 0.22;

instance uniform float seed = 0.0;

varying vec3 world_pos;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	float wide = length(MODEL_MATRIX[0].xyz);
	float tall = length(MODEL_MATRIX[1].xyz);
	vec3 up = normalize(vec3(lean, 1.0, lean * 0.5));
	vec3 side = normalize(cross(up, CAMERA_POSITION_WORLD - foot));
	world_pos = foot + side * VERTEX.x * wide + up * VERTEX.y * tall;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world_pos, 1.0);
}

void fragment() {
	float across = 1.0 - abs(UV.x - 0.5) * 2.0;
	float up = 1.0 - UV.y;
	float body = smoothstep(0.0, 1.0, across) * smoothstep(0.0, 0.06, up) * (1.0 - smoothstep(0.45, 1.0, up));
	float streak = 0.82 + 0.18 * sin(UV.x * 17.0 + seed * 40.0 + sin(UV.x * 7.0 + TIME * 0.21 + seed * 9.0) * 2.0);
	float breath = 0.75 + 0.25 * sin(TIME * 0.27 + seed * 6.28);
	// Gone close to the camera, and thinner far off where many stand behind one another.
	float away = length(CAMERA_POSITION_WORLD - world_pos);
	float near = smoothstep(5.0, 26.0, away) * (1.0 - smoothstep(180.0, 310.0, away));
	ALBEDO = light_color * strength * body * streak * breath * near;
}
