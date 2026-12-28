shader_type spatial;
// The lake of the Hollow (hollow_look.gd): black water that holds the lights round it, with rings of drips moving on it
// and a faint glow from its bed.
render_mode cull_disabled;

uniform vec3 deep : source_color = vec3(0.03, 0.055, 0.065);
uniform vec3 glow : source_color = vec3(0.1, 0.3, 0.29);

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = at.xz;
	vec2 slope = vec2(cos(p.x * 1.7 + TIME * 0.7) + cos((p.x + p.y) * 0.9 - TIME * 0.5),
		cos(p.y * 1.5 - TIME * 0.6) + cos((p.x - p.y) * 1.1 + TIME * 0.4)) * 0.014;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-slope.x, 1.0, -slope.y)), 0.0)).xyz);
	ALBEDO = deep;
	METALLIC = 0.25;
	ROUGHNESS = 0.06;
	SPECULAR = 0.7;
	EMISSION = glow * (0.45 + 0.4 * sin(p.x * 0.23 + TIME * 0.12) * sin(p.y * 0.19 - TIME * 0.1));
}
