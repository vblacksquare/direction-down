shader_type spatial;
// The containers of the ancients (chests, crates, urns): the same dark stone and pale worn edges as their towers, in
// the painted light of the world (painted_light.gdshaderinc), with the ground creeping up from the foot. Hardly any
// drawing: broad stains only. The vertex colours come from tools/blender/build_map_objects.py: red = 1 - edge,
// green = occlusion; white means neither.

uniform vec4 albedo : source_color = vec4(1.0);
uniform float height = 1.0;  // of the model, metres
uniform float moss = 1.0;
uniform float blades = 0.0;  // 1: the grass round its foot
uniform float reach = 0.11;  // metres the ground climbs up it

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/ground_blend.gdshaderinc"
#define SOFT_LIGHT
#include "res://src/client/painted_light.gdshaderinc"

varying vec3 local_pos;
varying vec3 world_pos;
varying vec3 world_nrm;

void vertex() {
	local_pos = VERTEX;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 side = vec2(local_pos.x + local_pos.z * 1.3, local_pos.y);
	float stain = vnoise(side * vec2(4.0, 2.2) + 3.0) * 0.65 + vnoise(side * vec2(11.0, 6.0)) * 0.35;
	float worn = vnoise(side * 9.0 + 5.0);
	float edge = 1.0 - COLOR.r;
	float crease = 1.0 - COLOR.g;
	vec3 c = albedo.rgb * mix(0.72, 1.12, smoothstep(0.0, 0.8, local_pos.y / height)) * mix(0.82, 1.14, stain);
	c *= 1.0 - 0.6 * smoothstep(0.15, 0.8, crease);
	c = mix(c, c * 1.55 + vec3(0.025, 0.028, 0.032), edge * smoothstep(0.15, 0.45, worn));
	// Moss lies thin on what faces up; the ground itself climbs the foot.
	float ragged = vnoise(world_pos.xz * 5.0 + world_pos.y * 3.0) * 0.6 + vnoise(side * 17.0) * 0.4;
	float lie = smoothstep(0.62, 0.72, world_nrm.y * 0.62 + ragged * 0.4 - 0.1);
	c = mix(c, meadow_color(world_pos.xz, 0.5, 0.0) * 0.95, lie * 0.7 * moss);
	vec3 stood = c;
	vec3 lit = normalize(world_nrm);
	stand_on_ground(stood, lit, world_pos, reach, 1.0 - blades);
	ALBEDO = mix(c, stood, moss);
	ROUGHNESS = 0.9;
	// Blades are lit like the ground they grow on.
	NORMAL = mix(NORMAL, (VIEW_MATRIX * vec4(lit, 0.0)).xyz, moss);
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, blades));
	SPECULAR = 0.0;
}
