"""Builds the pieces of the Threshold, the broken station of the ancients over the black hole.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/threshold_blocks.py

It takes the options of level_blocks.py (--only, --no-verify), and it is level_blocks.py that validates and exports:
this file only brings its own catalogue. The contract is docs/level-blocks.md. No piece has ground of its own: the
plan (mods/core/threshold_plan.gd) lays the decks and mods/core/threshold_land_dress.gd sets every piece.

- what hangs under the decks: ribs, a keel, trusses, pylons, broken plates, chains;
- the rim: parapets, posts, a chain fence;
- the halls and the ways: walls with blind arches, broken and slit walls, gates, columns, a dais, a sealed door;
- the guards, faceless: standing, kneeling, broken, a fallen head;
- lamps, cut stone lying about, floor inlays, chains the size of a house, bells;
- the dock's landing ring and mast, the gatehouse of the anchor;
- the great things that stand once (threshold_giant_blocks.py).
"""

import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import level_blocks as lb  # noqa: E402
import threshold_giant_blocks as giants  # noqa: E402
import threshold_kit_blocks as kit  # noqa: E402

DEFAULT_OUT = "mods/core/level/threshold"
TAU = math.tau

# Grey-blue stone and old dark metal, quiet; the only warm things are what little light is left.
lb.MATERIALS.update({
    "th_stone": ((0.17, 0.185, 0.22), 0.0, False),
    "th_pale": ((0.29, 0.295, 0.315), 0.0, False),
    "th_dark": ((0.105, 0.112, 0.14), 0.0, False),
    "th_metal": ((0.13, 0.117, 0.11), 0.0, False),
    "th_rust": ((0.15, 0.095, 0.07), 0.0, False),
    "th_void": ((0.012, 0.012, 0.018), 0.0, False),
    "th_ember": ((1.0, 0.45, 0.13), 2.2, False),
    "th_slit": ((0.9, 0.5, 0.24), 0.9, False),
    "th_line": ((0.36, 0.29, 0.22), 0.0, False),  # old gilt let into the floor
    "th_far": ((0.13, 0.117, 0.11), 0.0, False),  # a tether: the game fades it out towards the hole
})


def wear(m, ground, seed, moss=0.0):
    """Colour in the vertex colours: broad noise, soot in the hollows below, pale dust on what faces the sky."""
    if m.empty():
        return
    xs = np.array([v[0] for v in m.v])
    ys = np.array([v[1] for v in m.v])
    zs = np.array([v[2] for v in m.v])
    broad = lb.value_noise(seed, xs + ys * 0.7, zs - ys * 0.5, 4.0)
    fine = lb.value_noise(seed + 1, xs * 1.3 + ys, zs * 1.3 - ys, 1.1)
    for i, (x, y, z) in enumerate(m.v):
        k = 0.8 + 0.22 * float(broad[i]) + 0.14 * float(fine[i])
        if y < 0.0:  # under the decks it is darker the deeper it hangs
            k *= max(0.45, 1.0 + y * 0.03)
        r, g, b = (c * k for c in m.col[i])
        m.col[i] = (min(max(r, 0.0), 1.0), min(max(g, 0.0), 1.0), min(max(b, 0.0), 1.0))


def flat(f):
    return np.zeros((f.d * 10 + 1, f.w * 10 + 1))


def piece(build):
    """A builder that only adds props: the ground of every piece is level and unused."""
    def made(f, p):
        build(p, p.rng)
        return flat(f)
    return made


# ---------------------------------------------------------------------------------------------------------
# Under the decks. Origin at the deck's height; +z looks away from the deck.
# ---------------------------------------------------------------------------------------------------------

def under_rib(depth, broken=False):
    """A great curved rib coming out from under the rim and bending in again towards the deck's middle."""
    def build(p, rng):
        m = p.decor
        pts, radii = [], []
        for k in range(12):
            t = k / 11.0
            if broken and t > 0.72:
                break
            a = t * math.pi * 0.62
            pts.append((rng.uniform(-0.15, 0.15), -1.4 - depth * math.sin(a), 0.4 - depth * 0.55 * (1 - math.cos(a))))
            radii.append(1.25 - 0.8 * t)
        lb.sweep(m, pts, radii, 6, "th_dark", rot=math.pi / 6, rng=rng)
        for k in range(2, len(pts) - 1, 3):  # pale collars round it
            a, b = np.array(pts[k]), np.array(pts[k + 1])
            d = (b - a) / np.linalg.norm(b - a)
            lb.sweep(m, [a - d * 0.3, a + d * 0.3], [radii[k] * 1.3] * 2, 8, "th_stone", rng=rng)
        kit.stone(m, rng, -1.9, 1.9, -2.6, -0.5, -1.4, 0.7, "th_stone", bevel=0.3, chips=2)
    return piece(build)


def under_keel(p, rng):
    """The keel of a great deck: stepped masses of stone narrowing to a point far below, bound with metal."""
    m = p.decor
    y = -1.6
    half = 9.0
    step = 0
    while half > 1.2:
        h = 3.0 + step * 0.5
        kit.stone(m, rng, -half, half, y - h, y, -half * 0.8, half * 0.8, "th_dark" if step % 2 else "th_stone",
                  bevel=0.7, chips=4, taper=-0.0, yaw=step * 0.19)
        for k in range(4):
            a = TAU * k / 4 + step * 0.19
            x, z = half * 0.9 * math.cos(a), half * 0.72 * math.sin(a)
            lb.sweep(m, [(x, y, z), (x * 0.55, y - h - 1.6, z * 0.55)], [0.34, 0.24], 5, "th_metal", rng=rng)
        y -= h - 0.2
        half *= 0.66
        step += 1
    lb.sweep(m, [(0, y, 0), (0.4, y - 8.0, -0.3)], [1.1, 0.15], 6, "th_metal", rng=rng)


def under_truss(p, rng):
    """A girder of old metal slung under a way: two chords and the braces between them, one broken."""
    m = p.decor
    for z in (-2.6, 2.6):
        lb.sweep(m, [(-5.0, -1.3, z), (5.0, -1.3, z)], [0.3, 0.3], 4, "th_metal", rot=math.pi / 4, rng=rng)
        lb.sweep(m, [(-5.0, -4.6, z * 0.8), (-1.5, -5.0, z * 0.8), (1.5, -5.0, z * 0.8), (5.0, -4.6, z * 0.8)],
                 [0.24] * 4, 4, "th_metal", rot=math.pi / 4, rng=rng)
        for k in range(5):
            x = -4.4 + k * 2.2
            lb.sweep(m, [(x, -1.3, z), (x, -4.8, z * 0.8)], [0.16, 0.16], 4, "th_metal", rng=rng)
            if k < 4 and not (k == 2 and z > 0):
                lb.sweep(m, [(x, -1.3, z), (x + 2.2, -4.8, z * 0.8)], [0.11, 0.11], 4, "th_rust", rng=rng)
    for x in (-4.4, 0.0, 4.4):
        lb.sweep(m, [(x, -4.8, -2.1), (x, -4.8, 2.1)], [0.15, 0.15], 4, "th_metal", rng=rng)
    kit.stone(m, rng, -1.2, 1.2, -2.4, -0.9, -3.0, 3.0, "th_dark", bevel=0.25, chips=2)


