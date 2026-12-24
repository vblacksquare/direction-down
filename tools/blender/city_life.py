"""What people left in the streets of the last city (city_blocks.py): jugs and baskets, washing on a line, carts,
firewood, awnings, benches, a child's things, the smoke of a roof, puddles and the worn stones of the street.

Everything here goes into a piece's `_decor` mesh: no collision, nothing that stops a shot or hides an enemy. All of
it is one material, `nc_goods` (the game colours it from a palette, so it costs one draw call), but for the stone of
the street, the smoke and the puddles.
"""

import math

import numpy as np

import level_blocks as lb

GOODS = "nc_goods"
SMOKE = "nc_smoke"
PUDDLE = "nc_puddle"
OWN = (GOODS, SMOKE, PUDDLE)

# The places of the palette in city_goods.gdshader.
LINEN, BLUE, MADDER, OCHRE, GREEN, WOOD, CUT, CLAY, STRAW, RED, YELLOW, LEAF, IRON, PALE, WATER, SACK = range(16)
CLOTHS = (LINEN, LINEN, LINEN, BLUE, MADDER, OCHRE, GREEN, PALE)

lb.MATERIALS[GOODS] = ((0.3, 0.26, 0.22), 0.0, True)
lb.MATERIALS[SMOKE] = ((0.3, 0.31, 0.4), 0.0, True)
lb.MATERIALS[PUDDLE] = ((0.03, 0.04, 0.07), 0.0, False)


def paint(colour, shade=0.5, sway=0.0):
    return ((colour + 0.5) / 16.0, shade, sway)


def near(fn):
    """What `fn` adds is small: the game draws it only near the camera (the piece's `_near_decor` mesh)."""
    def marked(m, *args, **kwargs):
        start = len(m.f)
        fn(m, *args, **kwargs)
        if not hasattr(m, "near"):
            m.near = set()
        m.near.update(range(start, len(m.f)))
    marked.__doc__ = fn.__doc__
    return marked


def turned(x, z, a):
    """A point of a thing's own plane, turned by `a`."""
    return (x * math.cos(a) + z * math.sin(a), -x * math.sin(a) + z * math.cos(a))


