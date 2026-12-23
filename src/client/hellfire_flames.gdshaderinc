// The flames of the evacuation's fire (Hellfire): low-poly tongues standing on the land, a few to a clump, one
// MultiMesh instance a clump. The same vertices are used twice: for the flame, in flat bands of colour from the root
// to the tips, and (OUTLINE) for the dark line round it. Two kinds: the fires that stay where the front has passed,
// and (`moving`) the wall that runs with the front.

render_mode unshaded, depth_draw_always, shadows_disabled, fog_disabled, skip_vertex_transform;

#include "res://src/client/hellfire_front.gdshaderinc"
#include "res://src/client/hellfire_sky.gdshaderinc"

uniform bool moving = false;
// Clumps in one row of the wall, for their width.
uniform float ring_count = 320.0;
uniform vec3 flame_core : source_color = vec3(1.0, 0.56, 0.07);
uniform vec3 flame_edge : source_color = vec3(0.5, 0.045, 0.035);
uniform vec3 outline_color : source_color = vec3(0.1, 0.012, 0.02);

varying float up;
varying flat float seed;
varying float off;
varying vec2 way;

void vertex() {
	vec3 base;
	float width;
	float tall;
	float alive = 0.0;
	if (moving) {
		// INSTANCE_CUSTOM: the angle from the centre, the row (0 leads), a number of its own.
		seed = INSTANCE_CUSTOM.z;
		vec2 d = vec2(cos(INSTANCE_CUSTOM.x), sin(INSTANCE_CUSTOM.x));
		float run = reached() - INSTANCE_CUSTOM.y * 7.0 - 3.0 - seed * 5.0;
		// Where the ragged front is along this way: found by going towards it a few times.
		float r = max(run, 0.0);
		for (int i = 0; i < 3; i++) {
			vec2 at = center.xz + d * r;
			r = max(r + (run - arrival(d * r, ground_at(at) - center.y)) * 0.6, 0.0);
		}
		vec2 at = center.xz + d * r;
		base = vec3(at.x, ground_at(at) - 0.3, at.y);
		float spread = textureLod(noise_tex, vec2(INSTANCE_CUSTOM.x / TAU * 7.0, INSTANCE_CUSTOM.y * 0.31), 0.0).g;
		width = clamp(r * TAU / ring_count * 2.1, 3.6, 17.0) * (0.75 + 0.5 * fract(seed * 7.3));
		// The row that leads stands tallest, those behind it fill the gaps with lower tongues.
		tall = (8.5 - 2.4 * INSTANCE_CUSTOM.y) * (0.5 + 1.8 * spread * spread) * (1.0 + r * 0.0022);
		// Never squat: a low wide clump is a dome, not a flame.
		tall = max(tall, width * 0.85);
		// While the ring is small its clumps stand on one another: only some of them show.
		if (since > 0.0 && seed <= clamp(r * TAU / ring_count / 2.4, 0.3, 1.0)) {
			alive = smoothstep(5.0, 16.0, r) * (1.0 - smoothstep(360.0, 600.0, r)) * smoothstep(0.03, 0.3, since);
		}
	} else {
		// INSTANCE_CUSTOM: a number of its own, how much of it is left once it has burnt down and, for a late one, the
		// second after the shot it flares up at.
		seed = INSTANCE_CUSTOM.x;
		base = MODEL_MATRIX[3].xyz;
		width = length(MODEL_MATRIX[0].xyz);
		tall = length(MODEL_MATRIX[1].xyz);
		float there = arrival(base.xz - center.xz, base.y - center.y);
		if (since >= 0.0 && reached() > there && since > INSTANCE_CUSTOM.z) {
			float age = max(since - max(taken_at(there), INSTANCE_CUSTOM.z), 0.0);
			// It flares up as the front takes it, then settles, and many die down.
			// Later the whole land takes hold and burns harder than ever.
			alive = smoothstep(0.0, 0.22, age) * (1.0 + 1.1 * exp(-age * 2.0))
					* mix(1.0, INSTANCE_CUSTOM.y, smoothstep(1.2, 6.0, age)) * (1.0 + 1.3 * surge());
		}
	}
	// Nothing tall right in one's face: the wider the clump, the further off it gives way, and further still below an
	// eye that looks down on it, where its tongues would stand out of the picture's edge as great shards.
	float lift = clamp(CAMERA_POSITION_WORLD.y - base.y - 12.0, 0.0, 80.0);
	float near = length(vec2(distance(base.xz, CAMERA_POSITION_WORLD.xz),
			max(CAMERA_POSITION_WORLD.y - base.y - tall * 1.5, 0.0)));
	alive *= smoothstep(width * 0.7 + 2.0 + lift * 0.6, width * 1.5 + 9.0 + lift * 1.1, near);

	float phase = UV2.x * TAU + seed * 37.0;
	up = UV.y;
	vec3 v = VERTEX;
	// The tongues stretch and shrink, swell and lick upwards, and lean with the wind.
	float lick = 1.0 + 0.24 * sin(TIME * (6.0 + 3.0 * fract(seed * 7.0)) + phase) + 0.13 * sin(TIME * 11.7 + phase * 2.3);
	v.y *= mix(1.0, lick, up);
	v.xz *= 1.0 + 0.5 * sin(up * 8.0 - TIME * 9.0 + phase) * up * (1.0 - up);
	// An S that climbs: the tongue curls one way and then the other.
	v.xz += vec2(sin(up * 5.6 - TIME * 6.3 + phase), cos(up * 4.4 - TIME * 5.1 + phase * 1.7)) * 0.3 * up * (1.0 - 0.25 * up);
	float turn = seed * 40.0;
	mat2 spin = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
	v.xz = spin * v.xz;
	vec3 normal = NORMAL;
	normal.xz = spin * normal.xz;
	// A young or fading one is small all over; a great one grows taller more than wider.
	float shrink = alive < 1.0 ? max(alive, 0.0) : min(sqrt(alive), 1.35);
	float high = tall * min(alive, 1.9);
	vec3 world = base + v * vec3(width * shrink, high, width * shrink);
	world.xz += WIND * up * up * high * 0.11;
	normal = normalize(normal / vec3(width, tall, width));

	off = distance(world, CAMERA_POSITION_WORLD);
	way = (world - CAMERA_POSITION_WORLD).xz;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * normal);
