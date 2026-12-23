"""Builds what stands on the boss point and unfolds into the sight of the gun in orbit (src/client/orbital_sight.gd),
in the dark stone of the ancients' towers, and exports it as one .glb of four mesh nodes:

    "petal"  one of the five stones that lie half sunk round the lens and rise into an aperture; its tip points to
             Blender +Y (Godot -Z), its origin is in its middle
    "dish"   the low stone ring round the lens, origin on the ground
    "lens"   the sunken eye in the middle, origin on the ground
    "key"    the broken ring that hovers over it, origin in its middle

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/gun_sight.py -- --out mods/core/models

Materials by meaning: "native_stone" is painted as the towers are (relic_materials.gd), "sight_seam" and "sight_lens"
are the light the game drives. The vertex colours multiply the stone's: dark masses, calm faces, pale edges.
"""

import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

STONE, SEAM, LENS = "native_stone", "sight_seam", "sight_lens"
# Preview colours and emission.
LOOKS = {STONE: ((0.07, 0.075, 0.085), 0.0), SEAM: ((0.3, 0.6, 1.0), 2.0), LENS: ((0.05, 0.1, 0.18), 0.6)}
DARK, FACE, EDGE = 0.72, 0.92, 1.0


class Part:
    """One mesh node: convex solids added with a tone, their sharp edges bevelled and drawn pale."""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.tone = self.bm.faces.layers.float.new("tone")
        self.materials = []

    def _slot(self, mat):
        if mat not in self.materials:
            self.materials.append(mat)
        return self.materials.index(mat)

    def solid(self, rings, mat=STONE, tone=FACE, bevel=0.0, smooth=False):
        """The closed solid through a stack of rings (lists of (x, y, z), the same number in each)."""
        made = [[self.bm.verts.new(p) for p in ring] for ring in rings]
        n = len(made[0])
        faces = []
        for low, high in zip(made, made[1:]):
            faces += [self.bm.faces.new([low[k], low[(k + 1) % n], high[(k + 1) % n], high[k]]) for k in range(n)]
        faces.append(self.bm.faces.new(list(reversed(made[0]))))
        faces.append(self.bm.faces.new(made[-1]))
        bmesh.ops.recalc_face_normals(self.bm, faces=faces)
        index = self._slot(mat)
        for f in faces:
            f.material_index = index
            f.smooth = smooth
            f[self.tone] = tone
        if bevel > 0.0:
            self.bm.normal_update()
            edges = list({e for f in faces for e in f.edges if e.calc_face_angle(0.0) > math.radians(24)})
            made_faces = bmesh.ops.bevel(self.bm, geom=edges, offset=bevel, segments=1, profile=0.5, affect="EDGES",
                                         clamp_overlap=True, material=-1)["faces"]
            for f in made_faces:
                f[self.tone] = EDGE
                f.material_index = index
                f.smooth = True

    def slab(self, outline, z0, z1, mat=STONE, tone=FACE, bevel=0.0, taper=1.0, centre=(0.0, 0.0)):
        """A solid of the given outline (x, y) from z0 to z1; `taper` scales the upper ring about `centre`."""
        cx, cy = centre
        self.solid([[(x, y, z0) for x, y in outline],
                    [(cx + (x - cx) * taper, cy + (y - cy) * taper, z1) for x, y in outline]], mat, tone, bevel)

    def strip(self, a, b, width, z0, z1, mat=SEAM):
        """A thin bar from a to b (x, y) lying between z0 and z1: a seam of light."""
        a, b = Vector(a), Vector(b)
        side = Vector((-(b - a).y, (b - a).x)).normalized() * width * 0.5
        self.slab([tuple(a + side), tuple(a - side), tuple(b - side), tuple(b + side)], z0, z1, mat, FACE)

    def make(self):
        mesh = bpy.data.meshes.new(self.name)
        self.bm.normal_update()
        tones = [f[self.tone] for f in self.bm.faces]
        self.bm.to_mesh(mesh)
        self.bm.free()
        for name in self.materials:
            mesh.materials.append(material(name))
        col = mesh.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
        for poly, tone in zip(mesh.polygons, tones):
            for loop in poly.loop_indices:
                col.data[loop].color = (tone, tone, tone, 1.0)
        mesh.color_attributes.active_color = col
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        return obj


