shader_type spatial;
render_mode cull_disabled, specular_disabled;
// The wild wheat of the Barren Fields (barren_fields_wheat.gd): every stalk decides for itself at its own root whether
// it stands (the density map), how tall it is and where it ends with the distance.
// Mesh: UV the root in the patch (x, z), UV2.x the rank of the stalk (0..1), UV2.y the height along it (0..1), COLOR.r
// its tone, COLOR.g its phase, COLOR.b 1 on the ear, COLOR.a how far the vertex lies off the middle line of the stalk
// (1: WIDEST), NORMAL to which side.

uniform sampler2D density_tex : filter_linear, repeat_disable;
uniform float map_origin = 305.5;
uniform float map_size = 611.0;
// See grass.gdshader: what was pressed down and what fire took (GroundMarks).
uniform sampler2D press_tex : filter_nearest, repeat_enable;
uniform float press_span = 64.0;
uniform float press_now = 0.0;
uniform float press_life = 1.3;
uniform sampler2D burn_tex : filter_nearest, repeat_enable;
uniform float burn_span = 192.0;
uniform float burn_life = 50.0;
// Stalks end between these distances, each at its own.
uniform float fade_start = 8.0;
uniform float fade_end = 21.0;
// Nearer than this none of the layer is drawn.
uniform float born = 0.0;
// How wide a stalk of this layer is up close, a share of how wide it is from afar.
uniform float slender = 1.0;
uniform vec3 foot_color : source_color = vec3(0.27, 0.19, 0.09);
uniform vec3 stem_color : source_color = vec3(0.6, 0.46, 0.215);
uniform vec3 ear_color : source_color = vec3(0.8, 0.62, 0.28);

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/weather_surface.gdshaderinc"
#include "res://src/client/painted_light.gdshaderinc"
#include "res://src/client/view_clearing.gdshaderinc"
#include "res://src/client/bend.gdshaderinc"

const float WIDEST = 0.2;

varying vec3 stalk_color;
varying vec3 ground_normal;
varying float mist;

void vertex() {
	vec3 root = vec3(UV.x, 0.0, UV.y);
	vec3 at = (MODEL_MATRIX * vec4(root, 1.0)).xyz;
	float density = textureLod(density_tex, (at.xz + vec2(map_origin)) / map_size, 0.0).r;
	float rank = UV2.x;
	float t = UV2.y;
	float away = distance(at, CAMERA_POSITION_WORLD);

	float grows = smoothstep(rank * 0.8 + 0.04, rank * 0.8 + 0.2, density);
	float mine = mix(fade_start, fade_end - 3.0, fract(rank * 7.31 + COLOR.g));
	grows *= 1.0 - smoothstep(mine, mine + 3.0, away);
	grows *= step(born + 8.0 * fract(rank * 5.17), away + step(born, 0.0) * 100.0);
	float waves = vnoise(at.xz * 0.06 + 11.0);
	float size = grows * mix(0.78, 1.16, waves) * mix(0.86, 1.08, vnoise(at.xz * 0.5 + 31.0)) * mix(0.6, 1.0, density);
	float pressed = 1.0 - smoothstep(press_life, press_life + 0.6, press_now - textureLod(press_tex, at.xz / press_span, 0.0).r);
	pressed *= step(distance(at.xz, CAMERA_POSITION_WORLD.xz), press_span * 0.45);
	size *= 1.0 - 0.8 * pressed;
	float since = press_now - textureLod(burn_tex, (at.xz + 0.25 * vec2(sin(rank * 91.0), cos(rank * 57.0))) / burn_span, 0.0).r;
	float burnt = smoothstep(0.0, 0.5, since) * (1.0 - smoothstep(burn_life * 0.5, burn_life, since + rank * 6.0));
	burnt *= step(distance(at.xz, CAMERA_POSITION_WORLD.xz), burn_span * 0.45);
	size *= 1.0 - 0.72 * burnt;

	vec3 slim = VERTEX - NORMAL * COLOR.a * WIDEST * (1.0 - mix(slender, 1.0, smoothstep(6.0, 26.0, away)));
	vec3 v = root + (slim - root) * size;
	// Whole stretches lie the same way, as rain left them; here and there a patch is lodged almost flat.
	float swirl = vnoise(at.xz * 0.11 + 7.0) * 12.566;
	float lodged = smoothstep(0.72, 0.82, vnoise(at.xz * 0.13 + 53.0));
	v.xz += vec2(cos(swirl), sin(swirl)) * (0.1 + 0.42 * lodged) * t * t * size;
	v.y -= (v.y - root.y) * 0.5 * lodged * t;
	// The wind comes in fronts that roll over the field: the ears go down before them and shine.
	float front = vnoise(at.xz * 0.055 - vec2(TIME * 0.42, TIME * 0.25));
	float gust = front * front;
	float shiver = sin(TIME * 2.7 + COLOR.g * 6.283 + at.x * 0.7);
	v.xz += (vec2(0.85, 0.5) * (0.1 + 1.5 * gust) + 0.12 * vec2(shiver, -shiver)) * 0.2 * weather_wind * t * t * size;
	if (bend_count > 0) {
		vec3 bent = bent_away(at);
		v.xz += bend_local(bent.xy, MODEL_MATRIX) * 0.42 * t * size;
		v.y -= (v.y - root.y) * 0.5 * bent.z * t;
	}
	VERTEX = v;

	vec3 c = mix(foot_color, stem_color, smoothstep(0.0, 0.7, t));
	c = mix(c, ear_color, COLOR.b);
	// Some have gone dark and some pale; the ear is darker where it sits on the stalk.
	c *= mix(vec3(1.0), vec3(0.72, 0.62, 0.52), smoothstep(0.72, 0.95, COLOR.r)) * mix(1.0, mix(0.68, 1.06, smoothstep(0.74, 0.98, t)), COLOR.b);
	c *= (0.8 + 0.36 * COLOR.g) * mix(0.88, 1.08, waves) * (1.0 + 0.2 * smoothstep(0.3, 0.75, gust) * t);
	// From afar the ears are all one sees of a field, and they close over the dark under them.
	c = mix(c, mix(stem_color, ear_color, 0.45) * mix(0.88, 1.08, waves), 0.45 * smoothstep(12.0, 50.0, away));
	c = mix(weathered(c, at, 0.0), weather_cover_color.rgb, settled(at, 1.0) * (0.2 + 0.5 * t));
	stalk_color = c * (1.0 - 0.8 * burnt) * cloud_light(at, CAMERA_POSITION_WORLD, TIME);
	mist = low_mist_at(at, CAMERA_POSITION_WORLD);
	ground_normal = relief_normal(normalize(cross(MODEL_MATRIX[2].xyz, MODEL_MATRIX[0].xyz)));
}

void fragment() {
	if (in_clearing(VERTEX, FRAGCOORD.xy, VIEW_MATRIX, IN_SHADOW_PASS)) {
		discard;
	}
	ALBEDO = stalk_color * (1.0 - mist);
	// Lit exactly as the ground it stands on, on both faces.
	NORMAL = normalize((VIEW_MATRIX * vec4(ground_normal, 0.0)).xyz);
	ROUGHNESS = 1.0;
	EMISSION = low_mist.rgb * mist;
}
