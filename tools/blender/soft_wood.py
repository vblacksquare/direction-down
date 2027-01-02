"""Makes one smooth body of the wood of a finished tree (.glb): its strands and boughs, and the old solid they were fitted
to (solids/<model>.npz, tree_kit.conform), flow into each other with no steps, patches or torn edges between them.

Needs no Blender. Run from the root of the repository, after the tree's builder, which writes the wood in separate parts:

    uv run --python 3.12 --with numpy --with scipy --with libigl --with scikit-image --with fast-simplification \
        python tools/blender/soft_wood.py mods/core/level/great_roots/gr_tree_2x2_a.glb [--faces 11000]

Only the wood that is drawn changes: what is solid stays in <model>.solid.res. Leaves and decor are kept to the byte. The
bark is wound along every limb of the old solid. Where two limbs meet, the second UVs are those of the other limb, and
1 - COLOR.a is its share, for tree_bark.gdshader to take the one over into the other. A model that has been through it is marked (asset.extras.soft_wood) and passed over.
"""

import argparse
import json
import os
import struct

import fast_simplification
import igl
import numpy as np
import scipy.sparse as sp
from scipy.ndimage import gaussian_filter, map_coordinates
from scipy.sparse.csgraph import connected_components
from skimage.measure import marching_cubes

SOLIDS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "solids")
TILE = (2.0, 4.0)  # metres of bark round a limb and along it (tree_kit.TILE)
CELL = 0.085  # m, of the grid the parts are melted together on
BLEND = 0.16  # m, how wide two strands flow into each other
BLEND_OLD = 0.4  # m, the same between the strands and the old solid
SUNK = 0.04  # m, how far the old solid lies under its own surface
MEET = 0.3  # m, how wide the bark of one limb goes over into that of the next
TWIST = 0.34  # how far the grain leans round a limb, metres for each metre along it
PATCH = 0.03  # a part with UVs this near to flat ones is a patch of the old solid (tree_kit._skin)
UNDER = 0.45  # m under the ground nothing is drawn
TYPES = {5126: "<f4", 5125: "<u4", 5123: "<u2", 5121: "<u1"}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


class Glb:
    def __init__(self, path):
        data = open(path, "rb").read()
        size = struct.unpack("<I", data[12:16])[0]
        self.head = json.loads(data[20:20 + size])
        self.body = data[28 + size:]

    def read(self, index):
        a = self.head["accessors"][index]
        view = self.head["bufferViews"][a["bufferView"]]
        kind, wide = TYPES[a["componentType"]], WIDTH[a["type"]]
        start = view.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.frombuffer(self.body, kind, a["count"] * wide, start).reshape(-1, wide)

    def replace(self, index, data):
        """Puts other numbers under an accessor; they go to a place of their own at the end."""
        a = self.head["accessors"][index]
        view = self.head["bufferViews"][a["bufferView"]]
        self.fresh = getattr(self, "fresh", {})
        self.fresh[a["bufferView"]] = data.tobytes()
        view.pop("byteStride", None)
        a["count"], a["byteOffset"] = len(data), 0
        if "min" in a:
            a["min"], a["max"] = data.min(0).tolist(), data.max(0).tolist()

    def add(self, data, kind):
        """A new accessor of floats; returns its number."""
        self.head["bufferViews"].append({"buffer": 0, "byteLength": 0, "target": 34962})
        self.head["accessors"].append({"bufferView": len(self.head["bufferViews"]) - 1, "componentType": 5126, "count": 0, "type": kind})
        self.replace(len(self.head["accessors"]) - 1, data)
        return len(self.head["accessors"]) - 1

    def write(self, path):
        out = b""
        for i, view in enumerate(self.head["bufferViews"]):
            start = view.get("byteOffset", 0)
            raw = self.fresh.get(i, self.body[start:start + view["byteLength"]])
            view["byteOffset"], view["byteLength"] = len(out), len(raw)
            out += raw + b"\0" * (-len(raw) % 4)
        self.head["buffers"][0]["byteLength"] = len(out)
        text = json.dumps(self.head, separators=(",", ":")).encode()
        text += b" " * (-len(text) % 4)
        with open(path, "wb") as f:
            f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(out)))
            f.write(struct.pack("<I4s", len(text), b"JSON") + text + struct.pack("<I4s", len(out), b"BIN\0") + out)


