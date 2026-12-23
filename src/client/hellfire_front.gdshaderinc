// Where the fire of the evacuation has got to (Hellfire): shared by what draws the burning land and its embers. The
// server's front is a circle `front` metres round `center`; what is seen is a ragged run of lobes and tongues about
// it, faster up a hill, and past the map it races on to the horizon, so that no edge of it is ever seen.

uniform vec3 center = vec3(0.0);
// The server's radius, the seconds since the shot and how fast the front runs, m/s.
uniform float front = 0.0;
uniform float since = -1.0;
uniform float speed = 160.0;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
// The terrain (GroundBlend): one texel a metre.
uniform sampler2D ground_height : repeat_disable, filter_linear;
uniform float ground_origin = 0.0;
uniform float ground_size = 1.0;

// The height of the ground at world (x, z); past the generated world, that of its edge.
float ground_at(vec2 at) {
	return textureLod(ground_height, (at + ground_origin) / ground_size, 0.0).r;
}

// How far the fire has to have run from the centre to reach q (metres from it, x and z), at height `high` over it.
float arrival(vec2 q, float high) {
	float dist = length(q);
	vec4 lobes = textureLod(noise_tex, q / 340.0 + 0.13, 0.0);
	vec4 tongues = textureLod(noise_tex, q / 83.0 + 0.57, 0.0);
	// Billows are sharp: a tongue of fire runs far ahead along each of their ridges.
	float ahead = smoothstep(0.62, 0.95, tongues.b);
	return dist + (lobes.r - 0.5) * min(dist * 0.55, 120.0) + (tongues.g - 0.5) * min(dist * 0.3, 26.0)
			- ahead * min(dist * 0.22, 38.0) - clamp(high, -5.0, 18.0) * 1.6 * smoothstep(5.0, 60.0, dist);
}

// How far the fire seen has run.
float reached() {
	float late = max(since - 2.0, 0.0);
	return front * 1.06 + 1100.0 * late * late;
}

// How far the burning has taken hold of the whole land, 0 to 1: at its worst before the run is over (the
// "evacuation_burn" dial, five seconds).
float surge() {
	return smoothstep(1.5, 3.8, since);
}

// Flames lean and smoke drifts this way.
const vec2 WIND = vec2(0.82, 0.57);

// The second after the shot the fire seen got `there` metres from the centre (reached() turned round).
float taken_at(float there) {
	return min(there / (speed * 1.06), 2.0 + sqrt(max(there - front * 1.06, 0.0) / 1100.0));
}
