"""Rebuilds single animations of the hero inside an existing player.glb, leaving everything else in the file as it
is: no base mesh bundle needed (hero.py builds the whole model from it), as the skeleton and the stance come from
hero.py's own numbers. The mesh or the skeleton changed: build the whole model with hero.py instead.

    Blender -b --factory-startup -P tools/blender/hero_clips.py -- --only dash [--glb mods/core/models/player.glb]
        [--out <other.glb>] [--check] [--drop <clips the hero no longer has>]

--check writes nothing: it tells how far the clips in the file are from what hero_anim.py makes now.
"""

import json
import os
import struct
import sys
import tempfile
import types

import bpy
from mathutils import Quaternion, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hero  # noqa: E402
import hero_anim  # noqa: E402

FLOAT = 5126
WIDTH = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}


def build_rig():
    """The hero's skeleton in his fighting stance, with the polearm's bone; the hair, the rags and the body itself,
    which no clip moves, are left out."""
    mesh = bpy.data.meshes.new("stub")
    mesh.from_pydata([(0, 0, 1), (0.1, 0, 1), (0, 0, 1.1)], [], [(0, 1, 2)])
    stub = bpy.data.objects.new("stub", mesh)
    bpy.context.scene.collection.objects.link(stub)
    rig = hero.skeleton(stub)
    hero.pose(rig)
    hero.grip_shaft(rig)
    head, tail = hero_anim._polearm_bone(rig, hero)
    view_layer = bpy.context.view_layer
    for o in view_layer.objects:
        o.select_set(o == rig)
    view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    b = rig.data.edit_bones.new("polearm")
    b.head, b.tail = head, tail
    b.parent = rig.data.edit_bones["hand.L"]
    bpy.ops.object.mode_set(mode="OBJECT")
    stub.vertex_groups.clear()
    stub.vertex_groups.new(name="hips").add([0, 1, 2], 1.0, "REPLACE")
    return rig, stub


def read(path):
    data = open(path, "rb").read()
    size = struct.unpack("<I", data[12:16])[0]
    return json.loads(data[20:20 + size]), data[28 + size:]


def write(path, doc, blob):
    text = json.dumps(doc, separators=(",", ":"), ensure_ascii=False).encode()
    text += b" " * (-len(text) % 4)
    blob += b"\0" * (-len(blob) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)))
        f.write(struct.pack("<I4s", len(text), b"JSON") + text)
        f.write(struct.pack("<I4s", len(blob), b"BIN\0") + blob)


def values(doc, blob, index):
    """An accessor's rows (floats, tightly packed: all that the exporter writes for animations)."""
    acc = doc["accessors"][index]
    view = doc["bufferViews"][acc["bufferView"]]
    assert acc["componentType"] == FLOAT and "byteStride" not in view
    width = WIDTH[acc["type"]]
    at = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    flat = struct.unpack_from("<%df" % (acc["count"] * width), blob, at)
    return [flat[i:i + width] for i in range(0, len(flat), width)]


def channels(doc, blob, clip):
    """{(bone, path): (times, values, interpolation)} of a clip."""
    anim = next(a for a in doc["animations"] if a["name"] == clip)
    out = {}
    for ch in anim["channels"]:
        s = anim["samplers"][ch["sampler"]]
        key = (doc["nodes"][ch["target"]["node"]]["name"], ch["target"]["path"])
        out[key] = (values(doc, blob, s["input"]), values(doc, blob, s["output"]), s.get("interpolation", "LINEAR"))
    return out


def sample(track, t):
    times, rows, _ = track
    if t <= times[0][0]:
        return Vector(rows[0])
    for i in range(len(times) - 1):
        if t <= times[i + 1][0]:
            u = (t - times[i][0]) / (times[i + 1][0] - times[i][0])
            if len(rows[0]) == 4:
                a, b = (Quaternion((r[3], r[0], r[1], r[2])) for r in (rows[i], rows[i + 1]))
                q = a.slerp(b, u)
                return Vector((q.x, q.y, q.z, q.w))
            return Vector(rows[i]).lerp(Vector(rows[i + 1]), u)
    return Vector(rows[-1])


def difference(old, new):
    """The largest differences between two versions of a clip: (metres, degrees, where)."""
    far, turned, where = 0.0, 0.0, ""
    end = max(t[0][-1][0] for t in new.values())
    for key in sorted(set(old) & set(new)):
        for i in range(int(end * 60) + 1):
            a, b = sample(old[key], i / 60.0), sample(new[key], i / 60.0)
            if key[1] == "translation":
                far = max(far, (a - b).length)
            elif key[1] == "rotation":
                angle = Quaternion(a).rotation_difference(Quaternion(b)).angle
                angle = min(angle, 2.0 * 3.14159265 - angle) * 57.29578
                if angle > turned:
                    turned, where = angle, key[0]
    return far, turned, where


