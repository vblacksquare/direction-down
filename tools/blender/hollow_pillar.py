"""The Pillar (mods/core/hollow_pillar.gd), the boss of the Hollow: a hunched giant on its knuckles that has held the
vault up for longer than anyone remembers. Its hood and its back are the rock of the ceiling itself, broken off with it:
stalactites still hang from the rim, dead roots still stand on top. Under the hood its whole front is a mouth, and one
small eye looks out above it. Old root bands round its forearms. The same stone and pale lime as its creatures
(hollow_fauna.py).

Modelled in metres at the size of its definition (11 high; the game makes it half as large again). Every part is rigid
and tagged with its bone (army.Kit) for hollow_pillar_anim.py.
Blender space: front +Y, up +Z, the creature's right is +X.
"""

import math
import random

from mathutils import Euler, Vector

from hollow_fauna import CRUST, DARK, EYE, HIDE, ROOT, STONE, crowned, dish, kit, slab, spike, stem
from hollow_fauna import MATERIALS as _FAUNA

HEIGHT = 11.0
# Its eyes brighten before a blow (EnemyDef.charge).
GLOW = "charge_hollow_eye"
MATERIALS = dict(_FAUNA)
MATERIALS[GLOW] = MATERIALS[EYE]
# The upper faces of the slabs on its back, so that they are told apart from behind.
TOP = "hollow_top"
MATERIALS[TOP] = ((0.34, 0.36, 0.34), 0.0)

# Joints, on the right side; the left mirrors x.
CORE = Vector((0.0, -1.2, 4.6))
NECK = Vector((0.0, -0.9, 7.0))  # the hood turns about this
JAW = Vector((0.0, -0.3, 5.9))
SHOULDER = Vector((2.9, -0.5, 7.0))
ELBOW = Vector((4.25, -0.1, 4.0))
WRIST = Vector((3.85, 1.7, 1.55))
HIP = Vector((1.5, -1.9, 3.7))
KNEE = Vector((2.85, -0.8, 2.3))
FOOT = Vector((2.65, -2.1, 0.55))


def mirror(v, s):
    return Vector((v.x * s, v.y, v.z))


def vault(k, stations, seed=5):
    """The slab of the ceiling it carries: cross sections from the back to the brim, (y, half width, rim z, shoulder z,
    ridge z, lining z), broken into facets, with old lime lying on top."""
    rng = random.Random(seed)
    rings = []
    for y, w, rim, shoulder, ridge, lining in stations:
        half = [(-w, rim), (-w * 0.99, (rim + shoulder) * 0.5), (-w * 0.86, shoulder), (-w * 0.56, ridge - 0.3),
                (-w * 0.24, ridge - 0.06)]
        top = half + [(0.0, ridge + 0.05)] + [(-x, z) for x, z in reversed(half)]
        under = [(w * 0.74, rim + 0.25), (w * 0.4, lining - 0.1), (0.0, lining), (-w * 0.4, lining - 0.1),
                 (-w * 0.74, rim + 0.25)]
        rings.append([(x, y, z) for x, z in top + under])
    made = [[k.m.bm.verts.new(Vector(p) + Vector((rng.uniform(-0.13, 0.13), rng.uniform(-0.12, 0.12),
                                                  rng.uniform(-0.13, 0.13)))) for p in ring] for ring in rings]
    count = len(rings[0])
    for face in (k.m.bm.faces.new(list(reversed(made[0]))), k.m.bm.faces.new(made[-1])):
        face.material_index = k.m._index(HIDE, STONE)
    for low, high in zip(made[:-1], made[1:]):
        for i in range(count):
            face = k.m.bm.faces.new([low[i], low[(i + 1) % count], high[(i + 1) % count], high[i]])
            on_top = 2 <= i <= 7
            mat = HIDE if i >= 10 else (CRUST if on_top and rng.random() < 0.2 else STONE)
            face.material_index = k.m._index(mat, STONE)


