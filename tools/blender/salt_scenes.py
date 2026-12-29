"""The composed scenes, the giants that stand once in a world and the far shapes of the Salt Waste, for
salt_blocks.py: what stood on the bottom of a sea and stands in the air now.
"""

import math

import numpy as np

import level_blocks as lb
import stone as st

S = None  # salt_blocks, set by register()


def flat(f):
    return np.zeros_like(f.X)


def scaled(build, k):
    """A piece built as it was, `k` times as large."""
    def out(f, p):
        h = build(f, p)
        for m in (p.solid, p.aerial, p.decor):
            m.v = [(x * k, y * k, z * k) for x, y, z in m.v]
        p.boxes = [[round(c * k, 3) for c in box] for box in p.boxes]
        return h
    return out


def turn(x, z, yaw):
    ca, sa = math.cos(yaw), math.sin(yaw)
    return x * ca - z * sa, x * sa + z * ca


def lathe(m, x, y, z, profile, seed, mat="native_stone", sides=10, lean=0.0, way=0.0, tint=1.0, open_top=False):
    """A thing turned on a wheel: `profile` of (height, radius), leaned by `lean` towards `way`."""
    own = np.random.RandomState(seed)
    cl, sl = math.cos(lean), math.sin(lean)
    cw, sw = math.cos(way), math.sin(way)
    rings = []
    for high, radius in profile:
        ring = []
        for i in range(sides):
            a = 2 * math.pi * i / sides
            u, v, w = radius * math.cos(a), high, radius * math.sin(a)
            u, v = u * cl + v * sl, -u * sl + v * cl
            ring.append((x + u * cw - w * sw, y + v, z + u * sw + w * cw))
        rings.append(ring)
    lb.loft(m, rings, mat, own, tint, cap=not open_top, bottom=False)


def torus(m, centre, a, b, thick, axis_u, axis_v, mat="native_metal", sides=6, seed=1, part=1.0):
    """A closed (or, `part` < 1, broken) ring of half axes a and b in the plane of two unit vectors."""
    own = np.random.RandomState(seed)
    n = max(int(14 * part), 4)
    pts = []
    for i in range(n if part >= 1.0 else n + 1):
        t = 2 * math.pi * part * i / n
        pts.append(tuple(centre[k] + axis_u[k] * a * math.cos(t) + axis_v[k] * b * math.sin(t) for k in range(3)))
    lb.sweep(m, pts, [thick] * len(pts), sides, mat, closed=part >= 1.0, rng=own)


def chain(m, points, long, thick, seed):
    """Links of a great chain lying along a polyline of (x, y, z): one flat, the next on edge."""
    own = np.random.RandomState(seed)
    spots, total = [], 0.0
    for a, b in zip(points, points[1:]):
        length = math.dist(a, b)
        d = tuple((b[k] - a[k]) / length for k in range(3))
        t = 0.0
        while t < length:
            spots.append((tuple(a[k] + d[k] * t for k in range(3)), d))
            t += long * 0.74
        total += length
    for n, (at, d) in enumerate(spots):
        side = (-d[2], 0.0, d[0])
        norm = math.hypot(side[0], side[2]) or 1.0
        side = (side[0] / norm, 0.0, side[2] / norm)
        up = (side[1] * d[2] - side[2] * d[1], side[2] * d[0] - side[0] * d[2], side[0] * d[1] - side[1] * d[0])
        if up[1] < 0:
            up = (-up[0], -up[1], -up[2])
        flat_link = n % 2 == 0
        other = side if flat_link else up
        centre = (at[0], at[1] + (thick if flat_link else long * 0.3) * own.uniform(0.6, 1.0), at[2])
        torus(m, centre, long * 0.5, long * 0.3, thick, d, other, seed=seed * 7 + n)


def block(p, x, z, sx, sz, high, seed, yaw=0.0, mat="native_stone", low=-0.1):
    """A dressed block that can be stood against, its box square to the piece."""
    S.chunk(p.aerial, x, (high + low) / 2, z, sx, high - low, sz, yaw, seed, mat, chips=2)
    a, b = abs(math.cos(yaw)), abs(math.sin(yaw))
    S.core(p, x, z, (sx * a + sz * b) * 0.72, (sx * b + sz * a) * 0.72, low, high * 0.9, mat, inset=0.2)


# ---------------------------------------------------------------------------------------------------------
# Composed scenes
# ---------------------------------------------------------------------------------------------------------

def jar(p, x, z, high, seed, lean=0.0, way=0.0, broken=False):
    own = np.random.RandomState(seed)
    r = high * own.uniform(0.24, 0.3)
    profile = [(-0.4, r * 0.45), (high * 0.14, r * 0.78), (high * 0.42, r), (high * 0.66, r * 0.86), (high * 0.8, r * 0.46),
               (high * 0.9, r * 0.4), (high * 0.94, r * 0.54), (high, r * 0.5)]
    if broken:
        profile = profile[:3] + [(high * 0.5, r * 0.97)]
    lathe(p.aerial, x, 0.0, z, profile, seed, "native_stone", 11, lean, way, own.uniform(1.0, 1.5), open_top=broken)
    if broken:
        for n in range(4):
            a = own.uniform(0, 2 * math.pi)
            S.chunk(p.aerial, x + math.cos(a) * (r + 0.6), 0.1, z + math.sin(a) * (r + 0.6), own.uniform(0.5, 1.0), 0.14,
                    own.uniform(0.4, 0.8), a, seed + n, "native_stone", tilt=own.uniform(-0.5, 0.5), tint=1.3)
    else:
        for side in (-1.0, 1.0):
            torus(p.aerial, (x + side * r * 0.62 + math.sin(lean) * high * 0.77 * math.cos(way), high * 0.77,
                             z + math.sin(lean) * high * 0.77 * math.sin(way)), r * 0.32, high * 0.09, 0.07, (side, 0, 0), (0, 1, 0),
                  "native_stone", 5, seed + 3)


def jars(f, p):
    """A store that was lowered into the sea, or went down with it: great jars in their rows, half of them fallen."""
    own = np.random.RandomState(1301)
    for n, (x, z) in enumerate(((-5.5, -5.0), (-1.8, -5.6), (2.2, -4.6), (-4.8, -0.6), (-0.6, -0.2), (3.8, 0.4), (-3.0, 4.4),
                                (1.6, 4.8), (5.8, 4.0), (6.2, -3.4))):
        high = own.uniform(1.8, 3.4)
        broken = n in (2, 7)
        lean = 1.35 if n == 5 else own.uniform(-0.28, 0.28)
        jar(p, x, z, high, 1302 + n * 11, lean, own.uniform(0, 6.2), broken)
        S.drift(p.aerial, x, z, high * 0.5, high * 0.45, 0.28, 1330 + n)
        if n != 5:
            S.core(p, x, z, high * 0.34, high * 0.34, -0.1, high * (0.4 if broken else 0.75), "native_stone")
    return flat(f)


