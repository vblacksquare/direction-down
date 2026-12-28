"""The great things of the Hollow: what stands once in a world, and what is only seen far off.

Imported by hollow_blocks.py, which builds the giants as pieces (hw_g_*) with its own, and calls export_far() for the
models of mods/core/level/hollow/vista/, set high on the walls and under the holes to the sky by hollow_furnish.gd.
The organic ones are carved from a signed distance (stone.py) and then taken into level_blocks' meshes.

Everything is in Godot space (Y up); a piece's front is +Z, a far thing's back (at z = 0) is against the wall.
"""

import math
import os
import sys

import bmesh
import bpy
import numpy as np
import openvdb

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import level_blocks as lb  # noqa: E402
import stone  # noqa: E402


def flat(f):
    return np.zeros((f.d * 10 + 1, f.w * 10 + 1))


def sculpt(m, block, faces, mat, tint=1.0):
    """The surface of a carved block, thinned to about `faces` triangles, added to mesh `m`: pale where it stands out,
    dark where it lies deep."""
    d = block.d
    d[[0, -1]] = np.maximum(d[[0, -1]], block.step)
    d[:, [0, -1]] = np.maximum(d[:, [0, -1]], block.step)
    d[:, :, [0, -1]] = np.maximum(d[:, :, [0, -1]], block.step)
    grid = openvdb.FloatGrid(background=stone.FAR)
    grid.copyFromArray(d.astype(np.float32))
    points, quads = grid.convertToQuads(isovalue=0.0)
    points = points * block.step + block.low
    mesh = bpy.data.meshes.new("carved")
    mesh.from_pydata(points.tolist(), [], quads.tolist())
    obj = bpy.data.objects.new("carved", mesh)
    bpy.context.scene.collection.objects.link(obj)
    work = bmesh.new()
    work.from_mesh(mesh)
    stone._drop_crumbs(work, 0.01)
    bmesh.ops.triangulate(work, faces=work.faces)
    if work.calc_volume(signed=True) < 0.0:
        bmesh.ops.reverse_faces(work, faces=work.faces)
    work.to_mesh(mesh)
    work.free()
    if len(mesh.polygons) > faces:
        thin = obj.modifiers.new("thin", "DECIMATE")
        thin.ratio = faces / len(mesh.polygons)
        stone.apply(obj)
        mesh = obj.data
    at = np.array([v.co for v in mesh.vertices])
    near = block.sample(block.blurred(0.12) - block.d, at)
    broad = block.sample(block.blurred(0.45) - block.d, at)
    tone = 1.0 + 0.22 * stone.ramp(0.004, 0.03, near) - 0.3 * stone.ramp(0.003, 0.025, -near) - 0.22 * stone.ramp(0.015, 0.1, -broad)
    ids = [m.vert(p, (float(k), float(k), float(k))) for p, k in zip(at.tolist(), tone)]
    rng = np.random.RandomState(len(mesh.polygons))
    for poly in mesh.polygons:
        a, b, c = poly.vertices
        m.tri(ids[a], ids[b], ids[c], mat, tint * (1.0 + 0.04 * rng.uniform(-1, 1)))
    bpy.data.objects.remove(obj, do_unlink=True)


def stand(p, m, cell=3.0, high=3.2):
    """Puts a great thing into a piece: what is low collides inside boxes a cell wide, the rest is above their reach."""
    low_faces, high_faces = [], []
    # A box may not stand in the outer metre of the footprint: what reaches into it has none either.
    edge_x, edge_z = p.half[0] - 1.05, p.half[1] - 1.05
    for i, face in enumerate(m.f):
        inside = all(m.v[v][1] < high and abs(m.v[v][0]) < edge_x and abs(m.v[v][2]) < edge_z for v in face)
        (low_faces if inside else high_faces).append(i)
    up = {v for i in high_faces for v in m.f[i]}
    cells = {}
    for i in low_faces:
        for v in m.f[i]:
            if v not in up:
                x, _, z = m.v[v]
                cells.setdefault((math.floor(x / cell), math.floor(z / cell)), set()).add(v)
    for indices, target in ((low_faces, p.solid), (high_faces, p.aerial)):
        moved = {}
        for i in indices:
            for v in m.f[i]:
                if v not in moved:
                    moved[v] = target.vert(m.v[v], m.col[v])
            a, b, c = m.f[i]
            target.tri(moved[a], moved[b], moved[c], m.mat[i], m.tint[i])
    for key in sorted(cells):
        pts = np.array([m.v[v] for v in cells[key]])
        lo, hi = pts.min(axis=0), pts.max(axis=0)
        lo[1] = min(lo[1], -0.05)
        size = np.maximum(hi - lo, 0.1)
        mid = (lo + hi) / 2
        p.boxes.append([float(mid[0]), float(mid[1]), float(mid[2]), float(size[0]), float(size[1]), float(size[2])])


def cone(m, a, b, radius, mat, rng, sides=6, tint=1.0):
    """A tapering spike from a to b; of the cave's stone, a blunt drip."""
    mid = [a[k] + (b[k] - a[k]) * 0.55 for k in range(3)]
    if mat == "cave":  # stone ends blunt; only bone is pointed
        lb.sweep(m, [a, mid, b], [radius * 1.2, radius * 0.66, radius * 0.3], sides + 2, mat, rng=rng, tint=tint)
        return
    lb.sweep(m, [a, mid, b], [radius, radius * 0.45, 0.02], sides, mat, rng=rng, tint=tint, caps=(True, False))


def strand(m, points, mat, rng, sides=7, steps=4, tint=1.0):
    """A limb through (x, y, z, radius) points, smoothed."""
    line = stone.curve(points, steps)
    lb.sweep(m, [tuple(q[:3]) for q in line], [max(float(q[3]), 0.02) for q in line], sides, mat, rng=rng, tint=tint)


# ---------------------------------------------------------------------------------------------------------
# Giants
# ---------------------------------------------------------------------------------------------------------

