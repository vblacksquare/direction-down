"""The shapes of land of the Barren Fields and the old paving under the landing. barren_fields_blocks.py adds them to
its catalogue; the mill and the ruins are barren_fields_ruins.py's.
"""

import math

import numpy as np

import barren_fields_blocks as bf
import level_blocks as lb
import scene_blocks
from barren_fields_blocks import BARK, CUT, DAUB, EARTH, IRON, STRAW, THING, beam, bent, box, drum, near, paint, tri


# ---------------------------------------------------------------------------------------------------------
# The paving under the landing
# ---------------------------------------------------------------------------------------------------------


def _slab(m, corners, top, colour, shade, lean):
    """A flat paving stone: its top within `corners`, its foot a little wider and under the ground."""
    cx = sum(c[0] for c in corners) / 4.0
    cz = sum(c[1] for c in corners) / 4.0
    lo = [(x + (x - cx) * 0.06, -0.03, z + (z - cz) * 0.06) for x, z in corners]
    hi = [(x - (x - cx) * 0.03, top + (x - cx) * lean[0] + (z - cz) * lean[1], z - (z - cz) * 0.03) for x, z in corners]
    bf.hexa(m, lo, hi, colour, shade, bottom=False)


@near
def _pebble(m, rng, x, z, w):
    drum(m, x, z, [(-0.01, w), (w * rng.uniform(0.35, 0.6), w * 0.55)], BARK if rng.uniform() < 0.6 else DAUB, rng.randint(4, 6),
         rng.uniform(0.1, 0.6), rng.uniform(0.0, 3.0))


@near
def _weed(m, rng, x, z):
    """A dry tuft between two stones."""
    for _ in range(rng.randint(5, 10)):
        a, lean, h = rng.uniform(0, 6.28), rng.uniform(0.03, 0.16), rng.uniform(0.07, 0.22)
        bx, bz = x + rng.uniform(-0.09, 0.09), z + rng.uniform(-0.09, 0.09)
        tri(m, (bx - 0.012, 0.0, bz), (bx + 0.012, 0.0, bz), (bx + lean * math.cos(a), h, bz + lean * math.sin(a)), STRAW,
            rng.uniform(0.0, 0.34))


@near
def _wear(m, rng, pts, top, colour, shade):
    """A crack that wanders across a stone, and the pits in it."""
    cx = sum(c[0] for c in pts) / 4.0
    cz = sum(c[1] for c in pts) / 4.0
    y = top + 0.014
    if rng.uniform() < 0.55:
        k = rng.randint(0, 4)
        x0, z0 = (pts[k][0] + pts[(k + 1) % 4][0]) / 2, (pts[k][1] + pts[(k + 1) % 4][1]) / 2
        path = [(x0 + (cx - x0) * t + rng.uniform(-0.09, 0.09), z0 + (cz - z0) * t + rng.uniform(-0.09, 0.09))
                for t in (0.1, 0.45, 0.8, 1.15)]
        for (ax, az), (bx, bz) in zip(path, path[1:]):
            beam(m, (ax, y, az), (bx, y, bz), 0.007, colour, max(shade - 0.34, 0.0), 3)
    for _ in range(rng.randint(0, 5)):
        x, z = cx + rng.uniform(-0.4, 0.4), cz + rng.uniform(-0.4, 0.4)
        w = rng.uniform(0.04, 0.13)
        box(m, x, y - 0.022, z, w, 0.012, w * rng.uniform(0.4, 0.8), colour, max(shade + rng.uniform(-0.16, 0.12), 0.0), rng.uniform(0.0, 3.1),
            bottom=False)


