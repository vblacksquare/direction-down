"""The Keeper of the Drowned Harbour (the second planet's boss): a great crab of the dead sea that has grown into the
harbour's beacon. The tower leans on its back and its lamp still burns; one arm is its own claw, the other the boom of a
harbour crane with a chain and an anchor. Wet dark chitin, pale barnacles, hanging weed, the stone and dull metal of the
natives, and their warm light on their own works alone. No red: that is the colour of danger telegraphs.

Modelled in metres at its size in the game (the top is the 8.6 of its definition, so the game does not scale it). Every
part is rigid or bends between two bones; every vertex stores them for keeper_anim.py.
Blender space: front +Y, up +Z, the creature's right is +X.
"""

import math
import random

from mathutils import Euler, Matrix, Vector, noise

HEIGHT = 8.6

# Materials: (linear RGB, emission). Used in the game as they are (not the recoloured "body" and "neon").
MATERIALS = {
    "keeper_shell": ((0.052, 0.078, 0.108), 0.0),
    "keeper_claw": ((0.2, 0.158, 0.138), 0.0),
    "keeper_shell_pale": ((0.23, 0.22, 0.2), 0.0),
    "keeper_belly": ((0.25, 0.2, 0.165), 0.0),
    "keeper_barnacle": ((0.38, 0.38, 0.35), 0.0),
    "keeper_hollow": ((0.008, 0.01, 0.013), 0.0),
    "keeper_weed": ((0.03, 0.072, 0.048), 0.0),
    "keeper_stone": ((0.078, 0.083, 0.095), 0.0),
    "keeper_metal": ((0.13, 0.137, 0.152), 0.0),
    "keeper_rust": ((0.2, 0.093, 0.048), 0.0),
    "keeper_cloth": ((0.24, 0.215, 0.18), 0.0),
    "keeper_timber": ((0.095, 0.068, 0.05), 0.0),
    "keeper_eye": ((0.45, 0.72, 0.62), 0.5),
    "keeper_lamp": ((1.0, 0.38, 0.03), 2.0),
    "keeper_seam": ((0.9, 0.46, 0.1), 1.0),
}

BONE_LAYER, SECOND_LAYER, SHARE_LAYER = "bone", "bone_second", "bone_share"
SIDES = {"r": 1.0, "l": -1.0}

# --- Joints ------------------------------------------------------------------------------------------------------------
BODY_AT = Vector((0.0, -0.1, 2.35))
# Legs, front to back, on the right side; the left mirrors x. (hip, knee, foot)
LEGS = [
    (Vector((1.85, 0.75, 2.05)), Vector((3.45, 1.5, 3.3)), Vector((4.2, 2.3, 0.0))),
    (Vector((2.0, -0.2, 2.0)), Vector((3.75, -0.25, 3.35)), Vector((4.6, -0.35, 0.0))),
    (Vector((1.8, -1.15, 2.0)), Vector((3.3, -2.05, 3.15)), Vector((3.95, -3.0, 0.0))),
]
# The great claw, on its right.
SHOULDER = Vector((1.8, 1.25, 2.15))
ELBOW = Vector((3.7, 1.8, 3.2))
WRIST = Vector((3.4, 2.7, 2.6))
# The hand is drawn about DRAWN_WRIST and then grown to HAND times that, at WRIST.
DRAWN_WRIST = Vector((2.85, 2.95, 2.15))
HAND = 1.38


def grown(point):
    """Where a point drawn on the hand ends up."""
    return WRIST + (Vector(point) - DRAWN_WRIST) * HAND


DRAWN_JAW = Vector((2.85, 3.95, 2.4))
GAPE = math.radians(17.0)  # how far the pincer stands open at rest
JAW_PIVOT = grown(DRAWN_JAW)
CLAW_TIP = grown((2.2, 5.6, 2.0))
# The crane's boom, on its left, and what hangs from it.
BOOM_ROOT = Vector((-1.8, 1.2, 2.35))
BOOM_MID = Vector((-3.05, 2.05, 4.0))
BOOM_TIP = Vector((-3.0, 4.0, 4.05))
ANCHOR = Vector((-3.0, 4.05, 0.0))  # its crown, resting on the ground
ANCHOR_RING = Vector((-3.0, 4.05, 1.95))
CHAIN_LINKS = 9
# The beacon.
TOWER_FOOT = Vector((0.0, -0.45, 3.2))
LAMP_AT = Vector((0.0, -0.45, 7.3))
LEAN = Matrix.Translation(TOWER_FOOT) @ Euler((math.radians(10.0), math.radians(-6.0), 0.0)).to_matrix().to_4x4() \
    @ Matrix.Translation(-TOWER_FOOT)
SHUTTERS = 4
EYE = Vector((0.6, 1.62, 2.55))
JAWS = Vector((0.0, 1.75, 1.95))

BONES = ["body", "tower", "lamp", "jaws", "eye_r", "eye_l", "arm_upper", "arm_fore", "hand", "pincer",
         "boom_upper", "boom_fore", "anchor"] \
    + ["chain_%d" % i for i in range(CHAIN_LINKS)] \
    + ["shutter_%d" % i for i in range(SHUTTERS)] \
    + ["%s_%s%d" % (part, side, i) for side in SIDES for i in range(3) for part in ("thigh", "shin")]


def mirror(v, s):
    return Vector((v.x * s, v.y, v.z))