def material(name):
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    color, emission = LOOKS[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    bsdf = nodes["Principled BSDF"]
    attr = nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    mix = nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 1.0
    mix.inputs[6].default_value = (*color, 1.0)
    links.new(attr.outputs["Color"], mix.inputs[7])
    links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.85
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*color, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission
    return mat


def petal():
    """A tapered stone, 4.6 m from its heavy head to its tip: a dark mass, a raised spine on its back, and on the face
    that looks at the lens once it hovers, channels of light running to the tip."""
    m = Part("petal")
    body = [(-1.15, -2.1), (1.15, -2.1), (1.65, -1.35), (1.05, 0.55), (0.34, 2.3), (-0.34, 2.3), (-1.05, 0.55),
            (-1.65, -1.35)]
    m.slab(body, -0.24, 0.24, tone=DARK, bevel=0.09)
    # The back: two steps and a ridge, as the towers are built.
    m.slab([(x * 0.72, y * 0.8 - 0.1) for x, y in body], 0.2, 0.38, tone=FACE, bevel=0.05, taper=0.9)
    m.slab([(-0.2, -1.8), (0.2, -1.8), (0.09, 1.5), (-0.09, 1.5)], 0.34, 0.54, tone=DARK, bevel=0.04)
    # The head: a thick pale cap across the outer end, with two horns broken off unevenly.
    m.slab([(-1.3, -2.35), (1.3, -2.35), (1.42, -1.95), (-1.42, -1.95)], -0.34, 0.34, tone=FACE, bevel=0.08)
    for side, long in ((-1, 0.75), (1, 0.5)):
        x = 1.1 * side
        m.solid([[(x - 0.2, -2.3, -0.16), (x + 0.2, -2.3, -0.16), (x + 0.2, -2.3, 0.22), (x - 0.2, -2.3, 0.22)],
                 [(x + 0.1 * side - 0.07, -2.3 - long, -0.02), (x + 0.1 * side + 0.07, -2.3 - long, -0.02),
                  (x + 0.1 * side + 0.07, -2.3 - long, 0.1), (x + 0.1 * side - 0.07, -2.3 - long, 0.1)]],
                tone=DARK, bevel=0.04)
    # The face: a frame of pale stone round the channels, stepped like the cornices of the towers, and dark blocks at
    # the head where the channels start.
    for side in (-1, 1):
        m.slab([(1.42 * side, -1.35), (0.98 * side, -1.35), (0.3 * side, 1.6), (0.62 * side, 1.6)], -0.36, -0.2,
               tone=EDGE, bevel=0.05)
        m.slab([(1.56 * side, -1.28), (1.3 * side, -1.28), (0.86 * side, 0.6), (1.04 * side, 0.6)], -0.3, -0.2,
               tone=DARK, bevel=0.04)
        m.slab([(0.3 * side, -1.95), (1.05 * side, -1.95), (0.9 * side, -1.62), (0.3 * side, -1.62)], -0.4, -0.2,
               tone=DARK, bevel=0.06)
    # One channel to the point, broken twice and thinning; a socket where it starts and a hooked slot at each side.
    for y0, y1, wide in ((-0.95, -0.05, 0.17), (0.12, 0.95, 0.12), (1.12, 1.95, 0.07)):
        m.strip((0.0, y0), (0.0, y1), wide, -0.265, -0.2)
    for k in range(8):
        a, b = math.tau * (k + 0.1) / 8, math.tau * (k + 0.9) / 8
        m.strip((0.3 * math.cos(a), -1.35 + 0.3 * math.sin(a)), (0.3 * math.cos(b), -1.35 + 0.3 * math.sin(b)), 0.075,
                -0.265, -0.2)
    for side in (-1, 1):
        m.strip((0.72 * side, -1.45), (0.72 * side, -0.75), 0.08, -0.255, -0.2)
        m.strip((0.72 * side, -0.75), (0.34 * side, 0.1), 0.08, -0.255, -0.2)
    # The back and the flanks carry only a thread of it.
    m.strip((0.0, -1.7), (0.0, 1.35), 0.09, 0.5, 0.57)
    for side in (-1, 1):
        for y in (-1.25, -0.35, 0.55):
            m.strip((0.2 * side, y), (0.72 * side, y - 0.3), 0.06, 0.37, 0.4)
    for side in (-1, 1):
        m.strip((1.55 * side, -1.3), (0.98 * side, 0.55), 0.06, -0.05, 0.05)
    return m


def arc(r, a, z):
    return (r * math.cos(a), r * math.sin(a), z)


def sector(m, r0, r1, a0, a1, z0, z1, mat=STONE, tone=FACE, bevel=0.0, steps=3, lean=0.0):
    """A block of a ring: radii r0..r1, angles a0..a1; its top rises by `lean` toward the inside."""
    angles = [a0 + (a1 - a0) * k / steps for k in range(steps + 1)]
    low = [arc(r1, a, z0) for a in angles] + [arc(r0, a, z0) for a in reversed(angles)]
    high = [arc(r1, a, z1) for a in angles] + [arc(r0, a, z1 + lean) for a in reversed(angles)]
    m.solid([low, high], mat, tone, bevel)


def dish():
    """Ten blocks round the lens, no higher than a step, light in the joints."""
    m = Part("dish")
    for k in range(10):
        a0 = math.tau * k / 10 + 0.035
        a1 = math.tau * (k + 1) / 10 - 0.035
        sector(m, 1.72, 2.55 + (0.12 if k % 2 == 0 else 0.0), a0, a1, -0.2, 0.12 + 0.05 * ((k * 3) % 4 == 0),
               tone=DARK if k % 3 == 1 else FACE, bevel=0.035, lean=0.06)
        a = math.tau * k / 10
        m.strip((1.72 * math.cos(a), 1.72 * math.sin(a)), (2.5 * math.cos(a), 2.5 * math.sin(a)), 0.07, -0.05, 0.06)
    for k in range(20):
        sector(m, 1.6, 1.69, math.tau * k / 20 + 0.01, math.tau * (k + 1) / 20 - 0.01, -0.05, 0.1, SEAM, steps=1)
    return m


def lens():
    """A shallow dome of dark glass."""
    m = Part("lens")
    rings = []
    for k in range(5):
        t = math.pi * 0.5 * k / 5
        r = 1.6 * math.cos(t)
        rings.append([arc(r, math.tau * j / 28, 0.02 + 0.17 * math.sin(t)) for j in range(28)])
    m.solid(rings, LENS, smooth=True)
    return m


def key():
    """A ring broken into three, the light on its inner side."""
    m = Part("key")
    for start, span in ((0.1, 1.75), (2.2, 1.6), (4.15, 1.75)):
        sector(m, 1.55, 1.95, start, start + span, -0.17, 0.17, tone=DARK, bevel=0.055, steps=7)
        sector(m, 1.66, 1.82, start + 0.25, start + span - 0.25, 0.12, 0.27, tone=FACE, bevel=0.03, steps=5)
        sector(m, 1.5, 1.57, start + 0.1, start + span - 0.1, -0.045, 0.045, SEAM, steps=7)
        a = start + span * 0.5
        # A fang pointing down at the lens from each piece.
        tip = Vector(arc(1.42, a, -0.95))
        base = [arc(1.62, a - 0.11, -0.12), arc(1.9, a - 0.11, -0.12), arc(1.9, a + 0.11, -0.12), arc(1.62, a + 0.11, -0.12)]
        m.solid([base, [tuple(tip + (Vector(p) - Vector(arc(1.76, a, -0.12))) * 0.15) for p in base]], tone=FACE, bevel=0.03)
    return m


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir = argv[argv.index("--out") + 1] if "--out" in argv else "mods/core/models"
    os.makedirs(out_dir, exist_ok=True)
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    objects = [build().make() for build in (petal, dish, lens, key)]
    for o in bpy.context.scene.objects:
        o.select_set(o in objects)
    path = os.path.join(out_dir, "gun_sight.glb")
    props = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
    colors = {"export_vertex_color": "ACTIVE"} if "export_vertex_color" in props else {}
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_normals=True, export_texcoords=False, export_animations=False, **colors)
    print("[models] gun_sight: %s triangles -> %s" % (" + ".join(
        str(sum(len(p.vertices) - 2 for p in o.data.polygons)) for o in objects), path))


if __name__ == "__main__":
    main()
