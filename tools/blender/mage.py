"""Builds the mage: a slender, faceless metal heroine of fire and blood under a hood, runes on her mask and body.

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/mage.py -- --out mods/core/models

The look is docs/images/mage/turnaround.png. Metres, the front is +Y (Godot -Z), `.L` is on -X, the tips of the
feet stand on the origin. Every plate is rigid on one bone; only the cloth is shared between bones. She has no
"polearm" bone, so the game plays her own clips (mage_clips.py) instead of the hero's.
"""

import importlib.util
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))


def load(name):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


lib = load("spider_robot")
PLATE, FRAME, CLOTH, CHAR, RUNE, GLOW = "mage_plate", "mage_frame", "mage_cloth", "mage_char", "mage_rune", "mage_glow"
lib.MATERIALS.clear()
lib.MATERIALS.update({
    PLATE: ((0.30, 0.31, 0.35), 0.0),  # worn dark steel
    FRAME: ((0.085, 0.085, 0.10), 0.0),  # joints and what lies under the plates
    CLOTH: ((0.150, 0.135, 0.185), 0.0),  # the hood, the shawl and the cloak
    CHAR: ((0.040, 0.028, 0.030), 0.0),  # the burnt hem
    RUNE: ((0.95, 0.10, 0.025), 0.75),  # engraved runes, smouldering
    GLOW: ((1.0, 0.085, 0.015), 1.7),  # tubes of blood, eyes, embers
})
lib.GLOW = GLOW
RNG = random.Random(11)

# Joints, the right side (+X).
HIP = Vector((0.068, -0.005, 0.970))
KNEE = Vector((0.068, 0.012, 0.612))
ANKLE = Vector((0.062, -0.012, 0.185))
TIP = Vector((0.062, 0.004, 0.0))
SHOULDER = Vector((0.118, -0.008, 1.392))
ELBOW = Vector((0.182, -0.014, 1.165))
WRIST = Vector((0.246, 0.018, 0.925))
KNUCKLE = Vector((0.262, 0.030, 0.845))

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


class Surface:
    """A tapering tube the plates lie on. sections: (place, side, front, back, shift to the front, sharpness), place
    from 0 at `a` to 1 at `b`. A point on it is (angle, place): 0 degrees is the front, 90 the side `side` (+1: +X)."""

    def __init__(self, a, b, sections, side=1):
        self.a, self.b, self.rows, self.m = Vector(a), Vector(b), sections, side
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

    def at(self, angle, t, off=0.0):
        side, front, back, shift, sharp = self.section(t)
        a = math.radians(angle) * self.m
        s, c = math.sin(a), math.cos(a)
        deep = front if c >= 0 else back
        flat = Vector((math.copysign(abs(s) ** sharp, s) * side, math.copysign(abs(c) ** sharp, c) * deep))
        n = Vector((s / max(side, 1e-4), c / max(deep, 1e-4))).normalized() * off
        return self.a.lerp(self.b, t) + self.x * (flat.x + n.x) + self.y * (flat.y + n.y + shift)

    def normal(self, angle, t):
        return (self.at(angle, t, 0.01) - self.at(angle, t)).normalized()


