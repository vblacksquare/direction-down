"""The ground and the stone of the Storm Roost. Drawn by code: `grass`, wet stone plates with lichen and short grass
combed by the wind, `straw`, the litter of the nests (twigs and down), `moss`, black wet cushions, `mud`, wet grit with
films of water, and `sand`, the broken stone, shell and bone under the nests. From the pictures of the Barren Fields
(tools/textures/barren_fields, made on fal.ai): `hull`, the ancients' courses with lichen in the joints, and `rock`.

    uv run --with pillow --with numpy python tools/textures/storm_roost.py
"""

import math

import numpy as np
from PIL import ImageDraw

from kit import OVER, SIZE, around, blade, canvas, clouds, drawn_tones, fit_tones, painted, relief, save, shrink, soft, stone

TEXTURES = "mods/core/level/storm_roost/textures"
PEAT = np.array((0.25, 0.24, 0.22))  # sRGB, all of these
PLATES = [(0.41, 0.43, 0.46), (0.38, 0.4, 0.43), (0.44, 0.45, 0.46), (0.4, 0.41, 0.42)]
LICHEN = [(0.47, 0.51, 0.46), (0.5, 0.47, 0.37), (0.5, 0.52, 0.51)]
GRASS = [(0.48, 0.45, 0.35), (0.44, 0.43, 0.34), (0.51, 0.48, 0.38), (0.41, 0.42, 0.34)]
TWIGS = [(0.43, 0.36, 0.29), (0.39, 0.33, 0.27), (0.48, 0.41, 0.33), (0.45, 0.43, 0.39)]
DOWN = [(0.66, 0.69, 0.74), (0.6, 0.63, 0.69), (0.7, 0.7, 0.7)]
MOSSES = [(0.25, 0.32, 0.25), (0.28, 0.33, 0.24), (0.23, 0.29, 0.26)]
GRIT = (0.06, 0.066, 0.082)  # linear, the mean colour of a set
MUD = (0.0165, 0.02, 0.029)


def places(rng, count, mask, keep):
    """Spots over the tile, fewer where `mask` is low: `keep` of them fall there."""
    for _ in range(count):
        x, y = rng.uniform(0, SIZE, 2)
        if mask[int(y), int(x)] >= rng.uniform(0.2, 0.75) or rng.random() < keep:
            yield x, y


def shape(rng, x, y, reach, squash, turn, ragged, corners=34):
    """The outline of one stone: uneven all round, broken here and there, longer one way."""
    waves = [(rng.integers(2, 7), rng.uniform(0.0, math.tau), rng.uniform(0.3, 1.0)) for _ in range(3)]
    ca, sa = math.cos(turn), math.sin(turn)
    out = []
    for i in range(corners):
        a = math.tau * i / corners
        r = reach * (1.0 + ragged * sum(k * math.sin(n * a + p) for n, p, k in waves) / 2.0 + rng.normal(0.0, ragged * 0.18))
        px, py = math.cos(a) * r, math.sin(a) * r * squash
        out.append((x + px * ca - py * sa, y + px * sa + py * ca))
    return out


def lay(draws, points, fills, shift=(0.0, 0.0), grow=1.0):
    """A shape drawn on the picture and the height, past every edge it crosses; `fills`: what to fill each with."""
    cx = sum(p[0] for p in points) / len(points)
    cy = sum(p[1] for p in points) / len(points)
    spot = [((cx + (px - cx) * grow + shift[0]) * OVER, (cy + (py - cy) * grow + shift[1]) * OVER) for px, py in points]
    for ox, oy in around(spot):
        moved = [(px + ox, py + oy) for px, py in spot]
        for draw, fill in zip(draws, fills):
            if fill is not None:
                draw.polygon(moved, fill=fill)


def rgb(color, tone=1.0):
    return tuple(int(255 * min(max(c * tone, 0.0), 1.0)) for c in color)


