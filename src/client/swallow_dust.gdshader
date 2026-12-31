shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Dust and sparks torn off the ground behind the front (SwallowFront), drawn out along their flight to the light.

#include "res://src/client/swallow_flight.gdshaderinc"

uniform vec3 ember : source_color = vec3(0.9, 0.64, 0.38);
uniform vec3 gold : source_color = vec3(1.0, 0.87, 0.62);

const float LIFE = 2.6;

varying float faint;
varying float spark;

void vertex() {
	vec4 own = INSTANCE_CUSTOM;
	float age = fract(clock / LIFE + own.g) * LIFE;
	float share = age / LIFE;
	vec4 from = left_from(own.r, own.b * own.b * 9.0 - 0.3, age);
	float rise = mix(1.0, 9.0, own.a);
	float reach = mix(12.0, 60.0, own.b);
	vec3 at = from.xyz + flown(share, rise, reach, (own.ab - 0.5) * 3.0);
	vec3 next = from.xyz + flown(share + 0.03, rise, reach, (own.ab - 0.5) * 3.0);
	// One in five is a spark, small and bright; the rest are soft dust.
	spark = step(0.8, fract(own.a * 7.3));
	float size = mix(mix(0.5, 1.9, own.g), mix(0.05, 0.12, own.g), spark);
	vec3 way = normalize(next - at + vec3(0.0, 0.00001, 0.0));
	vec3 aside = normalize(cross(way, at - CAMERA_POSITION_WORLD) + vec3(0.00001, 0.0, 0.0));
	float drawn_out = size + min(length(next - at) * mix(0.8, 2.2, spark), 3.5);
	at += aside * VERTEX.x * size + way * VERTEX.y * drawn_out;
	faint = from.w * strength * smoothstep(0.0, 0.25, age) * (1.0 - smoothstep(0.55, 1.0, share));
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(faint > 0.0 ? at : CAMERA_POSITION_WORLD, 1.0));
}

void fragment() {
	float soft = 1.0 - smoothstep(0.1, 1.0, length(UV * 2.0 - 1.0));
	ALBEDO = mix(vec3(0.05, 0.028, 0.018) * (1.0 + rage), mix(ember, gold, rage) * mix(1.4, 3.0, rage), spark);
	ALPHA = soft * faint * mix(mix(0.18, 0.42, rage), mix(0.6, 1.0, rage), spark);
}
