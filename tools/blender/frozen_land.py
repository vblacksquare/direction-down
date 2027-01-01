"""The land of the Frozen Reach and what is seen on it: the second half of frozen_blocks.py's catalogue (it calls
`add_to`; run that script, not this one). Land shaped by wind and ice (drifts with long lee slopes, knolls, hollows,
pressure ridges, eskers, terraces, bluffs, a crevasse), one-block scenes, great things seen from afar (tag "vista"),
four more megastructures and three more models of far scenery.
"""

import math

import numpy as np

import frozen_blocks as fb
import level_blocks as lb
import tree_kit as tk

STONE = "native_stone"


# ---------------------------------------------------------------------------------------------------------
# Parts
# ---------------------------------------------------------------------------------------------------------

def turned(cx, cy, cz, sx, sy, sz, yaw=0.0, pitch=0.0, roll=0.0, taper=1.0):
    """The two rings of a block turned (yaw), tipped (pitch, about its own x) and rolled (about its own z)."""
    cyaw, syaw = math.cos(yaw), math.sin(yaw)
    cp, sp = math.cos(pitch), math.sin(pitch)
    cr, sr = math.cos(roll), math.sin(roll)
    rings = []
    for y, k in ((-sy / 2, 1.0), (sy / 2, taper)):
        ring = []
        for x, z in ((-sx / 2, -sz / 2), (sx / 2, -sz / 2), (sx / 2, sz / 2), (-sx / 2, sz / 2)):
            px, py, pz = x * k, y, z * k
            px, py = cr * px - sr * py, sr * px + cr * py
            py, pz = cp * py - sp * pz, sp * py + cp * pz
            px, pz = cyaw * px - syaw * pz, syaw * px + cyaw * pz
            ring.append((cx + px, cy + py, cz + pz))
        rings.append(ring)
    return rings


def block(m, rng, mat, centre, size, yaw=0.0, pitch=0.0, roll=0.0, taper=1.0, chips=0, chip_size=0.3, tint=1.0):
    faces = lb.prism(turned(*centre, *size, yaw, pitch, roll, taper), 1.15)
    if chips:
        faces = lb.chip(faces, rng, chip_size, chips, up=0.6)
    lb.add_solid(m, faces, mat, rng, tint)


def boxed(p, since):
    """A collision box round whatever was added to the solid mesh since it held `since` corners."""
    pts = np.array(p.solid.v[since:])
    low, high = pts.min(axis=0), pts.max(axis=0)
    p.boxes.append([round(float(v), 3) for v in (*((low + high) / 2), *(high - low))])


def stone(p, rng, mat, centre, size, yaw=0.0, pitch=0.0, roll=0.0, taper=1.0, chips=0, chip_size=0.3, tint=1.0):
    """A block that stands in the way: drawn and with its box."""
    since = len(p.solid.v)
    block(p.solid, rng, mat, centre, size, yaw, pitch, roll, taper, chips, chip_size, tint)
    boxed(p, since)


def post(p, rng, mat, path, radii, sides=6):
    """The foot of something round that stands in the way (a limb, a trunk): drawn and with its box."""
    since = len(p.solid.v)
    lb.sweep(p.solid, path, radii, sides, mat, rng=rng)
    boxed(p, since)


def part(a, b, height):
    """The point on the way from a to b that is `height` metres up."""
    t = min(max((height - a[1]) / (b[1] - a[1]), 0.0), 1.0)
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def ground_at(f, h, x, z):
    return lb.tri_height(h, f.w, f.d, min(max(x, -f.w * 5 + 0.01), f.w * 5 - 0.01), min(max(z, -f.d * 5 + 0.01), f.d * 5 - 0.01))


def slabs(p, seed, spots, lean=0.5, yaw=0.5, mat="rock"):
    """Slates breaking out of a slope, all leaning one way: (x, z, broad, thick, high); they sit on the ground there."""
    def late(f, h):
        rng = np.random.RandomState(seed)
        for x, z, broad, thick, high in spots:
            low = min(ground_at(f, h, x + dx, z + dz) for dx in (-broad / 3, broad / 3) for dz in (-thick / 3, thick / 3))
            turn = yaw + rng.uniform(-0.25, 0.25)
            tip = lean + rng.uniform(-0.1, 0.1)
            stone(p, rng, mat, (x, low + high * 0.36, z), (broad, high, thick), turn, tip * 0.3, tip * 0.6, 0.62,
                  3, min(broad, thick) * 0.3, rng.uniform(0.85, 1.15))

    p.late.append(late)


def falls(p, seed, top_points, drop, run, thick=0.45):
    """Water that stopped on its way down: strands of ice from each (x, y, z) `drop` metres down, `run` (dx, dz) out."""
    rng = np.random.RandomState(seed)
    for n, (x, y, z) in enumerate(top_points):
        dx, dz = run
        r = thick * rng.uniform(0.6, 1.2)
        path = [(x, y, z), (x + dx * 0.25, y - drop * 0.12, z + dz * 0.25), (x + dx * 0.55, y - drop * 0.45, z + dz * 0.55),
                (x + dx * 0.8, y - drop * 0.8, z + dz * 0.8), (x + dx, y - drop, z + dz)]
        lb.sweep(p.decor, path, [r * 0.5, r * 0.8, r, r * 1.15, r * 1.5], 6, "ice", rng=rng)
        fb.icicles(p.decor, (x - 0.4, y - 0.1, z + dz * 0.2), (x + 0.4, y - 0.1, z + dz * 0.2), 3, min(drop * 0.4, 2.5), seed + n)


def snow_on(m, spine, radii, seed, deep=1.0, steep=0.85, face=None, keep=None):
    """Snow lying along the back of a limb (tree_kit.tube gives its spine): a soft ridge where the wood lies level
    enough to hold it, thinned away where it climbs and where it runs into the ground. With `face` (a direction) it
    is instead the snow driven against that side of a standing limb, on the rings `keep` allows."""
    rng = np.random.RandomState(seed)
    n = len(spine)
    rings, holds = [], []
    for i in range(n):
        q, r = spine[i], radii[i]
        t = spine[min(i + 1, n - 1)] - spine[max(i - 1, 0)]
        t = t / max(float(np.linalg.norm(t)), 1e-9)
        want = np.array((0.0, 1.0, 0.0)) if face is None else np.array(face, float)
        up = want - t * float(np.dot(want, t))
        up = up / max(float(np.linalg.norm(up)), 1e-9)
        side = np.cross(t, up)
        if face is None:
            hold = float(np.clip((steep - abs(t[1])) / 0.3, 0.0, 1.0)) * float(np.clip(q[1] / 0.5, 0.0, 1.0))
        else:  # in patches: the wind packs it into some of the furrows only
            hold = 1.0 if keep(q) and rng.uniform() < 0.55 else 0.0
        if i in (0, n - 1):
            hold *= 0.2
        lie = (0.015 + r * (0.5 if face is None else 0.12)) * deep * hold * rng.uniform(0.35, 1.65)
        ring = []
        for a, shade in ((-1.15, 0.84), (0.0, 1.0), (1.15, 0.84)):  # round the back: (angle from the top, shade)
            edge = a != 0.0
            far = r * (0.86 + (0.16 if edge else 0.32) * hold) + (0.0 if edge else lie)
            turn = a * (1.0 if face is None else rng.uniform(0.35, 0.85))
            ring.append(m.vert(q + (side * math.sin(turn) + up * math.cos(turn)) * far, (shade, shade, shade)))
        rings.append(ring)
        holds.append(hold)
    for i in range(n - 1):
        if holds[i] < 0.15 and holds[i + 1] < 0.15:
            continue
        centre = tuple((spine[i] + spine[i + 1]) / 2)
        for k in range(2):
            for ids in ((rings[i][k], rings[i][k + 1], rings[i + 1][k + 1]), (rings[i][k], rings[i + 1][k + 1], rings[i + 1][k])):
                m.smooth.add(len(m.f))
                m.tri(*ids, "snow", 1.0, centre)


