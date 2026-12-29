"""The shapes of the Salt Waste's land, for salt_blocks.py: pressure ridges one walks between, dunes of blown salt,
terraces with their rims, brine pools, sunk basins, low swells and the cliffs of the dried shore.

Heights keep to what can be walked (legal()); what stands up sharply is a model with boxes, never the ground.
"""

import math

import numpy as np

import level_blocks as lb
import stone as st

S = None  # salt_blocks, set by register()

SQRT2 = math.sqrt(2.0)


def legal(h, f, step=0.6):
    """Lowers what is too steep to walk on until no neighbouring samples differ by more than `step`, and closes the
    border to zero."""
    h = h.copy()
    h[f.border] = 0.0
    for sign in (1.0, -1.0):
        h *= sign
        while True:
            low = h.copy()
            low[1:, :] = np.minimum(low[1:, :], h[:-1, :] + step)
            low[:-1, :] = np.minimum(low[:-1, :], h[1:, :] + step)
            low[:, 1:] = np.minimum(low[:, 1:], h[:, :-1] + step)
            low[:, :-1] = np.minimum(low[:, :-1], h[:, 1:] + step)
            low[1:, 1:] = np.minimum(low[1:, 1:], h[:-1, :-1] + step * SQRT2)
            low[:-1, :-1] = np.minimum(low[:-1, :-1], h[1:, 1:] + step * SQRT2)
            low[1:, :-1] = np.minimum(low[1:, :-1], h[:-1, 1:] + step * SQRT2)
            low[:-1, 1:] = np.minimum(low[:-1, 1:], h[1:, :-1] + step * SQRT2)
            if np.abs(low - h).max() < 1e-6:
                break
            h = low
        h *= sign
    # A sharp crest can still make a face steeper than its edges: round those off.
    while True:
        g1, g2 = lb.face_gradients(h)
        bad = np.maximum(g1, g2) > lb.MAX_FACE_GRADIENT - 0.01
        if not bad.any():
            return h
        mask = np.zeros(h.shape, bool)
        mask[:-1, :-1] |= bad
        mask[1:, :-1] |= bad
        mask[:-1, 1:] |= bad
        mask[1:, 1:] |= bad
        mask &= ~f.border
        wide = np.pad(h, 1, mode="edge")
        soft = (wide[:-2, 1:-1] + wide[2:, 1:-1] + wide[1:-1, :-2] + wide[1:-1, 2:]) / 4.0
        h[mask] = 0.5 * h[mask] + 0.5 * soft[mask]


def slab_plate(m, x, y, z, length, high, thick, yaw, tilt, seed, mat="rock", tint=1.0):
    """A plate of crust shoved up on edge: an irregular outline, tipped about its long axis (no collision by
    itself)."""
    own = np.random.RandomState(seed)
    n = int(own.randint(5, 8))
    outline = []
    for i in range(n):
        a = 2.0 * math.pi * (i + own.uniform(-0.25, 0.25)) / n
        r = own.uniform(0.75, 1.12)
        outline.append((math.cos(a) * length * 0.55 * r, math.sin(a) * high * 0.55 * r))
    ca, sa = math.cos(yaw), math.sin(yaw)
    ct, stl = math.cos(tilt), math.sin(tilt)

    def at(u, v, w):
        up, out = v * ct - w * stl, v * stl + w * ct
        return (x + u * ca - out * sa, y + up, z + u * sa + out * ca)

    front = [at(u, v, -thick / 2) for u, v in outline]
    back = [at(u * 0.9, v * 0.92, thick / 2) for u, v in outline]
    faces = lb.chip(lb.prism([front, back]), own, thick * 0.9, 1)
    lb.add_solid(m, faces, mat, own, tint * own.uniform(0.9, 1.07))


def lumps(m, spots, seed, size=(0.16, 0.45), mat="rock", tint=1.15):
    """Small broken lumps of salt at the given (x, y, z)."""
    own = np.random.RandomState(seed)
    for n, (x, y, z) in enumerate(spots):
        s = own.uniform(*size)
        S.chunk(m, x, y + s * 0.18, z, s * own.uniform(1.0, 1.9), s * 0.6, s * own.uniform(0.7, 1.2), own.uniform(0, 3.1),
                seed * 37 + n, mat, tilt=own.uniform(-0.35, 0.35), chips=2, tint=tint)


