"""The Windborne, the boss of Storm Roost: something gaunt that hangs in the wind and never touches the ground. A long
beak-skull of dark horn sunk between crooked shoulders, two pale slits in it, one great horn and the stump of another;
torn layers of heavy cloth open over an empty ribcage; thin shins and hooked feet that point straight down; a long
notched sword held out from the body; and a ragged fan of rain-washed ribbons streaming in one wind.

Every vertex is tagged with one or two bones (the layers below), and BONES lists them: storm_windborne_anim.py poses
them. Blender space: front +Y, up +Z, the creature's right is +X. Built at 10 m to the tip of its horn, the claws of its
feet hanging 0.7 m over the ground.
"""

import math
import random

from mathutils import Vector

from army import Kit, mottle

HIDE = "windborne_hide"
RIB = "windborne_rib"
HORN = "windborne_horn"
HORN_MID = "windborne_horn_mid"
HORN_TIP = "windborne_horn_tip"
COAT = "windborne_coat"
COAT_PALE = "windborne_coat_pale"
TRIM = "windborne_trim"
LEATHER = "windborne_leather"
RIBBON = "windborne_ribbon"
MARK = "windborne_mark"
IRON = "windborne_iron"
EDGE = "windborne_edge"
EYE = "charge_windborne_eye"
CRACK = "charge_windborne_crack"

MATERIALS = {
    HIDE: ((0.026, 0.02, 0.026), 0.0),
    RIB: ((0.5, 0.42, 0.31), 0.0),
    HORN: ((0.07, 0.052, 0.048), 0.0),
    HORN_MID: ((0.22, 0.175, 0.14), 0.0),
    HORN_TIP: ((0.62, 0.54, 0.42), 0.02),
    COAT: ((0.055, 0.03, 0.025), 0.0),
    COAT_PALE: ((0.23, 0.14, 0.08), 0.0),
    TRIM: ((0.24, 0.165, 0.1), 0.0),
    LEATHER: ((0.062, 0.034, 0.022), 0.0),
    RIBBON: ((0.66, 0.5, 0.29), 0.03),
    MARK: ((0.19, 0.1, 0.055), 0.0),
    IRON: ((0.085, 0.066, 0.058), 0.0),
    EDGE: ((0.34, 0.29, 0.24), 0.0),
    EYE: ((1.0, 0.93, 0.74), 1.0),
    CRACK: ((0.22, 0.3, 0.5), 1.0),
}

# ---------------------------------------------------------------- the skeleton

STREAMERS = 9
SEGMENTS = 6
HANG = 4

# where the joints are at rest: the right shoulder rides higher than the left
HIPS = Vector((0.0, 0.0, 4.35))
CHEST = Vector((0.0, 0.0, 5.5))
NECK = Vector((0.0, 0.2, 6.9))
SHOULDER = {"r": Vector((1.6, -0.05, 7.3)), "l": Vector((-1.5, -0.05, 6.6))}
ELBOW = {"r": Vector((2.8, -0.15, 6.25)), "l": Vector((-2.3, -0.3, 5.25))}
HAND = {"r": Vector((3.5, 0.6, 5.35)), "l": Vector((-2.4, 0.45, 3.85))}
HIP = {"r": Vector((0.38, 0.0, 4.25)), "l": Vector((-0.38, 0.0, 4.25))}
KNEE = {"r": Vector((0.52, 0.36, 2.95)), "l": Vector((-0.5, 0.3, 2.95))}
ANKLE = {"r": Vector((0.48, -0.08, 1.72)), "l": Vector((-0.45, -0.1, 1.72))}
BELT = 4.35
# the sword, from the fist towards its broken end
BLADE = Vector((0.68, 0.14, -0.72)).normalized()
BLADE_LENGTH = 6.2
# the ribbon hanging from the sword hand
HANG_FROM = Vector((3.62, 0.72, 5.15))
HANG_LENGTH = 3.6


def _fan(across, height, length, width, rise, back=0.3):
    """A streamer: where it is tied on the back, the way it goes in a steady wind (to the creature's left, `rise`
    degrees up or down), its length and width."""
    a = math.radians(rise)
    way = Vector((-math.cos(a), -back * math.cos(a), math.sin(a))).normalized()
    return Vector((across, -0.75, height)), way, length, width


# The ragged fan, from the back and the shoulders: long and short, broad and narrow.
STREAMS = (
    _fan(-0.7, 7.15, 5.6, 0.82, 52, 0.26),
    _fan(0.5, 7.2, 8.4, 1.15, 33, 0.4),
    _fan(-1.0, 6.5, 6.2, 0.7, 20, 0.2),
    _fan(0.15, 6.3, 8.8, 1.2, 7, 0.34),
    _fan(-0.35, 5.8, 6.6, 0.85, -7, 0.22),
    _fan(0.6, 5.7, 7.8, 1.05, -19, 0.42),
    _fan(-0.6, 5.1, 5.6, 0.78, -33, 0.24),
    _fan(0.95, 6.8, 4.6, 0.62, 67, 0.46),
    _fan(0.3, 4.9, 4.8, 0.68, -46, 0.36),
)

