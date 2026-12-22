"""The planet guardian (the first planet's boss): a tall beast on digitigrade legs, half fauna and half native
technology. Its right side (+X) grew: dark hide, chitin, horn, an antler and a claw, lit acid green and
yellow. Its left side (-X) was built: alloy plates, pistons, a siege fist and an antenna, lit orange and
magenta. A halo ring on its back, half grown and half built, carries three emitters. No red: that is the
colour of danger telegraphs.

Modelled in metres at its size in the game (the top is the 5.5 of its definition, so the game does not scale
it). Every part is rigid and belongs to one bone (BONES), stored per vertex for guardian_anim.py.
Blender space: front +Y, up +Z, the creature's right is +X.
"""

from mathutils import Matrix, Vector

HEIGHT = 5.5

# Materials: (linear RGB, emission). Used in the game as they are (not the recoloured "body" and "neon").
MATERIALS = {
    "hide": ((0.026, 0.045, 0.04), 0.0),
    "chitin_plate": ((0.075, 0.11, 0.07), 0.0),
    "alloy": ((0.035, 0.03, 0.05), 0.0),
    "alloy_plate": ((0.12, 0.095, 0.14), 0.0),
    "horn": ((0.4, 0.36, 0.22), 0.0),
    "bio_green": ((0.32, 0.95, 0.04), 1.5),
    "bio_gold": ((0.95, 0.78, 0.04), 1.3),
    "tech_amber": ((1.0, 0.36, 0.015), 1.6),
    "tech_magenta": ((0.8, 0.02, 0.7), 1.7),
}

# Joints of the right side; the left one mirrors x. The animation poses these.
HIP = Vector((0.75, -0.25, 2.55))
KNEE = Vector((1.12, 0.5, 1.75))
HOCK = Vector((1.18, -0.48, 0.92))
PAW = Vector((1.22, -0.02, 0.24))
SHOULDER = Vector((1.38, 0.1, 3.95))
ELBOW = Vector((1.94, -0.18, 2.9))
WRIST = Vector((2.0, 0.36, 1.86))

PELVIS = Vector((0.0, -0.25, 2.55))
WAIST = Vector((0.0, -0.12, 2.98))
NECK = Vector((0.0, 0.5, 4.14))
HEAD = Vector((0.0, 1.12, 4.46))
JAW = Vector((0.0, 1.14, 4.3))
HUB = Vector((0.0, -1.02, 4.22))  # the halo turns about the Y axis through here
RING = 1.08
TAIL = [Vector((0.0, -0.5, 2.5)), Vector((0.0, -1.15, 2.0)), Vector((0.0, -1.62, 1.42)),
        Vector((0.0, -2.0, 1.0))]
TAIL_END = Vector((0.0, -2.5, 0.92))

SIDES = {"r": 1.0, "l": -1.0}
BONES = ["pelvis", "chest", "neck", "head", "jaw", "ring", "tail_0", "tail_1", "tail_2", "tail_3"] + [
    "%s_%s" % (part, side) for side in SIDES for part in ("upper", "fore", "hand", "thigh", "shin", "meta", "paw")]
BONE_LAYER = "bone"
HEAD_SCALE = 1.22  # the skull and jaw, about HEAD


def mirror(v, s):
    return Vector((v.x * s, v.y, v.z))


def build(m):
    """Adds the guardian's parts to the Model `m` (build_models.py)."""
    m.sharp_angle = 62.0  # soft facets: fewer vertex ids, so a smaller animation texture
    m.ao = 0.55
    m.ao_distance = 0.35
    layer = m.bm.verts.layers.int.new(BONE_LAYER)

    def bone(name):
        """Gives every vertex added since the last call to bone `name`."""
        index = BONES.index(name) + 1
        for v in m.bm.verts:
            if v[layer] == 0:
                v[layer] = index

    _hips(m, bone)
    _chest(m, bone)
    _head(m, bone)
    _halo(m, bone)
    _tail(m, bone)
    _living_arm(m, bone)
    _built_arm(m, bone)
    _living_leg(m, bone)
    _built_leg(m, bone)


