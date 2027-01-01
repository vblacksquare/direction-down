"""The ground and the stone of the Warm Mire. Drawn by code: `grass`, the peat turf (tussocks of dead sedge and rusty
moss on black peat), `straw`, last year's sedge combed flat, `moss`, cushions of sphagnum, `mud`, wet black peat with
films of water, and `sand`, the pale silt of the shores with the marks the water left. From the pictures of the Barren
Fields (tools/textures/barren_fields, made on fal.ai): `hull`, the ancients' courses damp and mossed in the joints, and
`rock`.

    uv run --with pillow --with numpy python tools/textures/warm_mire.py
"""

import math

import numpy as np
from PIL import ImageDraw

from kit import OVER, SIZE, blade, canvas, clouds, drawn_tones, fit_tones, painted, relief, save, shrink, soft, stone

TEXTURES = "mods/core/level/warm_mire/textures"
PEAT = np.array((0.27, 0.22, 0.15))  # sRGB, all of these
PEAT_LIT = np.array((0.35, 0.29, 0.19))
SEDGE = [(0.62, 0.57, 0.38), (0.6, 0.56, 0.38), (0.57, 0.55, 0.37), (0.61, 0.55, 0.37)]
RUST = [(0.47, 0.39, 0.23), (0.45, 0.39, 0.23), (0.45, 0.41, 0.24), (0.42, 0.41, 0.25)]
SPHAGNUM = [(0.43, 0.44, 0.26), (0.45, 0.45, 0.26), (0.41, 0.42, 0.26)]
MOSS = (0.56, 0.78, 0.3)  # linear
MUD = (0.0165, 0.0128, 0.0074)  # linear, the mean colour of a set
SILT = (0.105, 0.09, 0.054)


def peat(rng, rust=0.0):
    """Black-brown peat, with rusty growth in patches (`rust`, how much of it)."""
    mix = clouds(rng, 40.0)[..., None]
    ground = PEAT * (1.0 - mix) + PEAT_LIT * mix + 0.07 * (clouds(rng, 4.0)[..., None] - 0.5)
    grown = np.clip((clouds(rng, 55.0) - 0.55) * 3.0, 0.0, 1.0)[..., None] * rust
    return ground * (1.0 - grown) + np.array(RUST[1]) * 0.7 * grown


def places(rng, count, mask, keep):
    """Spots over the tile, fewer where `mask` is low: `keep` of them fall there."""
    for _ in range(count):
        x, y = rng.uniform(0, SIZE, 2)
        if mask[int(y), int(x)] >= rng.uniform(0.2, 0.75) or rng.random() < keep:
            yield x, y


def cushion(rng, draws, x, y, wide, color, tone, high, heads):
    """One cushion of moss: short blades all round, the outer ones first, paler toward the top."""
    for ring in range(5):
        out = 1.0 - ring / 5.0
        for _ in range(int(heads * (0.25 + out))):
            a = rng.uniform(0.0, math.tau)
            r = wide * out * rng.uniform(0.5, 1.05)
            lit = 1.0 - 0.28 * (math.cos(a) + math.sin(a)) * out  # the light comes from the upper left
            blade(draws, (x + math.cos(a) * r) * OVER, (y + math.sin(a) * r) * OVER, a + rng.normal(0.0, 0.8),
                  rng.normal(0.0, 0.5), rng.uniform(9.0, 16.0) * OVER, rng.uniform(2.2, 3.6) * OVER,
                  (tone + 0.22 * (1.0 - out) + rng.normal(0.0, 0.06)) * lit, min(high + 0.3 * (1.0 - out ** 2), 1.0),
                  color * 1.5, 0.82)


def tussock(rng, draws, x, y, way, count, reach, tone, high, spread, wide=(2.6, 4.6)):
    """Dead sedge that fell one way from one root: long blades fanned out and lying flat."""
    color = np.array(SEDGE[rng.integers(len(SEDGE))]) * 1.5
    own = rng.normal(0.0, 0.05)
    for _ in range(count):
        a = way + rng.normal(0.0, spread)
        side = rng.normal(0.0, 8.0)
        along = rng.uniform(-0.25, 0.15) * reach  # the butts do not end in one line
        blade(draws, (x - math.sin(way) * side + math.cos(way) * along) * OVER,
              (y + math.cos(way) * side + math.sin(way) * along) * OVER, a, rng.normal(0.0, 0.45),
              reach * rng.uniform(0.5, 1.2) * OVER, rng.uniform(*wide) * OVER, tone + own + rng.normal(0.0, 0.075),
              min(high + rng.uniform(0.0, 0.12), 1.0), color)


def shade(image, k):
    """What is laid next throws its shade on what lies here."""
    return image.point(lambda v: int(v * k))


