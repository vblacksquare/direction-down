"""What stands on the Barren Fields: the stone mill with its sails, the ancients' ring, their broken tower and the gate
that leads nowhere, and between them the smaller ruins the wheat grows through. barren_fields_blocks.py adds them to
its catalogue; the shapes of land and the landing's paving are barren_fields_more.py's.

The stone is `native_stone`, as on the other planets. The mill is of `bf_fieldstone`, its
wood and cloth of `bf_thing`.
"""

import math
import os

import numpy as np

import barren_fields_blocks as bf
import level_blocks as lb
import scene_blocks
from barren_fields_blocks import CUT, DARKWOOD, FIELDSTONE, HOLLOW, LINEN, WOOD, beam, hexa

STONE = "native_stone"
# The mill, metres: the foot of its wall, the eaves, the top of the cap, and where the sails turn (x is 0). The game
# hangs the sails there itself: HUB is also in mods/core/barren_fields_mill.gd.
MILL_FOOT, MILL_EAVES, MILL_TOP = 0.9, 17.0, 22.4
HUB = (18.0, 5.4)  # y, z
SAIL = 12.8
# The doorway: where its arch springs from, the inner and the outer radius of its stones, and the line in between that the
# stones of the wall are cut along.
SPRING, ARCH_IN, ARCH_OUT, ARCH_CUT = 3.0, 1.02, 1.58, 1.3


def hold(p, cx, cz, sx, sz, y0, y1):
    """A wall to shots and feet round stone drawn without a box of its own. The export wants a mesh at a box's top: a
    chip of stone inside the wall."""
    p.boxes.append([round(v, 3) for v in (cx, (y0 + y1) / 2, cz, sx, y1 - y0, sz)])
    lb.box_part(p.solid, [cx, y1 - 0.05, cz, 0.08, 0.1, 0.08], STONE, 0.0, np.random.RandomState(1), 0.6)


def hold_round(p, r, y0, y1, cx=0.0, cz=0.0):
    """The boxes of a round wall: three that cross."""
    for a, b in ((1.0, 0.45), (0.76, 0.76), (0.45, 1.0)):
        hold(p, cx, cz, 2 * r * a, 2 * r * b, y0, y1)


def soften(faces, out, size, rng):
    """Takes the edges off the face of a solid that looks along `out`: what the weather does to a stone in a wall."""
    def normal(poly):
        a, b, c = (np.array(poly[k]) for k in (0, 1, 2))
        n = np.cross(b - a, c - a)
        return n / max(np.linalg.norm(n), 1e-9)

    turned = [normal(poly) for poly, _ in faces]
    face = max(range(len(faces)), key=lambda k: float(np.dot(turned[k], out)))
    poly = faces[face][0]
    size = min(size, 0.15 * min(math.dist(p, q) for p, q in zip(poly, poly[1:] + poly[:1]) if math.dist(p, q) > 0.1))
    cuts = []
    for p, q in zip(poly, poly[1:] + poly[:1]):
        for k, (other, _) in enumerate(faces):
            if k != face and all(any(max(abs(e[a] - c[a]) for a in range(3)) < 1e-4 for c in other) for e in (p, q)):
                n = turned[face] * rng.uniform(0.8, 1.2) + turned[k]
                n /= np.linalg.norm(n)
                cuts.append((n, min(float(np.dot(n, p)), float(np.dot(n, q))) - size * rng.uniform(0.5, 0.9)))
                break
    for n, d in cuts:
        faces = lb.clip(faces, tuple(n), d, 0.9)
    return faces


def block(m, lo, hi, tint, rng, chips=0, out=None, cut=None):
    """One stone of a wall between two rings of four corners. `out`: where its weathered face looks; `cut`: a plane
    (normal, distance) behind which it stays."""
    faces = lb.prism([lo, hi], 1.05)
    if cut:
        faces = lb.clip(faces, cut[0], cut[1], 1.0)
    if chips:
        faces = lb.chip(faces, rng, 0.12, chips)
    if out is not None:
        faces = soften(faces, np.array(out), 0.1, rng)
    lb.add_solid(m, faces, FIELDSTONE, rng, tint)


def wedge(m, a0, a1, r_in, r_out, y0, y1, tint, rng, lean=0.0, chips=0, cut=None):
    """A stone of a round wall, from angle a0 to a1; `lean`: how far its top draws in."""
    def ring(y, back):
        return [(r * math.cos(a), y, r * math.sin(a)) for r, a in
                ((r_in - back, a0), (r_out - back, a0), (r_out - back, a1), (r_in - back, a1))]
    mid = (a0 + a1) / 2
    block(m, ring(y0, 0.0), ring(y1, lean), tint, rng, chips, (math.cos(mid), 0.0, math.sin(mid)), cut)


