"""The natives' army (mods/core/army.gd): bulwark, mortar, herald and stinger, built by build_models.py.

One kit for all of them, so they read as one people: dark faceted armour, bronze edges, a magenta slit to see
through, orange marks of rank. Red is left to what attacks (the game draws it on the ground).

Every part is tagged with the bone that moves it (a vertex layer), and RIGS keeps each model's joints for
army_anim.py, which bakes their animations.
"""

import math

import bmesh
from mathutils import Matrix, Vector

PLATE = "army_plate"
TRIM = "army_trim"
ORANGE = "army_orange"
MAGENTA = "army_magenta"

# Linear RGB and emission, added to build_models.MATERIALS.
MATERIALS = {
    PLATE: ((0.075, 0.06, 0.095), 0.0),
    TRIM: ((0.33, 0.17, 0.075), 0.0),
    ORANGE: ((1.0, 0.19, 0.004), 1.5),
    MAGENTA: ((1.0, 0.015, 0.34), 2.0),
}

# model name -> {"bones": [names, by the tag - 1], "joints": {name: point}}
RIGS = {}


class Kit:
    """A Model with tags: part("bone") makes what is built next belong to that bone."""

    def __init__(self, m):
        self.m = m
        m.ao = 0.45
        m.ao_distance = 0.18
        m.sharp_angle = 35.0
        m.paint = lambda co: (lambda v: (v, v, v))(0.7 + 0.3 * min(1.0, max(0.0, co.z / 1.2)))
        self.layer = m.bm.verts.layers.int.new("bone")
        self.bones = []
        self.current = 0
        self.joints = {}
        RIGS[m.name] = {"bones": self.bones, "joints": self.joints}

    def part(self, bone):
        self.close()
        if bone not in self.bones:
            self.bones.append(bone)
        self.current = self.bones.index(bone) + 1

    def close(self):
        for v in self.m.bm.verts:
            if v[self.layer] == 0:
                v[self.layer] = self.current

    def slab(self, outline, y0, y1, mat, xform=None):
        """A convex outline [(x, z), ...] drawn out along Y."""
        rings = [[Vector((x, y, z)) for x, z in outline] for y in (y0, y1)]
        if xform is not None:
            rings = [[xform @ p for p in ring] for ring in rings]
        self.m._skin_rings([[self.m.bm.verts.new(p) for p in ring] for ring in rings], mat)

    def plank(self, outline, z0, z1, mat, rise=0.0):
        """A convex outline [(x, y), ...] drawn out along Z: a wing, a blade seen from above. rise: metres up per
        metre away from the middle."""
        rings = [[self.m.bm.verts.new((x, y, z + rise * abs(x))) for x, y in outline] for z in (z0, z1)]
        self.m._skin_rings(rings, mat)


def _legs(k, hip_z, hip_x, knee_y, thick, foot=0.3):
    """Bent-back legs: the knee forward, the ankle behind it, a broad foot on the ground."""
    m = k.m
    knee_z = hip_z * 0.55
    for side, s in (("l", -1.0), ("r", 1.0)):
        hip = Vector((s * hip_x, 0.0, hip_z))
        knee = Vector((s * (hip_x + 0.04), knee_y, knee_z))
        ankle = Vector((s * (hip_x + 0.06), -knee_y * 0.45, 0.13))
        k.joints["hip_" + side] = hip
        k.joints["knee_" + side] = knee
        k.part("thigh_" + side)
        m.limb(hip, knee, thick * 1.25, thick * 0.9, mat=PLATE, segments=6)
        m.blob((thick, thick, thick), knee, mat=TRIM)
        k.part("shin_" + side)
        m.limb(knee, ankle, thick * 0.85, thick * 0.6, mat=PLATE, segments=6)
        # greave: a plate down the front of the shin, with an orange mark
        mid = knee.lerp(ankle, 0.45)
        m.limb(mid + Vector((0, thick * 0.75, 0.1)), mid + Vector((0, thick * 0.75, -0.08)), thick * 0.55, thick * 0.2,
               mat=TRIM, segments=4)
        m.box((thick * 1.9, foot, 0.11), (ankle.x, ankle.y + foot * 0.3, 0.055), mat=PLATE)
        m.box((thick * 1.5, 0.05, 0.05), (ankle.x, ankle.y + foot * 0.8, 0.07), mat=TRIM)


