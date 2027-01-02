// The hewn stone of the hidden altar (void_altar_look.gd): its own picture (tools/art/void_altar_stone.py) laid on from
// three sides, in the colour of the planet's rock; worn pale edges and dark hollows from the vertex colours (red the
// light that gets there, green the wear); signs cut round the floor and the ring; old blood soaked in along the channels.
shader_type spatial;

uniform sampler2D stone_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
// The layer of the level's textures with its rock, below 0 without any.
uniform float layer = -1.0;
// Metres the picture is wide.
uniform float tile = 1.7;
// Whether this is the floor.
uniform bool flat_floor = false;
// So far the blood has run (void_altar_blood.gdshader): it fills the signs on its way.
uniform float reach = 0.0;

#include "res://src/client/painted_light.gdshaderinc"

const vec2 SOURCE = vec2(0.0, 0.85);
const vec2 RING = vec2(0.0, 2.75);
const float RADIUS = 1.98;
const float CHANNEL_RING = 4.05;
const vec3 OLD_BLOOD = vec3(0.07, 0.008, 0.01);
const vec3 LIVE_RED = vec3(0.75, 0.005, 0.0);

varying vec3 place;
varying vec3 facing;

void vertex() {
	place = VERTEX;
	facing = NORMAL;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float stroke(vec2 p, vec2 a, vec2 b) {
	vec2 way = b - a;
	return length(p - a - way * clamp(dot(p - a, way) / dot(way, way), 0.0, 1.0));
}

// One sign in a cell -0.5..0.5 by -1..1: an eye, open or shut, over or under a row of drops; none of anybody's letters.
float glyph(vec2 p, vec2 cell) {
	float up = hash(cell) < 0.5 ? -1.0 : 1.0;
	float pick = hash(cell + 3.7);
	vec2 q = p - vec2(0.0, 0.28 * up);
	float d = abs(length(q) - 0.3);
	if (pick < 0.4) {
		d = max(d, -(q.y * up) - 0.04);
		d = min(d, length(q) - 0.05);
	} else if (pick < 0.7) {
		d = min(d, length(q) - 0.09);
	} else {
		d = min(max(d, q.y * up - 0.04), stroke(q, vec2(-0.3, 0.0), vec2(0.3, 0.0)));
	}
	float drops = 1.0 + floor(hash(cell + 9.1) * 3.0);
	float x = (clamp(floor((p.x / 0.2) + drops * 0.5), 0.0, drops - 1.0) - (drops - 1.0) * 0.5) * 0.2;
	return min(d, stroke(p, vec2(x, -0.3 * up), vec2(x, (-0.5 - 0.2 * hash(cell + x)) * up)));
}

// How far a point at `r` from the middle, `turn` round it, is from the nearest cut of a band of signs, metres.
float band(float r, float turn, float low, float high, float count) {
	float d = min(abs(r - low), abs(r - high));
	float cell = turn / TAU * count;
	float tall = (high - low) * 0.5;
	float wide = TAU * r / count;
	vec2 p = vec2(fract(cell) - 0.5, (r - (low + high) * 0.5) / tall);
	return min(d, glyph(p, vec2(mod(floor(cell), count), count)) * min(wide, tall));
}

float cut(vec3 p) {
	float d;
	if (flat_floor) {
		vec2 q = p.xz - SOURCE;
		float r = length(q);
		float turn = atan(q.x, q.y) + PI;
		d = min(band(r, turn, 2.02, 2.66, 40.0), band(r, turn, 4.42, 5.0, 84.0));
		d = min(d, abs(r - 3.12));
	} else {
		vec2 q = p.xy - RING;
		d = band(length(q), atan(q.y, q.x) + PI, RADIUS - 0.12, RADIUS + 0.14, 66.0);
	}
	return 1.0 - smoothstep(0.012, 0.026, d);
}

// How far from the nearest channel, metres.
float channel(vec2 q) {
	float d = abs(length(q) - CHANNEL_RING) - 0.13;
	const vec3 WAYS[5] = {vec3(0.0, 5.6, 0.2), vec3(0.733, 4.2, 0.1), vec3(-0.733, 4.2, 0.1), vec3(1.658, 4.2, 0.09), vec3(-1.658, 4.2, 0.09)};
	for (int i = 0; i < 5; i++) {
		vec2 way = vec2(sin(WAYS[i].x), cos(WAYS[i].x));
		d = min(d, length(q - way * clamp(dot(q, way), 0.0, WAYS[i].y)) - WAYS[i].z);
	}
	return d;
}

void fragment() {
	vec3 nrm = normalize(facing);
	vec3 b = pow(abs(nrm), vec3(6.0));
	b /= b.x + b.y + b.z;
	vec3 at = place / tile;
	vec4 sx = texture(stone_tex, vec2(at.z, -at.y));
	vec4 sy = texture(stone_tex, at.xz);
	vec4 sz = texture(stone_tex, vec2(at.x, -at.y));
	vec4 s = sx * b.x + sy * b.y + sz * b.z;
	vec2 tx = (sx.gb - 0.5) * 2.0;
	vec2 ty = (sy.gb - 0.5) * 2.0;
	vec2 tz = (sz.gb - 0.5) * 2.0;
	vec3 bump = vec3(0.0, -tx.y, tx.x) * b.x + vec3(ty.x, 0.0, ty.y) * b.y + vec3(tz.x, -tz.y, 0.0) * b.z;
	float broad = texture(stone_tex, at.xz * 0.21 + at.y * 0.13).r;

	vec3 color = vec3(0.3, 0.29, 0.31);
	if (layer >= 0.0) {
		vec3 rock = textureLod(albedo_tex, vec3(0.5, 0.5, layer), 10.0).rgb;
		color = mix(color, rock / max(dot(rock, vec3(0.333)), 0.01) * 0.3, 0.45);
	}
	color *= s.r * 0.95 * mix(0.72, 1.22, smoothstep(0.35, 0.7, broad));
	color *= mix(0.2, 1.0, COLOR.r);
	color = mix(color, color * 1.8 + 0.015, COLOR.g * smoothstep(0.3, 0.6, s.r));

	// The signs, on what faces the one who looks at them, with a pale lip on one side.
	float shown = flat_floor ? smoothstep(0.8, 0.95, nrm.y) : smoothstep(0.75, 0.9, nrm.z) * step(1.0, place.y) * step(place.z, 0.48) * step(length(place.xy - RING), RADIUS + 0.3) * step(RADIUS - 0.3, length(place.xy - RING));
	shown *= 1.0 - smoothstep(9.0, 16.0, -VERTEX.z);
	float groove = 0.0;
	if (shown > 0.0) {
		float worn = smoothstep(0.2, 0.42, broad);
		groove = cut(place) * shown * worn;
		float lip = cut(place + (flat_floor ? vec3(0.014, 0.0, 0.014) : vec3(0.01, 0.012, 0.0))) * shown * worn;
		color *= 1.0 + 0.5 * max(lip - groove, 0.0);
		color *= 1.0 - 0.75 * groove;
	}
	float wet = 0.0;
	EMISSION = vec3(0.0);
	if (flat_floor) {
		vec2 q = place.xz - SOURCE;
		float soaked = smoothstep(0.34, 0.0, channel(q) + (broad - 0.5) * 0.5 + (s.r - 0.5) * 0.25);
		color = mix(color, OLD_BLOOD * (0.5 + s.r), soaked * 0.8);
		float come = smoothstep(0.0, 0.8, reach - length(q) - 1.4);
		wet = soaked * come;
		EMISSION = LIVE_RED * groove * come * 0.35;
	} else {
		// Down the face of the bowl and the steps under it.
		float under = smoothstep(0.5, 0.1, abs(place.x) + (broad - 0.5) * 0.6) * step(place.y, 1.45) * step(0.9, place.z);
		color = mix(color, OLD_BLOOD * (0.5 + s.r), under * 0.6);
	}
	ALBEDO = color;
	ROUGHNESS = mix(0.85, 0.35, wet);
	SPECULAR = 0.3 * wet;
	AO = mix(0.35, 1.0, COLOR.r) * (1.0 - 0.5 * s.a);
	AO_LIGHT_AFFECT = 0.4;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(normalize(nrm + bump * 1.15), 0.0)).xyz);
}
