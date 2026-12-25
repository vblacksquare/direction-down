"""What heroes wear is modelled over its own icon. Clay is the signed distance of stone.py in the icon's own space: x and up are
pixels from the middle of the picture, `out` comes toward whoever looks at it. Shapes are traced from the picture (P, Icon.
sd), melted together, cut, and become a mesh of a few hundred triangles; paint.py then lays the picture back on it.
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
import stone  # noqa: E402

stone.FAR = 60.0
SIZE = 256
ICONS = "mods/core/icons/%s.png"


def P(px, py, out=0.0):
    """A point of the picture, (x, out, up)."""
    return (px - 128.0, out, 128.0 - py)


def gauss(a, s):
    """Blurred along the first two axes."""
    r = max(1, int(math.ceil(s * 2.5)))
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / s) ** 2)
    k /= k.sum()
    for axis in (0, 1):
        pad = [(0, 0)] * a.ndim
        pad[axis] = (r, r)
        b = np.pad(a, pad, mode="edge")
        n = a.shape[axis]
        a = sum(w * np.take(b, np.arange(i, i + n), axis=axis) for i, w in enumerate(k))
    return a


def edt(mask):
    """Distance of every pixel to the nearest one set in mask."""
    n, m = mask.shape
    f = np.where(mask, 0.0, 1e9)
    i = np.arange(n)
    f = np.min(f[None, :, :] + ((i[:, None] - i[None, :]) ** 2)[:, :, None], axis=1)
    j = np.arange(m)
    f = np.min(f[:, None, :] + ((j[:, None] - j[None, :]) ** 2)[None, :, :], axis=2)
    return np.sqrt(f)


def inside(poly):
    """The pixels inside a polygon of picture points."""
    y, x = np.mgrid[0:SIZE, 0:SIZE] + 0.5
    return stone.polygon(x, y, poly) < 0


class Icon:
    """The picture: `rgba` from the top, sRGB. `solid` is where the thing itself is, without `drop` (polygons: smoke, sparks).
    plain: the ink lines inside the thing are painted over, for a model that does not follow the picture line by line."""

    def __init__(self, name, drop=(), level=0.6, plain=False):
        img = bpy.data.images.load(os.path.abspath(ICONS % name))
        img.colorspace_settings.name = "Non-Color"
        px = np.empty(img.size[0] * img.size[1] * 4, np.float32)
        img.pixels.foreach_get(px)
        self.rgba = px.reshape(img.size[1], img.size[0], 4)[::-1].copy()
        self.solid = self.rgba[..., 3] > level
        self.plain = plain
        self.painted = None
        for poly in drop:
            self.solid &= ~inside(poly)

    def _wash(self):
        """Paints over the dark lines inside the thing with what is beside them."""
        c = self.rgba[..., :3]
        light = c.max(axis=2)
        s = self.solid.astype(float)
        round_ = gauss(light * s, 6) / np.maximum(gauss(s, 6), 1e-3)
        w = np.where(self.solid, np.clip((light / np.maximum(round_, 1e-3) - 0.42) / 0.2, 0.0, 1.0), 0.0)
        w = np.minimum(w, 1.0 - np.clip(gauss((w < 0.4) * s, 0.7) * 1.2, 0, 1) * 0.8)[..., None]
        near = gauss(c * w, 3.0) / np.maximum(gauss(w, 3.0), 1e-4)
        self.rgba[..., :3] = c * w + near * (1 - w)

    def mask(self, keep=None, cut=(), grow=0.0):
        """The solid pixels inside `keep` (a polygon or several) and outside every one of `cut`."""
        m = self.solid.copy()
        if keep is not None:
            polys = keep if isinstance(keep[0][0], (list, tuple)) else [keep]
            m &= np.any([inside(p) for p in polys], axis=0)
        for p in cut:
            m &= ~inside(p)
        return m

    def paint(self):
        """The colours without the ink line round the thing, drawn on past its edge over the whole square."""
        if self.painted is None:
            self.painted = self._paint()
        return self.painted

    def _paint(self):
        if self.plain:
            self._wash()
        depth = edt(~self.solid)
        w = np.where(self.solid, np.clip(depth / 3.5, 0.03, 1.0) ** 2, 0.0)[..., None]
        c = self.rgba[..., :3]
        near = gauss(c * w, 1.6) / np.maximum(gauss(w, 1.6), 1e-6)
        keep = np.clip((depth - 1.5) / 2.0, 0.0, 1.0)[..., None]
        out = c * keep + near * (1 - keep)
        have = (gauss(w, 1.6)[..., 0] > 0.004)
        for s in (3, 6, 12, 24, 48):
            m = have[..., None].astype(float)
            fill = gauss(out * m, s) / np.maximum(gauss(m, s), 1e-9)
            new = (gauss(m, s)[..., 0] > 0.002) & ~have
            out[new] = fill[new]
            have |= new
        return np.clip(out, 0.0, 1.0)


def sd_of(mask, soft=0.8):
    """The signed distance to a mask, in pixels, as a table for look()."""
    d = edt(mask) - edt(~mask)
    return gauss(d, soft) if soft else d


def look(table, px, py):
    """A table read between its pixels."""
    x = np.clip(px - 0.5, 0, SIZE - 1.001)
    y = np.clip(py - 0.5, 0, SIZE - 1.001)
    i, j = np.floor(x).astype(int), np.floor(y).astype(int)
    u, v = x - i, y - j
    return ((table[j, i] * (1 - u) + table[j, i + 1] * u) * (1 - v) + (table[j + 1, i] * (1 - u) + table[j + 1, i + 1] * u) * v)


def _box(table, out0, out1, room=3.0):
    ys, xs = np.nonzero(table < room)
    if not len(xs):
        raise ValueError("nothing inside the outline")
    return (xs.min() - 128.0, out0, 128.0 - ys.max() - 1), (xs.max() - 127.0, out1, 128.0 - ys.min())


def _table(shape, soft=0.8):
    """An outline: a mask, a table, or a polygon of picture points."""
    if isinstance(shape, np.ndarray):
        return sd_of(shape, soft) if shape.dtype == bool else shape
    y, x = np.mgrid[0:SIZE, 0:SIZE] + 0.5
    return stone.polygon(x, y, shape)


# --- Shapes -------------------------------------------------------------------

def plate(shape, out0, out1, soft=2.0, bend=None):
    """An outline of the picture as thick as from out0 to out1; bend(x, up) lifts it toward the viewer."""
    t = _table(shape)
    mid, half = (out0 + out1) / 2.0, (out1 - out0) / 2.0

    def dist(x, y, z):
        d2 = look(t, x + 128.0, 128.0 - z) + soft
        lift = bend(x, z) if bend else 0.0
        h = np.abs(y - mid - lift) - half + soft
        return np.sqrt(np.maximum(d2, 0) ** 2 + np.maximum(h, 0) ** 2) + np.minimum(np.maximum(d2, h), 0) - soft
    low, high = _box(t, out0, out1)
    if bend:
        xs, zs = np.meshgrid(np.linspace(low[0], high[0], 24), np.linspace(low[2], high[2], 24))
        b = bend(xs, zs)
        low, high = (low[0], out0 + float(b.min()), low[2]), (high[0], out1 + float(b.max()), high[2])
    return dist, np.asarray(low), np.asarray(high)


def pillow(shape, thick, at=0.0, wide=None, front=1.0, back=1.0, bend=None, table_soft=1.5):
    """An outline blown up: `thick` in its middle, falling off round over `wide` from its edge. front, back: how much of
    the swelling is on each side."""
    t = _table(shape, table_soft)
    wide = wide or thick

    def dist(x, y, z):
        d2 = look(t, x + 128.0, 128.0 - z)
        k = np.clip(-d2 / wide, 0.0, 1.0)
        h = thick * np.sqrt(np.maximum(1.0 - (1.0 - k) ** 2, 0.0))
        o = y - at - (bend(x, z) if bend else 0.0)
        flat = np.where(o > 0, o - h * front, -o - h * back)
        return np.where(d2 > 0, np.sqrt(d2 ** 2 + o ** 2 * 0.5), np.maximum(flat * 0.75, d2 - 0.3))
    low, high = _box(t, at - thick * back, at + thick * front)
    if bend:
        xs, zs = np.meshgrid(np.linspace(low[0], high[0], 24), np.linspace(low[2], high[2], 24))
        b = bend(xs, zs)
        low, high = (low[0], low[1] + float(b.min()), low[2]), (high[0], high[1] + float(b.max()), high[2])
    return dist, np.asarray(low), np.asarray(high)


def _across(way, hint):
    """Two directions square to `way`, the first as near to `hint` as may be."""
    for h in (hint, (0, 0, 1), (1, 0, 0)):
        side = np.asarray(h, float) - way * float(np.dot(h, way))
        if np.linalg.norm(side) > 0.05:
            side /= np.linalg.norm(side)
            return side, np.cross(way, side)
    raise ValueError(way)


def spun(a, b, profile, squash=1.0, hint=(0, 1, 0), flats=0):
    """Turned on a lathe: profile = [(0..1 from a to b, radius)]. squash: how thick toward `hint`. flats: so many sides."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    way = b - a
    long = float(np.linalg.norm(way))
    way /= long
    side, other = _across(way, hint)
    ts = np.array([p[0] for p in profile]) * long
    rs = np.array([p[1] for p in profile], float)
    pts = np.array([(ts[0], -1.0)] + list(zip(ts, rs)) + [(ts[-1], -1.0)])
    big = float(rs.max())
    n = 200
    h = np.linspace(ts.min() - 8, ts.max() + 8, n)
    r = np.linspace(0, big + 10, n)
    table = stone.polygon(h[:, None], r[None, :], pts)

    def dist(x, y, z):
        p = [x - a[0], y - a[1], z - a[2]]
        along = p[0] * way[0] + p[1] * way[1] + p[2] * way[2]
        u = (p[0] * side[0] + p[1] * side[1] + p[2] * side[2]) / squash
        v = p[0] * other[0] + p[1] * other[1] + p[2] * other[2]
        rho = np.sqrt(u * u + v * v)
        if flats:
            turn = 2 * math.pi / flats
            phi = np.mod(np.arctan2(v, u) + turn / 2, turn) - turn / 2
            rho = rho * np.cos(phi) / math.cos(turn / 4)
        i = np.clip((along - h[0]) / (h[1] - h[0]), 0, n - 1.001)
        j = np.clip(rho / (r[1] - r[0]), 0, n - 1.001)
        i0, j0 = np.floor(i).astype(int), np.floor(j).astype(int)
        s, t = i - i0, j - j0
        d = (table[i0, j0] * (1 - s) + table[i0 + 1, j0] * s) * (1 - t) + (table[i0, j0 + 1] * (1 - s) + table[i0 + 1, j0 + 1] * s) * t
        return d * min(squash, 1.0)
    reach = big * max(squash, 1.0) * 1.05
    return dist, np.minimum(a, b) - reach, np.maximum(a, b) + reach


