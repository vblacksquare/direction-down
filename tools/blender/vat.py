"""Bakes a rigged model into the animation texture the game plays on MultiMesh instances: a vertex animation texture
(VAT, bake_vat) or a texture of bones (bake_bones: a big model of one or two bones a vertex).
The format is described in tools/blender/ANIMATION.md; the reader is src/shared/enemy_anim.gd with
src/client/vat.gdshaderinc.

A model is animated by tools/blender/<model>_anim.py, which defines `animate(obj, out_dir)`;
build_models.py calls it with the assembled static mesh instead of exporting the model itself.
animate() rigs the mesh (any deform-only setup: an armature, shape keys, moving vertices in Python) and
calls bake_vat, which writes <model>.glb, <model>.vat and <model>.anim.json.
"""

import gzip
import json
import math
import os
from dataclasses import dataclass
from typing import Callable

import bpy
import numpy as np
from mathutils import Matrix

FPS = 30.0
## Ids in one texture row; a model with more vertices wraps to the next rows of the same frame.
IDS_PER_ROW = 2048
## Frame numbers reach the shader as half floats, which hold integers exactly up to this.
MAX_FRAMES = 2048
## The same for bones: the game's renderer passes the frame numbers as 32 bit floats, and only its OpenGL fallback as
## halves, where a frame past 2048 may show its neighbour, and one past 4096 one two off: the end of the last clip.
MAX_BONE_FRAMES = 4352
## Low bits (of 23) rounded off the floats of a texture of bones, so that its file compresses: 9 leave a part in 30 000,
## under 2 mm at 20 m from the origin.
BONE_DROP_BITS = 9
UV_LAYER = "VatId"
## The game plays a stand-in for any other missing clip (src/shared/anim_states.gd, ANIMATION.md).
REQUIRED_CLIPS = ("idle",)


@dataclass
class Clip:
    """pose(t) poses the model for t seconds into the clip. It must set the whole pose, whatever was posed
    before. For a looping clip pose(seconds) must equal pose(0) (that last pose is not baked).
    speed: for a walk cycle, the ground speed in m/s (model units) at which the feet don't slide; the game
    plays the clip faster or slower to match the enemy's real speed. 0 plays it as is.
    fps: frames baked per second, 0 for the model's (bake_vat). The shader blends neighbouring frames, so slow
    motion needs fewer: a big model's texture stays small."""

    name: str
    seconds: float
    pose: Callable[[float], None]
    loop: bool = True
    speed: float = 0.0
    fps: float = 0.0


@dataclass
class Socket:
    """A named point of the model at a moment of a clip (where a thrown rock leaves the hands).
    point() returns it in the mesh's local Blender space; it is called right after clip.pose(time)."""

    name: str
    clip: str
    time: float
    point: Callable[[], object]


# ---------------------------------------------------------------- rigging helpers


def islands(mesh):
    """Connected parts of a mesh as lists of vertex indices: the rocks of a golem, the segments of a leg."""
    parent = list(range(len(mesh.vertices)))

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    for e in mesh.edges:
        a, b = find(e.vertices[0]), find(e.vertices[1])
        if a != b:
            parent[a] = b
    groups = {}
    for i in range(len(mesh.vertices)):
        groups.setdefault(find(i), []).append(i)
    return list(groups.values())


def rig(obj, weights):
    """Gives obj an armature of unparented bones and returns it. weights[vertex index] is a bone name or
    {bone name: weight}. Pose the bones with set_bone."""
    weights = [{w: 1.0} if isinstance(w, str) else w for w in weights]
    names = sorted({n for w in weights for n in w})
    data = bpy.data.armatures.new(obj.name + "_bones")
    armature = bpy.data.objects.new(obj.name + "_armature", data)
    bpy.context.scene.collection.objects.link(armature)
    for o in bpy.context.scene.objects:
        o.select_set(o == armature)
    bpy.context.view_layer.objects.active = armature
    bpy.ops.object.mode_set(mode="EDIT")
    for name in names:
        bone = data.edit_bones.new(name)
        bone.head = (0.0, 0.0, 0.0)
        bone.tail = (0.0, 0.1, 0.0)
    bpy.ops.object.mode_set(mode="OBJECT")
    for name in names:
        group = obj.vertex_groups.new(name=name)
        for i, w in enumerate(weights):
            if name in w:
                group.add([i], w[name], "REPLACE")
    obj.modifiers.new("armature", "ARMATURE").object = armature
    return armature


