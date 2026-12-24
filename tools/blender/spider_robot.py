"""Builds the spider robot and its interchangeable turrets and exports them as .glb.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/spider_robot.py -- --out mods/core/models

Files: spider_robot.glb and one spider_robot_turret_<name>.glb per turret. Unlike the single-mesh models of
build_models.py, the parts stay separate nodes with their origins in the joints, so code can move them:

    SpiderRobot
      Body
        TurretMount                 empty: put any turret here, without an offset
        Leg_<L|R><1..3>_Thigh       turns about its local X (the hip)
          Leg_.._Shin               the knee
            Leg_.._Foot             the ankle

    Turret_<name>                   the base; turn it about the vertical axis to aim sideways
      Gun                           turn it about its local X to aim up and down
        Barrels                     only on the rotary gun: spins about its long axis
        Muzzle_<n>                  empties at the mouths of the barrels

Conventions: metres, front is Blender +Y (Godot -Z), the origin is on the ground (a turret's origin is on the
plane where it meets the ring). Wear and shading are baked into the vertex colours.
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector
from mathutils.bvhtree import BVHTree

COLOR_LAYER = "Col"

# Linear colour and emission. The vertex colours multiply the colour, so it is the brightest it can get.
MATERIALS = {
    "robot_plate": ((0.42, 0.51, 0.60), 0.0),  # worn blue-grey armour
    "robot_frame": ((0.13, 0.155, 0.19), 0.0),  # dark joints and recesses
    "robot_glow": ((0.25, 0.80, 1.0), 1.4),  # the eye and the ring of the turret
}
PLATE, FRAME, GLOW = MATERIALS

FACE_TONE = 0.60  # tone of a flat face; the chamfers are lighter, as if the paint had worn off them
EDGE_TONE = 0.80

HIP_Z = 0.80
# Long for the body: 1.87 m of leg, so that it walks over what comes up to its hull. The game draws it at 0.595.
KNEE = Vector((0.0, 0.53, 0.33))  # from the hip, in the plane of the leg (Y outward)
ANKLE = Vector((0.0, 0.365, -0.557))  # from the knee
GROUND = Vector((0.0, 0.07, -(HIP_Z + KNEE.z + ANKLE.z)))  # from the ankle
LEGS = {"1": 42.0, "2": 90.0, "3": 138.0}  # degrees from the front

MOUNT_Z = 1.22
GIRTH = 1.22  # thickness of the legs
RNG = random.Random(7)


class Part:
    """One node of the model: a mesh put together from chamfered solids."""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.color = self.bm.loops.layers.color.new(COLOR_LAYER)
        self.materials = []
        self.girth = 1.0  # scales the thickness of beams and pins

    def _add(self, bm, mat, bevel=0.0, tone=1.0, matrix=None):
        """Takes over a closed solid: chamfers it, tints it and copies it into the part."""
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        worn = set()
        if bevel:
            edges = [e for e in bm.edges if e.calc_face_angle(0.0) > math.radians(18)]
            res = bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
            worn = set(res["faces"])
        if mat not in self.materials:
            self.materials.append(mat)
        slot = self.materials.index(mat)
        tone *= RNG.uniform(0.93, 1.07)
        verts = {v: self.bm.verts.new(matrix @ v.co if matrix else v.co) for v in bm.verts}
        for f in bm.faces:
            new = self.bm.faces.new([verts[v] for v in f.verts])
            new.material_index = slot
            new.smooth = False
            k = EDGE_TONE if f in worn else FACE_TONE * tone * RNG.uniform(0.92, 1.08)
            k = 1.0 if mat == GLOW else min(1.0, k)
            for loop in new.loops:
                loop[self.color] = (k, k, k, 1.0)
        bm.free()

    def hull(self, points, mat=PLATE, bevel=0.01, tone=1.0, matrix=None):
        """Convex solid round the points."""
        bm = bmesh.new()
        for p in points:
            bm.verts.new(p)
        res = bmesh.ops.convex_hull(bm, input=bm.verts)
        inside = [v for v in res["geom_interior"] if isinstance(v, bmesh.types.BMVert)]
        bmesh.ops.delete(bm, geom=list(set(inside)), context="VERTS")
        bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(1), verts=bm.verts, edges=bm.edges)
        self._add(bm, mat, bevel, tone, matrix)

    def box(self, size, loc, rot=(0, 0, 0), mat=PLATE, bevel=0.01, tone=1.0):
        turn = Euler([math.radians(a) for a in rot]).to_matrix()
        pts = [Vector(loc) + turn @ Vector((x * size[0] / 2, y * size[1] / 2, z * size[2] / 2))
               for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
        self.hull(pts, mat, bevel, tone)

    def beam(self, a, b, sections, mat=PLATE, bevel=0.012, tone=1.0):
        """Armour along a line in the YZ plane; sections = [(place 0..1, width, up, down)], measured from
        the line."""
        a, b = Vector(a), Vector(b)
        along = (b - a).normalized()
        up = Vector((1, 0, 0)).cross(along)
        pts = []
        for t, width, high, low in sections:
            width, high, low = (v * self.girth for v in (width, high, low))
            c = a.lerp(b, t)
            for x in (-0.5, 0.5):
                pts += [c + Vector((x * width, 0, 0)) + up * high, c + Vector((x * width, 0, 0)) - up * low]
        self.hull(pts, mat, bevel, tone)

    def lathe(self, profile, axis="Z", loc=(0, 0, 0), sides=12, mat=PLATE, tone=1.0, closed=False):
        """Solid of revolution, profile = [(radius, place on the axis)]. closed joins the last ring to the
        first (a ring with a hole); otherwise both ends are capped."""
        bm = bmesh.new()
        rings = []
        for r, z in profile:
            angles = [2 * math.pi * (k + 0.5) / sides for k in range(sides)]
            rings.append([bm.verts.new((r * math.cos(a), r * math.sin(a), z)) for a in angles])
        pairs = list(zip(rings[:-1], rings[1:]))
        if closed:
            pairs.append((rings[-1], rings[0]))
        else:
            bm.faces.new(rings[0])
            bm.faces.new(rings[-1])
        for low, high in pairs:
            for k in range(sides):
                j = (k + 1) % sides
                bm.faces.new([low[k], low[j], high[j], high[k]])
        turn = {"X": Euler((0, math.pi / 2, 0)), "Y": Euler((-math.pi / 2, 0, 0)), "Z": Euler()}[axis]
        self._add(bm, mat, 0.0, tone, Matrix.Translation(Vector(loc)) @ turn.to_matrix().to_4x4())

    def pin(self, radius, width, loc, sides=10, cap=PLATE):
        """Hinge along X: a dark drum with a pale cap on both ends."""
        radius *= self.girth
        w = width * self.girth / 2
        self.lathe([(radius * 0.86, -w), (radius, -w * 0.8), (radius, w * 0.8), (radius * 0.86, w)], "X", loc,
                   sides, FRAME, 1.1)
        for s in (-1, 1):
            at = Vector(loc) + Vector((s * w, 0, 0))
            self.lathe([(radius * 0.62, -s * 0.012), (radius * 0.62, s * 0.006), (radius * 0.45, s * 0.014)], "X",
                       at, sides, cap, 1.1)

    def barrel(self, profile, bore, depth, loc=(0, 0, 0), sides=12, mat=PLATE, tone=1.0):
        """Tube along +Y with an open, dark mouth at its front end."""
        end = profile[-1][1]
        self.lathe(profile + [(bore, end), (bore, end - depth)], "Y", loc, sides, mat, tone)
        self.lathe([(bore * 0.98, end - depth), (bore * 0.98, end - depth + 0.004)], "Y", loc, sides, FRAME, 0.12)

    def build(self, parent=None, loc=(0, 0, 0), rot=(0, 0, 0)):
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        for name in self.materials:
            mesh.materials.append(material(name))
        return node(self.name, mesh, parent, loc, rot)


def material(name):
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    color, emission = MATERIALS[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.use_backface_culling = True  # closed solids: the game need not draw their insides
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    bsdf = nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.85
    tint = nodes.new("ShaderNodeVertexColor")
    tint.layer_name = COLOR_LAYER
    mix = nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 1.0
    mix.inputs[6].default_value = (*color, 1.0)
    links.new(tint.outputs["Color"], mix.inputs[7])
    links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*color, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission
    return mat


def node(name, mesh=None, parent=None, loc=(0, 0, 0), rot=(0, 0, 0)):
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = parent
    obj.location = loc
    obj.rotation_euler = [math.radians(a) for a in rot]
    return obj


# ---------------------------------------------------------------- the robot


def octagon(radius, z, stretch=1.06):
    """Corners of the body's outline; side k faces 45*k degrees from the front, clockwise from above."""
    r = radius / math.cos(math.pi / 8)
    return [Vector((r * math.sin(a), r * math.cos(a) * stretch, z)) for a in
            (math.radians(45 * k - 22.5) for k in range(8))]


