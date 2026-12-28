shader_type spatial;
// What lies on the floor of the forest of the great roots (roots_view.gd): patches draped on the ground, with ragged
// edges. UV runs across a patch from 0 to 1; COLOR.r: 0 a cushion of moss, 0.5 a drift of fallen leaves; COLOR.g: a tone.

render_mode cull_disabled;

uniform vec3 cushion_color : source_color = vec3(0.2, 0.285, 0.14);
uniform vec3 leaf_brown : source_color = vec3(0.27, 0.21, 0.13);
uniform vec3 leaf_pale : source_color = vec3(0.38, 0.33, 0.19);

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
	if (COLOR.r < 0.25) {
		// Solid at its heart; toward the edge it breaks into single tufts and ends in none.
		vec2 turned = vec2(world_pos.x * 0.8 - world_pos.z * 0.6, world_pos.x * 0.6 + world_pos.z * 0.8) * 11.0;
		vec2 cell = floor(turned);
		float tuft = length(fract(turned) - 0.5 - (vec2(hash12(cell), hash12(cell + 7.0)) - 0.5) * 0.3);
		float thick = 1.0 - smoothstep(0.25, 0.95, far_out);
		if (thick < 0.98 && (hash12(cell + 19.0) > thick || tuft > 0.5)) {
			discard;
		}
		// Deep green in its hollows, yellowed on its humps.
		float hump = vnoise(world_pos.xz * 2.3) * 0.65 + vnoise(world_pos.xz * 6.0) * 0.35;
		col = cushion_color * mix(0.72, 1.0, smoothstep(0.3, 0.45, hump)) * mix(0.9, 1.1, COLOR.g);
		col = mix(col, cushion_color * vec3(1.45, 1.3, 0.85), smoothstep(0.62, 0.72, hump));
		col *= 0.9 + 0.2 * hash12(cell + 41.0);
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
