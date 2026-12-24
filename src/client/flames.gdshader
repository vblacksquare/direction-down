// Little flames on burning bodies (see Flames): one instance per body; its mesh is a stack of quads, each a
// tongue of flame that rises beside the body, licks and dies, over and over. The tongues face the screen. Drawn as all
// fire of the game: flat tones with torn edges (flame.gdshaderinc).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/flame.gdshaderinc"

// Seconds, stands still while the game is paused.
uniform float clock = 0.0;
// A tongue's width and how high it climbs before it dies (metres).
uniform float size = 0.62;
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
	p.y = (p.y - 0.09 * (1.0 - p.x * p.x)) / 0.91;  // round below
	float slide = clock * 2.2 + seed * 13.0;
	float bend = vnoise(vec2(p.x * 0.9 + fract(seed) * 17.0 + 40.0, p.y * 1.7 - slide + 9000.0)) - 0.5;
	float lick = vnoise(vec2(p.x * 2.2 + fract(seed) * 31.0 + 40.0, p.y * 3.4 - slide * 1.7 + 9000.0));
	float across = p.x + bend * (0.2 + 1.5 * max(p.y, 0.0));
	float wide = 0.85 * sqrt(clamp(p.y * 4.5, 0.0, 1.0)) * pow(clamp(1.0 - p.y, 0.0, 1.0), 0.62);
	float body = max(1.0 - abs(across) / max(wide, 0.01), -2.0);
	float v = body + (lick - 0.52) * (0.3 + 1.4 * p.y) - mix(-0.16, 1.0, age * age * age);
	float heat = v * 0.75 + 0.44 - p.y * 0.42 - age * 0.34;
	ALBEDO = flame_color(COLOR.rgb, heat);
	ALPHA = cut(0.0, v) * step(0.0, p.y) * COLOR.a;
}
