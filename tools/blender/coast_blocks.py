"""Builds the pieces, the scatter models and the far scenery of the second planet, the ashen coast: the shore
of a dead sea and what is left of the natives' harbours there.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/coast_blocks.py -- --out mods/core/level/ashen_coast

It takes the options of level_blocks.py, and it is level_blocks.py that validates and exports: this file only
brings its own catalogue. The contract is docs/level-blocks.md.

What makes the pieces of this planet:
- the harbours: quays, piers over sunken basins, causeways, terraces, a walled hall, an aqueduct, beacons;
- basalt: columns that climb in steps of 0.5 m, sea stacks;
- wrecks: hulls, ribs, anchors;
- the stone is the stone of the ancients' towers, stained: wet and dark at the foot, a pale crust of salt where
  the tide stands.

The ground around a piece is lowered into tidal flats by the planet's generator (mods/core/planet_ashen_coast.gd),
so a piece stands on y = 0 and only digs where it wants deep water next to it (the piers).
"""

import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import level_blocks as lb  # noqa: E402

DEFAULT_OUT = "mods/core/level/ashen_coast"
HIGH_WATER = -0.15  # where the tide stands at its highest (the planet's "tide" definition)


# ---------------------------------------------------------------------------------------------------------
# The stain of the sea (in place of level_blocks.weather: no moss, a tide line)
# ---------------------------------------------------------------------------------------------------------

def salt_weather(m, ground, seed, moss=0.5):
    """Colour in the vertex colours: noise, a wet dark foot, a pale salt crust above it, a little dead weed."""
    if m.empty() or "reed" in m.mat:
        return
    xs = np.array([v[0] for v in m.v])
    ys = np.array([v[1] for v in m.v])
    zs = np.array([v[2] for v in m.v])
    broad = lb.value_noise(seed, xs, zs, 5.0) * 0.5 + lb.value_noise(seed + 1, xs + ys * 0.7, zs - ys, 1.7) * 0.5
    fine = lb.value_noise(seed + 2, xs * 1.3 + ys, zs * 1.3, 0.55)
    for i, (x, y, z) in enumerate(m.v):
        k = 0.74 + 0.18 * float(broad[i]) + 0.08 * float(fine[i])
        r, g, b = (c * k for c in m.col[i])
        line = y - HIGH_WATER + 0.12 * float(fine[i])
        wet = math.exp(-max(line, 0.0) / 0.5)  # 1 under the water line, fading above
        r, g, b = r * (1 - 0.45 * wet), g * (1 - 0.4 * wet), b * (1 - 0.34 * wet)
        salt = math.exp(-((line - 0.75) / 0.32) ** 2) * (0.6 + 0.4 * float(broad[i]))
        r, g, b = r + 0.42 * salt, g + 0.43 * salt, b + 0.45 * salt
        near = math.exp(-max(y - ground(x, z), 0.0) / 1.2)
        weed = moss * near * 0.35 * max(float(broad[i]), 0.0)
        r, g, b = r * (1 - weed) + 0.34 * weed, g * (1 - weed) + 0.42 * weed, b * (1 - weed) + 0.36 * weed
        m.col[i] = (min(r, 1.0), min(g, 1.0), min(b, 1.0))


# ---------------------------------------------------------------------------------------------------------
# Parts
# ---------------------------------------------------------------------------------------------------------

def hex_column(p, x, z, r, top, mat="rock", tint=1.0, bottom=-0.05):
    """A basalt column: a six sided prism with a slightly narrower cap; its box is the bounding box."""
    box = [round(v, 3) for v in (x, (bottom + top) / 2, z, 2 * r, top - bottom, math.sqrt(3.0) * r)]
    p.boxes.append(box)
    own = lb.look_rng(x, z, top)

    def ring(y, k):
        return [(x + r * k * math.cos(i * math.pi / 3), y, z + r * k * math.sin(i * math.pi / 3)) for i in range(6)]

    cap = min(0.1, (top - bottom) * 0.25)
    faces = lb.prism([ring(bottom, 1.0), ring(top - cap, 0.985), ring(top, 0.88)], 1.25)
    if own.uniform() < 0.55:  # a corner knocked off
        faces = lb.chip(faces, own, r * 0.4, 1)
    lb.add_solid(p.solid, faces, mat, own, tint * own.uniform(0.85, 1.12))


def column_field(p, cx, cz, r, levels, rings, seed, peak=(0, 0), needles=0, gap=0.12):
    """Basalt columns in a honeycomb round (cx, cz), `rings` rings wide. The height falls by one step of 0.5 m
    per ring of distance from the peak cell, so the peak can always be climbed; `needles` columns on the far side
    stand much higher. Returns (x, z, top) of the peak."""
    rng = np.random.RandomState(seed)

    def pos(q, s):
        return cx + 1.5 * r * q, cz + math.sqrt(3.0) * r * (s + q / 2.0)

    def dist(q, s):
        return (abs(q) + abs(s) + abs(q + s)) // 2

    cells = [(q, s) for q in range(-rings, rings + 1) for s in range(-rings, rings + 1) if dist(q, s) <= rings]
    far = sorted((c for c in cells if dist(c[0] - peak[0], c[1] - peak[1]) >= levels - 1),
                 key=lambda c: -dist(c[0] - peak[0], c[1] - peak[1]))[:needles]
    top_of = None
    for q, s in cells:
        d = dist(q - peak[0], s - peak[1])
        x, z = pos(q, s)
        if (q, s) in far:
            top = 0.5 * levels + rng.uniform(1.2, 3.2)
        else:
            steps = levels - d
            if steps < 1 or (d >= 2 and rng.uniform() < gap):
                continue
            top = 0.5 * steps
        p.pad(x, z, r, r, 0.0)
        hex_column(p, x, z, r, round(top, 3))
        if (q, s) == peak:
            top_of = (x, z, round(top, 3))
    return top_of


def bollard(p, x, z, base, height=0.75, size=0.55, plain=False):
    """A mooring post: a square post with a heavy pale head. `plain`: of one material and without bevels, for the
    posts that stand about by the hundred."""
    p.solid_box(x, z, size, size, base - 0.05, base + height, "native_stone", bevel=0.0 if plain else 0.06)
    p.trim(x, z, size + 0.08, size + 0.08, base + height - 0.2, base + height - 0.08, "native_stone" if plain else "native_metal")


def lamp(p, x, z, base, height=3.2):
    """A broken harbour lamp: a thin post with a warm splinter that still burns."""
    p.solid_box(x, z, 0.32, 0.32, base - 0.05, base + height, "native_metal")
    m = p.aerial
    lb.frustum(m, x, z, base + height, base + height + 0.18, 0.28, 0.34, 6, "native_metal", bottom=True)
    lb.frustum(m, x, z, base + height + 0.18, base + height + 0.62, 0.16, 0.12, 6, "native_glow", bottom=True)
    lb.frustum(m, x, z, base + height + 0.62, base + height + 0.78, 0.34, 0.2, 6, "native_metal", bottom=True)


def slab(p, x, z, sx, sz, y0, y1, ribs=2):
    """One great block of harbour stone."""
    lb.ribbed_box(p, x, z, sx, sz, y0, y1, "native_stone", ribs=ribs, depth=0.2, rib_w=0.36, seams=False)


def lintel(m, a, b, thick, mat="native_stone", seed=1, glow=False):
    """A heavy beam overhead (no collision)."""
    pts = [tuple(a[i] + (b[i] - a[i]) * t for i in range(3)) for t in np.linspace(0.0, 1.0, 7)]
    lb.segmented(m, pts, [thick] * 7, mat, seed)
    if glow:
        low = [(x, y - thick * 0.96, z) for x, y, z in pts[1:-1]]
        lb.sweep(m, low, [thick * 0.1] * len(low), 4, "native_glow")


