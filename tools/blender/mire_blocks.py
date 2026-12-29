"""Builds the pieces, the scenes, the scatter models, the far scenery and the sunken slabs of the Warm Mire: a
steaming bog that is warm like something asleep.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/mire_blocks.py -- --out mods/core/level/warm_mire

It takes the options of level_blocks.py, and it is level_blocks.py that validates and exports: this file only
brings its own catalogues. The contract is docs/level-blocks.md.

What makes the pieces of this planet:
- dead wood: standing trunks, stumps, fallen logs and roots that arch over the way, grey-brown and mossed;
- the ancients' stone, sunk and leaning: a drowned dais, a gate, a tower, arches, a head as high as a house that
  sleeps with its eyes shut;
- the great things: the ribs of something that lay down here, and trunks as wide as towers.

The ground of this planet is the planet's own (mods/core/warm_mire_land.gd): a piece that comes to lie over the
water is sunk into it, and one tagged "wm_wet" is made for the water as it is, its foot down at the bed.
"""

import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import level_blocks as lb  # noqa: E402
import mire_shapes as shapes  # noqa: E402
import scene_blocks as scene  # noqa: E402

DEFAULT_OUT = "mods/core/level/warm_mire"
WATER = -0.35  # where the bog stands (mods/core/warm_mire_land.gd)
FOOT = -1.3  # under the bed: how deep what stands in the water goes
# Dead wood is drawn with the bone texture (its grain), darkened to grey-brown by the vertex colours.
WOOD = (0.27, 0.262, 0.238)  # wet and grey
HEART = (0.43, 0.39, 0.31)  # where it has broken: paler and warmer
PALE_BONE = (0.5, 0.52, 0.44)  # what has lain long in the bog


# ---------------------------------------------------------------------------------------------------------
# The stain of the bog (in place of level_blocks.weather)
# ---------------------------------------------------------------------------------------------------------

def mire_weather(m, ground, seed, moss=0.5):
    """Colour in the vertex colours: noise, a black wet foot, grey-green moss creeping up from the ground."""
    if m.empty() or "reed" in m.mat:
        return
    xs = np.array([v[0] for v in m.v])
    ys = np.array([v[1] for v in m.v])
    zs = np.array([v[2] for v in m.v])
    broad = lb.value_noise(seed, xs, zs, 5.0) * 0.5 + lb.value_noise(seed + 1, xs + ys * 0.7, zs - ys, 1.7) * 0.5
    fine = lb.value_noise(seed + 2, xs * 1.3 + ys, zs * 1.3, 0.55)
    for i, (x, y, z) in enumerate(m.v):
        k = 0.78 + 0.18 * float(broad[i]) + 0.08 * float(fine[i])
        r, g, b = (c * k for c in m.col[i])
        line = y - WATER + 0.1 * float(fine[i])
        wet = math.exp(-max(line, 0.0) / 0.45)
        r, g, b = r * (1 - 0.55 * wet), g * (1 - 0.56 * wet), b * (1 - 0.6 * wet)
        near = math.exp(-max(y - ground(x, z), 0.0) / 1.1)
        mix = moss * near * max(0.25 + 0.75 * float(broad[i]), 0.0)
        r, g, b = r * (1 - mix) + 0.23 * mix, g * (1 - mix) + 0.31 * mix, b * (1 - mix) + 0.21 * mix
        m.col[i] = (min(r, 1.0), min(g, 1.0), min(b, 1.0))


# ---------------------------------------------------------------------------------------------------------
# Dead wood
# ---------------------------------------------------------------------------------------------------------

def wood_col(tone, base=WOOD):
    def colour(q, _t):
        streak = 1.0 + 0.22 * math.sin(q[0] * 7.3 + q[2] * 9.1) * math.sin(q[0] * 3.1 - q[2] * 4.7 + q[1] * 0.4)
        return tuple(min(c * tone * streak, 1.0) for c in base)

    return colour


def core_box(p, x, z, r, y0, y1):
    """The collision inside a limb: boxes (and their own faces, hidden in the wood) well inside the radius r. None is
    as wide as a place to stand (Level.HIGH_SIZE), or a chest could be put on top of it, inside the wood."""
    half = 0.62 * r
    strips = max(1, int(math.ceil(2 * half / 1.36)))
    wide = 2 * half / strips
    for i in range(strips):
        p.solid_box(x - half + wide * (i + 0.5), z, wide, 2 * half, y0, y1, "bone", tint=0.3)


def limb(p, pts, radii, sides, seed, tone=1.0, collide=False, foot=-0.1, reach=2.6, base=WOOD, caps=(True, True)):
    """A tube of dead wood along a polyline. With `collide`, boxes stand inside it wherever it is low enough to
    be walked into."""
    lb.sweep(p.aerial, pts, radii, sides, "bone", col_fn=wood_col(tone, base), rot=lb.look_rng(seed).uniform(0, 1.0), caps=caps)
    if not collide:
        return
    for a, b, ra, rb in zip(pts[:-1], pts[1:], radii[:-1], radii[1:]):
        length = math.dist(a, b)
        steps = max(1, int(math.ceil(length / max(1.1 * min(ra, rb), 0.45))))
        for i in range(steps):
            t = (i + 0.5) / steps
            x, y, z = (a[k] + (b[k] - a[k]) * t for k in range(3))
            r = ra + (rb - ra) * t
            if y - r > reach or r < 0.2:
                continue
            top = y + 0.62 * r
            if top - foot < 0.2:
                continue
            core_box(p, x, z, r, foot, min(top, reach + 0.6))


def splinters(p, at, r, seed, count=4):
    """The jagged crown of a broken trunk."""
    rng = lb.look_rng(seed, at[0], at[2])
    for _ in range(count):
        ang = rng.uniform(0, 2 * math.pi)
        off = r * rng.uniform(0.35, 0.8)
        x, z = at[0] + off * math.cos(ang), at[2] + off * math.sin(ang)
        tall = r * rng.uniform(1.0, 3.2)
        limb(p, [(x, at[1] - 0.3, z), (x + 0.15 * off * math.cos(ang), at[1] + tall, z + 0.15 * off * math.sin(ang))],
             [r * rng.uniform(0.25, 0.42), r * 0.02], 4, seed + 3, 1.1, base=HEART, caps=(False, False))


