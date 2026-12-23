"""Builds the mage: a slender, faceless metal heroine of fire and blood under a hood, runes on her mask and body.

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/mage.py -- --out mods/core/models

The look is docs/images/mage/turnaround.png. Metres, the front is +Y (Godot -Z), `.L` is on -X, the tips of the feet
stand on the origin. The body is smooth shells over dark insides, open at the joints; plates, seams, runes and wear are
painted by mage_skin.py into the textures, and the game keeps the material of a textured surface, so the steel shines.
She has no "polearm" bone, so the game plays her own clips (mage_clips.py) instead of the hero's.
"""

import importlib.util
import math
import os
import random
import sys
import tempfile

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))


def load(name):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


skin = load("mage_skin")
Island, EMBER = skin.Island, skin.EMBER
METAL_SHEET, CLOTH_SHEET = (2048, 2048), (2048, 1024)
GLOW_ENERGY = 1.9
RNG = random.Random(11)

# Joints, the right side (+X).
HIP = Vector((0.0725, -0.016, 0.958))
KNEE = Vector((0.054, -0.014, 0.617))
ANKLE = Vector((0.040, -0.030, 0.188))
TIP = Vector((0.038, -0.016, 0.0))
SHOULDER = Vector((0.128, -0.014, 1.388))
ELBOW = Vector((0.177, -0.022, 1.188))
WRIST = Vector((0.252, 0.002, 0.950))
KNUCKLE = Vector((0.268, 0.014, 0.868))

# Glyphs as strokes in a unit box.
RUNES = [
    [(0, 0, 0, 1), (0, 1, 1, .6), (1, .6, 0, .3)],
    [(.5, 0, .5, 1), (.5, 1, 1, .7), (.5, .6, 0, .3)],
    [(0, 0, .5, 1), (.5, 1, 1, 0), (.25, .5, .75, .5)],
    [(0, 0, 0, 1), (1, 0, 1, 1), (0, .7, 1, .3)],
    [(0, 1, 1, 1), (1, 1, 0, .5), (0, .5, 1, 0)],
    [(.5, 0, .5, 1), (0, .75, .5, .45), (1, .75, .5, .45)],
    [(0, .5, .5, 1), (.5, 1, 1, .5), (1, .5, .5, 0), (.5, 0, 0, .5)],
    [(0, 0, 1, 1), (0, 1, 1, 0), (0, 0, 0, 1)],
    [(.5, 0, .5, 1), (0, 1, 1, 1), (0, .4, 1, .4)],
    [(0, 0, 0, 1), (0, 1, .8, .75), (0, .55, .8, .3)],
    [(1, 1, 0, .6), (0, .6, 1, .4), (1, .4, 0, 0)],
    [(0, 0, 0, .6), (0, .6, 1, 1), (1, 1, 1, .4)],
]


def mirrored(v, m=-1):
    return Vector((v[0] * m, v[1], v[2]))


def bump(x, width):
    return math.exp(-(x / width) ** 2)


def curve(points, x):
    """A smooth line through (x, y) points."""
    if x <= points[0][0]:
        return points[0][1]
    for (x0, y0), (x1, y1) in zip(points[:-1], points[1:]):
        if x <= x1:
            u = (x - x0) / (x1 - x0)
            u = u * u * (3 - 2 * u) * 0.5 + u * 0.5
            return y0 + (y1 - y0) * u
    return points[-1][1]


class Surface:
    """A tapering tube. sections: (place, side, front, back, shift to the front, sharpness), place from 0 at `a` to 1 at
    `b`. A point on it is (angle, place): 0 degrees is the front, 90 the side `side` (+1: +X). swell(angle, place) is
    added to the radius."""

    def __init__(self, a, b, sections, side=1, swell=None):
        self.a, self.b, self.rows, self.m, self.swell = Vector(a), Vector(b), sections, side, swell
        axis = (self.b - self.a).normalized()
        self.x = (Vector((1, 0, 0)) - axis * axis.x).normalized()
        self.y = axis.cross(self.x)
        if self.y.y < 0:
            self.y.negate()
        self.length = (self.b - self.a).length

    def section(self, t):
        rows = self.rows
        t = min(max(t, rows[0][0]), rows[-1][0])
        i = max(k for k in range(len(rows) - 1) if rows[k][0] <= t + 1e-9)
        p1, p2 = rows[i], rows[i + 1]
        p0, p3 = rows[max(i - 1, 0)], rows[min(i + 2, len(rows) - 1)]
        u = (t - p1[0]) / (p2[0] - p1[0])
        out = []
        for k in range(1, 6):
            s1 = (p2[k] - p0[k]) / (p2[0] - p0[0]) * (p2[0] - p1[0])
            s2 = (p3[k] - p1[k]) / (p3[0] - p1[0]) * (p2[0] - p1[0])
            out.append((2 * u**3 - 3 * u**2 + 1) * p1[k] + (u**3 - 2 * u**2 + u) * s1 +
                       (3 * u**2 - 2 * u**3) * p2[k] + (u**3 - u**2) * s2)
        return out

    def around(self, t):
        """Metres to a degree at this place."""
        side, front, back = self.section(t)[:3]
        r = (side + (front + back) / 2) / 2
        return max(2 * math.pi * r / 360, 1e-5)

    def at(self, angle, t, off=0.0):
        side, front, back, shift, sharp = self.section(t)
        a = math.radians(angle)
        s, c = math.sin(a), math.cos(a)
        deep = front if c >= 0 else back
        flat = Vector((math.copysign(abs(s) ** sharp, s) * side, math.copysign(abs(c) ** sharp, c) * deep))
        n = Vector((s / max(side, 1e-4), c / max(deep, 1e-4))).normalized() * (off + (self.swell(angle, t) if self.swell else 0))
        return self.a.lerp(self.b, t) + self.x * (flat.x + n.x) * self.m + self.y * (flat.y + n.y + shift)

    def out(self, angle, t):
        return (self.at(angle, t, 0.01) - self.at(angle, t)).normalized()


