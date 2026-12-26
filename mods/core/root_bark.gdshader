shader_type spatial;
// The bark of the roots of the Great Roots (roots_view.gd): UV.x goes round a root and UV.y along it, in tiles of the
// bark texture. Moss lies on what faces up, the foot is dark and damp, and here and there a vein of cold light lives in
// the deepest cracks. COLOR.r: how close to the ground (1: buried), COLOR.g: how much the light in the cracks may
// show on this root, COLOR.b: a tone of its own.

uniform sampler2D bark_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 bark_moss : source_color = vec3(0.14, 0.24, 0.17);
uniform vec3 glow_color : source_color = vec3(0.42, 0.78, 1.0);
uniform float glow_energy = 1.1;

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/weather_surface.gdshaderinc"
#include "res://src/client/painted_light.gdshaderinc"

varying vec3 world_pos;
varying vec3 world_nrm;
varying vec3 cloud_tint;
varying float mist;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	cloud_tint = mix(vec3(1.0), cloud_light(world_pos, CAMERA_POSITION_WORLD, TIME), 0.5);
	mist = low_mist_at(world_pos, CAMERA_POSITION_WORLD);
}

void fragment() {
	vec4 alb = texture(bark_albedo, UV);
	// The same bark several times larger, turned: broad ridges, and no repeat to be seen along a long root.
	vec4 big = texture(bark_albedo, UV * vec2(0.5, 0.23) + vec2(0.37, 0.11));
	float height = alb.a;
	vec3 col = alb.rgb * mix(0.72, 1.12, big.a) * mix(0.82, 1.08, COLOR.b);
	vec3 nrm = normalize(world_nrm);
	float ragged = vnoise(world_pos.xz * 0.85 + world_pos.y * 0.4) * 0.6 + vnoise(world_pos.xz * 3.3) * 0.4 - 0.5;
	// Moss: on the backs, in the cracks first; and climbing from the ground.
	float lie = smoothstep(0.38, 0.72, nrm.y + ragged * 0.85 - height * 0.28 + 0.06);
	float climbing = smoothstep(0.55, 0.95, COLOR.r + ragged * 0.6) * 0.75;
	float mossy = clamp(max(lie, climbing), 0.0, 1.0);
	vec3 moss = bark_moss * (0.55 + 0.9 * vnoise(world_pos.xz * 5.0 + world_pos.y * 3.0)) * mix(0.75, 1.25, height);
	col = mix(col, moss, mossy);
	col *= 1.0 - 0.45 * smoothstep(0.6, 1.0, COLOR.r);

	float wet = weather_wet;
	ALBEDO = weathered(col, world_pos, nrm.y) * cloud_tint;
	ROUGHNESS = mix(0.86, 0.45, wet * (1.0 - mossy));
	SPECULAR = 0.25 * wet * (1.0 - mossy);
	AO = mix(1.0, smoothstep(0.1, 0.65, height), 0.55);
	AO_LIGHT_AFFECT = 0.35;
	vec3 n = texture(bark_normal, UV).rgb * 2.0 - 1.0;
	n.xy *= mix(1.0, 0.35, mossy);
	NORMAL_MAP = n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.3;
	// The light in the cracks: slow, in patches, only where the root carries it.
	if (COLOR.g > 0.01) {
		float alive = smoothstep(0.6, 0.78, vnoise(world_pos.xz * 0.09 + world_pos.y * 0.07));
		float breath = 0.65 + 0.35 * sin(TIME * 0.5 - UV.y * 1.7);
		EMISSION = glow_color * glow_energy * COLOR.g * alive * breath * smoothstep(0.24, 0.1, height) * (1.0 - mossy);
	}
	ALBEDO *= 1.0 - mist;
	EMISSION += low_mist.rgb * mist;
}
