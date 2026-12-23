"""Builds the three altars of the base game in the forms of the ancients' containers (build_map_objects.py): pale
plinths, dark stone that narrows upwards, light only in slots and shards, and exports them as .glb.

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/build_altars.py -- --out mods/core/models

The materials and the baked wear are those of build_map_objects.py.
"""

import math
import os
import sys

import bpy

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import build_models as bm  # noqa: E402
import build_map_objects as objects  # noqa: E402

Prop = objects.Prop


def altar_blood():
    """A basin that wants to be filled: a broad octagonal bowl on a foot, four fangs bent in over the light in it."""
    m = Prop("altar_blood")
    m.lathe([(0.66, 0.0), (0.66, 0.09), (0.56, 0.15)], mat="plate")
    m.lathe([(0.34, 0.13), (0.24, 0.5), (0.3, 0.62)])
    m.lathe([(0.34, 0.6), (0.62, 0.78), (0.62, 0.86), (0.48, 0.86), (0.36, 0.76)])
    m.hoop([(0.6, 0.84), (0.67, 0.86), (0.66, 0.92), (0.54, 0.92), (0.52, 0.84)], "plate", segments=8)
    m.lathe([(0.45, 0.76), (0.45, 0.8)], mat=bm.NEON)  # what has gathered in it
    for k in range(4):
        a = math.pi / 2 * k + math.pi / 4
        c, s = math.cos(a), math.sin(a)
        tall = 1.45 if k != 2 else 1.2  # one fang is broken off
        m.limb((0.6 * c, 0.6 * s, 0.8), (0.65 * c, 0.65 * s, 1.12), 0.11, 0.085, mat="plate")
        m.limb((0.65 * c, 0.65 * s, 1.1), (0.34 * c, 0.34 * s, tall), 0.085, 0.015 if k != 2 else 0.055, mat="plate")
        m.box((0.035, 0.035, 0.3), (0.29 * math.cos(a + math.pi / 4), 0.29 * math.sin(a + math.pi / 4), 0.37),
              rot=(0, 0, math.degrees(a)), mat=bm.NEON)
    m.cone(0.09, 0.0, 0.3, (0, 0, 1.18), mat=bm.NEON, segments=4)  # the drop that hangs above
    m.cone(0.0, 0.09, 0.13, (0, 0, 0.965), mat=bm.NEON, segments=4)
    m.weeds(0.52, 0.52, 13, 11)
    return m


def altar_chance():
    """A thin stele with a split crown: a tumbled stone of light hangs between its prongs."""
    m = Prop("altar_chance")
    m.block([(1.02, 1.02, 0.0), (1.02, 1.02, 0.08), (0.9, 0.9, 0.13)], 0.14, mat="plate")
    m.block([(0.72, 0.72, 0.12), (0.62, 0.62, 0.22)], 0.09, mat="plate")
    m.block([(0.52, 0.42, 0.2), (0.38, 0.3, 1.02), (0.3, 0.24, 1.02), (0.3, 0.24, 0.8)], 0.06)
    m.block([(0.46, 0.38, 0.96), (0.52, 0.44, 1.0), (0.5, 0.42, 1.07)], 0.07, mat="plate")
    m.box((0.06, 0.03, 0.5), (0, 0.19, 0.6), rot=(4.2, 0, 0), mat=bm.NEON)
    m.box((0.06, 0.03, 0.5), (0, -0.19, 0.6), rot=(-4.2, 0, 0), mat=bm.NEON)
    for side, tall in ((-1, 1.72), (1, 1.6)):  # the prongs, one broken shorter
        m.limb((0.2 * side, 0, 1.04), (0.33 * side, 0, 1.36), 0.085, 0.075, mat="plate")
        m.limb((0.33 * side, 0, 1.34), (0.22 * side, 0, tall), 0.075, 0.02, mat="plate")
    m.cone(0.17, 0.0, 0.22, (0, 0, 1.51), mat=bm.NEON, segments=4)
    m.cone(0.0, 0.17, 0.22, (0, 0, 1.29), mat=bm.NEON, segments=4)
    for x in (-1, 1):  # small offering stones at the foot
        m.box((0.13, 0.13, 0.13), (0.33 * x, 0.34, 0.19), rot=(0, 0, 24 * x), mat="plate")
        m.box((0.05, 0.02, 0.05), (0.33 * x + 0.02, 0.41, 0.19), rot=(0, 0, 24 * x), mat=bm.NEON)
    m.weeds(0.5, 0.5, 11, 12)
    return m


def altar_challenge():
    """A dais between two leaning pylons with the stumps of an arch: the sleeping shard of a guard's post."""
    m = Prop("altar_challenge")
    m.block([(1.7, 1.3, 0.0), (1.7, 1.3, 0.09), (1.56, 1.16, 0.14)], 0.22, mat="plate")
    m.block([(1.0, 0.8, 0.12), (0.86, 0.66, 0.34), (0.6, 0.4, 0.34), (0.6, 0.4, 0.24)], 0.14)
    m.block([(0.56, 0.36, 0.25), (0.56, 0.36, 0.3)], 0.08, mat=bm.NEON)
    for side, tall in ((-1, 2.05), (1, 1.66)):
        x = 0.63 * side
        rings = []
        for z, half_x, half_y, lean in ((0.12, 0.19, 0.3, 0.0), (tall - 0.25, 0.11, 0.17, 0.09), (tall, 0.05, 0.08, 0.13)):
            cx = x - lean * side
            rings.append([m.bm.verts.new((cx + px * half_x, py * half_y, z)) for px, py in ((1, -1), (1, 1), (-1, 1), (-1, -1))])
        m._skin_rings(rings, "body")
        m.block([(0.46, 0.68, 0.12), (0.42, 0.62, 0.3)], 0.07, mat="plate", centre=(x, 0))
        m.box((0.05, 0.03, 0.8), (x - 0.05 * side, 0.24, 0.85), rot=(5.5, -4 * side, 0), mat=bm.NEON)
        m.limb((x - 0.1 * side, 0, tall - 0.32), (0.2 * side, 0, tall - 0.08), 0.085, 0.045, mat="plate")
    m.cone(0.16, 0.0, 0.52, (0, 0, 0.97), mat=bm.NEON, segments=4)
    m.cone(0.0, 0.16, 0.24, (0, 0, 0.59), mat=bm.NEON, segments=4)
    m.weeds(0.86, 0.66, 18, 13)
    return m


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir = argv[argv.index("--out") + 1] if "--out" in argv else "mods/core/models"
    os.makedirs(out_dir, exist_ok=True)
    for build in (altar_blood, altar_chance, altar_challenge):
        bm._clear_scene()
        model = build()
        name = model.name
        obj = objects.finish(model)
        for o in bpy.context.scene.objects:
            o.select_set(o == obj)
        path = os.path.join(out_dir, name + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True, export_normals=True,
                                  export_texcoords=False, export_animations=False, **bm._vertex_color_args())
        print("[models] %s: %d triangles -> %s" % (name, sum(len(p.vertices) - 2 for p in obj.data.polygons), path))


if __name__ == "__main__":
    main()
