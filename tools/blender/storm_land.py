"""The shapes of the land, the composed scenes and the giants of the Storm Roost, for storm_blocks.py, which brings the
parts (nests, eggs, feathers) and the export.

- storm_land: rises, ridges, bowls and dips with their rocks; the planet's generator lays their heights over its
  shelves (mods/core/storm_roost_plan.gd);
- storm_scene: things set together by hand, what has been carried up into nests among them;
- storm_giant: what stands once in a world.

Rock is built in beds, one laid on another and none the same, so that it reads like the faces of the cliffs
(mods/core/storm_roost_cliffs.gd).
"""

import math

import numpy as np

import level_blocks as lb
import tree_kit as tk


# ---------------------------------------------------------------------------------------------------------
# Rock in beds
# ---------------------------------------------------------------------------------------------------------

def _turn(point, yaw, pitch, roll):
    x, y, z = point
    c, s = math.cos(roll), math.sin(roll)
    x, y = c * x - s * y, s * x + c * y
    c, s = math.cos(pitch), math.sin(pitch)
    y, z = c * y - s * z, s * y + c * z
    c, s = math.cos(yaw), math.sin(yaw)
    x, z = c * x - s * z, s * x + c * z
    return (x, y, z)


def chunk(m, centre, half, rng, mat="rock", yaw=0.0, pitch=0.0, roll=0.0, tint=1.0, chips=4):
    """One angular block of rock: a box of eight uneven corners with some of them knocked off."""
    cx, cy, cz = centre
    hx, hy, hz = half
    rings = []
    for sy in (-1.0, 1.0):
        ring = []
        for sx, sz in ((-1.0, -1.0), (1.0, -1.0), (1.0, 1.0), (-1.0, 1.0)):
            at = (sx * hx * rng.uniform(0.72, 1.08), sy * hy * rng.uniform(0.85, 1.05), sz * hz * rng.uniform(0.72, 1.08))
            t = _turn(at, yaw, pitch, roll)
            ring.append((cx + t[0], cy + t[1], cz + t[2]))
        rings.append(ring)
    faces = lb.prism(rings, 1.18)
    if chips:
        faces = lb.chip(faces, rng, 0.35 * min(hx, hy, hz), chips)
    lb.add_solid(m, faces, mat, rng, tint)


def box_of(part):
    """The box that holds a mesh: what is solid is exactly as large as what is seen."""
    pts = np.array(part.v)
    low, high = pts.min(axis=0), pts.max(axis=0)
    return [round(float(v), 3) for v in (*((low + high) / 2), *(high - low))]


def hard(p, *parts):
    """Makes the meshes solid: they join the piece's solid mesh and one box holds them."""
    whole = lb.merged(*parts)
    p.boxes.append(box_of(whole))
    move(p.solid, whole, (0.0, 0.0, 0.0))


def solid_chunk(p, centre, half, rng, mat="rock", yaw=0.0, pitch=0.0, roll=0.0, tint=1.0, chips=4):
    part = lb.Mesh()
    chunk(part, centre, half, rng, mat, yaw, pitch, roll, tint, chips)
    hard(p, part)


def bedded(m, cx, cz, y0, y1, a0, b0, a1, b1, seed, bed=2.4, lean=(0.0, 0.0), mat="rock", yaw=0.0, solid=None):
    """A mass of rock from y0 to y1 whose half sizes go from a0 x b0 to a1 x b1, in one outline and many beds: hard
    ones that stand out and thin soft ones worn back between them. With `solid` (the piece) it is solid, two beds to a
    box."""
    rng = np.random.RandomState(seed)
    corners = 10
    angles = [(k + rng.uniform(-0.3, 0.3)) * 2 * math.pi / corners for k in range(corners)]
    flute = [rng.uniform(0.78, 1.16) for _ in range(corners)]
    rings, tones = [], []
    y, index, run = y0, 0, 0
    while y < y1 - 0.05:
        # One or two hard beds, then a soft one.
        strong = index == 0 or (run < 2 and (run == 0 or rng.uniform() < 0.55))
        run = run + 1 if strong else 0
        h = bed * (rng.uniform(0.6, 1.7) if strong else rng.uniform(0.18, 0.36))
        if y1 - (y + h) < bed * 0.45:
            h = y1 - y
        out = rng.uniform(0.94, 1.16) if strong else rng.uniform(0.78, 0.9)
        worn = [rng.uniform(0.91, 1.08) for _ in range(corners)]
        for end, level in enumerate((y, y + h)):
            t = (level - y0) / max(y1 - y0, 0.01)
            a = (a0 + (a1 - a0) * t) * out * (1.0 - 0.07 * end * strong)
            b = (b0 + (b1 - b0) * t) * out * (1.0 - 0.07 * end * strong)
            ring = []
            for k, angle in enumerate(angles):
                u, v = a * flute[k] * worn[k] * math.cos(angle), b * flute[k] * worn[k] * math.sin(angle)
                c, sn = math.cos(yaw), math.sin(yaw)
                ring.append((cx + lean[0] * t + c * u - sn * v, level + (rng.uniform(-0.12, 0.12) if level > y0 else 0.0),
                             cz + lean[1] * t + sn * u + c * v))
            rings.append(ring)
        if index:
            tones.append(1.14)  # the shelf where one bed gives way to the next
        tones.append(rng.uniform(0.86, 1.18) if strong else 0.68)
        y += h
        index += 1
    lb.loft(m if solid is None else solid.solid, rings, mat, rng, 1.0, tones=tones, top=1.16)
    if solid is not None:
        for i in range(0, len(rings) - 1, 4):
            pts = lb.Mesh()
            pts.v = [p for ring in rings[i:i + 5] for p in ring]
            solid.boxes.append(box_of(pts))


def stone_rib(m, pts, widths, thicks, rng, mat="rock", tint=1.0):
    """Rock left along a line through the air: one rough skin of eight faces round the path."""
    corners = 8
    flute = [rng.uniform(0.8, 1.2) for _ in range(corners)]
    pts = [np.array(q, float) for q in pts]
    rings = []
    for i, at in enumerate(pts):
        way = pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]
        way = way / np.linalg.norm(way)
        side = np.cross(way, (0.0, 0.0, 1.0))
        side = side / max(np.linalg.norm(side), 1e-6)
        over = np.cross(side, way)
        ring = []
        for k in range(corners):
            a = 2 * math.pi * (k + 0.5) / corners
            r = flute[k] * rng.uniform(0.82, 1.14)
            ring.append(at + side * math.cos(a) * thicks[i] * r + over * math.sin(a) * widths[i] * r)
        rings.append(ring)
    ids = [[m.vert(q) for q in ring] for ring in rings]

    def face(ia, ib, ic, inside, shade):
        a, b, c = (np.array(m.v[i]) for i in (ia, ib, ic))
        if np.dot(np.cross(b - a, c - a), (a + b + c) / 3 - inside) < 0:
            ib, ic = ic, ib
        m.tri(ia, ib, ic, mat, tint * shade * (1.0 + 0.05 * rng.uniform(-1, 1)))

    for i in range(len(rings) - 1):
        inside = (pts[i] + pts[i + 1]) / 2
        shade = 1.06 if i % 3 else 0.82
        for k in range(corners):
            k2 = (k + 1) % corners
            face(ids[i][k], ids[i][k2], ids[i + 1][k2], inside, shade)
            face(ids[i][k], ids[i + 1][k2], ids[i + 1][k], inside, shade)
    for end, inner in ((0, pts[1]), (len(rings) - 1, pts[-2])):
        mid = m.vert(sum(rings[end]) / corners)
        for k in range(corners):
            face(ids[end][k], ids[end][(k + 1) % corners], mid, inner, 0.9)


def pillar(p, cx, cz, a, b, height, seed, solid_h=6.0, taper=0.6, lean=(0.0, 0.0), mat="rock", bed=2.4):
    """A stack of bedded rock: solid to `solid_h`, above that out of anybody's reach."""
    p.pad(cx, cz, a + 0.3, b + 0.3, 0.0)
    t = min(solid_h / height, 1.0)
    k = 1.0 + (taper - 1.0) * t
    bedded(p.solid, cx, cz, -0.3, solid_h, a * 0.86, b * 0.86, a * k * 0.86, b * k * 0.86, seed, bed,
           (lean[0] * t, lean[1] * t), mat, solid=p)
    if height > solid_h:
        bedded(p.aerial, cx + lean[0] * t, cz + lean[1] * t, solid_h - 0.2, height, a * k, b * k, a * taper, b * taper,
               seed + 1, bed, (lean[0] * (1.0 - t), lean[1] * (1.0 - t)), mat)


def slab(p, cx, cz, sx, sz, top, seed, mat="rock"):
    """A flat stone one stands on: its box and an angular block inside it."""
    rng = np.random.RandomState(seed)
    p.boxes.append([round(v, 3) for v in (cx, top / 2 - 0.05, cz, sx, top + 0.1, sz)])
    lb.box_part(p.solid, [cx, top / 2 - 0.05, cz, sx, top + 0.1, sz], mat, 0.12, rng)


def move(into, part, at, yaw=0.0):
    """Puts a mesh built at the origin at `at`, turned by `yaw`."""
    c, s = math.cos(yaw), math.sin(yaw)
    off = len(into.v)
    into.v += [(at[0] + c * x - s * z, at[1] + y, at[2] + s * x + c * z) for x, y, z in part.v]
    into.col += part.col
    into.f += [(a + off, b + off, d + off) for a, b, d in part.f]
    into.mat += part.mat
    into.tint += part.tint


# ---------------------------------------------------------------------------------------------------------
# Shapes of the land: the heights of a piece, with what breaks through them
# ---------------------------------------------------------------------------------------------------------

def land(seed, blobs, rocks=(), noise=0.12, fade=2.5, extra=None):
    """Blobs (cx, cz, rx, rz, angle, height, flat) added up, and rocks standing where the ground will be."""
    def build(f, p):
        h = np.zeros_like(f.X)
        for n, (cx, cz, rx, rz, ang, height, flat) in enumerate(blobs):
            h = h + f.blob(cx, cz, rx, rz, ang, height, flat=flat, warp=0.1, seed=seed + n)
        h = h + noise * f.noise(seed + 40, 5.0, 2)
        for r in rocks:
            p.rock(*r, free=True)
        if extra is not None:
            extra(f, p)
        h = h * f.window(fade)
        g1, g2 = lb.face_gradients(h)
        steepest = max(float(g1.max()), float(g2.max()))
        return h * min(1.0, 0.68 / max(steepest, 1e-6))
    return build


def grounded(build):
    """Runs `build(f, p, h)` once the ground is final, to stand things on a slope."""
    def late(p):
        def at(f, h):
            build(f, p, h)
        p.late.append(at)
    return lambda f, p: late(p)


def _ground(f, h, x, z):
    return lb.tri_height(h, f.w, f.d, x, z)