def lantern(p, cx, cz, y0, reach, height, ruin=0):
    """What is left of a beacon's lantern: a cage of mullions round a cold lamp, half of its roof gone."""
    m = p.aerial
    own = lb.look_rng(cx, cz, y0, reach)
    rise = max(min(height * 0.45, 4.2), 3.0)
    n = 6
    gone = int(own.randint(n))
    ring = [(cx + reach * 1.05 * math.cos(2 * math.pi * k / n), cz + reach * 1.05 * math.sin(2 * math.pi * k / n)) for k in range(n)]
    top = y0 + 0.3 + rise
    for k, (x, z) in enumerate(ring):
        tall = top if k != gone else y0 + rise * 0.55
        lb.sweep(m, [(x, y0, z), (x * 0.985 + cx * 0.015, tall, z * 0.985 + cz * 0.015)], [0.13, 0.11], 5, "native_metal")
        nx_, nz_ = ring[(k + 1) % n]
        if k != gone and (k + 1) % n != gone:
            lb.sweep(m, [(x, top, z), (nx_, top, nz_)], [0.16, 0.16], 5, "native_stone")
            roof = (cx, top + reach * 0.85, cz)
            a, b, c = m.vert((x, top + 0.1, z)), m.vert((nx_, top + 0.1, nz_)), m.vert(roof)
            if (k + gone) % 3:
                m.tri(a, b, c, "native_metal", 0.9, (cx, top - 1.0, cz))
                m.tri(a, b, c, "native_metal", 0.6, (cx, top + 9.0, cz))
    mid = y0 + 0.3 + rise * 0.55
    lb.frustum(m, cx, cz, mid - 0.7, mid - 0.1, 0.18, 0.5, 6, "native_metal", bottom=True)
    lb.frustum(m, cx, cz, mid - 0.1, mid + 0.55, 0.42, 0.3, 6, "native_glow", bottom=True)
    lb.frustum(m, cx, cz, mid + 0.55, mid + 0.95, 0.5, 0.1, 6, "native_metal", bottom=True)


def ribs(m, z0, z1, n, half, height, seed, keel_y=0.3, mat="native_metal", thick=0.45, broken=0.35, lean=0.18):
    """The frames of a hull: curved ribs on both sides of a keel along z, some broken short."""
    rng = np.random.RandomState(seed)
    for i in range(n):
        z = z0 + (z1 - z0) * i / max(n - 1, 1)
        swell = math.sin(math.pi * (i + 0.8) / (n + 0.6)) ** 0.6
        for side in (-1, 1):
            most = 1.0 if rng.uniform() > broken else rng.uniform(0.3, 0.65)
            path = []
            for t in np.linspace(0.0, most, 9):
                ang = t * math.pi * 0.62
                x = side * half * swell * math.sin(ang) * 1.12
                y = keel_y + height * swell * (1.0 - math.cos(ang)) / (1.0 - math.cos(math.pi * 0.62))
                path.append((x, y, z + lean * y * (i / n - 0.5)))
            radii = [thick * (1.0 - 0.6 * t / max(most, 1e-6) * most) for t in np.linspace(0.0, most, 9)]
            lb.sweep(m, path, radii, 5, mat, rng=rng)


def hull_plates(m, spots, seed, mat="native_metal"):
    """Torn plates of a hull, leaning: (x, y, z, angle, length, height, tilt) each."""
    rng = np.random.RandomState(seed)
    for x, y, z, ang, length, height, tilt in spots:
        dx, dz = math.cos(ang), math.sin(ang)
        ox, oz = -dz * tilt * height, dx * tilt * height
        corners = [(x - dx * length / 2, y, z - dz * length / 2), (x + dx * length / 2, y, z + dz * length / 2),
                   (x + dx * length * 0.38 + ox, y + height * rng.uniform(0.7, 1.0), z + dz * length * 0.38 + oz),
                   (x - dx * length * 0.3 + ox, y + height * rng.uniform(0.9, 1.15), z - dz * length * 0.3 + oz)]
        t = 0.14
        back = [(cx - dz * t, cy, cz + dx * t) for cx, cy, cz in corners]
        lb.add_solid(m, lb.prism([corners, back], 1.0), mat, rng, rng.uniform(0.75, 1.0))


# ---------------------------------------------------------------------------------------------------------
# Pieces: ground, rock and small ruins (the filler)
# ---------------------------------------------------------------------------------------------------------

def columns(seed, cx, cz, r, levels, rings, needles=0, peak=(0, 0)):
    def build(f, p):
        top = column_field(p, cx, cz, r, levels, rings, seed, peak, needles)
        p.lookouts.append(top)
        return 0.06 * f.noise(seed, 5.0, 2) * f.window(2.0)
    return build


def bollards(seed, axis, offset, count, spacing, chain=True):
    """A row of mooring posts with a slack chain."""
    def build(f, p):
        rng = p.rng
        pts = []
        for i in range(count):
            u = (i - (count - 1) / 2) * spacing
            x, z = (u, offset) if axis == "x" else (offset, u)
            h = round(float(rng.uniform(0.85, 1.3)), 2)
            p.structure_pad(x, z, 0.5, 0.5)
            bollard(p, x, z, 0.0, h, 0.7, plain=True)
            pts.append((x, h - 0.15, z))
        if chain:
            for i, (a, b) in enumerate(zip(pts[:-1], pts[1:])):
                if (i + seed) % 3:
                    lb.cable(p.aerial, a, b, 0.55, 0.07, 4, "native_stone")
        return 0.08 * f.noise(seed, 5.0, 2) * f.window(2.0)
    return build


def pilings(seed, turn):
    """Thick stone piles of a jetty that has lost its deck: they climb like stepping stones."""
    def build(f, p):
        spots = [(-2.4, -1.2, 0.5), (-1.2, -0.6, 1.0), (0.0, -1.0, 1.5), (1.2, -0.4, 2.0), (1.4, 0.8, 2.5)]
        if turn:
            spots = [(z, x, h) for x, z, h in spots]
        for x, z, h in spots:
            p.structure_pad(x, z, 0.7, 0.7)
            p.solid_box(x, z, 1.35, 1.35, -0.05, h, "native_stone", bevel=0.12 if h >= 1.5 else 0.0)
        p.lookouts.append((spots[-1][0], spots[-1][1], spots[-1][2]))
        for x, z, h in ((-1.8, 2.4, 1.3), (2.8, -2.6, 3.4)):
            if turn:
                x, z = z, x
            p.structure_pad(x, z, 0.5, 0.5)
            p.solid_box(x, z, 0.9, 0.9, -0.05, h, "native_stone", worn=True)
        return 0.09 * f.noise(seed, 5.0, 2) * f.window(2.0)
    return build


def slates(seed, rocks, amp=0.18):
    """Flat shelves of dark slate breaking out of the ground."""
    def build(f, p):
        for n, (cx, cz, sx, sz, sy) in enumerate(rocks):
            p.rock(cx, cz, sx, sz, sy)
        return amp * f.noise(seed, 5.0, 2) * f.window(2.0)
    return build


def walls(seed, layout, posts=()):
    base = lb.make_walls(seed, layout)

    def build(f, p):
        h = base(f, p)
        for x, z in posts:
            p.structure_pad(x, z, 0.4, 0.4)
            lamp(p, x, z, 0.0)
        return h
    return build


def anchor(seed):
    """A colossal anchor left on the flats, its flukes bitten into a heap of stones."""
    def build(f, p):
        rng = p.rng
        for cx, cz, sx, sz, sy in ((-3.4, -2.8, 3.0, 2.6, 1.5), (3.6, -2.4, 2.6, 3.0, 1.2), (0.0, 1.8, 2.2, 2.0, 0.9)):
            p.rock(cx, cz, sx, sz, sy, base=0.0)
        m = p.aerial
        shank = [(0.0, 0.2, -3.2), (0.3, 3.4, -0.4), (0.7, 7.6, 2.4)]
        lb.sweep(m, shank, [0.95, 0.75, 0.6], 6, "native_metal", rng=rng)
        arms = [(4.6 * math.sin(a), 0.2 + 3.0 * (1 - math.cos(a)), -3.2 - 1.0 * (1 - math.cos(a)))
                for a in np.linspace(-1.45, 1.45, 13)]
        lb.sweep(m, arms, [0.3 + 0.55 * math.cos(a) for a in np.linspace(-1.45, 1.45, 13)], 6, "native_metal", rng=rng)
        for tip, back in ((arms[0], arms[1]), (arms[-1], arms[-2])):
            d = np.subtract(tip, back)
            d = d / np.linalg.norm(d)
            lb.sweep(m, [tip, tuple(np.add(tip, d * 1.6))], [0.9, 0.06], 4, "native_metal", rng=rng)
        stock = [(-2.6, 6.2, 1.5), (3.6, 6.9, 1.3)]
        lb.sweep(m, stock, [0.4, 0.4], 6, "native_metal", rng=rng)
        ring = [(0.7 + 1.3 * math.cos(a), 8.9 + 1.3 * math.sin(a), 3.1 + 0.3 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 16, endpoint=False)]
        lb.sweep(m, ring, [0.28] * 16, 5, "native_metal", closed=True, rng=rng)
        lb.cable(m, (0.7, 10.0, 3.4), (3.8, 0.1, 4.0), 3.0, 0.2, 10)
        return 0.12 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


# ---------------------------------------------------------------------------------------------------------
# Pieces: the harbours
# ---------------------------------------------------------------------------------------------------------

