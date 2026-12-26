"""The Rime Knight, the boss of the Frozen Reach (mods/core/frozen_knight.gd): something that stood at the pass too
long, and grew a harness of black ice and rock. A tall figure thin at the waist and the shins, on legs that run to
points; heavy square shoulders, a stiff torn cloak in two halves that stands off the body, a long thin blade held well
away from it. Where a head would be stands a wreath of thorns round a dark hollow, and one dim light deep in it.

Everything is matt, with a dull rime only on what faces the sky. Every part is tagged with the bone that moves it
(army.Kit); frozen_knight_anim.py moves them. The model is about 9 m. The light is a "charge" material, so the game
brightens it before a blow and as the knight is worn down. Blender space: front +Y, up +Z, its right is +X.
"""

import math

import bmesh
from mathutils import Matrix, Vector

from army import Kit, mottle
from frozen_fauna import _band, _loft

PLATE = "frozen_knight_plate"
ROCK = "frozen_knight_rock"
ICE = "frozen_knight_ice"
RIME = "frozen_knight_rime"
STEEL = "frozen_knight_steel"
EDGE = "frozen_knight_edge"
CLOAK = "frozen_knight_cloak"
HEM = "frozen_knight_hem"
BAND = "frozen_knight_band"
VOID = "frozen_knight_void"
LIGHT = "charge_frozen_knight"

# Slate and black, matt. Little red in any of them: the planet's low sun is red, and would turn a warmer black to rust.
MATERIALS = {
    PLATE: ((0.036, 0.048, 0.066), 0.0),
    ROCK: ((0.026, 0.029, 0.036), 0.0),
    ICE: ((0.07, 0.1, 0.13), 0.0),
    RIME: ((0.25, 0.3, 0.35), 0.0),
    STEEL: ((0.12, 0.16, 0.2), 0.0),
    EDGE: ((0.34, 0.41, 0.47), 0.0),
    CLOAK: ((0.022, 0.026, 0.038), 0.0),
    HEM: ((0.075, 0.095, 0.12), 0.0),
    BAND: ((0.085, 0.07, 0.062), 0.0),
    VOID: ((0.002, 0.003, 0.006), 0.0),
    LIGHT: ((0.2, 0.42, 0.62), 0.55),
}

HEAD = Vector((0.0, 0.1, 7.85))
# The blade: from the fist, held well out from the body, down to a point just over the ground.
GRIP = Vector((3.0, 0.8, 4.35))
TIP = Vector((6.45, 1.3, 0.36))

# [name, position] of the joints; the right and left legs stand apart, the right foot forward, as a duellist stands.
JOINTS = {
    "hips": (0.0, 0.0, 4.55), "chest": (0.0, -0.02, 5.2), "neck": (0.0, 0.06, 7.15),
    "shoulder_r": (1.3, -0.02, 6.55), "elbow_r": (2.36, 0.02, 5.4), "wrist_r": tuple(GRIP),
    "shoulder_l": (-1.3, -0.02, 6.55), "elbow_l": (-1.98, -0.2, 5.22), "wrist_l": (-2.15, 0.14, 3.95),
    "hip_r": (0.48, 0.0, 4.45), "knee_r": (0.8, 0.64, 2.55), "ankle_r": (0.96, 0.5, 0.66),
    "hip_l": (-0.48, 0.0, 4.45), "knee_l": (-0.8, -0.08, 2.55), "ankle_l": (-0.98, -0.72, 0.66),
    "cape_r1": (0.9, -0.55, 6.85), "cape_r2": (1.75, -1.25, 3.85),
    "cape_l1": (-0.9, -0.55, 6.85), "cape_l2": (-1.75, -1.25, 3.85),
    "blade_tip": tuple(TIP),
}


def _shard(m, base, tip, width, mat=PLATE, segments=4, point=0.006):
    """A thorn of ice: thick at the root, to a point."""
    m.limb(base, tip, width, point, mat=mat, segments=segments)


