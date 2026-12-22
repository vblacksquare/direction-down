shader_type spatial;
// The hand-painted, glossy look of what the player should want to touch: chests, crates, barrels. Rich colour that
// turns cooler and deeper towards the foot, brush strokes, pale worn edges and dark creases baked into the vertex
// colours (tools/blender/build_map_objects.py: red = 1 - edge, green = occlusion; white means neither), a hard
// highlight and a warm rim. The bands of light are those of toon_light.gdshaderinc.

uniform vec4 albedo : source_color = vec4(1.0);
uniform float height = 1.0;  // of the model, metres: where the colour is lightest
uniform float metal = 0.0;  // 0: lacquered wood, 1: polished metal
uniform float edge_light = 0.8;

varying vec3 local_pos;
varying vec3 local_nrm;

void vertex() {
	local_pos = VERTEX;
	local_nrm = NORMAL;
}

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	// Strokes run up the sides and along the top.
	vec3 n = abs(local_nrm);
	vec2 uv = n.y > 0.7 ? local_pos.zx : (n.x > n.z ? local_pos.zy : local_pos.xy);
	float stroke = vnoise(uv * vec2(26.0, 3.0)) * 0.6 + vnoise(uv * vec2(9.0, 2.0) + 7.0) * 0.4;
	float worn = vnoise(uv * 14.0 + 3.0);
	float up = clamp(local_pos.y / height, 0.0, 1.0);
	float edge = 1.0 - COLOR.r;
	float crease = 1.0 - COLOR.g;

	vec3 deep = albedo.rgb * vec3(0.66, 0.56, 0.78);
	vec3 light = albedo.rgb * vec3(1.3, 1.22, 1.05) + vec3(0.02, 0.012, 0.0);
	vec3 c = mix(deep, albedo.rgb, smoothstep(0.0, 0.45, up));
	c = mix(c, light, smoothstep(0.45, 1.0, up) * 0.8);
	c *= mix(0.8, 1.18, floor(stroke * 4.0 + 0.5) / 4.0);
	c = mix(c, deep * 0.55, smoothstep(0.15, 0.75, crease));
	c = mix(c, light * 1.35 + vec3(0.07, 0.06, 0.045), edge * edge_light * smoothstep(0.12, 0.4, worn));
	ALBEDO = c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float shadow = smoothstep(0.35, 0.65, ATTENUATION);
	float band = smoothstep(0.0, 0.04, ndl) * 0.5 + smoothstep(0.42, 0.46, ndl) * 0.5;
	DIFFUSE_LIGHT += LIGHT_COLOR * band * shadow / PI;
	float rim = smoothstep(0.62, 0.7, 1.0 - max(dot(NORMAL, VIEW), 0.0)) * smoothstep(-0.2, 0.2, ndl);
	DIFFUSE_LIGHT += LIGHT_COLOR * rim * 0.7 * shadow / PI;
	float shine = max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0);
	float spot = smoothstep(0.93, 0.945, shine) * 0.35 + smoothstep(0.975, 0.98, shine) * 0.65;
	SPECULAR_LIGHT += LIGHT_COLOR * mix(vec3(0.16), albedo.rgb * 0.9, metal) * spot * shadow / PI * smoothstep(0.0, 0.1, ndl);
}
