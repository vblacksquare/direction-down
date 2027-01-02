"""Builds the pieces, the scatter models and the far scenery of the planet of the great roots.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/root_blocks.py

It takes the options of level_blocks.py, and it is level_blocks.py that validates and exports: this file only brings
its own catalogue. The contract is docs/level-blocks.md.

The ground of this planet is the planet's own (mods/core/roots_plan.gd): a piece is only what stands on it, on flat
ground, set down anywhere in the forest. So a piece has no relief, its mesh is organic and is not held to its boxes
(the round trip is not verified), and its boxes are what of it is solid.

Materials of its own: those of the tree kit (tree_kit.py: wood with UVs, leaf cards), "leaf" (ferns), "fungus".
The stone of the ancients and the rocks are the common ones. "bark", "crown" are left to the far scenery (and to
the pieces of mods, which the game still draws with the bark laid on from three sides).

Tags are the planet's: gr_big (2x2, in the forest), gr_mid (1x1), gr_deco (1x1, no more than knee high or with no
boxes: may reach into a lane), gr_hero (stands by the landing and in the clearings), gr_far (3x3, past the border).
"""

import json
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import level_blocks as lb  # noqa: E402
import tree_kit as tk  # noqa: E402

DEFAULT_OUT = "mods/core/level/great_roots"

MATERIALS = {
    "bark": ((0.16, 0.135, 0.11), 0.0, False),
    "leaf": ((0.1, 0.16, 0.075), 0.0, True),
    "fungus": ((0.3, 0.26, 0.19), 0.0, False),
    "crown": ((0.11, 0.19, 0.11), 0.0, True),
    "sprig": ((0.13, 0.22, 0.12), 0.0, True),
    "deadwood": ((0.3, 0.29, 0.26), 0.0, False),
}
# The colour of broken wood: a part given it is drawn as a splinter of pale wood.
HEART = (1.75, 1.5, 1.15)


def flat(f):
    return np.zeros_like(f.X)


# ---------------------------------------------------------------------------------------------------------
# Parts
# ---------------------------------------------------------------------------------------------------------

def box(p, cx, cz, sx, sz, y0, y1):
    """What of a piece is solid: a box, with no mesh of its own."""
    p.boxes.append([round(float(v), 3) for v in (cx, (y0 + y1) / 2, cz, sx, y1 - y0, sz)])


def knotted(m, pts, radii, sides, seed, mat="bark", col=(1.0, 1.0, 1.0), ridge=0.16, caps=True):
    """A root: a tube along `pts`, ridged round and knotted along. Wood is the tree kit's, twisted and textured
    along; on a mesh marked `far` (the far scenery, drawn in plain colours) it stays a plain faceted tube."""
    if mat in ("bark", "deadwood") and not getattr(m, "far", False):
        kind = tk.END if col == HEART else (tk.DEAD if mat == "deadwood" else tk.BARK)
        tk.tube(m, pts, radii, seed, int(np.clip(sides, 5, 14)), kind, ridge * 1.15, twist=0.3,
                cap0="point" if caps else None, cap1="point" if caps else None,
                step=max(max(radii) * 2.4, 1.1))
        return
    rng = np.random.RandomState(seed)
    pts = [np.array(q, float) for q in pts]
    n = len(pts)
    phase = rng.uniform(0, 6.28)
    u = None
    rings = []
    for i in range(n):
        t = pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]
        t = t / np.linalg.norm(t)
        if u is None:
            ref = np.array([1.0, 0.0, 0.0]) if abs(t[1]) > 0.9 else np.array([0.0, 1.0, 0.0])
            u = np.cross(t, ref)
        u = u - t * float(np.dot(u, t))
        u = u / np.linalg.norm(u)
        v = np.cross(t, u)
        knot = 1.0 + 0.12 * rng.uniform(-1, 1)
        ring = []
        for k in range(sides):
            a = 2 * math.pi * k / sides
            r = radii[i] * knot * (1.0 + ridge * math.sin(3 * a + phase + i * 0.45) + 0.6 * ridge * rng.uniform(-1, 1))
            q = pts[i] + r * (math.cos(a) * u + math.sin(a) * v)
            ring.append(m.vert(q, col))
        rings.append(ring)
    for i in range(n - 1):
        centre = (pts[i] + pts[i + 1]) / 2
        for k in range(sides):
            k2 = (k + 1) % sides
            m.quad(rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k], mat, 1.0 + 0.07 * rng.uniform(-1, 1), centre)
    if caps:
        for idx, nb in ((0, 1), (n - 1, n - 2)):
            out = pts[idx] - pts[nb]
            out = out / np.linalg.norm(out)
            tip = m.vert(pts[idx] + out * radii[idx] * 0.7, col)
            for k in range(sides):
                m.tri(rings[idx][k], rings[idx][(k + 1) % sides], tip, mat, 1.0, pts[nb])


def torn_rim(m, centre, radius, seed, reach):
    """Splinters round the edge of a broken stem, `reach` of its radius high. Not in the way of anyone: decor."""
    ring = [(centre[0] + math.cos(2 * math.pi * k / 30) * radius, centre[1],
             centre[2] - math.sin(2 * math.pi * k / 30) * radius) for k in range(30)]
    tk.splinters(m, ring, centre, (0.0, 1.0, 0.0), radius, seed, reach=reach, floor=False)


def surface_roots(p, cx, cz, start, count, reach, thick, seed, mat=tk.BARK, climb=True):
    """Roots that run out over the ground from round a middle, and dive into it. `climb` off for a hollow stem."""
    tk.roots(p.solid, cx, cz, start, count, reach, thick, seed, mat, climb=climb)


def leaf_tuft(m, centre, radius, count, seed, mat="leaf"):
    """A cloud of pointed leaves."""
    rng = np.random.RandomState(seed)
    c = np.array(centre, float)
    for n in range(count):
        d = rng.normal(0, 1, 3)
        d /= np.linalg.norm(d)
        at = c + d * radius * rng.uniform(0.35, 1.0) * np.array([1.0, 0.6, 1.0])
        size = radius * rng.uniform(0.28, 0.5)
        yaw = rng.uniform(0, 2 * math.pi)
        side = np.array([math.cos(yaw), rng.uniform(-0.3, 0.3), math.sin(yaw)])
        along = np.array([-math.sin(yaw), rng.uniform(-0.45, 0.1), math.cos(yaw)])
        tone = rng.uniform(0.7, 1.35)
        col = (tone, tone, tone)
        a = m.vert(at - along * size * 0.6, col)
        b = m.vert(at + side * size * 0.28, col)
        t = m.vert(at + along * size * 0.6, col)
        d2 = m.vert(at - side * size * 0.28, col)
        m.tri(a, b, t, mat)
        m.tri(a, t, d2, mat)


def fern(m, x, z, length, fronds, seed, lift=0.8):
    """A fern: fronds that rise out of one crown and bend over, narrow leaflets close along both sides of each."""
    rng = np.random.RandomState(seed)
    for k in range(fronds):
        a = 2 * math.pi * (k + rng.uniform(-0.3, 0.3)) / fronds
        long = length * rng.uniform(0.7, 1.1)
        rise = long * lift * rng.uniform(0.6, 1.15)
        # A long frond has more leaflets, not wider ones: wide ones are flat shards before the camera.
        count = max(9, int(long * 11))
        dx, dz = math.cos(a), math.sin(a)
        px, pz = -dz, dx

        def at(t):
            return np.array([x + dx * long * t * 0.85, rise * (1.9 * t - 1.35 * t * t), z + dz * long * t * 0.85])

        for i in range(count):
            t = (i + 0.3) / count
            here, on = at(t), at(t + 0.8 / count)
            wide = min(long * 0.17, 0.18) * math.sin(math.pi * (0.1 + 0.84 * t))
            tone = 0.65 + 0.6 * t
            col = (tone * 0.95, tone, tone * 0.95)
            a0 = m.vert(here, (0.6, 0.6, 0.6))
            a1 = m.vert(at(t + 0.6 / count), col)
            for s in (-1.0, 1.0):
                # A leaflet with a round end, cupped up from the rib: a frond has a body, seen from the side too.
                out = np.array([px * wide * s, wide * 0.28, pz * wide * s])
                low = m.vert(here + out * 0.7 + (on - here) * 0.25, col)
                end = m.vert(here + out * np.array([1.0, 0.55, 1.0]) + (on - here) * 0.85, col)
                high = m.vert(here + out * 0.66 + (on - here) * 1.05, col)
                m.tri(a0, low, end, "leaf")
                m.tri(a0, end, a1, "leaf")
                m.tri(a1, end, high, "leaf")
        # The rib, in short lengths that follow the bend of the frond.
        rib = np.array([px * 0.016, 0.0, pz * 0.016])
        before = [m.vert(at(0.0) + rib * s, (0.45, 0.45, 0.4)) for s in (-1.0, 1.0)]
        for i in range(1, 6):
            t = i / 5.0
            here = [m.vert(at(t) + rib * s * (1.0 - 0.8 * t), (0.45 + 0.4 * t,) * 3) for s in (-1.0, 1.0)]
            m.tri(before[0], before[1], here[1], "leaf")
            m.tri(before[0], here[1], here[0], "leaf")
            before = here


