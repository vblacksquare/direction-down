// The hero coming into being out of gas: he shows from the heart outwards, the polearm's point last, with a ragged
// edge that glows and has not quite settled yet. Every shader of his body includes this; one value per hero says how
// much of him is there (Models.set_formed).
// He is taken apart in the air the same way, when his ghost hand has killed him: from the throat it holds outwards, his
// ghost arm last of all.
// rest is a point of the model in its rest pose (CUSTOM0). Needs hero_space.gdshaderinc.

instance uniform float formed : hint_range(0.0, 1.0) = 1.0;

// How far he has been taken apart, 0 to 1.
instance uniform float undone : hint_range(0.0, 1.0) = 0.0;

const vec3 FORMING_HEART = vec3(0.0, 1.2, 0.0);
const vec3 UNDOING_THROAT = vec3(0.0, 1.48, 0.04);
// The ghost arm in the rest pose: the shoulder, and the fingertips.
const vec3 UNDOING_SHOULDER = vec3(0.24, 1.35, 0.06);
const vec3 UNDOING_FINGERS = vec3(0.47, 0.78, 0.04);

// 1 on the ghost arm, 0 on the rest of him.
float undoing_arm(vec3 rest) {
	vec3 down = UNDOING_FINGERS - UNDOING_SHOULDER;
	float along = clamp(dot(rest - UNDOING_SHOULDER, down) / dot(down, down), 0.0, 1.0);
	return smoothstep(0.15, 0.09, length(rest - UNDOING_SHOULDER - down * along));
}

// How far past its moment a point is: below 0 it is not there yet, or no more.
float forming_since(vec3 rest) {
	float ragged = space_noise(rest * 9.0) * 0.7 + space_noise(rest * 31.0) * 0.3;
	if (undone > 0.0) {
		float far = min(length(rest - UNDOING_THROAT) / 1.5, 1.0);
		return mix(0.52 * far, 0.72, undoing_arm(rest)) + 0.24 * ragged - undone * 1.06;
	}
	float away = min(length(rest - FORMING_HEART) / 1.5, 1.0);
	return formed * 1.06 - (0.68 * away + 0.32 * ragged);
}

// What has just formed is still loose, and so is what is about to go: it stands off the body and streams upwards.
vec3 forming_drift(vec3 rest, vec3 normal) {
	if (formed >= 1.0 && undone <= 0.0) {
		return vec3(0.0);
	}
	float loose = 1.0 - smoothstep(0.0, 0.16, forming_since(rest));
	if (undone > 0.0) {
		return (normal * 0.05 + vec3(0.0, 0.16, 0.0)) * loose * loose * space_noise(rest * 14.0 + vec3(0.0, -TIME * 2.0, 0.0));
	}
	return (normal * 0.05 + vec3(0.0, 0.05, 0.0)) * loose * loose * space_noise(rest * 14.0 + vec3(0.0, -TIME * 2.0, 0.0));
}

// The light of the edge, 0 to 1.
float forming_edge(float since) {
	if (undone > 0.0) {
		return 0.55 * (1.0 - smoothstep(0.0, 0.05, since)) * smoothstep(0.0, 0.1, undone);
	}
	return formed >= 1.0 ? 0.0 : 1.0 - smoothstep(0.0, 0.09, since);
}