def body():
    p = Part("Body")
    # The dark hull shows in the gaps between the plates.
    p.hull(octagon(0.44, 0.67) + octagon(0.60, 0.85) + octagon(0.60, 0.90) + octagon(0.33, 1.15), FRAME, 0.0)
    p.hull(octagon(0.30, 0.60) + octagon(0.42, 0.68), FRAME, 0.012)

    def plate(low, high, k, thickness, gap, tone):
        a, b, c, d = low[k], low[(k + 1) % 8], high[(k + 1) % 8], high[k]
        out = (b - a).cross(d - a).normalized()
        side = (b - a).normalized()
        if out.dot(a + b) < 0:
            out = -out
        a, b, c, d = a + side * gap, b - side * gap, c - side * gap, d + side * gap
        p.hull([v + out * t for v in (a, b, c, d) for t in (0.0, thickness)], PLATE, 0.011, tone)

    for k in range(8):
        plate(octagon(0.625, 0.905), octagon(0.355, 1.145), k, 0.035, 0.007, 1.0)  # the sloping roof
        plate(octagon(0.50, 0.70), octagon(0.62, 0.875), k, 0.030, 0.012, 0.85)  # the skirt

    # The ring that takes a turret: a collar with locking lugs and a glowing channel inside.
    p.lathe([(0.37, 1.13), (0.36, 1.19), (0.335, MOUNT_Z), (0.275, MOUNT_Z), (0.265, 1.15)], sides=24, closed=True)
    p.lathe([(0.27, 1.14), (0.27, 1.165)], sides=24, mat=FRAME, tone=0.6)
    p.lathe([(0.262, 1.162), (0.262, 1.178), (0.215, 1.178), (0.215, 1.162)], sides=24, mat=GLOW, closed=True)
    for k in range(4):
        a = 45 + 90 * k
        at = Vector((math.sin(math.radians(a)) * 0.36, math.cos(math.radians(a)) * 0.36, 1.175))
        p.box((0.11, 0.07, 0.075), at, (0, 0, -a), PLATE, 0.010, 1.1)
        b = math.radians(90 * k)
        at = Vector((math.sin(b) * 0.352, math.cos(b) * 0.352, 1.178))
        p.box((0.12, 0.02, 0.018), at, (0, 0, -90 * k), GLOW, 0.0)

    # The head: one round eye deep in a hood.
    y = 0.60
    p.hull([(x, y - 0.02, z) for x in (-0.17, 0.17) for z in (0.70, 0.90)] +
           [(x, y + 0.13, z) for x in (-0.12, 0.12) for z in (0.725, 0.88)], FRAME, 0.015, 1.2)
    p.lathe([(0.135, 0.0), (0.135, 0.10), (0.118, 0.135), (0.092, 0.135), (0.085, 0.09), (0.085, 0.0)], "Y",
            (0, y + 0.06, 0.80), 16, PLATE, 1.1, closed=True)
    p.lathe([(0.087, 0.0), (0.087, 0.085), (0.045, 0.108)], "Y", (0, y + 0.06, 0.80), 16, GLOW)
    p.hull([(x, y + 0.02, z) for x in (-0.19, 0.19) for z in (0.90, 0.955)] +
           [(x, y + 0.20, z) for x in (-0.11, 0.11) for z in (0.925, 0.95)], PLATE, 0.010)  # the brow
    for s in (-1, 1):  # cheeks
        p.hull([(s * x, yy, z) for x, yy in ((0.145, y), (0.20, y), (0.145, y + 0.15), (0.17, y + 0.13))
                for z in (0.72, 0.88)], PLATE, 0.010, 0.95)

    # The back: a power pack with cooling slits.
    p.hull([(x, -0.58, z) for x in (-0.19, 0.19) for z in (0.70, 0.95)] +
           [(x, -0.79, z) for x in (-0.15, 0.15) for z in (0.75, 0.91)], PLATE, 0.014, 0.9)
    for k in range(3):
        p.box((0.22, 0.02, 0.022), (0, -0.788, 0.785 + 0.045 * k), mat=FRAME, bevel=0.0, tone=0.5)

    # Housings of the hips, on the sides the legs grow from.
    for angle in LEGS.values():
        for s in (-1, 1):
            m = hip_matrix(angle, s)
            p.hull([Vector((x, yy, z)) for x in (-0.135, 0.135) for yy, z in
                    ((-0.16, -0.11), (-0.16, 0.09), (0.0, -0.085), (0.0, 0.07))], FRAME, 0.012, 1.25, m)
            for x in (-0.128, 0.128):  # the fork that holds the hinge
                p.hull([Vector((x + w, yy, z)) for w in (-0.018, 0.018) for yy, z in
                        ((-0.12, -0.10), (-0.12, 0.09), (0.04, -0.075), (0.075, 0.0), (0.04, 0.075))],
                       PLATE, 0.007, 1.0, m)
    return p