def anchor(f, p):
    """An anchor as big as a house, one fluke in the salt, its chain run out behind."""
    lean = 0.42
    top = (-1.5 + math.sin(lean) * 8.6, math.cos(lean) * 8.6, -1.0)
    lb.sweep(p.aerial, [(-2.0, -0.4, -1.0), top], [0.62, 0.45], 8, "native_metal")
    torus(p.aerial, (top[0] + 0.45, top[1] + 0.9, -1.0), 1.05, 1.05, 0.24, (0.91, -0.41, 0), (0.41, 0.91, 0), seed=1401)
    lb.sweep(p.aerial, [(top[0] - 1.0, top[1] - 1.5, -4.2), (top[0] - 1.0, top[1] - 1.5, 2.2)], [0.34, 0.34], 7, "native_metal")
    for side in (-1.0, 1.0):
        arm = [(-2.0, 0.2, -1.0), (-2.0 + side * 2.6, 0.5, -1.0), (-2.0 + side * 4.2, 2.1, -1.0), (-2.0 + side * 4.7, 3.9, -1.0)]
        lb.sweep(p.aerial, arm, [0.6, 0.55, 0.42, 0.18], 7, "native_metal")
        lb.sweep(p.aerial, [(-2.0 + side * 4.3, 2.5, -1.0), (-2.0 + side * 3.3, 3.6, -1.0)], [0.34, 0.08], 4, "native_metal")
    chain(p.aerial, [(top[0] + 0.9, top[1] + 0.3, -1.0), (top[0] + 2.2, 0.1, -0.6), (5.6, 0.0, 1.8), (2.4, 0.0, 5.6), (-4.0, 0.0, 7.4)],
          1.7, 0.2, 1402)
    for x, z, sx in ((-2.0, -1.0, 2.0), (-6.0, -1.0, 1.3), (2.0, -1.0, 1.3)):
        S.core(p, x, z, sx, 1.1, -0.1, 1.6, "native_metal")
    S.drift(p.aerial, -2.0, -1.0, 5.6, 2.4, 0.6, 1403)
    S.crusted(p, -2.0, -1.0, 4.4, 1.2, 1404, 14)
    return flat(f)


def stair(f, p):
    """A flight that went up from a quay; the house it served is gone."""
    for n in range(9):
        high = 0.42 * (n + 1)
        p.solid_box(0.0, -5.2 + n * 0.9, 6.0 - n * 0.12, 0.9, -0.1, high, "native_stone", bevel=0.07, tint=1.0 - 0.02 * (n % 3))
    for side in (-1.0, 1.0):
        S.carved_stone(p.aerial, side * 3.7, -5.6, 1.1, 1.1, 2.6 + side * 0.5, 1501 + int(side), faces=600, salt=0.7)
        S.core(p, side * 3.7, -5.6, 0.8, 0.8, -0.1, 1.8, "native_stone")
        for n in range(4):
            x, z = side * 3.25, -3.8 + n * 1.9
            high = 0.42 * ((z + 5.2) / 0.9 + 1)
            if (n + (side > 0)) % 3 == 2:
                S.chunk(p.aerial, side * 4.6, 0.25, z, 0.5, 0.5, 2.0, 0.6 * side, 1510 + n, "native_stone", tilt=0.2)
                continue
            S.chunk(p.aerial, x, high * 0.5 + 0.45, z, 0.45, high + 0.9, 0.45, 0.0, 1520 + n + int(side), "native_stone")
    S.drift(p.aerial, -2.6, -4.0, 2.6, 3.4, 0.6, 1502)
    S.drift(p.aerial, 2.8, 2.6, 2.4, 2.6, 0.8, 1503)
    block(p, 1.6, 6.4, 2.6, 1.6, 0.8, 1504, 0.5)
    block(p, -3.4, 6.8, 1.4, 1.2, 0.6, 1505, -0.7)
    return flat(f)


def gateway(f, p):
    """A door that stands with no wall round it; its lintel has slipped."""
    for side in (-1.0, 1.0):
        high = 6.8 if side < 0 else 5.4
        S.carved_stone(p.aerial, 0.0, side * 3.4, 1.6, 1.5, high, 1601 + int(side), faces=900, broken=side > 0, salt=0.65)
        S.core(p, 0.0, side * 3.4, 1.2, 1.1, -0.1, high * 0.85, "native_stone")
        for n in range(3):
            S.chunk(p.aerial, 0.0, 0.5 - n * 0.14, side * (5.0 + n * 1.5), 1.2, 1.4 - n * 0.4, 1.4, 0.05 * n, 1610 + n + int(side),
                    "native_stone", chips=3)
    S.chunk(p.aerial, 0.0, 6.55, -1.0, 1.5, 1.0, 6.6, 0.0, 1602, "native_stone", tilt=0.17, chips=3)
    S.chunk(p.aerial, 1.9, 0.4, 1.4, 1.3, 0.9, 2.8, 0.7, 1603, "native_stone", tilt=0.1, chips=3)
    S.core(p, 1.9, 1.4, 1.2, 1.4, -0.1, 0.7, "native_stone")
    S.drift(p.aerial, 0.0, -3.4, 2.6, 2.4, 0.5, 1604)
    S.drift(p.aerial, 0.0, 3.4, 2.4, 2.4, 0.4, 1605)
    return flat(f)


def stelae(f, p):
    """Five standing slabs in a line, every one bowed the same way, as if the water leaned on them."""
    own = np.random.RandomState(1701)
    for n, z in enumerate((-11.0, -5.6, -0.4, 5.4, 11.0)):
        high = (3.2, 4.6, 5.8, 4.2, 2.6)[n]
        lean = own.uniform(0.1, 0.22)
        path = [(0.0, -0.4, z), (math.sin(lean) * high * 0.35, high * 0.5, z), (math.sin(lean * 2.4) * high * 0.6, high, z)]
        rings = []
        for (x, y, zz), wide in zip(path, (1.05, 0.9, 0.55)):
            rings.append([(x - 0.3, y, zz - wide), (x + 0.3, y, zz - wide), (x + 0.3, y, zz + wide), (x - 0.3, y, zz + wide)])
        faces = lb.chip(lb.prism(rings[:2]), own, 0.35, 2)
        lb.add_solid(p.aerial, faces, "native_stone", own, 1.15)
        lb.add_solid(p.aerial, lb.chip(lb.prism(rings[1:]), own, 0.6, 2, up=1.0), "native_stone", own, 1.15)
        S.core(p, 0.2, z, 0.55, 1.4, -0.1, high * 0.55, "native_stone")
        S.drift(p.aerial, 0.1, z, 1.3, 1.6, 0.32, 1710 + n)
        S.crusted(p, 0.1, z, 0.6, 1.1, 1720 + n, 5)
    return flat(f)


def ammonite(f, p):
    """The shell of something that coiled, as wide as a house, propped on its rim."""
    pts, radii = [], []
    n = 62
    for i in range(n):
        t = i / (n - 1)
        a = -2.4 + t * math.pi * 4.6
        r = 0.7 * math.exp(t * 2.2)
        pts.append((math.cos(a) * r, 4.6 + math.sin(a) * r, 1.6 * (1.0 - t) - 0.14 * math.sin(a) * r))
        radii.append(0.3 + r * 0.29)
    ribbed = [r * (1.14 if i % 2 else 0.92) for i, r in enumerate(radii)]
    lb.sweep(p.aerial, pts, ribbed, 8, "bone", rng=np.random.RandomState(1801))
    S.core(p, 0.0, 0.0, 4.4, 2.4, -0.1, 2.0, "bone")
    S.core(p, 4.6, -0.3, 2.0, 2.4, -0.1, 1.8, "bone")
    S.drift(p.aerial, 0.4, 0.0, 6.6, 3.8, 0.9, 1802)
    S.crusted(p, 0.0, 0.0, 5.6, 2.6, 1803, 16)
    return flat(f)


def branch(m, start, way, length, radius, depth, own):
    end = [start[k] + way[k] * length for k in range(3)]
    mid = [start[k] + way[k] * length * 0.55 + own.uniform(-0.3, 0.3) * length * 0.3 for k in range(3)]
    lb.sweep(m, [tuple(start), tuple(mid), tuple(end)], [radius, radius * 0.82, radius * 0.66], 6, "scatter",
             rng=own, col_fn=lambda *_: (0.66, 0.66, 0.68))
    if depth <= 0:
        lb.icosphere(m, tuple(end), radius * 0.85, "scatter", own, 0.9, 0.2, col_fn=lambda *_: (0.76, 0.76, 0.77))
        return
    for side in range(int(own.randint(2, 4))):
        a = own.uniform(0, 2 * math.pi)
        w = [way[0] + math.cos(a) * 0.75, way[1] * 0.75 + 0.45, way[2] + math.sin(a) * 0.75]
        norm = math.sqrt(sum(c * c for c in w))
        branch(m, end, [c / norm for c in w], length * own.uniform(0.62, 0.82), radius * 0.66, depth - 1, own)


