"""The graveyard that rises round Toll's duel (mods/core/toll_grave.gd): headstones, a cross, a mourner of stone, a gate
with the bell that tolls, iron fences, a lantern, candles and a dead tree. Stone is carved by stone.py like the ruins of the
game; the game gives each surface its material by name. Every piece stands on the ground at z = 0 with its face to +Y and
goes on below it, so that it can come up on a slope.

    blender -b --factory-startup --python-exit-code 1 --python tools/blender/toll_grave.py -- --out mods/core/models
"""
import math
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_models as bm
import stone
from stone import Bits, Block, ball, finish, limb, polygon, rock, root, slab

DEEP = -0.45  # how far a piece goes on below the ground


def board(outline, thick, at=0.0):
    """A plate with a flat outline of (x, z) corners, `thick` metres deep about y = at."""
    points = np.asarray(outline, float)

    def dist(x, y, z):
        flat = polygon(np.broadcast_to(x, np.broadcast_shapes(x.shape, z.shape)), np.broadcast_to(z, np.broadcast_shapes(x.shape, z.shape)), points)
        side = np.abs(y - at) - thick * 0.5
        return np.maximum(flat, side)
    low = np.array([points[:, 0].min(), at - thick * 0.5, points[:, 1].min()])
    high = np.array([points[:, 0].max(), at + thick * 0.5, points[:, 1].max()])
    return dist, low, high


def arched(half, foot, shoulder, top, pointed=0.0, steps=14):
    """The outline of a headstone: straight sides, then a round (pointed: 0) or Gothic top."""
    out = [(-half, foot), (half, foot)]
    for k in range(steps + 1):
        a = math.pi * k / steps
        x, up = math.cos(a), math.sin(a)
        if pointed:
            up = (1.0 - abs(x) ** (1.0 + 0.55 * pointed)) ** 0.82
        out.append((half * x, shoulder + (top - shoulder) * up))
    return out


def writing(block, y, rows, wide, seed, deep=0.030):
    """Lines of a name nobody can read any more."""
    rng = np.random.default_rng(seed)
    for z in rows:
        x = -wide * rng.uniform(0.75, 1.0)
        while x < wide * 0.85:
            long = rng.uniform(0.03, 0.10)
            if rng.random() > 0.18:
                block.cut(slab((x + long / 2, y, z + rng.uniform(-0.004, 0.004)), (long / 2, deep, 0.016), soft=0.004))
            x += long + rng.uniform(0.02, 0.035)


def skull(block, at, size):
    """A small death's head in relief, its face to +Y."""
    x, y, z = at
    s = size
    block.melt(ball((x, y, z), (0.50 * s, 0.34 * s, 0.50 * s)), 0.02 * s)
    block.melt(slab((x, y + 0.02 * s, z - 0.46 * s), (0.25 * s, 0.24 * s, 0.17 * s), soft=0.08 * s), 0.12 * s)
    for side in (-1, 1):
        block.cut(ball((x + side * 0.20 * s, y + 0.34 * s, z - 0.05 * s), (0.145 * s, 0.17 * s, 0.13 * s)), 0.03 * s)
    block.cut(ball((x, y + 0.36 * s, z - 0.27 * s), (0.055 * s, 0.12 * s, 0.10 * s)), 0.02 * s)
    for k in (-1, 0, 1):
        block.cut(slab((x + k * 0.11 * s, y + 0.28 * s, z - 0.56 * s), (0.014 * s, 0.07 * s, 0.09 * s), soft=0.004))


def wear(block, seed, chips=16, chisel=26):
    block.d = block.d + 0.007 * block.noise(0.22, seed) + 0.0035 * block.noise(0.075, seed + 1)
    block.chisel(chisel, size=0.22, depth=(0.004, 0.016), seed=seed + 2, bulge=0.004)
    block.chips(chips, size=(0.03, 0.085), seed=seed + 3)
    return block


def stone_round():
    b = Block((-0.62, -0.32, DEEP), (0.62, 0.32, 1.34), 0.019)
    b.melt(board(arched(0.40, DEEP, 0.78, 1.22), 0.20))
    b.melt(slab((0, 0, -0.12), (0.52, 0.22, 0.28), soft=0.03))
    b.cut(board(arched(0.305, 0.30, 0.76, 1.10), 0.06, at=0.105))  # the sunk field
    b.melt(slab((0, 0.085, 0.88), (0.030, 0.035, 0.150), soft=0.008))
    b.melt(slab((0, 0.085, 0.925), (0.095, 0.035, 0.028), soft=0.008))
    writing(b, 0.078, (0.64, 0.575, 0.51, 0.445), 0.22, 3)
    wear(b, 11)
    b.crack((0.22, 0, 0.98), (0.8, 0, 0.6), wide=0.012, deep=0.06, wander=0.06, seed=5, low=(-0.05, -0.2, 0.5), high=(0.5, 0.2, 1.3), size=0.24)
    return finish([b.carve(1500)], "stone_round", reach=0.5)


