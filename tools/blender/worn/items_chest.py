"""What is worn on the chest and the shoulders."""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

import paint as K
from clay import P, ball, box, hoop, inside, pillow, plate, posed, spike, spun, tube


# --- Helpers ------------------------------------------------------------------

def _front(c, pts, lift=0.0, miss=8.0):
    """Picture points laid on what is already sculpted: (x, out, up), `lift` in front of the surface."""
    q = np.array([P(*p) for p in pts], float)
    y = c.front(q[:, 0], q[:, 2])
    q[:, 1] = np.where(np.isnan(y), miss, y + lift)
    return [tuple(v) for v in q]


def _pipe(c, pts, r, bore=0.62, lip=True):
    """A vessel of a heart: a thick tube whose far end is cut open."""
    c.melt(tube(pts, r), 3)
    a, b = np.array(pts[-2], float), np.array(pts[-1], float)
    way = (b - a) / np.linalg.norm(b - a)
    # The mouth leans to the viewer, so that the hole is seen from the front.
    lean = way + np.array((0.0, 0.7, 0.0))
    lean /= np.linalg.norm(lean)
    if lip:
        c.melt(spun(b - lean * 6, b + lean * 2, [(0, r * 1.08), (1, r * 1.08)]), 1)
    c.cut(spun(b - lean * 9, b + lean * 14, [(0, r * bore), (1, r * bore)]), 0.8)


def _wrap(shape, strip, off):
    """What lies `off` outside a shape, within a strip of the picture: a band that goes round it."""
    dist, low, high = shape
    cut = plate(strip, low[1] - off, high[1] + off, 1.0)

    def both(x, y, z):
        return np.maximum(dist(x, y, z) - off, cut[0](x, y, z))
    return both, np.maximum(low - off, cut[1]), np.minimum(high + off, cut[2])


def _through(c, keep=None):
    """A mirror that lays the front of the clay on its back, however unlike the two are. keep(points): where it may take."""
    def go(p, n):
        y = c.front(p[:, 0], p[:, 2])
        q, m = p.copy(), n.copy()
        q[:, 1] = np.where(np.isnan(y), p[:, 1], y)
        m[:, 1] *= -1
        good = ~np.isnan(y) if keep is None else ~np.isnan(y) & keep(q)
        return q, np.where(good[:, None], m, 0.0)
    return go


# --- Hearts -------------------------------------------------------------------

def winter_heart(it):
    flakes = [[(178, 0), (240, 0), (240, 48), (178, 48)], [(5, 185), (45, 185), (45, 240), (5, 240)]]
    it.look(drop=flakes, level=0.8, plain=True)
    it.scale = 0.00078
    it.at = P(128, 135)
    c = it.clay((-102, -18, -122), (102, 104, 122), 1.9)
    body = [(62, 102), (70, 86), (90, 74), (110, 88), (122, 78), (172, 78), (193, 100), (201, 128), (200, 162), (188, 197), (168, 219),
            (143, 238), (116, 221), (85, 198), (64, 163), (57, 130)]
    c.melt(pillow(body, 44, 24, 52, 1.0, 0.55))
    # Crystals standing out of the muscle.
    c.melt(pillow([(68, 92), (90, 75), (112, 90), (108, 116), (86, 122), (66, 112)], 14, 46, 18, 1.0, 1.0), 2)
    c.melt(pillow([(163, 92), (182, 90), (196, 112), (184, 128), (166, 120)], 11, 46, 14, 1.0, 1.0), 2)
    c.melt(pillow([(108, 122), (132, 96), (162, 126), (157, 180), (136, 212), (108, 170)], 16, 55, 30, 1.0, 1.0), 3)
    c.chisel(150, 26, (1.5, 5.0), 3, (-80, -20, -112), (80, 100, 56), 0.02)
    _pipe(c, [P(98, 100, 25), P(90, 70, 25), P(82, 26, 22)], 11)
    _pipe(c, [P(97, 72, 27), P(97, 52, 30), P(107, 34, 30)], 8)
    c.melt(tube([P(122, 100, 30), P(112, 66, 28), P(126, 42, 26), P(158, 40, 24), P(174, 66, 20), P(172, 96, 16)], 15), 5)
    for foot, tip, r in (((130, 46), (121, 16), 7.0), ((146, 44), (147, 14), 7.0), ((158, 50), (169, 23), 6.5)):
        _pipe(c, [P(*foot, 26), P((foot[0] + tip[0]) / 2, (foot[1] + tip[1]) / 2, 26), P(*tip, 26)], r)
    _pipe(c, [P(132, 100, 45), P(151, 72, 52), P(172, 65, 54), P(195, 64, 52)], 11)
    # Three ribs a side that hold it: from behind the heart round to the front.
    ribs = [[(58, 92), (41, 100), (45, 117), (70, 127), (92, 132), (112, 134)],
            [(58, 137), (37, 144), (45, 160), (72, 167), (94, 166), (114, 162)],
            [(64, 181), (58, 182), (68, 195), (84, 198), (100, 196), (117, 189)],
            [(196, 86), (221, 93), (217, 117), (188, 129), (168, 133), (150, 134)],
            [(196, 130), (222, 140), (212, 161), (186, 167), (168, 165), (150, 162)],
            [(188, 174), (208, 182), (198, 198), (182, 201), (167, 198), (150, 191)]]
    bones = []
    for line in ribs:
        front = _front(c, line[2:], 4.0, 26.0)
        way = [P(*line[0], 2.0), P(*line[1], 24.0)] + front
        bones.append(way)
    for way in bones:
        c.melt(tube(way, [7.0, 9.5, 9.0, 8.0, 6.0, 2.2]), 1.0)
        c.melt(ball(way[3], (9.5, 9.0, 8.5)), 1.5)
    for a, b in (((76, 97), (55, 71)), ((188, 97), (214, 79)), ((106, 208), (92, 231)), ((166, 205), (177, 221))):
        c.melt(spike(P(*a, 14), P(*b, 14), 8, 0.7), 1.0)
    it.part("", c, 2200)
    it.smooth = 24
    it.relief = 0.45
    it.mirrors = [K.same, _through(c)]
    it.glow = [([(90, 95), (170, 95), (170, 215), (90, 215)], 0.3, 0.8)]


