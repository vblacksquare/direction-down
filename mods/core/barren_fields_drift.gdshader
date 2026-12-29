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
	vec3 laid = colour;
	if (ragged) {
		// Grain by grain, and nearer the eye each grain by itself.
		float grit = fract(sin(dot(floor(world_pos.xz * 34.0), vec2(12.9898, 78.233))) * 43758.5453);
		grit = mix(0.5, grit, clamp(1.0 - length(fwidth(world_pos.xz)) * 20.0, 0.0, 1.0));
		if (cover < 0.4 * vnoise(world_pos.xz * 8.0) + 0.2 * vnoise(world_pos.xz * 31.0) + 0.4 * grit) {
			discard;
		}
		laid *= 0.84 + 0.22 * vnoise(world_pos.xz * 3.5) + 0.16 * grit;
	}
	vec3 nrm = normalize(world_nrm);
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ALBEDO = weathered(laid, world_pos, nrm.y);
	ROUGHNESS = 0.85;
	SPECULAR = 0.1;
}
