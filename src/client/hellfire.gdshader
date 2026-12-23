shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The burnt land and the smoky sky of the evacuation's fire (Hellfire): one quad over the whole screen, one look at
// every pixel. Where the front has passed, the ground is charred and glows in its cracks; the front itself is a
// burning edge as on paper; past the map's end the land goes on to the horizon, under a sky full of smoke. The flames
// and the smoke that stand on it are meshes of their own (hellfire_flames, hellfire_smoke).

#include "res://src/client/hellfire_front.gdshaderinc"
#include "res://src/client/hellfire_sky.gdshaderinc"

uniform sampler2D crack_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
// Where the standing fires light the ground (Hellfire): a square of `glow_half` metres each way from the centre.
uniform sampler2D glow_tex : repeat_disable, filter_linear;
uniform float glow_half = 600.0;
// The height the land past the generated world is drawn at.
uniform float plain_height = 0.0;
// How strong the shot's beam is, 0 to 1 (OrbitalSight.shot_share).
uniform float shot = 0.0;

uniform vec3 char_color : source_color = vec3(0.165, 0.125, 0.135);
uniform vec3 ash_color : source_color = vec3(0.39, 0.31, 0.31);
uniform vec3 ember_color : source_color = vec3(1.0, 0.55, 0.16);
uniform vec3 ember_deep : source_color = vec3(0.56, 0.09, 0.02);
uniform vec3 flame_core : source_color = vec3(1.0, 0.56, 0.07);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

// 0 below `edge`, 1 above it, over one pixel's worth of `soft`.
float crisp(float edge, float value, float soft) {
	return smoothstep(edge - soft, edge + soft, value);
}

// A number of 0 to 1 for the cell of the ground `at` lies in.
float cell_number(vec2 at) {
	return fract(sin(dot(floor(at), vec2(12.9898, 78.233))) * 43758.5453);
}

// The land at p with the normal n, `far` metres from the eye, `inside` metres behind the front: baked earth broken
// into plates, glowing in the cracks between them while it is hot.
vec3 land(vec3 p, vec3 n, float far, float inside, float pixel) {
	vec2 q = p.xz - center.xz;
	float detail = 1.0 - smoothstep(120.0, 340.0, far);
	// Only what lies in the ground is drawn on as the ground: walls are drawn on from the side.
	vec2 at = abs(n.y) < 0.55 ? vec2(p.x + p.z, p.y * 1.4) : p.xz;
	vec4 patches = textureLod(noise_tex, at / 71.0 + 0.37, clamp(log2(far * pixel / 0.14), 0.0, 6.0));
	float burning_for = max(inside, 0.0) / speed;

	// Plates of two sizes, the lines of both bent so that none runs straight.
	vec2 bend = (textureLod(noise_tex, at / 23.0, 0.0).ra - 0.5) * 5.0;
	float wide_lod = clamp(log2(far * pixel / (41.0 / 512.0)), 0.0, 9.0);
	float small_lod = clamp(log2(far * pixel / (12.0 / 512.0)), 0.0, 9.0);
	vec4 slab = textureLod(crack_tex, (at + bend) / 41.0, wide_lod);
	vec4 small = textureLod(crack_tex, (at + bend * 0.5) / 12.0 + 0.4, small_lod);

	// Charred plates, each a shade of its own, with drifts of pale ash lying over some.
	vec3 col = char_color * mix(0.95, 0.6 + 0.8 * small.b, detail);
	float ash = crisp(0.6, patches.g * 0.55 + patches.a * 0.3 + small.b * 0.15 * detail, 0.012);
	col = mix(col, ash_color * (0.55 + 0.2 * small.b), ash * (0.32 + 0.3 * detail));
	float facing = clamp(dot(n, normalize(vec3(0.35, 0.8, 0.5))), 0.0, 1.0);
	col *= 0.45 + 0.85 * facing;

	// Where the ground is still hot: everywhere at first, then in wide stretches.
	float hot = smoothstep(0.45, 0.72, textureLod(noise_tex, q / 130.0 + 0.81, 0.0).g);
	hot = max(hot * (0.6 + 0.4 * exp(-burning_for * 0.25)), exp(-burning_for * 1.3));
	// Later the cracks open again everywhere.
	hot = mix(hot, max(hot, 0.62 + 0.38 * smoothstep(0.35, 0.65, patches.r)), surge());
	col += ember_deep * hot * hot * (0.14 + 0.22 * surge());

	// Dark seams between the small plates, deep cracks between the wide ones; hot, both glow.
	float seam = crisp(0.56, small.g, 0.05 + small_lod * 0.03) * detail;
	col = mix(col, char_color * 0.18, seam);
	float breathe = 0.82 + 0.18 * sin(TIME * 1.3 + patches.r * 40.0);
	float soft = 0.025 + wide_lod * 0.03;
	float crack = crisp(0.8 - hot * 0.07, slab.r, soft) * detail;
	float halo = smoothstep(0.42, 0.85, slab.r) * detail;
	vec3 glowing = mix(ember_deep * 1.2, ember_color * 2.8, smoothstep(0.3, 1.0, hot)) * breathe;
	col += ember_deep * halo * (0.12 + 0.5 * hot * hot);
	// The deep ones never quite go out.
	col = mix(col, glowing, crack * (0.55 + 0.45 * smoothstep(0.02, 0.4, hot)));
	col = mix(col, glowing * 0.8, seam * smoothstep(0.55, 0.9, hot));
	col = mix(col, ember_deep * 0.8, hot * (1.0 - detail) * crisp(0.53, patches.g, 0.04));
	// Embers lying about, each winking on its own.
	vec2 cell = at * 8.0;
	float number = cell_number(cell);
	float fleck = step(0.965, number) * (1.0 - smoothstep(0.16, 0.34, length(fract(cell) - 0.5)))
			* (1.0 - smoothstep(18.0, 40.0, far));
	col = mix(col, ember_color * 2.4, fleck * smoothstep(0.1, 0.6, hot) * (0.55 + 0.45 * sin(TIME * 3.1 + number * 90.0)));

	// The standing fires throw their light on the ground about them.
	float lit = textureLod(glow_tex, q / (glow_half * 2.0) + 0.5, 0.0).r;
	float flicker = 0.86 + 0.14 * sin(TIME * 7.0 + patches.r * 40.0);
	col += flame_color * lit * (0.3 + 0.45 * lit) * flicker * (0.4 + 0.9 * facing) * (1.0 + 1.4 * surge());
	return col;
}