class Body:
    """The mesh of her: vertices with the bones they hang on, faces with their place in the textures."""

    def __init__(self):
        self.verts, self.shares, self.faces, self.uvs, self.tones, self.mats = [], [], [], [], [], []

    def vert(self, co, share):
        self.verts.append(Vector(co))
        self.shares.append({share: 1.0} if isinstance(share, str) else share)
        return len(self.verts) - 1

    def face(self, idx, uvs, out=None, tone=1.0, mat=0):
        if len(set(idx)) < 3:
            return
        a, b, c = (self.verts[i] for i in idx[:3])
        d = self.verts[idx[-1]]
        n = (b - a).cross(c - a) + (c - a).cross(d - a)
        if out is not None and n.dot(out) < 0:
            idx, uvs = idx[::-1], uvs[::-1]
        self.faces.append(list(idx))
        self.uvs.append([tuple(u) for u in uvs])
        self.tones.append(tone)
        self.mats.append(mat)

    # ---- smooth shapes

    def shell(self, surf, isle, share, lo, hi, rows=14, sides=28, lip=0.0045, off=0.0, half=False, tone=1.0):
        """A skin over the surface between place lo(angle) and hi(angle), its rims turned in by `lip`."""
        lo = lo if callable(lo) else (lambda a, v=lo: v)
        hi = hi if callable(hi) else (lambda a, v=hi: v)
        start = isle.a[0] if not half else 0
        angles = [start + 360 * k / sides for k in range(sides)]
        grid = []
        for i in range(-1, rows + 2):
            u = min(max(i / rows, 0), 1)
            deep = off - (lip if i in (-1, rows + 1) else 0)
            ring = []
            for a in angles:
                t = lo(a) + (hi(a) - lo(a)) * u
                p = surf.at(a, t, deep)
                ring.append((self.vert(p, share(p) if callable(share) else share), t))
            grid.append(ring)

        def place(a, t):
            if half:
                a = a if a <= 180 else 360 - a
            return isle.uv(a, t)

        for i in range(len(grid) - 1):
            rim = i in (0, len(grid) - 2)
            for k in range(sides):
                j = (k + 1) % sides
                a0, a1 = angles[k], angles[k] + 360 / sides
                quad = [grid[i][k], grid[i][j], grid[i + 1][j], grid[i + 1][k]]
                mid = (a0 + a1) / 2
                out = surf.out(mid, (quad[0][1] + quad[2][1]) / 2)
                if rim:
                    along = (surf.at(mid, 0.6) - surf.at(mid, 0.4)).normalized()
                    out = out * 0.02 + along * (-1 if i == 0 else 1)
                self.face([q[0] for q in quad], [place(a, q[1]) for a, q in zip((a0, a1, a1, a0), quad)], out, tone * (0.9 if rim else 1))

    def patch(self, surf, isle, share, top, bottom, a0, a1, thick=0.008, cols=18, rows=4, m=1, tone=1.0, bevel=0.0035):
        """A raised band over the surface from angle a0 to a1 between two curves (angle -> place)."""
        cuts = [0.0] + [i / rows for i in range(rows + 1)] + [1.0]
        grid = []
        for i, v in enumerate(cuts):
            ring = []
            for k in range(-1, cols + 2):
                u = min(max(k / cols, 0), 1)
                a = a0 + (a1 - a0) * u
                t = bottom(a) + (top(a) - bottom(a)) * v
                rim = i in (0, len(cuts) - 1)
                deep = -0.004 if rim or k in (-1, cols + 1) else thick
                pull = 0 if deep < 0 else bevel / surf.length
                tt = t + (pull if v == 0 else -pull if v == 1 else 0)
                ring.append((self.vert(surf.at(a * m, tt, deep), share), isle.uv(u, v)))
            grid.append(ring)
        centre = surf.at((a0 + a1) / 2 * m, (top((a0 + a1) / 2) + bottom((a0 + a1) / 2)) / 2, -0.03)
        for i in range(len(grid) - 1):
            for k in range(len(grid[0]) - 1):
                quad = [grid[i][k], grid[i][k + 1], grid[i + 1][k + 1], grid[i + 1][k]]
                u = min(max((k - 0.5) / cols, 0), 1)
                a = a0 + (a1 - a0) * u
                mid_t = (top(a) + bottom(a)) / 2
                mid = sum((self.verts[q[0]] for q in quad), Vector()) / 4
                out = surf.out(a * m, mid_t) * 0.5 + (mid - surf.at(a * m, mid_t, 0)).normalized()
                self.face([q[0] for q in quad], [q[1] for q in quad], out, tone)
        return centre

    def lathe(self, profile, axis, loc, share, sides=18, mat="steel", tone=1.0):
        """(radius, along) points turned round the axis through loc; closed at both ends."""
        z = Vector({"X": (1, 0, 0), "Y": (0, 1, 0), "Z": (0, 0, 1)}[axis]) if isinstance(axis, str) else axis.normalized()
        x = z.orthogonal().normalized()
        y = z.cross(x)
        loc = Vector(loc)
        profile = [(1e-4, profile[0][1])] + list(profile) + [(1e-4, profile[-1][1])]
        rings = [[self.vert(loc + z * h + (x * math.cos(a) + y * math.sin(a)) * r, share)
                  for a in (2 * math.pi * k / sides for k in range(sides))] for r, h in profile]
        lean = (profile[-1][1] - profile[0][1])
        for i in range(len(rings) - 1):
            (r0, h0), (r1, h1) = profile[i], profile[i + 1]
            for k in range(sides):
                j = (k + 1) % sides
                a = 2 * math.pi * (k + 0.5) / sides
                radial = x * math.cos(a) + y * math.sin(a)
                out = radial * (h1 - h0) * (1 if lean >= 0 else -1) - z * (r1 - r0) * (1 if lean >= 0 else -1)
                quad = [rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k]]
                self.face(quad, self.swatch(quad, mat, out), out, tone)

    def tube(self, points, radii, share, sides=8, mat="dark", tone=1.0):
        """Round, through the points; radii: one number or one for each."""
        points = [Vector(p) for p in points]
        radii = radii if isinstance(radii, (list, tuple)) else [radii] * len(points)
        first = (points[1] - points[0]).normalized()
        s = first.orthogonal().normalized()
        rings = []
        for i, p in enumerate(points):
            along = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
            s = (s - along * s.dot(along)).normalized()
            q = along.cross(s)
            rings.append([self.vert(p + (s * math.cos(a) + q * math.sin(a)) * radii[i], share)
                          for a in (2 * math.pi * k / sides for k in range(sides))])
        for i in range(len(rings) - 1):
            mid = (points[i] + points[i + 1]) / 2
            for k in range(sides):
                j = (k + 1) % sides
                quad = [rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k]]
                out = sum((self.verts[v] for v in quad), Vector()) / 4 - mid
                self.face(quad, self.swatch(quad, mat, out), out, tone)
        for ring, way in ((rings[0], -first), (rings[-1], (points[-1] - points[-2]).normalized())):
            self.face(ring, self.swatch(ring, mat, way), way, tone)

    def swatch(self, idx, mat, out):
        """UVs on a piece of plain steel, laid on by the direction the face looks in."""
        isle = SWATCHES[mat]
        pts = [self.verts[i] for i in idx]
        k = max(range(3), key=lambda i: abs(out[i]))
        flat = [(p[(k + 1) % 3], p[(k + 2) % 3]) if k != 1 else (p[0], p[2]) for p in pts]
        x0, y0 = min(p[0] for p in flat), min(p[1] for p in flat)
        w, h = max(p[0] for p in flat) - x0, max(p[1] for p in flat) - y0
        size = min(1.0, isle.size / max(w, h, 1e-6))
        # The same offset for faces side by side keeps the grain whole over most of a part.
        ox = (x0 * 7.3) % 1 * max(isle.size - w * size, 0)
        oy = (y0 * 3.1) % 1 * max(isle.size - h * size, 0)
        return [isle.uv((p[0] - x0) * size + ox, (p[1] - y0) * size + oy) for p in flat]

    def solid(self, points, share, bevel=0.003, mat="steel", tone=1.0):
        """The hull of the points with bright, worn chamfers."""
        bm = bmesh.new()
        for p in points:
            bm.verts.new(p)
        hull = bmesh.ops.convex_hull(bm, input=bm.verts)
        bmesh.ops.delete(bm, geom=list({g for g in hull["geom_interior"] + hull["geom_unused"] if isinstance(g, bmesh.types.BMVert)}),
                         context="VERTS")
        bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(4), verts=bm.verts, edges=bm.edges)
        flag = bm.faces.layers.int.new("old")
        for f in bm.faces:
            f[flag] = 1
        chamfers = set()
        if bevel:
            res = bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=1, affect="EDGES", profile=0.5, clamp_overlap=True)
            chamfers = set(res["faces"])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.verts.index_update()
        base = len(self.verts)
        for v in bm.verts:
            self.vert(v.co, share)
        for f in bm.faces:
            idx = [base + v.index for v in f.verts]
            light = tone * (0.92 + 0.16 * max(f.normal.z, -0.6))
            self.face(idx, self.swatch(idx, "edge" if f in chamfers and mat == "steel" else mat, f.normal), f.normal, light)
        bm.free()

    def disc(self, at, radius, width, share, m=1):
        """A joint drum along X: a dark barrel between two bright caps with rings turned in them."""
        self.lathe([(radius * 0.86, -width / 2), (radius * 0.86, width / 2)], "X", at, share, 22, "dark", 1.0)
        for s in (-1, 1):
            c = Vector(at) + Vector((s * width / 2, 0, 0))
            rim = [(radius, -0.006), (radius, 0.0015), (radius * 0.90, 0.0045), (radius * 0.62, 0.0045), (radius * 0.58, 0.0020),
                   (radius * 0.50, 0.0020), (radius * 0.46, 0.0055), (radius * 0.24, 0.0065)]
            self.lathe([(r, h * s) for r, h in rim], "X", c, share, 22, "steel", 1.12)

    def sheet(self, grid, isle, share, uv, mat=1, tone=None, thick=0.0, ring=False, out=None):
        """Cloth through a grid of points. uv(i, j) in the island; `thick` adds a lining, darker, inside."""
        rows, cols = len(grid), len(grid[0])
        span = cols if ring else cols - 1

        def p(i, j):
            i = min(max(i, 0), rows - 1)
            return grid[i][j % cols] if ring else grid[i][min(max(j, 0), cols - 1)]

        layers = []
        for k in range(2 if thick else 1):
            layer = []
            for i in range(rows):
                row = []
                for j in range(cols):
                    q = Vector(p(i, j))
                    if k:
                        n = (p(i, j + 1) - p(i, j - 1)).cross(p(i + 1, j) - p(i - 1, j))
                        n = n.normalized() if n.length > 1e-9 else Vector()
                        if out(q, n) < 0:
                            n = -n
                        q -= n * thick
                    row.append(self.vert(q, share(i, j, q)))
                layer.append(row)
            layers.append(layer)
        for i in range(rows - 1):
            for j in range(span):
                k = (j + 1) % cols
                place = [isle.uv(*uv(i, j)), isle.uv(*uv(i, j + 1)), isle.uv(*uv(i + 1, j + 1)), isle.uv(*uv(i + 1, j))]
                t = tone(i, j) if tone else 1.0
                for n, layer in enumerate(layers):
                    quad = [layer[i][j], layer[i][k], layer[i + 1][k], layer[i + 1][j]]
                    a, b, c, d = (self.verts[v] for v in quad)
                    way = (c - a).cross(d - b)
                    mid = (a + b + c + d) / 4
                    if out and out(mid, way) < 0:
                        way = -way
                    self.face(quad, place, -way if n else way, t * (0.24 if n else 1), mat)
        if thick:
            for i, edge in ((0, True), (rows - 1, True)):
                for j in range(span):
                    k = (j + 1) % cols
                    quad = [layers[0][i][j], layers[0][i][k], layers[1][i][k], layers[1][i][j]]
                    way = p(i, j) - p(1 if i == 0 else rows - 2, j)
                    self.face(quad, [isle.uv(*uv(i, j)), isle.uv(*uv(i, j + 1))] * 2, way, 1.15, mat)


# ---------------------------------------------------------------- the surfaces


def torso_swell(a, z):
    a = abs((a + 180) % 360 - 180)
    bust = 0.0245 * bump(a - 28, 19) * bump(z - 1.352, 0.034 if z > 1.352 else 0.028)
    seat = 0.036 * bump(a - 146, 27) * bump(z - 0.978, 0.052)
    spine_groove = -0.006 * bump(a - 180, 9) * (z > 1.05)
    ribs = 0.004 * bump(a - 45, 30) * bump(z - 1.285, 0.02)
    return bust + seat + spine_groove + ribs


TORSO = Surface((0, 0, 0), (0, 0, 1), [
    (0.892, 0.018, 0.020, 0.040, -0.006, 1.0), (0.925, 0.066, 0.042, 0.070, -0.006, 0.95),
    (0.970, 0.098, 0.052, 0.080, -0.006, 0.93), (1.025, 0.106, 0.053, 0.076, -0.006, 0.95),
    (1.075, 0.098, 0.052, 0.064, -0.005, 0.97), (1.120, 0.082, 0.049, 0.053, -0.003, 1.0),
    (1.165, 0.067, 0.046, 0.046, -0.001, 1.0), (1.205, 0.0615, 0.045, 0.044, 0.0, 1.0),
    (1.250, 0.068, 0.049, 0.047, 0.0, 1.0), (1.300, 0.083, 0.055, 0.053, -0.002, 0.97),
    (1.350, 0.096, 0.056, 0.058, -0.005, 0.95), (1.395, 0.099, 0.050, 0.058, -0.008, 0.95),
    (1.430, 0.078, 0.042, 0.050, -0.010, 1.0), (1.462, 0.040, 0.032, 0.038, -0.012, 1.0)], swell=torso_swell)


def mask_swell(a, z):
    a = abs((a + 180) % 360 - 180)
    cheek = -0.0060 * bump(a - 62, 13) * bump(z - 1.612, 0.026)
    eye = -0.0030 * bump(a - 44, 14) * bump(z - 1.678 - (a - 44) * 0.0004, 0.008)
    blade = 0.0025 * bump(a - 22, 12) * bump(z - 1.62, 0.04)
    return cheek + eye + blade


# The mask: sharp down the middle, round at the brow, a blade at the chin. place = height above the ground.
MASK = Surface((0, 0, 0), (0, 0, 1), [
    (1.549, 0.003, 0.034, 0.004, 0.0, 1.2), (1.568, 0.0165, 0.042, 0.022, 0.0, 1.22),
    (1.592, 0.0330, 0.050, 0.040, 0.0, 1.20), (1.625, 0.0505, 0.058, 0.057, 0.0, 1.13),
    (1.660, 0.0625, 0.066, 0.068, 0.0, 1.08), (1.695, 0.0635, 0.065, 0.076, 0.0, 1.03),
    (1.728, 0.057, 0.055, 0.075, 0.0, 1.0), (1.756, 0.041, 0.038, 0.060, -0.002, 1.0),
    (1.776, 0.014, 0.012, 0.026, -0.006, 1.0)], swell=mask_swell)

