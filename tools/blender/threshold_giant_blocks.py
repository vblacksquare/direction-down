"""The great things of the Threshold (threshold_blocks.py): each stands once, out over the void, where nobody can
reach it. All of them are drawn only (`_decor`), in forms that read from a hundred metres and more. Origin: where the
station's plan sets them; +z is the face that is looked at.
"""

import math

import numpy as np

import level_blocks as lb
import threshold_kit_blocks as kit

TAU = math.tau


def great_ring(p, rng):
    """The broken ring: what the station was built round, standing on edge, a third of it gone."""
    m = p.decor
    r = 56.0
    n = 42
    for k in range(n):
        if k in (5, 6, 7, 8, 9, 10, 16, 31):
            continue
        a0, a1 = TAU * k / n + 0.004, TAU * (k + 1) / n - 0.004
        push = rng.uniform(-0.7, 0.7)
        for r0, r1, half, mat in ((r - 4.5, r + 3.5, 3.4, "th_stone"), (r + 3.5, r + 5.6, 2.2, "th_dark"),
                                  (r - 5.6, r - 4.5, 4.0, "th_pale")):
            rings = [[(q * math.cos(a), q * math.sin(a), z + push) for q, a in ((r0, a0), (r1, a0), (r1, a1), (r0, a1))]
                     for z in (-half, half)]
            lb.add_solid(m, lb.prism(rings), mat, rng, rng.uniform(0.85, 1.12))
        if k % 6 == 2:  # a great boss on the face, and a slit where something still burns
            a = (a0 + a1) / 2
            c, s = math.cos(a), math.sin(a)
            kit.stone(m, rng, r * c - 2.2, r * c + 2.2, r * s - 2.2, r * s + 2.2, 3.4, 5.2, "th_dark", bevel=0.8)
            kit.stone(m, rng, r * c - 0.5, r * c + 0.5, r * s - 1.5, r * s + 1.5, 5.1, 5.5, "th_slit", bevel=0.2,
                      chips=0)
    for a, length in ((2.4, 30.0), (4.3, 18.0), (5.5, 44.0), (0.4, 22.0)):
        x, y = (r - 5.0) * math.cos(a), (r - 5.0) * math.sin(a)
        kit.chain(m, (x, y, 0.0), (x + rng.uniform(-3, 3), y - length, -length * 0.35), 4.2, rng=rng, sides=5,
                  torn=True)
    for k in range(14):  # what broke off it, drifting by
        a = rng.uniform(0.6, 1.8)
        d = r + rng.uniform(-10, 16)
        s = rng.uniform(1.2, 4.0)
        x, y, z = d * math.cos(a), d * math.sin(a), rng.uniform(-9, 9)
        kit.stone(m, rng, x - s, x + s, y - s * 0.7, y + s * 0.7, z - s * 0.6, z + s * 0.6, "th_stone", bevel=s * 0.2,
                  chips=4, yaw=rng.uniform(0, TAU))


def great_guard(p, rng):
    """A guard as tall as a mountain, on a pier that hangs into nothing, the great chain run through their hands."""
    m = p.decor
    hand = kit.figure(m, rng, 0.0, 0.0, 0.0, 62.0)
    for y0, y1, half, mat in ((-5.0, 0.0, 16.0, "th_pale"), (-14.0, -5.0, 13.0, "th_stone"),
                              (-26.0, -14.0, 9.0, "th_dark"), (-42.0, -26.0, 5.5, "th_stone"),
                              (-58.0, -42.0, 2.6, "th_dark")):
        kit.stone(m, rng, -half, half, y0, y1, -half * 0.85, half * 0.85, mat, bevel=1.4, chips=5)
    kit.chain(m, hand, (-46.0, -30.0, 22.0), 6.5, sag=9.0, rng=rng, torn=True)
    kit.chain(m, hand, (30.0, -46.0, -12.0), 6.5, sag=4.0, rng=rng, torn=True)
    for x, z in ((-15.0, 12.0), (14.0, 13.0), (15.5, -11.0)):
        kit.drum(m, rng, x, z, 0.0, rng.uniform(5.0, 13.0), 1.9, 9, "th_stone", flute=0.14, bevel=0.5)


def great_spire(p, rng):
    """A tower of the station torn from its root: it hangs a little aslant, its windows dark but for a few."""
    m = p.decor
    y = -30.0
    half = 8.0
    lean = 0.05
    for k in range(7):
        h = rng.uniform(10.0, 15.0)
        x = (y + 30.0) * lean
        kit.stone(m, rng, x - half, x + half, y, y + h, -half, half, "th_stone" if k % 2 == 0 else "th_dark",
                  bevel=1.0, chips=4, taper=0.08)
        kit.stone(m, rng, x - half * 1.16, x + half * 1.16, y + h - 0.6, y + h + 0.9, -half * 1.16, half * 1.16,
                  "th_pale", bevel=0.6, chips=3)
        for side in (-1.0, 1.0):
            for dx in (-0.45, 0.45):
                lit = rng.uniform() < 0.14
                kit.stone(m, rng, x + dx * half - 0.55, x + dx * half + 0.55, y + h * 0.25, y + h * 0.75,
                          side * half * 0.93 - 0.45, side * half * 0.93 + 0.45, "th_slit" if lit else "th_void",
                          bevel=0.2, chips=0)
        y += h + 0.9
        half *= 0.84
    x = (y + 30.0) * lean
    for dx, dz, h in ((-1.0, -0.8, 14.0), (0.8, 0.9, 7.0), (1.1, -1.0, 10.0)):  # the broken crown
        lb.sweep(m, [(x + dx * half * 0.6, y - 1.0, dz * half * 0.6), (x + dx * half * 0.9, y + h, dz * half * 0.5)],
                 [half * 0.32, 0.3], 5, "th_stone", rng=rng)
    for k in range(5):  # and the torn root
        a = TAU * k / 5
        lb.sweep(m, [(5.0 * math.cos(a), -29.0, 5.0 * math.sin(a)),
                     (9.0 * math.cos(a), -40.0 - rng.uniform(0, 12), 9.0 * math.sin(a))], [1.6, 0.2], 5, "th_metal",
                 rng=rng)


