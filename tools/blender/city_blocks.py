"""Builds the pieces, the scatter models and the far scenery of the third planet, the last city of the natives: the
one place where somebody still lives.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/city_blocks.py -- --out mods/core/level/native_city

It takes the options of level_blocks.py, and it is level_blocks.py that validates and exports: this file only
brings its own catalogue. The contract is docs/level-blocks.md.

Unlike the other planets the pieces are not scattered by the game's generator: the planet has its own
(mods/core/city_plan.gd), which lays streets, terraces and canals on the 10 m grid and puts these pieces on them.
So a piece here has a flat height field (the generator shapes the ground itself), and some of them belong on one
edge of their block (retaining walls, stairs, the walls of a canal).

The stone is the stone of the ancients' towers: a pale plinth, a dark battered wall, a heavy pale cornice. Warm
light is only in windows and lamps: they are the material `nc_window`, which the game puts out one by one (the
vertex colour of a window is its place in that queue).
"""

import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import level_blocks as lb  # noqa: E402

DEFAULT_OUT = "mods/core/level/native_city"
WINDOW = "nc_window"
# The light a window or a lamp throws on the wall and the ground round it: soft cards the game adds over the picture
# (no real light) and puts out with their window. Vertex colour: red is the window's place in the queue, green how
# bright (1 in the middle, 0 at the rim). They are the piece's `_decor` mesh: no collision.
GLOW = "nc_glow"
# How deep the canals are cut and how high a step of the terraces is: the same numbers as city_plan.gd.
CANAL = 2.0
TIER = 2.0
# Half the clear width of a canal, and the outer face of its wall.
BED = 3.0
QUAY = 4.0
TREAD = 0.7

lb.MATERIALS[WINDOW] = ((0.95, 0.6, 0.24), 1.1, False)
lb.MATERIALS[GLOW] = ((0.95, 0.6, 0.24), 0.2, True)

# Pieces that stand on an edge of their block: the check that their border can be walked does not hold for them.
EDGE = {"nc_wall_t1_a", "nc_wall_t1_b", "nc_wall_t2_a", "nc_stair_t1_a", "nc_stair_t2_a"}


# ---------------------------------------------------------------------------------------------------------
# Weathering: soot under the eaves, dust at the foot; the windows keep their number
# ---------------------------------------------------------------------------------------------------------

def city_weather(m, ground, seed, moss=0.5):
    if m.empty() or "reed" in m.mat or GLOW in m.mat:
        return
    keep = set()
    for face, mat in zip(m.f, m.mat):
        if mat == WINDOW:
            keep.update(face)
    xs = np.array([v[0] for v in m.v])
    ys = np.array([v[1] for v in m.v])
    zs = np.array([v[2] for v in m.v])
    broad = lb.value_noise(seed, xs, zs, 4.0) * 0.5 + lb.value_noise(seed + 1, xs + ys * 0.7, zs - ys, 1.5) * 0.5
    fine = lb.value_noise(seed + 2, xs * 1.3 + ys, zs * 1.3, 0.5)
    for i, (x, y, z) in enumerate(m.v):
        if i in keep:
            continue
        k = 0.8 + 0.15 * float(broad[i]) + 0.07 * float(fine[i])
        r, g, b = (c * k for c in m.col[i])
        foot = math.exp(-max(y - ground(x, z), 0.0) / 0.55)  # dust and damp where the wall meets the street
        r, g, b = r * (1 - 0.3 * foot), g * (1 - 0.29 * foot), b * (1 - 0.25 * foot)
        m.col[i] = (min(r, 1.0), min(g, 1.0), min(b, 1.0))


# ---------------------------------------------------------------------------------------------------------
# Parts
# ---------------------------------------------------------------------------------------------------------

SIDES = ((0, -1), (1, 0), (0, 1), (-1, 0))  # outward directions (x, z): front, right, back, left


def quad_on(m, cx, cz, hx, hz, side, u, y0, y1, width, inset, mat, col=(1.0, 1.0, 1.0), tint=1.0, thick=0.06):
    """A thin plate on a face of the rectangle (cx, cz, hx, hz): `side` of SIDES, `u` along the face, between the
    heights y0 and y1, its front `inset` metres inside the rectangle."""
    dx, dz = SIDES[side]
    ex, ez = -dz, dx
    reach = (hz if dz else hx) - inset
    x, z = cx + dx * reach + ex * u, cz + dz * reach + ez * u
    pts = []
    for y in (y0, y1):
        ring = [(x + ex * a - dx * b, y, z + ez * a - dz * b)
                for a, b in ((-width / 2, 0.0), (width / 2, 0.0), (width / 2, thick), (-width / 2, thick))]
        pts.append(ring)
    centre = (x - dx * thick / 2, (y0 + y1) / 2, z - dz * thick / 2)
    lo = [m.vert(p, col) for p in pts[0]]
    hi = [m.vert(p, col) for p in pts[1]]
    for k in range(4):
        k2 = (k + 1) % 4
        m.tri(lo[k], hi[k], hi[k2], mat, tint, centre)
        m.tri(lo[k], hi[k2], lo[k2], mat, tint, centre)
    m.quad(hi[0], hi[1], hi[2], hi[3], mat, tint, centre)
    m.quad(lo[0], lo[1], lo[2], lo[3], mat, tint, centre)


def fan(p, centre, rim, at, strength=1.0):
    """A soft patch of light: `strength` in the middle, nothing at the rim."""
    m = p.decor
    for k in range(len(rim)):
        a, b = rim[k], rim[(k + 1) % len(rim)]
        ids = [m.vert(centre, (at, strength, 0.0)), m.vert(a, (at, 0.0, 0.0)), m.vert(b, (at, 0.0, 0.0))]
        m.tri(*ids, GLOW, 1.0, (centre[0], centre[1] - 1.0, centre[2]))


def glow_floor(p, x, y, z, rx, rz, at, strength=1.0, sides=10):
    rim = [(x + rx * math.cos(a), y, z + rz * math.sin(a)) for a in np.linspace(0, 2 * math.pi, sides, endpoint=False)]
    fan(p, (x, y, z), rim, at, strength)


def glow_round(p, x, y, z, r, at, strength=1.0):
    """The air round a lamp: two upright discs across each other (the game hides the one seen edge on)."""
    for ex, ez in ((1.0, 0.0), (0.0, 1.0)):
        rim = [(x + ex * r * math.cos(a), y + r * math.sin(a), z + ez * r * math.cos(a))
               for a in np.linspace(0, 2 * math.pi, 10, endpoint=False)]
        fan(p, (x, y, z), rim, at, strength)