def great_root(f, p):
    """The root that came down from the rim of the Mouth and went on into both galleries."""
    rng = np.random.RandomState(401)
    main = [(0.6, 16.0, -2.6, 2.3), (-0.6, 12.0, -1.6, 1.8), (0.7, 8.0, -0.6, 1.65), (-0.2, 4.8, -0.2, 1.6)]
    limbs = [main,
             [(-0.3, 4.8, -0.2, 1.35), (-3.0, 2.6, 0.6, 1.15), (-6.0, 1.0, 1.6, 0.85), (-8.8, -0.3, 1.0, 0.35)],
             [(-0.1, 4.8, -0.2, 1.3), (2.8, 3.2, 0.2, 1.05), (5.6, 1.1, 1.4, 0.75), (8.6, -0.3, 0.4, 0.3)],
             [(-0.1, 5.2, -0.2, 1.2), (0.6, 2.2, 1.2, 1.0), (0.2, 0.6, 2.6, 0.7), (1.0, -0.3, 3.8, 0.32)],
             [(0.2, 8.5, -0.9, 1.1), (-3.6, 10.5, -2.0, 0.8), (-6.4, 11.0, -2.6, 0.55), (-8.6, 14.0, -3.0, 0.4)],
             [(0.1, 10.0, -1.0, 0.95), (3.4, 11.6, -1.8, 0.7), (6.2, 12.8, -2.6, 0.5), (8.4, 15.4, -3.0, 0.34)],
             [(0.0, 13.0, -2.0, 0.8), (-2.6, 14.6, -2.8, 0.5), (-4.0, 16.4, -3.2, 0.34)],
             [(-0.2, 6.5, 0.0, 0.9), (-2.4, 3.4, 1.6, 0.6), (-3.6, 0.6, 3.2, 0.4), (-4.6, -0.3, 3.8, 0.22)],
             [(0.3, 6.0, 0.1, 0.85), (2.6, 3.0, 1.8, 0.55), (4.2, 0.6, 3.0, 0.38), (5.6, -0.3, 3.4, 0.2)]]
    block = stone.Block((-9.8, -1.0, -4.4), (9.8, 17.0, 4.8), 0.11)
    for points in limbs:
        block.melt(stone.root(points, 6), 0.45)
    # Knots, and the folds of old bark.
    block.melt([stone.ball((-0.9, 5.0, 0.2), (0.9, 1.2, 0.8)), stone.ball((0.9, 9.4, -0.5), (0.8, 0.7, 0.8)),
                stone.ball((-3.2, 2.5, 0.9), (0.7, 0.6, 0.6))], 0.35)
    cut, x, y, z = block.part()
    block.d[cut] += (0.09 * block.noise(0.55, 402, stretch=(1.0, 3.0, 1.0)) + 0.05 * block.noise(0.22, 403)).astype(np.float32)
    m = lb.Mesh()
    sculpt(m, block, 12000, "root")
    # Threads of bark that have come away, and veins of cold light running down it into the galleries.
    for points in limbs[:4]:
        for k in range(3):
            turn = rng.uniform(0, math.tau)
            bark, vein = [], []
            for i, (px, py, pz, r) in enumerate(points):
                a = turn + i * 1.9
                bark.append((px + math.cos(a) * r * 0.98, py + 0.1, pz + math.sin(a) * r * 0.98, r * 0.14))
                b = a + 2.4
                vein.append((px + math.cos(b) * r * 1.0, py, max(pz + math.sin(b) * r * 1.0, pz - 0.2), r * 0.025))
            strand(m, bark, "root", rng, 5, 5)
            if k == 0:
                strand(m, block.cling(vein, 0.015), "vein", rng, 4, 4)
    for px, py, pz in ((-2.2, 9.0, -1.2), (1.8, 7.4, -0.4), (-4.4, 12.8, -2.6)):
        strand(m, [(px, py, pz, 0.16), (px + 0.3, py - 1.6, pz + 0.3, 0.08), (px + 0.1, py - 3.4, pz + 0.2, 0.02)], "root", rng, 5)
    stand(p, m, 2.4)
    return flat(f)


def descent(f, p):
    """The ancients' way down: two piers with a broken stage between them, a stair to it and the arm the chains ran
    over."""
    rng = np.random.RandomState(411)
    for x, top, worn in ((-2.85, 11.6, False), (2.85, 9.4, True)):
        p.solid_box(x, -1.0, 2.2, 2.2, -0.05, 0.7, "native_stone", bevel=0.14)
        p.solid_box(x, -1.0, 1.8, 1.8, 0.7, 1.3, "native_stone", bevel=0.1)
        lb.ribbed_box(p, x, -1.0, 1.5, 1.5, 1.3, top - 1.0, ribs=2, depth=0.18, rib_w=0.28, seams=x < 0)
        lb.box_part(p.aerial, [x, top - 0.75, -1.0, 2.1, 0.5, 2.1], "native_stone", 0.1, rng)
        if not worn:
            lb.box_part(p.aerial, [x, top - 0.2, -1.0, 1.7, 0.6, 1.7], "native_stone", 0.12, rng)
    # The stage: what is left of it still leans out from the west pier.
    lb.box_part(p.aerial, [-1.4, 5.1, -1.0, 2.4, 0.4, 2.4], "native_stone", 0.08, rng)
    lb.box_part(p.aerial, [0.35, 5.02, -1.3, 0.9, 0.3, 1.5], "native_stone", 0.06, rng)
    for x in (-2.0, -0.7):
        lb.sweep(p.aerial, [(x - 0.4, 3.8, -1.0), (x + 0.6, 4.95, -1.0)], [0.14, 0.11], 5, "native_metal")
    # The stair up to it, steps a jump apart.
    for i in range(4):
        h = 1.15 * (i + 1)
        p.solid_box(-2.0 + i * 0.05, 3.2 - i * 0.95, 1.8, 0.9, -0.05, h, "native_stone", bevel=0.06, worn=i % 2 == 1)
    # The arm over the hole, its brace and the wheel.
    lb.box_part(p.aerial, [-0.2, 10.55, -1.0, 6.8, 0.5, 0.6], "native_metal", 0.08, rng)
    lb.sweep(p.aerial, [(-3.0, 8.4, -1.0), (-0.6, 10.4, -1.0)], [0.2, 0.16], 6, "native_metal")
    wheel = [(2.0 + math.cos(a) * 0.9, 10.55 + math.sin(a) * 0.9, -0.55) for a in np.linspace(0, math.tau, 13)[:-1]]
    lb.sweep(p.decor, wheel, [0.12] * 12, 5, "native_metal", closed=True)
    for k in range(4):
        a = k * math.pi / 4
        lb.sweep(p.decor, [(2.0 - math.cos(a) * 0.9, 10.55 - math.sin(a) * 0.9, -0.55),
                           (2.0 + math.cos(a) * 0.9, 10.55 + math.sin(a) * 0.9, -0.55)], [0.06, 0.06], 4, "native_metal")
    chain(p.decor, (2.9, 10.55, -0.55), 6.4)
    chain(p.decor, (1.1, 10.55, -0.55), 3.2)
    lb.sweep(p.decor, [(-2.8, 9.1, 0.0), (-2.8, 8.0, 0.7)], [0.05, 0.05], 4, "native_metal")
    lb.icosphere(p.decor, (-2.8, 7.75, 0.7), 0.24, "lamp", rng, 1.5, 0.1)
    p.solid_box(3.1, 2.6, 1.5, 1.3, -0.05, 0.8, "native_stone", bevel=0.1, worn=True)
    p.solid_box(2.3, 3.4, 0.9, 0.9, -0.05, 0.5, "native_stone", bevel=0.08)
    return flat(f)


def chain(m, top, length, link=0.2):
    """Links hanging straight down from `top`."""
    x, y, z = top
    for k in range(int(length / (link * 1.7))):
        at = y - k * link * 1.7
        turn = 1.0 if k % 2 else 0.0
        ring = [(x + math.cos(a) * link * 0.55 * turn, at + math.sin(a) * link, z + math.cos(a) * link * 0.55 * (1.0 - turn))
                for a in np.linspace(0, math.tau, 9)[:-1]]
        lb.sweep(m, ring, [link * 0.17] * 8, 4, "native_metal", closed=True)


