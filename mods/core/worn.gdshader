shader_type spatial;
// What heroes wear and what cards put into the world (tools/blender/worn): painted from the cards' own pictures, in the
// cel shading of everything else.
#include "res://src/client/toon_light.gdshaderinc"

uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic, hint_default_white;  // its alpha is the glow
uniform float glow = 1.3;
uniform float brightness = 1.0;

void fragment() {
	vec4 c = texture(paint, UV);
	ALBEDO = c.rgb * brightness;
	EMISSION = c.rgb * c.a * glow;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