def glow_window(p, part, side, u, y, at, strength=1.0):
    """The wall round a window of a mass, and the ground under it when it is near enough."""
    cx, cz, hx, hz, y0, y1, plinth, cornice, batter = part
    dx, dz = SIDES[side]
    ex, ez = -dz, dx
    reach = hz if dz else hx

    def on_wall(a, b):
        b = min(max(b, y0 + plinth + 0.1), y1 - cornice - 0.04)
        out = reach - inset_at(part, b) + 0.09
        return (cx + dx * out + ex * a, b, cz + dz * out + ez * a)

    rim = [on_wall(u + 1.15 * math.cos(t), y + 1.25 * math.sin(t)) for t in np.linspace(0, 2 * math.pi, 10, endpoint=False)]
    fan(p, on_wall(u, y), rim, at, strength * 0.8)
    if y - y0 > 2.2:
        return
    # The pool before the wall: from its foot outwards.
    def floor(a, out):
        return (cx + dx * out + ex * a, y0 + 0.045, cz + dz * out + ez * a)

    centre = floor(u, reach + 0.75)
    rim = [(floor(u + 2.0 * math.cos(t), reach + 0.1 + 2.4 * math.sin(t)), 0.0)
           for t in np.linspace(0, math.pi, 7)]
    rim.append((floor(u, reach), 0.75))  # the foot of the wall under the window is lit too
    m = p.decor
    for k in range(len(rim)):
        (a, sa), (b, sb) = rim[k], rim[(k + 1) % len(rim)]
        ids = [m.vert(centre, (at, strength, 0.0)), m.vert(a, (at, strength * sa, 0.0)), m.vert(b, (at, strength * sb, 0.0))]
        m.tri(*ids, GLOW, 1.0, (centre[0], centre[1] - 1.0, centre[2]))


def window(p, cx, cz, hx, hz, side, u, y, inset, w=0.46, h=0.82, late=None, frame=True, part=None):
    """A window: a warm pane with a pale sill and lintel. `late` (0..1): the later it goes dark the smaller."""
    own = lb.look_rng(cx, cz, side, u, y)
    at = float(own.uniform(0.0, 1.0)) if late is None else late
    quad_on(p.solid, cx, cz, hx, hz, side, u, y, y + h, w, inset - 0.035, WINDOW, (at, at, at))
    if part is not None:
        glow_window(p, part, side, u, y + h / 2, at)
    if frame:
        quad_on(p.solid, cx, cz, hx, hz, side, u, y - 0.12, y, w + 0.2, inset - 0.075, "native_stone",
                tint=lb.TONE_EDGE, thick=0.1)
        quad_on(p.solid, cx, cz, hx, hz, side, u, y + h, y + h + 0.14, w + 0.14, inset - 0.06, "native_stone",
                tint=lb.TONE_MID, thick=0.09)


def door(p, cx, cz, hx, hz, side, u, inset, lit=True, base=0.0, part=None):
    quad_on(p.solid, cx, cz, hx, hz, side, u, base, base + 2.05, 1.15, inset - 0.03, "native_metal", tint=0.45)
    quad_on(p.solid, cx, cz, hx, hz, side, u, base + 2.05, base + 2.35, 1.55, inset - 0.12, "native_stone",
            tint=lb.TONE_EDGE, thick=0.14)
    for a in (-0.68, 0.68):
        quad_on(p.solid, cx, cz, hx, hz, side, u + a, base, base + 2.05, 0.22, inset - 0.08, "native_stone",
                tint=lb.TONE_MID, thick=0.1)
    if lit:  # a small pane over the door: it stays lit the longest
        quad_on(p.solid, cx, cz, hx, hz, side, u, base + 2.45, base + 2.68, 0.5, inset - 0.04, WINDOW, (0.04, 0.04, 0.04))
        if part is not None:
            glow_window(p, part, side, u, base + 1.9, 0.04, 0.8)


def mass(p, cx, cz, sx, sz, y1, y0=0.0, collide=True, batter=0.2, plinth=0.45, cornice=0.36, tone=lb.TONE_MID):
    """One volume of a house: a pale plinth, a wall that leans in as it rises, a heavy pale cornice and a flat
    roof. Its box is the walkable roof."""
    box = [round(v, 3) for v in (cx, (y0 + y1) / 2 - 0.025, cz, sx, y1 - y0 + 0.05, sz)]
    if collide:
        p.boxes.append(box)
    own = lb.look_rng(cx, cz, sx, sz, y1)
    hx, hz = sx / 2, sz / 2

    def ring(y, e):
        return lb.cut_rect(cx - hx + e, cx + hx - e, cz - hz + e, cz + hz - e, min(0.1 * min(sx, sz), 0.34), y)

    base = y0 - 0.05
    lb.loft(p.solid, [ring(base, 0.0), ring(y0 + plinth, 0.0), ring(y0 + plinth + 0.08, 0.1),
                      ring(y1 - cornice - 0.08, 0.1 + batter), ring(y1 - cornice, 0.02), ring(y1 - 0.07, 0.0),
                      ring(y1, 0.07)], "native_stone", own,
            tones=(tone, lb.TONE_EDGE, lb.TONE_DARK * 1.05, lb.TONE_DARK, lb.TONE_EDGE, lb.TONE_EDGE), top=tone)
    return (cx, cz, hx, hz, y0, y1, plinth, cornice, batter)


def inset_at(part, y):
    """How far the wall of a mass stands inside its box at the height y."""
    cx, cz, hx, hz, y0, y1, plinth, cornice, batter = part
    a, b = y0 + plinth + 0.08, y1 - cornice - 0.08
    t = min(max((y - a) / max(b - a, 0.1), 0.0), 1.0)
    return 0.1 + batter * t


def fenestrate(p, part, seed, sides=(0, 1, 2, 3), doors=(), storey=2.0, spacing=1.85, density=0.72):
    """Windows in rows up the walls of a mass, with a door on each side named in `doors`."""
    cx, cz, hx, hz, y0, y1, plinth, cornice, batter = part
    rng = np.random.RandomState(seed)
    for side in sides:
        length = (hx if SIDES[side][1] else hz) * 2.0
        n = int((length - 1.2) / spacing)
        if n < 1:
            continue
        spots = [(i - (n - 1) / 2) * spacing for i in range(n)]
        door_u = None
        if side in doors:
            door_u = spots[int(rng.randint(n))]
            door(p, cx, cz, hx, hz, side, door_u, inset_at(part, y0 + 1.0), base=y0, part=part)
        y = y0 + 1.15
        while y + 0.9 < y1 - cornice - 0.15:
            for u in spots:
                if door_u is not None and y < y0 + 2.8 and abs(u - door_u) < 1.3:
                    continue
                if rng.uniform() < density:
                    window(p, cx, cz, hx, hz, side, u, y, inset_at(part, y + 0.8), part=part)
            y += storey


def pot(p, x, z, base, r=0.3, h=0.6):
    """A jar: somebody stored water here."""
    m = p.aerial
    lb.frustum(m, x, z, base, base + h * 0.7, r * 0.7, r, 7, "native_metal", bottom=True)
    lb.frustum(m, x, z, base + h * 0.7, base + h, r, r * 0.55, 7, "native_metal", bottom=True, tint=1.3)


def roof_block(p, x, z, base, sx=0.9, sz=0.9, h=0.7):
    """A vent or a chest on a roof: cover, and a broken skyline."""
    p.solid_box(x, z, sx, sz, base - 0.05, base + h, "native_stone", bevel=0.08)


