"""Builds the models of the big example mods (mods_src/example_defense, example_bellringer, example_saltflat) and
exports them as .glb into each mod's models/ folder.

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/example_mods.py [-- defense bellringer saltflat]

Chunky low-poly masses in faded natural colours, like the game's own. Metres, origin on the ground, the front faces
Blender +Y (Godot -Z). Materials named `body` take the colour of the definition in the game, ones named `neon` glow.
"""

import json
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vat  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

STONE = (0.16, 0.17, 0.2)
STONE_DARK = (0.075, 0.08, 0.1)
IRON = (0.05, 0.055, 0.065)
WOOD = (0.12, 0.08, 0.05)
BRONZE = (0.46, 0.22, 0.05)
CLOTH = (0.07, 0.085, 0.13)
SKIN = (0.32, 0.22, 0.18)
SALT = (0.56, 0.54, 0.52)
SALT_DARK = (0.3, 0.27, 0.28)
WARM = (1.0, 0.62, 0.22)
COLD = (0.35, 0.75, 1.0)


def clear():
    for block in (bpy.data.objects, bpy.data.meshes, bpy.data.armatures, bpy.data.materials, bpy.data.actions):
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
        # For a model baked with vat.py: the bone every vertex moves with, set by `bone` as parts are added.
        self.bone = ""
        self.weights = []
        self.rng = random.Random(seed or name)

    def _paint(self, verts, mat):
        if mat not in self.mats:
            self.mats.append(mat)
        index = self.mats.index(mat)
        self.weights += [self.bone] * len(verts)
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

    def build(self):
        mesh = bpy.data.meshes.new(self.name)
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces[:])
        self.bm.to_mesh(mesh)
        self.bm.free()
        for mat in self.mats:
            mesh.materials.append(mat)
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.location = self.origin
        return obj


def export(mod, name, animations=False):
    path = os.path.join(ROOT, "mods_src", mod, "models", name + ".glb")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True,
                              export_animations=animations, export_animation_mode="NLA_TRACKS",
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


# --- example_bellringer: the hero, his skeleton and his clips ---------------------------------------

# Bone: (head, tail, parent). The front faces +Y, so his right hand is at +X.
BELL_BONES = {
    "root": ((0, 0, 0), (0, 0, 0.2), ""),
    "hips": ((0, 0, 0.82), (0, 0, 1.0), "root"),
    "chest": ((0, 0, 1.0), (0, 0, 1.38), "hips"),
    "head": ((0, 0, 1.4), (0, 0, 1.75), "chest"),
    "arm.R": ((0.36, 0, 1.34), (0.44, 0, 0.72), "chest"),
    "arm.L": ((-0.36, 0, 1.34), (-0.44, 0, 0.72), "chest"),
    "leg.R": ((0.16, 0, 0.82), (0.16, 0, 0.05), "hips"),
    "leg.L": ((-0.16, 0, 0.82), (-0.16, 0, 0.05), "hips"),
    "bell": ((0, -0.3, 1.5), (0, -0.34, 0.85), "chest"),
}


