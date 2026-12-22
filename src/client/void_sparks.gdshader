shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;
// Violet sparks drifting in the void fog (VoidFog), in a box that goes with the camera; only where the fog is.
// Mesh as for precipitation.gdshader: UV the corner of the quad, CUSTOM0 four random numbers, the last its rank.

uniform vec3 center = vec3(0.0);
uniform float front = 100000.0;
uniform float strength = 0.0;
uniform float rage = 0.0;
uniform vec3 box = vec3(56.0, 22.0, 56.0);
uniform vec3 color : source_color = vec3(0.62, 0.28, 1.0);
uniform float amount = 1.0;

varying vec4 tone;

void vertex() {
	vec4 r = CUSTOM0;
	vec3 drift = vec3(r.x - 0.5, 0.35 + r.y * 0.9, r.z - 0.5) * (1.2 + 1.2 * rage);
	vec3 low = CAMERA_POSITION_WORLD - box * 0.5;
	vec3 at = low + mod(r.xyz * box * 7.0 + drift * TIME - low, box);
	at += vec3(sin(TIME * (0.8 + r.y) + r.z * 40.0), sin(TIME * (1.1 + r.z) + r.x * 40.0), cos(TIME * (0.7 + r.x) + r.y * 40.0)) * 0.6;

	vec3 off = abs(at - CAMERA_POSITION_WORLD) / (box * 0.5);
	float shown = 1.0 - smoothstep(0.65, 1.0, max(off.x, max(off.y, off.z)));
	shown *= smoothstep(0.6, 1.8, distance(at, CAMERA_POSITION_WORLD));
	shown *= smoothstep(0.0, 4.0, distance(at.xz, center.xz) - front);
	// Each flares up now and then, most of the time it only glimmers.
	float beat = pow(0.5 + 0.5 * sin(TIME * (1.5 + 3.5 * r.x) + r.y * 60.0), 6.0);
	shown *= (0.2 + 0.8 * beat) * strength;

	float size = mix(0.035, 0.11, r.x * r.x) * (0.7 + 0.6 * beat);
	vec3 view_at = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	view_at.xy += (UV - 0.5) * 2.0 * size * vec2(1.0, mix(1.0, 2.4, r.z));
	VERTEX = shown > 0.003 && r.w < amount ? view_at : vec3(0.0, 0.0, 10.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
	tone = vec4(mix(color, vec3(0.9, 0.75, 1.0), beat * 0.5) * (3.0 + 4.0 * beat), shown);
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float core = clamp(1.0 - r, 0.0, 1.0);
	ALBEDO = tone.rgb;
	ALPHA = tone.a * core * core;
}
