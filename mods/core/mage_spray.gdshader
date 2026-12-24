shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
// Blood that is thrown about (MageFx.spray): streams that are poured out, bend as they fall and break up, drops, and a mist
// of it. Strips and cards turned to the eye; VERTEX.xy: the corner, across -1 to 1, up 0 to 1. UV: two random numbers for
// its way. UV2.x: 0 a stream, 1 a drop, 2 mist; UV2.y: its number, 0 to 1. COLOR: four random numbers of its own.

#include "mage_common.gdshaderinc"

uniform float time = 0.0;
// Above 0: it goes on, each card anew after so many seconds; 0: one burst.
uniform float cycle = 0.0;
// Where it is thrown (world), how wide round that way (0 a jet, 1 half a ball), how fast, m/s, and how big it is.
uniform vec3 axis = vec3(0.0, 1.0, 0.0);
uniform float spread = 0.7;
uniform float speed = 6.0;
uniform float size = 1.0;
uniform float gravity = 14.0;
// How long it lasts next to a splash of the beam, and how strong it is now.
uniform float slow = 1.0;
uniform float strength = 1.0;
uniform float old = 0.0;
// The height drops die at, world.
uniform float floor_y = -1000.0;

varying flat vec4 own;
varying flat float kind;
varying flat float age;
varying flat float form;