def stone_skull():
    b = Block((-0.62, -0.34, DEEP), (0.62, 0.36, 1.66), 0.02)
    b.melt(board(arched(0.41, DEEP, 0.86, 1.54, pointed=1.0), 0.21))
    b.melt(slab((0, 0, -0.08), (0.54, 0.25, 0.26), soft=0.03))
    b.melt(slab((0, 0, 0.24), (0.47, 0.17, 0.05), soft=0.02))
    b.cut(board(arched(0.315, 0.36, 0.86, 1.40, pointed=1.0), 0.07, at=0.115))
    skull(b, (0, 0.085, 1.04), 0.25)
    for side in (-1, 1):  # crossed bones under it
        b.melt(limb((-0.15 * side, 0.08, 0.72), (0.15 * side, 0.08, 0.83), 0.021, 0.021), 0.006)
        for x, z in ((-0.16, 0.715), (0.16, 0.835)):
            b.melt([ball((x * side, 0.08, z + 0.018), 0.027), ball((x * side + 0.012, 0.08, z - 0.018), 0.027)], 0.01)
    writing(b, 0.083, (0.615, 0.55, 0.485, 0.42), 0.23, 8)
    wear(b, 23)
    return finish([b.carve(1900)], "stone_skull", reach=0.5)


def stone_broken():
    b = Block((-0.75, -0.42, DEEP), (0.85, 0.75, 1.05), 0.02)
    b.melt(board([(-0.40, DEEP), (0.40, DEEP), (0.40, 0.52), (0.22, 0.60), (0.08, 0.56), (-0.10, 0.74), (-0.25, 0.79), (-0.40, 0.92)], 0.19))
    b.melt(slab((0, 0, -0.12), (0.52, 0.22, 0.28), soft=0.03))
    writing(b, 0.095, (0.46, 0.39, 0.32), 0.27, 4)
    # The rest of it lies before the foot.
    top = stone.moved(board([(-0.40, -0.02), (-0.20, 0.10), (0.02, 0.04), (0.14, -0.10), (0.40, -0.04), (0.34, 0.24), (0.18, 0.42), (0.0, 0.47), (-0.2, 0.41), (-0.35, 0.24)], 0.17),
                      rot=(-76, 0, 24))
    dist, low, high = top
    at = np.array([0.22, 0.30, 0.10])
    b.melt((lambda x, y, z: dist(x - at[0], y - at[1], z - at[2]), low + at, high + at))
    b.melt([rock((-0.42, 0.34, 0.02), (0.13, 0.10, 0.09), 7), rock((0.60, 0.05, 0.0), (0.12, 0.13, 0.08), 9)])
    wear(b, 37, chips=22)
    return finish([b.carve(1600)], "stone_broken", reach=0.5)


def cross():
    b = Block((-0.62, -0.42, DEEP), (0.62, 0.42, 2.02), 0.021)
    b.melt(slab((0, 0, -0.08), (0.44, 0.34, 0.24), soft=0.03))
    b.melt(slab((0, 0, 0.24), (0.31, 0.24, 0.10), soft=0.03))
    shaft = [(-0.155, 0.2), (0.155, 0.2), (0.105, 1.30), (0.150, 1.93), (-0.150, 1.93), (-0.105, 1.30)]
    b.melt(board(shaft, 0.20))
    b.melt(board([(-0.47, 1.30), (-0.13, 1.36), (0.13, 1.36), (0.47, 1.30), (0.47, 1.62), (0.13, 1.56), (-0.13, 1.56), (-0.47, 1.62)], 0.20))

    def ring(x, y, z):
        return np.maximum(np.abs(np.sqrt(x * x + (z - 1.46) ** 2) - 0.325) - 0.045, np.abs(y) - 0.062)
    b.melt((ring, np.array([-0.38, -0.07, 1.08]), np.array([0.38, 0.07, 1.84])))
    b.melt(ball((0, 0.09, 1.46), (0.085, 0.05, 0.085)), 0.01)
    for k in range(6):  # the plait down the shaft
        z = 0.50 + 0.135 * k
        for side in (-1, 1):
            b.cut(limb((-0.055 * side, 0.108, z - 0.05), (0.055 * side, 0.108, z + 0.05), 0.013, 0.013))
    wear(b, 51, chips=18)
    b.crack((0, 0, 0.92), (0.25, 0, 1.0), wide=0.012, deep=0.07, wander=0.08, seed=8, low=(-0.3, -0.2, 0.7), high=(0.3, 0.2, 1.15), size=0.3)
    return finish([b.carve(1900)], "cross", reach=0.5)


