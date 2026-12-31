"""What hangs in the light of the black hole over the Threshold: huge broken pieces of the station, a world half
swallowed, the great chains, and the small things torn off that drift into the hole. All seen from far off or in the air,
never walked on, and drawn by the planet's own shader (threshold_hole_thing.gdshader), so they carry no materials: the
vertex colour is the stone or the metal, its alpha how much of it still glows.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/threshold_vista.py

It writes mods/core/models/threshold_vista_*.glb (one mesh each, origin at its middle) and threshold_debris.glb
(one object for each kind of chunk, about a metre across).
"""

import math
import os
import random

import bmesh
import bpy
from mathutils import Matrix, Vector, noise

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "mods", "core", "models")

# Linear colours. Old cut stone, the dark metal of the frames, the pale of a fresh break.
STONE = (0.23, 0.225, 0.22)
STONE_PALE = (0.34, 0.31, 0.28)
METAL = (0.075, 0.082, 0.1)
METAL_LIGHT = (0.14, 0.15, 0.175)
ROCK = (0.15, 0.135, 0.13)
ROCK_PALE = (0.27, 0.24, 0.215)
HEART = (0.12, 0.05, 0.035)


class Thing:
    def __init__(self, name, seed):
        self.name = name
        self.bm = bmesh.new()
        self.color = self.bm.loops.layers.float_color.new("Color")
        self.rng = random.Random(seed)

    def paint(self, faces, color, glow=0.0, vary=0.16):
        for face in faces:
            k = 1.0 + self.rng.uniform(-vary, vary)
            for loop in face.loops:
                loop[self.color] = (color[0] * k, color[1] * k, color[2] * k, glow)

    def solid(self, corners, color, glow=0.0):
        """A block from eight corners: four of the bottom, then four of the top, the same way round."""
        v = [self.bm.verts.new(c) for c in corners]
        faces = [self.bm.faces.new([v[i] for i in f]) for f in
                 ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7))]
        self.paint(faces, color, glow)
        return faces

    def box(self, at, size, color, turn=None, jag=0.0, taper=1.0, glow=0.0):
        hx, hy, hz = size[0] / 2.0, size[1] / 2.0, size[2] / 2.0
        turn = turn or Matrix.Identity(3)
        corners = []
        for z, k in ((-hz, 1.0), (hz, taper)):
            for x, y in ((-hx, -hy), (hx, -hy), (hx, hy), (-hx, hy)):
                p = Vector((x * k, y * k, z))
                if jag:
                    p += Vector((self.rng.uniform(-jag, jag), self.rng.uniform(-jag, jag), self.rng.uniform(-jag, jag)))
                corners.append(Vector(at) + turn @ p)
        return self.solid(corners, color, glow)

    def beam(self, a, b, wide, color, taper=1.0, glow=0.0):
        """A square beam from a to b."""
        a, b = Vector(a), Vector(b)
        along = b - a
        turn = along.to_track_quat("Z", "Y").to_matrix()
        return self.box((a + b) / 2.0, (wide, wide, along.length), color, turn, taper=taper, glow=glow)

    def prism(self, at, sides, low, high, r_low, r_high, color, turn=None, jag=0.0):
        turn = turn or Matrix.Identity(3)
        rings = []
        for z, r in ((low, r_low), (high, r_high)):
            ring = []
            for i in range(sides):
                a = math.tau * (i + 0.5) / sides
                p = Vector((math.cos(a) * r, math.sin(a) * r, z))
                if jag:
                    p += Vector((self.rng.uniform(-jag, jag), self.rng.uniform(-jag, jag), self.rng.uniform(-jag, jag)))
                ring.append(self.bm.verts.new(Vector(at) + turn @ p))
            rings.append(ring)
        faces = [self.bm.faces.new(list(reversed(rings[0]))), self.bm.faces.new(rings[1])]
        for i in range(sides):
            j = (i + 1) % sides
            faces.append(self.bm.faces.new([rings[0][i], rings[0][j], rings[1][j], rings[1][i]]))
        self.paint(faces, color)
        return faces

    def rock(self, at, size, color, glow=0.0, rough=0.34, detail=1):
        """A broken lump: an icosphere drawn out unevenly and pushed about, turned any way."""
        rng = self.rng
        made = bmesh.ops.create_icosphere(self.bm, subdivisions=detail, radius=0.5)
        stretch = Vector((rng.uniform(0.75, 1.5), rng.uniform(0.6, 1.0), rng.uniform(0.35, 0.95)))
        turn = Matrix.Rotation(rng.uniform(0, math.tau), 3, "Z") @ Matrix.Rotation(rng.uniform(0, math.tau), 3, "X") \
            @ Matrix.Rotation(rng.uniform(0, math.tau), 3, "Y")
        faces = set()
        for v in made["verts"]:
            faces.update(v.link_faces)
        for v in made["verts"]:
            k = 1.0 + rng.uniform(-rough, rough)
            v.co = Vector(at) + turn @ Vector((v.co.x * stretch.x, v.co.y * stretch.y, v.co.z * stretch.z)) * size * k
        self.paint(list(faces), color, glow, 0.12)

    def finish(self):
        mesh = bpy.data.meshes.new(self.name)
        bmesh.ops.triangulate(self.bm, faces=self.bm.faces[:])
        self.bm.to_mesh(mesh)
        self.bm.free()
        colours = mesh.color_attributes
        colours.active_color_index = 0
        colours.render_color_index = 0
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        return obj