class Piece(lib.Part):
    """The part of her that hangs on one bone."""

    def __init__(self, bone):
        super().__init__(bone)
        self.weights = {}  # vertex -> {bone: weight}, of the cloth

    def slot(self, mat):
        if mat not in self.materials:
            self.materials.append(mat)
        return self.materials.index(mat)

    def face(self, verts, mat, tone, toward=None):
        if len(set(verts)) < 3:
            return None
        f = self.bm.faces.new(verts)
        f.normal_update()
        if toward is not None and f.normal.dot(toward) < 0:
            f.normal_flip()
        f.material_index = self.slot(mat)
        f.smooth = False
        for loop in f.loops:
            loop[self.color] = (tone, tone, tone, 1.0)
        return f

    def core(self, surf, t0, t1, rows=6, sides=14, shrink=0.006, mat=FRAME, tone=1.0):
        """The dark inside, capped at both ends."""
        rings = []
        for i in range(rows + 1):
            t = t0 + (t1 - t0) * i / rows
            rings.append([self.bm.verts.new(surf.at(360 * k / sides, t, -shrink)) for k in range(sides)])
        for i in range(rows):
            for k in range(sides):
                j = (k + 1) % sides
                out = surf.normal(360 * (k + 0.5) / sides, t0 + (t1 - t0) * (i + 0.5) / rows)
                self.face([rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k]], mat,
                          tone * RNG.uniform(0.85, 1.1), out)
        axis = (surf.at(0, t1) - surf.at(0, t0)).normalized()
        self.face(rings[0], mat, tone, -axis)
        self.face(rings[-1], mat, tone, axis)

    def plate(self, surf, poly, thick=0.007, gap=0.0025, bevel=0.0035, mat=PLATE, tone=1.0, step=16.0):
        """A chamfered plate over the surface; poly = corners (angle, place), `gap` kept free round it."""
        length = surf.length
        edge = []
        for i, (a0, t0) in enumerate(poly):
            a1, t1 = poly[(i + 1) % len(poly)]
            n = max(1, round(abs(a1 - a0) / step), round(abs(t1 - t0) * length / 0.045))
            edge += [(a0 + (a1 - a0) * k / n, t0 + (t1 - t0) * k / n) for k in range(n)]
        mid = (sum(p[0] for p in edge) / len(edge), sum(p[1] for p in edge) / len(edge))
        centre = surf.at(*mid)

        def ring(cut, off, share=None):
            out = []
            for a, t in edge:
                far = max((surf.at(a, t) - centre).length, 1e-4)
                k = max(1.0 - cut / far, 0.15) if share is None else share
                out.append(self.bm.verts.new(surf.at(mid[0] + (a - mid[0]) * k, mid[1] + (t - mid[1]) * k, off)))
            return out

        rings = [ring(gap, -0.007), ring(gap, thick * 0.5), ring(gap + bevel, thick), ring(0, thick, 0.45)]
        flat = min(1.0, 0.66 * tone * RNG.uniform(0.92, 1.08))
        tones = [flat * 0.8, min(1.0, 0.95 * tone), flat]
        up = surf.normal(*mid)
        top = self.bm.verts.new(surf.at(*mid, thick))
        n = len(edge)
        test = (rings[3][1].co - rings[3][0].co).cross(top.co - rings[3][0].co)
        order = 1 if test.dot(up) > 0 else -1
        for i in range(3):
            for k in range(n):
                j = (k + 1) % n
                f = [rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k]]
                self.face(f[::order], mat, tones[i] * RNG.uniform(0.97, 1.03))
        for k in range(n):
            self.face([rings[3][k], rings[3][(k + 1) % n], top][::order], mat, flat * RNG.uniform(0.97, 1.03))

    def stroke(self, points, normals, width, mat=RUNE):
        """A flat ribbon through the points, facing along the normals."""
        for i in range(len(points) - 1):
            p, q = points[i], points[i + 1]
            along = (q - p).normalized()
            pad = along * width * 0.35
            n = (normals[i] + normals[i + 1]).normalized()
            s = n.cross(along).normalized() * width / 2
            self.face([self.bm.verts.new(v) for v in (p - pad - s, q + pad - s, q + pad + s, p - pad + s)], mat, 1.0, n)

    def line(self, surf, way, width=0.004, off=0.009, mat=GLOW, n=6):
        """A glowing line over the surface through the (angle, place) corners."""
        pts = []
        for (a0, t0), (a1, t1) in zip(way[:-1], way[1:]):
            pts += [(a0 + (a1 - a0) * k / n, t0 + (t1 - t0) * k / n) for k in range(n)]
        pts.append(way[-1])
        self.stroke([surf.at(a, t, off) for a, t in pts], [surf.normal(a, t) for a, t in pts], width, mat)

    def rune(self, surf, angle, t, size, off=0.0095, glyph=None, width=None, mat=RUNE, narrow=0.62):
        glyph = RNG.randrange(len(RUNES)) if glyph is None else glyph
        n = surf.normal(angle, t)
        up = (surf.at(angle, t + 0.01) - surf.at(angle, t)).normalized()
        if up.z < 0:
            up.negate()
        self.glyph(surf.at(angle, t, off), n, up, size, glyph, width, mat, narrow)

    def glyph(self, at, n, up, size, glyph, width=None, mat=RUNE, narrow=0.62):
        up = (up - n * up.dot(n)).normalized()
        side = up.cross(n)
        width = width or size * 0.16
        for x0, y0, x1, y1 in RUNES[glyph]:
            ends = [at + side * (x - 0.5) * size * narrow + up * (y - 0.5) * size for x, y in ((x0, y0), (x1, y1))]
            self.stroke(ends, [n, n], width, mat)

    def tube(self, points, radius, sides=6, mat=FRAME, tone=1.2):
        """A cable through the points."""
        points = [Vector(p) for p in points]
        rings = []
        for i, p in enumerate(points):
            along = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
            s = along.orthogonal().normalized()
            q = along.cross(s)
            rings.append([self.bm.verts.new(p + (s * math.cos(a) + q * math.sin(a)) * radius)
                          for a in (2 * math.pi * k / sides for k in range(sides))])
        for i in range(len(rings) - 1):
            mid = (points[i] + points[i + 1]) / 2
            for k in range(sides):
                j = (k + 1) % sides
                quad = [rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k]]
                out = sum((v.co for v in quad), Vector()) / 4 - mid
                self.face(quad, mat, tone if mat != GLOW else 1.0, out)

    def disc(self, at, radius, width, m=1, glow=True):
        """A joint drum along X with a pale cap on both ends and a glowing ring outside."""
        self.lathe([(radius * 0.85, -width / 2), (radius, -width * 0.35), (radius, width * 0.35),
                    (radius * 0.85, width / 2)], "X", at, 14, FRAME, 1.5)
        for s in (-1, 1):
            c = Vector(at) + Vector((s * width / 2, 0, 0))
            self.lathe([(radius * 0.80, -s * 0.004), (radius * 0.80, s * 0.004), (radius * 0.62, s * 0.008)][::s], "X",
                       c, 14, PLATE, 1.15)
            self.lathe([(radius * 0.40, s * 0.004), (radius * 0.34, s * 0.013)][::s], "X", c, 10,
                       GLOW if glow and s == m else FRAME)

    def cloth(self, grid, thick=0.006, mat=CLOTH, tone=None, weigh=None, mats=None, holes=(), ring=False):
        """A sheet through a grid of points, thickened inwards; tone, weigh(i, j) and mats(i, j) go by the grid."""
        rows, cols = len(grid), len(grid[0])
        span = cols if ring else cols - 1

        def p(i, j):
            i = min(max(i, 0), rows - 1)
            return grid[i][j % cols] if ring else grid[i][min(max(j, 0), cols - 1)]

        outer, inner = [], []
        for i in range(rows):
            a, b = [], []
            for j in range(cols):
                n = (p(i, j + 1) - p(i, j - 1)).cross(p(i + 1, j) - p(i - 1, j))
                n = n.normalized() if n.length > 1e-9 else Vector((0, -1, 0))
                a.append(self.bm.verts.new(p(i, j)))
                b.append(self.bm.verts.new(p(i, j) + n * thick))
                if weigh:
                    self.weights[a[-1]] = self.weights[b[-1]] = weigh(i, j)
            outer.append(a)
            inner.append(b)
        # n above points inwards for a grid that runs down and to the left as seen from outside.
        cells = {(i, j) for i in range(rows - 1) for j in range(span) if (i, j) not in holes}
        for i, j in cells:
            k = (j + 1) % cols
            t = (tone(i, j) if tone else 0.8) * RNG.uniform(0.95, 1.05)
            m = mats(i, j) if mats else mat
            t = 1.0 if m == GLOW else t
            self.face([outer[i][j], outer[i + 1][j], outer[i + 1][k], outer[i][k]], m, t)
            self.face([inner[i][k], inner[i + 1][k], inner[i + 1][j], inner[i][j]], m, t if m == GLOW else t * 0.55)
            for (ni, nj), (u, v) in {(i - 1, j): ((i, k), (i, j)), (i + 1, j): ((i + 1, j), (i + 1, k)),
                                     (i, j - 1): ((i, j), (i + 1, j)), (i, j + 1): ((i + 1, k), (i, k))}.items():
                if ring:
                    nj %= cols
                if (ni, nj) not in cells:
                    self.face([outer[u[0]][u[1]], outer[v[0]][v[1]], inner[v[0]][v[1]], inner[u[0]][u[1]]][::-1], m, t)


# ---------------------------------------------------------------- the body

TORSO = Surface((0, 0, 0), (0, 0, 1), [
    (0.920, 0.030, 0.040, 0.050, 0.0, 1.0), (0.960, 0.088, 0.062, 0.086, -0.004, 0.95),
    (1.005, 0.108, 0.062, 0.090, -0.004, 0.92), (1.055, 0.096, 0.056, 0.070, -0.002, 0.95),
    (1.100, 0.074, 0.050, 0.054, 0.0, 1.0), (1.145, 0.063, 0.046, 0.047, 0.002, 1.0),
    (1.200, 0.070, 0.052, 0.052, 0.002, 1.0), (1.260, 0.086, 0.060, 0.060, 0.0, 0.95),
    (1.320, 0.096, 0.064, 0.064, -0.002, 0.92), (1.370, 0.098, 0.056, 0.062, -0.004, 0.92),
    (1.415, 0.080, 0.046, 0.054, -0.008, 0.95), (1.445, 0.040, 0.036, 0.040, -0.010, 1.0)])


