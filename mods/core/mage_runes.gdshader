shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_mix, depth_draw_never;
// A ring of the mage's runes that lies on the ground, bent over the terrain. Mesh (MageFx.ring_mesh): flat, of radius 1.

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/ground_blend.gdshaderinc"

uniform vec3 color : source_color = vec3(1.0, 0.42, 0.1);
uniform float radius = 10.0;
uniform float grown = 1.0;
uniform float turn = 0.0;
uniform float lift = 0.14;
uniform float strength = 1.0;

// Where a corner at `at` (world) lies on the terrain, `lift` metres over it.
float ground_at(vec3 at) {
	return ground_size > 0.0 ? textureLod(ground_height, (at.xz + vec2(ground_origin)) / ground_size, 0.0).r : at.y;
}

void vertex() {
	vec2 flat_at = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy * radius * max(grown, 0.001);
	vec3 at = (MODEL_MATRIX * vec4(flat_at.x, 0.0, flat_at.y, 1.0)).xyz;
	at.y = ground_at(at) + lift;
	vec3 seen = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	// A little towards the eye, or the ground would show through between the corners.
	seen *= 1.0 - min(0.004 + 0.03 / max(length(seen), 0.5), 0.05);
	POSITION = PROJECTION_MATRIX * vec4(seen, 1.0);
}

void fragment() {
	ALBEDO = color * 1.9;
	ALPHA = strength;
}