def _paving(m, rng):
    """Rings of flat stones round a middle one, worn, cracked and here and there gone; toward one side the dust has
    taken most of them, and the outer courses are only what is left."""
    # The middle one has split: what is left is five wedges that no longer meet.
    turn = 0.3
    for k in range(5):
        span = (1.5, 1.05, 1.35, 1.1, 1.283)[k]
        pts = [(rr * math.cos(t), rr * math.sin(t)) for rr, t in
               ((0.07, turn + 0.3), (1.19 + rng.uniform(-0.1, 0.06), turn + 0.035), (1.19 + rng.uniform(-0.1, 0.06), turn + span - 0.035),
                (0.07, turn + span - 0.3))]
        _slab(m, pts, rng.uniform(0.038, 0.056), BARK if k % 2 else IRON, rng.uniform(0.55, 0.8), (0.0, 0.0))
        _wear(m, rng, pts, 0.042, BARK if k % 2 else IRON, 0.65)
        turn += span
    buried = 2.5  # radians: where the dust lies over them
    r = 1.3
    for ring, width in enumerate((1.2, 1.4, 1.3, 1.5, 1.35, 1.45, 0.8, 0.7)):
        mid = r + width / 2
        a = rng.uniform(0.0, 6.28)
        end = a + 2 * math.pi
        while a < end - 0.05:
            step = min(rng.uniform(1.05, 1.95) / mid, end - a)
            if end - a - step < 0.6 / mid:
                step = end - a
            middle = a + step / 2
            off = math.atan2(math.sin(middle - buried), math.cos(middle - buried))
            gone = 0.03 + max(ring - 2, 0) * 0.055 + (0.55 if abs(off) < 0.62 and ring > 2 else 0.0) + (0.35 if ring >= 6 else 0.0)
            if rng.uniform() >= gone:
                g = 0.055 / mid
                jit = lambda: rng.uniform(-0.075, 0.075)
                pts = [(rr * math.cos(t) + jit(), rr * math.sin(t) + jit()) for rr, t in
                       ((r + 0.05, a + g), (r + width - 0.05, a + g), (r + width - 0.05, a + step - g), (r + 0.05, a + step - g))]
                top = rng.uniform(0.03, 0.058)
                lean = (rng.uniform(-0.012, 0.012), rng.uniform(-0.012, 0.012))
                roll = rng.uniform()
                if roll < 0.66:
                    colour, shade = BARK, rng.uniform(0.42, 0.72)
                elif roll < 0.8:
                    colour, shade = IRON, rng.uniform(0.7, 0.92)
                else:
                    colour, shade = DAUB, rng.uniform(0.0, 0.1)
                if rng.uniform() < 0.13 and step * mid > 1.3:  # broken across
                    ax, az = (pts[0][0] + pts[3][0]) / 2 + jit(), (pts[0][1] + pts[3][1]) / 2 + jit()
                    bx, bz = (pts[1][0] + pts[2][0]) / 2 + jit(), (pts[1][1] + pts[2][1]) / 2 + jit()
                    dx, dz = -math.sin(middle) * 0.035, math.cos(middle) * 0.035
                    _slab(m, [pts[0], pts[1], (bx - dx, bz - dz), (ax - dx, az - dz)], top, colour, shade, lean)
                    _slab(m, [(ax + dx, az + dz), (bx + dx, bz + dz), pts[2], pts[3]], top * 0.7, colour, shade - 0.05, lean)
                else:
                    _slab(m, pts, top, colour, shade, lean)
                _wear(m, rng, pts, top, colour, shade)
            elif rng.uniform() < 0.6:  # where one was lifted, its bed and the rubble of it
                for _ in range(rng.randint(2, 6)):
                    rr, t = r + rng.uniform(0.15, width - 0.15), a + rng.uniform(0.0, step)
                    _pebble(m, rng, rr * math.cos(t), rr * math.sin(t), rng.uniform(0.06, 0.16))
            if rng.uniform() < 0.3:  # something dry that rooted in the joint
                rr, t = r + rng.choice((0.02, width - 0.02)), a + rng.uniform(0.0, step)
                _weed(m, rng, rr * math.cos(t), rr * math.sin(t))
            for _ in range(rng.randint(0, 3)):  # grit in the joint
                rr, t = r + rng.uniform(0.0, width), a + rng.uniform(-0.04, 0.04) / mid
                _pebble(m, rng, rr * math.cos(t), rr * math.sin(t), rng.uniform(0.025, 0.06))
            a += step
        r += width


