"""The landmarks of the last city (city_blocks.py): one of each in a city, each its own silhouette over the roofs, so
that a player always knows where they stand. A bell tower, a stepped temple, a granary whose dome has fallen in on one
side, a long stair up to a gate, and an aqueduct that crosses a part of the city.

The builders take `kit`: the module of city_blocks.py itself (its windows, lamps and masses).
"""

import math

import numpy as np

import city_life as life
import level_blocks as lb


def arch(m, x0, x1, z, spring, rise, thick, depth, mat="native_stone", steps=8, tint=0.95):
    """A round arch between x0 and x1: the ring of stones from `spring` up, `rise` high in the middle."""
    mid, half = (x0 + x1) / 2, (x1 - x0) / 2
    pts = []
    for k in range(steps + 1):
        t = math.pi - k * math.pi / steps
        pts.append((mid + half * math.cos(t), spring + rise * math.sin(t)))
    for (ax, ay), (bx, by) in zip(pts, pts[1:]):
        ids = [m.vert((x, y, z + s * depth / 2)) for x, y in ((ax, ay), (bx, by), (bx, by + thick), (ax, ay + thick))
               for s in (-1, 1)]
        centre = ((ax + bx) / 2, (ay + by) / 2 + thick / 2, z)
        for a, b in ((0, 2), (2, 4), (4, 6), (6, 0)):
            m.quad(ids[a], ids[b], ids[b + 1], ids[a + 1], mat, tint, centre)
        for s in (0, 1):
            m.quad(ids[s], ids[2 + s], ids[4 + s], ids[6 + s], mat, tint * 1.08, centre)


def belfry(kit, seed):
    """The bell tower: the tallest thing in the city, its bell still hanging, lamps in the belfry."""
    def make(p):
        p.solid_box(0.0, 0.0, 13.0, 13.0, -0.05, 1.3, "native_stone", bevel=0.2)
        for side in (0, 2):
            dx, dz = kit.SIDES[side]
            lb.stairs(p, dx * 6.5, dz * 6.5, (dx, dz), 2, 0.9, 5.0)
        p.solid_box(0.0, 0.0, 8.4, 8.4, 1.25, 20.0, "native_stone", bevel=0.2)
        p.solid_box(0.0, 0.0, 9.4, 9.4, 19.9, 21.0, "native_stone", bevel=0.2)
        p.solid_box(0.0, 0.0, 6.6, 6.6, 20.9, 39.0, "native_stone", bevel=0.18)
        p.solid_box(0.0, 0.0, 8.6, 8.6, 38.9, 40.2, "native_stone", bevel=0.2)
        m = p.aerial
        lift = 10.0  # everything from the belfry up
        for dx in (-3.0, 3.0):  # the four piers of the belfry
            for dz in (-3.0, 3.0):
                lb.sq_frustum(m, dx, dz, 30.0 + lift, 38.5 + lift, 0.95, 0.8, "native_stone")
        for side in (0, 1, 2, 3):  # and an arch between each two of them
            sx, sz = kit.SIDES[side]
            ring = lb.Mesh()
            arch(ring, -2.2, 2.2, 0.0, 36.0 + lift, 1.6, 0.9, 1.0)
            turn = (0.0, math.pi / 2, math.pi, -math.pi / 2)[side]
            base = len(m.v)
            for (x, y, z), col in zip(ring.v, ring.col):
                rx, rz = life.turned(x, z, turn)
                m.vert((rx + sx * 3.0, y, rz + sz * 3.0), col)
            for face, mat, tint in zip(ring.f, ring.mat, ring.tint):
                m.tri(*[base + i for i in face], mat, tint)
        lb.sq_frustum(m, 0, 0, 38.4 + lift, 40.0 + lift, 4.7, 4.7, "native_stone", bottom=True)
        lb.sq_frustum(m, 0, 0, 39.9 + lift, 52.0 + lift, 4.0, 0.25, "native_stone", tint=0.8)
        for x, z in ((-4.2, -4.2), (4.2, -4.2), (-4.2, 4.2), (4.2, 4.2)):
            lb.sweep(m, [(x, 40.0 + lift, z), (x * 1.12, 42.6 + lift, z * 1.12), (x * 0.92, 45.0 + lift, z * 0.92)], [0.34, 0.2, 0.05], 5,
                     "native_stone", tint=0.85)
        lb.sweep(m, [(-3.0, 36.4 + lift, 0.0), (3.0, 36.4 + lift, 0.0)], [0.28, 0.28], 6, "native_metal")
        lb.frustum(m, 0, 0, 32.2 + lift, 33.1 + lift, 1.75, 1.5, 10, "native_metal", tint=1.25, bottom=True)
        lb.frustum(m, 0, 0, 33.1 + lift, 35.6 + lift, 1.5, 0.75, 10, "native_metal", tint=1.25, bottom=True)
        lb.frustum(m, 0, 0, 35.6 + lift, 36.2 + lift, 0.75, 0.3, 10, "native_metal", tint=1.25, bottom=True)
        for k, (x, z) in enumerate(((-2.0, 0.0), (2.0, 0.0), (0.0, -2.0), (0.0, 2.0))):
            kit.lantern_glass(p, x, z, 30.6 + lift, 0.34, 0.6, 0.02 + 0.03 * k)
        for side in range(4):
            for k, y in enumerate((4.0, 12.5, 25.0, 33.0)):
                half = 4.2 if y < 20 else 3.3
                kit.window(p, 0.0, 0.0, half, half, side, (-1.2, 1.2)[(side + k) % 2], y, 0.1, 0.55, 1.5,
                           late=0.05 if k == 3 else None)
        kit.door(p, 0.0, 0.0, 4.2, 4.2, 0, 0.0, 0.08, base=1.3)
        kit.door(p, 0.0, 0.0, 4.2, 4.2, 2, 0.0, 0.08, base=1.3)
        for x, z in ((-11.0, -11.0), (11.0, 11.0)):
            kit.lamp_post(p, x, z, at=0.08)
        for x, z, k in ((-8.0, 3.0, 0), (8.2, -4.0, 1)):
            life.bench(p.decor, x, z, 0.0, math.pi / 2, set_table=k == 0)
        p.lookouts.append((5.6, 0.0, 1.3))
    return kit.built(make)


