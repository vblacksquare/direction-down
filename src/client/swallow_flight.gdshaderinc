// What leaves the ground behind the front of a way off without a gun (SwallowFront), shared by the slabs and the dust:
// each instance has its own place on the circle, lifts off there, turns and is drawn away to the light.

uniform vec3 center = vec3(0.0);
uniform float front = 100000.0;
uniform float strength = 0.0;
uniform float rage = 0.0;
uniform float clock = 0.0;
// Metres a second the front comes in: what has left it stays where it left the ground.
uniform float speed = 0.0;
uniform vec3 toward = vec3(0.0, 0.3, -0.95);
uniform float outer = 200.0;
// The level's heights, one to a sample, in metres.
uniform sampler2D ground : filter_nearest, repeat_disable;

// Where the ground is this low there is none: the drop.
const float NO_GROUND = -25.0;

// The place of an instance that is `age` seconds into its flight of `life`: where it left the ground (x, z by its angle
// and how far behind the front; w: 1 if there is ground there).
vec4 left_from(float turn, float behind, float age) {
	float angle = turn * 6.28318530718;
	float out_by = front + behind + speed * age;
	vec2 at = center.xz + vec2(cos(angle), sin(angle)) * out_by;
	float height = textureLod(ground, at / (2.0 * outer) + 0.5, 0.0).r;
	float there = step(NO_GROUND, height) * step(max(abs(at.x), abs(at.y)), outer) * step(front, 99999.0);
	return vec4(at.x, height, at.y, there);
}

// How far it has come from there: up first, then away to the light, faster and faster.
vec3 flown(float share, float rise, float reach, vec2 drift) {
	// The dust asks a little past the end of the flight too: no power of a number below zero (NaN with Direct3D).
	float left = clamp(1.0 - share, 0.0, 1.0);
	vec3 up = vec3(drift.x, rise, drift.y) * (1.0 - left * left);
	return up + toward * reach * pow(max(share, 0.0), 2.6);
}
