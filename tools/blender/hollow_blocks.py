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
- what the ancients left: warm lamps, cut stone, root cut and stacked like firewood, a winch over a pit.
"""

import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import level_blocks as lb  # noqa: E402

DEFAULT_OUT = "mods/core/level/hollow"

lb.MATERIALS.update({
    "cave": ((0.115, 0.118, 0.128), 0.0, False),  # wet dark stone of the cave
    "root": ((0.105, 0.082, 0.072), 0.0, False),  # the living root
    "root_cut": ((0.3, 0.2, 0.15), 0.0, False),  # where it was sawn
    "vein": ((0.16, 0.4, 0.72), 1.4, False),  # cold light in the root
    "cap": ((0.17, 0.21, 0.24), 0.2, True),  # pale mushrooms
    "gill": ((0.2, 0.46, 0.52), 0.9, True),  # their lit underside
    "sac": ((0.19, 0.13, 0.11), 0.06, False),  # the brood
    "lamp": ((1.0, 0.56, 0.2), 2.6, False),  # the ancients' warm light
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

def spike(m, x, z, y0, height, radius, rng, mat="cave", sides=7, lean=(0.0, 0.0)):
    """A tooth of stone: ringed, tapering, bent a little; a negative height hangs."""
    rings = []
    steps = 6
    turn = rng.uniform(0, math.tau)
    for i in range(steps + 1):
        t = i / steps
        r = radius * (1.0 - t) ** 1.25 + 0.02
        r *= 1.0 + (0.16 if i % 2 else -0.05) * (1.0 - t)
        off_x = lean[0] * t * t + rng.uniform(-0.05, 0.05) * radius
        off_z = lean[1] * t * t + rng.uniform(-0.05, 0.05) * radius
        y = y0 + height * t
        ring = [(x + off_x + r * math.cos(turn + math.tau * k / sides) * rng.uniform(0.85, 1.12), y,
                 z + off_z + r * math.sin(turn + math.tau * k / sides) * rng.uniform(0.85, 1.12))
                for k in range(sides)]
        rings.append(ring)
    if height < 0:  # the skin is made from the bottom up
        rings.reverse()
    lb.loft(m, rings, mat, rng, tones=[rng.uniform(0.82, 1.15) for _ in range(steps)], bottom=True)


def twisted(p, mesh, pts, radii, rng, vein=True, sides=7):
    """A limb of the root along `pts`, with a vein of light wound round it."""
    lb.sweep(mesh, pts, radii, sides, "root", rng=rng)
    if not vein:
        return
    path = []
    wide = []
    total = 0.0
    phase = rng.uniform(0, math.tau)
    for a, b, ra, rb in zip(pts[:-1], pts[1:], radii[:-1], radii[1:]):
        for s in range(4):
            t = s / 4.0
            at = [a[k] + (b[k] - a[k]) * t for k in range(3)]
            r = ra + (rb - ra) * t
            ang = phase + total * 2.2
            path.append((at[0] + math.cos(ang) * r * 0.93, at[1], at[2] + math.sin(ang) * r * 0.93))
            wide.append(max(0.018, r * 0.075))
            total += 0.25
    lb.sweep(p.decor, path, wide, 4, "vein", caps=(False, False))


def mushroom(m, x, z, height, radius, rng, lean=0.0):
    """A thin pale stalk, a domed cap with a drooping rim and a lit underside."""
    a = rng.uniform(0, math.tau)
    top = (x + math.cos(a) * lean, height, z + math.sin(a) * lean)
    mid = (x + math.cos(a) * lean * 0.3, height * 0.55, z + math.sin(a) * lean * 0.3)
    lb.sweep(m, [(x, -0.05, z), mid, top], [radius * 0.22, radius * 0.13, radius * 0.11], 5, "cap", tint=0.8)
    sides = 9
    reach = [rng.uniform(0.85, 1.12) for _ in range(sides)]

    def ring(out, high, tone=1.0):
        return [m.vert((top[0] + radius * out * reach[k] * math.cos(math.tau * k / sides), top[1] + radius * high,
                        top[2] + radius * out * reach[k] * math.sin(math.tau * k / sides)), (tone, tone, tone))
                for k in range(sides)]

    rim, shoulder, brow = ring(1.0, -0.3, 0.75), ring(0.82, 0.14), ring(0.45, 0.45, 1.1)
    crown = m.vert((top[0], top[1] + radius * 0.56, top[2]), (1.15, 1.15, 1.15))
    under = m.vert((top[0], top[1] + radius * 0.05, top[2]))
    for k in range(sides):
        j = (k + 1) % sides
        m.tri(crown, brow[j], brow[k], "cap", rng.uniform(0.9, 1.1))
        for high, low in ((brow, shoulder), (shoulder, rim)):
            m.tri(high[k], high[j], low[j], "cap", rng.uniform(0.85, 1.1))
            m.tri(high[k], low[j], low[k], "cap", rng.uniform(0.85, 1.1))
        m.tri(under, rim[k], rim[j], "gill", rng.uniform(0.8, 1.1))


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
        for x, z, r, h in teeth:
            p.boxes.append([x, h / 2 - 0.05, z, r * 3.2, h + 0.1, r * 3.2])
            spike(p.solid, x, z, -0.05, h + 0.05, r * 1.1, rng, lean=(rng.uniform(-0.1, 0.1) * r, rng.uniform(-0.1, 0.1) * r))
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
        for x, z, r, h in teeth:
            spike(p.decor, x, z, 0.5, -h - 0.5, r, rng, lean=(rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2)))
        return flat(f)

    return build


def fang(seed, radius, length):
    """One great stalactite, the kind that can be shot down: a model of its own, hanging below its origin."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        spike(p.decor, 0.0, 0.0, 0.8, -length - 0.8, radius, rng, sides=9, lean=(0.15, -0.1))
        # The thread of light round it tells it from the teeth that only hang there.
        path = []
        for i in range(20):
            t = i / 19.0
            a = t * math.tau * 1.3
            r = radius * (1.0 - 0.45 * t) * 1.02 + 0.03
            path.append((0.07 * t + math.cos(a) * r, -length * (0.04 + 0.44 * t), -0.05 * t + math.sin(a) * r))
        lb.sweep(p.decor, path, [0.045 - 0.025 * i / 19.0 for i in range(20)], 4, "vein", caps=(False, False))
        for k in range(4):
            a = k * 1.7 + 0.3
            spike(p.decor, math.cos(a) * radius * 0.8, math.sin(a) * radius * 0.8, 0.6,
                  -length * rng.uniform(0.25, 0.5), radius * 0.45, rng)
        # A band of the root that holds it, lit: what says it may be shot.
        ring = [(math.cos(a) * radius * 0.88, -0.35 + math.sin(a * 3) * 0.1, math.sin(a) * radius * 0.88)
                for a in np.linspace(0, math.tau, 17)[:-1]]
        lb.sweep(p.decor, ring, [0.11] * 16, 5, "root", closed=True)
        ring = [(x * 1.12, y - 0.04, z * 1.12) for x, y, z in ring]
        lb.sweep(p.decor, ring, [0.035] * 16, 4, "vein", closed=True)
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
            rings = [[(x + r * wide * rng.uniform(0.93, 1.07) * math.cos(math.tau * i / 9), r * high,
                       z + r * wide * rng.uniform(0.93, 1.07) * math.sin(math.tau * i / 9)) for i in range(9)]
                     for high, wide in ((-0.04, 0.7), (0.45, 1.0), (1.05, 1.02), (1.6, 0.8), (2.0, 0.5), (2.18, 0.18))]
            lb.loft(p.solid, rings, "sac", rng)
            lb.icosphere(p.decor, (x, r * 1.1, z), r * 0.45, "vein", rng, 1.3, 0.1)
            for k in range(5):
                a = k * math.tau / 5 + rng.uniform(-0.3, 0.3)
                path = [(x + math.cos(a) * r * 0.5, r * 1.9, z + math.sin(a) * r * 0.5),
                        (x + math.cos(a) * r * 1.15, r * 0.8, z + math.sin(a) * r * 1.15),
                        (x + math.cos(a + 0.3) * r * 1.9, -0.1, z + math.sin(a + 0.3) * r * 1.9)]
                lb.sweep(p.decor, path, [r * 0.1, r * 0.11, r * 0.05], 5, "root", rng=rng)
        return flat(f)

    return build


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
    piece("caps_a", 0.0, ["rocks"], caps(171, 9, 2.2, 1.9))
    piece("caps_b", 0.0, ["rocks"], caps(172, 14, 3.0, 0.8))
    piece("caps_tall", 0.0, ["rocks"], caps(173, 7, 2.6, 5.5))
    piece("lamp", 0.0, ["rocks"], lamp(181))
    piece("cut_a", 0.0, ["rocks"], cut_stone(191, ((-1.6, -0.6, 3.0, 1.6, 0.0, 1.2), (-1.4, -0.6, 2.0, 1.4, 1.2, 2.2), (1.9, 1.2, 1.8, 2.8, 0.0, 0.9), (0.4, -2.8, 2.4, 1.2, 0.0, 0.6))))
    piece("cut_b", 0.0, ["rocks"], cut_stone(192, ((0.0, 0.0, 1.6, 5.0, 0.0, 1.4), (0.1, -0.8, 1.4, 2.2, 1.4, 2.6), (2.6, 0.9, 1.6, 1.6, 0.0, 0.7))))
    piece("woodpile", 0.0, ["rocks"], woodpile(201))
    piece("winch", 0.0, ["rocks"], winch(211))
    piece("sacs_a", 0.0, ["rocks"], sacs(221, ((-0.6, 0.0, 0.8), (1.1, 0.9, 0.55), (0.6, -1.3, 0.45))))
    piece("sacs_b", 0.0, ["rocks"], sacs(222, ((0.0, 0.3, 1.15), (-1.9, -1.2, 0.5), (2.0, -0.6, 0.6), (-1.2, 2.1, 0.4))))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "--out" not in argv:
        sys.argv += (["--"] if "--" not in sys.argv else []) + ["--out", DEFAULT_OUT]
    lb.SPECS.clear()
    lb.catalogue = catalogue
    lb.weather = stain
    lb.main()


if __name__ == "__main__":
    main()
