// A body drawn see-through (EnemyVeil), shared by the burning body and its ink outline: some pixels are left out. The
// alpha of the instance's colour tells how much shows and how bright its "charge*" lights are (EnemyVeil.alpha).

#include "res://src/client/dither.gdshaderinc"

varying flat float veil_shown;
varying flat float veil_light;

// For vertex(), which fills the varyings.
float veil_share(float alpha) {
	return mod(alpha, 2.0);
}

float veil_lights(float alpha) {
	return floor(alpha * 0.5) / 16.0;
}

// True for a pixel to discard. Its shadow stays whole.
bool veiled(vec2 pixel, bool in_shadow_pass) {
	return !in_shadow_pass && veil_shown <= dither(pixel);
}
