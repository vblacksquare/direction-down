"""Stone carved by formula. A Block holds a signed distance on a grid (metres, negative inside); shapes are melted into it
and cut out of it, folds and cracks are pressed into its surface, and what is left becomes a mesh thin enough for the
game. Bits are the small hard things that hang on it: chains, bells, candles. finish() joins them all and puts the worn
edges and the hollows into the vertex colours that vessel.gdshader reads (red = 1 - edge, green = occlusion).

A shape is (distance(x, y, z), low corner, high corner); the coordinates come as arrays that broadcast.
"""
import math

import bmesh
import bpy
import numpy as np
import openvdb
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

import build_models as bm

# Further than this from the surface the distance is not kept.
FAR = 3.0


def ramp(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def blend(a, b, k):
    """The smaller of two distances, melted together over k metres."""
    if k <= 0.0:
        return np.minimum(a, b)
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
    return b + (a - b) * h - k * h * (1.0 - h)


def turned(degrees):
    """The rotation of Euler angles, as rows of a matrix."""
    return np.array(Matrix.Rotation(math.radians(degrees[2]), 3, "Z") @ Matrix.Rotation(math.radians(degrees[1]), 3, "Y")
                    @ Matrix.Rotation(math.radians(degrees[0]), 3, "X"))


def _local(x, y, z, at, rot):
    x, y, z = x - at[0], y - at[1], z - at[2]
    if rot is None:
        return x, y, z
    return tuple(rot[0][i] * x + rot[1][i] * y + rot[2][i] * z for i in range(3))


# --- Shapes -------------------------------------------------------------------

def ball(at, radii, rot=None):
    radii = np.broadcast_to(np.asarray(radii, float), 3)
    turn = None if rot is None else turned(rot)

    def dist(x, y, z):
        p = _local(x, y, z, at, turn)
        k0 = np.sqrt(sum((c / r) ** 2 for c, r in zip(p, radii)))
        k1 = np.sqrt(sum((c / (r * r)) ** 2 for c, r in zip(p, radii)))
        return k0 * (k0 - 1.0) / np.maximum(k1, 1e-6)
    reach = radii if rot is None else np.full(3, radii.max())
    return dist, np.asarray(at) - reach, np.asarray(at) + reach


def limb(a, b, ra, rb):
    """A rounded cone from a to b."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    way = b - a
    long2 = max(float(way @ way), 1e-9)

    def dist(x, y, z):
        p = [x - a[0], y - a[1], z - a[2]]
        t = np.clip((p[0] * way[0] + p[1] * way[1] + p[2] * way[2]) / long2, 0.0, 1.0)
        q = [p[i] - t * way[i] for i in range(3)]
        return np.sqrt(q[0] ** 2 + q[1] ** 2 + q[2] ** 2) - (ra + (rb - ra) * t)
    r = max(ra, rb)
    return dist, np.minimum(a, b) - r, np.maximum(a, b) + r


def curve(points, steps=6):
    """A smooth line through the points (Catmull-Rom); each may carry more numbers than three, such as a radius."""
    pts = [np.asarray(p, float) for p in points]
    line = []
    for k in range(len(pts) - 1):
        a, b, c, d = pts[max(k - 1, 0)], pts[k], pts[k + 1], pts[min(k + 2, len(pts) - 1)]
        for n in range(steps + (k == len(pts) - 2)):
            t = n / steps
            line.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return line


def root(points, steps=5):
    """The limbs of a bent, tapering branch: points of (x, y, z, radius)."""
    line = curve(points, steps)
    return [limb(p[:3], q[:3], max(p[3], 0.01), max(q[3], 0.01)) for p, q in zip(line, line[1:])]


def slab(at, half, rot=None, soft=0.03):
    half = np.asarray(half, float)
    turn = None if rot is None else turned(rot)

    def dist(x, y, z):
        q = [np.abs(c) - h + soft for c, h in zip(_local(x, y, z, at, turn), half)]
        out = np.sqrt(sum(np.maximum(c, 0.0) ** 2 for c in q))
        return out + np.minimum(np.maximum(np.maximum(q[0], q[1]), q[2]), 0.0) - soft
    reach = half if rot is None else np.full(3, float(np.linalg.norm(half)))
    return dist, np.asarray(at) - reach, np.asarray(at) + reach


def rock(at, size, seed, planes=13):
    """A lump with flat sides."""
    rng = np.random.default_rng(seed)
    normals = rng.normal(size=(planes, 3))
    normals /= np.linalg.norm(normals, axis=1)[:, None]
    far = rng.uniform(0.62, 1.0, planes)
    size = np.broadcast_to(np.asarray(size, float), 3)

    def dist(x, y, z):
        p = [(x - at[0]) / size[0], (y - at[1]) / size[1], (z - at[2]) / size[2]]
        d = None
        for n, f in zip(normals, far):
            side = p[0] * n[0] + p[1] * n[1] + p[2] * n[2] - f
            d = side if d is None else -blend(-d, -side, 0.08)
        return d * size.min()
    return dist, np.asarray(at) - size * 1.15, np.asarray(at) + size * 1.15


def moved(shape, rot=(0, 0, 0), pivot=(0, 0, 0), mirror=False):
    """The shape turned about a point; mirror: then swapped left for right."""
    dist, low, high = shape
    turn, pivot = turned(rot), np.asarray(pivot, float)
    corners = np.array([(a, b, c) for a in (low[0], high[0]) for b in (low[1], high[1]) for c in (low[2], high[2])]) - pivot
    corners = corners @ turn.T + pivot
    if mirror:
        corners[:, 0] *= -1.0

    def out(x, y, z):
        p = _local(-x if mirror else x, y, z, pivot, turn)
        return dist(*(p[i] + pivot[i] for i in range(3)))
    return out, corners.min(axis=0), corners.max(axis=0)


def polygon(u, v, points):
    """The distance to a flat outline given by its corners."""
    points = np.asarray(points, float)
    near, inside = None, None
    for a, b in zip(points, np.roll(points, -1, axis=0)):
        way = b - a
        t = np.clip(((u - a[0]) * way[0] + (v - a[1]) * way[1]) / (way @ way), 0.0, 1.0)
        d = (u - a[0] - t * way[0]) ** 2 + (v - a[1] - t * way[1]) ** 2
        near = d if near is None else np.minimum(near, d)
        cross = ((a[1] > v) != (b[1] > v)) & (u < (b[0] - a[0]) * (v - a[1]) / ((b[1] - a[1]) or 1e-9) + a[0])
        inside = cross if inside is None else inside ^ cross
    return np.where(inside, -1.0, 1.0) * np.sqrt(near)


# --- The block ----------------------------------------------------------------

class Block:
    def __init__(self, low, high, step=0.04, like=None):
        self.step = step
        self.low = np.asarray(low, float)
        count = np.ceil((np.asarray(high, float) - self.low) / step).astype(int) + 1
        self.axes = [self.low[i] + step * np.arange(count[i]) for i in range(3)]
        self.d = np.full(tuple(count), FAR, np.float32)

    def part(self, low=None, high=None, room=0.0):
        """The cells of a box and their coordinates."""
        cut = []
        for i in range(3):
            lo = 0 if low is None else int(np.clip(math.floor((low[i] - room - self.low[i]) / self.step), 0, len(self.axes[i])))
            hi = len(self.axes[i]) if high is None else int(np.clip(math.ceil((high[i] + room - self.low[i]) / self.step) + 1, 0, len(self.axes[i])))
            cut.append(slice(lo, max(hi, lo)))
        x, y, z = (self.axes[i][cut[i]].astype(np.float32) for i in range(3))
        return tuple(cut), x[:, None, None], y[None, :, None], z[None, None, :]

    def _union(self, shapes, room):
        shapes = shapes if isinstance(shapes, list) else [shapes]
        low = np.min([s[1] for s in shapes], axis=0)
        high = np.max([s[2] for s in shapes], axis=0)
        cut, _, _, _ = self.part(low, high, room)
        whole = np.full(self.d[cut].shape, FAR, np.float32)
        for dist, a, b in shapes:
            sub, x, y, z = self.part(a, b, room)
            inner = tuple(slice(s.start - c.start, s.stop - c.start) for s, c in zip(sub, cut))
            if whole[inner].size:
                whole[inner] = np.minimum(whole[inner], dist(x, y, z))
        return cut, whole

    def melt(self, shapes, k=0.0):
        cut, whole = self._union(shapes, max(k, 0.12) * 1.5)
        self.d[cut] = blend(self.d[cut], whole, k)
        return self

    def cut(self, shapes, k=0.0):
        cut, whole = self._union(shapes, max(k, 0.12) * 1.5)
        self.d[cut] = -blend(-self.d[cut], whole, k)
        return self

    def trim(self, rule, k=0.0, low=None, high=None):
        """Leaves what is inside `rule` (a distance as well)."""
        cut, x, y, z = self.part(low, high)
        self.d[cut] = -blend(-self.d[cut], -np.broadcast_to(rule(x, y, z), self.d[cut].shape), k)
        return self

    def noise(self, size, seed, low=None, high=None, stretch=(1.0, 1.0, 1.0)):
        """Smooth noise in about -1..1 with lumps of `size` metres on the cells of a box."""
        cut, x, y, z = self.part(low, high)
        rng = np.random.default_rng(seed)
        out, shape = None, []
        spread = []
        for axis, k in zip((x.ravel(), y.ravel(), z.ravel()), stretch):
            at = (axis - self.low.min() + 7.3) / (size * k)
            first = int(math.floor(at.min())) - 1
            knots = int(math.ceil(at.max())) + 3 - first
            t = at - np.floor(at)
            n = np.floor(at).astype(int) - first
            w = np.zeros((len(axis), knots), np.float32)
            rows = np.arange(len(axis))
            for shift, value in ((-1, (1 - t) ** 3 / 6), (0, (3 * t ** 3 - 6 * t ** 2 + 4) / 6),
                                 (1, (-3 * t ** 3 + 3 * t ** 2 + 3 * t + 1) / 6), (2, t ** 3 / 6)):
                w[rows, n + shift] = value
            spread.append(w)
            shape.append(knots)
        out = rng.uniform(-1.0, 1.0, shape).astype(np.float32)
        out = np.tensordot(spread[0], out, (1, 0))
        out = np.tensordot(out, spread[1], (1, 1))
        out = np.tensordot(out, spread[2], (1, 1))
        return out * 2.0

    def blurred(self, reach):
        """The distance averaged over a cube of 2 * reach metres."""
        n = max(1, round(reach / self.step))
        out = self.d
        for axis in range(3):
            pad = [(0, 0)] * 3
            pad[axis] = (n + 1, n)
            total = np.cumsum(np.pad(out, pad, mode="edge"), axis=axis, dtype=np.float32)
            high = np.take(total, np.arange(2 * n + 1, total.shape[axis]), axis=axis)
            low = np.take(total, np.arange(0, total.shape[axis] - 2 * n - 1), axis=axis)
            out = (high - low) / (2 * n + 1)
        return out

    def crack(self, through, way, wide=0.05, deep=0.16, wander=0.25, seed=1, low=None, high=None, size=0.7):
        """A split along the plane through a point across `way`, never straight, as deep as `deep`, within a box."""
        cut, x, y, z = self.part(low, high)
        n = np.asarray(way, float) / np.linalg.norm(way)
        off = (x - through[0]) * n[0] + (y - through[1]) * n[1] + (z - through[2]) * n[2]
        off = off + wander * self.noise(size, seed, low, high) + 0.35 * wander * self.noise(size * 0.3, seed + 9, low, high)
        here = self.d[cut]
        open_ = wide * np.clip(1.0 + here / deep, 0.0, 1.0) * np.clip(0.75 + 0.8 * self.noise(0.5, seed + 5, low, high), 0.0, 1.4)
        self.d[cut] = np.maximum(here, np.where(open_ > 1e-4, open_ - np.abs(off), -FAR))
        return self

    def chips(self, count, size=(0.1, 0.24), seed=1, low=None, high=None):
        """Bites out of the edges."""
        cut, x, y, z = self.part(low, high)
        here = self.d[cut]
        sharp = self.blurred(0.14)[cut] - here
        spots = np.argwhere((np.abs(here) < self.step) & (sharp > 0.028))
        if not len(spots):
            return self
        rng = np.random.default_rng(seed)
        for i in rng.choice(len(spots), min(count, len(spots)), replace=False):
            at = [float(a.ravel()[spots[i][k]]) for k, a in enumerate((x, y, z))]
            r = rng.uniform(*size)
            way = rng.normal(size=3)
            at = np.array(at) + way / np.linalg.norm(way) * r * 0.45
            self.cut(rock(at, r * rng.uniform(0.8, 1.3, 3), int(rng.integers(1 << 30)), planes=9))
        return self

    def chisel(self, count, size=0.55, depth=(0.015, 0.05), seed=1, low=None, high=None, bulge=0.012):
        """Flat cuts where the stone swells, as a mason's tool leaves them: what was round gets planes and edges. Where the
        stone rises beside a cut, the cut goes no deeper than a little below its own depth."""
        cut, x, y, z = self.part(low, high)
        round_ = self.blurred(0.2)[cut] - self.d[cut]
        spots = np.argwhere((np.abs(self.d[cut]) < 0.6 * self.step) & (round_ > bulge))
        if not len(spots):
            return self
        rng = np.random.default_rng(seed)
        spots = spots[rng.choice(len(spots), min(count, len(spots)), replace=False)]
        at = np.stack([a.ravel()[spots[:, k]] for k, a in enumerate((x, y, z))], 1).astype(float)
        out = self.slope(self.blurred(0.1), at) + rng.normal(0.0, 0.09, (len(at), 3))
        out /= np.linalg.norm(out, axis=1)[:, None]
        for p, n, h, r in zip(at, out, rng.uniform(*depth, len(at)), size * rng.uniform(0.6, 1.2, len(at))):
            sub, sx, sy, sz = self.part(p - r, p + r)
            sx, sy, sz = sx - p[0], sy - p[1], sz - p[2]
            over = n[0] * sx + n[1] * sy + n[2] * sz + h
            here = self.d[sub]
            self.d[sub] = np.maximum(here, np.minimum(np.minimum(over, r - np.sqrt(sx * sx + sy * sy + sz * sz)), here + 2.0 * h))
        return self

    def slope(self, field, points):
        """The way out of the stone at each point, a unit vector."""
        n = np.stack([self.sample(field, points + e) - self.sample(field, points - e) for e in np.eye(3) * self.step], 1)
        return n / np.maximum(np.linalg.norm(n, axis=1), 1e-6)[:, None]

    def cling(self, points, off=0.0, loose=0, steps=5):
        """A line (x, y, z, radius) that lies on the stone, `off` metres over it; its first `loose` points stay as given."""
        line = np.array(curve(points, steps))
        at = line[:, :3].copy()
        for turn in range(3):
            for _ in range(5):
                at -= 0.8 * (self.sample(self.d, at) - off)[:, None] * self.slope(self.d, at)
            if turn < 2:  # over a corner in a bend
                at[1:-1] = 0.25 * at[:-2] + 0.5 * at[1:-1] + 0.25 * at[2:]
        bound = np.clip((np.arange(len(line)) - loose * steps + steps) / (2.0 * steps), 0.0, 1.0)[:, None] if loose else 1.0
        line[:, :3] += (at - line[:, :3]) * bound
        return [tuple(p) for p in line]

    def front(self, xs, zs):
        """Where the stone begins for whoever looks from +Y: y at every (x, z), not a number beside it."""
        ix = np.clip(np.round((np.asarray(xs) - self.low[0]) / self.step).astype(int), 0, self.d.shape[0] - 1)
        iz = np.clip(np.round((np.asarray(zs) - self.low[2]) / self.step).astype(int), 0, self.d.shape[2] - 1)
        column = self.d[ix, :, iz]
        inside = column < 0.0
        last = np.minimum(column.shape[1] - 1 - np.argmax(inside[:, ::-1], axis=1), column.shape[1] - 2)
        rows = np.arange(len(ix))
        a, b = column[rows, last], column[rows, last + 1]
        return np.where(inside.any(axis=1), self.low[1] + self.step * (last + a / np.minimum(a - b, -1e-6)), np.nan)

    def draw(self, lines, place, wide=0.12, deep=0.1, soft=0.1, up=False):
        """Lines traced from a picture of the front, cut in as folds (up: laid on as rolls). place(u, v) is the (x, z) of a
        point of the picture; a line may end with its own (wide, deep) in brackets."""
        for line in lines:
            w, h = line[-1] if isinstance(line[-1], list) else (wide, deep)
            flat = np.array(curve([place(*p) for p in line if not isinstance(p, list)], 6))
            y = self.front(flat[:, 0], flat[:, 1])
            t = np.linspace(0.0, 1.0, len(flat))
            thick = 0.35 + 0.65 * np.sqrt(np.sin(math.pi * np.clip(t, 0.02, 0.98)))
            at = np.stack([flat[:, 0], y, flat[:, 1]], 1)
            good = ~np.isnan(y)
            if good.sum() < 2:
                continue
            at[good] += self.slope(self.d, at[good]) * ((w - h if not up else h - w) * thick[good])[:, None]
            strokes = [limb(at[k], at[k + 1], w * thick[k], w * thick[k + 1]) for k in range(len(at) - 1)
                       if good[k] and good[k + 1] and abs(at[k][1] - at[k + 1][1]) < 0.6]
            if strokes:
                (self.melt if up else self.cut)(strokes, soft)
        return self

    # --- to a mesh ---

    def sample(self, field, points):
        at = (np.asarray(points) - self.low) / self.step
        base = np.clip(np.floor(at).astype(int), 0, np.array(field.shape) - 2)
        t = np.clip(at - base, 0.0, 1.0)
        out = 0.0
        for dx in (0, 1):
            for dy in (0, 1):
                for dz in (0, 1):
                    w = np.abs(1 - dx - t[:, 0]) * np.abs(1 - dy - t[:, 1]) * np.abs(1 - dz - t[:, 2])
                    out = out + w * field[base[:, 0] + dx, base[:, 1] + dy, base[:, 2] + dz]
        return out

    def carve(self, faces, surface="body", crumbs=0.01):
        """The surface as an object of about `faces` triangles; what floats loose is dropped."""
        self.d[[0, -1]] = np.maximum(self.d[[0, -1]], self.step)
        self.d[:, [0, -1]] = np.maximum(self.d[:, [0, -1]], self.step)
        self.d[:, :, [0, -1]] = np.maximum(self.d[:, :, [0, -1]], self.step)
        grid = openvdb.FloatGrid(background=FAR)
        grid.copyFromArray(self.d.astype(np.float32))
        points, quads = grid.convertToQuads(isovalue=0.0)
        points = points * self.step + self.low
        mesh = bpy.data.meshes.new("stone")
        mesh.from_pydata(points.tolist(), [], quads.tolist())
        mesh.materials.append(material(surface))
        obj = bpy.data.objects.new("stone", mesh)
        bpy.context.scene.collection.objects.link(obj)
        work = bmesh.new()
        work.from_mesh(mesh)
        _drop_crumbs(work, crumbs)
        bmesh.ops.triangulate(work, faces=work.faces)
        if work.calc_volume(signed=True) < 0.0:
            # Inside out: Blender shows it all the same, the game does not.
            bmesh.ops.reverse_faces(work, faces=work.faces)
        work.to_mesh(mesh)
        work.free()
        if len(mesh.polygons) > faces:
            m = obj.modifiers.new("thin", "DECIMATE")
            m.ratio = faces / len(mesh.polygons)
            apply(obj)
        # Worn where it stands out from what is round it, dark where it lies deeper.
        out = self.blurred(0.1) - self.d
        broad = self.blurred(0.26) - self.d
        at = np.array([v.co for v in mesh.vertices])
        near, wide = self.sample(out, at), self.sample(broad, at)
        keep(mesh, np.maximum(ramp(0.006, 0.026, near), 0.75 * ramp(0.03, 0.1, wide)), np.maximum(ramp(0.004, 0.022, -near), ramp(0.012, 0.075, -wide)))
        return obj


def _drop_crumbs(work, share):
    seen, parts = set(), []
    for face in work.faces:
        if face in seen:
            continue
        seen.add(face)
        part, todo = [], [face]
        while todo:
            f = todo.pop()
            part.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g not in seen:
                        seen.add(g)
                        todo.append(g)
        parts.append(part)
    most = max(len(p) for p in parts)
    loose = [f for p in parts if len(p) < share * most for f in p]
    if loose:
        bmesh.ops.delete(work, geom=loose, context="FACES")


def material(name):
    return bpy.data.materials.get(name) or bpy.data.materials.new(name)


def apply(obj):
    for o in bpy.context.scene.objects:
        o.select_set(o is obj)
    bpy.context.view_layer.objects.active = obj
    for m in list(obj.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)


def keep(mesh, edge, hollow):
    """What finish() makes the vertex colours of."""
    for name, values in (("edge", edge), ("hollow", hollow)):
        layer = mesh.attributes.new(name, "FLOAT", "POINT")
        layer.data.foreach_set("value", np.asarray(values, np.float32))


# --- What hangs on it ---------------------------------------------------------

class Bits:
    """Small hard things as plain triangles and quads, each with its surface."""

    def __init__(self):
        self.points, self.faces, self.marks, self.names, self.lit = [], [], [], [], []

    def add(self, points, faces, surface, edge=0.0):
        n = len(self.points)
        self.points += [tuple(map(float, p)) for p in points]
        self.lit += [edge] * len(points)
        if surface not in self.names:
            self.names.append(surface)
        self.faces += [tuple(n + i for i in f) for f in faces]
        self.marks += [self.names.index(surface)] * len(faces)

    def rings(self, rings, surface, close=False, caps=True):
        """A skin over closed rings of as many points each."""
        n, points, faces = len(rings[0]), [p for ring in rings for p in ring], []
        for r in range(len(rings) - (0 if close else 1)):
            a, b = r * n, (r + 1) % len(rings) * n
            faces += [(a + k, a + (k + 1) % n, b + (k + 1) % n, b + k) for k in range(n)]
        if caps and not close:
            faces += [tuple(range(n))[::-1], tuple(range((len(rings) - 1) * n, len(rings) * n))]
        self.add(points, faces, surface)

    def tube(self, points, surface, sides=5, steps=4, close=False):
        """A smooth bent line with a thickness: points of (x, y, z, radius)."""
        line = curve(points, steps) if steps > 1 else [np.asarray(p, float) for p in points]
        rings, side = [], None
        for n, p in enumerate(line):
            ahead = line[(n + 1) % len(line) if close else min(n + 1, len(line) - 1)][:3]
            behind = line[n - 1 if close or n else 0][:3]
            way = Vector(ahead - behind).normalized()
            side = way.orthogonal().normalized() if side is None else (side - way * side.dot(way)).normalized()
            other = way.cross(side)
            rings.append([tuple(Vector(p[:3]) + (side * math.cos(math.tau * k / sides) + other * math.sin(math.tau * k / sides)) * p[3])
                          for k in range(sides)])
        self.rings(rings, surface, close=close)

    def chain(self, points, surface="steel", link=0.3, wire=0.036, steps=10):
        """Links along a smooth line, every other one on edge."""
        line = np.array(curve([p[:3] for p in points], steps))
        far = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
        pitch = link - 3.0 * wire
        for n in range(int(far[-1] / pitch) + 1):
            at = [np.interp(min((n + 0.5) * pitch, far[-1]), far, line[:, i]) for i in range(3)]
            on = [np.interp(min((n + 0.6) * pitch, far[-1]) + 0.02, far, line[:, i]) for i in range(3)]
            way = Vector(np.subtract(on, at)).normalized() if np.linalg.norm(np.subtract(on, at)) > 1e-6 else Vector((0, 0, 1))
            side = way.cross(Vector((0.0, 1.0, 0.0)))
            side = side.normalized() if side.length > 0.2 else Vector((1.0, 0.0, 0.0))
            if n % 2:
                side = way.cross(side)
            ring, w, reach = [], 0.3 * link, 0.5 * link - 0.3 * link
            for k in range(8):
                a = math.tau * (k + 0.5) / 8
                along = reach * (1 if math.cos(a) > 0 else -1) + w * math.cos(a) * 0.9
                ring.append((*(Vector(at) + way * along + side * w * 0.72 * math.sin(a)), wire))
            self.tube(ring, surface, sides=4, steps=1, close=True)

    def turned_on(self, at, profile, surface, sides=14, tilt=(0.0, 0.0), dent=None):
        """A lathe's work: (radius, height) from below up; dent(angle, n) moves a point of ring n: (outwards, up)."""
        rot = Matrix.Rotation(math.radians(tilt[0]), 3, "X") @ Matrix.Rotation(math.radians(tilt[1]), 3, "Y")
        rings = []
        for n, (r, h) in enumerate(profile):
            ring = []
            for k in range(sides):
                a = math.tau * k / sides
                out, up = dent(a, n) if dent else (0.0, 0.0)
                ring.append(tuple(Vector(at) + rot @ Vector(((r + out) * math.cos(a), (r + out) * math.sin(a), h + up))))
            rings.append(ring)
        self.rings(rings, surface)

    def make(self):
        mesh = bpy.data.meshes.new("bits")
        mesh.from_pydata(self.points, [], self.faces)
        for name in self.names:
            mesh.materials.append(material(name))
        mesh.polygons.foreach_set("material_index", self.marks)
        obj = bpy.data.objects.new("bits", mesh)
        bpy.context.scene.collection.objects.link(obj)
        work = bmesh.new()
        work.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(work, faces=work.faces)
        bmesh.ops.triangulate(work, faces=work.faces)
        work.normal_update()
        bulge = [np.mean([(v.co - e.other_vert(v).co).normalized().dot(v.normal) for e in v.link_edges]) if v.link_edges else 0.0
                 for v in work.verts]
        work.to_mesh(mesh)
        work.free()
        keep(mesh, 0.7 * ramp(0.15, 0.5, np.array(bulge)), np.full(len(mesh.vertices), SMALL))
        return obj


# --- All of it ----------------------------------------------------------------

LOOK = ((0, 0, 1), (1, 0, .6), (-1, 0, .6), (0, 1, .6), (0, -1, .6), (.7, .7, .25), (-.7, .7, .25), (.7, -.7, .25), (-.7, -.7, .25))


## Marks the small parts: they are hardly darker where they lie deep, or nobody would see them.
SMALL = -1.0


def finish(parts, name, shut=1.3, reach=1.1, sharp=17.0):
    """One object of the parts, with its light and shade in the vertex colours."""
    made = [p.make() if isinstance(p, Bits) else p for p in parts]
    for o in bpy.context.scene.objects:
        o.select_set(o in made)
    bpy.context.view_layer.objects.active = made[0]
    if len(made) > 1:
        bpy.ops.object.join()
    obj = made[0]
    mesh = obj.data
    work = bmesh.new()
    work.from_mesh(mesh)
    work.normal_update()
    tree = BVHTree.FromBMesh(work)
    rays = [Vector(d).normalized() for d in LOOK]
    closed = np.zeros(len(work.verts))
    for v in work.verts:
        turn = Vector((0, 0, 1)).rotation_difference(v.normal)
        hits = 0.0
        for d in rays:
            hit = tree.ray_cast(v.co + v.normal * 0.02, turn @ d, reach)
            if hit[0]:
                hits += 1.0 - hit[3] / reach
        closed[v.index] = hits / len(rays)
    work.free()
    edge = np.empty(len(mesh.vertices), np.float32)
    hollow = np.empty(len(mesh.vertices), np.float32)
    mesh.attributes["edge"].data.foreach_get("value", edge)
    mesh.attributes["hollow"].data.foreach_get("value", hollow)
    hollow = np.where(hollow == SMALL, 0.3 * closed, np.maximum(hollow, np.minimum(1.0, shut * closed)))
    edge = edge * (1.0 - 0.8 * np.minimum(1.0, 1.6 * closed))
    mesh.attributes.remove(mesh.attributes["edge"])
    mesh.attributes.remove(mesh.attributes["hollow"])
    layer = mesh.color_attributes.new(bm.COLOR_LAYER, "BYTE_COLOR", "CORNER")
    corners = np.empty(len(mesh.loops), np.int32)
    mesh.loops.foreach_get("vertex_index", corners)
    colors = np.ones((len(corners), 4), np.float32)
    colors[:, 0] = 1.0 - edge[corners]
    colors[:, 1] = 1.0 - hollow[corners]
    layer.data.foreach_set("color", colors.ravel())
    mesh.color_attributes.active_color = layer
    mesh.color_attributes.render_color_index = mesh.color_attributes.active_color_index
    for p in mesh.polygons:
        p.use_smooth = True
    mesh.set_sharp_from_angle(angle=math.radians(sharp))
    obj.name = mesh.name = name
    return obj
