"""The Hermit of the Mire, the boss of the Warm Mire (mods/core/mire_hermit.gd), built by build_models.py.

A great stooped fish of the bog that walks on two bandaged legs and carries its house on its back: a log hut with a
dull brick roof, a chimney and one lit window, a torn sailcloth hung from its eaves over its head. Long pike jaws, lean
arms with hooked claws, a heavy tail. The hut is what suffers as it is fought: its pieces are bones of their own, which
mire_hermit_anim.py takes away from phase to phase, until the light is out of the house and hangs before its face.

Every part is rigid and belongs to one bone (army.Kit). Blender space: front +Y, up +Z, the creature's right is +X.
"""

import math
import random

from mathutils import Euler, Matrix, Vector

from army import Kit, mottle
from mire_fauna import _ring

HIDE = "hm_hide"
SPOT = "hm_spot"
BELLY = "hm_belly"
FIN = "hm_fin"
HORN = "hm_horn"
MAW = "hm_maw"
EYE = "hm_eye"
LOG = "hm_log"
PITH = "hm_pith"
TILE = "hm_tile"
TILE2 = "hm_tile_dark"
BRICK = "hm_brick"
MOSS = "hm_moss"
SAIL = "hm_sail"
WRAP = "hm_wrap"
IRON = "hm_iron"
ROPE = "hm_rope"
LIGHT = "hm_light"

# Linear RGB and emission, added to build_models.MATERIALS.
MATERIALS = {
    HIDE: ((0.19, 0.245, 0.155), 0.0),
    SPOT: ((0.09, 0.115, 0.065), 0.0),
    BELLY: ((0.52, 0.4, 0.17), 0.0),
    FIN: ((0.24, 0.13, 0.04), 0.0),
    HORN: ((0.62, 0.48, 0.25), 0.0),
    MAW: ((0.016, 0.01, 0.008), 0.0),
    EYE: ((1.0, 0.85, 0.47), 1.0),
    LOG: ((0.2, 0.105, 0.04), 0.0),
    PITH: ((0.55, 0.36, 0.15), 0.0),
    TILE: ((0.27, 0.095, 0.045), 0.0),
    TILE2: ((0.17, 0.062, 0.035), 0.0),
    BRICK: ((0.3, 0.15, 0.08), 0.0),
    MOSS: ((0.24, 0.25, 0.03), 0.0),
    SAIL: ((0.21, 0.09, 0.085), 0.0),
    WRAP: ((0.42, 0.33, 0.19), 0.0),
    IRON: ((0.11, 0.09, 0.08), 0.0),
    ROPE: ((0.42, 0.28, 0.1), 0.0),
    LIGHT: ((1.0, 0.43, 0.04), 1.6),
}

# The hut stands high on the back, leaning forwards a little about this point, and the head hangs well below it, so
# that from in front the house and the jaws are two masses.
HUT = Vector((0.0, -0.6, 6.45))
# How far the head is let down (and thrust out), and the sail over it with it.
DROOP = Vector((0.0, 0.2, -1.1))
SAIL_DROOP = Vector((0.0, 0.05, -0.45))
TILT = Matrix.Translation(HUT) @ Euler((math.radians(-11.0), 0.0, 0.0)).to_matrix().to_4x4() @ Matrix.Translation(-HUT)
# The bones of the house: whole in the first phase, and what of them is left in the later ones.
HUT_BONES = ("hut", "wall_top", "wall_front", "roof_l", "roof_r", "ridge", "chimney", "chimney_top", "glow")
HEAD = 1.16
GONE_2 = ("roof_r", "wall_top", "chimney_top", "ridge")
GONE_3 = GONE_2 + ("roof_l", "wall_front", "glow", "chimney")
# Where the light hangs once it is out of the house.
LANTERN = Vector((0.0, 5.3, 7.0))


def _spindle(k, sections, mat, segments=10, turn=0.5):
    """One body along +Y through cross sections [(y, z, half width, half height), ...], back to front."""
    rings = [[k.m.bm.verts.new((math.cos(math.tau * (i + turn) / segments) * rx, y,
                                z + math.sin(math.tau * (i + turn) / segments) * rz)) for i in range(segments)]
             for y, z, rx, rz in sections]
    k.m._skin_rings(rings, mat)