class Grower:
    """Adds parts to the Model and says which bones hold them."""

    def __init__(self, m):
        self.m = m
        self.bone = m.bm.verts.layers.int.new(BONE_LAYER)
        self.second = m.bm.verts.layers.int.new(SECOND_LAYER)
        self.share = m.bm.verts.layers.float.new(SHARE_LAYER)
        self.rng = random.Random(7)

    def fresh(self):
        return [v for v in self.m.bm.verts if v[self.bone] == 0]

    def give(self, name, lean=False):
        """Every vertex added since the last call belongs to bone `name`; lean: and stands on the leaning tower."""
        index = BONES.index(name) + 1
        for v in self.fresh():
            v[self.bone] = v[self.second] = index
            if lean:
                v.co = LEAN @ v.co

    def hold(self, v, a, b=None, share=0.0):
        v[self.bone] = BONES.index(a) + 1
        v[self.second] = BONES.index(b or a) + 1
        v[self.share] = share

    def tube(self, points, radii, held, mat, segments=7, flat=1.0, ridge=0.0, lean=False):
        """A tube through `points`; held: one bone, or (bone, bone, share of the second) per point. flat: how much the
        ring is squeezed along the second axis (chitin plates are not round)."""
        bm = self.m.bm
        points = [Vector(p) for p in points]
        side = Vector((1, 0, 0))
        rings = []
        for i, p in enumerate(points):
            way = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
            if abs(way.dot(side)) > 0.95:
                side = Vector((0, 1, 0))
            side = (side - way * side.dot(way)).normalized()
            up = way.cross(side)
            ring = []
            for k in range(segments):
                a = math.tau * (k + 0.5) / segments
                r = radii[i] * (1.0 + ridge * (1.0 if k % 2 else -1.0))
                co = p + side * (math.cos(a) * r) + up * (math.sin(a) * r * flat)
                v = bm.verts.new(LEAN @ co if lean else co)
                h = held if isinstance(held, str) else held[i]
                self.hold(v, *((h,) if isinstance(h, str) else h))
                ring.append(v)
            rings.append(ring)
        faces = [bm.faces.new((a[k], a[(k + 1) % segments], b[(k + 1) % segments], b[k]))
                 for a, b in zip(rings, rings[1:]) for k in range(segments)]
        for ring, end in ((rings[0], 0), (rings[-1], -1)):
            tip = bm.verts.new(LEAN @ points[end] if lean else points[end])
            h = held if isinstance(held, str) else held[end]
            self.hold(tip, *((h,) if isinstance(h, str) else h))
            faces += [bm.faces.new((ring[k], ring[(k + 1) % segments], tip)) for k in range(segments)]
        index = self.m._index(mat, mat)
        for f in faces:
            f.material_index = index

    def barnacles(self, at, normal, size, bone, count=5, lean=False):
        """A cluster of pale cups with dark mouths."""
        at, normal = Vector(at), Vector(normal).normalized()
        u = normal.orthogonal().normalized()
        w = normal.cross(u)
        for i in range(count):
            r = size * self.rng.uniform(0.45, 1.0) * (1.0 if i else 1.25)
            off = u * self.rng.uniform(-2.0, 2.0) * size + w * self.rng.uniform(-2.0, 2.0) * size if i else Vector()
            base = at + off
            n = (normal + u * self.rng.uniform(-0.35, 0.35) + w * self.rng.uniform(-0.35, 0.35)).normalized()
            rot = [math.degrees(a) for a in Vector((0, 0, 1)).rotation_difference(n).to_euler()]
            h = r * self.rng.uniform(0.8, 1.35)
            self.m.cone(r, r * 0.55, h, base + n * h * 0.3, rot=rot, mat="keeper_barnacle", segments=5)
            if r > size * 0.75:  # only the big ones show their mouths
                self.m.cone(r * 0.34, r * 0.02, r * 0.2, base + n * (h * 0.82), rot=rot, mat="keeper_hollow", segments=3)
        self.give(bone, lean)

    def weed(self, at, length, width, bone, out=(0.0, 0.0), lean=False):
        """Weed hanging in a torn ribbon from `at`, drifting out by `out` (x, y) towards its end."""
        a = Vector(at)
        drift = Vector((out[0], out[1], 0.0))
        across = Vector((-drift.y, drift.x, 0.0))
        across = across.normalized() if across.length > 1e-3 else Vector((1.0, 0.0, 0.0))
        phase = self.rng.uniform(0.0, 6.0)

        def point(u, v):
            wide = width * (1.0 - 0.75 * v) * (1.0 + 0.25 * math.sin(v * 9.0 + phase))
            sway = math.sin(v * 7.0 + phase) * 0.09 * v
            return a + drift * v + Vector((0.0, 0.0, -length * v)) + across * (u * wide + sway)

        self.m.surface(point, 1, 4, 0.03, mat="keeper_weed")
        self.give(bone, lean)


def _paint(co):
    """Mottled and wet: darker towards the ground, a pale crust of salt high up."""
    mottle = 0.86 + 0.3 * noise.noise(Vector((co.x * 1.7, co.y * 1.7, co.z * 1.7)))
    low = 0.66 + 0.34 * max(0.0, min(1.0, co.z / 2.6))
    salt = 1.0 + 0.28 * max(0.0, noise.noise(Vector((co.x * 3.1 + 9.0, co.y * 3.1, co.z * 2.3))) - 0.15) \
        * max(0.0, min(1.0, (co.z - 2.4) / 1.5)) * 2.2
    v = mottle * low * salt
    return (v, v, v * 1.01)


