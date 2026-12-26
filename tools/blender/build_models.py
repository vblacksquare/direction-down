"""Builds the low-poly models of the base game and exports them as .glb.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/build_models.py -- --out mods/core/models

Optional: `--only player,spider` builds just these models.

Conventions every model follows, so the game can colour them by meaning (src/client/palette.gd):
- one mesh object per model, origin on the ground under its centre;
- front faces Blender +Y (Godot -Z after glTF export), up is +Z;
- materials by name (MATERIALS): "body" (dark matte) and "neon" (glowing parts) are replaced by the game's
  own materials, so mods and rarities can recolour them; any other material is used as exported.
- sizes are in metres; enemies are scaled in the game to the height given in their definition.
"""

import importlib.util
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Quaternion, Vector, noise

SHARP_ANGLE = 40.0  # degrees; edges sharper than this stay hard

BODY = "body"
NEON = "neon"

# Preview colours (linear RGB) and emission of every material name. "body" and "neon" are replaced by the
# game's own materials; the others (the hero's clothes, skin, hair) are used in the game as they are.
MATERIALS = {
    "body": ((0.07, 0.075, 0.09), 0.0),
    "neon": ((0.2, 0.95, 1.0), 3.0),
    "skin": ((0.5, 0.29, 0.2), 0.0),
    "jeans": ((0.045, 0.07, 0.17), 0.0),
    "jeans_seam": ((0.12, 0.2, 0.42), 0.0),
    "tank": ((0.075, 0.075, 0.085), 0.0),
    "dirt": ((0.34, 0.28, 0.18), 0.0),
    "hair": ((0.05, 0.034, 0.03), 0.0),
    "frame": ((0.015, 0.015, 0.015), 0.0),
    "lens": ((0.04, 0.06, 0.07), 0.0),
    "shoe": ((0.06, 0.06, 0.065), 0.0),
    "sole": ((0.55, 0.53, 0.5), 0.0),
    "belt": ((0.24, 0.12, 0.055), 0.0),
    "lips": ((0.3, 0.12, 0.08), 0.0),
    "eye": ((0.85, 0.85, 0.82), 0.0),
    "steel": ((0.6, 0.62, 0.66), 0.0),
    "grip": ((0.03, 0.03, 0.03), 0.0),
    "wrap": ((0.72, 0.68, 0.6), 0.0),
    "ghost": ((0.3, 0.85, 1.0), 2.0),
    "ghost_arm": ((0.3, 0.85, 1.0), 2.0),  # its own, so the game can fade the arm alone
    "ghost_hand": ((0.3, 0.85, 1.0), 2.0),  # the hand that flies off with the polearm: shown only then
    "face_liquid": ((0.3, 0.85, 1.0), 2.0),  # the veil over the hero's blank face, a window into space
    "blade": ((0.7, 0.88, 1.0), 2.0),
    "plate": ((0.3, 0.32, 0.34), 0.0),  # pale worn metal: the edges and clamps of the containers
    "weeds": ((0.06, 0.07, 0.03), 0.0),  # grass grown up round the foot of a container
    "iron": ((0.045, 0.05, 0.06), 0.0),  # dark metal in the recesses
    "gold": ((0.95, 0.6, 0.18), 0.0),
    # Fauna of the worlds: natural colours, vertex paint darkens them into patterns. Warmer and more
    # saturated than real life, so the cold moonlight of the levels doesn't turn them blue. Glowing parts
    # (fire, eyes) are few and small, so the creatures still read in a dark level.
    "flame": ((0.95, 0.3, 0.04), 0.8),
    "flame_core": ((0.95, 0.5, 0.1), 0.7),
    "ember": ((0.85, 0.12, 0.03), 0.8),
    "coal": ((0.06, 0.045, 0.04), 0.0),
    "chitin": ((0.2, 0.11, 0.08), 0.0),
    "mark": ((1.0, 0.45, 0.06), 0.25),
    "fang": ((0.72, 0.66, 0.52), 0.0),
    "glint": ((0.9, 0.12, 0.06), 1.5),
    "stone": ((0.46, 0.36, 0.26), 0.0),
    "moss": ((0.3, 0.45, 0.04), 0.0),
    "crystal": ((0.3, 0.75, 0.85), 1.2),
    "golem_eye": ((1.0, 0.62, 0.15), 2.5),
}