def _spike(m, base, tip, radius, mat="horn", segments=3):
    m.limb(base, tip, radius, 0.0, mat=mat, segments=segments)  # a point: fewer vertex ids


def _gem(m, at, size, mat):
    """A small glowing stud."""
    m.blob((size, size, size), at, mat=mat, detail=1)


def _grow(m, bone, name):
    """Gives the new parts to bone `name`, scaled by HEAD_SCALE about the head."""
    layer = m.bm.verts.layers.int[BONE_LAYER]
    for v in m.bm.verts:
        if v[layer] == 0:
            v.co = HEAD + (v.co - HEAD) * HEAD_SCALE
    bone(name)


def _hips(m, bone):
    m.rock((0.72, 0.52, 0.42), PELVIS, mat="hide", seed=2, cuts=4)
    m.rounded_box((0.62, 0.75, 0.42), (-0.42, -0.25, 2.56), 0.1, rot=(0, 8, 0), mat="alloy_plate", segments=1)
    m.rock((0.42, 0.46, 0.34), (0.42, -0.25, 2.56), mat="chitin_plate", seed=5, cuts=4, detail=1)
    m.cone(0.3, 0.05, 0.55, (0.0, 0.14, 2.22), rot=(180, 0, 0), mat="alloy", segments=5, scale=(1.3, 0.6, 1))
    _gem(m, (0.0, 0.29, 2.52), 0.1, "bio_gold")
    bone("pelvis")


def _chest(m, bone):
    # waist: a thin spine in a sleeve of ribs, so the chest can twist above the hips
    m.limb((0, -0.2, 2.6), (0, 0.0, 3.35), 0.34, 0.45, mat="hide", segments=7)
    for z, w in ((2.86, 0.44), (3.08, 0.52)):
        m.cone(w, w * 0.9, 0.12, (0.0, -0.14 + (z - 2.86) * 0.4, z), mat="alloy", segments=8, scale=(1, 0.8, 1))
    # ribcage: hide on the living half, plates on the built one
    m.rock((0.86, 0.66, 0.72), (0.34, 0.08, 3.7), rot=(-8, -8, 0), mat="hide", seed=11, cuts=4)
    m.rock((0.62, 0.3, 0.4), (0.55, 0.56, 3.9), rot=(-12, -12, 10), mat="chitin_plate", seed=12, cuts=5, detail=1)
    m.rock((0.42, 0.25, 0.25), (0.42, 0.56, 3.38), rot=(10, -20, 8), mat="chitin_plate", seed=13, cuts=5, detail=1)
    m.rounded_box((1.12, 1.02, 1.0), (-0.55, 0.04, 3.74), 0.2, rot=(-6, 8, 0), mat="alloy", segments=1)
    m.rounded_box((0.82, 0.24, 0.55), (-0.62, 0.56, 3.93), 0.07, rot=(-12, 8, -10), mat="alloy_plate", segments=1)
    m.rounded_box((0.56, 0.2, 0.26), (-0.55, 0.57, 3.38), 0.05, rot=(10, 16, -8), mat="alloy_plate", segments=1)
    for i, z in enumerate((3.64, 3.5)):
        m.box((0.46 - i * 0.1, 0.1, 0.05), (-0.62 + i * 0.05, 0.6, z), rot=(0, 10, -10), mat="tech_amber")
    # the hump both halves share
    m.rock((0.82, 0.55, 0.5), (0.0, -0.28, 4.1), rot=(18, 0, 0), mat="hide", seed=14, cuts=4)
    for i in range(3):  # back spines of the living half, vents of the built one
        _spike(m, (0.3 + 0.2 * i, -0.45, 4.25 - 0.16 * i), (0.55 + 0.32 * i, -0.95, 4.68 - 0.24 * i), 0.14)
        m.box((0.16, 0.28, 0.42), (-0.42 - 0.26 * i, -0.58, 4.2 - 0.14 * i), rot=(32, -14 * i, 0), mat="alloy_plate")
        m.box((0.06, 0.06, 0.36), (-0.42 - 0.26 * i, -0.74, 4.19 - 0.14 * i), rot=(32, -14 * i, 0), mat="tech_amber")
    # the heart: a reactor grown into the breastbone
    heart = Vector((0.0, 0.7, 3.66))
    m.cone(0.42, 0.34, 0.24, heart - Vector((0, 0.06, 0)), rot=(-90, 0, 0), mat="alloy_plate", segments=6)
    m.blob((0.26, 0.2, 0.26), heart + Vector((0, 0.06, 0)), mat="bio_gold", detail=2)
    for dx, dz in ((0.36, 0.2), (0.36, -0.2), (-0.36, 0.2), (-0.36, -0.2)):
        m.limb(heart + Vector((dx * 0.7, 0.02, dz * 0.7)), heart + Vector((dx * 1.5, -0.08, dz * 1.6)), 0.05, 0.035,
               mat="bio_green" if dx > 0 else "tech_magenta")
    for x, y, z, size in ((0.82, 0.68, 4.02, 0.11), (0.98, 0.54, 3.72, 0.09), (0.72, 0.68, 3.52, 0.07)):
        _gem(m, (x, y, z), size, "bio_green")
    bone("chest")


