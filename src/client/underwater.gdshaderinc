// What the two passes of UnderwaterView share: how far the view ray of a pixel runs through the water. The surface is
// taken as level round the eye, so each pixel knows by itself on which side of it it starts: while the eye goes
// under, the waterline runs across the picture.

uniform float surface = -100000.0;  // height of the water round the eye, metres
uniform float clarity = 1.0;
// Per metre for red, green, blue. Clearer than the water looks from above (water.gdshader): the hero and what comes at
// him have to stay readable.
uniform vec3 absorb = vec3(0.26, 0.115, 0.085);
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;

// The OpenGL renderer's depth buffer runs from -1 to 1, the others' from 0 to 1.
vec3 to_world(vec2 uv, float depth, mat4 inv_projection, mat4 inv_view) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(uv, depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(uv * 2.0 - 1.0, depth);
#endif
	vec4 view = inv_projection * vec4(ndc, 1.0);
	return (inv_view * vec4(view.xyz / view.w, 1.0)).xyz;
}

// Height of the water's edge on the lens at p, with ripples a few millimetres high.
float lens_level(vec3 p, float time) {
	return surface + 0.002 * sin(dot(p.xz, vec2(55.0, 43.0)) + time * 2.6)
			+ 0.001 * sin(dot(p.xz, vec2(-91.0, 117.0)) - time * 4.1);
}

// Metres of water between the lens (from) and what is seen (to): up to the surface, if the ray leaves through it.
float water_length(vec3 from, vec3 to) {
	float total = distance(from, to);
	float rise = (to.y - from.y) / max(total, 0.0001);
	if (rise > 0.00001) {
		total = min(total, max(surface - from.y, 0.0) / rise);
	}
	return total;
}
