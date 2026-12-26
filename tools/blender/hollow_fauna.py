"""The creatures of the Hollow (mods/core/hollow_fauna.gd): the hanger and the listener, built by build_models.py.

They were all cut from the same cave, in the shapes of the first planet's fauna: big chipped masses, a face with a mood
and few calm colours: wet slate, a darker hide, the dull brown of the roots, pale lime crust on every edge that looks
up or hangs (in the dark a creature is told by its eyes and its pale edge), and one amber light, their eyes. Red is left to what attacks (the game
draws it on the ground).

Every part is tagged with the bone that moves it (army.Kit), and army.RIGS keeps each model's joints for the
hollow_<name>_anim.py that bakes their animations.
"""

import math
import random

from mathutils import Matrix, Vector, noise

from army import Kit, mottle

STONE = "hollow_stone"
HIDE = "hollow_hide"
CRUST = "hollow_crust"
EYE = "hollow_eye"
DARK = "hollow_dark"
ROOT = "hollow_root"
SKIN = "hollow_skin"  # the listener's body, a step lighter than its hood

# Linear RGB and emission, added to build_models.MATERIALS.
MATERIALS = {
    STONE: ((0.13, 0.142, 0.15), 0.0),
    HIDE: ((0.068, 0.068, 0.074), 0.0),
    CRUST: ((0.62, 0.64, 0.56), 0.22),  # a faint light of its own: the damp dark takes the pale edges otherwise
    EYE: ((1.0, 0.66, 0.18), 2.3),
    DARK: ((0.008, 0.008, 0.014), 0.0),
    ROOT: ((0.15, 0.105, 0.068), 0.0),
    SKIN: ((0.27, 0.25, 0.222), 0.0),
}


def kit(m, ao_distance=0.2, floor=0.7, top=1.2):
    k = Kit(m, ao=0.5, ao_distance=ao_distance)
    m.paint = mottle(3.4, floor, top)
    return k


def loft(k, rings, mat, seed=0, sides=11, rough=0.07, turn=0.0):
    """A chipped mass through rings = [(z, rx, ry, y)] from the bottom up: each corner is pushed in or out a little, the
    same way for the same seed, so two courses that share a ring meet."""
    made = []
    for n, (z, rx, ry, y) in enumerate(rings):
        ring = []
        for i in range(sides):
            a = math.tau * (i + 0.5 * (n % 2) + turn) / sides
            wob = 1.0 + rough * 2.0 * noise.noise(Vector((i * 1.7 + seed * 3.1, n * 1.3 + seed, z * 2.0)))
            ring.append(k.m.bm.verts.new((math.cos(a) * rx * wob, math.sin(a) * ry * wob + y, z)))
        made.append(ring)
    k.m._skin_rings(made, mat)


def spike(k, root, tip, r, mat=CRUST, sides=5):
    """A drip of stone: a tooth, an icicle, a claw."""
    k.m.limb(root, tip, r, r * 0.06, mat=mat, segments=sides)


def dish(k, at, out, rx, rz, depth, mat, sides=10):
    """A round thing facing `out`: an eye, its pupil, its socket."""
    turn = Vector((0.0, 1.0, 0.0)).rotation_difference(Vector(out).normalized()).to_matrix()
    rings = [[k.m.bm.verts.new(Vector(at) + turn @ Vector((math.cos(math.tau * i / sides) * rx * r, y * depth,
                                                            math.sin(math.tau * i / sides) * rz * r)))
              for i in range(sides)] for r, y in ((0.86, -1.0), (1.0, 0.0), (0.66, 1.0))]
    k.m._skin_rings(rings, mat)


def crowned(seed, up=0.55):
    """Lime crust on whatever of a rock looks up (Model.rock's regions)."""

    def regions(local, normal):
        return CRUST if normal.z > up + 0.12 * noise.noise(local * 2.3 + Vector((seed * 1.7, 0.0, seed))) else None

    return regions