# ---------------------------------------------------------------------------------------------------------
# The mill
# ---------------------------------------------------------------------------------------------------------

def mill_radius(y):
    t = min(max((y - MILL_FOOT) / (MILL_EAVES - MILL_FOOT), 0.0), 1.0)
    return 4.85 - 1.6 * t ** 0.8


def _round_wall(at, normal):
    """The wall of the mill is lit as the round it is: its stones turn from light to shade one after another."""
    r = math.hypot(at[0], at[2])
    if at[1] < MILL_FOOT - 0.1 or not 2.8 < r < 5.4:
        return normal
    n = np.array((at[0] / r, 0.1, at[2] / r))
    if float(np.dot(n, normal)) < 0.8:
        return normal
    n = n * 0.8 + normal * 0.2
    return n / np.linalg.norm(n)


lb.ROUNDED[FIELDSTONE] = _round_wall


def _off(a, b):
    return abs(math.atan2(math.sin(a - b), math.cos(a - b)))


def mill(p, seed):
    """A great round mill of field stone. Its front (+z) has the door and the sails; high on one side the wall has
    fallen out, and the cap has lost a third of its shingles."""
    rng = np.random.RandomState(seed)
    m = p.aerial
    p.structure_pad(0.0, 0.0, 7.4, 7.4)
    for r, y0, y1, tint in ((6.7, -1.0, 0.45, 0.8), (5.85, 0.4, MILL_FOOT, 0.92)):
        sides = 15
        for k in range(sides):
            a0, a1 = 2 * math.pi * k / sides, 2 * math.pi * (k + 1) / sides
            wedge(m, a0 + 0.006, a1 - 0.006, 2.0, r + rng.uniform(-0.1, 0.1), y0, y1 - rng.uniform(0.0, 0.05), tint * rng.uniform(0.9, 1.1), rng)
        hold_round(p, r, -0.05, y1)
    for y0, y1 in ((MILL_FOOT, 5.0), (5.0, 11.0), (11.0, MILL_EAVES)):
        hold_round(p, mill_radius(y0), y0, y1)
    front = math.pi / 2
    windows = ((front + 0.16, 7.2), (front - 1.35, 5.4), (front + 1.7, 9.0), (front + 3.0, 6.3))
    breach = front + 0.95
    y = MILL_FOOT
    course = 0
    while y < MILL_EAVES - 0.3:
        high = rng.uniform(0.62, 1.02) * (1.12 if y < 4.0 else 1.0)
        top = min(y + high, MILL_EAVES)
        for line in (SPRING, SPRING + ARCH_OUT, MILL_EAVES):  # no joint runs close to these
            if y < line < top + 0.45:
                top = line
        r = mill_radius(y)
        count = int(round(2 * math.pi * r / rng.uniform(1.45, 2.05)))
        edges = np.cumsum(rng.uniform(0.65, 1.35, count))
        edges = np.concatenate([[0.0], edges / edges[-1]]) * 2 * math.pi + course * 0.37
        middle = (y + top) / 2
        stones = list(zip(edges, edges[1:]))
        doorway = middle < SPRING + ARCH_OUT
        if doorway:  # a stone over the middle of the door is two, one for each side
            stones = [s for a0, a1 in stones for at in [front + 2 * math.pi * round(((a0 + a1) / 2 - front) / (2 * math.pi))]
                      for s in ([(a0, at), (at, a1)] if a0 < at < a1 else [(a0, a1)])]
        for a0, a1 in stones:
            # A stone that reaches into an opening is cut at its jamb.
            for at, half in [(w, 0.48 / r) for w, wy in windows if abs(middle - wy) < 0.85]:
                lo, hi = at - half, at + half
                turn = 2 * math.pi * round(((a0 + a1) / 2 - at) / (2 * math.pi))
                lo, hi = lo + turn, hi + turn
                if a0 < hi and a1 > lo:
                    if (a0 + a1) / 2 < (lo + hi) / 2:
                        a1 = min(a1, lo)
                    else:
                        a0 = max(a0, hi)
            if a1 - a0 < 0.06:
                continue
            mid = (a0 + a1) / 2
            # The breach: ragged, widest under the eaves.
            hole = 0.95 * math.sqrt(max((middle - 10.6) / (MILL_EAVES - 10.6), 0.0)) + rng.uniform(-0.1, 0.1)
            if middle > 10.8 and _off(mid, breach) < hole:
                continue
            # Round the door the stones of the wall are cut to the arch, and its own stones lie over the cut.
            cut = None
            if doorway and _off(mid, front) < 0.9:
                spots = [(rr * math.cos(a), yy - SPRING) for a in (a0, a1) for yy in (y, top) for rr in (r,)]
                side = np.mean(spots, axis=0)
                if y < SPRING - 0.01:
                    side[1] = 0.0
                side /= np.linalg.norm(side)
                if max(float(np.dot(side, q)) for q in spots) < ARCH_CUT + 0.12:
                    continue
                cut = ((-side[0], -side[1], 0.0), -ARCH_CUT - side[1] * SPRING)
            tint = rng.uniform(0.9, 1.1) * (0.9 if rng.uniform() < 0.16 else 1.0) * (0.86 + 0.14 * min(middle / 5.0, 1.0))
            out = r + rng.uniform(-0.03, 0.05)
            wedge(m, a0 + 0.004, a1 - 0.004, r - 0.72, out, y + 0.008, top - 0.008, tint, rng, r - mill_radius(top),
                  1 if rng.uniform() < 0.2 else 0, cut)
        y = top
        course += 1
    # What is dark inside: a core behind the joints, and a floor under the breach.
    bf.drum(m, 0.0, 0.0, [(0.5, mill_radius(1.0) - 0.62), (5.0, mill_radius(5.0) - 0.62), (10.8, mill_radius(10.8) - 0.62)], HOLLOW, 16, 0.5)
    _door(m, rng, front)
    for a, wy in windows:
        r = mill_radius(wy)
        turned = _Turned(m, a - front)
        for (x, y0, sx, sy) in ((0.0, wy + 0.8, 1.7, 0.42), (0.0, wy - 1.06, 1.5, 0.3)):  # lintel and sill, set into the wall
            turned.slab(x, y0, mill_radius(y0 + sy) - 0.36, sx, sy, 0.8, rng.uniform(1.0, 1.2), rng)
    # Sockets in the breach: two joists of the floor that was there.
    for off in (-0.25, 0.22):
        a = breach + off
        beam(m, (1.2 * math.cos(a), 11.5, 1.2 * math.sin(a)), (3.9 * math.cos(a), 11.4 - abs(off), 3.9 * math.sin(a)), 0.14, DARKWOOD, 0.4)
    _cap(m, rng)
    _round_the_mill(p, rng, seed)


