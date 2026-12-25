// A small thing made of light: the planets of the run's route in the gyroscope (RouteChart). Dim in the middle, clear at
// its edge, with a few slow bands across it; it takes no light and throws no shadow.
shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform vec3 color : source_color = vec3(0.55, 0.85, 1.0);
uniform float energy = 1.0;
// How dark its middle is: 0 a plain disc, 1 only an edge.
uniform float hollow = 0.6;
// Patches of light and dark over it, as continents have; another number, others. Below 0: none.
uniform float land = -1.0;

varying vec3 at;

void vertex() {
	at = NORMAL;
}

float blot(vec3 p) {
	return sin(p.x * 3.1 + p.y * 1.7) * sin(p.y * 3.7 - p.z * 2.3) + sin(p.z * 4.3 + p.x * 2.1) * 0.6;
}

void fragment() {
	float edge = 1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float lit = mix(1.0 - hollow, 1.0, smoothstep(0.25, 0.95, edge));
	if (land >= 0.0) {
		lit *= mix(0.72, 1.15, smoothstep(0.0, 0.12, blot(at + land)));
	}
	lit *= 0.94 + 0.06 * sin(at.y * 26.0 - TIME * 2.0);
	ALBEDO = color * energy * lit;
}