def bell_parts():
    """The body as one mesh per bone, in the rest pose."""
    cloth, dark = material("cloth", CLOTH), material("stone_dark", STONE_DARK)
    iron, skin = material("iron", IRON), material("skin", SKIN)
    bronze, wood = material("bronze", BRONZE), material("wood", WOOD)
    eyes = material("eyes", WARM, 2.0)
    parts = {}

    def part(bone):
        parts[bone] = Part(bone)
        return parts[bone]

    p = part("hips")
    p.drum(0.44, 0.3, 0.55, (0, 0, 0.45), cloth, sides=9, rough=0.02)
    p.drum(0.33, 0.33, 0.12, (0, 0, 0.94), wood, sides=9)
    p.box((0.12, 0.06, 0.12), (0, 0.31, 1.0), bronze)
    p = part("chest")
    p.drum(0.3, 0.38, 0.4, (0, 0, 1.02), cloth, sides=9, rough=0.02)
    p.ball((0.86, 0.56, 0.34), (0, 0, 1.36), dark, detail=2, rough=0.02)
    # The straps and the yoke the bell hangs from.
    for side in (-0.2, 0.2):
        p.box((0.08, 0.08, 0.62), (side, 0.27, 1.24), wood, tilt=0.14)
    p.box((0.7, 0.1, 0.1), (0, -0.3, 1.52), wood)
    p = part("head")
    p.ball((0.5, 0.52, 0.52), (0, -0.03, 1.64), cloth, detail=2, rough=0.025)
    p.drum(0.24, 0.03, 0.3, (0, -0.1, 1.77), cloth, sides=7, tilt=0.55)
    p.ball((0.32, 0.22, 0.34), (0, 0.16, 1.6), dark, detail=2)
    p.ball((0.22, 0.14, 0.16), (0, 0.22, 1.54), skin, detail=1)
    for side in (-0.07, 0.07):
        p.ball((0.05, 0.04, 0.035), (side, 0.27, 1.63), eyes, detail=1)
    for side, bone in ((1.0, "arm.R"), (-1.0, "arm.L")):
        p = part(bone)
        p.ball((0.28, 0.3, 0.26), (side * 0.38, 0, 1.33), dark, detail=1, rough=0.02)
        p.drum(0.14, 0.1, 0.46, (side * 0.42, 0, 0.86), cloth, sides=7, rough=0.01)
        p.ball((0.17, 0.19, 0.2), (side * 0.44, 0.01, 0.8), wood, detail=1)
    # The tuning rod in the right hand: a short grip and a fork.
    p = parts["arm.R"]
    p.drum(0.035, 0.035, 0.34, (0.45, 0.04, 0.8), iron, sides=6, tilt=-math.pi / 2)
    p.box((0.18, 0.05, 0.05), (0.45, 0.39, 0.8), bronze)
    for side in (-0.07, 0.07):
        p.box((0.045, 0.34, 0.045), (0.45 + side, 0.55, 0.8), bronze)
    for side, bone in ((1.0, "leg.R"), (-1.0, "leg.L")):
        p = part(bone)
        p.drum(0.12, 0.13, 0.62, (side * 0.16, 0, 0.18), dark, sides=7)
        p.box((0.22, 0.34, 0.2), (side * 0.16, 0.04, 0.1), wood, rough=0.015)
    # The bell on his back: crown, waist, flaring lip and the clapper.
    p = part("bell")
    p.drum(0.07, 0.07, 0.14, (0, -0.42, 1.42), iron, sides=6)
    p.ball((0.52, 0.52, 0.34), (0, -0.44, 1.32), bronze, detail=2)
    p.drum(0.3, 0.26, 0.4, (0, -0.44, 0.94), bronze, sides=12)
    p.drum(0.4, 0.3, 0.14, (0, -0.44, 0.82), bronze, sides=12)
    p.drum(0.41, 0.41, 0.045, (0, -0.44, 0.8), iron, sides=12)
    p.ball((0.14, 0.14, 0.16), (0, -0.44, 0.76), iron, detail=1)
    return parts


def skeleton(bones):
    data = bpy.data.armatures.new("skeleton")
    rig = bpy.data.objects.new("skeleton", data)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (head, tail, parent) in bones.items():
        bone = data.edit_bones.new(name)
        bone.head, bone.tail = head, tail
        if parent:
            bone.parent = data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    return rig


def skin(rig, parts):
    """Every part moves with its own bone, rigidly: a puppet of solid pieces."""
    for bone, part in parts.items():
        obj = part.build()
        group = obj.vertex_groups.new(name=bone)
        group.add([v.index for v in obj.data.vertices], 1.0, "REPLACE")
        obj.parent = rig
        obj.modifiers.new("skeleton", "ARMATURE").object = rig


