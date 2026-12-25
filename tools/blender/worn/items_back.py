"""What is carried on the back."""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Matrix

import paint as K
import stone
from clay import P, band, inside, ball, box, frame, gauss, hoop, pillow, plate, posed, spike, spun, tube


class Upright:
    """A thing drawn at a slant, modelled standing straight: `roll` degrees from the upright to the right, the model `k` of the
    picture's size (a long thing on the diagonal does not fit the block otherwise)."""

    def __init__(self, it, roll, k=0.9):
        self.k = k
        self.c, self.s = math.cos(math.radians(roll)), math.sin(math.radians(roll))
        it.view = K.View(0, 0, roll, 1.0 / k)

    def __call__(self, px, py, out=0.0):
        x, up = px - 128.0, 128.0 - py
        return (self.k * (self.c * x - self.s * up), out, self.k * (self.s * x + self.c * up))

    def outline(self, points):
        """A polygon of picture points as a polygon of the upright model."""
        return [(128.0 + x, 128.0 - up) for x, _, up in (self(*p) for p in points)]

FIELD = [(128, 32), (165, 50), (199, 60), (198, 110), (184, 160), (160, 196), (128, 224), (96, 196), (72, 160), (58, 110), (57, 60), (91, 50)]
CREST = [(128, 70), (166, 84), (164, 125), (150, 153), (128, 172), (106, 153), (92, 125), (90, 84)]


def proud_shield(it):
    icon = it.look()
    it.scale = 0.00205
    dome = lambda x, up: 26.0 - 20.0 * (x / 86.0) ** 2 - 8.0 * (up / 118.0) ** 2  # noqa: E731
    c = it.clay((-90, -20, -122), (90, 44, 122), 1.6)
    c.melt(plate(icon.mask(), -5, 5, 2.0, dome))
    c.cut(plate(FIELD, 1, 14, 1.0, dome), 1)
    c.melt(pillow(FIELD, 9, -2, 60, 1.0, 0.0, dome), 1)
    c.melt(plate(CREST, 0, 10, 2.0, dome), 1)
    c.cut(plate([(128 + (x - 128) * 0.78, 118 + (y - 118) * 0.8) for x, y in CREST], 7, 18, 1.0, dome), 1)
    c.melt(pillow([(128 + (x - 128) * 0.76, 118 + (y - 118) * 0.78) for x, y in CREST], 7, 5, 26, 1.0, 0.0, dome), 1)
    for px, py in ((128, 24), (128, 234), (50, 54), (206, 54), (88, 41), (168, 41), (52, 117), (204, 117), (69, 178), (187, 178)):
        x, _, up = P(px, py)
        c.melt(ball((x, dome(x, up) + 4.5, up), (4.5, 3.5, 4.5)), 0.5)
    it.part("", c, 1500, None)


def _bold_crest(icon):
    """The shield on the cloth is gold on gold: given a dark border and a pale field, so that it reads from across the arena."""
    outer = np.array([(128, 71), (139, 77), (153, 80), (151, 104), (141, 124), (128, 138), (115, 124), (105, 104), (103, 80), (117, 77)])
    inner = np.array([(128, 80), (136, 83), (145, 86), (144, 104), (137, 119), (128, 129), (119, 119), (112, 104), (111, 86), (120, 83)])
    middle = np.array((128.0, 103.0))
    colour = icon.rgba[..., :3]
    for poly, paint in ((middle + (outer - middle) * 1.2, (0.27, 0.14, 0.05)), (outer, (0.87, 0.73, 0.41)), (inner, (0.4, 0.22, 0.08)),
                        (middle + (inner - middle) * 0.72, (0.9, 0.78, 0.48))):
        soft = gauss(inside([tuple(q) for q in poly]).astype(float), 0.6)[..., None]
        colour[:] = colour * (1 - soft) + np.array(paint) * soft


def oath_banner(it):
    icon = it.look(drop=[[(60, 180), (200, 180), (200, 256), (60, 256)]])
    it.scale = 0.00315
    it.at = P(128, 45 + 545 / 3.15, 0)  # the cross bar stands 545 mm above where it sits on the back
    _bold_crest(icon)
    c = it.clay((-66, -14, -136), (66, 14, 122), 1.6)
    c.melt(tube([P(80, 46), P(176, 46)], 5))
    c.melt(box(P(128, 46), (8, 9, 9), None, 2), 1)
    it.part("", c, 340)
    # The pole takes plain wood: painted by where it is, it would carry the shield on its sides.
    pole = it.clay((-9, -9, -136), (9, 9, 96), 1.4)
    pole.melt(tube([P(128, 40), P(128, 255)], 4.6))
    it.part("", pole, 260, None, ((128, 187), 3))
    # The spear heads are a mesh of their own: thinned together with the long pole they lost their points.
    f = it.clay((-66, -14, 30), (66, 14, 132), 1.1)
    f.melt(spun(P(128, 40), P(128, 27), [(0, 3.5), (0.3, 6), (0.55, 3.5), (1, 3.5)], 0.7, (0, 1, 0)))
    f.melt(spun(P(128, 31), P(128, 5), [(0, 3), (0.2, 9), (1, 0.6)], 0.7, (0, 1, 0), 4))
    for s in (-1, 1):
        f.melt(spun(P(128 + s * 44, 46), P(128 + s * 62, 46), [(0, 4), (0.15, 9), (1, 0.6)], 0.7, (0, 1, 0), 4))
    it.part("", f, 320)
    hang = [(88, 40), (102, 40), (104, 50), (152, 50), (154, 40), (170, 40), (170, 178), (88, 178)]
    fold = lambda x, up: 9.0 + 2.5 * __import__("numpy").cos(x / 7.0)  # noqa: E731
    it.cloth("_flap", (86, 40, 172, 178), P(128, 45, 9), 0.0, fold, hang)


def unproject(view, px, py, axis, value):
    """The point of the model on the plane p[axis] = value that the view (no perspective) shows at this picture point."""
    yaw, pitch, roll, zoom, dx, dy = view.v[:6]
    t = K.turn(yaw, pitch, roll)[[0, 2]]
    q = np.array(((px - 128.0 - dx) / zoom, -(py - 128.0 - dy) / zoom))
    others = [i for i in range(3) if i != axis]
    p = np.zeros(3)
    p[others] = np.linalg.solve(t[:, others], q - t[:, axis] * value)
    p[axis] = value
    return p


def through(clay):
    """For a thing seen from the front: what the picture does not show behind takes what is in front of the same spot."""
    solid = clay.d < 0.3
    deepest = solid.shape[1] - 1 - np.argmax(solid[:, ::-1, :], axis=1)
    front = np.where(solid.any(axis=1), clay.low[1] + deepest * clay.step, 0.0)

    def go(p, n):
        i = np.clip(np.rint((p[:, 0] - clay.low[0]) / clay.step).astype(int), 0, front.shape[0] - 1)
        k = np.clip(np.rint((p[:, 2] - clay.low[2]) / clay.step).astype(int), 0, front.shape[1] - 1)
        q, m = p.copy(), n.copy()
        q[:, 1] = front[i, k]
        m[:, 1] = np.abs(m[:, 1])
        return q, np.where((n[:, 1] < 0)[:, None], m, 0.0)
    return go


def own_card(it, suffix, pivot, sheets, image, glow):
    """A card with its own picture, standing anywhere: build.py's card() cuts only along the icon's square. sheets: corners in
    model pixels, top left, top right, bottom right, bottom left of the image."""
    if not any("own" in c for c in it.cards):
        usual = it._bake_card
        it._bake_card = lambda i, c: c["own"](i) if "own" in c else usual(i, c)

    def bake(i):
        pos, uv = [], []
        for tl, tr, br, bl in sheets:
            for point, at in ((tl, (0, 0)), (bl, (0, 1)), (br, (1, 1)), (tl, (0, 0)), (br, (1, 1)), (tr, (1, 0))):
                pos.append(point)
                uv.append(at)
        pos = np.array(pos, float).reshape(-1, 3, 3)
        n = np.cross(pos[:, 2] - pos[:, 0], pos[:, 1] - pos[:, 0])
        n /= np.maximum(np.linalg.norm(n, axis=1), 1e-9)[:, None]
        k = "c%d_" % i
        return {k + "pos": it.world(pos.reshape(-1, 3), pivot).reshape(-1, 3, 3), k + "nor": np.repeat(n[:, None] @ it.pose.T, 3, 1),
                k + "uv": np.array(uv, float).reshape(-1, 3, 2), k + "image": image.astype(np.float32), k + "suffix": suffix,
                k + "pivot": it.world(np.array(pivot, float)[None], it.at)[0], k + "glow": glow, k + "cloth": False}
    it.cards.append({"suffix": suffix, "own": bake})


