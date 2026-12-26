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
GUT = "mire_gut"  # the fisher's pale front: cool enough to stay pale in the mire's warm light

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
    GUT: ((0.43, 0.47, 0.27), 0.0),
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


def _blade(m, front, back, tip, thick, hollow=0.06, bones=4):
    """A fin as one big wedge: a broad root from `front` to `back`, a point at `tip`, thick where it grows out and thin
    at the end, its trailing edge hollowed."""
    front, back, tip = Vector(front), Vector(back), Vector(tip)
    across = (back - front).cross(tip - front).normalized()
    rings = []
    for k in range(bones + 1):
        v = k / bones * 0.97
        a = front.lerp(tip, v) - (back - front) * 0.1 * math.sin(math.pi * v)  # a leading edge that bows out
        b = back.lerp(tip, v) - (back - front) * hollow * math.sin(math.pi * v) * 3.0
        t = thick * (1.0 - v) + 0.006
        rings.append([m.m.bm.verts.new(q) for q in (a, a.lerp(b, 0.35) + across * t, b, a.lerp(b, 0.35) - across * t)])
    m.m._skin_rings(rings, FIN)
    m.m.limb(front, tip, 0.04, 0.004, mat=HORN, segments=4)  # the one stiff ray along its front


# The fisher's two bodies, ring by ring: (height, half width, how far forward, how far back). Its head is no ball on a
# neck but a blunt wedge that rises straight out of the shoulders.
TRUNK = ((0.46, 0.2, 0.15, -0.18), (0.62, 0.32, 0.26, -0.27), (0.84, 0.38, 0.37, -0.33), (1.08, 0.42, 0.36, -0.39),
         (1.29, 0.55, 0.3, -0.43), (1.44, 0.52, 0.26, -0.39), (1.54, 0.34, 0.2, -0.28))
SKULL = ((1.28, 0.34, 0.3, -0.29), (1.44, 0.44, 0.44, -0.31), (1.6, 0.43, 0.54, -0.29), (1.76, 0.37, 0.55, -0.23),
         (1.92, 0.28, 0.46, -0.15), (2.05, 0.18, 0.34, -0.07), (2.13, 0.07, 0.22, 0.02))


def _body(m, rings, pale_to, sides=10):
    """A closed body through `rings`, dark hide all over but for its front up to the height `pale_to`."""
    bm = m.m.bm
    grid = [[bm.verts.new((a * math.cos(math.tau * i / sides),
                           (f if math.sin(math.tau * i / sides) > 0 else -b) * math.sin(math.tau * i / sides), z))
             for i in range(sides)] for z, a, f, b in rings]
    before = len(bm.faces)
    m.m._skin_rings(grid, HIDE)
    bm.faces.ensure_lookup_table()
    pale = m.m._index(GUT, HIDE)
    for n in range(before + 2, len(bm.faces)):
        k, i = divmod(n - before - 2, sides)
        if i in (1, 2, 3) and rings[k + 1][0] <= pale_to:
            bm.faces[n].material_index = pale


def _skin(z, deg, out=0.0, rings=SKULL):
    """The place on a body at a height and a bearing (90 is dead ahead), `out` metres off it."""
    low, high = next(((a, b) for a, b in zip(rings, rings[1:]) if z <= b[0]), (rings[-2], rings[-1]))
    t = min(max((z - low[0]) / (high[0] - low[0]), 0.0), 1.0)
    a, f, b = (low[i] + (high[i] - low[i]) * t for i in (1, 2, 3))
    c, sn = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    ry = f if sn > 0 else -b
    point = Vector((a * c, ry * sn, z))
    return point + Vector((c / a, sn / ry, 0.0)).normalized() * out