def _wrap(k, a, b, r0, r1, shares, mat=WRAP):
    """Rags wound round a limb from a to b: a crooked turn of cloth at each share of the way."""
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    u = d.orthogonal().normalized()
    v = d.cross(u)
    for n, share in enumerate(shares):
        at = a.lerp(b, share)
        r = (r0 + (r1 - r0) * share) * 1.12
        lean = 0.14 if n % 2 else -0.11
        k.tube([at + u * (math.cos(t) * r) + v * (math.sin(t) * r) + d * (lean * math.cos(t))
                for t in (math.tau * i / 8 for i in range(9))], 0.075, mat, sides=4)


def _log(k, p0, p1, r=0.17):
    """A log of the wall with its two sawn ends."""
    a, b = Vector(p0), Vector(p1)
    d = (b - a).normalized()
    k.m.limb(a, b, r, r * 0.92, mat=LOG, segments=6)
    k.m.limb(a - d * 0.03, a + d * 0.01, r * 0.68, r * 0.72, mat=PITH, segments=6)
    k.m.limb(b - d * 0.01, b + d * 0.03, r * 0.66, r * 0.6, mat=PITH, segments=6)


def _hut(k):
    """The house: beams it rests on, walls of crossed logs, a gable roof of brick shingles, the chimney, the window."""
    rng = random.Random(11)

    def at(x, y, z):
        return HUT + Vector((x, y, z))

    k.part("hut")
    for x in (-1.2, 1.2):
        _log(k, at(x, -1.75, -0.05), at(x, 1.75, -0.05), 0.24)
    for y in (-1.15, 1.1):
        _log(k, at(-1.75, y, 0.14), at(1.75, y, 0.14), 0.2)
    k.m.box((2.7, 2.4, 0.14), at(0.0, 0.0, 0.2), mat=LOG)
    for y, r in ((-0.85, 0.34), (0.15, 0.3)):  # the rolls of sacking it rides on, lashed to its back
        k.m.limb(at(-1.35, y, -0.36), at(1.35, y, -0.36), r, r, mat=SAIL, segments=7)
        for x in (-0.8, 0.8):
            k.m.limb(at(x - 0.09, y, -0.36), at(x + 0.09, y, -0.36), r * 1.1, r * 1.1, mat=ROPE, segments=7)
    for s in (-1.0, 1.0):  # two thick timbers from behind the house down over the shoulders
        bend = [at(s * 1.55, -2.45, 0.6), at(s * 1.78, -0.6, -0.2), at(s * 1.8, 1.3, -0.52), at(s * 1.62, 2.15, -1.45)]
        for a, b in zip(bend, bend[1:]):
            k.m.limb(a, b, 0.29, 0.27, mat=LOG, segments=6)
            k.m.limb(a.lerp(b, 0.42), a.lerp(b, 0.56), 0.33, 0.33, mat=ROPE, segments=7)
        for p, q in ((bend[0], bend[1]), (bend[3], bend[2])):
            d = (p - q).normalized()
            k.m.limb(p - d * 0.02, p + d * 0.07, 0.22, 0.2, mat=PITH, segments=6)

    # the walls, a row at a time: what is above the second row can be torn away
    for row in range(4):
        z = 0.38 + row * 0.33
        for side, x in (("l", -1.45), ("r", 1.45)):
            k.part("hut" if row < 2 else ("wall_front" if side == "l" else "wall_top"))
            _log(k, at(x, -1.55 - rng.random() * 0.14, z + 0.16), at(x, 1.55 + rng.random() * 0.14, z + 0.16))
        k.part("hut" if row < 2 else "wall_front")
        _log(k, at(-1.7 - rng.random() * 0.14, 1.28, z), at(1.7 + rng.random() * 0.14, 1.28, z))
        k.part("hut" if row < 2 else "wall_top")
        _log(k, at(-1.7 - rng.random() * 0.14, -1.28, z), at(1.7 + rng.random() * 0.14, -1.28, z))

    # the window in the front, its frame and crossed bars, and the light behind them
    k.part("wall_front")
    for dx, dz, w, h in ((0.0, 0.47, 1.14, 0.16), (0.0, -0.47, 1.22, 0.18), (-0.5, 0.0, 0.16, 0.86),
                         (0.5, 0.0, 0.16, 0.86)):
        k.m.box((w, 0.16, h), at(dx, 1.5, 1.2 + dz), mat=PITH)
    k.m.box((0.9, 0.04, 0.8), at(0.0, 1.42, 1.2), mat=MAW)
    k.part("glow")
    k.m.box((0.84, 0.06, 0.74), at(0.0, 1.46, 1.2), mat=LIGHT)
    for x in (-1.62, 1.62):  # a small one in either side
        k.m.box((0.55, 0.06, 0.5), at(x, 0.1, 1.1), mat=LIGHT, rot=(0, 0, 90))
    k.m.box((0.6, 0.06, 0.6), at(-0.5, 1.44, 2.3), rot=(0, 45, 0), mat=LIGHT)  # and one high in the gable
    k.part("roof_l")  # its frame, which goes with the roof
    for dx, dz, turn in ((-0.22, 0.22, -45), (0.22, 0.22, 45), (-0.22, -0.22, 45), (0.22, -0.22, -45)):
        k.m.box((0.72, 0.1, 0.12), at(-0.5 + dx, 1.48, 2.3 + dz), rot=(0, turn, 0), mat=PITH)
    k.part("wall_front")
    k.m.box((0.08, 0.1, 0.8), at(0.0, 1.5, 1.2), mat=LOG)
    k.m.box((0.86, 0.1, 0.08), at(0.0, 1.5, 1.24), mat=LOG)

    # the roof: boards under, brick shingles over, some of them gone; a gable of planks at either end
    eave, ridge = 1.75, (0.0, 3.25)
    for side, s in (("l", -1.0), ("r", 1.0)):
        k.part("roof_" + side)
        low = Vector((s * 2.0, 0.0, eave - 0.2))
        high = Vector((0.0, 0.0, ridge[1]))
        along = high - low
        pitch = math.degrees(math.atan2(along.z, abs(along.x)))
        out = Vector((s * along.z, 0.0, abs(along.x))).normalized()
        k.m.box((along.length, 3.3, 0.08), HUT + (low + high) / 2, rot=(0, s * pitch, 0), mat=LOG)
        for row in range(5):
            share = (row + 0.45) / 5.0
            columns = 6
            for c in range(columns):
                if (row, c) in ((2, 4), (0, 1)) and s < 0 or (row, c) in ((3, 1),) and s > 0:
                    continue  # a shingle gone
                y = -1.62 + (c + 0.5) * 3.24 / columns + (0.12 if row % 2 else -0.08)
                centre = HUT + low + along * share + Vector((0.0, y, 0.0)) + out * (0.09 + 0.012 * rng.random())
                k.m.box((along.length / 5.0 * 1.22, 3.24 / columns * 0.92, 0.09), centre,
                        rot=(rng.uniform(-3, 3), s * (pitch - 6.0), rng.uniform(-4, 4)),
                        mat=TILE if rng.random() < 0.68 else TILE2)
        for y in (1.34, -1.34):
            for n, x in enumerate((0.2, 0.62, 1.04, 1.46)):
                top = ridge[1] - 0.2 - x * 0.7
                k.m.box((0.37, 0.12, top - eave + 0.2), HUT + Vector((s * x, y + 0.02 * (n % 2), (top + eave - 0.2) / 2)),
                        mat=LOG if n % 2 else PITH)
        for y in (0.9, -0.4):
            moss = HUT + low + along * 0.42 + Vector((0.0, y * s, 0.0)) + out * 0.16
            k.lump((0.34, 0.45, 0.13), moss, MOSS, rot=(0, s * pitch, 0), sides=6)

    # crossed gable boards, as the ridge of a village house
    k.part("ridge")
    k.m.limb(at(0.0, -1.75, 3.3), at(0.0, 1.85, 3.3), 0.16, 0.16, mat=LOG, segments=6)
    for s in (-1.0, 1.0):
        k.m.limb(at(s * 2.14, 1.78, 1.45), at(-s * 0.42, 1.78, 3.68), 0.13, 0.11, mat=PITH, segments=4)
        k.horn([at(-s * 0.4, 1.78, 3.66), at(-s * 0.72, 1.82, 3.92), at(-s * 0.95, 1.86, 3.82)], 0.13, mat=PITH,
               sides=4)

    # the chimney, brick on brick, a little out of true
    for bone, rows in (("chimney", range(0, 4)), ("chimney_top", range(4, 7))):
        k.part(bone)
        for row in rows:
            z = 2.15 + row * 0.27
            k.m.box((0.62 - row * 0.015, 0.62 - row * 0.015, 0.25),
                    at(1.0 + 0.025 * math.sin(row * 2.3), -0.55, z), rot=(0, 0, 8 * math.sin(row * 3.1)),
                    mat=BRICK if row % 2 else TILE2)
    k.m.box((0.82, 0.82, 0.14), at(1.0, -0.55, 4.0), mat=IRON)
    k.joints["timber"] = at(0.0, -0.2, 0.75)
    k.part("timber")  # a log it tears off and throws: inside the house until then
    _log(k, at(-1.4, -0.2, 0.75), at(1.4, -0.2, 0.75), 0.31)
    k.close()
    bones = [k.bones.index(b) + 1 for b in HUT_BONES + ("timber",) if b in k.bones]
    for v in k.m.bm.verts:
        if v[k.layer] in bones:
            v.co = TILT @ v.co