# --- Parts -------------------------------------------------------------------------------------------------------------

def _carapace_point(a, f, lift):
    """A point of the shell: a round the body (0 right, 90 front), f share of the radius, lift above its middle."""
    ca, sa = math.cos(a), math.sin(a)
    wide = 2.5 + 0.18 * max(0.0, sa) - 0.12 * max(0.0, -sa)
    deep = 1.9 if sa > 0 else 2.05
    bump = 1.0 + 0.05 * noise.noise(Vector((ca * 3.0, sa * 3.0, lift * 2.0)))
    # A shoulder on each side of the front and a ridge down the back.
    hump = 0.22 * math.exp(-((abs(ca) - 0.72) ** 2) * 14.0) * max(0.0, sa + 0.2) * (1.0 if lift > 0.4 else 0.0)
    return BODY_AT + Vector((ca * wide * f * bump, sa * deep * f * bump, lift + hump * f))


def _carapace(m, g):
    segments = 30
    profile = [(0.22, -0.78), (0.62, -0.66), (0.9, -0.38), (1.02, -0.06), (0.98, 0.14), (0.9, 0.36), (0.74, 0.66),
               (0.52, 0.93), (0.28, 1.08), (0.08, 1.15)]
    rings = []
    for f, lift in profile:
        rings.append([m.bm.verts.new(_carapace_point(math.tau * k / segments, f, lift)) for k in range(segments)])
    faces = {"keeper_belly": [], "keeper_shell": [], "keeper_shell_pale": []}
    for j, (a, b) in enumerate(zip(rings, rings[1:])):
        for k in range(segments):
            n = (k + 1) % segments
            mat = "keeper_belly" if j < 2 else "keeper_shell_pale" if j == 3 else "keeper_shell"
            faces[mat].append(m.bm.faces.new((a[k], a[n], b[n], b[k])))
    faces["keeper_belly"].append(m.bm.faces.new(list(reversed(rings[0]))))
    faces["keeper_shell"].append(m.bm.faces.new(rings[-1]))
    for mat, made in faces.items():
        index = m._index(mat, mat)
        for face in made:
            face.material_index = index
    g.give("body")
    # Teeth along the front of the shell and two horns over its corners.
    for k in range(-6, 7):
        if k == 0:
            continue
        a = math.pi / 2 + k * 0.2
        base = _carapace_point(a, 0.98, 0.02)
        out = Vector((math.cos(a), math.sin(a), 0.12)).normalized()
        size = 0.2 + 0.035 * abs(k)
        m.limb(base - out * 0.1, base + out * size * 2.3 + Vector((0, 0, 0.04 * abs(k))), size * 0.55, 0.0,
               mat="keeper_shell_pale", segments=5)
    for a in (0.12, math.pi - 0.12, -0.42, math.pi + 0.42):
        base = _carapace_point(a, 0.9, 0.3)
        out = Vector((math.cos(a), math.sin(a) * 0.6, 0.55)).normalized()
        m.limb(base - out * 0.2, base + out * 0.95, 0.24, 0.0, mat="keeper_shell_pale", segments=5)
    g.give("body")
    # Ridged plates down the back.
    for i, (y, z, w) in enumerate(((-1.75, 2.95, 1.5), (-1.3, 3.25, 1.75), (-0.85, 3.42, 1.6))):
        for s in (-1, 1):
            m.limb((s * 0.15, y, z + 0.14), (s * w, y - 0.2, z - 0.28), 0.17, 0.05, mat="keeper_shell_pale", segments=5)
    g.give("body")


def _face(m, g):
    # The mouth: a dark cleft under the front teeth, with two plates that work.
    m.rounded_box((1.3, 0.5, 0.6), (0.0, 1.55, 1.98), 0.16, mat="keeper_hollow")
    g.give("body")
    for s in (-1, 1):
        m.rounded_box((0.44, 0.22, 0.6), (s * 0.27, 1.88, 1.86), 0.09, rot=(12, s * 14, s * -8), mat="keeper_belly")
        m.limb((s * 0.3, 1.95, 1.66), (s * 0.12, 2.12, 1.3), 0.11, 0.0, mat="keeper_shell_pale", segments=5)
    g.give("jaws")
    for side, s in SIDES.items():
        eye = mirror(EYE, s)
        m.limb(eye, eye + Vector((s * 0.26, 0.4, 0.68)), 0.24, 0.17, mat="keeper_shell", segments=7)
        ball = eye + Vector((s * 0.29, 0.45, 0.82))
        m.blob((0.31, 0.3, 0.33), ball, mat="keeper_hollow", detail=2)
        m.blob((0.11, 0.07, 0.14), ball + Vector((s * 0.02, 0.27, 0.0)), mat="keeper_eye", detail=1)
        m.limb(ball + Vector((0, -0.07, 0.24)), ball + Vector((s * 0.02, 0.24, 0.42)), 0.24, 0.04,
               mat="keeper_shell_pale", segments=5)  # a heavy lid: it looks tired
        g.give("eye_" + side)
        # Long feelers.
        root = Vector((s * 0.2, 1.85, 2.3))
        g.tube([root, root + Vector((s * 0.35, 0.75, 0.3)), root + Vector((s * 0.85, 1.35, 0.3)),
                root + Vector((s * 1.45, 1.7, -0.1))], [0.07, 0.05, 0.035, 0.012], "eye_" + side,
               "keeper_shell_pale", segments=5)