def mushroom(m, x, z, height, cap, seed, col=(1.0, 1.0, 1.0), y=0.0):
    """A mushroom: a stem swollen at the foot and bent, a domed cap that curls under at a wavy rim, gills below."""
    rng = np.random.RandomState(seed)
    lean = (rng.uniform(-0.25, 0.25) * height, rng.uniform(-0.25, 0.25) * height)
    top = np.array((x + lean[0], y + height, z + lean[1]))
    sides = 9
    phase = rng.uniform(0, 6.28)
    dome = rng.uniform(0.42, 0.72)

    def ring(centre, radius, drop, wave, shade):
        return [m.vert((centre[0] + radius * (1 + wave * math.sin(3 * a + phase)) * math.cos(a),
                        centre[1] + drop + wave * cap * 0.6 * math.sin(2 * a + phase * 2),
                        centre[2] + radius * (1 + wave * math.sin(3 * a + phase)) * math.sin(a)),
                       tuple(c * shade for c in col)) for a in (2 * math.pi * k / sides for k in range(sides))]

    def band(low, high, away, smooth=True):
        for k in range(sides):
            k2 = (k + 1) % sides
            for tri in ((low[k], low[k2], high[k2]), (low[k], high[k2], high[k])):
                if smooth:
                    m.smooth.add(len(m.f))
                m.tri(*tri, "fungus", 1.0, away)

    foot = np.array((x, y - 0.03, z))
    mid = foot + (top - foot) * 0.5 + (lean[0] * -0.2, 0.0, lean[1] * -0.2)
    stem = [ring(foot, cap * 0.3, 0.0, 0.05, 0.55), ring(mid, cap * 0.15, 0.0, 0.0, 0.85),
            ring(top, cap * 0.13, -cap * 0.08, 0.0, 0.62)]
    band(stem[0], stem[1], tuple((foot + mid) / 2))
    band(stem[1], stem[2], tuple((mid + top) / 2))
    rim = ring(top, cap, -cap * 0.24, 0.07, 0.68)
    shoulder = ring(top, cap * 0.72, cap * dome * 0.55, 0.03, 0.9)
    peak = ring(top, cap * 0.3, cap * dome * 0.95, 0.0, 1.05)
    inside = (top[0], top[1] - cap * 0.3, top[2])
    band(rim, shoulder, inside)
    band(shoulder, peak, inside)
    apex = m.vert((top[0], top[1] + cap * dome * 1.08, top[2]), col)
    under = m.vert((top[0], top[1] - cap * 0.02, top[2]), tuple(c * 0.3 for c in col))
    lip = ring(top, cap * 0.86, -cap * 0.25, 0.07, 0.45)
    for k in range(sides):
        k2 = (k + 1) % sides
        m.smooth.add(len(m.f))
        m.tri(peak[k], peak[k2], apex, "fungus", 1.0, inside)
        # The gills, in turn light and dark, from the stem to the curled lip.
        m.tri(lip[k2], lip[k], under, "fungus", 1.15 if k % 2 else 0.8, (top[0], top[1] + cap * 0.2, top[2]))
    band(lip, rim, (top[0], top[1], top[2]), False)


def mossy_rock(p, x, z, sx, sz, sy, seed, y=0.0):
    b = [x, y + sy / 2 - 0.1, z, sx, sy + 0.2, sz]
    lb.rock_part(p.solid, b, seed, "rock")
    box(p, x, z, sx * 0.86, sz * 0.86, y - 0.1, y + sy * 0.92)


def burl_ball(p, x, y, z, r, seed, solid=True):
    """A knot of wood: a lumpy ball, round enough not to read as a cut stone."""
    rng = np.random.RandomState(seed)
    t = (1 + 5 ** 0.5) / 2
    dirs = [np.array(v, float) / math.sqrt(1 + t * t)
            for v in [(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t),
                      (0, 1, -t), (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1)]]
    faces = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2),
             (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11),
             (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    for _ in range(2):
        mids, finer = {}, []

        def mid(a, b):
            key = (min(a, b), max(a, b))
            if key not in mids:
                v = dirs[a] + dirs[b]
                mids[key] = len(dirs)
                dirs.append(v / np.linalg.norm(v))
            return mids[key]

        for a, b, c in faces:
            ab, bc, ca = mid(a, b), mid(b, c), mid(c, a)
            finer += [(a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca)]
        faces = finer
    # A few broad swellings, and hardly any roughness of its own.
    swells = [(rng.normal(0, 1, 3) * 1.6, rng.uniform(0, 2 * math.pi)) for _ in range(4)]
    ids = []
    for d in dirs:
        furrow = abs(math.sin(2.5 * math.atan2(d[2], d[0]) + 2.2 * d[1] + swells[0][1])) ** 0.5
        k = r * (1.0 + 0.07 * sum(math.sin(float(d @ a) + ph) for a, ph in swells) + 0.025 * rng.uniform(-1, 1)
                 + 0.16 * (furrow - 0.7))
        v = p.solid.vert((x + d[0] * k, y + d[1] * k * 0.82, z + d[2] * k),
                         (0.5 + 0.5 * furrow, float(np.clip(1.0 - (y + d[1] * k * 0.82) / 1.7, 0.0, 1.0)), 0.5))
        p.solid.raw.add(v)
        ids.append(v)
    girth = max(1, int(round(2 * math.pi * r / tk.TILE[0])))
    for a, b, c in faces:
        # Laid round the ball from its top, each face on its own side of the seam.
        turns = [math.atan2(dirs[i][2], dirs[i][0]) / (2 * math.pi) for i in (a, b, c)]
        turns = [t + 1.0 if max(turns) - t > 0.5 else t for t in turns]
        uvs = [(t * girth, math.acos(float(np.clip(dirs[i][1], -1, 1))) * r / 3.0) for t, i in zip(turns, (a, b, c))]
        pa, pb, pc = (np.array(p.solid.v[ids[i]]) for i in (a, b, c))
        if np.dot(np.cross(pb - pa, pc - pa), (pa + pb + pc) / 3.0 - np.array((x, y, z))) < 0:
            b, c = c, b
            uvs = [uvs[0], uvs[2], uvs[1]]
        p.solid.uv[len(p.solid.f)] = tuple(uvs)
        p.solid.smooth.add(len(p.solid.f))
        p.solid.tri(ids[a], ids[b], ids[c], tk.BARK)
    if solid:
        box(p, x, z, r * 1.35, r * 1.35, max(y - r * 0.8, -0.1), y + r * 0.68)


# ---------------------------------------------------------------------------------------------------------
# The great pieces (2x2)
# ---------------------------------------------------------------------------------------------------------

def hollow_wall(m, angles, foot, rims, outer, inner, seed, mat=tk.BARK, open_left=False, open_right=False, torn=1.0):
    """A run of the wall of a hollow stem, between `angles` (rising): from height `foot` to `rims` (one height an
    angle). `outer(a, y)` and `inner(a, y)` give the radius. Its jambs are closed where a way in is beside it.
    `torn`: how much taller than a stump's the ragged ends of its rim stand."""
    rng = np.random.RandomState(seed)
    heights = [[foot + (top - foot) * t for t in (0.0, 0.1, 0.3, 0.55, 0.8, 1.0)] for top in rims]

    def point(a, r, y):
        return np.array((r * math.cos(a), y, r * math.sin(a)))

    def face(radius, light, kind, flip):
        grid = []
        for a, ys in zip(angles, heights):
            column = []
            for y in ys:
                r = radius(a, y)
                q = point(a, r, y)
                shade = light * (1.0 if kind != tk.BARK else 0.55 + 0.45 * float(np.clip((r - inner(a, y)) / (
                    max(outer(a, y) - inner(a, y), 0.1)) * 1.6 - 0.5, 0, 1)))
                v = m.vert(q, (shade, float(np.clip(1.0 - q[1] / 1.7, 0, 1)), 0.5))
                m.raw.add(v)
                column.append((v, (a * outer(a, 0.0) / tk.TILE[0], y / tk.TILE[1])))
            grid.append(column)
        for i in range(len(angles) - 1):
            for j in range(len(heights[0]) - 1):
                q = (grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1])
                for tri in ((q[0], q[2], q[1]), (q[0], q[3], q[2])):
                    if flip:
                        tri = (tri[0], tri[2], tri[1])
                    m.uv[len(m.f)] = tuple(t[1] for t in tri)
                    m.smooth.add(len(m.f))
                    m.tri(*(t[0] for t in tri), kind)
        return grid

    face(outer, 1.0, mat, False)
    face(inner, 0.5, tk.END, True)

    def plank(a, b, uvs, kind, toward, light):
        pts = a + b[::-1]
        ids = []
        for q in pts:
            v = m.vert(q, (light, float(np.clip(1.0 - q[1] / 1.7, 0, 1)), 0.5))
            m.raw.add(v)
            ids.append(v)
        for tri in ((0, 1, 2), (0, 2, 3)):
            pa, pb, pc = (np.array(pts[i]) for i in tri)
            if np.dot(np.cross(pb - pa, pc - pa), toward) < 0:
                tri = (tri[0], tri[2], tri[1])
            m.uv[len(m.f)] = tuple(uvs[i] for i in tri)
            m.tri(*(ids[i] for i in tri), kind)

    # The broken rim: a floor of pale wood, and along its outer edge the torn ends of the wood - thin ragged shards,
    # most of them short and a few long. They keep to the edge, so that what stands on the rim is not walled in.
    for i in range(len(angles) - 1):
        a0, a1 = angles[i], angles[i + 1]
        y0, y1 = rims[i], rims[i + 1]
        o0, o1 = point(a0, outer(a0, y0), y0), point(a1, outer(a1, y1), y1)
        i0, i1 = point(a0, inner(a0, y0), y0), point(a1, inner(a1, y1), y1)
        plank([tuple(o0), tuple(o1)], [tuple(i0), tuple(i1)], [(0.0, 0.0), (0.4, 0.0), (0.4, 0.2), (0.0, 0.2)], tk.END,
              (0.0, 1.0, 0.0), 0.85)
        cut = rng.uniform(0.35, 0.65)
        for f0, f1 in ((0.0, cut), (cut, 1.0)):
            b0, b1 = o0 + (o1 - o0) * f0, o0 + (o1 - o0) * f1
            in0, in1 = i0 + (i1 - i0) * f0, i0 + (i1 - i0) * f1
            c0, c1 = b0 + (in0 - b0) * 0.22, b1 + (in1 - b1) * 0.22
            tall = 0.12 + rng.uniform() ** 2 * 0.75 + (rng.uniform(0.7, 1.5) if rng.uniform() < 0.14 else 0.0)
            tall *= torn
            lean = rng.uniform(0.15, 0.85)
            up = np.array((0.0, tall, 0.0))
            tip0 = b0 + (b1 - b0) * lean + up
            tip1 = tip0 + (b1 - b0) * rng.uniform(0.04, 0.16) - np.array((0.0, tall * rng.uniform(0.03, 0.2), 0.0))
            t2, t3 = tip0 + (c0 - b0) * 0.4, tip1 + (c1 - b1) * 0.4
            mid = (a0 + (a1 - a0) * (f0 + f1) / 2)
            out = (math.cos(mid), 0.1, math.sin(mid))
            along_ = (-math.sin(mid), 0.2, math.cos(mid))
            uv = [(0.0, 0.6), (0.4, 0.6), (0.3, 0.0), (0.2, 0.0)]
            plank([tuple(b0), tuple(b1)], [tuple(tip0), tuple(tip1)], uv, mat, out, 0.95)
            plank([tuple(c1), tuple(c0)], [tuple(t3), tuple(t2)], uv, tk.END, tuple(-v for v in out), 0.8)
            plank([tuple(b1), tuple(c1)], [tuple(tip1), tuple(t3)], uv, mat, along_, 0.8)
            plank([tuple(c0), tuple(b0)], [tuple(t2), tuple(tip0)], uv, mat, tuple(-v for v in along_), 0.8)
            plank([tuple(tip0), tuple(tip1)], [tuple(t2), tuple(t3)], uv, tk.END, (0.0, 1.0, 0.0), 0.9)
    for open_, k, turn in ((open_left, 0, -1.0), (open_right, len(angles) - 1, 1.0)):
        if not open_:
            continue
        a = angles[k]
        toward = (-math.sin(a) * turn, 0.0, math.cos(a) * turn)
        for j in range(len(heights[k]) - 1):
            y0, y1 = heights[k][j], heights[k][j + 1]
            plank([tuple(point(a, outer(a, y0), y0)), tuple(point(a, outer(a, y1), y1))],
                  [tuple(point(a, inner(a, y0), y0)), tuple(point(a, inner(a, y1), y1))],
                  [(0.0, y0 / 4), (0.0, y1 / 4), (0.5, y1 / 4), (0.5, y0 / 4)], tk.END, toward, 0.7)


