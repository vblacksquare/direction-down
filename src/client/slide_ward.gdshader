shader_type spatial;
// The shell over a hero who cannot be hurt (slide_ward.gd): only its rim shows, with cel streaks of the slide's
// ghostly liquid running back along it, so the hero stays in plain sight.
render_mode unshaded, cull_back, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 color : source_color = vec4(0.3, 0.85, 1.0, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 1.0;

varying vec3 local;

void vertex() {
	local = VERTEX;
}

// A hard step with a one-pixel soft edge: the cel look.
float cel(float x, float edge) {
	float w = max(fwidth(x), 0.001) * 1.5;
	return smoothstep(edge - w, edge + w, x);
}

void fragment() {
	float rim = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	// Thin bands running from the front (-Z) to the back, broken up round the shell.
	float around = atan(local.x, local.y);
	float band = sin(local.z * 14.0 - TIME * 14.0 + sin(around * 3.0) * 2.0);
	float lit = cel(rim, 0.72) * 0.55 + cel(rim, 0.45) * cel(band, 0.8) * 0.45;
	ALBEDO = color.rgb;
	ALPHA = lit * strength;
}
