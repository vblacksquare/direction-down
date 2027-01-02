"""The trees of the Warm Mire: pale drowned trunks that stand on stilt roots, split open and hollow, with shelf fungi
on them and ragged moss hanging from their boughs. Also their stumps, fallen logs and the roots that arch over a way.
mire_blocks.py and mire_shapes.py build with them; the wood and leaf cards are the tree kit's (tree_kit.py).

The collision boxes of the Mire are laid by core_box() and box_limb(), inside the wood. Whatever shape the wood is
given here, it has to close those boxes in (their corners are 0.88 of a limb's radius from its axis).

Wood goes into props.aerial (solid to players as drawn); leaves and moss carry the kit's leaf material, which the
builder splits into a node of its own that is not solid.
"""

import math

import numpy as np

import level_blocks as lb
import tree_kit as tk

FOOT = -1.3  # under the bed of the bog: how deep what stands in the water goes
WATER = -0.35
# The dark of a mouth or a knot hole: a material without UVs of its own ("bone").
HOLLOW = (0.075, 0.055, 0.036)


def dry_ground(_x, _z):
    return 0.0


def wet_ground(_x, _z):
    return WATER


def ground_of(wet):
    return wet_ground if wet else dry_ground


def _v(p):
    return np.array(p, float)


def _out(a):
    return np.array([math.cos(a), 0.0, math.sin(a)])


# ---------------------------------------------------------------------------------------------------------
# Collision
# ---------------------------------------------------------------------------------------------------------

def core_box(p, x, z, r, y0, y1):
    """The collision inside a limb: boxes (and their own faces, hidden in the wood) well inside the radius r. None is
    as wide as a place to stand (Level.HIGH_SIZE), or a chest could be put on top of it, inside the wood."""
    half = 0.62 * r
    strips = max(1, int(math.ceil(2 * half / 1.36)))
    wide = 2 * half / strips
    for i in range(strips):
        p.solid_box(x - half + wide * (i + 0.5), z, wide, 2 * half, y0, y1, "bone", tint=0.3)


def box_limb(p, pts, radii, foot=-0.1, reach=2.6):
    """Boxes inside a limb wherever it is low enough to be walked into."""
    for a, b, ra, rb in zip(pts[:-1], pts[1:], radii[:-1], radii[1:]):
        length = math.dist(a, b)
        steps = max(1, int(math.ceil(length / max(1.1 * min(ra, rb), 0.45))))
        for i in range(steps):
            t = (i + 0.5) / steps
            x, y, z = (a[k] + (b[k] - a[k]) * t for k in range(3))
            r = ra + (rb - ra) * t
            if y - r > reach or r < 0.2:
                continue
            top = y + 0.62 * r
            if top - foot < 0.2:
                continue
            core_box(p, x, z, r, foot, min(top, reach + 0.6))


# ---------------------------------------------------------------------------------------------------------
# Wood, moss and fungi
# ---------------------------------------------------------------------------------------------------------

def wood(m, pts, radii, seed, sides, depth=0.16, ground=dry_ground, smooth=False, step=None, shade=1.0, shade0=None,
         cap0=None, cap1="point", twist=0.3, mat=tk.DEAD):
    """A limb of bleached wood (tree_kit.tube)."""
    return tk.tube(m, pts, radii, seed, sides, mat, depth, twist=twist, shade=shade, cap0=cap0, cap1=cap1, step=step,
                   ground=ground, smooth=smooth, shade0=shade0)


def drape(m, pts, drop, seed, light=1.0, lowest=0.4):
    """A ragged curtain of moss hung along a limb: one card under each of its spans, deeper here than there."""
    rng = np.random.RandomState(seed)
    u0, u1 = tk.MOSS
    hue = rng.uniform()
    pts = [_v(q) for q in pts]
    for a, b in zip(pts[:-1], pts[1:]):
        flat = b - a
        flat[1] = 0.0
        long = float(np.linalg.norm(flat))
        if long < 0.15:
            continue
        side = np.array([-flat[2], 0.0, flat[0]]) / long
        parts = max(1, int(round(long / max(drop * 0.8, 0.5))))
        for i in range(parts):
            p0 = a + (b - a) * (i / parts)
            p1 = a + (b - a) * ((i + 1.0) / parts)
            d = min(drop * rng.uniform(0.55, 1.25), max(min(p0[1], p1[1]) - lowest, 0.0))
            if d < 0.25:
                continue
            sag = side * rng.uniform(-0.18, 0.18) * d
            low0 = p0 + sag - (0.0, d * rng.uniform(0.8, 1.15), 0.0)
            low1 = p1 + sag - (0.0, d * rng.uniform(0.8, 1.15), 0.0)
            wide = min(np.linalg.norm(p1 - p0) / max(d, 0.1) * 2.0, 1.0) * (u1 - u0)
            from_u = u0 + rng.uniform(0.0, max(u1 - u0 - wide, 0.0))
            ua, ub = (from_u, from_u + wide) if rng.uniform() < 0.5 else (from_u + wide, from_u)
            tk._card(m, [p0, p1, low1, low0], [(ua, 0.02), (ub, 0.02), (ub, 1.0), (ua, 1.0)], [side + (0.0, 0.5, 0.0)] * 4,
                     [(0.9 * light, 0.0, hue), (0.9 * light, 0.0, hue), (0.62 * light, 0.9, hue), (0.62 * light, 0.9, hue)])


def beard(m, at, length, width, seed, light=1.0, lowest=0.4):
    """A hank of moss hung from one spot, its end kept `lowest` over the ground."""
    tk.hang(m, at, min(length, max(at[1] - lowest, 0.0)), width, seed, light)


def weeping(m, centre, radius, seed, light=1.0, lowest=2.0, cards=1.0, strands=1.0):
    """A willow-like head of moss: a low mound of it on a bough, and long hanks that pour down all round."""
    rng = np.random.RandomState(seed)
    c = _v(centre)
    tk.pad(m, c, radius, radius * 0.72, seed + 1, light, int(round((11 + radius * 5) * cards)), core=False,
           size=radius * 0.9, hue=0.75)
    tk.heart(m, c - (0.0, radius * 0.15, 0.0), radius * 0.45, radius * 0.35, seed + 2, 0.4 * light)
    count = int(round((10 + radius * 7) * strands))
    for i in range(count):
        a = 2 * math.pi * (i + rng.uniform(-0.4, 0.4)) / count
        far = radius * (rng.uniform(0.75, 1.08) if i % 3 else rng.uniform(0.2, 0.6))
        at = c + _out(a) * far + (0.0, radius * (0.5 - 0.55 * (far / radius) ** 2) * rng.uniform(0.3, 0.9), 0.0)
        beard(m, at, radius * rng.uniform(0.9, 2.3), radius * rng.uniform(0.32, 0.6), seed + 3 + i,
              light * rng.uniform(0.8, 1.1), lowest)


