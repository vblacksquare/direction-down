"""The Last Sower (mods/core/fields_sower.gd), the boss of the Barren Fields, built by build_models.py.

What came up from the third sowing: a starved giant bent double, made of pale dry stalks bundled over knotted roots,
its ribs open, long straight hair of stalks over a small face, arms to the ground, a plough's beam held behind it for a
staff, and one foot dragging its long toes. It should frighten by its quiet. One light, in the eyes: they brighten
before a blow (materials named charge*).

Ten metres tall before the game's size. Every part is tagged with the bone that moves it (army.Kit); army.RIGS keeps
its joints for fields_sower_anim.py. Blender space: front +Y, up +Z, the feet at the origin, its right is +X.
"""

import math
import random

from mathutils import Vector

from fields_fauna import _band, _kit, _side, _slab

STALK = "sower_stalk"
DRY = "sower_dry"
ROOT = "sower_root"
HAIR = "sower_hair"
BEAM = "sower_beam"
IRON = "sower_iron"
RAG = "sower_rag"
DARK = "sower_dark"
EYE = "charge_sower_eye"

# Linear RGB and emission, added to build_models.MATERIALS.
MATERIALS = {
    STALK: ((0.6, 0.43, 0.17), 0.0),
    DRY: ((0.36, 0.21, 0.065), 0.0),
    ROOT: ((0.15, 0.07, 0.03), 0.0),
    HAIR: ((0.72, 0.56, 0.25), 0.0),
    BEAM: ((0.16, 0.085, 0.038), 0.0),
    IRON: ((0.15, 0.115, 0.09), 0.0),
    RAG: ((0.24, 0.12, 0.045), 0.0),
    DARK: ((0.028, 0.018, 0.014), 0.0),
    EYE: ((1.0, 0.58, 0.07), 1.0),
}

## How much thicker than drawn its limbs are: thin ones vanish from afar.
GIRTH = 1.28
## The locks of hair: each an upper and a lower bone, `hair<i>` and `tress<i>`.
LOCKS = 6
## The staff: from the left hand, towards its iron end.
STAFF_HAND = Vector((-1.95, -0.3, 4.05))
STAFF_WAY = Vector((0.08, 0.83, -0.55)).normalized()
STAFF_AHEAD, STAFF_BEHIND = 5.5, 3.0


## Along a limb, joint to joint: how far the rods stand off its root and how thick they are. A bundle swells below the
## knot that ties it and is drawn in at the next, so that no limb is an even pipe.
SWELL = ((0.0, 0.68, 0.72), (0.3, 1.65, 1.28), (0.66, 1.2, 1.06), (1.0, 0.66, 0.66))


def _rod(k, points, radii, mat, sides=6):
    """One dry rod through `points`, as thick at each as `radii` says."""
    rings = []
    for i, (p, r) in enumerate(zip(points, radii)):
        d = points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]
        turn = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix()
        rings.append([k.m.bm.verts.new(p + turn @ Vector((math.cos(math.tau * j / sides) * r,
                                                          math.sin(math.tau * j / sides) * r, 0.0)))
                      for j in range(sides)])
    k.m._skin_rings(rings, mat)


def _bundle(k, rng, a, b, r0, r1, count, core=True):
    """A limb of stalks tied over a root: `count` dry rods round it, each with its own crook and its own loose end."""
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    r0, r1 = r0 * GIRTH, r1 * GIRTH
    turn = Vector((0, 0, 1)).rotation_difference(d).to_matrix()
    if core:
        k.stub(a, b, r0 * 0.7, r1 * 0.7, ROOT, sides=6, bulge=1.6)
    for i in range(count):
        t = math.tau * (i + rng.uniform(-0.2, 0.2)) / count
        twist = rng.uniform(0.35, 0.9)
        thick = rng.uniform(0.85, 1.15)
        points, radii = [], []
        for along, off, fat in SWELL:
            reach = (r0 + (r1 - r0) * along) * 0.72 * off
            turned = t + 2 * twist * along
            points.append(a.lerp(b, along) + turn @ Vector((math.cos(turned) * reach, math.sin(turned) * reach, 0.0)))
            radii.append((r0 + r1) * 0.21 * fat * thick)
        points[-1] += d * rng.uniform(-0.15, 0.2)
        _rod(k, points, radii, STALK if i % 3 else DRY)


