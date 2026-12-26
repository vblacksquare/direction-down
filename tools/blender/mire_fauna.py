"""The creatures of the Warm Mire (mods/core/mire_fauna.gd): the sunken log turtle and the sullen spearfisher, built by
build_models.py.

Both lived on the bottom of this bog, told in the same shapes as the other worlds' fauna: big chipped masses, a face with
a mood, a few calm natural colours and one pale light in the eyes. The turtle is one great thing on its back: an old
shell grown with moss and snags, so that asleep it is a tussock with dead wood in it. The fisher is all mouth, belly and
fin, and carries a spear taller than it is. Red is left to what attacks (the game draws it on the ground).

Every part is tagged with the bone that moves it (army.Kit), and army.RIGS keeps each model's joints for
mire_<name>_anim.py, which bakes their animations.
"""

import math

from mathutils import Matrix, Vector, noise

from army import Kit, mottle

SKIN = "mire_skin"
SPOT = "mire_spot"
SHELL = "mire_shell"
RIM = "mire_rim"
MOSS = "mire_moss"
BELLY = "mire_belly"
WOOD = "mire_wood"
PITH = "mire_pith"
HORN = "mire_horn"
BEAK = "mire_beak"
MAW = "mire_maw"
EYE = "mire_eye"
HIDE = "mire_hide"
FIN = "mire_fin"
IRON = "mire_iron"
ROPE = "mire_rope"
RAG = "mire_rag"

# Linear RGB and emission, added to build_models.MATERIALS.
MATERIALS = {
    SKIN: ((0.21, 0.225, 0.085), 0.0),
    SPOT: ((0.095, 0.105, 0.04), 0.0),
    SHELL: ((0.15, 0.082, 0.036), 0.0),
    RIM: ((0.3, 0.19, 0.075), 0.0),
    MOSS: ((0.27, 0.25, 0.03), 0.0),
    BELLY: ((0.47, 0.33, 0.12), 0.0),
    WOOD: ((0.17, 0.082, 0.028), 0.0),
    PITH: ((0.62, 0.42, 0.17), 0.0),
    HORN: ((0.68, 0.52, 0.25), 0.0),
    BEAK: ((0.33, 0.26, 0.1), 0.0),
    MAW: ((0.016, 0.012, 0.01), 0.0),
    EYE: ((1.0, 0.85, 0.47), 1.0),
    HIDE: ((0.18, 0.235, 0.15), 0.0),
    FIN: ((0.3, 0.155, 0.04), 0.0),
    IRON: ((0.16, 0.115, 0.09), 0.0),
    ROPE: ((0.45, 0.31, 0.12), 0.0),
    RAG: ((0.2, 0.14, 0.055), 0.0),
}


def _kit(m, ao_distance=0.22, top=1.4):
    k = Kit(m, ao=0.55, ao_distance=ao_distance)
    # Darker towards the ground, as if the black water had stood on them.
    m.paint = mottle(3.0, 0.62, top)
    return k


def _mossy(seed, up=0.55, patch=-0.02):
    """Moss in patches over what faces the sky (Model.rock's regions)."""

    def regions(local, normal):
        return MOSS if normal.z > up and noise.noise(local * 1.7 + Vector((seed * 2.3, 0.0, seed))) > patch else None

    return regions


def _snag(m, root, tip, r0, r1, twig=None):
    """A dead limb broken off short: thick at the root, torn to two pale splinters, sometimes with a side prong."""
    root, tip = Vector(root), Vector(tip)
    d = (tip - root).normalized()
    across = d.orthogonal().normalized()
    m.limb(root, tip, r0, r1, mat=WOOD, segments=5)
    m.limb(tip - d * 0.02 + across * r1 * 0.3, tip + d * r1 * 2.6 + across * r1 * 0.5, r1 * 0.75, 0.0, mat=PITH,
           segments=4)
    m.limb(tip - d * 0.02 - across * r1 * 0.35, tip + d * r1 * 1.3 - across * r1 * 0.55, r1 * 0.6, 0.0, mat=PITH,
           segments=4)
    if twig:
        m.limb(root.lerp(tip, 0.5), Vector(twig), r1 * 0.75, 0.012, mat=WOOD, segments=4)