def branch(p, start, ang, length, r, seed, rise=0.45, droop=0.0, fork=True):
    """A crooked bare branch from `start` towards the angle `ang`."""
    rng = lb.look_rng(seed, start[0], start[1], start[2])
    dx, dz = math.cos(ang), math.sin(ang)
    pts, radii = [start], [r]
    x, y, z = start
    n = 4
    for i in range(1, n + 1):
        t = i / n
        bend = rng.uniform(-0.45, 0.45)
        x += (dx * math.cos(bend) - dz * math.sin(bend)) * length / n
        z += (dz * math.cos(bend) + dx * math.sin(bend)) * length / n
        y += length / n * (rise * (1.0 - t * droop * 2.0) + rng.uniform(-0.18, 0.18))
        pts.append((x, y, z))
        radii.append(max(r * (1.0 - 0.9 * t), 0.035))
    limb(p, pts, radii, 5, seed, 0.95)
    if fork and length > 1.4:
        mid = pts[2]
        branch(p, mid, ang + rng.choice((-1.0, 1.0)) * rng.uniform(0.6, 1.2), length * 0.45, radii[2] * 0.75, seed + 11,
               rise * 1.2, droop, False)


def roots(p, x, z, r, seed, count=5, spread=2.4, collide=False, foot=-0.1):
    """Roots that leave a trunk a little above the ground and run down into it."""
    rng = lb.look_rng(seed, x, z, r)
    for k in range(count):
        ang = 2 * math.pi * k / count + rng.uniform(-0.45, 0.45)
        dx, dz = math.cos(ang), math.sin(ang)
        out = r + r * spread * rng.uniform(0.65, 1.15)
        side = rng.uniform(-0.25, 0.25) * out
        pts = [(x + dx * r * 0.4, r * rng.uniform(1.1, 1.8), z + dz * r * 0.4),
               (x + dx * (r + 0.3 * (out - r)) - dz * side * 0.4, r * rng.uniform(0.35, 0.6), z + dz * (r + 0.3 * (out - r)) + dx * side * 0.4),
               (x + dx * (r + 0.7 * (out - r)) - dz * side, r * 0.14, z + dz * (r + 0.7 * (out - r)) + dx * side),
               (x + dx * out - dz * side * 0.6, -0.25, z + dz * out + dx * side * 0.6)]
        limb(p, pts, [r * 0.55, r * 0.34, r * 0.22, r * 0.07], 6, seed + k, 0.9, collide, foot, reach=1.4)


def trunk(p, x, z, r, height, seed, branches=4, root_count=5, wet=False, lean=1.0, pale=1.0, spread=2.2,
          tilt=(0.03, 0.2)):
    """A dead standing tree: a flared foot, a crooked bole that leans its own way, bare branches, a broken crown."""
    rng = lb.look_rng(seed, x, z, height)
    foot = FOOT if wet else -0.1
    top_box = min(3.0, height * 0.7)
    core_box(p, x, z, r * 0.95, foot, top_box)
    pts = [(x, foot, z), (x, 0.25, z), (x, 1.2, z)]
    radii = [r * 1.45, r * 1.22, r * 0.98]
    px, pz = x, z
    n = max(4, int(height / 3.0))
    heading, slant = rng.uniform(0, 2 * math.pi), rng.uniform(*tilt)
    dx, dz = math.cos(heading) * slant, math.sin(heading) * slant
    y = 1.2
    for i in range(1, n + 1):
        t = i / n
        y = 1.2 + (height - 1.2) * t
        if y > 3.0:
            px += rng.uniform(-0.3, 0.3) * lean * r * 1.6
            pz += rng.uniform(-0.3, 0.3) * lean * r * 1.6
        pts.append((px + dx * (y - 1.2), y, pz + dz * (y - 1.2)))
        radii.append(r * (0.96 - 0.52 * t))
    limb(p, pts, radii, 9 if r > 1.5 else 7, seed, pale, caps=(False, True))
    splinters(p, pts[-1], radii[-1], seed + 5, 3 + int(rng.randint(3)))

    def along(yy):
        for a, b, ra, rb in zip(pts[:-1], pts[1:], radii[:-1], radii[1:]):
            if a[1] <= yy <= b[1]:
                t = (yy - a[1]) / max(b[1] - a[1], 1e-3)
                return tuple(a[k] + (b[k] - a[k]) * t for k in range(3)), ra + (rb - ra) * t
        return pts[-1], radii[-1]

    for k in range(branches):
        yy = rng.uniform(max(3.4, height * 0.35), height * 0.92)
        at, rr = along(yy)
        branch(p, at, rng.uniform(0, 2 * math.pi), height * rng.uniform(0.14, 0.34), rr * rng.uniform(0.4, 0.6), seed + 20 + k,
               rng.uniform(0.15, 0.8), rng.uniform(0.0, 0.8) if k % 2 else 0.0)
    if root_count:
        roots(p, x, z, r, seed + 40, root_count, spread, False, foot)


def stump(p, x, z, r, height, seed, wet=False, root_count=5):
    """What is left of a tree: a torn stub among its roots."""
    foot = FOOT if wet else -0.1
    core_box(p, x, z, r * 0.95, foot, height)
    limb(p, [(x, foot, z), (x, 0.2, z), (x, height * 0.7, z), (x, height, z)], [r * 1.5, r * 1.25, r, r * 0.92], 9, seed, 0.95,
         caps=(False, True))
    splinters(p, (x, height, z), r * 0.9, seed + 3, 5)
    roots(p, x, z, r, seed + 9, root_count, 2.0, False, foot)


def log(p, a, b, r, seed, stubs=3):
    """A fallen trunk, to be walked round (or jumped over)."""
    rng = lb.look_rng(seed, a[0], a[2])
    mid = tuple((a[k] + b[k]) / 2 for k in range(3))
    bend = (mid[0] + rng.uniform(-0.3, 0.3), r * 0.72, mid[2] + rng.uniform(-0.3, 0.3))
    limb(p, [a, bend, b], [r, r * 0.92, r * 0.78], 9, seed, 0.9)
    # It lies nearly along the block: a few long boxes hold it, rather than a box a step.
    for start, end, thick in ((a, bend, r), (bend, b, r * 0.86)):
        parts = max(1, int(math.ceil(abs(end[2] - start[2]) / 3.2)))
        for i in range(parts):
            t = (i + 0.5) / parts
            x, y, z = (start[k] + (end[k] - start[k]) * t for k in range(3))
            p.solid_box(x, z, 1.2 * thick, abs(end[2] - start[2]) / parts, -0.3 * r, y + 0.62 * thick, "bone", tint=0.3)
    splinters(p, (b[0], b[1], b[2]), r * 0.7, seed + 2, 3)
    for k in range(stubs):
        t = rng.uniform(0.15, 0.85)
        start = tuple(a[i] + (b[i] - a[i]) * t for i in range(3))
        branch(p, (start[0], r * 1.3, start[2]), rng.uniform(0, 2 * math.pi), rng.uniform(0.9, 2.0), r * 0.25, seed + 30 + k, 0.8,
               0.0, False)


