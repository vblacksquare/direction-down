shader_type spatial;
// The wood of the trees and roots: the bark of tools/textures/trees.py laid along each limb (UV.x round it,
// UV.y along it, in tiles), moss on what faces up and creeping from the ground, shade in the furrows. Three users:
// the pieces built with the tree kit (COLOR.r: shade, COLOR.g: how near the ground, COLOR.b: a tone of its own, 1 - COLOR.a:
// how much of the bark laid along UV2, of the limb that is met there, tools/blender/soft_wood.py), the
// roots the game grows itself (`of_roots`: COLOR.r near the ground, COLOR.g how much light its cracks carry,
// COLOR.b tone, COLOR.a shade), and wood with no UVs (`triplanar`: COLOR is the model's own tint).

uniform sampler2D bark_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint = vec3(1.28, 1.2, 1.08);
// How much of the bark's own colour is left: 0 bleached wood.
uniform float colour_kept = 1.0;
// The colour of moss before its tint.
const vec3 MOSS = vec3(0.0165, 0.034, 0.0115);
uniform vec3 moss_tint = vec3(1.55, 1.5, 1.05);
uniform float moss_amount = 1.0;
uniform float normal_depth = 1.0;
uniform vec3 glow_color : source_color = vec3(0.42, 0.78, 1.0);
uniform float glow_energy = 1.1;
// How far the grain is drawn down to its mean colour and broken across: pale wood up close is all stripes.
uniform float soften = 0.0;
uniform bool triplanar = false;
uniform bool of_roots = false;
// How high the ground climbs up the foot of the wood, metres, and how much it is darkened near it.
uniform float ground_climb = 0.6;
uniform float ground_grime = 0.3;

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/weather_surface.gdshaderinc"
#include "res://src/client/ground_blend.gdshaderinc"

varying vec3 world_pos;
varying vec3 world_nrm;
varying vec3 cloud_tint;
varying float mist;

// The light of the world (painted_light.gdshaderinc), but what the leaves cast on the wood is only half as dark: in full
// it lies on a pale trunk as black blotches that read as holes.
void light() {
	float ndl = dot(NORMAL, LIGHT);
	float shadow = LIGHT_IS_DIRECTIONAL ? mix(0.42, 1.0, smoothstep(0.3, 0.7, ATTENUATION)) : ATTENUATION;
	float band = smoothstep(-0.08, 0.14, ndl) * 0.34 + smoothstep(0.16, 0.5, ndl) * 0.42;
	DIFFUSE_LIGHT += LIGHT_COLOR * band * shadow / PI;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	cloud_tint = mix(vec3(1.0), cloud_light(world_pos, CAMERA_POSITION_WORLD, TIME), 0.5);
	mist = low_mist_at(world_pos, CAMERA_POSITION_WORLD);
}

// The bumps of the bark, on whatever way the surface and its UVs run (no tangents are needed).
vec3 bump(vec2 uv, vec2 d1, vec2 d2, vec3 side1, vec3 side2, vec3 nrm, float facing, float depth) {
	vec3 t = (side1 * d1.x + side2 * d2.x) * facing;
	vec3 b = (side1 * d1.y + side2 * d2.y) * facing;
	float most = inversesqrt(max(max(dot(t, t), dot(b, b)), 1e-12));
	// Only the two first channels are kept in a compressed normal map: the third follows from them.
	vec2 m = textureGrad(bark_normal, uv, d1, d2).rg * 2.0 - 1.0;
	return normalize(t * most * m.x * depth - b * most * m.y * depth + nrm * sqrt(max(1.0 - dot(m, m), 0.04)));
}