def _chaff(m, rng):
    """Straw trodden into the joints and lying in heaps where it was last forked."""
    heaps = [(rng.uniform(0, 6.28), rng.uniform(5.0, 11.0)) for _ in range(7)]
    for k in range(520):
        if k < 300:
            a, r = heaps[k % 7]
            x, z = r * math.cos(a) + rng.normal(0.0, 0.42), r * math.sin(a) + rng.normal(0.0, 0.42)
            y = 0.06 + rng.uniform(0.0, 0.07)
        else:
            a, r = rng.uniform(0, 6.28), rng.uniform(1.6, 12.0)
            x, z, y = r * math.cos(a), r * math.sin(a), 0.052
        t = rng.uniform(0, 6.28)
        length = rng.uniform(0.14, 0.4)
        beam(m, (x, y, z), (x + math.cos(t) * length, y + rng.uniform(-0.012, 0.02), z + math.sin(t) * length), 0.01, STRAW,
             rng.uniform(0.32, 0.68), 3)


def threshing_floor(p, seed):
    """What lies under the landing: an old floor paved in rings, with straw in its joints. Nothing of it is in the way: it
    has no boxes."""
    rng = np.random.RandomState(seed)
    m = p.decor
    _paving(m, rng)
    _chaff(m, rng)




def _fieldstone(m, x, y, z, sx, sy, sz, yaw):
    """One stone of a dry wall: seven uneven sides, narrower at foot and head, its own shade of its own stone."""
    look = lb.look_rng(x, y, z)
    kinds = (DAUB, DAUB, DAUB, CUT, EARTH, BARK)
    colour = kinds[look.randint(len(kinds))]
    shade = look.uniform(0.02, 0.3) if colour in (DAUB, CUT) else look.uniform(0.75, 0.95)
    ca, sa = math.cos(yaw), math.sin(yaw)
    turn = look.uniform(0.0, 0.9)

    def at(a, r, h):
        u, v = math.cos(a), math.sin(a)
        # Between an ellipse and a brick: a stone picked to lie on another one.
        u, v = math.copysign(abs(u) ** 0.4, u) * sx / 2 * r, math.copysign(abs(v) ** 0.4, v) * sz / 2 * r
        return (x + u * ca + v * sa, y + h, z - u * sa + v * ca)

    angles = [turn + (k + look.uniform(-0.2, 0.2)) * 2 * math.pi / 7 for k in range(7)]
    rings = []
    for high, r, rough in ((0.0, 0.93, 0.05), (0.45, 0.97, 0.03), (1.0, 0.86, 0.1)):
        tone = paint(colour, min(shade + 0.1 * high, 1.0))
        rings.append([m.vert(at(a, r * look.uniform(1.0 - rough, 1.0 + rough), sy * high + (look.uniform(-0.14, 0.04) * sy if high == 1.0 else 0.0)),
                             tone) for a in angles])
    centre = (x, y + sy / 2, z)
    top = m.vert((x + look.uniform(-0.1, 0.1) * sx, y + sy, z + look.uniform(-0.1, 0.1) * sz), paint(colour, min(shade + 0.14, 1.0)))
    for k in range(7):
        n = (k + 1) % 7
        for low, high in zip(rings, rings[1:]):
            m.quad(low[k], high[k], high[n], low[n], THING, 1.0, centre)
        m.tri(rings[-1][k], rings[-1][n], top, THING, 1.0, centre)


def stacked(p, x, z, height, along_x, rng):
    """One column of a dry stone wall, its own box round it."""
    # The small stuff packed inside: the chinks are dark, not daylight.
    core = max(height * 0.7, min(height - 0.06, 0.82))  # over 0.7 m: a walker steps no higher (the enemies' grid)
    box(p.solid, x, -0.04, z, 0.86 if along_x else 0.2, core, 0.2 if along_x else 0.86, EARTH, 0.6)
    y = 0.0
    while y < height - 0.12:
        s = min(rng.uniform(0.3, 0.42), height - y)
        jx, jz, turn = rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03), rng.uniform(0.3, 0.6)
        _fieldstone(p.solid, x + jx, y - 0.03, z + jz, 0.72 if along_x else 0.55, s + 0.03, 0.55 if along_x else 0.72,
                    (turn - 0.45) * 0.7)
        y += s
    p.boxes.append([round(v, 3) for v in (x, (y - 0.03) / 2, z, 0.76 if along_x else 0.6, y + 0.03, 0.6 if along_x else 0.76)])


