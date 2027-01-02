"""The fauna of the Barren Fields (mods/core/fields_fauna.gd): the hungry locust, built by build_models.py.

It came out of what the settlers left, for a harvest that never came, with a grain sack over its head. Big rounded
masses, a face with a mood and a few dull colours: rust and dry straw, old iron, and one light in the eyes. Red is left
to what attacks.

Every part is tagged with the bone that moves it (army.Kit), and army.RIGS keeps each model's joints for
fields_fauna_anim.py, which bakes their animations. Blender space: front +Y, up +Z, the feet at the origin.
"""

import math

from mathutils import Matrix, Vector

from army import Kit, mottle

SHELL = "fields_shell"
STRAW = "fields_straw"
SACK = "fields_sack"
WING = "fields_wing"
DARK = "fields_dark"
EYE = "fields_eye"
IRON = "fields_iron"
RUST = "fields_rust"

# Linear RGB and emission, added to build_models.MATERIALS.
MATERIALS = {
    SHELL: ((0.2, 0.06, 0.018), 0.0),
    STRAW: ((0.76, 0.47, 0.1), 0.0),
    SACK: ((0.42, 0.24, 0.07), 0.0),
    WING: ((0.5, 0.28, 0.065), 0.0),
    DARK: ((0.045, 0.028, 0.024), 0.0),
    EYE: ((1.0, 0.56, 0.05), 1.15),
    IRON: ((0.19, 0.13, 0.09), 0.0),
    RUST: ((0.44, 0.11, 0.025), 0.0),
}


def _kit(m, ao_distance=0.2):
    k = Kit(m, ao=0.5, ao_distance=ao_distance)
    m.paint = mottle(3.0, 0.66, 1.1)
    return k


def _side(x, y, z, s):
    return Vector((s * x, y, z))


def _band(k, a, b, at, r, mat, width=0.05, sides=6):
    """A strap or a wrapping round the limb from a to b, `at` of the way along it."""
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    c = a.lerp(b, at)
    turn = Vector((0, 0, 1)).rotation_difference(d).to_matrix()
    rings = [[k.m.bm.verts.new(c + d * h + turn @ Vector((math.cos(math.tau * i / sides) * r * g,
                                                          math.sin(math.tau * i / sides) * r * g, 0.0)))
              for i in range(sides)] for h, g in ((-width / 2, 0.93), (0.0, 1.08), (width / 2, 0.93))]
    k.m._skin_rings(rings, mat)


def _plate(k, rows, mat, thickness=0.05, mat_at=None):
    """A thick sheet through `rows` of points, each a list of the same length: a hood, a wing case, a flap of cloth."""
    nu = len(rows[0]) - 1
    nv = len(rows) - 1

    def point(u, v):
        return Vector(rows[min(nv, int(v * nv + 0.5))][min(nu, int((u + 1.0) / 2 * nu + 0.5))])

    k.m.surface(point, nu, nv, thickness, mat=mat, mat_at=mat_at)


def _ring(k, centre, rx, ry, height, mat, sides=10, tilt=0.0, out=1.14):
    """A thick rim: a belt, the seam between two rings of a belly."""
    c = Vector(centre)
    turn = Matrix.Rotation(tilt, 3, "X")
    rings = [[k.m.bm.verts.new(c + turn @ Vector((math.cos(math.tau * i / sides) * rx * g,
                                                  math.sin(math.tau * i / sides) * ry * g, z)))
              for i in range(sides)] for z, g in ((-height / 2, 1.0), (0.0, out), (height / 2, 1.0))]
    k.m._skin_rings(rings, mat)


def _slab(k, points, across, thickness, mat):
    """A flat piece cut to an outline, `thickness` thick along `across`: a feather, a leaf."""
    n = Vector(across).normalized() * (thickness / 2)
    front = [k.m.bm.verts.new(Vector(p) + n) for p in points]
    back = [k.m.bm.verts.new(Vector(p) - n) for p in points]
    k.m.bm.faces.new(front)
    k.m.bm.faces.new(list(reversed(back)))
    for i in range(len(points)):
        j = (i + 1) % len(points)
        k.m.bm.faces.new([front[j], front[i], back[i], back[j]])
    k.m._tag(front + back, mat)


# ---------------------------------------------------------------- the locust


