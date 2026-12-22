// A spark rising from an area of a hero (AreaParticles): a soft round dot that faces the screen. COLOR.a fades it.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform, fog_disabled;

uniform float glow = 1.8;

void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	VERTEX = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz + vec3(VERTEX.xy * s, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float dot_shape = smoothstep(1.0, 0.0, d);
	ALBEDO = COLOR.rgb * glow * dot_shape * dot_shape * COLOR.a;
}
