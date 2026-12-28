"""The ground textures of the Frozen Reach, written as PNG into mods/core/level/frozen_reach/textures/.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/frozen_textures.py -- --out mods/core/level/frozen_reach/textures

The tools are level_textures.py's: everything is procedural, periodic and tiles exactly. The first three layers take
the colour of the planet's ground (its atmosphere's meadow_*: the snow) and give it only their drawing; the others
are seen in their own colours.

- grass  snow laid in long ripples by the wind;
- straw  old snow with a crust broken into plates;
- moss   deep soft snow;
- mud    black ice, cracked far down;
- sand   frozen gravel with rime between the stones;
- ash    grey-blue snow trodden into the gravel;
- rock   grey-blue slate with rime on its ledges and ice in its seams;
- relic  what lies where the ancients paved their ways: big uneven flags of dark slate, snow in their joints.
"""

import json
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import level_textures as lt  # noqa: E402

N = lt.N
DEFAULT_OUT = "mods/core/level/frozen_reach/textures"


def grain(seed):
    return 0.6 * lt.fbm(256, 2, seed) + 0.4 * np.random.RandomState(seed + 1).uniform(-1, 1, (N, N))


def set_ripples():
    """Snow the wind has drawn into long low ripples."""
    v = np.arange(N)[:, None] / N
    u = np.arange(N)[None, :] / N
    warp = 0.8 * lt.fbm(3, 4, 8101) + 0.2 * lt.fbm(12, 3, 8102)
    phase = 2.0 * math.pi * (7.0 * v + 2.0 * u + warp)
    saw = np.mod(phase / (2.0 * math.pi), 1.0)
    wave = np.where(saw < 0.8, lt.smoothstep(0.0, 0.8, saw), 1.0 - lt.smoothstep(0.8, 1.0, saw))
    here = lt.smoothstep(-0.3, 0.3, lt.fbm(5, 4, 8103))
    fine = grain(8104)
    h = lt.unit(0.5 * wave * here + 0.45 * lt.fbm(5, 5, 8106) + 0.04 * fine)
    c = lt.lerp(lt.col(0.62, 0.66, 0.76), lt.col(0.9, 0.92, 0.98), np.clip(h * 0.9 + 0.15 * lt.fbm(9, 4, 8107), 0, 1))
    c = c * (1 + 0.05 * fine)[..., None]
    out = lt.finish(c, h, 0.78 + 0.1 * lt.fbm(30, 2, 8108) - 0.25 * lt.smoothstep(0.55, 0.95, fine), 10.0, 1.2, 9)
    out["height"] = h
    return out


def set_crust():
    """A crust of old snow broken into plates that have lifted at one edge."""
    f1, f2, nid = lt.worley(5, 8201)
    edge = 1.0 - lt.smoothstep(0.01, 0.09, f2 - f1)
    edge = edge * lt.smoothstep(-0.35, 0.2, lt.fbm(5, 3, 8202))
    fine = grain(8203)
    h = lt.unit(0.45 * nid + 0.4 * lt.fbm(6, 5, 8205) - 0.18 * edge + 0.04 * fine)
    c = lt.lerp(lt.col(0.66, 0.7, 0.8), lt.col(0.92, 0.94, 0.98), np.clip(0.3 + 0.6 * h + 0.25 * nid, 0, 1))
    c = lt.lerp(c, lt.col(0.5, 0.56, 0.72), edge * 0.35)
    c = c * (1 + 0.05 * fine)[..., None]
    out = lt.finish(c, h, 0.62 + 0.15 * lt.fbm(20, 3, 8206), 14.0, 1.8, 7)
    out["height"] = h
    return out


def set_soft():
    """Deep soft snow: low round heaps and nothing sharp."""
    h = lt.unit(0.7 * lt.blur(lt.fbm(5, 5, 8301), 3) + 0.3 * lt.fbm(16, 3, 8302))
    fine = grain(8303)
    c = lt.lerp(lt.col(0.66, 0.7, 0.8), lt.col(0.88, 0.9, 0.97), h) * (1 + 0.04 * fine)[..., None]
    out = lt.finish(c, h, 0.86 + 0.06 * fine, 8.0, 1.0, 9)
    out["height"] = h
    return out


