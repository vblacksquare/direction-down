"""The natives' army (mods/core/army.gd): bulwark, mortar, herald and stinger, built by build_models.py.

One people, told in the same shapes as the first planet's fauna: big chipped round masses, a face with a mood, and a
few calm natural colours: dusky skin, fired clay, old bone, dark cloth, and one amber light for their eyes and fires.
Each kind is one exaggerated thing: the bulwark is its shield, the mortar is a belly with a stove, the herald is a
throat under a banner, the stinger is an eye. Red is left to what attacks (the game draws it on the ground).

Every part is tagged with the bone that moves it (a vertex layer), and RIGS keeps each model's joints for
army_anim.py, which bakes their animations.
"""

import math

from mathutils import Euler, Matrix, Vector, noise

CLAY = "army_clay"
SKIN = "army_skin"
BONE = "army_bone"
DARK = "army_dark"
GLOW = "army_glow"

# Linear RGB and emission, added to build_models.MATERIALS.
MATERIALS = {
    CLAY: ((0.56, 0.2, 0.055), 0.0),
    SKIN: ((0.42, 0.25, 0.23), 0.0),
    BONE: ((0.68, 0.55, 0.34), 0.0),
    DARK: ((0.07, 0.032, 0.045), 0.0),
    GLOW: ((1.0, 0.36, 0.015), 1.1),
}

# model name -> {"bones": [names, by the tag - 1], "joints": {name: point}}
RIGS = {}


def mottle(scale=3.2, floor=0.72, top=1.2):
    """Vertex colours of weathered things: uneven blotches, darker towards the ground."""

    def paint(co):
        n = noise.noise(Vector(co) * scale) * 0.7 + noise.noise(Vector(co) * scale * 2.3 + Vector((5.2, 1.3, 7.1))) * 0.3
        up = min(1.0, max(0.0, co.z / top))
        v = (0.86 + 0.24 * n) * (floor + (1.0 - floor) * up * up * (3 - 2 * up))
        return (v, v, v)

    return paint