BONES = ["hips", "chest", "head"] \
    + ["%s_%s" % (part, side) for side in ("r", "l") for part in ("arm", "fore", "hand", "thigh", "shin")] \
    + ["skirt_r", "skirt_l", "skirt_b"] \
    + ["wrap_0", "wrap_1"] \
    + ["hang_%d" % j for j in range(HANG)] \
    + ["stream_%d_%d" % (i, j) for i in range(STREAMERS) for j in range(SEGMENTS)]

# The frame the ribbons are wound on, from the shoulders to the hips: (z, half width, half depth, centre y).
COAT_PROFILE = ((7.25, 0.7, 0.55, 0.0), (6.8, 1.3, 0.78, -0.05), (6.2, 1.1, 0.82, 0.0), (5.5, 0.82, 0.7, 0.02),
                (4.7, 0.52, 0.46, 0.02), (4.35, 0.62, 0.52, 0.0), (3.9, 0.76, 0.6, -0.02))


def coat_at(z):
    """Half width, half depth and centre of the body at height z."""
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
        self.k = Kit(m, ao=0.55, ao_distance=0.5)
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
        along = 0.2
        while along < length - 0.2:
            middle = rng.uniform(0.38, 0.62) * wide_of
            for _ in range(rng.randint(1, 3)):  # a few close together, then a washed-out gap
                if along >= length - 0.2:
                    break
                angle = rng.uniform(-1.25, 1.25)
                long = rng.uniform(0.12, 0.3) * wide_of
                thick = rng.uniform(0.026, 0.046)
                bend = rng.uniform(-0.08, 0.08)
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
                along += rng.uniform(0.15, 0.24)
            along += rng.uniform(0.2, 0.8) / max(every / 3.4, 0.1)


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
        lifted.append(here + (here - there).normalized() * 0.014)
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


def _ribbon(body, path, width, side, names, seed, ragged=True, rows=None, columns=3, marks=3.4, twist=0.0):
    """A flat band `width` wide along `path` (a function of 0..1), lying across `side`, with worn marks in its middle.
    names: the chain of bones it bends along, or one bone."""
    m = body.m
    rng = random.Random(seed)
    rows = rows or 3 * len(names)
    # a torn end: deep notches, and no two alike
    jag = [rng.uniform(0.0, 0.14) if ragged else 0.0 for _ in range(columns + 1)]
    if ragged:
        jag[rng.randrange(1, columns)] += 0.2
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
        # broad past the knot, frayed narrower at the far end
        half = width * 0.5 * (min(0.55 + 2.4 * v, 1.0) * (1.0 - 0.3 * v * v) if ragged else 1.0)
        front.append([])
        back.append([])
        at.append(v)
        for i in range(columns + 1):
            u = -1.0 + 2.0 * i / columns
            pos = here + across * (u * half)
            if j == rows:
                pos -= along * jag[i] * len(names)
            front[j].append(m.bm.verts.new(pos + normal * 0.045))
            back[j].append(m.bm.verts.new(pos - normal * 0.045))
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


def _cloth(body, bone, top, bottom, out, material, seed, columns=5, rows=3, fold=0.14, tear=0.55, thick=0.07):
    """A panel of heavy torn cloth: it hangs from the line `top` to the line `bottom` (lists of points, left to right),
    bellying towards `out`, in a few big folds of flat planes, its hem in teeth and its edges thick and pale."""
    m = body.m
    rng = random.Random(seed)
    body.part(bone)

    def along(line, u):
        x = u * (len(line) - 1)
        i = min(int(x), len(line) - 2)
        return Vector(line[i]).lerp(Vector(line[i + 1]), x - i)

    out = Vector(out).normalized()
    grid = []
    teeth = [(-tear * rng.uniform(0.1, 0.4) if i % 2 else tear * rng.uniform(0.5, 1.0)) for i in range(columns + 1)]
    for j in range(rows + 1):
        v = j / rows
        grid.append([])
        for i in range(columns + 1):
            u = i / columns
            a, b = along(top, u), along(bottom, u)
            p = a.lerp(b, v)
            ridge = (1.0 if i % 2 else -1.0) * fold * min(v * 2.0, 1.0)
            p += out * (ridge + rng.uniform(-0.04, 0.04) * v)
            if 0 < i < columns:  # the folds wander: cloth, not planks
                p += (b - a).normalized() * rng.uniform(-0.16, 0.16) * min(v * 2.0, 1.0)
                p += (along(bottom, 1.0) - along(bottom, 0.0)) * rng.uniform(-0.3, 0.3) / columns * v
            if j == rows:
                p += (b - a).normalized() * teeth[i]
            grid[j].append(p)
    outer = [[m.bm.verts.new(p + out * thick * 0.5) for p in row] for row in grid]
    inner = [[m.bm.verts.new(p - out * thick * 0.5) for p in row] for row in grid]
    skin, edge = m._index(None, material), m._index(None, TRIM)
    faces = []
    for j in range(rows):
        for i in range(columns):
            corners = [(j, i), (j, i + 1), (j + 1, i + 1), (j + 1, i)]
            for sheet, order, sign in ((outer, corners, 1.0), (inner, corners[::-1], -1.0)):
                face = m.bm.faces.new([sheet[a][b] for a, b in order])
                face.normal_update()
                if face.normal.dot(out) * sign < 0.0:
                    face.normal_flip()
                face.material_index = skin
                faces.append(face)
    rim = [(0, i) for i in range(columns)] + [(j, columns) for j in range(rows)] \
        + [(rows, i) for i in range(columns, 0, -1)] + [(j, 0) for j in range(rows, 0, -1)]
    middle = sum((v.co for row in outer for v in row), Vector()) / ((rows + 1) * (columns + 1))
    for index, (j, i) in enumerate(rim):
        b, c = rim[(index + 1) % len(rim)]
        face = m.bm.faces.new([inner[j][i], inner[b][c], outer[b][c], outer[j][i]])
        face.normal_update()
        if face.normal.dot(face.calc_center_median() - middle) < 0.0:
            face.normal_flip()
        face.material_index = edge
        faces.append(face)
    for face in faces:
        face.smooth = False


