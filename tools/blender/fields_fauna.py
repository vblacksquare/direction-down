"""The fauna of the Barren Fields (mods/core/fields_fauna.gd): the hungry locust and the ill cockerel, built by
build_models.py.

Both came out of what the settlers left: the locust for a harvest that never came, with a grain sack over its head, the
cockerel out of the yard, grown tall and wearing the yard's iron. Big rounded masses, a face with a mood and a few dull
colours: rust and dry straw, slate feathers, old iron, and one light in the eyes. Red is left to what attacks.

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
SLATE = "fields_slate"
HIDE = "fields_hide"
COMB = "fields_comb"
HORN = "fields_horn"
SHANK = "fields_shank"
IRON = "fields_iron"
RUST = "fields_rust"

# Linear RGB and emission, added to build_models.MATERIALS.
MATERIALS = {
    SHELL: ((0.34, 0.085, 0.022), 0.0),
    STRAW: ((0.66, 0.4, 0.1), 0.0),
    SACK: ((0.34, 0.17, 0.045), 0.0),
    WING: ((0.4, 0.17, 0.045), 0.0),
    DARK: ((0.045, 0.028, 0.024), 0.0),
    EYE: ((1.0, 0.56, 0.05), 1.15),
    SLATE: ((0.085, 0.088, 0.095), 0.0),
    HIDE: ((0.33, 0.19, 0.095), 0.0),
    COMB: ((0.22, 0.04, 0.02), 0.0),
    HORN: ((0.6, 0.33, 0.04), 0.0),
    SHANK: ((0.23, 0.14, 0.05), 0.0),
    IRON: ((0.19, 0.13, 0.09), 0.0),
    RUST: ((0.2, 0.085, 0.04), 0.0),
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
    """A flat piece cut to an outline, `thickness` thick along `across`: a comb, a feather."""
    n = Vector(across).normalized() * (thickness / 2)
    front = [k.m.bm.verts.new(Vector(p) + n) for p in points]
    back = [k.m.bm.verts.new(Vector(p) - n) for p in points]
    k.m.bm.faces.new(front)
    k.m.bm.faces.new(list(reversed(back)))
    for i in range(len(points)):
        j = (i + 1) % len(points)
        k.m.bm.faces.new([front[j], front[i], back[i], back[j]])
    k.m._tag(front + back, mat)


def _hoop(k, centre, across, up, radius, thick, mat, sides=12, round_sides=6):
    """A closed ring in the plane of `across` and `up`: the rim of a wheel."""
    c, a, b = Vector(centre), Vector(across).normalized(), Vector(up).normalized()
    n = a.cross(b)
    rings = []
    for i in range(sides):
        t = math.tau * i / sides
        out = a * math.cos(t) + b * math.sin(t)
        rings.append([k.m.bm.verts.new(c + out * (radius + math.cos(math.tau * j / round_sides) * thick)
                                       + n * (math.sin(math.tau * j / round_sides) * thick))
                      for j in range(round_sides)])
    for i in range(sides):
        for j in range(round_sides):
            i2, j2 = (i + 1) % sides, (j + 1) % round_sides
            k.m.bm.faces.new([rings[i][j], rings[i2][j], rings[i2][j2], rings[i][j2]])
    k.m._tag([v for ring in rings for v in ring], mat)


# ---------------------------------------------------------------- the locust


def locust(m):
    """A locust standing up like a beggar at a door: a sack for a hood, two great wrapped forearms folded before it, two
    small arms below them, one with a crooked spear, and a striped belly dragging behind."""
    k = _kit(m, 0.2)
    k.joints["hips"] = Vector((0.0, -0.06, 0.9))
    # ---- legs: a locust's, the knee forward, the hock back, a clawed foot
    for side, s in (("l", -1.0), ("r", 1.0)):
        hip = _side(0.17, -0.06, 0.9, s)
        knee = _side(0.3, 0.24, 0.6, s)
        hock = _side(0.31, -0.15, 0.3, s)
        foot = _side(0.33, 0.08, 0.06, s)
        k.joints["hip_" + side] = hip
        k.joints["knee_" + side] = knee
        k.joints["hock_" + side] = hock
        k.part("thigh_" + side)
        k.stub(hip, knee, 0.135, 0.085, SHELL, sides=6, bulge=1.35)
        k.lump((0.09, 0.1, 0.09), knee + Vector((0, 0.02, 0)), STRAW, sides=6)
        k.part("shin_" + side)
        k.stub(knee, hock, 0.075, 0.062, DARK)
        _band(k, knee, hock, 0.55, 0.095, STRAW, 0.09)
        for t in (0.8,):  # a thorn down the back of the shin
            p = knee.lerp(hock, t) + Vector((s * 0.05, -0.02, 0.0))
            m.limb(p, p + Vector((s * 0.09, -0.07, 0.03)), 0.03, 0.0, mat=STRAW, segments=6)
        k.part("foot_" + side)
        k.stub(hock, foot, 0.066, 0.055, SHELL, sides=6)
        k.lump((0.085, 0.11, 0.055), foot + Vector((0, 0.04, 0.0)), DARK, sides=6)
        for dx, dy in ((-0.07, 0.2), (0.07, 0.2), (0.0, -0.09)):
            m.limb(foot + Vector((dx * 0.4, dy * 0.3, 0.02)), foot + Vector((dx * 1.2, dy, -0.04)), 0.052, 0.0,
                   mat=STRAW, segments=6)
    # ---- the striped belly behind, hanging
    k.joints["belly"] = Vector((0.0, -0.16, 0.95))
    k.part("belly")
    spine = [((0.0, -0.2, 0.93), 0.215), ((0.0, -0.37, 0.8), 0.24), ((0.0, -0.53, 0.65), 0.215),
             ((0.0, -0.68, 0.52), 0.175), ((0.0, -0.81, 0.43), 0.125)]
    for n, (c, r) in enumerate(spine):
        k.rock((r, r * 0.92, r * 0.88), c, STRAW if n % 2 == 0 else SHELL, seed=40 + n, cuts=2, rough=0.03,
               rot=(38, 0, 0))
    m.limb((0.0, -0.84, 0.42), (0.0, -1.03, 0.33), 0.085, 0.0, mat=DARK, segments=6)
    # ---- chest and waist
    k.part("torso")
    k.rock((0.25, 0.22, 0.2), (0.0, -0.03, 1.0), DARK, seed=3, cuts=2, detail=1)  # waist
    k.rock((0.33, 0.27, 0.3), (0.0, -0.02, 1.27), SHELL, seed=5, cuts=4)
    for z, y, rx in ((1.19, 0.215, 0.17), (1.05, 0.19, 0.145)):  # the plates of its front
        k.lump((rx, 0.07, 0.072), (0.0, y, z), STRAW, sides=7)
    _ring(k, (0.0, -0.01, 0.94), 0.255, 0.23, 0.07, SACK, sides=10)  # a twine round the middle
    k.tube([(0.11, 0.26, 0.92), (0.13, 0.29, 0.8), (0.11, 0.28, 0.69)], 0.034, SACK, sides=6)
    # ---- wing cases, folded down its back
    for side, s in (("l", -1.0), ("r", 1.0)):
        root = _side(0.14, -0.23, 1.46, s)
        k.joints["wing_" + side] = root
        k.part("wing_" + side)
        rows = []
        for v, (out, back, z, half) in enumerate(((0.14, -0.23, 1.46, 0.06), (0.27, -0.42, 1.34, 0.15),
                                                  (0.35, -0.6, 1.15, 0.17), (0.39, -0.76, 0.94, 0.12),
                                                  (0.4, -0.9, 0.76, 0.02))):
            rows.append([_side(out - half * 0.45, back + half * 0.25, z - half * 0.8, s),
                         _side(out + 0.035, back - 0.03, z, s),
                         _side(out + half * 0.35, back + half * 0.15, z + half * 0.85, s)])
        _plate(k, rows, WING, 0.04)
        k.tube([rows[0][1], rows[2][1] + Vector((s * 0.04, 0, 0)), rows[4][1]], 0.038, SHELL, sides=6)
    # ---- the head, deep in the hood
    k.joints["neck"] = Vector((0.0, 0.0, 1.47))
    k.part("head")
    head = Vector((0.0, 0.17, 1.62))
    k.stub((0.0, 0.0, 1.43), head, 0.13, 0.12, DARK)
    k.rock((0.175, 0.16, 0.19), head, STRAW, seed=9, cuts=3, rough=0.03)  # the long face
    k.rock((0.13, 0.11, 0.14), head + Vector((0, 0.075, -0.13)), SHELL, seed=11, cuts=2, detail=1)  # muzzle
    for s in (-1.0, 1.0):
        eye = head + _side(0.125, 0.12, 0.035, s)
        k.lump((0.1, 0.085, 0.115), eye + Vector((0, -0.035, 0)), DARK, sides=6)  # socket
        k.stud(eye + Vector((s * 0.008, 0.045, -0.015)), 0.066, 0.072, 0.04, EYE, sides=6)
        k.stud(eye + Vector((-s * 0.002, 0.09, -0.02)), 0.016, 0.038, 0.012, DARK, sides=6)
        k.lump((0.11, 0.075, 0.048), eye + Vector((-s * 0.012, 0.04, 0.058)), SHELL, rot=(0, -s * 27, 0), sides=6)
        # jaws: two hooked plates that meet under the face
        m.limb(head + _side(0.09, 0.13, -0.17, s), head + _side(0.02, 0.22, -0.32, s), 0.058, 0.006, mat=DARK,
               segments=6)
        k.tube([head + _side(0.13, 0.1, -0.13, s), head + _side(0.18, 0.18, -0.26, s),
                head + _side(0.15, 0.22, -0.34, s)], 0.028, STRAW, sides=6)  # palps
    # ---- the hood: a sack with one corner sticking out behind
    k.part("hood")
    k.joints["hood"] = head.copy()
    rows = []
    # From the rim back to the corner of the sack, which stands up behind: (y, half width, top, lower edge, crease)
    for y, rx, top, low, crease in ((0.31, 0.3, 1.93, 1.49, 0.0), (0.17, 0.36, 2.0, 1.42, 0.025),
                                    (-0.03, 0.34, 1.95, 1.36, -0.02), (-0.23, 0.26, 1.93, 1.44, 0.03),
                                    (-0.5, 0.045, 2.09, 1.96, 0.0)):
        row = []
        for i in range(9):
            a = math.pi * i / 8
            edge = 0.035 * (i % 2) if y > 0.3 else 0.0  # a ragged rim
            fold = crease * (1 if i % 2 else -1) * (0 if i in (0, 8) else 1)
            row.append((-math.cos(a) * (rx + fold), y - edge,
                        low + (top - low) * math.sin(a) ** 0.62 - edge * 0.6 + fold * 0.6))
        rows.append(row)
    _plate(k, rows, SACK, 0.055)
    k.tube([Vector(p) + Vector((0, 0.012, 0)) for p in rows[0][::2]], 0.046, SACK, sides=6)  # its hem
    # a patch sewn on it, so it is seen to be a sack
    _plate(k, [[(0.11, 0.11, 2.0), (0.27, 0.09, 1.9)], [(0.1, -0.06, 1.975), (0.265, -0.08, 1.86)]], WING, 0.035)
    for x, y, z, dx in ((0.17, -0.02, 1.93, 0.14), (-0.23, -0.13, 1.83, -0.17)):
        m.limb((x, y, z - 0.05), (x + dx * 0.7, y - 0.09, z + 0.19), 0.018, 0.006, mat=STRAW, segments=6)  # straw stuck in it
    # ---- feelers out from under the hem, one of them broken
    for side, s, path in (("l", -1.0, ((0.09, 0.46, 1.95), (0.2, 0.36, 2.17), (0.36, 0.06, 2.24), (0.52, -0.3, 2.16))),
                          ("r", 1.0, ((0.1, 0.48, 1.97), (0.19, 0.5, 2.18), (0.37, 0.53, 2.12)))):
        root = head + _side(0.06, 0.13, 0.16, s)
        k.joints["feeler_" + side] = root
        k.part("feeler_" + side)
        k.tube([root] + [_side(x, y, z, s) for x, y, z in path], 0.034, DARK, sides=6)
    # ---- the two great forearms, folded before it
    for side, s, fist, elbow in (("l", -1.0, (0.09, 0.45, 1.17), (-0.54, 0.15, 1.06)),
                                 ("r", 1.0, (-0.07, 0.43, 1.335), (0.54, 0.14, 1.13))):
        shoulder = _side(0.31, 0.0, 1.4, s)
        fist, elbow = Vector(fist), Vector(elbow)
        k.joints["shoulder_" + side] = shoulder
        k.joints["elbow_" + side] = elbow
        k.part("arm_" + side)
        k.rock((0.16, 0.16, 0.145), shoulder + Vector((s * 0.02, 0, 0.02)), SHELL, seed=13 + int(s), cuts=3)
        k.stub(shoulder, elbow, 0.092, 0.08, DARK)
        k.part("fore_" + side)
        k.lump((0.11, 0.11, 0.11), elbow, SHELL, sides=7)
        k.stub(elbow, fist, 0.092, 0.128, SHELL, sides=6, bulge=1.15)
        for t, r in ((0.5, 0.14), (0.75, 0.15)):  # wrapped in old sacking
            _band(k, elbow, fist, t, r, STRAW, 0.11, 6)
        k.lump((0.105, 0.11, 0.095), fist + Vector((-s * 0.03, 0.02, 0)), SHELL, sides=7)
        for dz in (-0.055, 0.04):
            a = fist + Vector((-s * 0.1, 0.05, dz))
            m.limb(a, a + Vector((-s * 0.11, -0.01, -0.04)), 0.045, 0.0, mat=DARK, segments=6)
        m.limb(elbow + Vector((s * 0.02, -0.02, -0.04)), elbow + Vector((s * 0.15, -0.16, -0.1)), 0.05, 0.0,
               mat=STRAW, segments=6)  # the spur of its elbow
    # ---- the small arms under them, and the spear
    for side, s, hand, elbow in (("l", -1.0, (-0.5, 0.26, 0.74), (-0.45, -0.02, 0.86)),
                                 ("r", 1.0, (0.58, 0.28, 0.9), (0.5, -0.03, 0.83))):
        shoulder = _side(0.22, 0.02, 1.05, s)
        hand, elbow = Vector(hand), Vector(elbow)
        k.joints["sshoulder_" + side] = shoulder
        k.joints["selbow_" + side] = elbow
        k.part("sarm_" + side)
        k.stub(shoulder, elbow, 0.062, 0.052, DARK)
        k.part("sfore_" + side)
        k.lump((0.065, 0.065, 0.065), elbow, STRAW, sides=6)
        k.stub(elbow, hand, 0.052, 0.068, SHELL)
        _band(k, elbow, hand, 0.62, 0.082, STRAW, 0.075)
        k.lump((0.072, 0.078, 0.07), hand, DARK, sides=7)
        if s < 0:
            for dx in (-0.045, 0.045):
                m.limb(hand + Vector((dx, 0.04, 0.0)), hand + Vector((dx * 1.5, 0.12, -0.1)), 0.033, 0.0, mat=STRAW,
                       segments=6)
    hand = Vector((0.6, 0.3, 0.9))
    d = Vector((0.1, 0.24, 1.0)).normalized()
    k.joints["spear"] = hand
    k.part("spear")
    pole = [hand - d * 0.86, hand - d * 0.45 + Vector((0.025, 0.0, 0.0)), hand + d * 0.05,
            hand + d * 0.55 + Vector((-0.045, 0.02, 0.0)), hand + d * 0.95 + Vector((0.03, -0.02, 0.0)),
            hand + d * 1.22]
    k.tube(pole, 0.042, DARK, sides=6)
    top = pole[-1]
    for t in (-0.1, -0.02):
        _band(k, top - d * 0.2, top + d * 0.2, 0.5 + t * 2.0, 0.066, STRAW, 0.05, 6)
    # the head: the point of a scythe, broken off and lashed on
    side_of = Vector((1.0, -0.1, -0.05)).normalized()
    m.limb(top - d * 0.02, top + d * 0.2, 0.05, 0.085, mat=IRON, segments=6)
    m.limb(top + d * 0.2, top + d * 0.52, 0.085, 0.0, mat=IRON, segments=6)
    k.horn([top + d * 0.14, top + d * 0.1 + side_of * 0.16, top - d * 0.04 + side_of * 0.21], 0.055, mat=RUST)
    m.limb(hand - d * 0.86, hand - d * 0.96, 0.045, 0.0, mat=IRON, segments=6)
    k.close()


# ---------------------------------------------------------------- the cockerel


def cockerel(m):
    """A cockerel grown as tall as a man and lean as a fence post: a great ragged comb, one round mad eye larger than the
    other, a harrow's tines on its shoulder, a wheel's hub for a shield, a baling hook, and claws."""
    k = _kit(m, 0.2)
    m.sharp_angle = 68.0  # its thin pieces are many: fewer hard edges, far fewer vertices
    k.joints["hips"] = Vector((0.0, -0.04, 1.08))
    # ---- legs: a bird's, great clawed feet
    for side, s in (("l", -1.0), ("r", 1.0)):
        hip = _side(0.19, -0.05, 1.04, s)
        knee = _side(0.33, 0.22, 0.73, s)
        hock = _side(0.33, -0.16, 0.4, s)
        foot = _side(0.36, 0.04, 0.09, s)
        k.joints["hip_" + side] = hip
        k.joints["knee_" + side] = knee
        k.joints["hock_" + side] = hock
        k.part("thigh_" + side)
        k.stub(hip, knee, 0.135, 0.09, HIDE, sides=7, bulge=1.3)
        _band(k, hip, knee, 0.68, 0.125, DARK, 0.09)
        k.part("shin_" + side)
        k.lump((0.092, 0.1, 0.092), knee, HIDE, sides=6)
        k.stub(knee, hock, 0.082, 0.06, DARK)
        for t, dz in ((0.3, -0.15),):  # feathers over the shank
            p = knee.lerp(hock, t)
            m.limb(p, p + Vector((s * 0.06, -0.12, dz)), 0.075, 0.0, mat=SLATE, segments=6)
        k.part("foot_" + side)
        k.stub(hock, foot, 0.07, 0.064, SHANK, sides=6)
        for dx, dy, long in ((-0.17, 0.25, 1.0), (0.015 * s, 0.34, 1.0), (0.19, 0.22, 1.0), (-0.03 * s, -0.2, 0.8)):
            tip = foot + Vector((dx * long, dy * long, -0.035))
            m.limb(foot + Vector((0, 0, -0.01)), tip, 0.064, 0.042, mat=SHANK, segments=6)
            flat = Vector((dx, dy, 0.0)).normalized()
            m.limb(tip - flat * 0.02 + Vector((0, 0, 0.012)), tip + flat * 0.13 + Vector((0, 0, -0.05)), 0.047, 0.0,
                   mat=DARK, segments=6)
        if s > 0:  # the spur
            m.limb(hock.lerp(foot, 0.55), hock.lerp(foot, 0.55) + Vector((0.08, -0.22, 0.04)), 0.045, 0.0, mat=DARK,
                   segments=6)
    # ---- the hips: a belt and ragged sacking
    k.part("pelvis")
    k.rock((0.23, 0.18, 0.16), (0.0, -0.04, 1.1), DARK, seed=2, cuts=2, detail=1)
    _ring(k, (0.0, -0.035, 1.17), 0.235, 0.19, 0.085, DARK, sides=8)
    k.lump((0.075, 0.035, 0.065), (0.0, 0.19, 1.17), IRON, sides=6)
    k.joints["flap"] = Vector((0.0, 0.14, 1.14))
    k.part("flap")
    _plate(k, [[(-0.19, 0.18, 1.13), (0.0, 0.205, 1.14), (0.19, 0.18, 1.13)],
               [(-0.17, 0.22, 0.92), (0.0, 0.245, 0.93), (0.17, 0.22, 0.91)],
               [(-0.15, 0.23, 0.68), (0.02, 0.25, 0.82), (0.13, 0.23, 0.62)]], DARK, 0.04)
    k.joints["tail"] = Vector((0.0, -0.2, 1.13))
    k.part("tail")
    _plate(k, [[(-0.2, -0.2, 1.14), (0.0, -0.23, 1.15), (0.2, -0.2, 1.14)],
               [(-0.19, -0.27, 0.92), (0.0, -0.3, 0.93), (0.19, -0.27, 0.91)],
               [(-0.17, -0.3, 0.66), (-0.02, -0.33, 0.8), (0.18, -0.3, 0.6)]], DARK, 0.04)
    for x, rise, reach, mat in ((0.0, 0.3, -0.72, SLATE), (-0.09, 0.08, -0.74, DARK), (0.09, -0.1, -0.66, SLATE)):
        _slab(k, [(x * 0.3, -0.18, 1.1), (x, -0.4, 1.24 + rise * 0.8), (x * 1.6, reach + 0.12, 1.2 + rise),
                  (x * 2.3, reach - 0.14, 0.9 + rise * 0.6), (x * 1.6, reach + 0.07, 1.02 + rise * 0.7),
                  (x, -0.4, 1.06 + rise * 0.4)], (1.0, 0.0, 0.0), 0.06, mat)
    # ---- the chest
    k.part("torso")
    k.rock((0.19, 0.155, 0.19), (0.0, -0.015, 1.27), HIDE, seed=4, cuts=2)  # a starved belly
    k.rock((0.33, 0.235, 0.25), (0.0, 0.0, 1.55), HIDE, seed=6, cuts=4)
    for s in (-1.0, 1.0):
        k.rock((0.16, 0.085, 0.11), (s * 0.13, 0.19, 1.56), HIDE, seed=8 + int(s), cuts=2, rot=(0, s * 12, 0), detail=1)
    k.rock((0.36, 0.25, 0.165), (0.0, -0.055, 1.72), SLATE, seed=10, cuts=3)  # the mantle of feathers
    for x, y, z, dx, dy in ((-0.17, 0.17, 1.66, -0.02, 0.06), (0.04, 0.2, 1.68, 0.01, 0.07),
                            (-0.18, -0.24, 1.7, -0.05, -0.12), (0.18, -0.24, 1.7, 0.05, -0.12)):
        m.limb((x, y - dy * 0.3, z + 0.04), (x + dx, y + dy, z - 0.2), 0.09, 0.0, mat=SLATE, segments=6)
    k.tube([(-0.3, 0.1, 1.76), (-0.13, 0.245, 1.6), (0.07, 0.255, 1.45), (0.21, 0.15, 1.3)], 0.052, DARK, sides=6)
    k.lump((0.07, 0.035, 0.07), (-0.03, 0.29, 1.525), IRON, rot=(0, 40, 0), sides=6)
    # ---- neck and head, thrust forward
    k.joints["neck"] = Vector((0.0, 0.02, 1.74))
    k.part("neck")
    head = Vector((0.0, 0.29, 2.06))
    k.stub((0.0, 0.0, 1.72), (0.0, 0.17, 1.94), 0.14, 0.11, SLATE, sides=6)
    k.stub((0.0, 0.14, 1.91), head, 0.11, 0.095, SLATE, sides=6)
    for a, z, y, drop in ((0.0, 1.87, 0.18, 0.19), (1.2, 1.87, 0.12, 0.18), (-1.2, 1.87, 0.12, 0.18),
                          (math.pi, 1.9, 0.0, 0.22)):  # hackles
        root = Vector((math.sin(a) * 0.09, y + math.cos(a) * 0.04, z + 0.03))
        m.limb(root, root + Vector((math.sin(a) * 0.14, math.cos(a) * 0.1, -drop)), 0.075, 0.0, mat=SLATE, segments=6)
    k.joints["head"] = head.copy()
    k.part("head")
    k.rock((0.155, 0.17, 0.145), head, SLATE, seed=12, cuts=2, rough=0.03)
    # the beak: long and hooked, the lower half hanging on its own bone
    for s in (-1.0, 1.0):
        big = 1.2 if s > 0 else 0.9  # one eye larger than the other: it is not well
        eye = head + _side(0.128, 0.075, 0.02, s)
        k.lump((0.062 * big, 0.062 * big, 0.064 * big), eye + Vector((-s * 0.008, -0.012, 0)), DARK, sides=6)
        face = Vector((s * 0.72, 0.7, 0.0)).normalized()
        turn = Vector((0.0, 1.0, 0.0)).rotation_difference(face).to_matrix()
        for r, out, deep, mat, sides in ((0.044, 0.048, 0.022, EYE, 7), (0.012, 0.072, 0.008, DARK, 4)):
            c = eye + face * out
            rings = [[m.bm.verts.new(c + turn @ Vector((math.cos(math.tau * i / sides) * r * big * g, y * deep,
                                                        math.sin(math.tau * i / sides) * r * big * g)))
                      for i in range(sides)] for g, y in ((0.8, -1.0), (1.0, 0.0), (0.62, 1.0))]
            m._skin_rings(rings, mat)
        # a heavy lid drawn down towards the beak
        k.lump((0.092, 0.075, 0.034), eye + Vector((s * 0.0, 0.042, 0.052 * big)), SLATE, rot=(0, -s * 30, -s * 40),
               sides=6)
    m.limb(head + Vector((0, 0.09, 0.015)), head + Vector((0, 0.33, -0.03)), 0.12, 0.078, mat=HORN, segments=6)
    m.limb(head + Vector((0, 0.31, -0.028)), head + Vector((0, 0.45, -0.09)), 0.08, 0.052, mat=HORN, segments=6)
    m.limb(head + Vector((0, 0.43, -0.075)), head + Vector((0, 0.45, -0.21)), 0.056, 0.0, mat=HORN, segments=6)
    k.joints["jaw"] = head + Vector((0, 0.09, -0.05))
    k.part("jaw")
    m.limb(head + Vector((0, 0.09, -0.075)), head + Vector((0, 0.37, -0.145)), 0.075, 0.008, mat=HORN, segments=6)
    for s in (-1.0, 1.0):  # wattles
        _slab(k, [head + _side(0.035, 0.09, -0.1, s), head + _side(0.05, 0.19, -0.17, s),
                  head + _side(0.065, 0.14, -0.33, s), head + _side(0.045, 0.03, -0.23, s)], (1.0, 0.0, 0.0), 0.055, COMB)
    k.joints["comb"] = head + Vector((0, 0, 0.11))
    k.part("comb")
    outline = [(0.19, 0.075), (0.27, 0.23), (0.14, 0.2), (0.12, 0.39), (0.01, 0.24), (-0.07, 0.42), (-0.11, 0.23),
               (-0.24, 0.32), (-0.19, 0.15), (-0.3, 0.14), (-0.17, 0.05), (-0.04, 0.1), (0.08, 0.1)]
    _slab(k, [head + Vector((0.0, y, z)) for y, z in outline], (1.0, 0.0, 0.0), 0.11, COMB)
    for s in (-1.0, 1.0):  # ragged ear feathers
        m.limb(head + _side(0.11, -0.02, 0.0, s), head + _side(0.23, -0.23, -0.08, s), 0.065, 0.0, mat=SLATE, segments=6)
    # ---- arms: long, bandaged, clawed
    for side, s, elbow, hand in (("r", 1.0, (0.62, -0.02, 1.33), (0.66, 0.24, 1.05)),
                                 ("l", -1.0, (-0.6, 0.04, 1.36), (-0.55, 0.36, 1.17))):
        shoulder = _side(0.37, -0.02, 1.7, s)
        elbow, hand = Vector(elbow), Vector(hand)
        k.joints["shoulder_" + side] = shoulder
        k.joints["elbow_" + side] = elbow
        k.part("arm_" + side)
        k.lump((0.11, 0.115, 0.11), shoulder, HIDE, sides=6)
        k.stub(shoulder, elbow, 0.098, 0.076, HIDE)
        _band(k, shoulder, elbow, 0.7, 0.105, DARK, 0.085)
        k.part("fore_" + side)
        k.lump((0.072, 0.072, 0.072), elbow, HIDE, sides=6)
        k.stub(elbow, hand, 0.08, 0.095, HIDE)
        for t, r in ((0.42, 0.115), (0.72, 0.122)):
            _band(k, elbow, hand, t, r, DARK, 0.12, 6)
        if s < 0:  # a loose end of the wrapping
            k.tube([elbow.lerp(hand, 0.6) + Vector((s * 0.085, 0, 0)), elbow.lerp(hand, 0.6) + Vector((s * 0.13, -0.04, -0.17)),
                    elbow.lerp(hand, 0.6) + Vector((s * 0.12, -0.03, -0.32))], 0.03, DARK, sides=6)
        k.lump((0.105, 0.11, 0.105), hand, DARK, sides=6)
        for dx, dz in ((-0.065, -0.03), (0.0, -0.06), (0.065, -0.03)):
            a = hand + Vector((dx, 0.06, dz))
            m.limb(a, a + Vector((dx * 0.4, 0.1, -0.13)), 0.042, 0.0, mat=DARK, segments=6)
    # ---- the harrow's tines on its right shoulder, a smaller plate on the other
    k.part("pauldron")
    shoulder = k.joints["shoulder_r"]
    k.joints["pauldron"] = shoulder
    k.rock((0.2, 0.2, 0.11), shoulder + Vector((0.06, 0, 0.09)), IRON, seed=21, cuts=4, rot=(0, 26, 0))
    k.rock((0.14, 0.17, 0.06), shoulder + Vector((0.14, 0, -0.02)), RUST, seed=23, cuts=3, rot=(0, 46, 0))
    for y, lean in ((0.12, 0.05), (-0.01, 0.0), (-0.14, -0.07)):
        a = shoulder + Vector((0.09, y, 0.17))
        m.limb(a, a + Vector((0.14, lean, 0.3)), 0.062, 0.0, mat=IRON, segments=6)
    k.part("arm_l")
    shoulder = k.joints["shoulder_l"]
    k.rock((0.14, 0.15, 0.08), shoulder + Vector((-0.04, 0, 0.09)), RUST, seed=25, cuts=4, rot=(0, -24, 0))
    for y in (0.0,):
        a = shoulder + Vector((-0.09, y, 0.12))
        m.limb(a, a + Vector((-0.11, y * 0.3, 0.13)), 0.05, 0.0, mat=IRON, segments=6)
    # ---- the shield: a wheel's hub and rim, spiked, boarded behind
    hand = k.joints["elbow_l"] * 0.0 + Vector((-0.55, 0.36, 1.17))
    at = hand + Vector((-0.03, 0.14, 0.04))
    k.joints["shield"] = hand
    k.part("shield")
    face = Vector((-0.28, 1.0, 0.0)).normalized()
    across = Vector((face.y, -face.x, 0.0))
    up = Vector((0.0, 0.0, 1.0))
    frame = Matrix((across, face, up)).transposed().to_4x4()

    def on(a, r, out=0.0):
        return at + frame.to_3x3() @ Vector((math.cos(a) * r, out, math.sin(a) * r))

    board = [[m.bm.verts.new(on(math.tau * i / 8, r, y)) for i in range(8)] for r, y in ((0.31, -0.03), (0.3, 0.015))]
    m._skin_rings(board, RUST)
    _hoop(k, on(0.0, 0.0, 0.025), across, up, 0.345, 0.047, IRON, sides=10)
    for i in range(4):  # spokes
        m.limb(on(math.tau * i / 4 + 0.5, 0.06, 0.04), on(math.tau * i / 4 + 0.5, 0.33, 0.035), 0.05, 0.034,
               mat=IRON, segments=6)
    for i in range(6):  # spikes round the rim
        a = math.tau * (i + 0.5) / 6
        m.limb(on(a, 0.37, 0.02), on(a, 0.53, 0.035), 0.055, 0.0, mat=IRON, segments=6)
    hub = [[m.bm.verts.new(on(math.tau * i / 7, r, y)) for i in range(7)] for r, y in
           ((0.11, 0.0), (0.1, 0.085), (0.05, 0.13))]
    m._skin_rings(hub, IRON)
    # ---- the hook: a long iron crook with a wrapped grip
    hand = Vector((0.66, 0.24, 1.05))
    d = Vector((0.36, 0.76, -0.54)).normalized()
    over = (Vector((0.0, 0.0, 1.0)) - d * d.z).normalized()
    k.joints["hook"] = hand
    k.part("hook")
    k.tube([hand - d * 0.34, hand + d * 0.2, hand + d * 0.72], 0.056, IRON, sides=6)
    for t in (-0.07, 0.1):
        _band(k, hand - d * 0.5, hand + d * 0.5, 0.5 + t, 0.076, DARK, 0.1, 6)
    end = hand + d * 0.72
    k.tube([end - d * 0.04, end + d * 0.13 + over * 0.07, end + d * 0.17 + over * 0.2, end + d * 0.12 + over * 0.31],
           0.068, IRON, sides=6)
    m.limb(end + d * 0.125 + over * 0.29, end + d * 0.0 + over * 0.45, 0.064, 0.0, mat=RUST, segments=6)
    butt = hand - d * 0.34
    k.lump((0.065, 0.065, 0.065), butt, RUST, sides=6)
    k.close()
