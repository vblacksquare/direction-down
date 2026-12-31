shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// A great broken thing far off the Threshold (threshold_hole_vista.gd). As the station is swallowed it goes: its near end
// first, drawn out towards the hole as it breaks into its faces.

#include "res://mods/core/threshold_hole_light.gdshaderinc"

// 0 whole, 1 gone.
uniform float taken = 0.0;
// Metres from its middle to its far end.
uniform float extent = 200.0;

varying vec3 world;
varying vec3 way;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	way = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (taken > 0.0) {
		vec3 middle = MODEL_MATRIX[3].xyz;
		vec3 to = normalize(CAMERA_POSITION_WORLD + hole_dir * 4500.0 - middle);
		float lead = clamp(dot(world - middle, to) / extent, -1.0, 1.0);
		float go = clamp(taken * 1.7 - 0.35 + lead * 0.35, 0.0, 1.0);
		// Each face its own number, so that it comes apart.
		float own = fract(sin(dot(way + floor(VERTEX * 6.0 / extent), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		float apart = min(extent * 0.22, length(middle - CAMERA_POSITION_WORLD) * 0.05);
		world += way * own * apart * smoothstep(0.02, 0.5, go);
		// Over the top of the sky into the hole, and never nearer than it hung: nothing of this size sweeps the decks.
		float along = go * go * go;
		vec3 from = world - CAMERA_POSITION_WORLD;
		float far = length(from);
		vec3 dir = normalize(mix(from / far, hole_dir, along) + vec3(0.0, 0.7, 0.0) * sin(along * 3.14159));
		world = CAMERA_POSITION_WORLD + dir * mix(far, max(far, 4500.0), along);
	}
	// (Godot takes POSITION for every vertex once it is written anywhere: it is written always.)
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	vec3 ray = world - CAMERA_POSITION_WORLD;
	float dist = length(ray);
	vec3 n = way * (FRONT_FACING ? 1.0 : -1.0);
	ALBEDO = lit(COLOR, n, ray / dist, dist);
}