def _head(m, bone):
    m.limb((0, 0.05, 4.0), NECK.lerp(HEAD, 0.55), 0.4, 0.26, mat="hide", segments=7)
    for k in (0.15, 0.55):
        at = Vector((0, 0.05, 4.0)).lerp(HEAD, k)
        m.cone(0.4 - 0.1 * k, 0.3 - 0.1 * k, 0.14, at, rot=(-58, 0, 0), mat="alloy_plate", segments=7)
    bone("neck")
    m.rock((0.36, 0.5, 0.32), HEAD + Vector((0, 0.12, 0.05)), rot=(-12, 0, 0), mat="hide", seed=21, cuts=4, detail=1)
    m.rock((0.26, 0.46, 0.2), HEAD + Vector((0.12, 0.22, 0.22)), rot=(-18, -8, 0), mat="chitin_plate", seed=22,
           cuts=5, detail=1)
    m.rounded_box((0.3, 0.72, 0.16), HEAD + Vector((-0.14, 0.24, 0.24)), 0.05, rot=(-16, 6, 0), mat="alloy_plate", segments=1)
    m.cone(0.2, 0.06, 0.42, HEAD + Vector((0, 0.66, -0.03)), rot=(-102, 0, 0), mat="alloy_plate", segments=5,
           scale=(1.2, 0.7, 1))
    for i in range(3):  # three living eyes, one long optic
        m.blob((0.075, 0.09, 0.05), HEAD + Vector((0.3, 0.42 - 0.17 * i, 0.08 - 0.015 * i)), mat="bio_green")
    m.box((0.1, 0.44, 0.09), HEAD + Vector((-0.34, 0.26, 0.07)), rot=(-12, 0, -8), mat="tech_magenta")
    _grow(m, bone, "head")
    # antler (living) and antenna blade (built): the top of the creature
    root = HEAD + Vector((0.2, -0.02, 0.24))
    fork = Vector((0.74, 0.98, 5.1))
    top = Vector((0.9, 0.72, HEIGHT))
    m.limb(root, fork, 0.12, 0.085, mat="horn", segments=5)
    m.limb(fork - Vector((0.02, 0, 0.04)), top, 0.09, 0.012, mat="horn", segments=5)
    m.limb(fork - Vector((0.03, 0, 0.03)), (1.32, 1.1, 5.3), 0.075, 0.01, mat="horn", segments=5)
    m.limb(root.lerp(fork, 0.5), (0.36, 1.48, 5.18), 0.07, 0.01, mat="horn", segments=4)
    _gem(m, fork, 0.11, "bio_green")
    base = HEAD + Vector((-0.2, -0.04, 0.22))
    mast = Vector((-0.64, 0.8, 5.3))
    m.limb(base, mast, 0.11, 0.06, mat="alloy_plate", segments=4)
    m.box((0.07, 0.34, 0.1), mast + Vector((0, 0.02, -0.02)), mat="alloy")
    m.limb(mast - Vector((0, 0, 0.05)), mast + Vector((-0.1, -0.12, 0.2)), 0.05, 0.02, mat="tech_amber", segments=4)
    _gem(m, base.lerp(mast, 0.55), 0.09, "tech_amber")
    bone("head")
    m.rock((0.24, 0.42, 0.13), JAW + Vector((0, 0.32, -0.04)), rot=(-6, 0, 0), mat="alloy", seed=23, cuts=4, detail=1)
    for s in SIDES.values():
        a = JAW + Vector((s * 0.2, 0.34, 0.0))
        b = JAW + Vector((s * 0.34, 0.78, 0.02))
        m.limb(a, b, 0.075, 0.05, mat="horn", segments=5)
        _spike(m, b - Vector((s * 0.01, 0.02, 0)), JAW + Vector((s * 0.1, 1.08, 0.14)), 0.055)
    m.box((0.22, 0.34, 0.05), JAW + Vector((0, 0.38, 0.08)), mat="bio_gold")
    _grow(m, bone, "jaw")


