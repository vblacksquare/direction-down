"""The fauna of the Frozen Reach (mods/core/frozen_fauna.gd): the horned icebreaker and the gaunt rimeling, built by
build_models.py.

They stood in the ice with their eyes open until something woke them. In the same shapes as the first planet's fauna:
big chipped masses, a face with a mood, and few calm colours: frost-slate hide, black rag, old pale bone, dull iron,
rime where the cold settled first, and a pale cold light in the eyes. Each kind is one thing: the icebreaker a great
mouth under two tall horns with a sledge dragged behind, the rimeling two long blades raised like horns over a small
face hung low. Red is left to what attacks (the game draws it on the ground).

Every part is tagged with the bone that moves it (army.Kit), and army.RIGS keeps each model's joints for
frozen_fauna_anim.py, which bakes their animations.
"""

import math

from mathutils import Matrix, Vector, noise

from army import Kit, mottle

SKIN = "frozen_skin"
BELLY = "frozen_belly"
LIP = "frozen_lip"
MAW = "frozen_maw"
TOOTH = "frozen_tooth"
HORN = "frozen_horn"
RIME = "frozen_rime"
IRON = "frozen_iron"
WORN = "frozen_worn"
HIDE = "frozen_hide"
RAG = "frozen_rag"
NIGHT = "frozen_night"
WRAP = "frozen_wrap"
EDGE = "frozen_edge"
STEEL = "frozen_steel"
PELT = "frozen_pelt"
EYE = "frozen_eye"

# Linear RGB and emission, added to build_models.MATERIALS.
MATERIALS = {
    SKIN: ((0.265, 0.285, 0.27), 0.0),
    BELLY: ((0.56, 0.54, 0.45), 0.0),
    LIP: ((0.21, 0.155, 0.15), 0.0),
    MAW: ((0.012, 0.006, 0.01), 0.0),
    TOOTH: ((0.78, 0.68, 0.43), 0.0),
    HORN: ((0.4, 0.36, 0.31), 0.0),
    RIME: ((0.66, 0.73, 0.76), 0.0),
    IRON: ((0.15, 0.158, 0.175), 0.0),
    WORN: ((0.42, 0.43, 0.45), 0.0),
    HIDE: ((0.17, 0.165, 0.175), 0.0),
    RAG: ((0.19, 0.165, 0.15), 0.0),
    NIGHT: ((0.08, 0.08, 0.09), 0.0),
    WRAP: ((0.3, 0.34, 0.33), 0.0),
    EDGE: ((0.6, 0.66, 0.7), 0.0),
    STEEL: ((0.165, 0.18, 0.2), 0.0),
    PELT: ((0.085, 0.088, 0.095), 0.0),
    EYE: ((0.72, 0.9, 1.0), 1.25),
}


def _kit(m, ao_distance=0.2, top=1.1):
    k = Kit(m, ao=0.5, ao_distance=ao_distance)
    m.sharp_angle = 68.0
    m.paint = mottle(3.0, 0.68, top)
    return k


def _ring(k, points):
    return [k.m.bm.verts.new(p) for p in points]


def _loft(k, rings, mats, caps=None):
    """Rings of points joined into one skin, band i in mats[i]; caps: the materials of the first and last face."""
    m = k.m
    verts = [_ring(k, r) for r in rings]
    n = len(verts[0])
    first = m.bm.faces.new(list(reversed(verts[0])))
    last = m.bm.faces.new(verts[-1])
    caps = caps or (mats[0], mats[-1])
    faces = [(first, caps[0]), (last, caps[1])]
    for i, (low, high) in enumerate(zip(verts, verts[1:])):
        for j in range(n):
            j2 = (j + 1) % n
            faces.append((m.bm.faces.new([low[j], low[j2], high[j2], high[j]]), mats[i]))
    for f, mat in faces:
        f.material_index = m._index(mat, mat)
        f.smooth = True
    return verts


def _oval(centre, rx, rz, sides, turn=0.5):
    """A ring in the XZ plane, facing forward."""
    c = Vector(centre)
    return [c + Vector((math.cos(math.tau * (i + turn) / sides) * rx, 0.0, math.sin(math.tau * (i + turn) / sides) * rz))
            for i in range(sides)]


