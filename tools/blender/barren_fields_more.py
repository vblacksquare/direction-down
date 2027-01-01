"""The larger half of the Barren Fields' catalogue: the things seen from everywhere (the grain tower, the ancients'
stones, the harvester that stopped, the great dead tree, the water tower), the scenes of people who left, the shapes
of land, the poles and the other fences, and the far scenery. barren_fields_blocks.py adds them to its catalogue; the
parts they are made of are its own.
"""

import math

import numpy as np

import barren_fields_blocks as bf
import dead_trees as dead
import level_blocks as lb
import scene_blocks
import tree_kit as tk
from barren_fields_blocks import (BARK, BLUE, BRICK, CLAY, CUT, DARKWOOD, DAUB, EARTH, HOLLOW, IRON, LINEN, RED, RUST, STRAW, THING,
                                  WOOD, ZINC, beam, bent, box, drum, hexa, near, paint, sheet, solid, tri)

EDGE = bf.EDGE
SPAN = bf.SPAN


def collider(p, cx, cz, sx, sz, height, mx=None, mz=None):
    """A wall to shots and feet round things drawn without one of their own. The export wants a mesh at a box's top:
    a knot of dark wood at (mx, mz), hidden in what is there."""
    p.boxes.append([round(v, 3) for v in (cx, (height - 0.05) / 2, cz, sx, height + 0.05, sz)])
    box(p.solid, cx if mx is None else mx, height - 0.08, cz if mz is None else mz, 0.07, 0.08, 0.07, DARKWOOD, 0.35)


# ---------------------------------------------------------------------------------------------------------
# Parts of the giants
# ---------------------------------------------------------------------------------------------------------

def crib(p, cx, cz, sx, sz, height, seed, course=1.15, colour=WOOD, collide_to=4.0):
    """A tall body of stacked timber: courses that stand out and in by turns, the corners notched."""
    rng = np.random.RandomState(seed)
    y = 0.0
    k = 0
    while y < height - 0.05:
        h = min(course, height - y)
        out = 0.09 if k % 2 == 0 else -0.02
        shade = rng.uniform(0.34, 0.56)
        if y < collide_to:
            solid(p, cx, cz, sx + out, sz + out, y - (0.05 if y == 0.0 else 0.0), y + h, colour, shade)
        else:
            box(p.aerial, cx, y, cz, sx + out, h, sz + out, colour, shade, bottom=False)
        for dx in (-1, 1):  # the ends of the logs at the corners
            for dz in (-1, 1):
                along_x = k % 2 == 0
                box(p.aerial, cx + dx * (sx / 2 + (0.28 if along_x else 0.0)), y + h * 0.15, cz + dz * (sz / 2 + (0.0 if along_x else 0.28)),
                    0.5 if along_x else 0.34, h * 0.7, 0.34 if along_x else 0.5, DARKWOOD, 0.4)
        y += h
        k += 1


def steep_roof(m, cx, cz, w, d, eave, rise, colour=RUST, seed=1):
    """A gabled roof, its ridge along x, of sheets of two metals."""
    rng = np.random.RandomState(seed)
    n = max(int(w / 1.3), 2)
    for k in range(n):
        x0, x1 = cx - w / 2 + k * w / n, cx - w / 2 + (k + 1) * w / n - 0.02
        for side in (-1, 1):
            lo = [(x0, eave, cz + side * (d / 2 + 0.4)), (x1, eave, cz + side * (d / 2 + 0.4)), (x1, eave + rise, cz), (x0, eave + rise, cz)]
            hexa(m, lo, [(q[0], q[1] + 0.14, q[2]) for q in lo], colour if rng.uniform() < 0.7 else ZINC, rng.uniform(0.36, 0.6))
    beam(m, (cx - w / 2 - 0.2, eave + rise + 0.18, cz), (cx + w / 2 + 0.2, eave + rise + 0.18, cz), 0.14, DARKWOOD)
    for end in (-1, 1):
        x = cx + end * (w / 2 - 0.05)
        tri(m, (x, eave, cz - d / 2), (x, eave, cz + d / 2), (x, eave + rise, cz), DARKWOOD, 0.55)


def round_bin(p, cx, cz, r, height, seed, burst=False):
    """A bin of bolted sheets with a cone on it."""
    solid(p, cx, cz, r * 1.7, r * 1.7, -0.05, 2.4, ZINC, 0.34)
    m = p.aerial
    rings, tones = [(0.0, r)], [0.42]
    y, k = 0.0, 0
    while y < height - 0.3:
        y = min(y + 2.1, height)
        rings.append((y, r))
        tones.append((0.34, 0.52, 0.4, 0.6, 0.46)[(k + seed) % 5])
        k += 1
    drum(m, cx, cz, rings, ZINC, 10, rot=math.pi / 10, cap=False, tones=tones)
    for y, _ in rings[1:]:
        drum(m, cx, cz, [(y - 0.07, r + 0.08), (y + 0.07, r + 0.08)], RUST, 10, 0.4, math.pi / 10, cap=False)
    drum(m, cx, cz, [(height, r + 0.25), (height + r * 0.75, 0.4), (height + r * 0.75 + 0.4, 0.3)], RUST, 10, 0.5, math.pi / 10)
    if burst:  # one sheet torn out, the dark inside
        box(m, cx, height * 0.55, cz + r - 0.06, 1.5, 2.0, 0.1, HOLLOW)
        sheet(m, (cx - 0.75, height * 0.55 + 2.0, cz + r + 0.02), (cx + 0.75, height * 0.55 + 2.0, cz + r + 0.02),
              (cx + 1.1, height * 0.55 + 0.2, cz + r + 1.0), (cx - 0.5, height * 0.55 + 0.4, cz + r + 0.9), ZINC, 0.6)


def heap(m, cx, cz, r, h, colour=STRAW, shade=0.45, sides=9, seed=1):
    """A poured heap: grain, ash, earth."""
    rng = np.random.RandomState(seed)
    ring = [m.vert((cx + r * rng.uniform(0.75, 1.15) * math.cos(k * 2 * math.pi / sides), -0.04,
                    cz + r * rng.uniform(0.75, 1.15) * math.sin(k * 2 * math.pi / sides)), paint(colour, shade * 0.75)) for k in range(sides)]
    mid = [m.vert((cx + r * 0.45 * math.cos(k * 2 * math.pi / sides), h * rng.uniform(0.6, 0.75),
                   cz + r * 0.45 * math.sin(k * 2 * math.pi / sides)), paint(colour, shade)) for k in range(sides)]
    top = m.vert((cx + rng.uniform(-0.1, 0.1) * r, h, cz + rng.uniform(-0.1, 0.1) * r), paint(colour, min(shade + 0.15, 1.0)))
    for k in range(sides):
        j = (k + 1) % sides
        m.quad(ring[k], mid[k], mid[j], ring[j], THING, 1.0, (cx, -1.0, cz))
        m.tri(mid[k], top, mid[j], THING, 1.0, (cx, -1.0, cz))


def iron_wheel(m, x, y, z, r, axis="z", spokes=12, thick=0.2):
    """A wheel of iron with cleats on its rim; `axis` is the axle."""
    def at(u, v, off=0.0):
        return (x + u, y + v, z + off) if axis == "z" else (x + off, y + v, z + u)

    pts = [at(r * math.cos(2 * math.pi * k / 16), r * math.sin(2 * math.pi * k / 16)) for k in range(17)]
    for k, (a, b) in enumerate(zip(pts, pts[1:])):
        beam(m, a, b, thick, IRON, 0.62)
        c = 2 * math.pi * (k + 0.5) / 16
        beam(m, at(r * 1.04 * math.cos(c), r * 1.04 * math.sin(c), -thick * 1.6),
             at(r * 1.04 * math.cos(c), r * 1.04 * math.sin(c), thick * 1.6), thick * 0.4, RUST, 0.55)
    for k in range(spokes):
        a = 2 * math.pi * k / spokes
        beam(m, at(0.0, 0.0), at(r * math.cos(a), r * math.sin(a)), thick * 0.45, RUST, 0.45)
    beam(m, at(0.0, 0.0, -0.3), at(0.0, 0.0, 0.3), r * 0.16, IRON, 0.5, 8)


# ---------------------------------------------------------------------------------------------------------
# The giants
# ---------------------------------------------------------------------------------------------------------

def elevator(p, seed):
    """The settlement's grain tower: a timber crib with a head house on it, the leg that carried grain up to it, two
    bins beside, and under the spout what never went in."""
    m = p.aerial
    crib(p, 1.0, -2.0, 8.0, 7.4, 20.0, seed)
    steep_roof(m, 1.0, -2.0, 8.6, 8.0, 20.0, 1.8, RUST, seed)
    box(m, 1.0, 21.0, -2.0, 4.6, 5.0, 4.4, DARKWOOD, 0.62, bottom=False)
    # The enemies' grid goes up from the crib only over gaps under a metre (PieceSolid): a sill under the crib's roof
    # and two floors inside the head's, all hidden, or a climber never gets to a player on top of the head house.
    for k in range(-1, 5):
        box(m, 1.0, 21.4 + k * 0.95, -2.0, 4.74, 0.16, 4.54, WOOD, 0.45)
    steep_roof(m, 1.0, -2.0, 5.4, 5.0, 26.0, 2.2, RUST, seed + 2)
    for y, deep in ((26.7, 3.0), (27.4, 1.4)):
        box(m, 1.0, y, -2.0, 4.6, 0.05, deep, DARKWOOD, 0.45)
    for x, y in ((-1.4, 17.4), (1.0, 17.4), (3.4, 17.4), (1.0, 23.4), (-1.4, 8.6), (3.4, 12.6)):
        z = -2.0 + (3.76 if y < 20.0 else 2.28)
        box(m, x, y, z, 0.9, 1.3, 0.08, HOLLOW)
        box(m, x, y - 0.14, z + 0.03, 1.2, 0.14, 0.12, CUT, 0.5)
    box(m, -0.4, 0.0, 1.74, 2.4, 3.2, 0.1, HOLLOW)  # the doors, one standing open
    bf.open_door(m, 0.8, 1.86, 1.5, 3.1, 1.25, WOOD)
    # the leg: a slanting box from the ground to the head house, on two trestles
    a, b = (-12.6, 0.9, -2.0), (-1.2, 23.0, -2.0)
    beam(m, a, b, 0.75, WOOD, 0.42)
    beam(m, (a[0], a[1] + 0.75, a[2]), (b[0], b[1] + 0.75, b[2]), 0.14, DARKWOOD)
    for t in (0.34, 0.68):
        x = a[0] + (b[0] - a[0]) * t
        y = a[1] + (b[1] - a[1]) * t - 0.5
        for dz in (-1.6, 1.6):
            solid(p, x, -2.0 + dz, 0.4, 0.4, -0.05, 2.6, DARKWOOD, 0.45)
            beam(m, (x, 2.4, -2.0 + dz), (x, y, -2.0 + dz * 0.4), 0.2, DARKWOOD, 0.45)
        beam(m, (x, 0.3, -3.6), (x, y * 0.6, -1.0), 0.09, DARKWOOD)
        beam(m, (x, 0.3, -0.4), (x, y * 0.6, -3.0), 0.09, DARKWOOD)
    solid(p, -12.6, -2.0, 2.0, 2.0, -0.05, 1.5, RUST, 0.45)
    round_bin(p, 8.6, -5.0, 2.7, 12.5, seed)
    round_bin(p, 9.4, 1.8, 2.3, 9.0, seed + 3, burst=True)
    beam(m, (2.6, 20.6, -3.0), (8.6, 15.0, -5.0), 0.28, ZINC, 0.5, 6)
    # the spout over the loading place, and what poured out of it
    beam(m, (3.0, 9.0, 1.8), (4.6, 3.8, 6.0), 0.36, RUST, 0.45, 6)
    heap(p.decor, 4.9, 6.8, 2.6, 1.3, STRAW, 0.5, 11, seed)
    heap(p.decor, 3.0, 8.3, 1.2, 0.5, STRAW, 0.45, 7, seed + 1)
    bf.cart(p, -3.6, 7.0, 0.25, tipped=0.0, loaded=True, seed=seed)
    for x, z, s in ((7.4, 7.0, 1.1), (8.1, 6.2, 0.9), (6.9, 8.4, 1.0), (-7.0, 4.0, 0.9)):
        bf.sack(p.decor, x, z, 0.0, s)
    for x in (-0.3, 0.3):  # the ladder up the face
        beam(m, (4.1 + x, 0.4, 1.86), (4.1 + x, 20.0, 1.86), 0.05, IRON)
    for i in range(46):
        beam(m, (3.8, 0.6 + i * 0.42, 1.86), (4.4, 0.6 + i * 0.42, 1.86), 0.025, IRON)
    bf.cloth(m, -1.6, 26.0, 0.56, 0.4, 26.0, 0.56, 3.0, RED, 0.55, 0.8)
    bf.lamp(m, 4.4, 24.0, 0.45, 2.2)
    bf.lamp(m, -1.9, 3.4, 2.2, 1.2)


