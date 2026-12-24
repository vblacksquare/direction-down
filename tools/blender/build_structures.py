"""Builds the structures a player walks up to and deals with: two of the altars, the terminal, the exchanger and the
stone of records (the altar of blood comes from fit_structure.py). All of them follow one drawing,
docs/images/structures/concepts.jpg: old grey stone of the ancients, each with an outline of its own.

    altar_chance     two spires under an arch, dead bells on chains between them, one of them still alight
    altar_challenge  two hooded guards, brow to brow and palm to palm, over a violet light
    terminal         a stump turned to stone, full of niches: small doors, candles, things wrapped in linen
    exchanger        a ring broken into a dark half and a pale one, with still water standing in it
    record_stone     a seated figure with one arm, a book in its lap, slabs and leaves about it; no light at all

They are modelled 6 to 8 metres tall and shown at a third (STRUCTURE_SCALE in mods/core/altars.gd). They face +Y; seen
from there +X is to the left. The stone is carved by formula (stone.py); chains, bells and candles are plain meshes. The
surfaces "body", "plate", "iron" and "neon" are those of the ancients' containers, the others are coloured by
MapObjectDef.paints; "lamp" is where their light burns (MapObjectDef.lamp).

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/build_structures.py -- --out mods/core/models [--only altar_chance,terminal] [--look DIR]

--look draws each from the front, as the drawing has it, and from the other sides. The solid boxes are `body_size` in
mods/core (altars.gd, trade.gd, journal.gd); what would fit is printed.
"""

import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import build_models as bm  # noqa: E402
import stone  # noqa: E402
from stone import Bits, Block, ball, limb, moved, ramp, rock, root, slab  # noqa: E402

## The foundation reaches this deep, so that no corner hangs over a slope.
DEEP = -1.0
RAD = math.pi / 180.0
## MapObjectDef.paints for what climbs the stone and for chains.
ROOT, STEEL = (0.2, 0.17, 0.12), (0.36, 0.38, 0.41)


def settle(block):
    """Flat underneath, deep in the ground."""
    return block.trim(lambda x, y, z: DEEP - z)


# --- Chance -------------------------------------------------------------------

BELL = ((0.42, 0.0), (0.5, 0.015), (0.485, 0.08), (0.4, 0.2), (0.415, 0.225), (0.395, 0.25), (0.335, 0.45), (0.305, 0.64), (0.32, 0.665), (0.29, 0.69), (0.23, 0.8), (0.1, 0.88), (0.0, 0.9))


def bell(bits, x, y, z, size, surface="plate", tilt=(0.0, 0.0), broken=0.0, lit=False):
    """A bell whose ring hangs at (x, y, z); broken: how much of its lip is gone."""
    top = Vector((x, y, z - 0.16 * size))
    rot = Matrix.Rotation(math.radians(tilt[0]), 3, "X") @ Matrix.Rotation(math.radians(tilt[1]), 3, "Y")
    foot = top + rot @ Vector((0, 0, -0.9 * size))

    def dent(a, n):
        gone = broken * max(0.0, math.cos(a - 1.1)) ** 5 if n < 3 else 0.0
        return (-0.06 * gone * size, (0.44, 0.44, 0.3)[min(n, 2)] * gone * size)
    bits.turned_on(foot, [(r * size, h * size) for r, h in BELL], surface, sides=16, tilt=tilt, dent=dent)
    bits.turned_on(foot, [(r * size, h * size + 0.012) for r, h in ((0.0, 0.04), (0.4, 0.04), (0.37, 0.12), (0.0, 0.13))],
                   "neon" if lit else "steel", tilt=tilt)
    if lit:  # the light runs out under its lip
        bits.turned_on(foot, [(0.43 * size, -0.02 * size), (0.505 * size, -0.01 * size), (0.515 * size, 0.045 * size), (0.44 * size, 0.05 * size)], "neon", sides=16, tilt=tilt)
    ring = [(*(top + rot @ Vector((0.1 * size * math.cos(math.tau * k / 8), 0.0, 0.06 * size + 0.11 * size * math.sin(math.tau * k / 8)))), 0.032 * size) for k in range(8)]
    bits.tube(ring, surface, sides=4, steps=1, close=True)
    end = foot + rot @ Vector((0.03, 0.0, -0.14 * size))
    bits.tube([(*(foot + rot @ Vector((0, 0, 0.12 * size))), 0.03 * size), (*end, (0.075 if lit else 0.05) * size), (*(end + Vector((0.01, 0, -0.13 * size))), 0.012 * size)],
              "neon" if lit else surface, sides=6, steps=2)


def swag(a, b, low):
    """A chain's line from a to b, hanging down to the height `low`."""
    a, b, line = np.array(a, float), np.array(b, float), []
    for k in range(7):
        t = k / 6
        p = a + (b - a) * t
        p[2] -= 4.0 * t * (1.0 - t) * (0.5 * (a[2] + b[2]) - low)
        line.append(p)
    return line


def vines(bits, block, lines, sides=5):
    """Roots that come out of the ground and climb the stone."""
    for line in lines:
        bits.tube(block.cling(line, 0.02, 2 if line[0][2] < 0.0 else 0), "root", sides=sides, steps=1)