def _leg(m, g, side, s, i):
    hip, knee, foot = (mirror(v, s) for v in LEGS[i])
    thigh, shin = "thigh_%s%d" % (side, i), "shin_%s%d" % (side, i)
    m.blob((0.5, 0.5, 0.46), hip, mat="keeper_shell_pale", detail=2)
    g.give("body")
    way = knee - hip
    g.tube([hip, hip + way * 0.3, hip + way * 0.72, knee], [0.45, 0.62, 0.5, 0.33], thigh, "keeper_shell",
           segments=8, flat=0.8)
    m.blob((0.42, 0.42, 0.42), knee, mat="keeper_shell_pale", detail=1)
    m.limb(knee, knee + Vector((s * 0.24, 0.0, 0.62)), 0.18, 0.0, mat="keeper_shell_pale", segments=5)
    m.limb(hip + way * 0.55 + Vector((0, 0, 0.3)), hip + way * 0.62 + Vector((s * 0.05, 0, 0.82)), 0.14, 0.0,
           mat="keeper_shell_pale", segments=4)
    g.give(thigh)
    low = foot - knee
    ankle = knee + low * 0.74
    g.tube([knee, knee + low * 0.28, ankle], [0.32, 0.45, 0.24], shin, "keeper_shell", segments=7, flat=0.75)
    g.tube([ankle, knee + low * 0.86, foot + Vector((0, 0, 0.02))], [0.27, 0.18, 0.03], shin, "keeper_shell_pale",
           segments=6)
    for at, size in ((0.35, 0.3), (0.55, 0.24)):
        p = knee + low * at + Vector((s * 0.2, 0, 0.08))
        m.limb(p, p + Vector((s * size, 0, size * 0.55)), 0.09, 0.0, mat="keeper_shell_pale", segments=4)
    g.give(shin)
    if i == 1:
        g.barnacles(hip + way * 0.45 + Vector((0, 0, 0.36)), (s * -0.2, 0, 1), 0.1, thigh, 5)
    g.weed(knee + Vector((s * -0.1, 0, -0.2)), 0.95 + 0.2 * i, 0.14, shin, out=(s * 0.15, -0.2))


def _claw(m, g):
    m.blob((0.62, 0.6, 0.55), SHOULDER, mat="keeper_shell_pale", detail=2)
    g.give("body")
    way = ELBOW - SHOULDER
    g.tube([SHOULDER, SHOULDER + way * 0.5, ELBOW], [0.4, 0.55, 0.42], "arm_upper", "keeper_shell", segments=9, flat=0.85)
    m.blob((0.46, 0.46, 0.44), ELBOW, mat="keeper_shell_pale", detail=1)
    m.limb(ELBOW, ELBOW + Vector((0.55, -0.15, 0.55)), 0.22, 0.0, mat="keeper_shell_pale", segments=5)
    g.give("arm_upper")
    way = WRIST - ELBOW
    g.tube([ELBOW, ELBOW + way * 0.55, WRIST], [0.46, 0.68, 0.55], "arm_fore", "keeper_shell", segments=9)
    for at in (0.35, 0.7):
        p = ELBOW + way * at + Vector((0.42, 0, 0.25))
        m.limb(p, p + Vector((0.45, 0.05, 0.3)), 0.14, 0.0, mat="keeper_shell_pale", segments=4)
    g.give("arm_fore")
    # The great hand: a swollen palm, a fixed finger below and a pincer above.
    drawn = set(m.bm.verts)
    g.tube([DRAWN_WRIST, (2.82, 3.3, 2.12), (2.78, 3.75, 2.08), (2.72, 4.2, 2.02)], [0.45, 0.82, 0.88, 0.56], "hand",
           "keeper_claw", segments=11, flat=0.86)
    g.tube([(2.72, 4.0, 1.85), (2.6, 4.75, 1.52), (2.38, 5.35, 1.6), (2.15, 5.72, 1.9)], [0.45, 0.32, 0.19, 0.02],
           "hand", "keeper_shell_pale", segments=8, flat=0.8)
    for at, size in (((2.62, 4.6, 1.8), 0.17), ((2.45, 5.0, 1.77), 0.14), ((2.3, 5.35, 1.82), 0.1)):
        m.limb(at, Vector(at) + Vector((-0.02, -0.02, size * 1.6)), size * 0.6, 0.0, mat="keeper_barnacle", segments=4)
    for x, y, z in ((3.45, 3.6, 2.35), (3.4, 4.0, 2.1), (3.2, 3.3, 2.6)):
        m.limb((x, y, z), (x + 0.4, y + 0.15, z + 0.2), 0.16, 0.0, mat="keeper_shell_pale", segments=5)
    g.give("hand")
    palm = set(m.bm.verts)
    g.tube([DRAWN_JAW + Vector((-0.05, -0.2, 0.0)), (2.75, 4.7, 2.85), (2.48, 5.35, 2.72), (2.15, 5.7, 2.2)],
           [0.44, 0.34, 0.2, 0.02], "pincer", "keeper_claw", segments=8, flat=0.82)
    for at, size in (((2.7, 4.65, 2.55), 0.16), ((2.55, 5.05, 2.52), 0.14), ((2.36, 5.4, 2.45), 0.1)):
        m.limb(at, Vector(at) + Vector((-0.02, 0.02, -size * 1.7)), size * 0.6, 0.0, mat="keeper_barnacle", segments=4)
    g.give("pincer")
    g.barnacles((3.15, 3.6, 2.75), (0.6, 0, 1), 0.14, "hand", 7)
    g.barnacles((2.55, 4.0, 2.75), (-0.2, 0.2, 1), 0.09, "hand", 4)
    open_up = Matrix.Translation(DRAWN_JAW) @ Matrix.Rotation(GAPE, 4, "X") @ Matrix.Translation(-DRAWN_JAW)
    pincer = BONES.index("pincer") + 1
    for v in m.bm.verts:
        if v not in drawn:
            if v not in palm and v[g.bone] == pincer:
                v.co = open_up @ v.co
            v.co = grown(v.co)
    g.weed(grown((2.75, 3.4, 1.55)), 1.1, 0.24, "hand", out=(0.1, -0.25))
    g.weed((3.15, 2.3, 2.3), 1.4, 0.2, "arm_fore", out=(0.2, -0.2))


