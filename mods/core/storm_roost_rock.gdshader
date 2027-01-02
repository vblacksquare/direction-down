shader_type spatial;
// The rock of the Storm Roost, its cliffs and its pieces (storm_roost_cliffs.gd): the rock of src/client/relic.gdshader,
// with two differences. The sky fills its shade: under the low storm light a whole wall turned from the sun would
// otherwise be one near-black shape. And the ground climbs only up what stands on it (`meet` 1): the cliffs' faces stand
// over sloping ground, and its colour would run up them in ragged patches.

uniform sampler2DArray albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray normal_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray orm_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float layer = 8.0;
uniform float tile = 7.0;
uniform float flip_green = -1.0;
uniform float detail = 0.45;
uniform float normal_strength = 0.45;
uniform vec3 tint : source_color = vec3(1.0);
uniform float moss = 0.5;
// The share of the sun's light that reaches what is turned from it, from all over the sky.
uniform float fill = 0.12;
// 1: the colour of the ground climbs its foot.
uniform float meet = 0.0;
// 1: what is grown over takes the rock's grain, so that the turf of a rim is not one flat ribbon of colour.
uniform float grain = 0.0;
uniform float lit_level = 0.72;
uniform float half_level = 0.34;

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/weather_surface.gdshaderinc"
#include "res://src/client/ground_blend.gdshaderinc"

varying vec3 world_pos;
varying vec3 world_nrm;
varying vec3 cloud_tint;
varying float mist;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	cloud_tint = mix(vec3(1.0), cloud_light(world_pos, CAMERA_POSITION_WORLD, TIME), 0.5) * mix(1.0, 1.3, cloud_shade);
	mist = low_mist_at(world_pos, CAMERA_POSITION_WORLD);
}

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float vnoise3(vec3 p) {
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

	vec3 big = pos * 0.19;
	float broad = dot(texture(albedo_tex, vec3(b.x > b.z ? vec2(big.z, -big.y) : vec2(big.x, -big.y), layer)).rgb, vec3(0.333));
	vec3 base = textureLod(albedo_tex, vec3(0.5, 0.5, layer), 10.0).rgb;
	float mean = max(dot(base, vec3(0.333)), 0.001);
	float stain = clamp(broad / mean, 0.45, 1.6);
	float drawn = clamp(dot(alb.rgb, vec3(0.333)) / mean, 0.3, 1.8);
	pert *= normal_strength;
	vec3 col = base * tint * mix(1.0, drawn, detail) * mix(1.0, stain, 0.4) * COLOR.rgb * 1.35;

	float lie = smoothstep(0.5, 0.62, nrm.y + (vnoise3(world_pos * 0.7) * 0.6 + vnoise3(world_pos * 3.1) * 0.4 - 0.5) * 0.7)
			* clamp(moss * 1.4, 0.0, 1.0);
	col = mix(col, meadow_color(world_pos.xz, 0.5, 0.0) * 0.95, lie);

	vec3 lit = normalize(nrm + pert);
	vec3 stood = col;
	vec3 stood_lit = lit;
	stand_on_ground(stood, stood_lit, world_pos, 0.28, 1.0);
	col = mix(col, stood, meet);
	lit = normalize(mix(lit, stood_lit, meet));
	col *= mix(1.0, clamp(drawn * (0.85 + 0.3 * vnoise3(world_pos * 0.9)), 0.65, 1.3), grain);

	ALBEDO = weathered(col, world_pos, nrm.y) * cloud_tint;
	ROUGHNESS = mix(0.8, 0.45, weather_wet);
	SPECULAR = 0.3 * weather_wet * (1.0 - lie);
	AO = mix(1.0, orm.r, 0.6);
	AO_LIGHT_AFFECT = 0.3;
	NORMAL = normalize((VIEW_MATRIX * vec4(lit, 0.0)).xyz);
	ALBEDO *= 1.0 - mist;
	EMISSION = low_mist.rgb * mist;
}

// The bands of painted_light.gdshaderinc, soft as on all stone (SOFT_LIGHT), none darker than what the sky gives.
void light() {
	float ndl = dot(NORMAL, LIGHT);
	float shadow = LIGHT_IS_DIRECTIONAL ? smoothstep(0.3, 0.7, ATTENUATION) : ATTENUATION;
	float band = smoothstep(-0.16, 0.26, ndl) * half_level + smoothstep(0.06, 0.52, ndl) * (lit_level - half_level);
	DIFFUSE_LIGHT += LIGHT_COLOR * max(band * shadow, LIGHT_IS_DIRECTIONAL ? fill : 0.0) / PI;
}
