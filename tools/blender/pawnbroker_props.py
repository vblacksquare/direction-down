"""What the Pawnbroker holds, modelled by code after her concept: the axe with a percent sign cut through its blade
and the bouquet of hydrangeas. Each is built about the point where the hand holds it, its handle or stems along Z, so
pawnbroker.py only has to put it into the palm.

Blender space, metres, her own size (she stands about 7.4 m tall). Colours are linear RGB, written per face corner."""

import math

import bmesh
from mathutils import Euler, Matrix, Vector

IRON = (0.085, 0.082, 0.088)
IRON_EDGE = (0.30, 0.29, 0.30)
IRON_DARK = (0.045, 0.043, 0.048)
WOOD = (0.13, 0.062, 0.034)
LEATHER = (0.055, 0.026, 0.019)
STEM = (0.085, 0.13, 0.045)
LEAF = (0.075, 0.125, 0.05)
LEAF_LIGHT = (0.12, 0.18, 0.07)
PETALS = ((0.17, 0.25, 0.66), (0.23, 0.32, 0.74), (0.30, 0.40, 0.80), (0.20, 0.26, 0.62))
HEART = (0.55, 0.55, 0.62)

# The axe: the hand holds the origin; the head hangs below it, its edge towards -X.
AXE_TOP = 0.32
AXE_HEAD = -2.60  # the middle of the blade
AXE_THICK = 0.17


class Part:
    """A bmesh with a colour per face."""

    def __init__(self):
        self.bm = bmesh.new()
        self.layer = self.bm.loops.layers.float_color.new("Col")
        self.sign = set()  # the faces inside the percent sign

    def face(self, verts, colour):
        try:
            f = self.bm.faces.new(verts)
        except ValueError:
            return None
        for loop in f.loops:
            loop[self.layer] = (*colour, 1.0)
        return f

    def prism(self, a, b, ra, rb, colour, segments=6, turn=0.0):
        """A faceted bar from a to b."""
        a, b = Vector(a), Vector(b)
        z = (b - a).normalized()
        x = z.orthogonal().normalized()
        y = z.cross(x)
        rings = []
        for p, r in ((a, ra), (b, rb)):
            rings.append([self.bm.verts.new(p + (x * math.cos(t) + y * math.sin(t)) * r)
                          for t in (math.tau * i / segments + turn for i in range(segments))])
        for i in range(segments):
            j = (i + 1) % segments
            self.face([rings[0][i], rings[0][j], rings[1][j], rings[1][i]], colour)
        self.face(list(reversed(rings[0])), colour)
        self.face(rings[1], colour)

    def plate(self, outline, holes, thickness_at, colour_at):
        """A flat plate in the XZ plane with holes through it. thickness_at(x, z): half its thickness there."""
        edges = []
        flat = bmesh.new()
        inner = set()
        for loop in [outline] + holes:
            ring = [flat.verts.new((x, 0.0, z)) for x, z in loop]
            if loop is not outline:
                inner.update(ring)
            edges += [flat.edges.new((ring[i], ring[(i + 1) % len(ring)])) for i in range(len(ring))]
        bmesh.ops.triangle_fill(flat, edges=edges, use_beauty=True, use_dissolve=False, normal=(0.0, -1.0, 0.0))
        bmesh.ops.recalc_face_normals(flat, faces=flat.faces)
        front, back = {}, {}
        for v in flat.verts:
            h = thickness_at(v.co.x, v.co.z)
            front[v] = self.bm.verts.new((v.co.x, -h, v.co.z))
            back[v] = self.bm.verts.new((v.co.x, h, v.co.z))
        for f in flat.faces:
            c = f.calc_center_median()
            vs = list(f.verts) if f.normal.y < 0.0 else list(reversed(f.verts))
            self.face([front[v] for v in vs], colour_at(c.x, c.z, False))
            self.face([back[v] for v in reversed(vs)], colour_at(c.x, c.z, False))
        for e in flat.edges:
            if len(e.link_faces) == 1:
                a, b = e.verts
                m = (a.co + b.co) / 2
                wall = self.face([front[a], front[b], back[b], back[a]], colour_at(m.x, m.z, True))
                if a in inner:
                    self.sign.add(wall)
        flat.free()
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)

    def add(self, other, matrix):
        """Takes over the faces of another part, placed by `matrix`."""
        made = {v: self.bm.verts.new(matrix @ v.co) for v in other.bm.verts}
        for f in other.bm.faces:
            self.face([made[v] for v in f.verts], f.loops[0][other.layer][:3])


def _circle(x, z, r, n=12):
    return [(x + math.cos(math.tau * i / n) * r, z + math.sin(math.tau * i / n) * r) for i in range(n)]