def temple(kit, seed):
    """The stepped temple: five tiers, each smaller than the last, and a great fire bowl burning on the top."""
    def make(p):
        tiers = ((22.0, 0.0, 3.0), (17.6, 2.9, 9.0), (13.4, 8.9, 15.0), (9.4, 14.9, 20.5), (5.8, 20.4, 25.5))
        for side_len, y0, y1 in tiers:
            p.solid_box(0.0, 0.0, side_len, side_len, y0 - 0.05, y1, "native_stone", bevel=0.24)
        m = p.aerial
        # a stair up the front of the first tier, and a carved one (not to be climbed) up those above
        for side in (0, 2):
            dx, dz = kit.SIDES[side]
            lb.stairs(p, dx * 11.0, dz * 11.0, (dx, dz), 5, 0.7, 6.0)
        for side_len, y0, y1 in tiers[1:4]:
            face = side_len / 2
            for dz in (-1, 1):
                for k in range(8):
                    y = y0 + 0.1 + k * (y1 - y0 - 0.1) / 8.0
                    life.block(m, 0.0, y, dz * (face + 0.62 - k * 0.08), 3.6, (y1 - y0) / 8.0 + 0.02, 0.34, 0,
                               mat="native_stone", col=(1.0, 1.0, 1.0), tint=1.15)
        # a pale lip round each tier, so that the steps are read from far
        for side_len, y0, y1 in tiers:
            half = side_len / 2
            for x, z, sx, sz in ((0.0, -half, side_len + 0.5, 0.35), (0.0, half, side_len + 0.5, 0.35),
                                 (-half, 0.0, 0.35, side_len), (half, 0.0, 0.35, side_len)):
                life.block(m, x, y1 - 0.55, z, sx, 0.55, sz, 0, mat="native_stone", col=(1.0, 1.0, 1.0), tint=1.35)
        # a door to the inside on the second tier, and slits of light above
        for side in (0, 2):
            kit.door(p, 0.0, 0.0, 8.8, 8.8, side, 0.0, 0.13, base=3.0)
            for u, y in ((-3.6, 5.6), (3.6, 5.6), (-2.4, 11.4), (2.4, 11.4), (0.0, 17.2)):
                half = 8.8 if y < 9 else (6.7 if y < 15 else 4.7)
                kit.window(p, 0.0, 0.0, half, half, side, u, y, 0.13, 0.4, 1.3)
        for x, z, sx in ((-2.2, -2.2, 0), (2.2, -2.2, 0), (-2.2, 2.2, 0), (2.2, 2.2, 0)):
            lb.sweep(m, [(x, 25.4, z), (x * 1.3, 28.0, z * 1.3), (x * 1.05, 30.8, z * 1.05)], [0.42, 0.26, 0.06], 5,
                     "native_stone", tint=1.1)
        lb.frustum(m, 0, 0, 25.4, 26.2, 0.9, 0.7, 8, "native_metal", tint=1.3, bottom=True)
        lb.frustum(m, 0, 0, 26.2, 27.4, 0.8, 2.3, 10, "native_metal", tint=1.3, bottom=True)
        kit.lantern_glass(p, 0.0, 0.0, 27.5, 1.35, 2.2, 0.0)  # the fire on the top
        for k, (x, z) in enumerate(((-7.6, -7.6), (7.6, -7.6), (-7.6, 7.6), (7.6, 7.6))):
            p.solid_box(x, z, 0.9, 0.9, 8.95, 10.2, "native_stone", bevel=0.1)
            kit.lantern_glass(p, x, z, 10.35, 0.42, 0.7, 0.03 + 0.02 * k, floor=9.0, pool=3.0)
        for x in (-10.0, 10.0):
            for k, z in enumerate((-6.0, -2.0, 2.0, 6.0)):
                life.jug(p.decor, x, z, 3.0, 1.0 if k % 2 == 0 else 0.7, life.PALE)
        for k in range(3):
            life.basket(p.decor, -3.6 + k * 0.75, -9.9 - 0.1 * k, 3.0, 0.3, (life.RED, life.YELLOW, life.LEAF)[k])
        p.lookouts.append((0.0, -9.8, 3.0))
    return kit.built(make)


