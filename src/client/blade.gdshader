shader_type spatial;
// An energy-metal blade: a white-hot body with pale ice-blue wisps drifting along it, a white cutting edge
// and a thin dark line down the back. It lights itself, bright enough to bloom. Painted in the blade's UVs:
// u runs along the blade from its base to the point, v from the back (0) to the edge (1).
render_mode unshaded, cull_disabled;
#include "res://src/client/hero_space.gdshaderinc"
#include "res://src/client/hero_forming.gdshaderinc"

uniform vec4 color : source_color = vec4(0.62, 0.84, 1.0, 1.0);
uniform vec4 core : source_color = vec4(0.94, 0.98, 1.0, 1.0);
uniform vec4 back_line : source_color = vec4(0.05, 0.1, 0.2, 1.0);
uniform float energy = 1.15;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

varying vec3 rest;

void vertex() {
	rest = CUSTOM0.xyz;
	VERTEX += forming_drift(rest, NORMAL);
}

void fragment() {
	float since = forming_since(rest);
	if (since < 0.0) {
		discard;
	}
	float along = UV.x;
	float across = UV.y;
	// wisps: noise stretched along the blade, warped by more noise, drifting toward the point
	vec2 p = vec2(along * 7.0 - TIME * 0.25, across * 2.2);
	p += vec2(noise(p * 1.7 + vec2(0.0, TIME * 0.4)), noise(p * 1.7 + vec2(5.2, -TIME * 0.3))) * 1.1;
	float n = noise(p) * 0.65 + noise(p * 2.6) * 0.35;
	float wisps = smoothstep(0.36, 0.66, n) * smoothstep(1.0, 0.55, across) * smoothstep(0.05, 0.2, across);
	vec3 c = mix(core.rgb, color.rgb * vec3(0.4, 0.68, 1.0), wisps);
	c = mix(c, vec3(1.0), smoothstep(0.75, 1.0, across) * 0.7);  // the edge burns white
	float flicker = 0.93 + 0.07 * sin(TIME * 11.0 + along * 30.0);
	c *= energy * flicker;
	// the dark line down the back frames the glow, as on the reference blade
	float line = smoothstep(0.16, 0.05, across) * (1.0 - smoothstep(0.93, 1.0, along));
	ALBEDO = mix(c, back_line.rgb, line) + SPACE_GLOW * 2.2 * forming_edge(since);
}
