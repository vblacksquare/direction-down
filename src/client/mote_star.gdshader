// A flash of FxMotes: a hot middle with rays of uneven length, different for every seed, facing the camera. Instance:
// basis y (size, seed), custom (born, life). VERTEX.xy: -0.5 to 0.5.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform, fog_disabled;

uniform float now = 0.0;
// Metres towards the camera, so that the muzzle does not hide half of it.
uniform float nearer = 0.12;

varying float age;
varying float seed;
varying vec2 place;

float hash(float p) {
	return fract(sin(p * 127.1) * 43758.5453);
}

void vertex() {
	float t = now - INSTANCE_CUSTOM.x;
	float life = max(INSTANCE_CUSTOM.y, 0.001);
	age = t / life;
	seed = MODEL_MATRIX[1].y;
	place = VERTEX.xy * 2.0;
	if (t < 0.0 || age >= 1.0) {
		VERTEX = vec3(0.0);
	} else {
		float size = MODEL_MATRIX[1].x * (0.75 + 0.25 * smoothstep(0.0, 0.4, age));
		vec3 middle = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
		middle -= normalize(middle) * min(nearer, length(middle) * 0.5);
		VERTEX = middle + vec3(VERTEX.xy * size, 0.0);
	}
}

void fragment() {
	float r = length(place);
	float angle = atan(place.y, place.x + 0.00001) + seed;
	float count = 4.0 + floor(hash(seed) * 4.0);
	float turn = angle / TAU * count;
	float ray = floor(mod(turn, count));
	float reach = mix(0.45, 1.0, hash(seed + ray * 7.3));
	float thin = 1.0 - abs(fract(turn) - 0.5) * 2.0;
	float spike = pow(clamp(thin, 0.0, 1.0), 3.0 + 9.0 * clamp(r, 0.0, 1.0)) * (1.0 - smoothstep(reach * 0.35, reach, r));
	float core = exp(-r * r * 22.0);
	float fade = 1.0 - age * age;
	ALBEDO = (COLOR.rgb * (spike * 2.6 + exp(-r * r * 7.0) * 0.6) + vec3(2.4) * core) * fade * COLOR.a;
}