def under_pylon(p, rng):
    """A long spur hanging straight down from a deck, tapering, with collars and a cold lamp that went out."""
    m = p.decor
    y, r = -1.2, 2.6
    for k in range(4):
        h = 6.0 - k * 0.4
        kit.drum(m, rng, 0.0, 0.0, y - h, y, r * (0.78 - 0.02 * k), 8, "th_dark" if k % 2 else "th_stone", flute=0.14,
                 bevel=0.5, taper=-0.18)
        kit.drum(m, rng, 0.0, 0.0, y - 0.9, y + 0.1, r, 8, "th_stone", flute=0.04, bevel=0.3)
        y -= h
        r *= 0.72
    lb.sweep(m, [(0, y, 0), (0, y - 5.0, 0)], [r, 0.1], 6, "th_metal", rng=rng)


def under_plates(p, rng):
    """Broken plates and blocks still clinging under a rim: the deck has a thickness and a torn belly."""
    m = p.decor
    for _ in range(11):
        x, z = rng.uniform(-4.2, 4.2), rng.uniform(-2.6, 0.2)
        w, h = rng.uniform(1.4, 3.6), rng.uniform(1.2, 4.2) * (1.0 + z * 0.1)
        kit.stone(m, rng, x - w / 2, x + w / 2, -1.6 - h, -1.0, z - w * 0.35, z + w * 0.35,
                  "th_dark" if rng.uniform() < 0.6 else "th_stone", bevel=0.25, chips=3,
                  yaw=rng.uniform(-0.4, 0.4), taper=-0.0)
    for _ in range(4):
        x = rng.uniform(-4.0, 4.0)
        lb.sweep(m, [(x, -2.0, -0.4), (x + rng.uniform(-1, 1), -4.0 - rng.uniform(0, 4), rng.uniform(-0.6, 1.2))],
                 [0.14, 0.09], 4, "th_rust", rng=rng)


def under_chain(p, rng):
    """A chain torn off, hanging from the rim into nothing."""
    m = p.decor
    kit.stone(m, rng, -0.9, 0.9, -2.2, -0.9, -0.6, 0.7, "th_metal", bevel=0.2)
    y = -1.6
    for k in range(7):
        kit.link(m, (0.0, y - 1.1, 0.5), 2.6, 1.5, 0.42, yaw=(k % 2) * math.pi / 2, rng=rng)
        y -= 1.75
    kit.link(m, (0.3, y - 0.8, 0.5), 2.6, 1.5, 0.42, yaw=0.6, rng=rng, broken=0.3)


# ---------------------------------------------------------------------------------------------------------
# The rim of a deck: low, so that it reads where the deck ends and a shot goes over it.
# ---------------------------------------------------------------------------------------------------------

def parapet(broken):
    def build(p, rng):
        spots = (-2.6, 0.0, 2.6) if not broken else (-2.6, 2.6)
        for k, x in enumerate(spots):
            with kit.Mass(p) as m:
                tall = 1.15 if not broken else (1.0 if k == 0 else 0.6)
                kit.stone(m, rng, x - 1.15, x + 1.15, 0.0, tall - 0.3, -0.34, 0.34, "th_stone", bevel=0.1, chips=2)
                if not broken or k == 0:
                    # A coping of two stones, neither as pale nor as level as the other: a single slab reads as a bench.
                    cut = x + rng.uniform(-0.5, 0.5)
                    for x0, x1 in ((x - 1.25, cut - 0.05), (cut + 0.05, x + 1.25)):
                        kit.stone(m, rng, x0, x1, tall - 0.3, tall - rng.uniform(0.0, 0.09), -0.45, 0.45,
                                  "th_pale", bevel=0.11, chips=3, tint=rng.uniform(0.68, 0.86))
        if broken:
            kit.rubble(p.decor, rng, 0.2, 0.3, 5, 1.6, 0.7, "th_stone")
    return piece(build)


def post(p, rng):
    with kit.Mass(p) as m:
        kit.stone(m, rng, -0.55, 0.55, 0.0, 0.35, -0.55, 0.55, "th_stone", bevel=0.1)
        kit.stone(m, rng, -0.34, 0.34, 0.35, 1.5, -0.34, 0.34, "th_dark", bevel=0.08, taper=0.12)
        kit.stone(m, rng, -0.46, 0.46, 1.5, 1.82, -0.46, 0.46, "th_pale", bevel=0.1)
        lb.icosphere(m, (0.0, 1.9, 0.0), 0.14, "th_ember", rng, jitter=0.2)


def chain_fence(p, rng):
    for x in (-3.4, 3.4):
        with kit.Mass(p) as m:
            kit.stone(m, rng, x - 0.4, x + 0.4, 0.0, 1.3, -0.4, 0.4, "th_stone", bevel=0.1, chips=2, taper=0.15)
    kit.chain(p.decor, (-3.3, 1.15, 0.0), (3.3, 1.15, 0.0), 0.55, sag=0.65, rng=rng)


# ---------------------------------------------------------------------------------------------------------
# Walls, gates, columns. Walls run along x; their good face is +z.
# ---------------------------------------------------------------------------------------------------------

def _pilaster(m, rng, x, height):
    kit.stone(m, rng, x - 0.8, x + 0.8, 0.0, 0.7, -0.95, 0.95, "th_stone", bevel=0.14)
    kit.stone(m, rng, x - 0.55, x + 0.55, 0.7, height - 0.55, -0.7, 0.7, "th_stone", bevel=0.14, chips=2)
    kit.stone(m, rng, x - 0.75, x + 0.75, height - 0.55, height, -0.9, 0.9, "th_pale", bevel=0.14, chips=1)


def wall_arches(p, rng):
    """Three blind arches between pilasters, a heavy cornice over them."""
    with kit.Mass(p) as m:
        for x in (-7.2, -2.4, 2.4, 7.2):
            _pilaster(m, rng, x, 6.4)
        for x in (-4.8, 0.0, 4.8):
            # The back of the niche, then the arch of wedge stones standing out before it.
            kit.courses(m, rng, x - 1.85, x + 1.85, 0.0, 6.0, -0.45, 0.05, "th_dark", run=1.9, rise=1.2, tint=0.9)
            kit.stone(m, rng, x - 1.75, x + 1.75, 0.0, 0.45, 0.0, 0.75, "th_pale", bevel=0.1)
            for s in (-1.0, 1.0):
                kit.stone(m, rng, x + s * 1.6 - 0.3, x + s * 1.6 + 0.3, 0.45, 3.5, -0.2, 0.55, "th_stone", chips=1)
            kit.voussoirs(m, rng, x, 3.5, 1.3, 1.95, -0.2, 0.55, 0.0, 180.0, 7, "th_pale")
            kit.courses(m, rng, x - 1.85, x + 1.85, 5.45, 6.4, -0.45, 0.45, "th_stone", run=1.5, rise=0.95)
        kit.courses(m, rng, -7.9, 7.9, 6.4, 7.2, -0.75, 0.75, "th_pale", run=2.6, rise=0.8, jut=0.1)
        kit.courses(m, rng, -7.6, 7.6, 7.2, 7.8, -0.55, 0.55, "th_stone", run=3.0, rise=0.6,
                    skip=lambda x, y: 1.0 < x < 4.5)


