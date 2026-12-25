"""What is worn on the arms, the legs and the waist."""
import math

import bmesh
import bpy
import numpy as np
from mathutils import kdtree

import clay as C
import paint as K
from clay import P

UP = (0.0, 0.0, 1.0)
O = (0.0, 0.0, 0.0)
ITEMS = {}


# --- Helpers ------------------------------------------------------------------

def unit(v):
    v = np.asarray(v, float)
    return v / np.linalg.norm(v)


def round_the(r, deg, up=0.0, at=O):
    """A place on a limb: deg degrees from the front, toward +x."""
    a = math.radians(deg)
    return (at[0] + math.sin(a) * r, at[1] + math.cos(a) * r, at[2] + up)


def view_of(axis, face):
    """(yaw, pitch, roll) of the view that shows the model's up along `axis` and its out near `face`, both (x, out, up) of
    the picture."""
    a = unit(axis)
    g = np.asarray(face, float)
    g = unit(g - a * np.dot(g, a))
    pitch, roll = math.degrees(math.asin(a[1])), math.degrees(math.atan2(a[0], a[2]))
    v = K.turn(0, pitch, roll).T @ g
    return math.degrees(math.atan2(v[0], v[1])), pitch, roll


def angle_at(view, r, px, py, up=0.0):
    """The angle of a band of radius r whose place the view draws nearest to a point of the picture."""
    pts = np.array([round_the(r, d, up) for d in range(360)])
    at = view(pts)
    return int(np.argmin((at[:, 0] - px) ** 2 + (at[:, 1] - py) ** 2))


def round_mirrors(at=O, turns=(90, -90, 180)):
    """A band looks the same from all round: itself, turned about the limb, top for bottom."""
    out = [K.same]
    out += [K.spun_round(at, UP, d) for d in turns]
    out += [K.mirrored(2, at[2]), K.both(K.spun_round(at, UP, 180), K.mirrored(2, at[2]))]
    return out


def near(at, r):
    at = np.asarray(at, float)
    return lambda q: np.linalg.norm(q - at, axis=1) < r


def moved(src, dst):
    """A mirror that lays the thing standing in the frame `src` onto its twin in the frame `dst` (clay.frame)."""
    m = np.array(dst @ src.inverted())

    def go(p, n):
        return p @ m[:3, :3].T + m[:3, 3], n @ m[:3, :3].T
    return go


def glows(it, test, strength=0.9, tint=1.0):
    """Lights up (and tints) the painted spots whose colour passes test(r, g, b): swatched parts, which it.glow does not reach."""
    bake = it._bake_parts

    def lit():
        out = bake()
        c = out["image"]
        on = test(c[..., 0], c[..., 1], c[..., 2])
        c[..., 3] = np.where(on, np.maximum(c[..., 3], strength), c[..., 3])
        c[..., :3] = np.where(on[..., None], np.clip(c[..., :3] * np.asarray(tint), 0, 1), c[..., :3])
        return out
    it._bake_parts = lit


def pressed(obj, frame, lands, face=(0.0, -0.23, 0.0)):
    """The last mirror for a crown or a side the picture never sees: each point of the thing standing in `frame` takes the
    colour of a spot of the plain patch lands(local) of `obj`'s front, so that it is not guessed from a neighbour of another
    colour. face: barely turned to the viewer, so anything the picture does show wins."""
    pts = [v.co.copy() for v in obj.data.vertices]
    tree = kdtree.KDTree(len(pts))
    for i, v in enumerate(pts):
        tree.insert(v, i)
    tree.balance()
    inv = np.array(frame.inverted())

    def go(p, n):
        local = p @ inv[:3, :3].T + inv[:3, 3]
        aim = lands(local)
        q = np.array([pts[tree.find(t)[1]] for t in aim])
        return q, np.tile(face, (len(p), 1))
    return go


