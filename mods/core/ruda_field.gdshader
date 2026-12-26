shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// The shell of the field round the mage in which shots fly at half speed (ruda_wake.gd): next to nothing seen through it,
// a net of veins that shows at its rim, and a thin line of blood where it meets the ground. A sphere of radius 1.

#include "ruda_common.gdshaderinc"

uniform float time = 0.0;
uniform float strength = 1.0;

varying vec3 out_of;
varying vec3 at;

void vertex() {
	out_of = VERTEX;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 way = vec2(atan(out_of.z, out_of.x) / TAU * 4.0, out_of.y);
	float veins = smoothstep(0.55, 0.85, texture(noise, way + vec2(time * 0.012, time * 0.02)).b);
	float rim = pow(max(1.0 - abs(dot(NORMAL, VIEW)), 0.0), 4.0);
	float line = 1.0 - smoothstep(0.03, 0.16, abs(at.y - ground_at(at)));
	ALBEDO = blood_color(0.5 + 0.4 * line, 0.0);
	ALPHA = clamp(veins * (0.03 + 0.22 * rim) + 0.10 * rim + 0.45 * line, 0.0, 0.5) * strength;
}
