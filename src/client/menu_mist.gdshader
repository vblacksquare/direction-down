shader_type spatial;
// Thin mist lying in banks on the ground behind the menu's stage and creeping across it: one flat sheet. It keeps clear
// of the pedestal, and the stage's depth fog takes it away far off.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 mist : source_color = vec3(0.2, 0.26, 0.42);
// Seconds it has been creeping: it stands while this does.
uniform float drift = 0.0;

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	vec2 p = at.xz * vec2(0.075, 0.085);
	float n = noise(p + vec2(drift * 0.03, 0.0)) * 0.65 + noise(p * 2.4 - vec2(drift * 0.055, drift * 0.01)) * 0.35;
	float far = length(at.xz);
	ALBEDO = mist;
	ALPHA = smoothstep(0.45, 0.82, n) * 0.34 * smoothstep(6.0, 16.0, far) * (1.0 - smoothstep(38.0, 55.0, far));
}
