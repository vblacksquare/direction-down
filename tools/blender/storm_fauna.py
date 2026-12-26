"""The creatures of the Storm Roost (planet `storm_roost`), built by build_models.py: the storm moth.

Told in the same shapes as the rest of our fauna: thick rounded masses, a face with a mood and a few calm natural
colours: wet dark hide, pale weathered shell, grey-green glass for wings and one amber light for its eyes and staff.

Every part is tagged with the bone that moves it (army.Kit), and army.RIGS keeps the joints for storm_moth_anim.py.
"""

import math

from mathutils import Euler, Matrix, Vector

import army
from army import Kit, mottle

HIDE = "storm_hide"
SHELL = "storm_shell"
CLOTH = "storm_cloth"
WING = "storm_wing"
VEIN = "storm_vein"
PLATE = "storm_plate"
GLOW = "storm_glow"

# Linear RGB and emission.
MATERIALS = {
    HIDE: ((0.07, 0.045, 0.045), 0.0),
    SHELL: ((0.66, 0.47, 0.27), 0.0),
    CLOTH: ((0.14, 0.08, 0.055), 0.0),
    PLATE: ((0.25, 0.19, 0.14), 0.0),
    WING: ((0.47, 0.47, 0.39), 0.07),
    VEIN: ((0.075, 0.072, 0.09), 0.0),
    GLOW: ((1.0, 0.64, 0.09), 1.5),
}

# Where its feet hang in the rest pose: it flies, so they never stand.
STAFF_X = 0.92


def _sheet(m, point, nu, nv, thickness, mat, covered=False):
    """Thin curved sheet like Model.surface, its two faces really `thickness` apart: point(u, v) -> position for u in
    -1..1 across and v in 0..1 along. Faces that lie in one place fight each other and the ink line covers them.
    covered: the u = -1 edge is left open, something else hides it."""
    grid = [[Vector(point(-1 + 2 * i / nu, j / nv)) for i in range(nu + 1)] for j in range(nv + 1)]
    front, back = [], []
    for j in range(nv + 1):
        front.append([])
        back.append([])
        for i in range(nu + 1):
            du = grid[j][min(i + 1, nu)] - grid[j][max(i - 1, 0)]
            dv = grid[min(j + 1, nv)][i] - grid[max(j - 1, 0)][i]
            n = du.cross(dv).normalized() * (thickness / 2.0)
            front[j].append(m.bm.verts.new(grid[j][i] + n))
            back[j].append(m.bm.verts.new(grid[j][i] - n))
    faces = []
    for j in range(nv):
        for i in range(nu):
            corners = ((j, i), (j, i + 1), (j + 1, i + 1), (j + 1, i))
            faces.append(m.bm.faces.new([front[a][b] for a, b in corners]))
            faces.append(m.bm.faces.new([back[a][b] for a, b in reversed(corners)]))
    rim = [(0, i) for i in range(nu)] + [(j, nu) for j in range(nv)] \
        + [(nv, i) for i in range(nu, 0, -1)] + [(j, 0) for j in range(nv, 0, -1)]
    for index, (j, i) in enumerate(rim):
        b, c = rim[(index + 1) % len(rim)]
        if covered and i == 0 and c == 0:
            continue
        faces.append(m.bm.faces.new([back[j][i], back[b][c], front[b][c], front[j][i]]))
    for face in faces:
        face.material_index = m._index(None, mat)
        face.smooth = True