def set_black_ice():
    """Ice so deep it is black, with cracks that run down into it and bubbles held where they rose."""
    f1, f2, _ = lt.worley(4, 8401)
    s1, s2, _ = lt.worley(13, 8402)
    deep = (1.0 - lt.smoothstep(0.004, 0.035, f2 - f1)) * lt.smoothstep(-0.3, 0.3, lt.fbm(4, 3, 8403))
    fine = (1.0 - lt.smoothstep(0.004, 0.025, s2 - s1)) * lt.smoothstep(0.05, 0.4, lt.fbm(6, 3, 8404))
    cloud = 0.5 + 0.5 * lt.fbm(4, 5, 8405)
    bubbles = lt.smoothstep(0.72, 0.9, lt.fbm(70, 2, 8406)) * lt.smoothstep(0.1, 0.4, lt.fbm(7, 3, 8407))
    c = lt.lerp(lt.col(0.025, 0.06, 0.14), lt.col(0.1, 0.2, 0.36), cloud * cloud)
    c = lt.lerp(c, lt.col(0.5, 0.66, 0.84), np.clip(deep * 0.6 + fine * 0.3 + bubbles * 0.35, 0, 1))
    h = np.clip(0.55 + 0.06 * lt.fbm(5, 4, 8408) - 0.06 * deep, 0, 1)
    rough = np.clip(0.07 + 0.12 * lt.smoothstep(0.55, 0.85, lt.fbm(6, 4, 8409) * 0.5 + 0.5) + 0.3 * deep, 0.05, 1)
    out = lt.finish(c, h, rough, 6.0, 0.6, 5)
    out["height"] = h
    return out


def set_gravel():
    """Frozen gravel: black stones with rime packed between them."""
    h = lt.unit(0.5 * lt.fbm(6, 5, 8501) + 0.06 * grain(8502))
    c = lt.lerp(lt.col(0.3, 0.36, 0.5), lt.col(0.56, 0.62, 0.76), np.clip(h + 0.2 * lt.fbm(14, 3, 8504), 0, 1))
    g = lt.Ground(h, c, 0.02)
    g.stones(3200, 8505, (0.002, 0.009), lt.col(0.05, 0.055, 0.075), lt.col(0.19, 0.2, 0.25), squash=(0.4, 0.75))
    g.stones(420, 8506, (0.009, 0.024), lt.col(0.04, 0.045, 0.065), lt.col(0.22, 0.235, 0.29), squash=(0.35, 0.65))
    return lt.from_ground(g, 0.7, 0.7)


def set_trodden():
    """Grey-blue snow ground into the gravel."""
    h = lt.unit(0.6 * lt.fbm(7, 6, 8601) + 0.05 * grain(8602))
    c = lt.lerp(lt.col(0.2, 0.24, 0.36), lt.col(0.42, 0.48, 0.64), np.clip(h + 0.2 * lt.fbm(18, 3, 8604), 0, 1))
    g = lt.Ground(h, c, 0.014)
    g.stones(900, 8605, (0.002, 0.008), lt.col(0.06, 0.065, 0.09), lt.col(0.24, 0.26, 0.33), squash=(0.3, 0.6))
    return lt.from_ground(g, 0.75, 0.6)


