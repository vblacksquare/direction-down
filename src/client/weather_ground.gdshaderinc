// How far down the sky reaches at a spot: the top of the ground, of what stands on it, or of the water (WeatherFall).

uniform sampler2D top_tex : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D water_tex : filter_nearest, repeat_disable, hint_default_black;
// Half the side of the known world, metres; 0: nothing is known, all of it lies at the bottom.
uniform float top_half = 0.0;

float sky_floor(vec2 xz) {
	if (max(abs(xz.x), abs(xz.y)) >= top_half) {
		return -1000.0;
	}
	float top = textureLod(top_tex, (xz + top_half) / (top_half * 2.0), 0.0).r;
	float water = textureLod(water_tex, (xz + top_half + 0.5) / (top_half * 2.0 + 1.0), 0.0).r;
	return max(top, water);
}