class Model:
    """Collects parts into one bmesh. Every part gets the material index it was added with."""

    def __init__(self, name, subsurf=0):
        self.name = name
        self.bm = bmesh.new()
        self.materials = []  # material names, in slot order
        self.subsurf = subsurf
        self.children = []  # sub-models with their own subdivision level
        self.skins = []  # organic parts: (verts, edges, radii, material, subsurf)
        self.sculpts = []  # metaball parts: (elements, material, faces, paint, regions, cuts)
        self.sharp_angle = SHARP_ANGLE
        self.ao = 0.0  # strength of baked ambient occlusion in the vertex colours (0 = none)
        self.ao_distance = 0.12  # how far occlusion reaches, metres: larger for big creatures
        self.paint = None  # paint(position) -> (r, g, b) for the parts built from boxes, blobs, rocks...
        self.oriented = False  # its faces are welded and face the right way already: leave them as they are

    def sculpt(self, elements, mat, faces=3000, paint=None, regions=None, cuts=(), xform=None):
        """Organic part sculpted from metaball elements (see ball, ellipsoid, capsule, muscle below) that
        melt into each other: muscles, cloth over a body, a skull with a jaw. Converted to a mesh and
        reduced to about `faces` triangles. paint, regions and cuts work as in skin().
        xform (a 4x4 Matrix) poses the finished part: build it upright, where paint, regions and cuts are
        simple, then lean and turn it (a torso in a fighting stance)."""
        self.sculpts.append((elements, mat, faces, paint, regions, cuts, xform))

    def spike(self, base, tip, width, thickness, mat="hair"):
        """Flat four-sided pyramid from a base point to a tip: a chunky lock of stylised hair. The width
        lies across the head (tangent to a circle round the vertical axis), the thickness along it."""
        a, b = Vector(base), Vector(tip)
        along = (b - a).normalized()
        radial = Vector((a.x, a.y, 0.0))
        if radial.length < 1e-4:
            radial = Vector((0.0, 1.0, 0.0))
        side = Vector((0.0, 0.0, 1.0)).cross(radial).normalized()
        side = (side - along * side.dot(along)).normalized()
        flat = along.cross(side)
        ring = [self.bm.verts.new(a + side * (width * u) + flat * (thickness * v))
                for u, v in ((0.5, 0), (0, 0.5), (-0.5, 0), (0, -0.5))]
        apex = self.bm.verts.new(b)
        self.bm.faces.new(list(reversed(ring)))
        for i in range(4):
            self.bm.faces.new([ring[i], ring[(i + 1) % 4], apex])
        self._tag(ring + [apex], mat)

    def curved_plate(self, frame, radius, arc, z0, z1, thickness, mat=BODY, segments=10, flare=0.0, bulge=0.0):
        """Armour plate: a piece of a cylinder wall round the Z axis of `frame` (a 4x4 Matrix), centred on
        its +X, `arc` degrees wide, from height z0 to z1. The bottom edge sticks out by `flare` (a bell,
        like layered pauldron plates) and the middle by `bulge` (a rounded knee pad)."""
        rings = [(z0, radius + flare), ((z0 + z1) / 2, radius + flare / 2 + bulge), (z1, radius)]
        outer, inner = [], []
        for z, r in rings:
            ro, ri = [], []
            for i in range(segments + 1):
                a = math.radians(-arc / 2 + arc * i / segments)
                d = Vector((math.cos(a), math.sin(a), 0.0))
                ro.append(self.bm.verts.new(frame @ (d * r + Vector((0, 0, z)))))
                ri.append(self.bm.verts.new(frame @ (d * (r - thickness) + Vector((0, 0, z)))))
            outer.append(ro)
            inner.append(ri)
        for j in range(2):
            for i in range(segments):
                self.bm.faces.new([outer[j][i], outer[j][i + 1], outer[j + 1][i + 1], outer[j + 1][i]])
                self.bm.faces.new([inner[j][i], inner[j + 1][i], inner[j + 1][i + 1], inner[j][i + 1]])
        for j in (0, 2):  # bottom and top rims
            for i in range(segments):
                self.bm.faces.new([outer[j][i], inner[j][i], inner[j][i + 1], outer[j][i + 1]])
        for i in (0, segments):  # the two side edges
            for j in range(2):
                self.bm.faces.new([outer[j][i], outer[j + 1][i], inner[j + 1][i], inner[j][i]])
        self._tag([v for ring in outer + inner for v in ring], mat)

    def dome(self, frame, center, radii, mat=BODY, detail=2):
        """Ellipsoid in the coordinates of `frame`: a pauldron's cap, a rivet."""
        m = frame @ Matrix.Translation(Vector(center)) @ Matrix.Diagonal(Vector((*radii, 1.0)))
        r = bmesh.ops.create_icosphere(self.bm, subdivisions=detail, radius=1.0, matrix=m)
        self._tag(r["verts"], mat)

    def smooth_group(self, subsurf=1):
        """A group of parts that is subdivided (rounded) before export; add parts to the returned Model."""
        child = Model(self.name + "_%d" % len(self.children), subsurf)
        self.children.append(child)
        return child

    def skin(self, points, radii, edges, mat, subsurf=2, paint=None, regions=None, cuts=()):
        """Organic part grown along a graph: points joined by edges, each point with a radius (rx, ry)
        across the limb. Built with Blender's Skin modifier and smoothed with subdivision.
        paint(position) -> (r, g, b) tints it through vertex colours (dirt, wear); the colour multiplies
        the material's. regions(face centre) -> material name or None gives faces another material
        (clothes painted onto the body). cuts: planes ("x"|"y"|"z", value) or (normal, point)
        the mesh is split along first, so region borders on them come out straight."""
        self.skins.append((points, edges, radii, mat, subsurf, paint, regions, cuts))

    def _tag(self, verts, mat):
        if mat not in self.materials:
            self.materials.append(mat)
        index = self.materials.index(mat)
        faces = {f for v in verts for f in v.link_faces}
        for f in faces:
            f.material_index = index
            f.smooth = True

    @staticmethod
    def _matrix(loc, rot, scale):
        return (
            Matrix.Translation(Vector(loc))
            @ Euler([math.radians(a) for a in rot]).to_matrix().to_4x4()
            @ Matrix.Diagonal(Vector((*scale, 1.0)))
        )

    def box(self, size, loc, rot=(0, 0, 0), mat=BODY):
        """Box of the given full size (x, y, z), centred on loc."""
        r = bmesh.ops.create_cube(self.bm, size=1.0, matrix=self._matrix(loc, rot, size))
        self._tag(r["verts"], mat)

    def lathe(self, profile, segments=8, mat=BODY, turn=0.5):
        """Solid of revolution round Z with flat sides: profile = [(radius, z), ...] from the bottom up.
        `turn` rotates it by that part of a side (0.5: a flat side faces the front)."""
        rings = []
        for r, z in profile:
            rings.append([self.bm.verts.new((r * math.cos(a), r * math.sin(a), z)) for a in
                          (2 * math.pi * (k + turn) / segments for k in range(segments))])
        self._skin_rings(rings, mat)

    def block(self, storeys, chamfer, mat=BODY, centre=(0.0, 0.0)):
        """A box with cut upright corners through storeys = [(size x, size y, z), ...] from the bottom up."""
        rings = []
        for sx, sy, z in storeys:
            x, y, c = sx / 2, sy / 2, chamfer
            pts = [(x, -y + c), (x, y - c), (x - c, y), (-x + c, y), (-x, y - c), (-x, -y + c), (-x + c, -y), (x - c, -y)]
            rings.append([self.bm.verts.new((centre[0] + px, centre[1] + py, z)) for px, py in pts])
        self._skin_rings(rings, mat)

    def bar(self, outline, x0, x1, mat=BODY):
        """A convex outline [(y, z), ...], counter-clockwise seen from +X, drawn out along X."""
        rings = [[self.bm.verts.new((x, y, z)) for y, z in outline] for x in (x0, x1)]
        self._skin_rings(rings, mat)

    def _skin_rings(self, rings, mat):
        n = len(rings[0])
        self.bm.faces.new(list(reversed(rings[0])))
        self.bm.faces.new(rings[-1])
        for low, high in zip(rings[:-1], rings[1:]):
            for k in range(n):
                k2 = (k + 1) % n
                self.bm.faces.new([low[k], low[k2], high[k2], high[k]])
        self._tag([v for ring in rings for v in ring], mat)

    def blob(self, radii, loc, rot=(0, 0, 0), mat=BODY, detail=1):
        """Faceted ellipsoid (icosphere) with the given radii."""
        r = bmesh.ops.create_icosphere(
            self.bm, subdivisions=detail, radius=1.0, matrix=self._matrix(loc, rot, radii)
        )
        self._tag(r["verts"], mat)

    def cone(self, r0, r1, depth, loc, rot=(0, 0, 0), mat=BODY, segments=6, scale=(1, 1, 1)):
        """Cone or tapered prism along local Z: r0 at the bottom, r1 at the top."""
        r = bmesh.ops.create_cone(
            self.bm,
            cap_ends=True,
            cap_tris=False,
            segments=segments,
            radius1=r0,
            radius2=r1,
            depth=depth,
            matrix=self._matrix(loc, rot, scale),
        )
        self._tag(r["verts"], mat)

    def limb(self, p0, p1, r0, r1, mat=BODY, segments=4):
        """Tapered prism from point p0 (radius r0) to point p1 (radius r1)."""
        a, b = Vector(p0), Vector(p1)
        d = b - a
        rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
        m = Matrix.Translation((a + b) / 2) @ rot
        r = bmesh.ops.create_cone(
            self.bm,
            cap_ends=True,
            cap_tris=False,
            segments=segments,
            radius1=r0,
            radius2=r1,
            depth=d.length,
            matrix=m,
        )
        self._tag(r["verts"], mat)

    def shell(self, r0, r1, depth, loc, thickness, open_front_y=None, mat=BODY, segments=10, scale=(1, 1, 1),
              bottom_tilt=0.0):
        """Open tube (no caps) with a wall thickness, e.g. hair around the head. Faces whose centre lies
        in front of open_front_y (relative to loc) are removed first, leaving the front open.
        bottom_tilt lowers the bottom edge towards the front by this much per metre of y (an angled cut)."""
        r = bmesh.ops.create_cone(
            self.bm,
            cap_ends=False,
            cap_tris=False,
            segments=segments,
            radius1=r0,
            radius2=r1,
            depth=depth,
            matrix=self._matrix(loc, (0, 0, 0), scale),
        )
        verts = set(r["verts"])
        for v in verts:
            if v.co.z < loc[2]:
                v.co.z -= bottom_tilt * (v.co.y - loc[1])
        faces = {f for v in verts for f in v.link_faces}
        if open_front_y is not None:
            cut = [f for f in faces if f.calc_center_median().y - loc[1] > open_front_y]
            bmesh.ops.delete(self.bm, geom=cut, context="FACES")
            faces = {f for f in faces if f.is_valid}
        r = bmesh.ops.solidify(self.bm, geom=list(faces), thickness=thickness)
        self._tag([v for f in r["geom"] if isinstance(f, bmesh.types.BMFace) for v in f.verts] +
                  [v for f in faces for v in f.verts], mat)

    def rounded_box(self, size, loc, radius, rot=(0, 0, 0), mat=BODY, segments=3):
        """Box with rounded edges and flat sides (a hand, a shoe), unlike a subdivided box which turns
        into a blob."""
        existing = set(self.bm.verts)
        r = bmesh.ops.create_cube(self.bm, size=1.0, matrix=self._matrix(loc, rot, size))
        edges = list({e for v in r["verts"] for e in v.link_edges})
        bmesh.ops.bevel(self.bm, geom=edges, offset=radius, segments=segments, profile=0.5, affect="EDGES",
                        clamp_overlap=True)
        self._tag([v for v in self.bm.verts if v not in existing], mat)

    def blade(self, p0, p1, width, thickness, mat="steel"):
        """Flat box from p0 to p1: a knife blade, flat sides facing +-X."""
        a, b = Vector(p0), Vector(p1)
        d = b - a
        rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
        m = Matrix.Translation((a + b) / 2) @ rot @ Matrix.Diagonal(Vector((thickness, width, d.length, 1.0)))
        r = bmesh.ops.create_cube(self.bm, size=1.0, matrix=m)
        self._tag(r["verts"], mat)

    def knife_blade(self, base, tip, edge_dir, width, thickness, mat="steel"):
        """Single-edged blade from base to tip. edge_dir points to the cutting edge; the spine is opposite.
        The edge is ground thin, the tip is a clipped point."""
        a, b = Vector(base), Vector(tip)
        along = (b - a)
        length = along.length
        along.normalize()
        side = Vector(edge_dir) - along * Vector(edge_dir).dot(along)
        side.normalize()
        flat = along.cross(side)
        # Profile (u along the blade, v towards the edge) and half-thickness at each profile point.
        profile = [(0.0, -0.5, 1.0), (0.0, 0.5, 0.25), (0.72, 0.5, 0.25), (1.0, 0.0, 0.2),
                   (0.82, -0.5, 1.0)]
        top, bottom = [], []
        for u, v, t in profile:
            p = a + along * (u * length) + side * (v * width)
            top.append(self.bm.verts.new(p + flat * (thickness * 0.5 * t)))
            bottom.append(self.bm.verts.new(p - flat * (thickness * 0.5 * t)))
        faces = [self.bm.faces.new(top), self.bm.faces.new(list(reversed(bottom)))]
        n = len(profile)
        for i in range(n):
            j = (i + 1) % n
            faces.append(self.bm.faces.new([top[i], bottom[i], bottom[j], top[j]]))
        self._tag(top + bottom, mat)

    def rock(self, radii, loc, rot=(0, 0, 0), mat="stone", seed=0, cuts=5, rough=0.08, moss=None, detail=2,
             regions=None, matrix=None):
        """Chipped boulder: a lumpy ellipsoid with `cuts` flat facets sliced off it at random, so it has
        both rounded sides and hard cleaved faces. Faces pointing up more than `moss` (the z of the
        normal, e.g. 0.55) are grown over with moss; None keeps it bare. regions(local, normal) -> material
        name or None paints bold patches: local is the face centre on the unit rock (-1..1 on each axis,
        before it is sized and placed), normal the face's normal once placed. matrix places it instead of
        radii, loc and rot (see rock_between)."""
        existing = set(self.bm.faces)
        r = bmesh.ops.create_icosphere(self.bm, subdivisions=detail, radius=1.0)
        verts = r["verts"]
        offset = Vector((seed * 3.7, seed * 1.3, seed * 5.1))
        for v in verts:
            v.co *= 1.0 + rough * noise.noise(v.co * 1.7 + offset)
        for i in range(cuts):  # slice planes: points beyond a plane are pushed back onto it
            n = Vector((math.sin(seed * 12.9 + i * 2.3), math.cos(seed * 7.7 + i * 3.1),
                        math.sin(seed * 3.3 + i * 5.7)))
            n.normalize()
            depth = 0.72 + 0.12 * math.sin(seed * 2.1 + i * 1.7)
            for v in verts:
                d = v.co.dot(n)
                if d > depth:
                    v.co -= n * (d - depth)
        new_faces = set(self.bm.faces) - existing
        local = {f: f.calc_center_median() for f in new_faces}
        m = matrix if matrix is not None else self._matrix(loc, rot, radii)
        for v in verts:
            v.co = m @ v.co
        self._tag(verts, mat)
        for f in new_faces:
            f.normal_update()
            name = regions(local[f], f.normal) if regions else None
            if name is None and moss is not None and \
                    f.normal.z > moss + 0.1 * noise.noise(f.calc_center_median() * 4.0 + offset):
                name = "moss"
            if name:
                f.material_index = self._index(name, mat)

    def rock_between(self, p0, p1, radius, mat="stone", seed=0, cuts=4, regions=None, detail=2):
        """A rock stretched from p0 to p1, `radius` thick: a chunky segment of a leg or an arm."""
        a, b = Vector(p0), Vector(p1)
        d = b - a
        hint = (0, 0, 1) if abs(d.normalized().z) < 0.9 else (1, 0, 0)
        m = frame((a + b) / 2, d, hint) @ Matrix.Diagonal(Vector((radius, radius, d.length / 2 * 1.08, 1.0)))
        self.rock(None, None, mat=mat, seed=seed, cuts=cuts, regions=regions, matrix=m, detail=detail)

    def surface(self, point, nu, nv, thickness, mat=BODY, mat_at=None):
        """Thin curved sheet (a petal, a leaf, a wing): point(u, v) -> position for u in -1..1 across and
        v in 0..1 along, made `thickness` thick. mat_at(u, v) -> material name or None picks another
        material for some faces (a burning rim)."""
        grid = [[self.bm.verts.new(point(-1 + 2 * i / nu, j / nv)) for i in range(nu + 1)] for j in range(nv + 1)]
        faces = []
        for j in range(nv):
            for i in range(nu):
                f = self.bm.faces.new([grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]])
                f.material_index = self._index(mat_at(-1 + 2 * (i + 0.5) / nu, (j + 0.5) / nv) if mat_at else None, mat)
                faces.append(f)
        r = bmesh.ops.solidify(self.bm, geom=faces, thickness=thickness)
        new = [f for f in r["geom"] if isinstance(f, bmesh.types.BMFace)]
        for f in faces + new:
            f.smooth = True

    def _index(self, name, default):
        name = name or default
        if name not in self.materials:
            self.materials.append(name)
        return self.materials.index(name)

    def mirror_x(self, fn):
        """Calls fn(side) for side = -1 and 1: builds a symmetric pair of parts."""
        for s in (-1, 1):
            fn(s)


