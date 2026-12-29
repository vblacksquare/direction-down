shader_type spatial;
// Old ice (the material "ice" of the Frozen Reach's models): cloudy and cracked, frost thick at its foot. It is clear
// only where one looks straight into it, so what stands inside is a shape seen deep in it. The vertex colour tints it.
render_mode blend_mix, depth_draw_always, cull_back;

uniform vec3 body : source_color = vec3(0.17, 0.29, 0.44);
uniform vec3 rim : source_color = vec3(0.56, 0.69, 0.85);
uniform vec3 rime : source_color = vec3(0.68, 0.75, 0.87);
uniform float clear = 0.62;

varying vec3 world;
varying vec3 world_normal;
varying float foot;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	foot = VERTEX.y;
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

// The distance from a point to the nearest border between cells: the planes the ice has broken along.
float broken(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	float first = 8.0;
	float second = 8.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			for (int z = -1; z <= 1; z++) {
				vec3 c = vec3(float(x), float(y), float(z));
				vec3 at = c + vec3(hash(i + c), hash(i + c + 19.0), hash(i + c + 47.0)) - f;
				float d = dot(at, at);
				if (d < first) {
					second = first;
					first = d;
				} else if (d < second) {
					second = d;
				}
			}
		}
	}
	return sqrt(second) - sqrt(first);
}

void fragment() {
	float facing = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float edge = pow(max(1.0 - facing, 0.0), 2.0);
	// Milk held in it, drawn out upwards as the water froze.
	float cloud = smoothstep(0.35, 0.8, noise(world * vec3(1.1, 0.45, 1.1)) * 0.68 + noise(world * vec3(2.7, 1.3, 2.7)) * 0.32);
	// A few long breaks, thin, and only here and there.
	float crack = (1.0 - smoothstep(0.0, 0.032, broken(world * vec3(0.75, 0.55, 0.75) + noise(world * 1.9) * 0.3)))
		* smoothstep(0.42, 0.68, noise(world * 0.7 + 5.0));
	// Rime climbs from the foot, ragged, and lies on whatever looks up: low enough that a low plate of ice is still ice.
	float low = 1.0 - smoothstep(0.0, 0.75, foot - (noise(world * 2.2) - 0.5) * 0.9);
	float frost = clamp(low + smoothstep(0.55, 0.95, world_normal.y) * smoothstep(0.25, 0.7, noise(world * 1.7 + 3.0)), 0.0, 1.0);
	vec3 ice = mix(body, rim, clamp(edge * 0.7 + cloud * 0.2 + crack * 0.6, 0.0, 1.0));
	// Frost is grainy and the breaks show through it, or a frosted face is one flat white.
	vec3 white = rime * (0.78 + 0.22 * noise(world * 3.1 + 11.0)) * (1.0 - 0.25 * crack);
	// Under an overcast sky every face takes the same light and a block reads as a blank: tell its faces apart.
	float turned = 0.55 + 0.45 * clamp(dot(world_normal, vec3(-0.55, 0.65, -0.52)) * 0.8 + 0.5, 0.0, 1.0);
	ALBEDO = mix(ice, white, frost) * mix(vec3(1.0), COLOR.rgb, 0.5) * turned;
	ALPHA = clamp(clear + edge * 0.4 + cloud * 0.28 + crack * 0.25 + frost, 0.0, 0.97);
	// No mirror: rough ice keeps the sky from lying on it in one bright blot.
	ROUGHNESS = mix(0.42, 0.9, max(frost, cloud));
	SPECULAR = 0.3;
	EMISSION = body * 0.05 + rim * (edge * 0.06 + crack * 0.04);
}