def chunk(k, base, tip, r, seed):
    """A block of the ceiling still jutting from the break: blunt, many-sided, its broken end pale."""
    rng = random.Random(seed)
    base, tip = Vector(base), Vector(tip)
    axis = tip - base
    a = axis.orthogonal().normalized()
    b = axis.normalized().cross(a)
    turn = rng.uniform(0.0, math.tau)
    rings = []
    for t, wide in ((0.0, 1.35), (0.55, 1.0), (0.84, 0.66), (0.9, 0.5)):
        ring = []
        for i in range(5):
            ang = turn + math.tau * i / 5.0
            far = r * wide * rng.uniform(0.75, 1.25)
            ring.append(base + axis * (t + rng.uniform(-0.09, 0.09) * t) + (a * math.cos(ang) + b * math.sin(ang)) * far)
        rings.append(ring)
    slab(k, rings, [STONE, STONE, CRUST if seed % 3 else STONE], seed=seed, rough=0.04)


def ceiling(k, at, rx, ry, thick, tip, roll, yaw, seed):
    """One great flat piece of the ceiling lying on its back: broken round its edge, humped and faceted on top with old
    lime on some of the facets. `tip`, `roll` and `yaw` in degrees; a positive tip lets its rear edge down. Returns what
    turns a point of the slab into the model's."""
    rng = random.Random(seed)
    turn = Euler((math.radians(tip), math.radians(roll), math.radians(yaw))).to_matrix()

    def place(x, y, z):
        return Vector(at) + turn @ Vector((x, y, z))

    count = 9
    outline = []
    for i in range(count):
        a = math.tau * (i + 0.5 + rng.uniform(-0.3, 0.3)) / count
        far = rng.uniform(1.02, 1.28) if i % 2 == 0 else rng.uniform(0.74, 0.96)
        outline.append((math.cos(a) * rx * far, math.sin(a) * ry * far))
    low, edge, high = [], [], []
    for x, y in outline:
        low.append(k.m.bm.verts.new(place(x * 0.82, y * 0.82, -thick * 0.55)))
        edge.append(k.m.bm.verts.new(place(x, y, rng.uniform(-0.12, 0.16))))
        high.append(k.m.bm.verts.new(place(x * 0.86, y * 0.86, thick * rng.uniform(0.3, 0.7))))
    peak = k.m.bm.verts.new(place(rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), thick * 0.95))
    face = k.m.bm.faces.new(list(reversed(low)))
    face.material_index = k.m._index(HIDE, STONE)
    for i in range(count):
        n = (i + 1) % count
        for corners, mat in (((low[i], low[n], edge[n], edge[i]), HIDE), ((edge[i], edge[n], high[n], high[i]), STONE),
                             ((high[i], high[n], peak), CRUST if (i + seed) % 3 == 0 else TOP)):
            face = k.m.bm.faces.new(corners)
            face.material_index = k.m._index(mat, STONE)
    return place


def snapped(k, root, tip, r):
    """A stalactite broken off: thick at its root, its end snapped into two pale shards."""
    root, tip = Vector(root), Vector(tip)
    end = root.lerp(tip, 0.78)
    k.m.limb(root, end, r, r * 0.4, mat=STONE, segments=5)
    side = (tip - root).orthogonal().normalized() * r * 0.3
    spike(k, end.lerp(root, 0.12) + side, tip + side * 1.3, r * 0.34, CRUST, sides=4)
    spike(k, end.lerp(root, 0.12) - side, root.lerp(tip, 0.9) - side * 1.2, r * 0.28, TOP, sides=4)


def drip(k, root, long, r, lean=(0.0, 0.0)):
    """A stalactite hanging from a rim, its point pale."""
    root = Vector(root)
    tip = root + Vector((lean[0], lean[1], -long))
    spike(k, root + Vector((0.0, 0.0, r * 0.5)), tip, r, STONE)
    spike(k, root.lerp(tip, 0.6), root.lerp(tip, 1.04), r * 0.45, CRUST)


def branch(k, points, radius, twigs):
    """A dead root standing out of the slab, with its forks: [(how far along, offset of the tip)]."""
    points = [Vector(p) for p in points]
    n = len(points) - 1
    stem(k, points, [radius * (1.0 - 0.82 * i / n) for i in range(n + 1)], ROOT, sides=6)
    for at, off in twigs:
        i = min(int(at * n), n - 1)
        a = points[i].lerp(points[i + 1], at * n - i)
        b = a + Vector(off)
        mid = a.lerp(b, 0.5) + Vector((0.0, 0.0, -0.18))
        stem(k, [a, mid, b], (radius * 0.42, radius * 0.28, radius * 0.05), ROOT, sides=5)


