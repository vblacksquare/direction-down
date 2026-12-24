shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
// Embers the mage leaves in the air (mage_wake.gd): one instance each. MODEL_MATRIX[3]: where it came off, MODEL_MATRIX[0]:
// how fast, m/s; INSTANCE_CUSTOM: when, by the same clock as `time`, and three random numbers.

#include "mage_common.gdshaderinc"

uniform float time = 0.0;

varying flat vec4 own;
varying flat float age;

void vertex() {
	vec2 corner = VERTEX.xy;  // across -1 to 1, up 0 to 1
	own = INSTANCE_CUSTOM;
	float t = max(time - own.x, 0.0);
	age = t / mix(0.45, 1.7, own.y * own.y);
	vec3 speed = MODEL_MATRIX[0].xyz;
	// The air stops it, its own heat lifts it.
	float drag = 2.4;
	vec3 whirl = vec3(sin(t * 5.0 + own.z * 40.0), 0.0, cos(t * 4.3 + own.w * 40.0));
	vec3 at = MODEL_MATRIX[3].xyz + speed * (1.0 - exp(-drag * t)) / drag + vec3(0.0, 0.65 * t, 0.0) + whirl * 0.16 * t;
	vec3 now = speed * exp(-drag * t) + vec3(0.0, 0.65, 0.0) + whirl.zyx * vec3(1.0, 0.0, -1.0) * 0.6;
	vec3 look = normalize(at - INV_VIEW_MATRIX[3].xyz);
	vec3 up = normalize(now - look * dot(now, look) + vec3(0.0, 0.001, 0.0));
	float wide = mix(0.010, 0.024, own.z * own.w) * (1.0 - age * 0.6) * step(age, 1.0) * smoothstep(0.4, 3.5, distance(at, INV_VIEW_MATRIX[3].xyz));
	float tall = wide * 2.2 + length(now) * 0.028 * step(0.0001, wide);
	VERTEX = (VIEW_MATRIX * vec4(at + normalize(cross(up, look)) * VERTEX.x * wide + up * (VERTEX.y - 0.5) * tall, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	UV = vec2(corner.x, corner.y * 2.0 - 1.0);
}

void fragment() {
	vec2 p = UV;
	if (dot(p, p) > 1.0) {
		discard;
	}
	float flicker = 0.12 * sin(time * 31.0 + own.y * 90.0);
	ALBEDO = fire_color(1.02 - age * 0.72 + flicker - 0.25 * abs(p.y));
}