NECK = Surface((0, -0.014, 1.425), (0, -0.004, 1.600), [
    (0, 0.034, 0.030, 0.034, 0, 1), (0.35, 0.026, 0.024, 0.028, 0, 1), (0.7, 0.025, 0.023, 0.028, 0, 1),
    (1, 0.030, 0.026, 0.034, 0, 1)])

THIGH_ROWS = [(-0.14, 0.046, 0.044, 0.050, 0, 1), (0.0, 0.0680, 0.055, 0.074, 0, 0.99), (0.14, 0.0715, 0.0585, 0.079, 0, 0.97),
              (0.32, 0.0625, 0.0565, 0.064, 0, 0.94), (0.58, 0.0515, 0.050, 0.054, 0, 0.94), (0.82, 0.0410, 0.044, 0.045, 0, 0.95),
              (0.94, 0.0385, 0.041, 0.041, 0, 0.97), (1.0, 0.034, 0.036, 0.036, 0, 1)]
SHIN_ROWS = [(0.0, 0.031, 0.030, 0.032, 0, 1), (0.10, 0.0395, 0.034, 0.046, 0, 0.95), (0.24, 0.0445, 0.035, 0.060, 0, 0.93),
             (0.40, 0.0375, 0.033, 0.052, 0, 0.92), (0.60, 0.0265, 0.029, 0.037, 0, 0.92), (0.80, 0.0190, 0.025, 0.027, 0, 0.94),
             (0.93, 0.0170, 0.022, 0.023, 0, 0.96), (1.0, 0.015, 0.018, 0.018, 0, 1)]
UPPER_ROWS = [(-0.12, 0.024, 0.026, 0.026, 0, 1), (0.05, 0.031, 0.033, 0.034, 0, 1), (0.35, 0.0305, 0.033, 0.033, 0, 0.97),
              (0.65, 0.0275, 0.030, 0.030, 0, 0.95), (0.88, 0.0255, 0.028, 0.028, 0, 0.95), (1.0, 0.020, 0.022, 0.022, 0, 1)]
FORE_ROWS = [(0.0, 0.017, 0.019, 0.019, 0, 1), (0.10, 0.0285, 0.028, 0.029, 0, 0.95), (0.26, 0.0330, 0.031, 0.032, 0, 0.93),
             (0.50, 0.0275, 0.028, 0.028, 0, 0.93), (0.75, 0.0205, 0.023, 0.022, 0, 0.94), (0.90, 0.0185, 0.021, 0.020, 0, 0.96),
             (1.0, 0.013, 0.014, 0.014, 0, 1)]


def fore_swell(a, t):
    return -0.0055 * bump(((a + 180) % 360 - 180) - 2, 17) * bump(t - 0.57, 0.24)


def limb(rows, a, b, m, swell=None):
    return Surface(mirrored(a, m), mirrored(b, m), rows, m, swell)


THIGH, SHIN = limb(THIGH_ROWS, HIP, KNEE, 1), limb(SHIN_ROWS, KNEE, ANKLE, 1)
UPPER, FORE = limb(UPPER_ROWS, SHOULDER, ELBOW, 1), limb(FORE_ROWS, ELBOW, WRIST, 1, fore_swell)


# ---------------------------------------------------------------- the paint

def around(surf):
    return surf.around


def flat(w):
    return lambda t: w


ISLES = {
    "torso": Island("torso", (0, 180), (0.892, 1.462), TORSO.around, 1.0, 1.15),
    "mask": Island("mask", (0, 180), (1.549, 1.776), MASK.around, 1.0, 1.9),
    "neck": Island("neck", (0, 180), (0, 1), NECK.around, NECK.length),
    "thigh": Island("thigh", (-90, 270), (-0.14, 1.0), THIGH.around, THIGH.length),
    "shin": Island("shin", (-90, 270), (0, 1), SHIN.around, SHIN.length),
    "upper": Island("upper", (-90, 270), (-0.12, 1), UPPER.around, UPPER.length),
    "fore": Island("fore", (-90, 270), (0, 1), FORE.around, FORE.length),
    "belt": Island("belt", (0, 1), (0, 1), flat(0.30), 0.045, 1.2),
    "belt2": Island("belt2", (0, 1), (0, 1), flat(0.26), 0.030, 1.2),
    "bust": Island("bust", (0, 1), (0, 1), flat(0.11), 0.036, 1.4),
}
SWATCHES = {}
for _name, _size in (("steel", 0.16), ("dark", 0.09), ("edge", 0.06), ("glow", 0.02), ("coal", 0.02), ("bone", 0.05)):
    SWATCHES[_name] = Island(_name, (0, _size), (0, _size), flat(1.0), 1.0)
    SWATCHES[_name].size = _size
CLOTHS = {
    "cloak.R": Island("cloak.R", (0, 1), (0, 1), flat(0.24), 1.29, 1.0, True),
    "cloak.L": Island("cloak.L", (0, 1), (0, 1), flat(0.24), 1.29, 1.0, True),
    "hood": Island("hood", (0, 1), (0, 1), flat(0.36), 0.42, 1.0, True),
    "shawl": Island("shawl", (0, 1), (0, 1), flat(0.80), 0.16, 0.8, True),
}


def sym(half):
    return half + [(-a, t) for a, t in reversed(half) if a > 0.01]


def paint_torso(p):
    # The dark weave of cables in the hips, under the belts.
    for i in range(13):
        p.groove([(30 + i * 7, 0.92), (38 + i * 7, 1.085)], 0.0016, 0.0022, 0.35)
    for z in (0.955, 0.985, 1.015, 1.045):
        p.groove([(24, z), (118, z + 0.012)], 0.0010, 0.0014, 0.15)
    p.vein([(52, 1.050), (60, 0.945)], 0.0050, 0.9)
    # Scales of the flank and the ribs, row over row.
    for i in range(9, -1, -1):
        z = 1.098 + i * 0.0325
        for j in range(6):
            a = 47 + 25 * j + (i % 2) * 12.5
            if a > 162 or (z > 1.33 and a < 92):
                continue
            tone = 0.62 + 0.07 * ((i * 3 + j * 5) % 4)
            p.panel([(a - 13, z - 0.010), (a - 1, z - 0.021), (a + 12, z - 0.012), (a + 13, z + 0.010), (a, z + 0.019), (a - 12, z + 0.013)],
                    tone, 0.0032, 0.0040, 0.0008, wear=0.7)
    # The belly: one interlocking segment over another.
    for i in range(6):
        z = 1.000 + i * 0.0455
        w = 1.0 - 0.05 * abs(i - 3)
        p.panel(sym([(0, z), (11 * w, z), (19 * w, z + 0.011), (34 * w, z + 0.013), (45 * w, z + 0.030), (39 * w, z + 0.0565),
                     (20 * w, z + 0.0555), (12 * w, z + 0.0450), (0, z + 0.0450)]), 0.80 + 0.03 * i, 0.0036, 0.0032, 0.0007)
        p.groove([(12 * w, z + 0.005), (12 * w, z + 0.041)], 0.0005, 0.0006, 0.12)
    # Blood runs up both sides of it.
    p.vein([(47, 1.030), (49, 1.090), (53, 1.150), (58, 1.205), (66, 1.262)], 0.0046, 1.0, 0.009)
    p.vein([(40, 1.262), (50, 1.292)], 0.0036, 0.9)
    # The rib plates close under the bust.
    p.panel([(9, 1.322), (24, 1.333), (62, 1.318), (96, 1.336), (100, 1.306), (70, 1.268), (54, 1.258), (30, 1.290), (12, 1.306)], 0.80, 0.0042, 0.0034)
    for line in ([(24, 1.332), (72, 1.272)], [(46, 1.326), (88, 1.290)], [(40, 1.280), (62, 1.318)], [(54, 1.262), (82, 1.326)]):
        p.groove(line, 0.0008, 0.0014)
    p.panel(sym([(0, 1.268), (8, 1.274), (14, 1.296), (9, 1.314), (0, 1.318)]), 0.95, 0.0046, 0.0032)
    # The bust: a bright crown over darker facets.
    p.panel([(9, 1.366), (30, 1.352), (60, 1.360), (84, 1.366), (86, 1.340), (64, 1.322), (38, 1.317), (16, 1.330)], 0.74, 0.0030, 0.0030)
    for line in ([(30, 1.352), (38, 1.318)], [(56, 1.358), (62, 1.323)], [(14, 1.342), (84, 1.350)]):
        p.groove(line, 0.0007, 0.0011)
    p.panel([(84, 1.402), (66, 1.420), (40, 1.428), (34, 1.404), (60, 1.396)], 0.66)
    p.panel([(7, 1.440), (34, 1.444), (28, 1.404), (12, 1.398)], 0.62)
    p.vein([(30, 1.424), (44, 1.412)], 0.0030, 0.7)
    # The lock on the breastbone.
    p.panel(sym([(0, 1.322), (7, 1.328), (9, 1.350), (17, 1.358), (17, 1.366), (9, 1.372), (10, 1.392), (24, 1.424), (14, 1.428), (4, 1.404), (0, 1.402)]),
            1.05, 0.0050, 0.0028, base=0.002)
    p.groove([(0, 1.33), (0, 1.40)], 0.0006, 0.0006)
    p.glyph((0, 1.383), 0.012, RUNES[6], level=0.9)
    # The back: feathers of steel on both sides of the spine.
    for i in range(11, -1, -1):
        z = 1.072 + i * 0.0305
        p.panel([(171, z - 0.012), (150, z - 0.004), (134, z + 0.010), (134, z + 0.032), (152, z + 0.026), (171, z + 0.018)],
                0.60 + 0.06 * (i % 3), 0.0036, 0.0036, 0.0008, wear=0.8)
    p.vein([(116, 1.262), (112, 1.215), (118, 1.175)], 0.0036, 0.8)
    # The seat: dark curved plates with fine seams, nothing to look at.
    p.panel([(178.5, 0.900), (178.5, 1.030), (160, 1.060), (112, 1.066), (98, 1.010), (100, 0.950), (118, 0.905), (150, 0.893)], 0.50, 0.0022, 0.0030, wear=0.5)
    for line in ([(100, 1.000), (128, 0.985), (152, 0.945), (164, 0.900)], [(106, 1.040), (138, 1.022), (164, 0.985), (177, 0.940)],
                 [(140, 1.058), (166, 1.034), (177, 1.004)], [(116, 0.990), (120, 0.940), (136, 0.905)]):
        p.groove(line, 0.0008, 0.0012, 0.16)
    # The keel in front.
    p.panel(sym([(0, 0.893), (30, 0.900), (27, 0.935), (31, 0.985), (26, 1.012), (0, 1.012)]), 0.88, 0.0036, 0.0036)
    p.ridge([(0, 0.90), (0, 1.0)], 0.018, 0.0018)