def coral(f, p):
    """A reef: stone trees of the sea floor, bare now."""
    own = np.random.RandomState(1901)
    for x, z, size in ((-3.4, -2.0, 1.25), (2.8, -3.6, 0.85), (3.6, 3.0, 1.05), (-2.2, 4.6, 0.7), (0.6, 0.6, 0.55)):
        branch(p.aerial, [x, -0.3, z], [0.0, 1.0, 0.0], 1.8 * size, 0.55 * size, 3, own)
        S.core(p, x, z, 0.7 * size, 0.7 * size, -0.1, 1.5 * size, "rock")
        S.drift(p.aerial, x, z, 1.6 * size, 1.5 * size, 0.34, int(1910 + x * 3))
    for n in range(16):
        a, r = own.uniform(0, 6.2), own.uniform(1.0, 7.5)
        lathe(p.aerial, math.cos(a) * r, 0.0, math.sin(a) * r, [(-0.1, 0.16), (0.35, 0.34), (0.62, 0.22)], 1920 + n, "rock", 7,
              own.uniform(-0.3, 0.3), a, 1.2)
    return flat(f)


def fish_bones(f, p):
    """A fish longer than a street, picked clean where it settled."""
    own = np.random.RandomState(2001)
    spine = [(0.3 * math.sin(i * 0.5), 1.5 - 0.09 * i, -6.0 + i * 1.2) for i in range(13)]
    for i, (x, y, z) in enumerate(spine):
        r = 0.46 * (1.0 - 0.045 * i)
        lathe(p.aerial, x, y - r, z, [(0.0, r * 0.6), (r * 0.5, r), (r * 1.5, r), (r * 2.0, r * 0.6)], 2002 + i, "bone", 8)
        lb.sweep(p.aerial, [(x, y + r * 0.6, z), (x, y + 1.6 - 0.09 * i, z + 0.7)], [r * 0.4, 0.05], 4, "bone", rng=own)
        if 0 < i < 10:
            for side in (-1.0, 1.0):
                reach = 3.0 - 0.18 * abs(i - 3)
                lb.sweep(p.aerial, [(x, y, z), (x + side * reach * 0.7, y + 0.3, z + 0.35), (x + side * reach, -0.2, z + 0.8)],
                         [r * 0.42, r * 0.3, 0.06], 5, "bone", rng=own)
    head = [(0.0, 1.9, -7.2), (0.0, 1.3, -9.0)]
    lb.sweep(p.aerial, head, [1.2, 0.25], 7, "bone", rng=own)
    lb.sweep(p.aerial, [(0.0, 0.6, -6.8), (0.0, 0.2, -9.2)], [0.45, 0.12], 5, "bone", rng=own)
    for side in (-1.0, 1.0):
        torus(p.aerial, (side * 1.0, 2.0, -7.4), 0.42, 0.42, 0.13, (0, 0, 1), (0, 1, 0), "bone", 5, 2003)
    S.core(p, 0.0, -7.6, 1.8, 2.4, -0.1, 1.7, "bone")
    S.core(p, 0.0, -1.0, 0.7, 7.0, -0.1, 0.8, "bone")
    S.drift(p.aerial, 0.0, -7.0, 2.6, 2.8, 0.5, 2004)
    S.drift(p.aerial, 0.4, 3.0, 2.0, 4.0, 0.3, 2005)
    return flat(f)


def well(f, p):
    """A round kerb over a shaft the brine came up, and the arch that held the rope."""
    for i in range(10):
        a = 2 * math.pi * i / 10
        S.chunk(p.aerial, math.cos(a) * 2.1, 0.5, math.sin(a) * 2.1, 1.35, 1.1, 0.6, a + math.pi / 2, 2101 + i, "native_stone", chips=2)
    for side in (-1.0, 1.0):
        lb.sweep(p.aerial, [(side * 2.2, 0.0, 0.0), (side * 2.05, 3.4, 0.0), (side * 1.2, 4.7, 0.0), (side * 0.2, 5.1, 0.0)],
                 [0.3, 0.26, 0.22, 0.16 if side < 0 else 0.1], 6, "native_stone", rng=np.random.RandomState(2120))
        S.core(p, side * 2.1, 0.0, 0.8, 1.6, -0.1, 0.9, "native_stone")
    lb.sweep(p.aerial, [(-0.1, 5.0, 0.0), (-0.1, 2.2, 0.1)], [0.05, 0.05], 4, "native_metal", rng=np.random.RandomState(2121))
    S.core(p, 0.0, -2.1, 2.2, 0.7, -0.1, 0.9, "native_stone")
    S.core(p, 0.0, 2.1, 2.2, 0.7, -0.1, 0.9, "native_stone")
    lathe(p.aerial, 0.0, 0.0, 0.0, [(-0.1, 1.9), (0.12, 1.85)], 2122, "native_stone", 12, tint=0.4)
    S.drift(p.aerial, -2.2, -1.6, 2.0, 1.6, 0.6, 2123)
    return flat(f)


def bollards(f, p):
    """The edge of a quay with its mooring stones and the chain still between them."""
    for n in range(7):
        z = -12.0 + n * 4.0
        p.solid_box(1.4, z, 2.6, 3.9, -0.1, 0.55 if n != 4 else 0.3, "native_stone", bevel=0.1, tint=1.0 - 0.03 * (n % 3))
    for n, z in enumerate((-11.0, -3.6, 3.8, 11.2)):
        high = 1.9
        lathe(p.aerial, 0.8, 0.5, z, [(0.0, 0.55), (high * 0.62, 0.42), (high * 0.72, 0.68), (high, 0.6), (high + 0.18, 0.3)],
              2201 + n, "native_stone", 10, 0.06 if n % 2 else -0.04, 0.0, 1.25)
        S.core(p, 0.8, z, 0.7, 0.7, 0.4, 2.0, "native_stone")
    for n, (a, b) in enumerate(((-11.0, -3.6), (3.8, 11.2))):
        mid = (a + b) / 2
        chain(p.aerial, [(0.8, 1.7, a), (0.4, 0.45, mid - 1.0), (0.4, 0.45, mid + 1.0), (0.8, 1.7, b)], 0.85, 0.11, 2210 + n)
    chain(p.aerial, [(0.6, 1.5, -3.4), (-1.2, 0.0, -0.6), (-3.8, 0.0, 1.0)], 0.85, 0.11, 2213)
    S.drift(p.aerial, 2.6, -6.0, 2.0, 6.5, 0.6, 2220)
    S.drift(p.aerial, 2.6, 8.0, 1.8, 5.0, 0.45, 2221)
    return flat(f)


def fallen_column(f, p):
    """A column that was a tower's height, lying in its drums where it came down."""
    own = np.random.RandomState(2301)
    S.carved_stone(p.aerial, 0.0, -11.0, 3.0, 3.0, 3.0, 2302, faces=1100, salt=0.6)
    S.core(p, 0.0, -11.0, 2.4, 2.4, -0.1, 2.4, "native_stone")
    z, x = -8.2, 0.0
    for n in range(7):
        length = own.uniform(2.3, 3.0)
        x += own.uniform(-0.55, 0.6)
        r = 1.35 - 0.06 * n
        y = r * own.uniform(0.6, 0.85)
        if z + length > 14.2:
            break
        lb.sweep(p.aerial, [(x, y, z), (x + own.uniform(-0.3, 0.3), y, z + length * 0.5), (x + own.uniform(-0.4, 0.4), y, z + length)],
                 [r, r * 1.02, r * 0.97], 12, "native_stone", rng=own)
        S.core(p, x, z + length * 0.5, r * 1.3, length * 0.85, -0.1, y + r * 0.6, "native_stone")
        S.drift(p.aerial, x, z + length * 0.5, r * 1.9, length * 0.55, 0.36, 2310 + n)
        z += length + own.uniform(0.25, 0.8)
    return flat(f)


