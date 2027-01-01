// How things meet the ground they stand on: the ground is banked up against their feet, in its own colour and with its
// own drawing at that spot, and lit as the ground beside it, so that no line is left where the two meet; over it its dust
// fades out up the wall. The height, the texture weights and the textures of the terrain are given by GroundBlend. Needs
// meadow.gdshaderinc.

uniform sampler2D ground_height : filter_linear, repeat_disable;
uniform sampler2D ground_a : filter_linear, repeat_disable;
uniform sampler2D ground_b : filter_linear, repeat_disable;
uniform float ground_origin = 0.5;
uniform float ground_size = 0.0;  // 0: no terrain known, nothing blends
// The sets of the terrain (LevelTextures.LAYERS) as terrain.gdshader has them, and metres per tile of each; 0: none.
uniform sampler2DArray ground_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float ground_tiles[11];
// The share of their drawing that shows, and how much of its own hues (terrain.gdshader, `detail` and `colourful`).
uniform float ground_detail = 0.28;
uniform float ground_hues = 0.0;
// What is bare where there are no textures.
uniform vec3 ground_soil : source_color = vec3(0.2, 0.19, 0.175);
uniform vec3 ground_sand : source_color = vec3(0.36, 0.34, 0.29);
uniform vec3 ground_ash : source_color = vec3(0.13, 0.13, 0.135);
uniform vec3 ground_slabs : source_color = vec3(0.22, 0.24, 0.27);
// The paving, as the terrain draws it (GroundColors).
uniform vec3 slab_stone = vec3(0.71, 0.77, 0.87);
uniform float slab_ground = 0.0;
// A ground of one colour (alpha 1), where the terrain is not drawn with the sets: the floor of a cave.
uniform vec4 ground_plain : source_color = vec4(0.0);

// The mean colour of a set.
vec3 ground_mean(int of_set, vec3 without) {
	return ground_tiles[0] > 0.0 ? textureLod(ground_tex, vec3(0.5, 0.5, float(of_set)), 10.0).rgb : without;
}

// The colour of the ground at `pos` with these texture weights (the two maps of TerrainView).
vec3 ground_colour_of(vec3 pos, vec4 a, vec4 b) {
	if (ground_plain.a > 0.5) {
		return ground_plain.rgb;
	}
	vec3 meadow = meadow_relief(meadow_color(pos.xz, a.g, a.b), b.a * 2.0 - 1.0);
	vec3 ground = meadow;
	if (a.a > 0.01) {
		ground = mix(ground, ground_mean(3, ground_soil), a.a);
	}
	if (b.r > 0.01) {
		ground = mix(ground, ground_mean(4, ground_sand), b.r);
	}
	if (b.g > 0.01) {
		ground = mix(ground, ground_mean(6, ground_ash), b.g);
	}
	if (b.b > 0.01) {
		ground = mix(ground, mix(ground_mean(7, ground_slabs) * slab_stone, meadow * 1.08, slab_ground), b.b);
	}
	return ground;
}

// The colour of the ground under `pos`; the meadow's where no terrain is known.
vec3 ground_colour(vec3 pos) {
	if (ground_size <= 0.0) {
		return ground_plain.a > 0.5 ? ground_plain.rgb : meadow_color(pos.xz, 0.0, 0.0);
	}
	vec2 uv = (pos.xz + vec2(ground_origin)) / ground_size;
	return ground_colour_of(pos, textureLod(ground_a, uv, 0.0), textureLod(ground_b, uv, 0.0));
}

