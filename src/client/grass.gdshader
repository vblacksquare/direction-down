shader_type spatial;
render_mode cull_disabled, specular_disabled;
// The carpet of grass: square patches of blades standing in tufts (LevelScatter._patch_mesh). Every blade decides for
// itself at its own root: whether it grows (the density map), how tall it is and what colour (noise over the world
// and the ground under it), and where it ends with the distance. So a patch has no edge and no centre, and the
// layers of detail thin out blade by blade.
// Mesh: UV the root in the patch (x, z), UV2.x the rank of the blade (0..1), UV2.y the height along it (0..1),
// COLOR.r its tone (mostly its tuft's), COLOR.g its
// phase.

uniform sampler2D density_tex : filter_linear, repeat_disable;
uniform sampler2D splat_a : filter_linear, repeat_disable;
uniform float splat_origin = 265.5;
uniform float splat_size = 531.0;
// When each spot was last pressed down (GroundMarks), wrapped round every press_span metres, and the time now.
uniform sampler2D press_tex : filter_nearest, repeat_enable;
uniform float press_span = 64.0;
uniform float press_now = 0.0;
uniform float press_life = 1.3;
// The same for when fire took it; it takes burn_life seconds to grow back.
uniform sampler2D burn_tex : filter_nearest, repeat_enable;
uniform float burn_span = 192.0;
uniform float burn_life = 50.0;
uniform float sway = 0.16;
uniform float wind_speed = 1.1;
// Blades end between these distances, each at its own.
uniform float fade_start = 14.0;
uniform float fade_end = 26.0;
// A blade has the colour of the ground, times these at its root and at its tip.
uniform float root_light = 0.8;
uniform float tip_light = 1.4;

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/weather_surface.gdshaderinc"
#include "res://src/client/painted_light.gdshaderinc"
#include "res://src/client/view_clearing.gdshaderinc"
#include "res://src/client/bend.gdshaderinc"

varying vec3 blade_color;
varying vec3 ground_normal;
varying float mist;

void vertex() {
	vec3 root = vec3(UV.x, 0.0, UV.y);
	vec3 at = (MODEL_MATRIX * vec4(root, 1.0)).xyz;
	vec2 map = (at.xz + vec2(splat_origin)) / splat_size;
	vec2 cell = textureLod(density_tex, map, 0.0).rg;
	float density = cell.r * meadow_islands(at.xz);
	float lift = cell.g * 2.0 - 1.0;
	vec4 ground = textureLod(splat_a, map, 0.0);
	float rank = UV2.x;
	float t = UV2.y;

	float grows = smoothstep(rank * 0.9, rank * 0.9 + 0.12, density);
	float mine = mix(fade_start, fade_end - 3.0, fract(rank * 7.31 + COLOR.g));
	float near = 1.0 - smoothstep(mine, mine + 3.0, distance(at, CAMERA_POSITION_WORLD));
	float size = grows * near * meadow_height(at.xz, density);
	// Something slid over it: down, then up again.
	float pressed = 1.0 - smoothstep(press_life, press_life + 0.6, press_now - textureLod(press_tex, at.xz / press_span, 0.0).r);
	pressed *= step(distance(at.xz, CAMERA_POSITION_WORLD.xz), press_span * 0.45);
	size *= 1.0 - 0.88 * pressed;
	float since = press_now - textureLod(burn_tex, (at.xz + 0.25 * vec2(sin(rank * 91.0), cos(rank * 57.0))) / burn_span, 0.0).r;
	float burnt = smoothstep(0.0, 0.5, since) * (1.0 - smoothstep(burn_life * 0.5, burn_life, since + rank * 6.0));
	burnt *= step(distance(at.xz, CAMERA_POSITION_WORLD.xz), burn_span * 0.45);
	size *= 1.0 - 0.75 * burnt;

	// Tussocks stand tall, moss lies low, and hardly anything grows on bare earth.
	vec3 clump = meadow_clumps(at.xz, CAMERA_POSITION_WORLD);
	size *= 1.0 - 0.8 * clump.z;
	vec3 v = root + (VERTEX - root) * vec3(size, size * (1.0 + 1.1 * clump.x - 0.6 * clump.y), size);
	// Neighbours lie the same way, in swirls of a metre or two, as rain and wind left them.
	float swirl = vnoise(at.xz * 0.45 + 7.0) * 12.566;
	v.xz += vec2(cos(swirl), sin(swirl)) * 0.12 * t * t * size;
	// The wind comes in fronts that roll over the field.
	float front = vnoise(at.xz * 0.07 - vec2(TIME * wind_speed * 0.35, TIME * wind_speed * 0.2));
	float gust = 0.25 + 1.5 * front * front;
	float shiver = sin(TIME * wind_speed * 3.1 + COLOR.g * 6.283 + at.x * 0.8);
	v.xz += (vec2(0.8, 0.45) * gust + 0.25 * vec2(shiver, -shiver)) * sway * weather_wind * t * t * size;
	// Someone stands or walks in it: it parts and lies over.
	if (bend_count > 0) {
		vec3 bent = bent_away(at);
		v.xz += bend_local(bent.xy, MODEL_MATRIX) * 0.4 * t * size;
		v.y *= 1.0 - 0.5 * bent.z * t;
	}
	VERTEX = v;

	blade_color = clump_color(meadow_relief(meadow_color(at.xz, ground.g, ground.b), lift), clump) * mix(root_light, tip_light + 0.25 * (COLOR.r - 0.5), t);
	// Ash gathers on the tips.
	blade_color = mix(weathered(blade_color, at, 0.0), weather_cover_color.rgb, settled(at, 1.0) * (0.25 + 0.5 * t));
	blade_color *= (1.0 - 0.8 * burnt) * cloud_light(at, CAMERA_POSITION_WORLD, TIME);
	mist = low_mist_at(at, CAMERA_POSITION_WORLD);
	// The patch is sheared along the slope: its axes lie on the ground.
	ground_normal = relief_normal(normalize(cross(MODEL_MATRIX[2].xyz, MODEL_MATRIX[0].xyz)));
}

void fragment() {
	if (in_clearing(VERTEX, FRAGCOORD.xy, VIEW_MATRIX, IN_SHADOW_PASS)) {
		discard;
	}
	ALBEDO = blade_color;
	// Lit exactly as the ground it stands on, on both faces.
	NORMAL = normalize((VIEW_MATRIX * vec4(ground_normal, 0.0)).xyz);
	ROUGHNESS = 1.0;
	ALBEDO *= 1.0 - mist;
	EMISSION = low_mist.rgb * mist;
}