class Kit:
    """A Model with tags: part("bone") makes what is built next belong to that bone."""

    def __init__(self, m, ao=0.5, ao_distance=0.2):
        self.m = m
        m.ao = ao
        m.ao_distance = ao_distance
        m.sharp_angle = 62.0  # soft rounded masses, and far fewer vertices to animate
        m.paint = mottle()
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

    # ------------------------------------------------------------ shapes

    def rock(self, radii, loc, mat, seed=0, cuts=3, rot=(0, 0, 0), rough=0.05, detail=2, moss=None):
        """A chipped round mass, as the golem's stones are."""
        self.m.rock(radii, loc, rot=rot, mat=mat, seed=seed, cuts=cuts, rough=rough, detail=detail, moss=moss)

    def lump(self, radii, loc, mat, rot=(0, 0, 0), sides=6):
        """A small rounded mass of few facets: a fist, a boot, an eye, a knob. The smallest get one band less."""
        mtx = Matrix.Translation(Vector(loc)) @ Euler([math.radians(a) for a in rot]).to_matrix().to_4x4() \
            @ Matrix.Diagonal(Vector((*radii, 1.0)))
        rings = []
        lats = (-40.0, 40.0) if max(radii) < 0.1 else (-50.0, 0.0, 50.0)
        wide, tall = (1.12, 1.3) if len(lats) == 2 else (1.04, 1.15)
        for k, lat in enumerate(lats):
            a = math.radians(lat if abs(lat) > 0 else 0.0)
            rings.append([self.m.bm.verts.new(mtx @ Vector((
                math.cos(a) * math.cos(math.tau * (i + 0.5 * (k % 2)) / sides) * wide,
                math.cos(a) * math.sin(math.tau * (i + 0.5 * (k % 2)) / sides) * wide,
                math.sin(a) * tall))) for i in range(sides)])
        self.m._skin_rings(rings, mat)

    def ball(self, radii, loc, mat, rot=(0, 0, 0), sides=11, bands=5):
        """A big smooth mass: a belly, a sac, an eyeball."""
        mtx = Matrix.Translation(Vector(loc)) @ Euler([math.radians(a) for a in rot]).to_matrix().to_4x4() \
            @ Matrix.Diagonal(Vector((*radii, 1.0)))
        rings = []
        for k in range(bands):
            a = math.radians(-64.0 + 128.0 * k / (bands - 1))
            rings.append([self.m.bm.verts.new(mtx @ Vector((
                math.cos(a) * math.cos(math.tau * (i + 0.5 * (k % 2)) / sides) * 1.02,
                math.cos(a) * math.sin(math.tau * (i + 0.5 * (k % 2)) / sides) * 1.02,
                math.sin(a) * 1.09))) for i in range(sides)])
        self.m._skin_rings(rings, mat)

    def stud(self, centre, rx, rz, depth, mat, sides=8, roll=0.0):
        """A round thing seen from the front: an eye, an iris, a boss. roll: degrees, clockwise seen from the front."""
        c = Vector(centre)
        turn = Euler((0.0, math.radians(roll), 0.0)).to_matrix()
        rings = [[self.m.bm.verts.new(c + turn @ Vector((math.cos(math.tau * i / sides) * rx * r, y * depth,
                                                         math.sin(math.tau * i / sides) * rz * r)))
                  for i in range(sides)] for r, y in ((0.8, -1.0), (1.0, 0.0), (0.62, 1.0))]
        self.m._skin_rings(rings, mat)

    def stub(self, p0, p1, r0, r1, mat, sides=6, bulge=1.12):
        """A thick limb from p0 to p1 that swells in the middle and rounds off at both ends."""
        a, b = Vector(p0), Vector(p1)
        d = b - a
        turn = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix()
        rings = []
        for t, r in ((-0.05, r0 * 0.6), (0.2, r0), (0.82, (r0 + r1) / 2 * bulge), (1.06, r1 * 0.6)):
            rings.append([self.m.bm.verts.new(a + d * t + turn @ Vector((math.cos(math.tau * i / sides) * r,
                                                                         math.sin(math.tau * i / sides) * r, 0.0)))
                          for i in range(sides)])
        self.m._skin_rings(rings, mat)

    def tube(self, points, r, mat, sides=5):
        """One rounded strip through `points`, its ends narrowed: a lip, a strap."""
        pts = [Vector(p) for p in points]
        rings = []
        for i, p in enumerate(pts):
            d = pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]
            turn = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix()
            thick = r * (0.6 if i in (0, len(pts) - 1) else 1.0)
            rings.append([self.m.bm.verts.new(p + turn @ Vector((math.cos(math.tau * k / sides) * thick,
                                                                 math.sin(math.tau * k / sides) * thick, 0.0)))
                          for k in range(sides)])
        self.m._skin_rings(rings, mat)

    def horn(self, points, r, mat=BONE, sides=5):
        """A curved tusk or claw through `points`, `r` thick at the root and sharp at the end."""
        n = len(points) - 1
        for k, (a, b) in enumerate(zip(points, points[1:])):
            self.m.limb(a, b, r * (1 - k / n) + 0.004, r * (1 - (k + 1) / n), mat=mat, segments=sides)

    def disc(self, centre, rx, rz, profile, mat, sides=12):
        """A thick round slab facing +Y: profile = [(share of the radius, y from the centre), ...] back to front."""
        c = Vector(centre)
        rings = [[self.m.bm.verts.new(c + Vector((math.cos(math.tau * (i + 0.5) / sides) * rx * r, y,
                                                  math.sin(math.tau * (i + 0.5) / sides) * rz * r)))
                  for i in range(sides)] for r, y in profile]
        self.m._skin_rings(rings, mat)

    def eye_sign(self, at, size, face=1.0):
        """The army's sign, an open eye: bone lids, an amber iris, a dark pupil. `face`: +1 front, -1 back."""
        c = Vector(at)
        w, h = size, size * 0.6
        self.m.bar([(c.y - 0.02, c.z - h), (c.y + 0.02, c.z - h), (c.y + 0.02, c.z + h), (c.y - 0.02, c.z + h)],
                   c.x - w * 0.42, c.x + w * 0.42, mat=BONE)
        for s in (-1.0, 1.0):  # the corners
            self.m.limb((c.x + s * w * 0.4, c.y, c.z), (c.x + s * w * 1.05, c.y, c.z), h * 0.95, 0.0, mat=BONE,
                        segments=4)
        self.stud(c + Vector((0, face * 0.04, 0)), w * 0.42, w * 0.42, size * 0.14 * face, GLOW, sides=7)
        self.stud(c + Vector((0, face * (0.045 + size * 0.14), 0)), w * 0.13, w * 0.26, size * 0.1 * face, DARK, sides=4)


