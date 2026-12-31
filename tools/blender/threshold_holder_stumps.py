"""The stumps of broken piers round the Holder (mods/core/threshold_holder.gd, STUMPS): what shelters from the pull.
Squared blocks of the station, laid in courses, broken off, a band of old metal still round them. Three of them, in one
file, each about its own middle and filling the box that stops bodies (STUMP_SIZE).

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \\
        --python tools/blender/threshold_holder_stumps.py -- [--out mods/core/models] [--still FILE.png]
"""

import os
import random
import sys

import bpy
import numpy as np

sys.path.append(os.path.dirname(os.path.abspath(__file__)))

import build_models as bm  # noqa: E402
import stone  # noqa: E402
import threshold_holder as holder  # noqa: E402

NAME = "threshold_holder_stumps"
# Blender: x wide, y deep, z high. The game's box is 4 wide, 4.6 high and 3 deep.
HALF = (2.0, 1.5, 2.3)


def stump(k):
    rng = random.Random(40 + k)
    hx, hy, hz = HALF
    b = holder.block((-hx - 0.3, -hy - 0.3, -hz - 0.3), (hx + 0.3, hy + 0.3, hz + 0.3), step=0.06)
    # A wider foot, then three courses of squared stone, each set a little differently, the top one broken.
    b.melt([stone.slab((0.0, 0.0, -hz + 0.34), (hx - 0.04, hy - 0.04, 0.36), soft=0.1)])
    z = -hz + 0.66
    for course, high in enumerate((1.45, 1.35, 1.2)):
        inset = 0.14 + 0.07 * course
        b.melt([stone.slab((rng.uniform(-0.09, 0.09), rng.uniform(-0.07, 0.07), z + high * 0.5),
                           (hx - inset, hy - inset, high * 0.5 - 0.02), rot=(0, 0, rng.uniform(-3.5, 3.5)),
                           soft=0.09)])
        # A core behind the joints, so they read as grooves and not as gaps.
        b.melt([stone.slab((0.0, 0.0, z), (hx - inset - 0.16, hy - inset - 0.16, 0.2), soft=0.05)])
        # One upright joint a course, on the two long faces.
        x = rng.uniform(-0.9, 0.9)
        for side in (-1.0, 1.0):
            b.cut([stone.limb((x, side * (hy - inset + 0.02), z + 0.1), (x, side * (hy - inset + 0.02), z + high - 0.1),
                              0.07, 0.07)])
        z += high
    # Broken off aslant.
    lean = (rng.uniform(0.18, 0.34) * (1 if k != 1 else -1), rng.uniform(-0.2, 0.2))
    b.trim(lambda x, y, z_: z_ - (hz - 0.45 + lean[0] * x + lean[1] * y))
    b.cut([holder.lump((rng.uniform(-1.2, 1.2), rng.uniform(-0.8, 0.8), hz - 0.1), (1.0, 0.9, 0.7), 60 + k * 7 + i)
           for i in range(3)])
    b.cut([holder.lump((s * (hx + 0.05), rng.uniform(-hy, hy), rng.uniform(-0.6, 1.6)), 0.55, 80 + k * 5 + int(s))
           for s in (-1.0, 1.0)])
    holder.weather(b, 90 + k * 11, chips=34, chisel=26, bite=(0.09, 0.22), grain=0.7,
                   cracks=[((rng.uniform(-1, 1), 0.0, 0.3), (1.0, 0.15, rng.uniform(-0.5, 0.5)), 0.05, 0.3)])
    b.trim(lambda x, y, z_: -hz - z_)
    body = b.carve(1500, holder.STONE)
    band = holder.block((-hx - 0.3, -hy - 0.3, -0.9), (hx + 0.3, hy + 0.3, 0.4), step=0.06)
    at = -0.45 + 0.12 * k
    band.melt([stone.slab((0.0, 0.0, at), (hx - 0.1, hy - 0.1, 0.17), soft=0.03)])
    band.cut([stone.slab((0.0, 0.0, at), (hx - 0.3, hy - 0.3, 0.5), soft=0.02)])
    band.cut([holder.lump((rng.choice((-1.0, 1.0)) * hx, rng.uniform(-1.0, 1.0), at), (0.7, 0.8, 0.5), 70 + k)])
    holder.weather(band, 95 + k, chips=10, chisel=0, grain=0.4)
    metal = band.carve(420, holder.DARK)
    obj = stone.finish([body, metal], "stump%d" % k, reach=1.0)
    holder.paint(obj, -hz, 3.5)
    return obj


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = argv[argv.index("--out") + 1] if "--out" in argv else "mods/core/models"
    bpy.ops.wm.read_factory_settings(use_empty=True)
    holder.surfaces()
    stumps = [stump(k) for k in range(3)]
    print("[models] %s: %s triangles" % (NAME, [len(o.data.polygons) for o in stumps]))
    if "--still" in argv:
        for k, obj in enumerate(stumps):
            obj.location.x = (k - 1) * 5.0
        holder.still(stumps[0], os.path.abspath(argv[argv.index("--still") + 1]))
        return
    for o in bpy.context.scene.objects:
        o.select_set(o in stumps)
    bpy.context.view_layer.objects.active = stumps[0]
    bpy.ops.export_scene.gltf(filepath=os.path.join(out, NAME + ".glb"), export_format="GLB", use_selection=True,
                              export_apply=True, export_normals=True, export_texcoords=False, export_animations=False,
                              **bm._vertex_color_args())


if __name__ == "__main__":
    main()
