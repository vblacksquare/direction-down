shader_type spatial;
// The things people left in the streets of the last city (tools/blender/city_blocks.py, material "nc_goods"): cloth,
// wood, clay, straw, fruit, all one material so that they cost one draw call. Vertex colour: red picks the colour
// below (sixteen places), green is its shade, blue how far it swings in the wind (washing on a line).
render_mode cull_disabled;

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/weather_surface.gdshaderinc"
#include "res://src/client/painted_light.gdshaderinc"

const vec3 PALETTE[16] = {
	vec3(0.42, 0.42, 0.45),  // 0 undyed linen
	vec3(0.12, 0.17, 0.27),  // 1 blue cloth
	vec3(0.27, 0.13, 0.11),  // 2 faded madder
	vec3(0.25, 0.2, 0.1),  // 3 ochre cloth
	vec3(0.11, 0.17, 0.14),  // 4 green cloth
	vec3(0.16, 0.11, 0.07),  // 5 wood
	vec3(0.3, 0.22, 0.14),  // 6 cut wood
	vec3(0.27, 0.13, 0.08),  // 7 clay
	vec3(0.3, 0.25, 0.13),  // 8 straw, wicker
	vec3(0.33, 0.11, 0.06),  // 9 red fruit
	vec3(0.36, 0.25, 0.07),  // 10 yellow fruit, grain
	vec3(0.12, 0.19, 0.08),  // 11 leaves
	vec3(0.04, 0.045, 0.05),  // 12 iron
	vec3(0.34, 0.34, 0.33),  // 13 pale stone, glaze
	vec3(0.09, 0.11, 0.16),  // 14 water in a jar
	vec3(0.2, 0.19, 0.2)  // 15 sacking
};

varying vec3 colour;
varying vec3 world_pos;
varying vec3 world_nrm;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (COLOR.b > 0.0) {
		float phase = world_pos.x * 0.9 + world_pos.z * 0.7;
		float swing = sin(TIME * 1.3 + phase) + 0.4 * sin(TIME * 3.1 + phase * 2.3);
		vec3 push = vec3(0.09, 0.015, 0.075) * swing * COLOR.b;
		VERTEX += (inverse(MODEL_MATRIX) * vec4(push, 0.0)).xyz;
		world_pos += push;
	}
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	colour = PALETTE[int(clamp(floor(COLOR.r * 16.0), 0.0, 15.0))] * (0.5 + COLOR.g);
}

void fragment() {
	// What the camera is about to pass through at its own height thins away: washing is never a wall before the eyes.
	if (!IN_SHADOW_PASS && world_pos.y > CAMERA_POSITION_WORLD.y - 1.6) {
		float keep = smoothstep(2.5, 4.5, length(VERTEX));
		if (keep < fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5453)) {
			discard;
		}
	}
	vec3 nrm = normalize(world_nrm);
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ALBEDO = weathered(colour, world_pos, nrm.y);
	ROUGHNESS = mix(0.85, 0.5, weather_wet);
	SPECULAR = 0.2 * weather_wet;
}
