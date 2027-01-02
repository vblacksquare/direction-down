"""The bark and the leaves of the trees of the Great Roots (mods/core/tree_bark.gdshader, tree_leaf.gdshader), made of
two pictures in tools/textures/trees that were generated on fal.ai on January 2, 2027: bark_plates.png
(fal-ai/patina/material) and leaf_sprays.png (fal-ai/z-image/turbo).

Run from the root of the repository:

    uv run --with pillow --with numpy python tools/textures/great_roots_trees.py

mods/core/level/great_roots/trees/bark_albedo.png, bark_normal.png: 2 m round a trunk by 4 m along it, alpha of the
albedo is the height. leaves.png: the atlas of tools/blender/tree_textures.py with another cluster of leaves, grey.
"""

import math
import os

import numpy as np
from PIL import Image

from trees import CRACKS, DEEP, MEAN

SOURCE = "tools/textures/trees"
OUT = "mods/core/level/great_roots/trees"
SHARED = "mods/core/level/trees/leaves.png"
WIDE, LONG = 768, 1536
STRENGTH = 2.5  # how much stronger the drawing of the bark becomes
DEPTH = 5.0
LAP = 96  # columns of the two sides that are laid over each other where the picture does not meet itself
CLUSTER = 512


def soft(a, radius):
    """A gaussian blur that wraps round the edges (kit.py's, for a picture that is not square)."""
    fy, fx = np.fft.fftfreq(a.shape[0])[:, None], np.fft.fftfreq(a.shape[1])[None, :]
    return np.real(np.fft.ifft2(np.fft.fft2(a) * np.exp(-2.0 * (np.pi * radius) ** 2 * (fy ** 2 + fx ** 2))))