def _lattice(m, g, a, b, half, bone, bays, mat="keeper_rust"):
    """A square-sectioned girder of four chords and zigzag braces from a to b."""
    a, b = Vector(a), Vector(b)
    way = (b - a).normalized()
    u = way.orthogonal().normalized()
    w = way.cross(u)
    corners = [u * half + w * half, -u * half + w * half, -u * half - w * half, u * half - w * half]
    for c in corners:
        m.limb(a + c, b + c * 0.7, 0.085, 0.07, mat=mat, segments=4)
    for i in range(bays):
        t0, t1 = i / bays, (i + 1) / bays
        for k in range(4):
            p0 = a.lerp(b, t0) + corners[k] * (1.0 - 0.3 * t0)
            p1 = a.lerp(b, t1) + corners[(k + 1) % 4] * (1.0 - 0.3 * t1)
            m.limb(p0, p1, 0.045, 0.045, mat=mat, segments=3)
    g.give(bone)


def _wheel(m, at, radius, thick, mat="keeper_metal"):
    m.cone(radius, radius, thick, at, rot=(0, 90, 0), mat=mat, segments=10)
    m.cone(radius * 0.3, radius * 0.3, thick * 1.8, at, rot=(0, 90, 0), mat="keeper_rust", segments=8)


def _boom(m, g):
    # The flesh has closed round the root of the crane.
    m.blob((0.68, 0.64, 0.6), BOOM_ROOT, mat="keeper_shell", detail=2)
    g.give("body")
    for dx, dy, dz in ((0.2, 0.25, 0.3), (-0.25, 0.2, -0.2), (-0.15, -0.1, 0.4)):
        g.tube([BOOM_ROOT + Vector((dx, dy, dz)), BOOM_ROOT.lerp(BOOM_MID, 0.45) + Vector((dx * 0.6, dy * 0.4, dz * 0.4))],
               [0.2, 0.03], [("body", "boom_upper", 0.6), "boom_upper"], "keeper_shell_pale", segments=6)
    _lattice(m, g, BOOM_ROOT, BOOM_MID, 0.3, "boom_upper", 4)
    _wheel(m, BOOM_MID, 0.45, 0.5)
    g.give("boom_upper")
    _lattice(m, g, BOOM_MID, BOOM_TIP, 0.25, "boom_fore", 4)
    _wheel(m, BOOM_TIP, 0.4, 0.34)
    m.rounded_box((0.62, 0.5, 0.2), BOOM_TIP + Vector((0, 0, 0.3)), 0.06, mat="keeper_metal")
    g.give("boom_fore")
    g.barnacles(BOOM_MID + Vector((0, 0, 0.45)), (0, 0, 1), 0.11, "boom_upper", 5)
    for at, length in (((-2.6, 2.9, 3.75), 1.25), ((-3.3, 3.2, 3.75), 0.8), ((-2.55, 1.75, 3.4), 1.0)):
        g.weed(at, length, 0.16, "boom_fore" if at[1] > 2.2 else "boom_upper", out=(0.0, -0.18))
    _chain(m, g)
    _anchor(m, g)


def _ring(m, at, rx, rz, thick, turn, segments=6, mat="keeper_metal"):
    """A chain link: a flat ring standing upright, facing `turn` radians about Z."""
    at = Vector(at)
    across = Vector((math.cos(turn), math.sin(turn), 0.0))
    points = [at + across * (math.cos(math.tau * i / segments) * rx) + Vector((0, 0, math.sin(math.tau * i / segments) * rz))
              for i in range(segments)]
    for i in range(segments):
        m.limb(points[i], points[(i + 1) % segments], thick, thick, mat=mat, segments=3)


def chain_rest(i):
    """Where link i of the chain hangs at rest, from the boom's tip down to the anchor's ring."""
    return BOOM_TIP.lerp(ANCHOR_RING, (i + 0.5) / CHAIN_LINKS)


def _chain(m, g):
    for i in range(CHAIN_LINKS):
        _ring(m, chain_rest(i), 0.14, 0.15, 0.045, 0.4 if i % 2 else 0.4 + math.pi / 2)
        g.give("chain_%d" % i)


