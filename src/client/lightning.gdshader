shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// A stroke of lightning (LightningStroke): the bolt (halo 0), UV.x across it, or the lit cloud it comes out of (halo 1).

uniform vec3 color : source_color = vec3(0.72, 0.84, 1.0);
uniform float power = 1.0;
uniform float halo = 0.0;

void fragment() {
	float shape;
	if (halo > 0.5) {
		shape = pow(max(1.0 - length(UV * 2.0 - 1.0), 0.0), 2.0) * 0.55;
	} else {
		float across = clamp(1.0 - abs(UV.x * 2.0 - 1.0), 0.0, 1.0);
		shape = (smoothstep(0.35, 0.8, across) * 5.0 + across * across * 0.6) * UV.y;
	}
	ALBEDO = color * shape * power;
}
