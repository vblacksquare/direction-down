"""The textures of the trees of the tree kit (tree_kit.py), shared by all planets, written as PNG into
mods/core/level/trees/. The game tints them per planet (mods/core/tree_view.gd). The bark is painted by
tools/textures/trees.py.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/tree_textures.py

- wood_albedo.png  256 x 512: the pale wood of a break, grain running along v.
- leaves.png       768 x 512, grey (the game colours it) with alpha, two parts side by side:
  u 0.000-0.667  a cluster of leaves (the cards of a crown),
  u 0.667-1.000  strands of hanging moss, hung from v = 0.

Wood tiles exactly; the noise is level_textures.py's, which is periodic.
"""

import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import level_textures as lt  # noqa: E402

N = lt.N
DEFAULT_OUT = "mods/core/level/trees"


def _grid():
    u = np.arange(N) / N
    return np.meshgrid(u, u)  # X (across), Y (down)


def _sample(field, u, v):
    """A periodic field read at (u, v), whole pixels."""
    return field[(v * N).astype(int) % N, (u * N).astype(int) % N]


def wood():
    X, Y = _grid()
    u = X + 0.03 * lt.pnoise(5, 9201, 4)
    grain = _sample(lt.pnoise(5, 9202, 40) * 0.6 + lt.pnoise(11, 9203, 110) * 0.4, u, Y)
    split = lt.smoothstep(0.1, 0.0, np.abs(_sample(lt.pnoise(6, 9204, 18), u, Y))) * lt.smoothstep(0.0, 0.4, lt.fbm(6, 3, 9205))
    c = lt.lerp(lt.col(0.34, 0.26, 0.175), lt.col(0.62, 0.52, 0.36), np.clip(0.55 + grain * 1.1 + 0.3 * lt.fbm(4, 4, 9206), 0, 1))
    c = lt.lerp(c, lt.col(0.14, 0.095, 0.065), split * 0.9)
    return np.clip(c, 0, 1)


def _leaf(tone, alpha, cx, cy, angle, length, width, shade, wrap):
    """One pointed leaf painted over what is there. `wrap`: it goes round the edges."""
    h, w = tone.shape
    r = int(length * 0.6) + 3
    ys, xs = np.mgrid[-r:r + 1, -r:r + 1]
    gx, gy = xs + int(cx) - cx, ys + int(cy) - cy
    ca, sa = math.cos(angle), math.sin(angle)
    a = (gx * ca + gy * sa) / (length * 0.5)  # along the leaf, -1..1
    b = (-gx * sa + gy * ca) / (width * 0.5)
    half = np.clip(1.0 - a * a, 0, 1) * (1.0 - 0.18 * a)  # broader near the stalk, pointed at the tip
    inside = np.clip((half - np.abs(b)) * width * 0.5 + 0.5, 0, 1) * (np.abs(a) < 1.0)
    paint = shade * (1.0 + 0.09 * np.sign(b) + 0.06 * a)  # one half in light, the tip lighter
    paint = paint * (1.0 - 0.06 * (np.abs(b) * width * 0.5 < 1.1) * (a < 0.75))  # midrib
    paint = paint * (1.0 - 0.16 * np.clip(1.0 - (half - np.abs(b)) * width * 0.5 / 2.2, 0, 1))  # its own dark rim
    yy, xx = ys + int(cy), xs + int(cx)
    if wrap:
        yy, xx = yy % h, xx % w
    keep = inside > 0.0
    if not wrap:
        keep &= (yy >= 0) & (yy < h) & (xx >= 0) & (xx < w)
    yy, xx, k, p = yy[keep], xx[keep], inside[keep], paint[keep]
    tone[yy, xx] = tone[yy, xx] * (1 - k) + np.clip(p, 0, 1) * k
    alpha[yy, xx] = np.maximum(alpha[yy, xx], k)


