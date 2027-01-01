"""The ground and the stone of the Frozen Reach. Drawn by code: `grass`, snow packed by the wind (long soft ripples,
hard tongues of crust, a few dead tufts), `straw`, old crusted snow broken down to grass and gravel, `moss`, deep soft
snow, `mud`, black ice, `sand`, frozen gravel, `ash`, snow trodden into gravel, and `relic`, the ancients' flags under
the frost. From the pictures of the Barren Fields (tools/textures/barren_fields, made on fal.ai): `hull`, the ancients'
courses with rime in the joints, and `rock`, slate gone white in its hollows.

    uv run --with pillow --with numpy python tools/textures/frozen_reach.py
"""

import math

import numpy as np
from PIL import ImageDraw

from kit import OVER, SIZE, around, blade, canvas, clouds, drawn_tones, painted, relief, save, shrink, soft, stone

TEXTURES = "mods/core/level/frozen_reach/textures"
RIME = (0.55, 0.62, 0.76)  # linear
SNOW = np.array((0.93, 0.96, 1.03))  # hues, sRGB, all of these
BLUE = np.array((0.84, 0.91, 1.07))
STRAW = np.array((0.922, 0.958, 1.015))
PEBBLES = [np.array((0.98, 0.98, 1.02)), np.array((0.945, 0.968, 1.01)), np.array((0.93, 0.97, 1.05))]


def outline(rng, x, y, r, way, stretch, points, torn, crumbly=0.0):
    """The edge of a patch or a stone round (x, y): lumpy as a whole, longer along `way`, and with `crumbly` broken
    into ever smaller teeth."""
    turn = np.linspace(0.0, math.tau, points, endpoint=False) + rng.uniform(-0.4, 0.4, points) * math.tau / points
    radius = r * (1.0 + 0.16 * np.sin(2.0 * turn + rng.uniform(0.0, math.tau))
                  + 0.12 * np.sin(3.0 * turn + rng.uniform(0.0, math.tau)) + rng.normal(0.0, torn, points))
    edge = np.stack([np.cos(turn) * radius * stretch, np.sin(turn) * radius], axis=1)
    for _ in range(3 if crumbly else 0):
        ahead = np.roll(edge, -1, 0)
        run = ahead - edge
        middle = (edge + ahead) * 0.5 + np.stack([run[:, 1], -run[:, 0]], axis=1) * rng.normal(0.0, crumbly, (len(edge), 1))
        edge = np.stack([edge, middle], axis=1).reshape(-1, 2)
    c, s = math.cos(way), math.sin(way)
    return [(x + a * c - b * s, y + a * s + b * c) for a, b in edge]


def fill(draw, points, value, dx=0.0, dy=0.0):
    """One shape in light or height (0..1) or in colour, drawn again past every edge it crosses."""
    moved = [((px + dx) * OVER, (py + dy) * OVER) for px, py in points]
    value = np.clip(np.asarray(value, float) * 255.0, 0.0, 255.0).astype(int)
    for ox, oy in around(moved):
        draw.polygon([(px + ox, py + oy) for px, py in moved], fill=tuple(value.tolist()) if value.ndim else int(value))


def places(rng, field, count, threshold):
    """Spots where `field` (0..1) is over `threshold`."""
    out = []
    while len(out) < count:
        x, y = rng.uniform(0.0, SIZE, 2)
        if field[int(y), int(x)] > threshold:
            out.append((x, y))
    return out


def lit(height, depth):
    """The light and shade of a surface of this height, -1..1: the sun comes from the upper left."""
    slope = (np.roll(height, -2, 1) - np.roll(height, 2, 1)) + (np.roll(height, -2, 0) - np.roll(height, 2, 0))
    return np.tanh(slope * depth)


def drifts(rng, count, way, bend):
    """The height of wind-packed snow, 0..1: long bent ripples, gentle to the wind and steep in its lee, that come and
    go."""
    v, u = np.mgrid[0:SIZE, 0:SIZE] / SIZE
    kx, ky = round(count * math.cos(way)), round(count * math.sin(way))
    phase = kx * u + ky * v + (clouds(rng, 90.0) - 0.5) * bend + (clouds(rng, 30.0) - 0.5) * bend * 0.3
    t = phase % 1.0
    wave = np.where(t < 0.78, (t / 0.78) ** 1.6, 0.5 + 0.5 * np.cos((t - 0.78) / 0.22 * math.pi))
    return soft(wave, 3.0) * np.clip((clouds(rng, 75.0) - 0.3) * 2.0, 0.0, 1.0)


