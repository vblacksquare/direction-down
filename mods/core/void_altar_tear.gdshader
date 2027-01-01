shader_type spatial;
// A small tear in the air near the hidden altar (void_altar_air.gd): upright, thin, its edges never still; it opens and
// shuts by itself, and behind it there is nothing but a few stars. No fog covers it.
render_mode unshaded, shadows_disabled, depth_draw_never, fog_disabled, cull_disabled;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 rim_color : source_color = vec3(0.5, 0.32, 0.95);
uniform vec3 inner_color : source_color = vec3(0.03, 0.02, 0.07);
// Below 1 the tear is so much fainter, above it so many times as bright.
uniform float glow = 1.0;

// A number of its own for every tear, from where it hangs.
varying flat float own;

void vertex() {
	own = fract(dot(MODEL_MATRIX[3].xyz, vec3(0.371, 0.113, 0.539)));
	// Upright, its face to the camera, leaning a little.
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz));
	float lean = (own - 0.5) * 0.7;
	vec3 up = vec3(0.0, cos(lean), 0.0) + side * sin(lean);
	side = side * cos(lean) - vec3(0.0, sin(lean), 0.0);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(side * length(MODEL_MATRIX[0].xyz), 0.0),
			vec4(up * length(MODEL_MATRIX[1].xyz), 0.0), vec4(cross(side, up), 0.0), MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float slow = TIME * 0.05 + own * 7.0;
	// The line it is torn along, and how wide it gapes at this height.
	float bend = (textureLod(noise_tex, vec2(own, p.y * 0.16 + slow * 0.3), 0.0).r - 0.5) * 0.9;
	float ragged = textureLod(noise_tex, vec2(own + 0.5, p.y * 0.55 - slow), 0.0).r;
	float breath = 0.55 + 0.45 * sin(TIME * (0.35 + own * 0.3) + own * 40.0);
	float wide = pow(max(1.0 - p.y * p.y, 0.0), 0.8) * (0.15 + 0.85 * breath) * mix(0.22, 0.62, ragged);
	float edge = wide - abs(p.x - bend * (1.0 - p.y * p.y));
	vec2 cell = floor(SCREEN_UV * VIEWPORT_SIZE / 5.0);
	float star = step(0.985, fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453));
	float inside = smoothstep(0.0, 0.05, edge);
	float halo = exp(-abs(edge) * 15.0) * smoothstep(0.0, 0.2, wide);
	ALBEDO = mix(rim_color, inner_color + vec3(0.5, 0.5, 0.65) * star, smoothstep(0.0, 0.14, edge)) + rim_color * halo * 0.5;
	ALBEDO *= max(glow, 1.0);
	ALPHA = clamp(max(inside, halo * 0.75), 0.0, 1.0) * smoothstep(0.0, 0.12, 1.0 - abs(p.x)) * min(glow, 1.0);
}
