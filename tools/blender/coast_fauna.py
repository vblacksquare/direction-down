"""The fauna of the Ashen Coast (mods/core/coast_fauna.gd): the hopper, the grabber, the spitter and their roe, built by
build_models.py.

One shore made them all: pale ridged shell like the bone and salt of the dead coast, dark wet hide under it, a few
sea-foam lights in a row, and barnacles where they have lain too long. Red is left to what attacks (the game draws it
on the ground).

Every part is tagged with the bone that moves it (army.Kit), and army.RIGS keeps each model's joints for
coast_fauna_anim.py, which bakes their animations.
"""

import math

from mathutils import Vector

from army import Kit

SHELL = "coast_shell"
HIDE = "coast_hide"
WEED = "coast_weed"
FOAM = "coast_foam"
ROE = "coast_roe"

# Linear RGB and emission, added to build_models.MATERIALS.
MATERIALS = {
    SHELL: ((0.5, 0.45, 0.36), 0.0),
    HIDE: ((0.03, 0.052, 0.062), 0.0),
    WEED: ((0.05, 0.085, 0.052), 0.0),
    FOAM: ((0.1, 1.0, 0.46), 1.7),
    ROE: ((0.07, 0.36, 0.24), 0.55),
}


def _kit(m):
    k = Kit(m)
    m.ao = 0.5
    m.ao_distance = 0.16
    m.sharp_angle = 35.0
    # Darker towards the ground, as if the wet had not dried there.
    m.paint = lambda co: (lambda v: (v, v, v))(0.62 + 0.38 * min(1.0, max(0.0, co.z / 0.9)))
    return k


def _barnacle(m, at, size, lit=False):
    at = Vector(at)
    m.cone(size, size * 0.45, size * 0.9, at, mat=SHELL, segments=5)
    m.cone(size * 0.34, 0.0, size * 0.25, at + Vector((0.0, 0.0, size * 0.55)), mat=FOAM if lit else HIDE, segments=5)


def hopper(m):
    """An arched beach hopper the size of a dog's head and shoulders: overlapping plates, long feelers, sprung hind legs."""
    k = _kit(m)
    m.ao_distance = 0.1
    k.joints["core"] = Vector((0.0, 0.0, 0.3))
    k.part("body")
    # the arched back: plates overlapping from the head to the tail
    plates = [(0.2, 0.44, 0.36), (0.02, 0.56, 0.42), (-0.17, 0.46, 0.36)]
    for y, z, w in plates:
        m.block([(w * 0.95, 0.24, z - 0.09), (w, 0.26, z), (w * 0.62, 0.17, z + 0.08), (w * 0.16, 0.1, z + 0.12)], 0.05,
                mat=SHELL, centre=(0.0, y))
    m.blob((0.12, 0.3, 0.1), (0.0, 0.0, 0.3), mat=HIDE)  # belly
    for y, z, w in plates:  # the lights in a row along the spine
        m.blob((0.06, 0.08, 0.04), (0.0, y, z + 0.12), mat=FOAM)
    k.joints["neck"] = Vector((0.0, 0.29, 0.34))
    k.part("head")
    m.blob((0.13, 0.14, 0.11), (0.0, 0.38, 0.34), mat=HIDE)
    m.block([(0.2, 0.16, 0.36), (0.24, 0.2, 0.42), (0.1, 0.1, 0.48)], 0.05, mat=SHELL, centre=(0.0, 0.36))
    for s in (-1.0, 1.0):
        m.blob((0.055, 0.045, 0.055), (s * 0.095, 0.47, 0.37), mat=FOAM)  # eyes
        m.cone(0.035, 0.0, 0.14, (s * 0.06, 0.52, 0.27), rot=(-112, 0, s * -12), mat=SHELL, segments=4)  # nippers
        a, b, c = Vector((s * 0.08, 0.45, 0.45)), Vector((s * 0.26, 0.5, 0.74)), Vector((s * 0.44, 0.1, 0.76))
        m.limb(a, b, 0.03, 0.022, mat=HIDE, segments=4)  # feelers
        m.limb(b, c, 0.022, 0.006, mat=SHELL, segments=4)
    k.joints["tail"] = Vector((0.0, -0.27, 0.33))
    k.part("tail")
    m.block([(0.18, 0.18, 0.22), (0.22, 0.2, 0.29), (0.1, 0.12, 0.36)], 0.05, mat=SHELL, centre=(0.0, -0.36))
    for s in (-1.0, 0.0, 1.0):
        m.cone(0.045, 0.0, 0.2, (s * 0.07, -0.47, 0.19 - abs(s) * 0.02), rot=(128, 0, s * 22), mat=HIDE, segments=4)
    for side, s in (("l", -1.0), ("r", 1.0)):
        for n, (y, reach) in enumerate(((0.2, 0.08), (0.04, -0.02))):
            hip = Vector((s * 0.12, y, 0.27))
            knee = Vector((s * 0.3, y + reach, 0.25))
            foot = Vector((s * 0.34, y + reach * 1.8, 0.02))
            k.joints["leg%d_%s" % (n, side)] = hip
            k.part("leg%d_%s" % (n, side))
            m.limb(hip, knee, 0.05, 0.04, mat=HIDE, segments=4)
            m.limb(knee, foot, 0.042, 0.008, mat=SHELL, segments=4)
        # the spring it hops on: a long thigh up and back, a shin down to the ground
        hip = Vector((s * 0.13, -0.14, 0.3))
        knee = Vector((s * 0.34, -0.46, 0.68))
        foot = Vector((s * 0.4, -0.2, 0.02))
        k.joints["hind_" + side] = hip
        k.part("hind_" + side)
        m.limb(hip, knee, 0.1, 0.055, mat=SHELL, segments=5)
        m.blob((0.06, 0.06, 0.06), knee, mat=FOAM)
        m.limb(knee, foot, 0.055, 0.02, mat=HIDE, segments=4)
        m.limb(foot, foot + Vector((s * 0.03, 0.13, 0.0)), 0.016, 0.004, mat=SHELL, segments=4)
    k.close()


