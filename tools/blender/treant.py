"""The Rotten Tree (the first planet's boss): a huge dead treant, hunched over arms that nearly reach the ground.
Dark ridged bark, a splintered stump of a head with a hollow face, bare branches, moss hanging in rags, shelves of
pale fungus, and a cold light of rot in every hole. No red: that is the colour of danger telegraphs.

Modelled in metres at its size in the game (the top is the 7.2 of its definition, three golems high, so the game does
not scale it). Limbs and the trunk are bark tubes that bend at the joints; what grows on them is rigid. Every vertex
stores two bones (BONES) and the share of the second for treant_anim.py.
Blender space: front +Y, up +Z, the creature's right is +X.
"""

import math

from mathutils import Vector, noise

HEIGHT = 7.2

# Materials: (linear RGB, emission). Used in the game as they are (not the recoloured "body" and "neon").
MATERIALS = {
    "bark": ((0.1, 0.082, 0.073), 0.0),
    "bark_dark": ((0.04, 0.034, 0.034), 0.0),
    "heartwood": ((0.23, 0.18, 0.135), 0.0),
    "hollow": ((0.006, 0.008, 0.01), 0.0),
    "tree_moss": ((0.085, 0.135, 0.075), 0.0),
    "moss_rag": ((0.13, 0.165, 0.105), 0.0),
    "fungus": ((0.34, 0.29, 0.25), 0.0),
    "rot_light": ((0.12, 0.85, 0.72), 1.7),
    "rot_spore": ((0.5, 0.85, 0.32), 1.1),
}

# Joints of the right side; the left one mirrors x. The animation poses these.
HIP = Vector((0.78, -0.12, 2.3))
KNEE = Vector((1.12, 0.3, 1.3))
ANKLE = Vector((1.18, 0.0, 0.36))
SHOULDER = Vector((1.5, 0.22, 4.85))
ELBOW = Vector((2.45, -0.12, 3.25))
WRIST = Vector((2.5, 0.62, 1.55))

PELVIS = Vector((0.0, -0.12, 2.3))
WAIST = Vector((0.0, -0.05, 3.0))
NECK = Vector((0.0, 0.5, 5.15))
JAW = Vector((0.0, 0.78, 5.3))
CROWN = Vector((0.0, 0.45, 6.1))

SIDES = {"r": 1.0, "l": -1.0}
BONES = ["pelvis", "chest", "head", "jaw", "crown"] + [
    "%s_%s" % (part, side) for side in SIDES for part in ("upper", "fore", "hand", "fingers", "thigh", "shin", "foot")]
BONE_LAYER, SECOND_LAYER, SHARE_LAYER = "bone", "bone_second", "bone_share"


def mirror(v, s):
    return Vector((v.x * s, v.y, v.z))


