shader_type spatial;
// The terrain of the level, textured: eight tileable sets (grass, moss, straw, mud, sand, rock, ash, relic) blended
// by a splat map (two RGBA8 textures, one pixel per metre: grass, moss, straw, mud / sand, ash, relic) and by the
// slope (rock). Textures are mapped from world coordinates, so nothing knows the chunks of the mesh:
//  * anti-tiling: close up every set is sampled twice, at two scales and orientations, mixed by slow noise;
//  * rock on steep slopes is projected from three sides, strata horizontal;
//  * where sets meet, the higher surface wins (the height is in the alpha of the albedo): soil fills the joints of
//    the slabs, stones stick out of the mud, no soft cross-fades;
//  * the picture is calm: a set gives its mean colour, and only a share (`detail`) of what is drawn on it; grass,
//    moss and straw take the colour of the meadow (meadow.gdshaderinc) instead, which the blades have too;
//  * rock carries a second, much larger sample as light and shade, which hides the repeat on big slopes;
//  * the light is the flat, banded one of the whole world (painted_light.gdshaderinc);
//  * far away only one sample per set is taken and the normal maps fade out (cost and shimmer).
// Vertex colour is a near-neutral tone variation (x1.5), the large-scale patchiness over the tiles.
// Sets are Texture2DArrays: albedo (sRGB), normal (RG, OpenGL convention), orm (R occlusion, G roughness).

uniform sampler2DArray albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray normal_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray orm_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D splat_a : filter_linear, repeat_disable;
uniform sampler2D splat_b : filter_linear, repeat_disable;
// Metres per tile of every layer (LevelTextures.LAYERS).
uniform float tiles[11];
uniform float splat_origin = 265.5;
uniform float splat_size = 531.0;
// -1 for the OpenGL green channel (up the image), +1 for DirectX.
uniform float flip_green = -1.0;
uniform float normal_strength = 0.4;
// The share of the drawing of the textures that shows over their mean colour; more on the slabs, whose joints matter.
uniform float detail = 0.28;
uniform float slab_detail = 0.75;
// How much of the drawing's own hues grass, moss and straw keep round the colour of the meadow: 0 none, they are light
// and shade only.
uniform float colourful = 0.0;
// The ancients' paving: dark blue-grey stone against the pale meadow, the one drawn shape in the land. A planet
// may dust it with the colour of its ground instead (LevelAtmosphere paving_stone, paving_dust, paving_joints).
uniform vec3 slab_stone = vec3(0.71, 0.77, 0.87);
uniform float slab_ground = 0.0;
// How far the stone is pulled toward grey (LevelAtmosphere paving_grey), and by how many metres from the eye it has
// sunk into the grass (paving_reach; 0: never). With a reach it keeps to flat ground too: on a slope or from afar a
// dark field of slabs lies on the land like spilled ink.
uniform float slab_grey = 0.0;
uniform float slab_reach = 0.0;
// The line a tide leaves on the shore.
uniform vec3 wrack_color : source_color = vec3(0.5, 0.5, 0.52);
uniform vec3 soil_color : source_color = vec3(0.2, 0.19, 0.175);
uniform float near_end = 55.0;
uniform float normal_fade_start = 40.0;
uniform float normal_fade_end = 120.0;

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/weather_surface.gdshaderinc"
#include "res://src/client/painted_light.gdshaderinc"
#include "res://src/client/shore_wet.gdshaderinc"

varying vec3 world_pos;
varying vec3 world_nrm;
varying vec3 cloud_tint;
varying float mist;
varying vec3 clump;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	cloud_tint = cloud_light(world_pos, CAMERA_POSITION_WORLD, TIME);
	mist = low_mist_at(world_pos, CAMERA_POSITION_WORLD);
	clump = meadow_clumps(world_pos.xz, CAMERA_POSITION_WORLD);
}

// What a surface of this height weighs where sets meet.
float on_top(float height) {
	return exp2((height - 0.5) * 9.0);
}

// The colour `base` with a share of the drawing of a set over it.
vec3 calm(vec3 drawn, vec3 mean, vec3 base, float share) {
	float ratio = dot(drawn, vec3(0.333)) / max(dot(mean, vec3(0.333)), 0.001);
	return base * mix(1.0, clamp(ratio, 0.3, 1.8), share);
}

