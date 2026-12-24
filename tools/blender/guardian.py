"""The Guardian (the third boss): an old beast the natives kept chained under the square of their last city for so long
that the city grew over it. It walks on its fists like a bull-necked ape; on its back stand the paving of the square
and two belfries with their bells; chains hang from its collar and wrists; the natives' brass works are grown into it:
a furnace behind doors in the chest, wheels in the flanks, lidded nests on the shoulders, and one of its two eyes.

Three things change as the fight goes on, and guardian_anim.py poses them: the chains (taut to their stakes, then torn),
the nests (shut, then open) and the furnace doors (shut, then torn open).

Modelled in metres at its size in the game (the top of the taller belfry is the 11.4 of its definition). Every part is
rigid or bends between two bones; every vertex stores them for guardian_anim.py. Materials named "charge*" glow with
EnemyDef.charge. No red: that is the colour of danger. Blender space: front +Y, up +Z, the creature's right is +X.
"""

import math
import random

from mathutils import Matrix, Vector, noise

HEIGHT = 11.4

# Materials: (linear RGB, emission). Used in the game as they are (not the recoloured "body" and "neon").
MATERIALS = {
    "guard_hide": ((0.14, 0.074, 0.046), 0.0),  # warm: under the planet's cold light anything less reads as slate
    "guard_hide_dark": ((0.066, 0.034, 0.023), 0.0),
    "guard_hide_pale": ((0.27, 0.165, 0.105), 0.0),
    "guard_stone": ((0.27, 0.245, 0.21), 0.0),
    "guard_stone_dark": ((0.125, 0.116, 0.108), 0.0),
    "guard_slab": ((0.18, 0.17, 0.16), 0.0),
    "guard_roof": ((0.05, 0.13, 0.12), 0.0),
    "guard_moss": ((0.058, 0.082, 0.032), 0.0),
    "guard_brass": ((0.34, 0.21, 0.065), 0.0),
    "guard_brass_dark": ((0.15, 0.092, 0.035), 0.0),
    "guard_iron": ((0.072, 0.074, 0.086), 0.0),
    "guard_bone": ((0.5, 0.41, 0.27), 0.0),
    "guard_bone_dark": ((0.25, 0.19, 0.12), 0.0),
    "guard_hollow": ((0.006, 0.004, 0.004), 0.0),
    "guard_eye": ((0.85, 0.5, 0.05), 0.7),  # the living one
    # the natives' warm light: dim at rest, the game raises it (toon_vat.gdshader)
    "charge_furnace": ((0.62, 0.23, 0.025), 1.0),
    "charge_lens": ((0.75, 0.42, 0.08), 1.0),
    "charge_seam": ((0.42, 0.17, 0.03), 1.0),
}

BONE_LAYER, SECOND_LAYER, SHARE_LAYER = "bone", "bone_second", "bone_share"
SIDES = {"r": 1.0, "l": -1.0}

# --- Joints (right side; the left mirrors x) -------------------------------------------------------------------------
BODY_AT = Vector((0.0, -0.3, 4.0))
SHOULDER = Vector((2.45, 0.9, 5.3))
ELBOW = Vector((4.05, 0.75, 3.15))
WRIST = Vector((3.85, 2.15, 1.35))
HIP = Vector((1.6, -2.45, 3.25))
KNEE = Vector((2.55, -1.55, 1.95))
ANKLE = Vector((2.3, -2.85, 0.6))
NECK = Vector((0.0, 2.05, 4.55))
JAW = Vector((0.0, 3.05, 3.75))
HEAD_GROWN = 1.2  # the head is drawn about NECK and then grown this much


def grown(point):
    """Where a point drawn on the head ends up."""
    return NECK + (Vector(point) - NECK) * HEAD_GROWN


EYE_LIVING = Vector((-0.66, 4.35, 4.66))  # as drawn; see grown()
EYE_MADE = Vector((0.68, 4.38, 4.66))
FURNACE = Vector((0.0, 2.95, 2.85))
DOOR_HINGE = 1.02  # each door of the furnace swings on its outer edge, this far from the middle
NEST = Vector((2.3, 0.45, 6.55))
NEST_HINGE = Vector((2.3, -0.3, 6.95))
GEAR = Vector((2.62, -0.95, 4.35))
BIG_TOWER = Vector((-1.15, -1.2, 6.25))
SMALL_TOWER = Vector((1.45, -0.55, 6.15))
BIG_BELL = Vector((-1.15, -1.2, 9.3))
SMALL_BELL = Vector((1.45, -0.55, 8.25))
# Chains: from the wrists and from the back down to iron stakes torn out of the square.
WRIST_LINKS, BACK_LINKS, COLLAR_LINKS = 5, 5, 4
WRIST_STAKE = Vector((5.9, -0.6, 0.0))
BACK_HOOK = Vector((1.9, -2.55, 6.0))
BACK_STAKE = Vector((4.6, -5.0, 0.0))
COLLAR_AT = Vector((0.0, 3.2, 2.9))  # where the collar's own chain hangs from, under the chin

BONES = ["body", "head", "jaw", "lid", "door_r", "door_l", "tower_big", "tower_small", "bell_big", "bell_small",
         "tail_0", "tail_1", "tail_2"] \
    + ["collar_%d" % i for i in range(COLLAR_LINKS)] \
    + ["%s_%s" % (part, side) for side in SIDES for part in ("upper", "fore", "hand", "thigh", "shin", "foot",
                                                             "nest", "gear", "wstake", "bstake")] \
    + ["wchain_%s%d" % (side, i) for side in SIDES for i in range(WRIST_LINKS)] \
    + ["bchain_%s%d" % (side, i) for side in SIDES for i in range(BACK_LINKS)]


def mirror(v, s):
    return Vector((v.x * s, v.y, v.z))