def paint_mask(p):
    face = sym([(0, 1.549), (30, 1.555), (46, 1.575), (47, 1.599), (39, 1.626), (31, 1.647), (26, 1.663), (40, 1.6715), (62, 1.6875),
                (84, 1.697), (110, 1.700), (110, 1.752), (60, 1.776), (0, 1.776)])
    jaw = [(66, 1.570), (82, 1.564), (112, 1.592), (112, 1.642), (92, 1.642), (75, 1.625), (65, 1.600)]
    cheek = [(33, 1.6585), (46, 1.6660), (66, 1.6765), (90, 1.684), (112, 1.686), (112, 1.655), (90, 1.654), (70, 1.644), (62, 1.624), (60, 1.602),
             (62, 1.580), (56, 1.588), (56, 1.608), (47, 1.634), (38, 1.647)]
    p.panel(jaw, 0.62, 0.0026, 0.0030)
    p.groove([(76, 1.620), (90, 1.585)], 0.0005, 0.0009)
    p.panel(cheek, 0.84, 0.0034, 0.0026, 0.0005)
    p.panel(face, 1.0, 0.0034, 0.0026, 0.0005, grad=0.10)
    p.ridge([(0, 1.549), (0, 1.776)], 0.013, 0.0022, 0.20)
    p.groove([(16, 1.7755), (24, 1.742), (46, 1.716), (100, 1.722)], 0.00045, 0.0007, 0.14)
    p.groove([(8, 1.690), (24, 1.700), (46, 1.716)], 0.00045, 0.0007, 0.14)
    # The eyes: narrow, slanted, burning out of a dark cut.
    p.slot([(23, 1.6620), (40, 1.6690), (64, 1.6860), (76, 1.6930), (60, 1.6905), (42, 1.6825), (28, 1.6720)], 0.0022, 0.0012)
    p.ember([(28, 1.6665), (42, 1.6728), (60, 1.6855), (66, 1.6890), (55, 1.6870), (42, 1.6795), (32, 1.6715)], 1.0, 0.005)
    # The stone in the brow.
    gem = [(0, 1.7040), (7.5, 1.7230), (0, 1.7450), (-7.5, 1.7230)]
    p.slot([(0, 1.7015), (9.0, 1.7230), (0, 1.7480), (-9.0, 1.7230)], 0.0012, 0.0008)
    p.vein(gem + gem[:1], 0.0016, 1.0, 0.006, False)
    p.ember([(0, 1.7130), (3.6, 1.7230), (0, 1.7345), (-3.6, 1.7230)], 0.9, 0.0)
    # Script: an arc over each brow, a line down the blade of the nose, tears under the eyes, small marks at the temple.
    for i in range(8):
        a = 18 + i * 8.6
        p.glyph((a, 1.7065 + 0.00030 * a - 0.0030 * bump(i - 1, 2) + 0.004), 0.0088, RUNES[(i * 5 + 3) % 12], 0.00095, 0.75, 0.0025)
    for i in range(5):
        a = 30 + i * 11
        p.glyph((a, 1.7360 + 0.0008 * i - 0.00006 * a), 0.0080 - 0.0004 * i, RUNES[(i * 7 + 4) % 12], 0.00085, 0.48, 0.002)
    for i in range(7):
        z = 1.6500 - i * 0.0120
        p.glyph((15.5 + 1.8 * i + 0.30 * i * i, z), 0.0086 - 0.0003 * i, RUNES[(i * 7 + 1) % 12], 0.00095, 0.80 - 0.05 * i, 0.0025)
    for i in range(4):
        p.glyph((52 + i * 13.5, 1.6620 + 0.0024 * i), 0.0082, RUNES[(i * 5 + 8) % 12], 0.0009, 0.62, 0.002)
    for i in range(3):
        p.glyph((53.0 + 2.6 * i, 1.6400 - i * 0.0125), 0.0070, RUNES[(i * 4 + 2) % 12], 0.0008, 0.62, 0.002)


def paint_neck(p):
    for i in range(12):
        t = 0.02 + i * 0.082
        p.panel(sym([(0, t), (26, t + 0.01), (30, t + 0.06), (0, t + 0.066)]), 0.55 + 0.03 * (i % 3), 0.0016, 0.0016, 0.0005)
    for a in (64, 82, 104, 128, 152):
        p.ridge([(a, 0), (a - 6, 1)], 0.006, 0.0030, 0.35)
    p.vein([(42, 0), (39, 0.5), (47, 1)], 0.0044, 1.0, 0.008)


def paint_thigh(p):
    p.panel([(-89, -0.14), (269, -0.14), (269, 1.0), (-89, 1.0)], 0.93, 0.0, 0.001, wear=0.0, grad=0.0, shade=0.0)
    for a in (17, 48):
        p.ridge([(a, 0.02), (a * 0.9 - 2, 0.93)], 0.024, 0.0030, 0.16)
    p.ridge([(118, 0.30), (112, 0.93)], 0.030, 0.0026, 0.08)
    g = dict(width=0.0008, deep=0.0013)
    for line in ([(-14, 0.20), (-12, 0.60), (-20, 0.93)], [(-14, 0.24), (-50, 0.42), (-82, 0.36)], [(-50, 0.42), (-58, 0.93)],
                 [(17, 0.12), (30, 0.20), (76, 0.40), (140, 0.34), (196, 0.40), (262, 0.30)], [(76, 0.40), (70, 0.70), (82, 0.93)],
                 [(140, 0.34), (134, 0.62), (150, 0.78), (146, 0.93)], [(196, 0.40), (204, 0.72), (196, 0.93)], [(134, 0.62), (82, 0.72)]):
        p.groove(line, **g)
    p.groove([(17, 0.30), (26, 0.36)], 0.0010, 0.0014)
    p.panel([(17, 0.13), (46, 0.02), (52, 0.05), (52, 0.28), (30, 0.19)], 1.02, 0.0022, 0.0028, 0.0006)
    p.panel([(-12, 0.90), (12, 0.90), (15, 0.83), (8, 0.78), (-8, 0.78), (-15, 0.83)], 1.05, 0.0018, 0.0022)
    p.ember([(-3, 0.842), (3, 0.842), (3, 0.868), (-3, 0.868)], 0.75, 0.003)
    # The hinge plate on the hip.
    for r in (0.029, 0.017):
        p.ring((92, 0.115), r, 0.0009, 0.0014)
    p.bolt((92, 0.115), 0.005)
    for i in range(15):  # a column of script down the front of the outside
        p.glyph((58 - 0.2 * i, 0.27 + i * 0.0345), 0.0098, RUNES[(i * 5 + 2) % 12], 0.0011, 0.78 - 0.02 * i, 0.0032, flip=True)
    for a, t in ((38, 0.10), (100, 0.44), (60, 0.88), (190, 0.46), (-40, 0.50)):
        p.bolt((a, t), 0.0020)


def paint_shin(p):
    p.panel([(-89, 0), (269, 0), (269, 1.0), (-89, 1.0)], 0.93, 0.0, 0.001, wear=0.0, grad=0.0, shade=0.0)
    for a in (-24, 24):
        p.ridge([(a, 0.10), (a * 0.9, 0.93)], 0.017, 0.0030, 0.20)
    for a in (90, 270 - 0.5, -89.5):
        p.ridge([(a, 0.12), (a, 0.93)], 0.024, 0.0022, 0.08)
    for m in (-1, 1):
        def q(line, m=m):
            return [((a if m > 0 else 180 - a) if a > 60 else a * m, t) for a, t in line]
        p.groove(q([(26, 0.24), (50, 0.20), (89, 0.11)]))
        p.groove(q([(24, 0.30), (52, 0.27), (89, 0.21)]))
        p.groove(q([(52, 0.27), (44, 0.62), (34, 0.93)]))
        lens = [(44, 0.385), (50, 0.375), (52, 0.40), (47, 0.490), (43, 0.480)]
        p.slot([(a * m, t) for a, t in lens], 0.0030)
        p.vein([(47.5 * m, 0.392), (45.5 * m, 0.476)], 0.0036, 1.0, 0.007, False)
    p.groove([(150, 0.10), (142, 0.30), (166, 0.52), (180, 0.93)])
    p.groove([(210, 0.10), (218, 0.30), (194, 0.52), (180, 0.93)])
    p.groove([(142, 0.30), (92, 0.40)])
    p.groove([(218, 0.30), (268, 0.40)])
    for i in range(7):
        p.glyph((0, 0.275 + i * 0.043), 0.0128 - 0.0004 * i, RUNES[(i * 7 + 4) % 12], 0.0013, 0.70 - 0.05 * i, 0.003, flip=True)
    for i in range(5):
        p.glyph((100, 0.44 + i * 0.045), 0.0100, RUNES[(i * 3 + 5) % 12], 0.0011, 0.50, 0.003, flip=True)
    p.panel([(-80, 0.955), (268, 0.955), (268, 0.885), (-80, 0.885)], 1.0, 0.0012, 0.0016, 0.0004)


def paint_upper(p):
    p.panel([(-89, -0.12), (269, -0.12), (269, 1), (-89, 1)], 0.88, 0.0, 0.001, wear=0.0, grad=0.0, shade=0.0)
    p.ridge([(62, 0.0), (58, 0.88)], 0.018, 0.0026, 0.16)
    p.ridge([(-30, 0.1), (-26, 0.88)], 0.018, 0.0022, 0.10)
    for line in ([(40, 0.10), (62, 0.32), (128, 0.36), (170, 0.12)], [(62, 0.32), (74, 0.88)], [(10, 0.0), (14, 0.60), (4, 0.88)],
                 [(150, 0.24), (156, 0.88)], [(214, 0.1), (218, 0.88)], [(14, 0.60), (-30, 0.66), (-88, 0.58)]):
        p.groove(line)
    for i in range(6):
        p.glyph((92, 0.44 + i * 0.066), 0.0108, RUNES[(i * 4 + 1) % 12], 0.0012, 0.66, 0.0032, flip=True)
    p.vein([(38, 0.14), (36, 0.30)], 0.0030, 0.7)