def tooth(k, root, tip, r, bend=0.12):
    root, tip = Vector(root), Vector(tip)
    mid = root.lerp(tip, 0.48) + Vector((0.0, bend, 0.0))
    k.m.limb(root, mid, r, r * 0.72, mat=CRUST, segments=6)
    k.m.limb(mid, tip, r * 0.72, r * 0.05, mat=CRUST, segments=6)


def build(m):
    k = kit(m, ao_distance=0.9, floor=2.5, top=9.0)
    k.joints.update(core=CORE, neck=NECK, jaw=JAW)

    # -------- the trunk: chest, belly and haunches
    k.part("body")
    m.rock((2.55, 1.9, 2.0), (0.0, -1.35, 5.5), mat=HIDE, seed=3, cuts=7, rough=0.05, detail=3)
    k.rock((1.8, 1.4, 1.35), (0.0, -1.55, 3.7), HIDE, seed=5, cuts=5, rough=0.05)
    for s in (-1.0, 1.0):
        m.rock((1.5, 1.3, 1.6), (s * 1.75, -1.0, 6.4), mat=STONE, seed=11 + int(s), cuts=7, rough=0.06,
               regions=crowned(3, 0.6))
    for i, (x, y, z, r) in enumerate(((0.0, -3.1, 5.6, 0.62), (0.9, -3.0, 4.6, 0.5), (-1.0, -3.0, 4.5, 0.55),
                                      (0.1, -2.95, 3.6, 0.45), (1.9, -2.4, 5.3, 0.5), (-2.0, -2.35, 5.4, 0.55))):
        k.rock((r, r * 0.85, r * 0.9), (x, y, z), STONE, seed=20 + i, cuts=4)

    # -------- the slab of the vault: the hood over its face and the whole of its back
    k.part("hood")
    vault(k, ((-4.0, 1.5, 5.0, 5.9, 6.4, 5.2), (-3.2, 3.0, 5.6, 7.9, 8.8, 6.2), (-1.9, 3.75, 6.4, 9.5, 10.5, 7.5),
              (-0.3, 3.6, 7.1, 10.0, 11.0, 8.7), (1.1, 2.9, 7.6, 9.9, 10.85, 9.1), (2.3, 2.15, 8.1, 9.6, 10.35, 8.9)))
    # what broke off the ceiling with it lies on its back: three great slabs, one over another, with the stumps of the
    # stalactites that snapped as it tore them away
    for at, rx, ry, thick, tip, roll, yaw, seed, stumps in (
            ((0.35, -0.85, 10.95), 3.05, 2.05, 0.8, 12.0, 6.0, 8.0, 81,
             ((-1.7, -0.1, 0.55, 1.9), (1.5, -0.7, 0.46, 1.4), (0.3, 0.6, 0.34, 0.9))),
            ((1.45, -3.2, 9.3), 2.7, 1.9, 0.85, 42.0, 17.0, -12.0, 83,
             ((0.9, 0.1, 0.52, 1.7), (-0.8, -0.6, 0.38, 1.1))),
            ((-1.7, -3.9, 7.5), 2.4, 1.75, 0.8, 63.0, -20.0, 15.0, 86,
             ((-0.6, 0.0, 0.5, 1.6), (0.95, -0.35, 0.36, 1.0)))):
        place = ceiling(k, at, rx, ry, thick, tip, roll, yaw, seed)
        for x, y, r, long in stumps:
            if tip < 30.0:
                snapped(k, place(x, y, thick * 0.55), place(x * 1.2, y - long * 0.9, thick * 0.5 + long * 0.65), r)
            else:
                snapped(k, place(x, y + long * 0.3, thick * 0.75), place(x * 1.25, y - long, thick * 0.95), r)
        for x, long, r in ((-0.55, 0.85, 0.24), (0.05, 1.3, 0.31), (0.6, 0.7, 0.2)):  # and what hangs off its end
            drip(k, place(x * rx, -ry * 0.82, -thick * 0.2), long, r)
    # smaller pieces still clinging at its sides
    for base, tip, r in (((0.5, 1.2, 10.5), (0.85, 2.6, 11.9), 0.8), ((-1.5, 0.7, 10.2), (-2.3, 1.7, 11.4), 0.65),
                         ((-2.9, -0.7, 9.6), (-4.5, -0.4, 10.7), 0.8), ((3.0, -1.0, 9.5), (4.4, -1.3, 10.8), 0.75)):
        chunk(k, base, tip, r, seed=int(abs(base[0] * 17 + base[1] * 7 + base[2] * 3)))
    for x, y, z, long, r in ((-2.0, 2.2, 8.2, 1.05, 0.2), (2.0, 2.2, 8.2, 0.7, 0.17), (-2.62, 1.5, 8.0, 1.6, 0.27),
                             (2.65, 1.45, 8.0, 2.0, 0.3)):  # and what still hangs over its face
        drip(k, (x, y, z), long, r)
    # the pale broken lip of the brim
    brim = [(-2.15, 2.25, 8.12), (-1.55, 2.42, 8.75), (-0.75, 2.5, 8.98), (0.0, 2.52, 8.86), (0.75, 2.5, 9.02),
            (1.55, 2.42, 8.72), (2.15, 2.25, 8.12)]
    k.tube(brim, 0.2, STONE, sides=6)
    k.tube([(x, y + 0.11, z - 0.13) for x, y, z in brim], 0.085, CRUST, sides=5)
    # stalactites under the rims
    for i, (x, y, z, long, r) in enumerate((
            (2.55, 1.35, 7.5, 1.25, 0.27), (3.05, 0.4, 7.2, 1.9, 0.33), (3.45, -0.6, 6.85, 1.15, 0.26),
            (3.6, -1.6, 6.4, 1.65, 0.34), (3.35, -2.6, 5.85, 1.0, 0.25), (2.6, -3.3, 5.6, 1.35, 0.3),
            (1.5, -3.85, 5.2, 0.9, 0.24), (0.1, -4.05, 5.1, 1.3, 0.3),
            (-2.55, -3.35, 5.6, 1.55, 0.32), (-3.4, -2.5, 5.9, 0.9, 0.24), (-3.65, -1.5, 6.45, 1.8, 0.36),
            (-3.45, -0.5, 6.9, 1.05, 0.25), (-3.0, 0.5, 7.25, 1.7, 0.31), (-2.5, 1.45, 7.55, 1.1, 0.25))):
        drip(k, (x, y, z), long, r, lean=(math.copysign(0.14, x) if x else 0.0, 0.05 * (i % 3 - 1)))
    # dead roots on its back
    branch(k, [(1.1, -1.8, 10.0), (1.55, -2.3, 11.1), (1.45, -2.9, 12.0), (1.95, -3.3, 12.7)], 0.3,
           ((0.34, (1.0, -0.1, 0.45)), (0.55, (-0.85, -0.3, 0.6)), (0.78, (0.55, -0.7, 0.2))))
    branch(k, [(-2.0, -2.4, 8.9), (-2.85, -3.0, 9.8), (-2.95, -3.8, 10.4), (-3.6, -4.2, 10.7)], 0.26,
           ((0.3, (-1.1, 0.1, 0.35)), (0.6, (0.1, -0.6, 0.95)), (0.8, (-0.6, -0.5, -0.1))))
    branch(k, [(-0.4, -3.4, 7.9), (-0.2, -4.4, 8.3), (-0.55, -5.0, 9.0)], 0.2,
           ((0.45, (0.75, -0.45, 0.15)), (0.7, (-0.6, -0.2, 0.5))))
    branch(k, [(2.9, -2.3, 8.8), (3.75, -2.6, 9.5), (4.1, -2.5, 10.4)], 0.18, ((0.55, (0.75, -0.5, 0.2)),))
    # -------- the eye, high on the brim: small, lit, and a smaller one beside it
    for at, r, yaw in (((1.05, 2.56, 9.6), 0.36, -12.0), ((-0.05, 2.62, 9.72), 0.14, 0.0)):
        at = Vector(at)
        a = math.radians(yaw)
        out = Vector((-math.sin(a), math.cos(a), 0.0))
        dish(k, at - out * 0.08, out, r * 1.6, r * 1.5, r * 0.55, DARK)
        dish(k, at + out * r * 0.35, out, r, r * 0.95, r * 0.25, GLOW)
        dish(k, at + out * r * 0.62, out, r * 0.26, r * 0.4, r * 0.08, DARK, sides=6)
        k.lump((r * 1.7, r * 0.85, r * 0.5), at + out * r * 0.3 + Vector((0.0, 0.0, r * 1.35)), STONE,
               rot=(0, -13, yaw), sides=7)

    # -------- the mouth: the whole of its front
    k.part("body")
    k.ball((2.25, 0.75, 2.2), (0.0, 0.25, 6.45), DARK, sides=14, bands=6)
    # the upper jaw hangs from under the brim
    k.part("hood")
    gum = [(-2.0, 1.5, 7.2), (-1.55, 2.05, 7.95), (-0.8, 2.38, 8.3), (0.0, 2.46, 8.4), (0.8, 2.38, 8.3),
           (1.55, 2.05, 7.95), (2.0, 1.5, 7.2)]
    k.tube(gum, 0.34, HIDE, sides=7)
    for x, y, z, long, r in ((-1.85, 1.75, 7.45, 0.85, 0.24), (-1.35, 2.2, 7.95, 1.55, 0.38),
                             (-0.66, 2.46, 8.15, 1.1, 0.3), (0.02, 2.55, 8.2, 1.75, 0.42),
                             (0.72, 2.46, 8.15, 1.2, 0.31), (1.37, 2.2, 7.95, 1.6, 0.37), (1.85, 1.75, 7.45, 0.9, 0.25)):
        tooth(k, (x, y, z), (x * 0.95, y + 0.12, z - long), r)
    # the lower jaw, a shelf of stone with its own teeth
    k.part("jaw")
    lip = [(-2.1, 0.9, 5.7), (-1.75, 1.95, 4.5), (-0.95, 2.6, 3.95), (0.0, 2.75, 3.8), (0.95, 2.6, 3.95),
           (1.75, 1.95, 4.5), (2.1, 0.9, 5.7)]
    k.tube(lip, 0.45, STONE, sides=8)
    m.rock((1.75, 1.15, 0.7), (0.0, 1.55, 3.55), mat=HIDE, seed=41, cuts=6, rough=0.05)
    m.rock((0.95, 0.55, 0.5), (0.0, 2.55, 3.35), mat=STONE, seed=43, cuts=5, regions=crowned(9, 0.45))
    for x, y, z, long, r in ((-1.9, 1.45, 5.15, 0.75, 0.22), (-1.45, 2.2, 4.5, 1.35, 0.36),
                             (-0.82, 2.66, 4.2, 0.95, 0.27), (-0.2, 2.8, 4.12, 1.2, 0.33),
                             (0.45, 2.76, 4.14, 0.85, 0.26), (1.05, 2.55, 4.28, 1.45, 0.37),
                             (1.65, 2.05, 4.72, 0.9, 0.27), (1.98, 1.4, 5.3, 0.65, 0.2)):
        tooth(k, (x, y, z), (x * 0.96, y + 0.1, z + long), r)
    # the drape of the slab down both cheeks
    k.part("hood")
    for s in (-1.0, 1.0):
        cheek = [mirror(Vector(p), s) for p in ((2.05, 2.2, 8.25), (2.95, 1.0, 8.0), (3.05, 0.3, 6.6),
                                                (2.6, 0.9, 5.1), (2.3, 1.75, 3.9), (2.15, 1.9, 6.2))]
        rings = [[p + Vector((-s * 0.5, -0.1, 0.0)) for p in cheek], cheek,
                 [p + Vector((s * 0.12, 0.05, 0.0)) for p in cheek]]
        if s < 0:
            rings = [list(reversed(ring)) for ring in rings]
        slab(k, rings, [HIDE, STONE], seed=50 + int(s), rough=0.07)
        for a, b in (((2.11, 2.28, 8.0), (2.17, 2.1, 6.9)), ((2.2, 2.01, 5.9), (2.3, 1.91, 4.7))):  # chipped edge
            stem(k, [mirror(Vector(a), s), mirror(Vector(a).lerp(Vector(b), 0.4), s), mirror(Vector(b), s)],
                 (0.03, 0.1, 0.02), CRUST, sides=5)

    # -------- the arms: it stands on its knuckles
    for side, s in (("r", 1.0), ("l", -1.0)):
        shoulder, elbow, wrist = mirror(SHOULDER, s), mirror(ELBOW, s), mirror(WRIST, s)
        k.joints["shoulder_" + side], k.joints["elbow_" + side], k.joints["wrist_" + side] = shoulder, elbow, wrist
        k.part("arm_" + side)
        m.rock((1.3, 1.25, 1.2), shoulder + Vector((s * 0.35, 0.0, 0.1)), mat=STONE, seed=60 + int(s), cuts=7,
               rough=0.06, detail=3, regions=crowned(13, 0.55))
        k.stub(shoulder, elbow, 0.85, 0.66, HIDE, sides=8)
        for t, off in ((0.35, (0.55, 0.15, 0.1)), (0.66, (0.4, -0.35, 0.0))):
            r = 0.5 - 0.2 * t
            k.rock((r, r, r), shoulder.lerp(elbow, t) + mirror(Vector(off), s), STONE, seed=int(t * 100), cuts=4)
        k.part("fore_" + side)
        k.rock((0.82, 0.82, 0.8), elbow, STONE, seed=64 + int(s), cuts=5)
        spike(k, elbow + Vector((s * 0.3, -0.35, 0.1)), elbow + Vector((s * 1.1, -1.05, 0.55)), 0.34, STONE)
        k.stub(elbow, wrist, 0.72, 1.02, HIDE, sides=10)
        m.rock((0.6, 0.95, 1.05), elbow.lerp(wrist, 0.55) + Vector((s * 0.72, 0.05, 0.15)), mat=STONE,
               seed=66 + int(s), cuts=6, rough=0.05, regions=crowned(17, 0.5))
        axis = (wrist - elbow).normalized()
        for t, wide in ((0.34, 0.42), (0.74, 0.5)):  # the old bands round the forearm
            at = elbow.lerp(wrist, t)
            r = 0.72 + 0.3 * t
            k.stub(at, at + axis * wide, r + 0.12, r + 0.17, ROOT, sides=11)
            a = axis.orthogonal().normalized()
            b = axis.cross(a)
            for i in range(8):
                ang = math.tau * i / 8.0 + t
                k.lump((0.1, 0.1, 0.1), at + axis * wide * 0.5 + (a * math.cos(ang) + b * math.sin(ang)) * (r + 0.2),
                       CRUST, sides=5)
        # the fist, knuckles down
        k.part("hand_" + side)
        palm = wrist + Vector((s * -0.05, 0.6, -0.45))
        m.rock((1.12, 0.95, 0.82), palm, mat=HIDE, seed=70 + int(s), cuts=6, rough=0.05)
        for i, x in enumerate((-0.74, -0.25, 0.25, 0.73)):
            a = palm + Vector((s * x, 0.5, 0.22))
            b = a + Vector((s * x * 0.14, 0.78, -0.24))
            c = Vector((b.x + s * x * 0.06, b.y + 0.3, 0.14))
            k.rock((0.29, 0.3, 0.29), a, STONE, seed=75 + i, cuts=4)
            k.stub(a, b, 0.26, 0.23, STONE, sides=7)
            k.rock((0.25, 0.26, 0.24), b, STONE, seed=80 + i, cuts=4, detail=1)
            k.stub(b, c, 0.22, 0.16, HIDE, sides=7)
            k.lump((0.15, 0.2, 0.1), c + Vector((0.0, 0.13, 0.02)), CRUST, sides=6)
        a = palm + Vector((s * -1.0, -0.05, -0.05))
        b = a + Vector((s * -0.4, 0.55, -0.3))
        k.stub(a, b, 0.33, 0.27, STONE, sides=7)
        k.stub(b, Vector((b.x + s * 0.05, b.y + 0.5, 0.16)), 0.26, 0.17, HIDE, sides=7)

    # -------- the legs, folded under it
    for side, s in (("r", 1.0), ("l", -1.0)):
        hip, knee, foot = mirror(HIP, s), mirror(KNEE, s), mirror(FOOT, s)
        k.joints["hip_" + side], k.joints["knee_" + side], k.joints["foot_" + side] = hip, knee, foot
        k.part("thigh_" + side)
        k.rock((0.95, 0.95, 0.95), hip, HIDE, seed=85, cuts=5)
        k.stub(hip, knee, 0.82, 0.62, HIDE, sides=8)
        k.part("shin_" + side)
        m.rock((0.72, 0.75, 0.72), knee, mat=STONE, seed=87 + int(s), cuts=6, rough=0.05, regions=crowned(21, 0.5))
        k.stub(knee, foot, 0.58, 0.68, HIDE, sides=8)
        m.rock((0.85, 1.2, 0.55), foot + Vector((s * 0.05, 0.4, -0.06)), mat=STONE, seed=90 + int(s), cuts=6,
               rough=0.05, regions=crowned(23, 0.5))
        for x in (-0.45, 0.02, 0.5):
            k.rock((0.24, 0.34, 0.2), (foot.x + x * s, foot.y + 1.55, 0.18), CRUST, seed=95, cuts=4, detail=1)
    k.close()