# --- The pieces of the station ------------------------------------------------

def ring():
    """A third of a ring of the station, snapped at both ends: a hull of stone plates on a metal frame."""
    t = Thing("ring", 3)
    rng = t.rng
    radius, wide, tall = 240.0, 46.0, 30.0
    steps = 34
    arc = math.radians(128.0)

    def at(i, dr, z):
        a = -arc / 2.0 + arc * i / steps
        return Vector((math.cos(a) * (radius + dr) - radius * 0.8, math.sin(a) * (radius + dr), z))

    for i in range(steps):
        a = -arc / 2.0 + arc * (i + 0.5) / steps
        turn = Matrix.Rotation(a, 3, "Z")
        ragged = min(i, steps - 1 - i)
        # The frame goes on where the plates have fallen away.
        for dr in (-wide / 2.0, wide / 2.0):
            for z in (-tall / 2.0, tall / 2.0):
                if ragged > 1 or rng.random() < 0.55:
                    t.beam(at(i, dr, z), at(i + 1, dr, z), 4.2, METAL)
        if i % 2 == 0:
            t.beam(at(i, -wide / 2.0, -tall / 2.0), at(i, -wide / 2.0, tall / 2.0), 3.4, METAL_LIGHT)
            t.beam(at(i, wide / 2.0, -tall / 2.0), at(i, wide / 2.0, tall / 2.0), 3.4, METAL_LIGHT)
            t.beam(at(i, -wide / 2.0, tall / 2.0), at(i, wide / 2.0, tall / 2.0), 3.0, METAL)
            t.beam(at(i, -wide / 2.0, -tall / 2.0), at(i, wide / 2.0, -tall / 2.0), 3.0, METAL)
        keep = 0.35 if ragged < 3 else 0.9
        step = (at(i + 1, 0, 0) - at(i, 0, 0)).length
        for dr, z, size in ((wide / 2.0, 0.0, (3.0, step * 0.92, tall * 0.92)), (-wide / 2.0, 0.0, (3.0, step * 0.8, tall * 0.8)),
                            (0.0, tall / 2.0, (wide * 0.94, step * 0.93, 3.2)), (0.0, -tall / 2.0, (wide * 0.9, step * 0.93, 3.6))):
            if rng.random() < keep:
                mid = (at(i, dr, z) + at(i + 1, dr, z)) / 2.0
                t.box(mid, size, STONE if rng.random() < 0.82 else STONE_PALE, turn, jag=1.4 if ragged < 3 else 0.35)
        # Buttresses and the masts of the garrison along the outer side.
        if i % 4 == 2 and ragged > 2:
            foot = at(i + 0.5, wide / 2.0 + 6.0, 0.0)
            t.box(foot, (13.0, 8.0, tall * 1.5), STONE, turn, taper=0.55)
            t.beam(foot, foot + Vector((0, 0, tall * 1.7)) + turn @ Vector((rng.uniform(-6, 14), 0, 0)), 2.6, METAL, 0.3)
        if i % 3 == 1 and ragged > 1:
            t.prism(at(i + 0.5, -wide * 0.1, tall / 2.0), 8, 0.0, rng.uniform(5, 13), 9.0, 6.0, STONE_PALE, turn, jag=0.6)
    # Torn beams bristle from both ends.
    for end, way in ((0, -1.0), (steps, 1.0)):
        a = -arc / 2.0 + arc * end / steps
        onward = Vector((-math.sin(a), math.cos(a), 0.0)) * way
        for k in range(11):
            start = at(end, rng.uniform(-wide / 2, wide / 2), rng.uniform(-tall / 2, tall / 2))
            tip = start + onward * rng.uniform(8, 44) + Vector((rng.uniform(-10, 10), rng.uniform(-10, 10), rng.uniform(-16, 12)))
            t.beam(start, tip, rng.uniform(1.4, 3.2), METAL if k % 3 else METAL_LIGHT, 0.4)
    # The spokes that held it to the heart of the station, broken short.
    for i in (7, 17, 27):
        a = -arc / 2.0 + arc * i / steps
        inward = Vector((-math.cos(a), -math.sin(a), 0.0))
        start = at(i, -wide / 2.0, 0.0)
        length = rng.uniform(60, 150)
        t.beam(start, start + inward * length, 9.0, METAL, 0.6)
        t.beam(start + Vector((0, 0, 9)), start + inward * length * 0.8 + Vector((0, 0, 2)), 3.0, METAL_LIGHT)
        for k in range(4):
            p = start + inward * length
            t.beam(p, p + inward * rng.uniform(4, 16) + Vector((rng.uniform(-8, 8), rng.uniform(-8, 8), rng.uniform(-8, 8))),
                   1.6, METAL_LIGHT, 0.3)
    return t.finish()