def parts_of(points, faces):
    """(welded points, welded faces, which part each face belongs to)."""
    near, back = np.unique(points.round(3), axis=0, return_inverse=True)
    welded = back.ravel()[faces]
    a, b = np.concatenate([welded[:, 0], welded[:, 1]]), np.concatenate([welded[:, 1], welded[:, 2]])
    _, label = connected_components(sp.coo_matrix((np.ones(len(a)), (a, b)), shape=(len(near),) * 2), directed=False)
    return near, welded, label[welded[:, 0]]


class Part:
    """A limb: its faces, and a UV for any point near it."""

    def __init__(self, points, faces):
        used, back = np.unique(faces, return_inverse=True)
        self.v, self.f = points[used].astype(float), back.reshape(-1, 3)

    def wind(self):
        """A line through the middle of the limb, which its bark is wound round."""
        # Points evenly over its faces: its own are in rings, and a line through those goes in jerks.
        a, b, c = (self.v[self.f[:, k]] for k in range(3))
        size = np.linalg.norm(np.cross(b - a, c - a), axis=1)
        rng = np.random.default_rng(5)
        face = rng.choice(len(size), 6000, p=size / size.sum())
        x, y = np.sqrt(rng.random((6000, 1))), rng.random((6000, 1))
        p = a[face] * (1.0 - x) + b[face] * x * (1.0 - y) + c[face] * x * y
        middle = p.mean(0)
        way = np.linalg.svd(p - middle, full_matrices=False)[2][0]
        way = way if way[1] >= 0 else -way
        t = (p - middle) @ way
        reach = (t.max() - t.min()) * 0.1
        at = np.linspace(t.min(), t.max(), 40)
        weight = np.exp(-((t[None] - at[:, None]) / reach) ** 2)
        self.line = (weight[..., None] * p[None]).sum(1) / weight.sum(1)[:, None]
        # Near an end the mean is drawn inwards along the limb: only what it is aside counts.
        self.line += ((at - (self.line - middle) @ way)[:, None]) * way
        self.at, self.way, self.middle = at, way, middle
        self.long = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(self.line, axis=0), axis=1))])
        side = np.cross(way, [0.0, 0.0, 1.0] if abs(way[2]) < 0.9 else [1.0, 0.0, 0.0])
        self.side = side / np.linalg.norm(side)
        self.other = np.cross(way, self.side)
        centre = np.stack([np.interp(t, at, self.line[:, k]) for k in range(3)], 1)
        self.turns = max(int(round(2 * np.pi * np.median(np.linalg.norm(p - centre, axis=1)) / TILE[0])), 1)

    def uv_at(self, p):
        """UVs of points, u only but for whole turns."""
        t = (p - self.middle) @ self.way
        off = p - np.stack([np.interp(t, self.at, self.line[:, k]) for k in range(3)], 1)
        turn = np.arctan2(off @ self.other, off @ self.side) / (2 * np.pi)
        along = np.interp(t, self.at, self.long)
        return np.stack([turn * self.turns + along * TWIST / TILE[0], along / TILE[1]], 1)

    def distance(self, p):
        return np.sqrt(np.maximum(igl.point_mesh_squared_distance(p, self.v, self.f)[0], 0.0))

    def signed(self, p):
        return np.asarray(igl.signed_distance(p, self.v, self.f, sign_type=igl.SIGNED_DISTANCE_TYPE_FAST_WINDING_NUMBER)[0])


def melt(into, other, blend):
    """The smaller of two distances, rounded where they are alike."""
    h = np.maximum(blend - np.abs(into - other), 0.0) / blend
    return np.minimum(into, other) - h * h * blend * 0.25


def field(parts, low, shape, blend, sunk=0.0):
    out = np.full(shape, 1.0)
    for part in parts:
        a = np.maximum(((part.v.min(0) - 0.6 - low) / CELL).astype(int), 0)
        b = np.minimum(((part.v.max(0) + 0.6 - low) / CELL).astype(int) + 1, shape)
        box = tuple(np.s_[i:j] for i, j in zip(a, b))
        axes = [low[k] + CELL * np.arange(a[k], b[k]) for k in range(3)]
        p = np.stack(np.meshgrid(*axes, indexing="ij"), -1)
        d = part.signed(p.reshape(-1, 3)).reshape(p.shape[:3]) + sunk
        out[box] = melt(out[box], np.clip(d, -1.0, 1.0), blend)
    return out


