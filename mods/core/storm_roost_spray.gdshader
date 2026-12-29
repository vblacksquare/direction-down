// Puffs that the wind tears off the gullies, and the scud that runs low past the shelves: soft cards that face the
// camera, each born, carried off and gone again in its own time. Thin where it meets the rock and near the camera, so
// that it never hides a fight.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 colour : source_color = vec3(0.47, 0.54, 0.67);
/** Where a puff is carried in its life, metres. */
uniform vec3 carried = vec3(-7.0, 3.5, -2.8);
uniform float opacity = 0.3;
uniform sampler2D depth_map : hint_depth_texture, filter_linear;

varying float life;
varying float kind;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	// Its own: where in its life it starts, how fast it lives, how big it is.
	life = fract(TIME * INSTANCE_CUSTOM.y + INSTANCE_CUSTOM.x);
	kind = INSTANCE_CUSTOM.w;
	float size = INSTANCE_CUSTOM.z * (0.45 + life);
	vec3 centre = MODEL_MATRIX[3].xyz + carried * (life - 0.3);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(centre, 1.0));
	VERTEX *= vec3(size, size * 0.6, size);
}

void fragment() {
	vec2 from = UV * 2.0 - 1.0;
	float ragged = noise(UV * 3.0 + kind * 17.0 + life * 2.0) * 0.65 + noise(UV * 7.0 - life * 3.0 + kind * 5.0) * 0.35;
	float shape = smoothstep(1.0, 0.1, length(from)) * smoothstep(0.28, 0.72, ragged);
	float depth = textureLod(depth_map, SCREEN_UV, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float soft = clamp((-behind.z / behind.w + VERTEX.z) / 3.0, 0.0, 1.0);
	float near = smoothstep(4.0, 16.0, -VERTEX.z);
	ALBEDO = colour * (0.85 + ragged * 0.3);
	ALPHA = shape * sin(life * PI) * opacity * soft * near;
}