def granary(kit, seed):
    """The granary: a round store under a great dome that has fallen in on one side, the grain run out."""
    def make(p):
        # an eight-sided drum of boxes
        p.solid_box(0.0, 0.0, 19.0, 9.0, -0.05, 14.0, "native_stone", bevel=0.3)
        p.solid_box(0.0, 0.0, 9.0, 19.0, -0.05, 14.0, "native_stone", bevel=0.3)
        p.solid_box(0.0, 0.0, 14.6, 14.6, -0.05, 14.3, "native_stone", bevel=0.3)
        m = p.aerial
        for x, z, sx, sz in ((0.0, -9.7, 9.8, 0.5), (0.0, 9.7, 9.8, 0.5), (-9.7, 0.0, 0.5, 9.8), (9.7, 0.0, 0.5, 9.8)):
            life.block(m, x, 13.3, z, sx, 0.9, sz, 0, mat="native_stone", col=(1.0, 1.0, 1.0), tint=1.25)
        # the dome: rings of stone, a bite out of it that faces -z, its ribs standing where the shell is gone
        sides, rows, base, radius, height = 20, 8, 14.2, 8.9, 17.0
        def point(i, j, shrink=1.0):
            a = 2 * math.pi * i / sides
            t = j / rows * math.pi / 2 * 0.94
            r = radius * math.cos(t) * shrink
            return (r * math.sin(a), base + height * math.sin(t) * shrink, -r * math.cos(a))

        rng = np.random.RandomState(seed)
        broken = {}
        for i in range(sides):
            off = min((i + 0.5) % sides, sides - (i + 0.5) % sides)
            broken[i] = rows - 1 if off > 4.0 else max(int(rng.randint(0, 3)) if off < 2.6 else int(rng.randint(2, 5)), 0)
        for i in range(sides):
            whole = rows if broken[i] >= rows - 1 else broken[i]
            for j in range(whole):
                for shrink, mat, tint, out in ((1.0, "native_stone", 1.0 if (i + j) % 2 else 0.86, True),
                                               (0.93, "native_stone", 0.4, False)):
                    ids = [m.vert(point(a, b, shrink)) for a, b in ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))]
                    centre = (0.0, base, 0.0) if out else tuple(2 * v - c for v, c in zip(point(i + 0.5, j + 0.5), (0.0, base, 0.0)))
                    m.quad(*ids, mat, tint, centre)
        for i in range(0, sides, 2):
            lb.sweep(m, [point(i, j, 1.015) for j in range(rows + 1)], [0.24] * (rows + 1), 4, "native_stone", tint=1.3)
        lb.frustum(m, 0, 0, base + height * 0.99, base + height + 2.4, 1.7, 1.1, 8, "native_stone", tint=1.2, bottom=True)
        lb.frustum(m, 0, 0, base + height + 2.4, base + height + 5.6, 0.7, 0.1, 6, "native_metal", bottom=True)
        for side in (1, 2, 3):
            dx, dz = kit.SIDES[side]
            for u in (-2.6, 2.6):
                kit.window(p, 0.0, 0.0, 9.5, 9.5, side, u, 5.2, 0.13, 0.5, 0.9)
                kit.window(p, 0.0, 0.0, 9.5, 9.5, side, u * 0.5, 10.4, 0.13, 0.45, 0.8)
        kit.door(p, 0.0, 0.0, 9.5, 9.5, 2, 0.0, 0.13)
        kit.lantern_glass(p, 0.0, 0.0, 14.6, 0.6, 1.1, 0.1)  # seen through the broken side
        # the grain that ran out, and what they were loading it into
        for x, z, r, h in ((-1.0, -11.0, 2.3, 0.75), (1.4, -10.4, 1.5, 0.55), (-3.0, -10.2, 1.1, 0.4)):
            life.turn_shape(p.decor, x, z, [(0.0, r), (h * 0.55, r * 0.62), (h, r * 0.12)], life.YELLOW, 11, 0.4)
        for x, z, s in ((3.4, -11.2, 1.2), (4.2, -10.5, 1.0), (3.7, -12.1, 0.9), (-5.0, -10.7, 1.1), (5.4, -11.4, 1.0)):
            life.sack(p.decor, x, z, 0.0, s)
        life.handcart(p.decor, -6.4, -12.3, 0.0, 0.3, "sacks")
        for x, z in ((-12.0, -12.0), (12.0, -12.0)):
            kit.lamp_post(p, x, z, at=0.12)
        p.lookouts.append((12.5, 0.0, 0.0))
    return kit.built(make)


