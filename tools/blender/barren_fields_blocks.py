"""Builds the pieces, the scatter models, the far scenery and the settlers' store of the Barren Fields: the
Commission's first settlement, sown three times on burnt land, where what came up was not sown.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/barren_fields_blocks.py

It takes the options of level_blocks.py, and it is level_blocks.py that validates and exports: this file only brings
its own catalogue. The contract is docs/level-blocks.md.

Everything the settlers made is one material, `bf_thing` (mods/core/barren_fields_thing.gdshader colours it from a
palette, so a whole farmstead costs one draw call): the vertex colour is the place in the palette (red), the shade
(green) and how far it swings in the wind (blue), so a face of it is never tinted. The one old ring of the ancients
and the field stones keep the materials of the other planets.

The pieces lie flat: the land, its furrows and ditches are the planet's generator's
(mods/core/barren_fields_plan.gd), which turns a piece's front (+z) where it wants it.
"""

import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dead_trees as dead  # noqa: E402
import level_blocks as lb  # noqa: E402
import root_blocks  # noqa: E402
import tree_kit as tk  # noqa: E402

DEFAULT_OUT = "mods/core/level/barren_fields"
STORE_OUT = "mods/core/models/barren_fields"

THING = "bf_thing"
# The places of the palette in barren_fields_thing.gdshader.
WOOD, DARKWOOD, CUT, RUST, ZINC, DAUB, RED, LINEN, IRON, CLAY, STRAW, HOLLOW, BARK, EARTH, BRICK, BLUE = range(16)

lb.MATERIALS[THING] = ((0.3, 0.26, 0.22), 0.0, True)
lb.MATERIALS.update(tk.MATERIALS)  # the burnt trees
_weather = lb.weather


def paint(colour, shade=0.5, sway=0.0):
    return ((colour + 0.5) / 16.0, shade, sway)


def thing_weather(m, ground, seed, moss=0.5):
    """The ancients' stone and the field stones are weathered as everywhere; a settler's thing only grows darker and
    dirtier at its foot, in the shade of its colour, which leaves its place in the palette alone."""
    if m.empty():
        return
    own = [c for c in m.col]
    _weather(m, ground, seed, 0.15)
    used = set()
    for face, mat in zip(m.f, m.mat):
        if mat == THING:
            used.update(face)
    xs = np.array([v[0] for v in m.v])
    zs = np.array([v[2] for v in m.v])
    ys = np.array([v[1] for v in m.v])
    broad = lb.value_noise(seed + 5, xs + ys * 0.6, zs - ys * 0.4, 1.9)
    for i in used:
        x, y, z = m.v[i]
        r, g, b = own[i]
        near = math.exp(-max(y - ground(x, z), 0.0) / 0.55)
        g = g * (1.0 - 0.3 * near) + 0.09 * float(broad[i])
        m.col[i] = (r, min(max(g, 0.02), 1.0), b)


def near(fn):
    """What `fn` adds is small: the game draws it only near the camera (the piece's `_near_decor` mesh)."""
    def marked(m, *args, **kwargs):
        start = len(m.f)
        fn(m, *args, **kwargs)
        if not hasattr(m, "near"):
            m.near = set()
        m.near.update(range(start, len(m.f)))
    marked.__doc__ = fn.__doc__
    return marked


# ---------------------------------------------------------------------------------------------------------
# Primitives of the settlers' things
# ---------------------------------------------------------------------------------------------------------

def hexa(m, lo, hi, colour, shade=0.5, sway=0.0, bottom=True):
    """A solid between two rings of four corners."""
    c = paint(colour, shade, sway)
    top = paint(colour, min(shade + 0.07, 1.0), sway)
    a = [m.vert(p, c) for p in lo]
    b = [m.vert(p, c) for p in hi]
    centre = [sum(p[i] for p in lo + hi) / 8.0 for i in range(3)]
    for k in range(4):
        m.quad(a[k], b[k], b[(k + 1) % 4], a[(k + 1) % 4], THING, 1.0, centre)
    t = [m.vert(p, top) for p in hi]
    m.quad(t[0], t[1], t[2], t[3], THING, 1.0, centre)
    if bottom:
        m.quad(a[0], a[1], a[2], a[3], THING, 1.0, centre)


def box(m, cx, y0, cz, sx, sy, sz, colour, shade=0.5, yaw=0.0, bottom=True):
    """A box from y0 to y0 + sy, turned by `yaw` about its middle."""
    ca, sa = math.cos(yaw), math.sin(yaw)

    def ring(y):
        return [(cx + u * sx / 2 * ca + v * sz / 2 * sa, y, cz - u * sx / 2 * sa + v * sz / 2 * ca)
                for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1))]

    hexa(m, ring(y0), ring(y0 + sy), colour, shade, 0.0, bottom)


def solid(p, cx, cz, sx, sz, y0, y1, colour, shade=0.5, collide=True):
    """A box that shots and feet meet: its collision box and its mesh, the same."""
    b = [round(v, 3) for v in (cx, (y0 + y1) / 2, cz, sx, y1 - y0, sz)]
    if collide:
        p.boxes.append(b)
    box(p.solid if collide else p.aerial, b[0], y0, b[2], b[3], y1 - y0, b[5], colour, shade)


def beam(m, a, b, r, colour, shade=0.5, sides=4, r2=None, sway=0.0):
    """A straight stick, pole or wire from a to b."""
    c = paint(colour, shade, sway)
    lb.sweep(m, [a, b], [r, r if r2 is None else r2], sides, THING, col_fn=lambda *_: c, rot=math.pi / 4)


def bent(m, pts, radii, colour, shade=0.5, sides=5):
    c = paint(colour, shade)
    lb.sweep(m, pts, radii, sides, THING, col_fn=lambda *_: c)


def sheet(m, a, b, c, d, colour, shade=0.5, sway=(0.0, 0.0, 0.0, 0.0)):
    """A thin skin over four corners (seen from both sides)."""
    ids = [m.vert(p, paint(colour, shade, s)) for p, s in zip((a, b, c, d), sway)]
    m.quad(*ids, THING, 1.0)


def tri(m, a, b, c, colour, shade=0.5):
    ids = [m.vert(p, paint(colour, shade)) for p in (a, b, c)]
    m.tri(*ids, THING, 1.0)


def drum(m, cx, cz, rings, colour, sides=8, shade=0.5, rot=0.0, cap=True, tones=None):
    """A turned thing: rings of (height, radius) from the foot up."""
    ids = []
    for k, (y, r) in enumerate(rings):
        s = shade if tones is None else tones[k % len(tones)]
        ids.append([m.vert((cx + r * math.cos(rot + i * 2 * math.pi / sides), y, cz + r * math.sin(rot + i * 2 * math.pi / sides)),
                           paint(colour, s)) for i in range(sides)])
    for (low, high), (ya, yb) in zip(zip(ids, ids[1:]), zip(rings, rings[1:])):
        centre = (cx, (ya[0] + yb[0]) / 2, cz)
        for i in range(sides):
            m.quad(low[i], high[i], high[(i + 1) % sides], low[(i + 1) % sides], THING, 1.0, centre)
    if cap:
        top = m.vert((cx, rings[-1][0], cz), paint(colour, shade * 0.85))
        for i in range(sides):
            m.tri(ids[-1][i], ids[-1][(i + 1) % sides], top, THING, 1.0, (cx, rings[-1][0] - 1.0, cz))


def lamp(m, x, y, z, s=1.0):
    """A lamp that still burns: an iron cage round a warm glass."""
    lb.frustum(m, x, z, y, y + 0.16 * s, 0.07 * s, 0.12 * s, 6, "native_glow", bottom=True)
    lb.frustum(m, x, z, y + 0.14 * s, y + 0.34 * s, 0.11 * s, 0.09 * s, 6, "native_glow", bottom=True)
    drum(m, x, z, [(y - 0.05 * s, 0.1 * s), (y, 0.1 * s)], IRON, 6)
    drum(m, x, z, [(y + 0.34 * s, 0.15 * s), (y + 0.45 * s, 0.03 * s)], IRON, 6)


def cloth(m, x0, y0, z0, x1, y1, z1, drop, colour=RED, shade=0.55, sway=0.5):
    """A piece of cloth hanging from the line (x0, y0, z0)-(x1, y1, z1), `drop` down, stirring at its hem."""
    for k in range(4):
        a, b = k / 4.0, (k + 1) / 4.0

        def at(t, low):
            ragged = 0.85 + 0.15 * math.cos(t * 17.0 + x0 * 3.0)
            return (x0 + (x1 - x0) * t, y0 + (y1 - y0) * t - (drop * ragged if low else 0.0), z0 + (z1 - z0) * t)

        sheet(m, at(a, False), at(b, False), at(b, True), at(a, True), colour, shade + 0.05 * (k % 2), (0.0, 0.0, sway, sway))


# ---------------------------------------------------------------------------------------------------------
# The small things of a household (near the camera only)
# ---------------------------------------------------------------------------------------------------------

@near
def bowl(m, x, z, y, r=0.16, colour=CLAY, shade=0.55):
    drum(m, x, z, [(y, r * 0.55), (y + r * 0.55, r), (y + r * 0.56, r * 0.8), (y + r * 0.2, r * 0.4)], colour, 7, shade)


@near
def jug(m, x, z, y, s=1.0, colour=CLAY):
    drum(m, x, z, [(y, 0.11 * s), (y + 0.15 * s, 0.19 * s), (y + 0.3 * s, 0.16 * s), (y + 0.4 * s, 0.07 * s),
                   (y + 0.5 * s, 0.09 * s)], colour, 8, 0.5)
    bent(m, [(x + 0.08 * s, y + 0.45 * s, z), (x + 0.22 * s, y + 0.38 * s, z), (x + 0.15 * s, y + 0.24 * s, z)],
         [0.025 * s] * 3, colour, 0.45, 3)


@near
def spoon(m, x, z, y, yaw):
    dx, dz = math.cos(yaw), math.sin(yaw)
    beam(m, (x, y + 0.012, z), (x + 0.2 * dx, y + 0.012, z + 0.2 * dz), 0.012, CUT, 0.6)
    drum(m, x + 0.23 * dx, z + 0.23 * dz, [(y, 0.035), (y + 0.02, 0.045)], CUT, 6, 0.6)


@near
def sack(m, x, z, y, s=1.0, shade=0.5):
    drum(m, x, z, [(y, 0.24 * s), (y + 0.16 * s, 0.34 * s), (y + 0.45 * s, 0.26 * s), (y + 0.56 * s, 0.09 * s),
                   (y + 0.66 * s, 0.14 * s)], LINEN, 7, shade * 0.7)


@near
def bucket(m, x, z, y, s=1.0):
    drum(m, x, z, [(y, 0.13 * s), (y + 0.3 * s, 0.17 * s)], ZINC, 8, 0.45, cap=False)
    drum(m, x, z, [(y + 0.02, 0.12 * s), (y + 0.05, 0.12 * s)], HOLLOW, 8)
    bent(m, [(x - 0.17 * s, y + 0.3 * s, z), (x, y + 0.45 * s, z), (x + 0.17 * s, y + 0.3 * s, z)], [0.012] * 3, IRON, 0.4, 3)


def barrel(m, x, z, y, s=1.0):
    drum(m, x, z, [(y, 0.3 * s), (y + 0.28 * s, 0.38 * s), (y + 0.6 * s, 0.38 * s), (y + 0.9 * s, 0.3 * s)], WOOD, 9, 0.45)
    for h in (0.12, 0.76):
        drum(m, x, z, [(y + h * s, 0.355 * s), (y + (h + 0.06) * s, 0.362 * s)], IRON, 9, 0.4, cap=False)


def stool(m, x, z, y=0.0, yaw=0.0, fallen=False):
    if fallen:
        box(m, x, y + 0.14, z, 0.06, 0.36, 0.36, WOOD, 0.55, yaw)
        for dz in (-0.12, 0.12):
            beam(m, (x, y + 0.2, z + dz), (x + 0.42, y + 0.06, z + dz), 0.025, DARKWOOD)
        return
    box(m, x, y + 0.42, z, 0.36, 0.06, 0.36, WOOD, 0.55, yaw)
    for dx, dz in ((-1, -1), (-1, 1), (1, -1), (1, 1)):
        beam(m, (x + dx * 0.15, y + 0.42, z + dz * 0.15), (x + dx * 0.18, y, z + dz * 0.18), 0.025, DARKWOOD)


def table(p, x, z, length, width=1.1, y=0.0, runner=True, seed=1, along_z=False):
    """A table laid for a meal that was never eaten: trestles, a board, a red cloth down it, bowls and spoons."""
    rng = np.random.RandomState(seed)

    def at(u, v):
        return (x + v, z + u) if along_z else (x + u, z + v)

    sx, sz = (width, length) if along_z else (length, width)
    solid(p, x, z, sx, sz, y + 0.72, y + 0.84, WOOD, 0.55)
    for u in (-length / 2 + 0.35, length / 2 - 0.35):
        for v in (-width / 2 + 0.18, width / 2 - 0.18):
            ax, az = at(u, v)
            beam(p.decor, (ax, y + 0.72, az), (at(u, v * 1.25)[0], y, at(u, v * 1.25)[1]), 0.05, DARKWOOD)
        beam(p.decor, (at(u, -width / 2 + 0.18)[0], y + 0.3, at(u, -width / 2 + 0.18)[1]),
             (at(u, width / 2 - 0.18)[0], y + 0.3, at(u, width / 2 - 0.18)[1]), 0.035, DARKWOOD)
    m = p.decor
    top = y + 0.845
    if runner:
        half = width * 0.24
        over = length / 2 + 0.02
        sheet(m, _p(at(-over, -half), top), _p(at(over, -half), top), _p(at(over, half), top), _p(at(-over, half), top), RED, 0.5)
        for end in (-over, over):
            cloth(m, at(end, -half)[0], top, at(end, -half)[1], at(end, half)[0], top, at(end, half)[1], 0.34, RED, 0.45, 0.25)
    places = max(int(length / 0.9), 2)
    for k in range(places):
        u = -length / 2 + (k + 0.5) * length / places
        for side in (-1, 1):
            bx, bz = at(u + rng.uniform(-0.08, 0.08), side * width * 0.32)
            bowl(m, bx, bz, top, 0.13, CLAY if rng.uniform() < 0.7 else LINEN, 0.6)
            sx_, sz_ = at(u + 0.2, side * width * 0.3)
            spoon(m, sx_, sz_, top, rng.uniform(0, 6.28))
    jug(m, *at(rng.uniform(-0.3, 0.3), 0.0), top)
    bowl(m, *at(length * 0.28, 0.02), top, 0.24, WOOD, 0.6)