def colossus(f, p):
    """The ancients' keeper of the way, seated, hooded, one forearm fallen at their feet."""
    rng = np.random.RandomState(420)
    b = stone.Block((-4.2, -0.5, -4.2), (4.6, 9.6, 3.8), 0.075)
    b.melt([stone.slab((0, 0.55, -0.9), (2.9, 0.85, 2.3), soft=0.12), stone.slab((0, 0.15, 1.9), (2.3, 0.4, 1.0), soft=0.1)])
    b.melt(stone.slab((0, 4.1, -3.15), (2.55, 3.3, 0.55), soft=0.14), 0.05)
    b.cut([stone.rock((1.9, 7.7, -3.1), (1.5, 1.1, 1.0), 421), stone.rock((-2.6, 7.0, -3.2), (0.8, 0.7, 1.0), 422)])
    for s in (-1.0, 1.0):
        b.melt([stone.limb((s * 1.0, 2.35, -1.7), (s * 1.2, 2.6, 0.9), 0.82, 0.68),
                stone.limb((s * 1.2, 2.6, 0.9), (s * 1.28, 0.75, 1.55), 0.66, 0.48),
                stone.ball((s * 1.3, 0.75, 2.05), (0.58, 0.34, 0.85))], 0.22)
        b.melt([stone.limb((s * 2.15, 5.45, -1.75), (s * 2.3, 3.6, -0.95), 0.66, 0.52)], 0.3)
    # The robe over the lap, the body bowed forward a little.
    b.melt([stone.ball((0, 2.35, -0.7), (2.05, 0.85, 1.7)), stone.limb((0, 2.4, -1.95), (0, 5.3, -1.6), 1.55, 1.35),
            stone.ball((0, 5.45, -1.75), (2.55, 0.9, 1.15))], 0.35)
    b.melt([stone.limb((-2.3, 3.6, -0.95), (-0.85, 3.2, 0.8), 0.48, 0.36), stone.ball((-0.75, 3.18, 1.05), (0.46, 0.28, 0.55))], 0.18)
    b.melt([stone.limb((2.3, 3.6, -0.95), (1.85, 3.4, -0.2), 0.48, 0.42)], 0.18)
    b.cut(stone.rock((1.75, 3.3, 0.0), (0.45, 0.6, 0.35), 423), 0.04)
    b.melt([stone.limb((3.0, 0.35, 1.7), (3.5, 0.3, 3.0), 0.42, 0.34), stone.ball((3.55, 0.3, 3.15), (0.45, 0.28, 0.4))], 0.1)
    # Hood, the face far back in it.
    b.melt([stone.ball((0, 7.25, -1.45), (1.38, 1.55, 1.3)), stone.limb((0, 6.0, -1.65), (0, 7.0, -1.35), 1.15, 0.9)], 0.4)
    b.cut(stone.ball((0, 6.95, -0.15), (0.92, 1.18, 0.95)), 0.1)
    b.melt([stone.ball((0, 6.9, -0.98), (0.6, 0.82, 0.55)), stone.limb((0, 7.3, -0.55), (0, 6.75, -0.4), 0.1, 0.15)], 0.08)
    b.cut([stone.ball((-0.26, 7.14, -0.45), (0.2, 0.07, 0.2)), stone.ball((0.26, 7.14, -0.45), (0.2, 0.07, 0.2)),
           stone.ball((0, 6.42, -0.45), (0.26, 0.05, 0.2))], 0.03)
    # The folds of the robe, and the age of it.
    for x, lean in ((-1.45, -0.25), (-0.55, -0.05), (0.45, 0.12), (1.5, 0.3)):
        b.cut(stone.limb((x, 2.9, 0.9), (x + lean, 0.9, 0.55), 0.14, 0.28), 0.2)
        b.cut(stone.limb((x * 0.7, 5.2, -0.3), (x * 1.1, 3.0, -0.15), 0.07, 0.16), 0.14)
    b.crack((0.6, 5.4, -1.0), (1.0, 0.35, 0.1), 0.06, 0.3, seed=424)
    b.crack((-1.8, 1.2, 0.0), (0.4, 0.2, 1.0), 0.05, 0.2, seed=425)
    b.chips(90, (0.08, 0.24), seed=426)
    b.chisel(120, 0.6, seed=427)
    m = lb.Mesh()
    sculpt(m, b, 9000, "native_stone", 1.1)
    stand(p, m, 2.6)
    # What is still left at their feet: a bowl with a flame in it.
    lb.sweep(p.decor, [(0.0, 0.9, 2.9), (0.0, 1.25, 2.9)], [0.22, 0.5], 10, "native_metal")
    lb.icosphere(p.decor, (0.0, 1.42, 2.9), 0.2, "lamp", rng, 1.6, 0.1)
    return flat(f)


def keystone(f, p):
    """A plate of the roof as wide as a house, come down whole and leaning on what it broke."""
    rng = np.random.RandomState(431)
    b = stone.Block((-9.4, -1.0, -4.6), (9.4, 8.4, 4.6), 0.12)
    b.melt(stone.slab((0.2, 2.9, -0.2), (6.6, 1.05, 3.3), (4, 0, 19), soft=0.25))
    b.cut([stone.rock((-6.6, 0.8, 3.0), (2.2, 2.0, 1.6), 432), stone.rock((6.8, 6.0, -3.0), (2.0, 2.2, 1.6), 433),
           stone.rock((5.8, 5.2, 3.4), (1.6, 1.8, 1.4), 434)])
    b.melt([stone.rock((4.3, 1.4, -0.4), (2.0, 2.4, 2.2), 435), stone.rock((-5.6, 0.2, 0.6), (1.9, 1.3, 1.9), 436),
            stone.rock((6.6, 0.3, 2.4), (1.4, 1.2, 1.3), 437), stone.rock((-2.0, 0.1, -2.6), (1.3, 0.9, 1.2), 438)], 0.15)
    cut, x, y, z = b.part()
    b.d[cut] += (0.16 * b.noise(1.3, 439) + 0.05 * b.noise(0.4, 440)).astype(np.float32)
    b.crack((1.2, 3.2, 0.0), (1.0, -0.2, 0.25), 0.22, 0.9, wander=0.5, seed=441)
    b.crack((-2.8, 2.0, 0.0), (0.8, 0.1, -0.5), 0.1, 0.5, seed=442)
    b.chips(60, (0.15, 0.4), seed=443)
    m = lb.Mesh()
    sculpt(m, b, 6000, "cave")
    # What hung under it when it was the roof still sticks out of the low side.
    for x, z in ((-4.4, 1.4), (-2.6, -1.8), (-1.0, 2.2), (2.2, 1.0), (-3.6, 0.0)):
        y = 1.95 + x * 0.34
        cone(m, (x, y, z), (x + 0.6, max(y - rng.uniform(1.2, 2.2), 0.05), z + rng.uniform(-0.3, 0.3)),
             rng.uniform(0.24, 0.45), "cave", rng)
    stand(p, m, 3.0)
    return flat(f)