def storm_heart(it):
    icon = it.look(level=0.75)
    # The lightning beyond the heart is left out.
    icon.solid &= inside([(44, 153), (43, 127), (50, 101), (66, 85), (69, 62), (64, 40), (73, 25), (99, 30), (112, 40), (112, 14), (150, 5),
                          (182, 14), (190, 42), (188, 56), (212, 62), (220, 72), (214, 92), (205, 98), (215, 121), (212, 158), (195, 195),
                          (181, 219), (144, 245), (109, 234), (79, 209), (56, 183)])
    it.scale = 0.00077
    it.at = P(128, 135)
    c = it.clay((-100, -26, -122), (100, 100, 124), 1.9)
    body = [(45, 127), (50, 103), (66, 88), (97, 82), (113, 74), (168, 77), (200, 93), (214, 120), (211, 157), (194, 194), (180, 217),
            (144, 243), (110, 232), (80, 208), (57, 181), (44, 152)]
    heart = pillow(body, 46, 22, 56, 1.0, 0.6)
    c.melt(heart)
    for poly, out, thick in (([(46, 120), (68, 90), (104, 92), (106, 130), (76, 146)], 47, 16), ([(148, 92), (196, 96), (210, 132), (180, 150), (150, 128)], 46, 15),
                             ([(100, 150), (148, 140), (176, 176), (150, 226), (112, 214)], 52, 18)):
        c.melt(pillow(poly, thick, out, thick * 1.5), 2)
    c.chisel(170, 24, (2.0, 6.0), 8, (-90, -30, -118), (90, 100, 52), 0.02)
    _pipe(c, [P(96, 100, 20), P(86, 70, 22), P(72, 36, 22)], 12)
    _pipe(c, [P(102, 92, 34), P(95, 66, 36), P(98, 44, 36)], 9)
    c.melt(tube([P(126, 104, 22), P(112, 62, 22), P(136, 38, 20), P(166, 42, 18), P(176, 70, 12), P(180, 98, 8)], 19), 5)
    for foot, tip, r in (((130, 44), (118, 17), 8.0), ((150, 40), (149, 15), 8.0), ((164, 48), (176, 23), 7.5)):
        _pipe(c, [P(*foot, 20), P((foot[0] + tip[0]) / 2, (foot[1] + tip[1]) / 2, 20), P(*tip, 20)], r)
    _pipe(c, [P(134, 112, 42), P(146, 84, 50), P(170, 76, 52), P(207, 70, 48)], 13)
    # The iron strap goes right round it, riveted in front.
    c.melt(_wrap(heart, [(40, 186), (176, 112), (232, 108), (232, 130), (188, 138), (52, 214), (40, 214)], 9.0), 0.8)
    for at in ((83, 186), (111, 171), (145, 153), (169, 140)):
        c.melt(ball(_front(c, [at], 1.0)[0], (6.5, 5.0, 6.5)), 0.4)
    c.cut(tube(_front(c, [(153, 126), (158, 136), (162, 150)], 1.0), 1.6), 0.5)
    it.part("", c, 2200)
    it.smooth = 26
    it.relief = 0.45
    it.mirrors = [K.same, _through(c)]
    it.glow = [([(0, 0), (256, 0), (256, 256), (0, 256)], 1.0, 0.72)]


def stopped_heart(it):
    it.look()
    it.scale = 0.00064
    it.at = P(128, 118)
    c = it.clay((-128, -14, -122), (128, 92, 122), 1.9)
    body = [(90, 14), (108, 22), (128, 40), (147, 23), (167, 14), (212, 23), (221, 37), (231, 43), (250, 67), (249, 112), (241, 133),
            (215, 162), (198, 186), (188, 193), (128, 242), (72, 188), (55, 179), (26, 144), (13, 112), (8, 66), (37, 23)]
    c.melt(pillow(body, 42, 14, 46, 1.0, 0.35))
    c.chisel(110, 34, (2.0, 7.0), 11, (-128, -14, -122), (128, 92, 122), 0.02)
    # The two halves part at the notch and along the lit cracks.
    for line, r in (([(128, 36), (127, 55), (128, 78)], 4.5), ([(216, 34), (203, 47), (200, 66), (188, 72), (172, 90)], 5.0),
                    ([(86, 160), (78, 175), (70, 177), (62, 190)], 5.0), ([(170, 162), (183, 168), (180, 181), (194, 188)], 5.0),
                    ([(46, 55), (60, 70), (62, 75), (76, 84)], 2.2)):
        c.cut(tube(_front(c, line, 1.0, 30.0), r), 0.8)
    face = _front(c, [(127, 125)], 0.0)[0][1] + 3.0
    mid = lambda out: P(127, 125, out)  # noqa: E731
    c.melt(spun(mid(face - 26), mid(face + 8), [(0, 56), (0.85, 55), (1.0, 52)]), 1.0)
    c.cut(spun(mid(face + 1), mid(face + 20), [(0, 44), (1, 45)]), 0.8)
    c.melt(hoop(mid(face + 7), (0, 1, 0), 49.5, 5.5), 0.6)
    c.melt(tube([mid(face + 2), P(126, 91, face + 2)], [3.0, 2.0]) + tube([mid(face + 2), P(155, 107, face + 2)], [3.0, 2.0]), 0.3)
    c.melt(ball(mid(face + 3), (6, 4, 6)), 0.5)
    it.part("", c, 2000)
    it.smooth = 26
    it.relief = 0.35
    it.mirrors = [K.same, _through(c, lambda q: (q[:, 0] + 1) ** 2 + (q[:, 2] - 3) ** 2 > 60 ** 2)]
    it.glow = [([(160, 30), (232, 30), (232, 92), (160, 92)], 1.3, 0.62), ([(55, 150), (100, 150), (100, 200), (55, 200)], 1.3, 0.62),
               ([(160, 150), (205, 150), (205, 198), (160, 198)], 1.3, 0.62)]


# --- On a cord at the neck ----------------------------------------------------

def _turned_up(degrees):
    """A pose that turns the picture's plane, so that what hangs askew in the icon hangs true."""
    a = math.radians(degrees)
    return np.array(((math.cos(a), 0.0, -math.sin(a)), (0.0, 1.0, 0.0), (math.sin(a), 0.0, math.cos(a))))


def _placer(it, pivot, where=(0.0, -0.030, 0.012)):
    """Sets the item's origin so that `pivot` of the model lies at `where` (metres: x, up, out) of the item, and returns
    the way back: metres of the item to model pixels."""
    inv = it.pose.T
    it.at = tuple(np.asarray(pivot, float) - inv @ np.array((where[0], where[2], where[1])) / it.scale)

    def model(x, up, out):
        return tuple(np.asarray(it.at) + inv @ np.array((x, out, up)) / it.scale)
    return model


