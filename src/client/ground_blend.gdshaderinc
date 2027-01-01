// How things meet the ground they stand on: the ground climbs a little way up them, with a ragged edge, in its own
// colour at that spot (meadow, soil, sand, ash or slabs), and grime darkens what is just above. The height and the
// texture weights of the terrain are read from textures (GroundBlend). Needs meadow.gdshaderinc.

uniform sampler2D ground_height : filter_linear, repeat_disable;
uniform sampler2D ground_a : filter_linear, repeat_disable;
uniform sampler2D ground_b : filter_linear, repeat_disable;
uniform float ground_origin = 0.5;
uniform float ground_size = 0.0;  // 0: no terrain known, nothing blends
uniform vec3 ground_soil : source_color = vec3(0.2, 0.19, 0.175);
uniform vec3 ground_sand : source_color = vec3(0.36, 0.34, 0.29);
uniform vec3 ground_ash : source_color = vec3(0.13, 0.13, 0.135);

// The colour of the ground at `pos` with these texture weights (the two maps of TerrainView).
vec3 ground_colour_of(vec3 pos, vec4 a, vec4 b) {
	vec3 ground = mix(meadow_relief(meadow_color(pos.xz, a.g, a.b), b.a * 2.0 - 1.0), ground_soil, clamp(a.a + b.b * 0.6, 0.0, 1.0));
	return mix(mix(ground, ground_sand, b.r), ground_ash, b.g);
}

// The colour of the ground under `pos`; the meadow's where no terrain is known.
vec3 ground_colour(vec3 pos) {
	if (ground_size <= 0.0) {
		return meadow_color(pos.xz, 0.0, 0.0);
	}
	vec2 uv = (pos.xz + vec2(ground_origin)) / ground_size;
	return ground_colour_of(pos, textureLod(ground_a, uv, 0.0), textureLod(ground_b, uv, 0.0));
}

// `col` standing at `pos`: overgrown by the ground up to about `climb` metres above it, and darkened near it by `grime` (0..1).
vec3 meet_ground(vec3 col, vec3 pos, float climb, float grime) {
	if (ground_size <= 0.0) {
		return col;
	}
	vec2 uv = (pos.xz + vec2(ground_origin)) / ground_size;
	float above = pos.y - texture(ground_height, uv).r;
	if (above > climb * 6.0) {
		return col;
	}
	vec4 a = texture(ground_a, uv);
	vec4 b = texture(ground_b, uv);
	climb *= 1.0 - 0.65 * b.b;  // little earth gathers on slabs
	vec3 ground = ground_colour_of(pos, a, b);
	float run = pos.x + pos.z * 1.31;
	float ragged = vnoise(vec2(run * 1.1, pos.y * 0.7 + 5.0)) * 0.5 + vnoise(vec2(run * 4.3, pos.y * 3.0)) * 0.3
			+ vnoise(vec2(run * 13.0, pos.y * 9.0)) * 0.2;
	col *= mix(1.0 - 0.32 * grime, 1.0, smoothstep(0.0, climb * 5.0, above));
	float grown = 1.0 - smoothstep(0.75, 1.0, above / (climb * mix(0.25, 1.9, ragged)));
	return mix(col, ground * 0.92, grown);
}
