shader_type spatial;
// The stone and old metal of the Threshold: the models' own flat colours, weathered by where they stand. Soot runs down
// the walls, pale dust lies on what faces up, and what hangs under the decks goes into the dark the deeper it is.
render_mode cull_back;

#define SOFT_LIGHT
#include "res://src/client/painted_light.gdshaderinc"

uniform vec4 albedo : source_color = vec4(0.45, 0.47, 0.51, 1.0);
uniform vec3 dust : source_color = vec3(0.5, 0.49, 0.48);
uniform vec3 deep : source_color = vec3(0.045, 0.05, 0.08);
uniform float metal = 0.0;

varying vec3 at;
varying vec3 facing;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float broad = noise3(at * 0.33);
	vec3 c = albedo.rgb * COLOR.rgb;
	c *= 0.84 + 0.24 * broad + 0.08 * noise3(at * 1.9);
	float wall = 1.0 - abs(facing.y);
	float soot = smoothstep(0.5, 0.78, noise3(vec3(at.x * 1.1, at.y * 0.14, at.z * 1.1)));
	c *= 1.0 - 0.24 * wall * soot;
	c = mix(c, dust, smoothstep(0.7, 0.97, facing.y) * smoothstep(0.38, 0.72, broad) * 0.3);
	c = mix(c, deep, clamp((-at.y - 4.0) / 42.0, 0.0, 1.0) * 0.85);
	ALBEDO = c;
	ROUGHNESS = mix(0.96, 0.6, metal);
	METALLIC = metal * 0.35;
	SPECULAR = 0.15;
}
