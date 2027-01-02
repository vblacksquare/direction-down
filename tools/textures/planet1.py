"""The ground and the stone of the Quiet Plains, the first planet: a cold meadow. Drawn by code: `grass`, live and dead
blades lying on wet black earth; `straw`, dead grass trodden flat; `moss`, dark cushions; `mud`, the wet black earth;
`sand`, grey silt with a few pebbles; `ash`, burnt earth. From the pictures of the Barren Fields
(tools/textures/barren_fields, made on fal.ai): `hull`, the ancients' courses, `relic`, their paving, and `rock`.

    uv run --with pillow --with numpy python tools/textures/planet1.py

The sets are apart from the common ones (level/planet1/textures), which the other planets, the ship and the menu use;
mods/core/planet_first.gd puts them in their place on this planet.
"""

import json
import math

import numpy as np
from PIL import ImageDraw

from kit import OVER, SIZE, around, blade, canvas, clouds, drawn_tones, fit_tones, painted, relief, save, shrink, soft, stone

TEXTURES = "mods/core/level/planet1/surfaces"
EARTH = np.array((0.235, 0.24, 0.205))  # sRGB, all of these
DAMP = np.array((0.17, 0.179, 0.157))
LIVE = [(0.39, 0.43, 0.35), (0.43, 0.46, 0.38), (0.37, 0.41, 0.35), (0.44, 0.47, 0.38)]
DEAD = [(0.58, 0.59, 0.50), (0.53, 0.54, 0.47), (0.62, 0.63, 0.55), (0.48, 0.48, 0.41)]
CUSHION = [(0.28, 0.32, 0.26), (0.31, 0.35, 0.28), (0.27, 0.31, 0.27), (0.32, 0.36, 0.28)]
LICHEN = (0.3, 0.4, 0.29)  # linear
# Set -> metres a tile covers.
TILES = {"grass": 3.2, "straw": 3.4, "moss": 3.0, "mud": 3.6, "sand": 2.8, "ash": 4.0, "rock": 7.0, "relic": 6.0, "hull": 6.4}


def earth(rng, base, dark, share):
    """Bare earth: its damp stretches, and a finer unevenness."""
    mix = np.clip((clouds(rng, 48.0) - 0.5) * 2.0 + share, 0.0, 1.0)[..., None]
    return base * (1.0 - mix) + dark * mix + 0.035 * (clouds(rng, 5.0)[..., None] - 0.5)


def pebbles(rng, draws, count, size, tone, color, high):
    """A few small stones: each a blunt oval, its lower half in shade."""
    for _ in range(count):
        x, y = rng.uniform(0, SIZE * OVER, 2)
        wide = size * rng.uniform(0.5, 1.4) * OVER
        turn = rng.uniform(0.0, math.tau)
        corners = []
        for k in range(8):
            a = math.tau * k / 8 + turn
            r = wide * rng.uniform(0.75, 1.1)
            corners.append((x + math.cos(a) * r, y + math.sin(a) * r * 0.72))
        shade = tone + rng.normal(0.0, 0.05)
        for ox, oy in around(corners):
            at = [(px + ox, py + oy) for px, py in corners]
            draws[0].polygon([(px + 2 * OVER, py + 3 * OVER) for px, py in at], fill=tuple(int(255 * c * 0.45) for c in color))
            draws[0].polygon(at, fill=tuple(int(255 * min(c * shade, 1.0)) for c in color))
            draws[1].polygon(at, fill=int(255 * high))


def tufts(rng, draws, count, lie, cover, palette, blades, reach, wide, tone, high, spread):
    """Blades in tufts, lying the way the grass lies, where `cover` lets them be."""
    for _ in range(count):
        x, y = rng.uniform(0, SIZE, 2)
        if cover[int(y), int(x)] < rng.uniform(0.22, 0.85):
            continue
        way = lie[int(y), int(x)] + rng.normal(0.0, spread)
        color = np.array(palette[rng.integers(len(palette))])
        own = rng.normal(0.0, 0.05)
        for _ in range(rng.integers(*blades)):
            blade(draws, (x + rng.normal(0.0, 7.0)) * OVER, (y + rng.normal(0.0, 7.0)) * OVER, way + rng.normal(0.0, 0.42),
                  rng.normal(0.0, 0.55), reach * rng.uniform(0.55, 1.25) * OVER, wide * rng.uniform(0.7, 1.35) * OVER,
                  tone + own + rng.normal(0.0, 0.08), min(high + rng.uniform(0.0, 0.1), 1.0), color)


