"""Builds the hidden altar (mods/core/void_altar.gd). From the map it is a heap like any other of the planet; the altar
leans against its far side, and only who walks round the heap sees it.

    void_altar_rocks   boulders of the planet with a broken standing stone among them
    void_altar_ruin    fallen blocks of the ancients, for planets built over by them

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/void_altar.py -- --out mods/core/models

The materials "rock" and "native_stone" are those of every level's pieces: the game draws them as the stone of the planet
they stand on (RelicMaterials), with its ground climbing up their feet. "void_bowl" is what the blood fills. Godot space:
Y up, the altar faces +Z, the heap is towards -Z. All of it stays inside `body_size` of the map object, but for small
stones at its feet.
"""

import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import level_blocks as lb  # noqa: E402
import scene_blocks as sb  # noqa: E402

# Nothing hangs over a slope: the feet reach this deep.
DEEP = -0.7
STONE, ROCK, BOWL = "native_stone", "rock", "void_bowl"
# The top of the slab, and the middle of the bowl on it.
TOP = 0.98
BOWL_AT = (0.0, 0.78)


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


def altar(m, rng):
    """Two steps sunk in the ground, a narrow block, a broad slab with a bowl and the groove the blood runs off by."""
    lb.box_part(m, [0.0, (0.16 + DEEP) / 2, 0.72, 2.3, 0.16 - DEEP, 1.16], STONE, 0.05, rng)
    lb.box_part(m, [0.0, 0.45, 0.62, 1.34, 0.62, 0.74], STONE, 0.05, rng, 0.8)
    slab = lb.prism([lb.cut_rect(-1.0, 1.0, 0.2, 1.26, 0.07, 0.74), lb.cut_rect(-1.04, 1.04, 0.16, 1.3, 0.09, 0.82),
                     lb.cut_rect(-1.0, 1.0, 0.2, 1.26, 0.07, TOP)], 1.05)
    lb.add_solid(m, lb.chip(slab, rng, 0.2, 2, 0.5), STONE, rng, 0.95)
    x, z = BOWL_AT
    disc(m, x, TOP, z, ((0.4, -0.02), (0.38, 0.1), (0.3, 0.1), (0.26, 0.05)), STONE, tone=1.15)
    last = disc(m, x, TOP, z, ((0.27, 0.055), (0.001, 0.055)), BOWL)
    del last
    # The groove: from the lip of the bowl over the edge of the slab, down its face.
    for (x0, y0, z0), (x1, y1, z1), w in (((0.0, TOP + 0.006, z + 0.36), (0.0, TOP + 0.006, 1.262), 0.05),
                                          ((0.0, TOP + 0.006, 1.262), (0.0, 0.83, 1.306), 0.05),
                                          ((0.0, 0.83, 1.306), (0.0, 0.73, 1.268), 0.035)):
        ids = [m.vert(p) for p in ((x0 - w, y0, z0), (x0 + w, y0, z0), (x1 + w, y1, z1), (x1 - w, y1, z1))]
        m.tri(ids[0], ids[2], ids[1], BOWL)
        m.tri(ids[0], ids[3], ids[2], BOWL)


def seal(m, rng, x=0.0, y=1.62, z=0.06, r=0.46):
    """The broken ring over the altar, cut in a slab that leans on the heap: the sign on the doors of the station."""
    back = [[(px, py, pz - 0.1 * (py - 0.9)) for px, py, pz in ring] for ring in (
        [(-0.82, 0.6, -0.3), (0.82, 0.6, -0.3), (0.82, 0.6, 0.06), (-0.82, 0.6, 0.06)],
        [(-0.7, 2.2, -0.28), (0.66, 2.12, -0.28), (0.66, 2.12, 0.02), (-0.7, 2.2, 0.02)])]
    lb.add_solid(m, lb.chip(lb.prism(back, 1.15), rng, 0.3, 2, 1.0), STONE, rng, 0.85)
    n = 20
    for k in range(n):
        if k in (3, 4, 5):
            continue
        a, b = math.tau * k / n, math.tau * (k + 1) / n
        faces = []
        for w in (a + 0.02, b - 0.02):
            c, s = math.cos(w), math.sin(w)
            lean = -0.1 * (y + r * s - 0.9)
            faces.append([(x + c * q, y + s * q, z + lean + d) for q, d in ((r - 0.07, -0.04), (r + 0.07, -0.04), (r + 0.05, 0.05), (r - 0.05, 0.05))])
        lb.add_solid(m, lb.prism(faces), STONE, rng, 1.2)


