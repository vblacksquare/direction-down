shader_type spatial;
// The ice of a lake of the Frozen Reach (planet_frozen_reach.gd): black blue water stopped to a great depth, cracks
// that run down into it, drifted snow on it, and far under it shapes that lie there with their eyes open. What is deep
// shifts as the eye moves, so that the ice reads as deep. Flat on the ground; players walk on the land under it.
render_mode blend_mix, cull_back;

uniform vec3 deep_color : source_color = vec3(0.02, 0.055, 0.14);
uniform vec3 cloud_color : source_color = vec3(0.07, 0.24, 0.48);
uniform vec3 crack_color : source_color = vec3(0.45, 0.68, 0.92);
uniform vec3 snow_color : source_color = vec3(0.46, 0.53, 0.72);
// Whether anybody lies under this ice.
uniform float figures = 1.0;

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

void fragment() {
	vec3 eye = world - CAMERA_POSITION_WORLD;
	float far = length(eye);
	vec3 view = eye / far;
	// Where the eye's ray comes to a metre below the surface.
	vec2 sink = view.xz / max(-view.y, 0.22);
	vec2 xz = world.xz;

	float cloud = fbm((xz + sink * 2.0) * 0.055);
	vec3 col = mix(deep_color, cloud_color, smoothstep(0.35, 0.85, cloud));

	// The shapes: one in a few patches of the ice, a long body and a head, far down.
	vec2 p = (xz + sink * 2.6) / 9.0;
	vec2 cell = floor(p);
	vec2 roll = hash2(cell);
	float shade = 0.0;
	float halo = 0.0;
	float eyes = 0.0;
	if (roll.x < 0.42 * figures) {
		float turn = roll.y * 6.2831;
		vec2 along = vec2(cos(turn), sin(turn));
		vec2 q = (p - cell - 0.5 - (hash2(cell + 3.0) - 0.5) * 0.25) * 9.0;
		vec2 local = vec2(dot(q, along), dot(q, vec2(-along.y, along.x)));
		// Somebody lying: two legs, a narrow trunk, shoulders, arms a little away, a head. How far the point is from it.
		float wob = (noise(q * 2.3) - 0.5) * 0.16;
		float d = limb(local, vec2(-0.2, 0.0), vec2(0.9, 0.0), 0.3);
		d = min(d, limb(local, vec2(0.95, -0.34), vec2(0.95, 0.34), 0.2));
		d = min(d, limb(local, vec2(-0.3, 0.12), vec2(-2.4, 0.42), 0.13));
		d = min(d, limb(local, vec2(-0.3, -0.12), vec2(-2.5, -0.22), 0.13));
		d = min(d, limb(local, vec2(0.95, 0.42), vec2(-0.2, 0.95), 0.09));
		d = min(d, limb(local, vec2(0.95, -0.42), vec2(2.0, -1.05), 0.09));
		d = min(d, limb(local, vec2(1.55, 0.0), vec2(1.65, 0.0), 0.27)) + wob;
		shade = 1.0 - smoothstep(-0.06, 0.22, d);
		// The water is a little paler round them, so that their dark reads.
		halo = 1.0 - smoothstep(0.1, 1.6, d);
		for (float side = -1.0; side < 2.0; side += 2.0) {
			eyes += 1.0 - smoothstep(0.012, 0.055, length(local - vec2(1.66, side * 0.09)));
		}
		eyes *= 1.0 - smoothstep(9.0, 28.0, far);
	}
	col = mix(col, cloud_color * 1.3, halo * 0.45);
	col = mix(col, vec3(0.001, 0.002, 0.008), shade * 0.82);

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
	ROUGHNESS = mix(0.09, 0.85, snow);
	SPECULAR = mix(0.42, 0.25, snow);
	NORMAL = normalize((VIEW_MATRIX * vec4(vec3((noise(xz * 0.6) - 0.5) * 0.05, 1.0, (noise(xz * 0.6 + 31.0) - 0.5) * 0.05), 0.0)).xyz);
	// Seen along its face the ice takes the low red light of the sky.
	float low = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	EMISSION = (crack_color * cracks * 0.05 + vec3(0.35, 0.6, 0.85) * eyes * 0.7 + vec3(0.035, 0.03, 0.09) * low) * (1.0 - snow);
}
