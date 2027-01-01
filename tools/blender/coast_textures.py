"""The ground textures of the second planet, the ashen coast, written as PNG into
mods/core/level/ashen_coast/textures/.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/coast_textures.py -- --out mods/core/level/ashen_coast/textures

Optional: `--preview-dir DIR` also writes a shaded, tiled preview of every set.

The planet's sets now come from tools/textures/ashen_coast.py: running this writes over them.

Only the sets that make this shore are made here; textures.json names them for the layers the terrain shader
knows, and what a planet does not bring (the ancients' slabs and plates, bone, the water) stays planet 1's.
The tools are level_textures.py's: everything is procedural, periodic and tiles exactly.

- grass  the dead sea bed: silt in ripples, broken shell in it;
- straw  salt: a cracked pale crust;
- mud    wet silt with films of water (also under weed and in craters);
- sand   black shingle;
- rock   wet slate in beds.
"""

import json
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import level_textures as lt  # noqa: E402

N = lt.N
DEFAULT_OUT = "mods/core/level/ashen_coast/textures"


def set_silt():
    """The bed of a sea that has gone: ripples left by the last water, shell grit, small stones."""
    v = np.arange(N)[:, None] / N
    u = np.arange(N)[None, :] / N
    warp = 0.9 * lt.fbm(3, 4, 7101) + 0.25 * lt.fbm(11, 3, 7102)
    phase = 2.0 * math.pi * (13.0 * v + 2.0 * u + warp)
    wave = 1.0 - np.abs(np.sin(phase * 0.5))  # sharp crests, broad troughs
    broken = lt.smoothstep(-0.35, 0.25, lt.fbm(6, 4, 7103))  # the ripples come and go
    fine = lt.fbm(90, 3, 7104)
    h = lt.unit(0.55 * wave * broken + 0.4 * lt.fbm(5, 5, 7105) + 0.07 * fine)
    c = lt.lerp(lt.col(0.15, 0.155, 0.165), lt.col(0.34, 0.34, 0.345), np.clip(h * 0.85 + 0.2 * lt.fbm(9, 4, 7106), 0, 1))
    g = lt.Ground(h, c, 0.02)
    g.stones(2600, 7107, (0.0015, 0.005), lt.col(0.3, 0.3, 0.32), lt.col(0.62, 0.6, 0.58), squash=(0.25, 0.5))
    g.stones(160, 7108, (0.003, 0.012), lt.col(0.08, 0.09, 0.11), lt.col(0.24, 0.25, 0.27))
    return lt.from_ground(g, 0.8, 0.65)


def set_salt():
    """A crust of salt, cracked into plates whose edges have risen."""
    f1, f2, nid = lt.worley(6, 7201)
    s1, s2, _ = lt.worley(19, 7202)
    edge = 1.0 - lt.smoothstep(0.01, 0.1, f2 - f1)
    small = (1.0 - lt.smoothstep(0.02, 0.12, s2 - s1)) * lt.smoothstep(-0.1, 0.35, lt.fbm(5, 3, 7203))
    grain = 0.6 * lt.fbm(200, 2, 7204) + 0.4 * np.random.RandomState(7205).uniform(-1, 1, (N, N))
    h = lt.unit(0.5 * edge + 0.2 * small + 0.3 * lt.fbm(6, 5, 7206) + 0.08 * nid + 0.03 * grain)
    c = lt.lerp(lt.col(0.27, 0.27, 0.285), lt.col(0.42, 0.42, 0.43), np.clip(0.5 + 0.5 * lt.fbm(7, 4, 7207) + 0.2 * nid, 0, 1))
    c = lt.lerp(c, lt.col(0.56, 0.56, 0.56), np.clip(edge * 0.7 + small * 0.15, 0, 1) * lt.smoothstep(-0.25, 0.35, lt.fbm(4, 4, 7208)))
    c = c * (1 + 0.1 * grain)[..., None]
    g = lt.Ground(h, c, 0.008)
    g.stones(700, 7209, (0.0015, 0.006), lt.col(0.1, 0.11, 0.13), lt.col(0.34, 0.34, 0.36))
    return lt.from_ground(g, 0.86, 0.6)


def set_wet_silt():
    """Black silt the water has only just left: films that mirror, runnels, a few stones."""
    h, c = lt.soil(7301, lt.col(0.1, 0.108, 0.125), lt.col(0.25, 0.26, 0.28), 14)
    low = 0.5 + 0.5 * lt.fbm(4, 4, 7302)
    runnel = 1.0 - np.abs(lt.afbm(5, 3, 4, 7303))
    wet = lt.smoothstep(0.52, 0.34, low + 0.25 * h - 0.12 - 0.12 * lt.smoothstep(0.85, 0.98, runnel))
    level = np.where(wet > 0, np.maximum(0.2, h * (1 - wet)), h)
    c = lt.lerp(c, lt.col(0.065, 0.08, 0.105), wet * 0.8)
    g = lt.Ground(level, c, 0.022)
    g.stones(520, 7304, (0.0025, 0.014), lt.col(0.08, 0.09, 0.11), lt.col(0.28, 0.29, 0.31), 1 - 0.8 * wet)
    g.blades(1200, 7305, (0.02, 0.07), (0.003, 0.006), lt.col(0.03, 0.05, 0.04), lt.col(0.11, 0.15, 0.11), 0.03, where=1 - wet)
    out = lt.from_ground(g, 0.7, 0.65)
    out["orm"][..., 1] = np.clip(0.66 - 0.56 * wet + 0.08 * lt.fbm(30, 2, 7306), 0.07, 1)
    return out


