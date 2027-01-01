"""Builds the pieces of the Hollow, the cave planet: what stands in its halls and passages.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/hollow_blocks.py -- --out mods/core/level/hollow

It takes the options of level_blocks.py, and it is level_blocks.py that validates and exports: this file only
brings its own catalogue. The contract is docs/level-blocks.md. Every piece is one block of flat ground: the cave's
plan (mods/core/hollow_plan.gd) sets each where it belongs, at any height, on the floor or up under the vault.

- stone: boulders, stalagmites, pillars from floor to vault, hanging teeth;
- the root: trunks that climb the walls with cold veins in them, an arch of it, sacs of its brood;
- what grows in the dark: pale mushrooms;
- what the ancients left: warm lamps, cut stone, root cut and stacked like firewood, a winch over a pit;
- loose stone and young teeth that stop nobody, scenes set together by hand, and the great things that stand once
  in a world (hollow_giants.py, which also makes the far things of the vista folder).
"""

import json
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hollow_giants as giants  # noqa: E402
import dead_trees as dead  # noqa: E402
import grid_boxes  # noqa: E402
import level_blocks as lb  # noqa: E402
import stone  # noqa: E402
import tree_kit as tk  # noqa: E402

DEFAULT_OUT = "mods/core/level/hollow"

lb.MATERIALS.update({
    "cave": ((0.115, 0.118, 0.128), 0.0, False),  # wet dark stone of the cave
    "root": ((0.105, 0.082, 0.072), 0.0, False),  # the living root
    "root_cut": ((0.3, 0.2, 0.15), 0.0, False),  # where it was sawn
    "vein": ((0.22, 0.4, 0.55), 0.55, False),  # cold pale light in the root
    "cap": ((0.19, 0.195, 0.21), 0.0, True),  # pale mushrooms
    "gill": ((0.3, 0.5, 0.52), 0.8, True),  # their lit underside
    "yolk": ((0.62, 0.62, 0.26), 0.75, False),  # what shows through the skin of the brood
    "rubble": ((0.24, 0.23, 0.23), 0.0, False),  # stone newly broken, paler than the rest
    "crack": ((0.015, 0.014, 0.016), 0.0, False),
    "sac": ((0.19, 0.13, 0.11), 0.06, False),  # the brood
    "lamp": ((1.0, 0.56, 0.2), 2.6, False),  # the ancients' warm light
    "leaf": ((0.2, 0.25, 0.15), 0.0, True),  # pale grass and the one sapling that found the daylight
})


def stain(m, ground, seed, moss=0.0):
    """Colour in the vertex colours: broad noise, darker and wetter toward the foot."""
    if m.empty():
        return
    xs = np.array([v[0] for v in m.v])
    ys = np.array([v[1] for v in m.v])
    zs = np.array([v[2] for v in m.v])
    broad = lb.value_noise(seed, xs + ys * 0.4, zs - ys * 0.3, 2.6)
    fine = lb.value_noise(seed + 1, xs * 1.4 + ys, zs * 1.4, 0.6)
    for i, (x, y, z) in enumerate(m.v):
        if i in m.raw:
            continue
        k = 0.82 + 0.2 * float(broad[i]) + 0.1 * float(fine[i])
        wet = math.exp(-max(abs(y), 0.0) / 1.4)
        r, g, b = (c * k for c in m.col[i])
        r, g, b = r * (1 - 0.3 * wet), g * (1 - 0.26 * wet), b * (1 - 0.18 * wet)
        m.col[i] = (min(max(r, 0.0), 1.0), min(max(g, 0.0), 1.0), min(max(b, 0.0), 1.0))


def flat(f):
    return np.zeros((f.d * 10 + 1, f.w * 10 + 1))


# ---------------------------------------------------------------------------------------------------------
# Parts
# ---------------------------------------------------------------------------------------------------------

def spike(m, x, z, y0, height, radius, rng, mat="cave", sides=8, lean=(0.0, 0.0)):
    """A young tooth of stone: a broad foot, fluted sides and a blunt round crown; a negative height hangs."""
    profile = ((0.0, 1.4), (0.1, 1.02), (0.28, 0.82), (0.5, 0.68), (0.7, 0.56), (0.85, 0.43), (0.95, 0.29), (1.0, 0.12))
    turn = rng.uniform(0, math.tau)
    flute = [rng.uniform(0.8, 1.2) for _ in range(sides)]
    rings = []
    for t, wide in profile:
        r = radius * wide * rng.uniform(0.9, 1.1)
        off_x = lean[0] * t * t + rng.uniform(-0.04, 0.04) * radius
        off_z = lean[1] * t * t + rng.uniform(-0.04, 0.04) * radius
        rings.append([(x + off_x + r * flute[k] * math.cos(turn + math.tau * k / sides), y0 + height * t,
                       z + off_z + r * flute[k] * math.sin(turn + math.tau * k / sides)) for k in range(sides)])
    if height < 0:  # the skin is made from the bottom up
        rings.reverse()
    lb.loft(m, rings, mat, rng, tones=[rng.uniform(0.9, 1.1) for _ in range(len(profile) - 1)], bottom=True)


def dripstone(m, seed, stems, faces, knobs=1.0):
    """Stone built up drop by drop, carved as one body: every stem (x, z, foot, radius, height, lean_x, lean_z) has
    a flared root, shelves where the water ran over, flutes down its sides and a blunt round end. A negative height
    hangs from the roof."""
    rng = np.random.RandomState(seed)
    wide = max(stem[3] for stem in stems)
    low = [min(x + min(lx, 0.0) - r * 2.6 for x, z, y, r, h, lx, lz in stems),
           min(y + min(h, 0.0) - r * 1.6 for x, z, y, r, h, lx, lz in stems),
           min(z + min(lz, 0.0) - r * 2.6 for x, z, y, r, h, lx, lz in stems)]
    high = [max(x + max(lx, 0.0) + r * 2.6 for x, z, y, r, h, lx, lz in stems),
            max(y + max(h, 0.0) + r * 1.6 for x, z, y, r, h, lx, lz in stems),
            max(z + max(lz, 0.0) + r * 2.6 for x, z, y, r, h, lx, lz in stems)]
    block = stone.Block(low, high, max(0.055, wide * 0.09))
    for x, z, y, r, h, lx, lz in stems:
        hangs = h < 0.0
        thin = 0.82 if hangs else 0.7

        def axis(t):
            return (x + lx * t * t, y + h * t, z + lz * t * t)

        def round_of(t):
            return r * (1.0 - thin * t ** 0.75)

        knots = [(*axis(k / 7.0), round_of(k / 7.0) * rng.uniform(1.0 - 0.12 * knobs, 1.0 + 0.16 * knobs)) for k in range(8)]
        block.melt(stone.root(knots, 3), r * 0.12)
        for _ in range(int(2 + abs(h) / max(r, 0.2) * 0.45)):
            t = rng.uniform(0.08, 0.8)
            here = round_of(t)
            at = axis(t)
            side = rng.uniform(0, math.tau)
            off = here * 0.3 * knobs
            block.melt(stone.ball((at[0] + math.cos(side) * off, at[1], at[2] + math.sin(side) * off),
                                  (here * (1.0 + 0.22 * knobs), here * rng.uniform(0.5, 0.8), here * (1.0 + 0.22 * knobs))),
                       here * 0.3)
        # The root: it pours out over the floor, or spreads on the roof it hangs from.
        foot = 1.75 if hangs else 1.25
        block.melt(stone.ball((x, y, z), (r * foot, r * (1.0 if hangs else 0.55), r * foot)), r * (0.7 if hangs else 0.3))
    block.d += 0.1 * wide * knobs * block.noise(wide * 0.6, seed, stretch=(1.0, 6.0, 1.0)).astype(np.float32)
    block.d += 0.05 * wide * knobs * block.noise(wide * 0.7, seed + 1).astype(np.float32)
    if all(stem[4] > 0.0 for stem in stems):  # nothing of what stands goes under the floor
        floor = min(stem[2] for stem in stems) - 0.04
        block.trim(lambda x, y, z: floor - y)
    giants.sculpt(m, block, faces, "cave")


def twisted(p, mesh, pts, radii, rng, vein=True, sides=7):
    """A limb of the root along `pts`, with a vein of light wound round it."""
    lb.sweep(mesh, pts, radii, sides, "root", rng=rng)
    if not vein:
        return
    run = []
    wide = []
    total = 0.0
    phase = rng.uniform(0, math.tau)

    def close():
        if len(run) > 1:
            lb.sweep(p.decor, list(run), list(wide), 4, "vein", caps=(False, False))
        run.clear()
        wide.clear()

    for a, b, ra, rb in zip(pts[:-1], pts[1:], radii[:-1], radii[1:]):
        for s in range(5):
            t = s / 5.0
            at = [a[k] + (b[k] - a[k]) * t for k in range(3)]
            r = ra + (rb - ra) * t
            ang = phase + math.sin(total * 2.3) * 0.45 + math.sin(total * 6.1) * 0.16
            if math.sin(total * 1.9 + phase * 3) > 0.55:
                run.append((at[0] + math.cos(ang) * r * 0.97, at[1], at[2] + math.sin(ang) * r * 0.97))
                wide.append(max(0.01, r * 0.028))
            else:
                close()
            total += 0.2
    close()


