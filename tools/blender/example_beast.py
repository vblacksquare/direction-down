"""The model of tools/tests/mods/example_looks: a small textured beast whose parts are moved by ordinary animation clips
(idle, walk, attack, death), to show that a mod's enemy needs no baking (api.model_view).

Usage: blender --background --python tools/blender/example_beast.py
"""

import math
import os

import bpy
from mathutils import Vector

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tests", "mods", "example_looks", "beast.glb")
FPS = 24


def material(name, image):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    tree = mat.node_tree
    bsdf = tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.9
    texture = tree.nodes.new("ShaderNodeTexImage")
    texture.image = image
    texture.interpolation = "Closest"
    tree.links.new(texture.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def hide_image():
    """Dark bands on a rust hide, 32 x 32."""
    image = bpy.data.images.new("hide", 32, 32, alpha=True)
    pixels = []
    for y in range(32):
        for x in range(32):
            band = (x + (y // 4) % 2 * 3) // 5 % 2
            speck = ((x * 7 + y * 13) % 11) / 11.0 * 0.08
            base = (0.62, 0.24, 0.12) if band else (0.30, 0.10, 0.10)
            pixels += [base[0] + speck, base[1] + speck, base[2] + speck, 1.0]
    image.pixels = pixels
    image.pack()
    return image


def box(name, size, at, offset, mat, parent):
    """A box of `size` whose node stands at `at`, its middle `offset` from there."""
    bpy.ops.mesh.primitive_cube_add(size=1.0)
    obj = bpy.context.object
    obj.name = name
    obj.data.name = name
    for vertex in obj.data.vertices:
        vertex.co = Vector((vertex.co.x * size[0], vertex.co.y * size[1], vertex.co.z * size[2])) + Vector(offset)
    bevel = obj.modifiers.new("bevel", "BEVEL")
    bevel.width = min(size) * 0.22
    bevel.segments = 2
    bpy.ops.object.modifier_apply(modifier="bevel")
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    obj.parent = parent
    obj.location = at
    return obj


def clip(obj, name, keys):
    """An NLA track `name` on obj from [(frame, location offset, rotation in degrees)]."""
    home = obj.location.copy()
    obj.animation_data_create()
    obj.animation_data.action = None
    for frame, move, turn in keys:
        obj.location = home + Vector(move)
        obj.rotation_euler = [math.radians(a) for a in turn]
        obj.keyframe_insert("location", frame=frame)
        obj.keyframe_insert("rotation_euler", frame=frame)
    action = obj.animation_data.action
    action.name = f"{name}_{obj.name}"
    obj.animation_data.action = None
    track = obj.animation_data.nla_tracks.new()
    track.name = name
    track.strips.new(name, 1, action)
    obj.location = home
    obj.rotation_euler = (0.0, 0.0, 0.0)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = FPS
    hide = material("hide", hide_image())

    root = bpy.data.objects.new("beast", None)
    bpy.context.collection.objects.link(root)
    # Blender's +Y is the game's forward (-Z).
    body = box("torso", (0.56, 0.86, 0.40), (0.0, 0.0, 0.52), (0.0, 0.0, 0.0), hide, root)
    head = box("head", (0.40, 0.36, 0.34), (0.0, 0.44, 0.68), (0.0, 0.14, 0.04), hide, root)
    jaw = box("jaw", (0.30, 0.30, 0.09), (0.0, 0.46, 0.56), (0.0, 0.14, -0.02), hide, root)
    tail = box("tail", (0.12, 0.46, 0.12), (0.0, -0.40, 0.62), (0.0, -0.22, 0.0), hide, root)
    legs = []
    for side, x in (("l", -0.25), ("r", 0.25)):
        for end, y in (("f", 0.30), ("b", -0.30)):
            legs.append((end, side, box(f"leg_{end}{side}", (0.15, 0.17, 0.46), (x, y, 0.46), (0.0, 0.0, -0.23), hide, root)))

    still = (0.0, 0.0, 0.0)
    clip(body, "idle", [(1, still, still), (25, (0.0, 0.0, 0.03), still), (49, still, still)])
    clip(head, "idle", [(1, still, still), (25, (0.0, 0.0, 0.02), (6.0, 0.0, 0.0)), (49, still, still)])
    clip(tail, "idle", [(1, still, still), (13, still, (10.0, 0.0, 14.0)), (37, still, (10.0, 0.0, -14.0)), (49, still, still)])

    for end, side, leg in legs:
        lead = 1.0 if (end == "f") == (side == "l") else -1.0
        clip(leg, "walk", [(1, still, still), (7, (0.0, 0.0, 0.05), (32.0 * lead, 0.0, 0.0)), (13, still, still),
                           (19, still, (-32.0 * lead, 0.0, 0.0)), (25, still, still)])
    clip(body, "walk", [(1, still, still), (7, (0.0, 0.0, 0.04), still), (13, still, still), (19, (0.0, 0.0, 0.04), still), (25, still, still)])
    clip(tail, "walk", [(1, still, still), (13, still, (18.0, 0.0, 10.0)), (25, still, still)])

    clip(head, "attack", [(1, still, still), (7, (0.0, -0.08, 0.06), (24.0, 0.0, 0.0)), (11, (0.0, 0.16, -0.04), (-12.0, 0.0, 0.0)), (19, still, still)])
    clip(jaw, "attack", [(1, still, still), (7, (0.0, -0.08, -0.02), (-30.0, 0.0, 0.0)), (11, (0.0, 0.16, -0.04), (4.0, 0.0, 0.0)), (19, still, still)])
    clip(body, "attack", [(1, still, still), (7, (0.0, -0.08, -0.05), still), (11, (0.0, 0.14, 0.02), still), (19, still, still)])

    clip(root, "death", [(1, still, still), (8, (0.0, 0.0, 0.10), (0.0, 25.0, 0.0)), (20, (-0.16, 0.0, 0.06), (0.0, 92.0, 0.0))])

    bpy.context.scene.frame_set(1)
    props = bpy.ops.export_scene.gltf.get_rna_type().properties
    merged = {"export_animation_mode": "NLA_TRACKS"} if "export_animation_mode" in props else {}
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT), export_format="GLB", export_apply=False,
                              export_animations=True, export_skins=False, export_morph=False,
                              export_optimize_animation_size=True, **merged)
    print("wrote", os.path.abspath(OUT), os.path.getsize(os.path.abspath(OUT)), "bytes")


main()