def grabber(m):
    """A clam that walks: a wide barnacled lid over a toothed maw, two long hooked arms, and a lure on a stalk. Buried
    (coast_fauna_anim.grabber sinks it), only the top of the lid and the lure show."""
    k = _kit(m)
    k.joints["core"] = Vector((0.0, 0.0, 0.55))
    # lower shell and the meat in it
    k.part("body")
    m.lathe([(0.34, 0.3), (0.66, 0.42), (0.74, 0.55)], segments=9, mat=SHELL)
    m.lathe([(0.7, 0.54), (0.5, 0.63), (0.0, 0.66)], segments=9, mat=HIDE)
    for i in range(9):  # teeth round the front
        a = math.tau * (i / 18.0) + 0.1
        at = Vector((math.cos(a) * 0.68, math.sin(a) * 0.68, 0.6))
        m.cone(0.045, 0.0, 0.17, at + Vector((0.0, 0.0, 0.06)), rot=(0, 0, 0), mat=SHELL, segments=4)
    for i in range(3):  # the throat's light, seen when the lid lifts
        m.blob((0.07, 0.07, 0.05), ((i - 1) * 0.17, 0.25 - abs(i - 1) * 0.06, 0.66), mat=FOAM)
    # the lid: ridged, hinged at the back
    k.joints["hinge"] = Vector((0.0, -0.6, 0.66))
    k.part("lid")
    m.lathe([(0.82, 0.68), (0.72, 0.82), (0.46, 0.96), (0.16, 1.03), (0.0, 1.04)], segments=9, mat=SHELL)
    m.lathe([(0.7, 0.7), (0.0, 0.73)], segments=9, mat=HIDE)
    for i in range(6):  # ridges down the lid
        a = math.tau * i / 6.0 + 0.5
        top = Vector((math.cos(a) * 0.18, math.sin(a) * 0.18, 1.04))
        mid = Vector((math.cos(a) * 0.55, math.sin(a) * 0.55, 0.95))
        rim = Vector((math.cos(a) * 0.86, math.sin(a) * 0.86, 0.69))
        m.limb(top, mid, 0.035, 0.06, mat=HIDE, segments=4)
        m.limb(mid, rim, 0.06, 0.02, mat=HIDE, segments=4)
    for at, size, lit in (((0.34, -0.18, 0.97), 0.11, True), ((-0.4, 0.14, 0.95), 0.14, False),
                          ((0.1, -0.5, 0.9), 0.1, False), ((-0.2, -0.3, 1.02), 0.08, True),
                          ((0.48, 0.3, 0.87), 0.09, False)):
        _barnacle(m, at, size, lit)
    for x, y in ((-0.5, -0.45), (0.55, -0.35), (0.0, -0.72)):  # weed trailing off it
        m.limb((x, y, 0.82), (x * 1.3, y * 1.25, 0.34), 0.06, 0.0, mat=WEED, segments=4)
    # the lure: what stands up out of the sand and the water
    k.joints["lure"] = Vector((0.0, -0.22, 1.0))
    k.part("lure")
    a, b, c, d = Vector((0, -0.22, 0.98)), Vector((0, -0.46, 1.6)), Vector((0, -0.12, 2.06)), Vector((0, 0.24, 1.94))
    m.limb(a, b, 0.07, 0.048, mat=HIDE, segments=5)
    m.limb(b, c, 0.048, 0.036, mat=HIDE, segments=5)
    m.limb(c, d, 0.036, 0.028, mat=HIDE, segments=5)
    m.blob((0.22, 0.22, 0.27), d + Vector((0.0, 0.07, -0.17)), mat=FOAM, detail=2)
    m.cone(0.18, 0.05, 0.13, d + Vector((0.0, 0.05, 0.05)), mat=SHELL, segments=5)
    for side, s in (("l", -1.0), ("r", 1.0)):
        shoulder = Vector((s * 0.62, 0.22, 0.56))
        elbow = Vector((s * 1.02, 0.44, 0.92))
        claw = Vector((s * 0.68, 0.98, 0.5))
        k.joints["shoulder_" + side] = shoulder
        k.joints["elbow_" + side] = elbow
        k.part("arm_" + side)
        m.blob((0.14, 0.14, 0.13), shoulder, mat=HIDE)
        m.limb(shoulder, elbow, 0.11, 0.075, mat=HIDE, segments=6)
        mid = shoulder.lerp(elbow, 0.55)
        m.limb(mid, elbow, 0.12, 0.1, mat=SHELL, segments=6)
        k.part("fore_" + side)
        m.blob((0.095, 0.095, 0.095), elbow, mat=SHELL)
        m.limb(elbow, claw, 0.085, 0.13, mat=SHELL, segments=6)
        hook = claw + Vector((s * -0.06, 0.34, -0.14))
        m.limb(claw, hook, 0.12, 0.0, mat=SHELL, segments=5)
        m.limb(claw + Vector((s * -0.1, -0.02, -0.06)), hook + Vector((s * -0.1, -0.04, -0.14)), 0.07, 0.0, mat=HIDE,
               segments=4)
        m.blob((0.05, 0.07, 0.05), claw + Vector((0.0, 0.02, 0.13)), mat=FOAM)
        for n, (y, out) in enumerate(((0.12, 0.98), (-0.34, 0.9))):
            hip = Vector((s * 0.46, y, 0.44))
            knee = Vector((s * out, y * 1.4, 0.52))
            foot = Vector((s * (out + 0.1), y * 1.7, 0.02))
            k.joints["leg%d_%s" % (n, side)] = hip
            k.part("leg%d_%s" % (n, side))
            m.limb(hip, knee, 0.1, 0.075, mat=HIDE, segments=5)
            m.limb(knee, foot, 0.085, 0.02, mat=SHELL, segments=5)
    k.close()