def _p(xz, y):
    return (xz[0], y, xz[1])


def bench(p, x, z, length, along_z=False, y=0.0):
    sx, sz = (0.36, length) if along_z else (length, 0.36)
    box(p.decor, x, y + 0.42, z, sx, 0.08, sz, WOOD, 0.5)
    for k in (-1, 1):
        dx, dz = (0.0, k * (length / 2 - 0.3)) if along_z else (k * (length / 2 - 0.3), 0.0)
        box(p.decor, x + dx, y, z + dz, 0.3 if along_z else 0.12, 0.42, 0.12 if along_z else 0.3, DARKWOOD, 0.45)


def tool(m, x, z, kind, lean=(0.0, -0.35), y=0.0, yaw=0.0):
    """A tool left standing: its head in the soil or on the ground, its handle leaning by `lean` metres."""
    top = (x + lean[0], y + 1.55, z + lean[1])
    foot = (x, y + 0.22, z)
    beam(m, foot, top, 0.028, CUT, 0.45, 5)
    ca, sa = math.cos(yaw), math.sin(yaw)

    def at(u, v, h):
        return (x + u * ca + v * sa, y + h, z - u * sa + v * ca)

    if kind == "spade":
        hexa(m, [at(-0.14, -0.015, -0.02), at(0.14, -0.015, -0.02), at(0.14, 0.015, -0.02), at(-0.14, 0.015, -0.02)],
             [at(-0.11, -0.02, 0.28), at(0.11, -0.02, 0.28), at(0.11, 0.02, 0.28), at(-0.11, 0.02, 0.28)], IRON, 0.55)
        beam(m, (top[0] - 0.12, top[1], top[2]), (top[0] + 0.12, top[1], top[2]), 0.03, CUT, 0.45)
    elif kind == "rake":
        beam(m, at(-0.32, 0.0, 0.2), at(0.32, 0.0, 0.2), 0.04, DARKWOOD)
        for k in range(7):
            u = -0.3 + k * 0.1
            beam(m, at(u, 0.0, 0.2), at(u, 0.02, 0.02), 0.014, IRON, 0.5)
    elif kind == "hoe":
        hexa(m, [at(-0.12, 0.0, 0.02), at(0.12, 0.0, 0.02), at(0.12, 0.2, 0.0), at(-0.12, 0.2, 0.0)],
             [at(-0.1, -0.02, 0.2), at(0.1, -0.02, 0.2), at(0.1, 0.02, 0.22), at(-0.1, 0.02, 0.22)], IRON, 0.5)
    else:  # fork
        beam(m, at(-0.14, 0.0, 0.26), at(0.14, 0.0, 0.26), 0.025, IRON)
        for u in (-0.13, 0.0, 0.13):
            bent(m, [at(u, 0.0, 0.26), at(u, 0.03, 0.1), at(u, 0.07, -0.04)], [0.018, 0.015, 0.008], IRON, 0.55, 4)


def wheel(m, x, y, z, r, axis="x", spokes=10, tilt=0.0, broken=False):
    """A wooden cart wheel with an iron tyre, standing across `axis`."""
    pts = []
    for k in range(17):
        a = 2 * math.pi * k / 16
        u, v = r * math.cos(a), r * math.sin(a)
        pts.append((x + tilt * v, y + v, z + u) if axis == "x" else (x + u, y + v, z + tilt * v))
    n = 16 if not broken else 12
    for a, b in zip(pts[:n], pts[1:n + 1]):
        beam(m, a, b, 0.065, DARKWOOD, 0.45)
    for k in range(spokes):
        a = 2 * math.pi * k / spokes
        u, v = r * math.cos(a), r * math.sin(a)
        end = (x + tilt * v, y + v, z + u) if axis == "x" else (x + u, y + v, z + tilt * v)
        if not broken or k % 4 != 1:
            beam(m, (x, y, z), end, 0.035, WOOD, 0.45)
    hub = 0.16
    beam(m, (x - hub, y, z) if axis == "x" else (x, y, z - hub), (x + hub, y, z) if axis == "x" else (x, y, z + hub), 0.11,
         IRON, 0.4, 8)


def cart(p, x, z, yaw=0.0, tipped=0.0, loaded=True, seed=3):
    """A settlers' cart: a plank bed on two wheels, its shafts on the ground."""
    ca, sa = math.cos(yaw), math.sin(yaw)

    def at(u, v, y):
        return (x + u * ca + v * sa, y + tipped * v, z - u * sa + v * ca)

    m = p.aerial
    hexa(m, [at(-1.3, -0.7, 0.62), at(1.0, -0.7, 0.72), at(1.0, 0.7, 0.72), at(-1.3, 0.7, 0.62)],
         [at(-1.3, -0.7, 0.72), at(1.0, -0.7, 0.82), at(1.0, 0.7, 0.82), at(-1.3, 0.7, 0.72)], WOOD, 0.5)
    for v in (-0.7, 0.7):
        for y, s in ((0.95, 0.5), (1.14, 0.42)):
            beam(m, at(-1.3, v, y - 0.05), at(1.0, v, y), 0.055, WOOD, s)
        for u in (-1.25, -0.2, 0.95):
            beam(m, at(u, v, 0.65), at(u, v * 1.05, 1.2), 0.045, DARKWOOD)
    for v in (-0.35, 0.35):
        beam(m, at(0.9, v, 0.7), at(2.9, v * 0.8, 0.08), 0.06, DARKWOOD)
    wx, _, wz = at(-0.35, -0.86, 0.0)
    wheel(m, wx, 0.62, wz, 0.62, "z" if abs(ca) > 0.7 else "x")
    wx, _, wz = at(-0.35, 0.86, 0.0)
    wheel(m, wx, 0.62, wz, 0.62, "z" if abs(ca) > 0.7 else "x", broken=tipped != 0.0)
    if loaded:
        rng = np.random.RandomState(seed)
        for k in range(4):
            sx_, _, sz_ = at(-0.85 + 0.5 * k, rng.uniform(-0.25, 0.25), 0.0)
            sack(p.decor, sx_, sz_, 0.76, rng.uniform(0.8, 1.05), rng.uniform(0.4, 0.62))
    b = [round(x, 3), 0.55, round(z, 3), 2.4 if abs(ca) > 0.7 else 1.7, 1.1, 1.7 if abs(ca) > 0.7 else 2.4]
    p.boxes.append(b)
    box(p.solid, b[0], 0.0, b[2], b[3] * 0.62, 0.1, b[5] * 0.62, DARKWOOD, 0.3)
    box(p.solid, b[0], 1.02, b[2], 0.12, 0.08, 0.12, DARKWOOD, 0.3)


# ---------------------------------------------------------------------------------------------------------
# Houses
# ---------------------------------------------------------------------------------------------------------

def on_grid(c, thick):
    """The middle line of a wall `thick` wide, moved from `c` as little as it takes to lie over the middles of a row of
    cells of the enemies' height grid (0.5 m, middles at 0.25 + 0.5 k from the piece's origin). A thinner wall that
    lies between two rows is not on the grid, and walkers go through it. Of two rows as near, the outer one."""
    mid = math.copysign((math.floor(abs(c) / 0.5) + 0.5) * 0.5, c)
    reach = thick / 2 - 0.03
    return mid + min(max(c - mid, -reach), reach)


def wall(p, x0, z0, x1, z1, height, colour, shade=0.5, gaps=(), thick=0.24, top=None):
    """A wall along x or z from (x0, z0) to (x1, z1); `gaps` are (from, to, sill, head) along it in metres: a door
    (sill 0) or a window."""
    along_x = abs(z1 - z0) < 1e-6
    a0, a1 = (min(x0, x1), max(x0, x1)) if along_x else (min(z0, z1), max(z0, z1))
    c = on_grid(z0 if along_x else x0, thick)

    def part(u0, u1, y0, y1):
        if u1 - u0 < 0.05 or y1 - y0 < 0.05:
            return
        mid, size = (u0 + u1) / 2, u1 - u0
        cx, cz, sx, sz = (mid, c, size, thick) if along_x else (c, mid, thick, size)
        solid(p, cx, cz, sx, sz, y0, y1, colour, shade, collide=y0 < 0.05)

    at = a0
    for g0, g1, sill, head in sorted(gaps):
        part(at, g0, -0.05, height)
        part(g0, g1, -0.05, sill)
        part(g0 + 0.01, g1 - 0.01, head, height)
        for u in (g0, g1):  # the frame
            cx, cz = (u, c) if along_x else (c, u)
            box(p.aerial, cx, sill, cz, 0.12 if along_x else thick + 0.08, head - sill, thick + 0.08 if along_x else 0.12, DARKWOOD, 0.45)
        cx, cz = ((g0 + g1) / 2, c) if along_x else (c, (g0 + g1) / 2)
        box(p.aerial, cx, head, cz, g1 - g0 + 0.24 if along_x else thick + 0.1, 0.14,
            thick + 0.1 if along_x else g1 - g0 + 0.24, DARKWOOD, 0.5)
        if sill > 0.05:
            box(p.aerial, cx, sill - 0.08, cz, g1 - g0 + 0.2 if along_x else thick + 0.2, 0.09,
                thick + 0.2 if along_x else g1 - g0 + 0.2, CUT, 0.5)
        at = g1
    part(at, a1, -0.05, height)


def open_door(m, hinge_x, hinge_z, width, height, angle, colour=BLUE):
    """A door standing open, turned by `angle` out from its hinge."""
    ex, ez = hinge_x + width * math.cos(angle), hinge_z + width * math.sin(angle)
    mx, mz = (hinge_x + ex) / 2, (hinge_z + ez) / 2
    box(m, mx, 0.04, mz, width, height - 0.08, 0.07, colour, 0.5, -angle)
    for y in (0.35, height - 0.45):
        box(m, mx, y, mz, width * 0.92, 0.12, 0.1, DARKWOOD, 0.45, -angle)


def gable(p, cx, cz, w, d, eave, rise, colour=RUST, over=0.35, seed=5, holes=0, thick=0.09):
    """A roof of sheets over a house w by d, its ridge along x. `holes` sheets are gone and show the rafters."""
    rng = np.random.RandomState(seed)
    m = p.aerial
    n = max(int((w + 2 * over) / 1.15), 2)
    step = (w + 2 * over) / n
    gone = set(rng.choice(n * 2, holes, replace=False).tolist()) if holes else set()
    half = d / 2 + over
    for side in (-1, 1):
        for k in range(n):
            x0, x1 = cx - w / 2 - over + k * step, cx - w / 2 - over + (k + 1) * step
            lift = rng.uniform(0.0, 0.05)
            low = eave - over * rise / (d / 2) + lift
            a = (x0, low, cz + side * half)
            b = (x1 - 0.015, low + rng.uniform(-0.04, 0.04), cz + side * half)
            c = (x1 - 0.015, eave + rise + lift, cz)
            e = (x0, eave + rise + lift, cz)
            if (k + (side > 0) * n) in gone:
                beam(m, (x0 + step / 2, low, cz + side * half), (x0 + step / 2, eave + rise, cz), 0.07, DARKWOOD)
                continue
            tone = colour if rng.uniform() < 0.75 else ZINC
            hexa(m, [a, b, c, e], [(q[0], q[1] + thick, q[2]) for q in (a, b, c, e)], tone, rng.uniform(0.38, 0.62))
    beam(m, (cx - w / 2 - over, eave + rise + 0.12, cz), (cx + w / 2 + over, eave + rise + 0.12, cz), 0.09, DARKWOOD)
    for end in (-1, 1):  # the gables
        x = cx + end * (w / 2 - 0.02)
        tri(m, (x, eave - 0.02, cz - d / 2), (x, eave - 0.02, cz + d / 2), (x, eave + rise, cz), WOOD, 0.45)
        for side in (-1, 1):
            beam(m, (x + end * 0.14, eave - 0.05, cz + side * (d / 2 + over * 0.8)), (x + end * 0.14, eave + rise + 0.08, cz), 0.07,
                 DARKWOOD)


def window_dark(m, x, z, y, w, h, along_x=True):
    """What is seen through a window from outside when there is no looking in."""
    sx, sz = (w, 0.05) if along_x else (0.05, w)
    box(m, x, y, z, sx, h, sz, HOLLOW, 0.5)


def chimney(m, x, z, y0, y1):
    drum(m, x, z, [(y0, 0.26), (y1, 0.22)], BRICK, 4, 0.5, math.pi / 4)
    drum(m, x, z, [(y1, 0.27), (y1 + 0.14, 0.27)], DARKWOOD, 4, 0.5, math.pi / 4)