def along(points, step):
    """(x, z, the way's angle, part of the way gone) every `step` metres of a polyline."""
    lengths = [math.hypot(b[0] - a[0], b[1] - a[1]) for a, b in zip(points, points[1:])]
    total = sum(lengths)
    out, at = [], step * 0.5
    while at < total:
        left = at
        for (a, b), length in zip(zip(points, points[1:]), lengths):
            if left <= length:
                t = left / length
                out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, math.atan2(b[1] - a[1], b[0] - a[0]), at / total))
                break
            left -= length
        at += step
    return out


def near(f, points):
    """The distance of every sample from a polyline."""
    best = np.full_like(f.X, 1e9)
    for a, b in zip(points, points[1:]):
        wx, wz = b[0] - a[0], b[1] - a[1]
        t = np.clip(((f.X - a[0]) * wx + (f.Z - a[1]) * wz) / (wx * wx + wz * wz), 0.0, 1.0)
        best = np.minimum(best, np.hypot(f.X - a[0] - wx * t, f.Z - a[1] - wz * t))
    return best


# ---------------------------------------------------------------------------------------------------------
# Pressure ridges
# ---------------------------------------------------------------------------------------------------------

def ridge_line(f, p, points, seed, high=1.9, gaps=()):
    """A ridge where two sheets of crust met: a low bank under slabs leaning against each other. `gaps`: parts of
    the way (from, to) left open. Returns its bank's heights."""
    own = np.random.RandomState(seed)
    d = near(f, points)
    h = 0.55 * np.maximum(1.0 - (d / 3.2) ** 2, 0.0)
    for n, (x, z, angle, t) in enumerate(along(points, 1.25)):
        if any(a <= t <= b for a, b in gaps):
            continue
        swell = math.sin(math.pi * min(max(t, 0.06), 0.94)) ** 0.45
        tall = high * swell * own.uniform(0.55, 1.15)
        side = 1.0 if n % 2 else -1.0
        px, pz = -math.sin(angle), math.cos(angle)
        off = side * own.uniform(0.2, 0.6)
        lean = side * own.uniform(0.45, 0.85)
        slab_plate(p.aerial, x + px * off, tall * 0.42, z + pz * off, own.uniform(1.6, 2.9), tall * 1.25, own.uniform(0.2, 0.36),
                   angle + own.uniform(-0.35, 0.35), lean, seed * 53 + n, tint=own.uniform(0.95, 1.12))
        if n % 3 == 0:
            slab_plate(p.aerial, x - px * off * 1.6, tall * 0.12, z - pz * off * 1.6, own.uniform(1.0, 1.8), tall * 0.5, 0.2,
                       angle + own.uniform(-0.8, 0.8), -lean * 1.35, seed * 59 + n, tint=1.15)
        if n % 2 == 0 and tall > 0.8:
            S.core(p, x, z, 1.5, 1.5, -0.1, min(tall * 0.72, 1.35), "rock", inset=0.3)
    return h


def press_long(f, p):
    """A long ridge of one crest."""
    h = ridge_line(f, p, [(-1.5, -13.0), (1.0, -5.0), (-1.0, 2.0), (1.8, 13.0)], 1001, 2.1, gaps=((0.42, 0.55),))
    return legal(h * f.window(2.0), f)


def press_short(f, p):
    h = ridge_line(f, p, [(2.0, -8.0), (-0.5, -2.0), (-1.8, 8.0)], 1002, 2.5)
    return legal(h * f.window(2.0), f)


def press_pair(f, p):
    """Two crests and a lane between them: a way one is led along."""
    h = ridge_line(f, p, [(-6.5, -13.0), (-4.0, -4.0), (-6.0, 4.0), (-3.5, 13.0)], 1003, 2.4, gaps=((0.62, 0.74),))
    h = h + ridge_line(f, p, [(4.0, -13.0), (6.5, -5.0), (3.5, 3.0), (5.5, 13.0)], 1004, 2.0, gaps=((0.2, 0.33),))
    h = h - 0.35 * np.maximum(1.0 - (near(f, [(-0.5, -14.0), (0.5, 14.0)]) / 3.5) ** 2, 0.0)
    lumps(p.aerial, [(x, 0.0, z) for x, z in ((0.8, -7.0), (-1.2, 1.5), (1.0, 9.0))], 1005)
    return legal(h * f.window(2.0), f)