def outcrop_at(x, z, count, size, tall, seed):
    """Broad heads of bedded rock breaking out of a slope, all heeled the same way."""
    def build(f, p, h):
        rng = np.random.RandomState(seed)
        for i in range(max(count // 2, 1) + 1):
            px = x + rng.uniform(-size, size) * 1.1
            pz = z + rng.uniform(-size, size) * 1.1
            base = _ground(f, h, px, pz)
            a, b = rng.uniform(0.75, 1.25) * size * 0.62, rng.uniform(0.6, 1.0) * size * 0.42
            height = tall * rng.uniform(0.4, 0.85) * (1.0 if i else 1.2)
            bedded(None, px, pz, base - 0.9, base + height, a, b, a * 0.55, b * 0.55, seed + 7 * i, max(height * 0.34, 0.5),
                   (height * 0.45, height * 0.1), "rock", 0.5 + rng.uniform(-0.2, 0.2), solid=p)
    return build


def beds_at(x, z, yaw, length, width, count, seed):
    """Ledges of flat rock stepping out of a flank."""
    def build(f, p, h):
        rng = np.random.RandomState(seed)
        c, s = math.cos(yaw), math.sin(yaw)
        for i in range(max(count - 1, 2)):
            u = (i - (count - 2) / 2) * length / count * 1.25 + rng.uniform(-0.6, 0.6)
            px, pz = x + c * u, z + s * u
            base = _ground(f, h, px, pz)
            a, b = length / count * rng.uniform(0.75, 1.1), width * rng.uniform(0.45, 0.7)
            bedded(None, px, pz, base - 0.8, base + rng.uniform(0.3, 0.7), a, b, a * 0.85, b * 0.75, seed + 5 * i, 0.55,
                   (0.0, 0.0), "rock", yaw + rng.uniform(-0.25, 0.25), solid=p)
    return build


def litter(sb, m, cx, cz, radius, count, seed, heights=None):
    """What lies under a roost: twigs, shell and small feathers, pressed flat."""
    rng = np.random.RandomState(seed)
    ground = heights if heights is not None else (lambda x, z: 0.0)
    for i in range(count):
        a, r = rng.uniform(0, 2 * math.pi), radius * math.sqrt(rng.uniform())
        x, z = cx + r * math.cos(a), cz + r * math.sin(a)
        y = ground(x, z)
        kind = rng.randint(10)
        b = rng.uniform(0, 2 * math.pi)
        if kind < 6:
            length = rng.uniform(0.5, 1.6)
            x2, z2 = x + math.cos(b) * length, z + math.sin(b) * length
            sb.twig(m, (x, y + 0.02, z), (x2, ground(x2, z2) + rng.uniform(0.02, 0.1), z2), rng.uniform(0.015, 0.04), rng)
        elif kind < 8:
            sb.shard(m, (x, y + 0.02, z), rng.uniform(0.1, 0.26), b, seed + i)
        else:
            sb.feather(m, (x, y + 0.04, z), rng.uniform(0.4, 0.9), b, 0.03, 0.04, seed + i, tone=0.36)


def land_pieces(sb, piece):
    def nest_top(x, z, radius, count, seed):
        def build(f, p, h):
            nest = lb.Mesh()
            sb.nest_ring(nest, 0.0, 0.0, radius, 0.55, count, 0.07, seed, 1.2)
            move(p.decor, nest, (x, _ground(f, h, x, z), z))
            litter(sb, p.decor, x, z, radius + 1.2, 24, seed + 9, lambda px, pz: _ground(f, h, px, pz))
        return build

    def after(*builds):
        def extra(f, p):
            for build in builds:
                grounded(build)(f, p)
        return extra

    piece("land_tor_2x2_a", (2, 2), 1.0, ["storm_land"], land(
        6101, [(0.0, 0.5, 8.5, 7.5, 20, 2.6, 0.1), (-3.5, -3.0, 5.0, 4.0, 0, 1.0, 0.0)],
        extra=after(outcrop_at(0.6, 0.2, 7, 2.6, 4.2, 6102), beds_at(4.5, 2.0, 1.4, 6.0, 1.6, 3, 6103))))
    piece("land_knoll_1x1_a", (1, 1), 1.0, ["storm_land"], land(
        6111, [(0.3, -0.2, 4.6, 3.8, 30, 1.6, 0.0)], fade=1.5, extra=after(outcrop_at(1.2, 0.8, 2, 1.4, 1.7, 6112))))
    piece("land_knoll_1x1_b", (1, 1), 1.0, ["storm_land"], land(
        6121, [(-0.4, 0.3, 4.8, 2.6, -40, 1.3, 0.0)], fade=1.5, extra=after(beds_at(0.4, -1.0, -0.7, 5.0, 1.3, 3, 6122))))
    piece("land_hogback_2x4_a", (2, 4), 1.0, ["storm_land"], land(
        6131, [(0.6, -5.0, 8.0, 14.0, 6, 3.2, 0.0), (-1.2, 7.0, 7.0, 10.0, -8, 2.2, 0.0)],
        extra=after(outcrop_at(1.0, -7.0, 5, 2.2, 3.2, 6132), outcrop_at(-0.8, 1.0, 3, 1.8, 2.6, 6133),
                    outcrop_at(-1.4, 9.0, 3, 1.6, 2.0, 6134))))
    piece("land_saddle_3x2_a", (3, 2), 1.0, ["storm_land"], land(
        6141, [(-8.0, -1.0, 7.0, 7.5, 0, 3.0, 0.05), (8.0, 1.5, 6.5, 7.0, 20, 2.4, 0.05), (0.0, 0.0, 7.0, 4.0, 0, 0.9, 0.0)],
        extra=after(beds_at(-8.0, 4.0, 0.2, 8.0, 1.8, 4, 6142), outcrop_at(9.0, 0.0, 3, 1.6, 2.4, 6143))))
    piece("land_bowl_3x3_a", (3, 3), 1.0, ["storm_land"], land(
        6151, [(-9.0, -1.0, 6.0, 8.0, 0, 2.4, 0.0), (-2.0, -9.0, 8.0, 6.0, 0, 2.2, 0.0), (7.0, -6.0, 6.5, 6.5, 40, 2.6, 0.0),
               (8.5, 4.0, 6.0, 7.0, 0, 2.0, 0.0), (-6.0, 8.0, 6.5, 6.0, -30, 1.8, 0.0)],
        extra=after(nest_top(0.0, 0.0, 3.6, 110, 6152), outcrop_at(-10.0, -3.0, 4, 2.0, 2.6, 6153),
                    outcrop_at(8.0, -7.0, 4, 2.0, 3.0, 6154), beds_at(9.5, 5.0, 1.6, 7.0, 1.6, 3, 6155))))
    piece("land_bench_3x3_a", (3, 3), 1.0, ["storm_land"], land(
        6161, [(0.0, -4.0, 13.0, 8.0, 0, 2.6, 0.45), (6.0, 6.0, 7.0, 7.0, 0, 0.9, 0.0)],
        extra=after(beds_at(-1.0, 2.6, 0.0, 16.0, 1.8, 7, 6162), beds_at(-9.0, -4.0, 1.57, 8.0, 1.6, 3, 6163),
                    outcrop_at(7.0, -5.0, 3, 1.8, 2.2, 6164))))
    piece("land_spur_2x4_a", (2, 4), 1.0, ["storm_land"], land(
        6171, [(0.0, -10.0, 8.5, 8.5, 0, 4.2, 0.2), (0.3, -1.0, 6.5, 14.0, 4, 1.9, 0.0), (-0.6, 9.0, 5.5, 9.0, -6, 0.7, 0.0)],
        extra=after(outcrop_at(2.6, -12.0, 4, 1.8, 3.6, 6172), beds_at(-3.0, -8.0, 1.8, 7.0, 1.5, 3, 6173))))
    piece("land_whaleback_3x4_a", (3, 4), 1.0, ["storm_land"], land(
        6181, [(-1.0, 0.0, 13.0, 18.0, 12, 4.4, 0.08), (6.0, 8.0, 7.0, 8.0, 0, 1.2, 0.0)], noise=0.2,
        extra=after(outcrop_at(-3.0, -2.0, 4, 2.0, 2.0, 6182), beds_at(5.0, -7.0, 2.2, 8.0, 1.6, 4, 6183))))
    piece("land_crest_3x2_a", (3, 2), 1.0, ["storm_land"], land(
        6191, [(0.0, 1.5, 13.0, 8.0, 0, 2.8, 0.0), (0.0, -3.0, 11.0, 4.5, 0, 0.8, 0.0)],
        extra=after(beds_at(0.0, -2.2, 0.05, 18.0, 2.2, 8, 6192), outcrop_at(-6.0, -1.0, 3, 1.6, 2.4, 6193),
                    outcrop_at(7.0, -0.5, 2, 1.4, 1.8, 6194))))
    piece("land_runnel_1x3_a", (1, 3), 1.0, ["storm_land"], land(
        6201, [(1.0, -7.0, 2.6, 7.0, -14, -1.1, 0.0), (-0.6, 1.0, 2.8, 7.5, 12, -1.2, 0.0), (0.8, 9.0, 2.4, 5.0, -10, -0.8, 0.0),
               (-3.0, -4.0, 2.4, 6.0, 0, 0.5, 0.0), (3.0, 5.0, 2.4, 6.0, 0, 0.5, 0.0)], fade=1.5,
        extra=after(beds_at(2.6, -4.0, 1.4, 5.0, 1.2, 3, 6202), beds_at(-2.6, 4.0, 1.75, 5.0, 1.2, 3, 6203))))

    def pool(f, p, h):
        rng = np.random.RandomState(6212)
        for i in range(16):
            a = rng.uniform(0, 2 * math.pi)
            r = rng.uniform(1.0, 5.5)
            x, z = r * math.cos(a), r * math.sin(a)
            sb.shard(p.decor, (x, _ground(f, h, x, z) + 0.03, z), rng.uniform(0.2, 0.55), a * 2, 6213 + i)

    piece("land_sink_2x2_a", (2, 2), 1.0, ["storm_land"], land(
        6211, [(0.0, 0.0, 7.0, 6.0, 25, -1.4, 0.1), (-6.0, 3.0, 4.0, 4.5, 0, 0.9, 0.0), (5.0, -5.0, 4.5, 3.5, 0, 0.8, 0.0)],
        fade=2.0, extra=after(pool, outcrop_at(-6.5, 2.0, 3, 1.6, 2.2, 6214), beds_at(3.0, 5.0, 2.6, 7.0, 1.4, 3, 6215))))
    piece("land_mound_2x2_a", (2, 2), 1.0, ["storm_land"], land(
        6221, [(0.0, 0.0, 8.0, 7.0, -20, 2.0, 0.15)], noise=0.18,
        extra=after(nest_top(0.0, 0.0, 2.8, 150, 6222), nest_top(4.0, 3.0, 1.4, 50, 6223))))
    piece("land_crag_3x3_a", (3, 3), 1.0, ["storm_land"], land(
        6231, [(-1.0, -1.0, 12.0, 11.0, 0, 4.6, 0.1), (6.0, 6.0, 7.0, 6.0, 30, 1.8, 0.0)],
        extra=after(outcrop_at(-2.0, -2.0, 9, 3.6, 6.8, 6232), outcrop_at(5.0, 5.0, 4, 2.0, 3.0, 6233),
                    beds_at(-7.0, 5.0, 0.7, 9.0, 1.8, 4, 6234))))

    def lookout(f, p, h):
        rng = np.random.RandomState(6242)
        for i, (x, z, tall) in enumerate(((-3.2, -10.0, 4.6), (2.8, -11.4, 3.4), (6.0, -7.0, 2.2))):
            base = _ground(f, h, x, z)
            solid_chunk(p, (x, base + tall * 0.45, z), (0.85, tall * 0.6, 0.75), rng, "native_stone", rng.uniform(-0.4, 0.4),
                  rng.uniform(-0.05, 0.05), 0.1 - 0.08 * i, 1.0, 4)

    piece("land_lookout_4x4_a", (4, 4), 1.0, ["storm_land"], land(
        6241, [(0.0, -7.0, 14.0, 12.0, 0, 6.0, 0.3), (-3.0, 6.0, 9.0, 15.0, 12, 2.4, 0.0), (10.0, 2.0, 7.0, 8.0, 0, 1.4, 0.0)],
        noise=0.18, extra=after(lookout, outcrop_at(-11.0, -9.0, 5, 2.4, 3.4, 6243), outcrop_at(11.0, -11.0, 4, 2.0, 3.0, 6244),
                                beds_at(10.0, -4.0, 1.9, 9.0, 1.8, 4, 6245))))


# ---------------------------------------------------------------------------------------------------------
# Scenes: set together by hand, on level ground
# ---------------------------------------------------------------------------------------------------------

def plank(m, a, b, width, thick, rng, mat="twig", tone=1.6):
    """A sawn board of the settlers from a to b, lying flat."""
    a, b = np.array(a, float), np.array(b, float)
    way = b - a
    length = np.linalg.norm(way)
    way = way / length
    side = np.cross(way, (0.0, 1.0, 0.0))
    side = side / max(np.linalg.norm(side), 1e-6)
    up = np.cross(side, way)
    ring = lambda c: [c - side * width / 2 - up * thick / 2, c + side * width / 2 - up * thick / 2,
                      c + side * width / 2 + up * thick / 2, c - side * width / 2 + up * thick / 2]
    lb.add_solid(m, lb.prism([ring(a), ring(b)], 1.1), mat, rng, tone * rng.uniform(0.8, 1.15))


def wheel(m, centre, radius, yaw, tilt, rng):
    """A cart wheel: an iron rim, a hub and spokes, some of them gone."""
    c, s = math.cos(yaw), math.sin(yaw)

    def at(angle, r):
        x, y = r * math.cos(angle), r * math.sin(angle)
        return (centre[0] + c * x - s * y * math.sin(tilt), centre[1] + y * math.cos(tilt),
                centre[2] + s * x + c * y * math.sin(tilt))

    lb.sweep(m, [at(k / 14 * 2 * math.pi, radius) for k in range(15)], [0.085] * 15, 5, "native_metal", tint=0.7)
    for k in range(9):
        if k in (2, 3):
            continue
        a = k / 9 * 2 * math.pi
        lb.sweep(m, [at(a, 0.05), at(a, radius - 0.05)], [0.055, 0.04], 4, "twig", tint=1.4)
    lb.sweep(m, [at(0.0, 0.16), at(math.pi, 0.16)], [0.16, 0.16], 6, "native_metal", tint=0.6)


def cloth(m, corners, rng, sag=0.25, tone=1.0, cuts=5, folds=0.0):
    """A torn sheet between four corners (a, b along the top, c, d below), hanging slack and ragged. With `folds` it
    hangs in creases that stand that far out and in, each in its own shade, and is darkened with wet towards the foot."""
    a, b, c, d = (np.array(v, float) for v in corners)
    ids = []
    for j in range(cuts):
        v = j / (cuts - 1)
        row = []
        for i in range(cuts):
            u = i / (cuts - 1)
            top = a + (b - a) * u
            low = d + (c - d) * u
            at = top + (low - top) * v
            at[1] -= sag * math.sin(math.pi * u) * (0.4 + v)
            if folds:
                face = np.cross(b - a, d - a)
                at += face / np.linalg.norm(face) * folds * (1 if i % 2 else -1) * min(v * 3.0, 1.0)
            if j == cuts - 1:
                at += (low - top) * rng.uniform(-0.3, 0.05)
            row.append(m.vert(at + rng.uniform(-0.04, 0.04, 3)))
        ids.append(row)
    for j in range(cuts - 1):
        for i in range(cuts - 1):
            if rng.uniform() < 0.12 and j > 0:
                continue
            shade = tone * rng.uniform(0.88, 1.08)
            if folds:
                shade *= (0.74 if i % 2 else 1.08) * (1.0 - 0.45 * max(j / (cuts - 1) - 0.45, 0.0))
            m.tri(ids[j][i], ids[j][i + 1], ids[j + 1][i + 1], "ash", shade)
            m.tri(ids[j][i], ids[j + 1][i + 1], ids[j + 1][i], "ash", shade)


def crate(p, x, z, size, yaw, seed, broken=False):
    """A settlers' crate of the Commission: boards over a frame."""
    rng = np.random.RandomState(seed)
    c, s = math.cos(yaw), math.sin(yaw)
    h = size * 0.5
    part = lb.Mesh()

    def at(u, y, v):
        return (x + c * u - s * v, y, z + s * u + c * v)

    for k in range(4):
        y = 0.1 + k * size * 0.22
        for side in (-1, 1):
            if broken and rng.uniform() < 0.3:
                continue
            plank(part, at(-h, y, side * h), at(h, y, side * h), 0.07, size * 0.19, rng)
            plank(part, at(side * h, y, -h), at(side * h, y, h), 0.07, size * 0.19, rng)
    for u in (-h, h):
        for v in (-h, h):
            plank(part, at(u, 0.0, v), at(u, size * 0.86, v), 0.11, 0.11, rng, tone=1.1)
    # A brace across every side and the boards of a lid, one of them shoved aside.
    for side in (-1, 1):
        out = side * (h + 0.06)
        plank(part, at(-h, 0.08, out), at(h, size * 0.8, out), 0.05, size * 0.12, rng, tone=0.7)
        plank(part, at(out, 0.08, h), at(out, size * 0.8, -h), 0.05, size * 0.12, rng, tone=0.7)
    for k, v in enumerate((-0.66, 0.0, 0.66)):
        slip = size * 0.3 if k == 2 else 0.0
        plank(part, at(-h, size * 0.88, v * h + slip * 0.3), at(h, size * 0.9, v * h + slip), size * 0.29, 0.06, rng,
              tone=0.8 + 0.12 * k)
    hard(p, part)


def scene_cart(sb, seed):
    def build(f, p):
        rng = np.random.RandomState(seed)
        # The bed of the cart, tipped onto its side in the nest it now makes one wall of.
        p.structure_pad(0.0, 0.0, 3.6, 3.2)
        bed = lb.Mesh()
        for k in range(5):
            plank(bed, (-2.2, 0.15 + k * 0.24, -1.0 - k * 0.08), (1.6, 0.25 + k * 0.22, -1.25 - k * 0.08), 0.1, 0.22, rng)
        for x in (-1.9, 0.0, 1.4):
            plank(bed, (x, 0.0, -0.8), (x - 0.05, 1.5, -1.5), 0.14, 0.14, rng, tone=1.1)
        hard(p, bed)
        wheel(p.decor, (2.1, 0.78, -1.3), 0.95, 0.5, 0.25, rng)
        wheel(p.decor, (-1.6, 0.14, 2.3), 0.9, 1.9, 1.35, rng)
        plank(p.decor, (-2.6, 0.1, -1.2), (-4.4, 0.45, 0.4), 0.16, 0.14, rng)
        sb.nest_ring(p.decor, 0.1, 0.5, 2.2, 0.65, 170, 0.075, seed, -1.4)
        for i, (x, z) in enumerate(((0.3, 0.7), (-0.5, 0.2), (0.8, 0.0))):
            sb.egg(p.decor, (x, -0.05, z), 0.34, 0.86, seed + i, (x * 0.2, z * 0.2), 1.0 if i == 0 else 0.45, 0.5,
                   (1.05, 0.9, 0.66))
        cloth(p.decor, [(1.5, 1.15, -1.45), (3.0, 1.0, -0.6), (3.2, 0.05, 0.4), (1.7, 0.05, -0.6)], rng, 0.2, 0.75)
        litter(sb, p.decor, 0.0, 0.5, 4.4, 40, seed + 30)
        return sb.flat(seed)(f, p)
    return build


def scene_survey(sb, seed):
    """A survey mast of the Commission, snapped: something heavy has sat on it."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        p.structure_pad(-1.0, 0.0, 0.9, 0.9)
        p.boxes.append([-1.0, 0.25, 0.0, 1.4, 0.6, 1.4])
        lb.box_part(p.solid, [-1.0, 0.25, 0.0, 1.4, 0.6, 1.4], "native_metal", 0.1, rng)
        lb.sweep(p.decor, [(-1.0, 0.4, 0.0), (-0.9, 2.6, 0.1), (-0.55, 4.3, 0.2)], [0.16, 0.13, 0.11], 6, "native_metal")
        lb.sweep(p.decor, [(-0.55, 4.3, 0.2), (1.2, 2.2, 0.7), (3.4, 0.15, 1.2)], [0.11, 0.09, 0.07], 5, "native_metal")
        for y, half in ((1.5, 0.9), (2.9, 0.65)):
            lb.sweep(p.decor, [(-1.0 - half, y, 0.05), (-1.0 + half, y + 0.15, 0.1)], [0.05, 0.05], 4, "native_metal")
        for a in (0.3, 2.4, 4.5):
            lb.sweep(p.decor, [(-0.95, 2.4, 0.1), (-1.0 + 2.4 * math.cos(a), 0.02, 2.4 * math.sin(a))], [0.016, 0.016], 3,
                     "native_metal", tint=0.6)
        cloth(p.decor, [(-0.62, 4.2, 0.2), (0.4, 3.0, 0.45), (0.9, 1.7, 0.6), (-0.2, 2.8, 0.3)], rng, 0.15, 0.9)
        nest = lb.Mesh()
        sb.nest_ring(nest, 0.0, 0.0, 1.5, 0.5, 90, 0.06, seed)
        move(p.decor, nest, (2.2, 0.0, -1.0))
        crate(p, 2.0, 2.8, 1.2, 0.5, seed + 2, True)
        for i in range(4):
            a = rng.uniform(0, 2 * math.pi)
            sb.shard(p.decor, (2.2 + 0.6 * math.cos(a), 0.12, -1.0 + 0.6 * math.sin(a)), 0.25, a, seed + 40 + i)
        litter(sb, p.decor, 0.8, 0.0, 3.8, 30, seed + 30)
        return sb.flat(seed)(f, p)
    return build


def drum(p, centre, radius, length, yaw, rng, tone=1.0):
    """One drum of a column of the ancients, lying on its side."""
    cx, cy, cz = centre
    way = (math.cos(yaw), 0.0, math.sin(yaw))
    a = (cx - way[0] * length / 2, cy, cz - way[2] * length / 2)
    b = (cx + way[0] * length / 2, cy, cz + way[2] * length / 2)
    part = lb.Mesh()
    lb.sweep(part, [a, b], [radius, radius * 0.97], 9, "native_stone", tint=tone)
    mid = (a[0] * 0.5 + b[0] * 0.5, cy, a[2] * 0.5 + b[2] * 0.5)
    lb.sweep(part, [(mid[0] - way[0] * 0.14, cy, mid[2] - way[2] * 0.14), (mid[0] + way[0] * 0.14, cy, mid[2] + way[2] * 0.14)],
             [radius * 1.07, radius * 1.07], 9, "native_stone", tint=tone * 1.2)
    hard(p, part)


def scene_column(sb, seed):
    def build(f, p):
        rng = np.random.RandomState(seed)
        p.structure_pad(-5.0, -3.0, 2.0, 2.0)
        p.solid_box(-5.0, -3.0, 2.8, 2.8, -0.1, 1.2, "native_stone", bevel=0.18)
        p.solid_box(-5.0, -3.0, 2.1, 2.1, 1.2, 3.4, "native_stone", bevel=0.14, worn=True)
        drum(p, (-1.9, 0.85, -1.6), 1.0, 2.6, 0.35, rng)
        drum(p, (1.2, 0.75, -0.2), 0.98, 2.4, 0.55, rng, 1.08)
        drum(p, (4.5, 0.45, 2.6), 0.95, 2.0, 0.2, rng, 0.9)
        nest = lb.Mesh()
        sb.nest_ring(nest, 0.0, 0.0, 2.3, 0.9, 190, 0.08, seed, 0.0)
        move(p.decor, nest, (1.6, 0.0, 3.4), -1.2)
        for i, (x, z, cut) in enumerate(((1.3, 3.6, 1.0), (2.3, 3.0, 0.45), (1.0, 2.8, 0.35))):
            sb.egg(p.decor, (x, -0.06, z), 0.4, 1.0, seed + i, (0.15, -0.1), cut, 0.5, (1.05, 0.9, 0.66))
        sb.feather(p.decor, (-1.9, 1.9, -1.6), 2.4, 2.2, 0.5, 1.2, seed + 7)
        lb.rubble(p, 0.0, -6.0, 3, 5.0, 2.0, 0.6, 1.1, 0.6)
        litter(sb, p.decor, 1.0, 2.0, 6.0, 46, seed + 30)
        return sb.flat(seed)(f, p)
    return build


def scene_gate(sb, seed):
    def build(f, p):
        rng = np.random.RandomState(seed)
        for x, height in ((-4.2, 7.4), (4.2, 7.4)):
            p.structure_pad(x, 0.0, 1.6, 1.6)
            p.solid_box(x, 0.0, 2.2, 2.2, -0.1, height, "native_stone", bevel=0.16)
        p.solid_box(0.0, 0.0, 11.4, 1.6, 7.4, 8.5, "native_stone", bevel=0.14)
        p.solid_box(-6.6, 3.0, 1.4, 1.4, -0.1, 1.3, "native_stone", bevel=0.14, worn=True)
        nest = lb.Mesh()
        sb.nest_ring(nest, 0.0, 0.0, 2.1, 0.8, 190, 0.085, seed)
        for i in range(6):
            a = rng.uniform(0, 2 * math.pi)
            sb.feather(nest, (1.9 * math.cos(a), 0.4, 1.9 * math.sin(a)), rng.uniform(1.6, 2.8), a, rng.uniform(-0.2, 0.3),
                       rng.uniform(0.8, 1.6), seed + i)
        move(p.aerial, nest, (-1.6, 8.5, 0.0))
        # What slips out of a nest hangs from the lintel.
        for i in range(9):
            x = rng.uniform(-3.0, 3.0)
            sb.twig(p.aerial, (x, 8.4, 0.85), (x + rng.uniform(-0.4, 0.4), rng.uniform(5.4, 7.4), 0.95), 0.05, rng)
        for s in (-1.0, 1.0):
            lb.sweep(p.decor, [(s * 4.2 - 0.4, 6.4, 1.13), (s * 4.2 + 0.3, 3.4, 1.12)], [0.06, 0.02], 4, "shell", tint=0.75)
        litter(sb, p.decor, -1.0, 0.0, 4.6, 50, seed + 30)
        lb.rubble(p, 6.0, -4.0, 3, 3.0, 3.0, 0.7, 1.2, 0.7)
        return sb.flat(seed)(f, p)
    return build


def scene_stair(sb, seed):
    """A stair of the ancients to a platform that now holds a nest: one climbs it for the view."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        p.structure_pad(0.0, 0.0, 5.5, 4.5)
        steps = 8
        for i in range(steps):
            x = -6.2 + i * 0.95
            p.solid_box(x, 0.0, 0.95, 3.4, -0.1, 0.45 * (i + 1), "native_stone", bevel=0.07)
        top = 0.45 * steps
        p.solid_box(3.9, 0.0, 5.2, 5.6, -0.1, top, "native_stone", bevel=0.16)
        p.solid_box(6.0, -2.3, 1.1, 1.1, top, top + 2.6, "native_stone", bevel=0.12, worn=True)
        p.solid_box(6.0, 2.3, 1.1, 1.1, top, top + 1.1, "native_stone", bevel=0.12, worn=True)
        nest = lb.Mesh()
        sb.nest_ring(nest, 0.0, 0.0, 1.7, 0.55, 110, 0.07, seed, math.pi)
        for i in range(3):
            sb.egg(nest, ((i - 1) * 0.55, -0.05, (i % 2) * 0.5 - 0.2), 0.3, 0.76, seed + i, (0.1, 0.1), 1.0 if i else 0.4, 0.5,
                   (1.05, 0.9, 0.66))
        move(p.decor, nest, (4.2, top, 0.0))
        lb.rubble(p, -3.0, 5.4, 3, 4.0, 1.4, 0.6, 1.1, 0.6)
        sb.feather(p.decor, (2.0, top + 0.1, 2.0), 2.2, 0.6, 0.05, 0.1, seed + 5)
        litter(sb, p.decor, -4.0, -3.0, 3.0, 16, seed + 30)
        return sb.flat(seed)(f, p)
    return build


def scene_hatchery(sb, seed):
    def build(f, p):
        rng = np.random.RandomState(seed)
        for i in range(9):
            a = i / 9 * 2 * math.pi + rng.uniform(-0.15, 0.15)
            if i in (2, 6):
                continue
            x, z = 6.6 * math.cos(a), 6.6 * math.sin(a)
            tall = rng.uniform(0.9, 2.4)
            p.structure_pad(x, z, 1.2, 1.2)
            bedded(None, x, z, -0.3, tall, 1.15, 0.85, 0.62, 0.5, seed + i, 0.75, (rng.uniform(-0.3, 0.3), 0.0), "rock",
                   a + math.pi / 2, solid=p)
        for i, (x, z, r, h) in enumerate(((-2.0, -1.4, 0.62, 1.55), (1.2, -2.4, 0.5, 1.25), (2.6, 1.0, 0.7, 1.75),
                                          (-0.6, 2.4, 0.55, 1.4), (-3.2, 1.6, 0.45, 1.1), (0.2, 0.0, 0.4, 1.0))):
            nest = lb.Mesh()
            sb.nest_ring(nest, 0.0, 0.0, r + 0.55, 0.3, 40, 0.055, seed + i)
            move(p.decor, nest, (x, 0.0, z))
            sb.egg(p.decor, (x, -0.1, z), r, h, seed + 10 + i, (rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3)),
                   rng.uniform(0.3, 0.55), 0.5, (1.05, 0.9, 0.66))
        for i in range(34):
            a, r = rng.uniform(0, 2 * math.pi), rng.uniform(0.3, 5.4)
            sb.shard(p.decor, (r * math.cos(a), 0.05, r * math.sin(a)), rng.uniform(0.15, 0.5), a * 3, seed + 100 + i)
        litter(sb, p.decor, 0.0, 0.0, 5.6, 40, seed + 30)
        return sb.flat(seed)(f, p)
    return build


def skull_of(m, at, length, yaw, rng, seed, piece=None):
    """The long skull of something that was carried up here: a dome, two sockets and a long jaw. With `piece` its dome
    and its snout stand in a walker's way."""
    part = lb.Mesh()
    # The snout in short lengths, so that the boxes round it hold little open air.
    path = np.array([(0.14, 0.15), (0.45, 0.1), (0.68, 0.01)])
    thick = (0.1, 0.055, 0.012)
    snout = []
    for k in range(6):
        ends = [(length * float(np.interp(t, (0, 3, 6), path[:, 0])), length * float(np.interp(t, (0, 3, 6), path[:, 1])),
                 0.0) for t in (k, k + 1)]
        snout.append(lb.Mesh())
        lb.sweep(snout[-1], ends, [length * float(np.interp(t, (0, 3, 6), thick)) for t in (k, k + 1)], 6, "bone")
    for s in (-1.0, 1.0):
        lb.icosphere(part, (length * 0.04, length * 0.24, s * length * 0.15), length * 0.066, "twig", rng, 0.8, 0.05, tint=0.2)
        lb.sweep(part, [(-length * 0.28, length * 0.26, s * length * 0.11), (-length * 0.5, length * 0.4, s * length * 0.2),
                        (-length * 0.64, length * 0.36, s * length * 0.19)], [length * 0.05, length * 0.028, length * 0.006], 5,
                 "bone", tint=0.85)
        lb.sweep(part, [(length * 0.1, length * 0.06, s * length * 0.1), (length * 0.55, -length * 0.01, s * length * 0.03)],
                 [length * 0.035, length * 0.015], 4, "bone", tint=0.8)
    dome = lb.Mesh()
    lb.sweep(dome, [(-length * 0.34, length * 0.16, 0.0), (0.0, length * 0.24, 0.0), (length * 0.18, length * 0.16, 0.0)],
             [length * 0.13, length * 0.19, length * 0.11], 7, "bone", tint=0.95)
    move(m, part, at, yaw)
    for solid in [dome] + snout:
        placed = lb.Mesh()
        move(placed, solid, at, yaw)
        if piece is None:
            move(m, placed, (0.0, 0.0, 0.0))
        else:
            hard(piece, placed)


def bone(m, a, b, thick, rng, tone=1.0):
    """A long bone with its two knuckled ends."""
    a, b = np.array(a, float), np.array(b, float)
    mid = (a + b) / 2 + rng.uniform(-0.5, 0.5, 3) * np.linalg.norm(b - a) * 0.08
    lb.sweep(m, [a, a + (mid - a) * 0.25, mid, b + (mid - b) * 0.25, b],
             [thick * 1.5, thick * 0.85, thick * 0.75, thick * 0.9, thick * 1.6], 6, "bone", tint=tone * rng.uniform(0.82, 1.08))


def scene_larder(sb, seed):
    def build(f, p):
        rng = np.random.RandomState(seed)
        p.structure_pad(0.0, 0.0, 2.4, 2.4)
        solid_chunk(p, (0.0, 0.0, 0.0), (1.0, 0.45, 0.9), rng, "rock", 0.4, 0.04, 0.03, 0.9, 5)
        for i in range(36):
            a, r = rng.uniform(0, 2 * math.pi), 1.7 * math.sqrt(rng.uniform())
            x, z = r * math.cos(a), r * math.sin(a)
            y = max(0.9 - r * 0.45, 0.05) * rng.uniform(0.5, 1.0)
            b = rng.uniform(0, 2 * math.pi)
            length = rng.uniform(0.9, 2.3)
            bone(p.decor, (x, y, z),
                 (x + length * math.cos(b) * 0.6, max(y + rng.uniform(-0.35, 0.3), 0.06), z + length * math.sin(b) * 0.6),
                 rng.uniform(0.05, 0.11), rng)
        skull_of(p.decor, (0.2, 0.85, 0.1), 2.3, 0.8, rng, seed)
        skull_of(p.decor, (-2.6, 0.0, 1.8), 1.5, 3.7, rng, seed + 1)
        skull_of(p.decor, (2.2, 0.0, -2.2), 1.1, 5.5, rng, seed + 2)
        for i in range(5):
            sb.rib(p.decor, (2.6 - 0.1 * i, 0.1, 0.2 + i * 0.55), 1.7 - 0.2 * i, 1.1, 0.0, 0.11, seed + i)
        litter(sb, p.decor, 0.0, 0.0, 4.6, 34, seed + 30)
        return sb.flat(seed)(f, p)
    return build


def scene_moult(sb, seed):
    """A stone the flock comes to shed by: great feathers stand in the cracks round it."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        pillar(p, 0.0, 0.0, 1.3, 1.1, 4.2, seed, 4.2, 0.55, (0.3, 0.2), bed=1.2)
        for i in range(11):
            a = i / 11 * 2 * math.pi + rng.uniform(-0.2, 0.2)
            r = rng.uniform(1.6, 3.4)
            sb.feather(p.decor, (r * math.cos(a), -0.2, r * math.sin(a)), rng.uniform(2.6, 5.0), a + rng.uniform(-0.4, 0.4),
                       rng.uniform(0.7, 1.3), rng.uniform(0.3, 0.9), seed + i)
        for i in range(9):
            a, r = rng.uniform(0, 2 * math.pi), rng.uniform(1.4, 4.4)
            sb.feather(p.decor, (r * math.cos(a), 0.06, r * math.sin(a)), rng.uniform(1.0, 2.4), rng.uniform(0, 6.28), 0.06, 0.1,
                       seed + 20 + i, tone=0.8)
        litter(sb, p.decor, 0.0, 0.0, 4.6, 26, seed + 30)
        return sb.flat(seed)(f, p)
    return build


def stele(p, x, z, width, depth, tall, yaw, lean, rng):
    """A standing stone of the ancients: one tapering slab, leaning, its head broken at a slant."""
    c, s = math.cos(yaw), math.sin(yaw)
    rings = []
    for level, k in ((-0.2, 1.0), (tall, 0.7)):
        ring = []
        for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            a, b = u * width * 0.5 * k, v * depth * 0.5 * k
            y = level if level < 0 else level - (0.45 if u > 0 else 0.0)
            ring.append((x + c * a - s * b + lean * y, y, z + s * a + c * b))
        rings.append(ring)
    part = lb.Mesh()
    lb.add_solid(part, lb.chip(lb.prism(rings, 1.2), rng, 0.3, 2, up=1.0), "native_stone", rng, rng.uniform(0.9, 1.1))
    hard(p, part)
    # In two boxes side by side, each too narrow for the game to put a chest on (its high points): a leaning face is far
    # lower at the middle of one box than the stone's head, and a chest set there stands inside it.
    cx, cy, cz, sx, sy, sz = p.boxes.pop()
    for side in (-1, 1):
        # Each as high as the highest corner of the stone within it.
        top = max(y for x, y, _ in part.v if (x - cx) * side >= 0)
        low = cy - sy / 2
        p.boxes.append((cx + side * sx / 4, (low + top) / 2, cz, sx / 2, top - low, sz))


def scene_cairn(sb, seed):
    """Standing stones of the ancients, white from those that sit on them."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for i, (x, z, tall, lean) in enumerate(((-2.4, -0.6, 5.2, 0.06), (0.8, -2.2, 3.6, -0.1), (2.4, 1.6, 4.4, 0.12),
                                                 (-0.8, 2.6, 1.6, 0.3))):
            p.structure_pad(x, z, 0.9, 0.9)
            stele(p, x, z, 1.5, 1.0, tall, math.atan2(z, x) + math.pi / 2, lean, rng)
            lb.sweep(p.decor, [(x - 0.3, tall * 0.55, z + 0.66), (x + 0.2, tall * 0.2, z + 0.66)], [0.05, 0.015], 4, "shell",
                     tint=0.7)
        nest = lb.Mesh()
        sb.nest_ring(nest, 0.0, 0.0, 1.2, 0.4, 60, 0.055, seed)
        move(p.decor, nest, (0.0, 0.0, 0.2))
        litter(sb, p.decor, 0.0, 0.0, 4.4, 34, seed + 30)
        return sb.flat(seed)(f, p)
    return build