def bolt(wide, high, strokes):
    """A picture of lightning, high x wide: strokes of ([(x, y)] in its pixels, half width of the white core)."""
    y, x = np.mgrid[0:high, 0:wide] + 0.5
    core, halo = np.zeros((high, wide)), np.zeros((high, wide))
    for points, half in strokes:
        far = np.full((high, wide), 1e9)
        for (ax, ay), (bx, by) in zip(points, points[1:]):
            t = np.clip(((x - ax) * (bx - ax) + (y - ay) * (by - ay)) / max((bx - ax) ** 2 + (by - ay) ** 2, 1e-6), 0, 1)
            far = np.minimum(far, np.hypot(x - ax - (bx - ax) * t, y - ay - (by - ay) * t))
        core = np.maximum(core, np.clip((half - far) / 1.0 + 0.5, 0, 1))
        halo = np.maximum(halo, np.exp(-((far / (half * 2.6)) ** 2)))
    colour = np.array((0.62, 0.45, 1.0)) * (1 - core[..., None]) + np.array((0.96, 0.92, 1.0)) * core[..., None]
    img = np.concatenate([colour, np.clip(core + 0.55 * halo, 0, 1)[..., None]], -1)
    img[[0, -1], :, 3] = 0
    img[:, [0, -1], 3] = 0
    return img


def playing_card(wide, high):
    """An ivory card with a red heart, a thin red frame and worn corners."""
    y, x = np.mgrid[0:high, 0:wide] + 0.5
    u, v = (x - wide / 2) / (wide / 2), (y - high / 2) / (high / 2)
    colour = np.ones((high, wide, 3)) * (0.90, 0.85, 0.74)
    colour *= (1.0 - 0.12 * np.clip(u * v + 0.3 * v, 0, 1))[..., None]
    edge = np.maximum(np.abs(x - wide / 2) - (wide / 2 - 11), 0) ** 2 + np.maximum(np.abs(y - high / 2) - (high / 2 - 11), 0) ** 2
    red = np.array((0.62, 0.13, 0.13))
    frame = (np.abs(np.maximum(np.abs(x - wide / 2) - (wide / 2 - 8), np.abs(y - high / 2) - (high / 2 - 8))) < 1.0)
    colour[frame] = red * 0.5 + colour[frame] * 0.5

    def heart(cx, cy, size):
        a, b = (x - cx) / size, -(y - cy) / size
        return (a * a + b * b - 1.0) ** 3 - a * a * b ** 3 < 0
    for cx, cy, size in ((wide / 2, high * 0.42, 13), (13, 16, 5.5), (wide - 13, high - 16, 5.5)):
        colour[heart(cx, cy, size)] = red
    dark = np.sqrt(edge) > 8.6
    colour[dark] *= 0.45
    return np.concatenate([colour, np.where(np.sqrt(edge) > 10.5, 0.0, 1.0)[..., None]], -1)


def gravediggers_spade(it):
    """Slung on the back, the handle up: the picture leans to the right."""
    it.look(drop=[[(126, 222), (170, 222), (170, 256), (100, 256), (100, 236), (126, 230)]])
    T = Upright(it, 32.0)
    it.scale = 0.0032
    it.at = (0, 0, -16)
    o = 9.0
    blade = T.outline([(112, 128), (97, 153), (91, 152), (71, 141), (49, 174), (49, 182), (41, 188), (39, 200), (38, 214), (50, 243),
                       (69, 243), (90, 243), (112, 234), (114, 224), (128, 202), (124, 196), (132, 195), (145, 177), (124, 170),
                       (120, 163), (122, 156), (133, 139)])
    b = it.clay((-60, -4, -128), (60, 24, 30), 1.15)
    b.melt(plate(blade, o - 3.0, o + 3.0, 1.0))
    for side in (-1, 1):  # the spine of the blade, on both faces
        b.melt(tube([T(115, 142, o + side * 2), T(100, 166, o + side * 3), T(85, 196, o + side * 2)], [6.5, 4.5, 1.2]), 3)
    b.melt(spun(T(125, 129, o), T(103, 163, o), [(0, 10.5), (0.15, 9.5), (1, 6.5)], 0.8), 2)
    b.melt(ball(T(118, 136, o + 9.0), (3.5, 2.5, 3.5)), 0.5)
    b.melt([ball(T(px, py, o + 1), (r * 0.9, 4.0, r * 0.7)) for px, py, r in ((100, 231, 13), (86, 235, 12), (74, 238, 9), (105, 208, 6),
                                                                       (50, 205, 8), (56, 220, 8))], 1.5)
    it.part("", b, 1000)
    h = it.clay((-46, -4, -30), (46, 24, 128), 1.1)
    h.melt(tube([T(119, 139, o), T(152, 84, o)], 7.2))
    low, high = np.array(T(147, 93, o)), np.array(T(167, 60, o))
    h.melt(spun(low, high, [(0, 8.8), (0.06, 9.8), (0.92, 9.8), (1, 8.0)]), 0.5)
    for t in (0.24, 0.5, 0.76):  # the turns of the wrap
        h.melt(spun(low + (high - low) * t, low + (high - low) * (t + 0.09), [(0, 10.8), (1, 10.8)]), 0.4)
    h.melt(tube([T(163, 62, o), T(158, 49, o), T(159, 29, o), T(169, 11, o)], [6.0, 4.8, 4.4, 5.2]), 1.5)
    h.melt(tube([T(165, 63, o), T(176, 59, o), T(195, 48, o), T(209, 27, o)], [6.0, 4.8, 4.4, 5.2]), 1.5)
    h.melt(spun(T(159, 14.5, o), T(216, 38, o), [(0, 7.0), (0.04, 9.0), (0.15, 8.2), (0.85, 8.2), (0.96, 9.0), (1, 7.0)]), 0.5)
    it.part("", h, 900)
    it.mirrors = [K.same, K.mirrored(1, o), K.mirrored(1, o - 3), K.mirrored(1, o + 3)]


def moon_sickle(it):
    """A bone for a handle and a pale blade with its own light; the picture leans to the right."""
    it.look(level=0.75)
    T = Upright(it, 45.0)
    it.scale = 0.0029
    it.at = (-12, 0, -22)
    o = 9.0
    edge = [(101, 27), (112, 20), (126, 15), (146, 13), (170, 16), (191, 25), (213, 45), (222, 68), (228, 102), (218, 122), (203, 151),
            (180, 165), (150, 175), (138, 166), (124, 161), (112, 165), (102, 168), (92, 158), (96, 145), (110, 128), (122, 137),
            (136, 141), (150, 139), (166, 131), (178, 119), (188, 103), (193, 87), (191, 69), (184, 52), (170, 38), (152, 28), (132, 23),
            (116, 23)]
    blade = T.outline(edge)
    b = it.clay((-90, -4, -40), (70, 22, 128), 1.1)
    b.melt(plate(blade, o - 1.6, o + 1.6, 0.8))
    b.melt(pillow(blade, 7.0, o, 17.0, 1.0, 1.0, None, 0.8), 0.6)
    b.melt(tube([T(*p, o + 3) for p in ((104, 144), (140, 149), (170, 135), (193, 110), (204, 82), (198, 50), (176, 30), (140, 18))],
                [4.0, 4.5, 4.8, 4.8, 4.4, 3.6, 2.4, 0.8], 4), 2)
    b.melt(tube([T(*p, o - 3) for p in ((104, 144), (140, 149), (170, 135), (193, 110), (204, 82), (198, 50), (176, 30), (140, 18))],
                [4.0, 4.5, 4.8, 4.8, 4.4, 3.6, 2.4, 0.8], 4), 2)
    it.part("", b, 1000)
    h = it.clay((-40, -10, -128), (40, 30, 0), 1.2)
    h.melt(tube([T(44, 216, o), T(62, 198, o), T(82, 180, o), T(98, 164, o)], [13.0, 10.0, 10.5, 12.0]))
    h.melt([ball(T(29, 217, o), 12.5), ball(T(51, 233, o), 12.0), ball(T(93, 156, o), 11.0), ball(T(108, 170, o), 10.0)], 6)
    a, c = np.array(T(48, 213, o)), np.array(T(72, 189, o))
    h.melt(spun(a, c, [(0, 12.0), (0.12, 14.0), (0.88, 13.0), (1, 11.0)]), 0.6)
    for t in (0.22, 0.5, 0.78):
        h.cut(hoop(a + (c - a) * t, c - a, 14.6, 1.2), 0.6)
    it.part("", h, 700)
    it.mirrors = [K.same, K.mirrored(1, o), K.mirrored(1, o - 3), K.mirrored(1, o + 3)]
    it.glow = [(edge, 0.35, 0.45)]