def ancients(p, seed):
    """The ancients' stones: a ring of them, far older and far larger than anything the settlers built. The settlers
    ploughed round them."""
    rng = np.random.RandomState(seed)
    scene_blocks.LIGHTER = 1.3
    ring = ((200.0, 17.0, 29.0, 4.6, 2.5), (252.0, 17.5, 19.0, 3.8, 2.2), (300.0, 16.5, 24.0, 4.2, 2.4), (350.0, 17.0, 11.0, 3.6, 2.0),
            (40.0, 17.5, 16.0, 3.4, 2.0), (140.0, 17.0, 21.0, 4.0, 2.3), (94.0, 18.0, 7.0, 3.2, 1.9))
    for k, (deg, r, h, wx, wz) in enumerate(ring):
        a = math.radians(deg)
        x, z = r * math.cos(a), r * math.sin(a)
        # each faces the middle and leans a little out of true, as if the ground had moved under it
        lean = (rng.uniform(-0.06, 0.06) * h, rng.uniform(-0.06, 0.06) * h)
        if k == 2:
            lean = (-math.cos(a) * h * 0.14, -math.sin(a) * h * 0.14)
        p.structure_pad(x, z, wx, wx)
        scene_blocks.stele(p, x, z, wx, wz, h, lean, a + math.pi / 2, 0.66, seed + k)
    p.structure_pad(-10.0, 19.6, 7.0, 4.0)
    scene_blocks.fallen(p, -10.0, 19.6, 0.47, [5.4, 4.2, 3.0], 3.2, seed + 11)
    p.structure_pad(0.0, 0.0, 5.0, 5.0)
    p.solid_box(0.0, 0.0, 7.4, 7.4, -0.05, 0.45, "native_stone", bevel=0.14)
    p.solid_box(0.0, 0.0, 5.2, 5.2, 0.45, 0.9, "native_stone", bevel=0.14)
    scene_blocks.stele(p, 0.4, -0.3, 2.6, 2.6, 6.2, (0.3, 0.15), 0.4, 0.82, seed + 9, band=False)
    lb.seam_sq(p.aerial, 0.45, -0.25, 1.4, 5.2, 1.34, 1.22, 0, 0.4, 0.1, 1.4, 3.6, push=0.05)
    lb.rubble(p, -15.0, -8.0, 4, 3.0, 4.0, rmin=0.8, rmax=1.7, hmax=1.1)
    lb.rubble(p, 14.0, 12.0, 3, 4.0, 3.0, rmin=0.7, rmax=1.5, hmax=0.9)
    # what somebody of the settlement left at the middle stone
    bf.cloth(p.aerial, -0.9, 3.6, 1.2, 1.5, 3.5, 0.9, 1.4, RED, 0.5, 0.7)
    bf.bowl(p.decor, 1.8, 1.9, 0.9, 0.26)
    bf.jug(p.decor, -1.6, 2.0, 0.9, 1.3)


def harvester(p, seed):
    """The harvester that stopped half way down its row, a house on wheels: the reel out in front, the threshing body,
    the chimney of its engine taller than the mast of a ship, and the straw chute still raised behind. From the
    landing it has to read against the sky as the other far things do."""
    m = p.aerial
    # the body, on a frame of iron
    for z in (-2.7, 2.7):
        beam(m, (-9.0, 2.7, z), (6.4, 2.7, z), 0.42, IRON, 0.5)
    solid(p, -3.2, 0.0, 9.6, 5.6, 2.5, 8.6, RUST, 0.45)
    solid(p, -3.2, 0.0, 8.8, 4.6, -0.05, 2.5, HOLLOW, 0.4)
    for k in range(9):  # the ribs of its sides
        x = -7.8 + k * 1.16
        for z in (-2.87, 2.87):
            box(m, x, 2.6, z, 0.24, 5.9, 0.14, DARKWOOD if k % 3 else ZINC, 0.45)
    steep_roof(m, -3.2, 0.0, 10.2, 6.4, 8.6, 2.2, ZINC, seed)
    box(m, -1.6, 3.6, 2.9, 2.6, 2.4, 0.12, HOLLOW)  # a hatch left open, its lid hanging
    sheet(m, (-2.9, 3.6, 2.96), (-0.3, 3.6, 2.96), (-0.2, 1.5, 3.9), (-2.8, 1.4, 3.8), ZINC, 0.55)
    # the grain tank on its back, and the little roof over it
    solid(p, -4.6, 0.0, 4.2, 4.4, 8.6, 14.2, ZINC, 0.5)
    for y in (9.8, 12.0):
        box(m, -4.6, y, 0.0, 4.5, 0.3, 4.7, RUST, 0.4)
    steep_roof(m, -4.6, 0.0, 4.8, 5.0, 14.2, 1.9, RUST, seed + 3)
    # the engine, its boiler and its chimney, stayed with wire
    solid(p, 3.0, 0.0, 3.4, 4.2, -0.05, 5.4, IRON, 0.55)
    drum(m, 2.8, -0.7, [(5.4, 1.6), (7.8, 1.6), (8.3, 0.8)], IRON, 10, 0.5)
    drum(m, 2.8, -0.7, [(8.3, 0.72), (20.6, 0.55), (21.0, 1.15), (22.2, 1.15)], RUST, 9, 0.4, cap=False)
    drum(m, 2.8, -0.7, [(17.6, 0.72), (18.6, 0.72)], RED, 9, 0.55, cap=False)
    drum(m, 2.8, -0.7, [(22.0, 1.13), (22.1, 1.13)], HOLLOW, 9)  # the soot in its mouth: solid to the top
    for x, z in ((6.4, 2.6), (6.4, -2.6), (-2.2, 2.4), (-2.2, -2.4)):
        beam(m, (2.8, 17.4, -0.7), (x, 5.4 if x > 0 else 9.0, z), 0.05, IRON)
    bf.cloth(m, 3.3, 20.4, -0.7, 6.1, 20.0, -0.7, 2.2, RED, 0.6, 1.0)
    # the driver's stand, high, under a sheet on four posts
    box(m, 5.6, 6.0, 0.9, 2.4, 0.22, 2.6, WOOD, 0.5)
    box(m, 4.7, 6.2, 0.9, 0.2, 1.3, 1.6, DARKWOOD, 0.5)
    for x in (4.5, 6.7):
        for z in (-0.3, 2.1):
            beam(m, (x, 6.2, z), (x, 9.3, z), 0.09, IRON)
        beam(m, (x, 7.3, 2.1), (x, 7.3, -0.3), 0.06, IRON)
    beam(m, (4.5, 7.3, 2.1), (6.7, 7.3, 2.1), 0.06, IRON)
    sheet(m, (4.2, 9.5, -0.6), (7.0, 9.2, -0.6), (7.0, 9.2, 2.4), (4.2, 9.5, 2.4), LINEN, 0.5)
    for x in (5.0, 6.0):
        beam(m, (x, -0.05, 4.2), (x, 6.2, 2.3), 0.09, IRON)
    for k in range(10):  # the ladder to it
        beam(m, (5.0, 0.4 + k * 0.58, 4.06 - k * 0.176), (6.0, 0.4 + k * 0.58, 4.06 - k * 0.176), 0.06, IRON)
    # the straw chute, still raised behind: a long slatted trough on two legs
    foot, head = (-6.4, 9.2), (-11.3, 19.4)
    for z in (-1.3, 1.3):
        lo = [(foot[0], foot[1], z - 0.1), (head[0], head[1], z * 0.75 - 0.1),
              (head[0], head[1], z * 0.75 + 0.1), (foot[0], foot[1], z + 0.1)]
        hexa(m, lo, [(q[0] + 0.55, q[1] + 1.0, q[2]) for q in lo], WOOD, 0.45)
    lo = [(foot[0], foot[1], -1.25), (head[0], head[1], -0.95), (head[0], head[1], 0.95), (foot[0], foot[1], 1.25)]
    hexa(m, lo, [(q[0], q[1] + 0.14, q[2]) for q in lo], ZINC, 0.4)
    for k in range(9):
        t = (k + 0.5) / 9.0
        x, y, w = foot[0] + (head[0] - foot[0]) * t, foot[1] + (head[1] - foot[1]) * t, 1.3 - 0.32 * t
        beam(m, (x + 0.55, y + 1.0, -w), (x + 0.55, y + 1.0, w), 0.09, DARKWOOD, 0.45)
    for z in (-2.4, 2.4):
        beam(m, (-10.4, -0.05, z), (-9.0, 14.8, z * 0.45), 0.2, DARKWOOD, 0.45)
        solid(p, -10.4, z, 0.6, 0.6, -0.05, 2.2, DARKWOOD, 0.45)
        beam(m, (-10.1, 3.0, z * 0.9), (-7.9, 8.4, z * 0.6), 0.1, IRON)
    bf.cloth(m, -11.3, 19.6, -0.9, -11.3, 19.6, 0.9, 3.4, STRAW, 0.45, 1.0)
    # the wheels: two great drivers, two smaller ahead
    for z in (-3.9, 3.9):
        iron_wheel(m, -5.6, 3.7, z, 3.65, spokes=14, thick=0.34)
        iron_wheel(m, 3.2, 2.15, z, 2.1, spokes=10, thick=0.26)
        solid(p, -5.6, z, 5.2, 0.8, -0.05, 3.4, IRON, 0.4)
        solid(p, 3.2, z, 3.0, 0.7, -0.05, 1.9, IRON, 0.4)
    # the reel: bars round an axle across the row, the knife bar under it
    cx, cy, r = 8.6, 3.7, 3.0
    beam(m, (cx, cy, -8.6), (cx, cy, 8.6), 0.3, IRON, 0.55, 6)
    for z in (-8.5, -2.9, 2.9, 8.5):
        for k in range(6):
            a = math.pi / 3 * k + 0.25
            beam(m, (cx, cy, z), (cx + r * math.cos(a), cy + r * math.sin(a), z), 0.13, RUST, 0.45)
    for k in range(6):
        a = math.pi / 3 * k + 0.25
        beam(m, (cx + r * math.cos(a), cy + r * math.sin(a), -8.6), (cx + r * math.cos(a), cy + r * math.sin(a), 8.6),
             0.24, CUT, 0.45)
    beam(m, (cx + 1.6, 0.4, -8.7), (cx + 1.6, 0.4, 8.7), 0.2, IRON, 0.55)
    for i in range(36):
        z = -8.4 + i * 0.48
        tri(m, (cx + 1.6, 0.46, z - 0.18), (cx + 1.6, 0.46, z + 0.18), (cx + 2.8, 0.14, z), ZINC, 0.6)
    for z in (-8.6, 8.6):
        sheet(m, (cx - 3.2, 0.7, z), (cx + 2.4, 0.4, z), (cx + 1.2, 2.8, z), (cx - 2.6, 3.8, z), RUST, 0.5)
        beam(m, (5.2, 3.2, z * 0.3), (cx, cy, z), 0.28, IRON, 0.5)
    # The reel stands in the way whole: what goes into it is stopped. In strips too narrow for the game to lay a chest
    # on (Level.HIGH_SIZE), each topped by a knot hidden in a bar or an end plate.
    for x, high, knot_x, knot_z in ((6.925, 2.3, 6.925, 8.6), (8.175, 2.3, 8.21, 2.9), (9.425, 2.3, 9.95, 2.9), (10.675, 1.8, 10.7, 0.0)):
        collider(p, x, 0.0, 1.25, 17.6, high, knot_x, knot_z)
    # the elevator from the knife to the body, and the straw it threw out behind
    lo = [(5.4, 2.2, -1.7), (9.6, 0.5, -1.7), (9.6, 0.5, 1.7), (5.4, 2.2, 1.7)]
    hexa(m, lo, [(q[0], q[1] + 0.8, q[2]) for q in lo], WOOD, 0.42)
    heap(p.decor, -10.6, 0.4, 1.4, 3.2, STRAW, 0.42, 11, seed)
    heap(p.decor, -10.0, 5.4, 1.7, 0.7, STRAW, 0.38, 8, seed + 1)
    bf.cloth(m, -7.9, 7.6, 3.0, -6.2, 7.6, 3.0, 2.6, RED, 0.55, 0.6)
    bf.lamp(m, 6.9, 7.6, 2.1, 1.6)
    bf.tool(p.decor, -1.4, 4.9, "fork", (0.1, -0.7))
    bf.bucket(p.decor, 0.4, 5.4, 0.0, 1.2)


def windbreak(p, seed):
    """Two trees of a windbreak that was planted and burnt before it grew a crown: charred, twisted trunks with
    roots that grip the dry ground and a few broken arms."""
    rng = np.random.RandomState(seed)
    m = p.aerial
    for n, (x, tall) in enumerate(((-2.0, rng.uniform(7.6, 9.4)), (2.2, rng.uniform(5.6, 8.0)))):
        z = rng.uniform(-0.5, 0.5)
        pts = [(x, -0.05, z)]
        for k in range(1, 5):
            pts.append((x + rng.uniform(-0.28, 0.28) * k, tall * k / 4.0, z + rng.uniform(-0.2, 0.2) * k))
        rng.uniform(size=10)  # what the arms of the old wood drew: the second trunk stands where it is solid
        own = seed * 10 + n * 97
        spine, rad = tk.tube(m, pts, [0.52, 0.46, 0.41, 0.34, 0.25], own, 7, tk.BARK, 0.3, twist=0.45, cap0=None,
                             cap1="broken", step=dead.PLAIN)
        for k in range(3):
            a = own % 6 + k * 2.3
            dead.root(m, x, z, a, 0.4, 1.2 + 0.15 * k, 0.15, own + 5 + k, sides=4)
        for k, (t, long, side) in enumerate(((0.42, 2.3, 1.0), (0.64, 2.0, -1.0), (0.82, 1.4, 1.0))):
            at, _d = tk.along(spine, t)
            a = own % 5 + k * 2.4
            tip = at + np.array((math.cos(a) * long * 0.8, long * (0.75 + 0.12 * k), math.sin(a) * long * 0.8))
            dead.limb(m, at, tip, 0.27 - 0.03 * k, own + 20 + k, sides=5, points=4, kink=0.16,
                      broken=k == 1, stubs=0, twigs=0)
            # One fork near the end, in the same sharp manner.
            mid = at + (tip - at) * 0.62
            fork = mid + np.array((math.cos(a + 1.3 * side) * long * 0.4, long * 0.42, math.sin(a + 1.3 * side) * long * 0.4))
            tk.tube(m, [mid, (mid + fork) / 2 + np.array((0.0, -0.08, 0.0)), fork], [0.14, 0.08, 0.015], own + 40 + k, 4,
                    tk.BARK, 0.1, cap0=None, step=dead.PLAIN)
        collider(p, x, z, 0.8, 0.8, 2.4)