def hip_matrix(angle, side):
    a = math.radians(angle) * side
    at = Vector((math.sin(a) * 0.66, math.cos(a) * 0.68, HIP_Z))
    return Matrix.Translation(at) @ Matrix.Rotation(-a, 4, "Z")


def leg(name, parent, angle, side):
    zero = Vector((0, 0, 0))
    thigh = Part(name + "_Thigh")
    thigh.girth = GIRTH
    thigh.pin(0.078, 0.17, zero)
    thigh.beam(zero, KNEE, [(0.0, 0.10, 0.045, 0.045), (1.0, 0.09, 0.04, 0.04)], FRAME, 0.008)
    thigh.beam(zero, KNEE, [(0.16, 0.13, 0.065, 0.04), (0.35, 0.165, 0.092, 0.06), (0.74, 0.15, 0.085, 0.055),
                            (0.86, 0.12, 0.05, 0.03)], PLATE, 0.013)
    thigh.beam(zero, KNEE, [(0.36, 0.08, 0.108, -0.06), (0.68, 0.07, 0.102, -0.06)], PLATE, 0.007, 1.12)

    shin = Part(name + "_Shin")
    shin.girth = GIRTH
    shin.pin(0.086, 0.18, zero)
    shin.beam(zero, ANKLE, [(0.0, 0.10, 0.045, 0.045), (1.0, 0.085, 0.04, 0.04)], FRAME, 0.008)
    shin.beam(zero, ANKLE, [(0.20, 0.13, 0.065, 0.045), (0.34, 0.16, 0.088, 0.06), (0.66, 0.145, 0.078, 0.055),
                            (0.80, 0.115, 0.045, 0.035)], PLATE, 0.013)
    # The knee guard: a wedge that covers the hinge from outside and above.
    shin.hull([(x, yy, z) for x in (-0.076, 0.076) for yy, z in
               ((-0.03, 0.10), (0.03, 0.145), (0.12, 0.105), (0.16, -0.06), (0.10, -0.07), (0.05, 0.08))],
              PLATE, 0.010, 1.1)

    foot = Part(name + "_Foot")
    foot.girth = GIRTH
    foot.pin(0.074, 0.165, zero)
    foot.beam(zero, GROUND, [(0.0, 0.09, 0.04, 0.04), (0.3, 0.09, 0.04, 0.04)], FRAME, 0.008)
    # A heavy boot: broad below the ankle, narrow on the ground.
    foot.beam(zero, GROUND, [(0.13, 0.13, 0.072, 0.055), (0.30, 0.175, 0.105, 0.085), (0.42, 0.175, 0.10, 0.085),
                             (0.93, 0.095, 0.05, 0.05)], PLATE, 0.015)
    foot.beam(zero, GROUND, [(0.27, 0.09, 0.122, -0.08), (0.62, 0.065, 0.092, -0.05)], PLATE, 0.007, 1.12)
    tip = GROUND
    foot.hull([(x, tip.y + yy, tip.z + z) for x in (-0.062, 0.062) for yy, z in
               ((-0.068, 0.0), (0.068, 0.0), (-0.064, 0.065), (0.062, 0.065))], FRAME, 0.010, 1.1)

    hip = hip_matrix(angle, side)
    a = thigh.build(parent, hip.translation, [math.degrees(v) for v in hip.to_euler()])
    b = shin.build(a, KNEE)
    foot.build(b, ANKLE)