def _around(a, b, t, radii, sides):
    """A ring round the line a-b at its share t, radius radii."""
    a, b = Vector(a), Vector(b)
    axis = (b - a).normalized()
    turn = Vector((0.0, 0.0, 1.0)).rotation_difference(axis).to_matrix()
    c = a.lerp(b, t)
    return [c + turn @ Vector((math.cos(math.tau * i / sides) * radii, math.sin(math.tau * i / sides) * radii, 0.0))
            for i in range(sides)]


def _band(k, a, b, t, radius, width, mat, sides=7):
    """A thick ring of leather or iron round a limb."""
    length = (Vector(b) - Vector(a)).length
    half = width / 2 / length
    _loft(k, [_around(a, b, t - half, radius * 0.88, sides), _around(a, b, t, radius * 1.02, sides),
              _around(a, b, t + half, radius * 0.88, sides)], [mat] * 2)


def _spikes(k, a, b, t, radius, length, mat, angles, thick=0.045):
    """Blunt spikes out of a band, at the given angles round the limb (degrees; 0 along the axis' own x)."""
    a, b = Vector(a), Vector(b)
    axis = (b - a).normalized()
    turn = Vector((0.0, 0.0, 1.0)).rotation_difference(axis).to_matrix()
    c = a.lerp(b, t)
    for angle in angles:
        d = turn @ Vector((math.cos(math.radians(angle)), math.sin(math.radians(angle)), 0.0))
        k.m.limb(c + d * radius * 0.85, c + d * (radius + length), thick, 0.004, mat=mat, segments=4)


def _shards(k, at, size, lean, mat=RIME, count=2, seed=0):
    """A little cluster of rime grown out of a shoulder or a back."""
    at, lean = Vector(at), Vector(lean).normalized()
    for i in range(count):
        a = math.tau * i / count + seed
        off = Vector((math.cos(a), math.sin(a), 0.0)) * size * 0.34
        tip = at + off * 1.7 + lean * size * (1.0 - 0.28 * i)
        k.m.limb(at + off - lean * size * 0.12, tip, size * 0.24 * (1.0 - 0.15 * i), 0.003, mat=mat, segments=4)


def _frosted(seed, up=0.55, mat=RIME):
    """Rime in patches over what faces the sky (Model.rock's regions)."""

    def regions(local, normal):
        return mat if normal.z > up and noise.noise(local * 2.1 + Vector((seed * 2.3, 0.0, seed))) > -0.05 else None

    return regions


# ---------------------------------------------------------------- the horned icebreaker

HEAD = Vector((0.0, 0.13, 1.19))
HEAD_SIZE = 1.2
MOUTH = Vector((0.0, 0.0, 1.09))
MOUTH_RX, MOUTH_RZ = 0.285, 0.2


def _maw(k, sides=12):
    """The head: a round skull open in front into a great mouth, its lower lip and teeth on the jaw."""
    c = HEAD
    front = lambda y, z, rx, rz: _oval((0.0, c.y + y, z), rx, rz, sides)
    rings = [front(-0.34, c.z, 0.12, 0.12), front(-0.26, c.z + 0.01, 0.3, 0.27), front(-0.07, c.z + 0.01, 0.41, 0.37),
             front(0.12, c.z - 0.005, 0.4, 0.36), front(0.265, MOUTH.z + 0.012, 0.34, 0.26),
             front(0.31, MOUTH.z, MOUTH_RX, MOUTH_RZ), front(0.16, MOUTH.z, MOUTH_RX * 0.88, MOUTH_RZ * 0.86),
             front(0.01, MOUTH.z, 0.1, 0.08)]
    verts = _loft(k, rings, [SKIN, SKIN, SKIN, SKIN, LIP, MAW, MAW], caps=(SKIN, MAW))
    k.close()
    jaw = k.bones.index("jaw") + 1 if "jaw" in k.bones else None
    if jaw is None:
        k.bones.append("jaw")
        jaw = len(k.bones)
    for ring in verts[4:]:
        for v in ring:
            if v.co.z < MOUTH.z - 0.03:
                v[k.layer] = jaw