def root_arch(p, a, b, rise, r, seed):
    """A root as thick as a man that leaves the ground, goes over the way and dives back."""
    rng = lb.look_rng(seed, a[0], a[1], b[0], b[1])
    pts, radii = [], []
    n = 12
    across = (-(b[1] - a[1]), b[0] - a[0])
    length = max(math.hypot(*across), 1e-3)
    for i in range(n + 1):
        t = i / n
        sway = math.sin(t * math.pi * 2.0) * rng.uniform(0.3, 0.8)
        x = a[0] + (b[0] - a[0]) * t + across[0] / length * sway
        z = a[1] + (b[1] - a[1]) * t + across[1] / length * sway
        y = -0.3 + (rise + 0.3) * math.sin(math.pi * t) ** 0.7 if 0 < i < n else -0.4
        pts.append((x, y, z))
        radii.append(r * (1.0 - 0.45 * t))
    limb(p, pts, radii, 7, seed, 0.95, collide=True, reach=2.2)
    for k in range(3):
        i = 3 + 3 * k
        branch(p, pts[i], rng.uniform(0, 2 * math.pi), rng.uniform(1.0, 2.2), radii[i] * 0.4, seed + 7 + k, 0.3, 0.8, False)


# ---------------------------------------------------------------------------------------------------------
# Stone
# ---------------------------------------------------------------------------------------------------------

def block(p, x, z, sx, sz, y0, y1, bevel=0.2, tint=1.0, worn=True):
    p.solid_box(x, z, sx, sz, y0, y1, "native_stone", bevel=bevel, tint=tint, worn=worn)


def head(p, cx, cz, s, seed, sunk=0.0):
    """A head of stone, asleep: it faces +z, its eyes shut. `s` 1.0 is some 13 m high."""
    def at(x, z, sx, sz, y0, y1, tint=1.0, bevel=0.45):
        block(p, cx + x * s, cz + z * s, sx * s, sz * s, max((y0 - sunk) * s, -0.6), (y1 - sunk) * s, bevel * s, tint,
              bevel > 0.15)

    # The skull, storey by storey: (bottom, top, half width, front, back).
    for y0, y1, hw, front, back in (
            (0.0, 1.7, 3.9, 2.3, -2.8), (1.7, 3.1, 5.0, 1.9, -3.8), (3.1, 6.3, 6.0, 2.2, -4.4),
            (6.3, 7.8, 6.1, 1.4, -4.6), (7.8, 9.1, 6.5, 2.9, -4.6), (9.1, 11.4, 5.7, 2.3, -4.2), (11.4, 12.8, 4.0, 1.0, -3.2)):
        at(0.0, (front + back) / 2, 2 * hw, front - back, y0, y1, 0.95 + 0.1 * ((y0 * 7) % 1.0))
    # The nose and its wings.
    at(0.0, 2.9, 1.5, 1.8, 4.3, 7.9, 1.12, 0.3)
    at(0.0, 3.3, 2.1, 1.4, 3.6, 4.6, 1.05, 0.3)
    for side in (-1.0, 1.0):
        # Shut eyes: a heavy lid and the dark line under it.
        at(side * 2.8, 1.75, 2.9, 1.0, 6.75, 7.45, 1.2, 0.3)
        at(side * 2.8, 1.7, 2.7, 0.7, 6.45, 6.75, 0.35, 0.05)
        at(side * 3.9, 2.2, 2.4, 0.9, 4.4, 5.9, 1.0, 0.4)  # cheekbones
        at(side * 6.4, -0.8, 1.1, 2.2, 4.2, 7.4, 0.85, 0.35)  # ears
    # The mouth, closed.
    at(0.0, 2.25, 4.2, 1.0, 2.75, 3.15, 1.15, 0.12)
    at(0.0, 2.1, 4.6, 0.6, 2.5, 2.75, 0.32, 0.04)
    at(0.0, 2.2, 3.4, 0.9, 1.95, 2.5, 1.1, 0.14)