def growth(name):
    """`grass`, `straw` or `moss`: colour and height of what grows and lies on the peat."""
    rng = np.random.default_rng({"grass": 7301, "straw": 7302, "moss": 7303}[name])
    lie = clouds(rng, 150.0) * math.tau * 1.1  # which way the sedge fell: it turns slowly over the tile
    thick = clouds(rng, 55.0)
    color, height = canvas(peat(rng, 0.8 if name == "grass" else 0.4), clouds(rng, 9.0) * 0.12)
    layers = 4
    for k in range(layers):
        up = k / (layers - 1)
        draws = (ImageDraw.Draw(color), ImageDraw.Draw(height))
        if name == "moss":
            for x, y in places(rng, (170, 130, 90, 45)[k], thick, 0.5):
                kind = SPHAGNUM if clouds_at(thick, x, y) > rng.uniform(0.15, 0.6) else RUST
                cushion(rng, draws, x, y, rng.uniform(26.0, 52.0), np.array(kind[rng.integers(len(kind))]),
                        0.4 + 0.18 * up + rng.normal(0.0, 0.05), 0.2 + 0.4 * up, 30)
            if k == 3:
                for x, y in places(rng, 26, thick, 0.4):
                    tussock(rng, draws, x, y, lie[int(y), int(x)] + rng.normal(0.0, 0.5), 7, 90.0, 0.6, 0.7, 0.4)
        elif name == "grass":
            if k < 2:
                for x, y in places(rng, (90, 60)[k], 1.0 - thick, 0.2):
                    cushion(rng, draws, x, y, rng.uniform(30.0, 55.0), np.array(RUST[rng.integers(len(RUST))]),
                            0.4 + 0.12 * up, 0.15 + 0.2 * up, 26)
            for x, y in places(rng, (46, 46, 34, 18)[k], thick, 0.1):
                tussock(rng, draws, x, y, lie[int(y), int(x)] + rng.normal(0.0, 0.7), int(rng.integers(14, 24)), 105.0,
                        0.4 + 0.18 * up, 0.3 + 0.5 * up, 0.42)
        else:
            for x, y in places(rng, (170, 140, 100, 50)[k], thick, 0.2):
                tussock(rng, draws, x, y, lie[int(y), int(x)] + rng.normal(0.0, 0.32), int(rng.integers(12, 20)), 140.0,
                        0.38 + 0.22 * up, 0.25 + 0.6 * up, 0.2)
        if name == "grass" and k == layers - 1:
            for x, y in places(rng, 26, 1.0 - thick, 0.15):
                cushion(rng, draws, x, y, rng.uniform(22.0, 40.0), np.array(RUST[rng.integers(2)]), 0.46, 0.75, 22)
        if k < layers - 1:
            color = shade(color, 0.9)
    return shrink(color), shrink(height)


def clouds_at(field, x, y):
    return field[int(y) % SIZE, int(x) % SIZE]


def mud():
    """Wet black peat: lumps lit from the upper left, flat films of water between them, a few drowned blades."""
    rng = np.random.default_rng(7304)
    lumps = clouds(rng, 16.0) * 0.75 + clouds(rng, 6.0) * 0.25
    water = np.clip((clouds(rng, 46.0) + 0.25 * clouds(rng, 12.0) - 0.74) * 9.0, 0.0, 1.0)
    slope = soft(lumps, 2.0) - np.roll(soft(lumps, 2.0), (7, 7), (0, 1))
    light = 0.4 - slope * 0.32 + 0.12 * (clouds(rng, 50.0) - 0.5)
    rim = soft(water, 4.0)
    inner = np.clip(water - np.roll(soft(water, 2.0), (9, 9), (0, 1)), 0.0, 1.0)  # the edge the light catches
    film = 0.62 + 0.14 * (clouds(rng, 70.0) - 0.5)
    light = light * (1.0 - water) + film * water
    light = light - 0.17 * np.clip(rim * (1.0 - water) * 2.5, 0.0, 1.0) + 0.24 * inner
    picture, height = canvas(light, np.clip(0.25 + 0.5 * lumps * (1.0 - water), 0.0, 1.0))
    draws = (ImageDraw.Draw(picture), ImageDraw.Draw(height))
    for x, y in places(rng, 70, 1.0 - water, 0.1):
        way = rng.uniform(0.0, math.tau)
        for _ in range(int(rng.integers(2, 6))):
            blade(draws, x * OVER, y * OVER, way + rng.normal(0.0, 0.5), rng.normal(0.0, 0.5),
                  rng.uniform(35.0, 90.0) * OVER, rng.uniform(1.8, 3.2) * OVER, rng.uniform(0.52, 0.72), 0.75)
    return shrink(picture), shrink(height), water


