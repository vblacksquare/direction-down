"""What is painted on the mage's mask, drawn by numbers from the front (ruda_surface.py lays it on her).

The mask keeps its shape; the generator's paint on it goes: torn shadows on the brow and two dozen small signs that ran
together a few metres away. Instead a few planes with straight borders, eyes one can see from afar, her sign on the brow
with a line of blood under it, and four large runes a cheek, all of them different.

The drawing's unit is 0.2 mm: `a` is the distance from the middle of the face, `h` goes down from the brow. The mask is the
same on both sides but for the runes.
"""

import numpy as np

UNIT = 0.0002
TOP = 1.752  # the height, in metres, where h is 0
SOFT = 1.3  # half the width of a border, in units

PLATE, SIDE, GAP = 0.41, 0.26, 0.12  # sRGB grey: the front plate, the brow's sides and the jaw, what lies deep

# Borders as (a, h).
BROW = [(0, 170), (330, 452), (500, 452), (500, -100), (0, -100)]
JAW = [(300, 560), (262, 740), (98, 960), (0, 1075), (0, 1300), (600, 1300), (600, 560)]
CHEEK = [(420, 560), (285, 560), (236, 600), (62, 985), (0, 1050), (0, 1090), (98, 962), (262, 742), (300, 600), (420, 575)]
SOCKET = [(90, 604), (142, 522), (300, 446), (238, 540), (168, 588)]
EYE = [(110, 586), (150, 538), (272, 472), (222, 527), (162, 570)]
SIGN = (330, 62, 104)  # h of its middle, half its width, half its height

# Strokes in a box from (0, 0), top left, to (1, 1).
RUNES = {
    "gebo": [[(0, 0), (1, 1)], [(1, 0), (0, 1)]],
    "raido": [[(0, 1), (0, 0), (0.9, 0.25), (0, 0.52), (1, 1)]],
    "othala": [[(0, 1), (0.95, 0.38), (0.5, 0), (0.05, 0.38), (1, 1)]],
    "tiwaz": [[(0.5, 1), (0.5, 0)], [(0, 0.38), (0.5, 0), (1, 0.38)]],
    "berkana": [[(0, 0), (0, 1), (0.9, 0.75), (0, 0.5), (0.9, 0.25), (0, 0)]],
    "sowilo": [[(0.9, 0), (0.1, 0.4), (0.9, 0.6), (0.1, 1)]],
    "algiz": [[(0.5, 1), (0.5, 0)], [(0, 0.05), (0.5, 0.5), (1, 0.05)]],
    "ansuz": [[(0.1, 1), (0.1, 0), (0.95, 0.3)], [(0.1, 0.38), (0.95, 0.68)]],
}
# The sides are told by the sign of x: seen from the front, +x is on the left.
CHEEKS = {-1: ("raido", "gebo", "othala", "tiwaz"), 1: ("berkana", "sowilo", "algiz", "ansuz")}
ROW = [(153, 672, 54), (121, 755, 50), (87, 832, 45), (57, 902, 39)]  # the middle and the height of each

HOT, WARM, DIM = (1.0, 0.88, 0.52), (1.0, 0.42, 0.2), (0.27, 0.03, 0.025)  # sRGB of the picture of the glow


def to_line(p, points):
    """The distance of points (n, 2) to a line of strokes."""
    best = np.full(len(p), np.inf)
    for a, b in zip(points[:-1], points[1:]):
        a, b = np.array(a, float), np.array(b, float)
        t = np.clip(((p - a) @ (b - a)) / max((b - a) @ (b - a), 1e-9), 0, 1)
        best = np.minimum(best, np.linalg.norm(p - a - t[:, None] * (b - a), axis=1))
    return best


def inside(p, polygon):
    """0 to 1: whether points (n, 2) lie in a polygon, soft at its border."""
    odd = np.zeros(len(p), bool)
    for (ax, ay), (bx, by) in zip(polygon, polygon[1:] + polygon[:1]):
        if ay != by:
            odd ^= ((ay > p[:, 1]) != (by > p[:, 1])) & (p[:, 0] < (bx - ax) * (p[:, 1] - ay) / (by - ay) + ax)
    far = to_line(p, polygon + polygon[:1])
    return np.clip(0.5 + np.where(odd, far, -far) / (2 * SOFT), 0, 1)


def paint(x, z):
    """(tone, glow) for places on the mask, metres from the middle and from the ground."""
    p = np.stack([np.abs(x) / UNIT, (TOP - z) / UNIT], 1)
    tone = np.full(len(p), PLATE)
    glow = np.zeros((len(p), 3))

    def tint(much, level):
        tone[:] += (level - tone) * much

    def light(much, colour):
        glow[:] += (np.array(colour) - glow) * much[:, None]

    tint(inside(p, BROW), SIDE)
    tint(inside(p, JAW), SIDE)
    tint(inside(p, CHEEK), GAP)
    tint(inside(p, SOCKET), GAP)
    light(inside(p, EYE), WARM)
    middle = np.mean(EYE, 0)
    light(inside(p, [tuple(middle + (np.array(e) - middle) * (0.84, 0.5)) for e in EYE]), HOT)
    h, wide, high = SIGN
    ring = (p[:, 0] / wide + np.abs(p[:, 1] - h) / high) * wide  # in units, along a
    edge = lambda at: np.clip(0.5 - (ring - at) / (2 * SOFT), 0, 1)
    tint(edge(wide), GAP)
    light(edge(wide * 0.71), HOT)
    light(edge(wide * 0.56), DIM)
    # The line under the sign, thinner to its end between the eyes.
    down = np.clip((p[:, 1] - (h + high + 12)) / 175, 0, 1)
    thin = 1.5 + 5.5 * (1 - down)
    light(np.clip(0.5 - (p[:, 0] - thin) / (2 * SOFT), 0, 1) * ((down > 0) & (down < 1)), WARM)
    for side, names in CHEEKS.items():
        for name, (a, mid, size) in zip(names, ROW):
            box = lambda q: (a - side * (q[0] - 0.5) * size * 0.62, mid + (q[1] - 0.5) * size)
            far = np.min([to_line(p, [box(q) for q in stroke]) for stroke in RUNES[name]], 0)
            light(np.clip(0.5 - (far - 3.6) / (2 * SOFT), 0, 1) * (x * side > 0), WARM)
    return tone, glow
