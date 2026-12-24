// The drawn look of fire and of liquid: flat tones with a hard edge between them. The tones are chosen by what the game's
// picture (its tone mapping) makes of them: anything much brighter turns pale there.

// 1 above `edge`, 0 below it, the step one pixel wide.
float cut(float edge, float v) {
	float soft = clamp(fwidth(v), 0.0005, 0.12);
	return smoothstep(edge - soft, edge + soft, v);
}

// Fire of the colour `c` by its heat, 0 to 1: from embers, deeper than the colour itself, to a pale heart.
vec3 flame_color(vec3 c, float heat) {
	c = max(c, vec3(0.0));
	vec3 tone = mix(c * c * c * 0.2, c * c * c * 0.6, cut(0.16, heat));
	tone = mix(tone, pow(c, vec3(2.2)) * 0.95, cut(0.36, heat));  // pow-checked: c is made positive above
	tone = mix(tone, pow(c, vec3(1.6)) * 1.35, cut(0.62, heat));  // pow-checked: the same
	return mix(tone, c * 2.3, cut(0.90, heat));
}

// A liquid of the colour `c` by how much light is on it, 0 to 1: the last tone is a wet glint.
vec3 liquid_color(vec3 c, float lit) {
	vec3 tone = mix(c * 0.16, c * 0.45, cut(0.2, lit));
	tone = mix(tone, c * 0.95, cut(0.45, lit));
	tone = mix(tone, c * 1.55, cut(0.76, lit));
	return mix(tone, mix(c, vec3(1.0), 0.3) * 1.5, cut(0.94, lit));
}
