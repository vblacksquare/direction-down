#!/usr/bin/env -S uv run
# /// script
# requires-python = ">=3.10"
# dependencies = ["numpy==2.5.5", "pillow==13.0.0"]
# ///
"""Makes the textures of the mage's spells (mods/core/ruda_*.png). Everything is computed, and the same on every run.

    uv run tools/textures/ruda_textures.py          # into mods/core
    uv run tools/textures/ruda_textures.py -o DIR   # somewhere else

- ruda_noise        tiling noise every shader of hers reads: R soft clouds, G round billows, B a net of veins, A streaks;
- ruda_scorch       the soot her fire leaves, seen from above: colour, and in alpha how much of it;
- ruda_scorch_glow  what still glows in it: cracks and a burnt ring of runes;
- ruda_sigil        her sigil: R the lines, G the shine round them.
"""
import argparse
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

NOISE = 256
SCORCH = 1024  # worked out at this size; the soot is saved at half of it
SIGIL = 512

# Her runes, as strokes [x, y, x, y] in a square from 0 to 1.
RUNES = [
    [[0, 0, 0, 1], [0, 1, 1, .6], [1, .6, 0, .3]],
    [[.5, 0, .5, 1], [.5, 1, 1, .7], [.5, .6, 0, .3]],
    [[0, 0, .5, 1], [.5, 1, 1, 0], [.25, .5, .75, .5]],
    [[0, 0, 0, 1], [1, 0, 1, 1], [0, .7, 1, .3]],
    [[0, 1, 1, 1], [1, 1, 0, .5], [0, .5, 1, 0]],
    [[.5, 0, .5, 1], [0, .75, .5, .45], [1, .75, .5, .45]],
    [[0, .5, .5, 1], [.5, 1, 1, .5], [1, .5, .5, 0], [.5, 0, 0, .5]],
    [[0, 0, 0, 1], [0, 1, .8, .75], [0, .55, .8, .3]],
]