def ribbon(m, at, bough, drop, seed, colour=RED, shade=0.2):
    """A long strip of cloth tied round a bough of radius `bough` at `at`: it hangs torn and faded, one end short."""
    rng = np.random.RandomState(seed)
    x, y, z = at
    yaw = rng.uniform(-0.5, 0.5)
    ex, ez = math.cos(yaw), math.sin(yaw)

    def strip(x0, y0, z0, length, width, sway):
        rows = 4
        before = None
        for i in range(rows + 1):
            t = i / rows
            w = width * (1.0 - 0.45 * t) / 2.0
            lean = 0.16 * math.sin(t * 4.0 + seed) * length * 0.35 * t
            mid = (x0 + ex * lean, y0 - length * t, z0 + ez * lean + 0.08 * math.sin(t * 7.0 + seed))
            turn = w * (1.0 - 0.5 * abs(math.sin(t * 2.6 + seed)) * t)
            pair = ((mid[0] - ex * turn, mid[1], mid[2] - ez * turn), (mid[0] + ex * turn, mid[1], mid[2] + ez * turn))
            if before:
                s0, s1 = sway * (i - 1) / rows, sway * t
                sheet(m, before[0], before[1], pair[1], pair[0], colour, shade + 0.06 * (i % 2), (s0, s0, s1, s1))
            before = pair
        # The torn end: two tongues of unequal length.
        for a, b, long in ((before[0], mid, 0.16), (mid, before[1], 0.3)):
            tip = ((a[0] + b[0]) / 2, mid[1] - length * long, (a[2] + b[2]) / 2)
            sheet(m, a, b, tip, tip, colour, shade, (sway, sway, sway, sway))

    wide = 0.5 + rng.uniform(-0.08, 0.14)
    for side in (1.0, -1.0):
        off = bough * 1.04 * side
        strip(x - ez * off, y + bough * 0.3, z + ex * off, drop if side > 0 else drop * 0.4, wide, 0.6 if side > 0 else 0.35)
        sheet(m, (x - ex * wide / 2 - ez * off, y + bough * 0.3, z - ez * wide / 2 + ex * off),
              (x + ex * wide / 2 - ez * off, y + bough * 0.3, z + ez * wide / 2 + ex * off),
              (x + ex * wide / 2, y + bough * 1.1, z + ez * wide / 2), (x - ex * wide / 2, y + bough * 1.1, z - ez * wide / 2),
              colour, shade + 0.08)


def great_tree(p, seed):
    """A dead tree larger than any that grows now, burnt: the trunk split from the height of a roof into two charred
    halves, boughs broken off short. People sat under it and tied their rags to it."""
    rng = np.random.RandomState(seed)
    m = p.aerial
    p.boxes.append([0.0, 1.475, 0.0, 3.6, 3.05, 3.6])

    # The foot: one thick ridged stem, with old strands wound round it that come out of the ground.
    tk.tube(m, [(0.0, -0.5, 0.0), (0.05, 1.4, 0.0), (0.15, 3.2, 0.05), (0.05, 4.9, 0.0)], [2.2, 1.62, 1.35, 0.9],
            seed, 14, tk.BARK, 0.3, twist=0.12, shade=0.8, cap0=None, cap1="point", step=1.0, fill=True)
    for k in range(6):  # roots
        a = 2 * math.pi * k / 6 + rng.uniform(-0.3, 0.3)
        turn = (-1) ** k * 0.08
        tk.tube(m, [(0.95 * math.cos(a), 3.1, 0.95 * math.sin(a)), (1.65 * math.cos(a), 1.5, 1.65 * math.sin(a)),
                    (3.4 * math.cos(a + turn), 0.5, 3.4 * math.sin(a + turn)),
                    (5.0 * math.cos(a + 0.16), 0.22, 5.0 * math.sin(a + 0.16)),
                    (6.7 * math.cos(a + 0.22), -0.3, 6.7 * math.sin(a + 0.22))],
                [0.5, 0.9, 0.56, 0.38, 0.14], seed + 10 + k, 8, tk.BARK, 0.24, twist=0.5, step=1.4)
        for side in (-1.0, 1.0):
            at = (3.4 * math.cos(a + turn), 0.4, 3.4 * math.sin(a + turn))
            b = a + side * (0.42 + 0.1 * (k % 3))
            tk.tube(m, [at, (4.4 * math.cos(b), 0.3, 4.4 * math.sin(b)), (5.4 * math.cos(b + side * 0.06), -0.3,
                                                                        5.4 * math.sin(b + side * 0.06))],
                    [0.28, 0.18, 0.04], seed + 60 + k * 2 + (side > 0), 5, tk.BARK, 0.14, twist=0.5, cap0=None,
                    step=dead.PLAIN)

    # The two halves of the split trunk. The V between them opens to the south and to the north.
    left = [(-0.65, 2.6, 0.1), (-1.45, 5.4, 0.25), (-1.95, 8.2, 0.35), (-1.8, 11.0, 0.1), (-2.3, 13.4, 0.15),
            (-2.35, 15.6, 0.25)]
    right = [(0.7, 2.6, -0.1), (1.55, 5.0, -0.15), (1.65, 7.4, -0.3), (1.25, 9.4, -0.15), (1.45, 11.2, -0.35),
             (1.2, 12.8, -0.35)]
    for side, path, radii in ((-1.0, left, [1.12, 0.92, 0.78, 0.66, 0.52, 0.34]),
                              (1.0, right, [1.14, 0.9, 0.78, 0.66, 0.55, 0.38])):
        own = seed + (100 if side < 0 else 200)
        tk.tube(m, path, radii, own, 11, tk.BARK, 0.34, twist=0.2, cap0=None, cap1="broken", step=1.3)
        # Strands of the old stem that go up each half, and end in long spikes of burnt wood.
        for k in range(3):
            a = (math.pi if side < 0 else 0.0) + (k - 1) * 0.95
            line = [(2.25 * math.cos(a + 0.35), -0.25, 2.25 * math.sin(a + 0.35)),
                    (1.72 * math.cos(a + 0.15), 1.5, 1.72 * math.sin(a + 0.15)),
                    (1.34 * math.cos(a), 3.4, 1.34 * math.sin(a))]
            thick = [0.3, 0.62, 0.52]
            up = 3 + (k + (side > 0)) % 3
            for i in range(2, up):
                q = path[i]
                b = a + 0.22 * i
                line.append((q[0] + radii[i] * 0.74 * math.cos(b), q[1], q[2] + radii[i] * 0.74 * math.sin(b)))
                thick.append(radii[i] * 0.46)
            end = line[-1]
            line.append((end[0] + 0.35 * math.cos(a), end[1] + 1.5 + 0.7 * k, end[2] + 0.35 * math.sin(a)))
            thick.append(0.07)
            tk.tube(m, line, thick, own + 20 + k, 7, tk.BARK, 0.22, twist=0.35, step=dead.PLAIN)
        # Splinters that stand up beside the break.
        top = path[-1]
        for k, (dx, dz, h) in enumerate(((0.28 * side, 0.15, 2.2), (-0.2 * side, -0.2, 1.3))):
            tk.tube(m, [(top[0] + dx, top[1] - 1.2, top[2] + dz), (top[0] + dx * 1.5, top[1] + h * 0.45, top[2] + dz),
                        (top[0] + dx * 1.7, top[1] + h, top[2] + dz * 1.3)], [0.26, 0.15, 0.02], own + 40 + k, 5,
                    tk.BARK, 0.2, cap0=None, step=dead.PLAIN)
    # The black inside of the split, seen from both sides: a burnt-out hollow that opens into the V.
    for face in (1.0, -1.0):
        bent(m, [(0.05, 0.9, 1.72 * face), (0.18, 2.4, 1.5 * face), (0.02, 3.9, 1.18 * face), (0.1, 5.4, 0.66 * face),
                 (0.08, 7.0, 0.16 * face)], [0.04, 0.34, 0.56, 0.48, 0.05], HOLLOW, 0.1, 6)
    ring = [(0.1 + 0.6 * math.cos(2 * math.pi * k / 9), 4.4, 0.5 * math.sin(2 * math.pi * k / 9)) for k in range(9)]
    tk.splinters(m, ring, (0.1, 4.4, 0.0), (0.0, 1.0, 0.0), 0.55, seed + 310, tk.BARK, reach=4.2, floor=False)

    # The boughs: crooked, forked, some snapped off.
    boughs = {}
    for k, (a, b, r0, twigs, stubs, broken) in enumerate((
            ((1.5, 6.0, -0.15), (9.2, 10.4, 1.3), 0.95, 3, 1, False),
            ((-1.75, 6.8, 0.25), (-9.0, 11.0, -0.9), 0.98, 3, 1, False),
            ((1.5, 9.0, -0.25), (6.6, 15.6, -2.8), 0.6, 2, 1, True),
            ((-1.85, 10.4, 0.15), (-6.4, 16.4, 2.6), 0.6, 2, 1, False),
            ((1.4, 11.0, -0.3), (3.8, 17.8, 1.9), 0.48, 2, 0, False),
            ((-2.2, 13.0, 0.15), (-3.6, 19.4, -1.6), 0.46, 2, 0, False),
            ((1.6, 7.4, -0.3), (2.2, 10.4, -4.8), 0.42, 1, 1, True),
            ((-1.95, 8.6, 0.3), (-2.6, 11.2, 4.4), 0.4, 1, 1, True))):
        boughs[k] = dead.limb(m, a, b, r0, seed + 400 + k * 13, sides=9 if r0 > 0.55 else 7, points=5, twigs=twigs,
                              stubs=stubs, broken=broken, kink=0.11, rise=0.04, reach=0.36)
    for k, (bough, t, drop, colour, shade) in enumerate(((0, 0.5, 3.0, RED, 0.36), (0, 0.8, 1.9, BRICK, 1.0),
                                                         (1, 0.46, 2.6, RED, 0.3), (1, 0.74, 3.2, RED, 0.38),
                                                         (3, 0.55, 2.2, BRICK, 0.95), (2, 0.4, 1.8, RED, 0.3))):
        spine, rad = boughs[bough]
        at, _d = tk.along(spine, t)
        ribbon(m, at, tk.radius_at(rad, t), drop, seed + 500 + k, colour, shade)
    # It stands over everything for many kilometres round: all of it above a man's reach drawn out upwards, or its
    # crown is lost among the far things seen from the landing.
    m.v = [(x, y if y <= 4.0 else 4.0 + (y - 4.0) * 1.3, z) for x, y, z in m.v]
    bf.bench(p, 3.6, 4.6, 2.6)
    bf.stool(p.decor, 1.4, 5.2, fallen=True)
    bf.jug(p.decor, 5.3, 4.9, 0.0, 1.4)
    bf.lamp(m, 2.6, 2.3, 2.2, 1.6)
    lb.rubble(p, -5.5, 4.5, 4, 3.0, 2.0, rmin=0.6, rmax=1.3, hmax=0.6, mat="rock")


def water_tower(p, seed):
    """The tank on its stilts that watered the yard: seen on the ridge from half the map."""
    m = p.aerial
    top = 13.0
    for sx in (-1, 1):
        for sz in (-1, 1):
            solid(p, sx * 3.0, sz * 3.0, 0.55, 0.55, -0.05, 2.0, DARKWOOD, 0.45)
            beam(m, (sx * 3.0, 1.8, sz * 3.0), (sx * 2.2, top, sz * 2.2), 0.3, DARKWOOD, 0.45)
    corners = ((-1, -1), (1, -1), (1, 1), (-1, 1))
    for y0, y1 in ((0.6, 6.8), (6.8, top - 0.4)):
        r0, r1 = 3.0 - 0.8 * y0 / top, 3.0 - 0.8 * y1 / top
        for i in range(4):
            a, b = corners[i], corners[(i + 1) % 4]
            beam(m, (a[0] * r0, y0, a[1] * r0), (b[0] * r1, y1, b[1] * r1), 0.09, IRON, 0.5)
            beam(m, (b[0] * r0, y0, b[1] * r0), (a[0] * r1, y1, a[1] * r1), 0.09, IRON, 0.5)
            beam(m, (a[0] * r1, y1, a[1] * r1), (b[0] * r1, y1, b[1] * r1), 0.14, DARKWOOD)
    # A round deck no wider than the tank and a roof too steep to stand on: the yard under them is walked, so no
    # box can lift the enemies up to a player on top.
    drum(m, 0.0, 0.0, [(top + 0.01, 0.02), (top, 3.25), (top + 0.3, 3.25)], DARKWOOD, 14, 0.4)
    rng = np.random.RandomState(seed)
    for k in range(20):  # the staves of the tank, one gone
        if k == 3:
            continue
        a0, a1 = 2 * math.pi * k / 20, 2 * math.pi * (k + 0.94) / 20
        r = 3.1
        lo = [(r * math.cos(a0), top + 0.3, r * math.sin(a0)), (r * math.cos(a1), top + 0.3, r * math.sin(a1)),
              (r * math.cos(a1), top + 4.6, r * math.sin(a1)), (r * math.cos(a0), top + 4.6, r * math.sin(a0))]
        sheet(m, *lo, WOOD, rng.uniform(0.34, 0.6))
    for y in (top + 0.8, top + 2.4, top + 4.2):
        drum(m, 0.0, 0.0, [(y - 0.1, 3.18), (y + 0.1, 3.18)], IRON, 20, 0.45, cap=False)
    drum(m, 0.0, 0.0, [(top + 4.6, 3.5), (top + 8.1, 0.3), (top + 8.6, 0.25)], RUST, 14, 0.5)
    for x in (-0.3, 0.3):
        beam(m, (x, 0.4, 3.35), (x, top + 4.6, 3.15), 0.05, IRON)
    for i in range(40):
        beam(m, (-0.3, 0.7 + i * 0.43, 3.33 - 0.005 * i), (0.3, 0.7 + i * 0.43, 3.33 - 0.005 * i), 0.025, IRON)
    beam(m, (0.0, top, 0.0), (0.0, 0.2, 0.0), 0.22, ZINC, 0.45, 6)
    bent(m, [(0.0, 0.5, 0.0), (1.6, 0.6, 0.6), (4.4, 0.35, 1.0)], [0.18, 0.18, 0.18], ZINC, 0.5, 6)
    bf.cloth(m, -0.8, top + 0.2, 3.22, 0.9, top + 0.2, 3.22, 2.6, RED, 0.55, 0.8)
    bf.lamp(m, 2.2, top + 0.5, 2.55, 1.6)