def clip(rig, name, poses):
    """`poses`: seconds -> {bone: (x, y, z) degrees about the model's axes, "lift": metres of the hips}."""
    action = bpy.data.actions.new(name)
    rig.animation_data_create()
    rig.animation_data.action = action
    moved = sorted({bone for pose in poses.values() for bone in pose if bone != "lift"})
    for seconds, pose in sorted(poses.items()):
        frame = 1 + round(seconds * 30)
        for bone in moved:
            posed = rig.pose.bones[bone]
            rest = posed.bone.matrix_local.to_3x3()
            x, y, z = (math.radians(a) for a in pose.get(bone, (0, 0, 0)))
            turn = Matrix.Rotation(z, 3, "Z") @ Matrix.Rotation(y, 3, "Y") @ Matrix.Rotation(x, 3, "X")
            posed.rotation_mode = "QUATERNION"
            posed.rotation_quaternion = (rest.inverted() @ turn @ rest).to_quaternion()
            posed.keyframe_insert("rotation_quaternion", frame=frame)
        hips = rig.pose.bones["hips"]
        hips.location = hips.bone.matrix_local.to_3x3().inverted() @ Vector((0, 0, pose.get("lift", 0.0)))
        hips.keyframe_insert("location", frame=frame)
    track = rig.animation_data.nla_tracks.new()
    track.name = name
    track.strips.new(name, 1, action)
    rig.animation_data.action = None
    for posed in rig.pose.bones:
        posed.location = (0, 0, 0)
        posed.rotation_quaternion = (1, 0, 0, 0)


def stride(seconds, legs, arms, lean, bob, sway):
    """A looping walk or run: a turn about X swings a hanging limb forward (+) or back (-)."""
    poses = {}
    for k in range(5):
        phase = k * math.pi / 2
        swing = math.sin(phase)
        poses[seconds * k / 4] = {"leg.R": (legs * swing, 0, 0), "leg.L": (-legs * swing, 0, 0),
                                  "arm.R": (arms * 0.3, 0, 0), "arm.L": (-arms * swing, 0, 0),
                                  "chest": (-lean, 0, 4 * swing), "head": (lean * 0.6, 0, -3 * swing),
                                  "bell": (lean + sway * math.cos(phase * 2), sway * swing, 0),
                                  "lift": bob * abs(math.cos(phase))}
    return poses


def bellringer_clips(rig):
    clip(rig, "idle", {
        0.0: {"chest": (0, 0, 0), "bell": (0, 0, 0), "arm.R": (8, 0, 0), "arm.L": (0, 0, 0), "lift": 0.0},
        1.5: {"chest": (-2.5, 0, 0), "bell": (4, 3, 0), "arm.R": (12, 0, 0), "arm.L": (3, -3, 0), "lift": -0.018},
        3.0: {"chest": (0, 0, 0), "bell": (0, 0, 0), "arm.R": (8, 0, 0), "arm.L": (0, 0, 0), "lift": 0.0}})
    clip(rig, "walk", stride(1.1, 24, 18, 5, 0.04, 5))
    clip(rig, "run", stride(0.62, 46, 40, 14, 0.09, 11))
    crouched = {"leg.R": (38, 0, 0), "leg.L": (38, 0, 0), "chest": (-26, 0, 0), "head": (18, 0, 0),
                "arm.R": (30, 0, 0), "arm.L": (30, 0, 0), "bell": (26, 0, 0), "lift": -0.2}
    air = {"leg.R": (26, 0, 0), "leg.L": (-10, 0, 0), "arm.R": (20, 18, 0), "arm.L": (10, -30, 0),
           "chest": (-6, 0, 0), "bell": (-18, 0, 0), "head": (0, 0, 0), "lift": 0.0}
    clip(rig, "jump", {0.0: {"leg.R": (20, 0, 0), "chest": (-14, 0, 0), "lift": -0.1}, 0.25: air})
    clip(rig, "fall", {0.0: air, 0.4: {**air, "bell": (-30, 0, 0), "arm.L": (10, -46, 0)}, 0.8: air})
    clip(rig, "land", {0.0: crouched, 0.35: {"bell": (-6, 0, 0), "lift": 0.0}})
    clip(rig, "dash", {0.0: {"chest": (-30, 0, 0), "head": (24, 0, 0), "leg.R": (42, 0, 0), "leg.L": (-34, 0, 0),
                             "bell": (38, 0, 0), "arm.L": (-30, 0, 0), "lift": -0.08},
                       0.3: {"chest": (-10, 0, 0), "bell": (10, 0, 0), "lift": 0.0}})
    clip(rig, "draw", {0.0: {"arm.R": (8, 0, 0), "chest": (0, 0, 0)},
                       0.45: {"arm.R": (96, 0, 0), "arm.L": (70, 30, 0), "chest": (6, 0, -10), "bell": (-6, 0, 0)}})
    clip(rig, "attack", {0.0: {"arm.R": (100, 0, 0), "chest": (6, 0, -10), "bell": (0, 0, 0)},
                         0.1: {"arm.R": (74, 0, 0), "chest": (-12, 0, 8), "bell": (16, 6, 0)},
                         0.45: {"arm.R": (8, 0, 0), "chest": (0, 0, 0), "bell": (-6, -3, 0)}})
    clip(rig, "attack_heavy", {0.0: {"arm.R": (8, 0, 0), "arm.L": (0, 0, 0), "chest": (0, 0, 0)},
                               0.3: {"arm.R": (160, 0, 0), "arm.L": (160, 0, 0), "chest": (16, 0, 0),
                                     "bell": (-24, 0, 0), "lift": 0.03},
                               0.55: {"arm.R": (20, 0, 0), "arm.L": (20, 0, 0), "chest": (-30, 0, 0),
                                      "bell": (34, 10, 0), "lift": -0.14},
                               1.0: {"arm.R": (8, 0, 0), "arm.L": (0, 0, 0), "chest": (0, 0, 0), "bell": (0, 0, 0)}})
    clip(rig, "death", {0.0: {"chest": (0, 0, 0), "lift": 0.0},
                        0.5: {**crouched, "head": (-16, 0, 0)},
                        1.1: {"hips": (78, 0, 0), "chest": (10, 0, 0), "leg.R": (-60, 0, 0), "leg.L": (-72, 0, 0),
                              "arm.R": (30, 40, 0), "arm.L": (20, -50, 0), "head": (-10, 0, 20),
                              "bell": (-20, 0, 0), "lift": -0.55}})


def bellringer():
    clear()
    bpy.context.scene.render.fps = 30
    rig = skeleton(BELL_BONES)
    skin(rig, bell_parts())
    bellringer_clips(rig)
    export("example_bellringer", "bellringer", animations=True)


# --- example_saltflat: its pieces, its props and the salt idol ----------------------------------------

BRINE = (0.2, 0.22, 0.24)


def salt_mats():
    return (material("salt", SALT), material("salt_dark", SALT_DARK), material("stone_dark", STONE_DARK))


def crystals(p, at, count, height, spread, mat, sides=5):
    """A cluster of leaning spikes; returns the boxes (Blender centre and size) of the ones worth running into."""
    boxes = []
    for k in range(count):
        a = p.rng.uniform(0, 2 * math.pi)
        r = 0.0 if k == 0 else p.rng.uniform(0.3, spread)
        h = height if k == 0 else height * p.rng.uniform(0.3, 0.75)
        x, y = at[0] + math.cos(a) * r, at[1] + math.sin(a) * r
        wide = 0.12 + h * 0.13
        p.drum(wide, 0.02, h, (x, y, at[2] - 0.15), mat, sides=sides, tilt=p.rng.uniform(-0.22, 0.22),
               turn=p.rng.uniform(0, 6.3), rough=wide * 0.12)
        if h > 1.2:
            boxes.append(((x, y, at[2] + h * 0.3), (wide * 1.3, wide * 1.3, h * 0.6)))
    return boxes


def heightfield(w, d, height):
    """The heights of a piece of w x d blocks, a sample a metre, 0.0 along the border. height(x, z) in Godot's
    space, the piece's middle at 0."""
    out = []
    for j in range(d * 10 + 1):
        for i in range(w * 10 + 1):
            x, z = i - w * 5.0, j - d * 5.0
            edge = min(i, j, w * 10 - i, d * 10 - j)
            out.append(round(height(x, z) * min(1.0, max(0.0, (edge - 0.0) / 3.0)), 3))
    return out


def crust(x, z, amount):
    """Salt polygons: low ridges along the cracks between them."""
    a = math.sin(x * 1.3 + math.sin(z * 0.7)) * math.sin(z * 1.1 + math.sin(x * 0.9))
    return amount * max(0.0, 1.0 - abs(a) * 4.0)


