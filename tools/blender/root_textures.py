"""The textures of the planet of the great roots, written as PNG: the floor of the forest into
mods/core/level/great_roots/textures/ and the bark of the roots into mods/core/level/great_roots/bark/.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/root_textures.py

Optional: `--preview-dir DIR` also writes a shaded, tiled preview of every set.

The tools are level_textures.py's: everything is procedural, periodic and tiles exactly. The sets named for the
layers the terrain shader knows:

- grass  the forest floor: cushions of moss and the leaves lying in it;
- straw  litter: fallen leaves over thin root fibres;
- mud    black wet loam (also under weed and in craters);
- sand   dark crumbled earth;
- rock   old stone taken over by moss;
- moss   deep moss.

The bark is not a layer of the terrain: only root_bark.gdshader reads it (u goes round a root, v along it).
"""

import json
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import level_textures as lt  # noqa: E402

N = lt.N
DEFAULT_OUT = "mods/core/level/great_roots"


def set_floor():
    """Moss in cushions, with the leaves of the year before lying in it."""
    f1, _, nid = lt.worley(9, 8101)
    g1, _, _ = lt.worley(34, 8102)
    cushion = np.clip(1.0 - f1, 0, 1) ** 0.6 * (0.4 + 0.6 * nid)
    h = lt.unit(0.55 * cushion + 0.18 * (1 - np.clip(g1, 0, 1)) + 0.3 * lt.fbm(5, 4, 8103) + 0.04 * lt.fbm(150, 2, 8104))
    c = lt.lerp(lt.col(0.035, 0.055, 0.042), lt.col(0.14, 0.2, 0.13), np.clip(h * 1.1 - 0.1 + 0.2 * lt.fbm(9, 4, 8105), 0, 1))
    g = lt.Ground(h, c, 0.03)
    g.blades(17000, 8106, (0.006, 0.015), (0.0018, 0.0032), lt.col(0.05, 0.085, 0.06), lt.col(0.2, 0.3, 0.19), 0.6, 0.5)
    g.stones(1500, 8107, (0.004, 0.011), lt.col(0.075, 0.07, 0.05), lt.col(0.23, 0.2, 0.13), squash=(0.1, 0.2))
    g.blades(420, 8108, (0.05, 0.16), (0.003, 0.007), lt.col(0.07, 0.06, 0.048), lt.col(0.2, 0.17, 0.125), 0.2, 0.8)
    return lt.from_ground(g, 0.9, 0.7)


def set_litter():
    """Fallen leaves, gone dark and grey, over a net of root fibres."""
    h, c = lt.soil(8201, lt.col(0.05, 0.047, 0.042), lt.col(0.14, 0.13, 0.11))
    g = lt.Ground(h, c, 0.022)
    g.blades(2600, 8202, (0.05, 0.15), (0.0024, 0.006), lt.col(0.1, 0.085, 0.065), lt.col(0.3, 0.255, 0.19), 0.12, 0.9)
    g.stones(3400, 8203, (0.005, 0.014), lt.col(0.07, 0.075, 0.065), lt.col(0.26, 0.25, 0.19), squash=(0.08, 0.18))
    g.stones(120, 8204, (0.003, 0.01), lt.col(0.1, 0.11, 0.11), lt.col(0.27, 0.29, 0.29))
    return lt.from_ground(g, 0.92, 0.72)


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


def set_mossy_stone():
    """Old broken stone, moss in its joints and pale lichen on its faces."""
    f1, f2, nid = lt.worley(5, 8501)
    s1, s2, _ = lt.worley(17, 8502)
    joint = 1.0 - lt.smoothstep(0.02, 0.14, f2 - f1)
    small = (1.0 - lt.smoothstep(0.02, 0.1, s2 - s1)) * lt.smoothstep(-0.1, 0.35, lt.fbm(5, 3, 8503))
    h = lt.unit(0.5 * nid + 0.45 * lt.fbm(4, 6, 8504) - 0.6 * joint - 0.2 * small + 0.04 * lt.fbm(140, 2, 8505))
    c = lt.lerp(lt.col(0.13, 0.15, 0.155), lt.col(0.31, 0.33, 0.33), np.clip(h * 0.9 + 0.3 * lt.fbm(7, 5, 8506), 0, 1))
    moss = np.clip(joint * 0.8 + lt.smoothstep(0.05, 0.45, lt.fbm(4, 5, 8507)), 0, 1)
    green = lt.lerp(lt.col(0.045, 0.08, 0.055), lt.col(0.15, 0.23, 0.14), np.clip(0.5 + lt.fbm(60, 3, 8508), 0, 1))
    c = lt.lerp(c, green, moss * 0.9)
    lichen = lt.smoothstep(0.34, 0.5, lt.fbm(11, 4, 8509)) * (1 - moss)
    c = lt.lerp(c, lt.col(0.42, 0.47, 0.44), lichen * 0.7)
    return lt.finish(c, h, 0.85 - 0.1 * moss, 14.0)