def _slab(m, corners, top, colour, shade, lean):
    """A flat paving stone: its top within `corners`, its foot a little wider and under the ground."""
    cx = sum(c[0] for c in corners) / 4.0
    cz = sum(c[1] for c in corners) / 4.0
    lo = [(x + (x - cx) * 0.06, -0.03, z + (z - cz) * 0.06) for x, z in corners]
    hi = [(x - (x - cx) * 0.03, top + (x - cx) * lean[0] + (z - cz) * lean[1], z - (z - cz) * 0.03) for x, z in corners]
    bf.hexa(m, lo, hi, colour, shade, bottom=False)


@near
def _pebble(m, rng, x, z, w):
    drum(m, x, z, [(-0.01, w), (w * rng.uniform(0.35, 0.6), w * 0.55)], BARK if rng.uniform() < 0.6 else DAUB, rng.randint(4, 6),
         rng.uniform(0.1, 0.6), rng.uniform(0.0, 3.0))


@near
def _weed(m, rng, x, z):
    """A dry tuft between two stones."""
    for _ in range(rng.randint(5, 10)):
        a, lean, h = rng.uniform(0, 6.28), rng.uniform(0.03, 0.16), rng.uniform(0.07, 0.22)
        bx, bz = x + rng.uniform(-0.09, 0.09), z + rng.uniform(-0.09, 0.09)
        tri(m, (bx - 0.012, 0.0, bz), (bx + 0.012, 0.0, bz), (bx + lean * math.cos(a), h, bz + lean * math.sin(a)), STRAW,
            rng.uniform(0.0, 0.34))


@near
def _wear(m, rng, pts, top, colour, shade):
    """A crack that wanders across a stone, and the pits in it."""
    cx = sum(c[0] for c in pts) / 4.0
    cz = sum(c[1] for c in pts) / 4.0
    y = top + 0.014
    if rng.uniform() < 0.55:
        k = rng.randint(0, 4)
        x0, z0 = (pts[k][0] + pts[(k + 1) % 4][0]) / 2, (pts[k][1] + pts[(k + 1) % 4][1]) / 2
        path = [(x0 + (cx - x0) * t + rng.uniform(-0.09, 0.09), z0 + (cz - z0) * t + rng.uniform(-0.09, 0.09))
                for t in (0.1, 0.45, 0.8, 1.15)]
        for (ax, az), (bx, bz) in zip(path, path[1:]):
            beam(m, (ax, y, az), (bx, y, bz), 0.007, colour, max(shade - 0.34, 0.0), 3)
    for _ in range(rng.randint(0, 5)):
        x, z = cx + rng.uniform(-0.4, 0.4), cz + rng.uniform(-0.4, 0.4)
        w = rng.uniform(0.04, 0.13)
        box(m, x, y - 0.022, z, w, 0.012, w * rng.uniform(0.4, 0.8), colour, max(shade + rng.uniform(-0.16, 0.12), 0.0), rng.uniform(0.0, 3.1),
            bottom=False)


def _paving(m, rng):
    """Rings of flat stones round a middle one, worn, cracked and here and there gone; toward one side the dust has
    taken most of them, and the outer courses are only what is left."""
    # The middle one has split: what is left is five wedges that no longer meet.
    turn = 0.3
    for k in range(5):
        span = (1.5, 1.05, 1.35, 1.1, 1.283)[k]
        pts = [(rr * math.cos(t), rr * math.sin(t)) for rr, t in
               ((0.07, turn + 0.3), (1.19 + rng.uniform(-0.1, 0.06), turn + 0.035), (1.19 + rng.uniform(-0.1, 0.06), turn + span - 0.035),
                (0.07, turn + span - 0.3))]
        _slab(m, pts, rng.uniform(0.038, 0.056), BARK if k % 2 else IRON, rng.uniform(0.55, 0.8), (0.0, 0.0))
        _wear(m, rng, pts, 0.042, BARK if k % 2 else IRON, 0.65)
        turn += span
    buried = 2.5  # radians: where the dust lies over them
    r = 1.3
    for ring, width in enumerate((1.2, 1.4, 1.3, 1.5, 1.35, 1.45, 0.8, 0.7)):
        mid = r + width / 2
        a = rng.uniform(0.0, 6.28)
        end = a + 2 * math.pi
        while a < end - 0.05:
            step = min(rng.uniform(1.05, 1.95) / mid, end - a)
            if end - a - step < 0.6 / mid:
                step = end - a
            middle = a + step / 2
            off = math.atan2(math.sin(middle - buried), math.cos(middle - buried))
            gone = 0.03 + max(ring - 2, 0) * 0.055 + (0.55 if abs(off) < 0.62 and ring > 2 else 0.0) + (0.35 if ring >= 6 else 0.0)
            if rng.uniform() >= gone:
                g = 0.055 / mid
                jit = lambda: rng.uniform(-0.075, 0.075)
                pts = [(rr * math.cos(t) + jit(), rr * math.sin(t) + jit()) for rr, t in
                       ((r + 0.05, a + g), (r + width - 0.05, a + g), (r + width - 0.05, a + step - g), (r + 0.05, a + step - g))]
                top = rng.uniform(0.03, 0.058)
                lean = (rng.uniform(-0.012, 0.012), rng.uniform(-0.012, 0.012))
                roll = rng.uniform()
                if roll < 0.66:
                    colour, shade = BARK, rng.uniform(0.42, 0.72)
                elif roll < 0.8:
                    colour, shade = IRON, rng.uniform(0.7, 0.92)
                else:
                    colour, shade = DAUB, rng.uniform(0.0, 0.1)
                if rng.uniform() < 0.13 and step * mid > 1.3:  # broken across
                    ax, az = (pts[0][0] + pts[3][0]) / 2 + jit(), (pts[0][1] + pts[3][1]) / 2 + jit()
                    bx, bz = (pts[1][0] + pts[2][0]) / 2 + jit(), (pts[1][1] + pts[2][1]) / 2 + jit()
                    dx, dz = -math.sin(middle) * 0.035, math.cos(middle) * 0.035
                    _slab(m, [pts[0], pts[1], (bx - dx, bz - dz), (ax - dx, az - dz)], top, colour, shade, lean)
                    _slab(m, [(ax + dx, az + dz), (bx + dx, bz + dz), pts[2], pts[3]], top * 0.7, colour, shade - 0.05, lean)
                else:
                    _slab(m, pts, top, colour, shade, lean)
                _wear(m, rng, pts, top, colour, shade)
            elif rng.uniform() < 0.6:  # where one was lifted, its bed and the rubble of it
                for _ in range(rng.randint(2, 6)):
                    rr, t = r + rng.uniform(0.15, width - 0.15), a + rng.uniform(0.0, step)
                    _pebble(m, rng, rr * math.cos(t), rr * math.sin(t), rng.uniform(0.06, 0.16))
            if rng.uniform() < 0.3:  # something dry that rooted in the joint
                rr, t = r + rng.choice((0.02, width - 0.02)), a + rng.uniform(0.0, step)
                _weed(m, rng, rr * math.cos(t), rr * math.sin(t))
            for _ in range(rng.randint(0, 3)):  # grit in the joint
                rr, t = r + rng.uniform(0.0, width), a + rng.uniform(-0.04, 0.04) / mid
                _pebble(m, rng, rr * math.cos(t), rr * math.sin(t), rng.uniform(0.025, 0.06))
            a += step
        r += width


def _chaff(m, rng):
    """Straw trodden into the joints and lying in heaps where it was last forked."""
    heaps = [(rng.uniform(0, 6.28), rng.uniform(5.0, 11.0)) for _ in range(7)]
    for k in range(520):
        if k < 300:
            a, r = heaps[k % 7]
            x, z = r * math.cos(a) + rng.normal(0.0, 0.42), r * math.sin(a) + rng.normal(0.0, 0.42)
            y = 0.06 + rng.uniform(0.0, 0.07)
        else:
            a, r = rng.uniform(0, 6.28), rng.uniform(1.6, 12.0)
            x, z, y = r * math.cos(a), r * math.sin(a), 0.052
        t = rng.uniform(0, 6.28)
        length = rng.uniform(0.14, 0.4)
        beam(m, (x, y, z), (x + math.cos(t) * length, y + rng.uniform(-0.012, 0.02), z + math.sin(t) * length), 0.01, STRAW,
             rng.uniform(0.32, 0.68), 3)


@near
def _left_on_the_floor(m, rng):
    """The things of the last threshing, where they were dropped. All lie low: one walks over them."""
    # A flail: the staff and the swingle on its thong.
    beam(m, (3.7, 0.09, -3.9), (5.2, 0.09, -3.2), 0.035, WOOD, 0.55, 6)
    beam(m, (5.34, 0.09, -3.13), (5.62, 0.09, -2.45), 0.052, DARKWOOD, 0.6, 6)
    bent(m, [(5.2, 0.09, -3.2), (5.33, 0.13, -3.24), (5.34, 0.09, -3.13)], [0.014] * 3, IRON, 0.5, 3)
    # A wooden rake, teeth down.
    beam(m, (-4.3, 0.1, -3.4), (-6.0, 0.14, -2.2), 0.03, CUT, 0.45, 6)
    beam(m, (-6.24, 0.14, -2.54), (-5.76, 0.14, -1.86), 0.042, WOOD, 0.5, 4)
    for k in range(7):
        t = k / 6.0
        x, z = -6.22 + 0.44 * t, -2.51 + 0.62 * t
        beam(m, (x, 0.13, z), (x - 0.04, 0.02, z - 0.03), 0.016, CUT, 0.4, 3)
    # A sieve with what was in it.
    cx, cz = -3.6, 4.3
    for k in range(16):
        a, b = 2 * math.pi * k / 16, 2 * math.pi * (k + 1) / 16
        beam(m, (cx + 0.5 * math.cos(a), 0.11, cz + 0.5 * math.sin(a)), (cx + 0.5 * math.cos(b), 0.11, cz + 0.5 * math.sin(b)),
             0.05, WOOD, 0.62, 4)
    for k in range(-3, 4):
        half = math.sqrt(max(0.25 - (k * 0.13) ** 2, 0.0))
        beam(m, (cx + k * 0.13, 0.07, cz - half), (cx + k * 0.13, 0.07, cz + half), 0.008, STRAW, 0.2, 3)
        beam(m, (cx - half, 0.078, cz + k * 0.13), (cx + half, 0.078, cz + k * 0.13), 0.008, STRAW, 0.2, 3)
    # A sack that burst, and the seed out of it.
    bent(m, [(4.75, 0.08, 3.35), (4.98, 0.15, 3.47), (5.38, 0.2, 3.7), (5.72, 0.13, 3.88), (5.92, 0.07, 3.98)], [0.07, 0.22, 0.27, 0.2, 0.12],
         LINEN, 0.28, 7)
    bent(m, [(4.6, 0.05, 3.2), (4.72, 0.1, 3.32), (4.8, 0.09, 3.38)], [0.13, 0.05, 0.08], LINEN, 0.45, 5)
    beam(m, (4.76, 0.04, 3.44), (4.84, 0.19, 3.3), 0.018, DARKWOOD, 0.4, 4)
    drum(m, 6.15, 4.05, [(0.0, 0.52), (0.075, 0.28), (0.1, 0.06)], STRAW, 10, 0.5)
    for k in range(70):
        x, z = 6.3 + rng.normal(0.0, 0.42), 4.15 + rng.normal(0.0, 0.3)
        a = rng.uniform(0, 6.28)
        tri(m, (x, 0.056, z), (x + 0.04 * math.cos(a), 0.056, z + 0.04 * math.sin(a)),
            (x + 0.04 * math.cos(a + 2.2), 0.066, z + 0.04 * math.sin(a + 2.2)), STRAW, rng.uniform(0.45, 0.8))
    # A wheel off a cart, flat, two of its spokes gone.
    cx, cz = 7.6, -5.3
    for k in range(14):
        a, b = 2 * math.pi * k / 14, 2 * math.pi * (k + 1) / 14
        if k == 9:
            continue
        beam(m, (cx + 0.72 * math.cos(a), 0.09, cz + 0.72 * math.sin(a)), (cx + 0.72 * math.cos(b), 0.09, cz + 0.72 * math.sin(b)),
             0.06, DARKWOOD, 0.55, 4)
    for k in (0, 1, 3, 4, 6, 7):
        a = 2 * math.pi * k / 8
        beam(m, (cx, 0.1, cz), (cx + 0.7 * math.cos(a), 0.09, cz + 0.7 * math.sin(a)), 0.033, WOOD, 0.45, 4)
    drum(m, cx, cz, [(0.0, 0.15), (0.2, 0.12), (0.22, 0.05)], IRON, 8, 0.6)
    # A threshing board, its flints up, and the rope that drew it.
    for k in range(3):
        x = -7.3 + k * 0.3
        box(m, x, 0.02, 5.4 + k * 0.05, 0.27, 0.07, 1.8, WOOD, 0.35 + 0.08 * k, 0.18)
    for k in range(30):
        x, z = -7.3 + rng.uniform(-0.1, 0.72), 5.4 + rng.uniform(-0.75, 0.75)
        box(m, x, 0.09, z, 0.04, 0.03, 0.07, IRON, 0.7, rng.uniform(0, 3.14), bottom=False)
    bent(m, [(-7.15, 0.1, 4.55), (-6.6, 0.06, 3.9), (-6.9, 0.05, 3.3), (-6.3, 0.05, 2.9)], [0.022] * 4, LINEN, 0.3, 3)
    # A yoke and a jar on its side.
    bent(m, [(1.2, 0.09, 7.3), (1.55, 0.09, 7.62), (2.0, 0.11, 7.55), (2.45, 0.09, 7.75), (2.85, 0.09, 7.45)], [0.055] * 5, WOOD,
         0.5, 6)
    for x, z in ((1.62, 7.6), (2.42, 7.73)):
        bent(m, [(x - 0.14, 0.09, z), (x - 0.1, 0.06, z - 0.42), (x + 0.1, 0.06, z - 0.42), (x + 0.14, 0.09, z)], [0.022] * 4, CUT,
             0.4, 4)
    bent(m, [(-2.2, 0.16, -6.4), (-2.45, 0.19, -6.55), (-2.75, 0.17, -6.72), (-2.9, 0.12, -6.8)], [0.13, 0.2, 0.15, 0.07], CLAY, 0.55, 8)
    bf.drum(m, -2.93, -6.83, [(0.05, 0.09), (0.19, 0.09)], HOLLOW, 8, 0.5)


