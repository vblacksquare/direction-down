// Threads of liquid that wind round bodies (see Coils): one instance per body, its mesh a stack of ribbons, as many shown
// as the effect has stacks, and drops that come off them.
// VERTEX.x: across, -1 to 1, VERTEX.y: along, 0 the tail to 1 the head; UV2.x: its number, UV2.y: 0 a thread, 1 a drop.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, skip_vertex_transform;

#include "res://src/client/flame.gdshaderinc"

// Seconds, stands still while the game is paused.
uniform float clock = 0.0;

varying float drop;
varying float along;

// Where thread n of a body is at the turn a: `body` as INSTANCE_CUSTOM.
vec3 thread(vec4 body, float own, float a) {
	float up = body.y * (0.24 + 0.58 * fract(own * 3.7 + 0.2));
	float r = body.x * (1.18 + 0.10 * sin(a * 2.0 + clock * 2.0 + own * 9.0)) + 0.07;
	return vec3(cos(a) * r, up + sin(a + own * 5.0 + clock * 0.7) * (0.09 * body.y + 0.05), sin(a) * r);
}

void vertex() {
	// INSTANCE_CUSTOM: the body's radius and height, how many threads show, a phase of its own.
	float heavy = clamp(INSTANCE_CUSTOM.x / 0.45, 0.85, 2.8);
	float n = UV2.x;
	drop = UV2.y;
	along = VERTEX.y;
	vec3 at;
	vec3 on;
	float wide;
	float tall = 0.0;
	if (drop < 0.5) {
		float own = fract(INSTANCE_CUSTOM.w * 7.0 + n * 0.618);
		float way = mod(n, 2.0) < 0.5 ? 1.0 : -1.0;
		float a = way * (along * mix(3.6, 5.2, own) + clock * mix(1.7, 2.7, own)) + own * TAU;
		at = thread(INSTANCE_CUSTOM, own, a);
		on = thread(INSTANCE_CUSTOM, own, a + way * 0.05) - at;
		float lump = 0.75 + 0.45 * sin(along * 17.0 - clock * 6.0 + own * 20.0) * sin(along * 7.3 + own * 31.0);
		wide = 0.036 * heavy * sqrt(along) * sqrt(max(1.0 - pow(max(along, 0.0), 14.0), 0.0)) * lump;
		if (n >= INSTANCE_CUSTOM.z) {
			wide = 0.0;  // not shown: a ribbon with no area is never drawn
		}
	} else {
		// It comes off one of the threads and falls.
		float turns = clock * mix(0.8, 1.4, fract(n * 0.37 + INSTANCE_CUSTOM.w)) + n * 0.41 + INSTANCE_CUSTOM.w * 9.0;
		float age = fract(turns);
		float from = mod(floor(turns) + n, max(INSTANCE_CUSTOM.z, 1.0));
		float own = fract(INSTANCE_CUSTOM.w * 7.0 + from * 0.618);
		at = thread(INSTANCE_CUSTOM, own, floor(turns) * 2.4 + n * 2.1);
		float falls = max(age - 0.25, 0.0) * 0.9;
		at.y -= 5.5 * falls * falls;
		on = vec3(0.0, 1.0, 0.0);
		wide = 0.026 * heavy * smoothstep(0.0, 0.25, age) * step(0.0, at.y);
		tall = wide * 2.2 + falls * 0.12;
		if (n >= INSTANCE_CUSTOM.z * 1.5) {
			wide = 0.0;
		}
	}
	vec3 seen = (MODELVIEW_MATRIX * vec4(at, 1.0)).xyz;
	vec3 way_on = mat3(MODELVIEW_MATRIX) * on;
	vec3 side = cross(way_on, seen);
	side = length(side) > 0.0001 ? normalize(side) : vec3(1.0, 0.0, 0.0);
	// Never thinner than a line on the screen, or it flickers from afar.
	wide = wide > 0.0 ? max(wide, -seen.z * 0.0011) : 0.0;
	VERTEX = seen + side * VERTEX.x * wide + normalize(way_on) * (along - 0.5) * tall * step(0.0001, wide);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float x = UV.x * 2.0 - 1.0;
	if (drop > 0.5) {
		float y = along * 2.0 - 1.0;
		if (length(vec2(x / (0.6 - 0.4 * y), y)) > 1.0) {
			discard;  // round below, drawn out above
		}
	}
	float lit = 0.60 - 0.50 * x - 0.25 * step(drop, 0.5) * (1.0 - along) + 0.14 * sin(along * 40.0 - clock * 9.0);
	float wet = step(abs(x + 0.45), 0.16) * step(0.35, sin(along * 23.0 - clock * 7.0));
	ALBEDO = liquid_color(COLOR.rgb, max(min(lit, 0.9), wet));
}
