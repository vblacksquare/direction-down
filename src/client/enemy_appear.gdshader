shader_type spatial;
// The ground splitting under an enemy that comes up out of it (EnemyAppearFx): one flat patch each, bent over the
// terrain (its height is read from a texture, as ground_mark.gdshader does), with cracks running out from the middle
// and a dim cold light in them that dies before they close.
// Mesh: a square from -1 to 1 in x and z. Instance: basis x the patch's half side, origin the spot. INSTANCE_CUSTOM:
// born on the clock `now`, seconds it lasts, 1 to lie flat at its own height (on a rock or a ruin), a random number.
render_mode cull_disabled, blend_mix, depth_draw_never, specular_disabled, shadows_disabled, skip_vertex_transform;

uniform float now = 0.0;
uniform sampler2D ground_height : filter_linear, repeat_disable;
uniform float ground_origin = 0.5;
uniform float ground_size = 0.0;
uniform vec3 glow : source_color = vec3(0.24, 0.55, 1.0);

varying float age;  // seconds
varying float life;
varying float seed;

float node_height(ivec2 p) {
	return texelFetch(ground_height, clamp(p, ivec2(0), ivec2(int(ground_size) - 1)), 0).r;
}

// The ground as its triangles are (LevelGenerator.triangle_height).
float ground_at(vec2 xz) {
	vec2 g = xz + vec2(ground_origin - 0.5);
	ivec2 i = ivec2(floor(g));
	vec2 f = fract(g);
	float a = node_height(i);
	float b = node_height(i + ivec2(1, 0));
	float c = node_height(i + ivec2(0, 1));
	float d = node_height(i + ivec2(1, 1));
	return f.x >= f.y ? a + f.x * (b - a) + f.y * (d - b) : a + f.x * (d - c) + f.y * (c - a);
}

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	age = now - INSTANCE_CUSTOM.x;
	life = max(INSTANCE_CUSTOM.y, 0.001);
	seed = INSTANCE_CUSTOM.w;
	vec3 up = vec3(0.0, 1.0, 0.0);
	if (INSTANCE_CUSTOM.z < 0.5 && ground_size > 0.0) {
		at.y = ground_at(at.xz) + 0.018;
		up = normalize(vec3(ground_at(at.xz - vec2(0.4, 0.0)) - ground_at(at.xz + vec2(0.4, 0.0)), 0.8,
				ground_at(at.xz - vec2(0.0, 0.4)) - ground_at(at.xz + vec2(0.0, 0.4))));
	} else {
		at.y += 0.02;
	}
	vec3 seen = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	// A little towards the eye, or the ground would show through between the corners.
	seen *= 1.0 - min(0.004 + 0.03 / max(length(seen), 0.5), 0.05);
	if (age < 0.0 || age >= life) {
		seen = vec3(0.0);  // nothing to draw
	}
	VERTEX = seen;
	NORMAL = (VIEW_MATRIX * vec4(up, 0.0)).xyz;
}

float hash(float x) {
	return fract(sin(x * 91.3458) * 47453.5453);
}

float wobble(float x) {
	float i = floor(x);
	float f = fract(x);
	return mix(hash(i), hash(i + 1.0), f * f * (3.0 - 2.0 * f));
}

void fragment() {
	float r = length(UV);
	float turn = atan(UV.y, UV.x);
	// The cracks run out in the first moments.
	float reach = 0.95 * (1.0 - pow(1.0 - clamp(age / 0.35, 0.0, 1.0), 3.0));
	float line = 0.0;
	float near = 0.0;
	const int SPOKES = 7;
	for (int i = 0; i < SPOKES; i++) {
		float k = float(i) + seed * 31.0;
		float heading = (float(i) + hash(k) * 0.7) * TAU / float(SPOKES);
		float long_as = 0.45 + 0.55 * hash(k + 5.0);
		// Jagged: the angle wavers along the way.
		float off = turn - heading + (wobble(r * 9.0 + k) - 0.5) * 0.8 * (0.35 + r);
		off = atan(sin(off), cos(off));
		float far = abs(off) * r;
		float end = long_as * reach;
		float wide = 0.038 * (1.0 - clamp(r / max(end, 0.001), 0.0, 1.0)) + 0.006;
		float on = step(r, end) * step(abs(off), 1.2);
		line = max(line, on * (1.0 - smoothstep(wide * 0.5, wide, far)));
		near = max(near, on * (1.0 - smoothstep(wide, wide * 5.0, far)));
	}
	// The hole in the middle: broken earth, ragged.
	float hole = 1.0 - smoothstep(0.18, 0.4, r + 0.18 * (wobble(turn * 3.0 + seed * 20.0) - 0.5));
	hole *= step(0.001, reach);
	float left = 1.0 - smoothstep(life * 0.62, life, age);
	float light = (1.0 - smoothstep(life * 0.3, life * 0.72, age)) * smoothstep(0.0, 0.12, age);
	float a = max(max(line, hole * 0.88), near * 0.45) * left;
	ALBEDO = mix(vec3(0.052, 0.048, 0.05), vec3(0.008, 0.008, 0.012), max(line, hole * 0.5));
	float pulse = 0.8 + 0.2 * sin(age * 9.0 + r * 14.0);
	EMISSION = glow * light * pulse * (line * 0.95 * (1.0 - r * 0.6) + near * 0.07 + hole * 0.05);
	ALPHA = clamp(a * (1.0 - smoothstep(0.85, 1.0, r)), 0.0, 1.0);
	ROUGHNESS = 1.0;
}
