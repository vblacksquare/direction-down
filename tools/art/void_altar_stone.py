"""Draws the hewn stone of the hidden altar (mods/core/void_altar_stone.gdshader): one picture that repeats without a seam.
Red: the tone. Green and blue: the slope to the right and down, 0.5 is level. Alpha: how deep in a crack or a pit.

    uv run --with numpy --with pillow python3 tools/art/void_altar_stone.py mods/core/textures/void_altar_stone.png
"""
import sys

import numpy as np
from PIL import Image

N = 1024
rng = np.random.default_rng(2027)
fx, fy = np.meshgrid(np.fft.fftfreq(N) * N, np.fft.fftfreq(N) * N)


def noise(low, high, power=1.0, stretch=1.0, turn=0.0):
    """Waves of `low` to `high` a picture, -1..1 or so; stretched along a line turned by `turn`."""
    u = (fx * np.cos(turn) + fy * np.sin(turn)) * stretch
    v = -fx * np.sin(turn) + fy * np.cos(turn)
    f = np.hypot(u, v)
    band = np.where(f > 0, 1.0 / np.maximum(f, 1e-6) ** power, 0.0) * np.exp(-((low / np.maximum(f, 1e-6)) ** 4)) * np.exp(-((f / high) ** 4))
    out = np.fft.ifft2(np.fft.fft2(rng.normal(size=(N, N))) * band).real
    return out / out.std() / 2.0


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def cells(count, bend):
    """How far from the border between the cells of scattered points, in pictures."""
    y, x = np.mgrid[0:N, 0:N] / N
    x, y = x + bend * noise(3, 40, 1.4), y + bend * noise(3, 40, 1.4)
    near, next_ = np.full((N, N), 9.0), np.full((N, N), 9.0)
    for px, py in rng.uniform(size=(count, 2)):
        d = np.hypot((x - px + 0.5) % 1.0 - 0.5, (y - py + 0.5) % 1.0 - 0.5)
        next_ = np.minimum(next_, np.maximum(near, d))
        near = np.minimum(near, d)
    return next_ - near


broad, grain = noise(2, 14, 1.3), noise(90, 420, 0.3)
lumps = noise(8, 90, 1.5)
# Chisel strokes, in two directions, each where the mason happened to work so.
where = step(-0.25, 0.25, noise(2, 8, 1.0))
strokes = noise(14, 130, 0.9, 7.0, 0.9) * where + noise(14, 130, 0.9, 7.0, -0.6) * (1.0 - where)
pits = step(0.72, 1.15, noise(40, 130, 0.4)) * step(-0.3, 0.5, noise(3, 16, 1.0))
crack = (1.0 - step(0.0015, 0.007, cells(9, 0.035))) * step(-0.15, 0.25, noise(3, 9, 1.0))
hair = (1.0 - step(0.0005, 0.0035, cells(34, 0.03))) * step(0.15, 0.5, noise(3, 10, 1.0))
# Flakes that came off: flat steps with a sharp edge.
flake = step(0.18, 0.24, noise(3, 40, 1.7)) * 0.7 + step(0.42, 0.47, noise(4, 50, 1.7)) * 0.5
deep = np.clip(crack + 0.6 * hair + 0.75 * pits, 0.0, 1.0)
height = 0.9 * lumps + 0.55 * strokes + 0.16 * grain - 1.1 * flake - 2.6 * crack - 1.1 * hair - 1.3 * pits
slope = lambda axis: np.clip(0.5 - 0.5 * 0.55 * (np.roll(height, -1, axis) - np.roll(height, 1, axis)) * 1.6, 0.0, 1.0)  # noqa: E731
tone = 0.56 + 0.1 * broad + 0.09 * lumps + 0.08 * strokes + 0.06 * grain - 0.1 * flake + 0.07 * step(0.3, 0.9, noise(4, 30, 1.2))
tone = np.clip(tone, 0.0, 1.0) * (1.0 - 0.72 * deep)
Image.fromarray((np.dstack([tone, slope(1), slope(0), deep]) * 255).round().astype(np.uint8), "RGBA").save(sys.argv[1])
