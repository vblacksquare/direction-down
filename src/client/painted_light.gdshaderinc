// The light of the world (terrain, grass, plants, structures): the same idea as the cel light of the characters
// (toon_light.gdshaderinc), three flat bands with clean edges, a little softer. Everything that uses it is lit or
// in shade together, so the picture holds as one. Level ground under the low sun is fully lit.

uniform float lit_level = 0.72;
uniform float half_level = 0.34;

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float shadow = LIGHT_IS_DIRECTIONAL ? smoothstep(0.3, 0.7, ATTENUATION) : ATTENUATION;
	float band = smoothstep(-0.02, 0.06, ndl) * half_level + smoothstep(0.2, 0.3, ndl) * (lit_level - half_level);
	DIFFUSE_LIGHT += LIGHT_COLOR * band * shadow / PI;
}