def quay(seed, flip):
    """A quay: a deck two metres up, mooring posts along its edge, the stump of a crane."""
    def build(f, p):
        rng = p.rng
        s = -1.0 if flip else 1.0
        p.structure_pad(s * 1.0, 0.0, 6.8, 5.2)
        slab(p, s * 1.0, -0.6, 11.0, 8.0, -0.05, 2.0, ribs=4)
        lb.stairs(p, s * -4.5, -0.6, (-s, 0), 3, 1.0, 3.2)
        for x in (-3.0, 0.0, 3.0, 5.8):
            bollard(p, s * x, 2.95, 2.0, 0.8 if x != 3.0 else 0.45)
        slab(p, s * 5.0, -3.6, 2.6, 2.0, 2.0, 3.5, ribs=2)
        lamp(p, s * -3.8, -3.9, 2.0)
        m = p.aerial
        lb.sweep(m, [(s * 5.0, 3.4, -3.6), (s * 5.4, 7.6, -3.2)], [0.55, 0.3], 6, "native_metal", rng=rng)
        lb.sweep(m, [(s * 5.4, 7.6, -3.2), (s * 1.6, 8.6, 3.8)], [0.3, 0.16], 5, "native_metal", rng=rng)
        lb.cable(m, (s * 1.6, 8.6, 3.8), (s * 2.6, 3.2, 4.4), 0.2, 0.06, 5)
        p.lookouts.append((s * 1.0, -0.6, 2.0))
        lb.rubble(p, 0.0, 0.0, 5, 8.2, 8.2, avoid=[(s * 0.0, -0.6, 16.0, 10.0)])
        return 0.08 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def quay_two_level(seed):
    """A long quay in two levels: the lower one by the water, the upper one a storehouse floor with its walls."""
    def build(f, p):
        rng = p.rng
        p.structure_pad(0.0, 0.0, 13.0, 8.2)
        slab(p, -2.0, 2.4, 18.0, 6.0, -0.05, 1.5, ribs=5)
        slab(p, 1.5, -3.6, 13.0, 6.0, -0.05, 3.0, ribs=4)
        lb.stairs(p, -11.0, 2.4, (-1, 0), 2, 1.0, 3.0)  # ground to the lower deck
        lb.stairs(p, -5.0, -2.2, (-1, 0), 2, 1.1, 2.4, base=1.5)  # lower deck to the storehouse floor
        lb.stairs(p, 8.0, -3.6, (1, 0), 5, 1.0, 3.0)  # and from the ground at the far end
        for x in (-8.0, -4.0, 0.0, 4.0, 6.6):
            bollard(p, x, 5.0, 1.5, float(rng.uniform(0.5, 0.85)))
        for x0, x1, h in ((-3.6, -0.4, 4.9), (0.6, 2.4, 4.0), (4.6, 7.8, 5.4)):
            p.solid_box((x0 + x1) / 2, -6.15, x1 - x0, 0.9, 3.0, h, "native_stone", bevel=0.07, worn=True)
        for x in (-2.0, 3.0):
            lb.column(p, x, -4.2, 0.9, 3.0, 3.0 + float(rng.uniform(1.2, 2.2)))
        lamp(p, 6.6, -1.4, 3.0)
        p.lookouts.append((2.0, -2.0, 3.0))
        lb.rubble(p, 0.0, 0.0, 6, 13.0, 8.2, avoid=[(-1.0, -0.6, 23.0, 13.0)])
        return 0.08 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def pier(seed, broken_end):
    """A stone pier across a sunken basin. The basin floods when the tide comes in; the deck stays dry."""
    def build(f, p):
        rng = p.rng
        deck = 2.0
        zs = [(-10.0, -6.0), (-6.0, -2.0), (-2.0, 2.0), (2.0, 6.0), (6.0, 10.0)]
        for i, (z0, z1) in enumerate(zs):
            if broken_end and i == 3:  # a gap with a lower fallen slab to jump down to
                p.solid_box(0.3, (z0 + z1) / 2, 2.6, z1 - z0, -1.2, 0.5, "native_stone", bevel=0.1, worn=True)
                p.solid_box(0.0, z0 + 0.6, 2.8, 1.2, -1.2, 1.25, "native_stone", bevel=0.1)
                p.solid_box(0.0, z1 - 0.6, 2.8, 1.2, -1.2, 1.25, "native_stone", bevel=0.1)
                continue
            p.solid_box(0.0, (z0 + z1) / 2, 2.6, z1 - z0 - 0.6, -1.2, deck - 0.32, "native_stone", bevel=0.05)
            p.solid_box(0.0, (z0 + z1) / 2, 3.0, z1 - z0, deck - 0.32, deck, "native_stone", bevel=0.08)
            p.solid_box(0.0, z0 + 0.3, 3.2, 0.6, -1.2, deck - 0.32, "native_stone", bevel=0.1)
        for z in (-10.0, 10.0):
            lb.stairs(p, 0.0, z, (0, int(math.copysign(1, z))), 3, 1.0, 3.0)
        lb.shards(p.aerial, -2.7, -9.0, -1.2, 10.0, 0.75, 0.45, seed)
        for z, side in ((-8.0, -1), (-3.0, 1), (7.0, -1)):
            bollard(p, side * 1.15, z, deck, float(rng.uniform(0.5, 0.8)), 0.5)
        lamp(p, 1.2, 9.2, deck)
        for x, z, h in ((-3.0, -5.5, 0.4), (3.2, -1.0, 0.9), (-3.1, 4.2, -0.2), (3.0, 7.0, 0.3)):
            p.solid_box(x, z, 0.8, 0.8, -1.2, h, "native_stone", bevel=0.1, worn=True)
        p.lookouts.append((0.0, -8.6, deck))
        floor = -1.15 * lb.smoothstep(f.ex / 3.0) * lb.smoothstep((9.5 - np.abs(f.Z)) / 3.6)
        return floor + 0.07 * f.noise(seed, 4.0, 2) * f.window(2.0)
    return build


def causeway(seed):
    """A narrow road raised high between two shallow cuts, under what is left of an arched way."""
    def build(f, p):
        rng = p.rng
        top = 2.0
        for z0, z1, w in ((-6.8, -2.4, 2.6), (-2.4, 2.0, 2.4), (2.0, 6.8, 2.6)):
            p.solid_box(0.0, (z0 + z1) / 2, w, z1 - z0, top - 0.45, top, "native_stone", bevel=0.09)
        for z in (-6.0, -2.2, 2.2, 6.0):  # the piers under the road, the sea's way between them
            p.solid_box(0.0, z, 2.2, 1.6, -0.95, top - 0.45, "native_stone", bevel=0.08)
        for z in (-6.8, 6.8):
            lb.stairs(p, 0.0, z, (0, int(math.copysign(1, z))), 3, 0.95, 2.8)
        for z, side in ((-5.0, 1), (-0.5, 1), (4.0, -1)):
            bollard(p, side * 1.0, z, top, float(rng.uniform(0.35, 0.7)), 0.4)
        m = p.aerial
        for side in (-1, 1):
            p.solid_box(side * 2.0, -2.2, 0.9, 0.9, -0.95, 4.6, "native_stone", bevel=0.08, worn=True)
        lintel(m, (-2.0, 5.2, -2.2), (2.0, 5.0, -2.2), 0.45, seed=seed, glow=True)
        lb.shards(m, 2.0, 2.2, -0.9, 8.5, 0.7, 0.45, seed + 1)
        p.lookouts.append((0.0, 0.0, top))
        cut = -0.9 * lb.smoothstep(f.ex / 3.0) * lb.smoothstep((8.0 - np.abs(f.Z)) / 3.0)
        return cut + 0.06 * f.noise(seed, 4.0, 2) * f.window(2.0)
    return build