def both(quad):
    return [quad, [(-a, t) for a, t in quad]]


def hips():
    p = Piece("hips")
    p.core(TORSO, 0.925, 1.105, 7, 18)
    # The girdle: a V of steel over the hips, runes on it.
    p.plate(TORSO, [(-34, 1.028), (0, 0.990), (34, 1.028), (26, 0.962), (0, 0.930), (-26, 0.962)], 0.010, tone=1.05)
    for q in both([(34, 1.026), (80, 1.072), (84, 1.040), (28, 0.975)]):
        p.plate(TORSO, q, 0.011, tone=1.1)
    for q in both([(82, 1.074), (140, 1.080), (143, 1.045), (86, 1.040)]):
        p.plate(TORSO, q, 0.010)
    p.plate(TORSO, [(143, 1.082), (180, 1.086), (217, 1.082), (208, 1.040), (180, 1.005), (152, 1.040)], 0.010, tone=1.05)
    # The back below the girdle: small plates, a seam between every two.
    for q in both([(92, 1.036), (146, 1.040), (150, 1.008), (98, 1.000)]) + \
            both([(152, 1.034), (177, 1.004), (177, 0.975), (150, 1.004)]) + \
            both([(100, 0.997), (148, 1.004), (146, 0.968), (108, 0.962)]) + \
            both([(149, 1.000), (177, 0.972), (174, 0.944), (148, 0.960)]):
        p.plate(TORSO, q, 0.007, tone=0.88)
    for q in both([(40, 1.092), (84, 1.098), (82, 1.078), (40, 1.040)]):
        p.plate(TORSO, q, 0.005, tone=0.8)
    p.plate(TORSO, [(-30, 1.090), (30, 1.090), (28, 1.036), (0, 1.002), (-28, 1.036)], 0.006, tone=0.85)
    for a in (-1, 1):
        p.line(TORSO, [(a * 36, 1.098), (a * 37, 1.034)], 0.005, 0.004)
        for i, (ang, z) in enumerate(((46, 1.030), (58, 1.041), (70, 1.053))):
            p.rune(TORSO, a * ang, z, 0.016, 0.013, i * 3 + (a > 0))
    p.rune(TORSO, 0, 0.976, 0.026, 0.0125, 6, mat=GLOW)
    return p


def spine():
    p = Piece("spine")
    p.core(TORSO, 1.085, 1.225, 6, 18)
    for i in range(4):  # the belly: narrow segments, one over the other
        z = 1.092 + i * 0.033
        w = 25 + abs(i - 1) * 2
        p.plate(TORSO, [(-w, z + 0.030), (0, z + 0.037), (w, z + 0.030), (w - 4, z), (0, z - 0.010), (4 - w, z)], 0.007,
                0.0018, tone=0.95 + 0.04 * i)
        for q in both([(44, z + 0.033), (92, z + 0.036), (90, z + 0.004), (46, z)]):
            p.plate(TORSO, q, 0.006, 0.002, tone=0.80)
        for q in both([(94, z + 0.036), (150, z + 0.030), (154, z - 0.002), (92, z + 0.004)]):
            p.plate(TORSO, q, 0.006, 0.002, tone=0.72)
    for a in (-1, 1):  # blood runs up both sides of it
        p.line(TORSO, [(a * 35, 1.088), (a * 33, 1.160), (a * 37, 1.225)], 0.007, 0.005)
    vertebrae(p, 1.095, 4)
    return p


def vertebrae(p, z, count):
    for i in range(count):
        at = TORSO.at(180, z + i * 0.031)
        p.hull([at + Vector((x * w, y, h)) for x in (-1, 1) for w, y, h in
                ((0.015, 0.008, -0.012), (0.013, 0.008, 0.013), (0.009, -0.015, -0.017), (0.006, -0.012, 0.007))],
               PLATE, 0.003, 1.1)
        p.box((0.008, 0.006, 0.008), at + Vector((0, -0.009, 0.0155)), mat=GLOW, bevel=0.0)


def chest():
    p = Piece("chest")
    p.core(TORSO, 1.205, 1.445, 9, 20)
    # Ribs of plate from the sides to the front.
    for i in range(3):
        z = 1.222 + i * 0.030
        for q in both([(12, z + 0.004), (62, z + 0.026), (66, z), (16, z - 0.018 + i * 0.004)]):
            p.plate(TORSO, q, 0.008, 0.002, tone=0.92)
        for q in both([(66, z + 0.029), (118, z + 0.034), (120, z + 0.006), (68, z + 0.001)]):
            p.plate(TORSO, q, 0.007, 0.002, tone=0.82)
    for m in (-1, 1):  # the bust: two small faceted shells, each split by a seam
        bust = Surface((m * 0.043, 0.030, 1.305), (m * 0.050, 0.088, 1.300), [
            (0.0, 0.046, 0.042, 0.042, 0, 1), (0.35, 0.044, 0.039, 0.041, 0, 1), (0.70, 0.034, 0.029, 0.032, 0, 1),
            (0.92, 0.018, 0.015, 0.017, 0, 1), (1.0, 0.004, 0.004, 0.004, 0, 1)], m)
        p.core(bust, 0.0, 0.5, 4, 14, 0.004)
        rim = [bust.at(a, 0.12) for a in range(0, 360, 30)]
        ridge = [bust.at(a, 0.62, -0.002) for a in range(20, 380, 60)]
        p.hull(rim + ridge + [bust.at(0, 0.86, -0.004), bust.at(150, 0.80, -0.004), bust.at(210, 0.80, -0.004)], PLATE, 0.0, 1.0)
    # The lock over the heart, a collar plate above.
    p.hull([(x, y, z) for x, y, z in ((-0.013, 0.056, 1.352), (0.013, 0.056, 1.352), (-0.018, 0.058, 1.322),
            (0.018, 0.058, 1.322), (0, 0.062, 1.262), (-0.008, 0.076, 1.338), (0.008, 0.076, 1.338), (0, 0.078, 1.292))],
           PLATE, 0.003, 1.15)
    p.glyph(Vector((0, 0.0805, 1.316)), Vector((0, 1, 0.03)).normalized(), Vector((0, 0, 1)), 0.030, 6, 0.0045, GLOW)
    for q in both([(6, 1.392), (44, 1.408), (70, 1.372), (40, 1.345), (12, 1.350)]):
        p.plate(TORSO, q, 0.009, tone=1.05)
    for m in (-1, 1):
        for i, (a, z) in enumerate(((22, 1.376), (36, 1.379), (50, 1.376))):
            p.rune(TORSO, m * a, z, 0.019, 0.0115, (i * 5 + 2 * (m > 0)) % 12)
        p.line(TORSO, [(m * 9, 1.250), (m * 36, 1.214)], 0.005, 0.005)
    # The back: scales on both sides of the spine.
    for i in range(6):
        z = 1.225 + i * 0.030
        for q in both([(174, z + 0.022), (150, z + 0.036), (124, z + 0.030), (128, z + 0.004), (152, z - 0.002),
                       (173, z - 0.010)]):
            p.plate(TORSO, q, 0.008, 0.0018, tone=0.78 + 0.03 * (i % 3))
    vertebrae(p, 1.222, 6)
    for m in (-1, 1):  # sockets of the shoulders
        p.lathe([(0.030, -0.022), (0.034, -0.010), (0.034, 0.012), (0.026, 0.020)], "X",
                SHOULDER * 1.0 if m > 0 else mirrored(SHOULDER), 12, FRAME, 1.4)
    return p


