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
