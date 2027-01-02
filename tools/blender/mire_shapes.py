"""The shapes of the Warm Mire that mire_blocks.py adds to its catalogues: the land that rises out of the bog
(hummocks, whalebacks, banks, pools, barrows), the great things that stand once in a world, the scenes of a place that
sinks, the pieces seen from far off and the silhouettes beyond the edge of the world.

A piece with no prop is land alone: mods/core/warm_mire_land.gd lets what stands above the plain rise out of the water.
A piece with props on a slope is tagged "wm_land" and gets firm ground over all its footprint.
"""

import math

import numpy as np

import level_blocks as lb
import mire_trees as trees
import scene_blocks as scene

FOOT = -1.3  # under the bed of the bog
WATER = -0.35


# ---------------------------------------------------------------------------------------------------------
# Land
# ---------------------------------------------------------------------------------------------------------

STEEPEST = 0.66  # rise over run: a little under what the catalogue refuses


def gentle(h):
    """The same shape, lowered until its steepest face can be walked."""
    g1, g2 = lb.face_gradients(h)
    steep = float(max(g1.max(), g2.max()))
    return h if steep <= STEEPEST else h * (STEEPEST / steep)


def land(seed, blobs, noise=0.04, fade=2.0, props=None):
    """Blobs (cx, cz, rx, rz, angle, height, flat), negative ones hollows; `props(f, p)` stands on it and may
    give the final height."""
    def build(f, p):
        h = np.zeros_like(f.X)
        for n, (cx, cz, rx, rz, ang, height, flat) in enumerate(blobs):
            h = h + f.blob(cx, cz, rx, rz, ang, height, flat=flat, warp=0.1, seed=seed + n)
        h = gentle((h + noise * f.noise(seed + 41, 6.0, 2)) * f.window(fade))
        if props:
            props(f, p, h)
        return h

    return build


def height_at(f, h, x, z):
    return lb.tri_height(h, f.w, f.d, x, z)