def cushions(rng, draws, count, reach, tone, high):
    """Cushions of moss: short blades all round, the outer ones first, paler toward the top."""
    for _ in range(count):
        x, y = rng.uniform(0, SIZE, 2)
        wide = reach * rng.uniform(0.6, 1.35)
        color = np.array(CUSHION[rng.integers(len(CUSHION))])
        shift = rng.normal(0.0, 0.035)
        for ring in range(6):
            out = 1.0 - ring / 6.0
            for _ in range(int(10 + 44 * out)):
                a = rng.uniform(0.0, math.tau)
                r = wide * out * rng.uniform(0.5, 1.0)
                lit = 1.0 - 0.22 * (math.cos(a) + math.sin(a)) * out  # the light comes from the upper left
                blade(draws, (x + math.cos(a) * r) * OVER, (y + math.sin(a) * r) * OVER, a + rng.normal(0.0, 0.9),
                      rng.normal(0.0, 0.5), rng.uniform(7.0, 12.0) * OVER, rng.uniform(1.4, 2.4) * OVER,
                      (tone + shift + 0.16 * (1.0 - out) + rng.normal(0.0, 0.04)) * lit,
                      min(high + 0.4 * (1.0 - out ** 2), 1.0), color * 1.5, 0.84)


def shade(image, k):
    """What is laid next throws its shade on what lies here."""
    return image.point(lambda v: int(v * k))


def ground(name):
    """The colour and the height of a set that is drawn thing by thing."""
    rng = np.random.default_rng({"grass": 5101, "straw": 5102, "moss": 5103, "mud": 5104, "sand": 5105, "ash": 5106}[name])
    lie = clouds(rng, 140.0) * math.tau * 1.3  # which way the grass lies: it turns slowly over the tile
    cover = clouds(rng, 75.0)
    if name == "sand":
        base = earth(rng, np.array((0.46, 0.44, 0.39)), np.array((0.36, 0.35, 0.32)), 0.3)
    elif name == "ash":
        base = earth(rng, np.array((0.25, 0.23, 0.21)), np.array((0.12, 0.115, 0.11)), 0.4)
    elif name == "mud":
        base = earth(rng, np.array((0.165, 0.162, 0.142)), np.array((0.09, 0.09, 0.083)), 0.45)
    else:
        base = earth(rng, EARTH, DAMP, 0.35 if name == "grass" else 0.6)
    color, height = canvas(base, clouds(rng, 9.0) * 0.1)
    layers = 4
    for k in range(layers):
        up = k / (layers - 1)
        draws = (ImageDraw.Draw(color), ImageDraw.Draw(height))
        if name == "grass":
            tufts(rng, draws, (150, 130, 100, 45)[k], lie, cover, DEAD, (12, 20), 74, 2.9, 0.5 + 0.23 * up, 0.15 + 0.45 * up, 0.45)
            tufts(rng, draws, (130, 150, 140, 80)[k], lie, cover, LIVE, (11, 18), 54, 2.9, 0.75 + 0.35 * up, 0.25 + 0.6 * up, 0.75)
            if k == 1:
                cushions(rng, draws, 14, 38, 0.6, 0.2)
        elif name == "straw":
            tufts(rng, draws, (260, 220, 160, 80)[k], lie, cover * 0.4 + 0.55, DEAD, (14, 22), 82, 3.0, 0.42 + 0.36 * up,
                  0.15 + 0.6 * up, 0.3)
            tufts(rng, draws, (40, 30, 20, 10)[k], lie, cover, LIVE, (8, 13), 40, 2.6, 0.7 + 0.25 * up, 0.25 + 0.5 * up, 0.8)
        elif name == "moss":
            cushions(rng, draws, (160, 130, 90, 45)[k], 52, 0.44 + 0.14 * up, 0.15 + 0.4 * up)
            tufts(rng, draws, (24, 20, 16, 12)[k], lie, cover, DEAD, (6, 11), 46, 2.4, 0.4 + 0.2 * up, 0.3 + 0.5 * up, 0.9)
        elif name == "mud" and k < 2:
            tufts(rng, draws, (26, 16)[k], lie, cover, DEAD, (4, 9), 52, 2.4, 0.36 + 0.14 * up, 0.35 + 0.2 * up, 0.9)
            pebbles(rng, draws, (16, 10)[k], 8, 0.8, (0.34, 0.34, 0.33), 0.75)
        elif name == "sand" and k < 2:
            pebbles(rng, draws, (44, 22)[k], (6, 12)[k], 0.95, (0.55, 0.54, 0.5), 0.5 + 0.35 * up)
            tufts(rng, draws, (14, 8)[k], lie, cover, DEAD, (3, 7), 46, 2.0, 0.62, 0.45, 0.9)
        elif name == "ash" and k < 2:
            tufts(rng, draws, (40, 24)[k], lie, cover, [(0.1, 0.095, 0.09), (0.18, 0.16, 0.14)], (4, 9), 50, 2.6,
                  0.9 + 0.2 * up, 0.35 + 0.3 * up, 0.9)
            pebbles(rng, draws, (10, 8)[k], 9, 0.85, (0.36, 0.34, 0.32), 0.75)
        if k < layers - 1 and name in ("grass", "straw", "moss"):
            color = shade(color, 0.9)
    return shrink(color), shrink(height)


