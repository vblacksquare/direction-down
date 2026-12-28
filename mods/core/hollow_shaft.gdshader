shader_type spatial;
// The shaft of daylight under a hole to the sky (hollow_shapes.gd): a soft cone that adds its light to what is behind
// it, thick where it is looked into the middle of and nothing at its edge, its ends and where it meets the rock.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(0.76, 0.84, 0.95);
uniform float strength = 0.07;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float a = pow(max(facing, 0.0), 2.5);
	// Soft at the top and the floor, streaked round about.
	a *= smoothstep(0.0, 0.2, UV.y * 2.0) * (1.0 - smoothstep(0.62, 0.98, UV.y * 2.0));
	a *= 0.72 + 0.28 * sin(UV.x * 43.98 + UV.y * 5.0) * sin(UV.x * 18.85);
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	a *= clamp((VERTEX.z - behind.z / behind.w) / 4.0, 0.0, 1.0);
	// Not a wall of white when the camera stands in it.
	a *= smoothstep(1.0, 16.0, -VERTEX.z);
	ALBEDO = tint;
	ALPHA = a * strength;
}
