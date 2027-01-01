"""Builds the hidden altar (mods/core/void_altar.gd). On its far side from the map, under a broken ring of stone, two
hooded figures of the ancients bow to a bowl of blood.

    void_altar_rocks   the altar against boulders of the planet
    void_altar_ruin    the altar against fallen blocks of the ancients, for planets built over by them
    void_altar_floor   the round floor under it, with the channels the blood runs by

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/void_altar.py -- --out mods/core/models

The materials "rock" and "native_stone" are those of every level's pieces: the game draws them as the stone of the planet
they stand on (RelicMaterials), with its ground climbing up their feet. The blood is "void_flow", which runs once the
altar has had its own (void_altar_blood.gdshader), and "void_weep", which always runs from the hands of the figures.
Godot space: Y up, the altar faces +Z, the heap is towards -Z. Nothing tall reaches out of `body_size` of the map object;
the floor does, and the game lays it along the ground.
"""

import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_structures as bs  # noqa: E402
import level_blocks as lb  # noqa: E402
import scene_blocks as sb  # noqa: E402
import stone  # noqa: E402

# Nothing hangs over a slope: the feet reach this deep.
DEEP = -0.7
STONE, ROCK, FLOW, WEEP = "native_stone", "rock", "void_flow", "void_weep"
# The middle of the bowl, its lip and how wide it is; the height of the blood in it. The game knows the same numbers.
BOWL_AT = (0.0, 0.85)
LIP, WIDE = 1.38, 0.66
# The ring: its middle (x, y, z) and radius.
RING = (0.0, 2.75, 0.22)
RADIUS = 1.98
# The floor: the top of its slabs and its blood.
FLOOR, BLOOD_AT = 0.15, 0.1
# The channels run out from under the bowl: degrees from the front, how far, how wide.
CHANNELS = ((0.0, 5.6, 0.42), (42.0, 4.2, 0.2), (-42.0, 4.2, 0.2), (95.0, 4.2, 0.18), (-95.0, 4.2, 0.18))
RING_CHANNEL = (4.05, 0.17)


def boulder(m, x, z, sx, sz, top, seed, mat=ROCK):
    lb.rock_part(m, [x, (top + DEEP) / 2, z, sx, top - DEEP, sz], seed, mat)


def block(m, x, z, sx, sz, y0, y1, yaw, tip, seed, tone=0.9):
    """A hewn block, turned by `yaw` and tipped: (fall along its width, fall along its depth), metres."""
    rng = np.random.RandomState(seed)
    c, s = math.cos(yaw), math.sin(yaw)
    rings = []
    for y in (y0, y1):
        ring = []
        for px, _, pz in lb.cut_rect(-sx / 2, sx / 2, -sz / 2, sz / 2, 0.1 * min(sx, sz), 0.0):
            lift = tip[0] * px / sx + tip[1] * pz / sz
            ring.append((x + c * px - s * pz, y + lift, z + s * px + c * pz))
        rings.append(ring)
    faces = lb.chip(lb.prism(rings, 1.15), rng, 0.3 * min(sx, sz), 3, 0.7)
    lb.add_solid(m, faces, STONE, rng, tone)


def disc(m, x, y, z, rings, mat, sides=14, tone=1.0):
    """A turned shape from (radius, height) pairs, outside in."""
    was = None
    for r, h in rings:
        ring = [m.vert((x + r * math.cos(math.tau * k / sides), y + h, z + r * math.sin(math.tau * k / sides))) for k in range(sides)]
        if was:
            for k in range(sides):
                n = (k + 1) % sides
                m.quad(was[k], ring[k], ring[n], was[n], mat, tone)
        was = ring
    return was