def _knot(k, at, r, seed, mat=ROOT):
    k.rock((r, r, r * 0.92), at, mat, seed=seed, cuts=3, rough=0.1, detail=1)


def _straw(m, at, way, length, r, mat=STALK):
    """A broken end sticking out."""
    a = Vector(at)
    m.limb(a, a + Vector(way).normalized() * length, r, 0.0, mat=mat, segments=6)


def _legs(k, m, rng):
    # The left stands forward, the right is left behind and drags.
    for side, s, knee, ankle in (("l", -1.0, (-1.05, 0.85, 3.0), (-1.15, 0.55, 0.55)),
                                 ("r", 1.0, (1.1, -0.95, 2.85), (1.2, -2.2, 0.6))):
        hip = _side(0.72, -0.7, 5.3, s)
        knee, ankle = Vector(knee), Vector(ankle)
        k.joints["hip_" + side] = hip
        k.joints["knee_" + side] = knee
        k.joints["ankle_" + side] = ankle
        k.part("thigh_" + side)
        _knot(k, hip, 0.42, 3)
        _bundle(k, rng, hip, knee, 0.4, 0.27, 6)
        k.part("shin_" + side)
        _knot(k, knee, 0.38, 5)
        for t in (0.02, 0.1):
            _band(k, knee, ankle, t, 0.37 - t, RAG, 0.2, 8)
        _bundle(k, rng, knee, ankle, 0.27, 0.19, 5)
        for dz in (-0.3, -0.75):
            _straw(m, knee + Vector((s * 0.22, -0.1, dz * 0.5)), (s * 0.5, -0.3, -1.0), 0.75, 0.08)
        k.part("foot_" + side)
        _knot(k, ankle, 0.33, 7)
        flat = Vector((ankle.x, ankle.y + 0.35, 0.28))
        k.stub(ankle, flat, 0.28, 0.3, DRY, sides=7)
        # Long toes, splayed: root fingers that grip the furrow (or trail in it).
        for i, (dx, long) in enumerate(((-0.55, 0.9), (-0.22, 1.25), (0.1, 1.4), (0.42, 1.0))):
            mid = flat + Vector((dx * 0.7, long * 0.62, -0.02 - 0.04 * (i % 2)))
            tip = flat + Vector((dx * 1.05, long * 1.15, -0.2))
            k.tube([flat + Vector((dx * 0.25, 0.1, 0.0)), mid], 0.14, DRY, sides=6)
            m.limb(mid, tip, 0.12, 0.02, mat=ROOT, segments=6)
        m.limb(flat + Vector((-s * 0.2, -0.15, 0.0)), flat + Vector((-s * 0.55, -0.75, -0.2)), 0.14, 0.02, mat=ROOT,
               segments=6)