def sunken_slab(seed, sx, sz):
    """One of the ancients' paving slabs, its top at y = 0."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    faces = lb.prism([lb.cut_rect(-sx / 2, sx / 2, -sz / 2, sz / 2, 0.18, -0.55),
                      lb.cut_rect(-sx / 2, sx / 2, -sz / 2, sz / 2, 0.18, -0.07),
                      lb.cut_rect(-sx / 2 + 0.09, sx / 2 - 0.09, -sz / 2 + 0.09, sz / 2 - 0.09, 0.16, 0.0)], 1.12)
    faces = lb.chip(faces, rng, 0.55, 3)
    lb.add_solid(m, faces, "native_stone", rng, 1.3, bottom=False)
    for _ in range(2):  # a carved line or two, gone dark
        along = rng.uniform(-0.3, 0.3)
        if rng.uniform() < 0.5:
            lb.box_part(m, [along * sx, -0.004, 0.0, 0.07, 0.01, sz * 0.72], "native_stone", 0.0, rng, 0.45)
        else:
            lb.box_part(m, [0.0, -0.004, along * sz, sx * 0.72, 0.01, 0.07], "native_stone", 0.0, rng, 0.45)
    mire_weather(m, lambda x, z: -0.6, seed, 0.3)
    return m


# ---------------------------------------------------------------------------------------------------------
# Pieces
# ---------------------------------------------------------------------------------------------------------

def flat_with(seed, builder, amp=0.06, scale=6.0, pad=0.0):
    """A build function: gentle ground, and whatever `builder(p)` stands on it."""
    def build(f, p):
        if pad > 0.0:
            p.structure_pad(0.0, 0.0, pad, pad)
        builder(p)
        h = amp * f.noise(seed, scale, 2) * f.window(2.0)
        return h
    return build


def snags(seed, trees, wet=False, stumps=()):
    def builder(p):
        for n, (x, z, r, height, br) in enumerate(trees):
            trunk(p, x, z, r, height, seed + 7 * n, branches=br, wet=wet)
        for n, (x, z, r, height) in enumerate(stumps):
            stump(p, x, z, r, height, seed + 101 + n, wet)
    return flat_with(seed, builder)


def standing_stones(seed, stones):
    def builder(p):
        for n, (x, z, wx, wz, height, lx, lz, yaw) in enumerate(stones):
            scene.stele(p, x, z, wx, wz, height, (lx, lz), yaw, 0.68, seed + n, band=False)
    return flat_with(seed, builder)


def posts(seed, spots, wet):
    """The posts of something that stood here, cut square, sunk to different depths."""
    def builder(p):
        rng = lb.look_rng(seed)
        for x, z, height in spots:
            foot = FOOT if wet else -0.05
            block(p, x, z, 0.8, 0.8, foot, height, 0.1, rng.uniform(0.9, 1.15))
            if height > 1.6 and rng.uniform() < 0.7:
                block(p, x, z, 1.05, 1.05, height - 0.55, height - 0.3, 0.07, 1.25, False)
    return flat_with(seed, builder, 0.04)


def dais(seed):
    def builder(p):
        rng = lb.look_rng(seed)
        block(p, 0.0, 0.0, 14.0, 14.0, -0.6, 0.45, 0.16, 0.9)
        block(p, 0.0, 0.0, 10.0, 10.0, 0.45, 0.9, 0.14, 1.0)
        block(p, 0.0, 0.0, 5.6, 5.6, 0.9, 1.35, 0.14, 1.1)
        for x, z, height in ((-6.0, -6.0, 5.2), (6.0, -6.0, 2.4), (6.0, 6.0, 6.4), (-6.0, 6.0, 1.5)):
            lb.column(p, x, z, 1.3, 0.45, height, glow=False)
        block(p, -1.0, -6.1, 5.4, 1.2, 0.45, 1.6, 0.4, 0.95)  # a column that has come down
        for _ in range(5):
            x, z = rng.uniform(-4.4, 4.4), rng.uniform(-4.4, 4.4)
            block(p, x, z, rng.uniform(0.6, 1.4), rng.uniform(0.6, 1.4), 0.4, rng.uniform(1.1, 1.8), 0.15, rng.uniform(0.85, 1.15))
        root_arch(p, (-8.6, 1.0), (-2.0, 8.6), 3.6, 0.55, seed + 4)
    return flat_with(seed, builder, 0.05, pad=7.6)


def gate(seed):
    def builder(p):
        # The left pillar stands, the right has broken; the lintel hangs between them.
        for x, z, w, y0, y1 in ((-5.0, 0.0, 3.0, -0.05, 3.4), (-4.82, 0.04, 2.6, 3.4, 7.4), (-4.62, 0.08, 2.3, 7.4, 10.6),
                                (5.0, 0.0, 3.0, -0.05, 2.8), (4.86, 0.03, 2.6, 2.8, 5.6)):
            block(p, x, z, w, w, y0, y1, 0.22, 1.0)
        block(p, -4.6, 0.08, 3.4, 3.4, 10.6, 11.4, 0.16, 1.2, False)
        lb.sweep(p.aerial, [(-5.6, 11.6, 0.0), (0.0, 9.4, 0.25), (5.6, 6.2, 0.5)], [0.95, 0.9, 0.82], 4, "native_stone",
                 rot=math.pi / 4, rng=p.rng)
        block(p, 1.6, 5.2, 6.0, 1.5, -0.25, 1.15, 0.35, 0.9)  # the other lintel, on the ground
        block(p, 6.8, -3.6, 1.8, 1.6, -0.05, 1.2, 0.3)
        block(p, -7.0, 3.4, 1.4, 1.5, -0.05, 0.8, 0.25)
        root_arch(p, (-8.4, -2.0), (-1.4, -6.8), 4.4, 0.6, seed + 4)
    return flat_with(seed, builder, 0.06, pad=8.6)


def arcade(seed):
    """A walk of arches: some stand, some have gone."""
    def builder(p):
        rng = lb.look_rng(seed)
        heights = (6.6, 6.6, 6.6, 3.2, 6.6, 1.6)
        for n, height in enumerate(heights):
            x = -12.5 + 5.0 * n
            for z, top in ((-3.4, height), (3.4, heights[(n + 3) % len(heights)])):
                block(p, x, z, 1.9, 1.9, -0.05, min(top, 1.2), 0.16, 0.95)
                if top > 1.2:
                    block(p, x, z, 1.4, 1.4, 1.2, top, 0.14, rng.uniform(0.95, 1.1))
        for z, standing in ((-3.4, (0, 1, 3)), (3.4, (1, 2))):
            for n in standing:
                x0 = -12.5 + 5.0 * n
                top0 = heights[n] if z < 0 else heights[(n + 3) % len(heights)]
                top1 = heights[n + 1] if z < 0 else heights[(n + 4) % len(heights)]
                pts = [(x0 + 5.0 * t, top0 + (top1 - top0) * t + 2.1 * math.sin(math.pi * t) ** 0.8, z) for t in np.linspace(0, 1, 9)]
                lb.sweep(p.aerial, pts, [0.55] * len(pts), 4, "native_stone", rot=math.pi / 4, rng=p.rng)
        block(p, 9.0, 0.2, 5.6, 1.4, -0.3, 1.1, 0.35, 0.85)
        log(p, (-11.0, 0.5, 8.0), (-3.0, 0.45, 8.6), 0.65, seed + 3, 2)
    return flat_with(seed, builder, 0.06, pad=9.0)


def great_head(seed):
    def builder(p):
        head(p, 0.0, -0.6, 1.0, seed, sunk=1.2)
        # A tree has taken root on the crown; its roots hang down one cheek.
        trunk(p, -9.6, -3.0, 0.9, 17.0, seed + 5, branches=6, root_count=4)
        rng = lb.look_rng(seed)
        for n, (x, z, top) in enumerate(((-2.6, -1.0, 11.6), (-4.4, -2.0, 10.2), (1.2, -3.0, 11.6))):
            pts = [(x, top + 0.5, z), (x - 1.6, top, z + 2.2), (-6.4 - 0.5 * n, top * 0.55, 1.8 - n), (-7.2 - n, -0.3, 2.6 - n)]
            limb(p, pts, [0.42, 0.34, 0.26, 0.12], 6, seed + 20 + n, 0.85)
        for _ in range(4):
            x, z = rng.uniform(-11.0, 11.0), rng.uniform(7.5, 11.0)
            block(p, x, z, rng.uniform(0.8, 2.2), rng.uniform(0.8, 1.8), -0.3, rng.uniform(0.5, 1.4), 0.3, 0.85)
    return flat_with(seed, builder, 0.08, pad=12.0)


def great_snag(seed, r, height, branches, root_count, reach):
    """A tree as thick as a tower, long dead. Its buttress roots are walls to walk round."""
    def builder(p):
        rng = lb.look_rng(seed)
        trunk(p, 0.0, 0.0, r, height, seed, branches=branches, root_count=0, lean=0.55, tilt=(0.02, 0.06))
        core_box(p, 0.0, 0.0, r * 1.25, -0.1, 4.0)
        limb(p, [(0.0, -0.3, 0.0), (0.0, 1.4, 0.0), (0.0, 4.6, 0.0)], [r * 1.6, r * 1.25, r * 0.98], 11, seed + 2, 0.92,
             caps=(False, False))
        for k in range(root_count):
            ang = 2 * math.pi * k / root_count + rng.uniform(-0.3, 0.3)
            dx, dz = math.cos(ang), math.sin(ang)
            out = reach * rng.uniform(0.75, 1.0)
            side = rng.uniform(-1.6, 1.6)
            pts = [(dx * r * 0.7, r * rng.uniform(1.3, 2.0), dz * r * 0.7),
                   (dx * (r + 0.3 * (out - r)) - dz * side * 0.5, r * 0.75, dz * (r + 0.3 * (out - r)) + dx * side * 0.5),
                   (dx * (r + 0.68 * (out - r)) - dz * side, r * 0.28, dz * (r + 0.68 * (out - r)) + dx * side),
                   (dx * out, -0.5, dz * out)]
            limb(p, pts, [r * 0.62, r * 0.42, r * 0.26, r * 0.08], 7, seed + 30 + k, 0.9, collide=True, reach=2.4)
    return flat_with(seed, builder, 0.08, pad=reach * 0.5)


def great_ribs(seed):
    """The ribs of what lay down here and did not get up, mossed over."""
    return lb.make_ribcage(seed, 4, 4, 7, 5.0, 28.0, 22.0, -14.0)


def catalogue():
    add = lb.add

    def piece(pid, size, weight, tags, build):
        add("wm_" + pid, size, weight, tags, build)

    # --- the plain ground of the islets ---
    for n, (amp, scale) in enumerate(((0.05, 7.0), (0.08, 9.0), (0.1, 5.0))):
        piece("flat_1x1_%s" % "abc"[n], (1, 1), 8.0 - n, ["terrain"], lb.gentle(3101 + n, amp, scale))
    piece("mound_1x1_a", (1, 1), 2.0, ["terrain"], lb.knoll(3111, -0.8, 0.6, 3.8, 2.6, 40, 0.7))
    piece("mound_1x1_b", (1, 1), 2.0, ["terrain"], lb.knoll(3112, 1.0, -0.5, 3.2, 3.0, -25, 0.6))
    piece("flats_2x2_a", (2, 2), 3.2, ["terrain"], lb.gentle(3121, 0.2, 8.0, 3, 2.5, 2.0, 40))
    piece("flats_3x3_a", (3, 3), 0.5, ["terrain"], lb.gentle(3122, 0.24, 11.0, 3, 3.0, 2.2, 110))

    # --- dead wood ---
    piece("snags_1x1_a", (1, 1), 0.7, ["rocks"], snags(3201, ((-1.8, 1.0, 0.5, 9.0, 4), (2.2, -1.6, 0.34, 6.5, 3))))
    piece("snags_1x1_b", (1, 1), 0.6, ["rocks"], snags(3211, ((0.4, 0.2, 0.7, 13.0, 5),), stumps=((-2.8, -2.4, 0.45, 1.1),)))
    piece("snags_1x1_c", (1, 1), 0.5, ["rocks"], snags(3221, ((-2.4, -1.8, 0.3, 5.5, 2), (0.6, 2.4, 0.42, 8.0, 3), (2.6, -0.8, 0.26, 4.0, 2))))
    piece("drowned_1x1_a", (1, 1), 1.6, ["terrain", "wm_wet"], snags(3231, ((-1.6, 0.8, 0.46, 8.0, 3), (2.4, -2.0, 0.3, 4.6, 2)), True))
    piece("drowned_1x1_b", (1, 1), 1.4, ["terrain", "wm_wet"], snags(3241, ((1.2, 1.4, 0.55, 11.0, 4),), True, ((-2.4, -1.6, 0.5, 0.7),)))
    piece("stumps_1x1_a", (1, 1), 0.8, ["rocks"],
          snags(3251, (), stumps=((-1.6, -1.2, 0.8, 1.6), (2.2, 1.8, 0.55, 0.9), (2.6, -2.6, 0.35, 0.6))))
    piece("log_1x2_a", (1, 2), 0.25, ["terrain"],
          flat_with(3261, lambda p: (log(p, (-1.6, 0.6, -6.6), (1.4, 0.55, 5.8), 0.85, 3262), stump(p, -2.2, -8.0, 0.8, 1.4, 3263))))
    piece("roots_2x2_a", (2, 2), 0.45, ["terrain"],
          flat_with(3271, lambda p: (root_arch(p, (-7.0, -3.0), (5.0, 4.0), 4.4, 0.85, 3272),
                                     root_arch(p, (-3.0, 6.6), (6.4, -5.0), 3.6, 0.65, 3273), stump(p, -5.0, 3.2, 1.1, 2.4, 3274))))

    # --- small stone ---
    piece("stones_1x1_a", (1, 1), 0.5, ["rocks"],
          standing_stones(3301, ((-1.8, -0.8, 1.2, 0.7, 3.2, 0.3, 0.1, 0.4), (1.2, 1.6, 0.9, 0.6, 2.2, -0.2, 0.25, -0.7),
                                 (2.4, -2.2, 0.8, 0.5, 1.2, 0.1, -0.1, 1.2))))
    piece("posts_1x1_a", (1, 1), 1.0, ["terrain", "wm_wet"], posts(3311, ((-3.0, -2.6, 2.6), (-1.2, -0.9, 1.4), (0.7, 0.7, 2.1),
                                                                        (2.6, 2.4, 0.5)), True))

    # --- the ancients, sunk and leaning ---
    piece("walls_1x1_a", (1, 1), 0.8, ["structure"],
          lb.make_walls(3401, [("x", -2.4, -3.4, 3.0, 1.0, 4), ("z", -2.8, -1.6, 3.4, 1.0, 3)]))
    piece("walls_1x1_b", (1, 1), 0.8, ["structure"],
          lb.make_walls(3402, [("z", 2.4, -3.5, 3.4, 1.0, 4), ("x", 2.6, -3.0, 1.4, 1.0, 3)]))
    piece("obelisk_1x1_a", (1, 1), 0.7, ["structure"], lb.make_obelisk(3403, -0.4, -0.6))
    piece("dais_2x2_a", (2, 2), 0.9, ["structure"], dais(3404))
    piece("gate_2x2_a", (2, 2), 0.8, ["structure"], gate(3405))
    piece("tower_2x2_a", (2, 2), 0.9, ["structure"], lb.make_ruined_tower(3406, -0.8, 0.6, 3, 1.3, 7, 3, 9))
    piece("court_2x2_a", (2, 2), 0.7, ["structure"], lb.make_court(3407))
    piece("arcade_3x2_a", (3, 2), 0.7, ["structure"], arcade(3408))

    # --- the great things ---
    piece("head_3x3_a", (3, 3), 0.6, ["structure", "mega"], great_head(3501))
    piece("mega_ribs_4x4_a", (4, 4), 0.35, ["structure", "mega"], great_ribs(3502))
    piece("mega_tree_3x3_a", (3, 3), 0.4, ["structure", "mega"], great_snag(3503, 4.2, 46.0, 9, 7, 14.0))
    piece("snag_great_2x2_a", (2, 2), 0.3, ["terrain", "rocks"], great_snag(3601, 2.9, 44.0, 8, 6, 8.6))
    piece("snag_great_2x2_b", (2, 2), 0.3, ["terrain", "rocks"], great_snag(3611, 2.4, 55.0, 9, 6, 7.6))
    shapes.land_catalogue(add)
    shapes.giant_catalogue(add, WOOD, PALE_BONE)
    shapes.vista_catalogue(add, WOOD, PALE_BONE, trunk)


# ---------------------------------------------------------------------------------------------------------
# Scenes: one block compositions that fill the middle distance
# ---------------------------------------------------------------------------------------------------------

def scene_catalogue():
    def piece(pid, tags, build):
        lb.add("wm_scene_" + pid, (1, 1), 1.0, ["terrain", "scene"] + tags, build)

    piece("snag_a", [], snags(4001, ((0.0, 0.0, 0.8, 15.0, 6),)))
    piece("snag_b", ["wm_wet"], snags(4011, ((-1.0, 0.6, 0.55, 12.0, 4), (1.8, -1.2, 0.36, 8.5, 3)), True))
    piece("snag_c", ["wm_wet"], snags(4021, ((0.6, -0.4, 0.4, 10.0, 3), (-2.6, -2.0, 0.28, 6.0, 2), (2.6, 2.6, 0.3, 7.0, 3)), True))
    piece("stumps", [], snags(4031, (), stumps=((-0.6, -0.4, 1.2, 2.6), (2.4, 2.2, 0.6, 0.8))))
    piece("stones", [], standing_stones(4041, ((-0.6, 0.2, 1.6, 0.9, 4.6, -0.5, 0.2, 0.2), (2.4, -1.8, 1.0, 0.7, 2.4, 0.3, 0.1, -0.8),
                                                (-2.6, 2.4, 0.8, 0.6, 1.3, 0.1, -0.2, 0.9))))
    piece("posts", ["wm_wet"], posts(4051, ((-3.2, 0.4, 3.4), (-1.0, -0.2, 2.2), (1.3, 0.2, 3.0), (3.2, -0.4, 0.8)), True))
    # One that has gone over: its head in the bog, its torn foot propped on what is left of the stump.
    piece("fallen", ["wm_wet"], flat_with(4081, lambda p: (log(p, (3.2, 0.75, 2.4), (-3.4, -0.55, -2.6), 0.62, 4082, 4),
                                                            stump(p, 3.4, 3.1, 0.75, 1.3, 4083, True, 4))))
    piece("face", [], flat_with(4061, lambda p: head(p, 0.0, -0.4, 0.34, 4062, sunk=3.4)))
    shapes.scene_catalogue(lb.add, WOOD)
    piece("roots", [], flat_with(4071, lambda p: (root_arch(p, (-3.6, -2.4), (3.4, 2.6), 3.4, 0.6, 4072),
                                                  stump(p, -3.0, 2.6, 0.6, 1.2, 4073))))


# ---------------------------------------------------------------------------------------------------------
# Scatter: sedge, cotton grass, rot
# ---------------------------------------------------------------------------------------------------------

def tuft(seed, base, tip, count=7, hmax=0.34, lean=(0.15, 0.6)):
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for _ in range(count):
        ang, r = rng.uniform(0, 2 * math.pi), 0.09 * math.sqrt(rng.uniform())
        lb.thin_blade(m, (r * math.cos(ang), 0.0, r * math.sin(ang)), rng.uniform(hmax * 0.45, hmax), 0.022, rng.uniform(0, 6.28),
                      rng.uniform(*lean), "scatter", base, tip)
    return m


def cotton(seed):
    """Thin stems with a pale wisp of seed at the end of each."""
    m = tuft(seed, (0.08, 0.06, 0.03), (0.3, 0.23, 0.11), 6, 0.3)
    rng = np.random.RandomState(seed + 1)
    for _ in range(4):
        x, z, y = rng.uniform(-0.1, 0.1), rng.uniform(-0.1, 0.1), rng.uniform(0.34, 0.52)
        lb.thin_blade(m, (x, 0.0, z), y, 0.01, rng.uniform(0, 6.28), 0.05, "scatter", (0.1, 0.08, 0.05), (0.28, 0.22, 0.13))
        lb.icosphere(m, (x, y + 0.02, z), 0.028, "scatter", rng, 0.9, 0.35, lambda *_: (0.62, 0.55, 0.42))
    return m


def stick(seed, pale=(0.2, 0.15, 0.1)):
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    pts = [(-0.45, 0.03, rng.uniform(-0.1, 0.1)), (-0.1, 0.08, rng.uniform(-0.1, 0.1)), (0.18, 0.05, rng.uniform(-0.1, 0.1)),
           (0.46, 0.06, rng.uniform(-0.1, 0.1))]
    lb.sweep(m, pts, [0.05, 0.065, 0.045, 0.02], 4, "scatter", col_fn=lambda p, t: pale)
    lb.sweep(m, [pts[1], (pts[1][0] + 0.1, 0.24, pts[1][2] + 0.16)], [0.03, 0.008], 3, "scatter", col_fn=lambda p, t: pale)
    return m


def fungus(seed):
    """Flat pale shelves on a rotten lump."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    lb.icosphere(m, (0.0, 0.05, 0.0), 0.14, "scatter", rng, 0.6, 0.3, lambda *_: (0.09, 0.06, 0.035))
    for _ in range(3):
        a, y, r = rng.uniform(0, 6.28), rng.uniform(0.05, 0.14), rng.uniform(0.05, 0.1)
        lb.icosphere(m, (0.11 * math.cos(a), y, 0.11 * math.sin(a)), r, "scatter", rng, 0.28, 0.15, lambda *_: (0.4, 0.3, 0.17))
    return m


