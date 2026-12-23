"""What stands in the middle of a camp (mods/core/camps.gd): the fauna's clutch and the army's beacon, built by
build_models.py. Both stand still, so they have no bones and no animations."""

import math

from mathutils import Vector

from army import MAGENTA, ORANGE, PLATE, TRIM


def _around(r, angle, z):
    return Vector((r * math.cos(angle), r * math.sin(angle), z))


def nest_heart(m):
    """A mound of chipped stone and clay holding egg sacs that glow from inside, under arching ribs."""
    m.ao = 0.5
    m.ao_distance = 0.35
    m.sharp_angle = 35.0
    m.lathe([(1.35, 0.0), (1.1, 0.22), (0.72, 0.42), (0.3, 0.5)], segments=9, mat="body")
    for k in range(7):  # stones round the foot
        a = math.tau * k / 7 + 0.3
        m.rock((0.36, 0.3, 0.24), _around(1.08, a, 0.14), mat="body", seed=k + 3, detail=1)
    sacs = [((0.0, 0.0, 1.18), 0.55, 0.8), ((0.62, 0.3, 0.72), 0.34, 0.46), ((-0.55, 0.42, 0.66), 0.3, 0.42),
            ((-0.2, -0.68, 0.7), 0.33, 0.45), ((0.55, -0.45, 0.58), 0.24, 0.32)]
    for (x, y, z), r, h in sacs:
        m.blob((r, r, h), (x, y, z), mat="body", detail=2)
        for k in range(4):  # the light shows through slits, bulging with the sac
            a = math.tau * k / 4 + x + 0.4
            low, middle, high = (Vector((x, y, z)) + _around(r * out, a + turn, h * up)
                                 for out, turn, up in ((0.88, 0.0, -0.55), (1.04, 0.2, 0.0), (0.8, 0.4, 0.62)))
            m.limb(low, middle, r * 0.05, r * 0.17, mat="neon", segments=4)
            m.limb(middle, high, r * 0.17, r * 0.04, mat="neon", segments=4)
        m.blob((r * 0.2, r * 0.2, r * 0.16), (x, y, z + h * 0.95), mat="neon")
    for k in range(5):  # ribs arching over
        a = math.tau * k / 5 + 0.75
        foot, knee, tip = _around(1.2, a, 0.1), _around(1.15, a, 1.45), _around(0.42, a, 2.2)
        m.limb(foot, knee, 0.15, 0.11, mat="body", segments=5)
        m.limb(knee, tip, 0.11, 0.0, mat="body", segments=5)
        m.blob((0.13, 0.13, 0.13), knee, mat="body")


def army_beacon(m):
    """A tripod mast of the army's armour and bronze with an orange fire caged at the top, seen from far off."""
    m.ao = 0.45
    m.ao_distance = 0.3
    m.sharp_angle = 35.0
    for k in range(3):  # legs
        a = math.tau * k / 3 + math.pi / 2
        foot, hip = _around(0.95, a, 0.0), _around(0.2, a, 1.5)
        m.limb(foot, hip, 0.17, 0.11, mat=PLATE, segments=6)
        m.box((0.42, 0.42, 0.14), _around(0.95, a, 0.07), rot=(0, 0, math.degrees(a)), mat=TRIM)
        mid = foot.lerp(hip, 0.45)
        m.limb(mid, mid.lerp(hip, 0.35), 0.19, 0.17, mat=ORANGE, segments=6)
    m.lathe([(0.34, 1.3), (0.4, 1.5), (0.26, 1.7)], segments=6, mat=TRIM)
    m.lathe([(0.22, 1.6), (0.16, 3.0), (0.12, 3.9)], segments=6, mat=PLATE)
    for z, r in ((2.15, 0.215), (2.75, 0.185), (3.35, 0.155)):
        m.lathe([(r, z), (r, z + 0.07)], segments=6, mat=MAGENTA)
    for k in range(2):  # two hung plates, the army's marks on them
        a = math.pi * k
        arm = _around(0.62, a, 3.25)
        m.limb((0.0, 0.0, 3.3), arm, 0.07, 0.05, mat=TRIM, segments=4)
        m.box((0.05, 0.34, 0.85), _around(0.55, a, 2.82), mat=PLATE)
        m.box((0.07, 0.12, 0.55), _around(0.55, a, 2.85), mat=MAGENTA)
    m.lathe([(0.16, 3.85), (0.5, 4.1), (0.44, 4.2)], segments=6, mat=TRIM)  # bowl
    m.blob((0.3, 0.3, 0.46), (0.0, 0.0, 4.55), mat=ORANGE, detail=1)  # the fire
    for k in range(4):  # the cage, tusks closing over it
        a = math.tau * k / 4 + math.pi / 4
        m.limb(_around(0.44, a, 4.12), _around(0.56, a, 4.62), 0.075, 0.05, mat=PLATE, segments=4)
        m.limb(_around(0.56, a, 4.62), _around(0.16, a, 5.12), 0.05, 0.0, mat=TRIM, segments=4)