def mushroom(m, x, z, height, radius, rng, lean=0.0):
    """A pale stalk that swells under a thick domed cap, the rim drooping, the underside ribbed with lit gills. The
    colour goes from a pale crown to a dark rim, so that the cap reads as a body and not as a sheet."""
    a = rng.uniform(0, math.tau)
    top = (x + math.cos(a) * lean, height, z + math.sin(a) * lean)
    mid = (x + math.cos(a) * lean * 0.3, height * 0.55, z + math.sin(a) * lean * 0.3)
    low = (x, height * 0.12, z)
    lb.sweep(m, [(x, -0.05, z), low, mid, (top[0], top[1] + radius * 0.02, top[2])],
             [radius * 0.3, radius * 0.19, radius * 0.13, radius * 0.19], 7, "cap", tint=0.62)
    sides = 14
    reach = [rng.uniform(0.9, 1.1) for _ in range(sides)]

    def ring(out, high, tone=1.0):
        return [m.vert((top[0] + radius * out * reach[k] * math.cos(math.tau * k / sides),
                        top[1] + radius * high + rng.uniform(-0.02, 0.02) * radius,
                        top[2] + radius * out * reach[k] * math.sin(math.tau * k / sides)), (tone, tone, tone))
                for k in range(sides)]

    rim, lip = ring(0.96, -0.34, 0.4), ring(1.02, -0.19, 0.55)
    shoulder, brow = ring(0.84, 0.13, 0.85), ring(0.47, 0.42, 1.12)
    crown = m.vert((top[0], top[1] + radius * 0.52, top[2]), (1.35, 1.35, 1.35))
    gill_mid, gill_in = ring(0.6, -0.13, 0.9), ring(0.17, 0.04, 0.6)
    for k in range(sides):
        j = (k + 1) % sides
        m.tri(crown, brow[j], brow[k], "cap", rng.uniform(0.92, 1.08))
        for high, below in ((brow, shoulder), (shoulder, lip)):
            m.tri(high[k], high[j], below[j], "cap", rng.uniform(0.9, 1.08))
            m.tri(high[k], below[j], below[k], "cap", rng.uniform(0.9, 1.08))
        # The light of the gills soaks through the thin rim, so that it shows from above as well.
        m.tri(lip[k], lip[j], rim[j], "gill", 0.7 if k % 2 else 0.35)
        m.tri(lip[k], rim[j], rim[k], "gill", 0.7 if k % 2 else 0.35)
        fin = 1.15 if k % 2 else 0.45
        for high, below in ((rim, gill_mid), (gill_mid, gill_in)):
            m.tri(high[k], below[j], high[j], "gill", fin)
            m.tri(high[k], below[k], below[j], "gill", fin)


# ---------------------------------------------------------------------------------------------------------
# Pieces
# ---------------------------------------------------------------------------------------------------------

def boulders(seed, rocks):
    def build(f, p):
        rng = np.random.RandomState(seed)
        for x, z, sx, sz, sy in rocks:
            box = [x, sy / 2 - 0.05, z, sx, sy + 0.1, sz]
            p.boxes.append(box)
            lb.rock_part(p.solid, box, int(rng.randint(1_000_000)), "cave")
        return flat(f)

    return build


def stalagmites(seed, teeth):
    def build(f, p):
        rng = np.random.RandomState(seed)
        stems = []
        for x, z, r, h in teeth:
            stems.append((x, z, -0.05, r * 1.05, h - r * 0.25, rng.uniform(-0.2, 0.2) * r, rng.uniform(-0.2, 0.2) * r))
        dripstone(p.solid, seed, stems, int(sum(260 + 170 * h for _, _, _, h in teeth)))
        carved = np.array(p.solid.v)
        for x, z, r, h in teeth:
            # The box of each is as high as it came out.
            top = carved[np.hypot(carved[:, 0] - x, carved[:, 2] - z) < r * 1.2, 1].max()
            p.boxes.append([x, (top - 0.1) / 2, z, r * 3.5, top + 0.1, r * 3.5])
            for _ in range(3):
                a = rng.uniform(0, math.tau)
                spike(p.decor, x + math.cos(a) * r * 1.5, z + math.sin(a) * r * 1.5, -0.05, h * rng.uniform(0.12, 0.28),
                      r * 0.4, rng)
        return flat(f)

    return build


def pillar(seed, radius, height):
    """Stone that grew from both ends and met: it stands from the floor into the vault."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        sides = 10
        rings = []
        levels = [(0.0, 1.5), (0.04, 1.12), (0.1, 0.86), (0.2, 0.74), (0.32, 0.62), (0.42, 0.56), (0.5, 0.66),
                  (0.58, 0.54), (0.7, 0.68), (0.82, 0.86), (0.92, 1.2), (1.0, 1.55)]
        for t, k in levels:
            ox, oz = rng.uniform(-0.15, 0.15) * radius, rng.uniform(-0.15, 0.15) * radius
            rings.append([(ox + radius * k * rng.uniform(0.8, 1.15) * math.cos(math.tau * i / sides), -0.05 + t * height,
                           oz + radius * k * rng.uniform(0.8, 1.15) * math.sin(math.tau * i / sides)) for i in range(sides)])
        lb.loft(p.solid, rings, "cave", rng, tones=[rng.uniform(0.78, 1.18) for _ in levels[1:]])
        reach = max(abs(q[a]) for ring in rings for q in ring for a in (0, 2))
        p.boxes.append([0.0, height / 2 - 0.05, 0.0, reach * 2, height, reach * 2])
        for a in (0.4, 2.6, 4.7):
            spike(p.decor, math.cos(a) * radius * 1.3, math.sin(a) * radius * 1.3, -0.05, rng.uniform(0.5, 1.3), 0.35, rng)
        return flat(f)

    return build


def hanging(seed, teeth):
    """Teeth that hang: its origin is the vault."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        stems = [(x, z, 0.5, r * 1.05, -h - 0.5, rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2)) for x, z, r, h in teeth]
        dripstone(p.decor, seed, stems, int(sum(220 + 150 * h for _, _, _, h in teeth)), 0.55)
        return flat(f)

    return build


def fang(seed, radius, length):
    """One great stalactite, the kind that can be shot down: a model of its own, hanging below its origin. What says so
    is in the stone: the root that holds it is split, and cracks run down from the splits."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        stems = [(0.0, 0.0, 0.8, radius, -length - 0.8, 0.15, -0.1)]
        for k in range(4):
            a = k * 1.7 + 0.3
            stems.append((math.cos(a) * radius * 0.8, math.sin(a) * radius * 0.8, 0.6, radius * 0.4,
                          -length * rng.uniform(0.25, 0.5), 0.0, 0.0))
        dripstone(p.decor, seed, stems, 1800, 0.6)

        def surface(y):
            t = (0.8 - y) / (length + 0.8)
            return radius * (1.0 - 0.82 * max(t, 0.0) ** 0.75) * 1.08, 0.15 * t * t, -0.1 * t * t

        for k in range(3):
            start = k * math.tau / 3 + 0.35
            # A length of the split collar, its broken ends sagging and pale.
            arc = [start + i / 7.0 * (math.tau / 3 - 0.6) for i in range(8)]
            sag = [-0.5 * abs(i / 3.5 - 1.0) ** 2 for i in range(8)]
            ring = [(math.cos(a) * radius * 1.02, -0.2 + d + 0.08 * math.sin(a * 5), math.sin(a) * radius * 1.02)
                    for a, d in zip(arc, sag)]
            lb.sweep(p.decor, ring, [0.09, 0.15, 0.2, 0.22, 0.22, 0.19, 0.14, 0.08], 6, "root", rng=rng)
            for end in (ring[0], ring[-1]):
                for _ in range(3):
                    lb.icosphere(p.decor, (end[0] + rng.uniform(-0.15, 0.15), end[1] - rng.uniform(0.0, 0.3),
                                           end[2] + rng.uniform(-0.15, 0.15)), rng.uniform(0.07, 0.17), "rubble", rng,
                                 1.0, 0.45)
            # The crack that runs down the stone from the gap.
            a = start - 0.3
            path = []
            for i in range(9):
                y = 0.05 - i * length * 0.047
                a += rng.uniform(-0.22, 0.22)
                r, ox, oz = surface(y)
                path.append((ox + math.cos(a) * r * 1.04, y, oz + math.sin(a) * r * 1.04))
            lb.sweep(p.decor, path, [0.1 - 0.009 * i for i in range(9)], 4, "crack", caps=(False, False))
            lb.sweep(p.decor, [(x * 1.035, y - 0.09, z * 1.035) for x, y, z in path[:6]],
                     [0.045 - 0.006 * i for i in range(6)], 4, "rubble", caps=(False, False))
        return flat(f)

    return build


def fallen(seed):
    """What is left of a great tooth on the floor: its broken lengths in a heap, to take cover behind. Its origin is
    the floor."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for x, z, r, h in ((0.0, 0.0, 0.85, 1.9), (0.75, -0.6, 0.5, 1.2), (-0.8, 0.5, 0.55, 1.0)):
            spike(p.decor, x, z, -0.1, h, r, rng, sides=9, lean=(x * 0.3, z * 0.3))
        for _ in range(9):
            a = rng.uniform(0, math.tau)
            far = rng.uniform(0.5, 1.7)
            lb.icosphere(p.decor, (math.cos(a) * far, 0.12, math.sin(a) * far), rng.uniform(0.18, 0.45), "cave", rng,
                         0.8, 0.4)
        return flat(f)

    return build


def trunks(seed, limbs):
    """Trunks of the root climbing out of the floor, leaning together."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for x, z, r, h, lx, lz in limbs:
            pts = [(x, -0.2, z)]
            radii = [r * 1.35]
            for i in range(1, 7):
                t = i / 6.0
                pts.append((x + lx * t + math.sin(t * 5 + seed) * r * 0.55, h * t, z + lz * t + math.cos(t * 4 + seed) * r * 0.55))
                radii.append(r * (1.0 - 0.6 * t))
            twisted(p, p.solid, pts, radii, rng)
            xs = [q[0] for q in pts]
            zs = [q[2] for q in pts]
            # The veins and the knots of the bark stand a little proud of the limb.
            margin = r * 1.4 + 0.32
            low_x, high_x = min(xs) - margin, max(xs) + margin
            low_z, high_z = min(zs) - margin, max(zs) + margin
            # The foot of a leaning limb dips under the floor.
            p.boxes.append([(low_x + high_x) / 2, (h - 0.6) / 2, (low_z + high_z) / 2, high_x - low_x, h + 0.8,
                            high_z - low_z])
            for k in range(3):  # roots along the floor
                a = rng.uniform(0, math.tau)
                far = r * rng.uniform(3.0, 5.0)
                path = [(x, r * 0.7, z), (x + math.cos(a) * far * 0.45, r * 0.28, z + math.sin(a) * far * 0.45),
                        (x + math.cos(a + 0.4) * far, -0.12, z + math.sin(a + 0.4) * far)]
                path = [(max(-4.9, min(4.9, q[0])), q[1], max(-4.9, min(4.9, q[2]))) for q in path]
                lb.sweep(p.decor, path, [r * 0.42, r * 0.26, r * 0.08], 6, "root", rng=rng)
        return flat(f)

    return build


def arch(seed, height):
    """A root that goes up, over and down: the way runs under it."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        pts = []
        radii = []
        for i in range(13):
            t = i / 12.0
            a = math.pi * t
            pts.append((-math.cos(a) * 7.2, math.sin(a) * height - 0.2, math.sin(t * 7 + seed) * 0.5))
            radii.append(1.25 - 0.55 * math.sin(a))
        twisted(p, p.aerial, pts, radii, rng, sides=8)
        for side in (-1, 1):
            box = [side * 7.2, 1.4, 0.0, 3.4, 3.0, 4.0]
            p.boxes.append(box)
            lb.rock_part(p.solid, box, seed + side + 3, "cave")
        for k in (3, 5, 8):  # what hangs off it
            x, y, z = pts[k]
            lb.sweep(p.decor, [(x, y, z), (x + 0.2, y - 1.0, z + 0.3), (x + 0.1, y - 2.1, z + 0.2)],
                     [0.16, 0.09, 0.02], 5, "root", rng=rng)
        return flat(f)

    return build


