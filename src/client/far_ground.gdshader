shader_type spatial;
// The land beyond the generated world (FarGround): the colours of the meadow in broad patches, bare soil between.

uniform vec3 soil_color : source_color = vec3(0.2, 0.19, 0.175);

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/weather_surface.gdshaderinc"
#include "res://src/client/painted_light.gdshaderinc"

varying vec3 world_pos;
varying vec3 cloud_tint;
varying float mist;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	cloud_tint = cloud_light(world_pos, CAMERA_POSITION_WORLD, TIME);
	mist = low_mist_at(world_pos, CAMERA_POSITION_WORLD);
}

void fragment() {
	vec2 xz = world_pos.xz;
	float broad = vnoise(xz * 0.006 + 13.0);
	vec3 c = meadow_color(xz, smoothstep(0.35, 0.7, broad), 0.0);
	float bare = smoothstep(0.6, 0.7, vnoise(xz * 0.011 + 41.0) * 0.75 + vnoise(xz * 0.05) * 0.25);
	ALBEDO = weathered(mix(c, soil_color, bare * 0.7) * 0.97, world_pos, 1.0) * cloud_tint;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	ALBEDO *= 1.0 - mist;
	EMISSION = low_mist.rgb * mist;
}