def spitter(m):
    """A barnacle grown as tall as a child, up on four crooked legs: brine swells in the sac under its mouth."""
    k = _kit(m)
    k.joints["core"] = Vector((0.0, 0.0, 0.66))
    k.part("body")
    m.blob((0.34, 0.34, 0.2), (0.0, 0.0, 0.66), mat=HIDE, detail=2)  # hub
    # the shell tower, leaning back, in ridged courses
    m.lathe([(0.4, 0.72), (0.46, 0.84), (0.34, 0.9), (0.39, 1.04), (0.28, 1.12), (0.33, 1.28), (0.22, 1.42),
             (0.26, 1.56)], segments=8, mat=SHELL)
    for i in range(5):  # ribs up its sides
        a = math.tau * i / 5.0 + 1.9
        low = Vector((math.cos(a) * 0.48, math.sin(a) * 0.48, 0.76))
        high = Vector((math.cos(a) * 0.28, math.sin(a) * 0.28, 1.5))
        m.limb(low, high, 0.055, 0.02, mat=HIDE, segments=4)
    for at, size, lit in (((0.3, -0.14, 0.9), 0.09, False), ((-0.26, -0.18, 1.08), 0.07, True),
                          ((-0.28, 0.1, 0.84), 0.08, False)):
        _barnacle(m, at, size, lit)
    for x, y in ((0.3, -0.22), (-0.3, -0.2), (0.05, -0.36)):
        m.limb((x, y, 0.82), (x * 1.3, y * 1.4, 0.3), 0.045, 0.0, mat=WEED, segments=4)
    for x, z, r in ((-0.13, 0.66, 0.055), (0.0, 0.6, 0.075), (0.13, 0.68, 0.05)):  # eyes, low and in front
        m.blob((r, r, r), (x, 0.32, z), mat=FOAM)
    # the mouth: plates round a lit throat
    k.joints["mouth"] = Vector((0.0, 0.0, 1.54))
    k.part("mouth")
    for i in range(6):
        a = math.tau * i / 6.0 + math.pi / 2
        foot = Vector((math.cos(a) * 0.22, math.sin(a) * 0.22, 1.54))
        tip = Vector((math.cos(a) * 0.4, math.sin(a) * 0.4, 1.86 + (0.1 if i % 2 else 0.0)))
        m.limb(foot, tip, 0.11, 0.012, mat=SHELL, segments=4)
        if i % 2:
            m.blob((0.065, 0.065, 0.09), tip, mat=FOAM)  # a ring of lights up high: the one that shoots
    m.blob((0.18, 0.18, 0.09), (0.0, 0.0, 1.58), mat=FOAM)
    # the sac of brine under the mouth, in front
    k.joints["sac"] = Vector((0.0, 0.24, 0.96))
    k.part("sac")
    m.blob((0.15, 0.13, 0.17), (0.0, 0.34, 0.9), mat=ROE, detail=2)
    for x, z in ((-0.08, 0.95), (0.08, 0.86)):
        m.blob((0.035, 0.03, 0.035), (x, 0.47, z), mat=FOAM)
    for side, s in (("l", -1.0), ("r", 1.0)):
        for n, y in enumerate((1.0, -1.0)):
            hip = Vector((s * 0.24, y * 0.2, 0.66))
            knee = Vector((s * 0.66, y * 0.5, 0.92))
            foot = Vector((s * 0.82, y * 0.66, 0.02))
            k.joints["leg%d_%s" % (n, side)] = hip
            k.part("leg%d_%s" % (n, side))
            m.limb(hip, knee, 0.12, 0.085, mat=HIDE, segments=5)
            m.blob((0.11, 0.11, 0.11), knee, mat=SHELL)
            m.limb(knee, foot, 0.09, 0.016, mat=SHELL, segments=5)
    k.close()