def set_bone(armature, name, deform):
    """Poses a bone of rig(): `deform` is the 4x4 Matrix, in the mesh's space, that takes its vertices from
    the rest pose to the posed one (translation, rotation, uniform scale; shear is lost)."""
    rest = armature.data.bones[name].matrix_local
    armature.pose.bones[name].matrix_basis = rest.inverted() @ deform @ rest


# ---------------------------------------------------------------- baking


def bake_vat(obj, clips, out_dir, name=None, sockets=(), fps=FPS, drop_bits=(0, 0)):
    """Writes <name>.glb (the rest pose with a vertex id in UV.x), <name>.vat (gzipped RGBA half floats:
    position and normals of every id at every frame) and <name>.anim.json into out_dir.
    obj is the mesh object in its rest pose, at the origin; its modifiers must only deform it.
    drop_bits: (positions, normals) low mantissa bits rounded away from the half floats, out of 10: the file
    of a big model compresses far better. 2 bits are 1.6 cm at 4-8 m from the origin, half that at 2-4 m."""
    name = name or obj.name
    missing = [c for c in REQUIRED_CLIPS if c not in [clip.name for clip in clips]]
    if missing:
        raise ValueError("%s: missing clips %s" % (name, ", ".join(missing)))
    if obj.matrix_world != Matrix.Identity(4):
        raise ValueError("%s: apply the object's transform before baking" % name)
    vert_count, loop_count, id_vert, rep_loop = _number(obj)
    count = len(rep_loop)
    _export_rest(obj, name, out_dir)
    # Top of the rest pose: the game scales the model so this meets the enemy's height.
    rest_top = float(_read(obj.data.vertices, "co", vert_count)[:, 2].max())

    ids_per_row = min(count, IDS_PER_ROW)
    rows = (count + ids_per_row - 1) // ids_per_row
    frames = []  # (clip, time)
    meta_clips = {}
    for clip in clips:
        steps = max(1, round(clip.seconds * (clip.fps or fps)))
        total = steps if clip.loop else steps + 1
        meta_clips[clip.name] = {"start": len(frames), "frames": total, "fps": steps / clip.seconds,
                                 "loop": clip.loop, "speed": clip.speed}
        frames += [(clip, i * clip.seconds / steps) for i in range(total)]
    if len(frames) > MAX_FRAMES or len(frames) * rows > 16384:
        raise ValueError("%s: %d frames of %d rows don't fit a texture" % (name, len(frames), rows))

    data = np.zeros((len(frames), rows * ids_per_row, 2, 4), dtype=np.float16)
    low = np.full(3, np.inf)
    high = np.full(3, -np.inf)
    for f, (clip, t) in enumerate(frames):
        clip.pose(t)
        posed = _evaluated(obj)
        if len(posed.vertices) != vert_count or len(posed.loops) != loop_count:
            raise ValueError("%s: a modifier changes the topology while posing" % name)
        positions = _godot(_read(posed.vertices, "co", vert_count))[id_vert]
        normals = _godot(_read(posed.corner_normals, "vector", loop_count))[rep_loop]
        outline = _godot(_read(posed.vertex_normals, "vector", vert_count))[id_vert]
        data[f, :count, 0, :3] = positions
        data[f, :count, 0, 3] = 1.0
        data[f, :count, 1, :2] = _octahedral(normals)
        data[f, :count, 1, 2:] = _octahedral(outline)
        low = np.minimum(low, positions.min(axis=0))
        high = np.maximum(high, positions.max(axis=0))

    meta_sockets = _sockets(clips, sockets)

    _drop(data[:, :, 0, :3], drop_bits[0])
    _drop(data[:, :, 1, :], drop_bits[1])
    with open(os.path.join(out_dir, name + ".vat"), "wb") as fh:
        fh.write(gzip.compress(data.astype("<f2").tobytes(), 9, mtime=0))
    meta = {
        "version": 1,
        "vertices": count,
        "ids_per_row": ids_per_row,
        "rows_per_frame": rows,
        "frames": len(frames),
        "data": name + ".vat",
        "bounds": {"position": [round(float(v), 4) for v in low], "size": [round(float(v), 4) for v in high - low]},
        "height": round(rest_top, 4),
        "clips": meta_clips,
        "sockets": meta_sockets,
    }
    with open(os.path.join(out_dir, name + ".anim.json"), "w") as fh:
        json.dump(meta, fh, indent="\t")
        fh.write("\n")
    print("[vat] %s: %d ids, %d frames, %.1f MB -> %s" % (
        name, count, len(frames), os.path.getsize(os.path.join(out_dir, name + ".vat")) / 1e6, out_dir))


