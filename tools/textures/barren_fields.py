"""The drawn surfaces of the Barren Fields: the rough stone of the land and the mill, the coursed stone of the ancients,
the earth under the wheat and the weathered boards. Takes one tileable picture of each, heals its seams, brings out its
drawing, gives it the colour it has in the game, and makes its height and relief of it.

    uv run --with pillow --with numpy python tools/textures/barren_fields.py

The pictures in tools/textures/barren_fields were generated on fal.ai (fal-ai/patina/material, January 1, 2027).
"""

import os

import numpy as np
from PIL import Image

SIZE = 1024
SOURCE = "tools/textures/barren_fields"
TEXTURES = "mods/core/level/barren_fields/textures"
THINGS = "mods/core/level/barren_fields/things"
# Picture -> [file it makes, mean colour there (linear), how much stronger the drawing becomes, how deep its relief is,
# rows at which the generator left a seam].
SETS = {
    "fieldstone": [TEXTURES + "/rock", (0.108, 0.096, 0.079), 2.3, 7.0, (0, 512)],
    "ancient": [TEXTURES + "/hull", (0.112, 0.105, 0.093), 2.1, 8.0, ()],
    "ground": [TEXTURES + "/straw", (0.13, 0.085, 0.042), 1.25, 5.0, ()],
    "planks": [THINGS + "/wood", (0.24, 0.213, 0.185), 2.0, 6.0, ()],
}


def soft(a, radius, axes=(0, 1)):
    """A gaussian blur that wraps round the edges, so that the tile stays one."""
    f = np.fft.fftfreq(SIZE)
    k = np.ones((SIZE, SIZE))
    if 0 in axes:
        k = k * np.exp(-2.0 * (np.pi * radius * f[:, None]) ** 2)
    if 1 in axes:
        k = k * np.exp(-2.0 * (np.pi * radius * f[None, :]) ** 2)
    return np.real(np.fft.ifft2(np.fft.fft2(a) * k))


def heal(drawn, row, reach=150):
    """Spreads the step between the two sides of a seam over `reach` rows of each, and paints the line itself over."""
    for channel in range(3):
        a = np.roll(drawn[:, :, channel], SIZE // 2 - row, 0)
        mid = SIZE // 2
        step = a[mid + 4:mid + 12].mean(0) - a[mid - 12:mid - 4].mean(0)
        f = np.fft.fftfreq(SIZE)
        step = np.real(np.fft.ifft(np.fft.fft(step) * np.exp(-2.0 * (np.pi * 5.0 * f) ** 2)))
        for k in range(reach):
            fade = 0.5 * (1.0 - k / reach) ** 2
            a[mid + k] -= step * fade
            a[mid - 1 - k] += step * fade
        above, below = a[mid - 5].copy(), a[mid + 5].copy()
        for k in range(-4, 5):
            a[mid + k] = above + (below - above) * (k + 5) / 10.0
        drawn[:, :, channel] = np.roll(a, row - SIZE // 2, 0)
    return drawn


def main():
    os.makedirs(THINGS, exist_ok=True)
    for name, (out, colour, strength, depth, seams) in SETS.items():
        drawn = np.asarray(Image.open(f"{SOURCE}/{name}.png").convert("RGB"), float) / 255.0
        for row in seams:
            drawn = heal(drawn, row)
        mean = drawn.mean(axis=(0, 1))
        drawn = np.clip(mean + (drawn - mean) * strength, 0.01, 1.0) ** 2.2
        light = drawn.mean(axis=2) ** (1.0 / 2.2)
        # To its colour in the game: the drawing stays as strong as it is.
        drawn = np.clip(drawn * np.array(colour) / drawn.mean(axis=(0, 1)), 0.0, 1.0) ** (1.0 / 2.2)
        # What is dark lies deep: joints, chips, gaps. A tone over a whole stone is no height.
        height = soft(light, 1.3) - soft(light, 50.0)
        low, high = np.percentile(height, (1, 99))
        height = np.clip((height - low) / (high - low), 0.0, 1.0)
        # The alpha of the ancients' stone is the glow of an engraving, and there is none.
        alpha = np.zeros_like(height) if name == "ancient" else height
        slope_x = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * depth / 2.0
        slope_y = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * depth / 2.0
        normal = np.dstack([-slope_x, slope_y, np.ones_like(height)])
        normal = normal / np.linalg.norm(normal, axis=2)[..., None] * 0.5 + 0.5
        orm = np.dstack([0.55 + 0.45 * np.clip(height * 1.6, 0.0, 1.0), np.full_like(height, 0.92), np.zeros_like(height)])
        for kind, data in (("albedo", np.dstack([drawn, alpha])), ("normal", normal), ("orm", orm)):
            if kind == "orm" and name == "planks":
                continue
            Image.fromarray((data * 255.0).round().astype(np.uint8)).save(f"{out}_{kind}.png", optimize=True)
        print(f"{name}: -> {out}")


if __name__ == "__main__":
    main()