def build(m):
    k = Kit(m, ao=0.55, ao_distance=0.6)
    m.paint = mottle(1.1, 0.62, 1.35)
    k.joints["core"] = Vector((0.0, -0.3, 3.9))
    k.joints["waist"] = Vector((0.0, -0.6, 4.0))
    k.joints["hut"] = HUT

    # ------------------------------------------------------------ legs: thigh, shin, the long foot bone, the toes
    for side, s in (("l", -1.0), ("r", 1.0)):
        hip = Vector((s * 1.0, -0.55, 3.55))
        knee = Vector((s * 1.7, 0.75, 2.5))
        hock = Vector((s * 1.58, -0.85, 1.25))
        ankle = Vector((s * 1.65, -0.15, 0.32))
        for name, p in (("hip", hip), ("knee", knee), ("hock", hock), ("ankle", ankle)):
            k.joints[name + "_" + side] = p
        k.part("thigh_" + side)
        k.stub(hip, knee, 0.6, 0.38, HIDE, sides=8)
        k.lump((0.4, 0.4, 0.4), knee, SPOT, sides=7)
        k.part("shin_" + side)
        k.stub(knee, hock, 0.37, 0.24, HIDE, sides=8)
        _wrap(k, knee, hock, 0.37, 0.24, (0.34, 0.56, 0.8))
        k.lump((0.28, 0.28, 0.28), hock, HIDE, sides=6)
        k.part("shank_" + side)
        k.stub(hock, ankle, 0.25, 0.22, HIDE, sides=7)
        _wrap(k, hock, ankle, 0.25, 0.22, (0.22, 0.48, 0.74))
        k.part("foot_" + side)
        k.lump((0.42, 0.46, 0.24), (ankle.x, ankle.y + 0.1, 0.24), HIDE, sides=8)
        for x, far in ((-0.42, 1.15), (0.02, 1.42), (0.45, 1.1)):
            root = Vector((ankle.x + s * x * 0.45, ankle.y + 0.3, 0.22))
            end = Vector((ankle.x + s * x * 1.5, ankle.y + far, 0.13))
            k.m.limb(root, end, 0.19, 0.12, mat=HIDE, segments=5)
            k.horn([end, end + Vector((s * x * 0.2, 0.24, -0.02)), end + Vector((s * x * 0.26, 0.36, -0.13))], 0.115,
                   mat=HORN, sides=4)
        k.horn([Vector((ankle.x, ankle.y - 0.25, 0.25)), Vector((ankle.x, ankle.y - 0.6, 0.18)),
                Vector((ankle.x, ankle.y - 0.75, 0.0))], 0.14, mat=HORN, sides=4)

    # ------------------------------------------------------------ the trunk
    k.part("hips")
    k.rock((1.15, 1.0, 0.85), (0.0, -0.65, 3.65), HIDE, seed=5, cuts=4, rough=0.04)
    k.tube(_ring((0.0, -0.45, 3.75), 1.28, 1.1, z=0.12, n=12), 0.13, ROPE, sides=5)
    for x, y, z, r in ((-1.15, 0.3, 3.3, 0.24), (-0.7, 0.62, 3.2, 0.19), (1.2, -0.1, 3.3, 0.22)):
        k.lump((r, r, r * 1.35), (x, y, z), PITH, sides=7)  # net floats hung from its belt
        k.m.limb((x, y, z + r * 1.2), (x, y, 3.75), 0.035, 0.035, mat=ROPE, segments=3)

    def apron(u, v):
        torn = 1.0 - 0.3 * abs(math.sin(u * 5.3 + 0.8))
        return Vector((u * (0.72 - 0.16 * v), 0.5 + 0.22 * math.sin(v * 2.2) - 0.12 * u * u,
                       3.7 - v * 1.75 * (torn if v > 0.6 else 1.0)))

    m.surface(apron, 8, 4, 0.07, mat=SAIL)

    k.part("torso")
    k.rock((1.42, 1.2, 1.3), (0.0, -0.3, 4.85), HIDE, seed=9, cuts=5, rough=0.04)
    k.rock((1.5, 1.15, 1.1), (0.0, 0.55, 4.95), HIDE, seed=14, cuts=4, rough=0.04)
    k.ball((1.12, 0.95, 1.08), (0.0, 0.78, 4.28), BELLY, rot=(-16, 0, 0), sides=11, bands=5)
    for z, y, w in ((4.55, 1.68, 0.72), (4.12, 1.68, 0.76), (3.7, 1.44, 0.62)):  # its ribs
        k.tube([(-w, y - 0.32, z + 0.14), (0.0, y + 0.03, z - 0.04), (w, y - 0.32, z + 0.14)], 0.055, SPOT, sides=4)
    for x, y, z, r in ((-1.34, -0.4, 4.4, 0.24), (1.36, -0.55, 4.9, 0.3), (-1.3, -0.9, 5.1, 0.2),
                       (1.22, -0.2, 4.2, 0.18), (-0.5, -1.42, 4.3, 0.22)):
        k.lump((r * 0.55, r, r), (x, y, z), SPOT, sides=6)

    # the great fin that stands out of its back behind the house
    k.part("torso")

    def back_fin(u, v):
        root = Vector((0.0, -1.55 - u * 0.62, 4.6 + u * 0.55))
        tip = Vector((0.0, -3.55, 6.75))
        return root.lerp(tip, v) + Vector((0.0, -0.25, -0.15)) * math.sin(math.pi * v) * (1.0 - u) * 0.6

    m.surface(back_fin, 2, 6, 0.14, mat=HIDE)
    for u in (0.75, -0.2):
        k.horn([back_fin(u, 0.0), back_fin(u * 0.8, 0.55), back_fin(u * 0.4, 1.06)], 0.09, mat=HORN, sides=4)

    # ------------------------------------------------------------ the tail
    tail = [Vector((0.0, -1.2, 3.55)), Vector((0.0, -2.85, 2.5)), Vector((0.0, -4.35, 1.7)), Vector((0.0, -5.55, 1.55))]
    for i, name in enumerate(("tail_a", "tail_b", "tail_c")):
        k.joints[name] = tail[i]
        k.part(name)
        k.stub(tail[i], tail[i + 1], (0.95, 0.66, 0.44)[i], (0.66, 0.44, 0.24)[i], HIDE, sides=8)
        if i:
            k.lump(((0.66, 0.44)[i - 1],) * 3, tail[i], HIDE, sides=7)
        mid = tail[i].lerp(tail[i + 1], 0.5)
        r = (0.8, 0.55, 0.34)[i]
        k.horn([mid + Vector((0.0, 0.25, r * 0.85)), mid + Vector((0.0, -0.2, r * 1.75)),
                mid + Vector((0.0, -0.6, r * 1.7))], r * 0.34, mat=FIN, sides=4)

    def fin(u, v):
        return Vector((0.0, -5.4 - v * (0.55 + 0.95 * abs(u)), 1.55 + u * (0.25 + 1.35 * v) + 0.2 * v))

    k.part("tail_c")
    m.surface(fin, 4, 4, 0.11, mat=FIN)
    for u in (-0.85, 0.0, 0.85):
        k.horn([fin(u * 0.2, 0.0), fin(u * 0.8, 0.55), fin(u, 0.98)], 0.085, mat=HORN, sides=3)

    # ------------------------------------------------------------ neck and head
    k.joints["neck"] = Vector((0.0, 1.25, 5.15))
    k.part("neck")
    k.stub((0.0, 0.9, 5.05), (0.0, 2.55, 5.35), 0.92, 0.72, HIDE, sides=9)
    k.stub((0.0, 1.0, 4.6), (0.0, 2.6, 4.9), 0.55, 0.42, BELLY, sides=7)
    for s in (-1.0, 1.0):
        for y in (1.75, 2.08, 2.4):  # gills
            x = s * (0.98 - (y - 1.75) * 0.22)
            k.tube([(x * 0.86, y + 0.12, 5.75), (x, y - 0.04, 5.25), (x * 0.82, y + 0.14, 4.74)], 0.055, MAW, sides=3)

    k.joints["head"] = Vector((0.0, 2.55, 5.35))
    k.part("head")
    _spindle(k, ((2.35, 5.45, 0.62, 0.55), (2.95, 5.55, 0.98, 0.72), (3.65, 5.52, 0.82, 0.56),
                 (4.45, 5.38, 0.55, 0.34), (5.25, 5.27, 0.42, 0.25), (5.78, 5.25, 0.2, 0.14)), HIDE, segments=10)
    k.m.limb((0.0, 3.4, 5.99), (0.0, 5.3, 5.53), 0.17, 0.07, mat=SPOT, segments=5)  # the ridge of the snout
    for s in (-1.0, 1.0):
        eye = Vector((s * 0.74, 3.62, 5.78))
        k.lump((0.34, 0.36, 0.34), eye + Vector((-s * 0.09, -0.07, -0.02)), SPOT, sides=8)
        k.m.limb(eye + Vector((-s * 0.02, -0.02, -0.01)), eye + Vector((s * 0.22, 0.13, 0.0)), 0.23, 0.17, mat=EYE,
                 segments=8)
        k.m.box((0.05, 0.06, 0.25), eye + Vector((s * 0.235, 0.145, 0.0)), rot=(0, 0, -s * 58), mat=MAW)
        k.lump((0.46, 0.44, 0.15), eye + Vector((s * 0.02, 0.04, 0.3)), HIDE, rot=(18, s * 17, -s * 14), sides=7)
        k.stud((s * 0.17, 5.76, 5.34), 0.075, 0.09, 0.06, MAW, sides=6)  # nostrils
        for y, z, h, r in ((5.45, 5.1, 0.34, 0.085), (5.02, 5.12, 0.24, 0.07), (4.55, 5.14, 0.4, 0.095),
                           (4.02, 5.14, 0.26, 0.075), (3.52, 5.16, 0.3, 0.08)):  # upper teeth
            x = s * (0.2 + (5.6 - y) * 0.27)
            k.horn([(x, y, z), (x * 1.06, y + 0.03, z - h)], r, mat=HORN, sides=4)
        for y, z in ((3.3, 5.0),):
            k.lump((0.2, 0.3, 0.2), (s * 0.83, y, z), SPOT, sides=6)  # the corner of the jaws
        k.part("whisk_" + ("l" if s < 0 else "r"))
        k.joints["whisk_" + ("l" if s < 0 else "r")] = Vector((s * 0.55, 5.05, 5.2))
        k.tube([(s * 0.45, 5.15, 5.22), (s * 1.05, 5.3, 5.02), (s * 1.42, 5.12, 4.32), (s * 1.5, 4.92, 3.68),
                (s * 1.68, 4.86, 3.3)], 0.095, FIN, sides=5)
        k.part("head")
        # fins at the sides of its skull
        root, tip = Vector((s * 0.82, 2.75, 5.75)), Vector((s * 2.15, 1.9, 6.0))

        def side_fin(u, v, root=root, tip=tip):
            return root.lerp(tip, v) + Vector((0.0, 0.08, 0.34)) * u * (1.0 - 0.9 * v)

        m.surface(side_fin, 1, 4, 0.07, mat=FIN)
        for u in (0.7, -0.5):
            k.horn([side_fin(u, 0.0), side_fin(u * 0.4, 1.08)], 0.07, mat=HORN, sides=3)

    k.joints["jaw"] = Vector((0.0, 2.8, 5.0))
    k.part("jaw")
    _spindle(k, ((2.6, 4.9, 0.55, 0.3), (3.3, 4.72, 0.72, 0.28), (4.3, 4.68, 0.56, 0.21), (5.3, 4.7, 0.44, 0.17),
                 (5.92, 4.78, 0.22, 0.12)), BELLY, segments=10)
    _spindle(k, ((2.9, 4.98, 0.5, 0.05), (4.3, 4.92, 0.42, 0.04), (5.6, 4.9, 0.2, 0.03)), MAW, segments=8)
    for s in (-1.0, 1.0):
        for y, z, h, r in ((5.72, 4.84, 0.42, 0.095), (5.22, 4.83, 0.26, 0.075), (4.75, 4.85, 0.3, 0.08),
                           (4.25, 4.88, 0.2, 0.065), (3.75, 4.9, 0.24, 0.07)):  # lower teeth
            x = s * (0.22 + (5.9 - y) * 0.24)
            k.horn([(x, y, z), (x * 1.1, y - 0.02, z + h)], r, mat=HORN, sides=4)

    # ------------------------------------------------------------ the sail over its head and shoulders
    k.joints["curtain"] = Vector((0.0, 1.0, 6.6))

    def drape(a0, a1, deep):
        def point(u, v):
            a = math.radians(a0 + (a1 - a0) * (u + 1.0) / 2.0)
            y = 0.75 + v * 2.15 + 0.2 * math.sin(u * 3.0 + v * 2.0) * v
            r = 1.42 + 0.14 * math.sin(u * 4.0 + 1.0) * v + 0.1 * math.sin(v * 3.1)
            p = Vector((math.sin(a) * r * 1.16, y, 5.08 + math.cos(a) * r))
            side = max(0.0, abs(a) - math.radians(62.0))
            if side > 0.0:  # past the shoulders it hangs straight down, torn
                torn = 1.0 - 0.45 * abs(math.sin(v * 7.3 + u * 2.0))
                p.x = math.copysign(1.55 + 0.12 * math.sin(v * 5.0), a) + math.sin(a) * 0.18
                p.z = 5.08 + math.cos(math.radians(62.0)) * r - side / math.radians(60.0) * deep * torn
            return p

        return point

    k.part("curtain")
    k.m.limb((-1.75, 1.0, 6.5), (1.75, 1.0, 6.5), 0.09, 0.09, mat=LOG, segments=5)
    for bone, a0, a1, deep, nu in (("curtain", -54.0, 54.0, 0.0, 6), ("curtain_l", -122.0, -54.0, 2.5, 4),
                                   ("curtain_r", 54.0, 122.0, 2.1, 4)):
        k.part(bone)
        sheet = drape(a0, a1, deep)
        m.surface(sheet, nu, 5, 0.07, mat=SAIL)
        k.tube([sheet(-1.0 + 2.0 * i / nu, 0.985) for i in range(nu + 1)], 0.085, WRAP, sides=4)
    k.joints["curtain_l"] = Vector((-1.5, 1.6, 5.9))
    k.joints["curtain_r"] = Vector((1.5, 1.6, 5.9))
    k.part("curtain")
    for x, y in ((-0.5, 2.9), (0.6, 2.86)):
        k.tube([(x, y, 6.5), (x * 1.06, y + 0.12, 6.16), (x * 1.04, y + 0.14, 5.9 + 0.1 * x)], 0.07, SAIL, sides=3)

    k.close()  # the head, larger than the body would ask, and let down; the neck droops after it
    head = [k.bones.index(b) + 1 for b in ("head", "jaw", "whisk_l", "whisk_r")]
    sail = [k.bones.index(b) + 1 for b in ("curtain", "curtain_l", "curtain_r")]
    neck = k.bones.index("neck") + 1
    pivot = k.joints["head"].copy()
    for v in k.m.bm.verts:
        if v[k.layer] in head:
            v.co = pivot + (v.co - pivot) * HEAD + DROOP
        elif v[k.layer] == neck:
            share = min(max((v.co.y - 0.9) / (pivot.y - 0.9), 0.0), 1.0)
            v.co = v.co + DROOP * (0.35 + 0.65 * share)
        elif v[k.layer] in sail:
            v.co = v.co + SAIL_DROOP
    for name in ("jaw", "whisk_l", "whisk_r"):
        k.joints[name] = pivot + (k.joints[name] - pivot) * HEAD + DROOP
    k.joints["head"] = pivot + DROOP
    k.joints["neck"] = k.joints["neck"] + DROOP * 0.45
    for name in ("curtain", "curtain_l", "curtain_r"):
        k.joints[name] = k.joints[name] + SAIL_DROOP

    # ------------------------------------------------------------ arms
    for side, s in (("l", -1.0), ("r", 1.0)):
        shoulder = Vector((s * 1.55, 0.85, 5.05))
        elbow = Vector((s * 2.85, 0.6, 3.4))
        wrist = Vector((s * 2.6, 2.35, 2.35))
        hand = Vector((s * 2.58, 2.75, 2.1))
        k.joints["shoulder_" + side] = shoulder
        k.joints["elbow_" + side] = elbow
        k.joints["wrist_" + side] = wrist
        k.part("arm_" + side)
        k.lump((0.52, 0.52, 0.5), shoulder, HIDE, sides=8)
        k.stub(shoulder, elbow, 0.4, 0.26, HIDE, sides=8)
        k.part("fore_" + side)
        k.lump((0.3, 0.3, 0.3), elbow, SPOT, sides=6)
        k.stub(elbow, wrist, 0.26, 0.36, HIDE, sides=8, bulge=1.2)
        _wrap(k, elbow, wrist, 0.27, 0.37, (0.5, 0.68, 0.86))

        def arm_fin(u, v, elbow=elbow, wrist=wrist, s=s):
            root = elbow.lerp(wrist, 0.28) + (wrist - elbow) * 0.26 * u
            return root.lerp(elbow + Vector((s * 0.6, -1.0, 0.25)), v)

        m.surface(arm_fin, 1, 4, 0.08, mat=FIN)
        k.horn([arm_fin(0.6, 0.0), arm_fin(0.2, 1.06)], 0.08, mat=HORN, sides=3)
        k.part("hand_" + side)
        k.rock((0.46, 0.5, 0.34), hand, HIDE, seed=30 + int(s), cuts=3, rough=0.05)
        for x, lift in ((-0.34, 0.0), (0.04, 0.05), (0.4, -0.02)):
            root = hand + Vector((s * x, 0.3, -0.05 + lift))
            knuckle = root + Vector((s * x * 0.5, 0.5, -0.12))
            k.m.limb(root, knuckle, 0.17, 0.12, mat=HIDE, segments=5)
            k.horn([knuckle, knuckle + Vector((s * x * 0.2, 0.34, -0.3)), knuckle + Vector((s * x * 0.2, 0.3, -0.85))],
                   0.14, mat=HORN, sides=4)
        k.horn([hand + Vector((-s * 0.36, 0.1, -0.05)), hand + Vector((-s * 0.72, 0.42, -0.24)),
                hand + Vector((-s * 0.76, 0.48, -0.66))], 0.12, mat=HORN, sides=4)

    _hut(k)

    # ------------------------------------------------------------ the light, out of its house: hidden until then
    k.joints["lantern"] = Vector((0.0, -0.9, 6.1))
    k.part("lantern")
    for a, b, r in (((0.0, -0.9, 6.1), (0.0, 0.0, 8.6), 0.24), ((0.0, 0.0, 8.6), (0.0, 2.6, 9.3), 0.2), ((0.0, 2.6, 9.3), (0.0, 4.6, 8.95), 0.17),
                    ((0.0, 4.6, 8.95), (0.0, 5.3, 8.25), 0.13)):
        k.m.limb(a, b, r, r * 0.8, mat=LOG, segments=5)
    k.m.limb((0.0, 5.3, 8.28), LANTERN + Vector((0.0, 0.0, 1.05)), 0.055, 0.055, mat=IRON, segments=4)
    k.lump((0.54, 0.54, 0.6), LANTERN, LIGHT, sides=8)
    for z, r in ((0.72, 0.7), (-0.72, 0.6)):
        k.m.limb(LANTERN + Vector((0.0, 0.0, z - 0.06)), LANTERN + Vector((0.0, 0.0, z + 0.06)), r, r, mat=IRON,
                 segments=6)
    k.m.limb(LANTERN + Vector((0.0, 0.0, 0.76)), LANTERN + Vector((0.0, 0.0, 1.1)), 0.5, 0.05, mat=IRON, segments=6)
    for i in range(6):
        a = math.tau * (i + 0.5) / 6
        d = Vector((math.cos(a), math.sin(a), 0.0))
        k.m.limb(LANTERN + d * 0.62 + Vector((0, 0, 0.7)), LANTERN + d * 0.56 + Vector((0, 0, -0.7)), 0.045, 0.045,
                 mat=IRON, segments=3)
    k.close()