def tufts(rng, draws, spots, blades, reach, tone, high, color=None):
    """Dead grass standing out of the snow, bent one way by the wind."""
    for x, y in spots:
        way = rng.normal(0.35, 0.4)
        for _ in range(rng.integers(*blades)):
            # Roots along a short row across the wind, so a clump is combed flat and never a star.
            across = rng.normal(0.0, 8.0)
            blade(draws, (x - math.sin(way) * across) * OVER, (y + math.cos(way) * across) * OVER,
                  way + rng.normal(0.0, 0.14), rng.normal(0.0, 0.25), reach * rng.uniform(0.5, 1.2) * OVER,
                  rng.uniform(1.4, 2.4) * OVER,
                  tone + rng.normal(0.0, 0.06), high, color, 0.72)


def pebble(rng, draws, x, y, r, tone, high, color):
    """A stone half sunk: its shade, its lit side, and a cap of snow on the larger ones."""
    seed = rng.integers(1 << 30)
    way = rng.uniform(0.0, math.tau)
    shape = lambda share, dx, dy: outline(np.random.default_rng(seed), x + dx * r, y + dy * r, r * share, way, 1.25, 9,
                                          0.08)
    light, height = draws
    fill(light, shape(1.08, 0.24, 0.3), SNOW * tone * 0.62)
    fill(light, shape(1.0, 0.0, 0.0), color * tone)
    fill(light, shape(0.7, -0.15, -0.18), color * (tone + 0.09))
    if r > 9.0 and rng.random() < 0.7:
        fill(light, outline(rng, x - r * 0.25, y - r * 0.32, r * 0.5, way, 1.5, 11, 0.16, 0.14), SNOW * 0.76)
    fill(height, shape(1.0, 0.0, 0.0), high)
    fill(height, shape(0.6, -0.1, -0.1), min(high + 0.14, 1.0))


def gravel(rng, draws, field, clumps, per, reach, size, tone, high):
    for x, y in places(rng, field, clumps, 0.5):
        for _ in range(rng.integers(*per)):
            r = size[0] + (size[1] - size[0]) * rng.random() ** 2
            pebble(rng, draws, x + rng.normal(0.0, reach), y + rng.normal(0.0, reach * 0.7), r,
                   tone + rng.normal(0.0, 0.05), high + r * 0.006, PEBBLES[rng.integers(len(PEBBLES))])


def snowfield(rng, base, height, marks=0.05):
    """A colour canvas of snow (light `base`, cooler where it is darker) and its height."""
    base = base + marks * (clouds(rng, 28.0) - 0.5) + 0.025 * (clouds(rng, 2.5) - 0.5)
    cool = np.clip((0.62 - base) * 5.0, 0.0, 1.0)[..., None]
    return canvas((SNOW * (1.0 - cool) + BLUE * cool) * base[..., None], height)


def pixels(color, height, melt=1.0):
    """The drawing at the size of the tile; `melt` softens its edges, as snow has few hard ones."""
    color = shrink(color)
    return np.dstack([soft(color[..., k], melt) for k in range(3)]), shrink(height)


def packed(rng):
    """Snow the wind has packed: soft ripples, and here and there a hard tongue of crust standing out of them."""
    wave = drifts(rng, 9, 1.25, 1.6)
    color, height = snowfield(rng, 0.62 + 0.13 * lit(soft(wave, 2.0), 7.0), 0.3 + 0.35 * wave)
    draws = (ImageDraw.Draw(color), ImageDraw.Draw(height))
    for x, y in places(rng, clouds(rng, 110.0), 22, 0.58):
        r = rng.uniform(13.0, 34.0)
        way = rng.normal(-0.32, 0.12)
        seed = rng.integers(1 << 30)
        shape = lambda dx, dy: outline(np.random.default_rng(seed), x + dx, y + dy, r, way, 3.2, 13, 0.08, 0.1)
        fill(draws[0], shape(3.0, 8.0), BLUE * 0.47)
        fill(draws[0], shape(-1.5, -3.0), SNOW * 0.76)
        fill(draws[0], shape(0.0, 0.0), SNOW * (0.66 + rng.normal(0.0, 0.015)))
        fill(draws[1], shape(0.0, 0.0), 0.72)
    tufts(rng, draws, places(rng, clouds(rng, 70.0), 22, 0.66), (5, 10), 19.0, 0.55, 0.75, STRAW)
    return pixels(color, height)


