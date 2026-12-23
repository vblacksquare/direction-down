shader_type sky;
// The sky of planet 1: pale, washed-out and overcast, a low cold sun behind the cloud, and a colossal world
// hanging over the horizon (hazy, half lit). No TIME: the sky is static, so Godot renders it once (it also
// lights the scene as ambient light) instead of every frame.

uniform vec3 zenith_color : source_color = vec3(0.26, 0.38, 0.55);
uniform vec3 horizon_color : source_color = vec3(0.56, 0.63, 0.7);
uniform vec3 ground_color : source_color = vec3(0.3, 0.34, 0.38);
uniform vec3 cloud_color : source_color = vec3(0.62, 0.67, 0.72);
uniform vec3 sun_dir = vec3(0.4, 0.3, 0.8);
uniform vec3 sun_color : source_color = vec3(0.85, 0.92, 1.0);
uniform vec3 planet_dir = vec3(-0.6, 0.45, -0.66);
uniform float planet_radius = 0.34;
uniform vec3 planet_dark : source_color = vec3(0.07, 0.1, 0.14);
uniform vec3 planet_light : source_color = vec3(0.62, 0.7, 0.78);
uniform vec3 planet_land : source_color = vec3(0.5, 0.48, 0.4);
uniform vec3 atmosphere_color : source_color = vec3(0.5, 0.65, 0.9);
uniform float cloud_cover = 0.55;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int k = 0; k < 5; k++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec2(17.0, 9.0);
		a *= 0.5;
	}
	return s;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	vec3 col = mix(horizon_color, zenith_color, pow(clamp(h, 0.0, 1.0), 0.5));
	col = mix(col, ground_color, smoothstep(0.0, -0.25, h));

	// The world in the sky: a lit sphere with a terminator, banded cloud and dark land, a thin blue edge.
	vec3 sd = normalize(sun_dir);
	vec3 pd = normalize(planet_dir);
	float ang = acos(clamp(dot(d, pd), -1.0, 1.0));
	// planet_radius 0: no world in the sky (and no smoothstep between two equal edges).
	if (planet_radius > 0.0) {
		float halo = (1.0 - smoothstep(planet_radius, planet_radius * 1.5, ang)) * 0.28;
		col += atmosphere_color * halo * smoothstep(-0.05, 0.15, h);
	}
	if (ang < planet_radius) {
		// The small shift keeps a world straight overhead from being a normalize() of nothing.
		vec3 right = normalize(cross(pd, vec3(0.0, 1.0, 0.0)) + vec3(0.00001, 0.0, 0.0));
		vec3 up = cross(right, pd);
		vec2 q = vec2(dot(d, right), dot(d, up)) / sin(planet_radius);
		float z = sqrt(max(1.0 - dot(q, q), 0.0));
		vec3 n = right * q.x + up * q.y + pd * z;
		float lit = clamp(dot(n, sd) * 1.1 + 0.08, 0.0, 1.0);
		float bands = fbm(vec2(n.x * 2.2 + n.z * 1.3, n.y * 7.0));
		float land = smoothstep(0.5, 0.62, fbm(n.xy * 3.1 + n.z * 2.0 + 5.0));
		vec3 surf = mix(planet_light, planet_land, land * 0.8);
		surf = mix(surf, planet_light * 0.8, bands * 0.4);
		vec3 pc = mix(planet_dark, surf, lit);
		pc += atmosphere_color * pow(max(1.0 - z, 0.0), 3.0) * (0.25 + 0.75 * lit);
		float edge = 1.0 - smoothstep(planet_radius * 0.985, planet_radius, ang);
		col = mix(col, pc, edge * 0.92);
	}

	// A low cold sun, a pale disc behind the overcast.
	float sd_ang = acos(clamp(dot(d, sd), -1.0, 1.0));
	col += sun_color * (smoothstep(0.05, 0.0, sd_ang) * 0.6 + smoothstep(0.5, 0.0, sd_ang) * 0.18);

	// Overcast: layers of cloud, thinner toward the horizon where the haze takes over.
	if (h > 0.0) {
		vec2 uv = d.xz / (h + 0.22);
		float c = fbm(uv * 0.9 + vec2(3.0, 7.0));
		float cover = smoothstep(1.0 - cloud_cover, 1.0 - cloud_cover + 0.35, c);
		vec3 cc = mix(cloud_color * 0.82, cloud_color, smoothstep(0.3, 0.75, c));
		cc = mix(cc, sun_color * 0.9, smoothstep(0.7, 0.0, sd_ang) * 0.35);
		col = mix(col, cc, cover * 0.72 * smoothstep(0.0, 0.3, h));
	}
	col = mix(col, horizon_color, (1.0 - smoothstep(0.0, 0.16, abs(h))) * 0.55);
	COLOR = col;
}
