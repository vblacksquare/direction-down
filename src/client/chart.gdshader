// The land on the chart table (ChartTable): the top of a table of the room's stone out of which the relief of the planet flown to
// rises. `map`: red the height (0 the lowest ground, 1 the highest), green 1 where water stands.
shader_type spatial;
render_mode cull_back, shadows_disabled;

uniform sampler2D map : filter_linear, repeat_disable, hint_default_black;
// 0: the stone lies flat, 1: the land stands.
uniform float rise = 0.0;
// Metres from the lowest ground on the table to the highest.
uniform float height = 0.3;
uniform float side = 2.5;
uniform vec3 land_color : source_color = vec3(0.16, 0.18, 0.21);
uniform vec3 high_color : source_color = vec3(0.34, 0.37, 0.42);
uniform vec3 water_color : source_color = vec3(0.03, 0.08, 0.13);
uniform vec3 light_color : source_color = vec3(0.36, 0.62, 1.0);
uniform vec3 landing_color : source_color = vec3(1.0, 0.72, 0.36);
// The landing place, in UV; below 0: none.
uniform vec2 landing = vec2(-1.0);

varying float level;

float ground(vec2 uv) {
	return textureLod(map, uv, 0.0).r;
}

void vertex() {
	vec2 texel = 1.0 / vec2(textureSize(map, 0));
	float h = ground(UV);
	level = h;
	VERTEX.y += h * height * rise;
	float step_m = side * texel.x * 2.0;
	float dx = (ground(UV + vec2(texel.x, 0.0)) - ground(UV - vec2(texel.x, 0.0))) * height * rise;
	float dz = (ground(UV + vec2(0.0, texel.y)) - ground(UV - vec2(0.0, texel.y))) * height * rise;
	NORMAL = normalize(vec3(-dx / step_m, 1.0, -dz / step_m));
}

void fragment() {
	vec4 at = texture(map, UV);
	float wet = smoothstep(0.35, 0.65, at.g) * smoothstep(0.0, 0.6, rise);
	vec3 col = mix(land_color, high_color, smoothstep(0.15, 0.95, at.r) * rise);
	// Contours cut into the stone, finer than a pixel fades out.
	float bands = at.r * 9.0;
	float line = 1.0 - smoothstep(0.0, max(fwidth(bands) * 1.5, 0.04), abs(fract(bands + 0.5) - 0.5));
	col *= 1.0 - 0.45 * line * rise * (1.0 - smoothstep(0.25, 0.6, fwidth(bands)));
	// The shore: a pale rim where the land meets the water.
	float shore = 1.0 - smoothstep(0.0, 0.22, abs(at.g - 0.5));
	col = mix(col, water_color, wet);
	ALBEDO = col;
	ROUGHNESS = mix(0.92, 0.18, wet);
	METALLIC = 0.0;
	vec3 glow = light_color * (shore * 0.22 * rise + wet * 0.025);
	if (landing.x >= 0.0) {
		float off = length(UV - landing) * side;
		float ring = 1.0 - smoothstep(0.012, 0.022, abs(off - 0.09));
		float dot_in = 1.0 - smoothstep(0.022, 0.032, off);
		float breath = 0.75 + 0.25 * sin(TIME * 1.6);
		glow += landing_color * max(ring, dot_in) * 1.6 * breath * smoothstep(0.6, 1.0, rise);
	}
	EMISSION = glow;
}