def _number(obj):
    """Gives every (vertex, normal) of obj an id and writes it into UV.x, the only UV left. Returns the counts of
    vertices and loops, and for every id its vertex and one of its loops."""
    mesh = obj.data
    loop_count, vert_count = len(mesh.loops), len(mesh.vertices)

    # One id per (vertex, normal): hard edges give a vertex several normals. The rest pose decides, before
    # anything is posed; glTF and Godot may split and reorder vertices, but each keeps its id in UV.x.
    loop_vert = np.empty(loop_count, dtype=np.int32)
    mesh.loops.foreach_get("vertex_index", loop_vert)
    rest_normals = _read(mesh.corner_normals, "vector", loop_count)
    keys = np.column_stack((loop_vert, np.round(rest_normals * 1000.0).astype(np.int32)))
    _, rep_loop, loop_id = np.unique(keys, axis=0, return_index=True, return_inverse=True)
    loop_id = loop_id.reshape(-1)

    while mesh.uv_layers:
        mesh.uv_layers.remove(mesh.uv_layers[0])
    uv = mesh.uv_layers.new(name=UV_LAYER)
    uvs = np.zeros((loop_count, 2), dtype=np.float32)
    uvs[:, 0] = loop_id
    uv.data.foreach_set("uv", uvs.ravel())
    return vert_count, loop_count, loop_vert[rep_loop], rep_loop


def _sockets(clips, sockets):
    out = {}
    by_name = {c.name: c for c in clips}
    for s in sockets:
        by_name[s.clip].pose(s.time)
        bpy.context.view_layer.update()
        p = s.point()
        out[s.name] = {"clip": s.clip, "time": s.time,
                       "position": [round(p[0], 4), round(p[2], 4), round(-p[1], 4)]}
    return out


# ---------------------------------------------------------------- bones


class _Armature:
    """What bake_bones asks of a model, read from an armature (rig)."""

    def __init__(self, obj, armature, name):
        if armature.matrix_world != Matrix.Identity(4):
            raise ValueError("%s: apply the transforms before baking" % name)
        self.armature = armature
        self.bones = [b.name for b in armature.data.bones]
        group_bone = {g.index: self.bones.index(g.name) for g in obj.vertex_groups if g.name in self.bones}
        vertices = obj.data.vertices
        self.first = np.zeros(len(vertices), dtype=np.int64)
        self.second = np.zeros(len(vertices), dtype=np.int64)
        self.share = np.zeros(len(vertices))
        self.hangs = np.zeros(len(vertices))
        self.depth = np.zeros(len(vertices))
        loose = []
        for i, v in enumerate(vertices):
            held = sorted(((g.weight, group_bone[g.group]) for g in v.groups
                           if g.group in group_bone and g.weight > 0.0), reverse=True)
            if len(held) > 2:
                raise ValueError("%s: vertex %d follows %d bones, two at most" % (name, i, len(held)))
            if not held:
                loose.append(i)
                continue
            self.first[i] = self.second[i] = held[0][1]
            if len(held) == 2:
                self.second[i] = held[1][1]
                self.share[i] = held[1][0] / (held[0][0] + held[1][0])
        if loose:  # what no bone holds stays where it is: a bone of its own that never moves
            self.bones.append("")
            self.first[loose] = self.second[loose] = len(self.bones) - 1

    def matrices(self):
        """The bones as posed now, rest -> posed, in mesh space: (bones, 4, 4)."""
        bpy.context.view_layer.update()
        posed = self.armature.evaluated_get(bpy.context.evaluated_depsgraph_get()).pose.bones
        rest = self.armature.data.bones
        return np.array([np.array(posed[b].matrix @ rest[b].matrix_local.inverted()) if b else np.eye(4)
                         for b in self.bones])


