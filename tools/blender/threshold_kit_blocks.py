"""The shapes the Threshold is built of (threshold_blocks.py): cut and worn stone, old dark metal, chains, arches and
the faceless guards of the ancients. Every helper adds to a level_blocks.Mesh; `Mass` puts a collision box round what
was added to a piece's solid mesh, so that a model never sticks out of what it stands in.

Axes are the game's: x right, y up, z towards the piece's front.
"""

import math

import numpy as np

import level_blocks as lb

TAU = math.tau


class Mass:
    """`with Mass(props):` - everything added to props.solid inside it gets one collision box round it."""

    def __init__(self, p, walkable=True):
        self.p, self.walkable = p, walkable

    def __enter__(self):
        self.start = len(self.p.solid.v)
        return self.p.solid

    def __exit__(self, *_):
        pts = np.array(self.p.solid.v[self.start:])
        if not len(pts):
            return
        lo, hi = pts.min(axis=0), pts.max(axis=0)
        half_x, half_z = self.p.half
        lo[0], hi[0] = max(lo[0], -half_x), min(hi[0], half_x)
        lo[2], hi[2] = max(lo[2], -half_z), min(hi[2], half_z)
        box = [(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2,
               hi[0] - lo[0], hi[1] - lo[1], hi[2] - lo[2]]
        box = [round(float(v), 3) for v in box]
        if not self.walkable:
            box.append(False)
        self.p.boxes.append(box)


def turn(x, z, yaw):
    c, s = math.cos(yaw), math.sin(yaw)
    return (x * c + z * s, -x * s + z * c)


def stone(m, rng, x0, x1, y0, y1, z0, z1, mat="th_stone", bevel=0.12, chips=1, tint=1.0, yaw=0.0, lean=(0.0, 0.0),
          taper=0.0):
    """A cut block: bevelled edges, a corner or two knocked off. `yaw` turns it about its own middle, `lean` shifts
    its top, `taper` draws its top in."""
    cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
    hx, hz = (x1 - x0) / 2, (z1 - z0) / 2
    b = min(bevel, hx * 0.4, hz * 0.4, (y1 - y0) * 0.3)

    def ring(y, inset):
        t = (y - y0) / max(y1 - y0, 1e-6)
        a, c = hx * (1.0 - taper * t) - inset, hz * (1.0 - taper * t) - inset
        cut = b * 1.2
        pts = [(-a + cut, -c), (a - cut, -c), (a, -c + cut), (a, c - cut), (a - cut, c), (-a + cut, c), (-a, c - cut),
               (-a, -c + cut)]
        out = []
        for px, pz in pts:
            qx, qz = turn(px, pz, yaw)
            out.append((cx + qx + lean[0] * t, y, cz + qz + lean[1] * t))
        return out

    faces = lb.prism([ring(y0, b), ring(y0 + b, 0.0), ring(y1 - b, 0.0), ring(y1, b)])
    if chips:
        faces = lb.chip(faces, rng, min(hx, hz, (y1 - y0) / 2) * 0.55, chips, up=0.7)
    lb.add_solid(m, faces, mat, rng, tint * rng.uniform(0.92, 1.08))


def courses(m, rng, x0, x1, y0, y1, z0, z1, mat="th_stone", run=2.4, rise=1.1, gap=0.05, jut=0.07, skip=None,
            tint=1.0):
    """A wall of cut stone laid in courses along x, every stone its own: `skip(x, y)` true leaves one out."""
    rows = max(1, int(round((y1 - y0) / rise)))
    h = (y1 - y0) / rows
    for r in range(rows):
        x = x0
        shift = (r % 2) * run * 0.5 + rng.uniform(-0.2, 0.2)
        first = True
        while x < x1 - 0.05:
            w = run * rng.uniform(0.75, 1.25)
            if first and shift > 0.3:
                w = shift
            first = False
            if x1 - (x + w) < run * 0.35:
                w = x1 - x
            y = y0 + r * h
            if skip is None or not skip(x + w / 2, y + h / 2):
                push = rng.uniform(-jut, jut)
                stone(m, rng, x + gap / 2, x + w - gap / 2, y, y + h - gap, z0 + jut + push, z1 - jut + push, mat,
                      bevel=0.09, chips=1 if rng.uniform() < 0.35 else 0, tint=tint)
            x += w


def ring_pts(cx, y, cz, rx, rz, sides, yaw=0.0, wobble=None):
    out = []
    for k in range(sides):
        a = yaw + TAU * k / sides
        w = 1.0 if wobble is None else wobble[k]
        out.append((cx + rx * w * math.cos(a), y, cz + rz * w * math.sin(a)))
    return out


def drum(m, rng, cx, cz, y0, y1, r, sides=10, mat="th_stone", flute=0.1, bevel=0.1, tint=1.0, taper=0.0,
         lean=(0.0, 0.0)):
    """A fluted drum of a column: every other corner drawn in."""
    wob = [1.0 if k % 2 == 0 else 1.0 - flute for k in range(sides * 2)]
    rings = []
    for y, k in ((y0, 0.92), (y0 + bevel, 1.0), (y1 - bevel, 1.0 - taper), (y1, 0.92 - taper)):
        t = (y - y0) / max(y1 - y0, 1e-6)
        rings.append(ring_pts(cx + lean[0] * t, y, cz + lean[1] * t, r * k, r * k, sides * 2, wobble=wob))
    lb.loft(m, rings, mat, rng, tint * rng.uniform(0.93, 1.07), bottom=True)


def link(m, centre, long, wide, thick, axis="y", yaw=0.0, mat="th_metal", sides=6, rng=None, tint=1.0, broken=0.0):
    """One link of a chain: a stadium of thick metal, its long axis upright ("y") or lying ("x"), turned by `yaw`
    about the upright. `broken` leaves a share of it out."""
    r = wide / 2
    half = max(long / 2 - r, 0.0)
    pts = []
    for k in range(7):
        a = math.pi * k / 6
        pts.append((r * math.cos(a), half + r * math.sin(a)))
    for k in range(7):
        a = math.pi + math.pi * k / 6
        pts.append((r * math.cos(a), -half + r * math.sin(a)))
    if broken > 0.0:
        pts = pts[: max(3, int(len(pts) * (1.0 - broken)))]
    out = []
    for u, v in pts:
        if axis == "y":
            x, y, z = u, v, 0.0
        else:  # lying: the long axis along x, flat
            x, y, z = v, 0.0, u
        x, z = turn(x, z, yaw)
        out.append((centre[0] + x, centre[1] + y, centre[2] + z))
    lb.sweep(m, out, [thick / 2] * len(out), sides, mat, closed=broken <= 0.0, rng=rng, tint=tint)


def chain(m, a, b, size, mat="th_metal", rng=None, sag=0.0, missing=(), sides=5, torn=False):
    """A chain from a to b of links `size` long, every other one turned a quarter. `torn`: its end hangs free, the
    last link bent open and drawn after the hole (north is -z)."""
    a, b = np.array(a, float), np.array(b, float)
    length = float(np.linalg.norm(b - a))
    n = max(2, int(round(length / (size * 0.72))))
    pts = []
    for i in range(n + 1):
        t = i / n
        p = a + (b - a) * t
        p[1] -= sag * 4.0 * t * (1.0 - t)
        pts.append(p)
    for i in range(n):
        if i in missing:
            continue
        p, q = pts[i], pts[i + 1]
        mid = (p + q) / 2
        d = (q - p) / max(float(np.linalg.norm(q - p)), 1e-6)
        side = np.cross(d, (0.0, 0.0, 1.0) if abs(d[2]) < 0.9 else (1.0, 0.0, 0.0))
        side /= np.linalg.norm(side)
        other = np.cross(d, side)
        across = side if i % 2 == 0 else other
        half = max(size / 2 - size * 0.3, 0.0)
        r = size * 0.3
        loop = []
        for k in range(5):
            ang = math.pi * k / 4
            loop.append(mid + d * (half + r * math.sin(ang)) + across * (r * math.cos(ang)))
        for k in range(5):
            ang = math.pi + math.pi * k / 4
            loop.append(mid + d * (-half + r * math.sin(ang)) + across * (r * math.cos(ang)))
        if torn and i == n - 1:
            # Open where it gave way, and pulled aside.
            loop = [v + np.array((0.0, 0.0, -size * 0.7)) * max(0.0, float(np.dot(v - p, d)) / size) for v in loop[2:9]]
            lb.sweep(m, loop, [size * 0.09] * len(loop), sides, mat, closed=False, rng=rng)
            continue
        lb.sweep(m, loop, [size * 0.09] * len(loop), sides, mat, closed=True, rng=rng)


def tether(m, start, long, size, rng, sides=5, climb=(0.0, 0.76, -0.65), away=(0.0, 0.27, -1.0), bend=120.0,
           mat="th_far"):
    """A great chain that goes to the hole: it leaves `start` steeply, turns north over `bend` metres and runs on
    until it is lost against the disk. `long` metres of links `size` long at first, and longer the farther they are,
    so that it stays a chain to the eye."""
    p = np.array(start, float)
    a, b = np.array(climb, float), np.array(away, float)
    a /= np.linalg.norm(a)
    b /= np.linalg.norm(b)
    first = size
    gone, i = 0.0, 0
    while gone < long:
        size = first * (1.0 + max(0.0, gone - 180.0) / 420.0)
        step = size * 0.72
        t = min(gone / bend, 1.0)
        t = t * t * (3.0 - 2.0 * t)
        d = a * (1.0 - t) + b * t
        d /= np.linalg.norm(d)
        q = p + d * step
        mid = (p + q) / 2
        side = np.cross(d, (1.0, 0.0, 0.0))
        side /= np.linalg.norm(side)
        across = side if i % 2 == 0 else np.cross(d, side)
        half = max(size / 2 - size * 0.3, 0.0)
        r = size * 0.3
        loop = []
        for end, turn_by in ((1.0, 0.0), (-1.0, math.pi)):
            for k in range(5):
                ang = turn_by + math.pi * k / 4
                loop.append(mid + d * (end * half + r * math.sin(ang)) + across * (r * math.cos(ang)))
        lb.sweep(m, loop, [size * 0.09] * len(loop), sides, mat, closed=True, rng=rng)
        p = q
        gone += step
        i += 1


def arc(cx, cy, z, r, a0, a1, n):
    """Points of an arc in the x-y plane at depth z, angles in degrees from +x towards up."""
    out = []
    for k in range(n + 1):
        a = math.radians(a0 + (a1 - a0) * k / n)
        out.append((cx + r * math.cos(a), cy + r * math.sin(a), z))
    return out


def voussoirs(m, rng, cx, cy, r0, r1, z0, z1, a0, a1, n, mat="th_stone", gap=0.04, skip=(), tint=1.0):
    """An arch of wedge stones round (cx, cy), from a0 to a1 degrees."""
    for k in range(n):
        if k in skip:
            continue
        lo = math.radians(a0 + (a1 - a0) * k / n + gap * 20)
        hi = math.radians(a0 + (a1 - a0) * (k + 1) / n - gap * 20)
        push = rng.uniform(-0.06, 0.06)
        rings = []
        for z in (z0 + push, z1 + push):
            rings.append([(cx + r * math.cos(a), cy + r * math.sin(a), z)
                          for r, a in ((r0, lo), (r1, lo), (r1, hi), (r0, hi))])
        lb.add_solid(m, lb.prism(rings), mat, rng, tint * rng.uniform(0.9, 1.08))


def figure(m, rng, cx, cz, base, height, yaw=0.0, mat="th_stone", kneel=False, hood=True, lean=0.0, headless=False):
    """One of the guards: a robed figure with a deep hood and no face, `height` tall from `base`. Kneeling, the robe
    spreads and the head is bowed."""
    s = height
    wob = [rng.uniform(0.9, 1.1) for _ in range(14)]

    def place(x, y, z):
        qx, qz = turn(x, z, yaw)
        return (cx + qx, base + y, cz + qz)

    def body(profile):
        rings = []
        for y, rx, rz, fwd in profile:
            ring = []
            for k in range(14):
                a = TAU * k / 14
                fold = wob[k] * (1.0 - 0.07 * (k % 2) * max(0.0, 1.0 - y / 0.55))
                ring.append(place(rx * s * fold * math.cos(a), y * s, (rz * fold * math.sin(a) + fwd) * s))
            rings.append(ring)
        lb.loft(m, rings, mat, rng, bottom=True)

    if kneel:
        body([(0.0, 0.3, 0.34, 0.03), (0.07, 0.28, 0.32, 0.03), (0.2, 0.19, 0.24, 0.0), (0.34, 0.14, 0.14, -0.02),
              (0.46, 0.17, 0.14, 0.0), (0.55, 0.2, 0.13, 0.03), (0.6, 0.11, 0.1, 0.07)])
        neck, head_y, fwd = 0.6, 0.66, 0.13
        shoulder = 0.54
    else:
        body([(0.0, 0.2, 0.19, 0.0), (0.05, 0.18, 0.17, 0.0), (0.32, 0.12, 0.12, 0.0), (0.52, 0.11, 0.1, lean * 0.3),
              (0.66, 0.155, 0.11, lean * 0.6), (0.74, 0.175, 0.11, lean), (0.79, 0.08, 0.08, lean)])
        neck, head_y, fwd = 0.78, 0.855, lean + 0.03
        shoulder = 0.73
    if not headless:
        if hood:
            rings = []
            # A cowl that lies on the shoulders and rises to a point, hanging back.
            for y, r, deep in ((neck - 0.05, 0.15, -0.02), (neck + 0.01, 0.1, 0.0), (head_y - 0.02, 0.108, 0.012),
                               (head_y + 0.05, 0.092, 0.018), (head_y + 0.11, 0.055, -0.005),
                               (head_y + 0.17, 0.008, -0.05)):
                rings.append([place(r * s * math.cos(TAU * k / 10), y * s, (fwd + deep + r * math.sin(TAU * k / 10)) * s)
                              for k in range(10)])
            lb.loft(m, rings, mat, rng, bottom=True, tint=1.04)
        # The face that is not there: a dark hollow in the hood.
        rings = []
        for depth, r in ((0.08, 0.052), (0.104, 0.04)):
            rings.append([place(r * s * math.cos(TAU * k / 8), (head_y - 0.005 + r * 1.3 * math.sin(TAU * k / 8)) * s,
                                (fwd + depth) * s) for k in range(8)])
        lb.add_solid(m, lb.prism(rings), "th_void", rng)
    # A cloak that falls from the shoulders to the ground behind: one great shape, seen before any limb.
    back = [(0.0, 0.29, 0.1, -0.16), (0.16, 0.22, 0.075, -0.14), (shoulder - 0.2, 0.19, 0.07, fwd * 0.4 - 0.1),
            (shoulder - 0.02, 0.22, 0.085, fwd - 0.07), (shoulder + 0.05, 0.13, 0.07, fwd - 0.04)]
    body(back)
    # Arms: from the shoulders forward to the hands held together before them.
    hand = (0.0, shoulder - (0.22 if kneel else 0.2), fwd + (0.2 if kneel else 0.14))
    for side in (-1.0, 1.0):
        pts = [place(side * 0.15 * s, shoulder * s, fwd * 0.5 * s),
               place(side * 0.19 * s, (shoulder - 0.15) * s, (fwd * 0.6 + 0.02) * s),
               place(side * 0.05 * s, hand[1] * s, hand[2] * s)]
        lb.sweep(m, pts, [0.055 * s, 0.06 * s, 0.035 * s], 7, mat, rng=rng)
    return place(*[hand[0] * s, hand[1] * s, hand[2] * s])


def rubble(m, rng, cx, cz, count, spread, size, mat="th_stone", y=0.0):
    """Broken stones lying about."""
    for _ in range(count):
        a, d = rng.uniform(0, TAU), spread * math.sqrt(rng.uniform())
        s = size * rng.uniform(0.35, 1.0)
        x, z = cx + d * math.cos(a), cz + d * math.sin(a)
        stone(m, rng, x - s * 0.5, x + s * 0.5, y - s * 0.12, y + s * rng.uniform(0.25, 0.6), z - s * 0.38,
              z + s * 0.38, mat, bevel=s * 0.12, chips=2, yaw=rng.uniform(0, TAU))


def ember(m, rng, cx, cz, y, r):
    """A little warm light left in a bowl."""
    for _ in range(5):
        a, d = rng.uniform(0, TAU), r * 0.6 * math.sqrt(rng.uniform())
        lb.icosphere(m, (cx + d * math.cos(a), y, cz + d * math.sin(a)), r * rng.uniform(0.18, 0.34), "th_ember", rng,
                     squash=0.6, jitter=0.25)