def _links(it, lines, long_, wide, r):
    """A chain of bare low rings along the lines, every other one on its edge: thinned clay would crumple wire this fine."""
    points, faces = [], []
    for line in lines:
        line = np.array(line, float)
        run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
        n = max(1, round(run[-1] / (long_ - 3.2 * r)))
        for i in range(n):
            at = (i + 0.5) * run[-1] / n
            mid = np.array([np.interp(at, run, line[:, k]) for k in range(3)])
            way = np.array([np.interp(min(at + 3, run[-1]), run, line[:, k]) - np.interp(max(at - 3, 0), run, line[:, k]) for k in range(3)])
            way /= np.linalg.norm(way)
            flat = np.cross(way, (0, 1.0, 0))
            flat /= np.linalg.norm(flat)
            flat = flat if i % 2 else np.array((0, 1.0, 0)) + 0.35 * flat
            flat = flat - way * np.dot(flat, way)
            flat /= np.linalg.norm(flat)
            third = np.cross(way, flat)
            first = len(points)
            many, sides = 10, 4
            for k in range(many):
                t = 2 * math.pi * k / many
                c, s = math.cos(t), math.sin(t)
                half = (long_ - wide) / 2
                spine = mid + way * (c * wide / 2 + (half if c > 0 else -half)) + flat * s * wide / 2
                out = way * c + flat * s
                for q in range(sides):
                    u = 2 * math.pi * q / sides + math.pi / 4
                    points.append(spine + (out * math.cos(u) + third * math.sin(u)) * r)
            for k in range(many):
                for q in range(sides):
                    a_, b_ = first + k * sides + q, first + k * sides + (q + 1) % sides
                    c_, d_ = first + (k + 1) % many * sides + (q + 1) % sides, first + (k + 1) % many * sides + q
                    faces += [(a_, b_, c_), (a_, c_, d_)]
    return _solid(points, faces)