def hung_ice(m, spine, radii, seed, longest, every=0.5, steep=0.75):
    """Icicles under a limb, in ragged rows where it lies level."""
    rng = np.random.RandomState(seed)
    for i in range(len(spine) - 1):
        a, b = spine[i], spine[i + 1]
        long = float(np.linalg.norm(b - a))
        if long < 1e-3 or abs(b[1] - a[1]) / long > steep or rng.uniform() > every:
            continue
        drop = np.array((0.0, radii[i] * 0.75, 0.0))
        count = int(np.clip(round(long / max(longest * 0.36, 0.08)), 1, 3))
        fb.icicles(m, tuple(a - drop), tuple(b - drop), count, longest * rng.uniform(0.6, 1.0), seed + i)


def crooked_limb(m, a, b, r0, r1, rng, seed, sides, jag=0.16, **more):
    """A bare limb that changes its mind on the way: two kinks between its ends."""
    a, b = np.array(a, float), np.array(b, float)
    long = float(np.linalg.norm(b - a))
    one = a + (b - a) * 0.34 + rng.uniform(-1, 1, 3) * long * jag + (0.0, long * 0.08, 0.0)
    two = a + (b - a) * 0.68 - rng.uniform(-1, 1, 3) * long * jag * 0.7
    return tk.tube(m, [a, one, two, b], [r0, r0 * 0.72 + r1 * 0.28, r0 * 0.4 + r1 * 0.6, r1], seed, sides, tk.BARK, **more)


def twigs_of(m, snow, spine, radii, rng, seed, height, count):
    """Bare forked twigs along the outer part of a limb, and a fork at its end."""
    for k in range(count):
        t = 0.4 + 0.6 * (k + rng.uniform(0.2, 0.8)) / count
        at, way = tk.along(spine, min(t, 0.96))
        side = np.cross(way, (0.0, 1.0, 0.0))
        side = side / max(float(np.linalg.norm(side)), 1e-9) * (1.0 if k % 2 else -1.0)
        long = height * rng.uniform(0.085, 0.17) * (1.15 - 0.35 * t)
        turn = side * rng.uniform(0.5, 1.0) + way * rng.uniform(0.2, 0.7) + np.array((0.0, rng.uniform(0.25, 1.0), 0.0))
        tip = at + turn / np.linalg.norm(turn) * long
        mid = (at + tip) / 2 + rng.uniform(-1, 1, 3) * long * 0.18
        r = max(tk.radius_at(radii, min(t, 0.96)) * 0.62, height * 0.006)
        s, q = tk.tube(m, [at, mid, tip], [r, r * 0.65, height * 0.0022], seed + k, 3, tk.BARK, 0.1, cap0=None,
                       smooth=False)
        if k % 2 == 0:
            snow_on(snow, s, q, seed + 40 + k, 1.1)
        # Its fork.
        end = mid + (side * -0.5 + np.array((0.0, rng.uniform(0.3, 0.9), 0.0)) + way * 0.3) * long * 0.45
        tk.tube(m, [mid, end], [r * 0.5, height * 0.0018], seed + 60 + k, 3, tk.BARK, 0.0, cap0=None, smooth=False)


def frost_tree(m, seed, x, z, height, lean):
    """The wood of a tree the blizzards bent and the frost killed: a trunk of three strands wound round each other
    that grip the ground as roots and part into crooked boughs, black, with snow on their backs and ice under them."""
    rng = np.random.RandomState(seed + 5000)
    great, small = height > 10.0, height < 4.5
    g = height * 0.074  # the half width of the trunk
    sides = 7 if great else (4 if small else 5)
    step = height * 0.17
    lean = np.array(lean, float)
    blow = lean if np.linalg.norm(lean) > height * 0.03 else np.array((1.0, 0.4)) * height * 0.06
    blow = blow / np.linalg.norm(blow)
    cross = np.array((-blow[1], blow[0]))
    weather = np.array((-blow[0], 0.25, -blow[1]))  # the side the snow is driven against
    foot_y = min(height * 0.2, 1.8)
    # Up to the height of a man the middle of the trunk is where the hidden post of its box is (`tree`).
    bend = [(0.0, np.zeros(2)), (foot_y, lean * 0.2 * foot_y / (height * 0.3)),
            (height * 0.34, lean * 0.22 - cross * height * 0.045),
            (height * 0.55, lean * 0.62 + blow * height * 0.05 + cross * height * 0.03),
            (height * 1.1, lean * 1.0)]

    def at(y, angle=0.0, far=0.0):
        ys = [b[0] for b in bend]
        ox = float(np.interp(y, ys, [b[1][0] for b in bend]))
        oz = float(np.interp(y, ys, [b[1][1] for b in bend]))
        return np.array((x + ox + math.cos(angle) * far, y, z + oz + math.sin(angle) * far))

    def windward(q):
        off = q - at(q[1])
        return height * 0.08 < q[1] < height * 0.52 and off[0] * weather[0] + off[2] * weather[2] > g * 0.3

    snow = lb.Mesh()
    # The heart of the trunk: it fills what lies between the strands and hides the post.
    tk.tube(m, [at(-0.2), at(foot_y * 0.5), at(foot_y), at(height * 0.34), at(height * 0.5)],
            [g * 1.24, g * 0.94, g * 0.82, g * 0.5, g * 0.36], seed + 1, sides, tk.BARK, 0.1, twist=0.8, shade=0.35,
            cap0=None, step=height * 0.2)
    first = math.atan2(cross[1], cross[0]) + rng.uniform(-0.4, 0.4)
    fork = height * 0.52
    # Where the three great boughs go: one up into the wind's eye, one far out on each side.
    way = math.atan2(cross[1], cross[0])
    ends = [(way + rng.uniform(-0.3, 0.3), height * 0.46, height * 0.76),
            (way + math.pi * 0.62 + rng.uniform(-0.3, 0.3), height * 0.2, height * 1.04),
            (way + math.pi * 1.12 + rng.uniform(-0.3, 0.3), height * 0.42, height * 0.85)]
    for k in range(3):
        a = first + 2 * math.pi * k / 3
        root = g * rng.uniform(2.9, 3.6)
        pts = [at(-0.12, a - 0.9, root), at(g * 0.36, a - 0.5, root * 0.56), at(g * 1.25, a - 0.05, g * 0.8),
               at(height * 0.23, a + 1.25, g * 0.64), at(height * 0.4, a + 2.4, g * 0.54), at(fork, a + 3.3, g * 0.42)]
        radii = [g * 0.16, g * 0.4, g * 0.64, g * 0.58, g * 0.52, g * 0.48]
        angle, reach, top = ends[k]
        end = at(fork) + np.array((math.cos(angle) * reach, top - fork, math.sin(angle) * reach))
        span = end - pts[-1]
        length = float(np.linalg.norm(span))
        one = pts[-1] + span * 0.34 + rng.uniform(-1, 1, 3) * length * 0.13 + (0.0, length * (0.14 if k != 1 else 0.0), 0.0)
        two = pts[-1] + span * 0.68 + rng.uniform(-1, 1, 3) * length * 0.1 - (0.0, length * 0.07, 0.0)
        pts += [one, two, end]
        radii += [g * 0.32, g * 0.2, g * 0.05]
        spine, rad = tk.tube(m, pts, radii, seed + 11 * (k + 1), sides, tk.BARK, 0.26, twist=1.4, step=step)
        snow_on(snow, spine, rad, seed + 13 * (k + 1), 1.7)
        snow_on(snow, spine, rad, seed + 17 * (k + 1), face=weather, keep=windward)
        # Twigs and ice on the bough itself, past the fork.
        from_ = next(i for i in range(len(spine)) if spine[i][1] > fork * 0.98)
        limb, thick = spine[from_:], rad[from_:]
        twigs_of(m, snow, limb, thick, rng, seed + 100 * (k + 1), height, 5 if great else (2 if small else 3))
        hung_ice(snow, limb, thick, seed + 200 * (k + 1), height * 0.15, 0.7 if great else 0.5)
    # Lesser limbs low on the trunk, on the sides the great ones leave bare.
    for k, (h, angle, reach) in enumerate(((0.36, way + math.pi * 1.5, 0.27), (0.48, way + math.pi * 0.4, 0.22))):
        if small and k:
            break
        angle += rng.uniform(-0.3, 0.3)
        a = at(height * h)
        b = a + np.array((math.cos(angle) * reach, reach * rng.uniform(0.35, 0.7), math.sin(angle) * reach)) * height
        spine, rad = crooked_limb(m, a, b, g * 0.4, g * 0.05, rng, seed + 400 + k, sides, step=step)
        snow_on(snow, spine, rad, seed + 410 + k, 1.5)
        twigs_of(m, snow, spine, rad, rng, seed + 420 + k * 10, height, 3 if great else 2)
        hung_ice(snow, spine, rad, seed + 430 + k, height * 0.12, 0.55)
    # Two more roots, thin, between the strands.
    for k in range(2):
        a = first + 2 * math.pi * (k + 0.55) / 3 + rng.uniform(-0.2, 0.2)
        far = g * rng.uniform(2.4, 3.2)
        spine, rad = tk.tube(m, [at(g * 1.0, a, g * 0.6), at(g * 0.3, a + 0.12, far * 0.6), at(-0.1, a + 0.35, far)],
                             [g * 0.36, g * 0.28, g * 0.07], seed + 500 + k, 4 if not great else 6, tk.BARK, 0.15,
                             cap0=None, step=step)
        snow_on(snow, spine, rad, seed + 510 + k, 0.6)
    # A lump of snow caught in the fork.
    drifted(snow, at(fork - g * 0.5, way, g * 0.2), g * 0.62, g * 0.36, seed + 600)
    return snow