def terrace(seed, turn):
    """The steps of a great embankment: three decks, each over the one below, a broken tower on the top one."""
    def build(f, p):
        rng = p.rng
        s = -1.0 if turn else 1.0
        p.structure_pad(0.0, -1.0, 11.5, 10.0)
        slab(p, 0.0, -1.0, 20.0, 16.0, -0.05, 1.5, ribs=5)
        slab(p, s * 2.0, -2.5, 13.0, 10.0, 1.5, 3.0, ribs=4)
        slab(p, s * 4.0, -3.5, 7.0, 6.0, 3.0, 4.5, ribs=2)
        lb.stairs(p, s * -2.0, 7.0, (0, 1), 2, 1.0, 4.0)
        lb.stairs(p, s * -10.0, -1.0, (-int(s), 0), 2, 1.0, 4.0)
        lb.stairs(p, s * -1.0, 2.5, (0, 1), 2, 1.0, 3.0, base=1.5)
        lb.stairs(p, s * 0.5, -3.5, (-int(s), 0), 2, 1.0, 2.6, base=3.0)
        for x in (-7.5, -4.0, 4.5, 8.0):
            bollard(p, s * x, 6.3, 1.5, float(rng.uniform(0.5, 0.85)))
        for x, z, h in ((-7.0, -6.0, 6.4), (-7.0, -0.5, 4.0), (9.0, 1.0, 5.2)):
            lb.column(p, s * x, z, 1.1, 1.5, h)
        p.solid_box(s * 4.0, -6.1, 5.6, 0.7, 4.5, 6.4, "native_stone", bevel=0.07, worn=True)
        p.solid_box(s * 6.6, -5.0, 1.6, 1.6, 4.5, 7.5, "native_stone", bevel=0.1)
        lb.shards(p.aerial, s * 6.6, -5.0, 7.4, 15.0, 0.95, 0.6, seed)
        lamp(p, s * 6.6, -1.4, 4.5)
        p.lookouts.append((s * 3.0, -2.6, 4.5))
        lb.rubble(p, 0.0, 0.0, 9, 13.0, 13.0, avoid=[(0.0, -0.4, 24.0, 19.0)])
        return 0.08 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def terrace_small(seed):
    """Two high decks and the stump of a tower: a watch over the flats."""
    def build(f, p):
        rng = p.rng
        p.structure_pad(0.0, 0.0, 7.6, 7.4)
        slab(p, 0.5, 0.0, 10.0, 10.0, -0.05, 2.0, ribs=3)
        slab(p, 2.0, -1.5, 5.0, 5.0, 2.0, 4.0, ribs=2)
        lb.stairs(p, -4.5, 2.0, (-1, 0), 3, 1.0, 3.0)
        lb.stairs(p, -0.5, -1.5, (-1, 0), 3, 1.0, 2.4, base=2.0)
        for x, z in ((-3.6, -4.2), (4.6, 4.0)):
            lb.column(p, x, z, 0.9, 2.0, float(rng.uniform(3.6, 5.2)))
        p.solid_box(2.0, -3.65, 4.6, 0.7, 4.0, 5.6, "native_stone", bevel=0.07, worn=True)
        lb.shards(p.aerial, 4.0, -3.5, 3.9, 12.5, 0.85, 0.6, seed)
        bollard(p, 1.0, 4.4, 2.0, 0.7)
        p.lookouts.append((2.0, -1.5, 4.0))
        lb.rubble(p, 0.0, 0.0, 5, 8.2, 8.2, avoid=[(-0.6, 0.0, 16.0, 11.6)])
        return 0.08 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def aqueduct(seed):
    """A high walk on a wall across three blocks: narrow, three metres up, stairs at both ends."""
    def build(f, p):
        rng = p.rng
        top = 3.0
        p.structure_pad(0.0, 0.0, 3.4, 14.4)
        for z0, z1 in ((-9.0, -3.2), (3.2, 9.0)):
            slab(p, 0.0, (z0 + z1) / 2, 2.6, z1 - z0, -0.05, top, ribs=2)
        slab(p, 0.0, 0.0, 6.0, 6.4, -0.05, top, ribs=2)  # the landing in the middle
        for z in (-9.0, 9.0):
            lb.stairs(p, 0.0, z, (0, int(math.copysign(1, z))), 5, 1.0, 2.6)
        for z, length, side in ((-7.2, 2.4, -1), (-4.4, 1.2, 1), (5.0, 2.8, -1), (7.8, 1.4, 1)):
            p.solid_box(side * 1.1, z, 0.4, length, top, top + float(rng.uniform(0.45, 0.8)), "native_stone", bevel=0.05, worn=True)
        for x in (-2.5, 2.5):
            for z in (-2.7, 2.7):
                lb.column(p, x, z, 0.8, top, top + float(rng.uniform(0.9, 2.4)))
        lamp(p, 2.4, 0.0, top)
        lintel(p.aerial, (-2.5, top + 3.4, -2.7), (2.5, top + 3.2, -2.7), 0.42, seed=seed, glow=True)
        p.lookouts.append((0.0, 0.0, top))
        lb.rubble(p, 0.0, 0.0, 5, 3.2, 8.0, rmax=1.1, avoid=[(0.0, 0.0, 6.4, 6.8), (0.0, 0.0, 2.8, 28.5)])
        return 0.07 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def gate(seed):
    """The sea gate of a harbour: two heavy pylons, a beam across them, a sunken road between."""
    def build(f, p):
        rng = p.rng
        p.structure_pad(0.0, 0.0, 8.4, 5.0)
        for side in (-1, 1):
            x = side * 5.6
            slab(p, x, 0.0, 4.2, 5.0, -0.05, 1.5, ribs=2)
            slab(p, x, 0.0, 3.0, 3.4, 1.5, 7.0, ribs=2)
            lb.shards(p.aerial, x, 0.0, 6.9, 15.0 if side > 0 else 11.5, 1.35, 0.75, seed * 3 + side)
        lb.stairs(p, -5.6, 2.5, (0, 1), 2, 1.0, 2.4)
        lintel(p.aerial, (-5.6, 9.2, 0.0), (5.6, 9.6, 0.0), 0.85, seed=seed, glow=True)
        lintel(p.aerial, (-5.6, 7.4, 1.0), (1.0, 5.4, 1.4), 0.45, "native_metal", seed + 1)  # fallen at one end
        for x0, x1, sag in ((-4.6, 2.0, 2.4), (-1.0, 4.6, 1.4)):
            lb.cable(p.aerial, (x0, 9.0, 0.2), (x1, 9.3, -0.2), sag, 0.09, 9)
        for x, z in ((-2.6, -3.2), (2.6, 3.2)):
            p.structure_pad(x, z, 0.5, 0.5)
            bollard(p, x, z, 0.0, 1.0, 0.8)
        p.lookouts.append((-5.6, 2.2, 1.5))
        lb.rubble(p, 0.0, 0.0, 4, 8.0, 8.0, avoid=[(-5.6, 0.0, 5.0, 7.0), (5.6, 0.0, 5.0, 6.0), (0.0, 0.0, 6.4, 16.0)])
        return 0.08 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def crane(seed):
    """A loading crane of the natives: a plinth, a mast, a long arm and what hangs from it."""
    def build(f, p):
        rng = p.rng
        p.structure_pad(-1.0, 0.0, 6.0, 5.2)
        slab(p, -1.5, 0.0, 7.0, 7.0, -0.05, 1.5, ribs=3)
        lb.stairs(p, -5.0, 1.6, (-1, 0), 2, 1.0, 2.6)
        slab(p, -1.5, -1.0, 2.6, 2.6, 1.5, 5.0, ribs=2)
        m = p.aerial
        lb.shards(m, -1.5, -1.0, 4.9, 13.5, 1.15, 0.7, seed)
        lb.sweep(m, [(-1.5, 12.6, -1.0), (8.6, 14.4, 2.2)], [0.62, 0.28], 6, "native_metal", rng=rng)
        lb.sweep(m, [(-1.5, 12.6, -1.0), (-6.4, 11.2, -2.6)], [0.6, 0.42], 6, "native_metal", rng=rng)
        lb.sweep(m, [(-1.5, 16.0, -1.0), (8.6, 14.4, 2.2)], [0.1, 0.1], 4, "native_metal")
        lb.sweep(m, [(-1.5, 13.4, -1.0), (-1.5, 16.2, -1.0)], [0.34, 0.2], 6, "native_metal", rng=rng)
        lb.sq_frustum(m, -6.4, -2.6, 9.6, 11.2, 0.9, 0.8, "native_stone", rng=rng, bottom=True)
        lb.cable(m, (8.0, 14.2, 2.0), (7.4, 4.6, 1.8), 0.1, 0.07, 6)
        lb.sq_frustum(m, 7.4, 1.8, 3.0, 4.6, 0.85, 0.7, "native_stone", rng=rng, bottom=True)
        for x, z, h in ((1.0, 2.6, 2.2), (-4.0, -2.8, 2.6)):
            lb.column(p, x, z, 0.9, 1.5, h)
        p.lookouts.append((0.6, 0.6, 1.5))
        lb.rubble(p, 0.0, 0.0, 5, 8.2, 8.2, avoid=[(-2.6, 0.0, 11.0, 8.6)])
        return 0.08 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def drowned_hall(seed):
    """A custom house without its roof: broken walls, two rows of piers, a gallery at the back."""
    def build(f, p):
        rng = p.rng
        hx, hz = 10.0, 8.0
        p.structure_pad(0.0, 0.0, hx + 1.0, hz + 1.0)
        lb.wall_run(p, "x", -hz, -hx, hx, 1.1, [(3.0, 4.8), (2.4, 3.2), (3.0, 5.6), (2.0, 2.8), (2.8, 4.4), (2.6, 5.0)])
        lb.wall_run(p, "x", hz, -hx, hx, 1.1, [(3.2, 2.2), (2.8, 1.2), (3.6, 0.0), (2.0, 1.6), (3.0, 2.8)])
        lb.wall_run(p, "z", -hx, -hz, hz, 1.1, [(3.0, 4.0), (2.6, 2.0), (3.0, 0.0), (2.8, 1.8)])
        lb.wall_run(p, "z", hx, -hz, hz, 1.1, [(2.6, 4.6), (3.0, 3.0), (2.4, 0.0), (3.2, 2.4)])
        slab(p, 1.5, -5.8, 13.0, 3.4, -0.05, 2.0, ribs=4)
        lb.stairs(p, -5.0, -5.8, (-1, 0), 3, 1.0, 3.0)
        for x in (-5.0, 0.0, 5.0):
            for z in (-1.4, 3.4):
                h = float(rng.uniform(2.6, 5.4))
                lb.column(p, x, z, 1.1, -0.05, h)
                if h > 4.3 and x < 5.0:
                    lintel(p.aerial, (x, h + 0.35, z), (x + 5.0, h + 0.1, z), 0.34, seed=seed + int(x) + 9)
        lamp(p, 6.6, -5.8, 2.0)
        p.solid_box(2.4, 1.0, 3.2, 1.8, -0.05, 0.5, "native_stone", bevel=0.08)
        p.lookouts.append((1.5, -5.8, 2.0))
        lb.rubble(p, 0.0, 0.0, 8, 8.4, 6.4, avoid=[(1.5, -5.8, 15.0, 3.8), (-6.4, -5.8, 3.6, 3.6), (2.4, 1.0, 3.6, 2.2),
                                                  (-5.0, 1.0, 1.5, 6.4), (0.0, 1.0, 1.5, 6.4), (5.0, 1.0, 1.5, 6.4)])
        return 0.08 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def beacon(seed, k, g, n, turns):
    """A small beacon: the stair of an ancients' tower with a lantern cage where the crown would be."""
    def build(f, p):
        extent = (k + 2) * g / 2 + 0.6
        p.structure_pad(0.0, 0.0, extent, extent)
        kept = lb.crown
        lb.crown = lantern
        try:
            lb.stair_tower(p, 0.0, 0.0, k, g, n, turns)
        finally:
            lb.crown = kept
        lb.rubble(p, 0.0, 0.0, 4, p.half[0] - 1.8, p.half[1] - 1.8, avoid=[(0.0, 0.0, extent * 2, extent * 2)])
        return 0.09 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def watch_ruin(seed):
    base = lb.make_ruined_tower(seed, 0.6, -0.5, 2, 1.5, 6, 1, 8)

    def build(f, p):
        h = base(f, p)
        lb.sweep(p.aerial, [(-4.6, 0.3, 4.4), (1.2, 4.6, -0.6)], [0.3, 0.24], 5, "native_metal")
        return h
    return build


