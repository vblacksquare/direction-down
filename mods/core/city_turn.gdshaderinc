// When a light of the last city goes out: its window (city_window.gdshader) and what it throws round it
// (city_glow.gdshader) share this, so that they go together. `at` is the red of the vertex colour: at or under
// `held` it is one of the few that stay longest (doors, the lamps of the square), and among those the smaller goes
// later; every other takes its turn by the house it is in as well.

// The share of the city's windows that have gone out, 0 to 1.
uniform float gone = 0.18;
const float held = 0.35;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Where the piece of this vertex stands: joined with its neighbours (PlanetDef.merge_pieces) it carries that in
// CUSTOM0, by itself the model says it.
vec3 house_of(vec4 kept, vec3 model) {
	return dot(kept.xyz, kept.xyz) > 0.0 ? kept.xyz : model;
}

float turn_of(float at, vec3 house) {
	float own = hash(floor(house.xz * 0.1));
	return at <= held ? at : held + fract(at * 7.31 + own) * (1.0 - held);
}