// What is drawn on the ground at `pos`, over its mean colour (1: nothing). `flat_pos` is where on the drawing that is, and
// `dx`, `dy` how it runs over the screen.
vec3 ground_drawing(vec4 a, vec4 b, vec2 flat_pos, vec2 dx, vec2 dy) {
	if (ground_tiles[0] <= 0.0 || ground_plain.a > 0.5) {
		return vec3(1.0);
	}
	int l = 0;
	float most = a.r;
	if (a.g > most) { l = 1; most = a.g; }
	if (a.b > most) { l = 2; most = a.b; }
	if (a.a > most) { l = 3; most = a.a; }
	if (b.r > most) { l = 4; most = b.r; }
	if (b.g > most) { l = 6; most = b.g; }
	float metres = max(ground_tiles[l], 0.01);
	vec3 drawn = textureGrad(ground_tex, vec3(flat_pos / metres, float(l)), dx / metres, dy / metres).rgb;
	vec3 mean = max(textureLod(ground_tex, vec3(0.5, 0.5, float(l)), 10.0).rgb, vec3(0.001));
	vec3 light = vec3(clamp(dot(drawn, vec3(0.333)) / dot(mean, vec3(0.333)), 0.3, 1.8));
	return mix(vec3(1.0), mix(light, clamp(drawn / mean, vec3(0.3), vec3(1.8)), ground_hues), ground_detail);
}

// The colour `col` and the normal `nrm` (of the world) of what stands at `pos` on the ground: up to about `climb` metres
// the ground lies against it, and its dust fades out over several times that, as much of it as `grime` says (0..1).
void stand_on_ground(inout vec3 col, inout vec3 nrm, vec3 pos, float climb, float grime) {
	// The drawing comes down the wall as it lies on the ground, aslant so that no side of a block is drawn out in streaks.
	vec2 flat_pos = pos.xz + pos.y * vec2(0.83, -0.71);
	vec2 dx = dFdx(flat_pos);
	vec2 dy = dFdy(flat_pos);
	if (ground_size <= 0.0) {
		return;
	}
	vec2 uv = (pos.xz + vec2(ground_origin)) / ground_size;
	float under = texture(ground_height, uv).r;
	float above = pos.y - under;
	if (above > climb * 6.0) {
		return;
	}
	vec4 a = texture(ground_a, uv);
	vec4 b = texture(ground_b, uv);
	climb *= 1.0 - 0.7 * b.b;  // little earth gathers on slabs
	// What lies low and flat is dusted, not buried.
	climb *= 1.0 - 0.7 * smoothstep(0.75, 0.95, nrm.y);
	vec3 ground = ground_colour_of(pos, a, b) * ground_drawing(a, b, flat_pos, dx, dy);
	// Mounds: high in one place, hardly there in the next, and flecks at their upper edge.
	float run = pos.x + pos.z * 1.31;
	float mounds = vnoise(vec2(run * 0.55, 5.0)) * 0.6 + vnoise(vec2(run * 1.9, 9.0)) * 0.4;
	float flecks = (vnoise(vec2(run * 7.0, pos.y * 9.0)) - 0.5) * 0.5 + (vnoise(vec2(run * 31.0, pos.y * 37.0)) - 0.5) * 0.5;
	float high = climb * mix(0.35, 1.7, smoothstep(0.2, 0.8, mounds));
	float grown = 1.0 - smoothstep(0.2, 1.1, above / high + flecks * 0.55);
	// Over it the ground's dust dulls the wall, and low down less light gets in.
	float near = 1.0 - smoothstep(0.0, climb * 5.0, above);
	col = mix(col, ground, 0.35 * near * grime);
	col *= 1.0 - 0.24 * grime * near * near;
	col = mix(col, ground * mix(1.0, 0.88, clamp(above / high, 0.0, 1.0)), grown);
	// Lit as the ground it is part of.
	float step_m = 1.0 / ground_size;
	vec3 lies = vec3(under - texture(ground_height, uv + vec2(step_m, 0.0)).r, 1.0,
			under - texture(ground_height, uv + vec2(0.0, step_m)).r);
	nrm = normalize(mix(nrm, normalize(lies) + vec3(nrm.x, 0.0, nrm.z) * 0.35, grown));
}

// The same for what keeps its own light.
vec3 meet_ground(vec3 col, vec3 pos, float climb, float grime) {
	vec3 nrm = vec3(0.0);
	stand_on_ground(col, nrm, pos, climb, grime);
	return col;
}
