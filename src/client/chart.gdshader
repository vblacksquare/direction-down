// The land on the chart table (ChartTable), a thing of light: the relief of the planet flown to rises over the projector.
// `map`: red the height (0 the lowest ground, 1 the highest), green 1 where water stands.
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;

uniform sampler2D map : filter_linear, repeat_disable, hint_default_black;
// 0: a flat picture, 1: the land stands.
uniform float rise = 0.0;
// Metres from the lowest ground on the table to the highest.
uniform float height = 0.3;
uniform float side = 2.5;
// The radius it is seen to.
uniform float reach = 1.6;
uniform vec3 land_color : source_color = vec3(0.16, 0.18, 0.21);
uniform vec3 high_color : source_color = vec3(0.34, 0.37, 0.42);
uniform vec3 water_color : source_color = vec3(0.03, 0.08, 0.13);
uniform vec3 light_color : source_color = vec3(0.36, 0.62, 1.0);
uniform vec3 landing_color : source_color = vec3(1.0, 0.72, 0.36);
// The landing place, in UV; below 0: none.
uniform vec2 landing = vec2(-1.0);

float ground(vec2 uv) {
	return textureLod(map, uv, 0.0).r;
}

void vertex() {
	vec2 texel = 1.0 / vec2(textureSize(map, 0));
	float h = ground(UV);
	VERTEX.y += h * height * rise;
	float step_m = side * texel.x * 2.0;
	float dx = (ground(UV + vec2(texel.x, 0.0)) - ground(UV - vec2(texel.x, 0.0))) * height * rise;
	float dz = (ground(UV + vec2(0.0, texel.y)) - ground(UV - vec2(0.0, texel.y))) * height * rise;
	NORMAL = normalize(vec3(-dx / step_m, 1.0, -dz / step_m));
}

// Ordered points a few pixels wide: the edge of the land comes apart in them instead of ending.
float grain(vec2 at) {
	return fract(52.9829189 * fract(dot(floor(at), vec2(0.06711056, 0.00583715))));
}

void fragment() {
	// Round, as the projector is: towards its rim the picture falls apart.
	vec2 off_middle = (UV - 0.5) * side;
	float rim = max(length(off_middle) / reach, max(abs(off_middle.x), abs(off_middle.y)) / (side * 0.5));
	if (grain(FRAGCOORD.xy * 0.5) < smoothstep(0.9, 1.0, rim)) {
		discard;
	}
	vec4 at = texture(map, UV);
	float wet = smoothstep(0.35, 0.65, at.g) * smoothstep(0.0, 0.6, rise);
	// Light from above and one side, in soft steps, so that the shape of the land reads.
	vec3 up = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float day = clamp(dot(up, normalize(vec3(-0.75, 0.6, 0.35))), 0.0, 1.0);
	vec3 col = mix(land_color, high_color, smoothstep(0.1, 1.0, at.r) * 0.75 * rise) * mix(0.35, 1.25, day);
	// Contours, finer than a pixel they fade out.
	float bands = at.r * 9.0;
	float line = 1.0 - smoothstep(0.0, max(fwidth(bands) * 1.5, 0.05), abs(fract(bands + 0.5) - 0.5));
	col += high_color * 0.4 * line * rise * (1.0 - wet) * (1.0 - smoothstep(0.25, 0.6, fwidth(bands)));
	// The shore: a pale rim where the land meets the water.
	float shore = 1.0 - smoothstep(0.0, 0.22, abs(at.g - 0.5));
	col = mix(col, water_color, wet) + high_color * shore * 0.4 * rise;
	// A grid under everything, and a slow bright line that runs over the picture.
	vec2 cells = abs(fract(off_middle * 4.0) - 0.5);
	vec2 wide = fwidth(off_middle * 4.0);
	float net = 1.0 - min(smoothstep(0.0, wide.x * 1.5, 0.5 - cells.x), smoothstep(0.0, wide.y * 1.5, 0.5 - cells.y));
	col += light_color * net * mix(0.16, 0.07, rise);
	float sweep = fract(off_middle.y / side - TIME * 0.07);
	col *= 1.0 + 0.35 * smoothstep(0.96, 1.0, sweep);
	if (landing.x >= 0.0) {
		float off = length(UV - landing) * side;
		float ring = 1.0 - smoothstep(0.012, 0.022, abs(off - 0.09));
		float dot_in = 1.0 - smoothstep(0.022, 0.032, off);
		float breath = 0.75 + 0.25 * sin(TIME * 1.6);
		col = mix(col, landing_color * 1.1 * breath, max(ring, dot_in) * smoothstep(0.6, 1.0, rise));
	}
	ALBEDO = col;
}
