shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// The mage's beam: a jet of arterial blood. A heart drives it: each beat runs down it as a bulge, it whips a little and
// sags, sheds drops on its way and splashes where it ends. Solid and cel shaded, scarlet as blood full of air.
// Mesh (MageFx.jet_mesh): one metre along Y, stretched by the node; everything across it is in metres.

uniform vec3 blood : source_color = vec3(0.9, 0.025, 0.03);
uniform vec3 shade : source_color = vec3(0.46, 0.0, 0.015);
uniform vec3 shine : source_color = vec3(1.0, 0.6, 0.52);
uniform float width = 0.12;
// How fast it flies, m/s, and the beats of the heart a second.
uniform float speed = 17.0;
uniform float beat = 1.5;

varying float along;
varying float driven;

// The two knocks of a heartbeat at this moment of it, 0 to 1.
float knock(float t) {
	float u = fract(t * beat);
	float first = (u - 0.14) / 0.09;
	float second = (u - 0.42) / 0.11;
	return exp(-first * first) + 0.5 * exp(-second * second);
}

void vertex() {
	float far = max(length(MODEL_MATRIX[1].xyz), 0.01);
	vec3 down = vec3(-MODEL_MATRIX[0].y, 0.0, -MODEL_MATRIX[2].y);
	if (UV2.x < 0.5) {
		along = UV.y * far;
		driven = knock(TIME - along / speed);
		float r = width * (0.5 + 0.95 * driven) * mix(0.4, 1.0, smoothstep(0.0, 0.7, along));
		r *= 1.0 + 0.2 * sin(along * 8.0 - TIME * 70.0 + UV.x * 6.283 * 2.0) + 0.12 * sin(along * 21.0 - TIME * 130.0);
		// Straight at both ends, where it leaves the hand and where it hits.
		float loose = sin(PI * UV.y);
		vec3 off = down * loose * min(far * 0.012, 0.25);
		off += vec3(sin(along * 1.3 - TIME * 13.0), 0.0, cos(along * 1.7 - TIME * 11.0)) * 0.06 * loose;
		VERTEX = vec3(VERTEX.x * r, VERTEX.y, VERTEX.z * r) + off;
	} else {
		float turn = UV.y * 6.283;
		vec3 side = vec3(cos(turn), 0.0, sin(turn));
		vec3 at;
		float size;
		vec3 long_way = vec3(1.0);
		if (UV2.x < 1.5) {
			float gone = fract(UV.x + TIME * speed * 0.8 / far);
			along = gone * far;
			driven = knock(TIME - along / speed);
			at = side * (0.08 + 0.3 * UV2.y * gone) + down * gone * gone * (0.1 + 0.3 * UV2.y);
			size = mix(0.018, 0.05, UV2.y) * (0.35 + driven) * smoothstep(0.0, 0.05, gone);
			long_way.y = 3.0;
		} else {
			float gone = fract(UV.x + TIME * (2.0 + UV2.y));
			float back = 0.25 + 0.5 * UV2.y;
			along = far - back * gone * 0.8;
			driven = knock(TIME - far / speed);
			at = side * gone * (0.25 + 0.55 * fract(UV2.y * 7.7)) + down * gone * gone * 0.6;
			size = mix(0.03, 0.085, fract(UV2.y * 3.3)) * (1.0 - gone) * (0.5 + driven);
		}
		VERTEX = vec3(at.x + VERTEX.x * size, along / far - 0.5 + VERTEX.y * size * long_way.y / far, at.z + VERTEX.z * size);
	}
}

void fragment() {
	vec3 n = faceforward(normalize(NORMAL), -VIEW, NORMAL);
	vec3 up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	float light = dot(n, normalize(up + VIEW * 0.6));
	float streak = sin(along * 5.0 - TIME * 60.0 + UV.x * 12.0) * 0.12;
	vec3 c = mix(shade, blood, step(-0.18, light + streak));
	c = mix(c, shine, step(0.86, light + streak * 0.6));
	// The bulge of a beat is the brightest.
	ALBEDO = c * (1.15 + 0.55 * min(driven, 1.0));
}