def spire():
    """A tower of the guards, broken off its deck: stacked drums, ledges, a split crown, its root trailing."""
    t = Thing("spire", 11)
    rng = t.rng
    z = -130.0
    r = 40.0
    lean = 0.0
    for i in range(8):
        h = rng.uniform(26, 40)
        r_next = r * rng.uniform(0.8, 0.93)
        t.prism((lean, 0, 0), 8, z, z + h, r, r_next, STONE, jag=0.7)
        if i % 2 == 1:
            t.prism((lean, 0, 0), 8, z + h - 3.0, z + h + 2.0, r_next * 1.3, r_next * 1.22, STONE_PALE, jag=0.8)
        for k in range(4):
            a = math.tau * (k + 0.5 * (i % 2)) / 4.0
            d = Vector((math.cos(a), math.sin(a), 0))
            if rng.random() < 0.75:
                t.box(Vector((lean, 0, z + h * 0.5)) + d * (r * 0.98), (6.0, 6.0, h * 0.85), METAL,
                      Matrix.Rotation(a, 3, "Z"), taper=0.7)
        z += h + 2.0
        r = r_next
        lean += rng.uniform(-1.5, 3.0)
    # The split crown: two horns of unlike height.
    for side, tall in ((1.0, 40.0), (-1.0, 21.0)):
        t.box((lean + side * r * 0.55, 0, z + tall / 2.0), (r * 0.6, r * 1.1, tall), STONE, jag=2.6, taper=0.45)
    # A landing thrown out to one side, on two struts.
    deck = Vector((-52.0, 0, -8.0))
    t.box(deck, (62.0, 30.0, 4.5), STONE_PALE, jag=1.0)
    t.box(deck + Vector((-34, 4, -1.5)), (10, 18, 3), STONE, Matrix.Rotation(math.radians(18), 3, "Y"), jag=1.6)
    for y in (-10.0, 10.0):
        t.beam(deck + Vector((-18, y, -2)), Vector((-20, y * 0.6, -62)), 3.5, METAL)
    for k in range(5):
        t.beam(deck + Vector((-28 + k * 12.0, 13.0, 2)), deck + Vector((-28 + k * 12.0, 13.0, 9)), 1.4, METAL_LIGHT)
    # Its root: the frame torn out of the deck it stood on.
    for k in range(16):
        a = rng.uniform(0, math.tau)
        start = Vector((math.cos(a) * rng.uniform(4, 26), math.sin(a) * rng.uniform(4, 26), -130.0))
        t.beam(start, start + Vector((rng.uniform(-18, 18), rng.uniform(-18, 18), -rng.uniform(14, 70))),
               rng.uniform(1.6, 5.0), METAL, 0.3)
    return t.finish()


