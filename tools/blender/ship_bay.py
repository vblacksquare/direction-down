"""Builds the hall of the ship the players stand in between two planets, its navigation core
(src/client/ship_bay_view.gd), and exports it as one .glb of mesh nodes, in the measures of src/shared/ship_bay.gd:

    "bay"       the room: terrace, steps and ramps, pit, walls with their machines, the dome's ribs, its armour
                shutters, what hangs from its top, and the shaft under the hatch
    "glass"     the panes of the dome, one surface "ship_window": the game paints space and the planet on it
    "blade_0".. the blades of the hatch, an iris; each slides along its own edge (ship_bay_view.gd)
    "core"      the light in the middle of the closed iris
    "gyro_a", "gyro_b", "gyro_c"  the rings of the gyroscope, each round its own middle, the first the outermost
    "frame"     the screen a player's board stands in, with its arm: its middle is the origin, it looks at Godot +Z
    "table"     the projector over which the game raises the land of the next planet (chart_table.gd)

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/ship_bay.py -- --out mods/core/models [--render picture.png]

Drawn after docs/images/ship/concept.jpg. Godot's x, y, z are Blender's x, z, -y: the players look to +Y. Materials by
meaning: "ship_stone" (dark casting) and "ship_metal" (gunmetal plates) are painted by the game (relic_materials.gd),
"ship_glow" and "hatch_glow" are light. The vertex colours multiply them: dark masses, calm faces, pale edges.
--render also draws the hall as a player sees it, to check the shapes; colours and light are judged in the game only.
"""

import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gun_sight
from gun_sight import DARK, EDGE, FACE, Part

CAST, PLATE, GLOW, HATCH_GLOW, WINDOW = "ship_stone", "ship_metal", "ship_glow", "hatch_glow", "ship_window"
gun_sight.LOOKS.update({CAST: ((0.06, 0.068, 0.08), 0.0), PLATE: ((0.13, 0.14, 0.155), 0.0),
                        GLOW: ((0.4, 0.75, 0.9), 3.0), HATCH_GLOW: ((0.4, 0.75, 0.9), 3.0),
                        WINDOW: ((0.003, 0.005, 0.012), 0.0)})
PIT, DEEP, MID = 0.3, 0.5, 0.82

# As ShipBay.
RADIUS, BAYS, TERRACE, SLOPE_IN, SLOPE_OUT = 12.5, 12, 1.2, 4.98, 7.18
HATCH, SHAFT, GYRO_Z, GYRO = 2.5, 26.0, 7.2, 2.4
TABLE_X, TABLE_Y, TABLE_R, TABLE_TOP = 9.3, -0.9, 1.9, 1.04
PIECES = 24
# The dome: (distance of the middle of its faces from the axis, height), from the top of the walls up.
DOME = ((12.35, 5.9), (11.45, 8.6), (9.1, 11.05), (5.7, 12.9), (2.3, 13.85))
STEPS = 5
# Ramps lie on the slope: the pieces of the floor they take the place of the steps in, two pieces each.
RAMPS = (180, 60, 300)
# Bays (degrees, clockwise from straight ahead) whose panes are behind armour shutters.
SHUT = (210, 240, 270, 300)
BLADES = 8
# Radius of the opening left in the middle of the closed iris, where the core sits.
EYE = 0.26


class Place(Part):
    """A part whose solids are given in the space of `frame`."""

    def __init__(self, name):
        super().__init__(name)
        self.frame = Matrix.Identity(4)

    def solid(self, rings, *args, **more):
        super().solid([[tuple(self.frame @ Vector(p)) for p in ring] for ring in rings], *args, **more)


def facing(degrees, away=0.0, up=0.0):
    """The space of a bay: x to the right for who looks out at its wall, y outwards, z up."""
    a = math.radians(degrees)
    return Matrix(((math.cos(a), math.sin(a), 0.0, away * math.sin(a)),
                   (-math.sin(a), math.cos(a), 0.0, away * math.cos(a)),
                   (0.0, 0.0, 1.0, up), (0.0, 0.0, 0.0, 1.0)))


def at(degrees, away, z):
    a = math.radians(degrees)
    return Vector((math.sin(a) * away, math.cos(a) * away, z))


# --- Shapes ------------------------------------------------------------------

def box(m, x0, x1, y0, y1, z0, z1, mat=PLATE, tone=FACE, bevel=0.03, taper=1.0):
    m.slab([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], z0, z1, mat, tone, bevel, taper, ((x0 + x1) / 2, (y0 + y1) / 2))


def panel(m, x0, x1, z0, z1, y0, y1, cut=0.2, mat=PLATE, tone=FACE, bevel=0.03):
    """An upright plate with cut corners whose face is at y0."""
    c = [(x0 + cut, z0), (x1 - cut, z0), (x1, z0 + cut), (x1, z1 - cut), (x1 - cut, z1), (x0 + cut, z1), (x0, z1 - cut),
         (x0, z0 + cut)]
    m.solid([[(x, y0, z) for x, z in c], [(x, y1, z) for x, z in c]], mat, tone, bevel)


