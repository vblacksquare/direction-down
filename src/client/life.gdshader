shader_type spatial;
render_mode specular_disabled;
// The small life round the player (AmbientLife): one mesh per kind in a MultiMesh, vertex colour times `tint`.
// INSTANCE_CUSTOM per kind:
//   crawler (0): phase, how much it moves        flyer (1): phase
//   swarm (2): phase, how far it strays, how quick      drift (3): where in the box (x, y, z, 0..1)

uniform int motion = 0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float glow = 0.0;
// Swarms: how quick they circle and how far they float up. Drift: how hard the wind takes it.
uniform float speed = 1.0;
uniform float rise = 0.0;
// Drift: which way the flakes are carried.
uniform vec3 drift_way = vec3(0.8, -0.32, 0.45);
// Drift: the box of flakes that goes with the player.
uniform vec3 focus;
uniform vec3 box = vec3(36.0, 10.0, 36.0);

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/weather_surface.gdshaderinc"
#include "res://src/client/painted_light.gdshaderinc"
#include "res://src/client/view_clearing.gdshaderinc"

mat3 turned(float a, float b) {
	return mat3(vec3(cos(a), 0.0, -sin(a)), vec3(0.0, 1.0, 0.0), vec3(sin(a), 0.0, cos(a)))
		* mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(b), sin(b)), vec3(0.0, -sin(b), cos(b)));
}

void vertex() {
	float phase = INSTANCE_CUSTOM.x * 6.283;
	if (motion == 0) {
		// Legs work while it walks.
		VERTEX.y += abs(VERTEX.x) * sin(TIME * 26.0 + phase + VERTEX.z * 40.0) * 0.2 * INSTANCE_CUSTOM.y;
	} else if (motion == 1) {
		VERTEX.y += abs(VERTEX.x) * sin(TIME * 17.0 + phase) * 1.1;
	} else if (motion == 2) {
		float scale = max(length(MODEL_MATRIX[0].xyz), 0.001);
		float t = TIME * speed * (0.6 + INSTANCE_CUSTOM.z) + phase * 3.0;
		vec3 off = vec3(sin(t * 1.3) + 0.3 * sin(t * 3.1), 0.5 * sin(t * 0.9 + phase), cos(t * 1.1) + 0.3 * cos(t * 2.7))
			* INSTANCE_CUSTOM.y;
		float up = 0.0;
		float size = 1.0;
		if (rise > 0.0) {
			up = fract(TIME * speed * 0.14 + INSTANCE_CUSTOM.x * 7.0);
			// Comes out of nothing and goes back to it.
			size = smoothstep(0.0, 0.15, up) * (1.0 - smoothstep(0.8, 1.0, up));
		}
		VERTEX = VERTEX * size + (off + vec3(0.0, up * rise, 0.0)) / scale;
	} else {
		vec3 carried = drift_way * TIME * speed * (0.6 + 0.8 * weather_wind)
			+ vec3(sin(TIME * 0.7 + phase), 0.25 * sin(TIME * 1.1 + phase * 2.0), cos(TIME * 0.6 + phase)) * 0.7;
		vec3 centre = focus + vec3(0.0, box.y * 0.5 - 1.0, 0.0);
		vec3 at = mod(INSTANCE_CUSTOM.xyz * box + carried - centre + box * 0.5, box) - box * 0.5;
		// Small towards the edges of the box, so nothing pops in or out.
		vec3 edge = 1.0 - smoothstep(box * 0.38, box * 0.5, abs(at));
		float size = edge.x * edge.y * edge.z;
		float tumble = TIME * (1.0 + INSTANCE_CUSTOM.y * 2.0) * (0.5 + 0.5 * weather_wind);
		mat3 spin = turned(tumble * 0.7 + phase, tumble + phase * 3.0);
		VERTEX = spin * VERTEX * size + centre + at;
		NORMAL = spin * NORMAL;
	}
}

void fragment() {
	if (in_clearing(VERTEX, FRAGCOORD.xy, VIEW_MATRIX, IN_SHADOW_PASS)) {
		discard;
	}
	ALBEDO = COLOR.rgb * tint.rgb;
	EMISSION = ALBEDO * glow * 2.0;
	ROUGHNESS = 1.0;
}
