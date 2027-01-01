"""The ground and the stone of the Ashen Coast, the bed of a dead sea under ash. Drawn by code: `grass`, rippled silt
with drifts of shell grit, strands of dry weed and chips of driftwood; `straw`, a thin crust of salt with the lines the
water left; `moss`, the wrack, mats of dry weed; `mud`, wet silt with films of water; `sand`, black shingle. From the
pictures of the Barren Fields (tools/textures/barren_fields, made on fal.ai): `hull`, the ancients' courses with ash and
salt in the joints, and `rock`, wet slate. Crater ash takes the wet silt.

    uv run --with pillow --with numpy python tools/textures/ashen_coast.py
"""

import math

import numpy as np
from PIL import ImageDraw

from kit import OVER, SIZE, around, canvas, clouds, fit_tones, ink, painted, relief, save, shrink, soft, stone

TEXTURES = "mods/core/level/ashen_coast/textures"

# sRGB, all of these
SILT = np.array((0.44, 0.455, 0.49))
SHELL = np.array((0.74, 0.70, 0.64))
WEED = [(0.25, 0.235, 0.20), (0.29, 0.26, 0.215), (0.22, 0.225, 0.205), (0.40, 0.375, 0.32), (0.50, 0.47, 0.41)]
WOOD = [(0.62, 0.59, 0.55), (0.52, 0.49, 0.45), (0.68, 0.66, 0.63), (0.40, 0.375, 0.34)]
SALT = np.array((0.78, 0.77, 0.76))
SALT_LOW = np.array((0.6, 0.6, 0.61))


class Floor:
    """A picture and a height to draw on, larger than the tile; whatever crosses an edge comes in at the other."""

    def __init__(self, color, height):
        self.color, self.height = canvas(color, height)
        self.light = ImageDraw.Draw(self.color)
        self.deep = ImageDraw.Draw(self.height)

    def shape(self, points, tone, color, high=None):
        for ox, oy in around(points):
            at = [(x + ox, y + oy) for x, y in points]
            self.light.polygon(at, fill=ink(tone, color))
            if high is not None:
                self.deep.polygon(at, fill=int(255 * min(max(high, 0.0), 1.0)))

    def line(self, points, tone, color, wide, high=None):
        for ox, oy in around(points):
            at = [(x + ox, y + oy) for x, y in points]
            self.light.line(at, fill=ink(tone, color), width=int(wide), joint="curve")
            if high is not None:
                self.deep.line(at, fill=int(255 * min(max(high, 0.0), 1.0)), width=int(wide), joint="curve")

    def done(self):
        return shrink(self.color), shrink(self.height)


def where(rng, mask, times=8):
    """A point of the tile, likelier where `mask` is high."""
    for _ in range(times):
        x, y = rng.uniform(0, SIZE, 2)
        if rng.uniform() < mask[int(y), int(x)]:
            break
    return x * OVER, y * OVER


def lump(rng, x, y, long, wide, way, corners=11, rough=0.18):
    """An uneven oval."""
    out = []
    ca, sa = math.cos(way), math.sin(way)
    for i in range(corners):
        a = math.tau * i / corners
        r = 1.0 + rng.normal(0.0, rough)
        px, py = math.cos(a) * long * r, math.sin(a) * wide * r
        out.append((x + px * ca - py * sa, y + px * sa + py * ca))
    return out


def pebble(floor, rng, x, y, size, tone, color, high):
    """A stone ground round: its shade on the ground beside it, its body, and the light on its upper left."""
    way = rng.uniform(0.0, math.tau)
    long, wide = size * OVER, size * rng.uniform(0.55, 0.85) * OVER
    body = lump(rng, x, y, long, wide, way, 12, 0.1)
    floor.shape([(px + size * 0.3 * OVER, py + size * 0.42 * OVER) for px, py in body], 0.5, color * 0.6, high * 0.4)
    floor.shape(body, tone, color, high)
    floor.shape([(x + (px - x) * 0.7 - size * 0.18 * OVER, y + (py - y) * 0.7 - size * 0.2 * OVER) for px, py in body],
                tone * 1.1, color)
    floor.shape([(x + (px - x) * 0.34 - size * 0.3 * OVER, y + (py - y) * 0.34 - size * 0.34 * OVER) for px, py in body],
                tone * 1.18, color)