def arc_coil(it):
    """Two forked terminals, the copper coil between them, built square; its lightning jumps from fork to fork."""
    it.look(drop=[[(84, 20), (170, 20), (170, 92), (84, 92)]])
    k = 0.9
    it.scale = 0.00092
    it.at = (0, -52, 0)
    it.view = K.View(40.0, 17.3, 1.1, 1.0 / k, -2.7, 32.4)
    far = 99.0 * k
    posts = it.clay((-135 * k, -46 * k, -62 * k), (135 * k, 46 * k, 134 * k), 1.35)
    fork = [(-21, -59), (21, -59), (21, 38), (40, 66), (40, 100), (36, 130), (20, 130), (19, 78), (9, 66), (-9, 66), (-19, 78), (-20, 130),
            (-36, 130), (-40, 100), (-40, 66), (-21, 38)]
    fork = [(128 + o * k, 128 - u * k) for o, u in fork]
    for s in (-1, 1):
        turn = math.radians(90 - s * 50)  # turned toward `out`, so that the fork reads from behind the hero
        face = Matrix.Translation((s * far, 0, 0)) @ Matrix.Rotation(turn, 4, "Z")
        posts.melt(posed(plate(fork, -10 * k, 10 * k, 2.0), face))
        posts.melt(spun((s * (far + 6 * k), 0, 0), (s * (far + 24 * k), 0, 0), [(0, 25 * k), (0.8, 24 * k), (1, 21 * k)], 1.0, (0, 0, 1), 6), 0.5)
        posts.melt(spun((s * (far + 22 * k), 0, 0), (s * (far + 32 * k), 0, 0), [(0, 11 * k), (0.8, 10 * k), (1, 8 * k)]), 0.5)
    posts.melt(spun((-far, 0, 0), (far, 0, 0), [(0, 20 * k), (1, 20 * k)]), 0.5)
    it.part("", posts, 1100)
    coil = it.clay((-86 * k, -56 * k, -56 * k), (86 * k, 56 * k, 56 * k), 1.3)
    ts = np.linspace(0, 1, 130)
    turns = 10
    profile = [(float(t), float((41 + 9 * abs(math.sin(math.pi * turns * t)) ** 0.6) * k)) for t in ts]
    coil.melt(spun((-75 * k, 0, 0), (75 * k, 0, 0), profile))
    it.part("", coil, 1100)
    it.mirrors = [K.same, K.mirrored(0), K.mirrored(1), K.both(K.mirrored(0), K.mirrored(1))]
    it.glow = [([(32, 94), (46, 94), (58, 110), (46, 113)], 0.8, 0.45), ([(182, 62), (192, 60), (204, 72), (196, 76)], 0.8, 0.45)]
    line = [(48, 86), (60, 79), (82, 75), (95, 71), (102, 57), (114, 74), (120, 58), (133, 31), (145, 51), (164, 56), (181, 44), (203, 50)]
    wide, high = 190, 84
    off = lambda x, y: y - (86 + (50 - 86) * (x - 48) / 155.0)  # noqa: E731 - how far from the straight line between the forks
    at = lambda x, y: ((x - 48) / 155.0 * (wide - 16) + 8, high * 0.62 + off(x, y) * 1.05)  # noqa: E731
    image = bolt(wide, high, [([at(*q) for q in line], 2.6), ([at(125, 57), at(135, 54), at(143, 61)], 1.0),
                              ([at(164, 57), at(158, 70), at(150, 69), at(141, 80)], 1.1)])
    # From fork to fork, the baseline at 96 px above the axis.
    base, half = 96.0 * k, far + 4 * k
    top, low = base + high * 0.62 * 2 * half / wide, base - high * 0.38 * 2 * half / wide
    sheets = [((-half, 0, top), (half, 0, top), (half, 0, low), (-half, 0, low)),
              ((-half, -(top - base), base), (half, -(top - base), base), (half, base - low, base), (-half, base - low, base))]
    own_card(it, "_flame", (0, 0, base), sheets, image, 2.0)


def safe_shell(it):
    """A snail shell: the spiral faces out, its small whorls stand proud, the light of the opening at the bottom right."""
    it.look()
    it.scale = 0.0014
    it.at = (-6, -34, 12)
    # The middle of the tube, from the opening inward: picture point, depth, radius.
    way = [(188, 182, 2, 39), (196, 148, 0, 41), (186, 108, -2, 36), (155, 78, -3, 37), (110, 63, -3, 33), (66, 76, -2, 30), (38, 114, 0, 27),
           (38, 158, 4, 27), (68, 188, 8, 28), (112, 180, 14, 27), (130, 142, 20, 24), (116, 108, 25, 22), (84, 98, 28, 20), (55, 112, 30, 17),
           (48, 142, 33, 15), (62, 163, 35, 13), (88, 157, 37, 11), (94, 134, 39, 10), (80, 117, 41, 9), (62, 119, 42, 8), (54, 134, 43, 7),
           (61, 146, 44, 6), (74, 142, 45, 5), (73, 131, 46, 4), (66, 133, 47, 3)]
    points = [P(x, y, o) for x, y, o, _ in way]
    radii = [r * 0.93 for *_, r in way]
    c = it.clay((-128, -44, -104), (128, 66, 104), 1.5)
    c.melt(tube(points, radii, 4), 1.0)
    # Ribs round the tube, and a knob where each meets the outline.
    full = stone.curve([(*p, r) for p, r in zip(points, radii)], 8)
    walked = 0.0
    for a, b in zip(full, full[1:]):
        step = float(np.linalg.norm(b[:3] - a[:3]))
        walked += step
        if walked < max(b[3] * 1.25, 9.0):
            continue
        walked = 0.0
        ahead = (b[:3] - a[:3]) / step
        c.melt(hoop(b[:3], ahead, b[3] * 0.96, max(b[3] * 0.11, 1.0), 1.0, (0, 1, 0), 1.0), 1.2)
    for (px, py), (qx, qy), r in (((36, 92), (24, 82), 9), ((62, 58), (58, 46), 9), ((110, 45), (110, 33), 10), ((162, 52), (164, 40), 10),
                                  ((196, 84), (208, 72), 10), ((216, 122), (232, 115), 10), ((28, 128), (15, 126), 8), ((34, 166), (21, 173), 8),
                                  ((56, 196), (47, 205), 8), ((90, 205), (89, 216), 8), ((232, 178), (244, 176), 9)):
        c.melt(spike(P(px, py, 0), P(qx, qy, 0), r, 2.0), 2)
    # The lip and the opening.
    c.melt(plate([(128, 196), (158, 205), (196, 205), (232, 172), (244, 176), (232, 204), (204, 222), (160, 222), (138, 210)], 2, 22, 3.0), 3)
    c.cut(box(P(170, 180, 40), (11, 26, 22), (0, 24, 0), 8), 3)
    it.part("", c, 1900)
    it.mirrors = [K.same, through(c)]
    d = it.clay((-20, -30, -100), (90, 50, -10), 1.3)
    d.melt(spun(P(162, 196, 16), P(176, 162, 16), [(0, 4), (0.35, 11), (0.7, 7), (1, 2)], 0.7))
    it.part("", d, 150)
    it.glow = [([(150, 155), (182, 152), (180, 200), (150, 202)], 1.0, 0.62)]
    it.smooth = 45


def lost_parcel(it):
    """A box tied with rope, a seal on top, cards in a tear of its side. On the back the sealed face looks out and the side
    with the cards is up."""
    it.look()
    it.scale = 0.0013
    it.view = K.View(-38.0, 34.0, -1.0, 1.0, 0.8, -3.0)
    it.pose = np.array(((0.0, 1, 0), (0, 0, 1), (1, 0, 0)))
    it.at = (0, 0, -52)
    c = it.clay((-90, -106, -62), (90, 106, 62), 1.5)
    c.melt(box((0, 0, 0), (73, 91, 49), None, 7))
    c.rough(34, 1.6, 3)
    for a, b in (((-20, 92, 35), (35, 94, -40)), ((40, 93, 40), (76, 40, -10)), ((76, -20, 30), (74, -80, -35)), ((-30, -30, 51), (-60, -85, 49))):
        c.cut(tube([a, b], 1.6, 1), 1)  # creases of the paper
    it.part("", c, 800)
    r = it.clay((-90, -106, -62), (90, 106, 66), 1.25)
    r.melt(tube([(-3, -5, 52), (70, -5, 52), (77, -5, 46), (77, -5, -46), (70, -5, -52), (-70, -5, -52), (-77, -5, -46), (-77, -5, 46),
                 (-70, -5, 52), (-3, -5, 52)], 4.6, 1))
    r.melt(tube([(-3, -5, 52), (-3, 87, 52), (-3, 95, 46), (-3, 95, -46), (-3, 87, -52), (-3, -87, -52), (-3, -95, -46), (-3, -95, 46),
                 (-3, -87, 52), (-3, -5, 52)], 4.6, 1))
    for end in ((63, 87), (117, 126)):  # the loose ends by the seal
        tip = unproject(it.view, *end, 2, 53)
        mid = (tip + np.array((-3, -5, 54))) / 2 + np.array((0, 0, 2.0))
        r.melt(tube([(-3, -5, 55), tuple(mid), tuple(tip)], [4.4, 4.0, 3.4], 4))
    it.part("", r, 700)
    seal = it.clay((-45, -46, 40), (40, 36, 70), 1.0)
    mid = np.array((-4.0, -6.0, 0))
    seal.melt(spun(mid + (0, 0, 49), mid + (0, 0, 61), [(0, 30), (0.6, 29), (1, 25)]))
    seal.melt([ball(mid + (27 * math.cos(a), 27 * math.sin(a), 54), (9.5, 9.5, 5.5)) for a in np.linspace(0, 2 * math.pi, 8, False)], 3)
    seal.cut(spun(mid + (0, 0, 58), mid + (0, 0, 70), [(0, 21), (1, 23)]), 1)
    seal.melt(spun(mid + (0, 0, 55), mid + (0, 0, 61), [(0, 17), (1, 15)]), 1)
    it.part("", seal, 400)
    face = playing_card(64, 92)
    for out, lean, up in ((-24, -13.0, 0.0), (12, 9.0, 9.0)):  # two, fanned, out of the tear in the upper side
        c, n = math.cos(math.radians(lean)), math.sin(math.radians(lean))
        # Item: x is the model's out, up is the model's x, toward the eye is the model's up.
        foot = np.array((66.0, out, 26.0 + up * 0.6))
        right, along = np.array((-n, c, 0.0)), np.array((c, n, 0.0))
        tl, tr = foot + along * 52 - right * 17, foot + along * 52 + right * 17
        br, bl = foot + right * 17, foot - right * 17
        back = np.array((0, 0, -1.5))
        own_card(it, "", tuple(it.at), [(tl, tr, br, bl), (tr + back, tl + back, bl + back, br + back)], face, 0.65)  # the card shader is unlit
    it.mirrors = [K.same, K.mirrored(0), K.mirrored(1), K.both(K.mirrored(0), K.mirrored(1)), K.mirrored(2)]


def doomsday_clock(it):
    """An alarm clock, its dial facing out, the sticks of dynamite straight across behind it."""
    it.look()
    it.scale = 0.001
    it.view = K.View(36.0, 19.0, 1.5, 1.0, 23.0, 1.0)
    it.at = (0, -60, 0)
    dial = lambda px, py, out=25: unproject(it.view, px, py, 1, out)  # noqa: E731
    c = it.clay((-96, -26, -100), (96, 40, 124), 1.4)
    c.melt(spun((0, -20, 0), (0, 32, 0), [(0, 46), (0.12, 62), (0.3, 68), (0.9, 69), (1, 66)]))
    c.cut(spun((0, 24, 0), (0, 44, 0), [(0, 56), (1, 59)]), 1)
    c.melt(ball((0, 25, 0), (6, 4, 6)), 0.5)
    hub = dial(168, 138, 27)
    for end, r in (((137, 103), 2.4), ((160, 104), 3.0)):
        c.melt(tube([tuple(hub), tuple(dial(*end, 27))], [r, 1.4], 1))
    for px, py, sx in ((101, 84, -1), (178, 63, 1)):
        middle = unproject(it.view, px, py, 1, 4)
        way = np.array((sx * 0.52, 0.0, 0.85))
        c.melt(spun(middle - way * 9, middle + way * 17, [(0, 27), (0.2, 26), (0.55, 21), (0.82, 12), (1, 3)]))
        c.melt(tube([tuple(middle - way * 8), (sx * 30, 2, 50)], 5.0, 1))
        c.melt(ball(middle + way * 17, 4.5), 0.5)
    c.melt(tube([tuple(unproject(it.view, *q, 1, 4)) for q in ((88, 68), (99, 43), (114, 31), (137, 26), (158, 30), (170, 44), (182, 43))], 4.0, 4))
    top, foot = unproject(it.view, 138, 61, 1, 4), np.array((0, 4, 66.0))
    c.melt(tube([tuple(foot), tuple(top)], 4.0, 1))
    c.melt(spun(top - (11, 0, 0), top + (11, 0, 0), [(0, 6), (0.1, 7), (0.9, 7), (1, 6)]), 0.5)
    for sx in (-1, 1):
        c.melt(tube([(sx * 40, 6, -54), (sx * 49, 8, -84)], [7.0, 4.5], 1), 1)
    it.part("", c, 940)
    # The rim takes plain green: painted by where it is, it picked up the ink lines round the dial.
    rim = it.clay((-72, 22, -72), (72, 40, 72), 1.2)
    rim.melt(hoop((0, 31, 0), (0, 1, 0), 63, 6.0, 1.0, (1, 0, 0)))
    it.part("", rim, 220, None, ((160, 195), 1))
    edge = it.clay((-62, 20, -62), (62, 32, 62), 1.1)
    edge.melt(hoop((0, 26, 0), (0, 1, 0), 55, 2.6, 1.0, (1, 0, 0)))
    it.part("", edge, 130, None, ((160, 82), 1))
    d = it.clay((-130, -64, -72), (130, 14, 14), 1.35)
    axis = np.array((0.0, -25.0, -31.0))
    offsets = [(0, 0), (0, 23), (0, -23), (20, 11.5), (20, -11.5), (-20, 11.5), (-20, -11.5)]
    for out, up in offsets:
        a = axis + (-118, out, up)
        b = axis + (118, out, up)
        d.melt(spun(a, b, [(0, 10.5), (0.012, 11.8), (0.988, 11.8), (1, 10.5)]))
        for end, s in ((a, -1), (b, 1)):
            d.cut(spun(end - (s * 4, 0, 0), end + (s * 8, 0, 0), [(0, 7.0), (1, 7.0)]), 0.5)
            d.melt(spun(end - (s * 8, 0, 0), end - (s * 2.5, 0, 0), [(0, 4.0), (1, 4.0)]))
    for x in (-72, 72):
        d.melt(band(axis + (x, 0, 0), (1, 0, 0), 34.0, 16.0, 5.0, 1.0, (0, 1, 0), 1.0))
    for pts in (((0, 23), (2, 0), (20, -11.5)), ((20, 11.5), (10, -12), (0, -23))):
        d.melt(tube([tuple(axis + (-120 - (8 if i == 1 else 0), o, u)) for i, (o, u) in enumerate(pts)], 2.4, 6))
    it.part("", d, 900)
    it.mirrors = [K.same, K.mirrored(0), K.mirrored(1, 5), K.both(K.mirrored(0), K.mirrored(1, 5))]
    it.glow = [(_circle((189, 140), 6), 1.2, 0.3)]