def great_face(f, p):
    """A face the ancients began to free from the quarry wall: half of it looks out, half is still rock and steps."""
    rng = np.random.RandomState(451)
    rock = stone.Block((-9.2, -0.8, -4.4), (9.2, 12.6, 1.4), 0.13)
    rock.melt([stone.slab((0, 4.6, -2.5), (8.0, 5.2, 1.4), soft=0.3), stone.rock((-7.2, 2.0, -1.8), (1.7, 3.4, 1.5), 452),
               stone.rock((7.4, 3.4, -2.0), (1.6, 4.6, 1.6), 453), stone.rock((1.5, 9.8, -2.6), (4.6, 1.7, 1.6), 454),
               stone.rock((-5.0, 9.4, -2.7), (2.6, 2.0, 1.4), 455)], 0.25)
    cut, x, y, z = rock.part()
    rock.d[cut] += (0.2 * rock.noise(1.5, 456) + 0.07 * rock.noise(0.45, 457)).astype(np.float32)
    # The bay the face is set in, and the square bites of the unfinished half.
    rock.cut(stone.slab((-2.2, 4.8, -0.5), (3.5, 4.5, 1.15), soft=0.15))
    for x0, y0, hx, hy, deep in ((3.0, 1.2, 1.3, 1.3, 1.0), (5.4, 1.0, 1.0, 1.1, 0.7), (3.6, 3.7, 1.6, 1.1, 0.75),
                                 (5.0, 5.9, 1.3, 1.0, 0.55), (2.6, 7.6, 1.0, 0.9, 0.5)):
        rock.cut(stone.slab((x0, y0, -1.1), (hx, hy, deep), soft=0.05))
    m = lb.Mesh()
    sculpt(m, rock, 7000, "cave")
    face = stone.Block((-5.8, -0.6, -2.6), (1.6, 10.0, 1.4), 0.07)
    cx = -2.2
    face.melt([stone.ball((cx, 4.8, -1.75), (2.75, 3.95, 1.6)), stone.ball((cx, 6.7, -1.2), (2.35, 1.5, 1.25))], 0.3)
    face.melt([stone.limb((cx - 2.1, 5.75, -0.55), (cx - 0.35, 6.0, -0.05), 0.3, 0.36),
               stone.limb((cx + 0.35, 6.0, -0.05), (cx + 2.1, 5.75, -0.55), 0.36, 0.3)], 0.3)
    face.cut([stone.ball((cx - 1.1, 5.1, 0.05), (0.95, 0.6, 0.75)), stone.ball((cx + 1.1, 5.1, 0.05), (0.95, 0.6, 0.75))], 0.22)
    for s in (-1.0, 1.0):
        face.melt(stone.ball((cx + s * 1.1, 5.02, -0.5), (0.66, 0.42, 0.34)), 0.08)
        face.cut(stone.limb((cx + s * 0.55, 4.96, -0.14), (cx + s * 1.65, 4.96, -0.3), 0.05, 0.05), 0.03)
        face.melt(stone.ball((cx + s * 1.5, 3.7, -0.75), (0.85, 0.75, 0.6)), 0.45)
    face.melt([stone.limb((cx, 5.6, -0.15), (cx, 3.65, 0.55), 0.2, 0.34), stone.ball((cx - 0.34, 3.55, 0.2), (0.3, 0.24, 0.3)),
               stone.ball((cx + 0.34, 3.55, 0.2), (0.3, 0.24, 0.3))], 0.2)
    face.melt([stone.limb((cx - 0.8, 2.6, -0.3), (cx, 2.72, -0.02), 0.13, 0.22), stone.limb((cx, 2.72, -0.02), (cx + 0.8, 2.6, -0.3), 0.22, 0.13),
               stone.limb((cx - 0.6, 2.22, -0.34), (cx + 0.6, 2.22, -0.34), 0.18, 0.18)], 0.1)
    face.cut(stone.limb((cx - 0.95, 2.47, -0.05), (cx + 0.95, 2.47, -0.05), 0.05, 0.05), 0.03)
    face.melt(stone.ball((cx, 1.35, -0.85), (1.15, 0.8, 0.75)), 0.35)
    face.cut(stone.slab((cx, 9.6, -1.0), (3.6, 1.1, 1.8), (0, 0, 7), soft=0.05))
    face.crack((cx + 0.9, 6.0, 0.0), (1.0, 0.3, 0.0), 0.08, 0.4, seed=458)
    face.chips(70, (0.1, 0.3), seed=459)
    face.chisel(90, 0.55, seed=460)
    sculpt(m, face, 8000, "native_stone", 1.25)
    # The work left as it was: poles, planks and a ladder before the half that is not done.
    for x, top in ((2.0, 8.6), (4.4, 7.4), (6.6, 5.6)):
        strand(m, [(x, -0.3, 0.55, 0.16), (x + 0.1, top * 0.5, 0.5, 0.14), (x - 0.05, top, 0.35, 0.11)], "root", rng, 6, 2)
    for y, x0, x1 in ((2.5, 1.7, 6.9), (5.1, 1.7, 4.8), (7.0, 1.8, 3.6)):
        lb.box_part(m, [(x0 + x1) / 2, y, 0.3, x1 - x0, 0.14, 0.9], "root", 0.0, rng)
    for s in (-0.34, 0.34):
        lb.sweep(m, [(5.5 + s, 0.0, 1.25), (5.5 + s, 2.55, 0.72)], [0.07, 0.07], 5, "root", rng=rng)
    for k in range(1, 7):
        t = k / 7.0
        lb.sweep(m, [(5.16, 2.55 * t, 1.25 - 0.53 * t), (5.84, 2.55 * t, 1.25 - 0.53 * t)], [0.045, 0.045], 4, "root", rng=rng)
    stand(p, m, 3.0)
    m2 = lb.Mesh()
    # The workers' lamp, left burning on the boards.
    lb.box_part(m2, [3.2, 5.35, 0.75, 0.42, 0.1, 0.42], "native_metal", 0.02, rng)
    lb.icosphere(m2, (3.2, 5.62, 0.75), 0.17, "lamp", rng, 1.5, 0.08)
    stand(p, m2, 3.0)
    for x, z, s in ((-6.4, 1.4, 1.1), (7.0, 2.2, 0.8), (0.9, 1.6, 0.7)):
        p.solid_box(x, z, s * 1.5, s, -0.05, s * 0.9, "native_stone", bevel=0.1, worn=True)
    return flat(f)