class _Turned:
    """Slabs of stone placed on a round wall: x along it, z out of it, all turned about the mill's axis."""

    def __init__(self, m, turn):
        self.m = m
        self.c, self.s = math.cos(turn), math.sin(turn)

    def at(self, x, y, z):
        return (x * self.c - z * self.s, y, x * self.s + z * self.c)

    def slab(self, x, y0, z, sx, sy, sz, tint, rng, roll=0.0):
        cr, sr = math.cos(roll), math.sin(roll)

        def ring(v):
            out = []
            for u, w in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                dx, dy = u * sx / 2, v * sy / 2
                out.append(self.at(x + dx * cr - dy * sr, y0 + sy / 2 + dx * sr + dy * cr, z + w * sz / 2))
            return out
        block(self.m, ring(-1), ring(1), tint, rng, 0, self.at(0.0, 0.0, 1.0))


def _door(m, rng, front):
    """An arched doorway of dressed stones that follow the round of the wall, and a door of boards that hangs by one
    hinge. Every stone stands on the one below it: the jambs on the plinth, the arch on the jambs."""
    def at(x, y, proud):
        return (x, y, math.sqrt((mill_radius(y) + proud) ** 2 - x * x))

    def stone(corners, proud, tint):
        """Four corners (x, y) as seen from the front, round the stone."""
        face = [at(x, y, proud) for x, y in corners]
        back = [(x, y, z - 0.95) for x, y, z in face]
        block(m, [back[0], back[1], face[1], face[0]], [back[3], back[2], face[2], face[3]], tint, rng, 0, (0.0, 0.0, 1.0))

    for side in (-1, 1):
        y = MILL_FOOT - 0.03
        for k, high in enumerate((0.72, 0.58, 0.53)):  # long and short in turn, bonded into the wall
            wide = ARCH_OUT + (0.24 if k % 2 == 0 else 0.02)
            stone([(side * ARCH_IN, y), (side * wide, y), (side * wide, y + high - 0.01), (side * ARCH_IN, y + high - 0.01)], 0.07,
                  rng.uniform(1.04, 1.14))
            y += high
        # The stone the arch springs from stands out a little.
        stone([(side * (ARCH_IN - 0.07), y), (side * (ARCH_OUT + 0.12), y), (side * (ARCH_OUT + 0.12), SPRING), (side * (ARCH_IN - 0.07), SPRING)], 0.12,
              1.16)
    count = 9
    for k in range(count):
        a0, a1 = math.pi * k / count + 0.005, math.pi * (k + 1) / count - 0.005
        key = k == count // 2
        lo, hi = ARCH_IN - (0.06 if key else 0.0), ARCH_OUT + (0.2 if key else 0.0)
        stone([(q * math.cos(a), SPRING + q * math.sin(a)) for q, a in ((lo, a0), (hi, a0), (hi, a1), (lo, a1))], 0.14 if key else 0.09,
              1.16 if key else rng.uniform(1.02, 1.14))
    r = mill_radius(1.5)
    # The dark behind it, and the boards.
    bf.box(m, 0.0, MILL_FOOT, r - 0.68, 2.4, SPRING + 1.15 - MILL_FOOT, 0.1, HOLLOW, 0.4)
    for k in range(5):
        x = -0.8 + k * 0.37
        lo, hi = MILL_FOOT + 0.06 + 0.05 * (k % 2), MILL_FOOT + (2.9 if k not in (0, 4) else 2.35) - rng.uniform(0.0, 0.25)
        if k == 3:
            hi -= 0.9
        hexa(m, [(x - 0.18, lo, r - 0.5), (x + 0.18, lo, r - 0.5), (x + 0.18, lo, r - 0.42), (x - 0.18, lo, r - 0.42)],
             [(x - 0.13, hi, r - 0.5), (x + 0.23, hi, r - 0.5), (x + 0.23, hi, r - 0.42), (x - 0.13, hi, r - 0.42)], WOOD, rng.uniform(0.3, 0.5))
    for y in (1.5, 2.7):
        bf.box(m, -0.12, y, r - 0.4, 1.6, 0.17, 0.07, DARKWOOD, 0.4)