def strand(floor, rng, x, y, way, long, wide, tone, color, high, curl=0.13):
    """One strand of dry weed lying flat: a narrow ribbon that wanders and thins to both ends, with short side leaves."""
    steps = 16
    turn = rng.normal(0.0, curl * 0.5)
    points = [(x, y)]
    for _ in range(steps):
        turn = turn * 0.7 + rng.normal(0.0, curl)
        way += turn
        x += math.cos(way) * long * OVER / steps
        y += math.sin(way) * long * OVER / steps
        points.append((x, y))
    for i in range(steps):
        t = (i + 0.5) / steps
        broad = max(wide * math.sin(math.pi * (0.06 + 0.88 * t)) * OVER, OVER)
        floor.line(points[i:i + 2], tone + 0.05 * math.sin(i * 1.7), color, broad, high)
        if rng.uniform() < 0.3:
            px, py = points[i]
            side = way + rng.choice((-1.0, 1.0)) * rng.uniform(0.3, 0.8)
            leaf = rng.uniform(9.0, 22.0) * OVER
            floor.shape(lump(rng, px + math.cos(side) * leaf * 0.6, py + math.sin(side) * leaf * 0.6, leaf * 0.65,
                             leaf * 0.13, side, 8, 0.15), tone * rng.uniform(0.9, 1.15), color, high)


def chip(floor, rng, x, y, long, wide, way, tone, color, high):
    """A splinter of driftwood lying flat: a long uneven shard, its shade, and the split along its grain."""
    ca, sa = math.cos(way), math.sin(way)
    long, wide = long * OVER, wide * OVER

    def at(u, v):
        return x + u * long * ca - v * wide * sa, y + u * long * sa + v * wide * ca

    outline = [at(-0.5, rng.uniform(-0.3, 0.1)), at(-0.25, -0.5 * rng.uniform(0.8, 1.2)), at(0.2, -0.45 * rng.uniform(0.6, 1.1)),
               at(0.5, rng.uniform(-0.2, 0.2)), at(0.28, 0.5 * rng.uniform(0.6, 1.1)), at(-0.3, 0.45 * rng.uniform(0.8, 1.2))]
    floor.shape([(px + 3 * OVER, py + 4 * OVER) for px, py in outline], 0.6, color * 0.55)
    floor.shape(outline, tone, color, high)
    floor.shape([outline[0], outline[1], outline[2], at(0.5, 0.0), at(0.0, -0.05)], tone * 1.17, color, high)
    floor.line([at(-0.42, 0.05), at(-0.05, rng.uniform(-0.1, 0.15)), at(0.34, rng.uniform(-0.05, 0.2))], tone * 0.66, color, 2 * OVER)


def shells(floor, rng, mask, count, size, tone):
    """Broken shell: pale flat flakes, most of them in drifts."""
    for _ in range(count):
        x, y = where(rng, mask)
        s = size * rng.uniform(0.5, 1.5) * OVER
        way = rng.uniform(0.0, math.tau)
        body = lump(rng, x, y, s, s * rng.uniform(0.35, 0.7), way, 7, 0.22)
        color = SHELL * rng.uniform(0.9, 1.08)
        floor.shape([(px + 2 * OVER, py + 3 * OVER) for px, py in body], 0.62, SILT)
        floor.shape(body, tone + rng.normal(0.0, 0.07), color, 0.5)


def weed_color(rng, pale=0.0):
    return np.array(WEED[rng.integers(3, 5) if rng.uniform() < pale else rng.integers(3)])


