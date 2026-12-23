"""The fauna of the Ashen Coast (mods/core/coast_fauna.gd): the hopper, the grabber, the spitter and their roe, built by
build_models.py.

One shore made them all, in the same shapes as the first planet's fauna: big chipped masses, a face with a mood, and a
few calm natural colours: thick salt-pale shell, slate-green wet hide, weed grown where they have lain too long, and a
little sea-foam light in their eyes. Each kind is one thing: the hopper a curled back on great hind legs, the grabber a
great lid with two fat claws, the spitter a sour barnacle with a swollen chin. Red is left to what attacks (the game
draws it on the ground).

Every part is tagged with the bone that moves it (army.Kit), and army.RIGS keeps each model's joints for
coast_fauna_anim.py, which bakes their animations.
"""

import math

from mathutils import Matrix, Vector, noise

from army import Kit, mottle

SHELL = "coast_shell"
HIDE = "coast_hide"
WEED = "coast_weed"
FOAM = "coast_foam"
ROE = "coast_roe"
LAMP = "coast_lamp"

# Linear RGB and emission, added to build_models.MATERIALS.
MATERIALS = {
    SHELL: ((0.78, 0.4, 0.27), 0.0),
    HIDE: ((0.035, 0.14, 0.14), 0.0),
    WEED: ((0.2, 0.3, 0.05), 0.0),
    FOAM: ((0.22, 0.85, 0.48), 0.75),
    ROE: ((0.055, 0.33, 0.24), 0.22),
    LAMP: ((1.0, 0.42, 0.05), 1.1),
}


def _kit(m, ao_distance=0.18):
    k = Kit(m, ao=0.5, ao_distance=ao_distance)
    # Darker towards the ground, as if the wet had not dried there.
    m.paint = mottle(3.0, 0.62, 0.9)
    return k


def _weedy(seed, up=0.62):
    """Weed in patches over what faces the sky (Model.rock's regions)."""

    def regions(local, normal):
        return WEED if normal.z > up and noise.noise(local * 1.9 + Vector((seed * 2.7, 0.0, seed))) > 0.04 else None

    return regions


def _barnacle(m, at, size):
    at = Vector(at)
    m.cone(size, size * 0.55, size * 0.95, at, mat=SHELL, segments=6)
    m.cone(size * 0.42, 0.0, size * 0.18, at + Vector((0.0, 0.0, size * 0.55)), mat=HIDE, segments=5)


def _eye(k, at, r, lid=0.0, side=1.0):
    """A round wet eye looking forward: foam light and a dark pupil. lid: how far a heavy lid hangs over it, 0..1."""
    at = Vector(at)
    k.stud(at, r, r, r * 0.45, FOAM, sides=8)
    k.stud(at + Vector((-side * r * 0.1, r * 0.48, -r * 0.08)), r * 0.36, r * 0.5, r * 0.2, HIDE, sides=6)
    if lid > 0.0:
        k.lump((r * 1.3, r * 0.85, r * 0.42), at + Vector((0.0, r * 0.16, r * (1.12 - lid))), SHELL,
               rot=(0, side * 14, 0), sides=7)