class Grower:
    """Adds parts to the Model and says which bones hold them."""

    def __init__(self, m):
        self.m = m
        self.bone = m.bm.verts.layers.int.new(BONE_LAYER)
        self.second = m.bm.verts.layers.int.new(SECOND_LAYER)
        self.share = m.bm.verts.layers.float.new(SHARE_LAYER)
        self.rng = random.Random(11)

    def fresh(self):
        return [v for v in self.m.bm.verts if v[self.bone] == 0]

    def give(self, name):
        """Every vertex added since the last call belongs to bone `name`."""
        index = BONES.index(name) + 1
        for v in self.fresh():
            v[self.bone] = v[self.second] = index

    def hold(self, v, a, b=None, share=0.0):
        v[self.bone] = BONES.index(a) + 1
        v[self.second] = BONES.index(b or a) + 1
        v[self.share] = share

    def tube(self, points, radii, held, mat, segments=8, flat=1.0, lumps=0.0, seed=0):
        """A rounded mass along `points`; held: one bone, or a bone or (bone, bone, share) per point. flat: how much
        the ring is squeezed along its second axis; lumps: how uneven (muscle and hide, not pipe)."""
        bm = self.m.bm
        points = [Vector(p) for p in points]
        side = Vector((1, 0, 0))
        rings = []
        for i, p in enumerate(points):
            way = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
            if abs(way.dot(side)) > 0.93:
                side = Vector((0, 1, 0))
            side = (side - way * side.dot(way)).normalized()
            up = way.cross(side)
            ring = []
            for k in range(segments):
                a = math.tau * (k + 0.5) / segments
                r = radii[i]
                if lumps:
                    r *= 1.0 + lumps * noise.noise(Vector((math.cos(a) * 1.9 + seed, math.sin(a) * 1.9, i * 0.9)))
                v = bm.verts.new(p + side * (math.cos(a) * r) + up * (math.sin(a) * r * flat))
                h = held if isinstance(held, str) else held[i]
                self.hold(v, *((h,) if isinstance(h, str) else h))
                ring.append(v)
            rings.append(ring)
        faces = [bm.faces.new((a[k], a[(k + 1) % segments], b[(k + 1) % segments], b[k]))
                 for a, b in zip(rings, rings[1:]) for k in range(segments)]
        for ring, end in ((rings[0], 0), (rings[-1], -1)):
            way = (points[end] - points[1 if end == 0 else -2]).normalized()
            tip = bm.verts.new(points[end] + way * radii[end] * 0.45)
            h = held if isinstance(held, str) else held[end]
            self.hold(tip, *((h,) if isinstance(h, str) else h))
            faces += [bm.faces.new((ring[k], ring[(k + 1) % segments], tip)) for k in range(segments)]
        index = self.m._index(mat, mat)
        for f in faces:
            f.material_index = index

    def stone(self, at, radii, bone, mat="guard_stone", seed=0, normal=None, spin=0.0, moss=None, cuts=5, detail=1,
              rough=0.1):
        """A dressed or broken stone: radii across, along and out; `normal` is where its third axis points."""
        out = Vector(normal).normalized() if normal else Vector((0.0, 0.0, 1.0))
        matrix = Matrix.Translation(Vector(at)) @ Vector((0, 0, 1)).rotation_difference(out).to_matrix().to_4x4() \
            @ Matrix.Rotation(spin, 4, "Z") @ Matrix.Diagonal(Vector((*radii, 1.0)))
        regions = None
        if moss is not None:
            def regions(local, n):
                return "guard_moss" if n.z > moss else None
        self.m.rock(None, None, mat=mat, seed=seed, cuts=cuts, rough=rough, matrix=matrix, detail=detail,
                    regions=regions)
        self.give(bone)


def _paint(co):
    """Mottled and weathered: darker towards the ground and in broad patches."""
    mottle = 0.88 + 0.26 * noise.noise(Vector((co.x * 1.25, co.y * 1.25, co.z * 1.25)))
    broad = 1.0 + 0.16 * noise.noise(Vector((co.x * 0.45 + 4.0, co.y * 0.45, co.z * 0.45)))
    low = 0.62 + 0.38 * max(0.0, min(1.0, co.z / 3.0))
    v = mottle * broad * low
    return (v * 1.01, v, v * 0.985)


# --- Parts -------------------------------------------------------------------------------------------------------------

def _torso(m, g):
    # The great barrel of it: hips low behind, shoulders high.
    g.tube([(0, -3.0, 3.15), (0, -2.1, 3.7), (0, -0.7, 4.25), (0, 0.8, 4.75), (0, 1.9, 4.6), (0, 2.6, 4.25)],
           [0.95, 1.75, 2.35, 2.55, 1.9, 1.05], "body", "guard_hide", segments=14, flat=0.82, lumps=0.12, seed=1)
    # The belly, paler, slung between the limbs.
    g.tube([(0, -2.2, 2.85), (0, -0.6, 2.75), (0, 1.0, 3.05), (0, 2.2, 3.2)], [0.8, 1.35, 1.45, 0.85], "body",
           "guard_hide_pale", segments=10, flat=0.72, lumps=0.1, seed=4)
    for s in (-1, 1):  # the hill of muscle over each shoulder, and each haunch
        m.blob((1.45, 1.6, 1.55), (s * 2.05, 0.85, 5.35), mat="guard_hide", detail=2)
        m.blob((1.05, 1.25, 1.15), (s * 1.35, -2.35, 3.5), mat="guard_hide", detail=2)
    g.give("body")
    # Ridged folds of old hide on the chest and flanks.
    for s in (-1, 1):
        for y, z, r, tilt in ((1.75, 3.6, 1.15, 0.5), (0.55, 3.45, 1.25, 0.35), (-0.75, 3.35, 1.2, 0.25)):
            g.tube([(s * 1.45, y + 0.35, z + 0.95), (s * (1.45 + r * 0.6), y, z + 0.3), (s * 1.55, y - 0.3, z - 0.55)],
                   [0.1, 0.2, 0.08], "body", "guard_hide_dark", segments=5)