def face(f, p):
    """A face of stone lying on its cheek, looking along the floor."""
    b = S.ground_block((-3.2, -2.4, -0.6), (3.2, 2.6, 5.2), 0.07)
    tip = (-4, 62, 0)
    turn_ = st.turned(tip)
    foot = np.array((-0.4, 0.0, 1.0))

    def at(x, y, z):
        return tuple(foot + turn_ @ np.array((x, y, z), float))

    b.melt([st.ball(at(0, 0, 0.9), (1.55, 1.5, 2.2), tip)])
    b.melt(st.root([(*at(-1.3, 0.9, 1.7), 0.26), (*at(0.0, 1.5, 1.9), 0.34), (*at(1.3, 0.9, 1.7), 0.26)], 4), 0.2)
    b.melt([st.limb(at(0, 1.5, 1.7), at(0, 1.95, 0.6), 0.18, 0.32)], 0.16)
    for s in (-1.0, 1.0):
        b.cut([st.ball(at(s * 0.68, 1.55, 1.25), (0.48, 0.36, 0.3), tip)], 0.12)
        b.melt([st.ball(at(s * 0.66, 1.22, 1.2), (0.4, 0.3, 0.2), tip)], 0.05)
    b.melt(st.root([(*at(-0.55, 1.4, 0.05), 0.12), (*at(0.0, 1.62, 0.15), 0.2), (*at(0.55, 1.4, 0.05), 0.12)], 4), 0.1)
    b.cut([st.limb(at(-0.62, 1.62, -0.1), at(0.62, 1.62, -0.1), 0.06, 0.06)], 0.05)
    for n in range(18):
        a = math.pi * (0.05 + 2.0 * n / 18.0)
        b.melt([st.slab(at(math.cos(a) * 1.1, math.sin(a) * 1.08, 2.4), (0.18, 0.18, 0.32), (-4, 62, math.degrees(a) - 90.0),
                        soft=0.06)], 0.03)
    b.crack(at(0.4, 0.0, 1.0), tuple(turn_ @ np.array((1.0, 0.2, 0.4))), wide=0.08, deep=0.4, wander=0.35, seed=2401, size=0.8)
    b.chisel(130, size=0.6, depth=(0.02, 0.07), seed=2402)
    b.chips(30, (0.12, 0.35), seed=2403)
    S.footing(b, -0.3)
    S.sculpted(p.aerial, b, 4200, "native_stone", tone=1.08, salt=0.65)
    S.core(p, -0.2, 0.0, 3.0, 2.4, -0.1, 1.8, "native_stone")
    S.drift(p.aerial, 0.0, 0.0, 3.8, 3.0, 0.55, 2404)
    S.crusted(p, 0.0, 0.0, 2.8, 2.0, 2405, 10)
    return flat(f)


def crystal(m, x, z, high, r, lean, way, seed):
    """One great crystal of salt: six flat faces and a point."""
    own = np.random.RandomState(seed)
    lathe(m, x, 0.0, z, [(-0.4, r * 1.1), (high * own.uniform(0.66, 0.8), r), (high, r * 0.06)], seed, "scatter", 6, lean, way,
          own.uniform(0.7, 0.92))


def great_crystals(f, p):
    """Where the brine stood longest the salt grew as tall as a man, taller."""
    own = np.random.RandomState(2501)
    for n, (x, z, high, r) in enumerate(((0.0, 0.0, 5.2, 0.85), (1.5, -1.0, 3.4, 0.62), (-1.6, 0.6, 3.8, 0.66), (0.4, 1.8, 2.6, 0.5),
                                         (-0.8, -1.9, 2.0, 0.44), (2.4, 1.3, 1.6, 0.36), (-2.7, -0.9, 1.3, 0.34))):
        lean = 0.06 if n == 0 else own.uniform(0.2, 0.55)
        crystal(p.aerial, x, z, high, r, lean, math.atan2(z, x), 2502 + n)
        if high > 2.4:
            S.core(p, x, z, r * 1.2, r * 1.2, -0.1, high * 0.45, "rock")
    S.drift(p.aerial, 0.0, 0.0, 3.8, 3.4, 0.45, 2510)
    S.crusted(p, 0.0, 0.0, 2.6, 2.6, 2511, 14)
    return flat(f)


def cairn(f, p):
    """A way mark: stones turned round and set one on another, a finger of metal on top pointing on."""
    y = -0.1
    for n, (r, high) in enumerate(((1.5, 0.8), (1.15, 0.7), (0.9, 0.62), (0.68, 0.55), (0.5, 0.9))):
        lathe(p.aerial, 0.0, y, 0.0, [(0.0, r * 0.86), (high * 0.25, r), (high * 0.75, r), (high, r * 0.84)], 2601 + n,
              "native_stone", 9, 0.03 * (n % 2), n, 1.2)
        y += high
    torus(p.aerial, (0.0, y + 0.55, 0.0), 0.62, 0.62, 0.11, (0, 0, 1), (0, 1, 0), seed=2610)
    lb.sweep(p.aerial, [(0.0, y + 0.55, 0.0), (2.6, y + 0.8, 0.0)], [0.13, 0.03], 5, "native_metal", rng=np.random.RandomState(2611))
    S.core(p, 0.0, 0.0, 2.1, 2.1, -0.1, 1.4, "native_stone")
    S.drift(p.aerial, 0.0, 0.0, 2.4, 2.2, 0.35, 2612)
    return flat(f)


def weir(f, p):
    """A fish weir: two fences of posts that drew together, and the trap at their point."""
    own = np.random.RandomState(2701)
    for side in (-1.0, 1.0):
        for i in range(13):
            t = i / 12.0
            x = side * (8.4 - 6.8 * t ** 1.3)
            z = -8.2 + 12.4 * t
            high = own.uniform(0.8, 2.3)
            if i % 7 == 4:
                lb.sweep(p.aerial, [(x, 0.15, z), (x + side * 1.4, 0.2, z + 0.5)], [0.17, 0.14], 5, "native_stone", rng=own)
                continue
            lathe(p.aerial, x, 0.0, z, [(-0.2, 0.22), (high, 0.15), (high + 0.1, 0.07)], 2710 + i + int(side * 20), "native_stone", 6,
                  own.uniform(-0.22, 0.22), own.uniform(0, 6.2), 1.1)
            S.core(p, x, z, 0.36, 0.36, -0.1, min(high * 0.8, 1.3), "native_stone", inset=0.05)
    for i in range(10):
        a = 2 * math.pi * i / 10
        if i == 7:
            continue
        x, z = math.cos(a) * 2.0, 6.2 + math.sin(a) * 2.0
        lathe(p.aerial, x, 0.0, z, [(-0.2, 0.2), (own.uniform(1.6, 2.4), 0.14)], 2750 + i, "native_stone", 6, own.uniform(-0.15, 0.15),
              a, 1.1)
        S.core(p, x, z, 0.34, 0.34, -0.1, 1.2, "native_stone", inset=0.05)
    torus(p.aerial, (0.0, 1.45, 6.2), 2.0, 2.0, 0.08, (1, 0, 0), (0, 0, 1), "native_stone", 4, 2760, part=0.82)
    return flat(f)