def wall_broken(p, rng):
    """A wall that has lost its upper half in a great bite."""
    top = [6.8, 6.8, 5.6, 4.4, 2.2, 1.1, 1.1, 2.2, 3.3, 5.0]
    with kit.Mass(p) as m:
        for k in range(10):
            x0 = -8.0 + k * 1.6
            h = top[k]
            kit.courses(m, rng, x0, x0 + 1.6, 0.0, h, -0.6, 0.6, "th_stone", run=1.7, rise=1.1, jut=0.1)
    with kit.Mass(p) as m:
        _pilaster(m, rng, -7.6, 7.6)
    kit.rubble(p.decor, rng, 0.6, 1.8, 12, 2.6, 1.2, "th_stone")
    kit.rubble(p.decor, rng, 0.2, -1.8, 8, 2.2, 0.9, "th_dark")


def wall_slit(p, rng):
    """A thick wall with one tall narrow window, the light of something still burning behind."""
    for s in (-1.0, 1.0):
        with kit.Mass(p) as m:
            x0, x1 = (-8.0, -0.55) if s < 0 else (0.55, 8.0)
            kit.courses(m, rng, x0, x1, 0.0, 7.6, -0.8, 0.8, "th_stone", run=2.5, rise=1.25)
            kit.stone(m, rng, 0.55 * s - 0.3, 0.55 * s + 0.3, 0.0, 7.6, -1.0, 1.0, "th_dark", bevel=0.14, chips=1)
            for x in (5.4 * s,):
                kit.stone(m, rng, x - 0.6, x + 0.6, 0.0, 5.4, 0.6, 1.5, "th_stone", bevel=0.16, taper=0.0,
                          lean=(0.0, -0.45))
    with kit.Mass(p) as m:
        kit.stone(m, rng, -0.6, 0.6, 0.0, 1.0, -0.8, 0.8, "th_dark", bevel=0.14)
    kit.stone(p.aerial, rng, -0.34, 0.34, 1.0, 6.6, -0.16, 0.16, "th_slit", bevel=0.05, chips=0)
    kit.courses(p.aerial, rng, -8.0, 8.0, 7.6, 8.3, -0.95, 0.95, "th_pale", run=2.8, rise=0.7)
    kit.voussoirs(p.aerial, rng, 0.0, 6.4, 0.7, 1.5, 0.75, 1.15, 0.0, 180.0, 5, "th_pale")


def gate_arch(p, rng):
    """Two piers and a broken arch over a way: what walks goes under it."""
    for s in (-1.0, 1.0):
        with kit.Mass(p) as m:
            x = s * 7.6
            kit.stone(m, rng, x - 1.35, x + 1.35, 0.0, 1.1, -1.5, 1.5, "th_stone", bevel=0.2, chips=2)
            kit.courses(m, rng, x - 1.05, x + 1.05, 1.1, 8.4, -1.15, 1.15, "th_stone", run=2.1, rise=1.45)
            kit.stone(m, rng, x - 1.3, x + 1.3, 8.4, 9.2, -1.4, 1.4, "th_pale", bevel=0.18, chips=2)
    # The arch over them, one stretch fallen out of it.
    kit.voussoirs(p.aerial, rng, 0.0, 9.2, 6.4, 8.3, -0.9, 0.9, 0.0, 180.0, 15, "th_stone", skip=(9, 10))
    kit.voussoirs(p.aerial, rng, 0.0, 9.2, 8.3, 8.8, -1.1, 1.1, 0.0, 180.0, 15, "th_pale", skip=(8, 9, 10, 11))
    kit.chain(p.decor, (-4.6, 13.6, 0.0), (-4.2, 7.4, 0.3), 0.8, rng=rng, torn=True)
    kit.chain(p.decor, (5.6, 12.0, 0.2), (5.9, 8.8, 0.2), 0.8, rng=rng, torn=True)


def column(p, rng):
    with kit.Mass(p) as m:
        kit.stone(m, rng, -1.35, 1.35, 0.0, 0.6, -1.35, 1.35, "th_stone", bevel=0.16, chips=2)
        kit.drum(m, rng, 0.0, 0.0, 0.6, 1.1, 1.15, 10, "th_pale", flute=0.02)
        y = 1.1
        for k in range(4):
            kit.drum(m, rng, rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05), y, y + 1.55, 0.9 - 0.02 * k, 9,
                     "th_stone", flute=0.14)
            y += 1.6
        kit.drum(m, rng, 0.0, 0.0, y, y + 0.45, 1.15, 10, "th_pale", flute=0.02)
        kit.stone(m, rng, -1.25, 1.25, y + 0.45, y + 1.1, -1.25, 1.25, "th_stone", bevel=0.16, chips=2)


def column_stump(p, rng):
    with kit.Mass(p) as m:
        kit.stone(m, rng, -1.35, 1.35, 0.0, 0.55, -1.35, 1.35, "th_stone", bevel=0.16, chips=3)
        kit.drum(m, rng, 0.0, 0.0, 0.55, 1.6, 1.0, 9, "th_stone", flute=0.14)
        kit.drum(m, rng, 0.08, -0.05, 1.6, 2.35, 0.92, 9, "th_stone", flute=0.14, lean=(0.12, 0.0), taper=0.12)
    kit.rubble(p.decor, rng, 1.6, 1.0, 5, 1.4, 0.7, "th_stone")


def anchor_stump(tall):
    """A thick stump of stone on the deck of the anchor: cover against what comes from there."""
    def build(p, rng):
        with kit.Mass(p) as m:
            kit.stone(m, rng, -2.3, 2.3, 0.0, 0.5, -2.3, 2.3, "th_pale", bevel=0.16, chips=4)
            kit.drum(m, rng, 0.0, 0.0, 0.5, 1.9, 1.85, 10, "th_stone", flute=0.12, bevel=0.2)
            kit.drum(m, rng, 0.1, -0.06, 1.9, tall, 1.7, 10, "th_stone", flute=0.14, bevel=0.3, taper=0.1,
                     lean=(0.16, 0.05))
        kit.rubble(p.decor, rng, 2.4, 1.0, 6, 1.4, 0.8, "th_stone")
    return piece(build)


def column_fallen(p, rng):
    """The drums of a column where they rolled."""
    x = -3.6
    for k, (w, off) in enumerate(((1.9, 0.0), (1.9, 0.15), (1.6, 0.7), (1.2, 1.5))):
        with kit.Mass(p) as m:
            z = off + rng.uniform(-0.15, 0.15)
            yaw = off * 0.25
            a = (x, 0.86, z)
            b = (x + w * math.cos(yaw), 0.86, z + w * math.sin(yaw))
            lb.sweep(m, [a, b], [0.88, 0.86], 11, "th_stone", rot=rng.uniform(0, 1), rng=rng)
        x += w + 0.25
    kit.rubble(p.decor, rng, 3.4, -1.0, 6, 1.4, 0.8, "th_stone")