def hoop(at, axis, big, r, squash=1.0, hint=(1, 0, 0), tall=1.0):
    """A ring round an axis; squash: across `hint`'s other side; tall: its section along the axis."""
    at, axis = np.asarray(at, float), np.asarray(axis, float)
    axis /= np.linalg.norm(axis)
    side, other = _across(axis, hint)

    def dist(x, y, z):
        p = [x - at[0], y - at[1], z - at[2]]
        h = (p[0] * axis[0] + p[1] * axis[1] + p[2] * axis[2]) / tall
        u = p[0] * side[0] + p[1] * side[1] + p[2] * side[2]
        v = (p[0] * other[0] + p[1] * other[1] + p[2] * other[2]) / squash
        return (np.sqrt((np.sqrt(u * u + v * v) - big) ** 2 + h * h) - r) * min(1.0, squash, tall)
    reach = np.full(3, big * max(squash, 1.0) + r * max(tall, 1.0))
    return dist, at - reach, at + reach


def band(at, axis, big, wide, thick, squash=1.0, hint=(1, 0, 0), soft=1.0):
    """A flat strip bent into a ring: `wide` along the axis, `thick` across."""
    at, axis = np.asarray(at, float), np.asarray(axis, float)
    axis /= np.linalg.norm(axis)
    side, other = _across(axis, hint)

    def dist(x, y, z):
        p = [x - at[0], y - at[1], z - at[2]]
        h = np.abs(p[0] * axis[0] + p[1] * axis[1] + p[2] * axis[2]) - wide / 2 + soft
        u = p[0] * side[0] + p[1] * side[1] + p[2] * side[2]
        v = (p[0] * other[0] + p[1] * other[1] + p[2] * other[2]) / squash
        q = np.abs(np.sqrt(u * u + v * v) - big) - thick / 2 + soft
        return np.sqrt(np.maximum(h, 0) ** 2 + np.maximum(q, 0) ** 2) + np.minimum(np.maximum(h, q), 0) - soft
    reach = np.full(3, big * max(squash, 1.0) + thick + wide)
    return dist, at - reach, at + reach