def hull():
    """A deck of the station that broke away whole: rings of paving round a great drum, walls and gates, the keel of
    its frame below."""
    t = Thing("hull", 23)
    rng = t.rng
    half_x, half_y = 115.0, 74.0

    def on(a, r, z=0.0):
        return Vector((math.cos(a) * r * half_x, math.sin(a) * r * half_y, z))

    # The paving in three rings of broad slabs, broken away on one side.
    for low, high, count, z in ((0.0, 0.36, 7, 3.0), (0.38, 0.7, 14, 0.0), (0.72, 1.0, 20, -2.5)):
        for i in range(count):
            a0, a1 = math.tau * i / count + 0.02, math.tau * (i + 1) / count - 0.02
            lost = math.cos((a0 + a1) / 2.0 - 2.3)
            if low > 0.3 and rng.random() < max(0.0, lost - 0.35) * 1.5:
                continue
            r = high - (rng.uniform(0.02, 0.14) if high > 0.9 else 0.0)
            top = z + rng.uniform(-0.6, 0.6)
            corners = [on(a0, max(low, 0.04), top - 9), on(a1, max(low, 0.04), top - 9), on(a1, r, top - 7), on(a0, r, top - 7),
                       on(a0, max(low, 0.04), top), on(a1, max(low, 0.04), top), on(a1, r, top), on(a0, r, top)]
            t.solid(corners, STONE if rng.random() < 0.7 else STONE_PALE)
    # The rim wall, with gaps.
    for i in range(30):
        a0, a1 = math.tau * i / 30.0, math.tau * (i + 0.8) / 30.0
        if math.cos(a0 - 2.3) > 0.45 or rng.random() < 0.18:
            continue
        t.beam(on(a0, 0.94, 3.0), on(a1, 0.94, 3.0), rng.uniform(4.0, 8.0), STONE)
    # The drum at the middle, and the gates of the guards round it.
    t.prism((-6, 0, 0), 10, 0.0, 20.0, 27.0, 23.0, STONE, jag=0.8)
    t.prism((-6, 0, 0), 10, 20.0, 25.0, 30.0, 29.0, STONE_PALE, jag=0.9)
    t.prism((-6, 0, 0), 8, 25.0, 46.0, 15.0, 7.0, METAL_LIGHT, jag=1.2)
    for i in range(6):
        a = math.tau * i / 6.0 + 0.3
        at = on(a, 0.55)
        turn = Matrix.Rotation(a + math.pi / 2.0, 3, "Z")
        tall = rng.uniform(16, 40) if math.cos(a - 2.3) < 0.4 else rng.uniform(6, 12)
        for side in (-10.0, 10.0):
            t.box(at + turn @ Vector((side, 0, 0)) + Vector((0, 0, tall / 2)), (6, 8, tall), STONE, turn, taper=0.7, jag=0.5)
        if tall > 20:
            t.box(at + Vector((0, 0, tall + 2)), (32, 9, 5), STONE_PALE, turn, jag=1.0)
        t.beam(on(a, 0.14, 2.0), on(a, 0.9, 1.0), 2.6, METAL)
    # The keel: ribs that come to a point far below.
    point = Vector((10, 0, -104))
    for i in range(10):
        a = math.tau * i / 10.0 + 0.1
        t.beam(on(a, 0.82, -7), point.lerp(on(a, 0.3, -40), 0.45), 6.0, METAL)
        t.beam(point.lerp(on(a, 0.3, -40), 0.45), point, 4.6, METAL)
        t.beam(on(a, 0.82, -7), on(a + math.tau / 10.0, 0.82, -7), 3.4, METAL_LIGHT)
        if rng.random() < 0.6:
            start = on(a, rng.uniform(0.5, 0.95), -8)
            t.beam(start, start + Vector((rng.uniform(-14, 14), rng.uniform(-10, 10), -rng.uniform(16, 55))), 2.4, METAL, 0.25)
    t.prism((0, 0, 0), 8, -52.0, -8.0, 18.0, 46.0, METAL_LIGHT, jag=2.5)
    t.beam(point + Vector((0, 0, 8)), point + Vector((8, 4, -52)), 8.0, METAL, 0.2)
    return t.finish()