# ---------------------------------------------------------------------------------------------------------
# Shapes of land: the generator stamps their heights into the ground
# ---------------------------------------------------------------------------------------------------------

def _stones_on(p, seed, spots):
    """Rocks sitting on a slope: (x, z, size, height)."""
    rng = np.random.RandomState(seed)
    for x, z, s, h in spots:
        p.rock(x, z, s * rng.uniform(0.85, 1.15), s * rng.uniform(0.75, 1.05), h, free=True)


def land_heap(f, p):
    """A heap of earth grown over."""
    h = f.blob(-0.3, 0.2, 4.6, 3.4, 20.0, 1.7, seed=3) + f.blob(2.0, -2.2, 2.4, 2.4, 0.0, 0.7, seed=4)
    _stones_on(p, 5101, [(-2.4, 2.0, 0.8, 0.5), (2.6, 1.6, 0.6, 0.4)])
    return h * f.window(1.5)


def land_heaps(f, p):
    """Three heaps of earth run together."""
    h = lb.smooth_max(f.blob(-3.6, -2.0, 5.8, 5.0, 30.0, 1.9, seed=11), f.blob(3.2, 2.2, 6.0, 5.4, -20.0, 2.2, seed=12), 0.6)
    h = lb.smooth_max(h, f.blob(3.8, -4.8, 4.0, 3.6, 0.0, 1.0, seed=13), 0.5)
    h = np.where(h < 0.05, 0.0, h)
    _stones_on(p, 5102, [(-7.0, 2.5, 1.1, 0.7), (7.0, -1.0, 0.9, 0.6), (-1.0, -6.5, 0.8, 0.5)])
    return h * f.window(2.0)


def land_cairn(f, p):
    """A great heap of stones, older than anyone who could say whose."""
    h = f.blob(0.0, 0.0, 7.6, 6.4, 25.0, 2.0, seed=21) * f.window(2.0)
    rng = np.random.RandomState(5103)
    spots = []
    for k in range(17):
        a, r = rng.uniform(0, 2 * math.pi), 5.0 * math.sqrt(rng.uniform())
        spots.append((r * math.cos(a), r * math.sin(a) * 0.8, rng.uniform(0.9, 2.0), rng.uniform(0.45, 1.1) * (1.4 - r / 6.0)))
    _stones_on(p, 5104, spots)
    return h


def land_ridge(f, p):
    """A rib of rock that breaks out of the ground along its length."""
    h = f.blob(0.0, 0.0, 14.0, 4.6, 0.0, 1.5, flat=0.2, warp=0.2, seed=31)
    rng = np.random.RandomState(5105)
    for k in range(9):
        x = -10.5 + k * 2.6 + rng.uniform(-0.5, 0.5)
        z = rng.uniform(-0.8, 0.8)
        high = rng.uniform(1.2, 2.9) * (1.0 - abs(x) / 17.0)
        _stones_on(p, 5110 + k, [(x, z, rng.uniform(1.6, 2.8), high)])
    _stones_on(p, 5106, [(-12.0, 2.2, 0.9, 0.5), (11.6, -2.4, 1.1, 0.6), (3.0, 3.0, 0.8, 0.4)])
    return h * f.window(1.5)


def land_balk(f, p):
    """A long low bank."""
    h = f.blob(0.0, 0.0, 9.4, 3.6, 0.0, 1.1, flat=0.3, warp=0.1, seed=41)
    _stones_on(p, 5107, [(-6.0, 0.4, 1.0, 0.7), (-4.9, -0.3, 0.7, 0.45), (5.4, 0.0, 1.2, 0.8)])
    return h * f.window(1.0)


def land_claypit(f, p):
    """A pit with its rim round it."""
    rim = f.blob(0.0, 0.0, 9.4, 8.6, 10.0, 1.0, seed=51)
    hole = f.blob(-0.6, 0.4, 6.4, 5.4, 10.0, 2.3, flat=0.25, seed=52)
    h = rim - hole
    return np.maximum(h, -1.45) * f.window(1.5)