def buttress(p, rng):
    """A great stepped buttress with nothing left to hold."""
    with kit.Mass(p) as m:
        kit.stone(m, rng, -1.4, 1.4, 0.0, 2.4, -2.6, 2.2, "th_stone", bevel=0.24, chips=3)
    with kit.Mass(p) as m:
        kit.stone(m, rng, -1.1, 1.1, 2.4, 5.2, -2.5, 0.8, "th_stone", bevel=0.22, chips=2, lean=(0.0, -0.1))
    with kit.Mass(p) as m:
        kit.stone(m, rng, -0.85, 0.85, 5.2, 9.0, -2.55, -0.7, "th_dark", bevel=0.2, chips=2, lean=(0.0, -0.35),
                  taper=0.1)
    kit.stone(p.aerial, rng, -1.05, 1.05, 9.0, 9.6, -3.3, -0.8, "th_pale", bevel=0.14, chips=2)


def dais(p, rng):
    """A platform of three steps with a broken altar: something was kept here."""
    for k, half in enumerate((5.0, 4.0, 3.0)):
        with kit.Mass(p) as m:
            y0, y1 = 0.45 * k, 0.45 * (k + 1)
            kit.stone(m, rng, -half - 1.0, half + 1.0, y0, y1, -half, half, "th_stone" if k < 2 else "th_pale",
                      bevel=0.14, chips=4)
    with kit.Mass(p) as m:
        kit.stone(m, rng, -1.7, 1.7, 1.35, 2.3, -0.7, 0.7, "th_dark", bevel=0.14, chips=2)
        kit.stone(m, rng, -2.0, 0.3, 2.3, 2.62, -0.9, 0.9, "th_pale", bevel=0.1, chips=2)
    kit.stone(p.decor, rng, 1.0, 2.9, 1.35, 1.75, 0.4, 1.9, "th_pale", bevel=0.1, chips=3, yaw=0.5)


def door_sealed(p, rng):
    """A door of one slab between two piers, bound with metal, at the head of three steps: it was never opened."""
    for k in range(3):
        with kit.Mass(p) as m:
            kit.stone(m, rng, -6.0 + k * 0.5, 6.0 - k * 0.5, 0.45 * k, 0.45 * (k + 1), -1.6, 3.2 - k * 0.75,
                      "th_stone", bevel=0.12, chips=3)
    for s in (-1.0, 1.0):
        with kit.Mass(p) as m:
            x = s * 3.9
            kit.courses(m, rng, x - 1.1, x + 1.1, 1.35, 8.4, -1.6, 0.6, "th_stone", run=2.2, rise=1.4)
            kit.stone(m, rng, x - 1.35, x + 1.35, 8.4, 9.3, -1.8, 0.8, "th_pale", bevel=0.18, chips=2)
    with kit.Mass(p) as m:
        kit.stone(m, rng, -2.8, 2.8, 1.35, 7.4, -1.3, -0.5, "th_dark", bevel=0.1, chips=1)
        for y in (2.4, 4.4, 6.4):
            kit.stone(m, rng, -2.8, 2.8, y, y + 0.3, -0.55, -0.3, "th_metal", bevel=0.06, chips=0)
        kit.voussoirs(m, rng, 0.0, 4.4, 0.9, 1.3, -0.55, -0.25, 0.0, 360.0, 10, "th_metal")
    kit.courses(p.aerial, rng, -5.2, 5.2, 7.4, 8.4, -1.6, 0.4, "th_stone", run=2.6, rise=1.0)
    kit.voussoirs(p.aerial, rng, 0.0, 8.4, 2.2, 3.3, -1.3, 0.2, 0.0, 180.0, 9, "th_pale")


# ---------------------------------------------------------------------------------------------------------
# The guards
# ---------------------------------------------------------------------------------------------------------

def _plinth(p, rng, half, height):
    with kit.Mass(p) as m:
        kit.stone(m, rng, -half - 0.3, half + 0.3, 0.0, height * 0.4, -half - 0.3, half + 0.3, "th_stone", bevel=0.14,
                  chips=3)
        kit.stone(m, rng, -half, half, height * 0.4, height, -half, half, "th_pale", bevel=0.14, chips=2)


def guard_stand(p, rng):
    """A guard with a long staff, both hands on it."""
    _plinth(p, rng, 1.6, 1.2)
    with kit.Mass(p) as m:
        kit.figure(m, rng, 0.0, -0.1, 1.2, 6.6)
        lb.sweep(m, [(0.0, 1.2, 1.15), (0.0, 7.0, 0.92)], [0.11, 0.09], 6, "th_metal", rng=rng)
        lb.icosphere(m, (0.0, 7.15, 0.92), 0.24, "th_metal", rng, squash=1.5)


def guard_kneel(p, rng):
    """A guard on their knees, the chain they held run slack through their hands."""
    _plinth(p, rng, 1.9, 0.8)
    with kit.Mass(p) as m:
        hand = kit.figure(m, rng, 0.0, -0.3, 0.8, 6.4, kneel=True)
    kit.chain(p.decor, hand, (-2.8, 0.2, 2.2), 0.6, sag=0.3, rng=rng)
    kit.chain(p.decor, hand, (3.0, 0.2, 1.6), 0.6, sag=0.3, rng=rng)


def guard_broken(p, rng):
    """What is left standing of one, and the rest beside it."""
    _plinth(p, rng, 1.6, 1.0)
    with kit.Mass(p) as m:
        wob = [rng.uniform(0.9, 1.1) for _ in range(12)]
        rings = [kit.ring_pts(0.0, 1.0 + y, -0.1, r, r * 0.92, 12, wobble=wob)
                 for y, r in ((0.0, 1.3), (0.4, 1.15), (1.6, 0.82), (2.6, 0.76))]
        rings.append([(x, y + rng.uniform(-0.5, 0.6), z) for x, y, z in kit.ring_pts(0.0, 3.6, -0.1, 0.72, 0.66, 12)])
        lb.loft(m, rings, "th_stone", rng, bottom=True)
    with kit.Mass(p) as m:
        lb.sweep(m, [(1.9, 0.5, 2.3), (0.1, 0.72, 2.9), (-1.7, 0.6, 3.0)], [0.55, 0.78, 0.62], 9, "th_stone", rng=rng)
    kit.rubble(p.decor, rng, 2.4, 1.6, 7, 1.6, 0.8, "th_stone")


