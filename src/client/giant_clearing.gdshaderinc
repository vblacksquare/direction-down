// A giant drawn open where it would cover the screen (GiantClearing): what of it lies between the camera and the hero,
// or near the camera, is left out, as grass is (view_clearing.gdshaderinc). Shared by the burning body and its ink
// outline. The ink is the back faces pushed out, so whatever is cut out of the body in front would show them black:
// it opens wider than the body does.

#include "res://src/client/view_clearing.gdshaderinc"

// Metres the ink's ball round the camera reaches past the body's: the back of what was cut lies that much further.
const float INK_PAST = 2.6;

// How wide round its middle and how tall the body's bulk is, in the model's own units.
uniform float core_radius = 0.0;
uniform float core_height = 0.0;

// 0 with the camera in the bulk of the body, 1 well outside of it.
varying flat float giant_outside;
// Metres from the camera to the bulk, when that bulk is between the camera and the hero; else 0.
varying flat float giant_before;

// For vertex(), which fills the two varyings with x and y of this.
vec2 giant_stands(mat4 model, vec3 camera) {
	vec3 foot = model[3].xyz;
	float size = length(model[0].xyz);
	float radius = core_radius * size;
	vec2 to_camera = camera.xz - foot.xz;
	float out_by = max(length(to_camera) - radius, max(camera.y - foot.y - core_height * size, foot.y - camera.y));
	float before = 0.0;
	if (view_hero.w > 0.0) {
		vec2 way = view_hero.xz - camera.xz;
		float share = clamp(dot(-to_camera, way) / max(dot(way, way), 0.01), 0.0, 1.0);
		if (length(to_camera + way * share) < radius + view_hero_zone.y) {
			before = max(out_by, clear_edge);
		}
	}
	return vec2(smoothstep(0.0, 1.0, out_by), before);
}

// True for a pixel of the ink to discard. `view_pos`: VERTEX in fragment().
bool giant_ink_cut(vec3 view_pos, vec2 pixel, mat4 view) {
	float shown = min(giant_outside, clearing_shown(view_pos, view, clear_radius + INK_PAST, clear_edge + INK_PAST));
	if (giant_before > 0.0) {
		// Behind the hole in the body, however far behind: by the line this pixel is seen along.
		shown = min(shown, clearing_shown(normalize(view_pos) * giant_before, view, 0.0, 0.001));
	}
	return shown <= dither(pixel);
}