def drifted(m, centre, width, high, seed):
    """A small soft heap of snow."""
    rng = np.random.RandomState(seed)
    sides = 7
    rings = []
    for f, h in ((1.0, 0.0), (0.72, 0.62), (0.34, 0.95)):
        rings.append([m.vert(centre + np.array((math.cos(a) * width * f, high * h, math.sin(a) * width * f))
                             * rng.uniform(0.85, 1.15), (0.85 + 0.15 * h,) * 3)
                      for a in (k * 2 * math.pi / sides for k in range(sides))])
    top = m.vert(centre + np.array((0.0, high * 1.08, 0.0)))
    under = tuple(centre - np.array((0.0, high, 0.0)))
    for low, up in zip(rings[:-1], rings[1:]):
        for k in range(sides):
            for ids in ((low[k], low[(k + 1) % sides], up[(k + 1) % sides]), (low[k], up[(k + 1) % sides], up[k])):
                m.smooth.add(len(m.f))
                m.tri(*ids, "snow", 1.0, under)
    for k in range(sides):
        m.smooth.add(len(m.f))
        m.tri(rings[-1][k], rings[-1][(k + 1) % sides], top, "snow", 1.0, under)


def tree(p, seed, x, z, height, collide=True):
    """A tree that froze where it stood, bent by the blizzards (frost_tree). What stops a walker is a plain post
    hidden inside its trunk, so the piece's box stays what it was."""
    rng = np.random.RandomState(seed)
    lean = rng.uniform(-0.12, 0.12, 2) * height
    base = height * 0.055
    trunk = [(x, -0.1, z), (x + lean[0] * 0.2, height * 0.3, z + lean[1] * 0.2)]
    foot = part(trunk[0], trunk[1], min(height * 0.2, 1.8))
    if collide:
        post(p, rng, tk.BARK, [trunk[0], foot], [base * 1.5, base * 1.15], 7)
    wood = lb.Mesh()
    snow = frost_tree(wood, seed, x, z, height, lean)
    for part_ in (wood, snow):  # into the mesh itself: it may hold small faces marked as `near`
        moved = {}
        for i in range(len(part_.f)):
            p.decor.take(part_, i, moved)


# ---------------------------------------------------------------------------------------------------------
# Land
# ---------------------------------------------------------------------------------------------------------

def _along(f, angle, cx, cz):
    a = math.radians(angle)
    dx, dz = f.X - cx, f.Z - cz
    return math.cos(a) * dx + math.sin(a) * dz, -math.sin(a) * dx + math.cos(a) * dz


def drift(seed, angle, cx, cz, long, lee, wide, high, curve=0.0, rocks=()):
    """A drift: a long slope the wind climbs, a sharp crest and a short lee face. `curve` bends it into a crescent."""
    def build(f, p):
        u, v = _along(f, angle, cx, cz)
        u = u - curve * long * np.clip(v / wide, -1.0, 1.0) ** 2 + 0.6 * f.noise(seed, 9.0, 2)
        up = lb.smoothstep(np.clip((u + long) / long, 0.0, 1.0))
        down = 1.0 - lb.smoothstep(np.clip(u / lee, 0.0, 1.0))
        side = 1.0 - lb.smoothstep(np.clip((np.abs(v) / wide - 0.3) / 0.7, 0.0, 1.0))
        if rocks:
            slabs(p, seed + 1, rocks, 0.5, math.radians(angle) + math.pi / 2)
        return high * np.where(u < 0.0, up, down) * side * f.window(2.5)
    return build


def knoll(seed, rx, rz, angle, height, rocks):
    """A rise with slates breaking through its head."""
    def build(f, p):
        h = f.blob(0.0, 0.0, rx, rz, angle, height, warp=0.14, seed=seed) + 0.08 * f.noise(seed + 1, 4.0, 2)
        slabs(p, seed, rocks, 0.55, math.radians(angle) + 0.4)
        return h * f.window(2.0)
    return build


def hollow(seed, r, rim, shards):
    """A round hollow in the snow with a rim thrown up round it and ice lying in its bottom."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        t = f.blob_t(0.0, 0.0, r, r * 0.85, 20.0, 0.06, seed)
        bowl = -1.2 * (1.0 - lb.smoothstep(np.clip((t - 0.3) / 0.75, 0.0, 1.0)))
        crest = rim * np.exp(-(((t - 1.45) / 0.36) ** 2))
        ring = []
        for k in range(11):
            a = k * 2 * math.pi / 11
            wobble = rng.uniform(0.88, 1.1)
            ring.append((r * 0.62 * wobble * math.cos(a), -1.15, r * 0.53 * wobble * math.sin(a)))
        under = [(x, -1.24, z) for x, _, z in ring]
        lb.add_solid(p.decor, lb.prism([under, ring], 1.1), "ice", rng, 1.0)
        for n, (a, d, high) in enumerate(shards):
            x, z = r * d * math.cos(a), r * d * 0.85 * math.sin(a)
            fb.spike(p, x, z, 0.55, min(high * 0.4, 1.5), high, seed + n, (math.cos(a) * 0.9, math.sin(a) * 0.9))
        return (bowl + crest + 0.05 * f.noise(seed, 5.0, 2)) * f.window(3.0)
    return build


def pressure_ridge(seed, half, plates, mat="ice"):
    """Plates of ice the pressure has stood on edge along a seam, with ways through between their heaps."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        wave = 2.2 * np.sin(f.X / 7.0 + seed)
        ridge = 0.9 * np.exp(-(((f.Z - wave) / 3.4) ** 2)) * np.clip((half - np.abs(f.X)) / 4.0, 0.0, 1.0)

        def late(f_, h):
            for n in range(plates):
                x = -half + 2.0 * half * (n + 0.5) / plates + rng.uniform(-0.5, 0.5)
                if n % 4 == 3:
                    continue  # a way through
                z = 2.2 * math.sin(x / 7.0 + seed) + rng.uniform(-0.8, 0.8)
                broad, high, thick = rng.uniform(1.8, 3.4), rng.uniform(1.5, 3.4), rng.uniform(0.4, 0.8)
                y = ground_at(f_, h, x, z)
                yaw, tip = rng.uniform(-0.45, 0.45), rng.uniform(0.3, 0.75) * (1 if n % 2 else -1)
                stone(p, rng, mat, (x, y + high * 0.26, z), (broad, high, thick), yaw, tip, rng.uniform(-0.25, 0.25),
                      0.78, 2, thick * 0.8, rng.uniform(0.85, 1.2))
                if n % 2 == 0:
                    small = rng.uniform(0.6, 1.3)
                    block(p.decor, rng, "ice_dark", (x + 1.3, y + small * 0.2, z + rng.uniform(-1.4, 1.4)),
                          (small * 1.3, small, 0.35), rng.uniform(0, 3.1), 0.8, 0.2, 0.8)

        p.late.append(late)
        return (ridge + 0.05 * f.noise(seed, 5.0, 2)) * f.window(2.0)
    return build


