"""The ground and the stone of the natives' city, all in the cold greys of its dusk. Drawn by code: `grass`, the trodden
earth of the yards with thin dry tufts; `moss`, the thicker dry grass at the foot of the walls; `straw`, the chaff
trodden flat along the ways; `mud`, dark earth; `sand`, the silt of the dry canals; `ash`, burnt earth. From the
pictures of the Barren Fields (tools/textures/barren_fields, made on fal.ai): `hull`, the masonry of the houses and of
the ancients, `relic`, the worn paving, and `rock`.

    uv run --with pillow --with numpy python tools/textures/native_city.py
"""

import json
import math

import numpy as np
from PIL import ImageDraw

from kit import OVER, SIZE, around, blade, canvas, clouds, drawn_tones, painted, relief, save, shrink, soft, stone

TEXTURES = "mods/core/level/native_city/textures"
EARTH = np.array((0.4, 0.38, 0.38))  # sRGB, all of these
TRODDEN = np.array((0.31, 0.3, 0.32))
DRY = [(0.6, 0.58, 0.53), (0.53, 0.52, 0.49), (0.66, 0.64, 0.59), (0.48, 0.47, 0.45)]
GRIME = (0.3, 0.31, 0.38)  # linear: what settles in the joints of the stone
# Set -> metres a tile covers.
TILES = {"grass": 3.6, "moss": 3.0, "straw": 3.4, "mud": 3.6, "sand": 2.8, "ash": 4.0, "rock": 7.0, "relic": 6.0, "hull": 6.4}


def earth(rng, base, dark, share):
    """Trodden earth: its darker stretches, and a finer unevenness."""
    mix = np.clip((clouds(rng, 55.0) - 0.5) * 1.8 + share, 0.0, 1.0)[..., None]
    return base * (1.0 - mix) + dark * mix + 0.04 * (clouds(rng, 6.0)[..., None] - 0.5)


def pebbles(rng, draws, count, size, tone, color, high):
    """A few small stones pressed into the earth: blunt ovals with a short shadow."""
    for _ in range(count):
        x, y = rng.uniform(0, SIZE * OVER, 2)
        wide = size * rng.uniform(0.5, 1.5) * OVER
        turn = rng.uniform(0.0, math.tau)
        corners = []
        for k in range(8):
            a = math.tau * k / 8 + turn
            r = wide * rng.uniform(0.75, 1.1)
            corners.append((x + math.cos(a) * r, y + math.sin(a) * r * 0.7))
        shade = tone + rng.normal(0.0, 0.05)
        for ox, oy in around(corners):
            at = [(px + ox, py + oy) for px, py in corners]
            draws[0].polygon([(px + OVER, py + 2 * OVER) for px, py in at], fill=tuple(int(255 * c * 0.5) for c in color))
            draws[0].polygon(at, fill=tuple(int(255 * min(c * shade, 1.0)) for c in color))
            draws[1].polygon(at, fill=int(255 * high))


def tufts(rng, draws, count, lie, cover, blades, reach, wide, tone, high, spread, keep=(0.1, 0.75)):
    """Thin dry blades in tufts, lying the way the grass lies, where `cover` lets them be."""
    for _ in range(count):
        x, y = rng.uniform(0, SIZE, 2)
        if cover[int(y), int(x)] < rng.uniform(*keep):
            continue
        way = lie[int(y), int(x)] + rng.normal(0.0, spread)
        color = np.array(DRY[rng.integers(len(DRY))])
        own = rng.normal(0.0, 0.05)
        for _ in range(rng.integers(*blades)):
            blade(draws, (x + rng.normal(0.0, 6.0)) * OVER, (y + rng.normal(0.0, 6.0)) * OVER, way + rng.normal(0.0, 0.5),
                  rng.normal(0.0, 0.55), reach * rng.uniform(0.55, 1.25) * OVER, wide * rng.uniform(0.7, 1.3) * OVER,
                  tone + own + rng.normal(0.0, 0.07), min(high + rng.uniform(0.0, 0.1), 1.0), color)


def shade(image, k):
    """What is laid next throws its shade on what lies here."""
    return image.point(lambda v: int(v * k))