def hollow_stump(seed, radius, height):
    """The stump of a tree as wide as a house, rotted out, with ways into it."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        n = 16
        gaps = set()
        first = rng.randint(n)
        for g in (first, first + 1, first + n // 2 + rng.randint(-1, 2)):
            gaps.add(g % n)
        # The broken rim: one line all round, so the wall is not a row of teeth.
        rim = height * rng.uniform(0.25, 1.0, n)
        rim = (np.roll(rim, 1) + 2 * rim + np.roll(rim, -1)) / 4
        top_of = [float(v) for v in rim]  # the old wall's heights: what stands on it (a chest) is not walled in
        phase = rng.uniform(0, 6.28)

        def outer(a, y):
            ridge = abs(math.sin(a * 4.5 + 0.35 * y + phase + 0.6 * math.sin(a * 2))) ** 0.55 - 0.65
            flare = 0.09 * max(1.0 - y / 1.6, 0.0)
            return radius * (1.03 + flare + 0.1 * ridge)

        def inner(a, y):
            return radius * (0.775 + 0.025 * math.sin(a * 11.0 + y * 1.3))

        step = 2 * math.pi / n
        for k in range(n):
            if k in gaps:
                continue
            angles = [step * (k + t / 3.0) for t in range(4)]
            h0, h1 = top_of[k], top_of[(k + 1) % n]
            rims = [h0 + (h1 - h0) * t / 3.0 for t in range(4)]
            hollow_wall(p.solid, angles, -0.1, rims, outer, inner, seed + k, tk.BARK, (k - 1) % n in gaps,
                        (k + 1) % n in gaps)
            mid, r, thick = step * (k + 0.5), radius * 0.92, radius * 0.28
            arc = 2 * math.pi * r / n
            box(p, r * math.cos(mid), r * math.sin(mid), max(abs(math.sin(mid)) * arc, thick),
                max(abs(math.cos(mid)) * arc, thick), -0.1, min(h0, h1) + 0.3)
            # A strand that climbs the wall from a root, and ends in a spike over the rim.
            if k % 3 == 0:
                a = step * (k + 0.5)
                tall = (h0 + h1) / 2
                pts = [(radius * 1.28 * math.cos(a - 0.22), -0.4, radius * 1.28 * math.sin(a - 0.22)),
                       (radius * 1.08 * math.cos(a - 0.1), 1.0, radius * 1.08 * math.sin(a - 0.1)),
                       (radius * 1.02 * math.cos(a + 0.02), tall * 0.55, radius * 1.02 * math.sin(a + 0.02)),
                       (radius * 0.95 * math.cos(a + 0.12), tall * 0.95, radius * 0.95 * math.sin(a + 0.12)),
                       (radius * 0.98 * math.cos(a + 0.16), tall + rng.uniform(0.4, 1.2),
                        radius * 0.98 * math.sin(a + 0.16))]
                tk.tube(p.solid, pts, [radius * 0.1, radius * 0.11, radius * 0.08, radius * 0.05, radius * 0.025],
                        seed + 90 + k, 7, tk.BARK, 0.2, twist=0.5, cap1="broken")
        surface_roots(p, 0.0, 0.0, radius * 0.92, 9, 9.6 - radius, 0.75, seed + 1, climb=False)
        for k in range(14):
            a = rng.uniform(0, 6.28)
            r = radius * rng.uniform(0.3, 0.68)
            mushroom(p.decor, r * math.cos(a), r * math.sin(a), rng.uniform(0.25, 0.9), rng.uniform(0.12, 0.34), seed + 40 + k)
        fern(p.decor, radius * 0.45, -radius * 0.4, 1.5, 9, seed + 3)
        fern(p.decor, -radius * 0.5, radius * 0.3, 1.2, 8, seed + 4)
        return flat(f)
    return build


def shelf_stump(seed, radius, steps):
    """A broken dead trunk with shelf fungi round it, one over another: a way up to its top."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        top = 1.05 * (steps + 1)
        tk.tube(p.solid, [(0, -0.3, 0), (0.1, top * 0.35, 0), (-0.05, top * 0.7, 0.1), (0, top - 0.1, 0)],
                [radius * 1.3, radius * 1.0, radius * 0.95, radius * 1.02], seed, 16, tk.BARK, 0.15, 6, twist=0.28,
                cap0=None, cap1=None)
        tk.disc(p.solid, (0, top, 0), radius * 1.04, 16, seed + 2, 0.06)
        torn_rim(p.decor, (0.0, top - 0.2, 0.0), radius * 1.05, seed + 5, 0.22)
        box(p, 0, 0, radius * 1.55, radius * 1.55, -0.1, top)
        start = rng.uniform(0, 6.28)
        for s in range(steps):
            a = start + s * 1.15
            y = 1.05 * (s + 1)
            cx, cz = (radius + 0.9) * math.cos(a), (radius + 0.9) * math.sin(a)
            lb.frustum(p.solid, cx, cz, y - 0.32, y, 0.9, 1.45, 9, "fungus", rot=a)
            box(p, cx, cz, 2.0, 2.0, y - 0.3, y)
            # Small ones beside it.
            lb.frustum(p.solid, (radius + 0.45) * math.cos(a + 0.55), (radius + 0.45) * math.sin(a + 0.55), y - 0.7,
                       y - 0.52, 0.3, 0.65, 7, "fungus")
        for k in range(4):
            a = start + 2.0 + k * 1.3
            knotted(p.solid, [(radius * math.cos(a), top - 0.6, radius * math.sin(a)),
                              (radius * 1.1 * math.cos(a), top + rng.uniform(0.5, 1.8), radius * 1.1 * math.sin(a))],
                    [0.34, 0.03], 6, seed + k, "bark", HEART)
        # Strands that wind up it from the ground.
        for k in range(4):
            a = start + 0.6 + k * 1.57
            pts = [((radius * far) * math.cos(a + turn), y, (radius * far) * math.sin(a + turn)) for far, turn, y in
                   ((1.7, -0.4, -0.4), (1.18, -0.2, 0.7), (1.0, 0.25, top * 0.5), (0.94, 0.65, top - 0.35))]
            tk.tube(p.solid, pts, [radius * 0.22, radius * 0.27, radius * 0.17, 0.05], seed + 20 + k, 7, tk.BARK, 0.2,
                    twist=0.4)
        surface_roots(p, 0.0, 0.0, radius * 1.1, 8, 9.2 - radius, 0.7, seed + 1)
        return flat(f)
    return build