def _wound(body, centre_z, tilt, width, bone, seed, grow=1.07, sweep=0.0, turns=1.0, start=0.0, sag=0.0):
    """A ribbon wound round the body on a slant: its middle at centre_z, rising `tilt` to one side."""

    def path(v):
        a = start + v * math.tau * turns
        droop = max(math.sin(a), 0.0) ** 2  # it hangs down in front
        z = centre_z + tilt * math.cos(a) + sweep * (v - 0.5) - sag * droop
        rx, ry, cy = coat_at(z + sag * droop * 0.6)
        out = grow + 0.22 * sag * droop + 0.035 * math.sin(a * 5.0 + seed)
        return Vector((rx * out * math.cos(a), cy + ry * out * math.sin(a), z))

    body.part(bone)
    _ribbon(body, path, width, (0.0, 0.0, 1.0), [bone], seed, ragged=False, rows=int(18 * turns))


def _curve(points, steps):
    """A smooth line through `points`, `steps` to each stretch."""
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
    return line


def _horn(m, points, root, materials, sides=6, steps=3, end=0.012, knobs=0.0, ragged=0.0, seed=0):
    """A horn or claw through `points`, `root` thick at the start and `end` at its end, coloured along its length by
    `materials` (equal shares). knobs: growth rings; ragged: it is broken off, its end torn into splinters."""
    rng = random.Random(seed)
    line = _curve(points, steps)
    rings = []
    for n, at in enumerate(line):
        along = (line[min(n + 1, len(line) - 1)] - line[max(n - 1, 0)]).normalized()
        one = along.cross(Vector((0.0, 1.0, 0.0))).normalized()
        two = along.cross(one)
        t = n / (len(line) - 1)
        r = end + (root - end) * (1.0 - t) ** 0.8
        if knobs and n % 2 == 1 and t < 0.7:
            r *= 1.0 + knobs
        ring = []
        for i in range(sides):
            p = at + (one * math.cos(math.tau * i / sides) + two * math.sin(math.tau * i / sides)) * r
            if n == len(line) - 1 and ragged:
                p += along * ((ragged if i % 2 else -ragged * 0.3) * rng.uniform(0.6, 1.3))
            ring.append(m.bm.verts.new(p))
        rings.append(ring)
    faces = []
    last = len(rings) - 1
    for n, (low, high) in enumerate(zip(rings, rings[1:])):
        mat = m._index(None, materials[min(int(n / last * len(materials)), len(materials) - 1)])
        for i in range(sides):
            face = m.bm.faces.new([low[i], low[(i + 1) % sides], high[(i + 1) % sides], high[i]])
            face.material_index = mat
            faces.append(face)
    for ring, mat, turned in ((rings[0], materials[0], True), (rings[-1], materials[-1], False)):
        face = m.bm.faces.new(list(reversed(ring)) if turned else list(ring))
        face.material_index = m._index(None, mat)
        faces.append(face)
    for face in faces:
        face.smooth = False


# The skull and beak along their own line, from the back of the head to the hooked tip: (how far, half width, up to the
# ridge, down to the jaw, how far the line has dropped).
SKULL = ((-0.55, 0.16, 0.2, 0.18, 0.0), (-0.3, 0.5, 0.5, 0.34, 0.0), (0.1, 0.6, 0.52, 0.42, 0.0),
         (0.5, 0.45, 0.4, 0.36, 0.0), (0.95, 0.27, 0.32, 0.25, 0.02), (1.45, 0.18, 0.25, 0.14, 0.1),
         (1.85, 0.1, 0.17, 0.06, 0.26), (2.08, 0.015, 0.05, 0.02, 0.52))
HEAD_AT = Vector((0.0, 0.92, 7.68))
HEAD_DOWN = math.radians(50.0)
HEAD_SIZE = 1.28


