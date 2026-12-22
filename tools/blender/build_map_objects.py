"""Builds the containers of the base game (barrel, crate, chest) and exports them as .glb: the body and, as a mesh
node of its own called "lid" with its origin on the hinge, the part that opens (src/client/map_object_view.gd).

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/build_map_objects.py -- --out mods/core/models

Materials by meaning, painted by the game (lacquer.gdshader): "body", "plate" (clamps, hoops, edges), "iron" (dark
parts), "neon" (light). Every edge is bevelled, and the vertex colours say where the paint is worn: red = 1 - edge,
green = ambient occlusion.
"""

import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import build_models as bm  # noqa: E402

BEVEL = 0.014  # width of the worn edges, metres


class Prop(bm.Model):
    """A model whose parts get a bevel along every sharp edge as they are added; the bevels are marked."""

    def __init__(self, name):
        super().__init__(name)
        self.edge = self.bm.faces.layers.int.new("edge")
        self.ao = 1.0
        self.ao_distance = 0.16
        self.sharp_angle = 30.0

    def _tag(self, verts, mat):
        super()._tag(verts, mat)
        if mat == bm.NEON:
            return
        self.bm.normal_update()
        edges = {e for v in verts for e in v.link_edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > math.radians(24)}
        if edges:
            made = bmesh.ops.bevel(self.bm, geom=list(edges), offset=BEVEL, segments=1, profile=0.5, affect="EDGES", clamp_overlap=True,
                                    material=-1)
            for f in made["faces"]:
                f[self.edge] = 1
                f.smooth = True

    def band(self, rings, mat):
        """A closed band: the last ring joins the first, no caps. Rings of (x, y, z), outside up, then inside down."""
        made = [[self.bm.verts.new(p) for p in ring] for ring in rings]
        n = len(made[0])
        for low, high in zip(made, made[1:] + made[:1]):
            for k in range(n):
                k2 = (k + 1) % n
                self.bm.faces.new([low[k], low[k2], high[k2], high[k]])
        self._tag([v for ring in made for v in ring], mat)

    def hoop(self, profile, mat, segments=12):
        """A band round Z through (radius, z)."""
        self.band([[(r * math.cos(a), r * math.sin(a), z) for a in (2 * math.pi * (k + 0.5) / segments for k in range(segments))]
                   for r, z in profile], mat)

    def rim(self, storeys, chamfer, mat):
        """A rectangular band with cut corners through (size x, size y, z)."""
        rings = []
        for sx, sy, z in storeys:
            x, y, c = sx / 2, sy / 2, chamfer
            rings.append([(px, py, z) for px, py in ((x, -y + c), (x, y - c), (x - c, y), (-x + c, y), (-x, y - c), (-x, -y + c),
                                                     (-x + c, -y), (x - c, -y))])
        self.band(rings, mat)

    def stud(self, loc, r=0.032, mat="plate"):
        self.blob((r, r, r), loc, mat=mat, detail=1)


def shifted(outline, dy, dz):
    return [(y - dy, z - dz) for y, z in outline]


