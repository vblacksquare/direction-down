shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_always, cull_back, shadows_disabled, fog_disabled;
// Slabs of the ground lifting off behind the front (SwallowFront): black stone, turning, gold on what faces the light.

#include "res://src/client/swallow_flight.gdshaderinc"

uniform vec3 ember : source_color = vec3(0.9, 0.64, 0.38);
uniform vec3 gold : source_color = vec3(1.0, 0.87, 0.62);

const float LIFE = 4.2;

varying vec3 face;
varying float edge;
varying float solid;

mat3 turned(vec3 axis, float angle) {
	float s = sin(angle);
	float c = cos(angle);
	vec3 t = (1.0 - c) * axis;
	return mat3(vec3(t.x * axis.x + c, t.x * axis.y + s * axis.z, t.x * axis.z - s * axis.y),
		vec3(t.y * axis.x - s * axis.z, t.y * axis.y + c, t.y * axis.z + s * axis.x),
		vec3(t.z * axis.x + s * axis.y, t.z * axis.y - s * axis.x, t.z * axis.z + c));
}

void vertex() {
	vec4 own = INSTANCE_CUSTOM;
	float age = fract(clock / LIFE + own.g) * LIFE;
	float share = age / LIFE;
	vec4 from = left_from(own.r, 0.8 + own.b * own.b * 14.0, age);
	float size = mix(0.3, 1.9, own.a * own.a * own.a) * from.w * strength * (1.0 - smoothstep(0.7, 1.0, share));
	vec3 axis = normalize(vec3(own.g - 0.5, own.b - 0.5, own.a - 0.5) + vec3(0.0, 0.001, 0.0));
	// It lies flat as it breaks free and turns over more and more.
	mat3 spin = turned(axis, age * age * mix(0.1, 0.32, own.b));
	vec3 at = from.xyz + flown(share, mix(2.5, 11.0, own.g), mix(14.0, 55.0, own.b), (own.ab - 0.5) * 4.0);
	edge = COLOR.r;
	face = spin * NORMAL;
	solid = smoothstep(0.0, 0.45, age);
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(at + spin * (VERTEX * size), 1.0));
}

void fragment() {
	float lit = max(dot(normalize(face), toward), 0.0);
	float rim = smoothstep(0.8, 1.0, edge);
	vec3 col = vec3(0.006, 0.004, 0.0038) + ember * pow(lit, 2.0) * mix(0.05, 0.14, rage);
	col += mix(ember * 0.55, gold * 1.4, rage) * rim * pow(lit, 1.5);
	ALBEDO = col;
	ALPHA = solid;
}
