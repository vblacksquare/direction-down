"""The creatures of the Great Roots (mods/core/roots_fauna.gd): the shaggy thicket and the long-eared rootling, built by
build_models.py.

The forest's own, in the same shapes as the first planet's fauna: chipped round masses, a face with a mood, a few calm
natural colours and one light, the eyes. The shaggy is a walking thicket: a great ragged crown of leaves that is its
head, pale round eyes deep in it, a body like weathered wood with a belly, arms that reach the ground with branches
grown through the wrists, and broad feet. The rootling is a thin long-limbed thing under a hood of bark and dead leaf,
crouched on its toes with one hand up, its ears out to the sides.

Every part is tagged with the bone that moves it (army.Kit), and army.RIGS keeps each model's joints for
roots_fauna_anim.py, which bakes their animations.
"""

import math

from mathutils import Matrix, Vector, noise

from army import Kit, mottle

SKIN = "roots_skin"
LEAF = "roots_leaf"
LEAF_LIGHT = "roots_leaf_light"
WOOD = "roots_wood"
DARK = "roots_dark"
EYE = "roots_eye"
HIDE = "roots_hide"
HOOD = "roots_hood"
DEAD = "roots_dead_leaf"
BARK = "roots_bark"
FIBRE = "roots_fibre"
IMP_EYE = "roots_imp_eye"