def guard_head(p, rng):
    """The hooded head of a colossus, on its side: the face was never carved."""
    with kit.Mass(p) as m:
        rings = []
        for x, r, shift in ((-2.3, 0.9, 0.2), (-1.4, 2.0, 0.05), (0.0, 2.35, 0.0), (1.2, 2.1, 0.0), (2.0, 1.55, -0.1)):
            ring = []
            for k in range(12):
                a = TAU * k / 12
                ring.append((x + rng.uniform(-0.08, 0.08), max(1.6 + r * math.sin(a) * 0.95, 0.0),
                             r * math.cos(a) + shift))
            rings.append(ring)
        lb.loft(m, rings, "th_stone", rng, bottom=True)
    with kit.Mass(p) as m:
        ring = [kit.ring_pts(0.0, 0.0, 0.0, 1.0, 1.0, 10)]
        del ring
        rim = [[(x, 1.6 + r * math.sin(TAU * k / 10), r * math.cos(TAU * k / 10)) for k in range(10)]
               for x, r in ((2.0, 1.45), (2.45, 1.3))]
        lb.loft(m, rim, "th_pale", rng, bottom=True)
        face = [[(x, 1.6 + r * math.sin(TAU * k / 10), r * math.cos(TAU * k / 10)) for k in range(10)]
                for x, r in ((2.4, 1.05), (2.52, 0.9))]
        lb.loft(m, face, "th_void", rng, bottom=True)
    kit.rubble(p.decor, rng, -2.6, 1.6, 6, 1.4, 0.9, "th_stone")


# ---------------------------------------------------------------------------------------------------------
# Lamps and lying stone
# ---------------------------------------------------------------------------------------------------------

def brazier(p, rng):
    """A great bowl gone nearly cold, on three legs: a little warm light where the way leads."""
    with kit.Mass(p) as m:
        kit.stone(m, rng, -1.1, 1.1, 0.0, 0.3, -1.1, 1.1, "th_stone", bevel=0.1, chips=2)
        for k in range(3):
            a = TAU * k / 3 + 0.3
            lb.sweep(m, [(0.85 * math.cos(a), 0.3, 0.85 * math.sin(a)), (0.4 * math.cos(a), 1.0, 0.4 * math.sin(a)),
                         (0.7 * math.cos(a), 1.75, 0.7 * math.sin(a))], [0.14, 0.12, 0.1], 5, "th_metal", rng=rng)
        rings = [kit.ring_pts(0.0, y, 0.0, r, r, 10) for y, r in ((1.45, 0.35), (1.75, 0.85), (2.15, 1.08))]
        lb.loft(m, rings, "th_metal", rng, cap=False, bottom=True)
        lb.loft(m, [kit.ring_pts(0.0, 1.98, 0.0, 0.95, 0.95, 10), kit.ring_pts(0.0, 2.02, 0.0, 0.9, 0.9, 10)],
                "th_void", rng, bottom=False)
        kit.ember(m, rng, 0.0, 0.0, 2.08, 0.75)


def lamp_pillar(p, rng):
    """A tall thin marker with its light still caught at the top: seen from far off."""
    with kit.Mass(p) as m:
        kit.stone(m, rng, -0.8, 0.8, 0.0, 0.8, -0.8, 0.8, "th_stone", bevel=0.14, chips=2)
        kit.stone(m, rng, -0.42, 0.42, 0.8, 5.2, -0.42, 0.42, "th_dark", bevel=0.1, taper=0.3)
        kit.stone(m, rng, -0.55, 0.55, 5.2, 5.5, -0.55, 0.55, "th_pale", bevel=0.08)
        for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            lb.sweep(m, [(0.4 * sx, 5.5, 0.4 * sz), (0.4 * sx, 6.5, 0.4 * sz)], [0.07, 0.07], 4, "th_metal", rng=rng)
        lb.icosphere(m, (0.0, 5.95, 0.0), 0.3, "th_ember", rng, squash=1.3, jitter=0.2)
        kit.stone(m, rng, -0.62, 0.62, 6.5, 6.9, -0.62, 0.62, "th_stone", bevel=0.14, taper=0.4)


def blocks_heap(p, rng):
    """Cut blocks fallen into a heap: cover."""
    for x, y, z, w, h, d, yaw in ((-1.7, 0.0, -0.4, 2.8, 1.3, 1.6, 0.2), (1.2, 0.0, 0.3, 2.2, 1.1, 2.2, -0.35),
                                  (-1.3, 1.3, -0.2, 2.0, 1.0, 1.4, -0.1), (0.4, 0.0, 2.2, 1.6, 0.8, 1.2, 0.7),
                                  (2.8, 0.0, -1.8, 1.4, 0.7, 1.4, 0.4)):
        with kit.Mass(p) as m:
            kit.stone(m, rng, x - w / 2, x + w / 2, y, y + h, z - d / 2, z + d / 2, "th_stone", bevel=0.14, chips=3,
                      yaw=yaw)
    kit.rubble(p.decor, rng, 0.0, 0.0, 10, 4.0, 0.7, "th_dark")


def slab_tilted(p, rng):
    """One great slab of a floor, stood on edge and leaning on its broken fellow."""
    with kit.Mass(p) as m:
        kit.stone(m, rng, -2.6, 2.6, 0.0, 3.6, -0.5, 0.35, "th_stone", bevel=0.14, chips=4, lean=(0.3, 1.3))
    with kit.Mass(p) as m:
        kit.stone(m, rng, -1.6, 2.2, 0.0, 1.6, 0.6, 2.2, "th_dark", bevel=0.18, chips=3, yaw=0.15)
    kit.rubble(p.decor, rng, -1.0, -1.4, 8, 2.0, 0.8, "th_stone")


def rubble_small(p, rng):
    kit.rubble(p.decor, rng, 0.0, 0.0, 16, 3.4, 0.55, "th_stone")
    kit.rubble(p.decor, rng, 0.6, -0.4, 6, 1.6, 0.9, "th_dark")


def sarcophagus(p, rng):
    """A casket of the ancients, shut, with a figure of the one inside on its lid."""
    with kit.Mass(p) as m:
        kit.stone(m, rng, -2.3, 2.3, 0.0, 0.35, -1.3, 1.3, "th_stone", bevel=0.1, chips=2)
        kit.stone(m, rng, -2.0, 2.0, 0.35, 1.3, -1.0, 1.0, "th_dark", bevel=0.12, chips=1)
        kit.stone(m, rng, -2.15, 2.15, 1.3, 1.6, -1.15, 1.15, "th_pale", bevel=0.14, chips=2, yaw=0.04)
        lb.sweep(m, [(-1.4, 1.62, 0.0), (-0.4, 1.78, 0.0), (0.9, 1.7, 0.0), (1.5, 1.62, 0.0)], [0.2, 0.36, 0.34, 0.2],
                 7, "th_stone", rng=rng)
        lb.icosphere(m, (1.75, 1.75, 0.0), 0.26, "th_stone", rng)


def ring_chunk(p, rng):
    """A piece of the great ring that fell on the deck and broke a corner off itself."""
    with kit.Mass(p) as m:
        pts = [(-5.6 + 1.4 * k, 1.35 + 1.6 * math.sin(math.pi * k / 8) * 0.55, 0.3 * math.sin(k * 0.9))
               for k in range(9)]
        lb.sweep(m, pts, [1.3] * 9, 6, "th_stone", rot=math.pi / 6, rng=rng)
        for k in (2, 6):
            a, b = np.array(pts[k]), np.array(pts[k + 1])
            lb.sweep(m, [a, a + (b - a) * 0.5], [1.55, 1.55], 6, "th_pale", rot=math.pi / 6, rng=rng)
    kit.rubble(p.decor, rng, 6.4, 1.4, 8, 2.0, 1.1, "th_stone")