def paint_fore(p):
    p.panel([(-89, 0), (269, 0), (269, 1), (-89, 1)], 0.95, 0.0, 0.001, wear=0.0, grad=0.0, shade=0.0)
    p.ridge([(82, 0.10), (88, 0.90)], 0.020, 0.0030, 0.18)
    p.ridge([(-58, 0.10), (-54, 0.90)], 0.016, 0.0024, 0.14)
    p.panel([(-20, 0.08), (20, 0.08), (22, 0.22), (14, 0.26), (-14, 0.26), (-22, 0.22)], 1.06, 0.0024, 0.0022)
    p.bolt((0, 0.17), 0.0022)
    p.slot([(-15, 0.30), (16, 0.30), (21, 0.40), (17, 0.84), (-10, 0.84), (-19, 0.42)], 0.0050, 0.0016)
    p.vein([(5, 0.325), (4, 0.815)], 0.0058, 1.0, 0.009, False)
    p.ridge([(-8, 0.33), (-5, 0.82)], 0.0030, 0.0030, 0.9)
    for line in ([(54, 0.08), (50, 0.40), (40, 0.90)], [(140, 0.06), (150, 0.44), (138, 0.90)], [(210, 0.10), (204, 0.90)],
                 [(50, 0.40), (88, 0.50), (150, 0.44)]):
        p.groove(line)
    for i in range(7):
        p.glyph((108, 0.50 + i * 0.054 if i > 2 else 0.17 + i * 0.075), 0.0105, RUNES[(i * 7 + 3) % 12], 0.0012, 0.72, 0.0032, flip=True)
    p.panel([(-89, 0.875), (269, 0.875), (269, 0.93), (-89, 0.93)], 1.05, 0.0014, 0.0016, 0.0004)


def paint_belt(p):
    p.panel([(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)], 1.02, 0.001, 0.003, 0.0002, grad=0.35)
    p.ridge([(0, 0.62), (1, 0.62)], 0.014, 0.0020, 0.18)
    p.groove([(0.27, 0), (0.24, 1)], 0.0008, 0.0014)
    p.groove([(0.70, 0), (0.74, 1)], 0.0008, 0.0014)
    p.bolt((0.31, 0.32), 0.0026)
    p.bolt((0.215, 0.32), 0.0026)
    for i in range(6):
        p.glyph((0.345 + i * 0.042, 0.34), 0.0110, RUNES[(i * 3 + 1) % 12], 0.0012, 0.72, 0.003)


def paint_plain(tone):
    def paint(p):
        p.panel([(0, 0), (1, 0), (1, 1), (0, 1)], tone, 0.001, 0.003, 0.0002, grad=0.40)
        p.ridge([(0, 0.55), (1, 0.55)], 0.012, 0.0016, 0.12)
    return paint


def paint_swatches():
    for name, tone, metal, rough in (("steel", 0.98, 0.70, 0.30), ("edge", 1.35, 0.70, 0.24), ("bone", 0.76, 0.70, 0.34)):
        p = SWATCHES[name]
        p.color[:] = skin.STEEL * tone
        p.metal[:], p.rough[:] = metal, rough
    p = SWATCHES["dark"]
    p.color[:] = skin.DARK * 1.45
    p.metal[:], p.rough[:] = 0.8, 0.34
    p = SWATCHES["glow"]
    p.color[:], p.metal[:] = EMBER * 0.5, 0
    p.glow[:] = EMBER + (skin.HOT - EMBER) * 0.15
    p = SWATCHES["coal"]
    p.color[:], p.metal[:] = EMBER * 0.45, 0
    p.glow[:] = EMBER * 0.62


BORDER = 0.735  # the band of script on the cloak, share of its length


def paint_cloak(seed):
    def paint(p):
        rng = np.random.default_rng(seed)
        H, W = p.H, p.W
        u = np.linspace(0, 1, W)
        v = np.linspace(0, 1, H)[:, None]
        # Script between two lines, faint, like a thread gone bright.
        thread = np.array((0.80, 0.50, 0.40))
        for dv in (-0.026, 0.026):
            p.vein([(0, BORDER + dv), (1, BORDER + dv)], 0.0026, 0.0, 0, False)
            y = BORDER + dv
            band = np.exp(-(((v - y) * p.long) / 0.0013) ** 2)
            p.color[:] = p.color * (1 - 0.75 * band[..., None]) + thread * 0.75 * band[..., None]
            p.glow[:] += np.array((0.16, 0.07, 0.045)) * band[..., None]
        for i in range(8):
            p.glyph((0.075 + i * 0.121, BORDER), 0.034, RUNES[(i * 5 + seed) % 12], 0.0034, 0.42, 0.003, color=np.array((1.0, 0.52, 0.36)), flip=True)
        # Burnt towards the hem, torn off along it.
        cut = 0.925 + 0.045 * np.interp(u, np.linspace(0, 1, 6), rng.uniform(-1, 1, 6)) + 0.05 * (u - 0.5) * (1 if seed % 2 else -1)
        teeth = np.interp(u, np.linspace(0, 1, 19), rng.uniform(-1, 1, 19))
        fray = np.interp(u, np.linspace(0, 1, 70), rng.uniform(-1, 1, 70))
        cut += 0.030 * teeth + 0.0055 * fray
        for _ in range(3):  # long rents
            x, w = rng.uniform(0.12, 0.9), rng.uniform(0.020, 0.045)
            cut -= rng.uniform(0.02, 0.045) * np.clip(1 - np.abs(u - x) / w, 0, 1)
        cut = np.minimum(cut, 0.995)
        far = (cut[None] - v) * p.long
        slope = np.gradient(cut) * p.long / (p.wide(0) / W)
        far = far / np.sqrt(1 + np.minimum(slope, 2.5) ** 2)[None]
        sides = np.minimum(u, 1 - u)[None] * p.wide(0) + 0.0015 * skin.noise(rng, H, W, H / 14, 1) - 0.0016
        nick = skin.noise(rng, H, W, H / 26, 1)
        sides = sides - 0.010 * np.clip(nick - 0.72, 0, 1) / 0.28
        p.alpha[:] = np.clip(0.5 + np.minimum(far, sides) / 0.0012, 0, 1)
        rough = far + 0.006 * skin.noise(rng, H, W, H / 16, W / 16)
        char = np.exp(-np.maximum(rough, 0) / 0.075)[..., None]
        p.color[:] = p.color * (1 - 0.80 * char) + np.array((0.10, 0.065, 0.06)) * 0.80 * char
        live = np.exp(-np.maximum(far + 0.0015 * skin.noise(rng, H, W, H / 9, W / 9), 0) / 0.0036)
        warm = np.exp(-np.maximum(far, 0) / 0.016)
        p.glow[:] = np.maximum(p.glow, live[..., None] * (EMBER * 1.0 + (skin.HOT - EMBER) * (live[..., None] ** 3)) + warm[..., None] * EMBER * 0.10)
        # The weight of the folds.
        p.color *= (1 - 0.10 * np.sin(u * 9 + 0.5 + v * 1.6) ** 2 * (0.4 + 0.6 * v))[..., None]
    return paint


def paint_hood(p):
    # u: from the crown to the bottom, v: from the rim to the back.
    for v in (0.045, 0.060):
        p.groove([(0, v), (1, v)], 0.0009, 0.0008, 0.10)
    p.groove([(0.30, 0.06), (0.32, 0.62), (0.16, 1.0)], 0.0006, 0.0006, 0.10)
    p.ridge([(0, 0), (0, 1)], 0.010, 0.0020, 0.16)
    for i in range(11):
        u = 0.055 + i * 0.058
        p.glyph((u, 0.105), 0.0150, RUNES[(i * 5 + 1) % 12], 0.0015, 0.30, 0.004, color=np.array((1.0, 0.36, 0.18)))
    p.color *= (1 + 0.10 * skin.noise(p.rng, p.H, p.W, 5, 4))[..., None]


def paint_shawl(p):
    v = np.linspace(0, 1, p.H)[:, None]
    p.color *= (1.03 - 0.10 * v + 0.08 * skin.noise(p.rng, p.H, p.W, 4, 14))[..., None]


def paint(metal_size=METAL_SHEET, cloth_size=CLOTH_SHEET):
    metal = list(ISLES.values()) + list(SWATCHES.values())
    cloth = list(CLOTHS.values())
    print("[mage] steel %.0f px/m, cloth %.0f px/m" % (skin.pack(metal, metal_size, 2400), skin.pack(cloth, cloth_size, 1400)))
    paint_swatches()
    for name, fn in dict(torso=paint_torso, mask=paint_mask, neck=paint_neck, thigh=paint_thigh, shin=paint_shin, upper=paint_upper,
                         fore=paint_fore, belt=paint_belt, belt2=paint_plain(0.86), bust=paint_plain(0.98)).items():
        fn(ISLES[name])
    paint_cloak(5)(CLOTHS["cloak.R"])
    paint_cloak(8)(CLOTHS["cloak.L"])
    paint_hood(CLOTHS["hood"])
    paint_shawl(CLOTHS["shawl"])
    return material("mage_steel", skin.sheets(metal, metal_size), metal_size, False), \
        material("mage_cloth", skin.sheets(cloth, cloth_size), cloth_size, True)


def picture(name, data, size, color, folder, jpeg):
    h, w = data.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=not jpeg)
    img.colorspace_settings.name = "sRGB" if color else "Non-Color"
    rgba = np.ones((h, w, 4), np.float32)
    rgba[..., :data.shape[2]] = data
    img.pixels.foreach_set(rgba.ravel())
    img.file_format = "JPEG" if jpeg else "PNG"
    img.filepath_raw = os.path.join(folder, name + (".jpg" if jpeg else ".png"))
    img.save(quality=93) if jpeg else img.save()
    saved = bpy.data.images.load(img.filepath_raw)
    saved.colorspace_settings.name = "sRGB" if color else "Non-Color"
    saved.name = name
    bpy.data.images.remove(img)
    saved.pack()
    return saved


