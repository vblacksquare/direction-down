// The surface of a cel-shaded material, shared by toon.gdshader and its animated variant toon_vat.gdshader.

uniform vec4 albedo : source_color = vec4(1.0);
uniform bool use_vertex_color = false;
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;

void fragment() {
	vec3 c = albedo.rgb;
	if (use_vertex_color) {
		c *= COLOR.rgb;
	}
	ALBEDO = c;
	EMISSION = emission.rgb * emission_energy;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