def _tail(m, g):
    """A thick tail that drags, ringed with the drums of a fallen column."""
    spine = [(0, -3.2, 3.0), (0, -4.2, 2.2), (0.15, -5.2, 1.35), (0.45, -6.2, 0.75), (0.9, -7.0, 0.55)]
    g.tube(spine[:2], [0.8, 0.66], ["body", "tail_0"], "guard_hide", segments=8, lumps=0.1)
    g.tube(spine[1:3], [0.66, 0.5], ["tail_0", "tail_1"], "guard_hide", segments=8, lumps=0.1)
    g.tube(spine[2:4], [0.5, 0.36], ["tail_1", "tail_2"], "guard_hide", segments=8, lumps=0.1)
    g.tube(spine[3:], [0.36, 0.26], "tail_2", "guard_hide", segments=7)
    for i, (at, r, bone) in enumerate((((0.02, -4.45, 2.0), 0.72, "tail_0"), ((0.2, -5.45, 1.15), 0.58, "tail_1"))):
        way = Vector(spine[i + 2]) - Vector(spine[i + 1])
        g.stone(at, (r, r, 0.26), bone, seed=40 + i, normal=way, cuts=2, rough=0.04)
    g.stone((0.95, -7.05, 0.62), (0.62, 0.72, 0.56), "tail_2", "guard_stone_dark", seed=44, moss=0.6)
    for i, way in enumerate(((0.9, -0.5, 0.7), (-0.6, -0.9, 0.6), (0.1, -0.4, 1.0))):
        base = Vector((0.95, -7.05, 0.62))
        out = Vector(way).normalized()
        m.limb(base + out * 0.35, base + out * 1.15, 0.17, 0.0, mat="guard_iron", segments=4)
    g.give("tail_2")


def _head(m, g):
    drawn = set(m.bm.verts)
    # A thick neck, the skull low and forward of the shoulders.
    g.tube([(0, 1.7, 4.7), (0, 2.55, 4.55), (0, 3.15, 4.45)], [1.6, 1.3, 1.1], [("body", "head", 0.25),
           ("body", "head", 0.7), "head"], "guard_hide", segments=11, flat=0.92, lumps=0.1, seed=2)
    m.blob((1.28, 1.15, 1.05), (0, 3.45, 4.5), mat="guard_hide", detail=2)
    m.rounded_box((1.5, 1.05, 0.82), (0, 4.3, 3.98), 0.3, rot=(-7, 0, 0), mat="guard_hide_pale", segments=2)
    for s in (-1, 1):  # flared nostrils
        m.blob((0.17, 0.12, 0.15), (s * 0.34, 4.84, 4.08), mat="guard_hollow", detail=1)
        m.limb((s * 0.34, 4.74, 4.27), (s * 0.58, 4.66, 3.96), 0.14, 0.11, mat="guard_hide_dark", segments=5)
    g.give("head")
    # A brow like a lintel, and the crown of the skull armoured with paving.
    for s in (-1, 1):  # two slabs low over the nose and high at the temples: it scowls
        g.stone((s * 0.7, 4.16, 5.1), (0.82, 0.52, 0.3), "head", "guard_stone_dark", seed=3 + s, normal=(-s * 0.34, 0.35, 1),
                rough=0.06)
    g.stone((-0.55, 4.34, 5.0), (0.66, 0.36, 0.24), "head", "guard_hide_dark", seed=8, normal=(-0.28, 0.45, 1))
    g.stone((0.55, 4.36, 5.02), (0.66, 0.36, 0.24), "head", "guard_brass_dark", seed=9, normal=(0.28, 0.45, 1), cuts=3)
    g.stone((0.0, 3.35, 5.48), (0.86, 0.9, 0.3), "head", seed=12, normal=(0, 0.1, 1), moss=0.75)
    g.stone((0.05, 2.5, 5.62), (0.8, 0.66, 0.3), "head", seed=13, normal=(0, -0.2, 1), moss=0.75)
    # Cheeks.
    for s in (-1, 1):
        g.stone((s * 1.02, 3.72, 4.12), (0.34, 0.66, 0.55), "head", "guard_hide_dark", seed=20 + int(s), rough=0.08)
    # Ram's horns: out, back, down and forward again to a point, with a brass band on each.
    for s in (-1, 1):
        horn = [(s * 0.95, 3.45, 5.2), (s * 1.75, 2.95, 5.65), (s * 2.42, 2.55, 5.2), (s * 2.72, 2.75, 4.35),
                (s * 2.66, 3.45, 3.75), (s * 2.55, 4.15, 3.92), (s * 2.64, 4.62, 4.4)]
        g.tube(horn, [0.5, 0.48, 0.43, 0.35, 0.26, 0.16, 0.02], "head", "guard_bone", segments=8)
        for i, r in ((1, 0.55), (3, 0.42)):
            way = (Vector(horn[i + 1]) - Vector(horn[i - 1])).normalized()
            g.tube([Vector(horn[i]) - way * 0.14, Vector(horn[i]) + way * 0.14], [r, r], "head", "guard_brass",
                   segments=8)
    _eyes(m, g)
    _jaw(m, g)
    for v in m.bm.verts:
        if v not in drawn:
            v.co = grown(v.co)