def _cap(m, rng):
    """The cap: rows of shingles on a low cone, settled a little to one side."""
    sides = 18
    rows = ((MILL_EAVES - 0.35, 4.1), (MILL_EAVES + 0.8, 3.4), (MILL_EAVES + 2.05, 2.62), (MILL_EAVES + 3.3, 1.8), (MILL_EAVES + 4.5, 0.95),
            (MILL_TOP, 0.16))

    def at(a, r, y):
        t = (y - MILL_EAVES) / (MILL_TOP - MILL_EAVES)
        return (r * math.cos(a) + 0.28 * t, y - 0.05 * r * math.cos(a), r * math.sin(a) - 0.22 * t)

    bf.drum(m, 0.0, 0.0, [(MILL_EAVES - 0.25, 3.5), (MILL_EAVES + 0.05, 3.52), (MILL_TOP - 0.5, 0.25)], HOLLOW, 14, 0.45)
    for row, ((y0, r0), (y1, r1)) in enumerate(zip(rows, rows[1:])):
        shift = (row % 2) * math.pi / sides
        for k in range(sides):
            a0, a1 = 2 * math.pi * k / sides + shift, 2 * math.pi * (k + 1) / sides + shift
            bare = 0.5 if _off((a0 + a1) / 2, 2.4) < 0.75 and row < 4 else 0.05
            if rng.uniform() < bare:
                continue
            drop = rng.uniform(0.0, 0.16)
            lift = 0.12 + rng.uniform(0.0, 0.08)
            r0k = r0 + drop * 0.7
            lo = [at(a0 + 0.01, r0k, y0 - drop), at(a1 - 0.01, r0k, y0 - drop), at(a1 - 0.01, r0k + lift * 0.5, y0 - drop + lift),
                  at(a0 + 0.01, r0k + lift * 0.5, y0 - drop + lift)]
            hi = [at(a0 + 0.01, r1, y1), at(a1 - 0.01, r1, y1), at(a1 - 0.01, r1 + 0.04, y1 + 0.1), at(a0 + 0.01, r1 + 0.04, y1 + 0.1)]
            hexa(m, lo, hi, DARKWOOD, rng.uniform(0.3, 0.62))
    # Rafters show where the shingles are gone, and the shaft of the sails comes out over the door.
    for k in range(5):
        a = 1.75 + k * 0.32
        beam(m, at(a, 4.1, MILL_EAVES - 0.1), at(a, 0.4, MILL_TOP - 0.3), 0.09, CUT, 0.4)
    beam(m, (0.0, HUB[0] - 0.42, 0.5), (0.0, HUB[0] - 0.02, HUB[1] - 0.25), 0.34, DARKWOOD, 0.45, 8)
    bf.box(m, 0.0, HUB[0] - 0.95, 3.35, 1.7, 1.55, 0.9, DARKWOOD, 0.5)


