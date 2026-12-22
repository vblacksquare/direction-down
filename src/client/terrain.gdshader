shader_type spatial;
// The terrain of the level, textured: eight tileable sets (grass, moss, straw, mud, sand, rock, ash, relic) blended
// by a splat map (two RGBA8 textures, one pixel per metre: grass, moss, straw, mud / sand, ash, relic) and by the
// slope (rock). Textures are mapped from world coordinates, so nothing knows the chunks of the mesh:
//  * anti-tiling: close up every set is sampled twice, at two scales and orientations, mixed by slow noise;
//  * rock on steep slopes is projected from three sides, strata horizontal;
//  * where sets meet, the higher surface wins (the height is in the alpha of the albedo): soil fills the joints of
//    the slabs, stones stick out of the mud, no soft cross-fades;
//  * close up, hard and bare ground gets a finer layer (the rock set, much smaller), so it stays sharp underfoot;
//  * rock carries a second, much larger sample as light and shade, which hides the repeat on big slopes;
//  * where the blades of the grass end with the distance, the ground takes their colour (meadow.gdshaderinc);
//  * far away only one sample per set is taken and the normal maps fade out (cost and shimmer).
// Vertex colour is a near-neutral tone variation (x1.5), the large-scale patchiness over the tiles.
// Sets are Texture2DArrays: albedo (sRGB), normal (RG, OpenGL convention), orm (R occlusion, G roughness).

uniform sampler2DArray albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray normal_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray orm_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D splat_a : filter_linear, repeat_disable;
uniform sampler2D splat_b : filter_linear, repeat_disable;
// How thickly grass grows, and the share of the distance its blades reach (the "detail distance" setting).
uniform sampler2D density_tex : filter_linear, repeat_disable;
uniform float grass_reach = 1.0;
// Metres per tile of every layer (LevelTextures.LAYERS).
uniform float tiles[11];
uniform float splat_origin = 265.5;
uniform float splat_size = 531.0;
// -1 for the OpenGL green channel (up the image), +1 for DirectX.
uniform float flip_green = -1.0;
uniform float normal_strength = 1.0;
uniform float near_end = 55.0;
uniform float normal_fade_start = 40.0;
uniform float normal_fade_end = 120.0;
// The close-up layer: metres per tile, and the distance it is gone at.
uniform float detail_tile = 0.9;
uniform float detail_end = 16.0;

#include "res://src/client/meadow.gdshaderinc"

varying vec3 world_pos;
varying vec3 world_nrm;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// What a surface of this height weighs where sets meet.
float on_top(float height) {
	return exp2((height - 0.5) * 9.0);
}

// One set seen from above, added into the running sums with weight w (the sums are divided by `total` at the end).
void add_flat(int idx, float w, vec2 xz, vec2 gx, vec2 gy, float second, float mask,
		inout vec3 col, inout vec3 pert, inout float rough, inout float occl, inout float total) {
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
	w *= on_top(alb.a);
	total += w;
	col += alb.rgb * w;
	pert += vec3(nt.x, 0.0, flip_green * nt.y) * w;
	rough += orm.g * w;
	occl += orm.r * w;
}