def sand():
    """Pale silt: smooth, with the wavering lines the water left as it went down, flat pebbles and drifted stems."""
    rng = np.random.default_rng(7305)
    across = np.arange(SIZE)[:, None] / SIZE
    step = (across * 4.0 + 1.5 * clouds(rng, 90.0) + 0.16 * clouds(rng, 16.0)) % 1.0
    mark = np.exp(-((step - 0.5) / 0.035) ** 2)
    under = np.exp(-((step - 0.43) / 0.06) ** 2)
    shown = np.clip((clouds(rng, 60.0) - 0.42) * 2.6, 0.0, 1.0)
    light = 0.52 + 0.14 * (clouds(rng, 45.0) - 0.5) + 0.05 * (clouds(rng, 5.0) - 0.5) + (0.13 * mark - 0.1 * under) * shown
    picture, height = canvas(light, 0.45 + 0.2 * clouds(rng, 30.0))
    draws = (ImageDraw.Draw(picture), ImageDraw.Draw(height))
    for x, y in places(rng, 40, np.clip((clouds(rng, 50.0) - 0.5) * 3.0, 0.0, 1.0), 0.06):
        long = rng.uniform(6.0, 17.0)
        for dx, dy, grow, tone, high in ((5, 6, 1.0, 0.33, 0.5), (0, 0, 1.0, 0.56, 0.75), (-2, -2, 0.6, 0.68, 0.85)):
            for ox in (-SIZE, 0, SIZE):
                for oy in (-SIZE, 0, SIZE):
                    box = [(x + dx + ox - long * grow) * OVER, (y + dy + oy - long * 0.65 * grow) * OVER,
                           (x + dx + ox + long * grow) * OVER, (y + dy + oy + long * 0.65 * grow) * OVER]
                    draws[0].ellipse(box, fill=int(255 * tone))
                    draws[1].ellipse(box, fill=int(255 * high))
    lie = clouds(rng, 140.0) * math.tau
    for x, y in places(rng, 34, clouds(rng, 60.0), 0.15):
        for _ in range(int(rng.integers(1, 5))):
            blade(draws, (x + rng.normal(0.0, 12.0)) * OVER, (y + rng.normal(0.0, 12.0)) * OVER,
                  lie[int(y), int(x)] + rng.normal(0.0, 0.25), rng.normal(0.0, 0.35), rng.uniform(50.0, 120.0) * OVER,
                  rng.uniform(1.8, 3.4) * OVER, rng.uniform(0.25, 0.38), 0.85)
    return shrink(picture), shrink(height)


def flat(name, light, height, color, depth, roughness):
    """A set of one hue (the ground shader takes only its light and shade)."""
    tone = fit_tones(light / light.mean())
    save(f"{TEXTURES}/{name}", np.clip(tone[..., None] * np.array(color), 0.0, 1.0) ** (1.0 / 2.2), height,
         relief(soft(height, 1.0), depth), 0.6 + 0.4 * np.clip(height * 1.6, 0.0, 1.0), roughness)
    print(f"{name}: spread {tone.std():.3f}")


def main():
    for name, broad, fine in (("grass", 0.5, 0.65), ("straw", 0.5, 0.6), ("moss", 0.6, 0.85)):
        color, height = growth(name)
        light = color.mean(axis=2) * (0.75 + 0.45 * np.clip(soft(height, 5.0), 0.0, 1.0))
        tone = drawn_tones(light, broad, fine)
        save(f"{TEXTURES}/{name}", painted(np.clip(color, 0.08, 1.0) ** 2.2, tone, 0.07), height,
             relief(soft(height, 0.9), 1.5), 0.5 + 0.5 * np.clip(height * 1.5, 0.0, 1.0), 0.95)
        print(f"{name}: spread {tone.std():.3f}")
    light, height, water = mud()
    flat("mud", light, height, MUD, 2.0, 0.6)
    light, height = sand()
    flat("sand", light, height, SILT, 1.4, 0.95)
    drawn, height, normal = stone("ancient", 2.3, 0.062, (1.04, 1.0, 0.86), 0.9, MOSS, 8.0, seed=7306)
    # Damp: darker stains that spread over the courses.
    damp = 1.0 - 0.14 * np.clip((clouds(np.random.default_rng(7307), 70.0) - 0.45) * 2.5, 0.0, 1.0)
    # The alpha of the ancients' stone is the glow of an engraving, and there is none.
    save(f"{TEXTURES}/hull", drawn * damp[..., None], np.zeros_like(height), normal,
         0.55 + 0.45 * np.clip(height * 1.6, 0.0, 1.0), 0.85)
    drawn, height, normal = stone("fieldstone", 2.2, 0.044, (1.02, 1.0, 0.87), 0.95, MOSS, 7.0, seed=7308)
    save(f"{TEXTURES}/rock", drawn, height, normal, 0.55 + 0.45 * np.clip(height * 1.6, 0.0, 1.0), 0.9)


if __name__ == "__main__":
    main()