# ---------------------------------------------------------------- sculpt elements
# Metaball elements for Model.sculpt, sized by the surface a lone element would have (in metres).
# Elements that overlap melt together and grow a little where they meet.

META_SURFACE = 0.575  # surface radius of a lone metaball of radius 1 (stiffness 2, threshold 0.6)


def ball(loc, r, neg=False):
    return ("BALL", Vector(loc), (r, r, r), Quaternion(), 0.0, neg)


def ellipsoid(loc, radii, rot=(0, 0, 0), neg=False):
    """Ellipsoid with radii along its own axes, turned by rot (degrees, XYZ)."""
    return ("ELLIPSOID", Vector(loc), tuple(radii), Euler([math.radians(a) for a in rot]).to_quaternion(), 0.0, neg)


def capsule(p0, p1, r, neg=False):
    """Round-ended cylinder of radius r from p0 to p1."""
    a, b = Vector(p0), Vector(p1)
    d = b - a
    rot = Vector((1, 0, 0)).rotation_difference(d.normalized())
    return ("CAPSULE", (a + b) / 2, (r, r, r), rot, d.length / 2, neg)


def muscle(p0, p1, rx, ry, offset=(0, 0, 0), side=(1, 0, 0)):
    """Ellipsoid stretched from p0 to p1 (moved by offset): rx across the limb towards `side`, ry across
    the other way. A biceps, a calf, a thigh."""
    a, b = Vector(p0) + Vector(offset), Vector(p1) + Vector(offset)
    z = (b - a).normalized()
    x = Vector(side)
    x = (x - z * x.dot(z)).normalized()
    y = z.cross(x)
    basis = Matrix((x, y, z)).transposed()
    return ("ELLIPSOID", (a + b) / 2, (rx, ry, (b - a).length / 2), basis.to_quaternion(), 0.0, False)