def _head(k, centre, size):
    """The people's helmet: a chamfered hood with a crest, one slit of magenta to see through."""
    m = k.m
    c = Vector(centre)
    w, d, h = size, size * 1.05, size
    k.joints["neck"] = c - Vector((0.0, 0.0, h * 0.45))
    k.part("head")
    m.block([(w * 0.75, d * 0.8, c.z - h * 0.5), (w, d, c.z - h * 0.05), (w * 0.8, d * 0.85, c.z + h * 0.4),
             (w * 0.3, d * 0.45, c.z + h * 0.56)], size * 0.2, mat=PLATE, centre=(c.x, c.y))
    m.box((w * 0.82, 0.05, h * 0.14), (c.x, c.y + d * 0.47, c.z + h * 0.06), mat=MAGENTA)
    m.box((w * 0.9, 0.08, h * 0.1), (c.x, c.y + d * 0.45, c.z + h * 0.22), rot=(14, 0, 0), mat=TRIM)  # brow
    m.bar([(c.y - d * 0.45, c.z + h * 0.35), (c.y + d * 0.3, c.z + h * 0.46), (c.y - d * 0.05, c.z + h * 0.78),
           (c.y - d * 0.62, c.z + h * 0.72)], c.x - 0.03, c.x + 0.03, mat=ORANGE)  # crest
    for s in (-1.0, 1.0):  # tusks, swept back
        m.limb(c + Vector((s * w * 0.46, d * 0.15, -h * 0.1)), c + Vector((s * w * 0.8, -d * 0.25, h * 0.2)),
               w * 0.09, 0.0, mat=TRIM, segments=4)


def _arm(k, side, s, shoulder, elbow, hand, thick, pad=1.0):
    m = k.m
    shoulder, elbow, hand = Vector(shoulder), Vector(elbow), Vector(hand)
    k.joints["shoulder_" + side] = shoulder
    k.joints["elbow_" + side] = elbow
    k.part("arm_" + side)
    m.blob((thick * 2.3 * pad, thick * 2.0 * pad, thick * 1.7 * pad), shoulder + Vector((s * thick, 0, thick * 0.4)),
           rot=(0, s * 22, 0), mat=PLATE)
    m.box((thick * 2.6 * pad, thick * 2.6 * pad, thick * 0.45),
          shoulder + Vector((s * thick * 1.3, 0, thick * 1.85 * pad)), rot=(0, s * 22, 0), mat=TRIM)
    m.limb(shoulder, elbow, thick * 0.9, thick * 0.7, mat=PLATE, segments=6)
    k.part("fore_" + side)
    m.blob((thick * 0.75, thick * 0.75, thick * 0.75), elbow, mat=TRIM)
    m.limb(elbow, hand, thick * 0.8, thick, mat=PLATE, segments=6)
    a, b = elbow.lerp(hand, 0.45), elbow.lerp(hand, 0.62)
    m.limb(a, b, thick * 1.12, thick * 1.14, mat=ORANGE, segments=6)  # the armband of rank
    m.blob((thick * 1.05, thick * 1.05, thick * 1.05), hand, mat=PLATE)