def scene_tent(sb, seed):
    """Where somebody of the settlers camped, and was found."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        p.structure_pad(0.0, 0.0, 3.4, 3.0)
        for a, b in (((-2.4, 0.0, -1.6), (-0.4, 2.6, -0.2)), ((1.6, 0.0, -1.9), (-0.4, 2.6, -0.2)),
                     ((-1.9, 0.0, 1.8), (-0.6, 2.4, 0.1)), ((2.4, 0.0, 1.4), (3.3, 0.5, -0.4))):
            lb.sweep(p.decor, [a, b], [0.07, 0.05], 5, "twig", tint=1.5)
        lb.sweep(p.decor, [(-0.4, 2.6, -0.2), (-0.6, 2.4, 0.1), (1.9, 1.0, 0.3)], [0.05, 0.05, 0.05], 5, "twig", tint=1.4)
        cloth(p.decor, [(-0.4, 2.6, -0.2), (1.9, 1.05, 0.25), (2.6, 0.05, -2.1), (-2.1, 0.05, -2.0)], rng, 0.45, 0.5, 9,
              0.13)
        cloth(p.decor, [(-0.6, 2.4, 0.1), (0.8, 1.8, 0.25), (1.1, 0.6, 1.6), (-1.6, 0.1, 2.0)], rng, 0.3, 0.38, 7, 0.11)
        crate(p, 2.6, 2.4, 1.1, 0.9, seed)
        crate(p, -3.0, 0.6, 0.9, 0.2, seed + 1, True)
        wheel(p.decor, (3.2, 0.12, -2.6), 0.7, 0.3, 1.4, rng)
        for i in range(5):
            sb.feather(p.decor, (rng.uniform(-3, 3), 0.06, rng.uniform(-3, 3)), rng.uniform(0.9, 2.0), rng.uniform(0, 6.28), 0.06,
                       0.1, seed + 20 + i)
        litter(sb, p.decor, 0.0, 0.0, 4.6, 30, seed + 30)
        return sb.flat(seed)(f, p)
    return build


def scene_pen(sb, seed):
    """The wall of a fold the settlers built for beasts that did not last: a nest fills one corner."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        runs = [((-7.0, -5.0), (6.0, -5.6), (3, 9)), ((-7.0, -5.0), (-7.6, 5.0), ()), ((-7.6, 5.0), (-1.0, 5.8), (4,))]
        for (x0, z0), (x1, z1), gaps in runs:
            n = int(math.hypot(x1 - x0, z1 - z0) / 1.15)
            yaw = math.atan2(z1 - z0, x1 - x0)
            for i in range(n):
                t = (i + 0.5) / n
                x, z = x0 + (x1 - x0) * t, z0 + (z1 - z0) * t
                if i in gaps:
                    for k in range(3):
                        chunk(p.decor, (x + rng.uniform(-0.8, 0.8), 0.1, z + rng.uniform(-0.8, 0.8)), (0.3, 0.18, 0.25), rng,
                              "rock_brown", rng.uniform(0, 3), 0.2, 0.2, 1.0, 2)
                    continue
                tall = rng.uniform(0.6, 1.25)
                p.structure_pad(x, z, 0.6, 0.6)
                column = [lb.Mesh() for _ in range(int(tall / 0.34) + 1)]
                for k, stone in enumerate(column):
                    chunk(stone, (x + rng.uniform(-0.1, 0.1), 0.17 + k * 0.32, z + rng.uniform(-0.1, 0.1)),
                          (0.62, 0.2, 0.36), rng, "rock_brown", yaw + rng.uniform(-0.2, 0.2), 0.0, rng.uniform(-0.08, 0.08),
                          rng.uniform(0.85, 1.2), 2)
                hard(p, *column)
        nest = lb.Mesh()
        sb.nest_ring(nest, 0.0, 0.0, 2.3, 0.85, 180, 0.08, seed)
        for i, (x, z) in enumerate(((0.3, 0.2), (-0.5, -0.4), (0.5, -0.6))):
            sb.egg(nest, (x, -0.05, z), 0.4, 1.0, seed + i, (x * 0.2, z * 0.2), 1.0 if i == 0 else 0.5, 0.5, (1.05, 0.9, 0.66))
        move(p.decor, nest, (-4.4, 0.0, -2.4))
        for i in range(4):
            x, z = rng.uniform(-2.0, 4.0), rng.uniform(-2.0, 3.0)
            bone(p.decor, (x, 0.08, z), (x + rng.uniform(-1, 1), 0.1, z + rng.uniform(-1, 1)), 0.07, rng)
        skull_of(p.decor, (2.0, 0.0, 1.0), 1.3, 2.0, rng, seed)
        litter(sb, p.decor, -2.0, -1.0, 5.4, 40, seed + 30)
        return sb.flat(seed)(f, p)
    return build


