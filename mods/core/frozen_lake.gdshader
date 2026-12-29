shader_type spatial;
// The ice of a lake of the Frozen Reach (planet_frozen_reach.gd): pale water stopped to a great depth, cracks that run
// down into it, drifted snow on it, and under it shapes that lie at different depths with their eyes open; under one
// lake, far down, one that is far too large. What is deep shifts as the eye moves, so that the ice reads as deep. Flat
// on the ground; players walk on the land under it.
render_mode blend_mix, cull_back;

uniform vec3 deep_color : source_color = vec3(0.09, 0.17, 0.29);
uniform vec3 cloud_color : source_color = vec3(0.3, 0.47, 0.63);
uniform vec3 crack_color : source_color = vec3(0.45, 0.68, 0.92);
uniform vec3 snow_color : source_color = vec3(0.46, 0.53, 0.72);
// Whether anybody lies under this ice.
uniform float figures = 1.0;
// The one too large: where it lies (x, z), how it is turned (radians) and how many times a man's length (0: none).
uniform vec4 giant = vec4(0.0);

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i).x, hash2(i + vec2(1.0, 0.0)).x, f.x), mix(hash2(i + vec2(0.0, 1.0)).x, hash2(i + vec2(1.0, 1.0)).x, f.x), f.y);
}

float fbm(vec2 p) {
	return 0.55 * noise(p) + 0.3 * noise(p * 2.3 + 7.0) + 0.15 * noise(p * 5.1 + 19.0);
}

// How far a point is from the edge between two cells of a broken plate, 0 on the edge.
float edge(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float first = 8.0;
	float second = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 d = g + hash2(i + g) * 0.9 - f;
			float l = dot(d, d);
			if (l < first) {
				second = first;
				first = l;
			} else {
				second = min(second, l);
			}
		}
	}
	return sqrt(second) - sqrt(first);
}

// How far p is outside a limb from a to b of radius r.
float limb(vec2 p, vec2 a, vec2 b, float r) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)) - r;
}

// How far a point is from somebody lying: two legs, a narrow trunk, shoulders, arms a little away, a head.
float lying(vec2 local) {
	float d = limb(local, vec2(-0.2, 0.0), vec2(0.9, 0.0), 0.3);
	d = min(d, limb(local, vec2(0.95, -0.34), vec2(0.95, 0.34), 0.2));
	d = min(d, limb(local, vec2(-0.3, 0.12), vec2(-2.4, 0.42), 0.13));
	d = min(d, limb(local, vec2(-0.3, -0.12), vec2(-2.5, -0.22), 0.13));
	d = min(d, limb(local, vec2(0.95, 0.42), vec2(-0.2, 0.95), 0.09));
	d = min(d, limb(local, vec2(0.95, -0.42), vec2(2.0, -1.05), 0.09));
	return min(d, limb(local, vec2(1.55, 0.0), vec2(1.65, 0.0), 0.27));
}

// The bodies of one depth, strewn a patch of `patch` metres apart: x the dark of them, y the pale water round them,
// z their eyes. `soft` blurs them, as ice over them does.
vec3 strewn(vec2 at, float patch, float share, float soft, float salt) {
	vec2 p = at / patch + salt;
	vec2 cell = floor(p);
	vec2 roll = hash2(cell);
	if (roll.x >= share * figures) {
		return vec3(0.0);
	}
	float turn = roll.y * 6.2831;
	vec2 along = vec2(cos(turn), sin(turn));
	vec2 q = (p - cell - 0.5 - (hash2(cell + 3.0) - 0.5) * 0.25) * patch;
	vec2 local = vec2(dot(q, along), dot(q, vec2(-along.y, along.x)));
	float d = lying(local) + (noise(q * 2.3) - 0.5) * 0.16;
	float eyes = 0.0;
	for (float side = -1.0; side < 2.0; side += 2.0) {
		eyes += 1.0 - smoothstep(0.012, 0.055, length(local - vec2(1.66, side * 0.09)));
	}
	return vec3(1.0 - smoothstep(-0.06 - soft, 0.22 + soft * 2.0, d), 1.0 - smoothstep(0.1, 1.6, d), eyes);
}

