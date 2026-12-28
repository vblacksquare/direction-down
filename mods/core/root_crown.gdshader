shader_type spatial;
// The crowns of the Great Roots: masses of leaves (the material "crown" of the pieces, and what roots_view.gd puts
// high on the roots) and the single leaves standing off them ("sprig", `sprigs` on). COLOR.r: how light the mass is,
// darker low down. Three calm greens: the underside, the flank, the top.

// They take no shadows: the masses of one crown would cut hard-edged facets into each other.
render_mode cull_disabled, shadows_disabled;

uniform vec3 leaf_dark : source_color = vec3(0.17, 0.235, 0.165);
uniform vec3 leaf_mid : source_color = vec3(0.27, 0.35, 0.215);
uniform vec3 leaf_lit : source_color = vec3(0.39, 0.46, 0.29);
uniform bool sprigs = false;

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/weather_surface.gdshaderinc"
#include "res://src/client/painted_light.gdshaderinc"

varying vec3 world_pos;
varying vec3 world_nrm;
varying vec3 cloud_tint;
varying float mist;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// A slow stir, the same for a mass and the leaves round it.
	float sway = sin(TIME * 0.6 + world_pos.x * 0.21 + world_pos.y * 0.17 + world_pos.z * 0.19) * 0.09;
	VERTEX.x += sway;
	VERTEX.z += sway * 0.6;
	cloud_tint = mix(vec3(1.0), cloud_light(world_pos, CAMERA_POSITION_WORLD, TIME), 0.5);
	mist = low_mist_at(world_pos, CAMERA_POSITION_WORLD);
}

void fragment() {
	vec3 face = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	float seen = abs(dot(face, VIEW));
	// Clumps of leaves about a hand across: they break the rim of a mass and mottle its face.
	float clump = vnoise(vec2(world_pos.x + world_pos.y * 0.63, world_pos.z - world_pos.y * 0.71) * 2.1);
	if (sprigs) {
		if (seen < 0.12) {
			discard;
		}
	} else if (seen < 0.55 && clump > seen * 1.7) {
		discard;
	}
	vec3 nrm = normalize(world_nrm) * (FRONT_FACING ? 1.0 : -1.0);
	float broad = vnoise(vec2(world_pos.x + world_pos.y, world_pos.z - world_pos.y) * 0.75);
	float high = nrm.y * 0.3 + (COLOR.r - 0.62) * 1.1 + 0.46 + (broad - 0.5) * 0.55 + (clump - 0.5) * 0.3;
	vec3 col = mix(leaf_dark, leaf_mid, smoothstep(0.3, 0.38, high));
	col = mix(col, leaf_lit, smoothstep(0.62, 0.7, high));
	// Inside a mass seen through its rim.
	col *= FRONT_FACING || sprigs ? 1.0 : 0.72;
	ALBEDO = weathered(col, world_pos, 1.0) * cloud_tint;
	ROUGHNESS = 0.9;
	SPECULAR = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(nrm + vec3(0.0, 0.85, 0.0)), 0.0)).xyz);
	BACKLIGHT = leaf_lit * 0.4;
	ALBEDO *= 1.0 - mist;
	EMISSION = low_mist.rgb * mist;
}