def robot():
    root = node("SpiderRobot")
    hull = body().build(root)
    node("TurretMount", None, hull, (0, 0, MOUNT_Z))
    for side, letter in ((-1, "L"), (1, "R")):
        for number, angle in LEGS.items():
            leg("Leg_%s%s" % (letter, number), hull, angle, side)
    return root


# ---------------------------------------------------------------- the turrets

PIVOT_Z = 0.27  # height of the gun's hinge above the ring


def turret(name, cheek=0.17):
    """The base every turret shares: a plug for the ring, a turntable and a fork. Returns the base node and
    the width left between the cheeks."""
    p = Part("Turret_" + name)
    p.lathe([(0.225, -0.032), (0.255, -0.02), (0.255, 0.0)], sides=24, mat=FRAME)
    p.lathe([(0.315, 0.0), (0.325, 0.014), (0.325, 0.038), (0.295, 0.06)], sides=24)
    p.lathe([(0.255, 0.06), (0.25, 0.085)], sides=24, mat=FRAME, tone=1.2)
    p.hull([(x, y, z) for x, y, z in
            [(sx * a, sy * b, z) for sx in (-1, 1) for sy in (-1, 1)
             for a, b, z in ((cheek + 0.05, 0.12, 0.08), (0.12, 0.19, 0.08), (cheek + 0.03, 0.10, 0.125),
                             (0.10, 0.16, 0.125))]], PLATE, 0.010)
    for s in (-1, 1):
        p.hull([(s * cheek + w, y, z) for w in (-0.022, 0.022) for y, z in
                ((-0.13, 0.10), (0.12, 0.10), (-0.075, 0.29), (-0.035, 0.335), (0.035, 0.335), (0.07, 0.29))],
               PLATE, 0.010)
        at = (s * (cheek + 0.022), 0, PIVOT_Z)
        p.lathe([(0.045, -0.02), (0.045, 0.012), (0.03, 0.02)] if s > 0 else
                [(0.03, -0.02), (0.045, -0.012), (0.045, 0.02)], "X", at, 10, PLATE, 1.15)
    return p.build(), (cheek - 0.022) * 2


