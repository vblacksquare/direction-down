shader_type spatial;
// The common cel shading (toon.gdshader) for a surface with pictures of its own: colour, normals, occlusion, metal and
// glow. On top of it, each only where asked for: the hard glint of steel, a glow that beats like a pulse, a hem that
// smoulders, and a flare of all that while a spell is cast. CharacterDef.surfaces puts it on a character's model.
#include "res://src/client/toon_light.gdshaderinc"
#include "res://src/client/hero_space.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_texture : hint_default_white, filter_linear_mipmap, repeat_enable;  // occlusion, roughness, metal
uniform sampler2D glow_texture : source_color, hint_default_black, filter_linear_mipmap, repeat_enable;

uniform vec4 tone : source_color = vec4(0.3, 0.3, 0.33, 0.0);  // the picture is drawn towards this colour by its alpha
uniform float brightness = 1.0;
uniform float occlusion = 0.5;  // how dark the picture's crevices are
uniform float relief = 0.65;  // how much of the picture's normals the bands of light follow

uniform float shine = 0.0;  // the glint of steel
uniform float glow = 0.0;
uniform float pulse = 0.0;  // how far the glow beats, a wave that runs from glow_from outwards
uniform vec3 glow_from = vec3(0.0, 1.28, -0.06);  // rest pose, metres
uniform vec4 glow_low : source_color = vec4(0.8, 0.04, 0.05, 1.0);
uniform vec4 glow_mid : source_color = vec4(1.0, 0.33, 0.07, 1.0);
uniform vec4 glow_high : source_color = vec4(1.0, 0.8, 0.48, 1.0);
uniform float embers = 0.0;  // the glow is a smouldering edge: tongues of fire run up it, the cloth over it is charred
uniform float embers_top = 0.62;  // rest height up to which it is charred, metres
uniform vec3 hand = vec3(0.0, -1000.0, 0.0);  // the hand that casts, rest pose: the flare is hottest there

instance uniform float flare : hint_range(0.0, 1.0) = 0.0;  // Models.set_flare
instance uniform float glow_left : hint_range(0.0, 1.0) = 1.0;  // less than 1: it goes out, from the limbs to glow_from

// How far from glow_from the light goes out first, metres, and how wide the edge of the dark is, as a part of glow_left.
const float GOES_FROM = 1.3;
const float GOES_EDGE = 0.8;

// Brighter than this the glow would only be a white blot under the bloom.
const float GLOW_MOST = 3.0;

varying vec3 rest;

void vertex() {
	rest = CUSTOM0.xyz;
}

vec3 pictured_normal(vec2 uv, float blur) {
	vec3 n;
	n.xy = texture(normal_texture, uv, blur).xy * 2.0 - 1.0;
	n.z = sqrt(max(1.0 - dot(n.xy, n.xy), 0.0));
	return n;
}

// What steel mirrors, in steps: a lit plane, a hard bright core, a second light from the side. It belongs to the eye, so
// it is there from wherever one looks. n and eye in view space.
float glint(vec3 n, vec3 eye) {
	vec3 m = reflect(-eye, n);
	float key = dot(m, normalize(vec3(-0.55, 0.62, 0.56)));
	float side = dot(m, normalize(vec3(0.85, 0.2, 0.48)));
	return smoothstep(0.02, 0.06, m.y) * 0.028 + smoothstep(0.46, 0.5, m.y) * 0.045 + smoothstep(0.8, 0.82, key) * 0.13
			+ smoothstep(0.935, 0.948, key) * 0.8 + smoothstep(0.925, 0.94, side) * 0.26;
}

float beat(float at) {
	float wave = fract(at);
	return smoothstep(0.74, 0.8, wave) * (1.0 - smoothstep(0.985, 1.0, wave));
}

vec3 heat_color(float heat) {
	vec3 c = mix(glow_low.rgb, glow_mid.rgb, smoothstep(0.16, 0.24, heat));
	return mix(c, glow_high.rgb, smoothstep(0.95, 1.15, heat));
}