def house_plank(p, seed):
    """A small plank house, its door standing open on a laid table."""
    w, d, h = 6.4, 5.2, 2.7
    wall(p, -w / 2, -d / 2, w / 2, -d / 2, h, WOOD, 0.48, gaps=[(-1.9, -0.7, 1.0, 1.9)])
    wall(p, -w / 2 + 0.12, -d / 2, -w / 2 + 0.12, d / 2, h, WOOD, 0.42, gaps=[(-0.5, 0.7, 1.0, 1.9)])
    wall(p, w / 2 - 0.12, -d / 2, w / 2 - 0.12, d / 2, h, WOOD, 0.55)
    wall(p, -w / 2, d / 2, w / 2, d / 2, h, WOOD, 0.5, gaps=[(-0.4, 1.4, 0.0, 2.25), (-2.5, -1.4, 1.0, 1.9)])
    for x in (-w / 2 + 0.06, w / 2 - 0.06):
        for z in (-d / 2, d / 2):
            box(p.aerial, x, 0.0, z, 0.3, h + 0.05, 0.3, DARKWOOD, 0.45)
    open_door(p.aerial, 1.42, d / 2 + 0.14, 1.6, 2.2, 1.1)
    gable(p, 0.0, 0.0, w, d, h, 1.5, RUST, seed=seed, holes=1)
    chimney(p.aerial, -2.2, -1.4, h, h + 2.0)
    box(p.decor, 0.5, 0.0, d / 2 + 0.55, 2.1, 0.12, 0.85, CUT, 0.4)  # the step
    table(p, -1.0, -0.6, 2.2, 0.9, seed=seed)
    stool(p.decor, -1.5, 0.35)
    stool(p.decor, -0.4, -1.55)
    stool(p.decor, 0.9, -0.2, fallen=True)
    box(p.decor, 2.45, 0.0, -1.5, 1.1, 0.45, 2.0, DARKWOOD, 0.5)  # a bed
    box(p.decor, 2.45, 0.45, -1.5, 1.0, 0.14, 1.9, LINEN, 0.45)
    box(p.decor, 2.45, 0.59, -2.25, 0.8, 0.12, 0.35, LINEN, 0.65)
    jug(p.decor, -2.6, 1.9, 0.0, 1.3)
    lamp(p.aerial, 1.75, 1.95, d / 2 + 0.3, 0.9)
    beam(p.aerial, (1.75, 2.45, d / 2 + 0.05), (1.75, 2.4, d / 2 + 0.32), 0.025, IRON)


def house_sheet(p, seed):
    """A hut of rusty sheets with a porch, and under it a table laid."""
    w, d, h = 5.2, 3.6, 2.5
    zc = -1.7
    front = zc + d / 2
    back, end = zc - d / 2 - 0.04, w / 2 - 0.14  # the walls stand on the grid's rows (on_grid): to meet there
    wall(p, -end, zc - d / 2, end, zc - d / 2, h, RUST, 0.45)
    wall(p, -w / 2 + 0.12, back, -w / 2 + 0.12, front, h, ZINC, 0.45, gaps=[(zc - 0.5, zc + 0.5, 1.0, 1.8)])
    wall(p, w / 2 - 0.12, back, w / 2 - 0.12, front, h, RUST, 0.55)
    wall(p, -end, front, end, front, h, RUST, 0.5, gaps=[(-0.9, 0.7, 0.0, 2.15)])
    open_door(p.aerial, -0.95, front + 0.14, 1.45, 2.1, 2.0, WOOD)
    m = p.aerial
    # one slope, high at the front, over the hut and the porch
    for k in range(6):
        x0, x1 = -w / 2 - 0.3 + k * (w + 0.6) / 6, -w / 2 - 0.3 + (k + 1) * (w + 0.6) / 6 - 0.02
        lo = [(x0, 2.55, zc - d / 2 - 0.35), (x1, 2.55, zc - d / 2 - 0.35), (x1, 3.15, front + 0.1), (x0, 3.15, front + 0.1)]
        hexa(m, lo, [(q[0], q[1] + 0.09, q[2]) for q in lo], (RUST, ZINC, RUST, RUST, ZINC, RUST)[(k + seed) % 6], 0.4 + 0.04 * k)
        lo = [(x0, 2.78, front), (x1, 2.78, front), (x1, 2.32 + 0.03 * (k % 2), front + 3.0), (x0, 2.32, front + 3.0)]
        if k != seed % 6:
            hexa(m, lo, [(q[0], q[1] + 0.08, q[2]) for q in lo], (ZINC, RUST)[k % 2], 0.45)
    for x in (-w / 2, 0.0, w / 2):
        solid(p, x, front + 2.85, 0.18, 0.18, -0.05, 2.35, DARKWOOD, 0.5)
    beam(m, (-w / 2 - 0.2, 2.32, front + 2.85), (w / 2 + 0.2, 2.32, front + 2.85), 0.09, DARKWOOD)
    table(p, 0.9, front + 1.55, 2.2, 1.0, seed=seed + 3)  # clear of the door: walkers come to it over the porch
    bench(p, 0.9, front + 0.75, 2.0)
    bench(p, 0.9, front + 2.4, 2.0)
    lamp(m, 1.6, 1.8, front + 2.85 - 0.2, 0.9)
    cloth(m, -w / 2 - 0.05, 2.25, front + 0.6, -w / 2 - 0.05, 2.25, front + 2.0, 1.1, RED, 0.5)
    barrel(p.decor, w / 2 - 0.5, front + 0.5, 0.0)
    chimney(m, 1.8, zc - 1.0, 2.6, 4.2)


def house_long(p, seed):
    """The long house of a big family: daub below, planks above, two doors and a line of washing."""
    w, d, h = 12.0, 5.4, 2.9
    zc = -3.0
    front, back = zc + d / 2, zc - d / 2
    wall(p, -w / 2, back, w / 2, back, h, DAUB, 0.45, gaps=[(-4.2, -3.1, 1.0, 1.9), (2.4, 3.5, 1.0, 1.9)])
    wall(p, -w / 2 + 0.12, back, -w / 2 + 0.12, front, h, DAUB, 0.4)
    wall(p, w / 2 - 0.12, back, w / 2 - 0.12, front, h, DAUB, 0.55, gaps=[(zc - 0.55, zc + 0.55, 1.0, 1.9)])
    wall(p, -w / 2, front, w / 2, front, h, DAUB, 0.52,
         gaps=[(-4.4, -2.7, 0.0, 2.3), (-1.5, -0.3, 1.0, 1.9), (1.6, 3.3, 0.0, 2.3), (4.2, 5.2, 1.0, 1.9)])
    wall(p, 0.0, back, 0.0, front, h, WOOD, 0.45, gaps=[(zc + 0.6, zc + 1.9, 0.0, 2.2)])
    for x in (-w / 2 + 0.08, -2.0, 0.0, 2.0, w / 2 - 0.08):
        for z in (back, front):
            box(p.aerial, x, 0.0, z, 0.22, h + 0.06, 0.32, DARKWOOD, 0.4)
    open_door(p.aerial, -4.45, front + 0.14, 1.55, 2.25, 2.25)
    open_door(p.aerial, 3.35, front + 0.14, 1.55, 2.25, 0.8, WOOD)
    gable(p, 0.0, zc, w, d, h, 1.8, RUST, 0.45, seed, holes=2)
    chimney(p.aerial, -3.2, zc - 1.0, h + 0.6, h + 2.5)
    chimney(p.aerial, 4.0, zc + 0.6, h + 0.6, h + 2.2)
    table(p, -3.0, zc - 0.4, 2.6, 0.95, seed=seed)
    stool(p.decor, -4.6, zc - 0.4)
    stool(p.decor, -2.6, zc + 0.7)
    table(p, 3.0, zc - 0.8, 1.8, 0.8, runner=False, seed=seed + 1)
    stool(p.decor, 4.2, zc - 0.9, fallen=True)
    bench(p, -1.0, front + 0.4, 1.6)
    # the washing
    for x in (-6.5, 1.0):
        solid(p, x, 4.6, 0.16, 0.16, -0.05, 2.2, DARKWOOD, 0.5)
    lb.sweep(p.aerial, [(-6.5, 2.15, 4.6), (-2.75, 1.85, 4.6), (1.0, 2.15, 4.6)], [0.015] * 3, 3, THING,
             col_fn=lambda *_: paint(IRON, 0.5))
    cloth(p.aerial, -5.6, 2.06, 4.6, -4.4, 1.98, 4.6, 1.1, RED, 0.55, 0.8)
    cloth(p.aerial, -3.7, 1.92, 4.6, -2.2, 1.86, 4.6, 0.8, LINEN, 0.55, 0.8)
    cloth(p.aerial, -1.3, 1.94, 4.6, -0.7, 1.98, 4.6, 0.6, LINEN, 0.4, 0.9)
    basket = p.decor
    drum(basket, 2.2, 4.4, [(0.0, 0.3), (0.35, 0.42), (0.37, 0.36)], STRAW, 9, 0.45)
    cloth(basket, 1.95, 0.42, 4.25, 2.45, 0.42, 4.55, 0.2, LINEN, 0.6, 0.0)
    barrel(p.decor, 6.6, front + 0.5, 0.0, 1.1)
    bucket(p.decor, 4.0, front + 0.6, 0.0)
    for k, kind in enumerate(("spade", "hoe")):
        tool(p.decor, -6.4, zc - 1.0 + k * 0.7, kind, (0.35, 0.0))


def house_fallen(p, seed):
    """A house whose roof came down: two walls still stand, the table under the sheets."""
    w, d = 6.0, 5.0
    wall(p, -w / 2, -d / 2, w / 2, -d / 2, 2.6, DAUB, 0.42, gaps=[(-0.6, 0.6, 1.0, 1.85)])
    wall(p, -w / 2 + 0.12, -d / 2 - 0.04, -w / 2 + 0.12, d / 2 + 0.04, 2.6, DAUB, 0.5)
    wall(p, w / 2 - 0.12, -d / 2 - 0.04, w / 2 - 0.12, -0.2, 1.7, DAUB, 0.45)
    wall(p, w / 2 - 0.12, -0.2, w / 2 - 0.12, d / 2 + 0.04, 0.8, DAUB, 0.4)
    wall(p, -w / 2, d / 2, -0.7, d / 2, 1.6, DAUB, 0.48)
    wall(p, 1.3, d / 2, w / 2, d / 2, 0.7, DAUB, 0.4)
    m = p.aerial
    for x, z, h in ((-w / 2 + 0.1, d / 2, 3.1), (-w / 2 + 0.1, -d / 2, 3.3), (w / 2 - 0.1, -d / 2, 2.4), (-0.75, d / 2, 2.35)):
        box(m, x, 0.0, z, 0.24, h, 0.24, DARKWOOD, 0.4)
    rng = np.random.RandomState(seed)
    for k in range(5):
        x0 = -2.9 + k * 1.1
        lo = [(x0, 2.5 - 0.15 * k, -2.4), (x0 + 1.05, 2.4 - 0.2 * k, -2.4), (x0 + 1.2 + rng.uniform(-0.2, 0.2), 0.25, 0.6),
              (x0 + 0.1, 0.55 + rng.uniform(0.0, 0.4), 0.9)]
        hexa(m, lo, [(q[0], q[1] + 0.09, q[2]) for q in lo], (RUST, ZINC, RUST, ZINC, RUST)[k], rng.uniform(0.35, 0.55))
    for a, b in (((-2.8, 2.6, -2.4), (0.4, 0.15, 2.0)), ((0.2, 2.2, -2.4), (2.6, 0.2, 1.2)), ((-3.0, 1.7, 0.6), (2.0, 0.6, -1.0))):
        beam(m, a, b, 0.1, DARKWOOD)
    table(p, 0.2, 1.5, 1.8, 0.8, runner=True, seed=seed)
    stool(p.decor, -1.4, 1.8, fallen=True)
    bowl(p.decor, 1.6, 2.0, 0.0, 0.14)
    lb.rubble(p, 2.0, 3.6, 4, 2.4, 1.6, rmin=0.4, rmax=0.8, hmax=0.4, mat="rock")


# ---------------------------------------------------------------------------------------------------------
# Barn, shed, silo, well, windpump
# ---------------------------------------------------------------------------------------------------------

def barn(p, seed):
    """A big barn, its gates open: a cart inside and a loft a player can climb to."""
    w, d, h = 14.0, 9.6, 4.2
    wall(p, -w / 2, -d / 2, w / 2, -d / 2, h, DARKWOOD, 0.62, gaps=[(2.6, 4.0, 2.4, 3.4)])
    wall(p, -w / 2 + 0.14, -d / 2, -w / 2 + 0.14, d / 2, h, WOOD, 0.4, thick=0.28)
    wall(p, w / 2 - 0.14, -d / 2, w / 2 - 0.14, d / 2, h, WOOD, 0.5, gaps=[(-1.2, 1.2, 0.0, 2.8)], thick=0.28)
    wall(p, -w / 2, d / 2, w / 2, d / 2, h, DARKWOOD, 0.68, gaps=[(-2.3, 2.3, 0.0, 3.6)])
    for x in (-w / 2 + 0.1, -2.45, 2.45, w / 2 - 0.1):
        for z in (-d / 2, d / 2):
            box(p.aerial, x, 0.0, z, 0.36, h + 0.1, 0.36, DARKWOOD, 0.4)
    open_door(p.aerial, -2.35, d / 2 + 0.18, 2.25, 3.5, 1.9, WOOD)
    open_door(p.aerial, 2.35, d / 2 + 0.18, 2.25, 3.5, 0.55, WOOD)
    gable(p, 0.0, 0.0, w, d, h, 2.8, RUST, 0.6, seed, holes=3)
    for x in (-4.6, 0.0, 4.6):  # the beams overhead
        beam(p.aerial, (x, h - 0.1, -d / 2), (x, h - 0.1, d / 2), 0.11, DARKWOOD)
    # the loft and the stair up to it
    top = 2.5
    for k in range(5):
        x = -1.2 - 0.55 * k
        solid(p, x, -3.4, 0.55, 2.0, -0.05, 0.5 * (k + 1), CUT, 0.36 + 0.02 * k)
    solid(p, -5.2, -3.4, 3.1, 2.2, -0.05, top, WOOD, 0.4)
    p.lookouts.append((-5.2, -3.4, top))
    for x, z, s in ((-6.0, -4.0, 1.0), (-5.0, -3.0, 0.9), (-6.1, -2.8, 0.8)):
        sack(p.decor, x, z, top, s)
    cart(p, 3.6, -1.8, math.pi / 2, loaded=True, seed=seed)
    for k in range(3):
        barrel(p.decor, -6.0 + k * 0.85, 3.6 - 0.2 * (k % 2), 0.0, 1.0)
    for k, kind in enumerate(("fork", "rake", "spade")):
        tool(p.decor, 6.45, 2.2 + k * 0.65, kind, (0.3, 0.05), 0.0, math.pi / 2)
    lamp(p.aerial, -2.45, 2.7, d / 2 + 0.45, 1.1)
    wheel(p.aerial, -w / 2 - 0.14, 0.75, 1.5, 0.75, "x", tilt=0.12)