def altar_chance():
    b = Block((-2.1, -1.0, DEEP - 0.1), (2.1, 1.0, 8.4), 0.03)
    _, x, y, z = b.part()
    wander = b.noise(1.3, 5)
    bands = np.full(b.d.shape, 9.0, np.float32)
    for at, top, broke, shift, slope in ((1.16, 8.2, 3.52, 0.1, 0.16), (-1.16, 7.05, 3.3, -0.08, -0.3)):
        k = top / 8.0
        side = 1.0 if at > 0 else -1.0
        above = (z > broke + slope * (x - at)).astype(np.float32)
        mid = at - 0.02 * side * z + shift * above * ramp(6.0 * k, broke, z)
        half = np.interp(z, [-1.1, 0.0, 2.0, 4.0, 5.6 * k, 6.45 * k, top], [0.52, 0.47, 0.385, 0.31, 0.24, 0.18, 0.012]).astype(np.float32)
        # Four-sided, a corner turned towards whoever comes: one face in the light, one in the shade.
        c, t = math.cos(0.42 * side), math.sin(0.42 * side)
        p, q = np.abs((x - mid) * c + y * t) - half, np.abs(y * c - (x - mid) * t) - half
        d = np.maximum(np.maximum(p, q), (p + q + 0.16 * half) * 0.7071)
        d = np.maximum(d, (z - top) * 0.3)
        gap = 0.03 - np.abs(z - broke - slope * (x - at) + 0.07 * wander)  # where the upper part has slipped
        b.d = np.minimum(b.d, np.maximum(d, np.where(d > -0.12, gap, -1.0)))
        b.cut(slab((at - 0.42 * side, 0.12, broke - 0.17), (0.17, 0.5, 0.17), (0, 14 * side, 0), 0.01))  # and lost a corner
        for c in (1.05, 2.3, broke + 0.2, 4.35, 5.55 * k, 6.45 * k):
            wide = 0.055 if c < 6.0 else 0.04
            bands = np.minimum(bands, np.maximum(np.maximum(np.maximum(p, q), (p + q + 0.16 * half) * 0.7071) - wide, np.abs(z - c) - 0.07))
    b.chisel(150, 0.34, (0.01, 0.03), 3, high=(2.1, 1.0, 5.4), bulge=0.025)
    b.d = np.minimum(b.d, bands)
    # The arch between them, of stones bound with rings.
    r, turn = np.hypot(x, (z - 5.72) / 1.1), np.degrees(np.arctan2(z - 5.72, -x))
    half = 0.125 + 0.04 * ramp(7.0, 6.0, np.abs(turn - 90.0)) + 0.04 * ramp(4.5, 3.5, np.minimum(np.abs(turn - 42.0), np.abs(turn - 138.0)))
    arch = np.maximum(np.maximum(np.abs(r - 0.98) - half, np.abs(y) - 1.15 * half), 5.66 - z)
    b.d = np.minimum(b.d, arch)
    for n, (at, way, low, high) in enumerate((((1.15, 0, 1.6), (0.9, 0.2, 0.75), (0.6, -1, 0.2), (2.0, 1, 2.2)), ((1.1, 0, 5.0), (-0.7, 0.3, 1), (0.6, -1, 4.4), (2, 1, 6.0)),
                                              ((-1.15, 0, 1.75), (-0.8, 0.3, 0.8), (-2, -1, 1.1), (-0.6, 1, 2.6)), ((-1.1, 0, 4.7), (0.9, 0.2, 1), (-2, -1, 4.3), (-0.6, 1, 5.4)))):
        b.crack(at, way, 0.022, 0.1, 0.1, 20 + n, low, high, 0.4)
    b.chips(26, (0.06, 0.14), 31, high=(2.1, 1.0, 5.3))
    settle(b)
    bits = Bits()
    bell(bits, 0.02, 0.0, 6.48, 0.98, tilt=(0, 4), broken=0.4)
    bell(bits, 0.36, 0.05, 5.42, 0.92, tilt=(4, -8), broken=1.0)
    bell(bits, -0.4, -0.04, 4.95, 0.74, "patina", (-3, 5))
    bell(bits, -0.28, 0.05, 2.98, 0.76, tilt=(3, 6), lit=True)
    bell(bits, 0.42, 0.0, 2.2, 0.56, "patina", (0, -6), 0.4)
    for a, c in (((0.02, 0, 6.72), (0.02, 0, 6.42)), ((0.4, 0.02, 6.6), (0.36, 0.05, 5.42)), ((-0.42, -0.02, 6.6), (-0.4, -0.04, 4.95))):
        bits.chain([a, np.add(a, c) / 2, c], link=0.23, wire=0.028)
    for a, c, low in (((0.9, 0.12, 5.55), (-0.85, 0.1, 5.1), 4.8), ((0.85, 0.2, 4.2), (-0.88, 0.2, 4.12), 3.55), ((0.85, 0.02, 4.05), (-0.88, 0.02, 3.85), 3.25),
                      ((0.82, 0.14, 3.9), (-0.86, 0.12, 4.0), 3.02), ((0.8, 0.06, 2.75), (-0.8, 0.08, 2.35), 2.12)):
        bits.chain(swag(a, c, low), link=0.24, wire=0.029)
    for at, zs in ((1.17, (3.98, 4.12)), (-1.16, (3.86, 4.05))):  # wound about the spires
        for h in zs:
            loop = [(at + 0.6 * math.cos(math.tau * k / 9), 0.6 * math.sin(math.tau * k / 9), h + 0.09 * math.cos(math.tau * k / 9), 0.03) for k in range(10)]
            bits.chain(b.cling(loop, 0.05), link=0.24, wire=0.029, steps=1)
    vines(bits, b, ([(2.0, 0.75, -0.15, 0.1), (1.72, 0.55, 0.1, 0.085), (1.5, 0.45, 0.7, 0.065), (1.2, 0.6, 1.4, 0.05), (1.5, 0.35, 2.2, 0.035), (1.3, 0.35, 2.9, 0.015)],
                    [(0.45, 0.8, -0.15, 0.09), (0.72, 0.6, 0.12, 0.08), (1.0, 0.5, 0.8, 0.06), (1.35, 0.5, 1.5, 0.045), (1.05, 0.4, 2.3, 0.03), (1.2, 0.4, 3.0, 0.012)],
                    [(2.05, -0.3, -0.15, 0.09), (1.8, -0.1, 0.1, 0.075), (1.65, 0.0, 0.9, 0.05), (1.6, 0.2, 1.7, 0.03), (1.5, 0.0, 2.4, 0.012)],
                    [(-1.95, 0.7, -0.15, 0.08), (-1.65, 0.5, 0.1, 0.065), (-1.35, 0.45, 0.6, 0.045), (-1.1, 0.5, 1.2, 0.03), (-1.3, 0.4, 1.8, 0.012)]))
    return [b.carve(10500), bits], {"color": (0.45, 0.45, 0.43), "trim": (0.4, 0.31, 0.19), "glow": (1.0, 0.62, 0.12), "lamp": (-0.28, 0.3, 2.0),
                                    "paints": {"root": ROOT, "steel": STEEL, "patina": (0.29, 0.35, 0.29)}}


# --- Challenge ----------------------------------------------------------------

def brow(x, y):
    """A point of the drawing of the two guards (its cell 720 wide), as metres (x, z)."""
    return (357.0 - x) / 76.7, (655.0 - y) / 76.7


## Traced from the drawing, the one on the viewer's left, then the other: the outline of the near sleeve, the folds of
## the cowl, of the sleeve and of the robe.
SLEEVES = {1: ((240, 193), (215, 222), (212, 260), (205, 312), (208, 328), (220, 360), (232, 377), (250, 390), (275, 410), (300, 425), (310, 428), (317, 400), (320, 350), (322, 300),
               (318, 272), (305, 262), (298, 245), (292, 222), (280, 203), (258, 192)),
           -1: ((452, 183), (466, 230), (466, 280), (465, 315), (452, 345), (437, 375), (410, 400), (387, 427), (374, 420), (366, 390), (361, 350), (358, 300), (359, 280), (366, 263),
                (385, 263), (397, 262), (402, 230), (403, 200), (415, 183))}
COWL = {1: (((270, 150), (285, 165), (298, 190), (312, 215), (322, 224)), ((252, 171), (270, 173), (285, 190), (300, 212), (318, 232), (330, 226))),
        -1: (((443, 133), (425, 143), (412, 160), (400, 175), (393, 192)), ((468, 153), (448, 154), (430, 162), (412, 175), (400, 190), (389, 212)))}
CROOK = {1: (((276, 268), (256, 277), (241, 285), (232, 296)), ((290, 271), (268, 281), (252, 298)), ((240, 300), (228, 330), (232, 360)),
             ((262, 215), (268, 235), (262, 256)), ((268, 320), (255, 340), (248, 357), [0.06, 0.05])),
         -1: (((398, 263), (415, 275), (426, 291)), ((394, 266), (402, 295), (412, 320), (426, 346)), ((440, 215), (432, 240), (414, 252)),
              ((446, 290), (440, 325), (424, 360)))}
ROBE = {1: (((212, 385), (206, 450), (196, 530), (172, 590), (150, 636)), ((232, 392), (228, 450), (218, 520), (200, 580), (180, 640)), ((252, 405), (248, 450), (243, 520), (232, 590), (212, 645)),
            ((270, 415), (268, 450), (264, 530), (256, 580), (246, 612), (247, 646), [0.21, 0.27]), ((290, 425), (288, 500), (285, 580), (280, 646)), ((312, 428), (312, 520), (314, 600), (316, 646), [0.19, 0.28])),
        -1: (((472, 200), (478, 260), (488, 340), (500, 430), (515, 520), (540, 600), (560, 640)), ((487, 220), (500, 300), (510, 380), (525, 460), (545, 540), (575, 612)), ((437, 402), (442, 450), (452, 520), (462, 600), (470, 642)),
             ((468, 335), (475, 420), (485, 500), (500, 580), (520, 640), [0.21, 0.24]), ((402, 415), (403, 480), (407, 550), (405, 610), (401, 650), [0.2, 0.26]), ((420, 405), (425, 470), (430, 540), (435, 625)))}
FACE = ((-0.6, 7.02), (0.02, 6.99), (0.3, 6.87), (0.44, 6.66), (0.62, 6.34), (0.6, 6.1), (0.5, 5.7), (-0.6, 5.7))
OUT = 21.0
LIT = (0.26, 0.22, 4.1)


def pleats(value):
    """Folds of cloth: broad backs, narrow valleys, about -0.6 to 0.4."""
    return np.abs(np.sin(0.5 * value)) ** 0.7 - 0.6