def plate(rng, draws, x, y, reach, color, tone, high):
    """A flat wet stone: its shade on the lower side, a lit lip on the upper, a face a little uneven in itself."""
    outline = shape(rng, x, y, reach, rng.uniform(0.55, 0.85), rng.normal(0.35, 0.5), 0.2)
    lay(draws, outline, (rgb(color, tone * 0.55), int(255 * high * 0.6)), (6.0, 8.0))
    lay(draws, outline, (rgb(color, tone * 1.16), int(255 * high * 0.9)), (-2.0, -3.0))
    lay(draws, outline, (rgb(color, tone), int(255 * high)), (1.0, 2.0), 0.96)
    for _ in range(3):
        px, py = x + rng.normal(0.0, reach * 0.35), y + rng.normal(0.0, reach * 0.25)
        stain = shape(rng, px, py, reach * rng.uniform(0.15, 0.4), 0.7, rng.uniform(0.0, math.tau), 0.35, 18)
        lay(draws, stain, (rgb(color, tone * rng.uniform(0.88, 1.08)), None))


def lichen(rng, draws, x, y, reach, color, high):
    """A rosette of lichen: round scales, thick at the rim, and a few young ones round it."""
    for _ in range(int(reach * 1.1)):
        a = rng.uniform(0.0, math.tau)
        r = reach * (0.25 + 0.75 * math.sqrt(rng.random()))
        far = 1.0 + (0.5 if rng.random() < 0.08 else 0.0)
        size = rng.uniform(2.5, 6.0)
        dot = shape(rng, x + math.cos(a) * r * far, y + math.sin(a) * r * far * 0.8, size, 0.85, a, 0.2, 9)
        lay(draws, dot, (rgb(color, rng.uniform(0.86, 1.05) * (0.82 + 0.22 * r / reach)), int(255 * high)))


def tuft(rng, draws, x, y, way, count, reach, tone, high, color):
    """Short grass that grows from one spot and lies the way the wind goes."""
    for _ in range(count):
        blade(draws, (x + rng.normal(0.0, 7.0)) * OVER, (y + rng.normal(0.0, 5.0)) * OVER, way + rng.normal(0.0, 0.34),
              rng.normal(0.25, 0.3), reach * rng.uniform(0.5, 1.2) * OVER, rng.uniform(2.0, 3.8) * OVER,
              tone + rng.normal(0.0, 0.07), min(high + rng.uniform(0.0, 0.12), 1.0), color)


def twig(rng, draws, x, y, way, long, wide, tone, high, color):
    """One stick, once or twice broken, with a shade beside it and a side shoot now and then."""
    points = [(x, y)]
    a = way
    for _ in range(3):
        a += rng.normal(0.0, 0.28)
        x, y = x + math.cos(a) * long / 3.0, y + math.sin(a) * long / 3.0
        points.append((x, y))
    if rng.random() < 0.45:
        mx, my = points[1]
        b = way + rng.choice((-1.0, 1.0)) * rng.uniform(0.6, 1.1)
        points_side = [(mx, my), (mx + math.cos(b) * long * 0.3, my + math.sin(b) * long * 0.3)]
    else:
        points_side = []
    for line, thick in ((points, wide), (points_side, wide * 0.6)):
        if not line:
            continue
        spot = [(px * OVER, py * OVER) for px, py in line]
        for ox, oy in around(spot):
            at = lambda dx, dy: [(px + ox + dx * OVER, py + oy + dy * OVER) for px, py in spot]
            draws[0].line(at(4, 5), fill=rgb(color, tone * 0.5), width=int(thick * OVER), joint="curve")
            draws[0].line(at(0, 0), fill=rgb(color, tone), width=int(thick * OVER), joint="curve")
            draws[0].line(at(-1.5, -1.5), fill=rgb(color, tone * 1.18), width=max(int(thick * OVER * 0.4), 1), joint="curve")
            draws[1].line(at(0, 0), fill=int(255 * high), width=int(thick * OVER), joint="curve")