def threshing_floor(p, seed):
    """What lies under the landing: the yard's threshing floor, paved in rings, with straw in its joints and the things
    of the last threshing on it. Nothing of it is in the way: it has no boxes."""
    rng = np.random.RandomState(seed)
    m = p.decor
    _paving(m, rng)
    _chaff(m, rng)
    _left_on_the_floor(m, rng)


# ---------------------------------------------------------------------------------------------------------
# Scenes: what people left
# ---------------------------------------------------------------------------------------------------------

def hearth(p, seed):
    """Where a house burnt: the stove and its chimney still stand, the iron bed, the charred sills."""
    rng = np.random.RandomState(seed)
    solid(p, -0.4, -2.2, 1.9, 1.3, -0.05, 1.5, BRICK, 0.4)
    solid(p, -0.4, -2.45, 1.0, 0.8, 1.5, 3.6, BRICK, 0.48)
    bf.chimney(p.aerial, -0.4, -2.45, 3.6, 5.4)
    box(p.aerial, -0.4, 0.3, -1.52, 0.8, 0.7, 0.08, HOLLOW)
    for x0, z0, x1, z1 in ((-3.6, -3.0, 3.4, -3.0), (-3.6, -3.0, -3.6, 2.6), (3.4, -3.0, 3.4, 0.4), (-3.6, 2.6, -0.6, 2.6)):
        beam(p.decor, (x0, 0.1, z0), (x1, 0.08, z1), 0.17, HOLLOW, 0.6)
    for x, z in ((-3.6, -3.0), (3.4, -3.0), (-3.6, 2.6)):
        solid(p, x, z, 0.26, 0.26, -0.05, rng.uniform(0.9, 2.1), HOLLOW, 0.7)
    m = p.decor  # the bed
    for x in (1.1, 2.9):
        for z in (-1.6, 0.5):
            beam(m, (x, 0.0, z), (x, 1.0 if z < 0 else 0.65, z), 0.05, IRON)
        beam(m, (x, 0.45, -1.6), (x, 0.45, 0.5), 0.045, IRON)
    for z, y in ((-1.6, 1.0), (-1.6, 0.75), (0.5, 0.65)):
        beam(m, (1.1, y, z), (2.9, y, z), 0.04, IRON)
    for i in range(7):
        beam(m, (1.1, 0.46, -1.4 + i * 0.29), (2.9, 0.46, -1.4 + i * 0.29), 0.02, IRON)
    bf.jug(m, -1.9, -1.7, 0.0, 1.2)
    bf.bowl(m, 0.5, -1.4, 0.0, 0.3, IRON, 0.5)
    bf.stool(m, -1.4, 1.0, fallen=True)
    heap(m, -2.6, -0.6, 1.3, 0.35, HOLLOW, 0.75, 8, seed)


def awning(p, seed):
    """A table laid out of doors under a cloth on four poles, the chairs pushed back."""
    for x in (-3.0, 3.0):
        for z in (-2.2, 2.2):
            solid(p, x, z, 0.18, 0.18, -0.05, 2.5 if z < 0 else 2.2, DARKWOOD, 0.45)
    m = p.aerial
    # the cloth, sagging in the middle, one corner let go
    def at(u, v):
        x, z = -3.15 + 6.3 * u, -2.35 + 4.7 * v
        y = 2.5 - 0.3 * v - 0.32 * math.sin(math.pi * u) * math.sin(math.pi * v)
        if u > 0.99 and v > 0.99:
            y = 0.5
        elif u > 0.7 and v > 0.7:
            y -= (u - 0.7) * (v - 0.7) * 11.0
        return (x, y, z)

    for i in range(4):
        for j in range(3):
            sheet(m, at(i / 4, j / 3), at((i + 1) / 4, j / 3), at((i + 1) / 4, (j + 1) / 3), at(i / 4, (j + 1) / 3), LINEN,
                  0.42 + 0.1 * ((i + j) % 2), (0.15, 0.15, 0.15, 0.15))
    bf.table(p, 0.0, -0.1, 3.4, 1.0, seed=seed)
    bf.bench(p, 0.0, -1.15, 3.0)
    bf.stool(p.decor, -1.2, 1.1)
    bf.stool(p.decor, 0.3, 1.45)
    bf.stool(p.decor, 1.9, 1.3, fallen=True)
    bf.barrel(p.decor, -3.6, -1.0, 0.0)
    bf.lamp(m, 3.0, 1.6, 2.35, 1.0)


def halfload(p, seed):
    """A cart half loaded: what was to go is on it, the rest still stands on the ground beside."""
    bf.cart(p, -1.0, -0.4, 0.0, loaded=False, seed=seed)
    m = p.aerial
    box(m, -1.6, 0.78, -0.4, 0.9, 0.95, 1.15, DARKWOOD, 0.55)  # a cupboard laid on the bed
    box(m, -0.55, 0.8, -0.65, 0.8, 0.55, 0.6, WOOD, 0.45, 0.2)
    bf.sack(m, -0.35, 0.05, 0.8, 0.9)
    beam(m, (-2.2, 1.85, -0.9), (0.2, 1.5, 0.1), 0.02, LINEN, 0.6)
    solid(p, 2.4, -1.9, 1.3, 0.7, -0.05, 1.9, BLUE, 0.45)  # the wardrobe, too big to go
    box(p.aerial, 2.4, 0.2, -1.52, 0.04, 1.5, 0.06, IRON, 0.5)
    bf.open_door(p.aerial, 3.06, -1.5, 0.62, 1.7, 1.0, BLUE)
    box(p.decor, 1.9, 0.0, 1.3, 1.2, 0.5, 0.7, RUST, 0.4, 0.3)  # a chest left open
    sheet(p.decor, (1.3, 0.5, 0.82), (2.4, 0.5, 1.17), (2.5, 1.05, 0.95), (1.4, 1.05, 0.6), WOOD, 0.5)
    bf.cloth(p.decor, 1.55, 0.54, 1.35, 2.25, 0.54, 1.55, 0.45, RED, 0.55, 0.0)
    bf.stool(p.decor, 0.4, 2.2)
    bf.stool(p.decor, -0.6, 2.6, fallen=True)
    for x, z, s in ((-3.3, 1.6, 1.0), (-2.6, 2.1, 0.85)):
        bf.sack(p.decor, x, z, 0.0, s)
    bf.jug(p.decor, 2.9, 0.6, 0.0, 1.2)
    bf.bucket(p.decor, 3.2, 1.7, 0.0)


def marks(p, seed):
    """The row of marks where one family's land ended: cairns, posts, red rags."""
    rng = np.random.RandomState(seed)
    for k, x in enumerate((-3.7, -1.85, 0.0, 1.85, 3.7)):
        solid(p, x, 0.0, 0.8, 0.8, -0.05, 0.42, DAUB, rng.uniform(0.28, 0.42))
        box(p.decor, x, 0.42, 0.0, 0.55, 0.26, 0.55, DAUB, rng.uniform(0.35, 0.55), rng.uniform(0, 1.5))
        high = rng.uniform(1.6, 2.5) if k != 3 else 0.9
        beam(p.aerial, (x, 0.3, 0.0), (x + rng.uniform(-0.12, 0.12), high, rng.uniform(-0.12, 0.12)), 0.07, DARKWOOD, 0.5)
        if k != 3:
            bf.cloth(p.aerial, x + 0.05, high, 0.0, x + 0.12, high - 0.1, 0.55, rng.uniform(0.5, 0.85), RED, 0.55, 1.0)


def rows_field(f, p):
    """The fenced bed's own ground: small ridges, nothing on them."""
    ridge = 0.14 * np.cos(f.Z * math.pi / 1.0)
    inside = (np.abs(f.X) < 6.0) & (np.abs(f.Z) < 6.0)
    return np.where(inside, ridge, 0.0)


def seedbed(f, p):
    """A bed fenced with great care: every post the same, strings stretched for the rows, the watering can by the
    gate. Nothing came up."""
    h = rows_field(f, p)
    rng = np.random.RandomState(4600)
    side = 7.25  # over the middles of a row of the enemies' height grid (bf.on_grid)
    n = 10
    for i in range(n + 1):
        u = -side + 2 * side * i / n
        for x, z in ((u, -side), (u, side), (-side, u), (side, u)):
            if z == side and abs(x) < 1.0:
                continue
            solid(p, x, z, 0.14, 0.14, -0.05, 1.05, WOOD, 0.52, collide=False)
            drum(p.aerial, x, z, [(1.05, 0.11), (1.18, 0.02)], DARKWOOD, 4, 0.5, math.pi / 4)
    for y in (0.45, 0.85):
        for a, b in (((-side, -side), (side, -side)), ((-side, -side), (-side, side)), ((side, -side), (side, side)),
                     ((-side, side), (-1.45, side)), ((1.45, side), (side, side))):
            beam(p.aerial, (a[0], y, a[1]), (b[0], y, b[1]), 0.045, CUT, 0.45)
    collider(p, 0.0, -side, side * 2, 0.3, 1.1)
    for x in (-side, side):
        collider(p, x, 0.0, 0.3, side * 2, 1.1)
    for x in (-4.4, 4.4):
        collider(p, x, side, 5.9, 0.3, 1.1)
    bf.open_door(p.aerial, -1.4, side, 1.3, 1.0, 1.1, WOOD)
    for k in range(6):
        z = -5.0 + k * 2.0
        for x in (-6.0, 6.0):
            beam(p.decor, (x, 0.0, z), (x, 0.52, z), 0.035, CUT, 0.5)
        beam(p.decor, (-6.0, 0.48, z), (6.0, 0.48, z), 0.008, LINEN, 0.75, 3)
        box(p.decor, -6.25, 0.0, z, 0.1, 0.42, 0.42, LINEN, rng.uniform(0.4, 0.6))  # a label by each row
    drum(p.decor, 2.3, 8.3, [(0.0, 0.24), (0.45, 0.22)], ZINC, 8, 0.5)
    beam(p.decor, (2.5, 0.28, 8.3), (3.0, 0.52, 8.3), 0.04, ZINC, 0.5)
    bf.stool(p.decor, -2.4, 8.4)
    return h


def ricks(p, seed):
    """Frames for ricks that were never built up: a few poles and old straw gone flat."""
    rng = np.random.RandomState(seed)
    for k, (x, z, r) in enumerate(((-2.2, -1.6, 1.7), (2.3, 0.2, 1.4), (-0.8, 2.6, 1.0))):
        apex = (x + rng.uniform(-0.3, 0.3), 2.6 if k != 2 else 1.6, z + rng.uniform(-0.3, 0.3))
        for i in range(3):
            a = 2 * math.pi * i / 3 + k
            beam(p.aerial, (x + r * math.cos(a), 0.0, z + r * math.sin(a)),
                 (apex[0] - 0.3 * math.cos(a), apex[1] + 0.35, apex[2] - 0.3 * math.sin(a)), 0.07, DARKWOOD, 0.5)
        heap(p.decor, x, z, r * 0.95, 0.75 - 0.18 * k, STRAW, 0.36 + 0.06 * k, 10, seed + k)
        solid(p, x, z, 0.8, 0.8, -0.05, 0.4, STRAW, 0.3)
    bf.tool(p.decor, 0.6, -2.6, "fork", (0.3, 0.2))