def shed(p, seed):
    """A tool shed, and round it what was put down for the night."""
    w, d, h = 3.4, 2.6, 2.2
    wall(p, -w / 2, -d / 2, w / 2, -d / 2, h, ZINC, 0.45)
    wall(p, -w / 2 + 0.1, -d / 2, -w / 2 + 0.1, d / 2, h, WOOD, 0.42, thick=0.2)
    wall(p, w / 2 - 0.1, -d / 2, w / 2 - 0.1, d / 2, h, WOOD, 0.52, thick=0.2)
    # The door holds a whole metre of the walkers' path cells, so it stands a little to one side.
    wall(p, -w / 2, d / 2, w / 2, d / 2, h, WOOD, 0.48, gaps=[(-0.3, 0.8, 0.0, 2.0)], thick=0.2)
    open_door(p.aerial, 0.8, d / 2 + 0.12, 1.0, 1.95, 1.5, WOOD)
    m = p.aerial
    lo = [(-w / 2 - 0.3, 2.15, -d / 2 - 0.3), (w / 2 + 0.3, 2.15, -d / 2 - 0.3), (w / 2 + 0.3, 2.75, d / 2 + 0.4),
          (-w / 2 - 0.3, 2.75, d / 2 + 0.4)]
    hexa(m, lo, [(q[0], q[1] + 0.1, q[2]) for q in lo], RUST, 0.45)
    window_dark(m, -0.5, -0.95, 0.0, 2.2, 1.9)
    for k, kind in enumerate(("rake", "spade", "hoe", "fork")):
        tool(p.decor, -1.55 + k * 0.42, d / 2 + 0.55, kind, (0.02 * k, -0.34))
    wheel(p.decor, w / 2 + 0.22, 0.6, 0.2, 0.6, "x", tilt=0.18)
    bucket(p.decor, -1.9, 1.0, 0.0, 1.2)
    sack(p.decor, 1.6, d / 2 + 0.55, 0.0, 1.1)
    sack(p.decor, 2.15, d / 2 + 0.3, 0.0, 0.9, 0.4)


def silo(p, seed):
    """The settlement's seed silo: tall, of bolted sheets, and empty."""
    r, h = 2.4, 16.0
    solid(p, 0.0, 0.0, 5.2, 5.2, -0.05, 0.7, DAUB, 0.36)
    m = p.aerial
    rings, tones = [(0.7, r)], [0.45]
    y = 0.7
    k = 0
    while y < h - 0.5:
        y = min(y + 2.55, h)
        rings.append((y, r))
        tones.append((0.34, 0.55, 0.44, 0.6)[k % 4])
        k += 1
    drum(m, 0.0, 0.0, rings, ZINC, 10, rot=math.pi / 10, cap=False, tones=tones)
    for y, _ in rings:
        drum(m, 0.0, 0.0, [(y - 0.08, r + 0.1), (y + 0.08, r + 0.1)], RUST, 10, 0.4, math.pi / 10, cap=False)
    drum(m, 0.0, 0.0, [(h, r + 0.3), (h + 0.3, r + 0.1), (h + 2.0, 0.5), (h + 2.1, 0.45), (h + 2.6, 0.5)], RUST, 10, 0.45,
         math.pi / 10)
    for x in (-0.3, 0.3):  # the ladder
        beam(m, (x, 0.7, r + 0.14), (x, h + 0.6, r + 0.14), 0.04, IRON)
    for i in range(36):
        beam(m, (-0.3, 1.0 + i * 0.43, r + 0.14), (0.3, 1.0 + i * 0.43, r + 0.14), 0.022, IRON)
    box(m, 0.0, 0.75, r - 0.02, 1.0, 1.3, 0.14, HOLLOW)  # the hatch, open
    box(m, 0.75, 0.75, r + 0.08, 0.1, 1.25, 0.7, RUST, 0.55, 0.4)
    beam(m, (-r - 0.05, 4.0, 0.0), (-r - 1.5, 1.0, 0.0), 0.22, ZINC, 0.45, 6)  # the chute
    cloth(m, -0.55, 9.3, r + 0.2, 0.3, 9.3, r + 0.2, 1.3, RED, 0.5, 0.6)
    lamp(m, 1.3, 2.1, r + 0.1, 1.2)
    for x, z, s in ((1.4, 3.6, 1.0), (2.2, 3.1, 0.9), (-1.6, 3.4, 0.8)):
        sack(p.decor, x, z, 0.0, s)


def well(p, seed):
    """A field well: a ring of stones, and a sweep with its bucket hanging over it."""
    for k in range(8):
        a = 2 * math.pi * k / 8
        x, z = 0.95 * math.cos(a), 0.95 * math.sin(a)
        solid(p, x, z, 0.72, 0.72, -0.05, 0.82 + 0.06 * (k % 3), DAUB, 0.3 + 0.035 * (k % 4))
    drum(p.aerial, 0.0, 0.0, [(0.05, 0.75), (0.1, 0.75)], HOLLOW, 8)
    m = p.aerial
    solid(p, -3.0, 0.4, 0.4, 0.4, -0.05, 3.4, DARKWOOD, 0.45)
    for s in (-1, 1):
        beam(m, (-3.0, 3.3, 0.4), (-3.0, 3.95, 0.4 + s * 0.3), 0.09, DARKWOOD)
    beam(m, (-4.9, 2.1, 0.55), (0.0, 6.0, 0.0), 0.12, WOOD, 0.45, 5, 0.06)
    lb.rock_part(m, [-4.95, 1.9, 0.55, 0.8, 0.7, 0.7], seed, "rock")
    beam(m, (0.0, 6.0, 0.0), (0.0, 1.75, 0.0), 0.018, IRON)
    bucket(p.decor, 0.0, 0.0, 1.45, 1.1)
    bucket(p.decor, 1.5, 1.5, 0.0, 1.0)
    jug(p.decor, -0.9, 1.6, 0.0, 1.2)
    cloth(m, -3.05, 2.7, 0.65, -2.95, 2.7, 0.65, 0.8, RED, 0.5, 0.9)
    box(p.decor, 1.9, 0.0, -0.9, 2.2, 0.28, 0.6, WOOD, 0.35, 0.3)  # the trough
    box(p.decor, 1.9, 0.24, -0.9, 2.0, 0.05, 0.42, HOLLOW, 0.5, 0.3)


def windpump(p, seed):
    """A wind pump with half its blades: the tallest thing of a farmstead, and it does not turn."""
    m = p.aerial
    top = 10.5
    for sx in (-1, 1):
        for sz in (-1, 1):
            solid(p, sx * 1.6, sz * 1.6, 0.3, 0.3, -0.05, 1.0, IRON, 0.5)
            beam(m, (sx * 1.6, 0.9, sz * 1.6), (sx * 0.35, top, sz * 0.35), 0.09, IRON, 0.55)
    for k in range(5):
        y0, y1 = 1.0 + k * 1.9, 1.0 + (k + 1) * 1.9
        r0, r1 = 1.6 - 1.25 * (y0 - 0.9) / (top - 0.9), 1.6 - 1.25 * (y1 - 0.9) / (top - 0.9)
        corners = ((-1, -1), (1, -1), (1, 1), (-1, 1))
        for i in range(4):
            a, b = corners[i], corners[(i + 1) % 4]
            beam(m, (a[0] * r0, y0, a[1] * r0), (b[0] * r0, y0, b[1] * r0), 0.045, IRON, 0.45)
            beam(m, (a[0] * r0, y0, a[1] * r0), (b[0] * r1, y1, b[1] * r1), 0.035, IRON, 0.45)
    drum(m, 0.0, 0.0, [(top, 0.45), (top + 0.5, 0.4)], RUST, 8, 0.45)
    hub = (0.0, top + 0.35, 0.7)
    beam(m, (0.0, top + 0.35, -1.6), hub, 0.08, IRON)
    tri(m, (0.0, top + 1.2, -2.4), (0.0, top - 0.2, -2.3), (0.0, top + 0.35, -1.2), RUST, 0.55)
    rng = np.random.RandomState(seed)
    ring = []
    for k in range(14):
        a = 2 * math.pi * k / 14
        ring.append((2.2 * math.cos(a), hub[1] + 2.2 * math.sin(a), hub[2]))
        if rng.uniform() < 0.62:
            droop = 0.5 if rng.uniform() < 0.15 else 0.0
            sheet(m, (0.45 * math.cos(a), hub[1] + 0.45 * math.sin(a), hub[2]),
                  (2.3 * math.cos(a - 0.14), hub[1] + 2.3 * math.sin(a - 0.14) - droop, hub[2] + 0.12),
                  (2.3 * math.cos(a + 0.14), hub[1] + 2.3 * math.sin(a + 0.14) - droop, hub[2] - 0.05),
                  (0.45 * math.cos(a + 0.2), hub[1] + 0.45 * math.sin(a + 0.2), hub[2] - 0.05), ZINC, 0.4 + 0.2 * rng.uniform())
    for k in range(14):
        if k not in (3, 4):
            beam(m, ring[k], ring[(k + 1) % 14], 0.035, IRON, 0.5)
    solid(p, 2.9, 1.0, 1.8, 2.6, -0.05, 0.9, ZINC, 0.36)  # the tank
    box(p.aerial, 2.9, 0.86, 1.0, 1.5, 0.06, 2.3, HOLLOW)
    beam(m, (0.0, top, 0.0), (0.0, 0.3, 0.0), 0.05, IRON)
    beam(m, (0.0, 0.5, 0.0), (2.1, 0.95, 0.8), 0.07, RUST)


# ---------------------------------------------------------------------------------------------------------
# Yard things
# ---------------------------------------------------------------------------------------------------------

def yard_cart(p, seed):
    cart(p, -0.6, 0.4, 0.0, tipped=0.14 if seed % 2 else 0.0, loaded=True, seed=seed)
    for x, z, s in ((2.6, -1.8, 1.0), (3.1, -1.2, 0.85), (2.2, -0.9, 0.7)):
        sack(p.decor, x, z, 0.0, s)
    barrel(p.decor, -3.0, -2.2, 0.0)
    bucket(p.decor, -2.2, -2.6, 0.0)
    tool(p.decor, -3.4, 1.8, "fork", (-0.2, 0.3))


def yard_table(p, seed):
    """The long table of the yard, laid for everybody."""
    table(p, 0.0, 0.0, 6.4, 1.2, seed=seed)
    bench(p, 0.0, -1.05, 6.0)
    bench(p, -1.2, 1.05, 3.4)
    stool(p.decor, 1.6, 1.3)
    stool(p.decor, 2.7, 1.5, fallen=True)
    solid(p, -3.8, 0.0, 0.2, 0.2, -0.05, 2.9, DARKWOOD, 0.45)
    beam(p.aerial, (-3.8, 2.85, 0.0), (-3.3, 2.8, 0.0), 0.04, IRON)
    lamp(p.aerial, -3.3, 2.3, 0.0, 1.2)
    cloth(p.aerial, -3.8, 2.75, 0.12, -3.35, 2.7, 0.12, 0.9, RED, 0.55, 0.9)
    barrel(p.decor, 4.1, -0.6, 0.0)
    drum(p.decor, 4.0, 0.8, [(0.0, 0.3), (0.3, 0.42), (0.32, 0.36)], STRAW, 9, 0.45)


def stake(p, seed):
    """A field's mark: a post with a red rag."""
    solid(p, 0.0, 0.0, 0.22, 0.22, -0.05, 1.7, WOOD, 0.45)
    cloth(p.aerial, 0.12, 1.65, 0.0, 0.12, 1.5, 0.45, 0.65, RED, 0.6, 1.0)
    drum(p.decor, 0.0, 0.0, [(0.0, 0.42), (0.22, 0.2)], EARTH, 7, 0.45)


