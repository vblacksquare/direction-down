shader_type sky;
// The sky of planet 1: pale, washed-out and overcast, a low cold sun behind the cloud, and a colossal world
// hanging over the horizon (hazy, half lit). No TIME: the sky is static, so Godot renders it once (it also
// lights the scene as ambient light) instead of every frame.
// Debanding dithers the slow gradients, which otherwise step in bands on a dark sky.
render_mode use_debanding;

uniform vec3 zenith_color : source_color = vec3(0.26, 0.38, 0.55);
uniform vec3 horizon_color : source_color = vec3(0.56, 0.63, 0.7);
uniform vec3 ground_color : source_color = vec3(0.3, 0.34, 0.38);
uniform vec3 cloud_color : source_color = vec3(0.62, 0.67, 0.72);
uniform vec3 sun_dir = vec3(0.4, 0.3, 0.8);
// The haze the far land melts into (LevelAtmosphere fog_color). The sky takes it on where the two meet, or the rim of
// the land draws a ruled line across the horizon; alpha 0 leaves the sky as it is.
uniform vec4 haze_color : source_color = vec4(0.0);
// LevelAtmosphere sky_glow*, sky_front, planet_ring: see there. side: the way of the sea (of the sun where there is none).
uniform vec4 glow_color : source_color = vec4(0.0);
uniform float glow_height = 0.06;
uniform float glow_toward = 0.0;
uniform float glow_broken = 0.0;
uniform float front = 0.0;
uniform vec4 ring_color : source_color = vec4(0.0);
uniform vec3 side = vec3(0.0, 0.0, 1.0);
uniform vec3 sun_color : source_color = vec3(0.85, 0.92, 1.0);
uniform vec3 planet_dir = vec3(-0.6, 0.45, -0.66);
uniform float planet_radius = 0.34;
uniform vec3 planet_dark : source_color = vec3(0.07, 0.1, 0.14);
uniform vec3 planet_light : source_color = vec3(0.62, 0.7, 0.78);
uniform vec3 planet_land : source_color = vec3(0.5, 0.48, 0.4);
uniform vec3 atmosphere_color : source_color = vec3(0.5, 0.65, 0.9);
uniform float cloud_cover = 0.55;
// How strongly the low banks of cloud show (0: none).
uniform float strata = 0.6;

// The noise of the clouds and of the world in the sky. Its lattice is hashed in whole numbers, which every graphics card
// works out alike: a hash of floats times large factors comes out differently on the two sides of a lattice line when a
// driver's compiler reorders the sum, and the sky shows hard-edged squares.
vec2 slope(ivec2 cell) {
	uint n = (uint(cell.x) * 1597334673u) ^ (uint(cell.y) * 3812015801u);
	n *= 1597334673u;
	n ^= n >> 16u;
	n *= 2246822519u;
	n ^= n >> 13u;
	return vec2(float(n & 65535u), float(n >> 16u)) / 32767.5 - 1.0;
}