def relax(points, faces, times):
    """Smooths without shrinking (Taubin)."""
    n = len(points)
    a = faces[:, [0, 1, 2, 1, 2, 0]].ravel()
    b = faces[:, [1, 2, 0, 0, 1, 2]].ravel()
    near = sp.csr_matrix((np.ones(len(a)), (a, b)), shape=(n, n))
    near.data[:] = 1.0
    near = sp.diags(1.0 / np.maximum(np.asarray(near.sum(1)).ravel(), 1.0)) @ near
    for _ in range(times):
        for step in (0.5, -0.52):
            points = points + step * (near @ points - points)
    return points, near


def settle(label, faces):
    """Gives every face the limb most of its neighbours lie on, so that limbs meet along clean lines."""
    edges = np.sort(faces[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2), axis=1)
    owner = np.repeat(np.arange(len(faces)), 3)
    order = np.lexsort((edges[:, 1], edges[:, 0]))
    edges, owner = edges[order], owner[order]
    same = (edges[1:] == edges[:-1]).all(1)
    a, b = owner[:-1][same], owner[1:][same]
    n, kinds = len(faces), label.max() + 1
    link = sp.csr_matrix((np.ones(2 * len(a)), (np.r_[a, b], np.r_[b, a])), shape=(n, n))
    for _ in range(12):
        votes = sp.csr_matrix((np.ones(n), (np.arange(n), label)), shape=(n, kinds))
        label = np.asarray((link @ (link @ votes) * 0.5 + link @ votes + votes * 1.5).todense()).argmax(1)
    return label


def lay(limbs, which, v, f):
    """The UVs of every corner on the limb `which` its face is given to."""
    out = np.zeros((len(f), 3, 2))
    for i, limb in enumerate(limbs):
        mine = np.flatnonzero(which == i)
        if len(mine):
            got = limb.uv_at(v[f[mine]].reshape(-1, 3)).reshape(-1, 3, 2)
            # The bark meets itself once round the limb: the corners of a face stay on one side of that line.
            got[..., 0] -= np.round((got[..., 0] - got[:, :1, 0]) / limb.turns) * limb.turns
            out[mine] = got
    return out.reshape(-1, 2)


