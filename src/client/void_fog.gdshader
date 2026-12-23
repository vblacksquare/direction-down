shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The fog closing in on the landing zone (VoidFog): ordinary fog of the planet's own colour, in which the void shows
// here and there through a slow dark rift. It fills everything further than `front` metres from `center`,
// up to `top` metres high. One quad over the whole screen; every pixel walks along its ray through the fog as far as
// the scene behind it, so it is a wall from outside and closes in all round from inside.

uniform vec3 center = vec3(0.0);
uniform float front = 100000.0;
uniform float strength = 0.0;
// 1 while the fog kills: it darkens a little and the rifts grow.
uniform float rage = 0.0;
uniform float top = 55.0;
uniform float density = 0.06;
uniform int steps = 16;
uniform vec3 color : source_color = vec3(0.62, 0.67, 0.72);
// The void in a rift, and the faint light along the rift's edge.
uniform vec3 void_color : source_color = vec3(0.1, 0.06, 0.2);
uniform vec3 rim : source_color = vec3(0.5, 0.32, 0.9);
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

// Beyond this many metres of fog nothing is seen anyway.
const float REACH = 150.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float billow(vec3 p, float time) {
	vec2 a = vec2(p.x + p.y * 0.5, p.z - p.y * 0.3) * 0.006 + vec2(time * 0.004, -time * 0.003);
	vec2 b = vec2(p.x - p.y * 0.6, p.z + p.y * 0.5) * 0.019 + vec2(-time * 0.008, time * 0.006);
	return textureLod(noise_tex, a, 0.0).r * 0.65 + textureLod(noise_tex, b, 0.0).r * 0.35;
}

// Where the void shows, 0 to 1: only where two slow swells meet, so the rifts are few and far apart.
float rift(vec3 p, float time) {
	vec2 a = vec2(p.x + p.y * 0.4, p.z + p.y * 0.9) * 0.0045 + vec2(-time * 0.002, time * 0.003);
	vec2 b = vec2(p.z - p.y * 0.7, p.x + p.y * 0.3) * 0.007 + vec2(time * 0.004, -time * 0.0015);
	float swell = textureLod(noise_tex, a, 0.0).r * textureLod(noise_tex, b, 0.0).r;
	float from = 0.29 - 0.05 * rage;
	return smoothstep(from, from + 0.17, swell);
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
			float body = smoothstep(0.0, 12.0, past - n * 5.0);
			body *= 1.0 - smoothstep(10.0, top, p.y + n * 30.0);
			float thick = body * density * (0.5 + n);
			float hidden = 1.0 - exp(-thick * (after - before));
			// Paler where it is thick and higher up, like any fog under an overcast sky.
			vec3 tone = color * mix(0.62, 1.0, smoothstep(0.25, 0.75, n)) * mix(0.85, 1.15, smoothstep(-5.0, 35.0, p.y));
			tone *= 1.0 - 0.22 * rage;
			float open = rift(p + center, TIME) * smoothstep(4.0, 16.0, past);
			tone = mix(tone, void_color, open * 0.92);
			tone += rim * open * (1.0 - open) * (0.4 + 0.56 * rage);
			glow += left * hidden * tone;
			left *= 1.0 - hidden;
			before = after;
		}
		alpha = 1.0 - left;
	}
	ALBEDO = glow / max(alpha, 0.001);
	ALPHA = alpha * strength;
}