# ---------------------------------------------------------------------------------------------------------
# The trees: flagged by a wind that has never let up, holding to the rock
# ---------------------------------------------------------------------------------------------------------

def wind_pad(m, centre, rx, wind, seed, light=1.0, cards=None, flat=0.4, stretch=1.7, core=True):
    """A cloud of leaves (tree_kit.pad) combed out to leeward: flat, long down the wind, its tail sagging."""
    made = lb.Mesh()
    tk.pad(made, (0.0, 0.0, 0.0), rx, rx * flat, seed, light, cards, core)
    way = np.array((wind[0], 0.0, wind[1]))
    side = np.array((-wind[1], 0.0, wind[0]))
    centre = np.array(centre, float)
    for i, v in enumerate(made.v):
        v = np.array(v)
        u, s, y = float(v @ way), float(v @ side), float(v[1])
        u *= stretch if u > 0 else 0.85
        made.v[i] = tuple(centre + way * u + side * s * 0.85 + (0.0, y - max(u, 0.0) * 0.13, 0.0))
    for i, n in made.nrm.items():
        n = np.array(n)
        turned_ = way * float(n @ way) / stretch + side * float(n @ side) / 0.85 + (0.0, n[1], 0.0)
        made.nrm[i] = tuple(turned_ / max(float(np.linalg.norm(turned_)), 1e-9))
    moved = {}
    for i in range(len(made.f)):
        m.take(made, i, moved)


