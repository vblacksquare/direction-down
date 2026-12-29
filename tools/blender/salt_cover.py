"""Boxes over all the stone that rises from the ground in a piece's model.

The players collide with the model as it is seen, but the enemies' height grid, and through it where chests may lie,
takes from it only what stands on the piece's boxes (PieceSolid). The carved giants and cliffs reach far beyond the
plain cores they were hung on, so after the pieces are exported this reads each model back and adds boxes wherever its
stone stands at the height of a walker and no box holds it yet. A box only says where to look, the grid takes the
model's own surface there, so nothing solid appears where the model has none.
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


def triangles(path):
    """The solid triangles of a model in the game's space, and +1 for one turned up, -1 for one turned down."""
    lb._clear_scene()
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    tris, turned = [], []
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
    return np.array(tris, float), turned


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
        tris, turned = triangles(os.path.join(out_dir, piece["glb"]))
        cells = columns_of(piece, tris, turned)
        more = covers(piece, cells)
        if more:
            piece["boxes"] += more
            total += len(more)
            print("[cover] %-16s %3d boxes beyond its cores" % (piece["id"], len(more)))
    lb.write_blocks_json(path, pieces)
    print("[cover] %d boxes added" % total)
