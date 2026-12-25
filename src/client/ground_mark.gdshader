shader_type spatial;
// Marks on the ground (GroundTracks): one flat patch per mark, bent over the terrain here, whose height it reads from a
// texture. Lit like the ground it lies on.
// Mesh: a square from -1 to 1 in x and z, UV the same. INSTANCE_CUSTOM: when it was laid on the clock `now`, how strong
// it is, a random number.
render_mode cull_disabled, blend_mix, depth_draw_never, specular_disabled, skip_vertex_transform;

// GroundMarkDef.SHAPES.
uniform int shape = 1;
uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 color : source_color = vec4(0.05, 0.045, 0.045, 1.0);
uniform vec3 glow : source_color = vec3(1.0, 0.32, 0.06);
uniform float glow_time = 0.0;
uniform float now = 0.0;
uniform float life = 40.0;
uniform float fade = 0.4;
uniform float dry_share = 1.0;
uniform float view_end = 90.0;

#include "res://src/client/meadow.gdshaderinc"
#include "res://src/client/weather_surface.gdshaderinc"
#include "res://src/client/ground_blend.gdshaderinc"
#include "res://src/client/painted_light.gdshaderinc"

varying vec3 world_pos;
varying vec3 ground_up;
varying float age;
varying float strength;
varying float seed;

float node_height(ivec2 p) {
	return texelFetch(ground_height, clamp(p, ivec2(0), ivec2(int(ground_size) - 1)), 0).r;
}

// The ground as its triangles are (LevelGenerator.triangle_height).
float ground_at(vec2 xz) {
	vec2 g = xz + vec2(ground_origin - 0.5);
	ivec2 i = ivec2(floor(g));
	vec2 f = fract(g);
	float a = node_height(i);
	float b = node_height(i + ivec2(1, 0));
	float c = node_height(i + ivec2(0, 1));
	float d = node_height(i + ivec2(1, 1));
	return f.x >= f.y ? a + f.x * (b - a) + f.y * (d - b) : a + f.x * (d - c) + f.y * (c - a);
}

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	age = now - INSTANCE_CUSTOM.x;
	strength = INSTANCE_CUSTOM.y;
	seed = INSTANCE_CUSTOM.z;
	vec3 up = vec3(0.0, 1.0, 0.0);
	if (ground_size > 0.0) {
		at.y = ground_at(at.xz) + 0.012;
		up = normalize(vec3(ground_at(at.xz - vec2(0.4, 0.0)) - ground_at(at.xz + vec2(0.4, 0.0)), 0.8,
				ground_at(at.xz - vec2(0.0, 0.4)) - ground_at(at.xz + vec2(0.0, 0.4))));
	}
	world_pos = at;
	vec3 seen = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	// A little towards the eye, or the ground would show through between the corners.
	seen *= 1.0 - min(0.004 + 0.03 / max(length(seen), 0.5), 0.05);
	if (age < 0.0 || age > life) {
		seen = vec3(0.0);  // nothing to draw
	}
	VERTEX = seen;
	ground_up = (VIEW_MATRIX * vec4(up, 0.0)).xyz;
	NORMAL = ground_up;
}

float oval(vec2 p, vec2 mid, vec2 radii) {
	return 1.0 - smoothstep(0.75, 1.05, length((p - mid) / radii));
}

// Distance to the nearest edge between scattered cells.
float cell_edge(vec2 p) {
	vec2 base = floor(p);
	float first = 9.0;
	float second = 9.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 c = base + vec2(float(i), float(j));
			float d = length(c + 0.15 + 0.7 * vec2(hash12(c + 3.1), hash12(c + 17.7)) - p);
			if (d < first) {
				second = first;
				first = d;
			} else {
				second = min(second, d);
			}
		}
	}
	return second - first;
}

// How deep the mark is at p.
float depth_at(vec2 p) {
	if (shape == 0) {
		float sole = max(oval(p, vec2(0.08, -0.4), vec2(0.78, 0.56)), oval(p, vec2(0.0, 0.6), vec2(0.58, 0.38)));
		sole = max(sole, oval(p, vec2(0.12, 0.1), vec2(0.45, 0.5)));
		// The tread.
		return sole * (0.78 + 0.22 * step(0.0, sin(p.y * 21.0)));
	}
	if (shape == 3) {
		float out_deep = 0.0;
		for (int i = 0; i < 3; i++) {
			float y = -0.65 + 0.6 * float(i);
			vec2 q = vec2(abs(p.x), p.y);
			out_deep = max(out_deep, oval(q, vec2(0.55 + 0.22 * float(i % 2), y), vec2(0.13, 0.2)));
		}
		return out_deep;
	}
	vec2 q = abs(p) + 0.12 * (vnoise(p * 3.0 + seed * 40.0) - 0.5);
	return 1.0 - smoothstep(0.72, 0.9, max(max(q.x, q.y), (q.x + q.y) * 0.66));
}