def guard(b, side, seed):
    """One of the two. It is given in its own place: u away from the other one, v to the viewer, both turned a little out."""
    put = lambda s: moved(s, (0, 0, -OUT), mirror=side < 0)  # noqa: E731
    low, high = ((-0.3, -2.4, DEEP - 0.1), (3.8, 1.6, 7.7)) if side > 0 else ((-3.8, -2.4, DEEP - 0.1), (0.3, 1.6, 7.7))
    mine = Block(low, high, b.step)
    _, x, y, z = mine.part()
    c, s = math.cos(OUT * RAD), math.sin(OUT * RAD)
    u, v = side * x * c - y * s, side * x * s + y * c
    zs = [-1.1, 0.0, 0.35, 0.9, 1.6, 2.7, 3.3, 4.5, 5.2, 5.75, 6.05]
    mid = np.interp(z, zs, [1.82, 1.8, 1.74, 1.61, 1.48, 1.36, 1.31, 1.24, 1.22, 1.18, 1.1]).astype(np.float32)
    wide = np.interp(z, zs, [1.6, 1.58, 1.48, 1.28, 1.13, 1.0, 0.95, 0.88, 0.8, 0.62, 0.3]).astype(np.float32)
    thick = np.interp(z, zs, [1.42, 1.4, 1.3, 1.12, 1.0, 0.93, 0.92, 0.96, 0.98, 0.8, 0.4]).astype(np.float32)
    round_ = np.arctan2(v / thick, (u - mid) / wide)  # 0 at its back, pi towards the other
    sway = mine.noise(1.6, seed, stretch=(1, 1, 4))
    # Long folds behind, deep at the ground and gone at the shoulders; those in front are drawn.
    fall = np.interp(z, [0.0, 1.5, 3.5, 5.6], [0.24, 0.2, 0.13, 0.03]) * ramp(0.75, -0.1, v)
    mine.d = np.maximum((np.hypot((u - mid) / wide, v / thick) - 1.0) * 0.5 * (wide + thick) - fall * pleats(13.0 * round_ + 0.7 * sway), z - 6.1).astype(np.float32)
    mine.draw(ROBE[side], brow, 0.19, 0.17, 0.1)
    mine.melt([put(ball((1.25, 0.56 * h, 5.55), (0.52, 0.46, 0.5))) for h in (-1, 1)], 0.2)
    # The wide sleeves, thin below, open towards the other one.
    lies = lambda u: np.interp(u, [0.15, 0.6, 1.1, 1.8], [0.3, 0.62, 0.84, 0.9])  # noqa: E731
    edge = [((abs(a) - s * lies(abs(a))) / c, h) for a, h in (brow(*p) for p in SLEEVES[side])]
    first = 10 if side > 0 else 7
    hollow = [(a - 0.8, h) if first <= k < 14 else (a, h) for k, (a, h) in enumerate(edge)]
    front = np.array(sorted(edge[first:14], key=lambda p: p[1]))
    slits = []
    for h in (-1, 1):
        off = v * h - lies(u)
        half = np.interp(u, [0.15, 0.6, 1.1, 1.8], [0.3, 0.36, 0.4, 0.4]) * (0.72 + 0.28 * ramp(3.0, 4.6, z))
        p, q = stone.polygon(u, z, edge) + 0.08, np.abs(off) - half + 0.08
        bag = np.minimum(np.maximum(p, q), 0.0) + np.hypot(np.maximum(p, 0.0), np.maximum(q, 0.0)) - 0.08
        mine.d = stone.blend(mine.d, bag, 0.05).astype(np.float32)
        slits.append(np.maximum(np.maximum(np.abs(off) - half, stone.polygon(u, z, hollow)) + 0.13, np.maximum(u - np.interp(z, front[:, 1], front[:, 0]) - 0.35, z - 4.8)))
    mine.draw(CROOK[side], brow, 0.17, 0.065, 0.09)
    # The cowl lies on the shoulders in two rolls, higher behind.
    turn = np.abs(round_)
    for at, radii, hem in (((1.16, 0, 5.72), (0.86, 1.02, 0.66), (5.72, 5.86, 5.98, 5.62, 5.36)), ((1.02, 0, 6.1), (0.66, 0.74, 0.62), (6.3, 6.3, 6.25, 5.86, 5.58))):
        roll = Block(low, high, b.step)
        roll.melt(put(ball(at, radii)))
        cut = np.interp(turn, [0.0, 1.2, 1.9, 2.5, math.pi], hem) + 0.04 * sway
        roll.d = np.maximum(roll.d, (cut - z) * 0.9).astype(np.float32)
        mine.d = stone.blend(mine.d, roll.d, 0.08).astype(np.float32)
    # The hood is cut back at the sides, so that the face without a face looks out of it; the brow touches the other's.
    hood = Block(low, high, b.step)
    hood.melt([put(ball((0.53, 0, 6.85), (0.55, 0.5, 0.62), (0, -6, 0))), put(limb((0.62, 0, 6.75), (0.98, 0, 6.2), 0.48, 0.5)), put(limb((0.36, 0, 7.33), (0.72, 0, 7.3), 0.08, 0.14))], 0.14)
    hood.d = np.maximum(hood.d, -stone.polygon(u, z, FACE)).astype(np.float32)
    mine.d = stone.blend(mine.d, hood.d, 0.03).astype(np.float32)
    mine.draw(COWL[side], brow, 0.13, 0.08, 0.06)
    mine.chisel(120, 0.4, (0.008, 0.024), seed + 5, bulge=0.035)
    for slit in slits:  # after the chisel, which would eat the thin walls
        mine.d = np.maximum(mine.d, -slit).astype(np.float32)
    mine.cut(put(ball((0.42, 0, 6.5), (0.42, 0.4, 0.62), (0, -26, 0))), 0.02)
    mine.melt([put(ball((0.42, 0, 6.52), (0.32, 0.3, 0.5), (0, -26, 0))), put(limb((0.62, 0, 6.2), (0.9, 0, 5.7), 0.24, 0.34))], 0.05)
    for h in (-1, 1):
        mine.melt([put(limb((0.85, 0.66 * h, 4.7), (0.4, 0.34 * h, 4.9), 0.2, 0.18)), put(limb((0.4, 0.34 * h, 4.9), (0.19, 0.18 * h, 5.14), 0.18, 0.15)), put(ball((0.13, 0.17 * h, 5.38), (0.11, 0.21, 0.34)))], 0.05)
    cut, _, _, _ = b.part(low, high)
    whole = b.d[cut]
    n = [min(i, j) for i, j in zip(whole.shape, mine.d.shape)]
    whole[:n[0], :n[1], :n[2]] = np.minimum(whole[:n[0], :n[1], :n[2]], mine.d[:n[0], :n[1], :n[2]])


def altar_challenge():
    b = Block((-3.8, -2.4, DEEP - 0.1), (3.8, 1.6, 7.7), 0.04)
    guard(b, 1, 3)
    guard(b, -1, 14)
    b.draw((((197, 541), (215, 526), (228, 508), (245, 495)), ((408, 573), (420, 566), (437, 550)), ((432, 430), (447, 465), (465, 478), (485, 493)), ((493, 337), (510, 352), (526, 362))), brow, 0.045, 0.09, 0.0)
    for at, size, seed in (((-1.7, 1.25, 0.08), (0.55, 0.4, 0.38), 5), ((-2.25, 1.15, 0.0), (0.3, 0.26, 0.2), 6), ((0.02, 1.45, -0.02), (0.26, 0.2, 0.15), 7), ((2.5, 0.95, 0.0), (0.24, 0.26, 0.16), 8)):
        b.melt(rock(at, size, seed))
    b.crack((2.4, 0, 1.2), (0.7, 0.5, 0.6), 0.03, 0.13, 0.12, 43, (1.2, -2.2, 0.3), (3.7, 0, 2.6), 0.5)
    b.crack((-2.2, 0, 2.4), (-0.7, -0.5, 0.6), 0.03, 0.13, 0.12, 44, (-3.7, -2.2, 1.4), (-1.2, 0, 3.4), 0.5)
    b.chips(8, (0.06, 0.12), 9, high=(3.8, 1.6, 2.4))
    settle(b)
    bits = Bits()
    c, s = math.cos(OUT * RAD), math.sin(OUT * RAD)
    for side in (-1, 1):  # fingers, palm to palm with those of the other
        at = lambda u, v, h, r: (side * (u * c + v * s), v * c - u * s, h, r)  # noqa: E731, B023
        for hand in (-1, 1):
            mid = 0.17 * hand
            for k in range(4):
                v = mid + (k - 1.5) * 0.1
                tall = 6.14 - 0.05 * abs(k - 1.4) ** 1.5 - (0.09 if k == 3 else 0.0)
                bits.tube([at(0.12, v, 5.46, 0.065), at(0.095, v, 5.8, 0.06), at(0.062, mid + (v - mid) * 0.9, tall, 0.034)], "body", sides=6, steps=3)
            bits.tube([at(0.17, mid - 0.13, 5.28, 0.065), at(0.21, mid - 0.17, 5.5, 0.055), at(0.18, mid - 0.15, 5.7, 0.028)], "body", sides=5, steps=3)
    # The light they keep: a splinter of it hangs under their hands, seen between the sleeves.
    bits.rings([[(LIT[0] + w * math.cos(math.tau * k / 6 + 0.3 * h), LIT[1] + w * math.sin(math.tau * k / 6 + 0.3 * h), LIT[2] + h) for k in range(6)] for h, w in ((-0.7, 0.004), (-0.15, 0.085), (0.15, 0.1), (0.75, 0.004))], "neon")
    return [b.carve(27000), bits], {"color": (0.4, 0.41, 0.42), "trim": (0.5, 0.49, 0.46), "glow": (0.62, 0.3, 1.0), "lamp": LIT}