def _ring_point(angle, radius=RING):
    import math
    return HUB + Vector((math.sin(angle) * radius, 0.0, math.cos(angle) * radius))


def _halo(m, bone):
    import math
    # the shaft from the back, part of the chest
    m.limb((0, -0.45, 4.02), HUB + Vector((0, 0.1, 0)), 0.2, 0.13, mat="alloy", segments=6)
    bone("chest")
    m.cone(0.24, 0.24, 0.22, HUB, rot=(90, 0, 0), mat="alloy_plate", segments=6)
    _gem(m, HUB + Vector((0, -0.14, 0)), 0.12, "bio_gold")
    count = 12
    for i in range(count):
        a, b = math.tau * i / count, math.tau * (i + 1) / count
        built = i >= count // 2  # the left half
        m.limb(_ring_point(a - 0.02), _ring_point(b + 0.02), 0.11, 0.11, mat="alloy_plate" if built else "hide",
               segments=4 if built else 5)
        mid = (a + b) / 2
        at = _ring_point(mid, RING * math.cos(math.pi / count))
        if built:
            m.box((0.3, 0.06, 0.07), at + Vector((0, -0.1, 0)), rot=(0, math.degrees(mid), 0), mat="tech_amber")
        elif i % 2:
            _gem(m, at + Vector((0, -0.08, 0)), 0.1, "bio_green")
    # three emitters on spokes: a turn of a third looks like none
    for k, glow in enumerate(("tech_magenta", "bio_green", "tech_magenta")):
        a = math.tau * (k / 3.0 + 1.0 / 6.0)
        m.limb(HUB, _ring_point(a), 0.065, 0.055, mat="alloy", segments=4)
        m.blob((0.19, 0.19, 0.19), _ring_point(a), mat="alloy_plate")
        _spike(m, _ring_point(a, RING + 0.08), _ring_point(a, RING + 0.34), 0.1, mat=glow)
    bone("ring")


def _tail(m, bone):
    points = TAIL + [TAIL_END]
    radii = [0.34, 0.27, 0.21, 0.16, 0.1]
    for i in range(4):
        a, b = points[i], points[i + 1]
        m.limb(a, b + (b - a) * 0.06, radii[i], radii[i + 1], mat="hide", segments=6)
        mid = (a + b) / 2
        _spike(m, mid + Vector((0, 0, radii[i] * 0.55)), mid + Vector((0, -0.24, radii[i] + 0.3)), 0.1, mat="chitin_plate")
        side = 1.0 if i % 2 == 0 else -1.0  # green and amber in turn down the tail
        _gem(m, mid + Vector((side * radii[i] * 0.86, 0, 0)), 0.075, "bio_green" if side > 0 else "tech_amber")
        if i == 3:
            _spike(m, b, b + Vector((0, -0.32, 0.32)), 0.11)
        bone("tail_%d" % i)