SCATTER = {
    "flower": [
        ("cotton_a", lambda: cotton(61)),
        ("cotton_b", lambda: cotton(62)),
        ("tuft_dry", lambda: tuft(63, (0.09, 0.065, 0.03), (0.42, 0.31, 0.13), 10, 0.36)),
        ("tuft_olive", lambda: tuft(64, (0.05, 0.055, 0.02), (0.2, 0.2, 0.07), 9, 0.26)),
    ],
    "bush": [
        ("sedge_a", lambda: tuft(71, (0.07, 0.05, 0.025), (0.36, 0.27, 0.12), 26, 0.95, (0.1, 0.55))),
        ("sedge_b", lambda: tuft(72, (0.05, 0.05, 0.025), (0.24, 0.22, 0.09), 22, 1.25, (0.05, 0.35))),
        ("deadwood_bush", lambda: lb.shrub(73, 14, 0.8, 0.5, 1, (0.05, 0.035, 0.02), (0.14, 0.09, 0.045), bark=(0.07, 0.05, 0.032),
                                           leaf_size=(0.03, 0.07), dead=0.8)),
    ],
    "pebble": [
        ("stone_a", lambda: lb.pebbles(81, 3, 0.05, 0.1, (0.11, 0.095, 0.07))),
        ("moss_a", lambda: lb.pebbles(82, 3, 0.09, 0.18, (0.13, 0.11, 0.025))),
        ("moss_b", lambda: lb.pebbles(83, 2, 0.12, 0.22, (0.17, 0.11, 0.03))),
    ],
    "debris": [
        ("stick_a", lambda: stick(91)),
        ("stick_b", lambda: stick(92, (0.3, 0.25, 0.18))),
        ("fungus_a", lambda: fungus(93)),
        ("stick_c", lambda: stick(94, (0.11, 0.08, 0.05))),
    ],
}


