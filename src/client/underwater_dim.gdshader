shader_type spatial;
// Under water, first pass (UnderwaterView): multiplies the picture by what the water lets through, the red going first,
// and by the net of light the waves throw on what lies under them. Drawn over the whole screen.
render_mode unshaded, blend_mul, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
#include "res://src/client/underwater.gdshaderinc"

uniform float caustics = 0.7;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

// Bright lines where bent waves meet, 0 to 1.
float light_net(vec2 p, float t) {
	p += 0.55 * vec2(sin(p.y * 1.3 + t * 0.8), sin(p.x * 1.5 - t * 0.7));
	p += 0.3 * vec2(sin(p.y * 2.9 - t * 1.1), sin(p.x * 2.6 + t * 1.3));
	float a = 1.0 - abs(sin(p.x * 1.7 + t * 0.4));
	float b = 1.0 - abs(sin(p.y * 1.9 - t * 0.5));
	return pow(max(a, b), 7.0);  // pow-checked: a and b are 1 - |sin|, from 0 to 1
}

void fragment() {
	vec3 from = to_world(SCREEN_UV, 1.0, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	vec3 to = to_world(SCREEN_UV, max(texture(depth_texture, SCREEN_UV).r, 0.000001), INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	float level = lens_level(from, TIME);
	float under = 1.0 - smoothstep(level - 0.0008, level + 0.0008, from.y);
	float way = water_length(from, to);
	vec3 through = exp(-absorb * way / max(clarity, 0.01));
	float below = surface - to.y;
	if (below > 0.0) {
		float shown = smoothstep(0.0, 0.25, below) * exp(-below * 0.5) * exp(-way * 0.12);
		through *= 1.0 + caustics * shown * light_net(to.xz * 1.4, TIME);
	}
	// The edge of the water on the lens, a thin dark line.
	float edge = 1.0 - 0.55 * (1.0 - smoothstep(0.0, 0.0025, abs(from.y - level)));
	ALBEDO = mix(vec3(1.0), through, under) * edge;
}
