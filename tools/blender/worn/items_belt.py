"""What hangs at the belt, and what lies against it."""
import math

import bmesh
import bpy
import numpy as np

import paint as K
from clay import P, ball, band, box, hoop, inside, pillow, plate, spike, spun, stone, tube

UP = (0, 0, 1)
OUT = (0, 1, 0)


def rolled(roll, mid):
    """A thing drawn at a slant, modelled hanging straight. roll: how far the picture has it turned, degrees, its top to the
    right when above 0. Returns the view, and own(px, py): where the point of the picture is in the upright model, as a point
    of an upright picture."""
    c, s = math.cos(math.radians(roll)), math.sin(math.radians(roll))

    def own(px, py):
        x, up = px - mid[0], mid[1] - py
        return (128.0 + c * x - s * up, 128.0 - (s * x + c * up))
    return K.View(0, 0, roll, 1.0, mid[0] - 128.0, mid[1] - 128.0), own


def unproject(view, px, py, axis=1, value=0.0):
    """The point of the model with p[axis] = value that the picture has at (px, py)."""
    yaw, pitch, roll, zoom, dx, dy, _ = view.v
    turn = K.turn(yaw, pitch, roll)
    seen = np.array(((px - 128 - dx) / zoom, 0.0, (128 + dy - py) / zoom))
    base, step = turn.T @ seen, turn.T @ np.array((0.0, 1.0, 0.0))
    return base + step * (value - base[axis]) / step[axis]


def fit_on(it, clay, faces, *guess, **how):
    """Finds the view on a plain form of the thing, so that what is cut and added next can be placed where the picture has it."""
    it.part("_hang", clay, faces)
    it.fit(*guess, **how)
    bpy.data.objects.remove(it.parts.pop()[1])
    it.clays.pop()


def wrapped(at, squeeze=0.55):
    """For a turned thing: what goes round its sides is drawn from what the picture has in front, narrowed, not mirrored
    edge to edge."""
    at = np.asarray(at, float)

    def go(p, n):
        d, m = p - at, n.copy()
        back = d[:, 1] < 0
        d[back, 1] *= -1
        m[back, 1] *= -1
        phi = np.arctan2(d[:, 0], d[:, 1])
        r, turn = np.hypot(d[:, 0], d[:, 1]), phi * (squeeze - 1.0)
        d[:, 0], d[:, 1] = r * np.sin(phi * squeeze), r * np.cos(phi * squeeze)
        c, sn = np.cos(turn), np.sin(turn)
        m[:, 0], m[:, 1] = m[:, 0] * c + m[:, 1] * sn, m[:, 1] * c - m[:, 0] * sn
        return d + at, m
    return go


def links(it, suffix, points, long, wide, r, swatch, pivot, first=0, sides=3):
    """A chain of few-sided links as their own mesh: clay makes crumbs of so thin a thing."""
    line = np.array(stone.curve(points, 10))
    step = np.linalg.norm(np.diff(line, axis=0), axis=1)
    along = np.concatenate([[0], np.cumsum(step)])
    count = max(1, round(along[-1] / (long - 2.4 * r)))
    verts, faces = [], []
    half = (long - wide) / 2.0
    for i in range(count):
        s = (i + 0.5) * along[-1] / count
        at = np.array([np.interp(s, along, line[:, k]) for k in range(3)])
        a = np.array([np.interp(max(s - 3, 0), along, line[:, k]) for k in range(3)])
        b = np.array([np.interp(min(s + 3, along[-1]), along, line[:, k]) for k in range(3)])
        d = (b - a) / np.linalg.norm(b - a)
        flat = np.cross(d, OUT)
        flat = flat / np.linalg.norm(flat) if np.linalg.norm(flat) > 1e-3 else np.array((1.0, 0, 0))
        across = flat if (i + first) % 2 else 0.35 * flat + np.array(OUT, float)
        across -= d * float(across @ d)
        across /= np.linalg.norm(across)
        lift = np.cross(d, across)
        loop = []
        for k in range(8):
            t = math.pi / 8 + k * math.pi / 4
            loop.append(at + d * (math.cos(t) * wide / 2 + math.copysign(half, math.cos(t))) + across * math.sin(t) * wide / 2)
        n0 = len(verts)
        for k in range(8):
            way = loop[(k + 1) % 8] - loop[k - 1]
            way /= np.linalg.norm(way)
            side = np.cross(lift, way)
            for j in range(sides):
                w = 2 * math.pi * j / sides
                verts.append(loop[k] + (side * math.cos(w) + lift * math.sin(w)) * r)
        for k in range(8):
            for j in range(sides):
                p, q = n0 + k * sides, n0 + ((k + 1) % 8) * sides
                u, v = j, (j + 1) % sides
                faces += [(p + u, q + u, q + v), (p + u, q + v, p + v)]
    mesh = bpy.data.meshes.new("links")
    mesh.from_pydata([v.tolist() for v in verts], [], faces)
    work = bmesh.new()
    work.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(work, faces=work.faces)
    if work.calc_volume(signed=True) < 0.0:
        bmesh.ops.reverse_faces(work, faces=work.faces)
    work.to_mesh(mesh)
    work.free()
    obj = bpy.data.objects.new("links", mesh)
    bpy.context.scene.collection.objects.link(obj)
    it.part(suffix, obj, 0, pivot, swatch)


def funeral_bell(it):
    it.look()
    it.scale = 0.00068
    wall = [(0, 4), (0.03, 24), (0.08, 38), (0.16, 49), (0.2, 51), (0.42, 54), (0.62, 62), (0.72, 69), (0.86, 80), (1.0, 91)]
    top, foot = P(128, 72), P(128, 212)
    c = it.clay((-95, -95, -118), (95, 95, 60), 1.8)
    c.melt(spun(top, foot, wall))
    for py, r in ((93, 50), (102, 52), (163, 62), (172, 65)):
        c.melt(hoop(P(128, py), (0, 0, 1), r, 2.6), 1.5)
    c.melt(hoop(P(128, 210), (0, 0, 1), 90, 4), 2)
    c.cut(spun(P(128, 86), P(128, 216), [(t, r - 8) for t, r in wall[1:-1]] + [(1.0, 86)]))
    c.cut(tube([(14, 60, -8), (4, 60, -20), (-3, 66, -38), (-14, 72, -55), (-20, 84, -74), (-24, 92, -88)], [1, 2, 3, 4, 4, 5]), 0.5)
    c.melt(tube([P(128, 100), P(128, 215)], 5))
    c.melt(ball(P(128, 222), 17), 4)
    it.part("_hang", c, 1500, P(128, 9))
    y = it.clay((-106, -26, 36), (106, 26, 120), 1.6)
    y.melt(tube([P(44, 58), P(75, 44), P(128, 27), P(181, 44), P(212, 58)], [13, 11, 11, 11, 13]))
    for s in (-1, 1):
        y.melt([ball(P(128 + s * 88, 47), (13, 13, 12)), ball(P(128 + s * 82, 76), (13, 13, 12))], 6)
        y.melt(band(P(128 + s * 17, 32), (1, 0, 0.0), 14, 13, 5, 1.25, (0, 1, 0)), 1)
        y.melt(tube([P(128 + s * 12, 72), P(128 + s * 17, 58), P(128 + s * 8, 46), P(128, 44)], 4), 1)
    it.part("_hang", y, 700, P(128, 9))
    it.fit(0, -10)
    it.mirrors = [K.same, K.mirrored(1), K.spun_round((0, 0, 0), (0, 0, 1), 60), K.spun_round((0, 0, 0), (0, 0, 1), -60)]
    it.glow = [([(80, 200), (190, 200), (200, 250), (70, 250)], 0.9, 0.5)]
    it.belt(P(128, 9))