def material(name, sheets, size, cut):
    folder = tempfile.mkdtemp(prefix="mage_")
    color, normal, orm, glow = sheets
    images = [picture(name + "_color", color if cut else color[..., :3], size, True, folder, not cut),
              picture(name + "_normal", normal, size, False, folder, True), picture(name + "_orm", orm, size, False, folder, True),
              picture(name + "_glow", glow, size, True, folder, True)]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.use_backface_culling = not cut
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    bsdf = nodes["Principled BSDF"]
    tex = []
    for img in images:
        node = nodes.new("ShaderNodeTexImage")
        node.image = img
        tex.append(node)
    tint = nodes.new("ShaderNodeVertexColor")
    tint.layer_name = "shade"
    mix = nodes.new("ShaderNodeMix")
    mix.data_type, mix.blend_type = "RGBA", "MULTIPLY"
    mix.inputs["Factor"].default_value = 1.0
    links.new(tex[0].outputs["Color"], mix.inputs[6])
    links.new(tint.outputs["Color"], mix.inputs[7])
    links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    if cut:
        gate = nodes.new("ShaderNodeMath")
        gate.operation = "GREATER_THAN"
        gate.inputs[1].default_value = 0.5
        links.new(tex[0].outputs["Alpha"], gate.inputs[0])
        links.new(gate.outputs[0], bsdf.inputs["Alpha"])
    bend = nodes.new("ShaderNodeNormalMap")
    links.new(tex[1].outputs["Color"], bend.inputs["Color"])
    links.new(bend.outputs["Normal"], bsdf.inputs["Normal"])
    split = nodes.new("ShaderNodeSeparateColor")
    links.new(tex[2].outputs["Color"], split.inputs["Color"])
    links.new(split.outputs["Green"], bsdf.inputs["Roughness"])
    links.new(split.outputs["Blue"], bsdf.inputs["Metallic"])
    links.new(tex[3].outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = GLOW_ENERGY
    return mat


# ---------------------------------------------------------------- the body


def trunk_share(p):
    """The torso is one skin; its bones share it softly, so it bends instead of breaking."""
    z = p.z
    for lo, hi, a, b in ((1.085, 1.135, "hips", "spine"), (1.215, 1.275, "spine", "chest")):
        if z < lo:
            return {a: 1.0}
        if z < hi:
            u = (z - lo) / (hi - lo)
            u = u * u * (3 - 2 * u)
            return {a: 1 - u, b: u}
    return {"chest": 1.0}


def trunk(b):
    b.shell(TORSO, ISLES["torso"], trunk_share, 0.893, 1.460, 46, 48, 0.003, half=True)
    tops = [(0, 1.004), (20, 1.004), (31, 1.040), (52, 1.083), (88, 1.128), (125, 1.126), (155, 1.092), (180, 1.050)]
    lows = [(0, 0.962), (20, 0.950), (33, 0.996), (54, 1.046), (88, 1.092), (125, 1.086), (155, 1.040), (180, 0.986)]
    for m in (-1, 1):
        b.patch(TORSO, ISLES["belt2"], "hips", lambda a: curve(lows, a) + 0.012, lambda a: curve(lows, a) - 0.024 + 0.010 * bump(a - 180, 20),
                30, 172, 0.0050, 22, 2, m, 0.92)
        b.patch(TORSO, ISLES["belt"], "hips", lambda a: curve(tops, a), lambda a: curve(lows, a), 0, 180, 0.0105, 34, 4, m)
        # The crown of the bust, bright, turned up at the outside.
        b.patch(TORSO, ISLES["bust"], "chest", lambda a: curve([(9, 1.374), (26, 1.391), (54, 1.398), (80, 1.402), (98, 1.412)], a),
                lambda a: curve([(9, 1.361), (22, 1.353), (38, 1.353), (60, 1.367), (80, 1.386), (98, 1.403)], a), 9, 98, 0.0026, 20, 4, m, 0.98, 0.003)
    # The spine: swallow-tailed plates, one over the other, blood glowing between them.
    count = 13
    for i in range(count):
        z = 1.046 + i * 0.0305
        at = TORSO.at(180, z)
        bone = "hips" if z < 1.11 else "spine" if z < 1.245 else "chest"
        w = 0.0135 + 0.003 * math.sin(math.pi * i / (count - 1))
        for m in (-1, 1):
            b.solid([at + Vector((m * x, y, h)) for x, y, h in
                     ((0.0008, -0.0120, -0.016), (0.0008, -0.0115, 0.010), (w, -0.004, 0.000), (w * 0.95, -0.003, 0.021),
                      (0.0008, 0.006, -0.012), (0.0008, 0.006, 0.010), (w, 0.007, 0.002), (w * 0.95, 0.007, 0.019))], bone, 0.0016, "steel", 0.92)
        b.tube([at + Vector((0, -0.0085, -0.014)), at + Vector((0, -0.0085, 0.018))], 0.0019, bone, 6, "glow")
    # The lock over the breastbone stands out.
    front = TORSO.at(0, 1.35)
    b.solid([Vector((x, front.y + y, z)) for x, y, z in ((-0.0065, 0.012, 1.394), (0.0065, 0.012, 1.394), (-0.0085, 0.010, 1.352), (0.0085, 0.010, 1.352),
             (0, 0.010, 1.308), (-0.0075, -0.004, 1.396), (0.0075, -0.004, 1.396), (0, -0.002, 1.304), (-0.010, -0.004, 1.35), (0.010, -0.004, 1.35))],
            "chest", 0.0022, "steel", 1.05)
    for m in (-1, 1):  # sockets of the shoulders
        b.lathe([(0.022, -0.026), (0.031, -0.018), (0.032, 0.004), (0.024, 0.012)], "X", mirrored(SHOULDER, m), "chest", 18, "dark", 1.1)


def head(b):
    b.shell(NECK, ISLES["neck"], "neck", 0, 1, 8, 24, 0.002, half=True)
    for m in (-1, 1):
        b.tube([NECK.at(m * 74, 0.0, 0.006), NECK.at(m * 70, 0.45, 0.005), NECK.at(m * 86, 0.88, -0.010)], 0.0050, "neck", 8, "dark", 1.2)
        b.tube([NECK.at(m * 112, 0.0, 0.005), NECK.at(m * 106, 0.45, 0.004), NECK.at(m * 112, 0.88, -0.010)], 0.0058, "neck", 8, "dark", 1.0)
    b.shell(MASK, ISLES["mask"], "head", 1.5495, 1.7755, 38, 56, 0.001, half=True)
    hood(b)


def arm(b, m):
    s = ".R" if m > 0 else ".L"
    sh, el, wr, kn = (mirrored(v, m) for v in (SHOULDER, ELBOW, WRIST, KNUCKLE))
    up, low = limb(UPPER_ROWS, SHOULDER, ELBOW, m), limb(FORE_ROWS, ELBOW, WRIST, m, fore_swell)
    bone = "upper_arm" + s
    b.shell(up, ISLES["upper"], bone, -0.10, lambda a: 0.855 - 0.075 * bump(((a + 180) % 360) - 180, 26) + 0.03 * bump(a - 90, 40), 10, 26)
    b.tube([up.at(0, 0.6).lerp(up.at(180, 0.6), 0.5), el], [0.015, 0.011], bone, 10, "dark", 0.8)
    for k in (-1, 1):  # the fork
        b.tube([up.at(0, 0.70).lerp(up.at(180, 0.70), 0.5) + Vector((k * 0.0135, 0, 0)), el + Vector((k * 0.0135, 0, 0.004))], 0.0052, bone, 8, "steel", 0.8)

    bone = "forearm" + s
    b.disc(el, 0.0225, 0.040, bone, m)
    b.lathe([(0.0195, -0.0065), (0.0215, -0.004), (0.0215, 0.004), (0.0195, 0.0065)], "X", el, bone, 20, "steel", 0.85)
    b.shell(low, ISLES["fore"], bone, lambda a: 0.125 - 0.060 * bump(a - 90, 45) + 0.02 * bump(((a + 180) % 360) - 180, 30), 0.925, 14, 28)
    for k in (-1, 1):
        b.tube([el + Vector((k * 0.010, 0.004, -0.012)), low.at(0, 0.26).lerp(low.at(180, 0.26), 0.5) + Vector((k * 0.010, 0.004, 0))], 0.0048, bone, 8, "dark", 1.2)
    axis = (kn - wr).normalized()
    b.lathe([(0.010, -0.014), (0.0135, -0.006), (0.0145, 0.0), (0.0135, 0.006), (0.010, 0.013)], axis, wr + axis * 0.004, bone, 16, "dark", 1.4)

    bone = "hand" + s
    out = Vector((m, 0, 0))
    out = (out - axis * out.dot(axis)).normalized()  # the back of the hand
    fwd = Vector((0, 1, 0))
    fwd = (fwd - axis * fwd.dot(axis) - out * fwd.dot(out)).normalized()  # towards the thumb

    def place(t, y, x):
        return wr + axis * t + fwd * y + out * x

    b.solid([place(t, y * w, x) for t, w, d in ((0.014, 0.0105, 0.008), (0.046, 0.0220, 0.0085), (0.078, 0.0215, 0.007)) for y in (-1, 1) for x in (-d, d)],
            bone, 0.0030, "bone", 0.95)
    b.solid([place(t, y * w, x) for t, w, x in ((0.013, 0.0090, 0.0115), (0.048, 0.0190, 0.0130), (0.074, 0.0165, 0.0115)) for y in (-1, 1)] +
            [place(t, y * w, 0.005) for t, w in ((0.012, 0.0100), (0.048, 0.0210), (0.077, 0.0190)) for y in (-1, 1)], bone, 0.0022, "steel", 1.05)
    b.solid([place(t, y * 0.0024, x) for t in (0.030, 0.056) for y in (-1, 1) for x in (0.0110, 0.0142)], bone, 0.0, "glow")
    for i, (y, l) in enumerate(((0.0185, 0.95), (0.0062, 1.08), (-0.0062, 1.02), (-0.0180, 0.84))):
        a = kn + fwd * y - axis * 0.003
        c1 = a + axis * 0.036 * l + fwd * y * 0.10 + out * 0.003
        c2 = c1 + axis * 0.027 * l - out * 0.006
        c3 = c2 + axis * 0.030 * l - out * 0.014
        for p, r in ((a, 0.0062), (c1, 0.0052)):
            ball(b, p, r * 0.86, ("hand" if p is a else "fingers") + s)
        phalanx(b, a, c1, 0.0060, 0.0047, "fingers" + s)
        phalanx(b, c1, c2, 0.0051, 0.0040, "fingertips" + s)
        phalanx(b, c2, c3, 0.0044, 0.0007, "fingertips" + s)
    a = place(0.022, 0.0165, -0.003)
    c1 = a + axis * 0.028 + fwd * 0.017 - out * 0.003
    c2 = c1 + axis * 0.021 + fwd * 0.004 - out * 0.004
    ball(b, a, 0.0055, "hand" + s)
    ball(b, c1, 0.0043, "thumb" + s)
    phalanx(b, a, c1, 0.0066, 0.0050, "thumb" + s)
    phalanx(b, c1, c2, 0.0054, 0.0042, "thumb" + s)
    phalanx(b, c2, c2 + axis * 0.022 - out * 0.004, 0.0044, 0.0007, "thumb" + s)


def ball(b, at, r, bone):
    b.lathe([(r * 0.55, -r * 0.83), (r * 0.92, -r * 0.4), (r, 0), (r * 0.92, r * 0.4), (r * 0.55, r * 0.83)], "X", at, bone, 8, "coal", 1.0)


def phalanx(b, a, c, r0, r1, bone):
    way = c - a
    b.tube([a + way * 0.08, a + way * 0.22, a + way * 0.60, a + way * 0.97], [r0 * 0.80, r0, (r0 + r1) / 2 * 0.96, r1], bone, 8, "bone", 1.05)


def leg(b, m):
    s = ".R" if m > 0 else ".L"
    hip, kne, ank, tip = (mirrored(v, m) for v in (HIP, KNEE, ANKLE, TIP))
    surf = limb(THIGH_ROWS, HIP, KNEE, m)
    bone = "thigh" + s
    b.shell(surf, ISLES["thigh"], bone, lambda a: -0.055 + 0.25 * ((1 - math.cos(math.radians(a - 100))) / 2) ** 1.3,
            lambda a: 0.925 - 0.035 * bump(((a + 180) % 360) - 180, 30) + 0.02 * bump(a - 180, 40), 20, 36, 0.006)
    b.lathe([(0.030, -0.03), (0.046, -0.015), (0.048, 0.02), (0.038, 0.05)], "Z", hip + Vector((0, 0, -0.02)), bone, 20, "dark", 0.8)
    b.tube([surf.at(0, 0.8).lerp(surf.at(180, 0.8), 0.5), kne], [0.028, 0.020], bone, 12, "dark", 0.8)

    bone = "shin" + s
    b.disc(kne, 0.0365, 0.066, bone, m)
    b.lathe([(0.030, -0.018), (0.034, -0.014), (0.034, 0.014), (0.030, 0.018)], "X", kne, bone, 22, "steel", 0.72)
    # The knee guard: a long faceted block in front of the hinge, glowing at its foot.
    pts = []
    for z, w, y, deep in ((0.080, 0.0170, 0.036, 0.014), (0.044, 0.0205, 0.056, 0.024), (-0.018, 0.0190, 0.052, 0.024), (-0.074, 0.0105, 0.038, 0.012)):
        pts += [kne + Vector((k * w, y, z)) for k in (-1, 1)] + [kne + Vector((k * w * 1.28, y - deep, z * 0.94)) for k in (-1, 1)]
    b.solid(pts, bone, 0.0030, "steel", 1.06)
    b.solid([kne + Vector((k * 0.0085, y, z)) for k in (-1, 1) for y in (0.026, 0.0365) for z in (-0.086, -0.079)], bone, 0.0, "glow")
    surf = limb(SHIN_ROWS, KNEE, ANKLE, m)
    b.shell(surf, ISLES["shin"], bone, lambda a: 0.105 + 0.120 * bump(((a + 180) % 360) - 180, 30) + 0.02 * bump(a - 180, 40),
            lambda a: 0.925 + 0.012 * bump(a - 90, 30), 22, 32, 0.005)
    b.tube([kne, surf.at(0, 0.3).lerp(surf.at(180, 0.3), 0.5)], [0.022, 0.026], bone, 12, "dark", 0.8)
    b.tube([surf.at(0, 0.8).lerp(surf.at(180, 0.8), 0.5), ank], [0.014, 0.010], bone, 10, "dark", 0.8)

    bone = "foot" + s
    b.disc(ank, 0.0245, 0.040, bone, m)
    pts = []
    for z, w, y, deep in ((0.030, 0.0100, 0.022, 0.010), (0.006, 0.0125, 0.036, 0.018), (-0.030, 0.0095, 0.027, 0.014)):
        pts += [ank + Vector((k * w, y, z)) for k in (-1, 1)] + [ank + Vector((k * w * 1.2, y - deep, z)) for k in (-1, 1)]
    b.solid(pts, bone, 0.0024, "steel", 1.05)
    neck_at = ank + Vector((0, 0, -0.022))
    b.tube([ank, neck_at + Vector((0, 0.002, -0.016))], [0.014, 0.012], bone, 10, "dark", 0.9)
    top = ank.z - 0.040
    b.solid([Vector((ank.x + x, ank.y + y, top + z)) for x, y, z in ((-0.0165, 0.002, 0.008), (0.0165, 0.002, 0.008), (0, 0.021, 0.002), (0, -0.017, 0.012),
                                                                    (-0.0120, 0.002, -0.026), (0.0120, 0.002, -0.026), (0, 0.0175, -0.030), (0, -0.0110, -0.022))] + [tip],
            bone, 0.0014, "steel", 1.05)


# ---------------------------------------------------------------- the cloth

# The hood in arches from the opening to the point at the back; each runs from the crown down to the throat (x, y, z).
HOOD = [
    [(0, .074, 1.752), (.034, .066, 1.737), (.057, .050, 1.706), (.083, .006, 1.640), (.121, -.036, 1.576), (.098, -.020, 1.536), (.052, .004, 1.506), (0, .014, 1.496)],
    [(0, .050, 1.779), (.038, .044, 1.763), (.063, .030, 1.731), (.090, -.010, 1.655), (.131, -.044, 1.577), (.106, -.040, 1.532), (.058, -.022, 1.500), (0, -.012, 1.490)],
    [(0, -.020, 1.802), (.040, -.022, 1.787), (.066, -.026, 1.752), (.091, -.045, 1.672), (.129, -.066, 1.585), (.108, -.068, 1.534), (.060, -.056, 1.500), (0, -.050, 1.490)],
    [(0, -.092, 1.797), (.038, -.092, 1.780), (.062, -.092, 1.745), (.084, -.094, 1.672), (.114, -.098, 1.587), (.096, -.098, 1.536), (.054, -.090, 1.503), (0, -.085, 1.494)],
    [(0, -.148, 1.764), (.034, -.146, 1.748), (.055, -.142, 1.716), (.072, -.134, 1.655), (.089, -.128, 1.588), (.074, -.122, 1.542), (.043, -.114, 1.512), (0, -.110, 1.502)],
    [(0, -.186, 1.704), (.025, -.182, 1.692), (.043, -.176, 1.668), (.056, -.164, 1.628), (.057, -.154, 1.584), (.048, -.146, 1.548), (.028, -.138, 1.522), (0, -.135, 1.514)],
    [(0, -.207, 1.644), (0, -.206, 1.637), (0, -.204, 1.627), (0, -.199, 1.609), (0, -.191, 1.584), (0, -.183, 1.562), (0, -.174, 1.543), (0, -.170, 1.536)]]


def spline(rows, u):
    """Catmull-Rom through a list of vectors, u 0..1."""
    x = u * (len(rows) - 1)
    i = min(int(x), len(rows) - 2)
    t = x - i
    p0, p1, p2, p3 = (rows[min(max(k, 0), len(rows) - 1)] for k in (i - 1, i, i + 1, i + 2))
    return 0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t**3)


