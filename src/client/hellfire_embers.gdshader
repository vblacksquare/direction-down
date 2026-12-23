shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// Sparks torn up by the fire of the evacuation and the ash that drifts down with them (Hellfire): a box of them goes
// with the camera, each at its own place in the world; one shows only over land the fire has reached. All the motion is
// here, so nothing is moved on the processor.

#include "res://src/client/hellfire_front.gdshaderinc"

uniform vec3 ember_color : source_color = vec3(1.0, 0.55, 0.16);
uniform vec3 ember_deep : source_color = vec3(0.56, 0.09, 0.02);
uniform vec3 ash_color : source_color = vec3(0.235, 0.205, 0.2);

// The box round the camera, metres: across, and how high over the ground the sparks go.
const float SPAN = 150.0;
const float RISE = 46.0;

varying float glow;
varying float kind;
varying vec2 corner;

// A number of 0 to 1 for spark n; another `by` gives a number of its own.
float hash(float n, float by) {
	float p = fract(n * by);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

void vertex() {
	float id = float(INSTANCE_ID);
	float a = hash(id + 1.0, 0.1031);
	float b = hash(id + 1.0, 0.11369);
	float c = hash(id + 1.0, 0.13787);
	float d = hash(id + 1.0, 0.09973);
	kind = step(0.72, d);
	// Sparks rise, ash sinks; both go with the wind and wind about.
	float speed_up = mix(2.0 + 7.0 * c, -0.8 - 1.2 * c, kind);
	float life = fract(b + TIME * speed_up / RISE);
	vec2 at = vec2(a, c) * SPAN + vec2(0.82, 0.57) * TIME * (2.0 + 2.5 * b);
	at += vec2(sin(TIME * (0.7 + b) + id), cos(TIME * (0.9 + a) + id * 1.7)) * 2.2;
	at = mod(at - CAMERA_POSITION_WORLD.xz + SPAN * 0.5, SPAN) - SPAN * 0.5 + CAMERA_POSITION_WORLD.xz;
	float ground = ground_at(at);
	vec3 p = vec3(at.x, ground + life * RISE, at.y);
	float inside = reached() - arrival(at - center.xz, ground - center.y);
	float there = since < 0.0 ? 0.0 : smoothstep(0.0, 18.0, inside) * step(a * 0.7, smoothstep(0.0, 1.5, since));
	float away = distance(p, CAMERA_POSITION_WORLD);
	float size = mix(0.07 + 0.11 * d, 0.09 + 0.16 * c, kind) * there * smoothstep(1.5, 5.0, away)
			* (1.0 - smoothstep(SPAN * 0.3, SPAN * 0.5, away));
	glow = (1.0 - smoothstep(0.55, 1.0, life)) * smoothstep(0.0, 0.08, life) * (0.6 + 0.4 * sin(TIME * (6.0 + 9.0 * c) + id));
	// A spark is drawn out along its way up.
	vec2 stretch = vec2(1.0, mix(2.4, 1.0, kind));
	corner = VERTEX.xy * 2.0;
	vec3 view = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	view.xy += VERTEX.xy * size * stretch;
	VERTEX = view;
}

void fragment() {
	float round_of = 1.0 - smoothstep(0.35, 1.0, length(corner));
	if (kind > 0.5) {
		ALBEDO = ash_color * 0.42;
		ALPHA = round_of * 0.75 * smoothstep(0.0, 0.3, glow + 0.2);
	} else {
		ALBEDO = mix(ember_deep, ember_color, glow) * (1.0 + 3.5 * glow * glow);
		ALPHA = round_of * clamp(glow * 1.4, 0.0, 1.0);
	}
}
