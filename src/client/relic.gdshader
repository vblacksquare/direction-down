shader_type spatial;
// Whatever stands on the terrain: structures of the ancients (stone plates, machine metal), rocks and giant bones.
// The models have no UVs: one layer of the level's texture arrays is projected from three sides in world space,
// upright on walls. Over it: the baked vertex colour (grime and moss at the foot), a second, much larger sample
// that hides the repeat on megastructures, moss and dust on whatever faces up, and the glow of the engraving
// (alpha of the albedo), alive only in patches.

uniform sampler2DArray albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray normal_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray orm_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float layer = 8.0;
uniform float tile = 7.0;
// -1 for the OpenGL green channel (up the image), +1 for DirectX.
uniform float flip_green = -1.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform float metallic = 0.0;
uniform float moss = 0.5;
uniform vec3 moss_color : source_color = vec3(0.17, 0.185, 0.1);
uniform vec3 glow_color : source_color = vec3(1.0, 0.42, 0.1);
uniform float glow_energy = 0.0;

varying vec3 world_pos;
varying vec3 world_nrm;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 a = vec4(hash13(i), hash13(i + vec3(1.0, 0.0, 0.0)), hash13(i + vec3(0.0, 1.0, 0.0)), hash13(i + vec3(1.0, 1.0, 0.0)));
	vec4 b = vec4(hash13(i + vec3(0.0, 0.0, 1.0)), hash13(i + vec3(1.0, 0.0, 1.0)), hash13(i + vec3(0.0, 1.0, 1.0)),
			hash13(i + vec3(1.0)));
	vec4 m = mix(a, b, f.z);
	vec2 n = mix(m.xz, m.yw, f.x);
	return mix(n.x, n.y, f.y);
}

void fragment() {
	vec3 nrm = normalize(world_nrm);
	vec3 pos = world_pos / tile;
	vec3 b = pow(abs(nrm), vec3(8.0));
	b /= b.x + b.y + b.z;
	// u and v (down the image) of the three sides: along the wall and down it; from above x and z.
	vec2 ux = vec2(pos.z, -pos.y);
	vec2 uy = pos.xz;
	vec2 uz = vec2(pos.x, -pos.y);
	vec4 alb = texture(albedo_tex, vec3(ux, layer)) * b.x + texture(albedo_tex, vec3(uy, layer)) * b.y
			+ texture(albedo_tex, vec3(uz, layer)) * b.z;
	vec2 orm = texture(orm_tex, vec3(ux, layer)).rg * b.x + texture(orm_tex, vec3(uy, layer)).rg * b.y
			+ texture(orm_tex, vec3(uz, layer)).rg * b.z;
	vec2 nx = texture(normal_tex, vec3(ux, layer)).rg * 2.0 - 1.0;
	vec2 ny = texture(normal_tex, vec3(uy, layer)).rg * 2.0 - 1.0;
	vec2 nz = texture(normal_tex, vec3(uz, layer)).rg * 2.0 - 1.0;
	vec3 pert = vec3(0.0, -flip_green * nx.y, nx.x) * b.x + vec3(ny.x, 0.0, flip_green * ny.y) * b.y
			+ vec3(nz.x, -flip_green * nz.y, 0.0) * b.z;

	// The same picture five times larger, as light and shade only: broad stains, no visible repeat.
	vec3 big = pos * 0.19;
	float broad = dot(texture(albedo_tex, vec3(b.x > b.z ? vec2(big.z, -big.y) : vec2(big.x, -big.y), layer)).rgb, vec3(0.333));
	float mean = dot(textureLod(albedo_tex, vec3(0.5, 0.5, layer), 9.0).rgb, vec3(0.333));
	float stain = clamp(broad / max(mean, 0.001), 0.45, 1.6);

	vec3 col = alb.rgb * tint * mix(1.0, stain, 0.55) * COLOR.rgb * 1.35;
	float rough = orm.g;

	// Moss and dust lie on what faces up, thicker in the hollows of the surface.
	float lie = smoothstep(0.45, 0.9, normalize(nrm + pert * 0.6).y) * smoothstep(0.3, 0.7, vnoise(world_pos * 0.8) * 0.6 + vnoise(world_pos * 3.7) * 0.4)
			* moss;
	col = mix(col, moss_color * (0.6 + 0.8 * vnoise(world_pos * 9.0)), lie);
	rough = mix(rough, 0.95, lie);

	ALBEDO = col;
	ROUGHNESS = clamp(rough, 0.08, 1.0);
	METALLIC = metallic * (1.0 - lie) * (1.0 - smoothstep(0.55, 0.85, rough));
	SPECULAR = 0.4;
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.6;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(nrm + pert), 0.0)).xyz);
	if (glow_energy > 0.0) {
		float alive = smoothstep(0.55, 0.7, vnoise(world_pos * vec3(0.16, 0.11, 0.16)));
		float breath = 0.7 + 0.3 * sin(TIME * 0.6 + dot(world_pos, vec3(0.21, 0.13, 0.17)));
		EMISSION = glow_color * glow_energy * smoothstep(0.1, 0.7, alb.a) * alive * breath * (1.0 - lie);
	}
}
