shader_type spatial;
// The hero has no face and his whole head is ghostly liquid: a veil covers the head from the crown to the
// neck (tools/blender/hero.py, face_liquid). UV is the head's grid: x round it (0 to 1 across the front,
// running on round the sides and back), y up it from about the collar bone. The lower edge is made here:
// it runs ragged into drips. Inside, cel bands of streaks flow downward, the rim glows like the hero's ghost
// leg and arm (ghost.gdshader), and nothing that reads as eyes, a nose or a mouth is ever drawn.
// presence (Models.set_arm_presence) thickens it.
render_mode unshaded, blend_premul_alpha, depth_prepass_alpha, cull_back;

uniform vec4 color : source_color = vec4(0.3, 0.85, 1.0, 1.0);
uniform float energy = 1.0;
uniform float presence : hint_range(0.0, 1.0) = 0.5;
// Where the liquid ends at the neck (UV.y), and where the drips start under it.
uniform float jaw_line = 0.17;
uniform float drip_from = 0.2;
uniform float flow_speed = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
			mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return s;
}

// A hard step with a one-pixel soft edge: the cel look.
float cel(float x, float edge) {
	float w = max(fwidth(x), 0.001) * 1.5;
	return smoothstep(edge - w, edge + w, x);
}

void fragment() {
	float t = TIME * flow_speed;
	vec2 p = vec2(UV.x, 1.0 - UV.y);  // glTF's V runs down the texture, the head's grid runs up
	// the whole sheet slowly sloshes: a warp that drifts down and sideways
	vec2 warp = vec2(vnoise(vec2(p.x * 7.0, p.y * 4.0 - t * 0.22)), vnoise(vec2(p.x * 7.0 + 5.2, p.y * 4.0 - t * 0.27 + 1.7)));
	vec2 q = p + (warp - 0.5) * 0.16;
	// smears: long vertical streaks sliding down
	float streak = fbm(vec2(q.x * 26.0, q.y * 3.2 + t * 0.5));
	float blobs = fbm(vec2(q.x * 5.0, q.y * 4.0 + t * 0.3) + warp * 1.5);

	// the shape: everything above the neck line, which the flowing noise eats ragged ...
	float edge = (q.y - jaw_line) * 7.0 + (blobs - 0.5) * 0.7 + (vnoise(vec2(q.x * 9.0, q.y * 6.0 + t * 0.4)) - 0.5) * 0.3;
	// ... and drips under it, each column its own length, creeping up and down
	float cols = 22.0;
	float col = floor(q.x * cols);
	float cell = fract(q.x * cols) - 0.5;
	float h = hash21(vec2(col, 3.7));
	float length_v = (0.05 + 0.16 * h) * (0.75 + 0.25 * sin(t * (0.5 + h) + h * 6.28));
	float down = (drip_from - q.y) / length_v;  // 0 where the drip starts, 1 at its tip
	float reach = 1.0;
	float drip = (0.5 - abs(cell) * 1.55 * (1.0 + down * down)) * 2.0 - down * 0.25;
	drip = down > 0.0 && down < 1.1 ? drip * reach : -1.0;
	edge = max(edge, drip * 0.8 + (streak - 0.5) * 0.3);

	float shape = smoothstep(-0.04, 0.3, edge);
	if (shape < 0.01) {
		discard;
	}
	float rim = smoothstep(0.0, 0.05, edge) * (1.0 - smoothstep(0.05, 0.22, edge));  // the glowing lip of the liquid

	// the body: cel bands of the streaks, brighter along the sheet's current
	// only long vertical currents shape the surface: round blobs would read as eyes
	float current = vnoise(vec2(q.x * 34.0 + warp.x * 1.5, q.y * 1.1 + t * 0.55));
	float n = streak * 0.5 + current * 0.5 + (0.5 - q.y) * 0.12;
	n = (n - 0.5) * 2.4 + 0.5;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	// linear values: even a modest 0.25 is a pale sRGB 0.54, so the body stays dark and only threads and the rim flare
	vec3 deep = color.rgb * vec3(0.015, 0.06, 0.1);
	vec3 lit = color.rgb * vec3(0.2, 0.7, 1.0);
	vec3 hot = vec3(0.3, 0.9, 1.0);
	vec3 c = deep;
	c = mix(c, lit * 0.3, cel(n, 0.4));
	c = mix(c, lit * 0.55, cel(n, 0.58));
	c = mix(c, hot * 0.7, cel(n, 0.75) * 0.7);
	c += color.rgb * fres * 0.5;
	c += hot * rim * 0.3;
	// thin bright threads running down
	float thread = cel(vnoise(vec2(q.x * 90.0, q.y * 3.0 + t * 0.8)), 0.86);
	c += hot * thread * 0.2;

	float thick = 0.7 + 0.6 * presence;
	ALBEDO = c * energy * thick;
	ALPHA = clamp((0.95 + 0.05 * rim) * shape * thick, 0.0, 1.0);
}