def _living_arm(m, bone):
    sh, el, wr = SHOULDER, ELBOW, WRIST
    m.rock((0.55, 0.56, 0.5), sh + Vector((0.12, 0, 0.08)), rot=(0, 20, 0), mat="chitin_plate", seed=31, cuts=5)
    for dx, dy, dz, length in ((0.34, 0.05, 0.34, 0.62), (0.46, -0.24, 0.12, 0.48), (0.16, -0.3, 0.42, 0.46)):
        base = sh + Vector((dx, dy, dz)) * 0.82
        _spike(m, base, base + Vector((dx, dy * 0.6, dz)).normalized() * length, 0.13)
    _gem(m, sh + Vector((0.34, 0.46, 0.1)), 0.11, "bio_green")
    m.rock_between(sh, el, 0.3, mat="hide", seed=32, detail=1)
    m.rock((0.22, 0.2, 0.34), sh.lerp(el, 0.45) + Vector((0.12, 0.18, 0)), rot=(-20, -25, 0), mat="chitin_plate",
           seed=33, cuts=5, detail=1)
    bone("upper_r")
    m.blob((0.27, 0.27, 0.27), el, mat="chitin_plate")
    _spike(m, el + Vector((0.08, -0.14, 0)), el + Vector((0.3, -0.62, 0.22)), 0.14)
    m.rock_between(el, wr, 0.34, mat="hide", seed=34, detail=1)
    m.rock((0.24, 0.28, 0.46), el.lerp(wr, 0.55) + Vector((0.2, 0.06, 0)), rot=(-28, 4, 0), mat="chitin_plate",
           seed=35, cuts=6, detail=1)
    for k in (0.3, 0.52, 0.74):
        _gem(m, el.lerp(wr, k) + Vector((0.33, 0.04, 0)), 0.09, "bio_gold" if k == 0.52 else "bio_green")
    bone("fore_r")
    m.rock((0.34, 0.34, 0.3), wr + Vector((0.02, 0.06, -0.12)), mat="hide", seed=36, cuts=4, detail=1)
    for i, x in enumerate((-0.24, 0.0, 0.24)):
        a = wr + Vector((x, 0.2, -0.22))
        b = wr + Vector((x * 1.5, 0.52, -0.56))
        m.limb(a, b, 0.12, 0.085, mat="chitin_plate", segments=5)
        _spike(m, b + Vector((0, -0.01, 0.02)), wr + Vector((x * 1.6, 0.44, -1.04 - 0.08 * (i == 1))), 0.09)
    _spike(m, wr + Vector((-0.2, -0.04, -0.16)), wr + Vector((-0.48, 0.3, -0.7)), 0.1)
    _gem(m, wr + Vector((0.1, 0.34, -0.04)), 0.11, "bio_green")
    bone("hand_r")