def _anchor(m, g):
    a = ANCHOR
    m.limb(a + Vector((0, 0, 0.3)), a + Vector((0, 0, 1.78)), 0.2, 0.14, mat="keeper_metal", segments=6)
    _ring(m, ANCHOR_RING, 0.22, 0.22, 0.06, 0.0, mat="keeper_rust")
    m.limb(a + Vector((-0.72, 0, 1.55)), a + Vector((0.72, 0, 1.55)), 0.1, 0.1, mat="keeper_rust", segments=6)
    for s in (-1, 1):
        m.blob((0.13, 0.13, 0.13), a + Vector((s * 0.74, 0, 1.55)), mat="keeper_rust")
        g.tube([a + Vector((0, 0, 0.3)), a + Vector((s * 0.55, 0, 0.14)), a + Vector((s * 0.95, 0, 0.45)),
                a + Vector((s * 1.04, 0, 0.9))], [0.22, 0.18, 0.14, 0.08], "anchor", "keeper_metal", segments=6)
        m.blade(a + Vector((s * 0.99, 0, 0.65)), a + Vector((s * 1.02, 0, 1.22)), 0.14, 0.46, mat="keeper_metal")
    g.give("anchor")
    g.barnacles(a + Vector((0.0, 0.16, 0.8)), (0, 1, 0.2), 0.08, "anchor", 4)
    g.weed(a + Vector((-0.6, 0.05, 1.5)), 0.85, 0.13, "anchor", out=(0.0, 0.1))