def landing(f, p):
    """Where the party comes down: the four posts of an old mooring round. The floor of the round is the ancients'
    paving, which the game lays round a piece tagged paved: the ground climbs over anything as low as a sunk stone."""
    for n, (high, lean) in enumerate(((2.6, 0.1), (1.3, -0.05), (3.6, -0.12), (1.9, 0.2))):
        a = math.pi / 4 + math.pi / 2 * n
        x, z = math.cos(a) * 13.0, math.sin(a) * 13.0
        if n % 2:
            S.carved_stone(p.aerial, x, z, 1.1, 1.1, high, 2860 + n, yaw=a, faces=700, salt=0.75)
        else:
            lathe(p.aerial, x, -0.2, z, [(0.0, 0.62), (high * 0.75, 0.46), (high * 0.86, 0.58), (high, 0.5), (high + 0.3, 0.12)],
                  2860 + n, "native_stone", 8, lean, a, 1.25)
        S.core(p, x, z, 0.8, 0.8, -0.1, high * 0.7, "native_stone")
        S.drift(p.aerial, x, z, 1.7, 1.5, 0.3, 2880 + n)
    return flat(f)


# ---------------------------------------------------------------------------------------------------------
# The giants: once in a world
# ---------------------------------------------------------------------------------------------------------

def drum(z0, z1, r0, r1):
    """An eight-sided drum from z0 to z1 (Blender's z is up), narrowing from r0 to r1."""
    def dist(x, y, z):
        r = np.maximum(np.maximum(np.abs(x), np.abs(y)), (np.abs(x) + np.abs(y)) * 0.707)
        return np.maximum(r - np.interp(z, (z0, z1), (r0, r1)), np.maximum(z0 - z, z - z1))
    big = max(r0, r1)
    return dist, np.array((-big - 0.2, -big - 0.2, z0 - 0.2)), np.array((big + 0.2, big + 0.2, z1 + 0.2))


def beacon(f, p):
    """The light the ships of that sea steered by, on its rock, dark."""
    b = S.ground_block((-11.0, -11.0, -0.8), (11.0, 11.0, 12.5), 0.25)
    for n, (r, z0, z1) in enumerate(((9.4, -0.8, 3.0), (7.8, 3.0, 6.6), (6.4, 6.6, 10.0))):
        b.melt([st.rock((0.3 * n, -0.2 * n, (z0 + z1) / 2), (r, r * 0.94, (z1 - z0) * 0.72), 2901 + n, planes=17)], 0.3)
    for i in range(16):
        own = np.random.RandomState(2910 + i)
        a = own.uniform(0, 6.3)
        b.melt([st.rock((math.cos(a) * own.uniform(5, 8.4), math.sin(a) * own.uniform(5, 8.4), own.uniform(0.5, 6.0)),
                        (own.uniform(1.0, 2.4), own.uniform(1.0, 2.4), own.uniform(1.2, 2.6)), 2911 + i)], 0.1)
    b.trim(lambda x, y, z: z - 10.4)
    for level in (2.4, 5.2, 8.0):
        b.cut([st.slab((0.0, 0.0, level), (12.0, 12.0, 0.11), soft=0.03)], 0.1)
    b.chisel(260, size=1.6, depth=(0.05, 0.16), seed=2930)
    b.chips(60, (0.4, 1.0), seed=2931)
    S.footing(b, -0.3)
    S.sculpted(p.aerial, b, 7600, "rock", salt=0.6)
    S.core(p, 0.0, 0.0, 12.0, 11.4, -0.1, 6.0, "rock")
    S.core(p, 0.0, 0.0, 8.0, 8.0, 5.9, 9.4, "rock")
    b = S.ground_block((-5.8, -5.8, 9.4), (5.8, 5.8, 36.5), 0.17)
    steps = ((10.0, 4.3), (16.0, 3.7), (24.0, 3.15), (33.0, 2.7))
    for (z0, r0), (z1, r1) in zip(steps, steps[1:]):
        b.melt([drum(z0, z1 + 0.1, r0, r1)])
    for z, r in ((10.4, 4.7), (16.6, 4.1), (25.0, 3.55), (32.5, 3.5)):
        b.melt([drum(z - 0.45, z + 0.45, r, r)])
        b.melt([drum(z + 0.45, z + 0.75, r - 0.3, r - 0.45)])
    for z, way in ((13.6, 0), (20.5, 1), (27.8, 2)):
        r = float(np.interp(z, [10, 33], [4.0, 2.5]))
        for turn_ in range(2):
            a = way * math.pi / 4 + turn_ * math.pi
            b.cut([st.slab((math.cos(a) * r, math.sin(a) * r, z), (0.9, 0.42, 1.3), (0, 0, math.degrees(a)), soft=0.1)], 0.05)
    b.crack((0.6, 0.0, 22.0), (1.0, 0.2, 0.35), wide=0.16, deep=1.0, wander=0.7, seed=2940, size=1.8)
    b.chisel(300, size=1.3, depth=(0.04, 0.12), seed=2941)
    b.chips(70, (0.25, 0.7), seed=2942)
    S.sculpted(p.aerial, b, 9000, "native_stone", tone=1.05)
    S.core(p, 0.0, 0.0, 4.4, 4.4, 9.3, 12.0, "native_stone")
    # The lantern: its floor, the posts that are left, half a crown, the glass's iron ring.
    lathe(p.aerial, 0.0, 33.0, 0.0, [(0.0, 2.7), (0.7, 4.1), (1.2, 4.0)], 2950, "native_stone", 8)
    for i in range(8):
        a = 2 * math.pi * (i + 0.5) / 8
        high = (6.0, 6.0, 6.0, 4.0, 1.6, 0.9, 3.0, 6.0)[i]
        lathe(p.aerial, math.cos(a) * 3.3, 34.0, math.sin(a) * 3.3, [(0.0, 0.36), (high, 0.3)], 2951 + i, "native_stone", 6)
    for i in (7, 0, 1, 2):
        a0, a1 = 2 * math.pi * (i + 0.5) / 8, 2 * math.pi * (i + 1.5) / 8
        lb.sweep(p.aerial, [(math.cos(a0) * 3.3, 40.1, math.sin(a0) * 3.3), (math.cos(a1) * 3.3, 40.1, math.sin(a1) * 3.3)], [0.4, 0.4],
                 6, "native_stone", rng=np.random.RandomState(2960))
        lb.sweep(p.aerial, [(math.cos(a0) * 3.3, 40.4, math.sin(a0) * 3.3), (0.0, 44.0, 0.0)], [0.26, 0.1], 5, "native_metal",
                 rng=np.random.RandomState(2961))
    for axis in (((1, 0, 0), (0, 1, 0)), ((0, 0, 1), (0, 1, 0))):
        torus(p.aerial, (0.0, 36.6, 0.0), 2.0, 2.2, 0.16, axis[0], axis[1], seed=2962)
    for n, (x, z) in enumerate(((10.4, 3.0), (-9.0, -7.4), (3.0, 11.0))):
        S.chunk(p.aerial, x, 0.7, z, 3.0, 1.8, 2.4, n * 1.1, 2970 + n, "native_stone", tilt=0.35, chips=4)
        S.core(p, x, z, 2.0, 1.8, -0.1, 1.1, "native_stone")
    for n, (x, z, rx, rz, h) in enumerate(((-6.0, 6.0, 7.0, 5.0, 1.1), (7.0, -5.0, 6.0, 6.0, 0.9), (0.0, -9.0, 7.0, 3.4, 0.7))):
        S.drift(p.aerial, x, z, rx, rz, h, 2980 + n)
    return flat(f)


