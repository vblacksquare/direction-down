"""The Windborne, the boss of Storm Roost: a tall, thin-headed thing that never touches the ground. A small black head
with two long curved horns and round white eyes, a heavy coat, ribbons with rain-washed marks wound round its neck,
body and arm and streaming from its back in one wind, short legs in big boots, and a long broken sword held low behind.

Every vertex is tagged with one or two bones (the layers below), and BONES lists them: storm_windborne_anim.py poses
them. Blender space: front +Y, up +Z, the creature's right is +X. Built at 8 m to the tips of its horns, the boots
hanging 0.7 m over the ground.
"""

import math
import random

from mathutils import Vector

from army import Kit, mottle
from storm_fauna import _sheet

HIDE = "windborne_hide"
COAT = "windborne_coat"
TRIM = "windborne_trim"
LEATHER = "windborne_leather"
RIBBON = "windborne_ribbon"
MARK = "windborne_mark"
IRON = "windborne_iron"
EDGE = "windborne_edge"
EYE = "charge_windborne_eye"
CRACK = "charge_windborne_crack"

MATERIALS = {
    HIDE: ((0.028, 0.018, 0.022), 0.0),
    COAT: ((0.135, 0.07, 0.042), 0.0),
    TRIM: ((0.24, 0.135, 0.075), 0.0),
    LEATHER: ((0.062, 0.034, 0.022), 0.0),
    RIBBON: ((0.66, 0.5, 0.29), 0.03),
    MARK: ((0.19, 0.1, 0.055), 0.0),
    IRON: ((0.085, 0.062, 0.05), 0.0),
    EDGE: ((0.3, 0.24, 0.19), 0.0),
    EYE: ((1.0, 0.93, 0.74), 1.0),
    CRACK: ((0.22, 0.3, 0.5), 1.0),
}

# ---------------------------------------------------------------- the skeleton

STREAMERS = 6
SEGMENTS = 6
HANG = 4

# where the joints are at rest
HIPS = Vector((0.0, 0.0, 3.3))
CHEST = Vector((0.0, 0.0, 4.2))
NECK = Vector((0.0, 0.0, 5.75))
SHOULDER = {"r": Vector((1.05, 0.0, 5.2)), "l": Vector((-1.05, 0.0, 5.2))}
ELBOW = {"r": Vector((1.95, 0.02, 4.55)), "l": Vector((-1.62, -0.12, 4.25))}
HAND = {"r": Vector((2.85, 0.4, 4.45)), "l": Vector((-1.0, 0.52, 3.72))}
HIP = {"r": Vector((0.4, 0.0, 3.15)), "l": Vector((-0.4, 0.0, 3.15))}
KNEE = {"r": Vector((0.45, 0.14, 2.35)), "l": Vector((-0.45, 0.14, 2.35))}
ANKLE = {"r": Vector((0.48, 0.02, 1.5)), "l": Vector((-0.48, 0.02, 1.5))}
# the sword, from the fist towards its broken end
BLADE = Vector((-0.77, -0.28, -0.57)).normalized()
BLADE_LENGTH = 6.4
# the ribbon hanging from the sword hand
HANG_FROM = Vector((2.98, 0.52, 4.3))
HANG_LENGTH = 3.0

# Streamers: (anchor on the back, direction at rest, length, width). The wind takes them to its left and behind.
STREAMS = (
    (Vector((-0.55, -0.52, 5.72)), Vector((-0.94, -0.24, 0.24)), 5.6, 0.56),
    (Vector((0.45, -0.6, 5.55)), Vector((-0.9, -0.42, 0.1)), 6.2, 0.5),
    (Vector((-0.9, -0.34, 5.0)), Vector((-0.97, -0.16, -0.02)), 4.6, 0.46),
    (Vector((0.2, -0.68, 4.6)), Vector((-0.84, -0.52, -0.16)), 4.9, 0.44),
    (Vector((-0.2, -0.56, 6.02)), Vector((-0.84, -0.32, 0.44)), 4.4, 0.42),
    (Vector((0.82, -0.44, 4.95)), Vector((-0.72, -0.7, -0.04)), 5.2, 0.4),
)