def lerp(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def frame(origin, z_axis, x_hint):
    """4x4 Matrix with its origin at `origin`, Z along z_axis and X as close to x_hint as it can be."""
    z = Vector(z_axis).normalized()
    x = Vector(x_hint)
    x = (x - z * x.dot(z)).normalized()
    y = z.cross(x)
    m = Matrix((x, y, z)).transposed().to_4x4()
    m.translation = Vector(origin)
    return m


def about(pivot, rotation):
    """A rotation (3x3 Matrix) about a pivot point, as a 4x4 Matrix."""
    p = Matrix.Translation(Vector(pivot))
    return p @ rotation.to_4x4() @ p.inverted()


# ---------------------------------------------------------------- models


def _chain(points, radii, start=0):
    """Edges joining consecutive points of a chain, numbered from start."""
    return [(start + i, start + i + 1) for i in range(len(points) - 1)]


def player():
    """The hero: a wiry brawler in baggy blue jeans and a dirty white tank top, bob haircut, glasses, a
    big combat knife in each fist, reverse grip, with armour scavenged from the fight: a layered pauldron
    on the leading shoulder held by a strap across the chest, a bracer on the guard arm, knee pads.

    Stylised for a toon-shaded game seen from behind the shoulder: big readable masses (trapezius,
    deltoids, V-shaped back, heavy forearms and fists, a big head, chunky sneakers), dark armour with
    glowing trims in the player's colour. Built in a fighting stance: knees bent, left foot and left
    shoulder forward, the left fist up in a guard, the right one low and ready.
    Anatomy is sculpted from metaballs; hair locks, glasses, armour and knives are hard faceted parts."""
    m = Model("player")
    m.ao = 0.6
    hard = m.smooth_group(0)  # posed hard parts (armour, knives, shoes) built straight in place

    # ------------------------------------------------------------ pose
    DROP = 0.08  # the pelvis sinks this much: bent knees
    LEAN, TWIST = -10.0, -15.0  # degrees: chest forward, left shoulder forward
    torso_pose = Matrix.Translation((0, 0, -DROP)) @ about(
        (0, 0, 0.98), Euler((math.radians(LEAN), 0, math.radians(TWIST)), "ZYX").to_matrix())
    # The head turns back towards where the body goes and lifts against the lean.
    head_pose = torso_pose @ about((0, 0.02, 1.55), Euler((math.radians(9), 0, math.radians(12)), "ZYX").to_matrix())

    # Legs: hip, knee, ankle and the foot's turn outwards (degrees), per side (-1 = left, 1 = right).
    LEGS = {
        -1: ((-0.095, 0.0, 0.88 - DROP), (-0.17, 0.2, 0.45), (-0.2, 0.13, 0.12), 15.0),
        1: ((0.095, 0.0, 0.88 - DROP), (0.19, -0.03, 0.43), (0.215, -0.17, 0.12), 35.0),
    }

    # ------------------------------------------------------------ torso, in its rest pose (posed by xform)
    NECK_FRONT = [(0.0, 1.36), (0.04, 1.372), (0.07, 1.405), (0.088, 1.47)]  # (|x|, z): U-scoop
    NECK_BACK = [(0.0, 1.43), (0.06, 1.442), (0.088, 1.47)]
    ARMHOLE = ((1.47, 0.12), (1.3, 0.19))  # (z, |x|): from the strap's outer edge down to under the arm
    TANK_HEM = 0.97
    STRAP = ((-0.16, 1.5), (0.15, 0.98), 0.04)  # leather strap over the left shoulder: (x, z) ends, width

    torso = [
        capsule((0, 0.0, 1.46), (0, 0.018, 1.6), 0.062),  # neck
        ellipsoid((0, -0.005, 1.33), (0.168, 0.1, 0.14)),  # ribcage
        ellipsoid((0, -0.055, 1.37), (0.13, 0.06, 0.095)),  # shoulder blades
        ellipsoid((0, 0.02, 1.15), (0.12, 0.085, 0.12)),  # belly
        ellipsoid((0, 0.0, 1.02), (0.13, 0.092, 0.08)),  # waist, into the jeans
    ]
    for s in (-1, 1):
        torso += [
            ellipsoid((s * 0.085, -0.015, 1.455), (0.095, 0.06, 0.042), rot=(0, s * -24, 0)),  # trapezius
            ellipsoid((s * 0.07, 0.045, 1.36), (0.085, 0.04, 0.05), rot=(0, s * 10, s * -8)),  # pectoral
            ellipsoid((s * 0.115, -0.03, 1.25), (0.07, 0.068, 0.13), rot=(0, s * 12, 0)),  # latissimus
        ]

    def neckline(ax, front):
        pts = NECK_FRONT if front else NECK_BACK
        for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
            if ax <= x1:
                return z0 + (z1 - z0) * (ax - x0) / (x1 - x0)
        return pts[-1][1]

    def in_tank(co):
        ax = abs(co.x)
        (az0, ax0), (az1, ax1) = ARMHOLE
        armhole = ax1 if co.z <= az1 else ax0 if co.z >= az0 else ax1 + (ax0 - ax1) * (co.z - az1) / (az0 - az1)
        if co.z < TANK_HEM - 0.05 or co.z > 1.52 or ax > armhole:
            return False
        return co.z <= neckline(ax, co.y > 0) or ax > 0.088  # body, or strap outside the neckline

    (sx0, sz0), (sx1, sz1), sw = STRAP
    strap_n = Vector((-(sz1 - sz0), 0.0, sx1 - sx0)).normalized()  # across the strap, in the x-z plane

    def on_strap(co):
        d = (co.x - sx0) * strap_n.x + (co.z - sz0) * strap_n.z
        return abs(d) < sw / 2 and co.z > TANK_HEM - 0.02

    STAINS = [(-0.07, 1, 1.1, 0.06, 0.85), (0.08, 1, 1.26, 0.04, 0.7), (0.02, 1, 1.17, 0.03, 0.5),
              (0.1, 1, 1.02, 0.04, 0.7), (0.05, -1, 1.22, 0.07, 0.8), (-0.09, -1, 1.32, 0.045, 0.65),
              (-0.03, -1, 1.05, 0.05, 0.7)]

    def torso_paint(co):
        if on_strap(co):
            d = (co.x - sx0) * strap_n.x + (co.z - sz0) * strap_n.z
            edge = _smoothstep(sw / 2, sw / 2 - 0.008, abs(d))  # darker stitched edges
            return _mix((0.55, 0.5, 0.45), (1.0, 1.0, 1.0), edge)
        if not in_tank(co):
            return _skin_tone(co)
        side = 1 if co.y > 0 else -1
        stain = 0.0
        for x, sd, z, r, strength in STAINS:
            if sd == side:
                d = math.hypot(co.x - x, co.z - z) + 0.018 * _fbm(co, 28)
                stain = max(stain, strength * _smoothstep(r, r * 0.35, d))
        stain = max(stain, 0.45 * _smoothstep(TANK_HEM + 0.08, TANK_HEM, co.z))
        return _mix((0.98, 0.96, 0.92), (0.48, 0.38, 0.25), min(1.0, stain + 0.05))

    cuts = [("y", 0.0), ("x", -0.088), ("x", 0.088)]
    for line in (NECK_FRONT, NECK_BACK):
        for (x0, z0), (x1, z1) in zip(line, line[1:]):
            for sx in (-1, 1):
                cuts.append(((-(z1 - z0) * sx, 0.0, (x1 - x0)), (sx * x0, 0.0, z0)))
    (az0, ax0), (az1, ax1) = ARMHOLE
    for sx in (-1, 1):
        cuts.append(((sx * (az0 - az1), 0.0, (ax1 - ax0)), (sx * ax0, 0.0, az0)))  # armhole diagonal
        cuts.append(("x", sx * ax0))
    for off in (-sw / 2, sw / 2):  # the strap's edges
        cuts.append((tuple(strap_n), (sx0 + strap_n.x * off, 0.0, sz0 + strap_n.z * off)))

    def torso_regions(co):
        if on_strap(co):
            return "belt"
        return "tank" if in_tank(co) else None

    m.sculpt(torso, "skin", faces=5500, paint=torso_paint, cuts=cuts, regions=torso_regions, xform=torso_pose)

    # ------------------------------------------------------------ arms and fists, posed
    def posed(p):
        return torso_pose @ Vector(p)

    ARMS = {}
    for s in (-1, 1):
        sh = posed((s * 0.215, -0.01, 1.43))
        if s < 0:  # guard: elbow down and forward, fist up in front of the chest
            el = sh + Vector((-0.06, 0.12, -0.22))
            wr = el + Vector((0.07, 0.2, 0.07))
        else:  # ready: low, by the hip, a little forward
            el = sh + Vector((0.05, -0.08, -0.25))
            wr = el + Vector((0.02, 0.1, -0.2))
        a = (wr - el).normalized()  # along the forearm, towards the knuckles
        g = Vector((0, 0, -1)) - a * a.dot(Vector((0, 0, -1)))  # grip axis: thumb up, blade out below
        g.normalize()
        n = g.cross(a)  # across the fist
        if n.x * s < 0:
            n = -n  # outwards, away from the body
        fist = wr + a * 0.06
        ARMS[s] = (sh, el, wr, a, g, n, fist)

    arms = []
    for s, (sh, el, wr, a, g, n, fist) in ARMS.items():
        up = (sh - el).normalized()
        arms += [
            ellipsoid(sh + Vector((0, 0.002, -0.005)), (0.066, 0.07, 0.06), rot=(0, s * -28, 0)),  # deltoid
            muscle(sh + up * 0.02, sh - up * 0.1 + Vector((s * 0.03, 0, 0)), 0.05, 0.06),  # into the arm
            capsule(sh, el, 0.036),
            muscle(lerp(sh, el, 0.3), lerp(sh, el, 0.85), 0.04, 0.045, offset=(0, 0.016, 0)),  # biceps
            muscle(lerp(sh, el, 0.2), lerp(sh, el, 0.8), 0.042, 0.042, offset=(0, -0.02, 0)),  # triceps
            ball(el, 0.037),
            capsule(el, wr, 0.033),
            muscle(lerp(el, wr, 0.02), lerp(el, wr, 0.62), 0.058, 0.05, side=tuple(n)),  # forearm
            ball(wr, 0.034),
            # Fist round the grip: knuckles ahead along the forearm, fingers curled, thumb on the pommel.
            muscle(fist - a * 0.045, fist + a * 0.05, 0.048, 0.06, side=tuple(n)),
            ellipsoid(fist + a * 0.03 - n * 0.018, (0.035, 0.035, 0.035)),  # curled fingers, palm side
            muscle(fist - a * 0.03 - g * 0.035 - n * 0.02, fist + a * 0.015 - g * 0.06 - n * 0.02, 0.019, 0.019),
        ]
        for i in range(4):
            arms.append(ball(fist + a * 0.05 + n * 0.012 + g * (-0.034 + i * 0.023), 0.019))  # knuckles

    def forearm_t(co, s):
        sh, el, wr, a, g, n, fist = ARMS[s]
        d = wr - el
        return (Vector(co) - el).dot(d) / d.length_squared

    def on_tape(co):  # the right forearm is taped from the wrist halfway up
        if co.x < 0.15:
            return False
        t = forearm_t(co, 1)
        return 0.55 < t < 1.08

    def arm_paint(co):
        if not on_tape(co):
            return _skin_tone(co)
        sh, el, wr, a, g, n, fist = ARMS[1]
        t = forearm_t(co, 1)
        axis = el + (wr - el) * t
        r = Vector(co) - axis
        angle = math.atan2(r.dot(g), r.dot(n)) / (2 * math.pi)
        band = (t * 9 + angle) % 1.0  # spiral turns of the tape
        edge = _smoothstep(0.0, 0.12, band) * _smoothstep(1.0, 0.85, band)
        grime = 0.25 * _smoothstep(0.1, -0.1, _fbm(co, 20)) + 0.25 * _smoothstep(0.7, 0.55, t)
        tone = (0.55 + 0.45 * edge) * (1 - grime)
        return (tone, tone * 0.97, tone * 0.9)

    sh, el, wr = ARMS[1][:3]
    d = (wr - el).normalized()
    arm_cuts = [(tuple(d), tuple(el + (wr - el) * t)) for t in (0.55, 1.08)]
    m.sculpt(arms, "skin", faces=5500, paint=arm_paint, cuts=arm_cuts,
             regions=lambda co: "wrap" if on_tape(co) else None)

    # ------------------------------------------------------------ jeans, posed legs
    BELT = (0.985 - DROP, 1.03 - DROP)
    jeans = [
        ellipsoid((0, -0.005, 1.0 - DROP), (0.155, 0.108, 0.075)),  # waistband
        ellipsoid((0, -0.01, 0.91 - DROP), (0.152, 0.11, 0.09)),  # hips
    ]
    for s, (hip, knee, ankle, turn) in LEGS.items():
        hip, knee, ankle = Vector(hip), Vector(knee), Vector(ankle)
        front = ((knee - hip).normalized() - (ankle - knee).normalized()).normalized()  # the knee's point
        jeans += [
            ellipsoid((s * 0.07, -0.06, 0.87 - DROP), (0.085, 0.075, 0.09)),  # seat
            muscle(hip, knee, 0.09, 0.096),  # thigh, loose
            ball(knee, 0.078),
            muscle(knee, ankle + Vector((0, 0, 0.06)), 0.08, 0.082),  # shin, the cloth hangs straight
            ellipsoid(knee + (ankle - knee) * 0.35 - front * 0.025, (0.078, 0.078, 0.1)),  # calf
            ellipsoid(ankle + Vector((0, 0.01, 0.05)), (0.094, 0.102, 0.06)),  # hem, bunched over the shoe
        ]

    def jeans_paint(co):
        if BELT[0] < co.z < BELT[1]:
            return (1.0, 1.0, 1.0)
        fade = _smoothstep(0.02, 0.1, co.y) * max(0.0, 1 - abs(co.z - 0.55) / 0.3) + 0.25 * _fbm(co, 9)
        tone = 0.5 + 0.5 * max(0.0, min(1.0, fade))
        tone *= 1 - 0.45 * _smoothstep(0.22, 0.1, co.z)  # dirty hem
        return (tone, tone, tone * 0.97)

    m.sculpt(jeans, "jeans", faces=4500, paint=jeans_paint, cuts=[("z", BELT[0]), ("z", BELT[1])],
             regions=lambda co: "belt" if BELT[0] < co.z < BELT[1] else None)
    hard.rounded_box((0.07, 0.02, 0.042), (0, 0.112, sum(BELT) / 2), 0.006, mat="steel")  # buckle

    # ------------------------------------------------------------ knee pads: scavenged plates
    for s, (hip, knee, ankle, turn) in LEGS.items():
        hip, knee, ankle = Vector(hip), Vector(knee), Vector(ankle)
        front = ((knee - hip).normalized() - (ankle - knee).normalized()).normalized()
        f = frame(knee, hip - ankle, front)
        hard.curved_plate(f, 0.088, 150, -0.075, 0.075, 0.012, segments=8, bulge=0.014)
        hard.curved_plate(f, 0.105, 90, -0.006, 0.006, 0.006, mat=NEON, segments=6)  # glowing seam
        hard.dome(f, (0.1, 0, 0.0), (0.012, 0.012, 0.012), mat="steel", detail=1)  # rivet

    # ------------------------------------------------------------ sneakers: chunky, white sole, turned out
    shoes = []
    for s, (hip, knee, ankle, turn) in LEGS.items():
        yaw = -s * turn  # toes outwards
        rot = Matrix.Rotation(math.radians(yaw), 4, "Z")
        base = Matrix.Translation((ankle[0], ankle[1] - 0.02, 0.0)) @ rot

        def at(p):
            return base @ Vector(p)

        shoes += [
            ellipsoid(at((0, 0.12, 0.07)), (0.066, 0.11, 0.05), rot=(0, 0, yaw)),  # toe box
            ellipsoid(at((0, -0.01, 0.09)), (0.066, 0.09, 0.065), rot=(0, 0, yaw)),  # heel and collar
            ellipsoid(at((0, 0.05, 0.1)), (0.05, 0.06, 0.04), rot=(-20, 0, yaw)),  # tongue under the laces
        ]
        hard.rounded_box((0.14, 0.35, 0.045), tuple(at((0, 0.06, 0.0225))), 0.016, rot=(0, 0, yaw), mat="sole")
        for i, y in enumerate((0.05, 0.085, 0.12)):
            hard.box((0.07 - i * 0.008, 0.014, 0.01), tuple(at((0, y, 0.14 - i * 0.02))), rot=(-25, 0, yaw),
                     mat="sole")
    m.sculpt(shoes, "shoe", faces=1800)

    # ------------------------------------------------------------ pauldron on the left shoulder
    sh, el = ARMS[-1][0], ARMS[-1][1]
    f = frame(sh + (sh - el).normalized() * 0.02, sh - el, Vector((-1.0, 0.0, 0.5)))  # Z up the arm, X out
    hard.dome(f, (0.025, 0.0, 0.03), (0.125, 0.12, 0.075), detail=2)  # big cap over the shoulder
    hard.curved_plate(f, 0.128, 190, -0.012, 0.0, 0.008, mat=NEON, segments=12)  # glowing rim of the cap
    for i in range(3):  # layered plates down the upper arm, each flaring out over the next
        z0 = -0.03 - i * 0.05
        hard.curved_plate(f, 0.108 + i * 0.008, 200, z0 - 0.06, z0 + 0.02, 0.014, segments=12, flare=0.03)
    hard.curved_plate(f, 0.158, 180, -0.196, -0.186, 0.006, mat=NEON, segments=12)  # lowest plate's edge
    for z in (-0.02, -0.07):  # rivets
        hard.dome(f, (0.115, 0.0, z), (0.011, 0.011, 0.011), mat="steel", detail=1)

    # ------------------------------------------------------------ bracer on the left (guard) forearm
    sh, el, wr = ARMS[-1][:3]
    d = wr - el
    f = frame(el, d, Vector((-1.0, 0.0, 0.0)))
    L = d.length
    hard.curved_plate(f, 0.05, 290, 0.42 * L, 0.95 * L, 0.01, segments=12, flare=0.014)
    hard.curved_plate(f, 0.054, 290, 0.9 * L, 0.92 * L, 0.005, mat=NEON, segments=12)

    # ------------------------------------------------------------ knives, reverse grip
    for s, (sh, el, wr, a, g, n, fist) in ARMS.items():
        hard.limb(tuple(fist - g * 0.075), tuple(fist + g * 0.068), 0.019, 0.019, mat="grip", segments=8)
        hard.dome(frame(fist - g * 0.08, g, a), (0, 0, 0), (0.02, 0.02, 0.012), mat="grip", detail=1)  # pommel
        guard = fist + g * 0.072
        hard.dome(frame(guard, g, n), (0, 0, 0), (0.055, 0.016, 0.01), mat="steel", detail=1)  # guard
        base = guard + g * 0.008
        tip = base + g * 0.36 - a * 0.08
        edge = n  # the edge faces outwards: from behind, the flat of the blade faces the camera
        hard.knife_blade(tuple(base), tuple(tip), tuple(edge), 0.07, 0.014)
        along = (tip - base).normalized()
        side = (edge - along * edge.dot(along)).normalized()
        e0 = base + side * 0.036
        e1 = base + along * (0.72 * (tip - base).length) + side * 0.036
        hard.limb(tuple(e0), tuple(e1), 0.0035, 0.0035, mat=NEON, segments=4)
        hard.limb(tuple(e1), tuple(tip + along * 0.004), 0.0035, 0.0015, mat=NEON, segments=4)

    # ------------------------------------------------------------ head, built upright and natural size
    # Scaled up round the chin (a big head reads better from the camera), then turned with the body.
    HEAD_PIVOT, HEAD_SCALE = (0, 0.03, 1.55), 1.12
    head_xform = head_pose @ Matrix.Translation(Vector(HEAD_PIVOT)) @ Matrix.Scale(HEAD_SCALE, 4) \
        @ Matrix.Translation(-Vector(HEAD_PIVOT))
    hd = m.smooth_group(0)  # the head's hard parts, posed together at the end
    head = [
        ellipsoid((0, -0.008, 1.68), (0.097, 0.11, 0.1)),  # skull
        ellipsoid((0, 0.03, 1.605), (0.082, 0.08, 0.07)),  # face
        ellipsoid((0, 0.08, 1.665), (0.07, 0.026, 0.018)),  # brow ridge
        ellipsoid((0, 0.085, 1.555), (0.034, 0.026, 0.024)),  # chin
        capsule((0, 0.112, 1.655), (0, 0.128, 1.612), 0.012),  # nose bridge
        ball((0, 0.124, 1.608), 0.017),  # nose tip
    ]
    for s in (-1, 1):
        head += [
            ellipsoid((s * 0.05, 0.035, 1.57), (0.042, 0.055, 0.032), rot=(0, 0, s * 20)),  # jaw
            ellipsoid((s * 0.056, 0.07, 1.625), (0.028, 0.024, 0.018)),  # cheekbone
            ellipsoid((s * 0.098, 0.0, 1.63), (0.014, 0.024, 0.034)),  # ear
        ]
    m.sculpt(head, "skin", faces=2400, paint=_skin_tone, xform=head_xform)
    hd.rounded_box((0.044, 0.012, 0.009), (0.005, 0.104, 1.574), 0.003, rot=(0, -8, 0), mat="lips")
    for s in (-1, 1):  # heavy brows, angled down to the nose: a scowl above the glasses
        hd.box((0.052, 0.016, 0.015), (s * 0.044, 0.104, 1.677), rot=(0, -s * 20, 0), mat="hair")
    for s in (-1, 1):  # glasses: thick square frames, dark lenses
        hd.rounded_box((0.068, 0.012, 0.046), (s * 0.042, 0.118, 1.638), 0.006, mat="frame")
        hd.box((0.056, 0.014, 0.034), (s * 0.042, 0.119, 1.638), mat="lens")
        hd.box((0.008, 0.11, 0.01), (s * 0.08, 0.06, 1.648), mat="frame")  # temple
    hd.box((0.022, 0.01, 0.01), (0, 0.12, 1.648), mat="frame")  # bridge

    # Hair: a heavy angled bob with painted strands and chunky locks round the edge of the cut.
    hair = [
        ellipsoid((0, -0.012, 1.705), (0.112, 0.124, 0.092)),  # crown
        ellipsoid((0, -0.06, 1.63), (0.1, 0.07, 0.1)),  # back of the bob
        ellipsoid((0.02, 0.07, 1.735), (0.095, 0.05, 0.035), rot=(14, 0, -10)),  # fringe, swept to one side
        ellipsoid((0, 0.17, 1.6), (0.09, 0.085, 0.1), neg=True),  # keep the face clear
    ]
    for s in (-1, 1):
        hair.append(ellipsoid((s * 0.088, 0.0, 1.635), (0.04, 0.09, 0.085)))  # sides, down to the jaw
    for i in range(7):  # the cut flares out a little round the back
        a = math.radians(-90 + i * 30)
        hair.append(ellipsoid((math.sin(a) * 0.085, -math.cos(a) * 0.075 - 0.01, 1.6), (0.045, 0.045, 0.04)))

    def hair_paint(co):
        """Hand-painted strands: dark grooves between them and a sheen band round the crown."""
        a = math.atan2(co.x, -(co.y + 0.012)) / (2 * math.pi)
        k = a * 18 + 0.5 * _fbm(co, 14) + 2 * co.z
        stripe = 0.5 + 0.5 * math.cos(2 * math.pi * k)
        sheen = _smoothstep(1.66, 1.73, co.z) * _smoothstep(1.83, 1.76, co.z)
        tone = (0.3 + 0.7 * stripe) * (1 + 1.2 * sheen * stripe)
        return (tone, tone * 0.95, tone * 0.9)

    # Painted at the scaled size (the numbers above are for it), posed after.
    m.sculpt(_scaled(hair, HEAD_PIVOT, HEAD_SCALE), "hair", faces=2600, paint=hair_paint, xform=head_pose)
    for i in range(13):
        a = math.radians(-120 + i * 20)  # 0 = straight back
        dx, dy = math.sin(a), -math.cos(a)
        front = max(0.0, -dy)  # the cut is longer by the face (angled bob)
        r0 = 0.108
        tip_z = 1.535 - 0.035 * front + 0.012 * (i % 2)
        hd.spike((dx * r0, dy * r0 - 0.012, 1.66 - 0.01 * front),
                 (dx * (r0 + 0.022), dy * (r0 + 0.02) - 0.012, tip_z), 0.065, 0.03)
    for i, (x, y) in enumerate(((-0.06, 0.07), (-0.02, 0.09), (0.03, 0.095))):  # fringe ends over the brow
        hd.spike((x + 0.03, y - 0.03, 1.76), (x - 0.02, y + 0.03, 1.69 - 0.006 * i), 0.05, 0.025)
    bmesh.ops.transform(hd.bm, verts=hd.bm.verts, matrix=head_xform)

    return m


def _skin_tone(co):
    """Warmer, redder knuckles, elbows and face; a touch darker low down."""
    t = 0.9 + 0.1 * _smoothstep(0.85, 1.6, co.z) + 0.03 * _fbm(co, 14)
    return (t * 1.02, t * 0.97, t * 0.95)


def _scaled(elements, pivot, k):
    """Sculpt elements scaled by k round a pivot."""
    c = Vector(pivot)
    return [(kind, c + (loc - c) * k, tuple(r * k for r in radii), rot, half * k, neg)
            for kind, loc, radii, rot, half, neg in elements]


# ---------------------------------------------------------------- fauna of the worlds
# Ordinary wildlife of the planets: natural colours, chunky readable silhouettes, few glowing details.


def wisp():
    """Fire wisp: a living clot of fire. A lumpy glowing ball, hottest in the face, with flames streaming up
    and back off its crown and a tail dripping sparks; a dark angry face with an open mouth it spits
    balls of itself from. Flies; the lowest spark of its tail sits on the origin."""
    m = Model("wisp")

    def heat(c):  # bright face, orange body, deep red tips of the flames
        if c.z > 0.98 or c.z < 0.24 or (abs(c.x) > 0.24 and c.z > 0.85):
            return "ember"
        if c.y > 0.06 and 0.36 < c.z < 0.78:
            return "flame_core"
        return None

    m.sculpt([
        ball((0, 0, 0.55), 0.23),  # the clot
        ball((0.1, 0.06, 0.6), 0.15),
        ball((-0.1, 0.06, 0.6), 0.15),
        ball((0, -0.08, 0.68), 0.17),
        ball((0.09, -0.04, 0.44), 0.13),
        ball((-0.1, -0.03, 0.45), 0.13),
        capsule((0, -0.05, 0.72), (0, -0.2, 1.0), 0.1),  # flames off the crown, swept back
        capsule((0, -0.2, 1.0), (0, -0.36, 1.16), 0.045),
        capsule((0.12, -0.03, 0.7), (0.22, -0.18, 0.92), 0.07),
        ball((0.28, -0.28, 1.0), 0.03),
        capsule((-0.12, -0.03, 0.7), (-0.22, -0.18, 0.92), 0.07),
        ball((-0.28, -0.28, 1.0), 0.03),
        capsule((0.05, 0.08, 0.74), (0.07, 0.02, 0.9), 0.045),
        capsule((0, -0.06, 0.4), (0, -0.17, 0.2), 0.08),  # tail
        ball((0, -0.22, 0.1), 0.03),
    ], "flame", faces=1600, regions=heat)

    def eye(s):  # dark slanted eyes: an angry look
        m.blob((0.085, 0.035, 0.055), (s * 0.09, 0.21, 0.62), rot=(0, -s * 25, s * 28), mat="coal")

    m.mirror_x(eye)
    m.blob((0.09, 0.035, 0.05), (0, 0.23, 0.48), rot=(-10, 0, 0), mat="coal")  # mouth

    for loc, r in (((0.0, -0.26, 0.05), 0.022), ((0.05, -0.2, 0.0 + 0.016), 0.016), ((-0.05, -0.12, 0.13), 0.018),
                   ((0.2, 0.05, 0.3), 0.02), ((-0.24, 0.0, 0.72), 0.018)):
        m.blob((r, r, r), loc, mat="flame_core", detail=1)  # sparks
    return m


def spider():
    """Hunting spider, chunky like a tarantula and cut from facets like the golem: a big abdomen with two
    bright bands down its back, thick jointed legs with bright knees, bristles, a cluster of red eyes and
    pale fangs. Low and wide, so it runs across floors, walls and ceilings alike."""
    m = Model("spider")
    m.ao = 0.45
    m.ao_distance = 0.15
    thorax = Vector((0.0, 0.1, 0.3))

    def bands(c, n):  # two bright bands down the back, a dark stripe between them
        return "mark" if n.z > 0.3 and 0.16 < abs(c.x) < 0.6 and c.z > 0.15 else None

    m.rock((0.36, 0.44, 0.32), (0, -0.52, 0.44), rot=(-10, 0, 0), mat="chitin", seed=40, cuts=5, detail=3,
           regions=bands)  # abdomen
    m.rock((0.1, 0.12, 0.09), (0, -0.13, 0.35), mat="chitin", seed=41, cuts=2)  # waist
    m.rock((0.26, 0.3, 0.16), thorax, mat="chitin", seed=42, cuts=4,
           regions=lambda c, n: "mark" if n.z > 0.5 and abs(c.x) < 0.22 and c.y < 0.3 else None)  # carapace
    m.rock((0.17, 0.15, 0.12), (0, 0.34, 0.37), mat="chitin", seed=43, cuts=3)  # head

    def head(s):
        m.rock((0.075, 0.085, 0.12), (s * 0.07, 0.45, 0.25), rot=(25, 0, 0), mat="chitin", seed=44 + s, cuts=3)
        m.limb((s * 0.07, 0.5, 0.17), (s * 0.04, 0.45, 0.05), 0.03, 0.003, mat="fang", segments=6)
        for loc, r in (((0.05, 0.47, 0.42), 0.042), ((0.105, 0.44, 0.45), 0.027), ((0.06, 0.4, 0.485), 0.026),
                       ((0.145, 0.38, 0.42), 0.022)):
            m.blob((r, r, r), (s * loc[0], loc[1], loc[2]), mat="glint", detail=2)
        # feelers
        m.rock_between((s * 0.09, 0.42, 0.3), (s * 0.16, 0.57, 0.32), 0.045, mat="chitin", seed=47 + s, cuts=2)
        m.limb((s * 0.16, 0.57, 0.32), (s * 0.15, 0.65, 0.14), 0.035, 0.012, mat="chitin", segments=6)
        # bristles along the sides of the abdomen
        for k, t in enumerate((-0.25, -0.5, -0.75)):
            base = Vector((s * 0.3 * math.cos(t * 1.2), -0.52 + 0.4 * t, 0.5 + 0.05 * k))
            tip = base + Vector((s * 0.12, -0.06, 0.07))
            m.limb(base, tip, 0.03, 0.0, mat="chitin", segments=4)

        for i, (angle, reach) in enumerate(((32, 1.1), (66, 1.0), (104, 0.95), (142, 1.1))):
            a = math.radians(angle)
            d = Vector((s * math.sin(a), math.cos(a), 0.0))
            hip = thorax + d * 0.2
            knee = hip + d * 0.3 * reach + Vector((0, 0, 0.3))
            ankle = hip + d * 0.62 * reach
            ankle.z = 0.17
            foot = hip + d * 0.8 * reach
            foot.z = 0.0
            seed = 50 + i * 4 + (s + 1) * 20
            m.rock_between(hip, knee, 0.085, mat="chitin", seed=seed)
            m.rock_between(knee, ankle, 0.068, mat="chitin", seed=seed + 1)
            m.limb(ankle, foot, 0.048, 0.012, mat="chitin", segments=6)
            m.rock((0.092,) * 3, knee, mat="mark", seed=seed + 2, cuts=2, detail=1)
            m.rock((0.066,) * 3, ankle, mat="mark", seed=seed + 3, cuts=2, detail=1)

    m.mirror_x(head)
    return m


def golem():
    """Boulder golem: a fat walking heap of stone. A huge round belly, a small head sunk between the
    shoulders, long arms resting on fists like a gorilla's, moss on everything that faces the sky and pale
    crystals growing out of its back. Its eyes glow amber in the dark."""
    m = Model("golem")
    m.ao = 0.55
    m.ao_distance = 0.3

    def stone_paint(co):
        v = (0.82 + 0.18 * _fbm(co, 2.5)) * (0.7 + 0.3 * _smoothstep(0.0, 1.4, co.z))
        return (v, v * 0.98, v * 0.95)

    m.paint = stone_paint
    m.rock((0.95, 0.85, 0.82), (0, 0, 1.25), seed=1, cuts=6)  # belly
    m.rock((1.05, 0.68, 0.55), (0, -0.02, 1.88), rot=(8, 0, 0), seed=2, moss=0.5)  # shoulders
    m.rock((0.32, 0.3, 0.27), (0, 0.52, 2.06), rot=(-10, 0, 0), seed=3, moss=0.45)  # head
    m.rock((0.3, 0.12, 0.08), (0, 0.76, 2.17), rot=(-15, 0, 0), seed=4, cuts=3)  # brow
    m.rock((0.36, 0.28, 0.3), (0.5, 0.5, 1.55), seed=5, cuts=4)  # lumps on the belly
    m.rock((0.3, 0.25, 0.25), (-0.42, 0.55, 0.85), seed=6, cuts=4)

    def side(s):
        m.blob((0.07, 0.04, 0.035), (s * 0.12, 0.8, 2.07), rot=(0, 0, s * 12), mat="golem_eye")
        m.rock((0.5, 0.46, 0.44), (s * 1.05, 0.0, 1.98), seed=7 + s, moss=0.45)  # shoulder
        m.rock((0.3, 0.3, 0.42), (s * 1.32, 0.05, 1.45), rot=(0, -s * 15, 0), seed=9 + s, cuts=4)  # upper arm
        m.rock((0.4, 0.4, 0.48), (s * 1.42, 0.18, 0.95), rot=(10, -s * 8, 0), seed=11 + s)  # forearm
        m.rock((0.5, 0.48, 0.42), (s * 1.45, 0.3, 0.42), seed=13 + s, moss=0.6)  # fist
        for i in range(3):  # knuckles
            m.rock((0.13, 0.12, 0.12), (s * (1.3 + 0.15 * i), 0.7, 0.2), seed=15 + i + s, cuts=3)
        m.rock((0.4, 0.42, 0.4), (s * 0.5, 0.05, 0.42), seed=19 + s, cuts=4)  # leg
        m.rock((0.42, 0.5, 0.2), (s * 0.52, 0.15, 0.2), seed=21 + s, cuts=4)  # foot
        for x, z, tilt, size in ((0.25, 2.2, 30, 0.55), (0.55, 2.05, 45, 0.4), (0.05, 1.95, 55, 0.35)):
            m.cone(0.1 * size / 0.5, 0.0, size, (s * x, -0.55, z), rot=(tilt, -s * 15, 0), mat="crystal",
                   segments=5)

    m.mirror_x(side)
    m.rock((0.15, 0.13, 0.12), (0.62, 0.15, 2.38), seed=30, cuts=3, moss=0.3)  # pebbles on the shoulders
    m.rock((0.12, 0.12, 0.1), (-0.75, -0.1, 2.36), seed=31, cuts=3, moss=0.3)
    return m


def treant():
    """The Rotten Tree, the first planet's boss: see tools/blender/treant.py."""
    tools = os.path.dirname(os.path.abspath(__file__))
    if tools not in sys.path:
        sys.path.append(tools)
    import treant as boss

    MATERIALS.update(boss.MATERIALS)
    m = Model("treant")
    boss.build(m)
    return m


def _army(name):
    """The natives' army: see tools/blender/army.py."""
    def build():
        tools = os.path.dirname(os.path.abspath(__file__))
        if tools not in sys.path:
            sys.path.append(tools)
        import army

        MATERIALS.update(army.MATERIALS)
        m = Model("army_" + name)
        getattr(army, name)(m)
        return m
    return build


def _camp(name):
    """What stands in a camp: see tools/blender/camps.py."""
    def build():
        tools = os.path.dirname(os.path.abspath(__file__))
        if tools not in sys.path:
            sys.path.insert(0, tools)
        import army
        import camps

        MATERIALS.update(army.MATERIALS)
        MATERIALS.update(camps.MATERIALS)
        m = Model(name)
        getattr(camps, name)(m)
        return m
    return build


def guardian():
    """The Guardian, the third boss: see tools/blender/guardian.py."""
    tools = os.path.dirname(os.path.abspath(__file__))
    if tools not in sys.path:
        sys.path.append(tools)
    import guardian as boss

    MATERIALS.update(boss.MATERIALS)
    m = Model("guardian")
    boss.build(m)
    return m


def keeper():
    """The Keeper of the Drowned Harbour, the second planet's boss: see tools/blender/keeper.py."""
    tools = os.path.dirname(os.path.abspath(__file__))
    if tools not in sys.path:
        sys.path.append(tools)
    import keeper as boss

    MATERIALS.update(boss.MATERIALS)
    m = Model("keeper")
    boss.build(m)
    return m


def pawnbroker():
    """The boss of the mod mods_src/pawnbroker: see tools/blender/pawnbroker.py."""
    tools = os.path.dirname(os.path.abspath(__file__))
    if tools not in sys.path:
        sys.path.append(tools)
    import pawnbroker as boss

    MATERIALS.update(boss.MATERIALS)
    m = Model("pawnbroker")
    boss.build(m)
    return m


def _coast(name):
    """The fauna of the second planet: see tools/blender/coast_fauna.py."""
    def build():
        tools = os.path.dirname(os.path.abspath(__file__))
        if tools not in sys.path:
            sys.path.insert(0, tools)
        import army
        import coast_fauna

        MATERIALS.update(army.MATERIALS)
        MATERIALS.update(coast_fauna.MATERIALS)
        m = Model("coast_" + name)
        getattr(coast_fauna, name)(m)
        return m
    return build


def _creature(module, function, name):
    """A creature of a planet that came later: `function` of tools/blender/<module>.py, which has MATERIALS too."""
    def build():
        tools = os.path.dirname(os.path.abspath(__file__))
        if tools not in sys.path:
            sys.path.insert(0, tools)
        made = importlib.import_module(module)
        MATERIALS.update(made.MATERIALS)
        m = Model(name)
        getattr(made, function)(m)
        return m
    return build


# The planets' creatures (mods/core/creatures.gd): the enemies of one are functions of <planet>_fauna.py, a boss is
# build() of a file of its own.
CREATURES = {
    "hollow": (("hanger", "listener"), "hollow_pillar"),
    "roots": (("shaggy", "imp"), None),
    "salt": (("pincer", "watcher"), "salt_colossus"),
    "storm": (("moth",), "storm_windborne"),
    "fields": (("locust", "cockerel"), "fields_sower"),
    "mire": (("turtle", "fisher"), "mire_hermit"),
    "frozen": (("hammer", "blades"), "frozen_knight"),
}


def _creatures():
    tools = os.path.dirname(os.path.abspath(__file__))
    out = {}
    for planet, (enemies, boss) in CREATURES.items():
        if os.path.exists(os.path.join(tools, planet + "_fauna.py")):
            out.update({"%s_%s" % (planet, e): _creature(planet + "_fauna", e, "%s_%s" % (planet, e)) for e in enemies})
        if boss and os.path.exists(os.path.join(tools, boss + ".py")):
            out[boss] = _creature(boss, "build", boss)
    return out


MODELS = {
    "player": player,
    "wisp": wisp,
    "spider": spider,
    "golem": golem,
    "treant": treant,
    "army_bulwark": _army("bulwark"),
    "army_mortar": _army("mortar"),
    "army_herald": _army("herald"),
    "army_stinger": _army("stinger"),
    "army_beacon": _camp("army_beacon"),
    "nest_heart": _camp("nest_heart"),
    "keeper": keeper,
    "guardian": guardian,
    "pawnbroker": pawnbroker,
    "coast_hopper": _coast("hopper"),
    "coast_grabber": _coast("grabber"),
    "coast_spitter": _coast("spitter"),
    "coast_roe": _coast("roe"),
}
MODELS.update(_creatures())

# ---------------------------------------------------------------- export


def _material(name, color, emission):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    # Preview: multiply by the vertex colours, as the game does.
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    attr = nodes.new("ShaderNodeVertexColor")
    attr.layer_name = COLOR_LAYER
    mix = nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 1.0
    mix.inputs[6].default_value = (*color, 1.0)
    links.new(attr.outputs["Color"], mix.inputs[7])
    links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.9
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*color, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission
    return mat


def _clear_scene():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for mesh in list(bpy.data.meshes):
        bpy.data.meshes.remove(mesh)
    for mat in list(bpy.data.materials):
        bpy.data.materials.remove(mat)


def _object(name, mesh, subsurf=0):
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    if subsurf:
        mod = obj.modifiers.new("subsurf", "SUBSURF")
        mod.levels = subsurf
        mod.render_levels = subsurf
    return obj


def _bake(obj):
    """Replaces the object's mesh by the result of its modifiers."""
    dg = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(dg))
    obj.modifiers.clear()
    obj.data = mesh
    return obj