# ---------------------------------------------------------------- the people


def _legs(k, hip_z, hip_x, knee_y, thick, foot=0.34):
    """Short bowed legs: the knee forward, a broad clay boot on the ground."""
    knee_z = hip_z * 0.56
    for side, s in (("l", -1.0), ("r", 1.0)):
        hip = Vector((s * hip_x, 0.0, hip_z))
        knee = Vector((s * (hip_x + 0.06), knee_y, knee_z))
        ankle = Vector((s * (hip_x + 0.07), -knee_y * 0.3, thick * 1.2))
        k.joints["hip_" + side] = hip
        k.joints["knee_" + side] = knee
        k.part("thigh_" + side)
        k.stub(hip, knee, thick * 1.15, thick * 0.95, DARK)
        k.part("shin_" + side)
        k.stub(knee, ankle, thick * 0.9, thick * 0.8, SKIN)
        k.lump((thick * 1.25, foot * 0.58, thick * 0.85), (ankle.x, ankle.y + foot * 0.2, thick * 0.78), CLAY, sides=8)


def _face(k, centre, w, h, d, mood, eye=1.0, seed=0, gap=0.21):
    """A head of the people: a round skull, amber eyes deep under a brow that shows what it feels (mood: degrees of
    frown, negative for a sorry face), and a big nose."""
    c = Vector(centre)
    k.rock((w / 2, d / 2, h / 2), c, SKIN, seed=seed + 1, cuts=3, rough=0.03)
    for s in (-1.0, 1.0):
        k.stud(c + Vector((s * w * gap, d * 0.47, h * 0.02)), w * 0.12 * eye, h * 0.11 * eye, d * 0.08, GLOW,
               roll=-s * mood * 0.4)
        k.lump((w * 0.21, d * 0.14, h * 0.085), c + Vector((s * w * gap, d * 0.45, h * 0.18)), CLAY,
               rot=(0, -s * mood, 0), sides=6)
    k.lump((w * 0.1, d * 0.14, h * 0.12), c + Vector((0, d * 0.5, -h * 0.14)), SKIN, sides=6)


def _arm(k, side, s, shoulder, elbow, hand, thick, fist, pad=1.0):
    shoulder, elbow, hand = Vector(shoulder), Vector(elbow), Vector(hand)
    k.joints["shoulder_" + side] = shoulder
    k.joints["elbow_" + side] = elbow
    k.part("arm_" + side)
    k.stub(shoulder, elbow, thick * 0.95, thick * 0.8, SKIN)
    k.lump((thick * 1.75 * pad, thick * 1.7 * pad, thick * 1.45 * pad), shoulder + Vector((s * thick * 0.4, 0, thick * 0.5)),
           CLAY, rot=(0, s * 20, 0), sides=8)
    k.part("fore_" + side)
    k.stub(elbow, hand, thick * 0.9, thick * 1.15, CLAY)
    k.lump((fist, fist * 1.05, fist * 0.95), hand, SKIN, sides=8)


# ---------------------------------------------------------------- the four