def bell(f, p):
    """A bell that tolled under water, come to rest tipped on its lip, one side broken out."""
    profile_z = [0.0, 1.2, 3.0, 6.0, 9.5, 12.0, 13.6, 15.0, 15.6]
    profile_r = [8.0, 7.0, 5.7, 4.7, 4.35, 4.1, 3.3, 1.8, 0.0]
    b = S.ground_block((-10.0, -10.0, -0.8), (10.0, 10.0, 19.0), 0.2)
    tip = st.turned((14, -11, 0))
    foot = np.array((0.0, 0.0, -0.3))

    def dist(x, y, z):
        px, py, pz = x - foot[0], y - foot[1], z - foot[2]
        u, v, w = (tip[0][i] * px + tip[1][i] * py + tip[2][i] * pz for i in range(3))
        r = np.sqrt(u * u + v * v)
        shell = np.abs(r - np.interp(w, profile_z, profile_r)) - np.interp(w, [0.0, 1.0, 3.0, 16.0], [0.85, 0.62, 0.5, 0.5])
        for band in (2.3, 3.1, 11.0):
            shell = np.minimum(shell, np.sqrt((r - np.interp(band, profile_z, profile_r) - 0.5) ** 2 + (w - band) ** 2) - 0.26)
        return np.maximum(shell, np.maximum(-w, w - 16.0))

    b.melt([(dist, np.array((-9.9, -9.9, -0.8)), np.array((9.9, 9.9, 18.0)))])
    b.cut([st.rock((3.6, -7.2, 1.6), (4.2, 3.6, 4.8), 3001, planes=11)], 0.1)
    b.crack((3.4, -4.0, 7.0), (1.0, 0.5, 0.25), wide=0.16, deep=1.4, wander=0.6, seed=3002, size=1.6)
    b.chisel(220, size=1.2, depth=(0.03, 0.09), seed=3003)
    b.chips(70, (0.25, 0.7), seed=3004)
    S.footing(b, -0.3)
    S.sculpted(p.aerial, b, 13000, "native_metal", tone=1.1, salt=0.7)
    # The crown it hung by.
    top = tip @ np.array((0.0, 0.0, 16.2)) + foot
    for way in ((1, 0, 0), (0, 0, 1)):
        torus(p.aerial, (float(top[0]), float(top[2]), float(-top[1])), 1.7, 1.7, 0.42, way, (0, 1, 0), seed=3005)
    for i in range(12):
        a = 2 * math.pi * i / 12
        if i in (2, 3):
            continue
        S.core(p, math.cos(a) * 6.6, math.sin(a) * 6.6, 2.0, 2.0, -0.1, 2.0, "native_metal", inset=0.2)
    # What it hung from: two piers, one snapped.
    for x, high, seed in ((-11.6, 15.0, 3010), (11.8, 7.0, 3011)):
        S.carved_stone(p.aerial, x, 1.0, 3.0, 3.4, high, seed, faces=1700, salt=0.6)
        S.core(p, x, 1.0, 2.4, 2.8, -0.1, high * 0.82, "native_stone")
    S.chunk(p.aerial, 8.6, 0.8, 8.2, 2.2, 1.8, 11.0, 0.9, 3012, "native_stone", tilt=0.06, chips=4)
    S.core(p, 8.6, 8.2, 3.6, 3.6, -0.1, 1.2, "native_stone")
    for n, (x, z, rx, rz, h) in enumerate(((0.0, 0.0, 10.5, 9.8, 0.9), (-10.0, 4.0, 4.0, 4.0, 0.8), (10.0, -6.0, 4.4, 5.0, 0.6))):
        S.drift(p.aerial, x, z, rx, rz, h, 3020 + n)
    return flat(f)


def mooring(f, p):
    """The stone the greatest of their ships was made fast to, and the chain it broke."""
    S.carved_stone(p.aerial, 0.0, 0.0, 7.0, 7.0, 6.0, 3101, faces=2600, salt=0.6, broken=False)
    S.core(p, 0.0, 0.0, 6.2, 6.2, -0.1, 5.4, "native_stone")
    S.carved_stone(p.aerial, 0.0, 0.0, 4.6, 4.6, 20.0, 3102, yaw=0.0, faces=3600, salt=0.0)
    S.core(p, 0.0, 0.0, 3.8, 3.8, 5.0, 17.0, "native_stone")
    for y, r in ((9.0, 3.6), (15.0, 3.4)):
        torus(p.aerial, (0.0, y, 0.0), r, r, 0.42, (1, 0, 0), (0, 0, 1), seed=3103)
    torus(p.aerial, (0.0, 24.4, 0.0), 5.2, 5.2, 0.95, (1, 0, 0), (0, 1, 0), seed=3104, sides=9)
    chain(p.aerial, [(3.6, 20.6, 0.0), (6.0, 11.0, 0.6), (8.4, 1.2, 1.4), (10.0, 0.0, 6.6), (4.0, 0.0, 11.4), (-5.4, 0.0, 11.0),
                     (-10.6, 0.0, 6.0), (-11.0, 0.0, -2.0)], 3.4, 0.5, 3105)
    for x, z in ((8.4, 1.4), (10.0, 6.6), (4.0, 11.4), (-5.4, 11.0), (-10.6, 6.0), (-11.0, -2.0)):
        S.core(p, x, z, 2.2, 2.2, -0.1, 0.8, "native_metal", inset=0.2)
    for n, (x, z, rx, rz, h) in enumerate(((0.0, 0.0, 7.4, 6.8, 1.2), (-8.0, 8.0, 4.0, 4.4, 0.5), (8.0, -6.0, 5.0, 4.0, 0.7))):
        S.drift(p.aerial, x, z, rx, rz, h, 3110 + n)
    S.crusted(p, 0.0, 0.0, 4.8, 4.8, 3120, 26)
    return flat(f)


def sea_stack(b, x, y, profile):
    """A pillar the sea cut: waisted where the waves stood, capped where the rock is hard."""
    zs = [q[0] for q in profile]
    rs = [q[1] for q in profile]
    low = np.array((x - max(rs) - 1.0, y - max(rs) - 1.0, -0.8))
    high = np.array((x + max(rs) + 1.0, y + max(rs) + 1.0, zs[-1] + 0.5))

    def dist(px, py, pz):
        r = np.sqrt((px - x) ** 2 + ((py - y) * 1.12) ** 2)
        return np.maximum(r - np.interp(pz, zs, rs), pz - zs[-1])

    b.melt([(dist, low, high)])


def stack(f, p):
    """The great stack: all that is left of a headland, taller than anything the ancients raised here."""
    b = S.ground_block((-13.0, -12.0, -0.8), (13.0, 12.0, 38.0), 0.26)
    main = [(0, 8.6), (3, 6.6), (7, 4.4), (11, 5.6), (13, 7.0), (16, 5.4), (20, 4.0), (24, 4.4), (27, 6.2), (30, 5.0), (33, 3.2),
            (35.5, 2.4), (36.5, 0.8)]
    sea_stack(b, -2.0, 0.0, main)
    sea_stack(b, 8.2, 4.4, [(0, 4.2), (3, 2.6), (7, 2.2), (9, 3.4), (12, 2.4), (15, 1.4), (16.5, 0.4)])
    sea_stack(b, 6.0, -6.6, [(0, 3.0), (2, 1.9), (5, 2.5), (8, 1.2), (9, 0.3)])
    own = np.random.RandomState(3204)
    for z, r in zip((1.0, 4.0, 10.5, 13.0, 15.0, 22.0, 26.0, 28.0, 31.0), (8.0, 6.0, 5.2, 6.6, 6.0, 4.0, 5.2, 5.8, 4.4)):
        for i in range(5):
            a = own.uniform(0, 6.3)
            b.melt([st.rock((-2.0 + math.cos(a) * r * 0.82, math.sin(a) * r * 0.72, z), (own.uniform(1.0, 2.2), own.uniform(1.0, 2.2),
                             own.uniform(0.6, 1.4)), int(3300 + z * 10 + i))], 0.15)
    for level in (2.0, 5.0, 9.4, 12.2, 14.6, 18.6, 23.0, 25.8, 29.0, 32.4):
        b.cut([st.slab((0.0, 0.0, level), (14.0, 13.0, 0.13), soft=0.04)], 0.18)
    for n in range(7):
        a = own.uniform(0, 6.3)
        b.crack((-2.0, 0.0, 6.0 + n * 4.4), (math.cos(a), math.sin(a), own.uniform(-0.2, 0.2)), wide=0.25, deep=1.5, wander=0.7,
                seed=3210 + n, low=(-12.0, -11.0, 2.0 + n * 4.4), high=(8.0, 11.0, 12.0 + n * 4.4), size=1.8)
    b.chisel(520, size=1.8, depth=(0.06, 0.2), seed=3220)
    b.chips(120, (0.4, 1.1), seed=3221)
    b.d += 0.14 * b.noise(1.3, 3222)
    S.footing(b, -0.3)
    S.sculpted(p.aerial, b, 22000, "rock", salt=0.6)
    S.core(p, -2.0, 0.0, 8.4, 7.6, -0.1, 4.0, "rock")
    S.core(p, -2.0, 0.0, 5.0, 4.6, 3.9, 12.0, "rock")
    S.core(p, 8.2, -4.4, 3.2, 3.0, -0.1, 6.0, "rock")
    S.core(p, 6.0, 6.6, 2.4, 2.2, -0.1, 3.0, "rock")
    for n, (x, z, rx, rz, h) in enumerate(((-2.0, 0.0, 11.4, 10.2, 1.4), (8.0, -4.0, 5.4, 5.0, 0.9), (6.0, 7.0, 4.6, 4.0, 0.7))):
        S.drift(p.aerial, x, z, rx, rz, h, 3230 + n)
    own = np.random.RandomState(3240)
    for n in range(20):
        a = own.uniform(0, 6.3)
        r = own.uniform(9.0, 12.5)
        x, z = -1.0 + math.cos(a) * r, math.sin(a) * r * 0.9
        s = own.uniform(0.6, 2.2)
        if abs(x) + s < 14.5 and abs(z) + s < 14.5:
            S.chunk(p.aerial, x, s * 0.25, z, s * 1.4, s * 0.8, s, own.uniform(0, 3.1), 3250 + n, "rock",
                    tilt=own.uniform(-0.4, 0.4), chips=3)
    return flat(f)


