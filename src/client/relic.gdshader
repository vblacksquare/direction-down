shader_type spatial;
// Whatever stands on the terrain: structures of the ancients (stone plates, machine metal), rocks and giant bones.
// The models have no UVs: one layer of the level's texture arrays is projected from three sides in world space,
// upright on walls. Over it: the baked vertex colour (grime and moss at the foot), a second, much larger sample
// that hides the repeat on megastructures, the colour of the meadow on whatever faces up, and the glow of the engraving
// (alpha of the albedo), alive only in patches. The picture is calm: the mean colour of the layer
// and only a share of its drawing, lit by the flat banded light of the whole world.

uniform sampler2DArray albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray normal_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray orm_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float layer = 8.0;
uniform float tile = 7.0;
// -1 for the OpenGL green channel (up the image), +1 for DirectX.
uniform float flip_green = -1.0;
// The share of the drawing of the texture, and of its relief, that shows.
uniform float detail = 0.45;
uniform float normal_strength = 0.45;
uniform vec3 tint : source_color = vec3(1.0);
uniform float metallic = 0.0;
uniform float moss = 0.5;
uniform vec3 glow_color : source_color = vec3(1.0, 0.42, 0.1);
uniform float glow_energy = 0.0;
// How many tiles apart the pieces of the drawing lie that two stones of a wall get (0: it runs on over all of them).
uniform float shuffle = 0.0;
// How much of the drawing's own colours shows, where only its light and shade do otherwise.
uniform float colourful = 0.0;
// 1: neither rain nor ash gets here.
uniform float indoors = 0.0;

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/weather_surface.gdshaderinc"
#include "res://src/client/ground_blend.gdshaderinc"
#define SOFT_LIGHT
#include "res://src/client/painted_light.gdshaderinc"

varying vec3 world_pos;
varying vec3 world_nrm;
varying flat vec3 own_piece;
varying vec3 cloud_tint;
varying float mist;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// The alpha of the vertex colour tells the single stones of a wall apart (SOFT_EDGED in level_blocks.py).
	own_piece = shuffle * fract(floor(COLOR.a * 255.0 + 0.5) * vec3(0.3819, 0.7236, 0.1459));
	// Where clouds pass, stone takes only half their shade and stands a tone lighter: against the pale haze it would
	// read as a black cut-out. None of this indoors.
	vec3 sky = mix(vec3(1.0), cloud_light(world_pos, CAMERA_POSITION_WORLD, TIME), 0.5) * mix(1.0, 1.3, cloud_shade);
	cloud_tint = mix(sky, vec3(1.0), indoors);
	// The foot of what stands in the mist is lost in it, its top stands out.
	mist = low_mist_at(world_pos, CAMERA_POSITION_WORLD) * (1.0 - indoors);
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
	vec3 pos = world_pos / tile + own_piece;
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
	vec3 base = textureLod(albedo_tex, vec3(0.5, 0.5, layer), 10.0).rgb;
	float mean = max(dot(base, vec3(0.333)), 0.001);
	float stain = clamp(broad / mean, 0.45, 1.6);
	float drawn = clamp(dot(alb.rgb, vec3(0.333)) / mean, 0.3, 1.8);
	// Where the surface itself turns (a worn edge, a round stone) the relief gives way: on the brink between light and
	// shade it would tear the edge to rags.
	float bend = length(fwidth(nrm)) / max(length(fwidth(world_pos)), 0.0001);
	pert *= normal_strength * (1.0 - 0.9 * smoothstep(0.04, 0.4, bend));

	vec3 hues = mix(vec3(drawn), clamp(alb.rgb / max(base, vec3(0.001)), vec3(0.2), vec3(2.0)), colourful);
	vec3 col = base * tint * mix(vec3(1.0), hues, detail) * mix(1.0, stain, 0.4) * COLOR.rgb * 1.35;

	// What faces up is overgrown in the colour of the meadow, with a ragged edge that hangs a little over the sides.
	float lie = smoothstep(0.5, 0.62, nrm.y + (vnoise3(world_pos * 0.7) * 0.6 + vnoise3(world_pos * 3.1) * 0.4 - 0.5) * 0.7)
			* clamp(moss * 1.4, 0.0, 1.0);
	col = mix(col, meadow_color(world_pos.xz, 0.5, 0.0) * 0.95, lie);

	vec3 lit = normalize(nrm + pert);
	stand_on_ground(col, lit, world_pos, 0.28, 1.0);

	float wet = weather_wet * (1.0 - indoors);
	ALBEDO = mix(weathered(col, world_pos, nrm.y), col, indoors) * cloud_tint;
	ROUGHNESS = mix(mix(0.8, 0.6, metallic), 0.45, wet);
	METALLIC = 0.0;
	SPECULAR = max(0.25 * metallic, 0.3 * wet) * (1.0 - lie);
	AO = mix(1.0, orm.r, 0.6);
	AO_LIGHT_AFFECT = 0.3;
	NORMAL = normalize((VIEW_MATRIX * vec4(lit, 0.0)).xyz);
	if (glow_energy > 0.0) {
		float alive = smoothstep(0.66, 0.8, vnoise3(world_pos * vec3(0.16, 0.11, 0.16)));
		float breath = 0.7 + 0.3 * sin(TIME * 0.6 + dot(world_pos, vec3(0.21, 0.13, 0.17)));
		EMISSION = glow_color * glow_energy * smoothstep(0.1, 0.7, alb.a) * alive * breath * (1.0 - lie);
	}
	ALBEDO *= 1.0 - mist;
	EMISSION += low_mist.rgb * mist;
}