# --- Terminal -----------------------------------------------------------------

COLUMNS, ROWS = 15, (1.25, 2.25, 3.25)
NICHE = (0.235, 0.5)  # half its width; how high its sides go under the arch
DOOR = (0.6, 0.38, 0.72)  # the way in at the foot: where, half its width, its sides
# What is in them, a row a line, from the back round by the viewer's left: nothing, a door, linen, candles.
KEPT = (".d.wd.wdld..w.d", "w.d..l.dw..d.l.", ".l.d..dw.l.w.d.")


def arch(t, h, half, tall):
    """The distance to an arched opening: t across, h up from its sill."""
    return np.where(h > tall, np.hypot(t, h - tall) - half, np.maximum(np.abs(t) - half, -h))


def terminal():
    b = Block((-3.9, -3.9, DEEP - 0.1), (3.9, 3.9, 6.4), 0.038)
    _, x, y, z = b.part()
    r, a = np.hypot(x, y), np.arctan2(-x, y)  # the angle grows to the viewer's right
    body = np.interp(z, [-1.1, 0.0, 1.0, 2.4, 4.4, 6.2], [2.3, 2.26, 2.1, 2.02, 2.06, 2.16]).astype(np.float32)
    twist = b.noise(1.1, 3, stretch=(1, 1, 5))
    n = np.round(a / math.tau * COLUMNS)
    across = a - n * math.tau / COLUMNS
    # Bark turned to stone: a broad rib between every two columns of niches, a finer one beside it.
    rib = np.abs(np.sin(0.5 * COLUMNS * a + 0.16 * twist)) ** 1.6
    fine = np.abs(np.sin(1.5 * COLUMNS * a + 0.9 * twist)) ** 0.7
    skin = body + 0.12 * rib + 0.07 * fine * ramp(4.0, 4.6, z) - 0.04
    b.d = ((r - skin) * 0.95).astype(np.float32)
    for at, reach, thick, bend in ((-1.5, 3.8, 0.56, 0.12), (-0.98, 3.2, 0.5, -0.1), (-0.42, 3.55, 0.58, 0.1), (0.13, 3.25, 0.5, -0.08), (1.06, 3.3, 0.54, 0.08), (1.6, 3.75, 0.56, -0.12),
                                   (2.15, 3.3, 0.5, 0.1), (2.75, 3.5, 0.54, 0.1), (-2.72, 3.2, 0.5, -0.1), (-2.12, 3.5, 0.54, 0.1)):
        line = []
        for far, h, w, side in ((1.75, 1.7, 0.5, 0.0), (2.1, 1.0, 0.82, 0.3), (2.75, 0.42, 0.7, 0.8), (reach + 0.15, -0.2, 0.3, 1.8)):
            line.append((-math.sin(at + bend * side) * far, math.cos(at + bend * side) * far, h, w * thick))
        b.melt(root(line), 0.3)
    b.melt([limb((-1.85 * math.sin(-1.4), 1.85 * math.cos(-1.4), 4.25), (-2.55 * math.sin(-1.4), 2.55 * math.cos(-1.4), 4.95), 0.4, 0.3)], 0.14)  # a branch, sawn off
    b.trim(lambda x, y, z: np.where((x > 2.1) & (z > 4), 0.7 * z + 0.55 * x - 4.72, -1.0), low=(2.0, -1, 4), high=(3.6, 1.5, 6.3))
    b.chisel(230, 0.5, (0.012, 0.04), 5, bulge=0.03)
    # A rim broken off at different heights, and nothing inside.
    ends = np.array([-3.3, -2.7, -2.05, -1.62, -1.0, -0.62, -0.2, 0.42, 0.86, 1.32, 1.9, 2.5, 3.3])
    tops = np.array([5.75, 5.2, 5.95, 5.55, 5.9, 5.3, 4.95, 5.25, 5.75, 5.4, 5.9, 5.3, 5.75])
    lean = np.array([0.2, -0.3, 0.15, -0.3, 0.2, -0.3, 0.25, 0.35, -0.2, 0.3, -0.2, 0.3, 0.2])
    along = a + 0.045 * twist
    m = np.clip(np.searchsorted(ends, along.ravel()).reshape(b.d.shape) - 1, 0, len(tops) - 1)
    rim = tops[m] + lean[m] * (along - ends[m]) + 0.2 * (r - 1.8) * np.where(m % 2, 1.0, -0.6)
    b.d = np.maximum(b.d, (z - rim) * 0.9)
    split = np.min(np.abs(along[..., None] - ends[[1, 3, 5, 6, 7, 9, 11]]), axis=-1) * r  # some pieces stand apart
    b.d = np.maximum(b.d, np.minimum(0.05 * ramp(4.2, 5.2, z) - split, z - 4.3))
    b.d = np.maximum(b.d, -np.maximum(r - 1.5 - 0.06 * twist, (4.1 - z) * 0.8))
    b.chips(18, (0.1, 0.22), 14, low=(-3, -3, 4.4))
    # The openings, each in a frame of its own.
    hole, deep = np.full(b.d.shape, 9.0, np.float32), np.zeros(b.d.shape, np.float32)
    kinds = [np.array([{".": 0, "d": 1, "w": 2, "l": 3}[c] for c in row]) for row in KEPT]
    for row, sill in enumerate(ROWS):
        d = arch(across * body, z - sill, *NICHE)
        kind = kinds[row][(np.clip(n, -7, 7) + 7).astype(int)]
        near = d < hole
        hole, deep = np.where(near, d, hole), np.where(near, np.where(kind == 1, 0.1, 0.45), deep)
    way = arch((a - DOOR[0]) * body, z + 0.05, DOOR[1], DOOR[2])
    near = way < hole
    hole, deep = np.where(near, way, hole), np.where(near, 0.85, deep)
    frame = np.maximum(np.maximum(hole - 0.07, r - body - 0.05), body - 0.35 - r)
    b.d = np.minimum(b.d, np.where(z < 4.3, frame, 9.0))
    b.d = np.maximum(b.d, -np.maximum(hole, body - deep - r)).astype(np.float32)
    for n_, (at, way_, low, high) in enumerate((((0.9, 1.8, 5.0), (1, 0.4, 0.3), (0, 0.8, 4.35), (2, 2.6, 6.3)), ((-1.9, -0.8, 5), (0.4, 1, 0.2), (-2.6, -2, 4.35), (-1.2, 0.2, 6.2)), ((1.0, -1.8, 4.9), (1, 0.3, 0.3), (0, -2.6, 4.35), (2, -1, 6.2)))):
        b.crack(at, way_, 0.03, 0.2, 0.12, 50 + n_, low, high, 0.45)
    for at, size, seed in (((0.95, 3.45, 0.0), (0.4, 0.32, 0.28), 5), ((0.4, 3.6, 0.0), (0.18, 0.16, 0.12), 9), ((-2.0, 3.1, 0.0), (0.24, 0.28, 0.2), 6), ((3.2, 2.1, 0.0), (0.3, 0.26, 0.22), 8)):
        b.melt(rock(at, size, seed))
    settle(b)
    bits = Bits()
    for row, sill in enumerate(ROWS):
        wall = float(np.interp(sill + 0.3, [0.0, 1.0, 2.4, 4.4], [2.26, 2.1, 2.02, 2.06]))
        for k in range(COLUMNS):
            kind, at = KEPT[row][k], (k - 7) * math.tau / COLUMNS
            out, right = Vector((-math.sin(at), math.cos(at), 0.0)), Vector((-math.cos(at), -math.sin(at), 0.0))
            place = lambda t, back, h: out * (wall - back) + right * t + Vector((0, 0, sill + h))  # noqa: E731, B023
            if kind == "d":  # a ring to pull it by, on a boss
                ring = [(*place(0.075 * math.cos(math.tau * j / 7), 0.045, 0.33 + 0.075 * math.sin(math.tau * j / 7)), 0.02) for j in range(7)]
                bits.tube(ring, "steel", sides=3, steps=1, close=True)
                bits.tube([(*place(0, 0.12, 0.4), 0.05), (*place(0, 0.05, 0.4), 0.035)], "steel", sides=5, steps=1)
            elif kind == "l":  # two candles
                for t, tall in ((-0.085, 0.17), (0.075, 0.25)):
                    bits.tube([(*place(t, 0.17, 0.0), 0.062), (*place(t, 0.17, tall), 0.052)], "plate", sides=6, steps=1)
                    bits.tube([(*place(t, 0.17, tall), 0.014), (*place(t, 0.17, tall + 0.06), 0.045), (*place(t, 0.165, tall + 0.2), 0.004)], "neon", sides=5, steps=2)
            elif kind == "w":  # somebody small, wrapped, with an end of the cloth hanging out
                lean = 9.0 * (-1) ** k
                bits.turned_on(tuple(place(0.02, 0.22, 0.0)), [(0.13, 0.0), (0.185, 0.05), (0.19, 0.13), (0.175, 0.17), (0.18, 0.21), (0.15, 0.29), (0.155, 0.33), (0.1, 0.4), (0.115, 0.47), (0.105, 0.55), (0.05, 0.62), (0.0, 0.64)],
                               "plate", sides=10, tilt=(lean, 0.5 * lean), dent=lambda a_, n_: (0.012 * math.cos(3 * a_ + 1.7 * n_), 0.02 * math.sin(a_ + n_)))
                strip = [((-0.1, 0.14, 0.05), (0.13, 0.14, 0.05)), ((-0.11, -0.05, 0.03), (0.12, -0.05, 0.03)), ((-0.08, -0.13, -0.16), (0.13, -0.13, -0.12)), ((-0.1, -0.12, -0.33), (0.07, -0.12, -0.42))]
                pts = [place(*p) for pair in strip for p in pair]
                bits.add(pts, [(2 * j, 2 * j + 1, 2 * j + 3, 2 * j + 2) for j in range(3)] + [(2 * j + 2, 2 * j + 3, 2 * j + 1, 2 * j) for j in range(3)], "plate")
    return [b.carve(25000), bits], {"color": (0.43, 0.44, 0.44), "trim": (0.55, 0.47, 0.34), "glow": (0.06, 0.9, 0.72), "lamp": (-1.0, 2.35, 1.7), "paints": {"steel": STEEL}}