class Grower:
    """Adds parts to the Model and says which bones hold them."""

    def __init__(self, m):
        self.m = m
        self.bone = m.bm.verts.layers.int.new(BONE_LAYER)
        self.second = m.bm.verts.layers.int.new(SECOND_LAYER)
        self.share = m.bm.verts.layers.float.new(SHARE_LAYER)

    def give(self, name):
        """Every vertex added since the last call belongs to bone `name`."""
        index = BONES.index(name) + 1
        for v in self.m.bm.verts:
            if v[self.bone] == 0:
                v[self.bone] = v[self.second] = index

    def tube(self, points, radii, held, mat="bark", segments=9, ridge=0.1, seed=0, twist=0.25, scale=None):
        """A bark tube through `points`. radii: one per point; held: per point a bone or (bone, bone, share of the
        second). ridge: how deep the grooves are, a share of the radius. scale: (across, along y) of the rings."""
        bm = self.m.bm
        points = [Vector(p) for p in points]
        side = Vector((1, 0, 0))
        rings = []
        for i, p in enumerate(points):
            way = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
            side = (side - way * side.dot(way)).normalized()
            up = way.cross(side)
            ring = []
            for k in range(segments):
                a = math.tau * k / segments + twist * i
                groove = 1.0 + ridge * (1.0 if k % 2 else -1.0) \
                    + ridge * 1.3 * noise.noise(Vector((k * 1.7 + seed * 5.3, i * 0.8, seed * 2.1)))
                r = radii[i] * groove
                sx, sy = scale if scale else (1.0, 1.0)
                v = bm.verts.new(p + side * (math.cos(a) * r * sx) + up * (math.sin(a) * r * sy))
                self._hold(v, held[i])
                ring.append(v)
            rings.append(ring)
        faces = []
        for a, b in zip(rings, rings[1:]):
            for k in range(segments):
                n = (k + 1) % segments
                faces.append(bm.faces.new((a[k], a[n], b[n], b[k])))
        for ring, end, h in ((rings[0], 0, held[0]), (rings[-1], -1, held[-1])):
            tip = bm.verts.new(points[end])
            self._hold(tip, h)
            for k in range(segments):
                faces.append(bm.faces.new((ring[k], ring[(k + 1) % segments], tip)))
        index = self.m._index(mat, mat)
        for f in faces:
            f.material_index = index
        return rings

    def _hold(self, v, held):
        a, b, share = held if isinstance(held, tuple) else (held, held, 0.0)
        v[self.bone], v[self.second], v[self.share] = BONES.index(a) + 1, BONES.index(b) + 1, share

    def twig(self, points, radius, bone, mat="bark_dark", segments=5):
        """A bare branch or a root, thinning to a point."""
        n = len(points)
        radii = [radius * (1.0 - 0.93 * i / (n - 1)) for i in range(n)]
        self.tube(points, radii, [bone] * n, mat, segments, 0.12, seed=len(self.m.bm.verts) % 17, twist=0.2)

    def strand(self, around, turns, radius, bones, thick=0.13, mat="bark_dark", start=0.0, off=0.95):
        """A root wound round a limb: around is [(centre, radius)...], one bone (or pair) each in `bones`."""
        points, held, n = [], [], len(around)
        for i, (centre, wide) in enumerate(around):
            a = start + math.tau * turns * i / (n - 1)
            points.append(Vector(centre) + Vector((math.sin(a) * wide * radius[0], math.cos(a) * wide * radius[1], 0)) * off)
            held.append(bones[i])
        radii = [thick * (0.55 + 0.45 * math.sin(math.pi * (i + 0.6) / (n + 0.2))) for i in range(n)]
        self.tube(points, radii, held, mat, 5, 0.12, seed=int(start * 7) + 3, twist=0.3)

    def rag(self, at, length, width, bone, lean=0.0):
        """Moss hanging down in a rag."""
        a = Vector(at)
        self.m.limb(a + Vector((0, 0, 0.06)), a + Vector((lean, 0, -length * 0.55)), width, width * 0.62, mat="moss_rag",
                    segments=4)
        self.m.limb(a + Vector((lean, 0, -length * 0.5)), a + Vector((lean * 1.6, 0, -length)), width * 0.62, 0.0,
                    mat="moss_rag", segments=4)
        self.give(bone)

    def shelf(self, at, out, size, bone, glow="rot_light"):
        """A shelf fungus growing out of the bark towards `out`, its underside alight."""
        at, out = Vector(at), Vector(out).normalized()
        turn = math.degrees(math.atan2(-out.x, out.y))
        tilt = (10, 0, turn)
        self.m.cone(size, size * 0.72, size * 0.24, at + out * size * 0.35, rot=tilt, mat="fungus", segments=8)
        self.m.cone(size * 0.5, size * 0.86, size * 0.12, at + out * size * 0.35 - Vector((0, 0, size * 0.17)), rot=tilt,
                    mat=glow, segments=8)
        self.give(bone)


def _paint(co):
    """Bark: darker and wetter towards the ground, in streaks."""
    streak = 0.8 + 0.34 * noise.noise(Vector((co.x * 2.6, co.y * 2.6, co.z * 0.7)))
    low = 0.62 + 0.38 * max(0.0, min(1.0, (co.z - 0.2) / 3.6))
    v = streak * low
    return (v, v * 0.99, v * 0.98)