def _mesh_object(model):
    mesh = bpy.data.meshes.new(model.name)
    if not model.oriented:
        bmesh.ops.remove_doubles(model.bm, verts=model.bm.verts, dist=0.0001)
        bmesh.ops.recalc_face_normals(model.bm, faces=model.bm.faces)
    model.bm.to_mesh(mesh)
    model.bm.free()
    for name in model.materials:
        mesh.materials.append(_get_material(name))
    return _bake(_object(model.name, mesh, model.subsurf))


def _skin_object(name, points, edges, radii, mat, subsurf, cuts=(), regions=None):
    """Skin modifier and subdivision, then cuts and regions on the smooth mesh (cutting before
    subdivision would change the shape)."""
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(points, edges, [])
    mesh.materials.append(_get_material(mat))
    obj = _object(name, mesh)
    skin = obj.modifiers.new("skin", "SKIN")
    skin.branch_smoothing = 0.5
    if not mesh.skin_vertices:
        mesh.skin_vertices.new()
    data = mesh.skin_vertices[0].data
    # One root per connected part (the graph may hold several separate chains).
    parent = list(range(len(points)))

    def find(i):
        while parent[i] != i:
            i = parent[i]
        return i

    for a, b in edges:
        parent[find(a)] = find(b)
    roots = {}
    for i in range(len(points)):
        roots.setdefault(find(i), i)
    for i, r in enumerate(radii):
        data[i].radius = r
        data[i].use_root = i in roots.values()
    if subsurf:
        mod = obj.modifiers.new("subsurf", "SUBSURF")
        mod.levels = subsurf
    _bake(obj)
    _cut(obj, cuts)
    if regions:
        _assign_regions(obj, regions)
    return obj


