shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
// What streams to the mage's hand before a spell (ruda_gather.gd): sparks or drops of blood that spiral in from round her
// feet, drawn out along their way. Strips (RudaFx.gather_mesh): VERTEX.x: across, -1 to 1, VERTEX.y: along, 0 the tail to
// 1 the head. UV: two random numbers; UV2.y: its number, 0 to 1; COLOR: four random numbers of its own.

#include "ruda_common.gdshaderinc"

// 0 to 1: how far the spell is.
uniform float drawn_in = 0.0;
uniform vec3 to = vec3(0.0, 1.4, 0.0);  // the hand, from where the node stands, along the world's axes
uniform float wide_from = 2.6;
uniform float turns = 0.75;
uniform float blood = 0.0;  // 1: drops of blood, 0: sparks of fire
uniform float share = 1.0;

varying flat vec4 own;
varying float along;

// Where a strip with these random numbers is when the share k of its way is behind it.
vec3 way(float k, vec2 dice, vec4 mine) {
	k = clamp(k, 0.0, 1.0);
	float near = k * k * (1.6 - 0.6 * k);
	float a = dice.x * TAU + turns * TAU * near;
	float r = mix(0.9, wide_from, dice.y) * (1.0 - near);
	float up = mix(-0.5, 0.7, mine.x) * (1.0 - near) + 0.5 * sin(PI * near) * mine.y;
	return to * near + vec3(cos(a) * r, up, sin(a) * r);
}

void vertex() {
	own = COLOR;
	along = VERTEX.y;
	float late = own.z * 0.5;
	float k = (drawn_in - late) / (1.0 - late);
	float long_ = mix(0.07, 0.16, own.w) * (0.4 + k);
	vec3 base = MODEL_MATRIX[3].xyz;
	vec3 at = base + way(k - (1.0 - along) * long_, UV, COLOR);
	vec3 ahead = base + way(k - (1.0 - along) * long_ + 0.02, UV, COLOR) - at;
	vec3 look = normalize(at - INV_VIEW_MATRIX[3].xyz);
	vec3 side = cross(ahead, look);
	side = length(side) > 0.0001 ? normalize(side) : INV_VIEW_MATRIX[0].xyz;
	float wide = mix(0.014, 0.040, own.y * own.w) * mix(1.0, 1.5, blood) * pow(max(along, 0.0), 1.2) * sqrt(max(1.0 - pow(max(along, 0.0), 9.0), 0.0)) * smoothstep(0.0, 0.12, k);
	if (k <= 0.0 || k >= 0.998 || UV2.y > share) {
		wide = 0.0;
	}
	VERTEX = (VIEW_MATRIX * vec4(at + side * VERTEX.x * wide, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	UV = vec2(VERTEX.x, along);
	UV2.x = k;
}

void fragment() {
	vec3 fire = fire_color(mix(0.45, 1.0, along * (0.5 + 0.5 * UV2.x)));
	ALBEDO = mix(fire, blood_color(0.5 + 0.35 * along, 0.25), blood);
}
