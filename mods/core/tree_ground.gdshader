shader_type spatial;
render_mode cull_disabled, specular_disabled;
// The tufts and mounds at the foot of the wood (tree_ground.gd). Their colour is that of the ground under them
// (ground_blend.gdshaderinc), so they grow out of it. Mesh: UV.x how high up a blade, or how deep inside a
// mound (1 its top, 0 its rim); UV.y its own tone.

// 0: tufts, 1: mounds.
uniform float mound = 0.0;
uniform float tip_light = 1.45;
uniform vec3 own_color : source_color = vec3(0.4, 0.44, 0.24);
uniform float own = 0.15;
uniform vec3 cover_color : source_color = vec3(0.14, 0.19, 0.11);
uniform float covered = 0.35;
// How far out a mound stays whole: higher, fuller (snow).
uniform float crumbs = 0.0;
uniform float grain_depth = 0.36;
uniform float shade = 0.9;
// Where the wind has laid the blades (world x, z, in heights of a tuft), and how much they stir.
uniform vec2 lean = vec2(0.0);
uniform float sway = 0.09;
uniform float seen = 55.0;

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/weather_surface.gdshaderinc"
#include "res://src/client/painted_light.gdshaderinc"
#include "res://src/client/view_clearing.gdshaderinc"
#include "res://src/client/bend.gdshaderinc"
#include "res://src/client/ground_blend.gdshaderinc"

varying vec3 colour;
varying float mist;
// Of a mound: how deep inside it this is, and where on the ground.
varying vec3 rise;

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = UV.x;
	float fade = 1.0 - smoothstep(seen - 10.0, seen, distance(base, CAMERA_POSITION_WORLD));
	vec3 ground = clump_color(ground_colour(at), meadow_clumps(at.xz, CAMERA_POSITION_WORLD));
	rise = vec3(at.xz, t);
	if (mound < 0.5) {
		float front = vnoise(base.xz * 0.07 - vec2(TIME * 0.35, TIME * 0.2));
		float shiver = sin(TIME * 3.2 + base.x * 1.7 + base.z * 2.3 + UV.y * 6.283);
		vec2 push = (lean + (vec2(0.8, 0.45) * (0.25 + 1.5 * front * front) + vec2(shiver, -shiver) * 0.25) * sway * weather_wind)
				* t * t;
		VERTEX.xz += bend_local(push, MODEL_MATRIX);
		if (bend_count > 0) {
			vec3 bent = bent_away(base);
			VERTEX.xz += bend_local(bent.xy, MODEL_MATRIX) * 0.5 * t;
			VERTEX.y *= 1.0 - 0.45 * bent.z * t;
		}
		VERTEX *= fade;
		vec3 tip = mix(ground * tip_light, own_color, own) * (0.85 + 0.35 * UV.y);
		colour = mix(mix(ground, own_color, own * 0.4) * 0.85, tip, t);
	} else {
		VERTEX.y *= fade;
		float patchy = smoothstep(0.35, 0.65, vnoise(at.xz * 1.7 + 13.0));
		colour = mix(ground, cover_color, covered * mix(patchy, 1.0, t * 0.4) * smoothstep(0.0, 0.5, t)) * (shade + 0.12 * UV.y);
	}
	colour = mix(weathered(colour, at, 0.0), weather_cover_color.rgb, settled(at, 1.0) * (0.25 + 0.5 * t));
	colour *= cloud_light(at, CAMERA_POSITION_WORLD, TIME);
	mist = low_mist_at(at, CAMERA_POSITION_WORLD);
}

void fragment() {
	if (mound < 0.5) {
		if (in_clearing(VERTEX, FRAGCOORD.xy, VIEW_MATRIX, IN_SHADOW_PASS)) {
			discard;
		}
	} else {
		// No edge: the rim breaks up into crumbs of itself and then into the ground.
		float grain = vnoise(rise.xy * 7.0) * 0.6 + vnoise(rise.xy * 19.0) * 0.4;
		if (rise.z < 0.08 + 1.1 * grain - crumbs) {
			discard;
		}
	}
	// The grain of the ground's own drawing, or a mound is a flat patch of paint.
	ALBEDO = mound < 0.5 ? colour : colour * (1.0 + (vnoise(rise.xy * 11.0) - 0.5) * grain_depth);
	// Blades are lit as the ground under them, on both faces; a mound by its own soft shape.
	if (mound < 0.5) {
		NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	}
	ROUGHNESS = 1.0;
	ALBEDO *= 1.0 - mist;
	EMISSION = low_mist.rgb * mist;
}