def fallen_trunk(seed, length, radius):
    """A trunk long fallen: walked along from its broken end, or gone round."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        xs = np.linspace(-length / 2, length / 2, 9)
        zs = [math.sin(x * 0.22 + seed) * 0.6 for x in xs]
        # Torn at both ends, and the strands of its grain still wound about it.
        tk.tube(p.solid, [(x, radius * 0.72, z) for x, z in zip(xs, zs)],
                [radius * (1.04 - 0.2 * i / 8.0) for i in range(9)], seed, 14, tk.BARK, 0.13, 5, twist=0.18,
                cap0="broken", cap1="broken")
        for k in range(3):
            pts = []
            for i in range(9):
                a = k * 2.1 + i * 0.5
                r = radius * (1.04 - 0.2 * i / 8.0) * 0.82
                pts.append((xs[i] * 0.93, radius * 0.72 + r * math.sin(a) * 0.9, zs[i] + r * math.cos(a)))
            tk.tube(p.solid, pts, [radius * 0.1] + [radius * 0.22] * 7 + [radius * 0.06], seed + 30 + k, 7, tk.BARK,
                    0.2, twist=0.5, step=1.6)
        top = radius * 1.68
        for i in range(8):
            x = (xs[i] + xs[i + 1]) / 2
            box(p, x, (zs[i] + zs[i + 1]) / 2, length / 8.0 + 0.05, radius * 1.4, -0.1, top * (1.0 - 0.02 * i))
        # Stones fallen against one end make steps up onto it.
        steps = max(int(top / 0.9), 1)
        for s in range(steps):
            h = top * (s + 1) / (steps + 1)
            mossy_rock(p, -length / 2 - 0.7 + 0.2 * s, zs[0] + (steps - s) * 1.25, 1.9, 1.5, h, seed + s)
        for k in range(3):
            x = rng.uniform(-length / 3, length / 3)
            knotted(p.solid, [(x, radius * 1.3, 0), (x + rng.uniform(-1, 1), radius * 1.6 + rng.uniform(1.0, 2.5),
                                                    rng.choice((-1.0, 1.0)) * rng.uniform(1.0, 2.4))],
                    [0.45, 0.06], 6, seed + 9 + k)
        for k in range(16):
            x = rng.uniform(-length / 2, length / 2)
            side = rng.choice((-1.0, 1.0))
            mushroom(p.decor, x, math.sin(x * 0.22 + seed) * 0.6 + side * radius * rng.uniform(0.9, 1.3),
                     rng.uniform(0.2, 0.7), rng.uniform(0.1, 0.3), seed + 60 + k)
        for k in range(5):
            x = rng.uniform(-length / 2, length / 2)
            fern(p.decor, x, rng.choice((-1.0, 1.0)) * (radius + 1.0), 1.3, 8, seed + 90 + k)
        return flat(f)
    return build


def ancient_ring(seed):
    """A piece of a great ring of the ancients that fell here before the forest closed over it."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        R = 7.4
        pts = [(R * math.cos(t), R * math.sin(t) - 1.2, 0.0) for t in np.linspace(0.02, 2.45, 13)]
        lb.segmented(p.solid, pts, [0.85] * 13, "native_stone", seed, missing=0.06)
        for t in (0.05, 0.3):
            x = R * math.cos(t)
            box(p, x, 0, 1.9, 1.7, -0.1, max(R * math.sin(t) - 1.2, 0.4) + 0.7)
        # The root that has taken it.
        knotted(p.solid, [(-6.0, -0.4, 2.6), (-3.4, 2.2, 0.9), (-1.8, 5.2, -0.6), (0.6, 6.3, -0.2), (2.6, 4.6, 1.1),
                          (6.4, 2.6, 0.5), (8.6, -0.4, -1.0)], [0.9, 0.62, 0.5, 0.45, 0.5, 0.55, 0.8], 9, seed + 1)
        box(p, -5.0, 1.9, 2.0, 2.0, -0.1, 1.4)
        box(p, 7.6, -0.4, 1.9, 1.9, -0.1, 1.5)
        for k, (x, z) in enumerate(((-3.0, -4.2), (2.0, 4.4), (4.6, -3.6))):
            lb.box_part(p.solid, [x, 0.3 + 0.1 * k, z, 2.2 - 0.3 * k, 0.9 + 0.2 * k, 1.3], "native_stone", 0.12, rng)
            box(p, x, z, 2.2 - 0.3 * k, 1.3, -0.1, 0.75 + 0.2 * k)
        for k in range(8):
            fern(p.decor, rng.uniform(-8, 8), rng.uniform(-6, 6), 1.1, 8, seed + 20 + k)
        return flat(f)
    return build


# ---------------------------------------------------------------------------------------------------------
# Middle pieces (1x1)
# ---------------------------------------------------------------------------------------------------------

def burls(seed, spec):
    def build(f, p):
        rng = np.random.RandomState(seed)
        for n, (x, z, r) in enumerate(spec):
            burl_ball(p, x, r * 0.45, z, r, seed + n)
        surface_roots(p, spec[0][0] * 0.3, spec[0][1] * 0.3, spec[0][2], 5, 4.4 - spec[0][2] - 1.0, 0.36, seed + 1)
        for k in range(3):
            fern(p.decor, rng.uniform(-3.6, 3.6), rng.uniform(-3.6, 3.6), 1.0, 7, seed + 30 + k)
        return flat(f)
    return build