def axe():
    """A heavy one-bladed executioner's axe. The percent sign is a real hole: the sky shows through it."""
    part = Part()
    # The handle, the wrapping where the hand holds it, and the socket of the head.
    part.prism((0, 0, AXE_TOP), (0, 0, AXE_HEAD + 0.62), 0.105, 0.125, WOOD, 8)
    for i in range(5):
        z = 0.24 - i * 0.12
        part.prism((0, 0, z), (0, 0, z - 0.105), 0.135, 0.128, LEATHER, 8, turn=0.2 * i)
    part.prism((0, 0, AXE_TOP + 0.05), (0, 0, AXE_TOP - 0.06), 0.15, 0.14, IRON, 8)
    part.prism((0, 0, AXE_HEAD + 0.86), (0, 0, AXE_HEAD + 0.60), 0.215, 0.235, IRON_EDGE, 8)
    # The head: a square poll on the right, a crescent on the left. The percent sign reads from the front.
    z0 = AXE_HEAD
    arc = [(-1.02, 1.04), (-1.33, 0.78), (-1.56, 0.44), (-1.68, 0.05), (-1.67, -0.36), (-1.53, -0.76), (-1.28, -1.12),
           (-0.96, -1.36)]
    inset = [(-0.94, 0.82), (-1.14, 0.62), (-1.30, 0.35), (-1.38, 0.03), (-1.37, -0.30), (-1.26, -0.62), (-1.07, -0.90),
             (-0.88, -1.08)]
    outline = [(0.56, 0.50), (0.24, 0.62), (-0.22, 0.60), (-0.52, 0.54), (-0.78, 0.62)] + inset + \
        [(-0.76, -0.86), (-0.54, -0.70), (-0.22, -0.62), (0.24, -0.64), (0.56, -0.52), (0.64, 0.0)]
    outline = [(x, z + z0) for x, z in reversed(outline)]
    slash = [(-0.98, 0.33), (-0.87, 0.41), (-0.17, -0.37), (-0.28, -0.45)]
    holes = [_circle(-0.30, z0 + 0.20, 0.165), _circle(-0.86, z0 - 0.24, 0.165), [(x, z + z0) for x, z in slash]]

    def thickness(x, _z):
        return AXE_THICK + 0.05 * x  # a slope and not a curve, so the sides stay flat

    def colour(x, z, rim):
        worn = 0.5 + 0.5 * math.sin(x * 5.1 + (z - z0) * 3.7)
        base = IRON_DARK if rim else IRON
        return tuple(c * (0.85 + 0.35 * worn) for c in base)

    part.plate(outline, holes, thickness, colour)
    # The ground edge, a brighter band with two nicks in it.
    nicks = {2: 0.07, 5: 0.10}
    for i in range(len(arc) - 1):
        (ax, az), (bx, bz) = arc[i], arc[i + 1]
        (cx, cz), (dx, dz) = inset[i], inset[i + 1]
        if i in nicks:
            t = nicks[i]
            mid = (ax * 0.45 + bx * 0.55 + t, az * 0.45 + bz * 0.55 + 0.02)
            ends = [((ax, az), (ax * 0.55 + bx * 0.45, az * 0.55 + bz * 0.45)), None,
                    ((ax * 0.38 + bx * 0.62, az * 0.38 + bz * 0.62), (bx, bz))]
            rim = [ends[0][0], ends[0][1], mid, ends[2][0], ends[2][1]]
        else:
            rim = [(ax, az), (bx, bz)]
        shade = 0.82 + 0.3 * ((i * 3) % 4) / 3
        tint = tuple(c * shade for c in IRON_EDGE)
        for side in (-1, 1):
            vs = [part.bm.verts.new((x, side * 0.012, z + z0)) for x, z in rim]
            vs += [part.bm.verts.new((dx, side * thickness(dx, dz), dz + z0)),
                   part.bm.verts.new((cx, side * thickness(cx, cz), cz + z0))]
            part.face(vs if side < 0 else list(reversed(vs)), tint)
    for i, sign in ((0, 1), (-1, -1)):  # the two ends of the band
        (ax, az), (cx, cz) = arc[i], inset[i]
        vs = [part.bm.verts.new((ax, -0.012, az + z0)), part.bm.verts.new((cx, -thickness(cx, cz), cz + z0)),
              part.bm.verts.new((cx, thickness(cx, cz), cz + z0)), part.bm.verts.new((ax, 0.012, az + z0))]
        part.face(vs if sign > 0 else list(reversed(vs)), IRON)
    bmesh.ops.remove_doubles(part.bm, verts=part.bm.verts, dist=1e-4)
    bmesh.ops.recalc_face_normals(part.bm, faces=part.bm.faces)
    return part


def _floret(colour, open_by):
    """One flower of a hydrangea: four broad petals about +Z."""
    part = Part()
    for i in range(4):
        turn = Matrix.Rotation(math.tau * i / 4 + 0.2, 4, "Z")
        pts = [(0.0, 0.0, 0.0), (0.052, 0.045, 0.018), (0.050, 0.108, 0.030 * open_by), (0.0, 0.135, 0.018 * open_by),
               (-0.050, 0.108, 0.030 * open_by), (-0.052, 0.045, 0.018)]
        vs = [part.bm.verts.new(turn @ Vector(p)) for p in pts]
        shade = 0.9 + 0.12 * (i % 2)
        tint = tuple(c * shade for c in colour)
        part.face([vs[0], vs[1], vs[2], vs[3]], tint)
        part.face([vs[0], vs[3], vs[4], vs[5]], tuple(c * 0.92 for c in tint))
    part.prism((0, 0, 0.0), (0, 0, 0.022), 0.017, 0.010, HEART, 4)
    return part