def hood(b):
    arches = [[Vector(v) for v in row] for row in HOOD]
    rows, cols = 18, 21
    middle = Vector((0, -0.06, 1.64))

    def out(p, n):
        return n.dot(p - middle)

    for m in (-1, 1):
        grid = []
        for i in range(rows + 1):
            v = i / rows
            row = []
            for j in range(cols + 1):
                u = j / cols
                p = spline([spline(arch, u) for arch in arches], v)
                fall = 0.0050 * math.sin(v * 15 + u * 5 + m * 0.5) * max(0, u - 0.25) * min(1, v * 5)
                p = p + (p - middle).normalized() * fall
                row.append(Vector((max(p.x, 0) * m, p.y, p.z)))
            grid.append(row)
        b.sheet(grid, CLOTHS["hood"], lambda i, j, p: {"head": 1 - 0.55 * skin_step(j / cols, 0.72, 1.0), "neck": 0.55 * skin_step(j / cols, 0.72, 1.0)},
                lambda i, j: (j / cols, i / rows), thick=0.0055, out=out, tone=lambda i, j: 1.0)


def skin_step(x, lo, hi):
    u = min(max((x - lo) / (hi - lo), 0), 1)
    return u * u * (3 - 2 * u)


def shawl(b):
    """Three turns of cloth round the neck and the shoulders, drawn tight across each other."""
    cols = 72
    wide = [(1.335, 0.176, 0.080, 0.106), (1.370, 0.174, 0.082, 0.106), (1.410, 0.163, 0.082, 0.103), (1.450, 0.140, 0.078, 0.098),
            (1.490, 0.112, 0.072, 0.092), (1.525, 0.088, 0.064, 0.086), (1.560, 0.074, 0.058, 0.080)]

    def ring(z):
        return [curve([(w[0], w[k]) for w in wide], z) for k in (1, 2, 3)]

    turns = (  # upper edge, lower edge (height by angle), distance over the body, pleats, phase
        (lambda s, c: 1.500, lambda s, c: 1.352 + 0.078 * abs(c) ** 1.6, 0.000, 3, 0.4, 0.95),
        (lambda s, c: 1.492 + 0.030 * s, lambda s, c: 1.412 + 0.052 * s - 0.004 * c, 0.010, 3, 2.0, 1.02),
        (lambda s, c: 1.542 - 0.010 * s, lambda s, c: 1.478 - 0.030 * s - 0.006 * c, 0.011, 2, 4.1, 1.06))
    for n, (top, low, off, pleats, phase, tone) in enumerate(turns):
        rows = 18
        grid = []
        for i in range(rows + 1):
            u = i / rows
            line = []
            for j in range(cols):
                a = 2 * math.pi * j / cols
                s, c = math.sin(a), math.cos(a)
                z = top(s, c) + (low(s, c) - top(s, c)) * u
                rx, front, back = ring(z)
                wave = math.sin(u * math.pi * 2 * pleats + 1.1 * math.sin(a + phase) + 0.5 * math.sin(2 * a + phase * 2))
                fold = 0.0062 * (abs(wave) ** 0.7 * math.copysign(1, wave)) * math.sin(math.pi * min(1, u * 1.1 + 0.05))
                roll = -0.013 * (max(0, u - 0.90) / 0.10) ** 2 - 0.014 * (max(0, 0.12 - u) / 0.12) ** 2
                r = off + fold + roll
                deep = front if c >= 0 else back
                line.append(Vector(((rx + r) * s, (deep + r) * c - 0.014, z + 0.004 * wave * (u > 0.5) * (n == 0))))
            grid.append(line)

        def share(i, j, p, n=n):
            arm_part = skin_step(abs(p.x), 0.085, 0.18) * (0.62 if n == 0 else 0.30 if n == 1 else 0.0)
            up = 0.45 if n == 2 else 0.12 if n == 1 else 0
            return {"chest": 1 - arm_part - up * (1 - arm_part), "upper_arm.R" if p.x > 0 else "upper_arm.L": arm_part, "neck": up * (1 - arm_part)}

        b.sheet(grid, CLOTHS["shawl"], share, lambda i, j, n=n: (j / cols, (i / rows * 0.96 + 0.02)), thick=0.004, ring=True,
                out=lambda p, way: way.dot(Vector((p.x, p.y + 0.014, 0.25 * (p.z - 1.38)))), tone=lambda i, j, t=tone: t)