# ---------------------------------------------------------------------------------------------------------
# Dunes of blown salt: long on the side the wind comes from (-x), short and steep on the other
# ---------------------------------------------------------------------------------------------------------

def dune_height(f, cx, cz, high, half, windward, horn, seed):
    z = (f.Z - cz) / half
    across = np.clip(1.0 - z * z, 0.0, 1.0)
    tall = high * across ** 0.75
    crest = cx + horn * z * z + 0.9 * f.noise(seed, 9.0, 2)
    u = f.X - crest
    up = lb.smoothstep(1.0 + u / windward)
    down = np.clip(1.0 - u / np.maximum(tall / 0.55, 0.6), 0.0, 1.0)
    return tall * np.where(u < 0.0, up, down ** 1.15)


def dune(seed, dunes, drifts=()):
    def build(f, p):
        h = np.zeros_like(f.X)
        for n, (cx, cz, high, half, windward, horn) in enumerate(dunes):
            h = lb.smooth_max(h, dune_height(f, cx, cz, high, half, windward, horn, seed + n), 0.5) - 0.0
        h = np.where(h < 0.02, 0.0, h)
        own = np.random.RandomState(seed + 9)
        for x, z in drifts:
            lumps(p.aerial, [(x + own.uniform(-1, 1), 0.0, z + own.uniform(-1, 1)) for _ in range(3)], seed + int(x) % 50 + 11,
                  tint=1.2)
        return legal(h * f.window(2.5), f, 0.55)
    return build


# ---------------------------------------------------------------------------------------------------------
# Terraces and rims
# ---------------------------------------------------------------------------------------------------------

def terrace(seed, blobs, steps, step=0.55):
    """Salt laid down sill by sill: every level flat and dished behind a raised lip."""
    def build(f, p):
        t = np.full_like(f.X, 1e9)
        for n, (cx, cz, rx, rz, ang) in enumerate(blobs):
            t = lb.smooth_min(t, f.blob_t(cx, cz, rx, rz, ang, 0.22, seed + n), 0.25)
        wob = 0.1 * f.noise(seed + 30, 7.0, 3)
        level = np.clip((1.05 - t + wob) * steps * 1.25, 0.0, steps)
        whole = np.floor(level)
        part = level - whole
        rise = lb.smoothstep(part / 0.22)
        h = step * np.where(whole >= steps, steps, whole + rise)
        h = np.where(level <= 0.0, 0.0, h)
        # The lip that holds the water back, at the head of every riser.
        lip = np.exp(-((part - 0.3) / 0.12) ** 2) * np.where((level > 0.1) & (level < steps - 0.05), 1.0, 0.0)
        h = h + 0.2 * lip + 0.03 * f.noise(seed + 31, 2.5, 2)
        own = np.random.RandomState(seed + 7)
        jj, ii = np.nonzero((lip > 0.85) & (f.edge > 2.0))
        h = legal(h * f.window(2.0), f, 0.58)
        if len(jj):
            spots = []
            for k in own.choice(len(jj), min(int(len(jj) * 0.06) + 6, len(jj)), replace=False):
                spots.append((float(f.X[jj[k], ii[k]]), float(h[jj[k], ii[k]]) - 0.08, float(f.Z[jj[k], ii[k]])))
            lumps(p.aerial, spots, seed + 8, size=(0.14, 0.42), tint=1.25)
        return h
    return build