def _skull_at(t, corner):
    """A point of the skull `t` along its line: corner 0 is the ridge, then round the right side to the jaw and back."""
    ahead = Vector((0.0, math.cos(HEAD_DOWN), -math.sin(HEAD_DOWN)))
    up = Vector((0.0, math.sin(HEAD_DOWN), math.cos(HEAD_DOWN)))
    for a, b in zip(SKULL, SKULL[1:]):
        if t <= b[0]:
            break
    f = min(max((t - a[0]) / (b[0] - a[0]), 0.0), 1.0)
    wide, high, low, drop = (a[i] + (b[i] - a[i]) * f for i in (1, 2, 3, 4))
    section = ((0.0, 1.0), (0.62, 0.6), (1.0, 0.05), (0.66, -0.75), (0.0, -1.0), (-0.66, -0.75), (-1.0, 0.05),
               (-0.62, 0.6))
    x, z = section[corner % 8]
    return HEAD_AT + (ahead * t - up * drop + Vector((x * wide, 0.0, 0.0)) + up * (z * (high if z > 0 else low))) \
        * HEAD_SIZE


def _head(body):
    k, m = body.k, body.m
    body.part("head")
    k.stub((0.0, -0.1, 6.6), (0.0, 0.75, 7.5), 0.34, 0.24, HIDE, sides=6)
    rings = [[m.bm.verts.new(_skull_at(s[0], c)) for c in range(8)] for s in SKULL]
    faces = []
    for n, (low, high) in enumerate(zip(rings, rings[1:])):
        for i in range(8):
            face = m.bm.faces.new([low[i], high[i], high[(i + 1) % 8], low[(i + 1) % 8]])
            face.material_index = m._index(None, HORN if n < 3 else HORN_MID if n < 5 else HORN_TIP)
            faces.append(face)
    for ring, turned in ((rings[0], False), (rings[-1], True)):
        face = m.bm.faces.new(list(reversed(ring)) if turned else list(ring))
        face.material_index = m._index(None, HORN)
        faces.append(face)
    for face in faces:
        face.smooth = False
    for s in (-1.0, 1.0):
        # two pale slits, high at the outer corner and low towards the beak, under a ridge of brow
        side = 1 if s > 0 else 7

        def on(t, share, lift, s=s, side=side):
            high, low = _skull_at(t, side), _skull_at(t, side + int(s))
            p = high.lerp(low, share)
            return p + Vector((s * 0.55, 0.45, 0.6)).normalized() * lift

        slit = [on(-0.12, 0.3, 0.05), on(0.3, 0.42, 0.085), on(0.78, 0.95, 0.05), on(0.26, 0.98, 0.075)]
        if s < 0:
            slit.reverse()
        verts = [m.bm.verts.new(p) for p in slit]
        face = m.bm.faces.new(verts)
        face.material_index = m._index(None, EYE)
        face.smooth = False
        _horn(m, [on(-0.3, 0.0, 0.08), on(0.15, 0.04, 0.2), on(0.55, 0.3, 0.14), on(0.95, 0.75, 0.03)], 0.17, (HIDE,),
              sides=5, steps=2)
    # the line where the beak closes
    for s, side in ((1.0, 3), (-1.0, 5)):
        k.tube([_skull_at(t, side) + Vector((s * 0.02, 0.0, 0.0)) for t in (0.3, 0.8, 1.3, 1.75)], 0.045, HIDE,
               sides=4)
    # small spurs round the back of the skull
    for x, z, lean in ((-0.45, 0.2, -0.5), (0.5, 0.22, 0.55), (-0.2, 0.42, -0.2), (0.18, 0.44, 0.25)):
        root = HEAD_AT + Vector((x, -0.3, z))
        _horn(m, [root, root + Vector((lean * 0.5, -0.35, 0.2)), root + Vector((lean * 0.8, -0.72, 0.22))], 0.14,
              (HORN, HORN, HORN_MID), sides=5, steps=1)
    # one great horn, sweeping out and up, and on the sword side the stump of the other
    _horn(m, [HEAD_AT + Vector((-0.42, -0.2, 0.3)), (-1.35, 0.55, 8.3), (-2.25, 0.35, 8.75), (-2.65, 0.25, 9.5),
              (-2.4, 0.3, 10.15), (-1.75, 0.45, 10.5)], 0.46,
          (HORN, HORN, HORN_MID, HORN_MID, HORN_TIP, HORN_TIP), sides=7, steps=2, knobs=0.16)
    _horn(m, [HEAD_AT + Vector((0.42, -0.2, 0.3)), (1.35, 0.55, 8.28), (2.05, 0.45, 8.6), (2.4, 0.4, 9.05)], 0.48,
          (HORN, HORN_MID, HORN_MID), sides=7, steps=2, end=0.3, knobs=0.16, ragged=0.26, seed=5)