def caps(seed, count, radius, tallest):
    def build(f, p):
        rng = np.random.RandomState(seed)
        for i in range(count):
            a = rng.uniform(0, math.tau)
            far = radius * math.sqrt(rng.uniform()) * (0.25 if i == 0 else 1.0)
            h = tallest * (1.0 if i == 0 else rng.uniform(0.16, 0.66))
            mushroom(p.decor, math.cos(a) * far, math.sin(a) * far, h, h * rng.uniform(0.26, 0.42), rng, h * 0.16)
        return flat(f)

    return build


def lamp(seed):
    """The ancients' lamp: a squat post of their stone with a cage of warm light."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        p.solid_box(0.0, 0.0, 0.9, 0.9, -0.05, 0.4, "native_stone", bevel=0.08)
        p.solid_box(0.0, 0.0, 0.34, 0.34, 0.4, 2.05, "native_stone", bevel=0.05)
        for sx in (-0.26, 0.26):
            for sz in (-0.26, 0.26):
                p.solid_box(sx, sz, 0.08, 0.08, 2.05, 2.7, "native_metal", collide=False)
        p.solid_box(0.0, 0.0, 0.66, 0.66, 2.0, 2.1, "native_metal", collide=False)
        p.solid_box(0.0, 0.0, 0.7, 0.7, 2.7, 2.86, "native_stone", bevel=0.05, collide=False)
        # A tongue of light: a round ball behind the four posts reads as an arrow.
        lb.loft(p.decor, [[(r * math.cos(math.tau * i / 8), y, r * math.sin(math.tau * i / 8)) for i in range(8)]
                          for y, r in ((2.1, 0.13), (2.24, 0.18), (2.44, 0.11), (2.66, 0.02))], "lamp", rng)
        p.boxes.append([0.0, 1.45, 0.0, 0.9, 2.9, 0.9])
        return flat(f)

    return build


def quarried(m, rng, x, z, sx, sz, y0, y1):
    """A block the ancients split out of the floor and never took away: near square, its edges knocked off."""
    def ring(y, inset):
        return [(x + cx * (sx / 2 - inset - rng.uniform(0.0, 0.08)), y, z + cz * (sz / 2 - inset - rng.uniform(0.0, 0.08)))
                for cx, cz in ((1, 1), (-1, 1), (-1, -1), (1, -1))]

    edge = min(0.12, (y1 - y0) * 0.2)
    lb.loft(m, [ring(y0, 0.0), ring(y1 - edge, 0.0), ring(y1, edge)], "cave", rng, tint=rng.uniform(0.9, 1.2))


def cut_stone(seed, blocks):
    def build(f, p):
        rng = np.random.RandomState(seed)
        for x, z, sx, sz, y0, y1 in blocks:
            low = y0 - (0.05 if y0 == 0.0 else 0.0)
            p.boxes.append([x, (low + y1) / 2, z, sx, y1 - low, sz])
            quarried(p.solid, rng, x, z, sx, sz, low, y1)
        for _ in range(7):
            x, z = rng.uniform(-4.0, 4.0), rng.uniform(-4.0, 4.0)
            lb.icosphere(p.decor, (x, 0.02, z), rng.uniform(0.1, 0.34), "cave", rng, 0.6, 0.35)
        return flat(f)

    return build


def woodpile(seed):
    """Root sawn into lengths and stacked like firewood; one length has begun to sprout."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        r = 0.42
        rows = [(0.0, 6), (1.0, 5), (2.0, 4)]
        for row, count in rows:
            y = r + row * r * 1.72
            for i in range(count):
                x = (i - (count - 1) / 2) * r * 2.02
                zig = rng.uniform(-0.18, 0.18)
                k = r * rng.uniform(0.88, 1.0)
                lb.sweep(p.solid, [(x, y, -1.8 + zig), (x, y, 1.8 + zig)], [k, k], 8, "root", rng=rng)
                for end in (-1.8 + zig - 0.02, 1.8 + zig + 0.02):
                    lb.sweep(p.decor, [(x, y, end - 0.02), (x, y, end + 0.02)], [k * 0.86, k * 0.86], 8, "root_cut")
        p.boxes.append([0.0, 1.12, 0.0, 5.3, 2.34, 4.3])
        for x in (-2.75, 2.75):
            p.boxes.append([x, 0.975, 0.0, 0.28, 2.05, 0.5])
            quarried(p.solid, rng, x, 0.0, 0.28, 0.5, -0.05, 2.0)
        sprout = [(0.6, 2.45, 0.9), (0.9, 2.95, 1.0), (0.7, 3.4, 1.3), (1.0, 3.8, 1.35)]
        lb.sweep(p.decor, sprout, [0.11, 0.08, 0.05, 0.015], 5, "root")
        lb.icosphere(p.decor, (1.0, 3.84, 1.35), 0.07, "vein", rng)
        return flat(f)

    return build


def winch(seed):
    """What the ancients let themselves down with: a stone frame, a drum and chains that end in nothing."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for x in (-3.2, 3.2):
            p.solid_box(x, 0.0, 0.9, 2.2, -0.05, 0.5, "native_stone", bevel=0.08)
            p.solid_box(x, 0.0, 0.7, 0.7, 0.5, 4.6, "native_stone", bevel=0.08, worn=True)
        lb.box_part(p.aerial, [0.0, 4.9, 0.0, 7.6, 0.6, 0.9], "native_stone", 0.08, rng)
        lb.sweep(p.aerial, [(-2.8, 3.7, 0.0), (2.8, 3.7, 0.0)], [0.55, 0.55], 10, "native_metal")
        for x in (-1.6, 1.4):
            for k in range(11):
                y = 3.6 - k * 0.34
                ring = [(x + math.cos(a) * 0.11 * (1 if k % 2 else 0.35), y + math.sin(a) * 0.2,
                         0.55 + math.cos(a) * 0.11 * (0.35 if k % 2 else 1)) for a in np.linspace(0, math.tau, 9)[:-1]]
                lb.sweep(p.decor, ring, [0.035] * 8, 4, "native_metal", closed=True)
        return flat(f)

    return build


def sacs(seed, eggs):
    """The brood of the root: soft sacs in a bed of its fibres."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for x, z, r in eggs:
            p.boxes.append([x, r * 1.09 - 0.05, z, r * 2.3, r * 2.18 + 0.1, r * 2.3])
            # An egg: broad below, drawn to a blunt crown.
            sides = 16
            swell = [rng.uniform(0.94, 1.06) for _ in range(sides)]
            rings = [[(x + r * wide * swell[i] * math.cos(math.tau * i / sides), r * high,
                       z + r * wide * swell[i] * math.sin(math.tau * i / sides)) for i in range(sides)]
                     for high, wide in ((-0.04, 0.7), (0.2, 0.89), (0.45, 1.0), (0.75, 1.05), (1.05, 1.02), (1.35, 0.93),
                                        (1.6, 0.8), (1.84, 0.62), (2.02, 0.43), (2.14, 0.24), (2.19, 0.08))]
            lb.loft(p.solid, rings, "sac", rng, tones=[0.8 + 0.035 * k for k in range(10)])
            # A few blisters in the skin, lit from within, sunk into it.
            for k in range(3):
                a = rng.uniform(0, math.tau)
                high = rng.uniform(0.7, 1.45)
                wide = r * (0.98 if high < 1.2 else 0.82)
                lb.icosphere(p.decor, (x + math.cos(a) * wide, r * high, z + math.sin(a) * wide), r * rng.uniform(0.07, 0.14),
                             "yolk", rng, 1.6, 0.05)
            for k in range(5):
                a = k * math.tau / 5 + rng.uniform(-0.3, 0.3)
                path = [(x + math.cos(a + turn) * r * far, r * high, z + math.sin(a + turn) * r * far)
                        for turn, far, high in ((0.0, 0.1, 2.2), (0.08, 0.72, 1.88), (0.2, 1.04, 1.2), (0.34, 1.12, 0.5),
                                                (0.55, 1.6, -0.04))]
                lb.sweep(p.decor, path, [r * 0.025, r * 0.04, r * 0.055, r * 0.07, r * 0.03], 5, "root", rng=rng)
        return flat(f)

    return build


# ---------------------------------------------------------------------------------------------------------
# Loose things: seen, and walked over
# ---------------------------------------------------------------------------------------------------------

def lump(m, rng, x, y, z, size, mat="cave", tint=1.0, col=(1.0, 1.0, 1.0)):
    """A broken stone, angular: a small block with its corners knocked off."""
    sx, sy, sz = size * rng.uniform(0.8, 1.3), size * rng.uniform(0.45, 0.8), size * rng.uniform(0.7, 1.1)
    turn = rng.uniform(0, math.tau)
    c, s = math.cos(turn), math.sin(turn)

    def ring(high, k):
        return [(x + (cx * c - cz * s) * k, y + high, z + (cx * s + cz * c) * k)
                for cx, cz in ((sx, sz * 0.4), (sx * 0.2, sz), (-sx, sz * 0.6), (-sx * 0.8, -sz * 0.7), (sx * 0.5, -sz))]

    faces = lb.prism([ring(-sy * 0.3, 0.85), ring(sy * 0.5, 1.0), ring(sy, rng.uniform(0.45, 0.75))])
    lb.add_solid(m, lb.chip(faces, rng, size * 0.45, 2, 0.7), mat, rng, tint, col)