def horn_spire(p, x, z, base, height, half, seed):
    """The crown of the ancients, small: slabs that close over a roof, as on their towers."""
    lb.shards(p.aerial, x, z, base - 0.1, base + height, half, half * 0.55, seed, count=4, glow=False,
              rot=math.pi / 4)


def lantern_glass(p, x, z, y, r, h, at=0.05, floor=None, pool=2.8):
    """A hanging lamp of glass in a metal cage; it goes dark late. `floor`: the ground it lights, `pool` metres round."""
    m = p.aerial
    glow_round(p, x, y + h * 0.5, z, r * 3.6, at, 0.9)
    if floor is not None:
        glow_floor(p, x, floor + 0.05, z, pool, pool, at)
    ring = lambda yy, rr: [(x + rr * math.cos(a), yy, z + rr * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 6, endpoint=False)]
    ids0 = [m.vert(q, (at, at, at)) for q in ring(y, r * 0.6)]
    ids1 = [m.vert(q, (at, at, at)) for q in ring(y + h * 0.5, r)]
    ids2 = [m.vert(q, (at, at, at)) for q in ring(y + h, r * 0.45)]
    centre = (x, y + h * 0.5, z)
    for low, high in ((ids0, ids1), (ids1, ids2)):
        for k in range(6):
            m.quad(low[k], high[k], high[(k + 1) % 6], low[(k + 1) % 6], WINDOW, 1.0, centre)
    lb.frustum(m, x, z, y - 0.1, y, r * 0.4, r * 0.62, 6, "native_metal", bottom=True)
    lb.frustum(m, x, z, y + h, y + h + 0.22, r * 0.85, r * 0.2, 6, "native_metal", bottom=True)


def roof_slab(p, x, y, z, sx, sy, sz, mat="native_stone", tint=1.05, bevel=0.1):
    """A slab overhead: it collides and is drawn, but it is not ground (a box with `false` in blocks.json). Kept
    apart from the boxes while level_blocks checks the piece, and drawn among the things above their reach."""
    box = [round(v, 3) for v in (x, y, z, sx, sy, sz)]
    if not hasattr(p, "roofs"):
        p.roofs = []
    p.roofs.append(box)
    lb.box_part(p.aerial, box, mat, bevel, p.rng, tint)


def lamp_post(p, x, z, base=0.0, height=3.4, at=0.05):
    p.solid_box(x, z, 0.34, 0.34, base - 0.05, base + height, "native_metal")
    lantern_glass(p, x, z, base + height + 0.1, 0.24, 0.42, at, floor=base, pool=3.4)


def dead_tree(p, x, z, seed, height=4.6):
    """A tree somebody watered until last week."""
    rng = np.random.RandomState(seed)
    m = p.aerial
    p.solid_box(x, z, 0.44, 0.44, -0.05, 1.6, "native_metal")
    trunk = [(x, 1.4, z), (x + 0.12, height * 0.55, z - 0.08), (x - 0.05, height * 0.72, z + 0.05)]
    lb.sweep(m, trunk, [0.2, 0.15, 0.11], 6, "native_metal", rng=rng)
    for k in range(5):
        a = k * 1.35 + rng.uniform(0, 0.6)
        start = trunk[1] if k < 2 else trunk[2]
        mid = (start[0] + 0.75 * math.cos(a), start[1] + rng.uniform(0.3, 0.9), start[2] + 0.75 * math.sin(a))
        end = (start[0] + 1.6 * math.cos(a), mid[1] + rng.uniform(0.2, 0.9), start[2] + 1.6 * math.sin(a))
        lb.sweep(m, [start, mid, end], [0.1, 0.06, 0.015], 4, "native_metal", rng=rng)


def flight_up(p, x0, x1, z_low, direction, top, base=0.0):
    """Steps between x0 and x1 that climb along z from z_low (the foot) to a floor `top` high; `direction` is the
    sign of z they climb towards. Returns the z of the head of the flight."""
    n = max(int(round((top - base) / lb.MAX_STEP)) - 1, 1)
    for i in range(1, n + 1):
        z = z_low + direction * (i - 0.5) * TREAD
        p.solid_box((x0 + x1) / 2, z, x1 - x0, TREAD, base - 0.05, base + lb.MAX_STEP * i, "native_stone", bevel=0.04)
    return z_low + direction * n * TREAD


def flat(f, p):
    return np.zeros((f.nz, f.nx))


def built(fn):
    """A piece builder of this planet: the ground stays flat, the generator of the planet shapes it."""
    def build(f, p):
        fn(p)
        return flat(f, p)
    return build


# ---------------------------------------------------------------------------------------------------------
# Houses
# ---------------------------------------------------------------------------------------------------------

def house_low(seed):
    """One storey with a stair along its side up to the roof."""
    def make(p):
        part = mass(p, -0.9, 0.0, 6.2, 7.6, 3.5)
        fenestrate(p, part, seed, sides=(0, 2, 3), doors=(3,))
        flight_up(p, 2.2, 3.9, 3.8, -1, 3.5)
        roof_block(p, -2.6, -2.4, 3.5)
        roof_block(p, -2.9, 2.5, 3.5, 0.7, 0.7, 0.45)
        for k, (x, z) in enumerate(((0.9, 2.9), (1.3, 2.3))):
            pot(p, x, z, 3.5, 0.26 + 0.05 * k, 0.55)
        pot(p, 2.9, -3.4, 0.0, 0.42, 0.85)
        p.lookouts.append((-0.9, 0.0, 3.5))
    return built(make)


def house_tall(seed):
    """Two storeys under a small crown of the ancients."""
    def make(p):
        part = mass(p, 0.0, 0.2, 6.8, 6.8, 5.6)
        fenestrate(p, part, seed, doors=(0,), density=0.66)
        horn_spire(p, 0.0, 0.2, 5.6, 4.4, 1.35, seed + 3)
        for x, z in ((-3.4, -3.6), (3.4, -3.6)):
            p.solid_box(x, z, 0.7, 0.7, -0.05, 2.6, "native_stone", bevel=0.08)
            lantern_glass(p, x, z, 2.75, 0.2, 0.36, 0.3, floor=0.0, pool=2.2)
    return built(make)


def house_split(seed):
    """A tall back and a low front with a stair to its roof."""
    def make(p):
        back = mass(p, -2.2, 0.0, 3.6, 7.8, 6.2)
        fenestrate(p, back, seed, sides=(0, 2, 3), doors=(), density=0.6)
        front = mass(p, 1.0, -0.9, 2.8, 6.0, 3.0, batter=0.1)
        fenestrate(p, front, seed + 1, sides=(0, 1), doors=(1,))
        flight_up(p, 2.4, 3.9, 3.9, -1, 3.0)
        # the windows of the tall part that look down on the low roof
        for u in (-1.9, 0.0, 1.9):
            window(p, -2.2, 0.0, 1.8, 3.9, 1, u, 4.2, inset_at(back, 5.0), part=back)
        roof_block(p, 0.4, -3.0, 3.0, 0.8, 0.8, 0.55)
        horn_spire(p, -2.2, 1.8, 6.2, 2.6, 0.7, seed + 5)
        p.lookouts.append((1.0, -0.9, 3.0))
    return built(make)