def gate_stair(kit, seed):
    """A long stair up to a terrace, and on it a gate of two great pylons: the way up to where their elders sat."""
    def make(p):
        top = 7.2
        n = int(math.ceil(top / lb.MAX_STEP)) - 1
        tread = 0.62
        head = -13.4 + n * tread
        for i in range(1, n + 1):
            p.solid_box(0.0, -13.4 + (i - 0.5) * tread, 9.0, tread, -0.05, lb.MAX_STEP * i, "native_stone", bevel=0.05)
        p.solid_box(0.0, (head + 12.0) / 2, 19.0, 12.0 - head, -0.05, top, "native_stone", bevel=0.14)
        for side in (-1, 1):
            for k, (z, h) in enumerate(((-11.6, 2.4), (-8.6, 4.8), (-5.6, 7.2))):
                p.solid_box(side * 5.6, z, 2.0, 3.0, -0.05, h + 0.6, "native_stone", bevel=0.12)
                kit.lantern_glass(p, side * 5.6, z, h + 0.78, 0.26, 0.46, 0.1 + 0.09 * k, floor=None)
            x = side * 6.2
            p.solid_box(x, 4.0, 4.2, 4.2, top - 0.05, top + 14.0, "native_stone", bevel=0.2)
            p.solid_box(x, 4.0, 3.2, 3.2, top + 13.9, top + 25.0, "native_stone", bevel=0.18)
            m = p.aerial
            lb.sq_frustum(m, x, 4.0, top + 24.9, top + 26.0, 2.1, 2.1, "native_stone", tint=1.2, bottom=True)
            lb.sq_frustum(m, x, 4.0, top + 25.9, top + 33.0, 1.4, 0.15, "native_stone", tint=0.85)
            for y, late in ((top + 5.0, None), (top + 17.0, None), (top + 22.0, 0.06)):
                half = 2.1 if y < top + 14 else 1.6
                kit.window(p, x, 4.0, half, half, 0, 0.0, y, 0.08, 0.6, 1.3, late=late)
                kit.window(p, x, 4.0, half, half, 2, 0.0, y, 0.08, 0.6, 1.3, late=late)
        m = p.aerial
        life.block(m, 0.0, top + 19.0, 4.0, 9.4, 1.8, 2.6, 0, mat="native_stone", col=(1.0, 1.0, 1.0), tint=1.2)
        life.block(m, 0.0, top + 20.8, 4.0, 7.6, 0.9, 2.0, 0, mat="native_stone", col=(1.0, 1.0, 1.0), tint=0.9)
        for x in (-2.4, 0.0, 2.4):
            lb.cable(m, (x, top + 19.0, 4.0), (x, top + 15.6, 4.0), 0.0, 0.05, 3)
            kit.lantern_glass(p, x, 4.0, top + 15.0, 0.34, 0.6, 0.04)
        for u in (-6.0, 6.0):
            kit.window(p, 0.0, (head + 12.0) / 2, 9.5, (12.0 - head) / 2, 2, u, 2.0, 0.06, 0.5, 1.1)
        for k, (x, z) in enumerate(((-3.4, 1.0), (3.4, 1.0), (-3.0, 8.0))):
            life.bench(p.decor, x, z, top, math.pi / 2 if k < 2 else 0.0, set_table=k == 2)
        for k, x in enumerate((-3.9, -3.3, 3.6, 4.1)):
            life.jug(p.decor, x, head + 0.5 + 0.2 * (k % 2), top, 1.0 - 0.2 * (k % 2), life.PALE)
        life.washing_line(p.decor, (-4.0, top + 3.4, 9.5), (4.0, top + 3.4, 9.5), np.random.RandomState(seed), low=top + 1.9)
        for x in (-4.0, 4.0):
            life.post(p.decor, x, 9.5, 3.5, base=top)
        p.lookouts.append((0.0, head + 1.0, top))
    return kit.built(make)