def stones_on(stones):
    """Standing stones set on whatever the ground is there: (x, z, wide, deep, tall, lean_x, lean_z, yaw)."""
    def put(f, p, h):
        for n, (x, z, wx, wz, tall, lx, lz, yaw) in enumerate(stones):
            base = height_at(f, h, x, z) - 0.25
            m = lb.Mesh()
            rng = np.random.RandomState(900 + n)
            rings = []
            for t, k in ((0.0, 1.0), (0.5, 0.86), (1.0, 0.62)):
                rings.append([(x + lx * t + c * wx / 2 * k * math.cos(yaw) - s * wz / 2 * k * math.sin(yaw),
                               base + tall * t + (rng.uniform(-0.03, 0.03) if t == 1.0 else 0.0),
                               z + lz * t + c * wx / 2 * k * math.sin(yaw) + s * wz / 2 * k * math.cos(yaw))
                              for c, s in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
            for low, high in zip(rings[:-1], rings[1:]):
                lb.add_solid(p.solid, lb.prism([low, high], 1.1), "native_stone", rng, 1.15, bottom=False)
            wide = (abs(wx * math.cos(yaw)) + abs(wz * math.sin(yaw))) * 1.0 + abs(lx) * 0.8
            deep = (abs(wx * math.sin(yaw)) + abs(wz * math.cos(yaw))) * 1.0 + abs(lz) * 0.8
            p.boxes.append([round(v, 3) for v in (x + lx * 0.5, base + tall * 0.5, z + lz * 0.5, wide, tall, deep)])

    return put


def tussocks(seed, count, spread):
    """A field of small humps, each a clump's foot, with black water between."""
    rng = np.random.RandomState(seed)
    blobs = []
    tries = 0
    while len(blobs) < count and tries < 400:
        tries += 1
        cx, cz = rng.uniform(-spread, spread), rng.uniform(-spread, spread)
        if any(math.hypot(cx - b[0], cz - b[1]) < 3.4 for b in blobs):
            continue
        r = rng.uniform(1.7, 2.4)
        blobs.append((cx, cz, r, r * rng.uniform(0.8, 1.25), rng.uniform(0, 180), rng.uniform(0.65, 0.95), 0.15))
    return land(seed, blobs, 0.03, 1.5)


def terraces(seed):
    """Steps of the ancients, three of them, each with a broken kerb of stone along its lip."""
    def build(f, p):
        dist = np.maximum(np.abs(f.X) * 0.9, np.abs(f.Z) * 1.0) + 0.6 * f.noise(seed, 7.0, 2)
        h = np.zeros_like(f.X)
        for edge in (11.0, 8.0, 5.0):
            h = h + 0.62 * np.clip((edge - dist) / 1.4 + 0.5, 0.0, 1.0)
        h = h * f.window(2.0)
        rng = lb.look_rng(seed)
        for edge, top in ((11.0, 0.62), (8.0, 1.24), (5.0, 1.86)):
            for side in range(4):
                for along in np.arange(-edge + 1.3, edge - 1.0, 2.5):
                    if rng.uniform() < 0.28:
                        continue
                    x, z = ((along, -edge / 1.0), (along, edge / 1.0), (-edge / 0.9, along), (edge / 0.9, along))[side]
                    x, z = max(min(x, 14.0), -14.0), max(min(z, 14.0), -14.0)
                    long = rng.uniform(1.5, 2.3)
                    sx, sz = (long, 0.7) if side < 2 else (0.7, long)
                    y = height_at(f, h, x, z)
                    p.solid_box(x, z, sx, sz, y - 0.5, y + rng.uniform(0.15, 0.4), "native_stone", bevel=0.12,
                                tint=rng.uniform(0.85, 1.15), worn=True)
        for x, z, tall in ((-2.6, -1.8, 4.2), (1.8, 2.0, 2.2), (2.6, -2.4, 5.4)):
            y = height_at(f, h, x, z)
            lb.column(p, x, z, 1.1, y - 0.4, y + tall, glow=False)
        return h

    return build


def causeway(seed):
    """A raised way of the ancients, half sunk: a bank with slabs on its crown and posts along one side."""
    def build(f, p):
        along = f.noise(seed, 11.0, 2) * 0.12
        h = 1.35 * lb.smoothstep(np.clip((5.0 - np.abs(f.X)) / 3.0, 0.0, 1.0)) * lb.smoothstep(
            np.clip((14.0 - np.abs(f.Z)) / 5.0, 0.0, 1.0)) * (1.0 + along)
        h = h * f.window(1.0)
        rng = lb.look_rng(seed)
        for n in range(9):
            z = -10.4 + 2.6 * n
            if rng.uniform() < 0.2:
                continue
            y = height_at(f, h, 0.0, z)
            tilt = rng.uniform(-0.12, 0.12)
            p.solid_box(tilt, z + rng.uniform(-0.2, 0.2), rng.uniform(3.2, 3.8), 2.3, y - 0.5, y + 0.08, "native_stone",
                        bevel=0.07, tint=rng.uniform(0.9, 1.15), worn=True)
        for z, tall in ((-10.0, 2.6), (-4.0, 1.0), (2.0, 3.4), (8.0, 1.8)):
            y = height_at(f, h, 2.7, z)
            p.solid_box(2.7, z, 0.75, 0.75, y - 0.6, y + tall, "native_stone", bevel=0.1, worn=True)
        return h

    return build


def barrow(seed):
    """A long green mound with a door of stone in its flank, and nobody knows what is inside."""
    def put(f, p, h):
        stones_on(((-9.0, -5.5, 1.1, 0.8, 2.4, -0.3, 0.0, 0.3), (-3.0, -8.0, 1.0, 0.7, 1.9, 0.0, -0.3, -0.2),
                   (6.0, -7.4, 1.2, 0.8, 2.8, 0.2, -0.2, 0.1), (10.5, -2.0, 0.9, 0.8, 1.7, 0.3, 0.0, 0.8),
                   (9.0, 6.2, 1.0, 0.8, 2.1, 0.2, 0.3, -0.5)))(f, p, h)
        rng = lb.look_rng(seed)
        z = 7.4
        y = height_at(f, h, 0.0, z) - 0.4
        for x in (-2.0, 2.0):
            p.solid_box(x, z + 0.4, 1.2, 1.6, y, y + 3.6, "native_stone", bevel=0.14, tint=1.0, worn=True)
        p.solid_box(0.0, z + 0.4, 6.0, 2.0, y + 3.6, y + 4.6, "native_stone", bevel=0.2, tint=1.15)
        p.solid_box(0.0, z - 0.4, 2.8, 0.5, y, y + 3.6, "native_stone", tint=0.25)

    return land(seed, ((0.0, -0.5, 13.0, 9.5, 8, 4.2, 0.18), (-6.0, 1.0, 6.0, 6.0, 0, 0.8, 0.0)), 0.1, 2.0, put)


def peat_bank(seed):
    """A bank of peat the water has cut into: a steep black face on one side, a long way up on the other."""
    def build(f, p):
        top = 2.9
        ramp = np.clip((f.Z + 10.0) / 14.0, 0.0, 1.0)
        face = np.clip((5.5 - f.Z + 1.2 * f.noise(seed, 9.0, 2)) / 4.2, 0.0, 1.0)
        sides = np.clip((13.0 - np.abs(f.X) + 2.0 * f.noise(seed + 1, 8.0, 2)) / 6.0, 0.0, 1.0)
        h = top * lb.smoothstep(ramp) * face * lb.smoothstep(sides) + 0.12 * f.noise(seed + 2, 4.0, 2)
        h = gentle(h * f.window(2.0))
        rng = lb.look_rng(seed)
        for x in np.arange(-9.0, 10.0, 3.7):
            z = 6.8 + rng.uniform(-0.5, 0.8)
            p.solid_box(x + rng.uniform(-0.8, 0.8), z, rng.uniform(1.0, 2.2), rng.uniform(0.9, 1.4), -0.4, rng.uniform(0.3, 0.9),
                        "rock_brown", bevel=0.3, tint=0.6, worn=True)
        return h

    return build


def mud_cone(seed):
    """Where the warm breath comes up: a low cone of pale silt with a mouth."""
    return land(seed, ((0.0, 0.0, 8.6, 8.6, 0, 3.1, 0.12), (0.0, 0.0, 3.2, 3.2, 0, -1.7, 0.1), (5.0, 4.0, 4.0, 3.0, 40, 0.5, 0.0)),
                0.06, 2.0)


def land_catalogue(add):
    def piece(pid, size, weight, build, props=False):
        add("wm_land_" + pid, size, weight, ["terrain"] + (["wm_land"] if props else []), build)

    piece("hummock_1x1_a", (1, 1), 1.4, land(7001, ((-0.6, 0.4, 4.2, 3.2, 35, 1.7, 0.1),)))
    piece("hummock_1x1_b", (1, 1), 1.2, land(7002, ((1.2, -1.0, 3.2, 3.6, 0, 1.4, 0.1), (-2.0, 2.0, 2.4, 2.4, 0, 0.9, 0.0))))
    piece("knoll_2x2_a", (2, 2), 1.0, land(7011, ((0.5, -0.8, 8.6, 7.4, 20, 3.4, 0.15), (-5.0, 5.0, 3.8, 3.8, 0, 0.9, 0.0))))
    piece("knoll_2x2_b", (2, 2), 0.8, land(7012, ((-2.0, 2.0, 7.4, 8.4, -30, 2.8, 0.1), (4.4, -4.0, 4.6, 4.0, 40, 1.8, 0.0))))
    piece("drumlin_2x3_a", (2, 3), 1.0, land(7021, ((0.0, -0.5, 8.4, 13.6, 10, 3.9, 0.12),)))
    piece("mound_3x3_a", (3, 3), 0.9, land(7031, ((-1.0, 0.5, 13.8, 12.6, -20, 5.4, 0.16), (9.0, -8.0, 4.6, 4.0, 0, 1.3, 0.0)), 0.12, 2.0,
                                           stones_on(((-2.4, -1.0, 1.5, 0.9, 5.2, -0.4, 0.1, 0.2), (1.2, 0.8, 1.2, 0.8, 3.2, 0.2, 0.2, -0.6),
                                                      (-0.2, 2.6, 0.9, 0.7, 2.0, 0.0, 0.3, 1.1)))), True)
    piece("barrow_3x3_a", (3, 3), 0.6, barrow(7041), True)
    piece("ridge_1x3_a", (1, 3), 0.9, land(7051, ((-0.6, -3.0, 4.6, 10.5, 6, 2.3, 0.1), (1.0, 7.0, 4.0, 6.5, -14, 1.9, 0.0))))
    piece("ridge_2x4_a", (2, 4), 0.7, land(7052, ((-2.6, -9.0, 6.6, 10.0, 18, 3.2, 0.1), (1.8, 0.5, 6.8, 9.0, -16, 3.8, 0.1),
                                                  (-1.4, 10.5, 6.0, 8.0, 14, 2.6, 0.0)), 0.1))
    piece("bank_3x2_a", (3, 2), 0.7, peat_bank(7061), True)
    piece("horseshoe_3x3_a", (3, 3), 0.7, land(7071, ((-8.0, 0.0, 6.0, 9.5, 0, 3.0, 0.1), (0.0, -8.5, 10.0, 5.8, 0, 3.4, 0.1),
                                                      (8.0, -0.5, 6.0, 9.0, 8, 2.6, 0.1), (0.0, 2.0, 7.0, 7.0, 0, -1.25, 0.2))))
    piece("pool_2x2_a", (2, 2), 1.0, land(7081, ((-5.6, -3.0, 4.6, 5.6, 0, 1.2, 0.0), (5.4, 3.6, 4.6, 4.6, 0, 1.0, 0.0),
                                                 (1.0, -0.6, 6.8, 5.6, 30, -1.3, 0.3))))
    piece("pools_3x3_a", (3, 3), 0.7, land(7082, ((-6.5, -5.5, 6.0, 4.6, 20, -1.3, 0.3), (5.0, -2.0, 5.0, 6.4, -30, -1.3, 0.3),
                                                  (-3.5, 6.5, 5.6, 4.2, 0, -1.2, 0.3), (7.5, 8.0, 4.6, 4.2, 0, 1.5, 0.0),
                                                  (-10.0, 2.0, 4.0, 5.0, 0, 1.3, 0.0), (0.5, -10.0, 5.0, 3.6, 0, 1.1, 0.0))))
    piece("tussocks_2x2_a", (2, 2), 1.2, tussocks(7091, 15, 7.8))
    piece("terraces_3x3_a", (3, 3), 0.5, terraces(7101), True)
    piece("causeway_1x3_a", (1, 3), 0.6, causeway(7111), True)
    piece("cone_2x2_a", (2, 2), 0.6, mud_cone(7121))


# ---------------------------------------------------------------------------------------------------------
# The great things: each stands once in a world
# ---------------------------------------------------------------------------------------------------------

def beam(p, a, b, r, mat="bone", col=None, sides=6, rng=None):
    lb.sweep(p.aerial, [a, b], [r, r * 0.85], sides, mat, col_fn=(lambda q, t: col) if col else None, rng=rng)


def stilts(wood, seed):
    """The stilts of a hut that was carried away: six posts as high as a tower, braces, what is left of the floor."""
    def build(f, p):
        rng = lb.look_rng(seed)
        p.structure_pad(0.0, 0.0, 9.0, 9.0)
        feet = ((-6.2, -5.0), (0.2, -5.6), (6.4, -4.6), (-6.6, 5.2), (-0.2, 5.8), (6.0, 5.0))
        tops = []
        for n, (x, z) in enumerate(feet):
            high = 17.0 - rng.uniform(0.0, 4.5) * (1 if n % 2 else 0.3)
            tip = (x * 0.72 + rng.uniform(-0.5, 0.5), high, z * 0.72 + rng.uniform(-0.5, 0.5))
            lb.sweep(p.aerial, [(x, FOOT, z), (x * 0.92, high * 0.4, z * 0.92), tip], [1.05, 0.72, 0.5], 7, "bone",
                     col_fn=lambda q, t: wood, rng=rng)
            p.solid_box(x * 0.99, z * 0.99, 1.3, 1.3, FOOT, 3.0, "bone", tint=0.3)
            tops.append((tip[0] * 0.98, high - 2.4, tip[2] * 0.98))
        for a, b in ((0, 1), (1, 2), (3, 4), (4, 5), (0, 3), (2, 5), (1, 4)):
            pa, pb = tops[a], tops[b]
            y = min(pa[1], pb[1])
            beam(p, (pa[0], y, pa[2]), (pb[0], y - rng.uniform(0.0, 1.0), pb[2]), 0.34, col=wood, rng=rng)
        for a, b in ((0, 1), (4, 5), (0, 3)):
            beam(p, (feet[a][0] * 0.95, 2.6, feet[a][1] * 0.95), (tops[b][0], tops[b][1] - 2.0, tops[b][2]), 0.24, col=wood, rng=rng)
        # What is left of the floor, fallen at one end, and the boards it dropped.
        level = min(t[1] for t in tops[:5]) + 0.2
        for n in range(11):
            x = -4.6 + 0.92 * n
            if n in (3, 8, 9):
                continue
            drop = max(0, n - 6) * 0.75
            lb.sweep(p.aerial, [(x, level, -4.4 - rng.uniform(0, 0.8)), (x + 0.2, level - drop, 4.2 + rng.uniform(0, 0.8))],
                     [0.28, 0.24], 4, "bone", col_fn=lambda q, t: wood, rng=rng, rot=math.pi / 4)
        for x, z, turn in ((8.6, 1.5, 0.4), (7.0, -8.2, 1.4), (-8.8, -1.0, 1.9)):
            dx, dz = math.cos(turn) * 2.6, math.sin(turn) * 2.6
            lb.sweep(p.aerial, [(x - dx, -0.3, z - dz), (x + dx, 0.5, z + dz)], [0.3, 0.24], 4, "bone",
                     col_fn=lambda q, t: wood, rng=rng, rot=math.pi / 4)
        return 0.05 * f.noise(seed, 6.0, 2) * f.window(2.0)

    return build


def leaning_tower(seed):
    """A tower of the ancients sunk to its knees and going over: a shaft in storeys, each a step further out."""
    def build(f, p):
        rng = lb.look_rng(seed)
        p.structure_pad(0.0, 0.0, 10.0, 8.0)
        lean, x, y = 0.0, -3.4, -0.5
        width = 8.4
        for n in range(9):
            tall = 4.2 - 0.12 * n
            x1 = x + 0.34 + 0.11 * n
            rings = [lb.cut_rect(cx - width / 2, cx + width / 2, -width / 2, width / 2, width * 0.18, cy)
                     for cx, cy in ((x, y), (x1, y + tall))]
            faces = lb.chip(lb.prism(rings, 1.08), rng, 1.1, 2 if n > 5 else 0)
            lb.add_solid(p.solid if n < 2 else p.aerial, faces, "native_stone", rng, 1.0)
            if n < 2:
                p.boxes.append([round(v, 3) for v in ((x + x1) / 2, y + tall / 2, 0.0, width * 1.09 + x1 - x, tall, width * 1.09)])
            ledge = width * 0.62
            lb.add_solid(p.aerial, lb.prism([lb.cut_rect(x1 - ledge, x1 + ledge, -ledge, ledge, ledge * 0.3, yy)
                                             for yy in (y + tall - 0.35, y + tall + 0.35)], 1.2), "native_stone", rng, 1.25)
            x, y = x1, y + tall
            width *= 0.945
        for dx, dz, high in ((-1.6, -1.2, 5.5), (1.4, 1.0, 3.0)):
            lb.sweep(p.aerial, [(x + dx, y - 0.4, dz), (x + dx * 1.6, y + high, dz * 1.5)], [0.9, 0.25], 4, "native_stone",
                     rot=math.pi / 4, rng=rng)
        for cx, cz, sx, sz, top in ((6.4, 5.4, 3.2, 2.6, 1.7), (-8.4, -4.6, 2.4, 3.0, 2.2), (8.8, -2.0, 1.8, 1.8, 1.0),
                                    (-6.0, 7.2, 2.2, 1.6, 0.8)):
            p.solid_box(cx, cz, sx, sz, -0.6, top, "native_stone", bevel=0.35, tint=0.9, worn=True)
        return 0.06 * f.noise(seed, 7.0, 2) * f.window(2.0)

    return build


def root_plate(seed):
    """A tree that was bigger than any: it went over, and its roots stand up like a wheel as high as a house."""
    def build(f, p):
        rng = lb.look_rng(seed)
        p.structure_pad(0.0, 0.0, 10.0, 12.0)
        hub = (0.0, 6.0, 3.0)
        spare = lb.Mesh()  # takes what is only drawn from `rng`, so the wheel keeps its spokes and its boxes
        lb.icosphere(spare, hub, 4.2, "bone", rng, 1.15, 0.2)
        for x in (-3.2, 0.0, 3.2):
            p.solid_box(x, 3.0, 3.0, 3.0, -0.3, 7.0, "bone", tint=0.3)
        dice = np.random.RandomState(seed + 3)
        # The plate itself: a wall of wood that closes the boxes in, humped along its top.
        plate = [(-4.0, 0.4, 3.0), (-3.9, 5.8, 3.0), (-2.4, 6.9, 3.1), (0.0, 6.5, 3.0), (2.4, 7.0, 2.9), (3.9, 5.7, 3.0),
                 (4.0, 0.3, 3.0)]
        trees.web_root(p.aerial, plate, [0.95, 1.7, 1.8, 2.0, 1.75, 1.7, 0.95], seed + 1, trees.dry_ground, -0.4, 20.0, 9,
                       ribs=1.5, mat=trees.tk.DEAD, base=1.5)
        for k in range(15):
            a = 2 * math.pi * k / 15 + rng.uniform(-0.18, 0.18)
            reach = rng.uniform(8.0, 12.6)
            mid = (math.cos(a) * reach * 0.55, hub[1] + math.sin(a) * reach * 0.52, hub[2] + rng.uniform(-0.6, 1.4))
            tip = (math.cos(a + rng.uniform(-0.25, 0.25)) * reach, hub[1] + math.sin(a) * reach, hub[2] + rng.uniform(-0.4, 2.4))
            tip = (max(min(tip[0], 14.5), -14.5), max(tip[1], -0.8), tip[2])
            lb.sweep(spare, [hub, mid, tip], [1.6, 0.72, 0.1], 6, "bone", rng=rng)
            # A root of the wheel: out from the middle, crooked, parted at its end.
            start = (math.cos(a) * 1.0, hub[1] + math.sin(a) * 1.0, hub[2] + 1.6)
            front = (mid[0], mid[1], mid[2] + 0.9)
            far = tuple(front[i] + (tip[i] - front[i]) * 0.55 + dice.uniform(-0.8, 0.8) for i in range(3))
            trees.wood(p.aerial, [start, front, far, tip], [1.45, 0.86, 0.46, 0.08], seed + 10 + k, 7, 0.22, smooth=True,
                       step=2.4, cap0="point", twist=0.5)
            if k % 2 == 0:
                turn = a + dice.choice((-1.0, 1.0)) * dice.uniform(0.35, 0.6)
                end = (math.cos(turn) * reach * 0.86, max(hub[1] + math.sin(turn) * reach * 0.86, -0.5), tip[2] - 0.6)
                trees.wood(p.aerial, [front, far, end], [0.55, 0.34, 0.05], seed + 30 + k, 5, 0.14, cap0=None, twist=0.6)
            if math.sin(a) > 0.2 and k % 2:
                trees.drape(p.aerial, [front, far], 2.6, seed + 50 + k, 0.95, 2.0)
        trunk_pts = [(0.0, 5.0, 2.0), (0.6, 3.4, -5.0), (-0.8, 2.0, -11.5), (-1.6, 0.6, -12.8)]
        lb.sweep(spare, trunk_pts, [3.1, 2.5, 1.9, 1.5], 10, "bone", rng=rng, caps=(False, True))
        fine = [trunk_pts[0], (0.25, 4.7, -0.1), (0.4, 4.4, -1.5), trunk_pts[1], (-0.1, 2.7, -8.2), trunk_pts[2], trunk_pts[3]]
        radii = [2.75, 2.65, 2.55, 2.45, 2.25, 1.95, 1.6]
        first = len(p.aerial.v)
        trees.web_root(p.aerial, fine, radii, seed + 2, trees.dry_ground, -0.4, 20.0, 12, 0.86, mat=trees.tk.DEAD, base=1.65, wall_from=1)
        # The way under the trunk by the plate stays open (no boxes stand there): neither wall nor ribs go down into it.
        trees._ribs(p.aerial, fine[2:], radii[2:], seed + 2, trees.dry_ground, -0.4, 20.0, 0.86, 1.7, 1.65)
        # Moss has taken its back: "near the ground" is what the wood's shader grows it by.
        back_z, back_y = [q[2] for q in fine][::-1], [q[1] + 0.35 * r for q, r in zip(fine, radii)][::-1]
        for i in range(first, len(p.aerial.v)):
            shade, near, tone = p.aerial.col[i]
            over = float(np.clip((p.aerial.v[i][1] - np.interp(p.aerial.v[i][2], back_z, back_y)) / 1.5, 0.0, 1.0))
            p.aerial.col[i] = (shade, max(near, over * 0.9), tone)
        for k, ang in enumerate((0.4, 1.35, 2.3, 2.9)):
            along = [(q[0] + math.cos(ang + i * 0.5) * r * 1.0, q[1] + math.sin(ang + i * 0.5) * r * 1.0, q[2])
                     for i, (q, r) in enumerate(zip(fine, radii))]
            trees.wood(p.aerial, along, [r * 0.2 for r in radii], seed + 70 + k, 6, 0.18, cap0="point", twist=0.6)
        for z, x, top in ((-2.0, 0.3, 5.6), (-6.0, 0.4, 5.0), (-10.0, -0.5, 4.0), (-11.9, -1.3, 2.4)):
            p.solid_box(x, z, 3.2, 3.6, -0.3, top, "bone", tint=0.3)
        # Not a wall of bark: roots cross its sides aslant with dark hollows between them, and moss hangs off its back.
        spine = [np.array(q, float) for q in fine]
        for k, (t, side) in enumerate(((0.3, 1.0), (0.42, -1.0), (0.55, 1.0), (0.68, -1.0), (0.78, 1.0), (0.9, -1.0))):
            i = min(int(t * (len(spine) - 1)), len(spine) - 2)
            part = t * (len(spine) - 1) - i
            q = spine[i] + (spine[i + 1] - spine[i]) * part
            r = radii[i] + (radii[i + 1] - radii[i]) * part
            along_ = spine[i + 1] - spine[i]
            along_[1] = 0.0
            along_ /= max(float(np.linalg.norm(along_)), 1e-6)
            across = np.array((-along_[2], 0.0, along_[0])) * side
            lean = along_ * dice.choice((-1.0, 1.0)) * dice.uniform(0.8, 1.6)
            trees.wood(p.aerial, [q + (0.0, r * 0.95, 0.0), q + across * r * 0.92 + (0.0, r * 0.35, 0.0) + lean * 0.5,
                                  np.array((q[0], q[1] * 0.35, q[2])) + across * (r * 0.92) + lean,
                                  np.array((q[0], -0.3, q[2])) + across * (r * 1.02) + lean * 1.4],
                       [r * 0.2, r * 0.24, r * 0.2, r * 0.1], seed + 120 + k, 6, 0.2, cap0="point", twist=0.8)
            # The hollow beside it: a dark mouth sunk in the side.
            mouth_at = q + across * (r * 0.89) - lean * 0.5 + (0.0, -r * 0.1, 0.0)
            ring_ = [p.aerial.vert(mouth_at + along_ * math.cos(a) * r * 0.3 + np.array((0.0, math.sin(a) * r * 0.42, 0.0))
                                   + across * 0.06, trees.HOLLOW) for a in np.linspace(0, 2 * math.pi, 8)[:-1]]
            middle = p.aerial.vert(mouth_at - across * r * 0.2, trees.HOLLOW)
            for n in range(len(ring_)):
                p.aerial.tri(ring_[n], ring_[(n + 1) % len(ring_)], middle, "bone", 1.0, mouth_at - across * r * 3.0)
        trees.drape(p.aerial, [(-2.6, 7.2, 3.2), (0.0, 6.9, 3.4), (2.8, 7.2, 3.1)], 3.0, seed + 97, 0.95, 2.0)
        trees.drape(p.aerial, [(-1.6, 5.4, -4.0), (-2.2, 4.4, -8.0), (-2.6, 3.2, -11.0)], 2.4, seed + 98, 0.9, 1.9)

        # Torn and hollow where it broke off.
        end, back = np.array(trunk_pts[3]), np.array(trunk_pts[2])
        d = (end - back) / np.linalg.norm(end - back)
        u = np.cross(d, (0.0, 1.0, 0.0))
        u /= np.linalg.norm(u)
        v = np.cross(d, u)
        ring = [end + (u * math.cos(q) + v * math.sin(q)) * 1.65 for q in np.linspace(0, 2 * math.pi, 13)[:-1]]
        trees.tk.splinters(p.aerial, ring, end, d, 1.65, seed + 4, trees.tk.DEAD, trees.dry_ground, reach=0.5, floor=False)
        mouth = [p.aerial.vert(end + (q - end) * 0.7 - d * 0.5, trees.HOLLOW) for q in ring]
        deep = p.aerial.vert(end - d * 1.0, trees.HOLLOW)
        for k in range(len(ring)):
            p.aerial.tri(mouth[k], mouth[(k + 1) % len(ring)], deep, "bone", 1.0, end - d * 5.0)
        for k, (start, ang) in enumerate((((0.6, 3.8, -6.0), 0.3), ((-0.5, 3.0, -10.0), 2.8))):
            reach = math.hypot(math.cos(ang) * 7.0, math.sin(ang) * 3.0)
            turn = math.atan2(math.sin(ang) * 3.0, math.cos(ang) * 7.0)
            trees.bough(p.aerial, p.aerial, start, turn, reach * 1.15, 0.95, seed + 80 + k, 0.7, 0.0, twigs=3, sides=7,
                        points=6)
        axis = lambda y: (0.5, -4.4)
        trees.fungi(p.aerial, axis, lambda y: 2.7, 0.15, 2.4, 1.1, 4, seed + 90)
        trees.fungi(p.aerial, axis, lambda y: 2.7, 3.0, 2.0, 0.9, 3, seed + 95)
        trees.drape(p.aerial, [(2.6, 5.0, -2.0), (2.5, 3.8, -6.0), (1.4, 3.0, -9.5)], 2.6, seed + 96, 0.9, 1.9)
        return -0.7 * np.exp(-(f.X ** 2 / 40.0 + (f.Z - 7.0) ** 2 / 14.0)) * f.window(2.0)

    return build


def great_skull(pale, seed):
    """The head of something that lay down in the bog, sunk to its eyes."""
    def build(f, p):
        rng = lb.look_rng(seed)
        p.structure_pad(0.0, 0.0, 8.0, 8.0)

        def lump(at, r, squash, tint=1.0):
            lb.icosphere(p.aerial, at, r, "bone", rng, squash, 0.07, lambda *_: tuple(c * tint for c in pale))

        lump((0.0, 3.4, -3.0), 7.4, 0.86)
        lump((0.0, 3.0, 2.6), 5.4, 0.8, 0.94)
        lump((0.0, 1.0, 7.6), 3.4, 0.7, 0.9)
        for side in (-1.0, 1.0):
            # The sockets: a dark hollow under a heavy brow.
            lb.icosphere(p.aerial, (side * 3.5, 4.6, 5.8), 2.0, "bone", rng, 0.82, 0.05, lambda *_: (0.04, 0.035, 0.028))
            lb.sweep(p.aerial, [(side * 1.0, 6.6, 7.0), (side * 3.6, 7.6, 6.6), (side * 6.0, 6.0, 5.0)], [1.0, 1.15, 0.7], 6,
                     "bone", col_fn=lambda q, t: pale, rng=rng)
            horn = [(side * 5.4, 6.6, -1.0), (side * 10.0, 9.8, 0.6), (side * 12.4, 13.8, 4.2), (side * 11.0, 16.6, 8.6)]
            lb.sweep(p.aerial, horn, [2.1, 1.5, 0.9, 0.15], 8, "bone", col_fn=lambda q, t: pale, rng=rng)
            for n in range(4):
                z = 5.0 + 1.5 * n
                lb.sweep(p.aerial, [(side * (3.2 - 0.3 * n), 1.0, z), (side * (3.5 - 0.3 * n), -0.9, z + 0.3)], [0.45, 0.05], 5,
                         "bone", col_fn=lambda q, t: pale, rng=rng)
        for cx, cz, sx, sz, top in ((0.0, -3.0, 9.0, 9.0, 7.6), (0.0, 3.4, 8.0, 5.0, 5.4), (0.0, 7.8, 4.4, 3.4, 2.4)):
            p.solid_box(cx, cz, sx, sz, -0.8, top, "bone", tint=0.4)
        return 0.05 * f.noise(seed, 6.0, 2) * f.window(2.0)

    return build


def giant_catalogue(add, wood, pale):
    def piece(pid, size, weight, build):
        add("wm_giant_" + pid, size, weight, ["terrain", "rocks"], build)

    piece("stilts_3x3_a", (3, 3), 0.3, stilts(wood, 7201))
    piece("tower_3x3_a", (3, 3), 0.3, leaning_tower(7211))
    piece("roots_3x3_a", (3, 3), 0.3, root_plate(7221))
    piece("skull_3x3_a", (3, 3), 0.3, great_skull(pale, 7231))


# ---------------------------------------------------------------------------------------------------------
# Scenes of a place that sinks
# ---------------------------------------------------------------------------------------------------------

def jetty(wood, seed):
    """The posts of a lost jetty, some with the boards still on, and what is left of a boat tied to it."""
    def build(f, p):
        rng = lb.look_rng(seed)
        for n in range(5):
            x = -3.6 + 1.8 * n
            for z in (-1.1, 1.1):
                if rng.uniform() < 0.15:
                    continue
                top = rng.uniform(0.6, 1.7) if n < 4 else rng.uniform(2.6, 3.4)
                lean = (rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15))
                lb.sweep(p.aerial, [(x, FOOT, z), (x + lean[0], top, z + lean[1])], [0.26, 0.2], 6, "bone",
                         col_fn=lambda q, t: wood, rng=rng)
                p.solid_box(x, z, 0.45, 0.45, FOOT, min(top, 1.2), "bone", tint=0.3)
        for n in range(8):
            x = -3.9 + 0.62 * n
            lb.sweep(p.aerial, [(x, 0.62 - 0.02 * n, -1.35), (x + rng.uniform(-0.1, 0.1), 0.6 - 0.05 * n, 1.35)], [0.16, 0.16], 4,
                     "bone", col_fn=lambda q, t: tuple(c * 1.2 for c in wood), rng=rng, rot=math.pi / 4)
        for n in range(5):
            z = 2.6 + 0.0 * n
            x = -0.6 + 0.8 * n
            for side in (-1.0, 1.0):
                lb.sweep(p.aerial, [(x, -0.55, z + 0.9), (x, 0.1, z + 0.9 + side * 0.9), (x, 0.75 - 0.1 * n, z + 0.9 + side * 1.15)],
                         [0.13, 0.11, 0.05], 4, "bone", col_fn=lambda q, t: wood, rng=rng)
        lb.sweep(p.aerial, [(-1.2, -0.5, 3.5), (3.4, -0.4, 3.5)], [0.2, 0.16], 5, "bone", col_fn=lambda q, t: wood, rng=rng)
        return 0.0 * f.X

    return build


def drowned_court(seed):
    """A square of paving the bog has taken: columns round it, a bowl of stone in the middle."""
    def build(f, p):
        rng = lb.look_rng(seed)
        for x in (-2.3, 0.0, 2.3):
            for z in (-2.3, 0.0, 2.3):
                if (x, z) != (0.0, 0.0) and rng.uniform() < 0.8:
                    p.solid_box(x + rng.uniform(-0.1, 0.1), z, 2.4, 2.4, -0.55, rng.uniform(-0.02, 0.12), "native_stone",
                                bevel=0.08, tint=rng.uniform(0.85, 1.1), worn=True)
        for x, z, tall in ((-3.0, -3.0, 4.6), (3.0, -3.0, 1.6), (3.0, 3.0, 3.0), (-3.0, 3.0, 0.9), (0.0, -3.2, 2.2)):
            p.solid_box(x, z, 1.2, 1.2, -0.3, 0.45, "native_stone", bevel=0.14, tint=1.0, worn=True)
            lb.column(p, x, z, 0.8, 0.45, max(tall, 0.8), glow=False)
        p.solid_box(0.0, 0.0, 2.4, 2.4, -0.3, 0.55, "native_stone", bevel=0.4, tint=1.2)
        p.solid_box(0.0, 0.0, 1.6, 1.6, 0.55, 0.62, "native_stone", tint=0.3)
        scene.fallen(p, 0.6, 2.4, 0.4, (2.2, 1.6), 0.8, seed, 0.4)
        return 0.03 * f.noise(seed, 4.0, 2) * f.window(1.5)

    return build


def stone_hand(seed):
    """A hand of stone as big as a house's wall comes up out of the water, open."""
    def build(f, p):
        rng = lb.look_rng(seed)

        def limb(pts, radii):
            lb.sweep(p.aerial, pts, radii, 6, "native_stone", rng=rng)

        limb([(0.6, FOOT, 0.4), (0.2, 0.8, 0.2), (-0.2, 2.2, 0.0)], [1.25, 1.05, 0.95])
        palm = [lb.cut_rect(-1.6 - 0.2, 1.4 - 0.2, -0.55, 0.55, 0.3, y) for y in (2.0, 3.6)]
        lb.add_solid(p.aerial, lb.prism(palm, 1.1), "native_stone", rng, 1.2)
        for n, (x, bend, reach) in enumerate(((-1.5, 0.9, 2.0), (-0.65, 0.35, 2.7), (0.2, 0.2, 2.9), (0.95, 0.5, 2.3))):
            limb([(x, 3.4, 0.0), (x - 0.1, 3.4 + reach * 0.6, -0.15), (x - 0.25, 3.4 + reach * 0.85, bend)], [0.4, 0.33, 0.14])
        limb([(1.2, 2.3, 0.1), (2.3, 3.4, 0.5), (2.5, 4.4, 1.1)], [0.5, 0.36, 0.15])
        p.solid_box(0.2, 0.2, 2.2, 1.8, FOOT, 3.0, "native_stone", tint=0.3, collide=True)
        return 0.0 * f.X

    return build


def cairn(seed):
    """Stones laid one on another by someone who wanted the place found again."""
    def build(f, p):
        rng = lb.look_rng(seed)
        y = -0.15
        for n, width in enumerate((3.0, 2.5, 2.1, 1.6, 1.25, 0.85)):
            tall = width * 0.34 + 0.12
            x, z = rng.uniform(-0.18, 0.18), rng.uniform(-0.18, 0.18)
            p.solid_box(x, z, width, width * rng.uniform(0.75, 1.0), y, y + tall, "rock", bevel=0.3, tint=rng.uniform(1.0, 1.35),
                        worn=True)
            y += tall * 0.93
        for x, z, s in ((2.6, 1.4, 1.1), (-2.4, 2.0, 0.8), (-2.8, -1.8, 1.3), (1.8, -2.6, 0.6)):
            p.solid_box(x, z, s, s * 1.2, -0.2, s * 0.55, "rock", bevel=0.25, tint=rng.uniform(0.85, 1.2), worn=True)
        return 0.05 * f.noise(seed, 4.0, 2) * f.window(1.5)

    return build


def shrine(seed):
    """Three steps and three stones that look at one another."""
    def build(f, p):
        rng = lb.look_rng(seed)
        for width, y0, y1 in ((7.4, -0.4, 0.3), (5.4, 0.3, 0.65), (3.4, 0.65, 1.0)):
            p.solid_box(0.0, 0.0, width, width, y0, y1, "native_stone", bevel=0.1, tint=rng.uniform(0.9, 1.1), worn=True)
        for n, (x, z, tall) in enumerate(((0.0, -1.2, 3.4), (-1.15, 0.8, 2.4), (1.15, 0.8, 1.7))):
            p.solid_box(x, z, 0.8, 0.6, 0.9, 1.0 + tall, "native_stone", bevel=0.12, tint=1.2)
            p.solid_box(x, z, 1.05, 0.85, 1.0 + tall, 1.35 + tall, "native_stone", bevel=0.1, tint=1.4, worn=True)
        return 0.0 * f.X

    return build


def upturned_boat(wood, seed):
    """A boat somebody hauled up and never turned back."""
    def build(f, p):
        rng = lb.look_rng(seed)
        for n in range(9):
            x = -3.6 + 0.9 * n
            span = 1.75 * math.sin(math.pi * (n + 0.7) / 9.4) ** 0.6
            pts = [(x, -0.2, -span), (x, 0.9, -span * 0.82), (x, 1.45, 0.0), (x, 0.9, span * 0.82), (x, -0.2, span)]
            if n not in (2, 6):
                lb.sweep(p.aerial, pts, [0.1, 0.11, 0.12, 0.11, 0.1], 4, "bone", col_fn=lambda q, t: wood, rng=rng)
        lb.sweep(p.aerial, [(-4.1, 0.2, 0.0), (-3.0, 1.35, 0.0), (0.0, 1.62, 0.0), (3.0, 1.4, 0.0), (4.3, 0.1, 0.0)],
                 [0.2, 0.22, 0.24, 0.22, 0.14], 6, "bone", col_fn=lambda q, t: wood, rng=rng)
        for side in (-1.0, 1.0):
            for y, k in ((0.45, 0.96), (0.95, 0.78)):
                lb.sweep(p.aerial, [(-3.0, y, side * 1.35 * k), (0.0, y + 0.1, side * 1.75 * k), (2.2, y, side * 1.5 * k)],
                         [0.13, 0.15, 0.12], 4, "bone", col_fn=lambda q, t: tuple(c * 0.8 for c in wood), rng=rng)
        # The planking under the ribs: the hull is closed, nothing gets under it. It has no box of its own: the boxes
        # laid under the whole model (mire_blocks.covers) are all too narrow to count as a high place for a chest.
        rings = [[(x, -0.2, -half), (x, top * 0.64, -half * 0.8), (x, top, 0.0), (x, top * 0.64, half * 0.8), (x, -0.2, half)]
                 for x, half, top in ((-3.9, 0.45, 0.35), (-3.0, 0.98, 1.15), (-1.5, 1.45, 1.3), (0.0, 1.6, 1.38),
                                      (1.5, 1.45, 1.32), (3.0, 0.98, 1.18), (4.0, 0.38, 0.35))]
        for low, high in zip(rings[:-1], rings[1:]):
            lb.add_solid(p.aerial, lb.prism([low, high], 1.0), "bone", rng, 1.0, tuple(c * 0.55 for c in wood))
        return 0.0 * f.X

    return build


def hut_stilts(wood, seed):
    """Four stilts with nothing on them."""
    def build(f, p):
        rng = lb.look_rng(seed)
        tops = []
        for x, z, tall in ((-2.4, -2.0, 6.4), (2.2, -2.3, 5.4), (2.5, 2.1, 6.8), (-2.0, 2.4, 3.4)):
            tip = (x * 0.82, tall, z * 0.82)
            lb.sweep(p.aerial, [(x, FOOT, z), tip], [0.36, 0.24], 6, "bone", col_fn=lambda q, t: wood, rng=rng)
            p.solid_box(x * 0.97, z * 0.97, 0.55, 0.55, FOOT, 2.2, "bone", tint=0.3)
            tops.append((tip[0], tall - 0.8, tip[2]))
        for a, b in ((0, 1), (1, 2), (0, 3)):
            beam(p, tops[a], (tops[b][0], min(tops[a][1], tops[b][1]), tops[b][2]), 0.17, col=wood, rng=rng)
        for x in (-1.4, -0.4, 0.7):
            beam(p, (x, tops[1][1] + 0.1, -1.9), (x + 0.3, tops[1][1] - 0.6, 1.9), 0.13, col=wood, rng=rng)
        return 0.0 * f.X

    return build


def scene_catalogue(add, wood):
    def piece(pid, build, tags=("wm_wet",)):
        add("wm_scene_" + pid, (1, 1), 1.0, ["terrain", "scene"] + list(tags), build)

    piece("jetty", jetty(wood, 7301))
    piece("court", drowned_court(7311), ())
    piece("hand", stone_hand(7321))
    piece("cairn", cairn(7331), ())
    piece("shrine", shrine(7341), ())
    piece("boat", upturned_boat(wood, 7351), ())
    piece("stilts", hut_stilts(wood, 7361))
    piece("column", flat_column(7371), ())


def flat_column(seed):
    def build(f, p):
        scene.fallen(p, 0.4, 0.8, 0.7, (2.2, 1.7, 1.2), 1.2, seed, 0.4)
        for x, z, tall in ((-2.6, -1.6, 4.0), (-0.6, -2.6, 1.4)):
            p.solid_box(x, z, 1.6, 1.6, -0.3, 0.4, "native_stone", bevel=0.12, worn=True)
            lb.column(p, x, z, 1.25, 0.4, tall, glow=False)
        return 0.04 * f.noise(seed, 4.0, 2) * f.window(1.5)

    return build


# ---------------------------------------------------------------------------------------------------------
# Pieces seen from far off (tag "vista"): round the landing each way has its own
# ---------------------------------------------------------------------------------------------------------

def vista_catalogue(add, wood, pale, trunk):
    def piece(pid, build):
        add("wm_vista_" + pid, (2, 2), 1.0, ["terrain", "vista", "wm_wet"], build)

    def ribs(f, p):
        rng = lb.look_rng(7401)
        for n in range(6):
            x = -8.0 + 3.2 * n
            high = 12.0 * math.sin(math.pi * (n + 1) / 7.5) ** 0.7
            for side in (-1.0, 1.0):
                if (n, side) in ((1, 1.0), (4, -1.0)):
                    high *= 0.45
                pts = [(x, -0.8, side * 5.6), (x - 0.3, high * 0.55, side * 6.2), (x - 0.8, high, side * 3.0),
                       (x - 1.0, high * 1.08, side * 0.4)]
                lb.sweep(p.aerial, pts, [0.62, 0.5, 0.36, 0.08], 6, "bone", col_fn=lambda q, t: pale, rng=rng)
        lb.sweep(p.aerial, [(-9.6, -0.6, 0.0), (-2.0, 1.4, 0.0), (6.0, 0.6, 0.0), (9.6, -0.8, 0.0)], [0.9, 1.1, 0.8, 0.4], 7,
                 "bone", col_fn=lambda q, t: pale, rng=rng)
        for n in range(6):
            x = -8.0 + 3.2 * n
            for z in (-5.7, 5.7):
                p.solid_box(x, z, 1.0, 1.0, FOOT, 3.0, "bone", tint=0.3)
        return 0.0 * f.X

    def grove(f, p):
        for n, (x, z, r, h) in enumerate(((-6.0, -2.0, 0.7, 17.0), (-2.4, 4.6, 0.5, 12.0), (0.4, -4.0, 0.95, 23.0),
                                          (3.6, 1.0, 0.45, 10.0), (6.4, -5.6, 0.6, 15.0), (7.0, 5.4, 0.35, 8.0))):
            trunk(p, x, z, r, h, 7411 + n, branches=5, wet=True, tight=True)
        return 0.0 * f.X

    def gate(f, p):
        rng = lb.look_rng(7421)
        for x, high in ((-7.2, 11.0), (-1.4, 11.0), (3.6, 7.0), (7.4, 3.0)):
            p.solid_box(x, 0.0, 2.2, 2.6, FOOT, 2.0, "native_stone", bevel=0.2, tint=0.9)
            p.solid_box(x, 0.0, 1.7, 2.0, 2.0, high, "native_stone", bevel=0.16, tint=1.05, worn=True)
        for x0, x1, top in ((-7.2, -1.4, 11.0), (-1.4, 2.0, 11.0)):
            pts = [(x0 + 6.0 * t, top + 3.4 * math.sin(math.pi * t) ** 0.8, 0.0) for t in np.linspace(0, (x1 - x0) / 6.0, 9)]
            lb.sweep(p.aerial, pts, [0.85] * len(pts), 4, "native_stone", rot=math.pi / 4, rng=rng)
        p.solid_box(3.4, 4.6, 5.6, 1.6, -0.6, 0.9, "native_stone", bevel=0.35, tint=0.85)
        return 0.0 * f.X

    def tower(f, p):
        rng = lb.look_rng(7431)
        x, y, width = -2.0, FOOT, 5.0
        for n in range(8):
            tall = 3.2
            x1 = x + 0.55 + 0.05 * n
            rings = [lb.cut_rect(cx - width / 2, cx + width / 2, -width / 2, width / 2, width * 0.2, cy)
                     for cx, cy in ((x, y), (x1, y + tall))]
            lb.add_solid(p.aerial, lb.chip(lb.prism(rings, 1.08), rng, 0.8, 1 if n > 4 else 0), "native_stone", rng, 1.0)
            if n % 2:
                lb.add_solid(p.aerial, lb.prism([lb.cut_rect(x1 - width * 0.66, x1 + width * 0.66, -width * 0.66, width * 0.66,
                                                             width * 0.2, yy) for yy in (y + tall - 0.3, y + tall + 0.2)], 1.2),
                             "native_stone", rng, 1.25)
            x, y, width = x1, y + tall, width * 0.93
        p.solid_box(-1.0, 0.0, 5.4, 5.4, FOOT, 4.0, "native_stone", tint=0.3)
        p.solid_box(-7.0, 4.0, 3.0, 2.4, -0.8, 1.6, "native_stone", bevel=0.4, tint=0.85, worn=True)
        return 0.0 * f.X

    def pier(f, p):
        rng = lb.look_rng(7441)
        for n in range(8):
            x = -8.4 + 2.4 * n
            for z in (-1.6, 1.6):
                top = 3.0 + 2.2 * (n % 3 == 0) + rng.uniform(-0.8, 0.8)
                lb.sweep(p.aerial, [(x, FOOT, z), (x + rng.uniform(-0.3, 0.3), top, z)], [0.42, 0.3], 6, "bone",
                         col_fn=lambda q, t: wood, rng=rng)
                p.solid_box(x, z, 0.6, 0.6, FOOT, 2.0, "bone", tint=0.3)
        for a, b, y in ((-8.4, -1.2, 2.6), (1.2, 8.4, 2.3)):
            for z in (-1.6, 1.6):
                beam(p, (a, y, z), (b, y - 0.4, z), 0.22, col=wood, rng=rng)
            for x in np.arange(a, b, 0.8):
                if rng.uniform() > 0.2:
                    beam(p, (x, y + 0.2, -2.0), (x + 0.2, y + 0.1 - 0.4 * (x - a) / (b - a), 2.0), 0.16, col=wood, rng=rng)
        return 0.0 * f.X

    def house(f, p):
        rng = lb.look_rng(7451)
        tops = []
        for x, z in ((-5.0, -4.0), (5.0, -4.4), (4.6, 4.2), (-5.4, 4.6)):
            lb.sweep(p.aerial, [(x, FOOT, z), (x * 0.8, 9.0, z * 0.8)], [0.6, 0.4], 6, "bone", col_fn=lambda q, t: wood, rng=rng)
            p.solid_box(x * 0.96, z * 0.96, 0.8, 0.8, FOOT, 3.0, "bone", tint=0.3)
            tops.append((x * 0.8, 8.6, z * 0.8))
        for a, b in ((0, 1), (1, 2), (2, 3), (3, 0)):
            beam(p, tops[a], tops[b], 0.34, col=wood, rng=rng)
        for x in np.arange(-3.6, 3.8, 0.9):
            beam(p, (x, 8.9, -3.4), (x + 0.2, 8.9, 3.4), 0.2, col=wood, rng=rng)
        # The frame of a roof that lost its thatch.
        for z in (-3.2, 0.0, 3.2):
            for side in (-1.0, 1.0):
                beam(p, (side * 4.4, 9.0, z), (0.0, 13.6 - 0.6 * (z == 3.2), z), 0.22, col=wood, rng=rng)
        beam(p, (0.0, 13.6, -3.4), (0.0, 13.0, 3.6), 0.24, col=wood, rng=rng)
        return 0.0 * f.X

    piece("ribs", ribs)
    piece("grove", grove)
    piece("gate", gate)
    piece("tower", tower)
    piece("pier", pier)
    piece("house", house)


# ---------------------------------------------------------------------------------------------------------
# Silhouettes beyond the edge of the world
# ---------------------------------------------------------------------------------------------------------

def far_ribs():
    m = lb.Mesh()
    rng = np.random.RandomState(52)
    for n in range(7):
        x = -270.0 + 90.0 * n
        high = 300.0 * math.sin(math.pi * (n + 0.9) / 7.8) ** 0.8
        for side in (-1.0, 1.0):
            h = high * (0.4 if (n, side) in ((2, 1.0), (5, -1.0)) else 1.0)
            lb.sweep(m, [(x, -8, side * 90), (x - 16, h * 0.6, side * 105), (x - 36, h, side * 40), (x - 40, h * 1.06, 0)],
                     [16.0, 12.0, 8.0, 2.0], 5, "bone", col_fn=lambda q, t: (0.5, 0.48, 0.4), rng=rng)
    return m


def far_arches():
    """An aqueduct of the ancients walking away into the steam, piece by piece missing."""
    m = lb.Mesh()
    rng = np.random.RandomState(53)
    heights = (240, 240, 240, 150, 240, 240, 80, 240)
    for n, high in enumerate(heights):
        x = -560.0 + 160.0 * n
        lb.frustum(m, x, 0, -20, high, 30, 20, 4, "native_stone", rot=math.pi / 4, rng=rng)
        if n < len(heights) - 1 and high == 240 and heights[n + 1] == 240:
            pts = [(x + 160.0 * t, high - 10 + 70.0 * math.sin(math.pi * t) ** 0.7, 0.0) for t in np.linspace(0, 1, 9)]
            lb.sweep(m, pts, [15.0] * len(pts), 4, "native_stone", rot=math.pi / 4, rng=rng)
            lb.sweep(m, [(x, high + 66, 0), (x + 160, high + 66, 0)], [9.0, 9.0], 4, "native_stone", rot=math.pi / 4, rng=rng)
    return m


def far_stilts():
    """Something vast was built on legs out there, and only the legs are left."""
    m = lb.Mesh()
    rng = np.random.RandomState(54)
    tops = []
    for x, z, high in ((-130, -60, 420), (10, -90, 350), (140, -40, 460), (-150, 80, 300), (0, 70, 440), (150, 90, 260)):
        lb.sweep(m, [(x, -6, z), (x * 0.82, high, z * 0.82)], [20.0, 9.0], 5, "bone", col_fn=lambda q, t: (0.3, 0.25, 0.18),
                 rng=rng)
        tops.append((x * 0.82, high * 0.8, z * 0.82))
    for a, b in ((0, 1), (1, 2), (3, 4), (0, 3), (2, 5), (1, 4)):
        y = min(tops[a][1], tops[b][1])
        lb.sweep(m, [(tops[a][0], y, tops[a][2]), (tops[b][0], y - 12, tops[b][2])], [8.0, 7.0], 4, "bone",
                 col_fn=lambda q, t: (0.3, 0.25, 0.18), rng=rng)
    return m


def far_head():
    """A head of stone as big as a hill, turned a little away."""
    m = lb.Mesh()
    rng = np.random.RandomState(55)
    for y0, y1, r0, r1, dz in ((-20, 60, 120, 150, 0), (60, 190, 150, 165, 0), (190, 250, 180, 170, 18), (250, 340, 165, 110, 6),
                               (340, 380, 110, 60, 0)):
        lb.frustum(m, 0, dz, y0, y1, r0, r1, 9, "native_stone", rot=math.pi / 9, rng=rng)
    lb.frustum(m, 0, 165, 90, 200, 36, 18, 4, "native_stone", rot=math.pi / 4, rng=rng)
    for x in (-70.0, 70.0):
        lb.sweep(m, [(x - 42, 196, 158), (x, 210, 176), (x + 42, 196, 158)], [13.0, 17.0, 13.0], 5, "native_stone", rng=rng)
    return m


FAR = [
    ("ribs_far", far_ribs, {"min_distance": 700, "max_distance": 1500, "count": [1, 2]}),
    ("arches_far", far_arches, {"min_distance": 1000, "max_distance": 2200, "count": [1, 1]}),
    ("stilts_far", far_stilts, {"min_distance": 800, "max_distance": 1800, "count": [1, 2]}),
    ("head_far", far_head, {"min_distance": 1400, "max_distance": 2600, "count": [1, 1]}),
]