def bulwark(m):
    """A head peeking over a shield as wide as two of them, and two fists on its rim: all that is seen from the front."""
    k = Kit(m, ao_distance=0.24)
    _legs(k, 0.62, 0.27, 0.16, 0.135, 0.42)
    k.joints["hips"] = Vector((0.0, -0.05, 0.68))
    k.part("torso")
    k.rock((0.5, 0.42, 0.45), (0.0, -0.1, 1.02), SKIN, seed=3, cuts=3)
    k.rock((0.55, 0.34, 0.47), (0.0, -0.28, 1.1), CLAY, seed=11, cuts=5)  # the shell on its back
    k.lump((0.44, 0.34, 0.14), (0.0, -0.06, 0.7), DARK, sides=9)  # belt
    for z, y in ((1.36, -0.5), (1.14, -0.57), (0.9, -0.52)):  # spines down its back, for who got behind it
        m.limb((0.0, y + 0.08, z), (0.0, y - 0.11, z + 0.08), 0.085, 0.0, mat=BONE, segments=5)
    k.joints["neck"] = Vector((0.0, 0.08, 1.4))
    k.part("head")
    head = Vector((0.0, 0.14, 1.6))
    _face(k, head, 0.58, 0.5, 0.5, mood=20, eye=1.15, seed=20)
    k.lump((0.34, 0.22, 0.12), head + Vector((0, 0.1, -0.19)), SKIN, sides=8)  # the jaw, thrust out
    k.lump((0.31, 0.29, 0.14), head + Vector((0, -0.05, 0.22)), CLAY, sides=8)  # cap
    for s in (-1.0, 1.0):
        k.horn([head + Vector((s * 0.17, 0.34, -0.19)), head + Vector((s * 0.21, 0.4, -0.08)),
                head + Vector((s * 0.2, 0.39, 0.0))], 0.05)  # tusks up from the jaw
        k.horn([head + Vector((s * 0.28, -0.04, 0.2)), head + Vector((s * 0.45, -0.07, 0.24)),
                head + Vector((s * 0.52, -0.08, 0.36))], 0.075)
    for side, s in (("l", -1.0), ("r", 1.0)):
        _arm(k, side, s, (s * 0.5, -0.06, 1.24), (s * 0.73, 0.2, 0.98), (s * 0.63, 0.58, 1.02), 0.13, 0.16, 1.1)
    k.joints["shield"] = Vector((0.0, 0.55, 0.9))
    k.part("shield")
    at = Vector((0.0, 0.64, 0.79))
    k.disc(at, 0.67, 0.67, [(0.9, -0.09), (1.0, -0.03), (0.98, 0.04), (0.85, 0.08)], CLAY, sides=11)  # rim
    k.disc(at, 0.67, 0.67, [(0.84, 0.0), (0.78, 0.1), (0.42, 0.16), (0.18, 0.17)], DARK, sides=11)  # the field
    for i in range(6):
        a = math.tau * (i + 0.5) / 6
        k.lump((0.07, 0.06, 0.062), at + Vector((math.cos(a) * 0.59, 0.085, math.sin(a) * 0.59)), BONE, sides=5)
    k.eye_sign(at + Vector((0.0, 0.18, 0.02)), 0.3)
    k.close()