def mourner():
    """A hooded figure bowed over its folded hands on a block."""
    b = Block((-0.75, -0.66, DEEP), (0.75, 0.80, 2.62), 0.026)
    b.melt(slab((0, 0, -0.05), (0.60, 0.52, 0.34), soft=0.04))
    b.melt(slab((0, 0, 0.33), (0.52, 0.44, 0.06), soft=0.02))
    b.melt([limb((0, -0.02, 0.42), (0, -0.05, 1.30), 0.40, 0.255)], 0.05)
    b.melt([limb((0, -0.05, 1.25), (0, 0.00, 1.72), 0.255, 0.235)], 0.10)
    b.melt([limb((-0.27, 0.0, 1.72), (0.27, 0.0, 1.72), 0.125, 0.125)], 0.12)
    for side in (-1, 1):  # the sleeves come together before the breast
        b.melt([limb((0.31 * side, 0.02, 1.68), (0.30 * side, 0.17, 1.33), 0.115, 0.125), limb((0.30 * side, 0.17, 1.33), (0.055 * side, 0.36, 1.45), 0.125, 0.10)], 0.05)
        b.melt([limb((0.045 * side, 0.40, 1.47), (0.012 * side, 0.455, 1.62), 0.042, 0.022)], 0.02)
        b.melt([limb((0.27 * side, 0.18, 1.30), (0.22 * side, 0.22, 0.98), 0.10, 0.035)], 0.07)  # and hang down
    b.melt([ball((0, 0.13, 2.02), (0.205, 0.235, 0.255), rot=(-24, 0, 0))], 0.08)
    b.melt([limb((0, 0.02, 1.98), (0, -0.09, 1.76), 0.19, 0.22)], 0.10)
    b.cut(ball((0, 0.345, 1.935), (0.128, 0.165, 0.180), rot=(-24, 0, 0)), 0.025)  # nobody in the hood
    rng = np.random.default_rng(4)
    for k in range(17):  # the folds of the robe
        a = math.tau * (k + rng.uniform(-0.25, 0.25)) / 17
        x, y = math.cos(a), math.sin(a)
        top = rng.uniform(1.0, 1.42)
        b.cut([limb((0.435 * x, 0.435 * y - 0.02, 0.40), (0.29 * x, 0.29 * y - 0.05, top), 0.040, 0.016)], 0.03)
    wear(b, 67, chips=9, chisel=60)
    b.crack((0.1, 0, 1.12), (0.35, 0.1, 1.0), wide=0.013, deep=0.08, wander=0.12, seed=12, low=(-0.6, -0.6, 0.7), high=(0.6, 0.6, 1.5), size=0.4)
    return finish([b.carve(4600)], "mourner", reach=0.7)


def tomb():
    b = Block((-0.68, -1.12, DEEP), (0.68, 1.12, 0.62), 0.027)
    b.melt(slab((0, 0, 0.02), (0.44, 0.88, 0.36), soft=0.03))
    lid = stone.moved(slab((0, 0, 0.44), (0.54, 1.00, 0.065), soft=0.02), rot=(0, 0, 7), pivot=(0, 0, 0.44))
    b.melt(lid)
    b.melt(stone.moved(slab((0, 0.05, 0.505), (0.045, 0.70, 0.030), soft=0.01), rot=(0, 0, 7)), 0.01)
    b.melt(stone.moved(slab((0, 0.38, 0.505), (0.27, 0.045, 0.030), soft=0.01), rot=(0, 0, 7)), 0.01)
    for y in (-0.55, 0.0, 0.55):
        for side in (-1, 1):
            b.cut(slab((side * 0.445, y, 0.20), (0.025, 0.21, 0.13), soft=0.01))
    wear(b, 71, chips=24)
    b.crack((0, -0.35, 0.45), (0.3, 1.0, 0), wide=0.018, deep=0.09, wander=0.1, seed=3, low=(-0.65, -0.8, 0.3), high=(0.65, 0.1, 0.6), size=0.35)
    return finish([b.carve(1900)], "tomb", reach=0.6)


