"""Lays an item's picture back on the clay modelled over it (clay.py): every spot of the surface takes the colour the picture has
there; what the picture does not show takes it from the same spot mirrored, and what is left from its nearest painted
neighbours. One tile of the atlas an item; its alpha is how much the spot glows.
"""
import math

import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector, kdtree

from clay import SIZE, Icon, edt, gauss, inside, look


def turn(yaw, pitch, roll=0.0):
    """How the picture sees the model: turned round its up by yaw, nodded toward the viewer by pitch, then tilted. Degrees;
    rows of a matrix for (x, out, up)."""
    a, b, c = (math.radians(v) for v in (yaw, pitch, roll))
    ry = np.array([[math.cos(a), math.sin(a), 0], [-math.sin(a), math.cos(a), 0], [0, 0, 1.0]])
    rx = np.array([[1.0, 0, 0], [0, math.cos(b), math.sin(b)], [0, -math.sin(b), math.cos(b)]])
    rz = np.array([[math.cos(c), 0, math.sin(c)], [0, 1.0, 0], [-math.sin(c), 0, math.cos(c)]])
    return rz @ rx @ ry


class View:
    """Model space to the picture: px = 128 + (R p) x * zoom + dx, and the depth toward the viewer. persp: how much nearer
    things grow, per pixel of depth."""

    def __init__(self, yaw=0.0, pitch=0.0, roll=0.0, zoom=1.0, dx=0.0, dy=0.0, persp=0.0):
        self.v = [yaw, pitch, roll, zoom, dx, dy, persp]

    def __call__(self, p):
        yaw, pitch, roll, zoom, dx, dy, persp = self.v
        q = p @ turn(yaw, pitch, roll).T
        k = zoom / np.maximum(1.0 - persp * q[:, 1], 0.3)
        return np.stack([128.0 + q[:, 0] * k + dx, 128.0 - q[:, 2] * k + dy, q[:, 1]], 1)

    def ways(self, n):
        return (n @ turn(*self.v[:3]).T)[:, 1]


def splat(px, n):
    """Which cells of an n-square cover of the picture these points fill."""
    out = np.zeros((n, n), bool)
    i = np.clip((px[:, 0] * n / SIZE).astype(int), 0, n - 1)
    j = np.clip((px[:, 1] * n / SIZE).astype(int), 0, n - 1)
    out[j, i] = True
    return out