def _trunk(k, m, rng):
    k.joints["hips"] = Vector((0.0, -0.7, 5.4))
    k.part("hips")
    k.rock((0.8, 0.52, 0.55), (0.0, -0.7, 5.35), ROOT, seed=11, cuts=5, rough=0.1)
    for s in (-1.0, 1.0):
        k.tube([(s * 0.2, -0.3, 5.75), (s * 0.85, -0.55, 5.55), (s * 0.55, -0.2, 5.1)], 0.16, STALK, sides=6)
    # Torn sacking and straw hanging from the hips.
    for x, y, length in ((-0.55, -0.2, 1.7), (0.05, -0.12, 2.3), (0.55, -0.25, 1.4), (-0.3, -1.15, 1.9), (0.4, -1.1, 2.2)):
        way = 1.0 if y > -0.6 else -1.0
        _slab(k, [(x - 0.3, y, 5.3), (x + 0.3, y, 5.3), (x + 0.2, y + way * 0.2, 5.3 - length * 0.65),
                  (x + 0.05, y + way * 0.14, 5.3 - length * 0.5), (x - 0.1, y + way * 0.22, 5.3 - length),
                  (x - 0.26, y + way * 0.14, 5.3 - length * 0.7)], (0.0, 1.0, 0.0), 0.08, RAG)
    # The waist: nothing but a few stalks and the spine.
    k.joints["waist"] = Vector((0.0, -0.75, 5.9))
    k.part("waist")
    spine = [Vector(p) for p in ((0.0, -0.85, 5.7), (0.0, -0.98, 6.6), (0.0, -0.85, 7.5), (0.0, -0.45, 8.35),
                                 (0.0, 0.25, 8.95), (0.0, 0.95, 9.0), (0.0, 1.4, 8.6))]
    k.tube(spine[:3], 0.2, ROOT, sides=7)
    for dx, dy in ((-0.42, 0.25), (-0.16, 0.5), (0.24, 0.42), (0.45, 0.1)):
        k.tube([(dx, -0.6 + dy * 0.5, 5.65), (dx * 0.6, -0.65 + dy, 6.6), (dx * 1.3, -0.45 + dy * 0.8, 7.55)], 0.11,
               STALK if dx < 0.3 else DRY, sides=6)
    for i, p in enumerate((spine[1], spine[1].lerp(spine[2], 0.55))):
        _knot(k, p + Vector((0, -0.14, 0)), 0.26, 13 + i, DRY)
        _straw(m, p + Vector((0, -0.24, 0)), (0.0, -1.0, 0.45), 0.55, 0.11)
    # The hump: the spine arched over, open ribs hanging from it.
    k.joints["chest"] = Vector((0.0, -0.85, 7.4))
    k.part("chest")
    k.tube(spine[2:], 0.23, ROOT, sides=7)
    for i, p in enumerate((spine[2], spine[3], spine[3].lerp(spine[4], 0.55), spine[4], spine[4].lerp(spine[5], 0.6),
                           spine[5])):
        _knot(k, p + Vector((0, -0.08, 0.12)), 0.33 - 0.012 * i, 17 + i, DRY)
        lean = Vector((0.0, -1.0 + 0.2 * i, 0.3 + 0.2 * i))
        if i in (1, 3):  # two broken stems stand up through the thatch
            _straw(m, p + lean.normalized() * 0.55, lean, 0.85, 0.15)
    for i, (at, wide, deep, drop) in enumerate(((spine[2], 1.0, 0.85, 1.0), (spine[2].lerp(spine[3], 0.6), 1.2, 1.15, 1.3),
                                                (spine[3].lerp(spine[4], 0.25), 1.35, 1.4, 1.65),
                                                (spine[4].lerp(spine[3], 0.1), 1.3, 1.45, 1.7),
                                                (spine[4].lerp(spine[5], 0.7), 1.0, 1.0, 1.35))):
        for s in (-1.0, 1.0):
            end = at + Vector((s * wide * 0.3, deep, -drop - 0.1))
            k.tube([at + Vector((s * 0.12, 0.0, 0.0)), at + Vector((s * wide * 0.82, deep * 0.12, -0.14)),
                    at + Vector((s * wide, deep * 0.55, -drop * 0.6)), at + Vector((s * wide * 0.78, deep * 0.95, -drop)),
                    end], 0.125 - 0.004 * i, STALK, sides=6)
    # The yoke between the shoulders.
    for s in (-1.0, 1.0):
        k.tube([(s * 0.12, 0.7, 8.85), (s * 0.75, 0.9, 8.75), (s * 1.38, 0.92, 8.42)], 0.24, DRY, sides=7)
    _mantle(k, m, rng)


## The layers of the thatch over its hump, from the small of the back up over the shoulders: where a layer is laid from
## and to along the spine, which way is up there, its half width and how far its sides hang, at its top and its edge.
MANTLE = (((0.0, -0.6, 8.6), (0.0, -1.45, 6.9), (0.0, -0.93, 0.37), (0.95, 1.05), (0.5, 0.65)),
          ((0.0, 0.3, 9.32), (0.0, -1.18, 8.0), (0.0, -0.66, 0.75), (1.35, 1.75), (0.7, 1.15)),
          ((0.0, 1.5, 8.95), (0.0, -0.25, 9.22), (0.0, -0.1, 0.99), (1.15, 2.0), (0.7, 1.3)))
