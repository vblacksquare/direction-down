// What the weather does to the ground and to what stands on it: rain darkens it and gathers in puddles, ash (or snow)
// settles on whatever faces up. WeatherView sets these for every material at once. Needs meadow.gdshaderinc.

global uniform float weather_wet;
global uniform float weather_rain;
global uniform float weather_cover;
global uniform vec4 weather_cover_color : source_color;
global uniform float weather_wind;

// How much of the ash lies at `pos` on a surface with the world normal `nrm`: it comes in patches that grow together.
float settled(vec3 pos, float up) {
	if (weather_cover <= 0.001) {
		return 0.0;
	}
	float n = vnoise(pos.xz * 0.35 + 19.0) * 0.55 + vnoise(pos.xz * 1.9) * 0.3 + vnoise(pos.xz * 7.0) * 0.15;
	float edge = 1.0 - weather_cover;
	return smoothstep(edge - 0.18, edge + 0.18, n) * smoothstep(0.45, 0.8, up);
}

vec3 weathered(vec3 col, vec3 pos, float up) {
	col *= 1.0 - 0.3 * weather_wet;
	return mix(col, weather_cover_color.rgb, settled(pos, up) * 0.85);
}

// Where water stands on level ground (0..1).
float puddles(vec2 xz, float up) {
	if (weather_wet <= 0.001) {
		return 0.0;
	}
	float n = vnoise(xz * 0.17 + 47.0) * 0.72 + vnoise(xz * 0.8 + 3.0) * 0.28;
	return smoothstep(0.68, 0.72, n + 0.14 * weather_wet - 0.1) * smoothstep(0.965, 0.99, up) * smoothstep(0.35, 0.8, weather_wet);
}

// The slope (x, z) of the rings the rain makes on a puddle.
vec2 rain_rings(vec2 xz) {
	vec2 out_slope = vec2(0.0);
	for (int i = 0; i < 2; i++) {
		vec2 p = xz * (2.6 + float(i)) + float(i) * 13.7;
		vec2 cell = floor(p);
		float turn = TIME * 1.5 + hash12(cell + 5.0);
		float age = fract(turn);
		float n = mod(floor(turn), 251.0);
		vec2 mid = 0.3 + 0.4 * vec2(hash12(cell + n), hash12(cell + n + 71.0));
		vec2 d = fract(p) - mid;
		float r = length(d);
		float wave = sin((r - age * 0.45) * 50.0) * (1.0 - smoothstep(0.02, 0.09, abs(r - age * 0.45))) * (1.0 - age);
		out_slope += d / max(r, 0.001) * wave;
	}
	return out_slope * weather_rain;
}