# --- The world being swallowed ----------------------------------------------

def pulled_off(t):
    """What has been torn off the world and is on its way out, from its wound along +X: a few great lumps and slabs of
    its crust, more of the small, and dust, ever finer the further it has gone."""
    rng = t.rng

    def place(away, spread):
        narrow = spread * (1.0 - away * 0.65)
        return Vector((0.75 + away * 3.0, rng.gauss(0, narrow), rng.gauss(0, narrow)))

    def tint(k):
        return (ROCK, ROCK_PALE, ROCK, (0.2, 0.18, 0.165))[k % 4]

    # The great ones, near the wound: lumps, and slabs of crust with the heat still under them.
    for k in range(3):
        t.rock(place(0.04 + 0.13 * k, 0.26), rng.uniform(0.17, 0.25) * (1.0 - 0.18 * k), tint(k), rough=0.4, detail=2)
    for k in range(3):
        at = place(0.1 + 0.15 * k, 0.34)
        turn = Matrix.Rotation(rng.uniform(0, math.tau), 3, "Z") @ Matrix.Rotation(rng.uniform(0.4, 2.6), 3, "X")
        r = rng.uniform(0.07, 0.11)
        t.prism(at, 5 + k % 3, -r * 0.24, r * 0.2, r, r * 0.74, ROCK_PALE, turn, jag=r * 0.24)
        t.prism(at + turn @ Vector((0, 0, -r * 0.3)), 5 + k % 3, -r * 0.1, r * 0.06, r * 0.7, r * 0.86, HEART, turn,
                jag=r * 0.1)
    # Lumps and splinters.
    for k in range(46):
        away = rng.uniform(0.0, 1.0) ** 1.3
        size = (0.022 + rng.uniform(0.0, 1.0) ** 2.5 * 0.075) * (1.0 - away * 0.6)
        at = place(away, 0.34)
        glow = 0.4 if rng.random() < 0.12 else 0.0
        if k % 5 == 0:
            reach = Vector((rng.uniform(0.5, 2.0), rng.gauss(0, 0.7), rng.gauss(0, 0.7))).normalized() * size * 1.1
            t.beam(at - reach, at + reach, size * 0.62, tint(k), taper=0.32, glow=glow)
        else:
            t.rock(at, size * 1.25, tint(k), glow, rough=0.42)
    # Dust and grit, thick at the wound and strung out thin.
    for k in range(260):
        away = rng.uniform(0.0, 1.0) ** 1.6
        size = rng.uniform(0.006, 0.019) * (1.0 - away * 0.55)
        at = place(away, 0.4)
        corners = [t.bm.verts.new(at + Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * size)
                   for _ in range(4)]
        faces = [t.bm.faces.new([corners[a], corners[b], corners[c]])
                 for a, b, c in ((0, 1, 2), (0, 3, 1), (0, 2, 3), (1, 3, 2))]
        bmesh.ops.recalc_face_normals(t.bm, faces=faces)
        t.paint(faces, tint(k), 0.55 if rng.random() < 0.06 else 0.0)


