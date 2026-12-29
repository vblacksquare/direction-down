shader_type spatial;
// The leaves high on the roots, the moss that hangs from them and the ferns at their feet (roots_view.gd): flat cards
// cut into many small leaves. COLOR.r: a tone of the card, COLOR.g: 0 leaves, 0.5 a fern's frond, 1 a hanging card
// whose strands thin out downward; COLOR.b: how high in its mass the card stands (0 the shaded underside, 1 the top).
// The vertex normal points out of the mass the card belongs to, so a whole crown is lit as one rounded body.

render_mode cull_disabled;

uniform vec3 leaf_dark : source_color = vec3(0.13, 0.2, 0.15);
uniform vec3 leaf_lit : source_color = vec3(0.33, 0.43, 0.27);

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/weather_surface.gdshaderinc"
#include "res://src/client/painted_light.gdshaderinc"

varying vec3 world_pos;
varying vec3 world_nrm;
varying float mist;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// A slow stir, more at the free end of what hangs.
	float sway = sin(TIME * 0.7 + world_pos.x * 0.19 + world_pos.z * 0.23) * mix(0.1, 0.3, UV.y * step(0.75, COLOR.g));
	float held = COLOR.g > 0.25 && COLOR.g < 0.75 ? 0.25 * UV.y : 1.0;
	VERTEX.x += sway * held;
	VERTEX.z += sway * 0.6 * held;
	mist = low_mist_at(world_pos, CAMERA_POSITION_WORLD);
}

void fragment() {
	// No card is ever seen as a line: one turned edge-on to the eye gives way, in a grain.
	vec3 face = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	float seen = abs(dot(face, VIEW));
	float shade;
	if (COLOR.g > 0.75) {
		if (smoothstep(0.08, 0.34, seen) < hash12(floor(UV * 90.0))) {
			discard;
		}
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
	} else if (COLOR.g > 0.25) {
		// A frond: a midrib and leaflets that slant toward the tip and shorten to a point.
		float out_by = abs(UV.x - 0.5) * 2.0;
		float taper = smoothstep(0.0, 0.2, UV.y) * (1.0 - UV.y * UV.y);
		float leaflet = abs(fract(UV.y * 11.0 - out_by * 1.6 + COLOR.r) - 0.5) * 2.0;
		if (out_by > 0.07 && (out_by > taper || leaflet > 0.82 - out_by * 0.35)) {
			discard;
		}
		shade = 0.45 + 0.55 * UV.y;
	} else {
		if (smoothstep(0.12, 0.45, seen) < hash12(floor(UV * 70.0))) {
			discard;
		}
		// Leaves: one in most cells of a shifted grid, a pointed oval turned its own way; none toward the card's rim.
		vec2 p = UV * 6.0;
		float found = -1.0;
		for (int j = -1; j <= 0; j++) {
			for (int i = -1; i <= 0; i++) {
				vec2 cell = floor(p) + vec2(float(i), float(j));
				float h = hash12(cell + COLOR.r * 57.0);
				vec2 mid = cell + 0.5 + vec2(hash12(cell + 3.0), hash12(cell + 11.0)) * 0.6 - 0.3 + 0.5;
				vec2 d = p - mid;
				float a = h * 6.283;
				d = vec2(d.x * cos(a) - d.y * sin(a), d.x * sin(a) + d.y * cos(a));
				float out_by = length((mid / 6.0) - 0.5) * 2.0;
				if (abs(d.y) < (0.78 - d.x * d.x * 0.85) && h > smoothstep(0.72, 1.12, out_by)) {
					found = h;
				}
			}
		}
		if (found < 0.0) {
			discard;
		}
		shade = found;
	}
	// Two or three calm tones: the underside of a mass, its flank, its top.
	float tone = floor(clamp(COLOR.b * 1.1 + (shade - 0.5) * 0.35, 0.0, 0.999) * 3.0) * 0.5;
	ALBEDO = weathered(mix(leaf_dark, leaf_lit, tone) * mix(0.9, 1.1, COLOR.r), world_pos, 1.0);
	ROUGHNESS = 0.9;
	SPECULAR = 0.0;
	// Lit as the mass it belongs to, whichever face of the card is seen.
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(world_nrm + vec3(0.0, 0.75, 0.0)), 0.0)).xyz);
	BACKLIGHT = leaf_lit * 0.4;
	ALBEDO *= 1.0 - mist;
	EMISSION = low_mist.rgb * mist;
}