def silt_base(rng, ripple):
    """The bed of the sea: broad soft stains, and in places the ripples the last water left, far apart and broken."""
    v = np.arange(SIZE)[:, None] / SIZE
    u = np.arange(SIZE)[None, :] / SIZE
    warp = 1.1 * clouds(rng, 90.0) + 0.35 * clouds(rng, 30.0)
    phase = math.tau * (6.0 * v + 1.0 * u + warp)
    wave = np.sin(phase) + 0.35 * np.sin(2.0 * phase + 0.9)
    here = np.clip((clouds(rng, 75.0) - 0.25) * 2.4, 0.0, 1.0)
    wave = wave * here * ripple
    light = 0.9 + 0.2 * (clouds(rng, 55.0) - 0.5) + 0.12 * (clouds(rng, 14.0) - 0.5) + 0.05 * (clouds(rng, 2.5) - 0.5)
    return light + 0.11 * wave, 0.34 + 0.15 * wave + 0.1 * (clouds(rng, 30.0) - 0.5)


def draw_silt():
    rng = np.random.default_rng(8101)
    light, height = silt_base(rng, 1.0)
    floor = Floor(SILT * light[..., None], height)
    drifts = np.clip((clouds(rng, 55.0) - 0.48) * 3.2, 0.0, 1.0)
    shells(floor, rng, 0.06 + drifts, 420, 5.0, 0.86)
    for _ in range(150):
        x, y = where(rng, drifts)
        pebble(floor, rng, x, y, rng.uniform(3.5, 9.0), rng.uniform(0.6, 0.85), SILT, 0.5)
    # Weed lies in loose tangles, each swept one way.
    for _ in range(8):
        x, y = rng.uniform(0, SIZE * OVER, 2)
        way = rng.uniform(0.0, math.tau)
        for _ in range(rng.integers(6, 13)):
            strand(floor, rng, x + rng.normal(0.0, 70.0), y + rng.normal(0.0, 70.0), way + rng.normal(0.0, 0.4),
                   rng.uniform(80.0, 200.0), rng.uniform(3.0, 6.0), rng.uniform(0.58, 0.82), weed_color(rng, 0.15), 0.44)
    for _ in range(26):
        x, y = rng.uniform(0, SIZE * OVER, 2)
        way = rng.uniform(0.0, math.tau)
        for _ in range(rng.integers(1, 4)):
            chip(floor, rng, x + rng.normal(0.0, 70.0), y + rng.normal(0.0, 70.0), rng.uniform(26.0, 80.0),
                 rng.uniform(7.0, 15.0), way + rng.normal(0.0, 0.5), rng.uniform(0.8, 1.05), np.array(WOOD[rng.integers(4)]), 0.52)
    return floor.done()


def draw_salt():
    rng = np.random.default_rng(8202)
    light, height = silt_base(rng, 0.45)
    ground = SILT * light[..., None]
    # Where the crust lies: soft ragged patches, with the silt showing between them.
    field = clouds(rng, 60.0) * 0.72 + clouds(rng, 17.0) * 0.22 + clouds(rng, 4.0) * 0.06
    crust = np.clip((field - 0.43) * 13.0, 0.0, 1.0)
    rim = np.clip(1.0 - np.abs(field - 0.445) * 38.0, 0.0, 1.0) * (0.45 + 0.55 * clouds(rng, 7.0))
    body = SALT_LOW + (SALT - SALT_LOW) * np.clip(0.25 + 0.9 * (clouds(rng, 22.0) - 0.3), 0.0, 1.0)[..., None]
    body = body * (1.0 + 0.1 * (clouds(rng, 2.5) - 0.5))[..., None]
    color = ground * (1.0 - crust[..., None] * 0.92) + body * crust[..., None] * 0.92
    color = color * (1.0 - rim[..., None] * 0.65) + SALT * 1.06 * rim[..., None] * 0.65
    # The lines the water left as it drew off, one behind another.
    shore = clouds(rng, 85.0) * 9.0 + clouds(rng, 22.0) * 1.1
    step = np.abs(shore - np.floor(shore) - 0.5)
    line = np.clip((0.075 - step) * 22.0, 0.0, 1.0) * np.clip((clouds(rng, 45.0) - 0.4) * 2.5, 0.0, 1.0)
    color = color * (1.0 - line[..., None] * 0.55) + SALT * line[..., None] * 0.55
    floor = Floor(color, height + 0.18 * crust + 0.16 * rim + 0.07 * line)
    shells(floor, rng, 0.1 + 0.9 * (1.0 - crust), 150, 4.5, 0.84)
    for _ in range(70):
        x, y = rng.uniform(0, SIZE * OVER, 2)
        pebble(floor, rng, x, y, rng.uniform(4.0, 11.0), rng.uniform(0.9, 1.1), SILT, 0.6)
    return floor.done()