def soul_jar(it):
    it.look()
    it.scale = 0.0006
    c = it.clay((-90, -90, -112), (90, 90, 122), 1.9)
    c.melt(spun(P(128, 58), P(128, 238), [(0, 62), (0.1, 63), (0.14, 66), (0.2, 78), (0.27, 82), (0.93, 82), (0.98, 78), (1.0, 72)]))
    c.melt([hoop(P(128, 66), (0, 0, 1), 63, 3.5), hoop(P(128, 77), (0, 0, 1), 65, 2.5)], 1.5)
    c.melt(spun(P(128, 20), P(128, 60), [(0, 62), (0.06, 69), (0.94, 70), (1.0, 67)]))
    c.cut(spun(P(128, 9), P(128, 24), [(0, 55), (1, 54)]), 1.5)
    c.chisel(26, 22, (0.6, 1.6), 4, (-90, -90, 60), (90, 90, 122), 0.4)
    it.part("_hang", c, 1300, P(128, 5))
    it.fit(0, 14)
    glass = lambda q: q[:, 2] < 62  # noqa: E731 - below the lid
    turns = [K.where(K.spun_round((0, 0, 0), UP, d), glass) for d in (120, -120)]
    it.mirrors = [K.same] + turns + [K.where(K.mirrored(1), lambda q: ~glass(q))]
    it.glow = [([(66, 78), (194, 78), (196, 240), (60, 240)], 0.9, 0.45)]
    it.belt(P(128, 5))


def mad_censer(it):
    """A turned brass censer, pierced, on three short chains gathered at the ring. Its smoke is the game's."""
    it.look(drop=[[(28, 20), (76, 20), (80, 112), (100, 148), (92, 166), (78, 154), (28, 120)],
                  [(140, 14), (232, 14), (232, 122), (185, 132), (172, 150), (160, 164), (146, 158), (146, 128), (158, 120), (138, 100)],
                  [(0, 0), (256, 0), (256, 80), (0, 80)], [(46, 70), (104, 70), (80, 142), (66, 158), (46, 158)],
                  [(146, 70), (175, 70), (196, 158), (178, 158), (168, 135)]])
    it.scale = 0.00068
    body = [(80, 4), (90, 8), (95, 9), (98, 12), (103, 21), (110, 28), (114, 31), (122, 31), (125, 25), (129, 27), (139, 27),
            (141, 32), (145, 42), (152, 51), (161, 57), (170, 60), (173, 63), (180, 63), (183, 58), (192, 54), (202, 46),
            (210, 35), (216, 22), (221, 20), (228, 31), (233, 37), (241, 37), (246, 32)]
    top, foot = P(120, 80), P(120, 246)
    c = it.clay((-75, -68, -122), (60, 68, 54), 1.5)
    c.melt(spun(top, foot, [((py - 80) / 166.0, r) for py, r in body]))
    for py, r, t in ((121, 31, 2.6), (138, 28, 2.2), (176, 63, 3.2), (240, 35, 2.5)):
        c.melt(hoop(P(120, py), UP, r, t), 1)
    # The star holes, shallow: the paint keeps them dark.
    for deg in (0, 72, 144, 216, 288):
        a = math.radians(deg)
        x, out = math.sin(a), math.cos(a)
        at = np.array((-8 + 56 * x, 56 * out, -31.0))
        way = np.array((x, out, 0.5))
        way /= np.linalg.norm(way)
        side = np.cross(way, UP)
        side /= np.linalg.norm(side)
        lift = np.cross(side, way)
        c.cut([spike(at, at + side * 13, 5.5, 0.5), spike(at, at - side * 13, 5.5, 0.5),
               spike(at, at + lift * 14, 5.5, 0.5), spike(at, at - lift * 14, 5.5, 0.5)], 0.5)
    c.melt(hoop(P(120, 86), OUT, 7, 3.0), 0.5)
    for x in (56, 184):
        c.melt(hoop(P(x, 167), OUT, 9, 3.4), 1)
    it.part("_hang", c, 870, P(120, 28))
    it.fit(0, 10, reach=(5, 8, 3, 0.08, 8, 10, 0.0))
    body_of = lambda q: (q[:, 2] < 40) & (np.abs(q[:, 0] + 8) < 66)  # noqa: E731
    turns = [K.where(K.spun_round((-8, 0, 0), UP, d), body_of) for d in (50, -50, 100, -100, 150, -150)]
    it.mirrors = [K.same, K.mirrored(1)] + turns
    ring = P(120, 26)
    gold = ((110, 198), 6)
    for x, mid in ((56, (80, 100)), (184, (160, 100))):
        links(it, "_hang", [P(x, 160), P(*mid), P(120 + (x - 120) * 0.1, 36)], 25, 15, 3.6, gold, ring)
    links(it, "_hang", [P(120, 80), P(120, 36)], 25, 15, 3.6, gold, ring, 1)
    it.belt(ring)