void vertex() {
	own = COLOR;
	kind = UV2.x;
	float life = kind < 0.5 ? mix(0.19, 0.32, own.w) * slow : (kind < 1.5 ? mix(0.35, 0.85, own.w) * min(slow, 2.4) : mix(0.45, 0.9, own.w) * min(slow, 2.0));
	float t = time - own.z * 0.05 * slow;
	float turn_no = 0.0;
	if (cycle > 0.0) {
		life = min(life, cycle);
		float at_time = time + own.z * cycle;
		turn_no = floor(at_time / cycle);
		t = at_time - turn_no * cycle;
		// Nothing of a turn that began before the first.
		t = turn_no < 1.0 && own.z * cycle > time + 0.0001 && time < cycle ? t : t;
	}
	age = clamp(t / life, 0.0, 1.0);
	// Another way each time round.
	vec2 dice = fract(UV + vec2(turn_no * 0.754878, turn_no * 0.569840));
	vec3 z = normalize(axis);
	vec3 x = normalize(abs(z.y) > 0.9 ? cross(z, vec3(1.0, 0.0, 0.0)) : cross(z, vec3(0.0, 1.0, 0.0)));
	vec3 y = cross(z, x);
	float turn = dice.x * TAU;
	float tilt = spread * (kind < 0.5 ? mix(0.55, 1.45, dice.y) : 1.5 * sqrt(dice.y));
	vec3 way = z * cos(tilt) + (x * cos(turn) + y * sin(turn)) * sin(tilt);
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 side = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	float wide;
	float tall;
	float base = 0.5;
	if (kind < 0.5) {
		// What left first is its head; every bit of it flies for itself, so it bends as water does.
		float poured = mix(0.07, 0.15, own.y) * slow;
		float fly = max(t - (1.0 - VERTEX.y) * poured, 0.0);
		vec3 v = way * speed * mix(0.5, 1.12, own.x) * (0.94 + 0.10 * VERTEX.y);
		at += v * fly + vec3(0.0, -0.5 * gravity * fly * fly, 0.0);
		vec3 now = v + vec3(0.0, -gravity * fly, 0.0);
		vec3 look = normalize(at - eye);
		up = now - look * dot(now, look);
		float seen = length(up);
		up = seen > 0.01 ? up / seen : INV_VIEW_MATRIX[1].xyz;
		side = normalize(cross(up, look));
		wide = mix(0.045, 0.13, own.y * own.w + 0.2 * own.x) * size * (1.0 - 0.3 * age);
		tall = max(length(v) * min(t, poured), 0.01);
		if (at.y < floor_y) {
			wide *= 0.2;
		}
		wide *= smoothstep(1.0, 5.0, distance(eye, at));  // nothing thick across the view
	} else if (kind < 1.5) {
		vec3 v = way * speed * mix(0.35, 1.15, own.x);
		at += v * t + vec3(0.0, -0.5 * gravity * t * t, 0.0);
		vec3 now = v + vec3(0.0, -gravity * t, 0.0);
		vec3 look = normalize(at - eye);
		up = now - look * dot(now, look);
		float seen = length(up);
		up = seen > 0.01 ? up / seen : INV_VIEW_MATRIX[1].xyz;
		side = normalize(cross(up, look));
		wide = mix(0.022, 0.075, own.y * own.y) * sqrt(size) * (1.0 - 0.4 * age);
		tall = wide * 2.0 + seen * 0.022;
		if (at.y < floor_y) {
			wide = 0.0;
		}
	} else {
		at += way * speed * 0.16 * (1.0 - exp(-3.0 * t)) + vec3(0.0, 0.15 * t, 0.0);
		wide = mix(0.25, 0.6, own.x) * size * (0.5 + age);
		tall = wide * 2.0;
	}
	if (t <= 0.0 || age >= 1.0 || strength <= UV2.y) {
		wide = 0.0;
	}
	tall *= step(0.0001, wide);
	form = tall / max(wide, 0.001);
	at += side * VERTEX.x * wide + (kind < 0.5 ? vec3(0.0) : up * (VERTEX.y - base) * tall);
	UV = VERTEX.xy;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 p = UV;
	if (kind < 0.5) {
		// Lumps slide along it and it is torn between them, more with every moment; a heavy round head, a thin tail.
		float along = p.y * form;
		float lumps = texture(noise, vec2(p.x * 0.05 + own.x * 7.3, along * 0.034 + own.y * 5.1)).r;
		float ripple = texture(noise, vec2(p.x * 0.09 + own.y * 3.1, along * 0.08 + own.x * 4.7 - time * 0.3)).g;
		float across = p.x + (ripple - 0.5) * 0.35;
		float head = sqrt(clamp((1.0 - p.y) * form * 0.8, 0.0, 1.0));
		float wide = mix(0.28, 0.95, smoothstep(0.0, 0.8, p.y)) * head * mix(0.5, 1.15, lumps);
		float v = 1.0 - abs(across) / max(wide, 0.02) - smoothstep(0.35, 1.0, age) * (1.5 - lumps * 1.3);
		float lit = 0.52 - 0.42 * across / max(wide, 0.02) * 0.8 + (ripple - 0.5) * 0.45 - 0.12;
		float wet = step(abs(across / max(wide, 0.02) + 0.42), 0.13) * step(0.55, ripple);
		ALBEDO = blood_color(mix(min(lit, 0.9), 1.0, wet), old);
		ALPHA = cut(0.0, v);
	} else if (kind < 1.5) {
		vec2 c = vec2(p.x, p.y * 2.0 - 1.0);
		// A drop: round in front, drawn out behind.
		float r = length(vec2(c.x / (0.55 + 0.45 * smoothstep(-1.0, 0.5, c.y)), c.y));
		float lit = 0.62 - 0.45 * smoothstep(0.2, 0.95, r) + 0.2 * c.y;
		float wet = 1.0 - step(0.2, length(c - vec2(-0.25, 0.4)));
		ALBEDO = blood_color(max(lit, wet), old);
		ALPHA = 1.0 - cut(0.94, r);
	} else {
		vec2 c = vec2(p.x, p.y * 2.0 - 1.0);
		float puff = texture(noise, c * 0.2 + own.xy * 5.0).g * 0.6 + texture(noise, c * 0.4 + own.yz * 3.0).r * 0.4;
		float thick = smoothstep(0.0, 0.6, 1.0 - length(c) + (puff - 0.6) * 0.9);
		ALBEDO = mix(vec3(0.30, 0.0, 0.010), vec3(0.10, 0.001, 0.007), old);
		ALPHA = thick * mix(0.34, 0.22, old) * smoothstep(0.0, 0.15, age) * (1.0 - smoothstep(0.3, 1.0, age));
	}
}
