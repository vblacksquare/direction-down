// A lump of smoke, dust or steam of FxMotes: a soft ragged disc facing the camera, lit like a ball, that grows as it
// slows and thins away. Instance: basis x its speed, y (rise, drag, heat), z (size at first, at last, seed), custom
// (born, life). COLOR.a: how thick.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform, specular_disabled,
	diffuse_lambert_wrap;

uniform float now = 0.0;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;

varying float age;
varying float seed;
varying float heat;
varying float radius;
varying vec2 place;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	float t = now - INSTANCE_CUSTOM.x;
	float life = max(INSTANCE_CUSTOM.y, 0.001);
	age = t / life;
	seed = MODEL_MATRIX[2].z;
	heat = MODEL_MATRIX[1].z;
	place = VERTEX.xy * 2.0;
	radius = 0.0;
	if (t < 0.0 || age >= 1.0) {
		VERTEX = vec3(0.0);
	} else {
		float drag = max(MODEL_MATRIX[1].y, 0.01);
		vec3 at = MODEL_MATRIX[3].xyz + MODEL_MATRIX[0].xyz * ((1.0 - exp(-drag * t)) / drag)
			+ vec3(0.0, 0.5 * MODEL_MATRIX[1].x * t * t, 0.0);
		float grown = 1.0 - (1.0 - age) * (1.0 - age);
		float size = mix(MODEL_MATRIX[2].x, MODEL_MATRIX[2].y, grown);
		radius = size * 0.5;
		float turn = seed + t * (fract(seed) - 0.5) * 1.4;
		vec2 corner = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy;
		VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz + vec3(corner * size, 0.0);
	}
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float ragged = noise(place * 2.2 + seed) * 0.65 + noise(place * 5.0 + seed * 1.7) * 0.35;
	float shape = 1.0 - smoothstep(0.35, 1.0, length(place) + (ragged - 0.5) * 0.8);
	float fade = smoothstep(0.0, 0.07, age) * (1.0 - age) * (1.0 - age * 0.5);
	// Thinned where it cuts into what is behind it, so that the ground draws no hard line through it.
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, textureLod(depth_texture, SCREEN_UV, 0.0).r, 1.0);
	float soft = clamp((VERTEX.z - behind.z / behind.w) / max(radius * 0.6, 0.05), 0.0, 1.0);
	ALPHA = clamp(COLOR.a * shape * fade * soft * 1.3, 0.0, 1.0);
	ALBEDO = COLOR.rgb * (0.8 + 0.4 * ragged);
	float hot = clamp(1.0 - age * 3.5, 0.0, 1.0);
	EMISSION = COLOR.rgb * heat * hot * hot;
	// A ball's normals: light falls on one side of it.
	NORMAL = normalize(vec3(place.x * 0.8, -place.y * 0.8, 1.0));
	ROUGHNESS = 1.0;
}