def _teeth(k, upper):
    """Blunt pale teeth, uneven, round the mouth's edge."""
    row = ((-0.2, 0.09), (-0.085, 0.15), (0.065, 0.13), (0.195, 0.095)) if upper else \
        ((-0.15, 0.085), (-0.015, 0.07), (0.135, 0.12))
    for x, size in row:
        edge = MOUTH_RZ * math.sqrt(max(0.05, 1.0 - (x / MOUTH_RX) ** 2))
        z = MOUTH.z + edge * (0.96 if upper else -0.96)
        y = HEAD.y + 0.3 - x * x * 0.55
        tip = Vector((x * 0.94, y + 0.045, z + (-size if upper else size)))
        k.m.limb((x, y - 0.015, z + (0.035 if upper else -0.035)), tip, 0.062, 0.022, mat=TOOTH, segments=5)


def hammer(m):
    """A great round head that is all mouth, two tall horns, ears out to the sides, a potbelly on short legs, one great
    arm in spiked bands and a sledge dragged behind in the other. No eyes: its mood is in the mouth and the brow."""
    k = _kit(m, 0.2, 1.1)
    j = k.joints
    j["hips"] = Vector((0.0, -0.04, 0.55))
    j["neck"] = Vector((0.0, 0.02, 1.0))
    j["jaw"] = Vector((0.0, 0.16, 1.09))
    body = set()

    def big_head():
        """The head is built at the body's scale and then made a fifth larger, about the neck."""
        pivot = j["neck"]
        for v in k.m.bm.verts:
            if v not in body:
                v.co = pivot + (v.co - pivot) * HEAD_SIZE
        j["jaw"] = pivot + (j["jaw"] - pivot) * HEAD_SIZE

    k.part("torso")
    k.rock((0.4, 0.29, 0.26), (0.0, -0.05, 0.9), SKIN, seed=3, cuts=3, rough=0.04)  # shoulders
    k.rock((0.33, 0.24, 0.2), (0.0, -0.13, 1.02), SKIN, seed=8, cuts=3)  # the hump of its back
    k.ball((0.35, 0.32, 0.29), (0.0, 0.05, 0.7), BELLY, sides=11)
    k.lump((0.3, 0.25, 0.14), (0.0, -0.04, 0.52), PELT, sides=8)
    _band(k, (0.0, -0.01, 0.4), (0.0, -0.01, 0.68), 0.5, 0.335, 0.075, HIDE, sides=12)
    k.lump((0.085, 0.05, 0.06), (0.0, 0.33, 0.54), IRON, sides=6)

    def flap(front, width, low, tear):
        def at(u, v):
            z = 0.54 - (0.54 - low) * v - tear * v * v * abs(math.sin(u * 4.1 + front))
            y = front * (0.3 + 0.03 * v - 0.11 * u * u)
            return Vector((u * width * (1.0 - 0.25 * v), y, z))

        m.surface(at, 4, 2, 0.035, mat=PELT)

    flap(1.0, 0.17, 0.27, 0.11)
    flap(-1.0, 0.24, 0.3, 0.1)
    for at, size, lean, seed in (((-0.31, -0.08, 1.11), 0.17, (-0.55, -0.35, 0.8), 0.4),
                                 ((0.27, -0.1, 1.11), 0.12, (0.45, -0.4, 0.8), 2.0),
                                 ((0.0, -0.33, 1.02), 0.17, (0.0, -0.8, 0.6), 1.1)):
        _shards(k, at, size, lean, seed=seed)

    body.update(k.m.bm.verts)
    k.part("head")
    _maw(k)
    k.part("head")
    _teeth(k, True)
    k.part("jaw")
    _teeth(k, False)
    k.lump((0.12, 0.09, 0.03), (0.01, HEAD.y + 0.13, MOUTH.z - 0.09), LIP, sides=8)  # the tongue
    k.part("head")
    for s in (-1.0, 1.0):
        # A brow that is all it has to frown with, low in the middle.
        k.tube([(s * 0.02, HEAD.y + 0.31, HEAD.z + 0.15), (s * 0.15, HEAD.y + 0.295, HEAD.z + 0.215),
                (s * 0.31, HEAD.y + 0.19, HEAD.z + 0.19)], 0.06, HORN, sides=5)
        k.stud((s * 0.055, HEAD.y + 0.318, HEAD.z + 0.085), 0.018, 0.022, 0.014, MAW, sides=5)  # nostrils
        root = HEAD + Vector((s * 0.235, -0.03, 0.275))
        bend = root + Vector((s * 0.11, -0.03, 0.17))
        top = bend + Vector((s * 0.035, 0.02, 0.2))
        tip = top + Vector((-s * 0.03, 0.06, 0.16))
        m.limb(root - Vector((s * 0.03, 0.0, 0.07)), bend, 0.125, 0.082, mat=HORN, segments=7)
        m.limb(bend, top, 0.085, 0.052, mat=HORN, segments=7)
        m.limb(top, tip, 0.052, 0.004, mat=RIME, segments=6)
        _band(k, root, bend, 0.22, 0.125, 0.05, HIDE, sides=8)
        # ears: flat leaves out to the sides, drooping a little at the end
        base = HEAD + Vector((s * 0.37, -0.01, 0.0))
        out = base + Vector((s * 0.3, -0.07, 0.0))
        _loft(k, [[base + Vector((0.0, -0.04, -0.09)), base + Vector((0.0, 0.04, -0.09)),
                   base + Vector((0.0, 0.04, 0.09)), base + Vector((0.0, -0.04, 0.09))],
                  [base.lerp(out, 0.55) + Vector((0.0, -0.022, -0.07)), base.lerp(out, 0.55) + Vector((0.0, 0.022, -0.07)),
                   base.lerp(out, 0.55) + Vector((0.0, 0.022, 0.085)), base.lerp(out, 0.55) + Vector((0.0, -0.022, 0.085))],
                  [out + Vector((0.0, -0.006, -0.008)), out + Vector((0.0, 0.006, -0.008)),
                   out + Vector((0.0, 0.006, 0.014)), out + Vector((0.0, -0.006, 0.014))]], [SKIN, SKIN])
        k.tube([base + Vector((s * 0.03, 0.04, 0.0)), base.lerp(out, 0.45) + Vector((0.0, 0.03, 0.01)),
                base.lerp(out, 0.82) + Vector((0.0, 0.0, 0.004))], 0.032, LIP, sides=4)
    for x, y, size in ((-0.09, -0.06, 0.1), (0.06, -0.19, 0.13)):  # rime on the crown
        k.lump((size, size * 0.85, 0.035), (x, HEAD.y + y, HEAD.z + 0.355 - y * y * 1.2), RIME, sides=6)
    big_head()

    # Short bowed legs and broad three-toed feet.
    for side, s in (("l", -1.0), ("r", 1.0)):
        hip = Vector((s * 0.2, -0.04, 0.53))
        knee = Vector((s * 0.29, 0.09, 0.32))
        ankle = Vector((s * 0.3, -0.04, 0.13))
        j["hip_" + side], j["knee_" + side], j["ankle_" + side] = hip, knee, ankle
        k.part("thigh_" + side)
        k.stub(hip, knee, 0.15, 0.115, SKIN, sides=7)
        k.part("shin_" + side)
        k.stub(knee, ankle, 0.11, 0.09, SKIN, sides=7)
        k.lump((0.095, 0.1, 0.09), knee + Vector((0.0, 0.03, 0.0)), BELLY, sides=7)
        k.part("foot_" + side)
        k.rock((0.14, 0.17, 0.09), (s * 0.31, 0.05, 0.085), SKIN, seed=12 + int(s), cuts=4, rough=0.03)
        for t, reach in ((-0.09, 0.14), (0.0, 0.18), (0.09, 0.14)):
            root = Vector((s * 0.31 + t, 0.13, 0.07))
            k.stub(root, root + Vector((t * 0.5, reach * 0.62, -0.025)), 0.052, 0.042, BELLY, sides=5)
            k.m.limb(root + Vector((t * 0.5, reach * 0.66, -0.028)), root + Vector((t * 0.7, reach, -0.062)), 0.03,
                     0.004, mat=HORN, segments=4)

    # The great arm, on its left, in two spiked bands.
    shoulder, elbow, fist = Vector((-0.42, -0.04, 0.99)), Vector((-0.66, 0.02, 0.73)), Vector((-0.69, 0.22, 0.43))
    j["shoulder_l"], j["elbow_l"], j["wrist_l"] = shoulder, elbow, fist
    k.part("arm_l")
    k.rock((0.19, 0.17, 0.16), shoulder + Vector((-0.02, 0.0, 0.02)), SKIN, seed=21, cuts=4, rough=0.04,
           moss=None)
    k.stub(shoulder, elbow, 0.12, 0.11, SKIN, sides=7)
    _shards(k, shoulder + Vector((-0.05, -0.03, 0.12)), 0.13, (-0.5, -0.1, 0.85), seed=4.0)
    k.part("fore_l")
    k.stub(elbow, fist, 0.115, 0.15, SKIN, sides=8)
    for t, r in ((0.3, 0.155), (0.68, 0.178)):
        _band(k, elbow, fist, t, r, 0.095, HIDE)
        _spikes(k, elbow, fist, t, r, 0.12, WORN, (95.0, 150.0, 205.0, 260.0), thick=0.048)
    k.lump((0.17, 0.16, 0.14), fist + Vector((0.0, 0.03, -0.02)), SKIN, sides=9)
    for x, y in ((-0.1, 0.11), (0.0, 0.15), (0.1, 0.11)):
        knuckle = fist + Vector((x, y, -0.04))
        tip = knuckle + Vector((x * 0.25, 0.04, -0.15))
        k.stub(knuckle, tip, 0.06, 0.048, SKIN, sides=5)
        k.m.limb(tip - Vector((0.0, 0.0, 0.01)), tip + Vector((0.0, -0.01, -0.1)), 0.038, 0.004, mat=HORN, segments=5)
    thumb = fist + Vector((0.12, 0.02, -0.05))
    k.stub(thumb, thumb + Vector((0.05, 0.09, -0.1)), 0.06, 0.045, SKIN, sides=5)

    # The other arm, and the sledge it drags.
    shoulder, elbow, fist = Vector((0.4, -0.04, 0.98)), Vector((0.6, -0.1, 0.74)), Vector((0.66, -0.06, 0.47))
    j["shoulder_r"], j["elbow_r"], j["wrist_r"] = shoulder, elbow, fist
    k.part("arm_r")
    k.rock((0.15, 0.14, 0.13), shoulder, SKIN, seed=22, cuts=3, rough=0.04)
    k.stub(shoulder, elbow, 0.1, 0.09, SKIN, sides=7)
    k.part("fore_r")
    k.stub(elbow, fist, 0.095, 0.105, SKIN, sides=7)
    _band(k, elbow, fist, 0.66, 0.12, 0.09, HIDE)
    k.lump((0.11, 0.11, 0.105), fist, SKIN, sides=8)
    for z in (0.035, -0.045):
        k.tube([fist + Vector((0.07, 0.07, z)), fist + Vector((-0.04, 0.11, z - 0.01)),
                fist + Vector((-0.09, 0.03, z - 0.02))], 0.035, SKIN, sides=4)

    head = Vector((0.86, -0.62, 0.19))
    j["grip"] = fist.copy()
    j["sledge"] = head.copy()
    k.part("hammer")
    way = (head - fist).normalized()
    butt = fist - way * 0.2
    m.limb(butt, head, 0.045, 0.052, mat=HIDE, segments=7)
    k.lump((0.062, 0.062, 0.062), butt, IRON, sides=6)
    _band(k, butt, head, 0.5, 0.062, 0.05, WRAP, sides=7)
    _band(k, butt, head, 0.82, 0.068, 0.07, IRON, sides=7)
    # The head of the sledge lies across the handle: a squared block, its two faces worn bright.
    across = way.cross(Vector((0.0, 0.0, 1.0))).normalized()
    a, b = head - across * 0.27, head + across * 0.27
    _loft(k, [_around(a, b, -0.03, 0.12, 6), _around(a, b, 0.07, 0.175, 6), _around(a, b, 0.2, 0.15, 6),
              _around(a, b, 0.8, 0.15, 6), _around(a, b, 0.93, 0.175, 6), _around(a, b, 1.03, 0.12, 6)],
          [WORN, IRON, IRON, IRON, WORN], caps=(WORN, WORN))
    _band(k, a, b, 0.5, 0.172, 0.085, WORN, sides=6)
    k.lump((0.17, 0.15, 0.05), head + Vector((0.01, 0.0, 0.145)), RIME, sides=7)
    _shards(k, head + Vector((0.0, -0.01, 0.15)), 0.09, (0.2, -0.3, 1.0), seed=1.7)
    k.close()


