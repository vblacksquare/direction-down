"""The creatures of the Great Roots (mods/core/roots_fauna.gd): the shaggy thicket and the long-eared rootling, built by
build_models.py.

The forest's own, in the same shapes as the first planet's fauna: chipped round masses, a face with a mood, a few calm
natural colours and one light, the eyes. The shaggy is a walking thicket: a great ragged crown of leaves that is its
head, pale round eyes deep in it, a body like weathered wood with a belly, arms that reach the ground with branches
grown through the wrists, and broad feet. The rootling is a thin sharp-jointed thing under a tall hood and cape of bark and
dead leaf, perched on the toes of one foot with a hand over its head, its ears swept back.

Every part is tagged with the bone that moves it (army.Kit), and army.RIGS keeps each model's joints for
roots_fauna_anim.py, which bakes their animations.
"""

import math

from mathutils import Matrix, Vector, noise

from army import Kit, mottle

SKIN = "roots_skin"
LEAF = "roots_leaf"
LEAF_LIGHT = "roots_leaf_light"
LEAF_MID = "roots_leaf_mid"
WOOD = "roots_wood"
DARK = "roots_dark"
EYE = "roots_eye"
HIDE = "roots_hide"
HOOD = "roots_hood"
DEAD = "roots_dead_leaf"
BARK = "roots_bark"
FIBRE = "roots_fibre"
IMP_EYE = "roots_imp_eye"
HOLLOW = "roots_hollow"

# Linear RGB and emission, added to build_models.MATERIALS.
MATERIALS = {
    SKIN: ((0.3, 0.29, 0.215), 0.0),
    LEAF: ((0.04, 0.085, 0.033), 0.0),
    LEAF_LIGHT: ((0.34, 0.46, 0.09), 0.0),
    LEAF_MID: ((0.12, 0.21, 0.052), 0.0),
    WOOD: ((0.17, 0.095, 0.045), 0.0),
    DARK: ((0.02, 0.028, 0.022), 0.0),
    EYE: ((1.0, 0.8, 0.3), 1.0),
    HIDE: ((0.5, 0.34, 0.27), 0.0),
    HOOD: ((0.62, 0.38, 0.14), 0.0),
    DEAD: ((0.3, 0.125, 0.035), 0.0),
    BARK: ((0.12, 0.08, 0.05), 0.0),
    FIBRE: ((0.55, 0.36, 0.17), 0.0),
    IMP_EYE: ((0.6, 1.0, 0.16), 1.15),
    HOLLOW: ((0.002, 0.003, 0.002), 0.0),
}

UP = Vector((0.0, 0.0, 1.0))


def _leaf(m, base, tip, width, thick, mat, facing):
    """One leaf as a solid of six corners: a ridge on the side that faces `facing`, a shallow belly behind, a blunt
    widening two fifths of the way out and a point."""
    a, b = Vector(base), Vector(tip)
    d = b - a
    side = d.cross(Vector(facing))
    if side.length < 1e-4:
        side = d.cross(Vector((1.0, 0.0, 0.0)))
    side.normalize()
    normal = side.cross(d).normalized()
    if normal.dot(Vector(facing)) < 0.0:
        normal, side = -normal, -side
    mid = a + d * 0.4
    pts = [a, mid + side * width / 2, mid + normal * thick, mid - side * width / 2, mid - normal * thick * 0.45, b]
    v = [m.bm.verts.new(p) for p in pts]
    base_v, left, ridge, right, belly, tip_v = v
    for f in ((base_v, left, ridge), (ridge, left, tip_v), (base_v, ridge, right), (ridge, tip_v, right),
              (base_v, belly, left), (left, belly, tip_v), (base_v, right, belly), (belly, right, tip_v)):
        m.bm.faces.new(f)
    m._tag(v, mat)


