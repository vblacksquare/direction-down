"""The ground textures of the Warm Mire, written as PNG into mods/core/level/warm_mire/textures/.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/mire_textures.py -- --out mods/core/level/warm_mire/textures

Optional: `--preview-dir DIR` also writes a shaded, tiled preview of every set.

The tools are level_textures.py's: everything is procedural, periodic and tiles exactly.

- grass  the peat turf of the paths: matted dead grass over black peat, small cushions of grey-green moss;
- straw  last year's sedge, trodden flat;
- mud    wet black peat with films of water and rotting stems;
- sand   the pale silt of the shores, cracked and soft;
- rock   dark stone furred with old moss.
"""

import json
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import level_textures as lt  # noqa: E402

N = lt.N
DEFAULT_OUT = "mods/core/level/warm_mire/textures"


def set_turf():
    """The paths: dead grass matted over peat, live shoots few, moss in cushions."""
    h, c = lt.soil(8101, lt.col(0.066, 0.06, 0.047), lt.col(0.18, 0.165, 0.125))
    f1, _, nid = lt.worley(11, 8102)
    cushion = np.clip(1.0 - f1, 0, 1) ** 0.7 * lt.smoothstep(0.45, 0.75, nid + 0.3 * lt.fbm(6, 3, 8103))
    h = lt.unit(h + 0.55 * cushion)
    c = lt.lerp(c, lt.col(0.165, 0.205, 0.14), np.clip(cushion * 1.4, 0, 1))
    g = lt.Ground(h, c, 0.022)
    g.stones(120, 8104, (0.002, 0.01), lt.col(0.085, 0.085, 0.075), lt.col(0.22, 0.215, 0.19))
    g.blades(12000, 8105, (0.035, 0.1), (0.0022, 0.0042), lt.col(0.13, 0.12, 0.08), lt.col(0.43, 0.4, 0.27), 0.12,
             where=1 - 0.7 * cushion)
    g.blades(3200, 8106, (0.02, 0.06), (0.0024, 0.0045), lt.col(0.065, 0.082, 0.055), lt.col(0.23, 0.29, 0.19), 0.3, lift=0.002)
    return lt.from_ground(g, 0.9, 0.7)


def set_sedge():
    """Last year's sedge, long and flat, lying one way like combed hair."""
    h, c = lt.soil(8201, lt.col(0.082, 0.076, 0.054), lt.col(0.21, 0.195, 0.14))
    g = lt.Ground(h, c, 0.018)
    rng = np.random.RandomState(8202)
    for n, tone in enumerate((0.75, 0.9, 1.05)):
        g.blades(2600, 8203 + n, (0.08, 0.2), (0.0025, 0.005), lt.col(0.17 * tone, 0.165 * tone, 0.11 * tone),
                 lt.col(0.48 * tone, 0.47 * tone, 0.34 * tone), 0.08 + 0.05 * float(rng.uniform()), curl=0.35, lift=0.001 * n)
    return lt.from_ground(g, 0.86, 0.65)


def set_peat():
    """Wet black peat the water has only just left: films that mirror, roots and rotting stems."""
    h, c = lt.soil(8301, lt.col(0.026, 0.024, 0.019), lt.col(0.095, 0.088, 0.068), 16)
    low = 0.5 + 0.5 * lt.fbm(5, 4, 8302)
    wet = lt.smoothstep(0.55, 0.34, low + 0.3 * h - 0.14)
    level = np.where(wet > 0, np.maximum(0.22, h * (1 - wet)), h)
    c = lt.lerp(c, lt.col(0.026, 0.022, 0.016), wet * 0.85)
    g = lt.Ground(level, c, 0.024)
    g.stones(90, 8303, (0.003, 0.012), lt.col(0.06, 0.05, 0.035), lt.col(0.17, 0.14, 0.1), 1 - 0.8 * wet)
    g.blades(1700, 8304, (0.03, 0.11), (0.003, 0.007), lt.col(0.048, 0.04, 0.025), lt.col(0.21, 0.19, 0.12), 0.04, curl=1.6,
             where=1 - 0.85 * wet)
    out = lt.from_ground(g, 0.72, 0.65)
    out["orm"][..., 1] = np.clip(0.68 - 0.6 * wet + 0.08 * lt.fbm(30, 2, 8305), 0.06, 1)
    return out