def mirrored(v, m=-1):
    return Vector((v[0] * m, v[1], v[2]))


def neck():
    p = Piece("neck")
    tube = Surface((0, -0.012, 1.425), (0, 0.000, 1.575), [(0, 0.032, 0.030, 0.032, 0, 1), (0.5, 0.024, 0.023, 0.026, 0, 1),
                                                           (1, 0.027, 0.025, 0.030, 0, 1)])
    p.core(tube, 0, 1, 5, 12, 0)
    for i in range(4):
        t = 0.14 + i * 0.2
        p.plate(tube, [(-24, t + 0.15), (24, t + 0.15), (18, t), (-18, t)], 0.004, 0.0015, 0.002, tone=0.95)
    for m in (-1, 1):
        p.tube([tube.at(m * 44, 0.02, 0.004), tube.at(m * 40, 0.5, 0.004), tube.at(m * 52, 0.98, 0.002)], 0.0042, mat=GLOW)
        p.tube([tube.at(m * 80, 0.0, 0.008), tube.at(m * 74, 0.5, 0.007), tube.at(m * 90, 1.0, 0.003)], 0.0065)
        p.tube([tube.at(m * 125, 0.0, 0.006), tube.at(m * 120, 0.5, 0.006), tube.at(m * 125, 1.0, 0.003)], 0.0065)
    return p


# ---------------------------------------------------------------- the head

# The mask: a kite with a ridge down the middle, sharp at the chin. place = height above the ground.
MASK = Surface((0, 0, 0), (0, 0, 1), [
    (1.556, 0.004, 0.092, 0.010, 0.0, 1.25), (1.580, 0.021, 0.090, 0.030, 0.0, 1.25),
    (1.612, 0.039, 0.087, 0.050, 0.0, 1.22), (1.648, 0.053, 0.084, 0.065, 0.0, 1.18),
    (1.690, 0.060, 0.080, 0.075, 0.0, 1.10), (1.728, 0.057, 0.071, 0.076, 0.0, 1.05),
    (1.762, 0.040, 0.050, 0.062, -0.004, 1.0), (1.782, 0.014, 0.020, 0.026, -0.010, 1.0)])


def head():
    p = Piece("head")
    p.core(MASK, 1.558, 1.781, 12, 24, 0.004, tone=0.9)
    # The brow, the ridge that runs into the chin, the cheeks and the jaw. The eyes burn in the gap between.
    for q in both([(1.5, 1.772), (40, 1.768), (66, 1.722), (56, 1.690), (14, 1.671), (1.5, 1.684)]):
        p.plate(MASK, q, 0.007, 0.0012, 0.003, tone=1.10, step=9)
    p.plate(MASK, [(-10, 1.676), (0, 1.688), (10, 1.676), (17, 1.628), (12, 1.585), (0, 1.558), (-12, 1.585), (-17, 1.628)],
            0.009, 0.0012, 0.003, tone=1.18, step=6)
    for q in both([(13, 1.657), (54, 1.677), (64, 1.655), (52, 1.612), (30, 1.600), (18, 1.620)]):
        p.plate(MASK, q, 0.006, 0.0014, 0.003, tone=1.04, step=9)
    for q in both([(15, 1.612), (30, 1.594), (52, 1.606), (60, 1.590), (30, 1.566), (14, 1.584)]):
        p.plate(MASK, q, 0.005, 0.0012, 0.0025, tone=0.92, step=9)
    for q in both([(68, 1.722), (108, 1.735), (112, 1.640), (76, 1.612), (66, 1.655), (60, 1.688)]):
        p.plate(MASK, q, 0.005, 0.0018, tone=0.85)
    for m in (-1, 1):  # slanted slits
        eye = [(m * 15, 1.6655), (m * 34, 1.6765), (m * 52, 1.6845)]
        p.stroke([MASK.at(a, t, 0.0035) for a, t in eye], [MASK.normal(a, t) for a, t in eye], 0.0075, GLOW)
    gem = MASK.at(0, 1.722, 0.010)
    p.hull([gem + Vector(v) for v in ((0, 0.006, 0), (0.010, 0, 0), (-0.010, 0, 0), (0, -0.002, 0.020), (0, 0.003, -0.020))],
           GLOW, 0.0)
    for m in (-1, 1):
        # A frame of light round the gem, then rows of script: over the brow, down the cheeks, along the jaw.
        p.line(MASK, [(m * 3, 1.756), (m * 17, 1.722), (m * 4, 1.690)], 0.0022, 0.0088, RUNE, 4)
        for i, (a, z, size) in enumerate(((27, 1.748, 0.013), (39, 1.741, 0.013), (50, 1.730, 0.012),
                                         (24, 1.727, 0.014), (36, 1.719, 0.014), (48, 1.710, 0.013),
                                         (25, 1.704, 0.012), (37, 1.699, 0.012))):
            p.rune(MASK, m * a, z, size, 0.0088, (i * 7 + (3 if m > 0 else 0)) % 12, size * 0.17)
        for i, (a, z, size) in enumerate(((27, 1.650, 0.014), (38, 1.655, 0.014), (50, 1.660, 0.013),
                                         (28, 1.632, 0.013), (40, 1.636, 0.013), (51, 1.640, 0.012),
                                         (33, 1.615, 0.011), (44, 1.619, 0.011))):
            p.rune(MASK, m * a, z, size, 0.0078, (i * 5 + (1 if m > 0 else 6)) % 12, size * 0.17)
        p.line(MASK, [(m * 9, 1.657), (m * 14, 1.628), (m * 10, 1.592)], 0.0020, 0.0105, RUNE, 4)
    for i, (z, size) in enumerate(((1.652, 0.013), (1.633, 0.012), (1.614, 0.011), (1.597, 0.009))):
        # Down the ridge itself: a chain of small marks, one half on each side of it.
        for m in (-1, 1):
            a = [(m * 1.0, z + size * 0.45), (m * 6.0, z), (m * 1.0, z - size * 0.45)]
            p.stroke([MASK.at(x, t, 0.0108) for x, t in a], [MASK.normal(x, t) for x, t in a], 0.0019, RUNE)
    hood(p)
    return p


