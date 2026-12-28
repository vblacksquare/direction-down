"""The ground textures of the Salt Waste, written as PNG into mods/core/level/salt_waste/textures/.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/salt_textures.py -- --out mods/core/level/salt_waste/textures

Optional: `--preview-dir DIR` also writes a shaded, tiled preview of every set.

textures.json names the sets for the layers the terrain shader knows; what the planet does not bring (the
ancients' slabs and plates, bone, the water) stays planet 1's. The tools are level_textures.py's: everything is
procedural, periodic and tiles exactly.

The first three layers (grass, moss, straw) take their colour from the planet's air and only a part of their own
drawing, so the cracks of the crust are drawn hard and deep:

- grass  the crust: plates a few metres across, their edges risen and pale, dark in the split;
- moss   damp crust, small grey plates;
- straw  blistered white salt;
- mud    brine-soaked grey salt with films of water;
- sand   coarse salt grit;
- rock   salt rock in beds.
"""

import json
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import level_textures as lt  # noqa: E402

N = lt.N
DEFAULT_OUT = "mods/core/level/salt_waste/textures"


def _warped_worley(cells, seed, bend=0.22):
    """Worley cells whose edges are not straight: F2 - F1 (0 on an edge) and a value per cell."""
    rng = np.random.RandomState(seed)
    pts = rng.uniform(0.12, 0.88, (cells, cells, 2))
    ids = rng.uniform(0.0, 1.0, (cells, cells))
    u = np.arange(N) / N * cells
    X, Y = np.meshgrid(u, u)
    X = X + bend * lt.fbm(cells * 2, 3, seed + 1)
    Y = Y + bend * lt.fbm(cells * 2, 3, seed + 2)
    ci, cj = np.floor(X).astype(int), np.floor(Y).astype(int)
    f1 = np.full((N, N), 1e9)
    f2 = np.full((N, N), 1e9)
    nid = np.zeros((N, N))
    for dj in (-1, 0, 1):
        for di in (-1, 0, 1):
            ii, jj = (ci + di) % cells, (cj + dj) % cells
            d = np.hypot(X - (ci + di + pts[jj, ii, 0]), Y - (cj + dj + pts[jj, ii, 1]))
            closer = d < f1
            f2 = np.where(closer, f1, np.minimum(f2, d))
            nid = np.where(closer, ids[jj, ii], nid)
            f1 = np.where(closer, d, f1)
    return f2 - f1, f1, nid


def _grain(seed, period=200):
    return 0.6 * lt.fbm(period, 2, seed) + 0.4 * np.random.RandomState(seed + 1).uniform(-1, 1, (N, N))


def set_crust():
    """The floor of the sea: great plates of salt, each edge pushed up where they meet, a dark line in the split."""
    gap, f1, nid = _warped_worley(5, 8101, 0.2)
    split = 1.0 - lt.smoothstep(0.002, 0.014, gap)
    # A low broad lip, not a second line beside the split: seen along the ground two sharp ridges read as a hose.
    rim = 1.0 - lt.smoothstep(0.012, 0.11, gap)
    small_gap, _, _ = _warped_worley(17, 8105, 0.3)
    hair = (1.0 - lt.smoothstep(0.004, 0.035, small_gap)) * lt.smoothstep(-0.1, 0.45, lt.fbm(4, 3, 8107))
    grain = _grain(8109)
    pits = lt.fbm(48, 4, 8111)
    h = np.clip(0.5 + 0.075 * rim - 0.24 * split - 0.07 * hair + 0.05 * lt.fbm(5, 4, 8113) + 0.035 * pits
                + 0.012 * grain + 0.05 * (nid - 0.5), 0.0, 1.0)
    tone = 0.66 + 0.05 * lt.fbm(6, 4, 8115) + 0.09 * (nid - 0.5) + 0.035 * grain + 0.03 * pits
    c = lt.col(1.0, 1.0, 1.0) * np.clip(tone, 0, 1)[..., None]
    c = lt.lerp(c, lt.col(0.96, 0.955, 0.94), np.clip(rim * 0.45, 0, 1))
    c = lt.lerp(c, lt.col(0.2, 0.22, 0.27), np.clip(split * 0.92 + hair * 0.38, 0, 1))
    rough = 0.82 - 0.12 * rim + 0.08 * split
    out = lt.finish(c, lt.blur(h, 1), rough, 8.0, 2.2, 9)
    out["height"] = h
    return out


