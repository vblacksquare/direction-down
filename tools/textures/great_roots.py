"""The ground and the stone of the Great Roots. Drawn by code: `grass`, the forest floor (moss, low grass and a few
leaves), `straw`, the litter of fallen leaves, and `moss`, deep cushions. From the pictures of the Barren Fields
(tools/textures/barren_fields, made on fal.ai): `hull`, the ancients' courses gone green in the joints, and `rock`.

    uv run --with pillow --with numpy python tools/textures/great_roots.py
"""

import math

import numpy as np
from PIL import Image, ImageDraw

from barren_fields import heal
from kit import OVER, SIZE, blade, canvas, clouds, drawn_tones, fit_tones, leaf, painted, relief, save, shrink, soft

SOURCE = "tools/textures/barren_fields"
TEXTURES = "mods/core/level/great_roots/textures"
LOAM = np.array((0.34, 0.29, 0.22))  # sRGB, all of these
DEEP = np.array((0.2, 0.27, 0.15))
GREENS = [(0.38, 0.45, 0.27), (0.41, 0.47, 0.27), (0.37, 0.44, 0.28), (0.45, 0.47, 0.29)]
LEAVES = [(0.5, 0.43, 0.3), (0.45, 0.37, 0.26), (0.53, 0.47, 0.33), (0.41, 0.35, 0.26), (0.47, 0.45, 0.31)]


def ground(rng, low, high, mix):
    return low * (1.0 - mix[..., None]) + high * mix[..., None] + 0.05 * (clouds(rng, 4.0)[..., None] - 0.5)


def cushions(rng, draws, count, reach, tone, high):
    """Cushions of moss: short blades all round, the outer ones first, paler toward the top."""
    for _ in range(count):
        x, y = rng.uniform(0, SIZE, 2)
        wide = reach * rng.uniform(0.6, 1.3)
        color = np.array(GREENS[rng.integers(len(GREENS))])
        shift = rng.normal(0.0, 0.06)
        for ring in range(7):
            out = 1.0 - ring / 7.0
            for k in range(int(10 + 46 * out)):
                a = rng.uniform(0.0, math.tau)
                r = wide * out * rng.uniform(0.55, 1.0)
                lit = 1.0 - 0.3 * (math.cos(a) + math.sin(a)) * out * 0.7  # the light comes from the upper left
                blade(draws, (x + math.cos(a) * r) * OVER, (y + math.sin(a) * r) * OVER, a + rng.normal(0.0, 0.9),
                      rng.normal(0.0, 0.5), rng.uniform(7.0, 13.0) * OVER, rng.uniform(1.3, 2.3) * OVER,
                      (tone + shift + 0.26 * (1.0 - out) + rng.normal(0.0, 0.06)) * lit,
                      min(high + 0.4 * (1.0 - out ** 2), 1.0), color * 1.5, 0.82)


def tufts(rng, draws, count, blades, reach, tone, high, lie):
    for _ in range(count):
        x, y = rng.uniform(0, SIZE, 2)
        way = lie[int(y), int(x)] + rng.normal(0.0, 0.6)
        color = np.array(GREENS[rng.integers(len(GREENS))]) * 1.5
        for _ in range(rng.integers(*blades)):
            blade(draws, (x + rng.normal(0.0, 6.0)) * OVER, (y + rng.normal(0.0, 6.0)) * OVER, way + rng.normal(0.0, 0.5),
                  rng.normal(0.0, 0.6), reach * rng.uniform(0.5, 1.2) * OVER, rng.uniform(1.8, 3.4) * OVER,
                  tone + rng.normal(0.0, 0.09), high + rng.uniform(0.0, 0.1), color)


def leaves(rng, draws, count, long, tone, high):
    for _ in range(count):
        x, y = rng.uniform(0, SIZE * OVER, 2)
        size = long * rng.uniform(0.6, 1.25) * OVER
        leaf(draws, x, y, rng.uniform(0.0, math.tau), size, size * rng.uniform(0.2, 0.32), (tone + rng.normal(0.0, 0.1)) * 1.5,
             min(high + rng.uniform(0.0, 0.08), 1.0), np.array(LEAVES[rng.integers(len(LEAVES))]))


def shade(image, k):
    """What is laid next throws its shade on what lies here."""
    return image.point(lambda v: int(v * k))