def mourners_lyre(it):
    """Seen square from the front: two arms curled at the top, the foot, the strings with their own light, some of them torn."""
    icon = it.look(level=0.85)
    it.scale = 0.00135
    it.at = (0, -22, 0)
    hollow = [(83, 0), (168, 0), (170, 44), (173, 60), (180, 84), (188, 108), (191, 130), (187, 150), (176, 167), (160, 180), (141, 187),
              (128, 188), (115, 186), (95, 179), (79, 163), (70, 146), (66, 128), (68, 106), (75, 84), (81, 62), (82, 42)]
    frame_mask = icon.mask([(0, 0), (256, 0), (256, 216), (0, 216)], [hollow])
    c = it.clay((-96, -22, -122), (96, 22, 120), 1.25)
    c.melt(plate(frame_mask, -6.0, 6.0, 3.0))
    arm = [(58, 27), (50, 34), (44, 24), (52, 16), (66, 17), (75, 30), (76, 52), (68, 82), (55, 112), (49, 140), (53, 165), (68, 188),
           (92, 204), (128, 210)]
    wide = [2.0, 3.0, 4.0, 5.5, 6.5, 7.0, 7.0, 7.5, 9.0, 10.0, 10.5, 10.5, 10.0, 10.0]
    for side in (1, -1):
        points = [(x if side > 0 else 256 - x, y) for x, y in arm]
        c.melt(tube([P(x, y, 1.5) for x, y in points], wide, 4), 2)
        for swirl in ([(52, 155), (47, 152), (49, 146), (56, 148), (58, 158), (58, 170), (64, 180), (76, 185), (83, 190), (83, 197), (76, 197)],
                      [(66, 169), (61, 170), (60, 165), (65, 164)]):
            c.melt(tube([P(x if side > 0 else 256 - x, y, 9) for x, y in swirl], 2.3, 3), 0.8)
    for x in (59, 197):
        c.melt(spun(P(x - 6, 52), P(x + 6, 52), [(0, 3.6), (1, 3.6)]))
    foot = [(0, 25), (0.25, 27), (0.3, 36), (0.55, 49), (0.95, 49), (1, 45)]
    c.melt(spun(P(128, 212), P(128, 246), foot, 0.4, (0, 1, 0), 8), 1.5)
    c.melt(tube([P(80, 51), P(176, 51)], 3.8), 0.5)
    pegs = [(97, 38, 199), (109, 37, 202), (121, 37, 204), (134, 38, 204), (146, 35, 202), (159, 38, 199)]
    for x, top, low in pegs:
        c.melt(ball(P(x, top, 1), 4.2), 0.5)
        c.melt(tube([P(x, top, 1), P(x, 52, 2)], 2.0), 0.5)
        c.melt(ball(P(x, low, 9), (4.8, 4.0, 4.8)), 0.5)
    it.part("", c, 1500)
    d = it.clay((-44, -2, -84), (58, 16, 84), 1.0)
    strings = [[(97, 50), (97, 198)], [(109, 50), (109, 201)], [(121, 50), (121, 203)], [(134, 50), (134, 68)],
               [(133, 132), (138, 139), (138, 146), (134, 155), (134, 170), (134, 203)],
               [(146, 50), (146, 74), (143, 83), (139, 92), (140, 97), (144, 100), (143, 105)],
               [(153, 125), (148, 133), (146, 145), (146, 170), (146, 201)],
               [(159, 50), (159, 76), (158, 90), (163, 105), (169, 118), (169, 128), (164, 139), (159, 150), (159, 170), (159, 198)]]
    for line in strings:
        d.melt(tube([P(x, y, 8) for x, y in line], 2.0, 1 if len(line) == 2 else 3))
    it.part("", d, 700, crumbs=0.0)
    it.mirrors = [K.same, K.mirrored(1, 0), K.mirrored(1, 2), through(c)]
    it.glow = [([(92, 55), (172, 55), (172, 195), (92, 195)], 1.0, 0.62)]


def rally_drum(it):
    """The skin looks out and up from the back, the crossed sticks over it."""
    # The sticks are cut out of the picture, so that none is painted a second time on the skin under them.
    # Their shadows on the skin go with them.
    sticks = [(22, 17), (33, 9), (128, 56), (184, 86), (188, 108), (164, 114), (128, 96), (100, 76), (25, 28)]
    it.look(drop=[sticks, [(256 - x, y - 1) for x, y in sticks], [(52, 58), (128, 76), (200, 58), (204, 76), (128, 100), (48, 76)]])
    it.scale = 0.00092
    it.view = K.View(0.0, 23.0, 0.0, 1.0, 0.0, 15.5)
    tilt = math.radians(48.0)  # how far the skin looks upward
    it.pose = np.array(((1.0, 0, 0), (0, math.sin(tilt), math.cos(tilt)), (0, -math.cos(tilt), math.sin(tilt))))
    it.at = tuple(-it.pose.T @ np.array((0.0, 0.072, -0.008)) / it.scale)
    h, r = 62.0, 100.0
    c = it.clay((-118, -118, -74), (118, 118, 78), 1.7)
    c.melt(spun((0, 0, -h), (0, 0, h), [(0, 96), (0.06, 99), (0.5, 97), (0.94, 99), (1, 96)]))
    for up in (-h + 10, h - 9):  # the hoops
        c.melt(band((0, 0, up), (0, 0, 1), r + 1, 23.0, 9.0, 1.0, (1, 0, 0), 2.0), 0.5)
    c.cut(spun((0, 0, h - 2), (0, 0, h + 14), [(0, r - 5), (1, r - 4)]), 0.5)
    c.melt(spun((0, 0, h - 8), (0, 0, h - 1), [(0, r - 5), (1, r - 7)]), 0.5)
    lugs = [math.radians(a) for a in (90, 135, 180, 225, 270, 315, 0, 45)]
    for a in lugs:
        front = a in (lugs[0], lugs[2], lugs[4], lugs[6])
        ups = (h - 9,) if front else (h - 9,)
        for up in ups:
            at = (math.cos(a) * (r + 5), math.sin(a) * (r + 5), up)
            c.melt(box(at, (13, 9, 17), (0, 0, math.degrees(a) - 90), 3), 0.5)
            c.melt(ball((math.cos(a) * (r + 13), math.sin(a) * (r + 13), up - 3), 5.5), 0.5)
    for a in (math.radians(v) for v in (67.5, 112.5, 157.5, 202.5, 247.5, 292.5, 337.5, 22.5)):
        at = (math.cos(a) * (r + 3), math.sin(a) * (r + 3), -h + 9)
        c.melt(box(at, (12, 8, 17), (0, 0, math.degrees(a) - 90), 3), 0.5)
        c.melt(ball((math.cos(a) * (r + 11), math.sin(a) * (r + 11), -h + 8), 5.0), 0.5)
        for da in (-22.5, 22.5):  # the cords, down to the lower lugs
            b = a + math.radians(da)
            c.melt(tube([(math.cos(a) * (r + 3), math.sin(a) * (r + 3), -h + 22), (math.cos(b) * (r + 2), math.sin(b) * (r + 2), h - 24)], 4.0), 0.5)
    it.part("", c, 1900)
    s = it.clay((-116, -128, 56), (116, 80, 128), 1.3)
    for (tip, knob) in (((31, 18), (170, 97)), ((222, 16), (80, 97))):
        top = unproject(it.view, *tip, 2, h + (44 if tip[0] > 128 else 34))
        low = unproject(it.view, *knob, 2, h + 9)
        way = (top - low) / np.linalg.norm(top - low)
        s.melt(spun(low, top, [(0, 8), (0.02, 8.2), (1, 9.0)]))
        s.melt(spun(low - way * 12, low + way * 22, [(0, 5), (0.2, 12), (0.5, 13), (0.8, 10), (1, 7)]), 2)
    it.part("", s, 300, swatch=((48, 26), 3, "rally_drum"))
    skin = lambda q: (q[:, 2] > h - 14) & (q[:, 0] ** 2 + q[:, 1] ** 2 < (r - 5) ** 2)  # noqa: E731
    it.mirrors = [K.same, K.mirrored(0)]
    it.mirrors += [K.where(K.spun_round((0, 0, 0), (0, 0, 1), deg), skin) for deg in (90, -90, 60, -60, 120, -120)]
    it.mirrors += [K.mirrored(1, 0), K.both(K.mirrored(0), K.mirrored(1, 0))]