def crusted(rng):
    """Old snow: a crust that has broken down in places to the grass and gravel under it, the rest pocked by thaws."""
    bare = clouds(rng, 60.0) * 0.72 + clouds(rng, 14.0) * 0.28
    color, height = snowfield(rng, 0.51 + 0.07 * clouds(rng, 10.0), 0.2 + 0.1 * clouds(rng, 6.0), 0.08)
    draws = (ImageDraw.Draw(color), ImageDraw.Draw(height))
    gravel(rng, draws, 1.0 - bare, 90, (5, 12), 20.0, (3.5, 12.0), 0.35, 0.25)
    tufts(rng, draws, places(rng, 1.0 - bare, 55, 0.56), (6, 11), 18.0, 0.56, 0.45, STRAW)
    # The crust over it all, but for the worn-through places.
    for x, y in places(rng, bare, 230, 0.48):
        r = rng.uniform(24.0, 64.0)
        way = rng.uniform(0.0, math.tau)
        seed = rng.integers(1 << 30)
        shape = lambda dx, dy: outline(np.random.default_rng(seed), x + dx, y + dy, r, way, 1.3, 13, 0.1, 0.13)
        tone = 0.62 + rng.normal(0.0, 0.01)
        fill(draws[0], shape(3.0, 4.5), BLUE * 0.55)
        fill(draws[0], shape(-1.0, -1.5), SNOW * (tone + 0.035))
        fill(draws[0], shape(0.0, 0.0), SNOW * tone)
        fill(draws[1], shape(0.0, 0.0), 0.66)
    # Shallow cups the sun and the wind have left in it.
    for x, y in places(rng, bare, 45, 0.6):
        r = rng.uniform(7.0, 15.0)
        seed = rng.integers(1 << 30)
        shape = lambda dx, dy: outline(np.random.default_rng(seed), x + dx, y + dy, r, 0.4, 1.35, 11, 0.07)
        fill(draws[0], shape(2.0, 2.5), SNOW * 0.68)
        fill(draws[0], shape(0.0, 0.0), BLUE * 0.57)
        fill(draws[1], shape(0.0, 0.0), 0.55)
    tufts(rng, draws, places(rng, clouds(rng, 30.0), 16, 0.68), (4, 9), 18.0, 0.55, 0.75, STRAW)
    return pixels(color, height, 1.1)


def deep(rng):
    """Deep soft snow: low rounded hummocks and nothing else."""
    mounds = clouds(rng, 34.0) * 0.65 + clouds(rng, 13.0) * 0.35
    light = 0.62 + 0.17 * lit(mounds, 12.0) + 0.08 * (mounds - 0.5)
    color, height = snowfield(rng, light, 0.2 + 0.7 * mounds, 0.03)
    draws = (ImageDraw.Draw(color), ImageDraw.Draw(height))
    tufts(rng, draws, places(rng, 1.0 - mounds, 14, 0.66), (4, 8), 19.0, 0.54, 0.6, STRAW)
    return pixels(color, height)


