shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert, specular_disabled;
// The water of the Warm Mire, in the place of the game's (hook "level.dressed", warm_mire_dress.gd): still, warm and
// shallow. The sky lies in it, pale and cold high up and warm along the rim; slow rings open where something breathes
// below; scum gathers at the banks and steam creeps over it. Where one wades only ankle deep the bed shows through,
// warm and brown; a pale seam marks where it drops away, and beyond it the water is dark and mirrors more.
// The game feeds it what it feeds its own water (TerrainView._paint_water, the shore map).

uniform vec3 sky_color : source_color = vec3(0.54, 0.5, 0.39);
uniform vec3 shallow_color : source_color = vec3(0.02, 0.018, 0.012);
uniform vec3 deep_color : source_color = vec3(0.004, 0.004, 0.003);
uniform vec3 under_color : source_color = vec3(0.022, 0.027, 0.023);
uniform float waves = 0.2;
uniform float lift = 0.08;
// What the shallows are stained with, and what floats on the water.
uniform vec3 peat_color : source_color = vec3(0.21, 0.15, 0.08);
uniform vec3 scum_color : source_color = vec3(0.235, 0.29, 0.205);
// The ground under the water: r its height, g its slope (TerrainView).
uniform sampler2D shore_tex : filter_linear, repeat_disable, hint_default_black;
uniform float shore_half = 0.0;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/weather_surface.gdshaderinc"

varying vec3 world_pos;
varying float water_level;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	water_level = world_pos.y;
	float raise = lift * (COLOR.a < 0.5 ? 1.0 : 0.5);
	VERTEX.y += raise;
	world_pos.y += raise;
}

