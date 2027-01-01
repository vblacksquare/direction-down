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

What people left (city_life.py) is in the pieces' `_decor` mesh, without collision: by every door, in the yards, on
pieces of their own that the plan lays over the streets (washing across a lane, a cart at a kerb, the worn stones).
The landmarks that are seen over the roofs are in city_marks.py.
"""

import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import level_blocks as lb  # noqa: E402
import city_life as life  # noqa: E402
import city_marks as marks  # noqa: E402
import dead_trees as wood  # noqa: E402
import root_blocks  # noqa: E402
import tree_kit as tk  # noqa: E402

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
lb.MATERIALS.update(tk.MATERIALS)  # the courtyard trees

# The pieces with a tree in them.
TREES = {"nc_yard_tree_1x1", "nc_court_2x2_a"}

# Pieces that stand on an edge of their block: the check that their border can be walked does not hold for them.
EDGE = {"nc_wall_t1_a", "nc_wall_t1_b", "nc_wall_t2_a", "nc_stair_t1_a", "nc_stair_t2_a", "nc_aqueduct_1x1",
        "nc_aqueduct_end_1x1"}


# ---------------------------------------------------------------------------------------------------------
# Weathering: soot under the eaves, dust at the foot; the windows keep their number
# ---------------------------------------------------------------------------------------------------------

def city_weather(m, ground, seed, moss=0.5):
    if m.empty() or "reed" in m.mat:
        return
    keep = set()  # their vertex colour is not a shade but a number the game reads
    for face, mat in zip(m.f, m.mat):
        if mat in (WINDOW, GLOW) + life.OWN:
            keep.update(face)
    xs = np.array([v[0] for v in m.v])
    ys = np.array([v[1] for v in m.v])
    zs = np.array([v[2] for v in m.v])
    broad = lb.value_noise(seed, xs, zs, 4.0) * 0.5 + lb.value_noise(seed + 1, xs + ys * 0.7, zs - ys, 1.5) * 0.5
    fine = lb.value_noise(seed + 2, xs * 1.3 + ys, zs * 1.3, 0.5)
    for i, (x, y, z) in enumerate(m.v):
        if i in keep or i in m.raw:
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
    if lit:  # what stands by it is put there when the piece is done (built)
        dx, dz = SIDES[side]
        reach = (hz if dz else hx) - inset
        if not hasattr(p, "doors"):
            p.doors = []
        p.doors.append((cx + dx * reach - dz * u, base, cz + dz * reach + dx * u, dx, dz))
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


def old_tree(p, x, z, seed, height=4.6):
    """A tree somebody has tended for generations and watered until last week: a thick knotted trunk that grips the
    ground, boughs spread level, a crown like an umbrella. Worn dark stones are laid round it."""
    rng = np.random.RandomState(seed)
    m = p.aerial
    # The box of its trunk, and the numbers the box took from the piece's stream when it was drawn.
    p.boxes.append([round(v, 3) for v in (x, 0.775, z, 0.44, 1.65, 0.44)])
    lb.spend(p.rng, 5)
    girth = 0.62 if height > 5.0 else 0.46
    top = height * 0.62

    def at(dx, y, dz):
        return (x + dx, y, z + dz)

    trunk = [at(0.0, -0.05, 0.0), at(0.14, top * 0.2, -0.08), at(-0.18, top * 0.48, 0.12), at(0.12, top * 0.76, 0.06),
             at(0.0, top, 0.0)]
    wood.trunk(m, trunk, [girth, girth * 0.72, girth * 0.66, girth * 0.72, girth * 0.46], seed * 7, tk.BARK, sides=8,
               strands=4, turn=2.8, foot=1.95, strand=0.55, depth=0.3)
    for k in range(3):  # the knots of old wounds
        a = k * 2.3 + rng.uniform(0, 1.0)
        y = top * (0.24 + 0.22 * k)
        r = girth * 0.62
        tk.tube(m, [at(math.cos(a) * r * 0.5, y - 0.1, math.sin(a) * r * 0.5), at(math.cos(a) * r, y, math.sin(a) * r),
                    at(math.cos(a) * r * 1.25, y + 0.12, math.sin(a) * r * 1.25)], [girth * 0.3, girth * 0.32, 0.03],
                seed + 50 + k, 6, tk.BARK, 0.25, step=wood.PLAIN)
    spread = height * 0.64  # wide and full, as drawn: the crown far outreaches the trunk
    ring = 8 if height > 5.0 else 6
    turn = rng.uniform(0, 6.28)
    masses = [(at(rng.uniform(-0.3, 0.3), height * 1.04, rng.uniform(-0.3, 0.3)), spread * 0.62)]
    for k in range(ring):
        a = turn + 2 * math.pi * k / ring + rng.uniform(-0.2, 0.2)
        far = spread * rng.uniform(0.78, 1.0)
        high = height * (0.83 + 0.09 * (k % 2)) + rng.uniform(-0.15, 0.15)
        masses.append((at(math.cos(a) * far, high, math.sin(a) * far), spread * rng.uniform(0.42, 0.5)))
    for k in range(ring // 2):  # the top of the umbrella, over the gaps of the ring
        a = turn + 2 * math.pi * (k + 0.25) / (ring // 2)
        masses.append((at(math.cos(a) * spread * 0.48, height * 1.1, math.sin(a) * spread * 0.48), spread * 0.38))
    for n, (centre, rx) in enumerate(masses):
        if 0 < n <= ring:
            # A bough out to every cloud of leaves, nearly level at its end.
            start = at((centre[0] - x) * 0.05, top * (0.72 + 0.06 * (n % 4)), (centre[2] - z) * 0.05)
            end = (centre[0], centre[1] - rx * 0.16, centre[2])
            spine, rad = tk.bough(m, start, end, girth * 0.34, girth * 0.08, seed + n * 5, rise=0.14, kink=0.07,
                                  points=4, sides=6, twist=0.5)
            fork, d = tk.along(spine, 0.5)
            side = np.cross(d, (0.0, 1.0, 0.0))
            side *= (1.0 if n % 2 else -1.0) / max(float(np.linalg.norm(side)), 1e-9)
            tip = fork + side * rx * 0.8 + d * rx * 0.4 + np.array((0.0, rx * 0.38, 0.0))
            tk.tube(m, [fork, (fork + tip) / 2 + np.array((0.0, -0.06, 0.0)), tip], [girth * 0.14, girth * 0.09, 0.02],
                    seed + 30 + n, 4, tk.BARK, 0.1, cap0=None, step=wood.PLAIN)
        tk.pad(m, centre, rx, rx * 0.46, seed + n * 11, light=1.0 if centre[1] > height * 0.95 else 0.86,
               cards=int(10 + rx * 7), size=rx * 0.98)
    # Worn dark stones laid in a ring, set a little unevenly.
    far = 2.55 if height > 5.0 else 1.45
    count = 13 if height > 5.0 else 9
    for k in range(count):
        a0 = 2 * math.pi * (k + 0.05) / count + rng.uniform(-0.03, 0.03)
        a1 = 2 * math.pi * (k + 0.94) / count + rng.uniform(-0.03, 0.03)
        inner, outer = far + rng.uniform(-0.08, 0.08), far + 0.55 + rng.uniform(-0.1, 0.14)
        high = 0.075 + rng.uniform(0.0, 0.035)
        ids = [p.decor.vert((x + r * math.cos(b), y, z + r * math.sin(b)))
               for y in (-0.03, high) for r, b in ((inner, a0), (outer, a0), (outer, a1), (inner, a1))]
        tint = rng.uniform(2.1, 2.7)  # pale: at night a darker ring is lost in the paving
        centre = (x + (far + 0.28) * math.cos((a0 + a1) / 2), -0.2, z + (far + 0.28) * math.sin((a0 + a1) / 2))
        p.decor.quad(ids[4], ids[5], ids[6], ids[7], "native_stone", tint * 1.2, centre)
        for i in range(4):
            j = (i + 1) % 4
            p.decor.quad(ids[i], ids[j], ids[4 + j], ids[4 + i], "native_stone", tint * 0.7, centre)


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
        for x, y, z, dx, dz in getattr(p, "doors", []):
            rng = lb.look_rng(x, y, z, dx, dz)
            life.by_a_door(p.decor, x, z, y, dx, dz, rng)
            if rng.uniform() < 0.3 and y == 0.0:  # water by the door, with its lamp in it
                life.puddle(p.decor, x + dx * 1.9 - dz * 0.6, z + dz * 1.9 + dx * 0.6, float(rng.uniform(0.5, 0.85)), 0.04,
                            rng)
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
        life.smoke(p.decor, -2.6, 4.2, -2.4, 0.55)
        life.firewood(p.decor, -1.6, -4.15, 0.0, 0.0, 2.6, 5)
        life.rug(p.decor, 0.9, -3.68, 2.35, 0, -1, np.random.RandomState(seed))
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
        rng = np.random.RandomState(seed)
        life.washing_line(p.decor, (-3.4, 2.75, -3.6), (-3.4, 3.3, 3.4), rng, low=1.95)
        life.post(p.decor, -3.75, 3.4, 3.35)
        life.handcart(p.decor, 4.1, 1.6, 0.0, math.pi / 2, "jars", rng)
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
        life.smoke(p.decor, 0.4, 3.55, -3.0, 0.7)
        rng = np.random.RandomState(seed)
        life.awning(p.decor, 2.3, -2.4, 0.0, 1, 0, rng, 2.4, 1.3, 2.6)
        life.basket(p.decor, 3.0, -3.0, 0.0, 0.32, life.YELLOW, rng)
        life.basket(p.decor, 3.1, -2.2, 0.0, 0.28, life.LEAF, rng)
        life.stool(p.decor, 3.1, -1.5, 0.0)
        for x in (-0.9, 0.1, 1.1):
            life.jug(p.decor, x, 2.5, 3.0, 0.75, rng=rng)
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
        rng = np.random.RandomState(seed)
        life.bench(p.decor, 2.2, -0.75, 0.0, 0.0, rng)
        for k in range(3):
            life.cloth(p.decor, (-3.5 + 2.4 * k, 2.86, -3.0), (-2.6 + 2.4 * k, 2.86, -3.0), 0.42, (life.MADDER, life.LINEN,
                                                                                                  life.BLUE)[k], 0.45, 0.35, rng)
        life.toys(p.decor, 0.9, -2.3, 0.0, 0, 0.7)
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
        rng = np.random.RandomState(seed)
        life.smoke(p.decor, -2.6, 4.15, -1.8, 0.82)
        life.firewood(p.decor, 2.45, 7.2, 0.0, math.pi / 2, 2.4, 5, rng)
        life.washing_line(p.decor, (2.3, 3.1, -7.8), (4.7, 3.1, -3.4), rng, low=1.95)
        life.post(p.decor, 4.7, -3.4, 3.15)
        life.handcart(p.decor, 3.7, 6.0, 0.0, math.pi / 2 + 0.2, "wood", rng)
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
        rng = np.random.RandomState(seed)
        life.smoke(p.decor, 1.2, 3.0, 6.6, 0.47)
        life.rug(p.decor, 2.12, 0.0, 2.6, 1, 0, rng)
        for k, x in enumerate((-2.4, -1.7, -1.0)):
            life.jug(p.decor, x, 6.6 - 0.3 * k, 3.0, 0.9 - 0.15 * k, rng=rng)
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
        old_tree(p, 1.0, -0.6, seed)
        rng = np.random.RandomState(seed)
        life.washing_line(p.decor, (-4.3, 3.05, 2.9), (4.3, 3.15, 1.2), rng)
        life.washing_line(p.decor, (-4.3, 3.0, -1.6), (-1.0, 3.2, -4.3), rng)
        life.bench(p.decor, -2.6, -3.4, 0.0, 0.0, rng)
        life.toys(p.decor, -1.9, -2.4, 0.0, 1)
        life.toys(p.decor, 2.6, 3.3, 0.0, 2, 1.1)
        life.basket(p.decor, -3.6, 1.0, 0.0, 0.34, life.LINEN, rng)
        life.smoke(p.decor, 6.6, 3.5, 1.5, 0.63)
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
        lb.shards(p.aerial, 0.0, 0.0, 11.9, 17.5, 4.6, 2.6, seed + 4, count=4, glow=False, rot=math.pi / 4)
        lantern_glass(p, 0.0, 0.0, 12.6, 1.0, 1.7, 0.0)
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
        rng = np.random.RandomState(seed)
        for x, z, k in ((1.65, 0.4, 1.0), (1.55, -0.3, 0.8), (-1.75, -0.45, 0.95), (0.5, 1.75, 0.75)):
            life.jug(p.decor, x, z, 0.0, k, rng=rng)
        life.bowl(p.decor, -0.5, -1.0, rim, 0.24)
        life.handcart(p.decor, 2.6, 1.9, 0.0, 2.5, "jars", rng)
        life.washing_line(p.decor, (-4.4, 3.2, -4.0), (-4.4, 3.0, 3.8), rng)
        life.post(p.decor, -4.4, -4.0, 3.25)
        life.post(p.decor, -4.4, 3.8, 3.05)
        life.basket(p.decor, -3.7, 1.0, 0.0, 0.36, life.LINEN, rng)
        life.stool(p.decor, -3.2, 0.1, 0.0, 0.4)
        for x, z, r, at in ((0.4, -2.2, 1.0, 0.2), (-2.0, 1.4, 0.6, 0.7)):
            life.puddle(p.decor, x, z, r, at, rng)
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
        rng = np.random.RandomState(seed)
        for k, (x, z, w) in enumerate(((-2.1, -2.3, 3.4), (2.3, 1.9, 3.0))):
            for i, fill in enumerate((life.RED, life.YELLOW, life.LEAF)):
                life.basket(p.decor, x - w / 2 + 0.55 + i * (w - 1.1) / 2, z + 0.98, 0.0, 0.3, fill, rng)
            for i in range(5):
                u = x - w / 2 + 0.4 + i * (w - 0.8) / 4
                life.cloth(p.decor, (u - 0.24, 2.56, z + 1.22), (u + 0.24, 2.56, z + 1.22), 0.34,
                           (life.MADDER, life.LINEN, life.BLUE, life.OCHRE, life.GREEN)[(i + k) % 5], 0.45, 0.35, rng)
            for i in range(3):  # bolts of cloth and hanging bunches
                life.block(p.decor, x - 0.8 + i * 0.8, 0.9, z + 0.28, 0.5, 0.16, 0.34,
                           (life.BLUE, life.OCHRE, life.MADDER)[i], 0.55, 0.15 * (i - 1))
                lb.cable(p.decor, (x - 0.9 + i * 0.9, 2.56, z - 0.8), (x - 0.9 + i * 0.9, 2.1, z - 0.8), 0.0, 0.015, 2)
                life.turn_shape(p.decor, x - 0.9 + i * 0.9, z - 0.8, [(1.86, 0.03), (1.98, 0.13), (2.1, 0.04)],
                                (life.YELLOW, life.STRAW, life.RED)[i], 6)
            life.stool(p.decor, x, z - 0.35, 0.0, 0.3 * k)
        life.handcart(p.decor, 2.4, -1.5, 0.0, 0.5, "sacks", rng)
        life.sack(p.decor, -3.7, -0.4, 0.0, 1.1)
        life.sack(p.decor, -3.2, 0.3, 0.0, 0.9)
        life.basket(p.decor, -0.4, 0.3, 0.0, 0.34, None, rng)  # dropped
        for k in range(6):
            life.turn_shape(p.decor, -0.1 + 0.34 * math.cos(k * 2.1), 0.2 + 0.4 * math.sin(k * 1.7),
                            [(0.02, 0.05), (0.09, 0.09), (0.16, 0.05)], life.RED, 6)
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
        rng = np.random.RandomState(seed)
        for k in range(10):  # what was brought to it today
            x, z = -1.7 + 0.38 * k, 1.9 + float(rng.uniform(-0.1, 0.1))
            if k % 3 == 0:
                life.jug(p.decor, x, z, 0.5, 0.6, life.PALE, rng)
            else:
                life.bowl(p.decor, x, z, 0.5, 0.14, (life.PALE, life.CLAY)[k % 2])
        for k, x in enumerate((-0.6, 0.0, 0.6)):
            life.cloth(p.decor, (x - 0.22, 2.4, 0.78), (x + 0.22, 2.4, 0.78), 0.9,
                       (life.MADDER, life.LINEN, life.OCHRE)[k], 0.5, 0.25, rng)
    return built(make)


def yard_tree(seed):
    def make(p):
        for x, z, sx, sz in ((0.0, -1.6, 3.8, 0.6), (0.0, 1.6, 3.8, 0.6), (-1.6, 0.0, 0.6, 2.6), (1.6, 0.0, 0.6, 2.6)):
            low_wall(p, x, z, sx, sz, 0.55)
            # Pale coping on the bed's wall (drawn only), or the bed cannot be made out after dark.
            ids = [p.decor.vert((x + a * (sx / 2 - 0.06), 0.565, z + b * (sz / 2 - 0.06)), (2.3, 2.3, 2.3))
                   for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            p.decor.quad(*ids, "native_stone", 1.0, (x, -1.0, z))
        old_tree(p, 0.0, 0.0, seed, 5.4)
        low_wall(p, -3.2, 3.3, 1.6, 0.7, 0.6)  # a bench
        low_wall(p, 3.2, -3.3, 1.6, 0.7, 0.6)
        lamp_post(p, -3.5, -3.5, at=0.55)
        # washing left on a line
        rng = np.random.RandomState(seed)
        life.washing_line(p.decor, (-3.5, 3.25, -3.5), (3.5, 3.15, -0.5), rng)
        p.solid_box(3.5, -0.5, 0.22, 0.22, -0.05, 3.15, "native_metal")
        life.bench(p.decor, -3.2, 3.3, 0.2, 0.0, rng)
        life.toys(p.decor, -2.2, 2.3, 0.0, 0, 0.4)
        life.toys(p.decor, 2.4, 2.6, 0.0, 1)
        life.basket(p.decor, -1.5, -3.2, 0.0, 0.36, life.LINEN, rng)
        life.jug(p.decor, 2.1, 0.6, 0.0, 1.0, rng=rng)
        life.puddle(p.decor, 2.6, -2.6, 0.8, 0.55, rng)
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
# The streets: things the plan lays over them (no collision: nothing here stops anybody or anything)
# ---------------------------------------------------------------------------------------------------------

def line_across(seed):
    """Washing across a street: the piece spans it along x."""
    def make(p):
        rng = np.random.RandomState(seed)
        z = float(rng.uniform(-2.5, 0.0))
        # over the heads of a fight: the camera looks under it
        high = 4.3 if seed % 2 else 4.8
        life.washing_line(p.decor, (-4.9, high, z), (4.9, high - 0.2, z + float(rng.uniform(-1.0, 1.0))), rng, 0.4, 3.1)
        for x in (-4.9, 4.9):
            life.post(p.decor, x, z, high + (0.05 if x < 0 else -0.15))
    return built(make)


def kerb(seed, kind):
    """What stands at the side of a street, against the houses at its -z edge."""
    def make(p):
        m, rng = p.decor, np.random.RandomState(seed)
        if kind == 0:
            life.handcart(m, -1.2, -3.9, 0.0, 0.15, "sacks", rng)
            life.sack(m, 0.6, -4.3, 0.0, 1.0)
            life.basket(m, 1.4, -4.2, 0.0, 0.34, life.YELLOW, rng)
        elif kind == 1:
            life.firewood(m, 0.4, -4.45, 0.0, 0.0, 2.8, 5, rng)
            life.stool(m, -1.9, -3.9, 0.0, 0.3)
            for k in range(3):  # split logs not stacked yet
                life.log(m, -2.6 + 0.3 * k, 0.11, -3.4 - 0.2 * k, 0.55, 0.11, 0.7 * k, rng)
        elif kind == 2:
            life.bench(m, 0.0, -4.2, 0.0, 0.0, rng)
            life.jug(m, 1.3, -4.3, 0.0, 1.15, rng=rng)
            life.jug(m, 1.75, -4.15, 0.0, 0.75, life.PALE, rng)
            life.toys(m, -1.6, -3.7, 0.0, seed)
            life.puddle(m, 0.9, -2.6, 0.9, 0.3, rng)
        else:
            for k, (x, s) in enumerate(((-1.6, 1.1), (-0.9, 0.85), (-0.35, 1.0))):
                life.jug(m, x, -4.3 + 0.12 * (k % 2), 0.0, s, (life.CLAY, life.CLAY, life.PALE)[k], rng)
            life.basket(m, 0.6, -4.1, 0.0, 0.36, life.LEAF, rng)
            life.awning(m, 0.0, -4.9, 0.0, 0, 1, rng, 3.6, 1.4, 2.8)
            life.rug(m, 2.6, -4.85, 1.9, 0, 1, rng)
            life.post(m, 2.0, -4.8, 1.95)
            life.post(m, 3.2, -4.8, 1.95)
    return built(make)


def paving(seed, kind):
    """The worn stones of a street that runs along x, its gutter, the water that stands in it."""
    def make(p):
        m, rng = p.decor, np.random.RandomState(seed)
        life.worn_path(m, rng)
        for _ in range(3):
            life.flag(m, float(rng.uniform(-4.3, 4.3)), float(rng.uniform(1.9, 3.6)) * (1 if rng.uniform() < 0.5 else -1),
                      float(rng.uniform(0.8, 1.6)), float(rng.uniform(0.7, 1.2)), rng)
        if kind in (1, 3):
            life.drain(m, 3.9 if kind == 1 else -3.9, rng)
        if kind in (2, 3):
            for _ in range(2):
                life.puddle(m, float(rng.uniform(-3.5, 3.5)), float(rng.uniform(-2.4, 2.4)), float(rng.uniform(0.6, 1.1)),
                            float(rng.uniform(0.02, 1.0)), rng, y=0.036)
    return built(make)


def crossing_stones(seed):
    """Where two streets meet: the ways cross round a drain's grate."""
    def make(p):
        m, rng = p.decor, np.random.RandomState(seed)
        life.worn_path(m, rng, x1=-1.45)
        life.worn_path(m, rng, x0=1.45)
        for k in range(4):
            for z in (-4.3, -2.6):
                x = float(rng.uniform(-0.25, 0.25))
                z2 = z if k < 2 else -z
                life.flag(m, x, z2, 2.4, 1.6, rng)
        for k in range(12):
            a, b = k * math.pi / 6, (k + 1) * math.pi / 6
            life.inlay(m, (1.3 * math.cos(a), 1.3 * math.sin(a)), (1.3 * math.cos(b), 1.3 * math.sin(b)), 0.14)
        life.drain(m, 0.0, rng, -1.0, 1.0)
        life.puddle(m, 2.6, 2.4, 0.8, float(rng.uniform(0.1, 0.8)), rng)
    return built(make)


