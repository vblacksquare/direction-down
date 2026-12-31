shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;
// Thin dust that streams along the decks towards the hole (threshold_debris.gd): short streaks of it round the eye, and
// with `puffs` faint soft veils that crawl low over the floor. It wraps round the eye, so it is everywhere and costs
// little. It glows where it is seen against the hole.

uniform bool puffs = false;
uniform float clock = 0.0;
uniform float dusk = 0.0;
uniform float boost = 0.0;
uniform float calm = 0.0;
uniform vec3 hole_dir = vec3(0.0, 0.28, -0.96);
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

varying float fade;
varying vec3 tint;
varying float seed;

void vertex() {
	vec4 own = INSTANCE_CUSTOM;
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 box = puffs ? vec3(90.0, 0.0, 90.0) : vec3(46.0, 0.0, 46.0);
	float speed = puffs ? mix(0.7, 1.6, own.w) : mix(1.4, 3.8, own.w);
	vec2 at = own.xz * box.xz + vec2(sin(clock * 0.13 + own.y * 40.0) * 1.3, -clock * speed);
	at = mod(at - eye.xz + box.xz * 0.5, box.xz) - box.xz * 0.5;
	// Over the decks, denser low.
	float high = puffs ? 0.3 + own.y * 0.9 : 0.12 + own.y * own.y * 6.5 + sin(clock * 0.4 + own.x * 30.0) * 0.12;
	vec3 middle = vec3(eye.x + at.x, high, eye.z + at.y);
	vec3 to = middle - eye;
	float dist = length(to);
	vec3 ray = to / max(dist, 0.001);
	vec3 long_way = vec3(0.0, 0.0, -1.0);
	vec3 side = normalize(cross(long_way, ray) + vec3(0.0, 0.0001, 0.0));
	vec3 world;
	if (puffs) {
		vec3 right = normalize(cross(ray, vec3(0.0, 1.0, 0.0)));
		vec3 up = cross(right, ray);
		float wide = mix(2.0, 4.5, own.w);
		world = middle + right * VERTEX.x * wide + up * VERTEX.y * wide * 0.32;
	} else {
		// Drawn into long streaks as the hole pulls.
		world = middle + long_way * VERTEX.y * mix(0.04, 0.14, own.w) * (1.0 + 6.0 * boost) + side * VERTEX.x * 0.008;
	}
	float edge = 1.0 - smoothstep(0.36, 0.5, max(abs(at.x) / box.x, abs(at.y) / box.z));
	fade = edge * smoothstep(puffs ? 4.0 : 0.8, puffs ? 12.0 : 3.0, dist);
	float toward = max(dot(ray, hole_dir), 0.0);
	tint = mix(vec3(0.16, 0.19, 0.28), vec3(0.85, 0.46, 0.2), pow(toward, 2.0));
	tint = mix(tint, tint * vec3(1.0, 0.45, 0.3), smoothstep(0.2, 0.8, dusk));
	seed = own.y;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float a;
	if (puffs) {
		float lump = sin(p.x * 3.1 + seed * 20.0 + clock * 0.21) * sin(p.y * 2.3 - seed * 11.0 + clock * 0.17);
		a = smoothstep(1.0, 0.0, length(p) + lump * 0.25);
		a = a * a * 0.085;
		float depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
		vec4 seen = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
		// Soft where it meets the floor, and nothing of it hangs in front of the void as a wall.
		a *= smoothstep(0.0, 1.8, VERTEX.z - seen.z / seen.w);
	} else {
		a = (1.0 - abs(p.x)) * (1.0 - p.y * p.y) * (0.3 + 0.3 * boost);
	}
	ALBEDO = tint;
	ALPHA = a * fade * (1.0 - 0.75 * calm) * (1.0 - smoothstep(0.82, 0.97, dusk));
}