def world():
    """A small world half eaten: one side still a ball of rock, the other torn open down to a heart that glows. The
    torn side faces +X. Radius 1; the game scales it."""
    t = Thing("world", 41)
    bm = t.bm
    made = bmesh.ops.create_icosphere(bm, subdivisions=6, radius=1.0)
    verts = made["verts"]
    torn = {}
    for v in verts:
        n = v.co.normalized()
        height = noise.fractal(n * 2.3, 0.9, 2.1, 4) * 0.045 + noise.fractal(n * 6.0 + Vector((7, 1, 3)), 1.0, 2.0, 3) * 0.012
        # The bite: deeper the further round to the torn side, ragged at its lip, falling in broad steps to the core.
        lip = 0.1 + noise.fractal(n * 1.8 + Vector((3, 9, 4)), 0.9, 2.0, 3) * 0.3
        bite = max(0.0, n.x - lip)
        fall = min(0.72, bite * 1.15)
        step = 0.13
        stepped = (math.floor(fall / step) + min(1.0, (fall / step % 1.0) * 1.7)) * step
        ragged = noise.fractal(n * 2.6, 1.0, 2.0, 2) * 0.035 * min(1.0, bite * 5.0)
        torn[v] = min(1.0, bite * 7.0)
        v.co = n * (1.0 + height - stepped - ragged)
    bm.faces.ensure_lookup_table()
    for face in bm.faces:
        how = sum(torn.get(v, 0.0) for v in face.verts) / len(face.verts)
        c = face.calc_center_median()
        crack = abs(noise.fractal(c * 3.1 + Vector((1, 5, 2)), 0.9, 2.0, 3))
        if how > 0.45:
            # Inside: layers of dark and paler rock, the heat of the heart in the deepest of it and in its cracks.
            depth = max(0.0, 1.0 - c.length)
            layer = math.floor(c.length * 17.0) % 3
            tint = (ROCK_PALE, HEART, ROCK)[layer] if depth < 0.42 else HEART
            glow = min(0.9, max(0.0, depth - 0.45) * 3.6)
            if crack < 0.04 and depth > 0.1:
                glow = max(glow, min(0.75, depth * 1.8))
            t.paint([face], tint, glow, 0.08)
        else:
            high = noise.fractal(c * 1.7, 0.9, 2.0, 3)
            tint = ROCK if high < -0.05 else ROCK_PALE if high > 0.35 else (0.2, 0.18, 0.165)
            # A few seams of heat run round from the wound.
            glow = 0.55 if (crack < 0.018 and c.x > -0.15) else 0.0
            t.paint([face], tint, glow, 0.07)
    pulled_off(t)
    return t.finish()


# --- The chains -------------------------------------------------------------

