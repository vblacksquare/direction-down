"""What the creatures of the Salt Waste (salt_fauna.py, salt_colossus.py) are made of: their materials, the salt that
grows over them, and the lofted and curved shapes their bodies share.

The planet's floor is white, so they are all darker than it: slate shells, sacks of pale hide, black stone, with salt
grown over them from the ground up and in their folds. Old bone for what is sharp, one amber light for their eyes.
Blender space: front +Y, up +Z.
"""

import math

import bmesh
from mathutils import Matrix, Vector, noise

SHELL = "salt_shell"
PLATE = "salt_plate"
DARK = "salt_dark"
CRUST = "salt_crust"
BONE = "salt_bone"
AMBER = "salt_amber"
RED = "salt_red"
HIDE = "salt_hide"
HIDE_DARK = "salt_hide_dark"
CLOTH = "salt_cloth"
IRON = "salt_iron"

# Linear RGB and emission, added to build_models.MATERIALS.
MATERIALS = {
    SHELL: ((0.12, 0.068, 0.042), 0.0),
    PLATE: ((0.42, 0.26, 0.13), 0.0),
    DARK: ((0.022, 0.017, 0.019), 0.0),
    CRUST: ((0.6, 0.5, 0.36), 0.0),
    BONE: ((0.62, 0.47, 0.27), 0.0),
    AMBER: ((1.0, 0.44, 0.03), 1.1),
    RED: ((0.85, 0.035, 0.015), 1.2),
    HIDE: ((0.34, 0.255, 0.185), 0.0),
    HIDE_DARK: ((0.09, 0.062, 0.05), 0.0),
    CLOTH: ((0.1, 0.066, 0.042), 0.0),
    IRON: ((0.038, 0.034, 0.038), 0.0),
}

# What the salt never grows over.
BARE = (AMBER, RED, DARK)


def paint(low=0.8, top=1.0, scale=2.6):
    """Vertex colours: uneven blotches of weather, a little darker low down."""

    def at(co):
        n = noise.noise(Vector(co) * scale) * 0.7 + noise.noise(Vector(co) * scale * 2.3 + Vector((5.2, 1.3, 7.1))) * 0.3
        up = min(1.0, max(0.0, co.z / top))
        v = (0.9 + 0.2 * n) * (low + (1.0 - low) * up * up * (3 - 2 * up))
        return (v, v, v)

    return at


def smooth(x):
    x = min(1.0, max(0.0, x))
    return x * x * (3 - 2 * x)


def faces_of(verts):
    return list({f for v in verts for f in v.link_faces})


def put(m, faces, mat):
    index = m._index(mat, mat)
    for f in faces:
        f.material_index = index


def loft(m, rings, mat, caps=True):
    """A closed skin over rings of points (each ring counter-clockwise about the way the rings go). Returns the faces
    of each band between two rings, and of the two caps last."""
    vs = [[m.bm.verts.new(p) for p in ring] for ring in rings]
    n = len(vs[0])
    bands = []
    for low, high in zip(vs, vs[1:]):
        bands.append([m.bm.faces.new((low[k], low[(k + 1) % n], high[(k + 1) % n], high[k])) for k in range(n)])
    if caps:
        bands.append([m.bm.faces.new(list(reversed(vs[0]))), m.bm.faces.new(vs[-1])])
    index = m._index(mat, mat)
    for band in bands:
        for f in band:
            f.material_index = index
            f.smooth = True
    return bands


def ring(at, u, v, ru, rv, sides, turn=0.5, rough=0.0, seed=0.0):
    """The points of one ring of a loft: u x v points the way the loft goes."""
    out = []
    for k in range(sides):
        a = math.tau * (k + turn) / sides
        r = 1.0 + rough * noise.noise(Vector((math.cos(a) * 1.7 + seed, math.sin(a) * 1.7, seed * 0.37 + ru * 6.0)))
        out.append(at + u * (math.cos(a) * ru * r) + v * (math.sin(a) * rv * r))
    return out


