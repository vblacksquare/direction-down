shader_type spatial;
// toon.gdshader for a MultiMesh playing a vertex animation texture (natural surfaces of animated enemies).
#include "res://src/client/toon_light.gdshaderinc"
#include "res://src/client/toon_surface.gdshaderinc"
#include "res://src/client/vat.gdshaderinc"

void vertex() {
	vec3 position;
	vec3 normal;
	vec3 outline_normal;
	vat_sample(UV.x, INSTANCE_CUSTOM, position, normal, outline_normal);
	VERTEX = position;
	NORMAL = normal;
}
