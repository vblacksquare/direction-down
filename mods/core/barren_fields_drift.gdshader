shader_type spatial;
// What lies over the ground of the Barren Fields (barren_fields_ground.gd): dead weeds, reeds, stones, straw. The
// vertex colour is what it is painted; what stands bends with the wind the higher up it is.
render_mode cull_disabled;

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/weather_surface.gdshaderinc"
#include "res://src/client/painted_light.gdshaderinc"

// How far a metre of it swings.
uniform float swing = 1.0;
// Dust has no edge: where the vertex colour's alpha falls, only grains of it are left (barren_fields_tilth.gd).
uniform bool ragged = false;

varying float cover;

varying vec3 colour;
varying vec3 world_pos;
varying vec3 world_nrm;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float high = max(VERTEX.y, 0.0);
	float wave = sin(TIME * 1.3 - world_pos.x * 0.19 - world_pos.z * 0.13) + 0.4 * sin(TIME * 3.1 + root.x + world_pos.z);
	VERTEX.x += high * high * swing * 0.045 * wave;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	colour = COLOR.rgb;
	cover = COLOR.a;
}

void fragment() {
	if (ragged && cover < 0.55 * vnoise(world_pos.xz * 8.0) + 0.45 * vnoise(world_pos.xz * 31.0)) {
		discard;
	}
	vec3 nrm = normalize(world_nrm);
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ALBEDO = weathered(colour, world_pos, nrm.y);
	ROUGHNESS = 0.85;
	SPECULAR = 0.1;
}