def heart_root(f, p):
    """Where the root of the stone forest comes down: five trunks wound round a core of cold light."""
    rng = np.random.RandomState(471)
    block = stone.Block((-9.6, -1.2, -9.6), (9.6, 7.0, 9.6), 0.15)
    feet = []
    for k in range(7):
        a = k * math.tau / 7 + rng.uniform(-0.25, 0.25)
        far = rng.uniform(6.2, 8.6)
        mid = a + rng.uniform(-0.5, 0.5)
        line = [(math.cos(a) * 0.9, 3.8, math.sin(a) * 0.9, 1.0), (math.cos(mid) * far * 0.42, 1.0, math.sin(mid) * far * 0.42, 0.72),
                (math.cos(a) * far * 0.74, 0.3, math.sin(a) * far * 0.74, 0.5), (math.cos(a) * far, -0.5, math.sin(a) * far, 0.3)]
        feet.append(line)
        block.melt(stone.root(line, 5), 0.5)
    block.melt(stone.limb((0, -0.5, 0), (0, 4.2, 0), 2.4, 1.6), 0.9)
    block.cut(stone.limb((0.2, 1.6, 1.0), (-0.3, 6.6, 1.6), 0.6, 1.1), 0.25)
    cut, x, y, z = block.part()
    block.d[cut] += (0.08 * block.noise(0.6, 472) + 0.05 * block.noise(0.25, 473)).astype(np.float32)
    m = lb.Mesh()
    sculpt(m, block, 7000, "root")
    for k in range(5):
        start = k * math.tau / 5
        line = []
        for i, (y, r, wide) in enumerate(((3.0, 1.35, 0.95), (7.0, 1.25, 0.8), (11.5, 1.05, 0.66), (16.0, 1.3, 0.6),
                                          (20.0, 2.4, 0.66), (24.0, 4.6, 0.9))):
            a = start + i * 0.95
            line.append((math.cos(a) * r, y, math.sin(a) * r, wide))
        strand(m, line, "root", rng, 9, 5)
        if k % 2 == 0:
            strand(m, [(px * 1.34, py - 0.4, pz * 1.34, 0.07) for px, py, pz, _ in line[:5]], "vein", rng, 4, 6)
    # The core of light between them, and the threads that run out along the ground.
    strand(m, [(0, 1.0, 0, 0.5), (0.2, 5.0, 0.2, 0.62), (-0.2, 9.0, -0.1, 0.4), (0.1, 14.0, 0.1, 0.34), (0, 22.0, 0, 0.3)], "vein", rng, 7, 4,
           tint=0.8)
    for line in feet[::2]:
        path = block.cling([(px, py + 0.9, pz, 0.06) for px, py, pz, _ in line], 0.02)
        strand(m, path, "vein", rng, 4, 3)
    for k in range(6):
        a = rng.uniform(0, math.tau)
        r = rng.uniform(2.4, 4.4)
        x, z = math.cos(a) * r, math.sin(a) * r
        strand(m, [(x * 0.5, rng.uniform(13, 18), z * 0.5, 0.2), (x, rng.uniform(9, 12), z, 0.11), (x * 1.05, rng.uniform(6, 8), z * 1.05, 0.02)],
               "root", rng, 5, 3)
    stand(p, m, 2.8, 2.6)
    return flat(f)


def skull(f, p):
    """The head of something that was here before the brood: half sunk, one horn still whole."""
    rng = np.random.RandomState(481)
    b = stone.Block((-4.9, -0.9, -3.9), (4.9, 6.6, 3.9), 0.065)
    b.melt([stone.ball((-1.9, 1.75, -0.5), (2.15, 1.95, 1.95)), stone.limb((-1.2, 1.7, -0.2), (3.3, 0.95, 0.9), 1.35, 0.62),
            stone.ball((-1.0, 2.6, 0.3), (1.3, 0.55, 1.5))], 0.45)
    for s in (-1.0, 1.0):
        b.melt(stone.limb((-1.9, 2.7, -0.5 + s * 1.2), (-0.2, 2.5, 0.1 + s * 1.0), 0.45, 0.3), 0.3)
        b.cut(stone.ball((-0.55, 2.0, 0.0 + s * 1.45), (0.72, 0.62, 0.66)), 0.14)
        b.cut(stone.ball((2.6, 1.55, 0.75 + s * 0.45), (0.45, 0.24, 0.2)), 0.08)
    b.cut(stone.ball((-0.4, 2.2, 0.55), (0.3, 0.45, 0.3)), 0.2)
    b.melt([stone.limb((-1.2, 0.35, -0.2), (3.4, 0.05, 1.3), 0.5, 0.27), stone.limb((-1.6, 0.8, 1.1), (1.6, -0.1, 2.3), 0.34, 0.2)], 0.1)
    b.melt(stone.root([(-2.8, 2.9, 0.7, 0.62), (-3.9, 4.3, 1.3, 0.45), (-3.6, 5.5, 2.2, 0.28), (-2.5, 6.0, 2.9, 0.07)], 6), 0.2)
    b.melt(stone.root([(-2.8, 2.9, -1.7, 0.6), (-3.8, 4.0, -2.4, 0.42), (-4.1, 4.5, -2.8, 0.3)], 6), 0.2)
    b.cut(stone.rock((-4.3, 4.8, -3.0), (0.5, 0.4, 0.5), 482), 0.03)
    b.crack((-1.6, 3.0, 0.0), (0.2, 0.2, 1.0), 0.05, 0.3, seed=483)
    b.crack((1.4, 1.2, 0.5), (1.0, 0.4, 0.2), 0.06, 0.25, seed=484)
    cut, x, y, z = b.part()
    b.d[cut] += (0.025 * b.noise(0.3, 485)).astype(np.float32)
    b.chips(40, (0.08, 0.2), seed=486)
    m = lb.Mesh()
    sculpt(m, b, 9000, "bone")
    for i in range(9):
        t = i / 8.0
        for s in (-1.0, 1.0):
            x = -0.2 + 3.4 * t
            z = 0.1 + 0.82 * t + s * (1.05 - 0.55 * t)
            y = 1.05 - 0.55 * t
            cone(m, (x, y, z), (x + 0.1, y - rng.uniform(0.4, 0.85) * (1.0 - 0.3 * t), z + s * 0.1), 0.13 - 0.05 * t, "bone", rng, 5)
            if i % 2 == 0:
                cone(m, (x + 0.2, 0.3, z + s * 0.1), (x + 0.25, 0.3 + rng.uniform(0.3, 0.6), z + s * 0.15), 0.09, "bone", rng, 5)
    stand(p, m, 2.6, 2.8)
    return flat(f)