def ground(name):
    """The colour and the height of a set that is drawn thing by thing."""
    rng = np.random.default_rng({"grass": 6101, "moss": 6102, "straw": 6103, "mud": 6104, "sand": 6105, "ash": 6106}[name])
    lie = clouds(rng, 140.0) * math.tau * 1.3
    cover = clouds(rng, 70.0)
    if name == "sand":
        base = earth(rng, np.array((0.46, 0.45, 0.47)), np.array((0.36, 0.36, 0.4)), 0.35)
    elif name == "ash":
        base = earth(rng, np.array((0.25, 0.23, 0.23)), np.array((0.12, 0.115, 0.125)), 0.4)
    elif name == "mud":
        base = earth(rng, np.array((0.23, 0.21, 0.21)), np.array((0.14, 0.13, 0.15)), 0.4)
    else:
        base = earth(rng, EARTH, TRODDEN, 0.4)
    color, height = canvas(base, clouds(rng, 24.0) * 0.14)
    layers = 3
    for k in range(layers):
        up = k / (layers - 1)
        draws = (ImageDraw.Draw(color), ImageDraw.Draw(height))
        if name == "grass":
            pebbles(rng, draws, (26, 16, 10)[k], (7, 10, 13)[k], 0.9, (0.46, 0.44, 0.45), 0.3 + 0.3 * up)
            tufts(rng, draws, (44, 34, 20)[k], lie, cover, (7, 14), 56, 2.2, 0.72 + 0.22 * up, 0.25 + 0.5 * up, 0.9, (0.45, 0.95))
        elif name == "moss":
            pebbles(rng, draws, (16, 10, 6)[k], 8, 0.85, (0.46, 0.44, 0.45), 0.3)
            tufts(rng, draws, (150, 110, 60)[k], lie, cover, (9, 17), 62, 2.4, 0.58 + 0.32 * up, 0.2 + 0.55 * up, 0.8, (0.2, 0.85))
        elif name == "straw":
            tufts(rng, draws, (190, 150, 80)[k], lie, cover * 0.5 + 0.4, (8, 15), 56, 2.6, 0.62 + 0.24 * up, 0.15 + 0.4 * up, 0.25)
            pebbles(rng, draws, (10, 8, 5)[k], 9, 0.9, (0.46, 0.44, 0.45), 0.4)
        elif name == "mud":
            pebbles(rng, draws, (14, 10, 8)[k], (7, 9, 12)[k], 0.85, (0.28, 0.27, 0.29), 0.35 + 0.25 * up)
            if k == 0:
                tufts(rng, draws, 18, lie, cover, (3, 7), 48, 2.0, 0.44, 0.35, 0.9)
        elif name == "sand" and k < 2:
            pebbles(rng, draws, (40, 20)[k], (6, 11)[k], 0.95, (0.55, 0.54, 0.56), 0.45 + 0.35 * up)
        elif name == "ash" and k < 2:
            tufts(rng, draws, (34, 22)[k], lie, cover, (4, 9), 46, 2.4, 0.22 + 0.1 * up, 0.35 + 0.3 * up, 0.9)
            pebbles(rng, draws, (10, 8)[k], 9, 0.85, (0.34, 0.33, 0.34), 0.7)
        if k < layers - 1 and name in ("grass", "moss", "straw"):
            color = shade(color, 0.92)
    return shrink(color), shrink(height)


def main():
    # Set -> [how much its broad light and its single strokes stand out, its mean (linear; of grass, straw and moss the
    # shader takes the meadow's colour instead)].
    drawings = {"grass": (1.2, 1.9, 0.14), "moss": (0.9, 2.1, 0.14), "straw": (0.85, 1.7, 0.16), "mud": (1.0, 1.1, 0.022),
                "sand": (0.8, 1.0, 0.09), "ash": (0.8, 1.0, 0.022)}
    for name, (broad, fine, mean) in drawings.items():
        color, height = ground(name)
        light = color.mean(axis=2) * (0.75 + 0.45 * np.clip(soft(height, 5.0), 0.0, 1.0))
        tone = drawn_tones(light, broad, fine)
        save(f"{TEXTURES}/{name}", painted(np.clip(color, 0.05, 1.0) ** 2.2, tone, mean), height,
             relief(soft(height, 1.0), 1.2), 0.5 + 0.5 * np.clip(height * 1.5, 0.0, 1.0), 0.95)
        print(f"{name}: spread {tone.std():.3f}")

    drawn, height, normal = stone("ancient", 2.3, 0.066, (0.98, 0.99, 1.07), 0.8, GRIME, 8.0, 6201)
    # The alpha of the ancients' stone is the glow of an engraving, and there is none.
    save(f"{TEXTURES}/hull", drawn, np.zeros_like(height), normal, 0.55 + 0.45 * np.clip(height * 1.6, 0.0, 1.0), 0.92)
    # The paving is the same courses seen from above: the flags stand over the earth, which fills their joints.
    drawn, height, normal = stone("ancient", 2.0, 0.046, (0.99, 0.99, 1.05), 0.9, GRIME, 7.0, 6202)
    save(f"{TEXTURES}/relic", drawn, 0.3 + 0.6 * height, normal, 0.55 + 0.45 * np.clip(height * 1.6, 0.0, 1.0), 0.92)
    drawn, height, normal = stone("fieldstone", 2.0, 0.062, (0.98, 0.99, 1.06), 0.55, GRIME, 7.0, 6203)
    save(f"{TEXTURES}/rock", drawn, height, normal, 0.55 + 0.45 * np.clip(height * 1.6, 0.0, 1.0), 0.92)

    sets = {name: {"albedo": f"{name}_albedo.png", "normal": f"{name}_normal.png", "orm": f"{name}_orm.png", "tile_m": tile}
            for name, tile in TILES.items()}
    with open(f"{TEXTURES}/textures.json", "w") as file:
        json.dump({"convention": {"normal": "tangent space, OpenGL (+Y)"}, "sets": sets}, file, indent=2)
        file.write("\n")


if __name__ == "__main__":
    main()