def gripping(x, z, angle, rng, girth):
    """The way of a root from the ground up a face of the block of stone a tree stands on (0.8 m square, 1.5 m high)
    to its top: four points, the ground first."""
    def face(a, out):
        return 0.4 / max(abs(math.cos(a)), abs(math.sin(a))) + out

    reach = rng.uniform(1.6, 2.4)
    low, mid = angle - rng.uniform(0.5, 1.0), angle - rng.uniform(0.0, 0.5)
    return [(x + math.cos(low) * reach, -0.1, z + math.sin(low) * reach),
            (x + math.cos(mid) * face(mid, girth * 0.9), rng.uniform(0.4, 0.75), z + math.sin(mid) * face(mid, girth * 0.9)),
            (x + math.cos(angle) * face(angle, girth * 0.25), rng.uniform(1.1, 1.35), z + math.sin(angle) * face(angle, girth * 0.25)),
            (x + math.cos(angle + 0.5) * girth * 0.7, 1.6, z + math.sin(angle + 0.5) * girth * 0.7)]


def wind_tree(m, seed, axis, girth, wind, height, roots=None, flare=None):
    """A tree the wind has held down all its life: a leader that follows `axis` (points from its foot to its tip, swept
    over to `wind`), two strands wound round its foot that part from it as boughs reaching the same way, bare forks,
    and flat crowns combed out to leeward with a few leaves torn off them. `roots` [[points]] are the ways the strands
    come up from the ground (one each, ending at the foot of the axis); `flare` (points, radii) is a core that must
    be covered. Everything goes into `m` (drawn only)."""
    rng = np.random.RandomState(seed + 7000)
    axis = [np.array(q, float) for q in axis]
    way = np.array((wind[0], 0.0, wind[1]))
    side = np.array((-wind[1], 0.0, wind[0]))
    small = height < 3.5
    sides = 4 if small else 5
    step = max(height * 0.4, 1.6)  # few rings: these stand in numbers

    def at(t):
        return tk.along(axis, t)[0]

    def wound(t, angle, far):
        return at(t) + np.array((math.cos(angle) * far, 0.0, math.sin(angle) * far))

    if flare:
        tk.tube(m, flare[0], flare[1], seed + 1, sides + 1, tk.BARK, 0.07, twist=0.9, shade=0.6, cap0=None, step=step)
    first = rng.uniform(0, 6.28)
    strands = []
    for k in range(3):
        a = first + 2 * math.pi * k / 3
        low = [np.array(q, float) for q in roots[k]]
        pts = low + [wound(0.16, a + 1.1, girth * 0.52), wound(0.32, a + 2.4, girth * 0.46)]
        radii = [girth * 0.2] + [girth * (0.5 + 0.2 * i / max(len(low) - 2, 1)) for i in range(len(low) - 1)]
        radii += [girth * 0.66, girth * 0.6]
        if k == 0:  # the leader: on to the tip of the tree
            pts += [wound(0.48, a + 3.4, girth * 0.24), at(0.66), at(0.84), at(1.0)]
            radii += [girth * 0.58, girth * 0.42, girth * 0.24, girth * 0.06]
        else:
            fork = wound(0.46, a + 3.4, girth * 0.34)
            reach, across, rise = ((0.55, 0.2, 0.17), (0.4, -0.25, 0.28))[k - 1]
            end = fork + way * height * reach * rng.uniform(0.85, 1.15) + side * height * across \
                + np.array((0.0, height * rise, 0.0))
            span = end - fork
            long = float(np.linalg.norm(span))
            one = fork + span * 0.32 + np.array((0.0, long * 0.2, 0.0)) + rng.uniform(-1, 1, 3) * long * 0.07
            two = fork + span * 0.68 + np.array((0.0, long * 0.06, 0.0)) + rng.uniform(-1, 1, 3) * long * 0.09
            pts += [fork, one, two, end]
            radii += [girth * 0.56, girth * 0.36, girth * 0.22, girth * 0.06]
        strands.append(tk.tube(m, pts, radii, seed + 31 * (k + 1), sides, tk.BARK, 0.22, twist=1.5, step=step))

    # A third bough low on the weather side of the crown, and the stump of one the wind took.
    spurs = []
    if not small:
        a = at(0.4)
        b = a + way * height * 0.34 - side * height * rng.uniform(0.05, 0.14) + (0.0, height * 0.06, 0.0)
        spurs.append(tk.tube(m, tk.crooked(a, b, seed + 51, 0.14, 0.1, 4), [girth * 0.42, girth * 0.28, girth * 0.16,
                                                                           girth * 0.05], seed + 52, sides, tk.BARK,
                             0.18, step=step))
    a = at(0.52)
    b = a - way * height * 0.09 + side * height * 0.05 + (0.0, height * 0.09, 0.0)
    tk.tube(m, [a, (a + b) / 2 + way * height * 0.02, b], [girth * 0.3, girth * 0.17, girth * 0.02], seed + 60, 4,
            tk.BARK, 0.15, cap0=None, smooth=False)

    # Bare forks along the boughs.
    limbs = [strands[1], strands[2], strands[0]]
    for n, (spine, rad) in enumerate(limbs[:2 if small else 3]):
        for k, t in enumerate((0.68, 0.84)):
            q, d = tk.along(spine, t)
            tip = q + (way * rng.uniform(0.4, 0.9) + side * (0.7 if k % 2 else -0.7) + (0.0, rng.uniform(-0.1, 0.7), 0.0)) \
                * height * rng.uniform(0.07, 0.13)
            r = max(tk.radius_at(rad, t) * 0.65, 0.015)
            tk.tube(m, [q, (q + tip) / 2 + rng.uniform(-1, 1, 3) * height * 0.015, tip], [r, r * 0.6, 0.01],
                    seed + 70 + n * 3 + k, 3, tk.BARK, 0.0, cap0=None, smooth=False)

    # The crowns: flat shelves at the ends of the boughs, streaming off.
    unit = height * 0.16
    lead, one, two = strands[0][0], strands[1][0], strands[2][0]
    crowns = [(tk.along(lead, 0.98)[0], 1.1, 1.0), (tk.along(one, 0.98)[0], 1.0, 0.85), (tk.along(two, 0.98)[0], 1.05, 0.95)]
    if not small:
        crowns += [(tk.along(lead, 0.8)[0] + (0.0, unit * 0.35, 0.0), 1.1, 1.0),
                   (tk.along(spurs[0][0], 0.97)[0], 0.75, 0.75),
                   (tk.along(two, 0.74)[0] + way * unit * 0.3, 0.8, 0.85)]
    # Each is a few tufts one over another with sky between them, not one mat: (down the wind, up, across, size).
    tufts = ((0.0, 0.34, 0.0, 0.74), (1.05, 0.0, 0.5, 0.58), (0.7, -0.42, -0.55, 0.5), (1.85, -0.22, -0.05, 0.36))
    for n, (centre, size, light) in enumerate(crowns):
        rx = unit * size
        for k, (down, up, across, part) in enumerate(tufts[:3] if small else tufts):
            r = rx * part * rng.uniform(0.85, 1.15)
            at = centre + way * rx * down + side * rx * across * rng.uniform(0.6, 1.3) + (0.0, rx * up, 0.0)
            wind_pad(m, at, r, wind, seed + 80 + n * 5 + k, light * (1.06 if up > 0.0 else 0.86),
                     int(np.clip(round(5 + r * 6), 6, 11)), 0.4, 1.75, False)
            if k:  # the twig it grows on
                tk.tube(m, [centre - (0.0, rx * 0.12, 0.0), (centre + at) / 2 + (0.0, rx * 0.06, 0.0), at - way * r * 0.5],
                        [max(rx * 0.07, 0.015), max(rx * 0.045, 0.012), 0.01], seed + 150 + n * 5 + k, 3, tk.BARK, 0.0,
                        cap0=None, smooth=False)
    for n in range(4 if small else 8):  # leaves torn off
        centre = crowns[rng.randint(len(crowns))][0] + way * rng.uniform(1.6, 2.6) * unit \
            + side * rng.uniform(-0.8, 0.8) * unit + (0.0, rng.uniform(-0.7, 0.5) * unit, 0.0)
        wind_pad(m, centre, unit * rng.uniform(0.12, 0.2), wind, seed + 120 + n, 0.8, 1, 0.5, 1.4, False)


