"""Builds the pieces, the clutches, the scatter models and the far scenery of the Storm Roost: nesting cliffs over a
storm that never ends.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/storm_blocks.py -- --out mods/core/level/storm_roost

It takes the options of level_blocks.py, and it is level_blocks.py that validates and exports: this file only
brings its own catalogue. The contract is docs/level-blocks.md.

What makes the pieces of this planet:
- spires and boulders of dark wet stone, limed white where something has roosted;
- nests of dead wood and bone, eggshell, feathers longer than a man;
- what the young were fed: ribs and skulls of something large;
- the broken perches of the ancients.

The shapes of the land, the composed scenes and the giants are in storm_land.py. The planet's generator
(mods/core/storm_roost_plan.gd) shapes the shelves, lays the heights of the shapes of land over them and puts the other
pieces where the ground is flat. Besides the pieces it writes the two models of a clutch (clutch/clutch.glb and
clutch/broken.glb), which the planet's device puts on the map.
"""

import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import level_blocks as lb  # noqa: E402
import storm_land  # noqa: E402
import tree_kit as tk  # noqa: E402

DEFAULT_OUT = "mods/core/level/storm_roost"

# Colours (linear RGB). Twigs, down and shell are vertex colour only; twig and down are seen from both sides.
MATERIALS = {
    "twig": ((0.2, 0.158, 0.115), 0.0, True),
    "down": ((0.2, 0.23, 0.29), 0.0, True),
    "shell": ((0.42, 0.4, 0.34), 0.0, False),
    "yolk": ((0.17, 0.07, 0.012), 0.0, True),
    # The mother's own: her plumage, the pale ruff round her neck, her eyes.
    "pelt": ((0.035, 0.045, 0.07), 0.0, True),
    "ash": ((0.3, 0.32, 0.36), 0.0, True),
    "eye": ((0.95, 0.42, 0.04), 0.0, False),
}


# ---------------------------------------------------------------------------------------------------------
# The weather of the roost (in place of level_blocks.weather: no moss, a wet foot and lime run down from above)
# ---------------------------------------------------------------------------------------------------------

def lime_weather(m, ground, seed, moss=0.5):
    """Colour in the vertex colours: noise, a wet dark foot, white streaks under the high edges."""
    if m.empty():
        return
    xs = np.array([v[0] for v in m.v])
    ys = np.array([v[1] for v in m.v])
    zs = np.array([v[2] for v in m.v])
    broad = lb.value_noise(seed, xs, zs, 5.0) * 0.5 + lb.value_noise(seed + 1, xs + ys * 0.7, zs - ys, 1.7) * 0.5
    fine = lb.value_noise(seed + 2, xs * 1.3 + ys, zs * 1.3, 0.55)
    streak = lb.value_noise(seed + 3, xs * 3.0 + zs * 2.0, zs * 3.0 - xs * 2.0, 1.1)
    top = max(float(ys.max()), 1.0)
    pale = [False] * len(m.v)
    for face, name in zip(m.f, m.mat):
        if name in ("rock", "rock_brown", "native_stone"):
            for v in face:
                pale[v] = True
    for i, (x, y, z) in enumerate(m.v):
        if i in m.raw:  # the wood and leaves of the trees (tree_kit): their colour is read by their shaders
            continue
        k = 0.76 + 0.18 * float(broad[i]) + 0.08 * float(fine[i])
        r, g, b = (c * k for c in m.col[i])
        rel = max(y - ground(x, z), 0.0)
        wet = math.exp(-rel / 0.8)
        r, g, b = r * (1 - 0.4 * wet), g * (1 - 0.36 * wet), b * (1 - 0.3 * wet)
        if pale[i] and y > 1.2:
            lime = max(float(streak[i]) - 0.62, 0.0) * 2.4 * min(y / top, 1.0)
            r, g, b = r + 0.5 * lime, g + 0.52 * lime, b + 0.54 * lime
        m.col[i] = (min(r, 1.0), min(g, 1.0), min(b, 1.0))


def flat(seed, rough=0.0):
    """Level ground (the planet shapes its own): only the pads of what stands on it matter."""
    def height(f, p):
        return rough * f.noise(seed, 4.0, 2) * f.window(2.0)
    return height


# ---------------------------------------------------------------------------------------------------------
# Parts
# ---------------------------------------------------------------------------------------------------------

def twig(m, a, b, radius, rng, mat="twig", tone=1.0):
    """A dead branch from a to b, bent once or twice, tapering."""
    a, b = np.array(a, float), np.array(b, float)
    mid = (a + b) / 2 + rng.uniform(-1, 1, 3) * np.linalg.norm(b - a) * 0.09
    lb.sweep(m, [a, mid, b], [radius, radius * 0.75, radius * 0.3], 4, mat, tint=tone * rng.uniform(0.75, 1.25))