def _built_arm(m, bone):
    sh, el, wr = mirror(SHOULDER, -1), mirror(ELBOW, -1), mirror(WRIST, -1)
    # the joint ball, deep in the chest's side, and a layered square pauldron
    m.blob((0.42, 0.42, 0.42), sh, mat="alloy")
    m.rounded_box((0.86, 0.98, 0.5), sh + Vector((-0.18, 0, 0.24)), 0.14, rot=(0, -20, 0), mat="alloy_plate", segments=1)
    m.rounded_box((0.62, 0.82, 0.3), sh + Vector((-0.44, 0, -0.06)), 0.07, rot=(0, -38, 0), mat="alloy", segments=1)
    m.box((0.6, 0.08, 0.08), sh + Vector((-0.2, 0.5, 0.26)), rot=(0, -20, 0), mat="tech_magenta")
    for y in (-0.26, 0.06):
        m.cone(0.11, 0.08, 0.5, sh + Vector((-0.34, y, 0.62)), rot=(0, -20, 0), mat="alloy", segments=6)
        m.cone(0.07, 0.07, 0.08, sh + Vector((-0.43, y, 0.86)), rot=(0, -20, 0), mat="tech_amber", segments=6)
    # upper arm: a strut with two pistons
    m.limb(sh, el, 0.2, 0.18, mat="alloy", segments=6)
    for y in (-0.24, 0.24):
        m.limb(sh + Vector((-0.04, y * 0.7, -0.12)), el + Vector((0.04, y * 0.55, 0.12)), 0.06, 0.06,
               mat="alloy_plate", segments=5)
    bone("upper_l")
    m.cone(0.3, 0.3, 0.5, el, rot=(0, 90, 0), mat="alloy_plate", segments=8)
    m.cone(0.16, 0.16, 0.56, el, rot=(0, 90, 0), mat="tech_magenta", segments=8)
    # forearm: the siege block, widening to the fist
    m.limb(el, el.lerp(wr, 0.3), 0.22, 0.3, mat="alloy", segments=6)
    m.limb(el.lerp(wr, 0.22), wr + Vector((0, 0.02, -0.02)), 0.4, 0.52, mat="alloy_plate", segments=6)
    for k in (0.42, 0.68):
        a = el.lerp(wr, k)
        m.limb(a, a + (wr - el).normalized() * 0.1, 0.55, 0.57, mat="tech_amber" if k > 0.5 else "tech_magenta",
               segments=6)
    m.rounded_box((0.18, 0.44, 0.7), el.lerp(wr, 0.55) + Vector((-0.45, 0, 0)), 0.05, rot=(-28, 0, 0), mat="alloy", segments=1)
    bone("fore_l")
    m.rounded_box((0.72, 0.66, 0.42), wr + Vector((0, 0.1, -0.16)), 0.12, rot=(-26, 0, 0), mat="alloy", segments=1)
    for x, y in ((-0.22, 0.3), (0.22, 0.3), (0.0, -0.08)):
        a = wr + Vector((x, y, -0.3))
        b = wr + Vector((x * 1.35, y + 0.2, -0.66))
        m.limb(a, b, 0.14, 0.1, mat="alloy_plate", segments=4)
        _spike(m, b + Vector((0, -0.01, 0.03)), wr + Vector((x * 0.9, y + 0.12, -1.1)), 0.11, mat="alloy_plate")
    m.blob((0.2, 0.2, 0.2), wr + Vector((0, 0.16, -0.38)), mat="tech_magenta", detail=2)
    bone("hand_l")


def _living_leg(m, bone):
    hip, knee, hock, paw = HIP, KNEE, HOCK, PAW
    m.blob((0.34, 0.34, 0.34), hip, mat="hide")
    m.rock_between(hip, knee, 0.38, mat="hide", seed=41, detail=1)
    m.rock((0.24, 0.34, 0.44), hip.lerp(knee, 0.45) + Vector((0.2, 0.08, 0.08)), rot=(40, 10, 0),
           mat="chitin_plate", seed=42, cuts=6, detail=1)
    _gem(m, hip.lerp(knee, 0.5) + Vector((0.42, 0.1, 0.06)), 0.09, "bio_green")
    bone("thigh_r")
    m.blob((0.24, 0.24, 0.24), knee, mat="chitin_plate")
    _spike(m, knee + Vector((0, 0.14, 0)), knee + Vector((0.08, 0.56, 0.24)), 0.13)
    m.rock_between(knee, hock, 0.24, mat="hide", seed=43, detail=1)
    bone("shin_r")
    m.blob((0.18, 0.18, 0.18), hock, mat="chitin_plate")
    _spike(m, hock + Vector((0, -0.1, 0)), hock + Vector((0, -0.46, 0.18)), 0.09)
    m.limb(hock, paw, 0.16, 0.19, mat="chitin_plate", segments=6)
    for k in (0.45,):
        _gem(m, hock.lerp(paw, k) + Vector((0.18, 0.02, 0)), 0.06, "bio_gold")
    bone("meta_r")
    m.rock((0.36, 0.42, 0.24), paw + Vector((0, 0.12, -0.03)), mat="hide", seed=44, cuts=4, detail=1)
    for x in (-0.24, 0.0, 0.24):
        a = paw + Vector((x, 0.34, -0.06))
        m.limb(a, a + Vector((x * 0.3, 0.3, -0.08)), 0.13, 0.09, mat="chitin_plate", segments=5)
        _spike(m, a + Vector((x * 0.3, 0.28, -0.08)), Vector((paw.x + x * 1.5, paw.y + 0.94, 0.0)), 0.085)
    bone("paw_r")


