// Animation texture sampling (formats: tools/blender/ANIMATION.md), shared by the enemy shaders and the outline.
// UV.x of a vertex is its id; INSTANCE_CUSTOM is (frame a, frame b, blend). The texture holds either every vertex at
// every frame, or (vat_rows_per_frame below 0) every bone at every frame under a table of the vertices.

uniform sampler2D vat_texture : filter_nearest, repeat_disable;
uniform int vat_ids_per_row = 1;
uniform int vat_rows_per_frame = 1;  // of bones: minus the rows of the table of the vertices, above the frames
uniform int vat_grounded = -1;  // of bones: the one that does not turn with its enemy (roots in the earth), -1 for none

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

// A bone at the blend of two frames: its matrix, rest pose -> posed, with the rows for columns (the language has no
// 3x4). One that is hidden in either frame (scaled to nothing) is not blended: it would fly in from the origin.
mat4 vat_bone(int bone, int a, int b, float blend) {
	ivec2 at = ivec2(bone * 3, a);
	ivec2 to = ivec2(bone * 3, b);
	vec4 first = texelFetch(vat_texture, at, 0);
	vec4 then = texelFetch(vat_texture, to, 0);
	if (dot(first.xyz, first.xyz) < 1e-6 || dot(then.xyz, then.xyz) < 1e-6) {
		blend = step(0.5, blend);
	}
	return mat4(mix(first, then, blend),
			mix(texelFetch(vat_texture, at + ivec2(1, 0), 0), texelFetch(vat_texture, to + ivec2(1, 0), 0), blend),
			mix(texelFetch(vat_texture, at + ivec2(2, 0), 0), texelFetch(vat_texture, to + ivec2(2, 0), 0), blend),
			vec4(0.0, 0.0, 0.0, 1.0));
}

// A direction or point of the model taken back by `yaw`: it lies as it would with no turn.
vec3 vat_unturn(vec3 v, float yaw) {
	float s = sin(yaw);
	float c = cos(yaw);
	return vec3(c * v.x - s * v.z, v.y, s * v.x + c * v.z);
}

// The table: (rest position, first bone), (second bone, its share, how far below what it hangs from, 1 if it hangs or minus
// what it lacks of the ink), (rest normal, outline normal, octahedral). outline_normal is as long as the vertex has ink.
void vat_sample_bones(int id, vec4 frames, out vec3 position, out vec3 normal, out vec3 outline_normal) {
	ivec2 entry = ivec2((id % vat_ids_per_row) * 3, id / vat_ids_per_row);
	vec4 rest = texelFetch(vat_texture, entry, 0);
	vec4 second = texelFetch(vat_texture, entry + ivec2(1, 0), 0);
	vec4 normals = texelFetch(vat_texture, entry + ivec2(2, 0), 0);
	int a = int(frames.x + 0.5) - vat_rows_per_frame;
	int b = int(frames.y + 0.5) - vat_rows_per_frame;
	mat4 own = vat_bone(int(rest.w + 0.5), a, b, frames.z);
	mat4 m = own;
	if (second.y > 0.0) {
		mat4 other = vat_bone(int(second.x + 0.5), a, b, frames.z);
		m = mat4(mix(m[0], other[0], second.y), mix(m[1], other[1], second.y), mix(m[2], other[2], second.y), m[3]);
	}
	// (the point on the left: the columns of m are the rows of the bone's matrix)
	position = (vec4(rest.xyz, 1.0) * m).xyz;
	if (second.w > 0.0) {
		// What hangs (the tree's moss) lies on the ground: no lower than 3 cm, or than where it hangs from, which is
		// second.z above it at rest.
		position.y = max(position.y, min(dot(vec4(rest.xyz, 1.0), own[1]) + second.z, 0.03));
	}
	// Bones turn, move and scale evenly, so a normal turns with them; the sliver keeps a hidden one a number.
	normal = normalize((vec4(vat_decode_normal(normals.xy), 0.0) * m).xyz + vec3(0.0, 1e-9, 0.0));
	outline_normal = normalize((vec4(vat_decode_normal(normals.zw), 0.0) * m).xyz + vec3(0.0, 1e-9, 0.0))
			* (1.0 + min(second.w, 0.0));
}