def stem(k, points, radii, mat, sides=8):
    """One tapering piece along a path: a curled tip, a horn, a root."""
    pts = [Vector(p) for p in points]
    rings = []
    for i, (p, r) in enumerate(zip(pts, radii)):
        d = pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]
        turn = Vector((0.0, 0.0, 1.0)).rotation_difference(d.normalized()).to_matrix()
        rings.append([k.m.bm.verts.new(p + turn @ Vector((math.cos(math.tau * n / sides) * r,
                                                          math.sin(math.tau * n / sides) * r, 0.0)))
                      for n in range(sides)])
    k.m._skin_rings(rings, mat)


def plate(k, z, rx, ry, y, height, top_rx, seed, sides=12, point=0.09, x=0.0, tilt=0.0):
    """A broken slab of the stone's skin round the cone, sitting askew: its lower edge hangs in teeth, crusted pale in
    patches."""
    low, edge, high = [], [], []
    for i in range(sides):
        a = math.tau * (i + 0.25) / sides
        down = point * (0.55 + noise.noise(Vector((i * 1.9 + seed, seed * 2.3, 0.0)))) if i % 2 == 0 else 0.0
        c, s = math.cos(a), math.sin(a)
        lean = tilt * c
        low.append(k.m.bm.verts.new((x + c * rx * 1.02, y + s * ry * 1.02, z + lean - down)))
        edge.append(k.m.bm.verts.new((x + c * rx * 1.09, y + s * ry * 1.09, z + lean - down + 0.072)))
        high.append(k.m.bm.verts.new((x + c * top_rx, y + s * top_rx * ry / rx, z + lean * 0.5 + height)))
    for i in range(sides):
        pale = noise.noise(Vector((i * 0.83 + seed * 3.1, seed * 0.7, 0.4))) > -0.4
        face = k.m.bm.faces.new([low[i], low[(i + 1) % sides], edge[(i + 1) % sides], edge[i]])
        face.material_index = k.m._index(CRUST if pale else STONE, STONE)
    inner = [k.m.bm.verts.new(v.co * 1.0) for v in edge]
    k.m._skin_rings([inner, high], STONE)


# ---------------------------------------------------------------- the hanger

# Degrees from the front of its seven legs, clockwise seen from above.
HANGER_LEGS = (0.0, 56.0, 104.0, 153.0, -153.0, -104.0, -56.0)


