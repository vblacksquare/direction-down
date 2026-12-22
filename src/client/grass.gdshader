shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;
// The carpet of grass: square patches of blades standing in tufts (LevelScatter._patch_mesh). Every blade decides for
// itself at its own root: whether it grows (the density map), how tall it is and what colour (noise over the world
// and the ground under it), and where it ends with the distance. So a patch has no edge and no centre, and the
// layers of detail thin out blade by blade.
// Mesh: UV the root in the patch (x, z), UV2.x the rank of the blade (0..1), UV2.y the height along it (0..1),
// COLOR.r its tone (mostly its tuft's), COLOR.g its
// phase, NORMAL where it leans, out of the tuft.

uniform sampler2D density_tex : filter_linear, repeat_disable;
uniform sampler2D splat_a : filter_linear, repeat_disable;
uniform float splat_origin = 265.5;
uniform float splat_size = 531.0;
// When each spot was last pressed down (GroundMarks), wrapped round every press_span metres, and the time now.
uniform sampler2D press_tex : filter_nearest, repeat_enable;
uniform float press_span = 64.0;
uniform float press_now = 0.0;
uniform float press_life = 1.3;
uniform float sway = 0.16;
uniform float wind_speed = 1.1;
// Blades end between these distances, each at its own.
uniform float fade_start = 14.0;
uniform float fade_end = 26.0;
// The colour of a blade at the soil, as a share of its own.
uniform float root_shade = 0.42;
// How much of the light that falls on the back of a blade comes through its front.
uniform float glow_through = 0.3;

#include "res://src/client/meadow.gdshaderinc"

varying vec3 blade_color;
varying float up_blade;
varying vec3 soft_normal;

void vertex() {
	vec3 root = vec3(UV.x, 0.0, UV.y);
	vec3 at = (MODEL_MATRIX * vec4(root, 1.0)).xyz;
	vec2 map = (at.xz + vec2(splat_origin)) / splat_size;
	float density = textureLod(density_tex, map, 0.0).r;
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

	vec3 v = root + (VERTEX - root) * vec3(size, size, size);
	// Neighbours lie the same way, in swirls of a metre or two, as rain and wind left them.
	float swirl = vnoise(at.xz * 0.45 + 7.0) * 12.566;
	v.xz += vec2(cos(swirl), sin(swirl)) * 0.12 * t * t * size;
	// The wind comes in fronts that roll over the field.
	float front = vnoise(at.xz * 0.07 - vec2(TIME * wind_speed * 0.35, TIME * wind_speed * 0.2));
	float gust = 0.25 + 1.5 * front * front;
	float shiver = sin(TIME * wind_speed * 3.1 + COLOR.g * 6.283 + at.x * 0.8);
	v.xz += (vec2(0.8, 0.45) * gust + 0.25 * vec2(shiver, -shiver)) * sway * t * t * size;
	VERTEX = v;

	vec3 tip = meadow_color(at.xz, ground.g, ground.b, COLOR.r);
	// Dark in the thick of the carpet, not where single tufts stand on open ground; the very tips are dry.
	float shade = mix(0.75, root_shade, density);
	blade_color = tip * mix(shade, 1.0, smoothstep(0.0, 0.9, t));
	blade_color = mix(blade_color, dry_color, 0.3 * smoothstep(0.75, 1.0, t) * COLOR.g);
	up_blade = t;
	soft_normal = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	ALBEDO = blade_color;
	// Lit as the ground it stands on, turned out of the tuft and across the blade, on both faces alike.
	NORMAL = normalize((VIEW_MATRIX * vec4(vec3(0.0, 1.0, 0.0) + 0.6 * soft_normal, 0.0)).xyz);
	BACKLIGHT = blade_color * glow_through * smoothstep(0.1, 0.9, up_blade);
	AO = mix(0.55, 1.0, smoothstep(0.0, 0.6, up_blade));
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = 1.0;
}
