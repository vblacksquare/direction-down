"""The ground textures of the Storm Roost, written as PNG into mods/core/level/storm_roost/textures/.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/storm_textures.py -- --out mods/core/level/storm_roost/textures

Optional: `--preview-dir DIR` also writes a shaded, tiled preview of every set.

The tools are level_textures.py's: everything is procedural, periodic and tiles exactly.

- rock   dark wet stone in beds, streaked white where something has roosted above;
- grass  the tops of the shelves: stone plates crusted with lichen, a few dead blades;
- straw  nest litter: twigs and down;
- moss   black wet moss;
- mud    wet grit with films of water (also in craters);
- sand   grit of stone, shell and small bone.
"""

import json
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import level_textures as lt  # noqa: E402

N = lt.N
DEFAULT_OUT = "mods/core/level/storm_roost/textures"


def grain_noise(seed):
    return 0.6 * lt.fbm(256, 2, seed) + 0.4 * np.random.RandomState(seed + 1).uniform(-1, 1, (N, N))


def set_rock():
    """Beds of dark stone, broken across, wet in the joints, with pale streaks of what ran down from the nests."""
    beds = lt.afbm(14, 3, 3, 9101)
    step = lt.afbm(7, 2, 2, 9102)
    big, edge_b, id_b = lt.facets(4, 9103, 1.0)
    mid, edge_m, id_m = lt.facets(13, 9104, 1.0)
    grain = grain_noise(9105)
    crack = np.clip(lt.smoothstep(0.55, 0.95, edge_b) * lt.smoothstep(-0.2, 0.25, lt.fbm(5, 3, 9107))
                    + 0.6 * lt.smoothstep(0.65, 0.95, edge_m) * lt.smoothstep(0.0, 0.35, lt.fbm(7, 3, 9108)), 0, 1)
    joint = lt.smoothstep(0.86, 0.99, 1.0 - np.abs(beds)) * lt.smoothstep(-0.25, 0.25, lt.fbm(4, 3, 9109))
    h = lt.unit(0.55 * lt.blur(big, 2) + 0.36 * lt.blur(mid, 1) + 0.3 * step + 0.16 * beds + 0.26 * lt.fbm(20, 5, 9110)
                + 0.03 * grain - 0.26 * crack - 0.18 * joint)
    ridge = np.clip((h - lt.blur(h, 5)) * 9.0, 0, 1)
    hollow = np.clip((lt.blur(h, 12) - h) * 5.0, 0, 1)
    tone = 0.3 + 0.24 * id_b + 0.18 * (id_m - 0.5) + 0.3 * step + 0.3 * lt.fbm(24, 5, 9111)
    c = lt.lerp(lt.col(0.11, 0.13, 0.17), lt.col(0.30, 0.33, 0.39), np.clip(tone, 0, 1))
    c = lt.lerp(c, lt.col(0.21, 0.19, 0.19), 0.4 * lt.smoothstep(0.1, 0.45, lt.fbm(3, 6, 9112)))  # rusty stains
    c = c * (0.9 + 0.2 * h + 0.11 * grain)[..., None]
    c = lt.lerp(c, lt.col(0.50, 0.54, 0.60), 0.42 * ridge * lt.smoothstep(-0.2, 0.4, lt.fbm(30, 3, 9113)))
    c = lt.lerp(c, lt.col(0.04, 0.05, 0.07), np.clip(0.7 * crack + 0.5 * joint + 0.35 * hollow, 0, 1))
    # White lime run down the face in a few places, never everywhere.
    streak = lt.smoothstep(0.34, 0.62, lt.afbm(3, 30, 4, 9114)) * lt.smoothstep(0.12, 0.45, lt.fbm(3, 3, 9115))
    c = lt.lerp(c, lt.col(0.58, 0.60, 0.62), 0.55 * streak * (0.7 + 0.3 * lt.fbm(60, 3, 9116)))
    out = lt.finish(c, h, 0.5 + 0.16 * lt.fbm(24, 4, 9117) + 0.3 * streak, 30.0, 2.7, 7)
    out["height"] = h
    return out


