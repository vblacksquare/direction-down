// The glowing shots of ShotFlights: each is written once and flies by itself from then on, as ProjectileMotion flies it.
// Instance: basis x its speed at the start, y (gravity, how many times as big, when it set out on the clock `now`),
// z (seconds after which it stops and waits, a number of its own), origin where it set out.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled, skip_vertex_transform;

uniform float now = 0.0;
// ProjectileView.DRAW_SCALE and STRETCH_PER_SPEED.
uniform float draw_scale = 1.6;
uniform float stretch = 0.12;
// Metres from the eye at which a shot is gone and at which all of it is there: those that come from behind the player
// fly through the camera, and a volley of them would hide everything and be drawn over the whole screen many times.
uniform vec2 near_eye = vec2(1.2, 3.2);

varying float there;

#include "res://src/client/shot_glow.gdshaderinc"

void vertex() {
	float gravity = MODEL_MATRIX[1].x;
	float t = clamp(now - MODEL_MATRIX[1].z, 0.0, MODEL_MATRIX[2].x);
	vec3 speed = MODEL_MATRIX[0].xyz;
	vec3 at = MODEL_MATRIX[3].xyz + speed * t - vec3(0.0, 0.5 * gravity * t * t, 0.0);
	speed.y -= gravity * t;
	// Turned along its way, its tail (+Z) behind it, and drawn out by its speed.
	float fast = length(speed);
	vec3 back = fast > 0.01 ? -speed / fast : vec3(0.0, 0.0, 1.0);
	vec3 right = normalize(cross(abs(back.y) < 0.99 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0), back));
	vec3 up = cross(back, right);
	// By its nearest point: its tail is metres long.
	vec3 to_eye = CAMERA_POSITION_WORLD - at;
	float tail = draw_scale * MODEL_MATRIX[1].y * radius * 4.0 * max(1.0, fast * stretch);
	there = smoothstep(near_eye.x, near_eye.y, length(to_eye - back * clamp(dot(to_eye, back), 0.0, tail)));
	vec3 size = draw_scale * MODEL_MATRIX[1].y * vec3(1.0, 1.0, max(1.0, fast * stretch));
	unit = VERTEX / radius;
	seed = MODEL_MATRIX[2].y;
	vec3 p = boiled(VERTEX, unit, seed, TIME) * size;
	// (One that is gone is a point: nothing to draw.)
	VERTEX = (VIEW_MATRIX * vec4(at + (right * p.x + up * p.y + back * p.z) * step(0.001, there), 1.0)).xyz;
	// As the engine turns the normals of a MultiMesh: by the same matrix.
	vec3 n = NORMAL * size;
	NORMAL = normalize((VIEW_MATRIX * vec4(right * n.x + up * n.y + back * n.z, 0.0)).xyz);
}

void fragment() {
	vec4 fire = burning(clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), TIME);
	ALBEDO = fire.rgb;
	ALPHA = fire.a * there;
}
