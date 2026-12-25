"""Builds what the heroes wear of the items they carry (mods/core/worn.gd): one library, mods/core/models/worn.glb, with a mesh
per item, called as the item is, and one for each part of it that moves: "<item>_hang" swings from its origin, "_flap" is
cloth fixed at its origin, "_flame" burns there, "_spin" turns or floats. The shapes follow the items' icons.

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/worn_items.py -- --out mods/core/models [--only id,id]

With --only the file holds these alone, for a look at them: give it another --out.

Every place here is (x, out, up), metres: out of the surface the item sits on and up the body. What stands on a shoulder looks
ahead along `out`. A band is made for a limb of half width FIT. One matte surface painted through the vertex colours, and
one surface for each colour that glows, so an item costs a draw call or two.
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

FIT = 0.05  # half the width of the limb the bands are made for
CROWN = 0.14  # ... of the head under a crown

STEEL, PALE, IRON, BLACK = "#7b838f", "#a3abb5", "#454b55", "#1e1f26"
RUST, GOLD, BRASS, BRONZE = "#74452f", "#b18c42", "#94743f", "#66502f"
BONE, OLD_BONE, WAX, PAPER = "#cdc2a4", "#978a6e", "#d6caa8", "#c2b088"
WOOD, LEATHER, ROPE, STONE = "#5a432f", "#553b2c", "#87704d", "#767a7c"
OLIVE, VEIL, GREEN = "#59633f", "#4b4663", "#3f5a35"

TEAL, VIOLET, EMBER, ICE = "#4fe0c0", "#9a5cf0", "#ff6a1c", "#7fc8ff"
BOLT, RED, ROSE, LIME = "#ffd35a", "#ff2f2a", "#e65cff", "#7be04a"

parts = []


def rgb(color):
    """Linear, as vertex colours are."""
    c = [int(color[i:i + 2], 16) / 255.0 for i in (1, 3, 5)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


def mix(a, b, t):
    a, b = (rgb(c) if isinstance(c, str) else c for c in (a, b))
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def dark(c, k):
    return mix(c, "#000000", k)


def light(c, k):
    return mix(c, "#ffffff", k)


def at(p):
    """(x, out, up) in Blender's axes, which glTF turns into up = Y, out = Z."""
    return Vector((p[0], -p[1], p[2]))


def way(d):
    return at(d).normalized()


def turned(axis, hint=(0, 1, 0)):
    """A frame whose Z runs along `axis` and whose Y looks to `hint` as far as it can."""
    z = way(axis)
    y = at(hint) - z * at(hint).dot(z)
    if y.length < 1e-4:
        y = z.orthogonal()
    y.normalize()
    return Matrix((y.cross(z), y, z)).transposed()


