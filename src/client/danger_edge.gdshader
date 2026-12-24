shader_type canvas_item;
// The edges of the screen while the health is low: blood soaks in from the rim. Its front is torn as the interface's
// ink is, it is nearly black at the very edge, and the middle of the picture stays as it was.

// 0 none .. 1 the most there may be.
uniform float amount = 0.0;
uniform vec4 blood : source_color = vec4(0.8, 0.2, 0.15, 1.0);
// Width over height of the screen.
uniform float aspect = 1.7778;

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
	vec2 p = UV * vec2(aspect, 1.0);
	vec2 rim = min(p, vec2(aspect, 1.0) - p);
	// From the rim inwards, in heights of the screen; the corners are rounded, so more of it gathers there.
	float off = 0.34 - length(max(vec2(0.34) - rim, 0.0));
	// Large tongues, and small teeth on them.
	float torn = noise(p * 6.0) * 0.5 + abs(noise(p * 17.0) - 0.5) * 0.7 + abs(noise(p * 47.0) - 0.5) * 0.4;
	float reach = amount * (0.03 + 0.17 * torn);
	float soaked = 1.0 - smoothstep(reach * 0.88, reach, off);
	float deep = 1.0 - smoothstep(0.0, reach * 0.95, off);
	float haze = (1.0 - smoothstep(0.0, 0.3, off)) * 0.28 * amount;
	COLOR = vec4(blood.rgb * mix(0.5, 0.08, deep * soaked), max(soaked * mix(0.72, 0.94, deep), haze));
}