def set_crust():
    """The top of a shelf in the weather: broken plates of stone, crusts of pale lichen, grit in the joints."""
    big, edge_b, id_b = lt.facets(5, 9201, 0.5)
    mid, edge_m, id_m = lt.facets(14, 9202, 0.6)
    joint = lt.smoothstep(0.6, 0.97, edge_b) * lt.smoothstep(-0.35, 0.15, lt.fbm(6, 4, 9203))
    small = 0.6 * lt.smoothstep(0.7, 0.97, edge_m) * lt.smoothstep(0.0, 0.4, lt.fbm(5, 3, 9204))
    grain = grain_noise(9205)
    h = lt.unit(0.25 * lt.blur(big, 2) + 0.12 * mid + 0.35 * lt.fbm(6, 5, 9207) + 0.05 * grain - 0.35 * joint - 0.14 * small)
    tone = 0.5 + 0.5 * lt.fbm(7, 4, 9208) + 0.2 * (id_b - 0.5) + 0.12 * (id_m - 0.5)
    c = lt.lerp(lt.col(0.14, 0.16, 0.19), lt.col(0.32, 0.34, 0.37), np.clip(tone, 0, 1))
    c = c * (1 + 0.12 * grain)[..., None]
    c = lt.lerp(c, lt.col(0.05, 0.06, 0.07), np.clip(joint * 0.75 + small * 0.55, 0, 1))
    # Lichen: ragged crusts with a paler edge, grey-green, here and there a little ochre; most of the stone is bare.
    spread = lt.fbm(9, 6, 9209) + 0.25 * lt.fbm(70, 3, 9210)
    where = lt.smoothstep(-0.1, 0.3, lt.fbm(3, 3, 9216))
    crust = lt.smoothstep(0.2, 0.27, spread) * where
    rim = crust * lt.smoothstep(0.36, 0.26, spread)
    c = lt.lerp(c, lt.col(0.31, 0.36, 0.34), crust * 0.7)
    c = lt.lerp(c, lt.col(0.47, 0.52, 0.49), rim * 0.55)
    ochre = crust * lt.smoothstep(0.22, 0.4, lt.fbm(6, 4, 9217))
    c = lt.lerp(c, lt.col(0.40, 0.34, 0.21), ochre * 0.55)
    h = np.clip(h + 0.05 * crust, 0, 1)
    g = lt.Ground(h, c, 0.018)
    g.stones(900, 9211, (0.0015, 0.007), lt.col(0.10, 0.11, 0.14), lt.col(0.40, 0.42, 0.46), squash=(0.3, 0.6))
    g.stones(60, 9212, (0.008, 0.02), lt.col(0.12, 0.13, 0.16), lt.col(0.36, 0.38, 0.42), squash=(0.25, 0.5))
    g.blades(1700, 9213, (0.02, 0.06), (0.0018, 0.0034), lt.col(0.13, 0.12, 0.09), lt.col(0.44, 0.40, 0.29), 0.14,
             where=lt.smoothstep(0.1, 0.5, lt.fbm(5, 3, 9214)))
    out = lt.from_ground(g, 0.66, 0.6)
    wet = lt.smoothstep(0.05, -0.35, lt.fbm(5, 4, 9215))
    out["orm"][..., 1] = np.clip(out["orm"][..., 1] - 0.42 * wet, 0.12, 1)
    out["albedo"] = out["albedo"] * (1 - 0.22 * wet)[..., None]
    return out


def set_litter():
    """What is left round a nest: dry twigs laid every way, grey down, a scrap of shell."""
    h, c = lt.soil(9301, lt.col(0.07, 0.065, 0.062), lt.col(0.19, 0.175, 0.16))
    g = lt.Ground(h, c, 0.03)
    g.blades(1500, 9302, (0.07, 0.19), (0.004, 0.009), lt.col(0.10, 0.085, 0.07), lt.col(0.38, 0.33, 0.27), 0.05, 0.8)
    g.blades(4200, 9303, (0.04, 0.11), (0.0022, 0.0042), lt.col(0.14, 0.12, 0.10), lt.col(0.48, 0.43, 0.36), 0.1, 0.8, lift=0.004)
    g.blades(2600, 9304, (0.012, 0.028), (0.003, 0.006), lt.col(0.42, 0.45, 0.50), lt.col(0.80, 0.82, 0.86), 0.5, 0.9,
             lift=0.008, where=lt.smoothstep(0.0, 0.45, lt.fbm(5, 3, 9305)))
    g.stones(90, 9306, (0.003, 0.009), lt.col(0.52, 0.50, 0.44), lt.col(0.78, 0.75, 0.66), squash=(0.2, 0.4))
    return lt.from_ground(g, 0.9, 0.75)


def set_moss():
    """Black moss that drinks the rain."""
    f1, _, nid = lt.worley(15, 9401)
    cushion = np.clip(1.0 - f1, 0, 1) ** 0.6 * (0.45 + 0.55 * nid)
    h = lt.unit(0.6 * cushion + 0.25 * lt.fbm(7, 4, 9402) + 0.07 * lt.fbm(170, 2, 9403))
    c = lt.lerp(lt.col(0.035, 0.05, 0.05), lt.col(0.13, 0.19, 0.15), np.clip(h * 1.1 - 0.1 + 0.2 * lt.fbm(9, 4, 9404), 0, 1))
    g = lt.Ground(h, c, 0.028)
    g.blades(22000, 9405, (0.006, 0.013), (0.0018, 0.003), lt.col(0.04, 0.06, 0.055), lt.col(0.22, 0.30, 0.22), 0.7, 0.5)
    g.stones(120, 9406, (0.004, 0.02), lt.col(0.09, 0.11, 0.13), lt.col(0.28, 0.31, 0.36), squash=(0.3, 0.6))
    return lt.from_ground(g, 0.7, 0.75)