def _eyes(m, g):
    # The living eye: deep, amber, under a heavy lid that moves.
    e = EYE_LIVING
    m.blob((0.4, 0.26, 0.33), e + Vector((0, -0.06, 0)), mat="guard_hollow", detail=2)
    m.blob((0.23, 0.14, 0.2), e + Vector((0, 0.14, -0.02)), mat="guard_eye", detail=2)
    m.blob((0.045, 0.05, 0.17), e + Vector((0.0, 0.275, -0.02)), mat="guard_hollow", detail=1)
    g.give("head")
    g.tube([e + Vector((-0.4, 0.1, 0.14)), e + Vector((0.0, 0.26, 0.22)), e + Vector((0.4, 0.12, 0.12))],
           [0.1, 0.15, 0.1], "lid", "guard_hide_dark", segments=6)
    m.limb(e + Vector((-0.36, 0.1, -0.24)), e + Vector((0.34, 0.14, -0.3)), 0.09, 0.07, mat="guard_hide_dark",
           segments=5)
    g.give("head")
    # The made one: a brass plate riveted over half the face, a ring, and a lens that is never shut.
    e = EYE_MADE
    g.stone(e + Vector((0.16, -0.14, -0.04)), (0.66, 0.72, 0.2), "head", "guard_brass_dark", seed=25,
            normal=(0.25, 1.0, 0.05), cuts=4, rough=0.03)
    ring = 8
    for i in range(ring):
        a0, a1 = math.tau * i / ring, math.tau * (i + 1) / ring
        m.limb(e + Vector((math.cos(a0) * 0.42, 0.14, math.sin(a0) * 0.42)),
               e + Vector((math.cos(a1) * 0.42, 0.14, math.sin(a1) * 0.42)), 0.11, 0.11, mat="guard_brass", segments=5)
    m.cone(0.33, 0.28, 0.3, e + Vector((0, 0.18, 0)), rot=(-90, 0, 0), mat="guard_iron", segments=10)
    m.blob((0.22, 0.13, 0.22), e + Vector((0, 0.32, 0)), mat="charge_lens", detail=2)
    for at in ((0.56, 0.02, 0.38), (0.6, 0.02, -0.34), (0.12, 0.06, -0.55)):
        m.blob((0.075, 0.075, 0.075), e + Vector(at), mat="guard_brass", detail=1)
    m.limb(e + Vector((0.42, 0.05, 0.1)), e + Vector((0.86, -0.4, 0.45)), 0.08, 0.08, mat="guard_brass", segments=5)
    g.give("head")


def _jaw(m, g):
    m.rounded_box((1.62, 1.55, 0.5), (0, 3.98, 3.3), 0.2, rot=(4, 0, 0), mat="guard_hide_dark", segments=2)
    m.rounded_box((1.2, 1.1, 0.2), (0, 3.95, 3.57), 0.08, mat="guard_hollow", segments=1)
    for i in range(-2, 3):
        x = i * 0.26
        m.limb((x, 4.62 - abs(i) * 0.05, 3.52), (x * 1.05, 4.7 - abs(i) * 0.05, 3.95 - 0.05 * (i % 2)), 0.11, 0.0,
               mat="guard_bone_dark", segments=5)
    g.give("jaw")
    for s in (-1, 1):  # two tusks up past the muzzle
        g.tube([(s * 0.76, 4.35, 3.3), (s * 1.08, 4.9, 3.55), (s * 1.16, 5.12, 4.2), (s * 1.02, 5.05, 4.82)],
               [0.27, 0.22, 0.13, 0.01], "jaw", "guard_bone", segments=7)
    for i in range(-2, 3):  # a beard of stone teeth under the chin
        m.limb((i * 0.3, 4.4 - abs(i) * 0.18, 3.1), (i * 0.36, 4.55 - abs(i) * 0.2, 2.62 + abs(i) * 0.1), 0.15, 0.02,
               mat="guard_stone_dark", segments=5)
    g.give("jaw")


def _hump(m, g):
    """The square it was kept under, still on its back: courses of paving over a dome, moss in the joints."""
    center = Vector((0.0, -0.75, 4.75))
    radii = Vector((2.55, 2.75, 1.85))
    rows = ((0.0, 1, 0.0), (0.42, 5, 0.3), (0.8, 8, 0.0), (1.14, 10, 0.2))
    seed = 50
    for tilt, count, turn in rows:
        for i in range(count):
            a = math.tau * (i + turn) / count
            n = Vector((math.sin(tilt) * math.cos(a), math.sin(tilt) * math.sin(a), math.cos(tilt)))
            if tilt > 1.0 and n.y > 0.55:
                continue  # the neck stays clear
            at = center + Vector((n.x * radii.x, n.y * radii.y, n.z * radii.z))
            normal = Vector((n.x / radii.x, n.y / radii.y, n.z / radii.z)).normalized()
            seed += 1
            big = 0.74 if count > 1 else 1.0
            g.stone(at, (big * g.rng.uniform(0.92, 1.18), big * g.rng.uniform(0.85, 1.05), 0.3), "body",
                    ("guard_slab", "guard_stone_dark", "guard_stone")[seed % 3], seed=seed, normal=normal,
                    spin=a + g.rng.uniform(-0.3, 0.3), moss=0.86 if seed % 2 else None, cuts=3, rough=0.08)
    # A skirt of broken wall over the shoulders and hips.
    for i, (at, size, normal) in enumerate((
            ((2.5, 1.05, 6.5), (0.8, 0.95, 0.34), (0.6, 0.2, 0.8)), ((-2.5, 1.05, 6.5), (0.85, 0.9, 0.34), (-0.6, 0.2, 0.8)),
            ((1.7, -3.05, 4.75), (0.75, 0.6, 0.3), (0.4, -0.8, 0.5)), ((-1.6, -3.1, 4.7), (0.8, 0.62, 0.3), (-0.4, -0.8, 0.5)),
            ((0.0, -3.45, 5.0), (0.9, 0.55, 0.3), (0.0, -0.9, 0.45)), ((0.0, 1.2, 6.75), (0.95, 0.75, 0.3), (0.0, 0.35, 0.95)))):
        g.stone(at, size, "body", "guard_stone", seed=90 + i, normal=normal, moss=0.8, cuts=5)
    # An arch of a gate still standing between the towers, and the stump of a pillar.
    for s in (-1, 1):
        m.rounded_box((0.42, 0.42, 1.35), (s * 0.85 + 0.15, -2.45, 6.55), 0.1, mat="guard_stone", segments=1)
    for i, a in enumerate((0.25, 0.75, 1.25, 1.75, 2.25, 2.75)):
        g.stone((0.15 + math.cos(a) * 0.85, -2.45, 7.25 + math.sin(a) * 0.6), (0.3, 0.27, 0.22), "body", "guard_stone",
                seed=100 + i, normal=(math.cos(a), 0, math.sin(a)), cuts=3, rough=0.05)
    m.cone(0.42, 0.36, 1.0, (0.35, 0.65, 6.85), rot=(9, -7, 0), mat="guard_stone", segments=8)
    m.cone(0.55, 0.55, 0.18, (0.41, 0.72, 7.4), rot=(9, -7, 0), mat="guard_stone_dark", segments=8)
    g.give("body")
    # Roots and ivy of the city's gardens trailing over the edge.
    for k in range(14):
        a = math.tau * (k + 0.37 * math.sin(k * 3.1)) / 14
        if math.sin(a) > 0.45:
            continue
        top = center + Vector((math.cos(a) * 2.55, math.sin(a) * 2.75, 0.75))
        out = Vector((math.cos(a), math.sin(a), 0.0))
        drop = 0.9 + 0.8 * ((k * 7) % 3) / 2.0
        g.tube([top, top + out * 0.32 - Vector((0, 0, drop * 0.45)), top + out * 0.22 - Vector((0, 0, drop))],
               [0.11, 0.09, 0.02], "body", "guard_moss", segments=4)