def gun(base, width, elevation=0.0):
    """Starts the moving half: the axle between the cheeks."""
    p = Part("Gun")
    p.lathe([(0.055, -width / 2 - 0.004), (0.055, width / 2 + 0.004)], "X", sides=10, mat=FRAME)
    p.place = (base, (0, 0, PIVOT_Z), (elevation, 0, 0))
    return p


def muzzles(obj, points):
    for i, at in enumerate(points):
        node("Muzzle_%d" % (i + 1), None, obj, at)


def turret_twin():
    base, width = turret("Twin", 0.215)
    p = gun(base, width)
    p.box((0.10, 0.30, 0.12), (0, 0.0, 0.03), mat=FRAME, bevel=0.012, tone=1.2)
    for s in (-1, 1):
        x = s * 0.105
        p.hull([(x + w, y, z) for w in (-0.078, 0.078) for y, z in
                ((-0.25, -0.03), (-0.25, 0.10), (-0.19, 0.145), (0.12, 0.145), (0.21, 0.10), (0.21, -0.055),
                 (0.16, -0.085), (-0.17, -0.085))], PLATE, 0.014)
        p.hull([(x + w, y, z) for w in (-0.042, 0.042) for y in (-0.15, 0.08) for z in (0.13, 0.165)],
               PLATE, 0.008, 1.12)
        p.lathe([(0.066, 0.19), (0.066, 0.25), (0.056, 0.262)], "Y", (x, 0, 0.025), 12, FRAME, 1.2)
        p.box((0.09, 0.02, 0.06), (x, -0.252, 0.035), mat=FRAME, bevel=0.0, tone=0.6)
    obj = p.build(*p.place)
    for number, s in enumerate((-1, 1), 1):  # each barrel kicks on its own, as its muzzle fires
        x = s * 0.105
        b = Part("Barrel_%d" % number)
        b.barrel([(0.046, 0.24), (0.042, 0.50), (0.062, 0.515), (0.066, 0.53), (0.066, 0.605), (0.058, 0.62)],
                 0.040, 0.05, (x, 0, 0.025))
        b.lathe([(0.052, 0.36), (0.052, 0.39)], "Y", (x, 0, 0.025), 12, FRAME, 1.2)
        b.build(obj)
    muzzles(obj, [(s * 0.105, 0.63, 0.025) for s in (-1, 1)])
    return base