def inlay_ring(p, rng):
    """A great round inlay of gilt and dark stone let into a floor."""
    m = p.decor
    for r0, r1, mat, y, n, skip in ((5.4, 6.0, "th_pale", 0.05, 24, (3, 4, 15)), (4.7, 5.0, "th_line", 0.06, 32, (7, 20, 21)),
                                    (2.0, 2.4, "th_dark", 0.045, 12, ()), (0.0, 0.7, "th_line", 0.05, 8, ())):
        for k in range(n):
            if k in skip:
                continue
            a, b = TAU * k / n + 0.008, TAU * (k + 1) / n - 0.008
            quad = [m.vert((r * math.cos(t), y + rng.uniform(-0.008, 0.008), r * math.sin(t)))
                    for r, t in ((r0, a), (r1, a), (r1, b), (r0, b))]
            m.quad(quad[0], quad[1], quad[2], quad[3], mat, rng.uniform(0.85, 1.1), (0.0, -10.0, 0.0))
    for k in range(8):
        a = TAU * k / 8 + 0.39
        c, s = math.cos(a), math.sin(a)
        quad = [m.vert((r * c - w * s, 0.055, r * s + w * c)) for r, w in ((2.4, -0.09), (4.7, -0.09), (4.7, 0.09),
                                                                              (2.4, 0.09))]
        m.quad(quad[0], quad[1], quad[2], quad[3], "th_line", 1.0, (0.0, -10.0, 0.0))


def inlay_line(p, rng):
    """A channel down the middle of a way: two dark kerbs and a broken line of gilt between them. It leads north."""
    m = p.decor

    def band(x0, x1, z0, z1, mat, y):
        quad = [m.vert((x, y, z)) for x, z in ((x0, z0), (x1, z0), (x1, z1), (x0, z1))]
        m.quad(quad[0], quad[1], quad[2], quad[3], mat, rng.uniform(0.85, 1.1), ((x0 + x1) / 2, -10.0, (z0 + z1) / 2))

    for x in (-0.55, 0.4):
        z = -5.0
        while z < 4.9:
            d = min(rng.uniform(1.2, 2.2), 5.0 - z)
            band(x, x + 0.15, z + 0.03, z + d - 0.03, "th_dark", 0.045)
            z += d
    for z0, z1 in ((-4.8, -2.9), (-2.4, -0.4), (0.9, 2.8), (3.3, 4.8)):
        band(-0.12, 0.12, z0, z1, "th_line", 0.055)


def cracks(p, rng):
    """Cracks and dust in a floor."""
    m = p.decor
    for _ in range(5):
        x, z, a = rng.uniform(-3, 3), rng.uniform(-3, 3), rng.uniform(0, TAU)
        w = rng.uniform(0.07, 0.13)
        for _k in range(7):
            step = rng.uniform(0.5, 1.1)
            a += rng.uniform(-0.7, 0.7)
            nx, nz = x + step * math.cos(a), z + step * math.sin(a)
            sx, sz = -math.sin(a), math.cos(a)
            quad = [m.vert(v) for v in ((x + sx * w, 0.03, z + sz * w), (nx + sx * w * 0.7, 0.03, nz + sz * w * 0.7),
                                        (nx - sx * w * 0.7, 0.03, nz - sz * w * 0.7), (x - sx * w, 0.03, z - sz * w))]
            m.quad(quad[0], quad[1], quad[2], quad[3], "th_void", 1.0, ((x + nx) / 2, -10.0, (z + nz) / 2))
            x, z, w = nx, nz, w * 0.82


# ---------------------------------------------------------------------------------------------------------
# Chains, machines, bells
# ---------------------------------------------------------------------------------------------------------

def chain_link(p, rng):
    """One link of the great chain, the height of a house, sunk into the deck where it fell."""
    with kit.Mass(p) as m:
        kit.link(m, (-1.2, 2.3, 0.0), 8.6, 5.4, 1.5, yaw=0.0, rng=rng, sides=8)
    with kit.Mass(p) as m:
        kit.link(m, (2.6, 0.62, 1.4), 7.4, 4.6, 1.3, axis="x", yaw=0.45, rng=rng, sides=8, broken=0.28)
    kit.rubble(p.decor, rng, 0.0, -1.6, 9, 3.0, 1.0, "th_stone")


def chain_anchor(p, rng):
    """A drum of metal the chain was wound on, between two cheeks of stone."""
    for s in (-1.0, 1.0):
        with kit.Mass(p) as m:
            x = s * 4.2
            kit.stone(m, rng, x - 0.9, x + 0.9, 0.0, 3.0, -2.6, 2.6, "th_stone", bevel=0.24, chips=3, taper=0.1)
            kit.stone(m, rng, x - 0.7, x + 0.7, 3.0, 4.6, -1.5, 1.5, "th_pale", bevel=0.2, chips=2, taper=0.2)
    with kit.Mass(p) as m:
        lb.sweep(m, [(-3.4, 2.6, 0.0), (3.4, 2.6, 0.0)], [1.9, 1.9], 14, "th_metal", rng=rng)
        for x in np.linspace(-2.7, 2.7, 6):
            lb.sweep(m, [(x - 0.34, 2.6, 0.0), (x + 0.34, 2.6, 0.0)], [2.2, 2.2], 14, "th_rust", rng=rng, tint=0.9)
        for x in (-3.3, 3.3):
            lb.sweep(m, [(x - 0.2, 2.6, 0.0), (x + 0.2, 2.6, 0.0)], [2.5, 2.5], 12, "th_dark", rng=rng)
    kit.chain(p.decor, (0.0, 4.4, 1.6), (0.6, 0.35, 4.6), 1.1, sag=0.2, rng=rng)


def chain_rise(p, rng):
    """A chain still taut from a ring in the deck to the hole itself."""
    with kit.Mass(p) as m:
        kit.stone(m, rng, -3.8, 3.8, 0.0, 1.8, -3.8, 3.8, "th_stone", bevel=0.36, chips=4)
        kit.stone(m, rng, -2.6, 2.6, 1.8, 2.9, -2.6, 2.6, "th_pale", bevel=0.28, chips=2)
        kit.link(m, (0.0, 4.2, 0.0), 5.1, 3.8, 1.1, rng=rng, sides=7)
    kit.tether(p.decor, (0.0, 4.6, -0.4), 1200.0, 6.6, rng)