# --- Exchanger ----------------------------------------------------------------

def exchanger():
    radius, mid = 2.74, 2.78
    parts, bits = [], Bits()
    ring = lambda deg, r, y: (-r * math.cos(deg * RAD), y, mid + r * math.sin(deg * RAD))  # noqa: E731
    for surface, first, last, joints, shifts, seed in (
            ("body", 80.0, 285.0, (112.0, 146.0, 187.0, 222.0, 256.0), (0.0, 0.04, -0.02, 0.16, 0.08, 0.0), 3),
            ("plate", -75.0, 62.0, (-46.0, -15.0, 16.0, 41.0), (0.0, 0.05, -0.03, 0.04, 0.0), 8)):
        b = Block((-3.95, -1.3, DEEP - 0.1), (3.95, 1.3, 6.8), 0.034)
        _, x, y, z = b.part()
        r, turn = np.hypot(x, z - mid), np.degrees(np.arctan2(z - mid, -x))  # from the viewer's right against the clock
        turn = np.where(turn < 0.0, turn + 360.0, turn) if surface == "body" else turn
        jag = b.noise(0.45, seed) + 0.5 * b.noise(0.17, seed + 1)
        arc = r * RAD  # metres to a degree
        n = np.searchsorted(np.array(joints), (turn + 1.0 * jag).ravel()).reshape(jag.shape)
        rng = np.random.default_rng(seed)
        side = rng.uniform(-0.05, 0.05, len(shifts))[n]
        u, v = r - radius - np.array(shifts)[n], np.abs(y - side)
        # An outer band that stands out, a groove, and an inner one that lies deeper.
        deep = 0.62 + 0.09 * ramp(0.08, 0.12, u) - 0.12 * ramp(-0.17, -0.21, u) - 0.08 * ramp(0.055, 0.03, np.abs(u - 0.02))
        p, q = np.abs(u) - 0.46, v - deep
        d = np.maximum(np.maximum(p, q), (p + q + 0.12) * 0.7071)
        d = np.maximum(d, np.maximum(first - turn, turn - last) * arc + 0.1 * jag)
        for j in joints:
            gap = 0.02 - np.abs(turn + 1.0 * jag - j) * arc
            if j == 187.0:  # here it broke, and the lower part slid out
                d = np.maximum(d, 0.1 + 0.07 * jag - 0.05 * (r - radius) - np.abs(turn - j) * arc)
            else:
                d = np.maximum(d, np.where(d > -0.13, gap, -1.0))
        b.d = d.astype(np.float32)
        b.chisel(60, 0.42, (0.01, 0.035), seed + 20, bulge=0.05)
        for k, j in enumerate(((130.0, 0.5), (205.0, 0.3)) if surface == "body" else ((-30.0, 0.6), (30.0, 0.5))):
            c, s = math.cos(j[0] * RAD), math.sin(j[0] * RAD)
            at = (-radius * c, 0.0, mid + radius * s)
            b.crack(at, (s + j[1] * c, 0.25 * j[1], c - j[1] * s), 0.026, 0.14, 0.12, seed + 30 + k, np.subtract(at, 0.75), np.add(at, 0.75), 0.45)
        b.chips(9, (0.1, 0.22), seed + 40)
        s = 1.0 if surface == "body" else -1.0
        b.melt(slab((0.75 * s, 0.0, -0.6), (0.95, 0.66, 0.48)), 0.1)  # what it stands on is in the ground
        for at, size, k in ((((2.5, 0.95, 0.02), (0.42, 0.32, 0.36), 2), ((2.95, 0.55, 0.0), (0.3, 0.28, 0.24), 3), ((1.7, 1.02, -0.02), (0.24, 0.2, 0.2), 4), ((2.1, -0.95, 0.0), (0.34, 0.26, 0.26), 5))
                            if surface == "body" else (((-2.35, 0.98, 0.0), (0.34, 0.26, 0.26), 12), ((-2.85, 0.7, -0.02), (0.22, 0.2, 0.16), 13))):
            b.melt(rock(at, size, k))
        settle(b)
        parts.append(b.carve(10500, surface))
        if surface == "body":
            vines(bits, b, ([(*ring(99, 3.2, -0.1), 0.03), (*ring(99, 3.28, 0.2), 0.05), (*ring(100, 3.3, 0.55), 0.06), (*ring(103, 2.95, 0.74), 0.055), (*ring(106, 2.5, 0.66), 0.045), (*ring(108, 2.25, 0.4), 0.03)],
                            [(3.5, 0.9, -0.15, 0.1), (3.1, 0.85, 0.1, 0.085), (2.75, 0.7, 0.7, 0.07), (3.05, 0.6, 1.3, 0.055), (2.8, 0.6, 2.0, 0.04), (3.1, 0.6, 2.5, 0.015)],
                            [(2.1, 1.2, -0.15, 0.09), (2.2, 0.9, 0.1, 0.08), (2.35, 0.7, 0.7, 0.06), (2.6, 0.7, 1.2, 0.045), (2.35, 0.6, 1.7, 0.02)]))
            for deg, low in ((104, 1.0), (107, 0.55), (118, 0.8)):  # ends that hang free
                at = Vector(ring(deg, 2.3, 0.4))
                bits.tube([(*at, 0.03), (at.x + 0.05, at.y + 0.02, at.z - 0.5 * low, 0.02), (at.x + 0.02, at.y, at.z - low, 0.006)], "root", sides=4, steps=2)
        else:
            vines(bits, b, ([(-3.4, 0.9, -0.15, 0.09), (-2.95, 0.8, 0.1, 0.075), (-2.6, 0.7, 0.6, 0.06), (-2.95, 0.7, 1.2, 0.045), (-2.75, 0.6, 1.8, 0.03), (-3.0, 0.6, 2.3, 0.012)],
                            [(-2.3, 1.2, -0.15, 0.08), (-2.4, 0.9, 0.1, 0.065), (-2.3, 0.7, 0.7, 0.045), (-2.6, 0.7, 1.3, 0.02)]))
    # The water: it stands upright in the ring as if in a bowl.
    rim = radius - 0.38
    for front in (-1, 1):
        steps, sides = (0.2, 0.42, 0.62, 0.8, 0.93, 1.0), 44
        pts, faces = [(0.0, 0.1 * front, mid)], [((0, 1 + j, 1 + (j + 1) % sides) if front > 0 else (0, 1 + (j + 1) % sides, 1 + j)) for j in range(sides)]
        for k, f in enumerate(steps):
            for j in range(sides):
                a = math.tau * j / sides
                pts.append((rim * f * math.cos(a), front * (0.1 if f < 1.0 else 0.0), mid + rim * f * math.sin(a)))
        for k in range(len(steps) - 1):
            for j in range(sides):
                quad = (1 + k * sides + j, 1 + k * sides + (j + 1) % sides, 1 + (k + 1) * sides + (j + 1) % sides, 1 + (k + 1) * sides + j)
                faces.append(quad[::-1] if front > 0 else quad)
        bits.add(pts, [f[::-1] for f in faces], "glass")
    bits.chain(swag(ring(106, 2.26, 0.42), ring(147, 2.26, 0.42), mid + 1.2), link=0.24, wire=0.029)
    return parts + [bits], {"color": (0.31, 0.33, 0.35), "trim": (0.7, 0.67, 0.6), "glow": (0.42, 1.0, 0.55), "lamp": (0.0, 0.0, 2.8),
                            "paints": {"glass": (0.36, 0.56, 0.47), "root": ROOT, "steel": STEEL}}