def build(m):
    """Adds the tree's parts to the Model `m` (build_models.py)."""
    m.sharp_angle = 36.0  # soft facets: fewer vertex ids, so a smaller animation texture
    m.ao = 0.6
    m.ao_distance = 0.45
    m.paint = _paint
    g = Grower(m)
    _trunk(m, g)
    _head(m, g)
    _crown(m, g)
    for side, s in SIDES.items():
        _arm(m, g, side, s)
        _leg(m, g, side, s)


def _trunk(m, g):
    p, c = "pelvis", "chest"
    g.tube([(0, -0.15, 1.75), (0, -0.13, 2.15), (0, -0.1, 2.6), (0.03, -0.06, 3.05), (0.02, 0.0, 3.6), (0, 0.08, 4.2),
            (0, 0.16, 4.75), (0, 0.22, 5.2), (0, 0.26, 5.5)],
           [0.62, 1.04, 1.0, 0.98, 1.1, 1.27, 1.34, 1.06, 0.55],
           [p, p, (p, c, 0.25), (p, c, 0.6), c, c, c, c, c], segments=18, ridge=0.1, seed=3, twist=0.12, scale=(1.14, 0.9))
    # roots that climbed the trunk and died on it
    spine = [((0, -0.14, 1.95), 0.95), ((0, -0.12, 2.35), 1.02), ((0, -0.08, 2.8), 1.0), ((0, -0.04, 3.3), 1.05),
             ((0, 0.04, 3.85), 1.18), ((0, 0.12, 4.4), 1.3), ((0, 0.18, 4.9), 1.27)]
    held = [p, p, (p, c, 0.4), (p, c, 0.8), c, c, c]
    for start, turns, thick in ((0.7, 0.34, 0.17), (2.2, -0.3, 0.15), (3.5, 0.3, 0.19), (5.0, 0.26, 0.15), (5.9, -0.42, 0.13),
                                (1.5, 0.2, 0.12), (4.3, -0.22, 0.13)):
        g.strand(spine, turns, (1.14, 0.9), held, thick, start=start, mat="bark" if thick > 0.15 else "bark_dark")
    # torn plates of bark standing off the trunk
    for a, z, h, w in ((0.5, 3.3, 1.1, 0.3), (-0.62, 4.0, 1.3, 0.34), (2.4, 3.9, 1.5, 0.4), (-2.3, 3.5, 1.4, 0.36),
                       (3.1, 4.6, 1.2, 0.42), (1.35, 4.2, 1.1, 0.34), (-1.4, 3.2, 0.9, 0.3)):
        out = Vector((math.sin(a), math.cos(a), 0))
        r = 0.84 + 0.28 * max(0.0, min(1.0, (z - 3.0) / 1.2))
        at = Vector((out.x * r * 1.14, out.y * r * 0.92 + 0.02 * z, z))
        m.box((w, 0.13, h), at, rot=(-7 if out.y > 0 else 7, 5, math.degrees(-a)), mat="bark_dark")
    g.give(c)
    # the rotten hole in its chest: lips of old wood round a dark hollow with the light of rot in it
    hole = Vector((-0.28, 1.16, 3.95))
    m.blob((0.5, 0.24, 0.68), hole, rot=(4, 0, 10), mat="heartwood", detail=2)
    m.blob((0.37, 0.2, 0.54), hole + Vector((0, 0.09, 0)), rot=(4, 0, 10), mat="hollow", detail=2)
    for dx, dz, size in ((-0.1, -0.24, 0.12), (0.1, -0.12, 0.09), (0.0, 0.1, 0.13), (-0.12, 0.26, 0.07), (0.12, 0.28, 0.06)):
        m.blob((size, size * 0.8, size), hole + Vector((dx, 0.24, dz)), mat="rot_light" if size > 0.08 else "rot_spore")
    # moss on the shoulders and the hump
    for x, y, z, r in ((0.95, 0.02, 5.2, 0.5), (-1.0, 0.05, 5.18, 0.56), (0.1, -0.6, 5.28, 0.62), (-0.5, -0.75, 4.95, 0.44)):
        m.rock((r, r * 0.82, r * 0.34), (x, y, z), rot=(0, x * 14, 0), mat="tree_moss", seed=int(z * 10 + x * 7), cuts=3, detail=1)
    g.give(c)
    g.shelf((-0.98, 0.78, 3.42), (-0.7, 0.8, 0), 0.34, c)
    g.shelf((-0.86, 0.72, 3.02), (-0.7, 0.9, 0), 0.24, c)
    g.shelf((1.12, 0.66, 4.2), (0.8, 0.7, 0), 0.3, c, "rot_spore")
    g.shelf((0.9, -0.85, 4.4), (0.5, -0.8, 0), 0.42, c)
    g.shelf((0.7, -0.9, 3.85), (0.4, -0.9, 0), 0.3, c)
    g.shelf((-0.7, -0.98, 3.6), (-0.5, -0.9, 0), 0.36, c, "rot_spore")
    for x, y, z, l in ((0.75, 1.02, 4.55, 0.9), (-0.95, 0.85, 4.7, 0.7), (-1.0, -0.7, 4.6, 1.1), (0.45, -1.1, 4.7, 1.0)):
        g.rag((x, y, z), l, 0.13, c)
    # broken boughs on the back
    g.twig([(0.55, -0.55, 4.9), (0.95, -1.05, 5.5), (1.05, -1.25, 6.05), (1.4, -1.35, 6.5)], 0.24, c, "bark")
    g.twig([(0.98, -1.1, 5.6), (0.7, -1.5, 6.0), (0.75, -1.6, 6.3)], 0.12, c)
    g.twig([(-0.6, -0.6, 4.85), (-1.15, -1.0, 5.4), (-1.3, -1.2, 5.75)], 0.27, c, "bark")
    m.limb((-1.24, -1.1, 5.6), (-1.36, -1.24, 5.86), 0.12, 0.1, mat="heartwood", segments=6)
    g.give(c)