def _thorns(m, at, lean, size, mat=PLATE, count=3, spread=0.55, seed=0.0, tipped=False):
    """A cluster of thorns grown out of a plate, the middle one the longest."""
    at, lean = Vector(at), Vector(lean).normalized()
    side = lean.orthogonal().normalized()
    for i in range(count):
        way = lean
        length = size
        if i:
            out = Matrix.Rotation(math.tau * i / max(count - 1, 1) + seed, 3, lean) @ side
            way = (lean + out * spread).normalized()
            length = size * (0.7 - 0.06 * i)
        tip = at + way * length
        if tipped and not i:
            _shard(m, at - way * size * 0.08, at + way * length * 0.66, size * 0.16, mat, point=size * 0.06)
            _shard(m, at + way * length * 0.62, tip, size * 0.066, RIME)
        else:
            _shard(m, at - way * size * 0.08, tip, size * 0.15, mat)


def _head(k):
    """No head: a wreath of thorns, braided round nothing, on a thin black neck."""
    m = k.m
    k.part("chest")
    m.limb((0.0, -0.02, 6.85), (0.0, -0.12, 7.45), 0.2, 0.11, mat=ROCK, segments=6)
    k.part("head")
    # the hollow: a dark dish at the back of the wreath, and the one light deep in front of it
    k.lump((0.46, 0.14, 0.5), HEAD + Vector((0.0, -0.22, 0.0)), VOID, sides=10)
    k.stud(HEAD + Vector((0.0, -0.06, 0.02)), 0.085, 0.1, 0.05, LIGHT, sides=6)
    # two strands twisted round each other
    steps = 18
    for strand, phase in ((0, 0.0), (1, math.pi)):
        points = []
        for i in range(steps + 1):
            a = math.tau * i / steps
            twist = a * 4.0 + phase
            r = 0.5 + 0.08 * math.cos(twist)
            points.append(HEAD + Vector((math.sin(a) * r, 0.04 + 0.11 * math.sin(twist), math.cos(a) * r * 1.08)))
        for a0, a1 in zip(points, points[1:]):
            m.limb(a0, a1, 0.085, 0.085, mat=PLATE if strand else ROCK, segments=5)
    # thorns out of the wreath, the long ones up and to the sides; [angle round it, length, how far back or forward]
    for angle, length, lean in ((0, 0.9, -0.2), (24, 0.55, 0.45), (42, 1.25, -0.35), (68, 0.6, 0.55),
                                (88, 1.4, -0.15), (118, 0.75, 0.3), (140, 0.45, -0.4), (-20, 1.1, 0.1),
                                (-46, 0.6, 0.6), (-66, 1.05, -0.45), (-90, 1.3, 0.05), (-112, 0.55, 0.5),
                                (-136, 0.65, -0.3), (163, 0.35, 0.3), (-165, 0.3, 0.2)):
        a = math.radians(angle)
        out = Vector((math.sin(a), 0.0, math.cos(a)))
        root = HEAD + out * 0.5
        bend = root + (out + Vector((0.0, lean, 0.0))).normalized() * length * 0.55
        tip = bend + (out + Vector((0.0, lean * 0.4, 0.45))).normalized() * length * 0.5
        m.limb(root - out * 0.08, bend, 0.085, 0.045, mat=PLATE, segments=4)
        _shard(m, bend, tip, 0.045, PLATE)


