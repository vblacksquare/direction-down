// A curtain of rain far off under its own cloud: broad shafts of heavier rain, a slant given by the wind, and the dark
// head of the cloud that lightning lights from inside. An arc of a wall round the map; UV runs along it and up it.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 colour : source_color = vec3(0.17, 0.21, 0.29);
uniform vec3 haze : source_color = vec3(0.23, 0.285, 0.39);
uniform vec3 flash_color : source_color = vec3(0.66, 0.76, 1.0);
/** Up to three strokes at once: x and z of the middle, how far it reaches, how bright. */
uniform vec4 flash_a = vec4(0.0);
uniform vec4 flash_b = vec4(0.0);
uniform vec4 flash_c = vec4(0.0);
/** The length of the arc and the height of the curtain, metres, and what tells one curtain from another. */
uniform float wide = 200.0;
uniform float tall = 240.0;
uniform float seed = 0.0;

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

float stroke(vec4 flash, vec2 p, float body) {
	if (flash.w <= 0.0) {
		return 0.0;
	}
	float d = distance(p, flash.xy) / max(flash.z * 1.4, 1.0);
	return flash.w * exp(-d * d * 2.5) * (0.2 + body);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float along = UV.x * wide;
	float up = UV.y * tall;
	// The rain leans with the wind: what is high up is further along.
	float leaning = along - up * 0.35;
	float shafts = smoothstep(0.25, 0.8, noise(vec2(leaning / 38.0 + seed, 0.5)) * 0.7 + noise(vec2(leaning / 13.0, seed)) * 0.3);
	float falling = noise(vec2(leaning / 5.0, (up + TIME * 34.0) / 55.0 + seed));
	// The cloud it falls from: heaps with a ragged underside, across the upper third, hardly darker than the sky.
	vec2 drift = vec2(TIME * 2.5, 0.0);
	float heap = noise((vec2(along, up * 2.2) + drift) / 90.0 + seed * 7.0) * 0.7 + noise((vec2(along, up * 1.6) + drift) / 31.0) * 0.3;
	float head = smoothstep(0.45, 0.82, UV.y + (heap - 0.5) * 0.4) * smoothstep(1.0, 0.72, UV.y + (0.5 - heap) * 0.3);
	float ends = smoothstep(0.0, 0.22, UV.x) * smoothstep(1.0, 0.78, UV.x);
	float rain = shafts * (0.82 + 0.18 * falling) * (1.0 - smoothstep(0.62, 0.78, UV.y)) * smoothstep(0.0, 0.08, UV.y);
	float alpha = max(rain * 0.62, head * (0.22 + 0.45 * heap)) * ends;
	float far = distance(at.xz, CAMERA_POSITION_WORLD.xz);
	float lost = 1.0 - exp(-max(far - 250.0, 0.0) / 2600.0);
	float flash = stroke(flash_a, at.xz, heap) + stroke(flash_b, at.xz, heap) + stroke(flash_c, at.xz, heap);
	vec3 body = mix(colour, colour * (0.9 + heap * 0.7), head);
	ALBEDO = mix(body, haze, lost) + flash_color * flash * mix(0.1, 0.38, head) * (1.0 - lost * 0.5);
	ALPHA = alpha * (1.0 - lost * 0.45);
}