def sluice(f, p):
    """The gate that was to hold the sea in: two piers, the beam broken between them, one leaf hanging, one down."""
    for side, high in ((-1.0, 24.0), (1.0, 19.0)):
        x = side * 12.0
        S.carved_stone(p.aerial, x, 0.0, 6.0, 7.0, high, 3401 + int(side), faces=4200, salt=0.6, broken=side > 0)
        S.core(p, x, 0.0, 5.2, 6.2, -0.1, high * 0.88, "native_stone")
        S.carved_stone(p.aerial, x + side * 4.6, 0.0, 3.2, 4.0, high * 0.42, 3405 + int(side), faces=1200, salt=0.6)
        S.core(p, x + side * 4.6, 0.0, 2.6, 3.4, -0.1, high * 0.36, "native_stone")
        # The groove the leaves ran in.
        for dz in (-0.9, 0.9):
            lb.sweep(p.aerial, [(x - side * 3.2, -0.2, dz), (x - side * 3.2, high * 0.85, dz)], [0.28, 0.28], 5, "native_metal",
                     rng=np.random.RandomState(3410))
    S.chunk(p.aerial, -5.6, 22.4, 0.0, 13.0, 3.0, 4.2, 0.0, 3420, "native_stone", tilt=0.0, chips=4)
    S.chunk(p.aerial, -0.6, 22.0, 0.0, 2.4, 2.0, 3.4, 0.3, 3421, "native_stone", tilt=0.4, chips=3)
    S.chunk(p.aerial, 4.2, 1.6, 6.6, 9.0, 2.8, 4.0, -0.5, 3422, "native_stone", tilt=0.22, chips=5)
    S.core(p, 4.2, 6.6, 5.4, 4.4, -0.1, 2.2, "native_stone")
    # The leaf that still hangs, askew, and the wheel it was wound by.
    for n in range(5):
        S.chunk(p.aerial, -6.2 + 0.14 * n, 5.4 + n * 2.5, 0.0, 5.6, 2.3, 0.8, 0.0, 3430 + n, "native_metal", tilt=0.02 * n, chips=1)
    torus(p.aerial, (-9.0, 25.6, 0.0), 2.4, 2.4, 0.34, (0, 0, 1), (0, 1, 0), seed=3440)
    for i in range(3):
        a = math.pi * i / 3
        lb.sweep(p.aerial, [(-9.0, 25.6 - math.sin(a) * 2.4, -math.cos(a) * 2.4), (-9.0, 25.6 + math.sin(a) * 2.4, math.cos(a) * 2.4)],
                 [0.2, 0.2], 5, "native_metal", rng=np.random.RandomState(3441))
    chain(p.aerial, [(-9.0, 23.0, 2.0), (-8.2, 14.0, 2.6), (-7.0, 0.4, 3.6), (-4.0, 0.0, 9.0)], 2.0, 0.28, 3450)
    # The other, flat on its face.
    for n in range(5):
        S.chunk(p.aerial, 1.2 + 0.2 * n, 0.3, -5.0 - n * 2.1, 6.0, 0.7, 1.95, 0.08 * n, 3460 + n, "native_metal",
                tilt=0.06 * (n % 2), chips=2)
    for n, (x, z, rx, rz, h) in enumerate(((-12.0, 0.0, 7.4, 6.4, 1.3), (12.0, 0.0, 7.0, 6.0, 1.0), (2.0, -10.0, 6.0, 5.0, 0.7))):
        S.drift(p.aerial, x, z, rx, rz, h, 3470 + n)
    S.crusted(p, -12.0, 0.0, 3.6, 4.0, 3480, 20)
    S.crusted(p, 12.0, 0.0, 3.6, 4.0, 3481, 20)
    return flat(f)


# ---------------------------------------------------------------------------------------------------------
# What stands on the far side of the world
# ---------------------------------------------------------------------------------------------------------

def vista_mesas(seed, count, spread, high):
    """Islands of a sea that is gone: what the water left of them, ragged in outline, their sides in uneven beds and
    a skirt of fallen stuff round the foot, so that they sit on the floor through the haze."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    sides = 22
    for n in range(count):
        x = (n - (count - 1) / 2) * spread + rng.uniform(-0.2, 0.2) * spread
        z = rng.uniform(-0.4, 0.4) * spread
        h = high * rng.uniform(0.4, 1.0)
        r = spread * rng.uniform(0.3, 0.48)
        long, turn_by = rng.uniform(1.2, 1.9), rng.uniform(0.0, 3.14)
        ca, sa = math.cos(turn_by), math.sin(turn_by)
        # The outline it keeps from foot to top: headlands and gullies.
        own = rng.uniform(0.68, 1.3, sides)
        own[rng.randint(0, sides, 3)] *= 0.62
        lean = rng.uniform(-0.12, 0.12, 2) * r
        rings = []
        # The foot runs out far and low: it is what meets the floor through the haze.
        for part, wide, rough in ((-0.25, 3.4, 0.3), (0.05, 2.4, 0.3), (0.16, 1.55, 0.24), (0.34, 1.05, 0.14), (0.62, 0.9, 0.1),
                                  (0.66, 1.0, 0.12), (0.86, 0.82, 0.16), (1.0, 0.6, 0.24)):
            ring = []
            for k in range(sides):
                a = 2 * math.pi * k / sides
                out = r * wide * own[k] * (1.0 + rng.uniform(-rough, rough))
                u, w = out * long * math.cos(a), out / long * 1.3 * math.sin(a)
                y = -6.0 if part < 0.0 else h * part + (h * rng.uniform(-0.09, 0.09) if part > 0.5 else 0.0)
                y = max(y, 1.0) if 0.0 <= part < 0.1 else y
                ring.append((x + u * ca - w * sa + lean[0] * max(part, 0.0), y, z + u * sa + w * ca + lean[1] * max(part, 0.0)))
            rings.append(ring)
        lb.loft(m, rings, "rock", rng, tones=(0.82, 0.9, 1.0, 0.9, 1.08, 0.94, 1.02), top=1.12)
        # A knob or two that the weather has not had yet.
        for _ in range(rng.randint(1, 4)):
            kx, kz = x + rng.uniform(-0.45, 0.45) * r, z + rng.uniform(-0.3, 0.3) * r
            kr = r * rng.uniform(0.1, 0.24)
            lb.frustum(m, kx, kz, h * 0.85, h * rng.uniform(1.12, 1.42), kr, kr * rng.uniform(0.3, 0.6), 7, "rock",
                       rot=rng.uniform(0.0, 3.0), rng=rng)
    return m


def vista_causeway(seed, spans, pitch, high):
    """A road on piers across what was water, broken in two places."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    half = spans * pitch / 2
    for n in range(spans + 1):
        x = -half + n * pitch
        lb.sq_frustum(m, x, 0.0, -5.0, high, pitch * 0.14, pitch * 0.11, "native_stone", rng=rng)
        if n < spans and n not in (3, spans - 3):
            for i in range(8):
                a0, a1 = math.pi * i / 8, math.pi * (i + 1) / 8
                p0 = (x + pitch * 0.5 - math.cos(a0) * pitch * 0.42, high * 0.56 + math.sin(a0) * high * 0.3, 0.0)
                p1 = (x + pitch * 0.5 - math.cos(a1) * pitch * 0.42, high * 0.56 + math.sin(a1) * high * 0.3, 0.0)
                lb.sweep(m, [p0, p1], [pitch * 0.07, pitch * 0.07], 4, "native_stone", rng=rng)
            lb.sweep(m, [(x, high * 0.95, 0.0), (x + pitch, high * 0.95, 0.0)], [high * 0.08, high * 0.08], 4, "native_stone", rng=rng)
    return m