def knees(seed, count, tall):
    """Knees of a root that lies under the ground here: they come up like a stand of blunt horns."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for n in range(count):
            a = n * 2.4 + rng.uniform(-0.4, 0.4)
            r = 0.3 + 3.4 * math.sqrt((n + 0.5) / count)
            x, z = r * math.cos(a), r * math.sin(a)
            h = tall * rng.uniform(0.3, 1.0)
            w = 0.3 + h * 0.16
            lean = (rng.uniform(-0.2, 0.2) * h, rng.uniform(-0.2, 0.2) * h)
            knotted(p.solid, [(x, -0.3, z), (x + lean[0] * 0.15, h * 0.3, z + lean[1] * 0.15),
                              (x + lean[0] * 0.5, h * 0.66, z + lean[1] * 0.5), (x + lean[0] * 0.9, h * 0.9, z + lean[1] * 0.9),
                              (x + lean[0], h, z + lean[1])],
                    [w * 1.55, w * 1.02, w * 0.82, w * 0.6, w * 0.34], 11, seed + n, ridge=0.2)
            box(p, x + lean[0] * 0.2, z + lean[1] * 0.2, w * 1.8, w * 1.8, -0.1, h * 0.7)
        for k in range(10):
            mushroom(p.decor, rng.uniform(-4, 4), rng.uniform(-4, 4), rng.uniform(0.15, 0.4), rng.uniform(0.08, 0.2),
                     seed + 70 + k)
        return flat(f)
    return build


def stones(seed, spec):
    def build(f, p):
        rng = np.random.RandomState(seed)
        for n, (x, z, sx, sz, sy) in enumerate(spec):
            mossy_rock(p, x, z, sx, sz, sy, seed + n)
        x, z, sx, sz, sy = spec[0]
        knotted(p.solid, [(x - sx * 0.9, -0.3, z + 0.4), (x - sx * 0.35, sy * 0.95, z + 0.2), (x + sx * 0.2, sy + 0.2, z - 0.1),
                          (x + sx * 0.6, sy * 0.6, z - 0.5), (x + sx * 1.0, -0.4, z - 1.0)], [0.4, 0.3, 0.27, 0.24, 0.3], 7, seed + 8)
        for k in range(4):
            fern(p.decor, rng.uniform(-3.8, 3.8), rng.uniform(-3.8, 3.8), 0.9, 7, seed + 50 + k)
        return flat(f)
    return build


def small_stump(seed, radius, height):
    def build(f, p):
        rng = np.random.RandomState(seed)
        tk.tube(p.solid, [(0, -0.3, 0), (0.05, height * 0.4, 0), (0, height, 0.05)],
                [radius * 1.32, radius * 0.98, radius * 0.95], seed, 14, tk.BARK, 0.2, 5, twist=0.35, cap0=None,
                cap1=None)
        tk.disc(p.solid, (0, height, 0.05), radius * 0.97, 14, seed + 2, 0.1)
        torn_rim(p.decor, (0.0, height - 0.15, 0.05), radius * 0.99, seed + 5, 0.38)
        # What still stands of the side that did not break clean.
        for k in range(6):
            a = rng.uniform(0, 1.9) + (seed % 6)
            r = radius * rng.uniform(0.68, 0.92)
            tall = rng.uniform(0.25, 0.9) * radius * (1.4 if k == 0 else 0.7)
            knotted(p.solid, [(r * math.cos(a), height - 0.35, r * math.sin(a)),
                              (r * 1.04 * math.cos(a), height + tall, r * 1.04 * math.sin(a))],
                    [radius * 0.2, 0.02], 5, seed + 60 + k, "bark", HEART)
        box(p, 0, 0, radius * 1.6, radius * 1.6, -0.1, height)
        surface_roots(p, 0.0, 0.0, radius * 1.05, 7, 4.3 - radius, radius * 0.24, seed + 1)
        for k in range(12):
            a = rng.uniform(0, 6.28)
            mushroom(p.decor, radius * 1.3 * math.cos(a), radius * 1.3 * math.sin(a), rng.uniform(0.2, 0.55),
                     rng.uniform(0.1, 0.24), seed + 20 + k)
        return flat(f)
    return build


def fern_stand(seed, count, big):
    def build(f, p):
        rng = np.random.RandomState(seed)
        for k in range(count):
            a = k * 2.4
            r = 3.6 * math.sqrt((k + 0.3) / count)
            fern(p.decor, r * math.cos(a), r * math.sin(a), big * rng.uniform(0.6, 1.15), 9, seed + k, 0.9)
        return flat(f)
    return build


def mushroom_stand(seed, count, hmax):
    def build(f, p):
        rng = np.random.RandomState(seed)
        for k in range(count):
            a = k * 2.4 + rng.uniform(-0.3, 0.3)
            r = 2.8 * math.sqrt((k + 0.2) / count)
            h = hmax * rng.uniform(0.25, 1.0) * (1.0 - r / 4.5)
            mushroom(p.decor, r * math.cos(a), r * math.sin(a), h, 0.1 + h * 0.32, seed + k)
        for k in range(4):
            fern(p.decor, rng.uniform(-3.8, 3.8), rng.uniform(-3.8, 3.8), 0.8, 6, seed + 40 + k)
        return flat(f)
    return build


def tangle(seed, count):
    """Young roots that cross on the ground."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for k in range(count):
            a = rng.uniform(0, 6.28)
            start = np.array([rng.uniform(-2, 2), rng.uniform(-2, 2)])
            d = np.array([math.cos(a), math.sin(a)])
            side = np.array([-d[1], d[0]])
            pts = []
            for i in range(7):
                t = i / 6.0 - 0.5
                q = start + d * t * 5.0 + side * math.sin(t * 7.0 + k) * 0.6
                pts.append((float(np.clip(q[0], -4.6, 4.6)), 0.34 * math.sin(math.pi * (i / 6.0)) - 0.12, float(np.clip(q[1], -4.6, 4.6))))
            knotted(p.decor, pts, [0.07, 0.14, 0.18, 0.2, 0.17, 0.13, 0.06], 6, seed + k)
        fern(p.decor, rng.uniform(-3, 3), rng.uniform(-3, 3), 1.1, 8, seed + 30)
        return flat(f)
    return build


def saplings(seed, count):
    """Young growth: thin crooked stems with a head of leaves."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for k in range(count):
            x, z = rng.uniform(-3.4, 3.4), rng.uniform(-3.4, 3.4)
            h = rng.uniform(2.0, 4.6)
            mid = (x + rng.uniform(-0.5, 0.5), h * 0.55, z + rng.uniform(-0.5, 0.5))
            top = (x + rng.uniform(-0.8, 0.8), h, z + rng.uniform(-0.8, 0.8))
            tk.tube(p.decor, [(x, -0.2, z), mid, top], [0.17, 0.1, 0.035], seed + k, 6, tk.BARK, 0.24, twist=1.4,
                    cap0=None)
            radius = rng.uniform(0.55, 0.9)
            side = (mid[0] + radius * 0.9, mid[1] + radius * 0.7, mid[2] - radius * 0.4)
            tk.tube(p.decor, [mid, side], [0.07, 0.02], seed + 10 + k, 5, tk.BARK, 0.1, cap0=None)
            tk.pad(p.decor, top, radius, radius * 0.72, seed + 20 + k, cards=12)
            tk.pad(p.decor, side, radius * 0.55, radius * 0.4, seed + 30 + k, 0.85, 6, False)
        return flat(f)
    return build


# ---------------------------------------------------------------------------------------------------------
# By the landing and in the clearings (1x1)
# ---------------------------------------------------------------------------------------------------------

def stele(seed, height):
    """A stone the first expedition set up, leaning, half taken by a root."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        lb.box_part(p.solid, [0, 0.2, 0, 3.2, 0.6, 2.2], "native_stone", 0.14, rng)
        lb.sq_frustum(p.solid, 0, 0, 0.3, height, 0.85, 0.55, "native_stone", rng=rng)
        lb.sq_frustum(p.solid, 0, 0, height, height + 0.4, 0.68, 0.3, "native_stone", rng=rng)
        for k in range(4):
            y = height * (0.3 + 0.13 * k)
            lb.box_part(p.solid, [0, y, 0.86 - 0.3 * y / height, 0.5 - 0.06 * k, 0.07, 0.08], "native_glow", 0.0, rng)
        box(p, 0, 0, 1.7, 1.7, -0.1, height)
        box(p, 0, 0, 3.2, 2.2, -0.1, 0.5)
        knotted(p.solid, [(3.4, -0.4, 1.4), (1.5, 1.0, 1.0), (0.3, 2.3, 0.95), (-0.95, 2.9, 0.0), (-0.3, 3.4, -0.95),
                          (1.2, 2.0, -1.2), (2.6, -0.5, -2.2)], [0.55, 0.36, 0.27, 0.25, 0.23, 0.3, 0.45], 8, seed + 1)
        for k in range(6):
            a = rng.uniform(0, 6.28)
            fern(p.decor, 2.8 * math.cos(a), 2.8 * math.sin(a), 0.9, 7, seed + 20 + k)
        return flat(f)
    return build