# ---------------------------------------------------------------------------------------------------------
# Far scenery: dead giants, a leaning tower of the ancients, something vast lying asleep
# ---------------------------------------------------------------------------------------------------------

def far_tree(m, x, z, r, height, seed):
    rng = np.random.RandomState(seed)
    px, pz = x, z
    pts, radii = [(x, -6.0, z)], [r * 1.8]
    for i, t in enumerate((0.05, 0.3, 0.55, 0.8, 1.0)):
        if i > 1:
            px += rng.uniform(-0.5, 0.5) * r * 1.4
            pz += rng.uniform(-0.5, 0.5) * r * 1.4
        pts.append((px, height * t, pz))
        radii.append(r * (1.15 - 0.85 * t))
    lb.sweep(m, pts, radii, 6, "bone", col_fn=lambda q, t: WOOD, rng=rng)
    for k in range(5):
        start = pts[2 + k % 3]
        a = rng.uniform(0, 6.28)
        length = height * rng.uniform(0.14, 0.3)
        mid = (start[0] + math.cos(a) * length * 0.6, start[1] + length * rng.uniform(0.15, 0.5), start[2] + math.sin(a) * length * 0.6)
        end = (mid[0] + math.cos(a + 0.6) * length * 0.5, mid[1] + length * rng.uniform(-0.1, 0.45), mid[2] + math.sin(a + 0.6) * length * 0.5)
        lb.sweep(m, [start, mid, end], [r * 0.42, r * 0.24, r * 0.04], 4, "bone", col_fn=lambda q, t: WOOD, rng=rng)