def turret_rail():
    base, width = turret("Rail", 0.15)
    p = gun(base, width)
    z = 0.035
    p.hull([(x, y, zz + z) for x in (-0.085, 0.085) for y, zz in
            ((-0.24, -0.06), (-0.24, 0.06), (-0.16, 0.10), (0.16, 0.10), (0.30, 0.06), (0.30, -0.05), (0.14, -0.085),
             (-0.16, -0.085))], PLATE, 0.014)
    p.hull([(x, y, zz + z) for x in (-0.055, 0.055) for y, zz in
            ((-0.45, -0.075), (-0.45, 0.075), (-0.36, 0.085), (-0.22, 0.05), (-0.22, -0.05), (-0.36, -0.075))],
           PLATE, 0.012, 0.9)  # the counterweight
    p.box((0.075, 0.03, 0.09), (0, -0.452, z), mat=FRAME, bevel=0.006)
    # Two long rails with a glowing gap, held together by clamps.
    for s in (-1, 1):
        p.hull([(x, y, z + s * zz) for x in (-0.036, 0.036) for y, zz in
                ((0.24, 0.022), (0.24, 0.068), (0.92, 0.056), (1.02, 0.040), (1.02, 0.022))], PLATE, 0.008)
    p.box((0.030, 0.70, 0.030), (0, 0.60, z), mat=FRAME, bevel=0.0, tone=0.8)
    p.box((0.038, 0.56, 0.012), (0, 0.60, z), mat=GLOW, bevel=0.0)
    for y in (0.36, 0.50, 0.64, 0.86):
        p.box((0.098, 0.040, 0.158), (0, y, z), mat=FRAME, bevel=0.010, tone=1.35)
    # The sight.
    p.lathe([(0.026, -0.11), (0.032, -0.10), (0.032, 0.09), (0.038, 0.10), (0.038, 0.13)], "Y", (0, 0, z + 0.145),
            10, PLATE, 1.1)
    p.lathe([(0.028, 0.0), (0.028, 0.004)], "Y", (0, 0.13, z + 0.145), 10, GLOW)
    for y in (-0.06, 0.06):
        p.box((0.028, 0.03, 0.05), (0, y, z + 0.105), mat=FRAME, bevel=0.0)
    muzzles(p.build(*p.place), [(0, 1.03, z)])
    return base


