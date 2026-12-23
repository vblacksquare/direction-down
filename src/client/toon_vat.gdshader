shader_type spatial;
// toon.gdshader for a MultiMesh playing a vertex animation texture (natural surfaces of animated enemies).
#include "res://src/client/toon_light.gdshaderinc"
#include "res://src/client/toon_surface.gdshaderinc"
#include "res://src/client/vat.gdshaderinc"

void vertex() {
	vec3 position;
	vec3 normal;
	vec3 outline_normal;
	vec4 frames = INSTANCE_CUSTOM;
	vec4 back = vec4(0.0);
	if (horde) {
		horde_sample(INSTANCE_CUSTOM, frames, back);
	}
	vat_sample(UV.x, frames, position, normal, outline_normal);
	if (horde) {
		position = horde_place(position, back, MODEL_MATRIX);
		normal = horde_turn(normal, back, MODEL_MATRIX);
	}
	VERTEX = position;
	NORMAL = normal;
}
