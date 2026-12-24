shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
// Ribbons drawn through the points something has passed: heat behind the tips of the mage's cloak (mage_wake.gd), the blood
// that flies to her (mage_hoard.gd). Strips of MageFx.strips_mesh: VERTEX.x: across, -1 to 1, VERTEX.y: along, 0 the oldest
// point to 1 the newest; UV2.y: which ribbon it is, 0 to 1.

#include "mage_common.gdshaderinc"

// The points of all ribbons one after another, `count` of each, the oldest first.
uniform vec3 points[48];
uniform int count = 16;
uniform float ribbons = 1.0;
uniform float wide = 0.05;
uniform float strength = 1.0;  // 0 to 1: how much of it there is
uniform float blood = 0.0;  // 1: blood with an ember in its head, 0: fire
uniform float time = 0.0;

varying float along;
varying float across;
varying flat float number;

vec3 point(int ribbon, int k) {
	return points[ribbon * count + clamp(k, 0, count - 1)];
}

void vertex() {
	number = UV2.y;
	along = VERTEX.y;
	across = VERTEX.x;
	int ribbon = int(round(UV2.y * ribbons));
	float at = along * float(count - 1);
	int k = min(int(at), count - 2);
	float f = at - float(k);
	vec3 a = point(ribbon, k - 1);
	vec3 b = point(ribbon, k);
	vec3 c = point(ribbon, k + 1);
	vec3 d = point(ribbon, k + 2);
	vec3 on = 0.5 * (2.0 * b + (c - a) * f + (2.0 * a - 5.0 * b + 4.0 * c - d) * f * f + (3.0 * b - a - 3.0 * c + d) * f * f * f);
	vec3 way = 0.5 * ((c - a) + 2.0 * (2.0 * a - 5.0 * b + 4.0 * c - d) * f + 3.0 * (3.0 * b - a - 3.0 * c + d) * f * f);
	vec3 look = on - INV_VIEW_MATRIX[3].xyz;
	vec3 side = cross(way, look);
	side = length(side) > 0.00001 ? normalize(side) : vec3(0.0);
	// Never thick before the eye.
	float w = wide * strength * pow(max(along, 0.0), 0.75) * sqrt(max(1.0 - pow(max(along, 0.0), 16.0), 0.0)) * smoothstep(0.6, 4.0, length(look));
	VERTEX = (VIEW_MATRIX * vec4(on + side * VERTEX.x * w, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	// Torn more and more towards its end.
	float torn = texture(noise, vec2(across * 0.16 + number * 0.37, along * 0.55 - time * 0.9)).g;
	float edge = 1.0 - abs(across);
	float there = edge + (torn - 0.5) * (1.6 - along) * 1.5 - (1.0 - along) * mix(0.75, 0.35, blood);
	float heat = along * along * 0.52 + edge * 0.2 + (torn - 0.5) * 0.5 + 0.02;
	vec3 clot = mix(blood_color(0.35 + 0.5 * edge * along + (torn - 0.5) * 0.4, 0.15), fire_color(heat + 0.12), cut(0.80, along) * cut(0.45, edge));
	ALBEDO = mix(fire_color(heat), clot, blood);
	ALPHA = cut(0.06, there) * mix(0.55 + 0.45 * along, 1.0, blood) * step(0.01, strength);
}