def _head(m, g):
    h = "head"
    g.tube([(0, 0.2, 4.75), (0, 0.42, 5.05), (0, 0.54, 5.45), (0, 0.52, 5.85), (0, 0.46, 6.15), (0, 0.42, 6.32)],
           [0.66, 0.74, 0.78, 0.72, 0.6, 0.46], [("chest", h, 0.35), h, h, h, h, h], segments=14, ridge=0.1, seed=8,
           twist=0.12, scale=(1.05, 0.95))
    # the snapped top: splinters of pale wood
    for k in range(9):
        a = math.tau * k / 9 + 0.2
        r = 0.44 + 0.08 * math.sin(k * 2.7)
        base = Vector((math.sin(a) * r, 0.44 + math.cos(a) * r, 6.12))
        high = 0.32 + 0.3 * abs(math.sin(k * 1.9))
        m.limb(base, base + Vector((math.sin(a) * 0.09, math.cos(a) * 0.09, high)), 0.13, 0.0,
               mat="heartwood" if k % 3 else "bark", segments=4)
    # the face: a heavy brow over two holes, a knot for a nose, a mouth torn wide
    for s in SIDES.values():
        m.rock((0.36, 0.2, 0.14), (s * 0.32, 1.17, 5.86), rot=(-12, s * 24, s * -10), mat="bark_dark", seed=int(4 + s), cuts=4,
               detail=1)
        m.blob((0.17, 0.12, 0.2), (s * 0.31, 1.17, 5.66), rot=(0, s * 14, 0), mat="hollow", detail=2)
        m.blob((0.075, 0.07, 0.075), (s * 0.3, 1.25, 5.62), mat="rot_light", detail=1)
        m.limb((s * 0.5, 1.02, 5.55), (s * 0.44, 1.12, 5.12), 0.13, 0.08, mat="bark", segments=5)  # cheeks
    m.limb((0.02, 1.2, 5.78), (0.0, 1.38, 5.46), 0.09, 0.14, mat="bark_dark", segments=5)
    m.blob((0.3, 0.2, 0.36), (0, 1.08, 5.16), mat="hollow", detail=2)
    m.blob((0.2, 0.08, 0.1), (0, 1.17, 5.17), mat="rot_light", detail=1)
    for x, l in ((-0.22, 0.16), (-0.05, 0.24), (0.17, 0.14)):  # teeth: splinters
        m.limb((x, 1.17, 5.44), (x * 0.95, 1.24, 5.42 - l), 0.055, 0.0, mat="heartwood", segments=4)
    g.give(h)
    g.shelf((0.72, 0.62, 5.62), (1, 0.2, 0), 0.26, h, "rot_spore")
    g.shelf((0.7, 0.55, 5.32), (1, 0.1, 0), 0.18, h, "rot_light")
    # the jaw, bearded with roots and moss
    m.rock((0.46, 0.34, 0.17), (0, 0.98, 4.93), rot=(-8, 0, 0), mat="bark", seed=12, cuts=4, detail=1)
    for x, l in ((-0.17, 0.14), (0.1, 0.18)):
        m.limb((x, 1.2, 4.98), (x, 1.24, 5.0 + l), 0.055, 0.0, mat="heartwood", segments=4)
    g.give("jaw")
    for x, y, l in ((-0.3, 1.02, 0.7), (0.0, 1.18, 1.0), (0.28, 1.05, 0.8)):
        g.rag((x, y, 4.88), l, 0.12, "jaw", x * 0.12)
    g.twig([(-0.14, 1.12, 4.88), (-0.2, 1.2, 4.5), (-0.1, 1.16, 4.15)], 0.07, "jaw")
    g.twig([(0.15, 1.12, 4.88), (0.24, 1.18, 4.55), (0.16, 1.2, 4.28)], 0.07, "jaw")