// Gradient noise round 0.5: unlike blocks of value noise, it does not show its lattice where a threshold cuts it.
float gnoise(vec2 p) {
	ivec2 i = ivec2(floor(p));
	vec2 f = p - floor(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a = dot(slope(i), f);
	float b = dot(slope(i + ivec2(1, 0)), f - vec2(1.0, 0.0));
	float c = dot(slope(i + ivec2(0, 1)), f - vec2(0.0, 1.0));
	float d = dot(slope(i + ivec2(1, 1)), f - vec2(1.0, 1.0));
	return 0.5 + 1.15 * mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int k = 0; k < 4; k++) {
		// Each octave is turned, so that no two lattices run along the same lines.
		p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p;
		s += a * gnoise(p);
		p = p * 2.03 + vec2(17.0, 9.0);
		a *= 0.42;
	}
	// Brought to the range the thresholds below are set by.
	return clamp(s * 1.16, 0.0, 1.0);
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
		// The land's place on the disc, drawn closer together toward the limb as on a ball. (A flat cut through the
		// normal, as n.xy + n.z, draws it out into stripes along one side.)
		float land = smoothstep(0.5, 0.62, fbm(q * 2.2 / (0.45 + 0.55 * z) + 5.0));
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

	// Banks of cloud standing low over the land, one behind another: they give the sky its depth. A flat deck seen at a
	// low angle draws itself out into long strata; two octaves are enough, the edges stay soft. The colours are the
	// sky's own, a bank darker than what is behind it and a little paler round its rim.
	if (h > 0.0 && h < 0.45) {
		vec2 sv = d.xz / (h + 0.085);
		float s = gnoise(sv * 0.34 + vec2(41.0, 3.0)) * 0.72 + gnoise(sv * 0.91 + vec2(7.0, 19.0)) * 0.28;
		s = clamp((s - 0.5) * 2.0 + 0.5, 0.0, 1.0);
		float band = smoothstep(0.02, 0.085, h) * (1.0 - smoothstep(0.22, 0.45, h));
		float bank = smoothstep(0.46, 0.8, s);
		float rim = smoothstep(0.24, 0.48, s) * (1.0 - smoothstep(0.48, 0.72, s));
		col = mix(col, mix(cloud_color, zenith_color, 0.6), bank * band * strata);
		col = mix(col, mix(cloud_color, horizon_color, 0.5) * 1.12, rim * band * strata * 0.3);
	}
	col = mix(col, haze_color.rgb, (1.0 - smoothstep(0.0, 0.045, h)) * haze_color.a * 0.55);

	vec2 way = d.xz / max(length(d.xz), 0.0001);
	float toward = smoothstep(-0.3, 0.95, dot(way, side.xz));
	// A wall of dark cloud standing over that side, its top ragged.
	if (front > 0.0 && h > 0.0) {
		float top = 0.22 + 0.3 * gnoise(way * 4.0 + vec2(17.0, 2.0));
		float body = smoothstep(glow_height * 0.7, glow_height * 1.6, h) * (1.0 - smoothstep(top * 0.6, top, h));
		col = mix(col, zenith_color * 0.45, body * toward * front);
	}
	if (glow_color.a > 0.0 && h > -0.05) {
		float here = mix(1.0, toward, glow_toward);
		float tall = glow_height;
		float low = glow_height;
		if (glow_broken > 0.0) {
			// Fires: some ways burn and others do not, the glow over them a soft dome, and smoke stands over those,
			// lit from below.
			vec2 lean = way + vec2(h * 0.7, -h * 0.5);
			float n = gnoise(lean * 3.3 + vec2(5.0, 29.0)) * 0.68 + gnoise(lean * 9.0 + vec2(11.0, 3.0)) * 0.32;
			float fire = smoothstep(0.4, 0.82, n);
			here *= mix(1.0, fire * 1.35, glow_broken);
			tall *= mix(1.0, 0.35 + fire, glow_broken);
			low = mix(low, 0.0, glow_broken);
			float curl = gnoise(vec2(dot(way, vec2(31.0, 19.0)) + h * 14.0, h * 17.0 + 7.0)) * 0.65
					+ gnoise(vec2(dot(way, vec2(-23.0, 37.0)), h * 41.0)) * 0.35;
			float smoke = smoothstep(0.25, 0.7, n) * smoothstep(0.38, 0.68, curl) * smoothstep(0.0, 0.04, h)
					* (1.0 - smoothstep(0.14, 0.45, h));
			vec3 lit = mix(zenith_color * 0.55, glow_color.rgb * 0.6, 1.0 - smoothstep(0.02, 0.22, h));
			col = mix(col, lit, smoke * glow_broken * 0.95);
		}
		// Below the eye it fades too, so that the rim of the land cuts no block out of it.
		float from_low = (h - low) / tall;
		float band = exp(-from_low * from_low);
		// A strip's lower edge sinks into the haze over a few degrees: from on high the land ends at the horizon, and
		// the bright of the strip against it would draw a ruled line. Fires stand behind the roofs as they are.
		float sunk = (1.0 - smoothstep(0.0, 0.075, h)) * (1.0 - glow_broken);
		col = mix(col, haze_color.rgb, sunk * glow_color.a * here);
		col = mix(col, glow_color.rgb, clamp(glow_color.a * band * here * (1.0 - sunk), 0.0, 1.0));
	}
	// The thin ring of an eclipse, over the haze.
	if (ring_color.a > 0.0 && planet_radius > 0.0) {
		float off = (ang - planet_radius * 1.012) / planet_radius;
		float thin = off / 0.022;
		float ring = exp(-thin * thin) + exp(-pow(max(off, 0.0) / 0.16, 2.0)) * 0.28 * step(0.0, off);
		col = mix(col, ring_color.rgb, clamp(ring * ring_color.a, 0.0, 1.0) * smoothstep(-0.02, 0.08, h));
	}
	COLOR = col;
}