def down(rng, draws, x, y, way, long, high):
    """One soft feather: fine barbs both sides of a bent shaft."""
    color = np.array(DOWN[rng.integers(len(DOWN))])
    bend = rng.normal(0.0, 0.9)
    for i in range(11):
        t = i / 10.0
        a = way + bend * t
        px = x + math.cos(way + bend * t * 0.5) * long * t
        py = y + math.sin(way + bend * t * 0.5) * long * t
        for side in (-1.0, 1.0):
            blade(draws, px * OVER, py * OVER, a + side * (0.65 + rng.normal(0.0, 0.15)), side * -0.35,
                  long * 0.42 * math.sin(math.pi * (0.15 + 0.8 * t)) * OVER, 3.0 * OVER,
                  rng.uniform(0.84, 1.0) * (0.84 if side > 0 else 1.0), high, color, 0.9)


def growth(name):
    """`grass`, `straw` or `moss`: colour and height."""
    rng = np.random.default_rng({"grass": 7401, "straw": 7402, "moss": 7403}[name])
    wind = 0.45 + 0.9 * (clouds(rng, 140.0) - 0.5)
    thick = clouds(rng, 60.0)
    mix = clouds(rng, 35.0)[..., None]
    ground = PEAT * (0.85 + 0.3 * mix) + 0.04 * (clouds(rng, 4.0)[..., None] - 0.5)
    color, height = canvas(ground, clouds(rng, 9.0) * 0.1)
    draws = (ImageDraw.Draw(color), ImageDraw.Draw(height))
    if name == "grass":
        for k, count in enumerate((30, 22, 12)):
            for x, y in places(rng, count, 1.0 - thick, 0.35):
                plate(rng, draws, x, y, rng.uniform(70.0, 150.0) * (1.0 - 0.15 * k),
                      np.array(PLATES[rng.integers(len(PLATES))]), 0.94 + 0.06 * k + rng.normal(0.0, 0.03), 0.3 + 0.1 * k)
        for x, y in places(rng, 36, 1.0 - thick, 0.2):
            lichen(rng, draws, x, y, rng.uniform(16.0, 44.0), np.array(LICHEN[rng.integers(len(LICHEN))]), 0.5)
        for k in range(3):
            for x, y in places(rng, (55, 48, 26)[k], thick, 0.06):
                tuft(rng, draws, x, y, wind[int(y), int(x)], int(rng.integers(10, 18)), 62.0, 0.7 + 0.1 * k,
                     0.45 + 0.18 * k, np.array(GRASS[rng.integers(len(GRASS))]) * (1.0 + 0.04 * k))
    elif name == "straw":
        for k in range(4):
            for x, y in places(rng, (190, 140, 85, 45)[k], thick, 0.3):
                twig(rng, draws, x, y, wind[int(y), int(x)] + rng.normal(0.0, 1.0), rng.uniform(80.0, 180.0),
                     rng.uniform(5.0, 10.0), 0.66 + 0.1 * k + rng.normal(0.0, 0.04), 0.2 + 0.2 * k,
                     np.array(TWIGS[rng.integers(len(TWIGS))]))
            if k == 1:
                for x, y in places(rng, 40, thick, 0.2):
                    tuft(rng, draws, x, y, wind[int(y), int(x)], 9, 70.0, 0.7, 0.4,
                         np.array(GRASS[rng.integers(len(GRASS))]))
        for x, y in places(rng, 16, np.clip((clouds(rng, 55.0) - 0.4) * 3.0, 0.0, 1.0), 0.08):
            down(rng, draws, x, y, wind[int(y), int(x)] + rng.normal(0.0, 0.7), rng.uniform(50.0, 95.0), 0.95)
    else:
        for k in range(3):
            for x, y in places(rng, (180, 120, 60)[k], thick, 0.35):
                wide = rng.uniform(30.0, 62.0)
                own = np.array(MOSSES[rng.integers(len(MOSSES))])
                for ring in range(5):
                    out = 1.0 - ring / 5.0
                    for _ in range(int(34 * (0.25 + out))):
                        a = rng.uniform(0.0, math.tau)
                        r = wide * out * rng.uniform(0.5, 1.05)
                        lit = 1.0 - 0.25 * (math.cos(a) + math.sin(a)) * out
                        blade(draws, (x + math.cos(a) * r) * OVER, (y + math.sin(a) * r) * OVER, a + rng.normal(0.0, 0.8),
                              rng.normal(0.0, 0.5), rng.uniform(9.0, 15.0) * OVER, rng.uniform(2.4, 3.8) * OVER,
                              (0.74 + 0.1 * k + 0.3 * (1.0 - out)) * lit, 0.2 + 0.2 * k + 0.25 * (1.0 - out ** 2),
                              own * 1.5, 0.84)
        for x, y in places(rng, 14, 1.0 - thick, 0.3):
            plate(rng, draws, x, y, rng.uniform(22.0, 55.0), np.array(PLATES[rng.integers(len(PLATES))]), 0.8, 0.75)
    return shrink(color), shrink(height)


