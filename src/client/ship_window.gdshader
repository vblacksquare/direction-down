shader_type spatial;
// The glass of the ship's dome (ShipBayView): black space, a few stars and the planet the players have left, on fire.
// Everything is infinitely far away: it is painted by the way the eye looks through the panes, not on them. The fire
// starts at the sector the ship has shot at and eats its way over the lit and the dark side alike; behind its front
// the land is black with embers in the cracks. Flat bands and clean edges, like the rest of the world.
render_mode unshaded, shadows_disabled;

#include "res://src/client/ship_window.gdshaderinc"

void fragment() {
	vec3 dir = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
	ALBEDO = ship_glass(dir, ship_sky(dir), 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))));
}
