"""Makes the chest of Ruda's body fuller, by 15% unless told otherwise, and leaves the rest of her as it is.

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/ruda_bust.py -- --from <the ruda.glb before it> --out mods/core/models

It is done as her seat was (ruda_seat.py): the depth from the middle of her body to the farthest point ahead grows evenly
and fades towards the belly, the collar and the arms; the scarf over it moves by the same rule. The breastplate is cut into
the mesh, so its borders stay as clean as they were.

It is run once, over the model as it was before it: over its own result it would add another 15%. Afterwards run
tools/gen_mounts.gd, as the points on her chest lie on the surface.
"""

import importlib.util
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
SIDE = 0.05  # from here outwards it grows in width too, metres from the middle


def load(name):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


seat = load("ruda_seat")


def fuller(at, much):
    """Where a point goes. at: (n, 3), metres, she looks along +Y; much: the growth at each."""
    x, y, z = at.T
    out, step = np.abs(x), seat.step
    here = step(1.24, 1.325, z) * (1 - step(1.355, 1.45, z)) * step(0.0, 0.05, y) * (1 - step(0.1, 0.16, out))
    wide = np.sign(x) * np.maximum(out - SIDE, 0.0)
    return np.stack([x + much * here * wide, y + much * here * y, z], 1)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    opts = dict(zip(argv[::2], argv[1::2]))
    ruda = load("ruda")
    skeleton, body = ruda.read(opts["--from"])
    seat.reshape(body, float(opts.get("--much", "0.15")), fuller, 1, 1.28, 1.38)
    ruda.load("ruda_clips").author(skeleton)
    path = os.path.join(opts.get("--out", os.path.dirname(ruda.MODEL)), "ruda.glb")
    ruda.write(path)
    print("[ruda_bust] -> %s, %.1f MB" % (path, os.path.getsize(path) / 1e6))


if __name__ == "__main__":
    main()