def loop(seed, half, tall):
    """A root that comes out of the ground and goes back into it: a gate with no wall."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        n = 11
        pts, radii = [], []
        for i in range(n):
            t = i / (n - 1)
            x = -half * math.cos(math.pi * t)
            y = tall * math.sin(math.pi * t) ** 0.75 - 0.5
            pts.append((x, y, math.sin(t * 7.0 + seed) * 0.45))
            radii.append(0.62 + 0.42 * abs(1.0 - 2.0 * t) ** 2)
        knotted(p.solid, pts, radii, 10, seed)
        for s in (-1.0, 1.0):
            box(p, s * half * 0.96, 0.0, 1.5, 1.6, -0.1, 2.4)
            surface_roots(p, s * half * 0.82, 0.0, 0.4, 5, 1.1, 0.24, seed + int(s) + 3)
        for k in range(3):
            i = rng.randint(3, n - 3)
            x, y, z = pts[i]
            knotted(p.solid, [(x, y - 0.4, z), (x + 0.2, y - 1.0, z + 0.1), (x + rng.uniform(-0.3, 0.3), y - rng.uniform(1.5, 2.4), z)],
                    [0.11, 0.07, 0.02], 4, seed + 60 + k)
        for k in range(5):
            fern(p.decor, rng.uniform(-4, 4), rng.choice((-1.0, 1.0)) * rng.uniform(1.2, 3.0), 1.0, 8, seed + 20 + k)
        return flat(f)
    return build


# ---------------------------------------------------------------------------------------------------------
# Past the border: whole trunks (3x3)
# ---------------------------------------------------------------------------------------------------------

def great_trunk(seed, radius, height):
    def build(f, p):
        rng = np.random.RandomState(seed)
        lean = (rng.uniform(-0.12, 0.12) * height, rng.uniform(-0.12, 0.12) * height)

        def at(t):
            return (lean[0] * t * t, height * t, lean[1] * t * t)

        def axis(y):
            return (lean[0] * (y / height) ** 2, lean[1] * (y / height) ** 2)

        tk.braid(p.solid, seed, radius * 0.98, height * 0.5, 5, axis, 2.2, foot=1.6, sides=16, root_top=3.0,
                 core=0.85, swell=(1.38, 1.18, 0.92))
        tk.tube(p.solid, [at(0.42), at(0.62), at(0.8), at(1.0)],
                [radius * 0.72, radius * 0.6, radius * 0.48, radius * 0.22], seed + 3, 12, tk.BARK, 0.24, 5,
                twist=0.05, cap0=None)
        box(p, 0, 0, radius * 2.2, radius * 2.2, -0.1, 12.0)
        rng2 = np.random.RandomState(seed + 7)
        surface_roots(p, 0.0, 0.0, radius * 1.0, 9, 14.4 - radius * 1.1, radius * 0.2, seed + 1)
        import root_forest
        root_forest.crown(p, [(lean[0] + rng2.uniform(-5, 5) * (k > 0), height + 1.5 - 2.5 * (k > 0) + rng2.uniform(-1, 1),
                               lean[1] + rng2.uniform(-5, 5) * (k > 0), 6.0 if k == 0 else rng2.uniform(3.6, 5.0))
                              for k in range(4)], seed + 90)
        for k in range(5):
            t = 0.45 + 0.13 * k
            a = 2 * math.pi * k * 0.4 + rng.uniform(-0.3, 0.3)
            x, y, z = at(min(t, 1.0))
            reach = radius * rng.uniform(2.0, 3.2)
            end = (x + reach * math.cos(a), y + reach * rng.uniform(0.2, 0.55), z + reach * math.sin(a))
            tk.forked(p.aerial, (x, y - radius * 0.4, z), end, radius * 0.27, seed + 10 + k, 2, 0.4)
            root_forest.crown(p, [(end[0] + rng.uniform(-4, 4), end[1] + rng.uniform(-1, 3), end[2] + rng.uniform(-4, 4),
                                   rng.uniform(2.8, 4.6)) for c in range(3)], seed + 100 + k * 7, moss=0.4)
        return flat(f)
    return build


def catalogue():
    add = lb.add
    add("gr_hollow_2x2_a", (2, 2), 1.0, ["gr_big"], hollow_stump(4101, 6.4, 6.5))
    add("gr_hollow_2x2_b", (2, 2), 0.7, ["gr_big"], hollow_stump(4102, 5.4, 9.0))
    add("gr_shelf_2x2_a", (2, 2), 1.0, ["gr_big"], shelf_stump(4103, 2.6, 4))
    add("gr_fallen_2x2_a", (2, 2), 1.3, ["gr_big"], fallen_trunk(4104, 14.0, 1.5))
    add("gr_ring_2x2_a", (2, 2), 0.35, ["gr_big"], ancient_ring(4105))

    add("gr_burls_1x1_a", (1, 1), 1.0, ["gr_mid"], burls(4201, [(-0.6, -0.4, 1.5), (1.5, 0.9, 1.0), (0.3, -2.1, 0.7)]))
    add("gr_burls_1x1_b", (1, 1), 0.8, ["gr_mid"], burls(4202, [(0.8, 0.5, 2.0), (-1.9, -1.3, 0.9)]))
    add("gr_knees_1x1_a", (1, 1), 1.0, ["gr_mid"], knees(4203, 8, 2.8))
    add("gr_stones_1x1_a", (1, 1), 1.0, ["gr_mid"], stones(4204, [(-0.5, 0.2, 2.6, 2.2, 1.6), (1.9, -1.4, 1.4, 1.5, 0.8),
                                                                  (1.2, 2.2, 1.0, 1.0, 0.5)]))
    add("gr_stones_1x1_b", (1, 1), 0.7, ["gr_mid"], stones(4205, [(0.6, -0.5, 2.0, 2.4, 2.4), (-2.1, 1.3, 1.6, 1.3, 0.9)]))
    add("gr_stump_1x1_a", (1, 1), 1.0, ["gr_mid"], small_stump(4206, 1.3, 1.4))
    add("gr_stump_1x1_b", (1, 1), 0.6, ["gr_mid"], small_stump(4207, 1.8, 2.3))

    add("gr_ferns_1x1_a", (1, 1), 2.0, ["gr_deco"], fern_stand(4301, 9, 1.15))
    add("gr_ferns_1x1_b", (1, 1), 1.5, ["gr_deco"], fern_stand(4302, 7, 1.2))
    add("gr_mushrooms_1x1_a", (1, 1), 1.0, ["gr_deco"], mushroom_stand(4303, 22, 1.3))
    add("gr_tangle_1x1_a", (1, 1), 1.2, ["gr_deco"], tangle(4304, 5))
    add("gr_saplings_1x1_a", (1, 1), 1.0, ["gr_deco"], saplings(4305, 4))

    add("gr_stele_1x1_a", (1, 1), 0.6, ["gr_hero"], stele(4401, 4.4))
    add("gr_loop_1x1_a", (1, 1), 1.4, ["gr_hero"], loop(4402, 3.4, 5.2))
    add("gr_loop_1x1_b", (1, 1), 1.0, ["gr_hero"], loop(4403, 2.9, 6.6))

    add("gr_trunk_3x3_a", (3, 3), 1.0, ["gr_far"], great_trunk(4501, 5.2, 62.0))
    add("gr_trunk_3x3_b", (3, 3), 0.7, ["gr_far"], great_trunk(4502, 4.0, 46.0))


# ---------------------------------------------------------------------------------------------------------
# Scatter: ferns, small fungi, mossy pebbles, sticks and fallen leaves
# ---------------------------------------------------------------------------------------------------------

def scatter_fern(seed, length, fronds):
    m = lb.Mesh()
    fern(m, 0.0, 0.0, length, fronds, seed, 0.95)
    m.mat = ["scatter"] * len(m.mat)
    m.col = [(c[0] * 0.045, c[1] * 0.125, c[2] * 0.082) for c in m.col]
    return m


def scatter_mushrooms(seed, count, col):
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for n in range(count):
        x, z = rng.uniform(-0.14, 0.14), rng.uniform(-0.14, 0.14)
        h, cap = rng.uniform(0.07, 0.2), rng.uniform(0.035, 0.065)
        sides = 5
        stem = [m.vert((x + dx, 0.0, z + dz), (0.16, 0.18, 0.18)) for dx, dz in ((-0.008, -0.006), (0.008, -0.006), (0.0, 0.008))]
        head = m.vert((x, h, z), (0.2, 0.22, 0.22))
        for k in range(3):
            m.tri(stem[k], stem[(k + 1) % 3], head, "scatter")
        rim = [m.vert((x + cap * math.cos(2 * math.pi * k / sides), h - cap * 0.3, z + cap * math.sin(2 * math.pi * k / sides)),
                      tuple(c * 0.6 for c in col)) for k in range(sides)]
        crown = m.vert((x, h + cap * 0.45, z), col)
        for k in range(sides):
            m.tri(rim[k], rim[(k + 1) % sides], crown, "scatter", 1.0, (x, h - cap, z))
    return m


def scatter_starflower(seed, col):
    """A few tiny pale stars on thin stems: they stand out in the shade."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for n in range(4):
        x, z, h = rng.uniform(-0.13, 0.13), rng.uniform(-0.13, 0.13), rng.uniform(0.08, 0.24)
        lb.thin_blade(m, (x, 0.0, z), h, 0.012, rng.uniform(0, 6.28), 0.06, "scatter", (0.03, 0.07, 0.05), (0.08, 0.17, 0.11))
        centre = m.vert((x, h + 0.012, z), col)
        tips = [m.vert((x + 0.034 * math.cos(k * 1.2566), h, z + 0.034 * math.sin(k * 1.2566)), col) for k in range(5)]
        for k in range(5):
            m.tri(tips[k], centre, tips[(k + 2) % 5], "scatter")
    return m