# Linear RGB and emission, added to build_models.MATERIALS.
MATERIALS = {
    SKIN: ((0.3, 0.29, 0.215), 0.0),
    LEAF: ((0.085, 0.17, 0.05), 0.0),
    LEAF_LIGHT: ((0.23, 0.34, 0.075), 0.0),
    WOOD: ((0.17, 0.095, 0.045), 0.0),
    DARK: ((0.02, 0.028, 0.022), 0.0),
    EYE: ((1.0, 0.8, 0.3), 1.0),
    HIDE: ((0.42, 0.24, 0.16), 0.0),
    HOOD: ((0.7, 0.42, 0.16), 0.0),
    DEAD: ((0.25, 0.135, 0.05), 0.0),
    BARK: ((0.12, 0.08, 0.05), 0.0),
    FIBRE: ((0.55, 0.36, 0.17), 0.0),
    IMP_EYE: ((0.6, 1.0, 0.16), 1.15),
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
    k.rock((0.63, 0.52, 0.43), head + Vector((0, -0.06, 0.05)), LEAF, seed=21, cuts=4, rough=0.06)
    # the face: a hollow of dark in the leaves, the eyes standing out of it
    k.rock((0.42, 0.14, 0.25), head + Vector((0, 0.37, -0.02)), DARK, seed=3, cuts=2, rough=0.02)
    for s in (-1.0, 1.0):
        eye = head + Vector((s * 0.19, 0.505, 0.0))
        k.stud(eye + Vector((0, -0.038, 0)), 0.165, 0.165, 0.04, BARK, sides=8)  # the lids round it
        k.stud(eye, 0.135, 0.135, 0.055, EYE, sides=9)
        k.stud(eye + Vector((-s * 0.02, 0.062, -0.004)), 0.038, 0.045, 0.02, DARK, sides=6)
        # the brows: a heavy leaf slanting down to the middle over each eye: it frowns
        _leaf(m, eye + Vector((s * 0.26, -0.01, 0.22)), eye + Vector((-s * 0.16, 0.08, 0.08)), 0.23, 0.1,
              LEAF_LIGHT, (0, 1, 0.5))
    k.horn([head + Vector((0, 0.48, -0.07)), head + Vector((0, 0.61, -0.13)), head + Vector((0, 0.6, -0.23))], 0.065,
           mat=WOOD, sides=4)  # the knot of wood it has for a nose

    # ---------------------------------------------------- the crown, in bunches of its own, each to sway and to shed
    def bunch(bone, at_angle, z, radius, length, down, width, mat, n=2, spread=34.0):
        a = math.radians(at_angle)  # 0 is the front
        out = Vector((math.sin(a), math.cos(a), 0.0))
        c = head + Vector((out.x * radius, out.y * radius * 0.85, z))
        k.joints.setdefault(bone, head + Vector((out.x * radius * 0.6, out.y * radius * 0.5, z)))
        k.part(bone)
        _tuft(m, c, out + Vector((0, 0, 0.12)), down, length, width, mat, n=n, spread=spread, thick=0.075)

    # the top row, light where the sky is
    for a in (34, 107, 180, 253, 326):
        bunch("crown_top", a, 0.3, 0.42, 0.42, 0.1, 0.33, LEAF_LIGHT, spread=40)
    for a in (122, 238):
        bunch("crown_top", a, 0.43, 0.16, 0.36, 0.02, 0.29, LEAF_LIGHT, spread=70)
    for x, y, tall, way in ((-0.2, 0.06, 0.66, -0.35), (0.12, -0.14, 0.72, 0.25)):  # shoots standing out of it
        root = head + Vector((x, y, 0.36))
        tip = head + Vector((x + way * 0.4, y, tall))
        k.horn([root, tip], 0.055, mat=WOOD, sides=3)
        _tuft(m, root.lerp(tip, 0.8), (way, 0.1, 0.55), -0.02, 0.24, 0.17, LEAF_LIGHT, n=2, spread=70)
    # the middle row, wider than the body
    for a in (68, 116):
        bunch("crown_r", a, 0.08, 0.6, 0.46, 0.14, 0.34, LEAF)
        bunch("crown_l", -a, 0.08, 0.6, 0.46, 0.14, 0.34, LEAF)
    for a in (157, 203):
        bunch("crown_b", a, 0.05, 0.56, 0.48, 0.16, 0.36, LEAF)
    # the ragged hem, hanging over the shoulders and down its chest like a beard
    for a in (62, 112):
        bunch("shed_r", a, -0.18, 0.55, 0.36, 0.26, 0.31, LEAF_LIGHT, spread=30)
        bunch("shed_l", -a, -0.18, 0.55, 0.36, 0.26, 0.31, LEAF_LIGHT, spread=30)
    for a in (160, 200):
        bunch("shed_b", a, -0.2, 0.5, 0.36, 0.26, 0.32, LEAF)
    k.joints["beard"] = head + Vector((0.0, 0.35, -0.2))
    k.part("beard")
    for x, tip, w, mat in ((-0.34, (-0.52, 0.38, -0.55), 0.3, LEAF_LIGHT), (-0.13, (-0.17, 0.53, -0.6), 0.34, LEAF),
                           (0.11, (0.14, 0.54, -0.72), 0.36, LEAF_LIGHT),
                           (0.4, (0.58, 0.34, -0.52), 0.28, LEAF_LIGHT)):
        _leaf(m, head + Vector((x * 0.8, 0.4, -0.14)), head + Vector(tip), w, 0.1, mat, (0, 1, 0.3))
    for x in (-0.44, 0.44):  # cheek tufts that close the face in
        _leaf(m, head + Vector((x * 0.7, 0.32, 0.04)), head + Vector((x * 1.55, 0.4, -0.16)), 0.3, 0.09, LEAF,
              (0, 1, 0.3))
    for x in (-0.12, 0.13):  # a forelock between the brows
        _leaf(m, head + Vector((x * 0.6, 0.3, 0.34)), head + Vector((x * 1.6, 0.6, 0.2)), 0.23, 0.085, LEAF,
              (0, 0.6, 1))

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


def imp(m):
    """The long-eared rootling: a thin thing crouched on its toes under a hood of bark and dead leaf, two round
    yellow-green eyes in the dark of it, ears out to the sides, one clawed hand up and the other hanging to the
    ground."""
    k = Kit(m, ao=0.5, ao_distance=0.12)
    m.paint = _bark_paint(mottle(4.5, 0.7, 0.8))

    # ---------------------------------------------------- legs: folded, the knees wide, up on the toes
    for side, s in (("l", -1.0), ("r", 1.0)):
        hip = Vector((s * 0.11, -0.06, 0.45))
        knee = Vector((s * 0.41, 0.17, 0.49))
        ankle = Vector((s * 0.23, -0.04, 0.17))
        toe = Vector((s * 0.22, 0.12, 0.045))
        k.joints["hip_" + side] = hip
        k.joints["knee_" + side] = knee
        k.joints["ankle_" + side] = ankle
        k.part("thigh_" + side)
        k.stub(hip, knee, 0.098, 0.082, HIDE, sides=6)
        k.part("shin_" + side)
        k.rock((0.092, 0.092, 0.092), knee, HIDE, seed=4, cuts=2, rough=0.02, detail=1)
        k.stub(knee, ankle, 0.075, 0.064, HIDE, sides=6)
        for t in (0.55, 0.82):  # root fibre wound round the shin
            _ring(k, knee.lerp(ankle, t), ankle - knee, 0.068 - 0.012 * t, 0.032, FIBRE, sides=5)
        k.part("foot_" + side)
        k.stub(ankle, toe, 0.053, 0.05, HIDE, sides=5)
        for x in (-0.07, 0.0, 0.07):  # three long toes it stands on
            tip = toe + Vector((s * x * 1.25, 0.14 - abs(x) * 0.3, -0.03))
            k.stub(toe, tip, 0.038, 0.026, HIDE, sides=4)

    # ---------------------------------------------------- body
    k.joints["hips"] = Vector((0.0, -0.05, 0.45))
    k.part("hips")
    k.lump((0.16, 0.13, 0.1), (0.0, -0.06, 0.45), BARK, sides=8)
    for x, y, low, w in ((-0.14, 0.03, 0.27, 0.13), (0.02, 0.09, 0.2, 0.14), (0.16, 0.0, 0.3, 0.12),
                         (-0.08, -0.19, 0.24, 0.16), (0.1, -0.18, 0.27, 0.14)):  # a skirt of leaves and bark
        front = 1.0 if y > -0.08 else -1.0
        _leaf(m, (x * 0.6, y - front * 0.02, 0.49), (x * 1.3, y + front * 0.1, low), w, 0.04,
              DEAD if x < 0.05 else BARK, (0, front, 0.2))
    k.part("torso")
    k.rock((0.155, 0.13, 0.19), (0.0, 0.0, 0.6), HIDE, seed=2, cuts=2, rough=0.03)

    # the mantle: dead leaves overlapping on its shoulders, longer behind
    k.joints["cape"] = Vector((0.0, -0.05, 0.75))
    k.part("cape")
    k.ball((0.23, 0.175, 0.12), (0.0, -0.01, 0.72), DEAD, sides=9, bands=4)
    for a, long, mat in ((38, 0.24, DEAD), (-36, 0.26, BARK), (0, 0.2, BARK), (88, 0.3, BARK), (-92, 0.3, DEAD),
                         (132, 0.38, DEAD), (-134, 0.38, BARK), (180, 0.46, DEAD)):
        r = math.radians(a)
        out = Vector((math.sin(r), math.cos(r), 0.0))
        _leaf(m, (out.x * 0.13, out.y * 0.09, 0.77), (out.x * 0.3, out.y * 0.24 - 0.02, 0.77 - long), 0.19, 0.05,
              mat, out + Vector((0, 0, 0.3)))

    # ---------------------------------------------------- the head in its hood
    k.joints["neck"] = Vector((0.0, 0.04, 0.78))
    head = Vector((0.0, 0.11, 0.92))
    k.joints["head"] = head
    k.part("head")
    k.lump((0.165, 0.14, 0.15), head + Vector((0, 0.02, -0.01)), DARK, sides=9)  # the face is in shadow
    k.lump((0.055, 0.06, 0.05), head + Vector((0, 0.135, -0.06)), HIDE, sides=6)  # a small snout
    for s in (-1.0, 1.0):
        eye = head + Vector((s * 0.08, 0.152, 0.012))
        k.stud(eye, 0.07, 0.07, 0.032, IMP_EYE, sides=9)
        k.stud(eye + Vector((-s * 0.012, 0.035, -0.002)), 0.017, 0.022, 0.012, DARK, sides=5)

    def hood(u, v):  # a sheet over the top and down both cheeks, open in front; its point falls behind
        a = math.radians(-u * 138.0)  # 0 is the crown (negative: the sheet faces outwards)
        y = 0.135 - 0.24 * v
        r = 0.232 * (1.0 - 0.55 * max(0.0, v - 0.55) ** 1.6 * 3.0)
        peak = 0.05 * max(0.0, 1.0 - abs(u) * 3.0) * (1.0 - v)  # a peak over the brow
        sag = -0.09 * max(0.0, v - 0.55)
        return head + Vector((math.sin(a) * r, y - 0.03 + peak * 1.4, math.cos(a) * r * 0.96 + peak + sag))

    m.surface(hood, 8, 4, 0.05, mat=HOOD)
    k.lump((0.14, 0.08, 0.135), head + Vector((0, -0.11, -0.015)), HOOD, sides=8)  # closed behind the head
    k.horn([head + Vector((0, -0.14, 0.15)), head + Vector((0, -0.28, 0.15)), head + Vector((0, -0.38, 0.03))], 0.095,
           mat=HOOD, sides=4)  # the point of the hood
    for s in (-1.0, 1.0):  # dead leaves caught on it
        _leaf(m, head + Vector((s * 0.03, 0.07, 0.205)), head + Vector((s * 0.21, -0.14, 0.19)), 0.15, 0.04, DEAD,
              (s * 0.4, 0, 1))
        _leaf(m, head + Vector((s * 0.15, 0.05, -0.11)), head + Vector((s * 0.09, 0.14, -0.27)), 0.12, 0.04, DEAD,
              (s * 0.3, 1, 0))
    # the ears: long, sideways, drooping a little at the root and lifting at the tip
    for side, s in (("l", -1.0), ("r", 1.0)):
        root = head + Vector((s * 0.18, -0.02, 0.02))
        mid = head + Vector((s * 0.45, -0.05, 0.0))
        tip = head + Vector((s * 0.8, -0.1, 0.16))
        k.joints["ear_" + side] = root
        k.part("ear_" + side)
        k.stub(root, mid, 0.062, 0.056, HIDE, sides=5)
        _leaf(m, mid + Vector((-s * 0.12, 0.0, -0.005)), tip, 0.19, 0.055, HIDE, (0, 0.6, 1))
        _leaf(m, root + Vector((s * 0.04, 0.03, 0.0)), mid + Vector((s * 0.14, 0.0, 0.025)), 0.13, 0.045, FIBRE,
              (0, 1, 0.35))

    # ---------------------------------------------------- arms: the right one up, the left hanging
    for side, s, shoulder, elbow, hand, claw in (
            ("r", 1.0, (0.18, 0.02, 0.73), (0.58, -0.02, 0.9), (0.6, 0.14, 1.27), Vector((-0.3, 0.75, -0.55))),
            ("l", -1.0, (-0.17, 0.02, 0.73), (-0.31, 0.16, 0.45), (-0.2, 0.34, 0.19), Vector((0.1, 0.35, -1.0)))):
        shoulder, elbow, hand = Vector(shoulder), Vector(elbow), Vector(hand)
        claw.normalize()
        k.joints["shoulder_" + side] = shoulder
        k.joints["elbow_" + side] = elbow
        k.joints["hand_" + side] = hand
        k.part("arm_" + side)
        k.stub(shoulder, elbow, 0.07, 0.062, HIDE, sides=6)
        k.part("fore_" + side)
        k.stub(elbow, hand, 0.062, 0.068, HIDE, sides=6)
        for t in (0.48, 0.78):
            _ring(k, elbow.lerp(hand, t), hand - elbow, 0.064, 0.033, FIBRE, sides=5)
        k.rock((0.108, 0.108, 0.1), hand, HIDE, seed=7 + int(s), cuts=2, rough=0.02)
        across = claw.cross(Vector((0.0, 0.0, 1.0)))
        across = across.normalized() if across.length > 0.1 else Vector((1.0, 0.0, 0.0))
        for n in (-1.0, 0.0, 1.0):
            knuckle = hand + claw * 0.09 + across * n * 0.085 + Vector((0, 0, 0.012))
            end = knuckle + claw * 0.1 + across * n * 0.03 + Vector((0, 0, -0.02))
            k.stub(hand + across * n * 0.045, end, 0.046, 0.028, HIDE, sides=4, bulge=1.35)
            k.horn([end, end + claw * 0.065 + Vector((0, 0, -0.065))], 0.034, mat=FIBRE, sides=3)
    k.close()