void vat_sample(float id_uv, vec4 frames, out vec3 position, out vec3 normal, out vec3 outline_normal) {
	int id = int(id_uv + 0.5);
	if (vat_rows_per_frame < 0) {
		vat_sample_bones(id, frames, position, normal, outline_normal);
		// `frames.x` is a whole frame. For a model with a grounded bone what it has over a whole number says how the
		// instance is turned about its upright (EnemyView.grounded_data): inside a shader MODEL_MATRIX has not that turn.
		ivec2 entry = ivec2((id % vat_ids_per_row) * 3, id / vat_ids_per_row);
		if (vat_grounded >= 0 && int(texelFetch(vat_texture, entry, 0).w + 0.5) == vat_grounded) {
			float yaw = (frames.x - floor(frames.x + 0.5)) / 0.98 * 6.28318531;
			position = vat_unturn(position, yaw);
			normal = vat_unturn(normal, yaw);
			outline_normal = vat_unturn(outline_normal, yaw);
		}
		return;
	}
	ivec2 a = vat_texel(id, frames.x);
	ivec2 b = vat_texel(id, frames.y);
	position = mix(texelFetch(vat_texture, a, 0).xyz, texelFetch(vat_texture, b, 0).xyz, frames.z);
	vec4 na = texelFetch(vat_texture, a + ivec2(1, 0), 0);
	vec4 nb = texelFetch(vat_texture, b + ivec2(1, 0), 0);
	normal = normalize(mix(vat_decode_normal(na.xy), vat_decode_normal(nb.xy), frames.z));
	outline_normal = normalize(mix(vat_decode_normal(na.zw), vat_decode_normal(nb.zw), frames.z));
}

// A horde (EnemyHordeView): an instance stands where it was last heard to go and says which slot it is (x of its custom
// data); how it gets there is here, three texels a slot: (way back to where it comes from, turn back), (when it set out,
// for how long, clip * 8 + rate, phase), (when it last attacked, how fast: 0 not at all). The same movement and the same
// fades as EnemyView's on the CPU.
uniform bool horde = false;
uniform sampler2D horde_data : filter_nearest, repeat_disable;
uniform float horde_now = 0.0;
uniform vec3 horde_clips[3];  // idle, walk, run: first frame, frames, frames a second
uniform vec3 horde_attack = vec3(0.0, 1.0, 30.0);  // the same of its attack, which plays once
uniform float horde_fade = 0.15;  // EnemyView.FADE_TIME
// EnemyView: SPARSE_STEP, MAX_OVERSHOOT, SPARSE_OVERSHOOT, MAX_STEP_TIME
uniform vec4 horde_overshoot = vec4(0.12, 1.25, 2.0, 0.25);

// frames: for vat_sample. back: how far this instance still is from where it is placed, metres and radians.
void horde_sample(vec4 own, out vec4 frames, out vec4 back) {
	int slot = int(own.x + 0.5);
	ivec2 at = ivec2((slot % 256) * 3, slot / 256);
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
	vec4 blow = texelFetch(horde_data, at + ivec2(2, 0), 0);
	float into = (horde_now - blow.x) * blow.y;
	float whole = (horde_attack.y - 1.0) / horde_attack.z;
	if (blow.y > 0.0 && into >= 0.0 && into < whole + horde_fade) {
		float stride = frames.z > 0.5 ? frames.y : frames.x;
		float last = horde_attack.x + horde_attack.y - 1.0;
		float t = min(into * horde_attack.z, horde_attack.y - 1.0);
		float first = horde_attack.x + floor(t);
		float then = min(first + 1.0, last);
		if (into > whole) {
			frames = vec4(last, stride, (into - whole) / horde_fade, 0.0);
		} else if (into < horde_fade) {
			frames = vec4(stride, fract(t) > 0.5 ? then : first, into / horde_fade, 0.0);
		} else {
			frames = vec4(first, then, fract(t), 0.0);
		}
	}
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
