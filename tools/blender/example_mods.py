"""Builds the models of the big example mods (mods_src/example_defense, example_bellringer, example_saltflat) and
exports them as .glb into each mod's models/ folder.

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/example_mods.py [-- defense bellringer saltflat]

Chunky low-poly masses in faded natural colours, like the game's own. Metres, origin on the ground, the front faces
Blender +Y (Godot -Z). Materials named `body` take the colour of the definition in the game, ones named `neon` glow.
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

STONE = (0.16, 0.17, 0.2)
STONE_DARK = (0.075, 0.08, 0.1)
IRON = (0.05, 0.055, 0.065)
WOOD = (0.12, 0.08, 0.05)
BRONZE = (0.3, 0.19, 0.08)
CLOTH = (0.07, 0.085, 0.13)
SKIN = (0.32, 0.22, 0.18)
SALT = (0.56, 0.54, 0.52)
SALT_DARK = (0.3, 0.27, 0.28)
WARM = (1.0, 0.62, 0.22)
COLD = (0.35, 0.75, 1.0)


def clear():
    for block in (bpy.data.objects, bpy.data.meshes, bpy.data.materials, bpy.data.actions):
        for item in list(block):
            block.remove(item)


def material(name, color, glow=0.0):
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*color, 1.0)
    shader.inputs["Roughness"].default_value = 0.85
    if glow > 0.0:
        shader.inputs["Emission Color"].default_value = (*color, 1.0)
        shader.inputs["Emission Strength"].default_value = glow
    return mat


class Part:
    """One mesh object, made of rough blocks, balls and drums, each with a material."""

    def __init__(self, name, origin=(0.0, 0.0, 0.0), seed=None):
        self.name = name
        self.origin = Vector(origin)
        self.bm = bmesh.new()
        self.mats = []
        self.rng = random.Random(seed or name)

    def _paint(self, verts, mat):
        if mat not in self.mats:
            self.mats.append(mat)
        index = self.mats.index(mat)
        for face in {f for v in verts for f in v.link_faces}:
            face.material_index = index

    def _rough(self, verts, amount):
        for v in verts:
            v.co += Vector((self.rng.uniform(-amount, amount) for _ in range(3)))

    def box(self, size, at, mat, turn=0.0, tilt=0.0, rough=0.0):
        place = (Matrix.Translation(Vector(at) - self.origin) @ Matrix.Rotation(turn, 4, "Z")
                 @ Matrix.Rotation(tilt, 4, "X") @ Matrix.Diagonal((*size, 1.0)))
        made = bmesh.ops.create_cube(self.bm, size=1.0, matrix=place)
        self._rough(made["verts"], rough)
        self._paint(made["verts"], mat)

    def ball(self, size, at, mat, detail=2, rough=0.0):
        place = Matrix.Translation(Vector(at) - self.origin) @ Matrix.Diagonal((*size, 1.0))
        made = bmesh.ops.create_icosphere(self.bm, subdivisions=detail, radius=0.5, matrix=place)
        self._rough(made["verts"], rough)
        self._paint(made["verts"], mat)

    def drum(self, low, high, height, at, mat, sides=8, tilt=0.0, turn=0.0, rough=0.0):
        """A tapered drum standing on `at`: radius `low` below, `high` above."""
        place = (Matrix.Translation(Vector(at) - self.origin) @ Matrix.Rotation(turn, 4, "Z")
                 @ Matrix.Rotation(tilt, 4, "X") @ Matrix.Translation((0.0, 0.0, height / 2.0)))
        made = bmesh.ops.create_cone(self.bm, cap_ends=True, segments=sides, radius1=low, radius2=max(high, 0.001),
                                     depth=height, matrix=place)
        self._rough(made["verts"], rough)
        self._paint(made["verts"], mat)

    def build(self, parent=None):
        mesh = bpy.data.meshes.new(self.name)
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces[:])
        self.bm.to_mesh(mesh)
        self.bm.free()
        for mat in self.mats:
            mesh.materials.append(mat)
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        if parent:
            obj.parent = parent
            obj.location = self.origin - parent.get("origin_world", Vector((0, 0, 0))) if False else self.origin
        else:
            obj.location = self.origin
        return obj


def export(mod, name, animations=False):
    path = os.path.join(ROOT, "mods_src", mod, "models", name + ".glb")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True,
                              export_animations=animations, export_animation_mode="ACTIONS",
                              export_apply=False)
    print("wrote", path)


# --- example_defense: the lamp, the pad and two towers ----------------------------------------------


def lamp():
    clear()
    stone, dark = material("stone", STONE), material("stone_dark", STONE_DARK)
    iron, neon = material("iron", IRON), material("neon_warm", WARM, 3.0)
    p = Part("lamp")
    p.drum(1.45, 1.3, 0.35, (0, 0, 0), dark, sides=8, rough=0.04)
    p.drum(1.1, 0.85, 0.5, (0, 0, 0.32), stone, sides=8, rough=0.05)
    p.drum(0.42, 0.34, 0.9, (0, 0, 0.8), dark, sides=6, rough=0.02)
    p.drum(0.62, 0.78, 0.22, (0, 0, 1.68), iron, sides=8)
    p.ball((0.95, 0.95, 1.15), (0, 0, 2.45), neon, detail=1)
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        p.box((0.11, 0.11, 1.35), (math.cos(a) * 0.62, math.sin(a) * 0.62, 2.5), iron, turn=a)
    p.drum(0.85, 0.2, 0.5, (0, 0, 3.15), iron, sides=8, rough=0.02)
    p.ball((0.26, 0.26, 0.26), (0, 0, 3.72), iron, detail=1)
    p.build()
    export("example_defense", "lamp")


def pad():
    clear()
    dark, stone = material("stone_dark", STONE_DARK), material("stone", STONE)
    p = Part("pad")
    p.drum(0.95, 0.9, 0.1, (0, 0, -0.02), dark, sides=10, rough=0.02)
    for k in range(4):
        a = k * math.pi / 2
        p.box((0.34, 0.2, 0.14), (math.cos(a) * 0.74, math.sin(a) * 0.74, 0.08), stone, turn=a + math.pi / 2,
              rough=0.02)
    p.build()
    export("example_defense", "pad")


def gun():
    clear()
    stone, dark = material("stone", STONE), material("stone_dark", STONE_DARK)
    iron, neon = material("iron", IRON), material("neon_cold", COLD, 2.5)
    p = Part("gun")
    p.drum(0.72, 0.56, 0.5, (0, 0, 0), dark, sides=7, rough=0.05)
    p.drum(0.46, 0.4, 0.85, (0, 0, 0.45), stone, sides=7, rough=0.05)
    p.ball((0.95, 0.95, 0.75), (0, 0, 1.55), stone, detail=2, rough=0.04)
    # The barrel and two sockets for eyes: it looks where it shoots.
    p.drum(0.2, 0.17, 0.7, (0, 0.3, 1.55), iron, sides=8, tilt=-math.pi / 2)
    p.drum(0.24, 0.24, 0.12, (0, 0.95, 1.55), dark, sides=8, tilt=-math.pi / 2)
    for side in (-0.2, 0.2):
        p.ball((0.13, 0.1, 0.13), (side, 0.43, 1.76), neon, detail=1)
    p.build()
    export("example_defense", "gun")


def frost():
    clear()
    dark, stone = material("stone_dark", STONE_DARK), material("stone", STONE)
    neon, pale = material("neon_cold", COLD, 2.0), material("rime", (0.42, 0.5, 0.58))
    p = Part("frost")
    p.drum(0.75, 0.58, 0.4, (0, 0, 0), dark, sides=6, rough=0.05)
    for k in range(3):
        a = k * 2 * math.pi / 3 + 0.5
        p.box((0.24, 0.3, 1.3), (math.cos(a) * 0.45, math.sin(a) * 0.45, 0.95), stone, turn=a + math.pi / 2,
              tilt=-0.24, rough=0.04)
    p.drum(0.05, 0.34, 0.6, (0, 0, 0.95), neon, sides=6)
    p.drum(0.34, 0.02, 0.75, (0, 0, 1.55), neon, sides=6)
    for k in range(5):
        a = k * 2 * math.pi / 5
        p.drum(0.11, 0.01, 0.42, (math.cos(a) * 0.55, math.sin(a) * 0.55, 0.3), pale, sides=5,
               tilt=math.sin(a) * -0.4)
    p.build()
    export("example_defense", "frost")


def defense():
    lamp()
    pad()
    gun()
    frost()


BUILDERS = {"defense": defense}

wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(BUILDERS)
for name in wanted:
    BUILDERS[name]()