def scatter_twigs(seed):
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    wood = (0.055, 0.045, 0.035)
    for n in range(3):
        a = rng.uniform(0, 6.28)
        pts = [(math.cos(a) * t + rng.uniform(-0.05, 0.05), 0.02 + rng.uniform(0.0, 0.05),
                math.sin(a) * t + rng.uniform(-0.05, 0.05)) for t in (-0.34, -0.1, 0.14, 0.36)]
        lb.sweep(m, pts, [0.022, 0.028, 0.02, 0.008], 3, "scatter", col_fn=lambda p, t: wood, caps=(False, False))
    return m


def scatter_leaves(seed):
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for n in range(9):
        x, z = rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3)
        a = rng.uniform(0, 6.28)
        size = rng.uniform(0.06, 0.11)
        tone = rng.uniform(0.6, 1.3)
        col = (0.1 * tone, 0.11 * tone, 0.055 * tone)
        dx, dz = math.cos(a) * size, math.sin(a) * size
        q = [m.vert((x - dx, 0.012, z - dz), col), m.vert((x + dz * 0.45, 0.02, z - dx * 0.45), col),
             m.vert((x + dx, 0.018 + rng.uniform(0, 0.02), z + dz), col), m.vert((x - dz * 0.45, 0.02, z + dx * 0.45), col)]
        m.tri(q[0], q[1], q[2], "scatter")
        m.tri(q[0], q[2], q[3], "scatter")
    return m


SCATTER = {
    "flower": [
        ("star_white", lambda: scatter_starflower(5101, (0.5, 0.62, 0.68))),
        ("star_blue", lambda: scatter_starflower(5102, (0.2, 0.42, 0.62))),
        ("cap_pale", lambda: scatter_mushrooms(5103, 4, (0.42, 0.44, 0.38))),
        ("cap_dun", lambda: scatter_mushrooms(5104, 3, (0.2, 0.15, 0.11))),
    ],
    "bush": [
        ("fern_a", lambda: scatter_fern(5201, 0.95, 8)),
        ("fern_b", lambda: scatter_fern(5202, 0.62, 9)),
        ("fern_c", lambda: scatter_fern(5203, 1.35, 7)),
    ],
    "pebble": [
        ("moss_stone_a", lambda: lb.pebbles(5301, 2, 0.06, 0.12, (0.07, 0.13, 0.09))),
        ("moss_stone_b", lambda: lb.pebbles(5302, 1, 0.09, 0.15, (0.11, 0.15, 0.14))),
        ("moss_stone_c", lambda: lb.pebbles(5303, 3, 0.04, 0.08, (0.1, 0.1, 0.09))),
    ],
    "debris": [
        ("twigs_a", lambda: scatter_twigs(5401)),
        ("leaves_a", lambda: scatter_leaves(5402)),
        ("leaves_b", lambda: scatter_leaves(5403)),
        ("twigs_b", lambda: scatter_twigs(5404)),
    ],
}


# ---------------------------------------------------------------------------------------------------------
# Far scenery: trunks as tall as the ancients' towers, roots that arch from one to another
# ---------------------------------------------------------------------------------------------------------

def vista_trunk(seed, height, radius, limbs):
    import root_forest
    m = lb.Mesh()
    m.far = True
    rng = np.random.RandomState(seed)
    lean = (rng.uniform(-0.14, 0.14) * height, rng.uniform(-0.14, 0.14) * height)

    def at(t):
        return (lean[0] * t * t, height * t, lean[1] * t * t)

    root_forest.strands(m, (0, -10, 0), (lean[0] * 0.8, height * 0.9, lean[1] * 0.8), radius * 1.05, seed + 40, 4, 2.6)
    knotted(m, [(0, -10, 0), at(0.2), at(0.45), at(0.72), at(1.0)],
            [radius * 1.1, radius * 0.75, radius * 0.66, radius * 0.56, radius * 0.3], 9, seed, ridge=0.22, caps=False)
    for k in range(limbs):
        t = 0.48 + 0.5 * k / limbs
        a = 2.4 * k + rng.uniform(-0.4, 0.4)
        x, y, z = at(t)
        reach = radius * rng.uniform(3.5, 6.5)
        end = (x + reach * math.cos(a), y + reach * rng.uniform(0.1, 0.6), z + reach * math.sin(a))
        bend = rng.uniform(-0.35, 0.35)
        knotted(m, [(x, y - radius, z), ((x + end[0]) / 2 + reach * bend * 0.4, (y + end[1]) / 2 + reach * 0.24, (z + end[2]) / 2),
                    (end[0] * 0.9 + x * 0.1, end[1] - reach * 0.04, end[2] * 0.9 + z * 0.1), end],
                [radius * 0.52, radius * 0.24, radius * 0.16, radius * 0.06], 6, seed + k, caps=False)
        # The head of leaves at its end, and a lesser one inward.
        root_forest.cloud(m, (end[0], end[1] + radius * 0.4, end[2]), radius * rng.uniform(1.8, 2.6), seed + 50 + k * 5)
        root_forest.lump(m, (end[0] * 0.7 + x * 0.3, end[1] + radius * 0.9, end[2] * 0.7 + z * 0.3), radius * 1.5,
                         seed + 80 + k, 0.85, 0.45)
    root_forest.cloud(m, at(1.02), radius * 2.8, seed + 97)
    return m


def vista_bow(seed, span, height, radius):
    """A root that arches over the land, one end to the other."""
    m = lb.Mesh()
    m.far = True
    rng = np.random.RandomState(seed)
    pts, radii = [], []
    for i in range(17):
        t = i / 16.0
        pts.append((-span / 2 + span * t, height * math.sin(math.pi * t), math.sin(t * 8 + seed) * radius * 1.2))
        radii.append(radius * (0.7 + 0.25 * abs(1 - 2 * t) ** 2))
    knotted(m, pts, radii, 10, seed, ridge=0.1, caps=False)
    for k in range(3):
        wound = [(x, y + math.cos(i * 0.62 + k * 2.1) * radii[i] * 0.85, z + math.sin(i * 0.62 + k * 2.1) * radii[i] * 0.85)
                 for i, (x, y, z) in enumerate(pts)]
        knotted(m, wound, [r * 0.42 for r in radii], 6, seed + 30 + k, ridge=0.15, caps=False)
    for k in range(9):
        i = rng.randint(3, 14)
        x, y, z = pts[i]
        drop = rng.uniform(0.3, 0.75) * y
        knotted(m, [(x, y - radius * 0.5, z), (x + rng.uniform(-8, 8), y - drop * 0.6, z), (x, y - drop, z)],
                [radius * 0.13, radius * 0.08, radius * 0.02], 4, seed + k)
    return m


VISTA = [
    ("trunk_great", lambda: vista_trunk(6101, 900.0, 62.0, 8), {"min_distance": 900, "max_distance": 2200, "count": [1, 2]}),
    ("trunk_a", lambda: vista_trunk(6102, 420.0, 30.0, 6), {"min_distance": 620, "max_distance": 1600, "count": [3, 4]}),
    ("trunk_b", lambda: vista_trunk(6103, 300.0, 22.0, 5), {"min_distance": 560, "max_distance": 1300, "count": [3, 4]}),
    ("bow_a", lambda: vista_bow(6104, 700.0, 250.0, 26.0), {"min_distance": 700, "max_distance": 1800, "count": [1, 2]}),
    ("hills_a", lambda: lb.vista_mountains(6105, 2600.0, 240.0, 420.0), {"min_distance": 1700, "max_distance": 3600, "count": [1, 1]}),
]


def smooth_crowns():
    """The masses of the crowns are lit as round bodies, not as the facets they are made of."""
    flat_shaded = lb.mesh_object

    def shaded(name, m, materials):
        made = flat_shaded(name, m, materials)
        made.data.polygons.foreach_set("use_smooth", [mat == "crown" or i in m.smooth or all(
            v in m.nrm for v in m.f[i]) for i, mat in enumerate(m.mat)])
        return made

    lb.mesh_object = shaded