def hood(p):
    # Arches from the opening to the back of the head: (y at the top, y at the bottom, half width, top, bottom).
    arches = [(0.098, 0.052, 0.088, 1.778, 1.520), (0.094, 0.048, 0.098, 1.790, 1.512), (0.040, 0.018, 0.107, 1.803, 1.505),
              (-0.025, -0.020, 0.112, 1.800, 1.500), (-0.090, -0.060, 0.104, 1.777, 1.500),
              (-0.140, -0.092, 0.078, 1.730, 1.505), (-0.165, -0.110, 0.040, 1.670, 1.510), (-0.168, -0.116, 0.0012, 1.640, 1.512)]
    grid = []
    for k, (yt, yb, w, top, low) in enumerate(arches):
        row = []
        for j in range(17):
            u = j / 8 - 1  # -1 the left hem, 0 the crown, 1 the right hem
            a = abs(u)
            h = 1 - a**(1.75 if k < 5 else 2.1)  # height
            x = w * math.copysign(min(1.0, (a * 1.75) ** 0.86) if a < 0.57 else 1.0 - 0.34 * ((a - 0.57) / 0.43) ** 1.5, u)
            fold = 0.004 * math.sin(k * 2.3 + j * 1.9) * (k < 6)
            row.append(Vector((x + (fold if a > 0.2 else 0), yb + (yt - yb) * h**0.8 + fold, low + (top - low) * h)))
        grid.append(row)
    if grid:
        p.cloth(grid, 0.007, tone=lambda i, j: 0.92 if i == 0 else 0.72 + 0.10 * math.sin(i * 1.7 + j * 0.9))
    for j in range(2, 15):  # runes along the rim, faint
        if j in (7, 8, 9):
            continue
        a, b = grid[1][j], grid[2][j]
        n = (grid[1][j + 1] - grid[1][j - 1]).cross(b - a).normalized()
        if n.dot(a - Vector((0, 0, 1.66))) < 0:
            n.negate()
        p.glyph(a.lerp(b, 0.34) + n * 0.006, n, grid[1][j - 1 if j > 8 else j + 1] - a, 0.015, (j * 5) % 12, 0.0022)


# ---------------------------------------------------------------- the cloth


def shawl():
    """Two turns of cloth round the neck and the shoulders."""
    p = Piece("shawl")
    cols = 36
    for turn, (z0, z1, r0, r1, d0, d1, tilt) in enumerate(((1.470, 1.352, 0.080, 0.176, 0.066, 0.114, 0.006),
                                                          (1.520, 1.415, 0.060, 0.136, 0.058, 0.100, -0.016),
                                                          (1.535, 1.470, 0.056, 0.098, 0.060, 0.090, 0.012))):
        rows = 8
        grid = []
        for i in range(rows + 1):
            u = i / rows
            row = []
            for j in range(cols):
                a = 2 * math.pi * j / cols
                s, c = math.sin(a), math.cos(a)
                bulge = 0.007 * math.sin(u * math.pi * 3.0 + math.sin(a + turn * 2.1) * 2.2) * min(1, 4 * u)
                w = r0 + (r1 - r0) * math.sin(u * math.pi / 2) ** 0.9 + bulge
                d = d0 + (d1 - d0) * math.sin(u * math.pi / 2) ** 0.9 + bulge
                rag = (0.007 * math.sin(j * 2.4) + 0.012 * (c < -0.3)) * (u == 1) * (turn == 0)
                z = z0 + (z1 - z0) * u**1.35 + tilt * s * u + 0.010 * c * u - rag
                row.append(Vector((w * s, d * c - 0.012, z)))
            grid.append(row)

        def weigh(i, j, grid=grid, turn=turn):
            v = grid[i][j]
            arm = min(max((abs(v.x) - 0.095) / 0.09, 0), 1) * 0.55 * (turn == 0) + 0.2 * (turn == 1) * (abs(v.x) > 0.11)
            side = "upper_arm.R" if v.x > 0 else "upper_arm.L"
            up = 0.35 * (turn == 2)
            return {"chest": 1 - arm - up, side: arm, "neck": up}

        flip = [row[::-1] for row in grid]
        p.cloth(flip, 0.007, weigh=lambda i, j, f=weigh: f(i, cols - 1 - j), ring=True,
                tone=lambda i, j, t=turn: 0.74 + 0.16 * math.sin(i * math.pi * 3.0 / 8 + 0.9 + math.sin(2 * math.pi * j / 36 + t * 2.1) * 2.2))
    return p


CLOAK_TOP, CLOAK_ROWS, CLOAK_COLS = 1.42, 17, 13
CLOAK_BONES = 4


def cloak_point(m, u, v):
    """The cloak at rest; u from the slit in the middle of the back (0) to the front edge (1), v down (0..1)."""
    a = math.radians(180 - (9 + 86 * u) + 6 * v * (1 - u))
    out = 0.60 + 0.40 * v
    fold = 0.012 * v * math.sin(u * 15 + 0.8) + 0.006 * v * math.sin(u * 31 + v * 3)
    r_x = 0.115 + 0.165 * v**1.15 * out + fold
    r_y = 0.098 + 0.085 * v + fold
    slit = 0.055 * v * (1 - u)  # the halves drift apart
    return Vector((m * (math.sin(a) * r_x + slit), math.cos(a) * r_y - 0.012, CLOAK_TOP - v * 1.24))


