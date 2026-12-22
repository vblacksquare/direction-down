"""Builds the currency containers of the base game (barrel, crate) and exports them as .glb, with the parts
and conventions of build_models.py.

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/build_map_objects.py -- --out mods/core/models
"""

import os
import sys

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import build_models as bm  # noqa: E402

SEGMENTS = 10


def barrel():
    """A bulging barrel with steel hoops; the glowing band takes the currency colour in the game."""
    m = bm.Model("barrel")
    m.cone(0.33, 0.43, 0.48, (0, 0, 0.24), segments=SEGMENTS)  # lower half
    m.cone(0.43, 0.33, 0.48, (0, 0, 0.72), segments=SEGMENTS)  # upper half
    m.cone(0.28, 0.28, 0.03, (0, 0, 0.975), mat="belt", segments=SEGMENTS)  # lid inside the rim
    for z, r in ((0.09, 0.365), (0.87, 0.365)):
        m.cone(r, r, 0.07, (0, 0, z), mat="steel", segments=SEGMENTS)
    m.cone(0.445, 0.445, 0.06, (0, 0, 0.48), mat=bm.NEON, segments=SEGMENTS)
    return m


def crate():
    """A square crate with a frame and a glowing mark on every side."""
    m = bm.Model("crate")
    m.box((0.82, 0.82, 0.78), (0, 0, 0.41))
    for x in (-0.4, 0.4):
        for y in (-0.4, 0.4):
            m.box((0.11, 0.11, 0.84), (x, y, 0.42), mat="belt")  # corner posts
    for z in (0.05, 0.8):
        for s in (-0.41, 0.41):
            m.box((0.86, 0.08, 0.09), (0, s, z), mat="belt")
            m.box((0.08, 0.86, 0.09), (s, 0, z), mat="belt")
    for s in (-0.42, 0.42):
        m.box((0.2, 0.02, 0.2), (0, s, 0.43), rot=(0, 45, 0), mat=bm.NEON)
        m.box((0.02, 0.2, 0.2), (s, 0, 0.43), rot=(45, 0, 0), mat=bm.NEON)
    return m


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir = argv[argv.index("--out") + 1] if "--out" in argv else "mods/core/models"
    os.makedirs(out_dir, exist_ok=True)
    for build in (barrel, crate):
        bm.export(build(), out_dir)


if __name__ == "__main__":
    main()