def bake_bones(obj, armature, clips, out_dir, name=None, sockets=(), fps=FPS, quick=(0.15, 60.0), ink=None):
    """As bake_vat, for a model posed by the bones of `armature` alone (rig), one or two a vertex: the .vat holds the
    rest pose with its bones and weights, and every frame a 3x4 matrix per bone. In place of an armature, a model that
    poses itself may give a skin: `bones` (their names); for every vertex `first`, `second`, `share` (of the second),
    `hangs` (1 for what hangs and so lies on the ground, never below 3 cm or below where it hangs from) and `depth` (how
    far below that it is at rest); and `matrices()`, the bones as posed now, (bones, 3 or 4, 4) in mesh space.
    The data is small, so every clip is
    baked at `fps` whatever its own says (a higher one of a clip's is kept).
    ink: for every vertex, how much of the ink outline it has, 0 to 1 (1 for all by default): little on a face or on what
    is finely cut, which the line would fill with black from afar. What hangs keeps the whole of it.
    quick: (metres, fps): a clip whose blend of two frames strays further than that from the pose half way between
    them is baked again at this higher rate.
    Every baked frame is checked against the mesh as Blender poses it: the greatest distance is printed, and a model
    that anything but its bones moves is refused."""
    name = name or obj.name
    missing = [c for c in REQUIRED_CLIPS if c not in [clip.name for clip in clips]]
    if missing:
        raise ValueError("%s: missing clips %s" % (name, ", ".join(missing)))
    if obj.matrix_world != Matrix.Identity(4):
        raise ValueError("%s: apply the transforms before baking" % name)
    vert_count, loop_count, id_vert, rep_loop = _number(obj)
    count = len(rep_loop)
    _export_rest(obj, name, out_dir)
    mesh = obj.data
    rest_top = float(_read(mesh.vertices, "co", vert_count)[:, 2].max())

    skin = armature if hasattr(armature, "matrices") else _Armature(obj, armature, name)
    nb = len(skin.bones)
    rest = _godot(_read(mesh.vertices, "co", vert_count))[id_vert]
    normals = _godot(_read(mesh.corner_normals, "vector", loop_count))[rep_loop]
    outline = _godot(_read(mesh.vertex_normals, "vector", vert_count))[id_vert]
    a_of, b_of, w_of = skin.first[id_vert], skin.second[id_vert], skin.share[id_vert]
    hangs, depth = skin.hangs[id_vert], skin.depth[id_vert]
    bare = np.zeros(count) if ink is None else 1.0 - np.clip(np.asarray(ink, dtype=float), 0.0, 1.0)[id_vert]
    homogeneous = np.column_stack((rest, np.ones(count)))

    def matrices():
        """The bones as posed now, rest -> posed, in Godot's space: (bones, 3, 4)."""
        m = skin.matrices()
        out = np.zeros((nb, 3, 4))
        swap = np.array(((1.0, 0.0, 0.0), (0.0, 0.0, 1.0), (0.0, -1.0, 0.0)))  # _godot
        out[:, :, :3] = swap @ m[:, :3, :3] @ swap.T
        out[:, :, 3] = m[:, :3, 3] @ swap.T
        return out

    def skinned(m):
        one = np.einsum("nij,nj->ni", m[a_of], homogeneous)
        two = np.einsum("nij,nj->ni", m[b_of], homogeneous)
        out = one + (two - one) * w_of[:, None]
        down = np.minimum(one[:, 1] + depth, 0.03)
        out[:, 1] = np.where(hangs > 0.0, np.maximum(out[:, 1], down), out[:, 1])
        return out

    def truth():
        return _godot(_read(_evaluated(obj).vertices, "co", vert_count))[id_vert]

    def hidden(m):
        return (m[:, 0, :3] ** 2).sum(axis=1) < 1e-8

    def bake(clip, rate):
        """(frames' matrices, worst distance on a frame, worst distance half way between two)."""
        steps = max(1, round(clip.seconds * rate))
        total = steps if clip.loop else steps + 1
        out = np.zeros((total, nb, 3, 4), dtype=np.float32)
        on = 0.0
        for i in range(total):
            clip.pose(i * clip.seconds / steps)
            m = matrices()
            out[i] = m
            _drop_low(out[i], BONE_DROP_BITS)
            on = max(on, float(np.linalg.norm(skinned(out[i].astype(np.float64)) - truth(), axis=1).max()))
        between = 0.0
        for i in range(steps):
            a, b = out[i].astype(np.float64), out[(i + 1) % total].astype(np.float64)
            clip.pose((i + 0.5) * clip.seconds / steps)
            bpy.context.view_layer.update()
            # As the shader blends: a bone that is hidden in one of the two is not blended.
            mixed = (a + b) * 0.5
            gone = hidden(a) | hidden(b)
            mixed[gone] = b[gone]
            seen = ~(gone[a_of] | gone[b_of])
            off = np.linalg.norm(skinned(mixed) - truth(), axis=1)[seen]
            between = max(between, float(off.max()) if len(off) else 0.0)
        return out, on, between

    frames = []
    meta_clips = {}
    worst = [0.0, 0.0]
    start = 0
    for clip in clips:
        rate = max(fps, clip.fps or 0.0)
        data, on, between = bake(clip, rate)
        if between > quick[0] and rate < quick[1]:
            rate = quick[1]
            data, on, between = bake(clip, rate)
        steps = len(data) if clip.loop else len(data) - 1
        meta_clips[clip.name] = {"start": start, "frames": len(data), "fps": steps / clip.seconds, "loop": clip.loop,
                                 "speed": clip.speed}
        print("[bones] %-20s %4d frames at %2.0f: %.1f mm on a frame, %.0f mm between two" % (
            clip.name, len(data), rate, on * 1000.0, between * 1000.0))
        worst = [max(worst[0], on), max(worst[1], between)]
        frames.append(data)
        start += len(data)
    print("[bones] %s: at worst %.1f mm on a baked frame, %.0f mm between two" % (
        name, worst[0] * 1000.0, worst[1] * 1000.0))
    if worst[0] > 0.01:
        raise ValueError("%s: something besides its bones moves it (%.0f mm)" % (name, worst[0] * 1000.0))
    anim = np.concatenate(frames)
    if len(anim) > MAX_BONE_FRAMES or math.ceil(count / max(nb, math.ceil(count / 1024))) + len(anim) > 16384:
        raise ValueError("%s: %d frames don't fit" % (name, len(anim)))

    # The texture: three texels a bone across (or a vertex's three, in the table above the frames).
    ids_per_row = max(nb, math.ceil(count / 1024))
    table_rows = math.ceil(count / ids_per_row)
    data = np.zeros((table_rows + len(anim), ids_per_row * 3, 4), dtype=np.float32)
    table = np.zeros((table_rows * ids_per_row, 3, 4), dtype=np.float32)
    table[:count, 0, :3] = rest
    table[:count, 0, 3] = a_of
    table[:count, 1, 0] = b_of
    table[:count, 1, 1] = w_of
    table[:count, 1, 2] = depth
    table[:count, 1, 3] = np.where(hangs > 0.0, hangs, -bare)
    table[:count, 2, :2] = _octahedral(normals)
    table[:count, 2, 2:] = _octahedral(outline)
    data[:table_rows] = table.reshape(table_rows, ids_per_row * 3, 4)
    data[table_rows:, :nb * 3] = anim.reshape(len(anim), nb * 3, 4)

    low, high = np.full(3, np.inf), np.full(3, -np.inf)
    for m in anim.astype(np.float64):
        positions = skinned(m)
        low = np.minimum(low, positions.min(axis=0))
        high = np.maximum(high, positions.max(axis=0))

    meta_sockets = _sockets(clips, sockets)
    with open(os.path.join(out_dir, name + ".vat"), "wb") as fh:
        fh.write(gzip.compress(data.astype("<f4").tobytes(), 9, mtime=0))
    meta = {
        "version": 2,
        "vertices": count,
        "bones": nb,
        "ids_per_row": ids_per_row,
        "table_rows": table_rows,
        "frames": len(anim),
        "data": name + ".vat",
        "bounds": {"position": [round(float(v), 4) for v in low], "size": [round(float(v), 4) for v in high - low]},
        "height": round(rest_top, 4),
        "clips": meta_clips,
        "sockets": meta_sockets,
    }
    with open(os.path.join(out_dir, name + ".anim.json"), "w") as fh:
        json.dump(meta, fh, indent="\t")
        fh.write("\n")
    print("[bones] %s: %d ids, %d bones, %d frames, %.2f MB (%.1f MB unpacked) -> %s" % (
        name, count, nb, len(anim), os.path.getsize(os.path.join(out_dir, name + ".vat")) / 1e6, data.nbytes / 1e6,
        out_dir))