# ---------------------------------------------------------------------------------------------------------
# Pieces: the great things
# ---------------------------------------------------------------------------------------------------------

def mega_light(seed):
    """The great light of the harbour, broken: a stepped base one can climb, a shaft, a leaning lantern."""
    def build(f, p):
        rng = p.rng
        p.structure_pad(0.0, 0.0, 13.0, 13.0)
        slab(p, 0.0, 0.0, 17.0, 17.0, -0.05, 1.5, ribs=5)
        slab(p, 0.0, 0.0, 11.0, 11.0, 1.5, 3.0, ribs=4)
        slab(p, 0.0, 0.0, 6.0, 6.0, 3.0, 10.0, ribs=3)
        lb.stairs(p, -8.5, 3.0, (-1, 0), 2, 1.0, 3.4)
        lb.stairs(p, -5.5, -2.6, (-1, 0), 2, 1.0, 2.6, base=1.5)
        for x, z in ((-7.6, -7.6), (7.6, -7.6), (7.6, 7.6), (-7.6, 7.6)):
            bollard(p, x, z, 1.5, 0.9, 0.9)
        m = p.aerial
        lb.frustum(m, 0, 0, 9.9, 26.0, 4.1, 3.0, 8, "native_stone", rot=math.pi / 8, rng=rng)
        lb.frustum(m, 0, 0, 25.6, 27.4, 4.0, 3.7, 8, "native_metal", rot=math.pi / 8, bottom=True)
        lb.frustum(m, 0, 0, 27.2, 40.0, 2.8, 2.2, 8, "native_stone", rot=math.pi / 8, rng=rng)
        lb.frustum(m, 0, 0, 39.6, 41.0, 3.4, 3.1, 8, "native_metal", rot=math.pi / 8, bottom=True)
        for k in range(4):
            lb.fin(m, 0, 0, k * math.pi / 2 + math.pi / 4, 9.9, 24.0, 3.2, 6.4, 1.1, "native_stone")
            lb.seam_sq(m, 0, 0, 3.0, 10.0, 3.0, 3.0, k, 0.0, 0.16, 4.2, 8.6, push=0.0)
        lantern(p, 0.0, 0.0, 41.0, 2.6, 12.0)
        lb.frustum(m, 0, 0, 26.0, 26.5, 3.15, 3.15, 8, "native_glow", rot=math.pi / 8, bottom=True)
        for a, b, sag in (((2.4, 39.0, 0.0), (7.6, 2.0, 7.6), 6.0), ((-2.4, 40.0, 1.0), (-7.6, 2.0, -7.6), 9.0),
                          ((0.0, 27.0, -3.4), (7.6, 2.0, -7.6), 3.0)):
            lb.cable(m, a, b, sag, 0.2, 14)
        p.lookouts.append((-4.2, -2.6, 3.0))
        lb.rubble(p, 0.0, 0.0, 9, 13.0, 13.0, rmax=2.2, hmax=1.4, avoid=[(-2.0, 0.0, 22.0, 18.0)])
        return 0.09 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def mega_hull(seed):
    """The bones of a great ship of the natives, aground: a keel to climb, ribs overhead, plates still hanging."""
    def build(f, p):
        rng = p.rng
        p.structure_pad(0.0, 0.0, 6.0, 22.0)
        for z0, z1, h, w in ((-19.0, -12.0, 1.0, 2.6), (-12.0, -3.0, 1.5, 3.4), (-3.0, 7.0, 1.0, 3.4), (7.0, 16.0, 1.5, 3.0)):
            p.solid_box(0.0, (z0 + z1) / 2, w, z1 - z0, -0.05, h, "native_metal", bevel=0.25)
        for z, side in ((-15.5, 1), (2.0, -1), (11.0, 1)):
            lb.stairs(p, side * 1.3 if z < -12.0 else side * 1.5, z, (side, 0), 2 if z > 6.0 else 1, 1.0, 2.6)
        m = p.aerial
        ribs(m, -17.0, 14.0, 8, 11.0, 14.0, seed, keel_y=0.6, thick=0.7)
        lb.sweep(m, [(0.0, 1.0, 15.0), (0.0, 6.0, 19.0), (0.0, 15.0, 22.0), (0.0, 20.0, 22.6)], [1.3, 1.0, 0.7, 0.35], 6,
                 "native_metal", rng=rng)  # the stem
        hull_plates(m, [(-8.6, 1.0, -9.0, math.pi / 2, 8.0, 6.0, -0.35), (8.8, 0.8, 4.0, math.pi / 2, 9.0, 7.0, 0.32),
                        (7.4, 1.4, -13.0, math.pi / 2 - 0.2, 5.0, 4.4, 0.4), (-9.4, 0.0, 9.0, math.pi / 2 + 0.15, 7.0, 3.6, -0.5),
                        (13.5, -0.3, -2.0, 0.6, 6.0, 1.6, 0.9), (-13.0, -0.3, 2.0, 2.2, 4.0, 2.2, 1.0)], seed + 3)
        for x, z in ((-8.6, -9.0), (8.8, 4.0), (-9.4, 9.0), (7.4, -13.0)):  # where the plates meet the ground
            p.rock(x, z, 2.6, 3.4, 1.1, base=0.0)
        lb.shards(m, 0.0, -20.5, 0.0, 17.0, 1.2, 0.5, seed + 5)  # a mast
        p.solid_box(0.0, -20.5, 2.2, 2.2, -0.05, 3.0, "native_metal", bevel=0.2)
        lb.cable(m, (0.0, 16.0, -20.5), (0.0, 19.0, 22.0), 11.0, 0.18, 20)
        p.lookouts.append((0.0, -8.0, 1.5))
        lb.rubble(p, 0.0, 0.0, 10, 22.0, 22.0, rmax=2.0, hmax=1.2, avoid=[(0.0, 0.0, 9.0, 45.0)])
        return 0.16 * f.noise(seed, 7.0, 2) * f.window(2.5)
    return build


