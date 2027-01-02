"""The rock, the floor and the stone of the Hollow. Drawn by code: `cave/stone.png` and `cave/stone_normal.png`, rock in
rounded masses and beds that overhang one another; `textures/floor_albedo.png` and `textures/floor_normal.png`, what
lies on the floor: stone dust, drifts of broken stone and thin pale growth. From the picture of the Barren Fields
(tools/textures/barren_fields, made on fal.ai): `textures/hull`, the ancients' courses under the dust of the cave.

    uv run --with pillow --with numpy python tools/textures/hollow.py

The cave's shader (mods/core/hollow_cave.gdshader) reads them: of stone.png, R is the broad mottle, G the fine grain, B
the shade under a ledge and A the height; of the floor, the colour round its mean.
"""

import math

import numpy as np
from PIL import Image, ImageDraw

from kit import OVER, SIZE, around, canvas, clouds, ink, relief, save, shrink, soft, stone

CAVE = "mods/core/level/hollow/cave"
TEXTURES = "mods/core/level/hollow/textures"

# sRGB, all of these
DUST = np.array((0.5, 0.49, 0.48))
RUBBLE = [(0.48, 0.48, 0.5), (0.54, 0.52, 0.5), (0.43, 0.44, 0.47), (0.57, 0.56, 0.55)]
GROWTH = [(0.66, 0.74, 0.62), (0.74, 0.79, 0.72), (0.6, 0.68, 0.64), (0.78, 0.76, 0.66)]


def unit(a):
    return (a - a.min()) / (a.max() - a.min())


def domes(rng, count, small, large):
    """Rounded lumps of rock one against another: the highest of all that lie on a point."""
    out = np.zeros((SIZE, SIZE))
    for _ in range(count):
        r = int(rng.uniform(small, large))
        cx, cy = rng.integers(SIZE), rng.integers(SIZE)
        squash = rng.uniform(1.2, 2.2)
        dy, dx = np.mgrid[-r:r + 1, -r:r + 1]
        here = np.sqrt(np.clip(1.0 - (dx ** 2 + (dy * squash) ** 2) / r ** 2, 0.0, 1.0)) * r / large
        at = np.ix_((cy + dy[:, 0]) % SIZE, (cx + dx[0]) % SIZE)
        out[at] = np.maximum(out[at], here)
    return out


