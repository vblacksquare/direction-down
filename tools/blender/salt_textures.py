"""The bone of the great things in the Salt Waste, written as bone_*.png into mods/core/level/salt_waste/textures/.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/salt_textures.py -- --out mods/core/level/salt_waste/textures

Optional: `--preview-dir DIR` also writes a shaded, tiled preview.

The planet's ground and stone are drawn by tools/textures/salt_waste.py, and textures.json is kept by hand: this
script writes neither. The tools are level_textures.py's: everything is procedural, periodic and tiles exactly.
"""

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
    maps = set_bone()
    # never 0: Godot's importer repaints the colour of fully transparent pixels
    maps["albedo"] = np.concatenate([maps["albedo"], np.clip(maps["height"], 0.02, 1.0)[..., None]], -1)
    for key in ("albedo", "normal", "orm"):
        fname = "bone_%s.png" % key
        lt.write_png(os.path.join(out, fname), lt.to8(maps[key]))
        across, inside = lt.seam_error(lt.to8(maps[key]) / 255.0)
        print("[tex] %-16s seam %.4f inside %.4f" % (fname, across, inside))
    if preview:
        os.makedirs(preview, exist_ok=True)
        lt.write_png(os.path.join(preview, "salt_bone.png"),
                     lt.to8(lt.shaded_preview(maps["albedo"][..., :3], maps["normal"], maps["orm"])))


if __name__ == "__main__":
    main()
