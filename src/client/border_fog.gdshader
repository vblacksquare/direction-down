shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The fog past the border of the playable map (Level._border_fog): there is no line where it begins. It is next to
// nothing at the border and thickens over many metres, in uneven billows. One quad over the whole screen; every pixel
// walks along its ray through the fog as far as the scene behind it.

uniform float map_half = 200.0;
uniform float density = 0.056;
uniform int steps = 14;
// So much of the fog is gone round opened_at (x, z), 0 to 1 (Level.clear_fog).
uniform float opened = 0.0;
uniform vec2 opened_at = vec2(0.0);
uniform vec3 color : source_color = vec3(0.62, 0.67, 0.72);
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

// Metres past the border where the fog begins (inside the map) and where it is at its thickest.
const float BEGIN = -20.0;
const float FULL = 70.0;
// How far the billows push that in and out, metres.
const float UNEVEN = 36.0;
// It thins out upward between these heights, metres.
const float TOP_FROM = 0.0;
const float TOP = 48.0;
// Round a cleared place there is none of it within the first of these, metres, and all of it from the second.
const vec2 CLEARED = vec2(22.0, 40.0);
// Beyond this many metres of fog nothing is seen anyway.
const float REACH = 180.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float billow(vec3 p, float time) {
	vec2 a = vec2(p.x + p.y * 0.5, p.z - p.y * 0.3) * 0.005 + vec2(time * 0.003, -time * 0.002);
	vec2 b = vec2(p.x - p.y * 0.6, p.z + p.y * 0.5) * 0.017 + vec2(-time * 0.006, time * 0.004);
	return textureLod(noise_tex, a, 0.0).r * 0.7 + textureLod(noise_tex, b, 0.0).r * 0.3;
}

// How far past the border (below zero: inside the map), round at the corners.
float past_border(vec2 p) {
	vec2 q = abs(p) - vec2(map_half);
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0);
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
	vec3 eye = CAMERA_POSITION_WORLD;

	// From inside the map the fog starts where the ray leaves the part that is always clear.
	float start = 0.0;
	float clear = map_half + BEGIN - UNEVEN * 0.5;
	if (max(abs(eye.x), abs(eye.z)) < clear) {
		vec2 out_at = (vec2(clear) - eye.xz * sign(dir.xz)) / max(abs(dir.xz), vec2(0.000001));
		start = min(out_at.x, out_at.y);
	}
	float alpha = 0.0;
	vec3 glow = vec3(0.0);
	if (start < far) {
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
			float past = past_border(p.xz);
			// A step too far inside the map or too high for the billows to reach is clear: their noise is not read.
			if (past > BEGIN - UNEVEN * 0.5 && p.y < TOP + UNEVEN * 0.5) {
				float n = billow(p, TIME);
				float body = smoothstep(BEGIN, FULL, past + (n - 0.5) * UNEVEN);
				body *= 1.0 - smoothstep(TOP_FROM, TOP, p.y + (n - 0.5) * UNEVEN);
				body *= 1.0 - opened * (1.0 - smoothstep(CLEARED.x, CLEARED.y, distance(p.xz, opened_at)));
				float hidden = 1.0 - exp(-body * density * (after - before));
				glow += left * hidden * color * mix(0.86, 1.06, smoothstep(0.25, 0.75, n));
				left *= 1.0 - hidden;
			}
			before = after;
		}
		alpha = 1.0 - left;
	}
	ALBEDO = glow / max(alpha, 0.001);
	ALPHA = alpha;
}