def way(turn):
    """The carved lines that lead to the great square: two, and heads that point the way (+x). `turn`: a corner
    from -x round to +z."""
    def make(p):
        m = p.decor
        # two grooves, and every so often a small pale stone set between them
        if not turn:
            for z in (-0.3, 0.3):
                life.inlay(m, (-5.0, z), (5.0, z))
            for x in (-2.5, 2.5):
                pts = ((x - 0.34, 0.0), (x, 0.2), (x + 0.34, 0.0), (x, -0.2))
                for a, b in zip(pts, pts[1:] + pts[:1]):
                    life.inlay(m, a, b, 0.09, 0.0, life.PALE)
        else:
            for r in (4.7, 5.3):
                pts = [(-5.0 + r * math.sin(t), 5.0 - r * math.cos(t)) for t in np.linspace(0, math.pi / 2, 11)]
                for a, b in zip(pts, pts[1:]):
                    life.inlay(m, a, b)
    return built(make)


def landing(seed):
    """The square before the houses where the ship's people come down: carved rings round its middle, ways to the
    four gates of it, gutters to the corners and what was left in a hurry."""
    def make(p):
        m, rng = p.decor, np.random.RandomState(seed)
        for r, n, width in ((3.2, 20, 0.14), (6.8, 40, 0.2), (7.5, 40, 0.1)):
            for k in range(n):
                a, b = k * 2 * math.pi / n, (k + 0.82) * 2 * math.pi / n
                life.inlay(m, (r * math.cos(a), r * math.sin(a)), (r * math.cos(b), r * math.sin(b)), width)
        for k in range(8):
            a = k * math.pi / 4
            c, s_ = math.cos(a), math.sin(a)
            life.inlay(m, (3.5 * c, 3.5 * s_), (6.5 * c, 6.5 * s_))
        for k in range(46):  # flags in two rings about the middle
            r = (5.0 if k < 18 else 10.2) + float(rng.uniform(-0.5, 0.5))
            a = (k / 18.0 if k < 18 else (k - 18) / 28.0) * 2 * math.pi + float(rng.uniform(-0.05, 0.05))
            if rng.uniform() < 0.82:
                life.flag(m, r * math.cos(a), r * math.sin(a), 1.5, 1.5, rng)
        for x, z in ((-12.0, -12.0), (12.0, -12.0), (-12.0, 12.0), (12.0, 12.0)):
            life.inlay(m, (x * 0.62, z * 0.62), (x, z), 0.34)
        for x, z, r, at in ((5.2, -8.6, 1.3, 0.2), (-9.0, 4.0, 0.9, 0.6), (2.4, 9.6, 1.1, 0.04), (-4.6, -5.4, 0.7, 0.45)):
            life.puddle(m, x, z, r, at, rng)
        life.handcart(m, -11.6, -6.4, 0.0, 0.9, "jars", rng)
        life.jug(m, -10.0, -7.2, 0.0, 1.0, rng=rng)
        life.basket(m, 10.8, 7.0, 0.0, 0.36, life.YELLOW, rng)
        life.basket(m, 11.6, 6.3, 0.0, 0.3, None, rng)
        life.bench(m, 11.4, -5.0, 0.0, math.pi / 2, rng)
        for x, z, r, at in ((-2.4, 4.6, 0.8, 0.3), (4.4, 1.8, 0.6, 0.9)):  # near where one comes down
            life.puddle(m, x, z, r, at, rng)
        life.basket(m, -4.9, 2.1, 0.0, 0.3, life.RED, rng)
        for k in range(8):  # spilled from it
            life.turn_shape(m, -4.4 + 0.3 * k * math.cos(k), 2.0 + 0.26 * k * math.sin(k * 1.7) + 0.2,
                            [(0.02, 0.04), (0.08, 0.08), (0.14, 0.04)], life.RED, 6)
        life.cloth(m, (3.1, 0.05, -5.6), (4.3, 0.05, -5.1), 0.02, life.BLUE, 0.4, 0.0, rng)  # a shawl let fall
        life.jug(m, -3.9, -3.4, 0.0, 0.85, rng=rng)
        life.bowl(m, -3.4, -3.8, 0.0, 0.2)
        life.toys(m, -7.4, 10.4, 0.0, 1)
        life.toys(m, -6.2, 10.9, 0.0, 2, 0.5)
        for k in range(7):  # a jar broken as somebody ran
            turn_x, turn_z = float(rng.uniform(-0.7, 0.7)), float(rng.uniform(-0.7, 0.7))
            life.block(m, 7.8 + turn_x, 0.02, 3.0 + turn_z, 0.22, 0.05, 0.14, life.CLAY, 0.5, k * 1.1)
    return built(make)


