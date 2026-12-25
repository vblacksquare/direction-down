"""What floats beside the hero, and what cards put into the world (mods/core/card_looks.gd, seekers.gd)."""
import math

import numpy as np

import paint as K
from clay import P, ball, box, frame, inside, pillow, plate, posed, spike, spun, tube


def field_sentry(it):
    """Origin on the ground, the gun looks along `out`; "_head" turns about its swivel."""
    it.look(plain=True)
    it.scale = 0.0064
    it.tile = 512
    it.at = (0, 0, -84)
    swivel = (0, 0, -4)
    h = it.clay((-44, -84, -6), (44, 146, 134), 1.7)
    h.melt(box((0, -18, 61), (35, 58, 40), None, 3))
    for s in (-1, 1):
        h.cut(posed(box((0, 0, 0), (12, 90, 12), None, 1), frame((s * 37, -18, 103), (1, 0, s), (0, 0, 1))), 1)
    h.cut(posed(box((0, 0, 0), (60, 14, 14), None, 1), frame((0, -80, 104), (1, 0, 0), (0, -1, 1))), 1)
    h.melt(box((34.5, -18, 58), (3, 46, 28), None, 1.5), 0.5)
    h.melt(spun((0, 36, 55), (0, 142, 55), [(0, 27), (0.1, 27), (0.13, 21), (0.36, 20), (0.38, 14.5), (0.66, 14), (0.67, 19), (0.97, 19), (1, 17)], flats=0), 0.5)
    h.melt(spun((0, 38, 55), (0, 49, 55), [(0, 28), (0.8, 28), (1, 25)], flats=8), 0.5)
    h.cut(spun((0, 104, 55), (0, 150, 55), [(0, 10), (1, 11)]), 0.5)
    h.cut([box((s * 19, 122, 57), (4, 10, 4), None, 1) for s in (-1, 1)], 0.5)
    h.melt(box((0, 12, 112), (14, 17, 15), None, 2), 1)
    h.cut(posed(box((0, 0, 0), (30, 30, 14), None, 1), frame((0, -8, 130), (1, 0, 0), (0, -0.75, 1))), 1)
    h.cut(box((0, 31, 113), (9, 4, 9), None, 1), 0.5)
    h.melt(ball((0, 25, 113), 8), 0.5)
    h.melt(box((0, -52, 103), (15, 12, 6), None, 2), 1)
    h.melt([ball((x, 40.5, z), (3, 2, 3)) for x in (-28, 28) for z in (29, 88)] + [ball((s * 37.5, o, z), (2, 3, 3)) for s in (-1, 1) for o in (18, -52) for z in (36, 80)])
    h.melt(spun((0, 0, -8), (0, 0, 24), [(0, 14), (0.45, 14), (0.5, 20), (0.85, 23), (1, 23)], flats=8))
    it.part("_head", h, 1900, swivel)
    h = it.clay((-42, -82, 26), (28, 32, 94), 1.6)  # the side and the back that the picture does not show
    h.melt(box((-35, -18, 58), (3, 46, 28), None, 1.5))
    h.melt(box((0, -76, 58), (25, 3, 28), None, 1.5))
    h.cut([box((-38, -18 + o, 58), (2, 3, 15), None, 1) for o in (-24, -12, 0, 12, 24)], 0.5)
    h.melt([ball((-38, o, z), (2, 3, 3)) for o in (20, -56) for z in (36, 80)] + [ball((x, -79, z), (3, 2, 3)) for x in (-19, 19) for z in (36, 80)])
    it.part("_head", h, 420, swivel, ((146, 88), 5))
    a = it.clay((30, -56, 6), (86, 20, 92), 1.6)
    a.melt(box((57.5, -18, 40), (19, 29, 29), None, 1.5))
    a.melt(box((57.5, -18, 66), (21, 32, 8), None, 1.5), 0.5)
    a.cut([box((57.5, 12.5, 34), (13, 2.5, 18), None, 0.5), box((78, -18, 34), (2.5, 23, 18), None, 0.5)], 0.5)
    a.melt(box((78, -18, 57), (3, 7, 9), None, 1), 0.5)
    a.melt([s for x in (46, 55, 64) for s in tube([(x, 2, 77), (x, -20, 77), (x, -29, 77)], [4.6, 4.6, 1.5])])
    a.melt(box((55, -14, 74), (17, 20, 2), None, 1))
    it.part("_head", a, 900, swivel)
    t = it.clay((-104, -104, -90), (104, 104, 0), 1.9)
    t.melt(spun((0, 0, -4), (0, 0, -46), [(0, 16), (0.3, 16), (0.33, 31), (0.4, 33), (0.95, 33), (1, 30)]))
    for deg in (-30, 60, 150, 240):
        c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
        at = lambda r, z: (r * c, r * s, z)  # noqa: E731, B023
        side = np.array((-s, c, 0.0))
        t.melt(spun(np.array(at(36, -33)) - side * 12, np.array(at(36, -33)) + side * 12, [(0, 9), (1, 9)]), 0.5)
        t.melt(spun(at(34, -31), at(66, -58), [(0, 12), (1, 11)], 0.8, (0, 0, 1), 4), 0.5)
        t.melt(spun(at(60, -53), at(85, -76), [(0, 7.5), (1, 7)], 0.9, (0, 0, 1), 4), 0.5)
        t.melt(posed(box((0, 0, 0), (17, 13, 5), None, 1.5), frame(at(89, -79), (c, s, 0), (0, 0, 1))), 0.5)
    it.part("", t, 1300)
    it.fit(-45, 13, 0, 1.0, 14, 0, reach=(6, 6, 4, 0.08, 10, 10, 0.0012))
    legs = lambda q: q[:, 2] < -3  # noqa: E731
    it.mirrors = [K.same, K.mirrored(0), *(K.where(m, lambda q: q[:, 2] < 97) for m in (K.mirrored(1, -18), K.both(K.mirrored(0), K.mirrored(1, -18))))]
    it.mirrors += [K.where(K.spun_round((0, 0, 0), (0, 0, 1), deg), legs) for deg in (90, 180, -90)]
    it.relief = 0.35
    it.glow = [([(116, 16), (133, 16), (133, 36), (116, 36)], 1.0, 0.6)]