def mortar(m):
    """A belly on two little legs, a sorry face on top of it and a clay stove on its back with the fire looking out."""
    k = Kit(m, ao_distance=0.22)
    _legs(k, 0.45, 0.27, 0.1, 0.12, 0.34)
    k.joints["hips"] = Vector((0.0, 0.0, 0.48))
    k.part("torso")
    k.ball((0.62, 0.54, 0.47), (0.0, 0.08, 0.79), SKIN, sides=12)
    k.lump((0.05, 0.04, 0.05), (0.0, 0.6, 0.7), DARK, sides=6)  # navel
    k.disc((0.0, 0.08, 0.5), 0.51, 0.09, [(1.0, -0.4), (1.04, 0.0), (1.0, 0.38)], CLAY, sides=10)  # belt under it
    k.lump((0.13, 0.08, 0.1), (0.0, 0.52, 0.49), BONE, sides=6)  # its buckle
    for s in (-1.0, 1.0):  # straps of the load
        k.tube([(s * 0.34, -0.2, 1.2), (s * 0.36, 0.14, 1.25), (s * 0.38, 0.42, 1.08), (s * 0.36, 0.52, 0.86),
                (s * 0.31, 0.53, 0.66)], 0.05, DARK, sides=4)
    k.joints["neck"] = Vector((0.0, 0.34, 1.12))
    k.part("head")
    head = Vector((0.0, 0.42, 1.23))
    _face(k, head, 0.44, 0.38, 0.38, mood=-22, eye=1.05, seed=30)
    for s in (-1.0, 1.0):  # a moustache that droops
        k.horn([head + Vector((s * 0.02, 0.23, -0.1)), head + Vector((s * 0.17, 0.2, -0.13)),
                head + Vector((s * 0.25, 0.14, -0.27)), head + Vector((s * 0.25, 0.14, -0.38))], 0.055)
    k.lump((0.22, 0.21, 0.1), head + Vector((0, -0.05, 0.19)), CLAY, sides=8)  # cap
    k.lump((0.06, 0.06, 0.07), head + Vector((0, -0.05, 0.31)), BONE, sides=6)
    for side, s in (("l", -1.0), ("r", 1.0)):
        _arm(k, side, s, (s * 0.54, 0.16, 1.02), (s * 0.76, 0.26, 0.74), (s * 0.54, 0.57, 0.64), 0.1, 0.13, 0.9)
    base, mouth = Vector((0.0, -0.46, 0.97)), Vector((0.0, -0.3, 1.56))
    k.joints["barrel"] = base
    k.part("barrel")
    d = (mouth - base).normalized()
    k.rock((0.68, 0.42, 0.45), base + Vector((0, -0.04, 0.03)), CLAY, seed=33, cuts=4, rough=0.04)  # the kiln
    k.stub(base.lerp(mouth, 0.4), mouth, 0.24, 0.25, CLAY, sides=8, bulge=0.86)  # its neck
    tilt = Vector((0, 0, 1)).rotation_difference(d).to_matrix()
    lean = tuple(math.degrees(v) for v in tilt.to_euler())
    rings = []  # the thick lip of its mouth, a collar open at the top
    for r, h in ((0.25, -0.07), (0.35, -0.01), (0.33, 0.08), (0.23, 0.07)):
        rings.append([m.bm.verts.new(mouth + tilt @ Vector((math.cos(math.tau * i / 9) * r, math.sin(math.tau * i / 9) * r, h)))
                      for i in range(9)])
    m._skin_rings(rings, CLAY)
    k.lump((0.23, 0.23, 0.06), mouth + d * 0.08, GLOW, rot=lean, sides=8)
    for x, y, h, bend in ((-0.02, 0.0, 0.27, 0.11), (0.14, -0.03, 0.17, 0.06), (-0.16, 0.03, 0.13, -0.06)):
        root = mouth + Vector((x, y, 0.09))  # tongues of flame, curling as they rise
        middle = root + Vector((bend, -0.02, h * 0.55))
        m.limb(root, middle, 0.09, 0.065, mat=GLOW, segments=5)
        m.limb(middle, root + Vector((-bend * 0.2, -0.05, h)), 0.065, 0.0, mat=GLOW, segments=5)
    for s in (-1.0, 1.0):  # fire seen through the doors in its sides
        k.stud(base + Vector((s * 0.4, 0.3, 0.1)), 0.11, 0.14, 0.03, DARK, sides=8)
        k.stud(base + Vector((s * 0.4, 0.34, 0.09)), 0.07, 0.1, 0.02, GLOW, sides=6)
    k.close()