def ferrymans_chain(it):
    """A hook and a lantern on a short chain, hung over the belt ring as the picture drapes them."""
    it.look(drop=[[(232, 150), (256, 150), (256, 240), (232, 240)], [(150, 160), (174, 160), (174, 225), (150, 225)]], level=0.75)
    it.scale = 0.00068
    ring = P(178, 7)
    hook = [(110, 104), (127, 112), (120, 128), (119, 142), (126, 166), (131, 196), (117, 222), (101, 242), (49, 244), (17, 209),
            (15, 170), (10, 167), (30, 144), (60, 121), (49, 143), (48, 160), (53, 177), (40, 164), (33, 172), (32, 196),
            (56, 213), (84, 212), (99, 196), (104, 183), (104, 168), (96, 136), (105, 114)]
    c = it.clay((-122, -16, -122), (10, 16, 52), 1.4)
    c.melt(pillow(hook, 11, 0, 9))
    c.melt(hoop(P(126, 92), OUT, 15.5, 4.5), 1.5)
    it.part("_hang", c, 600, ring)
    lamp = it.clay((32, -44, -112), (120, 44, 26), 1.4)
    for shape, sides in ((((124, 4), (134, 7), (137, 13), (146, 27), (149, 36), (159, 36), (161, 28)), 6),
                         (((160, 27), (205, 24), (206, 30), (217, 30), (219, 18), (236, 2)), 6)):
        a, b = shape[0][0], shape[-1][0]
        lamp.melt(spun(P(203, a), P(203, b), [((py - a) / (b - a), r) for py, r in shape], flats=sides), 0.5)
    lamp.melt(hoop(P(203, 114), OUT, 10.5, 3.6), 0.5)
    for k in range(6):
        a = math.radians(60 * k + 30)
        x, out = 27.0 * math.sin(a), 27.0 * math.cos(a)
        lamp.melt(tube([(75 + x, out, -30), (75 + x * 0.92, out * 0.92, -77)], 3.0), 0.5)
    it.part("_hang", lamp, 740, ring)
    steel = ((112, 150), 4)
    links(it, "_hang", [P(127, 86), P(139, 62), P(146, 45), P(160, 28), P(178, 19)], 30, 18, 3.8, steel, ring)
    links(it, "_hang", [P(178, 19), P(198, 22), P(213, 37), P(217, 60), P(212, 86), P(204, 106)], 30, 18, 3.8, steel, ring)
    turned = [K.where(K.spun_round((75, 0, 0), UP, d), lambda q: q[:, 0] > 36) for d in (60, -60, 120, -120)]
    it.mirrors = [K.same, K.mirrored(1)] + turned
    it.glow = [([(177, 160), (233, 160), (233, 207), (177, 207)], 1.0, 0.45)]
    it.belt(ring)


def ash_pouch(it):
    """A sack open at the top with ash in it, hung by two cords of its mouth. Smoke and sparks are the game's."""
    it.look(drop=[[(80, 0), (170, 0), (170, 52), (140, 54), (80, 54)]])
    it.scale = 0.00065
    body = [(236, 40), (232, 60), (221, 76), (205, 84), (188, 82), (170, 72), (150, 58), (134, 45), (122, 44), (110, 52),
            (96, 63), (84, 72), (76, 75)]
    c = it.clay((-92, -80, -118), (92, 80, 62), 1.9)
    c.melt(spun(P(128, 236), P(128, 76), [((236 - py) / 160.0, r) for py, r in body], 0.85))
    c.cut(spun(P(128, 118), P(128, 60), [(0, 30), (0.25, 44), (0.6, 56), (1.0, 68)], 0.85), 1)
    for deg in (35, 100, 160, 215, 285, 340):
        a = math.radians(deg)
        c.cut(ball((74 * math.sin(a), 64 * math.cos(a), 57), (16, 16, 11)), 3)
    c.melt(spun(P(128, 116), P(128, 72), [(0, 46), (0.35, 44), (0.7, 26), (1.0, 3)], 0.85))
    c.melt(hoop(P(128, 126), UP, 45.5, 5.0, 0.86), 1)
    for x in (-19, 19):
        c.melt(tube([(x - 9, 40, 1), (x + 9, 40, 1)], 5), 0.5)
    c.melt(ball((31, 37, 0), 8.5), 1)
    cords = [[(-44, 8, 3), (-68, 10, -6), (-85, 12, -24)], [(44, 8, 3), (68, 8, 4), (85, 8, -13)], [(32, 40, -2), (40, 62, -24), (45, 70, -46)]]
    for line in cords:
        c.melt(tube(line, 4.6), 0.5)
        end = np.array(line[-1], float)
        c.melt(ball(end + (0, 0, -7), 9.5))
        c.melt([spike(end + (0, 0, -13), end + (dx, 0, -28), 4.5, 1.8) for dx in (-6, 1, 7)], 1)
    it.part("_hang", c, 1600, P(128, 34))
    it.fit(0, 18, reach=(6, 8, 4, 0.1, 8, 10, 0.0))
    body_of = lambda q: (q[:, 2] < -8) & (np.abs(q[:, 0]) < 90)  # noqa: E731
    it.mirrors = [K.same, K.mirrored(1), K.mirrored(0)] + [K.where(K.spun_round((0, 0, 0), UP, d), body_of) for d in (70, -70)]
    rope = ((168, 160), 3)
    ring = P(128, 32)
    r = it.clay((-80, -14, 30), (80, 14, 96), 1.4)
    for s in (-1, 1):
        r.melt(tube([(s * 68, 0, 46), (s * 40, 0, 74), (s * 6, 0, 90)], 4.4))
    it.part("_hang", r, 160, ring, rope)
    it.belt(ring)


def rusted_key(it):
    """Drawn at a slant, hung straight down by its bow."""
    it.look()
    it.scale = 0.00066
    view, own = rolled(43.0, (127, 126))
    at = lambda px, py, out=0.0: np.array(P(*own(px, py), out))  # noqa: E731
    turned = lambda pts: [own(*q) for q in pts]  # noqa: E731
    bow = [(167, 11), (191, 12), (207, 23), (217, 27), (230, 47), (238, 70), (233, 90), (222, 103), (206, 111), (184, 108),
           (166, 101), (155, 82), (141, 75), (133, 58), (134, 37), (146, 20)]
    holes = [(plate([own(x + rad * math.cos(t / 12 * math.pi), y + rad * math.sin(t / 12 * math.pi)) for t in range(24)], -20, 20, 0.5))
             for x, y, rad in ((172, 48, 22.5), (203, 75, 23.5))]
    c = it.clay((-72, -18, -140), (72, 18, 130), 1.35)
    c.melt(plate(turned(bow), -9, 9, 5.0))
    c.cut(holes, 2)
    foot, neck = at(31, 214), at(160, 77)
    c.melt(spun(foot, neck, [(0, 12.5), (0.07, 12.5), (0.09, 11), (1, 10.5)]), 1)
    way = (neck - foot) / np.linalg.norm(neck - foot)
    for px, py, rad in ((127, 112, 17), (140, 98, 18)):
        m = at(px, py)
        c.melt(spun(m - way * 6, m + way * 6, [(0, rad - 3), (0.3, rad), (0.7, rad), (1, rad - 3)]), 0.5)
    c.cut(spun(at(25, 221), at(40, 205), [(0, 6), (1, 6)]), 0.5)
    bit = [(72, 168), (83, 177), (90, 183), (88, 192), (95, 196), (102, 190), (118, 206), (106, 219), (94, 208), (85, 212), (82, 219),
           (92, 228), (80, 245), (64, 229), (69, 220), (62, 222), (49, 210), (56, 196), (64, 182)]
    c.melt(plate(turned(bit), -6, 6, 2.0), 0.5)
    c.chisel(20, 14, (0.5, 1.4), 2, (-72, -18, 40), (72, 18, 130), 0.4)
    it.part("_hang", c, 1250, P(*own(188, 8)))
    it.view = view
    x = float(at(95, 146)[0])
    shaft = lambda q: (q[:, 2] < 30) & (np.abs(q[:, 0] - x) < 16)  # noqa: E731
    it.mirrors = [K.same, K.mirrored(1)] + [K.where(K.spun_round((x, 0, 0), UP, d), shaft) for d in (90, -90)]
    top = at(183, 33)
    top = (float(top[0]), 0.0, float(c_top(it) + 10))
    it.parts[-1] = (it.parts[-1][0], it.parts[-1][1], top, None)
    it.belt(top)


