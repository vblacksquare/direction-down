"""Bakes a rigged model into a vertex animation texture (VAT) the game plays on MultiMesh instances.
The format is described in tools/blender/ANIMATION.md; the reader is src/shared/enemy_anim.gd with
src/client/vat.gdshaderinc.

A model is animated by tools/blender/<model>_anim.py, which defines `animate(obj, out_dir)`;
build_models.py calls it with the assembled static mesh instead of exporting the model itself.
animate() rigs the mesh (any deform-only setup: an armature, shape keys, moving vertices in Python) and
calls bake_vat, which writes <model>.glb, <model>.vat and <model>.anim.json.
"""

import gzip
import json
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
    id_vert = loop_vert[rep_loop]
    count = len(rep_loop)

    while mesh.uv_layers:
        mesh.uv_layers.remove(mesh.uv_layers[0])
    uv = mesh.uv_layers.new(name=UV_LAYER)
    uvs = np.zeros((loop_count, 2), dtype=np.float32)
    uvs[:, 0] = loop_id
    uv.data.foreach_set("uv", uvs.ravel())
    _export_rest(obj, name, out_dir)
    # Top of the rest pose: the game scales the model so this meets the enemy's height.
    rest_top = float(_read(mesh.vertices, "co", vert_count)[:, 2].max())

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

    meta_sockets = {}
    by_name = {c.name: c for c in clips}
    for s in sockets:
        by_name[s.clip].pose(s.time)
        bpy.context.view_layer.update()
        p = s.point()
        meta_sockets[s.name] = {"clip": s.clip, "time": s.time,
                                "position": [round(p[0], 4), round(p[2], 4), round(-p[1], 4)]}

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
