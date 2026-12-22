"""Builds the currency containers of the base game (barrel, crate) and exports them as .glb, with the parts
and conventions of build_models.py.

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/build_map_objects.py -- --out mods/core/models
"""

import math
import os
import sys

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import build_models as bm  # noqa: E402

def barrel():
    """A sealed eight-sided canister: heavy pale foot and shoulders round a waisted body, light in four deep
    slots. The light takes the currency colour in the game."""
    m = bm.Model("barrel")
    m.lathe([(0.4, 0.0), (0.45, 0.05), (0.45, 0.17), (0.37, 0.24)], mat="plate")
    m.lathe([(0.36, 0.2), (0.39, 0.52), (0.36, 0.84)])
    m.lathe([(0.37, 0.8), (0.46, 0.87), (0.46, 0.97), (0.32, 1.1), (0.24, 1.1)], mat="plate")
    m.lathe([(0.19, 1.08), (0.19, 1.15), (0.14, 1.18)], mat="iron")
    for k in range(4):
        turn = k * 90
        c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
        for depth, size, mat in ((0.335, (0.09, 0.2, 0.5), "iron"), (0.362, (0.05, 0.075, 0.36), bm.NEON)):
            m.box(size, (depth * c, depth * s, 0.52), rot=(0, 0, turn), mat=mat)
    return m


def crate():
    """A squat supply case, wider at the foot, with pale corner guards, a strapped lid and one line of light
    under the lid."""
    m = bm.Model("crate")
    m.block([(0.9, 0.9, 0.06), (0.8, 0.8, 0.68)], 0.06)
    m.block([(0.98, 0.98, 0.0), (0.98, 0.98, 0.11), (0.88, 0.88, 0.17)], 0.1, mat="plate")
    for x in (-1, 1):
        for y in (-1, 1):  # guards leaning in with the walls
            m.limb((x * 0.4, y * 0.4, 0.1), (x * 0.355, y * 0.355, 0.7), 0.115, 0.1, mat="plate", segments=8)
    m.block([(0.77, 0.77, 0.66), (0.77, 0.77, 0.73)], 0.06, mat=bm.NEON)
    m.block([(0.86, 0.86, 0.72), (0.92, 0.92, 0.76), (0.92, 0.92, 0.84), (0.7, 0.7, 0.94)], 0.1)
    for x in (-0.2, 0.2):  # straps over the lid and down the front
        m.bar([(0.49, 0.7), (0.49, 0.85), (0.37, 0.97), (-0.37, 0.97), (-0.49, 0.85), (-0.49, 0.7)], x - 0.06, x + 0.06, mat="iron")
    return m


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir = argv[argv.index("--out") + 1] if "--out" in argv else "mods/core/models"
    os.makedirs(out_dir, exist_ok=True)
    for build in (barrel, crate):
        bm.export(build(), out_dir)


if __name__ == "__main__":
    main()