def drying(p, seed):
    """The drying frames, with what was hung out still on them."""
    rng = np.random.RandomState(seed)
    for z in (-1.8, 1.8):
        for x in (-3.6, 0.0, 3.6):
            solid(p, x, z, 0.18, 0.18, -0.05, 2.3, DARKWOOD, 0.45)
        for y in (2.25, 1.75):
            beam(p.aerial, (-3.8, y, z), (3.8, y, z), 0.05, CUT, 0.45)
        x = -3.3
        while x < 2.9:
            w = rng.uniform(0.5, 1.3)
            if rng.uniform() < 0.72 and not (-0.3 < x + w / 2 < 0.3):
                bf.cloth(p.aerial, x, 2.22, z, x + w, 2.22, z, rng.uniform(0.7, 1.7), LINEN if rng.uniform() < 0.75 else RED,
                         rng.uniform(0.4, 0.65), 0.7)
            x += w + rng.uniform(0.2, 0.6)
    drum(p.decor, 1.8, 0.0, [(0.0, 0.34), (0.4, 0.46), (0.42, 0.4)], STRAW, 9, 0.45)
    bf.bucket(p.decor, -2.0, 0.2, 0.0, 1.3)


def hives(p, seed):
    """A row of hives with no bees: lids off, one on its side."""
    rng = np.random.RandomState(seed)
    for k, x in enumerate((-3.4, -1.7, 0.0, 1.7, 3.4)):
        z = rng.uniform(-0.3, 0.3)
        if k == 3:
            box(p.decor, x, 0.0, z + 0.5, 1.1, 0.7, 0.8, LINEN, 0.35, 0.4)
            continue
        for dx in (-0.3, 0.3):
            box(p.decor, x + dx, 0.0, z, 0.1, 0.45, 0.7, DARKWOOD, 0.45)
        colour = (BLUE, LINEN, WOOD)[rng.randint(3)]
        solid(p, x, z, 0.85, 0.75, 0.45, 1.15, colour, rng.uniform(0.35, 0.55))
        box(p.solid, x, 0.55, z + 0.39, 0.3, 0.05, 0.04, HOLLOW)
        if k % 2 == 0:
            lo = [(x - 0.55, 1.15, z - 0.48), (x + 0.55, 1.15, z - 0.48), (x + 0.55, 1.15, z + 0.48), (x - 0.55, 1.15, z + 0.48)]
            hexa(p.aerial, lo, [(x - 0.4, 1.42, z - 0.3), (x + 0.4, 1.42, z - 0.3), (x + 0.4, 1.42, z + 0.3), (x - 0.4, 1.42, z + 0.3)],
                 RUST, 0.45)
        else:
            box(p.decor, x + 0.55, 0.0, z + 1.0, 1.0, 0.14, 0.85, RUST, 0.4, 0.7)
    bf.stool(p.decor, -2.6, 1.7)
    bf.bowl(p.decor, -2.0, 1.9, 0.0, 0.22)


def oven(p, seed):
    """The bread oven of the yard, cold, and the wood split for it."""
    solid(p, -1.6, -0.6, 2.8, 2.6, -0.05, 0.9, DAUB, 0.34)
    drum(p.aerial, -1.6, -0.6, [(0.9, 1.35), (1.5, 1.25), (2.0, 0.85), (2.25, 0.3)], DAUB, 10, 0.55)
    bf.chimney(p.aerial, -1.6, -1.5, 1.6, 3.2)
    box(p.aerial, -1.6, 0.95, 0.66, 0.85, 0.65, 0.16, HOLLOW)
    box(p.aerial, -1.6, 1.6, 0.7, 1.1, 0.14, 0.2, BRICK, 0.45)
    rng = np.random.RandomState(seed)
    for row in range(4):
        for k in range(7 - row // 2):
            x = 1.3 + k * 0.36 + 0.18 * (row % 2)
            beam(p.decor, (x, 0.17 + row * 0.3, -2.2), (x + rng.uniform(-0.05, 0.05), 0.17 + row * 0.3, -0.9), 0.19,
                 BARK if rng.uniform() < 0.6 else CUT, rng.uniform(0.35, 0.6), 6)
    collider(p, 2.4, -1.55, 2.6, 1.4, 1.2)
    drum(p.decor, 1.4, 1.2, [(0.0, 0.42), (0.55, 0.38)], BARK, 9, 0.45)
    beam(p.decor, (1.4, 0.56, 1.2), (1.9, 1.3, 1.5), 0.035, CUT, 0.5)
    box(p.decor, 1.4, 0.58, 1.2, 0.3, 0.1, 0.12, IRON, 0.5)
    beam(p.decor, (-0.1, 0.0, 1.0), (-1.0, 1.7, 0.4), 0.035, CUT, 0.5)
    box(p.decor, -0.1, 0.02, 1.05, 0.7, 0.05, 0.6, WOOD, 0.5, 0.5)
    bf.bench(p, -1.0, 2.3, 2.2)
    for k in range(3):
        bf.bowl(p.decor, -1.7 + k * 0.6, 2.3, 0.5, 0.2, CLAY, 0.55)


def drill(p, seed):
    """A seed drill where it was unhitched, its hopper still full, its spouts over the earth."""
    solid(p, 0.0, 0.0, 3.6, 1.0, 0.7, 1.45, BLUE, 0.4)
    m = p.aerial
    box(m, 0.0, 1.45, 0.0, 3.4, 0.06, 0.8, STRAW, 0.5)
    sheet(m, (-1.8, 1.45, -0.5), (1.8, 1.45, -0.5), (1.8, 2.3, -1.0), (-1.8, 2.3, -1.0), BLUE, 0.55)
    for x in (-2.25, 2.25):  # over the middles of a row of the enemies' height grid (bf.on_grid)
        iron_wheel(m, x, 0.85, 0.0, 0.85, "x", 8, 0.07)
        collider(p, x, 0.0, 0.3, 1.6, 1.7)
    for k in range(7):
        x = -1.5 + k * 0.5
        bent(m, [(x, 0.7, 0.3), (x, 0.4, 0.55), (x, 0.05, 0.6)], [0.07, 0.05, 0.04], IRON, 0.5, 4)
    for x in (-0.5, 0.5):
        beam(m, (x, 0.9, -0.4), (x * 0.3, 0.1, -3.4), 0.07, DARKWOOD)
    for k in range(3):
        heap(p.decor, -1.2 + k * 1.1, 1.0 + 0.2 * k, 0.45, 0.14, STRAW, 0.6, 7, seed + k)
    bf.sack(p.decor, 2.9, 1.6, 0.0, 1.1)
    bf.sack(p.decor, 3.3, 0.9, 0.0, 0.9, 0.4)


def trough(p, seed):
    """The troughs where the beasts were watered, the pipe that fed them broken."""
    for x in (-2.1, 0.3, 2.7):
        solid(p, x, 0.0, 2.2, 0.9, -0.05, 0.62, DAUB, 0.34)
        box(p.solid, x, 0.6, 0.0, 1.9, 0.04, 0.62, HOLLOW)
    m = p.aerial
    solid(p, -3.65, 0.0, 0.3, 0.3, -0.05, 1.7, IRON, 0.55)
    bent(m, [(-3.65, 1.6, 0.0), (-3.65, 2.0, 0.0), (-3.05, 1.95, 0.0), (-2.85, 1.6, 0.0)], [0.08] * 4, IRON, 0.5, 5)
    beam(m, (-3.65, 1.3, 0.0), (-4.0, 2.1, 0.45), 0.04, IRON)
    bent(p.decor, [(-4.2, 0.12, -0.3), (-1.0, 0.1, -1.6), (1.4, 0.1, -1.5)], [0.09] * 3, ZINC, 0.45, 5)
    beam(p.decor, (2.3, 0.1, -1.7), (4.2, 0.35, -2.4), 0.09, ZINC, 0.45, 5)
    bf.bucket(p.decor, -3.3, 1.2, 0.0, 1.2)
    bf.cloth(p.aerial, 4.3, 0.7, 0.4, 3.6, 0.66, 0.5, 0.45, RED, 0.5, 0.3)


def stores(p, seed):
    """Sacks of seed stacked for carrying away, a cloth over them on poles that has half come down."""
    rng = np.random.RandomState(seed)
    for row, count in ((0, 6), (1, 4), (2, 2)):
        for k in range(count):
            x = -1.6 + k * 0.62 + row * 0.62
            for z in (-0.4, 0.35):
                bf.sack(p.decor, x + rng.uniform(-0.08, 0.08), z + rng.uniform(-0.08, 0.08), row * 0.5, 1.05, rng.uniform(0.42, 0.68))
    collider(p, 0.0, 0.0, 3.9, 1.5, 1.1)
    for x, z, h in ((-2.8, -1.4, 2.5), (2.8, -1.4, 2.3), (-2.8, 1.4, 2.4), (2.8, 1.4, 0.9)):
        solid(p, x, z, 0.16, 0.16, -0.05, h, DARKWOOD, 0.45)
    sheet(p.aerial, (-2.9, 2.45, -1.5), (2.9, 2.25, -1.5), (1.2, 1.7, 0.4), (-2.9, 2.35, 1.5), DAUB, 0.4, (0.0, 0.0, 0.3, 0.0))
    sheet(p.aerial, (2.9, 2.25, -1.5), (2.9, 0.85, 1.5), (1.9, 0.15, 2.6), (1.2, 1.7, 0.4), DAUB, 0.52, (0.0, 0.0, 0.4, 0.3))
    bf.sack(p.decor, 3.4, 2.6, 0.0, 0.9)


def chairs(p, seed):
    """Two chairs set side by side to look east, a lamp between them that still burns, the trunk standing open."""
    for z in (-0.9, 0.9):
        solid(p, 0.0, z, 0.7, 0.7, 0.45, 0.55, WOOD, 0.55, collide=False)
        for dx in (-0.28, 0.28):
            for dz in (-0.28, 0.28):
                beam(p.decor, (dx, 0.0, z + dz), (dx, 0.5, z + dz), 0.04, DARKWOOD)
        for dz in (-0.28, 0.0, 0.28):
            beam(p.decor, (-0.3, 0.55, z + dz), (-0.46, 1.35, z + dz), 0.035, DARKWOOD)
        beam(p.decor, (-0.46, 1.35, z - 0.34), (-0.46, 1.35, z + 0.34), 0.055, WOOD, 0.55)
    bf.cloth(p.decor, -0.44, 1.38, 0.62, -0.44, 1.38, 1.18, 0.75, RED, 0.55, 0.4)
    solid(p, 0.3, 0.0, 0.45, 0.45, -0.05, 0.55, CUT, 0.4)
    bf.lamp(p.aerial, 0.3, 0.6, 0.0, 1.1)
    solid(p, -2.2, 1.6, 1.5, 0.8, -0.05, 0.65, DARKWOOD, 0.45)
    sheet(p.aerial, (-2.95, 0.65, 1.2), (-1.45, 0.65, 1.2), (-1.45, 1.4, 0.9), (-2.95, 1.4, 0.9), DARKWOOD, 0.55)
    bf.cloth(p.decor, -2.7, 0.7, 2.0, -1.8, 0.7, 2.0, 0.45, LINEN, 0.55, 0.0)
    bf.cloth(p.decor, -1.9, 0.7, 1.6, -1.6, 0.7, 2.0, 0.55, BLUE, 0.6, 0.0)
    bf.jug(p.decor, 1.0, -1.4, 0.0)
    bf.bowl(p.decor, 1.3, -0.9, 0.0, 0.18)


def _fieldstone(m, x, y, z, sx, sy, sz, yaw):
    """One stone of a dry wall: seven uneven sides, narrower at foot and head, its own shade of its own stone."""
    look = lb.look_rng(x, y, z)
    kinds = (DAUB, DAUB, DAUB, CUT, EARTH, BARK)
    colour = kinds[look.randint(len(kinds))]
    shade = look.uniform(0.02, 0.3) if colour in (DAUB, CUT) else look.uniform(0.75, 0.95)
    ca, sa = math.cos(yaw), math.sin(yaw)
    turn = look.uniform(0.0, 0.9)

    def at(a, r, h):
        u, v = math.cos(a), math.sin(a)
        # Between an ellipse and a brick: a stone picked to lie on another one.
        u, v = math.copysign(abs(u) ** 0.4, u) * sx / 2 * r, math.copysign(abs(v) ** 0.4, v) * sz / 2 * r
        return (x + u * ca + v * sa, y + h, z - u * sa + v * ca)

    angles = [turn + (k + look.uniform(-0.2, 0.2)) * 2 * math.pi / 7 for k in range(7)]
    rings = []
    for high, r, rough in ((0.0, 0.93, 0.05), (0.45, 0.97, 0.03), (1.0, 0.86, 0.1)):
        tone = paint(colour, min(shade + 0.1 * high, 1.0))
        rings.append([m.vert(at(a, r * look.uniform(1.0 - rough, 1.0 + rough), sy * high + (look.uniform(-0.14, 0.04) * sy if high == 1.0 else 0.0)),
                             tone) for a in angles])
    centre = (x, y + sy / 2, z)
    top = m.vert((x + look.uniform(-0.1, 0.1) * sx, y + sy, z + look.uniform(-0.1, 0.1) * sz), paint(colour, min(shade + 0.14, 1.0)))
    for k in range(7):
        n = (k + 1) % 7
        for low, high in zip(rings, rings[1:]):
            m.quad(low[k], high[k], high[n], low[n], THING, 1.0, centre)
        m.tri(rings[-1][k], rings[-1][n], top, THING, 1.0, centre)


def stacked(p, x, z, height, along_x, rng):
    """One column of a dry stone wall, its own box round it."""
    # The small stuff packed inside: the chinks are dark, not daylight.
    core = max(height * 0.7, min(height - 0.06, 0.82))  # over 0.7 m: a walker steps no higher (the enemies' grid)
    box(p.solid, x, -0.04, z, 0.86 if along_x else 0.2, core, 0.2 if along_x else 0.86, EARTH, 0.6)
    y = 0.0
    while y < height - 0.12:
        s = min(rng.uniform(0.3, 0.42), height - y)
        jx, jz, turn = rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03), rng.uniform(0.3, 0.6)
        _fieldstone(p.solid, x + jx, y - 0.03, z + jz, 0.72 if along_x else 0.55, s + 0.03, 0.55 if along_x else 0.72,
                    (turn - 0.45) * 0.7)
        y += s
    p.boxes.append([round(v, 3) for v in (x, (y - 0.03) / 2, z, 0.76 if along_x else 0.6, y + 0.03, 0.6 if along_x else 0.76)])


