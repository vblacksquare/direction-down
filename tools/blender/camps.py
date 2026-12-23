"""What stands in the middle of a camp (mods/core/camps.gd): the fauna's clutch and the army's beacon, built by
build_models.py. Both stand still, so they have no bones and no animations."""

import math

from mathutils import Vector

from army import BONE, CLAY, DARK, GLOW, SKIN, Kit

EGG = "nest_egg"

# Linear RGB and emission, added to build_models.MATERIALS.
MATERIALS = {EGG: ((0.82, 0.5, 0.24), 0.08)}


def _around(r, angle, z):
    return Vector((r * math.cos(angle), r * math.sin(angle), z))


def nest_heart(m):
    """A clutch of the first planet's fauna: a great egg that breathes, cracked with its own light, among small ones, on
    mossy stones, held in the curl of five legs like the Scrabbler's own."""
    k = Kit(m, ao=0.55, ao_distance=0.34)
    m.sharp_angle = 45.0
    m.lathe([(1.3, 0.0), (1.08, 0.24), (0.7, 0.42), (0.3, 0.48)], segments=9, mat="stone")
    for i in range(7):  # stones round the foot
        a = math.tau * i / 7 + 0.3
        m.rock((0.38, 0.32, 0.25), _around(1.04, a, 0.15), mat="stone", seed=i + 3, moss=0.55, detail=1)
    k.ball((0.6, 0.6, 0.74), (0.0, 0.0, 1.14), EGG, sides=12, bands=6)
    for n in range(3):  # cracks, the light of what sleeps inside
        a = math.tau * n / 3 + math.pi / 2
        points = [_around(0.61 * r, a + turn, z) for r, turn, z in
                  ((0.8, -0.05, 0.68), (1.02, 0.2, 0.98), (1.04, -0.12, 1.24), (0.9, 0.12, 1.5), (0.55, -0.02, 1.76))]
        for (p, q), thick in zip(zip(points, points[1:]), (0.05, 0.085, 0.075, 0.045)):
            m.limb(p, q, thick, thick * 0.8, mat="golem_eye", segments=4)
    for x, y, z, r in ((0.68, 0.34, 0.66, 0.3), (-0.62, 0.46, 0.62, 0.28), (-0.22, -0.74, 0.64, 0.31),
                       (0.6, -0.5, 0.55, 0.23), (-0.82, -0.2, 0.5, 0.2), (0.18, 0.78, 0.5, 0.21)):
        k.ball((r, r, r * 1.3), (x, y, z), EGG, sides=8, bands=4)
        k.lump((r * 0.34, r * 0.34, r * 0.26), (x * 1.04, y * 1.04, z + r * 1.26), "golem_eye", sides=6)
    for i in range(5):  # legs curled over it, knees banded like a Scrabbler's
        a = math.tau * i / 5 + 0.75
        foot, knee, ankle, tip = (_around(1.22, a, 0.12), _around(1.3, a, 1.4), _around(0.9, a, 2.04),
                                  _around(0.42, a, 2.02))
        m.rock_between(foot, knee, 0.17, mat="chitin", seed=60 + i)
        m.rock_between(knee, ankle, 0.13, mat="chitin", seed=70 + i)
        m.limb(ankle, tip, 0.09, 0.0, mat="chitin", segments=6)
        for at, size in ((knee, 0.17), (ankle, 0.12)):
            m.rock((size,) * 3, at, mat="mark", seed=80 + i, cuts=2, detail=1)
    k.close()