def block(m, x, y, z, sx, sy, sz, colour, shade=0.5, rot=0.0, mat=GOODS, col=None, tint=1.0):
    """A box from y to y + sy, turned by `rot` about its middle."""
    c = col if col is not None else paint(colour, shade)
    ids = []
    for yy in (y, y + sy):
        ring = [turned(a * sx / 2, b * sz / 2, rot) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        ids.append([m.vert((x + a, yy, z + b), c) for a, b in ring])
    centre = (x, y + sy / 2, z)
    lo, hi = ids
    for k in range(4):
        m.quad(lo[k], hi[k], hi[(k + 1) % 4], lo[(k + 1) % 4], mat, tint, centre)
    m.quad(*hi, mat, tint, centre)
    m.quad(*lo, mat, tint, centre)


@near
def turn_shape(m, x, z, rings, colour, sides=6, shade=0.5, rot=0.0):
    """A turned thing: rings of (height, radius) from the foot up, closed on top. Few sides: hundreds of them stand in
    a city whose meshes are joined and have no coarser copies for the distance."""
    ids = []
    for y, r in rings:
        ids.append([m.vert((x + r * math.cos(rot + k * 2 * math.pi / sides), y,
                            z + r * math.sin(rot + k * 2 * math.pi / sides)), paint(colour, shade)) for k in range(sides)])
    for (low, high), (ya, yb) in zip(zip(ids, ids[1:]), zip(rings, rings[1:])):
        centre = (x, (ya[0] + yb[0]) / 2, z)
        for k in range(sides):
            m.quad(low[k], high[k], high[(k + 1) % sides], low[(k + 1) % sides], GOODS, 1.0, centre)
    top = m.vert((x, rings[-1][0], z), paint(colour, shade * 0.6))
    for k in range(sides):
        m.tri(ids[-1][k], ids[-1][(k + 1) % sides], top, GOODS, 1.0, (x, rings[-1][0] - 1.0, z))


@near
def jug(m, x, z, base, s=1.0, colour=CLAY, rng=None):
    """A water jug: a wide belly, a narrow neck, a lip and a handle."""
    shade = 0.5 if rng is None else float(rng.uniform(0.38, 0.62))
    turn_shape(m, x, z, [(base, 0.14 * s), (base + 0.2 * s, 0.26 * s), (base + 0.42 * s, 0.22 * s),
                         (base + 0.55 * s, 0.09 * s), (base + 0.66 * s, 0.09 * s), (base + 0.7 * s, 0.13 * s)],
               colour, 6, shade)
    lb.sweep(m, [(x + 0.1 * s, base + 0.64 * s, z), (x + 0.3 * s, base + 0.55 * s, z), (x + 0.2 * s, base + 0.34 * s, z)],
             [0.035 * s] * 3, 3, GOODS, col_fn=lambda *a: paint(colour, shade))


@near
def bowl(m, x, z, base, r=0.2, colour=PALE):
    turn_shape(m, x, z, [(base, r * 0.5), (base + r * 0.6, r), (base + r * 0.62, r * 0.82)], colour, 6)


@near
def basket(m, x, z, base, r=0.3, fill=None, rng=None):
    """A woven basket, empty or heaped."""
    turn_shape(m, x, z, [(base, r * 0.7), (base + r * 0.8, r), (base + r * 0.95, r * 1.04)], STRAW, 6, 0.45)
    if fill is None:
        return
    rng = rng or np.random.RandomState(7)
    for k in range(7):
        a, d = k * 2.4, r * 0.72 * math.sqrt(k / 7.0)
        turn_shape(m, x + d * math.cos(a), z + d * math.sin(a),
                   [(base + r * 0.82, r * 0.14), (base + r * 1.02, r * 0.26)], fill, 4,
                   float(rng.uniform(0.4, 0.62)))


@near
def sack(m, x, z, base, s=1.0, colour=SACK):
    turn_shape(m, x, z, [(base, 0.24 * s), (base + 0.18 * s, 0.33 * s), (base + 0.46 * s, 0.24 * s),
                         (base + 0.56 * s, 0.08 * s), (base + 0.66 * s, 0.12 * s)], colour, 6, 0.45)


@near
def log(m, x, y, z, length, r, along, rng):
    """A split log lying: `along` is the turn of its axis."""
    ax, az = turned(length / 2, 0.0, along)
    sx, sz = turned(0.0, 1.0, along)
    ids = []
    for end in (-1, 1):
        ids.append([m.vert((x + ax * end + sx * r * math.cos(t), y + r * math.sin(t), z + az * end + sz * r * math.cos(t)),
                           paint(WOOD, float(rng.uniform(0.3, 0.55)))) for t in (0.3, 1.56, 2.81, 4.07, 5.33)])
    centre = (x, y, z)
    for k in range(5):
        m.quad(ids[0][k], ids[1][k], ids[1][(k + 1) % 5], ids[0][(k + 1) % 5], GOODS, 1.0, centre)
    for end in (0, 1):
        sign = -1 if end == 0 else 1
        shade = float(rng.uniform(0.12, 0.34))
        cut = [m.vert(m.v[i], paint(CUT, shade)) for i in ids[end]]
        for k in range(1, 4):
            m.tri(cut[0], cut[k], cut[k + 1], GOODS, 1.0, (x - ax * sign, y, z - az * sign))


def firewood(m, x, z, base, rot, length=1.8, rows=4, rng=None):
    """Firewood stacked against a wall that runs along `rot`, the cut ends out."""
    rng = rng or np.random.RandomState(3)
    n = max(int(length / 0.2), 2)
    for row in range(rows):
        for i in range(n - (row % 2) - max(row - 2, 0)):
            u = -length / 2 + 0.2 * i + 0.1 * (row % 2) + 0.1
            dx, dz = turned(u, float(rng.uniform(-0.03, 0.03)), rot)
            log(m, x + dx, base + 0.1 + row * 0.17, z + dz, 0.55, 0.105, rot + math.pi / 2, rng)
    for u in (-length / 2 - 0.06, length / 2 + 0.06):
        dx, dz = turned(u, 0.0, rot)
        block(m, x + dx, base, z + dz, 0.1, rows * 0.17 + 0.12, 0.1, WOOD, 0.4, rot)


@near
def wheel(m, x, y, z, r, rot, lie=False):
    """A cart wheel: a rim and spokes, upright along `rot` (or fallen flat)."""
    def point(t, out):
        if lie:
            return (x + out * math.cos(t), y, z + out * math.sin(t))
        dx, dz = turned(out * math.cos(t), 0.0, rot)
        return (x + dx, y + out * math.sin(t), z + dz)

    lb.sweep(m, [point(t, r) for t in np.linspace(0, 2 * math.pi, 9)], [0.055] * 9, 3, GOODS,
             col_fn=lambda *a: paint(WOOD, 0.35))
    for k in range(3):
        t = k * math.pi / 3
        lb.sweep(m, [point(t, r), point(t + math.pi, r)], [0.03, 0.03], 3, GOODS, col_fn=lambda *a: paint(WOOD, 0.55))


@near
def handcart(m, x, z, base, rot, load="sacks", rng=None):
    """A two-wheeled handcart left where somebody stopped."""
    rng = rng or np.random.RandomState(5)

    def at(u, v):
        dx, dz = turned(u, v, rot)
        return (x + dx, z + dz)

    for k in range(5):
        px, pz = at(0.0, -0.36 + k * 0.18)
        block(m, px, base + 0.55, pz, 1.5, 0.07, 0.16, WOOD, float(rng.uniform(0.42, 0.6)), rot)
    for v in (-0.46, 0.46):
        px, pz = at(0.0, v)
        block(m, px, base + 0.6, pz, 1.55, 0.2, 0.06, WOOD, 0.4, rot)
        px, pz = at(1.15, v * 0.8)
        block(m, px, base + 0.5, pz, 0.9, 0.06, 0.07, WOOD, 0.5, rot)
    for v in (-0.58, 0.58):
        px, pz = at(-0.15, v)
        wheel(m, px, base + 0.46, pz, 0.44, rot)
    px, pz = at(0.65, 0.0)
    block(m, px, base, pz, 0.08, 0.55, 0.08, WOOD, 0.35, rot)
    if load == "sacks":
        for u, v, s in ((-0.4, -0.15, 0.9), (0.1, 0.18, 0.8), (-0.05, -0.2, 0.7)):
            px, pz = at(u, v)
            sack(m, px, pz, base + 0.62, s)
    elif load == "jars":
        for u, v, s in ((-0.45, -0.2, 0.8), (-0.45, 0.2, 0.9), (0.0, 0.0, 0.75), (0.42, 0.18, 0.7)):
            px, pz = at(u, v)
            jug(m, px, pz, base + 0.62, s, rng=rng)
    elif load == "wood":
        firewood(m, x, z, base + 0.6, rot, 1.2, 2, rng)


@near
def bench(m, x, z, base, rot, rng=None, set_table=True):
    """A bench with a bowl on it, and a cup: somebody was eating."""
    block(m, x, base + 0.4, z, 1.5, 0.09, 0.42, WOOD, 0.55, rot)
    for u in (-0.6, 0.6):
        dx, dz = turned(u, 0.0, rot)
        block(m, x + dx, base, z + dz, 0.12, 0.4, 0.36, WOOD, 0.38, rot)
    if set_table:
        dx, dz = turned(0.28, 0.0, rot)
        bowl(m, x + dx, z + dz, base + 0.49, 0.17)
        dx, dz = turned(-0.2, 0.05, rot)
        turn_shape(m, x + dx, z + dz, [(base + 0.49, 0.05), (base + 0.64, 0.07)], CLAY, 6)


@near
def toys(m, x, z, base, kind, rot=0.0):
    """What a child left: a wooden beast on wheels, a hoop and its stick, or a ball and a little boat."""
    if kind % 3 == 0:
        block(m, x, base + 0.14, z, 0.44, 0.18, 0.18, OCHRE, 0.6, rot)
        for u, h, s in ((0.24, 0.28, 0.16), (-0.26, 0.26, 0.07)):
            dx, dz = turned(u, 0.0, rot)
            block(m, x + dx, base + h, z + dz, s, s, s, OCHRE, 0.5, rot)
        for u in (-0.15, 0.15):
            for v in (-0.12, 0.12):
                dx, dz = turned(u, v, rot)
                turn_shape(m, x + dx, z + dz, [(base + 0.02, 0.06), (base + 0.14, 0.06)], MADDER, 6)
    elif kind % 3 == 1:
        wheel(m, x, base + 0.05, z, 0.36, rot, lie=True)
        lb.sweep(m, [(x + 0.3, base + 0.06, z + 0.3), (x + 0.75, base + 0.08, z - 0.2)], [0.025, 0.025], 4, GOODS,
                 col_fn=lambda *a: paint(CUT, 0.5))
    else:
        turn_shape(m, x, z, [(base, 0.05), (base + 0.06, 0.13), (base + 0.18, 0.13), (base + 0.24, 0.05)], RED, 8)
        block(m, x + 0.45, base + 0.02, z + 0.2, 0.34, 0.09, 0.14, BLUE, 0.6, rot)
        block(m, x + 0.45, base + 0.11, z + 0.2, 0.03, 0.22, 0.03, CUT, 0.5, rot)


@near
def stool(m, x, z, base, rot=0.0):
    block(m, x, base + 0.34, z, 0.4, 0.07, 0.4, WOOD, 0.55, rot)
    for u in (-0.13, 0.13):
        for v in (-0.13, 0.13):
            dx, dz = turned(u, v, rot)
            block(m, x + dx, base, z + dz, 0.07, 0.34, 0.07, WOOD, 0.35, rot)


def cloth(m, top_left, top_right, drop, colour, shade=0.5, sway=1.0, rng=None, cols=2, rows=2):
    """A piece of washing: pinned along its top edge, it hangs `drop` metres and its foot swings."""
    rng = rng or np.random.RandomState(9)
    a, b = np.array(top_left, float), np.array(top_right, float)
    along = b - a
    side = np.array((-along[2], 0.0, along[0]))
    side /= max(np.linalg.norm(side), 1e-6)
    grid = []
    for j in range(rows + 1):
        t = j / rows
        row = []
        for i in range(cols + 1):
            u = i / cols
            p = a + along * u + np.array((0.0, -drop * t * (1.0 + 0.08 * math.sin(u * 9.0)), 0.0))
            p += side * (0.07 * math.sin(u * 7.0 + colour) * t)
            row.append(m.vert(p, paint(colour, shade * (1.0 - 0.16 * t + 0.08 * (i % 2)), sway * t)))
        grid.append(row)
    for j in range(rows):
        for i in range(cols):
            m.quad(grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i], GOODS)