def hopper(m):
    """A beach hopper curled like a fist: three thick plates, two great round eyes under them, sprung hind legs."""
    k = _kit(m, 0.12)
    k.joints["core"] = Vector((0.0, 0.0, 0.3))
    k.part("body")
    for n, (y, z, radii) in enumerate(((0.1, 0.43, (0.26, 0.19, 0.2)), (-0.09, 0.47, (0.28, 0.2, 0.22)),
                                       (-0.27, 0.39, (0.21, 0.17, 0.17)))):
        k.m.rock(radii, (0.0, y, z), rot=(12 - n * 20, 0, 0), mat=SHELL, seed=n + 2, cuts=3, rough=0.04)
    k.lump((0.19, 0.3, 0.14), (0.0, -0.04, 0.3), HIDE, sides=8)  # belly
    k.joints["neck"] = Vector((0.0, 0.22, 0.34))
    k.part("head")
    k.ball((0.21, 0.18, 0.17), (0.0, 0.32, 0.36), HIDE, sides=10, bands=4)
    k.lump((0.2, 0.13, 0.08), (0.0, 0.3, 0.52), SHELL, sides=8)  # its brow plate
    for s in (-1.0, 1.0):
        _eye(k, (s * 0.11, 0.47, 0.41), 0.095, side=s)
        k.horn([(s * 0.06, 0.45, 0.27), (s * 0.09, 0.55, 0.22), (s * 0.02, 0.59, 0.17)], 0.05, mat=SHELL)  # scrapers
        a, b, c = Vector((s * 0.09, 0.38, 0.54)), Vector((s * 0.2, 0.42, 0.68)), Vector((s * 0.3, 0.33, 0.7))
        k.tube([a, b, c, (s * 0.37, 0.24, 0.66)], 0.042, SHELL, sides=5)  # short curled feelers
    k.joints["tail"] = Vector((0.0, -0.33, 0.34))
    k.part("tail")
    for x, size in ((-0.11, 0.8), (0.0, 1.0), (0.11, 0.8)):
        k.lump((0.075 * size, 0.14 * size, 0.04), (x, -0.45, 0.26), SHELL if x == 0.0 else HIDE, rot=(32, 0, -x * 160),
               sides=7)
    for side, s in (("l", -1.0), ("r", 1.0)):
        for n, (y, reach) in enumerate(((0.19, 0.07), (0.01, -0.01))):
            hip = Vector((s * 0.15, y, 0.28))
            knee = Vector((s * 0.29, y + reach, 0.24))
            foot = Vector((s * 0.32, y + reach * 1.7, 0.03))
            k.joints["leg%d_%s" % (n, side)] = hip
            k.part("leg%d_%s" % (n, side))
            k.stub(hip, knee, 0.06, 0.055, HIDE, sides=5)
            m.limb(knee, foot, 0.065, 0.015, mat=SHELL, segments=5)
        # the spring it hops on: a drumstick up and back, a shin down to the ground
        hip = Vector((s * 0.2, -0.13, 0.31))
        knee = Vector((s * 0.47, -0.36, 0.7))
        foot = Vector((s * 0.46, -0.1, 0.04))
        k.joints["hind_" + side] = hip
        k.part("hind_" + side)
        k.stub(hip, knee, 0.1, 0.13, SHELL, bulge=1.3)
        k.stub(knee, foot, 0.085, 0.055, HIDE, sides=5)
        k.lump((0.06, 0.11, 0.035), foot + Vector((s * 0.02, 0.06, 0.0)), SHELL)
    k.close()


