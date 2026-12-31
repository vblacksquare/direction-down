shader_type spatial;
// The glass of the ship on its way to the Threshold: its own stars and the planet left burning, and ahead, among them,
// the black hole (ShipBayView.LOOK "window_approach" makes it grow as the ship comes near).
render_mode unshaded, shadows_disabled;

#include "res://src/client/ship_window.gdshaderinc"
#include "res://mods/core/threshold_hole_look.gdshaderinc"

// Radii of the shadow from the hole's middle: where its picture begins to give way to the ship's own sky, and where it
// has wholly done so (the disk reaches about five).
const float OWN_FROM = 4.0;
const float OWN_TO = 7.6;

void fragment() {
	vec3 dir = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
	float theta = acos(clamp(dot(dir, hole_dir), -1.0, 1.0));
	// Looked at everywhere, so that the widths it takes off the screen are right at its rim too.
	vec3 hole = through_dome(hole_look(dir, vec3(0.0), 0.0));
	vec3 behind = mix(ship_sky(dir), hole, 1.0 - smoothstep(OWN_FROM, OWN_TO, theta / radius));
	ALBEDO = ship_glass(dir, behind, 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))));
}