def _disc(m, centre, normal, r, thick, tint, rng, sides=14):
    """A millstone: a thick disc with an eye, facing `normal`."""
    n = np.array(normal, float)
    n /= np.linalg.norm(n)
    u = np.cross(n, (0.0, 1.0, 0.0) if abs(n[1]) < 0.9 else (1.0, 0.0, 0.0))
    u /= np.linalg.norm(u)
    v = np.cross(n, u)
    c = np.array(centre, float)
    for k in range(sides):
        a0, a1 = 2 * math.pi * k / sides, 2 * math.pi * (k + 1) / sides
        rings = []
        for d in (-thick / 2, thick / 2):
            rings.append([tuple(c + n * d + (u * math.cos(a) + v * math.sin(a)) * q) for q, a in
                          ((r * 0.2, a0), (r, a0), (r, a1), (r * 0.2, a1))])
        block(m, rings[0], rings[1], tint * (1.0 + 0.1 * (k % 2)), rng)


def _round_the_mill(p, rng, seed):
    """Millstones, a piece of the yard's wall and the stones that fell out of the breach."""
    m = p.aerial
    _disc(m, (4.4, 1.45, 5.6), (0.62, 0.3, 0.8), 1.15, 0.34, 1.05, rng)
    hold(p, 4.5, 5.7, 1.5, 1.3, -0.05, 2.3)
    _disc(m, (-5.9, 0.22, 7.0), (0.05, 1.0, 0.03), 1.25, 0.36, 0.95, rng)
    hold(p, -5.9, 7.0, 1.9, 1.9, -0.05, 0.42)
    p.structure_pad(-10.6, -1.0, 0.9, 6.5)
    lb.wall_run(p, "z", -10.6, -7.0, 5.5, 0.9, [(2.2, 1.5), (1.8, 2.2), (2.0, 1.2), (1.6, 0.0), (2.4, 1.8), (1.9, 0.7)], glow_above=99.0)
    p.structure_pad(-6.0, -10.4, 5.0, 0.9)
    lb.wall_run(p, "x", -10.4, -10.5, -1.0, 0.9, [(2.0, 2.3), (2.4, 1.6), (1.5, 1.9), (2.0, 0.8)], glow_above=99.0)
    lb.rubble(p, 9.4, 7.0, 6, 3.0, 4.4, 0.7, 1.7, 1.0)


