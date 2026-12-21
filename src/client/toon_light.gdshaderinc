// The cel light model shared by toon.gdshader and the enemy shader: three hard bands (shadow, half-lit,
// lit) tinted by each light, and a thin rim of light on the silhouette where the light reaches.

uniform float half_band = 0.45;  // brightness of the half-lit band
uniform float rim_strength = 0.6;  // rim tinted by the surface colour
uniform float rim_light = 0.0;  // rim in the light's own colour, for dark surfaces that need an edge

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float shadow = smoothstep(0.35, 0.65, ATTENUATION);
	float band = smoothstep(0.0, 0.04, ndl) * half_band + smoothstep(0.42, 0.46, ndl) * (1.0 - half_band);
	DIFFUSE_LIGHT += LIGHT_COLOR * band * shadow / PI;
	float rim = smoothstep(0.66, 0.7, 1.0 - max(dot(NORMAL, VIEW), 0.0)) * smoothstep(-0.1, 0.2, ndl);
	DIFFUSE_LIGHT += LIGHT_COLOR * rim * rim_strength * shadow / PI;
	SPECULAR_LIGHT += LIGHT_COLOR * rim * rim_light * shadow / PI;
}