def set_damp():
    """Where brine lies under the skin: small grey plates, soft edged."""
    gap, f1, nid = _warped_worley(11, 8201, 0.3)
    split = 1.0 - lt.smoothstep(0.01, 0.08, gap)
    wet = lt.smoothstep(-0.05, 0.4, lt.fbm(4, 5, 8203))
    grain = _grain(8205)
    h = np.clip(0.55 - 0.25 * split + 0.1 * lt.fbm(8, 4, 8207) + 0.015 * grain + 0.04 * (nid - 0.5), 0, 1)
    tone = 0.6 + 0.12 * (nid - 0.5) + 0.06 * lt.fbm(9, 4, 8209) + 0.04 * grain - 0.22 * wet
    c = lt.col(0.96, 0.98, 1.03) * np.clip(tone, 0, 1)[..., None]
    c = lt.lerp(c, lt.col(0.3, 0.33, 0.39), np.clip(split * 0.8, 0, 1))
    out = lt.finish(c, lt.blur(h, 1), 0.8 - 0.45 * wet, 16.0, 2.2, 7)
    out["height"] = h
    return out


def set_blister():
    """Salt that has grown: round blisters and ridges, almost white."""
    f1, f2, nid = lt.worley(14, 8301)
    g1, g2, _ = lt.worley(41, 8303)
    dome = np.clip(1.0 - f1, 0, 1) ** 0.8
    crumbs = np.clip(1.0 - g1, 0, 1)
    grain = _grain(8305)
    h = lt.unit(0.5 * dome * (0.5 + nid) + 0.22 * crumbs + 0.3 * lt.fbm(7, 4, 8307) + 0.02 * grain)
    c = lt.lerp(lt.col(0.5, 0.52, 0.57), lt.col(0.97, 0.965, 0.95), np.clip(h * 1.15 + 0.1 * grain, 0, 1))
    out = lt.finish(c, h, 0.66 - 0.08 * crumbs, 18.0, 2.6, 7)
    out["height"] = h
    return out


def set_brine():
    """Grey salt that has not dried: films that mirror the sky, sharp little crystals at their edges."""
    h, c = lt.soil(8401, lt.col(0.36, 0.38, 0.42), lt.col(0.62, 0.63, 0.64), 14)
    low = 0.5 + 0.5 * lt.fbm(4, 4, 8402)
    wet = lt.smoothstep(0.54, 0.36, low + 0.2 * h - 0.1)
    level = np.where(wet > 0, np.maximum(0.2, h * (1 - wet)), h)
    c = lt.lerp(c, lt.col(0.26, 0.3, 0.37), wet * 0.85)
    g = lt.Ground(level, c, 0.016)
    g.stones(900, 8404, (0.002, 0.007), lt.col(0.66, 0.67, 0.68), lt.col(0.92, 0.91, 0.89), 1 - 0.85 * wet)
    out = lt.from_ground(g, 0.7, 0.5, 1.15)
    out["orm"][..., 1] = np.clip(0.66 - 0.5 * wet + 0.08 * lt.fbm(30, 2, 8406), 0.1, 1)
    return out


def set_grit():
    """Coarse salt: cubes and broken grains."""
    grain = _grain(8501, 300)
    h = lt.unit(0.6 * lt.fbm(6, 6, 8503) + 0.06 * grain)
    c = lt.lerp(lt.col(0.45, 0.45, 0.47), lt.col(0.6, 0.595, 0.585), np.clip(h + 0.2 * lt.fbm(14, 3, 8505), 0, 1))
    g = lt.Ground(h, c, 0.018)
    g.stones(5200, 8507, (0.002, 0.007), lt.col(0.48, 0.49, 0.52), lt.col(0.82, 0.81, 0.79), squash=(0.45, 0.8))
    g.stones(600, 8509, (0.007, 0.018), lt.col(0.55, 0.55, 0.57), lt.col(0.9, 0.89, 0.86), squash=(0.35, 0.65))
    return lt.from_ground(g, 0.66, 0.55, 1.12)