// One set seen from above, added into the running sums with weight w (the sums are divided by `total` at the end).
void add_flat(int idx, float w, vec2 xz, vec2 gx, vec2 gy, float second, float mask, vec3 meadow,
		inout vec3 col, inout vec3 pert, inout float occl, inout float total) {
	if (w < 0.01) {
		return;
	}
	float tile = tiles[idx];
	float l = float(idx);
	vec2 uv = xz / tile;
	vec2 dx = gx / tile;
	vec2 dy = gy / tile;
	vec4 alb = textureGrad(albedo_tex, vec3(uv, l), dx, dy);
	vec2 nt = textureGrad(normal_tex, vec3(uv, l), dx, dy).rg * 2.0 - 1.0;
	vec2 orm = textureGrad(orm_tex, vec3(uv, l), dx, dy).rg;
	if (second > 0.0) {
		mat2 r = mat2(vec2(0.8253, 0.5646), vec2(-0.5646, 0.8253));
		float tile2 = tile * 1.73;
		vec2 uv2 = (r * xz) / tile2 + vec2(0.37 * l, 0.61);
		vec2 dx2 = (r * gx) / tile2;
		vec2 dy2 = (r * gy) / tile2;
		vec4 alb2 = textureGrad(albedo_tex, vec3(uv2, l), dx2, dy2);
		vec2 nt2 = textureGrad(normal_tex, vec3(uv2, l), dx2, dy2).rg * 2.0 - 1.0;
		vec2 orm2 = textureGrad(orm_tex, vec3(uv2, l), dx2, dy2).rg;
		// The second sample is turned: turn its normal back to the world.
		nt2 = transpose(r) * nt2;
		float m = mask * second;
		alb = mix(alb, alb2, m);
		nt = mix(nt, nt2, m);
		orm = mix(orm, orm2, m);
	}
	vec3 mean = textureLod(albedo_tex, vec3(uv, l), 10.0).rgb;
	vec3 base = idx < 3 ? meadow : (idx == 7 ? mix(mean * slab_stone, meadow * 1.08, slab_ground) : mean);
	if (idx < 3 && colourful > 0.0) {
		vec3 hue = (alb.rgb / max(dot(alb.rgb, vec3(0.333)), 0.001)) / max(mean / max(dot(mean, vec3(0.333)), 0.001), vec3(0.05));
		base *= mix(vec3(1.0), clamp(hue, 0.5, 1.6), colourful);
	}
	alb.rgb = calm(alb.rgb, mean, base, idx == 7 ? slab_detail : detail);
	w *= on_top(alb.a);
	total += w;
	col += alb.rgb * w;
	pert += vec3(nt.x, 0.0, flip_green * nt.y) * w;
	occl += orm.r * w;
}

// The rock set projected from three sides: strata run along the horizontal on the sides.
void add_rock(float w, vec3 pos, vec3 nrm, vec3 gx, vec3 gy,
		inout vec3 col, inout vec3 pert, inout float occl, inout float total) {
	if (w < 0.01) {
		return;
	}
	float tile = tiles[5];
	float l = 5.0;
	vec3 b = pow(abs(nrm), vec3(4.0));
	b /= (b.x + b.y + b.z + 0.0001);
	vec4 alb = vec4(0.0);
	vec2 orm = vec2(0.0);
	vec3 p = vec3(0.0);
	if (b.y > 0.01) {
		vec2 uv = pos.xz / tile;
		vec2 dx = gx.xz / tile;
		vec2 dy = gy.xz / tile;
		alb += textureGrad(albedo_tex, vec3(uv, l), dx, dy) * b.y;
		orm += textureGrad(orm_tex, vec3(uv, l), dx, dy).rg * b.y;
		vec2 nt = textureGrad(normal_tex, vec3(uv, l), dx, dy).rg * 2.0 - 1.0;
		p += vec3(nt.x, 0.0, flip_green * nt.y) * b.y;
	}
	if (b.x > 0.01) {
		// Facing x: u up the wall (y), v along it (z).
		vec2 uv = vec2(pos.y, pos.z) / tile;
		vec2 dx = vec2(gx.y, gx.z) / tile;
		vec2 dy = vec2(gy.y, gy.z) / tile;
		alb += textureGrad(albedo_tex, vec3(uv, l), dx, dy) * b.x;
		orm += textureGrad(orm_tex, vec3(uv, l), dx, dy).rg * b.x;
		vec2 nt = textureGrad(normal_tex, vec3(uv, l), dx, dy).rg * 2.0 - 1.0;
		p += vec3(0.0, nt.x, flip_green * nt.y) * b.x;
	}
	if (b.z > 0.01) {
		// Facing z: u up the wall (y), v along it (x).
		vec2 uv = vec2(pos.y, pos.x) / tile;
		vec2 dx = vec2(gx.y, gx.x) / tile;
		vec2 dy = vec2(gy.y, gy.x) / tile;
		alb += textureGrad(albedo_tex, vec3(uv, l), dx, dy) * b.z;
		orm += textureGrad(orm_tex, vec3(uv, l), dx, dy).rg * b.z;
		vec2 nt = textureGrad(normal_tex, vec3(uv, l), dx, dy).rg * 2.0 - 1.0;
		p += vec3(flip_green * nt.y, nt.x, 0.0) * b.z;
	}
	// The same picture several times larger, as light and shade only: broad stains.
	vec2 side = b.x > b.z ? pos.zy : pos.xy;
	vec2 big = (b.y > 0.6 ? pos.xz : side) / (tile * 5.3);
	vec3 mean = textureLod(albedo_tex, vec3(0.5, 0.5, l), 10.0).rgb;
	alb.rgb = calm(texture(albedo_tex, vec3(big, l)).rgb, mean, calm(alb.rgb, mean, mean, detail), 0.4);
	w *= on_top(alb.a);
	total += w;
	col += alb.rgb * w;
	pert += p * w;
	occl += orm.r * w;
}