def leaf_cluster(seed=9301, size=512):
    """Leaves that spread from the middle of a sprig cluster: ragged at the rim, dense within."""
    rng = np.random.RandomState(seed)
    tone, alpha = np.full((size, size), 0.34), np.zeros((size, size))
    mid = size / 2
    count = 460
    for n in range(count):
        t = n / count  # the later lie on top and are lighter
        a = rng.uniform(0, 2 * math.pi)
        r = rng.uniform(0, 1) ** 0.62 * size * 0.425
        cx, cy = mid + math.cos(a) * r, mid + math.sin(a) * r * 0.92
        # The top of a cluster catches the light.
        lit = 0.4 + 0.28 * t + 0.24 * (mid - cy) / mid + rng.uniform(-0.06, 0.06)
        _leaf(tone, alpha, cx, cy, a + rng.uniform(-0.9, 0.9), rng.uniform(40, 62), rng.uniform(18, 27), lit, False)
    return tone, alpha


def moss_strands(seed=9303, width=256, height=512):
    """Beards of moss: wavy strands hung from the top, each thinning out to its end, small wisps along them."""
    rng = np.random.RandomState(seed)
    tone, alpha = np.full((height, width), 0.45), np.zeros((height, width))
    strands = 30
    for s in range(strands):
        x = rng.uniform(22, width - 22)
        long = height * rng.uniform(0.35, 0.97) * (1.0 - 0.35 * abs(x / width - 0.5) * 2)
        phase, sway = rng.uniform(0, 6.283), rng.uniform(3, 10)
        shade = rng.uniform(0.38, 0.8)
        steps = int(long / 5)
        for i in range(steps):
            t = i / max(steps - 1, 1)
            px = x + math.sin(phase + t * 7.0) * sway * t
            py = 4 + long * t
            thick = (1.0 - t) * 9.0 + 2.5
            _leaf(tone, alpha, px, py, math.pi / 2 + math.cos(phase + t * 7.0) * 0.4, 18.0, thick,
                  shade * (0.8 + 0.35 * t), False)
            if rng.uniform() < 0.55:
                side = rng.choice((-1.0, 1.0))
                _leaf(tone, alpha, px + side * thick * 0.7, py + 6, math.pi / 2 - side * rng.uniform(0.25, 0.8),
                      rng.uniform(12, 26) * (1.0 - 0.5 * t), rng.uniform(3, 5), shade * rng.uniform(0.85, 1.2), False)
    # Matted where they start.
    for n in range(70):
        _leaf(tone, alpha, rng.uniform(28, width - 28), rng.uniform(2, 34), rng.uniform(-0.4, 0.4) + math.pi / 2,
              rng.uniform(16, 38), rng.uniform(8, 14), rng.uniform(0.34, 0.66), False)
    return tone, alpha


def half_width(img):
    """N columns to N / 2: the tile is twice as long as it is wide, and its pixels square."""
    return 0.5 * (img[:, 0::2] + img[:, 1::2])


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = argv[argv.index("--out") + 1] if "--out" in argv else DEFAULT_OUT
    os.makedirs(out, exist_ok=True)

    def put(name, img):
        lt.write_png(os.path.join(out, name), lt.to8(img))
        print("[tree tex] %s %s" % (name, img.shape))

    put("wood_albedo.png", half_width(wood())[::2, ::2])

    atlas_t, atlas_a = np.full((512, 768), 0.4), np.zeros((512, 768))
    for (tone, alpha), x0 in ((leaf_cluster(), 0), (moss_strands(), 512)):
        atlas_t[:, x0:x0 + tone.shape[1]], atlas_a[:, x0:x0 + tone.shape[1]] = tone, alpha
    grey = np.repeat(atlas_t[..., None], 3, -1)
    # Never 0: Godot's importer repaints the colour of fully transparent pixels.
    put("leaves.png", np.concatenate([grey, np.clip(atlas_a, 0.004, 1.0)[..., None]], -1))


if __name__ == "__main__":
    main()
