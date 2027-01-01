"""Takes the sharp edges off finished models (.glb): a narrow bevel along every hard edge, and normals that stay flat on
broad faces and turn softly over the bevels and from facet to facet.

Call it through tools/soften.sh, which first keeps what the models are solid as:

    tools/soften.sh mods/core/level/planet1 [more folders or files] [--normals-only] [--again]

`--normals-only`: no new edges, for what is far away, stands in thousands or is bevelled by its builder (chests, the
ship). A model that has been through it is marked (asset.extras.soft_edges) and passed over the next time; `--again`
takes it all the same, which bevels what is bevelled.

Not for creatures: their UVs are the numbers of their vertices in a baked animation (vat.py). They, and what has a
skeleton or pictures of its own, are passed over.

Only the corners of a shape are cut, by some centimetres, and nothing grows. Everything of the file but the triangles of
the hard materials is kept to the byte: nodes, materials, other surfaces.
"""

import json
import math
import os
import re
import struct
import sys

import bmesh
import numpy as np
from mathutils.bvhtree import BVHTree

MARK = 1
# What is soft already, is a light, or is a leaf, a blade or cloth: one material a pattern, without Blender's ".001".
LEFT = re.compile(r"^(tree_.*|bf_fieldstone|bf_boulder|bf_stalk|reed|leaf|vein|scatter|down|snow|weeds|.*glow.*|.*eye.*|.*lamp.*"
                  r"|nc_(window|puddle|smoke)|th_(void|slit|line|ember)|neon|glint|flame.*|glass|ship_window|hatch_glow)$")
# Twigs and the like: too many and too thin for a bevel, only their light is turned.
THIN = re.compile(r"^(twig|scatter|gill|fungus|cap|sac|root|yolk|shell|crack|th_far)$")

WIDEST = 0.24  # m, how much of a face the bevel takes at most
SHARE = 0.12  # ... and of the thinnest side of the part
THINNEST = 0.14  # m, a part thinner than this has no bevel
SHARP = math.cos(math.radians(34.0))  # an edge that turns more than this is bevelled
TURNS = math.cos(math.radians(62.0))  # across an edge that turns less than this the light is soft
BROAD = math.cos(math.radians(34.0))  # ... where both its faces are broad: over more, light would smear in wedges
PLACE = 1e4  # vertices this close (1 / m) are one

COUNTS = {"parts": 0, "in places": 0, "given up": 0}

KINDS = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDTHS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def read(path):
    with open(path, "rb") as fh:
        raw = fh.read()
    size = struct.unpack("<I", raw[12:16])[0]
    return json.loads(raw[20:20 + size]), raw[28 + size:]


def write(path, doc, chunk):
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    chunk += b"\0" * (-len(chunk) % 4)
    with open(path, "wb") as fh:
        fh.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(chunk)))
        fh.write(struct.pack("<I4s", len(text), b"JSON") + text + struct.pack("<I4s", len(chunk), b"BIN\0") + chunk)


def values(doc, chunk, index):
    a = doc["accessors"][index]
    view = doc["bufferViews"][a["bufferView"]]
    kind, width = KINDS[a["componentType"]], WIDTHS[a["type"]]
    assert view.get("byteStride", width * kind().nbytes) == width * kind().nbytes
    return np.frombuffer(chunk, kind, a["count"] * width, view.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, width)


def parts_of(faces, count):
    """The number of the part every face belongs to: faces that share corners are one part."""
    root = np.arange(count)
    while True:
        low = root[faces].min(axis=1)
        new = root.copy()
        for k in range(faces.shape[1]):
            np.minimum.at(new, faces[:, k], low)
        new = new[new]
        if (new == root).all():
            return root[faces[:, 0]]
        root = new


def _meet(edge):
    """The cosine between the two faces of an edge; None: not an edge between two."""
    if len(edge.link_faces) != 2 or not edge.is_contiguous:
        return None
    a, b = edge.link_faces
    return a.normal.dot(b.normal)


