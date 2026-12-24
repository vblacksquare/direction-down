// The pixels left out of what the camera looks through (enemies: veil.gdshaderinc, plants: view_clearing.gdshaderinc).
// Real blending would need every body and blade sorted. A fine even pattern, the same for all of them, so that several
// in a row hide no more than one.

#ifndef DITHER_INCLUDED
#define DITHER_INCLUDED

// 0..1: a surface of which `shown` is to be seen leaves out the pixels where this is not less than that.
float dither(vec2 pixel) {
	return fract(52.9829189 * fract(dot(floor(pixel), vec2(0.06711056, 0.00583715))));
}

#endif
