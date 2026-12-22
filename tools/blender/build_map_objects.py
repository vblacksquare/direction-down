"""Builds the containers of the base game (barrel, crate, chest) in the forms of the ancients' towers: a wide pale
plinth, a dark shaft that narrows upwards, a pale cornice, light only in the slots, and exports them as .glb: the body and, as a mesh
node of its own called "lid" with its origin on the hinge, the part that opens (src/client/map_object_view.gd).

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/build_map_objects.py -- --out mods/core/models

Materials by meaning, painted by the game (vessel.gdshader): "body", "plate" (plinths, cornices), "iron" (dark
insides), "neon" (light), "weeds" (grass round the foot). Every edge is bevelled, and the vertex colours say where the paint is worn: red = 1 - edge,
green = ambient occlusion.
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import build_models as bm  # noqa: E402

BEVEL = 0.016  # width of the worn edges, metres


class Prop(bm.Model):
    """A model whose parts get a bevel along every sharp edge as they are added; the bevels are marked."""

    def __init__(self, name):
        super().__init__(name)
        self.edge = self.bm.faces.layers.int.new("edge")
        self.ao = 1.0
        self.ao_distance = 0.16
        self.sharp_angle = 12.0

    def _tag(self, verts, mat):
        super()._tag(verts, mat)
        if mat in (bm.NEON, "weeds"):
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

    def weeds(self, half_x, half_y, count, seed):
        """Grass that grew up round the foot, in tufts: thin bent blades, drawn from both sides."""
        rng = random.Random(seed)
        made = []
        for _ in range(count):
            a = rng.uniform(0, 2 * math.pi)
            k = 1.0 / max(abs(math.cos(a)), abs(math.sin(a)))  # onto the sides of the square
            x, y = math.cos(a) * k * (half_x + 0.02), math.sin(a) * k * (half_y + 0.02)
            for _ in range(rng.randint(4, 8)):
                bx, by = x + rng.gauss(0, 0.05), y + rng.gauss(0, 0.05)
                yaw, tall, w = rng.uniform(0, 2 * math.pi), rng.uniform(0.1, 0.3), rng.uniform(0.008, 0.014)
                out = math.atan2(by, bx) + rng.uniform(-0.9, 0.9)
                lean = tall * rng.uniform(0.15, 0.6)
                dx, dy = w * math.cos(yaw), w * math.sin(yaw)
                mx, my = bx + lean * 0.35 * math.cos(out), by + lean * 0.35 * math.sin(out)
                pts = [(bx - dx, by - dy, -0.06), (bx + dx, by + dy, -0.06), (mx + dx * 0.8, my + dy * 0.8, tall * 0.6),
                       (mx - dx * 0.8, my - dy * 0.8, tall * 0.6), (bx + lean * math.cos(out), by + lean * math.sin(out), tall)]
                for back in (False, True):
                    v = [self.bm.verts.new((px + (0.0012 * dy / w if back else 0.0), py - (0.0012 * dx / w if back else 0.0), pz)) for px, py, pz in pts]
                    for face in ([0, 1, 2, 3], [3, 2, 4]):
                        self.bm.faces.new([v[i] for i in (reversed(face) if back else face)])
                    made += v
        self._tag(made, "weeds")

    def hoop(self, profile, mat, segments=12):
        """A band round Z through (radius, z)."""
        self.band([[(r * math.cos(a), r * math.sin(a), z) for a in (2 * math.pi * (k + 0.5) / segments for k in range(segments))]
                   for r, z in profile], mat)


def chest():
    """A reliquary: a small sarcophagus of dark stone, its hipped lid crowned by two broken horns round a shard."""
    m = Prop("chest")
    m.block([(1.12, 0.7, 0.1), (0.98, 0.58, 0.5), (0.84, 0.44, 0.5), (0.84, 0.44, 0.2)], 0.09)
    m.block([(1.3, 0.88, 0.0), (1.3, 0.88, 0.08), (1.2, 0.78, 0.13)], 0.11, mat="plate")
    m.block([(0.82, 0.42, 0.2), (0.82, 0.42, 0.24)], 0.08, mat=bm.NEON)  # what lies inside
    for side in (-1, 1):
        x = 0.33 * side
        for front in (-1, 1):  # buttresses, as on the towers
            outline = [(0.3, 0.11), (0.42, 0.11), (0.335, 0.48), (0.25, 0.48)]
            if front < 0:
                outline = [(-y, z) for y, z in reversed(outline)]
            m.bar(outline, x - 0.075, x + 0.075, mat="plate")
        end = [(0.52 * side, 0.12), (0.62 * side, 0.12), (0.52 * side, 0.48), (0.44 * side, 0.48)]
        rings = [[m.bm.verts.new((px, y, z)) for px, z in (end if side > 0 else reversed(end))] for y in (0.09, -0.09)]
        m._skin_rings(rings, "plate")
    m.box((0.05, 0.03, 0.24), (0, 0.327, 0.31), rot=(9, 0, 0), mat=bm.NEON)

    m.weeds(0.65, 0.44, 15, 5)

    hinge = (0.0, -0.36, 0.5)
    y0 = -hinge[1]
    lid = Prop("lid")
    lid.block([(1.06, 0.66, 0.03), (1.18, 0.78, 0.08), (1.18, 0.78, 0.15), (1.08, 0.68, 0.17)], 0.1, mat="plate", centre=(0, y0))
    lid.block([(0.96, 0.56, 0.0), (0.96, 0.56, 0.05)], 0.08, mat=bm.NEON, centre=(0, y0))
    lid.block([(1.02, 0.62, 0.16), (0.8, 0.34, 0.33), (0.7, 0.26, 0.35)], 0.08, centre=(0, y0))
    for side, tall in ((-1, 0.62), (1, 0.53)):  # one horn is broken shorter
        lid.limb((0.26 * side, y0, 0.31), (0.23 * side, y0, 0.47), 0.1, 0.075, mat="plate")
        lid.limb((0.23 * side, y0, 0.45), (0.13 * side, y0, tall), 0.075, 0.03, mat="plate")
    lid.cone(0.07, 0.0, 0.17, (0, y0, 0.52), mat=bm.NEON, segments=4)
    lid.cone(0.0, 0.07, 0.09, (0, y0, 0.39), mat=bm.NEON, segments=4)
    return m, lid, hinge


def barrel():
    """An eight-sided urn between a pale foot and collar, a slot of light in every other side."""
    m = Prop("barrel")
    m.lathe([(0.3, 0.07), (0.42, 0.4), (0.4, 0.56), (0.3, 0.84), (0.22, 0.84), (0.24, 0.5)])
    m.lathe([(0.4, 0.0), (0.4, 0.07), (0.32, 0.12)], mat="plate")
    m.hoop([(0.352, 0.74), (0.385, 0.77), (0.375, 0.85), (0.29, 0.86), (0.29, 0.74)], "plate", segments=8)
    for k in range(4):
        a = math.pi / 2 * k
        m.box((0.05, 0.03, 0.2) if k % 2 == 0 else (0.03, 0.05, 0.2), (0.378 * math.sin(a), 0.378 * math.cos(a), 0.47), mat=bm.NEON)
    m.lathe([(0.21, 0.52), (0.21, 0.56)], mat=bm.NEON)

    m.weeds(0.34, 0.34, 9, 6)

    hinge = (0.0, 0.0, 0.86)
    lid = Prop("lid")
    lid.lathe([(0.32, 0.0), (0.36, 0.03), (0.35, 0.08), (0.29, 0.1)], mat="plate")
    lid.lathe([(0.27, 0.09), (0.14, 0.2), (0.1, 0.21)])
    lid.lathe([(0.08, 0.19), (0.1, 0.25), (0.05, 0.3)], segments=4, mat="plate")
    return m, lid, hinge


def crate():
    """A squat ark: ribbed dark walls between four pale corner piers, a slab for a lid with a slot of light in it."""
    m = Prop("crate")
    m.block([(0.84, 0.84, 0.08), (0.74, 0.74, 0.6), (0.58, 0.58, 0.6), (0.58, 0.58, 0.2)], 0.05)
    m.block([(1.0, 1.0, 0.0), (1.0, 1.0, 0.07), (0.92, 0.92, 0.11)], 0.12, mat="plate")
    for x in (-1, 1):
        for y in (-1, 1):
            rings = []
            for half, z, r in ((0.41, 0.09, 0.1), (0.36, 0.6, 0.075)):
                rings.append([m.bm.verts.new((half * x + r * px, half * y + r * py, z)) for px, py in ((1, -1), (1, 1), (-1, 1), (-1, -1))])
            m._skin_rings(rings, "plate")
    for k in (-1, 0, 1):  # ribs, leaning with the wall
        for s in (-1, 1):
            m.box((0.09, 0.05, 0.46), (0.16 * k, s * 0.4, 0.35), rot=(5.5 * s, 0, 0))
            m.box((0.05, 0.09, 0.46), (s * 0.4, 0.16 * k, 0.35), rot=(0, -5.5 * s, 0))
    m.block([(0.56, 0.56, 0.2), (0.56, 0.56, 0.24)], 0.04, mat=bm.NEON)

    m.weeds(0.5, 0.5, 12, 7)

    hinge = (0.0, -0.42, 0.6)
    y0 = -hinge[1]
    lid = Prop("lid")
    lid.block([(0.82, 0.82, 0.03), (0.94, 0.94, 0.07), (0.94, 0.94, 0.15), (0.84, 0.84, 0.18)], 0.1, mat="plate", centre=(0, y0))
    lid.block([(0.72, 0.72, 0.0), (0.72, 0.72, 0.05)], 0.06, mat=bm.NEON, centre=(0, y0))
    lid.block([(0.76, 0.76, 0.17), (0.58, 0.58, 0.26)], 0.08, centre=(0, y0))
    lid.box((0.36, 0.05, 0.03), (0, y0, 0.262), mat=bm.NEON)
    lid.box((0.05, 0.36, 0.03), (0, y0, 0.262), mat=bm.NEON)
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
