shader_type spatial;
// The veins of the root in the ground (roots_view.gd): UV.x goes across one, UV.y along it in metres, COLOR.r is 1 on
// the veins that run from the mother root to her knots. Those carry a slow cold pulse, drawn toward her.

uniform sampler2D bark_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 glow_color : source_color = vec3(0.42, 0.8, 1.0);
uniform float glow_energy = 0.75;

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/weather_surface.gdshaderinc"
#include "res://src/client/painted_light.gdshaderinc"

varying vec3 world_pos;
varying float mist;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	mist = low_mist_at(world_pos, CAMERA_POSITION_WORLD);
}

void fragment() {
	vec4 alb = texture(bark_albedo, vec2(UV.x * 0.5, UV.y / 6.0));
	float edge = abs(UV.x - 0.5) * 2.0;
	// Ragged at its sides: a root that surfaces, not a strip laid down.
	if (edge > 0.62 + vnoise(world_pos.xz * 1.7) * 0.55) {
		discard;
	}
	vec3 col = alb.rgb * vec3(1.15, 0.9, 0.66) * mix(0.8, 0.5, edge);
	ALBEDO = weathered(col, world_pos, 1.0);
	ROUGHNESS = 0.7;
	// Only the deep cracks along its middle are alight.
	float core = smoothstep(0.6, 0.0, edge + (vnoise(world_pos.xz * 2.3) - 0.5) * 0.7) * smoothstep(0.34, 0.14, alb.a);
	// A swell of light every dozen metres, walking against UV.y: toward the door the vein begins at.
	float pulse = pow(max(0.5 + 0.5 * sin(UV.y * 0.52 + TIME * 1.3), 0.0), 4.0);
	EMISSION = glow_color * glow_energy * core * COLOR.r * (0.22 + 0.78 * pulse);
	ALBEDO *= 1.0 - mist;
	EMISSION += low_mist.rgb * mist;
}
