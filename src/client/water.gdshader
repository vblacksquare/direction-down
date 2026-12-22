shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert, specular_schlick_ggx;
// The water of the level: one material for every pond and the river. A murky, bleak surface:
//  * waves: two scrolling normal maps (broad swell and fine ripples) or, without textures, sine waves; on a
//    river they run with the current (vertex colour: flow direction and speed), blended between two phases so
//    the scroll never stretches the texture;
//  * refraction: the bed is read from the screen, bent by the waves (not where something in front of the water
//    would be picked up), and tinted by how much water the view ray crosses (absorption per colour channel);
//  * the sky shows in it as a fresnel reflection, a dark mirror at a low angle;
//  * foam on the shore (from the depth buffer) and on fast water, from a foam mask or stripes;
//  * from below (the camera under water, see UnderwaterView) it is a rippling mirror of the murk, and the world above
//    shows through it, bent, the steeper one looks up.

uniform vec3 shallow_color : source_color = vec3(0.11, 0.16, 0.15);
uniform vec3 deep_color : source_color = vec3(0.02, 0.035, 0.05);
uniform vec3 sky_color : source_color = vec3(0.45, 0.52, 0.6);
// The murk mirrored in the surface from below; LevelAtmosphere's water_color.
uniform vec3 under_color : source_color = vec3(0.16, 0.3, 0.34);
uniform vec3 foam_color : source_color = vec3(0.55, 0.6, 0.62);
// Absorption per metre of water for red, green, blue: the red goes first, the water turns murky green-grey.
uniform vec3 absorb = vec3(0.7, 0.32, 0.22);
uniform float wave_strength = 0.35;
uniform float refract_strength = 0.04;
uniform float foam_width = 0.55;
// How fast the current runs on a river (m/s) and the slow drift of still water (m/s).
uniform float river_speed = 1.3;
uniform vec2 drift = vec2(0.12, 0.07);
uniform bool use_maps = false;
uniform bool use_foam_map = false;
uniform float tile_large = 24.0;
uniform float tile_small = 5.0;
uniform float tile_foam = 6.0;
uniform float flip_green = -1.0;
uniform sampler2D tex_normal_large : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_normal_small : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_foam : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

varying vec3 world_pos;
varying vec3 flow_info;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	flow_info = COLOR.rgb;
}

// Cheap sine waves for water without textures.
vec3 wave_normal(vec2 p, float t) {
	vec2 g = vec2(0.0);
	g += vec2(cos(p.x * 0.9 + t * 1.3), cos(p.y * 0.7 - t * 1.1)) * 0.5;
	g += vec2(cos((p.x + p.y) * 1.7 - t * 1.9), cos((p.x - p.y) * 1.3 + t * 1.6)) * 0.25;
	g += vec2(cos(p.x * 3.1 + p.y * 2.3 + t * 2.7), cos(p.y * 3.7 - p.x * 1.9 - t * 2.3)) * 0.12;
	return normalize(vec3(-g.x * wave_strength, 1.0, -g.y * wave_strength));
}

// Scrolling normal maps on the current, two phases a half cycle apart cross-faded (one function per map:
// samplers are not passed around).
vec2 flowing_large(vec2 p, vec2 vel, float cycle) {
	float t = TIME / cycle;
	float p0 = fract(t);
	float p1 = fract(t + 0.5);
	float w0 = 1.0 - abs(2.0 * p0 - 1.0);
	float w1 = 1.0 - abs(2.0 * p1 - 1.0);
	vec2 n0 = texture(tex_normal_large, (p - vel * cycle * p0) / tile_large).rg * 2.0 - 1.0;
	vec2 n1 = texture(tex_normal_large, (p - vel * cycle * p1) / tile_large + vec2(0.31, 0.57)).rg * 2.0 - 1.0;
	return n0 * w0 + n1 * w1;
}

vec2 flowing_small(vec2 p, vec2 vel, float cycle) {
	float t = TIME / cycle;
	float p0 = fract(t);
	float p1 = fract(t + 0.5);
	float w0 = 1.0 - abs(2.0 * p0 - 1.0);
	float w1 = 1.0 - abs(2.0 * p1 - 1.0);
	vec2 n0 = texture(tex_normal_small, (p - vel * cycle * p0) / tile_small).rg * 2.0 - 1.0;
	vec2 n1 = texture(tex_normal_small, (p - vel * cycle * p1) / tile_small + vec2(0.31, 0.57)).rg * 2.0 - 1.0;
	return n0 * w0 + n1 * w1;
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
	vec2 flow = flow_info.rg * 2.0 - 1.0;
	float speed = flow_info.b;
	vec2 vel = flow * river_speed * speed + drift;

	vec3 wn;
	if (use_maps) {
		vec2 tl = flowing_large(world_pos.xz, vel * 0.6, 7.0);
		vec2 ts = flowing_small(world_pos.xz, vel, 3.0);
		vec2 t = tl * 0.7 + ts * 1.0;
		wn = normalize(vec3(t.x * wave_strength * 1.6, 1.0, flip_green * t.y * wave_strength * 1.6));
	} else {
		wn = wave_normal(world_pos.xz - vel * TIME, TIME);
	}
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
		float depth = texture(depth_tex, SCREEN_UV).r;
		vec3 view_pos = view_space(SCREEN_UV, depth, INV_PROJECTION_MATRIX);
		float thickness = max(-view_pos.z + VERTEX.z, 0.0);

		// Refraction: bend where the bed is read, but never to something standing in front of the water.
		vec2 ruv = SCREEN_UV + NORMAL.xy * refract_strength * clamp(thickness * 0.6, 0.0, 1.0);
		ruv = clamp(ruv, vec2(0.002), vec2(0.998));
		float depth2 = texture(depth_tex, ruv).r;
		vec3 view_pos2 = view_space(ruv, depth2, INV_PROJECTION_MATRIX);
		if (view_pos2.z > VERTEX.z) {
			ruv = SCREEN_UV;
		}
		vec3 scene = textureLod(screen_tex, ruv, 0.0).rgb;
		vec3 body = mix(shallow_color, deep_color, 1.0 - exp(-thickness * 0.7));
		vec3 trans = exp(-absorb * thickness);
		vec3 under = mix(body, scene, trans);

		// Foam at the shore, and a little on fast water.
		float edge = 1.0 - smoothstep(0.0, foam_width, thickness);
		float mask;
		if (use_foam_map) {
			float f0 = texture(tex_foam, (world_pos.xz - vel * 0.8) / tile_foam).r;
			float f1 = texture(tex_foam, (world_pos.xz * 1.7 - vel * 1.3) / tile_foam + vec2(0.4, 0.2)).r;
			mask = smoothstep(0.3, 0.75, f0 * f1 * 1.8);
		} else {
			mask = 0.6 + 0.4 * sin(world_pos.x * 5.0 + world_pos.z * 4.0 + TIME * 2.0 + thickness * 14.0);
		}
		float foam = clamp(edge * (0.35 + 0.8 * mask) + speed * 0.25 * mask, 0.0, 1.0);

		float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		ALBEDO = foam_color * foam;
		EMISSION = under * (1.0 - foam) * (1.0 - fresnel * 0.5) + sky_color * fresnel * 0.4;
		ALPHA = clamp(max(smoothstep(0.0, 0.15, thickness), foam), 0.0, 1.0);
		ROUGHNESS = mix(0.04, 0.5, foam);
		METALLIC = 0.0;
		SPECULAR = 0.6;
	}
}
