"""Builds the two objects of the ancients' trade, the terminal and the exchanger, in the forms of their containers and
altars (build_map_objects.py, build_altars.py): pale plinths, dark stone that narrows upwards, a calm light only in
slots and shards. Exports them as .glb.

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/build_trade.py -- --out mods/core/models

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


def terminal():
    """A wall of dark stone between two buttresses, three slates of light in its niches: the cards it sells."""
    m = Prop("terminal")
    m.block([(1.72, 0.92, 0.0), (1.72, 0.92, 0.09), (1.58, 0.8, 0.14)], 0.18, mat="plate")
    # The wall, narrowing upwards, with a heavy cornice.
    m.block([(1.3, 0.42, 0.12), (1.14, 0.3, 1.5)], 0.08)
    m.block([(1.24, 0.4, 1.48), (1.34, 0.48, 1.54), (1.26, 0.42, 1.63)], 0.09, mat="plate")
    m.block([(0.62, 0.26, 1.61), (0.34, 0.18, 1.82)], 0.07)
    # A ledge under the niches, where a hand would rest.
    m.block([(1.2, 0.22, 0.6), (1.28, 0.3, 0.66), (1.24, 0.28, 0.7)], 0.05, mat="plate", centre=(0, 0.2))
    for k, x in enumerate((-0.37, 0.0, 0.37)):
        high = 1.12 if k == 1 else 1.06
        # The niche: a frame of pale stone round a slate of light that stands a little before the wall.
        for side in (-1, 1):
            m.box((0.035, 0.07, 0.56), (x + 0.145 * side, 0.19, high), mat="plate")
        m.box((0.325, 0.07, 0.035), (x, 0.19, high + 0.3), mat="plate")
        m.box((0.325, 0.07, 0.035), (x, 0.19, high - 0.3), mat="plate")
        m.box((0.17, 0.025, 0.3), (x, 0.235, high), mat=bm.NEON)
        m.box((0.05, 0.03, 0.05), (x, 0.36, 0.72), rot=(0, 45, 0), mat=bm.NEON)  # the mark of its price on the ledge
    for side in (-1, 1):  # buttresses that lean in
        x = 0.74 * side
        rings = []
        for z, half_x, half_y, lean in ((0.12, 0.13, 0.3, 0.0), (1.25, 0.08, 0.17, 0.08), (1.78 if side < 0 else 1.62, 0.035, 0.06, 0.12)):
            cx = x - lean * side
            rings.append([m.bm.verts.new((cx + px * half_x, py * half_y, z)) for px, py in ((1, -1), (1, 1), (-1, 1), (-1, -1))])
        m._skin_rings(rings, "body")
        m.box((0.035, 0.03, 0.7), (x - 0.045 * side, 0.245, 0.72), rot=(6.5, -3.5 * side, 0), mat=bm.NEON)
    m.cone(0.085, 0.0, 0.16, (0, 0, 2.02), mat=bm.NEON, segments=4)  # the shard over the middle
    m.cone(0.0, 0.085, 0.1, (0, 0, 1.89), mat=bm.NEON, segments=4)
    m.weeds(0.86, 0.46, 16, 21)
    return m


def exchanger():
    """A low octagonal table and a standing ring over it: one shard goes down into the stone as another comes up."""
    m = Prop("exchanger")
    m.lathe([(0.76, 0.0), (0.76, 0.09), (0.66, 0.15)], mat="plate")
    m.lathe([(0.46, 0.13), (0.34, 0.46), (0.4, 0.6)])
    m.lathe([(0.44, 0.58), (0.62, 0.7), (0.62, 0.8), (0.52, 0.8), (0.44, 0.72)])
    m.hoop([(0.6, 0.78), (0.67, 0.8), (0.66, 0.86), (0.54, 0.86), (0.52, 0.78)], "plate", segments=8)
    m.lathe([(0.2, 0.72), (0.2, 0.75)], mat=bm.NEON)  # the mouth
    # The ring: eight stones round an empty middle, one gone from its upper side.
    centre, radius = 1.38, 0.56
    corners = [(radius * math.sin(math.tau * (k + 0.5) / 8), centre - radius * math.cos(math.tau * (k + 0.5) / 8))
               for k in range(8)]
    for k in range(8):
        if k == 3:
            continue
        a, b = corners[k], corners[(k + 1) % 8]
        m.limb((a[0], 0, a[1]), (b[0], 0, b[1]), 0.062, 0.062, mat="body" if k % 2 else "plate")
    for side in (-1, 1):  # the arms that hold it, out of the rim
        m.limb((0.58 * side, 0, 0.82), (0.52 * side, 0, 1.17), 0.09, 0.065, mat="plate")
        m.box((0.03, 0.03, 0.22), (0.575 * side, 0.09, 0.96), rot=(0, -9 * side, 0), mat=bm.NEON)
    # What is given (small, pointing down) and what is got (above it, pointing up).
    m.cone(0.0, 0.1, 0.2, (-0.17, 0, 1.18), mat=bm.NEON, segments=4)
    m.cone(0.1, 0.0, 0.08, (-0.17, 0, 1.32), mat=bm.NEON, segments=4)
    m.cone(0.13, 0.0, 0.26, (0.15, 0, 1.66), mat=bm.NEON, segments=4)
    m.cone(0.0, 0.13, 0.1, (0.15, 0, 1.48), mat=bm.NEON, segments=4)
    for k in range(4):  # slots round the foot
        a = math.pi / 2 * k + math.pi / 4
        m.box((0.035, 0.035, 0.24), (0.385 * math.cos(a), 0.385 * math.sin(a), 0.34), rot=(0, 0, math.degrees(a)), mat=bm.NEON)
    m.weeds(0.6, 0.6, 12, 22)
    return m


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir = argv[argv.index("--out") + 1] if "--out" in argv else "mods/core/models"
    os.makedirs(out_dir, exist_ok=True)
    for build in (terminal, exchanger):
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