void fragment() {
	float r = length(UV);
	float a = 0.0;
	vec3 col = color.rgb;
	vec3 hot = vec3(0.0);
	float heat = glow_time > 0.0 ? 1.0 - smoothstep(0.0, glow_time, age) : 0.0;
	if (shape == 1) {
		// Soot thrown outwards: a ragged blot with tongues, blackest in the middle.
		float turn = atan(UV.y, UV.x);
		float tongues = vnoise(vec2(cos(turn), sin(turn)) * 3.2 + seed * 50.0);
		float rim = 0.5 + 0.5 * tongues;
		a = 1.0 - smoothstep(rim * 0.45, rim, r);
		if (a > 0.0) {
			float grain = vnoise(world_pos.xz * 5.0) * 0.6 + vnoise(world_pos.xz * 17.0) * 0.4;
			a *= 0.72 + 0.5 * grain;
			col = mix(color.rgb, color.rgb * 2.6 + 0.02, smoothstep(0.45, 0.85, grain) * smoothstep(0.1, 0.5, r));
			float core = 1.0 - smoothstep(0.1, 0.62, r / rim);
			// The embers in its cracks are the dearest part of it: only while there are any.
			if (heat * core > 0.0) {
				float veins = 1.0 - smoothstep(0.02, 0.16, cell_edge(world_pos.xz * 8.0 + 0.9 * vnoise(world_pos.xz * 6.0)));
				veins *= smoothstep(0.35, 0.7, vnoise(world_pos.xz * 3.3 + seed * 20.0));
				hot = glow * (veins * core * (0.6 + 0.4 * sin(TIME * 5.0 + grain * 20.0)) * 2.6 + core * heat * 0.12)
						* heat * heat;
			}
		}
	} else if (shape == 2) {
		// The ground broken by a blow: cracks running out from a crushed middle.
		vec2 bent = UV * (2.8 + 1.6 * (1.0 - r)) + seed * 30.0;
		bent += 0.25 * (vnoise(world_pos.xz * 2.5) - 0.5);
		float reach = 1.0 - smoothstep(0.45, 0.98, r + 0.3 * (vnoise(world_pos.xz * 1.7 + 9.0) - 0.5));
		float line = 1.0 - smoothstep(0.03, 0.05 + 0.09 * reach, cell_edge(bent));
		float dust = (1.0 - smoothstep(0.1, 0.75, r)) * (0.25 + 0.35 * vnoise(world_pos.xz * 6.0));
		a = max(line * reach, dust * 0.8);
	} else if (shape == 5) {
		vec4 drawn = texture(picture, UV * 0.5 + 0.5);
		a = drawn.a;
		col *= drawn.rgb;
	} else {
		// A print: dark where it is deep, its far edge catching the light.
		float deep = depth_at(UV);
		float edge = depth_at(UV + vec2(0.09, 0.07)) - deep;
		a = max(deep, max(edge, 0.0) * 0.5);
		col = mix(col, vec3(0.34, 0.34, 0.33), clamp(edge, 0.0, 1.0) * 0.6);
	}
	float soft = max(weather_wet, settled(world_pos, 1.0));
	a *= color.a * strength * mix(dry_share, 1.0, soft);
	a *= smoothstep(0.0, 0.12, age) * (1.0 - smoothstep(life * (1.0 - fade), life, age));
	a *= 1.0 - smoothstep(view_end * 0.6, view_end, length(VERTEX));
	// Nothing of it here: half of the patch and more. Left out before it is lit, which costs more than all of the above.
	if (a < 0.004) {
		discard;
	}
	ALBEDO = col;
	NORMAL = normalize(ground_up);  // not turned round on a mirrored print
	EMISSION = hot;
	ALPHA = clamp(a, 0.0, 1.0);
	ROUGHNESS = 1.0;
}