def horn(m, points, radius, mat=BONE, sides=5, flat=1.0, tip=0.012):
    """A curved, tapering thing through `points`: a spine, a claw, an ear. flat: its second width as a share."""
    pts = [Vector(p) for p in points]
    rings, n = [], len(pts) - 1
    side = Vector((1.0, 0.0, 0.0))
    for i, p in enumerate(pts):
        way = (pts[min(i + 1, n)] - pts[max(i - 1, 0)]).normalized()
        if abs(way.dot(side)) > 0.92:
            side = Vector((0.0, 1.0, 0.0))
        v = (side - way * side.dot(way)).normalized()
        u = v.cross(way)
        r = tip if i == n else radius * (1.0 - 0.72 * i / n)
        rings.append(ring(p, u, v, r, max(r * flat, 0.008), sides))
    return loft(m, rings, mat)


def crystals(m, at, count, size, seed=0, spread=0.1, lean=0.35):
    """A clump of salt crystals grown up from `at`."""
    base = Vector(at)
    for i in range(count):
        a = math.tau * (i / count + noise.noise(Vector((seed * 1.7, i * 2.3, 0.4))))
        off = Vector((math.cos(a), math.sin(a), 0.0))
        tall = size * (0.65 + 0.7 * abs(noise.noise(Vector((i * 3.1, seed * 0.9, 1.7)))))
        root = base + off * (spread * (0.3 + 0.7 * (i % 2)))
        m.limb(root, root + off * (tall * lean) + Vector((0.0, 0.0, tall)), size * 0.34, 0.0, mat=CRUST, segments=4)


def crust(m, line, ragged=0.14, patches=0.0, seed=0, scale=3.4, verts=None):
    """Salt over what is already built: every face whose middle is lower than `line` (ragged by noise) turns to salt,
    and with patches > 0 also some of those that face the sky. verts: only the faces of these."""
    m.bm.normal_update()
    bare = {m.materials.index(n) for n in BARE if n in m.materials}
    faces = faces_of(verts) if verts is not None else list(m.bm.faces)
    index = m._index(CRUST, CRUST)
    for f in faces:
        if f.material_index in bare:
            continue
        c = f.calc_center_median()
        n = noise.noise(c * scale + Vector((seed * 2.9, seed * 0.7, 3.3)))
        if c.z + n * ragged * 2.0 < line or (patches > 0.0 and f.normal.z > 0.62
                                              and noise.noise(c * 2.3 + Vector((seed, 4.1, 9.7))) > 0.55 - patches):
            f.material_index = index


def close(m):
    """Every face turned the right way (the parts are closed shapes)."""
    bmesh.ops.recalc_face_normals(m.bm, faces=list(m.bm.faces))


class Spline:
    """A smooth line through points of the sagittal plane (x, y, z), walked by its length."""

    def __init__(self, points, steps=24):
        pts = [Vector(p) for p in points]
        line = []
        for k in range(len(pts) - 1):
            a, b, c, d = pts[max(k - 1, 0)], pts[k], pts[k + 1], pts[min(k + 2, len(pts) - 1)]
            for n in range(steps + (k == len(pts) - 2)):
                t = n / steps
                line.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t
                                   + (3 * b - a - 3 * c + d) * t ** 3))
        self.line = line
        self.far = [0.0]
        for a, b in zip(line, line[1:]):
            self.far.append(self.far[-1] + (b - a).length)
        self.length = self.far[-1]

    def at(self, s):
        """(point, tangent) `s` metres along it; beyond its ends it goes on straight."""
        line, far = self.line, self.far
        lo, hi = 0, len(far) - 1
        while hi - lo > 1:
            mid = (lo + hi) // 2
            if far[mid] <= s:
                lo = mid
            else:
                hi = mid
        span = max(far[hi] - far[lo], 1e-6)
        way = (line[hi] - line[lo]) / span
        return line[lo] + way * (s - far[lo]), way.normalized()

    def frame(self, s):
        """(point, out, side, tangent): out x side = tangent; out is the outer side of a tail that curls forward."""
        p, t = self.at(s)
        side = Vector((1.0, 0.0, 0.0))
        side = (side - t * side.dot(t)).normalized()
        return p, side.cross(t), side, t

    def matrix(self, s):
        p, out, side, t = self.frame(s)
        return Matrix.Translation(p) @ Matrix((out, side, t)).transposed().to_4x4()

    def nearest(self, co):
        """How far along it the point nearest to `co` is."""
        best, at = 1e9, 0.0
        for a, b, s in zip(self.line, self.line[1:], self.far):
            d = b - a
            k = min(1.0, max(0.0, (co - a).dot(d) / max(d.length_squared, 1e-9)))
            gap = (co - a - d * k).length_squared
            if gap < best:
                best, at = gap, s + d.length * k
        return at