def cloak():
    p = Piece("cloak")
    for m in (-1, 1):
        rag = random.Random(5 + m)
        cut = [min(1.0, 0.86 + 0.14 * (0.5 + 0.5 * math.sin(j * 1.15 + 1.2 + m * 0.4)) - (0.075 if j % 2 else 0.0) * rag.uniform(0.5, 1.3))
               for j in range(CLOAK_COLS)]
        grid = []
        for i in range(CLOAK_ROWS):
            v = i / (CLOAK_ROWS - 1)
            grid.append([cloak_point(m, j / (CLOAK_COLS - 1), v * cut[j]) for j in range(CLOAK_COLS)])

        def weigh(i, j, m=m, cut=cut):
            v, u = i / (CLOAK_ROWS - 1) * cut[j], j / (CLOAK_COLS - 1)
            side = "R" if m > 0 else "L"
            out = {}
            k = v * CLOAK_BONES - 0.5
            low = math.floor(k)
            for bone, share in ((low, 1 - (k - low)), (low + 1, k - low)):
                name = "chest" if bone < 0 else None
                bone = min(bone, CLOAK_BONES - 1)
                for chain, part in (("in", 1 - u), ("out", u)):
                    key = name or "cloak_%s_%d.%s" % (chain, bone, side)
                    out[key] = out.get(key, 0) + share * part
            return out

        last = CLOAK_ROWS - 2
        holes = {(last - 2, 4 if m > 0 else 8), (last - 3, 9 if m > 0 else 2), (last - 1, 6)}
        mats = (lambda i, j: GLOW if i == last else (CHAR if i >= last - 2 else CLOTH))
        rows = [r if m > 0 else r[::-1] for r in grid]
        w = weigh if m > 0 else (lambda i, j, f=weigh: f(i, CLOAK_COLS - 1 - j))
        hs = holes if m > 0 else {(i, CLOAK_COLS - 2 - j) for i, j in holes}
        # The glowing hem is thin: its row is squeezed towards the edge.
        for j in range(CLOAK_COLS):
            rows[last][j] = rows[last + 1][j].lerp(rows[last][j], 0.16)
        p.cloth(rows, 0.005, weigh=w, holes=hs, mats=mats,
                tone=lambda i, j: (0.76 + 0.17 * math.sin(j * 1.9 + 0.6)) * (1.0 if i < last - 2 else 1.2))
        # The border: script between two lines.
        band, half = 0.70, 0.021
        for k in range(24):
            u0, u1 = k / 24, (k + 1) / 24
            for dv in (-half, half):
                a, b = cloak_point(m, u0, band + dv), cloak_point(m, u1, band + dv)
                border(p, m, [(a, b)], (u0 + u1) / 2, band, 0.0035)
            if k % 2 == 0 and 0 < k < 23:
                u = (k + 1) / 24
                at = cloak_point(m, u, band)
                side = (cloak_point(m, u + 0.02, band) - cloak_point(m, u - 0.02, band)).normalized()
                up = (cloak_point(m, u, band - 0.02) - cloak_point(m, u, band + 0.02)).normalized()
                g = RUNES[(k * 5 + (m > 0)) % 12]
                border(p, m, [(at + side * (x0 - .5) * 0.020 + up * (y0 - .5) * 0.032,
                               at + side * (x1 - .5) * 0.020 + up * (y1 - .5) * 0.032) for x0, y0, x1, y1 in g], u, band, 0.0045)
    return p


def border(p, m, strokes, u, v, width):
    n = (cloak_point(m, u + 0.02, v) - cloak_point(m, u - 0.02, v)).cross(cloak_point(m, u, v + 0.02) - cloak_point(m, u, v - 0.02))
    n = n.normalized()
    if n.dot(cloak_point(m, u, v) - Vector((0, 0, CLOAK_TOP - v * 1.24))) < 0:
        n.negate()
    side = "R" if m > 0 else "L"
    k = v * CLOAK_BONES - 0.5
    low = math.floor(k)
    share = {}
    for bone, s in ((low, 1 - (k - low)), (low + 1, k - low)):
        share["cloak_in_%d.%s" % (bone, side)] = s * (1 - u)
        share["cloak_out_%d.%s" % (bone, side)] = s * u
    before = len(p.bm.verts)
    for a, b in strokes:
        p.stroke([a + n * 0.004, b + n * 0.004], [n, n], width, RUNE)
    p.bm.verts.ensure_lookup_table()
    for i in range(before, len(p.bm.verts)):
        p.weights[p.bm.verts[i]] = share


# ---------------------------------------------------------------- the limbs


def arm(m):
    s = ".R" if m > 0 else ".L"
    sh, el, wr, kn = (mirrored(v, m) for v in (SHOULDER, ELBOW, WRIST, KNUCKLE))
    up = Piece("upper_arm" + s)
    surf = Surface(sh, el, [(0, 0.029, 0.031, 0.031, 0, 1), (0.2, 0.032, 0.034, 0.033, 0, 1), (0.6, 0.026, 0.028, 0.027, 0, 1),
                            (1, 0.021, 0.023, 0.023, 0, 1)], m)
    up.core(surf, 0.0, 0.93, 5, 12, 0.007)
    up.plate(surf, [(-20, 0.04), (75, 0.00), (165, 0.04), (160, 0.40), (75, 0.46), (-15, 0.40)], 0.005, tone=1.0)
    for a0, a1 in ((-62, 40), (52, 128), (140, 226)):
        up.plate(surf, [(a0, 0.45), (a1, 0.45), (a1 - 8, 0.84), (a0 + 8, 0.84)], 0.004, tone=0.9)
    up.line(surf, [(46, 0.47), (46, 0.82)], 0.0045, 0.001)
    for i in range(4):
        up.rune(surf, 90, 0.50 + i * 0.085, 0.018, 0.0062, (i * 4 + 1) % 12)

    fore = Piece("forearm" + s)
    fore.lathe([(0.020, -0.020), (0.024, -0.013), (0.024, 0.013), (0.020, 0.020)], "X", el, 12, FRAME, 1.5)
    for k in (-1, 1):
        fore.lathe([(0.017, -0.003 * k), (0.017, 0.005 * k), (0.011, 0.008 * k)][::k], "X", el + Vector((k * 0.021, 0, 0)), 12,
                   PLATE, 1.15)
    surf = Surface(el, wr, [(0, 0.018, 0.020, 0.020, 0, 1), (0.22, 0.027, 0.028, 0.030, 0, 1), (0.6, 0.022, 0.023, 0.024, 0, 1),
                            (1, 0.014, 0.015, 0.015, 0, 1)], m)
    fore.core(surf, 0.04, 0.97, 6, 10, 0.011)
    # Open along the front: a piston and a vein of blood between the shells.
    fore.plate(surf, [(48, 0.10), (100, 0.05), (178, 0.12), (172, 0.90), (100, 0.94), (52, 0.88)], 0.004, tone=1.02)
    fore.plate(surf, [(186, 0.12), (262, 0.08), (312, 0.14), (306, 0.88), (262, 0.94), (190, 0.90)], 0.004, tone=0.95)
    fore.plate(surf, [(-44, 0.12), (44, 0.12), (30, 0.26), (-30, 0.26)], 0.004, tone=1.1)
    fore.plate(surf, [(-30, 0.80), (30, 0.80), (44, 0.92), (-44, 0.92)], 0.004, tone=1.1)
    fore.tube([surf.at(-16, 0.2, -0.004), surf.at(-14, 0.85, -0.003)], 0.0036, tone=2.2)
    fore.tube([surf.at(14, 0.2, -0.003), surf.at(10, 0.85, -0.002)], 0.0045, mat=GLOW)
    for i in range(6):
        fore.rune(surf, 108, 0.20 + i * 0.105, 0.019, 0.0062, (i * 7 + 3 * (m > 0)) % 12)
    fore.lathe([(0.019, 0.0), (0.021, 0.004), (0.021, 0.014), (0.018, 0.018)], "Z", wr + Vector((0, 0, 0.002)), 10, PLATE, 1.1)

    hand = Piece("hand" + s)
    axis = (kn - wr).normalized()
    out = Vector((m, 0, 0))
    out = (out - axis * out.dot(axis)).normalized()  # the back of the hand
    fwd = Vector((0, 1, 0))
    fwd = (fwd - axis * fwd.dot(axis) - out * fwd.dot(out)).normalized()  # towards the thumb
    hand.hull([wr + axis * t + fwd * y + out * x for t, w, d in ((0.004, 0.013, 0.010), (0.045, 0.027, 0.011), (0.078, 0.026, 0.009))
               for y in (-w, w) for x in (-d, d)], FRAME, 0.004, 1.3)
    hand.hull([wr + axis * t + fwd * y + out * x for t, w in ((0.012, 0.012), (0.050, 0.024), (0.076, 0.021))
               for y in (-w, w) for x in (0.009, 0.015)], PLATE, 0.003, 1.05)
    hand.glyph(wr + axis * 0.048 + out * 0.0165, out, -axis, 0.024, 6, 0.0035, GLOW)
    base, tips, thumb = Piece("fingers" + s), Piece("fingertips" + s), Piece("thumb" + s)
    for i, (y, l) in enumerate(((0.021, 0.92), (0.007, 1.04), (-0.007, 1.0), (-0.020, 0.82))):
        a = kn + fwd * y - axis * 0.004
        b = a + axis * 0.040 * l + fwd * y * 0.12
        c = b + axis * 0.028 * l - out * 0.004
        d = c + axis * 0.028 * l - out * 0.010
        finger(base, a, b, 0.0068, 0.0060)
        finger(tips, b, c, 0.0060, 0.0052)
        finger(tips, c, d, 0.0052, 0.0012)
        base.box((0.005, 0.005, 0.005), b + out * 0.005, mat=GLOW, bevel=0.0)
    a = wr + axis * 0.022 + fwd * 0.022 - out * 0.004
    b = a + axis * 0.030 + fwd * 0.018 - out * 0.004
    finger(thumb, a, b, 0.0078, 0.0064)
    finger(thumb, b, b + axis * 0.040 + fwd * 0.004 - out * 0.006, 0.0062, 0.0014)
    return [up, fore, hand, base, tips, thumb]