def half_wall(p, seed):
    """The stone wall of a house that was being built: two courses of a third side, the barrow still loaded."""
    rng = np.random.RandomState(seed)

    def course(x0, z0, x1, z1, high):
        n = int(math.hypot(x1 - x0, z1 - z0) / 0.75)
        for k in range(n):
            t = (k + 0.5) / n
            h = high(t)
            x, z = x0 + (x1 - x0) * t, z0 + (z1 - z0) * t
            stacked(p, x, z, h, abs(x1 - x0) > abs(z1 - z0), rng)

    course(-3.6, -2.8, 3.0, -2.8, lambda t: 1.9 - 0.7 * t)
    course(-3.68, -2.4, -3.68, 2.4, lambda t: 1.7 - 1.1 * t)  # its core on a row of the grid's cells (bf.on_grid)
    course(3.3, -2.6, 3.3, 0.0, lambda t: 0.75)
    for x, z, y in ((-1.9, -0.2, 0.0), (-1.4, 0.35, 0.0), (-1.75, 0.3, 0.34)):
        box(p.decor, x, y, z, 0.65, 0.34, 0.5, DAUB, rng.uniform(0.4, 0.65), rng.uniform(0, 1.5))
    lo = [(0.2, 0.45, 0.4), (1.7, 0.45, 0.4), (1.7, 0.45, 1.4), (0.2, 0.45, 1.4)]
    hexa(p.aerial, lo, [(0.0, 0.95, 0.25), (1.9, 0.95, 0.25), (1.9, 0.95, 1.55), (0.0, 0.95, 1.55)], RUST, 0.4)
    heap(p.decor, 0.95, 0.9, 0.7, 1.25, DAUB, 0.45, 7, seed)
    iron_wheel(p.decor, 2.2, 0.35, 0.9, 0.35, "z", 6, 0.05)
    for z in (0.45, 1.35):
        beam(p.decor, (1.6, 0.55, z), (-0.7, 0.75, z), 0.04, DARKWOOD)
    collider(p, 0.95, 0.9, 1.7, 1.1, 1.0, 0.95, 0.9)
    box(p.decor, -1.2, 0.0, 2.4, 1.6, 0.3, 0.9, WOOD, 0.4, 0.15)  # the mortar box
    box(p.decor, -1.2, 0.26, 2.4, 1.4, 0.06, 0.72, DAUB, 0.65, 0.15)
    bf.tool(p.decor, 0.1, 2.6, "spade", (0.2, 0.1))
    bf.tool(p.decor, -2.5, 2.5, "hoe", (-0.3, 0.0))


# ---------------------------------------------------------------------------------------------------------
# The poles and the other fences
# ---------------------------------------------------------------------------------------------------------

def _pole(m, lean, height=7.6):
    top = (lean[0], height, lean[1])
    beam(m, (0.0, -0.1, 0.0), top, 0.17, DARKWOOD, 0.45, 6, 0.11)
    k = 7.3 / height
    y, x, z = 7.3, lean[0] * k, lean[1] * k
    beam(m, (x - 0.85, y, z), (x + 0.85, y, z), 0.07, DARKWOOD, 0.5)
    for dx in (-0.75, -0.35, 0.35, 0.75):
        drum(m, x + dx, z, [(y + 0.05, 0.045), (y + 0.2, 0.06), (y + 0.24, 0.02)], LINEN, 5, 0.75)
    beam(m, (x, y - 0.8, z), (x + 0.45, y, z), 0.035, IRON)


def pole(p, seed):
    _pole(p.aerial, (0.0, 0.0))
    collider(p, 0.0, 0.0, 0.4, 0.4, 2.4)
    if seed % 2:
        bf.cloth(p.aerial, 0.14, 2.3, 0.0, 0.16, 2.2, 0.4, 0.55, RED, 0.55, 1.0)


def pole_leaning(p, seed):
    lean = (0.25, 0.75 if seed % 2 else -0.75)
    _pole(p.aerial, lean, 7.5)
    collider(p, 0.0, 0.0, 0.7, 0.7, 2.0, lean[0] * 0.26, lean[1] * 0.26)
    beam(p.aerial, (0.0, 3.6, 0.3 if seed % 2 else -0.3), (1.6, 0.0, 1.0 if seed % 2 else -1.0), 0.06, DARKWOOD)


def pole_down(p, seed):
    """Snapped: the stump stands, the rest lies across the grass with its bar and its wire in coils."""
    solid(p, 0.0, 0.0, 0.34, 0.34, -0.05, 1.3, DARKWOOD, 0.45)
    tri(p.aerial, (-0.15, 1.3, -0.1), (0.15, 1.3, 0.1), (0.05, 1.85, 0.0), CUT, 0.55)
    beam(p.aerial, (0.3, 0.4, 0.2), (4.4, 0.14, 2.6), 0.14, DARKWOOD, 0.45, 6, 0.1)
    beam(p.aerial, (3.6, 0.2, 2.9), (4.3, 0.75, 1.7), 0.07, DARKWOOD, 0.5)
    pts = []
    for k in range(40):
        a = k * 0.62
        r = 0.8 + 0.25 * math.sin(k * 0.4)
        pts.append((2.4 + r * math.cos(a) + k * 0.05, 0.07 + 0.09 * abs(math.sin(k * 1.3)), -0.6 + r * math.sin(a)))
    for a, b in zip(pts, pts[1:]):
        beam(p.decor, a, b, 0.012, IRON, 0.55, 3)


def fence_stone(p, seed):
    """A wall of field stones laid dry, a length of it tumbled."""
    rng = np.random.RandomState(seed)
    zc = EDGE + 0.06  # thicker than a fence: it stands a little further into its block
    p.boxes.append([0.0, 0.5, zc, SPAN * 2, 1.1, 0.62])
    # The small stuff packed inside: up to where a walker cannot step over it, but for the tumbled length.
    for x0, x1 in ((-SPAN + 0.15, 0.9), (2.2, SPAN - 0.15)) if seed % 2 == 0 else ((-SPAN + 0.15, SPAN - 0.15),):
        box(p.solid, (x0 + x1) / 2, -0.05, zc, x1 - x0, 0.83, 0.18, EARTH, 0.6)
    if seed % 2 == 0:
        box(p.solid, 1.55, -0.05, zc, 1.3, 0.4, 0.18, EARTH, 0.6)
    x = -SPAN
    while x < SPAN - 0.1:
        w = min(rng.uniform(0.34, 0.72), SPAN - x)
        fallen = 0.9 < x < 2.2 and seed % 2 == 0
        y = 0.0
        high = 0.45 if fallen else rng.uniform(0.85, 1.05)
        while y < high - 0.12:
            s = min(rng.uniform(0.17, 0.34), high - y)
            jx, jz, trim = rng.uniform(-0.05, 0.05), rng.uniform(-0.07, 0.07), rng.uniform(0.04, 0.12)
            deep, _tone, turn = rng.uniform(0.4, 0.56) - y * 0.12, rng.uniform(0.55, 0.95), rng.uniform(-0.16, 0.16)
            # Each stone lies over the joint under it, as far as the wall goes.
            half = (w + 0.14 - trim) / 2
            at = min(max(x + w / 2 + jx + (0.11 if int(y * 9.0) % 2 else -0.11), -SPAN + half), SPAN - half)
            _fieldstone(p.solid, at, y - 0.04, zc + jz, half * 2, s + 0.03, deep, turn)
            y += s
        if fallen:
            for _ in range(3):
                fx, fz, _tone, turn = x + rng.uniform(0, w), EDGE + rng.uniform(0.4, 1.0), rng.uniform(0.35, 0.55), rng.uniform(0, 3)
                _fieldstone(p.decor, fx, -0.04, fz, 0.44, 0.27, 0.34, turn)
        x += w


def fence_wattle(p, seed):
    """A hurdle of woven rods between stakes, sagging."""
    rng = np.random.RandomState(seed)
    collider(p, 0.0, EDGE, SPAN * 2, 0.2, 1.1)
    stakes = [-SPAN + 0.06 + i * (SPAN * 2 - 0.12) / 10 for i in range(11)]
    for x in stakes:
        solid(p, x, EDGE, 0.11, 0.11, -0.05, rng.uniform(1.0, 1.2), DARKWOOD, rng.uniform(0.4, 0.6), collide=False)
    # A straight rod inside the weave, which is only drawn: it puts the hurdle on the enemies' grid between the stakes.
    beam(p.aerial, (stakes[0], 0.86, EDGE), (stakes[-1], 0.86, EDGE), 0.035, BARK, 0.45)
    for k in range(7):
        y = 0.16 + k * 0.14
        for i, (a, b) in enumerate(zip(stakes, stakes[1:])):
            off = 0.09 if (i + k) % 2 == 0 else -0.09
            mid = ((a + b) / 2, y + rng.uniform(-0.05, 0.03), EDGE + off)
            beam(p.decor, (a, y, EDGE - off), mid, 0.035, BARK if k % 3 else WOOD, rng.uniform(0.38, 0.6), 3)
            beam(p.decor, mid, (b, y, EDGE + off), 0.035, BARK if k % 3 else WOOD, rng.uniform(0.38, 0.6), 3)


# ---------------------------------------------------------------------------------------------------------
# Shapes of land: the generator stamps their heights into the ground
# ---------------------------------------------------------------------------------------------------------

def _stones_on(p, seed, spots):
    """Rocks sitting on a slope: (x, z, size, height)."""
    rng = np.random.RandomState(seed)
    for x, z, s, h in spots:
        p.rock(x, z, s * rng.uniform(0.85, 1.15), s * rng.uniform(0.75, 1.05), h, free=True)


def land_heap(f, p):
    """A spoil heap beside a diggings."""
    h = f.blob(-0.3, 0.2, 4.6, 3.4, 20.0, 1.7, seed=3) + f.blob(2.0, -2.2, 2.4, 2.4, 0.0, 0.7, seed=4)
    _stones_on(p, 5101, [(-2.4, 2.0, 0.8, 0.5), (2.6, 1.6, 0.6, 0.4)])
    bf.tool(p.decor, 0.4, 0.3, "spade", (0.2, 0.3), 1.55)
    return h * f.window(1.5)


def land_heaps(f, p):
    """Three heaps thrown out of a ditch, a barrow run up one of them."""
    h = lb.smooth_max(f.blob(-3.6, -2.0, 5.8, 5.0, 30.0, 1.9, seed=11), f.blob(3.2, 2.2, 6.0, 5.4, -20.0, 2.2, seed=12), 0.6)
    h = lb.smooth_max(h, f.blob(3.8, -4.8, 4.0, 3.6, 0.0, 1.0, seed=13), 0.5)
    h = np.where(h < 0.05, 0.0, h)
    _stones_on(p, 5102, [(-7.0, 2.5, 1.1, 0.7), (7.0, -1.0, 0.9, 0.6), (-1.0, -6.5, 0.8, 0.5)])
    beam(p.decor, (-8.0, 0.1, 6.0), (-2.0, 1.2, 1.0), 0.14, WOOD, 0.4)
    return h * f.window(2.0)


def land_cairn(f, p):
    """Stones picked off a dozen fields and thrown on one heap for years."""
    h = f.blob(0.0, 0.0, 7.6, 6.4, 25.0, 2.0, seed=21) * f.window(2.0)
    rng = np.random.RandomState(5103)
    spots = []
    for k in range(17):
        a, r = rng.uniform(0, 2 * math.pi), 5.0 * math.sqrt(rng.uniform())
        spots.append((r * math.cos(a), r * math.sin(a) * 0.8, rng.uniform(0.9, 2.0), rng.uniform(0.45, 1.1) * (1.4 - r / 6.0)))
    _stones_on(p, 5104, spots)
    bent(p.aerial, [(0.2, 1.6, 0.0), (0.5, 3.4, 0.1), (0.3, 4.2, -0.1)], [0.14, 0.1, 0.05], DARKWOOD, 0.45, 5)
    bf.cloth(p.aerial, 0.45, 4.1, 0.0, 0.5, 4.0, 0.55, 0.8, RED, 0.55, 1.0)
    return h


def land_ridge(f, p):
    """A rib of rock the plough went round: it breaks out of the ground along its length."""
    h = f.blob(0.0, 0.0, 14.0, 4.6, 0.0, 1.5, flat=0.2, warp=0.2, seed=31)
    rng = np.random.RandomState(5105)
    for k in range(9):
        x = -10.5 + k * 2.6 + rng.uniform(-0.5, 0.5)
        z = rng.uniform(-0.8, 0.8)
        high = rng.uniform(1.2, 2.9) * (1.0 - abs(x) / 17.0)
        _stones_on(p, 5110 + k, [(x, z, rng.uniform(1.6, 2.8), high)])
    _stones_on(p, 5106, [(-12.0, 2.2, 0.9, 0.5), (11.6, -2.4, 1.1, 0.6), (3.0, 3.0, 0.8, 0.4)])
    return h * f.window(1.5)


def land_balk(f, p):
    """An unploughed balk between two men's land: a long low bank."""
    h = f.blob(0.0, 0.0, 9.4, 3.6, 0.0, 1.1, flat=0.3, warp=0.1, seed=41)
    _stones_on(p, 5107, [(-6.0, 0.4, 1.0, 0.7), (-4.9, -0.3, 0.7, 0.45), (5.4, 0.0, 1.2, 0.8)])
    for x in (-7.6, 0.6, 7.6):
        beam(p.aerial, (x, -0.1, 0.0), (x + 0.1, 2.0, 0.1), 0.08, DARKWOOD, 0.5)
    bf.cloth(p.aerial, 0.68, 1.95, 0.1, 0.72, 1.85, 0.6, 0.6, RED, 0.55, 1.0)
    return h * f.window(1.0)


