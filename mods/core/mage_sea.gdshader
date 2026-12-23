shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// The mage's ultimate: ground sunk in venous blood. Nearly black burgundy, thick and slow: broad folds creep over it, dark
// clots drift in it, bubbles swell and give. Solid, so grass and bodies stand in it. The edge is ragged and has a swollen lip.
// Mesh (MageFx.disc_mesh): flat, of radius 1; UV.x: how far out.

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/ground_blend.gdshaderinc"

uniform float radius = 18.0;
// 0 to 1: how far it has spread over the ground, and how much of it has drained away again.
uniform float flood = 1.0;
uniform float drained = 0.0;
uniform vec3 clot : source_color = vec3(0.055, 0.002, 0.012);
uniform vec3 blood : source_color = vec3(0.15, 0.004, 0.02);
uniform vec3 fold : source_color = vec3(0.3, 0.012, 0.045);
uniform vec3 shine : source_color = vec3(0.78, 0.3, 0.34);
uniform vec3 lip : source_color = vec3(0.5, 0.012, 0.035);

varying vec3 where;
varying vec3 middle;

// Where a corner at `at` (world) lies on the terrain, `lift` metres over it.
float ground_at(vec3 at) {
	return ground_size > 0.0 ? textureLod(ground_height, (at.xz + vec2(ground_origin)) / ground_size, 0.0).r : at.y;
}

// Folds of something thick: noise that is pushed about by slower noise.
float thick(vec2 p) {
	vec2 slow = vec2(vnoise(p * 0.35 + vec2(TIME * 0.05, 3.0)), vnoise(p * 0.35 + vec2(17.0, -TIME * 0.045)));
	return vnoise(p * 0.55 + slow * 3.2 + TIME * 0.03) * 0.7 + vnoise(p * 1.7 + slow * 4.0 - TIME * 0.05) * 0.3;
}

// Metres to the ragged edge, positive inside.
float inside(vec3 at) {
	vec2 way = at.xz - middle.xz;
	float ragged = (vnoise(at.xz * 0.45 + 60.0) - 0.5) * 2.4 + (vnoise(at.xz * 1.6 + 20.0) - 0.5) * 0.7;
	return radius * flood - 1.2 + ragged * min(flood * 2.0, 1.0) - length(way);
}

void vertex() {
	middle = MODEL_MATRIX[3].xyz;
	where = (MODEL_MATRIX * vec4(VERTEX * radius * 1.05, 1.0)).xyz;
	where.y = ground_at(where);
	float deep = smoothstep(0.0, 0.8, inside(where)) * (1.0 - drained);
	where.y += 0.02 + 0.13 * deep + 0.05 * deep * vnoise(where.xz * 0.6 + TIME * 0.12);
	vec3 seen = (VIEW_MATRIX * vec4(where, 1.0)).xyz;
	seen *= 1.0 - min(0.003 + 0.02 / max(length(seen), 0.5), 0.04);
	POSITION = PROJECTION_MATRIX * vec4(seen, 1.0);
}

void fragment() {
	vec2 p = where.xz + 200.0;  // the hash wants positive numbers
	float within = inside(where);
	float h = thick(p);
	// Draining, it goes from the edge and from the high spots first.
	if (within < 0.0 || h < drained * 1.1 - 0.05) {
		discard;
	}
	float edge = max(fwidth(h), 0.001);
	vec3 c = mix(clot, blood, smoothstep(0.4 - edge, 0.4 + edge, h));
	c = mix(c, fold, smoothstep(0.6 - edge, 0.6 + edge, h));
	// A wet gleam where a fold turns to the sky, drawn as a hard streak.
	vec2 slope = vec2(thick(p + vec2(0.16, 0.0)) - h, thick(p + vec2(0.0, 0.16)) - h) / 0.16;
	vec3 n = normalize(vec3(-slope.x * 0.8, 1.0, -slope.y * 0.8));
	vec3 eye = normalize(CAMERA_POSITION_WORLD - where);
	float gleam = dot(n, normalize(eye + normalize(vec3(0.45, 0.7, 0.3))));
	c = mix(c, shine, smoothstep(0.978, 0.982, gleam) * 0.7);
	// Bubbles: one here and there in cells of 1.4 m, each swells slowly, gleams and gives.
	vec2 cell = floor(p / 1.4);
	float own = hash12(cell);
	float age = fract(TIME * mix(0.12, 0.3, own) + own * 9.0);
	vec2 spot = (cell + 0.3 + 0.4 * vec2(hash12(cell + 5.0), hash12(cell + 9.0))) * 1.4;
	float size = mix(0.1, 0.32, hash12(cell + 2.0)) * smoothstep(0.0, 0.8, age) * step(age, 0.94) * step(0.55, own);
	float out_of = length(p - spot);
	if (out_of < size) {
		c = mix(fold, lip, smoothstep(size * 0.7, size * 0.8, out_of));
		c = mix(c, shine, step(length(p - spot + vec2(size * 0.35)), size * 0.2));
	}
	// The swollen lip shows from afar where it ends.
	c = mix(c, lip, 1.0 - smoothstep(0.16, 0.24, within));
	ALBEDO = c;
}