#ifdef OUTLINE
	vec2 dir = NORMAL.xy;
	float len = length(dir);
	float pixels = mix(3.0, 0.9, smoothstep(10.0, 100.0, off)) * min(alive * 4.0, 1.0);
	VERTEX.xy += (len > 1.0e-4 ? dir / len : vec2(0.0)) * pixels * -VERTEX.z * 2.0
			/ (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
#endif
}

void fragment() {
	float haze = haze_share(off);
#ifdef OUTLINE
	ALBEDO = mix(outline_color, horizon_glow(way), haze);
	// No line round the foot.
	ALPHA = smoothstep(0.16, 0.4, up);
#else
	// How near the side of the tongue, as seen: from left to right only, so that from above it looks the same.
	float side = abs(normalize(NORMAL).x);
	// Flat bands: a bright heart low in the middle, the body of the flame, dark red rims and tips.
	float band = up * 1.05 + side * side * 0.45 + 0.09 * sin(up * 15.0 - TIME * 10.0 + seed * 31.0 + side * 4.0);
	float soft = fwidth(band) * 0.8 + 0.004;
	vec3 col = flame_core * 1.35;
	col = mix(col, flame_color * 1.3, smoothstep(0.44 - soft, 0.44 + soft, band));
	col = mix(col, flame_edge * 1.15, smoothstep(0.86 - soft, 0.86 + soft, band));
	// The foot is the colour of the ground's glow and melts into it.
	col = mix(flame_color, col, smoothstep(0.02, 0.26, up));
	ALBEDO = mix(col, horizon_glow(way), haze);
	ALPHA = smoothstep(0.0, 0.22, up);
#endif
}