def grabber(m):
    """A great lid that walks: greedy eyes peering out from under it, two claws like sacks, and a lure that shines like a
    window. Buried (coast_fauna_anim.grabber sinks it), only the top of the lid and the lure show."""
    k = _kit(m, 0.26)
    k.joints["core"] = Vector((0.0, 0.0, 0.55))
    k.part("body")
    k.m.rock((0.74, 0.7, 0.25), (0.0, -0.02, 0.43), mat=SHELL, seed=5, cuts=4, rough=0.04)  # lower shell
    k.ball((0.62, 0.55, 0.19), (0.0, 0.1, 0.63), HIDE, sides=12, bands=4)  # the meat in it, its face
    for s in (-1.0, 1.0):
        _eye(k, (s * 0.22, 0.65, 0.76), 0.13, side=s)
        k.lump((0.2, 0.09, 0.06), (s * 0.23, 0.68, 0.9), HIDE, rot=(0, -s * 24, 0), sides=7)  # greedy brows
    for x, size in ((-0.52, 0.2), (-0.34, 0.14), (-0.06, 0.11), (0.1, 0.13), (0.36, 0.15), (0.53, 0.19)):
        y = 0.7 - x * x * 0.6  # blunt uneven teeth round the front
        m.limb((x, y, 0.52), (x * 1.04, y + 0.06, 0.52 + size), 0.075, 0.018, mat=SHELL, segments=5)
    # the lid: a great chipped shell, hinged at the back, grown with weed and barnacles
    k.joints["hinge"] = Vector((0.0, -0.6, 0.66))
    k.part("lid")
    m.rock((0.89, 0.84, 0.41), (0.0, -0.07, 1.06), mat=SHELL, seed=12, cuts=6, rough=0.06, detail=2,
           regions=_weedy(3, 0.66))
    for i in range(7):  # the scalloped lip
        a = math.pi * (i / 6.0) * 1.1 - 0.16
        k.lump((0.15, 0.13, 0.085), (math.cos(a) * 0.76, math.sin(a) * 0.68 - 0.02, 0.96), SHELL,
               rot=(0, 0, math.degrees(a)), sides=6)
    for at, size in (((0.38, -0.2, 1.36), 0.14), ((-0.44, 0.08, 1.31), 0.17), ((0.2, -0.56, 1.24), 0.12),
                     ((-0.22, 0.3, 1.36), 0.09)):
        _barnacle(m, at, size)
    for x, y in ((-0.66, -0.42), (0.7, -0.3), (0.05, -0.82)):  # weed trailing off it
        k.tube([(x, y, 1.08), (x * 1.18, y * 1.14, 0.82), (x * 1.22, y * 1.18, 0.42)], 0.07, WEED, sides=4)
    k.joints["lure"] = Vector((0.0, -0.28, 1.3))
    k.part("lure")
    k.tube([(0.0, -0.28, 1.28), (0.0, -0.46, 1.66), (0.0, -0.28, 1.96), (0.0, 0.02, 2.03), (0.0, 0.22, 1.95)], 0.085,
           HIDE, sides=5)
    k.lump((0.19, 0.19, 0.21), (0.0, 0.3, 1.72), LAMP, sides=8)
    k.lump((0.2, 0.2, 0.09), (0.0, 0.29, 1.93), SHELL, sides=8)  # its hood
    for s in (-1.0, 1.0):  # the window's frame
        k.tube([(s * 0.13, 0.3, 1.9), (s * 0.2, 0.3, 1.72), (s * 0.09, 0.3, 1.54)], 0.028, HIDE, sides=4)
    for side, s in (("l", -1.0), ("r", 1.0)):
        shoulder = Vector((s * 0.66, 0.2, 0.6))
        elbow = Vector((s * 1.02, 0.42, 0.88))
        claw = Vector((s * 0.76, 0.9, 0.58))
        k.joints["shoulder_" + side] = shoulder
        k.joints["elbow_" + side] = elbow
        k.part("arm_" + side)
        k.stub(shoulder, elbow, 0.13, 0.11, HIDE)
        k.lump((0.17, 0.17, 0.15), shoulder.lerp(elbow, 0.82), SHELL, sides=7)
        k.part("fore_" + side)
        k.stub(elbow, claw, 0.1, 0.14, HIDE)
        # the claw: a fat mitten and the thumb that closes on it
        k.m.rock((0.23, 0.31, 0.19), claw + Vector((0.0, 0.14, 0.05)), rot=(8, 0, s * 14), mat=SHELL, seed=20 + int(s),
                 cuts=3, rough=0.04)
        k.horn([claw + Vector((s * -0.08, 0.34, 0.08)), claw + Vector((s * -0.17, 0.55, 0.0)),
                claw + Vector((s * -0.24, 0.57, -0.13))], 0.11, mat=SHELL)
        k.horn([claw + Vector((s * -0.17, 0.08, -0.1)), claw + Vector((s * -0.25, 0.34, -0.19)),
                claw + Vector((s * -0.24, 0.52, -0.16))], 0.09, mat=HIDE)
        for n, (y, out) in enumerate(((0.1, 0.96), (-0.38, 0.88))):
            hip = Vector((s * 0.5, y, 0.45))
            knee = Vector((s * out, y * 1.35, 0.5))
            foot = Vector((s * (out + 0.08), y * 1.6, 0.03))
            k.joints["leg%d_%s" % (n, side)] = hip
            k.part("leg%d_%s" % (n, side))
            k.stub(hip, knee, 0.12, 0.11, HIDE)
            m.limb(knee, foot, 0.13, 0.035, mat=SHELL, segments=6)
    k.close()