BONES = ["hips", "chest", "head"] \
    + ["%s_%s" % (part, side) for side in ("r", "l") for part in ("arm", "fore", "hand", "thigh", "shin")] \
    + ["skirt_r", "skirt_l", "skirt_b"] \
    + ["wrap_0", "wrap_1"] \
    + ["hang_%d" % j for j in range(HANG)] \
    + ["stream_%d_%d" % (i, j) for i in range(STREAMERS) for j in range(SEGMENTS)]

# The coat, from the collar to the belt and on to the hem: (z, half width, half depth, centre y).
COAT_PROFILE = ((5.66, 0.34, 0.3, 0.0), (5.45, 0.9, 0.55, -0.02), (5.0, 1.08, 0.7, 0.0), (4.4, 0.9, 0.66, 0.02),
                (3.85, 0.74, 0.56, 0.02), (3.45, 0.82, 0.62, 0.0), (3.1, 0.94, 0.7, -0.02))


def coat_at(z):
    """Half width, half depth and centre of the coat at height z."""
    top = COAT_PROFILE[0]
    if z >= top[0]:
        return top[1], top[2], top[3]
    for a, b in zip(COAT_PROFILE, COAT_PROFILE[1:]):
        if z >= b[0]:
            f = (a[0] - z) / (a[0] - b[0])
            return tuple(a[i] + (b[i] - a[i]) * f for i in (1, 2, 3))
    return COAT_PROFILE[-1][1:]


class _Body:
    """The kit, and for the parts that bend between two bones their second bone and its share."""

    def __init__(self, m):
        self.m = m
        self.k = Kit(m, ao=0.5, ao_distance=0.45)
        self.second = m.bm.verts.layers.int.new("bone_second")
        self.share = m.bm.verts.layers.float.new("bone_share")
        self.k.bones.extend(BONES)

    def part(self, bone):
        self.k.part(bone)

    def bend(self, verts, along):
        """Gives each of `verts` the two bones of the chain it lies between: along(v) -> (names, at), `at` counted in
        segments from the root."""
        self.k.close()
        layer = self.k.layer
        for v in verts:
            names, at = along(v)
            j = min(max(at - 0.5, 0.0), len(names) - 1.0)
            low = min(int(j), len(names) - 1)
            high = min(low + 1, len(names) - 1)
            v[layer] = BONES.index(names[low]) + 1
            v[self.second] = BONES.index(names[high]) + 1
            v[self.share] = j - low


