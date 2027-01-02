"""The mage: puts her clips on the finished model and writes it back for the game.

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/ruda.py -- --out mods/core/models

Unlike the hero she is not modelled by code. Her body was grown from the approved concept (docs/images/ruda/turnaround.png)
by an image-to-3D generator, then cut into parts, fitted to the drawing, painted from it and skinned. Later her metal was
calmed to the game's flat tones, her mask painted anew and her hood drawn closer to her head (ruda_surface.py and
ruda_mask.py, run once over the older model), her seat and chest made fuller and the way from her breastplate to her belly evened
out (ruda_seat.py, ruda_belly.py, ruda_bust.py, run once too). So mods/core/models/ruda.glb is its own source: this script reads it,
throws its clips away, authors them anew (ruda_clips.py) and writes the file again. The mesh, the weights and the
textures pass through unchanged. To change her body, open the glb in Blender, edit it there and export it with
write().

The skeleton: root, hips, spine, chest, neck, head; per side shoulder, upper_arm, forearm, hand, fingers, fingertips,
thumb, thigh, shin, foot; eight cloak_* bones per side in two chains; and the helpers elbow, wrist, knee, ankle and
drape, which turn a part of the way with their limb. The two materials, steel and cloth, carry textures, so the game
keeps them as they are. She has no "polearm" bone, so the game plays her own clips instead of the hero's.
"""

import importlib.util
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
MODEL = os.path.join(HERE, "..", "..", "mods", "core", "models", "ruda.glb")


def load(name):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def read(path=MODEL):
    """An empty scene with the model in it, in its rest pose and without clips: (armature, mesh object)."""
    for data in (bpy.data.objects, bpy.data.meshes, bpy.data.armatures, bpy.data.actions, bpy.data.materials, bpy.data.images):
        for item in list(data):
            data.remove(item)
    bpy.ops.import_scene.gltf(filepath=path, bone_heuristic="BLENDER", disable_bone_shape=True)
    skeleton = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    body = next(o for o in bpy.data.objects if o.type == "MESH" and o.parent == skeleton)
    skeleton.animation_data_clear()
    for action in list(bpy.data.actions):
        bpy.data.actions.remove(action)
    for bone in skeleton.pose.bones:
        bone.matrix_basis.identity()
    return skeleton, body


def write(path):
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_normals=True, export_tangents=True, export_texcoords=True,
                              export_skins=True, export_animations=True, export_animation_mode="NLA_TRACKS",
                              export_vertex_color="NONE", export_optimize_animation_size=True, export_image_format="AUTO")


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    opts = dict(zip(argv[::2], argv[1::2]))
    skeleton, body = read(opts.get("--from", MODEL))
    load("ruda_clips").author(skeleton)
    path = os.path.join(opts.get("--out", os.path.dirname(MODEL)), "ruda.glb")
    write(path)
    print("[mage] %d triangles, %d bones -> %s, %.1f MB" % (
        sum(len(f.vertices) - 2 for f in body.data.polygons), len(skeleton.data.bones), path, os.path.getsize(path) / 1e6))


if __name__ == "__main__":
    main()
