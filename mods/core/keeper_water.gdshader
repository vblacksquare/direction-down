shader_type spatial;
// The sea bursting up under the Keeper (keeper_fx.gd, spout): two sheets of water one inside the other that shoot up,
// lean out, tear into strands and fall back, and the froth they leave on the surface. One mesh: UV2.x 0 the outer
// sheet, 1 the inner one (UV: round it, up it), 2 the flat patch (UV: -1 to 1 across it). Lit like the foam of
// water.gdshader, so that it is dark at night.
render_mode cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

uniform vec4 foam : source_color = vec4(0.72, 0.82, 0.88, 1.0);
uniform vec4 deep : source_color = vec4(0.2, 0.33, 0.42, 1.0);
// Metres: how wide the foot is, and its tallest tongue.
uniform float radius = 1.0;
uniform float height = 4.0;
uniform float seed = 0.0;
// Which way it is thrown besides up, metres for each metre of height.
uniform vec3 lean = vec3(0.0);
// 0 to 1: thrown up in the first fifth, then torn and falling.
uniform float life : hint_range(0.0, 1.0) = 0.3;

varying vec3 outwards;

float hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y),
		f.z);
}

void vertex() {
	outwards = vec3(0.0, 1.0, 0.0);
	if (UV2.x < 1.5) {
		vec2 way = vec2(cos(UV.x * TAU), sin(UV.x * TAU));
		float y = UV.y;
		float rise = 1.0 - pow(1.0 - clamp(life / 0.2, 0.0, 1.0), 3.0);
		float fall = smoothstep(0.25, 1.0, life);
		// Every side of it is thrown to its own height; the outer sheet stays lower and leans out further.
		float inner = UV2.x;
		float tongue = mix(0.5, 1.0, noise(vec3(way * 1.5 + 5.0, seed + inner * 7.0)));
		float tall = height * tongue * mix(0.62, 1.0, inner) * rise * (1.0 - 0.6 * fall * fall);
		float out_to = mix(0.42, 0.2, inner) + mix(0.36, 0.16, inner) * pow(max(1.0 - y, 0.0), 3.0)
				+ mix(0.12 + 0.75 * life, 0.04 + 0.4 * life, inner) * y * y;
		out_to += 0.22 * (noise(vec3(way * 2.4, y * 2.6 - life * 4.0 + seed)) - 0.5) * (0.3 + y);
		VERTEX = vec3(way.x * out_to * radius, y * tall, way.y * out_to * radius) + lean * y * y * tall;
		outwards = (VIEW_MATRIX * MODEL_MATRIX * vec4(way.x, 0.0, way.y, 0.0)).xyz;
	} else {
		VERTEX = vec3(UV.x, 0.0, UV.y) * radius * 1.7;
	}
	// A sheet of drops has no side turned away from the light.
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	float shape;
	float white;
	if (UV2.x < 1.5) {
		vec2 way = vec2(cos(UV.x * TAU), sin(UV.x * TAU));
		float y = UV.y;
		float fall = smoothstep(0.18, 1.0, life);
		float tall = height / max(radius, 0.1);
		// Strands drawn up with the throw, finer ones over them.
		float strand = noise(vec3(way * 5.0, y * tall * 0.5 - life * 5.0 + seed)) * 0.55
				+ noise(vec3(way * 14.0, y * tall * 1.0 - life * 8.0 + seed * 1.7)) * 0.45;
		// Tongues of uneven length along the rim; the sheet is torn more the higher and the later.
		float tongue = noise(vec3(way * 3.8, seed + 3.0 + UV2.x * 5.0));
		float rim = mix(0.35, 0.99, smoothstep(0.2, 0.8, tongue)) - y;
		float torn = strand - mix(0.1, 0.4, y) - 0.62 * fall;
		shape = smoothstep(0.0, 0.14, rim) * smoothstep(0.0, 0.1, min(torn, rim + strand - 0.45));
		// Where the sheet is seen edge on it would draw a hard outline: it frays there instead.
		float facing = abs(dot(normalize(outwards), VIEW));
		shape *= smoothstep(0.16, 0.42, facing + (strand - 0.5) * 0.9);
		shape *= smoothstep(0.0, 0.08, y) * mix(0.92, 0.75, UV2.x) * (1.0 - smoothstep(0.85, 1.0, life));
		white = clamp(strand * 1.1 - 0.15 + 0.35 * y, 0.0, 1.0);
	} else {
		float d = length(UV);
		float front = 0.25 + 0.68 * (1.0 - (1.0 - life) * (1.0 - life));
		float broken = noise(vec3(UV * 5.0, seed + life * 1.5));
		float ring = (1.0 - smoothstep(0.0, 0.05 + 0.08 * life, abs(d - front))) * smoothstep(0.2, 0.6, broken + 0.2 * (1.0 - life));
		float froth = (1.0 - smoothstep(0.25, 0.62, d + (broken - 0.5) * 0.3))
				* smoothstep(0.0, 0.18, noise(vec3(UV * 10.0, seed + 9.0)) - life * 0.95 + 0.15);
		shape = max(ring * 0.65, froth * 0.9) * (1.0 - life) * (1.0 - smoothstep(0.92, 1.0, d));
		white = 0.7 + 0.3 * broken;
	}
	if (shape < 0.01) {
		discard;
	}
	ALBEDO = mix(deep.rgb, foam.rgb, white);
	ALPHA = shape;
	// Never quite black: the fight has to be read in a storm at night.
	EMISSION = ALBEDO * 0.1;
	ROUGHNESS = 0.6;
	SPECULAR = 0.3;
}
