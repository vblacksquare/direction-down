// Where grass and plants are see-through, so they do not cover the hero and what is before him: in a ball round the
// camera, gone up to clear_radius metres from it and whole again from clear_edge on, and between it and the hero it
// follows, by the same measure as the enemies in his way, but from his feet to his head: grass hides the feet first
// (EnemyVeil.look_at fills the globals).

#include "res://src/client/dither.gdshaderinc"

uniform float clear_radius = 2.4;
uniform float clear_edge = 3.8;
// The hero's middle in the world and, in w, how far his feet and his head are from it; 0: the camera follows nobody.
global uniform vec4 view_hero;
// Metres from the line of sight up to which the least shows and from which on all does, that least (0..1), and how many
// metres nearer than the hero a plant is when it is as see-through as it gets.
global uniform vec4 view_hero_zone;

// How much (0..1) of what lies at `view_pos` shows: the ball round the camera, from `from` to `to` metres of it, and
// what hides the hero. `view_pos`: VERTEX in fragment(), the camera is at its origin; `view`: VIEW_MATRIX.
float clearing_shown(vec3 view_pos, mat4 view, float from, float to) {
	float shown = smoothstep(from, to, length(view_pos));
	if (view_hero.w > 0.0) {
		// To the point of him that this pixel would hide: where the line through it passes his upright axis.
		vec3 middle = (view * vec4(view_hero.xyz, 1.0)).xyz;
		vec3 up = view[1].xyz;
		vec3 ray = normalize(view_pos);
		float rises = dot(ray, up);
		float height = (dot(ray, middle) * rises - dot(up, middle)) / max(1.0 - rises * rises, 0.001);
		vec3 way = middle + up * clamp(height, -view_hero.w, view_hero.w);
		float far = max(length(way), 0.01);
		vec3 dir = way / far;
		float along = dot(view_pos, dir);
		float off = distance(view_pos, dir * clamp(along, 0.0, far));
		float hides = (1.0 - smoothstep(view_hero_zone.x, view_hero_zone.y, off))
			* smoothstep(0.0, view_hero_zone.w, far - along);
		shown = min(shown, 1.0 - hides * (1.0 - view_hero_zone.z));
	}
	return shown;
}

// True for a pixel to discard.
bool in_clearing(vec3 view_pos, vec2 pixel, mat4 view, bool in_shadow_pass) {
	return !in_shadow_pass && clearing_shown(view_pos, view, clear_radius, clear_edge) <= dither(pixel);
}
