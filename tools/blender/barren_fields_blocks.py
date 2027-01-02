"""Builds the pieces, the scatter models, the far scenery and the small models of the Barren Fields: a yellow land gone
to wild wheat, a stone mill that still stands in it and what the ancients left.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/barren_fields_blocks.py

It takes the options of level_blocks.py, and it is level_blocks.py that validates and exports: this file only brings
its own catalogue. The contract is docs/level-blocks.md.

The stone is the material of the other planets. The wood and the cloth of the mill and the landing's paving are one
material, `bf_thing` (mods/core/barren_fields_thing.gdshader colours it from a palette): the vertex colour is the
place in the palette (red), the shade (green) and how far it swings in the wind (blue), so a face of it is never
tinted.

The pieces lie flat: the land is the planet's generator's
(mods/core/barren_fields_plan.gd), which turns a piece's front (+z) where it wants it.
"""

import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import level_blocks as lb  # noqa: E402

DEFAULT_OUT = "mods/core/level/barren_fields"
STORE_OUT = "mods/core/models/barren_fields"

THING = "bf_thing"
# The places of the palette in barren_fields_thing.gdshader.
WOOD, DARKWOOD, CUT, RUST, ZINC, DAUB, RED, LINEN, IRON, CLAY, STRAW, HOLLOW, BARK, EARTH, BRICK, BLUE = range(16)

lb.MATERIALS[THING] = ((0.3, 0.26, 0.22), 0.0, True)
# The rough stone the mill is built of, block by block (barren_fields_look.gd dresses it).
FIELDSTONE = "bf_fieldstone"
lb.MATERIALS[FIELDSTONE] = lb.MATERIALS["native_stone"]
lb.SOFT_EDGED.add(FIELDSTONE)
# Boulders and fallen stones: the same stone, rounded by the wind.
BOULDER = "bf_boulder"
lb.MATERIALS[BOULDER] = lb.MATERIALS["native_stone"]
lb.SMOOTH.add(BOULDER)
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
# Primitives of what is not stone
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