def strip(m, points, wide, mat):
    """A ribbon of blood through the points, `wide` across, lying flat or hanging down."""
    was = None
    for k, p in enumerate(points):
        p = np.array(p, float)
        way = np.array(points[min(k + 1, len(points) - 1)], float) - np.array(points[max(k - 1, 0)], float)
        across = np.array((way[2], 0.0, -way[0]))
        if np.linalg.norm(across) < 0.2 * np.linalg.norm(way):  # a fall: across is left to right
            across = np.array((1.0, 0.0, 0.0))
        across *= 0.5 * wide / np.linalg.norm(across)
        now = [m.vert(tuple(p - across)), m.vert(tuple(p + across))]
        if was:
            m.quad(was[0], now[0], now[1], was[1], mat)
            m.quad(was[1], now[1], now[0], was[0], mat)
        was = now


def line(a, b, step=0.35):
    a, b = np.array(a, float), np.array(b, float)
    n = max(1, int(np.linalg.norm(b - a) / step))
    return [tuple(a + (b - a) * k / n) for k in range(n + 1)]


def altar(m, rng):
    """Steps, a thick stem, a broad bowl, and the blood that spills over its lip."""
    x, z = BOWL_AT
    lb.box_part(m, [0.0, (0.28 + DEEP) / 2, z, 2.5, 0.28 - DEEP, 1.4], STONE, 0.07, rng, 0.85)
    lb.box_part(m, [0.0, 0.42, z, 1.6, 0.3, 1.0], STONE, 0.07, rng, 0.75)
    disc(m, x, 0.5, z, ((0.5, 0.0), (0.34, 0.14), (0.28, 0.4), (0.4, 0.5), (WIDE * 0.75, 0.62), (WIDE, 0.8), (WIDE + 0.05, 0.9),
                        (WIDE - 0.08, 0.92), (WIDE - 0.14, 0.82), (0.2, 0.74)), STONE, 18, 1.05)
    disc(m, x, 0.0, z, ((WIDE - 0.1, LIP - 0.05), (0.3, LIP - 0.035), (0.001, LIP - 0.03)), FLOW, 18)
    # Four dogteeth round the lip.
    for a in (0.8, 2.35, -2.35, -0.8):
        cx, cz = x + (WIDE - 0.02) * math.sin(a), z + (WIDE - 0.02) * math.cos(a)
        disc(m, cx, LIP - 0.08, cz, ((0.09, 0.0), (0.05, 0.18), (0.001, 0.4)), STONE, 5, 0.9)
    # Over the lip in three falls: forward, and to both sides; each ends on the step below and runs on to the floor.
    for a, wide in ((0.0, 0.34), (1.57, 0.2), (-1.57, 0.2)):
        sx, cz = math.sin(a), math.cos(a)
        lip = [(x + sx * r, y, z + cz * r) for r, y in ((WIDE - 0.18, LIP - 0.045), (WIDE - 0.08, LIP + 0.04), (WIDE + 0.07, LIP + 0.01),
                                                        (WIDE + 0.11, LIP - 0.2), (WIDE + 0.13, 0.9), (WIDE + 0.15, 0.6))]
        far = 0.76 if a == 0.0 else 1.3
        lip += [(x + sx * far, 0.3, z + cz * far), (x + sx * (far + 0.03), BLOOD_AT, z + cz * (far + 0.03))]
        strip(m, lip, wide, FLOW)