def scree(seed, count, long, deep):
    """Stone come off a wall and lying at its foot (-z), the big ones run furthest out."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for _ in range(count):
            out = rng.uniform() ** 1.6
            x = rng.uniform(-long, long) * (1.0 - 0.35 * out)
            z = -deep * 0.6 + out * deep * 1.3 + rng.uniform(-0.3, 0.3)
            size = rng.uniform(0.1, 0.24) + 0.34 * out * rng.uniform() + 0.22 * (rng.uniform() < 0.08)
            lump(p.decor, rng, x, max(0.5 - out, 0.0) * 0.5 * rng.uniform(), z, size, tint=rng.uniform(0.85, 1.2))
        for _ in range(count):
            x, z = rng.uniform(-long, long), rng.uniform(-deep, deep)
            lump(p.decor, rng, x, 0.0, z, rng.uniform(0.04, 0.09), tint=rng.uniform(0.9, 1.3))
        return flat(f)

    return build


def stubs(seed, count):
    """Young teeth no higher than a knee, in wet patches."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        heads = [(rng.uniform(-2.6, 2.6), rng.uniform(-2.6, 2.6)) for _ in range(3)]
        for i in range(count):
            hx, hz = heads[i % 3]
            x, z = hx + rng.normal(0.0, 0.6), hz + rng.normal(0.0, 0.6)
            x, z = max(-4.5, min(4.5, x)), max(-4.5, min(4.5, z))
            h = rng.uniform(0.14, 0.5) * (1.7 if i < 3 else 1.0)
            spike(p.decor, x, z, -0.06, h, h * rng.uniform(0.3, 0.48), rng, sides=6,
                  lean=(rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05)))
        for hx, hz in heads:
            ring = [(hx + math.cos(a) * r, 0.02, hz + math.sin(a) * r)
                    for a, r in zip(np.linspace(0, math.tau, 12)[:-1], rng.uniform(0.7, 1.4, 11))]
            mid = p.decor.vert((hx, 0.035, hz), (0.55, 0.57, 0.62))
            ids = [p.decor.vert(q, (0.62, 0.64, 0.68)) for q in ring]
            for k in range(11):
                p.decor.tri(mid, ids[(k + 1) % 11], ids[k], "cave", 0.55)
        return flat(f)

    return build


def ridge(seed):
    """The back of a root breaking through the floor and going under again."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for x0, z0, turn, long, r in ((-1.0, -0.4, 0.2, 7.0, 0.34), (1.6, 1.7, -0.5, 4.4, 0.22), (-2.4, 2.2, 0.9, 3.0, 0.15)):
            pts, radii = [], []
            for i in range(9):
                t = i / 8.0
                x = x0 + math.cos(turn) * long * (t - 0.5) + math.sin(t * 9 + seed) * 0.16
                z = z0 + math.sin(turn) * long * (t - 0.5) + math.cos(t * 7 + seed) * 0.2
                pts.append((x, math.sin(math.pi * t) * r * 1.6 - r * 0.9 + math.sin(t * 13) * r * 0.25, z))
                radii.append(r * (0.55 + 0.45 * math.sin(math.pi * t)))
            lb.sweep(p.decor, pts, radii, 7, "root", rng=rng)
            if r > 0.3:
                vein = [(x + 0.05, y + rr * 0.96, z) for (x, y, z), rr in zip(pts, radii)]
                lb.sweep(p.decor, vein[3:-3], [0.012] * len(vein[3:-3]), 4, "vein", caps=(False, False))
            for k in (3, 5):
                x, y, z = pts[k]
                a = rng.uniform(0, math.tau)
                lb.sweep(p.decor, [(x, y, z), (x + math.cos(a) * 0.7, 0.04, z + math.sin(a) * 0.7),
                                   (x + math.cos(a + 0.4) * 1.4, -0.08, z + math.sin(a + 0.4) * 1.4)],
                         [r * 0.4, r * 0.24, 0.02], 5, "root", rng=rng)
        return flat(f)

    return build


def slabs(seed):
    """The ancients' flags, worn and out of level, and the two grooves a loaded sledge left."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for i in range(-3, 4):
            for j in range(-1, 2):
                if rng.uniform() < 0.28:
                    continue
                x, z = i * 1.22 + rng.uniform(-0.08, 0.08), j * 1.18 + rng.uniform(-0.08, 0.08)
                w, d = rng.uniform(0.5, 0.56), rng.uniform(0.48, 0.55)
                top = rng.uniform(0.02, 0.075)
                faces = lb.prism([lb.cut_rect(x - w, x + w, z - d, z + d, 0.06, -0.05), lb.cut_rect(x - w, x + w, z - d, z + d, 0.08, top)])
                lb.add_solid(p.decor, lb.chip(faces, rng, 0.2, 1 + int(rng.uniform() * 2), 0.8), "cave", rng, rng.uniform(1.1, 1.4))
        for side in (-0.55, 0.55):
            pts = [(x, 0.085, side + math.sin(x * 0.55) * 0.18) for x in np.linspace(-4.3, 4.3, 11)]
            lb.sweep(p.decor, pts, [0.015] + [0.055] * 9 + [0.015], 4, "native_metal", tint=0.5)
        for _ in range(16):
            lump(p.decor, rng, rng.uniform(-4.4, 4.4), 0.0, rng.choice((-1, 1)) * rng.uniform(1.5, 2.6), rng.uniform(0.07, 0.2))
        return flat(f)

    return build


def tufts(seed, count, tall):
    """Pale grass in the rubble where the daylight falls."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        heads = [(rng.uniform(-2.4, 2.4), rng.uniform(-2.4, 2.4)) for _ in range(count)]
        for hx, hz in heads:
            high = tall * rng.uniform(0.45, 0.85)
            for _ in range(int(rng.uniform(11, 20))):
                base = (hx + rng.normal(0.0, 0.14), -0.03, hz + rng.normal(0.0, 0.14))
                tone = rng.uniform(0.8, 1.25)
                lb.blade(p.decor, base, high * rng.uniform(0.5, 1.0), 0.06, rng.uniform(0, math.tau), rng.uniform(0.65, 1.25), "leaf",
                         (0.55 * tone, 0.6 * tone, 0.55 * tone), (1.25 * tone, 1.3 * tone, 0.95 * tone))
        for _ in range(14):
            lump(p.decor, rng, rng.uniform(-3.0, 3.0), 0.0, rng.uniform(-3.0, 3.0), rng.uniform(0.06, 0.22))
        return flat(f)

    return build


def sheet(m, rows, col, tone=1.0):
    """A thin skin over rows of points, each row as long as the others, facing up; many small faces, so that it can
    be laid over uneven ground."""
    ids = [[m.vert(p, col) for p in row] for row in rows]
    for near, far in zip(ids[:-1], ids[1:]):
        for k in range(len(near) - 1):
            m.tri(near[k], far[k], far[k + 1], "cave", tone)
            m.tri(near[k], far[k + 1], near[k + 1], "cave", tone)


def rims(seed, pools):
    """Rimstone: old pools run dry, their lips of pale mineral a hand high, their beds dark."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for x, z, r in pools:
            turns = np.linspace(0, math.tau, 19)[:-1]
            wob = 1.0 + 0.16 * np.sin(turns * 3 + rng.uniform(0, 6)) + 0.1 * rng.uniform(-1, 1, 18)
            out = [(math.cos(a) * r * w, math.sin(a) * r * w) for a, w in zip(turns, wob)]
            lip = [(x + cx, 0.03, z + cz) for cx, cz in out]
            lb.sweep(p.decor, lip, [rng.uniform(0.08, 0.16) for _ in lip], 5, "cave",
                     col_fn=lambda q, t: (1.6, 1.46, 1.22), closed=True, rng=rng)
            closed = out + out[:1]
            sheet(p.decor, [[(x + cx * k, 0.035, z + cz * k) for cx, cz in closed] for k in (1.0, 0.55, 0.05)],
                  (0.5, 0.6, 0.74), 0.8)
        for _ in range(12):
            lump(p.decor, rng, rng.uniform(-3.6, 3.6), 0.0, rng.uniform(-3.6, 3.6), rng.uniform(0.05, 0.14))
        return flat(f)

    return build


def fan(seed, count):
    """Gravel run out of a crack at a wall's foot (-z): fine at the neck, coarse where it stops."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        swing = np.linspace(-1.0, 1.0, 13)
        edge = 1.0 + 0.14 * rng.uniform(-1, 1, 13)
        sheet(p.decor, [[(math.sin(a * 0.9) * far * e, 0.025, -2.8 + math.cos(a * 0.9) * far * e) for a, e in zip(swing, edge)]
                        for far in np.linspace(5.4, 0.3, 8)], (1.3, 1.2, 1.05), 0.95)
        for _ in range(count):
            out = rng.uniform() ** 0.7
            a = rng.uniform(-1.0, 1.0) * 0.95
            far = 0.3 + 5.4 * out
            size = rng.uniform(0.04, 0.09) + 0.16 * out * rng.uniform()
            tone = rng.uniform(0.8, 1.5)
            lump(p.decor, rng, math.sin(a) * far + rng.uniform(-0.2, 0.2), 0.0, -2.8 + math.cos(a) * far, size,
                 tint=tone, col=(1.08, 1.0, 0.94) if rng.uniform() < 0.5 else (0.86, 0.92, 1.04))
        return flat(f)

    return build


def terrace(seed):
    """Flowstone come down a wall (-z) and set in low steps, each with a scalloped pale lip."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for front, top, half in ((1.7, 0.09, 4.0), (0.3, 0.2, 3.2), (-1.1, 0.33, 2.4)):
            xs = np.linspace(-half, half, 17)
            lip = [front + 0.32 * math.sin(x * 2.4 + seed + top * 9) + rng.uniform(-0.12, 0.12) - 0.8 * (x / half) ** 2
                   for x in xs]
            sheet(p.decor, [[(x, top * (0.7 + 0.3 * k), -2.6 + (z + 2.6) * k) for x, z in zip(xs, lip)]
                            for k in (0.0, 0.34, 0.67, 1.0)], (1.24, 1.14, 0.98), 1.0)
            sheet(p.decor, [[(x, top, z) for x, z in zip(xs, lip)], [(x, -0.04, z + 0.1) for x, z in zip(xs, lip)]],
                  (0.62, 0.6, 0.6), 0.75)
            lb.sweep(p.decor, [(x, top, z) for x, z in zip(xs, lip)], [0.04] + [0.085] * 15 + [0.04], 5, "cave",
                     col_fn=lambda q, t: (1.62, 1.48, 1.24), rng=rng)
        for _ in range(16):
            lump(p.decor, rng, rng.uniform(-3.4, 3.4), 0.0, rng.uniform(1.6, 2.8), rng.uniform(0.05, 0.15))
        return flat(f)

    return build