def pebbles(rng, draws, x, y, count, spread, reach, tone):
    """A handful of stones that lie together."""
    for _ in range(count):
        px, py = x + rng.normal(0.0, spread), y + rng.normal(0.0, spread)
        size = rng.uniform(*reach)
        outline = shape(rng, px, py, size, rng.uniform(0.6, 0.9), rng.uniform(0.0, math.tau), 0.25, 14)
        own = tone + rng.normal(0.0, 0.04)
        lay(draws, outline, (int(255 * own * 0.65), int(255 * 0.5)), (5.0, 6.0))
        lay(draws, outline, (int(255 * min(own * 1.2, 1.0)), int(255 * 0.8)))
        lay(draws, outline, (int(255 * own), int(255 * 0.85)), (1.5, 2.0), 0.85)


def mud():
    """Wet grit: a smooth dark bed, flat films of water that catch the sky at their edge, a few stones in it."""
    rng = np.random.default_rng(7404)
    grit = clouds(rng, 14.0) * 0.7 + clouds(rng, 6.0) * 0.3
    water = np.clip((clouds(rng, 50.0) + 0.22 * clouds(rng, 14.0) - 0.72) * 9.0, 0.0, 1.0)
    slope = soft(grit, 2.0) - np.roll(soft(grit, 2.0), (7, 7), (0, 1))
    light = 0.4 - slope * 0.18 + 0.1 * (clouds(rng, 55.0) - 0.5)
    rim = soft(water, 4.0)
    inner = np.clip(water - np.roll(soft(water, 2.0), (9, 9), (0, 1)), 0.0, 1.0)
    film = 0.54 + 0.12 * (clouds(rng, 70.0) - 0.5)
    light = light * (1.0 - water) + film * water
    light = light - 0.09 * np.clip(rim * (1.0 - water) * 2.5, 0.0, 1.0) + 0.15 * inner
    picture, height = canvas(light, np.clip(0.25 + 0.4 * grit * (1.0 - water), 0.0, 1.0))
    draws = (ImageDraw.Draw(picture), ImageDraw.Draw(height))
    for x, y in places(rng, 22, 1.0 - water, 0.1):
        pebbles(rng, draws, x, y, int(rng.integers(1, 5)), 26.0, (6.0, 18.0), 0.48)
    return shrink(picture), shrink(height)