def _bell(m, at, size, bone, g):
    """A bronze bell hanging mouth down, its crown at `at`."""
    before = set(m.bm.verts)
    m.lathe([(0.86 * size, -1.12 * size), (0.78 * size, -0.98 * size), (0.55 * size, -0.62 * size),
             (0.46 * size, -0.22 * size), (0.26 * size, -0.02 * size)], segments=10, mat="guard_brass")
    m.lathe([(0.94 * size, -1.2 * size), (0.9 * size, -1.1 * size)], segments=10, mat="guard_brass_dark")
    for v in m.bm.verts:
        if v not in before:
            v.co += Vector(at)
    m.limb(Vector(at) + Vector((0, 0, -0.55 * size)), Vector(at) + Vector((0, 0, -1.38 * size)), 0.08 * size,
           0.1 * size, mat="guard_iron", segments=5)
    m.blob((0.17 * size, 0.17 * size, 0.17 * size), Vector(at) + Vector((0, 0, -1.4 * size)), mat="guard_iron", detail=1)
    g.give(bone)


def _belfry(m, g, base, width, stem, open_height, bone, bell_at, bell_bone, bell_size, broken=False):
    """A tower of the city: a stem, four posts round the bell, a cornice and a steep roof."""
    x, y, z = base
    half = width / 2.0
    top = z + stem
    m.block([(width * 1.18, width * 1.18, z - 0.3), (width * 1.05, width * 1.05, z + 0.35), (width, width, z + 0.55),
             (width * 0.94, width * 0.94, top)], 0.18, mat="guard_stone", centre=(x, y))
    m.block([(width * 1.16, width * 1.16, top), (width * 1.16, width * 1.16, top + 0.24)], 0.14, mat="guard_stone_dark",
            centre=(x, y))
    for s in (-1, 1):  # a slit of warm light in the stem
        m.box((0.16, 0.06, 0.7), (x + s * 0.28, y + half * 0.98, z + stem * 0.62), mat="charge_seam")
        m.box((0.06, 0.16, 0.7), (x + s * half * 0.98, y, z + stem * 0.62), mat="charge_seam")
    post = width * 0.22
    sill = top + 0.24
    head = sill + open_height
    for k, (sx, sy) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
        h = open_height * (0.55 if broken and k == 0 else 1.0)
        m.rounded_box((post, post, h), (x + sx * (half - post * 0.55), y + sy * (half - post * 0.55), sill + h / 2),
                      0.07, mat="guard_stone", segments=1)
    for k in range(4):  # an arch over each opening: two stones leaning together
        a = math.pi / 2 * k
        out = Vector((math.cos(a), math.sin(a), 0.0))
        along = Vector((-out.y, out.x, 0.0))
        if broken and k in (0, 1):
            continue
        for s in (-1, 1):
            m.limb(Vector((x, y, head - 0.4)) + out * (half - post * 0.55) + along * (s * (half - post)),
                   Vector((x, y, head)) + out * (half - post * 0.55), 0.17, 0.2, mat="guard_stone", segments=4)
    if broken:  # half its cornice and roof are gone
        m.box((width * 1.2, width * 0.52, 0.28), (x, y - half * 0.62, head + 0.14), mat="guard_stone_dark")
        m.cone(half * 1.05, 0.0, width * 0.85, (x, y - half * 0.42, head + 0.28 + width * 0.42), rot=(14, 0, 45),
               mat="guard_roof", segments=4)
    else:
        m.block([(width * 1.2, width * 1.2, head), (width * 1.24, width * 1.24, head + 0.3)], 0.14,
                mat="guard_stone_dark", centre=(x, y))
        m.cone(half * 1.62, half * 0.55, width * 0.6, (x, y, head + 0.3 + width * 0.3), rot=(0, 0, 45), mat="guard_roof",
               segments=4)
        m.cone(half * 0.78, 0.0, width * 0.72, (x, y, head + 0.3 + width * 0.6 + width * 0.34), rot=(0, 0, 45),
               mat="guard_roof", segments=4)
        m.limb((x, y, head + 0.2 + width * 1.28), (x, y, head + 0.75 + width * 1.28), 0.07, 0.03, mat="guard_brass",
               segments=5)
        m.blob((0.15, 0.15, 0.15), (x, y, head + 0.45 + width * 1.28), mat="guard_brass", detail=1)
    m.limb((x - half * 0.8, y, head - 0.06), (x + half * 0.8, y, head - 0.06), 0.11, 0.11, mat="guard_iron", segments=5)
    g.give(bone)
    _bell(m, bell_at, bell_size, bell_bone, g)


