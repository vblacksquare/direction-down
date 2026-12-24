shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;
// The light that stands along the edge of the sea of blood (mage_sea.gd), with runes that turn in it and go out upwards.
// Mesh (MageFx.strip_mesh): UV: round the circle, up. The runes are those of the sigil's outer band.

#include "mage_common.gdshaderinc"

uniform sampler2D sigil : filter_linear_mipmap, repeat_disable;
uniform float radius = 18.0;
uniform float tall = 2.0;
uniform float time = 0.0;
uniform float flood = 1.0;
uniform float strength = 1.0;
// How many times the band goes round.
uniform float bands = 5.0;

varying float far;

void vertex() {
	float turn = UV.x * TAU;
	vec3 at = MODEL_MATRIX[3].xyz + vec3(cos(turn), 0.0, sin(turn)) * (radius * flood - 1.3);
	at.y = ground_at(at) + 0.15 + UV.y * tall;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	far = -VERTEX.z;
}

void fragment() {
	float u = UV.x * bands + time * 0.02;
	float a = fract(u) * TAU;
	float v = (UV.y - 0.16) / 0.58;
	float line = 0.0;
	if (v > 0.0 && v < 1.0) {
		vec2 q = vec2(cos(a), sin(a)) * mix(0.69, 0.875, v);
		line = textureLod(sigil, q * 0.5 + 0.5, clamp(log2(far / 11.0), 0.0, 3.0)).r;
	}
	float rays = texture(noise, vec2(UV.x * 7.0, UV.y * 0.12 - time * 0.06)).a;
	float light = pow(max(1.0 - UV.y, 0.0), 2.4) * mix(0.25, 1.0, rays);
	float own = texture(noise, vec2(UV.x * 3.0, time * 0.11)).r;  // some runes burn brighter, others are nearly out
	vec3 c = vec3(0.42, 0.0, 0.010) * light + vec3(1.05, 0.012, 0.03) * line * mix(0.25, 1.0, own) * (1.0 - 0.6 * UV.y);
	// Gone where it would stand in the eye.
	ALBEDO = c * strength * smoothstep(1.0, 5.0, far);
}