// A ring that opens now and then in its own square of the water: the slope it lays on the surface (x, z) and the
// crest itself (z component of the result).
vec3 ring(vec2 p, float side) {
	vec2 cell = floor(p / side);
	float pick = hash12(cell);
	vec2 centre = (cell + 0.32 + 0.36 * vec2(hash12(cell + 17.0), hash12(cell + 43.0))) * side;
	float t = fract(TIME / (5.0 + 5.0 * pick) + pick * 9.0);
	vec2 from = p - centre;
	float d = length(from);
	float radius = t * side * 0.31;
	float x = (d - radius) * 5.5;
	float shape = exp(-x * x) * (1.0 - t) * (1.0 - t) * step(0.45, hash12(cell + 5.0));
	return vec3(from / max(d, 0.001) * shape * -sign(x), shape);
}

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
	vec3 ray = world_pos - CAMERA_POSITION_WORLD;
	float dist = length(ray);
	ray /= max(dist, 0.001);

	float ground = water_level - 3.0;
	float slope = 0.3;
	if (max(abs(p.x), abs(p.y)) < shore_half) {
		vec2 g = textureLod(shore_tex, (p + shore_half + 0.5) / (shore_half * 2.0 + 1.0), 0.0).rg;
		ground = g.r;
		slope = max(g.g, 0.07);
	}
	float depth = water_level - ground;
	float broken = (vnoise(p * 0.55) - 0.5) * 0.05 + (vnoise(p * 1.9 + 41.0) - 0.5) * 0.03;
	float edge_depth = depth + sin(TIME * 0.7 + vnoise(p * 0.09) * 6.283) * 0.006 + broken * smoothstep(-0.05, 0.05, depth);
	float to_shore = max(edge_depth, 0.0) / slope;

	// Slow swells of the surface, the rings of what comes up, the rain.
	float far = smoothstep(25.0, 130.0, dist);
	vec2 q = p * 0.42 + TIME * vec2(0.05, 0.035);
	vec2 tilt = vec2(vnoise(q) - vnoise(q + vec2(0.9, 0.0)), vnoise(q + 31.0) - vnoise(q + vec2(31.0, 0.9)));
	q = p * 1.35 - TIME * vec2(0.09, -0.06);
	tilt += vec2(vnoise(q) - vnoise(q + vec2(0.8, 0.0)), vnoise(q + 57.0) - vnoise(q + vec2(57.0, 0.8))) * 0.45;
	tilt *= (0.11 + waves * 0.2 + weather_wind * 0.08) * (1.0 - 0.75 * far);
	float crest = 0.0;
	if (dist < 70.0 && depth > 0.18) {
		vec3 one = ring(p, 7.0);
		vec3 two = ring(p + vec2(3.1, 4.7), 11.0);
		float fade = 1.0 - smoothstep(40.0, 70.0, dist);
		tilt += (one.xy + two.xy) * 0.2 * fade;
		crest = (one.z + two.z) * fade;
	}
	if (dist < 30.0) {
		tilt += rain_rings(p) * 0.3;
	}
	vec3 wn = normalize(vec3(tilt.x, 1.0, tilt.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);

	if (!FRONT_FACING) {
		ALBEDO = vec3(0.0);
		EMISSION = under_color * (1.0 + 2.0 * length(wn.xz));
		ALPHA = 1.0;
	} else {
		float depth_here = texture(depth_tex, SCREEN_UV).r;
		vec3 view_pos = view_space(SCREEN_UV, depth_here, INV_PROJECTION_MATRIX);
		float thickness = max(-view_pos.z + VERTEX.z, 0.0);
		vec2 ruv = clamp(SCREEN_UV + NORMAL.xy * 0.035 * clamp(thickness * 0.6, 0.0, 1.0), vec2(0.002), vec2(0.998));
		if (view_space(ruv, texture(depth_tex, ruv).r, INV_PROJECTION_MATRIX).z > VERTEX.z) {
			ruv = SCREEN_UV;
		}
		vec3 scene = textureLod(screen_tex, ruv, 0.0).rgb;

		// Ankle deep the bed shows through, stained with peat; then it drops away into the dark.
		float toned = min(edge_depth + (vnoise(p * 0.7 + 13.0) - 0.5) * 0.09, thickness * 1.6 + 0.08);
		float deep = smoothstep(0.24, 0.34, toned);
		vec3 shoal = mix(scene, scene * 0.6 + peat_color * 0.45, smoothstep(0.02, 0.16, toned));
		vec3 murk = mix(vec3(0.011, 0.014, 0.012), shallow_color, 0.35);
		vec3 body = mix(shoal, mix(scene * 0.08 + murk, murk, smoothstep(0.45, 0.8, toned)), deep);

		// The sky in it: the rim of the sky, warm, where the eye skims the water, and the pale cold of the height where
		// it looks down; broad sheets of it, lighter and darker, lie still.
		float pale = dot(sky_color, vec3(0.2126, 0.7152, 0.0722));
		vec3 high = pale * vec3(0.76, 0.93, 0.98);
		vec3 back = reflect(ray, wn);
		vec3 mirror = mix(sky_color * vec3(1.0, 0.98, 0.95), high, smoothstep(0.02, 0.2, back.y));
		float sheets = vnoise(p * vec2(0.045, 0.06) + TIME * vec2(0.008, 0.005)) * 0.7 + vnoise(p * 0.16 - 7.0) * 0.3;
		mirror *= 0.55 + 0.9 * smoothstep(0.25, 0.75, sheets);
		float ndv = clamp(-ray.y, 0.0, 1.0);
		float mirrored = clamp(0.13 + 0.8 * pow(max(1.0 - ndv, 0.0), 3.0), 0.0, 0.8) * mix(0.3, 1.0, deep);
		body = mix(body, mirror, mirrored);
		body += mirror * crest * 0.55;

		// The seam where the shallows end, and the thin bright lip at the bank.
		float seam = (1.0 - smoothstep(0.012, 0.05, abs(toned - 0.27))) * (0.45 + 0.55 * vnoise(p * 1.1 + TIME * 0.12));
		body = mix(body, high * 1.15, seam * 0.42 * (1.0 - far));
		float lip = 1.0 - smoothstep(0.008, 0.035, edge_depth);
		body = mix(body, high * 0.9, lip * 0.35 * (1.0 - far));

		// Steam creeping low over the surface.
		float breath = vnoise(p * 0.11 + TIME * vec2(0.045, 0.018)) * 0.65 + vnoise(p * 0.37 - TIME * vec2(0.03, 0.06)) * 0.35;
		body = mix(body, high * 1.05, smoothstep(0.56, 0.86, breath) * 0.3 * deep * smoothstep(6.0, 22.0, dist));

		// Scum: skins of it along the banks, and here and there a raft adrift.
		float grain = vnoise(p * 2.6 + vnoise(p * 0.8) * 2.0);
		float patch_noise = vnoise(p * 0.42 + 3.0) * 0.65 + grain * 0.35;
		float near_bank = 1.0 - smoothstep(0.7, 3.2, to_shore);
		float raft = smoothstep(0.66, 0.76, vnoise(p * 0.085 + 19.0));
		float scum = smoothstep(0.52, 0.6, patch_noise) * max(near_bank, raft) * smoothstep(0.02, 0.1, edge_depth);
		scum *= 1.0 - smoothstep(60.0, 160.0, dist);
		float fleck = 0.72 + 0.56 * vnoise(p * 7.0);

		float alpha = smoothstep(0.0, max(0.04, fwidth(edge_depth) * 1.5), edge_depth);
		ALBEDO = scum_color * fleck * 0.6 * scum;
		EMISSION = mix(body, scum_color * fleck * 0.16, scum);
		ROUGHNESS = 1.0;
		ALPHA = alpha;
		float mist = low_mist_at(world_pos, CAMERA_POSITION_WORLD);
		ALBEDO *= 1.0 - mist;
		EMISSION = mix(EMISSION, low_mist.rgb, mist);
	}
}