def _round(at, r, n=40):
    return [(at[0] + r * math.cos(2 * math.pi * k / n), at[1] + r * math.sin(2 * math.pi * k / n)) for k in range(n)]


def _nape(p, n):
    """The far side of the moon is a round piece of its cheek, twice as big and turned so that no face appears."""
    far = np.maximum(np.linalg.norm(p, axis=1), 1e-6)
    u = p / far[:, None]
    away = np.arccos(np.clip(-u[:, 1], -1, 1)) * 0.4
    roll = np.arctan2(u[:, 2], u[:, 0]) + 2.3
    x, z, y = np.sin(away) * np.cos(roll), np.sin(away) * np.sin(roll), np.cos(away)
    side = np.radians(90.0)  # where the middle of the cheek is
    q = np.stack([np.sin(side) * y + np.cos(side) * x, np.cos(side) * y - np.sin(side) * x, z], 1)
    # The throat is not the nape.
    return K.loose(K.same)(q * far[:, None], np.where((far > 44) & (u[:, 1] < 0.1), 1.0, 0.0)[:, None] * q)


def hungry_moons(it):
    """The one of the three that looks to the left: its cheek is all craters, and both cheeks are painted with it."""
    icon = it.look()
    r = 51.0
    icon.solid &= inside(_round((190.5, 181.5), r))
    it.scale = 0.075 / r
    it.view = K.View(-46, 0, 0, 1.0, 62.5, 53.5)
    c = it.clay((-57, -57, -57), (57, 60, 57), 1.05)
    c.melt(ball((0, 0, 0), r))
    skin = lambda x, z, out=0.0: (x, math.sqrt(max(r * r - x * x - z * z, 0.0)) + out, z)  # noqa: E731
    lips = [(-40, 3), (-33, 17), (-18, 26), (0, 29), (18, 26), (33, 17), (40, 3), (35, -12), (21, -23), (0, -27), (-21, -23), (-35, -12)]
    c.cut(plate([(128 + x, 128 - z) for x, z in lips], 6, 70, 5.0), 2)
    c.cut(ball((0, 22, 0), (33, 30, 22)), 3)
    c.melt(tube([skin(x, z, -2.0) for x, z in lips + lips[:2]], 3.2, 4), 2)
    for k, x in enumerate((-30, -20, -10, 0, 10, 20, 30)):
        z = 28.0 * math.sqrt(1 - (x / 42.0) ** 2)
        long = (9, 11, 14, 11, 14, 11, 9)[k]
        c.melt(spike(skin(x, z, -4), skin(x * 0.94, z - long, -1), 4.2, 0.6))
        z = -26.0 * math.sqrt(1 - (x / 42.0) ** 2)
        x += (3, 4, 5, 5, -5, -4, -3)[k]
        c.melt(spike(skin(x, z, -4), skin(x * 0.94, z + long * 0.85, -1), 4.0, 0.6))
    pits = [((46, 14, 16), 9.0), ((50, -12, 2), 6.0), ((36, 0, 36), 5.5), ((44, -8, -26), 7.5), ((22, 22, 40), 5.0), ((14, 24, -42), 5.0)]
    pits = [((at[0] * s, at[1], at[2]), size) for at, size in pits for s in (-1, 1)]
    # Behind they lie as they fell.
    pits += [((26, -38, 22), 10.5), ((-10, -48, -8), 7.0), ((-34, -30, 26), 5.0), ((14, -42, -26), 5.5), ((-30, -34, -24), 9.0),
             ((-4, -40, 32), 4.5), ((36, -34, -8), 4.5), ((-6, -16, 47), 7.5), ((10, -14, -48), 7.0)]
    for at, size in pits:
        n = np.array(at, float)
        n /= np.linalg.norm(n)
        c.melt(ball(n * (r - size * 0.55), size * 1.28), 3)
        c.cut(ball(n * (r + size * 0.25), size), 1.0)
    it.part("_spin", c, 2400, (0, 0, 0))
    it.mirrors = [K.same, K.mirrored(0), _nape]
    it.smooth = 50
    it.glow = [([(0, 0), (256, 0), (256, 256), (0, 256)], 0.22, 0.2)]  # it is seen at night


