shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform, fog_disabled;
// A soft round glow that faces the eye (MageFx.glow): a flash, the shine round a hand, light in the spray. The quad's
// corners are 1 from its middle; it fades where it meets something solid.

uniform vec3 color = vec3(1.0, 0.1, 0.0);
uniform float strength = 1.0;
uniform float size = 1.0;
// How far before a surface it starts to fade, metres.
uniform float fade = 0.8;
// Above 0: thin rays stand out of it, so many.
uniform float rays = 0.0;
uniform float turn = 0.0;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;

void vertex() {
	vec3 at = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	UV = VERTEX.xy;
	VERTEX = at + vec3(VERTEX.xy * size, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float r = length(UV);
	float a = atan(UV.y, UV.x);
	float star = rays > 0.0 ? pow(abs(cos(a * rays * 0.5 + turn)), 14.0) * 0.6 + pow(abs(cos(a * (rays * 0.5 + 1.0) - turn * 1.7)), 26.0) * 0.4 : 0.0;
	float soft = pow(clamp(1.0 - r, 0.0, 1.0), 2.4) + star * pow(clamp(1.0 - r, 0.0, 1.0), 1.4) * 0.6;
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float room = clamp((VERTEX.z - behind.z / behind.w) / fade, 0.0, 1.0);
	ALBEDO = color * strength * soft * room;
	ALPHA = 1.0;
}