## Columns of a layer's mesh: every other one a ridge, and its edge ragged by them.
THATCH = 18


def _mantle(k, m, rng):
    """Old thatch thrown over its back: three thick layers, each ragged at the edge, straw hanging from them."""
    for n, (top, edge, up, wide, hang) in enumerate(MANTLE):
        top, edge, up = Vector(top), Vector(edge), Vector(up).normalized()
        along = (edge - top).normalized()

        def at(u, v, off=0.0, top=top, edge=edge, up=up, wide=wide, hang=hang, along=along):
            a = u * 1.5
            w = wide[0] + (wide[1] - wide[0]) * v
            h = hang[0] + (hang[1] - hang[0]) * v
            column = int(round((u + 1.0) / 2 * THATCH))
            out = up * math.cos(a) + Vector((math.sin(a), 0.0, 0.0))  # away from the spine
            p = top.lerp(edge, v) + up * (math.sin(math.pi * min(v, 1.0)) * 0.16) + Vector((math.sin(a) * w, 0.0, 0.0)) \
                - up * ((1.0 - math.cos(a)) * h) + out * (off + (0.13 if column % 2 else 0.0))
            if v > 0.999:
                p += along * (0.3 if column % 2 else -0.08)
            return p

        m.surface(lambda u, v: at(u, v), THATCH, 3, 0.3, mat=DRY,
                  mat_at=lambda u, v: STALK if int((u + 1.0) * THATCH / 2) % 2 and v > 0.34 else DRY)
        for j in range(8):  # loose ends off its edge
            u = -0.95 + 1.9 * j / 7
            way = (along * 0.6 + Vector((u * 0.2, 0.0, -0.8))).normalized()
            p = at(u, 1.0)
            _straw(m, p - way * 0.2, way, rng.uniform(0.6, 1.25), 0.11, STALK if j % 2 else DRY)
        for s in (-1.0, 1.0):
            for v in (0.34, 0.72):
                _straw(m, at(s, v) + Vector((0.0, 0.0, 0.15)), (s * 0.18, rng.uniform(-0.2, 0.1), -1.0),
                       rng.uniform(0.8, 1.3), 0.13, STALK if v < 0.5 else DRY)


def _head(k, m, rng):
    k.joints["neck"] = Vector((0.0, 1.25, 8.6))
    k.part("neck")
    head = Vector((0.0, 2.75, 7.75))
    _bundle(k, rng, (0.0, 1.2, 8.65), (0.0, 2.45, 8.0), 0.34, 0.24, 5)
    k.joints["head"] = Vector((0.0, 2.4, 8.05))
    k.part("head")
    k.rock((0.64, 0.6, 0.72), head, DRY, seed=31, cuts=4, rough=0.06)
    # A small face, drawn down: a heavy brow, deep sockets, a long shut mouth.
    k.rock((0.58, 0.22, 0.16), head + Vector((0.0, 0.51, 0.22)), ROOT, seed=33, cuts=3, rot=(12, 0, 0), detail=1)
    k.lump((0.4, 0.34, 0.5), head + Vector((0.0, 0.33, -0.42)), DRY, sides=8)
    for s in (-1.0, 1.0):
        eye = head + Vector((s * 0.25, 0.56, 0.0))
        k.lump((0.17, 0.12, 0.15), eye, DARK, sides=7)
        k.stud(eye + Vector((0.0, 0.11, -0.01)), 0.105, 0.072, 0.035, EYE, sides=8, roll=-s * 14)
        k.tube([head + Vector((s * 0.42, 0.32, 0.02)), head + Vector((s * 0.3, 0.45, -0.3)),
                head + Vector((s * 0.12, 0.46, -0.62))], 0.07, ROOT, sides=6)
    k.tube([head + Vector((-0.24, 0.63, -0.42)), head + Vector((0.0, 0.7, -0.36)), head + Vector((0.24, 0.63, -0.45))],
           0.045, DARK, sides=6)
    for i in range(5):  # a crown of broken stumps
        a = math.tau * (i + 0.3) / 5
        _straw(m, head + Vector((math.cos(a) * 0.3, math.sin(a) * 0.3 - 0.1, 0.45)),
               (math.cos(a) * 0.4, math.sin(a) * 0.3 - 0.3, 1.0), 0.45 + 0.15 * (i % 2), 0.09)
    _hair(k, m, rng, head)