def beam(m, p, q, out, wide, deep, mat=PLATE, tone=FACE, bevel=0.03, wide_end=None, deep_end=None):
    """A bar from p to q; `deep` is measured along `out`, `wide` across."""
    p, q, out = Vector(p), Vector(q), Vector(out)
    along = (q - p).normalized()
    across = along.cross(out).normalized()
    out = across.cross(along).normalized()

    def ring(c, w, d):
        return [tuple(c + across * sx * w / 2 + out * sy * d / 2) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    m.solid([ring(p, wide, deep), ring(q, wide_end or wide, deep_end or deep)], mat, tone, bevel)


def rod(m, p, q, r, n=8, mat=PLATE, tone=FACE, bevel=0.0, r_end=None):
    """A cylinder with flat faces from p to q."""
    p, q = Vector(p), Vector(q)
    along = (q - p).normalized()
    side = along.cross(Vector((0, 0, 1)) if abs(along.z) < 0.9 else Vector((1, 0, 0))).normalized()
    up = along.cross(side)

    def ring(c, radius):
        return [tuple(c + (side * math.cos(math.tau * k / n) + up * math.sin(math.tau * k / n)) * radius) for k in range(n)]
    m.solid([ring(p, r), ring(q, r_end or r)], mat, tone, bevel)


def joint(m, c, along, r, thick, mat=PLATE, n=10):
    """A round pivot as the walker's: a dark drum with a paler cap at each end."""
    c, along = Vector(c), Vector(along).normalized()
    rod(m, c - along * thick / 2, c + along * thick / 2, r, n, CAST, DARK, 0.03)
    rod(m, c - along * (thick / 2 + 0.05), c + along * (thick / 2 + 0.05), r * 0.62, n, mat, FACE, 0.025)


def cable(m, p, q, sag, r=0.05, parts=6, tone=DEEP, n=6):
    """A cable hanging from p to q."""
    p, q = Vector(p), Vector(q)
    points = [p.lerp(q, k / parts) - Vector((0, 0, sag * 4 * (k / parts) * (1 - k / parts))) for k in range(parts + 1)]
    for a, b in zip(points, points[1:]):
        more = (b - a).normalized() * r * 0.4
        rod(m, a - more, b + more, r, n, CAST, tone)


def piston(m, p, q, r=0.11, share=0.55):
    """A hydraulic cylinder at p with its bright rod reaching q."""
    p, q = Vector(p), Vector(q)
    mid = p.lerp(q, share)
    rod(m, p, mid, r, 8, CAST, DARK, 0.02)
    rod(m, mid - (q - p).normalized() * 0.06, mid + (q - p).normalized() * 0.05, r * 1.2, 8, PLATE, FACE, 0.015)
    rod(m, mid, q, r * 0.5, 8, PLATE, EDGE)


def arc_piece(m, r0, r1, a0, a1, z0, z1, mat=PLATE, tone=FACE, bevel=0.03, z0_in=None, z1_in=None):
    """A flat-sided piece of a ring between two angles (degrees); the inner edge may lie at other heights."""
    low_in = z0 if z0_in is None else z0_in
    high_in = z1 if z1_in is None else z1_in
    low = [at(a0, r0, low_in), at(a0, r1, z0), at(a1, r1, z0), at(a1, r0, low_in)]
    high = [at(a0, r0, high_in), at(a0, r1, z1), at(a1, r1, z1), at(a1, r0, high_in)]
    m.solid([[tuple(p) for p in low], [tuple(p) for p in high]], mat, tone, bevel)


def gapped(r, a0, a1, gap):
    """The angles a0..a1 drawn in so that at radius r a joint of `gap` metres is left."""
    d = math.degrees(gap / 2 / r)
    return a0 + d, a1 - d


# --- The floor ---------------------------------------------------------------

def is_ramp(piece):
    middle = (piece + 0.5) * 360 / PIECES
    return any(abs((middle - r + 180) % 360 - 180) < 14.9 for r in RAMPS)


def grate(m, r0, r1, a0, a1, z):
    """A dark opening under bars."""
    arc_piece(m, r0, r1, a0, a1, z - 0.3, z - 0.12, CAST, PIT, 0)
    arc_piece(m, r0, r0 + 0.12, a0, a1, z - 0.2, z, PLATE, DARK, 0.02)
    arc_piece(m, r1 - 0.12, r1, a0, a1, z - 0.2, z, PLATE, DARK, 0.02)
    bars = 7
    for k in range(bars + 1):
        a = a0 + (a1 - a0) * k / bars
        d = math.degrees(0.035 / r0)
        a = min(max(a, a0 + d), a1 - d)
        arc_piece(m, r0 + 0.1, r1 - 0.1, a - d, a + d, z - 0.1, z - 0.005, PLATE, MID, 0)


def bolts(m, r0, r1, a0, a1, z):
    """A flat bolt in each corner of a plate of the floor."""
    for r in (r0 + 0.17, r1 - 0.17):
        d = math.degrees(0.17 / r)
        for a in (a0 + d, a1 - d):
            rod(m, at(a, r, z - 0.02), at(a, r, z + 0.012), 0.045, 6, CAST, DARK)


def tread(m, r0, r1, a0, a1, z):
    """A dark plate let into another one, with short ribs across it that boots hold on to."""
    arc_piece(m, r0, r1, a0, a1, z - 0.05, z + 0.006, CAST, FACE, 0)
    rows, across = 5, 6
    for k in range(rows):
        r = r0 + (r1 - r0) * (k + 0.5) / rows
        for j in range(across):
            a = a0 + (a1 - a0) * (j + (0.3 if k % 2 else 0.7)) / across
            d = math.degrees(0.075 / r)
            arc_piece(m, r - 0.022, r + 0.022, a - d, a + d, z, z + 0.02, PLATE, MID, 0)


def terrace(m):
    step = 360 / PIECES
    for i in range(PIECES):
        a0, a1 = i * step, (i + 1) * step
        arc_piece(m, SLOPE_OUT - 0.3, RADIUS + 1.6, a0, a1, 0.7, TERRACE - 0.09, CAST, DEEP, 0)
        # The lip: a pale heavy edge; on the ramps the plate of the ramp runs up to it.
        b0, b1 = gapped(7.2, a0, a1, 0.05)
        edge = SLOPE_OUT if is_ramp(i) else SLOPE_IN + 0.44 * STEPS - 0.22
        arc_piece(m, edge, 7.72, b0, b1, TERRACE - 0.28, TERRACE, PLATE, EDGE if not is_ramp(i) else MID, 0.03)
        tones = (FACE, MID, 0.88, 0.78)
        b0, b1 = gapped(9.0, a0, a1, 0.06)
        if i % 6 == 2 and not is_ramp(i):
            grate(m, 7.78, 9.9, b0, b1, TERRACE)
        else:
            arc_piece(m, 7.78, 9.9, b0, b1, TERRACE - 0.2, TERRACE, PLATE, tones[(i * 3) % 4], 0.025)
            bolts(m, 7.78, 9.9, b0, b1, TERRACE)
            if i % 6 in (0, 5):
                tread(m, 8.3, 9.4, b0 + 2.4, b1 - 2.4, TERRACE)
        # A channel with cables in it runs round the terrace, under narrow covers.
        arc_piece(m, 9.96, 10.5, a0, a1, TERRACE - 0.3, TERRACE - 0.16, CAST, PIT, 0)
        if i % 2 == 0:
            arc_piece(m, 9.98, 10.48, *gapped(10.2, a0, a1, 0.08), TERRACE - 0.12, TERRACE, PLATE, DARK, 0.02)
        else:
            for k, r in enumerate((10.08, 10.23, 10.38)):
                rod(m, at(a0, r, TERRACE - 0.12), at(a1, r, TERRACE - 0.12), 0.055, 6, CAST, (0.62, 0.45, 0.55)[k])
        b0, b1 = gapped(11.5, a0, a1, 0.06)
        arc_piece(m, 10.56, RADIUS + 0.2, b0, b1, TERRACE - 0.2, TERRACE, PLATE, tones[(i * 5 + 1) % 4], 0.025)
        bolts(m, 10.56, 12.2, b0, b1, TERRACE)


def steps(m):
    step = 360 / PIECES
    tread = (SLOPE_OUT - SLOPE_IN) / STEPS
    rise = TERRACE / STEPS
    for i in range(PIECES):
        a0, a1 = i * step, (i + 1) * step
        if is_ramp(i):
            # The solid slope itself, with cross ribs and a kerb at the outer side of the pair.
            first = is_ramp(i + 1) if i + 1 < PIECES else is_ramp(0)
            b0, b1 = gapped(6.0, a0, a1, 0.03)
            arc_piece(m, SLOPE_IN, SLOPE_OUT, b0, b1, TERRACE - 0.3, TERRACE + 0.002, PLATE, MID, 0.02, -0.25, 0.002)
            for k in range(1, 7):
                r = SLOPE_IN + (SLOPE_OUT - SLOPE_IN) * k / 7
                z = TERRACE * k / 7
                arc_piece(m, r - 0.03, r + 0.03, b0 + (2 if first else 0.4), b1 - (0.4 if first else 2), z - 0.05, z + 0.03,
                          PLATE, EDGE, 0, z - 0.08, z)
            a = a0 if first else a1
            d = 1.1 if first else -1.1
            arc_piece(m, SLOPE_IN - 0.05, SLOPE_OUT + 0.1, *sorted((a - d * 0.4, a + d)), TERRACE - 0.3, TERRACE + 0.14, CAST,
                      FACE, 0.03, -0.25, 0.14)
            continue
        for k in range(1, STEPS):
            r = SLOPE_IN + tread * (k - 0.5)
            b0, b1 = gapped(r, a0, a1, 0.02)
            arc_piece(m, r + 0.07, r + tread + 0.2, b0, b1, rise * (k - 1) - 0.1, rise * k - 0.05, CAST, DEEP, 0)
            arc_piece(m, r, r + tread + 0.06, b0, b1, rise * k - 0.075, rise * k, PLATE, FACE if k % 2 else MID, 0.02)
        r = SLOPE_IN + tread * (STEPS - 0.5)
        arc_piece(m, r + 0.07, r + 0.6, a0, a1, rise * (STEPS - 1) - 0.1, TERRACE - 0.2, CAST, DEEP, 0)
    # Small lights in the risers.
    for degrees in range(15, 360, 30):
        if not is_ramp(degrees * PIECES // 360) and not is_ramp(degrees * PIECES // 360 - 1):
            for k in (1, 3):
                m.frame = facing(degrees + 7.5, (SLOPE_IN + tread * (k + 0.5)) * math.cos(math.radians(7.5)) + 0.05)
                box(m, -0.14, 0.14, 0.0, 0.06, rise * k + 0.07, rise * k + 0.115, GLOW, bevel=0)
    m.frame = Matrix.Identity(4)


def pit(m):
    step = 360 / PIECES
    for i in range(PIECES):
        a0, a1 = i * step, (i + 1) * step
        arc_piece(m, HATCH + 0.9, SLOPE_IN + 0.5, a0, a1, -0.6, -0.26, CAST, DEEP, 0)
        b0, b1 = gapped(4.4, a0, a1, 0.05)
        if i % 4 == 1:
            grate(m, 3.62, SLOPE_IN + 0.25, b0, b1, 0.0)
        else:
            arc_piece(m, 3.62, SLOPE_IN + 0.25, b0, b1, -0.2, 0.0, PLATE, (MID, 0.88, 0.76)[i % 3], 0.025)
            bolts(m, 3.62, SLOPE_IN, b0, b1, 0.0)
        # The ring the blades go under: heavy blocks, light in every other one, a clamp over each joint.
        b0, b1 = gapped(3.0, a0, a1, 0.03)
        if i % 2 == 0:
            arc_piece(m, HATCH, 3.56, b0, b1, -0.2, 0.012, PLATE, EDGE, 0.03)
        else:
            arc_piece(m, HATCH, 2.98, b0, b1, -0.2, 0.012, PLATE, FACE, 0.03)
            arc_piece(m, 3.22, 3.56, b0, b1, -0.2, 0.012, PLATE, FACE, 0.03)
            arc_piece(m, 2.95, 3.25, a0, a1, -0.2, -0.06, CAST, PIT, 0)
            arc_piece(m, 3.02, 3.18, b0 + 1.0, b1 - 1.0, -0.1, 0.002, HATCH_GLOW, bevel=0)
    for k in range(BLADES):
        a = 360 * (k + 0.5) / BLADES
        m.frame = facing(a)
        box(m, -0.2, 0.2, 2.62, 3.42, -0.1, 0.02, CAST, DARK, 0.03, 0.9)
    m.frame = Matrix.Identity(4)


def shaft(m):
    """What one sees falling: dark walls with rings of light, and the glow of the air below."""
    step = 360 / PIECES
    for i in range(PIECES):
        a0, a1 = i * step, (i + 1) * step
        arc_piece(m, HATCH, HATCH + 0.5, a0, a1, -SHAFT, -0.35, CAST, DEEP, 0)
        for k in range(6):
            z = -2.6 - 3.6 * k
            arc_piece(m, HATCH - 0.16, HATCH + 0.1, a0, a1, z - 0.5, z, PLATE, DARK, 0)
            if i % 3 != 0:
                arc_piece(m, HATCH - 0.07, HATCH + 0.1, a0, a1, z - 0.75, z - 0.62, HATCH_GLOW, bevel=0)
    m.slab([tuple(at(i * step, HATCH + 0.4, 0)[:2]) for i in range(PIECES)], -SHAFT - 0.3, -SHAFT, HATCH_GLOW)


# --- The walls ---------------------------------------------------------------

def pillar(m, degrees):
    """Between two bays: a heavy foot, a shaft of plates, and the round joint the dome's rib turns in."""
    corner = RADIUS / math.cos(math.pi / BAYS)
    m.frame = facing(degrees, corner)
    box(m, -0.62, 0.62, -0.5, 0.9, TERRACE - 0.1, TERRACE + 0.75, CAST, DARK, 0.06, 0.94)
    box(m, -0.44, 0.44, -0.36, 0.9, TERRACE + 0.6, 5.35, CAST, FACE, 0.05)
    # The plates on it, a gap between them, the upper one stepped back.
    panel(m, -0.34, 0.34, TERRACE + 0.95, 3.1, -0.47, -0.3, 0.1, PLATE, FACE, 0.035)
    panel(m, -0.34, 0.34, 3.22, 4.7, -0.43, -0.3, 0.1, PLATE, MID, 0.035)
    box(m, -0.07, 0.07, -0.485, -0.44, 2.2, 2.75, GLOW, bevel=0)
    for side in (-1, 1):
        rod(m, (0.53 * side, -0.1, TERRACE + 0.7), (0.53 * side, -0.1, 5.2), 0.07, 6, CAST, DARK)
        box(m, 0.36 * side - 0.1, 0.36 * side + 0.1, -0.42, -0.2, TERRACE + 0.72, TERRACE + 0.98, PLATE, EDGE, 0.03)
    # The shoulder leans in under the cornice.
    m.solid([[(x, y, z) for x, y in ((-0.52, a), (0.52, a), (0.52, 0.9), (-0.52, 0.9))] for z, a in ((4.75, -0.4), (5.6, -0.95))],
            PLATE, FACE, 0.05)
    joint(m, (0.0, -0.72, 5.98), (1, 0, 0), 0.4, 0.98)
    m.frame = Matrix.Identity(4)


def bay_wall(m, degrees):
    """The wall between two pillars: an alcove with machines in it, plates over them and pipes under the cornice."""
    m.frame = facing(degrees, RADIUS)
    w = RADIUS * math.tan(math.pi / BAYS)
    x = w - 0.5
    box(m, -w - 0.4, w + 0.4, 1.0, 1.5, TERRACE - 0.2, 6.2, CAST, DEEP, 0)
    # The sill in front and the head of the alcove.
    box(m, -x, x, 0.02, 0.36, TERRACE - 0.1, TERRACE + 0.16, CAST, DARK, 0.03)
    box(m, -x - 0.1, x + 0.1, 0.1, 1.1, 5.12, 5.7, CAST, DARK, 0.05)
    for k, (z, r) in enumerate(((4.93, 0.1), (4.7, 0.075), (4.53, 0.06))):
        rod(m, (-x - 0.2, 0.42 + 0.03 * k, z), (x + 0.2, 0.42 + 0.03 * k, z), r, 8, CAST, (FACE, DARK, DEEP)[k])
    for side in (-1.1, 1.3):
        box(m, side - 0.09, side + 0.09, 0.26, 0.62, 4.42, 5.14, PLATE, MID, 0.025)
    kind = int(degrees // 30) % 12
    # Cables slung from pillar to pillar.
    if kind % 3 != 0:
        for k in range(3):
            cable(m, (-x - 0.1, 0.16 + 0.05 * k, 5.0 - 0.1 * k), (x * (0.2 + 0.4 * k), 0.16 + 0.05 * k, 5.05), 0.3 + 0.14 * k, 0.035,
                  7, (0.55, DEEP, 0.42)[k])
    if kind in (0, 6):
        gate(m, x)
    else:
        # Three plates of the wall, their joints wide.
        lean = 0.35 if kind % 2 else -0.35
        panel(m, -x, lean - 0.05, 2.6, 4.45, 0.62, 1.1, 0.22, PLATE, MID, 0.04)
        panel(m, lean + 0.05, x, 2.6, 4.45, 0.62, 1.1, 0.22, PLATE, FACE, 0.04)
        for k in range(5):
            z = 3.0 + 0.2 * k
            box(m, lean + 0.7, x - 0.6, 0.58, 0.7, z, z + 0.09, CAST, PIT, 0)
        (racks, consoles, pumps)[kind % 3](m, x)
    m.frame = Matrix.Identity(4)


def gate(m, x):
    """A sealed door: a heavy frame with cut corners, two leaves that lock into a round bolt."""
    for side in (-1, 1):
        c = [(1.95, 1.2), (2.65, 1.2), (2.65, 5.1), (1.6, 5.1), (1.35, 4.55), (1.95, 3.9)]
        m.solid([[(px * side, y, z) for px, z in c] for y in (0.2, 1.1)], CAST, FACE, 0.06)
        c = [(0.03, 1.22), (1.93, 1.22), (1.93, 3.86), (1.3, 4.5), (0.03, 4.5)]
        m.solid([[(px * side, y, z) for px, z in c] for y in (0.62, 1.1)], PLATE, MID, 0.045)
        beam(m, (0.62 * side, 0.6, 3.0), (1.75 * side, 0.6, 3.95), (0, -1, 0), 0.24, 0.16, PLATE, FACE, 0.03)
        beam(m, (0.62 * side, 0.6, 2.5), (1.75 * side, 0.6, 1.5), (0, -1, 0), 0.24, 0.16, PLATE, FACE, 0.03)
        panel(m, *sorted((2.1 * side, 2.5 * side)), 2.3, 3.0, 0.14, 0.3, 0.06, CAST, DARK, 0.02)
        box(m, *sorted((2.2 * side, 2.4 * side)), 0.12, 0.2, 2.62, 2.8, GLOW, bevel=0)
    rod(m, (0, 0.45, 2.75), (0, 0.8, 2.75), 0.62, 12, CAST, DARK, 0.04)
    rod(m, (0, 0.38, 2.75), (0, 0.6, 2.75), 0.42, 12, PLATE, FACE, 0.04)
    box(m, -0.5, 0.5, 0.05, 0.4, 4.62, 5.08, PLATE, EDGE, 0.05)
    box(m, -0.36, 0.36, 0.02, 0.1, 4.8, 4.88, GLOW, bevel=0)


def racks(m, x):
    """Racks of the core's machines, rows of small lights in them."""
    for k, cx in enumerate((-1.75, -0.6, 0.55, 1.7)):
        if cx + 0.5 > x:
            continue
        tall = (2.42, 2.3, 2.42, 2.05)[k]
        box(m, cx - 0.5, cx + 0.5, 0.2, 1.0, TERRACE + 0.02, tall, CAST, (FACE, DARK, FACE, DARK)[k], 0.045)
        for j in range(4):
            z = TERRACE + 0.24 + 0.24 * j
            if z + 0.2 < tall:
                box(m, cx - 0.38, cx + 0.38, 0.16, 0.3, z, z + 0.17, PLATE, MID, 0.018)
                if (j + k) % 2 == 0:
                    box(m, cx - 0.3 + 0.13 * k, cx - 0.16 + 0.13 * k, 0.145, 0.2, z + 0.06, z + 0.1, GLOW, bevel=0)


def consoles(m, x):
    """Three desks side by side with a lit pane in each."""
    for k, cx in enumerate((-1.4, 0.0, 1.4)):
        c = [(0.12, TERRACE + 0.02), (1.0, TERRACE + 0.02), (1.0, 2.5), (0.62, 2.5), (0.5, 2.02), (0.02, 1.86)]
        m.solid([[(px, y, z) for y, z in c] for px in (cx - 0.62, cx + 0.62)], CAST if k == 1 else PLATE, DARK if k == 1 else MID, 0.04)
        # The pane lies on the slope of the desk.
        beam(m, (cx - 0.4, 0.25, 1.955), (cx + 0.4, 0.25, 1.955), (0, -0.32, 0.95), 0.3, 0.02, GLOW if k != 1 else PLATE, FACE, 0)
        for j in range(3):
            rod(m, (cx - 0.3 + 0.3 * j, 0.54, 2.2), (cx - 0.3 + 0.3 * j, 0.5, 2.21), 0.045, 6, PLATE, EDGE)


def pumps(m, x):
    """Drums lying in cradles, joined by pipes."""
    for k, cx in enumerate((-1.45, 1.35)):
        rod(m, (cx - 0.85, 0.62, 1.86), (cx + 0.85, 0.62, 1.86), 0.46, 12, PLATE, (FACE, MID)[k], 0.04)
        for e in (-0.72, 0.0, 0.72):
            rod(m, (cx + e - 0.07, 0.62, 1.86), (cx + e + 0.07, 0.62, 1.86), 0.51, 12, CAST, DARK, 0.02)
        for e in (-0.5, 0.5):
            box(m, cx + e - 0.14, cx + e + 0.14, 0.2, 1.0, TERRACE, 1.6, CAST, DARK, 0.03)
        rod(m, (cx, 0.66, 2.3), (cx, 0.66, 4.6), 0.09, 8, CAST, MID)
    rod(m, (-0.6, 0.5, 1.75), (0.5, 0.5, 1.75), 0.13, 8, CAST, FACE)
    box(m, -0.24, 0.14, 0.2, 0.62, 1.56, 2.0, PLATE, EDGE, 0.04)
    box(m, -0.14, 0.04, 0.17, 0.25, 1.82, 1.88, GLOW, bevel=0)


def cornice(m):
    """The heavy ring the walls end in and the dome stands on."""
    for i in range(BAYS):
        middle = i * 360 / BAYS
        a0, a1 = middle - 15, middle + 15
        grow = 1 / math.cos(math.pi / BAYS)
        arc_piece(m, 12.15 * grow, 14.2 * grow, a0, a1, 5.62, 6.1, CAST, DARK, 0)
        m.frame = facing(middle, 12.15)
        w = 12.15 * math.tan(math.pi / BAYS)
        for k, (x0, x1) in enumerate(((-w + 0.62, -0.95), (-0.85, 0.85), (0.95, w - 0.62))):
            box(m, x0, x1, -0.16 if k == 1 else -0.08, 0.5, 5.56, 6.02, PLATE, (MID, EDGE, FACE)[(k + i) % 3], 0.045)
        box(m, -0.5, 0.5, -0.185, -0.1, 5.76, 5.81, GLOW, bevel=0)
        m.frame = Matrix.Identity(4)


# --- The dome ----------------------------------------------------------------

def corner(k, degrees):
    """The dome's knot on ring `k` at that angle, where two bays meet."""
    r, z = DOME[k]
    return at(degrees, r / math.cos(math.pi / BAYS), z)


def dome(m):
    for i in range(BAYS):
        a = i * 360 / BAYS + 15
        out = at(a, 1, 0)
        for k in range(len(DOME) - 1):
            p, q = corner(k, a), corner(k + 1, a)
            normal = (out + Vector((0, 0, 0.35 + 0.3 * k))).normalized()
            wide = 0.42 - 0.06 * k
            beam(m, p - normal * 0.12, q - normal * 0.12, normal, wide, 0.42 - 0.05 * k, CAST, FACE, 0.045)
            beam(m, p.lerp(q, 0.12) - normal * 0.36, p.lerp(q, 0.88) - normal * (0.34 - 0.03 * k), normal, wide * 0.55, 0.1, PLATE,
                 EDGE, 0.03)
            # Round every knot: a flat drum of steel.
            if k > 0:
                rod(m, p - normal * 0.44, p + normal * 0.05, 0.4 - 0.05 * k, 10, PLATE, FACE, 0.04)
                rod(m, p - normal * 0.5, p - normal * 0.4, 0.2 - 0.02 * k, 10, CAST, DARK, 0.02)
        for k in range(1, len(DOME)):
            p, q = corner(k, a - 30), corner(k, a)
            mid = (p + q) / 2
            normal = (Vector((mid.x, mid.y, 0)).normalized() + Vector((0, 0, 0.35 + 0.3 * k))).normalized()
            beam(m, p - normal * 0.1, q - normal * 0.1, normal, 0.26 - 0.02 * k, 0.3, CAST, MID, 0.035)
        # Braces: they make triangles of the panes.
        for k in range(3):
            low0, low1, high0, high1 = corner(k, a - 30), corner(k, a), corner(k + 1, a - 30), corner(k + 1, a)
            foot, head = (low0 + low1) / 2, (high0 + high1) / 2
            normal = (Vector((foot.x, foot.y, 0)).normalized() + Vector((0, 0, 0.5 + 0.3 * k))).normalized()
            thin = 0.15 - 0.02 * k
            if k % 2 == 0:
                bars = ((foot, high0), (foot, high1))
            else:
                bars = ((head, low0), (head, low1))
            for p, q in bars:
                beam(m, p - normal * 0.08, q - normal * 0.08, normal, thin, 0.18, CAST, DARK, 0.02)
            knot = foot if k % 2 == 0 else head
            if k > 0:
                rod(m, knot - normal * 0.26, knot + normal * 0.05, 0.22, 8, PLATE, MID, 0.03)


def glass():
    """The panes, flat, seen from inside, up to the ring at the top."""
    m = Place("glass")
    faces = []
    for i in range(BAYS):
        a = i * 360 / BAYS + 15
        for k in range(len(DOME) - 1):
            quad = [corner(k, a - 30), corner(k, a), corner(k + 1, a), corner(k + 1, a - 30)]
            faces.append([tuple(p + Vector((p.x, p.y, 0)).normalized() * 0.03) for p in quad])
    index = m._slot(WINDOW)
    for quad in faces:
        f = m.bm.faces.new([m.bm.verts.new(p) for p in quad])
        f.material_index = index
        f[m.tone] = 1.0
        f.normal_update()
        if f.normal.dot(Vector((quad[0][0], quad[0][1], 0))) > 0:
            f.normal_flip()
    return m


def shutters(m):
    """Armour over the panes of some bays: petals that lap over each other, held by pistons, none shut all the way."""
    for n, degrees in enumerate(SHUT):
        a0, a1 = degrees - 15, degrees + 15
        for k in range(3):
            share = ((1.0, 0.8, 0.0), (1.0, 1.0, 0.45), (1.0, 1.0, 0.7), (1.0, 0.62, 0.0))[n][k]
            if share == 0.0:
                continue
            p0, p1, q0, q1 = corner(k, a0), corner(k, a1), corner(k + 1, a0), corner(k + 1, a1)
            q0, q1 = p0.lerp(q0, share), p1.lerp(q1, share)
            mid = (p0 + p1) / 2
            normal = (Vector((mid.x, mid.y, 0)).normalized() + Vector((0, 0, 0.35 + 0.3 * k))).normalized()
            for side in (0, 1):
                u0, u1 = (0.04, 0.485) if side == 0 else (0.515, 0.96)
                drop = 0.0 if (side + n + k) % 2 == 0 else 0.12
                inner = -normal * (0.26 + 0.14 * k + 0.05 * side)
                low0, low1 = p0.lerp(p1, u0), p0.lerp(p1, u1)
                high0, high1 = q0.lerp(q1, u0), q0.lerp(q1, u1)
                cut = 0.22
                shape = [low0.lerp(high0, 0.03), low1.lerp(high1, 0.03), low1.lerp(high1, 0.97 - drop - (cut if side else 0)),
                         high1.lerp(high0, 0.25 if side else 0.0).lerp(low1, drop), high0.lerp(high1, 0.0 if side else 0.25).lerp(low0, drop),
                         low0.lerp(high0, 0.97 - drop - (0 if side else cut))]
                m.solid([[tuple(p + inner) for p in shape], [tuple(p + inner + normal * 0.14) for p in shape]], PLATE,
                        (FACE, MID, 0.76)[(n + k + side) % 3], 0.04)
                # A rib pressed into the plate.
                beam(m, low0.lerp(low1, 0.5).lerp(high0.lerp(high1, 0.5), 0.16) + inner, low0.lerp(low1, 0.5).lerp(
                    high0.lerp(high1, 0.5), 0.78 - drop) + inner, normal, 0.3, 0.12, CAST, DARK, 0.03)
            # The piston that holds the petal, from the knot below.
            edge = p1.lerp(q1, 0.05) - normal * 0.62
            piston(m, edge, p1.lerp(q1, 0.75) - normal * 0.5, 0.1)


def crown(m):
    """The ring at the top of the dome, the hub in it, what hangs from it: the gyroscope's stem and a folded arm."""
    r, z = DOME[-1]
    for i in range(BAYS):
        a = i * 30
        arc_piece(m, r - 0.35, r + 0.25, a - 14.6, a + 14.6, z - 0.34, z + 0.2, PLATE, EDGE if i % 2 else FACE, 0.05)
    rod(m, (0, 0, z - 0.05), (0, 0, z + 0.5), r, 24, CAST, DEEP)
    rod(m, (0, 0, z - 0.45), (0, 0, z + 0.1), 1.25, 12, CAST, DARK, 0.06)
    rod(m, (0, 0, z - 0.8), (0, 0, z - 0.3), 0.72, 12, PLATE, FACE, 0.05)
    top = GYRO_Z + GYRO
    rod(m, (0, 0, top + 0.75), (0, 0, z - 0.7), 0.16, 8, CAST, FACE)
    rod(m, (0, 0, top + 1.5), (0, 0, top + 1.75), 0.3, 10, PLATE, MID, 0.03)
    # The motor the outer ring turns in.
    rod(m, (0, 0, top + 0.28), (0, 0, top + 0.8), 0.42, 10, PLATE, FACE, 0.05)
    rod(m, (0, 0, top + 0.12), (0, 0, top + 0.32), 0.3, 10, CAST, DARK, 0.03)
    for k in range(3):
        a = 40 + 120 * k
        box_at = at(a, 0.42, top + 0.52)
        m.frame = facing(a)
        box(m, -0.05, 0.05, 0.4, 0.43, top + 0.5, top + 0.58, GLOW, bevel=0)
        m.frame = Matrix.Identity(4)
        cable(m, at(a + 40, 1.0, z - 0.4), box_at, 0.5, 0.045, 7)
    # The folded arm of the crown, for the work on the gyroscope.
    a = 38
    side = at(a + 90, 1, 0)
    base = at(a, 2.0, z - 0.35)
    elbow = at(a, 4.35, 11.2)
    wrist = at(a, 3.55, 9.35)
    rod(m, base + Vector((0, 0, 0.3)), base - Vector((0, 0, 0.25)), 0.42, 10, PLATE, FACE, 0.05)
    joint(m, base - Vector((0, 0, 0.42)), side, 0.3, 0.62)
    beam(m, base - Vector((0, 0, 0.42)), elbow, side, 0.4, 0.34, PLATE, FACE, 0.05, 0.3, 0.28)
    joint(m, elbow, side, 0.27, 0.56)
    beam(m, elbow, wrist, side, 0.3, 0.26, PLATE, MID, 0.045, 0.2, 0.2)
    joint(m, wrist, side, 0.17, 0.36)
    piston(m, base.lerp(elbow, 0.3) + Vector((0, 0, -0.32)), elbow.lerp(wrist, 0.3) + at(a, -0.18, 0), 0.07)
    for k in (-1, 0, 1):
        tip = wrist + at(a, -0.1 + 0.22 * k, -0.62) + side * 0.1 * (1 if k else -1)
        knee = wrist + at(a, 0.24 * k, -0.28) + side * 0.12 * (1 if k else -1)
        beam(m, wrist, knee, side, 0.1, 0.1, CAST, FACE, 0.015)
        beam(m, knee, tip, side, 0.09, 0.09, PLATE, EDGE, 0.015, 0.04, 0.04)
    cable(m, base + side * 0.25, elbow + side * 0.2, 0.35, 0.04, 6)


def bay():
    m = Place("bay")
    terrace(m)
    steps(m)
    pit(m)
    shaft(m)
    for i in range(BAYS):
        bay_wall(m, i * 30)
        pillar(m, i * 30 + 15)
    cornice(m)
    dome(m)
    shutters(m)
    crown(m)
    return m


# --- What moves --------------------------------------------------------------

def blade(k):
    """One blade of the iris. Its two edges lie on two of the lines that touch the eye in the middle; it slides along
    the first of them, away from the eye, and so parts from both neighbours without ever cutting them."""
    m = Place("blade_%d" % k)
    m.frame = Matrix.Rotation(math.tau * k / BLADES, 4, "Z")
    turn = math.tau / BLADES

    def line(n, s):
        """A point of the line number n that touches the eye, s metres from where it does."""
        a = turn * n
        return Vector((EYE * math.cos(a) - s * math.sin(a), EYE * math.sin(a) + s * math.cos(a)))
    half = EYE * math.tan(turn / 2)
    tip = line(0, half)  # where line 0 and line 1 cross: the corner of the eye
    far = HATCH + 0.12

    def reach(n, start):
        s = start
        while line(n, s).length < far:
            s += 0.01
        return line(n, s)
    a, b = reach(0, half), reach(1, 0.0)
    rim = [a]
    angle0, angle1 = math.atan2(a.y, a.x), math.atan2(b.y, b.x)
    if angle1 < angle0:
        angle1 += math.tau
    for j in range(1, 4):
        t = angle0 + (angle1 - angle0) * j / 4
        rim.append(Vector((math.cos(t), math.sin(t))) * far)
    rim.append(b)
    low = line(1, -half)
    outline = [low] + rim
    middle = sum(outline, Vector((0, 0))) / len(outline)
    shrunk = [p + (middle - p).normalized() * 0.012 for p in outline]
    m.slab([tuple(p) for p in shrunk], -0.17, -0.035, PLATE, (FACE, MID)[k % 2], 0.028)
    # Its own rib and the thread of light along the edge it slides on.
    inner = [middle.lerp(p, 0.62) for p in outline]
    m.slab([tuple(p) for p in inner], -0.06, -0.012, CAST, DARK, 0.02, 0.96, tuple(middle))
    along = (a - tip).normalized()
    into = Vector((-along.y, along.x))
    if into.dot(middle - tip) < 0:
        into = -into
    m.strip(tuple(tip + along * 0.22 + into * 0.09), tuple(tip + along * 1.95 + into * 0.09), 0.055, -0.06, -0.026, HATCH_GLOW)
    return m


def core():
    m = Place("core")
    m.slab([(math.cos(math.tau * i / 16) * 0.42, math.sin(math.tau * i / 16) * 0.42) for i in range(16)], -0.3, -0.12, HATCH_GLOW)
    return m


def hoop(m, r, wide, thick, axis):
    """A ring of the gyroscope round its origin: a heavy band with raised plates, small lights and a bearing at each end
    of the axis the next ring inside turns on (given in the ring's own plane, degrees). It lies in the plane z = 0."""
    n = 32
    for i in range(n):
        a0, a1 = i * 360 / n, (i + 1) * 360 / n
        arc_piece(m, r - thick, r, a0, a1, -wide / 2, wide / 2, CAST, FACE, 0)
        if i % 4 != 0:
            for side in (-1, 1):
                z = sorted((side * wide * 0.5, side * (wide * 0.5 + 0.035)))
                arc_piece(m, r - thick * 0.82, r - thick * 0.18, a0 + 0.6, a1 - 0.6, z[0], z[1], PLATE, EDGE, 0.012)
            arc_piece(m, r - 0.01, r + 0.035, a0 + 0.6, a1 - 0.6, -wide * 0.32, wide * 0.32, PLATE, MID, 0.012)
        elif i % 8 == 0:
            arc_piece(m, r - 0.02, r + 0.02, a0 + 3.5, a1 - 3.5, -wide * 0.16, wide * 0.16, GLOW, bevel=0)
            arc_piece(m, r - thick - 0.02, r - thick + 0.02, a0 + 3.5, a1 - 3.5, -wide * 0.16, wide * 0.16, GLOW, bevel=0)
    for end in (axis, axis + 180):
        out = at(end, 1, 0)
        rod(m, out * (r - thick - 0.16), out * (r + 0.1), wide * 0.72, 10, PLATE, FACE, 0.03)
        rod(m, out * (r - thick - 0.24), out * (r - thick - 0.1), wide * 0.42, 10, CAST, DARK, 0.02)


def gyro():
    """The outer ring stands upright and turns with its motor; the second turns on the first's level axis, the third on
    an axis across that of the second."""
    a, b, c = Place("gyro_a"), Place("gyro_b"), Place("gyro_c")
    # Upright, its middle axis along y: the ring's plane is x, z.
    a.frame = Matrix.Rotation(math.pi / 2, 4, "X")
    hoop(a, 2.36, 0.34, 0.2, 90)
    a.frame = Matrix.Identity(4)
    rod(a, (0, 0, 2.2), (0, 0, 2.6), 0.34, 10, PLATE, FACE, 0.04)
    rod(a, (0, 0, -2.62), (0, 0, -2.2), 0.3, 10, PLATE, FACE, 0.04, 0.4)
    rod(a, (0, 0, -2.72), (0, 0, -2.55), 0.18, 10, GLOW, FACE)
    # Level, with bearings for the third along y.
    hoop(b, 2.0, 0.28, 0.17, 0)
    c.frame = Matrix.Rotation(math.pi / 2, 4, "Y")
    hoop(c, 1.66, 0.22, 0.14, 45)
    c.frame = Matrix.Identity(4)
    return [a, b, c]


def frame():
    """A screen of 3.1 x 2.3 m in a bezel with cut corners, its face at y = 0 looking at -Y, and the arm behind it."""
    m = Place("frame")
    x, z, w = 1.55, 1.15, 0.13
    for side in (-1, 1):
        box(m, *sorted((side * (x - 0.01), side * (x + w))), -0.06, 0.2, -z + 0.12, z - 0.12, PLATE, FACE, 0.035)
        box(m, -x + 0.12, x - 0.12, -0.06, 0.2, *sorted((side * (z - 0.01), side * (z + w))), PLATE, FACE, 0.035)
        for end in (-1, 1):
            c = [(x - 0.3, z + w + 0.03), (x - 0.3, z - 0.01), (x - 0.01, z - 0.01), (x - 0.01, z - 0.3), (x + w + 0.03, z - 0.3),
                 (x + w + 0.03, z - 0.06), (x - 0.06, z + w + 0.03)]
            # Two convex halves of the corner.
            for part in (c[:3] + [c[6]], [c[2], c[3], c[4], c[5]], [c[2], c[5], c[6]]):
                m.solid([[(px * side, y, pz * end) for px, pz in part] for y in (-0.075, 0.2)], CAST, DARK, 0.0)
    box(m, -x - 0.05, x + 0.05, 0.03, 0.2, -z - 0.05, z + 0.05, CAST, DEEP, 0)
    box(m, -0.95, 0.95, 0.16, 0.34, -0.7, 0.7, CAST, DARK, 0.05)
    box(m, -0.3, 0.3, -0.085, 0.0, -z - w - 0.02, -z - 0.03, CAST, DARK, 0.02)
    box(m, -0.12, 0.12, -0.1, -0.05, -z - 0.1, -z - 0.065, GLOW, bevel=0)
    # The arm: from the wall's right pillar to the joint in the middle of the back.
    joint(m, (0, 0.48, 0), (0, 0, 1), 0.2, 0.5)
    beam(m, (0, 0.5, 0), (1.35, 0.72, 0.3), (0, 0, 1), 0.2, 0.3, PLATE, FACE, 0.035)
    joint(m, (1.35, 0.72, 0.3), (0, 0, 1), 0.18, 0.46)
    return m


def table():
    """The projector: a foot of plates, a drum with cables running into it, and a broad round top with a sunken dark bed
    and four emitters on its rim. Its origin is the floor under its middle."""
    m = Place("table")
    n = 16

    def round_(r0, r1, z0, z1, mat, tone, bevel):
        def ring(r, z):
            return [(r * math.cos(math.tau * (i + 0.5) / n), r * math.sin(math.tau * (i + 0.5) / n), z) for i in range(n)]
        m.solid([ring(r0, z0), ring(r1, z1)], mat, tone, bevel)
    round_(1.42, 1.32, 0.0, 0.16, CAST, DARK, 0.04)
    round_(1.02, 0.92, 0.14, 0.6, CAST, DEEP, 0.0)
    round_(1.12, 1.7, 0.56, 0.8, CAST, DARK, 0.04)
    for k in range(8):
        m.frame = facing(45 * k)
        beam(m, (0, 1.2, 0.1), (0, 1.62, 0.78), (0, 1, 0.4), 0.3, 0.2, PLATE, (FACE, MID)[k % 2], 0.035)
        box(m, -0.16, 0.16, 0.86, 0.98, 0.26, 0.31, GLOW, bevel=0)
    m.frame = Matrix.Identity(4)
    for i in range(n):
        a0, a1 = gapped(1.8, i * 360 / n, (i + 1) * 360 / n, 0.03)
        arc_piece(m, 1.56, 1.88, a0, a1, 0.76, 1.0 if i % 4 else 1.04, PLATE, EDGE if i % 2 else FACE, 0.03)
    round_(1.62, 1.62, 0.78, 0.9, CAST, PIT, 0.0)
    for k in range(4):
        m.frame = facing(45 + 90 * k + 11.25)
        box(m, -0.16, 0.16, 1.42, 1.72, 0.9, 1.1, CAST, DARK, 0.04)
        box(m, -0.07, 0.07, 1.4, 1.45, 0.98, 1.06, GLOW, bevel=0)
    m.frame = Matrix.Identity(4)
    return m


# --- Out ---------------------------------------------------------------------

def render(path):
    """The hall as from behind a player on arrival, with stand-ins for the game's lights and boards."""
    scene = bpy.context.scene
    bpy.data.objects["table"].location = (TABLE_X, TABLE_Y, TERRACE)
    for name, turn in (("gyro_a", (0, 0, 35)), ("gyro_b", (25, 0, 35)), ("gyro_c", (25, 40, 35))):
        bpy.data.objects[name].location = (0, 0, GYRO_Z)
        bpy.data.objects[name].rotation_euler = [math.radians(v) for v in turn]
    template = bpy.data.objects["frame"]
    template.hide_render = True
    for degrees in (60, 300, 30, 330, 90, 270):
        copy = template.copy()
        copy.hide_render = False
        copy.location = at(degrees, 11.9, TERRACE + 2.95)
        copy.rotation_euler = (math.radians(8), 0, -math.radians(degrees))
        copy.scale = (1.35, 1.35, 1.35)
        scene.collection.objects.link(copy)
    man = bpy.data.materials.new("man")
    bpy.ops.mesh.primitive_cylinder_add(radius=0.3, depth=1.8, location=(0, -8.5, TERRACE + 0.9))
    bpy.context.object.data.materials.append(man)
    for where, energy in (((0, 0, 5), 500), ((-8, 4, 4.8), 500), ((8, 4, 4.8), 500), ((-7, -7, 4.8), 400), ((7, -7, 4.8), 400)):
        bpy.ops.object.light_add(type="POINT", location=where)
        bpy.context.object.data.energy = energy
        bpy.context.object.data.color = (0.55, 0.78, 1.0)
    bpy.data.objects["glass"].visible_shadow = False
    bpy.ops.object.light_add(type="SUN", location=(0, 0, 30))
    lamp = bpy.context.object
    lamp.data.energy = 6
    lamp.data.color = (1.0, 0.45, 0.18)
    lamp.rotation_euler = Vector((-0.42, -0.8, -0.42)).to_track_quat("-Z", "Y").to_euler()
    world = bpy.data.worlds.new("space")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.4, 0.5, 0.65, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.0
    scene.world = world
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 32
    scene.cycles.use_denoising = True
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.exposure = 0.8
    scene.render.resolution_x, scene.render.resolution_y = 1280, 720
    base, ext = os.path.splitext(path)
    shots = {"": ((0.6, -11.8, TERRACE + 2.4), (0.0, 3.0, 4.0), 95), "_left": ((3.0, -6.0, 3.4), (-9.0, 5.0, 5.5), 95),
             "_hatch": ((3.2, -5.2, 5.6), (0.0, 0.4, 0.0), 75), "_up": ((0.5, -8.0, 2.8), (0.5, 0.5, 9.5), 95)}
    for name, (eye, look, fov) in shots.items():
        bpy.ops.object.camera_add(location=eye)
        cam = bpy.context.object
        cam.rotation_euler = (Vector(look) - Vector(eye)).to_track_quat("-Z", "Y").to_euler()
        cam.data.angle = math.radians(fov)
        scene.camera = cam
        scene.render.filepath = base + name + (ext or ".png")
        bpy.ops.render.render(write_still=True)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir = argv[argv.index("--out") + 1] if "--out" in argv else "mods/core/models"
    os.makedirs(out_dir, exist_ok=True)
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    parts = [bay(), glass(), core(), *gyro(), frame(), table()] + [blade(k) for k in range(BLADES)]
    objects = {part.name: part.make() for part in parts}
    objects["table"].location = (TABLE_X, TABLE_Y, TERRACE)
    for name in ("gyro_a", "gyro_b", "gyro_c"):
        objects[name].location = (0.0, 0.0, GYRO_Z)
    for o in bpy.context.scene.objects:
        o.select_set(o.name in objects)
    path = os.path.join(out_dir, "ship_bay.glb")
    props = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
    colors = {"export_vertex_color": "ACTIVE"} if "export_vertex_color" in props else {}
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_normals=True, export_texcoords=False, export_animations=False, **colors)
    counts = {name: sum(len(p.vertices) - 2 for p in o.data.polygons) for name, o in objects.items()}
    print("[models] ship_bay: %s; %d triangles -> %s" % (", ".join("%s %d" % c for c in counts.items()), sum(counts.values()), path))
    if "--render" in argv:
        render(argv[argv.index("--render") + 1])


if __name__ == "__main__":
    main()