CLOAK_TOP, CLOAK_LONG = 1.425, 1.285
CLOAK_BONES = 4


def cloak_point(m, u, v):
    """The cloak at rest; u from the slit in the middle of the back (0) to the front edge (1), v down (0..1)."""
    inner = Vector((0.040 + 0.088 * v**1.25, -0.092 - 0.148 * v**0.95))
    outer = Vector((0.128 + 0.180 * v**1.10, -0.052 - 0.064 * v))
    p = inner.lerp(outer, u)
    way = (outer - inner).normalized()
    n = Vector((way.y, -way.x)) * (1 if way.x * way.x > 0 else 1)
    n = n if n.y < 0 else -n  # to the back
    fold = (0.010 + 0.020 * skin_step(v, 0, 0.2)) * 4 * u * (1 - u) * (1 - 0.4 * v) + (0.007 + 0.019 * v) * math.sin(u * 12.0 + 0.7 + v * 1.1) * (0.35 + 0.65 * u)
    p = p + n * fold
    return Vector((m * p.x, p.y, CLOAK_TOP - v * CLOAK_LONG))


def cloak(b):
    rows, cols = 30, 18
    for m in (-1, 1):
        side = "R" if m > 0 else "L"

        def share(i, j, p, side=side):
            v, u = i / rows, j / cols
            out = {}
            k = v * CLOAK_BONES - 0.5
            low = math.floor(k)
            for bone, part in ((low, 1 - (k - low)), (low + 1, k - low)):
                name = "chest" if bone < 0 else None
                bone = min(bone, CLOAK_BONES - 1)
                for chain, half in (("in", 1 - u), ("out", u)):
                    key = name or "cloak_%s_%d.%s" % (chain, bone, side)
                    out[key] = out.get(key, 0) + part * half
            return out

        grid = [[cloak_point(m, j / cols, i / rows) for j in range(cols + 1)] for i in range(rows + 1)]
        b.sheet(grid, CLOTHS["cloak." + side], share, lambda i, j: (j / cols, i / rows),
                out=lambda p, way: -way.y + 0.35 * way.x * (1 if p.x > 0 else -1))


# ---------------------------------------------------------------- the skeleton

def bones():
    """name -> (head, tail, parent)."""
    out = {
        "root": ((0, 0, 0), (0, 0, 0.12), None),
        "hips": ((0, -0.006, 1.00), (0, -0.004, 1.10), "root"), "spine": ((0, -0.004, 1.10), (0, 0, 1.24), "hips"),
        "chest": ((0, 0, 1.24), (0, -0.012, 1.43), "spine"), "neck": ((0, -0.014, 1.43), (0, -0.006, 1.57), "chest"),
        "head": ((0, -0.006, 1.57), (0, -0.006, 1.80), "neck"),
    }
    for m, s in ((1, ".R"), (-1, ".L")):
        j = {k: mirrored(v, m) for k, v in dict(hip=HIP, knee=KNEE, ankle=ANKLE, tip=TIP, shoulder=SHOULDER, elbow=ELBOW,
                                                wrist=WRIST, knuckle=KNUCKLE).items()}
        hand = (j["knuckle"] - j["wrist"]).normalized()
        out["shoulder" + s] = ((m * 0.03, -0.012, 1.40), j["shoulder"], "chest")
        out["upper_arm" + s] = (j["shoulder"], j["elbow"], "shoulder" + s)
        out["forearm" + s] = (j["elbow"], j["wrist"], "upper_arm" + s)
        out["hand" + s] = (j["wrist"], j["knuckle"], "forearm" + s)
        out["fingers" + s] = (j["knuckle"], j["knuckle"] + hand * 0.036, "hand" + s)
        out["fingertips" + s] = (j["knuckle"] + hand * 0.036, j["knuckle"] + hand * 0.09, "fingers" + s)
        out["thumb" + s] = (j["wrist"] + hand * 0.022 + Vector((0, 0.017, 0)), j["wrist"] + hand * 0.09 + Vector((0, 0.040, 0)), "hand" + s)
        out["thigh" + s] = (j["hip"], j["knee"], "hips")
        out["shin" + s] = (j["knee"], j["ankle"], "thigh" + s)
        out["foot" + s] = (j["ankle"], j["tip"], "shin" + s)
        for chain, u in (("in", 0.12), ("out", 0.85)):
            for k in range(CLOAK_BONES):
                a, b = (cloak_point(m, u, v / CLOAK_BONES) for v in (k, k + 1))
                out["cloak_%s_%d%s" % (chain, k, s)] = (a, b, "chest" if k == 0 else "cloak_%s_%d%s" % (chain, k - 1, s))
    return out


def rig():
    arm_data = bpy.data.armatures.new("MageRig")
    obj = bpy.data.objects.new("MageRig", arm_data)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (head_at, tail, parent) in bones().items():
        b = arm_data.edit_bones.new(name)
        b.head, b.tail = Vector(head_at), Vector(tail)
        b.parent = arm_data.edit_bones[parent] if parent else None
    bpy.ops.object.mode_set(mode="OBJECT")
    return obj


def shade(body, normals, rays=40, reach=0.16, strength=0.72):
    """How much of the sky every vertex sees, 0..1: the soft dark between the parts."""
    tree = BVHTree.FromPolygons(body.verts, body.faces)
    rng = random.Random(3)
    dirs = []
    while len(dirs) < rays:
        v = Vector([rng.uniform(-1, 1) for _ in range(3)])
        if 0.1 < v.length < 1:
            dirs.append(v.normalized())
    out = []
    for co, n in zip(body.verts, normals):
        at = co + n * 0.0025
        hit = total = 0.0
        for d in dirs:
            c = d.dot(n)
            if c < 0:
                d, c = -d, -c
            total += c
            dist = tree.ray_cast(at, d, reach)[3]
            if dist is not None:
                hit += c * (1 - dist / reach)
        out.append(1 - strength * hit / total)
    return out


def build(quick=False):
    """The whole of her: (armature, mesh object)."""
    for data in (bpy.data.objects, bpy.data.meshes, bpy.data.armatures, bpy.data.actions, bpy.data.materials, bpy.data.images):
        for item in list(data):
            data.remove(item)
    skeleton = rig()
    mats = paint((1024, 1024), (1024, 512)) if quick else paint()
    b = Body()
    trunk(b)
    head(b)
    for m in (1, -1):
        arm(b, m)
        leg(b, m)
    shawl(b)
    cloak(b)
    mesh = bpy.data.meshes.new("Mage")
    mesh.from_pydata(b.verts, [], b.faces)
    for mat in mats:
        mesh.materials.append(mat)
    uv = mesh.uv_layers.new(name="UVMap")
    uv.data.foreach_set("uv", [c for f in b.uvs for p in f for c in p])
    mesh.polygons.foreach_set("material_index", b.mats)
    mesh.polygons.foreach_set("use_smooth", [True] * len(b.faces))
    mesh.update()
    light = shade(b, [v.normal.copy() for v in mesh.vertices], 16 if quick else 40)
    layer = mesh.color_attributes.new("shade", "BYTE_COLOR", "CORNER")
    data = []
    for f, tone in zip(b.faces, b.tones):
        for i in f:
            t = min(1.0, tone * 0.88 * light[i])
            data += [t, t, t, 1.0]
    layer.data.foreach_set("color", data)
    mesh.set_sharp_from_angle(angle=math.radians(38))
    mesh.color_attributes.active_color = layer
    mesh.color_attributes.render_color_index = mesh.color_attributes.active_color_index
    body = bpy.data.objects.new("Mage", mesh)
    bpy.context.scene.collection.objects.link(body)
    groups = {}
    for i, share in enumerate(b.shares):
        for name, part in share.items():
            if part > 0.001:
                if name not in groups:
                    groups[name] = body.vertex_groups.new(name=name)
                groups[name].add([i], part, "REPLACE")
    body.parent = skeleton
    body.modifiers.new("Armature", "ARMATURE").object = skeleton
    print("[mage] %d triangles, %d bones" % (sum(len(f.vertices) - 2 for f in mesh.polygons), len(skeleton.data.bones)))
    return skeleton, body


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir = dict(zip(argv[::2], argv[1::2])).get("--out", "mods/core/models")
    skeleton, body = build()
    bm = bmesh.new()  # tangents, and so the normal maps, need triangles
    bm.from_mesh(body.data)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.to_mesh(body.data)
    bm.free()
    load("mage_clips").author(skeleton)
    path = os.path.join(out_dir, "mage.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_normals=True, export_tangents=True, export_texcoords=True,
                              export_skins=True, export_animations=True, export_animation_mode="NLA_TRACKS",
                              export_vertex_color="ACTIVE", export_optimize_animation_size=True, export_image_format="AUTO",
                              export_image_quality=93)
    print("[mage] ->", path, "%.1f MB" % (os.path.getsize(path) / 1e6))


if __name__ == "__main__":
    main()