def esker(seed, half, width, high, swing, rocks):
    """A long winding bank of snow over stones."""
    def build(f, p):
        line = swing * np.sin(f.X / 9.0 + seed)
        across = np.clip(1.0 - np.abs(f.Z - line) / width, 0.0, 1.0)
        ends = lb.smoothstep(np.clip((half - np.abs(f.X)) / 7.0, 0.0, 1.0))
        heads = 0.8 + 0.2 * f.noise(seed, 9.0, 2)
        slabs(p, seed + 1, [(x, swing * math.sin(x / 9.0 + seed) + dz, b, t, s) for x, dz, b, t, s in rocks], 0.6, 0.2)
        return high * lb.smoothstep(across) * ends * heads * f.window(2.0)
    return build


def terraces(seed, rocks):
    """Three steps of old ice and snow, one on another, each with a sharp brow."""
    def build(f, p):
        h = f.blob(0.0, 0.0, 13.5, 12.0, 15.0, 0.9, flat=0.66, warp=0.08, seed=seed)
        h = h + f.blob(1.5, -1.0, 8.6, 7.6, -20.0, 0.9, flat=0.55, warp=0.08, seed=seed + 1)
        h = h + f.blob(2.6, -2.0, 4.6, 4.0, 40.0, 0.75, flat=0.35, warp=0.06, seed=seed + 2)
        slabs(p, seed + 5, rocks, 0.5, 0.9)
        return (h + 0.05 * f.noise(seed, 4.0, 2)) * f.window(1.5)
    return build


def bluff(seed, cx, cz, hx, hz, top, ramp_dir, ramp_len, strands):
    """A head of ice and snow with a way up one side and a frozen fall down the other."""
    base = lb.bluff(seed, cx, cz, hx, hz, top, ramp_dir, ramp_len)

    def build(f, p):
        h = base(f, p)
        back = cz - hz if ramp_dir == "+z" else cz + hz
        out = -1.0 if ramp_dir == "+z" else 1.0
        falls(p, seed, [(cx - hx + 2 * hx * (i + 0.5) / strands, top + 0.05, back + out * 0.4) for i in range(strands)],
              top, (0.0, out * top * 1.9))
        slabs(p, seed + 1, [(cx - hx - 0.6, cz, 1.8, 0.8, 1.6), (cx + hx + 0.8, cz + 1.0, 1.4, 0.7, 1.2)], 0.4, 0.3)
        return h
    return build


def crevasse(seed, half, wide):
    """A crack across the snow, its lips thrown up."""
    def build(f, p):
        line = 1.8 * np.sin(f.X / 6.0 + seed) + 0.6 * f.noise(seed, 8.0, 2)
        d = np.abs(f.Z - line)
        ends = lb.smoothstep(np.clip((half - np.abs(f.X)) / 6.0, 0.0, 1.0))
        cut = -1.25 * lb.smoothstep(np.clip(1.0 - d / wide, 0.0, 1.0))
        brow = 0.55 * np.exp(-(((d - wide - 1.2) / 1.2) ** 2))
        return (cut + brow) * ends * f.window(1.5)
    return build


def seracs(seed, towers):
    """Towers of old ice broken apart and leaning on one another: (x, z, broad, high)."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for n, (x, z, broad, high) in enumerate(towers):
            p.structure_pad(x, z, broad / 2 + 0.2, broad / 2 + 0.2)
            yaw, tip, roll = rng.uniform(0, 1.6), rng.uniform(-0.12, 0.12), rng.uniform(-0.1, 0.1)
            stone(p, rng, "ice", (x, high * 0.46, z), (broad, high, broad * 0.8), yaw, tip, roll, 0.66, 4, broad * 0.3,
                  rng.uniform(0.85, 1.15))
            fb.crystal(p.decor, x + broad * 0.6, z + broad * 0.3, -0.1, high * 0.35, broad * 0.22, (0.4, 0.2), seed + n)
        return 0.14 * f.noise(seed, 5.0, 2) * f.window(2.0)
    return build


# ---------------------------------------------------------------------------------------------------------
# Scenes (one block: everything within 4.5 m of its middle)
# ---------------------------------------------------------------------------------------------------------

def scene_column(f, p):
    """A column of the ancients broken off, its drums lying where they rolled."""
    rng = p.rng
    p.structure_pad(-1.8, 0.6, 1.1, 1.1)
    p.solid_box(-1.8, 0.6, 2.0, 2.0, -0.05, 0.5, STONE, bevel=0.14)
    p.solid_box(-1.8, 0.6, 1.3, 1.3, 0.45, 3.1, STONE, bevel=0.1, worn=True)
    block(p.decor, rng, STONE, (-1.7, 3.35, 0.65), (1.1, 0.8, 1.1), 0.5, 0.2, 0.25, 0.7, 3, 0.35)
    for x, z, yaw, long in ((1.0, -0.4, 0.3, 1.9), (2.8, 0.7, 1.1, 1.3), (0.4, -2.6, 0.1, 1.0)):
        stone(p, rng, STONE, (x, 0.42, z), (long, 1.0, 1.05), yaw, 0.0, 0.06, 1.0, 4, 0.3)
    fb.icicles(p.decor, (-2.4, 3.0, 1.27), (-1.2, 3.0, 1.27), 5, 1.1, 41)
    return 0.1 * f.noise(41, 5.0, 2) * f.window(1.5)


def scene_posts(f, p):
    """Two posts of a gate that has lost its lintel."""
    rng = p.rng
    for x, top, roll in ((-2.4, 4.8, 0.05), (2.4, 3.3, -0.12)):
        p.structure_pad(x, 0.0, 0.8, 0.8)
        p.solid_box(x, 0.0, 1.5, 1.5, -0.05, 0.6, STONE, bevel=0.14)
        stone(p, rng, STONE, (x, 0.5 + top / 2, 0.0), (0.95, top, 0.95), 0.0, 0.0, roll, 0.86, 2, 0.3)
    stone(p, rng, STONE, (0.7, 0.3, 2.2), (3.4, 0.7, 0.9), 0.55, 0.0, 0.14, 1.0, 3, 0.3)
    fb.icicles(p.decor, (-2.9, 4.9, 0.5), (-1.9, 4.9, 0.5), 5, 1.6, 42)
    return 0.1 * f.noise(42, 5.0, 2) * f.window(1.5)


def scene_stair(f, p):
    """A few steps and a landing that lead nowhere now."""
    p.structure_pad(0.0, 0.0, 2.2, 3.6)
    top = lb.stairs(p, 0.0, -0.2, (0, 1), 3, 0.7, 2.4)
    lb.ribbed_box(p, 0.0, -1.6, 2.8, 2.8, -0.05, top, STONE, ribs=1, seams=False)
    p.solid_box(-1.1, -2.7, 0.6, 0.6, top - 0.05, top + 2.4, STONE, bevel=0.08, worn=True)
    fb.icicles(p.decor, (-1.4, top, -0.2), (1.4, top, -0.2), 8, 0.8, 43)
    fb.crystal(p.decor, 2.6, -2.2, -0.1, 2.6, 0.55, (0.5, -0.3), 43)
    return 0.06 * f.noise(43, 5.0, 2) * f.window(1.5)


def scene_paving(f, p):
    """A stretch of the ancients' paving the ice has heaved up."""
    rng = p.rng
    for x, z, sx, sz, lift, tip, yaw in ((-1.9, -1.4, 2.6, 2.2, 0.5, 0.32, 0.2), (1.2, -1.8, 2.2, 2.4, 0.3, -0.2, 0.05),
                                          (-0.6, 1.3, 3.0, 2.0, 0.8, 0.55, -0.35), (2.4, 1.0, 1.8, 2.0, 0.2, 0.1, 0.7)):
        stone(p, rng, STONE, (x, lift, z), (sx, 0.32, sz), yaw, tip, rng.uniform(-0.1, 0.1), 1.0, 3, 0.35)
    for n, (x, z, h) in enumerate(((-0.4, -0.2, 2.2), (0.3, 0.3, 1.4), (-1.1, 0.0, 1.0))):
        fb.crystal(p.decor, x, z, -0.1, h, 0.34, ((n - 1) * 0.5, 0.2), 44 + n)
    return 0.08 * f.noise(44, 4.0, 2) * f.window(1.5)


