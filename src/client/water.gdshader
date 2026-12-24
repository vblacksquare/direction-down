shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert, specular_schlick_ggx;
// The water of the level: one material for every pond, the river and the sea of a planet with a tide. A calm, painted
// surface in the cold light:
//  * where it ends is decided here, not by the mesh: the mesh reaches under the banks and the shore map says how high
//    the ground is under every pixel. The edge is thin and clear, the ground shows through and darkens with the depth
//    in calm tones, and the edge breathes (laps up the bank and back);
//  * near the shore soft lines of foam run towards the bank and fade, broken by noise; what stands in the water (rocks,
//    piers, legs) has foam round it, found from the depth buffer;
//  * a river runs along its own course (vertex colour: flow direction and speed; UV: how far along and across it),
//    faster in the middle, with pale streaks drawn in those coordinates; the two normal maps are carried by the flow in
//    two half cycle phases;
//  * the sea takes in slow swells from the open side; a pond hardly moves;
//  * the sky lies on it at a low angle, the sun glints sparsely, the rain rings it;
//  * from below (the camera under water, see UnderwaterView) it is a rippling mirror of the murk, and the world above
//    shows through it, bent, the steeper one looks up.

uniform vec3 shallow_color : source_color = vec3(0.11, 0.165, 0.17);
uniform vec3 deep_color : source_color = vec3(0.024, 0.042, 0.05);
uniform vec3 sky_color : source_color = vec3(0.56, 0.63, 0.7);
// The murk mirrored in the surface from below; LevelAtmosphere's water_color.
uniform vec3 under_color : source_color = vec3(0.16, 0.3, 0.34);
uniform vec3 foam_color : source_color = vec3(0.56, 0.63, 0.68);
uniform float wave_strength = 0.3;
uniform float refract_strength = 0.04;
// How fast the current is seen to run on a river (m/s) and the slow drift of still water (m/s).
uniform float river_speed = 1.3;
uniform vec2 drift = vec2(0.05, 0.03);
// LevelAtmosphere: water_waves, water_foam, water_flow.
uniform float waves = 1.0;
uniform float foam_amount = 1.0;
uniform float flow_rate = 1.0;
// The way the swell of the sea travels (from the open sea to the land).
uniform vec2 swell_dir = vec2(-0.6, -0.8);
// The mesh is drawn this far over the water's height, so that the edge can lap that high up a bank (metres); rivers and
// ponds, which lap less, half of it.
uniform float lift = 0.08;
uniform bool use_maps = false;
uniform bool use_foam_map = false;
uniform float tile_large = 24.0;
uniform float tile_small = 5.0;
uniform float tile_foam = 6.0;
uniform float flip_green = -1.0;
uniform sampler2D tex_normal_large : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_normal_small : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_foam : filter_linear_mipmap_anisotropic, repeat_enable;
// The ground under the water (TerrainView): r its height, g its slope, b the water's height; one texel per metre.
uniform sampler2D shore_tex : filter_linear, repeat_disable, hint_default_black;
// Half the side of the mapped world, metres; 0: no map, all water is deep.
uniform float shore_half = 0.0;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/weather_surface.gdshaderinc"

varying vec3 world_pos;
varying float water_level;
varying vec4 flow_info;
varying vec2 river_uv;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	water_level = world_pos.y;
	float raise = lift * (COLOR.a < 0.5 ? 1.0 : 0.5);
	VERTEX.y += raise;
	world_pos.y += raise;
	flow_info = COLOR;
	river_uv = UV;
}

// Cheap sine waves for water without textures: the slope (x, z).
vec2 wave_slope(vec2 p, float t) {
	vec2 g = vec2(0.0);
	g += vec2(cos(p.x * 0.9 + t * 1.3), cos(p.y * 0.7 - t * 1.1)) * 0.5;
	g += vec2(cos((p.x + p.y) * 1.7 - t * 1.9), cos((p.x - p.y) * 1.3 + t * 1.6)) * 0.25;
	g += vec2(cos(p.x * 3.1 + p.y * 2.3 + t * 2.7), cos(p.y * 3.7 - p.x * 1.9 - t * 2.3)) * 0.12;
	return -g;
}

