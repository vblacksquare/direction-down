"""Builds the stone of the ancients that holds a record of the journal, in the forms of their altars
(build_altars.py), and exports it as .glb.

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/build_journal.py -- --out mods/core/models
"""

import os
import sys

import bpy

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import build_models as bm  # noqa: E402
import build_map_objects as objects  # noqa: E402

Prop = objects.Prop


def record_stone():
    """A tall slab that leans back, its top broken aslant, with short lines of light where the writing is."""
    m = Prop("record_stone")
    m.block([(1.5, 0.95, 0.0), (1.5, 0.95, 0.08), (1.34, 0.8, 0.13)], 0.16, mat="plate")
    m.block([(1.1, 0.6, 0.12), (0.98, 0.5, 0.24)], 0.1, mat="plate")
    m.block([(0.86, 0.36, 0.2), (0.7, 0.26, 1.72), (0.62, 0.22, 1.86)], 0.07)
    m.limb((-0.22, 0.0, 1.8), (-0.29, 0.0, 2.1), 0.1, 0.03, mat="body")  # what is left of the point
    for k, (z, width, shift) in enumerate(((1.5, 0.4, -0.04), (1.33, 0.48, 0.02), (1.16, 0.32, -0.08),
                                            (0.99, 0.52, 0.0), (0.82, 0.36, 0.06), (0.65, 0.44, -0.03))):
        depth = 0.18 - (z - 0.2) / 1.52 * 0.05
        for side in (-1, 1):
            m.box((width if side > 0 else width * 0.7, 0.02, 0.035), (shift * side, depth * side, z), mat=bm.NEON)
    for x, y, turn in ((-0.56, 0.3, 20), (0.6, -0.28, -35), (0.5, 0.36, 8)):  # pieces fallen from the top
        m.box((0.16, 0.14, 0.12), (x, y, 0.18), rot=(0, 0, turn), mat="plate")
    m.weeds(0.72, 0.46, 16, 21)
    return m


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir = argv[argv.index("--out") + 1] if "--out" in argv else "mods/core/models"
    os.makedirs(out_dir, exist_ok=True)
    bm._clear_scene()
    model = record_stone()
    name = model.name
    obj = objects.finish(model)
    for o in bpy.context.scene.objects:
        o.select_set(o == obj)
    path = os.path.join(out_dir, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_normals=True, export_texcoords=False, export_animations=False,
                              **bm._vertex_color_args())
    print("[models] %s: %d triangles -> %s" % (name, sum(len(p.vertices) - 2 for p in obj.data.polygons), path))


if __name__ == "__main__":
    main()
