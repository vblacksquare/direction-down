shader_type spatial;
// Clear ice (the material "ice" of the Frozen Reach's models): what stands behind or inside shows through it, its
// edges catch the sky and grow solid, and frost lies on it in patches. The vertex colour tints it.
render_mode blend_mix, depth_draw_always, cull_back;

uniform vec3 body : source_color = vec3(0.12, 0.3, 0.56);
uniform vec3 rim : source_color = vec3(0.55, 0.72, 0.95);
uniform float clear = 0.6;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1.0, 0.0, 0.0)), f.x), mix(hash(i + vec3(0.0, 1.0, 0.0)), hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(hash(i + vec3(0.0, 0.0, 1.0)), hash(i + vec3(1.0, 0.0, 1.0)), f.x), mix(hash(i + vec3(0.0, 1.0, 1.0)), hash(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

void fragment() {
	float edge = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.5);
	float frost = smoothstep(0.55, 0.85, noise(world * 1.3) * 0.7 + noise(world * 4.0) * 0.3);
	float vein = 1.0 - smoothstep(0.0, 0.035, abs(noise(world * 0.8 + 9.0) - 0.5));
	ALBEDO = mix(mix(body, rim, clamp(edge + frost * 0.5 + vein * 0.35, 0.0, 1.0)), vec3(0.75, 0.83, 0.95), frost * 0.35) * mix(vec3(1.0), COLOR.rgb, 0.5);
	ALPHA = clamp(clear + edge * 0.5 + frost * 0.3 + vein * 0.15, 0.0, 0.96);
	ROUGHNESS = mix(0.06, 0.6, frost);
	SPECULAR = 0.6;
	EMISSION = body * 0.06 + rim * edge * 0.08;
}
