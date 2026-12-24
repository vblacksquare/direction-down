shader_type spatial;
// Water thrown up by a body that falls into it (see water_splash.gd): a crown that rises, leans out, tears and falls
// back, and the foam and the rings it leaves on the surface. One mesh: UV2.x is 1 on the crown (UV: round it, up it)
// and 0 on the flat patch (UV: -1 to 1 across it). Lit like the foam of water.gdshader, so it is dark at night.
render_mode cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

uniform vec4 color : source_color = vec4(0.78, 0.86, 0.9, 0.85);
// Metres: how far out the foot of the crown gets, and its tallest tongue.
uniform float radius = 0.6;
uniform float height = 1.0;
// The flat patch reaches this many times `radius`.
uniform float reach = 3.2;
uniform float seed = 0.0;
// 0 to 1: the life of the crown, and that of the rings, which is longer.
uniform float crown : hint_range(0.0, 1.0) = 0.3;
uniform float spread : hint_range(0.0, 1.0) = 0.3;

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
	if (UV2.x > 0.5) {
		vec2 way = vec2(cos(UV.x * TAU), sin(UV.x * TAU));
		// Up fast, down slower.
		float t = pow(max(crown, 0.0), 0.6);
		float tall = height * 4.0 * t * (1.0 - t) * mix(0.55, 1.0, noise(vec3(way * 1.6 + 7.0, seed)));
		float out_to = radius * (0.45 + 0.55 * t + (0.15 + 0.5 * t) * UV.y * UV.y);
		VERTEX = vec3(way.x * out_to, UV.y * tall, way.y * out_to);
	} else {
		VERTEX = vec3(UV.x, 0.0, UV.y) * radius * reach;
	}
	// Both take the light as the surface does: a sheet of drops has no side turned away from it.
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	float shape;
	if (UV2.x > 0.5) {
		vec2 way = vec2(cos(UV.x * TAU), sin(UV.x * TAU));
		// Tongues of uneven length along the rim, thin at their ends.
		float tongue = noise(vec3(way * 4.2, seed + 3.0));
		float rim = mix(0.3, 1.05, smoothstep(0.2, 0.8, tongue)) - UV.y;
		float torn = noise(vec3(way * 7.0, UV.y * 2.5 - crown * 2.0 + seed));
		shape = smoothstep(0.0, 0.12, rim) * smoothstep(0.0, 0.2, torn - crown * 1.05 + 0.2);
		shape *= smoothstep(0.0, 0.12, UV.y) * mix(0.6, 1.0, UV.y) * (1.0 - smoothstep(0.8, 1.0, crown));
	} else {
		float d = length(UV);
		float front = 0.12 + 0.8 * (1.0 - (1.0 - spread) * (1.0 - spread));
		float wide = 0.035 + 0.05 * spread;
		float broken = noise(vec3(UV * 6.0, seed + spread * 1.5));
		float rings = (1.0 - smoothstep(0.0, wide, abs(d - front))) * 0.7
				+ (1.0 - smoothstep(0.0, wide, abs(d - front * 0.62))) * 0.45;
		rings *= smoothstep(0.15, 0.6, broken + 0.25 * (1.0 - spread));
		// The froth where he went in: whole at first, then in flecks.
		float froth = (1.0 - smoothstep(0.18, 0.5, d + (broken - 0.5) * 0.25))
				* smoothstep(0.0, 0.2, noise(vec3(UV * 11.0, seed + 9.0)) - spread * 0.95 + 0.1);
		shape = max(rings, froth * 0.85) * (1.0 - spread) * (1.0 - smoothstep(0.92, 1.0, d));
	}
	ALBEDO = color.rgb;
	ALPHA = color.a * shape;
	ROUGHNESS = 0.65;
	SPECULAR = 0.25;
}
