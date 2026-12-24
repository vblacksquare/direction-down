// The seams of the Walker's hull lit by overdrive (WalkerRig): a pass over its dark surface that adds light only where
// that shows between the armour plates and in the slits of the pack on its back. The masks go by the model at rest.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(0.55, 0.88, 1.0, 1.0);

varying vec3 rest;

void vertex() {
	rest = VERTEX;
}

void fragment() {
	// The hull under the plates: a ring round the middle, above its belly and below the turret.
	float out_from_middle = length(vec2(rest.x, rest.z / 1.06));
	float hull = step(0.36, out_from_middle) * step(out_from_middle, 0.66) * step(0.69, rest.y) * step(rest.y, 1.15);
	float slits = step(0.775, rest.z) * step(abs(rest.x), 0.12) * step(0.77, rest.y) * step(rest.y, 0.9);
	// A pulse that runs from the belly up.
	float wave = 0.75 + 0.25 * sin(rest.y * 26.0 - TIME * 9.0);
	ALBEDO = tint.rgb * max(hull, slits) * amount * wave * 1.7;
}