def bulwark(m):
    """Squat and broad behind a tower shield as wide as two of them, peering over it."""
    k = Kit(m)
    _legs(k, 0.78, 0.25, 0.2, 0.12, 0.34)
    k.joints["hips"] = Vector((0.0, -0.05, 0.78))
    k.part("torso")
    m.block([(0.52, 0.38, 0.7), (0.66, 0.46, 0.92), (0.95, 0.66, 1.24), (0.78, 0.52, 1.5)], 0.14, mat=PLATE,
            centre=(0.0, -0.05))
    m.block([(0.6, 0.46, 0.84), (0.62, 0.48, 0.95)], 0.12, mat=TRIM, centre=(0.0, -0.05))  # belt
    m.box((0.5, 0.06, 0.09), (0.0, -0.39, 1.25), mat=ORANGE)  # the mark on its back, for who got behind it
    m.box((0.34, 0.06, 0.09), (0.0, -0.37, 1.08), mat=ORANGE)
    for s in (-1.0, 1.0):
        m.cone(0.09, 0.0, 0.34, (s * 0.3, -0.3, 1.56), rot=(35, s * 12, 0), mat=TRIM, segments=4)
    _head(k, (0.0, 0.08, 1.66), 0.36)
    for side, s in (("l", -1.0), ("r", 1.0)):
        _arm(k, side, s, (s * 0.5, -0.04, 1.34), (s * 0.66, 0.22, 1.02), (s * 0.4, 0.48, 1.02), 0.11, 1.1)
    k.joints["shield"] = Vector((0.0, 0.55, 1.0))
    k.part("shield")
    k.slab([(-0.44, 0.14), (0.44, 0.14), (0.5, 0.3), (0.5, 1.34), (0.26, 1.5), (-0.26, 1.5), (-0.5, 1.34),
            (-0.5, 0.3)], 0.56, 0.66, PLATE)
    for s in (-1.0, 1.0):
        turn = Matrix.Translation((s * 0.5, 0.61, 0.0)) @ Matrix.Rotation(-s * math.radians(28), 4, "Z")
        k.slab([(0.0, 0.3), (s * 0.36, 0.44), (s * 0.36, 1.18), (0.0, 1.34)], -0.045, 0.045, PLATE, turn)
        k.slab([(s * 0.36, 0.44), (s * 0.43, 0.48), (s * 0.43, 1.14), (s * 0.36, 1.18)], -0.06, 0.07, TRIM, turn)
        k.slab([(s * 0.06, 0.62), (s * 0.3, 0.74), (s * 0.3, 0.83), (s * 0.06, 0.71)], 0.045, 0.07, ORANGE, turn)
    m.bar([(0.55, 1.47), (0.7, 1.47), (0.66, 1.55), (0.57, 1.55)], -0.27, 0.27, mat=TRIM)  # the lip
    k.slab([(-0.22, 1.38), (0.22, 1.38), (0.2, 1.43), (-0.2, 1.43)], 0.66, 0.685, MAGENTA)
    # two orange chevrons and a boss: which side is the front, from any distance
    for z, w in ((1.0, 0.34), (0.66, 0.26)):
        for s in (-1.0, 1.0):
            k.slab([(0.0, z + 0.12), (s * w, z - 0.02), (s * w, z + 0.08), (0.0, z + 0.22)], 0.66, 0.69, ORANGE)
    m.cone(0.14, 0.03, 0.12, (0.0, 0.7, 0.9), rot=(-90, 0, 0), mat=TRIM, segments=6)
    k.close()


