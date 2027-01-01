"""The ground and the stone of the Salt Waste. Drawn by code: `grass`, the crust of the sea floor (thin plates of salt
lying over grey silt, their torn edges lifted), `straw`, salt that has blistered, `moss`, damp silt with the rings
brine left as it dried, `mud`, grey salt under films of brine, and `sand`, coarse grit blown into ripples. From the
pictures of the Barren Fields (tools/textures/barren_fields, made on fal.ai): `hull`, the ancients' courses with salt in
the joints, and `rock`, salt rock in beds.

    uv run --with pillow --with numpy python tools/textures/salt_waste.py
"""

import math

import numpy as np
from PIL import ImageDraw

from kit import OVER, SIZE, around, canvas, clouds, drawn_tones, painted, relief, save, shrink, soft, stone

TEXTURES = "mods/core/level/salt_waste/textures"
SALT = (0.64, 0.63, 0.62)  # linear
DRY = np.array((1.0, 0.975, 0.945))  # hues, sRGB
DAMP = np.array((0.92, 0.955, 1.0))


def outline(rng, x, y, r, way, stretch, points, torn, crumbly=0.0):
    """The edge of a plate or a patch round (x, y): lumpy as a whole, longer along `way`, and with `crumbly` broken
    into ever smaller teeth."""
    turn = np.linspace(0.0, math.tau, points, endpoint=False) + rng.uniform(-0.4, 0.4, points) * math.tau / points
    radius = r * (1.0 + 0.22 * np.sin(2.0 * turn + rng.uniform(0.0, math.tau))
                  + 0.16 * np.sin(3.0 * turn + rng.uniform(0.0, math.tau)) + rng.normal(0.0, torn, points))
    edge = np.stack([np.cos(turn) * radius * stretch, np.sin(turn) * radius], axis=1)
    for _ in range(3 if crumbly else 0):
        ahead = np.roll(edge, -1, 0)
        run = ahead - edge
        middle = (edge + ahead) * 0.5 + np.stack([run[:, 1], -run[:, 0]], axis=1) * rng.normal(0.0, crumbly, (len(edge), 1))
        edge = np.stack([edge, middle], axis=1).reshape(-1, 2)
    c, s = math.cos(way), math.sin(way)
    return [(x + a * c - b * s, y + a * s + b * c) for a, b in edge]


def fill(draw, points, value, dx=0.0, dy=0.0):
    """One shape in light or height (0..1), drawn again past every edge it crosses."""
    moved = [((px + dx) * OVER, (py + dy) * OVER) for px, py in points]
    for ox, oy in around(moved):
        draw.polygon([(px + ox, py + oy) for px, py in moved], fill=int(255 * min(max(value, 0.0), 1.0)))


def slab(draws, points, tone, high, lift):
    """A thin plate lying on what is under it: its shade to the lower right, its edge to the upper left catching the
    light."""
    light, height = draws
    fill(light, points, tone - 0.21, 5.0 * lift, 7.0 * lift)
    fill(light, points, tone + 0.11, -1.6 * lift, -2.2 * lift)
    fill(light, points, tone)
    fill(height, points, high)


def plate(rng, draws, x, y, r, way, tone, high, lift):
    """A plate of salt with a crumbled edge, paler and darker in patches, its broken crumbs beside it."""
    points = outline(rng, x, y, r, way, 1.35, 13, 0.1, 0.17)
    slab(draws, points, tone, high, lift)
    for _ in range(rng.integers(2, 5)):
        fill(draws[0], outline(rng, x + rng.normal(0.0, r * 0.3), y + rng.normal(0.0, r * 0.22), r * rng.uniform(0.2, 0.45),
                               way, 1.5, 9, 0.16, 0.2), tone + rng.normal(0.0, 0.03))
    for _ in range(rng.integers(5, 14)):
        px, py = points[rng.integers(len(points))]
        crumb = outline(rng, px + rng.normal(0.0, 5.0), py + rng.normal(0.0, 5.0), rng.uniform(1.8, 4.5), way, 1.2, 6, 0.2)
        fill(draws[0], crumb, tone - 0.14, 1.5, 2.0)
        fill(draws[0], crumb, tone + 0.06)
        fill(draws[1], crumb, high)


def dome(draws, x, y, r, tone, high, rng):
    points = outline(rng, x, y, r, rng.uniform(0.0, math.tau), 1.15, 9, 0.12, 0.14)
    light, height = draws
    fill(light, points, tone - 0.13, r * 0.3, r * 0.38)
    fill(light, points, tone)
    fill(light, outline(rng, x - r * 0.18, y - r * 0.22, r * 0.55, 0.0, 1.1, 8, 0.12, 0.14), tone + 0.08)
    fill(height, points, high)
    fill(height, outline(rng, x, y, r * 0.55, 0.0, 1.0, 9, 0.05), min(high + 0.08, 1.0))