def crown(f, p):
    """A cluster of stone as long as a tower is high, hanging over the water. Its origin is the vault."""
    rng = np.random.RandomState(491)
    b = stone.Block((-4.8, -12.6, -4.8), (4.8, 2.0, 4.8), 0.11)
    b.melt([stone.ball((0, 0.8, 0), (4.0, 1.3, 3.8)), stone.ball((1.6, 0.0, -1.0), (2.0, 1.4, 1.8)),
            stone.ball((-1.8, 0.2, 1.2), (2.1, 1.2, 1.8))], 0.6)
    teeth = [(0.0, 0.0, 1.5, 11.6), (2.0, -0.8, 0.85, 7.4), (-1.9, 1.1, 0.95, 6.2), (-0.9, -2.2, 0.7, 5.0), (1.1, 2.3, 0.62, 4.4),
             (-2.9, -0.8, 0.5, 3.2), (3.0, 1.1, 0.48, 3.0), (0.9, -2.6, 0.4, 2.4)]
    for x, z, r, h in teeth:
        lean = (rng.uniform(-0.4, 0.4), rng.uniform(-0.4, 0.4))
        b.melt(stone.root([(x, 0.6, z, r * 1.15), (x + lean[0] * 0.3, -h * 0.35, z + lean[1] * 0.3, r * 0.7),
                           (x + lean[0] * 0.7, -h * 0.7, z + lean[1] * 0.7, r * 0.34),
                           (x + lean[0], -h, z + lean[1], 0.04)], 5), 0.3)
    cut, x, y, z = b.part()
    # Ringed, as dripping leaves them.
    b.d[cut] += (0.06 * np.sin(y * 5.5 + 2.0 * b.noise(1.2, 492)) + 0.06 * b.noise(0.5, 493)).astype(np.float32)
    sculpt(p.decor, b, 7000, "cave")
    for _ in range(26):
        x, z = rng.uniform(-3.4, 3.4), rng.uniform(-3.4, 3.4)
        cone(p.decor, (x, 0.3, z), (x, -rng.uniform(0.5, 2.0), z), rng.uniform(0.09, 0.2), "cave", rng, 5)
    for x, z, r, h in teeth[:4]:
        lb.icosphere(p.decor, (x, -h * 0.98 - 0.12, z), 0.07, "gill", rng)
    return flat(f)


def great_ribs(f, p):
    """The ribs of what died holding the last roof up, meeting in a spine high overhead."""
    rng = np.random.RandomState(495)
    m = lb.Mesh()
    for z, top, reach in ((-3.2, 17.0, 12.6), (0.0, 19.5, 13.6), (3.2, 16.0, 11.8)):
        for s in (-1.0, 1.0):
            line = [(s * reach, -0.8, z, 1.05), (s * (reach + 0.5), 5.0, z, 0.92), (s * reach * 0.82, top * 0.66, z * 0.9, 0.72),
                    (s * reach * 0.45, top * 0.9, z * 0.75, 0.6), (s * 0.5, top, z * 0.62, 0.45)]
            strand(m, line, "bone", rng, 8, 5)
            for k in (1, 2, 3):
                px, py, pz, r = line[k]
                lb.icosphere(m, (px, py, pz), r * 1.18, "bone", rng, 0.75, 0.14)
                cone(m, (px, py, pz), (px - s * 0.6, py - rng.uniform(1.0, 2.2), pz + rng.uniform(-0.4, 0.4)), r * 0.4, "bone", rng, 5)
        for i in range(2):
            lb.icosphere(m, (rng.uniform(-0.2, 0.2), top + 0.2, z * 0.62 + i * 0.9 - 0.45), 0.8, "bone", rng, 0.85, 0.2)
    spine = [(0, 17.0, -4.4, 0.4), (0, 19.3, -2.0, 0.5), (0, 19.7, 0.0, 0.55), (0, 17.8, 2.0, 0.45), (0, 15.6, 4.4, 0.3)]
    strand(m, spine, "bone", rng, 7, 4)
    for x, z in ((-12.6, -3.2), (12.8, 0.0), (-13.4, 0.2), (11.6, 3.2)):
        lb.icosphere(m, (x, 0.2, z), 1.2, "cave", rng, 0.7, 0.3)
    stand(p, m, 3.0)
    return flat(f)


GIANTS = (
    ("g_root", (2, 1), great_root),
    ("g_descent", (1, 1), descent),
    ("g_colossus", (1, 1), colossus),
    ("g_keystone", (2, 1), keystone),
    ("g_face", (2, 1), great_face),
    ("g_heart", (2, 2), heart_root),
    ("g_skull", (1, 1), skull),
    ("g_crown", (1, 1), crown),
    ("g_arch", (3, 1), great_ribs),
)


# ---------------------------------------------------------------------------------------------------------
# Far things: only seen
# ---------------------------------------------------------------------------------------------------------

def far_balcony(m):
    """A gallery the ancients cut high in a wall: three doors, a broken rail, a lamp still burning."""
    rng = np.random.RandomState(501)
    lb.box_part(m, [0.0, -0.35, 1.0, 11.0, 0.7, 2.4], "native_stone", 0.1, rng)
    for x in (-4.4, -1.5, 1.5, 4.4):
        lb.loft(m, [lb.cut_rect(x - 0.22, x + 0.22, -0.2, 0.5, 0.06, -2.4), lb.cut_rect(x - 0.34, x + 0.34, -0.2, 1.8, 0.08, -0.7)],
                "native_stone", rng, tones=(0.7,))
    for i, x in enumerate((-3.6, 0.0, 3.6)):
        wide, high = (1.25, 3.6) if i == 1 else (0.95, 2.9)
        for s in (-1.0, 1.0):
            lb.box_part(m, [x + s * (wide + 0.3), high / 2, 0.35, 0.6, high, 0.8], "native_stone", 0.08, rng)
            lb.sweep(m, [(x + s * (wide + 0.35), high - 0.1, 0.4), (x + s * 0.1, high + 1.1, 0.4)], [0.34, 0.26], 5, "native_stone", tint=0.9)
        lb.box_part(m, [x, high / 2, -0.55, wide * 2.0, high, 0.5], "native_metal", 0.0, rng, 0.25)
        lb.box_part(m, [x, high + 1.45, 0.3, wide * 2.0 + 1.4, 0.45, 0.9], "native_stone", 0.08, rng)
        if i != 2:
            lb.icosphere(m, (x, 1.2 if i == 1 else 0.7, -0.15), 0.3, "lamp", rng, 1.6, 0.08)
    for k in range(13):
        x = -5.2 + k * 0.87
        if k in (4, 5, 9):
            continue
        lb.box_part(m, [x, 0.5, 2.0, 0.2, 1.0, 0.2], "native_stone", 0.03, rng)
    for x0, x1 in ((-5.3, -2.4), (-0.4, 2.0), (3.2, 5.3)):
        lb.box_part(m, [(x0 + x1) / 2, 1.08, 2.0, x1 - x0, 0.18, 0.34], "native_stone", 0.04, rng)
    strand(m, [(4.6, 5.6, 0.0, 0.35), (4.0, 3.2, 1.1, 0.24), (4.5, 0.6, 2.1, 0.16), (4.2, -2.6, 1.6, 0.05)], "root", rng)


