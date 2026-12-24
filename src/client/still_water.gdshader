shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled;
// Water that stands upright and does not run out (a colour of MapObjectDef.paints with an alpha below 1): the world shows
// through it, broad streaks of light sink through it slowly, and where it turns towards its edge it is pale and thick.

uniform vec4 albedo : source_color = vec4(0.5, 0.7, 0.6, 0.5);

#include "res://src/client/meadow.gdshaderinc"

varying vec3 at;
varying float turn;

void vertex() {
	at = VERTEX;
	turn = abs(NORMAL.z);
}

void fragment() {
	float sway = 0.25 * sin(at.y * 1.3 + TIME * 0.4);
	float sink = vnoise(vec2((at.x + at.z) * 1.7 + sway, at.y * 0.28 + TIME * 0.07));
	float light = 0.5 * smoothstep(0.5, 0.56, sink) + 0.5 * smoothstep(0.66, 0.72, sink);
	float edge = 1.0 - smoothstep(0.86, 0.95, turn);
	ALBEDO = albedo.rgb * (0.85 + 0.25 * light + 0.35 * edge);
	ALPHA = min(albedo.a * (0.9 + 0.2 * light + 0.35 * edge), 1.0);
	ROUGHNESS = 0.9;
	SPECULAR = 0.0;
}

void light() {
	// The same from both sides, as the light goes through it; a lamp that burns in it does not show on it.
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += LIGHT_COLOR * (0.45 + 0.27 * ATTENUATION) / PI;
	}
}