def join_sides(drawn):
    """Makes the picture meet itself left to right: its two sides overlap and are cut along the line where they differ
    least, which runs down the furrows."""
    left, right = drawn[:, :LAP], drawn[:, -LAP:]
    cost = ((left - right) ** 2).sum(axis=2) + 1e-4
    rows = np.vstack([cost, cost])  # twice round, so that the line closes on itself
    best = rows.copy()
    for y in range(1, len(rows)):
        before = np.pad(best[y - 1], 1, constant_values=np.inf)
        best[y] += np.minimum(np.minimum(before[:-2], before[1:-1]), before[2:])
    line = np.zeros(len(rows), int)
    line[-1] = int(best[-1].argmin())
    for y in range(len(rows) - 2, -1, -1):
        low = max(line[y + 1] - 1, 0)
        line[y] = low + int(best[y, low:line[y + 1] + 2].argmin())
    line = line[LONG // 2:LONG // 2 + LONG]
    line = np.roll(line, LONG // 2)
    keep = np.clip((np.arange(LAP)[None, :] - line[:, None]) / 3.0 + 0.5, 0.0, 1.0)[..., None]
    return np.hstack([left * keep + right * (1.0 - keep), drawn[:, LAP:-LAP]])


def relief(height, depth):
    slope_x = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * depth
    slope_y = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * depth
    normal = np.dstack([-slope_x, slope_y, np.ones_like(height)])
    return normal / np.linalg.norm(normal, axis=2)[..., None] * 0.5 + 0.5


def bark():
    drawn = np.asarray(Image.open(SOURCE + "/bark_plates.png").convert("RGB"), float) / 255.0
    joined = Image.fromarray((join_sides(drawn) * 255.0).round().astype(np.uint8))
    drawn = np.asarray(joined.resize((WIDE, LONG), Image.LANCZOS), float) / 255.0
    mean = drawn.mean(axis=(0, 1))
    light = drawn.mean(axis=2)
    # What is darker than its surroundings lies deep; the tone of a whole plate is no height.
    h = soft(light, 1.0) - 0.8 * soft(light, 42.0)
    drawn = np.clip(mean + (drawn - mean) * STRENGTH, 0.02, 1.0) ** 2.2
    rank = np.argsort(np.argsort(h, axis=None)).reshape(h.shape) / h.size
    deep = np.clip(1.0 - rank / 0.22, 0.0, 1.0)
    drawn *= (1.0 - 0.55 * deep)[..., None]
    color = np.clip(drawn / drawn.mean(axis=(0, 1)) * MEAN, 0.0, 1.0) ** (1.0 / 2.2)
    level = np.where(rank < CRACKS, rank / CRACKS * DEEP,
                     DEEP + (1.0 - DEEP) * (np.maximum(rank - CRACKS, 0.0) / (1.0 - CRACKS)) ** 0.8)
    low, high = np.percentile(h, (1, 99))
    return color, np.clip(level, 0.02, 1.0), relief(np.clip((h - low) / (high - low), 0.0, 1.0), DEPTH)


def sprays():
    """The leaves of the picture, grey, with what is not a leaf cut away: the ground behind them and the wood."""
    drawn = np.asarray(Image.open(SOURCE + "/leaf_sprays.png").convert("RGB"), float) / 255.0
    r, g, b = drawn[..., 0], drawn[..., 1], drawn[..., 2]
    green = np.clip((g - np.maximum(r, b) + 0.012) / 0.03, 0.0, 1.0)
    dark = np.clip((0.3 - drawn.max(axis=2)) / 0.06, 0.0, 1.0)  # the shade between the leaves belongs to them
    alpha = np.maximum(green, dark)
    alpha[900:] = 0.0
    tone = g ** 0.9
    return tone, alpha


def leaves():
    """Turned copies of the sprays over one another, the lower ones darker: one ragged cluster of small leaves."""
    rng = np.random.default_rng(718)
    tone, alpha = sprays()
    picture = Image.fromarray((np.dstack([tone, alpha]) * 255.0).round().astype(np.uint8), "LA")
    size = CLUSTER * 2
    out, cover = np.full((size, size), 0.3), np.zeros((size, size))
    count = 9
    for i in range(count):
        t = i / (count - 1)
        # The first lie at the rim, the last in the middle and a little above it.
        a, far = i * math.pi * (3 - 5 ** 0.5), (0.235 * (1.0 - t) ** 0.6 + 0.02) * size
        wide = int(size * rng.uniform(0.58, 0.68))
        one = picture.resize((wide, wide), Image.LANCZOS).rotate(math.degrees(-a) + 90.0 + rng.uniform(-30, 30), Image.BICUBIC)
        one = np.asarray(one, float) / 255.0
        x, y = (int(size / 2 + f(a) * far - wide / 2) for f in (math.cos, math.sin))
        up = 0.5 - (y + wide / 2) / size
        tone_here = (one[..., 0] - 0.45) * 0.55 + 0.5 + 0.12 * t + 0.5 * up
        box = np.s_[max(y, 0):y + wide, max(x, 0):x + wide]
        part = np.s_[max(-y, 0):max(-y, 0) + out[box].shape[0], max(-x, 0):max(-x, 0) + out[box].shape[1]]
        over = one[..., 1][part]
        out[box] = out[box] * (1.0 - over) + tone_here[part] * over
        cover[box] = np.maximum(cover[box], over)
    atlas = np.asarray(Image.open(SHARED).convert("RGBA"), float) / 255.0
    small = lambda a: np.asarray(Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).resize((CLUSTER, CLUSTER), Image.LANCZOS), float) / 255.0
    solid = small(cover)
    grey = small(out * cover + 0.45 * (1.0 - cover))
    # As bright on the whole as the cluster it stands in for: the shader's three tones are set for that.
    old = atlas[:, :CLUSTER]
    want, have = (np.average(a, weights=w) for a, w in ((old[..., 0], old[..., 3]), (grey, solid)))
    print(f"leaves: cover {solid.mean():.2f} (was {old[..., 3].mean():.2f}), tone {have:.2f} -> {want:.2f}")
    grey = np.clip(grey + want - have, 0.0, 1.0)
    atlas[:, :CLUSTER] = np.dstack([grey, grey, grey, np.maximum(solid, 0.004)])
    return atlas


def write(name, data):
    Image.fromarray((data * 255.0).round().astype(np.uint8)).save(f"{OUT}/{name}.png", optimize=True)


def main():
    os.makedirs(OUT, exist_ok=True)
    color, level, normal = bark()
    write("bark_albedo", np.dstack([color, level]))
    write("bark_normal", normal)
    write("leaves", leaves())


if __name__ == "__main__":
    main()
