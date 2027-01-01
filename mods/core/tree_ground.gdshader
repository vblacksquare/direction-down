shader_type spatial;
render_mode cull_disabled, specular_disabled, world_vertex_coords;
// The skirts at the foot of what stands on the ground (tree_ground.gd): a bank against it and blades growing out of it. Their
// colour is that of the ground under them (ground_blend.gdshaderinc), so they grow out of it. The mesh is flat: here
// it is put on the ground and raised. UV.x: how far up a blade, or how deep in the bank (1 at the wood, 0 at its
// rim); UV.y: its own tone, plus 1 on a blade; UV2: how much of the bank's height and of the growth's a point stands
// at. INSTANCE_CUSTOM: metres of bank, metres of growth, metres of air under the wood that the bank fills,
// and 1 at the foot of stone, whose growth keeps to the colour of the ground.

uniform float tip_light = 1.75;
uniform vec3 own_color : source_color = vec3(0.4, 0.44, 0.24);
uniform float own = 0.2;
uniform vec3 cover_color : source_color = vec3(0.14, 0.19, 0.11);
uniform float covered = 0.45;
// How far out a bank stays whole: higher, fuller (snow).
uniform float crumbs = 0.0;
uniform float grain_depth = 0.36;
uniform float shade = 0.9;
// Where the wind has laid the blades (world x, z, in metres at their tips), and how much they stir.
uniform vec2 lean = vec2(0.0);
uniform float sway = 0.09;
uniform float seen = 45.0;

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/weather_surface.gdshaderinc"
#include "res://src/client/painted_light.gdshaderinc"
#include "res://src/client/view_clearing.gdshaderinc"
#include "res://src/client/bend.gdshaderinc"
#include "res://src/client/ground_blend.gdshaderinc"

varying vec3 colour;
varying float mist;
varying vec3 facing;
// Of the bank: where on the ground, and how deep inside it.
varying vec3 rise;
varying float blade;

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	float t = UV.x;
	blade = step(1.0, UV.y);
	float tone = UV.y - blade;
	float fade = 1.0 - smoothstep(seen - 10.0, seen, distance(base, CAMERA_POSITION_WORLD));
	float floor_at = base.y;
	if (ground_size > 0.0) {
		floor_at = textureLod(ground_height, (VERTEX.xz + vec2(ground_origin)) / ground_size, 0.0).r;
	}
	float high = UV2.x * (INSTANCE_CUSTOM.x + INSTANCE_CUSTOM.z)
			+ UV2.y * (INSTANCE_CUSTOM.y + INSTANCE_CUSTOM.z * 0.5);
	vec3 at = vec3(VERTEX.x, floor_at - 0.04 + high * fade, VERTEX.z);
	vec3 ground = clump_color(ground_colour(at), meadow_clumps(at.xz, CAMERA_POSITION_WORLD));
	rise = vec3(at.xz, t);
	if (blade > 0.5) {
		float front = vnoise(base.xz * 0.07 - vec2(TIME * 0.35, TIME * 0.2));
		float shiver = sin(TIME * 3.2 + at.x * 1.7 + at.z * 2.3 + tone * 6.283);
		vec2 push = min(INSTANCE_CUSTOM.y / 0.7, 1.0) * (lean + (vec2(0.8, 0.45) * (0.25 + 1.5 * front * front) + vec2(shiver, -shiver) * 0.25) * sway * weather_wind)
				* t * t * step(0.001, INSTANCE_CUSTOM.y);
		at.xz += push;
		if (bend_count > 0) {
			vec3 bent = bent_away(base);
			at.xz += bent.xy * 0.5 * t;
			at.y = mix(at.y, floor_at, 0.45 * bent.z * t);
		}
		// A skirt without growth has its blades folded away.
		if (INSTANCE_CUSTOM.y <= 0.0) {
			at = vec3(base.x, floor_at - 0.2, base.z);
		}
		float other = own * mix(1.0, 0.3, INSTANCE_CUSTOM.w);
		vec3 tip = mix(ground * tip_light, own_color, other) * (0.8 + 0.45 * tone);
		colour = mix(mix(ground, own_color, other * 0.4) * 0.9, tip, t);
	} else {
		float patchy = smoothstep(0.35, 0.65, vnoise(at.xz * 1.7 + 13.0));
		// Darker against the wood, where the light does not get in.
		colour = mix(ground, cover_color, covered * mix(patchy, 1.0, t * 0.5) * smoothstep(0.0, 0.5, t))
				* mix(shade, shade * 0.62, t * t) * (0.94 + 0.12 * tone);
	}
	VERTEX = at;
	// A bank faces up and away from its wood; a blade is lit as the ground under it.
	vec3 away = normalize(vec3(MODEL_MATRIX[2].x, 0.0, MODEL_MATRIX[2].z));
	facing = normalize(vec3(0.0, 1.0, 0.0) + away * (blade > 0.5 ? 0.0 : 0.5));
	colour = mix(weathered(colour, at, 0.0), weather_cover_color.rgb, settled(at, 1.0) * (0.25 + 0.5 * t));
	colour *= cloud_light(at, CAMERA_POSITION_WORLD, TIME);
	mist = low_mist_at(at, CAMERA_POSITION_WORLD);
}

void fragment() {
	if (blade > 0.5) {
		if (in_clearing(VERTEX, FRAGCOORD.xy, VIEW_MATRIX, IN_SHADOW_PASS)) {
			discard;
		}
	} else {
		// No edge: the rim breaks up into crumbs of itself and then into the ground.
		float grain = vnoise(rise.xy * 11.0) * 0.4 + vnoise(rise.xy * 31.0) * 0.6;
		if (rise.z < 0.02 + 0.6 * grain - crumbs) {
			discard;
		}
	}
	// The grain of the ground's own drawing, or a bank is a flat patch of paint.
	ALBEDO = colour;
	vec2 dx = dFdx(rise.xy);
	vec2 dy = dFdy(rise.xy);
	if (blade < 0.5) {
		ALBEDO *= 1.0 + (vnoise(rise.xy * 11.0) - 0.5) * grain_depth;
		if (ground_size > 0.0) {
			vec2 uv = (rise.xy + vec2(ground_origin)) / ground_size;
			ALBEDO *= ground_drawing(texture(ground_a, uv), texture(ground_b, uv), rise.xy, dx, dy);
		}
	}
	// The same light on both faces.
	NORMAL = normalize((VIEW_MATRIX * vec4(facing, 0.0)).xyz);
	ROUGHNESS = 1.0;
	ALBEDO *= 1.0 - mist;
	EMISSION = low_mist.rgb * mist;
}