def washing_line(m, a, b, rng, sag=0.25, low=2.05):
    """A line from a to b with washing on it; nothing hangs lower than `low` over the ground."""
    a, b = np.array(a, float), np.array(b, float)

    def on(t):
        return a + (b - a) * t + np.array((0.0, -sag * 4.0 * t * (1.0 - t), 0.0))

    lb.sweep(m, [tuple(on(t)) for t in np.linspace(0, 1, 6)], [0.022] * 6, 3, GOODS,
             col_fn=lambda *x: paint(IRON, 0.5))
    length = float(np.linalg.norm(b - a))
    t = 0.5 / length
    while True:
        width = float(rng.uniform(0.4, 1.0))
        end = t + width / length
        if end > 1.0 - 0.4 / length:
            break
        p, q = on(t), on(end)
        drop = min(float(rng.uniform(0.45, 1.0)), min(p[1], q[1]) - low)
        if drop > 0.25:
            cloth(m, p, q, drop, CLOTHS[int(rng.randint(len(CLOTHS)))], float(rng.uniform(0.42, 0.62)), rng=rng)
        t = end + float(rng.uniform(0.12, 0.55)) / length


def post(m, x, z, height, colour=WOOD, base=0.0, width=0.14):
    block(m, x, base - 0.02, z, width, height + 0.02, width, colour, 0.35)