def shelf(m, at, angle, radius, seed):
    """One bracket fungus that grows out of the wood at `at` towards `angle`: a thick half plate, pale at its lip. It is
    drawn with the tan wood of a break (its colour: shade, near the ground, tone)."""
    rng = np.random.RandomState(seed)
    c = _v(at)
    out, side = _out(angle), _out(angle + math.pi / 2)
    thick = radius * rng.uniform(0.26, 0.36)
    tone = rng.uniform(0.3, 0.9)
    steps = 5

    def vert(q, shade):
        i = m.vert(q, (shade, 0.0, tone))
        m.raw.add(i)
        return i

    def uv(q):
        return (0.5 + q[0] * 0.9, 0.5 + q[2] * 0.9)

    rim, low = [], []
    for i in range(steps + 1):
        f = math.pi * i / steps
        wave = 1.0 + 0.14 * math.sin(f * 5.0 + rng.uniform(0, 6.28))
        q = c + (side * math.cos(f) + out * math.sin(f) * 0.95) * radius * wave - (0.0, radius * 0.1 * math.sin(f), 0.0)
        rim.append((vert(q, 1.0), uv(q)))
        low.append((vert(q - (0.0, thick * 0.55, 0.0), 0.35), uv(q)))
    crown = (vert(c + (0.0, radius * 0.18, 0.0), 0.45), uv(c))
    belly = (vert(c - (0.0, thick * 1.5, 0.0), 0.0), uv(c))

    def face(a, b, d):
        _face(m, (a[0], b[0], d[0]), (a[1], b[1], d[1]), tk.END, False)

    for i in range(steps):
        face(crown, rim[i], rim[i + 1])
        face(belly, low[i + 1], low[i])
        face(rim[i], low[i], low[i + 1])
        face(rim[i], low[i + 1], rim[i + 1])


def fungi(m, axis, radius_of, angle, y, size, count, seed):
    """A cluster of shelf fungi, one over another, on a trunk of radius `radius_of(y)` about `axis(y)`."""
    rng = np.random.RandomState(seed)
    for i in range(count):
        a = angle + rng.uniform(-0.45, 0.45)
        yy = y + i * size * 0.5 + rng.uniform(-0.15, 0.15) * size
        x, z = axis(yy)
        at = np.array([x, yy, z]) + _out(a) * radius_of(yy) * 0.9
        shelf(m, at, a, size * rng.uniform(0.6, 1.0), seed + 1 + i)


def knot(m, axis, radius_of, angle, y, size, seed):
    """A hole in the trunk: a dark, ragged oval on its face, in a lip of wood."""
    rng = np.random.RandomState(seed)
    x, z = axis(y)
    out, side = _out(angle), _out(angle + math.pi / 2)
    c = np.array([x, y, z]) + out * radius_of(y) * 1.07
    ring = []
    for k in range(7):
        f = 2 * math.pi * k / 7
        q = c + side * math.cos(f) * size * rng.uniform(0.4, 0.6) + (0.0, math.sin(f) * size * rng.uniform(0.8, 1.2), 0.0)
        ring.append(m.vert(q - out * size * 0.12, HOLLOW))
    mid = m.vert(c + out * size * 0.1, HOLLOW)
    for k in range(7):
        m.tri(mid, ring[k], ring[(k + 1) % 7], "bone", 1.0, c - out)


def gash(m, axis, radius_of, angle, y0, y1, width, seed):
    """The hollow seen from outside: a tall ragged cleft, dark inside, its torn lips standing proud of the face."""
    rng = np.random.RandomState(seed)
    rows = 7
    # Across the cleft: (side, in half widths; how far out, in radii).
    section = ((-2.1, 0.96), (-1.15, 1.2), (-0.7, 1.15), (0.0, 1.09), (0.7, 1.15), (1.15, 1.2), (2.1, 0.96))
    grid = []
    for i in range(rows):
        f = i / (rows - 1)
        y = y0 + (y1 - y0) * f
        x, z = axis(y)
        r = radius_of(y)
        half = width * max(math.sin(math.pi * (0.04 + 0.92 * f)) ** 0.7, 0.12) * rng.uniform(0.7, 1.2) / 2
        turn = angle + 0.14 * math.sin(f * 4.0 + seed) + rng.uniform(-0.04, 0.04)
        row = []
        for k, (across, far) in enumerate(section):
            a = turn + across * half / r
            q = np.array([x, y + rng.uniform(-0.08, 0.08), z]) + _out(a) * r * far
            if 2 <= k <= 4:
                row.append(m.vert(q, HOLLOW))
            else:
                i_ = m.vert(q, (0.95 if k in (1, 5) else 0.55, 0.0, 0.55))
                m.raw.add(i_)
                row.append(i_)
        grid.append(row)
    for i in range(rows - 1):
        x, z = axis(y0 + (y1 - y0) * (i + 0.5) / (rows - 1))
        centre = (x, y0 + (y1 - y0) * (i + 0.5) / (rows - 1), z)
        for k in range(len(section) - 1):
            a, b, c, d = grid[i][k], grid[i][k + 1], grid[i + 1][k + 1], grid[i + 1][k]
            for tri in ((a, b, c), (a, c, d)):
                if 2 <= k <= 3:
                    m.tri(tri[0], tri[1], tri[2], "bone", 1.0, centre)
                else:
                    n = len(m.f)
                    m.uv[n] = tuple((0.5 + 0.6 * m.v[v][0], m.v[v][1] / 2.0) for v in tri)
                    m.tri(tri[0], tri[1], tri[2], tk.END if k in (1, 4) else tk.DEAD, 1.0, centre)
                    if m.f[n][1] != tri[1]:
                        m.uv[n] = (m.uv[n][0], m.uv[n][2], m.uv[n][1])


# ---------------------------------------------------------------------------------------------------------
# The hollow trunk
# ---------------------------------------------------------------------------------------------------------

def _face(m, ids, uvs, mat, smooth=True):
    n = len(m.f)
    m.uv[n] = tuple(uvs)
    if smooth:
        m.smooth.add(n)
    m.tri(ids[0], ids[1], ids[2], mat)


def _turned(m, ids, uvs, mat, smooth=True):
    """A face of the shell: its columns run the other way round than those of tree_kit.tube, so the other winding."""
    _face(m, ids[::-1], uvs[::-1], mat, smooth)