def _sculpt_object(name, elements, mat, faces, cuts=(), regions=None):
    """Metaballs to a mesh, reduced to about `faces` triangles, then cuts and regions as for skins."""
    mb = bpy.data.metaballs.new(name)
    size = min(min(e[2]) for e in elements)
    mb.resolution = mb.render_resolution = max(0.004, min(0.01, size * 0.35))
    mb.threshold = 0.6
    for kind, loc, radii, rot, half, neg in elements:
        e = mb.elements.new(type=kind)
        e.co = loc
        e.rotation = rot
        e.use_negative = neg
        if kind == "BALL":
            e.radius = radii[0] / META_SURFACE
        elif kind == "CAPSULE":
            e.radius = radii[0] / META_SURFACE
            e.size_x = half
        else:
            e.radius = 1.0 / META_SURFACE
            e.size_x, e.size_y, e.size_z = radii
    # A metaball object's name must have no ".001" suffix shared with another, or Blender melts them.
    holder = bpy.data.objects.new(name, mb)
    bpy.context.scene.collection.objects.link(holder)
    dg = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(holder.evaluated_get(dg))
    bpy.data.objects.remove(holder)
    mesh.materials.append(_get_material(mat))
    obj = _object(name + "_mesh", mesh)
    tris = sum(len(p.vertices) - 2 for p in mesh.polygons)
    if tris > faces:
        dec = obj.modifiers.new("decimate", "DECIMATE")
        dec.ratio = faces / tris
        _bake(obj)
    _cut(obj, cuts)
    if regions:
        _assign_regions(obj, regions)
    return obj