def roe(m):
    """The coast's clutch: heaps of glowing roe in dead weed, among the shells of what guarded it before."""
    m.ao = 0.5
    m.ao_distance = 0.3
    m.sharp_angle = 35.0
    m.lathe([(1.25, 0.0), (0.98, 0.16), (0.55, 0.3), (0.0, 0.34)], segments=9, mat=WEED)
    heaps = [((0.0, 0.0, 0.66), 0.5), ((0.6, 0.22, 0.4), 0.3), ((-0.52, 0.34, 0.42), 0.32), ((-0.16, -0.62, 0.4), 0.3),
             ((0.48, -0.4, 0.34), 0.24), ((0.05, 0.1, 1.14), 0.3)]
    for h, (centre, r) in enumerate(heaps):
        c = Vector(centre)
        m.blob((r * 0.82, r * 0.82, r * 0.82), c, mat=HIDE, detail=2)
        count = 6 if r > 0.35 else 4
        for i in range(count):  # the eggs over the heap, spread along a spiral
            z = 1.0 - 1.4 * (i + 0.5) / count
            a = i * 2.4 + h
            d = Vector((math.cos(a) * math.sqrt(1 - z * z), math.sin(a) * math.sqrt(1 - z * z), z))
            size = r * (0.34 + 0.1 * ((i + h) % 3))
            at = c + d * r * 0.86
            m.blob((size, size, size), at, mat=ROE, detail=2)
            if (i + h) % 3 == 0:
                m.blob((size * 0.36, size * 0.36, size * 0.36), at + d * size * 0.9, mat=FOAM)
    for k in range(5):  # broken shells standing round it
        a = math.tau * k / 5 + 0.75
        foot = Vector((math.cos(a) * 1.12, math.sin(a) * 1.12, 0.04))
        knee = Vector((math.cos(a) * 1.14, math.sin(a) * 1.14, 0.9))
        tip = Vector((math.cos(a) * 0.72, math.sin(a) * 0.72, 1.5 + 0.12 * (k % 2)))
        m.limb(foot, knee, 0.19, 0.13, mat=SHELL, segments=4)
        m.limb(knee, tip, 0.13, 0.0, mat=SHELL, segments=4)
        _barnacle(m, foot + Vector((0.0, 0.0, 0.28)), 0.15)