def fisher(m):
    """An upright fish of the bog's bottom: a blunt wedge of a head with no neck, a wide sour mouth turned down low on
    it, small pale eyes far to the sides, one tall sail leaning back over its skull, heavy shoulders and thick arms, a
    pale front, a fin on its back and one on each calf, and a rusty three-tined spear taller than it is."""
    k = _kit(m, ao_distance=0.22, top=1.5)
    k.joints["core"] = Vector((0.0, -0.02, 0.68))

    for side, s in (("l", -1.0), ("r", 1.0)):
        hip = Vector((s * 0.23, -0.02, 0.62))
        knee = Vector((s * 0.35, 0.14, 0.38))
        ankle = Vector((s * 0.34, -0.03, 0.14))
        k.joints["hip_" + side] = hip
        k.joints["knee_" + side] = knee
        k.joints["ankle_" + side] = ankle
        k.part("thigh_" + side)
        k.stub(hip, knee, 0.2, 0.14, HIDE, sides=6)
        k.part("shin_" + side)
        k.stub(knee, ankle, 0.14, 0.11, HIDE, sides=6)
        _blade(k, knee + Vector((s * 0.03, -0.07, 0.02)), ankle + Vector((s * 0.02, -0.06, 0.06)),
               (s * 0.52, -0.46, 0.46), 0.045)
        k.part("foot_" + side)
        k.lump((0.14, 0.17, 0.085), (ankle.x, ankle.y + 0.05, 0.09), HIDE, sides=7)

        def web(u, v, ankle=ankle, s=s):  # a broad webbed foot, three toes to it
            a = math.radians(u * 44.0 + s * 8.0)
            far = v * (0.34 + 0.06 * math.cos(u * math.pi * 2.0))
            return Vector((ankle.x + math.sin(a) * far, ankle.y + 0.1 + math.cos(a) * far, 0.075 - 0.055 * v))

        m.surface(web, 4, 1, 0.05, mat=HIDE)
        for u in (-1.0, 0.0, 1.0):
            k.horn([web(u, 0.78) + Vector((0, 0, 0.022)), web(u, 1.2)], 0.038, mat=HORN, sides=3)

    # the trunk: broad at the shoulders, pale in front, one fin on its back
    k.part("torso")
    _body(k, TRUNK, 1.54)
    _blade(k, (0.0, -0.36, 1.42), (0.0, -0.36, 0.98), (0.0, -0.92, 1.52), 0.075)
    k.part("belly")
    k.ball((0.29, 0.2, 0.25), (0.0, 0.2, 0.87), GUT, sides=10, bands=5)
    k.part("torso")

    # the belt: a rope, a coil of line for the spear, and what is left of a sack apron
    k.tube(_ring((0.0, -0.03, 0.66), 0.37, 0.33, z=0.03, n=8), 0.045, ROPE, sides=4)
    k.tube(_ring((-0.42, 0.04, 0.6), 0.15, 0.15, n=6, axis="x"), 0.05, ROPE, sides=4)
    k.part("rag")
    k.joints["rag"] = Vector((0.0, 0.31, 0.64))

    def apron(u, v):
        torn = 1.0 - 0.22 * abs(math.sin(u * 4.7 + 0.6))
        return Vector((u * (0.19 - 0.03 * v), 0.33 + 0.05 * math.sin(v * 2.4) - 0.04 * u * u,
                       0.65 - v * 0.36 * (torn if v > 0.6 else 1.0)))

    m.surface(apron, 4, 3, 0.025, mat=SHELL)

    # the tail, down behind it to a forked fin
    k.joints["tail_a"] = Vector((0.0, -0.22, 0.62))
    k.joints["tail_b"] = Vector((0.0, -0.55, 0.36))
    k.part("tail_a")
    k.stub(k.joints["tail_a"], k.joints["tail_b"], 0.18, 0.115, HIDE, sides=7)
    k.part("tail_b")
    k.stub(k.joints["tail_b"], (0.0, -0.88, 0.25), 0.115, 0.06, HIDE, sides=6)

    def tail(u, v):
        return Vector((0.0, -0.8 - v * (0.14 + 0.26 * abs(u)), 0.27 + u * (0.07 + 0.34 * v) + 0.08 * v))

    m.surface(tail, 4, 3, 0.045, mat=FIN)
    for u in (-0.8, 0.8):
        k.horn([tail(u * 0.3, 0.0), tail(u, 0.6), tail(u * 1.2, 1.05)], 0.032, mat=HORN, sides=3)

    # the head: the wedge, its throat as pale as its belly
    k.joints["head"] = Vector((0.0, -0.02, 1.38))
    k.part("head")
    _body(k, SKULL, 1.62)

    def lips(u, drop=0.0):  # u: -1..1 across; high in the middle, the corners far down
        return 1.73 - 0.34 * u * u - drop, 90.0 + u * 70.0

    # the dark inside of the mouth, which the lower jaw uncovers as it drops
    m.surface(lambda u, v: _skin(*lips(u, v * 0.14), out=0.012), 8, 1, 0.01, mat=MAW)
    m.surface(lambda u, v: _skin(*lips(u, -v * 0.045), out=0.04), 8, 1, 0.03, mat=SPOT)  # the upper lip
    for u, h in ((-0.6, 0.11), (-0.36, 0.07), (-0.12, 0.1), (0.14, 0.075), (0.38, 0.11), (0.62, 0.07)):
        z, deg = lips(u)
        k.horn([_skin(z + 0.01, deg, 0.05), _skin(z - h, deg, 0.07)], 0.034, mat=HORN, sides=3)
    for s, bearing in ((-1.0, 150.0), (1.0, 30.0)):
        eye = _skin(1.89, bearing, 0.01)
        way = _skin(1.89, bearing, 1.0) - _skin(1.89, bearing)
        k.lump((0.1, 0.1, 0.095), eye - way * 0.035, SPOT, sides=8)
        k.ball((0.066, 0.066, 0.062), eye + way * 0.03, EYE, sides=9, bands=5)
        k.lump((0.028, 0.028, 0.034), eye + way * 0.095 + Vector((0.0, 0.012, 0.0)), MAW, sides=6)
        for i in range(2):  # gill slits
            deg = bearing - s * (6.0 + 13.0 * i)
            k.tube([_skin(1.66, deg, 0.008), _skin(1.56, deg - s * 4.0, 0.014), _skin(1.46, deg, 0.008)], 0.017, MAW,
                   sides=3)
    k.joints["jaw"] = Vector((0.0, 0.16, 1.54))
    k.part("jaw")
    # the under-jaw, a dark lip on pale skin, thrust out a little, its own teeth standing up
    def jaw(u, drop, out):
        z, deg = lips(u, drop)
        return _skin(z, deg, out - 0.025 * u * u)

    m.surface(lambda u, v: jaw(u * 0.93, 0.085 + v * (0.1 - 0.05 * u * u), 0.06 - 0.035 * v), 8, 2, 0.035, mat=GUT)
    m.surface(lambda u, v: jaw(u * 0.95, 0.072 + v * 0.035, 0.07), 8, 1, 0.035, mat=SPOT)
    for u, h in ((-0.48, 0.075), (-0.24, 0.05), (0.02, 0.065), (0.26, 0.05), (0.5, 0.075)):
        z, deg = lips(u, 0.08)
        k.horn([_skin(z, deg, 0.08), _skin(z + h, deg, 0.085)], 0.03, mat=HORN, sides=3)

    # the sail over its skull, as tall as the head: what it is known by from far off
    k.part("crest")
    k.joints["crest"] = Vector((0.0, -0.02, 1.98))
    front, back, tip = Vector((-0.36, 0.14, 1.95)), Vector((0.24, -0.3, 1.66)), Vector((0.24, -0.34, 2.69))
    _blade(k, front, back, tip, 0.14, hollow=0.1, bones=5)
    way = (back - front).cross(tip - front).normalized()
    for share, reach in ((0.35, 0.72), (0.68, 0.5)):  # the rays of the membrane, on both faces
        root, end = front.lerp(back, share), front.lerp(back, share).lerp(tip, reach)
        for side in (-1.0, 1.0):
            k.horn([root + way * side * 0.09, end + way * side * 0.035], 0.03, mat=HORN, sides=3)

    # the arms: heavy and long, the left one hanging with its webbed hand, the right one holding the spear upright
    hands = {"l": ((-0.84, -0.02, 0.96), (-0.87, 0.14, 0.65), (-0.88, 0.2, 0.5)),
             "r": ((0.86, -0.02, 0.98), (0.86, 0.23, 0.87), (0.88, 0.34, 0.85))}
    for side, s in (("l", -1.0), ("r", 1.0)):
        shoulder = Vector((s * 0.55, -0.03, 1.3))
        elbow, wrist, hand = (Vector(v) for v in hands[side])
        k.joints["shoulder_" + side] = shoulder
        k.joints["elbow_" + side] = elbow
        k.joints["wrist_" + side] = wrist
        k.part("arm_" + side)
        k.lump((0.24, 0.25, 0.22), shoulder, HIDE, sides=8)
        k.stub(shoulder, elbow, 0.18, 0.125, HIDE, sides=6)
        k.part("fore_" + side)
        k.stub(elbow, wrist, 0.125, 0.17, HIDE, sides=7, bulge=1.2)
        k.part("hand_" + side)
        if side == "r":
            k.lump((0.16, 0.17, 0.16), hand, HIDE, sides=7)
            for z in (-0.08, 0.01, 0.1):  # the fingers round the shaft
                k.tube([hand + Vector((-0.12, 0.02, z)), hand + Vector((-0.01, 0.16, z)),
                        hand + Vector((0.13, 0.06, z))], 0.042, HIDE, sides=4)
        else:
            k.lump((0.14, 0.15, 0.16), hand, HIDE, sides=7)
            for x, y in ((-0.13, 0.0), (0.0, 0.11), (0.12, 0.02)):
                base = hand + Vector((x * 0.4, y * 0.4, -0.08))
                k.horn([base, hand + Vector((x, y, -0.23)), hand + Vector((x * 1.15, y + 0.05, -0.34))], 0.058,
                       mat=HIDE, sides=4)

            def palm(u, v, hand=hand):
                return hand + Vector((u * 0.13 * (0.5 + v), 0.09 - 0.08 * u * u, -0.08 - v * 0.18 + 0.06 * u * u * v))

            m.surface(palm, 4, 1, 0.025, mat=FIN)

    # the spear: a crooked pole of bog wood, rope bindings, and a rusty head of three barbed tines
    k.part("spear")
    k.joints["grip"] = Vector((0.88, 0.35, 0.86))
    k.joints["spear_head"] = Vector((0.87, 0.35, 2.2))
    pole = [(0.91, 0.37, 0.05), (0.88, 0.35, 0.86), (0.84, 0.34, 1.55), (0.87, 0.35, 2.18)]
    for a, b in zip(pole, pole[1:]):
        m.limb(a, b, 0.048, 0.048, mat=WOOD, segments=5)
    m.limb((0.91, 0.37, 0.09), (0.913, 0.372, -0.01), 0.062, 0.022, mat=IRON, segments=5)
    for z, x, y in ((2.04, 0.862, 0.348), (2.12, 0.868, 0.35), (1.14, 0.866, 0.345)):
        m.limb((x, y, z - 0.035), (x, y, z + 0.035), 0.07, 0.07, mat=ROPE, segments=5)
    c = Vector((0.87, 0.35, 2.2))
    k.lump((0.095, 0.09, 0.105), c, IRON, sides=6)
    k.tube([c + Vector((x, 0.0, z)) for x, z in ((-0.25, 0.26), (-0.2, 0.08), (0.0, 0.0), (0.2, 0.08),
                                                  (0.25, 0.26))], 0.063, IRON, sides=5)
    for x, low, high in ((0.0, 0.0, 0.66), (-0.25, 0.24, 0.54), (0.25, 0.24, 0.54)):
        tip = c + Vector((x, 0.0, high))
        m.limb(c + Vector((x, 0.0, low)), tip - Vector((0, 0, 0.15)), 0.055, 0.046, mat=IRON, segments=5)
        m.limb(tip - Vector((0, 0, 0.18)), tip, 0.088, 0.0, mat=IRON, segments=4)
        for s in ((-1.0, 1.0) if x == 0.0 else (math.copysign(1.0, x),)):  # barbs
            m.limb(tip + Vector((s * 0.025, 0.0, -0.15)), tip + Vector((s * 0.13, 0.0, -0.29)), 0.037, 0.0, mat=IRON,
                   segments=3)
    k.close()