def _torso(k):
    m = k.m
    k.part("hips")
    k.rock((0.46, 0.34, 0.3), (0.0, -0.02, 4.55), ROCK, seed=5, cuts=4, rough=0.03)
    _band(k, (0.0, -0.01, 4.5), (0.0, -0.01, 4.95), 0.37, 0.38, 0.2, BAND, sides=10)
    k.lump((0.12, 0.1, 0.16), (0.0, 0.39, 4.72), PLATE, sides=5)
    # Tassets: a few narrow plates to points, hung from the belt.
    for x, y, low, wide, lean in ((0.0, 0.32, 2.85, 0.2, 0.0), (0.4, 0.22, 3.45, 0.16, 0.14),
                                  (-0.4, 0.22, 3.2, 0.17, -0.14), (0.0, -0.36, 2.9, 0.26, 0.0)):
        top = Vector((x, y, 4.55))
        mid = Vector((x + lean, y * 1.18, 3.95))
        tip = Vector((x + lean * 1.7, y * 1.22, low))
        m.limb(top, mid, wide * 0.62, wide, mat=PLATE, segments=4)
        m.limb(mid, tip, wide, 0.008, mat=PLATE, segments=4)

    k.part("chest")
    # The waist: thin, bare old ice.
    m.limb((0.0, -0.04, 4.75), (0.0, -0.03, 5.75), 0.23, 0.3, mat=ICE, segments=7)
    for z, wide in ((5.22, 0.3), (5.52, 0.4)):
        for s in (-1.0, 1.0):
            m.limb((s * wide, -0.05, z + 0.16), (s * 0.06, 0.32, z - 0.12), 0.09, 0.03, mat=ROCK, segments=4)
    k.rock((0.86, 0.52, 0.6), (0.0, -0.08, 6.24), ROCK, seed=9, cuts=9, rough=0.035, detail=3)
    # A breastplate keeled like a ship's stem: flat facets that meet in one edge down the middle.
    keel = [(5.72, 0.34, 0.44, 0.24), (6.2, 0.86, 0.78, 0.32), (6.68, 1.06, 0.64, 0.26), (6.9, 0.74, 0.4, 0.18)]
    _loft(k, [[Vector((-wide, 0.12, z + 0.06)), Vector((-wide * 0.5, side + 0.2, z)), Vector((0.0, front, z - 0.12)),
               Vector((wide * 0.5, side + 0.2, z)), Vector((wide, 0.12, z + 0.06)), Vector((0.0, -0.1, z))]
              for z, wide, front, side in keel], [PLATE] * (len(keel) - 1))
    for s in (-1.0, 1.0):
        _shard(m, (s * 0.2, 0.3, 6.0), (s * 0.04, 0.56, 5.45), 0.16, PLATE)
        for i in range(3):  # ribs along the edges of the facets
            z = 6.62 - 0.3 * i
            m.limb((s * (0.9 - 0.16 * i), 0.3, z), (s * (0.5 - 0.1 * i), 0.55 + 0.03 * i, z - 0.14), 0.05, 0.02,
                   mat=ROCK, segments=4)
    k.rock((0.42, 0.36, 0.2), (0.0, 0.02, 6.93), ROCK, seed=31, cuts=4, rough=0.03)  # the gorget
    for s in (-1.0, 1.0):
        _shard(m, (s * 0.34, 0.14, 6.95), (s * 0.66, 0.3, 7.6), 0.13, PLATE)
    k.rock((0.66, 0.38, 0.5), (0.0, -0.36, 6.35), ROCK, seed=14, cuts=5, rough=0.04)
    for at, lean, size, seed in (((0.3, -0.62, 6.6), (0.35, -0.8, 0.75), 0.95, 0.3),
                                 ((-0.34, -0.66, 6.35), (-0.45, -0.85, 0.55), 1.1, 1.9),
                                 ((0.0, -0.66, 5.95), (0.05, -1.0, 0.3), 0.75, 4.0)):
        _thorns(m, at, lean, size, PLATE, count=3, seed=seed)