def fit(points, view, solid, reach=(12, 12, 8, 0.12, 14, 14, 0.0), rounds=700, seed=3):
    """The view nearest to `view` under which the model covers what the picture covers. points: all over the model."""
    n = 80
    want = solid.reshape(SIZE, SIZE)[: SIZE, : SIZE]
    s = np.linspace(0, SIZE - 1, n).astype(int)
    want = want[np.ix_(s, s)]
    rng = np.random.default_rng(seed)
    points = points[rng.permutation(len(points))[:14000]]

    def close(m):  # a point misses cells now and then
        g = m.copy()
        g[1:-1, 1:-1] |= (m[:-2, 1:-1] & m[2:, 1:-1]) | (m[1:-1, :-2] & m[1:-1, 2:])
        return g

    def score(v):
        got = close(splat(View(*v)(points), n))
        return (got & want).sum() / max((got | want).sum(), 1)
    best, top = list(view.v), score(view.v)
    first = top
    size = np.array(reach, float)
    for k in range(rounds):
        way = rng.normal(size=7) * size * (0.5 if k < rounds // 3 else 0.2 if k < rounds * 2 // 3 else 0.06)
        way[rng.random(7) < 0.45] = 0.0
        v = [a + b for a, b in zip(best, way)]
        if any(abs(a - b) > r * 1.5 for a, b, r in zip(v, view.v, np.maximum(reach, 1e-9))):
            continue
        got = score(v)
        if got > top:
            best, top = v, got
    print("[fit] covered %.2f -> %.2f  yaw %.1f pitch %.1f roll %.1f zoom %.3f at %.1f %.1f persp %.5f" % (first, top, *best))
    return View(*best)


def raster(tri, n, z=None):
    """Triangles (k, 3, 2) in pixels on an n-square: the triangle at every pixel (-1: none) and where in it. With z, of
    several the one with the greatest."""
    who = np.full((n, n), -1, np.int32)
    bary = np.zeros((n, n, 3), np.float32)
    deep = np.full((n, n), -1e9, np.float32)
    lo = np.floor(tri.min(axis=1) - 0.5).astype(int)
    hi = np.ceil(tri.max(axis=1) + 0.5).astype(int)
    for k in range(len(tri)):
        x0, y0 = max(lo[k, 0], 0), max(lo[k, 1], 0)
        x1, y1 = min(hi[k, 0], n - 1), min(hi[k, 1], n - 1)
        if x1 < x0 or y1 < y0:
            continue
        a, b, c = tri[k]
        area = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
        if abs(area) < 1e-9:
            continue
        x = np.arange(x0, x1 + 1) + 0.5
        y = np.arange(y0, y1 + 1)[:, None] + 0.5
        w1 = ((x - a[0]) * (c[1] - a[1]) - (y - a[1]) * (c[0] - a[0])) / area
        w2 = ((b[0] - a[0]) * (y - a[1]) - (b[1] - a[1]) * (x - a[0])) / area
        w0 = 1.0 - w1 - w2
        ok = (w0 >= -1e-4) & (w1 >= -1e-4) & (w2 >= -1e-4)
        if z is not None:
            d = w0 * z[k, 0] + w1 * z[k, 1] + w2 * z[k, 2]
            ok &= d > deep[y0:y1 + 1, x0:x1 + 1]
        if ok.any():
            who[y0:y1 + 1, x0:x1 + 1][ok] = k
            bary[y0:y1 + 1, x0:x1 + 1][ok] = np.stack([w0, w1, w2], -1)[ok]
            if z is not None:
                deep[y0:y1 + 1, x0:x1 + 1][ok] = d[ok]
    return who, bary, deep


def lay(points, tris, normals, uv, view, icon, mirrors, tile, glow=(), keep=0.22, swatches=(), wear=(), relief=0.0):
    """The tile: (tile, tile, 4), sRGB, the first row on top. points in model pixels; normals and uv at every corner of the
    triangles; mirrors: functions that take points and normals to where the same surface may be seen; swatches: [(which
    triangles, (px, py) of the middle of a plain patch of the picture, its half size[, the picture of another item])]; wear: [(which triangles, Clay.worn)], for the
    dark of hollows and the light of worn edges, as strong as `relief`."""
    who, bary, _ = raster(uv * tile, tile)
    here = who >= 0
    k, w = who[here], bary[here]
    p = np.einsum("ij,ijk->ik", w, points[tris[k]])
    n = np.einsum("ij,ijk->ik", w, normals[k])
    n /= np.maximum(np.linalg.norm(n, axis=1), 1e-6)[:, None]
    # What of the model the picture sees: the depth nearest to the viewer.
    fine = 3
    seen = view(points)
    _, _, deep = raster(seen[tris][:, :, :2] * fine, SIZE * fine, seen[tris][:, :, 2])
    picture = icon.paint()
    solid = np.where(icon.solid, 1.0, 0.0)
    out = np.zeros((len(p), 3))
    best = np.zeros(len(p))
    shine = np.zeros(len(p))
    lamps = [(inside(poly).astype(float), s, least) for poly, s, least in glow]
    for turn_no, m in enumerate(mirrors):
        q, qn = m(p, n)
        at = view(q)
        easy = np.linalg.norm(qn, axis=1) > 1.5  # loose()
        face = view.ways(np.where(easy[:, None], qn / 2.0, qn))
        i = np.clip((at[:, 0] * fine).astype(int), 0, SIZE * fine - 1)
        j = np.clip((at[:, 1] * fine).astype(int), 0, SIZE * fine - 1)
        front = (np.abs(deep[j, i] - at[:, 2]) < 3.5 + 3.0 * (1.0 - np.clip(face, 0, 1))) | (q[:, 1] > FRONT / 2) | easy
        ok = front & (face > keep) & (look(solid, at[:, 0], at[:, 1]) > 0.4)
        worth = np.where(ok, np.clip(face, 0, 1) + (1.0 if turn_no == 0 else 0.0), 0.0)
        new = worth > best
        c = sample(picture, at[new])
        out[new] = c
        shine[new] = 0.0
        for lamp, s, least in lamps:
            on = look(lamp, at[new, 0], at[new, 1]) * np.clip((c.max(axis=1) - least) / 0.2, 0, 1)
            shine[new] = np.maximum(shine[new], on * s)
        best[new] = worth[new]
    for which, spot, half, *other in swatches:
        patch = Icon(other[0]).paint() if other else picture
        mine = np.isin(k, which)
        a = np.abs(((p[mine] @ np.array([[1, 0.37], [0.61, 0.2], [0.13, 1.0]])) / (2 * half)) % 2 - 1) * 2 - 1
        c = sample(patch, np.array(spot, float) + a * half)
        out[mine], best[mine], shine[mine] = c, 1.0, 0.0
    ghostly = any(lamp.mean() > 0.9 for lamp, _, _ in lamps)  # it glows all over, on the hidden sides too
    left = best <= 0
    if left.any() and (~left).any():
        have = np.nonzero(~left)[0]
        have = have[np.random.default_rng(1).permutation(len(have))[:9000]]
        tree = kdtree.KDTree(len(have))
        for i, h in enumerate(have):
            tree.insert(Vector(p[h]) + Vector(n[h]) * 9.0, i)
        tree.balance()
        for i in np.nonzero(left)[0]:
            near = tree.find_n(Vector(p[i]) + Vector(n[i]) * 9.0, 18)
            ws = np.array([1.0 / (d + 2.0) ** 2 for _, _, d in near])
            of = have[[e for _, e, _ in near]]
            out[i] = (out[of] * ws[:, None]).sum(axis=0) / ws.sum()
            if ghostly:
                shine[i] = (shine[of] * ws).sum() / ws.sum()
    print("[paint] %d%% from the picture, %d%% mirrored or a patch, %d%% guessed" % (
        100 * np.mean(best > 1), 100 * np.mean((best > 0) & (best <= 1)), 100 * np.mean(left)))
    for which, worn in wear:
        mine = np.isin(k, which)
        w = worn(p[mine])[:, None] * relief
        c = out[mine]
        dark, light = np.clip(-w - 0.08, 0, 1), np.clip(w - 0.12, 0, 1)
        out[mine] = np.clip(c * (1 - 0.72 * dark) + light * (0.16 + 0.35 * c), 0, 1)
    img = np.zeros((tile, tile, 4), np.float32)
    img[here, :3] = out
    img[here, 3] = shine
    # Past the seams, so that no neighbour shines through from afar.
    have = here.copy()
    for _ in range(6):
        total, count = np.zeros_like(img), np.zeros((tile, tile, 1), np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (-1, -1), (1, -1), (-1, 1)):
            a = np.roll(np.where(have[..., None], img, 0), (dy, dx), (0, 1))
            total += a
            count += np.roll(have, (dy, dx), (0, 1))[..., None]
        new = ~have & (count[..., 0] > 0)
        img[new] = (total / np.maximum(count, 1))[new]
        have |= new
    mean = img[here].mean(axis=0) if here.any() else 0
    img[~have, :3] = mean[:3]
    return img


def sample(img, at):
    """Colours between the pixels of a picture, at = (px, py)."""
    x = np.clip(at[:, 0] - 0.5, 0, img.shape[1] - 1.001)
    y = np.clip(at[:, 1] - 0.5, 0, img.shape[0] - 1.001)
    i, j = np.floor(x).astype(int), np.floor(y).astype(int)
    u, v = (x - i)[:, None], (y - j)[:, None]
    return (img[j, i] * (1 - u) + img[j, i + 1] * u) * (1 - v) + (img[j + 1, i] * (1 - u) + img[j + 1, i + 1] * u) * v


def mirrored(axis, at=0.0):
    """A mirror across a plane of the model: axis 0 swaps left for right, 1 front for back, 2 top for bottom."""
    def go(p, n):
        p, n = p.copy(), n.copy()
        p[:, axis] = 2 * at - p[:, axis]
        n[:, axis] *= -1
        return p, n
    return go


def spun_round(at, axis, degrees):
    """A turn about an axis, for what looks the same from several sides."""
    m = np.array(Matrix.Rotation(math.radians(degrees), 3, Vector(axis)))
    at = np.asarray(at, float)

    def go(p, n):
        return (p - at) @ m.T + at, n @ m.T
    return go


def same(p, n):
    return p, n


FRONT = 10000.0


def behind(p, n):
    """The far side of a thing seen straight from the front takes what is drawn right before it, however thick the thing is."""
    p, n = p.copy(), n.copy()
    p[:, 1] = np.where(n[:, 1] < 0, FRONT, p[:, 1])
    n[:, 1] = np.abs(n[:, 1])
    return p, n


def both(a, b):
    def go(p, n):
        return b(*a(p, n))
    return go


def where(way, good):
    """The mirror only for what lands on points of the model where good(points) holds: so a face is not painted on the nape."""
    def go(p, n):
        q, m = way(p, n)
        return q, np.where(good(q)[:, None], m, 0.0)  # what has no way to face is not seen
    return go


def loose(way):
    """The mirror for bumpy ground: it takes the colour though the bumps there are other ones. Only for what nothing hides."""
    def go(p, n):
        q, m = way(p, n)
        return q, m * 2.0
    return go
