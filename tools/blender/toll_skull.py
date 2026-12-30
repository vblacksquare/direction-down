"""What is left of Toll (mods/core/toll_bloom.gd): his skull, old and broken open at the crown, where the flower comes up.
Carved by stone.py ten times as large as life, since its tools are made for ruins, and brought down to size at the end. The
face looks to +Y; z = 0 is the ground it lies on, and the middle of the braincase is over the origin.

    blender -b --factory-startup --python-exit-code 1 --python tools/blender/toll_skull.py -- --out mods/core/models
"""
import math
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_models as bm
from stone import Block, ball, finish, limb, slab

SMALLER = 0.1


def pair(shape):
    """The same on both sides: shape(side) for 1 and -1."""
    return [shape(1), shape(-1)]


def way(points, radii):
    return [limb(points[i], points[i + 1], radii[i], radii[i + 1]) for i in range(len(points) - 1)]


def skull():
    b = Block((-1.15, -1.45, -0.10), (1.15, 1.45, 2.75), 0.021)
    # The braincase: long, higher at the back, drawn in at the temples.
    b.melt(ball((0, -0.18, 1.62), (0.86, 1.10, 0.90)))
    b.melt(ball((0, -0.52, 1.50), (0.84, 0.80, 0.74)), 0.20)
    b.melt(ball((0, 0.52, 1.66), (0.64, 0.42, 0.60)), 0.25)
    b.cut(pair(lambda s: ball((s * 1.04, 0.42, 1.34), (0.30, 0.42, 0.44))), 0.16)
    # What is behind the sockets, so that they are deep and not see-through.
    b.melt(ball((0, 0.46, 1.16), (0.60, 0.40, 0.44)), 0.16)
    # Brows, the root of the nose, the cheekbones and their arches back to the ears.
    b.melt(pair(lambda s: limb((s * 0.10, 0.90, 1.36), (s * 0.58, 0.72, 1.45), 0.125, 0.125)), 0.14)
    b.melt(limb((0, 0.86, 1.38), (0, 0.99, 1.08), 0.13, 0.075), 0.09)
    b.melt(pair(lambda s: limb((s * 0.64, 0.64, 1.42), (s * 0.68, 0.62, 0.98), 0.115, 0.135)), 0.12)
    b.melt([x for s in (1, -1) for x in way([(s * 0.30, 0.86, 0.84), (s * 0.56, 0.77, 0.88), (s * 0.74, 0.52, 0.93), (s * 0.84, 0.10, 1.00), (s * 0.80, -0.22, 1.05)],
                                            [0.14, 0.15, 0.105, 0.070, 0.095])], 0.11)
    # The upper jaw and its bow of teeth.
    b.melt(ball((0, 0.60, 0.80), (0.42, 0.40, 0.36)), 0.14)
    b.melt(slab((0, 0.40, 1.02), (0.40, 0.34, 0.30), soft=0.12), 0.14)
    # The sockets run back and inward; their upper edge hangs outward, which is what makes him look tired.
    b.cut(pair(lambda s: ball((s * 0.355, 0.98, 1.155), (0.235, 0.46, 0.205), rot=(0, s * 20, -s * 10))), 0.045)
    b.cut(pair(lambda s: ball((s * 0.47, 0.98, 1.07), (0.150, 0.34, 0.130), rot=(0, s * 30, -s * 10))), 0.05)
    # The nose: a spade upside down with the bone between.
    b.cut(pair(lambda s: ball((s * 0.075, 1.02, 0.865), (0.080, 0.30, 0.125), rot=(0, -s * 16, 0))), 0.02)
    b.cut(ball((0, 1.02, 0.965), (0.060, 0.26, 0.115)), 0.03)
    b.melt(slab((0, 0.80, 0.85), (0.012, 0.12, 0.10), soft=0.01), 0.01)
    # Hollows under the cheekbones, and what is open below.
    b.cut(pair(lambda s: ball((s * 0.58, 0.62, 0.66), (0.17, 0.30, 0.17))), 0.07)
    b.cut(ball((0, -0.05, 0.62), (0.40, 0.42, 0.34)), 0.10)

    # The lower jaw: a pointed chin, its two arms and the broad flat branches up to the ears.
    b.melt([x for s in (1, -1) for x in way([(0, 0.93, 0.18), (s * 0.20, 0.87, 0.18), (s * 0.44, 0.56, 0.21), (s * 0.62, 0.14, 0.31)], [0.150, 0.140, 0.120, 0.120])], 0.06)
    b.melt([x for s in (1, -1) for x in way([(s * 0.22, 0.82, 0.32), (s * 0.44, 0.52, 0.34), (s * 0.60, 0.16, 0.42)], [0.10, 0.095, 0.09])], 0.08)
    b.melt(pair(lambda s: slab((s * 0.675, 0.02, 0.62), (0.050, 0.185, 0.36), rot=(-14, s * 6, 0), soft=0.05)), 0.09)
    b.melt(pair(lambda s: ball((s * 0.72, -0.13, 0.98), (0.10, 0.085, 0.08))), 0.05)
    b.cut(pair(lambda s: ball((s * 0.71, 0.06, 1.03), (0.12, 0.11, 0.13))), 0.04)
    b.melt(ball((0, 0.98, 0.14), (0.17, 0.10, 0.12)), 0.08)
    b.cut(pair(lambda s: ball((s * 0.26, 0.98, 0.25), (0.09, 0.08, 0.07))), 0.05)

    # Teeth, each one by itself; some are gone.
    lost = {("up", 3), ("up", -5), ("low", -2), ("low", 5)}
    for row, z, half, bow in (("up", 0.545, 0.085, 1.0), ("low", 0.435, 0.075, 0.96)):
        for k in range(-6, 7):
            if k == 0 or (row, k) in lost:
                continue
            a = math.radians((abs(k) - 0.5) * 13.2) * (1 if k > 0 else -1)
            x, y = 0.435 * bow * math.sin(a), 0.36 + 0.555 * bow * math.cos(a)
            wide = 0.049 if abs(k) < 3 else 0.056
            drop = 0.012 * math.sin(k * 2.3)
            b.melt(ball((x, y, z + drop), (wide, 0.052, half * 1.18), rot=(0, 0, -math.degrees(a) * 0.85)), 0.012)
    # Roots of the teeth show in the bone.
    for k in range(-5, 6):
        a = math.radians(k * 13.2)
        b.cut(limb((0.450 * math.sin(a), 0.36 + 0.585 * math.cos(a), 0.66), (0.40 * math.sin(a), 0.40 + 0.56 * math.cos(a), 0.80), 0.016, 0.010), 0.03)

    # The crown is broken in, a little to his left and forward of the top: the skull is a shell there and dark inside.
    # The edge of the hole goes by corners, and cracks run out of it.
    hole = np.array((-0.16, 0.16, 2.38))
    b.cut(ball((0, -0.16, 1.62), (0.70, 0.90, 0.73)), 0.02)
    b.cut(ball((0, 0.36, 1.86), (0.48, 0.34, 0.36)), 0.10)
    rng = np.random.default_rng(12)
    for k in range(9):
        a = 2 * math.pi * k / 9
        r = rng.uniform(0.17, 0.30)
        b.cut(slab(hole + (r * math.cos(a), 1.12 * r * math.sin(a), 0.0), (rng.uniform(0.11, 0.17), rng.uniform(0.10, 0.17), 0.36),
                   rot=(rng.uniform(-14, 14), rng.uniform(-14, 14), rng.uniform(0, 90)), soft=0.012))
    b.cut(slab(hole, (0.24, 0.26, 0.36), soft=0.02))

    def crack(points, wide):
        b.cut([limb(points[i], points[i + 1], wide * (1 - i / len(points)), wide * (1 - (i + 1) / len(points))) for i in range(len(points) - 1)], 0.008)

    def on(x, y):
        """The braincase over a place."""
        return max(1.62 + 0.90 * math.sqrt(max(0.0, 1 - (x / 0.86) ** 2 - ((y + 0.18) / 1.10) ** 2)), 1.0)
    for walk in ([(-0.22, 0.42), (-0.30, 0.56), (-0.24, 0.68), (-0.34, 0.80)], [(-0.44, 0.10), (-0.58, 0.02), (-0.64, 0.12), (-0.74, 0.04)],
                 [(0.10, 0.02), (0.24, -0.10), (0.30, -0.28), (0.46, -0.36), (0.50, -0.52)], [(-0.10, -0.12), (-0.16, -0.32), (-0.06, -0.48), (-0.14, -0.70)]):
        crack([(x, y, on(x, y)) for x, y in walk], 0.034)
    # The seam across the crown and the one along it, as a wavering groove.
    for walk in ([(x, 0.05 + 0.035 * math.sin(x * 31), on(x, 0.05)) for x in np.linspace(0.16, 0.80, 16)],
                 [(0.03 * math.sin(y * 27), y, on(0, y)) for y in np.linspace(-1.1, -0.14, 20)]):
        b.cut([limb(walk[i], walk[i + 1], 0.011, 0.011) for i in range(len(walk) - 1)], 0.012)
    b.d = b.d + 0.010 * b.noise(0.30, 4) + 0.005 * b.noise(0.10, 5)
    b.chips(10, size=(0.02, 0.05), seed=9)
    made = finish([b.carve(9000)], "toll_skull", reach=0.7, sharp=24.0)
    for v in made.data.vertices:
        v.co = v.co * SMALLER
    return made


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir = argv[argv.index("--out") + 1] if "--out" in argv else "mods/core/models"
    bm._clear_scene()
    made = skull()
    for o in bpy.context.scene.objects:
        o.select_set(o == made)
    bpy.ops.export_scene.gltf(filepath=os.path.join(out_dir, "toll_skull.glb"), export_format="GLB", use_selection=True, export_apply=True, export_normals=True,
                              export_texcoords=False, export_animations=False, **bm._vertex_color_args())
    print("[skull] %d triangles" % len(made.data.polygons))
    if "--save" in argv:
        bpy.ops.wm.save_as_mainfile(filepath=argv[argv.index("--save") + 1])


if __name__ == "__main__":
    main()