def set_shingle():
    """Black shingle, round stones ground by the sea that left."""
    grain = 0.6 * lt.fbm(300, 1, 7401) + 0.4 * np.random.RandomState(7402).uniform(-1, 1, (N, N))
    h = lt.unit(0.6 * lt.fbm(6, 6, 7403) + 0.07 * grain)
    c = lt.lerp(lt.col(0.08, 0.085, 0.1), lt.col(0.21, 0.215, 0.23), np.clip(h + 0.25 * lt.fbm(14, 3, 7404), 0, 1))
    g = lt.Ground(h, c, 0.02)
    g.stones(5200, 7405, (0.002, 0.008), lt.col(0.07, 0.075, 0.09), lt.col(0.34, 0.345, 0.36), squash=(0.35, 0.7))
    g.stones(900, 7406, (0.008, 0.022), lt.col(0.09, 0.095, 0.11), lt.col(0.38, 0.385, 0.4), squash=(0.3, 0.6))
    g.stones(260, 7407, (0.002, 0.005), lt.col(0.5, 0.49, 0.47), lt.col(0.7, 0.68, 0.64))
    out = lt.from_ground(g, 0.68, 0.75)
    return out


def set_slate():
    """Slate in beds: long level layers, broken edges, wet in the joints. No moss."""
    beds = lt.afbm(18, 3, 3, 7501)
    step = lt.afbm(9, 2, 2, 7502)
    big, edge_b, id_b = lt.facets(5, 7503, 0.9)
    mid, edge_m, id_m = lt.facets(17, 7504, 0.8)
    grain = 0.6 * lt.fbm(256, 2, 7505) + 0.4 * np.random.RandomState(7506).uniform(-1, 1, (N, N))
    crack = np.clip(lt.smoothstep(0.6, 0.95, edge_b) * lt.smoothstep(-0.1, 0.3, lt.fbm(5, 3, 7507)), 0, 1)
    joint = lt.smoothstep(0.88, 0.99, 1.0 - np.abs(beds)) * lt.smoothstep(-0.2, 0.3, lt.fbm(4, 3, 7513))
    h = lt.unit(0.5 * lt.blur(big, 2) + 0.3 * lt.blur(mid, 1) + 0.3 * step + 0.18 * beds + 0.3 * lt.fbm(20, 5, 7508)
                + 0.03 * grain - 0.2 * crack - 0.14 * joint)
    ridge = np.clip((h - lt.blur(h, 5)) * 9.0, 0, 1)
    hollow = np.clip((lt.blur(h, 12) - h) * 5.0, 0, 1)
    tone = 0.32 + 0.22 * id_b + 0.18 * (id_m - 0.5) + 0.35 * step + 0.3 * lt.fbm(24, 5, 7509)
    c = lt.lerp(lt.col(0.14, 0.15, 0.175), lt.col(0.34, 0.35, 0.38), np.clip(tone, 0, 1))
    c = lt.lerp(c, lt.col(0.26, 0.23, 0.3), 0.5 * lt.smoothstep(0.1, 0.45, lt.fbm(3, 6, 7510)))  # violet stains
    c = c * (0.9 + 0.2 * h + 0.11 * grain)[..., None]
    c = lt.lerp(c, lt.col(0.55, 0.56, 0.58), 0.45 * ridge * lt.smoothstep(-0.2, 0.4, lt.fbm(30, 3, 7511)))
    c = lt.lerp(c, lt.col(0.045, 0.05, 0.062), np.clip(0.55 * crack + 0.4 * joint + 0.3 * hollow, 0, 1))
    out = lt.finish(c, h, 0.62 + 0.12 * lt.fbm(24, 4, 7512) + 0.05 * grain, 28.0, 2.6, 7)
    out["height"] = h
    return out


SETS = {  # name in textures.json -> (maker, metres per tile, note)
    "grass": (set_silt, 3.2, "the dead sea bed: rippled silt with shell grit"),
    "straw": (set_salt, 3.0, "salt crust, cracked into plates"),
    "mud": (set_wet_silt, 3.4, "black silt, films of water"),
    "sand": (set_shingle, 2.4, "black shingle"),
    "rock": (set_slate, 6.0, "wet slate in beds"),
}
# Layers that take the files of a set made above: under weed and in craters lies the same black silt.
SHARED = {"moss": ("mud", 3.4), "ash": ("mud", 4.2)}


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
            lt.write_png(os.path.join(preview, "coast_%s.png" % name),
                         lt.to8(lt.shaded_preview(maps["albedo"][..., :3], maps["normal"], maps["orm"])))
    for name, (source, tile_m) in SHARED.items():
        manifest["sets"][name] = dict(manifest["sets"][source], tile_m=tile_m)
    with open(os.path.join(out, "textures.json"), "w") as fh:
        json.dump(manifest, fh, indent=2)
        fh.write("\n")
    print("[tex] %d sets -> %s" % (len(SETS), out))


if __name__ == "__main__":
    main()