def set_beds():
    """Salt rock: beds of white and grey and a dirty ochre one over another, broken and pitted."""
    v = np.arange(N)[:, None] / N
    warp = 0.035 * lt.fbm(4, 4, 8601) + 0.012 * lt.fbm(17, 3, 8603)
    layer = v + warp
    tone = (0.55 * np.sin(2 * math.pi * 5 * layer) + 0.3 * np.sin(2 * math.pi * 13 * layer + 1.7)
            + 0.2 * np.sin(2 * math.pi * 29 * layer + 0.4))
    ledge = np.sin(2 * math.pi * 9 * layer + 0.9)
    big, edge_b, id_b = lt.facets(6, 8605, 0.9)
    mid, edge_m, id_m = lt.facets(19, 8607, 0.8)
    grain = _grain(8609, 256)
    crack = lt.smoothstep(0.55, 0.95, edge_b) * lt.smoothstep(-0.1, 0.3, lt.fbm(5, 3, 8611))
    h = lt.unit(0.35 * lt.blur(big, 2) + 0.22 * lt.blur(mid, 1) + 0.3 * lt.smoothstep(-0.2, 0.5, ledge)
                + 0.3 * lt.fbm(20, 5, 8613) + 0.025 * grain - 0.2 * crack)
    hollow = np.clip((lt.blur(h, 10) - h) * 5.0, 0, 1)
    ridge = np.clip((h - lt.blur(h, 5)) * 9.0, 0, 1)
    c = lt.lerp(lt.col(0.45, 0.47, 0.52), lt.col(0.8, 0.79, 0.77), np.clip(0.55 + 0.42 * tone + 0.14 * (id_b - 0.5), 0, 1))
    c = lt.lerp(c, lt.col(0.6, 0.52, 0.42), 0.6 * lt.smoothstep(0.35, 0.8, np.sin(2 * math.pi * 3 * layer + 2.4)))
    c = c * (0.92 + 0.13 * h + 0.07 * grain)[..., None]
    c = lt.lerp(c, lt.col(0.9, 0.89, 0.87), 0.55 * ridge)
    c = lt.lerp(c, lt.col(0.2, 0.22, 0.28), np.clip(0.65 * crack + 0.4 * hollow, 0, 1))
    out = lt.finish(c, h, 0.7 + 0.08 * lt.fbm(24, 4, 8615), 24.0, 2.6, 7)
    out["height"] = h
    return out


def set_bone():
    """The bone of the great things: bleached grey-white, pitted, split along the grain."""
    u = np.arange(N)[None, :] / N
    warp = 0.03 * lt.fbm(5, 4, 8701)
    grain = _grain(8703)
    pits = lt.smoothstep(0.25, 0.7, lt.fbm(40, 3, 8705))
    along = np.sin(2 * math.pi * 23 * (u + warp) + 3.0 * lt.fbm(7, 3, 8707))
    split, _, _ = _warped_worley(9, 8709, 0.35)
    crack = (1.0 - lt.smoothstep(0.004, 0.028, split)) * lt.smoothstep(-0.05, 0.4, lt.fbm(4, 3, 8711))
    h = np.clip(0.55 + 0.04 * along + 0.1 * lt.fbm(6, 4, 8713) - 0.18 * pits - 0.3 * crack + 0.02 * grain, 0.0, 1.0)
    tone = 0.74 + 0.07 * lt.fbm(5, 4, 8715) + 0.02 * along + 0.03 * grain
    c = lt.col(1.0, 1.0, 1.01) * np.clip(tone, 0, 1)[..., None]
    c = lt.lerp(c, lt.col(0.62, 0.6, 0.57), np.clip(0.5 * lt.smoothstep(0.0, 0.6, lt.fbm(3, 4, 8717)), 0, 1))
    c = lt.lerp(c, lt.col(0.34, 0.35, 0.39), np.clip(0.75 * crack + 0.45 * pits, 0, 1))
    out = lt.finish(c, lt.blur(h, 1), 0.72 + 0.1 * pits, 14.0, 2.2, 7)
    out["height"] = h
    return out


SETS = {  # name in textures.json -> (maker, metres per tile, note)
    "grass": (set_crust, 15.0, "the crust of the sea floor, cracked into plates"),
    "moss": (set_damp, 7.0, "damp crust, small grey plates"),
    "straw": (set_blister, 5.0, "blistered white salt"),
    "mud": (set_brine, 3.6, "brine-soaked salt, films of water"),
    "sand": (set_grit, 2.6, "coarse salt grit"),
    "rock": (set_beds, 7.0, "salt rock in beds"),
    "bone": (set_bone, 4.0, "bleached bone"),
}
# Layers that take the files of a set made above.
SHARED = {"ash": ("sand", 4.0)}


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
            lt.write_png(os.path.join(preview, "salt_%s.png" % name),
                         lt.to8(lt.shaded_preview(maps["albedo"][..., :3], maps["normal"], maps["orm"])))
    for name, (source, tile_m) in SHARED.items():
        manifest["sets"][name] = dict(manifest["sets"][source], tile_m=tile_m)
    with open(os.path.join(out, "textures.json"), "w") as fh:
        json.dump(manifest, fh, indent=2)
        fh.write("\n")
    print("[tex] %d sets -> %s" % (len(SETS), out))


if __name__ == "__main__":
    main()