def _wing(k, m, root, tip, width, seed=0, droop=0.0):
    """A narrow glassy wing from its root on the back to its tip: a thick sheet with a dark leading edge and veins, the
    trailing edge ragged."""
    root, tip = Vector(root), Vector(tip)
    along = tip - root
    length = along.length
    along = along.normalized()
    # Across the wing, in the plane it is seen in from the front.
    down = Vector((0.0, 1.0, 0.0)).cross(along)
    if down.z > 0.0:
        down = -down
    down.normalize()

    def point(u, v):
        # u: -1 the leading edge, 1 the trailing one; v: from the root to the tip.
        half = width * (0.18 + 0.82 * math.sin(math.pi * min(0.97, 0.12 + 0.86 * v)) ** 0.75)
        across = (u + 1.0) / 2.0
        ragged = 1.0
        if u > 0.5 and 0.2 < v < 0.95:
            ragged = 1.0 - 0.17 * ((int(v * 7.0 + seed) % 2) == 0)
        out = root + along * (length * v) + down * (half * across * ragged * 2.0 * 0.62)
        out.y -= droop * v * v
        return out

    _sheet(m, point, 2, 5, 0.04, WING, covered=True)
    k.tube([point(-1, t) for t in (0.0, 0.4, 0.8, 1.0)], 0.045, VEIN, sides=4)
    # A vein, thick enough to hold the light and dark of it at a distance.
    k.tube([point(-1, 0.04), point(-0.05, 0.45), point(0.35, 0.82)], 0.022, VEIN, sides=3)