def turret_mortar():
    base, width = turret("Mortar", 0.20)
    p = gun(base, width, 48.0)
    p.lathe([(0.09, -0.20), (0.145, -0.165), (0.165, -0.12), (0.165, 0.03), (0.148, 0.05)], "Y", sides=12)
    p.lathe([(0.138, 0.04), (0.138, 0.24)], "Y", sides=12, mat=FRAME, tone=1.35)
    for y in (0.085, 0.15):
        p.lathe([(0.150, y), (0.150, y + 0.03)], "Y", sides=12, tone=0.95)
    # The mouth: a heavy flared collar round an open bore.
    p.lathe([(0.145, 0.20), (0.185, 0.245), (0.190, 0.32), (0.178, 0.34), (0.128, 0.34), (0.112, 0.31),
             (0.112, 0.20)], "Y", sides=12, tone=1.1, closed=True)
    p.lathe([(0.114, 0.20), (0.114, 0.215)], "Y", sides=12, mat=FRAME, tone=0.12)
    p.box((0.09, 0.20, 0.04), (0, -0.03, 0.168), mat=PLATE, bevel=0.009, tone=1.1)
    p.box((0.05, 0.10, 0.012), (0, -0.03, 0.192), mat=GLOW, bevel=0.0)
    muzzles(p.build(*p.place), [(0, 0.35, 0)])
    return base


def turret_rotary():
    base, width = turret("Rotary", 0.185)
    p = gun(base, width)
    z = 0.03
    p.hull([(x, y, zz + z) for x, k in ((-0.12, 0.8), (-0.075, 1.0), (0.075, 1.0), (0.12, 0.8)) for y, zz in
            ((-0.26, -0.07 * k), (-0.26, 0.08 * k), (-0.19, 0.125 * k), (0.12, 0.125 * k), (0.20, 0.095 * k),
             (0.20, -0.095 * k), (0.12, -0.115 * k), (-0.19, -0.115 * k))], PLATE, 0.012)
    p.lathe([(0.105, 0.18), (0.112, 0.20), (0.112, 0.245), (0.10, 0.26)], "Y", (0, 0, z), 12, FRAME, 1.3)
    p.lathe([(0.075, -0.32), (0.085, -0.30), (0.085, -0.25)], "Y", (0, 0, z), 12, FRAME, 1.2)  # the motor
    p.hull([(x, y, z + zz) for x in (-0.04, 0.04) for y, zz in ((-0.14, 0.11), (0.10, 0.11), (-0.10, 0.155),
                                                                (0.05, 0.155))], PLATE, 0.008, 1.12)
    p.box((0.045, 0.07, 0.01), (0, -0.025, z + 0.157), mat=GLOW, bevel=0.0)
    # The ammunition drum hangs outside the fork, with a feed over it.
    p.lathe([(0.085, 0.215), (0.10, 0.225), (0.10, 0.325), (0.085, 0.335)], "X", (0, -0.12, z + 0.02), 12, PLATE, 0.95)
    p.box((0.16, 0.10, 0.045), (0.18, -0.12, z + 0.105), mat=FRAME, bevel=0.008, tone=1.3)
    obj = p.build(*p.place)

    b = Part("Barrels")
    b.lathe([(0.030, 0.0), (0.030, 0.40)], "Y", sides=8, mat=FRAME)
    for k in range(6):
        a = math.radians(60 * k)
        at = (math.cos(a) * 0.068, 0, math.sin(a) * 0.068)
        b.barrel([(0.025, -0.01), (0.025, 0.43)], 0.017, 0.03, at, 8, PLATE, 1.05)
    for y in (0.13, 0.33):
        b.lathe([(0.096, y), (0.102, y + 0.008), (0.102, y + 0.034), (0.096, y + 0.042)], "Y", sides=12, mat=FRAME,
                tone=1.4)
    spin = b.build(obj, (0, 0.25, z))
    muzzles(spin, [(0, 0.44, 0)])
    return base