def spitter(m):
    """A barnacle grown as tall as a child, up on four short legs: a sour face, a puckered crater of a mouth, and brine
    swelling in the bag under its chin."""
    k = _kit(m, 0.22)
    k.joints["core"] = Vector((0.0, 0.0, 0.66))
    k.part("body")
    k.lump((0.36, 0.34, 0.2), (0.0, 0.0, 0.64), HIDE, sides=9)  # hub
    for n, (z, y, radii) in enumerate(((0.92, 0.0, (0.5, 0.47, 0.31)), (1.26, -0.04, (0.42, 0.4, 0.29)),
                                       (1.54, -0.06, (0.33, 0.32, 0.23)))):  # the courses of its tower
        m.rock(radii, (0.0, y, z), mat=SHELL, seed=30 + n, cuts=4, rough=0.05, regions=_weedy(8 + n, 0.55))
    for at, size in (((0.42, -0.14, 1.12), 0.1), ((-0.38, -0.2, 1.4), 0.085), ((-0.46, 0.08, 0.98), 0.1)):
        _barnacle(m, at, size)
    for x, y in ((0.34, -0.3), (-0.32, -0.32), (0.06, -0.46)):
        k.tube([(x, y, 1.0), (x * 1.2, y * 1.18, 0.74), (x * 1.24, y * 1.2, 0.38)], 0.055, WEED, sides=4)
    for s in (-1.0, 1.0):  # half shut eyes under one heavy ridge
        _eye(k, (s * 0.16, 0.39, 1.31), 0.105, lid=0.5, side=s)
        k.lump((0.19, 0.12, 0.065), (s * 0.16, 0.39, 1.45), SHELL, rot=(0, s * 20, 0), sides=7)
    k.tube([(-0.2, 0.4, 1.04), (-0.1, 0.46, 1.12), (0.1, 0.46, 1.12), (0.2, 0.4, 1.04)], 0.045, HIDE,
           sides=5)  # the turned down mouth
    k.joints["mouth"] = Vector((0.0, -0.04, 1.66))
    k.part("mouth")
    root = Vector((0.0, -0.05, 1.68))
    tip = Matrix.Rotation(math.radians(-30), 3, "X")  # leans forward, so its throat is seen from the front
    rings = []  # the fat lips it spits out of, puckered
    for r, z in ((0.19, -0.08), (0.2, 0.06), (0.36, 0.2), (0.4, 0.3), (0.29, 0.34), (0.19, 0.24), (0.13, 0.08)):
        rings.append([m.bm.verts.new(root + tip @ Vector((math.cos(math.tau * i / 9) * r * (1.0 + 0.09 * (i % 2)),
                                                          math.sin(math.tau * i / 9) * r * (1.0 + 0.09 * (i % 2)), z)))
                      for i in range(9)])
    m._skin_rings(rings, SHELL)
    lean = (-30, 0, 0)
    k.lump((0.19, 0.19, 0.05), root + tip @ Vector((0.0, 0.0, 0.21)), FOAM, rot=lean, sides=9)
    for a in (0.3, 2.2, 3.9, 5.3):  # warts round the lips
        k.lump((0.085, 0.085, 0.07), root + tip @ Vector((math.cos(a) * 0.38, math.sin(a) * 0.38, 0.27)), SHELL,
               rot=lean, sides=6)
    # the bag of brine under its chin
    k.joints["sac"] = Vector((0.0, 0.26, 0.98))
    k.part("sac")
    k.ball((0.27, 0.23, 0.2), (0.0, 0.43, 0.76), ROE, sides=10, bands=5)
    for x, y, z in ((-0.13, 0.61, 0.79), (0.08, 0.65, 0.71), (0.17, 0.58, 0.84)):
        k.lump((0.04, 0.03, 0.04), (x, y, z), FOAM, sides=5)
    for side, s in (("l", -1.0), ("r", 1.0)):
        for n, y in enumerate((1.0, -1.0)):
            hip = Vector((s * 0.26, y * 0.2, 0.64))
            knee = Vector((s * 0.68, y * 0.48, 0.86))
            foot = Vector((s * 0.66, y * 0.58, 0.03))
            k.joints["leg%d_%s" % (n, side)] = hip
            k.part("leg%d_%s" % (n, side))
            k.stub(hip, knee, 0.15, 0.15, HIDE)
            k.lump((0.17, 0.17, 0.16), knee, SHELL, sides=7)
            k.stub(knee, foot, 0.15, 0.08, SHELL, bulge=1.3)
            k.lump((0.12, 0.13, 0.06), foot + Vector((s * 0.02, y * 0.02, 0.02)), HIDE, sides=6)
    k.close()