// Two octaves; most of it lies between 0.25 and 0.75.
float turmoil(vec3 p) {
	return space_noise(p) * 0.67 + space_noise(p * 2.03 + 7.1) * 0.33;
}

void fragment() {
	vec3 orm = texture(orm_texture, UV).rgb;
	mat3 tangents = mat3(TANGENT, BINORMAL, NORMAL);
	vec3 plain = NORMAL;
	NORMAL = normalize(mix(plain, tangents * pictured_normal(UV, 0.0), relief));
	vec3 picture = texture(albedo_texture, UV).rgb * albedo.rgb;
	vec3 c = mix(picture, tone.rgb, tone.a) * brightness * mix(1.0, orm.r, occlusion);
	float lit = dot(texture(glow_texture, UV).rgb, vec3(0.6, 0.3, 0.1));
	// Dying embers: the light cools as it goes, the limbs first, the breast last.
	float left = smoothstep(0.0, GOES_EDGE, glow_left * (1.0 + GOES_EDGE) - min(distance(rest, glow_from) / GOES_FROM, 1.0));
	lit *= left;
	vec3 light = vec3(0.0);
	if (embers > 0.0) {
		float low = 1.0 - smoothstep(embers_top * 0.32, embers_top, rest.y);
		float tongues = turmoil(rest * vec3(17.0, 6.5, 17.0) - vec3(0.0, TIME * 0.95, 0.0));
		float fire = pow(max(lit, 0.0), 0.62) * (0.35 + 1.5 * smoothstep(0.25, 0.78, tongues)) * (1.0 + 0.6 * flare);
		light = smoothstep(0.1, 0.14, fire) * glow_low.rgb * 0.7 + smoothstep(0.3, 0.34, fire) * glow_mid.rgb
				+ smoothstep(0.66, 0.71, fire) * glow_high.rgb * 0.8;
		// What is painted in warm colours there, runes woven into the hem, lights up in a flare.
		float woven = smoothstep(0.02, 0.06, picture.r - picture.b) * low;
		light = light * embers + woven * left * (0.04 + 1.6 * flare) * glow_mid.rgb;
		c *= 1.0 - 0.6 * low * smoothstep(0.5, 0.55, tongues) * (1.0 - woven);
	} else if (glow > 0.0) {
		float away = distance(rest, glow_from) * 0.62 - TIME * 0.8;
		float near = 1.0 - smoothstep(0.0, 1.15, distance(rest, hand));
		float heat = lit * (1.0 + pulse * (1.8 * (beat(away) + 0.6 * beat(away + 0.17)) - 0.25)) * (1.0 + flare * (1.0 + 4.0 * near));
		light = heat_color(heat) * min(heat * glow, GLOW_MOST);
	}
	if (flare > 0.0) {
		float hot = 1.0 - smoothstep(0.05, 0.34, distance(rest, hand));
		if (hot > 0.0) {
			float veins = turmoil(rest * 30.0 - vec3(0.0, TIME * 1.3, 0.0));
			light += glow_mid.rgb * hot * flare * (smoothstep(0.42, 0.46, veins) * 0.35 + smoothstep(0.6, 0.64, veins) * 0.9)
					* (0.4 + 0.6 * orm.r);
		}
	}
	if (shine > 0.0) {
		// The fine scratches of the picture would fray the edge of the glint: it goes by the blurred normals.
		vec3 n = normalize(mix(plain, tangents * pictured_normal(UV, 3.0), relief * 0.4));
		float metal = (0.35 + 0.65 * orm.b) * orm.r * shine;
		// Painted on, not mirrored: it takes the colour of whatever light there is and is gone in the dark.
		c += glint(n, VIEW) * metal;
		light += glow_mid.rgb * (1.0 - smoothstep(-0.46, -0.42, reflect(-VIEW, n).y)) * metal * 0.015;
	}
	ALBEDO = c;
	EMISSION = light * left;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
