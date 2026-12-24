shader_type spatial;
// The light along the edges of a body that wears a glowing look (LookDef.glow), drawn over it. With use_vat it follows
// the vertex animation of an enemy (vat.gdshaderinc).
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://src/client/vat.gdshaderinc"

uniform vec4 glow_color : source_color = vec4(1.0);
uniform float energy = 1.0;
uniform bool use_vat = false;

void vertex() {
	if (use_vat) {
		vec3 position;
		vec3 normal;
		vec3 outline_normal;
		vat_sample(UV.x, INSTANCE_CUSTOM, position, normal, outline_normal);
		VERTEX = position;
		NORMAL = normal;
	}
	// Just off the surface, so that it does not fight with it.
	VERTEX += NORMAL * 0.008;
}

void fragment() {
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = glow_color.rgb * energy * (0.12 + 1.3 * edge * edge);
}