def set_deep_moss():
    f1, _, nid = lt.worley(17, 8601)
    g1, _, _ = lt.worley(60, 8602)
    cushion = np.clip(1.0 - f1, 0, 1) ** 0.6 * (0.45 + 0.55 * nid)
    h = lt.unit(0.62 * cushion + 0.16 * (1 - np.clip(g1, 0, 1)) + 0.25 * lt.fbm(7, 4, 8603) + 0.05 * lt.fbm(170, 2, 8606))
    c = lt.lerp(lt.col(0.03, 0.055, 0.04), lt.col(0.13, 0.215, 0.125), np.clip(h * 1.1 - 0.1 + 0.2 * lt.fbm(9, 4, 8604), 0, 1))
    g = lt.Ground(h, c, 0.03)
    g.blades(24000, 8607, (0.006, 0.013), (0.0018, 0.003), lt.col(0.045, 0.08, 0.055), lt.col(0.22, 0.34, 0.2), 0.7, 0.5)
    return lt.from_ground(g, 0.88, 0.75)


def set_bark():
    """Old bark: long ridges that wander and part, deep cracks between, lichen here and there. u (across the image)
    goes round a root, v (down it) along it."""
    v = np.arange(N)[:, None] / N * np.ones((1, N))
    u = np.arange(N)[None, :] / N * np.ones((N, 1))
    warp = 0.55 * lt.fbm(3, 4, 8701) + 0.14 * lt.fbm(11, 3, 8702)
    wide = np.abs(np.sin(math.pi * (7.0 * u + 1.7 * warp))) ** 0.45  # broad ridges, narrow cracks
    fine = np.abs(np.sin(math.pi * (19.0 * u + 3.1 * warp + 0.5 * lt.fbm(7, 3, 8703)))) ** 0.6
    # Short cracks across the ridges: where a noise that runs across the image crosses zero, and only in places.
    across = 0.7 * lt.pnoise(22, 8704, 12) + 0.3 * lt.pnoise(61, 8713, 37)
    cut = lt.smoothstep(0.09, 0.0, np.abs(across)) * lt.smoothstep(0.1, 0.45, lt.fbm(9, 3, 8705))
    grain = 0.6 * lt.pnoise(24, 8706, 210) + 0.4 * lt.fbm(110, 2, 8707)
    h = lt.unit(0.62 * wide + 0.2 * fine - 0.14 * cut + 0.07 * grain + 0.28 * lt.fbm(5, 4, 8708))
    tone = np.clip(h * 1.05 - 0.05 + 0.22 * lt.fbm(6, 4, 8709), 0, 1)
    c = lt.lerp(lt.col(0.035, 0.035, 0.034), lt.col(0.34, 0.315, 0.275), tone)
    greyed = lt.smoothstep(0.0, 0.45, lt.fbm(4, 4, 8710)) * lt.smoothstep(0.45, 0.8, h)
    c = lt.lerp(c, lt.col(0.42, 0.44, 0.43), greyed * 0.6)
    mossy = lt.smoothstep(0.1, 0.45, lt.fbm(5, 5, 8711)) * lt.smoothstep(0.7, 0.35, h)
    green = lt.lerp(lt.col(0.04, 0.085, 0.055), lt.col(0.16, 0.27, 0.16), np.clip(0.5 + lt.fbm(70, 3, 8712), 0, 1))
    c = lt.lerp(c, green, mossy)
    return lt.finish(c, h, np.full((N, N), 0.88), 16.0, 3.0, 9)


# name of the set -> (maker, metres a tile covers, note)
SETS = {
    "grass": (set_floor, 3.4, "forest floor: cushions of moss and fallen leaves"),
    "straw": (set_litter, 3.0, "leaf litter over root fibres"),
    "mud": (set_loam, 3.4, "black wet loam"),
    "sand": (set_earth, 2.6, "dark crumbled earth"),
    "rock": (set_mossy_stone, 6.0, "old stone under moss and lichen"),
    "moss": (set_deep_moss, 3.0, "deep moss"),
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
    out, bark = os.path.join(root, "textures"), os.path.join(root, "bark")
    for d in (out, bark) + ((preview,) if preview else ()):
        os.makedirs(d, exist_ok=True)
    manifest = {
        "size": N,
        "convention": {
            "albedo": "sRGB colour; alpha: the height (0..1)",
            "normal": "tangent space, OpenGL (+Y, green up the image); flat is (128,128,255)",
            "orm": "linear data: R = ambient occlusion, G = roughness, B = metallic",
        },
        "sets": {},
    }
    made = dict({name: (spec[0], out) for name, spec in SETS.items()}, bark=(set_bark, bark))
    for name, (make, where) in made.items():
        maps = make()
        files = write(maps, where, name)
        if name in SETS:
            manifest["sets"][name] = dict(files, tile_m=SETS[name][1], note=SETS[name][2])
        if preview:
            lt.write_png(os.path.join(preview, "roots_%s.png" % name),
                         lt.to8(lt.shaded_preview(maps["albedo"][..., :3], maps["normal"], maps["orm"])))
    for name, (source, tile_m) in SHARED.items():
        manifest["sets"][name] = dict(manifest["sets"][source], tile_m=tile_m)
    with open(os.path.join(out, "textures.json"), "w") as fh:
        json.dump(manifest, fh, indent=2)
        fh.write("\n")
    os.remove(os.path.join(bark, "bark_orm.png"))
    print("[tex] %d sets -> %s" % (len(made), root))


if __name__ == "__main__":
    main()
