// A ball round the camera in which grass and plants are see-through, so they do not cover the hero and what is before
// him: gone up to clear_radius metres from the camera, whole again from clear_edge on (the hero stands 3.5 m away).
// In between pixels are left out in a fine even pattern: real blending would need every blade sorted.

uniform float clear_radius = 2.4;
uniform float clear_edge = 3.8;

// True for a pixel to discard. `view_pos`: VERTEX in fragment(), the camera is at its origin.
bool in_clearing(vec3 view_pos, vec2 pixel) {
	float shown = smoothstep(clear_radius, clear_edge, length(view_pos));
	float pattern = fract(52.9829189 * fract(dot(floor(pixel), vec2(0.06711056, 0.00583715))));
	return shown <= pattern;
}