def hand_mesh(verts, faces):
    """A mesh made vertex by vertex, turned the way the clay's meshes are."""
    mesh = bpy.data.meshes.new("hand")
    mesh.from_pydata([np.asarray(v, float).tolist() for v in verts], [], faces)
    work = bmesh.new()
    work.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(work, faces=work.faces)
    if work.calc_volume(signed=True) < 0.0:
        bmesh.ops.reverse_faces(work, faces=work.faces)
    work.to_mesh(mesh)
    work.free()
    obj = bpy.data.objects.new("hand", mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def tube_mesh(points, radii, sides=6):
    """A smooth whole tube along points, far rounder for its triangles than thinned clay. It ends in points."""
    line = np.array(points, float)
    ways = [unit(line[min(i + 1, len(line) - 1)] - line[max(i - 1, 0)]) for i in range(len(line))]
    side = unit(np.cross(ways[0], UP if abs(ways[0][2]) < 0.9 else (1.0, 0.0, 0.0)))
    verts, faces = [], []
    for at, way, r in zip(line, ways, radii):
        side = unit(side - way * np.dot(side, way))
        other = np.cross(way, side)
        verts += [at + (side * math.cos(2 * math.pi * k / sides) + other * math.sin(2 * math.pi * k / sides)) * r for k in range(sides)]
    for i in range(len(line) - 1):
        for k in range(sides):
            q = [i * sides + k, i * sides + (k + 1) % sides, (i + 1) * sides + (k + 1) % sides, (i + 1) * sides + k]
            faces += [(q[0], q[1], q[2]), (q[0], q[2], q[3])]
    for end, way, first in ((0, -ways[0], 0), (-1, ways[-1], (len(line) - 1) * sides)):
        verts.append(line[end] + way * radii[end])
        faces += [(first + k, first + (k + 1) % sides, len(verts) - 1) for k in range(sides)]
    return hand_mesh(verts, faces)


def thorn_mesh(thorns):
    """Four-sided thorns, each (foot, tip, radius)."""
    verts, faces = [], []
    for a, b, r in thorns:
        a, b = np.asarray(a, float), np.asarray(b, float)
        way = unit(b - a)
        side = unit(np.cross(way, UP if abs(way[2]) < 0.9 else (1.0, 0.0, 0.0)))
        other = np.cross(way, side)
        f = len(verts)
        verts += [a + side * r, a + other * r, a - side * r, a - other * r, b]
        faces += [(f, f + 1, f + 4), (f + 1, f + 2, f + 4), (f + 2, f + 3, f + 4), (f + 3, f, f + 4), (f, f + 2, f + 1), (f, f + 3, f + 2)]
    return hand_mesh(verts, faces)


def chain_mesh(points, long, wide, r, sides=4, turns=8):
    """A chain of thin links along a line, every other one on its edge: a mesh by hand, far fewer triangles than clay."""
    line = np.array(points, float)
    total = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
    n = max(1, round(total[-1] / (long - 2.6 * r)))
    verts, faces = [], []
    half = (long - wide) / 2
    for i in range(n):
        s = (i + 0.5) * total[-1] / n
        at = np.array([np.interp(s, total, line[:, k]) for k in range(3)])
        way = unit([np.interp(s + 2, total, line[:, k]) - np.interp(s - 2, total, line[:, k]) for k in range(3)])
        flat = np.cross(way, UP)
        flat = unit(flat) if np.linalg.norm(flat) > 0.05 else np.array((1.0, 0.0, 0.0))
        across = flat if i % 2 else unit(np.cross(flat, way))
        other = np.cross(way, across)
        first = len(verts)
        for j in range(turns):
            a = 2 * math.pi * (j + 0.5) / turns
            out = math.cos(a) * across + math.sin(a) * way
            mid = at + out * (wide / 2) + way * (half if math.sin(a) > 0 else -half)
            for k in range(sides):
                b = 2 * math.pi * k / sides
                verts.append(mid + (out * math.cos(b) + other * math.sin(b)) * r)
        for j in range(turns):
            for k in range(sides):
                q = [first + j * sides + k, first + ((j + 1) % turns) * sides + k, first + ((j + 1) % turns) * sides + (k + 1) % sides,
                     first + j * sides + (k + 1) % sides]
                faces += [(q[0], q[1], q[2]), (q[0], q[2], q[3])]
    return hand_mesh(verts, faces)


# --- Rings worn as bracelets ----------------------------------------------------

def ember_ring(it):
    it.look()
    it.scale = 0.00072
    view = view_of((0.53, 0.67, -0.52), (-0.24, 0.71, 0.66))
    c = it.clay((-106, -106, -60), (106, 140, 60), 1.6)
    c.melt(C.band(O, UP, 85, 38, 21, soft=5.0))
    for u in (-15, 15):
        c.melt(C.hoop((0, 0, u), UP, 94.5, 3.6), 2.0)
    # The setting and the stone, both eight-sided.
    c.melt(C.spun((0, 80, 0), (0, 112, 0), [(0, 38), (0.6, 50), (1, 47)], flats=8), 4.0)
    c.cut(C.spun((0, 107, 0), (0, 130, 0), [(0, 38), (1, 40)], flats=8), 1.0)
    c.melt(C.spun((0, 101, 0), (0, 127, 0), [(0, 38), (0.3, 37), (0.75, 26), (1, 19)], flats=8))
    it.part("", c, 1300, O)
    it.fit(*view, 1.0, 12, 22, reach=(9, 9, 7, 0.1, 10, 10, 0.0))
    it.mirrors = round_mirrors()
    it.glow = [([(76, 80), (93, 55), (132, 46), (158, 60), (158, 90), (134, 111), (96, 112), (76, 99)], 0.85, 0.45)]
    it.smooth = 30.0
    # The flames of the picture, where they lick the band.
    it.card("_flame", (146, 4, 228, 114), P(190, 88, 0), 8, keep=[(148, 46), (170, 26), (188, 4), (200, 20), (226, 70),
                                                              (228, 110), (206, 104), (196, 76), (178, 62), (158, 58)])
    it.card("_flame", (28, 72, 74, 196), P(55, 165, 55), 55, keep=[(36, 74), (52, 84), (56, 120), (72, 140), (64, 196),
                                                               (44, 180), (30, 140)])


def rime_ring(it):
    it.look()
    it.scale = 0.00072
    view = view_of((0.53, 0.67, -0.52), (-0.24, 0.71, 0.66))
    seen = K.View(*view, 1.0, 4, 12)
    c = it.clay((-135, -135, -72), (135, 165, 72), 1.7)
    c.melt(C.band(O, UP, 85, 32, 20, soft=6.0))
    # The setting and the crystal that stands in it, a little one beside it.
    c.melt(C.spun((0, 80, 0), (0, 106, 0), [(0, 34), (0.6, 43), (1, 41)], flats=8), 4.0)
    c.melt(C.spun((0, 98, 0), (0, 160, 0), [(0, 36), (0.42, 39), (0.72, 26), (1, 2)], flats=6))
    c.melt(C.spike((30, 92, 6), (50, 128, 20), 17, 1.5))
    # Clusters of ice where the picture has them, icicles under it.
    for px, py, long, r, lift in ((52, 118, 48, 15, 8), (66, 100, 30, 11, 30), (175, 50, 52, 15, 14), (196, 66, 36, 12, -4),
                                  (160, 40, 30, 10, 26)):
        a = angle_at(seen, 95, px, py)
        root = round_the(88, a, 0)
        c.melt(C.spike(root, round_the(88 + long, a + 4, lift), r, 1.0), 2.0)
        c.melt(C.spike(root, round_the(82 + long * 0.6, a - 16, lift * 0.3 - 6), r * 0.75, 0.8), 2.0)
    for k, (deg, long) in enumerate(((150, 26), (176, 40), (205, 24), (240, 30), (285, 22), (115, 20))):
        c.melt(C.spike(round_the(88, deg, -8), round_the(92, deg + 3, -20 - long), 9.5, 0.8), 2.0)
    it.part("", c, 1700, O)
    it.fit(*view, 1.0, 4, 12, reach=(9, 9, 7, 0.1, 10, 10, 0.0))
    it.mirrors = round_mirrors()
    it.glow = [([(94, 20), (130, 30), (164, 62), (150, 88), (122, 96), (97, 82), (90, 50)], 0.6, 0.6)]
    it.smooth = 24.0


def storm_ring(it):
    it.look(drop=[[(48, 0), (210, 0), (210, 66), (48, 66)]])
    it.scale = 0.00072
    view = view_of((0.53, 0.67, -0.52), (0.0, 0.62, 0.78))
    c = it.clay((-108, -108, -60), (108, 135, 60), 1.6)
    c.melt(C.band(O, UP, 85, 44, 20, soft=3.0))
    for u in (-8, 8):
        c.cut(C.hoop((0, 0, u), UP, 96.5, 2.8))
    c.melt(C.spun((0, 80, 0), (0, 116, 0), [(0, 38), (0.55, 50), (1, 47)], flats=8), 3.0)
    c.cut(C.spun((0, 110, 0), (0, 130, 0), [(0, 36), (1, 37)], flats=8), 1.0)
    it.part("", c, 1000, O)
    it.fit(*view, 1.0, -2, 28, reach=(9, 9, 7, 0.1, 10, 10, 0.0))
    # A dark face, and the bolt standing proud in it.
    d = it.clay((-42, 104, -42), (42, 118, 42), 1.4)
    d.melt(C.spun((0, 106, 0), (0, 113, 0), [(0, 37), (1, 36)], flats=8))
    it.part("", d, 120, O, ((99, 103), 2.0, "storm_ring"))
    b = it.clay((-34, 108, -48), (34, 134, 48), 1.0)
    bolt = [(5, 36), (-21, -3), (-5, -3), (-10, -36), (21, 8), (5, 8), (16, 36)]
    b.melt(C.plate([(128 + x * 1.08, 128 - u * 1.08) for x, u in bolt], 111, 126, soft=1.0))
    it.part("", b, 180, O, ((119, 86), 3, "storm_ring"))
    # The cloud over the ring, held by two small bolts.
    cl = it.clay((-72, 66, 20), (72, 140, 116), 1.7)
    for at, r in (((-36, 100, 68), 23), ((-10, 104, 82), 29), ((22, 100, 78), 26), ((44, 98, 64), 19), ((4, 108, 66), 27),
                  ((-18, 92, 66), 24)):
        cl.melt(C.ball(at, r), 5.0)
    cl.trim(lambda x, y, z: 56 - z, 3.0)
    it.part("", cl, 460, O, ((112, 34), 17, "storm_ring"))
    z = it.clay((-60, 92, 18), (60, 122, 64), 1.1)
    for s in (-1, 1):
        z.melt(C.tube([(s * 22, 104, 58), (s * 34, 108, 45), (s * 24, 109, 37), (s * 36, 110, 24)], 3.6, 1))
    it.part("", z, 140, O, ((119, 86), 3, "storm_ring"))
    it.mirrors = round_mirrors()
    it.smooth = 32.0
    glows(it, lambda r, g, b: (r > 0.78) & (g > 0.66) & (b < 0.66), 0.95)


ITEMS.update(ember_ring=ember_ring, rime_ring=rime_ring, storm_ring=storm_ring)


def hollow_ring(it):
    """A great band of old bronze round the limb, and on it, facing out, the ring of the picture with the void inside."""
    it.look()
    it.scale = 0.0005
    it.at = P(128, 128, -141)
    a = np.asarray(it.at)
    c = it.clay(a + (-144, -144, -44), a + (144, 140, 44), 2.0)
    c.melt(C.band(a, UP, 122, 66, 26, soft=8.0))
    # The seat of the portal, one with the band.
    c.melt(C.box(a + (0, 124, 0), (60, 12, 36), soft=10.0), 6.0)
    it.part("", c, 620, a, ((184, 150), 2.0, "ember_ring"))
    for u in (-26, 26):
        h = it.clay(a + (-148, -148, u - 10), a + (148, 148, u + 10), 1.8)
        h.melt(C.hoop(a + (0, 0, u), UP, 135, 5.5))
        it.part("", h, 220, a, ((136, 212), 2.0, "ember_ring"))
    r = it.clay((-120, -30, -135), (120, 60, 135), 1.8)
    outer = [(134, 8), (172, 16), (203, 40), (224, 75), (233, 118), (229, 160), (210, 201), (180, 231), (146, 246), (108, 245),
             (72, 229), (44, 197), (28, 160), (23, 120), (31, 80), (50, 46), (80, 21), (108, 10)]
    hole = [(170, 30), (196, 50), (213, 85), (219, 125), (214, 165), (197, 200), (170, 224), (141, 231), (116, 220), (97, 194),
            (87, 155), (87, 115), (97, 78), (116, 48), (142, 31)]
    r.melt(C.plate(outer, -16, 26, soft=9.0))
    r.cut(C.plate(hole, 2, 50, soft=2.0), 2.0)
    it.part("", r, 660, a)
    d = it.clay((-60, -12, -120), (110, 22, 120), 1.6)
    d.melt(C.pillow(hole, 7, 0.0, wide=40, front=0.7, back=1.0))
    it.part("", d, 200, a)
    it.mirrors = [K.same, K.mirrored(1, 4.0)]
    it.glow = [(hole, 0.75, 0.3)]
    it.smooth = 40.0
    it.relief = 0.35


def seventh_bead(it):
    it.look()
    it.scale = 0.00072
    c = it.clay((-140, -140, -40), (140, 160, 40), 1.6)
    angles = (42, 81, 128, -128, -81, -42)
    big = 98
    c.melt(C.hoop(O, UP, big, 6.5))
    it.part("", c, 260, O, ((128, 36), 3))
    for deg in angles:
        b = it.clay(np.array(round_the(big, deg)) - 30, np.array(round_the(big, deg)) + 30, 1.4)
        b.melt(C.ball(round_the(big, deg), 25))
        for u in (-1, 1):
            b.melt(C.hoop(round_the(big, deg), (math.cos(math.radians(deg)), -math.sin(math.radians(deg)), 0), 9, 4.5), 2.0)
        it.part("", b, 190, O)
    g = it.clay((-46, 62, -46), (46, 152, 46), 1.4)
    g.melt(C.ball((0, big + 9, 0), 35))
    g.chisel(34, 0.55, (1.5, 3.0), 3)
    it.part("", g, 420, O)
    it.fit(0, 49, 0, 1.0, 0, -18, reach=(6, 9, 3, 0.1, 8, 8, 0.0))
    it.mirrors = [K.same] + [K.spun_round(O, UP, d) for d in (39, -39, 47, -47, 90, -90, 180)] + [K.mirrored(2)]
    it.glow = [([(96, 160), (128, 152), (160, 160), (168, 188), (150, 214), (108, 214), (90, 188)], 0.35, 0.6)]
    it.smooth = 24.0
    it.relief = 0.2


ITEMS.update(hollow_ring=hollow_ring, seventh_bead=seventh_bead)


def traitors_ring(it):
    """The gold snake is the bracelet: its head in front, biting itself, the bone strapped across."""
    it.look(drop=[[(98, 24), (140, 24), (140, 36), (98, 36)]])
    it.scale = 0.0007
    R = 90.0
    it.at = P(135, 96, -R)
    a = np.asarray(it.at)
    c = it.clay(a + (-112, -112, -22), a + (112, 112, 22), 1.5)
    c.melt(C.hoop(a, UP, R, 15.0, tall=1.15))
    for k in range(30):
        deg = 12 * k
        c.cut(C.hoop(round_the(R, deg, at=a), (math.cos(math.radians(deg)), -math.sin(math.radians(deg)), 0.35), 16.0, 1.8))
    it.part("", c, 700, a, ((145, 49), 4))
    h = it.clay((-36, -18, 24), (50, 38, 96), 1.1)
    head = [(100, 72), (101, 56), (108, 45), (120, 38), (135, 37), (147, 43), (156, 51), (168, 57), (172, 66), (169, 73),
            (158, 76), (170, 84), (164, 93), (150, 101), (138, 99), (128, 88), (114, 82), (104, 80)]
    mouth = [(132, 76), (176, 74), (176, 83), (150, 84)]
    h.melt(C.pillow(head, 22, 6.0, wide=22, front=1.0, back=1.0))
    h.cut(C.plate(mouth, -30, 44, soft=1.0), 1.0)
    for s in (-1, 1):
        h.melt(C.ball((0, 6 + 17 * s, 68), 6.5), 1.5)
    for x, y in ((157, 75), (165, 75)):
        h.melt(C.spike(P(x, y, 17), P(x - 1, y + 13, 16), 3.6, 0.6), 0.8)
    it.part("", h, 660, a)
    b = it.clay((-116, -42, -122), (134, 40, 118), 1.6)

    def back(x):
        return -10.0 - (x * x) / 420.0
    pts = [(x - 128.0, back(x - 128.0), 128.0 - y) for x, y in ((48, 204), (86, 171), (127, 133), (170, 92), (212, 52))]
    b.melt(C.tube(pts, [13.0, 12.0, 15.0, 12.0, 13.0], 4), 3.0)
    for x, y, r in ((33, 199, 16), (51, 221, 16), (194, 34, 16), (226, 57, 16)):
        b.melt(C.ball((x - 128.0, back(x - 128.0), 128.0 - y), r), 6.0)
    it.part("", b, 560, a)
    it.mirrors = [K.same, K.mirrored(1, 4.0), K.mirrored(1, -14.0), K.spun_round(a, UP, 180)]
    it.glow = [([(117, 56), (127, 52), (137, 58), (128, 66), (118, 63)], 0.95, 0.4)]
    it.smooth = 45.0


def black_ribbon(it):
    """A tied band: the bow in front with its silver eye, the two ends hanging."""
    it.look()
    it.scale = 0.00065
    R = 92.0
    it.at = P(128, 77, -R)
    a = np.asarray(it.at)

    def wrap(x, up):
        return -(x * x) / 260.0
    c = it.clay(a + (-112, -112, -24), a + (112, 112, 24), 1.5)
    c.melt(C.band(a, UP, R, 30, 9, soft=3.0))
    it.part("", c, 480, a, ((45, 60), 9))
    w = it.clay((-130, -82, -10), (130, 32, 122), 1.6)
    left = [(108, 56), (86, 40), (52, 17), (31, 12), (20, 32), (12, 62), (11, 88), (16, 112), (25, 129), (46, 132),
            (74, 120), (108, 98)]
    right = [(256 - x, y) for x, y in left]
    for loop, s in ((left, -1), (right, 1)):
        w.melt(C.pillow(loop, 13, 2.0, wide=18, front=1.0, back=0.7, bend=wrap))
        # The folds that run into the knot.
        for y0, y1 in ((36, 68), (110, 90)):
            w.cut(C.tube([(s * 66, 16 + wrap(66, 0), 128.0 - y0), (s * 26, 17, 128.0 - y1)], [8.0, 3.0]), 6.0)
    it.part("", w, 960, a)
    m = it.clay((-36, -8, 18), (36, 36, 90), 1.0)
    m.melt(C.spun((0, -2, 51), (0, 24, 51), [(0, 28), (0.8, 28), (1, 24)]), 2.0)
    m.cut(C.hoop((0, 24, 51), (0, 1, 0), 19, 2.2))
    it.part("", m, 300, a)
    it.mirrors = [K.same, K.mirrored(1, 0.0), K.mirrored(1, -28.0)]
    tails = [(90, 106), (167, 107), (193, 160), (221, 217), (184, 204), (164, 244), (148, 200), (128, 132), (108, 200),
             (92, 244), (72, 204), (34, 217), (62, 160)]
    it.cloth("_flap", (32, 100, 224, 246), P(128, 106, 4), 4, keep=tails, cols=8, rows=8, level=0.4)


def vow_open_wound(it):
    """The arm wound in linen, the rest of the roll still on it with the needle through."""
    it.look()
    it.scale = 0.00058
    R = 98.0
    it.at = P(132, 112, -R)
    a = np.asarray(it.at)
    for k, (up, lean, wide) in enumerate(((-30, 0.11, 30), (-4, -0.09, 34), (25, 0.07, 30))):
        c = it.clay(a + (-116, -116, up - 36), a + (116, 116, up + 36), 1.7)
        c.melt(C.band(a + (0, 0, up), (lean, 0.04, 1), R, wide, 9 + k, soft=2.5))
        it.part("", c, 280, a, ((64, 178), 9))
    roll_b = np.array((82.0, 66.0, 10.0))
    axis = unit((0.63, 0.66, -0.4))
    roll_a = roll_b - axis * 112
    r = it.clay((-56, -46, -60), (138, 118, 112), 1.5)
    r.melt(C.spun(roll_a, roll_b, [(0, 40), (0.08, 50), (0.55, 53), (0.92, 51), (1, 46)]))
    for big in (15, 28, 40):
        r.cut(C.hoop(roll_b + axis * 1.0, axis, big, 3.0))
    r.cut(C.spike(roll_b + axis * 10, roll_b - axis * 16, 8, 7))
    for t in (0.32, 0.72):
        r.cut(C.hoop(roll_a + axis * 112 * t, axis, 54, 2.2))
    it.part("", r, 700, a)
    t = it.clay((-124, -40, -108), (48, 40, 10), 1.3)
    tail = [(10, 170), (48, 154), (96, 122), (150, 134), (172, 160), (142, 190), (136, 201), (113, 231), (88, 213),
            (96, 197), (56, 193), (42, 183)]
    t.melt(C.plate(tail, -2, 7, soft=2.0, bend=lambda x, up: -((x + 20) * (x + 20)) / 330.0))
    it.part("", t, 300, a)
    n = it.clay((-62, 30, -52), (86, 112, 112), 0.9)
    tip = np.array(P(77, 167, 46))
    end = np.array(P(187, 50, 92))
    n.melt(C.spike(tip, P(140, 100, 96), 0.8, 5.0))
    n.melt(C.spike(P(140, 100, 96), end, 5.0, 4.6))
    eye = unit(np.array(P(202, 27, 88)) - end)
    n.melt(C.link(end + eye * 17, eye, (1, 0, 1), 38, 16, 4.6), 1.5)
    it.part("", n, 340, a, ((184, 53), 1.5))
    it.mirrors = [K.same, K.mirrored(1, 2.0), K.mirrored(1, 20.0)]
    it.smooth = 45.0


ITEMS.update(traitors_ring=traitors_ring, black_ribbon=black_ribbon, vow_open_wound=vow_open_wound)


# --- The waist, the arm and the legs -------------------------------------------

def shared_agony(it):
    """A chain round the waist, three skulls hanging at the back: the picture is seen from behind."""
    it.look()
    it.scale = 0.0011
    R, k = 152.0, 1.32
    hang = -74.0
    it.view = K.View(180, 0, 0, 1.0 / k, 3.0, 59 + hang / k)

    def drop(deg):
        return -11.0 * (1.0 - math.cos(math.radians(deg)))
    path = [round_the(R, d, drop(d)) for d in range(0, 364, 6)]
    it.part("", chain_mesh(path, 56, 32, 6.6, 4, 6), 0, O, ((136, 44), 12))

    def outline(points):
        return [(128 + (x - 131) * k, 128 + (y - 187) * k) for x, y in points]

    def stand(deg, up):
        a = math.radians(deg)
        return C.frame(round_the(R + 18, deg, up), (math.cos(a), -math.sin(a), 0), UP)
    skull = [(130, 132), (146, 135), (159, 144), (166, 160), (164, 178), (167, 187), (160, 197), (155, 201), (155, 214), (151, 230),
             (142, 241), (132, 243), (121, 241), (112, 230), (108, 214), (108, 200), (99, 192), (97, 178), (97, 160), (104, 144),
             (116, 135)]
    stands = [stand(180, hang), stand(137, hang + 12), stand(223, hang + 12)]

    def sized(at, r):
        return C.ball(np.array(at) * k, np.array(r) * k)
    made = []
    for m in stands:
        c = it.clay(np.array(m.translation) - 90, np.array(m.translation) + 90, 1.7)
        shapes = [C.pillow(outline(skull), 27 * k, 0.0, wide=30 * k, front=1.0, back=0.8), sized((0, -4, 30), (32, 30, 30))]
        c.melt(C.posed(shapes, m), 5.0)
        holes = [sized((s * 17, 27, 9), (12.5, 14, 11)) for s in (-1, 1)]
        holes.append(C.spike((0, 27 * k, 1 * k), (0, 27 * k, -10 * k), 3.0 * k, 6.0 * k))
        holes.append(C.plate(outline([(115, 207), (148, 207), (145, 231), (118, 231)]), 10 * k, 60 * k, soft=4.0))
        c.cut(C.posed(holes, m), 2.5)
        teeth = []
        for x in (-12, -4, 4, 12):
            teeth.append(C.spike(np.array((x, 19, -18)) * k, np.array((x, 20, -28)) * k, 4.2 * k, 1.8 * k))
            teeth.append(C.spike(np.array((x * 0.85, 17, -47)) * k, np.array((x * 0.85, 18, -38)) * k, 3.8 * k, 1.8 * k))
        c.melt(C.posed(teeth, m), 0.8)
        made.append(it.part("", c, 330, O))
    # Each skull as the middle one; what the picture does not show of a skull, its crown and sides, is turned to the front.
    mid = stands[0]
    ways = [K.same]
    ways += [K.spun_round(mid.translation, (1, 0, 0), d) for d in (50, -50, 100)]
    ways += [K.spun_round(mid.translation, UP, d) for d in (55, -55)]
    ways += [K.mirrored(1, mid.translation.y)]
    it.mirrors = []
    for i, m in enumerate(stands):
        home = near(mid.translation, 96)
        for way in ways:
            step = way if i == 0 else K.both(moved(m, mid), way)
            it.mirrors.append(step if i == 0 and way is K.same else K.where(step, home))

    def forehead(local):
        at = np.asarray(mid.translation)
        x = at[0] - np.clip(local[:, 0] * 0.3 + local[:, 1] * 0.12, -16, 16)
        up = at[2] + 22 * k + np.clip(local[:, 2] * 0.12, -8, 8)
        return np.stack([x, np.full(len(local), at[1] - 60), up], 1)
    for i, m in enumerate(stands):
        it.mirrors.append(K.where(pressed(made[0], m, forehead), near(mid.translation, 96)))
    it.smooth = 45.0
    it.relief = 0.3
    glows(it, lambda r, g, b: (r > 0.72) & (b < 0.36) & (r - g > 0.14), 0.55, 0.86)
    glows(it, lambda r, g, b: (r > 0.72) & (g > 0.66) & (b > 0.45), 0.0, 0.88)  # the bone, a tone down


def leech_vines(it):
    """Two whole thorned vines wound round the thigh, crossing each other, and three round mouths on short necks."""
    it.look(drop=[[(198, 148), (222, 148), (222, 178), (198, 178)]])
    it.scale = 0.001
    R = 70.0
    it.at = P(128, 136, -R)
    a = np.asarray(it.at)
    light, mid, thorn = ((132, 180), 1.6), ((180, 172), 1.6), ((146, 153), 1.5)
    thorns = []
    # (where it starts, turns and which way, from how high, how far up, how thick, its green)
    for start, turns, low, rise, thick, patch in ((-160, 1.75, -48.0, 90.0, 14.0, light), (20, -1.6, -54.0, 74.0, 12.5, mid)):
        n = 38

        def at(t, out=0.0, up=0.0, start=start, turns=turns, low=low, rise=rise):
            wave = 4.0 * math.sin(t * abs(turns) * 2 * math.pi * 1.5)
            curl = max(0.0, (t - 0.82) / 0.18) ** 2 + max(0.0, (0.12 - t) / 0.12) ** 2
            return np.array(round_the(R + wave + out + 20 * curl, start + 360 * turns * t, low + rise * t + up + 16 * curl, a))
        ts = [k / n for k in range(n + 1)]
        radii = [max(thick * min(1.0, 0.3 + t / 0.2, 0.2 + (1 - t) / 0.3), 2.4) for t in ts]
        it.part("", tube_mesh([at(t) for t in ts], radii), 0, a, patch)
        for k in range(3, n - 3, 3):
            t = k / n
            lean = (1, -1, 0.2)[k // 3 % 3]
            foot = at(t, radii[k] * 0.55, lean * radii[k] * 0.6)
            thorns.append((foot, at(t + 0.012, radii[k] + 15, lean * 20), 5.6))
    it.part("", thorn_mesh(thorns), 0, a, thorn)
    # The mouths, each where the picture has it: the neck curls out of a vine, the maw alone takes the picture.
    heads = (((167, 63, 16), 6.0, 24.0), ((40, 132, 10), -68.0, -12.0), ((218, 131, 10), 68.0, -16.0))
    for (px, py, out), deg, up in heads:
        head = np.array(P(px, py, out))
        root = np.array(round_the(R, deg, up, a))
        back = head - (0, 17, 0)
        bend = (root + back) / 2 + unit(root - (a[0], a[1], root[2])) * 16 + (-30 if py < 100 else 0, 0, 14)
        pts = [(1 - t) ** 2 * root + 2 * t * (1 - t) * bend + t * t * back for t in np.linspace(0, 1, 8)]
        it.part("", tube_mesh(pts, np.linspace(8.5, 12.0, 8)), 0, a, light)
        cup = it.clay(head - 40, head + 40, 1.2)
        cup.melt(C.spun(head - (0, 20, 0), head + (0, 6, 0), [(0, 11), (0.6, 21), (0.9, 23), (1, 21)]))
        cup.cut(C.spun(head - (0, 8, 0), head + (0, 14, 0), [(0, 15), (1, 17)]), 1.0)
        it.part("", cup, 150, a, light)
        maw = it.clay(head - 26, head + 26, 0.9)
        maw.melt(C.spun(head - (0, 10, 0), head - (0, 4, 0), [(0, 16), (1, 16)]))
        for k in range(7):
            t = 2 * math.pi * (k + 0.5) / 7
            ring = np.array((math.cos(t), 0.0, math.sin(t)))
            maw.melt(C.spike(head + ring * 14 - (0, 4, 0), head + ring * 6 + (0, 3, 0), 3.6, 0.6), 0.5)
        it.part("", maw, 130, a)
    it.mirrors = [K.same]
    it.smooth = 65.0
    it.relief = 0.3


def dash_ward(it):
    """A blade of a shield on the forearm, and the two ghosts of it the dash leaves behind."""
    it.look()
    it.scale = 0.0011
    it.at = P(92, 134, -6)
    shield = [(90, 24), (128, 45), (166, 73), (158, 90), (152, 120), (138, 160), (119, 199), (86, 222), (51, 243), (30, 207),
              (13, 173), (14, 128), (18, 90), (24, 48), (55, 36)]
    inner = [(89, 40), (122, 58), (148, 78), (138, 118), (125, 157), (108, 191), (80, 210), (54, 225), (38, 196), (26, 168),
             (27, 126), (30, 88), (36, 56), (60, 50)]

    def bow(x, up):
        return -((x + 40) * (x + 40)) / 420.0
    c = it.clay((-124, -48, -122), (46, 40, 112), 1.5)
    c.melt(C.plate(shield, -4, 14, soft=4.0, bend=bow))
    c.cut(C.plate(inner, 9, 40, soft=2.0, bend=bow), 1.0)
    # The ridge down the middle and the plates that step up to it.
    c.melt(C.tube([(x - 128.0, 8 + bow(x - 128.0, 0) + 5, 128.0 - y) for x, y in ((90, 36), (78, 100), (68, 164), (54, 228))],
                  [5.0, 9.0, 8.0, 3.0]), 9.0)
    for y in (116, 168):
        line = [(27, y - 14), (45, y - 2), (72, y + 6), (108, y - 12), (148, y - 34)]
        c.cut(C.tube([(x - 128.0, 14 + bow(x - 128.0, 0), 128.0 - v) for x, v in line], 3.6), 1.0)
    for x, y in ((31, 54), (89, 35), (152, 77), (19, 168), (48, 227), (116, 192)):
        c.melt(C.ball((x - 128.0, 14 + bow(x - 128.0, 0), 128.0 - y), 6.5))
    it.part("", c, 1300, it.at)
    # The two ghosts: a bright rim round a dim pane, each tucked behind the one before.
    for k, (dx, dy, out) in enumerate(((34, -6, -10), (66, -15, -17))):
        rim = [(x + dx, y + dy) for x, y in shield]
        pane = [(x + (90 - x) * 0.13, y + (130 - y) * 0.13) for x, y in rim]
        g = it.clay((-124, out - 46, -112), (130, out + 14, 130), 1.8)
        g.melt(C.plate(rim, out, out + 8, soft=2.0, bend=bow))
        g.cut(C.plate(pane, out - 10, out + 30, soft=1.0, bend=bow))
        it.part("", g, 190, it.at, ((216 - 4 * k, 62 + 8 * k), 1.6))
        f = it.clay((-124, out - 46, -112), (130, out + 14, 130), 2.0)
        f.melt(C.plate([(x + (90 - x) * 0.08, y + (130 - y) * 0.08) for x, y in rim], out + 1, out + 5, soft=1.0, bend=bow))
        it.part("", f, 90, it.at, ((174 + 26 * k, 190 - 62 * k), 3))
    it.mirrors = [K.same, K.mirrored(1, 0.0)]
    it.smooth = 30.0
    glows(it, lambda r, g, b: (b > 0.6) & (r > 0.45) & (b - g > 0.14), 0.12, 0.66)


ITEMS.update(shared_agony=shared_agony, leech_vines=leech_vines, dash_ward=dash_ward)


def heavy_stance(it):
    """The greave of the picture's boot round the shin, its pointed cop over the knee end."""
    it.look()
    it.scale = 0.0019
    it.at = P(176, 100, 0)
    a = np.asarray(it.at)
    R = 38.0

    def wrap(x, up):
        return np.sqrt(np.maximum(R * R - (x - a[0]) ** 2, 25.0)) - R
    plate = [(168, 32), (203, 53), (201, 86), (214, 99), (215, 110), (204, 124), (200, 140), (213, 155), (210, 167), (180, 172),
             (151, 163), (146, 153), (157, 140), (158, 112), (150, 90), (143, 82), (143, 46)]
    c = it.clay(a + (-46, -42, -76), a + (46, 26, 74), 0.9)
    c.melt(C.plate(plate, -3, 5, soft=2.0, bend=wrap))
    cop = [(168, 35), (199, 54), (197, 84), (173, 102), (146, 81), (146, 48)]
    mid = P(172, 66, 0)
    c.melt(C.plate(cop, 2, 10, soft=2.0, bend=wrap), 1.0)
    # The cop's facets: four slopes to a point.
    for x, y in ((150, 52), (196, 56), (172, 40), (173, 96)):
        c.melt(C.spike((mid[0], 14, mid[2]), (x - 128.0, 7 + float(wrap(x - 128.0, 0)), 128.0 - y), 4.5, 2.0), 3.0)
    for x, y in ((149, 147), (207, 101), (205, 158)):
        c.melt(C.ball((x - 128.0, 4 + float(wrap(x - 128.0, 0)), 128.0 - y), 3.6))
    for y in (124, 146):
        c.cut(C.tube([(x - 128.0, 5 + float(wrap(x - 128.0, 0)), 128.0 - v) for x, v in ((154, y - 4), (176, y + 5), (204, y - 6))], 1.5), 0.6)
    it.part("", c, 1000, a)
    # The leather of the boot: a cuff under the cop and two straps, round the leg.
    axis = a + (0, -R + 2, 0)
    for y, wide, thick in ((60, 22, 7), (118, 12, 7), (152, 12, 7)):
        s = it.clay(axis + (-50, -50, 100 - y - 16), axis + (50, 50, 100 - y + 16), 1.0)
        s.melt(C.band(axis + (0, 0, 100 - y), UP, R - 1, wide, thick, soft=2.0))
        it.part("", s, 270, a, ((45, 59), 1.5, "static_soles"))
    it.mirrors = [K.same, K.mirrored(1, -1.0), K.mirrored(1, -12.0)]
    it.smooth = 30.0


def lame(foot, rear, front, wide, high, thick, along, sides=14, span=(0.0, math.pi), cap=False):
    """A domed plate arched over the foot, open below: from rear(across, -1..1) to front along it, wide(o) its half width and
    high(o) its height over `foot`. cap: closed at the front, round a toe."""
    def point(a, o, inset):
        c, n = math.cos(a), math.sin(a)
        return ((wide(o) - inset) * math.copysign(abs(c) ** 0.77, c), o, foot + (high(o) - inset) * abs(n) ** 0.77)
    angles = [span[0] + (span[1] - span[0]) * i / sides for i in range(sides + 1)]
    verts = []
    for inset, end in ((0.0, front), (thick, front - thick if cap else front)):
        for a in angles:
            c = math.cos(a)
            back = rear(math.copysign(abs(c) ** 0.77, c))
            verts += [point(a, back + (end - back) * j / along, inset) for j in range(along + 1)]
    row, half = along + 1, (sides + 1) * (along + 1)
    at = lambda i, j, deep=0: deep * half + i * row + j
    quads = []
    for i in range(sides):
        for j in range(along):
            quads += [[at(i, j, d), at(i + 1, j, d), at(i + 1, j + 1, d), at(i, j + 1, d)] for d in (0, 1)]
        ends = (0,) if cap else (0, along)
        quads += [[at(i, j), at(i + 1, j), at(i + 1, j, 1), at(i, j, 1)] for j in ends]
    for i in (0, sides):
        quads += [[at(i, j), at(i, j + 1), at(i, j + 1, 1), at(i, j, 1)] for j in range(along)]
    faces = [t for q in quads for t in ((q[0], q[1], q[2]), (q[0], q[2], q[3]))]
    if cap:
        for d in (0, 1):
            faces += [(at(0, along, d), at(i, along, d), at(i + 1, along, d)) for i in range(1, sides)]
        a, b, c, d = at(0, along), at(sides, along), at(sides, along, 1), at(0, along, 1)
        faces += [(a, b, c), (a, c, d)]
    return hand_mesh(verts, faces)


def weathered(it, which, tint, mottle=0.0, rust=0.0, lift=0.0):
    """Shades the paint of these parts (by number) and of no other: a tint, soft uneven blotches, spots of rust, and light
    falling from above (lift), so that a plate painted from a small patch does not look like plastic."""
    bake = it._bake_parts

    def shaded():
        out = bake()
        image = out["image"]
        tile = image.shape[0]
        gain = np.ones((tile, tile, 3))
        done = np.zeros((tile, tile), bool)
        for i in which:
            who, bary, _ = K.raster(out["uv%d" % i] * tile, tile)
            here = who >= 0
            p = np.einsum("ij,ijk->ik", bary[here], out["pos%d" % i].reshape(-1, 3, 3)[who[here]]) * 1000.0  # mm
            nor = np.einsum("ij,ijk->ik", bary[here], out["nor%d" % i].reshape(-1, 3, 3)[who[here]])
            def blot(size, turn):
                q = p @ np.array([[0.8, 0.36, -0.48], [-0.6, 0.48, -0.64], [0.0, 0.8, 0.6]]) / size + turn
                return (np.sin(q[:, 0] + 1.7 * np.sin(q[:, 1])) + np.sin(q[:, 1] * 1.3 + 1.9 * np.sin(q[:, 2]))
                        + np.sin(q[:, 2] * 0.7 + 1.5 * np.sin(q[:, 0]))) / 3.0
            g = np.tile(np.asarray(tint, float), (len(p), 1))
            g *= (1.0 + mottle * np.clip(blot(5.0, 0.0) * 2.0, -1, 1) + lift * nor[:, 1])[:, None]
            spot = np.clip((blot(4.2, 2.4) - 0.4) / 0.25, 0, 1)[:, None] * rust
            g = g * (1 - spot) + g * np.array((1.02, 0.7, 0.52)) * spot
            gain[here] = g
            done |= here
        for _ in range(3):  # past the seams
            for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
                new = ~done & np.roll(done, (dy, dx), (0, 1))
                gain[new] = np.roll(gain, (dy, dx), (0, 1))[new]
                done |= new
        image[..., :3] = np.clip(image[..., :3] * gain, 0, 1)
        return out
    it._bake_parts = shaded


def hunter_step(it):
    """A cap of armour over the front half of a shoe: three domed lames stepping back from the toes, open behind, a strap
    down each side, the four claws of the picture's boot ahead."""
    it.look(plain=True)
    it.scale = 0.00092
    px = lambda mm: mm / 0.92
    foot = px(-30.0)
    edge = ((104, 105), 2.0)
    n = 0.77  # how square the arch is: the shoe's corners stay inside

    def toe(o, full):  # rounds the front plate over the toes
        u = min(max((o - px(44.0)) / px(28.0), 0.0), 0.9)
        return (1.0 - u ** 3) ** full

    # (rear edge, front edge, half width, height at the rear and at the front, steps along, the patch of steel)
    flat = lambda o: (lambda across: o)
    curved = lambda across: px(-72.0 + 20.0 * across * across)
    plates = (
        (flat(px(12.0)), px(72.0), px(58.0), px(46.0), px(46.0), 7, ((90, 121), 2.5), True),
        (flat(px(-28.0)), px(24.0), px(59.0), px(52.0), px(50.0), 3, ((172, 121), 2.0), False),
        (curved, px(-17.0), px(60.0), px(58.0), px(55.0), 4, ((90, 121), 2.5), False),
    )
    shapes = []
    for i, (rear, front, w, h_back, h_front, along, patch, cap) in enumerate(plates):
        start = rear(0.0)
        wide = (lambda o, w=w: w * toe(o, 0.22)) if cap else (lambda o, w=w: w)
        def high(o, start=start, front=front, h_back=h_back, h_front=h_front, cap=cap):
            h = h_back + (h_front - h_back) * min(max((o - start) / (front - start), 0.0), 1.0)
            return h * toe(o, 0.4) if cap else h
        it.part("", lame(foot, rear, front, wide, high, px(4.5), along, cap=cap), 0, O, patch)
        shapes.append((rear, front, wide, high))

    # The lit lips: the torn front edge of the two plates that lap over, and the clean curved rim behind.
    def lip(shape, o_of, r, jag=0.0):
        _, _, wide, high = shape
        line = []
        for k in range(15):
            a = math.pi * k / 14
            c, sn = math.cos(a), math.sin(a)
            across = math.copysign(abs(c) ** n, c)
            o = o_of(across) + (jag if k % 2 else 0.0)
            line.append(((wide(o) - 2.5) * across, o, foot + 3.6 + (high(o) - 4.1) * abs(sn) ** n))
        it.part("", tube_mesh(line, [r] * len(line), 4), 0, O, edge)
    lip(shapes[1], flat(shapes[1][1]), 3.6, px(4.0))
    lip(shapes[2], flat(shapes[2][1]), 3.6)
    lip(shapes[2], curved, 3.6)

    # A leather strap down each side, a rivet at its top.
    for side, span in ((1, (0.0, 0.72)), (-1, (math.pi - 0.72, math.pi))):
        _, _, wide, high = shapes[2]
        strap = lame(foot, flat(px(-45.0)), px(-30.0), lambda o: wide(o) + 1.6, lambda o: high(o) + 1.6, 3.0, 1, 4, span)
        it.part("", strap, 0, O, ((60, 162), 2.0, "static_soles"))
        x = side * (wide(0.0) + 0.5) * abs(math.cos(0.62)) ** n
        up = foot + high(px(-37.5)) * math.sin(0.62) ** n
        it.part("", thorn_mesh([((x, px(-37.5), up), (x + side * 4.0, px(-37.5), up + 3.0), 5.5)]), 0, O, edge)

    # The claws, each out of its own steel socket.
    sockets = it.clay((-66, 62, -20), (66, 86, 6), 1.0)
    for x in (-39, -13, 13, 39):
        sockets.melt(C.box((x * 1.15, 78, -7), (9.8, 8.5, 9.5), soft=3.0))
    it.part("", sockets, 170, O, edge)
    claws = it.clay((-72, 58, -42), (72, 128, 18), 1.0)
    for x in (-39, -13, 13, 39):
        spread = x * 1.14
        claws.melt(C.tube([(spread, 68, -6), (spread * 1.04, 91, -4), (spread * 1.08, 107, -16), (spread * 1.1, 113, -32)],
                          [9.0, 8.0, 5.0, 0.8], 4), 0.8)
    it.part("", claws, 340, O)
    it.view = K.View(-36.9, 57.6, 2.5, 1.225, 21.0, -19.0)  # the claws painted from where the picture's foot is seen
    it.mirrors = [K.same, K.mirrored(0), K.spun_round((0, 0, 0), UP, 60), K.spun_round((0, 0, 0), UP, -60), K.mirrored(2, -8.0)]
    it.smooth = 34.0
    it.relief = 0.7
    # by number: three plates, three lips, then a strap and its rivet on each side, the sockets, the claws
    for plate, light in ((0, 0.7), (1, 0.77), (2, 0.85)):  # each plate its own shade, so that the steps read
        weathered(it, [plate], (light, light * 1.01, light * 1.03), mottle=0.13, rust=0.5, lift=0.16)
    weathered(it, [3, 4, 5], (1.08, 1.1, 1.13), mottle=0.08)
    weathered(it, [6, 8], (1.3, 1.1, 0.92), mottle=0.1)
    weathered(it, [10], (0.82, 0.84, 0.88), mottle=0.08, rust=0.5)
    weathered(it, [11], (0.8, 0.86, 0.94))  # the claws keep the dark blue of the picture's steel




def static_soles(it):
    """The shaft of the picture's boot round the ankle: its front plate, its round joints, its sparks jumping down."""
    it.look()
    it.scale = 0.00085
    R = 74.0
    it.at = P(80, 98, -R)
    a = np.asarray(it.at)
    dark, light, leather = ((166, 40), 2.0), ((144, 46), 2.0), ((48, 72), 2.0)
    c = it.clay(a + (-96, -96, -30), a + (96, 96, 30), 1.4)
    c.melt(C.band(a + (0, 0, 1), UP, R - 2, 42, 15, soft=5.0))
    it.part("", c, 340, a, dark)
    for u, wide in ((-26, 13), (29, 15)):
        s = it.clay(a + (-96, -96, u - 12), a + (96, 96, u + 12), 1.3)
        s.melt(C.band(a + (0, 0, u), UP, R - 2, wide, 16, soft=4.0))
        it.part("", s, 200, a, leather)

    def wrap(x, up):
        return -((x + 47) ** 2) / 110.0

    def on(x, y, out):
        return (x - 128.0, out + float(wrap(x - 128.0, 0)), 128.0 - y)
    plate = [(48, 66), (56, 32), (81, 20), (108, 34), (115, 66), (102, 96), (100, 128), (80, 142), (60, 128), (58, 96)]
    p = it.clay((-96, -34, -26), (0, 34, 114), 1.1)
    p.melt(C.plate(plate, 5, 16, soft=3.0, bend=wrap))
    p.melt(C.tube([on(x, y, 15) for x, y in ((81, 30), (81, 76), (81, 134))], [3.0, 7.0, 2.5]), 8.0)
    it.part("", p, 280, a, light)
    rim = it.clay((-96, -34, -26), (0, 36, 114), 1.0)
    rim.melt(C.tube([on(x, y, 17) for x, y in plate + plate[:1]], 4.6, 1))
    for x, y in ((64, 62), (99, 62), (81, 122)):
        rim.melt(C.ball(on(x, y, 18), 5.0))
    it.part("", rim, 260, a, ((136, 98), 2.0, "hunter_step"))
    for side in (-1, 1):
        at = np.array(round_the(R + 7, 82 * side, 2, a))
        out = unit(at - (a[0], a[1], at[2]))
        d = it.clay(at - 36, at + 36, 1.0)
        d.melt(C.spun(at - out * 6, at + out * 8, [(0, 28), (0.75, 28), (1, 25)]))
        it.part("", d, 110, a, dark)
        k = it.clay(at - 36, at + 36, 1.0)
        k.melt(C.hoop(at + out * 9, out, 18, 5.0))
        k.melt(C.ball(tuple(at + out * 9), 8.5))
        it.part("", k, 150, a, ((136, 98), 2.0, "hunter_step"))
    z = it.clay(a + (-134, -134, -112), a + (134, 134, -20), 1.3)
    for k, (deg, far) in enumerate(((35, 112), (-40, 118), (110, 106), (-112, 108), (180, 100))):
        r0, r1 = R + 3, far
        pts = [round_the(r0, deg, -27, a), round_the(r0 + (r1 - r0) * 0.45, deg + 12, -46, a),
               round_the(r0 + (r1 - r0) * 0.3, deg - 4, -59, a), round_the(r1, deg + 7, -88, a)]
        for i in range(3):
            z.melt(C.spike(pts[i], pts[i + 1], 5.6 - i * 1.5, 4.1 - i * 1.5))
        z.melt(C.spike(pts[1], round_the(r1 * 0.98, deg + 26, -54, a), 2.8, 0.7))
    it.part("", z, 320, a, ((87, 214), 1.0))
    it.mirrors = [K.same]
    it.smooth = 34.0
    it.relief = 0.6
    glows(it, lambda r, g, b: (b > 0.8) & (r > 0.6), 0.45, (0.82, 0.62, 1.0))


def vow_weight(it):
    """An iron on the ankle, and on its short chain the roped stone of the picture."""
    it.look(drop=[[(120, 0), (256, 0), (256, 256), (120, 256), (120, 195), (178, 165), (185, 90), (120, 52)]])
    it.scale = 0.00068
    R = 86.0
    ball = np.array((-37.0, 0.0, 0.0))
    pivot = ball + (0, 0, 196)
    it.at = tuple(pivot - (0, R + 26, -12))
    a = np.asarray(it.at)
    c = it.clay(a + (-112, -112, -36), a + (112, 122, 36), 1.6)
    c.melt(C.band(a, UP, R, 44, 17, soft=4.0))
    for u in (-17, 17):
        c.melt(C.hoop(a + (0, 0, u), UP, R + 8, 4.0), 1.5)
    c.melt(C.box(a + (0, R + 12, -2), (22, 13, 26), soft=6.0), 3.0)
    for deg in (40, -40, 140, -140, 90, -90):
        c.melt(C.ball(round_the(R + 9, deg, 0, a), 7.0))
    it.part("", c, 620, a, ((95, 143), 3, "vow_weight"))
    path = [tuple(pivot + (0, -4, 6)), tuple(pivot + (0, 0, -50)), tuple(ball + (0, 0, 76))]
    it.part("_hang", chain_mesh(path, 44, 26, 6.0, 4, 8), 0, pivot, ((95, 143), 3, "vow_weight"))
    b = it.clay(ball - 96, ball + 96, 1.6)
    b.melt(C.ball(tuple(ball), 80))
    b.chisel(70, 0.55, (2.0, 7.0), 4)
    b.melt(C.spun(ball + (0, 0, 66), ball + (0, 0, 88), [(0, 18), (1, 12)]), 3.0)
    it.part("_hang", b, 620, pivot)
    # The two ropes, along the lines the picture draws them on.
    ropes = (((31, 46), (42, 74), (52, 105), (66, 136), (88, 164), (117, 185), (150, 192)),
             ((18, 172), (32, 152), (55, 135), (82, 121), (110, 106), (140, 95), (170, 99)))
    r = it.clay(ball - 96, ball + 96, 1.2)
    for line in ropes:
        front = []
        for px, py in line:
            x, up = px - 128.0 - ball[0], 128.0 - py - ball[2]
            flat = math.hypot(x, up)
            x, up = (x, up) if flat < 80 else (x * 80 / flat, up * 80 / flat)
            front.append(np.array((x, math.sqrt(max(81.0 ** 2 - x * x - up * up, 0.0)), up)))
        # Round the back: on the same great circle.
        normal = unit(np.cross(unit(front[0]), unit(front[-1])))
        first, last = unit(front[0]), unit(front[-1])
        side = np.cross(normal, last)
        turn = math.atan2(np.dot(first, side), np.dot(first, last)) % (2 * math.pi)
        back = [(last * math.cos(t) + side * math.sin(t)) * 81.0 for t in np.linspace(0, turn, 10)[1:-1]]
        loop = front + back
        r.melt(C.tube([tuple(ball + q) for q in loop + loop[:2]], 6.0, 3), 0.5)
    it.part("_hang", r, 560, pivot)
    it.mirrors = [K.same, K.mirrored(1, 0.0), K.mirrored(0, float(ball[0]))]
    it.smooth = 26.0


ITEMS.update(heavy_stance=heavy_stance, hunter_step=hunter_step, static_soles=static_soles, vow_weight=vow_weight)