def godot_boxes(boxes):
    """Blender (centre, size) to blocks.json's [cx, cy, cz, sx, sy, sz] in Godot's space."""
    return [[round(v, 2) for v in (c[0], c[2], -c[1], s[0], s[2], s[1])] for c, s in boxes]


def salt_pieces():
    pieces = []
    folder = os.path.join(ROOT, "mods_src", "example_saltflat", "level")
    os.makedirs(folder, exist_ok=True)

    def piece(name, size, weight, tags, height, props=None, water=None):
        entry = {"id": "example_saltflat_" + name, "size": size, "weight": weight, "tags": tags,
                 "heights": heightfield(size[0], size[1], height)}
        if water is not None:
            entry["water_level"] = water
        if props:
            clear()
            p = Part(name)
            entry["boxes"] = godot_boxes(props(p))
            p.build()
            bpy.ops.export_scene.gltf(filepath=os.path.join(folder, name + ".glb"), export_format="GLB",
                                      export_yup=True, export_animations=False)
            entry["glb"] = name + ".glb"
        pieces.append(entry)

    piece("crust", [1, 1], 4.0, ["terrain"], lambda x, z: crust(x, z, 0.14))

    def ridge(p):
        pale, dim, _ = salt_mats()
        boxes = []
        for x, y, h in ((-5.0, 1.0, 1.6), (1.0, -0.5, 2.4), (6.0, -2.0, 1.4)):
            boxes += crystals(p, (x, y, 0.9), 5, h, 1.6, pale if h < 2.0 else dim)
        return boxes

    piece("ridge", [2, 2], 2.0, ["terrain"],
          lambda x, z: max(0.0, 1.15 - abs(z - x * 0.25) * 0.32) + crust(x, z, 0.12), ridge)

    def spires(p):
        pale, dim, _ = salt_mats()
        return crystals(p, (-1.0, 1.0, 0.0), 7, 6.5, 2.6, pale) + crystals(p, (2.5, -2.0, 0.0), 4, 3.0, 1.2, dim)

    piece("spires", [1, 1], 1.6, ["rocks"], lambda x, z: crust(x, z, 0.1), spires)

    piece("pool", [2, 2], 1.4, ["water"],
          lambda x, z: -0.75 * max(0.0, 1.0 - math.hypot(x, z) / 7.5) + crust(x, z, 0.08), water=-0.2)

    def colossus(p):
        pale, dim, dark = salt_mats()
        # A head as big as a house, sunk to the cheeks and leaning: it was here before the sea left.
        p.box((8.0, 6.5, 7.5), (0, 0, 3.0), pale, tilt=0.12, turn=0.2, rough=0.55)
        p.box((8.6, 2.2, 1.5), (-0.6, 3.2, 5.2), dim, tilt=0.12, turn=0.2, rough=0.25)
        for side in (-2.0, 1.9):
            p.ball((1.9, 1.2, 1.3), (side - 0.7, 3.4, 4.1), dark, detail=2, rough=0.12)
        p.box((1.3, 1.6, 2.8), (-0.8, 3.7, 2.8), dim, tilt=0.12, turn=0.2, rough=0.15)
        p.box((3.8, 0.9, 0.55), (-0.8, 3.45, 0.9), dark, turn=0.2, rough=0.1)
        boxes = [((0, 0, 2.6), (8.0, 6.4, 5.6))]
        for x, y, h in ((-4.5, -1.0, 6.0), (4.6, 1.5, 4.0), (1.0, -4.0, 5.0)):
            boxes += crystals(p, (x, y, 0.0), 6, h, 2.0, pale)
        crystals(p, (0.2, -0.4, 6.4), 8, 3.2, 3.0, dim)
        return boxes

    piece("colossus", [3, 3], 1.0, ["structure"], lambda x, z: crust(x, z, 0.1), colossus)

    with open(os.path.join(folder, "blocks.json"), "w") as f:
        json.dump({"block_size": 10.0, "sample_step": 1.0, "pieces": pieces}, f, separators=(",", ":"))
    print("wrote", folder, len(pieces), "pieces")