def c_top(it):
    """The highest point of the part made last."""
    return max(v.co.z for v in it.parts[-1][1].data.vertices)


def crooked_die(it):
    """A bone die with dimples on every face and an eye on the front one."""
    it.look()
    it.scale = 0.0006
    h = 80.0

    def cube():
        c = it.clay((-90, -90, -90), (90, 90, 90), 2.0)
        c.melt(box((0, 0, 0), (h, h, h), None, 20))
        c.chisel(40, 30, (0.6, 2.0), 3, (-90, -90, -90), (90, 90, 90), 0.5)
        return c

    fit_on(it, cube(), 1500, 45, 24, reach=(8, 6, 4, 0.08, 8, 8, 0.0))
    on_face = lambda px, py, axis, side: unproject(it.view, px, py, axis, side * h)  # noqa: E731
    top = [on_face(px, py, 2, 1) for px, py in ((129, 26), (73, 53), (129, 53), (186, 53), (129, 81))]
    left = [on_face(px, py, 0, -1) for px, py in ((42, 102), (98, 130), (70, 153), (43, 177), (99, 204))]
    front = [on_face(px, py, 1, 1) for px, py in ((215, 101), (157, 205))]
    eye = on_face(184, 150, 1, 1)
    spun_at = lambda p, deg: K.spun_round((0, 0, 0), UP, deg)(p[None], p[None])[0][0]  # noqa: E731
    dots = [(p, 2, 1) for p in top] + [(p, 0, -1) for p in left] + [(p, 1, 1) for p in front]
    dots += [(spun_at(p, 180), 0, 1) for p in left] + [(spun_at(p, 90), 1, -1) for p in left]
    dots += [(p * (1, 1, -1), 2, -1) for p in top]
    c = cube()
    for p, axis, side in dots:
        way = np.zeros(3)
        way[axis] = side
        r = np.array((17.0, 17.0, 17.0))
        r[axis] = 7.0
        c.cut(ball(p + way * 1.0, r), 2)
    r = np.array((40.0, 9.0, 24.0))
    c.cut(ball(eye + (0, 2, 0), (r[0], 7, r[2])), 2)
    c.melt(ball(eye + (0, -8, 0), (22, 12, 19)), 1)
    for s in (-1, 1):
        lid = [eye + (-36, -1, 0), eye + (-14, 2, s * 19), eye + (10, 2, s * 19), eye + (36, -1, 2)]
        c.melt(tube([tuple(p) for p in lid], 5.5), 2)
    top_point = (0.0, 0.0, 142.0)
    it.part("_hang", c, 1600, top_point)
    on_left = lambda q: q[:, 0] < -52  # noqa: E731
    it.mirrors = [K.same, K.where(K.spun_round((0, 0, 0), UP, 180), on_left), K.where(K.spun_round((0, 0, 0), UP, -90), on_left),
                  K.mirrored(2)]
    it.glow = [([(168, 130), (222, 128), (228, 150), (200, 172), (168, 165)], 0.9, 0.6)]
    cord = it.clay((-14, -14, 66), (14, 14, 146), 1.6)
    cord.melt(tube([(0, 0, h - 4), (3, 0, 104), (0, 0, 136)], 5.5))
    cord.melt(ball((0, 0, h + 3), (11, 11, 7)), 2)
    it.part("_hang", cord, 140, top_point, ((168, 160), 3, "ash_pouch"))
    it.belt(top_point)


def hourglass(it, post, cap_wide, glass_wide, sides, screws):
    """The frame and glass of the two hourglasses: two turned posts at the sides, as the picture has them."""
    it.scale = 0.00068
    c = it.clay((-82, -82, -112), (82, 82, 128), 1.8)
    for a, b in ((27, 50), (211, 233)):
        c.melt(spun(P(128, b), P(128, a), [(0, cap_wide - 6), (0.2, cap_wide), (0.8, cap_wide), (1, cap_wide - 6)], flats=sides))
    for py in (52, 209):
        c.melt(hoop(P(128, py), UP, 46 * glass_wide, 5.5), 1)
    glass = [(46, 44), (60, 46), (76, 46), (90, 42), (103, 31), (113, 18), (122, 9), (129, 7), (136, 9), (145, 18), (158, 31),
             (172, 43), (188, 46), (200, 45), (214, 38)]
    c.melt(spun(P(128, 214), P(128, 46), [((214 - py) / 168.0, r * glass_wide) for py, r in glass[::-1]]), 1)
    knobs = [(48, 8), (57, 10), (64, 6), (84, 9), (103, 9.5), (114, 6), (122, 10), (130, 11), (138, 6), (156, 9.5), (185, 7),
             (198, 6), (204, 10), (214, 8)]
    for x in (-post, post):
        c.melt(spun((x, 0, 80), (x, 0, -86), [((py - 48) / 166.0, r) for py, r in knobs]), 0.8)
    for x in screws:
        c.melt(ball((x, 0, 101), (8, 8, 6)), 0.5)
    c.melt(hoop(P(128, 22), OUT, 9, 4), 0.8)
    it.part("_hang", c, 1650, P(128, 10))
    it.fit(0, 12, reach=(4, 6, 3, 0.08, 6, 8, 0.0))
    inner = lambda q: (np.abs(q[:, 2]) < 74) & (np.abs(q[:, 0]) < 47)  # noqa: E731
    it.mirrors = [K.same, K.mirrored(1)] + [K.where(wrapped((0, 0, 0), 0.3), inner)]
    for x in (-post, post):
        own = lambda q, x=x: (np.abs(q[:, 0] - x) < 12) & (np.abs(q[:, 2]) < 82)  # noqa: E731
        it.mirrors += [K.where(K.spun_round((x, 0, 0), UP, d), own) for d in (70, -70)]
    it.belt(P(128, 10))


def last_stand(it):
    """Iron, eight-sided, dark sand with a violet stream."""
    it.look()
    it.glow = [([(119, 116), (138, 116), (152, 166), (104, 166)], 1.0, 0.45)]
    hourglass(it, 58.0, 76.0, 1.0, 8, (-55, 55))


def sand_clock(it):
    """Wood and brass, round, white sand."""
    it.look()
    hourglass(it, 55.0, 70.0, 0.92, 0, ())


def reprieve(it):
    """A pocket watch hung by its bow, its lid with a skull fallen open."""
    it.look()
    it.scale = 0.00064
    view, own = rolled(24.0, (155, 135))
    at = lambda px, py, out=0.0: np.array(P(*own(px, py), out))  # noqa: E731
    c = it.clay((-128, -24, -132), (84, 46, 146), 1.6)
    c.melt(spun(at(155, 135, -20), at(155, 135, 18), [(0, 58), (0.12, 69), (0.35, 76), (0.7, 76), (1.0, 68)]))
    c.cut(spun(at(152, 133, 11), at(152, 133, 30), [(0, 58), (1, 60)]), 1)
    c.melt(hoop(tuple(at(153, 134, 17)), OUT, 64, 5.5), 1)
    c.melt(spun(at(188, 63), at(198, 40), [(0, 11), (0.3, 8), (0.6, 10), (1.0, 8)]), 1)
    c.melt(spun(at(196, 45), at(202, 30), [(0, 12), (0.2, 16), (0.8, 16), (1, 11)], flats=12), 0.5)
    c.melt(hoop(tuple(at(201, 34)), OUT, 25, 4.8), 0.5)
    turn = math.radians(33)
    oval = [own(85 + 73 * math.cos(t) * math.cos(turn) - 43 * math.sin(t) * math.sin(turn),
                193 + 73 * math.cos(t) * math.sin(turn) + 43 * math.sin(t) * math.cos(turn))
            for t in np.linspace(0, 2 * math.pi, 40)[:-1]]
    lid = stone.polygon(*(np.mgrid[0:256, 0:256][::-1] + 0.5), oval)
    c.melt(plate(lid, 18, 29, 4.0), 0.5)
    c.melt(pillow(lid, 9, 28, 20, 1.0, 0.0), 1)
    c.cut(pillow(lid + 17.0, 5, 40, 14, 0.0, 1.0), 1)
    c.melt(tube([tuple(at(108, 188, 10)), tuple(at(122, 180, 20))], 8), 1)
    skull = lambda px, py, out: tuple(at(px, py, out))  # noqa: E731
    c.melt(ball(skull(73, 192, 33), (17, 9, 16)), 2)
    c.melt(ball(skull(71, 210, 32), (11, 7, 10)), 2)
    for px, py in ((64, 198), (80, 202)):
        c.cut(ball(skull(px, py, 43), (5.5, 6, 6)), 1)
    it.part("_hang", c, 1550, P(129, -18))
    disc = it.clay((-72, -30, -72), (72, -14, 72), 1.8)
    disc.melt(spun(at(155, 135, -23), at(155, 135, -17), [(0, 55), (0.5, 64), (1, 66)]))
    it.part("_hang", disc, 100, P(129, -18), ((165, 140), 4, "proud_shield"))
    it.view = view
    face = at(153, 134)
    off_dial = lambda q: np.hypot(q[:, 0] - face[0], q[:, 2] - face[2]) > 60  # noqa: E731
    it.mirrors = [K.same, K.where(K.mirrored(1), off_dial)]
    it.glow = [([(int(152 + 55 * math.cos(t / 8 * math.pi)), int(133 + 55 * math.sin(t / 8 * math.pi))) for t in range(16)], 0.45, 0.6)]
    it.belt(P(129, -18))


def venom_gland(it):
    """A faceted gland in two iron clamps, hung by its stem, venom dripping from its mouth."""
    it.look(drop=[[(186, 0), (240, 0), (240, 40), (208, 34), (194, 26)]])
    it.scale = 0.00054
    view, own = rolled(35.0, (125, 120))
    at = lambda px, py, out=0.0: np.array(P(*own(px, py), out))  # noqa: E731
    turned = lambda pts: [own(*q) for q in pts]  # noqa: E731
    body = [(50, 100), (60, 82), (82, 62), (99, 45), (124, 35), (156, 35), (184, 38), (201, 55), (204, 78), (205, 107), (196, 135),
            (181, 165), (149, 185), (119, 193), (91, 192), (79, 201), (64, 196), (54, 180), (59, 165), (50, 147), (47, 120)]
    yy, xx = np.mgrid[0:256, 0:256] + 0.5
    skin = stone.polygon(xx, yy, turned(body))
    thick, wide = 56.0, 62.0

    def swell(x, up):
        i = np.clip((x + 128).astype(int), 0, 255)
        j = np.clip((128 - up).astype(int), 0, 255)
        k = np.clip(-skin[j, i] / wide, 0.0, 1.0)
        return thick * np.sqrt(np.maximum(1.0 - (1.0 - k) ** 2, 0.0))

    c = it.clay((-96, -70, -110), (112, 70, 144), 1.8)
    c.melt(pillow(turned(body), thick, 0, wide))
    c.melt(tube([tuple(at(166, 60)), tuple(at(186, 36)), tuple(at(197, 20))], [23, 17, 13]), 6)
    c.melt(spun(at(72, 185), at(64, 199), [(0, 12), (0.6, 10), (1, 13)]), 3)
    c.chisel(150, 30, (0.8, 2.6), 5, (-96, -70, -110), (112, 70, 144), 0.25)
    it.part("_hang", c, 1100, P(131, -12))
    clamps = it.clay((-96, -70, -110), (130, 70, 112), 1.5)
    for shape, screw in (([(37, 63), (60, 45), (79, 55), (91, 51), (112, 63), (90, 88), (68, 81), (62, 91), (41, 79)], (56, 61)),
                         ([(145, 121), (169, 97), (193, 118), (196, 139), (224, 155), (221, 168), (204, 187), (170, 162), (168, 141)],
                          (199, 155))):
        for side in (1, -1):
            clamps.melt(plate(turned(shape), -7, 7, 2.5, lambda x, up, side=side: side * swell(x, up)), 0.5)
            sx, sup = P(*own(*screw))[0], P(*own(*screw))[2]
            here = side * (float(swell(np.array(sx), np.array(sup))) + 7)
            clamps.melt(spun((sx, here - side * 3, sup), (sx, here + side * 3, sup), [(0, 9), (0.7, 9), (1, 7)]), 0.5)
    it.part("_hang", clamps, 560, P(131, -12))
    it.view = view
    it.mirrors = [K.same, K.mirrored(1)]
    it.glow = [([(76, 72), (150, 48), (184, 100), (140, 172), (72, 176), (56, 130)], 0.3, 0.55)]
    mouth = at(68, 195)
    drip = it.clay(mouth + (-18, -18, -60), mouth + (18, 18, 8), 1.3)
    drip.melt(tube([tuple(mouth), tuple(mouth + (0, 0, -18)), tuple(mouth + (0, 0, -36))], [7, 3.2, 5]))
    drip.melt(ball(mouth + (0, 0, -40), (10, 10, 12)), 3)
    it.part("_hang", drip, 140, P(131, -12), ((66, 228), 4))
    it.belt(P(131, -12))


