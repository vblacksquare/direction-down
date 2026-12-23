"""Makes the pictures the burning of a sector is drawn with (src/client/hellfire.gdshader), into mods/core/textures.
Every picture repeats without a seam. Needs numpy only; Blender's own Python has it:

    /Applications/Blender.app/Contents/Resources/*/python/bin/python3* tools/blender/fire_textures.py

fire_noise.png   R broad noise, G fine noise, B billows (ridged), A the noise the others are bent by
fire_cracks.png  R how close a wide crack is, G how close a fine one is, B a number of its own for every slab
                 between the wide cracks, A broad patches
"""

import os
import struct
import sys
import zlib

import numpy as np

SIZE = 512
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "mods", "core", "textures")


def grid():
    u = (np.arange(SIZE) + 0.5) / SIZE
    return np.meshgrid(u, u)


def perlin(x, y, period, seed):
    """Gradient noise over (x, y) in 0..1 with `period` cells a side, about -1..1."""
    rng = np.random.default_rng(seed)
    angle = rng.random((period, period)) * 2 * np.pi
    gx, gy = np.cos(angle), np.sin(angle)
    px, py = x * period, y * period
    ix, iy = np.floor(px).astype(int), np.floor(py).astype(int)
    fx, fy = px - ix, py - iy

    def corner(dx, dy):
        cx, cy = (ix + dx) % period, (iy + dy) % period
        return gx[cy, cx] * (fx - dx) + gy[cy, cx] * (fy - dy)

    def fade(t):
        return t * t * t * (t * (t * 6 - 15) + 10)

    u, v = fade(fx), fade(fy)
    low = corner(0, 0) * (1 - u) + corner(1, 0) * u
    high = corner(0, 1) * (1 - u) + corner(1, 1) * u
    return (low * (1 - v) + high * v) * 1.41


def fbm(x, y, period, octaves, seed, gain=0.5, ridged=False):
    total, weight, sum_weights = 0.0, 1.0, 0.0
    for o in range(octaves):
        n = perlin(x, y, period << o, seed + o * 101)
        total = total + (1.0 - 2.0 * np.abs(n) if ridged else n) * weight
        sum_weights += weight
        weight *= gain
    return total / sum_weights


def spread(a, low=0.4, high=99.6):
    """Stretched over 0..1."""
    lo, hi = np.percentile(a, [low, high])
    return np.clip((a - lo) / (hi - lo), 0.0, 1.0)


def cells(x, y, count, seed):
    """Cellular noise: (distance to the nearest point, to the second, the number of the nearest), in cells."""
    rng = np.random.default_rng(seed)
    jitter = rng.random((count, count, 2)) * 0.9 + 0.05
    number = rng.random((count, count))
    px, py = x * count, y * count
    ix, iy = np.floor(px).astype(int), np.floor(py).astype(int)
    first = np.full(x.shape, 9.0)
    second = np.full(x.shape, 9.0)
    own = np.zeros(x.shape)
    for dy in (-2, -1, 0, 1, 2):
        for dx in (-2, -1, 0, 1, 2):
            cx, cy = ix + dx, iy + dy
            j = jitter[cy % count, cx % count]
            d = np.hypot(px - (cx + j[..., 0]), py - (cy + j[..., 1]))
            nearer = d < first
            second = np.where(nearer, first, np.minimum(second, d))
            own = np.where(nearer, number[cy % count, cx % count], own)
            first = np.where(nearer, d, first)
    return first, second, own


def png(path, rgba):
    data = (np.clip(rgba, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)
    h, w, _ = data.shape
    raw = b"".join(b"\0" + data[row].tobytes() for row in range(h))

    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))

    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)))
        f.write(chunk(b"IDAT", zlib.compress(raw, 9)))
        f.write(chunk(b"IEND", b""))


def noise_picture():
    x, y = grid()
    wx = fbm(x, y, 5, 4, 11)
    wy = fbm(x, y, 5, 4, 23)
    broad = fbm(x + wx * 0.09, y + wy * 0.09, 4, 5, 37, 0.55)
    fine = fbm(x + wy * 0.05, y + wx * 0.05, 11, 4, 41, 0.6)
    billows = fbm(x + wx * 0.11, y + wy * 0.11, 6, 4, 53, 0.55, ridged=True)
    bend = fbm(x, y, 3, 4, 67)
    return np.stack([spread(broad), spread(fine), spread(billows), spread(bend)], -1)


def crack_picture():
    x, y = grid()
    wx = fbm(x, y, 7, 4, 71)
    wy = fbm(x, y, 7, 4, 83)
    bx, by = x + wx * 0.055, y + wy * 0.055
    first, second, own = cells(bx, by, 6, 5)
    wide = np.exp(-(second - first) * 7.0)
    first_fine, second_fine, _ = cells(x + wy * 0.03, y + wx * 0.03, 19, 9)
    fine = np.exp(-(second_fine - first_fine) * 9.0)
    # A crack opens and closes along its length.
    wide *= 0.45 + 0.55 * spread(fbm(x, y, 13, 3, 97))
    fine *= spread(fbm(x, y, 9, 3, 103), 25, 85)
    patches = spread(fbm(x + wx * 0.08, y + wy * 0.08, 3, 5, 107, 0.6))
    return np.stack([wide, fine, own, patches], -1)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else OUT
    os.makedirs(out, exist_ok=True)
    png(os.path.join(out, "fire_noise.png"), noise_picture())
    png(os.path.join(out, "fire_cracks.png"), crack_picture())
    print("[fire_textures] written to %s" % out)


main()