def replace(doc, blob, clip, tracks):
    """Puts new tracks in place of a clip's; returns the blob without the data only the old ones used."""
    nodes = {n["name"]: i for i, n in enumerate(doc["nodes"]) if "name" in n}
    anim = next((a for a in doc["animations"] if a["name"] == clip), None)
    if anim is None:
        anim = {"name": clip}
        doc["animations"].append(anim)
    anim["channels"], anim["samplers"] = [], []
    inputs = {}

    def add(rows, kind):
        nonlocal blob
        blob += b"\0" * (-len(blob) % 4)
        doc["bufferViews"].append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(rows) * WIDTH[kind] * 4})
        blob += struct.pack("<%df" % (len(rows) * WIDTH[kind]), *(x for r in rows for x in r))
        acc = {"bufferView": len(doc["bufferViews"]) - 1, "componentType": FLOAT, "count": len(rows), "type": kind}
        if kind == "SCALAR":
            acc["min"], acc["max"] = [rows[0][0]], [rows[-1][0]]
        doc["accessors"].append(acc)
        return len(doc["accessors"]) - 1

    for (bone, path), (times, rows, way) in tracks.items():
        key = tuple(t[0] for t in times)
        if key not in inputs:
            inputs[key] = add(times, "SCALAR")
        anim["channels"].append({"sampler": len(anim["samplers"]), "target": {"node": nodes[bone], "path": path}})
        anim["samplers"].append({"input": inputs[key], "interpolation": way,
                                 "output": add(rows, "VEC4" if path == "rotation" else "VEC3")})
    return _compact(doc, blob)


def drop(doc, blob, clip):
    """Takes a clip out of the file; returns the blob without its data."""
    doc["animations"] = [a for a in doc["animations"] if a["name"] != clip]
    return _compact(doc, blob)


def _compact(doc, blob):
    """Drops the accessors and buffer views nothing refers to any more."""
    refs = []  # (container, key) of every place that names an accessor
    for mesh in doc.get("meshes", []):
        for prim in mesh["primitives"]:
            refs += [(prim["attributes"], k) for k in prim["attributes"]]
            refs += [(prim, "indices")] if "indices" in prim else []
            refs += [(t, k) for t in prim.get("targets", []) for k in t]
    refs += [(s, "inverseBindMatrices") for s in doc.get("skins", []) if "inverseBindMatrices" in s]
    refs += [(s, k) for a in doc["animations"] for s in a["samplers"] for k in ("input", "output")]
    used = sorted({c[k] for c, k in refs})
    moved = {old: new for new, old in enumerate(used)}
    for c, k in refs:
        c[k] = moved[c[k]]
    doc["accessors"] = [doc["accessors"][i] for i in used]
    images = [i for i in doc.get("images", []) if "bufferView" in i]
    holders = doc["accessors"] + images
    assert all("sparse" not in a for a in doc["accessors"])
    used = sorted({h["bufferView"] for h in holders})
    moved = {old: new for new, old in enumerate(used)}
    views, out = [], b""
    for i in used:
        view = dict(doc["bufferViews"][i])
        at = view.get("byteOffset", 0)
        out += b"\0" * (-len(out) % 4)
        view["byteOffset"] = len(out)
        out += blob[at:at + view["byteLength"]]
        views.append(view)
    for h in holders:
        h["bufferView"] = moved[h["bufferView"]]
    doc["bufferViews"] = views
    doc["buffers"][0]["byteLength"] = len(out)
    return out


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    only = argv[argv.index("--only") + 1].split(",")
    glb = argv[argv.index("--glb") + 1] if "--glb" in argv else "mods/core/models/player.glb"
    out = argv[argv.index("--out") + 1] if "--out" in argv else glb
    gone = argv[argv.index("--drop") + 1].split(",") if "--drop" in argv else []
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rig, stub = build_rig()
    hero_anim.author(rig, types.SimpleNamespace(**vars(hero)), only)
    for o in bpy.context.scene.objects:
        o.select_set(o in (rig, stub))
    made = os.path.join(tempfile.mkdtemp(), "clips.glb")
    bpy.ops.export_scene.gltf(filepath=made, export_format="GLB", use_selection=True, export_apply=False,
                              export_skins=True, export_animations=True, export_animation_mode="NLA_TRACKS")
    new_doc, new_blob = read(made)
    doc, blob = read(glb)
    for clip in only:
        tracks = channels(new_doc, new_blob, clip)
        if any(a["name"] == clip for a in doc["animations"]):
            print("[clips] %s: differs from the file by up to %.4f m, %.2f degrees (%s)" % (
                (clip,) + difference(channels(doc, blob, clip), tracks)))
        blob = replace(doc, blob, clip, tracks)
    for clip in gone:
        blob = drop(doc, blob, clip)
    if "--check" not in argv:
        write(out, doc, blob)
        print("[clips] %s -> %s" % (", ".join(only), out))


if __name__ == "__main__":
    main()
