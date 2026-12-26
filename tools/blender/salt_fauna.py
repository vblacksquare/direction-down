"""The enemies of the Salt Waste (mods/core/salt_fauna.gd), built by build_models.py: the dry pincertail and the pale
gazer.

The pincertail is its tail: a small flat crab of a body low on the crust, and out of its back a ringed tail three
times as tall that curls over forward and ends in a pincer. The gazer is a sack that is head and belly in one, on thin
legs, with a single great eye among thorns and a long mace. See salt_kit.py for what both are made of.

Every part is tagged with the bone that moves it (army.Kit), and army.RIGS keeps each model's joints for
salt_<name>_anim.py, which bakes their animations.
"""

import math

from mathutils import Vector, noise

import salt_kit as salt
from army import Kit
from salt_kit import AMBER, BONE, CLOTH, CRUST, DARK, HIDE, HIDE_DARK, IRON, PLATE, RED, SHELL

MATERIALS = salt.MATERIALS

# The pincertail's tail at rest: the line it follows from its back to the wrist of the pincer.
TAIL = [(0.0, -0.3, 0.48), (0.0, -0.8, 0.74), (0.0, -1.06, 1.22), (0.0, -1.02, 1.76), (0.0, -0.72, 2.14),
        (0.0, -0.22, 2.3), (0.0, 0.36, 2.22), (0.0, 0.76, 1.94), (0.0, 0.92, 1.6)]
SEGMENTS = 10
# Its thickness at the root and at the wrist.
THICK, THIN = 0.29, 0.14


def _kit(m, ao_distance=0.2):
    k = Kit(m, ao=0.5, ao_distance=ao_distance)
    m.paint = salt.paint(0.82, 1.1)
    m.sharp_angle = 75.0
    return k


# ---------------------------------------------------------------- the pincertail


def _segment(m, line, s0, length, radius, seed, salted):
    """One ring of the tail, from s0 along `length`: thick at its far end, salt in the fold at its near one, a paler
    plate along its outer side."""
    rings = []
    profile = [(-0.14, 0.72), (0.1, 0.96), (0.72, 1.16), (0.98, 1.06), (1.08, 0.66)]
    if salted:
        profile.insert(2, (0.28, 1.01))
    for t, r in profile:
        p, out, side, _ = line.frame(s0 + length * t)
        rings.append(salt.ring(p, out, side, radius * r, radius * r * 1.12, 7, turn=0.5, rough=0.1, seed=seed))
    bands = salt.loft(m, rings, SHELL)
    # salt that has settled in the fold, ragged
    if salted:
        for k, f in enumerate(bands[1]):
            if noise.noise(Vector((seed * 1.9, k * 0.83, 2.0))) > 0.18:
                salt.put(m, [f], CRUST)
    for band in (bands[-3], bands[-2]):
        salt.put(m, [band[0], band[6], band[1]], PLATE)  # the two faces that look outwards


def _jaw(m, wrist, side):
    """Half of the pincer: a heavy hooked blade hanging from the wrist, with blunt teeth on its inner edge."""
    w = Vector(wrist)
    line = [w + Vector((side * 0.11, 0.0, -0.06)), w + Vector((side * 0.34, 0.02, -0.24)),
            w + Vector((side * 0.45, 0.03, -0.48)), w + Vector((side * 0.4, 0.04, -0.72)),
            w + Vector((side * 0.2, 0.05, -0.9))]
    rings = []
    for p, (rx, ry) in zip(line, ((0.12, 0.13), (0.155, 0.165), (0.13, 0.14), (0.09, 0.1), (0.014, 0.016))):
        i = len(rings)
        way = (line[min(i + 1, 4)] - line[max(i - 1, 0)]).normalized()
        u = Vector((0.0, 1.0, 0.0))
        u = (u - way * u.dot(way)).normalized()
        rings.append(salt.ring(p, way.cross(u) * -1.0, u, rx, ry, 6))
        rings[-1] = list(reversed(rings[-1])) if way.cross(u).dot(way) < 0 else rings[-1]
    bands = salt.loft(m, rings, SHELL)
    for band in bands[1:-2]:  # the blade's thick middle is paler, so the pincer reads against the tail
        salt.put(m, band[:2] if side > 0 else band[1:3], PLATE)
    for t, size in ((0.34, 0.11), (0.56, 0.09), (0.76, 0.06)):
        i = min(int(t * 4), 3)
        p = line[i].lerp(line[i + 1], t * 4 - i)
        inward = Vector((-side, 0.0, -0.15)).normalized()
        m.limb(p + inward * 0.04, p + inward * (0.06 + size), 0.05, 0.004, mat=BONE, segments=4)