def ring(m, rng):
    """The broken ring over the altar, the sign on the doors of the station, as tall as two men: hewn stones on end."""
    x, y, z = RING
    n = 22
    for k in range(n):
        if k in (3, 4):
            continue
        a, b = math.tau * k / n, math.tau * (k + 1) / n - 0.012
        inner, outer = RADIUS - 0.2 + rng.uniform(-0.02, 0.02), RADIUS + 0.22 + rng.uniform(-0.05, 0.12)
        back, front = z - 0.28 + rng.uniform(-0.04, 0.04), z + 0.14 + rng.uniform(-0.05, 0.05)
        faces = [[(x + r * math.cos(w), y + r * math.sin(w), d) for w, r in ((a, inner), (a, outer), (b, outer), (b, inner))] for d in (back, front)]
        lb.add_solid(m, lb.chip(lb.prism(faces), rng, 0.09, 2, 0.5), STONE, rng, 0.9 + rng.uniform(-0.12, 0.12))
        # A tooth of the ring's inner side, every other stone.
        if k % 2 == 0:
            w = (a + b) / 2
            tip = [(x + r * math.cos(v), y + r * math.sin(v), d) for v, r, d in ((w - 0.06, inner, z - 0.1), (w + 0.06, inner, z - 0.1), (w, inner - 0.3, z - 0.02))]
            rings = [[(px, py, pz) for px, py, pz in tip], [(px, py, pz + 0.12) for px, py, pz in tip]]
            lb.add_solid(m, lb.prism(rings), STONE, rng, 0.75)
    # The two stones that fell out of it.
    block(m, 2.35, -0.25, 0.75, 0.42, DEEP, 0.55, 0.7, (0.28, 0.1), 31, 0.85)
    block(m, 2.75, 0.75, 0.5, 0.4, DEEP, 0.22, -0.4, (0.12, -0.1), 32, 0.8)


def figures():
    """One of the two hooded figures, carved as the guards of the altar of challenge are (build_structures.guard):
    points and faces in Godot space, as large as it stands here."""
    out = []
    for side, seed in ((1, 3), (-1, 14)):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        b = stone.Block((-3.8, -2.4, DEEP * 3 - 0.1), (3.8, 1.6, 7.7), 0.045)
        bs.guard(b, side, seed)
        bs.settle(b)
        obj = stone.finish([b.carve(13000)], "figure")
        points = [(v.co.x, v.co.y, v.co.z) for v in obj.data.vertices]
        worn = [0.0] * len(points)
        for loop, c in zip(obj.data.loops, obj.data.color_attributes.active_color.data):
            worn[loop.vertex_index] = 1.0 - c.color[0]
        faces = [list(f.vertices) for f in obj.data.polygons]
        out.append((side, points, faces, worn))
    return out


# How large they stand, how far from the middle, and how far forward.
FIGURE, APART_BY, FORWARD = 0.4, 1.28, 0.86


def put_figures(m, carved):
    for side, points, faces, worn in carved:
        # Seen from the front the first of them is on the viewer's left.
        ids = [m.vert((-x * FIGURE - side * APART_BY, z * FIGURE, y * FIGURE + FORWARD), (1.0, w, 1.0)) for (x, y, z), w in zip(points, worn)]
        for f in faces:
            for k in range(1, len(f) - 1):
                m.tri(ids[f[0]], ids[f[k]], ids[f[k + 1]], STONE)
        # What runs from its hands: down to the step and the floor.
        hand = -side * (APART_BY + 0.13 * FIGURE)
        inward = side * 0.05
        for z, wide in ((FORWARD - 0.07, 0.12), (FORWARD + 0.09, 0.08)):
            strip(m, [(hand, 5.4 * FIGURE, z), (hand + inward, 5.1 * FIGURE, z), (hand + inward * 1.5, 1.3, z), (hand + inward * 2.0, 0.34, z + 0.06),
                      (hand + inward * 2.6, BLOOD_AT, z + 0.12)], wide, WEEP)


