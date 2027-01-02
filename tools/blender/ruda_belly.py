"""Evens out the way from Ruda's breastplate to her belly. Only her pictures change: the shape, the weights and the clips stay.

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/ruda_belly.py -- --from <the ruda.glb before it> --out mods/core/models

The breastplate is cut into the mesh (cut_chest in ruda_surface.py) and ends in a straight line; the painted belly began
under it with scraps: light patches at the flanks and in the middle, faint red loops, sparks over the lines of blood, and
corners much darker than the metal above. Under the line her body now goes on in the tone of the plate's lower band, and the
darkness of the corners comes in little by little down to the waist.
"""

import importlib.util
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
LINE = 1.252  # where the breastplate ends, metres
TORSO = ("hips", "spine", "chest")


def load(name):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def even_out(body, surface):
    mesh = body.data
    slot = [m.name.split(".")[0] for m in mesh.materials].index("ruda_steel")
    nodes = {n.image.name.split(".")[0]: n for n in mesh.materials[slot].node_tree.nodes if n.type == "TEX_IMAGE" and n.image}
    colour, orm, glow, bumps = (surface.pixels(nodes["ruda_steel_" + k].image) for k in ("color", "orm", "glow", "normal"))
    side = colour.shape[0]
    s = surface.Surface(mesh, slot)
    torso = {g.index for g in body.vertex_groups if g.name in TORSO}
    held = np.array([sum(g.weight for g in v.groups if g.group in torso) for v in mesh.vertices])
    middle = s.at[s.face].mean(1)
    mine = (held[s.tri].min(1) > 0.5) & (middle[:, 2] > 1.14) & (middle[:, 2] < LINE + 1e-4)
    row, column, t, w = s.rasterize(side)
    # A place of the picture that another part of her shows too is left alone.
    shared = np.zeros((side, side), bool)
    shared[row[~mine[t]], column[~mine[t]]] = True
    ours = mine[t]
    print("[ruda_belly] %d faces, %d pixels, %d of them shared" % (mine.sum(), ours.sum(), shared[row[ours], column[ours]].sum()))
    ours &= ~shared[row, column]
    row, column, t, w = row[ours], column[ours], t[ours], w[ours]
    x, y, z = ((s.at[s.face[t]] * w[..., None]).sum(1)).T

    def lay(picture, value, much):
        """Laid a little over the borders of the pieces, or the old picture shows along the seams."""
        amount, used = np.zeros((side, side, 1), np.float32), np.zeros((side, side), bool)
        amount[row, column, 0], used[row, column] = much, True
        amount = surface.bled(amount, used, 4)
        amount[shared] = 0
        return picture * (1 - amount) + np.asarray(value, np.float32) * amount

    step = surface.step
    notch = (np.abs(x) < 0.032) & (y > 0) & (z < 1.226)  # the first of the three clasps down her belly
    band = np.where(notch, 0.0, step(1.172, 1.188, z))
    tone, metallic = surface.CHEST_TONES["dim"]
    colour = lay(colour, tone * surface.TINT, band)
    shade = orm.copy()
    shade[..., 0] = 0.85
    orm = lay(orm, shade, step(1.13, LINE - 0.004, z))
    shade = orm.copy()
    shade[..., 2] = metallic
    orm = lay(orm, shade, band)
    front = y > 0
    glow = lay(glow, (0, 0, 0), front * np.maximum(step(1.217, 1.229, z), step(1.211, 1.215, z) * (np.abs(x) < 0.051)))
    bumps = lay(bumps, (0.5, 0.5, 1.0), step(1.215, 1.245, z))
    for name, picture, is_colour in (("color", colour, True), ("orm", orm, False), ("glow", glow, True), ("normal", bumps, False)):
        surface.replaced(nodes["ruda_steel_" + name], picture.astype(np.float32), is_colour)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    opts = dict(zip(argv[::2], argv[1::2]))
    ruda = load("ruda")
    skeleton, body = ruda.read(opts["--from"])
    even_out(body, load("ruda_surface"))
    ruda.load("ruda_clips").author(skeleton)
    path = os.path.join(opts.get("--out", os.path.dirname(ruda.MODEL)), "ruda.glb")
    ruda.write(path)
    print("[ruda_belly] -> %s, %.1f MB" % (path, os.path.getsize(path) / 1e6))


if __name__ == "__main__":
    main()