def land_claypit(f, p):
    """Where the daub was dug: a pit with its spoil round it and the plank they wheeled it out by."""
    rim = f.blob(0.0, 0.0, 9.4, 8.6, 10.0, 1.0, seed=51)
    hole = f.blob(-0.6, 0.4, 6.4, 5.4, 10.0, 2.3, flat=0.25, seed=52)
    h = rim - hole
    beam(p.decor, (1.4, -1.1, -1.0), (7.4, 0.95, -3.4), 0.18, WOOD, 0.45)
    bf.bucket(p.decor, -1.0, -0.4, -1.25, 1.2)
    bf.tool(p.decor, -2.0, 1.4, "spade", (0.25, -0.1), -1.3)
    return np.maximum(h, -1.45) * f.window(1.5)


def land_reservoir(f, p):
    """A dry pond: a ring of bank with a breach in it, the sluice post still standing."""
    d = np.sqrt(f.X * f.X + f.Z * f.Z)
    bank = 1.6 * lb.smoothstep(1.0 - np.abs(d - 9.8) / 4.6)
    a = np.arctan2(f.Z, f.X)
    gap = lb.smoothstep((np.abs(np.angle(np.exp(1j * (a - 1.1)))) - 0.18) / 0.55)
    h = bank * gap - 0.5 * lb.smoothstep((7.0 - d) / 3.0)
    for z in (-0.8, 0.8):
        x = 9.6 * math.cos(1.1)
        solid(p, x + z, 9.6 * math.sin(1.1) - z * 0.5, 0.3, 0.3, -0.05, 2.6, DARKWOOD, 0.45)
    beam(p.aerial, (3.4, 2.5, 9.2), (5.4, 2.5, 8.2), 0.12, DARKWOOD)
    box(p.aerial, 4.4, 0.9, 8.7, 1.8, 1.0, 0.12, WOOD, 0.45, 0.46)
    _stones_on(p, 5109, [(-3.0, -2.0, 0.9, 0.5), (2.0, 1.0, 0.6, 0.35), (-9.5, 4.0, 1.0, 0.6)])
    return h * f.window(1.5)


def land_gullyhead(f, p):
    """The head of a gully the rain has started: a bitten hollow that fans out into the field."""
    h = -f.blob(-1.0, -1.0, 8.6, 4.2, 35.0, 1.4, flat=0.2, warp=0.3, seed=61)
    h -= f.blob(3.4, 2.6, 4.4, 3.0, 55.0, 0.45, warp=0.3, seed=62)
    h += f.blob(-3.0, 4.6, 4.4, 3.0, 35.0, 0.6, seed=63)
    _stones_on(p, 5111, [(-4.0, -3.2, 1.2, 0.7), (0.5, 0.2, 0.8, 0.45), (2.6, 1.9, 0.6, 0.35), (-5.8, -2.0, 0.9, 0.5)])
    for x, z in ((-1.6, 2.4), (-6.4, 0.6), (2.0, -3.6)):
        bent(p.decor, [(x, 0.0, z), (x + 0.5, -0.3, z - 0.5), (x + 0.8, -0.9, z - 0.9)], [0.1, 0.06, 0.02], BARK, 0.45, 4)
    return np.maximum(h, -1.45) * f.window(1.5)


def land_outcrop(f, p):
    """Bare rock that no plough could move: great slabs leaning together."""
    h = f.blob(0.0, 0.0, 8.0, 6.6, 15.0, 1.3, seed=71) * f.window(2.0)
    _stones_on(p, 5112, [(-1.4, 0.2, 5.0, 6.4), (2.8, -1.2, 3.8, 2.2), (-4.4, -2.4, 2.8, 1.6), (1.2, 3.2, 2.4, 1.3), (5.8, 2.0, 1.4, 0.8),
                         (-5.6, 3.0, 1.2, 0.7), (4.4, -4.4, 1.0, 0.6)])
    return h


def land_outcrop_long(f, p):
    """A second bare head of rock, long and low, with one stone standing on it."""
    h = f.blob(0.0, 0.0, 8.8, 5.6, -30.0, 1.5, seed=72) * f.window(1.5)
    _stones_on(p, 5113, [(-4.0, 2.0, 3.0, 1.5), (0.4, -0.4, 3.4, 4.4), (3.8, -2.6, 2.8, 1.4), (5.6, -0.6, 1.6, 0.8), (-6.0, 3.8, 1.4, 0.7),
                         (-1.6, 3.0, 1.2, 0.6)])
    return h


def land_knoll(f, p):
    """A rise the settlers called by some name of their own: a post on top, seen against the sky."""
    h = f.blob(0.0, 0.0, 14.0, 12.4, 30.0, 4.2, warp=0.14, seed=81) * f.window(3.0)
    bent(p.aerial, [(0.0, 3.8, 0.0), (0.3, 6.8, 0.2), (0.75, 9.4, 0.35)], [0.24, 0.18, 0.11], DARKWOOD, 0.45, 6)
    beam(p.aerial, (-0.3, 8.0, 0.25), (1.4, 8.2, 0.3), 0.09, DARKWOOD)
    bf.cloth(p.aerial, -0.25, 7.98, 0.25, 0.5, 8.05, 0.28, 1.4, RED, 0.55, 1.0)
    bf.cloth(p.aerial, 0.9, 8.12, 0.3, 1.35, 8.18, 0.3, 0.9, LINEN, 0.6, 1.0)
    solid(p, 0.2, 0.1, 0.5, 0.5, 3.6, 5.6, DARKWOOD, 0.4)
    _stones_on(p, 5114, [(1.4, 1.0, 1.0, 0.6), (-1.1, -1.2, 0.9, 0.5), (-7.0, 4.0, 1.8, 1.0), (6.0, -5.0, 1.4, 0.8), (4.0, 7.0, 0.9, 0.5)])
    return h


def land_drift(f, p):
    """The dust the wind has heaped in the lee of something no longer there."""
    long = f.blob(0.0, -0.6, 9.2, 3.8, -8.0, 1.25, warp=0.16, seed=91)
    lee = f.blob(1.5, 0.9, 7.0, 2.6, -8.0, 0.35, seed=92)
    for k, x in enumerate((-4.4, -2.9, -1.4, 0.1)):
        beam(p.decor, (x, 0.4, -1.0 + 0.05 * k), (x + 0.15, 1.7 - 0.2 * k, -1.2), 0.06, DARKWOOD, 0.45)
    beam(p.decor, (-4.4, 1.35, -1.05), (-1.4, 1.05, -1.0), 0.045, WOOD, 0.5)
    return (long + lee) * f.window(1.0)


def land_blowout(f, p):
    """Where the wind took the soil away down to the old roots."""
    lip = f.blob(2.6, 1.0, 6.4, 7.2, 0.0, 0.55, seed=101)
    hollow = f.blob(-1.2, -0.4, 7.0, 6.2, 20.0, 1.25, flat=0.3, warp=0.22, seed=102)
    rng = np.random.RandomState(5115)
    for k in range(4):
        x, z = rng.uniform(-4.0, 2.0), rng.uniform(-3.0, 3.0)
        for i in range(5):
            a = i * 1.3 + k
            bent(p.decor, [(x, -0.45, z), (x + 0.8 * math.cos(a), -0.75, z + 0.8 * math.sin(a)),
                           (x + 1.7 * math.cos(a + 0.4), -1.15, z + 1.7 * math.sin(a + 0.4))], [0.16, 0.09, 0.02], BARK, 0.5, 4)
        drum(p.decor, x, z, [(-1.1, 0.3), (-0.45, 0.26)], BARK, 7, 0.45)
    _stones_on(p, 5116, [(-5.6, 2.8, 0.9, 0.5), (3.0, -4.6, 1.0, 0.6)])
    return (lip - hollow) * f.window(1.5)


def land_barrow(f, p):
    """A long mound older than the fields, a stone of the ancients at its head."""
    h = f.blob(0.0, 0.6, 6.4, 9.0, 0.0, 2.2, seed=111) * f.window(1.5)
    scene_blocks.LIGHTER = 1.3
    scene_blocks.stele(p, 0.0, -6.6, 2.2, 1.0, 4.4, (0.1, 0.5), 0.1, 0.8, 5117)
    _stones_on(p, 5118, [(-4.0, 3.0, 1.1, 0.6), (4.2, 1.0, 0.9, 0.5), (-3.4, -4.0, 1.0, 0.6), (2.0, 7.2, 1.2, 0.7)])
    return h


def land_steps(f, p):
    """A bank the settlers faced with stone to hold a level bed above it."""
    rise = lb.smoothstep((f.Z + 1.0) / -2.8)
    h = 0.95 * rise * lb.smoothstep((8.4 - np.abs(f.X)) / 3.4) * lb.smoothstep((f.Z + 9.2) / 3.4)
    rng = np.random.RandomState(5119)
    for k in range(16):
        stacked(p, -6.0 + k * 0.8, -1.75, rng.uniform(0.85, 1.15), True, rng)  # on a row of the grid's cells
    for k in range(7):
        x = -5.4 + k * 1.8
        solid(p, x, -4.6, 0.16, 0.16, 0.85, 1.85, DARKWOOD, 0.45, collide=False)
    beam(p.decor, (-5.4, 1.65, -4.6), (5.4, 1.6, -4.6), 0.045, WOOD, 0.5)
    bf.tool(p.decor, 3.0, -3.4, "rake", (0.1, -0.3), 0.95)
    drum(p.decor, -2.6, 0.2, [(0.0, 0.3), (0.34, 0.38)], STRAW, 9, 0.45)
    return h * f.window(0.8)


# ---------------------------------------------------------------------------------------------------------
# The catalogue
# ---------------------------------------------------------------------------------------------------------

def catalogue():
    def piece(pid, size, tags, fn, *args, weight=1.0):
        lb.add("bf_" + pid, size, weight, tags, bf.flat(fn, *args))

    piece("windbreak_1x1_a", (1, 1), ["bf_windbreak"], windbreak, 4701)
    piece("windbreak_1x1_b", (1, 1), ["bf_windbreak"], windbreak, 4702)

    def land(pid, size, tags, fn):
        def build(f, p):
            h = fn(f, p)
            bf.deepen(p)
            return h

        lb.add("bf_" + pid, size, 1.0, tags, build)

    piece("elevator_3x3", (3, 3), ["bf_elevator"], elevator, 4101)
    piece("ancients_5x5", (5, 5), ["bf_ancients"], ancients, 4102)
    piece("harvester_3x3", (3, 3), ["bf_harvester"], harvester, 4103)
    piece("great_tree_3x3", (3, 3), ["bf_great_tree"], great_tree, 4104)
    piece("water_tower_2x2", (2, 2), ["bf_water_tower"], water_tower, 4105)
    piece("floor_3x3", (3, 3), ["bf_floor"], threshing_floor, 4106)

    for pid, size, fn, seed in (("hearth_1x1", 1, hearth, 4201), ("awning_1x1", 1, awning, 4202), ("halfload_1x1", 1, halfload, 4203),
                                ("marks_1x1", 1, marks, 4204), ("ricks_1x1", 1, ricks, 4206), ("drying_1x1", 1, drying, 4207),
                                ("hives_1x1", 1, hives, 4208), ("oven_1x1", 1, oven, 4209), ("drill_1x1", 1, drill, 4210),
                                ("trough_1x1", 1, trough, 4211), ("stores_1x1", 1, stores, 4212), ("chairs_1x1", 1, chairs, 4213),
                                ("half_wall_1x1", 1, half_wall, 4214)):
        piece(pid, (size, size), ["bf_scene"], fn, seed)
    land("seedbed_2x2", (2, 2), ["bf_scene"], seedbed)

    piece("pole_1x1", (1, 1), ["bf_pole"], pole, 4301, weight=2.0)
    piece("pole_leaning_1x1", (1, 1), ["bf_pole"], pole_leaning, 4302)
    piece("pole_down_1x1", (1, 1), ["bf_pole_down"], pole_down, 4303)
    piece("fence_stone_1x1", (1, 1), ["bf_fence_stone"], fence_stone, 4304)
    piece("fence_wattle_1x1", (1, 1), ["bf_fence_wattle"], fence_wattle, 4305)

    land("heap_1x1", (1, 1), ["bf_heap"], land_heap)
    land("heaps_2x2", (2, 2), ["bf_land"], land_heaps)
    land("cairn_2x2", (2, 2), ["bf_land"], land_cairn)
    land("ridge_3x1", (3, 1), ["bf_outcrop"], land_ridge)
    land("outcrop_2x2", (2, 2), ["bf_outcrop"], land_outcrop)
    land("crag_2x2", (2, 2), ["bf_outcrop"], land_outcrop_long)
    land("balk_2x1", (2, 1), ["bf_land"], land_balk)
    land("claypit_2x2", (2, 2), ["bf_land"], land_claypit)
    land("reservoir_3x3", (3, 3), ["bf_land"], land_reservoir)
    land("gullyhead_2x2", (2, 2), ["bf_land"], land_gullyhead)
    land("knoll_3x3", (3, 3), ["bf_land"], land_knoll)
    land("drift_2x1", (2, 1), ["bf_land"], land_drift)
    land("blowout_2x2", (2, 2), ["bf_land"], land_blowout)
    land("barrow_2x2", (2, 2), ["bf_land"], land_barrow)
    land("steps_2x2", (2, 2), ["bf_land"], land_steps)