COLOR_LAYER = "Col"


def _cut(obj, cuts):
    if not cuts:
        return
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    for a, b in cuts:
        if isinstance(a, str):  # axis plane: ("z", 1.3)
            normal = Vector([1.0 if c == a else 0.0 for c in "xyz"])
            point = normal * b
        else:  # any plane: (normal, point)
            normal, point = Vector(a).normalized(), Vector(b)
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geom, dist=0.0001, plane_co=point, plane_no=normal)
    # Cuts leave n-gons; split them now so the shading does not depend on how the exporter would.
    ngons = [f for f in bm.faces if len(f.verts) > 4]
    bmesh.ops.triangulate(bm, faces=ngons, quad_method="BEAUTY", ngon_method="BEAUTY")
    bm.to_mesh(obj.data)
    bm.free()


def _assign_regions(obj, regions):
    mesh = obj.data
    for poly in mesh.polygons:
        name = regions(poly.center)
        if name:
            mat = _get_material(name)
            if mat.name not in mesh.materials:
                mesh.materials.append(mat)
            poly.material_index = list(mesh.materials).index(mesh.materials[mat.name])


def _paint(obj, paint):
    """Vertex colours of every face corner: paint(position) or white."""
    mesh = obj.data
    layer = mesh.color_attributes.new(COLOR_LAYER, "BYTE_COLOR", "CORNER")
    mesh.color_attributes.active_color = layer
    mesh.color_attributes.render_color_index = mesh.color_attributes.active_color_index
    for loop in mesh.loops:
        c = paint(mesh.vertices[loop.vertex_index].co) if paint else (1.0, 1.0, 1.0)
        layer.data[loop.index].color = (*[max(0.0, min(1.0, v)) for v in c], 1.0)