def scene_waystones(f, p):
    """Marker stones of a road, one of them down."""
    rng = p.rng
    for x, z, top in ((-3.0, 1.2, 2.1), (0.2, 0.0, 1.8)):
        p.structure_pad(x, z, 0.5, 0.5)
        p.solid_box(x, z, 0.62, 0.62, -0.05, top, STONE, bevel=0.1)
        p.solid_box(x, z, 0.92, 0.92, top - 0.02, top + 0.34, STONE, bevel=0.14, worn=True)
        fb.icicles(p.decor, (x - 0.45, top, z + 0.47), (x + 0.45, top, z + 0.47), 4, 0.6, 45)
    stone(p, rng, STONE, (3.0, 0.28, -1.1), (2.1, 0.6, 0.62), 0.6, 0.0, 0.05, 1.0, 3, 0.22)
    return 0.1 * f.noise(45, 5.0, 2) * f.window(1.5)


def scene_fin(f, p):
    """One great slate leaning with the wind, the snow banked against it."""
    u, v = _along(f, 28.0, 0.4, 0.0)
    bank = 0.9 * np.exp(-((u + 1.8) / 1.9) ** 2 - (v / 2.6) ** 2)
    slabs(p, 46, [(0.4, 0.0, 3.6, 1.0, 4.4), (2.3, 1.6, 1.6, 0.7, 2.0), (-1.9, -2.0, 1.1, 0.6, 1.0)], 0.5, 0.5)
    return (bank + 0.06 * f.noise(46, 4.0, 2)) * f.window(1.5)


def scene_crag(f, p):
    """A small crag of standing rock."""
    for n, (x, z, a, top, lx) in enumerate(((-0.8, 0.2, 1.3, 3.6, 0.5), (1.3, -0.9, 0.9, 2.3, 0.7), (0.7, 1.8, 0.7, 1.4, 0.2))):
        p.structure_pad(x, z, a, a)
        since = len(p.solid.v)
        lb.rock_mass(p.solid, x, z, -0.05, top, a, a * 0.8, a * 0.42, a * 0.34, 4700 + n, "rock", lean=(lx, 0.1), columns=4)
        boxed(p, since)
    return 0.12 * f.noise(47, 4.0, 2) * f.window(1.5)


def scene_grove(f, p):
    """Three trees that froze where they stood."""
    for n, (x, z, h) in enumerate(((-1.8, -0.8, 5.6), (1.7, -1.4, 4.2), (0.4, 2.0, 3.2))):
        tree(p, 480 + n, x, z, h)
    return 0.14 * f.noise(48, 5.0, 2) * f.window(1.5)


def scene_hummocks(f, p):
    """Small heaps of broken ice."""
    rng = p.rng
    for n, (x, z, r, top) in enumerate(((-2.0, -1.2, 1.3, 1.1), (1.6, -0.2, 1.7, 0.7), (-0.6, 2.2, 1.1, 1.5), (2.6, 2.4, 0.8, 0.5))):
        p.structure_pad(x, z, r * 0.7, r * 0.7)
        stone(p, rng, "ice", (x, top * 0.42, z), (r * 1.6, top, r * 1.3), rng.uniform(0, 3.1), rng.uniform(-0.2, 0.2),
              rng.uniform(-0.2, 0.2), 0.7, 4, r * 0.45)
    return 0.16 * f.noise(49, 4.0, 2) * f.window(1.5)


def scene_wall(f, p):
    """A wall of the ancients the drift has all but buried."""
    bank = 1.3 * np.exp(-((f.Z + 1.7) / 1.5) ** 2) * np.clip((4.2 - np.abs(f.X)) / 2.0, 0.0, 1.0)
    for x, top in ((-2.8, 2.6), (-1.2, 1.9), (0.5, 3.1), (2.2, 1.2)):
        p.solid_box(x, 0.0, 1.55, 0.9, -0.05, top, STONE, bevel=0.1, worn=top < 2.5)
    p.solid_box(0.5, 0.0, 1.8, 1.1, 3.05, 3.4, STONE, bevel=0.12, worn=True)
    fb.icicles(p.decor, (-3.4, 2.5, 0.5), (1.2, 2.5, 0.5), 10, 1.0, 50)
    p.structure_pad(0.0, 0.2, 3.6, 0.8)
    return (bank + 0.05 * f.noise(50, 4.0, 2)) * f.window(1.0)


def scene_needles(f, p):
    """Slender needles of ice, grown the way the wind blew."""
    rng = np.random.RandomState(51)
    fb.spike(p, -0.4, 0.2, 0.6, 1.5, 6.4, 51, (1.6, 0.6))
    for n in range(9):
        a, r = rng.uniform(0, 6.28), rng.uniform(0.9, 3.2)
        fb.crystal(p.decor, -0.4 + r * math.cos(a), 0.2 + r * math.sin(a), -0.1, rng.uniform(0.7, 3.2), rng.uniform(0.14, 0.3),
                   (0.8, 0.3), 510 + n, "ice", 5)
    return 0.12 * f.noise(51, 5.0, 2) * f.window(1.5)


def scene_stele(f, p):
    """A leaning stele with a pane of ice grown against it, and somebody small in the ice."""
    rng = p.rng
    p.structure_pad(0.0, -0.4, 1.6, 1.2)
    p.solid_box(0.0, -0.8, 2.6, 1.4, -0.05, 0.45, STONE, bevel=0.14)
    stone(p, rng, STONE, (0.0, 2.1, -0.9), (1.8, 3.7, 0.5), 0.0, -0.1, 0.0, 0.8, 3, 0.35)
    fb.ice_block(p, 0.5, 0.55, 1.6, 1.1, 2.3, 52, figures=((0.0, 0.0, 1.8, 1.57),), cuts=6)
    return 0.08 * f.noise(52, 4.0, 2) * f.window(1.5)


def scene_lantern(f, p):
    """A tall thin post of the ancients with a crown that has not been lit for a long time."""
    rng = p.rng
    p.structure_pad(0.0, 0.0, 1.0, 1.0)
    p.solid_box(0.0, 0.0, 1.6, 1.6, -0.05, 0.55, STONE, bevel=0.2)
    p.solid_box(0.0, 0.0, 0.42, 0.42, 0.5, 2.6, STONE, bevel=0.06)
    lb.frustum(p.aerial, 0.0, 0.0, 2.55, 5.6, 0.2, 0.13, 6, STONE)
    lb.box_part(p.aerial, [0.0, 5.75, 0.0, 1.3, 0.24, 1.3], STONE, 0.08, rng)
    for x, z in ((-0.55, -0.55), (0.55, -0.55), (0.55, 0.55), (-0.55, 0.55)):
        block(p.aerial, rng, STONE, (x, 6.3, z), (0.18, 0.95, 0.18), 0.0, z * 0.5, -x * 0.5, 0.5)
    lb.icosphere(p.aerial, (0.0, 6.2, 0.0), 0.3, "ice_dark", rng, 1.2, 0.1)
    fb.icicles(p.decor, (-0.65, 5.65, 0.65), (0.65, 5.65, 0.65), 6, 1.1, 53)
    fb.icicles(p.decor, (-0.65, 5.65, -0.65), (0.65, 5.65, -0.65), 6, 0.8, 54)
    return 0.1 * f.noise(53, 5.0, 2) * f.window(1.5)


# ---------------------------------------------------------------------------------------------------------
# Great things seen from afar (two blocks by two: within 9 m of the middle at the ground)
# ---------------------------------------------------------------------------------------------------------

def climb(p, x, z, sx, sz, y0, y1):
    """Stone that goes on up from a box into what has none: a box with no geometry of its own, so that the enemies'
    grid follows the model to its top (PieceSolid). Narrower than a chest asks for, and only over stone that stands on
    stone: over open air it would wall the ground beneath."""
    if not hasattr(p, "climbs"):
        p.climbs = []
    p.climbs.append([round(float(v), 3) for v in (x, (y0 + y1) / 2, z, sx, y1 - y0, sz)])