def house_arcade(seed):
    """A house with a deep porch: under it no light from a tower finds anybody."""
    def make(p):
        part = mass(p, -0.2, 1.8, 7.6, 4.0, 4.0)
        fenestrate(p, part, seed, sides=(1, 2, 3), doors=(), density=0.7)
        door(p, -0.2, 1.8, 3.8, 2.0, 0, 0.4, inset_at(part, 1.0), part=part)
        for u in (-2.2, 2.4):
            window(p, -0.2, 1.8, 3.8, 2.0, 0, u, 1.1, inset_at(part, 1.9), part=part)
        # the porch: a slab overhead (a roof, not ground) on four posts
        roof_slab(p, -0.2, 3.02, -1.8, 7.6, 0.3, 3.2)
        for x in (-3.7, -1.3, 1.3, 3.3):
            p.solid_box(x, -3.15, 0.45, 0.45, -0.05, 2.9, "native_stone", bevel=0.05)
        lantern_glass(p, -0.2, -1.8, 2.28, 0.2, 0.36, 0.1, floor=0.0, pool=3.0)
        pot(p, -3.1, -0.6, 0.0, 0.34, 0.7)
        pot(p, -2.55, -0.55, 0.0, 0.25, 0.5)
    return built(make)


def house_row(seed):
    """A long house: its roof is a road above the lanes."""
    def make(p):
        part = mass(p, -0.9, 0.0, 6.0, 17.6, 3.5)
        fenestrate(p, part, seed, sides=(0, 1, 2, 3), doors=(3, 1), density=0.66)
        flight_up(p, 2.1, 3.8, 5.4, -1, 3.5)
        for z, sx in ((-6.4, 1.1), (-1.8, 0.7), (6.8, 0.9)):
            roof_block(p, -2.6, z, 3.5, sx, 0.8, 0.65)
        # a higher room at one end, a step and a jump above the roof
        room = mass(p, -0.9, -6.4, 4.4, 4.0, 5.0, y0=3.5, batter=0.08, plinth=0.2, cornice=0.24)
        fenestrate(p, room, seed + 9, sides=(1, 2, 3), density=0.8, spacing=1.6)
        p.solid_box(1.75, -4.9, 0.8, 0.9, 3.45, 4.25, "native_stone", bevel=0.05)
        pot(p, 1.6, 7.6, 3.5)
        p.lookouts.append((-0.9, 2.0, 3.5))
    return built(make)


def house_row_b(seed):
    """Three rooms in a line, each a little higher than the last."""
    def make(p):
        for k, (z, h) in enumerate(((5.8, 3.0), (0.0, 4.0), (-5.8, 5.0))):
            part = mass(p, -0.8 + 0.25 * k, z, 6.2 - 0.3 * k, 5.8, h)
            fenestrate(p, part, seed + k, sides=(1, 3) if k != 2 else (0, 1, 3), doors=(3,) if k != 1 else (), density=0.68)
        flight_up(p, 2.3, 3.9, 8.6, -1, 3.0)
        horn_spire(p, -0.3, -5.8, 5.0, 3.0, 0.8, seed + 7)
        pot(p, -2.8, 7.4, 3.0, 0.32, 0.62)
        p.lookouts.append((-0.8, 5.8, 3.0))
    return built(make)


def house_court(seed):
    """Four wings round a yard with a gate: the roofs make a ring to run."""
    def make(p):
        top = 3.5
        wings = ((0.0, -6.6, 17.6, 4.4), (-6.6, 0.0, 4.4, 8.8), (6.6, 0.0, 4.4, 8.8))
        for k, (x, z, sx, sz) in enumerate(wings):
            part = mass(p, x, z, sx, sz, top)
            outer = (0,) if k == 0 else ((3,) if k == 1 else (1,))
            inner = (2,) if k == 0 else ((1,) if k == 1 else (3,))
            fenestrate(p, part, seed + k, sides=outer + inner, doors=inner, density=0.7)
        for k, x in enumerate((-5.6, 5.6)):  # the two halves of the gate wing
            part = mass(p, x, 6.6, 6.4, 4.4, top)
            fenestrate(p, part, seed + 7 + k, sides=(0, 2) + ((3,) if k == 0 else (1,)), doors=(0,) if k == 0 else (), density=0.7)
        # the lintel over the gate: overhead, the yard opens under it
        roof_slab(p, 0.0, top - 0.2, 6.6, 4.8, 0.4, 3.2, bevel=0.08)
        lantern_glass(p, 0.0, 6.6, top - 1.0, 0.22, 0.4, 0.02, floor=0.0, pool=3.2)
        flight_up(p, -4.4, -2.8, 2.4, -1, top)
        flight_up(p, 2.8, 4.4, -2.0, 1, top)
        dead_tree(p, 1.0, -0.6, seed)
        p.solid_box(-1.2, 0.6, 1.7, 1.7, -0.05, 0.7, "native_stone", bevel=0.12)
        horn_spire(p, -6.6, -6.6, top, 3.6, 1.0, seed + 11)
        for x, z in ((6.4, -5.6), (-7.2, 3.0), (5.0, 7.4)):
            pot(p, x, z, top, 0.3, 0.6)
        p.lookouts.append((0.0, -6.6, top))
    return built(make)


def hall(seed):
    """The house of their gathering: a plinth, a colonnade and a great crown. The lamps inside still burn."""
    def make(p):
        base = 1.5
        lb.ribbed_box(p, 0.0, 0.0, 22.0, 22.0, -0.05, base, "native_stone", ribs=4, seams=False)
        for side in range(4):
            dx, dz = SIDES[side]
            lb.stairs(p, dx * 11.0, dz * 11.0, (dx, dz), 2, 0.9, 7.0)
        for i in (-9.0, -3.2, 3.2, 9.0):
            for x, z in ((i, -9.0), (i, 9.0), (-9.0, i), (9.0, i)):
                lb.column(p, x, z, 1.1, base, 7.4, glow=False)
        roof_slab(p, 0.0, 7.9, 0.0, 21.0, 1.0, 21.0, bevel=0.2)
        core = mass(p, 0.0, 0.0, 9.0, 9.0, 7.4, y0=base, batter=0.45, plinth=0.6, cornice=0.5)
        fenestrate(p, core, seed, doors=(0, 2), storey=2.2, density=0.85)
        # the upper storey stands on the roof slab, above what is collided by boxes
        ground_mesh, p.solid = p.solid, p.aerial
        upper = mass(p, 0.0, 0.0, 13.0, 13.0, 12.0, y0=8.4, collide=False, batter=0.5, cornice=0.7)
        fenestrate(p, upper, seed + 2, density=0.55, spacing=2.4, storey=2.4)
        p.solid = ground_mesh
        lb.shards(p.aerial, 0.0, 0.0, 11.9, 25.0, 4.6, 2.2, seed + 4, count=4, glow=False, rot=math.pi / 4)
        lantern_glass(p, 0.0, 0.0, 15.0, 1.0, 1.7, 0.0)
        for x in (-6.4, 6.4):
            for z in (-6.4, 6.4):
                lantern_glass(p, x, z, 6.0, 0.34, 0.6, 0.12, floor=1.5, pool=3.6)
        p.lookouts.append((6.0, 0.0, base))
    return built(make)