def set_rock():
    """Grey-blue slate split along slanting faces, rime on its ledges, ice in the seams."""
    big, edge_b, id_b = lt.facets(5, 8701, 1.0)
    mid, edge_m, id_m = lt.facets(15, 8702, 0.9)
    beds = lt.afbm(11, 3, 3, 8703)
    fine = grain(8704)
    seam = np.clip(lt.smoothstep(0.72, 0.97, edge_b) * lt.smoothstep(-0.2, 0.25, lt.fbm(5, 3, 8706)), 0, 1)
    h = lt.unit(0.35 * lt.blur(big, 2) + 0.3 * lt.blur(mid, 1) + 0.45 * beds + 0.2 * lt.fbm(20, 5, 8707)
                + 0.03 * fine - 0.2 * seam)
    ridge = np.clip((h - lt.blur(h, 5)) * 9.0, 0, 1)
    tone = 0.3 + 0.35 * id_b + 0.2 * (id_m - 0.5) + 0.25 * lt.fbm(24, 5, 8708)
    c = lt.lerp(lt.col(0.17, 0.19, 0.245), lt.col(0.34, 0.37, 0.45), np.clip(tone, 0, 1))
    c = c * (0.85 + 0.25 * h + 0.1 * fine)[..., None]
    c = lt.lerp(c, lt.col(0.42, 0.52, 0.68), seam * 0.3)
    c = lt.lerp(c, lt.col(0.72, 0.77, 0.87), 0.75 * ridge * lt.smoothstep(-0.1, 0.45, lt.fbm(26, 3, 8709)))
    rough = np.clip(0.6 + 0.12 * lt.fbm(24, 4, 8710) - 0.45 * seam, 0.08, 1)
    out = lt.finish(c, h, rough, 30.0, 2.6, 7)
    out["height"] = h
    return out


def set_flags():
    """The ancients' flags under the frost: big uneven stones of the towers' dark slate, snow packed into their joints
    and lying over some of them, a few split by the cold."""
    f1, f2, ids = lt.worley(3, 8801)
    ragged = 0.035 * lt.fbm(9, 3, 8802)
    joint = 1.0 - lt.smoothstep(0.02, 0.07, f2 - f1 + ragged)
    g1, g2, _ = lt.worley(7, 8803)
    crack = (1.0 - lt.smoothstep(0.004, 0.02, g2 - g1 + 0.4 * ragged)) * lt.smoothstep(0.0, 0.45, lt.fbm(5, 3, 8804))
    fine = grain(8805)
    snow = lt.smoothstep(-0.04, 0.36, lt.fbm(4, 5, 8806) + 0.16 * lt.fbm(16, 3, 8807))
    c = lt.lerp(lt.col(0.2, 0.235, 0.33), lt.col(0.34, 0.385, 0.5), ids)
    c = c * (1 + 0.2 * lt.fbm(7, 4, 8808) + 0.03 * fine)[..., None]
    c = lt.lerp(c, lt.col(0.55, 0.65, 0.82), crack * 0.55)
    c = lt.lerp(c, lt.col(0.62, 0.68, 0.8), joint * (0.55 + 0.45 * lt.smoothstep(-0.2, 0.3, lt.fbm(5, 3, 8810))))
    c = lt.lerp(c, lt.col(0.8, 0.84, 0.92), snow * 0.92)
    h = 0.62 + 0.09 * lt.fbm(6, 4, 8809) + 0.08 * (ids - 0.5) - 0.34 * joint - 0.08 * crack
    h = lt.unit(np.where(snow > 0.0, h + (0.7 - h) * snow, h))
    rough = np.clip(0.42 + 0.45 * np.maximum(snow, joint) + 0.08 * fine, 0.1, 1)
    out = lt.finish(c, h, rough, 6.0, 1.4, 7)
    out["height"] = h
    return out


SETS = {  # name in textures.json -> (maker, metres per tile, note)
    "grass": (set_ripples, 4.6, "snow in wind ripples"),
    "straw": (set_crust, 3.8, "old snow, its crust broken"),
    "moss": (set_soft, 4.0, "deep soft snow"),
    "mud": (set_black_ice, 5.5, "black ice"),
    "sand": (set_gravel, 2.6, "frozen gravel"),
    "ash": (set_trodden, 3.0, "snow trodden into gravel"),
    "rock": (set_rock, 6.5, "grey-blue slate, rime on its ledges"),
    "relic": (set_flags, 7.0, "the ancients' flags under the frost"),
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
            lt.write_png(os.path.join(preview, "frozen_%s.png" % name),
                         lt.to8(lt.shaded_preview(maps["albedo"][..., :3], maps["normal"], maps["orm"])))
    with open(os.path.join(out, "textures.json"), "w") as fh:
        json.dump(manifest, fh, indent=2)
        fh.write("\n")
    print("[tex] %d sets -> %s" % (len(SETS), out))


if __name__ == "__main__":
    main()