def _tower(m, g):
    x, y = TOWER_FOOT.x, TOWER_FOOT.y
    c = Vector((x, y, 0.0))

    def lathe(profile, segments, mat):
        before = set(m.bm.verts)
        m.lathe(profile, segments=segments, mat=mat)
        for v in m.bm.verts:
            if v not in before:
                v.co += c

    # A drum of the ancients' stone, sunk into the shell.
    lathe([(1.45, 2.95), (1.3, 3.4), (1.34, 3.5)], 9, "keeper_stone")
    lathe([(1.55, 3.5), (1.55, 3.72), (1.4, 3.78)], 9, "keeper_stone")
    lathe([(1.2, 3.78), (1.08, 4.3), (1.2, 4.36), (1.2, 4.52), (0.9, 4.58)], 9, "keeper_stone")
    for i in range(9):
        a = math.tau * (i + 0.5) / 9
        out = Vector((math.cos(a), math.sin(a), 0.0))
        if i % 3 != 1:  # warm seams in the old stone
            m.box((0.07, 0.34, 0.09), c + out * 1.55 + Vector((0, 0, 3.61)), rot=(0, 0, math.degrees(a)), mat="keeper_seam")
        if i % 2 == 0:
            m.box((0.4, 0.62, 0.5), c + out * 1.32 + Vector((0, 0, 3.1)), rot=(0, 6, math.degrees(a)), mat="keeper_stone")
    m.box((0.1, 0.5, 0.6), c + Vector((0.0, 1.1, 4.05)), rot=(0, 0, 90), mat="keeper_hollow")  # a door nobody uses
    m.box((0.12, 0.07, 0.62), c + Vector((0.3, 1.12, 4.05)), mat="keeper_seam")
    g.give("tower", lean=True)
    # The shell has grown up round the drum and holds it: the beacon is not carried, it is part of the animal.
    for a, reach, thick in ((0.35, 4.55, 0.34), (1.15, 4.05, 0.26), (2.2, 4.75, 0.36), (3.05, 4.15, 0.28),
                            (3.95, 4.5, 0.33), (4.85, 3.95, 0.3), (5.7, 4.35, 0.32)):
        out = Vector((math.cos(a), math.sin(a), 0.0))
        twist = Vector((-out.y, out.x, 0.0))
        points = [c + out * 2.05 + Vector((0, 0, 2.95)), c + out * 1.68 + twist * 0.12 + Vector((0, 0, 3.5)),
                  c + out * 1.5 + twist * 0.3 + Vector((0, 0, (reach + 3.5) / 2)), c + out * 1.12 + twist * 0.5 + Vector((0, 0, reach))]
        points = [points[0]] + [LEAN @ p for p in points[1:]]
        g.tube(points, [thick, thick * 0.82, thick * 0.55, 0.03],
               ["body", ("body", "tower", 0.6), "tower", "tower"], "keeper_shell", segments=7, flat=0.7, ridge=0.12)
    # The frame: four legs, braced, one brace gone.
    foot = [c + Vector((sx * 0.72, sy * 0.72, 4.5)) for sx, sy in ((1, 1), (-1, 1), (-1, -1), (1, -1))]
    head = [c + Vector((sx * 0.5, sy * 0.5, 6.65)) for sx, sy in ((1, 1), (-1, 1), (-1, -1), (1, -1))]
    for k in range(4):
        m.limb(foot[k], head[k], 0.17, 0.12, mat="keeper_metal", segments=5)
        n = (k + 1) % 4
        m.limb(foot[k].lerp(head[k], 0.04), foot[n].lerp(head[n], 0.5), 0.065, 0.065, mat="keeper_rust", segments=3)
        if k != 2:
            m.limb(foot[n].lerp(head[n], 0.04), foot[k].lerp(head[k], 0.5), 0.065, 0.065, mat="keeper_rust", segments=3)
        m.limb(foot[k].lerp(head[k], 0.5), foot[n].lerp(head[n], 0.5), 0.08, 0.08, mat="keeper_metal", segments=4)
        m.limb(foot[k].lerp(head[k], 0.55), foot[k].lerp(head[k], 0.98), 0.05, 0.05, mat="keeper_seam", segments=3)
    # The gallery round its middle, with what is left of the rail.
    lathe([(0.95, 5.5), (1.12, 5.58), (1.12, 5.66), (0.95, 5.7)], 10, "keeper_metal")
    for i in range(10):
        if i in (3, 4, 8):
            continue
        a = math.tau * (i + 0.5) / 10
        p = c + Vector((math.cos(a) * 1.08, math.sin(a) * 1.08, 5.66))
        m.limb(p, p + Vector((0, 0, 0.42)), 0.04, 0.035, mat="keeper_metal", segments=3)
        if i not in (2, 7):
            b = a + math.tau / 10
            q = c + Vector((math.cos(b) * 1.08, math.sin(b) * 1.08, 5.66))
            m.limb(p + Vector((0, 0, 0.42)), q + Vector((0, 0, 0.4)), 0.035, 0.035, mat="keeper_rust", segments=3)
    g.give("tower", lean=True)
    # The fog horn, pointing back over its shoulder.
    g.tube([c + Vector((-0.15, -0.2, 5.95)), c + Vector((-0.6, -0.85, 6.0)), c + Vector((-0.95, -1.4, 6.05)),
            c + Vector((-1.2, -1.82, 6.12))], [0.14, 0.17, 0.3, 0.66], "tower", "keeper_rust", segments=10, lean=True)
    way = Vector((-0.55, -0.83, 0.1)).normalized()
    rot = [math.degrees(a) for a in Vector((0, 0, 1)).rotation_difference(way).to_euler()]
    m.cone(0.52, 0.52, 0.06, c + Vector((-1.21, -1.84, 6.12)), rot=rot, mat="keeper_hollow", segments=10)
    g.give("tower", lean=True)
    # The lamp room.
    lathe([(0.6, 6.55), (1.05, 6.72), (1.05, 6.86), (0.9, 6.9)], 8, "keeper_stone")
    for i in range(8):
        a = math.tau * i / 8
        p = c + Vector((math.cos(a) * 0.8, math.sin(a) * 0.8, 6.88))
        m.limb(p, p + Vector((0, 0, 0.95)), 0.055, 0.055, mat="keeper_metal", segments=4)
    # The roof in eight sheets: one is gone and one hangs by its top.
    sheets = [(0.95, 7.8), (1.25, 7.86), (1.14, 8.0), (0.62, 8.3), (0.2, 8.44)]
    for i in range(8):
        if i == 1:
            continue

        def sheet(u, v, i=i):
            at = v * (len(sheets) - 1)
            j = min(int(at), len(sheets) - 2)
            r = sheets[j][0] + (sheets[j + 1][0] - sheets[j][0]) * (at - j)
            z = sheets[j][1] + (sheets[j + 1][1] - sheets[j][1]) * (at - j)
            a = math.tau * (i + 0.5 + u * 0.5) / 8
            if i == 2:  # torn loose: it sags out and down
                r += (1.0 - v) * 0.22
                z -= (1.0 - v) * 0.34
            return c + Vector((math.cos(a) * r, math.sin(a) * r, z))

        m.surface(sheet, 1, 4, 0.05, mat="keeper_metal")
    lathe([(0.3, 8.38), (0.2, 8.5), (0.09, 8.6)], 6, "keeper_rust")
    m.limb(c + Vector((0, 0, 8.55)), c + Vector((0, 0, 8.86)), 0.05, 0.02, mat="keeper_rust", segments=4)
    for i in range(8):
        a = math.tau * (i + 0.5) / 8
        m.limb(c + Vector((math.cos(a) * 1.18, math.sin(a) * 1.18, 7.9)),
               c + Vector((math.cos(a) * 0.3, math.sin(a) * 0.3, 8.42)), 0.05, 0.04, mat="keeper_rust", segments=4)
    g.give("tower", lean=True)
    # The light itself, and the hoods that open round it.
    lathe([(0.3, 6.9), (0.62, 7.06), (0.7, 7.34), (0.62, 7.62), (0.3, 7.78)], 8, "keeper_lamp")
    for sx in (1, -1):  # two lenses, so that its turning shows
        m.blob((0.16, 0.36, 0.36), c + Vector((sx * 0.7, 0.0, 7.34)), mat="keeper_lamp", detail=1)
    g.give("lamp", lean=True)
    for i in range(SHUTTERS):
        before = set(m.bm.verts)
        frame = Matrix.Translation(c) @ Matrix.Rotation(math.tau * (i + 0.5) / SHUTTERS, 4, "Z")
        m.curved_plate(frame, 0.95, 34.0, 7.0, 7.74, 0.06, mat="keeper_metal", segments=4, flare=0.04)
        g.give("shutter_%d" % i, lean=True)
    g.barnacles((x + 1.35, y + 0.3, 3.8), (0.7, 0.2, 1), 0.14, "tower", 7, lean=True)
    g.barnacles((x - 0.9, y - 1.15, 3.75), (-0.5, -0.7, 0.8), 0.17, "tower", 6, lean=True)
    g.barnacles((x - 0.55, y + 0.95, 4.55), (-0.3, 0.6, 1), 0.09, "tower", 4, lean=True)
    for at, length, width, out in (((1.05, 0.2, 5.55), 1.6, 0.2, (0.18, 0.0)), ((-0.6, 0.9, 5.55), 1.15, 0.16, (0.0, 0.15)),
                                   ((-1.02, -0.1, 6.72), 1.1, 0.14, (-0.15, 0.0)), ((0.3, -1.05, 5.55), 1.9, 0.22, (0.0, -0.2)),
                                   ((0.95, 0.55, 7.86), 0.95, 0.12, (0.15, 0.1))):
        g.weed((x + at[0], y + at[1], at[2]), length, width, "tower", out=out, lean=True)