def ball(at, r, rot=None):
    return stone.ball(at, r, rot)


def box(at, half, rot=None, soft=2.0):
    return stone.slab(at, half, rot, soft)


def tube(points, r, steps=5):
    """Limbs along a smooth line; r: one radius or one a point."""
    rs = r if isinstance(r, (list, tuple)) else [r] * len(points)
    line = stone.curve([(*p, q) for p, q in zip(points, rs)], steps)
    return [stone.limb(p[:3], q[:3], max(p[3], 0.3), max(q[3], 0.3)) for p, q in zip(line, line[1:])]


def spike(a, b, r, tip=0.6):
    return stone.limb(a, b, r, tip)


def link(at, way, across, long, wide, r):
    """One oval link of a chain."""
    at, way = np.asarray(at, float), np.asarray(way, float)
    way /= np.linalg.norm(way)
    across = np.asarray(across, float) - way * float(np.dot(across, way))
    across /= np.linalg.norm(across)
    half = long / 2 - wide / 2

    def dist(x, y, z):
        p = [x - at[0], y - at[1], z - at[2]]
        h = p[0] * way[0] + p[1] * way[1] + p[2] * way[2]
        u = p[0] * across[0] + p[1] * across[1] + p[2] * across[2]
        rest = p[0] ** 2 + p[1] ** 2 + p[2] ** 2 - h * h - u * u
        h = np.maximum(np.abs(h) - half, 0.0)
        return np.sqrt((np.sqrt(h * h + u * u) - wide / 2) ** 2 + np.maximum(rest, 0.0)) - r
    reach = np.full(3, long / 2 + r)
    return dist, at - reach, at + reach


