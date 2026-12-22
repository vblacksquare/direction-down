shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The void fog closing in on the landing zone (VoidFog): it fills everything further than `front` metres from `center`,
// up to `top` metres high. One quad over the whole screen; every pixel walks along its ray through the fog as far as
// the scene behind it, so it is a wall from outside and closes in all round from inside.

uniform vec3 center = vec3(0.0);
uniform float front = 100000.0;
uniform float strength = 0.0;
// 1 while the fog kills: it glows and flickers more.
uniform float rage = 0.0;
uniform float top = 60.0;
uniform float density = 0.075;
uniform int steps = 14;
uniform vec3 dark : source_color = vec3(0.035, 0.02, 0.07);
uniform vec3 deep : source_color = vec3(0.2, 0.09, 0.36);
uniform vec3 rim : source_color = vec3(0.5, 0.2, 0.95);
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

// Beyond this many metres of fog nothing is seen anyway.
const float REACH = 110.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float billow(vec3 p, float time) {
	vec2 a = vec2(p.x + p.y * 0.6, p.z - p.y * 0.4) * 0.011 + vec2(time * 0.006, -time * 0.004);
	vec2 b = vec2(p.x - p.y * 0.8, p.z + p.y * 0.7) * 0.031 + vec2(-time * 0.013, time * 0.009);
	return textureLod(noise_tex, a, 0.0).r * 0.65 + textureLod(noise_tex, b, 0.0).r * 0.35;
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

	// From inside the clear circle the fog starts where the ray leaves it.
	float start = 0.0;
	float c = dot(eye.xz, eye.xz) - front * front;
	if (c < 0.0) {
		float a = max(dot(dir.xz, dir.xz), 0.000001);
		float b = dot(eye.xz, dir.xz);
		start = (-b + sqrt(max(b * b - a * c, 0.0))) / a;
	}
	float alpha = 0.0;
	vec3 glow = vec3(0.0);
	if (strength > 0.0 && start < far) {
		float len = min(far - start, REACH);
		// Every pixel starts a little elsewhere: the steps do not show as bands.
		float jitter = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		float left = 1.0;
		float before = 0.0;
		for (int i = 0; i < steps; i++) {
			// Short steps near the eye, long ones far off.
			float share = (float(i) + 1.0) / float(steps);
			float after = share * share * len;
			vec3 p = eye + dir * (start + mix(before, after, jitter));
			float n = billow(p + center, TIME);
			// Never inside the circle: what looks clear is clear.
			float past = length(p.xz) - front;
			float body = smoothstep(0.0, 5.0, past - n * 3.0);
			body *= 1.0 - smoothstep(top * 0.3, top, p.y + n * 26.0);
			float thick = body * density * mix(0.45, 1.6, n);
			float hidden = 1.0 - exp(-thick * (after - before));
			// Light wandering deep in it, where two slow swells meet, and along its edge. No quick flashes: it covers the
			// whole screen.
			float glimmer = textureLod(noise_tex, p.xz * 0.007 + vec2(TIME * 0.021, p.y * 0.006), 0.0).r
					* textureLod(noise_tex, p.zx * 0.011 + vec2(p.y * 0.008, -TIME * 0.027), 0.0).r;
			glimmer = smoothstep(0.3, 0.62, glimmer);
			vec3 tone = mix(dark, deep, smoothstep(0.3, 0.75, n));
			tone += rim * exp(-max(past, 0.0) * 0.22) * (0.3 + 0.3 * rage);
			tone += rim * glimmer * (0.35 + 0.65 * rage);
			glow += left * hidden * tone;
			left *= 1.0 - hidden;
			before = after;
		}
		alpha = 1.0 - left;
	}
	ALBEDO = glow / max(alpha, 0.001);
	ALPHA = alpha * strength;
}
