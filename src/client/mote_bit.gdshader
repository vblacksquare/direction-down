// A bit of FxMotes: a small box that tumbles, falls, hops once and lies. Instance: basis x its speed, y (gravity, 0,
// spin), z its size, custom (born, life, height of the floor, seed). COLOR.a: how hot it still is as it leaves.
shader_type spatial;
render_mode skip_vertex_transform, specular_schlick_ggx;

uniform float now = 0.0;

varying float age;
varying float hot;

mat3 about(vec3 axis, float angle) {
	float s = sin(angle);
	float c = cos(angle);
	vec3 t = axis * (1.0 - c);
	return mat3(vec3(c + t.x * axis.x, t.x * axis.y + s * axis.z, t.x * axis.z - s * axis.y),
		vec3(t.y * axis.x - s * axis.z, c + t.y * axis.y, t.y * axis.z + s * axis.x),
		vec3(t.z * axis.x + s * axis.y, t.z * axis.y - s * axis.x, c + t.z * axis.z));
}

void vertex() {
	float t = now - INSTANCE_CUSTOM.x;
	float life = max(INSTANCE_CUSTOM.y, 0.001);
	age = t / life;
	hot = clamp(1.0 - t * 2.5, 0.0, 1.0) * COLOR.a;
	if (t < 0.0 || age >= 1.0) {
		VERTEX = vec3(0.0);
		NORMAL = vec3(0.0, 0.0, 1.0);
	} else {
		vec3 from = MODEL_MATRIX[3].xyz;
		vec3 speed = MODEL_MATRIX[0].xyz;
		float gravity = max(MODEL_MATRIX[1].x, 0.1);
		vec3 size = MODEL_MATRIX[2].xyz;
		float seed = INSTANCE_CUSTOM.w;
		float height = max(from.y - INSTANCE_CUSTOM.z, 0.0);
		float lands = (speed.y + sqrt(max(speed.y * speed.y + 2.0 * gravity * height, 0.0))) / gravity;
		float flying = min(t, lands);
		vec3 at = from + vec3(speed.x, 0.0, speed.z) * flying;
		at.y += speed.y * flying - 0.5 * gravity * flying * flying;
		float tumble = flying;
		if (t > lands) {
			float after = t - lands;
			float up = max(gravity * lands - speed.y, 0.0) * 0.22;
			float hop = max(up * after - 0.5 * gravity * after * after, 0.0);
			float ends = 2.0 * up / gravity;
			at += vec3(speed.x, 0.0, speed.z) * 0.3 * min(after, ends);
			at.y = INSTANCE_CUSTOM.z + size.y * 0.5 + hop;
			tumble += min(after, ends) * 0.6;
		}
		vec3 axis = normalize(vec3(sin(seed * 3.1), sin(seed * 5.7) * 0.4, cos(seed * 3.1) + 0.01));
		mat3 turn = about(axis, MODEL_MATRIX[1].z * tumble + seed);
		float shrink = 1.0 - smoothstep(0.8, 1.0, age);
		VERTEX = (VIEW_MATRIX * vec4(at + turn * (VERTEX * size * shrink), 1.0)).xyz;
		NORMAL = normalize((VIEW_MATRIX * vec4(turn * NORMAL, 0.0)).xyz);
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.55;
	METALLIC = 0.35;
	EMISSION = vec3(1.0, 0.45, 0.12) * hot * 1.6;
}