def army_beacon(m):
    """The army's watch: its own face cut in clay and stacked into a totem, an eye above that never shuts, and a fire in
    a horned bowl on top, seen from far off."""
    k = Kit(m, ao=0.5, ao_distance=0.3)
    m.sharp_angle = 45.0
    for i in range(6):  # stones heaped round its foot
        a = math.tau * i / 6 + 0.5
        m.rock((0.42, 0.36, 0.26), _around(0.74, a, 0.18), mat=CLAY, seed=90 + i, detail=1)
    m.rock((0.74, 0.74, 0.34), (0.0, 0.0, 0.44), mat=DARK, seed=97, cuts=4)
    # the face, front and back
    m.rock((0.66, 0.6, 0.66), (0.0, 0.0, 1.32), mat=SKIN, seed=100, cuts=3, rough=0.03)
    for face in (-1.0, 1.0):
        for s in (-1.0, 1.0):
            k.stud((s * 0.24, face * 0.6, 1.42), 0.13, 0.11, 0.06 * face, GLOW)
            k.lump((0.25, 0.14, 0.1), (s * 0.24, face * 0.58, 1.62), CLAY, rot=(0, -s * face * 0 - s * 20, 0), sides=7)
            k.horn([(s * 0.2, face * 0.56, 1.02), (s * 0.28, face * 0.68, 1.1), (s * 0.28, face * 0.68, 1.28)], 0.085)
        k.lump((0.13, 0.13, 0.16), (0.0, face * 0.62, 1.22), SKIN, sides=7)  # nose
        k.lump((0.33, 0.1, 0.09), (0.0, face * 0.55, 0.96), DARK, sides=8)  # mouth
    m.rock((0.6, 0.56, 0.2), (0.0, 0.0, 2.0), mat=CLAY, seed=101, cuts=4)  # its cap
    # the eye above
    k.stub((0.0, 0.0, 2.08), (0.0, 0.0, 3.6), 0.3, 0.25, CLAY, sides=8, bulge=0.9)
    m.rock((0.48, 0.42, 0.5), (0.0, 0.0, 2.92), mat=DARK, seed=102, cuts=3, rough=0.03)
    for face in (-1.0, 1.0):
        k.eye_sign((0.0, face * 0.44, 2.92), 0.42, face)
    # banners on a bar of horn
    k.stub((-0.98, 0.0, 3.5), (0.98, 0.0, 3.5), 0.085, 0.085, BONE, bulge=1.0)
    for s in (-1.0, 1.0):

        def cloth(u, v, s=s):  # the bottom cut in two tails, stirring a little
            low = 2.3 + 0.28 * max(0.0, 1.0 - abs(u) * 2.2)
            return Vector((s * 0.72 + u * 0.24, 0.06 * math.sin(math.pi * v + s), low + (3.46 - low) * v))

        m.surface(cloth, 4, 2, 0.05, mat=DARK)
        k.stud((s * 0.72, 0.09, 3.06), 0.1, 0.1, 0.03, GLOW, sides=6)
        k.stud((s * 0.72, -0.09, 3.06), 0.1, 0.1, -0.03, GLOW, sides=6)
    # the bowl and its fire
    rings = []
    for r, z in ((0.24, 3.55), (0.54, 3.9), (0.62, 4.14), (0.5, 4.2), (0.34, 4.04)):
        rings.append([m.bm.verts.new((math.cos(math.tau * i / 9) * r, math.sin(math.tau * i / 9) * r, z))
                      for i in range(9)])
    m._skin_rings(rings, CLAY)
    k.ball((0.36, 0.36, 0.33), (0.0, 0.0, 4.32), GLOW, sides=8, bands=4)
    for x, y, h, bend in ((0.0, 0.0, 0.66, 0.14), (0.2, 0.1, 0.42, 0.1), (-0.2, -0.08, 0.36, -0.1)):
        root = Vector((x, y, 4.46))
        middle = root + Vector((bend, 0.0, h * 0.55))
        m.limb(root, middle, 0.19, 0.12, mat=GLOW, segments=6)
        m.limb(middle, root + Vector((-bend * 0.3, 0.0, h)), 0.12, 0.0, mat=GLOW, segments=6)
    for i in range(4):  # horns closing over it
        a = math.tau * i / 4 + math.pi / 4
        k.horn([_around(0.58, a, 4.1), _around(0.78, a, 4.45), _around(0.72, a, 4.82), _around(0.46, a, 5.12)], 0.13)
    k.close()