def chest():
    """A fat treasure chest: flared lacquered hull, arched lid, broad polished clamps, a big glowing lock."""
    m = Prop("chest")
    m.block([(1.12, 0.72, 0.06), (1.28, 0.86, 0.5), (1.1, 0.68, 0.5), (1.02, 0.6, 0.16)], 0.06)
    m.block([(1.2, 0.8, 0.0), (1.22, 0.82, 0.1), (1.14, 0.74, 0.14)], 0.08, mat="plate")
    m.rim([(1.24, 0.82, 0.43), (1.34, 0.92, 0.45), (1.34, 0.92, 0.52), (1.1, 0.68, 0.52)], 0.08, "plate")
    m.blob((0.46, 0.25, 0.17), (0, 0, 0.25), mat=bm.NEON, detail=2)  # what lies inside
    for side in (-1, 1):
        x = 0.38 * side
        m.bar([(0.34, 0.08), (0.42, 0.08), (0.485, 0.46), (0.4, 0.46)], x - 0.1, x + 0.1, mat="plate")
        m.bar([(-0.42, 0.08), (-0.34, 0.08), (-0.4, 0.46), (-0.485, 0.46)], x - 0.1, x + 0.1, mat="plate")
        for z, y in ((0.17, 0.435), (0.38, 0.475)):
            m.stud((x, y, z))
        # a ring to carry it by
        m.limb((0.6 * side, 0, 0.36), (0.7 * side, 0, 0.36), 0.05, 0.05, mat="plate", segments=6)
        for k in range(6):
            a, b = math.pi * k / 6, math.pi * (k + 1) / 6
            m.limb((0.69 * side, -0.15 * math.cos(a), 0.34 - 0.15 * math.sin(a)), (0.69 * side, -0.15 * math.cos(b), 0.34 - 0.15 * math.sin(b)),
                   0.025, 0.025, mat="iron", segments=5)

    hinge = (0.0, -0.44, 0.53)
    lid = Prop("lid")

    def arch(grow, z0=0.54):
        pts = [(0.43 + grow, z0), (0.43 + grow, 0.66), (0.35 + grow * 0.8, 0.8 + grow * 0.6), (0.2 + grow * 0.4, 0.9 + grow),
               (0.0, 0.94 + grow)]
        full = pts + [(-y, z) for y, z in reversed(pts[:-1])]
        return shifted(full, hinge[1], hinge[2])

    lid.block([(1.2, 0.8, 0.0), (1.2, 0.8, 0.035)], 0.06, mat=bm.NEON, centre=(0.0, -hinge[1]))
    lid.bar(arch(0.0), -0.6, 0.6)
    for side in (-1, 1):
        x = 0.38 * side
        lid.bar(arch(0.05), x - 0.1, x + 0.1, mat="plate")
        lid.bar(arch(0.035), 0.6 * side - 0.05, 0.6 * side + 0.05, mat="plate")
        for y, z in ((0.49, 0.61), (0.3, 0.92), (0.0, 1.0)):
            lid.stud((x, y - hinge[1], z - hinge[2]))
    lid.bar(shifted([(0.4, 0.4), (0.5, 0.36), (0.53, 0.44), (0.53, 0.68), (0.48, 0.76), (0.4, 0.76)], *hinge[1:]), -0.15, 0.15, mat="plate")
    lid.cone(0.1, 0.1, 0.05, (0, 0.535 - hinge[1], 0.57 - hinge[2]), rot=(90, 0, 0), mat="iron", segments=6)
    lid.cone(0.075, 0.05, 0.05, (0, 0.565 - hinge[1], 0.57 - hinge[2]), rot=(-90, 0, 0), mat=bm.NEON, segments=6)
    return m, lid, hinge


def barrel():
    """A round-bellied keg of twelve staves under two broad hoops, a belt of light round its middle."""
    m = Prop("barrel")
    m.lathe([(0.33, 0.03), (0.42, 0.26), (0.45, 0.5), (0.42, 0.74), (0.35, 0.95), (0.28, 0.95), (0.3, 0.6)], segments=12)
    m.lathe([(0.36, 0.0), (0.38, 0.02), (0.38, 0.08), (0.34, 0.1)], segments=12, mat="plate")
    for lo, hi, r0, r1 in ((0.17, 0.29, 0.41, 0.45), (0.71, 0.83, 0.45, 0.41)):
        m.hoop([(r0, lo), (r1, hi), (r1 - 0.05, hi), (r0 - 0.05, lo)], "plate")
        for k in range(6):
            a = 2 * math.pi * k / 6
            r = (r0 + r1) / 2
            m.stud((r * math.cos(a), r * math.sin(a), (lo + hi) / 2), 0.028)
    m.hoop([(0.455, 0.46), (0.462, 0.5), (0.455, 0.54), (0.43, 0.54), (0.43, 0.46)], bm.NEON)
    m.blob((0.27, 0.27, 0.16), (0, 0, 0.7), mat=bm.NEON, detail=2)

    hinge = (0.0, 0.0, 0.95)
    lid = Prop("lid")
    lid.lathe([(0.36, 0.0), (0.37, 0.05), (0.27, 0.09), (0.1, 0.11)], segments=12)
    lid.hoop([(0.385, -0.02), (0.395, 0.06), (0.33, 0.075), (0.33, -0.01)], "plate")
    lid.lathe([(0.11, 0.08), (0.12, 0.13), (0.08, 0.17), (0.05, 0.17)], segments=8, mat="plate")
    return m, lid, hinge