def _solid(points, faces):
    """A mesh of triangles with its faces turned out."""
    mesh = bpy.data.meshes.new("bits")
    mesh.from_pydata([tuple(p) for p in points], [], faces)
    work = bmesh.new()
    work.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(work, faces=work.faces)
    work.to_mesh(mesh)
    work.free()
    obj = bpy.data.objects.new("bits", mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def _cord_lines(model):
    """The two ends from the collarbones to the pivot of the pendant."""
    return [[model(s * 0.075, 0.070, -0.012), model(s * 0.047, 0.025, 0.006), model(s * 0.020, -0.012, 0.009),
             model(0.0, -0.028, 0.010)] for s in (-1, 1)]


def glass_charm(it):
    icon = it.look(level=0.82)
    frame = [(100, 96), (131, 93), (158, 122), (170, 132), (166, 146), (166, 184), (173, 196), (150, 222), (146, 233), (120, 240),
             (70, 247), (58, 243), (40, 214), (33, 205), (38, 188), (35, 158), (31, 147), (50, 124), (60, 112)]
    it.scale = 0.00056
    it.pose = _turned_up(19.0)
    bail = P(137, 70)
    model = _placer(it, bail)
    c = it.clay((-104, -20, -126), (60, 32, 72), 1.4)
    c.melt(plate(frame, -8, 5, 3.0))
    # The lens: an egg leaning as the picture's, sunk into the frame, its rim raised.
    a = math.radians(19)
    ring = [(101 + 43 * math.cos(t) * math.cos(a) + 57 * math.sin(t) * math.sin(a),
             171 + 43 * math.cos(t) * math.sin(a) - 57 * math.sin(t) * math.cos(a)) for t in np.linspace(0, 2 * math.pi, 24, endpoint=False)]
    c.cut(plate(ring, 1, 20, 1.0), 1.0)
    c.melt(tube([P(*q, 5.0) for q in ring + ring[:2]], 6.0, 3), 1.0)
    c.melt(pillow(ring, 15, 0, 36, 1.0, 0.4), 0.8)
    for at, size in (((48, 215), 13), ((150, 205), 13), ((62, 124), 10), ((158, 137), 10), ((99, 240), 10), ((100, 100), 9)):
        x, _, up = P(*at)
        c.melt(spun((x, 2, up), (x, 13, up), [(0, size), (1, 1.0)], 1.0, (1, 0, 1), 4), 0.5)
    for at in ((71, 122), (48, 170), (68, 225), (156, 175), (135, 229)):
        c.melt(ball(P(*at, 6), (4.5, 3.5, 4.5)), 0.4)
    c.cut(tube([P(*q, 15.5) for q in ((98, 122), (99, 156), (107, 167), (104, 186), (102, 210))], 1.3), 0.5)
    c.cut(tube([P(107, 167, 15.5), P(128, 169, 12)], 1.2), 0.5)
    # The bail and the eye the chain goes through.
    c.melt(tube([P(127, 101, 0), P(131, 86, 1), P(136, 76, 0)], [9, 7.5, 7]), 2)
    c.melt(hoop(bail, (0, 1, 0), 9, 4.5), 1.0)
    it.part("_hang", c, 2000, bail)
    k = 1.0 / it.scale
    it.part("", _links(it, _cord_lines(model), 0.022 * k, 0.012 * k, 0.0022 * k), 0, None, ((222, 136), 7, "stopped_heart"))
    it.smooth = 30
    it.relief = 0.3
    it.mirrors = [K.same, _through(c, lambda q: ~(((q[:, 0] + 27) ** 2 + (q[:, 2] + 43) ** 2) < 56 ** 2))]
    it.glow = [(ring, 0.22, 0.72)]


def _flame(it, box_, base, at, size=1.0, **how):
    """A flame cut out of the picture that burns at `at` of the model and stands upright on the hero; base: the point of
    the picture where it burns."""
    it.card("_flame", box_, P(*base), 0.0, **how)
    it.cards[-1]["to"] = at
    plain = it._bake_card

    def moved(i, card):
        if "to" not in card:
            return plain(i, card)
        view, it.view = it.view, K.View()
        data = plain(i, card)
        it.view = view
        k = "c%d_" % i
        data[k + "pos"] = data[k + "pos"] @ it.pose * size
        data[k + "nor"] = data[k + "nor"] @ it.pose
        data[k + "pivot"] = it.world(np.array(card["to"], float)[None], it.at)[0]
        return data
    it._bake_card = moved


def bounty_fuse(it):
    icon = it.look(level=0.75)
    # Of the long rope only the knot stays; the burning end is made anew, short.
    icon.solid &= inside([(146, 66), (165, 53), (183, 40), (204, 40), (220, 55), (218, 68), (236, 92), (222, 118), (212, 140), (196, 148),
                          (180, 168), (160, 200), (130, 222), (100, 236), (62, 236), (50, 232), (62, 222), (90, 200), (110, 170),
                          (128, 135), (136, 108), (135, 90), (146, 80)])
    it.scale = 0.00058
    it.pose = _turned_up(30.0)
    eye = P(199, 47)
    model = _placer(it, eye)
    c = it.clay((-92, -36, -122), (124, 36, 106), 1.4)
    way = [P(196, 82), P(184, 104), P(170, 134), P(148, 170), P(118, 202), P(86, 222), P(56, 235)]
    c.melt(tube(way, [36, 35, 32, 27, 20, 11, 1.5]))
    c.chisel(80, 30, (1.0, 3.5), 5, (-90, -36, -122), (50, 36, 30), 0.02)
    for line in (((178, 140), (150, 182), (120, 207)), ((160, 135), (138, 172), (110, 196))):
        c.cut(tube(_front(c, line, 1.2), 1.5), 0.8)
    # The stump above the iron collar, broken off unevenly.
    c.melt(tube([P(186, 98), P(197, 80), P(201, 71)], [35, 31, 25]), 2)
    c.cut([spike(P(178, 56, o), P(192, 76, o), 8, 1.0) for o in (-12, 12)], 1.0)
    c.cut(spike(P(222, 70, 4), P(207, 82, 4), 7, 1.0), 1.0)
    axis = np.array((0.52, 0.0, 0.854))  # along the tusk, toward its root
    mid = np.array(P(184, 108), float)
    c.melt(spun(tuple(mid - axis * 17), tuple(mid + axis * 17), [(0, 38.5), (0.12, 42.5), (0.3, 40), (0.85, 41), (1, 38.5)]), 0.8)
    for at in ((163, 92), (206, 121)):
        c.melt(ball(_front(c, [at], 0.5)[0], (6, 4.5, 6)), 0.4)
    # The knot of the cord through the root, and its eye.
    c.melt(tube([P(208, 82, 8), P(196, 66, 22), P(199, 56, 8), P(200, 62, -18), P(208, 80, -12)], 8.5), 0.8)
    c.melt(hoop(eye, (0, 1, 0), 10, 6.5), 1.5)
    # The short fuse: out of the knot, down beside the tusk and up to its flame.
    it.part("_hang", c, 1600, eye)
    end = model(0.060, -0.060, 0.026)
    path = [P(205, 62, 4), model(0.030, -0.036, 0.018), model(0.051, -0.056, 0.026), model(0.050, -0.090, 0.030),
            model(0.064, -0.094, 0.030), end]
    fuse = it.clay(np.min(path, axis=0) - 16, np.max(path, axis=0) + 16, 1.4)
    fuse.melt(tube(path, [8, 8.5, 8.5, 8.5, 8.5, 7.5], 8))
    it.part("_hang", fuse, 400, eye, ((29, 141), 6, "bounty_fuse"))
    lines = np.array(_cord_lines(model)[0] + _cord_lines(model)[1])
    rope = it.clay(lines.min(axis=0) - 14, lines.max(axis=0) + 14, 1.4)
    for line in _cord_lines(model):
        rope.melt(tube(line, 0.0042 / it.scale, 8))
    it.part("", rope, 500, None, ((29, 141), 6, "bounty_fuse"), crumbs=0.0)
    it.smooth = 30
    it.relief = 0.3
    it.mirrors = [K.same, _through(c)]
    _flame(it, (26, 46, 66, 112), (44, 106), end, size=1.8, keep=[(26, 46), (66, 46), (66, 112), (26, 112)], glow=1.5)


# --- What stands on a shoulder ------------------------------------------------
# Built square, looking along `out`; fit() finds how the picture sees it.

def _side(shape, half, wide=None, at=0.0, flip=False, **how):
    """An outline of the picture as a profile: the picture's right is ahead (flip: its left), `half` to each side of `at`."""
    s = -1.0 if flip else 1.0
    m = Matrix(((0.0, 1.0, 0.0, at), (s, 0.0, 0.0, 0.0), (0.0, 0.0, 1.0, 0.0), (0.0, 0.0, 0.0, 1.0)))
    return posed(pillow(shape, half, 0.0, wide, **how), m)


def _along(a, b, up, profile, flats=0, x=0.0):
    """Turned about a line that runs ahead at the height `up`."""
    return spun((x, a, up), (x, b, up), profile, 1.0, (1, 0, 0), flats)


def shoulder_launcher(it):
    it.look()
    it.scale = 0.00145
    it.tile = 384
    c = it.clay((-56, -158, -34), (56, 168, 122), 1.8)
    z = 50
    c.melt(_along(-100, 72, z, [(0, 29), (1, 29)]))
    c.melt(_along(-152, -98, z, [(0, 33), (0.12, 40), (0.7, 40), (0.85, 34), (1, 32)], 8), 1.0)  # the exhaust
    c.cut(_along(-160, -132, z, [(0, 24), (1, 22)]), 1.0)
    c.melt(_along(-100, -66, z, [(0, 33), (1, 33)]), 0.8)  # the striped band
    c.melt([hoop((0, o, z), (0, 1, 0), r, 4.0) for o, r in ((-62, 30), (-14, 30), (-2, 30), (50, 31))], 0.6)
    c.melt(_along(62, 112, z, [(0, 33), (0.25, 36), (0.3, 40), (0.86, 40), (1, 35)], 10), 0.8)  # the muzzle
    c.cut(_along(84, 130, z, [(0, 29), (1, 30)]), 0.8)
    c.melt(_along(70, 168, z, [(0, 20), (0.42, 20), (0.48, 23), (0.55, 22.5), (0.6, 19), (0.82, 11), (1.0, 1.5)]), 0.5)
    c.melt(box((0, 56, z + 32), (6, 9, 9), None, 2), 1.0)  # the sight
    c.melt(hoop((0, 56, z + 46), (0, 1, 0), 9, 4.5), 1.0)
    c.melt(tube([(0, -48, z + 24), (0, -40, z + 46), (0, -30, z + 50), (0, 0, z + 50), (0, 10, z + 46), (0, 16, z + 24)], 6.0), 1.5)
    c.melt(hoop((29, 30, z), (1, 0, 0), 11, 4.0), 0.6)  # the lamp
    c.melt(ball((29, 30, z), (6, 7.5, 7.5)), 0.5)
    c.melt(box((28, -28, z + 2), (7, 30, 19), None, 2.5), 0.6)
    c.melt([ball((35, o, z + 2 + h), (3.5, 4, 4)) for o, h in ((-52, 12), (-52, -12), (-6, 12))], 0.4)
    c.melt(box((0, -22, 12), (22, 40, 12), None, 3), 1.0)  # the saddle on the shoulder
    c.melt(tube([(0, 26, 26), (0, 18, 6), (0, 8, -10)], [10, 10, 10]), 1.5)  # the grip
    c.melt(tube([(0, -38, 16), (0, -46, 4), (0, -52, -8)], [8, 8, 8]), 1.0)
    c.melt(tube([(0, -46, 2), (0, -26, -4), (0, -6, 0), (0, 4, 16)], 4.5), 1.0)
    it.part("", c, 2200)
    it.fit(-52, 20, -18, 1.0)
    side = K.mirrored(0)
    it.mirrors = [K.same, side]
    it.glow = [([(92, 148), (118, 148), (118, 176), (92, 176)], 1.2, 0.55)]


def salvo_rack(it):
    it.look()
    it.scale = 0.0011
    it.tile = 384
    it.at = (0, 30, 0)
    z, hw, hh, front, stern = 94, 68, 70, 114, -60
    deep, mid = (front - stern) / 2, (front + stern) / 2
    c = it.clay((-86, -96, -4), (86, 150, 182), 1.8)
    c.melt(box((0, mid, z), (hw, deep, hh), None, 8))
    c.cut([box((s * hw, mid, z + t * hh), (11, 130, 11), (0, 45, 0), 1.0) for s in (-1, 1) for t in (-1, 1)], 0.6)
    c.cut(box((0, front + 8, z), (56, 36, 58), None, 3), 0.8)  # the mouth of the box
    c.melt([box((s * 18.5, front - 22, z), (2.2, 12, 59), None, 1) for s in (-1, 1)])
    c.melt([box((0, front - 22, z + s * 18.5), (57, 12, 2.2), None, 1) for s in (-1, 1)])
    # Nine rockets, their points where the picture has them.
    for i in (-1, 0, 1):
        for k in (-1, 0, 1):
            c.melt(spun((i * 36, front - 34, z + k * 37), (i * 36, front + 30, z + k * 37),
                        [(0, 14), (0.5, 14), (0.55, 16.5), (0.64, 15), (0.84, 9.5), (1.0, 1.5)]), 0.5)
    c.melt([ball((s * 62, front, z + t * 63), (4.5, 4, 4.5)) for s in (-1, 1) for t in (-1, 1)], 0.4)
    for s in (-1, 1):
        c.melt([box((s * hw, o, z), (4.5, 7, hh - 9), None, 2) for o in (front - 30, stern + 16)], 0.6)  # the ribs of the sides
        c.melt([ball((s * (hw + 4), o, z + t * 48), (4, 4.5, 4.5)) for o in (front - 30, stern + 16) for t in (-1, 1)], 0.4)
    c.melt(box((0, stern, z), (46, 5, 50), None, 3), 0.8)  # the hatch at the back
    c.melt([ball((s * 36, stern - 5, z + t * 40), (5, 4, 5)) for s in (-1, 1) for t in (-1, 1)], 0.4)
    c.melt(box((0, mid, z + hh), (46, deep - 22, 5), None, 3), 0.8)
    c.melt([ball((s * 37, mid + t * (deep - 32), z + hh + 5), (6, 6, 4)) for s in (-1, 1) for t in (-1, 1)], 0.4)
    c.melt(ball((hw + 2, 12, 138), (5, 7, 7)), 0.5)  # the lamp
    c.melt(box((0, mid, 12), (38, deep - 30, 14), None, 3), 1.0)
    it.part("", c, 2200)
    # Found by the rockets' points and the corners of the box, not by the outline.
    it.view = K.View(-24.2, 20.5, 2.2, 1.0, 8.8, 81.3, 0.00138)
    side = K.mirrored(0)
    # The back, which the camera behind the hero sees, takes a side of the box, not the rockets.
    back = K.spun_round((0, mid, z), (0, 0, 1), 90)
    it.mirrors = [K.same, side, back, K.both(side, back)]
    it.glow = [([(196, 70), (222, 70), (222, 94), (196, 94)], 1.1, 0.6)]


def behemoth_barrel(it):
    it.look()
    it.scale = 0.00108
    it.tile = 384
    it.at = (0, -3, -116)
    c = it.clay((-72, -112, -120), (72, 124, 122), 1.8)
    skull = [(96, 112), (103, 82), (118, 62), (140, 52), (166, 52), (184, 40), (208, 37), (232, 46), (242, 62), (238, 80), (233, 103),
             (224, 104), (213, 93), (196, 90), (180, 94), (162, 104), (147, 122), (141, 140), (118, 152), (100, 138)]
    jaw = [(100, 132), (138, 130), (150, 154), (170, 170), (194, 171), (214, 160), (232, 149), (241, 164), (236, 185), (221, 199),
           (195, 206), (170, 201), (148, 196), (126, 188), (108, 174), (96, 155)]
    c.melt(_side(skull, 48, 26))
    c.melt(_side(jaw, 42, 20), 3)
    # The snout and the chin are narrower than the skull.
    c.cut([box((s * 62, 88, 0), (22, 62, 140), (0, 0, s * 17), 2) for s in (-1, 1)], 3)
    c.cut(_side([(146, 128), (163, 106), (182, 96), (200, 93), (216, 98), (232, 108), (250, 120), (250, 134), (232, 146), (212, 158),
                 (192, 168), (172, 166), (154, 152)], 26, 8), 1.5)  # the gape between the jaws
    c.melt(_side([(130, 112), (156, 100), (178, 108), (184, 140), (172, 162), (150, 154), (134, 136)], 24, 24), 2)  # the throat
    for s in (-1, 1):
        def at(px, py, x, s=s):
            return (s * x, px - 128.0, 128.0 - py)
        # Teeth along both jaws.
        for root, tip, x, r in (((160, 105), (163, 123), 32, 6.5), ((176, 96), (179, 114), 29, 7), ((192, 92), (194, 106), 26, 6),
                                ((207, 92), (208, 107), 23, 6), ((224, 100), (222, 125), 19, 8), ((236, 96), (237, 112), 9, 5.5),
                                ((154, 160), (159, 144), 30, 6), ((170, 172), (173, 154), 27, 7), ((187, 174), (188, 159), 24, 6),
                                ((203, 169), (202, 154), 21, 6), ((222, 160), (219, 138), 18, 7.5)):
            c.melt(spike(at(*root, x), at(*tip, x + 1), r, 0.8), 0.6)
        c.cut(ball(at(140, 79, 49), (15, 17, 11)), 3)  # the eye
        c.melt(ball(at(141, 80, 37), (8, 10.5, 8)), 0.5)
        c.melt(tube([at(120, 66, 34), at(138, 66, 46), at(158, 76, 40)], [8, 9, 5]), 3)  # the brow
        c.melt(tube([at(122, 74, 32), at(100, 70, 46), at(78, 60, 52), at(64, 38, 52)], [14, 11, 7.5, 1.0]), 2)
        c.melt(tube([at(162, 56, 24), at(155, 40, 30), at(148, 24, 32)], [10, 6.5, 1.0]), 1.5)
        c.melt(tube([at(196, 45, 18), at(203, 30, 23), at(205, 11, 25)], [11, 7.5, 1.0]), 1.5)
        c.melt(tube([at(108, 132, 38), at(86, 120, 50), at(66, 106, 54)], [10, 6, 1.0]), 2)
        c.cut(ball(at(214, 52, 30), (8, 10, 6)), 1.5)  # the nostril
        c.melt(tube([at(150, 92, 40), at(180, 74, 36), at(226, 66, 22)], [6, 6, 4]), 3)  # the ridge of the muzzle
        c.melt(tube([at(118, 120, 40), at(142, 140, 40), at(166, 180, 32), at(200, 188, 22)], [8, 8, 6, 3]), 3)
    c.chisel(70, 30, (1.0, 3.0), 12, (-72, -40, -90), (72, 124, 100), 0.03)
    it.part("", c, 2600)
    m = it.clay((-66, -112, -122), (66, 0, 40), 1.9)
    m.melt(_along(-100, -54, -10, [(0, 31), (1, 36)], 8))  # the barrel behind
    m.melt(_along(-66, -30, -10, [(0, 42), (0.2, 46), (0.8, 46), (1, 42)], 10), 1.0)  # the collar
    m.melt([hoop((0, o, -10), (0, 1, 0), 45, 4.5) for o in (-64, -34)], 0.6)
    for s in (-1, 1):
        cheek = [(56, 138), (78, 140), (108, 232), (32, 232)]
        m.melt(_side(cheek, 8, 5, s * 50), 1.0)
        m.melt(spun((s * 52, -64, -26), (s * 66, -64, -26), [(0, 12), (0.6, 12), (0.7, 8), (1, 7)], 1.0, (0, 1, 0), 8), 0.6)
    m.melt(box((0, -60, -106), (58, 46, 10), None, 3), 1.0)
    m.melt(box((0, -58, -70), (44, 16, 30), None, 4), 1.0)
    it.part("", m, 900)
    it.fit(62, 8, 0, 1.0)
    it.mirrors = [K.same, K.mirrored(0)]
    it.glow = [([(150, 90), (215, 95), (225, 150), (200, 170), (160, 168), (145, 130)], 1.0, 0.62), ([(122, 68), (158, 68), (158, 92), (122, 92)], 1.3, 0.6)]


# --- The candle ---------------------------------------------------------------

def wake_candle(it):
    it.look(plain=True)
    it.scale = 0.00078
    it.at = (0, 0, -105)
    pan = it.clay((-104, -104, -112), (104, 104, -60), 1.9)
    pan.melt(spun((0, 0, -105), (0, 0, -78), [(0, 62), (0.2, 68), (0.35, 64), (0.65, 82), (0.72, 97), (1.0, 98)], 1.0, (0, 1, 0), 8))
    pan.cut(spun((0, 0, -80), (0, 0, -60), [(0, 78), (0.3, 85), (1, 88)], 1.0, (0, 1, 0), 8), 0.6)
    it.part("", pan, 500)
    c = it.clay((-66, -66, -92), (66, 66, 46), 1.6)
    c.melt(spun((0, 0, -87), (0, 0, 26), [(0, 46), (0.1, 41), (0.55, 39), (0.9, 41), (1.0, 40)]))
    c.cut(ball((0, 0, 36), (31, 31, 13)), 3)  # the cup round the wick
    c.melt(hoop((0, 0, 23), (0, 0, 1), 34, 6.5), 3)
    # The pool at the foot and the drips down the sides.
    c.melt(spun((0, 0, -82), (0, 0, -68), [(0, 55), (0.5, 52), (1, 42)]), 5)
    for deg, r in ((-75, 58), (-25, 62), (18, 60), (58, 61), (115, 56), (165, 60), (-130, 58)):
        a = math.radians(deg)
        c.melt(ball((r * math.sin(a), r * math.cos(a), -77), (10, 10, 5.5)), 7)
    for deg, long_, r in ((-78, 46, 7.5), (-40, 68, 8), (8, 34, 6.5), (32, 56, 7.5), (72, 30, 6.5), (125, 48, 7.5), (178, 36, 7), (-128, 58, 7.5)):
        a = math.radians(deg)
        x, o = math.sin(a), math.cos(a)
        c.melt(tube([(33 * x, 33 * o, 24), (41 * x, 41 * o, 17), (41 * x, 41 * o, 24 - long_)], [6, r * 0.9, r * 0.75]), 2.5)
        c.melt(ball((41.5 * x, 41.5 * o, 24 - long_), (r, r, r * 1.2)), 1.5)
    it.part("", c, 1300)
    w = it.clay((-10, -10, 18), (12, 10, 48), 1.0)
    w.melt(tube([(0, 0, 20), (0, 0, 32), (3, 0, 40)], [3.4, 3.2, 2.6]))
    it.part("", w, 100, None, ((131, 97), 2), crumbs=0.0)
    it.view = K.View(0, 18.5, 0, 1.0, 0.0, 0.0)
    it.mirrors = [K.same] + [K.spun_round((0, 0, 0), (0, 0, 1), d) for d in (45, -45, 90, -90)] + [K.mirrored(1)]
    it.relief = 0.3
    it.glow = [([(104, 98), (158, 98), (158, 125), (104, 125)], 0.18, 0.7)]
    flame = [(106, 4), (160, 4), (160, 66), (141, 89), (122, 89), (106, 66)]
    _flame(it, (108, 6, 158, 93), (131, 90), (2, 0, 37), size=1.15, keep=flame, glow=1.5, level=0.45)


# --- The knocker --------------------------------------------------------------

def cold_welcome(it):
    it.look(level=0.75)
    it.scale = 0.00112
    it.at = P(128, 105)
    mane = [(128, 9), (146, 17), (166, 24), (180, 36), (198, 43), (203, 62), (213, 76), (207, 93), (219, 104), (213, 122), (207, 126),
            (203, 150), (193, 170), (186, 147), (178, 178), (160, 171), (150, 188), (128, 197), (106, 188), (96, 171), (78, 178), (70, 147),
            (63, 170), (55, 150), (49, 126), (43, 122), (37, 104), (50, 93), (43, 76), (53, 61), (58, 43), (76, 36), (90, 24), (110, 17)]
    c = it.clay((-100, -22, -76), (100, 112, 126), 1.7)
    c.melt(pillow(mane, 30, 6, 34, 1.0, 0.45))
    # The locks of the mane, two rows of them, from round the face outward.
    locks = [((114, 46), (128, 12), 40), ((100, 52), (88, 27), 36), ((86, 62), (60, 44), 34), ((80, 80), (48, 70), 32),
             ((78, 100), (41, 103), 32), ((80, 120), (48, 130), 30), ((86, 138), (58, 158), 30), ((98, 152), (80, 176), 34),
             ((112, 160), (108, 188), 44), ((125, 162), (128, 195), 48)]
    inner = [((112, 50), (100, 30), 46), ((92, 66), (70, 56), 42), ((84, 92), (56, 87), 40), ((84, 112), (54, 117), 40),
             ((90, 132), (68, 146), 40), ((102, 146), (90, 170), 46)]
    for row, wide in ((locks, 14.0), (inner, 11.0)):
        for root, tip, out in row:
            for s in (1, -1) if root[0] != 125 else (1,):
                a = P(128 + s * (root[0] - 128), root[1], out)
                b = P(128 + s * (tip[0] - 128), tip[1], out - 22)
                mid = tuple((p + q) / 2 + (7 if i == 1 else 0) for i, (p, q) in enumerate(zip(a, b)))
                c.melt(tube([a, mid, b], [wide, wide * 0.85, 1.0]), 1.0)
    c.melt(tube([P(128, 48, 42), P(128, 30, 40), P(128, 12, 20)], [12, 10, 1.0]), 1.0)
    for s in (-1, 1):
        def m(px, py, out, s=s):
            return P(128 + s * (px - 128), py, out)
        c.melt(ball(m(66, 45, 34), (17, 9, 17)), 2)  # the ear
        c.cut(ball(m(67, 46, 45), (10, 9, 10)), 2)
    face = [(86, 66), (104, 52), (128, 46), (152, 52), (170, 66), (175, 96), (168, 128), (158, 150), (128, 166), (98, 150), (88, 128), (81, 96)]
    c.melt(pillow(face, 32, 28, 32, 1.0, 0.3), 3)
    c.chisel(90, 24, (1.0, 3.5), 21, (-96, 0, -70), (96, 110, 122), 0.03)
    for s in (-1, 1):
        def m(px, py, out, s=s):
            return P(128 + s * (px - 128), py, out)
        c.cut(ball(m(104, 90, 66), (19, 13, 11)), 3)  # the socket
        c.melt(ball(m(104, 91, 52), (12, 7, 6.0)), 1)  # the eye
        c.melt(tube([m(123, 88, 66), m(108, 79, 67), m(91, 75, 56)], [8, 9, 4]), 2.5)  # the frowning brow
        c.melt(tube([m(120, 99, 62), m(104, 101, 62), m(92, 94, 56)], [3.5, 4.5, 3]), 2)  # under the eye
        c.melt(ball(m(98, 116, 48), (16, 14, 15)), 6)  # the cheek
        c.melt(ball(m(113, 131, 66), (18, 19, 15)), 3)  # the muzzle's pad
    c.melt(tube([P(128, 80, 56), P(128, 100, 66), P(128, 116, 80)], [10, 9, 11]), 4)  # the bridge of the nose
    c.melt(pillow([(112, 113), (144, 113), (139, 123), (130, 129), (126, 129), (117, 123)], 9, 84, 9, 1.0, 1.0), 1.5)  # the nose
    c.cut(tube([P(128, 129, 85), P(128, 137, 80)], 1.6), 0.5)
    c.cut(pillow([(108, 142), (118, 138), (128, 141), (138, 138), (148, 142), (141, 155), (128, 159), (115, 155)], 30, 72, 7, 1.0, 1.0), 1.5)
    c.melt(tube([P(108, 147, 56), P(117, 158, 64), P(128, 161, 66), P(139, 158, 64), P(148, 147, 56)], [5, 7, 8, 7, 5]), 2)  # the jaw
    for s in (-1, 1):
        def m(px, py, out, s=s):
            return P(128 + s * (px - 128), py, out)
        c.melt(spike(m(115, 139, 68), m(117, 153, 70), 4.8, 0.7), 0.5)  # the fangs
        c.melt(spike(m(121, 158, 67), m(120, 149, 68), 3.2, 0.6), 0.5)
    c.melt(spike(P(128, 166, 54), P(128, 190, 40), 12, 1.0), 4)  # the beard
    # Ice on the ends of the mane.
    for a, b in (((64, 140), (66, 178)), ((56, 122), (55, 150)), ((77, 164), (78, 188)), ((192, 140), (190, 178)), ((200, 122), (201, 150)),
                 ((179, 164), (178, 188))):
        c.melt(spike(P(*a, 18), P(*b, 16), 7, 0.6), 0.8)
    it.part("", c, 2400)
    mid = np.array(P(128, 182, 70), float)
    r = it.clay((-66, 50, -124), (66, 96, -2), 1.5)
    r.melt(hoop(tuple(mid), (0, 1, 0.08), 46, 8.0), 0.5)
    r.melt(spun(P(128, 214, 68), P(128, 240, 68), [(0, 11), (0.12, 14), (0.8, 14), (1, 9)], 1.0, (0, 1, 0), 8), 1.5)
    for a, b in (((94, 194), (96, 244)), ((84, 186), (84, 212)), ((106, 214), (108, 232)), ((162, 196), (163, 244)), ((172, 186), (173, 214)),
                 ((149, 216), (148, 230))):
        r.melt(spike(P(*a, 72), P(*b, 74), 6.5, 0.5), 2)
    it.part("_hang", r, 800, P(128, 139, 66))
    it.smooth = 30
    it.relief = 0.25
    it.mirrors = [K.same, K.mirrored(1, 20.0)]


# --- The bird's skull ---------------------------------------------------------

def carrion_sense(it):
    # The white chip between the jaws is left out of the paint.
    it.look(drop=[[(145, 146), (178, 144), (174, 162), (148, 166)]])
    it.scale = 0.00084
    a = math.radians(12)  # the beak lifted a little
    it.pose = np.array(((1.0, 0.0, 0.0), (0.0, math.cos(a), -math.sin(a)), (0.0, math.sin(a), math.cos(a))))
    it.at = tuple(it.pose.T @ np.array((0.0, -14.0, -66.0)))
    model = lambda x, up, out: tuple(np.asarray(it.at) + it.pose.T @ np.array((x, out, up)) / it.scale)  # noqa: E731
    c = it.clay((-58, -124, -130), (58, 128, 130), 1.7)

    def at(px, py, x=0.0):
        return (x, 128.0 - px, 128.0 - py)
    skull = [(64, 96), (74, 66), (92, 40), (112, 25), (138, 11), (162, 8), (188, 12), (210, 22), (232, 44), (244, 68), (247, 96), (238, 118),
             (228, 140), (214, 150), (200, 164), (176, 172), (150, 176), (122, 180), (96, 162), (72, 130)]
    upper = [(66, 74), (104, 90), (138, 130), (128, 164), (94, 182), (60, 208), (36, 232), (12, 249), (8, 238), (15, 216), (27, 190),
             (43, 158), (62, 118), (62, 96)]
    lower = [(96, 176), (130, 168), (178, 160), (212, 148), (198, 172), (160, 182), (128, 186), (92, 198), (56, 216), (34, 226), (56, 198)]
    c.melt(_side(skull, 46, 48, flip=True))
    c.melt(_side(upper, 22, 24, flip=True), 5)
    c.melt(_side(lower, 17, 9, flip=True), 1.0)
    # The groove between the two halves of the beak.
    for x in (-18, 18):
        c.cut(tube([at(px, py, x) for px, py in ((30, 222), (56, 204), (92, 184), (124, 171), (160, 164))], [2, 4, 6, 7, 5]), 1.0)
    c.cut(_side([(131, 167), (178, 163), (168, 171), (134, 176)], 60, 3, flip=True), 1.0)  # light through the jaw
    for s in (-1, 1):
        c.cut(ball(at(163, 106, s * 50), (30, 31, 31)), 2.5)  # the socket
        c.melt(tube([at(px, py, s * x) for px, py, x in ((126, 98, 34), (146, 70, 40), (184, 66, 40), (206, 92, 38), (202, 126, 36),
                                                           (176, 142, 34), (142, 134, 34), (126, 98, 34))], 6.5, 4), 2)
        c.melt(ball(at(162, 107, s * 22), (12, 12, 12)), 0.5)  # the eye that still looks
        c.cut(_side([(76, 160), (92, 130), (108, 126), (100, 148)], 13, 6, at=s * 24, flip=True), 1.0)  # the nostril
        c.cut(_side([(118, 148), (134, 130), (136, 150), (124, 160)], 12, 5, at=s * 30, flip=True), 1.0)
        c.melt(ball(at(216, 148, s * 30), (14, 16, 13)), 4)  # the joint of the jaw
    c.chisel(110, 26, (1.2, 4.0), 31, (-58, -124, -70), (58, 60, 128), 0.02)
    for line in (((130, 14), (136, 36), (150, 50), (146, 62)), ((150, 50), (168, 56)), ((226, 60), (206, 70), (204, 84))):
        for x in (-1, 1):
            pts = [at(px, py, 0) for px, py in line]
            q = np.array(pts, float)
            # across the skull's flank: where the surface is at this height
            xs = np.linspace(0, 60, 61)
            out = []
            for pt in q:
                col = c.sample(c.d, np.stack([x * xs, np.full(61, pt[1]), np.full(61, pt[2])], 1))
                inside_ = np.nonzero(col < 0)[0]
                out.append((x * (xs[inside_[-1]] + 0.5 if len(inside_) else 20.0), pt[1], pt[2]))
            c.cut(tube(out, 1.8), 0.6)
    it.part("", c, 2200)
    pad = it.clay(np.array(model(0, 0.01, -0.008)) - 60, np.array(model(0, 0.01, -0.008)) + 60, 1.8)
    pose = Matrix(it.pose.T.tolist()).to_4x4()
    pose.translation = Vector(model(0, 0.006, -0.008))
    k = 1.0 / it.scale
    pad.melt(posed(box((0, 0, 0), (0.030 * k, 0.034 * k, 0.008 * k), None, 6), pose))
    pad.melt(tube([model(0, 0.008, -0.010), model(0, 0.022, -0.022)], [16, 18]), 6)
    it.part("", pad, 300, None, ((180, 167), 4, "thorn_plate"))
    it.smooth = 30
    it.relief = 0.45
    it.mirrors = [K.same, K.mirrored(0)]
    it.view = K.View(-90.0, 0.0)
    it.glow = [([(144, 90), (180, 90), (180, 124), (144, 124)], 1.6, 0.55)]


# --- The spiked shoulder guard --------------------------------------------------

def thorn_plate(it):
    icon = it.look()
    # The picture's right pauldron alone, traced as it lies and turned upright on the hero.
    icon.solid &= inside([(146, 92), (152, 62), (164, 48), (182, 40), (200, 30), (214, 8), (224, 32), (234, 46), (252, 40), (244, 62),
                          (240, 74), (255, 78), (242, 88), (250, 104), (248, 130), (232, 139), (200, 140), (186, 128), (166, 120), (146, 104)])
    # The steel no brighter than the icon's middle grey-blue: its white shine is pressed down.
    # The thorn painted in the middle of the dome is painted over: the real one stands higher, and the flat one paired
    # with the rivet like two eyes.
    solid = icon.solid.copy()
    icon.solid &= ~(inside([(187, 51), (198, 80), (185, 91), (172, 80)]))
    paint = icon.paint()
    icon.solid = solid
    lum = np.maximum(paint.mean(axis=2, keepdims=True), 1e-3)
    icon.painted = paint * (np.where(lum > 0.42, 0.42 + (lum - 0.42) * 0.35, lum) / lum)
    it.scale = 0.0017
    it.pose = _turned_up(-26.0)
    it.at = P(196, 86, -10)
    wrap = lambda x, up: -20.0 * ((x - 66.0) / 48.0) ** 2 - 12.0 * ((up - 46.0) / 52.0) ** 2  # noqa: E731
    lift = lambda px, py, out=0.0: P(px, py, float(wrap(px - 128.0, 128.0 - py)) + out)  # noqa: E731
    cap = [(151, 93), (156, 66), (167, 50), (183, 42), (203, 43), (222, 55), (233, 72), (238, 89), (228, 100), (212, 102), (188, 112),
           (173, 117), (158, 108)]
    c = it.clay((8, -46, -18), (130, 70, 96), 1.0)
    c.melt(pillow(cap, 32, 2, 34, 1.0, 0.1, wrap))
    c.cut(ball(lift(193, 82, -18), (36, 36, 33)), 2)  # hollow for the shoulder
    c.melt(tube([lift(px, py, 7) for px, py in ((152, 95), (160, 108), (174, 116), (189, 111), (212, 101), (229, 98), (238, 88))], 4.2), 0.8)
    c.melt(tube([lift(px, py, 8) for px, py in ((168, 52), (164, 74), (166, 96), (172, 112))], 3.0), 1.0)  # the raised seam
    # Two lames under it, each lapped over by what is above.
    one = [(160, 106), (190, 106), (236, 93), (245, 108), (242, 118), (196, 128), (181, 126)]
    two = [(180, 120), (196, 123), (240, 112), (247, 120), (246, 130), (228, 137), (199, 139), (188, 133)]
    for shape, out in ((one, 12), (two, 7)):
        c.melt(plate(shape, out - 14, out + 5, 2.0, wrap), 0.3)
        c.melt(tube([lift(*q, out + 5) for q in shape[2:]], 3.4), 0.3)
    for line in (((160, 113), (186, 121), (238, 104)), ((180, 128), (198, 134), (244, 122))):
        c.cut(tube([lift(*q, out_) for q, out_ in zip(line, (15, 17, 16))], 1.6), 0.4)
    # One rivet on the dome, as in the picture, and the rest on the plates.
    for px, py, out in ((167, 96, 24), (203, 121, 18), (236, 111, 18), (210, 132, 13)):
        c.melt(ball(lift(px, py, out), (4.0, 3.6, 4.0)), 0.3)
    it.part("", c, 1600)
    t = it.clay((0, -30, -20), (140, 100, 130), 1.0)
    # Four-sided thorns: the picture's four, and two on the side it does not show.
    for foot, tip, z0, z1, r in (((196, 62), (215, 13), 18, 40, 11.5), ((187, 70), (184, 30), 28, 58, 11.0), ((219, 72), (249, 47), 12, 24, 9.0),
                                 ((229, 86), (253, 80), 6, 16, 7.5), ((162, 64), (142, 38), 10, 28, 9.0), ((158, 88), (132, 82), 6, 24, 8.0)):
        base, end = np.array(lift(*foot, z0 - 4), float), np.array(P(*tip, float(wrap(foot[0] - 128.0, 128.0 - foot[1])) + z1), float)
        way = (end - base) / np.linalg.norm(end - base)
        t.melt(spun(tuple(base - way * 6), tuple(end), [(0, r), (0.3, r * 0.88), (1.0, 0.5)], 1.0, (0.4, 1, 0), 4))
        t.melt(hoop(tuple(base + way * 5), tuple(way), r * 0.72, 2.2), 0.5)
    it.part("", t, 500)
    it.smooth = 30
    it.relief = 0.5
    it.mirrors = [K.same, K.mirrored(1)]


ITEMS = {"wake_candle": wake_candle, "cold_welcome": cold_welcome, "carrion_sense": carrion_sense, "thorn_plate": thorn_plate,
         "shoulder_launcher": shoulder_launcher, "salvo_rack": salvo_rack, "behemoth_barrel": behemoth_barrel, "glass_charm": glass_charm, "bounty_fuse": bounty_fuse, "winter_heart": winter_heart, "storm_heart": storm_heart, "stopped_heart": stopped_heart}