def _strokes(m, rng, front, back, at, every, where):
    """What was once painted along a ribbon, rain-washed to short slanting strokes: on both faces, broken and uneven,
    and no sign of any script. every: how many strokes to a metre."""
    mark = m._index(None, MARK)
    for faces, turn in ((front, 1.0), (back, -1.0)):
        rows, columns = len(faces) - 1, len(faces[0]) - 1

        length = sum((faces[j + 1][columns // 2].co - faces[j][columns // 2].co).length for j in range(rows))
        wide_of = (faces[0][columns].co - faces[0][0].co).length
        per_row, per_column = rows / max(length, 0.1), columns / max(wide_of, 0.05)
        along = 0.14
        while along < length - 0.14:
            middle = rng.uniform(0.38, 0.62) * wide_of
            for _ in range(rng.randint(1, 3)):  # a few close together, then a washed-out gap
                if along >= length - 0.14:
                    break
                angle = rng.uniform(-1.25, 1.25)
                long = rng.uniform(0.11, 0.3) * wide_of
                thick = rng.uniform(0.016, 0.03)
                bend = rng.uniform(-0.06, 0.06)
                way = (math.sin(angle), math.cos(angle))  # (along the ribbon, across it)
                corners = []
                for t, side, out in ((-0.5, -1.0, 0.0), (0.0, -1.0, 1.0), (0.5, -1.0, 0.0), (0.5, 1.0, 0.0),
                                     (0.0, 1.0, 1.0), (-0.5, 1.0, 0.0)):
                    u = along + way[0] * long * t + way[1] * (thick * side * 0.5 + bend * out)
                    v = middle + way[1] * long * t - way[0] * (thick * side * 0.5 + bend * out)
                    u = min(max(u, 0.01), length - 0.01)
                    v = min(max(v, 0.05 * wide_of), 0.95 * wide_of)
                    corners.append((u * per_row, v * per_column))
                _stroke(m, faces, back if faces is front else front, corners, mark, at, where)
                along += rng.uniform(0.09, 0.15)
            along += rng.uniform(0.04, 0.3) / max(every / 3.4, 0.1)


def _stroke(m, faces, other, corners, material, at, where):
    """A flat stroke lying just above one face of a ribbon; corners are (row, column) on its grid."""
    rows, columns = len(faces) - 1, len(faces[0]) - 1

    def point(sheet, a, b):
        j, i = min(int(a), rows - 1), min(int(b), columns - 1)
        f, h = a - j, b - i
        low = sheet[j][i].co.lerp(sheet[j][i + 1].co, h)
        return low.lerp(sheet[j + 1][i].co.lerp(sheet[j + 1][i + 1].co, h), f)

    lifted = []
    for a, b in corners:
        here, there = point(faces, a, b), point(other, a, b)
        lifted.append(here + (here - there).normalized() * 0.012)
    normal = (lifted[1] - lifted[0]).cross(lifted[-1] - lifted[0])
    a, b = corners[0]
    if normal.dot(point(faces, a, b) - point(other, a, b)) < 0.0:
        lifted.reverse()
        corners = list(reversed(corners))
    verts = [m.bm.verts.new(c) for c in lifted]
    for face in (m.bm.faces.new([verts[0], verts[1], verts[4], verts[5]]),
                 m.bm.faces.new([verts[1], verts[2], verts[3], verts[4]])):
        face.material_index = material
    for v, (a, _) in zip(verts, corners):
        j = min(int(a), rows - 1)
        where[v] = at[j] + (at[j + 1] - at[j]) * (a - j)


def _ribbon(body, path, width, side, names, seed, ragged=True, rows=None, columns=4, marks=3.4, twist=0.0):
    """A flat band `width` wide along `path` (a function of 0..1), lying across `side`, with worn marks in its two
    middle columns. names: the chain of bones it bends along, or one bone."""
    m = body.m
    rng = random.Random(seed)
    rows = rows or 3 * len(names)
    jag = [rng.uniform(0.0, 0.09) if ragged else 0.0 for _ in range(columns + 1)]
    front, back, at = [], [], []
    for j in range(rows + 1):
        v = j / rows
        here = Vector(path(v))
        along = (Vector(path(min(v + 0.02, 1.0))) - Vector(path(max(v - 0.02, 0.0)))).normalized()
        across = Vector(side) - along * Vector(side).dot(along)
        across.normalize()
        normal = along.cross(across).normalized()
        roll = twist * math.sin(v * math.pi * 2.0 + seed)
        across, normal = (across * math.cos(roll) + normal * math.sin(roll),
                          normal * math.cos(roll) - across * math.sin(roll))
        half = width * 0.5 * (1.0 - (0.35 * v * v if ragged else 0.0))
        front.append([])
        back.append([])
        at.append(v)
        for i in range(columns + 1):
            u = -1.0 + 2.0 * i / columns
            pos = here + across * (u * half)
            if j == rows:
                pos -= along * jag[i] * len(names)
            front[j].append(m.bm.verts.new(pos + normal * 0.035))
            back[j].append(m.bm.verts.new(pos - normal * 0.035))
    skin = m._index(None, RIBBON)
    for j in range(rows):
        for i in range(columns):
            corners = ((j, i), (j, i + 1), (j + 1, i + 1), (j + 1, i))
            for face in (m.bm.faces.new([front[a][b] for a, b in corners]),
                         m.bm.faces.new([back[a][b] for a, b in reversed(corners)])):
                face.material_index = skin
                face.smooth = True
    rim = [(0, i) for i in range(columns)] + [(j, columns) for j in range(rows)] \
        + [(rows, i) for i in range(columns, 0, -1)] + [(j, 0) for j in range(rows, 0, -1)]
    for index, (j, i) in enumerate(rim):
        b, c = rim[(index + 1) % len(rim)]
        face = m.bm.faces.new([back[j][i], back[b][c], front[b][c], front[j][i]])
        face.material_index = m._index(None, RIBBON)
        face.smooth = True
    where = {}
    for j in range(rows + 1):
        for i in range(columns + 1):
            where[front[j][i]] = at[j]
            where[back[j][i]] = at[j]
    _strokes(m, rng, front, back, at, marks, where)
    body.bend(where, lambda v: (names, where[v] * len(names)))


def _wound(body, centre_z, tilt, width, bone, seed, grow=1.07, sweep=0.0, turns=1.0, start=0.0, sag=0.0):
    """A ribbon wound round the coat on a slant: its middle at centre_z, rising `tilt` to one side."""

    def path(v):
        a = start + v * math.tau * turns
        droop = max(math.sin(a), 0.0) ** 2  # it hangs down in front
        z = centre_z + tilt * math.cos(a) + sweep * (v - 0.5) - sag * droop
        rx, ry, cy = coat_at(z + sag * droop * 0.6)
        out = grow + 0.22 * sag * droop + 0.035 * math.sin(a * 5.0 + seed)
        return Vector((rx * out * math.cos(a), cy + ry * out * math.sin(a), z))

    body.part(bone)
    _ribbon(body, path, width, (0.0, 0.0, 1.0), [bone], seed, ragged=False, rows=int(18 * turns))


def _ring(body, z, rx, ry, cy, sides, material, seed, rough):
    rng = random.Random(seed)
    out = []
    for i in range(sides):
        a = math.tau * (i + 0.5) / sides
        r = 1.0 + rng.uniform(-rough, rough)
        out.append(body.m.bm.verts.new((rx * r * math.cos(a), cy + ry * r * math.sin(a), z)))
    return out


def _coat(body):
    body.part("chest")
    rings = [_ring(body, z, rx, ry, cy, 12, COAT, 40 + i, 0.05) for i, (z, rx, ry, cy) in enumerate(COAT_PROFILE[:5])]
    body.m._skin_rings(list(reversed(rings)), COAT)
    body.part("hips")
    rings = [_ring(body, z, rx * 0.99, ry * 0.99, cy, 12, COAT, 50 + i, 0.05)
             for i, (z, rx, ry, cy) in enumerate(((3.98,) + coat_at(3.98), COAT_PROFILE[5], COAT_PROFILE[6]))]
    body.m._skin_rings(list(reversed(rings)), COAT)


def _skirt(body, bone, a0, a1, bottom, seed):
    """A heavy flap of the coat below the belt, between two angles round the body, its hem torn."""
    rng = random.Random(seed)
    hem = [rng.uniform(-0.16, 0.14) for _ in range(9)]

    def point(u, v):
        a = a0 + (a1 - a0) * (u + 1.0) / 2.0
        z = 3.3 + (bottom - 3.3) * v
        if v > 0.99:
            z += hem[int((u + 1.0) * 4.0 + 0.5) % 9]
        rx, ry, cy = coat_at(3.12)
        grow = 1.02 + 0.3 * v
        return Vector((rx * grow * math.cos(a), cy + ry * grow * math.sin(a), z))

    body.part(bone)
    _sheet(body.m, point, 5, 3, 0.09, COAT)
    body.k.tube([point(-1.0 + 0.4 * i, 0.9) for i in range(6)], 0.055, TRIM, sides=4)  # a band round the hem


def _horn(m, points, root, material, sides=8, steps=3):
    """One unbroken horn through `points` (a smooth curve), `root` thick at the start and sharp at the end."""
    pts = [Vector(p) for p in points]
    line = []
    for i in range(len(pts) - 1):
        a, b = pts[max(i - 1, 0)], pts[i]
        c, d = pts[i + 1], pts[min(i + 2, len(pts) - 1)]
        for k in range(steps):
            t = k / steps
            line.append(0.5 * ((2.0 * b) + (c - a) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t * t
                               + (3.0 * b - a - 3.0 * c + d) * t * t * t))
    line.append(pts[-1])
    rings = []
    for n, at in enumerate(line):
        along = (line[min(n + 1, len(line) - 1)] - line[max(n - 1, 0)]).normalized()
        one = along.cross(Vector((0.0, 1.0, 0.0))).normalized()
        two = along.cross(one)
        r = root * (1.0 - n / (len(line) - 1)) ** 0.8 + 0.006
        rings.append([m.bm.verts.new(at + (one * math.cos(math.tau * i / sides) + two * math.sin(math.tau * i / sides)) * r)
                      for i in range(sides)])
    m._skin_rings(rings, material)


def _head(body):
    k = body.k
    body.part("head")
    k.stub((0.0, -0.02, 5.6), (0.0, 0.08, 6.2), 0.2, 0.17, HIDE, sides=8)
    head = Vector((0.0, 0.1, 6.42))
    k.ball((0.42, 0.4, 0.42), head, HIDE, sides=12, bands=6)
    k.lump((0.24, 0.24, 0.17), head + Vector((0.0, 0.16, -0.3)), HIDE, rot=(14, 0, 0), sides=8)  # a long chin
    for s in (-1.0, 1.0):
        # round white eyes, and over them lids that droop outwards: it is tired, not angry
        k.stud(head + Vector((s * 0.175, 0.4, 0.02)), 0.125, 0.14, 0.035, EYE, sides=10)
        k.lump((0.18, 0.09, 0.055), head + Vector((s * 0.18, 0.39, 0.18)), HIDE, rot=(0, s * 16, 0), sides=7)
        # the horns: out, up and in at the tips
        root = head + Vector((s * 0.24, -0.04, 0.28))
        k.lump((0.17, 0.17, 0.12), root, HIDE, rot=(0, s * 38, 0), sides=8)
        _horn(body.m, [root, head + Vector((s * 0.55, -0.07, 0.52)), head + Vector((s * 0.74, -0.1, 0.9)),
                       head + Vector((s * 0.79, -0.11, 1.34)), head + Vector((s * 0.68, -0.08, 1.8))], 0.17, HIDE)


def _collar(body):
    """The ribbon wound three times round its neck, loose as a scarf."""
    for n, (z, radius, lean, start) in enumerate(((5.62, 0.66, 0.1, 0.0), (5.86, 0.53, -0.12, 2.2), (6.04, 0.4, 0.07, 4.1))):
        def path(v, z=z, radius=radius, lean=lean, start=start):
            a = start + v * math.tau * 1.04
            return Vector((radius * 1.08 * math.cos(a), 0.02 + radius * 0.92 * math.sin(a),
                           z + lean * math.cos(a - start) + 0.05 * math.sin(a * 3.0)))

        body.part("chest")
        _ribbon(body, path, 0.27, (0.0, 0.0, 1.0), ["chest"], 61 + n, ragged=False, rows=18)


def _arms(body):
    k = body.k
    for side, s in (("r", 1.0), ("l", -1.0)):
        shoulder, elbow, hand = SHOULDER[side], ELBOW[side], HAND[side]
        body.part("chest")
        k.rock((0.5, 0.52, 0.42), shoulder + Vector((-s * 0.1, 0.0, 0.04)), COAT, seed=3 + int(s), cuts=5,
               rot=(0, s * 24, 0), rough=0.04)
        body.part("arm_" + side)
        k.stub(shoulder, elbow, 0.3, 0.24, COAT, sides=8)
        k.lump((0.25, 0.25, 0.25), elbow, COAT, sides=8)
        body.part("fore_" + side)
        k.stub(elbow, hand.lerp(elbow, 0.28), 0.24, 0.29, COAT, sides=8, bulge=1.05)  # a wide sleeve
        k.stub(hand.lerp(elbow, 0.36), hand.lerp(elbow, 0.22), 0.32, 0.32, TRIM, sides=8, bulge=1.0)  # its cuff
        k.stub(hand.lerp(elbow, 0.3), hand, 0.14, 0.13, HIDE, sides=7)
        body.part("hand_" + side)
        k.lump((0.23, 0.22, 0.2), hand, HIDE, sides=8)
    # the fingers of the sword hand, closed round the grip
    hand = HAND["r"]
    across = BLADE.cross(Vector((0.0, 1.0, 0.0))).normalized()
    out = across.cross(BLADE).normalized()
    if out.y < 0.0:
        out = -out
    body.part("hand_r")
    for d in (-0.17, -0.02, 0.13):
        c = hand + BLADE * d
        k.tube([c - across * 0.19 + out * 0.04, c + out * 0.21, c + across * 0.18 + out * 0.03,
                c + across * 0.09 - out * 0.15], 0.066, HIDE, sides=5)
    # the pocket the other hand is pushed into
    body.part("chest")
    k.lump((0.36, 0.14, 0.11), HAND["l"] + Vector((0.08, 0.14, 0.14)), TRIM, rot=(0, -14, 6), sides=8)
    # the ribbon wound round the forearm of the sword arm
    elbow, hand = ELBOW["r"], HAND["r"]
    axis = (hand - elbow).normalized()
    one = axis.cross(Vector((0.0, 0.0, 1.0))).normalized()
    two = axis.cross(one).normalized()

    def wrap(v):
        a = v * math.tau * 2.6
        radius = 0.4 - 0.13 * v
        return elbow.lerp(hand, 0.14 + 0.8 * v) + (one * math.cos(a) + two * math.sin(a)) * radius

    body.part("fore_r")
    _ribbon(body, wrap, 0.2, axis, ["fore_r"], 71, ragged=False, rows=34, columns=3)
    loop = (Vector((0.82, 0.55, 3.95)), Vector((1.75, 0.62, 3.25)), ELBOW["r"].lerp(HAND["r"], 0.6) + Vector((0.0, 0.3, -0.12)))
    body.part("chest")
    _ribbon(body, lambda v: loop[0].lerp(loop[1], v).lerp(loop[1].lerp(loop[2], v), v), 0.27, (0.0, 0.3, 1.0),
            ["chest", "fore_r"], 72, ragged=False, rows=14)
    body.part("hang_0")
    _ribbon(body, lambda v: HANG_FROM + Vector((0.06 * math.sin(v * 5.0), 0.0, -HANG_LENGTH * v)), 0.4,
            (1.0, 0.25, 0.0), ["hang_%d" % j for j in range(HANG)], 73, twist=0.5)


def _sword(body):
    """A long blade, far longer than its arm: a worn grip, a short bent guard, a notched edge and a broken end."""
    k, m = body.k, body.m
    body.part("hand_r")
    hand = HAND["r"]
    d = BLADE
    across = d.cross(Vector((0.0, 1.0, 0.0))).normalized()  # the width of the blade
    flat = across.cross(d).normalized()  # through its thickness
    k.stub(hand - d * 0.62, hand + d * 0.42, 0.11, 0.11, LEATHER, sides=6, bulge=1.0)
    k.rock((0.17, 0.17, 0.17), hand - d * 0.74, IRON, seed=81, cuts=4, detail=1)
    guard = hand + d * 0.46
    for s in (-1.0, 1.0):
        k.horn([guard, guard + across * s * 0.42 - d * 0.02, guard + across * s * 0.68 + d * 0.2], 0.14, mat=IRON,
               sides=6)
    # the blade: stations along it (share of the length, half width below, half width above)
    stations = ((0.0, 0.25, 0.25), (0.08, 0.37, 0.37), (0.34, 0.31, 0.31), (0.4, 0.19, 0.31), (0.46, 0.32, 0.31),
                (0.68, 0.34, 0.33), (0.74, 0.33, 0.21), (0.8, 0.36, 0.34), (0.9, 0.38, 0.36), (0.96, 0.27, 0.34),
                (1.0, 0.06, 0.3))
    rings = []
    for t, low, high in stations:
        c = guard + d * (BLADE_LENGTH * t)
        ring = [c - across * low, c - across * low * 0.6 + flat * 0.085, c + flat * 0.1,
                c + across * high * 0.6 + flat * 0.085, c + across * high, c + across * high * 0.6 - flat * 0.085,
                c - flat * 0.1, c - across * low * 0.6 - flat * 0.085]
        rings.append([m.bm.verts.new(p) for p in ring])
    faces = []
    for a, b in zip(rings, rings[1:]):
        for i in range(8):
            face = m.bm.faces.new([a[i], a[(i + 1) % 8], b[(i + 1) % 8], b[i]])
            face.material_index = m._index(None, EDGE if i in (0, 3, 4, 7) else IRON)
            faces.append(face)
    for ring, reverse in ((rings[0], True), (rings[-1], False)):
        face = m.bm.faces.new(list(reversed(ring)) if reverse else ring)
        face.material_index = m._index(None, IRON)
        faces.append(face)
    for face in faces:
        face.smooth = False
    end = guard + d * BLADE_LENGTH
    k.horn([end + across * 0.16 - d * 0.1, end + across * 0.2 + d * 0.62], 0.13, mat=IRON)  # what is left of the point
    k.horn([end - across * 0.1 - d * 0.06, end - across * 0.06 + d * 0.22], 0.09, mat=IRON)
    # a crack up the middle that the storm shows through, on both faces
    for face in (-1.0, 1.0):
        line = [guard + d * (BLADE_LENGTH * t) + across * x + flat * (face * 0.11)
                for t, x in ((0.06, 0.02), (0.2, -0.07), (0.31, 0.05), (0.44, -0.02), (0.55, 0.11))]
        for a, b in zip(line, line[1:]):
            m.limb(a, b, 0.035, 0.028, mat=CRACK, segments=4)


def _legs(body):
    k = body.k
    for side in ("r", "l"):
        hip, knee, ankle = HIP[side], KNEE[side], ANKLE[side]
        body.part("thigh_" + side)
        s = 1.0 if side == "r" else -1.0
        k.stub(hip, knee, 0.34, 0.24, COAT, sides=8)
        k.rock((0.46, 0.46, 0.45), hip.lerp(knee, 0.62) + Vector((s * 0.03, 0.02, 0.0)), COAT, seed=95 + int(s),
               cuts=3, rough=0.06)  # baggy
        k.lump((0.3, 0.3, 0.12), knee + Vector((0.0, 0.0, -0.05)), TRIM, sides=9)  # tied under the knee
        body.part("shin_" + side)
        k.stub(knee, ankle, 0.19, 0.16, HIDE, sides=8)
        k.stub(ankle + Vector((0.0, 0.0, 0.16)), ankle + Vector((0.0, 0.03, -0.42)), 0.3, 0.31, LEATHER, sides=8)
        k.lump((0.34, 0.34, 0.09), ankle + Vector((0.0, 0.0, 0.18)), TRIM, rot=(6, 0, 0), sides=9)  # its turned top
        k.rock((0.33, 0.5, 0.25), ankle + Vector((0.0, 0.2, -0.5)), LEATHER, seed=91, cuts=5, rot=(-12, 0, 0))
        k.lump((0.34, 0.5, 0.09), ankle + Vector((0.0, 0.2, -0.72)), IRON, rot=(-12, 0, 0), sides=9)  # the sole
        for z, y in ((0.06, 0.29), (-0.2, 0.32)):  # straps across the instep
            k.tube([ankle + Vector((-0.3, y - 0.12, z)), ankle + Vector((0.0, y + 0.04, z)),
                    ankle + Vector((0.3, y - 0.12, z))], 0.045, TRIM, sides=4)


def _streamers(body):
    for i, (anchor, direction, length, width) in enumerate(STREAMS):
        d = direction.normalized()
        names = ["stream_%d_%d" % (i, j) for j in range(SEGMENTS)]
        body.part(names[0])
        _ribbon(body, lambda v, anchor=anchor, d=d, length=length: anchor + d * (length * v), width,
                (0.0, 0.0, 1.0), names, 101 + i, rows=16)
        body.part("chest")
        body.k.lump((0.2, 0.2, 0.14), anchor + d * 0.05, RIBBON, rot=(0, 20, i * 40), sides=7)  # the knot


def build(m):
    body = _Body(m)
    m.paint = mottle(1.3, 0.82, 1.4)
    _coat(body)
    body.part("hips")
    k = body.k
    rx, ry, cy = coat_at(3.5)
    for i in range(14):  # a broad belt
        a, b = math.tau * i / 14, math.tau * (i + 1) / 14
        k.stub((rx * 1.05 * math.cos(a), cy + ry * 1.05 * math.sin(a), 3.5),
               (rx * 1.05 * math.cos(b), cy + ry * 1.05 * math.sin(b), 3.5), 0.11, 0.11, LEATHER, sides=5, bulge=1.0)
    k.rock((0.2, 0.09, 0.17), (0.0, ry * 1.1, 3.5), IRON, seed=93, cuts=4, detail=1)
    _skirt(body, "skirt_r", math.radians(-40), math.radians(72), 2.92, 7)
    _skirt(body, "skirt_l", math.radians(108), math.radians(220), 2.86, 9)
    _skirt(body, "skirt_b", math.radians(215), math.radians(325), 1.95, 11)
    # the coat's collar, standing under the ribbons, and its closing edge
    body.part("chest")
    k.lump((0.62, 0.52, 0.17), (0.0, -0.02, 5.5), TRIM, sides=10)
    k.tube([(0.1, coat_at(z)[1] * 1.03 + coat_at(z)[2], z) for z in (5.2, 4.8, 4.3, 3.9)], 0.06, TRIM, sides=4)
    _head(body)
    _collar(body)
    _wound(body, 4.98, 0.34, 0.36, "wrap_0", 5, grow=1.14, start=0.4, sag=0.42)
    _wound(body, 4.2, -0.38, 0.34, "wrap_1", 6, grow=1.18, start=2.0, sag=0.34)
    _arms(body)
    _sword(body)
    _legs(body)
    _streamers(body)
    body.k.close()
