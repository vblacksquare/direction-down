shader_type spatial;
// What came up on the Barren Fields (barren_fields_stalks.gd): pale stalks, waist high, whose hooked heads turn after
// whoever passes. Vertex colour: red is the head, green the height from the foot. INSTANCE_CUSTOM: x the way a stalk
// faces at rest (turns), y its shade.
render_mode cull_disabled;

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/weather_surface.gdshaderinc"
#include "res://src/client/painted_light.gdshaderinc"

const int HEROES = 8;
const int CUTS = 48;

uniform vec3 heroes[HEROES];
uniform int hero_count = 0;
// Cut down from the plough's furrow: x, z and the radius.
uniform vec3 cuts[CUTS];
uniform int cut_count = 0;
// 0 standing, 1 lain down once the field has woken.
uniform float slump = 0.0;
// How hard the rows are stirring, 0 to 1: somebody goes through them too fast.
uniform float stir = 0.0;

varying vec3 colour;
varying vec3 world_pos;
varying vec3 world_nrm;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float h = COLOR.g;
	float rest = INSTANCE_CUSTOM.x * TAU;

	float best = 1.0e9;
	vec2 to = vec2(0.0, 1.0);
	for (int i = 0; i < hero_count; i++) {
		vec2 d = heroes[i].xz - root.xz;
		float far = dot(d, d);
		if (far < best) {
			best = far;
			to = d;
		}
	}
	float dist = sqrt(best);
	float follow = 1.0 - smoothstep(13.0, 21.0, dist);
	// The head faces +z at rest: turned by the shortest way towards the nearest hero.
	float want = atan(to.x, to.y);
	float turn = mod(want - rest + PI, TAU) - PI;
	float a = rest + turn * follow;

	vec3 p = VERTEX;
	p.z += h * h * 0.14 * follow * (1.0 - smoothstep(4.0, 12.0, dist));
	float phase = root.x * 0.73 + root.z * 0.91;
	// A slow sway that crosses the field in long waves.
	float wave = sin(TIME * 0.75 - root.x * 0.11 - root.z * 0.07);
	p.x += h * h * (0.035 * sin(TIME * 0.9 + phase) + 0.05 * wave + stir * 0.09 * sin(TIME * 17.0 + phase * 3.0));
	p.z += h * h * 0.03 * wave;
	// Lain down.
	p.z += slump * h * h * 0.8;
	p.y *= 1.0 - slump * 0.72 * h;
	for (int i = 0; i < cut_count; i++) {
		if (distance(root.xz, cuts[i].xy) < cuts[i].z) {
			p.y = min(p.y, 0.13 + 0.05 * sin(phase * 5.0));
			p.xz *= 1.0 - step(0.12, h) * 0.6;
		}
	}
	float c = cos(a);
	float s = sin(a);
	VERTEX = vec3(p.x * c + p.z * s, p.y, -p.x * s + p.z * c);
	NORMAL = vec3(NORMAL.x * c + NORMAL.z * s, NORMAL.y, -NORMAL.x * s + NORMAL.z * c);

	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 stem = mix(vec3(0.11, 0.092, 0.07), vec3(0.32, 0.285, 0.21), smoothstep(0.05, 0.75, h));
	vec3 head = vec3(0.5, 0.45, 0.32);
	colour = mix(stem, head, COLOR.r) * (0.82 + 0.36 * INSTANCE_CUSTOM.y);
}

void fragment() {
	vec3 nrm = normalize(world_nrm);
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ALBEDO = weathered(colour, world_pos, nrm.y);
	ROUGHNESS = 0.8;
	SPECULAR = 0.15;
	BACKLIGHT = colour * 0.15;
}