# ---------------------------------------------------------------------------------------------------------
# Yards and courtyards
# ---------------------------------------------------------------------------------------------------------

def low_wall(p, x, z, sx, sz, h=1.1):
    p.solid_box(x, z, sx, sz, -0.05, h, "native_stone", bevel=0.07)


def yard_well(seed):
    def make(p):
        rim = 0.8
        for x, z, sx, sz in ((0.0, -1.0, 2.6, 0.5), (0.0, 1.0, 2.6, 0.5), (-1.05, 0.0, 0.5, 1.5), (1.05, 0.0, 0.5, 1.5)):
            low_wall(p, x, z, sx, sz, rim)
        m = p.aerial
        for x in (-1.3, 1.3):
            lb.sweep(m, [(x, 0.7, 0.0), (x * 0.9, 2.7, 0.0)], [0.13, 0.11], 6, "native_metal")
        lb.sweep(m, [(-1.35, 2.7, 0.0), (1.35, 2.7, 0.0)], [0.12, 0.12], 6, "native_metal")
        lb.cable(m, (0.2, 2.65, 0.0), (0.2, 1.4, 0.0), 0.0, 0.03, 3)
        lb.frustum(m, 0.2, 0.0, 1.0, 1.42, 0.2, 0.28, 7, "native_metal", bottom=True)
        low_wall(p, -3.4, -2.0, 0.6, 3.6)
        low_wall(p, 2.0, 3.6, 3.6, 0.6)
        lamp_post(p, 3.4, -3.3, at=0.2)
        pot(p, -2.7, 2.8, 0.0, 0.45, 0.9)
        pot(p, -2.0, 3.3, 0.0, 0.3, 0.6)
    return built(make)


def yard_market(seed):
    """Stalls under their awnings: left as they were."""
    def make(p):
        for k, (x, z, w) in enumerate(((-2.1, -2.3, 3.4), (2.3, 1.9, 3.0))):
            roof_slab(p, x, 2.65, z, w, 0.16, 2.4, "native_metal", 0.8, 0.05)
            for dx in (-w / 2 + 0.15, w / 2 - 0.15):
                for dz in (-1.0, 1.0):
                    p.solid_box(x + dx, z + dz, 0.18, 0.18, -0.05, 2.6, "native_metal")
            p.solid_box(x, z + 0.5, w - 0.5, 0.8, -0.05, 0.9, "native_stone", bevel=0.06)
            for i in range(4):
                pot(p, x - w / 2 + 0.6 + i * (w - 1.2) / 3, z + 0.5, 0.9, 0.16 + 0.03 * (i % 2), 0.36)
            lantern_glass(p, x, z - 0.4, 2.05, 0.15, 0.28, 0.45 + 0.3 * k, floor=0.0, pool=2.4)
        for x, z, s in ((2.6, -2.9, 1.0), (3.3, -2.1, 0.7), (-3.0, 2.6, 1.1), (-2.0, 3.2, 0.7)):
            p.solid_box(x, z, s, s, -0.05, s * 0.8, "native_stone", bevel=0.08)
    return built(make)


def yard_shrine(seed):
    """A small standing stone of the ancients, with their lamps round its foot."""
    def make(p):
        p.solid_box(0.0, 0.0, 4.6, 4.6, -0.05, 0.5, "native_stone", bevel=0.14)
        p.solid_box(0.0, 0.0, 3.0, 3.0, 0.45, 1.0, "native_stone", bevel=0.1)
        p.solid_box(0.0, 0.0, 1.5, 1.5, 0.95, 2.6, "native_stone", bevel=0.1)
        lb.shards(p.aerial, 0.0, 0.0, 2.5, 8.4, 0.75, 0.3, seed, count=4, glow=False, rot=math.pi / 4)
        for k, (x, z) in enumerate(((-1.85, -1.85), (1.85, -1.85), (-1.85, 1.85), (1.85, 1.85))):
            lantern_glass(p, x, z, 0.6, 0.13, 0.24, 0.02 + 0.05 * k, floor=0.0, pool=1.6)
        low_wall(p, -3.6, 0.0, 0.6, 4.0, 0.9)
        low_wall(p, 3.6, 0.0, 0.6, 4.0, 0.9)
    return built(make)


def yard_tree(seed):
    def make(p):
        for x, z, sx, sz in ((0.0, -1.6, 3.8, 0.6), (0.0, 1.6, 3.8, 0.6), (-1.6, 0.0, 0.6, 2.6), (1.6, 0.0, 0.6, 2.6)):
            low_wall(p, x, z, sx, sz, 0.55)
        dead_tree(p, 0.0, 0.0, seed, 5.4)
        low_wall(p, -3.2, 3.3, 1.6, 0.7, 0.6)  # a bench
        low_wall(p, 3.2, -3.3, 1.6, 0.7, 0.6)
        lamp_post(p, -3.5, -3.5, at=0.55)
        # washing left on a line
        m = p.aerial
        lb.cable(m, (-3.5, 3.1, -3.5), (3.5, 3.0, -0.5), 0.35, 0.025, 8)
        p.solid_box(3.5, -0.5, 0.22, 0.22, -0.05, 3.05, "native_metal")
    return built(make)


def street_lamp(seed):
    def make(p):
        lamp_post(p, -3.5, -3.5, at=0.1 + 0.2 * (seed % 3))
    return built(make)


def watch(seed):
    """A watchtower at a street corner: the lamp the game hangs on it sweeps the streets."""
    def make(p):
        x, z = -2.0, -2.0
        p.solid_box(x, z, 4.0, 4.0, -0.05, 1.4, "native_stone", bevel=0.16)
        p.solid_box(x, z, 3.0, 3.0, 1.35, 6.4, "native_stone", bevel=0.14)
        p.solid_box(x, z, 2.2, 2.2, 6.35, 11.0, "native_stone", bevel=0.12)
        p.solid_box(x, z, 3.0, 3.0, 10.95, 11.7, "native_stone", bevel=0.14)
        m = p.aerial
        for k in range(4):  # the horns round the lamp
            a = math.pi / 4 + k * math.pi / 2
            pts = [(x + r * math.cos(a), y, z + r * math.sin(a)) for r, y in ((1.85, 11.6), (2.2, 13.2), (1.6, 14.8), (0.75, 15.6))]
            lb.sweep(m, pts, [0.24, 0.2, 0.14, 0.05], 5, "native_stone", tint=0.85)
        window(p, x, z, 1.5, 1.5, 0, 0.0, 3.2, 0.16, late=0.02)
        window(p, x, z, 1.1, 1.1, 0, 0.0, 8.4, 0.12, 0.36, 0.7, late=0.02)
        door(p, x, z, 1.5, 1.5, 1, 0.0, 0.1, lit=False, base=1.4)
        low_wall(p, 2.6, -3.3, 2.6, 0.7, 1.1)
        low_wall(p, -3.3, 2.6, 0.7, 2.6, 1.1)
    return built(make)


