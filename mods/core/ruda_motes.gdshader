shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
// What comes up out of the sea of blood (ruda_sea.gd): mist that crawls over it, bubbles that swell and burst, drops that
// come loose and rise, against all nature. Cards strewn over a circle (RudaFx.strewn_mesh). VERTEX.xy: the corner, across
// -1 to 1 and up 0 to 1. UV: two random numbers for its place; UV2.x: 0 mist, 1 a bubble, 2 a drop, UV2.y: its number, 0 to
// 1; COLOR: four random numbers of its own.

#include "ruda_common.gdshaderinc"

uniform float radius = 18.0;
uniform float time = 0.0;
uniform float rises = 1.1;     // seconds the blood takes to the rim
uniform float level = 0.24;
uniform float share = 1.0;     // how many of the cards are drawn
uniform float strength = 1.0;  // it all dies down as the blood drains

varying flat vec4 own;
varying flat float kind;
varying flat float age;
varying flat float form;

void vertex() {
	own = COLOR;
	kind = UV2.x;
	float period = kind < 0.5 ? mix(5.0, 9.0, own.w) : (kind < 1.5 ? mix(1.3, 3.2, own.w) : mix(2.2, 4.4, own.w));
	float turns = time / period + own.z;
	float turn_no = floor(turns);
	age = fract(turns);
	// Another place each time round.
	vec2 dice = fract(UV + turn_no * vec2(0.754878, 0.569840));
	float far = sqrt(dice.x);
	float turn = dice.y * TAU;
	vec3 out_of = vec3(cos(turn), 0.0, sin(turn));
	vec3 at = MODEL_MATRIX[3].xyz + out_of * far * (radius - 2.2);
	float wet = rises * (1.0 - sqrt(1.0 - far)) + 0.25;
	bool there = time - age * period > wet && UV2.y < share * strength;
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 side = INV_VIEW_MATRIX[0].xyz;
	vec3 up = normalize(mix(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[1].xyz, 0.3));
	float wide;
	float tall;
	float base = 0.0;
	at.y = ground_at(at) + level;
	if (kind < 0.5) {
		at += out_of * age * 1.6 + vec3(0.0, 0.15 + 0.4 * age, 0.0);
		wide = mix(1.6, 3.2, own.x) * (0.7 + 0.5 * age);
		tall = wide * mix(0.45, 0.7, own.y);
		base = 0.3;
		there = time - age * period > wet && UV2.y < share;
	} else if (kind < 1.5) {
		wide = mix(0.10, 0.34, own.x * own.x) * smoothstep(0.0, 0.7, age);
		tall = wide * (age < 0.8 ? 0.95 : 1.9);
		base = 0.08;
	} else {
		// It draws out of the surface, tears off and speeds up.
		float loose = smoothstep(0.0, 0.3, age);
		wide = mix(0.035, 0.105, own.x * own.x) * smoothstep(0.0, 0.18, age) * (1.0 - 0.75 * smoothstep(0.5, 1.0, age));
		tall = wide * 2.2 + 0.34 * loose * (1.0 - smoothstep(0.3, 0.55, age)) + 0.12 * smoothstep(0.5, 1.0, age);
		float sway = age * 5.0 + own.y * 20.0;
		at += vec3(sin(sway), 0.0, cos(sway * 0.8)) * 0.16 * age;
		at.y += pow(max(age - 0.22, 0.0) / 0.78, 1.7) * mix(1.8, 4.2, own.y);
	}
	float close = distance(eye, at);
	if (!there || close < 0.8) {
		wide = 0.0;
	}
	tall *= step(0.0001, wide);
	form = tall / max(wide, 0.001);
	at += side * VERTEX.x * wide + up * (VERTEX.y - base) * tall;
	UV = VERTEX.xy;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 p = UV;
	if (kind < 0.5) {
		vec2 c = vec2(p.x, p.y * 2.0 - 1.0);
		float puff = texture(noise, c * vec2(0.22, 0.13) + own.xy * 5.0 + vec2(time * 0.01, 0.0)).g * 0.6
				+ texture(noise, c * vec2(0.4, 0.25) + own.yz * 3.0).r * 0.4;
		float thick = smoothstep(0.0, 0.7, 1.0 - length(c) + (puff - 0.6) * 0.9);
		ALBEDO = mix(vec3(0.030, 0.001, 0.004), vec3(0.085, 0.001, 0.007), smoothstep(0.4, -0.6, c.y));
		ALPHA = thick * 0.42 * smoothstep(0.0, 0.25, age) * (1.0 - smoothstep(0.55, 1.0, age)) * strength;
	} else if (kind < 1.5) {
		if (age < 0.8) {
			// A dome: dark in its middle, light through its skin at the rim, one window of sky on it.
			float r = length(vec2(p.x, p.y));
			float lit = 0.12 + 0.72 * smoothstep(0.45, 0.98, r);
			float window = 1.0 - step(0.17, length((p - vec2(-0.36, 0.55)) * vec2(1.0, 0.8)));
			ALBEDO = blood_color(max(lit, window), 1.0);
			ALPHA = 1.0 - cut(1.0, r);
		} else {
			// It gives: a small crown.
			float t = (age - 0.8) / 0.2;
			float spikes = 0.35 + 0.65 * pow(abs(sin(p.x * 5.6 + own.y * 6.0)), 1.6);
			float height = spikes * (1.0 - p.x * p.x) * sin(PI * sqrt(t));
			ALBEDO = blood_color(0.45 + 0.4 * p.y, 0.6);
			ALPHA = cut(0.0, height - p.y) * step(0.02, height);
		}
	} else {
		// Round above, drawn out below.
		float y = p.y;
		float body = min(1.0, 2.0 / max(form, 0.1));  // how much of its length the drop itself takes
		float down = (1.0 - y) / body;
		float round_part = down < 1.0 ? sqrt(max(1.0 - pow(abs(1.0 - down * 1.35), 2.0), 0.0)) : 0.0;
		float tail = 0.22 * smoothstep(0.0, 0.5, y) + 0.05;
		float half_wide = max(down < 0.74 ? round_part : 0.0, tail * step(0.6, down) + step(down, 0.6) * round_part);
		float r = abs(p.x) / max(half_wide, 0.01);
		float lit = 0.62 - 0.5 * smoothstep(0.2, 0.9, r) + 0.25 * smoothstep(0.7, 0.0, down);
		float wet = 1.0 - step(0.24, length(vec2(p.x + 0.3, (down - 0.4) * 1.2)));
		ALBEDO = blood_color(max(lit, wet), 0.45);
		ALPHA = 1.0 - cut(1.0, r);
	}
}