def flat(it, slot, colour):
    """A swatch of one plain colour: laid into an empty corner of the picture, where nothing else is painted from."""
    x, y = 4 + 16 * slot, 236
    it.icon.rgba[y:y + 12, x:x + 12] = (*colour, 1.0)
    it.icon.solid[y:y + 12, x:x + 12] = True
    return (x + 6, y + 6), 1


def jet(wide, high):
    """The engine's flame, root at the top: a white core, pink round it, violet tongues outside."""
    y, x = np.mgrid[0:high, 0:wide] + 0.5
    u, v = (x - wide / 2) / (wide / 2 - 2), y / high
    edge = np.clip(1.0 - v, 0, 1) ** 0.7 * (0.9 + 0.1 * np.clip(v / 0.12, 0, 1))
    barb = np.mod(v * 3.4 - np.abs(u) * 0.8 + np.where(u < 0, 0.45, 0.0), 1.0) - 0.55  # pointed tongues, trailing down
    edge = edge * (1.0 + 0.34 * barb * np.clip(v * 4.0 - 0.5, 0, 1))
    across = np.abs(u) / np.maximum(edge, 1e-4)
    colour = np.ones((high, wide, 3)) * (0.62, 0.42, 1.0)
    for reach, shade in ((0.78, (0.93, 0.62, 0.98)), (0.52, (1.0, 0.93, 1.0))):
        inner = np.clip((reach * np.clip(1.15 - v, 0, 1) - across) / 0.12 + 0.5, 0, 1)[..., None]
        colour = colour * (1 - inner) + np.array(shade) * inner
    alpha = np.clip((1.0 - across) * edge * wide / 3.0, 0, 1) * np.clip((0.97 - v) / 0.05, 0, 1)
    img = np.concatenate([colour, alpha[..., None]], -1)
    img[[0, -1], :, 3] = 0
    img[:, [0, -1], 3] = 0
    return img


def afterburner(it):
    """A rocket engine with its nozzle down: a domed casing, a dark collar, a staved bell with a violet lip, swept fins with violet
    tips and a pod on its back."""
    # The flame is a card of its own: the picture's one is left out of the paint.
    tail = [(0, 150), (60, 112), (80, 112), (86, 130), (84, 165), (90, 190), (0, 200)]
    it.look(drop=[tail])
    it.scale = 0.0011
    it.view = K.View(12.5, -32.5, 59.4, 1.0, 15.0, -3.0)
    it.at = (0, -68, 8)
    violet, steel = flat(it, 0, (0.6, 0.42, 0.84)), flat(it, 1, (0.45, 0.5, 0.58))
    c = it.clay((-66, -66, -2), (66, 66, 108), 1.4)
    c.melt(spun((0, 0, 4), (0, 0, 102), [(0, 52), (0.05, 55), (0.55, 55), (0.58, 49), (0.63, 49), (0.66, 55), (0.78, 52), (0.9, 40),
                                         (1, 17)]))
    c.melt(ball((0, 0, 100), (13, 13, 7)), 0.5)
    c.melt(ball((0, 46, 30), (21, 13, 34)), 2)  # the raised panel over the back, under the pod
    it.part("", c, 540)
    # The seams of the casing: a ring under the dome and the picture's stepped line on both sides of the pod.
    seams = it.clay((-62, -62, 28), (62, 62, 76), 1.0)
    seams.melt(hoop((0, 0, 68), (0, 0, 1), 53.5, 2.4), 0.5)
    for side in (-1, 1):
        steps = [(20, 56), (36, 56), (36, 44), (58, 44), (58, 32), (72, 32)]
        seams.melt(tube([(side * 55 * math.sin(math.radians(a)), 55 * math.cos(math.radians(a)), z) for a, z in steps], 2.3, 1), 0.5)
    it.part("", seams, 200, None, ((154, 150), 2))
    collar = it.clay((-68, -68, -8), (68, 68, 18), 1.3)
    collar.melt(hoop((0, 0, 4), (0, 0, 1), 53, 7.5))
    it.part("", collar, 170, None, ((154, 150), 2))
    core = it.clay((-52, -52, -60), (52, 52, 6), 1.3)
    core.melt(spun((0, 0, -58), (0, 0, 4), [(0, 41), (0.3, 36), (1, 34)], 1.0, (0, 1, 0), 12))
    core.cut(spun((0, 0, -70), (0, 0, -22), [(0, 34), (0.8, 27), (1, 16)]), 1)
    it.part("", core, 200, None, ((154, 150), 2))
    bell = it.clay((-58, -58, -60), (58, 58, 2), 1.1)
    for n in range(12):  # the plates of the bell, dark gaps between them
        stave = tube([(0, 45.5, -56), (0, 39.0, -4)], [6.6, 5.4], 1)
        bell.melt(posed(stave, Matrix.Rotation(math.radians(30 * n), 4, "Z")), 0.3)
    it.part("", bell, 400, None, steel)
    lip = it.clay((-56, -56, -66), (56, 56, -48), 1.1)
    lip.melt(hoop((0, 0, -57), (0, 0, 1), 44, 4.6))
    it.part("", lip, 170, None, violet)
    fins = it.clay((-88, -10, -68), (88, 10, 72), 1.3)
    tips = it.clay((-88, -10, -74), (88, 10, -34), 1.0)
    fin = [(46, 64), (62, 58), (80, 2), (81, -44), (64, -40), (60, -8), (48, 4)]
    point = [(63, -42), (82, -46), (80, -58), (70, -68), (66, -56)]
    for side in (-1, 1):
        fins.melt(plate([(128 + side * x, 128 - up) for x, up in fin], -6.0, 6.0, 2.0), 1)
        tips.melt(plate([(128 + side * x, 128 - up) for x, up in point], -6.5, 6.5, 2.0), 0.5)
    it.part("", fins, 220)
    it.part("", tips, 80, None, violet)
    pod = it.clay((-18, 44, -2), (18, 82, 62), 1.1)
    pod.melt(spun((0, 62, 6), (0, 62, 58), [(0, 13), (0.12, 14), (0.8, 14), (1, 9)], 1.0, (0, 1, 0), 8))
    it.part("", pod, 140)
    nose = it.clay((-14, 48, -30), (14, 76, 12), 1.0)
    nose.melt(spun((0, 62, 8), (0, 62, -26), [(0, 10), (0.45, 9), (1, 1.5)], 1.0, (0, 1, 0), 8))
    it.part("", nose, 80, None, violet)
    it.mirrors = [K.same, K.mirrored(0), K.mirrored(1), K.both(K.mirrored(0), K.mirrored(1))]
    it.glow = [(_circle((108, 141), 24), 1.0, 0.55)]
    top, low, half = -59.0, -192.0, 42.0
    turns = [(math.cos(a) * half, math.sin(a) * half) for a in (0.0, math.pi / 3, 2 * math.pi / 3)]
    sheets = [((-x, -y, top), (x, y, top), (x, y, low), (-x, -y, low)) for x, y in turns]
    own_card(it, "_flame", (0, 0, -60), sheets, jet(96, 160), 1.25)