def square_pylon(seed):
    """A great lamp of the square: the last thing lit."""
    def make(p):
        p.solid_box(0.0, 0.0, 4.4, 4.4, -0.05, 0.9, "native_stone", bevel=0.16)
        p.solid_box(0.0, 0.0, 2.8, 2.8, 0.85, 2.4, "native_stone", bevel=0.14)
        p.solid_box(0.0, 0.0, 1.6, 1.6, 2.35, 7.0, "native_stone", bevel=0.12)
        lb.shards(p.aerial, 0.0, 0.0, 6.9, 11.0, 1.1, 0.7, seed, count=4, glow=False)
        lantern_glass(p, 0.0, 0.0, 11.0, 0.95, 1.6, 0.0)
        glow_floor(p, 0.0, 0.06, 0.0, 8.5, 8.5, 0.0, 0.9, 16)
        m = p.aerial
        for k in range(4):
            a = k * math.pi / 2
            pts = [(r * math.cos(a), y, r * math.sin(a)) for r, y in ((0.9, 10.2), (1.5, 11.4), (1.2, 12.8), (0.4, 13.6))]
            lb.sweep(m, pts, [0.2, 0.17, 0.12, 0.05], 5, "native_metal")
    return built(make)


# ---------------------------------------------------------------------------------------------------------
# Terraces: retaining walls and stairs on the -Z edge of a block
# ---------------------------------------------------------------------------------------------------------

def retaining(seed, height, niches):
    def make(p):
        rng = np.random.RandomState(seed)
        p.solid_box(0.0, -4.5, 10.0, 1.0, -0.05, height, "native_stone")
        for x in (-4.4, 0.0, 4.4):  # buttresses, their feet on the street side of the wall
            quad_on(p.solid, 0.0, -4.5, 5.0, 0.5, 0, x, 0.0, height - 0.35, 0.85, -0.04, "native_stone",
                    tint=lb.TONE_EDGE if x == 0.0 else lb.TONE_MID, thick=0.06)
        quad_on(p.solid, 0.0, -4.5, 5.0, 0.5, 0, 0.0, height - 0.32, height - 0.04, 9.9, -0.045, "native_stone",
                tint=lb.TONE_EDGE, thick=0.06)
        for k, x in enumerate(niches):
            at = float(rng.uniform(0.1, 0.9))
            quad_on(p.solid, 0.0, -4.5, 5.0, 0.5, 0, x, height * 0.28, height * 0.28 + 0.62, 0.42, -0.048, WINDOW,
                    (at, at, at), thick=0.05)
            glow_floor(p, x, 0.05, -5.75, 1.6, 1.4, at, 0.8)
            quad_on(p.solid, 0.0, -4.5, 5.0, 0.5, 0, x, height * 0.28 + 0.62, height * 0.28 + 0.78, 0.66, -0.05,
                    "native_stone", tint=lb.TONE_DARK, thick=0.08)
    return built(make)


def stair_cut(seed, height):
    """A flight cut into a terrace: the generator lowers the ground under it to the street."""
    def make(p):
        n = int(round(height / lb.MAX_STEP)) - 1
        for i in range(1, n + 1):
            p.solid_box(0.0, -5.0 + (i - 0.5) * TREAD, 4.0, TREAD, -0.05, lb.MAX_STEP * i, "native_stone", bevel=0.04)
        head = -5.0 + n * TREAD
        p.solid_box(0.0, head + 0.5, 4.0, 1.0, -0.05, height, "native_stone")
        for side in (-1, 1):
            length = n * TREAD + 1.0
            p.solid_box(side * 2.5, -5.0 + length / 2, 1.0, length, -0.05, height, "native_stone", bevel=0.05)
            lantern_glass(p, side * 2.5, -4.55, height + 0.32, 0.16, 0.3, 0.35, floor=0.0, pool=2.0)
        p.lookouts.append((0.0, head + 0.5, height))
    return built(make)


# ---------------------------------------------------------------------------------------------------------
# Canals: the channel runs along z through the middle of the block
# ---------------------------------------------------------------------------------------------------------

def canal_walls(p, seed, z0=-5.0, z1=5.0):
    rng = np.random.RandomState(seed)
    for side in (-1, 1):
        x = side * (BED + QUAY) / 2
        p.solid_box(x, (z0 + z1) / 2, QUAY - BED, z1 - z0, -CANAL - 0.05, 0.0, "native_stone")
        # drains: dark mouths low in the wall
        for z in (-2.6, 2.4):
            quad_on(p.solid, x, 0.0, (QUAY - BED) / 2, 5.0, 3 if side > 0 else 1, z * side + float(rng.uniform(-0.4, 0.4)),
                    -CANAL + 0.15, -CANAL + 0.75, 0.8, -0.03, "native_metal", tint=0.35, thick=0.05)


def canal_wall(seed):
    def make(p):
        canal_walls(p, seed)
        rng = np.random.RandomState(seed + 1)
        for _ in range(4):
            x, z = float(rng.uniform(-2.2, 2.2)), float(rng.uniform(-4.2, 4.2))
            s = float(rng.uniform(0.25, 0.6))
            p.solid_box(x, z, s, s, -CANAL - 0.05, -CANAL + s * 0.5, "native_stone", bevel=0.05, worn=True)
    return built(make)


def canal_stair(seed):
    def make(p):
        canal_walls(p, seed)
        n = int(round(CANAL / lb.MAX_STEP)) - 1
        for i in range(n):
            top = -lb.MAX_STEP * (i + 1)
            z = -1.6 + i * 0.85
            p.solid_box(BED - 0.9, z, 1.8, 0.85, -CANAL - 0.05, top, "native_stone", bevel=0.04)
        p.solid_box(-BED + 0.5, 3.2, 1.0, 1.0, -CANAL - 0.05, -1.2, "native_stone", bevel=0.08)
    return built(make)


def bridge(seed):
    """A bridge across the canal: a heavy deck on a solid pier with a blind arch."""
    def make(p):
        canal_walls(p, seed)
        p.solid_box(0.0, 0.0, 2.0 * BED, 5.0, -CANAL - 0.05, -0.35, "native_stone", bevel=0.1)
        p.solid_box(0.0, 0.0, 2.0 * QUAY, 6.0, -0.36, 0.0, "native_stone")
        for side in (0, 2):
            quad_on(p.solid, 0.0, 0.0, BED, 2.5, side, 0.0, -CANAL, -0.7, 3.2, -0.04, "native_metal", tint=0.3, thick=0.05)
        for x in (-3.6, 3.6):  # posts at the four ends
            for z in (-2.7, 2.7):
                p.solid_box(x, z, 0.6, 0.6, -0.05, 1.2, "native_stone", bevel=0.09)
        lantern_glass(p, -3.6, -2.7, 1.34, 0.18, 0.34, 0.15, floor=0.0, pool=2.4)
        lantern_glass(p, 3.6, 2.7, 1.34, 0.18, 0.34, 0.6, floor=0.0, pool=2.4)
    return built(make)