def _towers(m, g):
    _belfry(m, g, BIG_TOWER, 1.75, 1.45, 1.75, "tower_big", BIG_BELL, "bell_big", 0.82)
    _belfry(m, g, SMALL_TOWER, 1.45, 0.75, 1.45, "tower_small", SMALL_BELL, "bell_small", 0.68, broken=True)


def _arm(m, g, side, s):
    shoulder, elbow, wrist = (mirror(v, s) for v in (SHOULDER, ELBOW, WRIST))
    upper, fore, hand = "upper_" + side, "fore_" + side, "hand_" + side
    m.blob((0.95, 0.95, 0.95), shoulder, mat="guard_hide", detail=2)
    g.give("body")
    way = elbow - shoulder
    g.tube([shoulder, shoulder + way * 0.42, shoulder + way * 0.8, elbow], [0.88, 1.12, 0.82, 0.66], upper,
           "guard_hide", segments=10, lumps=0.14, seed=5)
    m.blob((0.74, 0.74, 0.74), elbow, mat="guard_hide_dark", detail=2)
    m.limb(elbow, elbow + Vector((s * 0.55, -0.85, 0.35)), 0.36, 0.02, mat="guard_bone_dark", segments=6)
    g.give(upper)
    way = wrist - elbow
    # A forearm like a buttress, far thicker than the upper arm.
    g.tube([elbow, elbow + way * 0.3, elbow + way * 0.66, wrist], [0.68, 1.18, 1.22, 0.82], fore, "guard_hide",
           segments=11, lumps=0.12, seed=6)
    outward = Vector((s, 0.0, 0.35)).normalized()
    ahead = Vector((0.0, 1.0, 0.2)).normalized()
    for i, (t, r, turn) in enumerate(((0.32, 0.78, outward), (0.62, 0.86, outward), (0.56, 0.62, ahead))):
        at = elbow + way * t + turn * 0.98
        g.stone(at, (r, r * 1.15, 0.34), fore, ("guard_stone", "guard_slab", "guard_stone_dark")[i],
                seed=110 + i + (0 if s > 0 else 20), normal=turn, moss=0.7 if i == 0 else None)
    # The shackle: an iron band round the wrist with a ring for its chain.
    axis = way.normalized()
    g.tube([wrist - axis * 0.52, wrist - axis * 0.34, wrist - axis * 0.06, wrist + axis * 0.1],
           [0.9, 1.04, 1.02, 0.84], fore, "guard_iron", segments=10)
    for k in range(5):
        a = math.tau * k / 5
        u = axis.orthogonal().normalized()
        out = u * math.cos(a) + axis.cross(u) * math.sin(a)
        m.blob((0.13, 0.13, 0.13), wrist - axis * 0.2 + out * 1.02, mat="guard_brass", detail=1)
    g.give(fore)
    # The fist, knuckles down: it walks on it and it is the hammer.
    fist = Vector((s * 3.85, 2.75, 0.72))
    m.blob((0.92, 0.95, 0.72), fist + Vector((0, -0.18, 0.16)), mat="guard_hide", detail=2)
    g.give(hand)
    for k, dx in enumerate((-0.66, -0.22, 0.22, 0.66)):
        at = fist + Vector((s * dx, 0.55 - 0.2 * abs(dx), -0.22))
        g.stone(at, (0.3, 0.46, 0.48), hand, "guard_hide_dark", seed=130 + k, rough=0.07, cuts=4)
        m.limb(at + Vector((0, 0.3, 0.02)), at + Vector((0, 0.74, -0.38)), 0.17, 0.02, mat="guard_bone", segments=5)
    g.stone(fist + Vector((s * -0.9, 0.12, -0.18)), (0.34, 0.6, 0.4), hand, "guard_hide_dark", seed=138)
    g.stone(fist + Vector((0, 0.08, 0.7)), (0.86, 0.62, 0.28), hand, "guard_stone_dark", seed=139,
            normal=(s * 0.15, 0.3, 1), moss=0.8)


def _leg(m, g, side, s):
    hip, knee, ankle = (mirror(v, s) for v in (HIP, KNEE, ANKLE))
    thigh, shin, foot = "thigh_" + side, "shin_" + side, "foot_" + side
    way = knee - hip
    g.tube([hip, hip + way * 0.4, knee], [0.92, 1.0, 0.6], thigh, "guard_hide", segments=10, lumps=0.14, seed=7)
    m.blob((0.6, 0.6, 0.6), knee, mat="guard_hide_dark", detail=1)
    g.stone(knee + Vector((s * 0.34, 0.3, 0.1)), (0.5, 0.56, 0.24), thigh, seed=150, normal=(s * 0.6, 0.8, 0.2))
    way = ankle - knee
    g.tube([knee, knee + way * 0.45, ankle], [0.56, 0.6, 0.42], shin, "guard_hide", segments=9, lumps=0.1, seed=8)
    pad = Vector((s * 2.35, -2.4, 0.34))
    g.tube([ankle, pad + Vector((0, -0.05, 0.08))], [0.42, 0.52], foot, "guard_hide_dark", segments=8)
    g.stone(pad, (0.72, 0.9, 0.36), foot, "guard_hide_dark", seed=160, rough=0.06)
    for dx in (-0.45, 0.0, 0.45):
        m.limb(pad + Vector((s * dx, 0.66, -0.02)), pad + Vector((s * dx * 1.25, 1.22, -0.3)), 0.19, 0.02,
               mat="guard_bone", segments=5)
    g.give(foot)


