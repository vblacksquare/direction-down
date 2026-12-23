shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;
// The smoke and dust of the evacuation's fire (Hellfire): soft translucent puffs that face the eye, one MultiMesh
// instance each. Three kinds (`kind`): at the foot of the shot's beam they slide down it and roll out over the ground,
// so that the beam goes into the ground through a haze; in the ring of dust they run out from the shot with its blow; in
// the columns they rise from their fires, spread and dissolve into the sky. No hard edge and no flat tone anywhere: a
// puff with either reads as a rock.

#include "res://src/client/hellfire_front.gdshaderinc"
#include "res://src/client/hellfire_sky.gdshaderinc"

const int FOOT = 0;
const int RING = 1;
const int COLUMN = 2;

uniform int kind = 0;
uniform vec3 dust_color : source_color = vec3(0.55, 0.4, 0.34);
uniform vec3 ember_color : source_color = vec3(1.0, 0.55, 0.16);
uniform vec3 ember_deep : source_color = vec3(0.56, 0.09, 0.02);
// How strong the shot's beam is, 0 to 1 (OrbitalSight.shot_share).
uniform float shot = 0.0;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

// Seconds a puff takes down the beam and out, and the second after the shot the last one sets off.
const float FOOT_TIME = 2.0;
const float FOOT_LAST = 3.0;
// How fast a column's smoke climbs, m/s.
const float RISE = 15.0;

// Where on the puff, -1 to 1 both ways, up being up.
varying vec2 on_puff;
varying flat float seed;
// How much of it is seen, how hot the light on its underside is and how thick it is.
varying flat float shown;
varying flat float heat;
varying flat float thick;
// How wide it is, metres: it fades into what it cuts over a part of that.
varying flat float wide;
varying float off;
varying vec2 way;

void vertex() {
	vec3 at = vec3(0.0);
	float radius = 0.0;
	// Height over width, as seen from the side.
	float squash = 1.0;
	// Nearer than this many radii it would fill the picture.
	vec2 room = vec2(1.2, 3.4);
	shown = 0.0;
	heat = 0.0;
	thick = 0.0;
	if (kind == RING) {
		// INSTANCE_CUSTOM: the angle from the shot, a number of its own.
		seed = INSTANCE_CUSTOM.y;
		vec2 away = vec2(cos(INSTANCE_CUSTOM.x), sin(INSTANCE_CUSTOM.x));
		float run = 540.0 * (1.0 - exp(-max(since, 0.0) / 1.3)) + 30.0 * since;
		float lobe = textureLod(noise_tex, away * 0.8 + 0.21, 0.0).r;
		float r = run * (0.95 + 0.1 * lobe) - seed * min(run * 0.2, 30.0);
		vec2 xz = center.xz + away * r;
		radius = (4.0 + r * 0.06) * (0.7 + 0.6 * fract(seed * 11.0));
		squash = 0.34;
		// It thins as it spreads.
		shown = smoothstep(0.02, 0.15, since) * (1.0 - smoothstep(0.5 + seed * 0.5, 1.6 + seed * 0.8, since));
		thick = 0.36 / (1.0 + r / 260.0);
		heat = 0.75 * (1.0 - smoothstep(0.2, 1.6, since));
		at = vec3(xz.x, ground_at(xz) + radius * 0.2 + since * 1.5 * seed, xz.y);
	} else if (kind == COLUMN) {
		// INSTANCE_CUSTOM: its turn in the column (0 to 1), how high the column goes, how thick its foot is and the
		// second after the shot it starts.
		seed = fract(INSTANCE_CUSTOM.x * 13.0 + INSTANCE_CUSTOM.w * 7.0);
		vec3 base = MODEL_MATRIX[3].xyz;
		float top = INSTANCE_CUSTOM.y;
		float age = since - INSTANCE_CUSTOM.w;
		float along = fract(INSTANCE_CUSTOM.x + max(age, 0.0) * RISE / top);
		// None where the column has not climbed to yet.
		if (age > 0.0 && along * top <= age * RISE * 2.4 + 6.0) {
			radius = INSTANCE_CUSTOM.z * (0.9 + 3.0 * along) * (0.85 + 0.3 * fract(seed * 5.3));
		}
		float height = along * top;
		at = base + vec3(0.0, height + radius * 0.25, 0.0);
		at.xz += WIND * along * along * top * 0.3
				+ vec2(sin(seed * 23.0 + TIME * 0.31), cos(seed * 41.0 + TIME * 0.27)) * INSTANCE_CUSTOM.z
				* (0.15 + along);
		// Joined to the ground at its fire, dissolving into the sky above.
		shown = smoothstep(0.0, 0.02, along) * (1.0 - smoothstep(0.2, 0.95, along)) * smoothstep(0.0, 0.7, age);
		thick = 0.7;
		heat = 1.0 - smoothstep(0.0, 0.22, along);
		room = vec2(4.0, 9.0);
	} else {
		// INSTANCE_CUSTOM: its way out from the beam, its turn (0 to 1) and a number of its own.
		seed = INSTANCE_CUSTOM.z;
		vec2 away = vec2(cos(INSTANCE_CUSTOM.x), sin(INSTANCE_CUSTOM.x));
		float gone = fract(INSTANCE_CUSTOM.y + since / FOOT_TIME);
		float grown = smoothstep(0.0, 1.3, since);
		float out_share = 1.0 - (1.0 - gone) * (1.0 - gone);
		// Some set off high up the beam and are seen to creep all the way down it.
		float drop = (1.0 - gone) * (1.0 - gone);
		float high = 5.0 + 25.0 * seed * seed * seed;
		// Most stay banked up against the beam, a few roll far.
		float reach = 10.0 + 26.0 * fract(seed * 7.31) * fract(seed * 7.31);
		vec2 xz = center.xz + away * (4.0 + reach * out_share * grown);
		if (since > 0.0 && since - gone * FOOT_TIME < FOOT_LAST) {
			radius = (4.0 + 4.0 * fract(seed * 3.7)) * (0.65 + 0.9 * gone) * (0.45 + 0.55 * grown);
		}
		squash = mix(0.85, 0.5, out_share);
		float ground = mix(center.y, ground_at(xz), out_share);
		at = vec3(xz.x, ground + drop * high * grown + radius * squash * 0.4, xz.y);
		// Faint high up, thickest where it lies.
		shown = smoothstep(0.0, 0.25, gone) * (1.0 - smoothstep(0.5, 1.0, gone)) * smoothstep(0.0, 1.0, since)
				* (1.0 - 0.7 * smoothstep(4.0, 24.0, at.y - ground));
		thick = 0.62;
		heat = shot * (1.0 - smoothstep(0.0, 0.8, gone));
	}
	// What lies behind the beam, as it is seen, would be painted over it: it is left out there. At the foot, only what
	// is up off the ground: the beam goes into the smoke that lies about it.
	if (kind != COLUMN) {
		vec2 look = normalize(center.xz - CAMERA_POSITION_WORLD.xz + vec2(1.0e-4));
		vec2 from_beam = at.xz - center.xz;
		float behind = smoothstep(-1.0, 4.0, dot(from_beam, look));
		float across = abs(look.x * from_beam.y - look.y * from_beam.x) - radius;
		float hides = kind == RING ? 0.8 : 0.75 * smoothstep(1.0, 7.0, at.y - center.y);
		shown *= 1.0 - hides * behind * (1.0 - smoothstep(3.0, 9.0, across + (kind == RING ? 0.0 : radius)));
	}
	shown *= smoothstep(radius * room.x + 4.0, radius * room.y + 8.0, distance(at, CAMERA_POSITION_WORLD));
	wide = radius;
	on_puff = VERTEX.xy;
	// Seen from above a low puff is round.
	squash = mix(squash, 1.0, abs(normalize(at - CAMERA_POSITION_WORLD).y));
	vec3 world = at + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y * squash)
			* radius * step(0.001, shown);
	off = distance(world, CAMERA_POSITION_WORLD);
	way = (world - CAMERA_POSITION_WORLD).xz;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
}