def shell(m, axis, radius_of, levels, sides, seed, top, ground=dry_ground, slit=None, twist=0.05, depth=0.17,
          wall=0.22, inside_from=None, shade_of=None, boxed=None, floor=None):
    """The wall of a hollow trunk: `levels` of rings up to a torn top (`top[k]` per column), ridged and twisted, split
    by a slit (`slit` = (column angle, foot of the slit, half width at the top)), dark inside, pale where it broke.
    `boxed` = (height, radius): up to that height the face stays at least so far out, to close in the boxes.
    Returns a function (column angle, y) -> the point on its face."""
    rng = np.random.RandomState(seed)
    ridge = np.array([(0.55 if k % 2 == 0 else -0.5) + rng.uniform(-0.35, 0.35) for k in range(sides)])
    phase = rng.uniform(0, 6.28)
    tone = rng.uniform(0.3, 0.8)
    mean = radius_of(levels[len(levels) // 2])
    reps = max(1, int(round(2 * math.pi * mean * 1.1 / tk.TILE[0])))
    vlen = float(np.clip(2 * math.pi * mean / reps * tk.TILE[1] / tk.TILE[0], 0.9, 5.0))
    u0, v0 = rng.uniform(), rng.uniform()
    last = len(levels)  # the index of the torn top ring

    def height(i, k):
        return levels[i] if i < last else top[k % sides]

    least = 1.0 / math.cos(math.pi / sides)

    def place(a, y, scale, face_of=True):
        x, z = axis(y)
        turn = a + twist * y
        far = radius_of(min(y, levels[-1])) * scale
        if boxed and face_of and y <= boxed[0]:
            far = max(far, boxed[1] * least)
        q = np.array([x, y, z]) + _out(turn) * far
        return tk.held((x, y, z), q) if face_of else q

    def dark(q):
        # The inside of the wall: the same wood, never lit.
        i = m.vert(q, (0.0, 0.0, tone))
        m.raw.add(i)
        return i

    def colour(q, shade):
        near = float(np.clip(1.0 - (q[1] - ground(q[0], q[2])) / 1.7, 0.0, 1.0))
        i = m.vert(q, (float(np.clip(shade, 0.0, 1.0)), near, tone))
        m.raw.add(i)
        return i

    outer, inner = [], []
    for i in range(last + 1):
        ring, back = [], []
        for k in range(sides):
            y = height(i, k)
            a = 2 * math.pi * k / sides
            wave = math.sin(a * 2 + phase + y * 0.4) * 0.35
            scale = 1.0 + depth * (ridge[k] + wave * 0.4) + 0.03 * rng.uniform(-1, 1)
            shade = (1.0 if ridge[k] > 0 else 0.7) * (shade_of(y) if shade_of else 1.0)
            ring.append(colour(place(a, y, scale), shade))
            back.append(place(a, y, scale * (1.0 - wall), False))
        outer.append(ring)
        inner.append(back)

    first_in = 0
    if inside_from is not None:
        while first_in < last - 1 and levels[first_in] < inside_from:
            first_in += 1
    deep = [[None] * sides for _ in range(last + 1)]
    for i in range(first_in, last + 1):
        for k in range(sides):
            deep[i][k] = dark(inner[i][k])

    def open_face(i, k):
        if slit is None or i < 0 or i >= last:
            return False
        at_angle, from_y, half = slit
        y = (height(i, k) + height(i + 1, k)) / 2
        if height(i, k) < from_y - 0.01:
            return False
        grow = 0.35 + 0.65 * min((y - from_y) / max((levels[-1] - from_y) * 0.7, 0.1), 1.0)
        mid = 2 * math.pi * (k + 0.5) / sides
        away = abs(math.atan2(math.sin(mid - at_angle), math.cos(mid - at_angle)))
        return away <= max(half * grow, math.pi / sides * 1.01)

    def uv(k, i):
        return (u0 + k / sides * reps, v0 + height(i, k) / vlen)

    def lip(a_out, b_out, a_in, b_in):
        """A face of broken wood across the wall, between the two edges."""
        ids = [colour(m.v[a_out], 0.9), colour(m.v[b_out], 0.9), colour(b_in, 0.45), colour(a_in, 0.45)]
        _turned(m, (ids[0], ids[1], ids[2]), ((0.0, 0.2), (0.5, 0.2), (0.5, 0.5)), tk.END, False)
        _turned(m, (ids[0], ids[2], ids[3]), ((0.0, 0.2), (0.5, 0.5), (0.0, 0.5)), tk.END, False)

    for i in range(last):
        for k in range(sides):
            k2 = (k + 1) % sides
            if open_face(i, k):
                continue
            a, b, c, d = outer[i][k], outer[i][k2], outer[i + 1][k2], outer[i + 1][k]
            _turned(m, (a, b, c), (uv(k, i), uv(k + 1, i), uv(k + 1, i + 1)), tk.DEAD)
            _turned(m, (a, c, d), (uv(k, i), uv(k + 1, i + 1), uv(k, i + 1)), tk.DEAD)
            if i >= first_in:
                _turned(m, (deep[i][k], deep[i + 1][k2], deep[i][k2]), (uv(k, i), uv(k + 1, i + 1), uv(k + 1, i)), tk.DEAD)
                _turned(m, (deep[i][k], deep[i + 1][k], deep[i + 1][k2]), (uv(k, i), uv(k, i + 1), uv(k + 1, i + 1)), tk.DEAD)
            # The edges of the slit: wood torn through, from the face to the dark.
            if open_face(i, (k - 1) % sides):
                lip(d, a, inner[i + 1][k], inner[i][k])
            if open_face(i, k2):
                lip(b, c, inner[i][k2], inner[i + 1][k2])
            if open_face(i + 1, k):
                lip(c, d, inner[i + 1][k2], inner[i + 1][k])
            if open_face(i - 1, k):
                lip(a, b, inner[i][k], inner[i][k2])
            if i == last - 1:
                lip(c, d, inner[last][k2], inner[last][k])
    # The dark floor of the hollow.
    x, z = axis(levels[first_in])
    mid = m.vert((x, levels[first_in] - 0.2 if floor is None else floor, z), HOLLOW)
    for k in range(sides):
        m.tri(mid, deep[first_in][k], deep[first_in][(k + 1) % sides], "bone", 1.0, (x, levels[first_in] - 2.0, z))

    def face_at(a, y):
        return place(a, y, 1.0)

    return face_at


def shard(m, base_a, base_b, tip, thick, seed, ground=dry_ground):
    """A plank of torn wood that still stands on the rim of a hollow: its back in bark, its face pale."""
    a, b, t = _v(base_a), _v(base_b), _v(tip)
    n = np.cross(b - a, t - a)
    n /= max(np.linalg.norm(n), 1e-6)
    back = n * thick
    ids = []
    for q, shade in ((a, 0.85), (b, 0.85), (t, 1.0), (a - back, 0.5), (b - back, 0.5)):
        near = float(np.clip(1.0 - (q[1] - ground(q[0], q[2])) / 1.7, 0.0, 1.0))
        i = m.vert(q, (shade, near, 0.6))
        m.raw.add(i)
        ids.append(i)
    a0, b0, t0, a1, b1 = ids
    uv = ((0.0, 0.5), (0.4, 0.5), (0.2, 0.0))
    _face(m, (a0, b0, t0), uv, tk.DEAD, False)
    _face(m, (b1, a1, t0), uv, tk.DEAD, False)
    _face(m, (a1, a0, t0), uv, tk.END, False)
    _face(m, (b0, b1, t0), uv, tk.END, False)


# ---------------------------------------------------------------------------------------------------------
# Roots and boughs
# ---------------------------------------------------------------------------------------------------------

def stilt(m, axis, trunk_r, angle, y0, reach, thick, seed, ground, foot, sides=5, fork=True, moss=True):
    """A root that leaves the trunk at `y0`, arches out on a knee and stands in the ground `reach` from the axis:
    there is daylight between it and the trunk."""
    rng = np.random.RandomState(seed)
    x, z = axis(y0)
    base = np.array([x, 0.0, z])
    side = _out(angle + math.pi / 2)
    wob = rng.uniform(-1, 1, 3)
    span = max(reach - trunk_r, 0.2)

    def at(far, y, shift):
        return base + _out(angle) * far + side * shift * span * 0.22 + (0.0, y, 0.0)

    low = foot - 0.1
    pts = [at(trunk_r * 0.4, y0 + thick * 1.6, 0.0), at(trunk_r * 1.02, y0, wob[0] * 0.4),
           at(trunk_r + span * 0.46, y0 * rng.uniform(0.7, 0.86), wob[1]),
           at(trunk_r + span * 0.78, y0 * rng.uniform(0.28, 0.42), wob[2]), at(reach, low, wob[2] * 0.4)]
    radii = [thick * 1.5, thick * 1.1, thick * 0.92, thick * 0.72, thick * 0.34]
    wood(m, pts, radii, seed, sides, 0.14, ground, cap1="point", twist=0.8, shade0=0.62)
    if fork:
        turn = angle + rng.choice((-1.0, 1.0)) * rng.uniform(0.28, 0.55)
        tip = base + _out(turn) * reach * rng.uniform(0.82, 1.05) + (0.0, low, 0.0)
        knee = (pts[2] + tip) / 2 + (0.0, y0 * 0.16, 0.0)
        wood(m, [pts[2], knee, tip], [thick * 0.72, thick * 0.52, thick * 0.2], seed + 1, max(sides - 1, 3), 0.1,
             ground, cap1="point", twist=0.6)
    return pts


def strand(m, axis, radius_of, angle, turn, y0, y1, thick, seed, ground, sides=5, points=6):
    """A ridge of wood wound up a bole, out of the root that starts it: what makes a trunk look grown, not turned."""
    pts, radii = [], []
    for i in range(points):
        t = i / (points - 1)
        y = y0 + (y1 - y0) * t
        x, z = axis(y)
        a = angle + turn * t
        far = radius_of(y) * (0.98 - 0.14 * t * t)
        pts.append((x + math.cos(a) * far, y, z + math.sin(a) * far))
        radii.append(thick * (1.0 - 0.62 * t))
    wood(m, pts, radii, seed, sides, 0.16, ground, cap0="point", cap1="point", twist=0.9)


def web_root(m, pts, radii, seed, ground, foot, reach, sides=7, width=1.02, ribs=0.0, mat=tk.DEAD, base=None, wall_from=0):
    """A thick root along `pts` that stands on its own flesh: where it has boxes under it (box_limb), a wall of the
    same wood goes down from it into the ground and closes them in. `base`: the half width of that wall at its foot,
    for a limb much wider than its boxes (the players walk under its belly). No wall before the point `wall_from`."""
    rng = np.random.RandomState(seed)
    wide = [r * 1.16 for r in radii]
    wood(m, pts, wide, seed, sides, 0.13, ground, cap0="point", cap1="point", twist=0.5, mat=mat)
    if ribs:
        _ribs(m, pts, radii, seed, ground, foot, reach, width, ribs, base)
    rows = []
    v0 = rng.uniform()
    tone = rng.uniform()
    s = 0.0
    for i, (q, r) in enumerate(zip(pts, radii)):
        if i:
            s += math.dist(q, pts[i - 1])
        a, b = _v(pts[max(i - 1, 0)]), _v(pts[min(i + 1, len(pts) - 1)])
        flat = b - a
        flat[1] = 0.0
        flat /= max(np.linalg.norm(flat), 1e-6)
        across = np.array([-flat[2], 0.0, flat[0]])
        boxed = i >= wall_from and q[1] - r <= reach + 0.3 and r >= 0.2
        bottom = foot if boxed else q[1]
        mid = _v(q)
        row = []
        for sign in (-1.0, 1.0):
            flare = 1.0 + 0.16 * rng.uniform(-1, 1)
            low, waist = width * 1.12 * flare * r, width * 0.94 * flare * r
            if base:
                low = min(base * flare, low)
                waist = min(waist, low * 1.1)
            for y, k, shade in ((q[1], width * r, 0.62), ((q[1] + bottom) / 2, waist, 0.38), (bottom, low, 0.28)):
                at = tk.held((mid[0], y, mid[2]), np.array([mid[0], y, mid[2]]) + across * sign * k)
                near = float(np.clip(1.0 - (y - ground(at[0], at[2])) / 1.7, 0.0, 1.0))
                idx = m.vert(at, (shade, near, tone))
                m.raw.add(idx)
                row.append((idx, (sign * 0.25 + s / 4.0 * 0.0 + y / 2.0, v0 + s / 4.0)))
        rows.append((row, boxed))
    for i, ((r0, b0), (r1, b1)) in enumerate(zip(rows[:-1], rows[1:])):
        if i < wall_from or not (b0 or b1):
            continue
        for first, flip in ((0, False), (3, True)):
            for j in range(2):
                a, b, c, d = r0[first + j], r1[first + j], r1[first + j + 1], r0[first + j + 1]
                quad = (a, d, c, b) if flip else (a, b, c, d)
                for tri in ((0, 1, 2), (0, 2, 3)):
                    _face(m, [quad[t][0] for t in tri], [quad[t][1] for t in tri], mat)
    # The two ends of the wall.
    for end, flip in ((wall_from, True), (len(rows) - 1, False)):
        row, boxed = rows[end]
        if not boxed:
            continue
        for j in range(2):
            quad = (row[j], row[j + 1], row[3 + j + 1], row[3 + j])
            quad = quad[::-1] if flip else quad
            for tri in ((0, 1, 2), (0, 2, 3)):
                _face(m, [quad[t][0] for t in tri], [quad[t][1] for t in tri], mat, False)


def _ribs(m, pts, radii, seed, ground, foot, reach, width, every, base=None):
    """Roots that run down the sides of a wall of wood, `every` metres: without them it is a flat slab."""
    rng = np.random.RandomState(seed + 977)
    at, until = every * 0.5, 0.0
    for a, b, ra, rb in zip(pts[:-1], pts[1:], radii[:-1], radii[1:]):
        length = math.dist(a, b)
        flat = _v(b) - _v(a)
        flat[1] = 0.0
        flat /= max(np.linalg.norm(flat), 1e-6)
        across = np.array([-flat[2], 0.0, flat[0]])
        while at < until + length:
            f = (at - until) / length
            q, r = _v(a) + (_v(b) - _v(a)) * f, ra + (rb - ra) * f
            at += every * rng.uniform(0.75, 1.3)
            if q[1] - r > reach + 0.3:
                continue
            for sign in (-1.0, 1.0):
                lean = flat * rng.uniform(-0.9, 0.9)
                low = max(float(foot), -0.3)
                waist, toe = r * (width + 0.12), r * (width + 0.24)
                if base:
                    waist, toe = min(waist, base), min(toe, base + 0.15)
                run = [q + across * sign * r * 0.6 + (0.0, r * 1.05, 0.0),
                       q + across * sign * r * 1.12 + lean * 0.4 + (0.0, r * 0.2, 0.0),
                       np.array([q[0], low + (q[1] - low) * 0.35, q[2]]) + across * sign * waist + lean * 0.8,
                       np.array([q[0], low, q[2]]) + across * sign * toe + lean * 1.2]
                thick = r * rng.uniform(0.14, 0.23)
                wood(m, run, [thick * 0.7, thick, thick * 0.8, thick * 0.5], int(rng.randint(1, 2 ** 30)), 5, 0.16,
                     ground, cap0="point", cap1=None, twist=0.7)


def bough(m, leaves, start, angle, length, r0, seed, rise=0.4, droop=0.0, twigs=3, sides=5, ground=dry_ground,
          moss=1.0, points=5, lowest=2.0):
    """A crooked bare bough from `start` towards `angle`, with gnarled twigs, and moss hung along it. Returns its
    path."""
    rng = np.random.RandomState(seed)
    a = _v(start)
    out, side = _out(angle), _out(angle + math.pi / 2)
    pts = [a]
    for i in range(1, points):
        t = i / (points - 1)
        zig = (1.0 if i % 2 else -1.0) * rng.uniform(0.04, 0.13) * (t < 1.0)
        lift = rise * (math.sin(t * math.pi * 0.62) * 0.75 + 0.3 * t * t) - droop * t * t * 0.5
        pts.append(a + out * length * t + side * length * zig
                   + (0.0, length * (lift + rng.uniform(-0.06, 0.07)), 0.0))
    radii = [r0 * (1.0 - 0.9 * (i / (points - 1)) ** 0.8) for i in range(points)]
    radii[0] = r0 * 1.35
    wood(m, pts, radii, seed, sides, 0.15, ground, cap1="point", twist=0.5, shade0=0.68)
    for k in range(twigs):
        i = points - 1 - k % (points - 2)
        at = pts[i] if k else pts[-2]
        turn = angle + rng.choice((-1.0, 1.0)) * rng.uniform(0.6, 1.5)
        long = length * rng.uniform(0.2, 0.4)
        elbow = at + _out(turn) * long * 0.55 + (0.0, long * rng.uniform(0.1, 0.55), 0.0)
        tip = elbow + _out(turn + rng.uniform(-0.8, 0.8)) * long * 0.45 + (0.0, long * rng.uniform(-0.15, 0.6), 0.0)
        thin = max(radii[i] * 0.72, 0.035)
        wood(m, [at, elbow, tip], [thin, thin * 0.6, 0.012], seed + 3 + k, 3 if sides < 6 else 4, 0.1, ground,
             cap1=None)
    if moss > 0.0:
        drop = float(np.clip(length * 0.34, 0.45, 5.0)) * moss
        first = 1 + int(rng.randint(2))
        drape(leaves, [q - (0.0, radii[min(i, points - 1)] * 0.5, 0.0) for i, q in enumerate(pts)][first:first + 3],
              drop, seed + 40, 1.0, lowest)
        for k, i in enumerate((points - 1, first)):
            beard(leaves, pts[i] - (0.0, radii[i] * 0.5, 0.0), drop * rng.uniform(0.9, 1.5), drop * 0.45, seed + 50 + k,
                  1.0, lowest)
    return pts


# ---------------------------------------------------------------------------------------------------------
# The standing tree
# ---------------------------------------------------------------------------------------------------------

def trunk(p, x, z, r, height, seed, branches=4, root_count=5, wet=False, lean=1.0, pale=1.0, spread=2.2,
          tilt=(0.03, 0.2), great=False, tight=False):
    """A drowned tree: stilt roots, a crooked bole split open and torn at the top, bare boughs with hanging moss,
    shelf fungi. `great`: the towers of wood, whose buttresses the caller lays itself. `tight`: the roots stay by the
    boxes (the pieces whose models may not stick out of them: tools/tests/warm_mire_boxes.gd)."""
    rng = lb.look_rng(seed, x, z, height)
    foot = FOOT if wet else -0.1
    ground = ground_of(wet)
    top_box = min(3.0, height * 0.7)
    core_box(p, x, z, r * 0.95, foot, top_box)
    # The line of the bole (what the boxes and everything else of the planet go by).
    line = [(x, foot, z), (x, 0.25, z), (x, 1.2, z)]
    px, pz = x, z
    n = max(4, int(height / 3.0))
    heading, slant = rng.uniform(0, 2 * math.pi), rng.uniform(*tilt)
    dx, dz = math.cos(heading) * slant, math.sin(heading) * slant
    for i in range(1, n + 1):
        t = i / n
        y = 1.2 + (height - 1.2) * t
        if y > 3.0:
            px += rng.uniform(-0.3, 0.3) * lean * r * 1.6
            pz += rng.uniform(-0.3, 0.3) * lean * r * 1.6
        line.append((px + dx * (y - 1.2), y, pz + dz * (y - 1.2)))

    bend = np.random.RandomState((seed * 977 + 5) % (2 ** 31))
    curve, turn_at = r * bend.uniform(0.8, 1.4) * (0.6 if great else 1.0), bend.uniform(0, 2 * math.pi)

    def along(y):
        for a, b in zip(line[:-1], line[1:]):
            if y <= b[1]:
                t = float(np.clip((y - a[1]) / max(b[1] - a[1], 1e-3), 0.0, 1.0))
                return a[0] + (b[0] - a[0]) * t, a[2] + (b[2] - a[2]) * t
        return line[-1][0], line[-1][2]

    def axis(y):
        # Straight over its boxes, which stand upright: the lean of the line begins at their top.
        far, under = along(y), along(min(y, top_box))
        at = (x + far[0] - under[0], z + far[1] - under[1])
        # Over the boxes the bole twists its own way: a crooked thing, not a post.
        t = float(np.clip((y - top_box) / max(height - top_box, 1e-3), 0.0, 1.0))
        swing = curve * math.sin(t * math.pi * 1.5) * min(t * 3.0, 1.0)
        return at[0] + math.cos(turn_at) * swing, at[1] + math.sin(turn_at) * swing

    # Where the stilts leave it, and how thick it is at every height.
    knee = float(np.clip(r * 3.3, 1.1, max(height * 0.28, 1.1)))
    if great:
        knee = r * 3.1
    big = r >= 0.4 and height >= 7.5
    split = r >= 0.44 and height >= 7.5
    hs = (0.0, 0.5, 1.8, knee + 0.8 * r, height * 0.66, height)
    if great:
        # Wide enough up to 4 m to close in the great box round the foot (mire_blocks.great_snag).
        hs = (0.0, 1.4, 4.4, knee + 0.8 * r, height * 0.66, height)
        ws = (1.55, 1.38, 1.32, 1.38, 1.06, 0.82)
    elif split:
        # Over a walker's head the bole is as thick as it likes: thick and gnarled, as drawn.
        ws = (1.12, 1.1, 1.14, 1.85, 1.52, 1.24)
    else:
        ws = (1.16, 1.14, 1.16, 1.55, 1.18, 0.76)
    order = np.argsort(hs, kind="stable")
    ys_, ws_ = [hs[i] for i in order], [ws[i] for i in order]

    def radius_of(y):
        return r * float(np.interp(y, ys_, ws_))

    yaw = rng.uniform(0, 2 * math.pi)
    dice = np.random.RandomState((seed * 131 + 7) % (2 ** 31))
    face = None
    if great:
        # The towers of wood are wound all round, from over the boxes to the broken top.
        for k in range(7):
            a = yaw + math.pi * 0.3 + (2 * math.pi - math.pi * 0.6) * (k + 0.5) / 7
            strand(p.aerial, axis, radius_of, a, dice.uniform(-0.5, 0.9), dice.uniform(3.5, 6.0),
                   height * dice.uniform(0.62, 0.9), r * dice.uniform(0.2, 0.3), seed + 140 + k, ground, 7, 9)
    if split:
        sides = 20 if great else (13 if r >= 0.7 else 11)
        count = 13 if great else (7 if height >= 13 else 5)
        # A ring at the top of the boxes: under it the bole stands straight over them.
        levels = sorted({foot, 0.5, 1.7, top_box + 0.25}
                        | {float(v) for v in np.linspace(knee, height - r * 1.5, count) if abs(v - top_box - 0.25) > 0.3})
        jag = dice.uniform(-1.5, 0.1, sides)
        tall = dice.permutation(sides)[:max(2, sides // 5)]
        jag[tall] = dice.uniform(0.9, 2.3, len(tall))
        top = [max(levels[-1] + 0.4, height + r * float(v)) for v in jag]
        slit_from = max(top_box + 0.5, height * (0.3 if great else 0.42))
        slit = (yaw, slit_from, 0.95)
        if great:
            # The hollow begins where the boxes no longer fill it.
            slit = (yaw, max(slit_from, r * 3.4), 0.72)
        twist = min(0.06, 0.28 / max(height * 0.25, 1.0))
        face = shell(p.aerial, axis, radius_of, levels, sides, seed, top, ground, slit, twist, 0.17 if not great else 0.18,
                     inside_from=slit[1] - 1.6 * r, wall=0.24, shade_of=lambda y: float(np.interp(y, (0.0, knee), (0.62, 1.0))),
                     boxed=(top_box + 0.3, r * 0.92))
        for k in tall[:3 if great else 2]:
            a = 2 * math.pi * k / sides
            mid = 2 * math.pi * (k + 0.9) / sides
            base_a, base_b = face(a - 0.15, top[k] - r * 1.2), face(mid, top[k] - r * 1.1)
            tip = face(a + 0.25, top[k] + r * dice.uniform(0.7, 1.5))
            shard(p.aerial, base_a, base_b, tip, r * 0.16, seed + int(k), ground)
        # Holes where boughs once were.
        for k in range(2 if not great else 4):
            y = dice.uniform(knee * 0.9, height * 0.62)
            knot(p.aerial, axis, radius_of, yaw + math.pi * 0.65 + dice.uniform(-1.2, 1.2) + twist * y, y,
                 r * dice.uniform(0.25, 0.42), seed + 60 + k)
    else:
        heights = [foot, 0.35, 1.3, top_box + 0.2, knee + r]
        heights += [float(v) for v in np.linspace(max(knee + r, 1.6), height, 4 if big else 3)[1:]]
        heights = sorted(set(heights))
        pts = [(axis(y)[0], y, axis(y)[1]) for y in heights]
        wood(p.aerial, pts, [radius_of(y) for y in heights], seed, 7 if r >= 0.4 else 6, 0.17, ground, cap1="broken",
             twist=0.45)
        if r >= 0.36:
            knot(p.aerial, axis, radius_of, yaw, knee + r * 1.6, r * 0.42, seed + 60)

    # Round the back of a thick bole the hollow shows low down, where the boxes stand behind it.
    if r >= 0.4 and height >= 6.0:
        low = max(knee * 0.75, 1.1)
        high = min(low + r * (5.0 if not great else 3.2), height * 0.7)
        for k in range(2 if great else 1):
            a = yaw + math.pi * (1.0 if not great else 0.6 + 0.9 * k)
            gash(p.aerial, axis, radius_of, a, low if not great else 4.6, high if not great else 4.6 + r * 4.0,
                 r * (0.85 if not great else 0.6), seed + 170 + k)

    # Stilts. The great trunks have theirs laid by great_snag(), over the buttresses.
    if root_count and not great:
        count = max(4, min(root_count + (1 if r >= 0.7 else 0), 7))
        start = rng.uniform(0, 6.28)
        thick = r * (0.36 if r >= 0.5 else 0.38)
        for k in range(count):
            a = start + 2 * math.pi * (k + rng.uniform(-0.28, 0.28)) / count
            y0 = knee * rng.uniform(0.75, 1.15)
            far = r * rng.uniform(2.6, 3.4)
            if tight:
                far = min(far, r * 0.6 + 0.3)
            pts = stilt(p.aerial, axis, r * 1.05, a, y0, far, thick, seed + 40 + k, ground, foot,
                        sides=5 if r >= 0.5 else 4, fork=k % 2 == 0 or (r >= 0.7 and k % 3 == 0))
            if big and k % 2 == 0:
                # The root goes on up the bole as one of its strands.
                strand(p.aerial, axis, radius_of, a, dice.uniform(0.5, 1.4), y0 * 0.85,
                       min(height * dice.uniform(0.55, 0.8), height - r), thick * 0.95, seed + 70 + k, ground,
                       5 if r >= 0.5 else 4, 6)
            elif k % 2:
                # Moss off the knee of a root, well out from the dark under the trunk.
                q = pts[2]
                beard(p.aerial, q - (0.0, thick * 0.6, 0.0), q[1] * 0.55, r * 0.6, seed + 70 + k, 1.1,
                      ground(x, z) + 0.15)

    # Boughs: few, long and crooked, most of them high.
    clump = big and branches >= 3 and (great or dice.uniform() < 0.72)
    used = []
    for k in range(branches):
        yy = rng.uniform(max(3.4, height * 0.35), height * 0.92)
        angle = rng.uniform(0, 2 * math.pi)
        length = height * rng.uniform(0.14, 0.34)
        share = rng.uniform(0.4, 0.6)
        rise = rng.uniform(0.15, 0.8)
        droop = rng.uniform(0.0, 0.8) if k % 2 else 0.0
        if split:
            # Round the split, never out of it; spread evenly, or they grow in a bunch.
            angle = yaw + math.pi * 0.3 + (2 * math.pi - math.pi * 0.6) * (k + 0.5 + 0.25 * math.sin(angle * 3)) / branches
            yy = max(3.4, height * (0.4 + 0.46 * ((k * 0.618) % 1.0)))
            angle += 0.06 * yy
        length *= 1.25 if not great else 0.85
        rr = radius_of(min(yy, height))
        at = (axis(yy)[0] + math.cos(angle) * rr * 0.6, yy, axis(yy)[1] + math.sin(angle) * rr * 0.6)
        path = bough(p.aerial, p.aerial, at, angle, length, rr * share * (0.85 if great else 1.15), seed + 20 + k,
                     rise * 0.6, droop * 0.5, twigs=(5 if great else 3) if r >= 0.5 else 2,
                     sides=7 if great else (5 if r >= 0.5 else 4), ground=ground, moss=1.0 if big or k % 2 == 0 else 0.7)
        used.append((path, length, angle))
    if clump and used:
        # The one bough still grown over: a head of weeping moss on its end.
        heads = sorted(used, key=lambda u: -u[0][-1][1])
        for k, (path, length, angle) in enumerate(heads[:3 if great else 1]):
            size = float(np.clip(length * 0.34, 0.8, 4.6))
            weeping(p.aerial, path[-1] + (0.0, size * 0.15, 0.0), size, seed + 80 + k * 31, 1.0,
                    strands=0.8 if great else 1.0, cards=1.2 if great else 1.0)

    # Shelf fungi, over the heads of whoever walks by.
    if r >= 0.36 and (big or dice.uniform() < 0.5):
        shelves = r * (0.5 if great else 0.75)
        clusters = 4 if great else (2 if split else 1)
        for k in range(clusters):
            y = max(2.0, knee * 0.95) + k * knee * (0.25 if great else 0.5)
            a = yaw - math.pi * (0.5 + 0.55 * k) + dice.uniform(-0.3, 0.3) + 0.04 * y
            fungi(p.aerial, axis, radius_of, a, y, shelves, 4 if r >= 0.7 else 3, seed + 90 + k * 13)


def stump(p, x, z, r, height, seed, wet=False, root_count=5):
    """What is left of a tree: a torn hollow shell on its roots."""
    foot = FOOT if wet else -0.1
    ground = ground_of(wet)
    core_box(p, x, z, r * 0.95, foot, height)
    dice = np.random.RandomState((seed * 131 + 11) % (2 ** 31))
    sides = 10 if r >= 0.7 else 8

    def axis(_y):
        return x, z

    def radius_of(y):
        return r * float(np.interp(y, (0.0, height * 0.5, height), (1.22, 1.1, 1.08)))

    jag = dice.uniform(0.18, 0.55, sides)
    tall = dice.permutation(sides)[:3]
    jag[tall] = dice.uniform(0.8, 1.7, 3)
    top = [height + r * float(v) for v in jag]
    # The hollow is floored over the top of the boxes, which would show in it.
    levels = sorted({foot, 0.25, height * 0.62, height + 0.03})
    shell(p.aerial, axis, radius_of, levels, sides, seed, top, ground, None, 0.25, 0.14, wall=0.16,
          inside_from=height + 0.03, boxed=(height * 2.0 + r * 2.0, r * 0.92), floor=height + 0.04)
    count = max(4, root_count)
    start = dice.uniform(0, 6.28)
    for k in range(count):
        a = start + 2 * math.pi * (k + dice.uniform(-0.25, 0.25)) / count
        stilt(p.aerial, axis, r * 1.0, a, min(height * 0.72, r * 1.35) * dice.uniform(0.8, 1.15),
              r * dice.uniform(2.2, 2.9), r * 0.3, seed + 9 + k, ground, foot, sides=4, fork=k % 2 == 0)
    if r >= 0.5:
        fungi(p.aerial, axis, radius_of, start + 0.9, height * 0.45, r * 0.5, 3, seed + 31)
        a = start + 2.6
        beard(p.aerial, (x + math.cos(a) * r * 1.2, height, z + math.sin(a) * r * 1.2), height * 0.8, r, seed + 33, 0.95,
              ground(x, z) + 0.1)


def log(p, a, b, r, seed, stubs=3):
    """A fallen trunk, hollow and torn at both ends, to be walked round (or jumped over)."""
    rng = lb.look_rng(seed, a[0], a[2])
    mid = tuple((a[k] + b[k]) / 2 for k in range(3))
    bend = (mid[0] + rng.uniform(-0.3, 0.3), r * 0.72, mid[2] + rng.uniform(-0.3, 0.3))
    # It lies nearly along the block: a few long boxes hold it, rather than a box a step.
    for start, end, thick in ((a, bend, r), (bend, b, r * 0.86)):
        parts = max(1, int(math.ceil(abs(end[2] - start[2]) / 3.2)))
        for i in range(parts):
            t = (i + 0.5) / parts
            x, y, z = (start[k] + (end[k] - start[k]) * t for k in range(3))
            p.solid_box(x, z, 1.2 * thick, abs(end[2] - start[2]) / parts, -0.3 * r, y + 0.62 * thick, "bone", tint=0.3)
    line = [_v(a), (_v(a) + _v(bend)) / 2, _v(bend), (_v(bend) + _v(b)) / 2, _v(b)]
    radii = [r * 1.12, r * 1.08, r * 1.06, r * 0.98, r * 0.94]
    spine, rad = wood(p.aerial, line, radii, seed, 10, 0.14, dry_ground, cap0=None, cap1=None, twist=0.25)
    for end, before, radius in ((spine[0], spine[1], rad[0]), (spine[-1], spine[-2], rad[-1])):
        d = (end - before) / np.linalg.norm(end - before)
        u = np.cross(d, (0.0, 1.0, 0.0))
        u /= np.linalg.norm(u)
        v = np.cross(d, u)
        ring = [end + (u * math.cos(f) + v * math.sin(f)) * radius for f in np.linspace(0, 2 * math.pi, 11)[:-1]]
        tk.splinters(p.aerial, ring, end, d, radius, seed + 2, tk.DEAD, dry_ground, reach=0.9, floor=False)
        # The mouth of the hollow.
        mouth = [p.aerial.vert(end + (q - end) * 0.68 - d * radius * 0.28, HOLLOW) for q in ring]
        deep = p.aerial.vert(end - d * radius * 0.5, HOLLOW)
        for k in range(len(ring)):
            p.aerial.tri(mouth[k], mouth[(k + 1) % len(ring)], deep, "bone", 1.0, end - d * radius * 3.0)
    for k in range(stubs):
        t = rng.uniform(0.15, 0.85)
        start = tuple(a[i] + (b[i] - a[i]) * t for i in range(3))
        angle = rng.uniform(0, 2 * math.pi)
        long = rng.uniform(0.9, 2.0)
        bough(p.aerial, p.aerial, (start[0], r * 1.35, start[2]), angle, long, r * 0.3, seed + 30 + k, 0.75, 0.0,
              twigs=1, sides=4, moss=0.0, points=4)
    side = np.cross(_v(b) - _v(a), (0.0, 1.0, 0.0))
    side /= np.linalg.norm(side)
    for k, (f, turn) in enumerate(((0.22, 1.0), (0.62, -1.0))):
        q = _v(a) + (_v(b) - _v(a)) * f
        over = [q + side * turn * r * 1.05 + (0.0, r * 0.55, 0.0),
                q + (_v(b) - _v(a)) * 0.2 + side * turn * r * 1.08 + (0.0, r * 0.45, 0.0)]
        drape(p.aerial, over, r * 1.2, seed + 40 + k, 0.9, 0.05)
        angle = math.atan2(side[2] * -turn, side[0] * -turn)
        for j in range(3):
            at = q + (_v(b) - _v(a)) * 0.07 * j - side * turn * r * 0.92 + (0.0, r * (0.75 + 0.22 * (j % 2)), 0.0)
            shelf(p.aerial, at, angle, r * (0.5 - 0.09 * j), seed + 50 + k * 7 + j)


def root_arch(p, a, b, rise, r, seed):
    """A root as thick as a man that leaves the ground, goes over the way and dives back."""
    rng = lb.look_rng(seed, a[0], a[1], b[0], b[1])
    pts, radii = [], []
    n = 12
    across = (-(b[1] - a[1]), b[0] - a[0])
    length = max(math.hypot(*across), 1e-3)
    for i in range(n + 1):
        t = i / n
        sway = math.sin(t * math.pi * 2.0) * rng.uniform(0.3, 0.8)
        x = a[0] + (b[0] - a[0]) * t + across[0] / length * sway
        z = a[1] + (b[1] - a[1]) * t + across[1] / length * sway
        y = -0.3 + (rise + 0.3) * math.sin(math.pi * t) ** 0.7 if 0 < i < n else -0.4
        pts.append((x, y, z))
        radii.append(r * (1.0 - 0.45 * t))
    box_limb(p, pts, radii, -0.1, 2.2)
    web_root(p.aerial, pts, radii, seed, dry_ground, -0.15, 2.2)
    # Lesser roots that wind round the great one.
    for k, turn in enumerate((0.0, math.pi)):
        wound = []
        for i in range(0, n + 1, 2):
            q = _v(pts[i])
            ang = turn + i * 0.75
            along = _v(pts[min(i + 1, n)]) - _v(pts[max(i - 1, 0)])
            along /= np.linalg.norm(along)
            u = np.cross(along, (0.0, 0.0, 1.0) if abs(along[1]) > 0.9 else (0.0, 1.0, 0.0))
            u /= np.linalg.norm(u)
            v = np.cross(along, u)
            wound.append(q + (u * math.cos(ang) + v * math.sin(ang)) * radii[i] * 1.12)
        wood(p.aerial, wound, [r * 0.34 * (1.0 - 0.5 * i / (len(wound) - 1)) for i in range(len(wound))], seed + 20 + k, 4,
             0.08, dry_ground, cap0="point", twist=0.6)
    for k in range(3):
        i = 3 + 3 * k
        angle = rng.uniform(0, 2 * math.pi)
        long = rng.uniform(1.0, 2.2)
        bough(p.aerial, p.aerial, pts[i], angle, long, radii[i] * 0.4, seed + 7 + k, 0.5, 0.4, twigs=1, sides=4, moss=0.0,
              points=4)
    top = [(q[0], q[1] - radii[i] * 0.8, q[2]) for i, q in enumerate(pts)]
    drape(p.aerial, top[4:9:2], min(rise * 0.4, 1.6), seed + 44, 0.95, 1.5)
    for i in (3, 9):
        beard(p.aerial, top[i], rise * 0.4, 0.7, seed + 45 + i, 0.95, 1.2)