def gate():
    """Two pillars and an iron arch; the bell hangs under it as a part of its own."""
    b = Block((-1.72, -0.40, DEEP), (1.72, 0.40, 2.86), 0.03)
    for side in (-1, 1):
        x = 1.30 * side
        b.melt(slab((x, 0, 0.02), (0.34, 0.34, 0.42), soft=0.03))
        b.melt(slab((x, 0, 1.18), (0.225, 0.225, 1.05), soft=0.03))
        b.melt(slab((x, 0, 2.28), (0.31, 0.31, 0.065), soft=0.02))
        b.melt(slab((x, 0, 2.38), (0.24, 0.24, 0.06), soft=0.02))
        for z in (0.86, 1.32, 1.78):
            b.crack((x, 0, z), (0, 0, 1), wide=0.013, deep=0.05, wander=0.03, seed=int(40 * z) + side, low=(x - 0.3, -0.3, z - 0.1), high=(x + 0.3, 0.3, z + 0.1), size=0.3)
    b.melt(ball((-1.30, 0, 2.58), 0.17), 0.04)
    b.melt(rock((1.30, 0.02, 2.47), (0.17, 0.16, 0.13), 5), 0.02)  # the other ball is gone
    wear(b, 83, chips=34, chisel=36)
    iron = Bits()
    for lift, thick in ((0.0, 0.030), (0.22, 0.022)):
        iron.tube([(1.10 * math.cos(a), 0, 2.02 + lift + 0.70 * math.sin(a), thick) for a in np.linspace(0, math.pi, 9)], "iron", steps=2)
    for a in np.linspace(0.32, math.pi - 0.32, 7):
        x, z = 1.10 * math.cos(a), 2.02 + 0.70 * math.sin(a)
        iron.tube([(x, 0, z, 0.012), (x * 1.0, 0, z + 0.22, 0.012), (x * 1.05, 0, z + 0.40, 0.020), (x * 1.08, 0, z + 0.55, 0.002)], "iron", sides=4, steps=1)
    iron.tube([(0, 0, 2.72, 0.02), (0, 0, 2.54, 0.02)], "iron", steps=1)
    return finish([b.carve(2600), iron], "gate", reach=0.6)


def bell():
    """Its crown at the origin, where it swings."""
    iron = Bits()
    outer = [(0.03, -0.02), (0.05, -0.05), (0.115, -0.08), (0.148, -0.13), (0.158, -0.22), (0.172, -0.33), (0.205, -0.43), (0.262, -0.50), (0.268, -0.525)]
    inner = [(0.235, -0.52), (0.185, -0.44), (0.150, -0.33), (0.135, -0.20), (0.09, -0.12)]
    iron.turned_on((0, 0, 0), outer + inner, "brass", sides=20)
    iron.turned_on((0, 0, 0), [(0.176, -0.352), (0.186, -0.345), (0.180, -0.330)], "brass", sides=20)
    iron.tube([(0.05, 0, -0.04, 0.014), (0.045, 0, 0.03, 0.014), (0, 0, 0.055, 0.014), (-0.045, 0, 0.03, 0.014), (-0.05, 0, -0.04, 0.014)], "brass", steps=2)
    iron.tube([(0, 0, -0.12, 0.012), (0, 0, -0.44, 0.012)], "iron", steps=1)
    iron.turned_on((0, 0, -0.56), [(0.01, 0.0), (0.045, 0.025), (0.052, 0.06), (0.03, 0.10), (0.01, 0.12)], "iron", sides=10)
    return finish([iron], "bell", reach=0.3)