// The rock set projected from three sides: strata run along the horizontal on the sides.
void add_rock(float w, vec3 pos, vec3 nrm, vec3 gx, vec3 gy,
		inout vec3 col, inout vec3 pert, inout float rough, inout float occl, inout float total) {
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
	float mean = dot(textureLod(albedo_tex, vec3(0.5, 0.5, l), 10.0).rgb, vec3(0.333));
	float stain = dot(texture(albedo_tex, vec3(big, l)).rgb, vec3(0.333)) / max(mean, 0.001);
	alb.rgb *= mix(1.0, clamp(stain, 0.45, 1.6), 0.55);
	w *= on_top(alb.a);
	total += w;
	col += alb.rgb * w;
	pert += p * w;
	rough += orm.g * w;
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
	float rough = 0.0;
	float occl = 0.0;
	float total = 0.0001;
	for (int i = 0; i < 8; i++) {
		// The slabs are laid once: a second, turned layer of them would be nonsense.
		add_flat(i, w[i] * k, xz, gx, gy, i == 7 ? 0.0 : second, mask, col, pert, rough, occl, total);
	}
	add_rock(rock, pos, nrm, vec3(dFdx(pos)), vec3(dFdy(pos)), col, pert, rough, occl, total);
	col /= total;
	pert /= total;
	rough /= total;
	occl /= total;

	// How much of what is seen here is bare ground, and how much of that is hard.
	float hard = clamp(rock + (w[6] + w[7]) * k, 0.0, 1.0);
	float bare = clamp(hard + (w[3] + w[4]) * k, 0.0, 1.0);

	// The close-up layer, along the axis the surface faces most.
	float close = (1.0 - smoothstep(detail_end * 0.35, detail_end, dist)) * mix(0.3, 1.0, bare) * mix(0.6, 1.0, hard);
	vec3 an = abs(nrm);
	bool flat_side = an.y > 0.6;
	bool x_side = an.x > an.z;
	vec2 duv = (flat_side ? pos.xz : x_side ? pos.zy : pos.xy) / detail_tile;
	vec2 ddx = dFdx(duv);
	vec2 ddy = dFdy(duv);
	if (close > 0.01) {
		float dl = dot(textureGrad(albedo_tex, vec3(duv, 5.0), ddx, ddy).rgb, vec3(0.333));
		float dm = dot(textureLod(albedo_tex, vec3(0.5, 0.5, 5.0), 10.0).rgb, vec3(0.333));
		vec2 dn = textureGrad(normal_tex, vec3(duv, 5.0), ddx, ddy).rg * 2.0 - 1.0;
		dn.y *= flip_green;
		col *= mix(1.0, clamp(dl / max(dm, 0.001), 0.3, 1.8), 0.7 * close);
		pert += (flat_side ? vec3(dn.x, 0.0, dn.y) : x_side ? vec3(0.0, dn.y, dn.x) : vec3(dn.x, dn.y, 0.0)) * 0.6 * close;
	}

	float density = texture(density_tex, suv).r;
	// Under thick grass the soil is dark and of its colour, so what shows between the blades reads as more grass.
	float under = smoothstep(0.2, 0.75, density) * (1.0 - bare) * 0.7;
	col = mix(col, meadow_color(xz, a.g, a.b, 0.5) * mix(0.45, 0.85, dot(col, vec3(2.0))), under);

	// The meadow seen from afar: the blades end here, their colour does not.
	float far_grass = smoothstep(28.0, 74.0, dist / max(grass_reach, 0.1)) * smoothstep(0.05, 0.55, density) * (1.0 - bare);
	// Seen from above there is more soil between the blades than from the side.
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD - pos);
	far_grass *= mix(0.95, 0.6, clamp(dot(to_eye, nrm), 0.0, 1.0));
	float ripple = mix(0.62, 1.15, vnoise(xz * 0.55 + 31.0)) * mix(0.75, 1.2, vnoise(xz * 2.3));
	col = mix(col, meadow_color(xz, a.g, a.b, 0.5) * 0.9 * ripple, far_grass);

	float nfade = 1.0 - smoothstep(normal_fade_start, normal_fade_end, dist);
	vec3 n = normalize(nrm + pert * normal_strength * nfade);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	// Damp stretches: darker, and bare ground there catches the sky. Matted grass never shines.
	float damp = smoothstep(0.5, 0.72, vnoise(xz * 0.037 + 5.0)) * level;
	ALBEDO = col * COLOR.rgb * 1.5 * (1.0 - 0.3 * damp);
	// What the fading normal maps no longer scatter, the roughness does: no glassy plains in the distance.
	rough = mix(max(rough, 0.75), rough, nfade);
	ROUGHNESS = clamp(rough - 0.25 * damp * bare, 0.06, 1.0);
	SPECULAR = mix(0.08, 0.35, bare);
	AO = clamp(occl, 0.0, 1.0);
	AO_LIGHT_AFFECT = 0.6;
}