def _works(m, g):
    """The natives' machinery grown into it: the furnace in the chest, wheels in the flanks, nests on the shoulders,
    chimneys and pipes."""
    f = FURNACE
    ring = 10
    for i in range(ring):
        a0, a1 = math.tau * i / ring, math.tau * (i + 1) / ring
        m.limb(f + Vector((math.cos(a0) * 1.12, 0.1, math.sin(a0) * 1.0)),
               f + Vector((math.cos(a1) * 1.12, 0.1, math.sin(a1) * 1.0)), 0.21, 0.21, mat="guard_brass", segments=5)
        if i % 2 == 0:
            m.box((0.17, 0.14, 0.17), f + Vector((math.cos(a0) * 1.14, 0.34, math.sin(a0) * 1.02)), rot=(0, 45, 0),
                  mat="guard_brass_dark")
    m.blob((0.98, 0.32, 0.88), f + Vector((0, -0.1, 0)), mat="guard_hollow", detail=2)
    m.blob((0.62, 0.3, 0.55), f + Vector((0, 0.08, -0.05)), mat="charge_furnace", detail=2)
    for x in (-0.45, 0.0, 0.45):  # coals
        m.rock((0.24, 0.18, 0.2), f + Vector((x, 0.18, -0.5 + abs(x) * 0.2)), mat="charge_furnace", seed=int(x * 10) + 20,
               cuts=3, detail=1)
    g.give("body")
    for side, s in SIDES.items():  # the doors: half a disc each, barred, hinged at the outer edge
        for z, w in ((0.6, 0.66), (0.2, 0.96), (-0.22, 0.95), (-0.62, 0.62)):
            m.rounded_box((w, 0.17, 0.35), f + Vector((s * w / 2, 0.36, z)), 0.06, mat="guard_iron", segments=1)
        m.limb(f + Vector((s * 0.14, 0.48, 0.72)), f + Vector((s * 0.14, 0.48, -0.74)), 0.07, 0.07,
               mat="guard_brass_dark", segments=5)
        m.limb(f + Vector((s * 0.96, 0.46, 0.5)), f + Vector((s * 0.96, 0.46, -0.5)), 0.12, 0.12, mat="guard_brass",
               segments=6)
        m.blob((0.14, 0.1, 0.14), f + Vector((s * 0.34, 0.5, 0.0)), mat="guard_brass", detail=1)
        g.give("door_" + side)
    for side, s in SIDES.items():
        # A wheel half sunk in the flank.
        c = mirror(GEAR, s)
        m.cone(0.86, 0.86, 0.24, c, rot=(0, 90, 0), mat="guard_brass_dark", segments=12)
        m.cone(0.58, 0.58, 0.34, c, rot=(0, 90, 0), mat="guard_brass", segments=10)
        m.cone(0.2, 0.2, 0.52, c, rot=(0, 90, 0), mat="guard_iron", segments=8)
        for k in range(8):
            a = math.tau * k / 8
            m.box((0.24, 0.28, 0.34), (c.x, c.y + math.cos(a) * 0.95, c.z + math.sin(a) * 0.95),
                  rot=(math.degrees(a) - 90.0, 0, 0), mat="guard_brass_dark")
        g.give("gear_" + side)
        # A lidded nest on the shoulder: where what it looses comes from.
        n = mirror(NEST, s)
        m.cone(0.78, 0.66, 0.55, n + Vector((0, 0, -0.06)), mat="guard_brass_dark", segments=10)
        m.cone(0.5, 0.5, 0.1, n + Vector((0, 0, 0.2)), mat="guard_hollow", segments=10)
        m.blob((0.34, 0.34, 0.2), n + Vector((0, 0, 0.16)), mat="charge_furnace", detail=1)
        g.give("body")
        m.cone(0.76, 0.5, 0.26, n + Vector((0, 0, 0.4)), mat="guard_brass", segments=10)
        m.cone(0.3, 0.16, 0.2, n + Vector((0, 0, 0.62)), mat="guard_brass_dark", segments=8)
        g.give("nest_" + side)
    # Chimneys behind the towers and pipes down to the flanks.
    for x, y, h in ((-0.35, -2.35, 1.5), (0.55, -1.75, 1.05)):
        foot = Vector((x, y, 6.2))
        head = foot + Vector((x * 0.15, -0.25, h))
        m.limb(foot, head, 0.27, 0.23, mat="guard_iron", segments=8)
        m.limb(head, head + Vector((x * 0.02, -0.03, 0.18)), 0.33, 0.33, mat="guard_brass_dark", segments=8)
        m.blob((0.2, 0.2, 0.08), head + Vector((x * 0.02, -0.04, 0.2)), mat="guard_hollow", detail=1)
    g.give("body")
    for s in (-1, 1):
        g.tube([(s * 0.5, -2.2, 6.3), (s * 2.0, -2.0, 6.0), (s * 2.55, -1.35, 5.2), (s * 2.55, -1.0, 4.4)],
               [0.16, 0.17, 0.17, 0.2], "body", "guard_brass", segments=7)
        g.tube([(s * 2.45, -0.8, 3.75), (s * 2.1, 0.6, 3.2), (s * 1.4, 2.0, 2.75), (s * 1.05, 2.8, 2.7)],
               [0.17, 0.15, 0.15, 0.2], "body", "guard_brass_dark", segments=7)
    # Seams of light where the works run under the hide.
    for points in (((1.15, 2.75, 3.7), (1.85, 2.0, 4.2), (2.35, 1.6, 4.0)), ((-1.2, 2.7, 3.65), (-1.9, 2.15, 3.5),
                   (-2.45, 1.2, 3.55)), ((2.3, -0.3, 3.4), (2.2, -1.3, 3.1), (1.75, -2.0, 2.75)),
                   ((-2.3, -0.2, 3.45), (-2.15, -1.25, 3.0), (-1.7, -2.05, 2.8))):
        g.tube(points, [0.05, 0.09, 0.03], "body", "charge_seam", segments=4)