def chain():
    """A great chain, 300 m of it hanging straight down from the origin."""
    t = Thing("chain", 5)
    bm = t.bm
    long, wide, thick = 17.0, 9.6, 2.1
    step = long - thick * 2.4
    count = int(300.0 / step)
    for i in range(count):
        turn = Matrix.Rotation(math.radians(90.0 * (i % 2) + t.rng.uniform(-9, 9)), 3, "Z")
        middle = Vector((0, 0, -i * step))
        path = []
        for k in range(16):
            a = math.tau * k / 16.0
            x = math.cos(a) * (wide / 2.0 - thick / 2.0)
            z = math.sin(a) * (wide / 2.0 - thick / 2.0)
            z += (long - wide) / 2.0 * (1.0 if z > 0.1 else -1.0 if z < -0.1 else 0.0)
            path.append(Vector((x, 0, z)))
        rings = []
        for k in range(16):
            here = path[k]
            along = (path[(k + 1) % 16] - path[k - 1]).normalized()
            side = Vector((0, 1, 0))
            out = along.cross(side)
            rings.append([bm.verts.new(middle + turn @ (here + (out * math.cos(b) + side * math.sin(b)) * thick / 2.0))
                          for b in [math.tau * j / 5.0 for j in range(5)]])
        faces = []
        for k in range(16):
            a, b = rings[k], rings[(k + 1) % 16]
            faces += [bm.faces.new([a[j], a[(j + 1) % 5], b[(j + 1) % 5], b[j]]) for j in range(5)]
        t.paint(faces, METAL_LIGHT if i % 5 == 0 else METAL, 0.0, 0.2)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return t.finish()


# --- What drifts ------------------------------------------------------------

def chunks():
    out = []
    # A torn plate.
    t = Thing("plate", 61)
    t.box((0, 0, 0), (1.0, 0.72, 0.09), METAL_LIGHT, jag=0.09)
    t.box((0.32, 0.12, 0.09), (0.46, 0.3, 0.07), METAL, Matrix.Rotation(math.radians(24), 3, "Y"), jag=0.08)
    t.beam((-0.45, -0.3, 0.06), (0.62, -0.22, 0.1), 0.07, METAL)
    out.append(t.finish())
    # A block of the paving.
    t = Thing("block", 67)
    t.box((0, 0, 0), (0.7, 0.56, 0.42), STONE, jag=0.1)
    t.box((0.22, -0.1, 0.24), (0.36, 0.3, 0.2), STONE_PALE, jag=0.07)
    out.append(t.finish())
    # A snapped beam.
    t = Thing("girder", 71)
    t.box((0, 0, 0), (1.5, 0.05, 0.2), METAL, jag=0.02)
    t.box((0, 0, 0.11), (1.34, 0.17, 0.035), METAL_LIGHT, jag=0.015)
    t.box((0, 0, -0.11), (1.46, 0.17, 0.035), METAL_LIGHT, jag=0.015)
    t.beam((0.66, 0, 0.0), (0.98, 0.14, -0.2), 0.05, METAL, 0.3)
    out.append(t.finish())
    # A piece of a drum of a column.
    t = Thing("drum", 73)
    t.prism((0, 0, 0), 8, -0.3, 0.26, 0.36, 0.3, STONE, jag=0.07)
    t.prism((0, 0, 0), 8, 0.22, 0.34, 0.4, 0.38, STONE_PALE, jag=0.06)
    out.append(t.finish())
    # A rib of the frame.
    t = Thing("rib", 79)
    last = None
    for i in range(6):
        a = math.radians(-60 + 24 * i)
        p = Vector((math.sin(a) * 0.85, 0, math.cos(a) * 0.85 - 0.6))
        if last is not None:
            t.beam(last, p, 0.11 - 0.008 * i, METAL if i % 2 else METAL_LIGHT, 0.85)
        last = p
    out.append(t.finish())
    return out


def export(path, objects):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_normals=True, export_texcoords=False, export_animations=False,
                              export_vertex_color="ACTIVE")
    faces = sum(len(o.data.polygons) for o in objects)
    print("[vista] %s: %d triangles, %.0f KB" % (os.path.basename(path), faces, os.path.getsize(path) / 1024))


def main():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj)
    for make in (ring, spire, hull, world, chain):
        obj = make()
        export(os.path.join(OUT, "threshold_vista_%s.glb" % obj.name), [obj])
    export(os.path.join(OUT, "threshold_debris.glb"), chunks())


main()
