shader_type spatial;
// The hero's hair: cel shaded in the hair colour, its roots ghostly. UV.x is how far down its lock a point
// is, 0 at the scalp to 1 at the tip (tools/blender/hero.py, _root_gradient): near the scalp the hair turns
// ghost cyan and glows, and a slow ripple runs down the locks.
#include "res://src/client/toon_light.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform bool use_vertex_color = true;
uniform vec4 ghost_color : source_color = vec4(0.3, 0.85, 1.0, 1.0);
// How far down the lock the ghost colour reaches (in lock lengths), and how brightly the roots glow.
uniform float root_reach = 0.3;
uniform float root_glow = 0.4;

void fragment() {
	vec3 c = albedo.rgb;
	if (use_vertex_color) {
		c *= COLOR.rgb;
	}
	float t = UV.x;
	// 1 at the scalp, falling to 0 along the lock, in a few soft cel steps rather than a smooth ramp
	float root = 1.0 - smoothstep(0.0, root_reach, t);
	root = floor(root * 5.0 + 0.5) / 5.0 * 0.5 + root * 0.5;
	float ripple = 0.8 + 0.2 * sin(t * 26.0 - TIME * 2.4);
	ALBEDO = mix(c, ghost_color.rgb * vec3(0.04, 0.16, 0.22), root * 0.9);
	EMISSION = ghost_color.rgb * root_glow * root * root * ripple;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