def _built_leg(m, bone):
    hip, knee, hock, paw = (mirror(v, -1) for v in (HIP, KNEE, HOCK, PAW))
    m.cone(0.33, 0.33, 0.44, hip, rot=(0, 90, 0), mat="alloy_plate", segments=8)
    m.cone(0.15, 0.15, 0.5, hip, rot=(0, 90, 0), mat="tech_amber", segments=8)
    m.limb(hip, knee, 0.27, 0.19, mat="alloy", segments=6)
    m.rounded_box((0.2, 0.52, 0.8), hip.lerp(knee, 0.45) + Vector((-0.24, 0.04, 0.04)), 0.07, rot=(-43, 0, 0),
                  mat="alloy_plate", segments=1)
    m.box((0.05, 0.1, 0.56), hip.lerp(knee, 0.45) + Vector((-0.36, 0.05, 0.05)), rot=(-43, 0, 0), mat="tech_amber")
    bone("thigh_l")
    m.cone(0.22, 0.22, 0.38, knee, rot=(0, 90, 0), mat="alloy_plate", segments=8)
    m.cone(0.1, 0.1, 0.44, knee, rot=(0, 90, 0), mat="tech_magenta", segments=6)
    m.rounded_box((0.34, 0.2, 0.4), knee + Vector((0, 0.24, 0.04)), 0.06, rot=(-20, 0, 0), mat="alloy_plate", segments=1)
    m.limb(knee, hock, 0.18, 0.13, mat="alloy", segments=6)
    m.limb(knee + Vector((-0.16, -0.1, -0.04)), hock + Vector((-0.12, -0.02, 0.1)), 0.06, 0.06, mat="alloy_plate",
           segments=5)
    bone("shin_l")
    m.cone(0.16, 0.16, 0.34, hock, rot=(0, 90, 0), mat="alloy_plate", segments=7)
    m.limb(hock, paw, 0.15, 0.2, mat="alloy_plate", segments=4)
    m.box((0.06, 0.06, 0.5), hock.lerp(paw, 0.5) + Vector((-0.17, 0.02, 0)), rot=(33, 0, 0), mat="tech_magenta")
    bone("meta_l")
    m.rounded_box((0.66, 0.74, 0.3), paw + Vector((0, 0.14, -0.08)), 0.09, mat="alloy", segments=1)
    m.box((0.5, 0.06, 0.07), paw + Vector((0, 0.52, -0.08)), mat="tech_amber")
    for x in (-0.2, 0.2):
        m.limb(paw + Vector((x, 0.44, -0.08)), Vector((paw.x + x * 1.3, paw.y + 0.88, 0.05)), 0.13, 0.05,
               mat="alloy_plate", segments=4)
    m.limb(paw + Vector((0, -0.16, -0.06)), Vector((paw.x, paw.y - 0.52, 0.05)), 0.12, 0.05, mat="alloy_plate",
           segments=4)
    bone("paw_l")
