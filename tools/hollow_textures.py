"""The textures of the Hollow's cave shader (mods/core/hollow_cave.gdshader), all made here: tiling stone and the
root's veins. Run from the project root:

    uv run --with numpy --with pillow python tools/hollow_textures.py

- stone.png: R broad mottle, G fine grain, B cracks (1 on a crack), A height.
- stone_normal.png: the normal map of that height.
- veins.png: R the vein (1 in its middle), G how far along its root (the pulse runs by it), B the glow round it.
- drag.png: the grooves of hauled blocks, a decal of the quarry.
"""

import os

import numpy as np
from PIL import Image

OUT = "mods/core/level/hollow/cave"
SIZE = 1024


def noise(seed, fall, low=1.0):
    """Tiling noise from 0 to 1: a spectrum falling off as frequency to the power `fall`."""
    rng = np.random.default_rng(seed)
    fx = np.fft.fftfreq(SIZE) * SIZE
    f = np.hypot(*np.meshgrid(fx, fx))
    f[0, 0] = 1.0
    amp = f ** -fall
    amp[f < low] = 0.0
    wave = np.fft.ifft2(amp * np.exp(2j * np.pi * rng.random((SIZE, SIZE)))).real
    wave -= wave.min()
    return wave / wave.max()


def cells(seed, count, warp):
    """Tiling distance to the borders of `count` broken cells: 0 on a border."""
    rng = np.random.default_rng(seed)
    points = rng.random((count, 2)) * SIZE
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    x = x + (noise(seed + 1, 1.8, 3) - 0.5) * warp
    y = y + (noise(seed + 2, 1.8, 3) - 0.5) * warp
    first = np.full((SIZE, SIZE), 1e9, np.float32)
    second = first.copy()
    for px, py in points:
        dx = np.abs(x - px) % SIZE
        dy = np.abs(y - py) % SIZE
        d = np.hypot(np.minimum(dx, SIZE - dx), np.minimum(dy, SIZE - dy)).astype(np.float32)
        closer = d < first
        second = np.where(closer, first, np.minimum(second, d))
        first = np.where(closer, d, first)
    return second - first


def stone():
    broad = noise(11, 1.9, 2)
    fine = noise(12, 0.9, 24)
    plates = cells(13, 46, 90.0)
    small = cells(16, 260, 34.0)
    # A few long splits and no net of them, which reads as dried mud.
    cracks = np.clip(1.0 - plates / 4.0, 0, 1) * np.clip(noise(14, 1.6, 3) * 3.2 - 1.9, 0, 1)
    facets = np.clip(plates / 90.0, 0, 1) ** 0.5
    height = np.clip(0.5 * broad + 0.22 * facets + 0.16 * noise(17, 1.7, 6) + 0.05 * fine - 0.2 * cracks
                     + 0.05 * np.clip(small / 30.0, 0, 1), 0, 1)
    height -= height.min()
    height /= height.max()
    save("stone.png", np.dstack([broad, fine, cracks, height]))
    gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 14.0
    gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 14.0
    n = np.dstack([-gx, gy, np.ones_like(gx)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    save("stone_normal.png", n * 0.5 + 0.5)


def veins():
    """Roots that hang down the tile and fork: red the thin thread of light in them, green how far along it lies,
    blue the body of the root."""
    rng = np.random.default_rng(31)
    heart = np.zeros((SIZE, SIZE), np.float32)
    along = np.zeros((SIZE, SIZE), np.float32)
    body = np.zeros((SIZE, SIZE), np.float32)

    def dab(cx, cy, r, phase):
        reach = int(r) + 3
        offsets = np.arange(-reach, reach + 1)
        xs = (offsets + int(cx)) % SIZE
        ys = (offsets + int(cy)) % SIZE
        gx, gy = np.meshgrid(offsets + int(cx) - cx, offsets + int(cy) - cy)
        d = np.hypot(gx, gy)
        at = np.ix_(ys, xs)
        thread = np.clip((max(r * 0.28, 1.0) - d) / 1.5 + 0.5, 0, 1) * min(1.0, r / 5.0)
        along[at] = np.where(thread > heart[at], phase, along[at])
        heart[at] = np.maximum(heart[at], thread)
        body[at] = np.maximum(body[at], np.clip((r - d) / 2.5 + 0.5, 0, 1))

    def root(cx, cy, angle, width, length, phase, depth):
        turn = 0.0
        home = angle
        for i in range(int(length / 2)):
            turn = turn * 0.85 + rng.normal(0, 0.016)
            angle += turn + (home - angle) * 0.02
            cx += np.cos(angle) * 2.0
            cy += np.sin(angle) * 2.0
            t = i / (length / 2)
            r = width * (1.0 - 0.8 * t)
            phase += 2.0 / 700.0
            dab(cx % SIZE, cy % SIZE, max(r, 1.0), phase % 1.0)
            if depth < 2 and width > 3.0 and rng.random() < 0.011:
                root(cx, cy, angle + rng.choice([-1, 1]) * rng.uniform(0.4, 0.9), r * 0.6, length * (1 - t) * 0.7, phase,
                     depth + 1)

    for i in range(6):
        root((i + rng.uniform(0.2, 0.8)) / 6.0 * SIZE, rng.random() * SIZE, np.pi / 2 + rng.uniform(-0.4, 0.4),
             rng.uniform(8.0, 15.0), rng.uniform(600, 1100), rng.random(), 0)
    save("veins.png", np.dstack([heart, along, body]))


def drag():
    """The grooves left where blocks were hauled: dark, ragged, along x, fading at both ends (colour and alpha)."""
    rng = np.random.default_rng(41)
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32) / SIZE
    mark = np.zeros((SIZE, SIZE), np.float32)
    rough = noise(42, 1.2, 8)
    for at, wide, strong in ((0.22, 0.045, 1.0), (0.38, 0.018, 0.6), (0.62, 0.02, 0.5), (0.77, 0.05, 0.95)):
        wander = (noise(int(rng.integers(100, 900)), 2.2, 2)[0] - 0.5) * 0.07
        across = np.abs(y - at - wander[None, :])
        line = np.clip(1.0 - across / wide, 0, 1) ** 0.6
        mark = np.maximum(mark, line * strong * (0.45 + 0.8 * rough))
    ends = np.clip(x / 0.14, 0, 1) * np.clip((1.0 - x) / 0.14, 0, 1)
    alpha = np.clip(mark * ends, 0, 1) * 0.72
    dark = np.full((SIZE, SIZE), 0.035, np.float32)
    save("drag.png", np.dstack([dark, dark, dark * 1.05, alpha]))


def save(name, data):
    os.makedirs(OUT, exist_ok=True)
    picture = Image.fromarray((np.clip(data, 0, 1) * 255 + 0.5).astype(np.uint8))
    picture.resize((SIZE // 2, SIZE // 2), Image.LANCZOS).save(os.path.join(OUT, name), optimize=True)


if __name__ == "__main__":
    stone()
    veins()
    drag()
    print("textures ->", OUT)