def _hair(k, m, rng, head):
    """Straight stalks hanging from its head, in locks: over the back of the skull, down both sides and two thin ones
    across the face."""
    for lock, (angle, out, length, strands) in enumerate(((0.95, 0.52, 2.5, 3), (-0.95, 0.52, 3.2, 3),
                                                         (1.75, 0.58, 3.8, 5), (-1.75, 0.58, 4.3, 5),
                                                         (2.65, 0.52, 3.9, 5), (-2.65, 0.52, 3.3, 5))):
        way = Vector((math.sin(angle), math.cos(angle), 0.0))
        root = head + way * out * 0.8 + Vector((0.0, 0.0, 0.42))
        fall = Vector((way.x * 0.16, way.y * 0.16, -1.0)).normalized()
        k.joints["hair%d" % lock] = root
        k.joints["tress%d" % lock] = root + way * 0.2 + fall * length * 0.45
        across = Vector((way.y, -way.x, 0.0))
        for i in range(strands):
            off = (i - (strands - 1) / 2) / strands
            a = root + across * off * 0.7 + Vector((0.0, 0.0, rng.uniform(-0.05, 0.08)))
            own = length * rng.uniform(0.66, 1.18)
            mid = a + way * (0.24 + 0.12 * (i % 2)) + fall * own * 0.45 + across * (off * 0.25 + rng.uniform(-0.08, 0.08))
            end = a + way * (0.2 + 0.1 * (i % 3)) + fall * own + across * off * 0.45
            k.part("hair%d" % lock)
            m.limb(a, mid, 0.095, 0.08, mat=HAIR if i % 4 else STALK, segments=6)
            k.part("tress%d" % lock)
            m.limb(mid, end, 0.082, 0.01, mat=HAIR if i % 4 else STALK, segments=6)


def _hand(k, m, rng, wrist, way, grip, spread):
    """Long root fingers from `wrist`, reaching along `way`; `grip`: curled round what it holds."""
    w, d = Vector(wrist), Vector(way).normalized()
    across = d.cross(Vector((0.0, 1.0, 0.0)) if abs(d.y) < 0.9 else Vector((1.0, 0.0, 0.0))).normalized()
    over = d.cross(across).normalized()
    _knot(k, w, 0.27, 41)
    palm = w + d * 0.42
    k.stub(w, palm, 0.23, 0.3, DRY, sides=7)
    for i in range(4):
        x = (i - 1.5) * spread
        base = palm + across * x
        if grip:
            mid = base + d * 0.35 + over * 0.42
            tip = base - d * 0.12 + over * 0.55
        else:
            mid = base + d * (0.75 - 0.08 * abs(i - 1.5)) + across * x * 0.7
            tip = mid + d * 0.75 + across * x * 0.5 + Vector((0.0, 0.22, 0.0))
        k.tube([base, mid], 0.105, DRY, sides=6)
        m.limb(mid, tip, 0.09, 0.012, mat=ROOT, segments=6)
    thumb = w + d * 0.2 - across * 0.3
    k.tube([thumb, thumb + d * 0.4 - across * 0.28 + over * 0.2], 0.11, DRY, sides=6)
    m.limb(thumb + d * 0.4 - across * 0.28 + over * 0.2, thumb + d * 0.75 - across * 0.18 + over * 0.45, 0.09, 0.012,
           mat=ROOT, segments=6)