def _collar(body):
    """The ribbon wound twice round its neck, behind the head."""
    for n, (z, radius, lean, start) in enumerate(((6.95, 0.86, 0.14, 0.0), (7.3, 0.64, -0.16, 2.6))):
        def path(v, z=z, radius=radius, lean=lean, start=start):
            a = start + v * math.tau * 1.04
            return Vector((radius * 1.08 * math.cos(a), -0.05 + radius * 0.95 * math.sin(a),
                           z + lean * math.cos(a - start) - 0.16 * max(math.sin(a), 0.0) + 0.05 * math.sin(a * 3.0)))

        body.part("chest")
        _ribbon(body, path, 0.34, (0.0, 0.0, 1.0), ["chest"], 61 + n, ragged=False, rows=16)


def _ribs(body):
    """The hollow of its chest: a knotted spine, bare ribs round nothing, and dark cloth far behind."""
    k = body.k
    body.part("chest")
    for i, z in enumerate((4.75, 5.15, 5.55, 5.95, 6.35, 6.75)):
        k.rock((0.2, 0.22, 0.2), (0.0, -0.24, z), RIB, seed=20 + i, cuts=5, rough=0.08, detail=1)
    k.stub((0.0, -0.32, 4.5), (0.0, -0.3, 6.9), 0.14, 0.17, HIDE, sides=6, bulge=1.0)
    for z, wide, deep in ((6.55, 0.98, 0.66), (6.12, 0.94, 0.7), (5.7, 0.8, 0.64), (5.3, 0.62, 0.52)):
        for s in (-1.0, 1.0):
            k.horn([(s * 0.12, -0.3, z + 0.16), (s * wide * 0.84, -0.14, z + 0.14), (s * wide, deep * 0.45, z),
                    (s * wide * 0.66, deep * 0.94, z - 0.18), (s * 0.13, deep, z - 0.24)], 0.16, mat=RIB, sides=5)
    # shoulder bones and the crooked yoke between them
    for side in ("r", "l"):
        k.stub((0.0, -0.2, 6.75), SHOULDER[side], 0.24, 0.2, HIDE, sides=6)
    # what is left of the hips
    body.part("hips")
    k.rock((0.56, 0.4, 0.32), (0.0, -0.02, 4.28), HIDE, seed=31, cuts=4, rough=0.08)
    k.stub((0.0, -0.28, 4.3), (0.0, -0.3, 4.85), 0.18, 0.14, HIDE, sides=6)


def _clothes(body):
    # behind: from the yoke down the back, and on in long tails below the belt
    _cloth(body, "chest", [(-1.6, -0.55, 6.9), (-0.6, -0.72, 7.25), (0.6, -0.72, 7.35), (1.7, -0.5, 7.5)],
           [(-0.85, -0.72, 4.75), (0.0, -0.78, 4.6), (0.9, -0.72, 4.75)], (0.0, -1.0, 0.0), COAT, 7, columns=5,
           fold=0.16, tear=0.4)
    _cloth(body, "skirt_b", [(-0.8, -0.66, 4.8), (0.0, -0.74, 4.75), (0.85, -0.66, 4.8)],
           [(-1.45, -0.98, 3.0), (0.0, -1.12, 2.35), (1.35, -0.94, 3.15)], (0.0, -1.0, 0.1), COAT, 8, columns=6,
           rows=3, fold=0.18, tear=0.8)
    # the open front: a lapel down each side of the hollow
    _cloth(body, "chest", [(-1.6, 0.35, 6.85), (-1.08, 0.7, 7.0)], [(-1.05, 0.55, 4.6), (-0.6, 0.66, 4.55)],
           (-0.25, 1.0, 0.0), COAT_PALE, 9, columns=3, fold=0.1, tear=0.55)
    _cloth(body, "chest", [(1.15, 0.68, 7.3), (1.75, 0.3, 7.25)], [(0.7, 0.66, 4.5), (1.15, 0.5, 4.75)],
           (0.25, 1.0, 0.0), COAT_PALE, 10, columns=3, fold=0.1, tear=0.7)
    # over the shoulders, two layers, the right one higher and larger
    _cloth(body, "chest", [(0.45, -0.15, 7.6), (1.35, -0.1, 8.02), (2.0, -0.1, 7.75)],
           [(0.62, 1.02, 6.5), (1.7, 1.0, 6.75), (2.6, 0.55, 6.55)], (0.3, 0.6, 0.75), COAT, 11, columns=4, rows=2,
           fold=0.14, tear=0.5, thick=0.1)
    _cloth(body, "chest", [(0.45, -0.2, 7.6), (1.35, -0.2, 8.02), (2.0, -0.2, 7.75)],
           [(0.5, -1.05, 6.05), (1.75, -1.1, 6.35), (2.65, -0.65, 6.3)], (0.3, -0.6, 0.75), COAT, 12, columns=4,
           rows=2, fold=0.14, tear=0.55, thick=0.1)
    _cloth(body, "chest", [(-0.45, -0.15, 7.35), (-1.2, -0.1, 7.35), (-1.9, -0.1, 6.95)],
           [(-0.6, 0.95, 6.35), (-1.55, 0.92, 6.1), (-2.3, 0.45, 5.95)], (-0.3, 0.6, 0.75), COAT, 13, columns=4,
           rows=2, fold=0.12, tear=0.5, thick=0.1)
    _cloth(body, "chest", [(-0.45, -0.2, 7.35), (-1.2, -0.2, 7.35), (-1.9, -0.2, 6.95)],
           [(-0.5, -1.02, 6.0), (-1.55, -1.02, 5.8), (-2.35, -0.6, 5.85)], (-0.3, -0.6, 0.75), COAT, 14, columns=4,
           rows=2, fold=0.12, tear=0.5, thick=0.1)
    _cloth(body, "chest", [(1.0, 0.3, 7.95), (1.85, 0.2, 7.95)], [(1.2, 1.1, 6.98), (2.35, 0.82, 7.0)],
           (0.3, 0.7, 0.65), COAT_PALE, 15, columns=3, rows=1, fold=0.08, tear=0.45, thick=0.12)
    # below the belt: long rags at the sides, open in front so that the thin legs hang clear
    _cloth(body, "skirt_r", [(0.3, 0.6, 4.45), (0.75, 0.3, 4.5), (0.7, -0.5, 4.5)],
           [(0.8, 0.9, 3.55), (1.6, 0.4, 2.95), (1.3, -0.8, 3.3)], (1.0, 0.25, 0.1), COAT, 16, columns=5,
           fold=0.14, tear=0.75)
    _cloth(body, "skirt_l", [(-0.7, -0.5, 4.5), (-0.75, 0.3, 4.5), (-0.3, 0.6, 4.45)],
           [(-1.25, -0.8, 2.9), (-1.55, 0.4, 3.4), (-0.85, 0.9, 3.2)], (-1.0, 0.25, 0.1), COAT, 17, columns=5,
           fold=0.14, tear=0.75)
    _cloth(body, "skirt_r", [(0.5, 0.64, 4.45), (0.92, 0.1, 4.45)], [(0.95, 0.95, 3.9), (1.55, 0.15, 3.65)],
           (1.0, 0.6, 0.15), COAT_PALE, 18, columns=3, rows=2, fold=0.08, tear=0.5)
    _cloth(body, "skirt_l", [(-0.92, 0.1, 4.45), (-0.5, 0.64, 4.45)], [(-1.55, 0.15, 3.5), (-1.0, 0.95, 3.8)],
           (-1.0, 0.6, 0.15), COAT_PALE, 19, columns=3, rows=2, fold=0.08, tear=0.55)