def land_reservoir(f, p):
    """A dry pond: a ring of bank with a breach in it."""
    d = np.sqrt(f.X * f.X + f.Z * f.Z)
    bank = 1.6 * lb.smoothstep(1.0 - np.abs(d - 9.8) / 4.6)
    a = np.arctan2(f.Z, f.X)
    gap = lb.smoothstep((np.abs(np.angle(np.exp(1j * (a - 1.1)))) - 0.18) / 0.55)
    h = bank * gap - 0.5 * lb.smoothstep((7.0 - d) / 3.0)
    _stones_on(p, 5109, [(-3.0, -2.0, 0.9, 0.5), (2.0, 1.0, 0.6, 0.35), (-9.5, 4.0, 1.0, 0.6)])
    return h * f.window(1.5)


def land_gullyhead(f, p):
    """The head of a gully the rain has started: a bitten hollow that fans out into the field."""
    h = -f.blob(-1.0, -1.0, 8.6, 4.2, 35.0, 1.4, flat=0.2, warp=0.3, seed=61)
    h -= f.blob(3.4, 2.6, 4.4, 3.0, 55.0, 0.45, warp=0.3, seed=62)
    h += f.blob(-3.0, 4.6, 4.4, 3.0, 35.0, 0.6, seed=63)
    _stones_on(p, 5111, [(-4.0, -3.2, 1.2, 0.7), (0.5, 0.2, 0.8, 0.45), (2.6, 1.9, 0.6, 0.35), (-5.8, -2.0, 0.9, 0.5)])
    for x, z in ((-1.6, 2.4), (-6.4, 0.6), (2.0, -3.6)):
        bent(p.decor, [(x, 0.0, z), (x + 0.5, -0.3, z - 0.5), (x + 0.8, -0.9, z - 0.9)], [0.1, 0.06, 0.02], BARK, 0.45, 4)
    return np.maximum(h, -1.45) * f.window(1.5)


def land_outcrop(f, p):
    """Bare rock: great slabs leaning together."""
    h = f.blob(0.0, 0.0, 8.0, 6.6, 15.0, 1.3, seed=71) * f.window(2.0)
    _stones_on(p, 5112, [(-1.4, 0.2, 5.0, 6.4), (2.8, -1.2, 3.8, 2.2), (-4.4, -2.4, 2.8, 1.6), (1.2, 3.2, 2.4, 1.3), (5.8, 2.0, 1.4, 0.8),
                         (-5.6, 3.0, 1.2, 0.7), (4.4, -4.4, 1.0, 0.6)])
    return h


def land_outcrop_long(f, p):
    """A second bare head of rock, long and low, with one stone standing on it."""
    h = f.blob(0.0, 0.0, 8.8, 5.6, -30.0, 1.5, seed=72) * f.window(1.5)
    _stones_on(p, 5113, [(-4.0, 2.0, 3.0, 1.5), (0.4, -0.4, 3.4, 4.4), (3.8, -2.6, 2.8, 1.4), (5.6, -0.6, 1.6, 0.8), (-6.0, 3.8, 1.4, 0.7),
                         (-1.6, 3.0, 1.2, 0.6)])
    return h


def land_knoll(f, p):
    """A rise with one tall stone on it, seen against the sky."""
    h = f.blob(0.0, 0.0, 14.0, 12.4, 30.0, 4.2, warp=0.14, seed=81) * f.window(3.0)
    scene_blocks.LIGHTER = 1.3
    scene_blocks.stele(p, 0.0, 0.0, 1.9, 1.3, 9.2, (0.4, 0.2), 0.3, 0.7, 5120)
    _stones_on(p, 5114, [(1.4, 1.0, 1.0, 0.6), (-1.1, -1.2, 0.9, 0.5), (-7.0, 4.0, 1.8, 1.0), (6.0, -5.0, 1.4, 0.8), (4.0, 7.0, 0.9, 0.5)])
    return h


def land_drift(f, p):
    """The dust the wind has heaped in the lee of something no longer there."""
    long = f.blob(0.0, -0.6, 9.2, 3.8, -8.0, 1.25, warp=0.16, seed=91)
    lee = f.blob(1.5, 0.9, 7.0, 2.6, -8.0, 0.35, seed=92)
    return (long + lee) * f.window(1.0)