def _leaf(length, width):
    part = Part()
    rows = [(0.0, 0.0), (0.28, 0.8), (0.55, 1.0), (0.8, 0.62), (1.0, 0.0)]
    mid = [part.bm.verts.new((0.0, u * length, 0.03 * length * math.sin(u * 3.0))) for u, _ in rows]
    for side, tint in ((1, LEAF), (-1, LEAF_LIGHT)):
        rim = [part.bm.verts.new((side * w * width / 2, u * length, 0.10 * width + 0.03 * length * math.sin(u * 3.0)))
               for u, w in rows[1:-1]]
        chain = [mid[0]] + rim + [mid[-1]]
        for k in range(len(rows) - 1):
            quad = [mid[k], chain[k], chain[k + 1], mid[k + 1]]
            quad = list(dict.fromkeys(quad))
            if side < 0:
                quad.reverse()
            part.face(quad, tint)
            under = [part.bm.verts.new(v.co - Vector((0.0, 0.0, 0.006))) for v in reversed(quad)]
            part.face(under, tuple(c * 0.8 for c in tint))
    return part


def _head(radius, seed, florets=19):
    """A ball of florets, spread evenly by the golden angle, over a dark green heart that hides the gaps."""
    part = Part()
    ball = bmesh.new()
    bmesh.ops.create_icosphere(ball, subdivisions=1, radius=radius * 0.86)
    vs = {v: part.bm.verts.new(v.co) for v in ball.verts}
    for f in ball.faces:
        part.face([vs[v] for v in f.verts], tuple(c * 0.55 for c in PETALS[0]))
    ball.free()
    for i in range(florets):
        z = 1.0 - (i + 0.5) / florets * 1.62  # none on the underside, where the stem comes in
        r = math.sqrt(max(0.0, 1.0 - z * z))
        a = i * 2.399963 + seed
        n = Vector((r * math.cos(a), r * math.sin(a), z))
        flower = _floret(PETALS[(i * 7 + int(seed * 3)) % len(PETALS)], 0.7 + 0.5 * ((i * 5) % 3) / 2)
        place = Matrix.Translation(n * radius) @ Vector((0, 0, 1)).rotation_difference(n).to_matrix().to_4x4() \
            @ Matrix.Rotation(i * 1.3, 4, "Z") @ Matrix.Scale(radius / 0.245, 4)
        part.add(flower, place)
    return part


def bouquet():
    """Four heads of pale blue hydrangeas with leaves: held at the origin, the stems below it, the flowers above."""
    part = Part()
    heads = [((-0.42, 0.00, 0.78), 0.36, 0.3), ((0.10, -0.12, 1.06), 0.42, 1.4), ((0.06, 0.32, 0.66), 0.40, 2.2),
             ((0.56, 0.06, 0.74), 0.36, 3.1)]
    for (x, y, z), radius, seed in heads:
        top = Vector((x, y, z))
        lean = Vector((x * 0.55, y * 0.55, 1.0)).normalized()
        turn = Vector((0, 0, 1)).rotation_difference(lean).to_matrix().to_4x4()
        part.add(_head(radius, seed), Matrix.Translation(top) @ turn)
        part.prism((x * 0.12, y * 0.12, -0.05), top - lean * radius * 0.7, 0.030, 0.026, STEM, 5)
    for i in range(9):  # the stems below the hand fan out a little
        a = math.tau * i / 9
        foot = Vector((math.cos(a) * 0.15, math.sin(a) * 0.12, -0.66 - 0.05 * (i % 3)))
        part.prism((math.cos(a) * 0.055, math.sin(a) * 0.055, 0.02), foot, 0.030, 0.034, STEM, 5)
    leaves = [(205, -4, 0.78), (160, 10, 0.66), (250, -12, 0.70), (332, 2, 0.80), (22, 8, 0.72), (292, -16, 0.66),
              (90, -14, 0.62), (62, -20, 0.60), (122, -22, 0.62)]
    for turn, droop, size in leaves:
        place = Matrix.Rotation(math.radians(turn - 90), 4, "Z") @ Matrix.Translation((0, 0.12, 0.30)) \
            @ Matrix.Rotation(math.radians(droop + 14), 4, "X") \
            @ Matrix.Rotation(math.radians(38 if turn % 4 < 2 else -38), 4, "Y")
        part.add(_leaf(size, size * 0.66), place)
    return part


def to_object(part, name):
    """The part as an object of the scene, flat shaded, with its colours in the attribute "Col"."""
    import bpy

    mesh = bpy.data.meshes.new(name)
    for f in part.bm.faces:
        f.smooth = False
    part.bm.to_mesh(mesh)
    part.bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj
