"""Builds the structures a player walks up to and deals with: the three altars, the terminal, the exchanger and the
stone of records. They stand 6 to 9 metres tall, and no two share an outline or a material, so that each is known from across the map:

    altar_blood      a ribcage closing over a bowl of teeth        bone              a drop
    altar_chance     a thin column with reels, a claw on top       brass             a die
    altar_challenge  a broad gate with horns, swords before it     forged iron       crossed swords
    terminal         a stall under a striped awning                wood and cloth    a hand of cards
    exchanger        a sphere of two crossed rings over wheels     green bronze      two arrows
    record_stone     a statue bent over a book                     weathered stone   none, and no light at all

The surfaces "body", "plate", "iron", "neon" and "weeds" are those of the ancients' containers (build_map_objects.py);
"wood", "cloth" and "steel" are coloured by MapObjectDef.paints. The sign over each is a mesh
node of its own called "emblem" (src/client/map_object_view.gd turns it to the camera and puts it out with the light).

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/build_structures.py -- --out mods/core/models [--only altar_blood,terminal]

The solid boxes are not taken from here: they are `body_size` in mods/core (altars.gd, trade.gd, journal.gd).
"""

import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import build_models as bm  # noqa: E402
import build_map_objects as objects  # noqa: E402

NEON = bm.NEON
# Coloured by the game; these are for a look at the file alone.
bm.MATERIALS.update({"wood": ((0.3, 0.2, 0.13), 0.0), "cloth": ((0.5, 0.45, 0.36), 0.0)})
## The foundation reaches this deep, so that no corner hangs over a slope.
DEEP = -1.0


class Structure(objects.Prop):
    def __init__(self, name):
        super().__init__(name)
        self.ao_distance = 0.6
        self.placed = self.bm.verts.layers.int.new("placed")

    def begin(self):
        """What is added from here on is what `move` moves. (Bmesh keeps no order of its vertices.)"""
        for v in self.bm.verts:
            v[self.placed] = 1

    def move(self, matrix):
        for v in self.bm.verts:
            if v[self.placed] == 0:
                v.co = matrix @ v.co

    def path(self, points, radii, mat, segments=5):
        """A bent horn through the points, each joint overlapping the next."""
        for k in range(len(points) - 1):
            a, b = Vector(points[k]), Vector(points[k + 1])
            reach = (b - a).normalized() * radii[k + 1] * 0.45
            self.limb(a, b + (reach if k < len(points) - 2 else Vector()), radii[k], radii[k + 1], mat=mat, segments=segments)

    def sheet(self, outline, y0, y1, mat):
        """A convex outline [(x, z), ...], counter-clockwise seen from -Y, drawn out along Y."""
        self._skin_rings([[self.bm.verts.new((x, y, z)) for x, z in outline] for y in (y1, y0)], mat)

    def loft(self, rings, mat, flip=False):
        """A carved, rounded form through closed rings of points: no worn edges."""
        made = [[self.bm.verts.new(p) for p in ring] for ring in rings]
        n = len(made[0])
        faces = [list(reversed(made[0])), made[-1]]
        for low, high in zip(made, made[1:]):
            faces += [[low[k], low[(k + 1) % n], high[(k + 1) % n], high[k]] for k in range(n)]
        for f in faces:
            self.bm.faces.new(reversed(f) if flip else f)
        bm.Model._tag(self, [v for ring in made for v in ring], mat)

    def tube(self, points, radii, mat, sides=8, steps=5):
        """A smooth round horn, bone or ring segment: a curve through the points (Catmull-Rom)."""
        pts = [Vector(q) for q in points]
        line = []
        for k in range(len(pts) - 1):
            a, b, c, d = pts[max(k - 1, 0)], pts[k], pts[k + 1], pts[min(k + 2, len(pts) - 1)]
            for n in range(steps + (k == len(pts) - 2)):
                t = n / steps
                at = 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)
                line.append((at, radii[k] + (radii[k + 1] - radii[k]) * t))
        rings, side = [], None
        for n, (at, rad) in enumerate(line):
            way = (line[min(n + 1, len(line) - 1)][0] - line[max(n - 1, 0)][0]).normalized()
            side = way.orthogonal().normalized() if side is None else (side - way * side.dot(way)).normalized()
            other = way.cross(side)
            rings.append([tuple(at + (side * math.cos(math.tau * k / sides) + other * math.sin(math.tau * k / sides)) * rad) for k in range(sides)])
        self.loft(rings, mat)

    def lathe_at(self, at, profile, mat, segments=8):
        """A lathe with its axis somewhere else."""
        self.begin()
        self.lathe(profile, segments=segments, mat=mat)
        self.move(bm.Matrix.Translation((*at, 0.0)))

    def sword(self, at, lean, turn, tall):
        """A sword driven into the ground at `at`, `tall` metres of it standing out."""
        self.begin()
        guard = tall * 0.72
        self.box((0.2, 0.05, guard + 0.3), (0, 0, guard / 2 - 0.15), mat="steel")
        self.box((0.05, 0.075, guard), (0, 0, guard / 2), mat="iron")
        self.box((0.72, 0.13, 0.12), (0, 0, guard), mat="plate")
        self.limb((0, 0, guard), (0, 0, tall - 0.08), 0.06, 0.05, mat="iron", segments=6)
        self.blob((0.1, 0.08, 0.1), (0, 0, tall), mat="plate", detail=1)
        self.move(bm.Matrix.Translation(Vector(at)) @ bm.Euler((math.radians(-lean * 0.4), math.radians(lean), math.radians(turn))).to_matrix().to_4x4())

    def soft_band(self, rings, mat):
        """A closed hem: the last ring joins the first."""
        made = [[self.bm.verts.new(p) for p in ring] for ring in rings]
        n = len(made[0])
        for low, high in zip(made, made[1:] + made[:1]):
            for k in range(n):
                self.bm.faces.new([low[k], low[(k + 1) % n], high[(k + 1) % n], high[k]])
        bm.Model._tag(self, [v for ring in made for v in ring], mat)

    def sign(self, outline, grow=0.09, depth=0.12):
        """A flat shape of light with a dark rim, which keeps it readable against a pale sky."""
        cx = sum(p[0] for p in outline) / len(outline)
        cz = sum(p[1] for p in outline) / len(outline)
        rim = []
        for x, z in outline:
            far = max(math.hypot(x - cx, z - cz), 0.001)
            rim.append((x + (x - cx) / far * grow, z + (z - cz) / far * grow))
        self.sheet(rim, -depth * 0.55, depth * 0.55, "iron")
        self.sheet(outline, -depth, depth, NEON)


def turned(outline, degrees, at=(0.0, 0.0)):
    c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
    return [(at[0] + x * c - z * s, at[1] + x * s + z * c) for x, z in outline]


def rect(w, h):
    return [(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)]


def altar_blood():
    """Bone and flesh: a ribcage that closes over a bowl with teeth."""
    m = Structure("altar_blood")
    m.sharp_angle = 40.0
    mound = []
    for z, wide in ((DEEP, 1.95), (0.0, 1.85), (0.22, 1.62), (0.42, 1.2), (0.75, 0.8), (1.25, 0.56), (1.6, 0.78), (1.95, 1.25), (2.25, 1.42),
                    (2.36, 1.3), (2.2, 1.05)):
        mound.append([(wide * (1 + 0.07 * math.sin(k * 1.9 + z * 2)) * math.cos(math.tau * k / 20),
                       wide * (1 + 0.07 * math.sin(k * 1.9 + z * 2)) * math.sin(math.tau * k / 20), z) for k in range(20)])
    m.loft(mound, "body")
    m.lathe([(1.2, 2.22), (1.2, 2.32)], segments=16, mat=NEON)
    for k in range(15):  # teeth round the rim
        a = math.tau * k / 15
        c, s = math.cos(a), math.sin(a)
        tall = 0.42 + 0.14 * math.sin(k * 2.7)
        m.tube([(1.34 * c, 1.34 * s, 2.2), (1.44 * c, 1.44 * s, 2.3 + tall * 0.6), (1.34 * c, 1.34 * s, 2.3 + tall)], [0.12, 0.09, 0.015], "plate", sides=6, steps=2)
    for k in range(5):  # what runs over the rim
        a = math.tau * k / 5 + 0.3
        c, s = math.cos(a), math.sin(a)
        m.tube([(1.45 * c, 1.45 * s, 2.28), (1.2 * c, 1.2 * s, 1.85), (0.78 * c, 0.78 * s, 1.5), (0.62 * c, 0.62 * s, 1.05)], [0.07, 0.075, 0.06, 0.03], NEON, sides=6, steps=3)
    for k in range(6):
        a = math.tau * k / 6 + math.pi / 2
        c, s = math.cos(a), math.sin(a)
        line = [(1.35, 0.05, 0.27), (1.8, 0.9, 0.2), (2.05, 2.3, 0.17), (1.95, 3.7, 0.16), (1.5, 4.8, 0.12), (0.85, 5.5, 0.03)]
        if k == 4:
            line = line[:3] + [(2.02, 3.1, 0.15)]
        m.tube([(q * c, q * s, z) for q, z, _ in line], [w for _, _, w in line], "plate")
        m.blob((0.36, 0.36, 0.28), (1.4 * c, 1.4 * s, 0.25), mat="plate", detail=2)  # the joint
    for k in range(9):  # the rest of the one it came from: a spine half in the ground
        a = -0.95 + 0.17 * k
        x, y = 2.2 * math.cos(a), 2.2 * math.sin(a)
        m.blob((0.19, 0.15, 0.17), (x, y, 0.12), rot=(0, 0, math.degrees(a)), mat="plate", detail=2)
        m.cone(0.07, 0.01, 0.3, (x, y, 0.36), mat="plate", segments=5)
    m.weeds(1.7, 1.7, 40, 11)

    e = Structure("emblem")
    # Round, so it needs no side to be seen from.
    e.lathe([(0.02, -0.72), (0.36, -0.62), (0.58, -0.3), (0.56, 0.02), (0.34, 0.5), (0.13, 0.95), (0.01, 1.25)], segments=10, mat=NEON)
    return m, e, (0, 0, 6.05)


def altar_chance():
    """Brass: a turned column with the reels of a machine in it, and money all round its foot."""
    m = Structure("altar_chance")
    m.sharp_angle = 40.0
    m.lathe([(1.5, DEEP), (1.5, 0.14), (1.36, 0.28)], segments=16, mat="iron")
    m.lathe([(1.3, 0.26), (1.3, 0.4), (1.1, 0.62), (0.86, 0.72)], segments=24, mat="plate")
    m.lathe([(0.78, 0.7), (0.7, 1.0), (0.66, 1.3)], segments=24)
    # The machine: a drum with a window on each side, three reels in every one.
    m.lathe([(0.9, 1.28), (1.0, 1.4), (1.0, 2.6), (0.9, 2.72)], segments=8)
    for z in (1.34, 2.66):
        m.hoop([(0.94, z - 0.1), (1.12, z - 0.05), (1.12, z + 0.05), (0.94, z + 0.1)], "plate", segments=24)
    for k in range(4):
        a = math.pi / 2 * k
        c, s = math.cos(a), math.sin(a)
        n, t = Vector((c, s, 0)), Vector((-s, c, 0))
        m.box((0.1, 1.0, 0.86), n * 0.93 + Vector((0, 0, 2.0)), rot=(0, 0, math.degrees(a)), mat="plate")
        for reel in (-1, 0, 1):
            at = n * 0.97 + t * 0.29 * reel + Vector((0, 0, 2.0))
            m.box((0.08, 0.25, 0.66), at, rot=(0, 0, math.degrees(a)), mat=NEON)
            m.box((0.06, 0.13, 0.13), at + n * 0.03, rot=(45, 0, math.degrees(a)), mat="iron")
    # The arm that sets it going.
    m.tube([(1.0, 0.45, 1.8), (1.35, 0.62, 1.85), (1.42, 0.66, 2.5)], [0.07, 0.06, 0.05], "iron", sides=6, steps=3)
    m.blob((0.15, 0.15, 0.15), (1.42, 0.66, 2.62), mat=NEON, detail=2)
    # The shaft: fluted, swelling, with turned rings.
    flutes, rings = 60, []
    for z, wide in ((2.7, 0.66), (3.2, 0.62), (4.0, 0.54), (4.9, 0.46)):
        rings.append([(wide * (1 - 0.09 * abs(math.sin(math.tau * k / flutes * 5))) * math.cos(math.tau * k / flutes),
                       wide * (1 - 0.09 * abs(math.sin(math.tau * k / flutes * 5))) * math.sin(math.tau * k / flutes), z) for k in range(flutes)])
    m.loft(rings, "body")
    for z, wide in ((2.95, 0.78), (3.85, 0.68)):
        m.hoop([(wide - 0.16, z - 0.09), (wide, z), (wide - 0.16, z + 0.09)], "plate", segments=24)
        m.hoop([(wide - 0.18, z + 0.12), (wide - 0.05, z + 0.15), (wide - 0.05, z + 0.2), (wide - 0.18, z + 0.23)], NEON, segments=24)
    m.lathe([(0.5, 4.8), (0.95, 5.1), (0.95, 5.22), (0.6, 5.4)], segments=24, mat="plate")
    for k in range(4):  # a claw, as one holds a stone in a ring
        a = math.pi / 2 * k + math.pi / 4
        c, s = math.cos(a), math.sin(a)
        top = 7.3 if k != 1 else 6.4
        m.tube([(0.45 * c, 0.45 * s, 5.2), (1.15 * c, 1.15 * s, 5.7), (1.5 * c, 1.5 * s, 6.5), (1.3 * c, 1.3 * s, top)], [0.2, 0.18, 0.14, 0.03 if k != 1 else 0.1], "plate")
    for n, (x, y, count) in enumerate(((1.28, 0.3, 9), (1.1, -0.72, 5), (-1.3, 0.1, 7), (-0.7, -1.12, 4), (0.15, 1.33, 8), (-0.95, 0.95, 3), (0.5, -1.3, 6), (1.5, -0.2, 3))):
        for k in range(count):
            m.cone(0.2, 0.2, 0.06, (x + 0.025 * math.sin(k * 2.1 + n), y + 0.025 * math.cos(k * 1.7), 0.3 + 0.075 * k), mat=NEON if k % 3 == 1 else "plate", segments=12)
    m.weeds(1.4, 1.4, 32, 12)

    e = Structure("emblem")
    half = 0.68
    e.box((half * 2,) * 3, (0, 0, 0), mat=NEON)
    spots = {(0, -1, 0): 5, (0, 1, 0): 5, (1, 0, 0): 3, (-1, 0, 0): 3, (0, 0, 1): 1, (0, 0, -1): 1}
    layouts = {1: [(0, 0)], 3: [(-1, -1), (0, 0), (1, 1)], 5: [(-1, -1), (1, -1), (0, 0), (-1, 1), (1, 1)]}
    for axis, count in spots.items():
        n = Vector(axis)
        u = Vector((0, 0, 1)) if abs(n.z) < 0.5 else Vector((1, 0, 0))
        v = n.cross(u)
        for a, b in layouts[count]:
            at = n * half + (u * a + v * b) * 0.37
            e.limb(at - n * 0.05, at + n * 0.03, 0.155, 0.155, mat="iron", segments=8)
    for v in e.bm.verts:  # thrown, not laid
        x, z = v.co.x, v.co.z
        c, s = math.cos(math.radians(17)), math.sin(math.radians(17))
        v.co.x, v.co.z = x * c - z * s, x * s + z * c
    return m, e, (0, 0, 8.3)


def altar_challenge():
    """Forged iron: a gate banded and riveted shut, and before it the swords of those who tried."""
    m = Structure("altar_challenge")
    m.block([(5.0, 2.5, DEEP), (5.0, 2.5, 0.16), (4.75, 2.25, 0.3)], 0.45, mat="plate")
    m.block([(3.0, 1.0, 0.28), (2.7, 0.8, 4.2)], 0.1)  # the leaf of the gate
    for front in (-1, 1):
        y = lambda z: front * (0.5 - 0.1 * (z - 0.28) / 3.92 + 0.02)  # noqa: E731
        m.box((0.16, 0.08, 3.3), (0, y(2.1), 2.1), rot=(1.5 * front, 0, 0), mat=NEON)  # the seam it would open along
        for side in (-1, 1):
            for k, z in enumerate((1.0, 1.9, 2.8)):  # chevrons down to it
                m.box((0.72, 0.08, 0.13), (0.46 * side, y(z), z + 0.2), rot=(0, -32 * side, 0), mat=NEON)
    for side in (-1, 1):
        x = 1.75 * side
        m.block([(1.25, 1.9, 0.28), (1.15, 1.75, 0.8)], 0.2, mat="plate", centre=(x, 0))
        rings = []
        for z, half_x, half_y, lean in ((0.75, 0.5, 0.72, 0.0), (4.3, 0.36, 0.5, 0.12), (4.7, 0.3, 0.42, 0.12)):
            cx = x - lean * side
            rings.append([m.bm.verts.new((cx + px * half_x, py * half_y, z)) for px, py in ((1, -1), (1, 1), (-1, 1), (-1, -1))])
        m._skin_rings(rings, "body")
        tip = 7.4 if side < 0 else 6.7
        m.path([(1.65 * side, 0, 4.7), (2.4 * side, 0, 5.4), (2.55 * side, 0, 6.3), (2.1 * side, 0, tip)],
               [0.42, 0.34, 0.24, 0.03 if side < 0 else 0.1], "plate", segments=6)
        for front in (-1, 1):
            m.box((0.12, 0.08, 2.6), (x - 0.06 * side, front * 0.65, 2.45), rot=(3.6 * front, -2 * side, 0), mat=NEON)
    m.block([(3.9, 1.15, 4.1), (4.3, 1.4, 4.35), (4.3, 1.4, 4.65), (3.2, 0.9, 5.0)], 0.2, mat="plate")
    for front in (-1, 1):
        for z in (1.35, 3.35):  # bands across the leaf
            y = front * (0.53 - 0.1 * (z - 0.28) / 3.92)
            for side in (-1, 1):
                m.box((1.15, 0.12, 0.24), (0.74 * side, y, z), mat="plate")
                for k in range(4):
                    m.blob((0.065, 0.05, 0.065), ((0.3 + 0.3 * k) * side, y + front * 0.07, z), mat="iron", detail=1)
        links = 15  # of the chain from post to post
        for k in range(links):
            t = k / (links - 1) * 2 - 1
            m.box((0.24, 0.07, 0.15) if k % 2 else (0.24, 0.15, 0.07), (1.4 * t, front * 0.74, 2.72 - 0.75 * (1 - t * t)), rot=(0, -45 * t, 0), mat="steel")
        # Swords taller than a man, left in the stone.
        for x, y, lean, turn, tall in ((-1.0, 1.05, 9, 15, 2.5), (0.95, 0.98, -13, -20, 2.15), (0.2, 1.12, 5, 60, 1.75)):
            m.sword((x * front, y * front, 0.1), lean * front, turn, tall)
    m.weeds(2.42, 1.17, 46, 13)

    e = Structure("emblem")
    for tilt in (-38, 38):
        blade = [(-0.13, -0.55), (0.13, -0.55), (0.13, 1.0), (0.0, 1.35), (-0.13, 1.0)]
        for shape in (blade, [(-0.42, -0.72), (0.42, -0.72), (0.42, -0.56), (-0.42, -0.56)], [(-0.09, -1.2), (0.09, -1.2), (0.09, -0.7), (-0.09, -0.7)]):
            e.sign(turned(shape, tilt), grow=0.07, depth=0.11 if tilt < 0 else 0.15)
    return m, e, (0, 0, 7.1)


def terminal():
    """Wood and cloth: a trader's stall, its wares in frames under a striped awning."""
    m = Structure("terminal")
    for k in range(9):  # a deck of planks
        w = 0.3
        m.box((4.9 - 0.16 * (k * 7 % 3), w - 0.03, 0.14), (0.04 * (k * 5 % 3 - 1), -1.2 + w * k, 0.2), rot=(0, 0, 0.6 * (k * 3 % 3 - 1)), mat="body")
    for x in (-2.1, 0.0, 2.1):
        for y in (-1.0, 1.0):
            m.box((0.3, 0.3, 1.2), (x, y, -0.42), mat="iron")
    for k in range(12):  # the wall between the two sides
        m.box((0.33, 0.16, 3.7 + 0.05 * (k * 5 % 3)), (-1.87 + 0.34 * k, 0, 2.1), rot=(0, 0.5 * (k * 7 % 3 - 1), 0), mat="body")
    for z in (0.75, 3.85):
        m.box((4.25, 0.3, 0.2), (0, 0, z), mat="wood")
    for front in (-1, 1):
        # The counter: a board on trestles with cloth over it.
        m.box((3.9, 0.72, 0.12), (0, 0.76 * front, 1.06), rot=(0, 0.6, 0), mat="wood")
        for x in (-1.6, 1.6):
            m.box((0.16, 0.5, 0.85), (x, 0.72 * front, 0.66), mat="wood")
        m.box((1.5, 0.05, 0.55), (0.1, 1.14 * front, 0.86), rot=(-3 * front, 0, 0), mat="plate")
        m.box((1.5, 0.76, 0.03), (0.1, 0.77 * front, 1.135), rot=(0, 0.6, 0), mat="plate")
        for k, x in enumerate((-1.2, 0.0, 1.2)):  # a slate for each card it sells, in a frame
            z, tilt = (2.55, 0) if k == 1 else (2.42, 2.5 * (k - 1))
            m.box((0.76, 0.1, 1.7), (x, 0.17 * front, z), rot=(0, tilt, 0), mat=NEON)
            for side in (-1, 1):
                m.box((0.13, 0.18, 2.0), (x + 0.44 * side, 0.19 * front, z), rot=(0, tilt, 0), mat="wood")
                m.box((1.06, 0.18, 0.13), (x, 0.19 * front, z + 0.92 * side), rot=(0, tilt, 0), mat="wood")
            m.box((0.44, 0.06, 0.44), (x, 0.22 * front, z + 0.18), rot=(0, 45, 0), mat="iron")
            m.box((0.5, 0.06, 0.09), (x, 0.22 * front, z - 0.5), mat="iron")
        for x, size in ((-1.45, 0.3), (1.35, 0.36), (1.7, 0.24)):  # boxes and a jar on the counter
            m.box((size, size, size), (x, 0.78 * front, 1.13 + size / 2), rot=(0, 0, 25 * x), mat="wood")
    for side in (-1, 1):  # round poles, not quite straight
        for front in (-1, 1):
            m.tube([(2.15 * side, 1.12 * front, 0.1), (2.2 * side, 1.1 * front, 2.3), (2.13 * side, 1.13 * front, 4.3)], [0.13, 0.11, 0.1], "wood", sides=8, steps=3)
            m.limb((2.45 * side, 1.38 * front, 4.0), (2.45 * side, 1.38 * front, 3.55), 0.025, 0.025, mat="iron")
            m.lathe_at((2.45 * side, 1.38 * front), [(0.1, 3.05), (0.21, 3.2), (0.21, 3.42), (0.08, 3.56)], NEON)
    m.tube([(-2.6, 0, 5.32), (0, 0, 5.2), (2.6, 0, 5.32)], [0.1, 0.1, 0.1], "wood", sides=8, steps=3)
    # The awning: strips that sag from the ridge to the poles, each ending in a tongue.
    strips, width = 10, 5.5 / 10
    for k in range(strips):
        x0 = -2.75 + width * k
        for front in (-1, 1):
            line = [(0.0, 5.42), (0.5, 4.98), (1.0, 4.62), (1.55, 4.38), (1.62, 4.12), (1.6, 3.86)]
            for n in range(len(line) - 1):
                (y0, z0), (y1, z1) = line[n], line[n + 1]
                sag = lambda x: 0.12 * (1 - (x / 2.75) ** 2)  # noqa: E731
                cut = width * 0.24 if n == len(line) - 2 else 0.0
                quad = [(x0, y0, z0 - sag(x0)), (x0 + width, y0, z0 - sag(x0 + width)),
                        (x0 + width - cut, y1, z1 - sag(x0 + width)), (x0 + cut, y1, z1 - sag(x0))]
                top = [(x, y * front, z) for x, y, z in quad]
                low = [(x, y * front - 0.05 * front * (n > 2), z - 0.06 * (n <= 2)) for x, y, z in quad]
                m.loft([top, low] if front > 0 else [low, top], "plate" if k % 2 else "cloth")
    m.weeds(2.42, 1.33, 46, 21)

    e = Structure("emblem")
    for tilt, x, z, depth in ((24, -0.62, -0.08, 0.08), (-24, 0.62, -0.08, 0.11), (0, 0.0, 0.1, 0.15)):
        card = turned(rect(0.86, 1.36), tilt, (x, z))
        e.sign(card, grow=0.1, depth=depth)
    for front in (-1, 1):
        e.box((0.32, 0.06, 0.32), (0, 0.15 * front, 0.1), rot=(0, 45, 0), mat="iron")
    return m, e, (0, 0, 6.6)