def chain(points, long, wide, r, steps=8, first=0):
    """Links along a smooth line, every other one on its edge."""
    line = np.array(stone.curve(points, steps))
    way = np.linalg.norm(np.diff(line, axis=0), axis=1)
    total = np.concatenate([[0], np.cumsum(way)])
    pitch = long - 2.4 * r
    n = max(1, round(total[-1] / pitch))
    out = []
    for i in range(n):
        s = (i + 0.5) * total[-1] / n
        at = np.array([np.interp(s, total, line[:, k]) for k in range(3)])
        a = np.array([np.interp(max(s - 2, 0), total, line[:, k]) for k in range(3)])
        b = np.array([np.interp(min(s + 2, total[-1]), total, line[:, k]) for k in range(3)])
        d = b - a
        flat = np.cross(d, (0, 1, 0))
        if np.linalg.norm(flat) < 1e-3:
            flat = np.array((1.0, 0, 0))
        out.append(link(at, d, flat if (i + first) % 2 else (0.25 * flat / np.linalg.norm(flat) + np.array((0, 1.0, 0))), long, wide, r))
    return out


def posed(shapes, m):
    """Shapes built in another frame, moved by a 4x4 matrix without scale."""
    inv = np.array(m.inverted_safe())
    fwd = np.array(m)
    out = []
    for dist, low, high in (shapes if isinstance(shapes, list) else [shapes]):
        c = np.array([(a, b, d, 1.0) for a in (low[0], high[0]) for b in (low[1], high[1]) for d in (low[2], high[2])]) @ fwd.T

        def moved(x, y, z, dist=dist):
            return dist(*(inv[i][0] * x + inv[i][1] * y + inv[i][2] * z + inv[i][3] for i in range(3)))
        out.append((moved, c[:, :3].min(axis=0), c[:, :3].max(axis=0)))
    return out


def frame(at, right, up):
    """A matrix whose X runs along `right`, Z near `up`, at a point."""
    x = Vector(right).normalized()
    z = Vector(up)
    z = (z - x * z.dot(x)).normalized()
    m = Matrix((x, z.cross(x), z)).transposed().to_4x4()
    m.translation = Vector(at)
    return m


class Clay(stone.Block):
    def __init__(self, low, high, step=1.5):
        super().__init__(np.asarray(low, float) - 4, np.asarray(high, float) + 4, step)

    def _union(self, shapes, room):
        return super()._union(shapes, max(room, 7.0))

    def rough(self, size, deep, seed=1):
        """Dents and swellings all over."""
        self.d += deep * self.noise(size, seed)
        return self

    def worn(self, points):
        """How far the clay stands out round each point (above 0) or lies in a hollow (below), about -1..1."""
        if not hasattr(self, "_swell"):
            self._swell = (self.blurred(2.6) - self.d, self.blurred(6.5) - self.d)
        near, wide = (self.sample(f, points) for f in self._swell)
        return np.clip(near / 0.9, -1, 1) * 0.6 + np.clip(wide / 2.6, -1, 1) * 0.4

    def mesh(self, faces, crumbs=0.004):
        for axis in range(3):
            edge = [slice(None)] * 3
            edge[axis] = [0, -1]
            self.d[tuple(edge)] = np.maximum(self.d[tuple(edge)], self.step)
        grid = stone.openvdb.FloatGrid(background=float(stone.FAR))
        grid.copyFromArray(self.d.astype(np.float32))
        points, quads = grid.convertToQuads(isovalue=0.0)
        points = points * self.step + self.low
        mesh = bpy.data.meshes.new("clay")
        mesh.from_pydata(points.tolist(), [], quads.tolist())
        work = bmesh.new()
        work.from_mesh(mesh)
        if crumbs:
            stone._drop_crumbs(work, crumbs)
        bmesh.ops.triangulate(work, faces=work.faces)
        if work.calc_volume(signed=True) < 0.0:
            bmesh.ops.reverse_faces(work, faces=work.faces)
        work.to_mesh(mesh)
        work.free()
        obj = bpy.data.objects.new("clay", mesh)
        bpy.context.scene.collection.objects.link(obj)
        if len(mesh.polygons) > faces:
            m = obj.modifiers.new("thin", "DECIMATE")
            m.ratio = faces / len(mesh.polygons)
            stone.apply(obj)
            bpy.ops.object.modifier_apply(modifier="thin") if obj.modifiers else None
        return obj