def heap(seed, slabs_of):
    """Slabs come off the vault and lying where they broke, one across another. Each: (x, y, z, half width, half depth,
    thickness, turn, tilt)."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for x, y, z, w, d, thick, turn, tilt in slabs_of:
            c, s = math.cos(turn), math.sin(turn)
            corners = [(-w, -d * 0.7), (-w * 0.4, -d), (w * 0.8, -d * 0.8), (w, d * 0.5), (w * 0.2, d), (-w * 0.9, d * 0.6)]
            low = [(x + cx * c - cz * s, y + tilt * cx, z + cx * s + cz * c) for cx, cz in corners]
            high = [(px, py + thick, pz) for px, py, pz in low]
            faces = lb.chip(lb.prism([low, high]), rng, 0.3, 2, 0.6)
            lb.add_solid(p.solid, faces, "cave", rng, rng.uniform(1.0, 1.3), (1.1, 1.04, 0.98))
            pts = [q for poly, _ in faces for q in poly]
            lo = [min(q[i] for q in pts) for i in range(3)]
            hi = [max(q[i] for q in pts) for i in range(3)]
            p.boxes.append([(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2,
                            hi[0] - lo[0], hi[1] - lo[1], hi[2] - lo[2]])
        for _ in range(34):
            a, far = rng.uniform(0, math.tau), rng.uniform(1.6, 3.6)
            lump(p.decor, rng, math.cos(a) * far, 0.0, math.sin(a) * far, rng.uniform(0.07, 0.24), tint=rng.uniform(0.9, 1.3))
        return flat(f)

    return build


# ---------------------------------------------------------------------------------------------------------
# Stone that stands in the way, and what the ancients cut
# ---------------------------------------------------------------------------------------------------------

def flowstone(seed):
    """Stone poured out of the wall in folds, a basin at its foot."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        b = giants.stone.Block((-4.6, -0.8, -3.0), (4.6, 7.4, 3.4), 0.1)
        for k in range(7):
            x = -2.7 + k * 0.9 + rng.uniform(-0.2, 0.2)
            top = 6.4 - abs(x) * 0.9 + rng.uniform(-0.4, 0.4)
            b.melt(giants.stone.root([(x * 0.6, top, -1.4, 0.55), (x * 0.85, top * 0.55, -0.5, 0.62),
                                      (x, -0.4, rng.uniform(0.0, 0.9), 0.85)], 5), 0.4)
        b.melt([giants.stone.ball((-0.9, 2.6, -0.4), (1.5, 0.42, 1.2)), giants.stone.ball((0.8, 1.1, 0.4), (2.3, 0.5, 1.6)),
                giants.stone.ball((0.0, 0.0, 0.8), (3.6, 0.55, 1.9))], 0.3)
        cut, x, y, z = b.part()
        b.d[cut] += (0.05 * np.sin(y * 7.0 + 2.0 * b.noise(0.9, seed + 1)) + 0.04 * b.noise(0.35, seed + 2)).astype(np.float32)
        m = lb.Mesh()
        giants.sculpt(m, b, 4200, "cave", 1.3)
        giants.stand(p, m, 2.4)
        return flat(f)

    return build


def bench(seed):
    """Three steps of a quarry face, a jump apart, with a block half split off the top one."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for z0, z1, top, x0, x1 in ((0.2, 2.2, 1.0, -3.8, 3.4), (-1.8, 0.2, 2.1, -3.9, 2.4), (-3.8, -1.8, 3.3, -3.9, 1.0)):
            x = x0
            while x < x1 - 0.5:
                w = min(rng.uniform(1.4, 2.4), x1 - x)
                y = top - (0.14 if rng.uniform() < 0.3 else 0.0)
                p.boxes.append([x + w / 2, (y - 0.05) / 2, (z0 + z1) / 2, w - 0.04, y + 0.05, z1 - z0])
                quarried(p.solid, rng, x + w / 2, (z0 + z1) / 2, w - 0.04, z1 - z0, -0.05, y)
                for k in range(int(w / 0.55)):  # the chisel's grooves down the face
                    lb.box_part(p.decor, [x + 0.3 + k * 0.55, y * 0.55, z1 - 0.01, 0.05, y * 0.7, 0.05], "native_metal", 0.0, rng, 0.5)
                x += w
        p.solid_box(1.9, -2.9, 1.5, 1.6, -0.05, 2.9, "native_stone", bevel=0.1, worn=True)
        for k in range(5):
            lb.box_part(p.decor, [1.12, 0.5 + k * 0.5, -2.9, 0.16, 0.1, 0.24], "native_metal", 0.0, rng)
        for _ in range(26):
            lump(p.decor, rng, rng.uniform(-4.4, 4.6), 0.0, rng.uniform(2.3, 3.8), rng.uniform(0.08, 0.28))
        return flat(f)

    return build


def cutface(seed):
    """A tall face taken down with wedges: the next block stands proud of it, split and left."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for x, w, h, z in ((-2.95, 1.9, 5.2, -1.6), (-1.0, 2.0, 6.0, -1.9), (1.0, 2.0, 4.4, -1.5), (2.95, 1.9, 5.5, -2.0)):
            p.boxes.append([x, (h - 0.05) / 2, z, w - 0.05, h + 0.05, 1.8])
            quarried(p.solid, rng, x, z, w - 0.05, 1.8, -0.05, h)
            for y in np.arange(0.9, h - 0.4, 1.15):
                lb.box_part(p.decor, [x, y, z + 0.89, w - 0.3, 0.06, 0.05], "native_metal", 0.0, rng, 0.5)
        p.solid_box(0.4, 0.3, 2.6, 1.3, -0.05, 1.7, "native_stone", bevel=0.12, worn=True)
        for k in range(6):
            lb.box_part(p.decor, [-0.6 + k * 0.4, 1.72, 0.0, 0.1, 0.24, 0.16], "native_metal", 0.0, rng)
        for x in (-2.9, 3.2):
            lb.sweep(p.decor, [(x, 0.1, 0.6), (x + 0.3, 2.9, -0.55)], [0.07, 0.06], 5, "root", rng=rng)
        for _ in range(30):
            lump(p.decor, rng, rng.uniform(-4.4, 4.4), 0.0, rng.uniform(-0.3, 2.6), rng.uniform(0.07, 0.3))
        return flat(f)

    return build


# ---------------------------------------------------------------------------------------------------------
# Scenes, set together by hand
# ---------------------------------------------------------------------------------------------------------

def leaves(m, rng, at, count, size):
    for _ in range(count):
        base = (at[0] + rng.normal(0.0, size * 0.5), at[1] + rng.normal(0.0, size * 0.3), at[2] + rng.normal(0.0, size * 0.5))
        lb.blade(m, base, size * rng.uniform(0.4, 0.9), size * 0.35, rng.uniform(0, math.tau), rng.uniform(0.5, 1.2), "leaf",
                 (0.8, 0.9, 0.75), (1.4, 1.5, 1.0))


def sapling(m, rng):
    """The one tree of the cave: a thin crooked stem that went up to the light, three boughs, small clouds of leaves."""
    trunk = [(0.9, -0.1, -1.6), (1.1, 1.2, -1.5), (0.85, 2.3, -1.2), (1.2, 3.3, -1.1)]
    ends = (((1.05, 1.5, -1.45), (1.9, 2.3, -1.6)), ((0.9, 2.2, -1.25), (0.1, 2.9, -0.8)), ((1.0, 2.8, -1.15), (1.8, 3.5, -0.7)))
    # The former sapling, built and thrown away: what is strewn round it after is drawn from the same numbers.
    spent = lb.Mesh()
    lb.sweep(spent, trunk, [0.11, 0.085, 0.06, 0.025], 6, "root", rng=rng)
    for a, b in ends:
        lb.sweep(spent, [a, b], [0.045, 0.012], 4, "root", rng=rng)
        leaves(spent, rng, b, 14, 0.34)
    leaves(spent, rng, (1.2, 3.4, -1.1), 22, 0.4)
    tk.tube(m, trunk, [0.12, 0.09, 0.066, 0.03], 331, 6, tk.BARK, 0.24, twist=0.8, cap0=None, step=dead.PLAIN)
    for k, (a, b) in enumerate(ends):
        dead.limb(m, a, b, 0.05, 332 + k, tk.BARK, sides=4, points=3, twigs=1, reach=0.4, kink=0.1)
        tk.pad(m, (b[0], b[1] + 0.06, b[2]), 0.46, 0.27, 340 + k, light=0.9, cards=13, size=0.4)
    tk.pad(m, (1.2, 3.46, -1.1), 0.6, 0.36, 344, light=1.0, cards=18, size=0.46)


def sc_fallroof(f, p):
    """A piece of the roof in three parts, and the sapling that grew where the light now falls."""
    rng = np.random.RandomState(301)
    for box, seed in (([-1.6, 0.75, -0.8, 3.2, 1.6, 2.4], 302), ([1.5, 0.4, 0.4, 2.2, 0.9, 2.0], 303), ([-0.2, 0.25, 2.1, 1.4, 0.6, 1.2], 304)):
        p.boxes.append(box)
        lb.rock_part(p.solid, box, seed, "cave")
    sapling(p.decor, rng)
    for x, z, h in ((2.9, -0.9, 0.55), (-3.3, 0.9, 0.45), (0.6, 1.1, 0.4), (2.3, 2.0, 0.5)):
        for _ in range(12):
            lb.blade(p.decor, (x + rng.normal(0, 0.15), -0.02, z + rng.normal(0, 0.15)), h * rng.uniform(0.5, 1.0), 0.05,
                     rng.uniform(0, math.tau), rng.uniform(0.2, 0.7), "leaf", (0.55, 0.6, 0.55), (1.25, 1.3, 0.95))
    for _ in range(18):
        lump(p.decor, rng, rng.uniform(-3.8, 3.8), 0.0, rng.uniform(-2.8, 3.4), rng.uniform(0.07, 0.3))