def herald(m):
    """A throat on legs: a mouth that never shuts over a swelling sac, little eyes on top, and the banner."""
    k = Kit(m, ao_distance=0.22)
    _legs(k, 0.86, 0.19, 0.14, 0.105, 0.32)
    k.joints["hips"] = Vector((0.0, -0.02, 0.9))
    k.part("torso")
    k.rock((0.33, 0.27, 0.33), (0.0, -0.03, 1.13), CLAY, seed=4, cuts=3)
    k.lump((0.27, 0.23, 0.11), (0.0, -0.02, 0.89), DARK, sides=8)
    k.lump((0.15, 0.05, 0.24), (0.0, 0.21, 0.76), DARK, sides=6)  # tabard
    # the sac: the biggest thing on it
    k.joints["throat"] = Vector((0.0, 0.02, 1.4))
    k.part("throat")
    k.ball((0.46, 0.41, 0.33), (0.0, 0.16, 1.39), SKIN, sides=12)
    k.ball((0.33, 0.14, 0.24), (0.0, 0.46, 1.38), BONE, sides=9, bands=4)  # its pale front
    k.joints["jaw"] = Vector((0.0, -0.06, 1.7))
    k.part("jaw")
    lip = [(math.cos(math.radians(a)) * 0.4, 0.12 + math.sin(math.radians(a)) * 0.38, z)
           for a, z in ((0, 1.72), (48, 1.64), (90, 1.61), (132, 1.64), (180, 1.72))]
    k.tube(lip, 0.075, SKIN, sides=6)  # the lower lip, hanging
    k.lump((0.34, 0.3, 0.05), (0.0, 0.15, 1.64), DARK, sides=9)  # the floor of the mouth
    k.lump((0.16, 0.2, 0.05), (0.0, 0.27, 1.69), CLAY, sides=7)  # tongue
    for x, size in ((-0.24, 0.14), (0.22, 0.12), (0.08, 0.08), (-0.1, 0.08)):
        y = 0.49 - x * x * 1.3
        m.limb((x, y, 1.66), (x, y + 0.01, 1.66 + size), 0.055, 0.008, mat=BONE, segments=5)
    k.joints["neck"] = Vector((0.0, -0.08, 1.82))
    k.part("head")
    head = Vector((0.0, 0.0, 2.13))
    k.rock((0.43, 0.37, 0.19), head + Vector((0, 0.04, 0.0)), SKIN, seed=43, cuts=3)
    k.ball((0.33, 0.19, 0.3), (0.0, -0.14, 1.85), DARK, sides=9, bands=4)  # the back of the gullet
    k.lump((0.36, 0.3, 0.04), head + Vector((0, 0.1, -0.16)), CLAY, sides=9)  # the roof of the mouth
    for x, size in ((-0.2, 0.12), (0.03, 0.13), (0.22, 0.09)):
        y = 0.4 - x * x * 1.3
        m.limb((x, y, 1.99), (x, y + 0.01, 1.99 - size), 0.05, 0.008, mat=BONE, segments=5)
    for s in (-1.0, 1.0):  # eyes standing on top, screwed up with shouting
        k.lump((0.14, 0.13, 0.13), head + Vector((s * 0.2, 0.2, 0.13)), SKIN, sides=8)
        k.stud(head + Vector((s * 0.2, 0.34, 0.12)), 0.075, 0.062, 0.03, GLOW)
        k.stud(head + Vector((s * 0.19, 0.375, 0.11)), 0.02, 0.03, 0.012, DARK, sides=6)
        k.lump((0.15, 0.08, 0.05), head + Vector((s * 0.19, 0.31, 0.22)), CLAY, rot=(0, -s * 24, 0), sides=6)
    k.lump((0.24, 0.24, 0.11), head + Vector((0, -0.1, 0.16)), CLAY, sides=8)  # cap
    for s, z in ((-1.0, 0.33), (0.0, 0.39), (1.0, 0.33)):  # crest
        m.limb(head + Vector((s * 0.1, -0.12, 0.2)), head + Vector((s * 0.18, -0.22, z)), 0.07, 0.0, mat=BONE, segments=5)
    _arm(k, "l", -1.0, (-0.34, -0.05, 1.3), (-0.56, 0.08, 1.06), (-0.52, 0.34, 1.02), 0.085, 0.11)
    _arm(k, "r", 1.0, (0.34, -0.05, 1.3), (0.62, 0.1, 1.14), (0.66, 0.36, 1.36), 0.085, 0.12)
    k.joints["pole"] = Vector((0.66, 0.37, 1.36))
    k.part("pole")
    x = 0.66
    m.limb((x, 0.37, 0.1), (x, 0.37, 2.7), 0.05, 0.045, mat=CLAY, segments=6)
    k.lump((0.075, 0.075, 0.11), (x, 0.37, 0.12), BONE, sides=6)
    k.stub((x - 0.26, 0.37, 2.62), (x + 0.6, 0.37, 2.62), 0.05, 0.05, BONE, bulge=1.0)
    c = x + 0.18

    def cloth(u, v):  # hangs from the bar, bellying out, the bottom cut in two tails
        low = 1.83 + 0.2 * max(0.0, 1.0 - abs(u) * 2.2) - 0.07 * abs(u)
        return Vector((c + u * 0.38, 0.39 + 0.07 * math.sin(math.pi * v) * (1 - u * u * 0.6), low + (2.6 - low) * v))

    m.surface(cloth, 4, 2, 0.035, mat=DARK)
    for face in (-1.0, 1.0):
        k.eye_sign((c, 0.46 + face * 0.035, 2.27), 0.24, face)
    for s in (-1.0, 1.0):  # horns at the head of the pole, round its light
        k.horn([(x, 0.37, 2.66), (x + s * 0.13, 0.37, 2.73), (x + s * 0.12, 0.37, 2.89)], 0.05)
    k.lump((0.075, 0.075, 0.09), (x, 0.37, 2.76), GLOW, sides=6)
    k.close()