def finger(p, a, b, r0, r1):
    along = (b - a).normalized()
    s = along.orthogonal().normalized()
    q = along.cross(s)
    pts = [c + (s * math.cos(t) + q * math.sin(t)) * r for c, r in ((a, r0 * 0.8), (a.lerp(b, 0.2), r0), (b, r1))
           for t in (math.pi / 3 * k for k in range(6))]
    p.hull(pts, PLATE, 0.0, 0.95)


def leg(m):
    s = ".R" if m > 0 else ".L"
    hip, kne, ank, tip = (mirrored(v, m) for v in (HIP, KNEE, ANKLE, TIP))
    th = Piece("thigh" + s)
    surf = Surface(hip, kne, [(-0.06, 0.040, 0.044, 0.050, 0, 1), (0.05, 0.057, 0.058, 0.068, 0, 0.98), (0.25, 0.061, 0.060, 0.066, 0, 0.96),
                              (0.55, 0.052, 0.053, 0.053, 0, 0.95), (0.85, 0.040, 0.043, 0.042, 0, 0.95), (1.0, 0.034, 0.036, 0.036, 0, 1)], m)
    th.core(surf, -0.06, 0.97, 9, 16, 0.007)
    th.plate(surf, [(-42, 0.10), (-10, 0.03), (38, -0.045), (44, 0.46), (30, 0.86), (0, 0.92), (-30, 0.86), (-46, 0.46)], 0.006, tone=1.02)
    th.plate(surf, [(48, 0.00), (92, -0.04), (132, 0.05), (128, 0.40), (92, 0.46), (52, 0.42)], 0.007, tone=1.08)
    th.plate(surf, [(52, 0.45), (92, 0.49), (128, 0.43), (124, 0.80), (90, 0.88), (46, 0.84)], 0.006, tone=0.96)
    th.plate(surf, [(140, 0.13), (180, 0.17), (220, 0.15), (222, 0.40), (180, 0.44), (138, 0.40)], 0.005, tone=0.84)
    th.plate(surf, [(138, 0.43), (180, 0.47), (224, 0.43), (226, 0.68), (180, 0.72), (134, 0.68)], 0.005, tone=0.90)
    th.plate(surf, [(134, 0.71), (180, 0.75), (226, 0.71), (220, 0.90), (140, 0.90)], 0.005, tone=0.84)
    th.plate(surf, [(-52, 0.14), (-52, 0.84), (-126, 0.84), (-130, 0.20)], 0.004, tone=0.80)
    th.lathe([(0.024, 0.0), (0.024, 0.006), (0.017, 0.010)], "X", hip + Vector((m * 0.064, 0, -0.045)), 12, PLATE, 1.15) if m > 0 else \
        th.lathe([(0.017, -0.010), (0.024, -0.006), (0.024, 0.0)], "X", hip + Vector((m * 0.064, 0, -0.045)), 12, PLATE, 1.15)
    for i in range(8):  # a column of script down the outside
        th.rune(surf, 72, 0.20 + i * 0.078 + (0.03 if i > 2 else 0), 0.022, 0.0095 if i < 3 else 0.0085, (i * 5 + 2 * (m > 0)) % 12)
    th.line(surf, [(46, 0.06), (48, 0.45), (40, 0.84)], 0.0042, 0.001)

    sh = Piece("shin" + s)
    sh.disc(kne, 0.036, 0.062, m)
    surf = Surface(kne, ank, [(0.0, 0.030, 0.032, 0.030, 0, 1), (0.14, 0.039, 0.040, 0.042, 0, 0.95), (0.32, 0.041, 0.040, 0.053, 0, 0.92),
                              (0.60, 0.031, 0.034, 0.038, 0, 0.92), (0.88, 0.021, 0.025, 0.024, 0, 0.95), (1.0, 0.018, 0.020, 0.020, 0, 1)], m)
    sh.core(surf, 0.06, 0.97, 8, 14, 0.008)
    # The knee guard: an angular block over the hinge.
    sh.hull([kne + Vector((x, y, z)) for x, y, z in
             [(sx * w, y, z) for sx in (-1, 1) for w, y, z in ((0.020, 0.030, 0.052), (0.028, 0.044, 0.020), (0.026, 0.050, -0.016),
                                                               (0.014, 0.044, -0.056), (0.024, 0.026, -0.030), (0.020, 0.022, 0.048))]],
            PLATE, 0.004, 1.12)
    sh.box((0.020, 0.006, 0.008), kne + Vector((0, 0.0495, -0.026)), mat=GLOW, bevel=0.0)
    sh.plate(surf, [(-46, 0.17), (0, 0.11), (46, 0.17), (52, 0.40), (30, 0.78), (0, 0.90), (-30, 0.78), (-52, 0.40)], 0.007, tone=1.05)
    for a in (-1, 1):
        sh.plate(surf, [(a * 56, 0.12), (a * 116, 0.10), (a * 122, 0.42), (a * 58, 0.42)], 0.006, tone=0.98)
        sh.plate(surf, [(a * 56, 0.45), (a * 122, 0.45), (a * 116, 0.88), (a * 40, 0.88), (a * 36, 0.78)], 0.005, tone=0.88)
        sh.line(surf, [(a * 34, 0.27), (a * 30, 0.47)], 0.0055, 0.0082)
    sh.plate(surf, [(126, 0.14), (180, 0.10), (234, 0.14), (232, 0.44), (180, 0.52), (128, 0.44)], 0.006, tone=0.92)
    sh.plate(surf, [(126, 0.48), (180, 0.56), (234, 0.48), (228, 0.86), (180, 0.90), (132, 0.86)], 0.005, tone=0.84)
    for i in range(4):
        sh.rune(surf, 0, 0.24 + i * 0.105, 0.024 - i * 0.002, 0.0095, (i * 7 + 4 * (m > 0)) % 12)
    for i in range(3):
        sh.rune(surf, 86, 0.18 + i * 0.085, 0.020, 0.0085, (i * 3 + 5) % 12)

    ft = Piece("foot" + s)
    ft.disc(ank, 0.027, 0.044, m)
    ft.hull([ank + Vector((x, y, z)) for x, y, z in
             [(sx * w, y, z) for sx in (-1, 1) for w, y, z in ((0.014, 0.022, 0.018), (0.018, 0.031, -0.004), (0.014, 0.026, -0.034),
                                                               (0.016, -0.022, -0.012), (0.012, -0.018, -0.036))]], PLATE, 0.003, 1.05)
    ft.hull([ank + Vector((x, y, -0.030)) for x, y in ((-0.014, 0), (0.014, 0), (0, 0.022), (0, -0.018))] +
            [ank + Vector((x, y, -0.062)) for x, y in ((-0.011, 0), (0.011, 0), (0, 0.019), (0, -0.013))] + [tip], PLATE, 0.0, 1.1)
    return [th, sh, ft]