def rocks():
    m, rng = lb.Mesh(), np.random.RandomState(71)
    for args in ((-1.25, -0.45, 2.3, 1.6, 1.95, 11), (1.2, -0.5, 2.3, 1.5, 1.6, 12), (0.05, -0.75, 1.7, 1.1, 2.35, 13), (-2.0, 0.55, 1.1, 1.2, 0.95, 14),
                 (1.95, 0.6, 1.1, 1.1, 0.75, 15), (-2.55, -0.9, 0.9, 0.8, 0.6, 16), (2.5, -1.0, 0.9, 0.8, 0.5, 17), (-1.45, 1.35, 0.6, 0.5, 0.3, 18),
                 (1.5, 1.45, 0.7, 0.5, 0.26, 19), (0.6, -1.5, 0.9, 0.6, 0.4, 20)):
        boulder(m, *args)
    p = lb.Props(5)
    sb.stele(p, 1.05, -0.35, 0.72, 0.5, 2.3, lean=(0.42, -0.1), yaw=0.35, taper=0.8, seed=6, slant=(0.35, 0.1), band=False)
    altar(m, rng)
    seal(m, rng)
    return lb.merged(m, p.solid)


def ruin():
    m, rng = lb.Mesh(), np.random.RandomState(72)
    block(m, -1.3, -0.55, 2.1, 1.3, DEEP, 1.5, 0.12, (0.35, -0.1), 21)
    block(m, 1.25, -0.6, 1.9, 1.3, DEEP, 1.15, -0.2, (-0.3, 0.15), 22)
    block(m, 0.0, -0.7, 1.5, 0.9, DEEP, 2.1, 0.05, (0.25, 0.0), 23, 0.8)
    block(m, -1.05, -0.6, 1.5, 0.8, 1.5, 2.15, 0.45, (-0.25, 0.2), 24, 1.0)
    block(m, -2.05, 0.55, 0.9, 1.1, DEEP, 0.7, 0.3, (0.2, 0.2), 25)
    block(m, 2.0, 0.55, 1.0, 0.9, DEEP, 0.55, -0.5, (-0.2, 0.1), 26, 0.8)
    block(m, 1.6, 1.4, 0.7, 0.5, DEEP, 0.22, 0.7, (0.1, 0.1), 27)
    block(m, -2.5, -1.0, 0.8, 0.7, DEEP, 0.4, 0.9, (0.1, 0.1), 28)
    p = lb.Props(8)
    sb.stele(p, 1.1, -0.45, 0.8, 0.6, 2.25, lean=(0.3, -0.05), yaw=0.2, taper=0.85, seed=9, slant=(0.4, 0.1), band=False)
    altar(m, rng)
    seal(m, rng)
    return lb.merged(m, p.solid)


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    out = args[args.index("--out") + 1]
    lb.MATERIALS[BOWL] = ((0.02, 0.018, 0.022), 0.0, False)
    lb._clear_scene()
    materials = lb.make_materials()
    for name, make in (("void_altar_rocks", rocks), ("void_altar_ruin", ruin)):
        m = make()
        lb.weather(m, lambda x, z: 0.0, 77, 0.5)
        for i in {v for f, mat in zip(m.f, m.mat) if mat == BOWL for v in f}:
            m.col[i] = (1.0, 1.0, 1.0)
        lb._clear_scene()
        obj = lb.mesh_object(name, m, materials)
        lb.export_objects(os.path.join(out, name + ".glb"), [obj])
        size = [(min(v[k] for v in m.v), max(v[k] for v in m.v)) for k in range(3)]
        print("[altar] %s: %d triangles, x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f" % (name, m.tris(), *[a for s in size for a in s]))


if __name__ == "__main__":
    main()