def _crown(m, g):
    c = "crown"
    g.twig([(0.3, 0.38, 6.0), (0.78, 0.32, 6.42), (1.0, 0.5, 6.82), (1.45, 0.45, HEIGHT)], 0.2, c, "bark")
    g.twig([(0.8, 0.34, 6.45), (1.35, 0.1, 6.55), (1.75, 0.2, 6.85), (2.1, 0.12, 6.9)], 0.11, c)
    g.twig([(1.0, 0.5, 6.8), (0.85, 0.75, 7.0), (0.95, 0.85, 7.17)], 0.07, c)
    g.twig([(-0.3, 0.36, 6.0), (-0.72, 0.2, 6.5), (-1.25, 0.3, 6.75), (-1.55, 0.2, 7.12)], 0.22, c, "bark")
    g.twig([(-0.74, 0.2, 6.5), (-0.7, 0.0, 6.9), (-0.88, -0.08, 7.15)], 0.11, c)
    g.twig([(-1.25, 0.3, 6.75), (-1.75, 0.5, 6.7), (-2.05, 0.45, 6.92)], 0.09, c)
    g.twig([(0.0, 0.1, 5.95), (0.05, -0.4, 6.45), (-0.12, -0.75, 6.6), (-0.05, -1.0, 6.95)], 0.17, c, "bark")
    g.twig([(0.2, 0.3, 6.1), (0.25, 0.2, 6.6), (0.1, 0.35, 6.9), (0.2, 0.3, 7.15)], 0.14, c, "bark")
    g.twig([(1.4, 0.1, 6.56), (1.7, -0.25, 6.6), (2.0, -0.35, 6.85)], 0.07, c)
    g.twig([(-1.0, 0.25, 6.63), (-1.2, -0.15, 6.75), (-1.55, -0.3, 7.05)], 0.08, c)
    g.twig([(0.05, -0.42, 6.46), (0.5, -0.75, 6.6), (0.62, -0.95, 6.95)], 0.09, c)
    g.twig([(-1.7, 0.48, 6.7), (-1.95, 0.7, 6.55), (-2.3, 0.75, 6.65)], 0.06, c)
    for at, l in (((1.5, 0.12, 6.6), 0.75), ((-1.5, 0.4, 6.7), 0.85), ((0.8, 0.33, 6.4), 0.5), ((-0.1, -0.7, 6.55), 0.7)):
        g.rag(at, l, 0.09, c)