def mega_seawall(seed):
    """A sea wall taller than any wave: a walk up one end, broken arches, a gap where it gave way."""
    def build(f, p):
        rng = p.rng
        p.structure_pad(0.0, 0.0, 18.5, 8.0)
        for x0, x1, h in ((-12.0, -4.0, 5.0), (4.0, 10.0, 8.0), (10.0, 17.0, 12.0)):
            slab(p, (x0 + x1) / 2, -2.0, x1 - x0, 4.4, -0.05, h, ribs=3)
        lb.stairs(p, -12.0, -2.0, (-1, 0), 9, 0.7, 3.0)
        p.lookouts.append((-7.0, -2.0, 5.0))
        slab(p, -5.0, 2.4, 4.0, 3.0, -0.05, 2.0, ribs=2)
        lb.stairs(p, -5.0, 3.9, (0, 1), 3, 1.0, 3.0)
        m = p.aerial
        for x in (-9.0, -5.0):
            p.solid_box(x, -3.6, 0.9, 0.9, 5.0, 6.2, "native_stone", bevel=0.08, worn=True)
        for x, h in ((5.5, 8.0), (13.5, 12.0)):
            lb.shards(m, x, -2.0, h - 0.1, h + 11.0 + (6.0 if x > 10 else 0.0), 1.7, 0.8, seed + int(x))
        for a, b in (((-4.0, 4.4, -2.0), (0.0, 7.0, -2.0)), ((4.0, 4.6, -2.0), (1.6, 6.8, -2.0))):  # the broken arch
            lintel(m, a, b, 1.1, seed=seed + 2)
        lintel(m, (-4.0, 0.6, 3.0), (3.0, 0.4, 5.0), 0.9, seed=seed + 4)  # what fell from it
        p.solid_box(-1.0, 3.8, 3.0, 2.4, -0.05, 1.1, "native_stone", bevel=0.2)
        for x, sag in ((-8.0, 3.0), (12.0, 5.0)):
            lb.cable(m, (x, 8.0 if x > 0 else 5.0, -0.1), (x + 2.0, 0.2, 4.4), 1.2 + sag * 0.2, 0.15, 10)
        lb.rubble(p, 0.0, 4.0, 11, 16.0, 6.0, rmax=2.4, hmax=1.3, avoid=[(-5.0, 4.6, 5.0, 8.0), (-1.0, 3.8, 3.4, 2.8),
                                                                       (0.0, -2.0, 38.0, 5.0)])
        return 0.1 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def seastacks(seed, towers, rocks=()):
    return lb.make_monoliths(seed, towers, rocks)


def wreck(seed):
    """A barge on the flats, on its keel: low ribs and a few planks of metal."""
    def build(f, p):
        rng = p.rng
        p.structure_pad(0.0, 0.0, 10.5, 3.4)
        p.solid_box(0.0, 0.0, 18.0, 1.6, -0.05, 0.5, "native_metal", bevel=0.2)
        p.solid_box(8.0, 0.0, 3.0, 3.2, -0.05, 1.0, "native_metal", bevel=0.3)
        p.solid_box(-9.0, 0.0, 1.8, 2.4, -0.05, 1.5, "native_metal", bevel=0.3)
        m = lb.Mesh()
        ribs(m, -7.0, 6.5, 6, 4.6, 4.2, seed, keel_y=0.3, thick=0.26, broken=0.5, lean=0.1)
        # the ribs run across a keel that lies along x
        m.v = [(z, y, x) for x, y, z in m.v]
        p.aerial.f += [(a + len(p.aerial.v), c + len(p.aerial.v), b + len(p.aerial.v)) for a, b, c in m.f]
        p.aerial.v += m.v
        p.aerial.col += m.col
        p.aerial.mat += m.mat
        p.aerial.tint += m.tint
        hull_plates(p.aerial, [(-4.0, 0.1, 3.4, 0.05, 5.0, 2.2, 0.5), (3.0, 0.1, -3.6, 0.0, 6.5, 2.6, -0.45),
                               (9.6, 0.0, 2.2, 1.2, 3.0, 2.8, 0.3)], seed + 1)
        for x, z in ((-4.0, 3.4), (3.0, -3.6)):
            p.rock(x, z, 2.4, 1.6, 0.7, base=0.0)
        p.lookouts.append((8.0, 0.0, 1.0))
        return 0.14 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


# ---------------------------------------------------------------------------------------------------------
# The catalogue
# ---------------------------------------------------------------------------------------------------------