def draw(name):
    rng = np.random.default_rng({"grass": 7201, "straw": 7202, "moss": 7203}[name])
    lie = clouds(rng, 120.0) * math.tau * 1.4
    color, height = canvas(ground(rng, LOAM, DEEP, {"grass": 0.75, "straw": 0.1, "moss": 1.0}[name] * clouds(rng, 40.0)),
                           clouds(rng, 9.0) * 0.1)
    for k in range(4):
        up = k / 3.0
        draws = (ImageDraw.Draw(color), ImageDraw.Draw(height))
        if name == "moss":
            cushions(rng, draws, (150, 120, 90, 55)[k], 46, 0.38 + 0.2 * up, 0.15 + 0.4 * up)
        elif name == "grass":
            cushions(rng, draws, (70, 50, 26, 8)[k], 40, 0.42 + 0.16 * up, 0.1 + 0.35 * up)
            tufts(rng, draws, (190, 170, 130, 70)[k], (10, 18), 50, 0.42 + 0.26 * up, 0.25 + 0.55 * up, lie)
            leaves(rng, draws, (30, 20, 16, 12)[k], 34, 0.5 + 0.2 * up, 0.3 + 0.5 * up)
        else:
            leaves(rng, draws, (900, 700, 480, 230)[k], 44, 0.36 + 0.3 * up, 0.2 + 0.6 * up)
            tufts(rng, draws, (16, 14, 10, 6)[k], (8, 14), 46, 0.45 + 0.2 * up, 0.3 + 0.5 * up, lie)
        if k < 3:
            color = shade(color, 0.84)
    return shrink(color), shrink(height)


def stone(name, seams, strength, mean, hue, mossy, depth):
    """A picture of stone in this planet's colour, with moss in what lies deep."""
    rng = np.random.default_rng(7210)
    drawn = np.asarray(Image.open(f"{SOURCE}/{name}.png").convert("RGB"), float) / 255.0
    for row in seams:
        drawn = heal(drawn, row)
    middle = drawn.mean(axis=(0, 1))
    drawn = np.clip(middle + (drawn - middle) * strength, 0.01, 1.0) ** 2.2
    light = drawn.mean(axis=2) ** (1.0 / 2.2)
    height = soft(light, 1.3) - soft(light, 50.0)
    low, high = np.percentile(height, (1, 99))
    height = np.clip((height - low) / (high - low), 0.0, 1.0)
    drawn = drawn / drawn.mean(axis=(0, 1)) * np.array(hue)
    grown = np.clip((clouds(rng, 60.0) * 0.7 + clouds(rng, 9.0) * 0.3 - 0.5) * 3.0 + (0.45 - soft(height, 2.5)) * 3.0, 0.0, 1.0) * mossy
    green = np.array((0.5, 0.86, 0.34)) * (0.45 + 0.9 * clouds(rng, 2.0))[..., None]
    drawn = drawn * (1.0 - grown[..., None]) + green * 0.8 * grown[..., None]
    drawn = np.clip(drawn / drawn.mean() * mean, 0.0, 1.0) ** (1.0 / 2.2)
    return drawn, height, relief(height, depth / 2.0)


def main():
    for name, fine in (("grass", 2.8), ("straw", 2.3), ("moss", 2.6)):
        color, height = draw(name)
        light = color.mean(axis=2) * (0.75 + 0.45 * np.clip(soft(height, 5.0), 0.0, 1.0))
        tone = drawn_tones(light, 0.95, fine)
        save(f"{TEXTURES}/{name}", painted(np.clip(color, 0.08, 1.0) ** 2.2, tone, 0.14), height, relief(soft(height, 0.9), 1.5),
             0.5 + 0.5 * np.clip(height * 1.5, 0.0, 1.0), 0.95)
        print(f"{name}: spread {tone.std():.3f}")
    drawn, height, normal = stone("ancient", (), 2.3, 0.076, (1.0, 1.0, 0.9), 0.95, 8.0)
    # The alpha of the ancients' stone is the glow of an engraving, and there is none.
    save(f"{TEXTURES}/hull", drawn, np.zeros_like(height), normal, 0.55 + 0.45 * np.clip(height * 1.6, 0.0, 1.0), 0.92)
    drawn, height, normal = stone("fieldstone", (0, 512), 2.3, 0.08, (1.0, 1.0, 0.91), 0.95, 7.0)
    save(f"{TEXTURES}/rock", drawn, height, normal, 0.55 + 0.45 * np.clip(height * 1.6, 0.0, 1.0), 0.92)


if __name__ == "__main__":
    main()
