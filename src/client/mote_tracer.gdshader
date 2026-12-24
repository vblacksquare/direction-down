// A tracer of FxMotes: a thin bright line running from its start to its end, turned to the camera. Instance: basis x the
// whole way, y (speed, length of the tail, width), custom (born, life, 1: fades as it lies). VERTEX.x: 0 the back end,
// 1 the front.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform, fog_disabled;

uniform float now = 0.0;

varying float age;
varying vec2 place;
varying float fades;

void vertex() {
	float t = now - INSTANCE_CUSTOM.x;
	float life = max(INSTANCE_CUSTOM.y, 0.001);
	age = t / life;
	fades = INSTANCE_CUSTOM.z;
	place = UV;
	vec3 way = MODEL_MATRIX[0].xyz;
	float whole = length(way);
	if (t < 0.0 || age >= 1.0 || whole < 0.01) {
		VERTEX = vec3(0.0);
	} else {
		float speed = MODEL_MATRIX[1].x;
		float tail = MODEL_MATRIX[1].y;
		// The first frame after the shot has it under way already.
		float run = speed * (t + 0.008);
		float head = min(run, whole);
		float back = clamp(run - tail, 0.0, whole);
		vec3 along = way / whole;
		vec3 at = MODEL_MATRIX[3].xyz + along * mix(back, head, VERTEX.x);
		vec3 side = cross(along, CAMERA_POSITION_WORLD - at);
		side = dot(side, side) > 0.000001 ? normalize(side) : vec3(1.0, 0.0, 0.0);
		// Never thinner than about a pixel and a half, or a far one breaks into dots.
		float wide = max(MODEL_MATRIX[1].z, length(CAMERA_POSITION_WORLD - at) * 0.0024);
		if (head - back < 0.001) {
			wide = 0.0;
		}
		at += side * VERTEX.y * wide;
		VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	}
}

void fragment() {
	float across = 1.0 - abs(place.y * 2.0 - 1.0);
	float core = smoothstep(0.45, 0.9, across);
	float along = clamp(place.x, 0.0, 1.0);
	float fade = mix(1.0, (1.0 - age) * (1.0 - age), fades);
	float body = mix(along * along, 1.0, fades);
	ALBEDO = (COLOR.rgb * across * 1.8 + vec3(1.4) * core) * body * fade * COLOR.a;
}