def _arm(m, g, side, s):
    """The right arm is lean and hooked, the left one a swollen club overgrown with fungus."""
    sh, el, wr = (mirror(v, s) for v in (SHOULDER, ELBOW, WRIST))
    u, f, h = "upper_" + side, "fore_" + side, "hand_" + side
    big = 1.0 if s > 0 else 1.2
    root = sh.lerp(mirror(Vector((0.7, 0.1, 4.8)), s), 0.8)
    g.tube([root, sh, sh.lerp(el, 0.35), sh.lerp(el, 0.72), el, el.lerp(wr, 0.3), el.lerp(wr, 0.7), wr,
            wr + (wr - el).normalized() * 0.28],
           [r * big for r in (0.6, 0.64, 0.46, 0.38, 0.42, 0.4, 0.46, 0.4, 0.3)],
           [("chest", u, 0.4), u, u, (u, f, 0.12), (u, f, 0.5), (u, f, 0.9), f, (f, h, 0.5), h],
           segments=10, ridge=0.11, seed=20 + int(s), twist=0.3 * s)
    way = (el - sh).normalized()
    m.rock((0.62 * big, 0.56, 0.44), sh + Vector((s * 0.1, 0, 0.28)), rot=(0, s * 22, 0), mat="tree_moss", seed=31, cuts=4, detail=1)
    g.give(u)
    out = Vector((s, -0.2, 0.1))
    bough = [sh + Vector(v) for v in ((s * 0.3, -0.2, 0.3), (s * 0.62, -0.32, 0.82), (s * 1.05, -0.3, 1.12), (s * 1.2, -0.45, 1.6))]
    g.twig(bough, 0.2, u, "bark")
    g.twig([bough[1], bough[1] + Vector((-s * 0.12, -0.25, 0.45)), bough[1] + Vector((s * 0.06, -0.3, 0.95))], 0.11, u)
    g.twig([bough[2], bough[2] + Vector((s * 0.45, 0.12, 0.08)), bough[2] + Vector((s * 0.7, 0.05, 0.36))], 0.08, u)
    g.rag(bough[2], 0.7, 0.09, u)
    arm = [(root.lerp(sh, 0.6), 0.62 * big), (sh.lerp(el, 0.2), 0.54 * big), (sh.lerp(el, 0.6), 0.42 * big), (el, 0.44 * big),
           (el.lerp(wr, 0.35), 0.42 * big), (el.lerp(wr, 0.8), 0.46 * big), (wr, 0.4 * big)]
    for start, turns in ((0.3, 0.8 * s), (3.4, -0.7 * s)):
        g.strand(arm, turns, (1.0, 1.0), [u, u, u, (u, f, 0.5), (u, f, 0.95), f, (f, h, 0.5)], 0.1, start=start)
    g.twig([el + out * 0.2, el + Vector((s * 0.55, -0.45, 0.25)), el + Vector((s * 0.7, -0.6, 0.65))], 0.15, u)
    g.rag(sh + way * 0.5 + Vector((0, 0.36, 0)), 0.9, 0.13, u)
    g.rag(sh + way * 1.1 + Vector((s * 0.1, -0.3, 0)), 1.0, 0.12, u)
    if s < 0:
        for k, size in ((0.2, 0.36), (0.45, 0.44), (0.72, 0.3)):
            g.shelf(el.lerp(wr, k) + Vector((-0.4, 0.1, 0)), (-1, 0.25, 0), size, f, "rot_light" if size > 0.32 else "rot_spore")
        m.rock((0.5, 0.42, 0.52), el.lerp(wr, 0.6) + Vector((0.08, -0.2, 0)), mat="bark", seed=44, cuts=4, detail=1)
        g.give(f)
    else:
        g.twig([el.lerp(wr, 0.3) + Vector((0.3, 0, 0)), el.lerp(wr, 0.35) + Vector((0.75, 0.05, 0.2)),
                el.lerp(wr, 0.3) + Vector((0.95, 0.15, 0.55))], 0.13, f)
        g.rag(el.lerp(wr, 0.5) + Vector((0.1, -0.34, 0)), 0.8, 0.12, f)
        g.shelf(el.lerp(wr, 0.7) + Vector((0.32, 0.16, 0)), (1, 0.4, 0), 0.24, f)
    # the hand: a knot of wood with four root fingers and a thumb
    m.rock((0.44 * big, 0.42 * big, 0.4 * big), wr + Vector((0, 0.08, -0.26)), mat="bark", seed=50 + int(s), cuts=4, detail=1)
    g.give(h)
    for i, x in enumerate((-0.34, -0.12, 0.12, 0.34)):
        base = wr + Vector((x * big, 0.24, -0.42))
        long = 0.95 + 0.12 * math.sin(i * 2.0 + s)
        mid = base + Vector((x * 0.55, 0.26, -0.42 * long))
        tip = base + Vector((x * 0.7, 0.1, -0.95 * long))
        g.tube([base, base.lerp(mid, 0.5) + Vector((0, 0.05, 0)), mid, mid.lerp(tip, 0.55), tip],
               [0.15 * big, 0.14 * big, 0.13 * big, 0.09, 0.02], [h, h, (h, "fingers_" + side, 0.6), "fingers_" + side, "fingers_" + side],
               "bark_dark", segments=6, ridge=0.1, seed=60 + i)
    base = wr + Vector((-s * 0.36, 0.1, -0.2))
    g.tube([base, base + Vector((-s * 0.22, 0.24, -0.28)), base + Vector((-s * 0.16, 0.4, -0.66))], [0.15 * big, 0.12, 0.02],
           [h, h, "fingers_" + side], "bark_dark", segments=6, ridge=0.1, seed=70)