def sc_cairn(f, p):
    """Somebody marked the way: flat stones piled, a lamp that went out set on top."""
    rng = np.random.RandomState(311)
    y = -0.05
    for w, h in ((0.95, 0.4), (0.75, 0.32), (0.6, 0.28), (0.42, 0.24), (0.3, 0.2)):
        x, z = rng.uniform(-0.1, 0.1), rng.uniform(-0.1, 0.1)
        quarried(p.solid, rng, x, z, w, w * rng.uniform(0.75, 1.0), y, y + h)
        y += h
    p.boxes.append([0.0, (y - 0.05) / 2, 0.0, 1.2, y + 0.05, 1.2])
    for a in range(4):
        dx, dz = math.cos(a * math.pi / 2), math.sin(a * math.pi / 2)
        lb.box_part(p.decor, [dx * 0.11, y + 0.14, dz * 0.11, 0.05, 0.3, 0.05], "native_metal", 0.0, rng)
    lb.box_part(p.decor, [0.0, y + 0.32, 0.0, 0.34, 0.08, 0.34], "native_metal", 0.02, rng)
    lb.icosphere(p.decor, (0.0, y + 0.13, 0.0), 0.07, "lamp", rng, 1.4, 0.1)
    lb.sweep(p.decor, [(1.2, 0.18, 0.5), (1.9, 0.14, 0.9)], [0.2, 0.13], 8, "native_stone", tint=0.8)
    for _ in range(9):
        lump(p.decor, rng, rng.uniform(-1.8, 2.2), 0.0, rng.uniform(-1.4, 1.6), rng.uniform(0.06, 0.18))


def drum(m, x, y0, z, r, high, rng, tint=1.0):
    """One drum of a fluted column."""
    sides = 14

    def ring(y, k):
        return [(x + math.cos(math.tau * i / sides) * r * k * (1.0 if i % 2 else 0.9), y,
                 z + math.sin(math.tau * i / sides) * r * k * (1.0 if i % 2 else 0.9)) for i in range(sides)]

    lb.loft(m, [ring(y0, 0.96), ring(y0 + 0.08, 1.04), ring(y0 + high - 0.08, 1.0), ring(y0 + high, 0.93)], "native_stone", rng, tint)


def sc_strangled(f, p):
    """A column of the ancients that a root took hold of, broke, and still holds."""
    rng = np.random.RandomState(321)
    lb.box_part(p.solid, [0.0, 0.2, 0.0, 1.8, 0.5, 1.8], "native_stone", 0.1, rng)
    drum(p.solid, 0.0, 0.45, 0.0, 0.7, 1.5, rng)
    drum(p.solid, 0.06, 1.95, -0.03, 0.68, 1.4, rng, 0.93)
    drum(p.solid, -0.1, 3.4, 0.08, 0.66, 1.0, rng, 1.05)
    p.boxes.append([0.0, 2.2, 0.0, 1.8, 4.5, 1.8])
    # Two roots of unequal thickness, wound unevenly, one tighter at the break.
    for turn, phase, thick in ((5.1, 0.0, 0.3), (3.4, 2.9, 0.17)):
        coil, radii = [], []
        for i, t in enumerate(np.linspace(0.0, 1.0, 34)):
            angle = phase + turn * t * (1.0 + 0.25 * t) + math.sin(t * 11.0 + phase) * 0.35
            wide = 0.8 + 0.22 * math.sin(t * 7.0 + phase) ** 2 + 0.6 * (1.0 - t) ** 4
            coil.append((math.cos(angle) * wide, t * 4.7 - 0.15, math.sin(angle) * wide))
            radii.append(thick * (1.0 - 0.6 * t) + 0.04 * math.sin(t * 23.0))
        lb.sweep(p.decor, coil, radii, 7, "root", rng=rng)
    top = coil[-1]
    lb.sweep(p.decor, [top, (top[0] * 1.6, 5.2, top[2] * 1.6), (top[0] * 2.4, 4.9, top[2] * 2.4)], [0.1, 0.06, 0.02], 5, "root")
    for a in (0.6, 2.7, 4.6):
        lb.sweep(p.decor, [(math.cos(a) * 0.8, 0.5, math.sin(a) * 0.8), (math.cos(a) * 1.8, 0.14, math.sin(a) * 1.8),
                           (math.cos(a + 0.5) * 3.0, -0.1, math.sin(a + 0.5) * 3.0)], [0.22, 0.13, 0.03], 6, "root", rng=rng)
    for dx, dz, w, h in ((2.0, -1.2, 1.1, 0.7), (3.0, -0.4, 0.8, 0.5), (2.5, -2.1, 0.6, 0.35)):
        lb.box_part(p.decor, [dx, h / 2 - 0.05, dz, w, h, w * 0.8], "native_stone", 0.12, rng, 0.9)
    lb.box_part(p.decor, [-2.2, 0.15, 1.4, 1.5, 0.35, 1.3], "native_stone", 0.08, rng)
    for _ in range(12):
        lump(p.decor, rng, rng.uniform(-3.2, 3.2), 0.0, rng.uniform(-2.8, 2.8), rng.uniform(0.08, 0.3), "native_stone")


def sc_mushlog(f, p):
    """A length of dead root, hollow, and what grows out of it."""
    rng = np.random.RandomState(331)
    spine = [(-3.2, 0.62, 0.3), (-1.4, 0.75, -0.1), (0.6, 0.66, 0.0), (2.4, 0.5, 0.35)]
    lb.sweep(p.solid, spine, [0.78, 0.72, 0.66, 0.5], 10, "root", rng=rng)
    p.boxes.append([-0.4, 0.66, 0.1, 6.0, 1.7, 2.1])
    lb.sweep(p.decor, [(-3.24, 0.62, 0.3), (-3.3, 0.62, 0.32)], [0.55, 0.55], 10, "native_metal", tint=0.3)
    for x, y, z, h, r in ((-2.4, 1.3, 0.2, 0.7, 0.34), (-1.9, 1.35, -0.1, 0.45, 0.24), (-0.2, 1.25, 0.2, 1.15, 0.5),
                          (0.4, 1.2, -0.3, 0.6, 0.3), (0.9, 1.1, 0.25, 0.4, 0.2), (-2.9, 0.0, 1.5, 0.55, 0.3), (1.9, 0.0, -1.2, 0.8, 0.36),
                          (2.9, 0.0, 1.0, 0.35, 0.18), (-1.0, 0.0, -1.4, 0.3, 0.16)):
        mushroom_at(p.decor, x, y, z, h, r, rng)
    for k in range(5):
        x = -2.6 + k * 1.1
        lb.sweep(p.decor, [(x, 0.7, 0.7), (x + 0.1, 0.2, 1.3), (x + 0.3, -0.08, 2.0)], [0.14, 0.08, 0.02], 5, "root", rng=rng)


def mushroom_at(m, x, y, z, height, radius, rng):
    """A mushroom that grows from a point above the ground."""
    own = lb.Mesh()
    mushroom(own, 0.0, 0.0, height, radius, rng, height * 0.2)
    off = len(m.v)
    m.v += [(vx + x, vy + y, vz + z) for vx, vy, vz in own.v]
    m.col += own.col
    m.f += [(a + off, b + off, c + off) for a, b, c in own.f]
    m.mat += own.mat
    m.tint += own.tint


def crate(p, x, z, w, h, rng, y0=0.0):
    p.solid_box(x, z, w, w * 0.9, y0 - (0.05 if y0 == 0.0 else 0.0), y0 + h, "native_stone", bevel=0.04, tint=0.8)
    for s in (-0.36, 0.36):
        lb.box_part(p.decor, [x + s * w, y0 + h / 2, z, 0.08, h + 0.04, w * 0.9 + 0.04], "native_metal", 0.0, rng)


def sc_camp(f, p):
    """Where the quarrymen slept and never came back: a cold ring of stones, their things, one lamp still lit."""
    rng = np.random.RandomState(341)
    for k in range(9):
        a = math.tau * k / 9
        lump(p.decor, rng, math.cos(a) * 0.8, 0.0, math.sin(a) * 0.8, 0.22)
    for k in range(5):
        a = rng.uniform(0, math.tau)
        lb.sweep(p.decor, [(-math.cos(a) * 0.55, 0.08 + k * 0.02, -math.sin(a) * 0.55), (math.cos(a) * 0.55, 0.14 + k * 0.02, math.sin(a) * 0.55)],
                 [0.08, 0.07], 5, "root", rng=rng, tint=0.3)
    crate(p, -2.7, -1.4, 1.2, 0.85, rng)
    crate(p, -2.5, -0.1, 0.9, 0.62, rng)
    crate(p, -2.75, -1.35, 0.75, 0.55, rng, 0.85)
    for x, z, turn in ((1.9, -1.3, 0.5), (2.3, 1.2, -0.4)):
        dx, dz = math.cos(turn) * 0.95, math.sin(turn) * 0.95
        lb.sweep(p.decor, [(x - dx, 0.1, z - dz), (x, 0.13, z), (x + dx, 0.09, z + dz)], [0.3, 0.34, 0.26], 8, "sac", rng=rng, tint=0.7)
        lb.sweep(p.decor, [(x - dx * 1.05 + 0.04, 0.22, z - dz * 1.05), (x - dx * 0.72, 0.24, z - dz * 0.72)], [0.24, 0.24], 8, "root_cut")
    p.solid_box(0.4, -2.5, 0.16, 0.16, -0.05, 2.7, "native_metal")
    lb.sweep(p.decor, [(0.4, 2.65, -2.5), (0.4, 2.75, -1.8)], [0.05, 0.04], 4, "native_metal")
    lb.loft(p.decor, [[(0.4 + r * math.cos(math.tau * i / 6), y, -1.8 + r * math.sin(math.tau * i / 6)) for i in range(6)]
                      for y, r in ((2.22, 0.08), (2.34, 0.16), (2.52, 0.14), (2.62, 0.06))], "lamp", rng)
    for x, z in ((1.1, 2.4), (-0.6, 2.6)):
        lb.sweep(p.decor, [(x, 0.05, z), (x + 0.9, 0.09, z + 0.2)], [0.045, 0.045], 5, "root_cut")
        lb.box_part(p.decor, [x + 0.95, 0.09, z + 0.21, 0.14, 0.12, 0.44], "native_metal", 0.02, rng)