def hanger(m):
    """A stalactite with a face at its root and seven thick legs round it: it hangs under the vault by them, or stands
    folded on the ground as one more tooth of stone, and only its eyes say otherwise."""
    k = kit(m, ao_distance=0.16, floor=0.8, top=1.1)
    k.joints["core"] = Vector((0.0, 0.0, 0.65))
    k.part("body")
    # the head: the thick root of the stalactite, leaning forward to look
    loft(k, [(0.42, 0.22, 0.21, 0.02), (0.54, 0.36, 0.33, 0.04), (0.74, 0.37, 0.33, 0.03), (0.92, 0.28, 0.26, -0.01)],
         HIDE, seed=2, sides=12, rough=0.05)
    # the cone, one stone leaning back, its skin split into broken slabs
    loft(k, [(0.86, 0.29, 0.27, -0.01), (1.04, 0.232, 0.22, -0.035), (1.24, 0.188, 0.178, -0.066),
             (1.44, 0.138, 0.13, -0.098), (1.62, 0.092, 0.088, -0.122)], STONE, seed=7, sides=7, rough=0.12)
    plate(k, 0.95, 0.265, 0.25, -0.022, 0.19, 0.19, seed=3, sides=10, point=0.13, tilt=0.075)
    plate(k, 1.31, 0.158, 0.15, -0.08, 0.14, 0.11, seed=8, sides=8, point=0.11, tilt=-0.085)
    # the tip, a broken hook it was born hanging by
    stem(k, [(0.0, -0.118, 1.56), (0.02, -0.14, 1.74), (0.11, -0.145, 1.86), (0.25, -0.135, 1.86),
             (0.34, -0.125, 1.73)], (0.104, 0.078, 0.06, 0.04, 0.004), STONE, sides=6)
    stem(k, [(0.19, -0.14, 1.863), (0.255, -0.135, 1.862), (0.343, -0.125, 1.722)], (0.055, 0.046, 0.006), CRUST,
         sides=6)
    # spurs of the same stone growing up its flanks
    for at, tip, r in (((-0.17, -0.06, 1.1), (-0.27, -0.12, 1.42), 0.07), ((0.13, -0.14, 1.28),
                                                                            (0.2, -0.24, 1.53), 0.052)):
        spike(k, at, tip, r, STONE)
        spike(k, Vector(at).lerp(Vector(tip), 0.62), Vector(at).lerp(Vector(tip), 1.02), r * 0.46, CRUST)
    # the face: three eyes over the root of the front leg
    for s, at, yaw, r in ((0.0, Vector((0.0, 0.395, 0.69)), 0.0, 0.135),
                          (-1.0, Vector((-0.262, 0.345, 0.665)), 34.0, 0.094),
                          (1.0, Vector((0.262, 0.345, 0.665)), -34.0, 0.094)):
        k.part("body")
        a = math.radians(yaw)
        out = Vector((-math.sin(a), math.cos(a), 0.0))
        dish(k, at - out * 0.015, out, r * 1.36, r * 1.3, r * 0.3, DARK)
        dish(k, at + out * r * 0.2, out, r, r * 0.95, r * 0.22, EYE)
        dish(k, at + out * r * 0.44, out, r * 0.16, r * 0.5, r * 0.08, DARK, sides=6)
        # the brow, down towards the middle: it does not like to be woken
        k.lump((r * 1.45, r * 0.75, r * 0.42), at + out * r * 0.12 + Vector((0.0, 0.0, r * 1.25)), STONE,
               rot=(0, -s * 17, yaw), sides=7)
        # the lid of stone, hidden in the brow until it blinks
        name = "lid_%d" % int(s + 1)
        k.joints[name] = at.copy()
        k.part(name)
        dish(k, at + out * r * 0.02 + Vector((0.0, 0.0, r * 1.22)), out, r * 1.08, r * 0.5, r * 0.18, HIDE, sides=8)
    k.joints["blink"] = Vector((0.0, 0.385, 0.69))
    k.part("body")
    # the ragged beard of stone round the root
    for a, long, r in ((28.0, 0.2, 0.062), (-28.0, 0.2, 0.062), (80.0, 0.15, 0.055), (-80.0, 0.15, 0.055),
                       (128.0, 0.17, 0.055), (-130.0, 0.17, 0.055), (180.0, 0.2, 0.065)):
        d = Vector((math.sin(math.radians(a)), math.cos(math.radians(a)), 0.0))
        root = d * 0.3 + Vector((0.0, 0.03, 0.52))
        spike(k, root, root + d * 0.05 + Vector((0.0, 0.0, -long)), r, STONE)
    for x, long in ((-0.12, 0.085), (-0.055, 0.055), (0.055, 0.06), (0.125, 0.09)):  # and its pale teeth
        root = Vector((x, 0.385 - x * x * 1.6, 0.55))
        spike(k, root, root + Vector((x * 0.15, 0.015, -long)), 0.03)

    # seven legs, thick and bent high like a cave cricket's
    for n, angle in enumerate(HANGER_LEGS):
        d = Vector((math.sin(math.radians(angle)), math.cos(math.radians(angle)), 0.0))
        front = n == 0
        if front:
            hip, knee, foot = Vector((0.0, 0.3, 0.5)), Vector((0.0, 0.62, 0.48)), Vector((0.0, 0.76, 0.0))
        else:
            hip = d * 0.27 + Vector((0.0, 0.02, 0.56))
            knee = d * 0.64 + Vector((0.0, 0.02, 0.76))
            foot = d * 0.84
        thick = 1.14 if front else 1.0
        k.joints["hip_%d" % n] = hip
        k.joints["knee_%d" % n] = knee
        k.joints["foot_%d" % n] = foot
        k.part("thigh_%d" % n)
        k.stub(hip, knee, 0.095 * thick, 0.082 * thick, HIDE, sides=6)
        m.rock((0.118 * thick, 0.118 * thick, 0.108 * thick), knee, mat=STONE, seed=20 + n, cuts=3, detail=1,
               regions=crowned(n, 0.5))
        k.part("shin_%d" % n)
        ankle = knee.lerp(foot, 0.6) + d * 0.06
        k.stub(knee, ankle, 0.07 * thick, 0.09 * thick, STONE, sides=6, bulge=1.05)
        k.m.limb(ankle - (foot - ankle).normalized() * 0.09, foot, 0.074 * thick, 0.026, mat=STONE, segments=6)
        m.limb(foot.lerp(ankle, 0.42), foot + Vector((0.0, 0.0, -0.004)), 0.064 * thick, 0.008, mat=CRUST, segments=6)
    k.close()