void fragment() {
	vec3 nrm = normalize(world_nrm);
	vec2 uv = UV;
	vec4 alb;
	// Where two limbs meet: the plates of the one reach between those of the other.
	float met = 0.0;
	vec2 met_d1 = dFdx(UV2);
	vec2 met_d2 = dFdy(UV2);
	if (triplanar) {
		vec3 w = pow(abs(nrm), vec3(6.0));
		w /= w.x + w.y + w.z;
		vec2 size = vec2(3.0, 6.0);
		alb = texture(bark_albedo, world_pos.zy * vec2(1.0, -1.0) / size) * w.x + texture(bark_albedo, world_pos.xz / size) * w.y
				+ texture(bark_albedo, world_pos.xy * vec2(1.0, -1.0) / size) * w.z;
	} else {
		alb = texture(bark_albedo, uv);
		if (!of_roots && COLOR.a < 0.999) {
			vec4 second = textureGrad(bark_albedo, UV2, met_d1, met_d2);
			met = smoothstep(0.38, 0.62, 1.0 - COLOR.a + (second.a - alb.a) * 0.35 * (1.0 - abs(1.0 - 2.0 * COLOR.a)));
			alb = mix(alb, second, met);
		}
	}
	float height = alb.a;
	// A great limb is seen whole: its grain is drawn softer, or it reads as stripes.
	float softened = of_roots ? 0.3 : soften;
	alb.rgb = mix(alb.rgb, textureLod(bark_albedo, uv, 16.0).rgb, softened);
	if (soften > 0.0) {
		// Blotches across the grain, so that no furrow runs on from the foot to the top.
		alb.rgb *= 1.0 + (vnoise(uv * vec2(5.0, 7.0)) - 0.5) * soften + (vnoise(uv * vec2(13.0, 19.0)) - 0.5) * soften * 0.6;
	}
	float shade = 1.0;
	float near = 0.0;
	float tone = 0.5;
	if (of_roots) {
		near = COLOR.r;
		tone = COLOR.b;
		shade = mix(1.0, COLOR.a, 0.4);
	} else if (!triplanar) {
		shade = COLOR.r;
		near = COLOR.g;
		tone = COLOR.b;
	}
	vec3 col = alb.rgb * tint * mix(0.9, 1.1, tone);
	// Broad patches of damp and of weathered wood, or a great limb shows the same tile over and over.
	vec2 broad = world_pos.xz * 0.11 + world_pos.y * vec2(0.07, -0.09);
	float patch_a = vnoise(broad * 1.7);
	col *= mix(0.78, 1.18, patch_a);
	col = mix(col, col * vec3(0.86, 1.0, 0.86), smoothstep(0.45, 0.75, vnoise(broad * 0.8 + 7.0)));
	col = mix(vec3(dot(col, vec3(0.3, 0.55, 0.15))), col, colour_kept);
	if (triplanar && !of_roots) {
		col *= COLOR.rgb * 1.2;
	}
	col *= mix(0.42, 1.0, shade);

	float relief = 0.0;
	vec3 bumped = NORMAL;
	if (!triplanar) {
		vec3 dp1 = dFdx(VERTEX);
		vec3 dp2 = dFdy(VERTEX);
		vec2 d1 = dFdx(uv);
		vec2 d2 = dFdy(uv);
		vec3 side1 = cross(dp2, NORMAL);
		vec3 side2 = cross(NORMAL, dp1);
		float facing = sign(dot(dp1, side1));
		float depth = normal_depth * (of_roots ? 0.6 : 1.0);
		bumped = bump(uv, d1, d2, side1, side2, NORMAL, facing, depth);
		if (met > 0.0) {
			bumped = normalize(mix(bumped, bump(UV2, met_d1, met_d2, side1, side2, NORMAL, facing, depth), met));
		}
		relief = 1.0;
	}

	// The foot goes over into the ground in the ground's own colour (tree_ground.gd hides the rest of the line). Moss
	// lies on top of that.
	vec3 lit = normalize((INV_VIEW_MATRIX * vec4(bumped, 0.0)).xyz);
	stand_on_ground(col, lit, world_pos, ground_climb, ground_grime);
	bumped = normalize((VIEW_MATRIX * vec4(lit, 0.0)).xyz);

	// Moss: cushions on the backs and in the joints, in patches up from the ground.
	vec2 round_it = world_pos.xz + world_pos.y * vec2(0.83, -0.71);
	float ragged = vnoise(round_it * 1.3) * 0.65 + vnoise(round_it * 4.1) * 0.35 - 0.5;
	float patchy = vnoise(round_it * 0.23);
	// (The great roots the game grows carry more of it on their backs.)
	float lie = smoothstep(0.62, 0.8, nrm.y + ragged * 0.9 - height * 0.35 + (patchy - 0.5) * 1.1 - near * 0.12
			+ (of_roots ? 0.16 : 0.0));
	float climbing = smoothstep(0.72, 1.05, near + ragged * 0.9 - height * 0.4 + (patchy - 0.5) * 0.7);
	float mossy = clamp(max(lie, climbing), 0.0, 1.0) * moss_amount;
	// Only the drawing is the picture's: its mean is taken out, so that the moss of a planet's ground can be given here.
	vec2 moss_at = world_pos.xz / 2.2 + world_pos.y * vec2(0.31, -0.27);
	vec3 moss = texture(moss_albedo, moss_at).rgb / max(textureLod(moss_albedo, moss_at, 16.0).rgb, vec3(0.001));
	moss *= MOSS * moss_tint * mix(0.75, 1.15, height) * mix(0.75, 1.0, shade);
	col = mix(col, moss, mossy * 0.94);
	col *= 1.0 - 0.3 * smoothstep(0.65, 1.0, near);

	if (relief > 0.0) {
		NORMAL = normalize(mix(bumped, NORMAL, mossy * 0.6));
	}
	float wet = weather_wet;
	ALBEDO = weathered(col, world_pos, nrm.y) * cloud_tint;
	ROUGHNESS = mix(0.9, 0.45, wet * (1.0 - mossy));
	SPECULAR = 0.25 * wet * (1.0 - mossy);
	AO = mix(1.0, smoothstep(0.05, 0.6, height), 0.35) * mix(0.6, 1.0, shade);
	AO_LIGHT_AFFECT = 0.25;
	// The light in the cracks of the great roots: slow, in patches, only where the root carries it.
	if (of_roots && COLOR.g > 0.01) {
		float alive = smoothstep(0.6, 0.78, vnoise(world_pos.xz * 0.09 + world_pos.y * 0.07));
		float breath = 0.65 + 0.35 * sin(TIME * 0.5 - UV.y * 1.7);
		EMISSION = glow_color * glow_energy * COLOR.g * alive * breath * smoothstep(0.17, 0.06, height) * (1.0 - mossy);
	}
	ALBEDO *= 1.0 - mist;
	EMISSION += low_mist.rgb * mist;
}
