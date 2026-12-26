"""The enemies of the Salt Waste (mods/core/salt_fauna.gd), built by build_models.py: the dry pincertail and the pale
gazer.

The pincertail is its tail: a small flat crab of a body low on the crust, and out of its back a ringed tail three
times as tall that curls over forward and ends in a pincer. The gazer is a sack that is head and belly in one, on thin
legs, with a single great eye among thorns and a long mace. See salt_kit.py for what both are made of.

Every part is tagged with the bone that moves it (army.Kit), and army.RIGS keeps each model's joints for
salt_<name>_anim.py, which bakes their animations.
"""

import math

from mathutils import Matrix, Vector, noise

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