def awning(m, x, z, base, dx, dz, rng, width=2.2, reach=1.25, high=2.95, colour=None):
    """A cloth roof over a door on a wall whose face passes (x, z) and looks towards (dx, dz), on two thin poles."""
    ex, ez = -dz, dx
    colour = colour if colour is not None else (MADDER, BLUE, OCHRE, GREEN)[int(rng.randint(4))]
    n = 5
    for i in range(n):
        u0, u1 = -width / 2 + width * i / n, -width / 2 + width * (i + 1) / n
        c = paint(colour if i % 2 == 0 else LINEN, 0.44)
        pts = []
        for u, out, y in ((u0, 0.0, high), (u1, 0.0, high), (u1, reach, high - 0.42), (u0, reach, high - 0.42)):
            pts.append(m.vert((x + ex * u + dx * out, base + y, z + ez * u + dz * out), c))
        m.quad(*pts, GOODS)
        hem = [m.vert((x + ex * u + dx * reach, base + high - 0.42 - h, z + ez * u + dz * reach), paint(colour, 0.4, 0.25 * h))
               for u, h in ((u0, 0.0), (u1, 0.0), ((u0 + u1) / 2, 0.22))]
        m.tri(*hem, GOODS)
    for u in (-width / 2 + 0.05, width / 2 - 0.05):
        post(m, x + ex * u + dx * reach, z + ez * u + dz * reach, high - 0.44, base=base, width=0.08)