def _tuft(m, centre, out, down, length, width, mat, n=3, spread=34.0, thick=0.055):
    """A ragged bunch of `n` leaves from `centre`: pointing along `out` and sagging by `down` (metres), fanned over
    `spread` degrees."""
    c, o = Vector(centre), Vector(out).normalized()
    side = o.cross(UP)
    if side.length < 1e-4:
        side = Vector((1.0, 0.0, 0.0))
    side.normalize()
    for i in range(n):
        k = (i - (n - 1) / 2) / max(1, n - 1) * 2 if n > 1 else 0.0
        a = math.radians(spread) * k
        way = o * math.cos(a) + side * math.sin(a)
        reach = length * (1.0 if i == (n - 1) // 2 else 0.78)
        tip = c + way * reach - Vector((0, 0, down * (1.0 if i == (n - 1) // 2 else 0.6)))
        _leaf(m, c - way * length * 0.12, tip, width, thick, mat, o * 0.6 + UP)


def _ring(k, centre, axis, r, thick, mat, sides=8, part=1.0, turn=0.0):
    """A band round a limb: a short tube bent into a circle about `axis`."""
    c, a = Vector(centre), Vector(axis).normalized()
    u = a.cross(Vector((0.0, 1.0, 0.0)) if abs(a.y) < 0.9 else Vector((1.0, 0.0, 0.0))).normalized()
    v = a.cross(u)
    n = int(sides * part)
    pts = [c + (u * math.cos(turn + math.tau * i / sides) + v * math.sin(turn + math.tau * i / sides)) * r
           for i in range(n + 1)]
    k.tube(pts, thick, mat, sides=4)


def _coil(k, p0, p1, r, turns, thick, mat, start=0.0, sides=4):
    """A vine wound `turns` times round the limb from p0 to p1, `r` from its axis."""
    a, b = Vector(p0), Vector(p1)
    d = (b - a).normalized()
    u = d.cross(Vector((0.0, 1.0, 0.0))).normalized()
    v = d.cross(u)
    steps = max(6, int(turns * 8))
    pts = []
    for i in range(steps + 1):
        t = i / steps
        w = start + math.tau * turns * t
        pts.append(a.lerp(b, t) + (u * math.cos(w) + v * math.sin(w)) * r)
    k.tube(pts, thick, mat, sides=sides)


def _bark_paint(base):
    """Weathered wood: mottled like the fauna, with darker grain running up it."""

    def paint(co):
        r, g, b = base(co)
        grain = noise.noise(Vector((co[0] * 11.0, co[1] * 11.0, co[2] * 1.6)))
        k = 1.0 - 0.16 * max(0.0, grain * 2.0 - 0.3)
        return (r * k, g * k, b * k)

    return paint


def shaggy(m):
    """The walking thicket: a head that is all leaves with two round eyes in it, a belly of weathered wood, arms to the
    ground wound with branches, broad toes. A dead bough rises from its back."""
    k = Kit(m, ao=0.55, ao_distance=0.26)
    m.paint = _bark_paint(mottle(2.4, 0.66, 1.5))

    # ---------------------------------------------------- legs and feet
    for side, s in (("l", -1.0), ("r", 1.0)):
        hip = Vector((s * 0.24, -0.04, 0.98))
        knee = Vector((s * 0.43, 0.2, 0.6))
        ankle = Vector((s * 0.41, -0.02, 0.18))
        k.joints["hip_" + side] = hip
        k.joints["knee_" + side] = knee
        k.part("thigh_" + side)
        k.stub(hip, knee, 0.19, 0.145, SKIN, sides=7)
        k.part("shin_" + side)
        k.lump((0.15, 0.15, 0.14), knee + Vector((0, 0.03, 0)), SKIN, sides=7)
        k.stub(knee, ankle, 0.135, 0.165, SKIN, sides=7)
        k.lump((0.22, 0.26, 0.13), (s * 0.43, 0.08, 0.135), SKIN, sides=7)
        for x, y, size in ((-0.15, 0.34, 0.95), (0.02, 0.39, 1.15), (0.17, 0.32, 0.9)):
            k.lump((0.088 * size, 0.135 * size, 0.082 * size), (s * 0.43 + s * x, y, 0.078 * size), SKIN, sides=5)
            k.horn([(s * 0.43 + s * x, y + 0.11 * size, 0.06), (s * 0.43 + s * x * 1.1, y + 0.2 * size, 0.012)],
                   0.05 * size, mat=BARK, sides=3)

    # ---------------------------------------------------- the trunk
    k.joints["hips"] = Vector((0.0, -0.02, 1.0))
    k.part("hips")
    k.rock((0.3, 0.25, 0.2), (0.0, -0.04, 0.98), SKIN, seed=2, cuts=3, rough=0.03)
    k.part("torso")
    k.ball((0.44, 0.39, 0.34), (0.0, 0.08, 1.24), SKIN, sides=10, bands=5)  # the belly
    k.rock((0.6, 0.4, 0.36), (0.0, -0.05, 1.62), SKIN, seed=6, cuts=3, rough=0.03)  # the chest and shoulders
    for s in (-1.0, 1.0):
        k.rock((0.25, 0.25, 0.23), (s * 0.55, -0.03, 1.74), SKIN, seed=12 + int(s), cuts=2, rough=0.03)
        _leaf(m, (s * 0.4, -0.02, 1.93), (s * 0.98, -0.06, 1.8), 0.34, 0.08, LEAF, (0, 0, 1))  # leaves on its shoulders
    _coil(k, (0.0, 0.0, 1.0), (0.0, 0.0, 1.09), 0.37, 1.0, 0.055, WOOD)  # the vine it is girt with

    # what hangs from the girdle: strips of bark
    k.joints["cloth"] = Vector((0.0, 0.28, 1.05))
    k.part("cloth")
    for x, low, w, y in ((-0.12, 0.62, 0.24, 0.43), (0.11, 0.42, 0.27, 0.45)):
        def strip(u, v, x=x, low=low, w=w, y=y):
            z = 1.06 - (1.06 - low) * v
            narrow = w * (1.0 - 0.45 * v * v)
            return Vector((x + u * narrow / 2 + 0.02 * math.sin(v * 7 + x * 9), y + 0.04 * v - 0.05 * u * u, z))

        m.surface(strip, 2, 2, 0.055, mat=WOOD)
    k.joints["cloth_back"] = Vector((0.0, -0.3, 1.05))
    k.part("cloth_back")
    for x, low, w in ((0.0, 0.6, 0.44),):
        def back(u, v, x=x, low=low, w=w):
            return Vector((x + u * w * (1.0 - 0.4 * v * v) / 2, -0.31 - 0.05 * v + 0.04 * u * u,
                           1.06 - (1.06 - low) * v))

        m.surface(back, 2, 2, 0.055, mat=WOOD)

    # ---------------------------------------------------- the dead bough on its back
    k.joints["bough"] = Vector((0.12, -0.32, 1.6))
    k.part("bough")
    bough = [Vector((0.1, -0.3, 1.55)), Vector((0.42, -0.45, 2.1)), Vector((0.6, -0.47, 2.52)),
             Vector((0.93, -0.45, 2.78))]
    for a, b, r0, r1 in zip(bough, bough[1:], (0.12, 0.1, 0.08), (0.1, 0.08, 0.05)):
        k.stub(a, b, r0, r1, WOOD, sides=5, bulge=1.05)
    k.horn([bough[2], (0.5, -0.5, 2.88)], 0.085, mat=WOOD, sides=3)
    k.horn([bough[1], (0.78, -0.56, 2.16)], 0.085, mat=WOOD, sides=3)
    _tuft(m, (0.5, -0.5, 2.88), (-0.2, 0.1, 0.8), -0.02, 0.3, 0.22, LEAF_LIGHT, n=2, spread=60)
    _tuft(m, (0.78, -0.56, 2.16), (0.9, -0.2, 0.2), 0.05, 0.28, 0.2, LEAF_LIGHT, n=2, spread=50)

    # ---------------------------------------------------- the head: a thicket with a face in it
    k.joints["neck"] = Vector((0.0, 0.02, 1.82))
    head = Vector((0.0, 0.12, 2.06))
    k.joints["head"] = head
    k.part("head")
    k.rock((0.5, 0.45, 0.27), head + Vector((0, -0.07, 0.17)), LEAF_MID, seed=21, cuts=3, rough=0.04)
    k.rock((0.55, 0.48, 0.09), head + Vector((0, -0.05, 0.11)), DARK, seed=8, cuts=2, rough=0.02)  # under its hat
    # the face: a hollow of dark under the brim, the eyes standing out of it
    k.rock((0.42, 0.14, 0.24), head + Vector((0, 0.36, -0.05)), DARK, seed=3, cuts=2, rough=0.02)
    for s in (-1.0, 1.0):
        eye = head + Vector((s * 0.18, 0.495, -0.04))
        k.stud(eye + Vector((0, -0.038, 0)), 0.15, 0.14, 0.04, BARK, sides=8)  # the lids round it
        k.stud(eye, 0.118, 0.105, 0.05, EYE, sides=9)
        k.stud(eye + Vector((-s * 0.022, 0.056, -0.018)), 0.021, 0.025, 0.012, DARK, sides=5)
        # a heavy lid of leaf over the top of each eye, slanting to the middle: old, and not pleased
        _leaf(m, eye + Vector((s * 0.22, 0.015, 0.14)), eye + Vector((-s * 0.14, 0.085, 0.045)), 0.17, 0.08,
              LEAF, (0, 1, 0.4))
    k.horn([head + Vector((0, 0.47, -0.1)), head + Vector((0, 0.6, -0.17)), head + Vector((0, 0.59, -0.27))], 0.065,
           mat=WOOD, sides=4)  # the knot of wood it has for a nose

    # ---------------------------------------------------- the hat: a broad thatch of leaves in three layers, mossy on
    # top and dark at the brim, which hangs past the brow all round
    def around(angle, radius, z):  # 0 is the front
        a = math.radians(angle)
        return head + Vector((math.sin(a) * radius, math.cos(a) * radius * 0.84 - 0.02, z))

    def thatch(bone, angle, high, low, width, mat):
        """One leaf of the hat from high = (radius, z) down to low."""
        k.joints.setdefault(bone, around(angle, low[0] * 0.55, low[1] + 0.1))
        k.part(bone)
        out = around(angle, 1.0, 0.0) - around(angle, 0.0, 0.0)
        _leaf(m, around(angle, *high), around(angle, *low), width, 0.07, mat, out + Vector((0, 0, 1.0)))

    # the crown of it, where the moss is
    for angle in (0, 60, 122, 180, 238, 300):
        thatch("crown_top", angle, (0.02, 0.52), (0.55, 0.3), 0.46, LEAF_LIGHT)
    for angle, bone in ((28, "crown_r"), (80, "crown_r"), (132, "crown_r"), (-28, "crown_l"), (-80, "crown_l"),
                        (-132, "crown_l"), (180, "crown_b")):
        thatch(bone, angle, (0.28, 0.42), (0.7, 0.14 - 0.03 * (abs(angle) % 3)), 0.46, LEAF_MID)
    # the brim: short over the eyes, long and ragged at the sides and behind
    for angle, bone, z, radius in ((-17, "shed_l", 0.1, 0.72), (17, "shed_r", 0.1, 0.72), (50, "shed_r", 0.0, 0.8),
                                   (-50, "shed_l", 0.0, 0.8), (83, "shed_r", -0.17, 0.86),
                                   (-83, "shed_l", -0.2, 0.86), (117, "shed_r", -0.24, 0.84),
                                   (-117, "shed_l", -0.2, 0.84), (151, "shed_b", -0.2, 0.8),
                                   (-151, "shed_b", -0.24, 0.8), (180, "shed_b", -0.28, 0.82)):
        thatch(bone, angle, (0.45, 0.3), (radius, z), 0.4, LEAF)
    for angle, bone, z in ((33, "shed_r", -0.14), (-33, "shed_l", -0.12), (66, "shed_r", -0.3), (-66, "shed_l", -0.26),
                           (100, "shed_r", -0.34), (-100, "shed_l", -0.37), (134, "shed_r", -0.36),
                           (-134, "shed_l", -0.33), (166, "shed_b", -0.38), (-166, "shed_b", -0.35)):
        thatch(bone, angle, (0.55, 0.12), (0.8 if abs(angle) > 40 else 0.74, z), 0.17, LEAF)  # its ragged points
    for x, y, tall, way in ((-0.2, 0.06, 0.68, -0.35), (0.12, -0.14, 0.73, 0.25)):  # shoots standing out of it
        root = head + Vector((x, y, 0.4))
        tip = head + Vector((x + way * 0.4, y, tall))
        k.horn([root, tip], 0.055, mat=WOOD, sides=3)
        _tuft(m, root.lerp(tip, 0.8), (way, 0.1, 0.55), -0.02, 0.24, 0.17, LEAF_LIGHT, n=2, spread=70)
    # the beard under the face, and the tufts that close it in
    k.joints["beard"] = head + Vector((0.0, 0.35, -0.2))
    k.part("beard")
    for x, tip, w, mat in ((-0.34, (-0.52, 0.38, -0.55), 0.3, LEAF_MID), (-0.13, (-0.17, 0.53, -0.6), 0.34, LEAF),
                           (0.11, (0.14, 0.54, -0.72), 0.36, LEAF_MID), (0.4, (0.58, 0.34, -0.52), 0.28, LEAF_MID)):
        _leaf(m, head + Vector((x * 0.8, 0.4, -0.18)), head + Vector(tip), w, 0.1, mat, (0, 1, 0.3))
    for x in (-0.44, 0.44):
        _leaf(m, head + Vector((x * 0.7, 0.32, 0.02)), head + Vector((x * 1.55, 0.4, -0.2)), 0.3, 0.09, LEAF,
              (0, 1, 0.3))

    # ---------------------------------------------------- the arms
    for side, s in (("l", -1.0), ("r", 1.0)):
        shoulder = Vector((s * 0.62, -0.02, 1.72))
        elbow = Vector((s * 0.94, 0.02, 1.18))
        wrist = Vector((s * 1.03, 0.22, 0.62))
        hand = Vector((s * 1.06, 0.3, 0.46))
        k.joints["shoulder_" + side] = shoulder
        k.joints["elbow_" + side] = elbow
        k.part("arm_" + side)
        k.stub(shoulder, elbow, 0.175, 0.135, SKIN, sides=7)
        k.part("fore_" + side)
        k.lump((0.14, 0.14, 0.14), elbow, SKIN, sides=7)
        k.stub(elbow, wrist, 0.135, 0.205, SKIN, sides=8, bulge=1.05)
        k.lump((0.22, 0.23, 0.19), hand, SKIN, rot=(12, s * 8, 0), sides=7)
        for x, y, size in ((-0.16, 0.17, 0.9), (0.01, 0.22, 1.1), (0.17, 0.14, 0.9)):  # thick fingers that reach
            knuckle = hand + Vector((s * x, y, -0.07))
            end = knuckle + Vector((s * x * 0.35, 0.07, -0.21 * size))
            k.stub(hand + Vector((s * x * 0.6, 0.04, 0)), end, 0.096 * size, 0.066 * size, SKIN, sides=4, bulge=1.3)
            k.horn([end, end + Vector((0, 0.08, -0.11))], 0.055 * size, mat=BARK, sides=3)
        k.stub(hand + Vector((-s * 0.13, 0.03, 0.02)), hand + Vector((-s * 0.26, 0.16, -0.14)), 0.095, 0.06, SKIN,
               sides=4, bulge=1.2)
        # branches grown round the wrist, and a shoot off them
        _coil(k, elbow.lerp(wrist, 0.45), elbow.lerp(wrist, 0.95), 0.21, 1.2, 0.072, WOOD, start=s * 1.2, sides=3)
        root = elbow.lerp(wrist, 0.5) + Vector((s * 0.18, -0.02, 0.0))
        shoot = root + Vector((s * 0.22, -0.08, 0.3))
        k.horn([root, root.lerp(shoot, 0.55) + Vector((s * 0.06, 0, 0)), shoot], 0.095, mat=WOOD, sides=3)
        _tuft(m, shoot - Vector((s * 0.03, 0, 0.04)), (s * 0.7, 0.0, 0.5), 0.02, 0.3, 0.2, LEAF_LIGHT, n=2,
              spread=60)
    k.close()


def _curve(table, v):
    """table = [(v, value, ...), ...] by rising v: the values at `v`, eased along straight lines."""
    for a, b in zip(table, table[1:]):
        if v <= b[0]:
            f = max(0.0, (v - a[0]) / (b[0] - a[0]))
            return [x + (y - x) * f for x, y in zip(a[1:], b[1:])]
    return list(table[-1][1:])


def _knob(k, at, out, r, seed):
    """A joint larger than the bones that meet in it, with a sharp end standing out of it."""
    c, o = Vector(at), Vector(out).normalized()
    k.rock((r, r, r), c, HIDE, seed=seed, cuts=3, rough=0.02, detail=1)
    k.horn([c + o * r * 0.3, c + o * r * 1.9], r * 0.62, mat=HIDE, sides=4)


def _wraps(k, m, p0, p1, r, ts, side):
    """Bast wound round a bone in flat turns, with a loose end hanging from the first."""
    a, b = Vector(p0), Vector(p1)
    for i, t in enumerate(ts):
        fat = r + 0.005 * (i % 2)
        k.stub(a.lerp(b, t), a.lerp(b, t + 0.12), fat, fat * 0.94, FIBRE, sides=5, bulge=1.0)
    end = a.lerp(b, ts[0]) + Vector((side * r * 0.8, 0.0, 0.0))
    _leaf(m, end, end + Vector((side * 0.05, -0.03, -0.15)), 0.045, 0.018, FIBRE, (side, 0.4, 0))


def imp(m):
    """The long-eared rootling: a thin sharp-jointed thing perched on the toes of one foot, knees high and wide, one
    long arm hanging to the ground and the other bent over its head. Most of it is a tall pointed hood and a cape of
    bark and dead leaf; in the dark of the hood there is no face, only two round lights. Long thin ears sweep back from
    it like horns."""
    k = Kit(m, ao=0.5, ao_distance=0.12)
    m.paint = _bark_paint(mottle(4.5, 0.7, 0.8))

    # ---------------------------------------------------- legs: the right foot on its toes, the left drawn up
    legs = (("r", 1.0, (0.1, -0.06, 0.5), (0.47, 0.1, 0.67), (0.2, -0.07, 0.22), (0.13, 0.08, 0.05), -0.02),
            ("l", -1.0, (-0.1, -0.06, 0.5), (-0.5, 0.15, 0.63), (-0.34, -0.03, 0.39), (-0.27, 0.09, 0.27), -0.15))
    for side, s, hip, knee, ankle, toe, dip in legs:
        hip, knee, ankle, toe = Vector(hip), Vector(knee), Vector(ankle), Vector(toe)
        k.joints["hip_" + side] = hip
        k.joints["knee_" + side] = knee
        k.joints["ankle_" + side] = ankle
        k.part("thigh_" + side)
        k.stub(hip, knee, 0.058, 0.044, HIDE, sides=6)
        k.part("shin_" + side)
        _knob(k, knee, (s * 0.8, 0.5, 0.45), 0.083, 4 + int(s))
        k.stub(knee, ankle, 0.042, 0.038, HIDE, sides=6)
        _wraps(k, m, knee, ankle, 0.049, (0.45, 0.62, 0.79), s)
        k.part("foot_" + side)
        k.rock((0.05, 0.05, 0.05), ankle, HIDE, seed=9, cuts=2, rough=0.01, detail=1)
        k.stub(ankle, toe, 0.042, 0.046, HIDE, sides=5)
        for x in (-0.06, 0.0, 0.06):  # three long toes it stands on
            tip = toe + Vector((s * x * 1.3, 0.14 - abs(x) * 0.4, dip if x == 0.0 else dip * 0.8))
            k.stub(toe, tip, 0.032, 0.02, HIDE, sides=4)
            k.horn([tip, tip + Vector((0.0, 0.05, -0.015 + dip * 0.4))], 0.022, mat=FIBRE, sides=3)

    # ---------------------------------------------------- body: small, lost under the cape
    k.joints["hips"] = Vector((0.0, -0.05, 0.47))
    k.part("hips")
    k.lump((0.13, 0.11, 0.09), (0.0, -0.06, 0.48), BARK, sides=8)
    for x, y, low, w in ((-0.11, 0.03, 0.28, 0.12), (0.12, 0.0, 0.31, 0.11), (-0.07, -0.16, 0.25, 0.15),
                         (0.09, -0.15, 0.28, 0.13)):  # rags of leaf and bark
        front = 1.0 if y > -0.08 else -1.0
        _leaf(m, (x * 0.6, y - front * 0.02, 0.51), (x * 1.4, y + front * 0.09, low), w, 0.035,
              DEAD if x < 0.05 else BARK, (0, front, 0.2))
    _leaf(m, (0.01, 0.06, 0.52), (0.04, 0.2, 0.13), 0.12, 0.03, DEAD, (0, 1, 0.2))  # a long one before it
    k.part("torso")
    k.rock((0.12, 0.1, 0.17), (0.0, 0.0, 0.62), HIDE, seed=2, cuts=2, rough=0.03)

    # ---------------------------------------------------- the cape, over the shoulders and down the chest
    def cape(v, turn):  # v: 0 at the hem, 1 at the neck; turn: radians round from the front
        front, back = max(0.0, math.cos(turn)), max(0.0, -math.cos(turn))
        hem = 0.6 - 0.17 * front ** 2 - 0.2 * back ** 2 + 0.03 * math.sin(turn * 7.0)
        z, rx, ry = _curve([(0.0, hem, 0.33, 0.25 + 0.02 * back), (0.45, 0.68, 0.29, 0.21),
                            (0.75, 0.76, 0.21, 0.155), (1.0, 0.82, 0.12, 0.1)], v)
        ridge = 1.0 + 0.06 * math.sin(turn * 11.0 + v * 4.0) * (1.0 - v)  # furrowed, as bark is
        return Vector((math.sin(turn) * rx * ridge, math.cos(turn) * ry * ridge - 0.01, z))

    def band(u, v):
        return DEAD if v < 0.28 else HOOD

    k.joints["cape"] = Vector((0.0, -0.05, 0.78))
    for bone, middle in (("torso", 0.0), ("cape", math.pi)):
        k.part(bone)
        m.surface(lambda u, v: cape(v, middle - u * math.radians(100.0)), 8, 4, 0.035, mat=HOOD, mat_at=band)
        for i, turn in enumerate((-78, -42, -6, 30, 70)):  # leaves hanging off its ragged hem
            a = middle + math.radians(turn)
            top = cape(0.14, a)
            out = Vector((math.sin(a), math.cos(a), 0.0))
            low = cape(0.0, a) + out * 0.035 - Vector((0, 0, 0.07 + 0.05 * (i % 2)))
            _leaf(m, top + out * 0.012, low, 0.11, 0.028, (BARK, DEAD)[i % 2], out + Vector((0, 0, 0.3)))

    # ---------------------------------------------------- the head: a tall hood with nothing in it but two lights
    k.joints["neck"] = Vector((0.0, 0.04, 0.8))
    head = Vector((0.0, 0.11, 0.93))
    k.joints["head"] = head
    k.part("head")
    k.lump((0.14, 0.11, 0.145), head + Vector((0, 0.0, -0.01)), HOLLOW, sides=9)
    for s in (-1.0, 1.0):
        k.stud(head + Vector((s * 0.062, 0.107, 0.012)), 0.038, 0.042, 0.012, IMP_EYE, sides=10)

    def hood(u, v):  # v: 0 under the chin, 1 the point; open over the face only
        z, r, gap, back = _curve([(0.0, -0.16, 0.14, 8.0, 0.0), (0.18, -0.09, 0.2, 46.0, 0.0),
                                  (0.4, 0.01, 0.222, 54.0, -0.005), (0.58, 0.11, 0.212, 46.0, -0.005),
                                  (0.68, 0.175, 0.18, 2.0, -0.01), (0.84, 0.29, 0.115, 0.0, -0.045),
                                  (1.0, 0.39, 0.055, 0.0, -0.11)], v)
        turn = math.pi - u * (math.pi - math.radians(gap))
        lip = 0.07 * max(0.0, math.cos(turn)) ** 3 * max(0.0, 1.0 - abs(v - 0.66) / 0.3)  # it hangs over the eyes
        return head + Vector((math.sin(turn) * r, math.cos(turn) * r * 0.93 + back + lip, z - lip * 0.3))

    def rot(u, v):  # great patches of dead leaf rotted into the hood
        column, row = int((u + 1.0) * 6.0), int(v * 8.0)
        if row < 2 or (column in (2, 9) and row > 2):
            return DEAD
        if (column in (0, 1) and row > 5) or (column in (7, 8) and row in (3, 4)):
            return DEAD
        return DEAD if (column * 5 + row * 3) % 7 == 0 else HOOD

    m.surface(hood, 12, 8, 0.035, mat=HOOD, mat_at=rot)
    k.horn([head + Vector((0.0, -0.11, 0.37)), head + Vector((0.0, -0.17, 0.49))], 0.062, mat=HOOD, sides=5)
    for turn, low, high, mat in ((115, 0.2, 0.62, BARK), (-128, 0.3, 0.74, DEAD), (178, 0.42, 0.9, DEAD)):
        u = (180 - turn % 360) / 180.0  # where on the sheet the leaf lies
        top, end = hood(u, high), hood(u, low)
        out = Vector((end.x - head.x, end.y - head.y, 0.0)).normalized()
        _leaf(m, top + out * 0.022, end + out * 0.045, 0.11, 0.024, mat, out + Vector((0, 0, 0.3)))
    for s in (-1.0, 1.0):  # dead leaves caught on it
        _leaf(m, head + Vector((s * 0.05, -0.03, 0.27)), head + Vector((s * 0.2, -0.16, 0.14)), 0.12, 0.03, DEAD,
              (s * 0.6, -0.2, 1))
        _leaf(m, head + Vector((s * 0.16, 0.05, -0.05)), head + Vector((s * 0.15, 0.13, -0.24)), 0.1, 0.028, BARK,
              (s * 0.5, 1, 0))

    # the ears: long and thin, back and a little down, as horns go
    for side, s in (("l", -1.0), ("r", 1.0)):
        root = head + Vector((s * 0.18, -0.02, 0.04))
        path = [root, head + Vector((s * 0.4, -0.08, 0.09)), head + Vector((s * 0.6, -0.19, 0.055)),
                head + Vector((s * 0.75, -0.34, -0.08))]
        k.joints["ear_" + side] = root
        k.part("ear_" + side)
        k.horn(path, 0.064, mat=HIDE, sides=5)
        _leaf(m, root, path[1] + Vector((s * 0.06, -0.02, -0.02)), 0.11, 0.03, HIDE, (0, 1, 0.4))

    # ---------------------------------------------------- arms: the right over its head, the left to the ground
    for side, s, shoulder, elbow, wrist, hand, claw in (
            ("r", 1.0, (0.17, 0.0, 0.74), (0.57, -0.05, 1.0), (0.42, 0.09, 1.36), (0.33, 0.16, 1.43),
             Vector((-0.55, 0.55, -0.6))),
            ("l", -1.0, (-0.17, 0.02, 0.74), (-0.39, 0.19, 0.5), (-0.23, 0.33, 0.22), (-0.19, 0.37, 0.14),
             Vector((0.12, 0.4, -0.95)))):
        shoulder, elbow, wrist, hand = Vector(shoulder), Vector(elbow), Vector(wrist), Vector(hand)
        claw.normalize()
        k.joints["shoulder_" + side] = shoulder
        k.joints["elbow_" + side] = elbow
        k.joints["hand_" + side] = hand
        k.part("arm_" + side)
        k.stub(shoulder, elbow, 0.05, 0.04, HIDE, sides=6)
        k.part("fore_" + side)
        _knob(k, elbow, (s * 0.85, -0.45, -0.25), 0.07, 11 + int(s))
        k.stub(elbow, wrist, 0.038, 0.042, HIDE, sides=6)
        _wraps(k, m, elbow, wrist, 0.048, (0.5, 0.66, 0.82), s)
        k.rock((0.072, 0.072, 0.062), hand, HIDE, seed=7 + int(s), cuts=2, rough=0.02, detail=1)
        across = claw.cross(Vector((0.0, 0.0, 1.0)))
        across = across.normalized() if across.length > 0.1 else Vector((1.0, 0.0, 0.0))
        for n in (-1.0, 0.0, 1.0):  # long fingers, knuckled, each with its claw
            knuckle = hand + claw * 0.1 + across * n * 0.062 + Vector((0, 0, 0.035))
            end = knuckle + claw * 0.09 + across * n * 0.022 + Vector((0, 0, -0.045))
            k.stub(hand + across * n * 0.03, knuckle, 0.028, 0.027, HIDE, sides=4)
            k.stub(knuckle, end, 0.027, 0.018, HIDE, sides=4)
            k.horn([end, end + claw * 0.055 + Vector((0, 0, -0.05))], 0.024, mat=FIBRE, sides=3)
    k.close()