// The two phases of a flow: where each is (0 to 1) and what it weighs. `shift` sets neighbouring stretches apart, so
// that the whole river never swaps its picture at once.
void flow_phases(float cycle, float shift, out vec2 phase, out vec2 weight) {
	float t = TIME / cycle + shift;
	phase = vec2(fract(t), fract(t + 0.5));
	weight = 1.0 - abs(2.0 * phase - 1.0);
	weight /= max(length(weight), 0.001);
}

// Pale streaks drawn out along the course of a river: long soft strands that wander a little across it, so that they
// never read as ruled lines.
float streaks(vec2 at) {
	at.y += (vnoise(at * vec2(0.17, 0.45)) - 0.5) * 1.5;
	return vnoise(at * vec2(0.1, 1.4)) * 0.65 + vnoise(at * vec2(0.27, 3.1) + 19.0) * 0.35;
}

// The OpenGL renderer's depth buffer runs from -1 to 1, the others' from 0 to 1.
vec3 view_space(vec2 uv, float depth, mat4 inv_projection) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(uv, depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(uv * 2.0 - 1.0, depth);
#endif
	vec4 view = inv_projection * vec4(ndc, 1.0);
	return view.xyz / view.w;
}

void fragment() {
	vec2 p = world_pos.xz;
	float dist = length(world_pos - CAMERA_POSITION_WORLD);
	float sea = 1.0 - step(0.5, flow_info.a);
	vec2 flow = (flow_info.rg * 2.0 - 1.0) * (1.0 - sea);
	float speed = flow_info.b * (1.0 - sea);
	float river = smoothstep(0.05, 0.2, speed);

	// The ground under this pixel; off the map the water is deep.
	float ground = water_level - 3.0;
	float slope = 0.5;
	if (max(abs(p.x), abs(p.y)) < shore_half) {
		vec2 g = textureLod(shore_tex, (p + shore_half + 0.5) / (shore_half * 2.0 + 1.0), 0.0).rg;
		ground = g.r;
		slope = max(g.g, 0.07);
	}
	float depth = water_level - ground;

	// The edge breathes: it laps up and back, and noise breaks the straight line of the triangles.
	float beat = vnoise(p * 0.09) * 6.283;
	float lap = sin(TIME * 1.25 + beat);
	float lap_high = mix(mix(0.004, 0.012, river), 0.045, sea) * waves;
	float wobble = (vnoise(p * 0.55) - 0.5) * 0.036 + (vnoise(p * 1.9 + 41.0) - 0.5) * 0.02;
	float edge_depth = depth + lap * lap_high + wobble * (0.4 + 0.6 * smoothstep(-0.05, 0.05, depth));
	// How far the waterline is, metres along the ground.
	float to_shore = max(edge_depth, 0.0) / slope;

	float far = smoothstep(25.0, 170.0, dist);
	float calm = mix(0.25, 1.0, smoothstep(0.02, 0.45, depth));
	float gusts = 0.45 + 1.1 * vnoise(p * 0.055 + TIME * vec2(0.021, -0.017));
	float kind = mix(mix(0.45, 0.8, river), 0.95, sea);
	float strength = wave_strength * waves * kind * calm * gusts * mix(1.0, 0.3, far) * (1.0 + weather_wind * 0.7);

	vec2 vel = flow * river_speed * flow_rate * speed + mix(drift, swell_dir * 0.2, sea);
	vec2 tilt;
	if (use_maps) {
		float shift = vnoise(p * 0.13 + 7.0);
		vec2 phase;
		vec2 weight;
		flow_phases(2.8, shift, phase, weight);
		vec2 tl = (texture(tex_normal_large, (p - vel * 2.8 * phase.x) / tile_large).rg * 2.0 - 1.0) * weight.x
				+ (texture(tex_normal_large, (p - vel * 2.8 * phase.y) / tile_large + vec2(0.31, 0.57)).rg * 2.0 - 1.0) * weight.y;
		flow_phases(1.7, shift, phase, weight);
		vec2 ts = (texture(tex_normal_small, (p - vel * 1.7 * phase.x) / tile_small).rg * 2.0 - 1.0) * weight.x
				+ (texture(tex_normal_small, (p - vel * 1.7 * phase.y) / tile_small + vec2(0.31, 0.57)).rg * 2.0 - 1.0) * weight.y;
		tilt = (tl * 0.75 + ts * (1.0 - 0.8 * far)) * vec2(1.0, flip_green) * 1.6 * strength;
	} else {
		tilt = wave_slope(p - vel * TIME, TIME) * strength * (1.0 - 0.7 * far);
	}
	// The sea's swell: long waves that come in from the open side.
	float swell = 0.0;
	if (sea > 0.5) {
		float along = dot(p, swell_dir) * 0.5 - TIME * 1.25 + vnoise(p * 0.05) * 5.0;
		swell = sin(along) * (1.0 - smoothstep(60.0, 220.0, dist)) * smoothstep(0.1, 0.8, depth) * waves;
		tilt -= swell_dir * cos(along) * 0.05 * waves * (1.0 - far);
	}
	if (dist < 30.0) {
		tilt += rain_rings(p) * 0.3;
	}
	vec3 wn = normalize(vec3(tilt.x, 1.0, tilt.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);

	if (!FRONT_FACING) {
		vec3 ray = normalize(world_pos - CAMERA_POSITION_WORLD);
		// Real water would mirror everything but a circle overhead; here what stands on the shore stays visible.
		float window = smoothstep(0.08, 0.6, dot(ray, wn));
		vec2 bent = clamp(SCREEN_UV + (VIEW_MATRIX * vec4(wn.x, 0.0, wn.z, 0.0)).xy * 0.12, vec2(0.002), vec2(0.998));
		if (view_space(bent, texture(depth_tex, bent).r, INV_PROJECTION_MATRIX).z > VERTEX.z) {
			bent = SCREEN_UV;
		}
		float glint = smoothstep(0.05, 0.35, length(wn.xz));
		vec3 mirror = under_color * (0.8 + 1.2 * glint);
		ALBEDO = vec3(0.0);
		EMISSION = mix(mirror, textureLod(screen_tex, bent, 0.0).rgb, 0.3 + 0.65 * window);
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
		ALPHA = 1.0;
	} else {
		float depth_here = texture(depth_tex, SCREEN_UV).r;
		vec3 view_pos = view_space(SCREEN_UV, depth_here, INV_PROJECTION_MATRIX);
		float thickness = max(-view_pos.z + VERTEX.z, 0.0);

		// Refraction: bend where the bed is read, but never to something standing in front of the water.
		vec2 ruv = SCREEN_UV + NORMAL.xy * refract_strength * clamp(thickness * 0.6, 0.0, 1.0) * smoothstep(0.02, 0.3, depth);
		ruv = clamp(ruv, vec2(0.002), vec2(0.998));
		vec3 view_pos2 = view_space(ruv, texture(depth_tex, ruv).r, INV_PROJECTION_MATRIX);
		if (view_pos2.z > VERTEX.z) {
			ruv = SCREEN_UV;
		}
		vec3 scene = textureLod(screen_tex, ruv, 0.0).rgb;

		// Depth in three calm tones, their borders broken by noise. Something just under the surface (a rock, a leg)
		// is shallow however deep the bed: the view ray crosses little water.
		float toned = min(edge_depth + (vnoise(p * 0.7 + 13.0) - 0.5) * 0.16, thickness * 1.4 + 0.08);
		// The bank under it is wet already (shore_wet.gdshaderinc): the water itself only cools it at first.
		vec3 body = scene * mix(vec3(1.0), vec3(0.82, 0.92, 0.95), smoothstep(0.0, 0.07, edge_depth));
		body = mix(body, body * 0.55 + shallow_color * 0.5, smoothstep(0.1, 0.2, toned));
		body = mix(body, scene * 0.1 + shallow_color * 0.75, smoothstep(0.34, 0.48, toned));
		body = mix(body, deep_color, smoothstep(0.62, 0.95, toned) * 0.94);
		body *= 1.0 + 0.16 * swell;

		// The sky lies on it, the more the lower one looks.
		float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float fresnel = pow(clamp(1.0 - ndv, 0.0, 1.0), 4.0);
		float mirrored = clamp(0.02 + fresnel * 0.42, 0.0, 0.34) * smoothstep(0.05, 0.45, toned);
		body = mix(body, sky_color * (0.45 + 0.25 * gusts), mirrored);

		// Pale strokes carried down the river, faster in the middle than at the banks.
		if (river > 0.001 && dist < 110.0) {
			float run = river_speed * flow_rate * speed;
			vec2 phase;
			vec2 weight;
			flow_phases(3.2, vnoise(river_uv * vec2(0.06, 0.2)), phase, weight);
			weight *= weight;
			float strokes = smoothstep(0.55, 0.88, streaks(river_uv - vec2(run * 3.2 * phase.x, 0.0))) * weight.x
					+ smoothstep(0.55, 0.88, streaks(river_uv - vec2(run * 3.2 * phase.y - 17.3, 0.0))) * weight.y;
			float shown = strokes * river * smoothstep(0.08, 0.35, toned) * (1.0 - smoothstep(55.0, 110.0, dist));
			body = mix(body, sky_color * 0.9, shown * 0.15);
		}

		// Foam. Soft lines that run towards the bank and fade out, of no even width.
		float shore_foam = mix(mix(0.1, 0.24, river), 0.8, sea);
		float run_in = fract(to_shore * 0.55 + TIME * 0.2 + vnoise(p * 0.3) * 0.25 + beat / 25.0);
		float ragged = vnoise(p * 0.85 + TIME * vec2(-0.06, 0.09));
		float line = smoothstep(0.5 + 0.3 * ragged, 0.88, run_in) * (1.0 - smoothstep(0.88, 1.0, run_in));
		line *= smoothstep(0.05, 0.3, to_shore) * (1.0 - smoothstep(0.7, 3.4, to_shore)) * (1.0 - smoothstep(0.35, 0.8, depth));
		line *= smoothstep(0.2, 0.62, vnoise(p * 0.33 + TIME * vec2(0.05, 0.03)));
		// The froth of the lapping edge, in patches.
		// The sea's is broader than a pond's.
		float froth = (1.0 - smoothstep(0.01, mix(0.055, 0.11, sea), edge_depth)) * smoothstep(0.3, 0.85, vnoise(p * 1.7 + lap * 0.35));
		froth *= mix(0.6, 1.0, smoothstep(-0.2, 0.9, lap));
		// Round what stands in the water: little water between it and the eye, though the bed is well below.
		float round_it = (1.0 - smoothstep(0.03, 0.24, thickness)) * smoothstep(0.14, 0.34, depth);
		round_it *= smoothstep(0.3, 0.65, vnoise(p * 2.4 + TIME * vec2(0.33, -0.21)));
		float foam = clamp(line * shore_foam * mix(0.62, 0.8, sea) + froth * shore_foam * mix(0.4, 0.6, sea) + round_it * 0.6, 0.0, 1.0);
		foam *= foam_amount * (1.0 - smoothstep(70.0, 190.0, dist));
		if (use_foam_map && foam > 0.001) {
			float speck = texture(tex_foam, (p - vel * 0.4) / tile_foam).r;
			foam *= 0.7 + 0.55 * smoothstep(0.2, 0.75, speck);
		}
		foam = clamp(foam, 0.0, 1.0);

		float alpha = smoothstep(0.0, max(0.05, fwidth(edge_depth) * 1.5), edge_depth);
		ALBEDO = foam_color * foam;
		EMISSION = body * (1.0 - foam);
		ALPHA = alpha;
		// Far off the sun's reflection is spread and dimmed: on a calm, near mirror it burns a white blot with a hard edge.
		ROUGHNESS = mix(mix(mix(0.16, 0.55, far), 0.75, sea * far), 0.65, foam);
		METALLIC = 0.0;
		SPECULAR = 0.28 * smoothstep(0.03, 0.25, toned) * mix(mix(0.7, 0.45, sea), 0.2, far);
		float mist = low_mist_at(world_pos, CAMERA_POSITION_WORLD);
		ALBEDO *= 1.0 - mist;
		EMISSION = mix(EMISSION, low_mist.rgb, mist);
		SPECULAR *= 1.0 - mist;
	}
}
