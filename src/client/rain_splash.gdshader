shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;
// Where the rain meets the ground (WeatherFall): rings that lie on it and little crowns thrown up. Each lives a moment
// and is born again somewhere else round the camera. Mesh: as in precipitation.gdshader.

uniform float reach = 13.0;
uniform vec4 color : source_color = vec4(0.7, 0.78, 0.88, 0.3);
uniform float life = 0.38;
uniform float amount = 0.0;

#include "res://src/client/weather_ground.gdshaderinc"

varying vec2 place;
varying float age;
varying float alpha;
varying float crown;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	vec4 r = CUSTOM0;
	float turn = TIME / life + r.x;
	age = fract(turn);
	float n = mod(floor(turn), 997.0);
	vec2 low = CAMERA_POSITION_WORLD.xz - reach;
	vec2 xz = low + mod(vec2(hash12(vec2(r.y * 511.0, n)), hash12(vec2(r.z * 733.0, n + 0.5))) * reach * 2.0 - low, reach * 2.0);
	float h = sky_floor(xz);
	float hx = sky_floor(xz + vec2(0.5, 0.0)) - h;
	float hz = sky_floor(xz + vec2(0.0, 0.5)) - h;
	crown = step(0.6, fract(r.w * 37.7));
	alpha = 1.0 - smoothstep(reach * 0.6, reach, distance(xz, CAMERA_POSITION_WORLD.xz));
	// Not on the edge of a wall, where the height jumps.
	bool there = r.w < amount && h > -900.0 && abs(hx) < 0.35 && abs(hz) < 0.35;

	vec2 corner = UV - 0.5;
	vec3 at = vec3(xz.x, h + 0.03, xz.y);
	float size = mix(0.07, 0.17, r.z);
	if (crown > 0.5) {
		vec3 right = normalize(vec3(VIEW_MATRIX[0].x, 0.0, VIEW_MATRIX[2].x) + vec3(0.00001, 0.0, 0.0));
		at += right * corner.x * size + vec3(0.0, (1.0 - UV.y) * size * 0.9, 0.0);
	} else {
		at += vec3(corner.x, corner.x * hx * 2.0 + corner.y * hz * 2.0, corner.y) * size * 1.4;
	}
	place = UV * 2.0 - 1.0;
	VERTEX = there ? (VIEW_MATRIX * vec4(at, 1.0)).xyz : vec3(0.0, 0.0, 10.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float shape;
	if (crown > 0.5) {
		// A few drops on their way up and out, and down again.
		shape = 0.0;
		for (int i = 0; i < 4; i++) {
			float side = (float(i) - 1.5) * 0.5;
			vec2 drop = vec2(side * age, 1.0 - 4.0 * age * (1.0 - age) * (1.6 - abs(side) * 0.6));
			shape = max(shape, 1.0 - smoothstep(0.03, 0.12, distance(place, drop)));
		}
	} else {
		float ring = abs(length(place) - age * 0.85);
		shape = 1.0 - smoothstep(0.0, 0.16, ring);
	}
	ALBEDO = color.rgb;
	ALPHA = color.a * shape * alpha * (1.0 - age);
}