def plough(m, x, z, y=0.0, yaw=0.0, sunk=0.0):
    """A horse plough: a beam, two handles, the share and the board that turns the soil."""
    ca, sa = math.cos(yaw), math.sin(yaw)

    def at(u, v, h):
        return (x + u * ca + v * sa, y + h - sunk, z - u * sa + v * ca)

    beam(m, at(-0.5, 0.0, 0.42), at(1.55, 0.0, 0.5), 0.075, DARKWOOD, 0.5)
    for v in (-0.28, 0.28):
        bent(m, [at(-0.35, 0.0, 0.35), at(-0.9, v * 0.7, 0.72), at(-1.45, v, 1.0)], [0.055, 0.045, 0.04], WOOD, 0.45)
    beam(m, at(-1.02, -0.2, 0.8), at(-1.02, 0.2, 0.8), 0.03, WOOD)
    hexa(m, [at(-0.15, -0.03, 0.0), at(0.65, -0.03, 0.02), at(0.65, 0.05, 0.02), at(-0.15, 0.3, 0.0)],
         [at(-0.2, -0.02, 0.4), at(0.2, -0.02, 0.45), at(0.2, 0.08, 0.45), at(-0.2, 0.42, 0.32)], IRON, 0.6)
    beam(m, at(0.0, 0.0, 0.05), at(0.0, 0.0, 0.45), 0.05, IRON)
    wheel(m, at(1.4, 0.0, 0.0)[0], y + 0.26 - sunk, at(1.4, 0.0, 0.0)[2], 0.27, "z" if abs(ca) > 0.7 else "x", 6)
    bent(m, [at(1.6, 0.0, 0.5), at(2.2, 0.3, 0.06), at(2.9, -0.1, 0.05), at(3.4, 0.35, 0.05)], [0.022] * 4, IRON, 0.35, 4)


def furrow_plough(p, seed):
    """The plough where it stopped, mid furrow, and the harness thrown down beside it."""
    plough(p.aerial, -0.4, 0.0, 0.0, 0.05 * (seed % 5) - 0.1, 0.06)
    b = [-0.4, 0.35, 0.0, 2.2, 0.7, 0.5]
    p.boxes.append(b)
    box(p.solid, -0.4, 0.0, 0.0, 1.4, 0.12, 0.3, DARKWOOD, 0.3)
    box(p.solid, -0.4, 0.62, 0.0, 0.14, 0.08, 0.14, DARKWOOD, 0.3)
    for k in range(3):
        drum(p.decor, -1.8 - 0.5 * k, 0.1 * (k % 2), [(0.0, 0.42 - 0.06 * k), (0.2 - 0.03 * k, 0.1)], EARTH, 6, 0.42)
    bent(p.decor, [(2.2, 0.04, 0.6), (2.6, 0.08, 0.2), (2.3, 0.05, -0.4), (1.8, 0.04, -0.1), (2.2, 0.04, 0.6)],
         [0.04] * 5, DARKWOOD, 0.4, 4)


def tools_a(p, seed):
    """A hoe and a fork left standing in the furrow, a bucket of seed."""
    tool(p.decor, 0.0, 0.0, "hoe", (0.12, -0.25), -0.05, 0.4)
    tool(p.decor, 1.3, 0.8, "fork", (0.25, 0.1), -0.08, 2.0)
    bucket(p.decor, -0.8, 0.5, 0.0, 1.1)
    drum(p.decor, -0.8, 0.5, [(0.22, 0.15), (0.28, 0.02)], STRAW, 7, 0.6)


def tools_b(p, seed):
    """A sack of seed fallen open, its spill, a spade."""
    drum(p.decor, 0.0, 0.0, [(0.0, 0.36), (0.14, 0.42), (0.28, 0.28)], LINEN, 7, 0.4)
    bent(p.decor, [(0.25, 0.14, 0.05), (0.7, 0.1, 0.15)], [0.2, 0.08], LINEN, 0.4, 6)
    drum(p.decor, 1.05, 0.2, [(0.0, 0.42), (0.09, 0.14)], STRAW, 9, 0.6)
    tool(p.decor, -1.1, -0.4, "spade", (-0.1, 0.12), -0.1, 1.1)
    bowl(p.decor, 0.6, -0.8, 0.0, 0.18, WOOD)


def stones(p, seed, big):
    """Stones picked off a field and heaped at its side."""
    rng = np.random.RandomState(seed)
    spots = [(0.0, 0.0, 2.2, 1.0), (1.5, 0.6, 1.3, 0.7), (-1.4, -0.5, 1.5, 0.75), (0.2, -1.4, 1.1, 0.5)]
    if big:
        spots += [(2.4, -0.8, 1.6, 0.9), (-2.6, 0.8, 1.2, 0.6), (0.3, 0.3, 1.4, 1.9)]
    for x, z, s, h in spots:
        p.rock(x, z, s * rng.uniform(0.85, 1.1), s * rng.uniform(0.75, 1.0), h, base=0.0)


# ---------------------------------------------------------------------------------------------------------
# Fences and gates, along the -z edge of their block
# ---------------------------------------------------------------------------------------------------------

# A piece's border has to stay walkable, so a fence stands a little inside its block and stops short of its
# corners: along a field's edge there is a way through every ten metres.
EDGE = -3.75  # over the middles of a row of the enemies' height grid (on_grid)
SPAN = 3.9


def fence_rail(p, seed):
    """Posts and two rails."""
    rng = np.random.RandomState(seed)
    p.boxes.append([0.0, 0.55, EDGE, SPAN * 2, 1.1, 0.22])
    step = (SPAN * 2 - 0.2) / 4
    for k in range(5):
        x = -SPAN + 0.1 + k * step
        lean = rng.uniform(-0.02, 0.02)
        box(p.solid, x, -0.05, EDGE + lean, 0.16, 1.15 if k == 0 else rng.uniform(1.0, 1.15), 0.16, DARKWOOD, rng.uniform(0.4, 0.6))
    for y in (0.45, 0.85):
        for k in range(4):
            x = -SPAN + 0.1 + k * step
            beam(p.solid, (x + 0.05, y + rng.uniform(-0.05, 0.05), EDGE), (x + step - 0.05, y + rng.uniform(-0.05, 0.05), EDGE), 0.055,
                 WOOD, rng.uniform(0.4, 0.62))


def fence_sheet(p, seed):
    """A fence of whatever sheets there were."""
    rng = np.random.RandomState(seed)
    p.boxes.append([0.0, 0.7, EDGE, SPAN * 2, 1.4, 0.22])
    x = -SPAN
    k = 0
    while x < SPAN - 0.1:
        w = min(rng.uniform(1.0, 1.7), SPAN - x)
        h = 1.4 if k == 0 else rng.uniform(1.0, 1.38)
        box(p.solid, x + w / 2, -0.05, EDGE + rng.uniform(-0.04, 0.04), w - 0.03, h + 0.05, 0.08, (RUST, ZINC, RUST, WOOD)[rng.randint(4)],
            rng.uniform(0.35, 0.6))
        box(p.solid, x + 0.06, -0.05, EDGE, 0.12, min(h + 0.2, 1.4), 0.16, DARKWOOD, 0.45)
        x += w
        k += 1


def fence_broken(p, seed):
    """What is left of a fence: posts, one rail down."""
    rng = np.random.RandomState(seed)
    for x in (-3.8, -1.9, 0.2, 3.8):
        solid(p, x, EDGE, 0.18, 0.18, -0.05, rng.uniform(0.6, 1.1), DARKWOOD, rng.uniform(0.4, 0.6))
    beam(p.decor, (-3.8, 0.8, EDGE), (-1.9, 0.75, EDGE), 0.055, WOOD, 0.5)
    beam(p.decor, (-1.8, 0.5, EDGE), (-0.2, 0.05, EDGE + 0.5), 0.055, WOOD, 0.45)
    beam(p.decor, (0.6, 0.04, EDGE + 0.3), (2.4, 0.07, EDGE - 0.4), 0.055, WOOD, 0.55)


def gate(p, seed):
    """Two heavy posts where a track goes through, one with a rag tied to it and the gate fallen open."""
    for x in (-3.8, 3.8):
        solid(p, x, EDGE, 0.34, 0.24, -0.05, 2.0, DARKWOOD, 0.5)
    cloth(p.aerial, -3.65, 1.9, EDGE, -3.2, 1.8, EDGE + 0.1, 0.7, RED, 0.6, 1.0)
    for y in (0.25, 0.65, 1.05):
        beam(p.decor, (3.6, y, EDGE + 0.2), (2.2, y * 0.75, EDGE + 2.6), 0.05, WOOD, 0.5)
    beam(p.decor, (3.6, 0.25, EDGE + 0.2), (2.2, 0.8, EDGE + 2.6), 0.04, WOOD, 0.45)


# ---------------------------------------------------------------------------------------------------------
# The mast that calls home
# ---------------------------------------------------------------------------------------------------------

def mast(p, seed):
    """The Commission's mast: a lattice that stands over everything, its guys to three anchors, a lamp at its head.
    It calls home."""
    m = p.aerial
    height = 84.0
    low, high = 3.6, 0.8

    def half(y):
        return low + (high - low) * min(y / height, 1.0) ** 0.72

    corners = ((-1, -1), (1, -1), (1, 1), (-1, 1))
    for sx, sz in corners:
        # Narrower than a chest is laid on: none stands inside a leg.
        solid(p, sx * low, sz * low, 1.38, 1.38, -0.05, 1.3, DAUB, 0.1)
    ys = [1.2]
    while ys[-1] < height - 1.0:
        ys.append(min(ys[-1] + max(6.6 - ys[-1] * 0.045, 3.2), height))
    for y0, y1 in zip(ys, ys[1:]):
        a, b = half(y0), half(y1)
        for i in range(4):
            c, d = corners[i], corners[(i + 1) % 4]
            beam(m, (c[0] * a, y0, c[1] * a), (c[0] * b, y1, c[1] * b), 0.22 if y0 < 40 else 0.16, IRON, 0.6)
            beam(m, (c[0] * a, y0, c[1] * a), (d[0] * b, y1, d[1] * b), 0.08, RUST, 0.45)
            beam(m, (d[0] * a, y0, d[1] * a), (c[0] * b, y1, c[1] * b), 0.08, RUST, 0.45)
            beam(m, (c[0] * b, y1, c[1] * b), (d[0] * b, y1, d[1] * b), 0.09, IRON, 0.5)
    for y in (29.0, 57.0, 80.0):  # the platforms
        r = half(y) + 1.0
        for i in range(4):
            c, d = corners[i], corners[(i + 1) % 4]
            beam(m, (c[0] * r, y, c[1] * r), (d[0] * r, y, d[1] * r), 0.18, ZINC, 0.5)
            beam(m, (c[0] * r, y + 1.0, c[1] * r), (d[0] * r, y + 1.0, d[1] * r), 0.05, IRON, 0.5)
            beam(m, (c[0] * r, y, c[1] * r), (c[0] * r, y + 1.0, c[1] * r), 0.05, IRON, 0.5)
            # The floor is no floor to stand on: nothing under it could bring the enemies up.
            sheet(p.decor, (c[0] * r, y, c[1] * r), (d[0] * r, y, d[1] * r), (d[0] * r * 0.4, y, d[1] * r * 0.4),
                  (c[0] * r * 0.4, y, c[1] * r * 0.4), RUST, 0.4)
    # The head: arms that carry the calling rods, and the lamp over them.
    beam(m, (0.0, height - 1.0, 0.0), (0.0, height + 11.0, 0.0), 0.3, IRON, 0.55, 6, 0.1)
    for y, reach in ((height + 0.5, 5.2), (height + 4.0, 3.4)):
        beam(m, (-reach, y, 0.0), (reach, y, 0.0), 0.14, ZINC, 0.55)
        beam(m, (0.0, y, -reach * 0.6), (0.0, y, reach * 0.6), 0.1, ZINC, 0.45)
        for x in (-reach, -reach * 0.5, reach * 0.5, reach):
            beam(m, (x, y - 1.3, 0.0), (x, y + 1.9, 0.0), 0.11, RUST, 0.55, 6)
    lamp(m, 0.0, height + 11.0, 0.0, 4.2)
    for y, x in ((31.0, 1.0), (59.0, -1.0)):
        lamp(m, x * (half(y) + 1.0), y + 1.1, 0.0, 2.0)
    for k in range(3):  # the guys and their anchors
        a = 2 * math.pi * k / 3 + 0.5
        ax, az = 12.6 * math.cos(a), 12.6 * math.sin(a)
        for half_of in (-0.5, 0.5):  # two stones, so that no chest is laid where the guy comes down
            solid(p, ax + half_of, az, 1.0, 2.0, -0.05, 1.1, DAUB, 0.3)
        beam(m, (ax, 1.0, az), (ax, 1.6, az), 0.2, IRON)
        for y in (29.0, 57.0, 80.0):
            lb.cable(m, (ax, 1.5, az), (half(y) * math.cos(a), y, half(y) * math.sin(a)), 0.7, 0.05, 7, "native_metal")
    # The hut at its foot, where its machine was fed, and the red cloths tied to it.
    wall(p, -1.46, -1.0, 1.46, -1.0, 2.3, ZINC, 0.45)
    wall(p, -1.48, -1.04, -1.48, 1.2, 2.3, RUST, 0.45)
    wall(p, 1.48, -1.04, 1.48, 1.2, 2.3, RUST, 0.55)
    wall(p, -1.46, 1.2, 1.46, 1.2, 2.3, ZINC, 0.55, gaps=[(-0.3, 0.9, 0.0, 2.0)])
    box(m, 0.0, 2.3, 0.1, 3.7, 0.16, 2.7, RUST, 0.45)
    box(p.decor, -0.6, 0.0, -0.5, 1.2, 1.3, 0.6, IRON, 0.55)
    lamp(p.decor, -0.4, 1.3, -0.4, 0.8)
    for sx, sz, drop in ((1, 1, 2.6), (-1, 1, 1.9), (1, -1, 1.5)):
        r = half(6.4)
        cloth(m, sx * r, 6.4, sz * r, sx * (r + 1.6), 5.7, sz * (r + 0.4), drop, RED, 0.62, 0.9)
    cloth(m, -2.4, 29.0, half(29.0) + 1.0, 0.8, 29.0, half(29.0) + 1.0, 4.4, RED, 0.6, 1.0)


# ---------------------------------------------------------------------------------------------------------
# The catalogue
# ---------------------------------------------------------------------------------------------------------