def _slab(k, s, rings, caps=(ROCK, PLATE)):
    """A square-cut block of ice on the side `s`: each ring [z, inner x, outer x, back y, front y, lift of the outer
    edge], its corners cut a little."""
    built = []
    for z, inner, outer, back, front, lift in rings:
        cut = 0.14
        ring = [(inner + cut, back, z), (outer - cut, back, z + lift), (outer, back + cut, z + lift),
                (outer, front - cut, z + lift), (outer - cut, front, z + lift), (inner + cut, front, z),
                (inner, front - cut, z), (inner, back + cut, z)]
        built.append([Vector((s * x, y, h)) for x, y, h in ring])
    if s < 0:
        built = [list(reversed(ring)) for ring in built]
    _loft(k, built, [PLATE] * (len(built) - 1), caps=caps)


def _shoulders(k):
    """Two heavy square shoulders, part of the harness of its chest, so that a raised arm does not turn them over."""
    m = k.m
    for s, top, thorn in ((1.0, 7.5, 1.0), (-1.0, 7.62, 0.85)):
        k.part("chest")
        _slab(k, s, [(6.5, 0.95, 2.2, -0.52, 0.44, 0.0), (6.72, 0.72, 2.62, -0.68, 0.6, 0.06),
                     (top - 0.14, 0.72, 2.7, -0.66, 0.58, 0.18), (top, 0.92, 2.48, -0.5, 0.42, 0.2)])
        # a ledge round its top, and thorns off the outer corners
        _slab(k, s, [(top + 0.02, 1.25, 2.56, -0.56, 0.48, 0.18), (top + 0.2, 1.4, 2.4, -0.4, 0.34, 0.2)])
        for at, lean, size, seed in (((s * 2.62, 0.3, top - 0.1), (s * 0.85, 0.2, 0.6), 1.0 * thorn, 0.6),
                                     ((s * 2.6, -0.42, top), (s * 0.7, -0.55, 0.65), 1.2 * thorn, 2.2)):
            _thorns(m, at, lean, size, PLATE, count=2, spread=0.45, seed=seed)
        _shard(m, (s * 2.66, 0.0, 6.9), (s * 3.3, -0.05, 6.75), 0.18, PLATE)
        # chips of rock grown onto its flat face
        for x, z, size, seed in ((1.2, 6.78, 0.24, 17), (2.2, 7.18, 0.19, 23), (2.34, 6.7, 0.15, 29)):
            k.rock((size, 0.16, size * 0.8), (s * x, 0.55, z), ROCK, seed=seed + int(s), cuts=6, rough=0.05)
        # the lames under them go with the arms
        k.part("arm_" + ("r" if s > 0 else "l"))
        for i in range(2):
            z = 6.34 - 0.32 * i
            _slab(k, s, [(z - 0.16, 1.4 + 0.16 * i, 2.2 + 0.08 * i, -0.36, 0.32, -0.08),
                         (z + 0.08, 1.32 + 0.16 * i, 2.32 + 0.08 * i, -0.42, 0.38, -0.06)])
    # The one mark of difference: a square-cut standard of ice rising off the left shoulder.
    k.part("chest")
    _slab(k, -1.0, [(7.6, 1.55, 2.5, -0.62, -0.3, 0.1), (8.55, 1.85, 2.75, -0.66, -0.4, 0.14),
                    (8.95, 2.2, 2.72, -0.64, -0.44, 0.2)])


def _lames(k):
    """The spine of thorns down its back and the last ribs."""
    m = k.m
    k.part("chest")
    for z, y, size in ((6.75, -0.6, 0.85), (6.4, -0.74, 0.9), (6.0, -0.68, 0.75), (5.55, -0.4, 0.55),
                       (5.15, -0.3, 0.4)):
        k.rock((0.16, 0.15, 0.15), (0.0, y + 0.12, z), ROCK, seed=int(z * 10), cuts=5, rough=0.03)
        _shard(m, (0.0, y + 0.1, z), (0.0, y - size * 0.7, z + size * 0.55), 0.11, PLATE)
    for s in (-1.0, 1.0):
        for i in range(3):
            z = 5.98 - 0.28 * i
            m.limb((s * (0.72 - 0.14 * i), -0.05, z + 0.12), (s * (0.3 - 0.06 * i), 0.4 - 0.04 * i, z - 0.06),
                   0.08, 0.03, mat=ROCK, segments=5)


