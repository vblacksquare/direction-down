shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// The circle a player lays on the ground for an ability (ZoneAim): a clear disc with a bright rim, bent over the terrain,
// and a low curtain of light standing on the rim, which shows it from the side and over the grass.
// Mesh (ZoneAim._mesh): of radius 1; UV.x: share of the radius, UV.y: height in the curtain, 0 on the ground.

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/ground_blend.gdshaderinc"

uniform vec3 color : source_color = vec3(0.35, 0.85, 1.0);
uniform float radius = 14.0;
// How far its middle is over the terrain, metres: on top of a block.
uniform float lift = 0.0;
uniform float curtain = 1.6;
uniform float strength = 1.0;

const float RIM_WIDTH = 0.3;  // metres

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX * vec3(radius, 1.0, radius), 1.0)).xyz;
	if (ground_size > 0.0) {
		at.y = textureLod(ground_height, (at.xz + vec2(ground_origin)) / ground_size, 0.0).r + lift;
	}
	at.y += 0.12 + UV.y * curtain;
	vec3 seen = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	// A little towards the eye, or the ground would show through between the corners.
	seen *= 1.0 - min(0.004 + 0.03 / max(length(seen), 0.5), 0.05);
	POSITION = PROJECTION_MATRIX * vec4(seen, 1.0);
}

void fragment() {
	float from_edge = (1.0 - UV.x) * radius;
	// Never thinner than a pixel or two, however far away it is.
	float width = max(RIM_WIDTH, fwidth(from_edge) * 2.0);
	float rim = 1.0 - smoothstep(width * 0.6, width, from_edge);
	float lit = max(0.13, rim);
	if (UV.y > 0.0) {
		// Antialiasing reads UV.y past the top of the curtain, too: pow() of a number below zero is NaN with Direct3D.
		lit = 0.55 * pow(clamp(1.0 - UV.y, 0.0, 1.0), 2.0);
	}
	ALBEDO = color * mix(1.0, 2.2, rim);
	ALPHA = lit * strength;
}