def fence(name, seed, bent):
    """Two metres of iron pickets on a stone kerb. bent: which of them are bent (degrees) or, None, gone."""
    rng = np.random.default_rng(seed)
    b = Block((-1.14, -0.20, DEEP), (1.14, 0.20, 0.30), 0.026)
    b.melt(slab((-0.52, 0, -0.08), (0.505, 0.115, 0.24), soft=0.03))
    b.melt(slab((0.53, 0.01, -0.10), (0.500, 0.115, 0.24), soft=0.03))
    wear(b, seed, chips=16)
    iron = Bits()
    count = 9
    for k in range(count):
        way = bent.get(k, 0.0)
        if way is None:
            continue
        x = -0.92 + 1.84 * k / (count - 1)
        high = 1.12 + (0.16 if k % 2 == 0 else 0.0) + rng.uniform(-0.02, 0.02)
        lean = math.radians(way)
        side, fore = math.sin(lean), 0.35 * abs(math.sin(lean))

        def on(h):
            over = max(h - 0.45, 0.0)
            return (x + side * over, fore * over, h * (1.0 if not way else 1.0) - abs(side) * over * 0.35)
        iron.tube([(*on(0.05), 0.017), (*on(0.45), 0.017), (*on(high - 0.18), 0.016)], "iron", sides=4, steps=1 if not way else 3)
        iron.tube([(*on(high - 0.20), 0.012), (*on(high - 0.15), 0.036), (*on(high - 0.09), 0.030), (*on(high), 0.002)], "iron", sides=4, steps=1)
    for z in (0.32, 0.86):
        sag = rng.uniform(-0.03, 0.02)
        iron.tube([(-1.06, 0.018, z, 0.018), (-0.3, 0.018, z + sag, 0.018), (0.4, 0.022, z + sag * 0.6, 0.018), (1.06, 0.018, z, 0.018)], "iron", sides=4, steps=2)
    for x in (-1.04, 1.04):
        iron.tube([(x, 0, -0.1, 0.034), (x, 0, 1.24, 0.034)], "iron", sides=6, steps=1)
        iron.turned_on((x, 0, 1.24), [(0.034, 0.0), (0.056, 0.025), (0.060, 0.055), (0.040, 0.09), (0.006, 0.12)], "iron", sides=8)
    return finish([b.carve(520), iron], name, reach=0.4)


def lantern():
    """A crook of iron with a lantern on it; the flame is the game's."""
    iron = Bits()
    iron.tube([(0, 0, DEEP, 0.040), (0, 0, 0.30, 0.036), (0, 0, 1.75, 0.027)], "iron", sides=6, steps=1)
    iron.tube([(0, 0, 1.72, 0.027), (0, 0, 2.08, 0.025), (0.10, 0, 2.27, 0.023), (0.28, 0, 2.30, 0.021), (0.40, 0, 2.18, 0.018), (0.38, 0, 2.08, 0.012)], "iron", sides=6, steps=4)
    iron.tube([(0.0, 0, 1.86, 0.013), (0.13, 0, 1.92, 0.013), (0.20, 0, 2.06, 0.013), (0.14, 0, 2.20, 0.011)], "iron", sides=4, steps=3)
    for z in (0.02, 0.34, 1.10):
        iron.turned_on((0, 0, z), [(0.030, -0.03), (0.062, -0.01), (0.062, 0.015), (0.030, 0.04)], "iron", sides=8)
    at = (0.38, 0, 1.66)
    iron.tube([(0.38, 0, 2.10, 0.008), (0.38, 0, 1.99, 0.008)], "iron", sides=4, steps=1)
    iron.turned_on(at, [(0.02, 0.36), (0.035, 0.33), (0.055, 0.30), (0.135, 0.245), (0.150, 0.225), (0.120, 0.222)], "iron", sides=6)
    iron.turned_on(at, [(0.05, -0.045), (0.125, -0.035), (0.132, -0.005), (0.105, 0.0)], "iron", sides=6)
    for k in range(6):
        a = math.tau * k / 6
        c, s = math.cos(a), math.sin(a)
        iron.tube([(at[0] + 0.108 * c, 0.108 * s, at[2], 0.009), (at[0] + 0.122 * c, 0.122 * s, at[2] + 0.23, 0.009)], "iron", sides=4, steps=1)
    return finish([iron], "lantern", reach=0.3)


def candles():
    """Wax grown together on a flat stone; the tips where the flames stand are toll_grave.gd's CANDLES."""
    b = Block((-0.36, -0.30, -0.25), (0.36, 0.30, 0.16), 0.02)
    b.melt(rock((0, 0, -0.06), (0.32, 0.26, 0.16), 15, planes=11))
    wear(b, 91, chips=8, chisel=12)
    wax = Bits()
    for x, y, high, r in ((0.0, 0.02, 0.36, 0.047), (0.13, -0.05, 0.25, 0.040), (-0.13, 0.04, 0.20, 0.044), (0.06, 0.14, 0.15, 0.036), (-0.07, -0.12, 0.27, 0.036)):
        rng = np.random.default_rng(int(1000 * high))
        lumps = rng.uniform(0.0, 1.0, 9)
        wax.turned_on((x, y, 0.03), [(r * 1.75, 0.0), (r * 1.30, 0.03), (r * 1.04, 0.07), (r, high * 0.6), (r * 1.06, high - 0.02), (r * 0.98, high), (r * 0.45, high - 0.016), (0.004, high - 0.014)], "wax", sides=9,
                      dent=lambda a, n, q=lumps, r=r: ((0.32 * r * q[int(a / math.tau * 9) % 9] if n < 5 else 0.0), 0.0))
        wax.tube([(x, y, high, 0.005), (x + 0.004, y, high + 0.045, 0.004)], "iron", sides=4, steps=1)
    return finish([b.carve(260), wax], "candles", reach=0.25)