def _ridges(k):
    """A keel of small thorns down every greave, thorns on every gauntlet."""
    m = k.m
    j = k.joints
    for side, s in (("r", 1.0), ("l", -1.0)):
        knee, ankle = j["knee_" + side], j["ankle_" + side]
        k.part("shin_" + side)
        for t in (0.22, 0.44):
            at = knee.lerp(ankle, t) + Vector((0.0, 0.16, 0.0))
            _shard(m, at, at + Vector((s * 0.03, 0.18, 0.14)), 0.06, PLATE)
        elbow, wrist = j["elbow_" + side], j["wrist_" + side]
        k.part("fore_" + side)
        for t, way in ((0.5, (s, 0.2, 0.3)), (0.7, (s * 0.8, -0.3, 0.45)), (0.85, (s * 0.9, 0.25, 0.1))):
            at = elbow.lerp(wrist, t)
            _shard(m, at, at + Vector(way).normalized() * 0.55, 0.085, PLATE)


def _arms(k):
    m = k.m
    j = k.joints
    for side, s in (("r", 1.0), ("l", -1.0)):
        shoulder, elbow, wrist = (j[n + "_" + side] for n in ("shoulder", "elbow", "wrist"))
        k.part("arm_" + side)
        k.stub(shoulder, elbow, 0.22, 0.17, ROCK, sides=7)
        m.rock_between(shoulder.lerp(elbow, 0.35), elbow, 0.24, PLATE, seed=60 + int(s), cuts=4)
        k.part("fore_" + side)
        k.stub(elbow, wrist, 0.16, 0.13, ICE, sides=7)
        m.rock_between(elbow.lerp(wrist, 0.22), elbow.lerp(wrist, 0.92), 0.3, PLATE, seed=64 + int(s), cuts=5)
        _band(k, elbow, wrist, 0.93, 0.2, 0.18, BAND, sides=8)
        _shard(m, elbow, elbow + Vector((s * 0.55, -0.42, 0.45)), 0.18, PLATE)  # the elbow's thorn
        for t, lean in ((0.45, (s * 0.8, -0.5, 0.3)), (0.66, (s * 0.7, -0.55, 0.2))):
            at = elbow.lerp(wrist, t)
            _shard(m, at, at + Vector(lean) * 0.52, 0.11, PLATE)
        k.lump((0.2, 0.2, 0.22), wrist + Vector((0.0, 0.02, -0.08)), ROCK, sides=7)
    # The free hand: long claws of ice.
    k.part("fore_l")
    wrist = j["wrist_l"]
    for x, y in ((-0.14, 0.1), (0.02, 0.18), (0.16, 0.12)):
        root = wrist + Vector((x, y, -0.18))
        _shard(m, root, root + Vector((x * 0.5, 0.2, -0.62)), 0.085, PLATE)


def _blade(k):
    m = k.m
    k.part("blade")
    way = (TIP - GRIP).normalized()
    across = way.cross(Vector((0.0, 1.0, 0.25))).normalized()
    flat = way.cross(across).normalized()
    # the grip through the fist and the thorns that guard it
    m.limb(GRIP - way * 0.62, GRIP + way * 0.34, 0.085, 0.085, mat=BAND, segments=6)
    _thorns(m, GRIP - way * 0.66, -way, 0.42, PLATE, count=4, spread=0.9, seed=0.4)
    guard = GRIP + way * 0.36
    k.lump((0.19, 0.16, 0.16), guard, PLATE, sides=6)
    for s in (-1.0, 1.0):
        out = guard + across * s * 0.6 - way * 0.16
        _shard(m, guard, out, 0.11, PLATE)
        _shard(m, out.lerp(guard, 0.3), out + way * 0.42 + across * s * 0.1, 0.065, PLATE)
    # the blade itself: long and narrow, a paler edge either side of a dark spine
    reach = (TIP - guard).length
    profile = ((0.0, 0.13, 0.085), (0.07, 0.19, 0.08), (0.16, 0.125, 0.07), (0.55, 0.13, 0.06), (0.85, 0.105, 0.048),
               (1.0, 0.006, 0.006))
    rings = []
    for t, wide, thick in profile:
        c = guard + way * reach * t
        rings.append([c - across * wide, c - flat * thick, c + across * wide, c + flat * thick])
    _loft(k, rings, [STEEL] * (len(rings) - 1), caps=(PLATE, STEEL))
    for s in (-1.0, 1.0):
        points = [guard + way * reach * min(t, 0.995) + across * s * wide for t, wide, _thick in profile]
        for a, b in zip(points, points[1:]):
            m.limb(a, b, 0.028, 0.028 if b != points[-1] else 0.006, mat=EDGE, segments=4)