# ---------------------------------------------------------------- the sunken log


def turtle(m):
    """An old turtle that stands up: a shell like a drifted log and its tussock, a small sleepy beaked head thrust out
    on a wrinkled neck, and forearms that hang to the ground and end in blunt claws."""
    k = _kit(m, ao_distance=0.26, top=1.6)
    k.joints["core"] = Vector((0.0, -0.05, 0.85))

    # legs: short, bent, planted wide
    for side, s in (("l", -1.0), ("r", 1.0)):
        hip = Vector((s * 0.3, -0.1, 0.86))
        knee = Vector((s * 0.5, 0.2, 0.52))
        ankle = Vector((s * 0.48, -0.06, 0.17))
        k.joints["hip_" + side] = hip
        k.joints["knee_" + side] = knee
        k.part("thigh_" + side)
        k.stub(hip, knee, 0.22, 0.16, SKIN, sides=6)
        k.part("shin_" + side)
        k.stub(knee, ankle, 0.16, 0.145, SKIN, sides=6)
        k.lump((0.19, 0.19, 0.16), knee + Vector((s * 0.02, 0.03, 0.0)), SPOT, sides=6)
        k.joints["ankle_" + side] = ankle
        k.part("foot_" + side)
        k.lump((0.215, 0.27, 0.12), (ankle.x + s * 0.02, ankle.y + 0.1, 0.11), SKIN, sides=8)
        for x, y in ((-0.12, 0.3), (0.02, 0.36), (0.16, 0.28)):
            k.horn([Vector((ankle.x + s * x, ankle.y + y - 0.05, 0.11)), Vector((ankle.x + s * x * 1.15, ankle.y + y + 0.08,
                    0.07)), Vector((ankle.x + s * x * 1.2, ankle.y + y + 0.13, 0.0))], 0.062, mat=HORN, sides=3)

    # the trunk: hips, the plates of the belly, the shell behind
    k.part("torso")
    k.lump((0.4, 0.3, 0.25), (0.0, -0.1, 0.92), SKIN, sides=9)
    k.part("belly")
    k.rock((0.46, 0.33, 0.33), (0.0, 0.07, 1.13), BELLY, seed=4, cuts=4, rough=0.03)
    k.rock((0.55, 0.34, 0.34), (0.0, 0.12, 1.5), BELLY, seed=8, cuts=4, rough=0.03)
    for z, y, w in ((1.32, 0.44, 0.38), (1.06, 0.39, 0.29)):  # the seams between its plates
        k.tube([(-w, y - 0.09, z + 0.03), (0.0, y + 0.004, z - 0.01), (w, y - 0.09, z + 0.03)], 0.018, SPOT, sides=3)

    k.part("torso")
    back = Vector((0.0, -0.36, 1.54))
    m.rock((0.84, 0.54, 0.76), back, rot=(16, 0, 0), mat=SHELL, seed=13, cuts=7, rough=0.05, detail=2,
           regions=_mossy(1, 0.5, -0.05))
    # its old plates, standing out of the dome
    for n, (at, radii, rot, mat) in enumerate((
            ((0.0, -0.82, 1.66), (0.34, 0.16, 0.31), (10, 0, 0), RIM),
            ((0.0, -0.71, 1.14), (0.32, 0.15, 0.24), (-18, 0, 0), SHELL),
            ((-0.49, -0.68, 1.52), (0.27, 0.18, 0.29), (8, 0, 32), SHELL),
            ((0.49, -0.68, 1.52), (0.27, 0.18, 0.29), (8, 0, -32), SHELL),
            ((0.0, -0.46, 2.19), (0.4, 0.38, 0.19), (10, 0, 0), RIM),
            ((-0.53, -0.4, 1.99), (0.3, 0.32, 0.2), (6, -32, 0), SHELL),
            ((0.53, -0.4, 1.99), (0.3, 0.32, 0.2), (6, 32, 0), SHELL))):
        m.rock(radii, at, rot=rot, mat=mat, seed=20 + n, cuts=5, rough=0.04, detail=1, regions=_mossy(n + 2, 0.45, -0.1))
    # the rim of the shell: one thick lip that arches over its shoulders, so it reads as a shell from the front
    arch = [Vector((math.sin(a) * 0.86, -0.17 - abs(math.sin(a)) * 0.1, 1.46 + math.cos(a) * 0.76))
            for a in (math.radians(d) for d in (-142, -108, -72, -36, 0, 36, 72, 108, 142))]
    k.tube(arch, 0.1, RIM, sides=5)
    for i in (1, 4, 7):  # its knuckles
        k.lump((0.115, 0.11, 0.115), arch[i], RIM, sides=5)
    k.lump((0.4, 0.13, 0.11), (0.0, -0.2, 0.86), RIM, sides=6)
    # the dead wood that grew into it: three limbs, none like another
    _snag(m, (-0.3, -0.48, 2.02), (-0.66, -0.62, 2.46), 0.16, 0.085, twig=(-0.84, -0.46, 2.3))
    _snag(m, (0.16, -0.68, 2.0), (0.22, -0.98, 2.36), 0.13, 0.07)
    _snag(m, (0.54, -0.48, 1.88), (0.94, -0.6, 2.06), 0.11, 0.058)
    # weed trailing from the rim
    for x, y, z, down in ((-0.8, -0.24, 1.76, 0.7), (-0.6, -0.16, 1.1, 0.42), (0.82, -0.25, 1.66, 0.58),
                          (0.26, -0.18, 0.92, 0.38)):
        k.tube([(x, y, z), (x * 1.04, y + 0.03, z - down * 0.5), (x * 1.01, y + 0.01, z - down)], 0.055, MOSS, sides=3)

    # the neck, wrinkled, thrust forward and up
    k.joints["neck"] = Vector((0.0, 0.14, 1.7))
    k.part("neck")
    k.stub((0.0, 0.08, 1.66), (0.0, 0.42, 1.84), 0.21, 0.17, SKIN, sides=7)
    k.stub((0.0, 0.34, 1.8), (0.0, 0.64, 1.94), 0.17, 0.15, SKIN, sides=7)
    k.stub((0.0, 0.16, 1.58), (0.0, 0.66, 1.86), 0.12, 0.095, BELLY, sides=6)  # the pale throat
    for y, z, r in ((0.3, 1.77, 0.205), (0.46, 1.86, 0.18)):
        ring = [(math.cos(a) * r, y - math.sin(a) * r * 0.42, z + math.sin(a) * r * 0.86)
                for a in (math.radians(d) for d in (165, 215, 270, 325, 375))]
        k.tube(ring, 0.036, SPOT, sides=4)

    # the head: small, beaked, heavy lidded
    k.joints["head"] = Vector((0.0, 0.66, 1.95))
    k.part("head")
    head = Vector((0.0, 0.82, 2.01))
    k.rock((0.31, 0.3, 0.23), head, SKIN, seed=41, cuts=3, rough=0.03)
    k.lump((0.21, 0.21, 0.12), head + Vector((0.0, 0.2, -0.08)), SKIN, sides=8)  # the muzzle
    k.horn([head + Vector((0.0, 0.27, 0.0)), head + Vector((0.0, 0.47, -0.08)), head + Vector((0.0, 0.46, -0.24))],
           0.135, mat=BEAK, sides=6)  # the hooked upper beak
    k.lump((0.17, 0.19, 0.075), head + Vector((0.0, 0.17, -0.22)), BEAK, sides=7)  # the lower jaw, thrust out
    for s in (-1.0, 1.0):  # the corners of its mouth, turned down
        k.tube([head + Vector((s * 0.06, 0.39, -0.16)), head + Vector((s * 0.17, 0.29, -0.16)),
                head + Vector((s * 0.25, 0.14, -0.23))], 0.024, MAW, sides=3)
        eye = head + Vector((s * 0.175, 0.24, 0.065))
        k.lump((0.135, 0.085, 0.12), eye + Vector((0.0, -0.04, 0.0)), SPOT, sides=7)  # the hollow it sits in
        k.stud(eye + Vector((s * 0.004, 0.032, 0.0)), 0.097, 0.09, 0.03, EYE, sides=8)
        k.stud(eye + Vector((-s * 0.01, 0.066, -0.03)), 0.022, 0.03, 0.012, MAW, sides=5)
        k.lump((0.16, 0.1, 0.07), eye + Vector((s * 0.006, 0.026, 0.078)), SKIN, rot=(0, -s * 7, 0), sides=6)  # the lid
    for x, y, lean in ((-0.05, -0.08, -0.1), (0.08, -0.14, 0.14)):  # a tuft of weed it has not shaken off
        k.tube([head + Vector((x, y, 0.19)), head + Vector((x + lean * 0.5, y - 0.09, 0.29)),
                head + Vector((x + lean, y - 0.22, 0.25))], 0.032, MOSS, sides=3)

    # the arms: great forearms that swell to the wrist, blunt claws resting on the ground
    for side, s in (("l", -1.0), ("r", 1.0)):
        shoulder = Vector((s * 0.66, -0.04, 1.7))
        elbow = Vector((s * 1.04, 0.08, 1.12))
        wrist = Vector((s * 1.06, 0.4, 0.5))
        hand = Vector((s * 1.05, 0.54, 0.3))
        k.joints["shoulder_" + side] = shoulder
        k.joints["elbow_" + side] = elbow
        k.part("arm_" + side)
        k.lump((0.25, 0.25, 0.23), shoulder, SKIN, sides=7)
        k.stub(shoulder, elbow, 0.19, 0.145, SKIN, sides=6)
        k.part("fore_" + side)
        k.lump((0.17, 0.17, 0.16), elbow, SPOT, sides=5)
        k.stub(elbow, wrist, 0.155, 0.255, SKIN, sides=8, bulge=1.2)
        for at, size in (((0.25, 0.27, 0.86), 0.085), ((0.28, 0.36, 0.64), 0.068), ((0.19, 0.14, 1.02), 0.052)):
            k.lump((size * 0.5, size, size * 1.2), (s * (1.04 + at[0] * 0.84), at[1], at[2]), SPOT, sides=5)
        k.joints["wrist_" + side] = wrist
        k.part("hand_" + side)
        k.rock((0.28, 0.29, 0.22), hand, SKIN, seed=50 + int(s), cuts=3, rough=0.04)
        for x, lift in ((-0.17, 0.0), (0.02, 0.02), (0.2, 0.0)):
            root = hand + Vector((s * x, 0.2, -0.07 + lift))
            k.horn([root, root + Vector((s * x * 0.25, 0.2, -0.04)), root + Vector((s * x * 0.3, 0.27, -0.23))], 0.088,
                   mat=HORN, sides=4)
        k.horn([hand + Vector((-s * 0.2, 0.04, 0.0)), hand + Vector((-s * 0.33, 0.17, -0.07)),
                hand + Vector((-s * 0.34, 0.23, -0.24))], 0.07, mat=HORN, sides=4)  # the thumb claw
    k.close()


