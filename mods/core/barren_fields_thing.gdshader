shader_type spatial;
// Everything the settlers of the Barren Fields made (tools/blender/barren_fields_blocks.py, material "bf_thing"):
// planks, sheet metal, cloth, tools, clay, all one material so that a farmstead costs one draw call. Vertex colour:
// red picks the colour below (sixteen places), green is its shade, blue how far it swings in the wind.
render_mode cull_disabled;

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/weather_surface.gdshaderinc"
#include "res://src/client/painted_light.gdshaderinc"

const vec3 PALETTE[16] = {
	vec3(0.165, 0.145, 0.125),  // 0 weathered planks
	vec3(0.085, 0.072, 0.062),  // 1 dark beams
	vec3(0.25, 0.2, 0.14),  // 2 cut wood
	vec3(0.175, 0.1, 0.07),  // 3 rusted sheet
	vec3(0.21, 0.22, 0.225),  // 4 zinc sheet
	vec3(0.26, 0.235, 0.2),  // 5 daub
	vec3(0.42, 0.045, 0.03),  // 6 red cloth
	vec3(0.3, 0.262, 0.2),  // 7 undyed linen
	vec3(0.092, 0.088, 0.088),  // 8 iron
	vec3(0.26, 0.145, 0.095),  // 9 clay
	vec3(0.33, 0.27, 0.16),  // 10 straw, seed
	vec3(0.008, 0.006, 0.005),  // 11 a hollow one cannot see into
	vec3(0.12, 0.098, 0.082),  // 12 dead bark
	vec3(0.085, 0.07, 0.056),  // 13 soil
	vec3(0.19, 0.11, 0.085),  // 14 brick
	vec3(0.085, 0.14, 0.19)  // 15 faded blue paint
};

varying vec3 colour;
varying vec3 world_pos;
varying vec3 world_nrm;
varying float swaying;
varying flat int kind;

float grain(float n) {
	return fract(sin(n * 91.17) * 43758.5453);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	swaying = COLOR.b;
	if (COLOR.b > 0.0) {
		float phase = world_pos.x * 0.9 + world_pos.z * 0.7;
		float swing = sin(TIME * 1.1 + phase) + 0.4 * sin(TIME * 2.7 + phase * 2.3);
		vec3 push = vec3(0.1, 0.015, 0.08) * swing * COLOR.b;
		VERTEX += (inverse(MODEL_MATRIX) * vec4(push, 0.0)).xyz;
		world_pos += push;
	}
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	kind = int(clamp(floor(COLOR.r * 16.0), 0.0, 15.0));
	colour = PALETTE[kind] * (0.5 + COLOR.g);
}

void fragment() {
	// Cloth the camera is about to pass through thins away: washing is never a wall before the eyes.
	if (!IN_SHADOW_PASS && swaying > 0.0) {
		float keep = smoothstep(2.6, 3.6, length(VERTEX));
		if (keep < fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5453)) {
			discard;
		}
	}
	vec3 nrm = normalize(world_nrm);
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	vec3 c = colour;
	// Along a wall: one plank is not the next, a sheet is ribbed and rusts in patches.
	float along = (abs(nrm.x) > abs(nrm.z) ? world_pos.z : world_pos.x);
	float near = clamp(1.0 - fwidth(along) * 9.0, 0.0, 1.0);
	if (kind <= 2 && abs(nrm.y) < 0.6) {
		c *= mix(1.0, 0.74 + 0.44 * grain(floor(along * 4.2)), near);
		c *= mix(1.0, 0.45, step(0.93, fract(along * 4.2)) * near);
	} else if (kind == 3 || kind == 4) {
		c *= 1.0 + 0.2 * sin(along * 34.0) * near;
		float patches = vnoise(world_pos.xz * 1.3 + world_pos.y * 1.9);
		c = mix(c, PALETTE[3] * 0.85, smoothstep(0.55, 0.75, patches) * 0.75);
	} else if (kind == 5) {
		c *= 0.82 + 0.34 * vnoise(world_pos.xz * 3.1 + world_pos.y * 2.3);
	}
	// The stones underfoot, the threshing floor's: mottled and gritty, not one colour a stone.
	if ((kind == 5 || kind == 8 || kind == 12) && nrm.y > 0.7 && abs(world_pos.y) < 0.12) {
		c *= 0.66 + 0.5 * vnoise(world_pos.xz * 1.9) + mix(0.09, 0.18 * vnoise(world_pos.xz * 13.0), near);
		// Dressed by hand: each stone's own run of chisel strokes (its shade says which way), and pits.
		float fine = clamp(1.0 - length(fwidth(world_pos.xz)) * 9.0, 0.0, 1.0);
		float turn = COLOR.g * 53.0;
		float stroke = step(0.82, fract(dot(world_pos.xz, vec2(cos(turn), sin(turn))) * 7.0 + 0.2 * vnoise(world_pos.xz * 5.0)));
		stroke *= step(0.56, vnoise(world_pos.xz * 4.3 + 3.0));  // short, not the grain of a board
		c *= 1.0 - fine * (0.24 * stroke + 0.3 * step(vnoise(world_pos.xz * 17.0), 0.24));
		// The wind lays the fields' dust over them again.
		float silt = 0.7 * vnoise(world_pos.xz * 0.8 + 7.0) + 0.3 * vnoise(world_pos.xz * 5.0);
		c = mix(c, vec3(0.19, 0.15, 0.095), 0.7 * smoothstep(0.57, 0.8, silt));
	}
	ALBEDO = weathered(c, world_pos, nrm.y);
	ROUGHNESS = mix(0.86, 0.5, weather_wet);
	SPECULAR = 0.2 * weather_wet;
}
