"""The ground textures of the Barren Fields, written as PNG into mods/core/level/barren_fields/textures/.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/barren_fields_textures.py

Optional: `--preview-dir DIR` also writes a shaded, tiled preview of every set. The tools are level_textures.py's:
everything is procedural, periodic and tiles exactly; what a planet does not bring stays planet 1's.

- grass  tilled soil: clods, small stones, a few straws of an old sowing;
- moss   the damp bottom of a furrow;
- straw  chaff and broken stalks trodden into the earth;
- mud    clay cracked into plates;
- sand   the dust of the tracks;
- relic  in the place of the ancients' slabs: hard bare earth, cracked;
- ash    what the burning left.
"""

import json
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import level_textures as lt  # noqa: E402

N = lt.N
DEFAULT_OUT = "mods/core/level/barren_fields/textures"


def clods(seed, dark, light, count, stones, straws, relief=0.018):
    """Turned earth: clods of several sizes, stones in it, what is left of straw."""
    h, c = lt.soil(seed, dark, light, count)
    g = lt.Ground(h, c, relief)
    g.stones(1500, seed + 1, (0.002, 0.009), dark, light, squash=(0.4, 0.8))
    if stones:
        g.stones(stones, seed + 2, (0.004, 0.016), lt.col(0.14, 0.13, 0.12), lt.col(0.36, 0.33, 0.29))
    if straws:
        g.blades(straws, seed + 3, (0.02, 0.09), (0.0015, 0.004), lt.col(0.2, 0.15, 0.08), lt.col(0.48, 0.39, 0.22), 0.02)
    return lt.from_ground(g, 0.9, 0.7)


def cracked(seed, dark, light, cells):
    """Earth dried hard: plates with their edges lifted, grit in the cracks."""
    f1, f2, nid = lt.worley(cells, seed)
    s1, s2, _ = lt.worley(cells * 3, seed + 1)
    edge = 1.0 - lt.smoothstep(0.015, 0.09, f2 - f1)
    small = (1.0 - lt.smoothstep(0.02, 0.1, s2 - s1)) * lt.smoothstep(-0.1, 0.35, lt.fbm(5, 3, seed + 2))
    grain = 0.6 * lt.fbm(180, 2, seed + 3) + 0.4 * np.random.RandomState(seed + 4).uniform(-1, 1, (N, N))
    h = lt.unit(0.3 * lt.fbm(6, 5, seed + 5) + 0.1 * nid + 0.05 * grain - 0.3 * edge - 0.1 * small)
    c = lt.lerp(dark, light, np.clip(0.5 + 0.55 * lt.fbm(7, 4, seed + 6) + 0.2 * nid, 0, 1))
    c = lt.lerp(c, dark * 0.45, np.clip(edge * 0.8 + small * 0.35, 0, 1))
    c = c * (1 + 0.14 * grain)[..., None]
    g = lt.Ground(h, c, 0.012)
    g.stones(900, seed + 7, (0.0015, 0.007), dark, light * 1.2)
    return lt.from_ground(g, 0.92, 0.7)


def dust(seed):
    """What the tracks are beaten into: fine, pale, small grit."""
    grain = 0.5 * lt.fbm(260, 1, seed) + 0.5 * np.random.RandomState(seed + 1).uniform(-1, 1, (N, N))
    h = lt.unit(0.6 * lt.fbm(5, 6, seed + 2) + 0.06 * grain)
    c = lt.lerp(lt.col(0.23, 0.2, 0.163), lt.col(0.42, 0.377, 0.31), np.clip(h + 0.2 * lt.fbm(12, 3, seed + 3), 0, 1))
    c = c * (1 + 0.1 * grain)[..., None]
    g = lt.Ground(h, c, 0.008)
    g.stones(2400, seed + 4, (0.0015, 0.006), lt.col(0.13, 0.11, 0.09), lt.col(0.42, 0.36, 0.29), squash=(0.35, 0.7))
    return lt.from_ground(g, 0.95, 0.6)


SETS = {  # name in textures.json -> (maker, metres per tile, note)
    "grass": (lambda: clods(8101, lt.col(0.085, 0.072, 0.06), lt.col(0.235, 0.2, 0.163), 24, 160, 260), 2.8, "tilled soil"),
    "moss": (lambda: clods(8201, lt.col(0.072, 0.061, 0.052), lt.col(0.18, 0.153, 0.127), 18, 60, 0, 0.022), 3.0,
             "the damp bottom of a furrow"),
    "straw": (lambda: clods(8301, lt.col(0.11, 0.095, 0.076), lt.col(0.29, 0.255, 0.2), 20, 80, 2600), 2.6,
              "chaff and broken stalks"),
    "mud": (lambda: cracked(8401, lt.col(0.105, 0.09, 0.075), lt.col(0.22, 0.188, 0.152), 7), 3.4, "clay cracked into plates"),
    "sand": (lambda: dust(8501), 2.4, "the dust of the tracks"),
    "relic": (lambda: cracked(8601, lt.col(0.13, 0.11, 0.09), lt.col(0.28, 0.24, 0.193), 4), 5.0, "hard bare earth"),
    "ash": (lambda: clods(8701, lt.col(0.05, 0.048, 0.046), lt.col(0.2, 0.19, 0.18), 30, 40, 120, 0.012), 3.6,
            "what the burning left"),
}


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = DEFAULT_OUT
    preview = None
    for i, a in enumerate(argv):
        if a == "--out":
            out = argv[i + 1]
        elif a == "--preview-dir":
            preview = argv[i + 1]
    os.makedirs(out, exist_ok=True)
    if preview:
        os.makedirs(preview, exist_ok=True)
    manifest = {
        "size": N,
        "convention": {
            "albedo": "sRGB colour; alpha: the height (0..1)",
            "normal": "tangent space, OpenGL (+Y, green up the image); flat is (128,128,255)",
            "orm": "linear data: R = ambient occlusion, G = roughness, B = metallic",
        },
        "sets": {},
    }
    for name, (make, tile_m, note) in SETS.items():
        maps = make()
        height = maps.get("height")
        if height is None:
            height = lt.unit(lt.blur(maps["albedo"].mean(axis=-1), 2))
        # never 0: Godot's importer repaints the colour of fully transparent pixels
        maps["albedo"] = np.concatenate([maps["albedo"], np.clip(height, 0.02, 1.0)[..., None]], -1)
        files = {}
        for key in ("albedo", "normal", "orm"):
            fname = "%s_%s.png" % (name, key)
            lt.write_png(os.path.join(out, fname), lt.to8(maps[key]))
            files[key] = fname
            across, inside = lt.seam_error(lt.to8(maps[key]) / 255.0)
            print("[tex] %-16s seam %.4f inside %.4f" % (fname, across, inside))
        manifest["sets"][name] = dict(files, tile_m=tile_m, note=note)
        if preview:
            lt.write_png(os.path.join(preview, "barren_%s.png" % name),
                         lt.to8(lt.shaded_preview(maps["albedo"][..., :3], maps["normal"], maps["orm"])))
    with open(os.path.join(out, "textures.json"), "w") as fh:
        json.dump(manifest, fh, indent=2)
        fh.write("\n")
    print("[tex] %d sets -> %s" % (len(SETS), out))


if __name__ == "__main__":
    main()
