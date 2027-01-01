"""The dry grass lying on the earth of the Barren Fields, drawn by code: blades in tufts, laid layer over layer, the
deep ones dark and the top ones pale. Two sets: `straw`, a closed mat under the wheat, and `grass`, a thinner one
with the earth between its tufts.

    uv run --with pillow --with numpy python tools/textures/barren_fields_grass.py

The ground shader takes light and shade from these pictures (terrain.gdshader, calm), and how the earth and the blades
differ in hue (`colourful`); their mean colour is the meadow's.
"""

import math

import numpy as np
from PIL import Image, ImageDraw

SIZE = 1024
OVER = 2  # drawn this many times larger, for smooth edges
TEXTURES = "mods/core/level/barren_fields/textures"
EARTH = (0.125, 0.09, 0.056)  # linear
DRY = (0.38, 0.265, 0.115)
MEAN = 0.16
# Set -> [seed, tufts in every layer from the deepest up, blades in a tuft, how far a tuft reaches (pixels)].
SETS = {
    "straw": [7101, (420, 380, 330, 240, 120), (16, 26), 74],
    "grass": [7102, (220, 240, 190, 110, 40), (13, 22), 62],
}


def soft(a, radius):
    """A gaussian blur that wraps round the edges, so that the tile stays one."""
    f = np.fft.fftfreq(a.shape[0])
    k = np.exp(-2.0 * (np.pi * radius) ** 2 * (f[:, None] ** 2 + f[None, :] ** 2))
    return np.real(np.fft.ifft2(np.fft.fft2(a) * k))


def clouds(rng, radius):
    """Soft tileable noise, 0..1."""
    a = soft(rng.standard_normal((SIZE, SIZE)), radius)
    low, high = np.percentile(a, (2, 98))
    return np.clip((a - low) / (high - low), 0.0, 1.0)


def blade(draws, x, y, way, bend, long, wide, tone, high):
    """One tapered, bent blade with a lit and a shaded half, drawn again past every edge it crosses."""
    left, right, middle = [], [], []
    steps = 7
    for i in range(steps + 1):
        t = i / steps
        a = way + bend * t
        half = wide * (1.0 - t) ** 0.7 * min(1.0, 0.55 + t * 2.0)
        nx, ny = -math.sin(a) * half, math.cos(a) * half
        middle.append((x, y))
        left.append((x + nx, y + ny))
        right.append((x - nx, y - ny))
        x += math.cos(a) * long / steps
        y += math.sin(a) * long / steps
    xs = [p[0] for p in left + right]
    ys = [p[1] for p in left + right]
    span = SIZE * OVER
    for ox in (-span, 0, span):
        if max(xs) + ox < 0 or min(xs) + ox > span:
            continue
        for oy in (-span, 0, span):
            if max(ys) + oy < 0 or min(ys) + oy > span:
                continue
            at = lambda line: [(px + ox, py + oy) for px, py in line]
            light, height = draws
            light.polygon(at(left + right[::-1]), fill=int(255 * min(tone, 1.0)))
            light.polygon(at(middle + right[::-1]), fill=int(255 * min(tone * 0.66, 1.0)))
            height.polygon(at(left + right[::-1]), fill=int(255 * high))


def draw(name):
    seed, layers, blades, reach = SETS[name]
    rng = np.random.default_rng(seed)
    span = SIZE * OVER
    earth = (0.2 if name == "straw" else 0.36) + 0.09 * clouds(rng, 26.0) + 0.05 * clouds(rng, 5.0)
    light = Image.fromarray((earth * 255).astype(np.uint8)).resize((span, span), Image.BILINEAR)
    height = Image.fromarray((clouds(rng, 9.0) * 26).astype(np.uint8)).resize((span, span), Image.BILINEAR)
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
    shrink = lambda image: np.asarray(image.resize((SIZE, SIZE), Image.LANCZOS), float) / 255.0
    return shrink(light), shrink(height)


def main():
    for name in SETS:
        light, height = draw(name)
        # Deep places are darker, so that the tufts stand apart from a distance too.
        light = np.clip(light * (0.72 + 0.5 * np.clip(soft(height, 5.0), 0.0, 1.0)), 0.02, 1.0)
        # The shader shows light from 0.3 to 1.8 of the mean: what goes past bends softly, nothing is cut flat.
        # A tuft as a whole stays quiet, its single blades stand out against each other.
        broad = soft(light, 6.0)
        tone = 1.0 + 1.7 * (broad / broad.mean() - 1.0) + 2.6 * (light - broad) / broad.mean()
        for _ in range(4):
            away = tone / tone.mean() - 1.0
            tone = 1.0 + np.where(away > 0.0, 0.76 * np.tanh(away / 0.76), 0.68 * np.tanh(away / 0.68))
        dry = np.clip((tone - 0.5) * 1.5, 0.0, 1.0)[..., None]
        color = np.array(EARTH) * (1.0 - dry) + np.array(DRY) * dry
        color = np.clip(color / color.mean(axis=2, keepdims=True) * tone[..., None] * MEAN, 0.0, 1.0) ** (1.0 / 2.2)
        relief = soft(height, 0.9)
        slope_x = (np.roll(relief, -1, 1) - np.roll(relief, 1, 1)) * 1.6
        slope_y = (np.roll(relief, -1, 0) - np.roll(relief, 1, 0)) * 1.6
        normal = np.dstack([-slope_x, slope_y, np.ones_like(relief)])
        normal = normal / np.linalg.norm(normal, axis=2)[..., None] * 0.5 + 0.5
        orm = np.dstack([0.5 + 0.5 * np.clip(height * 1.5, 0.0, 1.0), np.full_like(height, 0.95), np.zeros_like(height)])
        for kind, data in (("albedo", np.dstack([color, np.clip(height, 0.0, 1.0)])), ("normal", normal), ("orm", orm)):
            Image.fromarray((data * 255.0).round().astype(np.uint8)).save(f"{TEXTURES}/{name}_{kind}.png", optimize=True)
        print(f"{name}: mean light {light.mean():.3f}, spread {light.std():.3f}")


if __name__ == "__main__":
    main()
