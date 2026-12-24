// Little flames on burning bodies (see Flames): one instance per body; its mesh is a stack of quads, each a
// tongue of flame that rises beside the body, licks and dies, over and over. The tongues face the screen. Each is a pale
// heart in a body of its colour with a thin torn edge, its root fading into the air: no outline round it.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;

#include "res://src/client/meadow.gdshaderinc"

// Seconds, stands still while the game is paused.
uniform float clock = 0.0;
// A tongue's width and how high it climbs before it dies (metres).
uniform float size = 0.66;
uniform float rise = 0.55;
// The middle of the hero the camera is with, in the world: what burns between the eye and him burns low.
uniform vec3 hero = vec3(0.0);

varying float age;
varying float seed;

void vertex() {
	float index = UV2.x;
	// INSTANCE_CUSTOM: the body's radius and height, how many tongues show, a phase of its own.
	seed = INSTANCE_CUSTOM.w + index * 0.618;
	age = fract(clock * (1.15 + 0.6 * fract(seed * 7.0)) + seed * 3.7);
	float angle = index * 2.39996 + INSTANCE_CUSTOM.w * 6.2832;
	float up = fract(seed * 1.37) * 0.78 + 0.02;
	vec3 at = vec3(cos(angle) * INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.y * up + age * rise, sin(angle) * INSTANCE_CUSTOM.x);
	float s = size * clamp(INSTANCE_CUSTOM.x / 0.45, 0.9, 2.6) * smoothstep(0.0, 0.22, age) * (1.0 - 0.45 * age);
	if (index >= INSTANCE_CUSTOM.z) {
		s = 0.0;  // not shown: a quad with no area is never drawn
	}
	s *= mix(0.7, 1.25, fract(seed * 5.3));
	vec3 seen = (MODELVIEW_MATRIX * vec4(at, 1.0)).xyz;
	vec3 to = (VIEW_MATRIX * vec4(hero, 1.0)).xyz;
	float far = max(length(to), 0.01);
	float along = dot(seen, to / far);
	float before = 1.0 - smoothstep(far - 0.6, far + 0.2, along);
	s *= mix(1.0, mix(0.18, 1.0, smoothstep(0.7, 2.6, length(seen - to / far * along))), before);
	s *= mix(0.25, 1.0, smoothstep(1.0, 4.5, length(seen)));  // nor does any flare up right at the eye
	VERTEX = seen + vec3(VERTEX.x * s, VERTEX.y * s * 2.1, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, UV.y);  // across -1..1, up 0..1
	float slide = clock * 2.2 + seed * 13.0;
	float bend = vnoise(vec2(p.x * 0.9 + fract(seed) * 17.0 + 40.0, p.y * 1.7 - slide + 9000.0)) - 0.5;
	// Two sizes of licks running up it.
	float lick = vnoise(vec2(p.x * 2.6 + fract(seed) * 31.0 + 40.0, p.y * 3.2 - slide * 1.7 + 9000.0)) * 0.62
		+ vnoise(vec2(p.x * 6.0 + fract(seed) * 11.0 + 40.0, p.y * 7.0 - slide * 2.8 + 9000.0)) * 0.38;
	lick = clamp((lick - 0.5) * 1.7, -0.5, 0.5);
	float across = p.x + bend * (0.2 + 1.5 * max(p.y, 0.0));
	float wide = 0.95 * sqrt(clamp(p.y * 2.4, 0.0, 1.0)) * pow(clamp(1.0 - p.y, 0.0, 1.0), 0.75);
	float body = max(1.0 - abs(across) / max(wide, 0.01), -2.0);
	float v = body + 0.12 + lick * (0.7 + 1.2 * p.y) - age * age * age;
	vec3 c = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	float heart = smoothstep(0.42, 0.95, v) * (1.0 - smoothstep(0.2, 0.62, p.y + age * 0.3));
	ALBEDO = mix(c * 0.45, c * 1.5, smoothstep(0.08, 0.7, v - age * 0.25)) + (c * 1.1 + vec3(0.55, 0.36, 0.14)) * heart;
	ALPHA = smoothstep(0.0, 0.24, v) * smoothstep(0.02, 0.24, p.y) * COLOR.a;
}