# ---------------------------------------------------------------- the listener


def slab(k, rings, mats, seed=1, rough=0.012):
    """A thick angular plate or shell through closed rings of points, one material for each band between them."""
    rng = random.Random(seed)
    made = [[k.m.bm.verts.new(Vector(p) + Vector([rng.uniform(-rough, rough) for _ in range(3)])) for p in ring]
            for ring in rings]
    count = len(made[0])
    for face, mat in ((k.m.bm.faces.new(list(reversed(made[0]))), mats[0]), (k.m.bm.faces.new(made[-1]), mats[-1])):
        face.material_index = k.m._index(mat, STONE)
    for low, high, mat in zip(made[:-1], made[1:], mats):
        for i in range(count):
            face = k.m.bm.faces.new([low[i], low[(i + 1) % count], high[(i + 1) % count], high[i]])
            face.material_index = k.m._index(mat, STONE)


def ear(k, root, s):
    """A long pointed ear of stone, its hollow turned to the front: what says that it goes by sound."""
    out = [Vector((s * x, y, z)) for x, y, z in (
        (0.0, 0.0, -0.13), (0.16, -0.04, -0.11), (0.28, -0.16, 0.02), (0.4, -0.42, 0.34), (0.22, -0.2, 0.27),
        (0.07, -0.05, 0.19), (-0.03, -0.01, 0.07))]
    mid = sum(out, Vector()) / len(out)
    rings = [[root + mid + (p - mid) * share + Vector((0.0, deep, 0.0)) for p in out]
             for share, deep in ((0.5, -0.13), (1.0, -0.045), (1.0, 0.03), (0.74, 0.07), (0.34, -0.012))]
    if s < 0:
        rings = [list(reversed(ring)) for ring in rings]
    slab(k, rings, [STONE, CRUST, CRUST, DARK], seed=61 + int(s), rough=0.006)


def hood(k, stations):
    """The hood over its head: a ridge and two slopes, from (y, half width, rim z, shoulder z, ridge z, lining z)."""
    rings = []
    for y, w, rim, shoulder, ridge, lining in stations:
        rings.append([(x, y, z) for x, z in (
            (-w, rim), (-w * 0.82, shoulder), (-w * 0.3, ridge - 0.03), (0.0, ridge), (w * 0.3, ridge - 0.03),
            (w * 0.82, shoulder), (w, rim), (w * 0.72, rim + 0.05), (0.0, lining), (-w * 0.72, rim + 0.05))])
    rng = random.Random(5)
    made = [[k.m.bm.verts.new(Vector(p) + Vector([rng.uniform(-0.015, 0.015) for _ in range(3)])) for p in ring]
            for ring in rings]
    faces = [k.m.bm.faces.new(list(reversed(made[0]))), k.m.bm.faces.new(made[-1])]
    for face in faces:
        face.material_index = k.m._index(HIDE, STONE)
    for low, high in zip(made[:-1], made[1:]):
        for i in range(10):
            face = k.m.bm.faces.new([low[i], low[(i + 1) % 10], high[(i + 1) % 10], high[i]])
            pale = i < 6 and rng.random() < (0.55 if i in (2, 3) else 0.22)  # old lime, mostly along the ridge
            face.material_index = k.m._index(HIDE if i >= 6 else (CRUST if pale else STONE), STONE)