def vista_ribs(f, p):
    """Ribs of something very large, black and iced, standing up out of the snow."""
    rng = p.rng
    for n, (z, high, reach) in enumerate(((-6.4, 9.0, 5.0), (-2.6, 15.0, 6.6), (1.4, 17.0, 6.8), (5.4, 11.0, 5.4))):
        for side in (-1.0, 1.0):
            broken = side > 0 and n == 3
            path = [(side * reach, -0.2, z), (side * reach * 1.18, high * 0.42, z + 0.4), (side * reach * 0.86, high * 0.76, z + 0.8),
                    (side * reach * 0.36, high * 0.96, z + 1.2), (side * 0.5, high, z + 1.4)]
            radii = [1.15, 0.85, 0.62, 0.4, 0.1]
            if broken:
                path, radii = path[:3], radii[:3]
            knee = part(path[0], path[1], 2.4)
            lb.sweep(p.aerial, [knee] + path[1:], [radii[0] * 0.86] + radii[1:], 6, "rock", rng=rng)
            p.structure_pad(side * reach, z, 1.4, 1.4)
            post(p, rng, "rock", [path[0], knee], [radii[0], radii[0] * 0.9])
            if not broken:
                fb.icicles(p.decor, path[2], path[3], 7, 3.0, 600 + n * 2 + int(side > 0))
    return 0.2 * f.noise(60, 7.0, 2) * f.window(2.0)


def vista_towers_of_ice(f, p):
    """A stand of tall ice, the tallest as high as a tower."""
    for n, (x, z, r, high, lx, lz) in enumerate(((0.0, -0.8, 2.2, 21.0, 1.6, 0.6), (-4.8, 2.4, 1.6, 13.0, -1.4, 0.8),
                                                  (4.6, 1.8, 1.5, 11.0, 1.2, 1.0), (1.6, 5.6, 1.1, 7.0, 0.6, 1.2),
                                                  (-3.4, -5.0, 1.2, 8.5, -1.0, -0.8), (5.2, -4.6, 0.9, 5.0, 0.9, -0.7))):
        fb.spike(p, x, z, r, 2.6, high, 610 + n, (lx, lz))
        fb.crystal(p.decor, x + r * 0.9, z - r * 0.5, -0.2, high * 0.34, r * 0.55, (lx * 0.8, lz), 620 + n)
    return 0.2 * f.noise(61, 7.0, 2) * f.window(2.0)


def vista_pillars(f, p):
    """A row of the ancients' pillars, each shorter than the last; the first two still carry their lintel."""
    rng = p.rng
    for n, (x, top) in enumerate(((-6.6, 17.0), (-2.2, 17.0), (2.2, 11.5), (6.6, 5.0))):
        p.structure_pad(x, 0.0, 1.4, 1.4)
        p.solid_box(x, 0.0, 2.6, 2.6, -0.05, 1.3, STONE, bevel=0.22)
        p.solid_box(x, 0.0, 1.8, 1.8, 1.25, 4.0, STONE, bevel=0.12, worn=n > 1)
        lb.sq_frustum(p.aerial, x, 0.0, 3.95, top, 0.86, 0.66, STONE, rng=rng)
        if n > 1:
            block(p.aerial, rng, STONE, (x + 0.1, top + 0.2, 0.0), (1.2, 0.9, 1.3), 0.3, 0.2, 0.3, 0.6, 3, 0.4)
    lb.box_part(p.aerial, [-4.4, 17.7, 0.0, 6.8, 1.5, 2.0], STONE, 0.25, rng)
    for x in (-6.6, -2.2):
        climb(p, x, 0.0, 1.0, 1.2, 3.9, 18.5)  # the two that carry the lintel: under it the grid stopped at 4 m
    fb.icicles(p.decor, (-6.0, 16.9, 0.9), (-2.8, 16.9, 0.9), 12, 3.6, 62)
    stone(p, rng, STONE, (3.6, 0.45, 4.6), (5.0, 1.1, 1.4), -0.35, 0.0, 0.04, 1.0, 4, 0.5)
    fb.rubble_at(p, 62, ((-4.2, -4.6, 2.0, 1.6, 0.9), (6.0, -3.4, 1.4, 1.4, 0.6)))
    return 0.1 * f.noise(62, 7.0, 2) * f.window(2.0)


def vista_fin(f, p):
    """A single blade of rock the wind has cut, leaning, snow on its ledges."""
    rng = p.rng
    lean = 0.0
    for n, (y, sx, sz, step) in enumerate(((3.0, 10.0, 4.4, 0.0), (8.6, 7.6, 3.4, 1.0), (13.4, 5.4, 2.7, 2.2), (17.6, 3.6, 2.0, 3.5),
                                           (21.0, 1.9, 1.3, 4.8))):
        high = 6.4 - 0.5 * n
        tint = rng.uniform(0.85, 1.15)
        if n == 0:
            p.structure_pad(-2.0, 0.0, 6.0, 3.0)
            stone(p, rng, "rock", (step - 2.0, y, lean), (sx, high, sz), 0.0, 0.0, -0.14, 0.76, 3, sz * 0.3, tint)
        else:
            block(p.aerial, rng, "rock", (step - 2.0, y, lean), (sx, high, sz), 0.08 * n, 0.0, -0.14, 0.76, 4, sz * 0.3, tint)
    for n in range(5):
        climb(p, -2.9 + n + 0.5, 0.0, 1.0, 2.0, 6.4, 23.5)  # the upper steps of the blade
    fb.icicles(p.decor, (1.0, 15.2, 1.2), (4.0, 17.0, 1.0), 9, 3.0, 63)
    slabs(p, 63, [(5.6, 2.6, 2.4, 1.0, 3.0), (-7.0, -3.2, 2.0, 0.9, 2.2)], 0.5, 0.4)
    return (0.9 * np.exp(-((f.X + 7.0) / 3.0) ** 2 - (f.Z / 4.0) ** 2) + 0.15 * f.noise(63, 6.0, 2)) * f.window(2.0)


def vista_tree(f, p):
    """A tree as tall as a tower, frozen with all its limbs out."""
    p.structure_pad(0.0, 0.0, 1.8, 1.8)
    tree(p, 640, 0.0, 0.0, 17.0)
    tree(p, 641, -5.6, 4.4, 6.5)
    for n, (x, z) in enumerate(((2.6, 1.8), (-2.0, -2.6), (1.0, -3.4))):
        fb.crystal(p.decor, x, z, -0.2, 1.6 - n * 0.3, 0.4, (0.3, 0.2), 642 + n)
    return (1.0 * np.exp(-(f.X ** 2 + f.Z ** 2) / 30.0) + 0.1 * f.noise(64, 6.0, 2)) * f.window(2.0)


def vista_arch(f, p):
    """An arch of ice left standing where water once went through."""
    rng = p.rng
    path = [(-6.6, -0.3, 0.0), (-6.0, 5.6, 0.2), (-3.4, 10.0, 0.3), (0.6, 11.6, 0.0), (4.2, 9.4, -0.3), (5.8, 5.0, -0.2),
            (6.2, -0.3, 0.0)]
    radii = [2.1, 1.5, 1.15, 0.95, 1.15, 1.5, 2.2]
    lb.sweep(p.aerial, path[1:6], radii[1:6], 7, "ice", rng=rng)
    for foot, knee, r in ((path[0], path[1], radii[0]), (path[6], path[5], radii[6])):
        top = part(foot, knee, 2.8)
        p.structure_pad(foot[0], foot[2], 2.4, 2.4)
        post(p, rng, "ice", [foot, top], [r, r * 0.86], 7)
        lb.sweep(p.aerial, [top, knee], [r * 0.82, r * 0.7], 7, "ice", rng=rng)
    fb.icicles(p.decor, path[2], path[3], 9, 3.2, 65)
    fb.icicles(p.decor, path[3], path[4], 9, 2.6, 66)
    for n, (x, z, h) in enumerate(((-7.6, 3.0, 4.0), (7.4, -3.2, 3.0), (-4.0, -2.4, 1.8))):
        fb.crystal(p.decor, x, z, -0.2, h, 0.8, ((x > 0) - 0.5, z * 0.12), 650 + n)
    return 0.15 * f.noise(65, 6.0, 2) * f.window(2.0)


# ---------------------------------------------------------------------------------------------------------
# Megastructures (four blocks by four: within 18 m of the middle)
# ---------------------------------------------------------------------------------------------------------