## The level's ground is not flat: whatever touches it goes on this far down, so that nothing hangs over a slope.
DEEP = 1.0
## What starts this much over the piece's own ground, or less, stands on it.
TOUCHING = 0.3


def deepen(p):
    """Run after every rock is laid: the feet of what stands on the ground are drawn down into it, and its boxes."""

    def late(f, h):
        def ground(x, z):
            i = int(np.clip(round(x - float(f.X[0, 0])), 0, h.shape[1] - 1))
            j = int(np.clip(round(z - float(f.Z[0, 0])), 0, h.shape[0] - 1))
            return float(h[j, i])

        for mesh in (p.solid, p.decor, p.aerial):
            keys = {}
            up = []

            def find(i):
                while up[i] != i:
                    up[i] = up[up[i]]
                    i = up[i]
                return i

            ids = []
            for v in mesh.v:
                key = tuple(int(round(c * 100.0)) for c in v)
                if key not in keys:
                    keys[key] = len(up)
                    up.append(len(up))
                ids.append(keys[key])
            for a, b, c in mesh.f:
                for other in (b, c):
                    up[find(ids[other])] = find(ids[a])
            parts = {}
            for n in range(len(mesh.v)):
                parts.setdefault(find(ids[n]), []).append(n)
            for part in parts.values():
                low = min(mesh.v[n][1] for n in part)
                high = max(mesh.v[n][1] for n in part)
                if high - low < 0.25 or min(mesh.v[n][1] - ground(mesh.v[n][0], mesh.v[n][2]) for n in part) > TOUCHING:
                    continue
                for n in part:
                    x, y, z = mesh.v[n]
                    if y <= low + 0.02:
                        mesh.v[n] = (x, y - DEEP, z)
        for box in p.boxes:
            bottom = box[1] - box[4] * 0.5
            if bottom - ground(box[0], box[2]) <= TOUCHING and box[4] >= 0.25:
                box[1] = round(box[1] - DEEP * 0.5, 3)
                box[4] = round(box[4] + DEEP, 3)

    p.late.append(late)


## The pieces that are trees: their roots stick out of their boxes by design.
TREES = ("bf_great_tree_3x3", "bf_windbreak_1x1_a", "bf_windbreak_1x1_b")
## The pieces so large or so ragged that their boxes are finished by `cover`.
COVERED = ("harvester", "great_tree", "elevator", "water_tower", "house_fallen", "barn", "house_long", "hearth", "hives",
           "yard_cart", "half_wall")
## The band over the ground a hero or a creature meets, metres, and how far a box may stop short of what is drawn.
BODY = (0.6, 1.7)
SHORT = 0.6


def cover(p):
    """Boxes for whatever is drawn at the height of a body and has none near it: nobody walks through a root, a wheel
    or a brace. The boxes are a metre's squares, joined into rows."""
    import barren_fields_more as more
    spots = {}  # square metre -> [the highest point drawn in it, where]
    solid_boxes = [b for b in p.boxes if len(b) < 7 or b[6]]
    for mesh in (p.solid, p.decor, p.aerial):
        for face in mesh.f:
            a, b, c = (np.array(mesh.v[i]) for i in face)
            if max(a[1], b[1], c[1]) < BODY[0] or min(a[1], b[1], c[1]) > BODY[1]:
                continue
            n = max(1, min(120, int(math.ceil(max(np.linalg.norm(b - a), np.linalg.norm(c - a)) / 0.2))))
            for i in range(n + 1):
                for j in range(n + 1 - i):
                    q = a + (b - a) * (i / n) + (c - a) * (j / n)
                    if not BODY[0] <= q[1] <= BODY[1]:
                        continue
                    near = any(abs(q[0] - bx[0]) <= bx[3] / 2 + SHORT and abs(q[2] - bx[2]) <= bx[5] / 2 + SHORT
                               and bx[1] + bx[4] / 2 > BODY[0] - 0.3 and bx[1] - bx[4] / 2 < BODY[1] for bx in solid_boxes)
                    if near:
                        continue
                    key = (int(math.floor(q[0])), int(math.floor(q[2])))
                    held = spots.setdefault(key, [q[1], q, 0])
                    held[2] += 1
                    if q[1] > held[0]:
                        held[0], held[1] = q[1], q
    # A lone twig or a rope's end is not worth a box.
    cells = {k: v for k, v in spots.items() if v[2] >= 6}
    for z in sorted({k[1] for k in cells}):
        row = sorted(k[0] for k in cells if k[1] == z)
        start = 0
        for i in range(1, len(row) + 1):
            if i < len(row) and row[i] == row[i - 1] + 1:
                continue
            run = [cells[(x, z)] for x in row[start:i]]
            top = max(run, key=lambda v: v[0])
            more.collider(p, (row[start] + row[i - 1] + 1) / 2.0, z + 0.5, float(row[i - 1] + 1 - row[start]), 1.0,
                          min(max(float(top[0]), 0.9), BODY[1]), float(top[1][0]), float(top[1][2]))
            start = i


def flat(fn, *args):
    def build(f, p):
        fn(p, *args)
        if fn.__name__ in COVERED:
            cover(p)
        deepen(p)
        return np.zeros_like(f.X)
    return build


def catalogue():
    # The rest of the pieces are made of the parts above, so their file is read only now.
    sys.modules.setdefault("barren_fields_blocks", sys.modules[__name__])
    import barren_fields_more

    def piece(pid, size, tags, fn, *args):
        lb.add("bf_" + pid, size, 1.0, tags, flat(fn, *args))

    piece("mast_3x3", (3, 3), ["bf_mast"], mast, 4001)
    piece("house_plank_1x1", (1, 1), ["bf_house"], house_plank, 4011)
    piece("house_sheet_1x1", (1, 1), ["bf_house"], house_sheet, 4012)
    piece("house_fallen_1x1", (1, 1), ["bf_house"], house_fallen, 4013)
    piece("house_long_2x2", (2, 2), ["bf_longhouse"], house_long, 4014)
    piece("barn_2x2", (2, 2), ["bf_barn"], barn, 4021)
    piece("shed_1x1", (1, 1), ["bf_shed"], shed, 4022)
    piece("silo_2x2", (2, 2), ["bf_silo"], silo, 4023)
    piece("well_1x1", (1, 1), ["bf_well"], well, 4024)
    piece("windpump_1x1", (1, 1), ["bf_windpump"], windpump, 4025)
    piece("cart_1x1", (1, 1), ["bf_yard"], yard_cart, 4031)
    piece("table_1x1", (1, 1), ["bf_table"], yard_table, 4032)
    piece("stake_1x1", (1, 1), ["bf_stake"], stake, 4033)
    piece("plough_1x1", (1, 1), ["bf_plough"], furrow_plough, 4034)
    piece("tools_1x1_a", (1, 1), ["bf_tools"], tools_a, 4035)
    piece("tools_1x1_b", (1, 1), ["bf_tools"], tools_b, 4036)
    piece("stones_1x1_a", (1, 1), ["bf_stones"], stones, 4041, False)
    piece("stones_1x1_b", (1, 1), ["bf_stones"], stones, 4042, True)
    piece("fence_rail_1x1", (1, 1), ["bf_fence"], fence_rail, 4051)
    piece("fence_sheet_1x1", (1, 1), ["bf_fence_sheet"], fence_sheet, 4052)
    piece("fence_broken_1x1", (1, 1), ["bf_fence_broken"], fence_broken, 4053)
    piece("gate_1x1", (1, 1), ["bf_gate"], gate, 4054)
    barren_fields_more.catalogue()


# ---------------------------------------------------------------------------------------------------------
# Scatter: stubble that never headed, dead thorn, clods, what was dropped
# ---------------------------------------------------------------------------------------------------------

def stubble(seed, base, tip, count, hmax, spread=0.16, width=0.018):
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for _ in range(count):
        ang, r = rng.uniform(0, 2 * math.pi), spread * math.sqrt(rng.uniform())
        lb.thin_blade(m, (r * math.cos(ang), 0.0, r * math.sin(ang)), rng.uniform(hmax * 0.4, hmax), width, rng.uniform(0, 6.28),
                      rng.uniform(0.1, 0.7), "scatter", base, tip)
    return m


def clods(seed, count, rmin, rmax, colour):
    return lb.pebbles(seed, count, rmin, rmax, colour, spread=0.3)


def plank_bit(seed):
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for _ in range(2):
        x, z, a = rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), rng.uniform(0, 3.14)
        dx, dz = math.cos(a) * 0.45, math.sin(a) * 0.45
        lb.sweep(m, [(x - dx, 0.04, z - dz), (x + dx, 0.06, z + dz)], [0.05, 0.05], 4, "scatter",
                 col_fn=lambda *_: (0.14, 0.11, 0.08), caps=(True, True))
    return m


def shards(seed):
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for _ in range(5):
        x, z, a = rng.uniform(-0.25, 0.25), rng.uniform(-0.25, 0.25), rng.uniform(0, 6.28)
        pts = [m.vert((x + 0.09 * math.cos(a + k * 2.1), 0.01 + 0.04 * (k == 1), z + 0.09 * math.sin(a + k * 2.1)), (0.2, 0.09, 0.055))
               for k in range(3)]
        m.tri(*pts, "scatter")
    return m


SCATTER = {
    "flower": [
        ("stubble_a", lambda: stubble(161, (0.1, 0.075, 0.045), (0.34, 0.27, 0.16), 7, 0.3)),
        ("stubble_b", lambda: stubble(162, (0.08, 0.065, 0.045), (0.26, 0.22, 0.15), 10, 0.22, 0.24)),
        ("straw_down", lambda: stubble(163, (0.2, 0.16, 0.09), (0.36, 0.3, 0.18), 6, 0.1, 0.3)),
    ],
    "bush": [
        ("thorn_a", lambda: lb.shrub(171, 12, 0.7, 0.3, 1, (0.04, 0.032, 0.026), (0.09, 0.07, 0.05), bark=(0.06, 0.048, 0.038),
                                     leaf_size=(0.02, 0.05), dead=0.95)),
        ("thorn_b", lambda: lb.shrub(172, 16, 0.45, 0.4, 1, (0.05, 0.04, 0.03), (0.11, 0.09, 0.06), bark=(0.07, 0.055, 0.04),
                                     leaf_size=(0.02, 0.05), dead=0.9)),
    ],
    "pebble": [
        # Dead tufts of the sowings. They stand with the pebbles because nothing else shows where no grass grows; the
        # game draws a pebble a seventh of its size or so, hence a tuft as tall as a man here.
        ("tuft_a", lambda: stubble(164, (0.15, 0.115, 0.07), (0.5, 0.4, 0.25), 11, 2.6, 0.9, 0.14)),
        ("clods_a", lambda: clods(181, 4, 0.04, 0.11, (0.05, 0.035, 0.025))),
        ("clods_b", lambda: clods(182, 3, 0.07, 0.15, (0.065, 0.045, 0.032))),
        ("stones_a", lambda: clods(183, 3, 0.05, 0.1, (0.11, 0.105, 0.1))),
    ],
    "debris": [
        ("planks", lambda: plank_bit(191)),
        ("crock", lambda: shards(192)),
        ("straw_heap", lambda: stubble(193, (0.22, 0.17, 0.09), (0.4, 0.33, 0.2), 14, 0.07, 0.35)),
    ],
}


# ---------------------------------------------------------------------------------------------------------
# Far scenery: low burnt hills, the roofs and the silo of other farmsteads, stones of the ancients far off
# ---------------------------------------------------------------------------------------------------------

def far_roof(m, x, z, w, h, seed):
    rng = np.random.RandomState(seed)
    lb.box_part(m, [x, h * 0.5, z, w, h, w * 0.55], "native_stone", 0.0, rng)
    ids = [m.vert(p) for p in ((x - w * 0.56, h, z - w * 0.32), (x + w * 0.56, h, z - w * 0.32), (x + w * 0.56, h * 1.75, z),
                               (x - w * 0.56, h * 1.75, z), (x - w * 0.56, h, z + w * 0.32), (x + w * 0.56, h, z + w * 0.32))]
    for a, b, c, d in ((0, 1, 2, 3), (3, 2, 5, 4)):
        m.quad(ids[a], ids[b], ids[c], ids[d], "native_stone", 0.75, (x, 0.0, z))
    for a, b, c in ((0, 3, 4), (1, 5, 2)):
        m.tri(ids[a], ids[b], ids[c], "native_stone", 0.85, (x, h, z))


def vista_farm(seed, silo_too):
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for k in range(4):
        far_roof(m, (k - 1.5) * 17.0 + rng.uniform(-4, 4), rng.uniform(-14, 14), rng.uniform(9, 15), rng.uniform(4, 6), seed + k)
    if silo_too:
        lb.frustum(m, 44.0, 6.0, 0.0, 30.0, 5.5, 5.5, 8, "native_stone", rng=rng)
        lb.frustum(m, 44.0, 6.0, 30.0, 36.0, 5.8, 1.0, 8, "native_stone", rng=rng)
    else:
        for sx in (-1, 1):
            lb.sweep(m, [(40.0 + sx * 3.0, 0.0, 0.0), (40.0 + sx * 0.6, 24.0, 0.0)], [0.5, 0.35], 4, "native_stone")
        lb.frustum(m, 40.0, 0.0, 23.0, 29.0, 4.2, 4.2, 10, "native_stone", rng=rng)
    return m


def vista_hills(seed, length, height, depth):
    m = lb.vista_mountains(seed, length, height, depth)
    m.mat = ["rock"] * len(m.mat)
    return m


def vista_stones(seed):
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for k in range(7):
        a = 2 * math.pi * k / 7
        h = rng.uniform(70.0, 190.0)
        lb.sq_frustum(m, 150.0 * math.cos(a), 60.0 * math.sin(a), 0, h, 14.0, 9.0, "native_stone", rng=rng)
    return m