def set_silt():
    """Pale warm silt of the shores, broken into soft plates, trodden."""
    f1, f2, nid = lt.worley(7, 8401)
    edge = 1.0 - lt.smoothstep(0.01, 0.07, f2 - f1)
    soft = lt.smoothstep(-0.2, 0.35, lt.fbm(4, 4, 8402))
    grain = 0.6 * lt.fbm(220, 2, 8403) + 0.4 * np.random.RandomState(8404).uniform(-1, 1, (N, N))
    h = lt.unit(0.55 * lt.fbm(6, 5, 8405) + 0.1 * nid - 0.35 * edge * soft + 0.03 * grain)
    c = lt.lerp(lt.col(0.16, 0.145, 0.11), lt.col(0.34, 0.32, 0.25), np.clip(h * 0.9 + 0.25 * lt.fbm(9, 4, 8406), 0, 1))
    c = lt.lerp(c, lt.col(0.065, 0.06, 0.045), np.clip(edge * soft * 0.8, 0, 1))
    c = c * (1 + 0.09 * grain)[..., None]
    g = lt.Ground(h, c, 0.012)
    g.stones(900, 8407, (0.0015, 0.005), lt.col(0.1, 0.085, 0.06), lt.col(0.4, 0.35, 0.26), squash=(0.3, 0.6))
    g.blades(350, 8408, (0.02, 0.06), (0.002, 0.004), lt.col(0.11, 0.1, 0.065), lt.col(0.34, 0.31, 0.21), 0.03)
    return lt.from_ground(g, 0.82, 0.6)


def set_stone():
    """Old dark stone in blunt facets, moss lying in every hollow of it."""
    big, edge_b, id_b = lt.facets(5, 8501, 0.8)
    mid, edge_m, _ = lt.facets(15, 8502, 0.7)
    grain = 0.6 * lt.fbm(256, 2, 8503) + 0.4 * np.random.RandomState(8504).uniform(-1, 1, (N, N))
    crack = np.clip(lt.smoothstep(0.65, 0.95, edge_b) * lt.smoothstep(-0.1, 0.3, lt.fbm(5, 3, 8505)), 0, 1)
    h = lt.unit(0.5 * lt.blur(big, 2) + 0.28 * lt.blur(mid, 1) + 0.3 * lt.fbm(14, 5, 8506) + 0.03 * grain - 0.2 * crack)
    hollow = np.clip((lt.blur(h, 14) - h) * 6.0, 0, 1)
    ridge = np.clip((h - lt.blur(h, 5)) * 9.0, 0, 1)
    tone = np.clip(0.4 + 0.3 * id_b + 0.35 * lt.fbm(22, 5, 8507), 0, 1)
    c = lt.lerp(lt.col(0.11, 0.1, 0.085), lt.col(0.31, 0.29, 0.245), tone)
    c = lt.lerp(c, lt.col(0.47, 0.44, 0.36), 0.4 * ridge)
    cushion = np.clip(lt.smoothstep(0.02, 0.4, lt.fbm(6, 5, 8508) + 1.3 * hollow - 0.06) * (1 - ridge), 0, 1)
    fur = 0.6 * lt.fbm(150, 2, 8509) + 0.4 * lt.fbm(45, 3, 8510)
    moss = lt.lerp(lt.col(0.055, 0.075, 0.052), lt.col(0.19, 0.235, 0.16), np.clip(0.5 + fur + 0.25 * lt.fbm(8, 3, 8511), 0, 1))
    c = lt.lerp(c, moss, cushion)
    c = lt.lerp(c, lt.col(0.035, 0.03, 0.022), np.clip(0.55 * crack, 0, 1) * (1 - 0.6 * cushion))
    c = c * (0.92 + 0.16 * h + 0.1 * grain)[..., None]
    h = lt.unit(h + 0.12 * cushion * (1 + fur))
    out = lt.finish(c, h, 0.7 + 0.18 * cushion + 0.05 * grain, 26.0, 2.6, 7)
    out["height"] = h
    return out


SETS = {  # name in textures.json -> (maker, metres per tile, note)
    "grass": (set_turf, 3.0, "peat turf: matted dead grass, rusty moss"),
    "straw": (set_sedge, 3.2, "last year's sedge, lying flat"),
    "mud": (set_peat, 3.4, "wet black peat, films of water"),
    "sand": (set_silt, 2.8, "pale silt of the shores"),
    "rock": (set_stone, 5.0, "dark stone furred with moss"),
}
# Layers that take the files of a set made above.
SHARED = {"moss": ("grass", 4.1), "ash": ("mud", 4.2)}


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
            lt.write_png(os.path.join(preview, "mire_%s.png" % name),
                         lt.to8(lt.shaded_preview(maps["albedo"][..., :3], maps["normal"], maps["orm"])))
    for name, (source, tile_m) in SHARED.items():
        manifest["sets"][name] = dict(manifest["sets"][source], tile_m=tile_m)
    with open(os.path.join(out, "textures.json"), "w") as fh:
        json.dump(manifest, fh, indent=2)
        fh.write("\n")
    print("[tex] %d sets -> %s" % (len(SETS), out))


if __name__ == "__main__":
    main()