def pincer(m):
    """A sly little crab under a tail that is all the rest of it."""
    k = _kit(m, 0.22)
    line = salt.Spline(TAIL)
    k.joints["core"] = Vector((0.0, 0.0, 0.42))
    k.part("body")
    m.rock((0.63, 0.56, 0.24), (0.0, -0.02, 0.46), mat=SHELL, seed=5, cuts=5, rough=0.06)
    m.rock((0.46, 0.34, 0.17), (0.0, 0.2, 0.56), rot=(-8, 0, 0), mat=PLATE, seed=9, cuts=4, rough=0.04)
    k.lump((0.45, 0.42, 0.13), (0.0, 0.02, 0.32), DARK, sides=7)
    for x, y, z, size in ((-0.38, -0.1, 0.66, 0.085), (0.4, 0.02, 0.66, 0.07), (-0.24, -0.36, 0.67, 0.07),
                          (0.26, -0.32, 0.68, 0.09)):
        m.limb((x, y, z - 0.05), (x * 1.16, y * 1.12 - 0.04, z + size), size * 0.62, 0.006, mat=BONE, segments=4)
    # the face: a flat snout thrust out, two eyes under a scowl, a grin with two fangs
    k.ball((0.33, 0.19, 0.17), (0.0, 0.47, 0.42), PLATE, sides=8, bands=3)
    for s in (-1.0, 1.0):
        eye = Vector((s * 0.165, 0.62, 0.5))
        k.lump((0.13, 0.085, 0.115), eye + Vector((0.0, -0.045, 0.0)), DARK, sides=6)
        k.stud(eye + Vector((0.0, 0.025, -0.005)), 0.082, 0.074, 0.03, AMBER, sides=7)
        k.stud(eye + Vector((-s * 0.012, 0.062, -0.012)), 0.024, 0.042, 0.012, DARK, sides=6)
        k.lump((0.16, 0.095, 0.058), eye + Vector((s * 0.012, 0.01, 0.102)), SHELL, rot=(0, -s * 24, 0), sides=5)
        k.horn([(s * 0.26, 0.55, 0.36), (s * 0.27, 0.73, 0.27), (s * 0.12, 0.81, 0.22)], 0.07, mat=SHELL)
        m.limb((s * 0.075, 0.655, 0.375), (s * 0.06, 0.69, 0.25), 0.034, 0.003, mat=BONE, segments=4)
    k.lump((0.16, 0.075, 0.048), (0.0, 0.625, 0.355), DARK, sides=8)
    salt.crust(m, 0.39, 0.09, patches=0.2, seed=2)
    salt.crystals(m, (0.34, -0.3, 0.58), 4, 0.15, seed=4)
    salt.crystals(m, (-0.42, 0.14, 0.56), 3, 0.12, seed=7)
    for side, s in (("l", -1.0), ("r", 1.0)):
        # the small claws in front
        shoulder = Vector((s * 0.46, 0.3, 0.42))
        elbow = Vector((s * 0.8, 0.52, 0.55))
        hand = Vector((s * 0.66, 0.88, 0.27))
        k.joints["shoulder_" + side] = shoulder
        k.joints["elbow_" + side] = elbow
        k.part("arm_" + side)
        k.stub(shoulder, elbow, 0.11, 0.1, SHELL)
        k.lump((0.125, 0.125, 0.115), elbow, PLATE, sides=7)
        k.part("fore_" + side)
        k.stub(elbow, hand, 0.11, 0.16, PLATE, bulge=1.2)
        k.horn([hand + Vector((s * 0.05, 0.04, 0.02)), hand + Vector((s * 0.06, 0.28, -0.03)),
                hand + Vector((-s * 0.1, 0.36, -0.22))], 0.115, mat=SHELL)
        k.horn([hand + Vector((-s * 0.09, 0.02, -0.05)), hand + Vector((-s * 0.19, 0.17, -0.16)),
                hand + Vector((-s * 0.15, 0.3, -0.24))], 0.08, mat=BONE)
        salt.crust(m, 0.16, 0.08, seed=3, verts=[v for v in m.bm.verts if v[k.layer] == 0])
        for n, (y, out, back) in enumerate(((0.12, 1.02, 0.26), (-0.12, 1.1, -0.18), (-0.34, 0.96, -0.66))):
            hip = Vector((s * 0.48, y, 0.4))
            knee = Vector((s * (out * 0.9), (y + back) * 0.5 + y * 0.3, 0.66 - n * 0.02))
            foot = Vector((s * (out + 0.12), back + y * 0.5, 0.0))
            bone = "leg%d_%s" % (n, side)
            k.joints[bone] = hip
            k.part(bone)
            k.stub(hip, knee, 0.105, 0.095, SHELL, sides=5)
            k.lump((0.115, 0.115, 0.105), knee, PLATE, sides=5)
            # salt up its shins, to a different height on each, as on whatever stands on this floor long enough
            mid = knee.lerp(foot, 0.68 + 0.14 * math.sin(n * 2.6 + s * 1.3))
            m.limb(knee, mid, 0.1, 0.075, mat=SHELL, segments=5)
            m.limb(mid + (knee - foot).normalized() * 0.03, foot.lerp(knee, 0.1), 0.094, 0.055, mat=CRUST, segments=5)
            m.limb(foot.lerp(knee, 0.14), foot, 0.062, 0.008, mat=DARK, segments=4)
            salt.crust(m, 0.24, 0.09, patches=0.1, seed=n + 5, verts=[v for v in m.bm.verts if v[k.layer] == 0])
    # the tail: rigid rings over a dark gut that bends and stretches with it (salt_pincer_anim.py)
    step = line.length / SEGMENTS
    for i in range(SEGMENTS):
        radius = THICK + (THIN - THICK) * (i / (SEGMENTS - 1)) ** 0.8
        bone = "tail_%d" % i
        k.joints[bone] = Vector(((i + 0.5) * step, 0.0, 0.0))  # how far along the tail its middle is
        k.part(bone)
        _segment(m, line, i * step, step, radius, seed=i + 1, salted=i < 5)
        p, out, _, along = line.frame(i * step + step * 0.55)
        if i % 2 == 1:  # pale spines along the back of the curl
            size = 1.0 - 0.3 * i / SEGMENTS
            salt.horn(m, [p + out * radius * 0.7, p + out * (radius + 0.19 * size) + along * 0.03,
                          p + out * (radius + 0.3 * size) + along * 0.25 * size], 0.095 * size, BONE)
        elif i > 0:  # and black ones inside it
            salt.horn(m, [p - out * radius * 0.7, p - out * (radius + 0.14) - along * 0.05,
                          p - out * (radius + 0.19) - along * 0.2], 0.07, DARK, sides=4)
        if i < 3:
            salt.crust(m, 0.62, 0.14, patches=0.22, seed=i + 3, verts=[v for v in m.bm.verts if v[k.layer] == 0])
        if i in (0, 2):
            salt.crystals(m, p + out * radius * 0.85 - Vector((0.0, 0.0, 0.05)), 4, 0.19 - i * 0.02, seed=i + 11)
    k.part("core")
    rings = []
    count = 18
    for j in range(count + 1):
        s = line.length * j / count
        p, out, side, _ = line.frame(s)
        r = (THICK + (THIN - THICK) * (j / count) ** 0.8) * 0.66
        rings.append(salt.ring(p, out, side, r, r, 6))
    salt.loft(m, rings, DARK)
    # the pincer
    wrist, out, _, along = line.frame(line.length)
    k.joints["wrist"] = Vector((line.length, 0.0, 0.0))
    k.part("wrist")
    m.rock((0.22, 0.2, 0.2), wrist + Vector((0.0, 0.01, -0.02)), mat=PLATE, seed=21, cuts=4, rough=0.06)
    salt.horn(m, [wrist + Vector((0.0, 0.14, 0.06)), wrist + Vector((0.0, 0.34, 0.12)),
                  wrist + Vector((0.0, 0.46, 0.04))], 0.075, BONE)
    salt.crust(m, 9.0, 0.0, seed=1, verts=[v for v in m.bm.verts if v[k.layer] == 0 and v.co.z > wrist.z + 0.16])
    for side, s in (("l", -1.0), ("r", 1.0)):
        k.joints["jaw_" + side] = wrist + Vector((s * 0.09, 0.0, -0.06))
        k.part("jaw_" + side)
        _jaw(m, wrist, s)
    k.close()
    salt.close(m)