void fragment() {
	// Wisps that drift over the puff and fray its rim.
	float turn = seed * 40.0;
	vec2 p = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * on_puff;
	float broad = texture(noise_tex, p * 0.3 + seed * vec2(7.1, 3.3) + vec2(0.0, TIME * 0.02)).r;
	float fine = texture(noise_tex, on_puff * 0.28 + seed * vec2(1.7, 9.2) + vec2(0.0, -TIME * 0.06)).g;
	float r = length(on_puff);
	float body = (1.0 - smoothstep(0.0, 1.0, r + (broad - 0.5) * 0.9 + (fine - 0.5) * 0.18))
			* (1.0 - smoothstep(0.7, 1.0, r));
	// No hard line where it lies in the ground.
	float depth = texture(depth_tex, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 seen = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, depth) * 2.0 - 1.0, 1.0);
#else
	vec4 seen = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
#endif
	body *= smoothstep(0.0, wide * 0.45 + 1.0, VERTEX.z - seen.z / seen.w);
	// Lit from below by the fires, in slow gradients.
	float below = clamp(0.5 - on_puff.y * 0.75 + (fine - 0.5) * 0.35, 0.0, 1.0);
	vec3 col;
	if (kind == COLUMN) {
		col = mix(smoke_color * 0.8, mix(smoke_color, horizon_color, 0.5), below * 0.8 + (broad - 0.5) * 0.3);
		col = mix(col, mix(ember_deep, ember_color, heat * below * 0.5), heat * (0.35 + 0.6 * below));
		col = mix(col, horizon_glow(way) * 0.6, haze_share(off) * 0.5);
	} else {
		col = mix(smoke_color, dust_color, kind == RING ? 0.5 : 0.45) * (0.85 + 0.3 * broad);
		col = mix(col, horizon_color, 0.25);
		col = mix(col, vec3(1.0, 0.45, 0.16), below * below * (0.2 + 0.55 * heat));
		col += vec3(0.5, 0.28, 0.16) * heat * heat * below * (1.0 - smoothstep(0.0, 0.9, r));
		col = mix(col, horizon_glow(way), haze_share(off) * 0.62);
	}
	ALBEDO = col;
	ALPHA = clamp(body * shown * thick * 1.5, 0.0, 0.9);
}
