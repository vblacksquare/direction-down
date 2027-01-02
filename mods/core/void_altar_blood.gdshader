// The blood of the hidden altar (void_altar_look.gd): dark and wet, thick streaks running in it away from the bowl and down.
shader_type spatial;
render_mode cull_disabled;

// So far from the middle of the bowl, by the way it runs (over the lip, down, out along the floor), metres, it has come.
uniform float reach = 0.0;
// True for what runs down from the hands of the figures: only the height counts, and it is always there.
uniform bool falls = false;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

const vec2 SOURCE = vec2(0.0, 0.85);
const float LIP = 1.38;
const vec3 DEEP_RED = vec3(0.07, 0.0, 0.0);
const vec3 LIVE_RED = vec3(0.5, 0.0, 0.0);

varying float way;
varying float around;

void vertex() {
	vec2 out_by = VERTEX.xz - SOURCE;
	way = falls ? -VERTEX.y : length(out_by) + max(LIP - VERTEX.y, 0.0);
	around = falls ? (VERTEX.x + VERTEX.z) * 4.0 : atan(out_by.x, out_by.y) * 1.4 + VERTEX.x * 0.3;
}

void fragment() {
	if (!falls && way > reach) {
		discard;
	}
	float slow = texture(noise_tex, vec2(around * 0.19, (way - TIME * 0.55) * 0.16)).r;
	float quick = texture(noise_tex, vec2(around * 0.47 + 0.37, (way - TIME * 1.35) * 0.27)).r;
	float streak = smoothstep(0.42, 0.72, slow * 0.55 + quick * 0.45);
	// Ripples that run with it.
	vec2 ripple = vec2(around * 0.6, (way - TIME * 0.9) * 0.45);
	float here = texture(noise_tex, ripple).r;
	NORMAL_MAP = vec3(0.5 + (here - texture(noise_tex, ripple + vec2(0.02, 0.0)).r) * 2.2,
			0.5 + (here - texture(noise_tex, ripple + vec2(0.0, 0.02)).r) * 2.2, 1.0);
	NORMAL_MAP_DEPTH = 1.4;
	// The edge it runs on with shines.
	float front = falls ? 0.0 : smoothstep(0.5, 0.0, reach - way) * step(reach, 7.9);
	ALBEDO = mix(DEEP_RED, LIVE_RED, streak);
	ROUGHNESS = mix(0.55, 0.3, streak);
	SPECULAR = 0.0;
	EMISSION = LIVE_RED * (0.05 + streak * 0.45 + front * 0.9);
}