def floor():
    """Rows of wedge slabs round the altar, open where the channels run, the outermost broken and half gone."""
    m, rng = lb.Mesh(), np.random.RandomState(73)
    x0, z0 = BOWL_AT
    rows = ((0.5, 1.75), (1.82, 2.85), (2.92, RING_CHANNEL[0] - RING_CHANNEL[1]), (RING_CHANNEL[0] + RING_CHANNEL[1], 5.15), (5.22, 5.9))
    for row, (inner, outer) in enumerate(rows):
        cuts = sorted(a % 360.0 for a, far, _ in CHANNELS if far > inner + 0.1)
        for first, last in zip(cuts, cuts[1:] + [cuts[0] + 360.0]):
            half = lambda at: next(math.degrees(w / 2 / max(inner, 0.9)) for a, _, w in CHANNELS if abs((a - at + 180.0) % 360.0 - 180.0) < 0.1)
            lo, hi = first + half(first), last - half(last)
            count = max(1, int(math.radians(hi - lo) * (inner + outer) / 2 / 1.15))
            for k in range(count):
                if row >= 3 and rng.uniform() < 0.12 * (row - 2):
                    continue
                mid = math.radians(lo + (hi - lo) * (k + 0.5) / count)
                if math.hypot(outer * math.sin(mid), outer * math.cos(mid) - 5.75) < 1.35:  # the pool is there
                    continue
                a, b = math.radians(lo + (hi - lo) * k / count + 0.5), math.radians(lo + (hi - lo) * (k + 1) / count - 0.5)
                top = FLOOR + rng.uniform(-0.03, 0.025)
                far = outer + (rng.uniform(-0.35, 0.1) if row == len(rows) - 1 else 0.0)
                tone = (0.98, 1.08, 1.02, 0.92, 0.86)[row] + rng.uniform(-0.08, 0.08)
                at = lambda w, r, y: (x0 + r * math.sin(w), y, z0 + r * math.cos(w))  # noqa: E731
                # In three straight pieces: a solid has to be convex to be wound the right way out.
                for t in range(3):
                    v, w = a + (b - a) * t / 3, a + (b - a) * (t + 1) / 3
                    rim = 0.04
                    v2, w2 = v + (rim / far if t == 0 else 0.0), w - (rim / far if t == 2 else 0.0)
                    faces = lb.prism([[at(v, inner, y), at(w, inner, y), at(w, far, y), at(v, far, y)] for y in (-0.35, top - rim)]
                                     + [[at(v2, inner + rim, top), at(w2, inner + rim, top), at(w2, far - rim, top), at(v2, far - rim, top)]], 1.0)
                    lb.add_solid(m, faces, STONE, rng, tone, bottom=False)
    # The blood: down every channel, round the ring of it, and in a pool before the front.
    for degrees, far, wide in CHANNELS:
        a = math.radians(degrees)
        end = (x0 + far * math.sin(a), BLOOD_AT, z0 + far * math.cos(a))
        strip(m, line((x0, BLOOD_AT, z0), end), wide * 0.92, FLOW)
    r, wide = RING_CHANNEL
    strip(m, [(x0 + r * math.sin(math.tau * k / 64), BLOOD_AT - 0.004, z0 + r * math.cos(math.tau * k / 64)) for k in range(65)], wide * 1.5, FLOW)
    disc(m, x0, 0.0, z0 + 5.75, ((0.75, BLOOD_AT - 0.01), (0.4, BLOOD_AT + 0.004), (0.001, BLOOD_AT + 0.006)), FLOW, 20)
    disc(m, x0, 0.0, z0 + 5.75, ((1.02, -0.3), (1.0, FLOOR + 0.04), (0.82, FLOOR + 0.04), (0.74, 0.0)), STONE, 20, 0.6)
    # Stumps of stones that stood round the rim.
    for k, degrees in enumerate((28, 66, 122, 158, -30, -70, -118, -150)):
        a = math.radians(degrees)
        r = 6.0 + rng.uniform(-0.2, 0.25)
        block(m, x0 + r * math.sin(a), z0 + r * math.cos(a), 0.5, 0.34, -0.4, 0.35 + 0.45 * rng.uniform(), a + 0.3, (0.18, 0.1 * (-1) ** k), 40 + k, 0.65)
    return m


def seal(m, rng):
    ring(m, rng)


def rocks():
    m, rng = lb.Mesh(), np.random.RandomState(71)
    for args in ((-1.35, -0.7, 2.2, 1.4, 1.9, 11), (1.25, -0.75, 2.2, 1.3, 1.55, 12), (0.05, -0.95, 1.7, 1.0, 2.3, 13), (-2.3, 0.0, 1.0, 1.1, 0.95, 14),
                 (-2.55, -0.9, 0.9, 0.8, 0.6, 16), (2.5, -1.0, 0.9, 0.8, 0.5, 17), (0.6, -1.6, 0.9, 0.6, 0.4, 20)):
        boulder(m, *args)
    altar(m, rng)
    seal(m, rng)
    return m


