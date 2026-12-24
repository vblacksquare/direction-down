shader_type spatial;
// A far piece behind the menu (MenuVista) as a silhouette in the haze. It takes no light and no fog: it is a mix of the
// sky behind it and one dark tone, the less of the tone the farther it stands, and it sinks into the haze at its foot.
// sky_behind() is the low part of sky.gdshader without the cloud, with the colours MenuStage gives that sky.
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled;

uniform vec3 tone : source_color = vec3(0.022, 0.032, 0.07);
uniform vec3 horizon : source_color = vec3(0.13, 0.17, 0.3);
uniform vec3 haze : source_color = vec3(0.1, 0.13, 0.24);
uniform vec3 glow : source_color = vec3(0.2, 0.27, 0.45);
uniform float glow_height = 0.036;
// How much of the tone shows through the air: 1 near, less farther off.
uniform float body = 1.0;
// 0 while it is not there yet, 1 when it is.
uniform float shown = 1.0;

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 sky_behind(float h) {
	float sunk = 1.0 - smoothstep(0.0, 0.075, h);
	float from_low = (h - glow_height) / glow_height;
	vec3 col = mix(horizon, haze, sunk);
	return mix(col, glow, exp(-from_low * from_low) * (1.0 - sunk));
}

void fragment() {
	float h = normalize(at - CAMERA_POSITION_WORLD).y;
	float up = smoothstep(-0.012, 0.045, h);
	ALBEDO = mix(sky_behind(h), tone, body * up * shown);
}