# --- Record stone -------------------------------------------------------------

def seat(x, y):
    """A point of the drawing of the seated figure (its cell 720 wide), as metres (x, z)."""
    return (360.0 - x) / 86.6, (655.0 - y) / 86.6


## Traced from the drawing: the opening of the hood, the hem of the mantle, and the folds.
OPENING = ((298, 182), (313, 160), (330, 160), (358, 167), (366, 156), (369, 172), (380, 185), (393, 213), (408, 235), (410, 250), (404, 270), (385, 285), (365, 297), (352, 296), (340, 288), (318, 278), (312, 262), (312, 235), (305, 210))
HEM = ((255, 362), (270, 355), (290, 345), (320, 325), (348, 303), (372, 312), (400, 312), (425, 303), (450, 285), (475, 263), (500, 256), (520, 258))
MANTLE = (((284, 313), (310, 300), (335, 297)), ((277, 332), (305, 319), (332, 304)), ((410, 287), (440, 263), (465, 246), (488, 238)), ((398, 300), (430, 285), (458, 262), (480, 250)),
          ((420, 262), (438, 245), (458, 224)), ((425, 175), (432, 205), (428, 240), (412, 268)), ((400, 140), (412, 180), (418, 215)))
WRAPPED = ((300, 290), (350, 300), (362, 330), (380, 355), (400, 385), (420, 410), (445, 436), (445, 470), (300, 470))
WRAP = (((334, 322), (345, 345), (365, 375), (385, 405), (410, 435), (430, 446)), ((318, 345), (333, 380), (352, 412), (378, 440)), ((420, 302), (410, 330), (393, 350), (387, 362)), ((443, 300), (440, 340), (428, 370), (416, 393)))
BELT = (((322, 431), (350, 441), (400, 452), (440, 438), (487, 432)), ((335, 456), (380, 466), (420, 468), (470, 455), (493, 443)))
ARM = (((262, 426), (280, 418), (300, 428), (314, 441)), ((258, 446), (278, 438), (300, 448)), ((290, 372), (299, 398), (311, 425)), ((277, 365), (272, 390), (264, 412)), ((316, 330), (318, 370), (320, 410), (317, 450), [0.15, 0.16]),
       ((262, 470), (248, 492), (232, 508)))
LAP = (((262, 508), (270, 530), (290, 546), (320, 557), (360, 561), (415, 548)), ((203, 536), (225, 560), (250, 580), (290, 600), (330, 602), (385, 588)), ((183, 578), (215, 608), (260, 626), (320, 635), (395, 626)),
       ((446, 505), (470, 520), (484, 548)), ((425, 575), (445, 590), (455, 620)))


def tablet(at, half, tall, thick, rot):
    """A slab with a rounded top."""
    turn = stone.turned(rot)

    def dist(x, y, z):
        p = stone._local(x, y, z, at, turn)
        return np.maximum(arch(p[0], p[2], half, tall), np.abs(p[1]) - thick)
    reach = np.full(3, tall + half + thick)
    return dist, np.asarray(at) - reach, np.asarray(at) + reach