class Part:
    def __init__(self, name, pivot=(0, 0, 0)):
        self.name, self.pivot = name, at(pivot)
        self.bm = bmesh.new()
        self.tint = self.bm.faces.layers.float_vector.new("tint")
        self.glows = []  # [colour, strength], material 1 and on
        parts.append(self)

    # What everything below ends with: the faces get their colour, or their light.
    def paint(self, faces, color, glow=None, vary=0.05):
        index = 0
        if glow:
            if glow not in self.glows:
                self.glows.append(glow)
            index = self.glows.index(glow) + 1
        base = rgb(color) if isinstance(color, str) else color
        for f in faces:
            k = 1.0 + random.uniform(-vary, vary)
            f[self.tint] = Vector(base) * k
            f.material_index = index
        return faces

    def _rings(self, rings, color, glow, caps=(True, True), closed=False):
        made = [[self.bm.verts.new(p) for p in ring] for ring in rings]
        n = len(made[0])
        faces = []
        pairs = list(zip(made, made[1:] + made[:1])) if closed else list(zip(made, made[1:]))
        for low, high in pairs:
            for k in range(n):
                k2 = (k + 1) % n
                faces.append(self.bm.faces.new([low[k], low[k2], high[k2], high[k]]))
        if not closed:
            if caps[0]:
                faces.append(self.bm.faces.new(list(reversed(made[0]))))
            if caps[1]:
                faces.append(self.bm.faces.new(made[-1]))
        bmesh.ops.remove_doubles(self.bm, verts=[v for r in made for v in r], dist=1e-6)
        faces = [f for f in faces if f.is_valid]
        if isinstance(color, list):  # one for every ring
            for i, f in enumerate(faces):
                self.paint([f], color[min(i // n, len(color) - 1)], glow)
            return faces
        return self.paint(faces, color, glow)

    def lathe(self, where, axis, profile, color, seg=8, glow=None, hint=(0, 1, 0), squash=1.0, turn=0.5):
        """profile = [(radius, along the axis), ...]; squash flattens it toward `hint`."""
        frame = turned(axis, hint)
        rings = [[at(where) + frame @ Vector((max(r, 1e-5) * math.cos(a), max(r, 1e-5) * math.sin(a) * squash, h))
                  for a in (2 * math.pi * (k + turn) / seg for k in range(seg))] for r, h in profile]
        return self._rings(rings, color, glow)

    def limb(self, a, b, r0, r1, color, seg=6, glow=None):
        length = (at(b) - at(a)).length
        return self.lathe(a, tuple(y - x for x, y in zip(a, b)), [(r0, 0.0), (r1, length)], color, seg, glow)

    def spike(self, a, b, r, color, seg=4, glow=None):
        return self.limb(a, b, r, 0.0, color, seg, glow)

    def ball(self, where, r, color, detail=1, glow=None, axis=(0, 0, 1), hint=(0, 1, 0)):
        """r: a radius, or three: across, toward `hint`, along `axis`."""
        r = (r, r, r) if isinstance(r, (int, float)) else r
        m = Matrix.Translation(at(where)) @ turned(axis, hint).to_4x4() @ Matrix.Diagonal((*r, 1.0))
        got = bmesh.ops.create_icosphere(self.bm, subdivisions=detail, radius=1.0, matrix=m)
        return self.paint({f for v in got["verts"] for f in v.link_faces}, color, glow)

    def box(self, where, size, color, bevel=0.18, axis=(0, 0, 1), hint=(0, 1, 0), glow=None, taper=1.0):
        """size: across, toward `hint`, along `axis`. bevel: a share of the thinnest side."""
        m = Matrix.Translation(at(where)) @ turned(axis, hint).to_4x4()
        before = set(self.bm.faces)
        got = bmesh.ops.create_cube(self.bm, size=1.0, matrix=Matrix.Diagonal((*size, 1.0)))
        verts = got["verts"]
        for v in verts:
            if v.co.z > 0:
                v.co.x *= taper
                v.co.y *= taper
        edge = set()
        if bevel:
            made = bmesh.ops.bevel(self.bm, geom=list({e for v in verts for e in v.link_edges}), offset=min(size) * bevel,
                                   segments=1, profile=0.5, affect="EDGES", clamp_overlap=True)
            edge = {f for f in made["faces"] if f.is_valid}
        faces = set(self.bm.faces) - before  # the bevel makes the sides anew too
        for v in {v for f in faces for v in f.verts}:
            v.co = m @ v.co
        self.paint(faces - edge, color, glow)
        self.paint(edge, light(color, 0.12) if glow is None else color, glow)
        return list(faces)

    def tube(self, points, r, color, seg=5, closed=False, glow=None, flat=1.0, hint=None):
        """Along points; r: one radius or one for each point; flat: how thick it is toward `hint`."""
        pts = [at(p) for p in points]
        n = len(pts)
        radii = r if isinstance(r, list) else [r] * n
        rings = []
        side = None
        for i, p in enumerate(pts):
            ahead = pts[(i + 1) % n] - pts[i - 1] if closed or 0 < i < n - 1 else (pts[1] - pts[0] if i == 0 else pts[-1] - pts[-2])
            ahead.normalize()
            if hint:
                side = at(hint)
            elif side is None:
                side = ahead.orthogonal()
            side = (side - ahead * side.dot(ahead)).normalized()
            other = ahead.cross(side)
            rings.append([p + (other * math.cos(a) + side * math.sin(a) * flat) * max(radii[i], 1e-5)
                          for a in (2 * math.pi * (k + 0.5) / seg for k in range(seg))])
        return self._rings(rings, color, glow, closed=closed)

    def ring(self, where, axis, big, r, color, n=10, seg=5, glow=None, hint=(0, 1, 0), squash=1.0, flat=1.0):
        frame = turned(axis, hint)
        pts = [at(where) + frame @ Vector((big * math.cos(a), big * math.sin(a) * squash, 0))
               for a in (2 * math.pi * k / n for k in range(n))]
        return self.tube([(p.x, -p.y, p.z) for p in pts], r, color, seg, True, glow, flat, axis)

    def plate(self, outline, out0, out1, color, bevel=0.0, where=(0, 0, 0), axis=(0, 0, 1), hint=(0, 1, 0), glow=None, bow=0.0):
        """A flat shape [(across, along), ...] from out0 to out1; bow: how far its sides bend back at 1 metre across."""
        frame = turned(axis, hint)
        area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(outline, outline[1:] + outline[:1]))
        outline = outline if area > 0 else list(reversed(outline))
        new = []
        for d in (out0, out1):
            new.append([self.bm.verts.new(at(where) + frame @ Vector((x, d - bow * x * x, z))) for x, z in outline])
        faces = [self.bm.faces.new(new[1]), self.bm.faces.new(list(reversed(new[0])))]
        front = faces[0]
        n = len(outline)
        for k in range(n):
            faces.append(self.bm.faces.new([new[0][k], new[0][(k + 1) % n], new[1][(k + 1) % n], new[1][k]]))
        self.paint(faces, color, glow)
        if bevel:
            made = bmesh.ops.bevel(self.bm, geom=list(front.edges), offset=bevel, segments=1, profile=0.5, affect="EDGES", clamp_overlap=True)
            self.paint([f for f in made["faces"] if f.is_valid], light(color, 0.14) if glow is None else color, glow)
        return faces

    def sheet(self, fn, nu, nv, thick, color, glow=None):
        """fn(u, v), 0 to 1 -> (x, out, up); color may be a function of (u, v). Seen from both sides."""
        grid = [[at(fn(i / nu, j / nv)) for i in range(nu + 1)] for j in range(nv + 1)]
        normals = [[None] * (nu + 1) for _ in range(nv + 1)]
        for j in range(nv + 1):
            for i in range(nu + 1):
                across = grid[j][min(i + 1, nu)] - grid[j][max(i - 1, 0)]
                along = grid[min(j + 1, nv)][i] - grid[max(j - 1, 0)][i]
                n = across.cross(along)
                normals[j][i] = n.normalized() if n.length > 1e-9 else Vector((0, -1, 0))
        front = [[self.bm.verts.new(p + n * thick * 0.5) for p, n in zip(a, b)] for a, b in zip(grid, normals)]
        back = [[self.bm.verts.new(p - n * thick * 0.5) for p, n in zip(a, b)] for a, b in zip(grid, normals)]
        tone = color if callable(color) else (lambda u, v: color)
        faces = []

        def quad(vs, u, v):
            f = self.bm.faces.new(vs)
            self.paint([f], tone(u, v), glow)
            faces.append(f)

        for j in range(nv):
            for i in range(nu):
                u, v = (i + 0.5) / nu, (j + 0.5) / nv
                quad([front[j][i], front[j][i + 1], front[j + 1][i + 1], front[j + 1][i]], u, v)
                quad([back[j][i], back[j + 1][i], back[j + 1][i + 1], back[j][i + 1]], u, v)
        for j in range(nv):
            quad([front[j][0], front[j + 1][0], back[j + 1][0], back[j][0]], 0.0, j / nv)
            quad([front[j][nu], back[j][nu], back[j + 1][nu], front[j + 1][nu]], 1.0, j / nv)
        for i in range(nu):
            quad([front[0][i], back[0][i], back[0][i + 1], front[0][i + 1]], i / nu, 0.0)
            quad([front[nv][i], front[nv][i + 1], back[nv][i + 1], back[nv][i]], i / nu, 1.0)
        return faces

    def chain(self, points, link, color, r=0.0035, wide=0.6):
        """Links along a line of points, every other one turned a quarter."""
        pts = [Vector(p) for p in points]
        total = sum((b - a).length for a, b in zip(pts, pts[1:]))
        n = max(1, round(total / link))

        def along(s):
            for a, b in zip(pts, pts[1:]):
                d = (b - a).length
                if s <= d or b is pts[-1]:
                    return a.lerp(b, min(s / d, 1.0) if d else 0.0), (b - a).normalized()
                s -= d

        for i in range(n):
            p, d = along((i + 0.5) * total / n)
            f = turned(tuple(d), (0, 1, 0) if i % 2 else (1, 0.2, 0))
            long, half = link * 0.68, link * wide * 0.5
            ring = [(half, -long * 0.45), (half, long * 0.45), (0, long * 0.8), (-half, long * 0.45), (-half, -long * 0.45), (0, -long * 0.8)]
            spots = [at(p) + f @ Vector((x, 0, z)) for x, z in ring]
            self.tube([(q.x, -q.y, q.z) for q in spots], r, color, 4, True)

    def grime(self, color, scale=18.0, over=0.1, strength=0.8, seed=0.0):
        """Patches of rust, moss or dirt over what is matte."""
        for f in self.bm.faces:
            if f.material_index == 0:
                k = noise.noise(f.calc_center_median() * scale + Vector((seed, seed, seed)))
                if k > over:
                    f[self.tint] = Vector(mix(tuple(f[self.tint]), color, min((k - over) * 3.0, 1.0) * strength * 0.6))

    def finish(self):
        """The mesh object: flat facets, corners darkened where the item shades itself."""
        self.bm.normal_update()
        bmesh.ops.recalc_face_normals(self.bm, faces=list(self.bm.faces))
        dial = self.bm.faces.layers.int.new("dial")  # a flat round: shaded by its corners it would show its triangles
        for f in self.bm.faces:
            f[dial] = len(f.verts) >= 8
        bmesh.ops.triangulate(self.bm, faces=[f for f in self.bm.faces if len(f.verts) > 4])
        self.bm.normal_update()
        tree = BVHTree.FromBMesh(self.bm)
        rays = [Vector(d).normalized() for d in ((0, 0, 1), (1, 0, .8), (-1, 0, .8), (0, 1, .8), (0, -1, .8), (.8, .8, .5), (-.8, .8, .5), (.8, -.8, .5), (-.8, -.8, .5))]
        colors = []
        for f in self.bm.faces:
            n = f.normal
            x = n.orthogonal().normalized()
            basis = Matrix((x, n.cross(x), n)).transposed()
            for v in f.verts:
                k = 1.0
                if f.material_index == 0 and not f[dial]:
                    p = v.co.lerp(f.calc_center_median(), 0.12) + n * 0.0008
                    hits = sum(1 for d in rays if tree.ray_cast(p, basis @ d, 0.05)[0])
                    k = 1.0 - 0.6 * hits / len(rays)
                c = f[self.tint] * k
                colors += [min(c.x, 1.0), min(c.y, 1.0), min(c.z, 1.0), 1.0]
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        tris = sum(len(p.vertices) - 2 for p in mesh.polygons)
        self.bm.free()
        layer = mesh.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
        layer.data.foreach_set("color", colors)
        mesh.color_attributes.active_color = layer
        mesh.polygons.foreach_set("use_smooth", [False] * len(mesh.polygons))
        mesh.materials.append(material("worn", (1, 1, 1), None))
        for color, strength in self.glows:
            mesh.materials.append(material("glow_%s_%d" % (color[1:], round(strength * 100)), rgb(color), strength))
        obj = bpy.data.objects.new(self.name, mesh)
        obj.location = self.pivot
        bpy.context.scene.collection.objects.link(obj)
        return tris


def material(name, color, strength):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*(tuple(c * 0.25 for c in color) if strength else color), 1.0)
        b.inputs["Roughness"].default_value = 1.0
        if strength:
            b.inputs["Emission Color"].default_value = (*color, 1.0)
            b.inputs["Emission Strength"].default_value = strength
    return m


# --- Pieces several items share ----------------------------------------------

def strap(name, color=LEATHER):
    """What a hanging thing hangs from: a tab over the belt and a ring. The hanging part starts at the ring."""
    p = Part(name)
    p.box((0, 0.008, 0.0), (0.026, 0.014, 0.05), color)
    p.ball((0, 0.016, 0.012), 0.005, BRASS)
    p.ring((0, 0.022, -0.026), (1, 0, 0), 0.011, 0.0028, IRON, 8, 4)
    return Part(name + "_hang", (0, 0.024, -0.034))


def skull(p, c, s, color=BONE, out=(0, 1, 0), up=(0, 0, 1), jaw=0.35, eyes=None):
    """A human skull about 2.2 s tall, looking along `out`."""
    f = turned(up, out)

    def q(x, o, u):
        v = f @ Vector((x * s, o * s, u * s))
        return (c[0] + v.x, c[1] - v.y, c[2] + v.z)

    def d(x, o, u):
        v = f @ Vector((x, o, u))
        return (v.x, -v.y, v.z)

    p.ball(q(0, -0.12, 0.35), (0.72 * s, 0.86 * s, 0.7 * s), color, 2, axis=up, hint=out)
    p.box(q(0, 0.42, -0.12), (0.86 * s, 0.6 * s, 0.62 * s), color, 0.2, up, out)
    for x in (-1, 1):
        p.ball(q(x * 0.3, 0.68, 0.12), (0.22 * s, 0.13 * s, 0.24 * s), eyes[0] if eyes else BLACK, 1, eyes, up, out)
        p.box(q(x * 0.46, 0.45, -0.1), (0.16 * s, 0.5 * s, 0.14 * s), color, 0.2, up, out)
    p.spike(q(0, 0.68, -0.18), q(0, 0.76, 0.05), 0.09 * s, BLACK, 3)
    p.box(q(0, 0.7, -0.42), (0.52 * s, 0.1 * s, 0.13 * s), light(color, 0.2), 0.1, up, out)
    drop = -0.52 - jaw * 0.5
    p.box(q(0, 0.36, drop - 0.12), (0.66 * s, 0.66 * s, 0.2 * s), color, 0.25, d(0, -jaw * 0.5, 1), d(0, 1, jaw * 0.5))
    p.box(q(0, 0.6, drop + 0.02), (0.46 * s, 0.1 * s, 0.12 * s), light(color, 0.2), 0.1, up, out)


def band(p, r, h, t, color, n=16, glow=None, up=0.0):
    """A flat ring round the limb: its inside at r, h tall, t thick."""
    prof = [(r, -h / 2), (r + t * 0.75, -h / 2), (r + t, -h / 4), (r + t, h / 4), (r + t * 0.75, h / 2), (r, h / 2)]
    rings = []
    for k in range(n):
        a = 2 * math.pi * k / n
        rings.append([at((math.sin(a) * q, math.cos(a) * q, z + up)) for q, z in prof])
    return p._rings(rings, color, glow, closed=True)


def round_the(r, a, up=0.0):
    """A place on a limb: a degrees from the front."""
    a = math.radians(a)
    return (math.sin(a) * r, math.cos(a) * r, up)


def gem(p, where, r, color, strength, out=(0, 1, 0), rim=GOLD):
    p.lathe(where, out, [(r * 1.35, 0.0), (r * 1.35, r * 0.5), (r * 1.05, r * 0.8)], rim, 8)
    p.lathe(where, out, [(r, r * 0.6), (r, r * 0.85), (r * 0.55, r * 1.3)], color, 8, (color, strength))


def flame(name, where, h, color, strength, core):
    p = Part(name, where)
    p.lathe((0, 0, 0), (0, 0, 1), [(0.0, -h * 0.08), (h * 0.24, h * 0.16), (h * 0.19, h * 0.42), (0.0, h)], color, 6, (color, strength))
    p.lathe((0, 0.0, 0), (0, 0, 1), [(0.0, 0.0), (h * 0.27, h * 0.12), (h * 0.12, h * 0.3), (0.0, h * 0.42)], core, 5, (core, strength * 1.4))


def cord(p, y0, half, drop, color, r=0.004, chain=False):
    """A necklace's two ends, from the collarbones to the middle of the chest."""
    for s in (-1, 1):
        pts = [(s * half, -0.012, y0), (s * half * 0.62, 0.006, y0 - drop * 0.45), (0, 0.008, y0 - drop)]
        if chain:
            p.chain(pts, 0.017, color, 0.0028)
        else:
            p.tube(pts, r, color, 4)


def heart(p, s, color, tops, glow=None):
    """An anatomical heart, s tall, its stumps cut."""
    p.ball((0, 0.33 * s, -0.05 * s), (0.36 * s, 0.32 * s, 0.46 * s), color, 2, glow, (0.25, 0, 1))
    p.ball((-0.16 * s, 0.34 * s, 0.2 * s), (0.22 * s, 0.24 * s, 0.22 * s), color, 1, glow)
    for x, u, tx, tu, r in ((0.02, 0.3, 0.1, 0.62, 0.12), (0.2, 0.22, 0.36, 0.5, 0.09), (-0.2, 0.28, -0.3, 0.55, 0.09)):
        a, b = (x * s, 0.3 * s, u * s), (tx * s, 0.32 * s, tu * s)
        p.limb(a, b, r * s, r * 0.95 * s, tops, 7)
        p.limb(b, tuple(q + (q - o) * 0.02 for q, o in zip(b, a)), r * 0.68 * s, r * 0.68 * s, BLACK, 7)


def zigzag(p, a, b, wide, r, color, strength, n=5):
    pts = []
    for i in range(n + 1):
        t = i / n
        off = (wide if i % 2 else -wide) if 0 < i < n else 0.0
        pts.append(tuple(x + (y - x) * t + o for x, y, o in zip(a, b, (off, 0, off * 0.4))))
    p.tube(pts, [r] * n + [r * 0.3], color, 3, glow=(color, strength))


# --- On the head ---------------------------------------------------------------

def beggars_crown():
    p = Part("beggars_crown")
    n = 9
    for k in range(n):
        a0, a1 = 360 / n * (k - 0.47), 360 / n * (k + 0.47)
        tall = 0.105 if k % 3 == 0 else (0.078 if k % 3 == 1 else 0.06)
        r = CROWN * 1.02
        lean = 1.1 + random.uniform(-0.03, 0.05)
        shape = [(a0, 0.0), (a1, 0.0), (a1, 0.036), ((a0 + a1) / 2 + random.uniform(-3, 3), tall), (a0, 0.03)]
        inner, outer = [], []
        for a, z in shape:
            q = r * (1 + (lean - 1) * z / 0.1)
            inner.append(p.bm.verts.new(at(round_the(q, a, z))))
            outer.append(p.bm.verts.new(at(round_the(q + 0.007, a, z))))
        faces = [p.bm.faces.new(outer), p.bm.faces.new(list(reversed(inner)))]
        for i in range(5):
            j = (i + 1) % 5
            faces.append(p.bm.faces.new([inner[i], inner[j], outer[j], outer[i]]))
        p.paint(faces, STEEL, vary=0.12)
        for z in (0.01, 0.024):  # sewn together with wire
            p.limb(round_the(r + 0.008, a1 - 3, z), round_the(r + 0.008, a1 + 5, z + 0.006), 0.002, 0.002, OLD_BONE, 4)
    p.grime(RUST, 26, 0.02, 0.9)
    p.lathe(round_the(CROWN + 0.008, 0, 0.03), (0, 1, 0.1), [(0.024, 0), (0.024, 0.005), (0.019, 0.008)], GOLD, 9)


def clear_head():
    p = Part("clear_head")
    band(p, CROWN * 1.0, 0.024, 0.008, IRON, 20)
    band(p, CROWN * 1.02, 0.008, 0.009, STEEL, 20)
    p.plate([(-0.03, 0.012), (0.03, 0.012), (0.02, -0.03), (0, -0.045), (-0.02, -0.03)], 0.0, 0.012, STEEL, 0.003, round_the(CROWN, 0, 0.008))
    p.lathe(round_the(CROWN + 0.011, 0, -0.004), (0, 1, 0), [(0.011, 0), (0.011, 0.004), (0.005, 0.009)], TEAL, 6, (TEAL, 1.6))
    for s in (-1, 1):
        q = round_the(CROWN * 1.0, s * 78, 0)
        p.box((q[0], q[1], -0.04), (0.008, 0.026, 0.075), IRON, 0.2, hint=(0, 1, 0), taper=0.8)


def face_shell(p, w, h, color, top=1.0, bottom=0.0, deep=0.06, nose=0.02, thick=0.008):
    """A mask's face from its chin (v = 0) to its brow, w wide and h tall."""
    def shape(u, v):
        v = bottom + (top - bottom) * v
        half = w * 0.5 * (0.42 + 0.58 * math.sin(min(v * 1.25 + 0.18, 1.35) * math.pi / 2)) * (1.0 - max(v - 0.75, 0) * 0.9)
        x = (u - 0.5) * 2
        out = deep * (1 - x * x) ** 0.8 if abs(x) < 1 else 0.0
        if abs(x) < 0.3 and 0.35 < v < 0.66:
            out += nose * (1 - abs(x) / 0.3) * (1.4 - (v - 0.35) * 3)
        return (x * half, out - 0.01, (v - 0.5) * h)
    p.sheet(shape, 10, 10 if top - bottom > 0.8 else 6, thick, color)

    def spot(x, v, off=0.004):
        q = shape(x * 0.5 + 0.5, (v - bottom) / (top - bottom))
        return (q[0], q[1] + off, q[2])
    return spot


def straps(p, w, color=BLACK):
    for s in (-1, 1):
        p.box((s * w * 0.5, -0.018, 0.012), (0.006, 0.05, 0.02), color, 0.2)


def death_mask():
    p = Part("death_mask")
    spot = face_shell(p, 0.165, 0.215, BONE)
    for s in (-1, 1):  # shut eyes
        p.tube([spot(s * x, v) for x, v in ((0.2, 0.61), (0.36, 0.585), (0.54, 0.595), (0.66, 0.62))], 0.0028, BLACK, 4)
        p.tube([spot(s * x, v) for x, v in ((0.18, 0.7), (0.42, 0.735), (0.66, 0.7))], 0.0032, OLD_BONE, 4)
    p.tube([spot(x, v, 0.005) for x, v in ((-0.24, 0.25), (0, 0.262), (0.24, 0.25))], 0.0045, "#9a7f70", 4)
    p.tube([spot(x, v) for x, v in ((0.12, 0.98), (0.2, 0.86), (0.08, 0.78), (0.24, 0.66), (0.16, 0.52), (0.4, 0.38))], 0.0022, BLACK, 3)
    straps(p, 0.16)


def borrowed_face():
    p = Part("borrowed_face")
    hot, cold = "#4a2f2a", "#8fb6cf"
    spot = face_shell(p, 0.17, 0.22, lambda u, v: hot if u < 0.5 else cold)
    for s in (-1, 1):
        p.ball(spot(s * 0.42, 0.62, 0.0), (0.021, 0.01, 0.013), BLACK, 1, axis=(-s * 0.35, 0, 1))
    p.tube([spot(x, v, 0.002) for x, v in ((-0.4, 0.17), (-0.2, 0.27), (0, 0.29), (0.2, 0.27), (0.4, 0.17))], [0.004, 0.009, 0.011, 0.009, 0.004], BLACK, 5)
    p.tube([spot(x, v) for x, v in ((-0.3, 0.98), (-0.42, 0.84), (-0.26, 0.74), (-0.5, 0.52), (-0.36, 0.4), (-0.55, 0.3))], 0.003, EMBER, 3, glow=(EMBER, 1.5))
    p.tube([spot(x, v) for x, v in ((-0.42, 0.84), (-0.68, 0.76))], 0.0025, EMBER, 3, glow=(EMBER, 1.5))
    for v in (0.9, 0.78, 0.36, 0.12):
        p.tube([spot(-0.13, v, 0.003), spot(0, v, 0.009), spot(0.13, v, 0.003)], 0.003, PALE, 4)
    for x, v in ((0.5, 0.94), (0.72, 0.8), (0.62, 0.42)):
        p.spike(spot(x, v, -0.003), tuple(a + b for a, b in zip(spot(x, v), (0.012, 0.022, 0.012))), 0.01, "#bfe0f2", 4)
    straps(p, 0.165)


def vow_ecstasy():
    p = Part("vow_ecstasy")
    spot = face_shell(p, 0.165, 0.215, GOLD)
    for s in (-1, 1):
        p.tube([spot(s * x, v, 0.002) for x, v in ((0.2, 0.58), (0.4, 0.64), (0.62, 0.6))], [0.004, 0.009, 0.004], ROSE, 5, glow=(ROSE, 1.3))
        p.tube([spot(s * x, v) for x, v in ((0.16, 0.7), (0.42, 0.79), (0.7, 0.72))], 0.0045, BRONZE, 4)
    p.tube([spot(x, v, 0.002) for x, v in ((-0.56, 0.36), (-0.34, 0.24), (0, 0.18), (0.34, 0.24), (0.56, 0.36))], [0.003, 0.01, 0.014, 0.01, 0.003], ROSE, 5, glow=(ROSE, 1.3))
    p.grime(BRONZE, 20, 0.1, 0.6)
    straps(p, 0.16, "#5c3540")


def vow_silence():
    p = Part("vow_silence")
    spot = face_shell(p, 0.17, 0.215, BRASS, top=0.6, deep=0.066)
    p.tube([spot(x, 0.24, 0.002) for x in (-0.5, -0.25, 0, 0.25, 0.5)], 0.0028, BLACK, 4)
    for x in (-0.4, -0.2, 0, 0.2, 0.4):
        p.tube([spot(x - 0.05, 0.19, 0.005), spot(x + 0.05, 0.29, 0.005)], 0.0032, ROPE, 4)
        p.tube([spot(x + 0.05, 0.19, 0.004), spot(x - 0.05, 0.29, 0.004)], 0.0032, ROPE, 4)
    p.grime(BRONZE, 20, 0.05, 0.7)
    straps(p, 0.165, LEATHER)


def last_breath():
    p = Part("last_breath")
    spot = face_shell(p, 0.17, 0.21, IRON, deep=0.07, nose=0.0)
    for s in (-1, 1):
        q = spot(s * 0.42, 0.64, -0.004)
        p.lathe(q, (s * 0.35, 1, 0.05), [(0.032, 0), (0.032, 0.012), (0.026, 0.015)], STEEL, 9)
        p.lathe(q, (s * 0.35, 1, 0.05), [(0.024, 0.01), (0.02, 0.018)], "#2c1f44", 9, (VIOLET, 0.35))
        c = (s * 0.062, 0.035, -0.066)
        p.lathe(c, (s * 0.85, 0.5, -0.25), [(0.022, -0.02), (0.031, 0.0), (0.031, 0.03), (0.026, 0.036)], STEEL, 9)
        p.lathe(c, (s * 0.85, 0.5, -0.25), [(0.021, 0.03), (0.018, 0.04)], VIOLET, 9, (VIOLET, 0.8))
    p.lathe((0, 0.056, -0.062), (0, 1, -0.25), [(0.03, 0), (0.028, 0.026), (0.022, 0.032)], STEEL, 9)
    for k in range(6):
        a = math.radians(60 * k)
        p.ball((math.cos(a) * 0.013, 0.09, -0.071 + math.sin(a) * 0.013), 0.004, BLACK)
    p.grime(RUST, 24, 0.16, 0.6)
    straps(p, 0.165, LEATHER)


def mourning_veil():
    p = Part("mourning_veil")
    p.tube([(x * 0.075, 0.006 - abs(x) * 0.014, 0.012 + 0.018 * (1 - x * x)) for x in (-1, -0.6, -0.2, 0.2, 0.6, 1)], 0.0085, STEEL, 5)
    for i in range(9):
        x = -0.066 + i * 0.0165
        p.limb((x, 0.004, 0.018), (x, -0.012, -0.045), 0.0036, 0.0015, STEEL, 4)
    for x, h in ((-0.05, 0.02), (-0.025, 0.03), (0, 0.04), (0.025, 0.03), (0.05, 0.02)):
        p.spike((x, 0.004, 0.026), (x, 0.004, 0.028 + h), 0.008, PALE, 5)
        p.ball((x, 0.01, 0.024), 0.0055, PALE)
    f = Part("mourning_veil_flap", (0, 0.008, 0.012))

    def cloth(u, v):
        x = (u - 0.5) * 2
        fold = 0.011 * math.sin(u * math.pi * 7) * (0.3 + v)
        hem = 0.03 * math.sin(u * 23.0) * v
        return (x * (0.075 + 0.075 * v), 0.012 + fold + 0.035 * v - 0.05 * x * x, -v * (0.36 + hem))
    f.sheet(cloth, 14, 7, 0.003, lambda u, v: mix(VEIL, "#2b2940", v * 0.8))


def grave_bloom():
    p = Part("grave_bloom")
    for k in range(6):
        a = math.radians(60 * k + 15)
        r = 0.085 if k % 2 else 0.078
        side = (math.cos(a), math.sin(a))

        def petal(u, v, side=side, r=r):
            w = 0.021 * math.sin(math.pi * min(v * 0.9 + 0.1, 1.0)) * (u - 0.5) * 2
            d = r * (0.1 + 0.9 * v)
            out = 0.012 + 0.036 * math.sin(v * 2.4) - abs(u - 0.5) * 0.008
            return (side[0] * d - side[1] * w, out, side[1] * d + side[0] * w)
        p.sheet(petal, 2, 5, 0.003, lambda u, v: mix("#5d4a55", "#d9d3c8", min(v * 2.0 + 0.2, 1.0)))
    for k in range(5):
        a = math.radians(72 * k)
        tip = (math.cos(a) * 0.018, 0.062, math.sin(a) * 0.018)
        p.limb((0, 0.012, 0), tip, 0.0022, 0.0018, EMBER, 4, (EMBER, 1.0))
        p.ball(tip, 0.0055, EMBER, 1, (EMBER, 1.4))
    for a, r in ((200, 0.12), (320, 0.105)):
        a = math.radians(a)

        def leaf(u, v, a=a, r=r):
            w = 0.02 * math.sin(math.pi * v) * (u - 0.5) * 2
            return (math.cos(a) * r * v - math.sin(a) * w, 0.004 + 0.012 * math.sin(v * 3), math.sin(a) * r * v + math.cos(a) * w)
        p.sheet(leaf, 2, 4, 0.003, "#2f3633")


def targeting_module():
    p = Part("targeting_module")  # looks along +x: ahead, on the right temple
    p.box((0.0, 0.026, 0.0), (0.085, 0.036, 0.042), IRON)
    p.box((-0.01, 0.03, 0.026), (0.05, 0.022, 0.014), STEEL)
    p.lathe((0.036, 0.026, 0.0), (1, 0, 0), [(0.021, 0), (0.024, 0.014), (0.024, 0.022), (0.018, 0.024)], STEEL, 8)
    p.lathe((0.036, 0.026, 0.0), (1, 0, 0), [(0.016, 0.012), (0.01, 0.027)], RED, 8, (RED, 1.5))
    p.box((-0.022, 0.047, 0.0), (0.016, 0.004, 0.012), RED, 0.0, glow=(RED, 1.0))
    p.limb((-0.03, 0.04, 0.02), (-0.045, 0.05, 0.075), 0.002, 0.0014, STEEL, 4)


# --- Neck and chest ------------------------------------------------------------

def glass_charm():
    p = Part("glass_charm")
    cord(p, 0.07, 0.075, 0.1, STEEL, chain=True)
    h = Part("glass_charm_hang", (0, 0.012, -0.03))
    h.ring((0, 0, -0.008), (1, 0, 0), 0.008, 0.0024, BRASS, 7, 4)
    h.lathe((0, 0, -0.056), (0, 1, 0), [(0.04, -0.005), (0.043, 0), (0.036, 0.007)], BRASS, 8, hint=(0, 0, 1), squash=1.2)
    h.lathe((0, 0, -0.056), (0, 1, 0), [(0.034, 0.0), (0.031, 0.007), (0.017, 0.013)], ICE, 8, (ICE, 0.75), (0, 0, 1), 1.2)
    h.tube([(-0.012, 0.0145, -0.026), (0.004, 0.0165, -0.046), (-0.004, 0.0165, -0.06), (0.014, 0.0135, -0.084)], 0.0014, BLACK, 3)


def bounty_fuse():
    p = Part("bounty_fuse")
    cord(p, 0.07, 0.075, 0.1, ROPE, 0.0045)
    h = Part("bounty_fuse_hang", (0, 0.012, -0.03))
    h.lathe((0, 0, -0.03), (0, 0, 1), [(0.017, 0), (0.019, 0.008), (0.019, 0.02), (0.014, 0.026)], IRON, 7)
    h.tube([(0, 0, -0.028), (0.002, 0, -0.06), (-0.008, 0, -0.092), (-0.03, 0.002, -0.122)], [0.0165, 0.014, 0.009, 0.0], [BONE, BONE, OLD_BONE], 7)
    h.tube([(0.004, 0.006, -0.004), (0.026, 0.01, -0.012), (0.034, 0.012, -0.036), (0.024, 0.014, -0.058)], 0.0035, ROPE, 4)
    flame("bounty_fuse_flame", (0.024, 0.014, -0.058), 0.026, EMBER, 1.6, BOLT)


def winter_heart():
    p = Part("winter_heart")
    heart(p, 0.135, "#79b9e8", "#a9cfe4", ("#5fb4f0", 0.75))
    for s in (-1, 1):
        for u in (0.05, 0.012, -0.026):
            p.tube([(s * 0.066, -0.004, u - 0.004), (s * 0.068, 0.05, u + 0.002), (s * 0.04, 0.09, u), (s * 0.012, 0.096, u - 0.006)], [0.0065, 0.0065, 0.0055, 0.002], BONE, 5)
    for x, o, u in ((0.03, 0.06, 0.09), (-0.045, 0.05, 0.08), (0.055, 0.05, -0.05), (-0.03, 0.06, -0.075)):
        p.spike((x * 0.6, o * 0.8, u * 0.6), (x * 1.5, o * 1.2, u * 1.35), 0.013, "#c8e6f7", 5)


def storm_heart():
    p = Part("storm_heart")
    heart(p, 0.135, "#565867", "#6b6d7d")
    p.box((0, 0.082, -0.006), (0.12, 0.01, 0.022), STEEL, 0.2, axis=(-0.35, 0, 1))
    for x in (-0.045, 0.045):
        p.ball((x, 0.09, -0.006 + x * 0.36), 0.006, PALE)
    zigzag(p, (-0.02, 0.085, 0.06), (0.03, 0.082, -0.055), 0.01, 0.0035, VIOLET, 1.8)
    zigzag(p, (0.03, 0.078, 0.04), (0.07, 0.05, -0.02), 0.008, 0.003, VIOLET, 1.8, 4)
    zigzag(p, (-0.04, 0.07, 0.03), (-0.075, 0.045, -0.03), 0.008, 0.003, VIOLET, 1.8, 4)


def stopped_heart():
    p = Part("stopped_heart")
    shape = [(0, -0.085), (0.042, -0.05), (0.075, -0.002), (0.076, 0.035), (0.052, 0.062), (0.022, 0.06), (0, 0.038),
             (-0.022, 0.06), (-0.052, 0.062), (-0.076, 0.035), (-0.075, -0.002), (-0.042, -0.05)]
    p.plate(shape, 0.0, 0.044, STONE, 0.014)
    p.lathe((0, 0.04, 0.0), (0, 1, 0), [(0.037, 0), (0.037, 0.01), (0.031, 0.013)], IRON, 12)
    p.lathe((0, 0.04, 0.0), (0, 1, 0), [(0.03, 0.008), (0.029, 0.0145)], PAPER, 12)
    for a in range(0, 360, 30):
        a = math.radians(a)
        p.box((math.sin(a) * 0.025, 0.055, math.cos(a) * 0.025), (0.0025, 0.002, 0.006), BLACK, 0.0, axis=(math.sin(a), 0, math.cos(a)))
    p.limb((0, 0.0565, 0), (0.0, 0.0565, 0.023), 0.002, 0.001, BLACK, 4)
    p.limb((0, 0.0565, 0), (0.013, 0.0565, 0.009), 0.0024, 0.001, BLACK, 4)
    p.tube([(0.03, 0.045, 0.052), (0.042, 0.046, 0.04), (0.038, 0.047, 0.03), (0.055, 0.044, 0.016), (0.052, 0.045, 0.004)], 0.0028, VIOLET, 3, glow=(VIOLET, 1.5))
    p.tube([(-0.03, 0.046, -0.032), (-0.022, 0.046, -0.046), (-0.03, 0.045, -0.058)], 0.0026, VIOLET, 3, glow=(VIOLET, 1.5))


def executioner_eye():
    p = Part("executioner_eye")
    p.ball((0, 0.025, 0), 0.052, "#b9ab98", 2)
    p.lathe((0, 0.03, 0), (0, 1, 0), [(0.034, 0.037), (0.028, 0.044), (0.0, 0.05)], "#a01c1c", 10, ("#c01818", 0.9))
    p.lathe((0, 0.03, 0), (0, 1, 0), [(0.02, 0.045), (0.0, 0.052)], BLACK, 6, hint=(1, 0, 0), squash=0.24)
    for k in range(8):
        a = math.radians(45 * k + 10)
        c = (math.cos(a) * 0.058, 0.026, math.sin(a) * 0.058)
        p.box(c, (0.03, 0.05, 0.044), IRON, 0.25, axis=(-math.sin(a), 0, math.cos(a)), hint=(math.cos(a) * 0.5, 1, math.sin(a) * 0.5))


# --- On the shoulders ------------------------------------------------------------

def shoulder_launcher():
    p = Part("shoulder_launcher")
    p.box((0, -0.01, 0.016), (0.055, 0.1, 0.034), IRON)
    p.lathe((0, -0.24, 0.07), (0, 1, 0), [(0.05, 0), (0.054, 0.02), (0.042, 0.06), (0.042, 0.36), (0.05, 0.38), (0.05, 0.43), (0.043, 0.44)],
            [IRON, IRON, OLIVE, IRON, IRON, STEEL], 9)
    p.lathe((0, 0.17, 0.07), (0, 1, 0), [(0.033, 0), (0.033, 0.045), (0.02, 0.085), (0.0, 0.105)], [OLIVE, BRASS, BRASS], 8)
    p.lathe((0, -0.02, 0.07), (0, 1, 0), [(0.0435, 0), (0.0435, 0.03)], BRASS, 9)
    p.box((0.052, 0.03, 0.1), (0.022, 0.075, 0.026), STEEL)
    p.lathe((0.052, 0.066, 0.1), (0, 1, 0), [(0.009, 0), (0.007, 0.006)], LIME, 6, (LIME, 1.2))
    p.box((0, 0.06, 0.02), (0.018, 0.026, 0.05), WOOD, 0.25)
    p.grime(RUST, 16, 0.2, 0.7)


def salvo_rack():
    p = Part("salvo_rack")
    p.box((0, -0.005, 0.015), (0.07, 0.09, 0.03), IRON)
    p.box((0, -0.01, 0.12), (0.17, 0.15, 0.17), OLIVE, 0.09)
    p.box((0, 0.062, 0.12), (0.148, 0.012, 0.148), BLACK, 0.1)
    for i in range(3):
        for j in range(3):
            c = ((i - 1) * 0.047, 0.05, 0.12 + (j - 1) * 0.047)
            p.lathe(c, (0, 1, 0), [(0.018, 0), (0.018, 0.026), (0.011, 0.045), (0.0, 0.054)], [BRASS, STEEL, STEEL], 7)
    for s in (-1, 1):
        for u in (0.05, 0.19):
            p.box((s * 0.078, -0.01, u), (0.022, 0.158, 0.022), STEEL)
    p.box((0.0866, 0.0, 0.15), (0.003, 0.012, 0.012), EMBER, 0.0, glow=(EMBER, 1.3))
    p.grime(RUST, 13, 0.18, 0.7)


def behemoth_barrel():
    p = Part("behemoth_barrel")
    p.box((0, -0.04, 0.02), (0.08, 0.12, 0.04), IRON)
    p.lathe((0, -0.15, 0.1), (0, 1, 0), [(0.05, 0), (0.066, 0.02), (0.06, 0.13), (0.075, 0.16)], IRON, 9)
    p.box((0, 0.045, 0.135), (0.125, 0.13, 0.07), "#525a68", 0.25, axis=(0, -0.12, 1), hint=(0, 1, 0.1), taper=0.8)
    p.box((0, 0.1, 0.122), (0.082, 0.09, 0.05), "#525a68", 0.25, axis=(0, 0, 1), taper=0.8)
    p.box((0, 0.065, 0.045), (0.095, 0.15, 0.032), "#474e5b", 0.25, axis=(0, 0.3, 1), hint=(0, 1, -0.3))
    p.ball((0, 0.035, 0.09), (0.045, 0.07, 0.028), EMBER, 1, (EMBER, 1.1))
    for s in (-1, 1):
        p.ball((s * 0.043, 0.088, 0.158), (0.013, 0.012, 0.008), RED, 1, (RED, 1.7), axis=(s * 0.5, 0, 1))
        p.tube([(s * 0.05, 0.02, 0.165), (s * 0.075, 0.03, 0.2), (s * 0.07, 0.055, 0.235)], [0.017, 0.012, 0.0], BONE, 6)
        for o in (0.075, 0.105, 0.132):
            p.spike((s * 0.033, o, 0.1), (s * 0.034, o + 0.004, 0.072), 0.008, BONE)
            p.spike((s * 0.034, o - 0.012, 0.052 - o * 0.12), (s * 0.034, o - 0.008, 0.083 - o * 0.12), 0.0075, BONE)
        p.box((s * 0.075, -0.05, 0.1), (0.014, 0.05, 0.07), STEEL)
    p.grime(RUST, 17, 0.2, 0.6)


def cold_welcome():
    p = Part("cold_welcome")
    p.lathe((0, 0, 0), (0, 1, 0), [(0.075, -0.02), (0.08, 0.004), (0.06, 0.02)], STONE, 10)
    for ring, n, r, long, o in ((0, 13, 0.056, 0.05, 0.014), (1, 11, 0.042, 0.042, 0.03)):
        for k in range(n):
            a = 2 * math.pi * (k + ring * 0.5) / n
            if ring and math.sin(a) < -0.86:
                continue
            c, s = math.cos(a), math.sin(a)
            p.spike((c * r * 0.7, o, s * r * 0.7), (c * (r + long), o - 0.006, s * (r + long)), 0.018, mix(STONE, "#a9aca6", 0.35 * ring), 4)
    p.ball((0, 0.036, 0.004), (0.047, 0.036, 0.052), "#a2a59f", 2)
    p.box((0, 0.07, -0.012), (0.036, 0.034, 0.038), "#aeb0a8", 0.3, taper=0.7)
    p.box((0, 0.089, 0.0), (0.02, 0.008, 0.011), IRON, 0.3)
    for s in (-1, 1):
        p.ball((s * 0.02, 0.066, 0.02), (0.009, 0.006, 0.0055), ICE, 1, (ICE, 1.2), axis=(-s * 0.4, 0, 1))
        p.box((s * 0.021, 0.066, 0.031), (0.024, 0.012, 0.008), "#8d918c", 0.25, axis=(s * 0.4, 0, 1))
        p.ball((s * 0.038, 0.03, 0.05), (0.013, 0.01, 0.014), "#8d918c")
    h = Part("cold_welcome_hang", (0, 0.078, -0.03))
    h.ring((0, 0.0, -0.036), (0, 1, 0), 0.036, 0.0065, IRON, 12, 5)
    for x, d in ((-0.026, 0.03), (-0.01, 0.045), (0.008, 0.036), (0.025, 0.026)):
        h.spike((x, 0, -0.064), (x, 0, -0.066 - d), 0.007, "#a8d4ec", 5, (ICE, 0.45))


def carrion_sense():
    p = Part("carrion_sense")
    p.box((0, -0.01, 0.008), (0.07, 0.08, 0.018), LEATHER)
    p.ball((0, -0.03, 0.075), (0.055, 0.066, 0.055), BONE, 2)
    p.tube([(0, 0.02, 0.07), (0, 0.075, 0.062), (0, 0.125, 0.042), (0, 0.155, 0.012)], [0.036, 0.026, 0.015, 0.0], [BONE, "#4a443c", "#2f2b28"], 7)
    p.tube([(0, 0.015, 0.045), (0, 0.07, 0.034), (0, 0.115, 0.016)], [0.022, 0.015, 0.0], ["#4a443c", "#2f2b28"], 6)
    for s in (-1, 1):
        p.ball((s * 0.041, 0.008, 0.082), (0.012, 0.02, 0.02), BLACK)
        p.ball((s * 0.046, 0.011, 0.083), (0.0085, 0.009, 0.009), RED, 1, (RED, 1.8))
    p.tube([(0.012, -0.05, 0.128), (0.02, -0.02, 0.127), (0.008, 0.0, 0.122), (0.018, 0.02, 0.11)], 0.0022, BLACK, 3)


def thorn_plate():
    p = Part("thorn_plate")

    def cap(u, v, off=0.0, tall=1.0):
        a = (u - 0.5) * 2.6
        b = (v - 0.45) * 2.0 * tall
        return (math.sin(a) * 0.088 * math.cos(b * 0.5), math.cos(a) * math.cos(b) * 0.072 - 0.028 + off, math.sin(b) * 0.095)
    p.sheet(cap, 8, 6, 0.009, STEEL)
    p.sheet(lambda u, v: (lambda q: (q[0] * 1.06, q[1] - 0.004, q[2] - 0.055))(cap(u, v * 0.55, 0.004)), 8, 3, 0.009, IRON)
    for x, u, d in ((0.0, 0.018, 0.08), (-0.048, -0.004, 0.06), (0.048, -0.004, 0.06), (0.0, 0.072, 0.05)):
        n = Vector((x * 9, 1.0, u * 7)).normalized()
        a = Vector((x, 0.044 - abs(x) * 0.45 - max(u, 0) * 0.35, u))
        p.lathe(tuple(a - n * 0.012), tuple(n), [(0.019, 0), (0.017, 0.012), (0.0, d + 0.014)], [IRON, PALE], 6)
    p.grime(RUST, 20, 0.14, 0.7)


def wake_candle():
    p = Part("wake_candle")
    p.lathe((0, 0, 0), (0, 0, 1), [(0.035, 0.0), (0.05, 0.006), (0.068, 0.022), (0.062, 0.022), (0.045, 0.012), (0.0, 0.012)], IRON, 9)
    p.lathe((0, 0, 0.01), (0, 0, 1), [(0.044, 0), (0.036, 0.01), (0.033, 0.055), (0.034, 0.1), (0.027, 0.108), (0.018, 0.101), (0.0, 0.099)], WAX, 9)
    for a, d in ((20, 0.07), (75, 0.05), (140, 0.085), (200, 0.045), (260, 0.075), (320, 0.055)):
        q = round_the(0.033, a)
        p.tube([(q[0], q[1], 0.113), (q[0] * 1.12, q[1] * 1.12, 0.1), (q[0] * 1.12, q[1] * 1.12, 0.115 - d)], [0.006, 0.008, 0.0085], light(WAX, 0.15), 5)
    p.limb((0, 0, 0.105), (0.002, 0, 0.127), 0.0025, 0.002, BLACK, 4)
    flame("wake_candle_flame", (0.002, 0, 0.127), 0.07, TEAL, 1.5, "#c8fff0")


def rust_mite():
    p = Part("rust_mite")  # sits on the body, its head up
    p.ball((0, 0.03, -0.012), (0.044, 0.034, 0.055), "#6a4030", 2)
    p.box((0, 0.058, -0.014), (0.005, 0.012, 0.09), IRON, 0.2)
    for u in (-0.036, -0.006, 0.02):
        p.tube([(math.sin(a) * 0.046, 0.03 + math.cos(a) * 0.035, u) for a in (-1.4, -0.7, 0, 0.7, 1.4)], 0.004, IRON, 4)
    p.ball((0, 0.03, 0.05), (0.03, 0.024, 0.022), "#4b4448", 1)
    for s in (-1, 1):
        p.ball((s * 0.014, 0.045, 0.062), 0.0065, BOLT, 1, (BOLT, 1.2))
        p.tube([(s * 0.012, 0.028, 0.068), (s * 0.022, 0.03, 0.085), (s * 0.006, 0.032, 0.092)], [0.005, 0.0045, 0.001], IRON, 4)
        for u, d in ((0.03, 0.03), (-0.005, 0.0), (-0.036, -0.03)):
            p.tube([(s * 0.036, 0.024, u), (s * 0.068, 0.04, u + d * 0.7), (s * 0.088, 0.0, u + d * 1.5)], [0.006, 0.005, 0.002], RUST, 4)
    p.grime(STEEL, 30, 0.15, 0.7)


# --- On the back ------------------------------------------------------------------

def gravediggers_spade():
    p = Part("gravediggers_spade")  # its handle at the top
    p.limb((0, 0.03, -0.12), (0, 0.03, 0.4), 0.0135, 0.0125, WOOD, 7)
    p.tube([(-0.05, 0.03, 0.47), (-0.045, 0.03, 0.435), (0, 0.03, 0.395), (0.045, 0.03, 0.435), (0.05, 0.03, 0.47)], 0.009, IRON, 5)
    p.limb((-0.056, 0.03, 0.472), (0.056, 0.03, 0.472), 0.0115, 0.0115, WOOD, 7)
    p.lathe((0, 0.03, -0.17), (0, 0, 1), [(0.014, 0), (0.019, 0.03), (0.017, 0.11)], IRON, 7)
    p.sheet(lambda u, v: ((u - 0.5) * 2 * 0.092 * (1.0 if v < 0.55 else math.cos((v - 0.55) * 3.2)), 0.034 - 0.028 * ((u - 0.5) * 2) ** 2, -0.15 - v * 0.27),
            6, 8, 0.008, lambda u, v: mix(STEEL, "#4c3a2c", max(0.0, v - 0.55) * 1.9))
    for x in (-0.055, 0.055):
        p.box((x, 0.026, -0.146), (0.07, 0.02, 0.012), IRON)
    p.grime(RUST, 14, 0.14, 0.7)


def oath_banner():
    p = Part("oath_banner")
    p.limb((0, 0.035, -0.3), (0, 0.035, 0.6), 0.0125, 0.011, WOOD, 7)
    p.lathe((0, 0.035, 0.6), (0, 0, 1), [(0.014, 0), (0.019, 0.018), (0.021, 0.04), (0.0, 0.11)], [IRON, IRON, STEEL], 6)
    p.limb((-0.15, 0.047, 0.55), (0.15, 0.047, 0.55), 0.009, 0.009, WOOD, 6)
    for x in (-0.15, 0.15):
        p.ball((x, 0.047, 0.55), 0.014, IRON)
    p.lathe((0, 0.035, -0.33), (0, 0, 1), [(0.0, 0), (0.017, 0.04), (0.015, 0.06)], IRON, 7)
    f = Part("oath_banner_flap", (0, 0.047, 0.545))

    def cloth(u, v):
        hem = 0.05 * abs(math.sin(u * 14.0 + 0.6)) * (1 if v > 0.95 else 0)
        return ((u - 0.5) * 0.26 * (1 - 0.06 * v), 0.012 + 0.012 * math.sin(u * 9 + v * 3) * v, -v * 0.44 + hem)

    def tone(u, v):
        edge = min(u, 1 - u) < 0.12 or v < 0.08
        return dark("#a3762c", 0.25 + 0.3 * v) if edge else dark("#a3762c", 0.35 * v)
    f.sheet(cloth, 10, 11, 0.004, tone)
    shield = [(-0.055, 0.05), (0.055, 0.05), (0.055, -0.01), (0, -0.075), (-0.055, -0.01)]
    f.plate(shield, 0.02, 0.026, "#6a4a22", 0.0, (0, 0, -0.17))
    f.plate([(x * 0.62, z * 0.62) for x, z in shield], 0.024, 0.031, "#c9a75c", 0.0, (0, 0, -0.17))


def moon_sickle():
    p = Part("moon_sickle")
    p.tube([(0, 0.03, -0.32), (0.006, 0.03, -0.2), (0, 0.03, -0.02), (0, 0.03, 0.1)], [0.022, 0.0135, 0.013, 0.016], BONE, 7)
    for s in (-1, 1):
        p.ball((s * 0.015, 0.03, -0.335), 0.02, BONE)
    for u in range(5):
        p.ring((0.003, 0.03, -0.16 + u * 0.018), (0.1, 0, 1), 0.0145, 0.0045, LEATHER, 7, 4)
    outer, inner = [], []
    for k in range(13):
        t = k / 12
        a = math.radians(248 - 262 * t)
        outer.append((0.02 + math.cos(a) * 0.17, 0.27 + math.sin(a) * 0.17))
        inner.append((0.045 + math.cos(a) * (0.128 + 0.028 * t * t), 0.268 + math.sin(a) * (0.128 + 0.03 * t * t)))
    c = "#8b83b8"
    for k in range(12):
        a, b, i, j = outer[k], outer[k + 1], inner[k], inner[k + 1]
        ridge = [tuple(x * 0.45 + y * 0.55 for x, y in zip(*q)) for q in ((a, i), (b, j))]
        for o in (-1, 1):
            back = [p.bm.verts.new(at((x, 0.03 + o * d, z))) for (x, z), d in ((a, 0.003), (b, 0.003), (ridge[1], 0.008), (ridge[0], 0.008))]
            edge = [p.bm.verts.new(at((x, 0.03 + o * d, z))) for (x, z), d in ((ridge[0], 0.008), (ridge[1], 0.008), (j, 0.0005), (i, 0.0005))]
            p.paint([p.bm.faces.new(back)], c)
            p.paint([p.bm.faces.new(edge)], "#b7a5ff", ("#9f86ff", 0.7))
    bmesh.ops.remove_doubles(p.bm, verts=list(p.bm.verts), dist=1e-5)


def mourners_lyre():
    p = Part("mourners_lyre")
    for s in (-1, 1):
        p.tube([(s * 0.03, 0.03, -0.12), (s * 0.095, 0.03, -0.07), (s * 0.108, 0.03, 0.01), (s * 0.078, 0.03, 0.08), (s * 0.085, 0.03, 0.125),
                (s * 0.115, 0.03, 0.135), (s * 0.122, 0.03, 0.112), (s * 0.106, 0.03, 0.104)], [0.018, 0.018, 0.015, 0.0125, 0.0115, 0.01, 0.009, 0.007], STEEL, 6)
    p.box((0, 0.03, -0.128), (0.09, 0.034, 0.03), IRON)
    p.box((0, 0.03, -0.15), (0.12, 0.042, 0.018), STEEL)
    p.limb((-0.095, 0.03, 0.098), (0.095, 0.03, 0.098), 0.0075, 0.0075, IRON, 6)
    for i in range(5):
        x = -0.044 + i * 0.022
        p.ball((x, 0.042, 0.098), 0.005, PALE)
        if i == 3:  # one has snapped
            p.tube([(x, 0.034, 0.098), (x + 0.004, 0.036, 0.05), (x + 0.018, 0.045, 0.028), (x + 0.008, 0.05, 0.012)], 0.0016, TEAL, 3, glow=(TEAL, 1.0))
        else:
            p.limb((x, 0.034, 0.098), (x * 0.7, 0.034, -0.112), 0.0016, 0.0016, TEAL, 3, (TEAL, 1.0))
    p.grime(RUST, 18, 0.22, 0.6)


def proud_shield():
    p = Part("proud_shield")
    def outline(k):
        return [(x * k, z * k) for x, z in ((0, 0.25), (0.09, 0.215), (0.185, 0.205), (0.185, 0.02), (0.13, -0.13), (0, -0.25),
                                              (-0.13, -0.13), (-0.185, 0.02), (-0.185, 0.205), (-0.09, 0.215))]
    p.plate(outline(1.0), 0.012, 0.03, IRON, 0.006, bow=0.9)
    p.plate(outline(0.88), 0.03, 0.042, "#66717f", 0.008, bow=0.9)
    p.plate(outline(0.52), 0.042, 0.054, STEEL, 0.008, bow=0.9)
    p.plate(outline(0.3), 0.054, 0.064, PALE, 0.006, bow=0.9)
    for x, z in outline(0.94):
        p.ball((x, 0.032 - 0.9 * x * x, z), 0.0085, PALE)
    p.grime(RUST, 9, 0.3, 0.5)


def safe_shell():
    p = Part("safe_shell")
    pts, radii = [], []
    for k in range(34):
        t = k / 33
        a = -t * math.pi * 4.6 + 0.5
        r = 0.012 + 0.108 * t ** 1.35
        pts.append((math.cos(a) * r, 0.052 + 0.03 * (1 - t), math.sin(a) * r))
        radii.append((0.012 + 0.05 * t ** 1.2) * (1.0 + 0.09 * (k % 2)))
    p.tube(pts, radii, [mix("#b9ad95", "#7f776a", 0.5 * (k % 2) + 0.2) for k in range(33)], 7, hint=(0, 1, 0))
    for k in range(17, 34, 2):
        x, o, u = pts[k]
        n = Vector((x, 0.0, u)).normalized()
        p.spike((x + n.x * radii[k] * 0.8, o, u + n.z * radii[k] * 0.8), (x + n.x * (radii[k] + 0.022), o + 0.004, u + n.z * (radii[k] + 0.022)), 0.013, "#d0c6ae", 4)
    p.ball(pts[-1], (0.04, 0.036, 0.04), TEAL, 1, (TEAL, 0.5))


def afterburner():
    p = Part("afterburner")  # its nozzle down
    p.box((0, 0.012, 0.0), (0.1, 0.024, 0.1), IRON)
    p.lathe((0, 0.062, 0.1), (0, 0.12, -1), [(0.0, -0.012), (0.034, 0.0), (0.05, 0.04), (0.054, 0.11), (0.043, 0.145), (0.056, 0.195), (0.048, 0.196), (0.036, 0.16)],
            ["#5b626e", "#5b626e", STEEL, IRON, "#5b626e", BLACK, BLACK], 10)
    p.lathe((0, 0.062, 0.1), (0, 0.12, -1), [(0.0545, 0.06), (0.0565, 0.068), (0.0545, 0.076)], VIOLET, 10, (VIOLET, 1.1))
    for s in (-1, 1):
        p.plate([(0, 0.05), (s * 0.055, -0.04), (s * 0.055, -0.085), (0, -0.05)], -0.004, 0.004, IRON, 0, (s * 0.05, 0.06, 0.02), hint=(0, 1, 0))
        p.tube([(s * 0.03, 0.02, 0.05), (s * 0.052, 0.04, 0.075), (s * 0.03, 0.065, 0.1)], 0.006, BRONZE, 5)
    p.grime(RUST, 18, 0.2, 0.6)
    f = Part("afterburner_flame", (0, 0.083, -0.075))
    f.lathe((0, 0, 0), (0, 0.12, -1), [(0.03, 0), (0.036, 0.02), (0.022, 0.07), (0.0, 0.14)], VIOLET, 7, (VIOLET, 1.4))
    f.lathe((0, 0, 0), (0, 0.12, -1), [(0.038, -0.002), (0.016, 0.03), (0.0, 0.06)], "#e3ccff", 6, ("#d9b8ff", 2.0))


def arc_coil():
    p = Part("arc_coil")
    p.box((0, 0.02, 0.0), (0.12, 0.04, 0.05), IRON)
    p.limb((-0.075, 0.055, 0.0), (0.075, 0.055, 0.0), 0.02, 0.02, IRON, 8)
    for i in range(9):
        p.ring((-0.052 + i * 0.013, 0.055, 0.0), (1, 0, 0), 0.03, 0.0062, "#a8623a", 10, 5)
    for s in (-1, 1):
        p.box((s * 0.076, 0.055, 0.012), (0.016, 0.055, 0.075), STEEL, 0.2)
        p.lathe((s * 0.082, 0.055, 0.0), (s, 0, 0), [(0.017, 0), (0.017, 0.012), (0.01, 0.014)], IRON, 6)
        for o in (0.037, 0.073):
            p.box((s * 0.076, o, 0.085), (0.013, 0.012, 0.085), STEEL, 0.2, axis=(s * 0.1, (o - 0.055) * 3, 1), taper=0.7)
    p.grime(RUST, 20, 0.2, 0.6)
    f = Part("arc_coil_flame", (0, 0.055, 0.118))
    zigzag(f, (-0.075, 0, 0), (0.075, 0, 0.0), 0.012, 0.0036, VIOLET, 2.0, 7)


def lost_parcel():
    p = Part("lost_parcel")
    p.box((0, 0.075, 0.0), (0.24, 0.14, 0.2), "#a08358", 0.05)
    for x in (-0.055, 0.055):
        p.box((x, 0.075, 0.0), (0.008, 0.148, 0.208), ROPE, 0.2)
    p.box((0, 0.075, 0.02), (0.248, 0.148, 0.008), ROPE, 0.2)
    p.lathe((0.0, 0.147, 0.02), (0, 1, 0), [(0.03, 0), (0.033, 0.004), (0.026, 0.01), (0.02, 0.007)], "#a2752c", 9)
    p.plate([(-0.026, -0.018), (0.026, -0.018), (0.026, 0.018), (-0.026, 0.018)], 0.146, 0.149, "#d6cdb4", 0, (0.075, 0, -0.045), axis=(0.25, 0, 1))
    p.box((0.075, 0.15, -0.045), (0.012, 0.002, 0.012), "#8d2f2a", 0, axis=(0.25, 0, 1))
    p.box((-0.085, 0.146, -0.05), (0.036, 0.004, 0.05), "#8a6e48", 0, axis=(-0.1, 0, 1))
    for x in (-0.075, 0.075):  # carried on two straps
        p.tube([(x, 0.02, 0.1), (x * 0.95, -0.002, 0.13), (x * 0.9, -0.03, 0.15)], 0.009, LEATHER, 5, flat=0.5, hint=(0, 1, 0))


def rally_drum():
    p = Part("rally_drum")
    c, ax = (0, 0.075, -0.01), (0.25, 0.35, 1)
    p.lathe(c, ax, [(0.088, -0.065), (0.092, -0.055), (0.092, 0.055), (0.088, 0.065)], [IRON, "#55402e", IRON], 11)
    p.lathe(c, ax, [(0.086, 0.06), (0.084, 0.069), (0.0, 0.071)], "#c4b491", 11)
    f = turned(ax)
    for k in range(9):
        q0, q1 = ((f @ Vector((math.cos(a) * 0.094, math.sin(a) * 0.094, h))) for a, h in ((2 * math.pi * k / 9, 0.055), (2 * math.pi * (k + 0.5) / 9, -0.055)))
        q2 = f @ Vector((math.cos(2 * math.pi * (k + 1) / 9) * 0.094, math.sin(2 * math.pi * (k + 1) / 9) * 0.094, 0.055))
        for a, b in ((q0, q1), (q1, q2)):
            p.limb((c[0] + a.x, c[1] - a.y, c[2] + a.z), (c[0] + b.x, c[1] - b.y, c[2] + b.z), 0.0028, 0.0028, ROPE, 3)
    for s in (-1, 1):
        a, b = (f @ Vector(v) for v in ((s * 0.075, -0.05, 0.078), (-s * 0.055, 0.06, 0.082)))
        p.limb((c[0] + a.x, c[1] - a.y, c[2] + a.z), (c[0] + b.x, c[1] - b.y, c[2] + b.z), 0.0055, 0.0045, WOOD, 5)
        p.ball((c[0] + b.x, c[1] - b.y, c[2] + b.z), 0.0095, WOOD)


def doomsday_clock():
    p = Part("doomsday_clock")
    for i, (x, u) in enumerate(((-0.066, 0.02), (-0.066, -0.03), (0.066, 0.02), (0.066, -0.03), (-0.035, -0.055), (0.035, -0.055))):
        p.lathe((x - 0.05, 0.03, u), (1, 0, 0), [(0.0225, 0), (0.0225, 0.1)], "#7c3a2e", 7)
        p.lathe((x - 0.052, 0.03, u), (1, 0, 0), [(0.0145, 0), (0.0145, 0.104)], PAPER, 7)
    p.lathe((0, 0.03, 0.01), (0, 1, 0), [(0.066, 0), (0.07, 0.01), (0.07, 0.034), (0.062, 0.042)], OLIVE, 12)
    p.lathe((0, 0.03, 0.01), (0, 1, 0), [(0.059, 0.036), (0.058, 0.043)], PAPER, 12)
    for a in range(0, 360, 30):
        a = math.radians(a)
        p.box((math.sin(a) * 0.049, 0.0738, 0.01 + math.cos(a) * 0.049), (0.004, 0.002, 0.01), BLACK, 0, axis=(math.sin(a), 0, math.cos(a)))
    p.limb((0, 0.076, 0.01), (-0.008, 0.076, 0.052), 0.003, 0.0015, BLACK, 4)
    p.limb((0, 0.076, 0.01), (-0.018, 0.076, 0.034), 0.0036, 0.002, BLACK, 4)
    p.ball((0.02, 0.074, -0.006), 0.0065, RED, 1, (RED, 1.8))
    for s in (-1, 1):
        p.lathe((s * 0.034, 0.05, 0.078), (s * 0.45, 0, 1), [(0.024, 0), (0.021, 0.012), (0.008, 0.021)], BRASS, 8)
    p.tube([(-0.034, 0.05, 0.1), (-0.02, 0.05, 0.118), (0.02, 0.05, 0.118), (0.034, 0.05, 0.1)], 0.0035, STEEL, 4)
    p.tube([(0.06, 0.05, -0.02), (0.075, 0.062, 0.03), (0.05, 0.06, 0.055)], 0.0028, "#a33a2c", 4)


# --- On the belt --------------------------------------------------------------------

def soul_jar():
    h = strap("soul_jar")
    h.tube([(0, 0, 0.006), (0, 0, -0.02)], 0.004, ROPE, 4)
    h.lathe((0, 0, -0.04), (0, 0, 1), [(0.036, 0), (0.038, 0.006), (0.038, 0.018), (0.03, 0.022)], STEEL, 9)
    h.lathe((0, 0, -0.145), (0, 0, 1), [(0.04, 0), (0.05, 0.01), (0.051, 0.075), (0.042, 0.095), (0.034, 0.106)], "#20564e", 9, ("#1f8f7c", 0.45))
    h.lathe((0, 0, -0.148), (0, 0, 1), [(0.041, 0), (0.045, 0.006)], IRON, 9)
    h.ring((0, 0, -0.048), (0, 0, 1), 0.04, 0.0035, IRON, 9, 4)
    for a, u, s in ((10, -0.075, 1.0), (125, -0.105, 0.85), (235, -0.08, 0.9), (-50, -0.118, 0.7)):
        q = round_the(0.049, a, u)
        n = round_the(1, a)
        h.ball(q, (0.017 * s, 0.006, 0.02 * s), TEAL, 1, (TEAL, 1.5), hint=n)
        tail = round_the(0.0505, a + 16, u - 0.024 * s)
        h.spike((q[0], q[1], q[2] - 0.01 * s), tail, 0.01 * s, TEAL, 4, (TEAL, 1.5))
        for e in (-1, 1):
            h.ball(round_the(0.0555, a + e * 7 * s, u + 0.003), 0.0032 * s, BLACK)


def mad_censer():
    h = strap("mad_censer")
    for a in (0, 120, 240):
        h.chain([(0, 0, 0.004), round_the(0.043, a, -0.105)], 0.017, BRASS, 0.0026)
    h.lathe((0, 0, -0.16), (0, 0, 1), [(0.022, 0), (0.026, 0.004), (0.012, 0.014), (0.03, 0.026), (0.046, 0.044), (0.047, 0.056)], GOLD, 9)
    h.lathe((0, 0, -0.106), (0, 0, 1), [(0.043, 0), (0.044, 0.01)], VIOLET, 9, ("#c05cd8", 1.1))
    h.lathe((0, 0, -0.096), (0, 0, 1), [(0.046, 0), (0.042, 0.014), (0.024, 0.034), (0.016, 0.04), (0.017, 0.052), (0.0, 0.066)], GOLD, 9)
    for a in range(0, 360, 60):
        h.box(round_the(0.036, a, -0.076), (0.009, 0.01, 0.014), ROSE, 0.0, axis=(0, 0, 1), hint=round_the(1, a), glow=("#c05cd8", 1.1))
    h.grime("#4c5a48", 24, 0.2, 0.6)


def ferrymans_chain():
    h = strap("ferrymans_chain")
    h.chain([(0, 0, 0.006), (0.004, 0, -0.07)], 0.02, STEEL, 0.0034)
    h.lathe((0.004, 0, -0.155), (0, 0, 1), [(0.03, 0), (0.033, 0.006), (0.028, 0.012)], IRON, 6)
    h.lathe((0.004, 0, -0.143), (0, 0, 1), [(0.019, 0), (0.024, 0.014), (0.024, 0.036), (0.017, 0.05)], TEAL, 6, (TEAL, 1.3))
    for k in range(6):
        q = round_the(0.029, 60 * k + 30)
        h.limb((q[0] + 0.004, q[1], -0.145), (q[0] * 0.86 + 0.004, q[1] * 0.86, -0.094), 0.0028, 0.0024, IRON, 4)
    h.lathe((0.004, 0, -0.095), (0, 0, 1), [(0.033, 0), (0.028, 0.008), (0.01, 0.022), (0.006, 0.028)], IRON, 6)
    h.chain([(0, 0, 0.002), (-0.028, 0.006, -0.03), (-0.045, 0.008, -0.062)], 0.018, STEEL, 0.003)
    h.tube([(-0.046, 0.008, -0.062), (-0.047, 0.008, -0.115), (-0.056, 0.008, -0.142), (-0.08, 0.008, -0.148), (-0.096, 0.008, -0.128), (-0.092, 0.008, -0.104)],
           [0.005, 0.0062, 0.007, 0.0068, 0.0055, 0.0], PALE, 6)


def funeral_bell():
    h = strap("funeral_bell")
    h.limb((-0.05, 0, -0.012), (0.05, 0, -0.012), 0.0085, 0.0085, BONE, 6)
    for x in (-0.052, 0.052):
        for u in (-0.006, 0.008):
            h.ball((x, 0, -0.013 + u), 0.012, BONE)
    h.box((0, 0, -0.022), (0.014, 0.02, 0.036), LEATHER)
    h.lathe((0, 0, -0.14), (0, 0, 1), [(0.05, 0), (0.054, 0.006), (0.048, 0.014), (0.037, 0.04), (0.033, 0.07), (0.026, 0.09), (0.01, 0.1)],
            [BRASS, BRASS, BRONZE, BRASS, BRASS, BRONZE], 11)
    h.lathe((0, 0, -0.142), (0, 0, 1), [(0.046, 0.0), (0.03, 0.02)], BLACK, 11)
    h.ball((0.006, 0, -0.148), 0.0125, EMBER, 1, (EMBER, 0.9))
    h.tube([round_the(r, a, u) for r, a, u in ((0.052, 25, -0.134), (0.044, 32, -0.118), (0.041, 22, -0.108), (0.037, 34, -0.09))], 0.0024, BLACK, 3)


def grudge_ledger():
    p = Part("grudge_ledger")
    ax, hint = (0.12, 0, 1), (0, 1, 0)
    p.box((0, 0.026, -0.075), (0.125, 0.034, 0.165), PAPER, 0.05, ax, hint)
    for o in (0.006, 0.047):
        p.box((0.004, o, -0.075), (0.14, 0.009, 0.18), "#6a5742", 0.25, ax, hint)
    p.box((-0.066, 0.026, -0.068), (0.012, 0.046, 0.18), "#54432f", 0.25, ax, hint)
    for x, u in ((-0.052, 0.002), (0.052, -0.005), (-0.06, -0.147), (0.045, -0.152)):
        p.box((x + 0.008, 0.049, u), (0.032, 0.01, 0.032), IRON, 0.2, ax, hint)
    for a, b in (((-0.06, 0.055, -0.012), (0.066, 0.055, -0.136)), ((0.078, 0.055, -0.024), (-0.07, 0.055, -0.125))):
        p.chain([a, b], 0.02, IRON, 0.0034)
    p.box((0.004, 0.06, -0.075), (0.034, 0.016, 0.034), STEEL, 0.2)
    p.ring((0.004, 0.06, -0.055), (0, 1, 0), 0.011, 0.0032, PALE, 8, 4)
    p.box((0.004, 0.069, -0.077), (0.005, 0.002, 0.012), BLACK, 0)
    p.ball((0.04, 0.0515, -0.112), (0.02, 0.002, 0.015), "#5e1a18")
    p.box((0, 0.02, 0.018), (0.05, 0.012, 0.03), LEATHER)


def ash_pouch():
    h = strap("ash_pouch")
    h.lathe((0, 0, -0.125), (0, 0, 1), [(0.03, 0), (0.052, 0.016), (0.056, 0.04), (0.045, 0.07), (0.022, 0.09), (0.02, 0.096), (0.034, 0.114), (0.027, 0.113)],
            "#54392d", 9, squash=0.85)
    h.lathe((0, 0, -0.125), (0, 0, 1), [(0.027, 0.106), (0.0, 0.113)], "#8b8984", 9, squash=0.85)
    h.ring((0, 0, -0.032), (0, 0, 1), 0.023, 0.0045, ROPE, 9, 4, squash=0.85)
    h.tube([(0.02, 0.012, -0.034), (0.034, 0.03, -0.05), (0.036, 0.036, -0.07)], 0.003, ROPE, 4)
    h.ball((0.036, 0.036, -0.074), 0.006, BRASS)
    for x, o in ((0.006, 0.008), (-0.01, -0.004), (0.004, -0.012)):
        h.ball((x, o, -0.013), 0.005, EMBER, 1, (EMBER, 1.5))
    for p0, p1 in (((-0.035, 0.036, -0.09), (-0.02, 0.043, -0.083)), ((-0.032, 0.037, -0.1), (-0.018, 0.043, -0.094)), ((-0.028, 0.036, -0.078), (-0.024, 0.043, -0.105))):
        h.limb(p0, p1, 0.0022, 0.0022, ROPE, 3)


def rusted_key():
    h = strap("rusted_key")
    h.ring((0, 0, -0.026), (0, 1, 0), 0.03, 0.0078, "#6d5a4c", 8, 5)
    h.lathe((0, 0, -0.072), (0, 0, 1), [(0.01, 0), (0.014, 0.004), (0.014, 0.01), (0.009, 0.014)], BRASS, 7)
    h.limb((0, 0, -0.06), (0, 0, -0.175), 0.0078, 0.0072, "#6d5a4c", 7)
    for u, w in ((-0.166, 0.034), (-0.148, 0.022), (-0.132, 0.03)):
        h.box((w * 0.5 + 0.004, 0, u), (w, 0.0085, 0.012), "#6d5a4c", 0.15)
    h.box((0.03, 0, -0.149), (0.01, 0.0085, 0.034), "#6d5a4c", 0.15)
    h.grime("#8a4a2c", 34, 0.0, 0.9)


def crooked_die():
    h = strap("crooked_die")
    h.tube([(0, 0, 0.006), (0.002, 0, -0.045)], 0.0036, ROPE, 4)
    ax, hint = Vector((0.45, 0.2, 1)).normalized(), Vector((0.35, 1, -0.3))
    c = Vector((0.002, 0.0, -0.09))
    h.box(tuple(c), (0.072, 0.072, 0.072), "#b8ac8e", 0.14, tuple(ax), tuple(hint))
    f = turned(tuple(ax), tuple(hint))

    def on(x, y, z):
        v = f @ Vector((x, y, z))
        return (c.x + v.x, c.y - v.y, c.z + v.z)

    def normal(x, y, z):
        v = f @ Vector((x, y, z))
        return (v.x, -v.y, v.z)
    e = 0.0365
    for x, z in ((-0.02, 0.02), (0.02, -0.02), (0.02, 0.02), (-0.02, -0.02)):
        h.lathe(on(x, -e, z), normal(0, -1, 0), [(0.0085, -0.002), (0.0085, 0.0012)], BLACK, 7)
        h.lathe(on(-e, x, z), normal(-1, 0, 0), [(0.0085, -0.002), (0.0085, 0.0012)], BLACK, 7)
        h.lathe(on(x, z, -e), normal(0, 0, -1), [(0.0085, -0.002), (0.0085, 0.0012)], BLACK, 7)
    for x, y in ((-0.02, -0.02), (0, 0), (0.02, 0.02)):
        h.lathe(on(x, y, e), normal(0, 0, 1), [(0.0085, -0.002), (0.0085, 0.0012)], BLACK, 7)
        h.lathe(on(e, x, y), normal(1, 0, 0), [(0.0085, -0.002), (0.0085, 0.0012)], BLACK, 7)
    h.lathe(on(0, e, 0), normal(0, 1, 0), [(0.026, -0.002), (0.024, 0.002)], BLACK, 8, hint=normal(0, 0, 1), squash=0.6)
    h.lathe(on(0, e, 0), normal(0, 1, 0), [(0.0145, 0.0), (0.0125, 0.004)], BOLT, 8, (BOLT, 1.3))
    h.lathe(on(0, e, 0), normal(0, 1, 0), [(0.0045, 0.003), (0.0045, 0.006)], BLACK, 6)


def hourglass(name, frame, post, sand, glow):
    h = strap(name)
    h.tube([(0, 0, 0.006), (0, 0, -0.02)], 0.0035, IRON, 4)
    for u in (-0.022, -0.155):
        h.lathe((0, 0, u - 0.008), (0, 0, 1), [(0.044, 0), (0.048, 0.004), (0.048, 0.011), (0.042, 0.015)], frame, 9)
    for a in (45, 135, 225, 315):
        q = round_the(0.04, a)
        h.limb((q[0], q[1], -0.02), (q[0], q[1], -0.15), 0.0042, 0.0042, post, 5)
        h.ball((q[0], q[1], -0.086), 0.0072, post)
    h.lathe((0, 0, -0.15), (0, 0, 1), [(0.03, 0), (0.032, 0.02), (0.022, 0.044), (0.005, 0.062), (0.022, 0.08), (0.032, 0.104), (0.03, 0.126)],
            "#3f4f5c", 9, ("#5b7f96", 0.22))
    h.lathe((0, 0, -0.149), (0, 0, 1), [(0.0335, 0.001), (0.0338, 0.014), (0.028, 0.03)], sand, 9, glow)
    h.lathe((0, 0, -0.149), (0, 0, 1), [(0.0062, 0.062), (0.024, 0.08), (0.027, 0.086)], sand, 9, glow)


def last_stand():
    hourglass("last_stand", IRON, STEEL, "#8456d8", (VIOLET, 0.8))


def sand_clock():
    hourglass("sand_clock", WOOD, BRASS, "#cfe4ee", (ICE, 0.8))


def reprieve():
    h = strap("reprieve", IRON)
    h.chain([(0, 0, 0.006), (0, 0, -0.045)], 0.015, PALE, 0.0026)
    h.lathe((0, 0, -0.06), (0, 0, 1), [(0.006, 0), (0.0085, 0.006), (0.0085, 0.013), (0.005, 0.016)], STEEL, 7)
    c = (0, 0, -0.1)
    h.lathe(c, (0, 1, 0), [(0.036, -0.012), (0.044, -0.006), (0.044, 0.006), (0.038, 0.011)], STEEL, 13)
    h.lathe(c, (0, 1, 0), [(0.0365, 0.006), (0.0355, 0.0125)], "#9fe8c4", 13, ("#6fe0b0", 0.85))
    for a in range(0, 360, 30):
        a = math.radians(a)
        h.box((math.sin(a) * 0.029, 0.0132, -0.1 + math.cos(a) * 0.029), (0.0028, 0.002, 0.007), BLACK, 0, axis=(math.sin(a), 0, math.cos(a)))
    h.limb((0, 0.0145, -0.1), (-0.006, 0.0145, -0.073), 0.0022, 0.001, BLACK, 4)
    h.limb((0, 0.0145, -0.1), (-0.002, 0.0145, -0.083), 0.003, 0.0014, BLACK, 4)
    lid = (0.012, 0.024, -0.158)
    h.lathe(lid, (0.1, 1, 0.75), [(0.034, -0.006), (0.043, -0.002), (0.043, 0.003), (0.032, 0.008)], IRON, 13)
    skull(h, (lid[0], lid[1] + 0.004, lid[2] + 0.004), 0.013, STEEL, (0.1, 1, 0.75), (0, -0.75, 1), 0.0)


def oil_flask():
    h = strap("oil_flask")
    h.lathe((0, 0, -0.14), (0, 0, 1), [(0.02, 0), (0.044, 0.014), (0.053, 0.04), (0.044, 0.066), (0.019, 0.084), (0.017, 0.106), (0.023, 0.11), (0.021, 0.117)],
            ["#17181c", "#17181c", "#1d1b1c", "#5d7378", "#5d7378", "#7d949a", "#7d949a"], 9)
    h.ring((0, 0, -0.036), (0, 0, 1), 0.02, 0.0045, ROPE, 8, 4)
    h.tube([(0, 0, -0.03), (0.004, 0.004, -0.012), (0.022, 0.012, -0.006), (0.036, 0.018, -0.02)], [0.014, 0.012, 0.009, 0.007], "#a89775", 5)
    h.ball((-0.02, 0.043, -0.085), (0.007, 0.003, 0.016), "#a9bcc0", 1, axis=(-0.3, 0, 1), hint=(-0.4, 1, 0))
    flame("oil_flask_flame", (0.036, 0.018, -0.018), 0.052, EMBER, 1.5, BOLT)


def venom_gland():
    h = strap("venom_gland", IRON)
    h.ball((0, 0, -0.078), (0.042, 0.038, 0.055), "#4f8a2c", 2, ("#55a826", 0.5), (0.2, 0, 1))
    h.tube([(0, 0, 0.002), (-0.004, 0, -0.018), (0, 0, -0.04)], [0.011, 0.009, 0.02], "#4f8a2c", 6, glow=("#55a826", 0.5))
    h.tube([(0.01, 0, -0.12), (0.014, 0, -0.138), (0.013, 0, -0.146)], [0.014, 0.01, 0.0105], "#3f6a26", 6)
    h.ball((0.013, 0, -0.158), (0.005, 0.005, 0.009), LIME, 1, (LIME, 1.3))
    for a, u in ((60, -0.055), (240, -0.095), (150, -0.07)):
        h.box(round_the(0.038, a, u), (0.026, 0.014, 0.032), STEEL, 0.2, hint=round_the(1, a))
        h.ball(round_the(0.0465, a, u), 0.0055, IRON)
    for a, u, s in ((0, -0.075, 1.0), (22, -0.1, 0.7), (-28, -0.1, 0.8), (-15, -0.05, 0.6)):
        h.ball(round_the(0.038, a, u), 0.0085 * s, LIME, 1, (LIME, 0.9))


def concussion_charge():
    p = Part("concussion_charge")
    p.box((0, 0.008, 0.005), (0.045, 0.016, 0.03), LEATHER)
    c = (0, 0.05, -0.06)
    p.lathe(c, (0, 0, 1), [(0.018, -0.052), (0.036, -0.036), (0.042, -0.012), (0.042, 0.012), (0.034, 0.034), (0.018, 0.045)], "#3d434c", 9)
    for u in (-0.024, 0.0, 0.024):
        p.lathe((c[0], c[1], c[2] + u - 0.003), (0, 0, 1), [(0.0385 + (0.0045 if u == 0 else 0), 0), (0.0385 + (0.0045 if u == 0 else 0), 0.006)], BLACK, 9)
    p.lathe((0, 0.05, -0.016), (0, 0, 1), [(0.016, 0), (0.016, 0.018), (0.01, 0.026)], STEEL, 7)
    p.tube([(0, 0.052, 0.01), (0.022, 0.064, 0.006), (0.044, 0.07, -0.02), (0.047, 0.066, -0.07)], 0.006, STEEL, 4, flat=0.5, hint=(1, 0, 0))
    p.ring((-0.024, 0.06, 0.0), (0.3, 1, 0), 0.015, 0.0025, BRASS, 9, 4)
    p.box((0, 0.093, -0.06), (0.012, 0.003, 0.03), BOLT, 0, glow=(BOLT, 0.7))


def emergency_flask():
    p = Part("emergency_flask")
    p.box((0, 0.008, -0.03), (0.09, 0.014, 0.022), LEATHER)
    p.lathe((0, 0.034, -0.135), (0, 0, 1), [(0.043, 0), (0.05, 0.008), (0.05, 0.098), (0.038, 0.116), (0.014, 0.124)], [IRON, "#68717c", "#68717c", STEEL], 8, squash=0.5)
    p.lathe((0, 0.034, -0.012), (0, 0, 1), [(0.0115, -0.004), (0.0115, 0.01)], IRON, 7)
    p.lathe((0, 0.034, 0.0), (0, 0, 1), [(0.0165, 0), (0.0165, 0.016), (0.0125, 0.02)], STEEL, 8)
    p.box((0, 0.038, -0.062), (0.104, 0.054, 0.014), LEATHER, 0.2)
    p.chain([(0.016, 0.038, 0.008), (0.036, 0.046, -0.008), (0.044, 0.044, -0.028)], 0.011, PALE, 0.002)
    p.tube([(-0.012, 0.045, -0.004), (-0.02, 0.054, -0.024), (-0.021, 0.0595, -0.046)], [0.004, 0.0045, 0.006], VIOLET, 5, glow=(VIOLET, 1.3))
    p.grime(RUST, 22, 0.24, 0.5)


def three_knives():
    p = Part("three_knives")
    p.box((0, 0.014, -0.06), (0.115, 0.022, 0.055), LEATHER, 0.15, taper=1.12)
    for i, (x, lean) in enumerate(((-0.036, -0.22), (0.0, 0.0), (0.036, 0.22))):
        d = Vector((lean, 0.0, 1.0)).normalized()
        o = 0.016 + (0.008 if i == 1 else 0.0)
        root = Vector((x, o, -0.03))

        def q(t):
            return tuple(root + d * t)
        p.limb(q(0.012), q(0.066), 0.0068, 0.006, BLACK, 6)
        for t in (0.02, 0.034, 0.048):
            p.ring(q(t), tuple(d), 0.0068, 0.0022, IRON, 6, 4)
        p.ball(q(0.073), 0.0098, PALE)
        p.box(q(0.008), (0.044, 0.012, 0.009), STEEL, 0.2, tuple(d))
        p.lathe(q(-0.045), tuple(-d), [(0.0135, 0), (0.0125, 0.05), (0.0, 0.095)], PALE, 4, squash=0.35, turn=0.0)
    p.box((0, 0.029, -0.06), (0.118, 0.005, 0.01), BRASS, 0.2)


def tear_vial():
    h = strap("tear_vial", IRON)
    h.chain([(0, 0, 0.006), (0, 0, -0.034)], 0.013, PALE, 0.0024)
    h.lathe((0, 0, -0.054), (0, 0, 1), [(0.0125, 0), (0.015, 0.006), (0.0145, 0.02)], WOOD, 7)
    h.lathe((0, 0, -0.06), (0, 0, 1), [(0.016, 0), (0.019, 0.003), (0.016, 0.009)], STEEL, 8)
    h.lathe((0, 0, -0.16), (0, 0, 1), [(0.0, 0), (0.017, 0.008), (0.0215, 0.022), (0.0215, 0.078)], "#4a86b0", 8, (ICE, 0.8))
    h.lathe((0, 0, -0.082), (0, 0, 1), [(0.0212, 0), (0.0205, 0.012), (0.014, 0.024)], "#8fa7b3", 8)
    for a, u in ((10, -0.1), (-20, -0.125), (30, -0.135)):
        h.ball(round_the(0.0212, a, u), 0.0035, "#d9f1ff", 1, ("#c9ecff", 1.5))


def shared_agony():
    p = Part("shared_agony")  # round the waist, the skulls behind
    r = 0.156
    n = 26
    pts = [round_the(r + 0.006, 360 * k / n, -0.012 * (1 - math.cos(2 * math.pi * k / n))) for k in range(n + 1)]
    p.chain(pts, 0.031, "#5b4238", 0.0052, 0.62)
    for a, s, u in ((180, 0.034, -0.062), (142, 0.028, -0.054), (218, 0.028, -0.054)):
        q = round_the(r + 0.022, a, u)
        p.ring((q[0] * 0.98, q[1] * 0.98, u + s * 1.25), (1, 0, 0), 0.013, 0.004, IRON, 7, 4)
        skull(p, q, s, BONE, round_the(1, a), (0, 0, 1), 0.5)
    for a in (0, 45, 90, 270, 315, 120, 240, 160, 200):
        p.ball(round_the(r + 0.012, a, -0.012 * (1 - math.cos(math.radians(a)))), 0.006, EMBER, 1, (EMBER, 1.2))


# --- Round the arms ---------------------------------------------------------------

def ember_ring():
    p = Part("ember_ring")
    band(p, FIT, 0.034, 0.009, BRONZE)
    band(p, FIT, 0.016, 0.0115, GOLD)
    gem(p, round_the(FIT + 0.008, 0), 0.015, EMBER, 1.4)
    for a, u, h in ((-34, 0.012, 0.034), (34, 0.012, 0.034), (-62, 0.01, 0.024), (62, 0.01, 0.024)):
        s = 1 if a > 0 else -1
        p.tube([round_the(FIT + 0.01, a, u), round_the(FIT + 0.019, a + s * 7, u + h * 0.5), round_the(FIT + 0.013, a + s * 3, u + h)], [0.008, 0.006, 0.0], EMBER, 5, glow=(EMBER, 1.1))


def rime_ring():
    p = Part("rime_ring")
    band(p, FIT, 0.03, 0.01, "#7fa2ba")
    gem(p, round_the(FIT + 0.008, 0), 0.014, ICE, 1.0, rim="#a5c4d6")
    for k, (a, u) in enumerate(((-30, 0.01), (30, -0.01), (75, 0.012), (-78, -0.008), (130, 0.0), (-135, 0.01), (180, -0.006), (50, 0.014), (-50, -0.014))):
        d = 0.03 if k % 2 else 0.022
        p.spike(round_the(FIT + 0.004, a, u), round_the(FIT + d + 0.008, a + (9 if k % 2 else -7), u * 2.6), 0.0095, "#b5d9ec", 5, (ICE, 0.35) if k % 3 == 0 else None)


def storm_ring():
    p = Part("storm_ring")
    band(p, FIT, 0.04, 0.009, "#3a4250", 8)
    band(p, FIT, 0.012, 0.012, STEEL, 8)
    p.lathe(round_the(FIT + 0.008, 0), (0, 1, 0), [(0.024, 0), (0.024, 0.006), (0.019, 0.011)], IRON, 8)
    p.plate([(0.005, 0.017), (-0.011, -0.002), (-0.002, -0.002), (-0.006, -0.017), (0.011, 0.003), (0.002, 0.003)], 0.0, 0.005, BOLT, 0, round_the(FIT + 0.018, 0), glow=(BOLT, 1.6))
    for a in (90, 180, 270):
        p.box(round_the(FIT + 0.0125, a), (0.006, 0.003, 0.022), BOLT, 0, hint=round_the(1, a), glow=(BOLT, 1.6))


def hollow_ring():
    p = Part("hollow_ring")
    for u in (-0.015, 0.015):
        band(p, FIT, 0.014, 0.012, GOLD, 18, up=u)
    band(p, FIT, 0.018, 0.0085, VIOLET, 18, (VIOLET, 1.2))
    p.grime("#4f7a68", 28, 0.12, 0.7)


def traitors_ring():
    p = Part("traitors_ring")
    n, turns = 34, 1.75
    pts = [round_the(FIT + 0.006, -360 * turns * (1 - k / n), -0.034 + 0.07 * k / n) for k in range(n + 1)]
    radii = [0.0012 + 0.0078 * min(k / 9, 1.0) for k in range(n + 1)]
    p.tube(pts, radii, [mix("#8f8436", "#4c5a2c", 0.75 * (k % 2)) for k in range(n)], 6)
    p.ball(round_the(FIT + 0.014, 5, 0.038), (0.0125, 0.0085, 0.0165), "#8f8436", 1, axis=(1, 0.1, 0.15), hint=(0, 1, 0))
    p.box(round_the(FIT + 0.015, 21, 0.04), (0.016, 0.01, 0.022), "#8f8436", 0.3, axis=(1, -0.1, 0.05))
    for u in (0.031, 0.047):
        p.ball(round_the(FIT + 0.021, 9, u), 0.0035, LIME, 1, (LIME, 1.8))


def seventh_bead():
    p = Part("seventh_bead")
    n = 13
    p.ring((0, 0, 0), (0, 0, 1), FIT + 0.005, 0.0022, LEATHER, 16, 4)
    for k in range(n):
        a = 360 * k / n
        if k == 0:
            p.ball(round_the(FIT + 0.013, a), 0.0165, GOLD, 1, ("#c98f2a", 0.35))
        else:
            p.ball(round_the(FIT + 0.007, a, 0.002 * (k % 2)), 0.0112, "#6b4d3a" if k % 2 else "#574034")


def black_ribbon():
    p = Part("black_ribbon")
    c = "#2b2733"
    band(p, FIT, 0.03, 0.005, c)
    o = FIT + 0.004
    for s in (-1, 1):
        p.sheet(lambda u, v, s=s: (s * (0.006 + 0.058 * u), o + 0.004 + 0.016 * math.sin(u * math.pi) * (1 if v > 0.5 else 0.6),
                                 (0.01 + 0.034 * u ** 0.7) * (v - 0.5) * 2 + 0.012 * u), 5, 3, 0.004, lambda u, v: mix(c, "#4a4358", abs(v - 0.5) * 1.4))
    p.box((0, o + 0.012, 0.0), (0.02, 0.016, 0.022), "#3b3547", 0.25)
    p.lathe((0, o + 0.018, 0.0), (0, 1, 0), [(0.009, 0), (0.0085, 0.005), (0.004, 0.007)], PALE, 8)
    f = Part("black_ribbon_flap", (0, o + 0.008, -0.008))
    for s in (-1, 1):
        f.sheet(lambda u, v, s=s: (s * (0.007 + 0.026 * v) + (u - 0.5) * (0.018 + 0.012 * v), 0.003 + 0.006 * math.sin(v * 5 + s), -v * 0.11 - (0.012 * abs(u - 0.5) * 2 if v > 0.95 else 0)),
                2, 6, 0.0035, lambda u, v: mix(c, "#4a4358", abs(u - 0.5) * 1.2))


def vow_open_wound():
    p = Part("vow_open_wound")
    for k, (u, lean, r) in enumerate(((-0.03, 0.012, 0.004), (-0.012, -0.014, 0.006), (0.008, 0.01, 0.005), (0.027, -0.01, 0.004))):
        n = 16
        rings = []
        for i in range(n):
            a = 360 * i / n
            z = u + lean * math.sin(math.radians(a + 40 * k))
            q, w = FIT + r, 0.0115
            rings.append([at(round_the(x, a, y + z)) for x, y in ((q - 0.004, -w), (q, -w), (q + 0.0015, 0), (q, w), (q - 0.004, w))])
        p._rings(rings, mix("#b9a988", "#8d7e62", 0.3 * (k % 2)), None, closed=True)
    p.ball(round_the(FIT + 0.004, 12, -0.004), (0.017, 0.006, 0.02), "#6e1f1c", 1)
    p.ball(round_the(FIT + 0.0045, -8, 0.012), (0.009, 0.005, 0.01), "#7d2a24", 1)
    p.limb(round_the(FIT + 0.004, -34, -0.02), round_the(FIT + 0.013, 20, 0.032), 0.002, 0.0008, PALE, 4)
    p.tube([round_the(FIT + 0.006, 150, -0.03), round_the(FIT + 0.018, 156, -0.055), round_the(FIT + 0.014, 150, -0.08)], [0.009, 0.0085, 0.006], "#b9a988", 4, flat=0.35, hint=(0, 1, 0))


def dash_ward():
    p = Part("dash_ward")
    shape = [(0, 0.135), (0.06, 0.112), (0.072, 0.06), (0.066, -0.04), (0, -0.135), (-0.066, -0.04), (-0.072, 0.06), (-0.06, 0.112)]
    p.plate([(x * 1.1, z * 1.07) for x, z in shape], 0.008, 0.014, VIOLET, 0, bow=3.0, glow=("#8a4be0", 0.7))
    p.plate(shape, 0.014, 0.026, "#454c58", 0.007, bow=3.0)
    for u in (0.055, 0.01, -0.035):
        p.tube([(-0.064, 0.015, u + 0.02), (0, 0.03, u - 0.012), (0.064, 0.015, u + 0.02)], 0.0042, STEEL, 4)
    for x, z in ((0.05, 0.095), (-0.05, 0.095), (0, -0.105)):
        p.ball((x, 0.026 - 3 * x * x, z), 0.0065, PALE)


# --- On the legs --------------------------------------------------------------------

def leech_vines():
    p = Part("leech_vines")
    for start, lift, r0 in ((0, 0.0, 0.0085), (170, 0.018, 0.007)):
        n = 30
        pts = [round_the(FIT + 0.006 + 0.004 * math.sin(k * 1.3), start + 640 * k / n, -0.095 + lift + 0.17 * k / n) for k in range(n + 1)]
        p.tube(pts, [r0 * (1 - 0.55 * k / n) for k in range(n + 1)], [mix("#33472c", "#4d6038", 0.6 * (k % 2)) for k in range(n)], 5)
        for k in range(2, n, 4):
            q = Vector(pts[k])
            d = Vector((q.x, q.y, 0)).normalized()
            p.spike(tuple(q + d * 0.004), tuple(q + d * 0.02 + Vector((0, 0, 0.006))), 0.0042, "#8a8455", 4)
    for a, u, s in ((25, 0.03, 1.0), (-70, -0.03, 0.85), (165, 0.0, 0.9)):
        root, tip = round_the(FIT + 0.008, a - 24, u - 0.02), round_the(FIT + 0.036, a, u)
        d = tuple(x - y for x, y in zip(tip, root))
        p.tube([root, round_the(FIT + 0.022, a - 15, u - 0.004), tip], [0.006, 0.0065, 0.0085], "#42553a", 5)
        p.lathe(tip, d, [(0.009 * s, -0.004), (0.017 * s, 0.006), (0.014 * s, 0.012), (0.008 * s, 0.004)], "#5b3a3a", 8)
        p.lathe(tip, d, [(0.0085 * s, 0.004), (0.0085 * s, 0.0075)], "#8c2420", 7, ("#b02020", 0.6))


def heavy_stance():
    p = Part("heavy_stance")

    def greave(u, v):
        a = (u - 0.5) * 2.5
        w = 0.062 - 0.012 * v + 0.006 * math.sin(v * 3)
        return (math.sin(a) * w, math.cos(a) * w - 0.03 + (0.012 if abs(u - 0.5) < 0.12 else 0), 0.075 - v * 0.2)
    p.sheet(greave, 8, 5, 0.008, lambda u, v: "#68717c" if abs(u - 0.5) < 0.2 else IRON)
    for u in (0.045, -0.055):
        p.tube([(math.sin(a) * 0.063, math.cos(a) * 0.063 - 0.029, u) for a in (-1.5, -0.9, 0.9, 1.5)][0:2], 0.007, LEATHER, 4)
        p.tube([(math.sin(a) * 0.063, math.cos(a) * 0.063 - 0.029, u) for a in (0.9, 1.5, 2.2)], 0.007, LEATHER, 4)
    p.ball((0, 0.012, 0.108), (0.058, 0.04, 0.052), "#68717c", 2)
    p.box((0, 0.05, 0.108), (0.03, 0.014, 0.06), PALE, 0.25, taper=0.6)
    for s in (-1, 1):
        p.ball((s * 0.044, 0.026, 0.07), 0.0085, PALE)
    p.grime(RUST, 15, 0.2, 0.6)


def hunter_step():
    p = Part("hunter_step")  # over the toes, the claws ahead
    p.sheet(lambda u, v: (math.sin((u - 0.5) * 2.6) * 0.052, -0.05 + v * 0.075, math.cos((u - 0.5) * 2.6) * 0.03 - 0.012), 6, 3, 0.008, IRON)
    p.box((0, -0.03, 0.022), (0.05, 0.05, 0.012), STEEL)
    for x in (-0.034, -0.0115, 0.0115, 0.034):
        long = 0.075 - abs(x) * 0.5
        p.tube([(x, 0.0, 0.012), (x * 1.15, 0.035, 0.02), (x * 1.25, 0.035 + long * 0.6, 0.004), (x * 1.25, 0.03 + long, -0.03)], [0.0115, 0.0115, 0.0085, 0.0], [STEEL, PALE, PALE], 5)
    p.grime(RUST, 24, 0.24, 0.5)


def static_soles():
    p = Part("static_soles")
    band(p, FIT, 0.036, 0.01, "#3b414c", 12)
    band(p, FIT, 0.01, 0.0125, VIOLET, 12, (VIOLET, 1.5))
    for a in (90, 270):
        p.lathe(round_the(FIT + 0.006, a), round_the(1, a), [(0.021, 0), (0.021, 0.01), (0.014, 0.014)], STEEL, 8)
        p.lathe(round_the(FIT + 0.006, a), round_the(1, a), [(0.01, 0.012), (0.008, 0.0165)], VIOLET, 8, (VIOLET, 1.5))
    zigzag(p, round_the(FIT + 0.014, 60, -0.012), round_the(FIT + 0.03, 40, -0.075), 0.007, 0.0026, VIOLET, 1.8, 4)
    zigzag(p, round_the(FIT + 0.014, 235, -0.012), round_the(FIT + 0.028, 215, -0.07), 0.007, 0.0026, VIOLET, 1.8, 4)


def vow_weight():
    p = Part("vow_weight")
    band(p, FIT, 0.034, 0.011, IRON, 12)
    p.box(round_the(FIT + 0.012, 0), (0.022, 0.014, 0.04), STEEL)
    p.grime(RUST, 24, 0.1, 0.7)
    h = Part("vow_weight_hang", round_the(FIT + 0.022, 0, -0.008))
    h.chain([(0, 0, 0.004), (0, 0, -0.085)], 0.021, IRON, 0.0038)
    h.ball((0, 0, -0.135), 0.052, "#3a3e46", 2)
    for ax in ((1, 0, 0.3), (0, 1, 0.2)):
        h.ring((0, 0, -0.135), ax, 0.052, 0.0055, ROPE, 14, 4)
    h.grime(RUST, 22, 0.2, 0.5)


# --- Round the body ------------------------------------------------------------------

def hungry_moons():
    p = Part("hungry_moons_spin")
    c = "#6f6c86"
    p.ball((0, 0, 0), 0.075, c, 3)
    for d, r in (((0.5, 0.4, 0.8), 0.02), ((-0.8, 0.1, 0.5), 0.016), ((-0.3, -0.8, 0.3), 0.023), ((0.8, -0.4, -0.2), 0.018), ((0.2, -0.6, -0.8), 0.02), ((-0.35, 0.55, 0.75), 0.012)):
        n = Vector(d).normalized()
        p.lathe(tuple(n * 0.072), tuple(n), [(r, 0), (r, 0.0045), (r * 0.72, 0.0055), (r * 0.6, 0.001)], [c, light(c, 0.12), "#4b495e"], 8)
    p.ball((0, 0.034, -0.012), (0.052, 0.05, 0.03), "#1d1322", 2)
    for k in range(7):
        x = -0.036 + k * 0.012
        o = 0.076 - x * x * 9
        p.spike((x, o - 0.008, 0.014 - x * x * 5), (x * 0.94, o + 0.0, -0.008), 0.0062, BONE, 4)
        p.spike((x, o - 0.008, -0.038 + x * x * 5), (x * 0.94, o + 0.0, -0.017), 0.0058, BONE, 4)
    p.grime("#8c87ad", 22, 0.1, 0.5)


def restless_spirit():
    p = Part("restless_spirit_spin")
    glow = ("#3fb79c", 0.55)
    p.lathe((0, 0, 0), (0, 0, 1), [(0.0, -0.17), (0.018, -0.13), (0.045, -0.06), (0.052, -0.01), (0.046, 0.03), (0.048, 0.055), (0.036, 0.09), (0.0, 0.115)], TEAL, 9, glow)
    for a, d in ((40, 0.05), (-50, 0.06), (150, 0.07), (-140, 0.045)):
        p.tube([round_the(0.036, a, -0.05), round_the(0.05, a, -0.095), round_the(0.036, a + 12, -0.1 - d)], [0.017, 0.012, 0.0], TEAL, 5, glow=glow)
    for s in (-1, 1):
        p.tube([(s * 0.045, 0.0, 0.012), (s * 0.078, 0.02, -0.012), (s * 0.085, 0.045, -0.034)], [0.016, 0.012, 0.0], TEAL, 5, glow=glow)
        p.ball((s * 0.013, 0.046, 0.056), (0.006, 0.004, 0.0095), "#e8fff8", 1, ("#d8fff2", 2.0))
    p.ball((0, 0.028, 0.05), (0.028, 0.02, 0.034), "#0c1c1c", 2)


def hungry_skulls():
    p = Part("hungry_skulls_spin")
    skull(p, (0, 0, 0), 0.05, BONE, jaw=0.6, eyes=(TEAL, 1.6))
    for s in (-1, 1):
        for k, (d, u) in enumerate(((0.1, 0.075), (0.088, 0.05), (0.066, 0.028))):
            p.tube([(s * 0.034, -0.024, 0.028 - k * 0.008), (s * (0.03 + d * 0.6), -0.04, 0.026 + u * 0.7), (s * (0.035 + d), -0.055, 0.016 + u)], [0.012, 0.011, 0.0], mix(STEEL, BONE, 0.3), 4, flat=0.4, hint=(0, 1, 0))
    flame("hungry_skulls_flame", (0, -0.03, 0.045), 0.085, TEAL, 0.9, "#a8ffe8")


ITEMS = [beggars_crown, clear_head, death_mask, borrowed_face, vow_ecstasy, vow_silence, last_breath, mourning_veil, grave_bloom,
         targeting_module, glass_charm, bounty_fuse, winter_heart, storm_heart, stopped_heart, executioner_eye, shoulder_launcher, salvo_rack,
         behemoth_barrel, cold_welcome, carrion_sense, thorn_plate, wake_candle, rust_mite, gravediggers_spade, oath_banner, moon_sickle,
         mourners_lyre, proud_shield, safe_shell, afterburner, arc_coil, lost_parcel, rally_drum, doomsday_clock, soul_jar, mad_censer,
         ferrymans_chain, funeral_bell, grudge_ledger, ash_pouch, rusted_key, crooked_die, last_stand, sand_clock, reprieve, oil_flask,
         venom_gland, concussion_charge, emergency_flask, three_knives, tear_vial, shared_agony, ember_ring, rime_ring, storm_ring,
         hollow_ring, traitors_ring, seventh_bead, black_ribbon, vow_open_wound, dash_ward, leech_vines, heavy_stance, hunter_step,
         static_soles, vow_weight, hungry_moons, restless_spirit, hungry_skulls]


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = args[args.index("--out") + 1] if "--out" in args else "mods/core/models"
    only = args[args.index("--only") + 1].split(",") if "--only" in args else []
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    total = 0
    for build in ITEMS:
        if only and build.__name__ not in only:
            continue
        random.seed(build.__name__)
        parts.clear()
        build()
        tris = sum(p.finish() for p in parts)
        total += tris
        if tris > 2600:
            print("[worn] %s is heavy: %d triangles" % (build.__name__, tris))
    path = os.path.join(out, "worn.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=True, export_normals=True, export_texcoords=False,
                              export_animations=False, export_vertex_color="ACTIVE")
    print("[worn] %d items, %d triangles -> %s (%d KB)" % (len(only) or len(ITEMS), total, path, os.path.getsize(path) // 1024))


main()