def places(rng, field, count, threshold):
    """Spots where `field` (0..1) is over `threshold`."""
    out = []
    while len(out) < count:
        x, y = rng.uniform(0.0, SIZE, 2)
        if field[int(y), int(x)] > threshold:
            out.append((x, y))
    return out


def grains(rng, draws, field, clumps, per, reach, size, tone, high):
    """Broken salt lying in little drifts."""
    for x, y in places(rng, field, clumps, 0.5):
        for _ in range(rng.integers(*per)):
            gx, gy = x + rng.normal(0.0, reach), y + rng.normal(0.0, reach * 0.6)
            r = rng.uniform(*size)
            points = outline(rng, gx, gy, r, rng.uniform(0.0, math.tau), 1.3, 6, 0.18)
            fill(draws[0], points, tone - 0.18, r * 0.55, r * 0.7)
            fill(draws[0], points, tone + rng.normal(0.0, 0.05))
            fill(draws[1], points, high)


def ripples(rng, count, way, bend):
    """Soft waves the wind leaves, -1..1: `count` of them across the tile, their crests bent."""
    v, u = np.mgrid[0:SIZE, 0:SIZE] / SIZE
    kx, ky = round(count * math.cos(way)), round(count * math.sin(way))
    phase = math.tau * (kx * u + ky * v) + (clouds(rng, 70.0) - 0.5) * bend + (clouds(rng, 22.0) - 0.5) * bend * 0.35
    return np.sin(phase + 0.45 * np.sin(phase))


def ground(rng, base, marks=0.05):
    return base + marks * (clouds(rng, 30.0) - 0.5) + 0.035 * (clouds(rng, 2.5) - 0.5)


def crust(rng):
    """Great thin plates of salt, lapping over one another in drifts; bare silt with the wind's ripples between."""
    lie = clouds(rng, 140.0)
    wave = ripples(rng, 15, 1.1, 7.0) * np.clip((clouds(rng, 90.0) - 0.35) * 2.2, 0.0, 1.0)
    base = ground(rng, 0.44 + 0.045 * wave, 0.11)
    color, height = canvas(base, 0.26 + 0.05 * wave + 0.05 * clouds(rng, 5.0))
    draws = (ImageDraw.Draw(color), ImageDraw.Draw(height))
    # Old crust, worn into the silt: no more than a paler stain with a ragged edge.
    for x, y in places(rng, lie, 44, 0.44):
        points = outline(rng, x, y, rng.uniform(40.0, 95.0), rng.normal(0.4, 0.4), 1.4, 13, 0.14, 0.22)
        fill(draws[0], points, 0.51 + rng.normal(0.0, 0.025))
        fill(draws[1], points, 0.34)
    for x, y in places(rng, lie, 34, 0.55):
        r = rng.uniform(30.0, 72.0)
        way = rng.normal(0.4, 0.4)
        plate(rng, draws, x, y, r, way, 0.62 + rng.normal(0.0, 0.035), 0.52, 1.2)
        if rng.random() < 0.4:
            # A piece of the next layer still on it.
            plate(rng, draws, x + rng.normal(0.0, r * 0.3), y + rng.normal(0.0, r * 0.25), r * 0.4,
                  way + rng.normal(0.0, 0.4), 0.69 + rng.normal(0.0, 0.025), 0.64, 0.9)
    for x, y in places(rng, clouds(rng, 55.0), 18, 0.62):
        for _ in range(rng.integers(4, 10)):
            dome(draws, x + rng.normal(0.0, 22.0), y + rng.normal(0.0, 16.0), rng.uniform(3.5, 9.0), 0.64, 0.6, rng)
    grains(rng, draws, clouds(rng, 40.0), 80, (4, 12), 16.0, (1.8, 4.2), 0.68, 0.55)
    return shrink(color), shrink(height)


def blisters(rng):
    """Salt that has grown out of the ground: small domes crowding in drifts, smooth floor between."""
    lie = clouds(rng, 100.0)
    color, height = canvas(ground(rng, 0.49 + 0.08 * (lie - 0.5), 0.11), 0.28 + 0.1 * lie)
    draws = (ImageDraw.Draw(color), ImageDraw.Draw(height))
    for x, y in places(rng, lie, 40, 0.5):
        points = outline(rng, x, y, rng.uniform(40.0, 90.0), rng.uniform(0.0, math.tau), 1.25, 13, 0.14, 0.2)
        fill(draws[0], points, 0.55 + rng.normal(0.0, 0.02))
        fill(draws[1], points, 0.4)
    for x, y in places(rng, lie, 56, 0.55):
        for _ in range(rng.integers(6, 18)):
            r = rng.uniform(6.0, 20.0)
            dome(draws, x + rng.normal(0.0, 38.0), y + rng.normal(0.0, 30.0), r, 0.61 + rng.normal(0.0, 0.03),
                 0.48 + r * 0.007, rng)
    grains(rng, draws, lie, 90, (3, 9), 18.0, (2.0, 4.5), 0.68, 0.52)
    return shrink(color), shrink(height)


def rings(rng):
    """Damp silt: darker stains where brine still stands under it, each with the pale line it left as it drew back."""
    color, height = canvas(ground(rng, 0.56, 0.11), 0.45 + 0.08 * clouds(rng, 12.0))
    draws = (ImageDraw.Draw(color), ImageDraw.Draw(height))
    for x, y in places(rng, clouds(rng, 80.0), 24, 0.48):
        r = rng.uniform(38.0, 105.0)
        seed = rng.integers(1 << 30)
        way = rng.uniform(0.0, math.tau)
        # The same edge drawn smaller again: the pale line, then the stain inside it.
        for k, (share, tone) in enumerate(((1.0, 0.65), (0.94, 0.51), (0.68, 0.46))):
            points = outline(np.random.default_rng(seed), x + k * r * 0.03, y + k * r * 0.025, r * share, way, 1.35, 15,
                             0.07, 0.15)
            fill(draws[0], points, tone + rng.normal(0.0, 0.012))
            fill(draws[1], points, 0.5 - k * 0.05)
    grains(rng, draws, clouds(rng, 40.0), 44, (3, 9), 20.0, (2.0, 4.0), 0.7, 0.58)
    return shrink(color), shrink(height)


def brine(rng):
    """Grey salt that has not dried: still films in the low places, a white lip round each, crumbs of crust between."""
    low = clouds(rng, 55.0) * 0.75 + clouds(rng, 16.0) * 0.25
    color, height = canvas(ground(rng, 0.6, 0.14), 0.5 + 0.1 * clouds(rng, 8.0))
    draws = (ImageDraw.Draw(color), ImageDraw.Draw(height))
    for x, y in places(rng, clouds(rng, 60.0), 44, 0.4):
        plate(rng, draws, x, y, rng.uniform(20.0, 52.0), rng.uniform(0.0, math.tau), 0.65 + rng.normal(0.0, 0.03), 0.6, 0.9)
    grains(rng, draws, clouds(rng, 30.0), 60, (4, 10), 16.0, (2.0, 4.0), 0.72, 0.65)
    light, height = shrink(color), shrink(height)
    wet = np.clip((0.44 - low) * 14.0, 0.0, 1.0)
    lip = np.clip(1.0 - np.abs(low - 0.455) * 55.0, 0.0, 1.0)
    # A film mirrors the sky: one calm dark tone with a broad slow gleam.
    light = light * (1.0 - wet) + (0.31 + 0.07 * clouds(rng, 30.0)) * wet
    light = light * (1.0 - lip) + 0.76 * lip
    return light, np.clip(height * (1.0 - wet) + 0.18 * wet + 0.15 * lip, 0.0, 1.0), wet


def grit(rng):
    """Coarse salt blown into ripples, with the bigger crumbs lying in drifts on them."""
    wave = ripples(rng, 11, 0.9, 8.0)
    color, height = canvas(ground(rng, 0.52 + 0.055 * wave, 0.08), 0.35 + 0.16 * wave)
    draws = (ImageDraw.Draw(color), ImageDraw.Draw(height))
    field = clouds(rng, 45.0)
    grains(rng, draws, field, 210, (5, 14), 22.0, (2.5, 6.0), 0.63, 0.6)
    grains(rng, draws, field, 34, (2, 5), 24.0, (6.0, 12.0), 0.64, 0.75)
    return shrink(color), shrink(height)


def tone_of(light, height, broad, fine):
    return drawn_tones(light * (0.82 + 0.36 * np.clip(soft(height, 4.0), 0.0, 1.0)), broad, fine, 14.0)


def flat_set(name, light, height, mean, damp, roughness, broad, fine, depth):
    """A set of the ground: `damp` (0..1 a pixel) how cold its hue is, `mean` its linear colour."""
    damp = damp[..., None]
    hues = DRY * (1.0 - damp) + DAMP * damp
    mean = np.asarray(mean)
    albedo = painted(hues ** 2.2, tone_of(light, height, broad, fine), mean.mean())
    albedo = np.clip(albedo * (mean / mean.mean()) ** (1.0 / 2.2), 0.0, 1.0)
    save(f"{TEXTURES}/{name}", albedo, height, relief(soft(height, 1.2), depth),
         0.72 + 0.28 * np.clip(height * 1.5, 0.0, 1.0), roughness)
    print(f"{name}: spread {tone_of(light, height, broad, fine).std():.3f}")


def pale(light, middle=0.55):
    """The cold of a drawing of the ground: what lies low is damper than what stands out."""
    return np.clip((middle - soft(light, 5.0)) * 5.0 + 0.35, 0.0, 1.0)


def main():
    light, height = crust(np.random.default_rng(8101))
    flat_set("grass", light, height, (0.4, 0.4, 0.4), pale(light, 0.52), 0.86, 1.5, 1.6, 2.1)
    light, height = blisters(np.random.default_rng(8301))
    flat_set("straw", light, height, (0.53, 0.54, 0.564), pale(light), 0.75, 1.25, 1.3, 1.9)
    light, height = rings(np.random.default_rng(8201))
    flat_set("moss", light, height, (0.244, 0.257, 0.29), pale(light), 0.7, 1.15, 1.2, 1.6)
    light, height, wet = brine(np.random.default_rng(8401))
    flat_set("mud", light, height, (0.19, 0.212, 0.254), np.maximum(pale(light, 0.55), wet), 0.55, 1.0, 1.0, 2.0)
    light, height = grit(np.random.default_rng(8501))
    flat_set("sand", light, height, (0.358, 0.354, 0.358), pale(light, 0.5), 0.72, 1.0, 1.1, 1.8)
    courses()
    beds()


def courses():
    rng = np.random.default_rng(8601)
    drawn, height, normal = stone("ancient", 2.2, 0.13, (1.07, 1.0, 0.92), 0.5, SALT, 8.0, seed=8602)
    # Salt has crept out of the joints and lies along them.
    joint = np.clip((0.42 - soft(height, 2.5)) * 5.0, 0.0, 1.0) * np.clip(clouds(rng, 25.0) * 1.7 - 0.25, 0.0, 1.0)
    linear = drawn ** 2.2
    linear = linear + (np.array(SALT) * 0.55 * (0.8 + 0.4 * clouds(rng, 2.0))[..., None] - linear) * joint[..., None]
    drawn = np.clip(linear * 0.13 / linear.mean(), 0.0, 1.0) ** (1.0 / 2.2)
    # The alpha of the ancients' stone is the glow of an engraving, and there is none.
    save(f"{TEXTURES}/hull", drawn, np.zeros_like(height), normal, 0.55 + 0.45 * np.clip(height * 1.6, 0.0, 1.0), 0.9)


def beds():
    """Salt rock laid down in beds: white, grey and a dirty ochre, thick and thin, over the old stone's breaks."""
    rng = np.random.default_rng(8701)
    drawn, height, _ = stone("fieldstone", 1.9, 0.32, (1.0, 0.99, 0.98), 0.45, SALT, 6.0, seed=8702)
    v = np.mgrid[0:SIZE, 0:SIZE][0] / SIZE + 0.028 * (clouds(rng, 80.0) - 0.5) + 0.01 * (clouds(rng, 18.0) - 0.5)
    wave = lambda n, at: np.sin(math.tau * n * v + at)
    tone = 0.55 * wave(3, 0.4) + 0.35 * wave(7, 1.9) + 0.18 * wave(13, 4.0)
    ochre = np.clip((wave(2, 2.6) + 0.4 * wave(5, 0.9) - 0.55) * 2.0, 0.0, 1.0)[..., None]
    # Where one bed ends the next stands out over it.
    step = np.clip((wave(7, 1.9) + 0.6 * wave(3, 0.4)) * 2.5, -1.0, 1.0)
    linear = drawn ** 2.2 * (1.0 + 0.2 * np.tanh(tone * 1.8))[..., None]
    linear = linear * (1.0 - ochre + ochre * np.array((1.08, 0.94, 0.76)))
    linear *= 0.32 / linear.mean()
    height = np.clip(height * 0.72 + 0.14 + 0.14 * step, 0.0, 1.0)
    save(f"{TEXTURES}/rock", np.clip(linear, 0.0, 1.0) ** (1.0 / 2.2), height, relief(soft(height, 1.2), 3.0),
         0.6 + 0.4 * np.clip(height * 1.6, 0.0, 1.0), 0.84)


if __name__ == "__main__":
    main()