def tear_vial(it):
    """A corked phial hung upright, its chain ending in the fallen tear."""
    it.look(drop=[[(178, 46), (225, 46), (225, 170), (178, 170)], [(140, 155), (180, 155), (180, 225), (140, 225)]])
    it.scale = 0.00058
    view, own = rolled(30.5, (128, 128))
    x = -4.5
    c = it.clay((-46, -40, -140), (38, 40, 130), 1.6)
    glass = [(-133, 4), (-129, 17), (-119, 28), (-103, 34.5), (30, 35), (45, 32), (56, 24.5), (66, 24), (68, 31), (80, 32), (83, 27)]
    c.melt(spun((x, 0, -133), (x, 0, 83), [((up + 133) / 216.0, r) for up, r in glass]))
    c.melt(hoop((x, 0, 74), UP, 28.5, 5.0), 0.5)
    c.melt(spun((x, 0, 78), (x, 0, 122), [(0, 19), (1, 23)], flats=10), 0.5)
    it.part("_hang", c, 1300, (x, 0, 132))
    it.view = view
    body = lambda q: q[:, 2] < 68  # noqa: E731

    def tear_glass(p, n):  # the tear hangs free of the picture's: it takes the shine of the glass beside it
        mine = ((p[:, 0] > x + 34) & (p[:, 2] > -46) & (p[:, 2] < 14))[:, None]
        off = np.clip((p[:, 0] - (x + 52)) * 1.1 - 8, -26, 26)
        q = np.stack([x + off, np.sqrt(35.0 ** 2 - off ** 2), p[:, 2] - 62], 1)
        m = np.stack([off / 35.0, q[:, 1] / 35.0, np.zeros(len(p))], 1)
        return np.where(mine, q, p), np.where(mine, m, 0.0)

    it.mirrors = [K.same, tear_glass, K.mirrored(1)] + [K.where(K.spun_round((x, 0, 0), UP, d), body) for d in (55, -55, 110, -110)]
    it.glow = [([(36, 150), (110, 118), (152, 130), (96, 236), (50, 245), (32, 215)], 0.4, 0.6)]
    steel = ((112, 150), 4, "ferrymans_chain")
    end = (x + 52, 0, 8)
    links(it, "_hang", [(x + 28, 0, 73), (x + 46, 0, 62), (x + 52, 0, 36), end], 22, 13, 3.3, steel, (x, 0, 132))
    tear = it.clay((x + 34, -18, -46), (x + 70, 18, 14), 1.2)
    tear.melt(spun((x + 52, 0, 10), (x + 52, 0, -40), [(0, 3), (0.2, 7), (0.45, 14), (0.7, 19), (0.88, 16), (1, 4)]))
    it.part("_hang", tear, 220, (x, 0, 132))
    it.belt((x, 0, 132))


def oil_flask(it):
    """A faceted flask of black oil with a burning rag in its neck, hung by two cords of the neck."""
    flame = [(178, 8), (224, 8), (226, 100), (214, 116), (198, 106), (190, 70), (177, 40)]
    it.look(drop=[flame])
    it.scale = 0.00064
    view, own = rolled(22.0, (96, 178))
    at = lambda px, py, out=0.0: np.array(P(*own(px, py), out))  # noqa: E731
    c = it.clay((-80, -80, -78), (80, 80, 130), 1.8)
    body = [(-68, 24), (-63, 45), (-47, 62), (-18, 70), (14, 67), (38, 54), (55, 35), (66, 24), (100, 21), (103, 28), (115, 29), (119, 24)]
    c.melt(spun((0, 0, -68), (0, 0, 119), [((up + 68) / 187.0, r) for up, r in body], flats=10, hint=OUT), 1)
    c.melt(hoop((0, 0, 110), UP, 26, 5.5), 0.5)
    c.cut(spun((0, 0, 100), (0, 0, 132), [(0, 17), (1, 17)]), 1)
    c.chisel(30, 40, (0.6, 2.0), 7, (-80, -80, -70), (80, 80, 50), 0.3)
    top = (0, 0, 182)
    it.part("_hang", c, 1000, top)
    rag = it.clay((-30, -24, 70), (90, 24, 168), 1.4)
    rag.melt(tube([(0, 0, 96), tuple(at(146, 46)), tuple(at(172, 46)), tuple(at(185, 76)), tuple(at(190, 104)), tuple(at(193, 128))],
                  [11, 14, 14.5, 12, 14, 7.5]), 1)
    it.part("_hang", rag, 320, top)
    end = at(193, 128)
    drip = it.clay(end + (-14, -14, -56), end + (14, 14, 12), 1.2)
    drip.melt(tube([tuple(end + (0, 0, 6)), tuple(end + (0, 0, -20)), tuple(end + (0, 0, -34))], [6.5, 3.0, 4.5]))
    drip.melt(ball(end + (0, 0, -40), (8, 8, 11)), 3)
    it.part("_hang", drip, 110, top, ((70, 200), 6))
    cord = it.clay((-30, -34, 84), (30, 34, 186), 1.5)
    cord.melt(hoop((0, 0, 92), UP, 25, 5.0), 0.5)
    for side in (-1, 1):
        cord.melt(tube([(0, side * 27, 92), (0, side * 24, 140), (0, side * 4, 176)], 4.2), 1)
    it.part("_hang", cord, 220, top, ((168, 160), 3, "ash_pouch"))
    it.view = view
    round_ = lambda q: (q[:, 2] < 82) & (np.abs(q[:, 0]) < 75)  # noqa: E731
    lean = K.turn(0, 0, 22.0)

    def level(p, n):  # the belly is painted unleant: it is round, so the picture still covers it
        belly = (p[:, 2] < 44)[:, None]
        return np.where(belly, p @ lean, p), np.where(belly, n @ lean, n)

    sides = [K.where(K.both(K.spun_round((0, 0, 0), UP, d), level), round_) for d in (90, -90)]
    it.mirrors = [level, K.both(K.mirrored(1), level)] + sides
    base = at(198, 112)
    it.card("_flame", (176, 8, 226, 118), P(200, 112), glow=1.5, keep=flame, level=0.4)
    bake = it._bake_card

    def upright(i, card):  # the flame burns upwards however the flask was drawn
        it.view = K.View()
        data = bake(i, card)
        it.view = view
        data["c%d_pivot" % i] = it.world(base[None], it.at)[0]
        return data

    it._bake_card = upright
    it.belt(top)