def _sphere(times):
    """A ball of triangles: directions and faces."""
    t = (1.0 + math.sqrt(5.0)) / 2.0
    pts = [np.array(q) / math.hypot(1.0, t) for q in ((-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t),
                                                       (0, 1, -t), (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1))]
    faces = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8), (3, 9, 4),
             (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    for _ in range(times):
        half = {}

        def mid(a, b):
            key = (min(a, b), max(a, b))
            if key not in half:
                q = pts[a] + pts[b]
                pts.append(q / np.linalg.norm(q))
                half[key] = len(pts) - 1
            return half[key]
        faces = [f for a, b, c in faces for ab, bc, ca in [(mid(a, b), mid(b, c), mid(c, a))]
                 for f in ((a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca))]
    return np.array(pts), faces


angular_rock = lb.rock_part


def boulder(m, box, seed, mat=None, layered=True):
    """A boulder inside its box, reaching the top: broad worn faces that turn softly into one another."""
    cx, cy, cz, sx, sy, sz = box
    if min(sx, sz) <= 0.85 and sy >= 0.45:
        # A thin one is a wall to a walker (on a slope it reaches further down than this box tells): the angular boulder
        # fills its box, a round one leaves a way through.
        angular_rock(m, box, seed, BOULDER, layered)
        return
    rng = np.random.RandomState(seed)
    ways, faces = _sphere(2)
    cuts = rng.normal(size=(9, 3))
    cuts /= np.linalg.norm(cuts, axis=1)[:, None]
    deep = rng.uniform(0.55, 0.95, 9)
    # How far it is to each cut along every direction; the nearest wins, and where two are as near the edge is round.
    near = np.maximum(ways @ cuts.T, 0.02) / deep
    reach = 1.0 / np.power(np.sum(np.power(near, 14.0), axis=1) + 0.3, 1.0 / 14.0)
    pts = ways * reach[:, None]
    low, high = pts.min(axis=0), pts.max(axis=0)
    pts = (pts - (low + high) / 2.0) / (high - low) * 2.0
    pts = np.sign(pts) * np.abs(pts) ** 0.88
    pts = pts * np.array((sx, 1.5 * sy, sz)) / 2.0 + np.array((cx, cy - 0.25 * sy, cz))
    pts[:, 1] = np.maximum(pts[:, 1], cy - sy / 2)  # its lower part lies in the earth
    shade = rng.uniform(0.94, 1.08)
    ids = [m.vert(q, (shade, shade, shade)) for q in pts]
    for a, b, c in faces:
        m.tri(ids[a], ids[b], ids[c], BOULDER, 1.45, (cx, cy, cz))


def stones(p, seed, big):
    """A few stones lying together."""
    rng = np.random.RandomState(seed)
    spots = [(0.0, 0.0, 2.2, 1.0), (1.5, 0.6, 1.3, 0.7), (-1.4, -0.5, 1.5, 0.75), (0.2, -1.4, 1.1, 0.5)]
    if big:
        spots += [(2.4, -0.8, 1.6, 0.9), (-2.6, 0.8, 1.2, 0.6), (0.3, 0.3, 1.4, 1.9)]
    for x, z, s, h in spots:
        p.rock(x, z, s * rng.uniform(0.85, 1.1), s * rng.uniform(0.75, 1.0), h, base=0.0)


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


def flat(fn, *args):
    def build(f, p):
        fn(p, *args)
        deepen(p)
        return np.zeros_like(f.X)
    return build


def catalogue():
    # The pieces are made of the parts above, so their files are read only now.
    sys.modules.setdefault("barren_fields_blocks", sys.modules[__name__])
    import barren_fields_more
    import barren_fields_ruins

    def piece(pid, size, tags, fn, *args):
        lb.add("bf_" + pid, size, 1.0, tags, flat(fn, *args))

    def shape(pid, size, tags, fn):
        def build(f, p):
            fn(f, p)
            deepen(p)
            return np.zeros_like(f.X)
        lb.add("bf_" + pid, size, 1.0, tags, build)

    piece("stones_1x1_a", (1, 1), ["bf_stones"], stones, 4041, False)
    piece("stones_1x1_b", (1, 1), ["bf_stones"], stones, 4042, True)
    barren_fields_ruins.catalogue(piece, shape)
    barren_fields_more.catalogue()


# ---------------------------------------------------------------------------------------------------------
# Scatter: dry tufts, dead thorn, clods, stones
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


SCATTER = {
    "flower": [
        ("stubble_a", lambda: stubble(161, (0.12, 0.085, 0.04), (0.46, 0.34, 0.15), 7, 0.3)),
        ("stubble_b", lambda: stubble(162, (0.1, 0.075, 0.04), (0.38, 0.29, 0.14), 10, 0.22, 0.24)),
        ("straw_down", lambda: stubble(163, (0.22, 0.165, 0.075), (0.46, 0.35, 0.16), 6, 0.1, 0.3)),
    ],
    "bush": [
        ("thorn_a", lambda: lb.shrub(171, 12, 0.7, 0.3, 1, (0.04, 0.032, 0.026), (0.09, 0.07, 0.05), bark=(0.06, 0.048, 0.038),
                                     leaf_size=(0.02, 0.05), dead=0.95)),
        ("thorn_b", lambda: lb.shrub(172, 16, 0.45, 0.4, 1, (0.05, 0.04, 0.03), (0.11, 0.09, 0.06), bark=(0.07, 0.055, 0.04),
                                     leaf_size=(0.02, 0.05), dead=0.9)),
    ],
    "pebble": [
        # Dead tufts stand with the pebbles because nothing else shows where no grass grows; the game draws a pebble a
        # seventh of its size or so, hence a tuft as tall as a man here.
        ("tuft_a", lambda: stubble(164, (0.17, 0.125, 0.06), (0.6, 0.45, 0.2), 11, 2.6, 0.9, 0.14)),
        ("clods_a", lambda: clods(181, 4, 0.04, 0.11, (0.05, 0.035, 0.025))),
        ("stones_a", lambda: clods(183, 3, 0.05, 0.1, (0.11, 0.105, 0.1))),
    ],
    "debris": [
        ("stones_b", lambda: clods(184, 4, 0.07, 0.16, (0.12, 0.112, 0.102))),
        ("straw_heap", lambda: stubble(193, (0.24, 0.18, 0.08), (0.5, 0.38, 0.17), 14, 0.07, 0.35)),
    ],
}


# ---------------------------------------------------------------------------------------------------------
# Far scenery: low hills, steps of land, stones of the ancients far off
# ---------------------------------------------------------------------------------------------------------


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


VISTA = [
    ("hills_low", lambda: vista_hills(51, 2900.0, 120.0, 480.0), {"min_distance": 1300, "max_distance": 3000, "count": [2, 2]}),
    ("hills_long", lambda: vista_hills(52, 2100.0, 75.0, 340.0), {"min_distance": 900, "max_distance": 1900, "count": [2, 2]}),
    ("old_stones", lambda: vista_stones(55), {"min_distance": 700, "max_distance": 2600, "count": [2, 3]}),
    ("terraced", lambda: vista_terraced(56), {"min_distance": 800, "max_distance": 1700, "count": [1, 1]}),
    ("escarpment", lambda: vista_escarpment(57), {"min_distance": 1400, "max_distance": 2900, "count": [1, 1]}),
    ("spoil", lambda: vista_spoil(58), {"min_distance": 650, "max_distance": 1500, "count": [1, 2]}),
    ("broken_arch", lambda: vista_arch(62), {"min_distance": 900, "max_distance": 2300, "count": [1, 2]}),
]


# ---------------------------------------------------------------------------------------------------------
# The chest of the sown fields: a map object (mods/core/barren_fields_sowing.gd)
# ---------------------------------------------------------------------------------------------------------

def export_store(materials):
    """A cist of the ancients: four slabs set on edge, half sunk, and a fifth over them that slides up; `body`, `plate`
    and `lid` as the game's map objects have them."""
    os.makedirs(STORE_OUT, exist_ok=True)
    body, lid = lb.Mesh(), lb.Mesh()
    for name in ("body", "plate"):
        materials[name] = lb._material(name, (0.3, 0.28, 0.25), 0.0, False)
    rng = np.random.RandomState(9)

    def slab(m, cx, y0, cz, sx, sy, sz, mat, tint=1.0, cut=0.05):
        rings = [lb.cut_rect(cx - sx / 2, cx + sx / 2, cz - sz / 2, cz + sz / 2, cut, y) for y in (y0, y0 + sy)]
        lb.add_solid(m, lb.chip(lb.prism(rings, 1.15), rng, 0.09, 2), mat, rng, tint)

    for z in (-0.42, 0.42):
        slab(body, 0.0, -0.3, z, 1.72, 1.0, 0.2, "body", 0.95)
    for x in (-0.76, 0.76):
        slab(body, x, -0.3, 0.0, 0.2, 1.06, 1.06, "body", 1.1)
    slab(body, 0.0, 0.0, 0.0, 1.4, 0.3, 0.7, "body", 0.5, 0.02)
    for x in (-0.42, 0.42):
        slab(body, x, 0.14, 0.515, 0.12, 0.34, 0.04, "plate", 1.0, 0.01)
    # the lid's origin is its hinge: at the back edge
    slab(lid, 0.0, 0.0, 0.52, 1.86, 0.2, 1.16, "body", 1.15, 0.12)
    slab(lid, 0.0, 0.19, 0.52, 0.5, 0.03, 0.5, "plate", 1.0, 0.12)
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
                       z + r * math.sin(k * 1.2566 + _) * rng.uniform(0.7, 1.2)), (0.085 * shade, 0.073 * shade, 0.057 * shade)) for k in range(5)]
        high = [m.vert((x + r * 0.55 * math.cos(k * 1.2566 + _ + 0.3), h * rng.uniform(0.7, 1.0),
                        z + r * 0.55 * math.sin(k * 1.2566 + _ + 0.3)), (0.17 * shade, 0.15 * shade, 0.12 * shade)) for k in range(5)]
        top = m.vert((x, h * 1.05, z), (0.22 * shade, 0.196 * shade, 0.16 * shade))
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
    lb.rock_part = boulder
    lb.SCATTER = SCATTER
    lb.VISTA = VISTA
    lb.MEGA_TRIS = 40000
    lb.main()
    if "--only" not in argv:
        export_store(lb.make_materials())
        export_stalks(lb.make_materials())
        export_drifts(lb.make_materials())
        import barren_fields_ruins
        barren_fields_ruins.export_sails(lb.make_materials(), STORE_OUT)


if __name__ == "__main__":
    main()