def ruin():
    m, rng = lb.Mesh(), np.random.RandomState(72)
    block(m, -1.3, -0.55, 2.1, 1.3, DEEP, 1.5, 0.12, (0.35, -0.1), 21)
    block(m, 1.25, -0.6, 1.9, 1.3, DEEP, 1.15, -0.2, (-0.3, 0.15), 22)
    block(m, 0.0, -0.7, 1.5, 0.9, DEEP, 2.1, 0.05, (0.25, 0.0), 23, 0.8)
    block(m, -1.05, -0.75, 1.5, 0.7, 1.5, 2.15, 0.45, (-0.25, 0.2), 24, 1.0)
    block(m, -2.3, 0.0, 0.8, 0.9, DEEP, 0.7, 0.3, (0.2, 0.2), 25)
    block(m, -2.5, -1.0, 0.8, 0.7, DEEP, 0.4, 0.9, (0.1, 0.1), 28)
    altar(m, rng)
    seal(m, rng)
    return m


def shade(m):
    """The vertex colours of the hewn stone: red how much light gets there, green how worn it is, as the figures have it
    from stone.finish; the edges of the blocks are found here. What void_altar_stone.gdshader reads."""
    points = [Vector(v) for v in m.v]
    tree = BVHTree.FromPolygons(points, m.f)
    rng = np.random.RandomState(5)
    rays = [Vector(d).normalized() for d in rng.normal(size=(40, 3))]
    for f, mat in zip(m.f, m.mat):
        if mat != STONE:
            continue
        normal = (points[f[1]] - points[f[0]]).cross(points[f[2]] - points[f[0]])
        if normal.length < 1e-9:
            continue
        normal.normalize()
        mid = (points[f[0]] + points[f[1]] + points[f[2]]) / 3.0
        for i in f:
            if m.col[i][2] < 1.0:
                continue
            start = points[i].lerp(mid, 0.04) + normal * 0.015
            shut = light = 0.0
            for d in rays:
                up = d.dot(normal)
                if up <= 0.0:
                    continue
                light += up
                hit = tree.ray_cast(start, d, 0.9)
                if hit[0]:
                    shut += up * (1.0 - hit[3] / 0.9)
            m.col[i] = (max(0.0, 1.0 - 1.5 * shut / light), m.col[i][1], 0.0)


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    out = args[args.index("--out") + 1]
    carved = figures()
    blood = (FLOW, WEEP)
    for mat in blood:
        lb.MATERIALS[mat] = ((0.1, 0.004, 0.006), 0.0, False)
    lb._clear_scene()
    materials = lb.make_materials()
    for name, make in (("void_altar_rocks", rocks), ("void_altar_ruin", ruin), ("void_altar_floor", floor)):
        m = make()
        if make != floor:
            put_figures(m, carved)
        hewn = {v: m.col[v] for f, mat in zip(m.f, m.mat) if mat == STONE for v in f}
        lb.weather(m, lambda x, z: 0.0, 77, 0.5)
        for i in {v for f, mat in zip(m.f, m.mat) if mat in blood for v in f}:
            m.col[i] = (1.0, 1.0, 1.0)
        for i, was in hewn.items():  # blocks are worn a little all over
            m.col[i] = (1.0, 0.25 if was[1] == 1.0 else was[1], 1.0)
        shade(m)
        lb._clear_scene()
        obj = lb.mesh_object(name, m, materials)
        for p in obj.data.polygons:
            p.use_smooth = True
        obj.data.set_sharp_from_angle(angle=math.radians(32.0))
        lb.export_objects(os.path.join(out, name + ".glb"), [obj])
        size = [(min(v[k] for v in m.v), max(v[k] for v in m.v)) for k in range(3)]
        print("[altar] %s: %d triangles, x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f" % (name, m.tris(), *[a for s in size for a in s]))


if __name__ == "__main__":
    main()