def _quills(body):
    """Stiff old feathers standing out of the shoulders: it roosts."""
    body.part("chest")
    for i, (at, tip, root) in enumerate((((2.0, -0.35, 7.7), (3.3, -0.9, 8.55), 0.2),
                                         ((1.55, -0.5, 7.85), (2.35, -1.45, 8.95), 0.19),
                                         ((1.15, -0.75, 7.6), (1.6, -1.85, 8.3), 0.16),
                                         ((-1.85, -0.35, 6.95), (-3.0, -0.85, 7.35), 0.18),
                                         ((-1.4, -0.55, 7.2), (-2.05, -1.5, 8.0), 0.17))):
        a, b = Vector(at), Vector(tip)
        mid = a.lerp(b, 0.5) + Vector((0.0, 0.0, 0.22))
        _horn(body.m, [a, mid, b], root, (HORN, HORN, HORN_MID, HORN_TIP), sides=4, steps=2, seed=i)


def _arms(body):
    k, m = body.k, body.m
    for side, s in (("r", 1.0), ("l", -1.0)):
        shoulder, elbow, hand = SHOULDER[side], ELBOW[side], HAND[side]
        body.part("chest")
        k.rock((0.48, 0.5, 0.4), shoulder, HIDE, seed=3 + int(s), cuts=6, rot=(0, s * 24, 0), rough=0.07)
        body.part("arm_" + side)
        k.stub(shoulder, elbow, 0.27, 0.17, HIDE, sides=6)
        k.rock((0.26, 0.26, 0.26), elbow, HIDE, seed=40 + int(s), cuts=5, rough=0.08, detail=1)
        _horn(m, [elbow, elbow + Vector((s * 0.25, -0.45, -0.05)), elbow + Vector((s * 0.3, -0.85, 0.12))], 0.13,
              (HIDE, HORN_MID, HORN_TIP), sides=4, steps=1)
        # a torn sleeve to the elbow
        d = elbow - shoulder
        out = Vector((s * 0.4, 1.0, 0.0))
        _cloth(body, "arm_" + side, [shoulder + Vector((-s * 0.1, 0.34, 0.22)), shoulder + Vector((s * 0.34, 0.2, 0.2))],
               [shoulder + d * 0.8 + Vector((-s * 0.34, 0.3, -0.15)), shoulder + d * 0.9 + Vector((s * 0.3, 0.2, 0.1))],
               out, COAT_PALE if s > 0 else COAT, 45 + int(s), columns=3, rows=2, fold=0.07, tear=0.45)
        body.part("fore_" + side)
        k.stub(elbow, hand, 0.19, 0.14, HIDE, sides=6)
        # rags hanging from the forearm
        _cloth(body, "fore_" + side, [elbow.lerp(hand, 0.05), elbow.lerp(hand, 0.6)],
               [elbow.lerp(hand, 0.1) + Vector((0.0, -0.05, -1.15)), elbow.lerp(hand, 0.5) + Vector((0.0, -0.05, -0.8))],
               (0.0, 1.0, 0.0), COAT, 55 + int(s), columns=3, rows=2, fold=0.08, tear=0.55, thick=0.08)
        body.part("hand_" + side)
        k.rock((0.24, 0.23, 0.21), hand, HIDE, seed=60 + int(s), cuts=5, rough=0.07, detail=1)
    # the claws of the sword hand, closed round the grip
    hand = HAND["r"]
    across = BLADE.cross(Vector((0.0, 1.0, 0.0))).normalized()
    out = across.cross(BLADE).normalized()
    if out.y < 0.0:
        out = -out
    body.part("hand_r")
    for d in (-0.2, 0.02, 0.24):
        c = hand + BLADE * d
        _horn(m, [c - across * 0.22 + out * 0.05, c + out * 0.28, c + across * 0.27 + out * 0.04,
                  c + across * 0.13 - out * 0.24], 0.1, (HIDE, HIDE, HORN_MID, HORN_TIP), sides=4, steps=1)
    # the other hangs open, long hooked fingers
    hand = HAND["l"]
    body.part("hand_l")
    for x, y, long in ((-0.2, 0.05, 0.9), (0.02, 0.16, 1.05), (0.22, 0.05, 0.85), (0.16, -0.2, 0.6)):
        root = hand + Vector((x * 0.8, y, -0.1))
        _horn(m, [root, root + Vector((x * 0.9, 0.16 + y, -long * 0.5)), root + Vector((x * 0.7, 0.36 + y, -long))],
              0.11, (HIDE, HIDE, HORN_MID, HORN_TIP), sides=4, steps=2)
    # the ribbon wound round the forearm of the sword arm, and a loop of it swinging back to the body
    elbow, hand = ELBOW["r"], HAND["r"]
    axis = (hand - elbow).normalized()
    one = axis.cross(Vector((0.0, 0.0, 1.0))).normalized()
    two = axis.cross(one).normalized()

    def wrap(v):
        a = v * math.tau * 2.4
        radius = 0.34 - 0.1 * v
        return elbow.lerp(hand, 0.14 + 0.8 * v) + (one * math.cos(a) + two * math.sin(a)) * radius

    body.part("fore_r")
    _ribbon(body, wrap, 0.22, axis, ["fore_r"], 71, ragged=False, rows=28, columns=2)
    loop = (Vector((0.95, 0.85, 4.75)), Vector((2.3, 0.85, 3.9)), ELBOW["r"].lerp(HAND["r"], 0.6) + Vector((0.0, 0.3, -0.2)))
    body.part("chest")
    _ribbon(body, lambda v: loop[0].lerp(loop[1], v).lerp(loop[1].lerp(loop[2], v), v), 0.36, (0.0, 0.3, 1.0),
            ["chest", "fore_r"], 72, ragged=False, rows=12)
    body.part("hang_0")
    _ribbon(body, lambda v: HANG_FROM + Vector((0.08 * math.sin(v * 5.0), 0.0, -HANG_LENGTH * v)), 0.5,
            (1.0, 0.25, 0.0), ["hang_%d" % j for j in range(HANG)], 73, twist=0.5)


