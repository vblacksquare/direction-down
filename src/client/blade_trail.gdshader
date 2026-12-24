shader_type spatial;
// The ribbon a striking blade leaves (see blade_trail.gd). UV.x: 1 where the blade is now, 0 where the ribbon
// ends; UV.y: 0 at the blade's base, 1 at its point.
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 color : source_color = vec4(0.35, 0.75, 1.0, 1.0);
uniform vec4 core : source_color = vec4(0.95, 0.99, 1.0, 1.0);
uniform float energy = 1.4;

void fragment() {
	float edge = smoothstep(0.0, 0.9, UV.y);  // the point draws the arc, the base barely shows
	float age = UV.x * UV.x;
	float line = smoothstep(0.8, 0.97, UV.y) * UV.x;
	ALBEDO = mix(color.rgb, core.rgb, max(line, age * edge * 0.6)) * energy;
	ALPHA = clamp(age * edge * 0.55 + line * 0.6, 0.0, 1.0);
}