def catalogue():
    add = lb.add

    def piece(pid, size, weight, tags, build, level=None):
        add("ac_" + pid, size, weight, tags, build, level)

    # --- flats and gentle ground ---
    for n, (amp, scale) in enumerate(((0.03, 7.0), (0.05, 9.0), (0.06, 5.0))):
        piece("flat_1x1_%s" % "abc"[n], (1, 1), 9.0 - n, ["terrain"], lb.gentle(2101 + n, amp, scale))
    for n, (amp, scale, stretch, angle) in enumerate(((0.16, 5.5, 2.4, 15), (0.2, 6.5, 2.8, 100), (0.24, 4.5, 2.2, 55))):
        piece("swell_1x1_%s" % "abc"[n], (1, 1), 4.0, ["terrain"], lb.gentle(2111 + n, amp, scale, 3, 2.0, stretch, angle))
    piece("shingle_1x1_a", (1, 1), 2.0, ["terrain"], lb.knoll(2121, -0.6, 0.8, 4.2, 1.8, 35, 0.7))
    piece("shingle_1x1_b", (1, 1), 2.0, ["terrain"], lb.knoll(2122, 1.0, -0.4, 4.0, 2.2, -60, 0.6))
    piece("flats_2x2_a", (2, 2), 3.0, ["terrain"], lb.gentle(2131, 0.14, 9.0, 3, 2.5, 2.2, 30))
    piece("flats_3x3_a", (3, 3), 0.6, ["terrain"], lb.gentle(2132, 0.18, 11.0, 3, 3.0, 2.6, 120))
    piece("shingle_2x3_a", (2, 3), 0.6, ["terrain"],
          lb.hill(2133, [(-1.0, -2.0, 3.0, 11.0, 14, 1.3, 0.1), (4.0, 8.0, 2.6, 5.0, -30, 0.7, 0.0)]))
    piece("head_3x3_a", (3, 3), 0.15, ["terrain", "rocks"],
          lb.hill(2134, [(-1.5, -0.5, 11.0, 10.0, 20, 2.8, 0.15), (6.0, 6.0, 5.0, 4.0, 0, 1.0, 0.0)], noise=0.05, fade=3.0,
                  free_rocks=((-2.0, -1.0, 2.6, 2.2, 1.3), (9.5, -9.0, 3.0, 2.4, 1.6))))

    # --- slate and basalt ---
    piece("slate_1x1_a", (1, 1), 0.3, ["rocks"], slates(2141, ((-1.6, 1.2, 4.2, 2.0, 0.7), (1.8, -1.8, 2.4, 1.4, 1.2))))
    piece("slate_1x1_b", (1, 1), 0.3, ["rocks"],
          slates(2142, ((0.4, -0.3, 3.0, 4.4, 0.55), (-2.4, -2.2, 1.6, 1.4, 1.5), (2.4, 2.4, 1.2, 1.0, 0.45))))
    piece("slate_1x1_c", (1, 1), 0.3, ["rocks"], slates(2143, ((-0.8, -1.4, 5.0, 1.8, 0.9), (1.4, 1.9, 2.2, 2.0, 0.6))))
    piece("columns_1x1_a", (1, 1), 0.15, ["rocks"], columns(2151, 0.0, 0.0, 0.85, 3, 2, needles=2, peak=(0, 0)))
    piece("columns_1x1_b", (1, 1), 0.15, ["rocks"], columns(2152, 0.2, -0.3, 0.9, 3, 2, needles=1, peak=(1, -1)))
    piece("columns_1x1_c", (1, 1), 0.12, ["rocks"], columns(2153, -0.2, 0.2, 0.72, 4, 2, needles=3, peak=(-1, 0)))
    piece("columns_2x2_a", (2, 2), 0.1, ["rocks"], columns(2154, 0.0, 0.0, 1.45, 5, 3, needles=4, peak=(1, -1)))
    piece("columns_2x2_b", (2, 2), 0.08, ["rocks"], columns(2155, 0.5, 0.0, 1.3, 5, 3, needles=6, peak=(-1, 1)))

    # --- what is left on the flats ---
    piece("bollards_1x1_a", (1, 1), 0.2, ["rocks"], bollards(2161, "x", -0.8, 4, 2.2))
    piece("bollards_1x1_b", (1, 1), 0.25, ["rocks"], bollards(2162, "z", 1.2, 3, 2.6))
    piece("pilings_1x1_a", (1, 1), 0.2, ["rocks"], pilings(2163, False))
    piece("pilings_1x1_b", (1, 1), 0.18, ["rocks"], pilings(2164, True))

    # --- pools that stay when the sea goes out ---
    piece("pool_1x1_a", (1, 1), 1.0, ["water"],
          lb.water(2901, -0.3, [(0.4, -0.3, 2.5, 1.7, 30)], 0.6, 1.8, 2.0, reeds=3, stones=3), level=-0.3)
    piece("pool_1x2_a", (1, 2), 1.0, ["water"],
          lb.water(2902, -0.35, [(0.2, -2.6, 2.0, 3.2, 8), (-0.4, 3.8, 1.6, 1.8, 0)], 0.7, 2.2, 2.2, reeds=5, stones=4), level=-0.35)
    piece("pool_2x2_a", (2, 2), 0.7, ["water"],
          lb.water(2903, -0.4, [(-1.2, 1.0, 5.2, 3.4, -20), (3.2, -2.8, 3.0, 2.6, 30)], 1.0, 3.0, 3.2, reeds=8, stones=7), level=-0.4)

    # --- the harbours ---
    piece("quay_2x2_a", (2, 2), 0.9, ["structure"], quay(2201, False))
    piece("quay_2x2_b", (2, 2), 0.7, ["structure"], quay(2202, True))
    piece("quay_3x2_a", (3, 2), 0.7, ["structure"], quay_two_level(2203))
    piece("pier_1x3_a", (1, 3), 0.8, ["structure"], pier(2204, False))
    piece("pier_1x3_b", (1, 3), 0.7, ["structure"], pier(2205, True))
    piece("causeway_1x2_a", (1, 2), 0.7, ["structure"], causeway(2206))
    piece("terrace_3x3_a", (3, 3), 0.6, ["structure"], terrace(2207, False))
    piece("terrace_3x3_b", (3, 3), 0.5, ["structure"], terrace(2208, True))
    piece("terrace_2x2_a", (2, 2), 0.8, ["structure"], terrace_small(2209))
    piece("aqueduct_1x3_a", (1, 3), 0.6, ["structure"], aqueduct(2210))
    piece("gate_2x2_a", (2, 2), 0.6, ["structure"], gate(2211))
    piece("crane_2x2_a", (2, 2), 0.6, ["structure"], crane(2212))
    piece("hall_3x3_a", (3, 3), 0.5, ["structure"], drowned_hall(2213))
    piece("beacon_1x1_a", (1, 1), 0.7, ["structure"], beacon(2214, 2, 1.3, 9, 1))
    piece("beacon_2x2_a", (2, 2), 0.7, ["structure"], beacon(2215, 3, 1.3, 16, 3))
    piece("watch_2x2_a", (2, 2), 0.9, ["structure"], watch_ruin(2216))
    piece("walls_1x1_a", (1, 1), 0.9, ["structure"],
          walls(2217, [("x", -2.4, -3.4, 3.0, 1.0, 4), ("z", -2.8, -1.6, 3.4, 1.0, 3)], posts=((2.2, 1.8),)))
    piece("walls_1x1_b", (1, 1), 0.9, ["structure"],
          walls(2218, [("z", 2.4, -3.5, 3.4, 1.0, 4), ("x", 2.6, -3.0, 1.4, 1.0, 3)]))
    piece("anchor_2x2_a", (2, 2), 0.35, ["terrain"], anchor(2219))

    # --- the great things ---
    piece("mega_light_3x3_a", (3, 3), 0.3, ["structure", "mega"], mega_light(2301))
    piece("mega_hull_5x5_a", (5, 5), 0.3, ["structure", "mega"], mega_hull(2302))
    piece("mega_seawall_4x4_a", (4, 4), 0.3, ["structure", "mega"], mega_seawall(2303))
    piece("seastack_2x2_a", (2, 2), 0.5, ["terrain", "rocks"],
          seastacks(2401, [(1.0, -1.0, 3.8, 3.4, 26.0, 1.0, 0.6)], rocks=((-5.8, 5.2, 2.6, 2.2, 1.3), (5.6, 5.8, 1.8, 1.6, 0.8))))
    piece("seastack_2x2_b", (2, 2), 0.4, ["terrain", "rocks"],
          seastacks(2402, [(-4.0, -2.4, 2.8, 2.6, 17.0, -0.8, 0.5), (4.4, 3.2, 3.0, 3.2, 22.0, 0.6, -0.9)]))
    piece("seastack_3x3_a", (3, 3), 0.4, ["terrain", "rocks"],
          seastacks(2403, [(-5.5, -4.0, 4.6, 4.0, 34.0, -1.2, 0.6), (5.5, 3.0, 3.0, 2.8, 19.0, 1.0, 0.4),
                           (-2.0, 8.0, 2.0, 2.0, 11.0, 0.3, 0.8)], rocks=((8.0, -8.0, 2.4, 2.2, 1.4),)))
    piece("wreck_3x2_a", (3, 2), 0.5, ["terrain"], wreck(2404))


# ---------------------------------------------------------------------------------------------------------
# Scatter: dead grass tufts, thorn and weed, shells, what the sea leaves
# ---------------------------------------------------------------------------------------------------------

def tuft(seed, base, tip, count=7, hmax=0.34):
    """A tuft of stiff dry blades."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for n in range(count):
        ang, r = rng.uniform(0, 2 * math.pi), 0.09 * math.sqrt(rng.uniform())
        lb.thin_blade(m, (r * math.cos(ang), 0.0, r * math.sin(ang)), rng.uniform(hmax * 0.45, hmax), 0.02, rng.uniform(0, 6.28),
                      rng.uniform(0.15, 0.6), "scatter", base, tip)
    return m


def saltbloom(seed, petal):
    """A low cushion of salt plant with a few tiny pale heads."""
    m = tuft(seed, (0.05, 0.055, 0.05), (0.13, 0.14, 0.13), 6, 0.16)
    rng = np.random.RandomState(seed + 1)
    for n in range(4):
        x, z, y = rng.uniform(-0.09, 0.09), rng.uniform(-0.09, 0.09), rng.uniform(0.1, 0.2)
        lb.thin_blade(m, (x, 0.0, z), y, 0.012, rng.uniform(0, 6.28), 0.05, "scatter", (0.08, 0.08, 0.08), (0.16, 0.16, 0.16))
        lb.icosphere(m, (x, y, z), 0.022, "scatter", rng, 0.7, 0.2, lambda *_: petal)
    return m


def weed(seed):
    """A heap of black weed thrown up by the sea: flat crooked ribbons."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for n in range(7):
        ang = rng.uniform(0, 2 * math.pi)
        x, z = 0.0, 0.0
        width = rng.uniform(0.04, 0.07)
        dark = (0.02, 0.035, 0.03)
        light = (0.07, 0.1, 0.07)
        prev = None
        for i in range(4):
            a = ang + rng.uniform(-0.5, 0.5)
            px, pz = -math.sin(a) * width * (1 - i * 0.22), math.cos(a) * width * (1 - i * 0.22)
            y = 0.02 + 0.05 * (i % 2) + rng.uniform(0.0, 0.03)
            pair = (m.vert((x - px, y, z - pz), dark), m.vert((x + px, y, z + pz), light if i % 2 else dark))
            if prev:
                m.tri(prev[0], prev[1], pair[1], "scatter")
                m.tri(prev[0], pair[1], pair[0], "scatter")
            prev = pair
            x += math.cos(a) * 0.14
            z += math.sin(a) * 0.14
    return m


