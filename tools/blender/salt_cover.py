"""Boxes over all the stone that rises from the ground in a piece's model.

The players collide with the model as it is seen, but the enemies' height grid, and through it where chests may lie,
takes from it only what stands on the piece's boxes (PieceSolid). The carved giants and cliffs reach far beyond the
plain cores they were hung on, so after the pieces are exported this reads each model back and adds boxes wherever its
stone stands at the height of a walker and no box holds it yet. A box only says where to look, the grid takes the
model's own surface there, so nothing solid appears where the model has none.

The grid also stops at open air over the stone, and a hero who got onto what is above it could not be followed there.
So a second pass takes boxes up to the tops to stand on over cells the grid already holds higher than a walker. Over
open ground (an arch, a rib) none goes: it would wall the walkers out from under it. And the grid has one height to a
cell: a cell with a floor to stand on under its top keeps the floor, or a hero down there could not be got at.
"""

import json
import math
import os

import bpy
import numpy as np

import level_blocks as lb

## The cell of the enemies' height grid (Level.HCELL), and the points of one that are looked at.
CELL = 0.5
SUB = (0.12, 0.38)
## Stone this high over the piece's ground is looked for: lower is nothing to speak of (the seal's channel goes round
## what stands higher), higher is walked under.
PROBES = (0.3, 0.45, 0.9, 1.4)
LOW, HIGH = 0.3, 1.6
## Open air of this height ends a column (PieceSolid.GAP).
GAP = 1.0
## The most cells a box may be across on its shorter side: a broader one would be a height a chest is put on
## (Level.HIGH_SIZE, 1.4 m both ways), and these are only the outline of the carving.
NARROW = 2
## A box goes no higher than this over the ground: what stands on up from it the grid finds by itself, and flyers
## need not climb over the masts.
CAP = 9.0
## A top over a gap is reached only from stone the grid already holds this high: under less, somebody walks.
BASE = 2.5
## A top is one to stand on when it is turned up at least this much (the cosine of 45 degrees) and has this much air.
FLAT, HEAD = 0.7, 1.8
## The mesh may stick out of its boxes by this much (PieceSolid.TRIM).
TRIM = 0.06


def triangles(path):
    """The solid triangles of a model in the game's space, +1 for one turned up and -1 for one turned down, and
    whether each is flat enough to stand on."""
    lb._clear_scene()
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    tris, turned, flat = [], [], []
    for obj in set(bpy.data.objects) - before:
        if obj.type != "MESH" or obj.name.endswith("_decor") or obj.name == "terrain":
            continue
        mesh, place = obj.data, obj.matrix_world
        mesh.calc_loop_triangles()
        pts = [place @ v.co for v in mesh.vertices]
        for t in mesh.loop_triangles:
            a, b, c = (pts[i] for i in t.vertices)
            normal = (b - a).cross(c - a)
            tris.append([(p.x, p.z, -p.y) for p in (a, b, c)])
            turned.append(1 if normal.z > 0 else -1)
            flat.append(normal.z > FLAT * normal.length)
    return np.array(tris, float), turned, flat