def moth(m):
    """A thin dark body in broad pale shoulders, a small round head with a row of four amber eyes and two curved feelers,
    two pairs of narrow wings, a torn apron, and a staff with a hooked head that stands taller than it."""
    k = Kit(m, ao=0.5, ao_distance=0.14)
    m.paint = mottle(4.0, 0.8, 1.6)

    # ---- the legs hang, knees a little apart, feet long and clawed
    k.joints["hips"] = Vector((0.0, -0.02, 1.02))
    for side, s in (("l", -1.0), ("r", 1.0)):
        hip = Vector((s * 0.14, -0.02, 1.0))
        knee = Vector((s * 0.27, 0.12, 0.6))
        ankle = Vector((s * 0.29, -0.05, 0.2))
        k.joints["hip_" + side] = hip
        k.joints["knee_" + side] = knee
        k.part("thigh_" + side)
        k.stub(hip, knee, 0.13, 0.09, HIDE)
        k.rock((0.11, 0.11, 0.13), knee + Vector((0, 0.03, 0.01)), PLATE, seed=7 + int(s), cuts=3, detail=1)
        k.part("shin_" + side)
        k.stub(knee, ankle, 0.09, 0.068, HIDE)
        k.lump((0.085, 0.085, 0.08), ankle, HIDE, sides=5)
        k.horn([ankle + Vector((0, 0.0, -0.01)), ankle + Vector((s * 0.01, 0.13, -0.11)),
                ankle + Vector((s * 0.02, 0.2, -0.19))], 0.075, mat=HIDE)
        k.horn([ankle + Vector((0, -0.01, -0.01)), ankle + Vector((s * 0.03, -0.09, -0.12))], 0.055, mat=HIDE)

    # ---- hips, waist and the apron
    k.part("torso")
    k.rock((0.22, 0.17, 0.14), (0.0, -0.01, 1.04), HIDE, seed=4, cuts=3, detail=1)
    k.stub((0.0, -0.02, 1.05), (0.0, 0.02, 1.42), 0.13, 0.15, HIDE)
    k.lump((0.23, 0.19, 0.085), (0.0, 0.0, 1.11), CLOTH, rot=(6, 0, 0), sides=8)  # the knotted sash
    k.lump((0.09, 0.07, 0.085), (0.1, 0.17, 1.09), CLOTH, rot=(0, 24, 0), sides=6)  # its knot

    k.joints["apron"] = Vector((0.0, 0.14, 1.06))
    k.part("apron")

    def flap(width, top, bottom, lean, seed, back=1.0, rows=3):
        def point(u, v):
            z = top + (bottom - top) * v
            if v > 0.99:
                z += 0.09 * ((int((u + 1.0) * 2.5) + seed) % 2) - 0.03
            w = width * (1.0 - 0.28 * v)
            return Vector((u * w + lean * v, back * (0.165 + 0.05 * math.sin(math.pi * v) - 0.09 * u * u), z))

        _sheet(m, point, 3, rows, 0.04, CLOTH)

    flap(0.17, 1.08, 0.42, -0.02, 0)
    k.part("apron_back")
    k.joints["apron_back"] = Vector((0.0, -0.14, 1.06))
    flap(0.19, 1.08, 0.58, 0.02, 1, back=-1.0, rows=2)
    k.part("torso")
    for s in (-1.0, 1.0):  # pale plates over the hips, as the shoulders are
        k.rock((0.1, 0.16, 0.17), (s * 0.23, 0.01, 0.99), PLATE, seed=11 + int(s), cuts=3, rot=(0, -s * 16, 0), detail=1)

    # ---- the chest: a broad pale shell with a keel, the biggest and palest thing on it
    k.rock((0.33, 0.24, 0.24), (0.0, 0.035, 1.53), SHELL, seed=21, cuts=5, rough=0.045)
    k.rock((0.17, 0.13, 0.17), (0.0, 0.17, 1.47), SHELL, seed=23, cuts=3, detail=1)  # the keel
    k.lump((0.19, 0.15, 0.07), (0.0, 0.12, 1.31), SHELL, rot=(14, 0, 0), sides=7)  # the lame under it
    for side, s in (("l", -1.0), ("r", 1.0)):  # shoulder shells, wider than the hips by far
        k.rock((0.25, 0.23, 0.18), (s * 0.4, -0.0, 1.67), SHELL, seed=31 + int(s), cuts=5, rot=(0, s * 24, 0),
               rough=0.05)
        k.rock((0.18, 0.2, 0.1), (s * 0.54, -0.0, 1.55), SHELL, seed=37 + int(s), cuts=4, rot=(0, s * 40, 0),
               detail=1)
        m.limb((s * 0.45, -0.04, 1.8), (s * 0.57, -0.1, 1.99), 0.075, 0.008, mat=SHELL, segments=5)

    # ---- the neck and the head
    k.joints["neck"] = Vector((0.0, 0.03, 1.73))
    k.part("torso")
    k.stub((0.0, 0.02, 1.68), (0.0, 0.07, 1.88), 0.095, 0.085, HIDE)
    k.part("head")
    head = Vector((0.0, 0.11, 2.0))
    k.ball((0.26, 0.19, 0.17), head, HIDE, sides=10, bands=4)
    k.lump((0.3, 0.19, 0.085), head + Vector((0.0, -0.01, 0.12)), HIDE, rot=(-8, 0, 0), sides=8)  # the hooded brow
    k.lump((0.07, 0.09, 0.09), head + Vector((0.0, 0.11, -0.12)), HIDE, sides=6)  # the muzzle
    for s in (-1.0, 1.0):
        k.horn([head + Vector((s * 0.04, 0.16, -0.14)), head + Vector((s * 0.09, 0.2, -0.22)),
                head + Vector((s * 0.035, 0.2, -0.27))], 0.04, mat=HIDE)  # little jaws
    # Four eyes in a row, the middle pair the bigger: its whole face.
    for x, z, r in ((-0.195, 0.01, 0.052), (-0.069, -0.018, 0.068), (0.069, -0.018, 0.068), (0.195, 0.01, 0.052)):
        k.stud(head + Vector((x, 0.172 - abs(x) * 0.22, z)), r, r * 1.12, 0.045, GLOW, sides=6)
    for s in (-1.0, 1.0):  # the feelers: up, out and curling back in
        k.horn([head + Vector((s * 0.1, 0.04, 0.13)), head + Vector((s * 0.27, 0.03, 0.34)),
                head + Vector((s * 0.33, 0.02, 0.62)),
                head + Vector((s * 0.16, 0.03, 0.78))], 0.055, mat=HIDE)

    # ---- the arms: the right holds the staff, the left hangs with long claws
    for side, s, elbow, hand in (("l", -1.0, Vector((-0.62, 0.02, 1.26)), Vector((-0.66, 0.2, 0.92))),
                                 ("r", 1.0, Vector((0.76, 0.1, 1.3)), Vector((STAFF_X, 0.33, 1.3)))):
        shoulder = Vector((s * 0.42, 0.0, 1.6))
        k.joints["shoulder_" + side] = shoulder
        k.joints["elbow_" + side] = elbow
        k.joints["hand_" + side] = hand
        k.part("arm_" + side)
        k.stub(shoulder, elbow, 0.085, 0.07, HIDE)
        k.lump((0.085, 0.085, 0.085), elbow, HIDE, sides=6)
        m.limb(elbow, elbow + Vector((s * 0.1, -0.14, 0.06)), 0.055, 0.004, mat=HIDE, segments=5)  # the elbow spur
        k.part("fore_" + side)
        k.stub(elbow, hand, 0.075, 0.1, HIDE)
        k.stub(elbow.lerp(hand, 0.18), elbow.lerp(hand, 0.82), 0.105, 0.115, CLOTH, sides=7, bulge=1.0)  # the bracer
        k.lump((0.105, 0.11, 0.11), hand, HIDE, sides=6)
    hand = k.joints["hand_l"]
    k.part("fore_l")
    for x, y in ((-0.085, 0.02), (0.0, 0.07), (0.085, 0.04)):  # hooked claws
        k.horn([hand + Vector((x * 0.7, y, -0.06)), hand + Vector((x, y + 0.07, -0.18)),
                hand + Vector((x * 0.9, y + 0.04, -0.27))], 0.042, mat=HIDE)
    hand = k.joints["hand_r"]
    k.part("fore_r")
    for dz in (0.065, -0.02, -0.1):  # fingers round the staff
        k.tube([hand + Vector((-0.07, 0.03, dz)), hand + Vector((0.01, 0.105, dz - 0.012)),
                hand + Vector((0.1, 0.02, dz - 0.02))], 0.036, HIDE, sides=4)

    # ---- the staff
    k.joints["staff"] = hand.copy()
    k.part("staff")
    x, y = hand.x, hand.y
    m.limb((x, y, 0.06), (x, y, 2.34), 0.052, 0.058, mat=VEIN, segments=6)
    k.lump((0.085, 0.085, 0.09), (x, y, 0.1), VEIN, sides=5)  # the ferrule
    for z in (0.66, 1.86):  # bands wound round it
        k.lump((0.084, 0.084, 0.05), (x, y, z), CLOTH, sides=6)
    k.rock((0.15, 0.13, 0.13), (x, y, 2.26), SHELL, seed=51, cuts=4, detail=1)  # a small skull under the fork
    for s in (-1.0, 1.0):
        k.stud((x + s * 0.055, y + 0.12, 2.27), 0.038, 0.034, 0.02, VEIN, sides=5)
    # a fork: a long hook that bends over and a short barbed tine
    k.horn([Vector((x - 0.04, y, 2.34)), Vector((x - 0.27, y, 2.42)), Vector((x - 0.3, y, 2.69)),
            Vector((x - 0.15, y, 2.84)), Vector((x + 0.02, y, 2.82))], 0.09, mat=VEIN)
    k.horn([Vector((x + 0.04, y, 2.34)), Vector((x + 0.24, y, 2.43)), Vector((x + 0.25, y, 2.66))], 0.08, mat=VEIN)
    k.horn([Vector((x + 0.22, y, 2.44)), Vector((x + 0.39, y, 2.41))], 0.045, mat=VEIN)
    k.rock((0.095, 0.095, 0.12), (x - 0.04, y, 2.55), GLOW, seed=53, cuts=2, detail=1)  # the stone it calls with

    # ---- two pairs of wings from between the shoulders
    for side, s in (("l", -1.0), ("r", 1.0)):
        root = Vector((s * 0.16, -0.2, 1.68))
        k.joints["wing_" + side] = root
        k.part("wing_" + side)
        k.lump((0.09, 0.09, 0.08), root, HIDE, sides=6)
        _wing(k, m, root, (s * 1.5, -0.42, 2.62), 0.4, seed=0 if s < 0 else 1)
        k.joints["hind_" + side] = root + Vector((0.0, -0.02, -0.14))
        k.part("hind_" + side)
        _wing(k, m, root + Vector((0.0, -0.02, -0.14)), (s * 1.12, -0.46, 1.34), 0.25, seed=1 if s < 0 else 0)
    k.close()