# A model is solid to players as it is drawn, but enemies know only the height grid, which holds the model within
# the boxes (PieceSolid). So whatever stands at walking height has to be inside one.
COVER_LOW, COVER_HIGH = 0.45, 1.8  # over the ground: below it is stepped over, above it walked under
COVER_CELL = 1.0
COVER_STEP = 0.2  # between the points taken of a face
# Cells whose tops differ by less share a box: the limit of a box must stay close over what it holds.
COVER_LEVEL = 0.8
COVER_GAP = 0.9  # a little under PieceSolid.GAP
COVER_CLIMB = 1.5  # round the ledges of a piece that is climbed
COVER_SLACK = 0.05  # how far the limit of a box stands over what it holds
# The ring along the footprint stays free: pieces have to meet on open ground.
COVER_RIM = 1.0


# Leaves are seen and not stood on: they go into a node of their own, "<id>_leaves", which PieceSolid leaves out,
# or a player would sit on a crown that the enemies' grid knows nothing of.
FOLIAGE = ("crown", "sprig", "leaf", tk.LEAF)


def part_of(m, faces):
    """A mesh of these faces of `m`."""
    out, moved = lb.Mesh(), {}
    for i in faces:
        out.take(m, i, moved)
    return out


def part_leaves(foliage=FOLIAGE):
    """Writes the foliage of a piece's props (the materials of `foliage`) as a node beside them, which is not solid."""
    plain_object, plain_export = lb.mesh_object, lb.export_objects
    leaves = []

    def mesh_object(name, m, materials):
        if not name.endswith("_props"):
            return plain_object(name, m, materials)
        green = [i for i, mat in enumerate(m.mat) if mat in foliage]
        if not green:
            return plain_object(name, m, materials)
        leaves.append(plain_object(name[:-len("_props")] + "_leaves", part_of(m, green), materials))
        return plain_object(name, part_of(m, [i for i, mat in enumerate(m.mat) if mat not in foliage]), materials)

    def export_objects(path, objects):
        plain_export(path, objects + leaves)
        leaves.clear()

    lb.mesh_object, lb.export_objects = mesh_object, export_objects


def cover(spec, h, props):
    """Adds boxes over every part of the solid meshes that stands at walking height outside them."""
    if not props.boxes:
        return  # lies on the ground: nothing of it is solid
    w, d = spec["size"]
    ground = lb.ground_fn(h, w, d)
    cols, rows = int(round((w * 10) / COVER_CELL)), int(round((d * 10) / COVER_CELL))
    tops = {}
    own = list(props.boxes)
    for mesh in (props.solid, props.aerial):
        verts = np.array(mesh.v, float)
        for tri, mat in zip(mesh.f, mesh.mat):
            if mat in FOLIAGE:
                continue
            a, b, c = verts[list(tri)]
            longest = max(np.linalg.norm(a - b), np.linalg.norm(b - c), np.linalg.norm(c - a))
            n = max(int(math.ceil(longest / COVER_STEP)), 1)
            for i in range(n + 1):
                for j in range(n + 1 - i):
                    x, y, z = a + (b - a) * (i / n) + (c - a) * (j / n)
                    if abs(x) > w * 5 - COVER_RIM or abs(z) > d * 5 - COVER_RIM:
                        continue
                    if not COVER_LOW < y - ground(x, z) < COVER_HIGH:
                        continue
                    # The grid goes on up from a box of the piece's own by itself (PieceSolid.GAP): a second box
                    # over it would lift what that one holds.
                    if any(abs(x - bx) <= sx / 2 and abs(z - bz) <= sz / 2 and y <= by + sy / 2 + COVER_GAP
                           for bx, by, bz, sx, sy, sz in own):
                        continue
                    k = (int((x + w * 5) / COVER_CELL), int((z + d * 5) / COVER_CELL))
                    tops[k] = max(tops.get(k, -1e9), y)
    # A new box lifts whatever of the model is under it to its own limit, a ledge below it too: a cell that reaches
    # over a box of the piece's own takes no more than that one holds.
    most = {}
    for (i, j) in tops:
        x0, z0 = i * COVER_CELL - w * 5, j * COVER_CELL - d * 5
        most[(i, j)] = min([by + sy / 2 for bx, by, bz, sx, sy, sz in own
                            if bx - sx / 2 < x0 + COVER_CELL and bx + sx / 2 > x0
                            and bz - sz / 2 < z0 + COVER_CELL and bz + sz / 2 > z0] or [1e9])
    tops = {k: y for k, y in tops.items() if y + COVER_SLACK <= most[k]}
    # Where a piece is climbed (a ledge in the air, or a block too high to jump onto without a step), the way up is
    # from the ground beside its ledges and low blocks: nothing is added round those.
    perches = [(bx, by - sy / 2 - ground(bx, bz), by + sy / 2 - ground(bx, bz), bz, sx, sz)
               for bx, by, bz, sx, sy, sz in own if min(sx, sz) >= 1.4]
    if any(low > 0.3 for bx, low, high, bz, sx, sz in perches) or (
            any(1.7 < high < 3.5 for bx, low, high, bz, sx, sz in perches) and sum(high < 3.5 for _, _, high, _, _, _ in perches) > 1):
        steps = [(bx, bz, sx / 2 + COVER_CLIMB, sz / 2 + COVER_CLIMB) for bx, low, high, bz, sx, sz in perches
                 if low > 0.3 or 0.8 < high < 3.5]
        tops = {(i, j): y for (i, j), y in tops.items()
                if not any(abs((i + 0.5) * COVER_CELL - w * 5 - bx) < rx and abs((j + 0.5) * COVER_CELL - d * 5 - bz) < rz
                           for bx, bz, rx, rz in steps)}
    taken = set()
    for k in sorted(tops, key=lambda q: (q[1], q[0])):
        if k in taken:
            continue
        i, j = k
        low = high = tops[k]

        def fits(cells):
            nonlocal low, high
            if any(q in taken or q not in tops for q in cells):
                return False
            lo = min([low] + [tops[q] for q in cells])
            hi = max([high] + [tops[q] for q in cells])
            if hi - lo > COVER_LEVEL or hi + COVER_SLACK > min(most[q] for q in cells + [k]):
                return False
            low, high = lo, hi
            return True

        i1, j1 = i + 1, j + 1
        # A strip, one cell wide: the top of a box wide both ways is a spot for chests (Level.high_points), and
        # these are only the outlines of wood.
        while i1 < cols and fits([(i1, j)]):
            i1 += 1
        while i1 == i + 1 and j1 < rows and fits([(i, j1)]):
            j1 += 1
        taken.update((q, r) for q in range(i, i1) for r in range(j, j1))
        x0, x1 = i * COVER_CELL - w * 5, i1 * COVER_CELL - w * 5
        z0, z1 = j * COVER_CELL - d * 5, j1 * COVER_CELL - d * 5
        floor = min(ground(x, z) for x in (x0, x1) for z in (z0, z1)) - 0.3
        box(props, (x0 + x1) / 2, (z0 + z1) / 2, x1 - x0, z1 - z0, floor, high + COVER_SLACK)


def cover_models():
    plain = lb.build_piece

    def built(spec):
        f, h, props = plain(spec)
        cover(spec, h, props)
        return f, h, props

    lb.build_piece = built


def keep_boxes(out_dir=DEFAULT_OUT):
    """The boxes of a piece stay as they are written down, whatever shape its wood is given: they are what the
    game's rules and both sides of a match agree on. A piece not written down yet gets its boxes from its model, and
    so does every piece with `--new-boxes`."""
    if "--new-boxes" in sys.argv:
        return
    path = os.path.join(out_dir, "blocks.json")
    if not os.path.exists(path):
        return
    with open(path) as fh:
        written = {q["id"]: q["boxes"] for q in json.load(fh)["pieces"]}
    plain = lb.build_piece

    def built(spec):
        f, h, props = plain(spec)
        if spec["id"] in written:
            props.boxes = [list(b) for b in written[spec["id"]]]
        return f, h, props

    lb.build_piece = built


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "--" not in sys.argv:
        sys.argv += ["--"]
    if "--out" not in argv:
        sys.argv += ["--out", DEFAULT_OUT]
    sys.argv += ["--no-verify"]
    lb.MATERIALS.update(MATERIALS)
    lb.MATERIALS.update(tk.MATERIALS)
    lb.SPECS.clear()
    lb.catalogue = lambda: (catalogue(), root_forest.catalogue())
    lb.SCATTER = SCATTER
    lb.VISTA = VISTA + root_forest.VISTA
    smooth_crowns()
    cover_models()
    keep_boxes()
    part_leaves()
    lb.main()


if __name__ == "__main__":
    # root_forest takes its parts from this file by name, so it must be one module, not two.
    sys.modules["root_blocks"] = sys.modules["__main__"]
    import root_forest
    main()
