shader_type spatial;
// Streaks torn off a dashing hero (see dash_trail.gd): strips turned to the camera here, a bright thread in a ragged
// body of ghostly liquid that breaks up into dashes as it fades. NORMAL: along the streak; UV: how much of its life is
// left, and the side, -1 to 1; UV2: half the width in metres, and metres along it.
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 color : source_color = vec4(0.3, 0.85, 1.0, 1.0);
uniform float energy = 1.3;

varying float room;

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

// A hard step with a one-pixel soft edge: the cel look.
float cel(float x, float edge) {
	float w = max(fwidth(x), 0.001) * 1.5;
	return smoothstep(edge - w, edge + w, x);
}

void vertex() {
	vec3 eye = CAMERA_POSITION_WORLD - VERTEX;
	vec3 across = cross(NORMAL, eye);
	VERTEX += across / max(length(across), 0.001) * UV.y * UV2.x;
	// The camera follows through them: near it they give way.
	room = smoothstep(1.4, 4.2, length(eye));
}

void fragment() {
	float left = clamp(UV.x, 0.0, 1.0);
	float torn = vnoise(vec2(UV2.y * 2.6, UV.y * 1.7 + 20.0)) * 0.6 + vnoise(vec2(UV2.y * 8.0, UV.y * 3.0 + 50.0)) * 0.4;
	float inside = 1.0 - abs(UV.y) - torn * (1.25 - left);
	float body = cel(inside, 0.05);
	float thread = cel(inside, 0.52);
	ALBEDO = mix(color.rgb * 0.55, color.rgb * 0.6 + vec3(0.35, 0.45, 0.45), thread) * energy;
	ALPHA = body * mix(0.5, 0.95, thread) * left * room;
}