def far_gate(m):
    """A sealed gate as high as four men on four men: nobody has opened it."""
    rng = np.random.RandomState(511)
    for s in (-1.0, 1.0):
        lb.box_part(m, [s * 7.2, 0.6, 0.8, 3.4, 1.2, 2.4], "native_stone", 0.14, rng)
        lb.box_part(m, [s * 7.2, 7.4, 0.5, 2.4, 12.6, 1.6], "native_stone", 0.14, rng)
        lb.box_part(m, [s * 7.2, 14.2, 0.8, 3.0, 1.0, 2.2], "native_stone", 0.12, rng)
        lb.box_part(m, [s * 2.85, 6.6, 0.1, 5.6, 13.2, 0.7], "native_stone", 0.06, rng, 0.62)
        for y in (2.2, 5.4, 8.6, 11.8):
            lb.box_part(m, [s * 2.85, y, 0.55, 5.0, 0.45, 0.35], "native_stone", 0.05, rng, 0.9)
        for x in (0.7, 4.7):
            lb.box_part(m, [s * x, 6.6, 0.55, 0.42, 12.6, 0.3], "native_stone", 0.05, rng, 0.8)
        lb.box_part(m, [s * 0.16, 6.6, 0.5, 0.06, 12.4, 0.1], "native_glow", 0.0, rng, 0.45)
        lb.icosphere(m, (s * 5.2, 1.1, 1.5), 0.34, "lamp", rng, 1.5, 0.08)
        lb.box_part(m, [s * 5.2, 0.35, 1.5, 0.9, 0.7, 0.9], "native_stone", 0.08, rng)
    lb.box_part(m, [0.0, 14.3, 0.4, 12.4, 1.6, 1.4], "native_stone", 0.14, rng)
    lb.box_part(m, [0.0, 15.7, 0.3, 9.0, 1.1, 1.1], "native_stone", 0.12, rng)
    lb.box_part(m, [0.0, 16.8, 0.2, 4.6, 1.0, 0.9], "native_stone", 0.12, rng)
    ring = [(math.cos(a) * 1.5, 7.0 + math.sin(a) * 1.5, 0.85) for a in np.linspace(0, math.tau, 21)[:-1]]
    lb.sweep(m, ring, [0.26] * 20, 6, "native_stone", closed=True, tint=1.2)


def far_falls(m):
    """Stone that ran down the wall like water and stopped."""
    rng = np.random.RandomState(521)
    b = stone.Block((-6.0, -1.0, -1.6), (6.0, 15.6, 4.2), 0.13)
    for k in range(13):
        x = -4.6 + k * 0.77 + rng.uniform(-0.2, 0.2)
        top = 14.6 - abs(x) * rng.uniform(0.3, 0.9)
        out = rng.uniform(0.2, 0.9)
        b.melt(stone.root([(x * 0.5, top, -0.4, 0.55), (x * 0.8, top * 0.62, out * 0.6, rng.uniform(0.4, 0.62)),
                           (x, top * 0.28, out, rng.uniform(0.34, 0.6)), (x * 1.08, -0.5, out + 0.6, rng.uniform(0.5, 0.9))], 5), 0.4)
    for x, y, rx, ry, rz in ((-1.6, 4.6, 2.3, 0.62, 1.7), (1.9, 7.8, 1.9, 0.55, 1.4), (0.4, 1.3, 3.2, 0.7, 2.6), (-0.4, 11.0, 1.7, 0.5, 1.2),
                             (3.4, 2.9, 1.5, 0.5, 1.5)):
        b.melt(stone.ball((x, y, 0.4), (rx, ry, rz)), 0.35)
    cut, x, y, z = b.part()
    b.d[cut] += (0.07 * np.sin(y * 6.0 + 2.0 * b.noise(1.0, 522)) * 0.6 + 0.05 * b.noise(0.4, 523)).astype(np.float32)
    sculpt(m, b, 6000, "cave", 1.3)


def far_bridge(m):
    """A span of rock left when the floor beneath it went, sixty metres from end to end."""
    rng = np.random.RandomState(531)
    b = stone.Block((-31.0, -5.0, -3.6), (31.0, 4.6, 3.6), 0.22)
    b.melt(stone.root([(-31.0, -0.6, 0.0, 2.9), (-20.0, 0.6, 0.7, 1.6), (-8.0, 1.5, -0.5, 1.15), (5.0, 1.8, 0.4, 1.0),
                       (18.0, 0.9, -0.6, 1.45), (31.0, -0.9, 0.0, 3.0)], 7), 0.6)
    b.melt([stone.rock((-24.0, -0.8, 0.0), (3.6, 2.4, 2.4), 532), stone.rock((23.0, -0.9, 0.2), (4.0, 2.6, 2.3), 533),
            stone.rock((-4.0, 1.6, 0.0), (2.6, 1.2, 1.8), 534)], 0.5)
    cut, x, y, z = b.part()
    b.d[cut] += (0.3 * b.noise(2.2, 535) + 0.1 * b.noise(0.7, 536)).astype(np.float32)
    sculpt(m, b, 6000, "cave")
    for k in range(4):  # a few uneven clumps, never a comb
        at = -21.0 + 13.0 * k + rng.uniform(-3.5, 3.5)
        for i in range(3):
            x = at + rng.uniform(-1.4, 1.4)
            y = 1.6 - (x / 30.0) ** 2 * 2.4 - 0.8
            z = rng.uniform(-0.7, 0.7)
            cone(m, (x, y, z), (x, y - rng.uniform(0.7, 2.4) * (1.0 if i else 1.4), z), rng.uniform(0.3, 0.6), "cave", rng, 6)
    for x in (-13.0, 2.0, 14.0):
        strand(m, [(x, 1.6, 1.2, 0.18), (x + 0.5, -1.2, 1.4, 0.1), (x + 0.2, -4.4, 1.2, 0.02)], "root", rng, 5, 3)


def far_rootfan(m):
    """Roots spread flat on a wall from one knot, cold light in some of them."""
    rng = np.random.RandomState(541)
    lb.icosphere(m, (0.0, 6.4, 0.3), 1.0, "root", rng, 1.2, 0.3)
    for k in range(11):
        a = -math.pi * 1.12 + k * math.pi * 1.24 / 10 + rng.uniform(-0.1, 0.1)
        far = rng.uniform(5.0, 8.6)
        ex, ey = math.cos(a) * far * 0.8, 6.4 + math.sin(a) * far
        mx = ex * 0.45 + rng.uniform(-0.8, 0.8)
        my = 6.4 + (ey - 6.4) * 0.45 + rng.uniform(-0.8, 0.8)
        line = [(0.0, 6.4, 0.45, 0.52), (mx, my, 0.55, 0.3), (ex, ey, 0.15, 0.05)]
        strand(m, line, "root", rng, 6, 5)
        side = 1.0 if rng.uniform() < 0.5 else -1.0
        strand(m, [(mx, my, 0.5, 0.2), (mx + side * 1.6, my - 1.2, 0.35, 0.09), (mx + side * 2.2, my - 2.8, 0.1, 0.02)], "root", rng, 5, 4)
        if k % 3 == 0:
            strand(m, [(px, py, pz + r * 0.9, max(r * 0.1, 0.03)) for px, py, pz, r in line], "vein", rng, 4, 5)


