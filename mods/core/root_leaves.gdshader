shader_type spatial;
// The leaves high on the roots and the moss that hangs from them (roots_view.gd): flat cards cut into many small
// leaves. COLOR.r: a tone of the card, COLOR.g: 1 on a hanging card, whose strands thin out downward.

render_mode cull_disabled;

uniform vec3 leaf_dark : source_color = vec3(0.055, 0.13, 0.095);
uniform vec3 leaf_lit : source_color = vec3(0.17, 0.33, 0.21);

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/weather_surface.gdshaderinc"
#include "res://src/client/painted_light.gdshaderinc"

varying vec3 world_pos;
varying float mist;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// A slow stir, more at the free end of what hangs.
	float sway = sin(TIME * 0.7 + world_pos.x * 0.19 + world_pos.z * 0.23) * mix(0.1, 0.3, UV.y * COLOR.g);
	VERTEX.x += sway;
	VERTEX.z += sway * 0.6;
	mist = low_mist_at(world_pos, CAMERA_POSITION_WORLD);
}

void fragment() {
	float shade;
	if (COLOR.g > 0.5) {
		// Strands: narrow ragged tongues, each ending at its own height.
		float column = UV.x * 26.0;
		float wander = (vnoise(vec2(column * 0.3, UV.y * 7.0 + COLOR.r * 40.0)) - 0.5) * 1.4;
		float id = floor(column + wander);
		float reach = 0.25 + 0.75 * hash12(vec2(id, COLOR.r * 91.0));
		float across = abs(fract(column + wander) - 0.5) * 2.0;
		float width = (1.0 - UV.y / reach) * (0.45 + 0.55 * vnoise(vec2(id * 3.1, UV.y * 30.0)));
		if (UV.y > reach || across > width || abs(UV.x - 0.5) > 0.47) {
			discard;
		}
		shade = 0.35 + 0.65 * vnoise(vec2(id * 7.3, UV.y * 9.0));
	} else {
		// Leaves: one in most cells of a shifted grid, a pointed oval turned its own way; none toward the card's rim.
		vec2 p = UV * 7.0;
		float found = -1.0;
		for (int j = -1; j <= 0; j++) {
			for (int i = -1; i <= 0; i++) {
				vec2 cell = floor(p) + vec2(float(i), float(j));
				float h = hash12(cell + COLOR.r * 57.0);
				vec2 mid = cell + 0.5 + vec2(hash12(cell + 3.0), hash12(cell + 11.0)) * 0.6 - 0.3 + 0.5;
				vec2 d = p - mid;
				float a = h * 6.283;
				d = vec2(d.x * cos(a) - d.y * sin(a), d.x * sin(a) + d.y * cos(a));
				float out_by = length((mid / 7.0) - 0.5) * 2.0;
				if (abs(d.y) < (0.66 - d.x * d.x * 0.85) && h > smoothstep(0.6, 1.05, out_by)) {
					found = h;
				}
			}
		}
		if (found < 0.0) {
			discard;
		}
		shade = found;
	}
	ALBEDO = weathered(mix(leaf_dark, leaf_lit, shade) * mix(0.8, 1.2, COLOR.r), world_pos, 1.0);
	ROUGHNESS = 0.9;
	SPECULAR = 0.0;
	// Light comes through a leaf: lit from the sky's side whichever face is seen.
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	BACKLIGHT = leaf_lit * 0.35;
	ALBEDO *= 1.0 - mist;
	EMISSION = low_mist.rgb * mist;
}