def crossing(seed):
    """Where two canals meet."""
    def make(p):
        p.solid_box(0.0, 0.0, 2.0 * QUAY, 2.0 * QUAY, -CANAL - 0.05, 0.0, "native_stone", bevel=0.1)
        p.solid_box(0.0, 0.0, 2.4, 2.4, -0.05, 0.6, "native_stone", bevel=0.14)
        lamp_post(p, 0.0, 0.0, 0.55, 3.0, 0.05)
    return built(make)


# ---------------------------------------------------------------------------------------------------------
# The city beyond the border: cheap blocks, seen through the haze
# ---------------------------------------------------------------------------------------------------------

def far_block(seed):
    def make(p):
        rng = np.random.RandomState(seed)
        for x, z, sx, sz in ((-7.5, -7.5, 11.0, 11.0), (7.0, -8.0, 12.0, 9.0), (-8.0, 7.0, 9.0, 12.0), (6.5, 6.5, 12.5, 12.0),
                             (0.0, 0.0, 4.0, 4.0)):
            h = float(rng.uniform(3.4, 7.0)) if sx > 5 else float(rng.uniform(9.0, 13.0))
            part = mass(p, x, z, sx, sz, round(h, 1), batter=0.3)
            fenestrate(p, part, int(rng.randint(1000)), density=0.22, spacing=3.2, storey=2.6)
            if sx < 5:
                horn_spire(p, x, z, round(h, 1), 5.0, 1.3, seed + 1)
    return built(make)


# ---------------------------------------------------------------------------------------------------------
# Catalogue
# ---------------------------------------------------------------------------------------------------------

def catalogue():
    """The planet's generator (mods/core/city_plan.gd) chooses pieces by their tags, never by id, so a mod's piece
    with one of these tags and this planet in `planets` takes its turn among them."""
    def house(*tags):
        return ["structure"] + list(tags)

    def edge(*tags):
        return ["terrain"] + list(tags)

    lb.add("nc_house_1x1_a", (1, 1), 1.0, house("city_house"), house_low(11))
    lb.add("nc_house_1x1_b", (1, 1), 1.0, house("city_house"), house_tall(12))
    lb.add("nc_house_1x1_c", (1, 1), 1.0, house("city_house"), house_split(13))
    lb.add("nc_house_1x1_d", (1, 1), 1.0, house("city_house"), house_arcade(14))
    lb.add("nc_house_1x2_a", (1, 2), 1.0, house("city_house"), house_row(21))
    lb.add("nc_house_1x2_b", (1, 2), 1.0, house("city_house"), house_row_b(22))
    lb.add("nc_court_2x2_a", (2, 2), 1.0, house("city_house"), house_court(31))
    lb.add("nc_hall_3x3_a", (3, 3), 1.0, house("city_hall"), hall(41))
    lb.add("nc_yard_well_1x1", (1, 1), 1.0, house("city_yard"), yard_well(51))
    lb.add("nc_yard_market_1x1", (1, 1), 1.0, house("city_yard"), yard_market(52))
    lb.add("nc_yard_shrine_1x1", (1, 1), 0.6, house("city_yard"), yard_shrine(53))
    lb.add("nc_yard_tree_1x1", (1, 1), 1.0, house("city_yard"), yard_tree(54))
    lb.add("nc_lamp_1x1_a", (1, 1), 1.0, edge("city_lamp"), street_lamp(55))
    lb.add("nc_watch_1x1_a", (1, 1), 1.0, house("city_watch"), watch(56))
    lb.add("nc_pylon_1x1_a", (1, 1), 1.0, house("city_pylon"), square_pylon(57))
    lb.add("nc_wall_t1_a", (1, 1), 1.0, edge("city_wall_1"), retaining(61, TIER, ()))
    lb.add("nc_wall_t1_b", (1, 1), 1.0, edge("city_wall_1"), retaining(62, TIER, (-2.2, 2.2)))
    lb.add("nc_wall_t2_a", (1, 1), 1.0, edge("city_wall_2"), retaining(63, TIER * 2, (-2.2, 2.2)))
    lb.add("nc_stair_t1_a", (1, 1), 1.0, edge("city_stair_1"), stair_cut(64, TIER))
    lb.add("nc_stair_t2_a", (1, 1), 1.0, edge("city_stair_2"), stair_cut(65, TIER * 2))
    lb.add("nc_canal_1x1_a", (1, 1), 1.0, edge("city_canal"), canal_wall(71))
    lb.add("nc_canal_1x1_b", (1, 1), 1.0, edge("city_canal"), canal_wall(72))
    lb.add("nc_canal_stair_1x1", (1, 1), 1.0, edge("city_canal_stair"), canal_stair(73))
    lb.add("nc_bridge_1x1_a", (1, 1), 1.0, edge("city_bridge"), bridge(74))
    lb.add("nc_crossing_1x1", (1, 1), 1.0, edge("city_crossing"), crossing(75))
    lb.add("nc_far_3x3_a", (3, 3), 1.0, edge("city_far"), far_block(81))
    lb.add("nc_far_3x3_b", (3, 3), 1.0, edge("city_far"), far_block(82))


# ---------------------------------------------------------------------------------------------------------
# Scatter: what people drop in a street
# ---------------------------------------------------------------------------------------------------------

def shard_jar(seed):
    """Pieces of a broken jar."""
    rng = np.random.RandomState(seed)
    m = lb.Mesh()
    for _ in range(6):
        x, z = rng.uniform(-0.35, 0.35, 2)
        a = rng.uniform(0, 6.28)
        s = rng.uniform(0.08, 0.17)
        tone = rng.uniform(0.7, 1.0)
        col = (0.3 * tone, 0.21 * tone, 0.17 * tone)
        pts = [m.vert((x + s * math.cos(a + k * 2.2), 0.015 + 0.05 * (k == 1), z + s * math.sin(a + k * 2.2)), col)
               for k in range(3)]
        m.tri(*pts, "scatter")
    return m


SCATTER = {
    "flower": [
        ("moss_pale", lambda: lb.flower_clump(61, (0.25, 0.27, 0.24), (0.2, 0.22, 0.2), 2, 0.07, 0.14, 0.04)),
        ("weed_grey", lambda: lb.flower_clump(62, (0.2, 0.21, 0.24), (0.16, 0.16, 0.18), 3, 0.1, 0.2, 0.03)),
    ],
    "bush": [
        ("dry_a", lambda: lb.shrub(71, 9, 0.5, 0.35, 1, (0.04, 0.035, 0.035), (0.1, 0.085, 0.08), bark=(0.05, 0.045, 0.045),
                                   leaf_size=(0.025, 0.05), dead=0.85)),
    ],
    "pebble": [
        ("chips_a", lambda: lb.pebbles(81, 4, 0.03, 0.08, (0.09, 0.095, 0.11))),
        ("chips_b", lambda: lb.pebbles(82, 2, 0.06, 0.11, (0.12, 0.12, 0.14))),
    ],
    "debris": [
        ("jar_a", lambda: shard_jar(91)),
        ("jar_b", lambda: shard_jar(92)),
        ("plate", lambda: lb.debris(94, "plate")),
    ],
}


