// The floor of cloud under the Storm Roost: slow heaps of it seen from above, lit from inside when lightning runs
// under them. `top` 0 is the solid floor, 1 the thin rags that drift over it.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled, fog_disabled;

uniform float top = 0.0;
/** The air far off: the cloud is lost in it towards the horizon, and no edge shows. */
uniform vec3 haze : source_color = vec3(0.23, 0.285, 0.39);
uniform vec3 deep : source_color = vec3(0.2, 0.25, 0.35);
uniform vec3 crest : source_color = vec3(0.47, 0.54, 0.67);
uniform vec3 flash_color : source_color = vec3(0.66, 0.76, 1.0);
/** Up to three strokes at once: x and z of the middle, how far it reaches, how bright. */
uniform vec4 flash_a = vec4(0.0);
uniform vec4 flash_b = vec4(0.0);
uniform vec4 flash_c = vec4(0.0);
#ifdef RAGS
uniform sampler2D depth_map : hint_depth_texture, filter_linear;
#endif

/** How high the heaps stand out of the floor, metres. */
uniform float swell = 0.0;
/** Past the border of the map, this far from its middle in metres, the floor comes up by `rise` to a sea of cloud. */
uniform float map_half = 0.0;
uniform float rise = 0.0;

varying vec3 at;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float heaps(vec2 p) {
	float sum = 0.0;
	float amp = 0.55;
	for (int k = 0; k < 5; k++) {
		sum += amp * noise(p);
		p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 2.1 + 7.3;
		amp *= 0.5;
	}
	return sum;
}

float stroke(vec4 flash, vec2 p, float body) {
	if (flash.w <= 0.0) {
		return 0.0;
	}
	float d = distance(p, flash.xy) / max(flash.z, 1.0);
	return flash.w * exp(-d * d * 2.5) * (0.35 + 1.3 * body * body);
}

// The heaps at a point of the world, drifting on the wind.
float cloud(vec2 where) {
	vec2 wind = vec2(3.1, 1.2) * TIME * (1.0 + top * 1.8);
	vec2 p = (where + wind) / mix(125.0, 21.0, top);
	vec2 bent = vec2(heaps(p * 0.6 + 3.0), heaps(p * 0.6 + 11.0));
	return heaps(p + bent * 1.6);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (swell > 0.0) {
		float past = max(abs(at.x), abs(at.z)) - map_half;
		float far = distance(at.xz, CAMERA_POSITION_WORLD.xz);
		// Low heaps by the border, so that they stand over nobody.
		float tall = swell * mix(0.15, 1.0, smoothstep(20.0, 320.0, past)) * (1.0 - smoothstep(900.0, 2200.0, far));
		VERTEX.y += smoothstep(-4.0, 46.0, past) * rise + smoothstep(0.35, 0.78, cloud(at.xz)) * tall;
		at.y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	}
}

void fragment() {
	float body = cloud(at.xz);
	// Lit from one side: the slope of the heaps.
	float side = body - cloud(at.xz + mix(vec2(26.0, 17.0), vec2(4.5, 3.0), top));
	float light = clamp(smoothstep(0.3, 0.8, body) * 0.9 + side * 1.6, 0.0, 1.0);
	vec3 colour = mix(deep, crest, light);
	float flash = stroke(flash_a, at.xz, body) + stroke(flash_b, at.xz, body) + stroke(flash_c, at.xz, body);
	float far = distance(at.xz, CAMERA_POSITION_WORLD.xz);
	float lost = 1.0 - exp(-max(far - 90.0, 0.0) / 1300.0);
	lost = max(lost, smoothstep(3200.0, 5600.0, far));
	ALBEDO = mix(colour, haze, lost) + flash_color * flash * (1.0 - lost * 0.6);
#ifdef RAGS
	// Thin where they meet the rock.
	float depth = textureLod(depth_map, SCREEN_UV, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float soft = clamp((-behind.z / behind.w + VERTEX.z) / 2.5, 0.0, 1.0);
	// Paler and sharper than the floor, so that they are seen to move over it.
	ALBEDO = mix(ALBEDO, crest * 1.35 + flash_color * flash, smoothstep(0.45, 0.75, body) * (0.55 + side * 2.0) * (1.0 - lost));
	ALPHA = smoothstep(0.38, 0.66, body) * 0.92 * soft * (1.0 - lost);
#endif
}