def ice(rng):
    """Black ice: clouded deeps, long splits that run on by themselves, bubbles held in drifts, and snow the wind has
    left lying across it."""
    cloud = clouds(rng, 50.0) * 0.7 + clouds(rng, 14.0) * 0.3
    color, height = canvas(BLUE * (0.34 + 0.24 * cloud)[..., None], np.full((SIZE, SIZE), 0.3))
    draws = (ImageDraw.Draw(color), ImageDraw.Draw(height))
    for _ in range(12):
        x, y = rng.uniform(0.0, SIZE, 2)
        way = rng.uniform(0.0, math.tau)
        run = [(x, y)]
        for _ in range(rng.integers(9, 22)):
            way += rng.normal(0.0, 0.28)
            x, y = x + math.cos(way) * 22.0, y + math.sin(way) * 22.0
            run.append((x, y))
        for k in range(len(run) - 1):
            wide = 2.6 * math.sin(math.pi * (k + 0.7) / len(run))
            side = (-wide * math.sin(way), wide * math.cos(way))
            quad = [run[k], run[k + 1], (run[k + 1][0] + side[0], run[k + 1][1] + side[1]),
                    (run[k][0] + side[0], run[k][1] + side[1])]
            fill(draws[0], quad, BLUE * 0.25, 4.0, 5.0)
            fill(draws[0], quad, SNOW * 0.66)
    for x, y in places(rng, cloud, 26, 0.55):
        for _ in range(rng.integers(5, 16)):
            bx, by, r = x + rng.normal(0.0, 16.0), y + rng.normal(0.0, 16.0), rng.uniform(1.4, 4.0)
            fill(draws[0], outline(rng, bx, by, r, 0.0, 1.0, 8, 0.05), BLUE * rng.uniform(0.6, 0.76))
    light, height = pixels(color, height, 0.8)
    blown = np.clip((drifts(rng, 6, 1.25, 2.4) * (0.5 + clouds(rng, 20.0)) - 0.42) * 2.4, 0.0, 1.0)
    light = light * (1.0 - blown[..., None]) + SNOW * 0.8 * blown[..., None]
    return light, np.clip(height + 0.5 * blown, 0.0, 1.0)


def shingle(rng):
    """Frozen gravel: rounded stones in drifts, snow lodged between them."""
    wave = drifts(rng, 8, 1.25, 2.0)
    color, height = snowfield(rng, 0.57 + 0.08 * lit(wave, 5.0), 0.25 + 0.15 * wave, 0.08)
    draws = (ImageDraw.Draw(color), ImageDraw.Draw(height))
    field = clouds(rng, 55.0)
    gravel(rng, draws, field, 150, (6, 15), 26.0, (3.5, 17.0), 0.38, 0.45)
    gravel(rng, draws, clouds(rng, 20.0), 70, (2, 6), 16.0, (2.5, 7.0), 0.4, 0.4)
    return pixels(color, height, 0.8)


def trodden(rng):
    """Snow trodden into gravel: trampled hollows, the stones showing dark in some of them."""
    mounds = clouds(rng, 16.0)
    color, height = snowfield(rng, 0.57 + 0.11 * lit(mounds, 8.0), 0.3 + 0.25 * mounds, 0.09)
    draws = (ImageDraw.Draw(color), ImageDraw.Draw(height))
    for x, y in places(rng, clouds(rng, 60.0), 70, 0.5):
        r = rng.uniform(16.0, 36.0)
        seed = rng.integers(1 << 30)
        way = rng.uniform(0.0, math.tau)
        shape = lambda dx, dy: outline(np.random.default_rng(seed), x + dx, y + dy, r, way, 1.35, 13, 0.1, 0.12)
        fill(draws[0], shape(3.0, 4.0), SNOW * 0.72)
        fill(draws[0], shape(0.0, 0.0), BLUE * (0.51 + rng.normal(0.0, 0.015)))
        fill(draws[1], shape(0.0, 0.0), 0.25)
    gravel(rng, draws, clouds(rng, 40.0), 60, (3, 9), 18.0, (2.5, 9.0), 0.36, 0.35)
    return pixels(color, height)


def tone_of(color, height, broad, fine):
    light = color.mean(axis=2) * (0.86 + 0.28 * np.clip(soft(height, 4.0), 0.0, 1.0))
    return drawn_tones(light, broad, fine, 14.0)


def flat_set(name, color, height, mean, roughness, broad, fine, depth, hues=1.0):
    """A set of the ground: its hues those of the drawing (`hues` times as strong), `mean` its linear colour."""
    own = np.clip(color, 0.05, 1.0) ** 2.2
    own = np.clip(own.mean(axis=2, keepdims=True) * (1.0 - hues) + own * hues, 0.002, 1.0)
    mean = np.asarray(mean)
    tone = tone_of(color, height, broad, fine)
    albedo = np.clip(painted(own, tone, mean.mean()) * (mean / mean.mean()) ** (1.0 / 2.2), 0.0, 1.0)
    save(f"{TEXTURES}/{name}", albedo, height, relief(soft(height, 1.4), depth),
         0.75 + 0.25 * np.clip(height * 1.5, 0.0, 1.0), roughness)
    print(f"{name}: spread {tone.std():.3f}")