def roe(m):
    """The coast's clutch: a heap of great eggs in the two halves of what guarded it before, some of them nearly
    ready, with eyes."""
    k = Kit(m, ao=0.55, ao_distance=0.34)
    m.paint = mottle(2.0, 0.62, 1.0)
    m.lathe([(1.24, 0.0), (1.16, 0.2), (0.8, 0.3), (0.3, 0.36)], segments=11, mat=WEED)
    for i in range(7):  # stones and shells round the foot
        a = math.tau * i / 7 + 0.4
        k.rock((0.3, 0.26, 0.2), (math.cos(a) * 1.02, math.sin(a) * 1.02, 0.14), SHELL if i % 3 else HIDE, seed=40 + i)
    eggs = [((0.0, 0.0, 0.82), 0.55), ((0.64, 0.24, 0.55), 0.33), ((-0.56, 0.36, 0.58), 0.36),
            ((-0.18, -0.66, 0.56), 0.33), ((0.52, -0.46, 0.48), 0.27), ((0.08, 0.66, 0.46), 0.27),
            ((-0.72, -0.24, 0.44), 0.25), ((0.1, 0.04, 1.4), 0.28)]
    for h, (centre, r) in enumerate(eggs):
        c = Vector(centre)
        k.ball((r, r, r * 1.04), c, ROE, sides=10, bands=5)
        out = Vector((c.x, c.y, 0.0))
        out = out.normalized() if out.length > 0.2 else Vector((0.0, 1.0, 0.0))
        side = out.cross(Vector((0.0, 0.0, 1.0)))
        if h in (0, 2, 3, 1):  # those that look out, not yet awake
            face = c + out * r * 0.93 + Vector((0.0, 0.0, r * 0.12))
            turn = Vector((0.0, 1.0, 0.0)).rotation_difference(out).to_matrix()
            for s in (-1.0, 1.0):
                k.lump((r * 0.22, r * 0.09, r * 0.17), face + turn @ Vector((s * r * 0.34, 0.0, 0.0)), HIDE,
                       rot=tuple(math.degrees(v) for v in turn.to_euler()))
                k.lump((r * 0.075, r * 0.05, r * 0.06), face + turn @ Vector((s * r * 0.34 - r * 0.06, r * 0.08, r * 0.05)),
                       FOAM, rot=tuple(math.degrees(v) for v in turn.to_euler()))
        k.lump((r * 0.16, r * 0.16, r * 0.12), c + out * r * 0.4 + side * r * 0.3 + Vector((0.0, 0.0, r * 0.88)), FOAM,
               sides=6)
    for i, (a, tall, lean) in enumerate(((0.3, 1.0, 1.2), (2.9, 1.22, 1.12), (4.3, 1.56, 0.82), (5.3, 1.05, 1.05))):
        d = Vector((math.cos(a), math.sin(a), 0.0))
        foot = d * 1.16 + Vector((0.0, 0.0, 0.1))
        top = d * lean + Vector((0.0, 0.0, tall))
        mid = foot.lerp(top, 0.5) + d * 0.24
        axis = (top - foot).normalized()
        frame = Matrix.Translation(mid) @ Vector((0.0, 0.0, 1.0)).rotation_difference(axis).to_matrix().to_4x4() \
            @ Matrix.Rotation(a, 4, "Z") @ Matrix.Diagonal((0.15, 0.36, (top - foot).length / 2 * 1.1, 1.0))
        m.rock(None, None, mat=SHELL, seed=50 + i, cuts=4, rough=0.06, matrix=frame, regions=_weedy(60 + i, 0.4))
        _barnacle(m, mid + d * 0.18, 0.13)
    for a in (2.3, 3.6, 4.9):
        d = Vector((math.cos(a), math.sin(a), 0.0))
        k.tube([d * 0.35 + Vector((0, 0, 1.0)), d * 0.8 + Vector((0, 0, 0.72)), d * 1.18 + Vector((0, 0, 0.12))], 0.075,
               WEED, sides=4)
    k.close()
