shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Flowers and bushes of the level scatter: one mesh per kind in a MultiMesh. Vertex colour (dark at the root, light
// at the tip) times the instance colour; wind sways the upper part more than the root; instances shrink away
// with distance so the edge of the scatter does not pop.

uniform float sway = 0.22;
uniform float wind_speed = 1.7;
uniform float fade_start = 55.0;
uniform float fade_end = 75.0;

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/weather_surface.gdshaderinc"
#include "res://src/client/painted_light.gdshaderinc"
#include "res://src/client/view_clearing.gdshaderinc"
#include "res://src/client/bend.gdshaderinc"

varying vec3 cloud_tint;
varying float mist;

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	cloud_tint = cloud_light(base, CAMERA_POSITION_WORLD, TIME);
	mist = low_mist_at(base, CAMERA_POSITION_WORLD);
	float fade = 1.0 - smoothstep(fade_start, fade_end, distance(base, CAMERA_POSITION_WORLD));
	float h = max(VERTEX.y, 0.0);
	float phase = base.x * 0.35 + base.z * 0.27;
	float gust = sin(TIME * wind_speed + phase) + 0.5 * sin(TIME * wind_speed * 2.3 + phase * 1.7);
	VERTEX.x += gust * sway * weather_wind * h * h;
	VERTEX.z += cos(TIME * wind_speed * 0.8 + phase) * sway * weather_wind * 0.6 * h * h;
	if (bend_count > 0) {
		vec3 bent = bent_away(base);
		float upper = min(h, 1.0);
		VERTEX.xz += bend_local(bent.xy, MODEL_MATRIX) * 0.45 * upper;
		VERTEX.y *= 1.0 - 0.3 * bent.z * upper;
	}
	VERTEX *= fade;
}

void fragment() {
	if (in_clearing(VERTEX, FRAGCOORD.xy, VIEW_MATRIX, IN_SHADOW_PASS)) {
		discard;
	}
	// Vertex colours are linear (glTF). Both faces are lit like the ground under them (up-facing normal): the back
	// would otherwise be lit from below and come out nearly black.
	ALBEDO = mix(COLOR.rgb * (1.0 - 0.3 * weather_wet), weather_cover_color.rgb, weather_cover * 0.55) * cloud_tint;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 1.0;
	ALBEDO *= 1.0 - mist;
	EMISSION = low_mist.rgb * mist;
}
