// The hero coming into being out of gas: he shows from the heart outwards, the polearm's point last, with a ragged
// edge that glows and has not quite settled yet. Every shader of his body includes this; one value per hero says how
// much of him is there (Models.set_formed).
// rest is a point of the model in its rest pose (CUSTOM0). Needs hero_space.gdshaderinc.

instance uniform float formed : hint_range(0.0, 1.0) = 1.0;

const vec3 FORMING_HEART = vec3(0.0, 1.2, 0.0);

// How far past its moment a point is: below 0 it is not there yet.
float forming_since(vec3 rest) {
	float away = min(length(rest - FORMING_HEART) / 1.5, 1.0);
	float ragged = space_noise(rest * 9.0) * 0.7 + space_noise(rest * 31.0) * 0.3;
	return formed * 1.06 - (0.68 * away + 0.32 * ragged);
}

// What has just formed is still loose: it stands off the body and streams upwards.
vec3 forming_drift(vec3 rest, vec3 normal) {
	if (formed >= 1.0) {
		return vec3(0.0);
	}
	float loose = 1.0 - smoothstep(0.0, 0.16, forming_since(rest));
	return (normal * 0.05 + vec3(0.0, 0.05, 0.0)) * loose * loose * space_noise(rest * 14.0 + vec3(0.0, -TIME * 2.0, 0.0));
}

// The light of the edge, 0 to 1.
float forming_edge(float since) {
	return formed >= 1.0 ? 0.0 : 1.0 - smoothstep(0.0, 0.09, since);
}