def trader():
    clear()
    pale, dim, dark = salt_mats()
    wood, cloth = material("wood", WOOD), material("cloth", CLOTH)
    warm = material("neon_warm", WARM, 2.0)
    p = Part("trader")
    p.box((2.0, 0.7, 0.16), (0, 0.5, 0.92), wood, rough=0.02)
    for x in (-0.85, 0.85):
        for y in (0.2, 0.75):
            p.box((0.12, 0.12, 0.9), (x, y, 0.42), wood)
        p.box((0.12, 0.12, 2.3), (x * 1.08, -0.45, 1.05), wood)
    p.box((2.5, 1.5, 0.1), (0, 0.05, 2.22), cloth, tilt=0.16, rough=0.03)
    # The trader: a small hooded heap behind the counter, two eyes in the dark of the hood.
    p.drum(0.55, 0.3, 1.1, (0, -0.25, 0), cloth, sides=8, rough=0.05)
    p.ball((0.66, 0.62, 0.66), (0, -0.2, 1.35), cloth, detail=2, rough=0.04)
    p.ball((0.4, 0.2, 0.4), (0, 0.04, 1.32), dark, detail=2)
    for x in (-0.09, 0.09):
        p.ball((0.07, 0.04, 0.05), (x, 0.14, 1.38), warm, detail=1)
    for x, h in ((-0.6, 0.3), (-0.3, 0.18), (0.55, 0.36)):
        crystals(p, (x, 0.5, 1.12), 3, h, 0.18, pale)
    p.build()
    export("example_saltflat", "trader")


def altar():
    clear()
    pale, dim, dark = salt_mats()
    p = Part("altar")
    p.drum(1.5, 1.35, 0.3, (0, 0, -0.1), dark, sides=9, rough=0.05)
    p.drum(0.9, 0.7, 0.7, (0, 0, 0.18), dim, sides=7, rough=0.06)
    p.drum(1.0, 1.0, 0.18, (0, 0, 0.86), dark, sides=7, rough=0.03)
    for k in range(5):
        a = k * 2 * math.pi / 5
        crystals(p, (math.cos(a) * 1.15, math.sin(a) * 1.15, 0.1), 3, 1.7, 0.25, pale)
    # A mask on the front: the one that will come.
    p.box((0.62, 0.12, 0.6), (0, 0.84, 0.55), pale, rough=0.04)
    for x in (-0.15, 0.15):
        p.ball((0.17, 0.1, 0.13), (x, 0.9, 0.66), dark, detail=1)
    p.box((0.09, 0.08, 0.24), (0, 0.91, 0.42), dark)
    p.build()
    export("example_saltflat", "altar")


def salt_idol():
    """A pillar of salt that got up. Baked with vat.py, as every enemy is."""
    clear()
    pale, dim, dark = salt_mats()
    p = Part("salt_idol", seed="idol")
    p.bone = "legs"
    for x in (-0.62, 0.62):
        p.box((0.72, 0.85, 1.15), (x, 0.0, 0.55), dim, rough=0.09)
        p.box((0.95, 1.15, 0.34), (x, 0.12, 0.17), pale, rough=0.07)
    p.bone = "body"
    p.box((1.7, 1.05, 0.7), (0, 0, 1.4), dim, rough=0.11)
    p.box((2.15, 1.3, 0.85), (0, 0, 2.12), pale, turn=0.07, rough=0.14)
    p.box((2.5, 1.35, 0.7), (0, -0.06, 2.82), pale, turn=-0.05, rough=0.15)
    # Cracks of the crust: dark wounds it is split by.
    p.box((0.09, 0.06, 1.3), (0.28, 0.68, 2.25), dark, turn=0.07)
    p.box((0.6, 0.06, 0.08), (0.05, 0.69, 2.02), dark, turn=0.07)
    for x, h in ((-1.0, 1.4), (-0.55, 0.9), (0.95, 1.7), (0.3, 1.0)):
        crystals(p, (x, -0.55, 2.7), 2, h, 0.3, pale)
    p.bone = "head"
    p.box((1.15, 0.95, 1.05), (0, 0.22, 3.72), pale, rough=0.09)
    p.box((1.4, 0.34, 0.28), (0, 0.72, 4.02), dim, rough=0.07)
    for x in (-0.29, 0.29):
        p.ball((0.36, 0.3, 0.3), (x, 0.66, 3.79), dark, detail=2, rough=0.03)
        p.ball((0.07, 0.05, 0.07), (x, 0.8, 3.79), material("eyes_cold", (0.75, 0.9, 1.0), 2.5), detail=1)
    p.box((0.22, 0.3, 0.42), (0, 0.76, 3.55), dim, rough=0.04)
    for k in range(7):
        a = -1.5 + k * 0.5
        p.drum(0.14, 0.01, 0.55 + 0.45 * (k % 2 == 0), (math.sin(a) * 0.55, 0.1, 4.18 - abs(a) * 0.12), dim,
               sides=5, tilt=-0.12, turn=0.0, rough=0.02)
    p.bone = "jaw"
    p.box((0.9, 0.55, 0.3), (0, 0.5, 3.12), dim, rough=0.06)
    for x in (-0.28, -0.09, 0.1, 0.29):
        p.drum(0.06, 0.005, 0.2, (x, 0.72, 3.22), pale, sides=4)
    for side, name in ((1.0, "arm.R"), (-1.0, "arm.L")):
        p.bone = name
        p.box((0.75, 0.75, 0.65), (side * 1.5, 0, 2.9), dim, rough=0.12)
        p.box((0.45, 0.5, 1.15), (side * 1.66, 0.05, 2.12), pale, turn=side * 0.1, rough=0.08)
        p.box((0.7, 0.75, 1.1), (side * 1.8, 0.16, 1.15), dim, rough=0.11)
        p.box((0.8, 0.9, 0.55), (side * 1.84, 0.24, 0.55), pale, rough=0.1)
        crystals(p, (side * 1.6, -0.1, 3.1), 3, 0.8, 0.25, pale)
    weights = p.weights
    obj = p.build()
    animate_idol(obj, weights)