# ---------------------------------------------------------------------------------------------------------
# Far scenery: the bell tower, the rest of the city, the hills behind it
# ---------------------------------------------------------------------------------------------------------

def far_window(m, x, y, z, w, h, at):
    """A window of the far city, facing all four ways: a small lit box."""
    ids = []
    for yy in (y, y + h):
        ids.append([m.vert((x + dx, yy, z + dz), (at, at, at)) for dx, dz in ((-w, -w), (w, -w), (w, w), (-w, w))])
    centre = (x, y + h / 2, z)
    for k in range(4):
        m.quad(ids[0][k], ids[1][k], ids[1][(k + 1) % 4], ids[0][(k + 1) % 4], WINDOW, 1.0, centre)


def vista_bell():
    """The one bell tower, far off: taller than anything, its belfry open, its bell still hanging."""
    m = lb.Mesh()
    rng = np.random.RandomState(5)
    y = 0.0
    for top, h0, h1 in ((20.0, 34.0, 30.0), (84.0, 22.0, 18.0), (92.0, 21.0, 21.0), (140.0, 16.0, 14.0), (148.0, 19.0, 18.0)):
        lb.sq_frustum(m, 0, 0, y, top, h0, h1, "native_stone", rng=rng)
        y = top
    for dx in (-13.0, 13.0):  # the four piers of the belfry
        for dz in (-13.0, 13.0):
            lb.sq_frustum(m, dx, dz, y, y + 42.0, 4.2, 3.4, "native_stone", rng=rng)
    lb.sq_frustum(m, 0, 0, y + 42.0, y + 50.0, 19.0, 19.0, "native_stone", rng=rng, bottom=True)
    lb.sweep(m, [(-13.0, y + 40.0, 0.0), (13.0, y + 40.0, 0.0)], [1.4, 1.4], 6, "native_stone")
    lb.frustum(m, 0, 0, y + 12.0, y + 17.0, 9.5, 7.0, 10, "native_stone", tint=0.55, bottom=True)
    lb.frustum(m, 0, 0, y + 17.0, y + 34.0, 7.0, 3.6, 10, "native_stone", tint=0.55, bottom=True)
    lantern = y + 19.0
    for k in range(4):
        far_window(m, 13.0 * ((k % 2) * 2 - 1), lantern - 12.0, 13.0 * ((k // 2) * 2 - 1), 4.4, 3.0, 0.02 * k)
    lb.frustum(m, 0, 0, y + 50.0, y + 96.0, 22.0, 2.0, 4, "native_stone", rot=math.pi / 4)
    for k in range(4):
        lb.fin(m, 0, 0, k * math.pi / 2, 0, 92, 30, 66, 6, "native_stone")
    for row, yy in enumerate((34.0, 52.0, 68.0, 104.0, 122.0)):
        for side in (-1, 1):
            half = 21.5 if yy < 90 else 16.0
            far_window(m, side * half * (1.0 - 0.1 * (row % 3)), yy, 0.0, 1.3, 5.0, float(rng.uniform(0.0, 0.5)))
            far_window(m, 0.0, yy + 4.0, side * half, 1.3, 5.0, float(rng.uniform(0.0, 0.5)))
    return m


def plain(m, x, z, y0, y1, h0, h1, tint=1.0):
    """A far building: eight corners, nothing more."""
    ids = []
    for y, h in ((y0, h0), (y1, h1)):
        ids.append([m.vert((x + dx * h, y, z + dz * h)) for dx, dz in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
    centre = (x, (y0 + y1) / 2, z)
    for k in range(4):
        m.quad(ids[0][k], ids[1][k], ids[1][(k + 1) % 4], ids[0][(k + 1) % 4], "native_stone", tint, centre)
    m.quad(*ids[1], "native_stone", tint * 1.25, centre)


def vista_quarter(seed, n, spread, hmin, hmax):
    """A quarter of the city far off: roofs, a few spires, scattered windows."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for i in range(n):
        x = rng.uniform(-spread, spread)
        z = rng.uniform(-spread * 0.45, spread * 0.45)
        half = rng.uniform(9.0, 24.0)
        h = rng.uniform(hmin, hmax)
        tower = rng.uniform() < 0.12
        if tower:
            half, h = half * 0.45, h * 2.6
        plain(m, x, z, 0.0, h, half, half * 0.88)
        plain(m, x, z, h, h + 2.5, half * 1.04, half * 0.96, 1.2)
        if tower:
            plain(m, x, z, h + 2.5, h + 2.5 + half * 2.4, half * 0.8, 0.4, 0.8)
        for _ in range(int(rng.randint(1, 6))):
            side = int(rng.randint(4))
            u = rng.uniform(-half * 0.6, half * 0.6)
            yy = rng.uniform(2.0, max(h - 6.0, 3.0))
            face = half * 0.95
            dx, dz = SIDES[side]
            far_window(m, x + dx * face + (u if dz else 0.0), yy, z + dz * face + (u if dx else 0.0), 1.1, 2.6,
                       float(rng.uniform()))
    return m


VISTA = [
    ("bell_tower", vista_bell, {"min_distance": 480, "max_distance": 620, "count": [1, 1]}),
    ("quarter_a", lambda: vista_quarter(21, 46, 240.0, 14.0, 40.0), {"min_distance": 560, "max_distance": 900, "count": [3, 3]}),
    ("quarter_b", lambda: vista_quarter(22, 60, 380.0, 18.0, 52.0), {"min_distance": 900, "max_distance": 1700, "count": [3, 4]}),
    ("spire_far", lb.vista_spire_a, {"min_distance": 1700, "max_distance": 3200, "count": [1, 2]}),
    ("hills", lambda: lb.vista_mountains(43, 2800.0, 300.0, 460.0), {"min_distance": 2200, "max_distance": 3800, "count": [2, 2]}),
]


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "--out" not in argv:
        sys.argv += (["--"] if "--" not in sys.argv else []) + ["--out", DEFAULT_OUT]
    lb.SPECS.clear()
    lb.catalogue = catalogue
    lb.weather = city_weather
    lb.SCATTER = SCATTER
    lb.VISTA = VISTA
    check = lb.validate

    def validate(spec, f, h, props, problems):
        found = []
        out = check(spec, f, h, props, found)
        if spec["id"] in EDGE:  # it stands on the edge of its block, where the generator puts the drop
            found = [t for t in found if "border is not walkable" not in t and "lookout" not in t]
        problems += found
        return out

    lb.validate = validate
    written = lb.piece_json

    def piece_json(spec, h, props, has_glb):
        out = written(spec, h, props, has_glb)
        out["boxes"] = out["boxes"] + [box + [False] for box in getattr(props, "roofs", [])]
        return out

    lb.piece_json = piece_json
    lb.main()


if __name__ == "__main__":
    main()