def hewn(points):
    """The closed hull of these points as triangles (n, 3, 3) that look outward, with their normals: a stone cut in flat faces."""
    bm = bmesh.new()
    got = bmesh.ops.convex_hull(bm, input=[bm.verts.new(tuple(p)) for p in points])
    bmesh.ops.delete(bm, geom=[v for v in got["geom_interior"] if isinstance(v, bmesh.types.BMVert)], context="VERTS")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bm.calc_volume(signed=True) < 0.0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.normal_update()
    out = [(np.array([v.co for v in f.verts]), np.array(f.normal)) for f in bm.faces]
    bm.free()
    return out


def shards(it, triangles, colour):
    """A mesh of loose triangles painted one plain colour (a swatch of flat())."""
    if not triangles:
        return
    mesh = bpy.data.meshes.new("shards")
    mesh.from_pydata(np.concatenate(triangles).tolist(), [], np.arange(len(triangles) * 3).reshape(-1, 3).tolist())
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.01)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("shards", mesh)
    bpy.context.scene.collection.objects.link(obj)
    it.part("", obj, 0, None, colour)


def chipped(half, chamfer, m, rng):
    """The corners of a rough block with its edges cut off, moved by the matrix m."""
    points = []
    for corner in ((x, y, z) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)):
        for axis in range(3):
            q = np.array(corner, float) * half
            q[axis] -= corner[axis] * chamfer
            points.append(q + rng.uniform(-2.2, 2.2, 3))
    points.append(np.array((rng.uniform(-6, 6), half[1] + 5.0, rng.uniform(-3, 3))))  # the front face breaks in facets
    m = np.array(m)
    return np.array(points) @ m[:3, :3].T + m[:3, 3]


def executioner_eye(it):
    """A great red eye looking out of its socket of hewn stones."""
    it.look()
    # Nothing is painted by where it is: eye and stones are cut in facets of plain colours, as the picture draws them.
    it.scale = 0.00078
    it.at = (0, -40, 0)
    it.smooth = 12
    rng = np.random.default_rng(7)
    colours = [(0.82, 0.74, 0.63), (0.7, 0.62, 0.55), (0.52, 0.42, 0.42), (0.14, 0.15, 0.24), (0.22, 0.24, 0.34),
               (0.38, 0.39, 0.48), (0.26, 0.42, 0.66), (0.1, 0.1, 0.17), (0.7, 0.3, 0.31), (0.57, 0.21, 0.25), (0.42, 0.15, 0.22),
               (0.15, 0.08, 0.14), (1.0, 0.76, 0.68)]
    ivory, ivory_mid, ivory_dark, slate, face, lit, rim, deep, red, red_mid, red_dark, pupil, glint = [
        flat(it, k, c) for k, c in enumerate(colours)]

    # The white: a ball of flat facets, shaded as if lit from the upper left.
    t = (1 + 5 ** 0.5) / 2
    seed = [np.array(v, float) for a in (-1, 1) for b in (-t, t) for v in ((a, b, 0), (0, a, b), (b, 0, a))]
    seed = [v / np.linalg.norm(v) for v in seed]
    for _ in range(2):
        near = min(float(np.linalg.norm(a - b)) for a in seed for b in seed if a is not b) * 1.2
        mids = [(a + b) / np.linalg.norm(a + b) for n, a in enumerate(seed) for b in seed[n + 1:] if np.linalg.norm(a - b) < near]
        seed += mids
    ball_ = hewn([v * (76.0 + rng.uniform(-1.2, 1.2)) for v in seed])
    lamp = np.array((-0.4, 0.66, 0.62)) / np.linalg.norm((-0.4, 0.66, 0.62))
    lights = [float(n @ lamp) + rng.uniform(-0.1, 0.1) for _, n in ball_]
    shards(it, [f for (f, _), v in zip(ball_, lights) if v > 0.62], ivory)
    shards(it, [f for (f, _), v in zip(ball_, lights) if 0.2 < v <= 0.62], ivory_mid)
    shards(it, [f for (f, _), v in zip(ball_, lights) if v <= 0.2], ivory_dark)

    # The iris, a low dome over the white; the slit and the glint stand on it.
    swell = lambda r: float(np.interp(r, (0, 16, 31, 46), (80.5, 78.0, 72.5, 62.5)))  # noqa: E731 - how far out it stands
    dome = [(0.0, swell(0), 0.0), (0.0, 40.0, 0.0)]
    for r, count, start in ((16, 7, 0.2), (31, 11, 0.0), (46, 14, 0.1)):
        dome += [(r * math.cos(a), swell(r), r * math.sin(a)) for a in np.linspace(start, start + 2 * math.pi, count, False)]
    front = [(f, float(n @ lamp) + rng.uniform(-0.12, 0.12)) for f, n in hewn(dome) if n[1] > 0.2]
    shards(it, [f for f, v in front if v > 0.8], red)
    shards(it, [f for f, v in front if 0.55 < v <= 0.8], red_mid)
    shards(it, [f for f, v in front if v <= 0.55], red_dark)
    slit = [(0, 70, 42), (0, 70, -42), (0, 84, 0), (0, 81.5, 22), (0, 81.5, -22)]
    slit += [(x * 10, 80.5, 0) for x in (-1, 1)] + [(x * 6, 80, z) for x in (-1, 1) for z in (-21, 21)]
    slit += [(x * 8, 66, 0) for x in (-1, 1)] + [(0, 60, 30), (0, 60, -30)]
    shards(it, [f for f, n in hewn(slit) if n[1] > 0.0], pupil)
    mark = []
    for a in np.linspace(0, 2 * math.pi, 9, False):
        u, v = 12.0 * math.cos(a), 6.0 * math.sin(a)
        x, z = -23.0 + (u - v) * 0.7, 22.0 + (u + v) * 0.7
        mark += [(x, swell(math.hypot(x, z)) + 2.0, z), (x, swell(math.hypot(x, z)) - 6.0, z)]
    shards(it, [f for f, n in hewn(mark) if n[1] > 0.0], glint)

    ring = it.clay((-106, -40, -106), (106, 26, 106), 1.6)
    ring.melt(spun((0, -30, 0), (0, 16, 0), [(0, 70), (0.3, 92), (0.8, 95), (1, 89)], 1.0, (0, 0, 1), 11))
    ring.cut(spun((0, -40, 0), (0, 30, 0), [(0, 75), (0.6, 75), (1, 81)], 1.0, (0, 0, 1), 11), 0.5)
    it.part("", ring, 300, None, slate)
    it.clays[-1] = None
    bevel = it.clay((-90, 8, -90), (90, 24, 90), 1.3)
    bevel.melt(hoop((0, 16, 0), (0, 1, 0), 80, 3.4, 1.0, (1, 0, 0)))
    it.part("", bevel, 130, None, face)
    it.clays[-1] = None
    back = it.clay((-100, -90, -100), (100, -14, 100), 1.9)  # behind the eye
    back.melt(spun((0, -84, 0), (0, -20, 0), [(0, 46), (0.45, 86), (1, 94)], 1.0, (0, 0, 1), 9))
    back.cut(ball((0, 0, 0), 68.0), 2)  # inside the eye, so that the back stays closed
    it.part("", back, 260, None, deep)
    it.clays[-1] = None

    stones = []  # (triangles, whether the picture's blue light falls on it)

    def block(deg, radius, out, half, lean=0.0, chamfer=8.0):
        """A stone lying along the rim: degrees from the right toward the top, half = (along, deep, across)."""
        a = math.radians(deg)
        radial = np.array((math.cos(a), 0.0, math.sin(a)))
        along = np.array((-math.sin(a), 0.0, math.cos(a)))
        m = frame(tuple(radial * radius + (0, out, 0)), tuple(along), tuple(radial + (0, lean, 0)))
        stones.append((hewn(chipped(np.array(half, float), chamfer, m, rng)), -75 <= deg <= 80))
    for deg, radius, out, half in ((113, 101, 4, (31, 22, 17)), (68, 104, -12, (38, 26, 19)), (24, 105, -16, (37, 28, 22)),
                                   (-24, 104, -20, (36, 28, 22)), (-68, 102, -4, (33, 24, 18)), (-112, 99, -18, (36, 22, 15)),
                                   (-153, 98, -14, (31, 21, 13)), (163, 98, -16, (33, 21, 14)), (135, 99, -10, (27, 21, 15))):
        block(deg, radius, out, half)
    for at, half, tilt, blue in (((86, 24, -6), (17, 17, 36), 14, True), ((16, 28, -85), (27, 16, 14), -28, False)):
        m = Matrix.Translation(at) @ Matrix.Rotation(math.radians(tilt), 4, "Y")  # the clasp, the stone that bites the lower rim
        stones.append((hewn(chipped(np.array(half, float), 9.0, m, rng)), blue))
    tone = {"rim": [], "lit": [], "face": [], "slate": []}
    for triangles, blue in stones:
        for f, n in triangles:
            thin = np.linalg.norm(np.cross(f[1] - f[0], f[2] - f[0])) < 700.0  # a cut edge, not a whole side
            if blue and n[0] > 0.25 and thin:
                tone["rim"].append(f)
            elif n[2] > 0.5 or (n[0] < -0.6 and n[1] > -0.2):
                tone["lit"].append(f)
            elif n[1] > 0.6:
                tone["face"].append(f)
            else:
                tone["slate"].append(f)
    for name, colour in (("rim", rim), ("lit", lit), ("face", face), ("slate", slate)):
        shards(it, tone[name], colour)
    rivet = it.clay((80, 36, -10), (96, 52, 6), 0.9)
    rivet.melt(ball((88, 43, -2), 6.5))
    it.part("", rivet, 60, None, lit)
    it.clays[-1] = None
    it.mirrors = [K.same]