# The gazer: (height, radius) of its sack from the hips to the crown, and where its eye sits.
SACK = [(0.66, 0.3), (0.76, 0.54), (0.98, 0.68), (1.22, 0.66), (1.46, 0.58), (1.68, 0.52), (1.92, 0.48),
        (2.1, 0.36), (2.22, 0.14)]
EYE = Vector((0.0, 0.42, 1.76))
# Its mace: the butt, the two hands on it and the middle of its head.
BUTT, HAND_L, HAND_R, HEAD = (Vector(p) for p in ((-0.82, 0.74, 0.68), (-0.48, 0.75, 0.88), (0.7, 0.66, 1.5),
                                                  (1.16, 0.62, 1.74)))


def watcher(m):
    """A sack of pale hide that is head and belly in one, one great eye in thorns, long ears, and a mace."""
    k = _kit(m, 0.26)
    k.joints["core"] = Vector((0.0, 0.0, 0.72))
    k.part("body")
    rings = []
    for i, (z, r) in enumerate(SACK):
        lean = 0.05 * max(0.0, 1.4 - z)  # the belly hangs a little forward
        rings.append(salt.ring(Vector((0.0, lean, z)), Vector((1.0, 0.0, 0.0)), Vector((0.0, 1.0, 0.0)), r * 1.04,
                               r * 0.96, 13, turn=0.0, rough=0.07, seed=3.0))
    salt.loft(m, rings, HIDE)
    # the eye: a dark socket, an amber ball with a slit, and thorns grown all round below the lid
    k.lump((0.32, 0.11, 0.29), EYE + Vector((0.0, -0.02, 0.0)), HIDE_DARK, sides=12)
    k.ball((0.255, 0.18, 0.235), EYE + Vector((0.0, 0.04, 0.0)), AMBER, sides=12, bands=5)
    for deg in (8, 172, 206, 246, 294, 334):
        a = math.radians(deg)
        out = Vector((math.cos(a), 0.0, math.sin(a)))
        root = EYE + Vector((out.x * 0.31, 0.06, out.z * 0.28))
        m.limb(root, root + out * 0.14 + Vector((0.0, 0.05, 0.0)), 0.042, 0.004, mat=DARK, segments=4)
    # a small grim mouth low in the sack, two teeth up out of it
    k.tube([(-0.24, 0.61, 1.2), (-0.11, 0.68, 1.29), (0.11, 0.68, 1.29), (0.24, 0.61, 1.2)], 0.036, DARK, sides=6)
    for s in (-1.0, 1.0):
        m.limb((s * 0.11, 0.69, 1.28), (s * 0.12, 0.72, 1.41), 0.036, 0.003, mat=BONE, segments=4)
    # thorns on its crown
    for x, y, z, size in ((0.0, 0.18, 2.2, 0.17), (-0.2, 0.05, 2.15, 0.13), (0.21, 0.06, 2.14, 0.11),
                          (-0.05, -0.22, 2.14, 0.14)):
        m.limb((x, y, z - 0.06), (x * 1.35, y * 1.25, z + size), size * 0.32, 0.004, mat=BONE, segments=4)
    # the rag round its hips: strips of it, torn to different lengths, a wider one in front
    for i, (deg, wide, drop) in enumerate(((90, 0.62, 0.34), (38, 0.5, 0.56), (-8, 0.48, 0.46), (-52, 0.5, 0.62),
                                            (-96, 0.56, 0.44), (-138, 0.46, 0.58), (176, 0.48, 0.5),
                                            (135, 0.5, 0.6))):
        a = math.radians(deg)
        out = Vector((math.cos(a), math.sin(a), 0.0))
        along = Vector((-math.sin(a), math.cos(a), 0.0))
        rows = []
        for z, r, w, skew in ((0.93, 0.6, wide, 0.0), (0.74, 0.69, wide * 0.92, 0.03),
                              (drop + 0.08, 0.7, wide * 0.7, -0.02), (drop - 0.04, 0.7, wide * 0.14, 0.12 * (i % 3 - 1))):
            mid = out * r + along * skew + Vector((0.0, 0.03, z))
            rows.append([mid - along * w * 0.5, mid + along * w * 0.5, mid + along * w * 0.5 - out * 0.05,
                         mid - along * w * 0.5 - out * 0.05])
        salt.loft(m, list(reversed(rows)), CLOTH)
    k.tube([(math.cos(math.tau * i / 14) * 0.665, math.sin(math.tau * i / 14) * 0.65 + 0.03,
             0.9 + 0.04 * math.sin(math.tau * i / 7)) for i in range(15)], 0.055, HIDE_DARK, sides=5)
    # creases where the sack folds on itself
    for z, r, lo, hi in ((1.07, 0.68, 28, 74), (1.11, 0.67, 106, 160), (1.62, 0.54, 196, 250)):
        k.tube([(math.cos(math.radians(lo + (hi - lo) * j / 3)) * r, math.sin(math.radians(lo + (hi - lo) * j / 3))
                 * r * 0.95 + 0.02, z - 0.035 * math.sin(math.pi * j / 3)) for j in range(4)], 0.028, HIDE_DARK,
               sides=4)
    salt.crust(m, 0.43, 0.08, patches=0.16, seed=6, verts=[v for v in m.bm.verts if v[k.layer] == 0])
    salt.crystals(m, (-0.3, -0.22, 2.0), 4, 0.19, seed=8)
    salt.crystals(m, (0.46, -0.28, 1.6), 3, 0.15, seed=12)
    # the lid, lowered in a scowl
    k.joints["lid"] = EYE.copy()
    k.part("lid")
    k.tube([EYE + Vector(p) for p in ((-0.33, 0.04, 0.28), (-0.17, 0.2, 0.27), (0.0, 0.26, 0.235),
                                      (0.17, 0.2, 0.27), (0.33, 0.04, 0.28))], 0.08, HIDE, sides=7)
    # what reddens as it takes aim: inside the eye until then (salt_watcher_anim.py)
    k.joints["iris"] = EYE + Vector((0.0, 0.14, 0.0))
    k.part("iris")
    k.stud(EYE + Vector((0.0, 0.215, 0.0)), 0.17, 0.17, 0.014, RED, sides=10)
    # the pupil rides on whatever the eye shows
    k.joints["pupil"] = EYE + Vector((0.0, 0.14, 0.0))
    k.part("pupil")
    k.stud(EYE + Vector((0.0, 0.234, 0.0)), 0.036, 0.155, 0.012, DARK, sides=8)
    for side, s in (("l", -1.0), ("r", 1.0)):
        root = Vector((s * 0.36, -0.02, 2.0))
        k.joints["ear_" + side] = root
        k.part("ear_" + side)
        salt.horn(m, [root, root + Vector((s * 0.22, -0.04, 0.26)), root + Vector((s * 0.34, -0.09, 0.52)),
                      root + Vector((s * 0.42, -0.15, 0.7))], 0.17, HIDE, sides=6, flat=0.55)
        salt.horn(m, [root + Vector((s * 0.08, 0.07, 0.08)), root + Vector((s * 0.24, 0.05, 0.3)),
                      root + Vector((s * 0.34, -0.02, 0.5))], 0.07, HIDE_DARK, sides=4)
        salt.crust(m, 9.0, 0.0, verts=[v for v in m.bm.verts if v[k.layer] == 0 and v.co.z > root.z + 0.58])
        hip = Vector((s * 0.27, -0.02, 0.72))
        knee = Vector((s * 0.37, 0.08, 0.42))
        ankle = Vector((s * 0.38, -0.02, 0.13))
        k.joints["hip_" + side] = hip
        k.part("leg_" + side)
        k.stub(hip, knee, 0.14, 0.115, HIDE_DARK)
        k.joints["knee_" + side] = knee
        k.part("shin_" + side)
        k.stub(knee, ankle, 0.115, 0.095, HIDE_DARK)
        k.lump((0.17, 0.23, 0.095), (s * 0.39, 0.07, 0.085), HIDE_DARK, sides=8)
        for t in (-1.0, 0.0, 1.0):
            toe = Vector((s * 0.39 + t * 0.1, 0.24, 0.07))
            m.limb(toe, toe + Vector((t * 0.05, 0.15, -0.055)), 0.055, 0.006, mat=BONE, segments=4)
        salt.crust(m, 0.24, 0.08, patches=0.1, seed=9, verts=[v for v in m.bm.verts if v[k.layer] == 0])
    # its arms, thin next to the sack, and the mace across it
    for side, s, hand, elbow in (("r", 1.0, HAND_R, Vector((0.93, 0.26, 1.18))),
                                 ("l", -1.0, HAND_L, Vector((-0.89, 0.3, 1.06)))):
        shoulder = Vector((s * 0.57, 0.02, 1.48))
        k.joints["shoulder_" + side] = shoulder
        k.part("arm_" + side)
        k.lump((0.17, 0.17, 0.16), shoulder, HIDE, sides=7)
        k.stub(shoulder, elbow, 0.125, 0.095, HIDE)
        k.joints["elbow_" + side] = elbow
        k.part("fore_" + side)
        k.stub(elbow, hand, 0.095, 0.11, HIDE)
        k.lump((0.14, 0.13, 0.14), hand, HIDE_DARK, sides=8)
    k.joints["grip"] = HAND_R.copy()
    k.part("mace")
    way = (HEAD - HAND_L).normalized()
    m.limb(BUTT, HAND_L.lerp(HEAD, 0.55), 0.058, 0.064, mat=IRON, segments=6)
    m.limb(HAND_L.lerp(HEAD, 0.55), HEAD - way * 0.12, 0.064, 0.085, mat=IRON, segments=6)
    k.lump((0.09, 0.09, 0.09), BUTT, IRON, sides=6)
    k.ball((0.25, 0.25, 0.25), HEAD, IRON, sides=10, bands=4)
    for d in ((1, 0, 0), (-0.45, 0, 0.9), (0.45, 0, 0.9), (0.45, 0, -0.9), (-0.4, 0, -0.9), (0, 1, 0.1),
              (0, -1, 0.1), (0.7, 0.65, 0.2), (0.6, -0.6, -0.5), (0.0, 0.2, 1.0)):
        d = Vector(d).normalized()
        m.limb(HEAD + d * 0.19, HEAD + d * 0.45, 0.085, 0.004, mat=IRON, segments=4)
    salt.crust(m, 9.0, 0.0, verts=[v for v in m.bm.verts if v[k.layer] == 0 and v.co.z > HEAD.z + 0.34])
    k.close()
    salt.close(m)
