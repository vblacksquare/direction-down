shader_type spatial;
// The containers of the ancients (chests, crates, urns): the same dark stone and pale worn edges as their towers, in
// the painted light of the world (painted_light.gdshaderinc), with the meadow creeping up from the foot. Hardly any
// drawing: broad stains only. The vertex colours come from tools/blender/build_map_objects.py: red = 1 - edge,
// green = occlusion; white means neither.

uniform vec4 albedo : source_color = vec4(1.0);
uniform float height = 1.0;  // of the model, metres
uniform float moss = 1.0;

#include "res://src/client/meadow.gdshaderinc"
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
	// Moss: ragged, thick at the foot, thin on what faces up.
	float ragged = vnoise(world_pos.xz * 5.0 + world_pos.y * 3.0) * 0.6 + vnoise(side * 17.0) * 0.4;
	float foot = smoothstep(0.24, 0.02, local_pos.y + (ragged - 0.5) * 0.3);
	float lie = smoothstep(0.62, 0.72, world_nrm.y * 0.62 + ragged * 0.4 - 0.1);
	c = mix(c, meadow_color(world_pos.xz, 0.5, 0.0) * 0.95, max(foot * 0.85, lie * 0.7) * moss);
	ALBEDO = c;
	ROUGHNESS = 0.9;
	SPECULAR = 0.0;
}
