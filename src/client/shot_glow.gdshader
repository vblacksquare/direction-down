// A shot of light or fire in flight (ProjectileDef.glow): a hot heart in a boiling body of its own colour, thin at
// the edge, with a tail torn into tongues behind it (+Z: the shot flies to -Z). Alike for one node and for a MultiMesh of them.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;

#include "res://src/client/shot_glow.gdshaderinc"

void vertex() {
	unit = VERTEX / radius;
	seed = float(INSTANCE_ID) * 17.13;
	VERTEX = boiled(VERTEX, unit, seed, TIME);
}

void fragment() {
	vec4 fire = burning(clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), TIME);
	ALBEDO = fire.rgb;
	ALPHA = fire.a;
}
