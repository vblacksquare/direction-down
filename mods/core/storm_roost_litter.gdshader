// What the wind has strewn, laid over the relief: every vertex is raised by the ground under it, so a sheet of litter
// tens of metres wide neither sinks into a rise nor hangs over a hollow. Where the ground is a cliff it is left out.
shader_type spatial;
render_mode cull_disabled;

// The height of the ground, one texel a metre.
uniform sampler2D ground : filter_nearest, repeat_disable;
uniform float outer_half = 0.0;
uniform vec4 colour : source_color = vec4(1.0);

varying float steep;

void vertex() {
	vec2 g = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz + outer_half;
	ivec2 i = clamp(ivec2(floor(g)), ivec2(0), textureSize(ground, 0) - 2);
	vec2 f = clamp(g - vec2(i), 0.0, 1.0);
	float h00 = texelFetch(ground, i, 0).r;
	float h10 = texelFetch(ground, i + ivec2(1, 0), 0).r;
	float h01 = texelFetch(ground, i + ivec2(0, 1), 0).r;
	float h11 = texelFetch(ground, i + ivec2(1, 1), 0).r;
	// The same two triangles to a cell as LevelGenerator.triangle_height.
	float h = f.x >= f.y ? h00 + f.x * (h10 - h00) + f.y * (h11 - h10) : h00 + f.x * (h11 - h01) + f.y * (h01 - h00);
	steep = max(max(abs(h10 - h00), abs(h01 - h00)), max(abs(h11 - h10), abs(h11 - h01)));
	VERTEX.y += h;
}

void fragment() {
	if (steep > 0.6) {
		discard;
	}
	ALBEDO = colour.rgb * COLOR.rgb;
	ROUGHNESS = 0.95;
}