def exchanger():
    """Old bronze gone green: an instrument of rings and wheels."""
    m = Structure("exchanger")
    m.sharp_angle = 40.0
    m.lathe([(1.85, DEEP), (1.85, 0.12), (1.7, 0.24)], segments=24, mat="iron")

    def wheel(radius, teeth, z0, z1, mat, turn=0.0, tooth=0.16):
        outline = []
        for k in range(teeth):
            for part, far in ((0.0, 0.0), (0.18, tooth), (0.5, tooth), (0.68, 0.0)):
                a = math.tau * (k + part + turn) / teeth
                outline.append(((radius + far) * math.cos(a), (radius + far) * math.sin(a)))
        m.loft([[(x, y, z) for x, y in outline] for z in (z0, z1)], mat)

    wheel(1.5, 18, 0.22, 0.5, "body")
    m.lathe([(1.2, 0.48), (1.0, 0.7), (0.62, 0.85)], segments=24, mat="plate")
    wheel(1.0, 12, 0.88, 1.12, "plate", 0.4, 0.14)
    m.lathe([(0.55, 0.8), (0.5, 1.3), (0.85, 1.5), (0.85, 1.58), (0.5, 1.7)], segments=24)
    m.hoop([(0.86, 0.72), (0.96, 0.74), (0.96, 0.82), (0.86, 0.84)], NEON, segments=24)
    m.hoop([(0.82, 1.5), (0.92, 1.52), (0.92, 1.58), (0.82, 1.6)], NEON, segments=24)
    for x, y in ((1.28, 0.75), (-1.2, -0.85)):  # small wheels that turn the great one
        m.begin()
        wheel(0.36, 9, 0.5, 0.68, "plate", 0.0, 0.1)
        m.lathe([(0.1, 0.5), (0.1, 0.9)], segments=8, mat="iron")
        m.move(bm.Matrix.Translation((x, y, 0.0)))
    centre = 3.95
    for turn, radius, thick, gap, mat in ((0.0, 2.2, 0.17, (2.0, 2.75), "body"), (math.pi / 2, 1.8, 0.13, None, "plate")):
        c, s = math.cos(turn), math.sin(turn)
        start, end = (gap[1], gap[0] + math.tau) if gap else (0.0, math.tau * 0.999)
        for rad, wide, tone in ((radius, thick, mat), (radius - thick * 1.15, 0.06, NEON)):
            n = 14
            m.tube([(rad * math.sin(start + (end - start) * k / n) * c, rad * math.sin(start + (end - start) * k / n) * s,
                     centre - rad * math.cos(start + (end - start) * k / n)) for k in range(n + 1)], [wide] * (n + 1), tone, sides=8, steps=3)
        for k in range(24):  # the marks of a scale
            a = math.tau * k / 24
            if gap and gap[0] - 0.05 < a < gap[1] + 0.05:
                continue
            at = Vector(((radius + thick) * math.sin(a) * c, (radius + thick) * math.sin(a) * s, centre - (radius + thick) * math.cos(a)))
            out = Vector((math.sin(a) * c, math.sin(a) * s, -math.cos(a)))
            m.limb(at - out * 0.05, at + out * (0.16 if k % 3 == 0 else 0.07), 0.05, 0.04, mat="plate" if mat == "body" else "body")
    for k in range(4):  # knobs where the rings cross and meet the foot
        a = math.pi * k / 2
        m.blob((0.2, 0.2, 0.2), (0.0, 1.8 * math.sin(a), centre - 1.8 * math.cos(a)), mat="plate", detail=2)
    m.weeds(1.72, 1.72, 40, 22)

    e = Structure("emblem")
    for way in (1, -1):  # one goes there, one comes back
        z = 0.4 * way
        for shape in ([(-0.85, -0.13), (0.3, -0.13), (0.3, 0.13), (-0.85, 0.13)], [(0.25, -0.4), (0.95, 0.0), (0.25, 0.4)]):
            e.sign([(x * way, z + v * way) for x, v in shape], grow=0.07, depth=0.13)
    return m, e, (0, 0, centre)


