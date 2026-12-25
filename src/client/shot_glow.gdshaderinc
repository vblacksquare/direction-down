// The body of a glowing shot, for the shot that is moved (shot_glow.gdshader) and the one the graphics card flies itself
// (shot_flight.gdshader): a hot heart in a boiling body of its own colour, thin at the edge, with a tail torn into
// tongues behind it (+Z: the shot flies to -Z).

uniform vec3 color : source_color = vec3(1.0, 0.45, 0.08);
// ProjectileDef.glow over its usual value.
uniform float bright = 1.0;
uniform float radius = 0.25;
// How far it boils and tears: 1 a shot in flight, less for what hangs about (a moon, a soul).
uniform float torn = 1.0;
// A pale heart that stays whatever boils round it, 0 none.
uniform float core = 0.0;

varying vec3 unit;
varying float seed;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1.0, 0.0, 0.0)), f.x),
			mix(hash(i + vec3(0.0, 1.0, 0.0)), hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(hash(i + vec3(0.0, 0.0, 1.0)), hash(i + vec3(1.0, 0.0, 1.0)), f.x),
			mix(hash(i + vec3(0.0, 1.0, 1.0)), hash(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

// The corner `at` of its ball as it boils now. (Only vertex() may write varyings: it sets `unit` and `seed` first.)
vec3 boiled(vec3 at, vec3 unit_at, float mark, float time) {
	float lick = noise(unit_at * 2.3 + vec3(mark, 0.0, -time * 9.0));
	float back = smoothstep(-0.2, 1.0, unit_at.z);
	at *= 1.0 + (lick - 0.5) * (0.2 + 0.7 * back) * torn;
	at.xy *= 1.0 - 0.5 * back * back * torn;
	at.z += radius * back * back * back * (0.2 + 3.0 * lick * lick) * torn;
	return at;
}

// Its colour and, in w, how much of it there is where its face is `turned` to the eye (1 straight, 0 aside).
vec4 burning(float turned, float time) {
	float facing = clamp(turned, 0.0, 1.0);
	float flow = noise(unit * 3.0 + vec3(seed, 0.0, -time * 12.0)) * 0.65
		+ noise(unit * 6.5 + vec3(0.0, seed, -time * 17.0)) * 0.35;
	// Two octaves lie close to the middle: spread them.
	flow = clamp((flow - 0.5) * 1.8 + 0.5, 0.0, 1.0);
	float back = smoothstep(-0.2, 1.0, unit.z);
	// Thin and torn at the edge and behind: fire has no skin to shine on.
	float body = facing + (flow - 0.5) * (0.9 + 0.6 * back) * mix(0.4, 1.0, torn) - back * 0.2;
	// (Softer and with no dark folds where a heart stays: seen close and from the side, those read as stone.)
	float thick = smoothstep(0.0, 0.55 + 0.35 * core, body) * (1.0 - 0.45 * back * back);
	// Its colour deepens outward; the heart alone is pale, and bright enough for the glow round it.
	float heart = pow(facing, 6.0) * (1.0 - back) * smoothstep(0.15, 0.75, flow);
	heart = max(heart, core * pow(facing, 4.0) * (1.0 - back));
	vec3 c = mix(color * mix(0.5, 1.0, core), color * 1.45, smoothstep(0.3, 0.95, body + (flow - 0.5) * 0.6));
	return vec4((c + (color * 1.2 + vec3(0.7, 0.5, 0.25)) * heart) * bright, thick);
}