def _wreckage(m, g):
    """What the sea has left on its back: a spar with a rag of sail, planks, a rope or two."""
    spar0, spar1 = Vector((0.9, -1.45, 2.9)), Vector((2.9, -2.75, 5.3))
    m.limb(spar0, spar1, 0.16, 0.09, mat="keeper_timber", segments=6)
    yard0, yard1 = spar0.lerp(spar1, 0.82) + Vector((-0.85, -0.5, 0.0)), spar0.lerp(spar1, 0.82) + Vector((0.85, 0.5, 0.05))
    m.limb(yard0, yard1, 0.07, 0.06, mat="keeper_timber", segments=5)
    g.give("body")

    for left, right, fall in ((0.02, 0.34, 1.25), (0.38, 0.62, 0.55), (0.68, 0.96, 0.95)):
        def rag(u, v, left=left, right=right, fall=fall):
            mid, half = (left + right) / 2.0, (right - left) / 2.0
            at = yard0.lerp(yard1, mid + u * half * (1.0 - 0.6 * v))
            return at + Vector((0.14 * math.sin(v * 3.0 + u * 2.0) * v, -0.26 * math.sin(v * 2.2) - 0.12 * v,
                                -fall * v * (1.0 - 0.3 * abs(math.sin(u * 3.7 + left * 9.0)))))

        m.surface(rag, 2, 4, 0.025, mat="keeper_cloth")
    g.give("body")
    for at, size, rot in (((-1.55, -1.25, 3.0), (0.28, 2.0, 0.09), (18, -22, -28)), ((-1.85, -0.7, 2.95), (0.24, 1.5, 0.08), (8, -30, -55)),
                          ((1.75, 0.55, 3.12), (0.26, 1.35, 0.08), (-6, 26, 64))):
        m.box(size, at, rot=rot, mat="keeper_timber")
    g.give("body")
    # Ropes from the gallery down to the shell, sagging.
    for top, low in ((Vector((1.05, -0.45, 5.62)), Vector((2.35, -1.0, 2.75))), (Vector((-0.5, -1.45, 5.62)), Vector((-1.7, -1.75, 2.75))),
                     (Vector((-1.05, -0.3, 5.62)), Vector((-2.4, 0.2, 2.8)))):
        top = LEAN @ top
        points = [top.lerp(low, i / 5) + Vector((0, 0, -0.55 * math.sin(math.pi * i / 5))) for i in range(6)]
        held = [("tower", "body", i / 5) for i in range(6)]
        g.tube(points, [0.04] * 6, held, "keeper_timber", segments=3)
    for at, normal, size, count in (((-1.55, 0.75, 3.12), (-0.5, 0.3, 1), 0.16, 8), ((1.2, -1.55, 3.05), (0.3, -0.5, 1), 0.19, 7),
                                    ((2.2, 0.3, 2.82), (0.9, 0.1, 0.8), 0.12, 5), ((-0.9, 1.45, 3.0), (-0.2, 0.6, 1), 0.1, 5),
                                    ((-2.25, -0.75, 2.75), (-1, -0.2, 0.7), 0.13, 6), ((0.25, -1.95, 2.75), (0.1, -1, 0.6), 0.14, 5),
                                    ((0.95, 1.5, 3.02), (0.25, 0.7, 1), 0.08, 4)):
        g.barnacles(at, normal, size, "body", count)
    # Weed hanging from the rim of the shell all round, thickest behind.
    for k in range(22):
        a = math.tau * (k + 0.3 * math.sin(k * 2.7)) / 22
        if 0.85 < a < 2.3:  # the face stays clear
            continue
        behind = max(0.0, -math.sin(a))
        at = _carapace_point(a, 0.97, -0.12)
        out = Vector((math.cos(a), math.sin(a)))
        g.weed(at, 0.55 + 0.85 * behind + 0.3 * (k % 3), 0.17 + 0.06 * (k % 2), "body", out=(out.x * 0.22, out.y * 0.22))


def build(m):
    """Adds the Keeper's parts to the Model `m` (build_models.py)."""
    m.sharp_angle = 52.0  # soft facets: fewer vertex ids, so a smaller animation texture
    m.ao = 0.6
    m.ao_distance = 0.45
    m.paint = _paint
    g = Grower(m)
    _carapace(m, g)
    _face(m, g)
    for side, s in SIDES.items():
        for i in range(3):
            _leg(m, g, side, s, i)
    _claw(m, g)
    _boom(m, g)
    _tower(m, g)
    _wreckage(m, g)
    stray = g.fresh()
    if stray:
        raise ValueError("keeper: %d vertices have no bone" % len(stray))