def main():
    color, height = packed(np.random.default_rng(9101))
    flat_set("grass", color, height, (0.5, 0.55, 0.69), 0.86, 1.4, 1.5, 2.8)
    color, height = crusted(np.random.default_rng(9201))
    flat_set("straw", color, height, (0.55, 0.59, 0.72), 0.82, 1.25, 1.35, 2.2)
    color, height = deep(np.random.default_rng(9301))
    flat_set("moss", color, height, (0.53, 0.59, 0.75), 0.9, 1.1, 1.1, 1.8)
    color, height = ice(np.random.default_rng(9401))
    flat_set("mud", color, height, (0.01, 0.019, 0.047), 0.2, 1.4, 1.5, 0.6)
    color, height = shingle(np.random.default_rng(9501))
    flat_set("sand", color, height, (0.24, 0.29, 0.4), 0.8, 1.15, 1.25, 2.6)
    color, height = trodden(np.random.default_rng(9601))
    flat_set("ash", color, height, (0.23, 0.28, 0.43), 0.82, 1.1, 1.2, 2.2)
    flags()
    courses()
    slate()


def flags():
    """The ancients' flags: their own courses laid flat and large, frost in the joints and drifted over them."""
    rng = np.random.default_rng(9701)
    drawn, height, _ = stone("ancient", 2.2, 0.2, (0.95, 0.99, 1.08), 0.35, RIME, 6.0, seed=9702)
    frost = np.clip((clouds(rng, 45.0) * 0.75 + clouds(rng, 8.0) * 0.25 - 0.52) * 2.8, 0.0, 0.85)
    joint = np.clip((0.4 - soft(height, 2.5)) * 5.0, 0.0, 1.0)
    over = np.maximum(frost, joint)[..., None]
    linear = drawn ** 2.2
    linear = linear + (np.array(RIME) * (0.7 + 0.1 * clouds(rng, 3.0))[..., None] - linear) * over
    # Where the stone is bare it stands out of the ground that meets it.
    alpha = np.clip(0.62 + 0.35 * height - 0.3 * over[..., 0], 0.0, 1.0)
    save(f"{TEXTURES}/relic", np.clip(linear, 0.0, 1.0) ** (1.0 / 2.2), alpha,
         relief(soft(height * (1.0 - frost), 1.2), 3.0), 0.6 + 0.4 * np.clip(height * 1.6, 0.0, 1.0), 0.88)


def rimed(name, strength, mean, hue, share, depth, seed, lodged=1.0):
    """A stone with rime lodged along what lies deep in it."""
    rng = np.random.default_rng(seed)
    drawn, height, normal = stone(name, strength, mean, hue, share, RIME, depth, seed=seed + 1)
    deep_in = np.clip((0.4 - soft(height, 2.5)) * 5.0, 0.0, 1.0) * np.clip(clouds(rng, 25.0) * 1.7 - 0.25, 0.0, 1.0) * lodged
    linear = drawn ** 2.2
    linear = linear + (np.array(RIME) * 0.55 * (0.85 + 0.3 * clouds(rng, 2.0))[..., None] - linear) * deep_in[..., None]
    return np.clip(linear * mean / linear.mean(), 0.0, 1.0) ** (1.0 / 2.2), height, normal


def courses():
    drawn, height, normal = rimed("ancient", 2.2, 0.145, (0.97, 1.0, 1.06), 0.45, 8.0, 9801)
    # The alpha of the ancients' stone is the glow of an engraving, and there is none.
    save(f"{TEXTURES}/hull", drawn, np.zeros_like(height), normal, 0.55 + 0.45 * np.clip(height * 1.6, 0.0, 1.0), 0.9)


def slate():
    drawn, height, normal = rimed("fieldstone", 1.8, 0.085, (0.93, 0.99, 1.1), 0.24, 6.0, 9901, 0.6)
    save(f"{TEXTURES}/rock", drawn, height, normal, 0.55 + 0.45 * np.clip(height * 1.6, 0.0, 1.0), 0.86)


if __name__ == "__main__":
    main()