def grudge_ledger(it):
    """A thick book in iron corners, chained and locked, worn flat against the belt."""
    it.look()
    it.scale = 0.001
    it.tile = 384
    w, h, t = 60.0, 84.0, 27.0

    def book():
        c = it.clay((-96, -44, -120), (86, 56, 124), 1.8)
        for side in (-1, 1):
            c.melt(box((0, side * (t - 6), 0), (w, 6, h), None, 3))
        c.melt(box((-3, 0, 0), (w - 9, t - 8, h - 6), None, 2))
        c.melt(box((-w + 4, 0, 0), (9, t, h), None, 8), 2)
        for up in (-h + 14, h - 14):
            c.cut(box((-w - 5, 0, up), (3, t + 4, 3), None, 1), 1)
        for out in (-9, -3, 3, 9):
            c.cut([box((w - 8, out, 0), (3, 0.8, h - 7), None, 0.5), box((0, out, -h + 4), (w - 8, 0.8, 3), None, 0.5)], 0.5)
        return c

    fit_on(it, book(), 1500, 22, -22, -26, 1.0, -4, 2, reach=(14, 14, 10, 0.14, 16, 16, 0.0))
    front = lambda px, py, out=t: unproject(it.view, px, py, 1, out)  # noqa: E731
    flat = lambda pts: [(128 + q[0], 128 - q[2]) for q in (front(*p) for p in pts)]  # noqa: E731
    for drawn in ([(174, 46), (190, 58), (170, 74), (156, 92), (142, 98), (134, 90), (150, 70)],
                  [(132, 96), (134, 110), (102, 118), (78, 134), (58, 160), (38, 158), (44, 140), (66, 118), (98, 98)]):
        it.icon.solid &= ~inside(drawn)  # the drawn chain is not laid on the cover: the modelled one hangs there
    at = (0.0, -t - 1, 52.0)
    it.at = at
    c = book()
    irons = [[(113, 25), (146, 11), (167, 40), (152, 42), (139, 32), (122, 36)],
             [(33, 50), (65, 39), (65, 55), (55, 60), (56, 70), (42, 73)],
             [(31, 81), (62, 65), (78, 72), (76, 81), (43, 100)],
             [(165, 85), (192, 73), (205, 96), (178, 103)],
             [(214, 126), (225, 120), (246, 150), (205, 164), (208, 150), (220, 143)],
             [(78, 162), (119, 146), (129, 151), (128, 161), (91, 176)],
             [(108, 172), (124, 168), (156, 182), (153, 188), (123, 193)]]
    for shape in irons:
        c.melt(plate(flat(shape), t - 5, t + 5, 2.0), 0.5)
        mid = front(*np.mean(shape, axis=0), t + 5)
        c.melt(ball(mid, (5, 4, 5)), 0.5)
    lock = [(128, 108), (161, 97), (176, 117), (174, 131), (150, 142), (130, 130)]
    c.melt(plate(flat(lock), t - 2, t + 14, 3.0), 0.5)
    c.melt(hoop(tuple(front(135, 98, t + 7)), OUT, 10, 4.0), 0.5)
    key = front(155, 116, t + 14)
    c.cut([ball(key, (4.5, 5, 4.5)), box(key + (1, 0, -7), (2.2, 5, 6), None, 1)], 0.5)
    mark = [(133, 192), (155, 188), (157, 220), (162, 234), (153, 229), (146, 237), (139, 220)]
    c.melt(plate([(128 + q[0], 128 - q[2]) for q in (front(*p, t - 8) for p in mark)], t - 11, t - 5, 1.5), 0.5)
    it.part("", c, 1100, at)
    iron = ((44, 152), 4, "ferrymans_chain")
    on_cover = lambda q: (float(np.clip(q[0], 3 - w, w - 3)), float(q[1]), float(q[2]))  # noqa: E731
    for line, side in (([(182, 52), (160, 64), (146, 82), (136, 94)], 1), ([(52, 150), (72, 124), (100, 108), (128, 100)], -1)):
        pts = [on_cover(front(*q, t + 5)) for q in line]
        up = pts[0][2]
        edge = side * (w + (2 if side > 0 else 6))
        links(it, "", [(edge, -6, up), (edge, t, up)] + pts, 27, 17, 3.7, iron, at)
    back = it.clay((-w - 6, -t - 8, -h - 6), (w + 6, -t + 4, h + 6), 1.8)
    back.melt(box((0, -t - 1, 0), (w - 1, 2.5, h - 1), None, 2))
    it.part("", back, 60, at, ((180, 167), 3, "thorn_plate"))
    tab = it.clay((-24, -36, 66), (24, -12, 112), 1.8)
    tab.melt(box((0, -t + 1, 90), (16, 4, 18), None, 3))
    it.part("", tab, 80, at, ((180, 167), 4, "thorn_plate"))

    def fore_edge(p, n):  # the edge the picture does not show: pages as at the foot
        q = np.stack([p[:, 2] * 0.68, p[:, 1], p[:, 0] - w - h], 1)
        m = np.stack([n[:, 2], n[:, 1], -n[:, 0]], 1)
        return q, np.where(((n[:, 0] > 0.7) & (p[:, 0] > w - 16))[:, None], m, 0.0)

    it.mirrors = [K.same, K.mirrored(1), fore_edge, K.mirrored(2)]


def concussion_charge(it):
    """An iron grenade in squares, with its lever and pull ring, strapped to the belt by its head."""
    ring_ = [[(0, 96), (66, 100), (66, 112), (38, 118), (44, 140), (96, 164), (96, 176), (52, 164), (16, 150), (0, 120)],
             [(108, 168), (150, 176), (196, 180), (208, 172), (206, 150), (206, 140), (256, 150), (256, 210), (210, 214),
              (170, 212), (140, 192), (108, 180)]]
    it.look(drop=ring_, plain=True)
    it.scale = 0.0007
    view, own = rolled(11.0, (118, 148))
    at = lambda px, py, out=0.0: np.array(P(*own(px, py), out))  # noqa: E731
    origin = (0.0, -68.0, 82.0)
    it.at = origin
    c = it.clay((-76, -76, -86), (100, 76, 124), 1.5)
    body = [(-78, 22), (-72, 42), (-52, 60), (-24, 69), (0, 69), (26, 62), (46, 48), (56, 36), (62, 28), (84, 27), (88, 19), (104, 18)]
    c.melt(spun((0, 0, -78), (0, 0, 104), [((up + 78) / 182.0, r) for up, r in body]), 1)
    for up, r in ((-52, 61), (-22, 71), (9, 70), (37, 56)):
        c.cut(hoop((0, 0, up), UP, r, 4.6), 1)
    for k in range(9):
        a = math.radians(40 * k + 10)
        x, out = math.sin(a), math.cos(a)
        c.cut(tube([(x * r, out * r, up) for r, up in ((45, -68), (63, -47), (72, -15), (69, 18), (56, 40), (44, 50))], 4.2), 1)
    c.melt(hoop((0, 0, 58), UP, 30, 4.5), 0.5)
    lever = [(139, 29), (188, 42), (201, 62), (197, 77), (212, 134), (209, 152), (194, 212), (180, 215), (190, 150), (195, 135),
             (182, 82), (170, 58), (136, 46)]
    c.melt(plate([own(*q) for q in lever], -9, 9, 3.0), 0.5)
    c.melt(box(at(150, 42), (15, 14, 10), None, 3), 1)
    c.melt(hoop(tuple(at(129, 35)), OUT, 7, 3.8), 0.5)
    c.melt(hoop(tuple(at(188, 82, 20)), OUT, 24, 4.4), 0.5)
    c.melt(tube([tuple(at(160, 52, 6)), tuple(at(174, 59, 20))], 4.5), 0.5)
    it.part("", c, 1850, origin)
    loop = it.clay((-22, -74, 56), (22, -4, 100), 1.8)
    loop.melt(box((0, -46, 80), (13, 28, 9), None, 3))
    loop.melt(box((0, -67, 82), (18, 5, 16), None, 3), 1)
    it.part("", loop, 120, origin, ((180, 167), 4, "thorn_plate"))
    it.view = view
    round_ = lambda q: (q[:, 2] < 60) & (np.abs(q[:, 0]) < 72)  # noqa: E731
    it.mirrors = [K.same, K.mirrored(1)] + [K.where(K.mirrored(0), round_)] + [K.where(K.spun_round((0, 0, 0), UP, d), round_) for d in (40, -40, 80, -80, 120, -120)]