def _link(m, at, along, side, length, width, thick):
    """A square chain link lying along `along`, flat towards `side`: one ring of sixteen corners, so that a dozen of
    them cost the animation texture little."""
    a, w = Vector(along).normalized() * (length / 2), Vector(side).normalized() * (width / 2)
    n = a.cross(w).normalized() * thick
    at = Vector(at)
    inner_a, inner_w = a * max(0.1, 1.0 - 4.0 * thick / length), w * max(0.15, 1.0 - 4.0 * thick / width)
    rings = []
    for out_a, out_w, lift in ((a, w, 1.0), (inner_a, inner_w, 1.0), (inner_a, inner_w, -1.0), (a, w, -1.0)):
        rings.append([m.bm.verts.new(at + out_a * x + out_w * y + n * lift)
                      for x, y in ((1, 1), (-1, 1), (-1, -1), (1, -1))])
    index = m._index("guard_iron", "guard_iron")
    for j in range(4):
        low, high = rings[j], rings[(j + 1) % 4]
        for i in range(4):
            face = m.bm.faces.new((low[i], low[(i + 1) % 4], high[(i + 1) % 4], high[i]))
            face.material_index = index


def chain_points(kind, s):
    """Where a chain runs at rest, end to end: its links are spread along it."""
    if kind == "wrist":
        return mirror(WRIST + Vector((0.95, -0.35, -0.1)), s), mirror(WRIST_STAKE + Vector((0, 0, 0.55)), s)
    return mirror(BACK_HOOK, s), mirror(BACK_STAKE + Vector((0, 0, 0.55)), s)


def chain_rest(kind, s, i):
    """Where link i of a chain lies at rest, and which way."""
    a, b = chain_points(kind, s)
    count = WRIST_LINKS if kind == "wrist" else BACK_LINKS
    return a.lerp(b, (i + 0.5) / count), (b - a).normalized()


def _stake(m, g, at, s, bone):
    at = Vector(at)
    m.limb(at + Vector((0, 0, -0.1)), at + Vector((s * 0.12, -0.08, 0.9)), 0.26, 0.2, mat="guard_iron", segments=6)
    m.limb(at + Vector((s * 0.12, -0.08, 0.9)), at + Vector((s * 0.14, -0.09, 1.08)), 0.34, 0.3, mat="guard_brass_dark",
           segments=8)
    m.rock((0.55, 0.55, 0.24), at + Vector((0, 0, 0.06)), mat="guard_slab", seed=int(at.x * 7) % 30, cuts=5, detail=1)
    g.give(bone)


def _chains(m, g):
    for side, s in SIDES.items():
        for kind, prefix, count, size in (("wrist", "wchain", WRIST_LINKS, (0.66, 0.42, 0.095)),
                                          ("back", "bchain", BACK_LINKS, (1.0, 0.52, 0.115))):
            a, b = chain_points(kind, s)
            for i in range(count):
                at, way = chain_rest(kind, s, i)
                flat = way.cross(Vector((0, 0, 1))).normalized()
                if i % 2:
                    flat = way.cross(flat).normalized()
                _link(m, at, way, flat, max(size[0], (b - a).length / count * 1.3), size[1], size[2])
                g.give("%s_%s%d" % (prefix, side, i))
        _stake(m, g, mirror(WRIST_STAKE, s), s, "wstake_" + side)
        _stake(m, g, mirror(BACK_STAKE, s), s, "bstake_" + side)
        m.blob((0.3, 0.3, 0.3), mirror(BACK_HOOK, s), mat="guard_iron", detail=1)
        g.give("body")
    # The collar, and what is left of the chain that held its neck down.
    ring = 14
    for i in range(ring):
        a0, a1 = math.tau * i / ring, math.tau * (i + 1) / ring

        def point(a):
            return Vector((math.cos(a) * 1.55, 2.45 + math.sin(a) * 0.3, 4.5 + math.sin(a) * 1.42))

        m.limb(point(a0), point(a1), 0.22, 0.22, mat="guard_iron", segments=5)
        if i % 2 == 0:
            m.blob((0.15, 0.15, 0.15), point(a0) + Vector((0, 0.24, 0)), mat="guard_brass", detail=1)
    g.give("head")
    for i in range(COLLAR_LINKS):
        _link(m, COLLAR_AT + Vector((0, 0, -0.42 * i)), (0, 0, 1), (1, 0, 0) if i % 2 else (0, 1, 0), 0.6, 0.38, 0.085)
        g.give("collar_%d" % i)


def build(m):
    """Adds the Guardian's parts to the Model `m` (build_models.py)."""
    m.sharp_angle = 66.0  # soft facets: fewer vertex ids, so a smaller animation texture
    m.ao = 0.62
    m.ao_distance = 0.7
    m.paint = _paint
    g = Grower(m)
    _torso(m, g)
    _tail(m, g)
    _head(m, g)
    _hump(m, g)
    _towers(m, g)
    for side, s in SIDES.items():
        _arm(m, g, side, s)
        _leg(m, g, side, s)
    _works(m, g)
    _chains(m, g)
    stray = g.fresh()
    if stray:
        raise ValueError("guardian: %d vertices have no bone" % len(stray))