TURRETS = {"twin": turret_twin, "rail": turret_rail, "mortar": turret_mortar, "rotary": turret_rotary}

# ---------------------------------------------------------------- shading and export


def bake_shade(root, rays=48, reach=0.22, strength=0.65):
    """Darkens the vertex colours in the corners between the parts (ambient occlusion)."""
    bpy.context.view_layer.update()
    meshes = [o for o in [root, *root.children_recursive] if o.type == "MESH"]
    verts, faces = [], []
    for o in meshes:
        start = len(verts)
        verts += [o.matrix_world @ v.co for v in o.data.vertices]
        faces += [[start + i for i in f.vertices] for f in o.data.polygons]
    tree = BVHTree.FromPolygons(verts, faces)
    rng = random.Random(3)
    dirs = []
    while len(dirs) < rays:
        v = Vector([rng.uniform(-1, 1) for _ in range(3)])
        if 0.1 < v.length < 1:
            dirs.append(v.normalized())
    for o in meshes:
        layer = o.data.color_attributes[COLOR_LAYER]
        turn = o.matrix_world.to_3x3()
        glow = {i for i, m in enumerate(o.data.materials) if m.name == GLOW}
        for f in o.data.polygons:
            if f.material_index in glow:
                continue
            n = (turn @ f.normal).normalized()
            centre = o.matrix_world @ f.center
            for li in f.loop_indices:
                at = o.matrix_world @ o.data.vertices[o.data.loops[li].vertex_index].co
                at = at.lerp(centre, 0.12) + n * 0.003
                hit = total = 0.0
                for d in dirs:
                    c = d.dot(n)
                    if c < 0:
                        d, c = -d, -c
                    total += c
                    dist = tree.ray_cast(at, d, reach)[3]
                    if dist is not None:
                        hit += c * (1 - dist / reach)
                k = 1 - strength * hit / total
                col = layer.data[li].color
                layer.data[li].color = (col[0] * k, col[1] * k, col[2] * k, 1.0)


def export(name, build, out_dir):
    for data in (bpy.data.objects, bpy.data.meshes):
        for item in list(data):
            data.remove(item)
    root = build()
    bake_shade(root)
    meshes = [o.data for o in bpy.data.objects if o.type == "MESH"]
    for mesh in meshes:
        mesh.color_attributes.active_color = mesh.color_attributes[COLOR_LAYER]
        # Without this the exporter writes a white COLOR_0, the layer the game reads, and ours only after it.
        mesh.color_attributes.render_color_index = mesh.color_attributes.active_color_index
    path = os.path.join(out_dir, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=True, export_normals=True,
                              export_texcoords=False, export_animations=False, export_vertex_color="ACTIVE")
    tris = sum(len(f.vertices) - 2 for m in meshes for f in m.polygons)
    print("[spider_robot] %s: %d triangles, %d nodes -> %s" % (name, tris, len(bpy.data.objects), path))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir = dict(zip(argv[::2], argv[1::2])).get("--out", "mods/core/models")
    os.makedirs(out_dir, exist_ok=True)
    export("spider_robot", robot, out_dir)
    for name, build in TURRETS.items():
        export("spider_robot_turret_" + name, build, out_dir)


if __name__ == "__main__":
    main()