def sails(seed):
    """The four sails round their hub, which is the origin: they turn about z. Long frames of laths with what is left
    of their cloth; one has broken off half way."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    lb.sweep(m, [(0.0, 0.0, -0.5), (0.0, 0.0, 0.35)], [0.42, 0.36], 8, bf.THING, col_fn=lambda *_: bf.paint(DARKWOOD, 0.5), caps=(True, True))
    for arm in range(4):
        long = SAIL * (0.52 if arm == 2 else 1.0)
        c, s = math.cos(arm * math.pi / 2), math.sin(arm * math.pi / 2)

        def at(x, y, z=0.0):
            # The frame is twisted a little, as a sail is.
            z += x * (0.3 - 0.16 * y / SAIL)
            return (x * c - y * s, x * s + y * c, z)

        beam(m, at(0.0, 0.0), at(0.0, long), 0.22, DARKWOOD, 0.45, 4, 0.12)
        edge = 1.85
        first = 2.3
        last = long - (0.9 if arm == 2 else 0.25)
        beam(m, at(edge, first), at(edge, last - rng.uniform(0.0, 0.8)), 0.055, WOOD, 0.5)
        beam(m, at(edge * 0.5, first), at(edge * 0.5, last), 0.045, WOOD, 0.45)
        beam(m, at(-0.55, first), at(-0.55, last - 0.5), 0.05, WOOD, 0.5)
        bays = int((last - first) / 0.9)
        for k in range(bays + 1):
            y = first + (last - first) * k / bays
            if rng.uniform() < 0.12:
                continue
            end = edge + 0.08 if rng.uniform() > 0.2 else edge * 0.55
            beam(m, at(-0.6, y + rng.uniform(-0.05, 0.05)), at(end, y + rng.uniform(-0.06, 0.06)), 0.05, WOOD, rng.uniform(0.35, 0.6))
        # Cloth over the bays near the hub and here and there beyond, torn at its free edge.
        for k in range(bays):
            kept = rng.uniform() < (0.85 if k < bays * 0.45 else 0.4)
            if not kept:
                continue
            y0, y1 = first + (last - first) * k / bays, first + (last - first) * (k + 1) / bays
            w0, w1 = edge * rng.uniform(0.55, 1.02), edge * rng.uniform(0.55, 1.02)
            shade = rng.uniform(0.35, 0.6)
            bf.sheet(m, at(0.06, y0, 0.07), at(w0, y0, 0.07), at((w0 + w1) * rng.uniform(0.36, 0.48), (y0 + y1) / 2, 0.11), at(0.06, (y0 + y1) / 2, 0.13),
                     LINEN, shade)
            bf.sheet(m, at(0.06, (y0 + y1) / 2, 0.13), at((w0 + w1) * 0.42, (y0 + y1) / 2, 0.11), at(w1, y1, 0.07), at(0.06, y1, 0.07), LINEN, shade - 0.04)
    return m


def export_sails(materials, folder):
    lb._clear_scene()
    m = sails(4109)
    path = os.path.join(folder, "mill_sails.glb")
    lb.export_objects(path, [lb.mesh_object("mill_sails", m, materials)])
    print("[mill] sails: %d triangles -> %s" % (m.tris(), path))


# ---------------------------------------------------------------------------------------------------------
# What the ancients left, seen from everywhere
# ---------------------------------------------------------------------------------------------------------

def tower(p, seed):
    """A tower of the ancients, broken off: two storeys stand whole, the third is corners and a leaning wall, and its
    head lies at the foot."""
    rng = np.random.RandomState(seed)
    scene_blocks.LIGHTER = 1.3
    p.structure_pad(0.0, 0.0, 6.4, 6.4)
    p.solid_box(0.0, 0.0, 11.4, 11.4, -0.05, 0.45, STONE, bevel=0.12)
    p.solid_box(0.0, 0.0, 9.6, 9.6, 0.45, 0.9, STONE, bevel=0.12)
    lb.ribbed_box(p, 0.0, 0.0, 8.0, 8.0, 0.9, 8.4, ribs=3)
    lb.ribbed_box(p, 0.0, 0.0, 6.5, 6.5, 8.4, 15.4, ribs=3)
    # The third storey, course by course: every corner broken at a height of its own.
    half = 2.72
    for sx, sz, top in ((-1, 1, 25.5), (1, 1, 20.2), (-1, -1, 23.0), (1, -1, 17.4)):
        y = 15.4
        size = 1.75
        while y < top - 0.3:
            high = min(rng.uniform(1.3, 2.1), top - y)
            x, z = sx * (half - 0.05 * (y - 15.4) * 0.5), sz * (half - 0.05 * (y - 15.4) * 0.5)
            turn = rng.uniform(-0.04, 0.04)
            last = y + high > top - 0.31
            low = scene_blocks._ring(x, z, y, size / 2, size / 2, turn, 0.16)
            up = scene_blocks._ring(x, z, y + high - 0.03, size / 2 * 0.98, size / 2 * 0.98, turn, 0.16,
                                    (rng.uniform(-0.7, 0.7), rng.uniform(-0.5, 0.5)) if last else (0.0, 0.0))
            _aerial_storey(p, low, up, rng, rng.uniform(0.85, 1.05), 1)
            y += high
    for (x0, z0), (x1, z1), heights in (((-1.8, half), (1.8, half), (21.2, 19.0, 17.6)), ((-half, -1.8), (-half, 1.8), (20.0, 22.3, 23.2)),
                                        ((-1.8, -half), (1.8, -half), (19.4, 17.2, 16.4))):
        for k, top in enumerate(heights):
            t0, t1 = k / 3.0, (k + 1) / 3.0
            ax, az, bx, bz = (x0 + (x1 - x0) * t0, z0 + (z1 - z0) * t0, x0 + (x1 - x0) * t1, z0 + (z1 - z0) * t1)
            wide = (0.0, 0.42) if z0 == z1 else (0.42, 0.0)
            low = [(ax - wide[0], 15.4, az - wide[1]), (bx + wide[0] * (z0 != z1) * -1 + 0.0, 15.4, bz - wide[1]), (bx + wide[0], 15.4, bz + wide[1]),
                   (ax + wide[0], 15.4, az + wide[1])] if z0 == z1 else \
                  [(ax - wide[0], 15.4, az), (ax + wide[0], 15.4, az), (bx + wide[0], 15.4, bz), (bx - wide[0], 15.4, bz)]
            slope = rng.uniform(-0.5, 0.5)
            up = [(x, top + (slope if n in (1, 2) else -slope), z) for n, (x, _, z) in enumerate(low)]
            lb.add_solid(p.aerial, lb.prism([low, up], 1.1), STONE, rng, 0.78 * scene_blocks.LIGHTER * 0.8)
    # Its head, where it fell, and the way up to the plinth.
    p.structure_pad(8.6, 9.0, 4.4, 2.6)
    scene_blocks.fallen(p, 8.2, 9.2, 0.35, [3.4, 2.6], 3.0, seed + 11)
    lb.rubble(p, -9.5, 7.5, 5, 3.2, 4.0, 0.8, 1.9, 1.3)
    lb.rubble(p, 10.0, -6.0, 4, 2.5, 4.0, 0.8, 1.7, 1.2)


def _aerial_storey(p, low, high, rng, tint, chips=0):
    faces = lb.prism([low, high], 1.1)
    if chips:
        faces = lb.chip(faces, rng, 0.26, chips)
    lb.add_solid(p.aerial, faces, STONE, rng, tint * scene_blocks.LIGHTER * 0.8)


def gateway(p, seed):
    """A gate of the ancients with no wall on either side of it: two great posts, and of the stone across them only
    the stump that is still held."""
    rng = np.random.RandomState(seed)
    scene_blocks.LIGHTER = 1.3
    for x, height, lean, slant in ((-7.6, 21.0, 0.9, (0.3, 0.2)), (7.6, 15.5, -0.5, (1.5, -0.6))):
        p.structure_pad(x, 0.0, 4.0, 4.0)
        p.solid_box(x, 0.0, 7.2, 7.4, -0.05, 0.5, STONE, bevel=0.14)
        scene_blocks.stele(p, x, 0.0, 4.9, 5.2, height, (lean, 0.0), 0.0, 0.78, seed + int(x > 0), slant=slant, band=False)
        # Two pale courses round each: they catch the light from far off.
        for t in (0.34, 0.66):
            if x > 0 and t > 0.5:
                continue
            k = 1.0 - 0.22 * t + 0.07
            y = 0.45 + (height - 0.45) * t
            rings = [scene_blocks._ring(x + lean * t, 0.0, y + d, 2.45 * k, 2.6 * k, 0.0, 0.4) for d in (-0.45, 0.45)]
            _aerial_storey(p, rings[0], rings[1], rng, 1.35)
    # The stump of the lintel: three stones, each a little lower than the last.
    for k, (x0, x1, drop) in enumerate(((-9.6, -5.4, 0.0), (-5.35, -2.9, 0.12), (-2.85, -0.9, 0.4))):
        y = 20.6 - drop
        ring = lambda dx, tall: [(dx, y + tall * b, 1.9 * a) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        end = 1.0 if k < 2 else 0.66
        faces = lb.prism([ring(x0, 1.15), [(x1 - (0.5 if b > 0 and k == 2 else 0.0), y + 1.15 * b * end, 1.9 * a * end) for a, b in
                                            ((-1, -1), (1, -1), (1, 1), (-1, 1))]], 1.05)
        lb.add_solid(p.aerial, lb.chip(faces, rng, 0.35, 1), STONE, rng, scene_blocks.LIGHTER * 0.8 * (1.0 - 0.06 * k))
    # The rest of it lies where it came down.
    p.structure_pad(1.8, 5.4, 5.0, 2.6)
    scene_blocks.fallen(p, 2.0, 5.6, -0.22, [4.2, 3.0], 2.7, seed + 7)
    p.structure_pad(0.0, 0.0, 2.6, 3.0)
    p.solid_box(0.0, 0.0, 5.0, 6.0, -0.05, 0.22, STONE, bevel=0.06, worn=True)
    lb.rubble(p, 2.5, -8.0, 5, 8.0, 2.6, 0.8, 1.8, 1.1)


def ancients(p, seed):
    """The ancients' stones: a ring of them round a middle one on two steps."""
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
    p.solid_box(0.0, 0.0, 7.4, 7.4, -0.05, 0.45, STONE, bevel=0.14)
    p.solid_box(0.0, 0.0, 5.2, 5.2, 0.45, 0.9, STONE, bevel=0.14)
    scene_blocks.stele(p, 0.4, -0.3, 2.6, 2.6, 6.2, (0.3, 0.15), 0.4, 0.82, seed + 9, band=False)
    lb.seam_sq(p.aerial, 0.45, -0.25, 1.4, 5.2, 1.34, 1.22, 0, 0.4, 0.1, 1.4, 3.6, push=0.05)
    lb.rubble(p, -15.0, -8.0, 4, 3.0, 4.0, rmin=0.8, rmax=1.7, hmax=1.1)
    lb.rubble(p, 14.0, 12.0, 3, 4.0, 3.0, rmin=0.7, rmax=1.5, hmax=0.9)