def far_slab(m, cx, cz, rx, rz, y0, y1, rng, mat="rock", sides=11):
    """A flat-topped mass with a ragged outline, its foot a little wider than its brow."""
    wobble = [rng.uniform(0.75, 1.15) for _ in range(sides)]
    rings = []
    for y, grow in ((y0, 1.12), (y1, 1.0)):
        rings.append([m.vert((cx + rx * grow * wobble[k] * math.cos(2 * math.pi * k / sides), y,
                              cz + rz * grow * wobble[k] * math.sin(2 * math.pi * k / sides))) for k in range(sides)])
    for k in range(sides):
        j = (k + 1) % sides
        m.quad(rings[0][k], rings[1][k], rings[1][j], rings[0][j], mat, 0.8, (cx, (y0 + y1) / 2, cz))
    top = m.vert((cx, y1, cz))
    for k in range(sides):
        m.tri(rings[1][k], top, rings[1][(k + 1) % sides], mat, 1.0, (cx, y0 - 10.0, cz))


def vista_terraced(seed):
    """A hill cut in steps from foot to crown."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    y = -4.0
    for k in range(5):
        far_slab(m, k * 22.0, -k * 6.0, 380.0 - k * 68.0, 160.0 - k * 27.0, y, y + 21.0, rng, sides=15)
        y += 21.0
    far_slab(m, -310.0, 60.0, 130.0, 70.0, -4.0, 30.0, rng)
    return m


def vista_escarpment(seed):
    """A long flat-topped wall of land with two notches in it and fallen ground below."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    rows = []
    for i in range(29):
        x = -700.0 + i * 50.0 + rng.uniform(-12, 12)
        h = 96.0 + rng.uniform(-7, 7)
        if i in (8, 9, 20):
            h *= 0.45
        if i in (0, 28):
            h = 8.0
        elif i in (1, 27):
            h *= 0.6
        push = rng.uniform(-22, 22)
        rows.append([m.vert(q) for q in ((x, -4.0, 110.0 + push), (x, h * 0.42, 46.0 + push), (x, h * 0.5, 30.0 + push),
                                         (x, h, 22.0 + push), (x, h * 0.94, -60.0), (x, -4.0, -130.0))])
    for a, b in zip(rows, rows[1:]):
        for k in range(5):
            m.quad(a[k], a[k + 1], b[k + 1], b[k], "rock", 0.72 if k == 2 else 1.0, (m.v[a[k]][0] + 25.0, -40.0, -20.0))
    return m


def vista_spoil(seed):
    """Heaps of what was dug out, sharp and bare, one of them slumped."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for k, (x, h) in enumerate(((-150.0, 48.0), (-70.0, 82.0), (10.0, 36.0), (60.0, 64.0), (150.0, 30.0))):
        lb.frustum(m, x, rng.uniform(-30, 30), -4.0, h, h * 1.05, h * 0.07 if k != 2 else h * 0.6, 9, "rock", rot=rng.uniform(0, 2), rng=rng)
    return m


def vista_poles(seed):
    """A line of poles going away, leaning, two of them down, their wires hanging."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    tops = []
    for i in range(13):
        x, z = -360.0 + i * 60.0, rng.uniform(-6, 6) + i * 3.0
        down = i in (8, 9)
        lean = rng.uniform(-3.0, 3.0) if not down else rng.uniform(16.0, 22.0)
        top = (x + lean, 24.0 if not down else 8.0, z)
        lb.sweep(m, [(x, -2.0, z), top], [0.9, 0.6], 4, "native_stone")
        lb.sweep(m, [(top[0], top[1] - 2.0, z - 4.0), (top[0], top[1] - 2.0, z + 4.0)], [0.45, 0.45], 4, "native_stone")
        tops.append((top, down))
    for (a, down_a), (b, down_b) in zip(tops, tops[1:]):
        for off in (-3.5, 3.5):
            mid = ((a[0] + b[0]) / 2, min(a[1], b[1]) - (8.0 if down_a or down_b else 6.0), (a[2] + b[2]) / 2 + off)
            lb.sweep(m, [(a[0], a[1] - 2.0, a[2] + off), mid, (b[0], b[1] - 2.0, b[2] + off)], [0.3, 0.3, 0.3], 3, "native_stone")
    return m


def vista_village(seed):
    """A settlement seen whole: roofs close together, cold chimneys, a tank on legs."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for k in range(11):
        far_roof(m, -90.0 + k * 17.0 + rng.uniform(-6, 6), rng.uniform(-30, 30), rng.uniform(10, 16), rng.uniform(4, 8), seed + k)
    far_roof(m, 118.0, 4.0, 40.0, 9.0, seed + 40)
    for x, z, h in ((-72.0, 6.0, 26.0), (-10.0, -20.0, 19.0), (52.0, 14.0, 31.0)):
        lb.sq_frustum(m, x, z, 0.0, h, 1.9, 1.4, "native_stone", rng=rng)
    for sx in (-1, 1):
        for sz in (-1, 1):
            lb.sweep(m, [(-128.0 + sx * 7.0, -2.0, sz * 7.0), (-128.0 + sx * 4.0, 25.0, sz * 4.0)], [0.7, 0.6], 4, "native_stone")
    lb.frustum(m, -128.0, 0.0, 25.0, 36.0, 8.0, 8.0, 10, "native_stone", rng=rng)
    lb.frustum(m, -128.0, 0.0, 36.0, 41.0, 8.4, 0.8, 10, "native_stone", rng=rng)
    return m


def far_wood(m, pts, radii, seed, sides):
    """A limb of the tree kit on the far scenery, which is drawn in plain colours."""
    own = lb.Mesh()
    tk.tube(own, pts, radii, seed, sides, tk.BARK, 0.22, twist=0.04, cap0=None, step=dead.PLAIN)
    moved = {}
    for face in own.f:
        for v in face:
            if v not in moved:
                moved[v] = m.vert(own.v[v])
        m.tri(*(moved[v] for v in face), "native_stone")


def vista_dead_wood(seed):
    """A windbreak that died where it was planted."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for i in range(21):
        x, z = -200.0 + i * 20.0 + rng.uniform(-6, 6), rng.uniform(-18, 18)
        h = rng.uniform(17.0, 33.0) * (0.35 if i % 7 == 4 else 1.0)
        lean = rng.uniform(-3.0, 3.0)
        snapped = i % 7 == 4
        far_wood(m, [(x, -2.0, z), (x + lean * 0.4 - 0.9, h * 0.34, z), (x + lean * 0.4 + 0.8, h * 0.62, z),
                     (x + lean, h, z)], [1.9, 1.05, 0.75, 0.55 if snapped else 0.2], seed + i, 5)
        for k in range(3):
            y = h * (0.45 + 0.17 * k)
            side = -1.0 if (i + k) % 2 else 1.0
            reach, rise, off = rng.uniform(4, 8), rng.uniform(4, 9), rng.uniform(-3, 3)
            a = (x + lean * y / h, y, z)
            far_wood(m, [a, (a[0] + side * reach * 0.62, y + rise * 0.3, z + off * 0.5),
                         (x + side * reach, y + rise, z + off)], [0.62, 0.4, 0.1], seed + 100 + i * 3 + k, 4)
    return m


def vista_arch(seed):
    """Two legs of something the first people raised, the span between them broken."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    lb.sweep(m, [(-120.0, -6.0, 0.0), (-112.0, 80.0, 0.0), (-86.0, 140.0, 0.0), (-44.0, 176.0, 0.0), (-6.0, 188.0, 0.0)],
             [20.0, 16.0, 13.0, 10.0, 8.0], 4, "native_stone", rot=math.pi / 4)
    lb.sweep(m, [(120.0, -6.0, 0.0), (113.0, 74.0, 0.0), (92.0, 126.0, 0.0), (66.0, 154.0, 0.0)], [20.0, 16.0, 13.0, 11.0], 4,
             "native_stone", rot=math.pi / 4)
    for x, h in ((190.0, 46.0), (232.0, 28.0)):
        lb.sq_frustum(m, x, rng.uniform(-10, 10), -4.0, h, 11.0, 7.0, "native_stone", rng=rng)
    return m


def vista_elevator(seed):
    """The grain towers of another settlement: round bins shoulder to shoulder, the head house over them."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for k in range(4):
        x = k * 19.0 - 30.0
        lb.frustum(m, x, 0.0, -2.0, 48.0, 9.6, 9.6, 10, "native_stone", rng=rng)
        lb.frustum(m, x, 0.0, 48.0, 54.0, 10.0, 1.0, 10, "native_stone", rng=rng)
    lb.sq_frustum(m, -52.0, 0.0, -2.0, 80.0, 9.0, 8.0, "native_stone", rng=rng)
    far_roof(m, -52.0, 0.0, 18.0, 10.0, seed)
    lb.box_part(m, [-52.0, 86.0, 0.0, 14.0, 13.0, 12.0], "native_stone", 0.0, rng)
    lb.sweep(m, [(-52.0, 82.0, 0.0), (30.0, 56.0, 0.0)], [2.6, 2.6], 4, "native_stone")
    lb.sweep(m, [(64.0, -2.0, 0.0), (-44.0, 74.0, 8.0)], [1.8, 1.8], 4, "native_stone")
    return m