def _legs(k):
    """Long thin legs that end in points: no foot but a spike to the ground and a spur."""
    m = k.m
    j = k.joints
    for side, s in (("r", 1.0), ("l", -1.0)):
        hip, knee, ankle = (j[n + "_" + side] for n in ("hip", "knee", "ankle"))
        k.part("thigh_" + side)
        k.stub(hip, knee, 0.27, 0.16, ROCK, sides=9)
        m.rock_between(hip.lerp(knee, 0.18), hip.lerp(knee, 0.86), 0.29, PLATE, seed=70 + int(s), cuts=5)
        k.part("shin_" + side)
        k.stub(knee, ankle, 0.15, 0.085, ICE, sides=9)
        m.rock_between(knee.lerp(ankle, 0.04), knee.lerp(ankle, 0.56), 0.21, PLATE, seed=74 + int(s), cuts=5)
        _band(k, knee, ankle, 0.8, 0.11, 0.18, BAND, sides=8)
        # the knee's thorn and one down the calf
        _shard(m, knee + Vector((0.0, 0.06, 0.0)), knee + Vector((s * 0.1, 0.62, 0.44)), 0.18, PLATE)
        at = knee.lerp(ankle, 0.3) + Vector((0.0, -0.08, 0.0))
        _shard(m, at, at + Vector((s * 0.18, -0.46, 0.34)), 0.09, PLATE)
        k.part("foot_" + side)
        ground = Vector((ankle.x + s * 0.05, ankle.y + 0.3, 0.0))
        m.limb(ankle + Vector((0.0, 0.0, 0.08)), ground, 0.17, 0.008, mat=PLATE, segments=5)
        _shard(m, ankle + Vector((0.0, 0.06, -0.3)), ground + Vector((s * 0.04, 0.52, 0.02)), 0.1, PLATE)
        _shard(m, ankle + Vector((0.0, -0.04, -0.06)), ankle + Vector((0.0, -0.56, -0.5)), 0.11, PLATE)