# ---------------------------------------------------------------- the skeleton

def bones():
    """name -> (head, tail, parent)."""
    out = {
        "root": ((0, 0, 0), (0, 0, 0.12), None),
        "hips": ((0, 0, 1.00), (0, 0, 1.10), "root"), "spine": ((0, 0, 1.10), (0, 0, 1.22), "hips"),
        "chest": ((0, 0, 1.22), (0, -0.008, 1.43), "spine"), "neck": ((0, -0.010, 1.43), (0, 0, 1.56), "chest"),
        "head": ((0, 0, 1.56), (0, 0, 1.80), "neck"),
    }
    for m, s in ((1, ".R"), (-1, ".L")):
        j = {k: mirrored(v, m) for k, v in dict(hip=HIP, knee=KNEE, ankle=ANKLE, tip=TIP, shoulder=SHOULDER, elbow=ELBOW,
                                                wrist=WRIST, knuckle=KNUCKLE).items()}
        hand = (j["knuckle"] - j["wrist"]).normalized()
        out["shoulder" + s] = ((m * 0.03, -0.008, 1.40), j["shoulder"], "chest")
        out["upper_arm" + s] = (j["shoulder"], j["elbow"], "shoulder" + s)
        out["forearm" + s] = (j["elbow"], j["wrist"], "upper_arm" + s)
        out["hand" + s] = (j["wrist"], j["knuckle"], "forearm" + s)
        out["fingers" + s] = (j["knuckle"], j["knuckle"] + hand * 0.038, "hand" + s)
        out["fingertips" + s] = (j["knuckle"] + hand * 0.038, j["knuckle"] + hand * 0.09, "fingers" + s)
        out["thumb" + s] = (j["wrist"] + hand * 0.022 + Vector((0, 0.022, 0)), j["wrist"] + hand * 0.09 + Vector((0, 0.045, 0)), "hand" + s)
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


def build():
    """The whole of her: (armature, mesh object)."""
    for data in (bpy.data.objects, bpy.data.meshes, bpy.data.armatures, bpy.data.actions):
        for item in list(data):
            data.remove(item)
    skeleton = rig()
    pieces = [hips(), spine(), chest(), neck(), head(), shawl(), cloak()] + arm(1) + arm(-1) + leg(1) + leg(-1)
    objs = []
    for piece in pieces:
        piece.bm.verts.index_update()
        weights = {v.index: w for v, w in piece.weights.items()}
        obj = piece.build()
        count = len(obj.data.vertices)
        shares = [weights.get(i, {piece.name: 1.0}) for i in range(count)]
        for name in {b for s in shares for b in s}:
            group = obj.vertex_groups.new(name=name)
            for i, share in enumerate(shares):
                if share.get(name, 0) > 0.001:
                    group.add([i], share[name], "REPLACE")
        objs.append(obj)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    body = objs[0]
    body.name = body.data.name = "Mage"
    lib.bake_shade(body, 40, 0.10, 0.55)
    body.data.color_attributes.active_color = body.data.color_attributes[lib.COLOR_LAYER]
    body.data.color_attributes.render_color_index = body.data.color_attributes.active_color_index
    body.parent = skeleton
    body.modifiers.new("Armature", "ARMATURE").object = skeleton
    print("[mage] %d triangles, %d bones" % (sum(len(f.vertices) - 2 for f in body.data.polygons), len(skeleton.data.bones)))
    return skeleton, body


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir = dict(zip(argv[::2], argv[1::2])).get("--out", "mods/core/models")
    skeleton, _body = build()
    load("mage_clips").author(skeleton)
    path = os.path.join(out_dir, "mage.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_normals=True, export_texcoords=False,
                              export_skins=True, export_animations=True, export_animation_mode="NLA_TRACKS",
                              export_vertex_color="ACTIVE", export_optimize_animation_size=True)
    print("[mage] ->", path)


if __name__ == "__main__":
    main()
