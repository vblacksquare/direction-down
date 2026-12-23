// Plants make way for the bodies near them (PlantBend).

uniform vec4 bend_bodies[12]; // feet and, in w, the radius kept clear
uniform int bend_count = 0;

// For a plant rooted at `at` (world): xy the push away from the bodies (world x, z; about 1 long at the most),
// z how much it is pressed, 0 to 1.
vec3 bent_away(vec3 at) {
	vec2 push = vec2(0.0);
	float most = 0.0;
	for (int i = 0; i < bend_count; i++) {
		vec4 body = bend_bodies[i];
		vec2 off = at.xz - body.xz;
		float far = length(off);
		float k = (1.0 - smoothstep(body.w * 0.35, body.w, far)) * (1.0 - step(1.6, abs(at.y - body.y)));
		push += off / max(far, 0.05) * k;
		most = max(most, k);
	}
	return vec3(push / max(length(push), 1.0), most);
}

// A world push along the ground, in the axes of a model whose own x and z lie along it.
vec2 bend_local(vec2 push, mat4 model) {
	vec3 along = vec3(push.x, 0.0, push.y);
	return vec2(dot(along, model[0].xyz) / dot(model[0].xyz, model[0].xyz),
		dot(along, model[2].xyz) / dot(model[2].xyz, model[2].xyz));
}
