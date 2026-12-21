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