def sc_sledge(f, p):
    """A block on a sledge halfway to nowhere, the ropes still tied."""
    rng = np.random.RandomState(351)
    for z in (-0.85, 0.85):
        lb.sweep(p.solid, [(-2.5, 0.16, z), (1.9, 0.16, z), (2.5, 0.34, z), (2.85, 0.72, z)], [0.16, 0.16, 0.14, 0.09], 6, "root", rng=rng)
    for x in (-1.9, -0.2, 1.5):
        lb.box_part(p.solid, [x, 0.4, 0.0, 0.34, 0.2, 2.2], "root", 0.04, rng)
    quarried(p.solid, rng, -0.35, 0.0, 2.9, 1.7, 0.5, 1.85)
    p.boxes.append([0.0, 0.925, 0.0, 6.0, 1.95, 2.3])
    for x in (-1.3, 0.6):
        for a, b in (((x, 0.45, -1.05), (x, 1.92, -0.9)), ((x, 1.92, -0.9), (x, 1.92, 0.9)), ((x, 1.92, 0.9), (x, 0.45, 1.05))):
            lb.sweep(p.decor, [a, b], [0.05, 0.05], 5, "root_cut")
    for z in (-0.7, 0.7):
        lb.sweep(p.decor, [(2.6, 0.62, z), (3.4, 0.08, z * 1.4), (4.3, 0.04, z * 0.6)], [0.045, 0.045, 0.04], 5, "root_cut")
    for x in (-3.6, -4.3):
        lb.sweep(p.decor, [(x, 0.17, -1.2), (x + 0.1, 0.17, 1.2)], [0.18, 0.17], 8, "root", rng=rng)
    for _ in range(12):
        lump(p.decor, rng, rng.uniform(-4.4, 3.0), 0.0, rng.choice((-1, 1)) * rng.uniform(1.4, 2.6), rng.uniform(0.06, 0.22))


def sc_stair(f, p):
    """A cut stair up to a gate frame that leads nowhere now."""
    rng = np.random.RandomState(361)
    for i in range(5):
        h = 0.36 * (i + 1)
        p.solid_box(0.0, 2.6 - i * 0.62, 4.2 - i * 0.16, 0.62, -0.05, h, "native_stone", bevel=0.04, worn=i in (1, 3))
    p.solid_box(0.0, -1.6, 5.0, 2.2, -0.05, 1.8, "native_stone", bevel=0.1)
    for x, top in ((-1.7, 5.4), (1.7, 3.9)):
        p.solid_box(x, -1.9, 0.9, 0.9, 1.8, top, "native_stone", bevel=0.08, worn=top < 5.0)
    lb.box_part(p.aerial, [-0.8, 5.65, -1.9, 2.9, 0.55, 1.1], "native_stone", 0.1, rng)
    lb.box_part(p.aerial, [0.85, 5.5, -1.9, 0.5, 0.45, 0.9], "native_stone", 0.06, rng)
    lb.box_part(p.decor, [2.9, 0.22, 0.6, 1.9, 0.46, 0.8], "native_stone", 0.1, rng)
    for x in (-2.35, 2.35):
        p.solid_box(x, 3.0, 0.5, 0.5, -0.05, 0.9, "native_stone", bevel=0.06)
        lb.icosphere(p.decor, (x, 1.05, 3.0), 0.13, "lamp", rng, 1.4, 0.1)
    for _ in range(14):
        lump(p.decor, rng, rng.uniform(-4.0, 4.0), 0.0, rng.uniform(-3.4, 3.8), rng.uniform(0.07, 0.24), "native_stone")


def sc_beast(f, p):
    """Bones of something long, lying as it lay down."""
    rng = np.random.RandomState(371)
    spine = [(-3.8, 0.1, 0.9), (-2.4, 0.5, 0.2), (-0.8, 0.85, -0.3), (0.9, 0.8, -0.2), (2.4, 0.45, 0.4), (3.9, 0.08, 1.3)]
    lb.sweep(p.decor, spine, [0.08, 0.16, 0.2, 0.2, 0.15, 0.05], 7, "bone", rng=rng)
    for a, b in zip(spine[:-1], spine[1:]):
        for t in (0.25, 0.75):
            at = [a[k] + (b[k] - a[k]) * t for k in range(3)]
            lb.icosphere(p.decor, at, 0.24, "bone", rng, 0.8, 0.2)
            lb.sweep(p.decor, [(at[0], at[1] + 0.15, at[2]), (at[0] - 0.1, at[1] + 0.55, at[2] - 0.1)], [0.08, 0.02], 5, "bone")
    for k, x in enumerate((-2.2, -1.2, -0.2, 0.8, 1.7)):
        high = 2.3 - abs(x) * 0.35
        for s in (-1.0, 1.0):
            if (k, s) in ((1, 1.0), (4, -1.0)):
                continue
            rib = [(x, 0.75, s * 0.1), (x + 0.1, high, s * 1.0), (x + 0.25, high * 0.55, s * 1.75), (x + 0.35, -0.1, s * 1.7)]
            lb.sweep(p.decor, rib, [0.13, 0.11, 0.09, 0.05], 6, "bone", rng=rng)
    for x, z in ((-2.2, 1.7), (-0.2, -1.7), (0.8, 1.7)):
        p.solid_box(x + 0.3, z, 0.4, 0.4, -0.05, 0.8, "cave", bevel=0.08)


def sc_shrine(f, p):
    """Three standing stones round a low table, and small lights that somebody still tends, or something."""
    rng = np.random.RandomState(381)
    p.solid_box(0.0, 0.0, 1.7, 1.1, -0.05, 0.5, "native_stone", bevel=0.08)
    p.solid_box(0.0, 0.0, 2.1, 1.4, 0.5, 0.72, "native_stone", bevel=0.05)
    for x, z, w, h in ((0.0, -1.9, 1.1, 3.9), (-2.1, -0.7, 0.85, 2.7), (2.0, -0.9, 0.8, 2.3)):
        p.solid_box(x, z, w, 0.55, -0.05, h, "native_stone", bevel=0.14, worn=True)
        lb.box_part(p.decor, [x, h * 0.62, z + 0.285, w * 0.16, h * 0.3, 0.04], "native_glow", 0.0, rng, 0.6)
    for x, z, h in ((-0.7, 0.2, 0.2), (-0.45, -0.2, 0.34), (0.6, 0.15, 0.26), (0.2, 0.3, 0.14), (-1.4, 0.9, 0.1), (1.5, 0.7, 0.12)):
        y = 0.72 if abs(x) < 1.0 else 0.0
        lb.sweep(p.decor, [(x, y, z), (x, y + h, z)], [0.055, 0.05], 6, "root_cut")
        lb.icosphere(p.decor, (x, y + h + 0.05, z), 0.04, "lamp", rng, 1.9, 0.1)
    for k in range(12):
        a = math.tau * k / 12
        if k % 5 != 2:
            lump(p.decor, rng, math.cos(a) * 3.0, 0.0, math.sin(a) * 2.6, 0.24, "native_stone")


def sc_brood(f, p):
    """A bed where the brood has broken out: torn husks, and the few not yet."""
    rng = np.random.RandomState(391)
    for k in range(16):
        a = rng.uniform(0, math.tau)
        path = [(0.0, 0.05, 0.0), (math.cos(a) * 1.6, rng.uniform(0.05, 0.22), math.sin(a) * 1.6),
                (math.cos(a + 0.5) * rng.uniform(2.6, 3.8), -0.08, math.sin(a + 0.5) * rng.uniform(2.6, 3.8))]
        lb.sweep(p.decor, path, [0.2, 0.11, 0.02], 5, "root", rng=rng)
    for x, z, r in ((-1.5, -0.6, 0.75), (0.9, 1.3, 0.62), (1.6, -1.2, 0.55)):
        sides = 9
        low = [(x + math.cos(math.tau * i / sides) * r * 0.75, -0.04, z + math.sin(math.tau * i / sides) * r * 0.75) for i in range(sides)]
        belly = [(x + math.cos(math.tau * i / sides) * r, r * 0.55, z + math.sin(math.tau * i / sides) * r) for i in range(sides)]
        lip = [(x + math.cos(math.tau * i / sides) * r * rng.uniform(0.8, 1.35), r * rng.uniform(0.8, 1.6),
                z + math.sin(math.tau * i / sides) * r * rng.uniform(0.8, 1.35)) for i in range(sides)]
        lb.loft(p.decor, [low, belly, lip], "sac", rng, cap=False)
        lb.icosphere(p.decor, (x, 0.12, z), r * 0.55, "yolk", rng, 0.4, 0.3)
    for x, z, r in ((0.0, -0.1, 0.42), (-0.4, 1.0, 0.3), (2.4, 0.4, 0.34)):
        rings = [[(x + r * wide * math.cos(math.tau * i / 8), r * high, z + r * wide * math.sin(math.tau * i / 8)) for i in range(8)]
                 for high, wide in ((-0.05, 0.6), (0.6, 1.0), (1.4, 0.8), (1.85, 0.25))]
        lb.loft(p.decor, rings, "sac", rng)
        lb.icosphere(p.decor, (x, r * 1.55, z + r * 0.7), r * 0.26, "yolk", rng, 1.3)


def sc_wellhead(f, p):
    """The ancients' small well, long dry: a ring of cut stone, a broken windlass, the bucket on its side."""
    rng = np.random.RandomState(395)
    for k in range(12):
        a = math.tau * k / 12
        h = 0.85 if k not in (2, 3) else 0.35
        p.solid_box(math.cos(a) * 1.35, math.sin(a) * 1.35, 0.68, 0.68, -0.05, h, "native_stone", bevel=0.06, worn=k in (2, 3))
    lb.sweep(p.decor, [(0.0, 0.02, 0.0), (0.0, 0.03, 0.0)], [1.1, 1.1], 16, "native_metal", tint=0.15)
    for x in (-1.45, 1.45):
        p.solid_box(x, 0.0, 0.3, 0.3, 0.85, 2.7, "native_stone", bevel=0.04, worn=x > 0)
    lb.sweep(p.decor, [(-1.5, 2.55, 0.0), (0.5, 2.5, 0.0), (1.0, 1.9, 0.2)], [0.13, 0.12, 0.08], 7, "root", rng=rng)
    lb.sweep(p.decor, [(-0.2, 2.5, 0.05), (-0.2, 1.0, 0.05)], [0.03, 0.03], 4, "root_cut")
    lb.sweep(p.decor, [(2.4, 0.3, 0.9), (3.0, 0.26, 1.4)], [0.3, 0.24], 10, "native_metal")
    for _ in range(10):
        lump(p.decor, rng, rng.uniform(-3.0, 3.4), 0.0, rng.uniform(-2.6, 2.6), rng.uniform(0.07, 0.22), "native_stone")


SCENES = (
    ("sc_fallroof", sc_fallroof),
    ("sc_cairn", sc_cairn),
    ("sc_strangled", sc_strangled),
    ("sc_mushlog", sc_mushlog),
    ("sc_camp", sc_camp),
    ("sc_sledge", sc_sledge),
    ("sc_stair", sc_stair),
    ("sc_beast", sc_beast),
    ("sc_shrine", sc_shrine),
    ("sc_brood", sc_brood),
    ("sc_wellhead", sc_wellhead),
)