void fragment() {
	vec3 pos = world_pos;
	vec3 nrm = normalize(world_nrm);
	vec2 xz = pos.xz;
	vec2 suv = (xz + vec2(splat_origin)) / splat_size;
	vec4 a = texture(splat_a, suv);
	vec4 b = texture(splat_b, suv);
	float dist = length(pos - CAMERA_POSITION_WORLD);

	// Rock from the slope, its edge broken up by noise.
	float slope_n = nrm.y + (vnoise(xz * 0.35) - 0.5) * 0.12;
	float rock = 1.0 - smoothstep(0.62, 0.82, slope_n);
	float level = 1.0 - rock;

	// Weights of the flat sets, edges broken up by noise; they share what the rock leaves.
	float w[8];
	w[0] = a.r * (0.7 + 0.6 * vnoise(xz * 1.3));
	w[1] = a.g * (0.7 + 0.6 * vnoise(xz * 1.7 + 11.0));
	w[2] = a.b * (0.7 + 0.6 * vnoise(xz * 1.5 + 23.0));
	w[3] = a.a * (0.7 + 0.6 * vnoise(xz * 2.1 + 37.0));
	w[4] = b.r * (0.7 + 0.6 * vnoise(xz * 1.9 + 51.0));
	w[5] = 0.0;
	w[6] = b.g * (0.7 + 0.6 * vnoise(xz * 2.3 + 67.0));
	w[7] = b.b * (0.7 + 0.6 * vnoise(xz * 0.9 + 83.0));
	if (slab_reach > 0.0) {
		float far = dist * (0.75 + 0.5 * vnoise(xz * 0.21 + 71.0));
		float kept = (1.0 - smoothstep(slab_reach * 0.4, slab_reach, far)) * smoothstep(0.955, 0.99, nrm.y);
		// What the stone gives up the grass takes.
		w[0] += w[7] * (1.0 - kept);
		w[7] *= kept;
	}
	float sum = 0.0001;
	for (int i = 0; i < 8; i++) {
		sum += w[i];
	}
	float k = level / sum;

	vec2 gx = dFdx(xz);
	vec2 gy = dFdy(xz);
	float second = 1.0 - smoothstep(near_end * 0.7, near_end, dist);
	float mask = smoothstep(0.35, 0.65, vnoise(xz * 0.045));

	vec3 col = vec3(0.0);
	vec3 pert = vec3(0.0);
	float occl = 0.0;
	float total = 0.0001;
	float lift = b.a * 2.0 - 1.0;
	vec3 meadow = clump_color(meadow_relief(meadow_color(xz, a.g, a.b), lift), clump);
	for (int i = 0; i < 8; i++) {
		// The slabs are laid once: a second, turned layer of them would be nonsense.
		add_flat(i, w[i] * k, xz, gx, gy, i == 7 ? 0.0 : second, mask, meadow, col, pert, occl, total);
	}
	add_rock(rock, pos, nrm, vec3(dFdx(pos)), vec3(dFdy(pos)), col, pert, occl, total);
	col /= total;
	pert /= total;
	occl /= total;

	// How much of what is seen here is bare ground.
	float bare = clamp(rock + (w[3] + w[4] + w[6] + w[7]) * k, 0.0, 1.0);

	// Slabs, sand and rock take the tone of their form too.
	col *= 1.0 + 0.16 * lift * max(bare - w[7] * k, 0.0);

	// Bare spots in the meadow, a few painted strokes of soil.
	float spot = smoothstep(0.71, 0.78, vnoise(xz * vec2(0.42, 0.55) + 61.0) * 0.8 + vnoise(xz * 2.1) * 0.2);
	col = mix(col, soil_color, spot * 0.4 * (1.0 - bare) * (1.0 - meadow_islands(xz)));
	col = mix(col, soil_color * 1.15, clump.z * 0.7 * (1.0 - bare));

	float nfade = 1.0 - smoothstep(normal_fade_start, normal_fade_end, dist);
	vec3 n = normalize(nrm + pert * normal_strength * nfade);

	// Damp stretches of bare ground: darker, with a faint sheen of the sky.
	float damp = smoothstep(0.5, 0.72, vnoise(xz * 0.037 + 5.0)) * level * bare;
	// The weather: wet ground shines a little, puddles mirror the sky, ash lies over all of it.
	float puddle = puddles(xz, nrm.y) * (0.35 + 0.65 * bare);
	vec2 rings = puddle > 0.01 && dist < 30.0 ? rain_rings(xz) * 0.22 : vec2(0.0);
	n = normalize(mix(n, vec3(rings.x, 1.0, rings.y), puddle));
	NORMAL = normalize((VIEW_MATRIX * vec4(relief_normal(n), 0.0)).xyz);
	damp = max(damp, weather_wet * (0.25 + 0.6 * bare));
	// The strip the water has just left, darker and glossier than the damp of the land.
	float above = shore_above(pos);
	float soaked = 1.0 - smoothstep(0.05, 0.15, above);
	// The shore of a sea with a tide: a broad band of sand still dark from the last high water, and along its top a
	// ragged line of salt and dried foam.
	// Only on a beach that slopes: on the flats a band of height would spread into blotches.
	float beach = smoothstep(0.05, 0.12, length(nrm.xz));
	if (sea_mark > -999.0 && above < 0.7 && beach > 0.0) {
		float reach = above + (vnoise(xz * 0.21 + 31.0) - 0.5) * 0.14;
		soaked = max(soaked, (1.0 - smoothstep(0.24, 0.3, reach)) * 0.55 * beach);
		float wrack = smoothstep(0.27, 0.31, reach) * (1.0 - smoothstep(0.33, 0.42, reach));
		wrack *= smoothstep(0.28, 0.62, vnoise(xz * 0.8 + 7.0) * 0.6 + vnoise(xz * 3.1) * 0.4);
		col = mix(col, wrack_color, wrack * beach * 0.7 * (1.0 - rock));
	}
	damp = max(damp, soaked);
	float ash = settled(pos, nrm.y);
	ALBEDO = weathered(col * COLOR.rgb * 1.5 * (1.0 - 0.2 * damp) * (1.0 - 0.24 * soaked), pos, nrm.y) * (1.0 - 0.55 * puddle) * cloud_tint;
	float stone = w[7] * k * slab_grey;
	ALBEDO = mix(ALBEDO, vec3(dot(ALBEDO, vec3(0.3, 0.55, 0.15))) * vec3(1.24, 1.04, 0.86), stone) * (1.0 + 0.65 * stone);
	ROUGHNESS = mix(mix(1.0, 0.6, damp), 0.06, puddle);
	SPECULAR = mix(0.25 * damp * (1.0 - ash), 0.7, puddle);
	AO = mix(1.0, clamp(occl, 0.0, 1.0), 0.5);
	AO_LIGHT_AFFECT = 0.3;
	// The mist lying low takes the ground, and the light with it.
	ALBEDO *= 1.0 - mist;
	EMISSION = low_mist.rgb * mist;
	SPECULAR *= 1.0 - mist;
}