def crate():
    """A stout crate of thick planks in a metal frame, light in the gap under its lid."""
    m = Prop("crate")
    for k in range(4):
        u = -0.285 + 0.19 * k
        d = 0.43 + 0.008 * ((k * 7) % 3)  # no two planks quite in line
        for s in (-1, 1):
            m.box((0.182, 0.07, 0.56), (u, s * (d - 0.02), 0.36))
            m.box((0.07, 0.182, 0.56), (s * (d - 0.02), u, 0.36))
    m.block([(0.8, 0.8, 0.05), (0.8, 0.8, 0.66), (0.68, 0.68, 0.66), (0.68, 0.68, 0.14)], 0.02, mat="iron")
    m.rim([(0.96, 0.96, 0.0), (0.98, 0.98, 0.03), (0.98, 0.98, 0.12), (0.8, 0.8, 0.12), (0.8, 0.8, 0.0)], 0.05, "plate")
    m.rim([(0.8, 0.8, 0.57), (0.98, 0.98, 0.57), (0.98, 0.98, 0.65), (0.7, 0.7, 0.67)], 0.05, "plate")
    for x in (-1, 1):
        for y in (-1, 1):
            m.block([(0.15, 0.15, 0.08), (0.15, 0.15, 0.62)], 0.03, mat="plate", centre=(0.43 * x, 0.43 * y))
            for z in (0.2, 0.36, 0.5):
                m.stud((0.43 * x, 0.51 * y, z), 0.024, "iron")
    m.blob((0.3, 0.3, 0.17), (0, 0, 0.33), mat=bm.NEON, detail=2)

    hinge = (0.0, -0.46, 0.68)
    lid = Prop("lid")
    y0 = -hinge[1]
    lid.block([(0.84, 0.84, 0.0), (0.84, 0.84, 0.04)], 0.03, mat=bm.NEON, centre=(0.0, y0))
    lid.block([(0.94, 0.94, 0.035), (0.96, 0.96, 0.08), (0.9, 0.9, 0.1)], 0.05, mat="iron", centre=(0.0, y0))
    for k in range(4):
        lid.box((0.21, 0.92, 0.08), (-0.33 + 0.22 * k, y0, 0.12 + 0.006 * ((k * 5) % 3)))
    for y in (-0.3, 0.3):
        lid.block([(1.0, 0.13, 0.03), (1.0, 0.13, 0.17), (0.94, 0.1, 0.19)], 0.02, mat="plate", centre=(0.0, y0 + y))
        for x in (-0.33, -0.11, 0.11, 0.33):
            lid.stud((x, y0 + y, 0.19), 0.026, "iron")
    lid.bar(shifted([(0.45, 0.54), (0.53, 0.54), (0.53, 0.79), (0.45, 0.82)], *hinge[1:]), -0.1, 0.1, mat="plate")
    lid.box((0.09, 0.03, 0.09), (0, 0.535 - hinge[1], 0.66 - hinge[2]), rot=(0, 45, 0), mat=bm.NEON)
    return m, lid, hinge


def finish(model):
    """The mesh object with the wear baked into its vertex colours."""
    obj = bm.assemble(model)
    mesh = obj.data
    edge = [d.value for d in mesh.attributes["edge"].data]
    col = mesh.color_attributes[bm.COLOR_LAYER]
    for poly in mesh.polygons:
        for loop in poly.loop_indices:
            col.data[loop].color = (1.0 - edge[poly.index], col.data[loop].color[1], 1.0, 1.0)
    mesh.attributes.remove(mesh.attributes["edge"])
    mesh.color_attributes.active_color = mesh.color_attributes[bm.COLOR_LAYER]
    return obj


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir = argv[argv.index("--out") + 1] if "--out" in argv else "mods/core/models"
    os.makedirs(out_dir, exist_ok=True)
    for build in (barrel, crate, chest):
        bm._clear_scene()
        body, lid, hinge = build()
        name = body.name
        objects = [finish(body), finish(lid)]
        objects[1].location = Vector(hinge)
        for o in bpy.context.scene.objects:
            o.select_set(o in objects)
        path = os.path.join(out_dir, name + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True, export_normals=True,
                                  export_texcoords=False, export_animations=False, **bm._vertex_color_args())
        print("[models] %s: %s triangles -> %s" % (name, " + ".join(str(sum(len(p.vertices) - 2 for p in o.data.polygons)) for o in objects), path))


if __name__ == "__main__":
    main()
