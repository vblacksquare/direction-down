"""Bare trees for the planets whose trees are dead, made of the tree kit's wood (tree_kit.py): a trunk wound of
strands that grip the ground, crooked boughs with elbows, forked twigs and broken ends.

The kit's `braid` is built for great living trunks; these are small enough to be placed by the dozen, so the number of
rings and sides is given by the caller: one ring a control point.
"""

import math

import numpy as np

import tree_kit as tk

# One ring a control point: tube() splits a span only where it is longer than this.
PLAIN = 1e9


def _v(p):
    return np.array(p, float)


def trunk(m, pts, radii, seed, mat=tk.BARK, sides=7, strands=3, turn=2.2, foot=2.1, strand=0.5, depth=0.24,
          shade=1.0, cap1="point", face=None):
    """A trunk along `pts` with `radii`: a core and `strands` wound `turn` radians round it, each out of the ground
    as a root `foot` trunk radii away. `face` (radians) leaves the side turned there without a strand, so the dark
    core shows as a split. Returns the core's spine and radii."""
    rng = np.random.RandomState(seed)
    pts = [_v(p) for p in pts]
    n = len(pts)
    spine, rad = tk.tube(m, pts, [r * (0.86 if strands else 1.0) for r in radii], seed, sides, mat, depth,
                         twist=turn / 6.0, shade=shade * (0.8 if strands else 1.0), cap0=None, cap1=cap1, step=PLAIN)
    start = rng.uniform(0, 2 * math.pi) if face is None else face + math.pi / max(strands, 1)
    for k in range(strands):
        a = start + 2 * math.pi * k / strands + rng.uniform(-0.2, 0.2)
        tw = turn * rng.uniform(0.75, 1.2) * (1.0 if face is None else 0.25)
        far = radii[0] * foot * rng.uniform(0.85, 1.15)
        line = [pts[0] + _v((math.cos(a - 0.35) * far, -0.16, math.sin(a - 0.35) * far))]
        thick = [radii[0] * strand * 0.3]
        for i in range(n - 1):
            p, r = pts[i], radii[i]
            if i == 0:
                p = p + (pts[1] - p) * 0.16
                r = radii[0] * 1.05
            ang = a + tw * i / (n - 1)
            line.append(p + _v((math.cos(ang), 0.0, math.sin(ang))) * r * 0.66)
            thick.append(r * strand * rng.uniform(0.85, 1.15))
        tk.tube(m, line, thick, seed + 17 * (k + 1), max(sides - 2, 4), mat, depth * 0.7, twist=0.5, shade=shade,
                cap0="point", cap1="point", step=PLAIN)
    return spine, rad


def elbows(a, b, seed, kink=0.14, rise=0.08, points=4):
    """A line from a to b that turns sharply this way and that: the grown-and-broken run of an old bough."""
    rng = np.random.RandomState(seed)
    a, b = _v(a), _v(b)
    long = float(np.linalg.norm(b - a))
    way = (b - a) / max(long, 1e-9)
    side = np.cross(way, (0.0, 1.0, 0.0))
    side = side / max(float(np.linalg.norm(side)), 1e-9)
    up = np.cross(side, way)
    out = [a]
    turn = 1.0 if rng.uniform() < 0.5 else -1.0
    for i in range(1, points - 1):
        t = i / (points - 1)
        p = a + (b - a) * t
        p = p + side * long * kink * turn * rng.uniform(0.35, 1.0)
        p = p + up * long * (kink * rng.uniform(-0.9, 0.9) * turn + rise * math.sin(math.pi * t))
        out.append(p)
        turn = -turn
    out.append(b)
    return out


def limb(m, a, b, r0, seed, mat=tk.BARK, r1=None, sides=6, points=4, twigs=0, reach=0.38, up=0.45, kink=0.12,
         rise=0.06, broken=False, collar=1.35, depth=0.2, shade=1.0, stubs=0):
    """A bough from `a` (inside the wood it leaves) to `b`, its foot swollen; `twigs` side branches, each forked,
    and `stubs` short snapped ones. Returns its spine and radii."""
    rng = np.random.RandomState(seed)
    r1 = (r0 * (0.5 if broken else 0.14)) if r1 is None else r1
    pts = elbows(a, b, seed, kink, rise, points)
    radii = [r0 * (r1 / r0) ** ((i / (points - 1)) ** 1.3) for i in range(points)]
    radii[0] = r0 * collar
    spine, rad = tk.tube(m, pts, radii, seed, sides, mat, depth, twist=0.4, shade=shade, cap0=None,
                         cap1="broken" if broken else "point", step=PLAIN, shade0=0.75)
    long = float(np.linalg.norm(_v(b) - _v(a)))
    for k in range(twigs + stubs):
        stub = k >= twigs
        t = 0.34 + 0.55 * (k + rng.uniform(0.1, 0.9)) / (twigs + stubs)
        at, d = tk.along(spine, t)
        r = tk.radius_at(rad, t)
        side = np.cross(d, (0.0, 1.0, 0.0))
        side = side / max(float(np.linalg.norm(side)), 1e-9) * (1.0 if (k + seed) % 2 else -1.0)
        way = side * 0.85 + d * 0.5 + _v((rng.uniform(-0.2, 0.2), up + rng.uniform(-0.35, 0.3), rng.uniform(-0.2, 0.2)))
        way = way / np.linalg.norm(way)
        if stub:
            tk.tube(m, [at, at + way * max(r * 2.6, 0.18)], [r * 0.6, r * 0.34], seed + 40 + k, 4, mat, 0.14,
                    shade=shade, cap0=None, cap1="broken", step=PLAIN)
            continue
        tip = at + way * long * reach * rng.uniform(0.75, 1.15)
        s2, r2 = tk.tube(m, elbows(at, tip, seed + 7 + k, kink * 1.4, rise, 3), [r * 0.72, r * 0.4, r * 0.09],
                         seed + 7 + k, max(sides - 2, 4), mat, depth * 0.7, shade=shade, cap0=None, step=PLAIN)
        fork_at = s2[1]
        d2 = s2[1] - s2[0]
        d2 = d2 / max(float(np.linalg.norm(d2)), 1e-9)
        fork = fork_at + (d2 * 0.55 - side * 0.35 + _v((0.0, 0.75, 0.0))) * long * reach * 0.42
        tk.tube(m, [fork_at, (fork_at + fork) / 2 + side * long * 0.03, fork], [r * 0.34, r * 0.2, r * 0.05],
                seed + 70 + k, 4, mat, 0.1, shade=shade, cap0=None, step=PLAIN)
    return spine, rad


def root(m, cx, cz, angle, start, far, thick, seed, mat=tk.BARK, sides=5, shade=1.0):
    """A root that leaves the foot of a trunk, bends over the ground and dives into it."""
    rng = np.random.RandomState(seed)
    turn = rng.uniform(-0.4, 0.4)

    def at(r, a, y):
        return (cx + math.cos(a) * r, y, cz + math.sin(a) * r)

    tk.tube(m, [at(start * 0.6, angle, thick * 2.0), at(start * 1.25, angle + turn * 0.2, thick * 0.75),
                at(far * 0.65, angle + turn * 0.7, thick * 0.45), at(far, angle + turn, -thick * 0.7)],
            [thick * 0.8, thick, thick * 0.6, thick * 0.12], seed, sides, mat, 0.18, twist=0.6, shade=shade,
            cap0="point", cap1="point", step=PLAIN)
