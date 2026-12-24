shader_type spatial;
// Thin smoke from a roof where somebody still keeps a fire (material "nc_smoke"): two upright ribbons across each
// other, soft at every edge, that go out with the windows (city_turn.gdshaderinc). Vertex colour: red the place in
// the queue, green the height along the plume (0 to 1), blue the place across it (0 to 1).
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

#include "city_turn.gdshaderinc"

uniform vec3 smoke : source_color = vec3(0.56, 0.58, 0.72);
uniform float strength = 0.46;

varying float lit;
varying float rise;
varying float across;
varying vec3 world_pos;

void vertex() {
	float left = (1.0 - gone) - turn_of(COLOR.r, house_of(CUSTOM0, MODEL_MATRIX[3].xyz));
	lit = smoothstep(-0.02, 0.02, left);
	rise = COLOR.g;
	across = COLOR.b;
	vec3 push = vec3(sin(TIME * 0.5 + rise * 4.0 + VERTEX.z) * 0.5 + rise * 1.4, 0.0, cos(TIME * 0.4 + rise * 3.0) * 0.4) * rise;
	VERTEX += push;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash3(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash3(i), hash3(i + vec3(1.0, 0.0, 0.0)), f.x), mix(hash3(i + vec3(0.0, 1.0, 0.0)), hash3(i + vec3(1.0, 1.0, 0.0)), f.x), f.y);
	float b = mix(mix(hash3(i + vec3(0.0, 0.0, 1.0)), hash3(i + vec3(1.0, 0.0, 1.0)), f.x), mix(hash3(i + vec3(0.0, 1.0, 1.0)), hash3(i + vec3(1.0)), f.x), f.y);
	return mix(a, b, f.z);
}

void fragment() {
	float side = 1.0 - abs(across * 2.0 - 1.0);
	float curl = noise3(world_pos * vec3(1.3, 0.8, 1.3) - vec3(0.0, TIME * 0.55, 0.0));
	vec3 face = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	float facing = smoothstep(0.05, 0.35, abs(dot(face, normalize(VIEW))));
	ALBEDO = smoke;
	ALPHA = strength * lit * facing * pow(max(side, 0.0), 1.4) * smoothstep(0.0, 0.12, rise) * (1.0 - smoothstep(0.45, 1.0, rise))
			* smoothstep(0.1, 0.6, curl)
			* smoothstep(3.0, 18.0, -VERTEX.z);
}