def pool(seed, blobs, depth=0.7, islands=(), level=-0.3, stones=(), rim=0.26):
    """Brine lying in a shallow pan: a crusted lip stands round it."""
    def build(f, p):
        sd = np.full_like(f.X, 1000.0)
        for n, (cx, cz, rx, rz, ang) in enumerate(blobs):
            t = f.blob_t(cx, cz, rx, rz, ang, 0.2, seed + n)
            sd = lb.smooth_min(sd, (t - 1.0) * math.sqrt(rx * rz), 1.4)
        inner = np.maximum(-sd, 0.0)
        outer = np.maximum(sd, 0.0)
        h = np.where(sd < 0, level - depth * lb.smoothstep(inner / 3.0), level * (1.0 - lb.smoothstep(outer / 1.4)))
        broken = np.clip(0.75 + 1.2 * f.noise(seed + 40, 3.5, 2), 0.2, 1.4)
        h = h + rim * broken * np.exp(-((sd - 1.7) / 0.8) ** 2)
        h = np.where(sd >= 0, np.maximum(h, level), h)
        for n, (cx, cz, rx, rz, ang, top) in enumerate(islands):
            t = f.blob_t(cx, cz, rx, rz, ang, 0.2, seed + 20 + n)
            bed = level - depth
            h = lb.smooth_max(h, bed + (top - bed) * lb.PROFILE(np.clip(t, 0.0, 1.0)), 0.3)
        h = legal(h * f.window(1.6), f, 0.5)
        own = np.random.RandomState(seed + 5)
        jj, ii = np.nonzero((np.abs(sd - 0.5) < 0.45) & (f.edge > 2.0))
        if len(jj):
            spots = []
            for k in own.choice(len(jj), min(len(jj) // 9 + 4, len(jj)), replace=False):
                spots.append((float(f.X[jj[k], ii[k]]) + own.uniform(-0.4, 0.4), float(h[jj[k], ii[k]]) - 0.05,
                              float(f.Z[jj[k], ii[k]]) + own.uniform(-0.4, 0.4)))
            lumps(p.aerial, spots, seed + 6, size=(0.15, 0.5), tint=1.3)
        for n, (x, z, s, high) in enumerate(stones):
            # A stone of the ancients that was under the sea and is half under the brine yet.
            S.carved_stone(p.aerial, x, z, s, s * 0.8, high, seed + 60 + n, yaw=own.uniform(0, 3.1), faces=600, salt=0.8)
            S.core(p, x, z, s * 0.55, s * 0.55, -1.4, high * 0.7, "native_stone")
        return h
    return build


def basin(seed, rx, rz, deep=1.35, brine=None):
    """Ground that sank as the water left: two benches down to a floor of cracked plates."""
    def build(f, p):
        t = f.blob_t(0.0, 0.0, rx, rz, 15.0, 0.2, seed)
        d = (1.0 - t) * min(rx, rz)  # metres inside the rim
        h = -0.55 * deep * lb.smoothstep(d / 1.3) - 0.45 * deep * lb.smoothstep((d - 3.4) / 1.3)
        h = h + 0.22 * np.exp(-((d + 0.6) / 0.7) ** 2) * np.clip(0.8 + f.noise(seed + 2, 4.0, 2), 0.0, 1.3)
        if brine is not None:
            h = h - 0.45 * lb.smoothstep((d - 5.5) / 2.5)
        h = h + 0.05 * f.noise(seed + 3, 3.0, 2) * lb.smoothstep(d / 2.0)
        h = np.maximum(h, -1.45 if brine is None else brine - 1.45)
        h = legal(h * f.window(2.0), f, 0.55)
        own = np.random.RandomState(seed + 4)
        # Plates of crust that broke off the benches and lie on them.
        for n in range(int(rx * rz * 0.16)):
            a = own.uniform(0, 2 * math.pi)
            k = own.choice((0.93, 0.62)) + own.uniform(-0.05, 0.05)
            x, z = math.cos(a) * rx * k, math.sin(a) * rz * k
            ix, iz = int(round(x + f.w * 5)), int(round(z + f.d * 5))
            if 2 <= ix < f.nx - 2 and 2 <= iz < f.nz - 2:
                slab_plate(p.aerial, x, float(h[iz, ix]) + 0.12, z, own.uniform(0.9, 2.2), own.uniform(0.8, 1.6), 0.18,
                           a + math.pi / 2, math.pi / 2 - own.uniform(0.1, 0.55), seed * 61 + n, tint=1.15)
        return h
    return build


def hummock(seed, rise, rx, rz, plates=7):
    """A swell the crust has broken over."""
    def build(f, p):
        h = f.blob(0.0, 0.0, rx, rz, seed % 180, rise, warp=0.2, seed=seed)
        h = legal(h * f.window(1.6), f, 0.5)
        own = np.random.RandomState(seed + 1)
        for n in range(plates):
            a = 2 * math.pi * n / plates + own.uniform(-0.3, 0.3)
            k = own.uniform(0.25, 0.62)
            x, z = math.cos(a) * rx * k, math.sin(a) * rz * k
            ix, iz = int(round(x + f.w * 5)), int(round(z + f.d * 5))
            slab_plate(p.aerial, x, float(h[iz, ix]) + 0.16, z, own.uniform(1.1, 2.4), own.uniform(0.8, 1.5), 0.2,
                       a + math.pi / 2, own.uniform(0.55, 1.25), seed * 67 + n, tint=1.1)
        return h
    return build


def shelf(f, p):
    """A step of bare salt rock across the floor, broken where it can be walked up."""
    wob = 2.2 * f.noise(1201, 11.0, 2)
    z = f.Z + wob
    h = 1.3 * lb.smoothstep((z + 1.0) / 2.6) * (1.0 - lb.smoothstep((z - 1.0) / 8.0))
    h = h * (1.0 - 0.0 * f.X)
    h = legal(h * f.window(3.0, 1.5), f, 0.6)
    own = np.random.RandomState(1202)
    for n, x in enumerate(np.arange(-12.5, 13.0, 2.1)):
        if -3.0 < x < 3.0:
            continue  # the way up
        i = int(round(x + f.w * 5))
        j = int(np.argmax(h[:, i] > 0.55))
        if j <= 1:
            continue
        zz = float(f.Z[j, i])
        S.chunk(p.aerial, float(x), 0.45, zz - 0.2, own.uniform(2.0, 2.8), own.uniform(0.75, 1.05), own.uniform(1.0, 1.5),
                own.uniform(-0.18, 0.18), 1210 + n, "rock", tilt=own.uniform(-0.1, 0.1), chips=3)
        S.chunk(p.aerial, float(x) + own.uniform(-0.6, 0.6), 0.14, zz - own.uniform(0.9, 1.7), own.uniform(0.5, 1.2), 0.3, 0.7,
                own.uniform(0, 3.1), 1260 + n, "rock", tilt=own.uniform(-0.4, 0.4), tint=1.2)
    return h


# ---------------------------------------------------------------------------------------------------------
# The cliffs of the dried shore
# ---------------------------------------------------------------------------------------------------------

def cliff(seed, spans, foot=1.0, faces=5200):
    """A stretch of the old shore's face, looking +z: beds of salt and silt one on another, the lowest eaten back by
    the water that is gone. `spans`: (x, half length, z, half depth, height) of its parts."""
    def build(f, p):
        own = np.random.RandomState(seed)
        half_x, half_z = f.w * 5.0, f.d * 5.0
        top = max(s[4] for s in spans)
        b = S.ground_block((-half_x + 0.6, -half_z + 0.6, -0.6), (half_x - 0.6, half_z - 0.6, top + 0.8), 0.2)
        # Blender's y is the other way from the piece's z, so the face looks -y here.
        for n, (x, hx, z, hz, high) in enumerate(spans):
            y = -z
            beds = [(0.0, high * 0.2, 0.55), (high * 0.2, high * 0.55, 0.0), (high * 0.55, high * 0.8, 0.45), (high * 0.8, high, 0.95)]
            for k, (z0, z1, back) in enumerate(beds):
                shift = own.uniform(-0.3, 0.3)
                b.melt([st.slab((x + shift, y + back / 2, (z0 + z1) / 2), (hx - 0.25 * k + own.uniform(-0.2, 0.2), hz - back / 2,
                                (z1 - z0) / 2 + 0.06), soft=0.12)], 0.08)
            # Buttresses the sea could not take down, and the caps they carry.
            px = x - hx + own.uniform(1.6, 2.8)
            while px < x + hx - 1.2:
                level = own.uniform(0.55, 0.92) * high
                b.melt(st.root([(px, y - hz * 0.82, -0.4, own.uniform(1.3, 1.9)), (px + own.uniform(-0.3, 0.3), y - hz * 0.6, level * 0.45,
                                 own.uniform(0.7, 1.0)), (px + own.uniform(-0.5, 0.5), y - hz * 0.55, level, own.uniform(0.9, 1.3))], 3),
                       0.25)
                px += own.uniform(3.6, 5.4)
            for i in range(max(int(hx * 0.45), 2)):
                px = x + own.uniform(-hx, hx) * 0.85
                b.melt([st.rock((px, y - hz * own.uniform(0.2, 0.75), high * own.uniform(0.86, 1.0)), (own.uniform(1.3, 2.6),
                                 own.uniform(1.0, 1.9), own.uniform(0.5, 1.0)), seed * 11 + n * 50 + i)], 0.06)
                b.cut([st.rock((x + own.uniform(-hx, hx), y - hz * own.uniform(0.3, 1.0), high * own.uniform(0.95, 1.12)),
                               (own.uniform(1.4, 2.8), own.uniform(1.2, 2.2), own.uniform(0.7, 1.4)), seed * 17 + n * 50 + i)], 0.1)
        # Its skyline: every part weathered down towards one end or the other, never a flat top.
        for n, (x, hx, zz, hz, high) in enumerate(spans):
            lean = own.choice((-1.0, 1.0))
            fall = own.uniform(0.18, 0.34)
            b.cut([st.rock((x + lean * hx, -zz, high + 0.3), (hx * own.uniform(0.8, 1.2), hz * 1.7, high * fall), seed * 23 + n,
                           planes=9)], 0.15)
            b.cut([st.rock((x - lean * hx * own.uniform(0.2, 0.7), -zz - hz * 0.5, high + 0.2), (hx * 0.3, hz, high * 0.16),
                           seed * 29 + n, planes=9)], 0.1)
        # The partings between the beds and the clefts down the face.
        for level in (0.2, 0.37, 0.55, 0.8):
            z = top * level + own.uniform(-0.2, 0.2)
            for n, (x, hx, zz, hz, high) in enumerate(spans):
                if z < high - 0.5:
                    b.cut([st.slab((x, -zz - hz, z), (hx + 0.5, 0.55, 0.09), soft=0.03)], 0.06)
        for n in range(int(half_x * 0.5)):
            px = own.uniform(-half_x + 3, half_x - 3)
            b.crack((px, 0.0, top * 0.5), (1.0, own.uniform(-0.25, 0.25), own.uniform(-0.2, 0.2)), wide=own.uniform(0.12, 0.3),
                    deep=1.1, wander=0.5, seed=seed + 70 + n, low=(px - 2.5, -half_z, 0.0), high=(px + 2.5, half_z, top + 1),
                    size=1.6)
        b.chisel(int(half_x * 14), size=1.6, depth=(0.04, 0.12), seed=seed + 2)
        b.chips(int(half_x * 2), (0.35, 0.8), seed=seed + 3)
        b.d += 0.05 * b.noise(1.1, seed + 4)
        S.footing(b, -0.3)
        S.sculpted(p.aerial, b, faces, "rock", tone=0.86, salt=0.4)
        for x, hx, z, hz, high in spans:
            S.core(p, x, z - 0.35, hx * 2 - 2.6, hz * 2 - 2.6, -0.1, high * 0.5, "rock")
        # What has come off it and lies at its foot.
        for x, hx, z, hz, high in spans:
            for i in range(int(hx * 0.9)):
                px = x + own.uniform(-hx, hx)
                pz = z + hz + own.uniform(0.0, 1.6)
                s = own.uniform(0.25, 1.1) * foot
                if pz + s > half_z - 0.3 or abs(px) + s > half_x - 0.3:
                    continue
                S.chunk(p.aerial, px, s * 0.28, pz, s * own.uniform(1.0, 1.7), s * 0.75, s, own.uniform(0, 3.1),
                        seed * 13 + i, "rock", tilt=own.uniform(-0.4, 0.4), chips=3)
            S.drift(p.aerial, x, z + hz * 0.75, hx * 0.95, hz * 0.6, 0.45, seed + int(hx), 0.0, 13)
            S.drift(p.aerial, x, z - hz * 0.7, hx * 0.9, hz * 0.7, 0.8, seed + 2 + int(hx), 0.0, 13)
        return np.zeros_like(f.X)
    return build


def register(salt_blocks, add):
    global S
    S = salt_blocks
    add("sw_press_long", (1, 3), 1.0, ["rocks", "salt_press"], press_long)
    add("sw_press_short", (1, 2), 1.0, ["rocks", "salt_press"], press_short)
    add("sw_press_pair", (2, 3), 1.0, ["structure", "salt_lane"], press_pair)
    add("sw_dune_a", (2, 2), 1.0, ["terrain", "salt_dune"], dune(1011, [(1.0, 0.0, 2.6, 9.0, 8.0, 3.0)], [(6.0, -5.0)]))
    add("sw_dune_b", (3, 2), 1.0, ["terrain", "salt_dune"],
        dune(1012, [(3.0, -1.0, 3.3, 9.5, 14.0, 4.5), (-7.0, 3.0, 1.5, 6.5, 6.0, 2.5)], [(10.0, -4.0), (-10.0, 6.0)]))
    add("sw_dune_c", (2, 2), 1.0, ["terrain", "salt_dune"],
        dune(1013, [(-3.0, -3.0, 1.7, 6.5, 6.0, 2.5), (4.0, 3.5, 2.1, 6.0, 7.0, 2.0)], [(2.0, -6.0)]))
    add("sw_dune_long", (2, 4), 1.0, ["terrain", "salt_dune_long"],
        dune(1014, [(2.0, -8.0, 2.8, 12.0, 10.0, 1.5), (-1.0, 9.0, 2.2, 10.0, 9.0, -1.0)], [(7.0, 2.0)]))
    add("sw_terrace_a", (3, 3), 1.0, ["terrain", "salt_terrace"],
        terrace(1021, [(-2.0, -1.0, 11.0, 9.5, 20.0), (6.0, 6.0, 7.0, 6.0, -30.0)], 3))
    add("sw_terrace_b", (4, 3), 1.0, ["terrain", "salt_terrace"],
        terrace(1022, [(-6.0, 2.0, 13.0, 10.0, -15.0), (8.0, -3.0, 10.0, 8.0, 35.0)], 4, 0.5))
    add("sw_pool_a", (2, 2), 1.0, ["terrain", "salt_pool"], pool(1031, [(0.0, 0.0, 6.5, 5.0, 25.0), (3.0, 2.5, 3.5, 3.0, 0.0)]), -0.3)
    add("sw_pool_b", (3, 3), 1.0, ["terrain", "salt_pool"],
        pool(1032, [(-3.0, -2.0, 8.5, 6.5, -20.0), (5.0, 4.0, 6.0, 5.0, 40.0)], 0.9, islands=[(-4.0, -1.0, 2.6, 2.0, 30.0, 0.25)]), -0.3)
    add("sw_pool_c", (1, 2), 1.0, ["terrain", "salt_pool_small"], pool(1033, [(0.0, -2.0, 2.4, 4.0, 10.0), (0.5, 4.0, 1.8, 3.0, -20.0)], 0.55),
        -0.3)
    add("sw_pool_d", (4, 4), 1.0, ["terrain", "salt_lake"],
        pool(1034, [(-4.0, -3.0, 13.0, 10.0, 15.0), (7.0, 6.0, 9.0, 8.0, -25.0), (6.0, -9.0, 6.0, 4.5, 50.0)], 1.0,
             islands=[(-6.0, 0.0, 3.6, 2.8, 20.0, 0.35), (5.0, 3.0, 2.2, 2.6, -40.0, 0.2)],
             stones=[(-9.0, -7.0, 1.5, 2.2), (-2.0, -5.0, 1.8, 1.3), (2.5, 9.0, 1.3, 3.1)]), -0.3)
    add("sw_basin_a", (3, 3), 1.0, ["terrain", "salt_basin"], basin(1041, 12.0, 10.5))
    add("sw_basin_b", (4, 4), 1.0, ["terrain", "salt_basin"], basin(1042, 16.5, 15.0, 1.3, brine=-1.2), -1.2)
    add("sw_hummock_a", (1, 1), 1.0, ["terrain", "salt_hummock"], hummock(1051, 1.0, 3.8, 3.2))
    add("sw_hummock_b", (1, 1), 1.0, ["terrain", "salt_hummock"], hummock(1052, 0.7, 3.2, 3.9, 5))
    add("sw_swell", (2, 2), 1.0, ["terrain", "salt_hummock"], hummock(1053, 2.0, 8.5, 7.0, 11))
    add("sw_shelf", (3, 2), 1.0, ["terrain", "salt_shelf"], shelf)
    add("sw_cliff_a", (4, 2), 1.0, ["rocks", "salt_cliff"],
        cliff(1061, [(-11.0, 7.0, -1.0, 4.6, 11.0), (0.5, 6.0, -2.4, 4.4, 14.5), (11.5, 6.4, -0.6, 4.0, 8.0)], faces=7600))
    add("sw_cliff_b", (3, 2), 1.0, ["rocks", "salt_cliff"],
        cliff(1062, [(-5.5, 7.0, -0.6, 4.6, 9.0), (6.0, 6.2, -2.0, 4.2, 12.0)], faces=6000))
    add("sw_cliff_c", (2, 2), 1.0, ["rocks", "salt_cliff"], cliff(1063, [(-0.5, 7.2, -1.2, 4.4, 6.0)], faces=3400))
