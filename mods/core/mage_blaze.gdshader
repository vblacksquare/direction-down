shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
// Fire that breaks out of the ground and runs outward (MageFx.wave): tongues of flame, the smoke they leave and the sparks
// they throw, all in one mesh (MageFx.blaze_mesh) of upright cards. Each flares up as the front gets to it.
// VERTEX.xy: the corner of its card, across -1 to 1 and up 0 to 1. UV: how far out it stands (0 to 1) and its turn.
// UV2.x: 0 a tongue, 1 smoke, 2 a spark; UV2.y: its number, 0 to 1. COLOR: four random numbers of its own.

#include "mage_common.gdshaderinc"

uniform float radius = 10.0;
// Seconds since it broke out, and those the front takes to the rim.
uniform float time = 0.0;
uniform float spread = 0.55;
// Where it broke out, metres from the middle of the circle, and how far the front has to go from there.
uniform vec2 origin = vec2(0.0);
uniform float reach = 10.0;
// How many of the cards are drawn, how high above the ground they stand and how tall they are.
uniform float share = 1.0;
uniform float lift = 0.0;
uniform float size = 1.0;

varying flat vec4 own;
varying flat float kind;
varying flat float age;   // 0 to 1 of its life
varying flat float burns; // seconds
varying flat float form;  // height by width