def _cloak(k):
    """Two stiff halves that stand off the body from the shoulders, apart from each other, torn into tongues of
    unequal length at the bottom and into points above the shoulders."""
    m = k.m
    for side, s in (("r", 1.0), ("l", -1.0)):
        def line(z, s=s):
            """[inner x, outer x, y] of the half at height z."""
            t = (7.05 - z) / 6.6
            far, wide = (2.15, 0.75) if s > 0 else (2.35, 2.3)
            return 0.14 + 1.05 * t, far + wide * abs(t) ** 0.85, -0.6 - 1.65 * abs(t) ** 0.85

        # [share across, how low that tongue hangs]: the right half is the longer one
        tongues = ((0.0, 2.2), (0.13, 0.7), (0.28, 2.5), (0.46, 0.35), (0.62, 2.0), (0.8, 0.85), (0.9, 2.3),
                   (1.0, 1.35)) if s > 0 else ((0.0, 2.8), (0.16, 1.35), (0.33, 2.9), (0.48, 0.95), (0.64, 2.5),
                                               (0.8, 1.6), (0.9, 2.9), (1.0, 2.05))

        def at(w, z, s=s, line=line):
            inner, outer, y = line(z)
            deep = max(0.0, min(1.0, (7.05 - z) / 2.4))
            # the edges are ragged, the cloth folds in ridges
            rag = 0.26 * deep * abs(math.sin(z * 4.3 + s * 1.7))
            x = inner + (outer - inner - rag) * w + rag * (1.0 - w) * 0.6
            fold = 0.34 * deep * math.sin(w * 11.0 + s * 2.0)
            return Vector((s * x, y + fold + 0.3 * w * w, z))

        def sheet(top, low_of, at=at, s=s):
            def point(u, v):
                w = (u + 1.0) / 2.0
                w = w if s > 0 else 1.0 - w
                return at(w, top + (low_of(w) - top) * v)

            return point

        def points_above(w):
            """The upstanding torn collar: how high it stands at the share w across."""
            ticks = ((0.0, 7.05), (0.34, 7.1), (0.52, 7.85), (0.62, 7.3), (0.8, 8.3), (0.88, 7.45), (1.0, 8.05))
            for (w0, z0), (w1, z1) in zip(ticks, ticks[1:]):
                if w <= w1:
                    return z0 + (z1 - z0) * (w - w0) / (w1 - w0)
            return ticks[-1][1]

        def low_of(w, tongues=tongues):
            for (w0, z0), (w1, z1) in zip(tongues, tongues[1:]):
                if w <= w1:
                    return z0 + (z1 - z0) * (w - w0) / (w1 - w0)
            return tongues[-1][1]

        k.part("cape_%s1" % side)
        m.surface(sheet(3.9, points_above), 24, 4, 0.14, mat=CLOAK)
        m.surface(sheet(6.95, lambda w: 3.82), 12, 5, 0.14, mat=CLOAK,
                  mat_at=lambda u, v: BAND if v < 0.07 else None)
        k.part("cape_%s2" % side)
        m.surface(sheet(3.95, low_of), 24, 5, 0.12, mat=CLOAK, mat_at=lambda u, v: HEM if v > 0.9 else None)
        # frost stiffens the outer edge, with thorns grown off it
        for z0, z1, bone in ((6.95, 5.4, "1"), (5.4, 3.9, "1"), (3.9, 2.4, "2")):
            k.part("cape_" + side + bone)
            a, b = at(1.0, z0), at(1.0, z1)
            m.limb(a, b, 0.15, 0.11, mat=PLATE, segments=4)
            if s < 0 or z0 > 6.0:
                mid = a.lerp(b, 0.45)
                _shard(m, mid, mid + Vector((s * 0.66, -0.15, 0.45)), 0.15, PLATE)


def _rime(m):
    """A dull rime on what faces the sky, in patches, and nowhere else."""
    bm = m.bm
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    frosted = [m.materials.index(name) for name in (PLATE, ROCK, CLOAK) if name in m.materials]
    if RIME not in m.materials:
        m.materials.append(RIME)
    index = m.materials.index(RIME)
    for face in bm.faces:
        face.normal_update()
        at = face.calc_center_median()
        if face.material_index in frosted and at.z > 1.0 and face.normal.z > 0.42 \
                and math.sin(at.x * 7.3 + at.y * 5.1) + math.sin(at.y * 9.7 - at.z * 6.1) > -0.9:
            face.material_index = index


def build(m):
    k = Kit(m, ao=0.5, ao_distance=0.5)
    m.sharp_angle = 58.0
    m.paint = mottle(1.3, 0.72, 4.5)
    for name, at in JOINTS.items():
        k.joints[name] = Vector(at)
    _head(k)
    _torso(k)
    _shoulders(k)
    _arms(k)
    _blade(k)
    _legs(k)
    _lames(k)
    _ridges(k)
    _cloak(k)
    _rime(m)
    k.close()
