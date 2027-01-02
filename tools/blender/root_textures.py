"""The wet and the bare earth of the planet of the great roots, written as PNG into mods/core/level/great_roots/textures/.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/root_textures.py

Optional: `--preview-dir DIR` also writes a shaded, tiled preview of every set.

The tools are level_textures.py's: everything is procedural, periodic and tiles exactly. Two layers of the terrain are
built here, and their entries in textures.json renewed:

- mud    black wet loam (also under weed and in craters);
- sand   dark crumbled earth.

The forest floor, the litter, the moss and the stone are painted by tools/textures/great_roots.py.
The bark of the roots and the trees is the tree kit's (tools/textures/trees.py).
"""

import json
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import level_textures as lt  # noqa: E402

N = lt.N
DEFAULT_OUT = "mods/core/level/great_roots"


def set_loam():
    """Black wet earth with films of water and small pale roots."""
    h, c = lt.soil(8301, lt.col(0.028, 0.034, 0.033), lt.col(0.1, 0.11, 0.1), 20)
    water = lt.smoothstep(0.42, 0.3, h)
    g = lt.Ground(h, c, 0.022)
    g.blades(900, 8302, (0.03, 0.09), (0.0016, 0.003), lt.col(0.14, 0.14, 0.12), lt.col(0.34, 0.33, 0.28), 0.1, 0.7)
    g.stones(220, 8303, (0.003, 0.012), lt.col(0.05, 0.06, 0.062), lt.col(0.18, 0.2, 0.2))
    out = lt.from_ground(g, 0.6, 0.6)
    out["orm"][..., 1] = np.clip(out["orm"][..., 1] - 0.45 * water, 0.08, 1.0)
    return out


def set_earth():
    """Dark crumbled earth."""
    h, c = lt.soil(8401, lt.col(0.06, 0.062, 0.058), lt.col(0.19, 0.18, 0.155))
    g = lt.Ground(h, c, 0.022)
    g.stones(900, 8402, (0.0015, 0.007), lt.col(0.1, 0.11, 0.11), lt.col(0.33, 0.34, 0.33))
    g.blades(1500, 8403, (0.02, 0.07), (0.0016, 0.003), lt.col(0.1, 0.09, 0.07), lt.col(0.28, 0.25, 0.18), 0.1, 0.8)
    return lt.from_ground(g, 0.9, 0.65)


# name of the set -> (maker, metres a tile covers, note)
SETS = {
    "mud": (set_loam, 3.4, "black wet loam"),
    "sand": (set_earth, 2.6, "dark crumbled earth"),
}
# Layers that are another set at another size.
SHARED = {"ash": ("mud", 4.2)}


def write(maps, out, name):
    height = maps.get("height")
    if height is None:
        height = lt.unit(lt.blur(maps["albedo"].mean(axis=-1), 2))
    # never 0: Godot's importer repaints the colour of fully transparent pixels
    albedo = np.concatenate([maps["albedo"], np.clip(height, 0.02, 1.0)[..., None]], -1)
    files = {}
    for key in ("albedo", "normal", "orm"):
        fname = "%s_%s.png" % (name, key)
        lt.write_png(os.path.join(out, fname), lt.to8(albedo if key == "albedo" else maps[key]))
        files[key] = fname
        across, inside = lt.seam_error(lt.to8(maps[key]) / 255.0)
        print("[tex] %-18s seam %.4f inside %.4f" % (fname, across, inside))
    return files


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    root = DEFAULT_OUT
    preview = None
    for i, a in enumerate(argv):
        if a == "--out":
            root = argv[i + 1]
        elif a == "--preview-dir":
            preview = argv[i + 1]
    out = os.path.join(root, "textures")
    for d in (out,) + ((preview,) if preview else ()):
        os.makedirs(d, exist_ok=True)
    with open(os.path.join(DEFAULT_OUT, "textures", "textures.json")) as fh:
        manifest = json.load(fh)
    for name, (make, tile_m, note) in SETS.items():
        maps = make()
        manifest["sets"][name] = dict(write(maps, out, name), tile_m=tile_m, note=note)
        if preview:
            lt.write_png(os.path.join(preview, "roots_%s.png" % name),
                         lt.to8(lt.shaded_preview(maps["albedo"][..., :3], maps["normal"], maps["orm"])))
    for name, (source, tile_m) in SHARED.items():
        manifest["sets"][name] = dict(manifest["sets"][source], tile_m=tile_m)
    with open(os.path.join(out, "textures.json"), "w") as fh:
        json.dump(manifest, fh, indent=2)
        fh.write("\n")
    print("[tex] %d sets -> %s" % (len(SETS), root))


if __name__ == "__main__":
    main()