def winch(p, rng):
    """An old machine by the chains: a wheel on an axle, half of it gone."""
    with kit.Mass(p) as m:
        kit.stone(m, rng, -2.6, 2.6, 0.0, 0.6, -1.6, 1.6, "th_stone", bevel=0.14, chips=3)
        for s in (-1.0, 1.0):
            kit.stone(m, rng, s * 1.7 - 0.4, s * 1.7 + 0.4, 0.6, 3.0, -0.8, 0.8, "th_dark", bevel=0.14, taper=0.3)
        lb.sweep(m, [(-2.3, 2.7, 0.0), (2.3, 2.7, 0.0)], [0.3, 0.3], 8, "th_metal", rng=rng)
        for k in range(10):
            a, b = TAU * k / 12, TAU * (k + 1) / 12
            lb.sweep(m, [(0.0, 2.7 + 2.0 * math.sin(a), 2.0 * math.cos(a) * 0.7),
                         (0.0, 2.7 + 2.0 * math.sin(b), 2.0 * math.cos(b) * 0.7)], [0.22, 0.22], 5, "th_rust", rng=rng)
            if k % 2 == 0:
                lb.sweep(m, [(0.0, 2.7, 0.0), (0.0, 2.7 + 2.0 * math.sin(a), 2.0 * math.cos(a) * 0.7)], [0.12, 0.12],
                         4, "th_metal", rng=rng)


def bell_pillar(p, rng):
    """Two thin piers joined at the top by an arch, with bells on chains: they have not rung since."""
    for s in (-1.0, 1.0):
        with kit.Mass(p) as m:
            x = s * 3.0
            kit.stone(m, rng, x - 0.9, x + 0.9, 0.0, 1.2, -0.9, 0.9, "th_stone", bevel=0.16, chips=3)
            kit.stone(m, rng, x - 0.55, x + 0.55, 1.2, 7.0, -0.55, 0.55, "th_stone", bevel=0.12, taper=0.15, chips=1)
            kit.stone(m, rng, x - 0.62, x + 0.62, 7.0, 7.5, -0.62, 0.62, "th_pale", bevel=0.1)
            kit.stone(m, rng, x - 0.44, x + 0.44, 7.5, 13.0, -0.44, 0.44, "th_stone", bevel=0.1, taper=0.25)
    kit.voussoirs(p.aerial, rng, 0.0, 13.0, 2.6, 3.4, -0.4, 0.4, 0.0, 180.0, 9, "th_stone")
    lb.sweep(p.aerial, [(3.0 * s, 13.0, 0.0) for s in (-1.0, 1.0)], [0.16, 0.16], 5, "th_metal", rng=rng)

    def bell(x, y, size):
        rings = [kit.ring_pts(x, y + h * size, 0.0, r * size, r * size, 10)
                 for h, r in ((0.0, 0.72), (0.18, 0.56), (0.85, 0.42), (1.15, 0.28), (1.3, 0.1))]
        lb.loft(p.aerial, rings, "th_rust", rng, bottom=True, tint=1.1)

    for x, y, size, top in ((-0.3, 11.2, 1.45, 15.8), (1.4, 8.6, 1.0, 13.0), (-1.6, 6.9, 0.85, 13.0)):
        bell(x, y, size)
        kit.chain(p.decor, (x, top, 0.0), (x, y + size * 1.3, 0.0), 0.45, rng=rng)
    kit.chain(p.decor, (-2.6, 9.6, 0.0), (2.6, 8.0, 0.0), 0.5, sag=1.2, rng=rng)


def obelisk(p, rng):
    """A leaning marker stone, bound with two bands."""
    with kit.Mass(p) as m:
        kit.stone(m, rng, -1.7, 1.7, 0.0, 0.7, -1.7, 1.7, "th_stone", bevel=0.18, chips=4)
        kit.stone(m, rng, -1.0, 1.0, 0.7, 9.4, -1.0, 1.0, "th_dark", bevel=0.16, chips=2, taper=0.42,
                  lean=(1.1, 0.4), yaw=0.2)
    for y, t in ((3.0, 0.27), (6.6, 0.68)):
        h = 1.0 * (1.0 - 0.42 * t) + 0.14
        kit.stone(p.aerial, rng, 1.1 * t - h, 1.1 * t + h, y, y + 0.42, 0.4 * t - h, 0.4 * t + h, "th_pale",
                  bevel=0.08, yaw=0.2)


def conduit(p, rng):
    """A pipe of old metal along the side of a way, broken in one place."""
    for x0, x1 in ((-7.8, -0.9), (0.7, 7.8)):
        with kit.Mass(p) as m:
            lb.sweep(m, [(x0, 0.95, 0.0), (x1, 0.95, 0.0)], [0.6, 0.6], 10, "th_metal", rng=rng)
            for x in np.linspace(x0 + 0.4, x1 - 0.4, 3):
                lb.sweep(m, [(x - 0.14, 0.95, 0.0), (x + 0.14, 0.95, 0.0)], [0.78, 0.78], 10, "th_rust", rng=rng)
                kit.stone(m, rng, x - 0.5, x + 0.5, 0.0, 0.45, -0.75, 0.75, "th_stone", bevel=0.08, chips=1)
    kit.rubble(p.decor, rng, -0.1, 0.5, 5, 0.9, 0.5, "th_dark")


# ---------------------------------------------------------------------------------------------------------
# The dock and the gatehouse
# ---------------------------------------------------------------------------------------------------------

def landing_ring(p, rng):
    """Where the ship comes down: rings in the floor and the marks of the four quarters."""
    m = p.decor
    for r0, r1, mat, n in ((8.6, 9.5, "th_dark", 36), (8.0, 8.35, "th_line", 36), (4.2, 4.6, "th_pale", 20)):
        for k in range(n):
            if k % 9 == 4:
                continue
            a, b = TAU * k / n + 0.006, TAU * (k + 1) / n - 0.006
            quad = [m.vert((r * math.cos(t), 0.05, r * math.sin(t))) for r, t in ((r0, a), (r1, a), (r1, b), (r0, b))]
            m.quad(quad[0], quad[1], quad[2], quad[3], mat, rng.uniform(0.85, 1.1), (0.0, -10.0, 0.0))
    for k in range(4):
        a = TAU * k / 4 + math.pi / 4
        c, s = math.cos(a), math.sin(a)
        quad = [m.vert((r * c - w * s, 0.055, r * s + w * c)) for r, w in ((5.0, -0.32), (7.6, -0.07), (7.6, 0.07),
                                                                              (5.0, 0.32))]
        m.quad(quad[0], quad[1], quad[2], quad[3], "th_pale", 0.85, (0.0, -10.0, 0.0))


def pier_mast(p, rng):
    """The mast at the pier's end, where ships were made fast: a chain still hangs from its arm."""
    with kit.Mass(p) as m:
        kit.stone(m, rng, -1.6, 1.6, 0.0, 1.4, -1.6, 1.6, "th_stone", bevel=0.2, chips=3)
        kit.stone(m, rng, -0.75, 0.75, 1.4, 9.0, -0.75, 0.75, "th_dark", bevel=0.16, taper=0.3, chips=1)
        kit.stone(m, rng, -0.8, 0.8, 9.0, 9.7, -0.8, 0.8, "th_pale", bevel=0.14)
    kit.stone(p.aerial, rng, -0.35, 0.35, 9.7, 14.5, -0.35, 0.35, "th_metal", bevel=0.08, taper=0.4)
    lb.sweep(p.aerial, [(0.0, 12.6, 0.0), (0.0, 13.4, 4.6)], [0.3, 0.2], 5, "th_metal", rng=rng)
    lb.sweep(p.aerial, [(0.0, 9.8, 0.0), (0.0, 13.2, 3.6)], [0.14, 0.14], 4, "th_rust", rng=rng)
    lb.icosphere(p.aerial, (0.0, 14.8, 0.0), 0.42, "th_ember", rng, jitter=0.2)
    kit.chain(p.decor, (0.0, 13.3, 4.4), (0.3, 6.2, 4.8), 0.75, rng=rng, torn=True)