def emergency_flask(it):
    """A dented hip flask, its cap off and hanging by a chain, something violet running from its mouth."""
    it.look()
    it.scale = 0.00066
    view, own = rolled(10.0, (138, 156))
    at = lambda px, py, out=0.0: np.array(P(*own(px, py), out))  # noqa: E731
    origin = tuple(at(132, 60, -31))
    it.at = origin
    body = [(94, 77), (119, 71), (135, 76), (174, 85), (209, 100), (216, 111), (209, 150), (196, 176), (191, 208), (181, 241),
            (156, 245), (119, 232), (73, 216), (59, 203), (66, 175), (76, 148), (79, 120), (86, 94)]
    c = it.clay((-104, -36, -104), (96, 40, 104), 1.6)
    c.melt(pillow([own(*q) for q in body], 27, 0, 24))
    c.chisel(34, 40, (1.0, 3.0), 11, (-104, -36, -104), (96, 40, 60), 0.2)
    for a, b, r in (((153, 98), (157, 80), 20), ((157, 82), (159, 66), 17)):
        c.melt(spun(at(*a), at(*b), [(0, r), (1, r)]), 0.5)
    for px, py in ((155, 80), (156, 73), (158, 65)):
        c.melt(hoop(tuple(at(px, py)), (at(160, 56) - at(152, 100)), 18.5, 3.0), 0.5)
    c.cut(spun(at(157, 74), at(161, 50), [(0, 13), (1, 13)]), 0.5)
    c.melt(box(at(108, 70), (11, 7, 6), None, 2), 0.5)
    c.melt(tube([tuple(at(170, 96, 17)), tuple(at(174, 108, 29)), tuple(at(172, 121, 29))], [8, 4.5, 5]), 2)
    c.melt(ball(at(172, 130, 29), (8.5, 6, 10.5)), 2)
    it.part("", c, 1150, origin)
    cap = it.clay((-108, -36, 40), (-20, 36, 132), 1.3)
    way = np.array((0.78, 0.5, 0.38))
    way /= np.linalg.norm(way)
    mid = at(73, 34)
    cap.melt(spun(mid - way * 17, mid + way * 17, [(0, 22), (0.15, 27), (1, 27)], flats=14), 0.5)
    cap.cut(spun(mid - way * 3, mid + way * 24, [(0, 18), (1, 20)]), 0.5)
    it.part("", cap, 420, origin)
    steel = ((62, 40), 4)
    links(it, "", [tuple(at(*q)) for q in ((60, 50), (48, 72), (46, 94), (56, 107), (70, 106), (82, 92), (92, 76), (105, 69))],
          19, 12, 3.0, steel, origin)
    loop = it.clay((-30, -34, -10), (30, -20, 66), 1.8)
    loop.melt(box(at(132, 100, -28), (16, 5, 30), None, 3))
    it.part("", loop, 70, origin, ((180, 167), 4, "thorn_plate"))
    it.view = view
    it.mirrors = [K.same, K.mirrored(1)]
    it.glow = [([(160, 94), (188, 94), (188, 144), (160, 144)], 0.7, 0.55)]


def three_knives(it):
    """Three daggers fanned point down, held by one leather band."""
    it.look(level=0.75)
    it.scale = 0.00078
    origin = P(128, 74, -13)
    it.at = origin
    c = it.clay((-116, -16, -122), (116, 16, 124), 1.35)
    mirror = lambda pts: [(256 - x, y) for x, y in pts]  # noqa: E731
    guard = [(79, 111), (83, 115), (73, 119), (66, 124), (61, 132), (41, 134), (34, 143), (27, 141), (27, 133), (38, 122), (50, 116), (63, 111)]
    blade = [(48, 127), (64, 125), (73, 140), (89, 175), (102, 209), (109, 244), (94, 229), (79, 204), (64, 173), (51, 145), (52, 137)]
    middle = [(119, 96), (137, 96), (136, 110), (141, 115), (139, 170), (137, 202), (134, 226), (128, 243), (122, 226), (119, 202),
              (117, 170), (115, 115), (120, 110)]
    across = [(92, 93), (101, 87), (128, 82), (155, 87), (164, 93), (158, 101), (150, 96), (138, 96), (128, 101), (118, 96), (106, 96), (98, 101)]
    for shape in (blade, mirror(blade), middle):
        c.melt(pillow(shape, 9, 0, 11, table_soft=0.8), 0.5)
    for shape in (guard, mirror(guard), across):
        c.melt(plate(shape, -8, 8, 3.0), 0.5)
    for a, b, tip in (((55, 118), (31, 73), (26, 62)), ((201, 118), (225, 73), (230, 62)), ((128, 88), (128, 32), (128, 18))):
        foot, neck, end = np.array(P(*a)), np.array(P(*b)), np.array(P(*tip))
        c.melt(spun(foot, neck, [(0, 9), (0.5, 10), (1, 8.5)]), 0.5)
        way = (neck - foot) / np.linalg.norm(neck - foot)
        for f in (0.22, 0.45, 0.68, 0.9):
            c.melt(hoop(tuple(foot + (neck - foot) * f), way, 9, 2.0), 0.5)
        c.melt(spun(end - way * 15, end + way * 13, [(0, 7), (0.5, 15), (1, 1.5)], flats=4), 0.5)
    it.part("", c, 1850, origin)
    band_ = it.clay((-92, -18, -52), (92, 18, -8), 1.6)
    band_.melt(plate([(52, 144), (204, 144), (198, 162), (58, 162)], -12, 12, 4.0))
    band_.cut(plate([(50, 151.5), (206, 151.5), (206, 154.5), (50, 154.5)], 9, 20, 0.5), 0.5)
    for x in (68, 188):
        band_.melt(ball(P(x, 153, 12), (6, 4, 6)), 0.5)
    it.part("", band_, 180, origin, ((180, 167), 4, "thorn_plate"))
    it.mirrors = [K.same, K.mirrored(1)]


ITEMS = {"funeral_bell": funeral_bell, "soul_jar": soul_jar, "mad_censer": mad_censer, "ferrymans_chain": ferrymans_chain,
         "ash_pouch": ash_pouch, "rusted_key": rusted_key, "crooked_die": crooked_die,
         "last_stand": last_stand, "sand_clock": sand_clock, "reprieve": reprieve, "venom_gland": venom_gland,
         "tear_vial": tear_vial,
         "oil_flask": oil_flask, "grudge_ledger": grudge_ledger, "concussion_charge": concussion_charge,
         "emergency_flask": emergency_flask, "three_knives": three_knives}