def animate_idol(obj, weights):
    armature = vat.rig(obj, weights)

    def about(pivot, x=0.0, y=0.0, z=0.0, move=(0, 0, 0)):
        turn = (Matrix.Rotation(z, 4, "Z") @ Matrix.Rotation(y, 4, "Y") @ Matrix.Rotation(x, 4, "X"))
        return Matrix.Translation(Vector(pivot) + Vector(move)) @ turn @ Matrix.Translation(-Vector(pivot))

    def pose(sink=0.0, legs=0.0, body=(0, 0, 0), head=0.0, jaw=0.0, right=(0, 0), left=(0, 0), lift=0.0):
        """Angles in radians. A turn about X lifts a hanging arm forward (+); `sink` puts it under the ground."""
        root = Matrix.Translation((0, 0, -sink))
        upper = root @ about((0, 0, 1.1), *body, move=(0, 0, lift))
        skull = upper @ about((0, 0, 3.2), x=head)
        vat.set_bone(armature, "legs", root @ about((0, 0, 0), y=legs))
        vat.set_bone(armature, "body", upper)
        vat.set_bone(armature, "head", skull)
        vat.set_bone(armature, "jaw", skull @ about((0, 0.2, 3.25), x=-jaw))
        vat.set_bone(armature, "arm.R", upper @ about((1.45, 0, 2.95), x=right[0], y=-right[1]))
        vat.set_bone(armature, "arm.L", upper @ about((-1.45, 0, 2.95), x=left[0], y=left[1]))

    def ease(t, keys):
        """keys: [(seconds, value)], smoothly from one to the next."""
        for (a, va), (b, vb) in zip(keys, keys[1:]):
            if t <= b:
                k = min(1.0, max(0.0, (t - a) / (b - a)))
                return va + (vb - va) * k * k * (3 - 2 * k)
        return keys[-1][1]

    def idle(t):
        s = math.sin(t / 3.0 * 2 * math.pi)
        pose(body=(0.025 * s, 0, 0), head=-0.03 * s, jaw=0.05 + 0.04 * s, right=(0.05 * s, 0.05),
             left=(0.05 * s, 0.05), lift=0.04 * s)

    def move(t):
        phase = t / 1.6 * 2 * math.pi
        s = math.sin(phase)
        pose(legs=0.05 * s, body=(-0.14, 0.11 * s, 0.1 * s), head=0.08 - 0.04 * abs(s), jaw=0.12 * abs(s),
             right=(0.42 * s, 0.12), left=(-0.42 * s, 0.12), lift=0.16 * abs(math.cos(phase)) - 0.08)

    def attack(t):
        pose(body=(ease(t, [(0, 0), (0.5, 0.18), (0.75, -0.3), (1.4, 0)]), 0,
                   ease(t, [(0, 0), (0.5, -0.45), (0.75, 0.4), (1.4, 0)])),
             jaw=ease(t, [(0, 0.05), (0.5, 0.5), (1.4, 0.05)]),
             right=(ease(t, [(0, 0), (0.5, 2.3), (0.75, 0.9), (1.4, 0)]), 0.2),
             left=(ease(t, [(0, 0), (0.5, -0.4), (1.4, 0)]), 0.1))

    def slam(t):
        arms = ease(t, [(0, 0), (0.6, 2.85), (0.82, 2.95), (0.92, 0.75), (1.6, 0)])
        pose(body=(ease(t, [(0, 0), (0.7, 0.28), (0.92, -0.55), (1.3, -0.5), (1.6, 0)]), 0, 0),
             head=ease(t, [(0, 0), (0.7, 0.3), (0.95, -0.2), (1.6, 0)]),
             jaw=ease(t, [(0, 0.05), (0.7, 0.6), (1.6, 0.05)]), right=(arms, 0.15), left=(arms, 0.15),
             lift=ease(t, [(0, 0), (0.7, 0.3), (0.92, -0.25), (1.6, 0)]))

    def roar(t):
        k = ease(t, [(0, 0), (0.4, 1.0), (1.2, 1.0), (1.6, 0)])
        shake = math.sin(t * 40.0) * 0.03 * k
        pose(body=(0.26 * k, shake, 0), head=0.45 * k, jaw=0.85 * k, right=(0.5 * k, 1.0 * k), left=(0.5 * k, 1.0 * k),
             lift=0.18 * k)

    def death(t):
        pose(sink=ease(t, [(0, 0), (0.7, 0.1), (2.2, 2.6)]),
             body=(ease(t, [(0, 0), (0.5, 0.2), (1.8, -1.25)]), ease(t, [(0, 0), (1.8, 0.35)]), 0),
             head=ease(t, [(0, 0), (0.5, 0.4), (1.8, -0.7)]), jaw=ease(t, [(0, 0), (0.5, 0.8), (2.2, 0.4)]),
             right=(ease(t, [(0, 0), (2.0, 1.2)]), ease(t, [(0, 0), (2.0, 0.8)])),
             left=(ease(t, [(0, 0), (2.0, 0.6)]), ease(t, [(0, 0), (2.0, 1.1)])))

    def appear(t):
        k = ease(t, [(0, 0), (1.3, 1.0)])
        pose(sink=4.9 * (1.0 - k), body=(-0.4 * (1.0 - k), math.sin(t * 30.0) * 0.04 * (1.0 - k), 0),
             head=-0.3 * (1.0 - k), jaw=0.6 * math.sin(k * math.pi), right=(1.2 * (1.0 - k), 0.3),
             left=(1.2 * (1.0 - k), 0.3))

    out = os.path.join(ROOT, "mods_src", "example_saltflat", "models")
    os.makedirs(out, exist_ok=True)
    vat.bake_vat(obj, [
        vat.Clip("idle", 3.0, idle), vat.Clip("move", 1.6, move, speed=3.0),
        vat.Clip("attack", 1.4, attack, loop=False), vat.Clip("slam", 1.6, slam, loop=False),
        vat.Clip("roar", 1.6, roar, loop=False), vat.Clip("death", 2.2, death, loop=False),
        vat.Clip("appear", 1.3, appear, loop=False),
    ], out, name="salt_idol", sockets=[vat.Socket("slam", "slam", 0.92, lambda: Vector((0, 2.2, 0.3)))],
        fps=20, drop_bits=(2, 2))
    print("wrote", out, "salt_idol")


def saltflat():
    salt_pieces()
    trader()
    altar()
    salt_idol()


BUILDERS = {"defense": defense, "bellringer": bellringer, "saltflat": saltflat}

wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(BUILDERS)
for name in wanted:
    BUILDERS[name]()