def nest_ring(p, cx, cz, radius, height, count, thick=0.09, seed=0, gap=None):
    """A ring of dead wood laid round and across, `gap`: the angle (radians) where it has fallen apart."""
    rng = np.random.RandomState(seed)
    for _ in range(count):
        a = rng.uniform(0, 2 * math.pi)
        if gap is not None and abs(math.remainder(a - gap, 2 * math.pi)) < 0.6 and rng.uniform() < 0.8:
            continue
        r = radius + rng.uniform(-0.45, 0.4)
        span = rng.uniform(0.5, 1.5) / radius
        a2 = a + span * (1 if rng.uniform() < 0.5 else -1)
        r2 = radius + rng.uniform(-0.45, 0.4)
        y = rng.uniform(0.02, height)
        twig(p, (cx + r * math.cos(a), y, cz + r * math.sin(a)),
             (cx + r2 * math.cos(a2), max(y + rng.uniform(-0.3, 0.3), 0.02), cz + r2 * math.sin(a2)),
             thick * rng.uniform(0.6, 1.5), rng)
    # Ends that stick out, and the litter trodden flat inside.
    for _ in range(count // 8):
        a = rng.uniform(0, 2 * math.pi)
        r = radius + rng.uniform(-0.2, 0.2)
        y = rng.uniform(height * 0.4, height)
        out = radius + rng.uniform(0.6, 1.4)
        twig(p, (cx + r * math.cos(a), y, cz + r * math.sin(a)),
             (cx + out * math.cos(a + 0.2), y + rng.uniform(0.0, 0.6), cz + out * math.sin(a + 0.2)), thick * 0.8, rng)
    for _ in range(count // 3):
        a, b = rng.uniform(0, 2 * math.pi), rng.uniform(0, 2 * math.pi)
        r, r2 = radius * 0.85 * math.sqrt(rng.uniform()), radius * 0.85 * math.sqrt(rng.uniform())
        twig(p, (cx + r * math.cos(a), rng.uniform(0.02, 0.1), cz + r * math.sin(a)),
             (cx + r2 * math.cos(b), rng.uniform(0.02, 0.1), cz + r2 * math.sin(b)), thick * 0.4, rng, tone=0.8)


def feather(m, root, length, yaw, rise, curl, seed, tone=0.6):
    """A flight feather: a pale quill from `root`, rising by `rise` (radians), drooping by `curl`, and a vane of
    narrow barbs either side of it with a few splits."""
    rng = np.random.RandomState(seed)
    root = np.array(root, float)
    way = np.array([math.cos(yaw), 0.0, math.sin(yaw)])
    side = np.array([-way[2], 0.0, way[0]])
    n = 11
    pts, p = [root], root.copy()
    for i in range(1, n):
        a = rise - curl * (i / (n - 1)) ** 2
        p = p + (way * math.cos(a) + np.array([0.0, 1.0, 0.0]) * math.sin(a)) * length / (n - 1)
        pts.append(p)
    lb.sweep(m, pts, [length * 0.012 * (1 - 0.8 * i / n) for i in range(n)], 4, "shell", tint=0.8 * tone)
    width = length * 0.14
    splits = set(rng.choice(range(3, n - 2), 2, replace=False))
    for i in range(2, n - 1):
        u0, u1 = (i - 2) / (n - 3), (i - 1) / (n - 3)
        w0 = width * math.sin(math.pi * min(0.12 + 0.86 * u0, 1.0)) ** 0.6
        w1 = width * math.sin(math.pi * min(0.12 + 0.86 * u1, 1.0)) ** 0.6 * (0.45 if i in splits else 1.0)
        along = pts[i + 1] - pts[i]
        dark = tone * (0.45 if u0 > 0.6 else 0.9 - 0.3 * u0) * rng.uniform(0.9, 1.1)
        for s in (-1.0, 1.0):
            a = m.vert(pts[i])
            b = m.vert(pts[i + 1])
            c = m.vert(pts[i + 1] + side * s * w1 + along * 0.9 + np.array([0.0, -w1 * 0.25, 0.0]))
            d = m.vert(pts[i] + side * s * w0 + along * 0.9 + np.array([0.0, -w0 * 0.25, 0.0]))
            m.tri(a, b, c, "down", dark)
            m.tri(a, c, d, "down", dark)


def egg(m, centre, radius, height, seed, tilt=(0.0, 0.0), cut=1.0, speckle=0.35, hue=(1.0, 1.0, 0.96)):
    """An egg standing on `centre`: rings of a lathe, speckled. `cut` below 1 leaves the lower part, its rim jagged."""
    rng = np.random.RandomState(seed)
    sides, steps = 14, 11
    rings = []
    last = max(2, int(round(steps * cut)))
    for k in range(last + 1):
        t = k / steps
        a = math.pi * t
        r = radius * math.sin(a) ** 0.85 * (1.0 + 0.12 * math.cos(a)) if 0 < t < 1 else 0.0
        y = height * (1 - math.cos(a)) / 2
        ring = []
        for s in range(sides):
            ang = 2 * math.pi * s / sides
            jag = rng.uniform(-0.12, 0.1) * height if cut < 1 and k == last else 0.0
            px, py, pz = r * math.cos(ang), y + jag, r * math.sin(ang)
            px += tilt[0] * py
            pz += tilt[1] * py
            dark = rng.uniform(0.9, 1.08) * (0.42 + 0.58 * min(t / 0.45, 1.0))
            ring.append(m.vert((centre[0] + px, centre[1] + py, centre[2] + pz),
                               (dark * hue[0], dark * hue[1], dark * hue[2])))
        rings.append(ring)
    for k in range(last):
        mid = np.array([centre[0], centre[1] + height * min((k + 0.5) / steps, 0.7), centre[2]])
        for s in range(sides):
            s2 = (s + 1) % sides
            m.quad(rings[k][s], rings[k][s2], rings[k + 1][s2], rings[k + 1][s], "shell", 1.0, mid)
    # The speckles: flat dark flecks just off the shell, thickest round its broad end.
    for _ in range(int(speckle * 110 * radius / 0.6)):
        t = rng.uniform(0.08, min(0.85, last / steps - 0.12))
        a, ang = math.pi * t, rng.uniform(0, 2 * math.pi)
        r = radius * math.sin(a) ** 0.85 * (1.0 + 0.12 * math.cos(a)) + 0.012
        y = height * (1 - math.cos(a)) / 2
        out = np.array([math.cos(ang), math.cos(math.pi - a) * radius / height * 2.0, math.sin(ang)])
        out /= np.linalg.norm(out)
        at = np.array([r * math.cos(ang) + tilt[0] * y, y, r * math.sin(ang) + tilt[1] * y]) + np.array(centre)
        u = np.cross(out, (0.0, 1.0, 0.0))
        u /= np.linalg.norm(u)
        v = np.cross(u, out)
        size = rng.uniform(0.025, 0.085) if rng.uniform() > 0.08 else rng.uniform(0.11, 0.17)
        ids = []
        for k in range(5):
            b = 2 * math.pi * k / 5 + rng.uniform(-0.3, 0.3)
            ids.append(m.vert(at + (u * math.cos(b) + v * math.sin(b)) * size * rng.uniform(0.6, 1.2) + out * 0.006))
        middle = m.vert(at + out * 0.014)
        shade = rng.uniform(0.6, 1.3)
        for k in range(5):
            m.tri(middle, ids[k], ids[(k + 1) % 5], "yolk", shade, tuple(at - out))


def shard(m, centre, size, yaw, seed):
    """A curved piece of shell lying on the ground."""
    rng = np.random.RandomState(seed)
    way = np.array([math.cos(yaw), 0.0, math.sin(yaw)])
    side = np.array([-way[2], 0.0, way[0]])
    c = np.array(centre, float)
    n = 5
    ids = []
    for k in range(n):
        a = 2 * math.pi * k / n
        r = size * rng.uniform(0.6, 1.0)
        at = c + way * math.cos(a) * r + side * math.sin(a) * r * 0.7
        ids.append(m.vert(at + np.array([0.0, size * rng.uniform(0.15, 0.4), 0.0])))
    low = m.vert(c)
    for k in range(n):
        m.tri(low, ids[k], ids[(k + 1) % n], "shell", rng.uniform(0.8, 1.05), c + np.array([0.0, -1.0, 0.0]))


def rib(m, base, height, reach, yaw, thick, seed):
    """One rib: from the ground up and over in a bow."""
    rng = np.random.RandomState(seed)
    way = np.array([math.cos(yaw), 0.0, math.sin(yaw)])
    pts, radii = [], []
    for i in range(7):
        t = i / 6
        a = t * math.pi * 0.62
        at = np.array(base, float) + way * reach * (1 - math.cos(a)) + np.array([0.0, height * math.sin(a), 0.0])
        pts.append(at + rng.uniform(-0.05, 0.05, 3))
        radii.append(thick * (1.0 - 0.65 * t))
    lb.sweep(m, pts, radii, 5, "bone", tint=rng.uniform(0.85, 1.05))


# ---------------------------------------------------------------------------------------------------------
# Pieces
# ---------------------------------------------------------------------------------------------------------

def spires(seed, towers, loose=()):
    """Needles of rock: (x, z, half a, half b, height, lean x, lean z) each."""
    def build(f, p):
        for x, z, a, b, height, lx, lz in towers:
            p.monolith(x, z, a, b, height, "rock", min(height * 0.55, 8.0), (lx, lz))
        for x, z, sx, sz, sy in loose:
            p.rock(x, z, sx, sz, sy)
        return flat(seed)(f, p)
    return build


def boulders(seed, rocks):
    def build(f, p):
        for x, z, sx, sz, sy in rocks:
            p.rock(x, z, sx, sz, sy)
        return flat(seed)(f, p)
    return build


def ledges(seed, slabs):
    """Flat beds of stone, stacked in steps a walker takes: (x, z, sx, sz, steps)."""
    def build(f, p):
        rng = p.rng
        for x, z, sx, sz, steps in slabs:
            p.structure_pad(x, z, sx / 2 + 0.3, sz / 2 + 0.3)
            for k in range(steps):
                shrink = k * 0.9
                p.solid_box(x + rng.uniform(-0.1, 0.1) * k, z, sx - shrink, sz - shrink, -0.1 if k == 0 else 0.45 * k,
                            0.45 * (k + 1), "rock", bevel=0.14)
        return flat(seed)(f, p)
    return build


def great_nest(seed, radius, height, count, rocks=(), eggs=False, gap=None, feathers=2):
    """An old nest, empty: what grew in it has gone."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        p.structure_pad(0.0, 0.0, radius + 0.8, radius + 0.8)
        nest_ring(p.decor, 0.0, 0.0, radius, height, count, 0.1, seed, gap)
        for i in range(3):
            a = rng.uniform(0, 2 * math.pi)
            r = radius * rng.uniform(0.2, 0.7)
            twig(p.decor, (r * math.cos(a), 0.08, r * math.sin(a)),
                 (-r * math.cos(a + 0.6), 0.12, -r * math.sin(a + 0.6)), 0.06, rng, "shell", 0.7)
        for i in range(7 if eggs else 3):
            a = rng.uniform(0, 2 * math.pi)
            r = radius * 0.65 * math.sqrt(rng.uniform())
            shard(p.decor, (r * math.cos(a), 0.06, r * math.sin(a)), rng.uniform(0.25, 0.6), a, seed + i)
        if eggs:
            egg(p.decor, (-0.5, -0.1, 0.4), 0.42, 1.05, seed, (0.5, 0.2), 0.55)
            egg(p.decor, (0.6, -0.1, -0.5), 0.4, 1.0, seed + 1, (-0.3, 0.45), 0.4)
        for i in range(feathers):
            a = rng.uniform(0, 2 * math.pi)
            feather(p.decor, (radius * math.cos(a), 0.3, radius * math.sin(a)), rng.uniform(1.6, 2.6),
                    a + rng.uniform(-0.8, 0.8), rng.uniform(0.1, 0.8), rng.uniform(0.4, 1.0), seed + 20 + i)
        for x, z, sx, sz, sy in rocks:
            p.rock(x, z, sx, sz, sy)
        return flat(seed)(f, p)
    return build


def shells(seed):
    """What is left where one hatched long ago: two halves as high as a child and pieces all round."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        egg(p.decor, (-0.9, -0.15, 0.3), 0.75, 1.9, seed, (0.35, -0.15), 0.6)
        egg(p.decor, (1.3, -0.35, -0.8), 0.6, 1.5, seed + 1, (-0.7, 0.3), 0.45)
        for i in range(14):
            a = rng.uniform(0, 2 * math.pi)
            r = rng.uniform(0.4, 3.2)
            shard(p.decor, (r * math.cos(a), 0.04, r * math.sin(a)), rng.uniform(0.15, 0.5), a * 3, seed + i)
        nest_ring(p.decor, 0.0, 0.0, 2.6, 0.3, 60, 0.06, seed, 1.0)
        p.rock(2.9, 2.6, 1.6, 1.3, 0.8)
        p.rock(-3.2, -2.8, 1.1, 1.2, 0.6)
        return flat(seed)(f, p)
    return build


def ribcage(seed, pairs, height, reach):
    """What the young were fed: the chest of something large, picked clean."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        length = (pairs - 1) * 1.8
        p.structure_pad(0.0, 0.0, reach + 1.0, length / 2 + 1.0)
        for i in range(pairs):
            z = -length / 2 + i * 1.8
            size = 1.0 - 0.35 * abs(i - (pairs - 1) / 2) / max(pairs - 1, 1)
            p.solid_box(0.0, z, 0.9, 1.0, -0.1, 0.55 * size, "bone", bevel=0.16)
            for s in (-1, 1):
                if (i * 2 + s + seed) % 7 == 0:
                    continue
                rib(p.decor, (s * 0.35, 0.3, z), height * size * rng.uniform(0.85, 1.05), reach * size,
                    0.0 if s > 0 else math.pi, 0.17 * size, seed + i * 3 + s)
        # A few fallen.
        for i in range(3):
            a = rng.uniform(0, 2 * math.pi)
            at = (rng.uniform(-reach, reach), 0.08, rng.uniform(-length / 2, length / 2))
            twig(p.decor, at, (at[0] + 2.2 * math.cos(a), 0.1, at[2] + 2.2 * math.sin(a)), 0.13, rng, "bone", 0.9)
        return flat(seed)(f, p)
    return build


def skull(seed):
    """A long skull half sunk: a crest, two dark sockets and a beak of bone."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        p.structure_pad(0.0, 0.0, 2.6, 2.0)
        p.solid_box(-0.6, 0.0, 2.2, 1.7, -0.15, 1.15, "bone", bevel=0.4)
        p.solid_box(0.95, 0.0, 1.3, 1.1, -0.15, 0.7, "bone", bevel=0.25)
        for s in (-1, 1):
            lb.icosphere(p.decor, (0.05, 0.78, s * 0.84), 0.34, "twig", rng, 0.8, 0.05, tint=0.25)
            lb.sweep(p.decor, [(-1.2, 1.0, s * 0.6), (-2.0, 1.5, s * 0.8), (-2.9, 1.55, s * 0.7)], [0.22, 0.13, 0.03], 5,
                     "bone")
        lb.sweep(p.decor, [(1.4, 0.55, 0.0), (2.3, 0.42, 0.0), (3.1, 0.02, 0.0)], [0.34, 0.2, 0.02], 5, "bone")
        p.rock(-3.0, 2.4, 1.2, 1.0, 0.5)
        return flat(seed)(f, p)
    return build


def plumes(seed, count, spread, lying):
    """Great feathers, standing in cracks of the rock or lying where they fell."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for i in range(count):
            a = rng.uniform(0, 2 * math.pi)
            r = spread * math.sqrt(rng.uniform(0.05, 1.0))
            x, z = r * math.cos(a), r * math.sin(a)
            if lying:
                feather(p.decor, (x, 0.08, z), rng.uniform(1.4, 3.0), rng.uniform(0, 2 * math.pi), 0.08,
                        rng.uniform(0.02, 0.18), seed + i)
            else:
                feather(p.decor, (x, -0.2, z), rng.uniform(2.8, 4.6), a + rng.uniform(-0.5, 0.5), rng.uniform(0.85, 1.35),
                        rng.uniform(0.3, 0.9), seed + i)
        if not lying:
            p.rock(0.3, -0.2, 1.3, 1.1, 0.55)
        return flat(seed)(f, p)
    return build


def snag(seed, trunks):
    """A tree bent flat by a wind that has not let up since, its roots wrapped round a stone:
    (x, z, height, lean x, lean z)."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for n, (x, z, height, lx, lz) in enumerate(trunks):
            p.structure_pad(x, z, 0.6, 0.6)
            p.solid_box(x, z, 0.8, 0.8, -0.1, 1.5, "rock", bevel=0.2)
            long = math.hypot(lx, lz)
            wind = (lx / long, lz / long)
            girth = 0.13 * height ** 0.55
            axis = [(x, 1.4, z), (x - lx * 0.08, height * 0.46 + 0.5, z - lz * 0.08),
                    (x + lx * 0.14, height * 0.7 + 0.35, z + lz * 0.14), (x + lx * 0.46, height * 0.86 + 0.25, z + lz * 0.46),
                    (x + lx * 0.82, height * 0.93 + 0.2, z + lz * 0.82)]
            first = np.random.RandomState(seed + n + 7000).uniform(0, 6.28)  # where wind_tree starts its strands
            roots = []
            for k in range(3):
                a = first + 2 * math.pi * k / 3
                roots.append(storm_land.gripping(x, z, a, rng, girth))
            drawn = lb.Mesh()
            storm_land.wind_tree(drawn, seed + n, axis, girth, wind, height, roots)
            # Lesser roots over the faces the great ones leave bare.
            for k in range(2):
                path = storm_land.gripping(x, z, first + 2 * math.pi * (k + 0.5) / 3, rng, girth * 0.55)
                tk.tube(drawn, path[::-1], [girth * 0.34, girth * 0.3, girth * 0.24, girth * 0.06], seed + 90 + k, 4,
                        tk.BARK, 0.15, cap0=None, step=2.0)
            moved = {}
            for i in range(len(drawn.f)):
                p.decor.take(drawn, i, moved)
            # The rock they hold: broken stones leaned against the block and heaped round it, so that it reads as an
            # outcrop and not as a post. They hug its faces: none stands far enough out to be walked through.
            for k in range(4):
                a = math.pi / 2 * k + rng.uniform(-0.15, 0.15)
                high = rng.uniform(0.5, 1.15) if k % 2 else rng.uniform(0.35, 0.6)
                storm_land.chunk(p.decor, (x + 0.47 * math.cos(a), high * 0.4, z + 0.47 * math.sin(a)),
                                 (rng.uniform(0.26, 0.38), high, rng.uniform(0.5, 0.75)), rng, "rock", -a,
                                 rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), 1.6, 2)
            for k in range(5):
                a = first + 2 * math.pi * k / 5 + rng.uniform(-0.3, 0.3)
                size = rng.uniform(0.28, 0.48)
                storm_land.chunk(p.decor, (x + 0.86 * math.cos(a), size * 0.14, z + 0.86 * math.sin(a)),
                                 (size, size * 0.55, size * 0.75), rng, "rock", a + rng.uniform(-0.3, 0.3),
                                 rng.uniform(-0.25, 0.25), rng.uniform(-0.25, 0.25), 1.6, 1)
        return flat(seed)(f, p)
    return build


def perch(seed, posts, beam=False):
    """What the ancients raised here: pillars something heavy has sat on since, one of them with its lintel."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for x, z, size, height, whole in posts:
            p.structure_pad(x, z, size / 2 + 0.7, size / 2 + 0.7)
            p.solid_box(x, z, size, size, -0.1, height, "native_stone", bevel=0.14, worn=not whole)
            # Claw scores near the top.
            for i in range(3):
                off = -0.3 + 0.28 * i
                top = height - 0.25
                lb.sweep(p.decor, [(x + off, top, z + size / 2 + 0.03), (x + off + 0.3, top - 0.9, z + size / 2 + 0.02)],
                         [0.04, 0.015], 4, "shell", tint=0.8)
        if beam:
            x0, x1 = posts[0][0], posts[1][0]
            height = min(posts[0][3], posts[1][3])
            p.solid_box((x0 + x1) / 2, posts[0][1], abs(x1 - x0) + 1.4, 1.2, height, height + 0.9, "native_stone",
                        bevel=0.12)
        lb.rubble(p, 0.0, 2.6, 3, 3.5, 2.0, 0.6, 1.2, 0.7)
        nest_ring(p.decor, posts[0][0], posts[0][1], posts[0][2] * 0.9, 0.3, 40, 0.06, seed)
        feather(p.decor, (rng.uniform(-2, 2), 0.06, rng.uniform(1.5, 3.0)), 2.0, rng.uniform(0, 6.0), 0.05, 0.05, seed)
        return flat(seed)(f, p)
    return build


def mother_pillar(seed):
    """The landmark: a pillar of rock far over everything, a nest as wide as a house on its head."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        p.monolith(0.0, 0.0, 5.2, 4.6, 30.0, "rock", 9.0, (1.2, -0.6))
        p.monolith(-6.4, 3.8, 2.0, 1.8, 17.0, "rock", 8.0, (-0.8, 0.4))
        p.monolith(5.8, 5.4, 1.5, 1.6, 11.0, "rock", 6.0, (0.5, 0.6))
        for x, z, sx, sz, sy in ((8.4, -7.0, 3.0, 2.6, 1.8), (-9.0, -8.0, 2.4, 2.8, 1.4), (-3.0, 10.0, 2.2, 1.8, 1.1)):
            p.rock(x, z, sx, sz, sy)

        def crown(f2, h):
            nest = lb.Mesh()
            nest_ring(nest, 0.0, 0.0, 4.6, 1.8, 420, 0.22, seed)
            for i in range(9):
                a = rng.uniform(0, 2 * math.pi)
                feather(nest, (4.4 * math.cos(a), 0.9, 4.4 * math.sin(a)), rng.uniform(3.0, 5.0), a, rng.uniform(-0.2, 0.7),
                        rng.uniform(0.5, 1.2), seed + i)
            # Not solid: its rim overhangs open ground, and whoever sat on it would be out of every enemy's reach.
            storm_land.move(p.decor, nest, (1.2, 29.2, -0.6))

        p.late.append(crown)
        return flat(seed)(f, p)
    return build


def column(seed):
    """A stack of rock that stands alone in the drop by the landing, a nest overhanging its head: placed with its foot
    at the floor of the gullies."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        storm_land.pillar(p, 0.0, 0.0, 4.2, 3.8, 23.0, seed, 7.0, 0.62, (0.9, -0.5), bed=2.4)
        storm_land.pillar(p, 4.4, 2.6, 1.8, 1.5, 13.0, seed + 3, 5.0, 0.55, (0.8, 0.5), bed=1.6)
        storm_land.pillar(p, -4.2, -3.2, 1.3, 1.4, 8.0, seed + 5, 4.0, 0.6, (-0.5, -0.3), bed=1.3)

        def crown(f2, h):
            nest = lb.Mesh()
            nest_ring(nest, 0.0, 0.0, 4.2, 1.7, 400, 0.22, seed)
            for i in range(11):
                a = i / 11 * 2 * math.pi + rng.uniform(-0.2, 0.2)
                feather(nest, (4.0 * math.cos(a), 0.8, 4.0 * math.sin(a)), rng.uniform(2.6, 4.4), a, rng.uniform(-0.4, 0.4),
                        rng.uniform(0.7, 1.4), seed + i)
            storm_land.move(p.decor, nest, (0.9, 22.5, -0.5))  # not solid, like the mother's

        p.late.append(crown)
        return flat(seed)(f, p)
    return build


def catalogue():
    add = lb.add

    def piece(pid, size, weight, tags, build):
        add("sr_" + pid, size, weight, tags, build, None)

    # --- the landmark and the needles of rock ---
    piece("mother_3x3_a", (3, 3), 1.0, ["storm_mother"], mother_pillar(5101))
    piece("column_2x2_a", (2, 2), 1.0, ["storm_column"], column(5102))
    piece("spire_1x1_a", (1, 1), 1.0, ["storm_spire"],
          spires(5111, [(0.0, 0.0, 1.7, 1.5, 15.0, 0.9, -0.3)], [(2.8, 2.4, 1.4, 1.2, 0.8)]))
    piece("spire_1x1_b", (1, 1), 1.0, ["storm_spire"],
          spires(5112, [(-1.0, 0.6, 1.5, 1.7, 11.0, -0.7, 0.4), (2.0, -1.6, 1.0, 1.0, 7.0, 0.4, -0.3)]))
    piece("spire_2x2_a", (2, 2), 1.0, ["storm_spire"],
          spires(5113, [(-3.0, -1.0, 2.6, 2.4, 24.0, -1.4, -0.4), (2.8, 2.0, 2.0, 2.2, 16.0, 1.0, 0.8),
                        (3.6, -4.4, 1.2, 1.3, 9.0, 0.5, -0.6)], [(-5.6, 5.0, 2.2, 1.9, 1.2)]))
    # --- boulders and beds of stone: cover, and somewhere to look down from ---
    piece("boulders_1x1_a", (1, 1), 1.0, ["storm_rock"],
          boulders(5121, [(-1.6, 0.8, 2.8, 2.4, 1.7), (1.4, -1.4, 1.7, 1.6, 1.0), (1.9, 1.9, 1.1, 1.0, 0.45)]))
    piece("boulders_1x1_b", (1, 1), 1.0, ["storm_rock"],
          boulders(5122, [(0.4, 0.2, 3.6, 2.2, 2.3), (-2.4, -2.0, 1.4, 1.3, 0.7)]))
    piece("boulders_2x2_a", (2, 2), 1.0, ["storm_rock"],
          boulders(5123, [(-4.0, -3.0, 3.4, 3.0, 2.6), (-0.6, -4.6, 2.0, 1.8, 1.0), (3.8, 1.6, 3.0, 2.6, 1.9),
                          (1.4, 5.0, 1.6, 1.4, 0.45), (-5.0, 4.2, 1.8, 2.0, 0.9)]))
    piece("ledge_1x1_a", (1, 1), 1.0, ["storm_rock"], ledges(5131, [(0.0, 0.0, 5.6, 4.0, 3)]))
    piece("ledge_2x2_a", (2, 2), 1.0, ["storm_rock"],
          ledges(5132, [(-3.2, -1.0, 6.0, 5.0, 3), (3.8, 3.0, 4.4, 4.0, 2), (3.0, -5.0, 3.0, 2.6, 1)]))
    # --- what has lived here ---
    piece("nest_1x1_a", (1, 1), 1.0, ["storm_nest"], great_nest(5141, 2.6, 0.6, 130, eggs=False, gap=2.2, feathers=1))
    piece("nest_2x2_a", (2, 2), 1.0, ["storm_nest"],
          great_nest(5142, 4.4, 1.0, 300, ((6.4, -5.0, 2.2, 2.0, 1.2), (-6.6, 5.4, 1.8, 1.6, 0.8)), eggs=True, feathers=4))
    piece("shells_1x1_a", (1, 1), 1.0, ["storm_nest"], shells(5143))
    piece("ribs_2x2_a", (2, 2), 1.0, ["storm_bones"], ribcage(5151, 6, 4.2, 2.8))
    piece("ribs_1x1_a", (1, 1), 1.0, ["storm_bones"], ribcage(5152, 4, 2.4, 1.7))
    piece("skull_1x1_a", (1, 1), 1.0, ["storm_bones"], skull(5153))
    piece("plumes_1x1_a", (1, 1), 1.0, ["storm_small"], plumes(5161, 4, 1.8, False))
    piece("plumes_1x1_b", (1, 1), 1.0, ["storm_small"], plumes(5162, 7, 3.6, True))
    piece("snag_1x1_a", (1, 1), 1.0, ["storm_snag"], snag(5171, [(0.0, 0.0, 5.5, 3.6, 1.2)]))
    piece("snag_1x1_b", (1, 1), 1.0, ["storm_snag"], snag(5172, [(-1.6, 1.0, 4.0, 2.6, 0.9), (2.0, -1.8, 2.8, 2.0, 0.6)]))
    # --- the ancients ---
    piece("perch_1x1_a", (1, 1), 1.0, ["storm_ancient"], perch(5181, [(0.0, -0.4, 2.0, 6.5, False)]))
    piece("perch_2x2_a", (2, 2), 1.0, ["storm_ancient"],
          perch(5182, [(-3.4, 0.0, 1.9, 7.0, True), (3.4, 0.0, 1.9, 7.0, True)], beam=True))
    piece("perch_2x2_b", (2, 2), 1.0, ["storm_ancient"],
          perch(5183, [(-4.0, -3.0, 2.2, 9.0, False), (2.6, -4.2, 1.8, 4.0, False), (4.4, 3.0, 2.0, 2.0, False),
                       (-2.0, 4.4, 1.6, 1.2, False)]))


    storm_land.catalogue(sys.modules[__name__], piece)


# ---------------------------------------------------------------------------------------------------------
# Scatter: what lies about between the pieces
# ---------------------------------------------------------------------------------------------------------

def down_tuft(seed, count, radius):
    rng = np.random.RandomState(seed)
    m = lb.Mesh()
    for _ in range(count):
        x, z = rng.uniform(-radius, radius, 2)
        a = rng.uniform(0, 2 * math.pi)
        length = rng.uniform(0.12, 0.3)
        base = m.vert((x, 0.01, z))
        tip = m.vert((x + length * math.cos(a), rng.uniform(0.03, 0.18), z + length * math.sin(a)))
        side = m.vert((x + length * 0.5 * math.cos(a + 0.5), rng.uniform(0.02, 0.12), z + length * 0.5 * math.sin(a + 0.5)))
        m.tri(base, side, tip, "down", rng.uniform(0.8, 1.2))
    return m


def dry_tuft(seed, dark, light, blades=9, height=0.34):
    rng = np.random.RandomState(seed)
    m = lb.Mesh()
    for _ in range(blades):
        base = (rng.uniform(-0.1, 0.1), 0.0, rng.uniform(-0.1, 0.1))
        lb.blade(m, base, rng.uniform(0.6, 1.0) * height, 0.02, rng.uniform(0, 6.28), rng.uniform(0.4, 0.9), "scatter",
                 dark, light)
    return m


def small_feather(seed, length):
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    way = np.array([1.0, 0.0, 0.0])
    side = np.array([0.0, 0.0, 1.0])
    root = m.vert((-length / 2, 0.02, 0.0))
    tip = m.vert(way * length / 2 + np.array([0.0, 0.06, 0.0]))
    for s in (-1.0, 1.0):
        mid = m.vert(side * s * length * 0.14 + np.array([rng.uniform(-0.05, 0.1), 0.035, 0.0]))
        m.tri(root, mid, tip, "down", 0.8 if s > 0 else 1.0)
    return m


def shard_heap(seed, count):
    rng = np.random.RandomState(seed)
    m = lb.Mesh()
    for i in range(count):
        shard(m, (rng.uniform(-0.3, 0.3), 0.01, rng.uniform(-0.3, 0.3)), rng.uniform(0.08, 0.18), rng.uniform(0, 6.0),
              seed + i)
    return m


def stick_pile(seed, count, radius, height):
    rng = np.random.RandomState(seed)
    m = lb.Mesh()
    for _ in range(count):
        a, b = rng.uniform(-radius, radius, 2), rng.uniform(-radius, radius, 2)
        twig(m, (a[0], rng.uniform(0.02, height), a[1]), (b[0], rng.uniform(0.02, height), b[1]), 0.025, rng)
    return m


def bone_bits(seed, count):
    rng = np.random.RandomState(seed)
    m = lb.Mesh()
    for _ in range(count):
        x, z, a = rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), rng.uniform(0, 6.28)
        length = rng.uniform(0.15, 0.4)
        lb.sweep(m, [(x, 0.03, z), (x + length * math.cos(a), 0.04, z + length * math.sin(a))], [0.035, 0.02], 4, "bone")
    return m


def dimmed(m, by):
    m.col = [tuple(c * by for c in col) for col in m.col]
    return m


def baked(m):
    """The game draws the scatter by its vertex colours alone: the colour of each material goes into them."""
    colours = {**lb.MATERIALS, **MATERIALS}
    done = set()
    for face, name in zip(m.f, m.mat):
        if name != "scatter":
            for v in face:
                if v not in done:
                    done.add(v)
                    m.col[v] = tuple(min(a * b, 1.0) for a, b in zip(m.col[v], colours[name][0]))
    m.mat = ["scatter"] * len(m.mat)
    return m


SCATTER = {
    "flower": [
        ("down_a", lambda: baked(dimmed(down_tuft(61, 9, 0.22), 0.28))),
        ("tuft_grey", lambda: dry_tuft(63, (0.05, 0.055, 0.06), (0.2, 0.22, 0.24))),
        ("tuft_straw", lambda: dry_tuft(64, (0.09, 0.08, 0.055), (0.36, 0.3, 0.18), 11, 0.42)),
        ("feather_a", lambda: baked(dimmed(small_feather(91, 0.55), 0.34))),
        ("feather_b", lambda: baked(dimmed(small_feather(92, 0.38), 0.24))),
        ("shell_bits", lambda: baked(dimmed(shard_heap(93, 4), 0.38))),
    ],
    "bush": [
        ("sticks_a", lambda: baked(dimmed(stick_pile(71, 16, 0.55, 0.3), 0.36))),
        ("sticks_b", lambda: baked(dimmed(stick_pile(72, 10, 0.4, 0.45), 0.36))),
        ("thorn", lambda: lb.shrub(73, 16, 0.55, 0.55, 1, (0.035, 0.04, 0.045), (0.09, 0.11, 0.12),
                                   bark=(0.045, 0.04, 0.038), leaf_size=(0.03, 0.06), dead=0.85)),
    ],
    "pebble": [
        ("stones_a", lambda: lb.pebbles(81, 3, 0.09, 0.17, (0.075, 0.085, 0.11))),
        ("stones_b", lambda: lb.pebbles(82, 2, 0.12, 0.22, (0.1, 0.11, 0.14))),
    ],
    "debris": [
        ("bone_bits", lambda: baked(dimmed(bone_bits(94, 3), 0.3))),
    ],
}


# ---------------------------------------------------------------------------------------------------------
# The far scenery: pillars standing out of the storm, kilometres off
# ---------------------------------------------------------------------------------------------------------

def vista_pillars(seed, stacks, spread, tall):
    """Pillars of rock out of the cloud, with a flat head and on some of them a ragged nest."""
    rng = np.random.RandomState(seed)
    m = lb.Mesh()
    for k in range(stacks):
        x = (k - (stacks - 1) / 2) * spread + rng.uniform(-0.25, 0.25) * spread
        z = rng.uniform(-0.6, 0.6) * spread
        top = rng.uniform(0.45, 1.0) * tall
        half = rng.uniform(0.16, 0.3) * spread
        lb.rock_mass(m, x, z, -28.0, top, half, half * 0.85, half * 0.62, half * 0.55, seed + k, "rock",
                     (rng.uniform(-0.1, 0.1) * half, rng.uniform(-0.1, 0.1) * half))
        if k % 2 == 0:
            for i in range(46):
                a = rng.uniform(0, 2 * math.pi)
                r = half * rng.uniform(0.4, 0.95)
                y = top * rng.uniform(0.9, 0.97)
                a2 = a + rng.uniform(0.3, 0.9)
                lb.sweep(m, [(x + r * math.cos(a), y, z + r * math.sin(a)),
                             (x + r * 1.1 * math.cos(a2), y + rng.uniform(-6, 9), z + r * 1.1 * math.sin(a2))],
                         [half * 0.05, half * 0.015], 3, "twig", tint=0.7)
    return m


def far_nest(m, rng, x, y, z, radius, sticks=60):
    """A ragged ring of whole tree trunks on a head of rock, seen from a long way off."""
    for _ in range(sticks):
        a = rng.uniform(0, 2 * math.pi)
        r = radius * rng.uniform(0.55, 1.05)
        a2 = a + rng.uniform(0.5, 1.2)
        low = y + rng.uniform(-0.1, 0.28) * radius
        lb.sweep(m, [(x + r * math.cos(a), low, z + r * math.sin(a)),
                     (x + r * 1.15 * math.cos(a2), low + rng.uniform(-0.3, 0.42) * radius, z + r * 1.15 * math.sin(a2))],
                 [radius * 0.075, radius * 0.02], 3, "twig", tint=rng.uniform(0.55, 0.85))


def vista_headland():
    """A piece of the shelves that the sea has cut off: broad beds, a flat head, towers of rock at one end."""
    m = lb.Mesh()
    storm_land.bedded(m, 0.0, 0.0, -28.0, 62.0, 210.0, 105.0, 176.0, 82.0, 521, 15.0)
    storm_land.bedded(m, -52.0, -6.0, 60.0, 96.0, 104.0, 60.0, 84.0, 46.0, 522, 11.0)
    storm_land.bedded(m, -96.0, 4.0, 94.0, 148.0, 26.0, 22.0, 15.0, 13.0, 523, 12.0, (6.0, 0.0))
    storm_land.bedded(m, -48.0, -20.0, 94.0, 124.0, 18.0, 16.0, 11.0, 9.0, 524, 9.0)
    storm_land.bedded(m, 262.0, 30.0, -28.0, 48.0, 34.0, 28.0, 19.0, 17.0, 525, 14.0, (9.0, -4.0))
    return m


def vista_nest_stacks():
    """Slender stacks that bend with the wind, each with a nest as wide as a house on its head."""
    rng = np.random.RandomState(53)
    m = lb.Mesh()
    for k, (x, z, top, half) in enumerate(((-130.0, 30.0, 190.0, 21.0), (0.0, -10.0, 262.0, 27.0),
                                           (96.0, 46.0, 126.0, 17.0), (190.0, -30.0, 82.0, 14.0))):
        lean = (-top * 0.07, rng.uniform(-6.0, 6.0))
        storm_land.bedded(m, x, z, -28.0, top * 0.55, half * 1.5, half * 1.4, half * 0.72, half * 0.68, 531 + k, 16.0,
                          (lean[0] * 0.4, 0.0))
        storm_land.bedded(m, x + lean[0] * 0.4, z, top * 0.55 - 3.0, top, half * 0.74, half * 0.7, half * 1.05,
                          half * 0.95, 541 + k, 13.0, (lean[0] * 0.6, lean[1]))
        if k != 3:
            far_nest(m, rng, x + lean[0], top + 2.0, z + lean[1], half * 1.6)
    return m


def vista_tower():
    """A watch tower of the ancients, broken off, standing in the cloud on a stub of rock; a nest has taken its head."""
    rng = np.random.RandomState(54)
    m = lb.Mesh()
    storm_land.bedded(m, 0.0, 0.0, -28.0, 34.0, 70.0, 58.0, 52.0, 44.0, 551, 14.0)
    y, half = 32.0, 30.0
    for k in range(6):
        tall = 34.0 - k * 2.5
        for part, (h, wide, shade) in enumerate(((tall * 0.86, 1.0, 1.0), (tall * 0.14, 1.16, 1.14))):
            rings = [[(sx * half * wide * (1.0 - 0.05 * end), y + h * end, sz * half * wide * (1.0 - 0.05 * end))
                      for sx, sz in ((1, 0.42), (0.42, 1), (-0.42, 1), (-1, 0.42), (-1, -0.42), (-0.42, -1),
                                     (0.42, -1), (1, -0.42))] for end in (0, 1)]
            lb.loft(m, rings, "rock", rng, shade)
            y += h
        half *= 0.86
    # What is left of the head: two walls of it, unevenly broken.
    for x, z, h in ((-half * 0.7, 0.0, 52.0), (half * 0.6, -half * 0.3, 27.0)):
        storm_land.bedded(m, x, z, y - 2.0, y + h, 6.0, half * 0.75, 2.5, half * 0.3, 552 + int(h), 9.0)
    far_nest(m, rng, half * 0.15, y + 3.0, half * 0.1, half * 1.5, 80)
    return m


def vista_skerry():
    """Ribs of something the size of a hill, curving out of the cloud off a low skerry."""
    rng = np.random.RandomState(55)
    m = lb.Mesh()
    storm_land.bedded(m, 0.0, 0.0, -28.0, 18.0, 190.0, 54.0, 160.0, 40.0, 561, 10.0)
    for i, x in enumerate((-116.0, -62.0, -6.0, 52.0, 108.0)):
        size = 1.0 - 0.13 * abs(i - 1.6)
        for side in (-1.0, 1.0):
            if i == 3 and side > 0:
                continue
            lb.sweep(m, [(x, 4.0, side * 38.0), (x - 6.0, 78.0 * size, side * 66.0 * size),
                         (x - 16.0, 140.0 * size, side * 42.0 * size), (x - 26.0, 158.0 * size, side * 8.0)],
                     [8.0 * size, 6.5 * size, 4.6 * size, 1.4], 6, "bone", tint=rng.uniform(0.62, 0.82))
    lb.sweep(m, [(-168.0, 10.0, 0.0), (-60.0, 30.0, 4.0), (60.0, 26.0, -3.0), (170.0, 8.0, 0.0)], [9.0, 14.0, 12.0, 4.0],
             7, "bone", tint=0.7)
    return m


def vista_causeway():
    """A road of the ancients over the sea of cloud: piers, a few spans still on them, and the rest gone."""
    rng = np.random.RandomState(56)
    m = lb.Mesh()
    for k in range(8):
        x = (k - 3.5) * 74.0
        top = 96.0 if k not in (2, 6) else (52.0 if k == 2 else 30.0)
        for h0, h1, wide in ((-28.0, top * 0.82, 1.0), (top * 0.82, top, 1.34)):
            lb.loft(m, [[(x + sx * 9.0 * wide, y, sz * 15.0 * wide) for sx, sz in ((1, 1), (-1, 1), (-1, -1), (1, -1))]
                        for y in (h0, h1)], "rock", rng, 1.0 if wide == 1.0 else 1.12)
        if k in (0, 3, 4):
            storm_land.stone_rib(m, [(x + 6.0, top + 4.0, 0.0), (x + 37.0, top + 10.0, 0.0), (x + 68.0, top + 4.0, 0.0)],
                                 [8.0, 5.0, 8.0], [14.0, 13.0, 14.0], rng)
        elif k in (1, 5):
            storm_land.stone_rib(m, [(x + 6.0, top + 4.0, 0.0), (x + 30.0, top + 6.0, 2.0)], [8.0, 2.0], [14.0, 7.0], rng)
    return m


VISTA = [
    ("headland", vista_headland, {"min_distance": 620, "max_distance": 1700, "count": [1, 2]}),
    ("nest_stacks", vista_nest_stacks, {"min_distance": 500, "max_distance": 1200, "count": [1, 2]}),
    ("tower", vista_tower, {"min_distance": 700, "max_distance": 1600, "count": [1, 1]}),
    ("skerry_ribs", vista_skerry, {"min_distance": 560, "max_distance": 1400, "count": [1, 1]}),
    ("causeway", vista_causeway, {"min_distance": 900, "max_distance": 2000, "count": [1, 1]}),
    ("pillar_great", lambda: vista_pillars(41, 1, 260.0, 420.0),
     {"min_distance": 650, "max_distance": 1300, "count": [1, 1]}),
    ("pillars_a", lambda: vista_pillars(42, 4, 110.0, 190.0), {"min_distance": 560, "max_distance": 1500, "count": [3, 4]}),
    ("pillars_b", lambda: vista_pillars(43, 3, 170.0, 300.0), {"min_distance": 1100, "max_distance": 2600, "count": [2, 3]}),
    ("pillars_far", lambda: vista_pillars(44, 6, 260.0, 380.0), {"min_distance": 2200, "max_distance": 3600, "count": [2, 3]}),
]


# ---------------------------------------------------------------------------------------------------------
# The clutches
# ---------------------------------------------------------------------------------------------------------

def clutch(broken):
    """A nest with its eggs, or what is left of it."""
    rng = np.random.RandomState(7001)
    m = lb.Mesh()
    nest_ring(m, 0.0, 0.0, 2.2, 0.85 if not broken else 0.55, 340, 0.105, 7002, None if not broken else 0.7)
    nest_ring(m, 0.0, 0.0, 1.7, 0.4, 120, 0.07, 7003, None if not broken else 0.7)
    # The big ones as high as a hero's chest or more; the last is long since empty.
    spots = [(-0.1, -0.05, 0.72, 2.05), (1.05, 0.4, 0.52, 1.38), (-0.98, 0.6, 0.6, 1.68), (-0.45, -1.0, 0.42, 1.1),
             (0.72, -0.86, 0.36, 0.9), (0.2, 1.05, 0.5, 1.25)]
    # Warm as old bone, so that a clutch is told from stone and dead wood at a glance.
    warm = (1.08, 0.9, 0.64)
    for i, (x, z, r, h) in enumerate(spots):
        tilt = (x * 0.24, z * 0.24)
        if not broken and i < len(spots) - 1:
            egg(m, (x, -0.04, z), r, h, 7010 + i, tilt, speckle=0.5, hue=warm)
            continue
        egg(m, (x, -0.08, z), r, h, 7010 + i, tilt, rng.uniform(0.3, 0.45), speckle=0.5, hue=warm)
        for k in range(4):
            a = rng.uniform(0, 2 * math.pi)
            d = rng.uniform(0.3, 1.2)
            shard(m, (x + d * math.cos(a), 0.09, z + d * math.sin(a)), rng.uniform(0.2, 0.5), a, 7030 + i * 5 + k)
    if broken:
        # What ran out of them, dark on the litter.
        centre = m.vert((0.0, 0.075, 0.0))
        ring = []
        for k in range(14):
            a = 2 * math.pi * k / 14
            r = rng.uniform(0.7, 1.6)
            ring.append(m.vert((r * math.cos(a), 0.05, r * math.sin(a))))
        for k in range(14):
            m.tri(centre, ring[k], ring[(k + 1) % 14], "yolk", 1.0, (0.0, -1.0, 0.0))
    for i in range(5):
        a = rng.uniform(0, 2 * math.pi)
        feather(m, (1.9 * math.cos(a), 0.3, 1.9 * math.sin(a)), rng.uniform(0.9, 1.6), a + rng.uniform(-1, 1),
                rng.uniform(0.0, 0.7), rng.uniform(0.3, 0.9), 7050 + i)
    return m


def export_clutches(out_dir, materials):
    folder = os.path.join(out_dir, "clutch")
    os.makedirs(folder, exist_ok=True)
    for name, broken in (("clutch", False), ("broken", True)):
        m = clutch(broken)
        lime_weather(m, lambda x, z: 0.0, 7100)
        lb._clear_scene()
        obj = lb.mesh_object(name, m, materials)
        lb.export_objects(os.path.join(folder, name + ".glb"), [obj])
        print("[clutch] %-8s %5d tris" % (name, m.tris()))


# ---------------------------------------------------------------------------------------------------------
# What the mother of the clutches wears (mods/core/storm_clutches.gd): she is a wisp grown huge, so these are cut
# to the wisp's size and grow with her
# ---------------------------------------------------------------------------------------------------------

def mother_wing(side, seed):
    """One wing, its shoulder at the origin: an arm of bone out and a little up, long dark flight feathers trailing
    from it, longest at the tip."""
    rng = np.random.RandomState(seed)
    m = lb.Mesh()
    arm = [(0.0, 0.0, 0.0), (side * 0.34, 0.2, -0.08), (side * 0.72, 0.3, -0.02), (side * 1.12, 0.22, 0.16)]
    lb.sweep(m, arm, [0.075, 0.06, 0.042, 0.015], 5, "twig", tint=0.55)
    outward = 0.0 if side > 0 else math.pi
    back = math.pi / 2

    def along(t):
        k = min(int(t * 3), 2)
        u = t * 3 - k
        return np.array(arm[k]) * (1 - u) + np.array(arm[k + 1]) * u

    for i in range(17):
        t = i / 16.0
        # From straight back at the shoulder to nearly straight out at the tip.
        yaw = back + (outward - back) * t ** 1.6 * 0.92
        length = 0.42 + 0.62 * t + 0.1 * math.sin(math.pi * t) + rng.uniform(-0.05, 0.05)
        root = along(t) + np.array([0.0, -0.012 * (i % 3), 0.02])
        feather(m, root, length, yaw, -0.06, 0.22 + 0.1 * t, seed + 10 + i, tone=0.5 + 0.2 * rng.uniform() + 0.3 * t ** 3)
    for i in range(9):
        t = i / 9.0 + 0.04
        yaw = back + (outward - back) * t * 0.5
        feather(m, along(t) + np.array([0.0, 0.035, 0.0]), 0.26 + 0.12 * t, yaw, 0.04, 0.25, seed + 60 + i, tone=0.75)
    return m


def plume(m, root, way, out, length, width, mat, tone=1.0):
    """One feather of the body: a narrow leaf from `root` along `way`, lifted off the body along `out`."""
    root, way, out = (np.array(v, float) for v in (root, way, out))
    way = way / np.linalg.norm(way)
    side = np.cross(way, out)
    side = side / max(np.linalg.norm(side), 1e-6)
    middle = root + way * length * 0.45 + out * length * 0.12
    a = m.vert(root)
    b = m.vert(middle + side * width)
    c = m.vert(root + way * length + out * length * 0.16)
    d = m.vert(middle - side * width)
    m.tri(a, b, c, mat, tone)
    m.tri(a, c, d, mat, tone)


def coat(m, spine, radii, mat, rows, around, length, width, seed, tone=(0.8, 1.25)):
    """Rows of feathers lying backwards over a body given as a line with a radius at each of its points."""
    rng = np.random.RandomState(seed)
    pts = [np.array(p, float) for p in spine]
    for row in range(rows):
        t = (row + 0.5) / rows * (len(pts) - 1)
        k = min(int(t), len(pts) - 2)
        u = t - k
        centre = pts[k] * (1 - u) + pts[k + 1] * u
        radius = radii[k] * (1 - u) + radii[k + 1] * u
        # The line runs from the head to the tail: feathers point the same way.
        back = pts[k + 1] - pts[k]
        back = back / np.linalg.norm(back)
        right = np.array([1.0, 0.0, 0.0])
        up = np.cross(back, right)
        up = up / np.linalg.norm(up)
        for i in range(around):
            a = (i + 0.5 * (row % 2) + rng.uniform(-0.15, 0.15)) / around * math.tau
            out = right * math.cos(a) + up * math.sin(a)
            plume(m, centre + out * radius * 0.94, back, out, length * rng.uniform(0.8, 1.25), width, mat,
                  rng.uniform(*tone))


def mother_body(seed):
    """Her whole body but the wings, facing -z, its lowest talon near y 0: a deep feathered chest, a ruff of pale
    plumes, a long hooked beak held open, a crown of bone, hanging talons and a tail of long feathers."""
    rng = np.random.RandomState(seed)
    m = lb.Mesh()
    # From the neck to the tail.
    spine = [(0.0, 2.55, -0.8), (0.0, 2.15, -0.45), (0.0, 1.75, 0.2), (0.0, 1.45, 0.95), (0.0, 1.35, 1.45)]
    radii = [0.34, 0.74, 0.68, 0.34, 0.1]
    lb.sweep(m, spine, radii, 9, "pelt", tint=0.75)
    coat(m, spine, radii, "pelt", 13, 13, 0.62, 0.13, seed + 1)
    neck = [(0.0, 2.35, -0.65), (0.0, 2.82, -0.98), (0.0, 2.98, -1.38)]
    lb.sweep(m, neck, [0.38, 0.24, 0.22], 7, "pelt", tint=0.8)
    coat(m, neck[::-1], [0.22, 0.24, 0.38], "pelt", 4, 10, 0.34, 0.08, seed + 2)
    # The ruff: two collars of pale plumes round the root of the neck.
    for ring, (at, radius, length) in enumerate((((0.0, 2.42, -0.72), 0.36, 0.95), ((0.0, 2.64, -0.88), 0.27, 0.6))):
        axis = np.array([0.0, 0.62, -0.78])
        right = np.array([1.0, 0.0, 0.0])
        up = np.cross(right, axis)
        for i in range(19):
            a = (i + 0.5 * ring) / 19 * math.tau
            out = right * math.cos(a) + up * math.sin(a)
            plume(m, np.array(at) + out * radius, out * 0.55 - axis * 0.85, out, length * rng.uniform(0.75, 1.2),
                  0.075, "ash", rng.uniform(0.7, 1.15))
    # The head: a narrow skull and a brow over each eye. Built apart, then made large about the neck.
    body, m = m, lb.Mesh()
    lb.sweep(m, [(0.0, 2.96, -1.3), (0.0, 3.04, -1.58), (0.0, 2.96, -1.86)], [0.22, 0.3, 0.19], 7, "pelt", tint=1.1)
    for s in (-1.0, 1.0):
        lb.icosphere(m, (s * 0.235, 3.04, -1.74), 0.075, "eye", rng, 0.8, 0.02)
        lb.sweep(m, [(s * 0.12, 3.1, -1.96), (s * 0.29, 3.15, -1.74), (s * 0.3, 3.1, -1.48)], [0.03, 0.065, 0.015], 4,
                 "bone", tint=0.55)
    # The beak, open: the upper half hooked over the lower.
    lb.sweep(m, [(0.0, 2.98, -1.82), (0.0, 2.99, -2.2), (0.0, 2.84, -2.45), (0.0, 2.55, -2.52)],
             [0.26, 0.2, 0.125, 0.01], 6, "bone", tint=0.85)
    lb.sweep(m, [(0.0, 2.78, -1.78), (0.0, 2.48, -2.08), (0.0, 2.36, -2.36)], [0.17, 0.1, 0.01], 5, "bone",
             tint=0.5)
    # The crown.
    for x, lean, length in ((0.0, 0.0, 1.35), (0.15, 0.45, 1.05), (-0.15, -0.45, 1.05), (0.23, 0.95, 0.7),
                            (-0.23, -0.95, 0.7)):
        root = np.array((x, 3.2 - abs(x) * 0.6, -1.6))
        mid = root + np.array((math.sin(lean) * length * 0.35, math.cos(lean) * length * 0.42, length * 0.3))
        tip = root + np.array((math.sin(lean) * length * 0.55, math.cos(lean) * length * 0.5, length * 0.92))
        lb.sweep(m, [root, mid, tip], [0.085, 0.05, 0.008], 5, "bone", tint=rng.uniform(0.7, 0.95))
    pivot = np.array((0.0, 2.95, -1.35))
    off = len(body.v)
    body.v += [tuple(pivot + (np.array(v) - pivot) * 1.45) for v in m.v]
    body.col += m.col
    body.f += [tuple(i + off for i in f) for f in m.f]
    body.mat += m.mat
    body.tint += m.tint
    m = body
    # Legs drawn half up, three claws forward and one back.
    for s in (-1.0, 1.0):
        foot = np.array((s * 0.56, 0.45, -0.15))
        lb.sweep(m, [(s * 0.42, 1.5, 0.45), (s * 0.58, 0.95, 0.35), foot], [0.3, 0.14, 0.11], 6, "pelt", tint=0.6)
        for turn in (-0.5, 0.0, 0.5):
            way = np.array((math.sin(turn) + s * 0.12, 0.0, -math.cos(turn)))
            lb.sweep(m, [foot, foot + way * 0.34 + (0.0, -0.1, 0.0), foot + way * 0.48 + (0.0, -0.42, 0.0)],
                     [0.09, 0.06, 0.006], 4, "bone", tint=0.5)
        lb.sweep(m, [foot, foot + np.array((0.0, -0.08, 0.3)), foot + np.array((0.0, -0.4, 0.36))],
                 [0.08, 0.05, 0.006], 4, "bone", tint=0.5)
    # The tail.
    for i in range(9):
        t = i / 8.0 - 0.5
        feather(m, (t * 0.4, 1.45 - abs(t) * 0.2, 1.05), 2.6 - abs(t) * 1.1, math.pi / 2 + t * 0.95, -0.18, 0.4,
                seed + 20 + i, tone=0.55)
    return m


def export_mother(out_dir, materials):
    folder = os.path.join(out_dir, "mother")
    os.makedirs(folder, exist_ok=True)
    lb._clear_scene()
    parts = (("body", mother_body(7400)), ("wing_l", mother_wing(-1.0, 7200)), ("wing_r", mother_wing(1.0, 7300)))
    objects = [lb.mesh_object(name, m, materials) for name, m in parts]
    lb.export_objects(os.path.join(folder, "mother.glb"), objects)
    print("[mother] %5d tris" % sum(m.tris() for _, m in parts))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "--out" not in argv:
        sys.argv += (["--"] if "--" not in sys.argv else []) + ["--out", DEFAULT_OUT]
        argv = ["--out", DEFAULT_OUT]
    out_dir = argv[argv.index("--out") + 1]
    lb.MATERIALS.update(MATERIALS)
    lb.MATERIALS.update(tk.MATERIALS)
    lb.SPECS.clear()
    lb.catalogue = catalogue
    lb.weather = lime_weather
    lb.SCATTER = SCATTER
    lb.VISTA = VISTA
    lb.main()
    if "--only" not in argv:
        export_clutches(out_dir, lb.make_materials())
        export_mother(out_dir, lb.make_materials())


if __name__ == "__main__":
    main()
