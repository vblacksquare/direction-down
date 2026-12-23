// Vertex animation texture sampling (format: tools/blender/ANIMATION.md), shared by the enemy shaders and
// the outline. UV.x of a vertex is its id; INSTANCE_CUSTOM is (frame a, frame b, blend).

uniform sampler2D vat_texture : filter_nearest, repeat_disable;
uniform int vat_ids_per_row = 1;
uniform int vat_rows_per_frame = 1;

vec3 vat_decode_normal(vec2 e) {
	vec3 n = vec3(e, 1.0 - abs(e.x) - abs(e.y));
	if (n.z < 0.0) {
		n.xy = (1.0 - abs(n.yx)) * mix(vec2(-1.0), vec2(1.0), greaterThanEqual(n.xy, vec2(0.0)));
	}
	return normalize(n);
}

ivec2 vat_texel(int id, float frame) {
	return ivec2((id % vat_ids_per_row) * 2, int(frame + 0.5) * vat_rows_per_frame + id / vat_ids_per_row);
}

void vat_sample(float id_uv, vec4 frames, out vec3 position, out vec3 normal, out vec3 outline_normal) {
	int id = int(id_uv + 0.5);
	ivec2 a = vat_texel(id, frames.x);
	ivec2 b = vat_texel(id, frames.y);
	position = mix(texelFetch(vat_texture, a, 0).xyz, texelFetch(vat_texture, b, 0).xyz, frames.z);
	vec4 na = texelFetch(vat_texture, a + ivec2(1, 0), 0);
	vec4 nb = texelFetch(vat_texture, b + ivec2(1, 0), 0);
	normal = normalize(mix(vat_decode_normal(na.xy), vat_decode_normal(nb.xy), frames.z));
	outline_normal = normalize(mix(vat_decode_normal(na.zw), vat_decode_normal(nb.zw), frames.z));
}

// A horde (EnemyHordeView): an instance stands where it was last heard to go and says which slot it is (x of its custom
// data); how it gets there is here, two texels a slot: (way back to where it comes from, turn back), (when it set out,
// for how long, clip * 8 + rate, phase). The same movement as EnemyView's on the CPU.
uniform bool horde = false;
uniform sampler2D horde_data : filter_nearest, repeat_disable;
uniform float horde_now = 0.0;
uniform vec3 horde_clips[3];  // idle, walk, run: first frame, frames, frames a second
// EnemyView: SPARSE_STEP, MAX_OVERSHOOT, SPARSE_OVERSHOOT, MAX_STEP_TIME
uniform vec4 horde_overshoot = vec4(0.12, 1.25, 2.0, 0.25);

// frames: for vat_sample. back: how far this instance still is from where it is placed, metres and radians.
void horde_sample(vec4 own, out vec4 frames, out vec4 back) {
	int slot = int(own.x + 0.5);
	ivec2 at = ivec2((slot % 256) * 2, slot / 256);
	vec4 way = texelFetch(horde_data, at, 0);
	vec4 clock = texelFetch(horde_data, at + ivec2(1, 0), 0);
	bool sparse = clock.y >= horde_overshoot.x && clock.y <= horde_overshoot.w + 0.001;
	float done = clamp((horde_now - clock.x) / clock.y, 0.0, sparse ? horde_overshoot.z : horde_overshoot.y);
	back = way * (1.0 - done);
	// Past where it goes to it carries on over the ground only (EnemyView._along).
	back.y = way.y * (1.0 - min(done, 1.0));
	int clip = int(clock.z / 8.0);
	float rate = clock.z - float(clip) * 8.0;
	vec3 c = horde_clips[clip];
	float x = mod((horde_now * rate + clock.w) * c.z, c.y);
	float a = floor(x);
	frames = vec4(c.x + a, c.x + mod(a + 1.0, c.y), x - a, 0.0);
}

vec3 horde_yaw(vec3 v, float angle) {
	float s = sin(angle);
	float c = cos(angle);
	return vec3(c * v.x + s * v.z, v.y, -s * v.x + c * v.z);
}

// A direction of the model turned about the instance's own upright, and a point of it moved as well. `placed` is the
// instance's MODEL_MATRIX: a turn and one scale, so that its transpose over the scale squared undoes it.
vec3 horde_turn(vec3 v, vec4 back, mat4 placed) {
	mat3 m = mat3(placed);
	return horde_yaw(m * v, back.w) * m / dot(m[0], m[0]);
}

vec3 horde_place(vec3 v, vec4 back, mat4 placed) {
	mat3 m = mat3(placed);
	return (horde_yaw(m * v, back.w) + back.xyz) * m / dot(m[0], m[0]);
}
