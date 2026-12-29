"""Toll's rags: hangs the torn edges of his mantle and of his sleeves on chains of bones of their own, for the springs of
the game (CharacterDef.swings, mods/core/toll.gd MANTLE and SLEEVES).

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/toll_rags.py -- --from <toll.glb without them> --out mods/core/models/toll.glb

It works on the file itself, not through Blender's importer: the mesh, the pictures and the clips stay as they are, byte
for byte; only bones are added and the weights of the rags change. It has been run on the model in the repository, which
is why it wants one without these bones (git show 00e82a20c:mods/core/models/toll.glb). toll.py passes the bones through.

His body is one closed skin, so a rag is known by being thin: from there `free` grows along the cloth towards the tip of a
strip, and goes below zero into the cloth it hangs from. Each piece of torn edge is parted into strips SPAN wide and each
strip gets two bones, <mantle or cuff>_<number>_0 and _1, children of whatever bone held the cloth there.
"""

import collections
import heapq
import json
import struct
import sys

import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

THIN = 0.03  # metres; anything thicker is him, not a rag
SPAN = 0.085  # metres of torn edge to a chain
ABOVE = 0.07  # how far into the cloth above it a rag takes hold
LOOSE = 0.045  # from here on a rag is moved by its bones alone
WHERE = (1.03, 1.52)  # heights between which there are rags without bones
HELD_BY = ("chest", "spine", "shoulder.L", "shoulder.R", "drape.L", "drape.R", "upper_arm.L", "upper_arm.R")
TYPES = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


class Glb:
    def __init__(self, path):
        raw = open(path, "rb").read()
        size = struct.unpack("<I", raw[12:16])[0]
        self.j = json.loads(raw[20:20 + size])
        blob = raw[28 + size:]
        self.views = [bytearray(blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]) for v in self.j["bufferViews"]]

    def get(self, index):
        a = self.j["accessors"][index]
        kind, wide = TYPES[a["componentType"]], WIDTH[a["type"]]
        return np.frombuffer(bytes(self.views[a["bufferView"]]), kind, a["count"] * wide, a.get("byteOffset", 0)).reshape(-1, wide).copy()

    def put(self, index, data):
        """The accessor has its view to itself, as Blender writes them."""
        a = self.j["accessors"][index]
        assert sum(x.get("bufferView") == a["bufferView"] for x in self.j["accessors"]) == 1
        a["count"] = len(data)
        self.views[a["bufferView"]] = bytearray(data.astype(TYPES[a["componentType"]]).tobytes())

    def save(self, path):
        blob = bytearray()
        for view, data in zip(self.j["bufferViews"], self.views):
            blob += b"\0" * (-len(blob) % 4)
            view["byteOffset"], view["byteLength"] = len(blob), len(data)
            blob += data
        blob += b"\0" * (-len(blob) % 4)
        self.j["buffers"][0]["byteLength"] = len(blob)
        text = json.dumps(self.j, separators=(",", ":"), ensure_ascii=False).encode()
        text += b" " * (-len(text) % 4)
        with open(path, "wb") as f:
            f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)))
            f.write(struct.pack("<I4s", len(text), b"JSON") + text + struct.pack("<I4s", len(blob), b"BIN\0") + blob)


def matrix(node):
    x, y, z, w = node.get("rotation", (0, 0, 0, 1))
    m = np.eye(4)
    m[:3, :3] = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                          [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                          [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]) * np.array(node.get("scale", (1, 1, 1)))
    m[:3, 3] = node.get("translation", (0, 0, 0))
    return m


def quaternion(m):
    q = Matrix(m[:3, :3].tolist()).to_quaternion()
    return [q.x, q.y, q.z, q.w]


def soft(a, b, x):
    k = np.clip((x - a) / (b - a), 0.0, 1.0)
    return k * k * (3 - 2 * k)


def spread(near, start, inside):
    """How far along the cloth every point is from those in `start`, going only where `inside`."""
    far = np.full(len(near), np.inf)
    far[start] = 0.0
    queue = [(0.0, i) for i in np.nonzero(start)[0]]
    while queue:
        d, i = heapq.heappop(queue)
        if d > far[i]:
            continue
        for k, long in near[i]:
            if inside[k] and d + long < far[k]:
                far[k] = d + long
                heapq.heappush(queue, (d + long, k))
    return far


def pieces(near, among):
    """The connected pieces of the points in `among`, biggest first."""
    seen, out = ~among, []
    for start in np.nonzero(among)[0]:
        if seen[start]:
            continue
        seen[start], piece, todo = True, [], [start]
        while todo:
            i = todo.pop()
            piece.append(i)
            for k, _ in near[i]:
                if not seen[k]:
                    seen[k] = True
                    todo.append(k)
        out.append(np.array(piece))
    return sorted(out, key=len, reverse=True)


