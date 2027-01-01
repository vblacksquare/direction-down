"""The dry grass lying on the earth of the Barren Fields, drawn by code: blades in tufts, laid layer over layer, the
deep ones dark and the top ones pale. Two sets: `straw`, a closed mat under the wheat, and `grass`, a thinner one
with the earth between its tufts.

    uv run --with pillow --with numpy python tools/textures/barren_fields_grass.py

The ground shader takes light and shade from these pictures (terrain.gdshader, calm), and how the earth and the blades
differ in hue (`colourful`); their mean colour is the meadow's.
"""

import math

import numpy as np
from PIL import ImageDraw

from kit import OVER, SIZE, blade, canvas, clouds, drawn_tones, painted, relief, save, shrink, soft

TEXTURES = "mods/core/level/barren_fields/textures"
EARTH = (0.125, 0.09, 0.056)  # linear
DRY = (0.38, 0.265, 0.115)
MEAN = 0.16
# Set -> [seed, tufts in every layer from the deepest up, blades in a tuft, how far a tuft reaches (pixels)].
SETS = {
    "straw": [7101, (420, 380, 330, 240, 120), (16, 26), 74],
    "grass": [7102, (220, 240, 190, 110, 40), (13, 22), 62],
}


def draw(name):
    seed, layers, blades, reach = SETS[name]
    rng = np.random.default_rng(seed)
    earth = (0.2 if name == "straw" else 0.36) + 0.09 * clouds(rng, 26.0) + 0.05 * clouds(rng, 5.0)
    light, height = canvas(earth, clouds(rng, 9.0) * 26 / 255.0)
    lie = clouds(rng, 130.0) * math.tau * 1.3  # which way the grass lies: it turns slowly over the tile
    thick = clouds(rng, 70.0)
    for k, count in enumerate(layers):
        depth = k / (len(layers) - 1)
        draws = (ImageDraw.Draw(light), ImageDraw.Draw(height))
        for _ in range(count):
            x, y = rng.uniform(0, SIZE, 2)
            if name == "grass" and thick[int(y), int(x)] < rng.uniform(0.15, 0.8):
                continue
            way = lie[int(y), int(x)] + rng.normal(0.0, 0.45)
            tuft = rng.normal(0.0, 0.05)
            for _ in range(rng.integers(*blades)):
                tone = 0.33 + 0.42 * depth + tuft + rng.normal(0.0, 0.085)
                blade(draws, (x + rng.normal(0.0, 7.0)) * OVER, (y + rng.normal(0.0, 7.0)) * OVER,
                      way + rng.normal(0.0, 0.42), rng.normal(0.0, 0.55), reach * rng.uniform(0.55, 1.25) * OVER,
                      rng.uniform(1.9, 3.7) * OVER, tone, min(0.25 + 0.65 * depth + rng.uniform(0.0, 0.1), 1.0))
        if k < len(layers) - 1:
            # What is laid next throws its shade on this layer.
            light = light.point(lambda v: int(v * (0.9 if name == "straw" else 0.97)))
    return shrink(light), shrink(height)


def main():
    for name in SETS:
        light, height = draw(name)
        # Deep places are darker, so that the tufts stand apart from a distance too.
        light = np.clip(light * (0.72 + 0.5 * np.clip(soft(height, 5.0), 0.0, 1.0)), 0.02, 1.0)
        # A tuft as a whole stays quiet, its single blades stand out against each other.
        tone = drawn_tones(light, 1.7, 2.6)
        dry = np.clip((tone - 0.5) * 1.5, 0.0, 1.0)[..., None]
        color = np.array(EARTH) * (1.0 - dry) + np.array(DRY) * dry
        save(f"{TEXTURES}/{name}", painted(color, tone, MEAN), height, relief(soft(height, 0.9), 1.6),
             0.5 + 0.5 * np.clip(height * 1.5, 0.0, 1.0), 0.95)
        print(f"{name}: mean light {light.mean():.3f}, spread {light.std():.3f}")


if __name__ == "__main__":
    main()
