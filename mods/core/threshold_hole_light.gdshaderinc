// The light of what hangs far off the Threshold and of what drifts there (threshold_hole_thing.gdshader,
// threshold_debris.gdshader): the warm of the disk from the hole's side, cold from above, and the dust of the way between.
// Their vertex colour is the stone or the metal; its alpha, how much of it still glows.

// The way to the hole.
uniform vec3 hole_dir = vec3(0.0, 0.28, -0.96);
uniform float dusk = 0.0;
uniform float calm = 0.0;
uniform float boost = 0.0;

vec3 warm_light() {
	vec3 warm = mix(vec3(1.0, 0.56, 0.24), vec3(0.72, 0.17, 0.05), smoothstep(0.1, 0.75, dusk));
	return warm * (1.0 + 0.5 * boost) * (1.0 - 0.8 * smoothstep(0.55, 0.95, dusk)) * (1.0 - 0.45 * calm);
}

// `n`: the face's way, `ray`: from the eye to the point, both in the world; `dist` metres.
vec3 lit(vec4 paint, vec3 n, vec3 ray, float dist) {
	vec3 warm = warm_light();
	float facing = dot(n, hole_dir);
	// Banded, as the light of the world is.
	float key = smoothstep(-0.04, 0.14, facing) * (0.6 + 0.4 * smoothstep(0.45, 0.6, facing));
	vec3 cold = vec3(0.13, 0.22, 0.42) * clamp(0.55 + 0.55 * n.y, 0.0, 1.0) + vec3(0.03, 0.045, 0.085);
	cold *= 1.0 - 0.8 * smoothstep(0.55, 0.95, dusk);
	vec3 col = paint.rgb * (warm * key * 2.7 + cold * 1.5);
	// What stands before the disk is edged by it.
	float toward = max(dot(ray, hole_dir), 0.0);
	float edge = pow(1.0 - clamp(abs(dot(n, ray)), 0.0, 1.0), 2.5);
	col += warm * edge * pow(toward, 3.0) * 0.42;
	col += paint.a * paint.a * warm * vec3(1.25, 0.62, 0.3);
	// The dust between: it glows towards the hole and is night elsewhere.
	vec3 haze = mix(vec3(0.007, 0.012, 0.028), vec3(0.105, 0.046, 0.019), pow(toward, 3.0));
	haze *= 1.0 - 0.85 * smoothstep(0.55, 0.95, dusk);
	col = mix(col, haze, 1.0 - exp(-dist / 6500.0));
	return col * (1.0 - smoothstep(0.84, 0.97, dusk));
}