def driftwood(seed):
    """A bleached crooked stick, or a bone: nobody can tell any more."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    pale = (0.36, 0.34, 0.31)
    pts = [(-0.42, 0.04, rng.uniform(-0.1, 0.1)), (-0.1, 0.09, rng.uniform(-0.1, 0.1)), (0.18, 0.05, rng.uniform(-0.1, 0.1)),
           (0.44, 0.07, rng.uniform(-0.1, 0.1))]
    lb.sweep(m, pts, [0.045, 0.06, 0.04, 0.02], 4, "scatter", col_fn=lambda p, t: pale, caps=(True, True))
    lb.sweep(m, [pts[1], (pts[1][0] + 0.12, 0.2, pts[1][2] + 0.14)], [0.03, 0.008], 3, "scatter", col_fn=lambda p, t: pale)
    return m


def shells(seed, count):
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for n in range(count):
        x, z, r = rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), rng.uniform(0.04, 0.07)
        tone = rng.uniform(0.7, 1.0)
        col = (0.42 * tone, 0.4 * tone, 0.4 * tone)
        yaw = rng.uniform(0, 6.28)
        ring = [m.vert((x + r * math.cos(yaw + a), 0.005, z + r * math.sin(yaw + a)), tuple(c * 0.75 for c in col))
                for a in np.linspace(-1.4, 1.4, 6)]
        hinge = m.vert((x - r * 0.4 * math.cos(yaw), r * 0.5, z - r * 0.4 * math.sin(yaw)), col)
        for a, b in zip(ring[:-1], ring[1:]):
            m.tri(hinge, a, b, "scatter")
    return m


SCATTER = {
    "flower": [
        ("salt_white", lambda: saltbloom(61, (0.5, 0.52, 0.55))),
        ("salt_lilac", lambda: saltbloom(62, (0.3, 0.24, 0.38))),
        ("tuft_pale", lambda: tuft(63, (0.09, 0.09, 0.075), (0.32, 0.31, 0.25))),
        ("tuft_grey", lambda: tuft(64, (0.07, 0.08, 0.085), (0.22, 0.25, 0.27), 9, 0.28)),
    ],
    "bush": [
        ("thorn_a", lambda: lb.shrub(71, 14, 0.75, 0.45, 1, (0.035, 0.03, 0.035), (0.09, 0.07, 0.09), bark=(0.05, 0.04, 0.045),
                                     leaf_size=(0.03, 0.07), dead=0.8)),
        ("thorn_b", lambda: lb.shrub(72, 10, 1.1, 0.3, 2, (0.04, 0.055, 0.05), (0.09, 0.12, 0.11), bark=(0.045, 0.045, 0.05),
                                     leaf_size=(0.04, 0.09), dead=0.5)),
        ("thorn_c", lambda: lb.shrub(73, 18, 0.45, 0.6, 1, (0.05, 0.045, 0.04), (0.12, 0.1, 0.085), dead=0.75,
                                     leaf_size=(0.03, 0.06))),
    ],
    "pebble": [
        ("shingle_a", lambda: lb.pebbles(81, 3, 0.05, 0.1, (0.07, 0.075, 0.09))),
        ("shingle_b", lambda: lb.pebbles(82, 2, 0.07, 0.13, (0.1, 0.105, 0.12))),
        ("shells_a", lambda: shells(83, 4)),
    ],
    "debris": [
        ("weed_a", lambda: weed(91)),
        ("driftwood_a", lambda: driftwood(92)),
        ("weed_b", lambda: weed(93)),
        ("wreck_plate", lambda: lb.debris(94, "plate")),
    ],
}


# ---------------------------------------------------------------------------------------------------------
# Far scenery: stacks in the sea, a great dead light, a broken causeway, wrecks
# ---------------------------------------------------------------------------------------------------------

def vista_stacks(seed, count, spread, hmin, hmax):
    """A group of sea stacks."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for n in range(count):
        x = (n - (count - 1) / 2) * spread + rng.uniform(-0.3, 0.3) * spread
        z = rng.uniform(-0.6, 0.6) * spread
        h = rng.uniform(hmin, hmax) * (1.0 if n == count // 2 else 0.7)
        half = h * rng.uniform(0.09, 0.16)
        lb.rock_mass(m, x, z, 0.0, h, half, half * rng.uniform(0.7, 1.2), half * 0.35, half * 0.3, seed * 10 + n, "rock",
                     lean=(rng.uniform(-0.12, 0.12) * h * 0.3, rng.uniform(-0.1, 0.1) * h * 0.3), columns=5)
    return m


def vista_light():
    """The greatest of the lights, leaning."""
    m = lb.Mesh()
    rng = np.random.RandomState(31)
    H = 620.0

    def lean(y):
        return 80.0 * (y / H) ** 2

    lb.frustum(m, 0, 0, 0, 40, 150, 110, 8, "native_stone", rot=math.pi / 8, rng=rng)
    y = 40.0
    for top, r0, r1 in ((230.0, 74.0, 58.0), (420.0, 52.0, 40.0), (560.0, 36.0, 30.0)):
        lb.frustum(m, (lean(y) + lean(top)) / 2, 0, y, top, r0, r1, 8, "native_stone", rot=math.pi / 8, rng=rng)
        lb.frustum(m, lean(top), 0, top - 8, top + 10, r1 * 1.45, r1 * 1.35, 8, "native_stone", rot=math.pi / 8, bottom=True)
        y = top
    for k in range(5):
        a = 2 * math.pi * k / 6
        lb.sweep(m, [(lean(570) + 34 * math.cos(a), 570.0, 34 * math.sin(a)), (lean(H) + 30 * math.cos(a), H - 6 * k, 30 * math.sin(a))],
                 [5.0, 4.0], 4, "native_stone")
    lb.frustum(m, lean(590), 0, 580, 602, 14, 9, 8, "native_glow", rot=math.pi / 8, bottom=True)
    for k in range(3):
        lb.fin(m, 0, 0, k * 2.1 + 0.9, 0, 200, 70, 190, 30, "native_stone")
    return m


def vista_arches(seed, n, span, height, lost=0.3):
    """A causeway on arches walking out to sea, parts of it gone."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    x0 = -n * span / 2
    for i in range(n + 1):
        x = x0 + i * span
        tall = height if rng.uniform() > lost else height * rng.uniform(0.25, 0.7)
        lb.sq_frustum(m, x, 0, 0, tall, span * 0.11, span * 0.075, "native_stone", rng=rng)
        if tall == height:
            lb.sq_frustum(m, x, 0, height, height + span * 0.12, span * 0.13, span * 0.12, "native_stone", rng=rng)
    for i in range(n):
        if rng.uniform() < lost:
            continue
        xa, xb = x0 + i * span, x0 + (i + 1) * span
        arch = [(xa + (xb - xa) * t, height * 0.7 + height * 0.3 * math.sin(math.pi * t), 0.0) for t in np.linspace(0, 1, 9)]
        lb.sweep(m, arch, [span * 0.035] * 9, 4, "native_stone", rng=rng)
        lb.box_part(m, [(xa + xb) / 2, height + span * 0.07, 0, span * 1.02, span * 0.07, span * 0.16], "native_stone", 0.0, rng)
    return m


def vista_wreck(seed, length, height):
    """The frames of a ship as long as a hill, standing in the shallows."""
    m = lb.Mesh()
    ribs(m, -length / 2, length / 2, 13, height * 0.62, height, seed, keel_y=4.0, mat="native_metal", thick=height * 0.035,
         broken=0.45, lean=0.25)
    rng = np.random.RandomState(seed)
    lb.sweep(m, [(0, 6.0, -length / 2), (0, 10.0, length / 2)], [height * 0.06] * 2, 6, "native_metal", rng=rng)
    lb.sweep(m, [(0, 6.0, length / 2), (0, height * 0.9, length / 2 + height * 0.55), (0, height * 1.5, length / 2 + height * 0.62)],
             [height * 0.06, height * 0.035, height * 0.012], 5, "native_metal", rng=rng)
    return m


def vista_spire():
    """One of the ancients' towers, far out, its feet in the water."""
    m = lb.Mesh()
    H, W = 820.0, 46.0
    lb.frustum(m, 0, 0, 0, 40, W * 2.0, W * 1.4, 8, "native_stone", rot=math.pi / 8)
    for i, (y0, y1, h0, h1) in enumerate(((30, 400, 1.2, 0.9), (330, 640, 0.8, 0.55), (590, H, 0.45, 0.2))):
        lb.shards(m, 0, 0, y0, y1, h0 * W, h1 * W, 140 + i, rot=i * math.pi / 4, glow=False)
    m.mat = ["native_stone"] * len(m.mat)
    lb.frustum(m, 0, 0, 560, 565, W * 0.6, W * 0.6, 8, "native_glow", rot=math.pi / 8)
    return m


VISTA = [
    ("light_great", vista_light, {"min_distance": 800, "max_distance": 2200, "count": [1, 1]}),
    ("spire_drowned", vista_spire, {"min_distance": 1600, "max_distance": 3800, "count": [0, 1]}),
    ("stacks_a", lambda: vista_stacks(41, 5, 110.0, 120.0, 320.0), {"min_distance": 700, "max_distance": 2200, "count": [2, 2]}),
    ("stacks_b", lambda: vista_stacks(42, 3, 90.0, 90.0, 210.0), {"min_distance": 620, "max_distance": 1500, "count": [1, 2]}),
    ("cliffs_a", lambda: lb.vista_mountains(43, 2600.0, 260.0, 420.0), {"min_distance": 1600, "max_distance": 3600, "count": [1, 1]}),
    ("arches_a", lambda: vista_arches(44, 9, 150.0, 170.0), {"min_distance": 900, "max_distance": 2600, "count": [1, 1]}),
    ("wreck_a", lambda: vista_wreck(45, 420.0, 150.0), {"min_distance": 750, "max_distance": 2000, "count": [1, 1]}),
]


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "--out" not in argv:
        sys.argv += (["--"] if "--" not in sys.argv else []) + ["--out", DEFAULT_OUT]
    lb.SPECS.clear()
    lb.catalogue = catalogue
    lb.weather = salt_weather
    lb.SCATTER = SCATTER
    lb.VISTA = VISTA
    lb.main()


if __name__ == "__main__":
    main()