def land_blowout(f, p):
    """Where the wind took the soil away down to the old roots."""
    lip = f.blob(2.6, 1.0, 6.4, 7.2, 0.0, 0.55, seed=101)
    hollow = f.blob(-1.2, -0.4, 7.0, 6.2, 20.0, 1.25, flat=0.3, warp=0.22, seed=102)
    rng = np.random.RandomState(5115)
    for k in range(4):
        x, z = rng.uniform(-4.0, 2.0), rng.uniform(-3.0, 3.0)
        for i in range(5):
            a = i * 1.3 + k
            bent(p.decor, [(x, -0.45, z), (x + 0.8 * math.cos(a), -0.75, z + 0.8 * math.sin(a)),
                           (x + 1.7 * math.cos(a + 0.4), -1.15, z + 1.7 * math.sin(a + 0.4))], [0.16, 0.09, 0.02], BARK, 0.5, 4)
        drum(p.decor, x, z, [(-1.1, 0.3), (-0.45, 0.26)], BARK, 7, 0.45)
    _stones_on(p, 5116, [(-5.6, 2.8, 0.9, 0.5), (3.0, -4.6, 1.0, 0.6)])
    return (lip - hollow) * f.window(1.5)


def land_barrow(f, p):
    """A long mound older than the fields, a stone of the ancients at its head."""
    h = f.blob(0.0, 0.6, 6.4, 9.0, 0.0, 2.2, seed=111) * f.window(1.5)
    scene_blocks.LIGHTER = 1.3
    scene_blocks.stele(p, 0.0, -6.6, 2.2, 1.0, 4.4, (0.1, 0.5), 0.1, 0.8, 5117)
    _stones_on(p, 5118, [(-4.0, 3.0, 1.1, 0.6), (4.2, 1.0, 0.9, 0.5), (-3.4, -4.0, 1.0, 0.6), (2.0, 7.2, 1.2, 0.7)])
    return h


def land_steps(f, p):
    """A bank faced with stone that holds a level bed above it."""
    rise = lb.smoothstep((f.Z + 1.0) / -2.8)
    h = 0.95 * rise * lb.smoothstep((8.4 - np.abs(f.X)) / 3.4) * lb.smoothstep((f.Z + 9.2) / 3.4)
    rng = np.random.RandomState(5119)
    for k in range(16):
        stacked(p, -6.0 + k * 0.8, -1.75, rng.uniform(0.85, 1.15), True, rng)  # on a row of the grid's cells
    return h * f.window(0.8)


# ---------------------------------------------------------------------------------------------------------
# The catalogue
# ---------------------------------------------------------------------------------------------------------

def catalogue():
    def land(pid, size, tags, fn):
        def build(f, p):
            h = fn(f, p)
            bf.deepen(p)
            return h

        lb.add("bf_" + pid, size, 1.0, tags, build)

    lb.add("bf_floor_3x3", (3, 3), 1.0, ["bf_floor"], bf.flat(threshing_floor, 4106))
    land("heap_1x1", (1, 1), ["bf_heap"], land_heap)
    land("heaps_2x2", (2, 2), ["bf_land"], land_heaps)
    land("cairn_2x2", (2, 2), ["bf_land"], land_cairn)
    land("ridge_3x1", (3, 1), ["bf_outcrop"], land_ridge)
    land("outcrop_2x2", (2, 2), ["bf_outcrop"], land_outcrop)
    land("crag_2x2", (2, 2), ["bf_outcrop"], land_outcrop_long)
    land("balk_2x1", (2, 1), ["bf_land"], land_balk)
    land("claypit_2x2", (2, 2), ["bf_land"], land_claypit)
    land("reservoir_3x3", (3, 3), ["bf_land"], land_reservoir)
    land("gullyhead_2x2", (2, 2), ["bf_land"], land_gullyhead)
    land("knoll_3x3", (3, 3), ["bf_land"], land_knoll)
    land("drift_2x1", (2, 1), ["bf_land"], land_drift)
    land("blowout_2x2", (2, 2), ["bf_land"], land_blowout)
    land("barrow_2x2", (2, 2), ["bf_land"], land_barrow)
    land("steps_2x2", (2, 2), ["bf_land"], land_steps)
