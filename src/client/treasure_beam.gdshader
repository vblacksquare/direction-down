// The light that stands out of a container just opened (Fx "treasure"): rays that thin away upward and toward the
// sides of the cone they are drawn on, so that neither its rim nor its outline shows.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.8, 0.4);
uniform float strength = 0.35;
uniform float height = 1.8;

varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	float up = clamp(local.y / height + 0.5, 0.0, 1.0);
	float round_side = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float angle = atan(local.x, local.z + 0.00001);
	float rays = 0.55 + 0.45 * sin(angle * 7.0 + TIME * 3.0) * sin(angle * 4.0 - TIME * 2.0);
	float fade = 1.0 - up;
	ALBEDO = color * strength * fade * fade * round_side * round_side * (0.5 + rays);
}
