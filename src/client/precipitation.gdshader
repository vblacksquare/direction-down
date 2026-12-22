shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;
// What falls from the sky (WeatherFall): thousands of drops or flakes in a box that goes with the camera, moved here
// and by nothing else. Each keeps its own place in the world while the box passes over it, so walking through rain
// feels like that. Nothing falls through a roof or a rock: the height map says how far down the sky reaches.
// Mesh: UV the corner of the quad (0..1), CUSTOM0 four random numbers; the last is the drop's rank.

uniform vec3 box = vec3(36.0, 22.0, 36.0);
uniform vec4 color : source_color = vec4(0.7, 0.78, 0.88, 0.3);
uniform float width = 0.012;
uniform float len = 0.7;
uniform float speed = 17.0;
uniform vec2 wind = vec2(2.6, 1.5);
uniform float sway = 0.0;
// How far the drops differ in brightness.
uniform float vary = 0.2;
uniform float embers = 0.0;
uniform vec3 ember_color : source_color = vec3(1.0, 0.36, 0.08);
// The share of the drops of the mesh that fall now.
uniform float amount = 0.0;

#include "res://src/client/weather_ground.gdshaderinc"

varying vec4 tone;
varying float flake;

void vertex() {
	vec4 r = CUSTOM0;
	vec3 vel = vec3(wind.x, -speed, wind.y) * mix(0.8, 1.2, fract(r.w * 57.3));
	vec3 low = CAMERA_POSITION_WORLD - box * 0.5;
	vec3 at = low + mod(r.xyz * box + vel * TIME - low, box);
	flake = step(len, width * 3.0);
	at.xz += sway * vec2(sin(TIME * (0.7 + r.x) + r.z * 40.0), cos(TIME * (0.6 + r.y) + r.x * 40.0)) * flake;

	vec3 off = abs(at - CAMERA_POSITION_WORLD) / (box * 0.5);
	float alpha = 1.0 - smoothstep(0.7, 1.0, max(off.x, max(off.y, off.z)));
	alpha *= smoothstep(0.5, 1.6, distance(at, CAMERA_POSITION_WORLD));
	bool falls = r.w < amount && at.y > sky_floor(at.xz);

	// Never thinner than a pixel, only fainter: thin lines would break up into dots.
	float thin = max(width, distance(at, CAMERA_POSITION_WORLD) * 0.0014);
	alpha *= width / thin;

	vec2 corner = UV - 0.5;
	vec3 view_at = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	if (flake > 0.5) {
		// It tumbles: turned, and seen now flat, now from its edge.
		float turn = TIME * mix(-2.0, 2.0, r.x) + r.y * 6.283;
		corner.y *= mix(0.35, 1.0, abs(sin(TIME * (1.0 + r.z) + r.x * 6.283)));
		corner = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * corner;
		view_at.xy += corner * thin * mix(0.5, 1.5, fract(r.w * 91.7));
	} else {
		vec3 along = normalize((VIEW_MATRIX * vec4(vel, 0.0)).xyz);
		vec3 side = normalize(cross(along, view_at) + vec3(0.00001, 0.0, 0.0));
		view_at += along * corner.y * len + side * corner.x * thin;
	}
	VERTEX = falls ? view_at : vec3(0.0, 0.0, 10.0);
	NORMAL = vec3(0.0, 0.0, 1.0);

	tone = vec4(color.rgb * mix(1.0 - vary, 1.0 + vary, r.y), color.a * alpha);
	if (fract(r.w * 173.1) < embers) {
		// An ember, breathing as the air fans it.
		tone = vec4(ember_color * (1.4 + 1.2 * sin(TIME * (3.0 + 4.0 * r.x) + r.y * 40.0)), alpha);
	}
}

void fragment() {
	float shape;
	if (flake > 0.5) {
		vec2 p = UV * 2.0 - 1.0;
		// Torn at the edge, like burnt paper.
		float a = atan(p.y, p.x);
		float ragged = 0.78 + 0.1 * sin(a * 2.0 + tone.r * 90.0) + 0.07 * sin(a * 5.0 + tone.r * 50.0) + 0.05 * sin(a * 9.0);
		shape = 1.0 - smoothstep(ragged - 0.2, ragged, length(p));
	} else {
		// Antialiasing reads UV a little outside the quad, too.
		shape = clamp(1.0 - abs(UV.x * 2.0 - 1.0), 0.0, 1.0) * smoothstep(0.0, 0.5, UV.y) * smoothstep(1.0, 0.8, UV.y);
	}
	ALBEDO = tone.rgb;
	ALPHA = tone.a * shape;
}