def great_chain(p, rng):
    """The chain that holds: links the size of houses, rising out of the dark below and leaning away north."""
    m = p.decor
    pts = []
    for k in range(17):
        t = k / 16.0
        pts.append(np.array((14.0 * math.sin(t * 2.2), -46.0 + 180.0 * t, -26.0 * t * t)))
    step = 0
    for a, b in zip(pts[:-1], pts[1:]):
        mid = (a + b) / 2
        long = float(np.linalg.norm(b - a)) * 1.42
        kit.link(m, tuple(mid), long, long * 0.6, long * 0.17, yaw=(step % 2) * math.pi / 2 + 0.3, rng=rng, sides=8,
                 broken=0.22 if step == 9 else 0.0)
        step += 1
    # And on to what it holds: no end of it can be seen.
    kit.tether(m, tuple(pts[-1]), 1100.0, 15.0, rng, sides=6, climb=tuple(pts[-1] - pts[-2]), away=(0.0, 0.18, -1.0),
               bend=240.0)
    kit.stone(m, rng, -9.0, 9.0, -60.0, -48.0, -9.0, 9.0, "th_dark", bevel=2.0, chips=5)


def great_wreck(p, rng):
    """A whole district of the station that broke away: floor, columns, the shell of a dome, its belly torn."""
    m = p.decor
    for x, z, w, d in ((0.0, 0.0, 34.0, 24.0), (-15.0, 8.0, 16.0, 14.0), (16.0, -6.0, 14.0, 16.0),
                       (8.0, 12.0, 18.0, 10.0)):
        kit.stone(m, rng, x - w / 2, x + w / 2, -3.0, rng.uniform(-0.3, 0.3), z - d / 2, z + d / 2, "th_stone",
                  bevel=0.9, chips=6, yaw=rng.uniform(-0.2, 0.2))
    for _ in range(26):
        x, z = rng.uniform(-18, 18), rng.uniform(-12, 12)
        s = rng.uniform(1.5, 4.5)
        kit.stone(m, rng, x - s, x + s, -3.0 - rng.uniform(3, 11) * (1.0 - abs(x) / 30.0), -2.4, z - s * 0.7,
                  z + s * 0.7, "th_dark", bevel=0.5, chips=4, yaw=rng.uniform(0, 1.5), taper=0.0)
    for k in range(7):
        x = -14.0 + 4.6 * k
        kit.drum(m, rng, x, -9.0, 0.0, rng.uniform(4.0, 13.0), 1.2, 9, "th_stone", flute=0.14, bevel=0.3)
    for k in range(9):  # half a dome
        a = math.pi * 0.15 + math.pi * 0.85 * k / 8
        pts = [(8.0 * math.cos(a) * math.cos(t), 8.5 * math.sin(t), 3.0 + 8.0 * math.sin(a) * math.cos(t))
               for t in np.linspace(0.0, 1.25 if k % 3 else 0.8, 7)]
        lb.sweep(m, pts, [0.8] * 7, 5, "th_pale", rng=rng)
    for k in range(6):
        x = -12.0 + 5.0 * k
        lb.sweep(m, [(x, -4.0, 0.0), (x + rng.uniform(-4, 4), -16.0 - rng.uniform(0, 10), rng.uniform(-5, 5))],
                 [0.8, 0.1], 5, "th_metal", rng=rng)


def great_gate(p, rng):
    """Two pylons far out to the north with the stumps of the arch that joined them: the way to what is held."""
    m = p.decor
    for s in (-1.0, 1.0):
        x = s * 62.0
        y = -50.0
        half = 9.5
        for k, h in enumerate((30.0, 26.0, 22.0, 18.0 if s < 0 else 10.0)):
            kit.stone(m, rng, x - half, x + half, y, y + h, -half * 0.8, half * 0.8,
                      "th_dark" if k % 2 else "th_stone", bevel=1.2, chips=5, taper=0.14)
            kit.stone(m, rng, x - half, x + half, y + h - 1.0, y + h + 1.2, -half * 0.9, half * 0.9, "th_pale",
                      bevel=0.7, chips=3)
            kit.stone(m, rng, x - 0.7, x + 0.7, y + h * 0.2, y + h * 0.8, half * 0.72, half * 0.86, "th_slit",
                      bevel=0.3, chips=0)
            y += h + 1.0
            half *= 0.8
        top = y - 8.0
        for k in range(4 if s < 0 else 3):  # what is left of the arch, reaching for its other half
            a0 = k * 0.14
            pts = [(x - s * 52.0 * math.sin(a), top - 8.0 + 34.0 * (1 - math.cos(a)) * 1.6, 0.0)
                   for a in (a0, a0 + 0.14)]
            d = 5.0 - k * 0.6
            kit.stone(m, rng, min(pts[0][0], pts[1][0]) - 1.0, max(pts[0][0], pts[1][0]) + 1.0, pts[0][1],
                      pts[1][1] + d, -d * 0.6, d * 0.6, "th_stone", bevel=0.9, chips=4)


GIANTS = [
    ("giant_ring", great_ring),
    ("giant_guard", great_guard),
    ("giant_spire", great_spire),
    ("giant_chain", great_chain),
    ("giant_wreck", great_wreck),
    ("giant_gate", great_gate),
]
