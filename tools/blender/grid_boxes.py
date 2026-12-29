"""Boxes for what of a piece's model the enemies' height grid would not see.

The game puts a model on that grid only where its boxes are (PieceSolid): a cell whose box is lower than the stone
standing over the floor there, or that has no box, is walked into. This finds such cells on the model itself, as the
game reads it (half a metre a cell, the `_decor` parts not solid), and adds boxes as high as the stone goes. The
piece must be placed on the half-metre lattice for its cells to be the world's.

hollow_blocks.py runs it on every piece it builds. By itself it mends a blocks.json from the models beside it:
    uv run --with numpy python tools/blender/grid_boxes.py mods/core/level/hollow
"""
import json
import math
import os
import struct
import sys

import numpy as np

CELL = 0.5
# Where an enemy's body is over the floor of a piece.
BODY = 1.0
# How high the stone goes is rounded up to this, so that neighbouring cells make one box.
STEP = 0.5


def model_triangles(path):
    """The solid triangles of a .glb as the game takes them, (n, 3, 3) in Godot's axes."""
    data = open(path, "rb").read()
    size = struct.unpack("<I", data[12:16])[0]
    head = json.loads(data[20:20 + size])
    blob = data[28 + size:]

    def read(index):
        acc = head["accessors"][index]
        view = head["bufferViews"][acc["bufferView"]]
        kind = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}[acc["componentType"]]
        wide = {"SCALAR": 1, "VEC3": 3}[acc["type"]]
        start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
        step = view.get("byteStride", 0) or wide * kind().itemsize
        raw = np.frombuffer(blob, np.uint8, (acc["count"] - 1) * step + wide * kind().itemsize, start)
        rows = np.lib.stride_tricks.as_strided(raw, (acc["count"], wide * kind().itemsize), (step, 1))
        return np.frombuffer(rows.tobytes(), kind).reshape(acc["count"], wide)

    out = []
    for node in head["nodes"]:
        name = node.get("name", "")
        if "mesh" not in node or name.endswith("_decor") or name == "terrain":
            continue
        assert not any(k in node for k in ("matrix", "rotation", "scale", "translation")), "%s: a moved node" % path
        for part in head["meshes"][node["mesh"]]["primitives"]:
            points = read(part["attributes"]["POSITION"]).astype(float)
            out.append(points[read(part["indices"]).ravel().astype(int)].reshape(-1, 3, 3))
    return np.concatenate(out) if out else np.zeros((0, 3, 3))


def extra_boxes(tris, boxes, size):
    """The boxes to add to `boxes` of a piece `size` blocks large for its solid triangles."""
    columns, rows = int(size[0] * 10 / CELL), int(size[1] * 10 / CELL)
    hits = {}
    for a, b, c in tris:
        area = (b[0] - a[0]) * (c[2] - a[2]) - (c[0] - a[0]) * (b[2] - a[2])
        if abs(area) < 1e-6:
            continue
        lo = [max(math.ceil(min(a[k], b[k], c[k]) / CELL + n * 0.5 - 0.5), 0) for k, n in ((0, columns), (2, rows))]
        hi = [min(math.floor(max(a[k], b[k], c[k]) / CELL + n * 0.5 - 0.5), n - 1) for k, n in ((0, columns), (2, rows))]
        for j in range(lo[1], hi[1] + 1):
            for i in range(lo[0], hi[0] + 1):
                px, pz = (i + 0.5 - columns * 0.5) * CELL, (j + 0.5 - rows * 0.5) * CELL
                u = ((px - a[0]) * (c[2] - a[2]) - (c[0] - a[0]) * (pz - a[2])) / area
                v = ((b[0] - a[0]) * (pz - a[2]) - (px - a[0]) * (b[2] - a[2])) / area
                if u >= -1e-4 and v >= -1e-4 and u + v <= 1.0001:
                    hits.setdefault((i, j), []).append((a[1] + u * (b[1] - a[1]) + v * (c[1] - a[1]), 1 if area > 0 else -1))
    need = {}
    for (i, j), here in hits.items():
        above = sorted(h for h in here if h[0] > BODY)
        inside = sum(turn for _, turn in above)
        if inside == 0:
            continue
        for y, turn in above:
            inside -= turn
            if inside == 0:
                px, pz = (i + 0.5 - columns * 0.5) * CELL, (j + 0.5 - rows * 0.5) * CELL
                have = max((b[1] + b[4] / 2 for b in boxes if (len(b) < 7 or b[6])
                            and abs(px - b[0]) <= b[3] / 2 and abs(pz - b[2]) <= b[5] / 2), default=-1e9)
                if have + 0.06 < y:
                    need[(i, j)] = math.ceil((y + 0.01) / STEP) * STEP
                break
    # Runs along x of one height, then runs of the same ends in the rows after, made one.
    runs = {}
    for j in range(rows):
        i = 0
        while i < columns:
            if (i, j) not in need:
                i += 1
                continue
            end = i
            while need.get((end + 1, j)) == need[(i, j)]:
                end += 1
            runs.setdefault((i, end, need[(i, j)]), []).append(j)
            i = end + 1
    out = []
    for (i0, i1, high), found in sorted(runs.items()):
        first = last = found[0]
        for j in found[1:] + [None]:
            if j is not None and j == last + 1:
                last = j
                continue
            x0, x1 = (i0 - columns * 0.5) * CELL, (i1 + 1 - columns * 0.5) * CELL
            z0, z1 = (first - rows * 0.5) * CELL, (last + 1 - rows * 0.5) * CELL
            out.append([(x0 + x1) / 2, (high - 0.1) / 2, (z0 + z1) / 2, x1 - x0, high + 0.1, z1 - z0])
            first = last = j
    return out


def mend(folder):
    """Adds to blocks.json of `folder` the boxes its models ask for; the number added."""
    path = os.path.join(folder, "blocks.json")
    text = open(path).read()
    added = 0
    for piece in json.loads(text)["pieces"]:
        if not piece.get("boxes") or "glb" not in piece:
            continue
        more = extra_boxes(model_triangles(os.path.join(folder, piece["glb"])), piece["boxes"], piece["size"])
        if not more:
            continue
        # The file keeps its layout: only the boxes of this piece are written anew.
        start = text.index('"id": %s' % json.dumps(piece["id"]))
        start = text.index('"boxes": ', start) + len('"boxes": ')
        _, length = json.JSONDecoder().raw_decode(text[start:])
        text = text[:start] + json.dumps(piece["boxes"] + more) + text[start + length:]
        added += len(more)
        print("[grid] %-20s %d boxes added" % (piece["id"], len(more)))
    open(path, "w").write(text)
    return added


if __name__ == "__main__":
    mend(sys.argv[1])
