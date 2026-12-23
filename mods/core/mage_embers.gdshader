shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// The ground under the mage's wave of fire (MageFx.wave): a sheet of flame licks outward behind the front and breaks up
// into embers. Solid, in flat tones; what does not burn is not drawn. Mesh (MageFx.disc_mesh): UV.x: how far out.

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/ground_blend.gdshaderinc"

uniform float radius = 10.0;
// 0 to 1: the whole of the wave, as in mage_fire.gdshader.
uniform float time = 0.0;
uniform float lift = 0.06;
uniform vec3 ember : source_color = vec3(0.75, 0.05, 0.015);
uniform vec3 flame : source_color = vec3(1.0, 0.27, 0.03);
uniform vec3 heart : source_color = vec3(1.0, 0.72, 0.24);

varying vec3 where;
varying vec3 middle;

// Where a corner at `at` (world) lies on the terrain, `lift` metres over it.
float ground_at(vec3 at) {
	return ground_size > 0.0 ? textureLod(ground_height, (at.xz + vec2(ground_origin)) / ground_size, 0.0).r : at.y;
}

void vertex() {
	middle = MODEL_MATRIX[3].xyz;
	where = (MODEL_MATRIX * vec4(VERTEX * radius, 1.0)).xyz;
	where.y = ground_at(where) + lift;
	vec3 seen = (VIEW_MATRIX * vec4(where, 1.0)).xyz;
	seen *= 1.0 - min(0.003 + 0.025 / max(length(seen), 0.5), 0.045);
	POSITION = PROJECTION_MATRIX * vec4(seen, 1.0);
}

void fragment() {
	vec2 way = where.xz - middle.xz;
	float out_of = length(way);
	vec2 ahead = way / max(out_of, 0.01);
	// Tongues drawn out the way the fire runs: noise that is long along it and slides with it.
	float turn = atan(ahead.y, ahead.x);
	float licks = vnoise(vec2(turn * 9.0 + 40.0, out_of * 0.55 - TIME * 5.0 + 80.0)) * 0.6
			+ vnoise(where.xz * 1.9 + 200.0 - ahead * TIME * 4.0) * 0.4;
	float front = time * 1.5 * radius;
	float behind = (front + (licks - 0.5) * 2.4 - out_of) / radius;
	// Hot at the front, gone a third of the way behind it.
	float heat = (1.0 - clamp(behind / 0.42, 0.0, 1.0)) * (0.55 + 0.9 * licks) - 0.42;
	if (behind < 0.0 || heat < 0.0 || out_of > radius) {
		discard;
	}
	vec3 c = mix(ember, flame, step(0.14, heat));
	ALBEDO = mix(c, heart, step(0.42, heat)) * 1.5;
}