# ---------------------------------------------------------------- the gaunt rimeling

# The blade's spine, from its hand up and inwards over the back, on the right side; the left mirrors x.
BLADE = ((0.86, 0.39, 1.3), (0.97, 0.27, 1.68), (0.95, 0.12, 2.08), (0.8, -0.02, 2.45), (0.55, -0.12, 2.73),
         (0.24, -0.17, 2.9))
BLADE_WIDE = (0.09, 0.135, 0.13, 0.112, 0.08, 0.004)


def _blade(k, s):
    """A long curved blade of black iron with an edge of ice along the outside of its curve."""
    pts = [Vector((s * x, y, z)) for x, y, z in BLADE]
    rings = []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        flat = Vector((0.0, 1.0, 0.0))
        flat = (flat - d * flat.dot(d)).normalized()
        out = d.cross(flat).normalized()
        if out.dot(Vector((s, 0.0, 0.4))) < 0.0:
            out = -out
        w = BLADE_WIDE[i]
        t = 0.036 * min(1.0, w / 0.08)
        # edge, flat before, ridge, spine, ridge behind, flat behind
        rings.append([p + out * w, p + out * w * 0.45 + flat * t, p - out * w * 0.45 + flat * t * 1.15,
                      p - out * w * 0.75, p - out * w * 0.45 - flat * t * 1.15, p + out * w * 0.45 - flat * t])
    verts = [_ring(k, r) for r in rings]
    faces = [(k.m.bm.faces.new(list(reversed(verts[0]))), STEEL), (k.m.bm.faces.new(verts[-1]), EDGE)]
    mats = (EDGE, STEEL, STEEL, STEEL, STEEL, EDGE)
    for low, high in zip(verts, verts[1:]):
        for j in range(6):
            faces.append((k.m.bm.faces.new([low[j], low[(j + 1) % 6], high[(j + 1) % 6], high[j]]), mats[j]))
    for f, mat in faces:
        f.material_index = k.m._index(mat, mat)
        f.smooth = True