@near
def rug(m, x, z, y, dx, dz, rng, width=1.3, drop=1.1):
    """A rug hung out over a sill or a wall to air."""
    ex, ez = -dz, dx
    a = (x - ex * width / 2 + dx * 0.06, y, z - ez * width / 2 + dz * 0.06)
    b = (x + ex * width / 2 + dx * 0.06, y, z + ez * width / 2 + dz * 0.06)
    colour = (MADDER, BLUE, OCHRE)[int(rng.randint(3))]
    cloth(m, a, b, drop, colour, 0.45, 0.12, rng)
    block(m, x + dx * 0.07, y - drop * 0.6, z + dz * 0.07, width * abs(ex) + 0.02 * abs(dx), 0.14,
          width * abs(ez) + 0.02 * abs(dz), LINEN, 0.35)


def smoke(m, x, y, z, at, height=7.0):
    """Thin smoke from a roof: two ribbons across each other. `at`: its place in the city's queue of lights."""
    for ex, ez in ((1.0, 0.0), (0.0, 1.0)):
        rows = []
        for j in range(8):
            t = j / 7.0
            half = 0.16 + 0.75 * t
            lean = 0.25 * math.sin(t * 5.0 + ex)
            rows.append([m.vert((x + ex * (s * half + lean), y + height * t, z + ez * (s * half + lean)),
                                (at, t, (s + 1) / 2)) for s in (-1, 0, 1)])
        for low, high in zip(rows, rows[1:]):
            for i in range(2):
                m.quad(low[i], low[i + 1], high[i + 1], high[i], SMOKE)


@near
def doorstep(m, x, z, base, dx, dz, rng):
    """A worn step before a door, and a mat on it."""
    wide = abs(dz)
    block(m, x + dx * 0.42, base, z + dz * 0.42, 1.7 if wide else 0.85, 0.07, 0.85 if wide else 1.7, PALE, 0.02)
    block(m, x + dx * 0.55, base + 0.07, z + dz * 0.55, 0.9 if wide else 0.45, 0.025, 0.45 if wide else 0.9,
          (MADDER, OCHRE, GREEN)[int(rng.randint(3))], 0.3)


def by_a_door(m, x, z, base, dx, dz, rng):
    """What stands by a door of the city: always a jug of water, then something of the house."""
    ex, ez = -dz, dx
    along = math.atan2(-ez, ex)

    def at(u, out):
        return x + ex * u + dx * out, z + ez * u + dz * out

    doorstep(m, x, z, base, dx, dz, rng)
    side = -1 if rng.uniform() < 0.5 else 1
    px, pz = at(side * 1.1, 0.36)
    jug(m, px, pz, base, float(rng.uniform(0.9, 1.2)), (CLAY, CLAY, PALE)[int(rng.randint(3))], rng)
    px, pz = at(side * 1.55, 0.3)
    jug(m, px, pz, base, float(rng.uniform(0.6, 0.85)), rng=rng)
    other = -side
    pick = int(rng.randint(6))
    px, pz = at(other * 1.5, 0.36)
    if pick == 0:
        basket(m, px, pz, base, 0.32, (RED, YELLOW, LEAF)[int(rng.randint(3))], rng)
        px, pz = at(other * 2.1, 0.32)
        basket(m, px, pz, base, 0.24, None, rng)
    elif pick == 1:
        px, pz = at(other * 1.8, 0.4)
        bench(m, px, pz, base, along, rng)
    elif pick == 2:
        px, pz = at(other * 1.9, 0.34)
        firewood(m, px, pz, base, along, 1.6, 4, rng)
    elif pick == 3:
        sack(m, px, pz, base, 1.1)
        px, pz = at(other * 1.95, 0.3)
        sack(m, px, pz, base, 0.85)
    elif pick == 4:
        px, pz = at(other * 1.45, 0.7)
        toys(m, px, pz, base, int(rng.randint(3)), along)
    else:
        stool(m, px, pz, base, along)
        bowl(m, px, pz, base + 0.41, 0.15)
    if rng.uniform() < 0.34:
        awning(m, x, z, base, dx, dz, rng)