def scene_trees(sb, seed):
    """Trees the wind has bent flat, with a nest wedged in the crook of the biggest."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for n, (x, z, height, lx) in enumerate(((-3.4, -1.0, 6.4, 4.6), (1.6, 2.6, 4.4, 3.2), (3.0, -3.4, 2.8, 2.2),
                                                (-1.0, 4.8, 2.0, 1.6))):
            p.structure_pad(x, z, 0.7, 0.7)
            girth = 0.085 * height ** 0.8
            knee = min(height * 0.3, 1.5)
            foot = lb.Mesh()
            lb.sweep(foot, [(x + 0.1, -0.2, z), (x - 0.05, 0.6, z), (x - 0.18, knee, z + 0.05)],
                     [girth * 1.6, girth * 1.15, girth], 6, tk.BARK, tint=0.75)
            hard(p, foot)  # hidden inside the trunk: what stops a walker
            trunk = [(x - 0.18, knee, z + 0.05), (x - 0.1, height * 0.55, z - 0.1), (x + lx * 0.12, height * 0.76, z + 0.15),
                     (x + lx * 0.35, height * 0.84, z + 0.3), (x + lx * 0.66, height * 0.97, z + 0.35),
                     (x + lx, height * 0.93, z + 0.7)]
            roots = []
            first = np.random.RandomState(seed + n + 7000).uniform(0, 6.28)  # where wind_tree starts its strands
            for k in range(3):
                a = first + 2 * math.pi * k / 3
                reach = girth * rng.uniform(3.6, 5.0)
                roots.append([(x + math.cos(a - 0.8) * reach, -0.12, z + math.sin(a - 0.8) * reach),
                              (x + math.cos(a - 0.35) * girth * 2.1, girth * 0.4, z + math.sin(a - 0.35) * girth * 2.1),
                              (x + math.cos(a) * girth * 1.1, girth * 1.5, z + math.sin(a) * girth * 1.1),
                              (x - 0.12 + math.cos(a + 0.6) * girth * 0.7, knee, z + math.sin(a + 0.6) * girth * 0.7)])
            flare = ([(x + 0.1, -0.2, z), (x - 0.05, 0.6, z), (x - 0.18, knee, z + 0.05), (x - 0.14, height * 0.5, z - 0.08)],
                     [girth * 1.72, girth * 1.24, girth * 1.06, girth * 0.6])
            drawn = lb.Mesh()
            wind_tree(drawn, seed + n, [(x - 0.1, 0.0, z)] + trunk, girth, (0.99, 0.14), height, roots, flare)
            moved = {}
            for i in range(len(drawn.f)):
                p.decor.take(drawn, i, moved)
            # Stones the roots hold.
            for k in range(3):
                a = first + 2 * math.pi * (k + 0.5) / 3
                far = girth * rng.uniform(2.2, 3.2)
                size = girth * rng.uniform(0.8, 1.35)
                chunk(p.decor, (x + far * math.cos(a), size * 0.15, z + far * math.sin(a)), (size, size * 0.55, size * 0.75),
                      rng, "rock", a, 0.2, rng.uniform(-0.2, 0.2), 0.9, 3)
        nest = lb.Mesh()
        sb.nest_ring(nest, 0.0, 0.0, 1.3, 0.55, 90, 0.065, seed)
        move(p.decor, nest, (-2.0, 5.2, -0.8))
        sb.feather(p.decor, (-1.2, 5.6, -0.6), 2.2, 0.2, 0.1, 1.4, seed + 3)
        litter(sb, p.decor, 0.0, 0.0, 4.8, 30, seed + 30)
        return sb.flat(seed)(f, p)
    return build


def floor_litter(sb, seed):
    """What the wind has strewn over the ground where the flock comes and goes: nothing to walk round."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        litter(sb, p.decor, 0.0, 0.0, 13.0, 190, seed)
        for i, (x, z, r) in enumerate(((-7.0, -6.0, 2.2), (8.0, 5.0, 1.8), (-4.0, 9.0, 1.4))):
            nest = lb.Mesh()
            sb.nest_ring(nest, 0.0, 0.0, r, 0.14, int(34 * r), 0.045, seed + i, rng.uniform(0, 6.0))
            move(p.decor, nest, (x, 0.0, z))
        # Feathers all lie the way the wind goes.
        for i in range(8):
            a, r = rng.uniform(0, 2 * math.pi), rng.uniform(4.0, 13.0)
            sb.feather(p.decor, (r * math.cos(a), 0.05, r * math.sin(a)), rng.uniform(0.8, 1.7), 0.5 + rng.uniform(-0.3, 0.3), 0.05,
                       0.08, seed + 20 + i, tone=0.36)
        for i in range(7):
            a, r = rng.uniform(0, 2 * math.pi), rng.uniform(5.0, 12.0)
            x, z = r * math.cos(a), r * math.sin(a)
            bone(p.decor, (x, 0.07, z), (x + rng.uniform(-1.4, 1.4), 0.09, z + rng.uniform(-1.4, 1.4)), 0.07, rng)
        skull_of(p.decor, (8.4, 0.0, -7.6), 1.4, 2.4, rng, seed)
        return np.zeros_like(f.X)
    return build