def set_wet_grit():
    """Dark grit with water standing in it."""
    h, c = lt.soil(9501, lt.col(0.07, 0.08, 0.10), lt.col(0.21, 0.23, 0.27), 16)
    low = 0.5 + 0.5 * lt.fbm(4, 4, 9502)
    wet = lt.smoothstep(0.52, 0.34, low + 0.25 * h - 0.12)
    level = np.where(wet > 0, np.maximum(0.2, h * (1 - wet)), h)
    c = lt.lerp(c, lt.col(0.05, 0.07, 0.11), wet * 0.8)
    g = lt.Ground(level, c, 0.022)
    g.stones(900, 9503, (0.0025, 0.016), lt.col(0.07, 0.08, 0.11), lt.col(0.30, 0.32, 0.37), 1 - 0.8 * wet)
    out = lt.from_ground(g, 0.7, 0.65)
    out["orm"][..., 1] = np.clip(0.6 - 0.52 * wet + 0.08 * lt.fbm(30, 2, 9504), 0.07, 1)
    return out


def set_grit():
    """Stone ground small, with shell and splinters of bone in it."""
    grain = grain_noise(9601)
    h = lt.unit(0.6 * lt.fbm(6, 6, 9603) + 0.07 * grain)
    c = lt.lerp(lt.col(0.12, 0.13, 0.16), lt.col(0.26, 0.27, 0.30), np.clip(h + 0.25 * lt.fbm(14, 3, 9604), 0, 1))
    g = lt.Ground(h, c, 0.018)
    g.stones(4800, 9605, (0.002, 0.009), lt.col(0.09, 0.10, 0.13), lt.col(0.36, 0.38, 0.43), squash=(0.35, 0.7))
    g.stones(420, 9606, (0.002, 0.007), lt.col(0.50, 0.48, 0.42), lt.col(0.74, 0.71, 0.62), squash=(0.2, 0.4))
    g.blades(260, 9607, (0.012, 0.035), (0.003, 0.005), lt.col(0.46, 0.44, 0.37), lt.col(0.72, 0.69, 0.58), 0.1)
    return lt.from_ground(g, 0.74, 0.75)


SETS = {  # name in textures.json -> (maker, metres per tile, note)
    "rock": (set_rock, 6.0, "dark wet stone in beds, streaked white"),
    "grass": (set_crust, 3.6, "stone plates crusted with lichen"),
    "straw": (set_litter, 3.0, "nest litter: twigs and down"),
    "moss": (set_moss, 3.0, "black wet moss"),
    "mud": (set_wet_grit, 3.2, "wet grit with films of water"),
    "sand": (set_grit, 2.4, "grit of stone, shell and bone"),
}
# "relic" is what the game lays down where it paves: here there is no paving, only the same lichened stone.
SHARED = {"ash": ("mud", 4.2), "relic": ("grass", 3.6)}


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = DEFAULT_OUT
    preview = None
    only = None
    for i, a in enumerate(argv):
        if a == "--out":
            out = argv[i + 1]
        elif a == "--preview-dir":
            preview = argv[i + 1]
        elif a == "--only":
            only = set(argv[i + 1].split(","))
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
        files = {key: "%s_%s.png" % (name, key) for key in ("albedo", "normal", "orm")}
        manifest["sets"][name] = dict(files, tile_m=tile_m, note=note)
        if only is not None and name not in only:
            continue
        maps = make()
        height = maps.get("height")
        if height is None:
            height = lt.unit(lt.blur(maps["albedo"].mean(axis=-1), 2))
        # never 0: Godot's importer repaints the colour of fully transparent pixels
        maps["albedo"] = np.concatenate([maps["albedo"], np.clip(height, 0.02, 1.0)[..., None]], -1)
        for key, fname in files.items():
            lt.write_png(os.path.join(out, fname), lt.to8(maps[key]))
            across, inside = lt.seam_error(lt.to8(maps[key]) / 255.0)
            print("[tex] %-16s seam %.4f inside %.4f" % (fname, across, inside))
        if preview:
            lt.write_png(os.path.join(preview, "storm_%s.png" % name),
                         lt.to8(lt.shaded_preview(maps["albedo"][..., :3], maps["normal"], maps["orm"])))
    for name, (source, tile_m) in SHARED.items():
        manifest["sets"][name] = dict(manifest["sets"][source], tile_m=tile_m)
    with open(os.path.join(out, "textures.json"), "w") as fh:
        json.dump(manifest, fh, indent=2)
        fh.write("\n")
    print("[tex] %d sets -> %s" % (len(SETS), out))


if __name__ == "__main__":
    main()