def _bake_ao(obj, strength, distance=0.12, hard=False):
    """Darkens the vertex colours in creases (armpits, under the jaw, between fingers) with ambient
    occlusion baked by Cycles: colour *= 1 - strength * (1 - ao). hard keeps only the deep creases, with a
    short ramp, so the occlusion reads as one more cel band rather than a soft gradient."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 96
    scene.cycles.device = "CPU"
    if scene.world is None:
        scene.world = bpy.data.worlds.new("ao")
    scene.world.light_settings.distance = distance
    mesh = obj.data
    ao = mesh.color_attributes.new("AO", "BYTE_COLOR", "CORNER")
    mesh.color_attributes.active_color = ao
    scene.render.bake.target = "VERTEX_COLORS"
    for o in bpy.context.scene.objects:
        o.select_set(o == obj)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.bake(type="AO")
    col = mesh.color_attributes[COLOR_LAYER]
    for c, a in zip(col.data, ao.data):
        occ = 1.0 - a.color[0]
        if hard:
            t = max(0.0, min(1.0, (occ - 0.35) / 0.12))
            occ = t * t * (3 - 2 * t)
        k = 1.0 - strength * occ
        c.color = (c.color[0] * k, c.color[1] * k, c.color[2] * k, 1.0)
    mesh.color_attributes.remove(mesh.color_attributes["AO"])
    mesh.color_attributes.active_color = mesh.color_attributes[COLOR_LAYER]
    mesh.color_attributes.render_color_index = mesh.color_attributes.active_color_index


def _fbm(co, scale):
    """Smooth noise in about -1..1, two octaves."""
    p = Vector(co) * scale
    return noise.noise(p) * 0.7 + noise.noise(p * 2.3 + Vector((5.2, 1.3, 7.1))) * 0.3


def _smoothstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def _mix(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


# Put before every material name when the model is built in a file that has its own materials with these
# names (a live Blender session); exports keep the plain names, which the game relies on.
MATERIAL_PREFIX = ""


def _get_material(name):
    full = MATERIAL_PREFIX + name
    return bpy.data.materials.get(full) or _material(full, *MATERIALS[name])


def _vertex_color_args():
    props = bpy.ops.export_scene.gltf.get_rna_type().properties
    if "export_vertex_color" in props:
        return {"export_vertex_color": "ACTIVE"}
    return {"export_colors": True}


def assemble(model):
    """Builds the model as one mesh object in the current scene and returns it. Leaves everything else in
    the file alone, so it can run in an open Blender (through MCP) to look at the model."""
    objects = []

    def collect(m):
        if m.bm.faces:
            obj = _mesh_object(m)
            if m.paint:
                _paint(obj, m.paint)
            objects.append(obj)
        for i, (points, edges, radii, mat, subsurf, paint, regions, cuts) in enumerate(m.skins):
            obj = _skin_object("%s_skin%d" % (m.name, i), points, edges, radii, mat, subsurf, cuts, regions)
            _paint(obj, paint)
            objects.append(obj)
        for i, (elements, mat, faces, paint, regions, cuts, xform) in enumerate(m.sculpts):
            obj = _sculpt_object("%s_sculpt%d" % (m.name, i), elements, mat, faces, cuts, regions)
            _paint(obj, paint)
            if xform is not None:
                obj.data.transform(xform)  # posed after cuts, regions and paint, which use the rest pose
            objects.append(obj)
        for child in m.children:
            collect(child)

    collect(model)
    for o in objects:
        if COLOR_LAYER not in o.data.color_attributes:
            _paint(o, None)
    for o in bpy.context.scene.objects:
        o.select_set(o in objects)
    obj = objects[0]
    bpy.context.view_layer.objects.active = obj
    if len(objects) > 1:
        bpy.ops.object.join()
    obj.name = model.name
    colours = obj.data.color_attributes  # a model may bring its own: this layer is the one that is exported
    colours.active_color = colours[COLOR_LAYER]
    colours.render_color_index = colours.active_color_index
    if model.ao:
        _bake_ao(obj, model.ao, model.ao_distance)
    # Soft shading on rounded forms, hard edges where faces meet at a sharp angle (stylised look).
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        e.smooth = e.is_manifold and e.calc_face_angle(0.0) < math.radians(model.sharp_angle)
    bm.to_mesh(obj.data)
    bm.free()
    return obj


def _animation(name):
    """The module tools/blender/<name>_anim.py (see ANIMATION.md), or None for a static model."""
    tools = os.path.dirname(os.path.abspath(__file__))
    path = os.path.join(tools, name + "_anim.py")
    if not os.path.exists(path):
        return None
    if tools not in sys.path:
        sys.path.append(tools)  # the module imports vat.py
    spec = importlib.util.spec_from_file_location(name + "_anim", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


# Models of mods rather than of the base game: the mod each belongs to.
OF_MODS = {"pawnbroker": "pawnbroker"}


def export(model, out_dir):
    _clear_scene()
    obj = assemble(model)
    animation = _animation(model.name)
    if animation:
        animation.animate(obj, out_dir)  # rigs, bakes and exports the .glb with its vertex ids (vat.py)
        return
    for o in bpy.context.scene.objects:
        o.select_set(o == obj)
    path = os.path.join(out_dir, model.name + ".glb")
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_normals=True,
        export_texcoords=False,
        export_animations=False,
        **_vertex_color_args(),
    )
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    print("[models] %s: %d triangles -> %s" % (model.name, tris, path))


def build_in_scene(name, scene_name="Model preview", prefix="preview_"):
    """Builds one model into its own scene of the open file, leaving the rest of the file alone. For an
    interactive Blender (e.g. through MCP):

        ns = {"__name__": "build_models"}
        exec(open("tools/blender/build_models.py").read(), ns)
        ns["build_in_scene"]("player")
    """
    global MATERIAL_PREFIX
    MATERIAL_PREFIX = prefix
    scene = bpy.data.scenes.get(scene_name) or bpy.data.scenes.new(scene_name)
    for o in list(scene.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for mat in [m for m in bpy.data.materials if m.name.startswith(prefix) and m.users == 0]:
        bpy.data.materials.remove(mat)
    bpy.context.window.scene = scene
    with bpy.context.temp_override(scene=scene, view_layer=scene.view_layers[0]):
        return assemble(MODELS[name]())


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir = None
    only = None
    for i, a in enumerate(argv):
        if a == "--out":
            out_dir = argv[i + 1]
        elif a == "--only":
            only = set(argv[i + 1].split(","))
    for name, build in MODELS.items():
        if only is None or name in only:
            folder = out_dir or ("mods_src/%s/models" % OF_MODS[name] if name in OF_MODS else "mods/core/models")
            os.makedirs(folder, exist_ok=True)
            export(build(), folder)


if __name__ == "__main__":
    main()