def mega_ring(f, p):
    """A ring of the ancients, as wide as a square, sunk to its middle in the snow and never turned again."""
    rng = p.rng
    radius, centre = 16.0, 7.0
    steps = 22
    for i in range(steps + 1):
        a = -0.42 + (math.pi + 0.84) * i / steps
        x, y = radius * math.cos(a), centre + radius * math.sin(a)
        long = radius * (math.pi + 0.84) / steps * 1.04
        if i in (15,):
            # one piece of it has come away and lies below
            stone(p, rng, STONE, (x * 0.8, 1.0, 5.2), (long, 2.2, 2.6), 0.5, 0.0, 0.3, 1.0, 4, 0.7)
            continue
        low = y < 4.0
        since = len(p.solid.v)
        where = p.solid if low else p.aerial
        block(where, rng, STONE, (x, y, 0.0), (long, 2.6, 3.0), 0.0, 0.0, a + math.pi / 2, 1.0, 2 if i % 3 else 4, 0.5,
              0.9 + 0.2 * (i % 2))
        block(where, rng, STONE, (x * 0.91, centre + (y - centre) * 0.91, 0.0), (long * 0.86, 0.7, 3.5), 0.0, 0.0,
              a + math.pi / 2)
        if low:
            boxed(p, since)
        if 0.6 < a < 2.6 and i % 2 == 0:
            fb.icicles(p.decor, (x * 0.9 - 1.0, centre + (y - centre) * 0.88, 0.8), (x * 0.9 + 1.0, centre + (y - centre) * 0.88, 0.8),
                       6, 4.5, 700 + i)
    for side in (-1.0, 1.0):
        x = side * radius * math.cos(-0.1)
        p.structure_pad(x, 0.0, 2.4, 2.5)
        lb.ribbed_box(p, x, 0.0, 4.4, 4.6, -0.05, 2.6, STONE, ribs=2)
    for n, (x, z, r, high, lx) in enumerate(((-9.0, -2.6, 1.5, 9.0, -0.8), (-6.4, 2.8, 1.0, 5.0, -0.4), (10.6, -3.0, 1.2, 7.0, 0.9))):
        fb.spike(p, x, z, r, 2.4, high, 710 + n, (lx, 0.3))
    fb.rubble_at(p, 71, ((3.0, -9.0, 3.2, 2.4, 1.2), (-4.0, 10.0, 2.6, 2.6, 0.9), (13.0, 8.0, 2.0, 2.0, 1.4)))
    return 0.14 * f.noise(71, 8.0, 2) * f.window(3.0)


def mega_massif(f, p):
    """A hill of clear ice, and in it something that stands far too tall."""
    rng = p.rng
    fb.ice_block(p, 0.0, 0.0, 12.0, 8.0, 7.0, 720, cuts=4)
    for x, z, sx, sz, top, n in ((-9.0, 1.0, 6.5, 7.0, 4.6, 1), (8.6, -1.0, 6.0, 6.0, 5.4, 2), (3.0, -6.6, 5.0, 4.0, 2.8, 3),
                                 (-5.0, 6.4, 4.0, 3.6, 2.2, 4), (12.6, 4.0, 3.0, 3.0, 1.8, 5)):
        fb.ice_block(p, x, z, sx, sz, top, 721 + n, cuts=6)
    block(p.aerial, rng, "ice", (0.3, 13.0, -0.6), (9.0, 14.0, 6.0), 0.2, -0.04, 0.05, 0.55, 8, 2.4)
    block(p.aerial, rng, "ice", (-4.6, 10.5, 0.8), (4.0, 9.0, 3.6), 0.6, 0.0, 0.16, 0.5, 5, 1.2)
    block(p.aerial, rng, "ice", (5.2, 9.0, 1.0), (3.4, 6.4, 3.0), -0.4, 0.0, -0.2, 0.45, 5, 1.0)
    fb.figure(p.decor, 0.2, -0.2, 0.3, 18.5, 1.75, 72)
    for n, (x, z, high, lx) in enumerate(((-13.0, -4.0, 8.0, -1.6), (11.0, 7.4, 6.0, 1.4), (-2.0, -10.0, 4.0, -0.4))):
        fb.spike(p, x, z, 1.1, 2.0, high, 730 + n, (lx, -0.4))
    return 0.2 * f.noise(72, 8.0, 2) * f.window(3.0)


def mega_fallen(f, p):
    """A tower that broke: its foot stands, the rest of it lies across the snow."""
    rng = p.rng
    p.structure_pad(-9.0, -2.0, 6.0, 6.0)
    lb.ribbed_box(p, -9.0, -2.0, 10.0, 10.0, -0.05, 9.0, STONE, ribs=3)
    lb.sq_frustum(p.aerial, -9.0, -2.0, 9.0, 16.0, 4.2, 3.6, STONE, rng=rng)
    for n, (dx, dz, top) in enumerate(((-2.2, -2.0, 22.0), (2.0, -1.4, 19.0), (-1.2, 2.2, 17.6))):
        block(p.aerial, rng, STONE, (-9.0 + dx, (16.0 + top) / 2, -2.0 + dz), (2.6, top - 15.6, 2.4), 0.2 * n, 0.04, -0.05, 0.6,
              4, 0.9)
    yaw = 0.28
    for n, (dist, half, y) in enumerate(((10.0, 3.3, 2.6), (17.5, 2.7, 2.0), (23.6, 2.0, 1.4))):
        x, z = -9.0 + math.cos(yaw) * dist, -2.0 + math.sin(yaw) * dist
        p.structure_pad(x, z, 3.6, half + 0.6)
        stone(p, rng, STONE, (x, y, z), (6.8 - n * 0.7, half * 2, half * 2), yaw, 0.12 * (n + 1), -0.1 * n, 0.86, 3,
              half * 0.4)
    stone(p, rng, STONE, (14.0, 0.8, 9.0), (3.4, 2.0, 2.6), 1.1, 0.3, 0.2, 0.6, 3, 0.8)
    fb.icicles(p.decor, (-4.0, 8.6, 3.1), (-14.0, 8.6, 3.1), 18, 4.0, 73)
    for n, (x, z, r, high, lx) in enumerate(((-14.5, 5.6, 1.4, 11.0, -0.9), (-3.0, -10.0, 1.1, 7.0, 0.7), (7.0, -8.4, 0.9, 4.0, 0.5))):
        fb.spike(p, x, z, r, 2.2, high, 740 + n, (lx, 0.4))
    fb.rubble_at(p, 73, ((-1.0, 10.0, 3.0, 2.4, 1.3), (4.6, 12.4, 2.0, 2.0, 0.9), (13.0, -4.0, 2.4, 2.0, 1.1), (-13.0, 12.0, 2.0, 2.2, 0.8)))
    return 0.12 * f.noise(73, 8.0, 2) * f.window(3.0)


def mega_cliff(f, p):
    """A wall of rock across the snow, and the river that stopped as it went over it."""
    for n, (x, z, a, b, top) in enumerate(((-13.4, -4.0, 4.2, 3.8, 9.0), (-7.0, -5.4, 4.6, 4.2, 14.0), (0.4, -6.6, 4.8, 3.8, 17.0),
                                           (7.6, -5.4, 4.4, 4.0, 13.0), (13.8, -3.4, 3.8, 3.4, 8.0))):
        p.structure_pad(x, z, a, b)
        since = len(p.solid.v)
        lb.rock_mass(p.solid, x, z, -0.05, top, a, b, a * 0.72, b * 0.6, 750 + n, "rock", lean=(0.0, -0.8), columns=6)
        boxed(p, since)
        for k in range(3):
            fb.icicles(p.decor, (x - a * 0.6, top * (0.45 + 0.2 * k), z + b * 0.72), (x + a * 0.6, top * (0.45 + 0.2 * k), z + b * 0.72),
                       5, 2.6, 751 + n * 3 + k)
    falls(p, 76, [(x, 16.4, -4.2) for x in (-2.6, -1.0, 0.5, 2.0, 3.4)], 16.4, (0.0, 5.6), 0.95)
    falls(p, 77, [(x, 12.4, -2.4) for x in (6.4, 8.0)], 12.4, (0.4, 4.0), 0.7)
    rng = p.rng
    for x, z, sx, sz, top in ((0.0, 4.4, 9.0, 5.0, 0.45), (6.4, 6.6, 4.0, 3.6, 0.3), (-4.6, 6.0, 3.6, 3.0, 0.9)):
        fb.ice_block(p, x, z, sx, sz, top, int(760 + x), cuts=4)
    for n, (x, z, high) in enumerate(((-10.0, 3.0, 5.0), (11.6, 3.6, 3.6), (-2.0, 9.6, 2.2))):
        fb.spike(p, x, z, 0.8, min(high * 0.45, 1.8), high, 770 + n, (rng.uniform(-0.8, 0.8), 0.5))
    return 0.14 * f.noise(76, 8.0, 2) * f.window(3.0)