def record_stone():
    size = ((-3.9, -2.1, DEEP - 0.1), (3.9, 3.2, 6.8))
    b = Block(*size, 0.04)
    _, x, y, z = b.part()
    sway = b.noise(1.6, 3)
    round_ = np.arctan2(-x - 0.3, y)
    # The lap: legs crossed under a heavy robe.
    b.melt([ball((0.1, 0.8, 0.6), (1.7, 1.35, 0.95)), limb((0.5, 0.0, 1.0), (1.56, 0.95, 0.9), 0.8, 0.74), limb((-0.6, 0.0, 1.0), (-1.48, 0.95, 0.9), 0.8, 0.74),
            limb((1.55, 1.0, 0.6), (-0.4, 1.7, 0.45), 0.58, 0.44), limb((-1.5, 1.0, 0.6), (0.45, 1.7, 0.45), 0.58, 0.44)], 0.2)
    b.melt([ball((0.05, 0.35, 0.0), (2.15, 1.7, 0.36)), slab((0, 0.35, -0.6), (1.9, 1.4, 0.45), None, 0.2)], 0.25)
    b.d -= (0.1 * pleats(17.0 * round_ + 1.1 * sway) * ramp(2.1, 1.2, z) * ramp(0.05, 0.8, z) * ramp(0.5, -0.2, y)).astype(np.float32)
    b.draw(LAP, seat, 0.26, 0.15, 0.13)
    # Trunk and belt, the robe crossed over the breast.
    chest = Block(*size, b.step)
    chest.melt([limb((-0.25, -0.2, 1.4), (-0.38, -0.15, 3.3), 0.92, 0.9), ball((-0.38, -0.12, 3.75), (0.98, 0.84, 0.85))], 0.3)
    chest.d -= (0.13 * pleats(11.0 * round_ + 0.8 * sway) * ramp(0.1, -0.3, y) * ramp(4.1, 3.4, z)).astype(np.float32)
    chest.d -= (0.09 * ramp(0.03, -0.02, np.abs(z - 2.33 - 0.03 * x) - 0.2)).astype(np.float32)
    over = np.array([seat(*p) for p in WRAPPED])
    chest.d = np.minimum(chest.d, np.where(y > -0.2, np.maximum(chest.d - 0.11, stone.polygon(x, z, over)), 9.0)).astype(np.float32)
    chest.draw(WRAP, seat, 0.17, 0.09, 0.08)
    chest.draw(BELT, seat, 0.08, 0.08, 0.03)
    b.d = stone.blend(b.d, chest.d, 0.05)
    # The arm that is left, in a wide sleeve that falls into the lap, its hand under the book.
    arm = Block(*size, b.step)
    arm.melt([limb((0.72, -0.12, 4.15), (0.98, 0.15, 2.75), 0.52, 0.46), limb((0.98, 0.15, 2.75), (1.15, 0.75, 1.9), 0.46, 0.55), limb((1.15, 0.75, 1.9), (1.5, 1.0, 1.52), 0.5, 0.26)], 0.16)
    arm.cut(limb((0.95, 0.85, 1.95), (0.6, 1.5, 1.95), 0.27, 0.33), 0.03)
    arm.d -= (0.12 * pleats(9.0 * np.arctan2(x - 1.0, y - 0.1) + 0.8 * sway) * ramp(0.1, -0.3, y) * ramp(3.9, 3.3, z)).astype(np.float32)
    arm.draw(ARM, seat, 0.16, 0.09, 0.08)
    b.d = stone.blend(b.d, arm.d, 0.1).astype(np.float32)
    # The other one broke off above the elbow.
    stump = Block(*size, b.step)
    stump.melt([limb((-1.5, -0.12, 4.25), (-1.85, 0.0, 2.6), 0.37, 0.34)])
    ragged = 0.09 * b.noise(0.35, 6)
    stump.d = np.maximum(stump.d, (2.98 + ragged - z) * 0.9)
    stump.d = stump.d.astype(np.float32)
    stump.chisel(20, 0.45, (0.02, 0.05), 4, bulge=0.02)
    b.d = np.minimum(b.d, stump.d)
    # The mantle: from the hood over both shoulders, its hem climbing to the broken side.
    cape = Block(*size, b.step)
    cape.melt([ball((-0.38, -0.16, 4.18), (1.5, 1.04, 0.66)), limb((-0.32, -0.12, 4.25), (-0.18, 0.0, 4.95), 1.02, 0.86)], 0.3)
    cape.d -= (0.13 * pleats(10.0 * round_ + 0.8 * sway) * ramp(4.9, 4.2, z) * ramp(0.2, -0.2, y)).astype(np.float32)
    line = np.array(sorted(seat(*p) for p in HEM))
    hem = np.interp(x, line[:, 0], line[:, 1])
    hem = hem + (3.35 + 0.1 * np.cos(4.0 * round_) - hem) * ramp(0.3, -0.35, y)
    cape.d = np.maximum(cape.d, (hem - z) * 0.85).astype(np.float32)
    b.d = stone.blend(b.d, cape.d, 0.015).astype(np.float32)
    # The hood, bowed over the book and turned a little aside.
    bow = lambda s: moved(s, (-12, 0, 0), (0, -0.2, 4.5))  # noqa: E731
    hood = Block(*size, b.step)
    hood.melt([bow(ball((-0.07, -0.05, 5.55), (0.82, 0.95, 0.95))), bow(limb((-0.12, -0.3, 5.45), (-0.32, -0.32, 4.6), 0.78, 0.98)), bow(limb((0.05, 0.0, 6.42), (-0.25, -0.35, 6.3), 0.1, 0.24))], 0.18)
    hood.d -= (0.09 * pleats(24.0 * np.arctan2(x + 0.12, 7.6 - z) + 0.8 * sway) * ramp(6.1, 5.3, z) * ramp(0.2, -0.3, y)).astype(np.float32)
    b.d = stone.blend(b.d, hood.d, 0.03).astype(np.float32)
    b.draw(MANTLE, seat, 0.14, 0.08, 0.07)
    b.chisel(70, 0.4, (0.008, 0.022), 5, bulge=0.045)
    # Its opening, with a rolled edge, and under it a face without a face.
    flat = np.array([seat(*p) for p in OPENING])
    rim = np.concatenate([a + (c - a) * np.linspace(0, 1, 4, endpoint=False)[:, None] for a, c in zip(flat, np.roll(flat, -1, 0))])
    depth = b.front(rim[:, 0], rim[:, 1])
    depth = sum(np.roll(depth, k) for k in range(-3, 4)) / 7.0
    rim, depth = np.concatenate([rim, rim[:1]]), np.append(depth, depth[0])
    b.d = np.maximum(b.d, -np.maximum(stone.polygon(x, z, flat), 0.18 - y)).astype(np.float32)
    b.melt([limb((p[0], d - 0.05, p[1]), (q[0], e - 0.05, q[1]), 0.075, 0.075) for p, q, d, e in zip(rim, rim[1:], depth, depth[1:])], 0.03)
    b.melt([ball((0.13, 0.42, 5.2), (0.36, 0.34, 0.56), (-12, 0, -8)), limb((0.1, 0.25, 4.75), (-0.1, 0.05, 4.1), 0.3, 0.44)], 0.06)
    b.melt([limb((0.98, 0.9, 1.98), (0.7, 1.35, 1.9), 0.2, 0.18), ball((0.56, 1.55, 1.82), (0.33, 0.3, 0.13), (0, 0, 35))], 0.06)
    for n, (at, way, low, high) in enumerate((((-1.7, 1.4, 0.9), (0.9, 0.2, 0.7), (-2.6, 0.6, 0.1), (-0.9, 2.4, 1.7)), ((0.3, -1.1, 3.6), (0.8, 0.1, 0.5), (-0.8, -1.6, 2.4), (1.4, -0.4, 4.6)))):
        b.crack(at, way, 0.03, 0.14, 0.12, 60 + n, low, high, 0.5)
    # Slabs, stones and leaves about it.
    for s in (tablet((-2.0, 1.95, -0.25), 0.44, 1.15, 0.12, (13, 17, 14)), moved(slab((2.62, 1.25, 0.8), (0.34, 0.17, 1.05), None, 0.02), (6, -24, -20), (2.75, 1.25, 0.0)),
              rock((-2.35, 0.95, 0.6), (0.62, 0.6, 1.1), 5), rock((-3.0, 1.35, 0.15), (0.5, 0.42, 0.5), 4), rock((2.75, 0.4, 0.1), (0.4, 0.4, 0.35), 6), rock((-2.75, 1.95, 0.0), (0.26, 0.22, 0.2), 7),
              rock((-3.35, 1.9, 0.0), (0.16, 0.16, 0.12), 8), rock((0.1, 2.75, 0.0), (0.14, 0.14, 0.1), 9)):
        b.melt(s)
    b.chips(12, (0.06, 0.11), 11)
    settle(b)
    bits = Bits()
    book(bits, (-0.04, 1.55, 1.95), 0.94, (-26, 0, 10))
    closed_book(bits, (2.95, 2.1, 0.24), (0.6, 0.42, 0.2), (3, -3, 14))
    for at, turn in (((2.4, 2.8, 0.05), 20), ((-0.85, 2.8, 0.05), -16), ((-1.3, 2.62, 0.07), 32)):  # leaves torn out of them
        leaf(bits, at, turn)
    writing(bits, (-2.0, 1.95, -0.25), (13, 17, 14), 0.27, 5, 0.17, 0.12, 0.85)
    return [b.carve(27000), bits], {"color": (0.45, 0.45, 0.43), "trim": (0.6, 0.56, 0.46), "glow": (0.92, 0.95, 1.0)}


def _box(bits, at, half, rot, surface):
    m = Matrix(stone.turned(rot).tolist())
    pts = [Vector(at) + m @ Vector((half[0] * i, half[1] * j, half[2] * k)) for k in (-1, 1) for j in (-1, 1) for i in (-1, 1)]
    bits.add(pts, [(0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)], surface)


def book(bits, at, size, rot):
    """An open book, its leaves bent up from the spine, written on both sides."""
    m = Matrix(stone.turned(rot).tolist())
    for side in (-1, 1):
        for surface, wide, tall, lift in (("body", 1.0, 0.7, -0.05), ("plate", 0.94, 0.64, 0.0)):
            top, low = [], []
            for k in range(7):
                t = k / 6
                h = lift + (0.17 * math.sin(math.pi * min(1.0, 0.16 + 0.84 * t)) + 0.1 * t if surface == "plate" else 0.1 * t)
                for j in (-1, 1):
                    top.append(Vector(at) + m @ Vector((side * wide * t * size, j * tall * size, h * size)))
                    low.append(Vector(at) + m @ Vector((side * wide * t * size, j * tall * size, (0.1 * t + lift - 0.04) * size)))
            n = len(top)
            faces = [(2 * k, 2 * k + 1, 2 * k + 3, 2 * k + 2) for k in range(6)] + [(n + 2 * k + 2, n + 2 * k + 3, n + 2 * k + 1, n + 2 * k) for k in range(6)]
            faces += [(2 * k + 2 + j, 2 * k + j, n + 2 * k + j, n + 2 * k + 2 + j) for k in range(6) for j in (0, 1)] + [(12, 13, n + 13, n + 12)]
            bits.add(top + low, faces, surface)
        for row in range(7):
            v = (0.48 - 0.155 * row) * size
            t0, t1, pts = 0.14, 0.82 if row % 3 else 0.7, []
            for t in (t0, 0.5 * (t0 + t1), t1):
                h = 0.17 * math.sin(math.pi * min(1.0, 0.16 + 0.84 * t)) + 0.1 * t
                for j, up in ((-1, 0.0), (0, 0.022), (1, 0.0)):  # a low ridge, so that it has two sides
                    pts.append(Vector(at) + m @ Vector((side * 0.94 * t * size, v + 0.017 * j * size, (h + up) * size)))
            quads = [(0, 1, 4, 3), (1, 2, 5, 4), (3, 4, 7, 6), (4, 5, 8, 7), (0, 2, 1), (6, 7, 8), (0, 3, 6, 8, 5, 2)]
            bits.add(pts, quads, "iron")


def closed_book(bits, at, half, rot):
    """Two boards and the leaves between them."""
    m = Matrix(stone.turned(rot).tolist())
    for k in (-1, 1):
        _box(bits, Vector(at) + m @ Vector((0, 0, k * half[2] * 0.86)), (half[0], half[1], half[2] * 0.14), rot, "body")
    _box(bits, Vector(at) + m @ Vector((-half[0] * 0.92, 0, 0)), (half[0] * 0.08, half[1], half[2] * 0.8), rot, "body")
    _box(bits, Vector(at) + m @ Vector((0.02, 0.0, 0.0)), (half[0] * 0.9, half[1] * 0.92, half[2] * 0.72), rot, "plate")