def _sword(body):
    """A long blade, longer than its arm: a worn grip, a short bent guard, a notched edge and a broken end."""
    k, m = body.k, body.m
    body.part("hand_r")
    hand = HAND["r"]
    d = BLADE
    across = d.cross(Vector((0.0, 1.0, 0.0))).normalized()  # the width of the blade
    flat = across.cross(d).normalized()  # through its thickness
    k.stub(hand - d * 0.75, hand + d * 0.46, 0.12, 0.12, LEATHER, sides=6, bulge=1.0)
    k.rock((0.2, 0.2, 0.2), hand - d * 0.9, IRON, seed=81, cuts=4, detail=1)
    guard = hand + d * 0.5
    for s in (-1.0, 1.0):
        k.horn([guard, guard + across * s * 0.5 - d * 0.04, guard + across * s * 0.8 + d * 0.28], 0.16, mat=IRON,
               sides=6)
    # the blade: stations along it (share of the length, half width below, half width above), with bites out of both edges
    stations = ((0.0, 0.26, 0.26), (0.08, 0.42, 0.42), (0.3, 0.37, 0.37), (0.34, 0.17, 0.38), (0.4, 0.4, 0.37),
                (0.58, 0.4, 0.4), (0.62, 0.42, 0.14), (0.68, 0.38, 0.42), (0.8, 0.44, 0.44), (0.83, 0.2, 0.44),
                (0.88, 0.48, 0.46), (0.95, 0.3, 0.42), (1.0, 0.06, 0.36))
    rings = []
    for t, low, high in stations:
        c = guard + d * (BLADE_LENGTH * t)
        ring = [c - across * low, c - across * low * 0.6 + flat * 0.095, c + flat * 0.11,
                c + across * high * 0.6 + flat * 0.095, c + across * high, c + across * high * 0.6 - flat * 0.095,
                c - flat * 0.11, c - across * low * 0.6 - flat * 0.095]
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
    k.horn([end + across * 0.2 - d * 0.12, end + across * 0.26 + d * 0.72], 0.16, mat=EDGE)  # what is left of the point
    k.horn([end - across * 0.1 - d * 0.08, end - across * 0.06 + d * 0.26], 0.1, mat=IRON)
    # a crack up the middle that the storm shows through, on both faces
    for face in (-1.0, 1.0):
        line = [guard + d * (BLADE_LENGTH * t) + across * x + flat * (face * 0.12)
                for t, x in ((0.06, 0.02), (0.2, -0.08), (0.31, 0.06), (0.44, -0.03), (0.56, 0.12), (0.7, 0.0))]
        for a, b in zip(line, line[1:]):
            m.limb(a, b, 0.045, 0.036, mat=CRACK, segments=4)