def draw_wrack():
    rng = np.random.default_rng(8303)
    light, height = silt_base(rng, 0.4)
    mats = np.clip((clouds(rng, 55.0) * 0.8 + clouds(rng, 15.0) * 0.2 - 0.36) * 4.0, 0.0, 1.0)
    floor = Floor(SILT * (light * (1.0 - 0.2 * mats))[..., None], height)
    lie = clouds(rng, 120.0) * math.tau * 1.3
    for k, count in enumerate((520, 380, 240, 110)):
        depth = k / 3.0
        for _ in range(count):
            x, y = where(rng, mats)
            way = lie[int(y / OVER) % SIZE, int(x / OVER) % SIZE] + rng.normal(0.0, 0.7)
            strand(floor, rng, x, y, way, rng.uniform(60.0, 160.0), rng.uniform(3.0, 6.0),
                   0.5 + 0.34 * depth + rng.normal(0.0, 0.07), weed_color(rng, 0.04 + 0.16 * depth), 0.38 + 0.2 * depth)
    shells(floor, rng, 1.0 - mats, 140, 4.5, 0.84)
    for _ in range(14):
        x, y = rng.uniform(0, SIZE * OVER, 2)
        chip(floor, rng, x, y, rng.uniform(40.0, 100.0), rng.uniform(8.0, 16.0), rng.uniform(0.0, math.tau),
             rng.uniform(0.75, 1.0), np.array(WOOD[rng.integers(4)]), 0.65)
    return floor.done()


def draw_wet():
    rng = np.random.default_rng(8404)
    low = clouds(rng, 65.0) * 0.72 + clouds(rng, 20.0) * 0.23 + clouds(rng, 6.0) * 0.05
    water = np.clip((0.47 - low) * 14.0, 0.0, 1.0)
    rim = np.clip(1.0 - np.abs(low - 0.475) * 45.0, 0.0, 1.0) * (0.3 + 0.7 * clouds(rng, 12.0))
    # Thin runnels the water took as it left.
    field = clouds(rng, 38.0)
    runnel = np.clip(1.0 - np.abs(field - 0.5) * 16.0, 0.0, 1.0) * np.clip((clouds(rng, 70.0) - 0.45) * 2.6, 0.0, 1.0)
    silt = 1.0 + 0.24 * (clouds(rng, 24.0) - 0.5) + 0.1 * (clouds(rng, 5.0) - 0.5) + 0.06 * (clouds(rng, 1.8) - 0.5)
    sheen = 0.64 + 0.14 * (clouds(rng, 40.0) - 0.5)
    light = (silt * (1.0 - water) + sheen * water) * (1.0 - 0.22 * runnel * (1.0 - water)) + 0.36 * rim
    height = (0.42 + 0.3 * (low - 0.47) + 0.12 * (clouds(rng, 5.0) - 0.5)) * (1.0 - water) + 0.24 * water - 0.07 * runnel
    floor = Floor(SILT * light[..., None], height)
    dry = 1.0 - water
    for _ in range(120):
        x, y = where(rng, dry)
        pebble(floor, rng, x, y, rng.uniform(5.0, 16.0) if rng.uniform() < 0.9 else rng.uniform(18.0, 28.0),
               rng.uniform(0.75, 1.05), SILT, 0.7)
    for _ in range(34):
        x, y = where(rng, dry)
        strand(floor, rng, x, y, rng.uniform(0.0, math.tau), rng.uniform(50.0, 120.0), rng.uniform(3.5, 6.0),
               rng.uniform(0.62, 0.85), weed_color(rng), 0.46)
    shells(floor, rng, dry, 110, 4.0, 0.8)
    return floor.done()