def restless_spirit(it):
    icon = it.look(level=0.8, drop=[[(150, 26), (210, 26), (210, 52), (165, 60)], [(188, 180), (240, 180), (240, 250), (186, 226)]])
    it.scale = 0.00125
    it.at = P(112, 112)
    c = it.clay((-80, -46, -120), (72, 52, 118), 1.5)
    c.melt(pillow(icon.mask(), 34, 0, 44, 1.0, 0.8))
    c.melt(ball(P(98, 72, 6), (39, 34, 47)), 8)
    c.melt(tube([P(80, 118, 16), P(92, 150, 24), P(100, 200, 14)], [14, 18, 8]), 14)
    for side in ([P(76, 128, 14), P(62, 146, 26), P(52, 166, 32)], [P(130, 118, 12), P(154, 140, 26), P(172, 158, 34)]):
        c.melt(tube(side, [12, 12, 13]), 6)  # the sleeves reach out
        c.cut(ball(np.array(side[-1]) + (0, 8, -8), (8, 9, 9)), 2)
    face = [(75, 49), (99, 47), (120, 72), (114, 98), (95, 124), (69, 96), (64, 72)]
    c.cut(plate(face, 16, 80, 6.0), 2)
    c.cut(ball(P(93, 84, 24), (25, 24, 33)), 4)
    c.draw([[(84, 140), (90, 175), (110, 225)], [(110, 135), (112, 170), (135, 222)], [(70, 150), (80, 185), (100, 215)], [(128, 140), (130, 180), (152, 226)]],
           lambda px, py: (px - 128.0, 128.0 - py), 3.2, 4.0, 2.5)
    c.chisel(60, 20, (0.8, 2.4), 7, bulge=0.5)
    it.part("_spin", c, 1900)
    e = it.clay((-60, 0, 30), (0, 40, 80), 1.0)
    e.melt([ball(P(78, 75, 20), (5.5, 5, 10)), ball(P(103, 74, 20), (6, 5, 10))])
    it.part("_spin", e, 160)
    it.smooth = 32
    it.mirrors = [K.same, K.where(K.behind, lambda q: ((q[:, 0] + 35) / 32) ** 2 + ((q[:, 2] - 48) / 38) ** 2 > 1)]
    it.glow = [([(0, 0), (256, 0), (256, 256), (0, 256)], 0.16, 0.45), ([(70, 62), (88, 62), (88, 90), (70, 90)], 1.0, 0.75),
               ([(94, 60), (114, 60), (114, 88), (94, 88)], 1.0, 0.75)]