def aqueduct(kit, seed, broken=False):
    """A span of the aqueduct, along x: a pier at its -x end and an arch to the next one. A street passes under it."""
    def make(p):
        p.solid_box(-4.3, 0.0, 1.4, 2.4, -0.05, 9.0, "native_stone", bevel=0.14)
        p.solid_box(-4.3, 0.0, 1.4, 2.9, -0.05, 1.2, "native_stone", bevel=0.14)
        m = p.aerial
        if not broken:
            arch(m, -3.7, 5.1, 0.0, 8.0, 2.6, 0.9, 1.9)
            kit.roof_slab(p, 0.0, 11.9, 0.0, 10.0, 0.7, 2.3, bevel=0.1)
            for z in (-0.95, 0.95):
                life.block(m, 0.0, 12.2, z, 10.0, 0.8, 0.4, 0, mat="native_stone", col=(1.0, 1.0, 1.0), tint=1.2)
            life.block(m, 0.0, 10.4, 0.0, 1.6, 1.2, 1.9, 0, mat="native_stone", col=(1.0, 1.0, 1.0), tint=0.8)
        else:
            arch(m, -3.7, 5.1, 0.0, 8.0, 2.6, 0.9, 1.9, steps=8)
            kit.roof_slab(p, -3.0, 11.9, 0.0, 4.0, 0.7, 2.3, bevel=0.1)
            rng = np.random.RandomState(seed)
            for k in range(7):
                x, z = float(rng.uniform(-2.0, 4.0)), float(rng.uniform(-2.4, 2.4))
                s = float(rng.uniform(0.3, 0.75))
                life.block(p.decor, x, 0.0, z, s * 1.4, s * 0.6, s, 0, mat="native_stone", col=(1.0, 1.0, 1.0), rot=k * 0.9)
        kit.window(p, -4.3, 0.0, 0.7, 1.2, 0, 0.0, 3.0, 0.1, 0.34, 0.6, late=0.18, frame=True)
    return kit.built(make)