def rod(a, b, thick_a, thick_b, sides=5):
    """A faceted segment from a to b, as triangles for shards()."""
    a, b = np.array(a, float), np.array(b, float)
    way = (b - a) / np.linalg.norm(b - a)
    side = np.cross(way, (0.0, 1.0, 0.0) if abs(way[1]) < 0.9 else (1.0, 0.0, 0.0))
    side /= np.linalg.norm(side)
    other = np.cross(way, side)
    turns = np.linspace(0, 2 * math.pi, sides, False)
    ring = lambda at, r: [at + (side * math.cos(t) + other * math.sin(t)) * r for t in turns]  # noqa: E731
    return [f for f, _ in hewn(ring(a, thick_a) + ring(b, thick_b))]


def knob(at, r):
    """A bead of eight faces: a joint, a rivet."""
    return [f for f, _ in hewn([np.array(at, float) + np.eye(3)[i] * s * r for i in range(3) for s in (-1, 1)])]


def rust_mite(it):
    """A beetle of riveted plates sitting on the thigh, seen from above: its head up, its legs spread."""
    stone_ = [(12, 172), (30, 163), (42, 174), (58, 180), (68, 186), (98, 180), (106, 204), (90, 214), (66, 230), (40, 224), (16, 204)]
    pebble = [(86, 216), (102, 214), (112, 228), (100, 234), (86, 228)]
    it.look(drop=[stone_, pebble])
    it.scale = 0.0008
    it.view = K.View(-142.6, 137.5, 48.9, 1.0, -5.6, -6.7)
    it.at = (0, -36, 16)
    colours = [(0.3, 0.19, 0.16), (0.47, 0.3, 0.21), (0.62, 0.36, 0.19), (0.14, 0.09, 0.09), (0.6, 0.47, 0.3)]
    brown, rust, claw, dark, bronze = [flat(it, k, c) for k, c in enumerate(colours)]
    c = it.clay((-124, -46, -108), (124, 94, 128), 1.7)

    def shell(at, radii):
        c.melt(ball(at, radii), 1)
    shell((0, 16, -28), (70, 66, 76))  # the wing cases
    shell((0, 18, 30), (60, 56, 40))  # the shield behind the head
    shell((0, 12, 72), (34, 32, 30))
    c.cut(box((0, -36, 0), (130, 30, 150), None, 2), 4)
    for side in (-1, 1):
        c.melt(ball((side * 25, 28, 86), 12.5), 0.5)
        c.melt(tube([(side * 17, 6, 92), (side * 24, 4, 108), (side * 18, -2, 120), (side * 7, -6, 122)], [9.0, 8.0, 5.0, 1.2], 4), 1)
    top = lambda at, r, x, u: at[1] + r[1] * math.sqrt(max(1 - ((x - at[0]) / r[0]) ** 2 - ((u - at[2]) / r[2]) ** 2, 0.0))  # noqa: E731
    wing = ((0, 16, -28), (70, 66, 76))
    seam = [(0, top(*wing, 0, u) + 1, u) for u in (14, -8, -28, -50, -72, -92, -101)]
    c.cut(tube(seam, 3.4, 3), 1)
    lines = [seam]
    for u in (12, -40):  # the joints between the plates
        xs = np.linspace(-66, 66, 11)
        ring = [(x, top(*wing, x, u + 0.003 * x * x) + 0.5, u + 0.003 * x * x) for x in xs if top(*wing, x, u + 0.003 * x * x) > 20]
        c.cut(tube(ring, 3.0, 2), 1)
        lines.append(ring)
    it.part("", c, 1150)
    inked = [f for line in lines for p, q in zip(line, line[1:]) for f in rod((p[0], p[1] - 1.5, p[2]), (q[0], q[1] - 1.5, q[2]), 2.3, 2.3, 4)]
    shards(it, inked, dark)
    # The rivets of the plates.
    shield = ((0, 18, 30), (60, 56, 40))
    rivets = [(shield, 34, 30), (wing, 13, 2), (wing, 50, -10), (wing, 13, -52), (wing, 45, -54)]
    shards(it, [f for shape, x, u in rivets for s in (-1, 1) for f in knob((s * x, top(*shape, s * x, u) + 1.0, u), 5.0)], bronze)
    # The legs: thigh, shin and claw of their own colours, spread wide over the thigh it sits on.
    thighs, shins, claws, joints = [], [], [], []
    for leg in (((36, -4, 40), (68, 18, 60), (88, -6, 80), (99, -20, 97), (94, -34, 110)),
                ((44, -6, 4), (86, 24, 8), (108, -2, 12), (122, -18, 20), (121, -34, 32)),
                ((40, -4, -30), (78, 22, -42), (101, -4, -60), (111, -20, -78), (105, -34, -92))):
        for side in (-1, 1):
            hip, knee, ankle, bend, tip = [(side * x, o, u) for x, o, u in leg]
            thighs += rod(hip, knee, 9.5, 8.0)
            shins += rod(knee, ankle, 9.0, 6.5)
            claws += rod(ankle, bend, 6.5, 4.5) + rod(bend, tip, 4.5, 0.6)  # the claw hooks inward
            joints += knob(knee, 12.0) + knob(ankle, 10.0)
    shards(it, thighs, brown)
    shards(it, shins, rust)
    shards(it, claws, claw)
    shards(it, joints, dark)
    it.mirrors = [K.same, K.mirrored(0), K.mirrored(1, 14), K.both(K.mirrored(0), K.mirrored(1, 14))]
    it.glow = [(_circle((54, 132), 8), 0.8, 0.5), (_circle((96, 143), 11), 0.8, 0.5)]


def _circle(at, r, n=24):
    return [(at[0] + r * math.cos(2 * math.pi * i / n), at[1] + r * math.sin(2 * math.pi * i / n)) for i in range(n)]


ITEMS = {"proud_shield": proud_shield, "oath_banner": oath_banner, "gravediggers_spade": gravediggers_spade,
         "moon_sickle": moon_sickle, "arc_coil": arc_coil, "safe_shell": safe_shell, "lost_parcel": lost_parcel,
         "doomsday_clock": doomsday_clock, "mourners_lyre": mourners_lyre, "rally_drum": rally_drum, "afterburner": afterburner,
         "executioner_eye": executioner_eye, "rust_mite": rust_mite}