def fang(k, root, tip, r):
    """A tooth: thick at the gum, bent a little, sharp."""
    root, tip = Vector(root), Vector(tip)
    k.m.limb(root, tip + Vector((0.0, 0.02, 0.0)), r, r * 0.05, mat=CRUST, segments=4)


def listener(m):
    """A blind thing that goes by ear: a hood of stone running into one great horn, a shell of an ear on each side of
    it, a grin across the whole of its head, long arms bound in roots that it walks on, and little legs behind."""
    k = kit(m, ao_distance=0.26, floor=0.74, top=1.4)
    k.joints["core"] = Vector((0.0, -0.05, 1.0))
    k.part("body")
    # a small body under a great head: chest, waist and a hump behind
    k.rock((0.36, 0.3, 0.33), (0.0, -0.06, 1.13), SKIN, seed=4, cuts=3, rough=0.04)
    k.rock((0.24, 0.22, 0.24), (0.0, -0.08, 0.83), SKIN, seed=6, cuts=2, rough=0.04, detail=1)
    m.rock((0.47, 0.4, 0.38), (0.0, -0.22, 1.5), mat=STONE, seed=9, cuts=5, rough=0.06, regions=crowned(3, 0.62))
    for y, z, r in ((-0.55, 1.62, 0.1), (-0.58, 1.36, 0.085)):  # the knots of its back
        k.rock((r, r, r * 0.9), (0.0, y, z), STONE, seed=int(r * 100), cuts=2, detail=1)

    # the head: everything round the grin
    k.joints["neck"] = Vector((0.0, -0.02, 1.46))
    k.part("head")
    k.ball((0.56, 0.3, 0.34), (0.0, 0.14, 1.55), HIDE, sides=10, bands=4)
    k.ball((0.5, 0.17, 0.26), (0.0, 0.34, 1.45), DARK, sides=10, bands=3)  # the throat
    # the hood: a ridge and two slopes running forward into the horn, and a pointed slab down each cheek
    hood(k, ((-0.3, 0.32, 1.66, 1.8, 1.9, 1.62), (-0.05, 0.66, 1.57, 1.98, 2.12, 1.66),
             (0.3, 0.75, 1.62, 2.04, 2.22, 1.76), (0.53, 0.64, 1.8, 2.01, 2.16, 1.7)))
    for s in (-1.0, 1.0):
        cheek = [Vector((s * x, y, z)) for x, y, z in ((0.55, 0.4, 1.86), (0.76, 0.22, 1.86), (0.76, -0.04, 1.7),
                                                       (0.74, 0.1, 1.36), (0.73, 0.26, 1.2), (0.6, 0.42, 1.52))]
        rings = [[p + Vector((-s * 0.16, 0.0, 0.0)) for p in cheek], cheek,
                 [p + Vector((s * 0.035, 0.012, 0.0)) for p in cheek]]
        if s < 0:
            rings = [list(reversed(ring)) for ring in rings]
        slab(k, rings, [STONE, STONE], seed=17 + int(s))
        stem(k, [(s * 0.76, 0.22, 1.86), (s * 0.66, 0.425, 1.84), (s * 0.63, 0.45, 1.52), (s * 0.73, 0.28, 1.21)],
             (0.022, 0.034, 0.03, 0.02), CRUST, sides=4)
    # the brim over the upper teeth
    brim = [(x, 0.6 - x * x * 0.62, 1.69 + x * x * 0.44) for x in (-0.58, -0.4, -0.2, 0.0, 0.2, 0.4, 0.58)]
    k.tube(brim, 0.085, STONE, sides=5)
    k.tube([(x, y + 0.035, z - 0.055) for x, y, z in brim], 0.038, CRUST, sides=4)
    for n, x in enumerate((-0.45, -0.34, -0.23, -0.115, 0.0, 0.115, 0.23, 0.34, 0.45)):
        long = (0.26, 0.2, 0.29, 0.21, 0.3, 0.2, 0.27, 0.19, 0.25)[n] * (1.0 - x * x * 1.3)
        root = Vector((x, 0.6 - x * x * 0.66, 1.66 + x * x * 0.45))
        fang(k, root, root + Vector((-x * 0.07, 0.015, -long)), 0.062 if n % 2 == 0 else 0.05)
    # the horn it hears with: broad out of the hood's ridge, leaning forward and to one side, as if put to a wall
    horn = [(0.0, 0.08, 2.02), (0.11, 0.38, 2.27), (0.27, 0.6, 2.45), (0.47, 0.76, 2.63), (0.71, 0.87, 2.8)]
    stem(k, horn, (0.37, 0.25, 0.155, 0.08, 0.006), STONE, sides=7)
    stem(k, [Vector(horn[2]).lerp(Vector(horn[3]), 0.4), horn[3], Vector(horn[4]) + Vector((0.012, 0.004, 0.008))],
         (0.132, 0.086, 0.008), CRUST, sides=7)
    # the hood drawn up round its root
    for side_x, tip in ((-0.34, (-0.02, 0.36, 2.27)), (0.36, (0.26, 0.4, 2.27))):
        k.m.limb((side_x, 0.22, 2.06), tip, 0.14, 0.03, mat=STONE, segments=4)
    for n, (t, off, r) in enumerate(((0.3, (0.2, 0.0, -0.06), 0.09),)):  # a split
        a, b = Vector(horn[n]), Vector(horn[n + 1])
        k.rock((r, r, r * 1.5), a.lerp(b, t) + Vector(off), STONE, seed=70 + n, cuts=4, detail=1)
    # the ears, out of the hood's sides
    for side, s in (("l", -1.0), ("r", 1.0)):
        root = Vector((s * 0.68, 0.04, 1.93))
        k.joints["ear_" + side] = root
        k.part("ear_" + side)
        ear(k, root, s)

    # the lower jaw, with its own teeth and the point of a chin
    k.joints["jaw"] = Vector((0.0, 0.02, 1.4))
    k.part("jaw")
    lip = [(x, 0.56 - x * x * 0.6, 1.17 + x * x * 0.82) for x in (-0.56, -0.4, -0.2, 0.0, 0.2, 0.4, 0.56)]
    k.tube(lip, 0.082, SKIN, sides=5)
    k.rock((0.4, 0.24, 0.14), (0.0, 0.32, 1.12), SKIN, seed=23, cuts=3, rough=0.04)
    for n, x in enumerate((-0.39, -0.27, -0.16, -0.055, 0.055, 0.16, 0.27, 0.39)):
        long = (0.14, 0.21, 0.13, 0.17, 0.15, 0.12, 0.22, 0.13)[n]
        root = Vector((x, 0.575 - x * x * 0.62, 1.19 + x * x * 0.82))
        fang(k, root, root + Vector((-x * 0.05, 0.02, long)), 0.055 if long > 0.15 else 0.045)
    m.limb((0.0, 0.4, 1.12), (0.0, 0.44, 0.74), 0.17, 0.008, mat=SKIN, segments=6)

    # arms as long as it is tall, bound in roots; the hands rest on the floor
    for side, s in (("l", -1.0), ("r", 1.0)):
        shoulder = Vector((s * 0.55, -0.1, 1.45))
        elbow = Vector((s * 0.88, 0.02, 0.97))
        hand = Vector((s * 0.83, 0.34, 0.27))
        k.joints["shoulder_" + side] = shoulder
        k.joints["elbow_" + side] = elbow
        k.joints["hand_" + side] = hand
        k.part("arm_" + side)
        m.rock((0.22, 0.22, 0.2), shoulder + Vector((s * 0.08, 0.0, 0.04)), mat=STONE, seed=31 + int(s), cuts=4,
               regions=crowned(13, 0.55))
        k.stub(shoulder, elbow, 0.12, 0.095, SKIN, sides=6)
        k.part("fore_" + side)
        k.rock((0.12, 0.12, 0.12), elbow, STONE, seed=35, cuts=3, detail=1)
        k.stub(elbow, hand, 0.105, 0.16, SKIN, sides=8)
        # bands of root wound round the forearm, each sitting a little askew
        for t, skew in ((0.2, 0.025), (0.37, -0.02), (0.55, 0.018), (0.72, -0.024)):
            low, high = elbow.lerp(hand, t), elbow.lerp(hand, t + 0.11)
            r = 0.105 + 0.055 * t
            k.stub(low + Vector((skew, 0.0, -skew * 0.5)), high + Vector((-skew, 0.0, skew * 0.5)), r + 0.018,
                   r + 0.026, ROOT, sides=7)
        # the hand: a knot of stone and three blunt claws curling under
        m.rock((0.185, 0.2, 0.15), hand + Vector((0.0, 0.04, -0.02)), mat=SKIN, seed=40 + int(s), cuts=3, rough=0.04,
               detail=1)
        for x, reach in ((-0.11, 0.27), (0.015, 0.33), (0.135, 0.25)):
            a0 = hand + Vector((s * x, 0.12, -0.03))
            a1 = a0 + Vector((s * x * 0.3, reach * 0.62, -0.05))
            a2 = Vector((a1.x + s * x * 0.15, a1.y + reach * 0.3, 0.015))
            stem(k, [a0, a1, a2], (0.07, 0.056, 0.008), STONE, sides=5)
            m.limb(a1.lerp(a2, 0.4), a2 + (a2 - a1) * 0.06, 0.043, 0.004, mat=CRUST, segments=4)
        stem(k, [hand + Vector((-s * 0.14, 0.0, -0.02)), hand + Vector((-s * 0.25, 0.1, -0.1)),
                 hand + Vector((-s * 0.26, 0.22, -0.22))], (0.065, 0.048, 0.006), STONE, sides=4)
    # a slab strapped to each forearm, older than the roots; the right one is the greater
    for side, s, size in (("l", -1.0, 0.75), ("r", 1.0, 1.0)):
        elbow, hand = k.joints["elbow_" + side], k.joints["hand_" + side]
        k.part("fore_" + side)
        axis = (hand - elbow).normalized()
        away = (Vector((s, 0.3, 0.0)) - axis * axis.dot(Vector((s, 0.3, 0.0)))).normalized()
        across = axis.cross(away)
        mid = elbow.lerp(hand, 0.56) + away * 0.175
        shape = ((-0.36, -0.1), (-0.3, 0.14), (0.3, 0.17), (0.36, -0.02), (0.28, -0.16))
        face = [mid + axis * (u * size) + across * (v * size) for u, v in shape]
        slab(k, [[p - away * 0.07 for p in face], face,
                 [mid + (p - mid) * 0.8 + away * 0.028 for p in face]], [HIDE, STONE], seed=44 + int(s))
        for u, v in ((-0.22, 0.02), (0.22, 0.03)):
            k.lump((0.045 * size, 0.045 * size, 0.045 * size), mid + axis * (u * size) + across * (v * size)
                   + away * 0.04, CRUST, sides=4)

    # the little legs
    for side, s in (("l", -1.0), ("r", 1.0)):
        hip = Vector((s * 0.2, -0.12, 0.8))
        knee = Vector((s * 0.37, 0.07, 0.46))
        foot = Vector((s * 0.37, -0.11, 0.09))
        k.joints["hip_" + side] = hip
        k.joints["knee_" + side] = knee
        k.joints["foot_" + side] = foot
        k.part("thigh_" + side)
        k.stub(hip, knee, 0.12, 0.085, SKIN, sides=6)
        k.part("shin_" + side)
        k.rock((0.095, 0.1, 0.095), knee, STONE, seed=50, cuts=3, detail=1)
        k.stub(knee, foot, 0.075, 0.095, SKIN, sides=6)
        m.rock((0.13, 0.19, 0.085), foot + Vector((s * 0.01, 0.07, -0.015)), mat=STONE, seed=52 + int(s), cuts=4,
               regions=crowned(23, 0.55))
        for x in (-0.055, 0.06):
            k.m.limb((foot.x + x, foot.y + 0.2, 0.07), (foot.x + x * 1.3, foot.y + 0.33, 0.008), 0.042, 0.005,
                     mat=CRUST, segments=4)
    k.close()