def _made(points, faces, corners):
    """The part as a BMesh and the layers of its corners."""
    bm = bmesh.new()
    verts = [bm.verts.new(p) for p in points]
    carried = [bm.loops.layers.float_color.new("c%d" % k) for k in range((corners.shape[2] + 3) // 4)]
    for face, own in zip(faces, corners):
        if len(set(face)) < 3:
            continue
        try:
            made = bm.faces.new([verts[i] for i in face])
        except ValueError:  # the same triangle twice: a sheet seen from both sides
            continue
        for loop, row in zip(made.loops, own):
            for k, layer in enumerate(carried):
                part = list(row[4 * k:4 * k + 4])
                loop[layer] = part + [0.0] * (4 - len(part))
    bm.normal_update()
    return bm, carried


def _wrong(old, new, cut):
    """Where the bevel did more than take a corner off: places of the one far from the other, and faces that turned over."""
    out = []
    for one, other in ((old, new), (new, old)):
        for face in one.bm.faces:
            for at in [face.calc_center_median()] + [v.co for v in face.verts]:
                near, _, _, far = other.tree.find_nearest(at)
                if near is None or far > 2.5 * cut:
                    out.append(at.copy())
    for face in new.bm.faces:
        if face.calc_area() > 0.25 * cut * cut:
            middle = face.calc_center_median()
            _, normal, _, _ = old.tree.find_nearest(middle)
            if normal.dot(face.normal) < -0.1:
                out += [middle] + [v.co.copy() for v in face.verts]
    # Taking corners off makes no hollows: a new one is a fold.
    hollows = np.array([[v.co[:] for v in edge.verts] for edge in old.bm.edges if _hollow(edge)]).reshape(-1, 2, 3)
    for edge in new.bm.edges:
        if _hollow(edge) and edge.calc_length() > 0.5 * cut:
            middle = (edge.verts[0].co + edge.verts[1].co) * 0.5
            if _nearest(hollows, middle) > 1.5 * cut:
                out += [middle] + [v.co.copy() for v in edge.verts]
    return out


def _nearest(lines, at):
    """How far a place is from the nearest of many edges (rows of two ends)."""
    if not len(lines):
        return math.inf
    way, off = lines[:, 1] - lines[:, 0], np.array(at[:]) - lines[:, 0]
    along = np.clip((off * way).sum(axis=1) / np.maximum((way * way).sum(axis=1), 1e-12), 0.0, 1.0)
    return float(np.linalg.norm(off - way * along[:, None], axis=1).min())


def _hollow(edge):
    turn = _meet(edge)
    return turn is not None and turn < 0.97 and not edge.is_convex


def _join_flat(bm, carried):
    """Takes out the edges inside flat faces, where the colours run on over them: a bevel folds at every needless edge."""
    flat = []
    for edge in bm.edges:
        turn = _meet(edge)
        if turn is None or turn < 0.99999:
            continue
        a, b = edge.link_loops
        ends = ((a, b.link_loop_next), (a.link_loop_next, b))
        if all(max(abs(p - q) for p, q in zip(one[layer], other[layer])) < 0.004 for one, other in ends for layer in carried):
            flat.append(edge)
    if flat:
        bmesh.ops.dissolve_edges(bm, edges=flat, use_verts=False, use_face_split=False)
        bm.normal_update()


def _reach(edge, at):
    """How far a place is from an edge."""
    a, b = (v.co for v in edge.verts)
    way = b - a
    return (a + way * min(max((at - a).dot(way) / max(way.length_squared, 1e-12), 0.0), 1.0) - at).length


class _Solid:
    def __init__(self, bm):
        self.bm, self.tree = bm, BVHTree.FromBMesh(bm)


def soften_part(points, faces, corners, bevel):
    """One part. `corners`: a row of numbers (colour, UV) for each corner of each face. Returns places, normals and rows,
    three to a triangle."""
    bm, carried = _made(points, faces, corners)
    size = points.max(axis=0) - points.min(axis=0)
    narrow = 0.0 if bevel else min(WIDEST, SHARE * float(size.min()))  # how wide its bevels are, or its builder's
    if bevel and size.min() >= THINNEST:
        old = _Solid(bm)
        cut, left = min(WIDEST, SHARE * float(size.min())), []  # `left`: places whose edges stay as they are
        for again in range(8):
            new, layers = _made(points, faces, corners)
            _join_flat(new, layers)
            sharp = []
            for edge in new.edges:
                turn = _meet(edge)
                if (turn is not None and turn < SHARP and edge.is_convex and edge.calc_length() > 2.5 * cut
                        and not any(_reach(edge, at) < 2.0 * cut for at in left)):
                    sharp.append(edge)
            if not sharp:
                new.free()
                COUNTS["given up"] += bool(left)
                break
            bmesh.ops.bevel(new, geom=sharp, offset=cut, offset_type="OFFSET", segments=1, profile=0.5, affect="EDGES",
                            clamp_overlap=True, loop_slide=True)
            bmesh.ops.dissolve_degenerate(new, dist=1e-4, edges=new.edges[:])
            new.normal_update()
            wrong = _wrong(old, _Solid(new), cut)
            if not wrong:
                bm.free()
                bm, carried, narrow = new, layers, cut
                COUNTS["in places"] += bool(left)
                break
            new.free()
            if again == 0:
                cut *= 0.5  # a narrower one may fit everywhere
            else:
                left += wrong
        else:
            COUNTS["given up"] += 1
        COUNTS["parts"] += 1
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    bm.normal_update()
    bm.faces.index_update()
    bm.faces.ensure_lookup_table()
    # Triangles that lie in one plane count as the one broad face they are.
    plane = list(range(len(bm.faces)))

    def find(i):
        while plane[i] != i:
            plane[i] = plane[plane[i]]
            i = plane[i]
        return i

    for edge in bm.edges:
        turn = _meet(edge)
        if turn is not None and turn > 0.9995:
            a, b = edge.link_faces
            plane[find(a.index)] = find(b.index)
    area = {}
    for face in bm.faces:
        area[find(face.index)] = area.get(find(face.index), 0.0) + face.calc_area()

    def broad(edge):
        """Whether both faces of an edge go further from it than a bevel does."""
        return all(area[find(face.index)] > 1.7 * narrow * edge.calc_length() for face in edge.link_faces)

    wide = [area[find(face.index)] > 1.7 * narrow * max(edge.calc_length() for edge in face.edges) for face in bm.faces]

    out_p, out_n, out_c = [], [], []
    for face in bm.faces:
        if face.calc_area() < 1e-8:
            continue
        for loop in face.loops:
            # Every face round this corner that is reached over soft edges has its say, the broad ones far more.
            vert, seen, turned = loop.vert, {face}, face.normal * 0.0
            wait, told = [face], set()
            while wait:
                one = wait.pop()
                flat = find(one.index)
                if flat not in told:
                    told.add(flat)
                    turned = turned + one.normal * area[flat] ** 2
                for edge in one.edges:
                    if vert in edge.verts:
                        turn = _meet(edge)
                        if turn is not None and turn > (BROAD if broad(edge) else TURNS):
                            for other in edge.link_faces:
                                # Where a bevel runs out, two broad faces meet round it: they keep their own light.
                                least = BROAD if wide[face.index] and wide[other.index] else TURNS
                                if other not in seen and other.normal.dot(face.normal) > least:
                                    seen.add(other)
                                    wait.append(other)
            if turned.length < 1e-12 or turned.normalized().dot(face.normal) < 0.2:
                turned = face.normal
            out_p.append(vert.co[:])
            out_n.append(turned.normalized()[:])
            out_c.append([x for layer in carried for x in loop[layer]][:corners.shape[2]])
    bm.free()
    return out_p, out_n, out_c


def soften_surface(doc, chunk, prim, bevel):
    """The new arrays of a surface: {attribute: values}, index."""
    names = [n for n in prim["attributes"] if n not in ("POSITION", "NORMAL")]
    got = {n: values(doc, chunk, prim["attributes"][n]) for n in names}
    points = values(doc, chunk, prim["attributes"]["POSITION"])
    index = values(doc, chunk, prim["indices"])[:, 0].astype(np.int64).reshape(-1, 3)
    extra = [got[n] / (np.iinfo(got[n].dtype).max if got[n].dtype != np.float32 else 1.0) for n in names]
    extra = np.concatenate(extra + [np.zeros((len(points), 0))], axis=1)
    _, first, same = np.unique(np.round(points * PLACE).astype(np.int64), axis=0, return_index=True, return_inverse=True)
    same = same.ravel()
    faces = same[index]
    part = parts_of(faces, len(first))
    p, n, c = [], [], []
    for which in np.unique(part):
        mine = np.nonzero(part == which)[0]
        used, local = np.unique(faces[mine], return_inverse=True)
        a, b, d = soften_part(points[first[used]], local.reshape(-1, 3).tolist(), extra[index[mine]], bevel)
        p += a
        n += b
        c += d
    flat = np.concatenate([np.array(p, np.float32), np.array(n, np.float32), np.array(c, np.float32).reshape(len(p), -1)], axis=1)
    _, first, same = np.unique(np.round(flat * 1e5).astype(np.int64), axis=0, return_index=True, return_inverse=True)
    flat, out, at = flat[first], {"POSITION": None, "NORMAL": None}, 6
    out["POSITION"], out["NORMAL"] = flat[:, :3], flat[:, 3:6]
    for name in names:
        kind, width = got[name].dtype, got[name].shape[1]
        own = flat[:, at:at + width]
        out[name] = own if kind == np.float32 else np.round(np.clip(own, 0.0, 1.0) * np.iinfo(kind).max).astype(kind)
        at += width
    return out, same.ravel()


def soften(path, normals_only=False, again=False):
    """Returns (triangles before, after), or None: the file was left alone."""
    doc, chunk = read(path)
    mark = doc["asset"].setdefault("extras", {})
    if mark.get("soft_edges") and not again:
        return None
    if doc.get("skins") or doc.get("images") or os.path.exists(path[:-4] + ".vat"):
        return None
    fresh, before, after = {}, 0, 0  # number of an accessor -> its new values
    for mesh in doc.get("meshes", []):
        for prim in mesh["primitives"]:
            count = doc["accessors"][prim["indices"]]["count"] // 3
            before += count
            name = re.sub(r"\.\d+$", "", doc["materials"][prim["material"]]["name"]) if "material" in prim else ""
            if LEFT.match(name) or prim.get("targets") or prim.get("mode", 4) != 4:
                after += count
                continue
            out, index = soften_surface(doc, chunk, prim, not (normals_only or THIN.match(name)))
            after += len(index) // 3
            for key, got in out.items():
                fresh[prim["attributes"][key]] = got
            fresh[prim["indices"]] = index.astype(np.uint32 if len(out["POSITION"]) > 65535 else np.uint16)[:, None]
    if not fresh:
        return None
    # The file again from its accessors, one view for each.
    views, data = [], b""
    for i, a in enumerate(doc["accessors"]):
        got = fresh.get(i)
        view = dict(doc["bufferViews"][a["bufferView"]])
        if got is None:
            got = values(doc, chunk, i)
        else:
            a["count"] = len(got)
            a["componentType"] = {v: k for k, v in KINDS.items()}[got.dtype.type]
            if "min" in a:
                a["min"], a["max"] = got.min(axis=0).tolist(), got.max(axis=0).tolist()
        a.pop("byteOffset", None)
        a["bufferView"] = len(views)
        view.update(byteOffset=len(data), byteLength=got.nbytes)
        view.pop("byteStride", None)
        views.append(view)
        data += got.tobytes() + b"\0" * (-got.nbytes % 4)
    doc["bufferViews"] = views
    doc["buffers"] = [{"byteLength": len(data)}]
    mark["soft_edges"] = MARK
    write(path, doc, data)
    return before, after


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    files = []
    for arg in args:
        if os.path.isdir(arg):
            files += sorted(os.path.join(arg, f) for f in os.listdir(arg) if f.endswith(".glb"))
        elif not arg.startswith("--"):
            files.append(arg)
    total = [0, 0]
    for path in files:
        got = soften(path, "--normals-only" in args, "--again" in args)
        if got:
            total = [total[0] + got[0], total[1] + got[1]]
        print("[soft] %-60s %s" % (path, "%d -> %d" % got if got else "left alone"))
    print("[soft] %d models, %d -> %d triangles; bevels: %s" % (len(files), *total, COUNTS))


if __name__ == "__main__":
    main()