def record_stone():
    """The odd one out: no building but a statue of plain weathered stone, a hooded figure bent over an open book. No light
    in it and no sign over it: it is known by its shape."""
    m = Structure("record_stone")
    m.block([(3.0, 3.0, DEEP), (3.0, 3.0, 0.16), (2.75, 2.75, 0.32)], 0.5, mat="plate")
    m.block([(2.45, 2.45, 0.3), (2.3, 2.3, 0.85), (2.42, 2.42, 0.92), (2.42, 2.42, 1.05)], 0.3, mat="plate")
    m.sharp_angle = 34.0

    # The robe: (z, half width, half depth, how far forward, depth of the folds).
    robe = [(1.0, 1.14, 1.06, 0.0, 0.3), (1.25, 1.08, 0.98, 0.0, 0.32), (2.0, 0.95, 0.85, -0.02, 0.28), (3.0, 0.84, 0.72, -0.05, 0.22),
            (3.9, 0.82, 0.66, -0.05, 0.16), (4.7, 0.98, 0.66, 0.0, 0.09), (5.3, 1.12, 0.64, 0.08, 0.04), (5.65, 0.96, 0.58, 0.16, 0.02),
            (5.9, 0.62, 0.5, 0.24, 0.0)]
    count = 77  # seven points to a fold
    rings = []
    for z, wide, deep, ahead, fold in robe:
        ring = []
        for k in range(count):
            a = math.tau * k / count
            crease = abs(math.sin(a * 5.5 + 0.35 * math.sin(z * 0.9))) ** 0.7 - 0.75 + 0.12 * math.sin(a * 3 + z * 0.5)
            r = 1.0 + fold * crease
            ring.append((wide * r * math.cos(a), ahead + deep * r * math.sin(a), z))
        rings.append(ring)
    m.loft(rings, "body")

    # The hood, bent forward, its point falling back.
    hood = [(5.45, 0.8, 0.62, 0.16), (5.85, 0.7, 0.68, 0.3), (6.3, 0.69, 0.78, 0.42), (6.75, 0.64, 0.76, 0.42), (7.15, 0.46, 0.6, 0.3),
            (7.45, 0.23, 0.34, 0.06), (7.6, 0.07, 0.1, -0.16)]

    def hollow(x, y, z):
        """The front of the head is cut away behind the opening."""
        up = z - 6.28
        return (x, min(y, 0.62 + 0.2 * up - 0.42 * max(up, 0.0) ** 2) if abs(x) < 0.5 and abs(up) < 0.85 else y, z)

    m.loft([[hollow(w * math.cos(math.tau * k / 24), y + d * math.sin(math.tau * k / 24), z) for k in range(24)] for z, w, d, y in hood], "body")

    # The dark of it, with a heavy hem round the opening. It looks down at the book.
    def face(grow, out):
        """An upright pointed oval, leaning over the book."""
        pts = []
        for k in range(16):
            a = math.tau * k / 16
            x, up = 0.45 * grow * math.cos(a), math.sin(a)
            up = up * (0.74 if up > 0 else 0.56) * grow
            pts.append((x * (1.0 - 0.28 * max(up, 0.0)), 1.12 + 0.2 * up - 0.42 * max(up, 0.0) ** 2 - 0.3 * abs(x) + out, 6.28 + up))
        return pts
    m.loft([face(1.06, -0.5), face(1.06, -0.26)], "iron", flip=True)
    m.soft_band([face(1.3, -0.3), face(1.24, 0.05), face(1.08, 0.12), face(0.96, 0.02), face(0.98, -0.35)], "body")
    # The arms: wide sleeves that hang from the wrists.
    for side in (-1, 1):
        line = [((1.0 * side, 0.06, 5.2), 0.42, 0.44), ((1.24 * side, 0.3, 4.4), 0.38, 0.46), ((1.08 * side, 0.85, 3.95), 0.36, 0.6),
                ((0.72 * side, 1.36, 4.02), 0.33, 0.62)]
        sleeve = []
        for n, (at, wide, tall) in enumerate(line):
            way = Vector(line[min(n + 1, 3)][0]) - Vector(line[max(n - 1, 0)][0])
            way.normalize()
            across = way.cross(Vector((0, 0, 1))).normalized()
            over = across.cross(way).normalized()
            ring = []
            for k in range(18):
                a = math.tau * k / 18
                sag = 1.0 + (0.55 if n == 3 else 0.3 if n == 2 else 0.0) * max(-math.sin(a), 0.0)
                r = 1.0 + (0.07 if k % 3 == 0 else -0.05)
                ring.append(tuple(Vector(at) + across * wide * r * math.cos(a) + over * tall * 0.8 * sag * r * math.sin(a)))
            sleeve.append(ring)
        m.loft(sleeve, "body")
        for k in range(4):  # fingers under the cover
            m.limb((0.62 * side, 1.3 + 0.13 * k, 4.0), (0.3 * side, 1.42 + 0.14 * k, 4.08), 0.085, 0.06, mat="body", segments=6)

    # The book, tipped so that its pages are seen from below as well as read from above.
    for side in (-1, 1):
        for size, lift, mat in (((0.98, 1.3, 0.09), 0.0, "body"), ((0.88, 1.18, 0.12), 0.1, "plate")):
            m.box(size, (0.47 * side, 1.62 - 0.12 * lift, 4.33 + 0.18 + lift), rot=(24, -20 * side, 0), mat=mat)
    # Lines cut into the pedestal, where the names are.
    for k, width in enumerate((1.3, 0.9, 1.1)):
        for turn in range(4):
            a = math.pi / 2 * turn
            m.box((width, 0.05, 0.07), (-1.18 * math.sin(a), 1.18 * math.cos(a), 0.78 - 0.15 * k), rot=(0, 0, math.degrees(a)), mat="iron")
    # Pieces of it in the grass.
    for x, y, size, turn in ((1.5, 0.9, 0.42, 20), (-1.55, -0.5, 0.3, -35), (1.2, 1.5, 0.24, 50)):
        m.box((size, size * 0.8, size * 0.7), (x, y, 0.2), rot=(12, 8, turn), mat="body")
    m.weeds(1.42, 1.42, 44, 23)

    return m, None, None


