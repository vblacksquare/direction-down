shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// What the ship in orbit draws on the ground round the boss point (OrbitalSight): the sight, at first a small
// reticle, which unfolds part by part as `deploy` goes from 0 to 1 and shuts on its middle as it locks; and the landing zone.

// Half the side of the plane, metres.
uniform float extent = 14.0;
uniform vec3 color : source_color = vec3(1.0, 0.72, 0.15);
uniform vec3 lock_color : source_color = vec3(1.0, 0.25, 0.08);
uniform float deploy = 0.0;
uniform float lock_on = 0.0;
// How close the shot is.
uniform float alarm = 0.0;
// How bright the sight is, and the zone.
uniform float sight = 1.0;
uniform float zone = 0.0;
uniform float zone_radius = 9.0;
uniform vec3 zone_color : source_color = vec3(0.2, 0.95, 1.0);

const float CIRCLE = 6.2831853;

// A line of half width w where x is 0, x in metres.
float line(float x, float w) {
	float soft = fwidth(x) + 0.001;
	return 1.0 - smoothstep(w - soft, w + soft, abs(x));
}

float draw_sight(vec2 at, float time) {
	// Locking, the whole figure shrinks onto its middle.
	vec2 p = at * (1.0 + 1.6 * lock_on * lock_on);
	float r = length(p);
	float turn = atan(p.y, p.x) / CIRCLE + 0.5;
	float cross_part = smoothstep(0.1, 0.32, deploy);
	float inner_part = smoothstep(0.3, 0.55, deploy);
	float outer_part = smoothstep(0.52, 0.78, deploy);
	float arrow_part = smoothstep(0.75, 0.98, deploy);
	float lit = 0.0;

	// The mark, there from the start: a dot in a small ring, a ring in four pieces and the ticks between them.
	float mark_turn = turn + time * 0.02;
	float mark_angle = mark_turn * CIRCLE;
	vec2 m = abs(vec2(cos(mark_angle), sin(mark_angle))) * r;
	float tick_along = max(m.x, m.y);
	lit += (1.0 - smoothstep(0.16, 0.28, r)) * 1.3 + line(r - 0.75, 0.045) * 0.8 + exp(-r * 0.9) * 0.25;
	lit += line(r - 3.2, 0.075) * step(abs(fract(mark_turn * 4.0) - 0.5), 0.36);
	lit += line(min(m.x, m.y), 0.05) * step(2.1, tick_along) * step(tick_along, 4.3) * (1.0 - cross_part);

	// The cross-hairs grow out of it.
	vec2 q = abs(p);
	float along = max(q.x, q.y);
	float hair = line(min(q.x, q.y), 0.05) * step(1.8, along) * step(along, 1.8 + 7.4 * cross_part);
	lit += hair * step(0.001, cross_part) * 0.9;

	// The inner ring runs round, with the notches of its scale.
	float inner_turn = fract(turn + time * 0.03);
	float drawn = step(inner_turn, inner_part) * step(0.001, inner_part);
	lit += line(r - 4.6, 0.07) * drawn;
	float notch = abs(fract(inner_turn * 48.0) - 0.5) / 48.0 * CIRCLE * r;
	float long_notch = step(fract(inner_turn * 12.0 + 0.125), 0.25);
	lit += (1.0 - smoothstep(0.03, 0.07, notch)) * step(4.6, r) * step(r, 4.95 + 0.4 * long_notch) * drawn * 0.8;

	// The outer ring slides out in four pieces, turning the other way.
	float outer_turn = fract(turn - time * 0.05);
	float piece = step(abs(fract(outer_turn * 4.0) - 0.5), 0.37);
	lit += line(r - mix(5.2, 8.6, outer_part), 0.16) * piece * outer_part;

	// Four arrowheads close in on it, between the cross-hairs.
	vec2 d = abs(vec2(p.x + p.y, p.x - p.y)) * 0.70710678;
	float across = min(d.x, d.y);
	lit += line(max(d.x, d.y) - mix(13.0, 9.6, arrow_part) - across * 0.8, 0.12) * step(across, 1.3) * arrow_part;

	// A sweep like a radar's, and a faint glow under it all.
	lit += pow(fract(turn - time * 0.16), 10.0) * step(r, 8.6) * inner_part * 0.22;
	lit += exp(-r * 0.28) * 0.12 * deploy;
	return lit * mix(1.0, 0.75 + 0.25 * sin(time * 9.0), alarm);
}

float draw_zone(vec2 at, float time) {
	float r = length(at);
	float turn = atan(at.y, at.x) / CIRCLE + 0.5;
	float lit = line(r - zone_radius, 0.14);
	// Dashes running round just outside.
	lit += line(r - zone_radius - 0.7, 0.07) * step(fract(turn * 40.0 + time * 0.4), 0.55) * 0.7;
	// Waves going in, to where the ship takes them.
	float wave = fract(r / 3.0 + time * 0.35);
	lit += pow(wave, 6.0) * smoothstep(zone_radius, zone_radius * 0.5, r) * smoothstep(0.0, 1.5, r) * 0.3;
	lit += step(r, zone_radius) * 0.05;
	return lit;
}

void fragment() {
	vec2 at = (UV - 0.5) * 2.0 * extent;
	float edge = 1.0 - smoothstep(extent * 0.92, extent, max(abs(at.x), abs(at.y)));
	float lit = 0.0;
	vec3 glow = vec3(0.0);
	if (sight > 0.0) {
		float s = draw_sight(at, TIME) * sight;
		glow += mix(color, lock_color, lock_on) * s * (2.2 + 2.0 * alarm);
	}
	if (zone > 0.0) {
		glow += zone_color * draw_zone(at, TIME) * zone * 2.0;
	}
	ALBEDO = glow;
	ALPHA = edge;
}