def blades(m):
    """A hunched ragged thing on thin bent legs: a small dark face with two pale eyes hung low before its chest, long
    arms and two long blades raised like horns over its back."""
    k = _kit(m, 0.16, 1.4)
    j = k.joints
    j["hips"] = Vector((0.0, -0.08, 1.02))
    j["chest"] = Vector((0.0, -0.13, 1.33))
    j["neck"] = Vector((0.0, 0.06, 1.62))

    k.part("torso")
    k.rock((0.23, 0.17, 0.16), (0.0, -0.08, 1.04), RAG, seed=31, cuts=4)
    k.stub((0.0, -0.09, 1.08), (0.0, -0.17, 1.42), 0.13, 0.15, NIGHT, sides=8)
    _band(k, (0.0, -0.08, 0.9), (0.0, -0.09, 1.2), 0.55, 0.235, 0.08, WRAP, sides=10)

    def rag(x, y, z, width, drop, tear, mat, lean=0.0, sag=0.05, spread=0.0):
        """A hanging piece of cloth with a torn lower edge, `spread` metres further out at the bottom than at the top."""
        teeth = (0.75, 0.0, 1.0, 0.15, 0.6)

        def at(u, v):
            torn = tear * v * v * teeth[int(round((u + 1.0) * 2.0))]
            return Vector((x + u * width * (1.0 - 0.45 * v) + spread * v,
                           y + lean * v - sag * u * u * (1.0 if y > 0 else -1.0), z - drop * v - torn))

        m.surface(at, 4, 2, 0.03, mat=mat)

    rag(0.02, 0.12, 1.02, 0.15, 0.34, 0.14, WRAP, lean=0.05)
    rag(-0.15, 0.08, 1.02, 0.09, 0.24, 0.1, HIDE, lean=0.03)
    rag(0.0, -0.27, 1.06, 0.24, 0.4, 0.2, RAG, lean=-0.06)
    # A short blade in its sheath, lashed across the hips.
    a, b = Vector((-0.56, -0.16, 1.2)), Vector((0.56, -0.05, 0.96))
    m.limb(a, b, 0.052, 0.042, mat=NIGHT, segments=6)
    for t, r in ((0.07, 0.066), (0.9, 0.053)):
        _band(k, a, b, t, r, 0.065, WRAP, sides=6)
    k.lump((0.06, 0.06, 0.06), a, WORN, sides=6)

    k.part("chest")
    k.rock((0.34, 0.26, 0.27), (0.0, -0.13, 1.53), RAG, seed=41, cuts=5, rough=0.06)
    m.rock((0.43, 0.3, 0.23), (0.0, -0.1, 1.77), mat=RAG, seed=47, cuts=5, rough=0.07, regions=_frosted(5, 0.62))
    _band(k, (0.0, -0.13, 1.33), (0.0, -0.13, 1.62), 0.4, 0.3, 0.09, HIDE, sides=10)
    # The mantle: torn cloth hanging off the hump, before and behind.
    for x, w, drop, spread in ((-0.3, 0.13, 0.3, -0.09), (0.31, 0.12, 0.24, 0.1)):
        rag(x, 0.11, 1.76, w, drop, 0.2, RAG, lean=0.05, spread=spread)
    rag(0.0, -0.38, 1.82, 0.36, 0.62, 0.24, RAG, lean=-0.09)
    rag(-0.21, -0.34, 1.7, 0.16, 0.72, 0.16, NIGHT, lean=-0.14)
    for at, size, lean, seed in (((-0.2, -0.24, 1.94), 0.25, (-0.35, -0.55, 0.75), 0.6),
                                 ((0.15, -0.3, 1.9), 0.19, (0.3, -0.7, 0.65), 1.9)):
        _shards(k, at, size, lean, seed=seed)

    k.part("head")
    head = Vector((0.0, 0.3, 1.45))
    k.stub((0.0, 0.0, 1.66), head + Vector((0.0, -0.08, 0.07)), 0.085, 0.085, NIGHT, sides=7)
    k.ball((0.18, 0.165, 0.19), head, NIGHT, sides=12, bands=5)
    m.limb(head + Vector((0.0, 0.02, -0.1)), head + Vector((0.0, 0.11, -0.27)), 0.11, 0.022, mat=NIGHT, segments=7)
    for s in (-1.0, 1.0):
        # Two pale eyes, long and slanted, narrowed towards the nose.
        k.stud(head + Vector((s * 0.084, 0.162, -0.006)), 0.072, 0.034, 0.022, EYE, sides=8, roll=-s * 30.0)
        k.tube([head + Vector((s * 0.012, 0.19, 0.008)), head + Vector((s * 0.09, 0.185, 0.064)),
                head + Vector((s * 0.165, 0.11, 0.092))], 0.028, NIGHT, sides=4)  # the brow's edge
    # A hood of the same rag, pulled low.
    m.rock((0.215, 0.19, 0.14), head + Vector((0.0, -0.05, 0.14)), mat=RAG, seed=53, cuts=4, rough=0.05,
           regions=_frosted(9, 0.75))
    for s in (-1.0, 1.0):
        rag(s * 0.18, 0.28, 1.55, 0.065, 0.16, 0.17, RAG, lean=0.02, sag=0.0, spread=s * 0.07)

    for side, s in (("l", -1.0), ("r", 1.0)):
        shoulder, elbow, fist = Vector((s * 0.38, -0.08, 1.72)), Vector((s * 0.78, -0.02, 1.43)), \
            Vector((s * 0.86, 0.39, 1.16))
        j["shoulder_" + side], j["elbow_" + side], j["wrist_" + side] = shoulder, elbow, fist
        k.part("arm_" + side)
        m.rock((0.17, 0.16, 0.14), shoulder, mat=RAG, seed=60 + int(s), cuts=4, rough=0.06,
               regions=_frosted(int(s) + 3, 0.7))
        k.stub(shoulder, elbow, 0.092, 0.076, NIGHT, sides=7)
        k.lump((0.095, 0.095, 0.095), elbow, RAG, sides=7)
        k.m.limb(elbow, elbow + Vector((s * 0.13, -0.13, -0.03)), 0.06, 0.004, mat=HORN, segments=5)
        k.part("fore_" + side)
        k.stub(elbow, fist, 0.076, 0.096, NIGHT, sides=7)
        for t, r in ((0.45, 0.103), (0.72, 0.117)):
            _band(k, elbow, fist, t, r, 0.085, WRAP if s < 0 else HIDE)
        k.lump((0.105, 0.11, 0.11), fist, NIGHT, sides=8)
        for z in (0.05, -0.035):
            k.tube([fist + Vector((s * 0.085, 0.045, z)), fist + Vector((s * 0.0, 0.125, z - 0.01)),
                    fist + Vector((-s * 0.085, 0.06, z - 0.02))], 0.033, NIGHT, sides=4)

        k.part("blade_" + side)
        low = Vector((s * 0.88, 0.42, 0.88))
        base = Vector((s * 0.86, 0.39, 1.27))
        k.m.limb(low, base, 0.045, 0.047, mat=NIGHT, segments=7)
        for t in (0.2, 0.5):
            _band(k, low, base, t, 0.058, 0.045, WRAP, sides=6)
        k.lump((0.062, 0.062, 0.05), low, WORN, sides=6)
        k.stud(base, 0.11, 0.05, 0.075, IRON, sides=8)
        k.lump((0.115, 0.085, 0.035), base, IRON, sides=6)
        _blade(k, s)

        hip, knee, ankle = Vector((s * 0.17, -0.08, 1.01)), Vector((s * 0.52, 0.16, 0.68)), \
            Vector((s * 0.57, -0.11, 0.22))
        j["hip_" + side], j["knee_" + side], j["ankle_" + side] = hip, knee, ankle
        k.part("thigh_" + side)
        k.stub(hip, knee, 0.11, 0.08, NIGHT, sides=7)
        k.stub(hip, hip.lerp(knee, 0.5), 0.128, 0.104, RAG, sides=7)
        k.part("shin_" + side)
        k.stub(knee, ankle, 0.078, 0.064, NIGHT, sides=7)
        k.lump((0.088, 0.092, 0.092), knee, RAG, sides=7)
        k.m.limb(knee + Vector((0.0, 0.02, 0.0)), knee + Vector((s * 0.06, 0.17, 0.08)), 0.055, 0.004, mat=HORN,
                 segments=5)
        _band(k, knee, ankle, 0.72, 0.085, 0.09, WRAP, sides=8)
        k.part("foot_" + side)
        pad = Vector((s * 0.62, 0.06, 0.06))
        k.stub(ankle, pad, 0.068, 0.075, NIGHT, sides=6)
        for t, reach in ((-0.11, 0.24), (0.02, 0.3), (0.13, 0.2)):
            tip = pad + Vector((s * t * 1.3, reach, -0.045))
            k.stub(pad, pad.lerp(tip, 0.72) + Vector((0.0, 0.0, 0.035)), 0.052, 0.038, NIGHT, sides=4)
            k.m.limb(pad.lerp(tip, 0.7) + Vector((0.0, 0.0, 0.032)), tip, 0.034, 0.004, mat=HORN, segments=3)
        k.m.limb(pad, pad + Vector((0.0, -0.16, -0.045)), 0.05, 0.004, mat=HORN, segments=4)
    k.close()