def vista_pivot(seed):
    """The long arm of a watering machine across a whole field: wheels, trusses, the far end down."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    prev = None
    for i in range(10):
        x = -270.0 + i * 60.0
        down = i >= 8
        top = 5.0 if down else 22.0
        for side in (-1.0, 1.0):
            lb.sweep(m, [(x + side * 9.0, 4.0, 0.0), (x, top, 0.0)], [0.8, 0.7], 3, "native_stone")
            wheel = [(x + side * 9.0 + 5.0 * math.cos(a * math.pi / 4), 4.0 + 5.0 * math.sin(a * math.pi / 4), 0.0) for a in range(8)]
            lb.sweep(m, wheel, [0.9] * 8, 3, "native_stone", closed=True, caps=(False, False))
        if prev is not None:
            mid = ((prev[0] + x) / 2, (prev[1] + top) / 2 + (6.0 if not down else -3.0), 0.0)
            lb.sweep(m, [(prev[0], prev[1], 0.0), mid, (x, top, 0.0)], [1.4, 1.4, 1.4], 4, "native_stone")
            if not down:
                lb.sweep(m, [(prev[0], prev[1], 0.0), (mid[0], mid[1] - 9.0, 0.0), (x, top, 0.0)], [0.45] * 3, 3, "native_stone")
        prev = (x, top)
    return m


VISTA = [
    ("hills_low", lambda: vista_hills(51, 2900.0, 120.0, 480.0), {"min_distance": 1300, "max_distance": 3000, "count": [2, 2]}),
    ("hills_long", lambda: vista_hills(52, 2100.0, 75.0, 340.0), {"min_distance": 900, "max_distance": 1900, "count": [2, 2]}),
    ("farm_silo", lambda: vista_farm(53, True), {"min_distance": 520, "max_distance": 1100, "count": [2, 3]}),
    ("farm_pump", lambda: vista_farm(54, False), {"min_distance": 480, "max_distance": 1000, "count": [2, 3]}),
    ("old_stones", lambda: vista_stones(55), {"min_distance": 1500, "max_distance": 3200, "count": [1, 1]}),
    ("terraced", lambda: vista_terraced(56), {"min_distance": 800, "max_distance": 1700, "count": [1, 1]}),
    ("escarpment", lambda: vista_escarpment(57), {"min_distance": 1400, "max_distance": 2900, "count": [1, 1]}),
    ("spoil", lambda: vista_spoil(58), {"min_distance": 650, "max_distance": 1500, "count": [1, 2]}),
    ("poles", lambda: vista_poles(59), {"min_distance": 420, "max_distance": 800, "count": [1, 2]}),
    ("village", lambda: vista_village(60), {"min_distance": 600, "max_distance": 1100, "count": [1, 1]}),
    ("dead_wood", lambda: vista_dead_wood(61), {"min_distance": 420, "max_distance": 850, "count": [1, 2]}),
    ("broken_arch", lambda: vista_arch(62), {"min_distance": 1300, "max_distance": 2500, "count": [1, 1]}),
    ("grain_towers", lambda: vista_elevator(63), {"min_distance": 750, "max_distance": 1500, "count": [1, 1]}),
    ("pivot", lambda: vista_pivot(64), {"min_distance": 480, "max_distance": 950, "count": [1, 1]}),
]


# ---------------------------------------------------------------------------------------------------------
# The settlers' store: a map object (mods/core/barren_fields_sowing.gd)
# ---------------------------------------------------------------------------------------------------------

def export_store(materials):
    """A cellar chest of planks on stones, half sunk, with a lid that opens; `body`, `plate` and `lid` as the game's
    map objects have them."""
    os.makedirs(STORE_OUT, exist_ok=True)
    body, lid = lb.Mesh(), lb.Mesh()
    for name in ("body", "plate"):
        materials[name] = lb._material(name, (0.3, 0.26, 0.22), 0.0, False)
    rng = np.random.RandomState(9)

    def slab(m, cx, y0, cz, sx, sy, sz, mat, tint=1.0):
        lb.box_part(m, [cx, y0 + sy / 2, cz, sx, sy, sz], mat, 0.0, rng, tint)

    for x in (-0.6, 0.6):
        slab(body, x, -0.3, 0.0, 0.28, 0.45, 1.1, "plate", 0.8)
    slab(body, 0.0, 0.12, 0.0, 1.7, 0.62, 0.95, "body")
    for x in (-0.72, 0.0, 0.72):
        slab(body, x, 0.1, 0.0, 0.11, 0.68, 1.0, "plate")
    slab(body, -1.15, -0.05, 0.15, 0.5, 0.55, 0.55, "body", 1.25)  # sacks beside it
    slab(body, 1.12, -0.05, -0.1, 0.45, 0.45, 0.5, "body", 1.1)
    # the lid's origin is its hinge: at the back edge
    slab(lid, 0.0, 0.0, 0.5, 1.78, 0.2, 1.02, "body", 1.1)
    for x in (-0.72, 0.0, 0.72):
        slab(lid, x, 0.02, 0.5, 0.11, 0.22, 1.08, "plate")
    lb._clear_scene()
    a = lb.mesh_object("store_body", body, materials)
    b = lb.mesh_object("lid", lid, materials)
    b.location = (0.0, 0.5, 0.74)  # Godot (0, 0.74, -0.5)
    path = os.path.join(STORE_OUT, "store.glb")
    lb.export_objects(path, [a, b])
    print("[store] -> %s" % path)


# ---------------------------------------------------------------------------------------------------------
# What came up: the pale stalk of the sown fields (mods/core/barren_fields_stalks.gd)
# ---------------------------------------------------------------------------------------------------------

def _grain(m, at, r, long, col):
    """One seed: a narrow flat diamond hanging along `long` (the stalks are drawn from both sides)."""
    x, y, z = at
    top = m.vert((x, y, z), col)
    tip = m.vert((x + long[0], y + long[1], z + long[2]), col)
    a, b = (m.vert((x + long[0] * 0.45 + side * r, y + long[1] * 0.45, z + long[2] * 0.45 + side * r * 0.6), col) for side in (-1, 1))
    m.quad(top, a, tip, b, "bf_stalk")


def stalk(seed):
    """Waist high and thin, its head a string of pale seeds bowed over towards +z (it is that bow the eye sees turn),
    two or three withered leaves curled along the stem. Vertex colour: red is the head (1) or the stem (0), green the
    height from the foot (0..1). Four shapes by the seed: an upright one, a heavy one, a low crooked one, a split one."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    shape = seed % 4
    top = (1.18, 1.1, 0.84, 1.3)[shape]
    lean = (0.0, 0.02, 0.09, -0.03)[shape]

    def col(head, y):
        return (head, min(max(y / top, 0.0), 1.0), 0.0)

    pts = [(0.0, -0.05, 0.0), (lean * 0.4 + rng.uniform(-0.02, 0.02), top * 0.34, rng.uniform(-0.04, 0.0)),
           (lean + rng.uniform(-0.02, 0.02), top * 0.66, rng.uniform(-0.06, -0.02)), (lean * 0.7, top * 0.9, -0.01)]
    lb.sweep(m, pts, [0.017, 0.012, 0.01, 0.008], 3, "bf_stalk", col_fn=lambda _u, _v, p=None: (0.0, 0.0, 0.0), caps=(False, False))

    def head(base, reach, high, seeds, size):
        """The bow of the head from `base`, its seeds hanging from it."""
        curve = [base]
        for t in (0.45, 1.0):
            curve.append((base[0], base[1] + high * math.sin(t * 2.3), base[2] + reach * t))
        lb.sweep(m, curve, [0.008, 0.007, 0.004], 3, "bf_stalk", col_fn=lambda _u, _v, p=None: (0.0, 1.0, 0.0), caps=(False, False))
        for i in range(seeds):
            t = 0.3 + 0.7 * i / max(seeds - 1, 1)
            at = (base[0] + rng.uniform(-0.025, 0.025), base[1] + high * math.sin(t * 2.3), base[2] + reach * t)
            _grain(m, at, size, (rng.uniform(-0.03, 0.03), -rng.uniform(0.06, 0.1), rng.uniform(0.0, 0.04)), col(1.0, top))

    tip = pts[-1]
    head(tip, (0.17, 0.24, 0.13, 0.16)[shape], (0.11, 0.09, 0.07, 0.12)[shape], (6, 8, 4, 5)[shape], (0.026, 0.032, 0.024, 0.025)[shape])
    if shape == 3:  # a second head from half way
        mid = pts[2]
        branch = (mid[0] - 0.1, mid[1] + 0.22, mid[2] - 0.05)
        lb.sweep(m, [mid, branch], [0.008, 0.006], 3, "bf_stalk", col_fn=lambda _u, _v, p=None: (0.0, 0.0, 0.0),
                 caps=(False, False))
        head(branch, -0.12, 0.08, 3, 0.022)
    # Withered leaves: narrow ribbons that leave the stem, turn over and hang.
    for k in range(2):
        a = rng.uniform(0.0, 6.28) + k * 2.2
        y = top * (0.18 + 0.2 * k)
        out = (math.cos(a), math.sin(a))
        side = (-out[1] * 0.016, out[0] * 0.016)
        spine = [(0.0, y, 0.0), (0.12 * out[0], y + 0.05, 0.12 * out[1]),
                 (0.18 * out[0] + side[0] * 3.0, y - rng.uniform(0.12, 0.2), 0.18 * out[1] + side[1] * 3.0)]
        widths = (0.5, 1.0, 0.1)
        ids = [[m.vert((p[0] + s_ * side[0] * w, p[1], p[2] + s_ * side[1] * w), col(0.0, p[1])) for s_ in (-1, 1)]
               for p, w in zip(spine, widths)]
        for low, high_ in zip(ids, ids[1:]):
            m.quad(low[0], low[1], high_[1], high_[0], "bf_stalk")
    for i, v in enumerate(m.v):
        m.col[i] = (m.col[i][0], min(max(v[1] / top, 0.0), 1.0), 0.0)
    return m


def export_stalks(materials):
    materials["bf_stalk"] = lb._material("bf_stalk", (0.5, 0.47, 0.37), 0.0, True)
    for name, seed in (("stalk_a", 72), ("stalk_b", 73), ("stalk_c", 74), ("stalk_d", 75)):
        lb._clear_scene()
        m = stalk(seed)
        path = os.path.join(STORE_OUT, name + ".glb")
        lb.export_objects(path, [lb.mesh_object(name, m, materials)])
        print("[stalk] %s: %d triangles -> %s" % (name, m.tris(), path))


# ---------------------------------------------------------------------------------------------------------
# What lies in drifts (mods/core/barren_fields_ground.gd): dead weeds, reeds, stones, thistles, straw
# ---------------------------------------------------------------------------------------------------------

BRIER = ((0.06, 0.05, 0.038), (0.15, 0.128, 0.094))
PALE = ((0.065, 0.055, 0.04), (0.19, 0.165, 0.115))


def _twig(m, a, b, r0, r1, c0, c1):
    """A three-sided stick from a to b, its colour going from c0 to c1."""
    a, b = np.array(a, float), np.array(b, float)
    d = b - a
    d /= max(np.linalg.norm(d), 1e-6)
    u = np.cross(d, (0.0, 0.0, 1.0) if abs(d[2]) < 0.9 else (1.0, 0.0, 0.0))
    u /= np.linalg.norm(u)
    v = np.cross(d, u)
    rings = []
    for p, r, c in ((a, r0, c0), (b, r1, c1)):
        rings.append([m.vert(tuple(p + r * (u * math.cos(k * 2.094) + v * math.sin(k * 2.094))), c) for k in range(3)])
    for k in range(3):
        m.quad(rings[0][k], rings[1][k], rings[1][(k + 1) % 3], rings[0][(k + 1) % 3], "scatter", 1.0, tuple((a + b) / 2))


def weed(seed, height, stems, spread):
    """A dead bush of the roadside: stems that fork twice."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for _ in range(stems):
        a = rng.uniform(0, 6.28)
        r = rng.uniform(0.1, 1.0) * spread
        h = height * rng.uniform(0.5, 1.0)
        mid = (r * 0.45 * math.cos(a), h * 0.55, r * 0.45 * math.sin(a))
        end = (r * math.cos(a + 0.4), h, r * math.sin(a + 0.4))
        _twig(m, (0.0, -0.03, 0.0), mid, 0.012, 0.008, BRIER[0], BRIER[0])
        _twig(m, mid, end, 0.008, 0.002, BRIER[0], BRIER[1])
        for k in range(2):
            b = a + rng.uniform(-1.6, 1.6)
            _twig(m, mid, (mid[0] + 0.2 * height * math.cos(b), mid[1] + rng.uniform(0.05, 0.3) * height, mid[2] + 0.2 * height * math.sin(b)),
                  0.005, 0.001, BRIER[0], BRIER[1])
    return m


def reeds(seed):
    """A stand of dry reeds with pale plumes."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for _ in range(11):
        x, z = rng.uniform(-0.35, 0.35), rng.uniform(-0.35, 0.35)
        h = rng.uniform(0.8, 1.6)
        bend = (x + rng.uniform(-0.2, 0.2), h, z + rng.uniform(-0.2, 0.2))
        _twig(m, (x, -0.04, z), bend, 0.01, 0.004, PALE[0], PALE[1])
        if rng.uniform() < 0.55:
            _twig(m, bend, (bend[0] + rng.uniform(-0.08, 0.08), h + 0.18, bend[2] + rng.uniform(-0.08, 0.08)), 0.022, 0.002, PALE[1],
                  PALE[1])
    return m


def thistle(seed):
    """A tall dead thistle with seed heads."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for _ in range(3):
        x, z = rng.uniform(-0.18, 0.18), rng.uniform(-0.18, 0.18)
        h = rng.uniform(0.55, 1.05)
        _twig(m, (x, -0.03, z), (x * 1.6, h, z * 1.6), 0.016, 0.007, BRIER[0], BRIER[0])
        for k in range(4):
            a = rng.uniform(0, 6.28)
            y = h * rng.uniform(0.45, 1.0)
            tip = (x * 1.6 + 0.17 * math.cos(a), y + rng.uniform(0.02, 0.18), z * 1.6 + 0.17 * math.sin(a))
            _twig(m, (x * 1.4, y, z * 1.4), tip, 0.006, 0.004, BRIER[0], BRIER[0])
            _twig(m, tip, (tip[0], tip[1] + 0.05, tip[2]), 0.028, 0.004, PALE[0], PALE[0])
    return m


def rocks(seed, count, rmin, rmax):
    """A few angular stones turned up by the plough."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for _ in range(count):
        x, z = rng.uniform(-0.5, 0.5), rng.uniform(-0.5, 0.5)
        r = rng.uniform(rmin, rmax)
        h = r * rng.uniform(0.4, 0.75)
        shade = rng.uniform(0.8, 1.2)
        low = [m.vert((x + r * math.cos(k * 1.2566 + _) * rng.uniform(0.7, 1.2), -0.03,
                       z + r * math.sin(k * 1.2566 + _) * rng.uniform(0.7, 1.2)), (0.05 * shade, 0.045 * shade, 0.039 * shade)) for k in range(5)]
        high = [m.vert((x + r * 0.55 * math.cos(k * 1.2566 + _ + 0.3), h * rng.uniform(0.7, 1.0),
                        z + r * 0.55 * math.sin(k * 1.2566 + _ + 0.3)), (0.11 * shade, 0.1 * shade, 0.086 * shade)) for k in range(5)]
        top = m.vert((x, h * 1.05, z), (0.155 * shade, 0.142 * shade, 0.12 * shade))
        for k in range(5):
            j = (k + 1) % 5
            m.quad(low[k], high[k], high[j], low[j], "scatter", 1.0, (x, 0.0, z))
            m.tri(high[k], top, high[j], "scatter", 1.0, (x, 0.0, z))
    return m


def straw_mat(seed):
    """Straw gone down flat where it stood."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for _ in range(22):
        x, z, a = rng.uniform(-0.45, 0.45), rng.uniform(-0.45, 0.45), rng.uniform(-0.5, 0.5)
        long = rng.uniform(0.18, 0.42)
        _twig(m, (x, 0.015, z), (x + long * math.cos(a), rng.uniform(0.02, 0.09), z + long * math.sin(a)), 0.008, 0.003, PALE[0], PALE[1])
    return m


DRIFTS = (("weed_a", lambda: weed(801, 0.7, 7, 0.42)), ("weed_b", lambda: weed(802, 0.42, 9, 0.5)), ("reed", lambda: reeds(803)),
          ("stone_a", lambda: rocks(804, 5, 0.09, 0.26)), ("stone_b", lambda: rocks(805, 7, 0.05, 0.15)),
          ("thistle", lambda: thistle(806)), ("straw", lambda: straw_mat(807)))


def export_drifts(materials):
    for name, build in DRIFTS:
        lb._clear_scene()
        m = build()
        path = os.path.join(STORE_OUT, name + ".glb")
        lb.export_objects(path, [lb.mesh_object(name, m, materials)])
        print("[drift] %s: %d triangles -> %s" % (name, m.tris(), path))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "--out" not in argv:
        sys.argv += (["--"] if "--" not in sys.argv else []) + ["--out", DEFAULT_OUT]
    lb.SPECS.clear()
    lb.catalogue = catalogue
    lb.weather = thing_weather
    lb.SCATTER = SCATTER
    lb.VISTA = VISTA
    lb.MEGA_TRIS = 40000
    # The trees are wood of the tree kit: their boxes are what is written down, not what is drawn.
    root_blocks.keep_boxes(DEFAULT_OUT)
    if "--new-boxes" not in sys.argv:
        import barren_fields_more as more
        more.bf.COVERED = tuple(n for n in more.bf.COVERED if n != "great_tree")
    plain_verify = lb.verify_roundtrip
    lb.verify_roundtrip = lambda pid, *rest: (-1e9, 0.0, -1e9) if pid in TREES else plain_verify(pid, *rest)
    lb.main()
    if "--only" not in argv:
        export_store(lb.make_materials())
        export_stalks(lb.make_materials())
        export_drifts(lb.make_materials())


if __name__ == "__main__":
    main()
