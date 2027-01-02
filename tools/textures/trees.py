"""The bark of every tree and root of the game (mods/core/tree_bark.gdshader), painted: long plates that flow with the
trunk, pointed at both ends, each with a lit and a shaded side, fine fibres on them, dark furrows between, a little lichen.

Run from the root of the repository:

    uv run --with pillow --with numpy python tools/textures/trees.py

mods/core/level/trees/bark_albedo.png, bark_normal.png: 2 m round a trunk (across) by 4 m along it (down), twice as fine
across as along. Alpha of the albedo is the height, for moss and for the light in the cracks of the great roots. The
planets tint it (mods/core/tree_view.gd), so its mean colour and the spread of its heights are fixed here.
"""

import math

import numpy as np
from PIL import Image, ImageDraw

from kit import OVER, SIZE, around, canvas, clouds, ink, relief, shrink, soft

OUT = "mods/core/level/trees/bark"
SPAN = SIZE * OVER
MEAN = np.array((0.06, 0.0464, 0.0285))  # linear
WOODS = ((1.0, 0.85, 0.69), (1.0, 0.87, 0.71), (0.98, 0.88, 0.73), (1.0, 0.83, 0.66), (0.95, 0.89, 0.74))
LICHEN = np.array((1.0, 1.06, 0.66))
DEEP = 0.17  # the height under which the light of the great roots shows
CRACKS = 0.07  # the share of the bark that lies so deep


def bark():
    rng = np.random.default_rng(4410)
    bend = (clouds(rng, 80.0) - 0.5) * 0.62 + (clouds(rng, 26.0) - 0.5) * 0.4
    color, height = canvas(np.full((SIZE, SIZE, 3), (0.15, 0.115, 0.085)), np.full((SIZE, SIZE), 0.04))
    draws = (ImageDraw.Draw(color), ImageDraw.Draw(height))

    def flow(x, y, long, steps):
        """A line that runs with the grain, down from (x, y)."""
        line = [(x, y)]
        for _ in range(steps):
            way = bend[int(y / OVER) % SIZE, int(x / OVER) % SIZE]
            x, y = x + math.sin(way) * long / steps, y + math.cos(way) * long / steps
            line.append((x, y))
        return line

    def spindle(line, wide, tone, high, hue, lean=1.0, ragged=0.0, side=0.0):
        """A strip along a line, pointed at both ends, its right part in shade (`lean` of the light)."""
        n = len(line) - 1
        left, right, ridge = [], [], []
        for k, (x, y) in enumerate(line):
            half = wide * math.sin(math.pi * min(max(k / n, 0.0), 1.0)) ** 0.55
            x += side * half
            left.append((x - half * (1.0 + rng.uniform(-ragged, ragged)), y))
            right.append((x + half * (1.0 + rng.uniform(-ragged, ragged)), y))
            ridge.append((x + half * 0.3, y))
        for ox, oy in around(left + right):
            at = lambda points: [(px + ox, py + oy) for px, py in points]
            draws[0].polygon(at(left + right[::-1]), fill=ink(tone, hue))
            if lean < 1.0:
                draws[0].polygon(at(ridge + right[::-1]), fill=ink(tone * lean, hue))
            draws[1].polygon(at(left + right[::-1]), fill=int(255 * min(high, 1.0)))

    def plate(wide, long, tone, high):
        line = flow(*rng.uniform(0, SPAN, 2), long, 18)
        hue = WOODS[rng.integers(len(WOODS))]
        spindle(line, wide + 9.0, tone * 0.36, high * 0.3, hue, ragged=0.1)  # the furrow round it
        spindle(line, wide, tone, high, hue, rng.uniform(0.72, 0.84), 0.1)
        for _ in range(int(wide / 5.0)):
            first = rng.integers(1, 11)
            piece = line[first:first + rng.integers(4, 8)]
            off = rng.uniform(-0.7, 0.7) * wide * math.sin(math.pi * (first + 2) / 18)
            dark = rng.uniform() < 0.5
            spindle([(x + off, y) for x, y in piece], rng.uniform(1.6, 4.5), tone * (0.7 if dark else 1.14) * (0.84 if off > 0.3 * wide else 1.0),
                    high * (0.7 if dark else 1.05), hue)

    for i in range(210):
        t = i / 210
        plate(rng.uniform(52, 104) * (1.0 - 0.35 * t), rng.uniform(620, 1500), 0.5 + 0.12 * t + rng.uniform(-0.05, 0.05), 0.45 + 0.4 * t)
    drawn, h = shrink(color) ** 2.2, shrink(height)
    light = drawn.mean(axis=2, keepdims=True)
    # Lichen and weather in broad quiet patches, on what stands out.
    patch = np.clip((clouds(rng, 44.0) * 0.7 + clouds(rng, 8.0) * 0.3 - 0.55) * 4.0, 0.0, 1.0) * np.clip(h * 1.6 - 0.3, 0.0, 1.0)
    drawn = drawn * (1.0 - 0.6 * patch[..., None]) + LICHEN * light * 1.1 * 0.6 * patch[..., None]
    drawn *= (0.84 + 0.32 * clouds(rng, 70.0))[..., None]
    h = soft(h, 0.8) + 0.05 * clouds(rng, 2.0)
    # Heights by their rank, so that the cracks stay as many as the shaders count on.
    rank = np.argsort(np.argsort(h, axis=None)).reshape(h.shape) / h.size
    level = np.where(rank < CRACKS, rank / CRACKS * DEEP, DEEP + (1.0 - DEEP) * (np.maximum(rank - CRACKS, 0.0) / (1.0 - CRACKS)) ** 0.8)
    return np.clip(drawn / drawn.mean(axis=(0, 1)) * MEAN, 0.0, 1.0) ** (1.0 / 2.2), np.clip(level, 0.02, 1.0), h


def main():
    color, level, h = bark()
    Image.fromarray((np.dstack([color, level]) * 255.0).round().astype(np.uint8)).save(OUT + "_albedo.png", optimize=True)
    Image.fromarray((relief(soft(h, 1.0), 5.0) * 255.0).round().astype(np.uint8)).save(OUT + "_normal.png", optimize=True)


if __name__ == "__main__":
    main()
