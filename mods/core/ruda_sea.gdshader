shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_always, shadows_disabled;
// The mage's ultimate (ruda_sea.gd): the ground sunk in venous blood. Nearly black burgundy, thick and slow: broad folds
// creep over it, the cold sky lies on them in hard streaks, a heart beats somewhere under it and lights its veins and the
// sigil it came out of. Where it meets a body or the ground it shines scarlet. Mesh (RudaFx.disc_mesh): flat, of radius 1.

#include "ruda_common.gdshaderinc"

uniform sampler2D sigil : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform float radius = 18.0;
// Seconds since it broke out; 0 to 1: how far it has got, and how much of it has drained away again.
uniform float time = 0.0;
uniform float flood = 1.0;
uniform float drained = 0.0;
// How high it stands over the ground, metres, and how the heart under it beats, 0 to 1.
uniform float level = 0.28;
uniform float beat = 0.0;
uniform float beat_at = 100.0; // how far the last beat has got, metres
uniform float shown = 1.0;     // how bright the sigil in it is

varying vec3 where;
varying flat vec3 middle;

// Metres to the ragged edge, positive inside.
float inside(vec3 at) {
	float ragged = (textureLod(noise, at.xz * 0.041, 0.0).r - 0.5) * 2.6 + (textureLod(noise, at.xz * 0.15, 0.0).g - 0.5) * 0.9;
	return radius * flood - 1.3 - 2.5 * drained + ragged * min(flood * 2.0, 1.0) - distance(at.xz, middle.xz);
}

// How far the swell of the last beat lifts it here, 0 to 1.
float swell(float out_of) {
	float d = (out_of - beat_at) / 1.3;
	return exp(-d * d) * (1.0 - smoothstep(radius * 0.55, radius, out_of));
}

// The crest that rolls ahead while it spreads.
float crest(float within) {
	float d = (within - 0.8) / 0.8;
	return exp(-d * d) * (1.0 - smoothstep(0.72, 1.0, flood));
}

// Folds of something thick: billows pushed about by slower ones.
float folds(vec2 p) {
	vec2 slow = texture(noise, p * 0.017 + vec2(time * 0.0042, -time * 0.0033)).rg - 0.5;
	return texture(noise, p * 0.034 + slow * 0.34 + vec2(-time * 0.006, time * 0.0045)).g * 0.72
			+ texture(noise, p * 0.10 + slow * 0.5 + time * 0.008).r * 0.28;
}

void vertex() {
	middle = MODEL_MATRIX[3].xyz;
	where = (MODEL_MATRIX * vec4(VERTEX * radius * 1.06, 1.0)).xyz;
	where.y = ground_at(where);
	float within = inside(where);
	float deep = smoothstep(-0.1, 1.1, within) * (1.0 - drained);
	where.y += level * deep + 0.55 * crest(within) + 0.16 * swell(distance(where.xz, middle.xz)) * deep
			+ 0.08 * deep * textureLod(noise, where.xz * 0.034 + time * 0.006, 0.0).g;
	vec3 seen = (VIEW_MATRIX * vec4(where, 1.0)).xyz;
	seen *= 1.0 - min(0.003 + 0.02 / max(length(seen), 0.5), 0.04);
	VERTEX = (INV_VIEW_MATRIX * vec4(seen, 1.0)).xyz;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = where.xz;
	float within = inside(where);
	float h = folds(p);
	// Draining, it goes from the high spots first.
	float left = h + 0.12 - drained * 1.2;
	if (within < 0.0 || left < 0.0) {
		discard;
	}
	const float STEP = 0.16;
	float out_of = distance(p, middle.xz);
	vec2 slope = vec2(folds(p + vec2(STEP, 0.0)) - h, folds(p + vec2(0.0, STEP)) - h) / STEP * 0.62;
	vec2 away = (p - middle.xz) / max(out_of, 0.1);
	slope += away * (swell(out_of + STEP) - swell(out_of)) / STEP * 0.34;
	slope += away * (crest(within - STEP) - crest(within)) / STEP * 0.5;
	vec3 n = normalize(vec3(-slope.x, 1.0, -slope.y));
	vec3 eye = normalize(CAMERA_POSITION_WORLD - where);
	// The body: a dark tone, a lighter one where a fold turns to the light, a third on its back.
	float lit = 0.30 + dot(n.xz, vec2(-0.55, 0.83)) * 1.25 + (h - 0.5) * 0.42 + 0.2 * swell(out_of) + 0.25 * crest(within);
	vec3 c = blood_color(min(lit, 0.88), 1.0);
	// Veins, lit as the beat goes by.
	float net = texture(noise, p * 0.052 + n.xz * 0.05 + vec2(0.0, time * 0.002)).b;
	float knock = swell(out_of) + 0.35 * beat;
	c = mix(c, vec3(0.21, 0.0, 0.008) * (1.0 + 1.5 * knock), cut(0.80 - 0.26 * knock, net) * (0.4 + 0.6 * min(knock * 1.6, 1.0)));
	// The sigil it came out of, deep in it.
	float turn = time * 0.05;
	vec2 q = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * ((p - middle.xz) / (radius * 0.93)) + n.xz * 0.014;
	vec2 marks = texture(sigil, q * 0.5 + 0.5).rg * step(length(q), 1.0);
	float bright = shown + 0.45 * knock;
	c = mix(c, vec3(0.045, 0.0, 0.004), marks.g * 0.75 * clamp(bright, 0.0, 1.0));  // dark round it, or it is lost in the folds
	c = mix(c, vec3(0.62, 0.002, 0.018) * (0.8 + 0.9 * knock), cut(0.42, marks.r) * clamp(bright, 0.0, 1.0));
	// The sky: streaks along the folds that lean away from the eye, and a hard glint here and there.
	float grazing = pow(max(1.0 - max(dot(n, eye), 0.0), 0.0), 3.0) - pow(max(1.0 - max(eye.y, 0.0), 0.0), 3.0);
	float sheen = grazing * 2.6 + (texture(noise, p * vec2(0.07, 0.07) + n.xz * 0.2).r - 0.5) * 0.22;
	c = mix(c, c * 0.55 + vec3(0.026, 0.013, 0.026), cut(0.24, sheen));
	c = mix(c, vec3(0.095, 0.050, 0.074), cut(0.50, sheen) * 0.85);
	float glint = dot(n, normalize(eye + normalize(vec3(-0.45, 0.62, 0.65))));
	c = mix(c, vec3(0.85, 0.62, 0.68), cut(0.9965, glint));
	// Where it is thin: round what stands in it, and at its lip.
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float thin = min(VERTEX.z - behind.z / behind.w, within * 1.4);
	thin = min(thin, left * 2.6 + step(drained, 0.0) * 10.0);
	c = mix(c, vec3(0.30, 0.0, 0.010), 1.0 - cut(0.15 + 0.06 * h, thin));
	c = mix(c, vec3(0.80, 0.012, 0.030), 1.0 - cut(0.07, thin));
	ALBEDO = c;
	ALPHA = 1.0;
}