# ---------------------------------------------------------------------------------------------------------
# The smaller ruins
# ---------------------------------------------------------------------------------------------------------

def colonnade(seed):
    """Two rows of square columns before a hall that is gone; two of them still carry the stone across."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        p.structure_pad(0.0, 0.0, 7.4, 5.0)
        p.solid_box(0.0, 0.0, 14.6, 9.0, -0.05, 0.35, STONE, bevel=0.08, worn=True)
        heights = ((5.2, 5.2, 2.2, 4.0), (1.4, 3.3, 0.0, 5.0))
        for row, z in enumerate((-3.0, 3.0)):
            for k, h in enumerate(heights[row]):
                x = -5.4 + k * 3.6
                if h == 0.0:
                    scene_blocks.fallen(p, x + 0.6, z - 0.4, 0.5, [1.9, 1.3], 0.95, seed + 3)
                    continue
                p.solid_box(x, z, 1.35, 1.35, 0.35, 0.8, STONE, bevel=0.06)
                scene_blocks.stele(p, x, z, 1.0, 1.0, 0.75 + h, (0.0, 0.0), 0.0, 0.94, seed + 10 * row + k,
                                   slant=(0.0, 0.0) if row == 0 and k < 2 else None, band=False)
        y = 0.75 + 5.2
        lb.box_part(p.aerial, [-3.5, y + 0.36, -3.0, 5.4, 0.78, 1.25], STONE, 0.08, rng, 1.1)
        lb.rubble(p, 2.0, 0.0, 3, 4.0, 1.6, 0.5, 1.2, 0.8)
        return np.zeros_like(f.X)
    return build


def mark(p, seed, height):
    """One standing stone."""
    scene_blocks.LIGHTER = 1.3
    scene_blocks.stele(p, 0.0, 0.0, 1.0, 0.62, height, (0.18, -0.1), 0.3 * (seed % 5), 0.74, seed, band=height > 2.5)


def catalogue(piece, shape):
    """`piece(id, size, tags, fn, *args)` adds one whose function takes the props alone, `shape(id, size, tags, build)` one
    that takes the field too; both lie flat."""
    piece("mill_3x3", (3, 3), ["bf_mill"], mill, 4101)
    piece("ancients_5x5", (5, 5), ["bf_ancients"], ancients, 4102)
    piece("tower_3x3", (3, 3), ["bf_tower"], tower, 4103)
    piece("gateway_3x3", (3, 3), ["bf_gateway"], gateway, 4104)
    piece("mark_1x1_a", (1, 1), ["bf_mark"], mark, 4111, 2.1)
    piece("mark_1x1_b", (1, 1), ["bf_mark"], mark, 4112, 3.2)

    sb = scene_blocks
    for pid, build in (("stones_three_1x1", sb.stones_three(4201)), ("stone_broad_1x1", sb.stone_broad(4202)),
                       ("column_fallen_1x1", sb.column_fallen(4203)), ("gate_posts_1x1", sb.gate_posts(4204)),
                       ("wall_window_1x1", sb.wall_window(4205)), ("paving_torn_1x1", sb.paving_torn(4206)),
                       ("broken_stair_1x1", sb.broken_stair(4207)), ("plinth_1x1", lb.make_tower_base(4208, 0.3, -0.2, 6.0, 0, 3)),
                       ("needle_1x1", lb.make_obelisk(4209, -0.3, -0.6)), ("needle_fallen_1x1", lb.make_obelisk(4210, 0.2, -2.4, fallen=True)),
                       ("walls_1x1_a", lb.make_walls(4211, [("x", -2.4, -3.2, 3.2, 0.9, 4), ("z", -2.8, -2.2, 3.0, 0.9, 3)])),
                       ("walls_1x1_b", lb.make_walls(4212, [("z", 2.4, -3.2, 3.2, 0.9, 4), ("x", 2.6, -3.0, 2.0, 0.9, 3)]))):
        shape(pid, (1, 1), ["bf_scene"], build)
    for pid, size, build in (("court_2x2", 2, lb.make_court(4301)), ("footing_2x2", 2, lb.make_tower_base(4302, -1.0, 1.0, 7.5, 0, 7)),
                             ("keep_2x2", 2, lb.make_ruined_tower(4303, -0.8, 0.6, 3, 1.3, 7, 3, 9)), ("colonnade_2x2", 2, colonnade(4304)),
                             ("halls_3x3", 3, lb.make_ruins_3x3(4305))):
        shape(pid, (size, size), ["bf_hall"], build)