def _legs(body):
    k, m = body.k, body.m
    for side, s in (("r", 1.0), ("l", -1.0)):
        hip, knee, ankle = HIP[side], KNEE[side], ANKLE[side]
        body.part("thigh_" + side)
        k.stub(hip, knee, 0.26, 0.16, HIDE, sides=6)
        _cloth(body, "thigh_" + side, [hip + Vector((-0.26, 0.24, 0.0)), hip + Vector((0.26, 0.24, 0.0))],
               [knee + Vector((-0.24, 0.12, 0.42)), knee + Vector((0.24, 0.12, 0.5))], (0.0, 1.0, 0.25),
               COAT, 90 + int(s), columns=3, rows=2, fold=0.06, tear=0.4, thick=0.08)
        body.part("shin_" + side)
        k.rock((0.24, 0.27, 0.24), knee, HIDE, seed=95 + int(s), cuts=5, rough=0.08, detail=1)
        _horn(m, [knee + Vector((0.0, 0.1, 0.0)), knee + Vector((s * 0.06, 0.46, 0.12)),
                  knee + Vector((s * 0.08, 0.6, 0.42))], 0.11, (HIDE, HORN_MID, HORN_TIP), sides=4, steps=1)
        k.stub(knee, ankle, 0.16, 0.11, HIDE, sides=6)
        for share, thick in ((0.55, 0.19), (0.72, 0.17)):  # bindings round the shin
            at = knee.lerp(ankle, share)
            k.lump((thick, thick, 0.1), at, TRIM, rot=(-18, s * 6, 0), sides=7)
        k.rock((0.18, 0.2, 0.19), ankle, HIDE, seed=97, cuts=4, rough=0.08, detail=1)
        foot = ankle + Vector((0.0, 0.14, -0.42))
        k.stub(ankle, foot, 0.14, 0.13, RIB, sides=6)
        # three claws hooked down and in, and a spur behind: nothing that could stand
        for x, y, long in ((-0.22, 0.14, 0.62), (0.0, 0.22, 0.76), (0.22, 0.14, 0.6)):
            _horn(m, [foot, foot + Vector((x, y + 0.06, -long * 0.55)), foot + Vector((x * 0.75, y - 0.1, -long))],
                  0.12, (RIB, RIB, HORN_TIP), sides=4, steps=2)
        _horn(m, [ankle + Vector((0.0, -0.08, 0.0)), ankle + Vector((0.0, -0.4, -0.12)),
                  ankle + Vector((0.0, -0.46, -0.46))], 0.09, (RIB, HORN_TIP), sides=4, steps=1)


def _streamers(body):
    for i, (anchor, direction, length, width) in enumerate(STREAMS):
        d = direction.normalized()
        names = ["stream_%d_%d" % (i, j) for j in range(SEGMENTS)]
        body.part(names[0])
        _ribbon(body, lambda v, anchor=anchor, d=d, length=length: anchor + d * (length * v), width,
                (0.0, 0.0, 1.0), names, 101 + i, rows=13, columns=3, marks=2.6)
        body.part("chest")
        body.k.lump((0.24, 0.22, 0.16), anchor + d * 0.05, RIBBON, rot=(0, 20, i * 40), sides=6)  # the knot


def build(m):
    body = _Body(m)
    m.paint = mottle(1.1, 0.8, 1.6)
    _ribs(body)
    _clothes(body)
    _quills(body)
    _head(body)
    _collar(body)
    _wound(body, 4.55, 0.2, 0.34, "wrap_0", 5, grow=1.3, start=0.4, sag=0.2)
    _wound(body, 5.05, 0.62, 0.34, "wrap_1", 6, grow=1.34, start=0.5, sag=0.2)
    _arms(body)
    _sword(body)
    _legs(body)
    _streamers(body)
    body.k.close()