def _drop_low(values, bits):
    """Rounds the floats of a float32 view to their nearest with the low `bits` of the mantissa zero."""
    raw = values.copy().view(np.uint32)
    raw = (raw + (1 << (bits - 1))) & np.uint32((0xFFFFFFFF << bits) & 0xFFFFFFFF)
    values[...] = raw.view(np.float32)


def _drop(values, bits):
    """Rounds the half floats of a view to their nearest with the low `bits` of the mantissa zero."""
    if bits:
        raw = values.copy().view(np.uint16)
        raw = (raw + (1 << (bits - 1))) & np.uint16((0xFFFF << bits) & 0xFFFF)
        values[...] = raw.view(np.float16)


def _read(items, attr, n):
    out = np.empty(n * 3, dtype=np.float32)
    items.foreach_get(attr, out)
    return out.reshape(n, 3)


def _evaluated(obj):
    bpy.context.view_layer.update()
    return obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).data


def _godot(v):
    """Blender (Z up, front +Y) to the space of the imported .glb (Y up, front -Z)."""
    return np.column_stack((v[:, 0], v[:, 2], -v[:, 1]))


def _octahedral(n):
    n = n / np.maximum(np.abs(n).sum(axis=1, keepdims=True), 1e-8)
    xy = n[:, :2].copy()
    folded = (1.0 - np.abs(n[:, 1::-1])) * np.where(n[:, :2] >= 0.0, 1.0, -1.0)
    below = n[:, 2] < 0.0
    xy[below] = folded[below]
    return xy


def _export_rest(obj, name, out_dir):
    """The static rest mesh, without the rig, under the model's name."""
    held = obj.name
    obj.name = held + "_rig"
    copy = obj.copy()
    copy.data = obj.data.copy()
    copy.name = name
    copy.data.name = name
    copy.modifiers.clear()
    copy.vertex_groups.clear()
    copy.parent = None
    bpy.context.scene.collection.objects.link(copy)
    if copy.data.shape_keys:
        copy.shape_key_clear()
    for o in bpy.context.scene.objects:
        o.select_set(o == copy)
    bpy.context.view_layer.objects.active = copy
    props = bpy.ops.export_scene.gltf.get_rna_type().properties
    colors = {"export_vertex_color": "ACTIVE"} if "export_vertex_color" in props else {"export_colors": True}
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(out_dir, name + ".glb"),
        export_format="GLB",
        use_selection=True,
        export_apply=False,
        export_normals=True,
        export_texcoords=True,
        export_animations=False,
        export_skins=False,
        export_morph=False,
        **colors,
    )
    bpy.data.objects.remove(copy, do_unlink=True)
    obj.name = held