def gatehouse(p, rng):
    """The gate of the anchor: two towers of stone and the broken lintel between them, 14 m clear."""
    for s in (-1.0, 1.0):
        x = s * 10.6
        with kit.Mass(p) as m:
            kit.stone(m, rng, x - 3.4, x + 3.4, 0.0, 1.6, -4.0, 4.0, "th_stone", bevel=0.3, chips=4)
            kit.courses(m, rng, x - 2.9, x + 2.9, 1.6, 11.0, -3.4, 3.4, "th_stone", run=2.9, rise=1.55, jut=0.12)
            kit.stone(m, rng, x - 3.3, x + 3.3, 11.0, 12.2, -3.8, 3.8, "th_pale", bevel=0.3, chips=4)
            for dz in (-3.5, 3.5):  # ribs up the faces
                kit.stone(m, rng, x - 0.7, x + 0.7, 1.6, 11.0, dz - 0.45, dz + 0.45, "th_dark", bevel=0.18)
        top = 19.0 if s < 0 else 15.5
        kit.courses(p.aerial, rng, x - 2.2, x + 2.2, 12.2, top, -2.6, 2.6, "th_stone", run=2.2, rise=1.45, jut=0.14,
                    skip=lambda bx, by, x0=x, t=top: by > t - 2.0 and bx > x0)
        kit.stone(p.aerial, rng, x - 2.5, x - 0.2, top, top + 1.1, -2.9, 2.9, "th_pale", bevel=0.2, chips=4)
        kit.stone(p.aerial, rng, x - s * 3.25 - 0.3, x - s * 3.25 + 0.3, 2.6, 8.6, -0.3, 0.3, "th_slit", bevel=0.05)
    kit.courses(p.aerial, rng, -7.4, -2.0, 10.4, 12.4, -1.5, 1.5, "th_stone", run=2.0, rise=1.0, jut=0.16)
    kit.courses(p.aerial, rng, 3.4, 7.4, 10.4, 12.4, -1.5, 1.5, "th_stone", run=2.0, rise=1.0, jut=0.16)
    kit.voussoirs(p.aerial, rng, 0.0, 10.0, 7.4, 9.4, -1.0, 1.0, 20.0, 160.0, 11, "th_pale", skip=(3, 4))
    kit.chain(p.decor, (-2.0, 10.6, 0.4), (-1.2, 6.8, 0.6), 0.9, rng=rng, torn=True)


def catalogue():
    def add(pid, size, tags, build):
        # The plan of the station places them: none is drawn by weight.
        lb.add("th_" + pid, size, 0.0, tags, build)

    rocks, deco = ["rocks"], ["rocks", "drape"]
    add("under_rib_a", (1, 1), rocks, under_rib(13.0))
    add("under_rib_b", (1, 1), rocks, under_rib(9.0, broken=True))
    add("under_keel", (2, 2), rocks, piece(under_keel))
    add("under_truss", (1, 1), rocks, piece(under_truss))
    add("under_pylon", (1, 1), rocks, piece(under_pylon))
    add("under_plates", (1, 1), rocks, piece(under_plates))
    add("under_chain", (1, 1), rocks, piece(under_chain))
    add("parapet_a", (1, 1), rocks, parapet(False))
    add("parapet_b", (1, 1), rocks, parapet(True))
    add("post", (1, 1), rocks, piece(post))
    add("chain_fence", (1, 1), rocks, piece(chain_fence))
    add("wall_arches", (2, 1), rocks, piece(wall_arches))
    add("wall_broken", (2, 1), rocks, piece(wall_broken))
    add("wall_slit", (2, 1), rocks, piece(wall_slit))
    add("gate_arch", (2, 1), rocks, piece(gate_arch))
    add("column", (1, 1), rocks, piece(column))
    add("column_stump", (1, 1), rocks, piece(column_stump))
    add("column_fallen", (2, 1), rocks, piece(column_fallen))
    add("anchor_stump_a", (1, 1), rocks, anchor_stump(3.4))
    add("anchor_stump_b", (1, 1), rocks, anchor_stump(2.7))
    add("buttress", (1, 1), rocks, piece(buttress))
    add("dais", (2, 2), rocks, piece(dais))
    add("door_sealed", (2, 1), rocks, piece(door_sealed))
    add("guard_stand", (1, 1), rocks, piece(guard_stand))
    add("guard_kneel", (1, 1), rocks, piece(guard_kneel))
    add("guard_broken", (1, 1), rocks, piece(guard_broken))
    add("guard_head", (1, 1), rocks, piece(guard_head))
    add("brazier", (1, 1), rocks, piece(brazier))
    add("lamp_pillar", (1, 1), rocks, piece(lamp_pillar))
    add("blocks_heap", (1, 1), rocks, piece(blocks_heap))
    add("slab_tilted", (1, 1), rocks, piece(slab_tilted))
    add("rubble", (1, 1), deco, piece(rubble_small))
    add("sarcophagus", (1, 1), rocks, piece(sarcophagus))
    add("ring_chunk", (2, 1), rocks, piece(ring_chunk))
    add("inlay_ring", (2, 2), deco, piece(inlay_ring))
    add("inlay_line", (1, 1), deco, piece(inlay_line))
    add("cracks", (1, 1), deco, piece(cracks))
    add("chain_link", (2, 1), rocks, piece(chain_link))
    add("chain_anchor", (2, 2), rocks, piece(chain_anchor))
    add("chain_rise", (1, 1), rocks, piece(chain_rise))
    add("winch", (1, 1), rocks, piece(winch))
    add("bell_pillar", (1, 1), rocks, piece(bell_pillar))
    add("obelisk", (1, 1), rocks, piece(obelisk))
    add("conduit", (2, 1), rocks, piece(conduit))
    add("landing_ring", (2, 2), deco, piece(landing_ring))
    add("pier_mast", (1, 1), rocks, piece(pier_mast))
    add("gatehouse", (3, 2), rocks, piece(gatehouse))
    for pid, build in giants.GIANTS:
        add(pid, (1, 1), ["rocks"], piece(build))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "--out" not in argv:
        sys.argv += (["--"] if "--" not in sys.argv else []) + ["--out", DEFAULT_OUT]
    lb.SPECS.clear()
    lb.catalogue = catalogue
    lb.weather = wear
    # The base planet's scatter and far things are not this station's.
    sys.argv += ["--no-scatter", "--no-vista"]
    lb.main()


if __name__ == "__main__":
    main()
