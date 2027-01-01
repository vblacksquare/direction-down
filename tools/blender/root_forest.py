"""The forest of the Great Roots beyond its first pieces: the shapes of its land, its trees of several ages, the
composed scenes of the ancients and of the wood, the giants that stand once in a world and the far scenery.

Not run by itself: root_blocks.py takes the catalogue from here and builds it with level_blocks.py. The plan of the
planet (mods/core/roots_plan.gd) sets the pieces down by their tags: gr_land (shapes of land, with heights), gr_tree
and gr_dead (grown in groves), gr_scene (composed, by the ways), gr_giant_* (each once), and the older gr_big, gr_mid,
gr_deco, gr_hero and gr_far of root_blocks.py.

The trees are made of the tree kit (tree_kit.py). "crown" (a mass of leaves, smooth) is left to the far scenery,
"deadwood" names bleached wood to root_blocks.knotted.
"""

import math

import numpy as np

import level_blocks as lb
import tree_kit as tk
from root_blocks import HEART, box, burl_ball, fern, flat, hollow_wall, knotted, mossy_rock, mushroom, surface_roots


# ---------------------------------------------------------------------------------------------------------
# Crowns
# ---------------------------------------------------------------------------------------------------------

def _ico2():
    """The corners and faces of an icosahedron split once: 42 and 80."""
    t = (1 + 5 ** 0.5) / 2
    pts = [(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t),
           (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1)]
    pts = [np.array(p, float) / math.sqrt(1 + t * t) for p in pts]
    faces = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2),
             (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11),
             (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    mid = {}
    out = []

    def middle(a, b):
        key = (min(a, b), max(a, b))
        if key not in mid:
            p = pts[a] + pts[b]
            pts.append(p / np.linalg.norm(p))
            mid[key] = len(pts) - 1
        return mid[key]

    for a, b, c in faces:
        ab, bc, ca = middle(a, b), middle(b, c), middle(c, a)
        out += [(a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca)]
    return pts, out


ICO_PTS, ICO_FACES = _ico2()


def lump(m, centre, radius, seed, tone=1.0, squash=0.72):
    """One mass of a crown: a ball beaten out of shape, flatter below."""
    rng = np.random.RandomState(seed)
    c = np.array(centre, float)
    ids = []
    for q in ICO_PTS:
        k = radius * (1.0 + 0.34 * rng.uniform(-1, 1))
        y = q[1] * squash * (1.0 if q[1] > 0 else 0.62)
        ids.append(m.vert(c + np.array([q[0] * k, y * k, q[2] * k]), (tone, tone, tone)))
    for a, b, d in ICO_FACES:
        m.tri(ids[a], ids[b], ids[d], "crown", 1.0, tuple(c))


def crown(p, masses, seed, leaves=1.0, leaf=None, moss=0.25):
    """A crown of pads of leaves [(x, y, z, radius)], darker low down; `leaf` makes the leaves small, `moss` is the
    share of pads that trail a beard."""
    tk.crown(p.aerial, masses, seed, cards=min(leaves, 1.4), moss=moss, size=1.0)


def limb(m, a, b, r0, r1, seed, rise=0.18, mat="bark", col=(1.0, 1.0, 1.0)):
    """A bough from `a` to `b`, arched up on the way, thick where it joins."""
    tk.bough(m, a, b, r0, r1, seed, rise, mat=tk.DEAD if mat == "deadwood" else tk.BARK)


# ---------------------------------------------------------------------------------------------------------
# Trees: young, grown, old and dead
# ---------------------------------------------------------------------------------------------------------

def young_tree(seed, height, lean, crowns=3):
    """A thin crooked stem, or a few wound together, with a light head."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for k in range(3):
            x, z = (0.0, 0.0) if k == 0 else (rng.uniform(-2.8, 2.8), rng.uniform(-2.8, 2.8))
            h = height * (1.0 if k == 0 else rng.uniform(0.5, 0.75))
            dx, dz = rng.uniform(-1, 1) * lean, rng.uniform(-1, 1) * lean
            top = (x + dx, h, z + dz)
            box(p, x, z, 0.55, 0.55, -0.1, 2.6)
            masses = []
            for c in range(crowns):
                masses.append((top[0] + rng.uniform(-1.2, 1.2), h - c * 1.1 + rng.uniform(-0.3, 0.3),
                               top[2] + rng.uniform(-1.2, 1.2), rng.uniform(1.0, 1.55) * h / height + 0.2))
            girth = 0.56 * h / height
            side = np.array((math.cos(seed + k * 2.0), 0.0, math.sin(seed + k * 2.0)))
            fork = np.array((x + dx * 0.4, h * 0.56, z + dz * 0.4)) + side * 0.3
            if k == 0:
                def axis(y):
                    t = min(y / h, 1.0)
                    return (x + dx * t * t + side[0] * 0.3 * math.sin(t * 5.6),
                            z + dz * t * t + side[2] * 0.3 * math.sin(t * 5.6))

                tk.braid(p.solid, seed, girth * 0.95, h * 0.5, 3, axis, 2.6, foot=1.75, sides=7, root_top=0.35,
                         outs=[((mx, my - r * 0.2, mz), 0.05) for mx, my, mz, r in masses], crest=0.08)
            else:
                # Crooked: it leans out, turns back and reaches up again.
                pts = [(x, -0.3, z), tuple(np.array((x + dx * 0.1, h * 0.28, z + dz * 0.1)) - side * 0.25), tuple(fork),
                       tuple(np.array((x + dx * 0.75, h * 0.8, z + dz * 0.75)) - side * 0.2), top]
                tk.tube(p.solid, pts, [girth * 1.25, girth * 0.82, girth * 0.62, girth * 0.4, 0.05], seed + k, 8,
                        tk.BARK, 0.24, 3, twist=1.5, cap0=None)
                for c, (mx, my, mz, r) in enumerate(masses[1:]):
                    tk.bough(p.solid, fork + (0.0, 0.4 * c, 0.0), (mx, my - r * 0.2, mz), girth * 0.4, 0.03,
                             seed + k * 5 + c, 0.12, points=4, sides=6)
                tk.roots(p.solid, x, z, girth * 0.8, 3, 1.0, girth * 0.42, seed + k * 3, fork=False)
            for c, (mx, my, mz, r) in enumerate(masses):
                tk.pad(p.aerial, (mx, my, mz), r * 1.3, r * 0.74, seed + 40 + k * 9 + c * 7, 0.78 + 0.08 * (c == 0),
                       cards=int(13 + r * 6), size=r * 0.92)
            if k == 0:
                mx, my, mz, r = masses[-1]
                tk.hang(p.aerial, (mx + r * 0.5, my - r * 0.4, mz), min(r * 1.4, my - 3.0), r * 0.6, seed + 66)
        for k in range(4):
            fern(p.decor, rng.uniform(-3.8, 3.8), rng.uniform(-3.8, 3.8), 0.95, 7, seed + 70 + k)
        return flat(f)
    return build


def grown_tree(seed, height, radius, spread, masses_per_limb, limbs, flare=1.0, lean=(0.0, 0.0)):
    """A tree of middle age: strands that grip the ground, wind up one trunk and part into the boughs of a broad
    head."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        lx, lz = lean[0] * height, lean[1] * height

        def at(t):
            return (lx * t * t, height * t, lz * t * t)

        def axis(y):
            t = min(y / height, 1.0)
            return (lx * t * t, lz * t * t)

        box(p, 0, 0, radius * 2.0, radius * 2.0, -0.1, 4.0)
        start = rng.uniform(0, 6.28)
        heads = [(lx, height + 0.3, lz, spread * 0.3)]
        ends = []
        for k in range(limbs):
            t = 0.5 + 0.4 * k / max(limbs - 1, 1)
            a = start + k * 2.4
            end = (at(t)[0] + math.cos(a) * spread * rng.uniform(0.55, 0.8), height * rng.uniform(0.74, 0.96),
                   at(t)[2] + math.sin(a) * spread * rng.uniform(0.55, 0.8))
            ends.append(end)
            for c in range(masses_per_limb):
                heads.append((end[0] + rng.uniform(-1.6, 1.6), end[1] + rng.uniform(-0.6, 1.4),
                              end[2] + rng.uniform(-1.6, 1.6), spread * rng.uniform(0.2, 0.3)))
        tops = [(lx + spread * 0.18 * math.cos(start + 1.2), height - 0.4, lz + spread * 0.18 * math.sin(start + 1.2)),
                (lx - spread * 0.2 * math.cos(start + 0.4), height - 1.2, lz - spread * 0.2 * math.sin(start + 0.4))]
        outs = [(end, radius * 0.14) for end in ends] + [(q, radius * 0.1) for q in tops[:max(5 - limbs, 1)]]
        tk.braid(p.solid, seed, radius * 1.02, height * 0.4, len(outs), axis, 2.5, outs=outs, foot=1.45 * flare,
                 sides=8, crest=0.12)
        # Boughs end in the leaves: one more from each limb's end to every pad beside it.
        for n, (mx, my, mz, r) in enumerate(heads[1:]):
            end = np.array(ends[n // masses_per_limb])
            mass = np.array((mx, my - r * 0.25, mz))
            if np.linalg.norm(mass - end) > 0.8:
                tk.bough(p.solid, end + (end - mass) * 0.25, mass, radius * 0.15, 0.04, seed + 40 + n, 0.14, points=4,
                         sides=5, collar=1.2)
        surface_roots(p, 0.0, 0.0, radius * 1.1, 7, spread * 0.55, radius * 0.41, seed + 1)
        tk.crown(p.aerial, heads, seed + 60, moss=0.65)
        for k in range(5):
            a = rng.uniform(0, 6.28)
            r = rng.uniform(radius * 2.2, spread * 0.9)
            fern(p.decor, r * math.cos(a), r * math.sin(a), 1.1, 8, seed + 80 + k)
        return flat(f)
    return build


def layered_tree(seed, height, radius):
    """Tall and narrow, twisted, its head in shelves one over another."""
    def build(f, p):
        rng = np.random.RandomState(seed)

        def axis(y):
            t = min(y / height, 1.0)
            return (0.55 * math.sin(t * 7.0) * t, 0.35 * math.sin(t * 5.0 + 1.0) * t)

        box(p, 0, 0, radius * 1.9, radius * 1.9, -0.1, 4.0)
        tk.braid(p.solid, seed, radius * 1.02, height * 0.52, 4, axis, 2.8, foot=1.6, sides=9)
        leader = []
        for t in (0.46, 0.64, 0.82, 1.0):
            x, z = axis(height * t)
            leader.append((x, height * t, z))
        tk.tube(p.solid, leader, [radius * 0.6, radius * 0.46, radius * 0.3, radius * 0.08], seed + 2, 9, tk.BARK, 0.22,
                4, twist=0.4, cap0=None)
        heads = []
        for k in range(5):
            t = 0.42 + 0.14 * k
            reach = (4.4 - 0.55 * k) * rng.uniform(0.85, 1.1)
            for c in range(3):
                a = k * 1.7 + c * 2.1 + rng.uniform(-0.3, 0.3)
                end = (math.cos(a) * reach * 0.66, height * t + 0.2, math.sin(a) * reach * 0.66)
                x, z = axis(height * t)
                tk.bough(p.solid, (x, height * t - 1.1, z), end, radius * 0.24, 0.05, seed + 10 + k * 3 + c, 0.1,
                         points=4, sides=6)
                heads.append((end[0], end[1] + 0.3, end[2], reach * 0.4))
        x, z = axis(height)
        heads.append((x, height + 0.3, z, 1.6))
        for n, (hx, hy, hz, r) in enumerate(heads):
            tk.pad(p.aerial, (hx, hy, hz), r * 1.35, r * 0.48, seed + 40 + n * 7, 0.76 + 0.26 * hy / height,
                   cards=int(8 + r * 5), core=n % 3 == 0 or r > 1.4)
            if n % 4 == 1:
                tk.hang(p.aerial, (hx * 1.15, hy - 0.4, hz * 1.15), rng.uniform(1.2, 2.4), 0.8, seed + 140 + n)
        surface_roots(p, 0.0, 0.0, radius, 6, 4.2 - radius, radius * 0.3, seed + 1)
        return flat(f)
    return build


def old_tree(seed, height, radius, stems):
    """An old one: a wide bole of wound strands that parts into several stems, a way under one of its roots."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        box(p, 0, 0, radius * 2.1, radius * 2.1, -0.1, 4.6)
        start = rng.uniform(0, 6.28)
        heads, ends = [], []
        for k in range(stems):
            a = start + 2 * math.pi * k / stems + rng.uniform(-0.3, 0.3)
            reach = rng.uniform(4.2, 6.4)
            top = (math.cos(a) * reach, height * rng.uniform(0.68, 1.0), math.sin(a) * reach)
            ends.append(top)
            for c in range(3):
                heads.append((top[0] + rng.uniform(-2, 2), top[1] + rng.uniform(-1.0, 1.8), top[2] + rng.uniform(-2, 2),
                              rng.uniform(1.9, 2.9)))
        outs = [(end, radius * 0.16) for end in ends]
        # Strands enough for a braid: the spare ones end low in broken spikes of pale wood.
        spare = max(6 - stems, 1)
        for k in range(spare):
            a = start + math.pi / stems + 2 * math.pi * k / spare
            outs.append(((math.cos(a) * radius * 1.5, height * 0.48, math.sin(a) * radius * 1.5), 0.08))
        tk.braid(p.solid, seed, radius * 1.0, 4.6, len(outs), None, 2.3, outs=outs, foot=1.5, sides=10, core=0.6,
                 crest=0.2)
        for n, (mx, my, mz, r) in enumerate(heads):
            end = np.array(ends[n // 3])
            mass = np.array((mx, my - r * 0.25, mz))
            if np.linalg.norm(mass - end) > 1.0:
                tk.bough(p.solid, end * 0.86 + np.array((0.0, height * 0.06, 0.0)), mass, radius * 0.13, 0.05,
                         seed + 40 + n, 0.14, points=4, sides=5, collar=1.25)
        tk.crown(p.aerial, heads, seed + 60, cards=0.9, moss=0.75)
        surface_roots(p, 0.0, 0.0, radius * 1.3, 11, 9.0 - radius * 1.3, radius * 0.34, seed + 1)
        # A root that lifts clear of the ground on one side.
        tk.tube(p.solid, [(radius * 0.6, 2.4, 0.0), (radius + 2.2, 3.0, 0.8), (radius + 4.2, 2.6, 1.6),
                          (radius + 5.6, -0.4, 2.2)],
                [radius * 0.42, radius * 0.27, radius * 0.24, radius * 0.3], seed + 2, 10, tk.BARK, 0.24, 4, twist=0.9,
                cap0=None)
        box(p, radius + 5.4, 2.2, 1.1, 1.1, -0.1, 1.2)
        for k in range(20):
            a = rng.uniform(0, 6.28)
            r = radius * rng.uniform(1.4, 2.6)
            mushroom(p.decor, r * math.cos(a), r * math.sin(a), rng.uniform(0.2, 0.8), rng.uniform(0.1, 0.3), seed + 90 + k)
        for k in range(6):
            a = rng.uniform(0, 6.28)
            fern(p.decor, 7.0 * math.cos(a), 7.0 * math.sin(a), 1.4, 9, seed + 130 + k)
        return flat(f)
    return build


def dead_tree(seed, height, radius, boughs, broken=False):
    """A dead one, its bark gone pale and split, its boughs bare claws, its top torn."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        lean = (rng.uniform(-0.12, 0.12) * height, rng.uniform(-0.12, 0.12) * height)

        def at(t):
            return (lean[0] * t * t, height * t, lean[1] * t * t)

        def axis(y):
            t = min(y / height, 1.0)
            return (lean[0] * t * t, lean[1] * t * t)

        box(p, 0, 0, radius * 1.9, radius * 1.9, -0.1, 4.0)
        tk.braid(p.solid, seed, radius * 0.98, height * 0.5, 4, axis, 2.3, tk.DEAD, foot=1.6, sides=10,
                 core=0.8, swell=(1.45, 1.15, 0.92))
        tk.tube(p.solid, [at(0.42), at(0.6), at(0.8), at(1.0)],
                [radius * 0.72, radius * 0.64, radius * 0.52, radius * (0.44 if broken else 0.3)], seed + 2, 11, tk.DEAD,
                0.3, 4, twist=0.25, cap0=None, cap1="broken")
        # A slab that still stands from the torn top, on one side.
        x, y, z = at(1.0)
        a = rng.uniform(0, 6.28)
        side = np.array((math.cos(a), 0.0, math.sin(a))) * radius * 0.34
        tk.tube(p.solid, [np.array(at(0.82)) + side, np.array((x, y, z)) + side,
                          np.array((x, y + height * (0.16 if broken else 0.2), z)) + side * 1.5],
                [radius * 0.24, radius * 0.17, 0.02], seed + 3, 6, tk.DEAD, 0.3, cap0=None)
        for k in range(boughs):
            t = 0.42 + 0.52 * k / max(boughs, 1)
            a = k * 2.4 + rng.uniform(-0.5, 0.5)
            x, y, z = at(t)
            reach = height * rng.uniform(0.18, 0.34)
            tip = (x + math.cos(a) * reach, y + reach * rng.uniform(0.2, 0.9), z + math.sin(a) * reach)
            elbow = ((x + tip[0]) / 2 + rng.uniform(-0.8, 0.8), (y + tip[1]) / 2 + rng.uniform(0.2, 1.2),
                     (z + tip[2]) / 2 + rng.uniform(-0.8, 0.8))
            thick = radius * 0.42 * (1.25 - t)
            m = p.aerial
            tk.tube(m, [(x, y - thick, z), elbow, tip], [thick * 1.5, thick * 0.72, 0.03], seed + 5 + k, 7, tk.DEAD,
                    0.2, twist=0.5, cap0=None, shade0=0.7)
            twig = (elbow[0] + rng.uniform(-2, 2), elbow[1] + rng.uniform(0.6, 2.6), elbow[2] + rng.uniform(-2, 2))
            bend = (np.array(elbow) + twig) / 2 + (0.0, -0.3, 0.0)
            tk.tube(m, [elbow, bend, twig], [thick * 0.42, thick * 0.25, 0.025], seed + 50 + k, 5, tk.DEAD, 0.12,
                    cap0=None)
            # The claw: fingers at the end of the bough.
            out = np.array(tip) - np.array(elbow)
            mid = np.array(elbow) + out * 0.6
            for n, turn in enumerate((-0.8, 0.9)):
                c, s = math.cos(turn), math.sin(turn)
                d = np.array((out[0] * c - out[2] * s, abs(out[1]) * 0.5 + 0.5 + 0.4 * n, out[0] * s + out[2] * c))
                tk.tube(m, [mid, mid + d * 0.3 + (0.0, -0.1, 0.0), mid + d * 0.55 + (0.0, 0.25, 0.0)],
                        [thick * 0.22, thick * 0.13, 0.015], seed + 70 + k * 2 + n, 4, tk.DEAD, 0.0, cap0=None)
            if k % 3 == 1:
                tk.hang(p.aerial, mid - (0.0, 0.15, 0.0), min(rng.uniform(1.0, 2.2), mid[1] - 2.5), 0.6, seed + 90 + k, 0.7)
        surface_roots(p, 0.0, 0.0, radius * 1.05, 6, 4.4 - radius * 1.05, radius * 0.28, seed + 1, tk.DEAD)
        for k in range(5):
            mossy_rock(p, rng.uniform(-3.2, 3.2), rng.choice((-1.0, 1.0)) * rng.uniform(2.4, 3.6), 0.9, 0.8, 0.45, seed + 80 + k)
        return flat(f)
    return build


def dead_fallen(seed):
    """A dead one come down: a bare trunk on the ground, its boughs broken under it."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        xs = np.linspace(-8.0, 8.0, 9)
        zs = [math.sin(x * 0.3) * 0.5 for x in xs]
        ys = [0.8 + 0.5 * max(0.0, x / 8.0) for x in xs]
        tk.tube(p.solid, list(zip(xs, ys, zs)), [0.98 - 0.056 * i for i in range(9)], seed, 12, tk.DEAD, 0.2, 5,
                twist=0.22, cap0="broken", cap1="broken")
        # Two strands of its grain, sprung from it.
        for k in range(2):
            pts = []
            for i in range(9):
                a = k * 3.0 + i * 0.55
                r = (0.98 - 0.056 * i) * 0.85
                pts.append((xs[i] * 0.94, ys[i] + r * math.sin(a) * 0.85, zs[i] + r * math.cos(a)))
            tk.tube(p.solid, pts, [0.1] + [0.27 - 0.012 * i for i in range(7)] + [0.05], seed + 30 + k, 7, tk.DEAD, 0.2,
                    twist=0.5, step=1.6)
        for i in range(8):
            box(p, (xs[i] + xs[i + 1]) / 2, (zs[i] + zs[i + 1]) / 2, 2.05, 1.4, -0.1, 1.5)
        for k in range(5):
            x = -6.0 + 3.0 * k + rng.uniform(-0.8, 0.8)
            s = rng.choice((-1.0, 1.0))
            tk.tube(p.solid, [(x, 0.8, 0.0), (x + rng.uniform(-1, 1), rng.uniform(1.8, 3.4), s * rng.uniform(1.4, 2.6)),
                              (x + rng.uniform(-2, 2), -0.3, s * rng.uniform(3.0, 4.2))], [0.5, 0.2, 0.04], seed + k, 7,
                    tk.DEAD, 0.18, twist=0.6, cap0=None, shade0=0.7)
        return flat(f)
    return build


# ---------------------------------------------------------------------------------------------------------
# The shapes of the land
# ---------------------------------------------------------------------------------------------------------

def settle(f, h):
    """The ground brought within what can be walked up: nowhere steeper than the generator allows, 0 on the border."""
    steps = ((0, 1, 1.0), (1, 0, 1.0), (1, 1, 1.414), (1, -1, 1.414))
    low, high = h.copy(), h.copy()
    for _ in range(max(h.shape)):
        for dj, di, far in steps:
            for s in (1, -1):
                other = np.roll(np.roll(low, s * dj, 0), s * di, 1)
                low = np.minimum(low, other + 0.66 * far)
                other = np.roll(np.roll(high, s * dj, 0), s * di, 1)
                high = np.maximum(high, other - 0.66 * far)
    out = np.clip((low + high) / 2, -0.66 * f.edge, 0.66 * f.edge)
    for _ in range(200):
        g1, g2 = lb.face_gradients(out)
        steep = np.maximum(g1, g2) > 0.68
        if not steep.any():
            break
        worst = np.zeros(out.shape, bool)
        for dj, di in ((0, 0), (0, 1), (1, 0), (1, 1)):
            worst[dj:dj + steep.shape[0], di:di + steep.shape[1]] |= steep
        soft = out.copy()
        soft[1:-1, 1:-1] = (out[1:-1, 1:-1] * 4 + out[:-2, 1:-1] + out[2:, 1:-1] + out[1:-1, :-2] + out[1:-1, 2:]) / 8
        out = np.where(worst & ~f.border, soft, out)
    return out


def _inside(f, h, fade=4.0):
    return settle(f, h * f.window(fade))


def _dress(p, f, h, seed, ferns=6, rocks=0, shrooms=0, reach=0.7):
    """Ferns, stones and fungi strewn on a shape of land, each on its own height."""
    rng = np.random.RandomState(seed)
    hx, hz = f.w * 5.0 * reach, f.d * 5.0 * reach

    def ground(x, z):
        return lb.tri_height(h, f.w, f.d, x, z)

    for k in range(ferns):
        x, z = rng.uniform(-hx, hx), rng.uniform(-hz, hz)
        fern_at(p.decor, x, z, ground(x, z) - 0.1, rng.uniform(0.8, 1.35), 8, seed + k)
    for k in range(rocks):
        x, z = rng.uniform(-hx, hx), rng.uniform(-hz, hz)
        sx, sy = rng.uniform(0.8, 2.2), rng.uniform(0.5, 1.2)
        mossy_rock(p, x, z, sx, sx * rng.uniform(0.7, 1.2), sy, seed + 40 + k, ground(x, z) - 0.2)
    for k in range(shrooms):
        x, z = rng.uniform(-hx, hx), rng.uniform(-hz, hz)
        mushroom(p.decor, x, z, rng.uniform(0.18, 0.55), rng.uniform(0.1, 0.24), seed + 70 + k, y=ground(x, z))


def fern_at(m, x, z, y, length, fronds, seed):
    """A fern standing on ground at height `y`."""
    before = len(m.v)
    fern(m, x, z, length, fronds, seed, 0.85)
    for i in range(before, len(m.v)):
        v = m.v[i]
        m.v[i] = (v[0], v[1] + y, v[2])


def _root_over(p, f, h, pts, radii, seed, sink=0.45, sides=9):
    """A root lying on the land along (x, z), its belly sunk into it: walked over, not walked through."""
    line = []
    for (x, z), r in zip(pts, radii):
        line.append((x, lb.tri_height(h, f.w, f.d, x, z) + r * sink, z))
    knotted(p.decor, line, radii, sides, seed, ridge=0.14)


def mound(seed, size, height, ferns, rocks, root=False, trees=0):
    """A mound of moss."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        rx, rz = f.w * 5.0 - 1.5, f.d * 5.0 - 1.5
        h = f.blob(0, 0, rx, rz * 0.9, rng.uniform(0, 180), height, warp=0.16, seed=seed, ease=0.3)
        h += f.blob(rx * 0.3, -rz * 0.25, rx * 0.45, rz * 0.4, 30, height * 0.28, warp=0.2, seed=seed + 1, ease=0.3)
        h = _inside(f, h, 2.0)
        _dress(p, f, h, seed + 3, ferns, rocks, 6)
        if root:
            _root_over(p, f, h, [(-rx, -1.0), (-rx * 0.5, 0.6), (0.0, -0.4), (rx * 0.45, 0.9), (rx * 0.92, 0.0)],
                       [0.2, 0.55, 0.75, 0.55, 0.2], seed + 9)
        return h
    return build


def barrow(seed):
    """A long hump with a row of the ancients' stones along its back."""
    def build(f, p):
        h = f.blob(0, 0, 14.0, 7.5, 0, 3.4, warp=0.14, seed=seed, ease=0.3)
        h = _inside(f, h, 2.0)
        rng = np.random.RandomState(seed)
        for k in range(6):
            x = -8.0 + 3.2 * k + rng.uniform(-0.5, 0.5)
            y = lb.tri_height(h, f.w, f.d, x, 0.0)
            tall = rng.uniform(0.8, 2.6)
            lean = rng.uniform(-0.25, 0.25)
            lb.sq_frustum(p.solid, x + lean * 0.2, 0.0, y - 0.4, y + tall, 0.34, 0.24, "native_stone", rng=rng)
            box(p, x, 0.0, 0.8, 0.8, y - 0.4, y + tall)
        _dress(p, f, h, seed + 3, 10, 3, 4)
        return h
    return build


def knoll(seed):
    """A high round knoll flat on top, with a stone set up on it."""
    def build(f, p):
        h = f.blob(0, 0, 14.0, 13.0, 20, 5.2, flat=0.22, warp=0.1, seed=seed, ease=0.28)
        h = _inside(f, h, 1.5)
        rng = np.random.RandomState(seed)
        y = lb.tri_height(h, f.w, f.d, 0.0, 0.0)
        lb.sq_frustum(p.solid, 0, 0, y - 0.5, y + 4.4, 0.7, 0.42, "native_stone", rng=rng)
        box(p, 0, 0, 1.4, 1.4, y - 0.5, y + 4.4)
        for k in range(5):
            a = k * 1.26 + 0.4
            x, z = 3.4 * math.cos(a), 3.4 * math.sin(a)
            gy = lb.tri_height(h, f.w, f.d, x, z)
            mossy_rock(p, x, z, 1.1, 0.9, 0.7, seed + 10 + k, gy - 0.15)
        _root_over(p, f, h, [(-12.0, 3.0), (-6.0, 1.6), (-2.6, 2.4), (0.0, 2.0)], [0.25, 0.7, 0.62, 0.35], seed + 1)
        _dress(p, f, h, seed + 3, 12, 4, 8)
        return h
    return build


def ridge(seed, length, width, height, bend, crest_root=True):
    """A long ridge with a root along its crest, walked up and along."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        xs = f.X
        t = np.clip((xs + length / 2) / length, 0.0, 1.0)
        line = bend * np.sin(t * math.pi * 1.3 + 0.3)
        dist = np.abs(f.Z - line)
        along = lb.smoothstep(np.clip((length / 2 - np.abs(xs)) / 7.0, 0.0, 1.0))
        cross = lb.PROFILE(np.clip(dist / width, 0.0, 1.0))
        h = height * cross * along * (1.0 + 0.16 * f.noise(seed, 9.0, 2))
        h = _inside(f, np.maximum(h, 0.0), 2.0)
        if crest_root:
            pts, radii = [], []
            for i in range(9):
                x = -length / 2 + 1.0 + (length - 2.0) * i / 8.0
                s = np.clip((x + length / 2) / length, 0.0, 1.0)
                pts.append((float(x), float(bend * math.sin(s * math.pi * 1.3 + 0.3))))
                radii.append(0.25 + 0.6 * math.sin(math.pi * (0.08 + 0.84 * i / 8.0)))
            _root_over(p, f, h, pts, radii, seed + 5, 0.2)
        _dress(p, f, h, seed + 3, int(length / 2.5), int(length / 9), 5)
        return h
    return build


def bank(seed, length, height, curve):
    """A step in the land: a long easy slope on one side, a face with hanging roots and stones on the other."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        half = f.d * 5.0
        line = curve * (f.X / (f.w * 5.0)) ** 2 - curve * 0.4 + 0.8 * f.noise(seed, 8.0, 2)
        d = f.Z - line
        # Toward -z the ground climbs gently, toward +z it falls in a short face.
        up = lb.smoothstep(np.clip((d + half * 0.92) / (half * 0.8), 0.0, 1.0))
        fall = 1.0 - np.clip(d / (height / 0.62), 0.0, 1.0)
        h = height * up * fall
        h = h * lb.smoothstep(np.clip((length / 2 - np.abs(f.X)) / 6.0, 0.0, 1.0))
        h = _inside(f, h, 2.0)
        for k in range(9):
            x = -length / 2 + 3.0 + (length - 6.0) * k / 8.0 + rng.uniform(-0.8, 0.8)
            z = float(curve * (x / (f.w * 5.0)) ** 2 - curve * 0.4)
            top = lb.tri_height(h, f.w, f.d, x, z - 0.5)
            foot = z + height / 0.62
            # A root that runs down the face into the ground.
            knotted(p.decor, [(x, top - 0.2, z - 1.4), (x + rng.uniform(-0.5, 0.5), top + 0.25, z + 0.1),
                              (x + rng.uniform(-1, 1), top * 0.45 + 0.3, z + height * 0.8),
                              (x + rng.uniform(-1.5, 1.5), -0.3, foot + rng.uniform(0.2, 1.0))],
                    [0.34, 0.42, 0.3, 0.12], 7, seed + 20 + k)
        for k in range(5):
            x = rng.uniform(-length / 2 + 3, length / 2 - 3)
            z = float(curve * (x / (f.w * 5.0)) ** 2 - curve * 0.4) + height / 0.62 + 0.9
            mossy_rock(p, x, z, rng.uniform(1.0, 2.2), rng.uniform(0.9, 1.6), rng.uniform(0.6, 1.3), seed + 50 + k)
        _dress(p, f, h, seed + 3, 10, 0, 6)
        return h
    return build


def whorl(seed):
    """A round rise wound about by one low ridge, as if the roots under it had turned: walked round and up."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        r = np.hypot(f.X, f.Z)
        turn = np.arctan2(f.Z, f.X)
        dome = 2.5 * lb.PROFILE(np.clip(r / 13.0, 0.0, 1.0))
        ridge_of = 0.36 * np.sin(turn + r * 2.0 * math.pi / 7.5) * np.clip(r / 4.0, 0.0, 1.0)
        h = dome + ridge_of * np.clip((13.0 - r) / 4.0, 0.0, 1.0)
        h = _inside(f, np.maximum(h, -0.3), 2.0)
        pts, radii = [], []
        for i in range(22):
            t = i / 21.0
            a = t * 3.2 * math.pi
            far = 11.5 - 10.0 * t
            pts.append((float(far * math.cos(a)), float(far * math.sin(a))))
            radii.append(0.2 + 0.5 * t)
        _root_over(p, f, h, pts, radii, seed + 5, 0.15)
        top = lb.tri_height(h, f.w, f.d, 0.0, 0.0)
        knotted(p.solid, [(0, top - 0.6, 0), (0.3, top + 1.4, 0.2), (-0.4, top + 3.0, 0.1), (0.2, top + 4.6, -0.4)],
                [1.1, 0.7, 0.42, 0.05], 9, seed + 7)
        box(p, 0, 0, 1.7, 1.7, top - 0.6, top + 3.6)
        _dress(p, f, h, seed + 3, 12, 3, 6)
        return h
    return build


def rift(seed):
    """A split in the floor: two lips of earth with a walk between them, roots that reach across over the heads."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        line = 1.6 * np.sin(f.X * 0.16 + 0.7)
        side = np.abs(f.Z - line)
        lips = 2.3 * lb.PROFILE(np.clip(np.abs(side - 5.6) / 4.0, 0.0, 1.0))
        floor = -0.7 * lb.PROFILE(np.clip(side / 3.5, 0.0, 1.0))
        along = lb.smoothstep(np.clip((14.0 - np.abs(f.X)) / 6.0, 0.0, 1.0))
        h = _inside(f, (lips + floor) * along, 1.5)
        for k, x in enumerate((-7.0, 0.5, 7.5)):
            z = float(1.6 * math.sin(x * 0.16 + 0.7))
            a, b = z - 5.6, z + 5.6
            pts = [(x, lb.tri_height(h, f.w, f.d, x, a) - 0.5, a), (x + rng.uniform(-1, 1), 4.6, z - 2.6),
                   (x + rng.uniform(-1, 1), 5.3, z + 0.5), (x + rng.uniform(-1, 1), 4.5, z + 2.8),
                   (x, lb.tri_height(h, f.w, f.d, x, b) - 0.5, b)]
            knotted(p.aerial, pts, [0.75, 0.55, 0.46, 0.55, 0.7], 8, seed + 10 + k)
            for end in (a, b):
                box(p, x, end, 1.1, 1.1, -0.2, lb.tri_height(h, f.w, f.d, x, end) + 1.0)
        for k in range(10):
            x = rng.uniform(-10.0, 10.0)
            z = float(1.6 * math.sin(x * 0.16 + 0.7)) + rng.choice((-1.0, 1.0)) * rng.uniform(3.6, 4.6)
            mossy_rock(p, x, z, rng.uniform(0.6, 1.3), rng.uniform(0.5, 1.0), rng.uniform(0.4, 0.9), seed + 20 + k,
                       lb.tri_height(h, f.w, f.d, x, z) - 0.2)
        _dress(p, f, h, seed + 3, 16, 0, 8)
        return h
    return build


def rootplate(seed):
    """What a fallen tree tore up: its plate of roots stands on edge like a wall, the pit it came out of behind it."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        pit = f.blob(0, -4.2, 7.5, 5.0, 0, -1.3, flat=0.3, warp=0.16, seed=seed, ease=0.3)
        heap_of = f.blob(0, 2.6, 6.5, 3.4, 0, 1.1, warp=0.16, seed=seed + 1, ease=0.3)
        h = _inside(f, pit + heap_of, 2.0)
        middle = np.array([0.0, 3.0, 0.4])
        for k in range(17):
            a = -0.5 + (math.pi + 1.0) * k / 16.0 + rng.uniform(-0.07, 0.07)
            reach = rng.uniform(4.2, 6.8)
            tip = middle + (math.cos(a) * reach, math.sin(a) * reach, rng.uniform(-1.2, 0.8))
            tip[1] = max(tip[1], -0.6)
            mid = (middle + tip) / 2 + rng.uniform(-0.7, 0.7, 3)
            # A torn root: crooked, drooping at its end, a rootlet or two off it.
            more = np.random.RandomState(seed + 500 + k)
            along = tip - middle
            side = np.cross(along, (0.0, 0.0, 1.0)) / max(np.linalg.norm(along), 0.1)
            bend = more.uniform(0.5, 1.2) * more.choice((-1.0, 1.0))
            end = tip - (0.0, more.uniform(0.3, 1.4), 0.0) + side * bend * 0.6
            end[1] = max(end[1], -0.6)
            path = [middle, mid, middle + along * 0.72 + side * bend, end]
            tk.tube(p.aerial, path, [1.05, 0.62, 0.34, 0.05], seed + 10 + k, 8, tk.BARK, 0.2, twist=0.5, cap0=None)
            for n in range(2 if k % 2 else 1):
                at, _ = tk.along(path, 0.45 + 0.22 * n)
                off = at + side * -np.sign(bend) * more.uniform(0.8, 1.8) + along * 0.08 + (0.0, more.uniform(-0.8, 0.5), 0.0)
                off[1] = max(off[1], -0.4)
                tk.tube(p.aerial, [at, (at + off) / 2 + more.uniform(-0.3, 0.3, 3), off], [0.24, 0.15, 0.02],
                        seed + 200 + k * 3 + n, 5, tk.BARK, 0.15, cap0=None)
        knotted(p.solid, [(0.0, -0.6, 0.2), (0.1, 1.6, 0.3), (-0.1, 3.4, 0.5), (0.0, 4.6, 0.7)], [2.6, 2.2, 1.6, 0.3], 11,
                seed + 41)
        box(p, 0, 0.4, 8.6, 1.6, -1.4, 4.2)
        # The stump of the trunk, broken off behind it.
        knotted(p.solid, [(0.0, 2.0, 0.8), (0.4, 1.3, 3.6), (0.2, 0.7, 6.4)], [1.7, 1.45, 1.15], 10, seed + 42)
        box(p, 0.2, 4.4, 2.6, 5.0, -0.2, 2.0)
        for k in range(8):
            x, z = rng.uniform(-6.0, 6.0), rng.uniform(-6.5, -2.0)
            mossy_rock(p, x, z, rng.uniform(0.5, 1.4), rng.uniform(0.5, 1.1), rng.uniform(0.3, 0.9), seed + 50 + k,
                       lb.tri_height(h, f.w, f.d, x, z) - 0.2)
        _dress(p, f, h, seed + 3, 14, 0, 10)
        return h
    return build


def bowl(seed):
    """A dry hollow in the forest floor, ferns thick in it and a stone at the bottom."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        h = f.blob(0, 0, 11.0, 10.0, 40, -1.45, flat=0.3, warp=0.16, seed=seed, ease=0.3)
        h += f.blob(0, 0, 14.5, 13.5, 40, 0.0, warp=0.1, seed=seed + 1)
        rim = lb.PROFILE(np.clip(np.abs(f.blob_t(0, 0, 12.0, 11.0, 40, 0.14, seed) - 1.0) / 0.28, 0.0, 1.0))
        h = _inside(f, h + 1.3 * rim, 1.5)
        lb.sq_frustum(p.solid, 0.6, -0.4, -1.7, 0.2, 0.9, 0.6, "native_stone", rng=rng)
        box(p, 0.6, -0.4, 1.8, 1.8, -1.7, 0.2)
        _dress(p, f, h, seed + 3, 22, 4, 16, 0.6)
        return h
    return build


def pool(seed, size, rx, rz, islet=0.0, ring=False):
    """Still water in a hollow of the floor, stones and ferns round it, a root that dips into it."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        h = f.blob(0, 0, rx, rz, rng.uniform(0, 180), -1.25, flat=0.45, warp=0.18, seed=seed, ease=0.3)
        h = np.maximum(h, -1.3)
        if islet > 0.0:
            h = np.minimum(h + f.blob(rng.uniform(-1, 1), rng.uniform(-1, 1), islet, islet, 0, 1.5, flat=0.2, warp=0.1,
                                      seed=seed + 2, ease=0.3), 0.25 + 0.0 * h)
        rim = lb.PROFILE(np.clip(np.abs(f.blob_t(0, 0, rx * 1.12, rz * 1.12, 0, 0.16, seed + 4) - 1.0) / 0.3, 0.0, 1.0))
        h = h + 0.32 * rim * (h > -0.2)
        h = _inside(f, h, 2.0)
        if islet > 0.0:
            y = lb.tri_height(h, f.w, f.d, 0.0, 0.0)
            knotted(p.solid, [(0, y - 0.6, 0), (0.2, y + 0.7, 0.1), (-0.3, y + 1.7, 0.2), (0.1, y + 2.6, -0.3)],
                    [0.9, 0.55, 0.3, 0.06], 8, seed + 7)
            box(p, 0, 0, 1.5, 1.5, y - 0.6, y + 2.2)
        for k in range(int(rx * 1.4)):
            a = 2 * math.pi * k / int(rx * 1.4) + rng.uniform(-0.2, 0.2)
            x, z = rx * 1.02 * math.cos(a), rz * 1.02 * math.sin(a)
            y = lb.tri_height(h, f.w, f.d, x, z)
            if k % 3 == 0:
                mossy_rock(p, x, z, rng.uniform(0.7, 1.5), rng.uniform(0.6, 1.3), rng.uniform(0.35, 0.8), seed + 20 + k, y - 0.2)
            else:
                fern_at(p.decor, x * 1.08, z * 1.08, lb.tri_height(h, f.w, f.d, x * 1.08, z * 1.08) - 0.1,
                        rng.uniform(0.7, 1.2), 8, seed + 30 + k)
        a = rng.uniform(0, 6.28)
        r = max(rx, rz) * 1.25
        _root_over(p, f, h, [(r * math.cos(a), r * math.sin(a)), (rx * 0.7 * math.cos(a + 0.2), rz * 0.7 * math.sin(a + 0.2)),
                             (rx * 0.2 * math.cos(a + 0.5), rz * 0.2 * math.sin(a + 0.5))], [0.5, 0.36, 0.14], seed + 11, 0.3)
        return h
    return build


def terraces(seed):
    """Two steps of earth held back by walls of root."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        low = f.blob(0, 0, 13.5, 12.0, 10, 2.0, flat=0.6, warp=0.08, seed=seed, ease=0.3)
        high = f.blob(-2.0, -1.0, 8.0, 7.0, -20, 2.0, flat=0.35, warp=0.08, seed=seed + 1, ease=0.3)
        h = _inside(f, low + high, 2.0)
        for level, (cx, cz, rx, rz) in enumerate(((0.0, 0.0, 10.6, 9.4), (-2.0, -1.0, 5.6, 4.8))):
            start = rng.uniform(0, 6.28)
            pts = []
            for i in range(10):
                a = start + i * 0.42
                pts.append((cx + rx * math.cos(a), cz + rz * math.sin(a)))
            _root_over(p, f, h, pts, [0.2 + 0.5 * math.sin(math.pi * (0.05 + 0.9 * i / 9.0)) for i in range(10)],
                       seed + 5 + level, 0.35)
        _dress(p, f, h, seed + 3, 16, 5, 9)
        return h
    return build


def twin(seed):
    """Two hummocks with a saddle between them, a way through."""
    def build(f, p):
        h = f.blob(-6.5, -2.0, 7.5, 8.0, 20, 3.6, warp=0.16, seed=seed, ease=0.3) \
            + f.blob(7.0, 3.0, 7.0, 7.0, 0, 2.8, warp=0.16, seed=seed + 1, ease=0.3)
        h = _inside(f, h, 2.5)
        _root_over(p, f, h, [(-13.0, -4.0), (-6.5, -2.0), (0.0, 0.6), (7.0, 3.0), (12.0, 5.0)],
                   [0.2, 0.75, 0.5, 0.65, 0.2], seed + 4)
        _dress(p, f, h, seed + 3, 16, 5, 8)
        return h
    return build


def heap(seed):
    """Earth heaved up by what grows under it, split, with stones standing out."""
    def build(f, p):
        h = f.blob(0, 0, 8.0, 6.5, 60, 2.4, warp=0.24, seed=seed, ease=0.32)
        h = _inside(f, h, 2.0)
        rng = np.random.RandomState(seed)
        for k in range(5):
            x, z = rng.uniform(-4.5, 4.5), rng.uniform(-3.5, 3.5)
            y = lb.tri_height(h, f.w, f.d, x, z)
            mossy_rock(p, x, z, rng.uniform(1.0, 2.0), rng.uniform(0.9, 1.6), rng.uniform(0.8, 1.6), seed + 10 + k, y - 0.4)
        for k in range(4):
            a = rng.uniform(0, 6.28)
            _root_over(p, f, h, [(0.6 * math.cos(a), 0.6 * math.sin(a)), (4.0 * math.cos(a + 0.3), 3.5 * math.sin(a + 0.3)),
                                 (7.8 * math.cos(a + 0.5), 7.0 * math.sin(a + 0.5))], [0.55, 0.35, 0.1], seed + 20 + k, 0.3)
        _dress(p, f, h, seed + 3, 9, 0, 8)
        return h
    return build


# ---------------------------------------------------------------------------------------------------------
# Composed scenes
# ---------------------------------------------------------------------------------------------------------

def scene_paving(seed):
    """A court of the first expedition heaved up by roots, one column still standing."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for i in range(-3, 4):
            for j in range(-3, 4):
                if rng.uniform() < 0.24 or (abs(i) + abs(j)) > 5:
                    continue
                x, z = i * 2.3 + rng.uniform(-0.15, 0.15), j * 2.3 + rng.uniform(-0.15, 0.15)
                up = max(0.0, 0.7 - math.hypot(x - 1.0, z - 0.5) * 0.12) + rng.uniform(0.0, 0.14)
                lb.box_part(p.solid, [x, up - 0.1, z, 2.05, 0.36, 2.05], "native_stone", 0.07, rng)
                box(p, x, z, 2.0, 2.0, -0.3, up + 0.08)
        lb.sq_frustum(p.solid, -5.4, -4.2, 0.0, 6.4, 0.75, 0.58, "native_stone", rng=rng)
        lb.box_part(p.solid, [-5.4, 6.55, -4.2, 1.7, 0.5, 1.7], "native_stone", 0.1, rng)
        box(p, -5.4, -4.2, 1.7, 1.7, -0.1, 6.8)
        knotted(p.solid, [(-9.2, -0.5, 2.0), (-5.0, 0.7, 1.4), (-1.0, 1.1, 0.6), (3.0, 0.9, -0.8), (8.8, -0.4, -2.6)],
                [0.75, 0.62, 0.55, 0.48, 0.6], 9, seed + 1)
        knotted(p.solid, [(-4.4, 0.0, -3.4), (-6.3, 2.4, -3.9), (-5.0, 4.2, -5.2), (-4.3, 5.8, -3.9)], [0.34, 0.24, 0.18, 0.06],
                7, seed + 2)
        for k in range(9):
            a = rng.uniform(0, 6.28)
            fern(p.decor, 8.2 * math.cos(a), 8.2 * math.sin(a), 1.2, 8, seed + 10 + k)
        return flat(f)
    return build


def scene_columns(seed):
    """Three columns of the ancients, one broken and one down, a root wound round the tallest."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for x, z, tall in ((-3.6, -2.0, 8.6), (1.2, -3.4, 4.2)):
            lb.box_part(p.solid, [x, 0.25, z, 2.3, 0.7, 2.3], "native_stone", 0.12, rng)
            lb.sq_frustum(p.solid, x, z, 0.5, tall, 0.82, 0.62, "native_stone", rng=rng)
            box(p, x, z, 1.8, 1.8, -0.1, tall)
        for k in range(3):
            lb.box_part(p.solid, [0.4 + 2.2 * k, 0.55 - 0.05 * k, 2.6 + 0.35 * k, 2.0, 1.25, 1.25], "native_stone", 0.16, rng)
            box(p, 0.4 + 2.2 * k, 2.6 + 0.35 * k, 2.0, 1.25, -0.1, 1.15)
        turns = []
        for i in range(16):
            t = i / 15.0
            a = t * 9.0
            turns.append((-3.6 + math.cos(a) * (1.15 - 0.15 * t), t * 8.4, -2.0 + math.sin(a) * (1.15 - 0.15 * t)))
        knotted(p.solid, turns, [0.42 - 0.02 * i for i in range(16)], 8, seed + 1)
        knotted(p.solid, [(-8.0, -0.4, -4.6), (-5.8, 0.6, -3.6), (-4.2, 0.6, -2.6)], [0.7, 0.55, 0.42], 8, seed + 2)
        crown(p, [(-3.6, 9.4, -2.0, 1.3), (-2.6, 8.7, -1.4, 0.9)], seed + 3, 0.8)
        for k in range(8):
            fern(p.decor, rng.uniform(-8, 8), rng.uniform(-7, 7), 1.1, 8, seed + 10 + k)
        for k in range(12):
            mushroom(p.decor, rng.uniform(-6, 6), rng.uniform(-6, 6), rng.uniform(0.2, 0.5), rng.uniform(0.1, 0.2), seed + 40 + k)
        return flat(f)
    return build


def scene_gate(seed):
    """A gate of two posts and a lintel, slewed, with a root threaded through it."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for x in (-4.2, 4.2):
            lb.sq_frustum(p.solid, x, 0.0, -0.2, 7.2, 1.05, 0.8, "native_stone", rng=rng)
            box(p, x, 0.0, 2.2, 2.2, -0.2, 8.5)  # with the lintel that lies on it: enemies climb that far
        lb.box_part(p.solid, [0.2, 7.85, 0.0, 11.6, 1.3, 1.9], "native_stone", 0.2, rng)
        lb.box_part(p.solid, [1.4, 9.0, 0.0, 4.2, 0.9, 1.6], "native_stone", 0.2, rng)
        for x in (-4.2, 4.2):
            for k in range(3):
                lb.box_part(p.solid, [x, 2.0 + 1.5 * k, 1.02 - 0.06 * k, 0.55, 0.08, 0.08], "native_glow", 0.0, rng)
        knotted(p.solid, [(-9.0, -0.6, 4.4), (-6.0, 2.2, 1.8), (-3.0, 5.6, 0.6), (0.0, 6.4, -0.2), (3.4, 8.6, -1.0),
                          (5.6, 6.0, -2.4), (8.6, -0.6, -4.4)], [0.95, 0.66, 0.5, 0.46, 0.5, 0.55, 0.85], 9, seed + 1)
        box(p, -8.2, 3.8, 1.5, 1.4, -0.1, 1.2)
        box(p, 8.0, -3.9, 1.5, 1.4, -0.1, 1.2)
        for k in range(5):
            knotted(p.decor, [(-3.0 + 1.6 * k, 7.2, 0.9), (-3.0 + 1.6 * k + 0.1, 6.0 - 0.3 * (k % 3), 1.0)], [0.08, 0.02], 4,
                    seed + 20 + k)
        for k in range(8):
            fern(p.decor, rng.uniform(-8, 8), rng.choice((-1.0, 1.0)) * rng.uniform(2.0, 7.0), 1.1, 8, seed + 10 + k)
        return flat(f)
    return build


def scene_stair(seed):
    """A stair of the ancients that climbs to nothing, one flank of it in the grip of a tree."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for k in range(10):
            y = 0.42 * (k + 1)
            x = -5.4 + 1.05 * k
            lb.box_part(p.solid, [x, y / 2, 0.0, 1.08, y, 4.2], "native_stone", 0.06, rng)
            box(p, x, 0.0, 1.05, 4.2, -0.1, y)
        lb.box_part(p.solid, [6.0, 2.1, 0.0, 2.6, 4.2, 4.2], "native_stone", 0.1, rng)
        box(p, 6.0, 0.0, 2.6, 4.2, -0.1, 4.2)
        for x, z, tall in ((6.0, -1.7, 7.4), (6.0, 1.7, 5.6)):
            lb.sq_frustum(p.solid, x, z, 4.2, tall, 0.42, 0.3, "native_stone", rng=rng)
        # The tree on its flank.
        knotted(p.solid, [(4.0, -0.6, -5.4), (4.2, 2.6, -4.4), (3.6, 5.6, -3.6), (4.6, 9.0, -3.0)], [1.5, 0.9, 0.66, 0.3], 11,
                seed + 1, ridge=0.24)
        box(p, 4.1, -4.8, 2.0, 2.0, -0.1, 3.4)
        for k in range(3):
            a = k * 2.1 + 0.4
            tk.tube(p.solid, [(4.0 + 1.9 * math.cos(a - 0.6), -0.4, -5.4 + 1.9 * math.sin(a - 0.6)),
                              (4.1 + 1.05 * math.cos(a), 1.4, -4.9 + 1.05 * math.sin(a)),
                              (3.7 + 0.7 * math.cos(a + 1.0), 4.6, -3.9 + 0.7 * math.sin(a + 1.0)),
                              (4.4 + 0.4 * math.cos(a + 2.0), 8.2, -3.2 + 0.4 * math.sin(a + 2.0))],
                    [0.36, 0.55, 0.34, 0.14], seed + 40 + k, 8, tk.BARK, 0.2, twist=0.4)
        for k, pts in enumerate((((4.0, 1.2, -4.4), (3.0, 3.4, -2.2), (1.8, 2.2, 0.4), (1.0, 0.0, 3.6)),
                                 ((4.2, 2.6, -4.4), (6.4, 4.6, -2.4), (7.4, 4.2, 1.0), (8.0, -0.4, 3.4)))):
            knotted(p.decor, pts, [0.5, 0.34, 0.24, 0.12], 7, seed + 5 + k)
        crown(p, [(4.6, 9.8, -3.0, 2.2), (6.0, 8.8, -2.0, 1.7), (3.0, 8.6, -4.2, 1.8)], seed + 20)
        for k in range(8):
            fern(p.decor, rng.uniform(-8, 8), rng.choice((-1.0, 1.0)) * rng.uniform(3.0, 7.0), 1.2, 8, seed + 30 + k)
        return flat(f)
    return build


def scene_wall(seed):
    """A run of wall the forest has pushed over in places."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        heights = [3.4, 3.8, 2.6, 0.0, 1.4, 3.0, 4.2]
        for k, tall in enumerate(heights):
            x = -7.2 + 2.4 * k
            z = math.sin(k * 0.8) * 0.8
            if tall <= 0.0:
                for n in range(3):
                    lb.box_part(p.solid, [x + rng.uniform(-0.8, 0.8), 0.3, z + rng.uniform(-2.2, 2.2), 1.3, 0.7, 0.9],
                                "native_stone", 0.14, rng)
                continue
            rows = max(1, int(tall / 0.9))
            for n in range(rows):
                lb.box_part(p.solid, [x + rng.uniform(-0.1, 0.1), 0.45 + 0.9 * n, z + rng.uniform(-0.07, 0.07), 2.34, 0.86, 1.2],
                            "native_stone", 0.09, rng)
            box(p, x, z, 2.34, 1.2, -0.1, rows * 0.9)
        knotted(p.solid, [(-9.2, -0.5, -3.0), (-5.0, 3.2, -1.0), (-2.6, 4.4, 0.4), (0.4, 2.0, 1.0), (2.0, 0.6, 1.4),
                          (6.0, 3.4, 0.2), (8.8, -0.5, -1.8)], [0.8, 0.55, 0.45, 0.4, 0.45, 0.4, 0.6], 9, seed + 1)
        box(p, -7.9, -2.7, 1.2, 1.2, -0.1, 1.0)
        for k in range(12):
            fern(p.decor, rng.uniform(-8.5, 8.5), rng.choice((-1.0, 1.0)) * rng.uniform(1.4, 5.0), 1.0, 8, seed + 10 + k)
        return flat(f)
    return build


def scene_circle(seed):
    """Standing stones in a ring, moss and pale caps within: somebody met here."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for k in range(9):
            a = 2 * math.pi * k / 9
            x, z = 6.2 * math.cos(a), 6.2 * math.sin(a)
            tall = 2.0 + 1.8 * ((k * 4) % 9) / 9.0
            if k == 6:
                lb.box_part(p.solid, [x * 0.82, 0.3, z * 0.82, 1.1, 0.6, 2.6], "native_stone", 0.14, rng)
                box(p, x * 0.82, z * 0.82, 1.1, 2.6, -0.1, 0.55)
                continue
            lb.sq_frustum(p.solid, x, z, -0.3, tall, 0.52, 0.3, "native_stone", rng=rng)
            box(p, x, z, 1.05, 1.05, -0.3, tall)
        lb.box_part(p.solid, [0, 0.3, 0, 2.6, 0.7, 2.6], "native_stone", 0.2, rng)
        box(p, 0, 0, 2.6, 2.6, -0.1, 0.65)
        lb.box_part(p.solid, [0, 0.68, 0, 1.2, 0.08, 0.12], "native_glow", 0.0, rng)
        for k in range(46):
            a = rng.uniform(0, 6.28)
            r = rng.uniform(1.8, 5.0)
            mushroom(p.decor, r * math.cos(a), r * math.sin(a), rng.uniform(0.15, 0.55), rng.uniform(0.09, 0.22), seed + 40 + k)
        for k in range(10):
            a = rng.uniform(0, 6.28)
            fern(p.decor, 8.4 * math.cos(a), 8.4 * math.sin(a), 1.2, 8, seed + 10 + k)
        return flat(f)
    return build


def scene_well(seed):
    """A well the ancients walled round, still water in it and the roots drinking from it."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        d = np.hypot(f.X, f.Z)
        h = settle(f, -1.2 * (1.0 - lb.smoothstep(np.clip((d - 2.0) / 2.2, 0.0, 1.0))))
        for k in range(14):
            a = 2 * math.pi * k / 14
            x, z = 4.9 * math.cos(a), 4.9 * math.sin(a)
            if k in (3, 4):
                lb.box_part(p.solid, [x * 1.3, 0.25, z * 1.3, 1.3, 0.55, 1.1], "native_stone", 0.16, rng)
                box(p, x * 1.3, z * 1.3, 1.3, 1.1, -0.1, 0.45)
                continue
            lb.box_part(p.solid, [x, 0.45, z, 1.65, 0.9, 1.65], "native_stone", 0.18, rng)
            box(p, x, z, 1.55, 1.55, -0.3, 0.88)
        for x, z, tall in ((-5.6, -4.4, 5.6), (-2.4, -6.2, 3.0)):
            lb.sq_frustum(p.solid, x, z, -0.2, tall, 0.56, 0.36, "native_stone", rng=rng)
            box(p, x, z, 1.15, 1.15, -0.2, tall)
        for k, a in enumerate((0.3, 2.6, 4.4)):
            knotted(p.solid, [(9.0 * math.cos(a), -0.4, 9.0 * math.sin(a)), (6.6 * math.cos(a + 0.1), 0.6, 6.6 * math.sin(a + 0.1)),
                              (4.8 * math.cos(a + 0.15), 1.25, 4.8 * math.sin(a + 0.15)),
                              (2.2 * math.cos(a + 0.2), -0.6, 2.2 * math.sin(a + 0.2))], [0.6, 0.45, 0.34, 0.14], 8, seed + 1 + k)
        for k in range(10):
            a = rng.uniform(0, 6.28)
            fern(p.decor, 7.4 * math.cos(a), 7.4 * math.sin(a), 1.2, 8, seed + 10 + k)
        return h
    return build


def scene_ribs(seed):
    """The ribs of a great beast the moss has not yet taken."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for k in range(6):
            x = -6.5 + 2.6 * k
            tall = 4.6 * math.sin(math.pi * (0.18 + 0.64 * k / 5.0))
            for s in (-1.0, 1.0):
                if rng.uniform() < 0.14:
                    continue
                pts = [(x, -0.3, s * 3.6), (x + 0.2, tall * 0.55, s * 3.9), (x + 0.4, tall * 0.95, s * 2.4),
                       (x + 0.5, tall * 1.04, s * 0.9)]
                knotted(p.solid, pts, [0.42, 0.33, 0.24, 0.07], 6, seed + k * 3 + int(s), "bone")
                box(p, x + 0.1, s * 3.7, 0.8, 0.8, -0.1, tall * 0.6)
        spine = [(-8.5 + 2.1 * i, 0.5 + 0.3 * math.sin(i), 0.0) for i in range(9)]
        knotted(p.solid, spine, [0.4, 0.55, 0.62, 0.66, 0.66, 0.6, 0.52, 0.42, 0.25], 7, seed + 40, "bone")
        for i in range(8):
            box(p, (spine[i][0] + spine[i + 1][0]) / 2, 0.0, 2.15, 0.9, -0.1, 0.8)
        knotted(p.decor, [(-4.0, -0.4, -5.6), (-2.0, 1.6, -3.4), (0.0, 0.9, -0.4), (1.4, 1.8, 2.8), (3.0, -0.4, 5.8)],
                [0.55, 0.4, 0.34, 0.32, 0.45], 8, seed + 1)
        for k in range(12):
            fern(p.decor, rng.uniform(-8, 8), rng.uniform(-7, 7), 1.0, 8, seed + 10 + k)
        return flat(f)
    return build


def scene_boulder(seed):
    """A boulder the moss has cushioned, young trees rooted on it."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        mossy_rock(p, -0.6, 0.4, 7.0, 6.0, 4.2, seed)
        mossy_rock(p, 4.2, -2.4, 3.0, 3.4, 2.0, seed + 1)
        mossy_rock(p, -5.2, -3.0, 2.4, 2.0, 1.2, seed + 2)
        for k, (x, z, y, tall) in enumerate(((-1.6, 0.2, 3.6, 4.4), (0.8, 1.4, 3.4, 2.8), (4.4, -2.2, 1.7, 3.4))):
            top = (x + rng.uniform(-0.8, 0.8), y + tall, z + rng.uniform(-0.8, 0.8))
            knotted(p.solid, [(x, y - 0.4, z), ((x + top[0]) / 2 + 0.2, y + tall * 0.55, (z + top[2]) / 2), top],
                    [0.3, 0.18, 0.06], 7, seed + 5 + k)
            crown(p, [(top[0], top[1], top[2], 1.3), (top[0] + 0.9, top[1] - 0.8, top[2] - 0.4, 0.9)], seed + 20 + k)
            # Its roots down the face of the rock to the ground.
            for n in range(2):
                a = rng.uniform(0, 6.28)
                knotted(p.decor, [(x, y, z), (x + 2.6 * math.cos(a), y * 0.7, z + 2.6 * math.sin(a)),
                                  (x + 4.4 * math.cos(a), -0.3, z + 4.4 * math.sin(a))], [0.22, 0.16, 0.08], 6, seed + 40 + k * 2 + n)
        for k in range(14):
            a = rng.uniform(0, 6.28)
            fern(p.decor, 6.6 * math.cos(a), 6.6 * math.sin(a), rng.uniform(0.9, 1.5), 8, seed + 60 + k)
        return flat(f)
    return build


def scene_deadfall(seed):
    """Two great boughs that came down across each other, shelf fungi on both."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for n, (a, b) in enumerate((((-8.5, 1.0, -3.0), (8.0, 2.6, 2.4)), ((-4.0, 0.7, 6.8), (3.4, 3.2, -5.6)))):
            a, b = np.array(a), np.array(b)
            pts = [a + (b - a) * t + np.array([0.0, math.sin(math.pi * t) * 0.5, math.sin(t * 6.0) * 0.4]) for t in np.linspace(0, 1, 7)]
            knotted(p.solid, pts, [1.0 - 0.07 * i for i in range(7)], 11, seed + n, ridge=0.16)
            for i in range(6):
                q = (pts[i] + pts[i + 1]) / 2
                box(p, q[0], q[2], 2.4, 1.8, -0.1, q[1] + 0.5)
            for k in range(9):
                q = a + (b - a) * rng.uniform(0.1, 0.9)
                lb.frustum(p.decor, q[0] + rng.uniform(-0.9, 0.9), q[2] + rng.uniform(-0.9, 0.9), q[1] - 0.1, q[1] + 0.1, 0.25,
                           0.6, 7, "fungus")
        for k in range(10):
            fern(p.decor, rng.uniform(-8.5, 8.5), rng.uniform(-8.0, 8.0), 1.2, 8, seed + 10 + k)
        return flat(f)
    return build


def scene_nurse(seed):
    """A nurse log: young growth standing in a row on the back of the fallen."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        pts = [(-8.6 + 2.15 * i, 0.9, math.sin(i * 0.7) * 0.5) for i in range(9)]
        knotted(p.solid, pts, [1.25 - 0.05 * i for i in range(9)], 12, seed, ridge=0.16)
        for i in range(8):
            box(p, (pts[i][0] + pts[i + 1][0]) / 2, (pts[i][2] + pts[i + 1][2]) / 2, 2.2, 1.8, -0.1, 1.85)
        for k in range(5):
            x = -6.4 + 3.2 * k + rng.uniform(-0.6, 0.6)
            tall = rng.uniform(2.4, 5.2)
            top = (x + rng.uniform(-0.7, 0.7), 1.9 + tall, rng.uniform(-0.7, 0.7))
            mid = ((x + top[0]) / 2, 1.9 + tall * 0.55, top[2] * 0.5)
            knotted(p.solid, [(x, 1.5, 0.0), mid, top], [0.34, 0.2, 0.05], 7, seed + 5 + k)
            size = rng.uniform(0.9, 1.3)
            # A lesser bough to one side, with leaves of its own.
            side = (mid[0] + (-1) ** k * size * 1.2, mid[1] + size * 0.8, mid[2] - size * 0.5)
            tk.bough(p.solid, mid, side, 0.13, 0.03, seed + 80 + k, 0.14, points=4, sides=5)
            crown(p, [(top[0], top[1], top[2], size * 1.15), (side[0], side[1], side[2], size * 0.7)], seed + 20 + k, 0.9)
            for s in (-1.0, 1.0):
                knotted(p.decor, [(x, 1.8, 0.0), (x + rng.uniform(-0.4, 0.4), 1.2, s * 1.4), (x + rng.uniform(-0.8, 0.8), -0.3, s * 2.2)],
                        [0.14, 0.1, 0.05], 5, seed + 40 + k * 2 + int(s))
        for k in range(12):
            fern(p.decor, rng.uniform(-8, 8), rng.choice((-1.0, 1.0)) * rng.uniform(1.8, 4.6), 1.0, 8, seed + 60 + k)
        return flat(f)
    return build


def scene_camp(seed):
    """Where the first expedition made its camp: benches of stone round a lamp that still burns low."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for k in range(3):
            a = 2 * math.pi * k / 3 + 0.4
            x, z = 3.4 * math.cos(a), 3.4 * math.sin(a)
            sx, sz = (2.8, 1.0) if abs(math.cos(a)) < 0.7 else (1.0, 2.8)
            lb.box_part(p.solid, [x, 0.35, z, sx, 0.7, sz], "native_stone", 0.1, rng)
            box(p, x, z, sx, sz, -0.1, 0.68)
        lb.sq_frustum(p.solid, 0, 0, -0.1, 0.5, 0.7, 0.5, "native_stone", rng=rng)
        lb.sq_frustum(p.solid, 0, 0, 0.5, 2.6, 0.14, 0.12, "native_stone", rng=rng)
        lb.box_part(p.solid, [0, 2.95, 0, 0.62, 0.62, 0.62], "native_glow", 0.1, rng)
        lb.box_part(p.solid, [0, 3.34, 0, 0.9, 0.16, 0.9], "native_stone", 0.05, rng)
        box(p, 0, 0, 1.4, 1.4, -0.1, 3.4)
        for k, (x, z, s) in enumerate(((5.6, -3.6, 1.5), (6.9, -2.2, 1.1), (5.9, -2.4, 0.8), (-5.8, 3.8, 1.3))):
            lb.box_part(p.solid, [x, s / 2, z, s, s, s], "native_stone", 0.09, rng)
            box(p, x, z, s, s, -0.1, s)
        lb.sq_frustum(p.solid, -6.6, -4.6, -0.2, 5.4, 0.5, 0.34, "native_stone", rng=rng)
        box(p, -6.6, -4.6, 1.0, 1.0, -0.2, 5.4)
        knotted(p.decor, [(-6.6, 5.2, -4.6), (-5.0, 4.0, -4.4), (-3.4, 4.6, -4.2), (-1.6, 3.2, -4.0)], [0.07, 0.05, 0.05, 0.02], 4,
                seed + 1)
        knotted(p.solid, [(-9.0, -0.5, 0.0), (-6.6, 1.4, -3.6), (-6.4, 3.0, -5.2), (-7.6, -0.4, -7.6)], [0.6, 0.34, 0.28, 0.4], 8,
                seed + 2)
        for k in range(10):
            a = rng.uniform(0, 6.28)
            fern(p.decor, 7.8 * math.cos(a), 7.8 * math.sin(a), 1.1, 8, seed + 10 + k)
        return flat(f)
    return build


# ---------------------------------------------------------------------------------------------------------
# The giants: each stands once in a world
# ---------------------------------------------------------------------------------------------------------

def giant_ring(seed):
    """A great ring of the ancients, half sunk, that a root has taken through and through: walked under."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        R, lift = 16.0, 6.0
        arc = [(R * math.cos(t), R * math.sin(t) + lift, 0.0) for t in np.linspace(-0.38, math.pi + 0.38, 27)]
        lb.segmented(p.aerial, arc, [1.9] * len(arc), "native_stone", seed, missing=0.05)
        inner = [((R - 2.6) * math.cos(t), (R - 2.6) * math.sin(t) + lift, 0.0) for t in np.linspace(0.14, math.pi - 0.14, 21)]
        lb.segmented(p.aerial, inner, [0.55] * len(inner), "native_stone", seed + 1, missing=0.14)
        for t in np.linspace(0.4, math.pi - 0.4, 9):
            x, y = (R - 1.3) * math.cos(t), (R - 1.3) * math.sin(t) + lift
            lb.box_part(p.aerial, [x, y, 1.0, 0.5, 0.5, 0.2], "native_glow", 0.05, rng)
        for s in (-1.0, 1.0):
            x = s * R * math.cos(0.3)
            lb.box_part(p.solid, [x, 0.9, 0.0, 5.0, 2.4, 6.0], "native_stone", 0.25, rng)
            box(p, x, 0.0, 5.0, 6.0, -0.3, 2.1)
            box(p, s * R * 0.985, 0.0, 3.4, 3.6, -0.3, 10.0)
        # The root: up one leg, over the crown of the ring, round and down again.
        winding = []
        for i in range(30):
            t = i / 29.0
            a = -0.3 + (math.pi + 0.6) * t
            turn = t * math.pi * 7.0
            rr = R + math.cos(turn) * 2.5
            winding.append((rr * math.cos(a), rr * math.sin(a) + lift, math.sin(turn) * 2.6))
        knotted(p.aerial, winding, [1.5 - 0.7 * math.sin(math.pi * i / 29.0) for i in range(30)], 10, seed + 2, ridge=0.2)
        for s in (-1.0, 1.0):
            knotted(p.solid, [(s * 16.0, 4.0, 1.6), (s * 17.2, 1.6, 4.2), (s * 18.4, -0.6, 7.6)], [1.3, 1.0, 0.7], 9,
                    seed + 3 + int(s))
            knotted(p.solid, [(s * 15.6, 3.0, -1.6), (s * 14.2, 1.0, -5.0), (s * 12.6, -0.6, -8.0)], [1.1, 0.85, 0.55], 9,
                    seed + 5 + int(s))
            box(p, s * 17.2, 4.2, 2.6, 2.6, -0.1, 2.0)
            box(p, s * 14.2, -5.0, 2.2, 2.2, -0.1, 1.4)
        for k in range(9):
            x = -13.0 + 3.2 * k + rng.uniform(-0.6, 0.6)
            y = math.sqrt(max(R * R - x * x, 0.0)) + lift - 2.0
            drop = rng.uniform(3.0, 9.0)
            knotted(p.aerial, [(x, y, 0.6), (x + 0.3, y - drop * 0.6, 0.9), (x, y - drop, 0.6)], [0.22, 0.14, 0.04], 5, seed + 20 + k)
        crown(p, [(-6.0, 23.0, 1.0, 4.0), (-1.5, 24.6, -1.0, 3.2), (3.4, 23.6, 1.6, 2.6), (-10.6, 19.6, -1.0, 2.8)], seed + 40, 0.8)
        for k in range(30):
            x, z = rng.uniform(-19, 19), rng.choice((-1.0, 1.0)) * rng.uniform(2.6, 9.5)
            if k % 4 == 0 and 6 < abs(x) < 16.5 and abs(z) < 7.5:
                mossy_rock(p, x, z, rng.uniform(1.0, 2.6), rng.uniform(0.9, 2.0), rng.uniform(0.6, 1.4), seed + 60 + k)
            else:
                fern(p.decor, x, z, rng.uniform(1.0, 1.6), 9, seed + 90 + k)
        return flat(f)
    return build


def giant_hollow(seed):
    """The hollow tree: a dead trunk as wide as a hall, broken off high up, with two ways into it."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        n = 22
        radius = 9.0
        doors = {0, 1, 11, 12}
        rim = 26.0 + 13.0 * rng.uniform(0.0, 1.0, n)
        rim = (np.roll(rim, 1) + 2 * rim + np.roll(rim, -1)) / 4
        rim[14:18] *= 0.55
        # Torn, not sawn off: spires left standing high over deep breaks, or from afar it is a plain column.
        rim[[3, 4, 9, 19]] += (14.0, 8.0, 17.0, 10.0)
        rim[[6, 7, 12]] *= (0.48, 0.6, 0.62)
        top_of = [(float(rim[k - 1]) + float(rim[k])) / 2 for k in range(n)]
        step = 2 * math.pi / n

        def mid_of(k):
            return max(11.6, min(float(rim[k]), float(rim[(k + 1) % n])) * 0.45)

        def outer(a, y, mid_h, top):
            swell = radius * (1.0 + 0.07 * math.sin(3 * a + 1.0))
            if y < mid_h:
                t = max(y / mid_h, 0.0)
                swell *= 0.96 + 0.3 * max(1.0 - y / 6.0, 0.0) ** 2 + 0.04 * (1.0 - t)
            else:
                swell *= 0.96 - 0.16 * min((y - mid_h) / max(top - mid_h, 1.0), 1.0)
            # Strands that wind up the shell.
            wave = abs(math.sin(a * 5.5 + y * 0.085 + 0.8 * math.sin(a * 2 + y * 0.03))) ** 0.55
            return swell * (1.0 + 0.11 * (wave - 0.65))

        for k in range(n):
            angles = [step * (k + t / 4.0) for t in range(5)]
            h0, h1 = top_of[k], top_of[(k + 1) % n]
            rims = [h0 + (h1 - h0) * t / 4.0 for t in range(5)]
            mid_h, top = mid_of(k), (h0 + h1) / 2
            door = k in doors
            foot = 8.6 if door else -0.2

            def out_r(a, y, mid_h=mid_h, top=top, door=door):
                # Over a way in the wall stands no further out than it did: nothing flares over the heads.
                return outer(a, max(y, 7.0) if door else y, mid_h, top)

            def in_r(a, y, out_r=out_r):
                # Near the ground the wall is as thick as it is solid; higher up the hall widens no further.
                swell = radius * (1.0 + 0.07 * math.sin(3 * a + 1.0))
                return swell * (0.8 - 0.06 * min(max(y, 0.0) / 10.0, 1.0)) + 0.1 * math.sin(a * 13.0 + y * 0.6)

            hollow_wall(p.aerial if door else p.solid, angles, foot, rims, out_r, in_r, seed + 200 + k,
                        tk.BARK, not door and (k - 1) % n in doors, not door and (k + 1) % n in doors, torn=3.2)
            mid = step * (k + 0.5)
            out = radius * (1.0 + 0.07 * math.sin(3 * mid + 1.0))
            if not door:
                r = out * 0.9
                arc = 2 * math.pi * r / n
                box(p, r * math.cos(mid), r * math.sin(mid), max(abs(math.sin(mid)) * arc, 2.2), max(abs(math.cos(mid)) * arc, 2.2),
                    -0.1, 9.0)
            if not door:
                # The strands that hold it up: out of the ground as roots, up its face to the rim.
                knotted(p.solid,
                        [(out * 1.28 * math.cos(mid), -0.4, out * 1.28 * math.sin(mid)), (out * 1.04 * math.cos(mid), 3.6, out * 1.04 * math.sin(mid)),
                         (out * 0.98 * math.cos(mid + 0.12), 12.0, out * 0.98 * math.sin(mid + 0.12)),
                         (out * 0.86 * math.cos(mid + 0.2), min(h0, h1) - 2.0, out * 0.86 * math.sin(mid + 0.2))],
                        [1.1, 0.75, 0.5, 0.2], 8, seed + 50 + k)
        surface_roots(p, 0.0, 0.0, radius * 1.12, 13, 19.0 - radius * 1.12, 1.25, seed + 1, climb=False)
        # Boughs that still live on one side.
        for k, a in enumerate((2.6, 3.5, 4.4)):
            base = (radius * 0.85 * math.cos(a), 24.0 + 3 * k, radius * 0.85 * math.sin(a))
            end = (18.0 * math.cos(a), 33.0 + 3 * k, 18.0 * math.sin(a))
            limb(p.aerial, base, end, 1.4, 0.3, seed + 70 + k, 0.12)
            crown(p, [(end[0], end[1] + 0.6, end[2], 4.2), (end[0] * 0.8, end[1] + 2.4, end[2] * 0.8, 3.2),
                      (end[0] * 1.06, end[1] - 1.6, end[2] * 1.06, 2.6)], seed + 90 + k * 11, 0.7)
        # The stumps of the dead ones stick out all round, broken and bearded with moss: its outline from afar.
        for k, (a, y, long, thick) in enumerate(((0.5, 18.0, 17.0, 2.6), (5.5, 26.0, 18.0, 2.3), (1.7, 29.0, 12.0, 1.9),
                                                  (4.0, 14.0, 9.0, 1.6))):
            out = np.array((math.cos(a), 0.0, math.sin(a)))
            base = out * radius * 0.8 + (0.0, y, 0.0)
            end = out * (radius * 0.9 + long) + (0.0, y + long * 0.35, 0.0)
            spine, _rad = tk.bough(p.aerial, base, end, thick, thick * 0.35, seed + 120 + k, -0.16, mat=tk.BARK, points=5,
                                   sides=9)
            fork, _d = tk.along(spine, 0.6)
            tk.bough(p.aerial, fork, fork + out * long * 0.18 + (0.0, long * 0.42, 0.0), thick * 0.42, 0.08, seed + 130 + k,
                     0.1, points=4, sides=6)
            for t in (0.45, 0.72, 0.95):
                at, _d = tk.along(spine, t)
                tk.hang(p.aerial, at - (0.0, thick * 0.4, 0.0), rng.uniform(2.5, 5.0), 1.6, seed + 140 + k * 3 + int(t * 10))
        for k in range(18):
            a = rng.uniform(0, 6.28)
            y = rng.uniform(1.6, 14.0)
            r = radius * (1.05 - 0.01 * y)
            lb.frustum(p.decor, r * math.cos(a), r * math.sin(a), y - 0.3, y, 0.4, 1.1, 8, "fungus", rot=a)
        for k in range(36):
            a = rng.uniform(0, 6.28)
            r = rng.uniform(2.0, 7.0) if k % 2 else rng.uniform(11.0, 18.0)
            mushroom(p.decor, r * math.cos(a), r * math.sin(a), rng.uniform(0.3, 1.2), rng.uniform(0.15, 0.45), seed + 120 + k)
        for k in range(14):
            a = rng.uniform(0, 6.28)
            fern(p.decor, 15.0 * math.cos(a), 15.0 * math.sin(a), rng.uniform(1.2, 1.9), 9, seed + 160 + k)
        return flat(f)
    return build


def giant_fallen(seed):
    """The great fallen one: a trunk longer than a street, its crown end down, its root plate reared up: walked under
    where it spans, along where it lies."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        xs = np.linspace(-20.0, 23.0, 16)
        def y_of(x):
            if x < -6.0:
                return 8.6 - 1.6 * lb.smoothstep(np.array((-6.0 - x) / 14.0)).item() * 0.0
            return max(8.6 - 0.34 * (x + 6.0), 2.2)
        pts = [(x, y_of(x), math.sin(x * 0.13) * 1.2) for x in xs]
        radii = [3.3 - 1.5 * i / 15.0 for i in range(16)]
        knotted(p.aerial, pts, radii, 16, seed, ridge=0.16, caps=True)
        # The part that rests on the ground is solid.
        for i in range(15):
            (x0, y0, z0), (x1, y1, z1) = pts[i], pts[i + 1]
            r = (radii[i] + radii[i + 1]) / 2
            y = (y0 + y1) / 2
            if y - r < 1.4:
                box(p, (x0 + x1) / 2, (z0 + z1) / 2, x1 - x0 + 0.1, r * 1.5, -0.1, y + r * 0.75)
        # What it broke from still stands beside it, taller than anything near: seen from far off.
        foot = np.array([11.0, -0.4, -6.6])
        knotted(p.solid, [foot, foot + (0.3, 7.0, 0.1), foot + (-0.2, 14.0, 0.4)], [2.5, 1.9, 1.6], 11, seed + 80, caps=False)
        knotted(p.aerial, [foot + (-0.2, 13.6, 0.4), foot + (-0.7, 19.0, 0.5), foot + (-1.5, 25.0, 0.2)], [1.62, 0.95, 0.06],
                9, seed + 81, ridge=0.22)
        for k in range(4):
            a = 1.6 * k + 0.4
            side = np.array([math.cos(a), 0.0, math.sin(a)])
            root = foot + (-0.2, 12.6, 0.4) + side * 1.2
            knotted(p.aerial, [root, root + side * 0.5 + (0.0, 3.0 + k, 0.0), root + side * 0.6 + (0.0, 6.0 + 1.4 * k, 0.0)],
                    [0.6, 0.3, 0.03], 6, seed + 82 + k, ridge=0.2)
        box(p, foot[0], foot[2], 3.4, 3.4, -0.1, 13.0)
        # Its root plate: a fan of roots torn out of the ground, that the trunk still rests on.
        base = np.array([-20.0, 7.6, 0.0])
        for k in range(13):
            a = -0.55 + (math.pi + 1.1) * k / 12.0
            tip = base + np.array([rng.uniform(-3.0, -0.5), math.sin(a) * rng.uniform(7.0, 10.0), math.cos(a) * rng.uniform(7.0, 9.0)])
            tip[1] = max(tip[1], -0.6)
            mid = (base + tip) / 2 + np.array([rng.uniform(-1.6, 1.0), rng.uniform(-0.8, 0.8), rng.uniform(-0.8, 0.8)])
            knotted(p.aerial, [base, mid, tip], [1.7, 0.75, 0.12], 7, seed + 10 + k, "bark")
        for s in (-1.0, 1.0):
            box(p, -20.6, s * 5.0, 3.0, 2.6, -0.1, 4.0)
            knotted(p.solid, [(-20.0, 6.6, s * 1.4), (-20.8, 3.4, s * 4.6), (-20.4, -0.6, s * 5.6)], [1.6, 1.1, 0.9], 9,
                    seed + 30 + int(s))
        for k in range(8):
            mossy_rock(p, -18.0 + rng.uniform(-2.0, 2.0), rng.choice((-1.0, 1.0)) * rng.uniform(5.4, 8.4), rng.uniform(1.4, 2.8),
                       rng.uniform(1.2, 2.4), rng.uniform(0.8, 1.8), seed + 40 + k)
        # Broken boughs and what grows on its back, and the moss that hangs under it.
        for k in range(9):
            i = rng.randint(2, 14)
            x, y, z = pts[i]
            s = rng.choice((-1.0, 1.0))
            knotted(p.aerial, [(x, y, z), (x + rng.uniform(-1, 1), y + rng.uniform(1.5, 4.0), z + s * rng.uniform(2.0, 4.0)),
                               (x + rng.uniform(-2, 2), y + rng.uniform(2.0, 6.0), z + s * rng.uniform(3.5, 6.0))],
                    [1.0, 0.5, 0.08], 7, seed + 60 + k)
        for k in range(12):
            x = rng.uniform(-14.0, 6.0)
            y = y_of(x) - 2.6
            drop = min(rng.uniform(1.4, 4.0), y - 3.0)
            if drop > 0.8:
                z = rng.uniform(-1.6, 1.6)
                knotted(p.aerial, [(x, y, z), (x + 0.2, y - drop * 0.6, z + 0.1), (x, y - drop, z)], [0.2, 0.12, 0.03], 5,
                        seed + 80 + k)
        for k, x in enumerate((-9.0, 2.0, 9.0)):
            y = y_of(x) + 2.4
            top = (x + 0.6, y + 4.4, 1.0)
            knotted(p.aerial, [(x, y - 0.6, 0.4), (x + 0.2, y + 2.4, 0.8), top], [0.4, 0.26, 0.06], 7, seed + 100 + k)
            crown(p, [(top[0], top[1], top[2], 1.8), (top[0] - 1.0, top[1] - 1.0, top[2] + 0.8, 1.3)], seed + 110 + k)
        for k in range(30):
            x = rng.uniform(-19.0, 23.0)
            fern(p.decor, x, rng.choice((-1.0, 1.0)) * rng.uniform(3.4, 7.8), rng.uniform(1.0, 1.7), 9, seed + 130 + k)
        return flat(f)
    return build


def giant_tower(seed):
    """A tower of the ancients that stood here before the forest, broken, roots climbing it."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        lb.box_part(p.solid, [0, 1.0, 0, 13.0, 2.0, 13.0], "native_stone", 0.3, rng)
        box(p, 0, 0, 13.0, 13.0, -0.2, 2.0)
        lb.sq_frustum(p.solid, 0, 0, 2.0, 16.0, 4.6, 3.6, "native_stone", rng=rng)
        lb.sq_frustum(p.aerial, 0, 0, 16.0, 26.0, 3.6, 2.8, "native_stone", rng=rng)
        box(p, 0, 0, 9.0, 9.0, -0.1, 16.0)
        for k, (x, z, tall) in enumerate(((-1.8, -1.8, 36.0), (1.8, -1.6, 31.0), (-1.6, 1.8, 29.0))):
            lb.sq_frustum(p.aerial, x, z, 26.0, tall, 0.9, 0.5, "native_stone", rng=rng)
        for k in range(5):
            y = 6.0 + 3.6 * k
            half = 4.6 - 1.0 * (y - 2.0) / 14.0 if y < 16 else 3.6 - 0.8 * (y - 16) / 10.0
            lb.box_part(p.aerial, [0, y, half + 0.16, half * 1.9, 0.5, 0.36], "native_stone", 0.08, rng)
            lb.box_part(p.aerial, [0, y + 1.2, half + 0.02, 0.24, 1.6, 0.1], "native_glow", 0.0, rng)
        # The roots that have climbed it.
        for n, (start, turns, thick) in enumerate(((0.4, 2.1, 1.5), (2.7, 1.6, 1.0), (4.6, 2.4, 0.75))):
            pts, radii = [], []
            for i in range(24):
                t = i / 23.0
                a = start + t * turns * math.pi
                y = t * 27.0 - 0.6
                half = max(4.9 - 0.075 * y, 2.6) * (1.0 + 0.55 * (1 - min(t * 5, 1)))
                pts.append((half * 1.14 * math.cos(a), y, half * 1.14 * math.sin(a)))
                radii.append(thick * (1.15 - 0.82 * t))
            knotted(p.aerial, pts, radii, 9, seed + 10 + n, ridge=0.2)
        surface_roots(p, 0.0, 0.0, 6.6, 9, 13.6 - 6.6, 1.0, seed + 1)
        crown(p, [(2.6, 29.0, 1.4, 3.6), (-1.4, 31.0, -2.2, 2.8), (4.8, 26.0, -1.6, 2.4), (-4.2, 25.0, 2.8, 2.2)], seed + 30, 0.8)
        for k in range(8):
            a = rng.uniform(0, 6.28)
            mossy_rock(p, 10.4 * math.cos(a), 10.4 * math.sin(a), rng.uniform(1.4, 2.6), rng.uniform(1.2, 2.2), rng.uniform(0.7, 1.6),
                       seed + 40 + k)
        for k in range(20):
            a = rng.uniform(0, 6.28)
            r = rng.uniform(8.4, 13.4)
            fern(p.decor, r * math.cos(a), r * math.sin(a), rng.uniform(1.0, 1.6), 9, seed + 60 + k)
        return flat(f)
    return build


def giant_weeping(seed):
    """The weeping one: two legs of root that meet high over the path and let their moss hang."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for n, (zoff, H, r) in enumerate(((-2.0, 22.0, 2.3), (2.6, 17.0, 1.4))):
            pts, radii = [], []
            for i in range(17):
                t = i / 16.0
                x = -16.0 + 32.0 * t
                y = H * math.sin(math.pi * t) ** 0.62 - 1.0
                pts.append((x, y, zoff * math.sin(math.pi * t * 1.4) + 0.6 * math.sin(t * 9.0)))
                radii.append(r * (0.72 + 0.5 * abs(1 - 2 * t) ** 2))
            knotted(p.aerial, pts, radii, 13, seed + n, ridge=0.2)
        for s in (-1.0, 1.0):
            box(p, s * 15.6, -0.6, 4.6, 5.4, -0.1, 7.0)
            surface_roots(p, s * 14.4, 0.0, 1.6, 7, 4.2, 0.8, seed + 5 + int(s))
        for k in range(26):
            t = rng.uniform(0.12, 0.88)
            x = -16.0 + 32.0 * t
            y = 22.0 * math.sin(math.pi * t) ** 0.62 - 3.0
            drop = min(rng.uniform(3.0, 11.0), y - 4.5)
            if drop < 1.0:
                continue
            z = rng.uniform(-2.6, 3.0)
            knotted(p.aerial, [(x, y, z), (x + 0.3, y - drop * 0.55, z + 0.2), (x, y - drop, z)], [0.26, 0.16, 0.04], 5,
                    seed + 20 + k)
            if k % 2 == 0:
                tk.hang(p.aerial, (x, y - drop * 0.45, z), min(drop * 0.75, y - drop * 0.45 - 3.6), 1.4, seed + 60 + k)
        crown(p, [(-3.0, 23.6, -1.4, 3.6), (2.6, 23.0, 1.0, 3.0), (7.6, 20.4, -0.6, 2.4), (-8.6, 20.0, 1.4, 2.6)], seed + 90, 0.8)
        for k in range(24):
            x = rng.uniform(-18.0, 18.0)
            z = rng.choice((-1.0, 1.0)) * rng.uniform(3.0, 8.0)
            fern(p.decor, x, z, rng.uniform(1.0, 1.7), 9, seed + 100 + k)
        for k in range(7):
            mossy_rock(p, rng.uniform(-12.0, 12.0), rng.choice((-1.0, 1.0)) * rng.uniform(5.0, 8.4), rng.uniform(1.0, 2.2),
                       rng.uniform(0.9, 1.8), rng.uniform(0.5, 1.2), seed + 140 + k)
        return flat(f)
    return build


# ---------------------------------------------------------------------------------------------------------
# Far scenery
# ---------------------------------------------------------------------------------------------------------

def cloud(m, centre, radius, seed, tone=1.0):
    """A head of leaves seen from far off: a few flat masses side by side, ragged together."""
    rng = np.random.RandomState(seed)
    c = np.array(centre, float)
    lump(m, c, radius, seed + 1, tone, 0.46)
    for k in range(3):
        a = k * 2.1 + rng.uniform(-0.5, 0.5)
        at = c + (math.cos(a) * radius * 0.85, rng.uniform(-0.28, 0.12) * radius, math.sin(a) * radius * 0.85)
        lump(m, at, radius * rng.uniform(0.42, 0.62), seed + 2 + k, tone * rng.uniform(0.82, 1.0), 0.5)


def strands(m, foot, top, radius, seed, count=4, turn=1.9, mat="bark"):
    """A far trunk as a braid: strands spread wide at the ground and wound about each other upward."""
    rng = np.random.RandomState(seed)
    foot, top = np.array(foot, float), np.array(top, float)
    for k in range(count):
        a = 2 * math.pi * k / count + rng.uniform(-0.3, 0.3)
        pts, radii = [], []
        for t, far, thick in ((0.0, 2.4, 0.2), (0.1, 1.05, 0.75), (0.3, 0.6, 0.6), (0.52, 0.52, 0.55), (0.74, 0.46, 0.45),
                              (0.94, 0.4, 0.32)):
            p = foot + (top - foot) * t
            q = a + turn * t
            pts.append((p[0] + math.cos(q) * radius * far, p[1], p[2] + math.sin(q) * radius * far))
            radii.append(radius * thick)
        knotted(m, pts, radii, 6, seed + k, mat, ridge=0.18, caps=False)


def vista_canopy(seed, span, height):
    """A ridge of forest far off: heads of leaves massed, a few trunks under them."""
    m = lb.Mesh()
    m.far = True
    rng = np.random.RandomState(seed)
    for k in range(34):
        x = rng.uniform(-span / 2, span / 2)
        z = rng.uniform(-60, 60)
        top = height * (0.55 + 0.45 * math.sin(math.pi * (x / span + 0.5))) * rng.uniform(0.75, 1.15)
        radius = rng.uniform(48, 92)
        if k % 2 == 0:
            cloud(m, (x, top, z), radius, seed + k * 7, rng.uniform(0.75, 1.0))
        else:
            lump(m, (x, top, z), radius * 0.8, seed + k, rng.uniform(0.75, 1.0), 0.55)
        if k % 3 == 0:
            knotted(m, [(x, -20, z), (x + rng.uniform(-22, 22), top * 0.4, z), (x + rng.uniform(-14, 14), top * 0.72, z),
                        (x, top, z)], [19, 10, 8, 4], 7, seed + 100 + k, "bark", caps=False)
    return m


def vista_dead(seed, height, radius):
    """Bleached giants: the dead wood of an age ago."""
    m = lb.Mesh()
    m.far = True
    rng = np.random.RandomState(seed)
    for n, (ox, scale) in enumerate(((0.0, 1.0), (height * 0.34, 0.66), (-height * 0.27, 0.5))):
        h = height * scale
        lean = (rng.uniform(-0.1, 0.1) * h, rng.uniform(-0.1, 0.1) * h)
        strands(m, (ox, -20, 0), (ox + lean[0], h * 0.9, lean[1]), radius * scale, seed + n, 3, 2.4, "deadwood")
        knotted(m, [(ox + lean[0] * 0.5, h * 0.66, lean[1] * 0.5), (ox + lean[0], h * 0.86, lean[1]),
                    (ox + lean[0] * 1.2, h * 1.06, lean[1])], [radius * 0.62 * scale, radius * 0.42 * scale, radius * 0.06],
                7, seed + 10 + n, "deadwood", ridge=0.3, caps=False)
        for k in range(5):
            t = 0.45 + 0.1 * k
            a = k * 2.4 + rng.uniform(-0.4, 0.4)
            x, y, z = ox + lean[0] * t * t, h * t, lean[1] * t * t
            reach = h * rng.uniform(0.14, 0.28)
            elbow = (x + math.cos(a) * reach * 0.6, y + reach * 0.3, z + math.sin(a) * reach * 0.6)
            end = (x + math.cos(a) * reach, y + reach * 0.85, z + math.sin(a) * reach)
            knotted(m, [(x, y, z), elbow, end], [radius * 0.46 * scale, radius * 0.22 * scale, radius * 0.03], 6,
                    seed + 20 + n * 6 + k, "deadwood", caps=False)
            fork = (elbow[0] + math.cos(a + 1.3) * reach * 0.4, elbow[1] + reach * 0.5, elbow[2] + math.sin(a + 1.3) * reach * 0.4)
            knotted(m, [elbow, fork], [radius * 0.14 * scale, radius * 0.02], 4, seed + 60 + n * 6 + k, "deadwood",
                    caps=False)
    return m


def rope(m, pts, radii, seed, mat, count=3, turns=1.6, sides=7):
    """A far root as what it is near by: strands wound about each other along `pts`, each `radii` thick together."""
    rng = np.random.RandomState(seed + 3)
    pts = [np.array(q, float) for q in pts]
    lengths = np.cumsum([0.0] + [float(np.linalg.norm(b - a)) for a, b in zip(pts[:-1], pts[1:])])
    n = max(len(pts) * 3, 10)
    for k in range(count):
        phase = 2 * math.pi * k / count + rng.uniform(-0.3, 0.3)
        path, thick = [], []
        for i in range(n + 1):
            far = lengths[-1] * i / n
            q = np.array([np.interp(far, lengths, [v[d] for v in pts]) for d in range(3)])
            r = float(np.interp(far, lengths, radii))
            ahead = np.array([np.interp(min(far + 1.0, lengths[-1]), lengths, [v[d] for v in pts]) for d in range(3)]) \
                - np.array([np.interp(max(far - 1.0, 0.0), lengths, [v[d] for v in pts]) for d in range(3)])
            ahead /= max(float(np.linalg.norm(ahead)), 1e-6)
            side = np.cross(ahead, (0.31, 0.2, 0.93))
            side /= max(float(np.linalg.norm(side)), 1e-6)
            up = np.cross(ahead, side)
            a = phase + turns * 2 * math.pi * i / n
            path.append(tuple(q + (side * math.cos(a) + up * math.sin(a)) * r * 0.62))
            thick.append(r * 0.6)
        knotted(m, path, thick, sides, seed + k, mat, ridge=0.18, caps=False)


def vista_ring_far(seed, radius):
    """An ancients' ring far off with a root through it."""
    m = lb.Mesh()
    m.far = True
    rng = np.random.RandomState(seed)
    arc = [(radius * math.cos(t), radius * math.sin(t) + radius * 0.28, 0.0) for t in np.linspace(-0.3, math.pi + 0.3, 27)]
    lb.segmented(m, arc, [radius * 0.085] * len(arc), "native_stone", seed, missing=0.1, core="native_stone")
    winding = []
    for i in range(30):
        t = i / 29.0
        a = -0.3 + (math.pi + 0.6) * t
        turn = t * math.pi * 6.0
        rr = radius * (1.0 + 0.14 * math.cos(turn))
        winding.append((rr * math.cos(a), rr * math.sin(a) + radius * 0.28, math.sin(turn) * radius * 0.16))
    rope(m, winding, [radius * 0.085 for _ in winding], seed + 1, "crown", 2, 5.0)
    for k in range(9):
        a = 0.3 + 0.3 * k
        size = radius * rng.uniform(0.09, 0.17)
        cloud(m, (radius * math.cos(a), radius * math.sin(a) + radius * 0.36, rng.uniform(-0.1, 0.1) * radius), size,
              seed + 10 + k * 7, rng.uniform(0.75, 1.0))
    return m


def vista_tower(seed, height):
    """A tower of the ancients far off, a great root climbing it."""
    m = lb.Mesh()
    m.far = True
    rng = np.random.RandomState(seed)
    lb.sq_frustum(m, 0, 0, -20, height * 0.7, height * 0.085, height * 0.055, "native_stone", rng=rng)
    lb.sq_frustum(m, 0, 0, height * 0.7, height, height * 0.05, height * 0.022, "native_stone", rng=rng)
    pts, radii = [], []
    for i in range(22):
        t = i / 21.0
        a = t * math.pi * 3.4
        r = height * (0.13 - 0.07 * t)
        pts.append((r * math.cos(a), height * 0.82 * t + 6, r * math.sin(a)))
        radii.append(height * (0.04 - 0.028 * t))
    rope(m, pts, radii, seed + 1, "crown", 3, 4.0)
    for k in range(8):
        t = 0.55 + 0.06 * k
        a = k * 2.4
        far = height * rng.uniform(0.07, 0.16)
        head = (far * math.cos(a), height * t, far * math.sin(a))
        knotted(m, [(0.0, height * (t - 0.08), 0.0), head], [height * 0.012, height * 0.005], 6, seed + 60 + k, "crown",
                caps=False)
        cloud(m, head, height * rng.uniform(0.05, 0.095), seed + 10 + k * 7, rng.uniform(0.75, 1.0))
    return m


def vista_heap(seed, span, height):
    """A mountain of knotted root far off: the old body of the one tree."""
    m = lb.Mesh()
    m.far = True
    rng = np.random.RandomState(seed)
    for k in range(13):
        a = rng.uniform(0, 6.28)
        r = rng.uniform(span * 0.24, span * 0.5)
        sway = rng.uniform(-0.6, 0.6)
        pts = [(math.cos(a) * r, 52, math.sin(a) * r), (math.cos(a + sway) * r * 0.55, height * rng.uniform(0.34, 0.6), math.sin(a + sway) * r * 0.55),
               (math.cos(a + 2.2 * sway) * r * 0.2, height * rng.uniform(0.6, 0.95), math.sin(a + 2.2 * sway) * r * 0.2),
               (math.cos(a + 3.0) * r * 0.1, height * rng.uniform(0.8, 1.2), math.sin(a + 3.0) * r * 0.1)]
        rope(m, pts, [rng.uniform(38, 66), 32, 21, 7], seed + k * 5, "bark", 2, 1.3, 5)
    for k in range(14):
        cloud(m, (rng.uniform(-span, span) * 0.24, height * rng.uniform(0.85, 1.25), rng.uniform(-span, span) * 0.24),
              rng.uniform(52, 100), seed + 40 + k * 7, rng.uniform(0.75, 1.0))
    return m


VISTA = [
    ("canopy_a", lambda: vista_canopy(6201, 900.0, 200.0), {"min_distance": 620, "max_distance": 1100, "count": [3, 4]}),
    ("canopy_b", lambda: vista_canopy(6202, 1300.0, 270.0), {"min_distance": 1150, "max_distance": 2000, "count": [3, 4]}),
    ("dead_a", lambda: vista_dead(6203, 430.0, 24.0), {"min_distance": 640, "max_distance": 1500, "count": [1, 2]}),
    ("ring_far", lambda: vista_ring_far(6204, 210.0), {"min_distance": 900, "max_distance": 1800, "count": [1, 1]}),
    ("tower_far", lambda: vista_tower(6205, 620.0), {"min_distance": 1000, "max_distance": 2000, "count": [1, 2]}),
    ("heap_far", lambda: vista_heap(6206, 760.0, 340.0), {"min_distance": 1300, "max_distance": 2400, "count": [1, 1]}),
]


# ---------------------------------------------------------------------------------------------------------
# The catalogue
# ---------------------------------------------------------------------------------------------------------

def catalogue():
    add = lb.add
    # Shapes of land. "gr_low" may lie across a way (walked over), "gr_wet" keeps to the forest.
    land, low, wet = ["gr_land"], ["gr_land", "gr_low"], ["gr_land", "gr_wet"]
    add("gr_mound_1x1_a", (1, 1), 1.0, low, mound(4601, (1, 1), 1.3, 3, 1))
    add("gr_mound_2x2_a", (2, 2), 1.0, land, mound(4602, (2, 2), 3.0, 9, 3, True))
    add("gr_mound_3x3_a", (3, 3), 0.8, land, mound(4603, (3, 3), 4.6, 16, 5, True))
    add("gr_barrow_3x2_a", (3, 2), 0.7, land, barrow(4604))
    add("gr_knoll_3x3_a", (3, 3), 0.6, land, knoll(4605))
    add("gr_ridge_3x2_a", (3, 2), 1.0, land, ridge(4606, 28.0, 7.0, 3.4, 2.2))
    add("gr_ridge_4x2_a", (4, 2), 0.7, land, ridge(4607, 37.0, 7.5, 3.9, 4.4))
    add("gr_ridge_2x2_a", (2, 2), 1.0, low, ridge(4608, 18.0, 6.0, 2.1, 3.0))
    add("gr_bank_3x2_a", (3, 2), 1.0, land, bank(4609, 30.0, 2.7, 1.0))
    add("gr_bank_3x3_a", (3, 3), 0.7, land, bank(4610, 30.0, 3.4, -6.0))
    add("gr_bowl_3x3_a", (3, 3), 0.8, land, bowl(4611))
    add("gr_pool_1x1_a", (1, 1), 0.8, wet, pool(4612, (1, 1), 3.2, 2.7), -0.4)
    add("gr_pool_2x2_a", (2, 2), 1.0, wet, pool(4613, (2, 2), 7.0, 5.4), -0.4)
    add("gr_pool_3x3_a", (3, 3), 0.7, wet, pool(4614, (3, 3), 11.0, 9.0, 3.4), -0.4)
    add("gr_pool_3x2_a", (3, 2), 0.8, wet, pool(4615, (3, 2), 11.5, 4.6), -0.4)
    add("gr_terrace_3x3_a", (3, 3), 0.7, land, terraces(4616))
    add("gr_twin_3x3_a", (3, 3), 0.9, land, twin(4617))
    add("gr_heap_2x2_a", (2, 2), 1.0, low, heap(4618))
    add("gr_whorl_3x3_a", (3, 3), 0.8, land, whorl(4619))
    add("gr_rift_3x2_a", (3, 2), 0.8, land, rift(4620))
    add("gr_rootplate_2x2_a", (2, 2), 0.9, low, rootplate(4621))

    # Trees. "gr_tree" grows in groves and alone; "gr_dead" in the dead grove.
    add("gr_young_1x1_a", (1, 1), 1.0, ["gr_tree", "gr_small"], young_tree(4701, 8.0, 1.0))
    add("gr_young_1x1_b", (1, 1), 0.8, ["gr_tree", "gr_small"], young_tree(4702, 6.4, 2.4, 2))
    add("gr_tree_2x2_a", (2, 2), 1.0, ["gr_tree"], grown_tree(4703, 13.0, 1.1, 8.4, 2, 4))
    add("gr_tree_2x2_b", (2, 2), 0.8, ["gr_tree"], grown_tree(4704, 11.0, 0.95, 8.0, 2, 3, 1.3, (0.3, 0.1)))
    add("gr_tree_2x2_c", (2, 2), 0.8, ["gr_tree"], layered_tree(4705, 18.0, 1.0))
    add("gr_tree_2x2_d", (2, 2), 0.7, ["gr_tree"], grown_tree(4706, 15.5, 1.35, 8.6, 3, 3, 0.9, (-0.08, 0.14)))
    add("gr_old_2x2_a", (2, 2), 0.45, ["gr_tree", "gr_old"], old_tree(4707, 16.0, 2.1, 3))
    add("gr_old_2x2_b", (2, 2), 0.35, ["gr_tree", "gr_old"], old_tree(4708, 19.0, 1.7, 5))
    add("gr_dead_1x1_a", (1, 1), 1.0, ["gr_dead", "gr_small"], dead_tree(4709, 11.0, 0.7, 4))
    add("gr_dead_2x2_a", (2, 2), 1.0, ["gr_dead"], dead_tree(4710, 17.0, 1.4, 6))
    add("gr_dead_2x2_b", (2, 2), 0.7, ["gr_dead"], dead_tree(4711, 12.0, 1.7, 3, True))
    add("gr_dead_2x2_c", (2, 2), 0.8, ["gr_dead"], dead_fallen(4712))

    # Composed scenes.
    for n, (name, builder) in enumerate((("paving", scene_paving), ("columns", scene_columns), ("gate", scene_gate),
                                         ("stair", scene_stair), ("wall", scene_wall), ("circle", scene_circle),
                                         ("well", scene_well), ("ribs", scene_ribs), ("boulder", scene_boulder),
                                         ("deadfall", scene_deadfall), ("nurse", scene_nurse), ("camp", scene_camp))):
        level = -0.35 if name == "well" else None
        add("gr_scene_%s" % name, (2, 2), 1.0, ["gr_scene"], builder(4800 + n), level)

    # The giants, each once.
    add("gr_giant_ring", (4, 2), 0.0001, ["gr_giant", "gr_giant_ring"], giant_ring(4901))
    add("gr_giant_hollow", (4, 4), 0.0001, ["gr_giant", "gr_giant_hollow"], giant_hollow(4902))
    add("gr_giant_fallen", (5, 2), 0.0001, ["gr_giant", "gr_giant_fallen"], giant_fallen(4903))
    add("gr_giant_tower", (3, 3), 0.0001, ["gr_giant", "gr_giant_tower"], giant_tower(4904))
    add("gr_giant_weeping", (4, 2), 0.0001, ["gr_giant", "gr_giant_weeping"], giant_weeping(4905))