def _leg(m, g, side, s):
    hip, knee, ankle = (mirror(v, s) for v in (HIP, KNEE, ANKLE))
    t, n, f = "thigh_" + side, "shin_" + side, "foot_" + side
    g.tube([hip + Vector((-s * 0.18, 0, 0.35)), hip, hip.lerp(knee, 0.5), knee, knee.lerp(ankle, 0.5), ankle,
            ankle + Vector((0, 0.02, -0.3))],
           [0.5, 0.64, 0.56, 0.52, 0.48, 0.56, 0.74],
           [("pelvis", t, 0.4), t, t, (t, n, 0.5), n, (n, f, 0.55), f], segments=10, ridge=0.11, seed=80 + int(s), twist=0.2 * s)
    leg = [(hip + Vector((0, 0, 0.1)), 0.64), (hip.lerp(knee, 0.5), 0.57), (knee, 0.53), (knee.lerp(ankle, 0.5), 0.5),
           (ankle, 0.58), (ankle + Vector((0, 0, -0.25)), 0.85)]
    for start, turns in ((0.5, 0.35 * s), (3.4, -0.3 * s)):
        g.strand(leg, turns, (1.0, 1.0), [t, t, (t, n, 0.5), n, (n, f, 0.55), f], 0.14, start=start, mat="bark")
    m.rock((0.36, 0.26, 0.4), knee + Vector((s * 0.05, 0.36, 0.05)), mat="bark_dark", seed=83, cuts=4, detail=1)
    m.rock((0.42, 0.4, 0.2), knee + Vector((s * 0.12, 0.0, 0.42)), rot=(0, s * 30, 0), mat="tree_moss", seed=85, cuts=3, detail=1)
    g.give(n)
    if s > 0:
        g.shelf(knee.lerp(ankle, 0.35) + Vector((0.42, 0.1, 0)), (1, 0.3, 0), 0.3, n)
        g.shelf(knee.lerp(ankle, 0.75) + Vector((0.42, 0.05, 0)), (1, 0.2, 0), 0.22, n, "rot_spore")
    g.rag(hip + Vector((s * 0.35, 0.5, -0.1)), 0.9, 0.13, t)
    # roots for toes, all round, longest in front
    for k in range(6):
        a = math.tau * k / 6 + 0.3 * s
        ahead = 0.5 + 0.5 * math.cos(a)
        out = Vector((math.sin(a), math.cos(a), 0))
        long = 0.62 + 0.6 * ahead
        base = ankle + out * 0.4 + Vector((0, 0, -0.1))
        tip = base + out * long
        g.tube([base, base + out * long * 0.45 + Vector((0, 0, -0.08)), (tip.x, tip.y, 0.03)],
               [0.25, 0.17, 0.03], [f, f, f], "bark" if k % 2 else "bark_dark", segments=6, ridge=0.1, seed=90 + k)
