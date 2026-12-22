// Little flames on burning bodies (see Flames): one instance per body; its mesh is a stack of quads, each a
// tongue of flame that rises beside the body and dies, over and over. The tongues face the screen.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform, fog_disabled;

// Seconds, stands still while the game is paused.
uniform float clock = 0.0;
// A tongue's width and height, how high it climbs before it dies (metres) and how bright it is.
uniform float size = 0.5;
uniform float rise = 0.6;
uniform float glow = 1.6;

varying float age;
varying float seed;

void vertex() {
	float index = UV2.x;
	// INSTANCE_CUSTOM: the body's radius and height, how many tongues show, a phase of its own.
	seed = INSTANCE_CUSTOM.w + index * 0.618;
	age = fract(clock * (1.4 + 0.6 * fract(seed * 7.0)) + seed * 3.7);
	float angle = index * 2.39996 + INSTANCE_CUSTOM.w * 6.2832;
	float up = fract(seed * 1.37) * 0.7 + 0.02;
	vec3 at = vec3(cos(angle) * INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.y * up + age * rise, sin(angle) * INSTANCE_CUSTOM.x);
	float s = size * clamp(INSTANCE_CUSTOM.x / 0.45, 0.9, 2.2) * smoothstep(0.0, 0.2, age) * (1.0 - 0.55 * age);
	if (index >= INSTANCE_CUSTOM.z) {
		s = 0.0;  // not shown: a quad with no area is never drawn
	}
	VERTEX = (MODELVIEW_MATRIX * vec4(at, 1.0)).xyz + vec3(VERTEX.x * s, VERTEX.y * s * 1.3, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, UV.y);  // across -1..1, up 0..1
	p.x += sin(clock * 11.0 + p.y * 7.0 + seed * 20.0) * 0.22 * p.y;
	float width = sqrt(max(p.y, 0.0)) * (1.0 - p.y) * 2.4;  // round below, pointed above
	float tongue = smoothstep(0.0, 0.3, width - abs(p.x));
	float core = smoothstep(0.7, 0.0, abs(p.x) / max(width, 0.01)) * (1.0 - p.y);
	ALBEDO = mix(COLOR.rgb, vec3(1.0, 0.9, 0.5), core * 0.8) * glow;
	ALPHA = tongue * (1.0 - smoothstep(0.6, 1.0, age));
}