def smooth(lo, hi, v):
    t = np.clip((v - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


def to_srgb(c):
    return np.where(c <= .0031308, c * 12.92, 1.055 * np.clip(c, 0, 1) ** (1 / 2.4) - .055)


def to_bytes(a):
    return (a * 255).round().astype(np.uint8)


# --- noise ------------------------------------------------------------------------------------------------------------

def perlin(cells, seed):
    """Perlin noise that tiles: cells across and down."""
    yy, xx = np.mgrid[0:NOISE, 0:NOISE] / NOISE
    turn = np.random.default_rng(seed).uniform(0, 2 * np.pi, (cells[1], cells[0]))
    gx, gy = np.cos(turn), np.sin(turn)
    x, y = xx * cells[0], yy * cells[1]
    i, j = np.floor(x).astype(int), np.floor(y).astype(int)
    f, g = x - i, y - j
    u, v = f * f * f * (f * (f * 6 - 15) + 10), g * g * g * (g * (g * 6 - 15) + 10)

    def corner(di, dj):
        ii, jj = (i + di) % cells[0], (j + dj) % cells[1]
        return gx[jj, ii] * (f - di) + gy[jj, ii] * (g - dj)

    return (1 - v) * ((1 - u) * corner(0, 0) + u * corner(1, 0)) + v * ((1 - u) * corner(0, 1) + u * corner(1, 1))


def octaves(cells, seed, count=5, gain=.5):
    return sum(perlin((cells[0] * 2 ** o, cells[1] * 2 ** o), seed + o) * gain ** o for o in range(count))


def worley(cells, seed, off=(0., 0.)):
    """Distances to the nearest and the second nearest of scattered points, tiling; off: where each pixel looks instead."""
    yy, xx = np.mgrid[0:NOISE, 0:NOISE] / NOISE
    rng = np.random.default_rng(seed)
    px, py = rng.random((cells, cells)), rng.random((cells, cells))
    x, y = (xx + off[0]) * cells, (yy + off[1]) * cells
    i, j = np.floor(x).astype(int), np.floor(y).astype(int)
    near, next_ = np.full(x.shape, 9.), np.full(x.shape, 9.)
    for a in (-1, 0, 1):
        for b in (-1, 0, 1):
            ii, jj = (i + a) % cells, (j + b) % cells
            d = np.hypot(i + a + px[jj, ii] - x, j + b + py[jj, ii] - y)
            next_ = np.where(d < near, near, np.minimum(next_, d))
            near = np.minimum(near, d)
    return near, next_


def even(a):
    """An even histogram, so that every threshold in a shader cuts off its share."""
    return a.ravel().argsort().argsort().reshape(a.shape) / a.size


def noise():
    clouds = even(octaves((4, 4), 1))
    billows = even(sum((1 - worley(c, 40 + c)[0]) * w for c, w in ((5, 1.), (10, .5), (20, .25))))
    # The veins wander: their net is worked out at places shifted by soft noise.
    off = (octaves((4, 4), 61, 3) * .085, octaves((4, 4), 71, 3) * .085)
    near, next_ = worley(7, 90, off)
    veins = np.clip(1 - (next_ - near) * 3.2, 0, 1) ** 1.5
    near, next_ = worley(15, 91, off)
    fine = np.clip(1 - (next_ - near) * 3.0, 0, 1) ** 1.5 * .55
    streaks = even(octaves((16, 2), 21, 4, .6))
    return Image.fromarray(to_bytes(np.stack([clouds, billows, np.maximum(veins, fine), streaks], -1)), "RGBA")


# --- burnt ground -----------------------------------------------------------------------------------------------------

def scorch(noise_image):
    n = SCORCH
    texture = np.asarray(noise_image).astype(float) / 255

    def tile(x, y, channel):
        x, y = (x % 1) * NOISE, (y % 1) * NOISE
        i, j = np.floor(x).astype(int), np.floor(y).astype(int)
        f, g = x - i, y - j
        p = lambda a, b: texture[(j + b) % NOISE, (i + a) % NOISE, channel]
        return (p(0, 0) * (1 - f) + p(1, 0) * f) * (1 - g) + (p(0, 1) * (1 - f) + p(1, 1) * f) * g

    yy, xx = (np.mgrid[0:n, 0:n] + .5) / n * 2 - 1
    r, turn = np.hypot(xx, yy), np.arctan2(yy, xx) / (2 * np.pi)
    clouds = tile(xx * .9 + .3, yy * .9, 0) * .6 + tile(xx * 2.6, yy * 2.6 + .4, 0) * .4
    blown = tile(turn * 3.0, r * .25 + .1, 3) * .6 + tile(turn * 7.0 + .2, r * .4, 3) * .4  # streaks outward
    edge = r + (clouds - .5) * .32 + (blown - .5) * .30
    soot = (1 - smooth(.70, .93, edge)) * (.62 + .38 * smooth(.25, .7, clouds * .6 + blown * .4))
    soot *= 1 - .35 * smooth(.55, .9, tile(xx * 3.1 + .7, yy * 3.1, 1)) * smooth(.25, .6, r)
    soot *= 1 - smooth(.93, 1.0, r)
    warm = tile(xx * 1.7, yy * 1.7 + .2, 0)
    color = np.stack([.040 + .03 * warm, .034 + .016 * warm, .036 + .01 * warm], -1) * (.7 + .6 * blown[..., None])
    soot_image = Image.fromarray(to_bytes(np.dstack([to_srgb(color), np.clip(soot * .96, 0, 1)])), "RGBA")

    # The cracks are broken, and denser towards the middle.
    net = tile(xx * 1.55 + .15, yy * 1.55 + .55, 2)
    live = smooth(.42, .8, tile(xx * 1.3 + .8, yy * 1.3 + .1, 0) * .7 + (1 - r) * .5)
    cracks = smooth(.55, .95, net) * live * (1 - smooth(.6, .86, r))
    hot = smooth(.2, .9, net) * live * (1 - smooth(.35, .8, r)) * .22
    runes = np.asarray(_burnt_runes().resize((n, n), Image.LANCZOS)).astype(float) / 255
    runes *= .45 + .55 * smooth(.25, .6, tile(xx * 2.1 + .5, yy * 2.1, 0))
    lines = Image.fromarray((np.clip(cracks + runes, 0, 1) * 255).astype(np.uint8))
    halo = np.asarray(lines.filter(ImageFilter.GaussianBlur(7))).astype(float) / 255
    glow = np.clip(np.clip(np.maximum(cracks, runes), 0, 1) + halo * .45 + hot, 0, 1)
    # From dark red through orange to amber in the middle of a line.
    ramp = np.array([[0, 0, 0], [.10, .003, .0], [.42, .02, .0], [.85, .085, .002], [1., .30, .02]])
    at = glow * 4
    i = np.minimum(at.astype(int), 3)
    f = (at - i)[..., None]
    glow_image = Image.fromarray(to_bytes(to_srgb(ramp[i] * (1 - f) + ramp[i + 1] * f)), "RGB")
    return soot_image.resize((n // 2, n // 2), Image.LANCZOS), glow_image


def _burnt_runes():
    size = SCORCH * 2
    image = Image.new("L", (size, size))
    draw = ImageDraw.Draw(image)
    place = lambda x, y: ((x + 1) / 2 * size, (y + 1) / 2 * size)
    count = 24
    for radius, width in ((.865, .008), (.735, .006)):
        for k in range(count):
            draw.arc([place(-radius, -radius), place(radius, radius)], 360 * k / count + 1.5, 360 * (k + 1) / count - 1.5,
                     fill=255, width=round(width * size / 2))
    for k in range(count):
        turn = 2 * np.pi * (k + .5) / count
        out = np.array([np.cos(turn), np.sin(turn)])
        side = np.array([out[1], -out[0]])
        for stroke in RUNES[(k * 5) % len(RUNES)]:
            ends = [out * (.765 + .075 * stroke[e + 1]) + side * (stroke[e] - .5) * .07 for e in (0, 2)]
            draw.line([place(*ends[0]), place(*ends[1])], fill=255, width=round(.0095 * size / 2))
    return image


# --- the sigil --------------------------------------------------------------------------------------------------------

def sigil():
    """Two rings with runes between them, a seven-pointed star, an eye of rings within, and teeth outside."""
    size = SIGIL * 4
    image = Image.new("L", (size, size))
    draw = ImageDraw.Draw(image)
    place = lambda v: ((v[0] + 1) / 2 * size, (v[1] + 1) / 2 * size)
    thick = lambda w: max(1, round(w * size / 2))
    at = lambda radius, turn: np.array([np.cos(turn * 2 * np.pi), np.sin(turn * 2 * np.pi)]) * radius

    def ring(radius, width, parts=1, share=1.0):
        for k in range(parts):
            start = 360 * k / parts
            draw.arc([place((-radius, -radius)), place((radius, radius))], start, start + 360 / parts * share,
                     fill=255, width=thick(width))

    def line(a, b, width):
        w = thick(width)
        draw.line([place(a), place(b)], fill=255, width=w)
        for end in (place(a), place(b)):
            draw.ellipse([end[0] - w / 2, end[1] - w / 2, end[0] + w / 2, end[1] + w / 2], fill=255)

    ring(.955, .022)
    ring(.905, .008, 28, .72)
    ring(.665, .016)
    for k in range(14):
        out = at(1, (k + .5) / 14)
        side = np.array([out[1], -out[0]])
        for stroke in RUNES[(k * 5) % len(RUNES)]:
            line(*[out * (.705 + .15 * stroke[e + 1]) + side * (stroke[e] - .5) * .13 for e in (0, 2)], .02)
        line(at(.70, k / 14), at(.86, k / 14), .008)
    for k in range(7):
        line(at(.645, (k - 1.75) / 7), at(.645, (k + 1.25) / 7), .013)
    ring(.30, .012)
    ring(.235, .006, 16, .6)
    ring(.13, .022)
    for k in range(7):
        turn = (k - 1.25) / 7
        draw.polygon([place(at(.99, turn)), place(at(.93, turn - .012)), place(at(.93, turn + .012))], fill=255)
    small = image.resize((SIGIL, SIGIL), Image.LANCZOS)
    shine = np.asarray(small.filter(ImageFilter.GaussianBlur(9))).astype(float) / 255
    lines = np.asarray(small).astype(float) / 255
    return Image.fromarray(to_bytes(np.dstack([lines, np.clip(shine * 1.8, 0, 1), np.zeros_like(shine)])), "RGB")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("-o", "--out", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../mods/core"))
    out = parser.parse_args().out
    os.makedirs(out, exist_ok=True)
    clouds = noise()
    soot, glow = scorch(clouds)
    for name, image in {"noise": clouds, "scorch": soot, "scorch_glow": glow, "sigil": sigil()}.items():
        image.save(os.path.join(out, "ruda_%s.png" % name))


if __name__ == "__main__":
    main()