void fragment() {
	if (since < 0.0) {
		discard;
	}
	float depth = texture(depth_tex, SCREEN_UV).r;
	// The OpenGL renderer's depth buffer runs from -1 to 1 with the far end at 1; the others' from 1 to 0 at the far end.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
	bool sky = depth >= 0.99999;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
	bool sky = depth <= 0.000001;
#endif
	vec4 seen = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	vec3 to_seen = mat3(INV_VIEW_MATRIX) * (seen.xyz / seen.w);
	float far = length(to_seen);
	vec3 dir = to_seen / max(far, 0.001);
	vec3 eye = CAMERA_POSITION_WORLD;
	// The metres one pixel covers for every metre of distance.
	float pixel = 2.0 / (max(abs(PROJECTION_MATRIX[1][1]), 0.05) * VIEWPORT_SIZE.y);

	float run = reached();
	// How far the sky and the light have turned.
	float turned = smoothstep(0.0, 1.6, since);
	float flash = exp(-since * 3.5);

	vec3 s = eye + to_seen;
	vec3 n = vec3(0.0, 1.0, 0.0);
	bool plain = false;
	if (sky) {
		// Below the horizon and past the world's end the land goes on.
		float drop = eye.y - plain_height;
		if (dir.y < -0.0005 && drop > 0.0) {
			far = drop / -dir.y;
			s = eye + dir * far;
			plain = true;
		}
	} else {
		n = cross(dFdy(s), dFdx(s));
		n /= max(length(n), 1.0e-6);
		if (dot(n, dir) > 0.0) {
			n = -n;
		}
	}

	vec3 col = vec3(0.0);
	float alpha = 0.0;
	if (sky && !plain) {
		col = hell_sky(dir, TIME) + horizon_color * flash * 0.8 * (1.0 - smoothstep(0.0, 0.5, dir.y));
		alpha = turned;
	} else {
		vec2 q = s.xz - center.xz;
		float dist = length(q);
		// A ragged edge, in two sizes of tooth.
		float teeth = textureLod(noise_tex, s.xz / 37.0, 0.0).g - 0.5;
		float nicks = textureLod(noise_tex, s.xz / 9.0 + 0.5, 0.0).r - 0.5;
		float inside = run - arrival(q, ground_at(s.xz) - center.y) + teeth * 5.0 + nicks * 2.5 * (1.0 - smoothstep(80.0, 200.0, far));
		// The width of the burning edge: never thinner than a few pixels.
		float wide = max(1.3, far * pixel * 3.0);

		float burnt = crisp(0.0, inside, wide * 0.15);
		if (burnt > 0.0) {
			col = land(s, n, far, inside, pixel) * burnt;
			alpha = burnt;
			// The wall of flame lights the ground it stands on.
			col += flame_color * exp(-abs(inside - 9.0) / 9.0) * 0.55 * (1.0 - smoothstep(360.0, 600.0, dist))
					* smoothstep(0.05, 0.4, since) * burnt;
			// White-hot at the very edge, then orange, then deep red, then char: flat bands, as a sheet of paper burns.
			float edge_on = (1.0 - smoothstep(2.6, 4.4, since)) * burnt;
			col = mix(col, ember_deep * 1.5, (1.0 - crisp(wide * 7.0, inside, wide * 0.3)) * edge_on);
			col = mix(col, ember_color * 1.7, (1.0 - crisp(wide * 3.2, inside, wide * 0.25)) * edge_on);
			col = mix(col, flame_core * 3.4, (1.0 - crisp(wide * 1.1, inside, wide * 0.2)) * edge_on);
		}
		// Ahead of the front the ground darkens and takes the fire's light.
		float ahead = smoothstep(-45.0, 0.0, inside) * (1.0 - burnt);
		col += (char_color * 0.5 + horizon_color * 0.35 * ahead * ahead) * ahead * 0.72;
		alpha += ahead * 0.72;
		// What has not burnt yet dims under the smoke.
		float rest = (1.0 - alpha) * turned * 0.32;
		col += vec3(0.02, 0.008, 0.014) * rest;
		alpha += rest;
		// The blow of the shot runs out ahead of the fire: a thin bright ring on the ground.
		float blow = 540.0 * (1.0 - exp(-since / 1.3)) + 30.0 * since;
		float off_ring = (dist - blow) / (2.5 + blow * 0.018);
		float ring = exp(-off_ring * off_ring) * (1.0 - smoothstep(0.5, 1.6, since));
		col += vec3(0.75, 0.55, 0.42) * ring * 0.8;
		alpha = clamp(alpha + ring * 0.45, 0.0, 1.0);
		// The flash of the shot itself.
		col += flame_color * flash * (0.12 + 0.5 * clamp(n.y, 0.0, 1.0)) * exp(-dist / 260.0);
		alpha = clamp(alpha + flash * 0.25 * exp(-dist / 260.0), 0.0, 1.0);

		// The smoke in the air takes the far land: at the end it is the sky's own colour. What stands far beyond the
		// map stays a shade of its own, a shape against the glow.
		float haze = (plain ? haze_share(far) : min(haze_share(far), 0.8)) * turned;
		col = col * (1.0 - haze) + horizon_glow(dir.xz) * haze;
		alpha = alpha * (1.0 - haze) + haze;
		// Far off, on the open land, it is seen to smoulder in thin ragged lines.
		if (far > 300.0 && inside > 0.0 && (plain || n.y > 0.8)) {
			float ridge = textureLod(noise_tex, s.xz / 420.0 + 0.6, clamp(log2(far * pixel / 0.82), 0.0, 4.0)).b;
			float fires = crisp(0.9 - 0.08 * surge(), ridge, 0.012 + far * 0.000008) * smoothstep(300.0, 520.0, far)
					* crisp(0.55, textureLod(noise_tex, s.xz / 130.0, 0.0).g, 0.08);
			fires *= (1.0 - smoothstep(900.0, 2200.0, far)) * turned;
			col = mix(col, mix(ember_color, ember_deep * 1.5, 0.4 + 0.6 * haze), fires * 0.85);
			alpha = mix(alpha, 1.0, fires * 0.85);
		}
		// The ground about the shot's foot is white with its light, fading out into orange over what lies on it.
		if (shot > 0.0 && !plain) {
			col += flame_color * exp(-dist / 13.0) * shot * (0.4 + 0.8 * clamp(n.y, 0.0, 1.0));
			alpha = max(alpha, 0.05);
			float core = exp(-dist * dist / 80.0) * shot;
			col = mix(col, vec3(2.6, 1.9, 1.3), core);
			alpha = mix(alpha, 1.0, core);
		}
		if (plain) {
			// The land past the world's end has no sky to show through it.
			col = col + hell_sky(vec3(dir.x, max(dir.y, 0.0), dir.z), TIME) * (1.0 - alpha) * turned;
			alpha = alpha + (1.0 - alpha) * turned;
		}
	}
	// Dithered, so that the slow gradients make no bands.
	float jitter = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	col += col * (jitter - 0.5) * 0.03;
	ALBEDO = max(col, vec3(0.0)) / max(alpha, 0.001);
	ALPHA = clamp(alpha, 0.0, 1.0);
}