void vertex() {
	own = COLOR;
	kind = UV2.x;
	float turn = UV.y * TAU;
	vec2 out_of = vec2(cos(turn), sin(turn));
	vec2 on = out_of * UV.x * radius;
	vec2 way = on - origin;
	float far = length(way);
	vec2 ahead = way / max(far, 0.01);
	// The front starts fast and dies down towards the rim.
	float lit = spread * (1.0 - sqrt(max(1.0 - far / reach, 0.0)));
	float t = time - lit - 0.05 * own.w;
	vec3 at = (MODEL_MATRIX * vec4(on.x, 0.0, on.y, 1.0)).xyz;
	vec3 blown = normalize(MODEL_MATRIX * vec4(ahead.x, 0.0, ahead.y, 0.0)).xyz;
	at.y = ground_at(at) + lift;
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 side = normalize(INV_VIEW_MATRIX[0].xyz);
	vec3 up = normalize(mix(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[1].xyz, 0.4));
	float wide = 0.0;
	float tall = 0.0;
	float life = 1.0;
	vec3 lean = vec3(0.0);
	if (kind < 0.5) {
		// Most burn up as the front goes by, one in four goes on for a while, low.
		float stays = step(0.74, own.z);
		life = mix(mix(0.34, 0.62, own.w), mix(0.9, 1.7, own.w), stays);
		age = clamp(t / life, 0.0, 1.0);
		float rises = smoothstep(0.0, 0.16, age) * (1.0 - 0.45 * smoothstep(0.35, 1.0, age));
		// Low under her, so that she is seen, tallest on the way, lower again at the rim.
		float at_r = far / reach;
		float profile = mix(0.45, 1.0, smoothstep(0.05, 0.4, at_r)) * mix(1.0, 0.78, smoothstep(0.7, 1.0, at_r));
		wide = mix(0.62, 1.15, own.x) * mix(1.0, 0.6, stays) * size;
		tall = mix(1.7, 3.8, own.y * own.y) * mix(1.0, 0.55, stays) * profile * rises * size;
		wide *= mix(0.6, 1.0, rises);
		at += blown * t * mix(1.6, 0.2, stays);
		lean = blown * mix(0.75, 0.15, stays) * tall * (1.0 - 0.6 * age);
	} else if (kind < 1.5) {
		t -= 0.16 + 0.25 * own.z;
		life = mix(0.9, 1.7, own.w);
		age = clamp(t / life, 0.0, 1.0);
		float grown = mix(0.7, 1.7, 1.0 - pow(max(1.0 - age, 0.0), 2.0)) * mix(0.8, 1.5, own.x) * size;
		wide = grown;
		tall = grown * 1.9;
		at += blown * (0.6 + t * 0.5) + vec3(0.0, 0.2 + (1.0 - exp(-t * 1.6)) * mix(1.2, 2.6, own.y), 0.0);
		up = INV_VIEW_MATRIX[1].xyz;
	} else {
		t -= 0.04;
		life = mix(0.5, 1.7, own.w * own.w);
		age = clamp(t / life, 0.0, 1.0);
		// Thrown out and up, slowed by the air, then carried on by the heat.
		float drag = 2.6;
		vec3 speed = blown * mix(2.0, 8.0, own.x) + vec3(0.0, mix(3.0, 9.5, own.y), 0.0);
		float gone = max(t, 0.0);
		vec3 whirl = vec3(sin(gone * 5.0 + own.z * 40.0), 0.0, cos(gone * 4.3 + own.x * 40.0));
		at += speed * (1.0 - exp(-drag * gone)) / drag + vec3(0.0, 0.5 * gone, 0.0) + whirl * 0.22 * gone;
		vec3 now = speed * exp(-drag * gone) + vec3(0.0, 0.5, 0.0) + whirl.zyx * vec3(1.0, 0.0, -1.0) * 0.9;
		vec3 look = normalize(at - eye);
		up = normalize(now - look * dot(now, look) + vec3(0.0, 0.001, 0.0));
		side = normalize(cross(up, look));
		wide = mix(0.018, 0.045, own.z) * (1.0 - age * 0.7) * size;
		tall = wide * 2.2 + length(now) * 0.035;
	}
	burns = max(t, 0.0);
	if (t <= 0.0 || age >= 1.0 || UV2.y > share) {
		wide = 0.0;  // a card with no area is never drawn
		tall = 0.0;
	}
	// Nothing flares up right in front of the eye.
	float near = smoothstep(1.2, 4.2, distance(eye, at + vec3(0.0, 1.0, 0.0)));
	wide *= mix(0.25, 1.0, near);
	tall *= mix(0.15, 1.0, near);
	form = tall / max(wide, 0.001);
	at += side * VERTEX.x * wide + up * (VERTEX.y - (kind < 0.5 ? 0.06 : 0.5)) * tall + lean * VERTEX.y * VERTEX.y;
	UV = VERTEX.xy;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 p = UV;
	if (kind < 0.5) {
		// Licks climb the tongue: two noises that slide upward, the coarse one bends it, the fine one tears it.
		p.y -= 0.09 * (1.0 - p.x * p.x);  // round below
		p.y /= 0.91;
		vec2 q = vec2(p.x * 0.2, -p.y * 0.17 * form) + own.xy * vec2(7.3, 5.1);
		float bend = texture(noise, q * 0.8 + vec2(0.0, burns * 0.75)).r - 0.5;
		float lick = texture(noise, q * vec2(2.0, 1.15) + vec2(own.z, burns * 1.35)).g;
		float across = p.x + bend * (0.15 + 1.5 * max(p.y, 0.0));
		float wide = 0.8 * sqrt(clamp(p.y * 4.5, 0.0, 1.0)) * pow(clamp(1.0 - p.y, 0.0, 1.0), 0.62);
		float body = max(1.0 - abs(across) / max(wide, 0.01), -2.0);
		float burnt = mix(-0.14, 1.05, age * age);
		float v = body + (lick - 0.55) * (0.35 + 2.3 * p.y) - burnt;
		float heat = v * 0.72 + 0.42 - p.y * 0.42 - age * 0.42 + (lick - 0.5) * 0.12;
		ALBEDO = fire_color(heat);
		ALPHA = cut(0.0, v) * step(0.0, p.y);
	} else if (kind < 1.5) {
		vec2 c = vec2(p.x, p.y * 2.0 - 1.0);
		float puff = texture(noise, c * 0.17 + own.xy * 5.0 - vec2(0.0, -burns * 0.05)).g * 0.6
				+ texture(noise, c * 0.36 + own.yz * 3.0).r * 0.4;
		float round = 1.0 - length(c);
		float thick = smoothstep(0.0, 0.55, round + (puff - 0.62) * 0.9 - age * 0.35);
		// Lit from below by what still burns.
		ALBEDO = mix(vec3(0.020, 0.015, 0.016), vec3(0.22, 0.014, 0.002), (1.0 - smoothstep(0.0, 0.32, age)) * smoothstep(0.5, -0.7, c.y));
		ALPHA = thick * 0.6 * smoothstep(0.0, 0.12, age) * (1.0 - smoothstep(0.35, 1.0, age));
	} else {
		float line = (1.0 - abs(p.x)) * smoothstep(0.0, 0.5, p.y) * smoothstep(1.0, 0.8, p.y);
		ALBEDO = mix(vec3(3.2, 0.75, 0.03), vec3(0.75, 0.03, 0.0), smoothstep(0.15, 0.9, age));
		ALPHA = smoothstep(0.1, 0.5, line);
	}
}