def court_stones(seed):
    """The paving of a court behind the houses."""
    def make(p):
        m, rng = p.decor, np.random.RandomState(seed)
        for gx in range(-2, 3):
            for gz in range(-2, 3):
                if rng.uniform() < 0.8:
                    life.flag(m, gx * 1.95 + float(rng.uniform(-0.2, 0.2)), gz * 1.95 + float(rng.uniform(-0.2, 0.2)), 1.75,
                              1.75, rng)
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
    kit = sys.modules[__name__]
    lb.add("nc_belfry_3x3", (3, 3), 1.0, house("city_belfry"), marks.belfry(kit, 91))
    lb.add("nc_temple_3x3", (3, 3), 1.0, house("city_temple"), marks.temple(kit, 92))
    lb.add("nc_granary_3x3", (3, 3), 1.0, house("city_granary"), marks.granary(kit, 93))
    lb.add("nc_gate_3x3", (3, 3), 1.0, house("city_gate"), marks.gate_stair(kit, 94))
    lb.add("nc_aqueduct_1x1", (1, 1), 1.0, house("city_aqueduct"), marks.aqueduct(kit, 95))
    lb.add("nc_aqueduct_end_1x1", (1, 1), 1.0, house("city_aqueduct_end"), marks.aqueduct(kit, 96, True))
    lb.add("nc_line_a", (1, 1), 1.0, edge("city_line"), line_across(101))
    lb.add("nc_line_b", (1, 1), 1.0, edge("city_line"), line_across(102))
    for k, name in enumerate(("cart", "wood", "bench", "goods")):
        lb.add("nc_kerb_%s" % name, (1, 1), 1.0, edge("city_kerb"), kerb(111 + k, k))
    for k in range(4):
        lb.add("nc_paving_%s" % "abcd"[k], (1, 1), 1.0, edge("city_paving"), paving(121 + k, k))
    lb.add("nc_paving_cross", (1, 1), 1.0, edge("city_paving_cross"), crossing_stones(125))
    lb.add("nc_paving_court", (1, 1), 1.0, edge("city_court"), court_stones(126))
    lb.add("nc_landing", (3, 3), 1.0, edge("city_landing"), landing(127))
    lb.add("nc_way", (1, 1), 1.0, edge("city_way"), way(False))
    lb.add("nc_way_turn", (1, 1), 1.0, edge("city_way_turn"), way(True))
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
# Far scenery: the rest of the city, the hills behind it
# ---------------------------------------------------------------------------------------------------------

def far_window(m, x, y, z, w, h, at):
    """A window of the far city, facing all four ways: a small lit box."""
    ids = []
    for yy in (y, y + h):
        ids.append([m.vert((x + dx, yy, z + dz), (at, at, at)) for dx, dz in ((-w, -w), (w, -w), (w, w), (-w, w))])
    centre = (x, y + h / 2, z)
    for k in range(4):
        m.quad(ids[0][k], ids[1][k], ids[1][(k + 1) % 4], ids[0][(k + 1) % 4], WINDOW, 1.0, centre)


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
    # The trees are wood of the tree kit, their roots and boughs beyond the box of the trunk; leaves are not solid.
    plain_verify = lb.verify_roundtrip
    lb.verify_roundtrip = lambda pid, *rest: (-1e9, 0.0, -1e9) if pid in TREES else plain_verify(pid, *rest)
    root_blocks.part_leaves((tk.LEAF,))
    lb.main()


if __name__ == "__main__":
    main()