def mortar(m):
    """Fat, bent under the kiln on its back, whose mouth glows over its head."""
    k = Kit(m)
    _legs(k, 0.6, 0.32, 0.22, 0.11, 0.32)
    k.joints["hips"] = Vector((0.0, 0.0, 0.58))
    k.part("torso")
    m.block([(0.5, 0.42, 0.48), (0.82, 0.66, 0.74), (0.72, 0.62, 0.98), (0.48, 0.44, 1.1)], 0.14, mat=PLATE,
            centre=(0.0, 0.06))
    m.block([(0.56, 0.48, 0.56), (0.62, 0.52, 0.66)], 0.1, mat=TRIM, centre=(0.0, 0.06))
    for s in (-1.0, 1.0):  # straps of the load
        m.limb((s * 0.3, 0.38, 0.72), (s * 0.24, -0.05, 1.14), 0.045, 0.045, mat=TRIM, segments=4)
    _head(k, (0.0, 0.46, 0.99), 0.3)
    for side, s in (("l", -1.0), ("r", 1.0)):
        _arm(k, side, s, (s * 0.42, 0.12, 0.92), (s * 0.66, 0.2, 0.68), (s * 0.48, 0.45, 0.56), 0.085)
    base, mouth = Vector((0.0, -0.44, 0.66)), Vector((0.0, -0.1, 1.5))
    k.joints["barrel"] = base
    k.part("barrel")
    d = (mouth - base).normalized()
    at = lambda t: base.lerp(mouth, t)
    m.blob((0.3, 0.3, 0.28), base, mat=PLATE)
    m.limb(at(0.0), at(1.0), 0.25, 0.3, mat=PLATE, segments=8)
    for t, r in ((0.2, 0.3), (0.62, 0.315)):
        m.limb(at(t) - d * 0.04, at(t) + d * 0.04, r, r, mat=TRIM, segments=8)
    m.limb(at(0.4) - d * 0.03, at(0.4) + d * 0.03, 0.295, 0.3, mat=ORANGE, segments=8)
    m.limb(mouth - d * 0.06, mouth + d * 0.05, 0.36, 0.34, mat=TRIM, segments=8)
    m.limb(mouth + d * 0.04, mouth + d * 0.07, 0.23, 0.2, mat=MAGENTA, segments=8)  # the fire inside
    for s in (-1.0, 1.0):  # shells hanging at its sides
        for y, z in ((-0.2, 0.82), (-0.3, 0.6)):
            m.blob((0.1, 0.1, 0.11), (s * 0.4, y, z), mat=MAGENTA)
            m.cone(0.07, 0.04, 0.07, (s * 0.4, y, z + 0.11), mat=TRIM, segments=5)
    k.close()


def herald(m):
    """Tall and thin, under a banner taller still: what to look for first in a crowd."""
    k = Kit(m)
    _legs(k, 1.02, 0.17, 0.2, 0.085, 0.28)
    k.joints["hips"] = Vector((0.0, -0.02, 1.02))
    k.part("torso")
    m.block([(0.3, 0.24, 0.96), (0.36, 0.28, 1.2), (0.62, 0.4, 1.48), (0.46, 0.3, 1.66)], 0.09, mat=PLATE)
    m.block([(0.36, 0.3, 1.06), (0.38, 0.32, 1.15)], 0.08, mat=TRIM)
    m.box((0.12, 0.05, 0.3), (0.0, 0.2, 1.4), rot=(12, 0, 0), mat=ORANGE)
    for s in (-1.0, 1.0):  # tabard tails
        k.slab([(s * 0.04, 0.98), (s * 0.2, 1.02), (s * 0.16, 0.6), (s * 0.08, 0.68)], 0.13, 0.17, PLATE)
        k.slab([(s * 0.08, 0.68), (s * 0.16, 0.6), (s * 0.155, 0.68), (s * 0.09, 0.73)], 0.125, 0.185, ORANGE)
    _head(k, (0.0, 0.03, 1.84), 0.29)
    _arm(k, "l", -1.0, (-0.32, 0.0, 1.55), (-0.52, 0.08, 1.24), (-0.44, 0.28, 1.04), 0.065, 1.2)
    _arm(k, "r", 1.0, (0.32, 0.0, 1.55), (0.64, 0.14, 1.34), (0.62, 0.34, 1.46), 0.065, 1.2)
    k.joints["pole"] = Vector((0.62, 0.36, 1.46))
    k.part("pole")
    x = 0.62  # the pole; the banner hangs out to this side of the head
    m.limb((x, 0.36, 0.12), (x, 0.36, 2.66), 0.032, 0.026, mat=TRIM, segments=5)
    m.limb((x, 0.36, 0.02), (x, 0.36, 0.2), 0.0, 0.06, mat=PLATE, segments=5)
    m.box((0.9, 0.05, 0.05), (x + 0.12, 0.36, 2.48), mat=TRIM)
    m.cone(0.1, 0.0, 0.26, (x, 0.36, 2.76), mat=MAGENTA, segments=4)
    m.cone(0.0, 0.1, 0.14, (x, 0.36, 2.56), mat=MAGENTA, segments=4)
    c = x + 0.14  # the cloth's middle
    k.slab([(c - 0.4, 1.76), (c - 0.2, 1.62), (c, 1.8), (c + 0.2, 1.62), (c + 0.4, 1.76), (c + 0.4, 2.46), (c - 0.4, 2.46)],
           0.37, 0.4, PLATE)
    for y0, y1 in ((0.4, 0.415), (0.355, 0.37)):  # the sign, on both faces
        k.slab([(c, 1.96), (c + 0.22, 2.18), (c, 2.4), (c - 0.22, 2.18)], y0, y1, ORANGE)
        k.slab([(c, 2.09), (c + 0.09, 2.18), (c, 2.27), (c - 0.09, 2.18)], y0 - 0.008, y1 + 0.008, MAGENTA)
    k.close()


