shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The sector burning after the ship's shot (Hellfire): everything within `front` metres of `center`. One quad over the
// whole screen: what is seen there turns to char with glowing cracks, and every pixel walks along its ray through
// the flames standing over the ground, highest at the front.

uniform vec3 center = vec3(0.0);
uniform float front = 0.0;
// How far the whole sector is alight, 0 to 1: the sky darkens with smoke.
uniform float heat = 0.0;
uniform int steps = 28;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

const vec3 CHAR = vec3(0.006, 0.003, 0.003);
const vec3 EMBER = vec3(1.0, 0.09, 0.005);
const vec3 SMOKE = vec3(0.073, 0.003, 0.002);
const vec3 FLAME = vec3(1.5, 0.16, 0.007);
const vec3 CORE = vec3(1.0, 0.52, 0.07);
const vec3 SKY = vec3(0.084, 0.009, 0.004);
// No flame is higher over the centre than this, metres; and how far into them one sees.
const float TOP = 34.0;
const float REACH = 300.0;
// What is further than this is the sky.
const float SKY_FROM = 2000.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float noise(vec2 at) {
	return textureLod(noise_tex, at, 0.0).r;
}

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).r;
	// The OpenGL renderer's depth buffer runs from -1 to 1, the others' from 0 to 1.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#endif
	vec4 seen = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	vec3 to_seen = mat3(INV_VIEW_MATRIX) * (seen.xyz / seen.w);
	float far = length(to_seen);
	vec3 dir = to_seen / max(far, 0.001);
	vec3 eye = CAMERA_POSITION_WORLD - center;

	// What stands behind the flames.
	vec3 glow = vec3(0.0);
	float cover = 0.0;
	if (far > SKY_FROM) {
		cover = heat * 0.62;
		glow = SKY * cover;
	} else {
		vec3 s = eye + to_seen;
		float burnt = smoothstep(0.0, 6.0, front - length(s.xz));
		float vein = noise(vec2(s.x + s.y, s.z) * 0.021);
		float swell = noise(vec2(s.z - TIME * 0.17, s.x + s.y * 0.8 + TIME * 0.25) * 0.06);
		float crack = 1.0 - smoothstep(0.0, 0.09, abs(vein - 0.5));
		float ember = smoothstep(0.5, 0.85, swell);
		glow = (CHAR + EMBER * (crack * 1.6 + ember * 0.9) * (0.6 + 0.6 * swell)) * burnt;
		cover = 0.94 * burnt;
	}

	// The flames. From above, the walk begins where the ray comes down among them.
	float start = 0.0;
	if (eye.y > TOP) {
		start = dir.y < -0.0001 ? (TOP - eye.y) / dir.y : far;
	}
	float left = 1.0;
	vec3 fire = vec3(0.0);
	if (start < far) {
		float len = min(far - start, REACH);
		float jitter = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		float before = 0.0;
		for (int i = 0; i < steps; i++) {
			float after = pow((float(i) + 1.0) / float(steps), 1.5) * len;
			vec3 p = eye + dir * (start + mix(before, after, jitter));
			float inside = front - length(p.xz);
			float wall = exp(-abs(inside - 3.0) * 0.12);
			// Two layers of noise streaming upwards.
			float broad = noise(vec2((p.x + p.z * 0.35) * 0.013, p.y * 0.011 + TIME * 0.16 + p.z * 0.004));
			float fine = noise(vec2((p.z - p.x * 0.3) * 0.029 + 0.4, p.y * 0.021 + TIME * 0.31 + p.x * 0.007));
			float n = broad * 0.6 + fine * 0.4;
			float tall = 8.0 + 14.0 * smoothstep(0.35, 0.75, broad) + 12.0 * wall;
			float body = smoothstep(-1.0, 5.0, inside) * (1.0 - smoothstep(0.25, 1.0, p.y / tall + (1.0 - n) * 0.4 - 0.1));
			float hot = smoothstep(0.32, 0.8, n + wall * 0.12 - max(p.y, 0.0) * 0.004);
			float hidden = 1.0 - exp(-body * (0.018 + 0.05 * hot) * (after - before));
			vec3 tone = mix(SMOKE, FLAME, hot) + CORE * (smoothstep(0.72, 1.0, hot) * 1.6 + wall * 0.5 * hot);
			fire += left * hidden * tone;
			left *= 1.0 - hidden;
			before = after;
		}
	}
	float alpha = 1.0 - left * (1.0 - cover);
	ALBEDO = (fire + glow * left) / max(alpha, 0.001);
	ALPHA = alpha;
}
