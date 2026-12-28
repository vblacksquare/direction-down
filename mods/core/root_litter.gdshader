shader_type spatial;
// What lies on the floor of the forest of the great roots (roots_view.gd): patches draped on the ground, with ragged
// edges. UV runs across a patch from 0 to 1; COLOR.r: 0 a cushion of moss, 0.5 a drift of fallen leaves, 1 an old
// flagstone; COLOR.g: a tone.

render_mode cull_disabled;

uniform vec3 cushion_color : source_color = vec3(0.2, 0.285, 0.14);
uniform vec3 leaf_brown : source_color = vec3(0.27, 0.21, 0.13);
uniform vec3 leaf_pale : source_color = vec3(0.38, 0.33, 0.19);
uniform vec3 stone_color : source_color = vec3(0.31, 0.3, 0.255);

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
	float far_out = length(UV - 0.5) * 2.0
			+ (vnoise(world_pos.xz * 0.9) - 0.5) * 0.8 + (vnoise(world_pos.xz * 3.1) - 0.5) * 0.35;
	vec3 col;
	if (COLOR.r > 0.75) {
		// A flag of the ancients: cracked, moss coming in from its sides.
		vec2 q = abs(UV - 0.5) * 2.0;
		float rim = max(max(q.x, q.y), (q.x + q.y) * 0.56) + (vnoise(world_pos.xz * 4.0) - 0.5) * 0.08;
		col = stone_color * mix(0.86, 1.1, COLOR.g) * mix(0.9, 1.06, smoothstep(0.3, 0.7, vnoise(world_pos.xz * 0.9)));
		float crack = abs(vnoise(world_pos.xz * 0.8 + COLOR.g * 9.0) - 0.5);
		col *= mix(0.8, 1.0, smoothstep(0.0, 0.022, crack));
		// Damp has lain on it in broad stains, and grit in its pits.
		col *= mix(0.82, 1.08, smoothstep(0.3, 0.68, vnoise(world_pos.xz * 1.9 + 31.0)));
		col *= 0.93 + 0.14 * vnoise(world_pos.xz * 11.0);
		// The groove cut round inside its edge, as on the stone of the towers.
		col *= 1.0 - 0.2 * (1.0 - smoothstep(0.015, 0.035, abs(rim - 0.74)));
		col *= mix(1.0, 0.72, smoothstep(0.86, 0.98, rim));
		float creeping = smoothstep(0.82, 1.04, rim + (vnoise(world_pos.xz * 0.9) - 0.5) * 1.15
			+ (vnoise(world_pos.xz * 5.0) - 0.5) * 0.3);
		col = mix(col, cushion_color, creeping * 0.9);
	} else if (COLOR.r < 0.25) {
		if (far_out > 0.85) {
			discard;
		}
		col = cushion_color * mix(0.86, 1.1, smoothstep(0.2, 0.8, vnoise(world_pos.xz * 1.7))) * mix(0.9, 1.1, COLOR.g);
		// Fine tufts, on a grid turned off the other so neither shows.
		vec2 turned = vec2(world_pos.x * 0.8 - world_pos.z * 0.6, world_pos.x * 0.6 + world_pos.z * 0.8);
		col *= 0.93 + 0.14 * vnoise(turned * 9.0);
		col *= mix(1.0, 0.86, smoothstep(0.55, 0.85, far_out));
	} else {
		// Single leaves, thick in the middle of the drift and scattered toward its edge.
		vec2 p = world_pos.xz * 8.0;
		float found = -1.0;
		for (int j = -1; j <= 0; j++) {
			for (int i = -1; i <= 0; i++) {
				vec2 cell = floor(p) + vec2(float(i), float(j));
				float h = hash12(cell);
				vec2 mid = cell + 0.5 + vec2(hash12(cell + 3.0), hash12(cell + 11.0)) * 0.6 - 0.3 + 0.5;
				vec2 d = p - mid;
				float a = h * 6.283;
				d = vec2(d.x * cos(a) - d.y * sin(a), d.x * sin(a) + d.y * cos(a));
				if (abs(d.y) < (0.52 - d.x * d.x * 0.9) && h > smoothstep(0.1, 1.0, far_out)) {
					found = hash12(cell + 29.0);
				}
			}
		}
		if (found < 0.0) {
			discard;
		}
		col = mix(leaf_brown, leaf_pale, found) * mix(0.9, 1.1, COLOR.g);
	}
	ALBEDO = weathered(col, world_pos, 1.0) * (1.0 - mist);
	ROUGHNESS = 0.92;
	SPECULAR = 0.0;
	EMISSION = low_mist.rgb * mist;
}