def scene_pieces(sb, piece):
    piece("scene_cart_1x1_a", (1, 1), 1.0, ["storm_scene"], scene_cart(sb, 6301))
    piece("scene_survey_1x1_a", (1, 1), 1.0, ["storm_scene"], scene_survey(sb, 6311))
    piece("scene_column_2x2_a", (2, 2), 1.0, ["storm_scene"], scene_column(sb, 6321))
    piece("scene_gate_2x2_a", (2, 2), 1.0, ["storm_scene"], scene_gate(sb, 6331))
    piece("scene_stair_2x2_a", (2, 2), 1.0, ["storm_scene"], scene_stair(sb, 6341))
    piece("scene_hatchery_2x2_a", (2, 2), 1.0, ["storm_scene"], scene_hatchery(sb, 6351))
    piece("scene_larder_1x1_a", (1, 1), 1.0, ["storm_scene"], scene_larder(sb, 6361))
    piece("scene_moult_1x1_a", (1, 1), 1.0, ["storm_scene"], scene_moult(sb, 6371))
    piece("scene_cairn_1x1_a", (1, 1), 1.0, ["storm_scene"], scene_cairn(sb, 6381))
    piece("scene_tent_1x1_a", (1, 1), 1.0, ["storm_scene"], scene_tent(sb, 6391))
    piece("scene_pen_2x2_a", (2, 2), 1.0, ["storm_scene"], scene_pen(sb, 6401))
    piece("scene_trees_2x2_a", (2, 2), 1.0, ["storm_scene"], scene_trees(sb, 6411))
    piece("floor_3x3_a", (3, 3), 1.0, ["storm_floor"], floor_litter(sb, 6421))


# ---------------------------------------------------------------------------------------------------------
# What stands once in a world
# ---------------------------------------------------------------------------------------------------------

def arch(sb, seed):
    """A bridge of rock left standing when everything under it fell: two legs and the span."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        pillar(p, -15.0, 0.5, 4.6, 4.4, 13.0, seed, 7.0, 0.62, (2.6, -0.4), bed=2.6)
        pillar(p, 15.5, -0.8, 3.8, 3.8, 15.0, seed + 1, 7.0, 0.66, (-2.4, 0.3), bed=2.6)
        pts, under, widths, thicks = [], [], [], []
        for i in range(19):
            t = i / 18.0
            x = -12.8 + 26.2 * t
            y = 12.0 + 2.8 * t + 8.0 * math.sin(math.pi * t) ** 0.8
            z = 0.5 - 1.2 * t
            thick = 2.1 - 1.0 * math.sin(math.pi * t)
            pts.append((x, y, z))
            under.append((x, y - thick * 0.8, z + 0.3))
            widths.append(2.7 - 1.0 * math.sin(math.pi * t))
            thicks.append(thick)
        stone_rib(p.aerial, pts, widths, thicks, rng)
        stone_rib(p.aerial, under, [w * 0.62 for w in widths], [t * 0.55 for t in thicks], rng, "rock", 0.72)
        # Turf and a nest where nothing on foot ever gets.
        nest = lb.Mesh()
        sb.nest_ring(nest, 0.0, 0.0, 2.6, 1.0, 190, 0.14, seed + 2)
        for i in range(6):
            a = rng.uniform(0, 2 * math.pi)
            sb.feather(nest, (2.4 * math.cos(a), 0.5, 2.4 * math.sin(a)), rng.uniform(2.0, 3.6), a, rng.uniform(-0.3, 0.2),
                       rng.uniform(0.8, 1.6), seed + i)
        move(p.aerial, nest, (-3.0, 21.9, 0.2))
        for x, z, sx, sz, sy in ((-20.0, 7.0, 4.0, 3.4, 2.2), (-10.0, -7.0, 2.6, 2.4, 1.2), (20.5, 5.0, 3.0, 3.2, 1.8),
                                 (10.0, 8.0, 2.0, 1.8, 0.8)):
            p.rock(x, z, sx, sz, sy)
        return sb.flat(seed)(f, p)
    return build


def carcass(sb, seed):
    """The bones of a bird nothing alive is the size of: what the mother of the clutches will never be."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        p.structure_pad(0.0, -13.0, 4.0, 5.0)
        # The spine along z, the skull at its far end, its beak driven into the ground.
        spine = [(0.0, 1.0, 16.0), (0.3, 3.0, 11.0), (0.2, 6.6, 5.0), (0.0, 7.8, -1.0), (-0.4, 6.0, -6.5), (0.4, 9.2, -10.0),
                 (0.6, 5.4, -13.0)]
        for i in range(len(spine) - 1):
            a, b = np.array(spine[i]), np.array(spine[i + 1])
            for k in range(4):
                at = a + (b - a) * (k + 0.5) / 4
                size = 0.95 if 1 <= i <= 4 else 0.62
                part = lb.Mesh()
                chunk(part, tuple(at), (size * 0.75, size * 0.55, 0.55), rng, "bone", rng.uniform(-0.15, 0.15),
                      rng.uniform(-0.25, 0.25), rng.uniform(-0.15, 0.15), 1.0, 3)
                if at[1] > 2.4:
                    move(p.aerial, part, (0.0, 0.0, 0.0))
                else:
                    hard(p, part)
                lb.sweep(p.aerial, [at, at + np.array((0.0, size * 1.5, 0.45))], [size * 0.3, 0.05], 4, "bone", tint=0.9)
        for x, z in ((0.0, -1.0), (0.3, 8.0)):
            solid_chunk(p, (x, 0.55, z), (0.95, 0.85, 1.15), rng, "bone", rng.uniform(0, 3), 0.1, 0.1, 0.9, 3)
        # Ribs: great bows from the spine to the ground, some fallen.
        for i, z in enumerate((-4.0, -0.5, 3.0, 6.5, 9.8)):
            size = 1.0 - 0.14 * abs(i - 1)
            for s in (-1.0, 1.0):
                if (i == 3 and s > 0) or (i == 4 and s < 0):
                    sb.rib(p.decor, (s * 9.0, 0.2, z + 1.0), 2.0, 3.0, 1.2 + s, 0.4, seed + i * 3 + int(s))
                    continue
                # A cage, not a row of legs: out from the spine, down, and in again to the ground.
                top = 9.0 * size
                pts = [(s * 0.6, top - 1.2, z), (s * 3.9 * size, top + 0.5, z + 0.4), (s * 6.0 * size, top * 0.68, z + 1.0),
                       (s * 6.1 * size, top * 0.34, z + 1.5), (s * 4.6 * size, 0.9, z + 1.9), (s * 3.3 * size, -0.3, z + 2.1)]
                lb.sweep(p.aerial, pts, [0.6 * size, 0.56 * size, 0.5 * size, 0.42 * size, 0.3 * size, 0.14], 6, "bone",
                         tint=rng.uniform(0.85, 1.05))
                foot = lb.Mesh()
                lb.sweep(foot, [(s * 3.5 * size, -0.2, z + 2.08), (s * 4.7 * size, 1.1, z + 1.88),
                                (s * 5.6 * size, 2.0, z + 1.7)], [0.3, 0.34, 0.36], 6, "bone")
                hard(p, foot)
        skull_of(p.aerial, (0.8, 0.1, -9.4), 14.0, -math.pi / 2 - 0.2, rng, seed, p)
        solid_chunk(p, (1.0, 0.8, -12.0), (2.0, 1.3, 2.3), rng, "bone", 0.2, 0.1, 0.0, 0.85, 4)
        # The wings, flung out and lying where they fell: past the boxes a walker goes through them, so there they are
        # ankle high. Only the upper arm comes down from the shoulder, and its end is solid where it is in the way.
        for s in (-1.0, 1.0):
            shoulder = np.array((s * 1.0, 7.0, -5.0))
            elbow = np.array((s * 10.5, 0.15, -3.0))
            wrist = np.array((s * 16.0, 0.1, 2.0))
            low = np.array((s * 9.3, 2.2, -3.4))
            lb.sweep(p.aerial, [shoulder, (s * 4.6, 6.8, -4.6), (s * 7.6, 4.6, -3.9), low], [0.62, 0.44, 0.46, 0.52], 6,
                     "bone")
            foot = lb.Mesh()
            lb.sweep(foot, [low, elbow], [0.52, 0.6], 6, "bone")
            hard(p, foot)
            lb.sweep(p.aerial, [elbow, (elbow + wrist) / 2 + (0, 0.05, 0), wrist], [0.42, 0.26, 0.34], 6, "bone", tint=0.95)
            for k in range(4):
                tip = np.array((s * (19.0 - k * 2.6), 0.0, 5.0 + k * 3.4))
                lb.sweep(p.aerial, [wrist, (wrist + tip) / 2 + (0, 0.05, 0), tip], [0.24, 0.16, 0.05], 5, "bone", tint=0.92)
        for i in range(10):
            a = rng.uniform(0, 2 * math.pi)
            sb.feather(p.decor, (rng.uniform(-10, 10), 0.08, rng.uniform(-6, 14)), rng.uniform(2.6, 5.0), a, 0.05, 0.1,
                       seed + 40 + i, tone=0.55)
        litter(sb, p.decor, 0.0, 2.0, 11.0, 70, seed + 60)
        return sb.flat(seed)(f, p)
    return build


