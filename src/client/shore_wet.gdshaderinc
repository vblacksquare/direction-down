// The wet strip on the ground just over the water, and what the sea of a tide has left wet (TerrainView, TideView).
// Needs meadow.gdshaderinc.

// r: ground height, g: its slope, b: height of the water here or far below; one texel per metre.
uniform sampler2D shore_tex : filter_linear, repeat_disable, hint_default_black;
// Half the side of the mapped world, metres; 0: no map.
uniform float shore_half = 0.0;
// The height the sea has stood at lately; far below the ground where there is none.
uniform float sea_mark = -1000.0;

// How high the ground at `pos` stands over the water, its line made ragged; below zero: under it.
float shore_above(vec3 pos) {
	float level = sea_mark;
	if (max(abs(pos.x), abs(pos.z)) < shore_half) {
		level = max(level, textureLod(shore_tex, (pos.xz + shore_half + 0.5) / (shore_half * 2.0 + 1.0), 0.0).b);
	}
	return pos.y - level - (vnoise(pos.xz * 2.3) - 0.5) * 0.08 - (vnoise(pos.xz * 0.6 + 5.0) - 0.5) * 0.09;
}

// How wet the ground at `pos` is (0..1); under water it is wet through.
float shore_wetness(vec3 pos) {
	return 1.0 - smoothstep(0.05, 0.15, shore_above(pos));
}
