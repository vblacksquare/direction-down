shader_type spatial;
render_mode unshaded, cull_back, depth_draw_always, shadows_disabled, fog_disabled, skip_vertex_transform;
// The columns of smoke of the evacuation's fire (Hellfire): lumpy low-poly puffs, one MultiMesh instance each, that
// rise from the land, grow, drift off and come anew.

#include "res://src/client/hellfire_front.gdshaderinc"
#include "res://src/client/hellfire_sky.gdshaderinc"

uniform vec3 ember_color : source_color = vec3(1.0, 0.55, 0.16);
uniform vec3 ember_deep : source_color = vec3(0.56, 0.09, 0.02);

// How fast a column's smoke climbs, m/s.
const float RISE = 15.0;

varying flat float seed;
// How low in its column, 1 at the foot.
varying float low;
varying float off;
varying vec2 way;
varying vec3 world_normal;

void vertex() {
	vec3 at = vec3(0.0);
	float radius = 0.0;
	low = 0.0;
	// INSTANCE_CUSTOM: its turn in the column (0 to 1), how high the column goes, how thick its foot is and the second
	// after the shot it starts.
	seed = fract(INSTANCE_CUSTOM.x * 13.0 + INSTANCE_CUSTOM.w * 7.0);
	vec3 base = MODEL_MATRIX[3].xyz;
	float top = INSTANCE_CUSTOM.y;
	float age = since - INSTANCE_CUSTOM.w;
	float along = fract(INSTANCE_CUSTOM.x + max(age, 0.0) * RISE / top);
	// None where the column has not climbed to yet.
	if (age > 0.0 && along * top <= age * RISE * 2.4 + 6.0) {
		radius = INSTANCE_CUSTOM.z * (0.65 + 2.1 * along) * (0.82 + 0.36 * fract(seed * 5.3))
				* smoothstep(0.0, 0.07, along) * (1.0 - smoothstep(0.78, 1.0, along)) * smoothstep(0.0, 0.5, age);
	}
	float height = along * top;
	at = base + vec3(0.0, height, 0.0);
	at.xz += WIND * along * along * top * 0.26
			+ vec2(sin(seed * 23.0 + TIME * 0.31), cos(seed * 41.0 + TIME * 0.27)) * INSTANCE_CUSTOM.z * (0.35 + along);
	low = 1.0 - smoothstep(0.02, 0.3, along);
	// None that would fill the picture.
	radius *= smoothstep(radius * 5.0 + 20.0, radius * 11.0 + 40.0, distance(at, CAMERA_POSITION_WORLD));
	// Each tumbles slowly in its own way.
	float turn = seed * 40.0 + TIME * (0.15 + 0.2 * seed);
	mat3 spin = mat3(vec3(cos(turn), 0.0, sin(turn)), vec3(0.0, 1.0, 0.0), vec3(-sin(turn), 0.0, cos(turn)));
	float tilt = seed * 17.0;
	spin = spin * mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(tilt), sin(tilt)), vec3(0.0, -sin(tilt), cos(tilt)));
	vec3 world = at + spin * VERTEX * radius;
	world_normal = normalize(spin * NORMAL);
	off = distance(world, CAMERA_POSITION_WORLD);
	way = (world - CAMERA_POSITION_WORLD).xz;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(world_normal);
	float facing = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	// Flat tones with clean edges: lit from the fires below, a shade lighter above, a thin bright rim against the glow.
	float below = smoothstep(0.02, 0.06, -n.y + 0.16 + 0.1 * sin(n.x * 7.0 + seed * 9.0) * sin(n.z * 6.0));
	float top = smoothstep(0.42, 0.46, n.y);
	vec3 body = smoke_color;
	vec3 col = body * (0.86 + 0.24 * seed);
	col = mix(col, body * 1.3, top);
	vec3 lit = mix(mix(body, horizon_color, 0.45), mix(ember_deep, ember_color, low * low * 0.7) * (0.8 + 0.6 * low), low);
	col = mix(col, lit, below);
	float rim = 1.0 - smoothstep(0.3, 0.34, facing);
	col = mix(col, horizon_color * 0.75, rim * (1.0 - top) * 0.7);
	// Its foot glows whichever way it faces.
	col += ember_deep * low * low * 0.45;
	// Far off it stays a dark shape against the glow.
	ALBEDO = mix(col, horizon_glow(way), haze_share(off) * 0.62);
	ALPHA = 1.0;
}
