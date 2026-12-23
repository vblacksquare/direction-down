// The surface of a cel-shaded material, shared by toon.gdshader and its animated variant toon_vat.gdshader.

uniform vec4 albedo : source_color = vec4(1.0);
uniform bool use_vertex_color = false;
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;
// A light that waxes and wanes per enemy (EnemyDef.charge): its share comes in the instance colour's alpha.
uniform bool charged = false;

#ifdef FORMING
varying vec3 rest;

void vertex() {
	rest = CUSTOM0.xyz;
	VERTEX += forming_drift(rest, NORMAL);
}
#endif

void fragment() {
#ifdef FORMING
	float since = forming_since(rest);
	if (since < 0.0) {
		discard;
	}
#endif
	vec3 c = albedo.rgb;
	if (use_vertex_color) {
		c *= COLOR.rgb;
	}
	ALBEDO = c;
	EMISSION = emission.rgb * emission_energy;
	if (charged) {
		EMISSION *= COLOR.a;
	}
#ifdef FORMING
	EMISSION += SPACE_GLOW * 2.2 * forming_edge(since);
#endif
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