def scene(build):
    def built(f, p):
        build(f, p)
        return flat(f)

    return built


def catalogue():
    def piece(pid, weight, tags, build):
        # The plan of the cave places them: none is drawn by weight.
        lb.add("hw_" + pid, (1, 1), weight, tags, build)

    piece("boulders_a", 0.0, ["rocks"], boulders(101, ((-0.8, 0.4, 3.6, 3.0, 2.2), (2.2, -1.2, 2.0, 2.4, 1.1), (1.2, 2.4, 1.4, 1.2, 0.7))))
    piece("boulders_b", 0.0, ["rocks"], boulders(102, ((0.2, -0.2, 2.6, 4.4, 1.5), (-2.6, 1.8, 1.6, 1.6, 0.9))))
    piece("boulders_c", 0.0, ["rocks"], boulders(103, ((-1.4, -1.0, 1.8, 1.6, 0.7), (1.0, 0.8, 2.2, 2.0, 1.0), (2.8, -2.4, 1.2, 1.2, 0.5))))
    piece("teeth_a", 0.0, ["rocks"], stalagmites(111, ((0.0, 0.0, 0.9, 5.2), (2.3, 1.4, 0.55, 2.4), (-1.8, 1.9, 0.4, 1.5))))
    piece("teeth_b", 0.0, ["rocks"], stalagmites(112, ((-1.2, -0.8, 0.65, 3.4), (1.4, 0.6, 0.75, 4.2), (-0.4, 2.6, 0.35, 1.2))))
    piece("pillar_a", 0.0, ["rocks"], pillar(121, 2.05, 26.0))
    piece("pillar_b", 0.0, ["rocks"], pillar(122, 1.6, 20.0))
    piece("hang_a", 0.0, ["rocks"], hanging(131, ((0.0, 0.0, 0.8, 4.0), (1.8, 0.9, 0.5, 2.2), (-1.4, 1.5, 0.35, 1.4), (-1.9, -1.3, 0.55, 2.8), (0.9, -2.0, 0.3, 1.0))))
    piece("hang_b", 0.0, ["rocks"], hanging(132, ((-0.6, 0.3, 0.55, 2.6), (1.2, -0.7, 0.4, 1.7), (0.4, 1.8, 0.3, 1.1), (-2.2, -1.0, 0.28, 0.9), (2.4, 1.6, 0.32, 1.2))))
    piece("fang", 0.0, ["rocks"], fang(141, 1.15, 6.0))
    piece("fallen", 0.0, ["rocks"], fallen(142))
    piece("root_a", 0.0, ["rocks"], trunks(151, ((-0.6, 0.0, 0.75, 9.0, 1.6, 0.6), (1.6, -0.8, 0.45, 6.5, -1.4, 0.9))))
    piece("root_b", 0.0, ["rocks"], trunks(152, ((0.2, 0.4, 1.1, 14.0, -1.2, -1.0),)))
    piece("root_c", 0.0, ["rocks"], trunks(153, ((-1.8, 1.2, 0.4, 5.0, 1.5, -0.8), (1.2, -1.4, 0.5, 7.0, -0.6, 1.6), (1.8, 1.8, 0.32, 3.6, -1.2, -0.4))))
    lb.add("hw_arch", (2, 1), 0.0, ["rocks"], arch(161, 6.4))
    piece("caps_a", 0.0, ["rocks", "drape"], caps(171, 9, 2.2, 1.9))
    piece("caps_b", 0.0, ["rocks", "drape"], caps(172, 14, 3.0, 0.8))
    piece("caps_tall", 0.0, ["rocks"], caps(173, 7, 2.6, 5.5))
    piece("lamp", 0.0, ["rocks"], lamp(181))
    piece("cut_a", 0.0, ["rocks"], cut_stone(191, ((-1.6, -0.6, 3.0, 1.6, 0.0, 1.2), (-1.4, -0.6, 2.0, 1.4, 1.2, 2.2), (1.9, 1.2, 1.8, 2.8, 0.0, 0.9), (0.4, -2.8, 2.4, 1.2, 0.0, 0.6))))
    piece("cut_b", 0.0, ["rocks"], cut_stone(192, ((0.0, 0.0, 1.6, 5.0, 0.0, 1.4), (0.1, -0.8, 1.4, 2.2, 1.4, 2.6), (2.6, 0.9, 1.6, 1.6, 0.0, 0.7))))
    piece("woodpile", 0.0, ["rocks"], woodpile(201))
    piece("winch", 0.0, ["rocks"], winch(211))
    piece("sacs_a", 0.0, ["rocks"], sacs(221, ((-0.6, 0.0, 0.8), (1.1, 0.9, 0.55), (0.6, -1.3, 0.45))))
    piece("sacs_b", 0.0, ["rocks"], sacs(222, ((0.0, 0.3, 1.15), (-1.9, -1.2, 0.5), (2.0, -0.6, 0.6), (-1.2, 2.1, 0.4))))
    piece("clutch", 0.0, ["rocks"], sacs(223, ((0.0, -0.3, 1.7), (-2.2, 0.4, 1.1), (2.1, -0.2, 0.95), (-0.9, 1.8, 0.85),
                                               (1.2, 1.7, 0.7), (0.4, -2.6, 0.9), (-2.4, -2.0, 0.6), (2.6, 2.2, 0.5))))
    piece("scree_a", 0.0, ["rocks", "drape"], scree(231, 46, 4.0, 2.4))
    piece("scree_b", 0.0, ["rocks", "drape"], scree(232, 30, 2.8, 2.0))
    piece("stubs_a", 0.0, ["rocks", "drape"], stubs(241, 15))
    piece("stubs_b", 0.0, ["rocks", "drape"], stubs(242, 9))
    piece("ridge", 0.0, ["rocks", "drape"], ridge(251))
    piece("slabs", 0.0, ["rocks", "drape"], slabs(261))
    piece("tuft_a", 0.0, ["rocks", "drape"], tufts(271, 7, 0.55))
    piece("tuft_b", 0.0, ["rocks", "drape"], tufts(272, 4, 0.42))
    piece("rims_a", 0.0, ["rocks", "drape"], rims(291, ((0.0, 0.0, 1.9), (2.6, 1.5, 1.1), (-2.2, 1.9, 0.9), (1.4, -2.3, 1.2))))
    piece("rims_b", 0.0, ["rocks", "drape"], rims(292, ((-1.0, -0.6, 1.5), (1.4, 0.8, 1.6), (-1.9, 2.0, 0.8))))
    piece("fan_a", 0.0, ["rocks", "drape"], fan(301, 110))
    piece("fan_b", 0.0, ["rocks", "drape"], fan(302, 70))
    piece("terrace_a", 0.0, ["rocks", "drape"], terrace(311))
    piece("terrace_b", 0.0, ["rocks", "drape"], terrace(314))
    piece("heap_a", 0.0, ["rocks"], heap(321, ((0.1, 0.0, 0.0, 1.7, 1.2, 0.42, 0.3, 0.02), (0.5, 0.32, -0.2, 1.2, 0.85, 0.34, 1.4, 0.22),
                                               (-0.5, 0.6, 0.3, 0.85, 0.6, 0.28, 2.6, -0.3), (-2.2, -0.1, 1.1, 0.8, 0.6, 0.3, 0.9, 0.26))))
    piece("heap_b", 0.0, ["rocks"], heap(322, ((-0.3, 0.0, 0.2, 1.3, 1.0, 0.36, 2.1, 0.1), (0.9, 0.22, 0.0, 1.1, 0.7, 0.3, 0.2, 0.34),
                                               (1.9, -0.08, -1.2, 0.75, 0.55, 0.26, 1.7, -0.18))))
    piece("flowstone", 0.0, ["rocks"], flowstone(281))
    piece("bench", 0.0, ["rocks"], bench(282))
    piece("cutface", 0.0, ["rocks"], cutface(283))
    for pid, build in SCENES:
        piece(pid, 0.0, ["rocks"], scene(build))
    for pid, size, build in giants.GIANTS:
        lb.add("hw_" + pid, size, 0.0, ["rocks"], build)


def footprint(props):
    """Where a piece rests, cell by cell, for the furnisher (hollow_furnish.gd): `foot`, the points low enough to
    stand on the ground, [x, z, y]; `top`, the roots of what hangs, which must be in the rock of the vault; `low` and `tall`, its ends."""
    low, high = {}, {}
    for part in (props.solid, props.aerial, props.decor):
        for x, y, z in part.v:
            cell = (math.floor(x / 0.5), math.floor(z / 0.5))
            if cell not in low or y < low[cell][1]:
                low[cell] = ((x, z), y)
            if cell not in high or y > high[cell][1]:
                high[cell] = ((x, z), y)

    def points(cells, keep):
        return [[round(x, 2), round(z, 2), round(y, 2)] for _, ((x, z), y) in sorted(cells.items()) if keep(y)]

    return {"foot": points(low, lambda y: y <= 0.3), "top": points(high, lambda y: y >= 0.5),
            "low": round(min([y for _, y in low.values()] + [0.0]), 2),
            "tall": round(max([y for _, y in high.values()] + [0.0]), 2)}


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "--out" not in argv:
        sys.argv += (["--"] if "--" not in sys.argv else []) + ["--out", DEFAULT_OUT]
    lb.SPECS.clear()
    lb.catalogue = catalogue
    lb.weather = stain
    lb.MATERIALS.update(tk.MATERIALS)  # the sapling under the fallen roof
    # The base planet's scatter and vista are not this cave's: it has far things of its own.
    sys.argv += ["--no-scatter", "--no-vista"]
    feet = {}
    build_piece = lb.build_piece

    def noted(spec):
        built = build_piece(spec)
        feet[spec["id"]] = footprint(built[2])
        return built

    lb.build_piece = noted
    lb.main()
    if "--only" not in sys.argv:
        with open(os.path.join(sys.argv[sys.argv.index("--out") + 1], "feet.json"), "w") as out:
            out.write("{\n" + ",\n".join('  %s: %s' % (json.dumps(k), json.dumps(v, separators=(",", ":")))
                                         for k, v in feet.items()) + "\n}\n")
    if "--only" not in sys.argv:
        # What of a model the enemies' grid would not see gets its boxes.
        grid_boxes.mend(sys.argv[sys.argv.index("--out") + 1])
        giants.export_far(sys.argv[sys.argv.index("--out") + 1])


if __name__ == "__main__":
    main()
