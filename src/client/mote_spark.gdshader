// A spark of FxMotes: a streak from where it was a moment ago to where it is, turned to the camera. It leaves white-hot
// and cools to its colour. Instance: basis x its speed, y (gravity, drag, seconds of tail), z (width), custom (born,
// life). VERTEX.x: -1 the tail, 0 the head.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform, fog_disabled;

uniform float now = 0.0;

varying float age;
varying vec2 place;

vec3 flown(vec3 from, vec3 speed, float gravity, float drag, float t) {
	return from + speed * ((1.0 - exp(-drag * t)) / drag) + vec3(0.0, -0.5 * gravity * t * t, 0.0);
}

void vertex() {
	float t = now - INSTANCE_CUSTOM.x;
	float life = max(INSTANCE_CUSTOM.y, 0.001);
	age = t / life;
	place = UV;
	if (t < 0.0 || age >= 1.0) {
		VERTEX = vec3(0.0);
	} else {
		vec3 from = MODEL_MATRIX[3].xyz;
		vec3 speed = MODEL_MATRIX[0].xyz;
		float gravity = MODEL_MATRIX[1].x;
		float drag = max(MODEL_MATRIX[1].y, 0.01);
		float tail = MODEL_MATRIX[1].z;
		vec3 head = flown(from, speed, gravity, drag, t);
		vec3 back = flown(from, speed, gravity, drag, max(t - tail, 0.0));
		vec3 along = head - back;
		// Never shorter than it is wide, or a spark that has stopped would vanish.
		float wide = MODEL_MATRIX[2].x * (1.0 - age * 0.6);
		float long_now = length(along);
		if (long_now < wide) {
			vec3 way = dot(speed, speed) > 0.0001 ? normalize(speed) : vec3(0.0, 1.0, 0.0);
			back = head - way * wide;
			along = head - back;
		}
		vec3 side = cross(along, CAMERA_POSITION_WORLD - head);
		side = dot(side, side) > 0.000001 ? normalize(side) : vec3(1.0, 0.0, 0.0);
		vec3 at = head + along * VERTEX.x + side * VERTEX.y * wide;
		VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	}
}

void fragment() {
	float across = 1.0 - abs(place.y * 2.0 - 1.0);
	float along = clamp(place.x, 0.0, 1.0);
	float cool = smoothstep(0.0, 0.45, age);
	vec3 c = mix(vec3(1.5, 1.8, 2.1), COLOR.rgb * 1.6, cool);
	float fade = 1.0 - age * age;
	ALBEDO = c * across * (0.25 + 0.75 * along) * fade * COLOR.a * 2.0;
}
