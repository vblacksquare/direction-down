shader_type spatial;
// The light of a watchtower in the air of the city (city_watch_view.gd): a cone from the lamp, seen as haze lit from
// inside. No hard edge anywhere: it thins to nothing at its sides, and fades out before it cuts into the ground or
// a wall behind it.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(0.72, 0.83, 1.0);
uniform float strength = 0.16;
// Metres over which it fades out in front of whatever is behind it.
uniform float soft = 2.6;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear, repeat_disable;

varying float along; // 0 at the lamp, 1 at the far end
varying vec3 world_at;

float grain(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n = dot(i, vec3(1.0, 57.0, 113.0));
	vec4 a = fract(sin(vec4(n, n + 1.0, n + 57.0, n + 58.0)) * 43758.5453);
	vec4 b = fract(sin(vec4(n + 113.0, n + 114.0, n + 170.0, n + 171.0)) * 43758.5453);
	vec4 c = mix(a, b, f.z);
	return mix(mix(c.x, c.y, f.x), mix(c.z, c.w, f.x), f.y);
}

void vertex() {
	along = 0.5 - VERTEX.y;
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float room = -behind.z / behind.w + VERTEX.z;
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float edge = facing * facing;
	// Brightest near the lamp; gone at the very tip and before the far end.
	float run = smoothstep(0.0, 0.08, along) * (1.0 - 0.6 * along) * (1.0 - smoothstep(0.88, 1.0, along));
	float haze = 0.75 + 0.5 * grain(world_at * 0.45 + vec3(0.0, -TIME * 0.35, TIME * 0.2));
	float near = smoothstep(0.5, 6.0, -VERTEX.z);
	ALBEDO = color;
	ALPHA = strength * edge * run * haze * clamp(room / soft, 0.0, 1.0) * near;
}