# ---------------------------------------------------------------------------------------------------------
# The street underfoot
# ---------------------------------------------------------------------------------------------------------

@near
def flag(m, x, z, sx, sz, rng, tint=None):
    """A big flagstone, a finger proud of the ground."""
    tone = float(rng.uniform(0.62, 1.0)) if tint is None else tint
    rot = float(rng.uniform(-0.04, 0.04))
    pts = []
    for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        px, pz = turned(a * sx / 2 - a * rng.uniform(0, 0.14), b * sz / 2 - b * rng.uniform(0, 0.14), rot)
        pts.append(m.vert((x + px, 0.028, z + pz), (tone, tone, tone)))
    m.quad(*pts, "native_stone", 1.0, (x, -1.0, z))


def worn_path(m, rng, half=1.35, z=0.0, x0=-5.0, x1=5.0):
    """The way people walked: a ragged band of flags along x."""
    x = x0
    while x < x1 - 0.2:
        w = min(float(rng.uniform(0.9, 1.9)), x1 - x)
        split = float(rng.uniform(-0.35, 0.35))
        flag(m, x + w / 2, z + (split - half) / 2, w - 0.09, half + split - 0.09, rng)
        flag(m, x + w / 2, z + (split + half) / 2, w - 0.09, half - split - 0.09, rng)
        x += w


@near
def drain(m, z, rng, x0=-5.0, x1=5.0):
    """A stone gutter along x with a dark channel and an iron grate in it."""
    for side in (-0.3, 0.3):
        x = x0
        while x < x1 - 0.1:  # kerb stones of uneven lengths, not a painted line
            w = min(float(rng.uniform(0.7, 1.5)), x1 - x)
            tone = float(rng.uniform(0.75, 1.0))
            block(m, x + w / 2, 0.0, z + side, w - 0.07, 0.05, 0.19, 0, mat="native_stone", col=(tone, tone, tone))
            x += w
    block(m, (x0 + x1) / 2, 0.0, z, x1 - x0, 0.022, 0.4, IRON, 0.25)
    g = float(rng.uniform(x0 + 1.5, x1 - 1.5))
    for k in range(7):
        block(m, g - 0.42 + 0.14 * k, 0.02, z, 0.05, 0.035, 0.6, IRON, 0.9)


def puddle(m, x, z, r, at, rng, warm=1.0, y=0.033):
    """Water standing in a worn place, with a streak of the light of the window `at` across it."""
    sides = 12
    stretch = float(rng.uniform(1.1, 1.8))
    a0 = float(rng.uniform(0, math.pi))
    rim = []
    for k in range(sides):
        t = k * 2 * math.pi / sides
        rr = r * float(rng.uniform(0.7, 1.15))
        px, pz = turned(rr * stretch * math.cos(t), rr * math.sin(t), a0)
        rim.append(m.vert((x + px, y, z + pz), (at, 0.0, 0.0)))
    centre = m.vert((x, y, z), (at, 0.0, 1.0))
    # a short bright streak inside, off the middle
    sx, sz = turned(r * 0.55, 0.0, a0 + 0.8)
    glint = m.vert((x + sx * 0.6, y + 0.002, z + sz * 0.6), (at, warm, 1.0))
    ring = []
    for k in range(6):
        t = k * math.pi / 3
        px, pz = turned(r * 0.92 * math.cos(t), r * 0.2 * math.sin(t), a0)
        ring.append(m.vert((x + sx * 0.6 + px, y + 0.002, z + sz * 0.6 + pz), (at, 0.0, 1.0)))
    for k in range(6):
        m.tri(ring[k], ring[(k + 1) % 6], glint, PUDDLE, 1.0, (x, -1.0, z))
    for k in range(sides):
        m.tri(rim[k], rim[(k + 1) % sides], centre, PUDDLE, 1.0, (x, -1.0, z))


@near
def inlay(m, a, b, width=0.11, shade=0.6, colour=IRON):
    """A groove carved into the street from a to b (x, z): dark, as a shadow in stone."""
    ax, az = a
    bx, bz = b
    length = math.hypot(bx - ax, bz - az)
    rot = math.atan2(-(bz - az), bx - ax)
    block(m, (ax + bx) / 2, 0.0, (az + bz) / 2, length, 0.042, width, colour, shade, rot)
