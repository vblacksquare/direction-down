shader_type spatial;
// The light in the stones of the gun's sight (OrbitalSight): channels with pulses running to the points, and the lens in
// the ground, a dark eye with rings closing on its middle.

uniform vec3 color : source_color = vec3(0.42, 0.72, 1.0);
uniform float energy = 1.0;
// 1: the lens.
uniform float eye = 0.0;

varying vec3 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	ALBEDO = vec3(0.012, 0.017, 0.028);
	ROUGHNESS = eye > 0.5 ? 0.18 : 0.7;
	float lit;
	if (eye > 0.5) {
		float r = length(at.xz);
		float wave = fract(r * 1.7 + TIME * 0.4);
		lit = 0.05 + 0.3 * pow(wave, 10.0) * smoothstep(1.55, 1.1, r) + 1.5 * exp(-r * r * 5.0)
				+ 0.35 * (1.0 - smoothstep(0.02, 0.07, abs(r - 0.82)));
	} else {
		// The points are toward -Z, and there the pulses go.
		float wave = fract(at.z * 0.3 + TIME * 0.55);
		lit = 0.42 + 1.5 * wave * wave * wave * wave * wave;
	}
	EMISSION = color * energy * lit;
}
