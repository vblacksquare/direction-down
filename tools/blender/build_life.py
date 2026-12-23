"""Builds the small harmless life of the levels (src/client/ambient_life.gd) and exports it as .glb: a crawler, a
hopper, a moth, a far bird, a mote, a leaf and a flake of ash.

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/build_life.py -- --out mods/core/models/life

One mesh per file, origin on the ground under its centre (fliers: at their centre), front faces Blender +Y (Godot -Z),
sizes in metres. The colour is in the vertices (the game replaces the material): muted, darker underneath, nothing
that glows like a pickup or an enemy's eye. Wings lie flat along X, so the game can flap them by |x|.
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import build_models as bm  # noqa: E402

# Linear RGB.
SHELL = (0.085, 0.07, 0.062)
SHELL_PALE = (0.17, 0.14, 0.115)
LEG = (0.04, 0.035, 0.033)
FUR = (0.22, 0.19, 0.16)
FUR_PALE = (0.36, 0.33, 0.29)
WING = (0.3, 0.27, 0.33)
WING_EDGE = (0.13, 0.11, 0.17)
BIRD = (0.028, 0.032, 0.048)
MOTE = (0.55, 0.57, 0.46)
LEAF = (0.17, 0.095, 0.042)
LEAF_DARK = (0.075, 0.048, 0.03)
ASH = (0.2, 0.19, 0.19)


class Life:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.paint = self.bm.loops.layers.float_color.new("paint")
        self.rng = random.Random(name)

    def face(self, points, color, both=False):
        verts = [self.bm.verts.new(p) for p in points]
        self._color(self.bm.faces.new(verts), color)
        if both:
            verts = [self.bm.verts.new(p) for p in reversed(points)]
            self._color(self.bm.faces.new(verts), color)

    def _color(self, face, color):
        shade = 1.0 + self.rng.uniform(-0.12, 0.12)
        for loop in face.loops:
            low = 0.75 if loop.vert.co.z < 0.02 else 1.0
            loop[self.paint] = (color[0] * shade * low, color[1] * shade * low, color[2] * shade * low, 1.0)

    def ball(self, size, loc, color, detail=1):
        made = bmesh.ops.create_icosphere(self.bm, subdivisions=detail, radius=0.5,
                                          matrix=Matrix.Translation(Vector(loc)) @ Matrix.Diagonal((*size, 1.0)))
        for f in {f for v in made["verts"] for f in v.link_faces}:
            self._color(f, color)

    def limb(self, p0, p1, width, color):
        """A thin three-sided prism from p0, pointed at p1."""
        a, b = Vector(p0), Vector(p1)
        along = (b - a).normalized()
        side = along.orthogonal().normalized()
        ring = [a + (Matrix.Rotation(2.0 * math.pi * k / 3, 3, along) @ side) * width for k in range(3)]
        for k in range(3):
            self.face([ring[k], ring[(k + 1) % 3], b], color)

    def export(self, out_dir):
        bm._clear_scene()
        mesh = bpy.data.meshes.new(self.name)
        bmesh.ops.triangulate(self.bm, faces=self.bm.faces[:])
        self.bm.normal_update()
        self.bm.to_mesh(mesh)
        self.bm.free()
        colors = [tuple(d.color) for d in mesh.attributes["paint"].data]
        mesh.attributes.remove(mesh.attributes["paint"])
        layer = mesh.color_attributes.new(bm.COLOR_LAYER, "BYTE_COLOR", "CORNER")
        for target, color in zip(layer.data, colors):
            target.color = color
        mesh.color_attributes.active_color = layer
        mesh.color_attributes.render_color_index = mesh.color_attributes.active_color_index
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.select_set(True)
        path = os.path.join(out_dir, self.name + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                                  export_normals=True, export_texcoords=False, export_animations=False,
                                  export_materials="NONE", **bm._vertex_color_args())
        print("[life] %s: %d triangles -> %s" % (self.name, len(mesh.polygons), path))


def shellback():
    """A low beetle, a hand long: a ridged back in two halves, six legs."""
    m = Life("shellback")
    m.ball((0.17, 0.24, 0.12), (0, -0.01, 0.07), SHELL)
    m.ball((0.05, 0.22, 0.05), (0, -0.02, 0.118), SHELL_PALE)
    m.ball((0.085, 0.085, 0.065), (0, 0.13, 0.055), SHELL_PALE)
    for side in (-1, 1):
        for y, reach in ((0.07, 0.11), (0.0, 0.13), (-0.08, 0.11)):
            knee = (side * 0.11, y + 0.01, 0.075)
            m.limb((side * 0.05, y, 0.055), knee, 0.014, LEG)
            m.limb(knee, (side * (0.05 + reach), y + reach * 0.3 * (1 if y > 0 else -1), 0.0), 0.011, LEG)
        m.limb((side * 0.02, 0.16, 0.065), (side * 0.075, 0.24, 0.085), 0.006, LEG)
    return m


def hopper():
    """A round little animal that hops: long hind legs, two feathery ears."""
    m = Life("hopper")
    m.ball((0.14, 0.17, 0.13), (0, 0, 0.12), FUR)
    m.ball((0.1, 0.1, 0.095), (0, 0.085, 0.165), FUR)
    m.ball((0.09, 0.09, 0.07), (0, 0.03, 0.09), FUR_PALE)
    m.ball((0.055, 0.055, 0.055), (0, -0.095, 0.13), FUR_PALE)
    for side in (-1, 1):
        m.face([(side * 0.015, 0.11, 0.195), (side * 0.085, 0.015, 0.27), (side * 0.06, 0.05, 0.19)], FUR_PALE, both=True)
        knee = (side * 0.085, 0.01, 0.11)
        m.limb((side * 0.05, -0.04, 0.09), knee, 0.022, FUR)
        m.limb(knee, (side * 0.075, -0.07, 0.01), 0.014, LEG)
        m.limb((side * 0.075, -0.07, 0.012), (side * 0.08, 0.02, 0.0), 0.012, LEG)
        m.limb((side * 0.035, 0.07, 0.09), (side * 0.045, 0.1, 0.0), 0.012, LEG)
    return m


def moth():
    """A dusk moth, a span of the hand: four flat wings round a thin body."""
    m = Life("moth")
    m.ball((0.028, 0.11, 0.028), (0, 0, 0), WING_EDGE)
    for s in (-1, 1):
        root_f, root_b = (s * 0.01, 0.035, 0.0), (s * 0.01, -0.005, 0.0)
        tip, mid = (s * 0.16, 0.075, 0.0), (s * 0.12, -0.01, 0.0)
        m.face([root_f, tip, mid, root_b] if s > 0 else [root_b, mid, tip, root_f], WING, both=True)
        m.face([tip, (s * 0.145, 0.02, 0.0), mid] if s > 0 else [mid, (s * 0.145, 0.02, 0.0), tip], WING_EDGE, both=True)
        back = [root_b, (s * 0.1, -0.03, 0.0), (s * 0.065, -0.085, 0.0), (s * 0.008, -0.045, 0.0)]
        m.face(back if s > 0 else list(reversed(back)), WING, both=True)
        m.limb((s * 0.008, 0.05, 0.005), (s * 0.04, 0.11, 0.03), 0.003, WING_EDGE)
    return m


def farwing():
    """A large bird seen from far below: long swept wings, a forked tail."""
    m = Life("farwing")
    m.ball((0.16, 0.6, 0.12), (0, 0, 0), BIRD)
    for s in (-1, 1):
        wing = [(s * 0.05, 0.14, 0.02), (s * 0.45, 0.16, 0.02), (s * 0.95, -0.14, 0.02), (s * 0.4, -0.05, 0.02),
                (s * 0.05, -0.1, 0.02)]
        m.face(wing if s > 0 else list(reversed(wing)), BIRD, both=True)
        fork = [(0.0, -0.22, 0.0), (s * 0.13, -0.5, 0.0), (s * 0.02, -0.34, 0.0)]
        m.face(fork if s > 0 else list(reversed(fork)), BIRD, both=True)
    m.ball((0.09, 0.14, 0.08), (0, 0.33, 0.01), BIRD)
    return m


def mote():
    """A spore or a midge: the smallest solid there is."""
    m = Life("mote")
    p = [Vector((1, 1, 1)), Vector((-1, -1, 1)), Vector((-1, 1, -1)), Vector((1, -1, -1))]
    p = [v * 0.009 for v in p]
    for a, b, c in ((0, 1, 2), (0, 3, 1), (0, 2, 3), (1, 3, 2)):
        m.face([p[a], p[b], p[c]], MOTE)
    return m


def leaf():
    """A dry leaf, folded along its rib."""
    m = Life("leaf")
    stem, tip = (0.0, -0.05, 0.0), (0.0, 0.055, 0.004)
    for s in (-1, 1):
        side = [stem, (s * 0.03, -0.012, 0.012), (s * 0.022, 0.028, 0.011), tip]
        m.face(side if s > 0 else list(reversed(side)), LEAF if s > 0 else LEAF_DARK, both=True)
    m.limb((0.0, -0.05, 0.0), (0.0, -0.075, 0.0), 0.002, LEAF_DARK)
    return m


def ash():
    """A flake of ash: a ragged, slightly curled scrap."""
    m = Life("ash")
    edge = [(-0.018, -0.004, 0.003), (-0.006, -0.016, 0.0), (0.014, -0.009, 0.004), (0.017, 0.009, 0.0),
            (0.001, 0.015, 0.005), (-0.012, 0.01, 0.0)]
    m.face(edge, ASH, both=True)
    return m


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir = argv[argv.index("--out") + 1] if "--out" in argv else "mods/core/models/life"
    os.makedirs(out_dir, exist_ok=True)
    for build in (shellback, hopper, moth, farwing, mote, leaf, ash):
        build().export(out_dir)


if __name__ == "__main__":
    main()