def tree():
    """Dead, bent by one wind."""
    b = Block((-1.55, -1.25, DEEP), (1.75, 1.25, 4.3), 0.030)
    trunk = [(0.0, 0.0, -0.4, 0.25), (0.02, 0.0, 0.25, 0.195), (-0.10, 0.05, 0.95, 0.155), (0.05, 0.02, 1.65, 0.128), (0.30, -0.08, 2.30, 0.098), (0.42, 0.0, 2.95, 0.066), (0.78, 0.10, 3.55, 0.038), (1.12, 0.05, 3.95, 0.018)]
    b.melt(root(trunk), 0.05)
    for branch in ([(0.0, 0.03, 1.40, 0.095), (-0.40, 0.12, 1.92, 0.070), (-0.62, 0.05, 2.50, 0.046), (-1.02, 0.18, 2.92, 0.030), (-1.18, 0.10, 3.40, 0.014)],
                   [(-0.62, 0.05, 2.45, 0.044), (-0.56, -0.28, 2.92, 0.030), (-0.74, -0.40, 3.40, 0.013)],
                   [(0.22, -0.06, 2.12, 0.074), (0.60, -0.36, 2.52, 0.052), (1.02, -0.42, 2.72, 0.034), (1.42, -0.66, 3.08, 0.013)],
                   [(0.62, -0.36, 2.54, 0.040), (0.88, -0.72, 2.95, 0.026), (0.90, -0.95, 3.35, 0.012)],
                   [(0.40, 0.0, 2.80, 0.055), (0.26, 0.36, 3.22, 0.036), (0.36, 0.60, 3.70, 0.013)],
                   [(-0.40, 0.12, 1.94, 0.048), (-0.72, 0.46, 2.12, 0.032), (-1.06, 0.62, 2.44, 0.013)],
                   [(0.80, 0.10, 3.55, 0.030), (0.70, -0.14, 3.95, 0.014)],
                   [(0.98, -0.42, 2.70, 0.030), (1.30, -0.22, 2.96, 0.022), (1.52, -0.18, 3.32, 0.012)]):
        b.melt(root([(x, y, z, 0.012 + 1.25 * r) for x, y, z, r in branch]), 0.035)
    for k in range(6):
        a = math.tau * k / 6 + 0.4
        b.melt(root([(0, 0, 0.22, 0.14), (0.26 * math.cos(a), 0.26 * math.sin(a), 0.04, 0.09), (0.52 * math.cos(a), 0.52 * math.sin(a), -0.16, 0.05)]), 0.06)
    b.cut(ball((-0.02, 0.20, 1.18), (0.055, 0.09, 0.14), rot=(0, 12, 0)), 0.03)
    b.d = b.d + 0.007 * b.noise(0.10, 3, stretch=(1.0, 1.0, 5.0)) + 0.003 * b.noise(0.05, 9, stretch=(1.0, 1.0, 6.0))
    return finish([b.carve(3800, surface="wood", crumbs=0.05)], "tree", reach=0.6)


PIECES = (stone_round, stone_skull, stone_broken, cross, mourner, tomb, gate, bell, lambda: fence("fence_a", 101, {2: 9, 6: -14}),
          lambda: fence("fence_b", 113, {1: -24, 2: 38, 3: None, 7: 6}), lantern, candles, tree)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir = argv[argv.index("--out") + 1] if "--out" in argv else "mods/core/models"
    bm._clear_scene()
    made = [build() for build in PIECES]
    for o in bpy.context.scene.objects:
        o.select_set(o in made)
    path = os.path.join(out_dir, "toll_grave.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True, export_normals=True,
                              export_texcoords=False, export_animations=False, **bm._vertex_color_args())
    for o in made:
        print("[grave] %s: %d triangles" % (o.name, sum(len(p.vertices) - 2 for p in o.data.polygons)))
    if "--save" in argv:
        bpy.ops.wm.save_as_mainfile(filepath=argv[argv.index("--save") + 1])


if __name__ == "__main__":
    main()
