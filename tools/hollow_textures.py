"""The root's veins and the quarry's grooves for the Hollow (mods/core/hollow_cave.gdshader); its rock and floor are
drawn by tools/textures/hollow.py. Run from the project root:

    uv run --with numpy --with pillow python tools/hollow_textures.py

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
    veins()
    drag()
    print("textures ->", OUT)