def sand():
    """What lies under the nests: a calm bed, stones in handfuls, splinters of bone and curved bits of shell."""
    rng = np.random.default_rng(7405)
    light = 0.46 + 0.12 * (clouds(rng, 40.0) - 0.5) + 0.05 * (clouds(rng, 6.0) - 0.5)
    picture, height = canvas(light, 0.3 + 0.2 * clouds(rng, 30.0))
    draws = (ImageDraw.Draw(picture), ImageDraw.Draw(height))
    heaps = np.clip((clouds(rng, 55.0) - 0.45) * 3.0, 0.0, 1.0)
    for x, y in places(rng, 45, heaps, 0.1):
        pebbles(rng, draws, x, y, int(rng.integers(2, 8)), 24.0, (5.0, 20.0), 0.5)
    for x, y in places(rng, 34, heaps, 0.18):
        way, long = rng.uniform(0.0, math.tau), rng.uniform(25.0, 70.0)
        for dx, tone, high in ((5.0, 0.32, 0.45), (0.0, 0.64, 0.8)):
            blade(draws, (x + dx) * OVER, (y + dx) * OVER, way, rng.normal(0.0, 0.25), long * OVER, rng.uniform(3.5, 6.0) * OVER,
                  tone, high)
    for x, y in places(rng, 12, heaps, 0.15):
        reach, start = rng.uniform(12.0, 26.0), rng.uniform(0.0, math.tau)
        arc = [(x + math.cos(start + a) * reach, y + math.sin(start + a) * reach) for a in np.linspace(0.0, 2.4, 10)]
        bow = arc + [(x + math.cos(start + a) * reach * 0.55, y + math.sin(start + a) * reach * 0.55)
                     for a in np.linspace(2.4, 0.0, 10)]
        lay(draws, bow, (int(255 * 0.32), int(255 * 0.5)), (5.0, 6.0))
        lay(draws, bow, (int(255 * 0.66), int(255 * 0.9)))
    return shrink(picture), shrink(height)


def flat(name, light, height, color, depth, roughness):
    """A set of one hue (the ground shader takes only its light and shade)."""
    tone = fit_tones(light / light.mean())
    save(f"{TEXTURES}/{name}", np.clip(tone[..., None] * np.array(color), 0.0, 1.0) ** (1.0 / 2.2), height,
         relief(soft(height, 1.0), depth), 0.6 + 0.4 * np.clip(height * 1.6, 0.0, 1.0), roughness)
    print(f"{name}: spread {tone.std():.3f}")


def main():
    for name, broad, fine in (("grass", 0.8, 0.75), ("straw", 0.75, 0.6), ("moss", 0.8, 0.8)):
        color, height = growth(name)
        light = color.mean(axis=2) * (0.8 + 0.4 * np.clip(soft(height, 5.0), 0.0, 1.0))
        tone = drawn_tones(light, broad, fine)
        save(f"{TEXTURES}/{name}", painted(np.clip(color, 0.08, 1.0) ** 2.2, tone, 0.08), height,
             relief(soft(height, 0.9), 1.4), 0.55 + 0.45 * np.clip(height * 1.5, 0.0, 1.0), 0.9)
        print(f"{name}: spread {tone.std():.3f}")
    flat("mud", *mud(), MUD, 1.8, 0.5)
    flat("sand", *sand(), GRIT, 1.5, 0.9)
    drawn, height, normal = stone("ancient", 2.3, 0.043, (0.94, 1.0, 1.1), 0.85, (1.35, 1.5, 1.05), 8.0, seed=7406)
    # The alpha of the ancients' stone is the glow of an engraving, and there is none.
    save(f"{TEXTURES}/hull", drawn, np.zeros_like(height), normal, 0.55 + 0.45 * np.clip(height * 1.6, 0.0, 1.0), 0.8)
    drawn, height, normal = stone("fieldstone", 2.2, 0.043, (0.92, 0.99, 1.14), 0.75, (1.45, 1.62, 1.3), 7.0, seed=7407)
    save(f"{TEXTURES}/rock", drawn, height, normal, 0.55 + 0.45 * np.clip(height * 1.6, 0.0, 1.0), 0.85)


if __name__ == "__main__":
    main()