def stinger(m):
    """A hornet of the army: one eye, two blades for wings and a sting curled under it."""
    k = Kit(m)
    m.paint = None
    k.joints["core"] = Vector((0.0, 0.0, 0.5))
    k.part("body")
    m.blob((0.2, 0.3, 0.19), (0.0, -0.02, 0.5), mat=PLATE)
    m.blob((0.16, 0.19, 0.14), (0.0, 0.3, 0.52), mat=PLATE)  # head
    m.blob((0.085, 0.06, 0.06), (0.0, 0.47, 0.52), mat=MAGENTA)  # the eye
    m.box((0.22, 0.1, 0.05), (0.0, 0.42, 0.62), rot=(20, 0, 0), mat=TRIM)
    for s in (-1.0, 1.0):
        m.limb((s * 0.09, 0.42, 0.45), (s * 0.04, 0.6, 0.36), 0.03, 0.0, mat=TRIM, segments=4)
        m.limb((s * 0.1, -0.1, 0.36), (s * 0.26, 0.05, 0.14), 0.035, 0.012, mat=PLATE, segments=4)  # dangling legs
    for y, r in ((0.08, 0.215), (-0.16, 0.19)):
        m.limb((0.0, y - 0.03, 0.5), (0.0, y + 0.03, 0.5), r, r, mat=ORANGE, segments=8)
    m.bar([(-0.12, 0.66), (0.14, 0.66), (-0.14, 0.84), (-0.24, 0.8)], -0.025, 0.025, mat=ORANGE)  # fin
    k.joints["tail"] = Vector((0.0, -0.26, 0.46))
    k.part("tail")
    m.limb((0.0, -0.24, 0.47), (0.0, -0.52, 0.34), 0.13, 0.08, mat=PLATE, segments=6)
    m.blob((0.085, 0.085, 0.085), (0.0, -0.52, 0.34), mat=TRIM)
    m.limb((0.0, -0.52, 0.34), (0.0, -0.44, 0.14), 0.075, 0.05, mat=PLATE, segments=6)
    m.limb((0.0, -0.44, 0.14), (0.0, -0.24, 0.02), 0.06, 0.0, mat=MAGENTA, segments=4)
    for side, s in (("l", -1.0), ("r", 1.0)):
        root = Vector((s * 0.16, 0.02, 0.6))
        k.joints["wing_" + side] = root
        k.part("wing_" + side)
        m.blob((0.075, 0.09, 0.06), root, mat=TRIM)
        k.plank([(s * 0.18, 0.14), (s * 0.66, 0.1), (s * 1.02, -0.14), (s * 0.86, -0.2), (s * 0.2, -0.1)],
                0.55, 0.575, PLATE, 0.3)
        k.plank([(s * 0.18, 0.14), (s * 0.66, 0.1), (s * 1.02, -0.14), (s * 0.66, 0.05), (s * 0.18, 0.08)],
                0.54, 0.59, ORANGE, 0.3)
        k.plank([(s * 0.2, -0.14), (s * 0.55, -0.22), (s * 0.66, -0.42), (s * 0.3, -0.3)], 0.52, 0.535, PLATE, 0.12)
        m.limb((s * 0.55, -0.22, 0.594), (s * 0.66, -0.42, 0.607), 0.022, 0.0, mat=MAGENTA, segments=4)
    k.close()