def far_niche(m):
    """A small keeper in a niche, a lamp between their knees."""
    rng = np.random.RandomState(551)
    lb.box_part(m, [0.0, -0.2, 0.7, 4.2, 0.4, 1.6], "native_stone", 0.08, rng)
    for s in (-1.0, 1.0):
        lb.box_part(m, [s * 1.75, 2.1, 0.5, 0.6, 4.2, 0.9], "native_stone", 0.1, rng)
        lb.sweep(m, [(s * 1.8, 4.1, 0.55), (s * 0.15, 5.7, 0.55)], [0.42, 0.3], 5, "native_stone")
    lb.box_part(m, [0.0, 2.6, -0.15, 3.2, 5.2, 0.3], "native_metal", 0.0, rng, 0.25)
    b = stone.Block((-1.5, -0.1, -0.2), (1.5, 4.4, 1.7), 0.07)
    b.melt([stone.slab((0, 0.45, 0.6), (1.1, 0.5, 0.6), soft=0.06), stone.limb((-0.75, 0.9, 0.7), (0.75, 0.9, 0.7), 0.42, 0.42),
            stone.limb((0, 0.9, 0.35), (0, 2.5, 0.4), 0.72, 0.48), stone.ball((0, 3.15, 0.5), (0.5, 0.6, 0.5))], 0.2)
    b.cut(stone.ball((0, 3.05, 1.05), (0.3, 0.42, 0.3)), 0.05)
    b.chips(30, (0.06, 0.16), seed=552)
    sculpt(m, b, 1800, "native_stone", 1.2)
    lb.icosphere(m, (0.0, 1.05, 1.25), 0.2, "lamp", rng, 1.5, 0.08)


def far_stair(m):
    """A stair cut up the face of a wall to a door high above, a lamp at every landing."""
    rng = np.random.RandomState(561)
    for i in range(26):
        x = -7.0 + i * 0.52
        lb.box_part(m, [x, i * 0.36, 0.55, 0.56, 0.3, 1.3], "native_stone", 0.04, rng, 0.9 + 0.2 * rng.uniform())
        if i % 3 == 0:
            lb.loft(m, [lb.cut_rect(x - 0.16, x + 0.16, -0.2, 0.3, 0.04, i * 0.36 - 1.5),
                        lb.cut_rect(x - 0.24, x + 0.24, -0.2, 1.0, 0.05, i * 0.36 - 0.1)], "native_stone", rng, tones=(0.7,))
    for x, y in ((-7.4, 0.1), (-0.9, 4.6), (6.4, 9.6)):
        lb.box_part(m, [x, y - 0.2, 0.7, 2.2, 0.45, 1.6], "native_stone", 0.08, rng)
        lb.box_part(m, [x - 0.8, y + 0.8, 0.9, 0.18, 1.6, 0.18], "native_metal", 0.02, rng)
        lb.icosphere(m, (x - 0.8, y + 1.75, 0.9), 0.2, "lamp", rng, 1.4, 0.08)
    for s in (-1.0, 1.0):
        lb.box_part(m, [6.8 + s * 1.15, 11.2, 0.2, 0.6, 3.6, 0.7], "native_stone", 0.08, rng)
    lb.box_part(m, [6.8, 11.0, -0.2, 1.7, 3.0, 0.3], "native_metal", 0.0, rng, 0.25)
    lb.box_part(m, [6.8, 13.2, 0.3, 3.4, 0.6, 1.0], "native_stone", 0.08, rng)


def far_chains(m):
    """What still hangs from the way down: chains and a cage that goes nowhere."""
    rng = np.random.RandomState(571)
    chain(m, (-1.3, 22.0, 0.0), 26.0, 0.3)
    chain(m, (1.3, 22.0, 0.4), 16.0, 0.3)
    chain(m, (0.2, 22.0, -1.1), 9.0, 0.3)
    y = 22.0 - 16.6
    for yy in (y, y - 2.4):
        ring = [(1.3 + math.cos(a) * 1.3, yy, 0.4 + math.sin(a) * 1.3) for a in np.linspace(0, math.tau, 13)[:-1]]
        lb.sweep(m, ring, [0.11] * 12, 5, "native_metal", closed=True)
    for k in range(6):
        a = k * math.tau / 6
        x, z = 1.3 + math.cos(a) * 1.3, 0.4 + math.sin(a) * 1.3
        if k != 2:
            lb.sweep(m, [(x, y - 2.4, z), (x, y, z), (1.3, y + 0.9, 0.4)], [0.08, 0.08, 0.06], 4, "native_metal")
    lb.box_part(m, [1.3, y - 2.5, 0.4, 2.3, 0.14, 2.3], "native_metal", 0.02, rng)


def far_rib(seed):
    """A rib of rock over a gallery: from floor to floor under its roof, 16 m across and 8 high."""
    def build(m):
        rng = np.random.RandomState(seed)
        b = stone.Block((-10.2, -1.4, -2.4), (10.2, 10.2, 2.4), 0.13)
        jit = lambda k: rng.uniform(-k, k)  # noqa: E731
        b.melt(stone.root([(-8.6 + jit(0.3), -0.8, jit(0.4), 1.5), (-8.0 + jit(0.4), 3.2, jit(0.5), 1.0),
                           (-5.4 + jit(0.6), 6.8, jit(0.6), 0.7), (jit(1.0), 8.4 + jit(0.3), jit(0.6), 0.75),
                           (5.4 + jit(0.6), 6.8, jit(0.6), 0.65), (8.1 + jit(0.4), 3.0, jit(0.5), 0.95),
                           (8.7 + jit(0.3), -0.8, jit(0.4), 1.45)], 6), 0.45)
        cut, x, y, z = b.part()
        b.d[cut] += (0.2 * b.noise(1.1, seed + 1) + 0.08 * b.noise(0.4, seed + 2)).astype(np.float32)
        b.chips(40, (0.12, 0.34), seed=seed + 3)
        sculpt(m, b, 3200, "cave")
        for _ in range(4):
            x = rng.uniform(-5.6, 5.6)
            y = 8.0 - (x / 8.0) ** 2 * 3.0
            cone(m, (x, y, jit(0.4)), (x + jit(0.2), y - rng.uniform(0.4, 1.2), jit(0.5)), rng.uniform(0.22, 0.42), "cave", rng, 6)

    return build


FAR = {
    "balcony": far_balcony,
    "gate": far_gate,
    "falls": far_falls,
    "bridge": far_bridge,
    "rootfan": far_rootfan,
    "niche": far_niche,
    "stair": far_stair,
    "chains": far_chains,
    "rib_a": far_rib(581),
    "rib_b": far_rib(591),
}


def export_far(out_dir, only=None):
    """The far things, one model each, into out_dir/vista."""
    folder = os.path.join(out_dir, "vista")
    os.makedirs(folder, exist_ok=True)
    materials = lb.make_materials()
    for name, build in FAR.items():
        if only is not None and name not in only:
            continue
        m = lb.Mesh()
        build(m)
        lb._clear_scene()
        obj = lb.mesh_object(name, m, materials)
        path = os.path.join(folder, name + ".glb")
        lb.export_objects(path, [obj])
        print("[far] %-10s %6d triangles" % (name, m.tris()))