def vista_ring(seed, radius):
    """A ring like the one near the landing, a hill high, sunk past its middle and broken near one foot: both legs
    stand in heaps of what fell from it, so that nothing of it hangs in the haze."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    def at(a):
        return (math.cos(a) * radius, math.sin(a) * radius - radius * 0.12, 0.0)

    for first, last, count in ((0.04, 0.66, 18), (0.76, 0.96, 9)):
        pts = [at(math.pi * (first + (last - first) * i / (count - 1))) for i in range(count)]
        lb.sweep(m, pts, [radius * 0.085] * count, 8, "native_stone", rng=rng)
        for i in range(0, count, 4):
            lb.icosphere(m, pts[i], radius * 0.115, "native_stone", rng, 1.0, 0.1)
    for side in (-1, 1):
        for k in range(5):
            x = side * radius * rng.uniform(0.82, 1.18)
            z = rng.uniform(-0.2, 0.2) * radius
            lb.icosphere(m, (x, 0.0, z), radius * rng.uniform(0.1, 0.16), "native_stone", rng, rng.uniform(0.35, 0.55), 0.2)
    return m


def vista_stacks(seed, count, spread, high):
    """Sea stacks far off, waisted."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for n in range(count):
        x = (n - (count - 1) / 2) * spread + rng.uniform(-0.3, 0.3) * spread
        z = rng.uniform(-0.5, 0.5) * spread
        h = high * (1.0 if n == 0 else rng.uniform(0.35, 0.75))
        r = h * 0.17
        y = -6.0
        for part, k in ((0.2, 0.6), (0.36, 0.95), (0.55, 0.55), (0.72, 0.5), (0.84, 0.82), (1.0, 0.2)):
            top = h * part
            lb.frustum(m, x, z, y, top, r * (1.25 if y < 0 else last), r * k, 8, "rock", rot=n + part, rng=rng)
            y, last = top, k
    return m


def vista_figure(seed):
    """A head and a raised hand of the great ones, as high as a hill."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    stone = "native_stone"
    lb.frustum(m, -60, 0, -8, 70, 62, 74, 9, stone, rng=rng)
    lb.icosphere(m, (-60, 120, 0), 76, stone, rng, 1.15, 0.12)
    lb.frustum(m, -60, 0, 180, 228, 66, 30, 9, stone, rng=rng)
    lb.sweep(m, [(120, -6, 0), (126, 95, 0), (132, 150, 6)], [30, 24, 30], 7, stone, rng=rng)
    for n, (dx, tall) in enumerate(((-28, 50), (-9, 78), (11, 74), (29, 52))):
        lb.sweep(m, [(132 + dx, 160, 6), (132 + dx * 1.45, 160 + tall, 10)], [12, 7], 6, stone, rng=rng)
    return m


VISTA = [
    ("mesas_a", lambda: vista_mesas(3501, 4, 260.0, 150.0), {"min_distance": 650, "max_distance": 1500, "count": [2, 2]}),
    ("mesas_b", lambda: vista_mesas(3502, 3, 420.0, 230.0), {"min_distance": 1500, "max_distance": 3200, "count": [1, 2]}),
    ("causeway", lambda: vista_causeway(3503, 12, 90.0, 110.0), {"min_distance": 800, "max_distance": 1900, "count": [1, 1]}),
    ("ring", lambda: vista_ring(3504, 260.0), {"min_distance": 1100, "max_distance": 2600, "count": [1, 1]}),
    ("stacks_a", lambda: vista_stacks(3505, 3, 130.0, 260.0), {"min_distance": 600, "max_distance": 1500, "count": [1, 2]}),
    ("stacks_b", lambda: vista_stacks(3506, 4, 190.0, 340.0), {"min_distance": 1800, "max_distance": 3600, "count": [1, 1]}),
    ("figure", lambda: vista_figure(3507), {"min_distance": 1200, "max_distance": 2800, "count": [1, 1]}),
]


def register(salt_blocks, add):
    global S
    S = salt_blocks
    add("sw_jars", (2, 2), 1.0, ["structure", "salt_scene"], jars)
    add("sw_anchor", (2, 2), 1.0, ["structure", "salt_scene"], anchor)
    add("sw_stair", (2, 2), 1.0, ["structure", "salt_scene"], stair)
    add("sw_gateway", (1, 2), 1.0, ["structure", "salt_scene"], gateway)
    add("sw_stelae", (1, 3), 1.0, ["structure", "salt_scene"], stelae)
    add("sw_ammonite", (2, 2), 1.0, ["structure", "salt_scene"], ammonite)
    add("sw_coral", (2, 2), 1.0, ["rocks", "salt_scene"], coral)
    add("sw_fish", (1, 2), 1.0, ["rocks", "salt_scene"], fish_bones)
    add("sw_well", (1, 1), 1.0, ["structure", "salt_mark"], well)
    add("sw_bollards", (1, 3), 1.0, ["structure", "salt_scene"], bollards)
    add("sw_column_down", (1, 3), 1.0, ["structure", "salt_scene"], fallen_column)
    add("sw_face", (1, 1), 1.0, ["structure", "salt_mark"], face)
    add("sw_crystals", (1, 1), 1.0, ["rocks", "salt_mark"], great_crystals)
    add("sw_cairn", (1, 1), 1.0, ["structure", "salt_mark"], cairn)
    add("sw_weir", (2, 2), 1.0, ["structure", "salt_scene"], weir)
    add("sw_landing", (3, 3), 1.0, ["paved", "salt_landing"], landing)
    add("sw_beacon", (3, 3), 1.0, ["mega", "salt_great", "salt_beacon"], beacon)
    add("sw_bell", (3, 3), 1.0, ["mega", "salt_great", "salt_bell"], bell)
    add("sw_mooring", (3, 3), 1.0, ["mega", "salt_great", "salt_mooring"], mooring)
    add("sw_stack", (3, 3), 1.0, ["mega", "salt_great", "salt_stack"], stack)
    add("sw_sluice", (4, 3), 1.0, ["mega", "salt_great", "salt_sluice"], sluice)
