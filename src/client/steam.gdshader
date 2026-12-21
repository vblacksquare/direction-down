shader_type spatial;
// One puff of the steam rising off the hero's face (FaceSteam): a soft camera-facing wisp whose
// body is cut by streaming noise into a few cel bands. The particle's colour fades it in and out.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled;

uniform vec4 color : source_color = vec4(0.35, 0.9, 1.0, 1.0);
uniform float energy = 0.45;

varying float seed;

void vertex() {
	seed = float(INSTANCE_ID) * 0.37;
	// face the camera, keeping the particle's spin and size
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	float spin = INSTANCE_CUSTOM.x;
	mat4 facing = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	mat4 turn = mat4(vec4(cos(spin), -sin(spin), 0.0, 0.0), vec4(sin(spin), cos(spin), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * facing * turn;
	VERTEX.xy *= vec2(sx, sy);
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
			mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 3; i++) {
		s += a * vnoise(p);
		p = p * 2.07 + vec2(11.3, 4.1);
		a *= 0.5;
	}
	return s;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float n = fbm(UV * 2.4 + vec2(seed, seed * 1.7 - TIME * 0.35));
	float puff = smoothstep(1.0, 0.15, r + (n - 0.5) * 0.9);
	// cel bands: a thin outer haze, a body, a bright core
	float a = 0.4 * smoothstep(0.02, 0.3, puff) + 0.35 * smoothstep(0.25, 0.5, puff) + 0.25 * smoothstep(0.55, 0.85, puff);
	vec3 c = mix(color.rgb, vec3(0.3, 0.9, 1.0), smoothstep(0.55, 0.9, puff));
	float k = a * COLOR.a * 0.85;
	ALBEDO = c * energy * k;
	ALPHA = k;
}
