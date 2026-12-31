shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// What has been torn off the station (threshold_debris.gd): it drifts north, slowly falls into the hole, turning, and at
// the last is drawn out into a glowing thread that winds into the disk. The whole path is worked out here from the
// piece's own numbers (INSTANCE_CUSTOM) and the hole's clock: nothing is moved by the game.

#include "res://mods/core/threshold_hole_light.gdshaderinc"

uniform float clock = 0.0;
// Where the thread joins the disk: a way from the eye, a little aside of the hole. And where it comes from and bends,
// ways too: the thread is one smooth curve from the station's wings into the disk.
uniform vec3 sink_dir = vec3(-0.4, 0.2, -0.9);
uniform vec3 thread_from = vec3(-0.9, -0.2, -0.3);
uniform vec3 thread_bend = vec3(-0.6, -0.1, -0.8);

varying vec3 world;
varying vec3 way_out;
varying float heat;

vec4 numbers(float of) {
	return fract(sin(vec4(of, of + 1.7, of + 3.1, of + 5.3) * vec4(127.1, 311.7, 74.7, 269.5)) * 43758.5453);
}

vec3 turned(vec3 v, vec3 axis, float by) {
	return v * cos(by) + cross(axis, v) * sin(by) + axis * dot(axis, v) * (1.0 - cos(by));
}

// A piece far gone: drawn out along the thread, which keeps to the sky (it is very far), and glowing.
void thread_vertex(vec3 eye, vec3 v, vec3 normal, float first, float second, float third, vec4 h, out vec3 at,
		out vec3 n, out float hot) {
	float s = fract(first + clock / (46.0 + 10.0 * second));
	// Faster as it goes in, so that they crowd where it starts and string out at the end.
	float t = mix(s, s * s, 0.45);
	float on = 1.0 - t;
	vec3 way = thread_from * on * on + thread_bend * 2.0 * on * t + sink_dir * t * t;
	vec3 next = 2.0 * (on * (thread_bend - thread_from) + t * (sink_dir - thread_bend));
	vec3 dir = normalize(way);
	vec3 along = normalize(next - dir * dot(next, dir) + vec3(0.0, 0.00001, 0.0));
	vec3 side = cross(dir, along);
	// The strands of it: broad where it starts, one bright line where it joins.
	float strand = (h.x - 0.5) * (h.y - 0.5) * 4.0;
	float wide = mix(0.07, 0.006, smoothstep(0.0, 0.85, t));
	dir = normalize(dir + side * (strand * wide + sin(t * 17.0 + third * 6.283 + clock * 0.2) * wide * 0.25));
	float dist = 1650.0;
	float size = mix(1.4, 4.5, third * third);
	float grow = smoothstep(0.0, 0.2, s) * (1.0 - smoothstep(0.93, 1.0, s));
	float long_way = mix(1.0, 16.0, smoothstep(0.1, 0.8, t));
	vec3 local = v * size;
	at = eye + dir * dist + (along * local.x * long_way + side * local.y + dir * local.z) * grow;
	n = normal;
	hot = smoothstep(0.0, 0.75, t) * 0.92;
}

void vertex() {
	float first = INSTANCE_CUSTOM.x;
	float second = INSTANCE_CUSTOM.y;
	float third = INSTANCE_CUSTOM.z;
	bool under = INSTANCE_CUSTOM.w < 0.2;
	vec4 h = numbers(first * 31.0 + third * 7.0);
	// Some of the small ones are already part of the thread.
	if (INSTANCE_CUSTOM.w > 0.62) {
		vec3 at;
		vec3 n;
		float hot;
		thread_vertex(CAMERA_POSITION_WORLD, VERTEX, NORMAL, first, second, third, h, at, n, hot);
		world = at;
		way_out = n;
		heat = hot;
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
	} else {

		float life = 90.0 + 80.0 * second;
		float s = fract(first + clock / life);
		// Torn from the station's wings on either side, or from under the way: never through where the party walks.
		vec3 from;
		if (under) {
			from = vec3((h.x * 2.0 - 1.0) * 80.0, -24.0 - h.y * 90.0, -190.0 + h.z * 380.0);
		} else {
			from = vec3((h.w < 0.5 ? -1.0 : 1.0) * (80.0 + h.x * h.x * 440.0), -150.0 + h.y * 270.0, -240.0 + h.z * 760.0);
		}
		vec3 sink = CAMERA_POSITION_WORLD + sink_dir * (1500.0 + 700.0 * second);
		float t = pow(s, 2.7);
		vec3 way = normalize(sink - from);
		vec3 aside = normalize(cross(way, vec3(0.0, 1.0, 0.0)) + vec3(0.00001, 0.0, 0.0));
		vec3 over = cross(aside, way);
		float round_it = t * 8.0 + third * 6.283;
		vec3 at = mix(from, sink, t) + (aside * cos(round_it) + over * sin(round_it)) * 90.0 * third * sin(t * 3.14159);

		float size = mix(0.9, 5.0, third * third * third) * (under ? 0.8 : 1.0) * (h.w > 0.94 || h.w < 0.03 ? 3.2 : 1.0);
		float grow = smoothstep(0.0, 0.06, s) * (1.0 - smoothstep(0.9, 1.0, s));
		vec3 axis = normalize(h.xyz - 0.5 + vec3(0.001, 0.0, 0.0));
		float spin = clock * (0.08 + 0.35 * second) + third * 6.283;
		vec3 v = turned(VERTEX, axis, spin) * size;
		way_out = turned(NORMAL, axis, spin);

		// Drawn out along its way, thinner and thinner; a thread still shows from far off.
		float drawn = max(smoothstep(0.5, 0.92, s), boost * 0.3);
		float along = dot(v, way);
		vec3 thin = (v - way * along) * mix(1.0, 0.18, drawn);
		float dist = length(at - CAMERA_POSITION_WORLD);
		thin *= mix(1.0, max(1.0, dist * 0.0016 / (size * 0.1)), drawn);
		v = thin + way * along * (1.0 + 34.0 * drawn * drawn);

		world = at + v * grow;
		heat = smoothstep(0.42, 0.88, s);
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
	}
	// At the very end nothing is left to stand before the closing ring.
	if (dusk > 0.96) {
		POSITION = vec4(0.0, 0.0, -1.0, 1.0);
	}
}

void fragment() {
	vec3 ray = world - CAMERA_POSITION_WORLD;
	float dist = length(ray);
	vec3 n = normalize(way_out) * (FRONT_FACING ? 1.0 : -1.0);
	vec3 col = lit(COLOR, n, ray / dist, dist);
	// Heated as it falls: from the ember's red to the gold of the disk it joins.
	vec3 glow = mix(vec3(0.34, 0.075, 0.012), vec3(1.25, 0.5, 0.11), smoothstep(0.45, 1.0, heat));
	glow = mix(glow, glow * vec3(0.9, 0.45, 0.3), smoothstep(0.2, 0.8, dusk)) * (1.0 - smoothstep(0.84, 0.97, dusk));
	ALBEDO = mix(col, glow * (1.0 + 0.6 * boost), heat * heat * (1.0 - 0.85 * calm)) * (1.0 - 0.4 * calm);
}