def watch(sb, seed):
    """A tower of the ancients, broken off, that the flock has built on for longer than the Commission has been."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        p.structure_pad(0.0, 0.0, 7.5, 7.5)
        for x, z, size, height in ((0.0, 0.0, 9.0, 3.0), (0.0, 0.0, 7.0, 7.0)):
            p.solid_box(x, z, size, size, -0.1, height, "native_stone", bevel=0.3)
        y = 6.8
        for i, (half, tall) in enumerate(((2.9, 4.4), (2.55, 4.0), (2.3, 3.6), (2.0, 2.4))):
            lb.sq_frustum(p.aerial, 0.0, 0.0, y, y + tall, half, half * 0.93, "native_stone", tint=1.0 - 0.04 * (i % 2))
            lb.sq_frustum(p.aerial, 0.0, 0.0, y + tall - 0.45, y + tall, half * 1.14, half * 1.14, "native_stone", tint=1.25)
            y += tall
        for x, z, tall in ((-1.6, -1.6, 4.4), (1.5, -1.5, 2.6), (1.6, 1.4, 1.2)):
            chunk(p.aerial, (x, y + tall * 0.4, z), (0.55, tall * 0.55, 0.55), rng, "native_stone", rng.uniform(-0.3, 0.3), 0.0,
                  rng.uniform(-0.1, 0.1), 1.05, 3)
        for x, z, sx, sz, top in ((-5.6, 4.0, 2.2, 2.2, 4.6), (5.4, -5.0, 2.0, 2.0, 2.4)):
            p.structure_pad(x, z, sx / 2 + 0.3, sz / 2 + 0.3)
            p.solid_box(x, z, sx, sz, -0.1, top, "native_stone", bevel=0.18, worn=True)
        nest = lb.Mesh()
        sb.nest_ring(nest, 0.0, 0.0, 4.6, 1.9, 430, 0.2, seed)
        for i in range(10):
            a = i / 10 * 2 * math.pi
            sb.feather(nest, (4.4 * math.cos(a), 1.0, 4.4 * math.sin(a)), rng.uniform(3.0, 5.2), a, rng.uniform(-0.3, 0.6),
                       rng.uniform(0.6, 1.4), seed + i)
        move(p.aerial, nest, (0.4, y - 0.3, 0.3))
        # Wood that slid off it, caught on the ledges.
        for i in range(30):
            a = rng.uniform(0, 2 * math.pi)
            h = rng.uniform(7.0, y)
            r = 2.9
            sb.twig(p.aerial, (r * math.cos(a), h, r * math.sin(a)),
                    (r * 1.3 * math.cos(a + 0.4), h - rng.uniform(0.4, 2.0), r * 1.3 * math.sin(a + 0.4)), 0.07, rng)
        lb.rubble(p, 0.0, 9.0, 4, 8.0, 2.0, 0.8, 1.5, 0.9)
        litter(sb, p.decor, 0.0, 0.0, 9.0, 60, seed + 60)
        return sb.flat(seed)(f, p)
    return build


def sisters(sb, seed):
    """Three stacks of rock close together, each with its household on top."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for k, (x, z, a, height, lean) in enumerate(((-9.0, -5.0, 4.4, 21.0, (1.4, 0.6)), (6.0, -2.0, 3.6, 27.0, (-0.8, 0.4)),
                                                     (-1.0, 10.0, 3.0, 14.0, (0.4, -1.0)))):
            pillar(p, x, z, a, a * 0.85, height, seed + k * 7, 6.0, 0.66, lean, bed=2.3)
            nest = lb.Mesh()
            sb.nest_ring(nest, 0.0, 0.0, a * 0.85, 0.9, int(40 * a), 0.13, seed + k)
            for i in range(5):
                t = rng.uniform(0, 2 * math.pi)
                sb.feather(nest, (a * 0.8 * math.cos(t), 0.5, a * 0.8 * math.sin(t)), rng.uniform(2.0, 3.6), t,
                           rng.uniform(-0.3, 0.4), rng.uniform(0.8, 1.5), seed + 10 * k + i)
            move(p.aerial, nest, (x + lean[0], height - 0.3, z + lean[1]))
        for x, z, sx, sz, sy in ((12.0, 9.0, 4.0, 3.6, 2.0), (-13.0, 8.0, 3.0, 3.4, 1.6), (10.0, -12.0, 2.4, 2.0, 1.0),
                                 (-3.0, -14.0, 3.2, 2.6, 1.3)):
            p.rock(x, z, sx, sz, sy)
        litter(sb, p.decor, 0.0, 0.0, 14.0, 80, seed + 60)
        return sb.flat(seed)(f, p)
    return build


def blade_rock(sb, seed):
    """One blade of rock, heeled over, twenty metres of beds."""
    def build(f, p):
        pillar(p, -2.0, 0.0, 6.0, 3.2, 26.0, seed, 7.0, 0.34, (9.0, -1.0), bed=2.8)
        pillar(p, -10.5, 4.0, 2.6, 2.0, 12.0, seed + 3, 6.0, 0.42, (3.4, -0.6), bed=2.0)
        pillar(p, 7.0, -5.0, 1.8, 1.6, 7.0, seed + 5, 5.0, 0.5, (1.6, 0.0), bed=1.6)
        for x, z, sx, sz, sy in ((8.0, 7.0, 4.4, 3.0, 1.9), (-11.0, -7.0, 3.4, 3.0, 1.4), (2.0, 9.0, 2.2, 2.6, 1.0)):
            p.rock(x, z, sx, sz, sy)
        return sb.flat(seed)(f, p)
    return build


def giant_pieces(sb, piece):
    piece("arch_5x3_a", (5, 3), 1.0, ["storm_giant_arch"], arch(sb, 6501))
    piece("carcass_4x4_a", (4, 4), 1.0, ["storm_giant_carcass"], carcass(sb, 6511))
    piece("watch_3x3_a", (3, 3), 1.0, ["storm_giant_watch"], watch(sb, 6521))
    piece("sisters_4x4_a", (4, 4), 1.0, ["storm_giant_sisters"], sisters(sb, 6531))
    piece("blade_3x3_a", (3, 3), 1.0, ["storm_giant_blade"], blade_rock(sb, 6541))


# ---------------------------------------------------------------------------------------------------------
# Rock forms strewn over the shelves, in place of most of the needles
# ---------------------------------------------------------------------------------------------------------

def stack(sb, seed, a, height, lean, nest=True):
    """A flat-headed stack with turf, or a nest, on top."""
    def build(f, p):
        pillar(p, 0.0, 0.0, a, a * 0.82, height, seed, min(6.0, height), 0.78, lean, bed=1.7)
        rng = np.random.RandomState(seed + 2)
        if nest:
            ring = lb.Mesh()
            sb.nest_ring(ring, 0.0, 0.0, a * 0.8, 0.6, int(36 * a), 0.1, seed)
            move(p.aerial, ring, (lean[0], height - 0.2, lean[1]))
        else:
            chunk(p.aerial, (lean[0], height, lean[1]), (a * 1.1, 0.45, a * 0.95), rng, "rock", 0.4, 0.06, 0.08, 1.1, 5)
        p.rock(-a * 0.8, a * 0.8, 1.2, 1.1, 0.8)
        return sb.flat(seed)(f, p)
    return build


def tilted(sb, seed):
    """Slabs heaved up out of the shelf, one leaning on the next."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        for k, (x, z, w, h, tilt) in enumerate(((-4.0, 0.0, 3.4, 4.2, 0.6), (-0.4, 0.8, 4.0, 5.4, 0.72), (3.8, 1.2, 3.0, 3.6, 0.82),
                                                (1.0, -5.0, 2.4, 2.0, 0.5))):
            p.structure_pad(x, z, 1.6, w * 0.7)
            for layer, (shift, thick, shade) in enumerate(((-0.45, 0.3, 0.85), (0.1, 0.24, 1.12), (0.55, 0.18, 0.95))):
                solid_chunk(p, (x + shift, h * 0.2, z + 0.2 * layer), (thick, h * 0.34 * (1.0 - 0.12 * layer), w * 0.72), rng,
                            "rock", 0.0, 0.0, -tilt * 0.2, shade, 3)
                chunk(p.aerial, (x + shift + h * 0.22 * tilt, h * (0.56 - 0.06 * layer), z), (thick * 0.85, h * 0.4 - 0.2 * layer,
                      w * (0.66 - 0.09 * layer)), rng, "rock", rng.uniform(-0.1, 0.1), rng.uniform(-0.05, 0.05), -tilt,
                      shade + 0.08, 5)
        p.rock(-6.0, 5.6, 2.4, 2.0, 1.1)
        p.rock(6.4, -4.4, 1.8, 2.0, 0.8)
        return sb.flat(seed)(f, p)
    return build


def bridge_stone(sb, seed):
    """A small eye through a rib of rock."""
    def build(f, p):
        rng = np.random.RandomState(seed)
        pillar(p, -5.0, 0.0, 2.0, 2.2, 6.4, seed, 6.0, 0.7, (0.8, 0.0), bed=1.4)
        pillar(p, 5.0, 0.6, 1.7, 1.9, 5.6, seed + 1, 5.6, 0.7, (-0.7, 0.0), bed=1.4)
        pts = [(-4.6 + 9.2 * i / 10.0, 5.6 - 0.6 * i / 10.0 + 2.6 * math.sin(math.pi * i / 10.0), 0.05 * i) for i in range(11)]
        stone_rib(p.aerial, pts, [1.7 - 0.6 * math.sin(math.pi * i / 10.0) for i in range(11)],
                  [1.1 - 0.45 * math.sin(math.pi * i / 10.0) for i in range(11)], rng)
        p.rock(7.6, -3.0, 2.0, 1.8, 1.0)
        return sb.flat(seed)(f, p)
    return build


def rock_pieces(sb, piece):
    piece("stack_1x1_a", (1, 1), 1.0, ["storm_stack"], stack(sb, 6601, 2.6, 9.0, (0.5, -0.3)))
    piece("stack_1x1_b", (1, 1), 1.0, ["storm_stack"], stack(sb, 6611, 2.0, 6.2, (-0.6, 0.4), False))
    piece("tilted_2x2_a", (2, 2), 1.0, ["storm_stack"], tilted(sb, 6621))
    piece("eye_2x2_a", (2, 2), 1.0, ["storm_eye"], bridge_stone(sb, 6631))


def catalogue(sb, piece):
    land_pieces(sb, piece)
    scene_pieces(sb, piece)
    giant_pieces(sb, piece)
    rock_pieces(sb, piece)