def draw_shingle():
    rng = np.random.default_rng(8505)
    sand = 0.78 + 0.14 * (clouds(rng, 20.0) - 0.5) + 0.12 * (clouds(rng, 3.0) - 0.5)
    floor = Floor(SILT * sand[..., None], 0.2 + 0.1 * clouds(rng, 9.0))
    thick = np.clip((clouds(rng, 55.0) - 0.3) * 2.4, 0.05, 1.0)
    # Small stones first, the larger on them; bare sand shows where they are few.
    for count, sizes, high in ((1500, (7.0, 13.0), 0.34), (520, (12.0, 22.0), 0.44), (170, (20.0, 34.0), 0.54),
                               (36, (32.0, 52.0), 0.64)):
        for _ in range(count):
            x, y = where(rng, thick)
            tone = rng.uniform(0.72, 1.06) if rng.uniform() > 0.08 else rng.uniform(1.18, 1.34)
            pebble(floor, rng, x, y, rng.uniform(*sizes), tone, SILT, high)
    shells(floor, rng, 1.0 - thick, 120, 4.5, 0.9)
    return floor.done()


def light_of(color, height, deep):
    """The light of a drawn floor: its colours, and what lies low a little darker."""
    return color.mean(axis=2) * (1.0 - deep + 2.0 * deep * np.clip(soft(height, 5.0), 0.0, 1.0))


def floors(name, color, height, broad, fine, deep, mean, bumps, round_off=1.2):
    light = light_of(color, height, deep)
    calm = soft(light, 6.0)
    tone = fit_tones(1.0 + broad * (calm / calm.mean() - 1.0) + fine * (light - calm) / calm.mean())
    save(f"{TEXTURES}/{name}", painted(np.clip(color, 0.08, 1.0) ** 2.2, tone, mean), height,
         relief(soft(height, round_off), bumps), 0.6 + 0.4 * np.clip(height * 1.6, 0.0, 1.0), 0.9)
    print(f"{name}: spread {tone.std():.3f}")


def main():
    # name, drawing, how strong its broad and its fine light are, how dark what lies low, its mean (linear), its relief.
    # The means of the wet silt, the shingle and the rock are the ground's colour there.
    floors("grass", *draw_silt(), 1.1, 0.95, 0.1, 0.17, 1.4)
    floors("straw", *draw_salt(), 1.25, 1.1, 0.06, 0.22, 1.1)
    floors("moss", *draw_wrack(), 1.0, 1.1, 0.14, 0.14, 1.1)
    floors("mud", *draw_wet(), 1.15, 1.0, 0.08, 0.032, 1.3)
    floors("sand", *draw_shingle(), 0.9, 0.85, 0.12, 0.056, 1.6, 3.5)
    # Low in the dusk, with soft joints and blocks of nearly one tone: pale and hard it reads as a drawn grid.
    drawn, height, normal = stone("ancient", 1.5, 0.077, (0.97, 0.99, 1.04), 0.6, (0.5, 0.49, 0.48), 6.0, 8606)
    # The alpha of the ancients' stone is the glow of an engraving, and there is none.
    save(f"{TEXTURES}/hull", drawn, np.zeros_like(height), normal, 0.7 + 0.3 * np.clip(height * 1.6, 0.0, 1.0), 0.9)
    drawn, height, normal = stone("fieldstone", 2.1, 0.06, (0.9, 0.97, 1.12), 0.5, (0.2, 0.205, 0.215), 7.0, 8707)
    save(f"{TEXTURES}/rock", drawn, height, normal, 0.55 + 0.45 * np.clip(height * 1.6, 0.0, 1.0), 0.6)


if __name__ == "__main__":
    main()
