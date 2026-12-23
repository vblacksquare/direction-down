shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// What the gun in orbit lights on the ground round the boss point (OrbitalSight): the pool where its light comes down,
// the channels from the lens out to the five stones and the sockets they rise from, which light one by one; and the
// landing zone.

// Half the side of the plane, metres.
uniform float extent = 14.0;
uniform vec3 color : source_color = vec3(0.42, 0.72, 1.0);
uniform vec3 lock_color : source_color = vec3(1.0, 0.5, 0.1);
uniform float deploy = 0.0;
uniform float lock_on = 0.0;
// How close the shot is.
uniform float alarm = 0.0;
// How bright the sight is, and the zone.
uniform float sight = 1.0;
uniform float zone = 0.0;
uniform float zone_radius = 9.0;
uniform vec3 zone_color : source_color = vec3(0.2, 0.95, 1.0);
// How far each stone has risen, and the angle of the first.
uniform float parts[5];
uniform float first_turn = 0.3;

const float CIRCLE = 6.2831853;

// A line of half width w where x is 0, x in metres.
float line(float x, float w) {
	float soft = fwidth(x) + 0.001;
	return 1.0 - smoothstep(w - soft, w + soft, abs(x));
}

float draw_sight(vec2 at, float time) {
	float r = length(at);
	// Where the light from above comes down.
	float lit = exp(-r * r / mix(18.0, 9.0, lock_on)) * (0.08 + 0.14 * deploy + 0.1 * alarm);
	for (int i = 0; i < 5; i++) {
		float angle = first_turn + CIRCLE * float(i) / 5.0;
		vec2 out_dir = vec2(sin(angle), cos(angle));
		float along = dot(at, out_dir);
		float side = dot(at, vec2(out_dir.y, -out_dir.x));
		if (along < 0.0 || along > 11.0 || abs(side) > 3.0) {
			continue;
		}
		float part = parts[i];
		// The channel from the lens: it wakes as its stone does, and light runs in along it.
		float bent = side + 0.16 * sin(along * 2.3 + float(i) * 4.0) + 0.07 * sin(along * 6.1 + float(i));
		float run = 0.55 + 0.45 * sin(along * 2.6 + time * (3.0 + 5.0 * alarm));
		float reach = 2.6 + 6.8 * part;
		lit += line(bent, 0.055) * smoothstep(2.5, 2.9, along) * (1.0 - smoothstep(reach - 1.0, reach, along))
				* (0.25 + 0.75 * run * run) * (0.25 + 0.75 * part);
		// The socket it has left, still lit from below.
		float head = smoothstep(2.6, 3.0, along) * (1.0 - smoothstep(6.7, 7.1, along));
		float half_width = mix(0.35, 1.5, clamp((along - 2.6) / 3.4, 0.0, 1.0));
		float crack = 0.5 + 0.5 * sin(along * 3.7 + side * 5.1 + float(i)) * sin(side * 2.9 - along * 1.7);
		float pit = head * (1.0 - smoothstep(half_width - 0.35, half_width, abs(side)));
		float rim = head * line(abs(side) - half_width, 0.05);
		lit += (pit * crack * crack * 0.3 + rim * 0.45) * smoothstep(0.1, 0.8, part) * (1.0 - 0.6 * lock_on);
	}
	// Five broken arcs that draw in on the point as the gun takes it.
	float turn = atan(at.x, at.y) / CIRCLE;
	float piece = step(abs(fract((turn - first_turn / CIRCLE) * 5.0) - 0.5), 0.22);
	lit += line(r - mix(9.6, 3.2, lock_on), 0.07) * piece * smoothstep(0.55, 1.0, deploy) * 0.7;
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
	vec3 glow = vec3(0.0);
	if (sight > 0.0) {
		float s = draw_sight(at, TIME) * sight;
		glow += mix(color, lock_color, lock_on) * s * (1.7 + 1.6 * alarm);
	}
	if (zone > 0.0) {
		glow += zone_color * draw_zone(at, TIME) * zone * 2.0;
	}
	ALBEDO = glow;
	ALPHA = edge;
}
