// The air of the burning planet (Hellfire): the glow along the horizon, the overcast of smoke over it and how much of
// it lies between the eye and a thing. Everything that is drawn takes its far colour from here, so that neither the
// map's end nor the flames' shows as a line. Include after hellfire_front.gdshaderinc.

uniform vec3 zenith_color : source_color = vec3(0.23, 0.22, 0.32);
uniform vec3 sky_color : source_color = vec3(0.28, 0.18, 0.23);
uniform vec3 horizon_color : source_color = vec3(0.4, 0.13, 0.085);
uniform vec3 smoke_color : source_color = vec3(0.16, 0.105, 0.12);
// The colour of the fires: the flames are drawn with it and they light the sky.
uniform vec3 flame_color : source_color = vec3(0.93, 0.27, 0.025);

// The glow along the horizon the way `way` (world x, z) points: hotter some ways than others.
vec3 horizon_glow(vec2 way) {
	// Broad and soft: seen from above, a sharp one would draw rays out from under the eye.
	float around = atan(way.y, way.x + 0.00001);
	return horizon_color * (0.95 + 0.17 * sin(around * 2.0 + 1.1) + 0.1 * sin(around * 3.0 + 4.2))
			* (1.0 + 0.5 * surge());
}

// How much of a thing `dist` metres off the smoke in the air has taken, 0 to 1.
float haze_share(float dist) {
	return 1.0 - exp(-max(dist - 60.0, 0.0) / 850.0);
}

// How thick a bank of smoke is over the point `over` of the sky's ceiling.
float bank_at(vec2 over, float scale, float t) {
	vec2 uv = over * scale + vec2(t * 0.0042, t * 0.0026);
	float bend = textureLod(noise_tex, uv * 1.7, 0.0).a - 0.5;
	float broad = textureLod(noise_tex, uv + bend * 0.11, 0.0).r;
	float fine = textureLod(noise_tex, uv * 3.1 + bend * 0.23, 0.0).g;
	return broad * 0.74 + fine * 0.26;
}

// The sky the way `dir` looks, t seconds on: a cold dusk left overhead, banks of smoke lit from below.
vec3 hell_sky(vec3 dir, float t) {
	float up = max(dir.y, 0.0);
	vec3 glow = horizon_glow(dir.xz);
	vec3 col = mix(glow, sky_color, smoothstep(0.0, 0.2, up));
	col = mix(col, zenith_color, smoothstep(0.18, 0.72, up));
	vec2 over = dir.xz / (up + 0.19);
	float showing = smoothstep(0.015, 0.11, up);
	// The high layer first: thin and dim.
	float high = smoothstep(0.55, 0.6, bank_at(over + 7.3, 0.19, t * 1.6));
	col = mix(col, mix(sky_color, smoke_color, 0.6), high * 0.55 * showing);
	// The low banks: flat shapes with a lit under-edge.
	float n = bank_at(over, 0.105, t);
	float bank = smoothstep(0.522, 0.538, n);
	float heart = smoothstep(0.615, 0.632, n);
	float under = bank * (1.0 - smoothstep(0.522, 0.538, bank_at(over * 1.09, 0.105, t)));
	vec3 body = mix(smoke_color, glow * 0.4, (1.0 - smoothstep(0.04, 0.5, up)) * 0.7);
	col = mix(col, body, bank * showing);
	col = mix(col, smoke_color * 0.74, heart * showing);
	col = mix(col, glow * (1.18 + 0.5 * surge()), under * showing * (1.0 - smoothstep(0.25, 0.7 + 0.2 * surge(), up)));
	// The land burns under it: the glow climbs the sky.
	col += flame_color * surge() * (0.36 + 0.09 * sin(atan(dir.z, dir.x + 0.00001) * 7.0 + t * 1.7))
			* (1.0 - smoothstep(0.0, 0.55, up));
	return col;
}