def stinger(m):
    """An eye of the army that has grown a sting: an eyeball under a clay hood, broad wings and a fat tail."""
    k = Kit(m, ao_distance=0.12)
    m.paint = mottle(6.0, 0.85, 0.6)
    centre = Vector((0.0, 0.03, 0.52))
    k.joints["core"] = Vector((0.0, 0.0, 0.5))
    k.part("body")
    k.rock((0.29, 0.28, 0.28), centre, BONE, seed=1, cuts=0, rough=0.01)
    k.stud(centre + Vector((0, 0.27, -0.01)), 0.175, 0.175, 0.05, GLOW, sides=12)
    k.stud(centre + Vector((0, 0.325, -0.01)), 0.05, 0.13, 0.025, DARK)
    k.rock((0.32, 0.27, 0.22), centre + Vector((0, -0.13, 0.1)), CLAY, seed=7, cuts=4)  # hood
    for s in (-1.0, 1.0):
        k.horn([centre + Vector((s * 0.19, -0.1, 0.22)), centre + Vector((s * 0.29, -0.17, 0.31)),
                centre + Vector((s * 0.29, -0.28, 0.33))], 0.095)
    k.joints["eye"] = centre.copy()
    k.part("lid")

    def lid(u, v):  # a heavy eyelid: a piece of a ball a little bigger than the eye, over its top
        lat = math.radians(38 + 44 * v)
        lon = u * math.radians(70) * (1.0 - 0.45 * v)
        r = 0.315
        return centre + Vector((math.sin(lon) * math.cos(lat) * r, math.cos(lon) * math.cos(lat) * r, math.sin(lat) * r))

    m.surface(lid, 5, 2, 0.035, mat=CLAY)
    k.joints["tail"] = Vector((0.0, -0.24, 0.42))
    k.part("tail")
    k.lump((0.15, 0.16, 0.14), (0.0, -0.29, 0.38), SKIN, sides=7)
    k.lump((0.125, 0.125, 0.12), (0.0, -0.36, 0.23), CLAY, sides=7)
    k.lump((0.095, 0.095, 0.09), (0.0, -0.29, 0.13), SKIN, sides=7)
    k.horn([(0.0, -0.25, 0.12), (0.0, -0.12, 0.09), (0.0, -0.02, 0.0)], 0.08)
    for side, s in (("l", -1.0), ("r", 1.0)):
        root = Vector((s * 0.24, -0.06, 0.6))
        k.joints["wing_" + side] = root
        k.part("wing_" + side)
        k.lump((0.08, 0.09, 0.07), root, SKIN, sides=6)

        def wing(u, v, s=s):  # a broad round leaf out to the side
            out = 0.04 + 0.66 * v
            half = 0.3 * math.sin(math.pi * (0.16 + 0.76 * v)) ** 0.6
            return root + Vector((s * out, u * half - 0.12 * v * v, 0.24 * v - 0.06 * v * v + u * half * 0.7))

        m.surface(wing, 2, 4, 0.03, mat=SKIN)
        k.tube([wing(1.0, 0.0), wing(1.0, 0.4), wing(0.9, 0.75), wing(0.25, 1.02)], 0.055, CLAY)  # the leading edge
    k.close()