def vista_grove(seed, count, spread, hmin, hmax):
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for n in range(count):
        x = (n - (count - 1) / 2) * spread + rng.uniform(-0.3, 0.3) * spread
        z = rng.uniform(-0.8, 0.8) * spread
        h = rng.uniform(hmin, hmax) * (1.0 if n == count // 2 else 0.72)
        far_tree(m, x, z, h * rng.uniform(0.035, 0.06), h, seed * 13 + n)
    return m


def vista_sleeper():
    """A back as long as a range of hills, ridged like a spine, lying in the steam: rock, or not."""
    m = lb.Mesh()
    rng = np.random.RandomState(33)
    for n in range(15):
        t = (n - 7) / 7.0
        x = t * 560.0 + rng.uniform(-14, 14)
        high = 175.0 * max(1.0 - t * t, 0.0) ** 0.6 + 22.0
        lb.icosphere(m, (x, high * 0.34, 60.0 * t * t), high * 0.72, "rock", rng, 0.6, 0.12, lambda *_: (0.55, 0.45, 0.33))
        if 1 < n < 14:
            top = high * 0.34 + high * 0.72 * 0.55
            lb.sweep(m, [(x, top - 14, 60.0 * t * t), (x + 26, top + high * 0.3, 60.0 * t * t)], [high * 0.14, high * 0.02], 4, "rock",
                     col_fn=lambda q, s: (0.6, 0.5, 0.38), rng=rng)
    return m


def vista_lean_tower():
    """One of the ancients' towers, sunk to its knees and leaning."""
    m = lb.Mesh()
    rng = np.random.RandomState(9)
    height, lean = 520.0, 0.19
    y = -20.0
    for top, r0, r1 in ((140.0, 58.0, 46.0), (290.0, 42.0, 34.0), (420.0, 30.0, 25.0), (height, 21.0, 16.0)):
        lb.frustum(m, lean * (y + top) / 2, 0, y, top, r0, r1, 8, "native_stone", rot=math.pi / 8, rng=rng)
        lb.frustum(m, lean * top, 0, top - 7, top + 8, r1 * 1.4, r1 * 1.3, 8, "native_stone", rot=math.pi / 8, bottom=True)
        y = top
    for k in range(3):
        a = 2.1 * k
        lb.sweep(m, [(lean * height + 14 * math.cos(a), height, 14 * math.sin(a)),
                     (lean * height + 24 * math.cos(a), height + 70 - 16 * k, 24 * math.sin(a))], [5.0, 1.5], 4, "native_stone")
    return m


VISTA = [
    ("tower_leaning", vista_lean_tower, {"min_distance": 900, "max_distance": 2600, "count": [1, 1]}),
    ("sleeper", vista_sleeper, {"min_distance": 1100, "max_distance": 2400, "count": [1, 1]}),
    ("grove_a", lambda: vista_grove(41, 5, 75.0, 110.0, 230.0), {"min_distance": 520, "max_distance": 1300, "count": [3, 4]}),
    ("grove_b", lambda: vista_grove(42, 3, 60.0, 80.0, 160.0), {"min_distance": 460, "max_distance": 900, "count": [2, 3]}),
    ("tree_great", lambda: vista_grove(43, 1, 10.0, 420.0, 420.0), {"min_distance": 1200, "max_distance": 2800, "count": [1, 1]}),
    ("ridge_a", lambda: lb.vista_mountains(44, 2600.0, 170.0, 420.0), {"min_distance": 1900, "max_distance": 3800, "count": [2, 2]}),
]

VISTA += shapes.FAR

SLABS = {"slab_a": (7801, 2.7, 3.0), "slab_b": (7802, 2.3, 2.6), "slab_c": (7803, 2.9, 2.4)}


def export_slabs(out_dir):
    folder = os.path.join(out_dir, "slabs")
    os.makedirs(folder, exist_ok=True)
    materials = lb.make_materials()
    for name, (seed, sx, sz) in SLABS.items():
        lb._clear_scene()
        obj = lb.mesh_object(name, sunken_slab(seed, sx, sz), materials)
        lb.export_objects(os.path.join(folder, name + ".glb"), [obj])
    print("[slabs] %d -> %s" % (len(SLABS), folder))


# ---------------------------------------------------------------------------------------------------------
# Boxes under what reaches out of them
# ---------------------------------------------------------------------------------------------------------

# Models that reach out of the boxes they are built with (a spine along the ground, fallen boards, a deck): more boxes
# are laid under them in the JSON, so that enemies and chest places know of them. The .glb does not change.
COVERED = ("wm_giant_", "wm_vista_", "wm_scene_fallen", "wm_scene_jetty", "wm_scene_boat")
COVER_CELL = 0.5  # a cell of the game's height grid (Level.HCELL)
COVER_BAND = (0.3, 1.75)  # the heights over the ground that a walker runs into


def covers(h, w, d, props):
    """Boxes under every part of the model at walking height that no box holds. None of them is wider than a metre
    along z, so none counts as a high place for a chest (Level.HIGH_SIZE)."""
    cells = {}  # (row, column) of the height grid -> (lowest ground, highest point)
    for mesh in (props.solid, props.aerial):
        for face in mesh.f:
            a, b, c = (np.array(mesh.v[i]) for i in face)
            steps = max(int(math.ceil(max(np.linalg.norm(a - b), np.linalg.norm(b - c), np.linalg.norm(c - a)) / 0.2)), 1)
            for i in range(steps + 1):
                for j in range(steps + 1 - i):
                    x, y, z = a + (b - a) * (i / steps) + (c - a) * (j / steps)
                    if abs(x) >= w * 5 or abs(z) >= d * 5:
                        continue
                    ground = lb.tri_height(h, w, d, x, z)
                    if not COVER_BAND[0] <= y - ground <= COVER_BAND[1]:
                        continue
                    key = (math.floor(z / COVER_CELL), math.floor(x / COVER_CELL))
                    # The height grid asks at the middle of a cell, so that is where a box must be.
                    mz, mx = ((k + 0.5) * COVER_CELL for k in key)
                    if any(abs(mx - bx) <= sx / 2 and abs(mz - bz) <= sz / 2 for bx, _, bz, sx, _, sz in props.boxes):
                        continue
                    low, high = cells.get(key, (ground, y))
                    cells[key] = (min(low, ground), max(high, y))
    runs = {}  # (first column, last column) -> the rows that have just this run
    for row in sorted({key[0] for key in cells}):
        cols = sorted(key[1] for key in cells if key[0] == row)
        start = prev = cols[0]
        for col in cols[1:] + [None]:
            if col is None or col != prev + 1:
                runs.setdefault((start, prev), []).append(row)
                start = col
            prev = col
    boxes = []
    for (first, last), rows in sorted(runs.items()):
        while rows:
            take = rows[:2] if len(rows) > 1 and rows[1] == rows[0] + 1 else rows[:1]
            rows = rows[len(take):]
            got = [cells[(row, col)] for row in take for col in range(first, last + 1)]
            low = min(g[0] for g in got) - 0.3
            high = max(g[1] for g in got)
            box = ((first + last + 1) * 0.5 * COVER_CELL, (low + high) / 2, (take[0] + take[-1] + 1) * 0.5 * COVER_CELL,
                   (last - first + 1) * COVER_CELL, high - low, len(take) * COVER_CELL)
            boxes.append([round(float(v), 3) for v in box])
    return boxes


_piece_json = lb.piece_json


def mire_piece_json(spec, h, props, has_glb):
    out = _piece_json(spec, h, props, has_glb)
    if spec["id"].startswith(COVERED):
        out["boxes"] = out["boxes"] + covers(h, spec["size"][0], spec["size"][1], props)
    return out


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = argv[argv.index("--out") + 1] if "--out" in argv else DEFAULT_OUT
    if "--out" not in argv:
        sys.argv += (["--"] if "--" not in sys.argv else []) + ["--out", out]
    only = "--only" in argv
    lb.SPECS.clear()
    lb.catalogue = catalogue
    lb.weather = mire_weather
    lb.piece_json = mire_piece_json
    lb.SCATTER = SCATTER
    lb.VISTA = VISTA
    lb.main()
    if only:
        return
    export_slabs(out)
    lb.SPECS.clear()
    lb.catalogue = scene_catalogue
    lb.SCATTER = {}
    lb.VISTA = []
    sys.argv[sys.argv.index("--out") + 1] = os.path.join(out, "scenes")
    sys.argv += ["--no-scatter", "--no-vista"]
    lb.main()


if __name__ == "__main__":
    main()