# ---------------------------------------------------------------------------------------------------------
# Far scenery
# ---------------------------------------------------------------------------------------------------------

def far_berg(seed, width, height):
    """A table of ice broken off and stopped, pale cliffs and a flat head of snow."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for n, (dx, wide, high) in enumerate(((0.0, 0.62, 1.0), (-0.44, 0.3, 0.66), (0.42, 0.34, 0.5))):
        w, h = width * wide, height * high
        block(m, rng, "ice_far", (dx * width, h * 0.46, rng.uniform(-0.05, 0.05) * width), (w, h, w * 0.6), rng.uniform(-0.3, 0.3),
              rng.uniform(-0.03, 0.03), rng.uniform(-0.05, 0.05), 0.82, 9, w * 0.14)
        block(m, rng, "snow", (dx * width, h * 0.965, 0.0), (w * 0.7, h * 0.07, w * 0.4), rng.uniform(-0.3, 0.3), 0.0, 0.02, 0.8,
              5, w * 0.08)
    m.v = [(x, max(y, 0.0), z) for x, y, z in m.v]
    return m


def far_ring(seed, radius):
    """A ring of the ancients as large as a mountain, standing in the ice."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    steps = 40
    for i in range(steps + 1):
        a = -0.3 + (math.pi + 0.6) * i / steps
        if i in (27, 28):
            continue
        x, y = radius * math.cos(a), radius * 0.45 + radius * math.sin(a)
        block(m, rng, STONE, (x, y, 0.0), (radius * (math.pi + 0.6) / steps * 1.06, radius * 0.1, radius * 0.09), 0.0, 0.0,
              a + math.pi / 2, 1.0, 2, radius * 0.02)
    m.v = [(x, max(y, 0.0), z) for x, y, z in m.v]
    return m


def far_horn(seed, height):
    """A sharp mountain with snow down one face."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for n, (x, k, lean) in enumerate(((0.0, 1.0, 0.16), (-0.55, 0.56, -0.05), (0.5, 0.44, 0.08), (0.95, 0.24, 0.0))):
        h = height * k
        base = h * 0.46
        lb.rock_mass(m, x * height * 0.7, rng.uniform(-0.1, 0.1) * height, 0.0, h, base, base * 0.8, base * 0.05, base * 0.04,
                     seed * 7 + n, "rock", lean=(lean * h, 0.0), columns=5)
        block(m, rng, "snow", (x * height * 0.7 + lean * h * 0.72, h * 0.8, base * 0.12), (base * 0.3, h * 0.2, base * 0.3),
              rng.uniform(0, 3.1), 0.0, -lean, 0.15, 3, base * 0.06)
    return m


# ---------------------------------------------------------------------------------------------------------
# The catalogue
# ---------------------------------------------------------------------------------------------------------

def add_to(piece):
    # --- land ---
    piece("drift_2x2_b", (2, 2), 1.2, ["terrain"], drift(8101, 20, 2.0, 0.0, 10.0, 5.2, 9.0, 2.2))
    piece("barchan_2x2_a", (2, 2), 0.9, ["terrain"], drift(8102, 75, 0.0, 1.0, 9.0, 5.0, 9.0, 2.0, 0.55))
    piece("drift_3x3_a", (3, 3), 0.9, ["terrain"],
          drift(8103, 40, 2.5, 1.0, 14.0, 7.6, 13.0, 3.2, 0.2, ((3.0, -6.0, 2.6, 0.9, 2.4), (5.2, -3.4, 1.6, 0.7, 1.4))))
    piece("drift_4x4_a", (4, 4), 0.35, ["terrain"],
          drift(8104, 60, 3.0, 0.0, 18.0, 10.0, 18.0, 4.4, 0.3, ((-4.0, 11.0, 3.6, 1.2, 3.2), (-6.0, 14.0, 2.0, 0.9, 1.8))))
    piece("knoll_1x1_a", (1, 1), 0.7, ["terrain"],
          knoll(8111, 4.2, 3.6, 30, 1.3, ((0.2, -0.3, 2.2, 0.8, 1.7), (-1.4, 0.8, 1.2, 0.6, 0.9))))
    piece("knoll_2x2_a", (2, 2), 0.5, ["terrain"],
          knoll(8112, 8.6, 7.4, -20, 3.0, ((0.4, -0.4, 3.4, 1.2, 3.0), (-2.4, 1.4, 2.2, 0.9, 2.0), (2.6, 1.8, 1.6, 0.8, 1.3))))
    piece("hollow_2x2_a", (2, 2), 0.3, ["terrain"], hollow(8121, 5.6, 0.8, ((0.6, 1.1, 3.6), (3.9, 1.05, 2.4))))
    piece("hollow_3x3_a", (3, 3), 0.25, ["terrain"], hollow(8122, 7.4, 0.8, ((2.2, 1.1, 5.0), (2.7, 1.2, 3.0), (5.4, 1.05, 4.0))))
    piece("ridge_3x2_a", (3, 2), 0.35, ["terrain", "rocks"], pressure_ridge(8131, 12.5, 14))
    piece("esker_4x2_a", (4, 2), 0.3, ["terrain"],
          esker(8132, 19.0, 6.0, 2.5, 2.6, ((-8.0, 1.2, 1.8, 0.8, 1.8), (7.0, -0.8, 2.4, 0.9, 2.2), (9.4, 0.4, 1.2, 0.6, 1.1))))
    piece("steps_3x3_a", (3, 3), 0.3, ["terrain"],
          terraces(8141, ((-8.6, 4.0, 2.2, 0.9, 1.8), (7.4, 5.8, 1.8, 0.8, 1.5), (6.0, -7.6, 2.6, 1.0, 2.0))))
    piece("bluff_2x2_a", (2, 2), 0.35, ["terrain"], bluff(8151, 0.0, -0.4, 2.6, 2.2, 2.3, "+z", 6.5, 4))
    piece("bluff_3x3_a", (3, 3), 0.3, ["terrain"], bluff(8152, 0.0, -1.0, 5.0, 3.6, 3.1, "+z", 9.0, 7))
    piece("crevasse_3x2_a", (3, 2), 0.25, ["terrain"], crevasse(8161, 14.0, 3.0))
    piece("seracs_2x2_a", (2, 2), 0.2, ["rocks"],
          seracs(8171, ((-3.4, -2.2, 3.0, 5.6), (0.4, -3.6, 2.2, 3.4), (2.8, 0.2, 2.8, 6.8), (-0.8, 2.8, 2.4, 4.0), (-5.0, 2.4, 1.6, 2.2))))

    # --- scenes ---
    for name, build in (("column", scene_column), ("posts", scene_posts), ("stair", scene_stair), ("paving", scene_paving),
                        ("waystones", scene_waystones), ("fin", scene_fin), ("crag", scene_crag), ("grove", scene_grove),
                        ("hummocks", scene_hummocks), ("wall", scene_wall), ("needles", scene_needles), ("stele", scene_stele),
                        ("lantern", scene_lantern)):
        piece("scene_%s_1x1" % name, (1, 1), 1.0, ["scene"], build)

    # --- seen from afar ---
    for name, build in (("ribs", vista_ribs), ("icetowers", vista_towers_of_ice), ("pillars", vista_pillars),
                        ("blade", vista_fin), ("tree", vista_tree), ("arch", vista_arch)):
        piece("vista_%s_2x2" % name, (2, 2), 1.0, ["vista"], build)

    # --- the great things ---
    for name, build in (("ring", mega_ring), ("massif", mega_massif), ("fallen", mega_fallen), ("cliff", mega_cliff)):
        piece("mega_%s_4x4_a" % name, (4, 4), 0.4, ["structure", "mega"], build)


VISTA = [
    ("berg_great", lambda: far_berg(81, 760.0, 240.0), {"min_distance": 900, "max_distance": 2200, "count": [1, 2]}),
    ("ring_far", lambda: far_ring(82, 420.0), {"min_distance": 1300, "max_distance": 2800, "count": [1, 1]}),
    ("horn_black", lambda: far_horn(83, 620.0), {"min_distance": 1500, "max_distance": 3400, "count": [1, 2]}),
]
