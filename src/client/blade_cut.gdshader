shader_type spatial;
// The gash a dragged blade tears in the ground, and the ghostly liquid that wells up in it (see blade_cut.gd): a
// flat ribbon whose outlines are made here. UV: metres along the cut (fixed to the ground) and metres across from
// its middle. UV2: age, 0 fresh to 1 gone, and metres behind the blade.
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

uniform vec4 color : source_color = vec4(0.3, 0.85, 1.0, 1.0);
uniform float energy = 1.4;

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

// A hard step with a one-pixel soft edge: the cel look.
float cel(float x, float edge) {
	float w = max(fwidth(x), 0.001) * 1.5;
	return smoothstep(edge - w, edge + w, x);
}

void fragment() {
	vec2 p = UV + 100.0;  // the hash wants positive numbers
	float age = UV2.x;
	// The gash: pointed at both ends, its sides hacked, not smooth.
	float open = smoothstep(0.0, 0.35, UV2.y) * smoothstep(0.0, 0.5, UV.x);
	float jag = (abs(fract(p.x * 3.1) - 0.5) * 4.0 - 1.0) * 0.018 + (vnoise(vec2(p.x * 13.0, 3.0)) - 0.5) * 0.024;
	float across = UV.y + jag;
	float slit = (0.042 + 0.04 * vnoise(vec2(p.x * 5.0, 7.0))) * open;
	// Cracks run out of it, one to a cell of the way, slanting back.
	float cell = floor(p.x / 0.27);
	float pick = hash21(vec2(cell, 3.7));
	float reach = 0.09 + 0.13 * hash21(vec2(cell, 9.1));
	float out_far = abs(across);
	float line = (fract(p.x / 0.27) - 0.75) * 0.27 + out_far * 0.75 + (vnoise(p * 30.0) - 0.5) * 0.02;
	float crack = 0.014 * (1.0 - out_far / reach) * open - abs(line);
	crack = (across > 0.0) == (pick > 0.5) && out_far < reach ? crack : -1.0;
	float gash = max(slit - out_far, crack);
	// The liquid wells up in it, spills over the edges and dries away in drops.
	float well = smoothstep(0.0, 0.12, age);
	float dry = smoothstep(0.5, 1.0, age);
	float spill = slit * mix(0.45, 1.0, well) - out_far
			+ open * well * (0.1 * vnoise(vec2(p.x * 4.5, 1.0)) + (vnoise(p * vec2(7.0, 11.0) + vec2(0.0, TIME * 0.5)) - 0.5) * 0.05);
	float goo = max(spill, crack * 0.7 - 0.002) - dry * (0.03 + 0.14 * vnoise(p * 10.0));

	float in_goo = cel(goo, 0.0);
	float in_gash = cel(gash, 0.0);
	float burnt = cel(gash, -0.016);
	float left = 1.0 - smoothstep(0.75, 1.0, age);
	float alpha = max(max(burnt * 0.55, in_gash * 0.95) * left, in_goo * mix(0.95, 0.7, dry));
	if (alpha < 0.01) {
		discard;
	}
	// Cel streaks along the cut, a glowing lip; white hot where the blade has only just been.
	float streak = vnoise(p * vec2(3.0, 26.0) + vec2(TIME * 1.5, 0.0)) * 0.6 + vnoise(p * vec2(8.0, 12.0)) * 0.4;
	vec3 liquid = color.rgb * mix(0.3, 0.6, cel(streak, 0.47));
	liquid = mix(liquid, vec3(0.75, 0.97, 1.0) * 1.2, cel(streak, 0.68) * 0.8);
	liquid = mix(liquid, color.rgb * 1.15, 1.0 - smoothstep(0.008, 0.024, goo));
	liquid = mix(liquid, vec3(0.8, 0.98, 1.0) * 1.7, 1.0 - smoothstep(0.0, 0.045, age));
	vec3 earth = mix(vec3(0.012, 0.016, 0.022), vec3(0.004, 0.016, 0.024), in_gash);
	ALBEDO = mix(earth, liquid * energy * (1.0 - 0.45 * dry), in_goo);
	ALPHA = alpha;
}
