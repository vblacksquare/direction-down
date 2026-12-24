shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;
// The mage's beam of arterial blood (mage_beam.gd): a stream that swells and races with the beats of a heart. Strands of
// blood wind into it out of the sigil at her hand and go on round it. Mesh (mage_beam.gd: stream_mesh): tubes; UV: the turn
// round a tube, how far along it (0 to 1); UV2.x: 0 the stream itself, 1 and more a strand. It runs along +Y from 0.

#include "mage_common.gdshaderinc"

// Metres it is long, and how far of them it has got.
uniform float length_m = 10.0;
uniform float front = 10.0;
// Seconds since it began, and since the heart last beat.
uniform float time = 0.0;
uniform float beat = 0.0;
// 0 to 1: it has been let go and breaks up into drops, that fly on and fall.
uniform float loss = 0.0;
uniform float strands = 3.0;

varying float along;   // metres
varying float swell;
varying flat float part;

const float FLOW = 15.0;
const float PERIOD = 0.6667;
// As in mage_beam.gd: rows of the mesh, and seconds it takes to fall apart. So many rows gather into one drop.
const float ROWS = 96.0;
const float FALLS = 0.62;
const float DROP = 8.0;

// How the pulse has the stream at s metres from the hand: two knocks, then slack. A knock takes a metre or so to come up,
// or the strands would be broken where it is.
float pulse_at(float s) {
	float t = mod(beat - s / 34.0, PERIOD);
	return smoothstep(0.0, 0.04, t) * exp(-t * 9.0) + 0.65 * smoothstep(0.17, 0.21, t) * exp(-max(t - 0.17, 0.0) * 10.0);
}

float metres(float row) {
	return length_m * pow(clamp(row / ROWS, 0.0, 1.0), 1.7);
}

void vertex() {
	part = UV2.x;
	float row = floor(UV.y * ROWS + 0.5);
	float whole = metres(row);
	// Which drop this row goes into, and where in it that is, -1 to 1. The first and the last row of a drop are its tips.
	float shift = part * 3.0;
	float drop = floor((row + shift) / DROP);
	float u = (mod(row + shift, DROP) - 0.5 * (DROP - 1.0)) / (0.5 * (DROP - 1.0));
	float own = fract(drop * 0.618 + part * 0.37);
	float parts = smoothstep(0.0, 0.28, loss);
	whole = mix(whole, metres((drop + 0.5) * DROP - 0.5 - shift), 0.55 * smoothstep(0.04, 0.8, loss));
	along = min(whole, front);
	float turn = UV.x * TAU;
	vec3 round = vec3(cos(turn), 0.0, sin(turn));
	swell = pulse_at(along);
	float grain = textureLod(noise, vec2(UV.x * 1.0 + part * 0.37, along * 0.11 - time * FLOW * 0.11), 0.0).r;
	float end = length_m - along;
	// The stream itself wavers a little, more the farther it gets.
	vec2 waver = (vec2(textureLod(noise, vec2(along * 0.035 - time * 0.5, 0.13), 0.0).r, textureLod(noise, vec2(along * 0.035 - time * 0.5, 0.63), 0.0).r) - 0.5)
			* 0.5 * smoothstep(0.0, 5.0, along) * smoothstep(0.0, 1.5, end);
	vec3 mid = vec3(waver.x, along, waver.y);
	float thick;
	if (part < 0.5) {
		thick = mix(0.02, 0.10, smoothstep(0.0, 0.9, along)) * (0.75 + 1.0 * swell) * mix(0.7, 1.35, grain);
		thick *= 1.0 + 0.7 * smoothstep(0.7, 0.0, end);
	} else {
		// Out of the rim of the sigil, wide round the stream like a cage, and together again where it hits: from behind her
		// it is these that show the way.
		float k = (part - 1.0) / strands * TAU;
		float a = k + along * mix(1.5, 0.75, smoothstep(6.0, 20.0, length_m)) - time * 7.5 + sin(along * 0.7 + part * 2.0) * 0.5;
		float gone = along / max(length_m, 0.1);
		float cage = mix(0.26, 0.52, fract(part * 0.618)) * smoothstep(1.5, 9.0, length_m);
		float wide = mix(0.36, 0.10, smoothstep(0.0, 1.0, gone)) + cage * sin(PI * pow(max(gone, 0.0), 0.55));
		wide = mix(wide, 0.03, smoothstep(1.2, 0.0, end));
		wide *= 1.0 + 0.28 * swell;
		mid += vec3(cos(a), 0.0, sin(a)) * wide;
		thick = mix(0.014, 0.060, grain * grain) * (0.6 + 0.9 * swell) * smoothstep(0.0, 0.25, along) * (1.0 + 0.5 * gone);
		// Torn here and there.
		thick *= smoothstep(0.22, 0.42, textureLod(noise, vec2(part * 0.29, along * 0.06 - time * FLOW * 0.05), 0.0).g + (1.0 - smoothstep(1.5, 3.0, along)) + smoothstep(2.5, 1.0, end));
	}
	// Let go, it is pinched off into drops, thin behind and round before.
	float tips = sqrt(max(1.0 - u * u, 0.0)) * step(0.5, row) * step(row, ROWS - 0.5);
	thick *= mix(1.0, tips * mix(0.6, 1.25, 0.5 + 0.5 * u) * mix(0.8, 1.7, own), parts) * (1.0 - smoothstep(0.72, 1.0, loss));
	thick *= step(whole, front - 0.01);
	float since = loss * FALLS;
	mid.y += since * mix(1.5, 6.0, fract(own * 7.3));
	vec3 at = (MODEL_MATRIX * vec4(mid + round * thick, 1.0)).xyz;
	at.y -= 7.5 * since * since * mix(0.7, 1.3, own);
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(round + vec3(0.0, u * parts, 0.0), 0.0)).xyz);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
}

void fragment() {
	// Light from above and a little from the left of the eye, broken by the ripples that run along the stream.
	vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	vec3 n = normalize(NORMAL);
	float slide = along - time * FLOW;
	float ripple = texture(noise, vec2(UV.x * 1.0 + part * 0.4, slide * 0.16)).r;
	float fine = texture(noise, vec2(UV.x * 2.0 + part * 0.4, slide * 0.31)).a;
	float lit = 0.40 + 0.30 * dot(n, normalize(up + vec3(-0.35, 0.0, 0.25))) + (ripple - 0.5) * 0.55 + 0.20 * swell;
	// Thin at the edges, light comes through.
	lit += 0.28 * pow(max(1.0 - abs(n.z), 0.0), 2.5);
	lit = min(lit, 0.9);
	// A wet glint on the crests, and on every drop.
	float wet = smoothstep(0.55, 0.95, dot(n, normalize(up + vec3(-0.4, 0.0, 0.5)))) * max(step(0.62, fine) * step(0.42, ripple), smoothstep(0.1, 0.3, loss));
	ALBEDO = blood_color(max(lit, wet), 0.0) * (1.0 + 0.5 * swell);
}