def _arms(k, m, rng):
    # The right hangs to the ground before it; the left reaches back for the staff.
    for side, s, elbow, hand in (("r", 1.0, (1.95, 1.2, 5.25), (1.8, 2.0, 2.3)),
                                 ("l", -1.0, (-2.2, -0.55, 6.15), tuple(STAFF_HAND))):
        shoulder = _side(1.42, 0.92, 8.4, s)
        elbow, hand = Vector(elbow), Vector(hand)
        k.joints["shoulder_" + side] = shoulder
        k.joints["elbow_" + side] = elbow
        k.joints["hand_" + side] = hand
        k.part("arm_" + side)
        _knot(k, shoulder, 0.45, 43)
        _bundle(k, rng, shoulder, elbow, 0.3, 0.2, 5)
        for dy in (-0.12, 0.16):
            _straw(m, shoulder + Vector((s * 0.25, dy, 0.2)), (s * 0.7, dy, 0.8), 0.7, 0.11)
        k.part("fore_" + side)
        _knot(k, elbow, 0.3, 45)
        _straw(m, elbow + Vector((s * 0.1, -0.15, 0.0)), (s * 0.25, -1.0, 0.2), 0.8, 0.13, DRY)
        _bundle(k, rng, elbow, hand, 0.22, 0.17, 5)
        for t in (0.82, 0.9):
            _band(k, elbow, hand, t, 0.25, RAG, 0.17, 8)
        k.part("hand_" + side)
        if s > 0:
            _hand(k, m, rng, hand, (0.0, 0.18, -1.0), False, 0.2)
        else:
            _hand(k, m, rng, hand + Vector((0.3, 0.0, 0.3)), (-1.0, 0.0, -0.4), True, 0.18)


def _staff(k, m, rng):
    """A plough's beam: a long squared timber with iron straps, a share at its end and the tines of a harrow."""
    hand, d = STAFF_HAND, STAFF_WAY
    k.joints["staff"] = hand
    k.part("staff")
    butt, head = hand - d * STAFF_BEHIND, hand + d * STAFF_AHEAD
    k.tube([butt, hand.lerp(butt, 0.5) + Vector((0.0, 0.0, 0.08)), hand, hand.lerp(head, 0.55) + Vector((0.0, 0.0, 0.14)),
            head], 0.21, BEAM, sides=6)
    for t in (-2.6, -0.8, 0.9, 3.6, 5.0):
        _band(k, hand + d * (t - 0.5), hand + d * (t + 0.5), 0.5, 0.25, IRON, 0.18, 8)
    up = (Vector((0.0, 0.0, 1.0)) - d * d.z).normalized()
    across = d.cross(up).normalized()
    # The share: a broad blade of old iron turned down and forward.
    root = head - d * 0.3
    _slab(k, [root + up * 0.2, root + d * 0.75 + up * 0.05, root + d * 1.3 - up * 0.45, root + d * 0.45 - up * 1.0,
              root - up * 0.55], across, 0.16, IRON)
    k.tube([root - d * 0.5 + up * 0.1, root - d * 0.3 + up * 0.75, root + d * 0.25 + up * 1.05], 0.13, IRON, sides=6)
    m.limb(root + d * 0.2 + up * 1.04, root + d * 0.9 + up * 0.85, 0.12, 0.0, mat=IRON, segments=6)
    for x in (-0.55, 0.0, 0.55):  # the tines
        a = head - d * 1.0 + across * x
        k.tube([head - d * 1.0, a, a + d * 0.35 - up * 0.45, a + d * 0.8 - up * 0.55], 0.085, IRON, sides=6)
        m.limb(a + d * 0.8 - up * 0.55, a + d * 1.2 - up * 0.42, 0.08, 0.0, mat=IRON, segments=6)
    k.lump((0.25, 0.25, 0.25), butt, IRON, sides=8)


def build(m):
    rng = random.Random(7)
    k = _kit(m, ao_distance=0.9)
    _trunk(k, m, rng)
    _legs(k, m, rng)
    _head(k, m, rng)
    _arms(k, m, rng)
    _staff(k, m, rng)
    k.close()