def main():
    # Set -> [how much its broad light and its single strokes stand out, its mean (linear; of grass, straw and moss the
    # shader takes the meadow's colour instead)].
    drawings = {"grass": (0.25, 1.4, 0.14), "straw": (0.35, 1.4, 0.16), "moss": (0.18, 0.6, 0.12), "mud": (0.9, 1.0, 0.017),
                "sand": (0.8, 1.0, 0.1), "ash": (0.8, 1.0, 0.022)}
    for name, (broad, fine, mean) in drawings.items():
        color, height = ground(name)
        light = color.mean(axis=2) * (0.75 + 0.45 * np.clip(soft(height, 5.0), 0.0, 1.0))
        if name in ("grass", "straw", "moss"):
            # Patches wider than a tuft are evened out, or the turf breaks into blotches seen from afar.
            wide = soft(light, 22.0)
            light = light - (wide - wide.mean()) * 0.85
        tone = drawn_tones(light, broad, fine)
        # The shader lets the higher of two mingled sets come through (the albedo's alpha). The turf's heights lie
        # close together, so that moss, straw and grass fade into one another instead of breaking into blotches.
        level = height
        if name in ("grass", "straw", "moss"):
            level = 0.5 + (height - height.mean()) * 0.35
        save(f"{TEXTURES}/{name}", painted(np.clip(color, 0.05, 1.0) ** 2.2, tone, mean), level,
             relief(soft(height, 1.0), 0.5 if name == "moss" else 1.1), 0.5 + 0.5 * np.clip(height * 1.5, 0.0, 1.0), 0.95)
        print(f"{name}: spread {tone.std():.3f}")

    drawn, height, normal = stone("ancient", 2.2, 0.082, (0.95, 1.0, 1.06), 0.85, LICHEN, 8.0, 5201)
    # The alpha of the ancients' stone is the glow of an engraving, and there is none.
    save(f"{TEXTURES}/hull", drawn, np.zeros_like(height), normal, 0.55 + 0.45 * np.clip(height * 1.6, 0.0, 1.0), 0.92)
    # The paving is the same courses seen from above: the flags stand over the earth, the grass fills the joints.
    drawn, height, normal = stone("ancient", 2.2, 0.07, (0.97, 1.0, 1.02), 0.9, LICHEN, 7.0, 5202)
    save(f"{TEXTURES}/relic", drawn, 0.3 + 0.6 * height, normal, 0.55 + 0.45 * np.clip(height * 1.6, 0.0, 1.0), 0.92)
    drawn, height, normal = stone("fieldstone", 2.0, 0.07, (0.96, 1.0, 1.05), 0.55, LICHEN, 7.0, 5203)
    save(f"{TEXTURES}/rock", drawn, height, normal, 0.55 + 0.45 * np.clip(height * 1.6, 0.0, 1.0), 0.92)

    sets = {name: {"albedo": f"{name}_albedo.png", "normal": f"{name}_normal.png", "orm": f"{name}_orm.png", "tile_m": tile}
            for name, tile in TILES.items()}
    with open(f"{TEXTURES}/textures.json", "w") as file:
        json.dump({"convention": {"normal": "tangent space, OpenGL (+Y)"}, "sets": sets}, file, indent=2)
        file.write("\n")


if __name__ == "__main__":
    main()