def leaf(bits, at, turn):
    m = Matrix.Rotation(math.radians(turn), 3, "Z")
    pts = [Vector(at) + m @ Vector((0.36 * i, 0.25 * j, 0.05 * abs(i) + 0.02 * j - drop)) for drop in (0.0, 0.012) for j in (-1, 1) for i in (-1, 0, 1)]
    bits.add(pts, [(0, 1, 4, 3), (1, 2, 5, 4), (9, 10, 7, 6), (10, 11, 8, 7), (0, 3, 9, 6), (2, 8, 11, 5), (0, 6, 7, 1), (1, 7, 8, 2), (3, 4, 10, 9), (4, 5, 11, 10)], "plate")


def writing(bits, at, rot, wide, rows, apart, front, first):
    """Lines cut into a slab: `front` metres before its middle, the first one `first` up."""
    m = Matrix(stone.turned(rot).tolist())
    for k in range(rows):
        w = wide * (1.0 if k % 2 else 0.8)
        _box(bits, Vector(at) + m @ Vector((0.03 * (-1) ** k, front, first + 0.3 - k * apart)), (w, 0.014, 0.018), rot, "iron")


# --- Look ---------------------------------------------------------------------

## Pixels a side of the pictures of --look.
LOOK = 720

def _node(tree, kind, inputs=(), **sets):
    n = tree.nodes.new("ShaderNode" + kind)
    for k, v in sets.items():
        setattr(n, k, v)
    for i, v in enumerate(inputs):
        if v is None:
            continue
        if hasattr(v, "is_output"):
            tree.links.new(v, n.inputs[i])
        else:
            n.inputs[i].default_value = v
    return n


def _math(tree, op, *inputs):
    return _node(tree, "Math", inputs, operation=op).outputs[0]


def _step(tree, value, low, high, to_low=0.0, to_high=1.0):
    return _node(tree, "MapRange", (value, low, high, to_low, to_high), interpolation_type="SMOOTHSTEP").outputs[0]


def painted(m, color, worn=False, glow=0.0, height=8.0):
    """The three flat bands of painted_light.gdshaderinc, with the edges and hollows of vessel.gdshader."""
    m.use_nodes = True
    m.use_backface_culling = True  # as the game does
    t = m.node_tree
    t.nodes.clear()
    end = _node(t, "OutputMaterial")
    if glow > 0.0:
        t.links.new(_node(t, "Emission", ((*color, 1.0), glow)).outputs[0], end.inputs[0])
        return
    lit = _node(t, "ShaderToRGB", (_node(t, "BsdfDiffuse", ((1.0, 1.0, 1.0, 1.0),)).outputs[0],)).outputs[0]
    lit = _node(t, "RGBToBW", (lit,)).outputs[0]
    band = _math(t, "ADD", _step(t, lit, 0.0, 0.07, 0.0, 0.34), _step(t, lit, 0.2, 0.3, 0.0, 0.38))
    light = _node(t, "Mix", data_type="RGBA", blend_type="MIX")
    light.inputs["A"].default_value, light.inputs["B"].default_value = (0.36, 0.45, 0.53, 1.0), (1.5, 1.5, 1.42, 1.0)
    t.links.new(band, light.inputs["Factor"])
    tone = _node(t, "VectorMath", (color,), operation="SCALE")
    if worn:
        cut = _node(t, "SeparateColor", (_node(t, "VertexColor", layer_name=bm.COLOR_LAYER).outputs[0],))
        place = _node(t, "SeparateXYZ", (_node(t, "NewGeometry").outputs[0],)).outputs[2]
        shade = _math(t, "MULTIPLY", _step(t, place, 0.0, 0.8 * height, 0.72, 1.12), _step(t, _math(t, "SUBTRACT", 1.0, cut.outputs[1]), 0.15, 0.8, 1.0, 0.4))
        shade = _math(t, "MULTIPLY", shade, _math(t, "SUBTRACT", 1.62, _math(t, "MULTIPLY", cut.outputs[0], 0.62)))
        t.links.new(shade, tone.inputs[3])
    else:
        tone.inputs[3].default_value = 1.0
    whole = _node(t, "VectorMath", (tone.outputs[0], light.outputs["Result"]), operation="MULTIPLY").outputs[0]
    t.links.new(_node(t, "Emission", (whole,)).outputs[0], end.inputs[0])


def look(obj, colors, path):
    """The front as large as the drawing has it; then three quarters, a side and the back."""
    scene = bpy.context.scene
    tint = {"body": colors["color"], "plate": colors["trim"], "neon": colors["glow"], "iron": (0.035, 0.035, 0.05), **colors.get("paints", {})}
    linear = lambda c: tuple((v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4) for v in c)  # noqa: E731
    top = max(v.co.z for v in obj.data.vertices)
    for slot in obj.material_slots:
        name = slot.material.name.split(".")[0]
        painted(slot.material, linear(tint.get(name, colors["color"])), True, 1.3 if name == "neon" else 0.0, top)
    bpy.ops.mesh.primitive_plane_add(size=300.0)
    grass = bpy.data.materials.new("grass")
    painted(grass, (0.105, 0.11, 0.06))
    bpy.context.object.data.materials.append(grass)
    scene.world = bpy.data.worlds.new("sky")
    scene.world.use_nodes = True
    t = scene.world.node_tree
    t.nodes.clear()
    ray = _node(t, "LightPath").outputs[0]
    t.links.new(_node(t, "Background", ((0.33, 0.43, 0.5, 1.0), ray)).outputs[0], _node(t, "OutputWorld").inputs[0])
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy, sun.data.angle = math.pi, 0.02
    sun.rotation_euler = Vector((0.75, 0.62, 0.85)).to_track_quat("Z", "Y").to_euler()
    scene.collection.objects.link(sun)
    cam = bpy.data.cameras.new("cam")
    cam.angle = math.radians(24)
    eye = bpy.data.objects.new("cam", cam)
    scene.collection.objects.link(eye)
    scene.camera = eye
    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.taa_render_samples = 24
    scene.render.resolution_x = scene.render.resolution_y = LOOK
    scene.view_settings.view_transform = "Standard"
    wide = max(abs(v.co.x) for v in obj.data.vertices)
    far = max(top + 1.0, 2.0 * wide + 0.6) / (2.0 * math.tan(cam.angle / 2)) + 1.5
    for n, turn in enumerate((0, 38, 90, 180)):
        a = math.radians(turn)
        eye.location = (math.sin(a) * far, math.cos(a) * far, 5.1)
        eye.rotation_euler = (Vector(eye.location) - Vector((0, 0, top * 0.5 - 0.1))).to_track_quat("Z", "Y").to_euler()
        scene.render.filepath = os.path.abspath("%s_%d.png" % (path, n))
        bpy.ops.render.render(write_still=True)


BUILDS = (altar_chance, altar_challenge, terminal, exchanger, record_stone)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir = argv[argv.index("--out") + 1] if "--out" in argv else "mods/core/models"
    only = argv[argv.index("--only") + 1].split(",") if "--only" in argv else None
    looks = argv[argv.index("--look") + 1] if "--look" in argv else None
    os.makedirs(out_dir, exist_ok=True)
    for build in BUILDS:
        name = build.__name__
        if only and name not in only:
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        parts, colors = build()
        obj = stone.finish(parts, name)
        at = np.array([v.co for v in obj.data.vertices])
        low = at[(at[:, 2] > 0.0) & (at[:, 2] < 5.5)]  # what a hero, as tall as 5.1 of these metres, walks into
        near, far = np.percentile(low[:, :2], 3, axis=0), np.percentile(low[:, :2], 97, axis=0)
        mid = 0.5 * (near + far)  # its solid box is centred on it
        obj.data.transform(Matrix.Translation((-mid[0], -mid[1], 0.0)))
        for o in bpy.context.scene.objects:
            o.select_set(o is obj)
        path = os.path.join(out_dir, name + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_normals=True,
                                  export_texcoords=False, export_animations=False, **bm._vertex_color_args())
        fits = tuple(math.floor(10.0 * v) / 10.0 for v in (far[0] - near[0], at[:, 2].max(), far[1] - near[1]))
        print("[models] %s: %d triangles, body_size Vector3(%.1f, %.1f, %.1f) -> %s" % (name, len(obj.data.polygons), *fits, path))
        if "lamp" in colors:
            x, y, z = colors["lamp"]
            print("[models] %s: lamp Vector3(%.2f, %.2f, %.2f)" % (name, x - mid[0], z, mid[1] - y))
        if looks:
            os.makedirs(looks, exist_ok=True)
            look(obj, colors, os.path.join(looks, name))


if __name__ == "__main__":
    main()