def hungry_skulls(it):
    """The left one of the two, its face along `out`; the wing of the picture spreads on either side."""
    skull = [(28, 110), (26, 80), (45, 60), (75, 58), (105, 70), (118, 100), (110, 125), (100, 140), (98, 180), (60, 190), (44, 160), (34, 150)]
    wing = [(104, 94), (112, 84), (120, 60), (124, 46), (150, 30), (186, 12), (184, 30), (178, 44), (168, 58), (166, 66), (158, 76), (148, 86), (140, 96), (118, 98)]
    icon = it.look(level=0.75)
    icon.solid &= inside(skull) | inside(wing)
    it.scale = 0.0013
    it.at = (0, 0, 0)
    c = it.clay((-42, -62, -84), (42, 54, 54), 1.25)
    c.melt(ball((0, -9, 10), (38, 45, 37)))
    c.melt(ball((0, 20, -14), (25, 17, 21)), 6)
    c.melt(tube([(-28, 20, 6), (-13, 33, 7), (0, 34, 4), (13, 33, 7), (28, 20, 6)], [5, 6, 5, 6, 5]), 5)
    c.melt(ball((0, 24, -28), (17, 13, 8)), 4)
    c.melt(tube([(0, 33, 2), (0, 38, -8)], [4, 3.5]), 3)
    for s in (-1, 1):
        c.melt(tube([(s * 33, 2, -12), (s * 28, 20, -14), (s * 16, 30, -19)], [4, 6, 5]), 4)
        c.cut(ball((s * 15, 37, -5), (11, 17, 10.5)), 2)
        c.cut(ball((s * 36, 8, -4), (5, 12, 9)), 5)
        c.cut(ball((s * 4, 41, -18), (3.2, 8, 6)), 1)
    j = it.clay((-42, -30, -76), (42, 54, 0), 1.25)
    for s in (-1, 1):
        j.melt(tube([(s * 29, -6, -10), (s * 28.5, -2, -26), (s * 26, 6, -41)], [6, 8.5, 8]), 3)
        j.melt(tube([(s * 26, 6, -41), (s * 20, 20, -49), (s * 9, 31, -53)], [8, 8.5, 9]), 3)
    j.melt(ball((0, 30, -54), (14, 10, 10)), 5)
    j.cut(ball((0, 2, -40), (19, 26, 20)), 3)
    for k in range(-3, 4):
        x = k * 4.9
        y = 35 - abs(k) ** 1.6 * 1.4
        long = 8 if abs(k) == 2 else 5.5
        c.melt(spike((x, y, -32), (x, y, -35 - long), 3.0, 1.4 if abs(k) == 2 else 2.4), 0.5)
        j.melt(spike((x, y, -46), (x, y, -42), 2.8, 2.2), 0.5)
    it.part("_spin", j, 500, (0, 0, 0))
    c.chisel(40, 16, (0.4, 1.3), 5, bulge=0.4)
    it.part("_spin", c, 1900, (0, 0, 0))
    yaw = -28
    a = math.radians(yaw)
    right = np.array((0.77, -0.64, 0.0))
    right /= right[0] * math.cos(a) + right[1] * math.sin(a)  # so long that the picture sees it as drawn
    root, on = np.array((33.0, -12.0, 6.0)), P(105, 92)
    w = it.clay((26, -110, -10), (130, 0, 100), 1.25)
    m = frame((0, 0, 0), right, (0, 0, 1))
    shift = root - np.array(m.to_3x3()) @ np.array((on[0], 0, on[2]))
    m.translation = shift.tolist()
    flat = plate(icon.mask(wing), -2.2, 2.2, 1.5)
    w.melt(posed(flat, m))
    other = it.clay((-130, -110, -10), (-26, 0, 100), 1.25)
    dist, low, high = posed(flat, m)[0]
    other.melt([(lambda x, y, z: dist(-x, y, z), np.array((-high[0], low[1], low[2])), np.array((-low[0], high[1], high[2])))])
    it.part("_spin", w, 420, (0, 0, 0))
    it.part("_spin", other, 420, (0, 0, 0))
    it.view = K.View(yaw, 4, 0, 1.0, 72 - 128, 102 - 128)
    it.relief = 0.3
    it.mirrors = [K.where(K.same, lambda q: q[:, 0] > -3), K.mirrored(0), K.spun_round((0, 0, 0), (0, 0, 1), 60), K.both(K.mirrored(0), K.spun_round((0, 0, 0), (0, 0, 1), 60))]
    it.card("_flame", (50, 8, 140, 72), (0, -10, 38), 0.0, 1.3, keep=[(50, 70), (62, 60), (80, 58), (98, 60), (110, 72), (118, 58), (122, 46), (140, 30), (140, 8), (50, 8)])


ITEMS = {"field_sentry": field_sentry, "hungry_moons": hungry_moons, "restless_spirit": restless_spirit, "hungry_skulls": hungry_skulls}
