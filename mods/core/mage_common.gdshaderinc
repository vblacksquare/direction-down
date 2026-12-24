// What the mage's spells share: noise, the height of the terrain, and the colours of her fire. The values are chosen by
// what the game's picture (its tone mapping) makes of them: anything brighter turns pale there.

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/ground_blend.gdshaderinc"
#include "res://src/client/flame.gdshaderinc"

// r: soft clouds, g: round billows, b: a net of veins, a: fine streaks along y. It tiles.
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

// Where the terrain is at `at` (world); at.y where it is not known.
float ground_at(vec3 at) {
	return ground_size > 0.0 ? textureLod(ground_height, (at.xz + vec2(ground_origin)) / ground_size, 0.0).r : at.y;
}

// The colour of fire by its heat, 0 to 1, in flat tones: soot, ember, red, orange, amber, white-hot.
vec3 fire_color(float heat) {
	vec3 c = mix(vec3(0.022, 0.005, 0.004), vec3(0.2, 0.006, 0.0), cut(0.08, heat));
	c = mix(c, vec3(0.6, 0.02, 0.0), cut(0.2, heat));
	c = mix(c, vec3(0.95, 0.075, 0.0), cut(0.38, heat));
	c = mix(c, vec3(1.35, 0.22, 0.002), cut(0.64, heat));
	return mix(c, vec3(2.5, 0.85, 0.03), cut(0.92, heat));
}

// The colour of blood by how much light is on it, 0 to 1, in flat tones; `old` 0: arterial, bright scarlet, 1: venous, dark
// and thick, its lights those of the cold sky.
vec3 blood_color(float lit, float old) {
	vec3 c = mix(mix(vec3(0.075, 0.0, 0.004), vec3(0.016, 0.0005, 0.0025), old), mix(vec3(0.24, 0.0, 0.009), vec3(0.055, 0.001, 0.006), old), cut(0.2, lit));
	c = mix(c, mix(vec3(0.52, 0.0, 0.014), vec3(0.115, 0.001, 0.009), old), cut(0.42, lit));
	c = mix(c, mix(vec3(0.95, 0.006, 0.03), vec3(0.23, 0.002, 0.016), old), cut(0.7, lit));
	return mix(c, mix(vec3(3.6, 0.42, 0.32), vec3(0.40, 0.25, 0.29), old), cut(0.94, lit));
}
