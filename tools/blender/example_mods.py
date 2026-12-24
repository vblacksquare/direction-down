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


BUILDERS = {"defense": defense, "bellringer": bellringer}

wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(BUILDERS)
for name in wanted:
    BUILDERS[name]()