def soften(path, want):
    glb = Glb(path)
    if glb.head["asset"].get("extras", {}).get("soft_wood"):
        print(f"{path}: soft already")
        return
    pid = os.path.basename(path)[:-4]
    mesh = next(m for m in glb.head["meshes"] if m["name"] == pid + "_props")
    names = [glb.head["materials"][p["material"]]["name"] for p in mesh["primitives"]]
    prim = mesh["primitives"][names.index("tree_bark")]
    at = prim["attributes"]
    points, uv = glb.read(at["POSITION"]), glb.read(at["TEXCOORD_0"])
    faces = glb.read(prim["indices"]).reshape(-1, 3).astype(int)
    _, _, part_of = parts_of(points, faces)
    a, b, c = (points[faces[:, k]].astype(float) for k in range(3))
    normal = np.cross(b - a, c - a)
    strands = []
    for k in range(part_of.max() + 1):
        mine = part_of == k
        flat = np.where(np.abs(normal[mine][:, :1]) > np.abs(normal[mine][:, 2:]), points[faces[mine]][..., 2], points[faces[mine]][..., 0]) / TILE[0]
        u = uv[faces[mine]][..., 0]
        if np.median(np.abs(flat - u)) > PATCH and mine.sum() > 8:
            strands.append(Part(points, faces[mine]))
    data = np.load(os.path.join(SOLIDS, pid + ".npz"))
    old = data["faces"].reshape(-1, 3).astype(float)
    old_points, old_faces, old_of = parts_of(old, np.arange(len(old)).reshape(-1, 3)[:, ::-1])
    limbs = [Part(old_points, old_faces[old_of == k]) for k in range(old_of.max() + 1)]
    for limb in limbs:
        limb.wind()
    print(f"{pid}: {len(strands)} strands, {len(limbs)} limbs of the old solid, {len(faces)} faces")

    everything = np.concatenate([p.v for p in strands + limbs])
    low = everything.min(0) - 0.7
    shape = tuple(((everything.max(0) + 0.7 - low) / CELL).astype(int) + 1)
    d = melt(field(strands, low, shape, BLEND), field(limbs, low, shape, BLEND, SUNK), BLEND_OLD)
    d = gaussian_filter(d, 0.7)
    v, f, _, _ = marching_cubes(d, 0.0)
    v = v * CELL + low
    wide, deep = (int(x) for x in data["size"])
    heights = data["heights"].reshape(deep * 10 + 1, wide * 10 + 1)
    ground = lambda p: map_coordinates(heights, [p[:, 2] + deep * 5, p[:, 0] + wide * 5], order=1, mode="nearest")
    f = f[((v[:, 1] - ground(v))[f] > -UNDER).any(1)]
    # Crumbs that hang by themselves are no wood.
    _, piece = connected_components(sp.coo_matrix((np.ones(2 * len(f)), (np.r_[f[:, 0], f[:, 1]], np.r_[f[:, 1], f[:, 2]])), shape=(len(v),) * 2), directed=False)
    f = f[np.bincount(piece[f[:, 0]], minlength=piece.max() + 1)[piece[f[:, 0]]] > 300]
    used, back = np.unique(f, return_inverse=True)
    v, f = v[used], back.reshape(-1, 3)
    v, _ = relax(v, f, 8)
    v, f = fast_simplification.simplify(v.astype(np.float32), f.astype(np.int32), target_count=want, agg=3)
    v, f = v.astype(float), f.astype(int)
    v, near = relax(v, f, 1)

    # Normals of the melted body itself, not of its faces.
    smooth = gaussian_filter(d, 1.3)
    where = ((v - low) / CELL).T
    n = np.stack([map_coordinates(np.gradient(smooth, axis=k), where, order=1) for k in range(3)], 1)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    if (np.einsum("ij,ij->i", np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]), n[f].mean(1)) < 0).mean() > 0.5:
        f = f[:, ::-1]

    # Which limb every face lies on, with its UVs there, and which one comes next: where limbs meet, the bark of the one
    # goes over into the bark of the other (tree_bark.gdshader).
    away = np.stack([p.distance(v) for p in limbs], 1)
    label = settle(away[f].mean(1).argmin(1), f)
    rest = away[f].mean(1)
    rest[np.arange(len(f)), label] = np.inf
    other = rest.argmin(1)
    uvs = [lay(limbs, which, v, f) for which in (label, other)]
    rows = np.arange(len(f))[:, None]
    lean = away[f][rows, np.arange(3)[None], label[:, None]] - away[f][rows, np.arange(3)[None], other[:, None]]
    share = np.clip(0.5 + lean / (2.0 * MEET), 0.0, 1.0).ravel()

    # Shade: in the hollows of the body, and a little where two limbs meet.
    hollow = np.einsum("ij,ij->i", near @ v - v, n)
    for _ in range(2):
        hollow = near @ hollow
    shade = 0.9 - np.clip(hollow / 0.03, -0.1, 0.5)
    over = v[:, 1] - ground(v)
    foot = np.clip(1.0 - over / 1.6, 0.0, 1.0)

    # A corner is shared by the faces that have the same point and nearly the same UVs.
    corner = np.column_stack([f.ravel(), *(np.round(u * 512).astype(int) for u in uvs), np.round(share * 64).astype(int)])
    _, pick, index = np.unique(corner, axis=0, return_index=True, return_inverse=True)
    index = index.ravel()
    at_point, share = f.ravel()[pick], share[pick]
    shaded = np.clip(shade[at_point] - 0.12 * (1.0 - np.abs(2.0 * share - 1.0)), 0.25, 1.0)
    made = np.stack([shaded, foot[at_point], np.full(len(pick), 0.5), 1.0 - share], 1)
    glb.replace(at["POSITION"], v[at_point].astype("<f4"))
    glb.replace(at["NORMAL"], n[at_point].astype("<f4"))
    glb.replace(at["TEXCOORD_0"], uvs[0][pick].astype("<f4"))
    at["TEXCOORD_1"] = glb.add(uvs[1][pick].astype("<f4"), "VEC2")
    glb.replace(at["COLOR_0"], (np.clip(made, 0, 1) * 65535).round().astype("<u2"))
    small = len(pick) < 65535
    glb.head["accessors"][prim["indices"]]["componentType"] = 5123 if small else 5125
    glb.replace(prim["indices"], index.astype("<u2" if small else "<u4")[:, None])
    glb.head["asset"].setdefault("extras", {})["soft_wood"] = 1
    glb.write(path)
    print(f"{pid}: one body of {len(f)} faces, {len(pick)} points")


if __name__ == "__main__":
    args = argparse.ArgumentParser()
    args.add_argument("models", nargs="+")
    args.add_argument("--faces", type=int, default=11000)
    args = args.parse_args()
    for model in args.models:
        soften(model, args.faces)