void fragment() {
	vec3 eye = world - CAMERA_POSITION_WORLD;
	float far = length(eye);
	vec3 view = eye / far;
	// Where the eye's ray comes to a metre below the surface.
	vec2 sink = view.xz / max(-view.y, 0.22);
	vec2 xz = world.xz;

	float cloud = fbm((xz + sink * 2.0) * 0.055);
	vec3 col = mix(deep_color, cloud_color, smoothstep(0.35, 0.85, cloud));

	// Far down, the one too large: only a darkness, until the eye makes out what it is.
	float great = 0.0;
	float great_eyes = 0.0;
	if (giant.w > 0.0) {
		vec2 along = vec2(cos(giant.z), sin(giant.z));
		vec2 q = xz + sink * 7.0 - giant.xy;
		vec2 local = vec2(dot(q, along), dot(q, vec2(-along.y, along.x))) / giant.w;
		great = 1.0 - smoothstep(-0.1, 0.24, lying(local) + (noise(local * 3.0) - 0.5) * 0.2);
		for (float side = -1.0; side < 2.0; side += 2.0) {
			great_eyes += 1.0 - smoothstep(0.015, 0.075, length(local - vec2(1.66, side * 0.1)));
		}
	}
	col = mix(col, deep_color * 0.35, great * 0.75);

	// Those deeper down are faint and blurred, those near the face of the ice sharp and dark.
	vec3 low_ones = strewn(xz + sink * 4.6, 13.0, 0.34, 0.16, 17.0);
	col = mix(col, cloud_color * 1.15, low_ones.y * 0.2);
	col = mix(col, deep_color * 0.45, low_ones.x * 0.6);
	vec3 near_ones = strewn(xz + sink * 1.7, 9.0, 0.3, 0.0, 0.0);
	col = mix(col, cloud_color * 1.2, near_ones.y * 0.45);
	col = mix(col, vec3(0.004, 0.008, 0.02), near_ones.x * 0.86);
	float eyes = (near_ones.z + low_ones.z * 0.35) * (1.0 - smoothstep(9.0, 28.0, far))
			+ great_eyes * 0.55 * (1.0 - smoothstep(30.0, 80.0, far));

	// Cracks: fine ones on the face, broad faint ones deeper down.
	float fade = 1.0 - smoothstep(35.0, 110.0, far);
	float deep_cracks = (1.0 - smoothstep(0.0, 0.07, edge((xz + sink * 1.1) * 0.17))) * smoothstep(0.35, 0.7, noise(xz * 0.045 + 3.0));
	float cracks = (1.0 - smoothstep(0.0, 0.028, edge(xz * 0.11 + noise(xz * 0.4) * 0.12))) * smoothstep(0.3, 0.65, noise(xz * 0.07 + 11.0));
	col = mix(col, crack_color * 0.45, deep_cracks * 0.3 * (0.4 + 0.6 * fade));
	col = mix(col, crack_color, cracks * 0.55 * (0.35 + 0.65 * fade));

	// Snow the wind has left in long patches.
	float drift = fbm(vec2(dot(xz, vec2(0.8, 0.6)) * 0.05, dot(xz, vec2(-0.6, 0.8)) * 0.19));
	float snow = smoothstep(0.56, 0.72, drift + (noise(xz * 1.7) - 0.5) * 0.12);

	ALBEDO = mix(col, snow_color, snow * 0.92);
	ROUGHNESS = mix(0.16, 0.85, snow);
	SPECULAR = mix(0.28, 0.25, snow);
	NORMAL = normalize((VIEW_MATRIX * vec4(vec3((noise(xz * 0.6) - 0.5) * 0.05, 1.0, (noise(xz * 0.6 + 31.0) - 0.5) * 0.05), 0.0)).xyz);
	// Seen along its face the ice takes the low light of the sky.
	float low = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	EMISSION = (crack_color * cracks * 0.05 + vec3(0.45, 0.7, 0.9) * eyes * 0.7 + vec3(0.04, 0.045, 0.075) * low) * (1.0 - snow);
}