def locust(m):
    """A locust standing up like a beggar at a door, stooped under one great smooth hood of dry straw that sweeps back
    over its shoulders, the small face deep in its shade. Before it two rust forearms folded, behind it a striped belly
    dragging, and a long crooked spear held out to the side. Three big calm masses: it has to read from across a field."""
    k = _kit(m, 0.24)
    k.joints["hips"] = Vector((0.0, -0.06, 0.9))
    # ---- legs: a locust's, the knee forward, the hock back, a clawed foot; plain, darker than what they carry
    for side, s in (("l", -1.0), ("r", 1.0)):
        hip = _side(0.18, -0.06, 0.9, s)
        knee = _side(0.3, 0.24, 0.6, s)
        hock = _side(0.31, -0.15, 0.3, s)
        foot = _side(0.33, 0.08, 0.06, s)
        k.joints["hip_" + side] = hip
        k.joints["knee_" + side] = knee
        k.joints["hock_" + side] = hock
        k.part("thigh_" + side)
        k.stub(hip, knee, 0.16, 0.095, SHELL, sides=7, bulge=1.3)
        k.part("shin_" + side)
        k.lump((0.1, 0.11, 0.1), knee, SHELL, sides=7)
        k.stub(knee, hock, 0.085, 0.07, DARK)
        k.part("foot_" + side)
        k.stub(hock, foot, 0.078, 0.064, SHELL, sides=6)
        k.lump((0.1, 0.13, 0.065), foot + Vector((0, 0.04, 0.0)), DARK, sides=7)
        for dx, dy in ((-0.08, 0.21), (0.08, 0.21), (0.0, -0.11)):
            m.limb(foot + Vector((dx * 0.4, dy * 0.3, 0.02)), foot + Vector((dx * 1.2, dy, -0.04)), 0.062, 0.0,
                   mat=DARK, segments=6)
    # ---- the striped belly behind, hanging: four broad rings
    k.joints["belly"] = Vector((0.0, -0.16, 0.95))
    k.part("belly")
    spine = [((0.0, -0.22, 0.93), 0.25), ((0.0, -0.46, 0.75), 0.285), ((0.0, -0.69, 0.56), 0.235),
             ((0.0, -0.87, 0.43), 0.165)]
    for n, (c, r) in enumerate(spine):
        k.rock((r, r * 0.9, r * 0.86), c, STRAW if n % 2 == 0 else SHELL, seed=40 + n, cuts=2, rough=0.015,
               rot=(38, 0, 0))
    m.limb((0.0, -0.92, 0.41), (0.0, -1.14, 0.3), 0.105, 0.0, mat=DARK, segments=7)
    # ---- the body, stooped forward, all of it in the shade of the hood and the arms
    k.part("torso")
    k.rock((0.24, 0.22, 0.2), (0.0, -0.04, 1.0), DARK, seed=3, cuts=2, detail=1)
    k.rock((0.31, 0.28, 0.3), (0.0, 0.0, 1.27), DARK, seed=5, cuts=3, rot=(-22, 0, 0))
    _ring(k, (0.0, -0.02, 0.98), 0.27, 0.25, 0.1, SACK, sides=10)  # a twine round the middle
    # ---- the wing cases, one long leaf each, carrying the line of the hood on down its back
    for side, s in (("l", -1.0), ("r", 1.0)):
        root = _side(0.16, -0.3, 1.46, s)
        k.joints["wing_" + side] = root
        k.part("wing_" + side)
        rows = []
        for out, back, z, half in ((0.15, -0.3, 1.5, 0.12), (0.23, -0.53, 1.36, 0.23), (0.27, -0.73, 1.15, 0.22),
                                   (0.28, -0.88, 0.94, 0.14), (0.27, -0.99, 0.74, 0.015)):
            rows.append([_side(out - half * 0.55, back + half * 0.25, z + half * 0.55, s),
                         _side(out + 0.03, back - 0.05, z, s),
                         _side(out + half * 0.3, back + half * 0.2, z - half * 0.9, s)])
        _plate(k, rows, WING, 0.055)
    # ---- the head: small, low and forward
    k.joints["neck"] = Vector((0.0, 0.02, 1.45))
    k.part("head")
    head = Vector((0.0, 0.26, 1.57))
    k.stub((0.0, 0.02, 1.4), head, 0.13, 0.12, DARK)
    k.rock((0.155, 0.14, 0.19), head, SACK, seed=9, cuts=3, rough=0.02)  # the long face
    k.rock((0.105, 0.095, 0.12), head + Vector((0, 0.07, -0.14)), SHELL, seed=11, cuts=2, detail=1)  # muzzle
    for s in (-1.0, 1.0):
        eye = head + _side(0.095, 0.115, 0.03, s)
        k.lump((0.09, 0.07, 0.095), eye + Vector((0, -0.035, 0)), DARK, sides=7)  # socket
        k.stud(eye + Vector((s * 0.006, 0.03, -0.01)), 0.062, 0.066, 0.04, EYE, sides=7)
        k.stud(eye + Vector((-s * 0.004, 0.072, -0.016)), 0.015, 0.034, 0.012, DARK, sides=6)
        k.lump((0.1, 0.07, 0.042), eye + Vector((-s * 0.012, 0.035, 0.055)), DARK, rot=(0, -s * 27, 0), sides=6)
        m.limb(head + _side(0.075, 0.12, -0.18, s), head + _side(0.015, 0.2, -0.32, s), 0.055, 0.006, mat=DARK,
               segments=6)  # jaws
    # ---- the hood: one great smooth mass from the brow back over the shoulders to a point
    k.part("hood")
    k.joints["hood"] = head.copy()
    # (y, half width, top, lower edge) from the rim at the brow back to the point
    shape = ((0.53, 0.25, 1.92, 1.56), (0.4, 0.37, 2.1, 1.32), (0.17, 0.49, 2.22, 1.22), (-0.1, 0.57, 2.15, 1.22),
             (-0.36, 0.49, 1.97, 1.3), (-0.62, 0.3, 1.76, 1.4), (-0.88, 0.025, 1.52, 1.49))

    def hood_at(u, v):
        x = v * (len(shape) - 1)
        i = min(int(x), len(shape) - 2)
        f = x - i
        y, rx, top, low = (a + (b - a) * f for a, b in zip(shape[i], shape[i + 1]))
        a = math.pi * (u + 1.0) / 2
        rise = math.sin(a)
        # The brow juts out over the face; the sides of the rim hang back.
        fold = 1.0 + 0.075 * math.cos(6.0 * a) * min(1.0, v * 2.5)  # the cloth hangs in soft folds
        return Vector((-math.cos(a) * rx * fold, y - 0.14 * (1.0 - rise) * max(0.0, 1.0 - v * 4.0),
                       low + (top - low) * max(0.0, rise) ** 0.66 * (1.0 + (fold - 1.0) * 0.6)))

    m.surface(hood_at, 18, 12, 0.075, mat=STRAW)
    k.tube([hood_at(u / 4.0, 0.0) + Vector((0, 0.01, 0)) for u in range(-4, 5)], 0.055, SACK, sides=6)  # the rim
    for u, v, dx in ((0.3, 0.62, 0.12), (-0.45, 0.45, -0.16)):  # two broken shafts left stuck in it
        p = hood_at(u, v)
        tip = p + Vector((dx, -0.16, 0.34))
        m.limb(p, tip, 0.026, 0.02, mat=DARK, segments=5)
        m.limb(tip - Vector((0.0, -0.03, 0.06)), tip + Vector((0.0, -0.01, 0.04)), 0.062, 0.0, mat=DARK, segments=5)
    # the dark inside it, behind the face
    k.rock((0.27, 0.09, 0.25), (0.0, 0.1, 1.62), DARK, seed=15, cuts=1, detail=1)
    # ---- feelers: two long curves from under the brim, up and back over everything
    for side, s in (("l", -1.0), ("r", 1.0)):
        root = head + _side(0.07, 0.15, 0.14, s)
        k.joints["feeler_" + side] = root
        k.part("feeler_" + side)
        path = [root] + [_side(x, y, z, s) for x, y, z in ((0.12, 0.58, 1.98), (0.2, 0.47, 2.3), (0.3, 0.2, 2.52),
                                                           (0.41, -0.14, 2.66), (0.52, -0.52, 2.72))]
        for i, (a, b) in enumerate(zip(path, path[1:])):
            m.limb(a, b, 0.046 - 0.0065 * i, 0.046 - 0.0065 * (i + 1), mat=SHELL, segments=6)
    # ---- the two great forearms, folded before it: rust, swelling to the wrist
    for side, s, fist, elbow in (("l", -1.0, (0.1, 0.5, 1.12), (-0.56, 0.16, 1.03)),
                                 ("r", 1.0, (-0.08, 0.48, 1.3), (0.57, 0.15, 1.1))):
        shoulder = _side(0.32, 0.0, 1.36, s)
        fist, elbow = Vector(fist), Vector(elbow)
        k.joints["shoulder_" + side] = shoulder
        k.joints["elbow_" + side] = elbow
        k.part("arm_" + side)
        k.rock((0.155, 0.155, 0.14), shoulder, SHELL, seed=13 + int(s), cuts=3)
        k.stub(shoulder, elbow, 0.1, 0.095, DARK)
        k.part("fore_" + side)
        k.lump((0.13, 0.13, 0.13), elbow, RUST, sides=8)
        k.stub(elbow, fist, 0.115, 0.16, RUST, sides=8, bulge=1.18)
        _band(k, elbow, fist, 0.68, 0.182, SACK, 0.16, 8)  # one broad wrapping of old sacking
        k.lump((0.125, 0.13, 0.115), fist + Vector((-s * 0.02, 0.02, 0)), RUST, sides=8)
        for dz in (-0.06, 0.045):
            a = fist + Vector((-s * 0.11, 0.05, dz))
            m.limb(a, a + Vector((-s * 0.11, -0.01, -0.04)), 0.052, 0.0, mat=DARK, segments=6)
    # ---- the small arms under them, and the spear held out to the side
    for side, s, hand, elbow in (("l", -1.0, (-0.5, 0.26, 0.74), (-0.45, -0.02, 0.86)),
                                 ("r", 1.0, (0.8, 0.2, 0.92), (0.57, -0.06, 0.9))):
        shoulder = _side(0.23, 0.02, 1.05, s)
        hand, elbow = Vector(hand), Vector(elbow)
        k.joints["sshoulder_" + side] = shoulder
        k.joints["selbow_" + side] = elbow
        k.part("sarm_" + side)
        k.stub(shoulder, elbow, 0.072, 0.062, DARK)
        k.part("sfore_" + side)
        k.lump((0.075, 0.075, 0.075), elbow, SHELL, sides=6)
        k.stub(elbow, hand, 0.062, 0.082, RUST)
        k.lump((0.086, 0.092, 0.084), hand, DARK, sides=7)
        if s < 0:
            for dx in (-0.05, 0.05):
                m.limb(hand + Vector((dx, 0.04, 0.0)), hand + Vector((dx * 1.5, 0.13, -0.11)), 0.042, 0.0, mat=DARK,
                       segments=6)
    hand = Vector((0.8, 0.2, 0.92))
    d = Vector((0.34, 0.18, 0.92)).normalized()
    k.joints["spear"] = hand
    k.part("spear")
    pole = [hand - d * 0.92, hand - d * 0.45 + Vector((0.05, 0.0, 0.0)), hand + d * 0.05,
            hand + d * 0.55 + Vector((-0.08, 0.02, 0.0)), hand + d * 1.02 + Vector((0.05, -0.03, 0.0)),
            hand + d * 1.38]
    k.tube(pole, 0.052, SACK, sides=6)
    top = pole[-1]
    _band(k, top - d * 0.2, top + d * 0.2, 0.34, 0.088, DARK, 0.13, 6)
    # the head: the point of a scythe, broken off and lashed on
    side_of = Vector((1.0, -0.1, -0.2)).normalized()
    m.limb(top - d * 0.02, top + d * 0.2, 0.06, 0.11, mat=IRON, segments=6)
    m.limb(top + d * 0.2, top + d * 0.58, 0.11, 0.0, mat=IRON, segments=6)
    k.horn([top + d * 0.14, top + d * 0.1 + side_of * 0.2, top - d * 0.06 + side_of * 0.25], 0.07, mat=IRON)
    m.limb(hand - d * 0.92, hand - d * 1.02, 0.052, 0.0, mat=IRON, segments=6)
    k.close()
