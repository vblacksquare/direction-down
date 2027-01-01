shader_type spatial;
// The leaves and hanging moss of the trees (tools/blender/tree_kit.py, and roots_view.gd's crowns): cards cut out of
// one grey atlas and coloured here. COLOR.r: how much light this part of the crown gets, COLOR.g: how free it sways,
// COLOR.b: a hue of its own. The normals are those of the cloud of leaves a card belongs to, so it is lit as one body.

// No shadows are taken: the cards of one crown would cut hard edges into each other.
render_mode cull_disabled, shadows_disabled;

uniform sampler2D atlas : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 leaf_dark : source_color = vec3(0.115, 0.165, 0.125);
uniform vec3 leaf_mid : source_color = vec3(0.23, 0.3, 0.185);
uniform vec3 leaf_lit : source_color = vec3(0.38, 0.445, 0.265);
// Hanging moss: pale, greyer than the leaves.
uniform vec3 moss_dark : source_color = vec3(0.19, 0.24, 0.17);
uniform vec3 moss_lit : source_color = vec3(0.47, 0.53, 0.37);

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
	// A slow stir of a whole bough, and a quicker one of what hangs free.
	float slow = sin(TIME * 0.6 + world_pos.x * 0.21 + world_pos.y * 0.17 + world_pos.z * 0.19) * 0.07;
	float quick = sin(TIME * 1.4 + world_pos.x * 1.3 + world_pos.z * 1.7) * COLOR.g * 0.12;
	VERTEX.x += slow + quick;
	VERTEX.z += slow * 0.6 + quick * 0.7;
	cloud_tint = mix(vec3(1.0), cloud_light(world_pos, CAMERA_POSITION_WORLD, TIME), 0.5);
	mist = low_mist_at(world_pos, CAMERA_POSITION_WORLD);
}

void fragment() {
	vec4 leaf = texture(atlas, UV);
	// Far off the small leaves thin out in the smaller copies of the atlas: given back here.
	vec2 px = fwidth(UV * vec2(textureSize(atlas, 0)));
	float alpha = leaf.a * (1.0 + clamp(log2(max(max(px.x, px.y), 1.0)), 0.0, 4.0) * 0.12);
	// A card turned edge on to the eye gives way, or it is a line drawn through the crown.
	vec3 face = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	alpha *= smoothstep(0.04, 0.26, abs(dot(face, VIEW)));
	ALPHA = alpha;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	vec3 nrm = normalize(world_nrm);
	float high = COLOR.r + (leaf.r - 0.62) * 0.85 + nrm.y * 0.1 - 0.06;
	vec3 col;
	if (UV.x > 0.665) {
		col = mix(moss_dark, moss_lit, smoothstep(0.25, 0.95, high));
	} else {
		col = mix(leaf_dark, leaf_mid, smoothstep(0.2, 0.55, high));
		col = mix(col, leaf_lit, smoothstep(0.62, 0.98, high));
		col *= mix(vec3(0.9, 0.98, 1.06), vec3(1.14, 1.04, 0.82), COLOR.b);
	}
	ALBEDO = weathered(col, world_pos, 1.0) * cloud_tint;
	ROUGHNESS = 0.9;
	SPECULAR = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(nrm, 0.0)).xyz);
	BACKLIGHT = leaf_lit * 0.35;
	ALBEDO *= 1.0 - mist;
	EMISSION = low_mist.rgb * mist;
}