def parted(points, count):
    """`count` middles spread evenly over the points: the farthest from all before, then a few rounds of evening out."""
    middles = [points[points[:, 0].argmin()]]
    while len(middles) < count:
        middles.append(points[np.min([np.linalg.norm(points - m, axis=1) for m in middles], axis=0).argmax()])
    middles = np.array(middles)
    for _ in range(25):
        own = np.linalg.norm(points[:, None] - middles[None], axis=2).argmin(1)
        middles = np.array([points[own == k].mean(0) if (own == k).any() else middles[k] for k in range(count)])
    return middles, own


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    opts = dict(zip(argv[::2], argv[1::2]))
    glb = Glb(opts["--from"])
    j = glb.j
    joints = j["skins"][0]["joints"]
    names = [j["nodes"][k]["name"] for k in joints]
    if any(n.startswith("mantle_") for n in names):
        sys.exit("[rags] this model has them already")
    cloth = next(p for m in j["meshes"] for p in m["primitives"] if j["materials"][p["material"]]["name"] == "toll_cloth")
    at = cloth["attributes"]
    place, faces = glb.get(at["POSITION"]), glb.get(cloth["indices"]).reshape(-1, 3)
    bones, weights = glb.get(at["JOINTS_0"]), glb.get(at["WEIGHTS_0"])
    whole = 1.0 if weights.dtype == np.float32 else float(np.iinfo(weights.dtype).max)

    # One point for all the vertices that share a place.
    _, first, same = np.unique(np.round(place * 1e5).astype(np.int64), axis=0, return_index=True, return_inverse=True)
    same = same.ravel()
    points = place[first].astype(float)
    faces = same[faces]
    faces = faces[(faces[:, 0] != faces[:, 1]) & (faces[:, 1] != faces[:, 2]) & (faces[:, 0] != faces[:, 2])]
    held = np.zeros((len(points), len(names)))
    for k in range(4):
        np.maximum.at(held, (same, bones[:, k]), weights[:, k] / whole)
    held_by = np.array(names)[held.argmax(1)]
    edges = np.unique(np.sort(np.concatenate([faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]]), axis=1), axis=0)
    near = [[] for _ in points]
    for a, b in edges:
        long = float(np.linalg.norm(points[a] - points[b]))
        near[a].append((b, long))
        near[b].append((a, long))

    # How thick he is at every point, straight in.
    out = np.zeros_like(points)
    flat = np.cross(points[faces[:, 1]] - points[faces[:, 0]], points[faces[:, 2]] - points[faces[:, 0]])
    for k in range(3):
        np.add.at(out, faces[:, k], flat)
    out /= np.linalg.norm(out, axis=1, keepdims=True) + 1e-12
    tree = BVHTree.FromPolygons([tuple(p) for p in points.tolist()], [tuple(f) for f in faces.tolist()], all_triangles=True)
    band = (points[:, 1] > WHERE[0]) & (points[:, 1] < WHERE[1]) & ~np.isin(held_by, ("hips", "head", "neck"))
    rag = np.zeros(len(points), bool)
    for i in np.nonzero(band)[0]:
        hit = tree.ray_cast(Vector(points[i] - out[i] * 2e-4), Vector(-out[i]), THIN)
        rag[i] = hit[0] is not None

    free = spread(near, ~rag, rag)
    # Thin specks inside the cloth (a crease, an edge of a badge) are not rags.
    torn = [p for p in pieces(near, rag) if free[p].max() > 0.035 and len(p) > 60]
    rag[:] = False
    chains = []
    owner = np.full(len(points), -1)
    for number, piece in enumerate(torn):
        rag[piece] = True
        owner[piece] = number
    into = spread(near, rag, band)
    free = np.where(rag, free, -into)
    for number, piece in enumerate(torn):
        tips = piece[free[piece] > 0.015]
        wide = points[tips].max(0) - points[tips].min(0)
        count = max(1, round(float(np.linalg.norm(wide[[0, 2]])) * (1.5 if wide[[0, 2]].min() > 0.12 else 1.0) / SPAN))
        middles, own = parted(points[tips], count)
        for k in range(count):
            strip = tips[own == k]
            if len(strip) < 12:
                continue
            end = points[strip[free[strip] >= np.quantile(free[strip], 0.8)]].mean(0)
            root = np.nonzero((free < -0.4 * ABOVE) & (free > -ABOVE) & band)[0]
            root = root[np.linalg.norm(points[root][:, [0, 2]] - middles[k][[0, 2]], axis=1) < SPAN]
            root = root[(points[root][:, 1] > end[1] + 0.05) & (points[root][:, 1] < end[1] + 0.26)]
            if len(root) < 4:
                continue
            start = points[root].mean(0)
            bone = collections.Counter(held_by[root][np.isin(held_by[root], HELD_BY)]).most_common(1)
            if not bone:
                continue
            chains.append({"piece": number, "start": start, "end": end, "middle": middles[k], "bone": bone[0][0],
                           "kind": "cuff" if "arm" in bone[0][0] and end[1] < 1.2 else "mantle"})

    # The bones.
    parents = {c: k for k, node in enumerate(j["nodes"]) for c in node.get("children", [])}

    def world(k):
        m = matrix(j["nodes"][k])
        return world(parents[k]) @ m if k in parents else m

    inverse = glb.get(j["skins"][0]["inverseBindMatrices"])
    for k, joint in enumerate(joints):
        assert np.abs(inverse[k].reshape(4, 4).T @ world(joint) - np.eye(4)).max() < 2e-3, names[k]
    added, numbers = [], collections.Counter()
    for c in sorted(chains, key=lambda c: (c["kind"], c["start"][0])):
        c["name"] = "%s_%d" % (c["kind"], numbers[c["kind"]])
        numbers[c["kind"]] += 1
        along = c["end"] - c["start"]
        c["long"] = float(np.linalg.norm(along))
        y = along / c["long"]
        x = np.cross(y, (0, 0, 1.0))
        x /= np.linalg.norm(x)
        m = np.eye(4)
        m[:3, :3] = np.stack([x, y, np.cross(x, y)], axis=1)
        m[:3, 3] = c["start"]
        holder = joints[names.index(c["bone"])]
        local = np.linalg.inv(world(holder)) @ m
        c["first"] = len(joints) + len(added)
        upper, lower = len(j["nodes"]), len(j["nodes"]) + 1
        j["nodes"] += [{"name": c["name"] + "_0", "rotation": quaternion(local), "translation": local[:3, 3].tolist(), "children": [lower]},
                       {"name": c["name"] + "_1", "translation": [0.0, c["long"] / 2, 0.0]}]
        j["nodes"][holder].setdefault("children", []).append(upper)
        below = m.copy()
        below[:3, 3] = c["start"] + along / 2
        added += [(upper, m), (lower, below)]
        print("[rags] %-9s on %-12s %.2f m, from %s to %s" % (c["name"], c["bone"], c["long"], c["start"].round(2), c["end"].round(2)))
    j["skins"][0]["joints"] = joints + [k for k, _ in added]
    glb.put(j["skins"][0]["inverseBindMatrices"], np.concatenate([inverse] + [np.linalg.inv(m).T.reshape(1, 16) for _, m in added]))

    # The weights: the nearer the tip the less its old bones have of it, shared by the two nearest chains.
    share = np.zeros((len(points), len(names) + len(added)))
    share[:, :len(names)] = held
    share /= share.sum(1, keepdims=True)
    moved = np.nonzero(band & (free > -ABOVE) & (points[:, 1] < WHERE[1]))[0]
    for i in moved:
        mine = [c for c in chains if owner[i] < 0 or c["piece"] == owner[i]]
        if not mine:
            continue
        gaps = []
        for c in mine:
            k = float(np.clip((points[i] - c["start"]) @ (c["end"] - c["start"]) / c["long"] ** 2, 0.0, 1.0))
            gaps.append((float(np.linalg.norm(points[i] - c["start"] - k * (c["end"] - c["start"]))), k, c))
        gaps.sort(key=lambda g: g[0])
        if gaps[0][0] > 1.6 * SPAN:
            continue
        much = float(soft(-ABOVE, LOOSE, free[i])) * float(1 - soft(SPAN, 1.6 * SPAN, gaps[0][0]))
        if much <= 0.004:
            continue
        pull = np.array([1.0 / (g[0] + 0.012) ** 3 for g in gaps[:2]])
        pull /= pull.sum()
        share[i] *= 1 - much
        for g, p in zip(gaps, pull):
            low = float(soft(0.3, 0.75, g[1]))
            share[i, g[2]["first"]] += much * p * (1 - low)
            share[i, g[2]["first"] + 1] += much * p * low
    # Neighbours even each other out, or a crease shows where two chains meet. Only in what the rags move.
    band_moved = np.nonzero(share[:, len(names):].sum(1) > 0)[0]
    for _ in range(3):
        share[band_moved] = [0.5 * share[i] + 0.5 * np.mean([share[k] for k, _ in near[i]], axis=0) for i in band_moved]
    changed = np.isin(same, band_moved)
    four = np.argsort(-share[same[changed]], axis=1)[:, :4]
    much = np.take_along_axis(share[same[changed]], four, axis=1)
    much /= much.sum(1, keepdims=True)
    if whole > 1:
        much = np.round(much * whole)
        much[:, 0] += whole - much.sum(1)
    four[much == 0] = 0
    bones[changed], weights[changed] = four, much
    glb.put(at["JOINTS_0"], bones)
    glb.put(at["WEIGHTS_0"], weights)
    glb.save(opts["--out"])
    print("[rags] %d chains, %d of %d vertices moved -> %s" % (len(chains), changed.sum(), len(place), opts["--out"]))


if __name__ == "__main__":
    main()