def rock():
    """Rock as it was laid down and worn: heavy masses, rounded lumps, and beds that stand out over the one below, with
    shade under them. No net of cracks."""
    rng = np.random.default_rng(9101)
    big = clouds(rng, 55.0)
    warp = 1.2 * clouds(rng, 95.0) + 0.24 * clouds(rng, 34.0) + 0.04 * clouds(rng, 8.0)
    down = np.arange(SIZE)[:, None] / SIZE
    step = (down * 4.0 + warp) % 1.0
    # A bed swells downward and breaks off short.
    ledge = step ** 0.7 * np.clip((1.0 - step) / 0.09, 0.0, 1.0)
    here = np.clip((clouds(rng, 48.0) - 0.28) * 2.2, 0.0, 1.0)
    lumps = soft(domes(rng, 110, 45.0, 140.0), 6.0)
    height = unit(0.5 * big + 0.24 * soft(ledge, 2.0) * here + 0.24 * lumps + 0.025 * clouds(rng, 5.0) + 0.01 * clouds(rng, 1.5))
    under = np.clip((step - 0.74) / 0.2, 0.0, 1.0) * np.clip((1.0 - step) / 0.06, 0.0, 1.0)
    # Broad and faint: a thin dark line would read as a crack.
    shade = soft(under, 11.0) * here * (0.35 + 0.65 * clouds(rng, 30.0))
    mottle = clouds(rng, 85.0)
    grain = 0.5 + 0.4 * (clouds(rng, 7.0) - 0.5)
    picture(f"{CAVE}/stone.png", np.dstack([mottle, grain, np.clip(shade * 0.7, 0.0, 1.0), height]), SIZE // 2)
    picture(f"{CAVE}/stone_normal.png", relief(soft(height, 3.0), 12.0), SIZE // 2)


def picture(out, data, side):
    image = Image.fromarray((np.clip(data, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8))
    if side != SIZE:
        image = image.resize((side, side), Image.LANCZOS)
    image.save(out, optimize=True)


class Floor:
    """The colour and the height of the floor, drawn larger than the tile; what crosses an edge comes in at the other."""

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


def where(rng, mask, times=8):
    for _ in range(times):
        x, y = rng.uniform(0, SIZE, 2)
        if rng.uniform() < mask[int(y), int(x)]:
            break
    return x * OVER, y * OVER


def shard(floor, rng, x, y, size, tone, color, high):
    """A broken stone: an angular body, its shade on the dust, and the one face of it that catches what light there is."""
    way = rng.uniform(0.0, math.tau)
    corners = rng.integers(5, 8)
    turns = way + (np.arange(corners) + rng.uniform(-0.28, 0.28, corners)) * math.tau / corners
    reach = size * OVER * rng.uniform(0.65, 1.15, corners)
    flat = rng.uniform(0.6, 0.9)
    body = [(x + math.cos(a) * r, y + math.sin(a) * r * flat) for a, r in zip(turns, reach)]
    floor.shape([(px + size * 0.3 * OVER, py + size * 0.38 * OVER) for px, py in body], 0.55, color)
    floor.shape(body, tone, color, high)
    ridge = (x - size * 0.16 * OVER, y - size * 0.2 * OVER)
    first = int(rng.integers(corners))
    floor.shape([ridge, body[first], body[(first + 1) % corners], body[(first + 2) % corners]], tone * 1.16, color)
    floor.shape([ridge, body[(first + 3) % corners], body[(first + 4) % corners]], tone * 0.84, color)


def threads(floor, rng, x, y, reach, tone, color, depth=0):
    """Pale threads that creep over the dust from one root and fork."""
    way = rng.uniform(0.0, math.tau)
    points = [(x, y)]
    for i in range(9):
        way += rng.normal(0.0, 0.34)
        x += math.cos(way) * reach * OVER / 9
        y += math.sin(way) * reach * OVER / 9
        points.append((x, y))
        if depth < 2 and rng.uniform() < 0.17:
            threads(floor, rng, x, y, reach * 0.55, tone * 0.96, color, depth + 1)
    for i in range(9):
        floor.line(points[i:i + 2], tone, color, max((3.6 - depth) * (1.0 - i / 12.0), 1.0) * OVER, 0.4)


def rosette(floor, rng, x, y, size, color):
    """A flat crust of growth, ragged at the rim and paler there."""
    for part, tone in ((1.0, 1.05), (0.72, 0.86), (0.34, 0.74)):
        ring = []
        for i in range(17):
            a = math.tau * i / 17
            r = size * OVER * part * (1.0 + rng.normal(0.0, 0.2))
            ring.append((x + math.cos(a) * r, y + math.sin(a) * r * 0.86))
        floor.shape(ring, tone, color, 0.36)


def cap(floor, rng, x, y, size, color):
    r = size * OVER
    ring = [(x + math.cos(a) * r, y + math.sin(a) * r * 0.9) for a in np.linspace(0.0, math.tau, 10, endpoint=False)]
    floor.shape([(px + r * 0.5, py + r * 0.7) for px, py in ring], 0.6, DUST)
    floor.shape(ring, 1.0, color, 0.55)
    floor.shape([(x + (px - x) * 0.55 - r * 0.15, y + (py - y) * 0.55 - r * 0.2) for px, py in ring], 1.16, color)


def floor():
    rng = np.random.default_rng(9202)
    light = 0.96 + 0.26 * (clouds(rng, 50.0) - 0.5) + 0.14 * (clouds(rng, 13.0) - 0.5) + 0.07 * (clouds(rng, 2.5) - 0.5)
    ground = Floor(DUST * light[..., None], 0.22 + 0.16 * clouds(rng, 24.0) + 0.04 * clouds(rng, 3.0))
    drifts = np.clip((clouds(rng, 50.0) - 0.5) * 3.4, 0.0, 1.0)
    # Gravel everywhere a little, thick in the drifts; the larger stones lie in the drifts alone.
    for count, sizes, high, mask in ((700, (3.0, 7.0), 0.4, 0.12 + drifts), (180, (8.0, 15.0), 0.55, drifts),
                                     (36, (16.0, 30.0), 0.72, drifts)):
        for _ in range(count):
            x, y = where(rng, mask)
            shard(ground, rng, x, y, rng.uniform(*sizes), rng.uniform(0.86, 1.1), np.array(RUBBLE[rng.integers(4)]), high)
    damp = np.clip((clouds(rng, 60.0) - 0.48) * 3.0, 0.0, 1.0) * (1.0 - 0.6 * drifts)
    bare, flat = shrink(ground.color), shrink(ground.height)
    for _ in range(12):
        x, y = where(rng, damp, 14)
        color = np.array(GROWTH[rng.integers(4)])
        for _ in range(rng.integers(3, 7)):
            rosette(ground, rng, x + rng.normal(0.0, 46.0), y + rng.normal(0.0, 46.0), rng.uniform(7.0, 19.0), color)
    for _ in range(10):
        x, y = where(rng, damp, 14)
        color = np.array(GROWTH[rng.integers(4)])
        for _ in range(rng.integers(4, 11)):
            cap(ground, rng, x + rng.normal(0.0, 34.0), y + rng.normal(0.0, 34.0), rng.uniform(3.5, 7.5), color)
    # The crusts and buttons lie faint and soft: sharp and bright they look like litter.
    grown, raised = shrink(ground.color) - bare, shrink(ground.height) - flat
    for _ in range(42):
        x, y = where(rng, damp, 10)
        threads(ground, rng, x, y, rng.uniform(44.0, 110.0), rng.uniform(0.9, 1.08), np.array(GROWTH[rng.integers(4)]))
    color, height = shrink(ground.color), shrink(ground.height)
    color += np.dstack([0.6 * soft(grown[..., i], 2.5) - grown[..., i] for i in range(3)])
    height += 0.5 * soft(raised, 2.5) - raised
    picture(f"{TEXTURES}/floor_albedo.png", np.dstack([color, height]), SIZE)
    picture(f"{TEXTURES}/floor_normal.png", relief(soft(height, 1.4), 2.6), SIZE)


def masonry():
    # Soft joints and blocks of nearly one tone: by lamplight a hard drawing would stand out as a grid.
    drawn, height, normal = stone("ancient", 1.6, 0.064, (0.97, 0.99, 1.03), 0.55, (0.11, 0.105, 0.098), 6.0, 9303)
    # The alpha of the ancients' stone is the glow of an engraving, and there is none.
    save(f"{TEXTURES}/hull", drawn, np.zeros_like(height), normal, 0.55 + 0.45 * np.clip(height * 1.6, 0.0, 1.0), 0.9)


def main():
    rock()
    floor()
    masonry()


if __name__ == "__main__":
    main()