# ---------------------------------------------------------------- the sullen spearfisher


def _ring(centre, rx, ry, z=0.0, n=9, axis="z"):
    """The points of a closed hoop for Kit.tube, lying flat (axis "z") or facing sideways ("x")."""
    c = Vector(centre)
    out = []
    for i in range(n + 1):
        a = math.tau * i / n
        u, v = math.cos(a), math.sin(a)
        out.append(c + (Vector((u * rx, v * ry, z * v)) if axis == "z" else Vector((z * v, u * rx, v * ry))))
    return out


def _fin(m, root, tip, half, thick=0.022, rays=(), bulge=(0.0, 0.0, 0.0)):
    """A sheet of skin from a broad root to a pointed tip, `half` the root's half width, with pale rays along it."""
    root, tip, half, bulge = Vector(root), Vector(tip), Vector(half), Vector(bulge)

    def point(u, v):
        return root.lerp(tip, v) + half * u * (1.0 - v * 0.9) + bulge * math.sin(math.pi * v)

    m.m.surface(point, 1, 3, thick, mat=FIN)
    for u in rays:
        m.horn([point(u, 0.0), point(u * 0.45, 1.06)], 0.026, mat=HORN, sides=3)


def fisher(m):
    """An upright mudfish: a broad head with a sour, down-turned mouth and whiskers, two small lit eyes under a scowl,
    a sail of a fin over its skull, a pale round belly, fins on its back and calves, and a rusty three-tined spear
    taller than it is."""
    k = _kit(m, ao_distance=0.22, top=1.5)
    k.joints["core"] = Vector((0.0, -0.02, 0.8))

    for side, s in (("l", -1.0), ("r", 1.0)):
        hip = Vector((s * 0.22, -0.02, 0.76))
        knee = Vector((s * 0.32, 0.14, 0.46))
        ankle = Vector((s * 0.31, -0.04, 0.16))
        k.joints["hip_" + side] = hip
        k.joints["knee_" + side] = knee
        k.joints["ankle_" + side] = ankle
        k.part("thigh_" + side)
        k.stub(hip, knee, 0.17, 0.115, HIDE, sides=6)
        k.part("shin_" + side)
        k.stub(knee, ankle, 0.115, 0.095, HIDE, sides=6)
        _fin(k, knee.lerp(ankle, 0.45) + Vector((0.0, -0.07, 0.02)), (s * 0.35, -0.46, 0.42), (0.0, 0.03, 0.16),
             rays=(0.5,))
        k.part("foot_" + side)
        k.lump((0.13, 0.16, 0.085), (ankle.x, ankle.y + 0.05, 0.09), HIDE, sides=7)

        def web(u, v, ankle=ankle, s=s):  # a broad webbed foot, three toes to it
            a = math.radians(u * 44.0 + s * 8.0)
            far = v * (0.33 + 0.06 * math.cos(u * math.pi * 2.0))
            return Vector((ankle.x + math.sin(a) * far, ankle.y + 0.1 + math.cos(a) * far, 0.075 - 0.055 * v))

        m.surface(web, 4, 1, 0.045, mat=HIDE)
        for u in (-1.0, 0.0, 1.0):
            k.horn([web(u, 0.78) + Vector((0, 0, 0.022)), web(u, 1.2)], 0.034, mat=HORN, sides=3)

    # the trunk: a round pale belly in front, a dark humped back behind
    k.part("torso")
    k.lump((0.29, 0.24, 0.18), (0.0, -0.03, 0.77), HIDE, sides=8)
    k.rock((0.43, 0.3, 0.45), (0.0, -0.12, 1.15), HIDE, seed=3, cuts=4, rough=0.03, detail=1)
    k.lump((0.46, 0.3, 0.25), (0.0, -0.02, 1.38), HIDE, sides=9)
    k.part("belly")
    k.ball((0.37, 0.33, 0.37), (0.0, 0.1, 1.08), BELLY, sides=10, bands=5)
    k.stud((0.0, 0.445, 0.99), 0.026, 0.034, 0.016, MAW, sides=6)
    for z, y, w in ((1.3, 0.35, 0.24), (0.9, 0.34, 0.22)):  # the creases of its paunch
        k.tube([(-w, y - 0.04, z + 0.02), (0.0, y + 0.055, z - 0.012), (w, y - 0.04, z + 0.02)], 0.014, RAG, sides=3)
    k.part("torso")
    for x, y, z, r in ((-0.27, -0.37, 1.3, 0.075), (0.22, -0.4, 1.12, 0.09)):
        k.lump((r, r * 0.55, r), (x, y, z), SPOT, sides=5)
    _fin(k, (0.0, -0.36, 1.22), (0.0, -0.82, 1.56), (0.0, 0.02, 0.24), thick=0.03, rays=(0.6, -0.1),
         bulge=(0.0, -0.02, -0.06))

    # the belt: a rope with cork floats, a coil of line for the spear, and what is left of a sack apron
    k.tube(_ring((0.0, -0.02, 0.82), 0.34, 0.3, z=0.03, n=8), 0.036, ROPE, sides=3)
    for at in ((0.19, 0.27, 0.75), (0.3, 0.14, 0.72)):
        k.lump((0.062, 0.062, 0.085), at, PITH, sides=6)
    for dx, r in ((0.0, 0.15), (-0.035, 0.095)):
        k.tube(_ring((-0.4 + dx, 0.03, 0.73), r, r, n=6, axis="x"), 0.034, ROPE, sides=3)
    k.part("rag")
    k.joints["rag"] = Vector((0.0, 0.3, 0.8))

    def apron(u, v):
        torn = 1.0 - 0.22 * abs(math.sin(u * 4.7 + 0.6))
        return Vector((u * (0.17 - 0.03 * v), 0.285 + 0.05 * math.sin(v * 2.4) - 0.03 * u * u,
                       0.8 - v * 0.43 * (torn if v > 0.6 else 1.0)))

    m.surface(apron, 4, 3, 0.022, mat=RAG)

    # the tail, down behind it to a forked fin
    k.joints["tail_a"] = Vector((0.0, -0.24, 0.74))
    k.joints["tail_b"] = Vector((0.0, -0.55, 0.45))
    k.part("tail_a")
    k.stub(k.joints["tail_a"], k.joints["tail_b"], 0.16, 0.105, HIDE, sides=7)
    k.part("tail_b")
    k.stub(k.joints["tail_b"], (0.0, -0.88, 0.32), 0.105, 0.055, HIDE, sides=6)

    def tail(u, v):
        return Vector((0.0, -0.8 - v * (0.14 + 0.26 * abs(u)), 0.33 + u * (0.07 + 0.34 * v) + 0.06 * v))

    m.surface(tail, 4, 3, 0.03, mat=FIN)
    for u in (-0.8, 0.8):
        k.horn([tail(u * 0.3, 0.0), tail(u, 0.6), tail(u * 1.2, 1.05)], 0.028, mat=HORN, sides=3)

    # the head: broad and blunt, sunk between the shoulders, thrust a little forward
    k.joints["head"] = Vector((0.0, -0.02, 1.52))
    k.part("head")
    k.rock((0.38, 0.35, 0.27), (0.0, 0.08, 1.73), HIDE, seed=12, cuts=3, rough=0.03)
    k.lump((0.3, 0.23, 0.13), (0.0, 0.27, 1.7), HIDE, sides=9)  # the blunt snout
    for s in (-1.0, 1.0):
        eye = Vector((s * 0.205, 0.415, 1.775))
        k.lump((0.11, 0.07, 0.1), eye + Vector((0.0, -0.045, 0.0)), SPOT, sides=7)
        k.stud(eye, 0.074, 0.07, 0.024, EYE, sides=8)
        k.stud(eye + Vector((-s * 0.012, 0.026, -0.012)), 0.019, 0.026, 0.01, MAW, sides=5)
        k.lump((0.15, 0.085, 0.052), eye + Vector((-s * 0.012, 0.016, 0.07)), HIDE, rot=(0, -s * 22, 0), sides=6)
        k.stud((s * 0.055, 0.49, 1.75), 0.016, 0.022, 0.012, MAW, sides=5)  # nostrils
        for i, (y, z) in enumerate(((-0.02, 1.66), (-0.12, 1.63))):  # gill slits
            x = s * (0.37 - 0.012 * i)
            k.tube([(x - s * 0.03, y + 0.03, z + 0.08), (x, y, z), (x - s * 0.04, y + 0.03, z - 0.09)], 0.012, MAW,
                   sides=3)
        _fin(k, (s * 0.32, -0.06, 1.77), (s * 0.78, -0.3, 1.96), (0.0, 0.05, 0.14), rays=(0.55,),
             bulge=(0.0, -0.03, 0.04))
        k.tube([(s * 0.29, 0.4, 1.59), (s * 0.52, 0.42, 1.53), (s * 0.66, 0.38, 1.34)], 0.036, ROPE,
               sides=4)  # the whiskers
    # the mouth: a dark seam that hangs down at both ends
    seam = [(-0.3, 0.3, 1.52), (-0.2, 0.43, 1.59), (-0.08, 0.5, 1.63), (0.08, 0.5, 1.63), (0.2, 0.43, 1.59),
            (0.3, 0.3, 1.52)]
    k.tube(seam, 0.022, MAW, sides=4)
    k.joints["jaw"] = Vector((0.0, 0.08, 1.58))
    k.part("jaw")
    k.lump((0.29, 0.25, 0.095), (0.0, 0.24, 1.525), BELLY, sides=9)  # the pale under-lip, thrust out
    for x, h in ((-0.2, 0.075), (-0.1, 0.05), (0.11, 0.065), (0.21, 0.05)):
        y = 0.47 - abs(x) * 0.42
        k.horn([(x, y, 1.575), (x * 1.02, y + 0.022, 1.575 + h)], 0.026, mat=HORN, sides=3)

    # the sail over its skull
    k.part("crest")
    k.joints["crest"] = Vector((0.0, 0.05, 1.93))
    # (how far along the skull, how tall, how far it leans aside)
    spines = ((0.0, 0.14, 0.0), (0.27, 0.46, -0.13), (0.53, 0.42, 0.15), (0.78, 0.3, -0.14), (1.0, 0.14, 0.0))

    def crest_base(v):
        return Vector((0.0, 0.34 - v * 0.62, 1.9 + 0.09 * math.sin(math.pi * min(v * 1.15, 1.0)) - 0.14 * v))

    def crest_top(v):
        for (a, ha, xa), (b, hb, xb) in zip(spines, spines[1:]):
            if a <= v <= b:
                t = (v - a) / (b - a)
                h = ha + (hb - ha) * t - 0.07 * math.sin(math.pi * t)
                return crest_base(v) + Vector((xa + (xb - xa) * t, -h * 0.55, h))
        return crest_base(v)

    m.surface(lambda u, v: crest_base(v).lerp(crest_top(v), (u + 1.0) / 2.0), 1, 8, 0.03, mat=FIN)
    for v, _, _ in spines[1:4]:
        root = crest_base(v)
        k.horn([root, root.lerp(crest_top(v), 1.14)], 0.034, mat=HORN, sides=3)

    # the arms: long, the left one hanging with its webbed hand, the right one holding the spear upright
    hands = {"l": ((-0.73, -0.02, 1.08), (-0.76, 0.14, 0.76), (-0.77, 0.2, 0.62)),
             "r": ((0.77, -0.02, 1.1), (0.78, 0.22, 0.97), (0.8, 0.32, 0.95))}
    for side, s in (("l", -1.0), ("r", 1.0)):
        shoulder = Vector((s * 0.47, -0.02, 1.43))
        elbow, wrist, hand = (Vector(v) for v in hands[side])
        k.joints["shoulder_" + side] = shoulder
        k.joints["elbow_" + side] = elbow
        k.joints["wrist_" + side] = wrist
        k.part("arm_" + side)
        k.lump((0.18, 0.19, 0.17), shoulder, HIDE, sides=7)
        k.stub(shoulder, elbow, 0.13, 0.095, HIDE, sides=6)
        k.part("fore_" + side)
        k.stub(elbow, wrist, 0.095, 0.135, HIDE, sides=7, bulge=1.2)
        _fin(k, elbow.lerp(wrist, 0.3), elbow + Vector((s * 0.2, -0.3, 0.06)), (wrist - elbow) * 0.32, rays=(0.3,))
        k.part("hand_" + side)
        if side == "r":
            k.lump((0.13, 0.14, 0.13), hand, HIDE, sides=7)
            for z in (-0.07, 0.01, 0.09):  # the fingers round the shaft
                k.tube([hand + Vector((-0.1, 0.02, z)), hand + Vector((-0.01, 0.13, z)), hand + Vector((0.11, 0.05, z))],
                       0.033, HIDE, sides=4)
        else:
            k.lump((0.11, 0.12, 0.13), hand, HIDE, sides=7)
            for x, y in ((-0.11, 0.0), (0.0, 0.09), (0.1, 0.02)):
                base = hand + Vector((x * 0.4, y * 0.4, -0.07))
                k.horn([base, hand + Vector((x, y, -0.19)), hand + Vector((x * 1.15, y + 0.05, -0.28))], 0.044,
                       mat=HIDE, sides=4)

            def palm(u, v, hand=hand):
                return hand + Vector((u * 0.105 * (0.5 + v), 0.07 - 0.07 * u * u, -0.07 - v * 0.14 + 0.05 * u * u * v))

            m.surface(palm, 4, 1, 0.02, mat=FIN)

    # the spear: a crooked pole of bog wood, rope bindings, and a rusty head of three barbed tines
    k.part("spear")
    k.joints["grip"] = Vector((0.8, 0.33, 0.95))
    k.joints["spear_head"] = Vector((0.79, 0.33, 2.3))
    pole = [(0.83, 0.35, 0.05), (0.8, 0.33, 0.95), (0.76, 0.32, 1.65), (0.79, 0.33, 2.28)]
    for a, b in zip(pole, pole[1:]):
        m.limb(a, b, 0.043, 0.043, mat=WOOD, segments=5)
    m.limb((0.83, 0.35, 0.09), (0.833, 0.352, -0.01), 0.055, 0.02, mat=IRON, segments=5)
    for z, x, y in ((2.14, 0.782, 0.328), (2.22, 0.788, 0.33), (1.22, 0.785, 0.325)):
        m.limb((x, y, z - 0.03), (x, y, z + 0.03), 0.062, 0.062, mat=ROPE, segments=5)
    c = Vector((0.79, 0.33, 2.3))
    k.lump((0.075, 0.07, 0.085), c, IRON, sides=6)
    k.tube([c + Vector((x, 0.0, z)) for x, z in ((-0.23, 0.24), (-0.18, 0.07), (0.0, 0.0), (0.18, 0.07),
                                                  (0.23, 0.24))], 0.045, IRON, sides=4)
    for x, low, high in ((0.0, 0.0, 0.66), (-0.23, 0.22, 0.52), (0.23, 0.22, 0.52)):
        tip = c + Vector((x, 0.0, high))
        m.limb(c + Vector((x, 0.0, low)), tip - Vector((0, 0, 0.14)), 0.038, 0.032, mat=IRON, segments=5)
        m.limb(tip - Vector((0, 0, 0.16)), tip, 0.062, 0.0, mat=IRON, segments=3)
        for s in ((-1.0, 1.0) if x == 0.0 else (math.copysign(1.0, x),)):  # barbs
            m.limb(tip + Vector((s * 0.02, 0.0, -0.14)), tip + Vector((s * 0.11, 0.0, -0.25)), 0.026, 0.0, mat=IRON,
                   segments=3)
    k.close()