## The signs are drawn at about two metres and shown this much larger.
SIGN = {"altar_blood": 1.3, "altar_chance": 1.25, "altar_challenge": 1.3, "terminal": 1.3, "exchanger": 1.0}

BUILDS = (altar_blood, altar_chance, altar_challenge, terminal, exchanger, record_stone)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir = argv[argv.index("--out") + 1] if "--out" in argv else "mods/core/models"
    only = argv[argv.index("--only") + 1].split(",") if "--only" in argv else None
    os.makedirs(out_dir, exist_ok=True)
    objects.BEVEL = 0.045  # worn edges in the measure of the stone
    for build in BUILDS:
        if only and build.__name__ not in only:
            continue
        bm._clear_scene()
        model, emblem, at = build()
        made = [objects.finish(model)]
        if emblem:
            for v in emblem.bm.verts:
                v.co *= SIGN[model.name]
            made.append(objects.finish(emblem))
            made[1].location = Vector(at)
        for o in bpy.context.scene.objects:
            o.select_set(o in made)
        path = os.path.join(out_dir, model.name + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True, export_normals=True,
                                  export_texcoords=False, export_animations=False, **bm._vertex_color_args())
        top = max(o.location.z + v.co.z for o in made for v in o.data.vertices)
        print("[models] %s: %s triangles, %.1f m -> %s" % (model.name, " + ".join(
            str(sum(len(p.vertices) - 2 for p in o.data.polygons)) for o in made), top, path))


if __name__ == "__main__":
    main()
