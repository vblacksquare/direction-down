shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled, fog_disabled;
// The light a teammate comes out of on the lobby's stage (LobbyFigure): brightest at the floor, gone before the top
// and thinned to nothing at its sides, so that it hides nobody beside it.

uniform vec3 tint : source_color;
uniform float bright = 0.0;
uniform float tall = 2.2;

varying float up;

void vertex() {
	up = VERTEX.y / tall + 0.5;
}

void fragment() {
	float facing = abs(dot(NORMAL, VIEW));
	ALBEDO = tint;
	ALPHA = bright * facing * facing * pow(clamp(1.0 - up, 0.0, 1.0), 1.6);
}
