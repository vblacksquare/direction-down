"""The textures of the trees of the tree kit (tree_kit.py), shared by all planets, written as PNG into
mods/core/level/trees/. The game tints them per planet (mods/core/tree_view.gd).

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/tree_textures.py

- bark_albedo.png / bark_normal.png  512 x 1024: 2 m round a trunk by 4 m along it. Long broken plates, deep furrows,
  fibres. Alpha of the albedo: the height, which the shader uses for moss and light in the cracks.
- wood_albedo.png  256 x 512: the pale wood of a break, grain running along v.
- leaves.png       768 x 512, grey (the game colours it) with alpha, two parts side by side:
  u 0.000-0.667  a cluster of leaves (the cards of a crown),
  u 0.667-1.000  strands of hanging moss, hung from v = 0.

Bark and wood tile exactly; the noise is level_textures.py's, which is periodic.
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


def _plates(u, v, cx, cy, seed, stretch=(1.25, 0.8)):
    """Periodic Voronoi on a grid of cx by cy cells, so the cells are as long as the tile makes them:
    distance to the nearest border (cells), id of the cell."""
    rng = np.random.RandomState(seed)
    jx, jy = rng.uniform(0.12, 0.88, (cy, cx)), rng.uniform(0.0, 1.0, (cy, cx))
    ids = rng.uniform(0.0, 1.0, (cy, cx))
    shift = rng.uniform(0.0, 1.0, cx)  # each column starts at its own height: no rows as in brickwork
    X, Y = (u % 1.0) * cx, (v % 1.0) * cy
    ci = np.floor(X).astype(int)
    f1, f2, nid = np.full(u.shape, 1e9), np.full(u.shape, 1e9), np.zeros(u.shape)
    for di in (-1, 0, 1):
        col = (ci + di) % cx
        rel = Y - shift[col]
        cj = np.floor(rel).astype(int)
        for dj in (-1, 0, 1):
            row = (cj + dj) % cy
            d = np.hypot((X - (ci + di + jx[row, col])) * stretch[0],
                         (rel - (cj + dj + jy[row, col])) * stretch[1])
            closer = d < f1
            f2 = np.where(closer, f1, np.minimum(f2, d))
            nid = np.where(closer, ids[row, col], nid)
            f1 = np.where(closer, d, f1)
    return f2 - f1, nid


def bark():
    X, Y = _grid()
    # The flow of the grain: everything below is read through the same bend, so plates and fibres run together.
    bend = lt.pnoise(6, 9101, 3) * 0.6 + lt.pnoise(14, 9102, 7) * 0.25
    u = X + 0.055 * bend + 0.014 * lt.pnoise(40, 9103, 20)
    v = Y + 0.03 * lt.pnoise(10, 9104, 8) + 0.006 * lt.pnoise(60, 9118, 40)
    # Long broken plates, each its own strip of wood: the furrows between them run mostly along the trunk.
    edge, nid = _plates(u, v, 6, 4, 9105, (1.25, 0.8))
    width = 0.11 + 0.08 * lt.fbm(8, 3, 9106)
    plate = lt.smoothstep(0.0, np.clip(width * 2.6, 0.08, 0.55), edge)  # 0 in a furrow, 1 on a plate
    deep = 1.0 - lt.smoothstep(0.0, np.clip(width * 0.75, 0.02, 0.22), edge)
    # The furrows that run along the trunk are deep and dark; the breaks across a plate are thinner and shallower.
    gx, gy = lt.blur(edge, 4) - np.roll(lt.blur(edge, 4), 2, 1), lt.blur(edge, 4) - np.roll(lt.blur(edge, 4), 2, 0)
    along = lt.blur(np.abs(gx) / (np.abs(gx) + np.abs(gy) + 1e-9), 5)
    weight = 0.5 + 0.5 * lt.smoothstep(0.2, 0.7, along)
    plate = 1.0 - (1.0 - plate) * weight
    deep = deep * lt.smoothstep(0.25, 0.75, along)
    # Fibres: short ridges along the trunk.
    fibre = _sample(lt.pnoise(30, 9107, 70) * 0.65 + lt.pnoise(60, 9108, 150) * 0.35, u, v)
    ridge = 1.0 - np.abs(_sample(lt.pnoise(11, 9109, 22), u, v)) * 1.8
    split = lt.smoothstep(0.86, 1.0, ridge) * lt.smoothstep(0.1, 0.4, lt.fbm(7, 3, 9110))  # splits within a plate
    h = 0.62 * plate + 0.16 * nid * plate + 0.08 * fibre * plate - 0.2 * split * plate + 0.16 * lt.fbm(9, 4, 9113)
    h = lt.unit(h)
    base = lt.lerp(lt.col(0.245, 0.198, 0.155), lt.col(0.36, 0.31, 0.245),
                   np.clip(nid * 0.9 + 0.5 * lt.fbm(5, 4, 9114), 0, 1))
    base = lt.lerp(base, lt.col(0.295, 0.305, 0.25), lt.smoothstep(0.05, 0.4, lt.fbm(3, 4, 9115)) * 0.65)  # greyer
    c = base * (1.0 + 0.11 * fibre[..., None]) * (1.0 + 0.16 * lt.fbm(16, 3, 9119)[..., None])
    c = lt.lerp(c, lt.col(0.15, 0.115, 0.09), split * 0.65)
    c = lt.lerp(c, lt.col(0.17, 0.135, 0.105), (1.0 - plate) * 0.8)
    c = lt.lerp(c, lt.col(0.095, 0.072, 0.058), deep * 0.85)
    # Painted light from the upper left: a lip on that side of every plate, shade under the other.
    soft = lt.blur(h, 3)
    slope = soft - np.roll(np.roll(soft, 8, 0), 5, 1)
    c = c + np.clip(slope, 0, 0.2)[..., None] * np.array([0.5, 0.45, 0.35]) - np.clip(-slope, 0, 0.3)[..., None] * 0.25
    lichen = lt.smoothstep(0.34, 0.5, lt.fbm(13, 4, 9116)) * plate * lt.smoothstep(0.0, 0.3, lt.fbm(4, 2, 9117))
    c = lt.lerp(c, lt.col(0.43, 0.46, 0.38), lichen * 0.6)
    return np.clip(c, 0, 1), h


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
    paint = shade * (1.0 + 0.16 * np.sign(b) + 0.1 * a)  # one half in light, the tip lighter
    paint = paint * (1.0 - 0.13 * (np.abs(b) * width * 0.5 < 1.1) * (a < 0.75))  # midrib
    paint = paint * (1.0 - 0.22 * np.clip(1.0 - (half - np.abs(b)) * width * 0.5 / 2.2, 0, 1))  # its own dark rim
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
    count = 280
    for n in range(count):
        t = n / count  # the later lie on top and are lighter
        a = rng.uniform(0, 2 * math.pi)
        r = rng.uniform(0, 1) ** 0.62 * size * 0.4
        cx, cy = mid + math.cos(a) * r, mid + math.sin(a) * r * 0.92
        # The top of a cluster catches the light.
        lit = 0.36 + 0.38 * t + 0.2 * (mid - cy) / mid + rng.uniform(-0.12, 0.12)
        _leaf(tone, alpha, cx, cy, a + rng.uniform(-0.9, 0.9), rng.uniform(54, 82), rng.uniform(24, 36), lit, False)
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

    colour, h = bark()
    colour, h = half_width(colour), half_width(h)
    put("bark_albedo.png", np.concatenate([colour, np.clip(h, 0.02, 1.0)[..., None]], -1))
    # Normals of the narrow image itself, so that a step across and a step down are the same length.
    soft = lt.blur(h, 1)
    dx = (np.roll(soft, -1, 1) - np.roll(soft, 1, 1)) * 0.5 * 9.0
    dy = (np.roll(soft, -1, 0) - np.roll(soft, 1, 0)) * 0.5 * 9.0
    n = np.stack([-dx, dy, np.ones_like(dx)], -1)  # +Y up the image
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    put("bark_normal.png", n * 0.5 + 0.5)
    put("wood_albedo.png", half_width(wood())[::2, ::2])

    atlas_t, atlas_a = np.full((512, 768), 0.4), np.zeros((512, 768))
    for (tone, alpha), x0 in ((leaf_cluster(), 0), (moss_strands(), 512)):
        atlas_t[:, x0:x0 + tone.shape[1]], atlas_a[:, x0:x0 + tone.shape[1]] = tone, alpha
    grey = np.repeat(atlas_t[..., None], 3, -1)
    # Never 0: Godot's importer repaints the colour of fully transparent pixels.
    put("leaves.png", np.concatenate([grey, np.clip(atlas_a, 0.004, 1.0)[..., None]], -1))


if __name__ == "__main__":
    main()