def columns_of(piece, tris, turned):
    """Cell (row, column) -> [the height a box over it has to reach, the height it may not pass: that of what next
    hangs over the column, which a taller box would take into the ground]."""
    w, d = piece["size"]
    cols, rows = int(round(w * 10 / CELL)), int(round(d * 10 / CELL))
    h = np.array(piece["heights"], float).reshape(d * 10 + 1, w * 10 + 1)
    hits = {}
    for tri, way in zip(tris, turned):
        a, b, c = tri
        area = (b[0] - a[0]) * (c[2] - a[2]) - (c[0] - a[0]) * (b[2] - a[2])
        if abs(area) < 1e-6:
            continue
        # Samples sit at SUB[0] and SUB[1] of every cell, two to a cell each way: about one every quarter metre. The
        # range is taken a sample wide on both sides, the test below says which are inside.
        x0, x1 = tri[:, 0].min() + w * 5, tri[:, 0].max() + w * 5
        z0, z1 = tri[:, 2].min() + d * 5, tri[:, 2].max() + d * 5
        i = np.arange(max(int(x0 * 4) - 1, 0), min(int(x1 * 4) + 2, cols * 2))
        j = np.arange(max(int(z0 * 4) - 1, 0), min(int(z1 * 4) + 2, rows * 2))
        if not len(i) or not len(j):
            continue
        px = (i // 2) * CELL + np.where(i % 2, SUB[1], SUB[0]) - w * 5
        pz = (j // 2) * CELL + np.where(j % 2, SUB[1], SUB[0]) - d * 5
        gx, gz = np.meshgrid(px, pz)
        u = ((gx - a[0]) * (c[2] - a[2]) - (c[0] - a[0]) * (gz - a[2])) / area
        v = ((b[0] - a[0]) * (gz - a[2]) - (gx - a[0]) * (b[2] - a[2])) / area
        inside = (u >= -1e-6) & (v >= -1e-6) & (u + v <= 1 + 1e-6)
        y = a[1] + u * (b[1] - a[1]) + v * (c[1] - a[1])
        for jj, ii in zip(*np.nonzero(inside)):
            hits.setdefault((int(j[jj]), int(i[ii])), []).append((float(y[jj, ii]), way))
    out = {}
    for (j, i), column in hits.items():
        x = (i // 2) * CELL + SUB[i % 2] - w * 5
        z = (j // 2) * CELL + SUB[j % 2] - d * 5
        ground = lb.tri_height(h, w, d, x, z)
        column.sort()
        # Where it first stands in the way: inside the stone (more faces turned up over the point than down), or at
        # a surface between the heights.
        start = None
        for probe in PROBES:
            if sum(way for y, way in column if y > ground + probe) > 0:
                start = ground + probe
                break
        if start is None:
            met = [y for y, _ in column if ground + LOW <= y <= ground + HIGH]
            if not met:
                continue
            start = met[0]
        top, inside = start, max(sum(way for y, way in column if y > start), 0)
        for y, way in column:
            if y < start:
                continue
            if way > 0:
                top, inside = y, max(inside - 1, 0)
            else:
                if inside == 0 and y - top > GAP:
                    break
                inside += 1
        limit = min(top, ground + CAP)
        # A box under all the faces of a column would find none: it then reaches to the top.
        if not any(y <= limit + 0.05 for y, _ in column):
            limit = top
        over = min((y - 0.06 for y, _ in column if y > top + 0.05), default=1e9)
        key = (j // 2, i // 2)
        had = out.get(key, [-1e9, 1e9])
        out[key] = [max(had[0], limit), min(had[1], over)]
    return out


def middles(piece, tris, turned, flat):
    """Cell (row, column) -> what the model has over its middle, which is what the grid reads: sorted
    [(height, way, flat enough to stand on)]."""
    w, d = piece["size"]
    cols, rows = int(round(w * 10 / CELL)), int(round(d * 10 / CELL))
    out = {}
    for tri, way, level in zip(tris, turned, flat):
        a, b, c = tri
        area = (b[0] - a[0]) * (c[2] - a[2]) - (c[0] - a[0]) * (b[2] - a[2])
        if abs(area) < 1e-6:
            continue
        i = np.arange(max(int((tri[:, 0].min() + w * 5) / CELL) - 1, 0), min(int((tri[:, 0].max() + w * 5) / CELL) + 2, cols))
        j = np.arange(max(int((tri[:, 2].min() + d * 5) / CELL) - 1, 0), min(int((tri[:, 2].max() + d * 5) / CELL) + 2, rows))
        if not len(i) or not len(j):
            continue
        gx, gz = np.meshgrid((i + 0.5) * CELL - w * 5, (j + 0.5) * CELL - d * 5)
        u = ((gx - a[0]) * (c[2] - a[2]) - (c[0] - a[0]) * (gz - a[2])) / area
        v = ((b[0] - a[0]) * (gz - a[2]) - (gx - a[0]) * (b[2] - a[2])) / area
        inside = (u >= -1e-4) & (v >= -1e-4) & (u + v <= 1 + 1e-4)
        y = a[1] + u * (b[1] - a[1]) + v * (c[1] - a[1])
        for jj, ii in zip(*np.nonzero(inside)):
            out.setdefault((int(j[jj]), int(i[ii])), []).append((float(y[jj, ii]), way, level))
    for column in out.values():
        column.sort()
    return out


def grid_top(piece, key, column):
    """How high the grid stands over a cell with the piece's boxes as they are (PieceSolid), None with nothing."""
    w, d = piece["size"]
    x, z = (key[1] + 0.5) * CELL - w * 5, (key[0] + 0.5) * CELL - d * 5
    limit = max((b[1] + b[4] / 2 for b in piece["boxes"] if (len(b) < 7 or b[6])
                 and abs(x - b[0]) <= b[3] / 2 and abs(z - b[2]) <= b[5] / 2), default=None)
    if limit is None:
        return None
    top = max((y for y, _, _ in column if y <= limit + TRIM), default=None)
    if top is None:
        return None
    inside = 0
    for y, way, _ in column:
        if y <= limit + TRIM:
            continue
        if way > 0:
            top, inside = y, max(inside - 1, 0)
        else:
            if inside == 0 and y - top > GAP:
                break
            inside += 1
    return top


def perches(piece, tris, turned, flat):
    """Cell -> [height, the height a box may not pass], as columns_of gives: the tops to stand on to take the grid up
    to, over the cells that have no floor of their own to lose."""
    w, d = piece["size"]
    h = np.array(piece["heights"], float).reshape(d * 10 + 1, w * 10 + 1)
    out, tops = {}, {}
    for key, column in middles(piece, tris, turned, flat).items():
        top = tops[key] = grid_top(piece, key, column)
        if top is None or top < lb.tri_height(h, w, d, (key[1] + 0.5) * CELL - w * 5, (key[0] + 0.5) * CELL - d * 5) + BASE:
            continue
        found = [y for y, way, level in column if way > 0 and level and y > top + 0.05
                 and not any(y + 0.05 < o < y + HEAD for o, _, _ in column)]
        if not found:
            continue
        y = max(found)
        cell = [y, min((o - 0.06 for o, _, _ in column if o > y + 0.05), default=1e9)]
        floor = any(level and way > 0 and abs(o - top) < 0.05 for o, way, level in column) \
            and not any(top + 0.05 < o < top + HEAD for o, _, _ in column)
        if not floor:
            out[key] = cell
    return without_cracks(out, tops)


def without_cracks(out, tops):
    """A slot one cell wide with rock over it, between cells higher than it, the grid fills (PieceSolid._fill_crack),
    and the floor in it would be lost: of two cells that would make one so, neither is taken up."""
    def height(key):
        top = tops.get(key)
        return -1e9 if top is None else max(top, out[key][0] if key in out else top)

    changed = True
    while changed:
        changed = False
        for (j, i), top in tops.items():
            if top is None or (j, i) in out:
                continue
            for pair in (((j, i - 1), (j, i + 1)), ((j - 1, i), (j + 1, i))):
                raised = [key for key in pair if key in out]
                if raised and min(height(pair[0]), height(pair[1])) > top + GAP \
                        and min(tops.get(pair[0]) or -1e9, tops.get(pair[1]) or -1e9) <= top + GAP:
                    for key in raised:
                        del out[key]
                    changed = True
    return out


def held(piece, key, high):
    """Whether a box of the piece already reaches that high over the middle of the cell."""
    w, d = piece["size"]
    x, z = (key[1] + 0.5) * CELL - w * 5, (key[0] + 0.5) * CELL - d * 5
    return any(abs(x - b[0]) <= b[3] / 2 and abs(z - b[2]) <= b[5] / 2 and b[1] + b[4] / 2 >= high - 0.05
               for b in piece["boxes"])


def covers(piece, cells):
    """The cells no core holds as few boxes: rectangles that one height serves, no taller than anything hanging over
    one of their cells."""
    w, d = piece["size"]
    cols, rows = int(round(w * 10 / CELL)), int(round(d * 10 / CELL))
    left = {key for key, (need, _) in cells.items() if not held(piece, key, need)}
    out = []

    def fits(keys, need, most):
        for key in keys:
            if key not in cells:
                return None
            need, most = max(need, cells[key][0]), min(most, cells[key][1])
        # Nothing to gain by a step further if it only takes in what is held already.
        return (need, most) if need + 0.04 <= most else None

    for j in range(rows):
        for i in range(cols):
            if (j, i) not in left:
                continue
            need, most = cells[(j, i)]
            wide = deep = 1
            while True:
                got = fits([(j, i + wide)], need, most)
                if got is None or (j, i + wide) not in left:
                    break
                need, most = got
                wide += 1
            while True:
                row = [(j + deep, i + k) for k in range(wide)]
                if wide > NARROW and deep == NARROW:
                    break
                got = fits(row, need, most)
                if got is None or not any(key in left for key in row):
                    break
                need, most = got
                deep += 1
            left.difference_update((j + n, i + k) for n in range(deep) for k in range(wide))
            high = min(need + 0.03, max(most, need))
            x0, x1 = i * CELL - w * 5 + 0.01, (i + wide) * CELL - w * 5 - 0.01
            z0, z1 = j * CELL - d * 5 + 0.01, (j + deep) * CELL - d * 5 - 0.01
            out.append([round(v, 3) for v in ((x0 + x1) / 2, (high - 0.5) / 2, (z0 + z1) / 2, x1 - x0, high + 0.5, z1 - z0)])
    return out


def cover(out_dir):
    path = os.path.join(out_dir, "blocks.json")
    with open(path) as fh:
        pieces = json.load(fh)["pieces"]
    total = 0
    for piece in pieces:
        # A piece without a box is not solid at all: the low ones, stepped over by everyone.
        if not piece.get("glb") or not piece["boxes"]:
            continue
        tris, turned, flat = triangles(os.path.join(out_dir, piece["glb"]))
        more = covers(piece, columns_of(piece, tris, turned))
        piece["boxes"] += more
        over = covers(piece, perches(piece, tris, turned, flat))
        piece["boxes"] += over
        total += len(more) + len(over)
        if more or over:
            print("[cover] %-16s %3d boxes beyond its cores, %3d up to tops" % (piece["id"], len(more), len(over)))
    lb.write_blocks_json(path, pieces)
    print("[cover] %d boxes added" % total)
