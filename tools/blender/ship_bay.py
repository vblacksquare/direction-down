"""Builds the ship's compartment the players stand in between two planets (src/client/ship_bay_view.gd) and exports it
as one .glb of five mesh nodes, in the measures of src/shared/ship_bay.gd:

    "bay"     the room: floor, walls with ribs, the window's frame, the sealed door in the back, ceiling and the shaft
    "door_l"  the left half of the hatch in the floor, "door_r" the right one; they slide apart
    "frame"   what a player's board on the wall hangs in: its middle is the origin, it looks at Godot +Z
    "table"   the chart table on whose top the game raises the land of the next planet (chart_table.gd)

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/ship_bay.py -- --out mods/core/models [--render picture.png]

Godot's x, y, z are Blender's x, z, -y: the window is in the wall at +Y. Materials by meaning: "ship_stone" and
"ship_metal" are painted by the game (relic_materials.gd), "ship_glow" and "hatch_glow" are light. The vertex colours
multiply them: dark masses, calm faces, pale edges. --render also draws the room as a player sees it, to check the look.
"""

import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gun_sight
from gun_sight import DARK, EDGE, FACE, Part

STONE, METAL, GLOW, HATCH_GLOW = "ship_stone", "ship_metal", "ship_glow", "hatch_glow"
gun_sight.LOOKS.update({STONE: ((0.075, 0.085, 0.1), 0.0), METAL: ((0.11, 0.125, 0.15), 0.0),
                        GLOW: ((0.36, 0.62, 1.0), 2.0), HATCH_GLOW: ((0.36, 0.62, 1.0), 2.0)})
DEEP = 0.5

# As ShipBay: half the room, its height, the hatch.
HX, HY, H = 8.0, 7.5, 6.5
HATCH_Y, HATCH = 1.0, 2.2
SHAFT = 26.0
# The chart table: where it stands (x, y), half its side, the inner half side of its rim, and the floor of its top.
TABLE_X, TABLE_Y, TABLE, BED, TOP = 5.1, 2.7, 1.45, 1.27, 0.92
# The window's opening.
WX, W0, W1 = 5.7, 0.95, 5.35
# Ribs stand between the boards.
RIBS = (-7.1, -3.55, 0.0, 3.55, 7.1)


def box(m, x0, x1, y0, y1, z0, z1, mat=STONE, tone=FACE, bevel=0.03, taper=1.0):
    m.slab([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], z0, z1, mat, tone, bevel, taper, ((x0 + x1) / 2, (y0 + y1) / 2))


def side_box(m, side, x0, x1, y0, y1, z0, z1, **more):
    """A box given for the right wall (x0 < x1), mirrored to the left for side -1."""
    a, b = sorted((x0 * side, x1 * side))
    box(m, a, b, y0, y1, z0, z1, **more)


def floor(m):
    """Big plates with dark joints, and a stepped frame of pale stone round the hatch."""
    box(m, -HX - 1, HX + 1, HATCH_Y + HATCH, HY + 1, -0.6, -0.05, tone=DEEP, bevel=0)
    box(m, -HX - 1, HX + 1, -HY - 1, HATCH_Y - HATCH, -0.6, -0.05, tone=DEEP, bevel=0)
    for side in (-1, 1):
        side_box(m, side, HATCH, HX + 1, HATCH_Y - HATCH, HATCH_Y + HATCH, -0.6, -0.05, tone=DEEP, bevel=0)
    gap = 0.035
    xs = (-HX, -5.0, -2.9, 0.0, 2.9, 5.0, HX)
    ys = (-HY, -4.9, -1.9, 3.9, HY)
    for i in range(len(xs) - 1):
        for j in range(len(ys) - 1):
            if j == 2 and 1 <= i <= 4:
                continue
            tone = (FACE, 0.84, 0.88)[(i * 2 + j * 3) % 3]
            box(m, xs[i] + gap, xs[i + 1] - gap, ys[j] + gap, ys[j + 1] - gap, -0.2, 0.0, METAL, tone, 0.025)
    for side in (-1, 1):
        side_box(m, side, 2.9 + gap, 5.0 - gap, -1.9 + gap, 3.9 - gap, -0.2, 0.0, mat=METAL, tone=0.84, bevel=0.025)
    # The frame: flat, so that nobody stumbles; its corners are cut blocks.
    r0, r1 = HATCH + 0.02, HATCH + 0.62
    for side in (-1, 1):
        side_box(m, side, r0 + 0.12, r1, HATCH_Y - r0 + 0.55, HATCH_Y + r0 - 0.55, -0.2, 0.015, tone=EDGE, bevel=0.03)
        y = sorted((HATCH_Y + side * (r0 + 0.12), HATCH_Y + side * r1))
        box(m, -r0 + 0.55, r0 - 0.55, y[0], y[1], -0.2, 0.015, tone=EDGE, bevel=0.03)
        side_box(m, side, r0, r0 + 0.1, HATCH_Y - r0, HATCH_Y + r0, -0.2, 0.004, mat=HATCH_GLOW, bevel=0)
        y = sorted((HATCH_Y + side * r0, HATCH_Y + side * (r0 + 0.1)))
        box(m, -r0, r0, y[0], y[1], -0.2, 0.004, HATCH_GLOW, bevel=0)
        for end in (-1, 1):
            c = [(r0 + 0.12, r0 - 0.52), (r1, r0 - 0.52), (r1, r1 - 0.3), (r1 - 0.3, r1), (r0 - 0.52, r1),
                 (r0 - 0.52, r0 + 0.12), (r0 + 0.12, r0 + 0.12)]
            # Two convex halves of the corner.
            for part in (c[:3] + [c[6]], [c[6], c[2], c[3]], [c[6]] + c[3:6]):
                m.slab([(x * side, HATCH_Y + y * end) for x, y in part], -0.2, 0.015, STONE, DARK, 0.0)


def shaft(m):
    """What one sees falling: dark walls with rings of light, brighter and brighter, and the glow of the air below."""
    for side in (-1, 1):
        side_box(m, side, HATCH, HATCH + 0.5, HATCH_Y - HATCH - 0.5, HATCH_Y + HATCH + 0.5, -SHAFT, -0.2, tone=DEEP, bevel=0)
        y = sorted((HATCH_Y + side * HATCH, HATCH_Y + side * (HATCH + 0.5)))
        box(m, -HATCH, HATCH, y[0], y[1], -SHAFT, -0.2, tone=DEEP, bevel=0)
        for k in range(6):
            z = -2.6 - 3.6 * k
            side_box(m, side, HATCH - 0.16, HATCH + 0.1, HATCH_Y - HATCH, HATCH_Y + HATCH, z - 0.5, z, tone=DARK, bevel=0.03)
            side_box(m, side, HATCH - 0.06, HATCH + 0.1, HATCH_Y - 1.5, HATCH_Y + 1.5, z - 0.75, z - 0.62, mat=HATCH_GLOW, bevel=0)
    box(m, -HATCH - 0.5, HATCH + 0.5, HATCH_Y - HATCH - 0.5, HATCH_Y + HATCH + 0.5, -SHAFT - 0.3, -SHAFT, HATCH_GLOW, bevel=0)


def rib(m, side, y, wide=0.5):
    """One rib of a side wall: a heavy foot, a shaft leaning in, a shoulder, and its beam under the ceiling."""
    w = wide
    side_box(m, side, HX - 0.34, HX + 0.6, y - w * 0.75, y + w * 0.75, 0.0, 0.72, tone=DARK, bevel=0.05)
    x0, x1 = HX - 0.12, HX + 0.6
    low = [(x0 * side, y - w / 2, 0.7), (x1 * side, y - w / 2, 0.7), (x1 * side, y + w / 2, 0.7), (x0 * side, y + w / 2, 0.7)]
    mid = [((HX - 0.2) * side if i in (0, 3) else p[0], p[1], 4.7) for i, p in enumerate(low)]
    top = [((HX - 1.5) * side if i in (0, 3) else p[0], p[1], H + 0.1) for i, p in enumerate(low)]
    m.solid([low, mid], STONE, FACE, 0.05)
    m.solid([mid, top], STONE, DARK, 0.05)


def side_wall(m, side):
    side_box(m, side, HX + 0.3, HX + 1.0, -HY - 1, HY + 1, -0.2, H + 0.4, tone=DEEP, bevel=0)
    # The plinth, a thread of light on it, panels between the ribs with a pale sill and a dark cap.
    side_box(m, side, HX - 0.2, HX + 0.4, -HY, HY, -0.1, 0.5, tone=DARK, bevel=0.05)
    side_box(m, side, HX - 0.02, HX + 0.4, -HY, HY, 0.56, 0.62, mat=GLOW, bevel=0)
    for a, b in zip(RIBS, RIBS[1:]):
        side_box(m, side, HX + 0.04, HX + 0.4, a + 0.3, b - 0.3, 0.72, 1.24, tone=0.8, bevel=0.04)
        side_box(m, side, HX + 0.16, HX + 0.4, a + 0.3, b - 0.3, 1.24, 4.3, mat=METAL, tone=0.7, bevel=0.03)
        side_box(m, side, HX - 0.02, HX + 0.4, a + 0.3, b - 0.3, 4.3, 4.75, tone=FACE, bevel=0.05)
        side_box(m, side, HX + 0.1, HX + 0.4, a + 0.3, b - 0.3, 4.85, H, tone=DARK, bevel=0.04)
    for y in RIBS:
        rib(m, side, y)


def window(m):
    """The wall of the window: a frame of great blocks, stepped towards the pane, and two leaning mullions."""
    y0, y1 = HY, HY + 1.0
    box(m, -HX - 1, HX + 1, y0 + 0.2, y1, -0.2, W0 - 0.25, tone=DARK, bevel=0.05)
    box(m, -HX - 1, HX + 1, y0 + 0.2, y1, W1 + 0.25, H + 0.4, tone=DARK, bevel=0.05)
    for side in (-1, 1):
        side_box(m, side, WX + 0.25, HX + 1, y0 + 0.2, y1, W0 - 0.25, W1 + 0.25, tone=DARK, bevel=0.05)
        # The jamb: a tall block that leans out at the head.
        m.solid([[(x * side, y, z) for x, y in ((WX + a, y0 - 0.05), (WX + 1.0 + a, y0 - 0.05), (WX + 1.0 + a, y0 + 0.5), (WX + a, y0 + 0.5))]
                 for z, a in ((W0 - 0.35, 0.12), (W1 + 0.35, 0.3))], STONE, FACE, 0.06)
        side_box(m, side, WX, WX + 0.35, y0 + 0.3, y1, W0 - 0.1, W1 + 0.1, tone=DEEP, bevel=0.04)
        # Broken corners, as the ancients' gates have.
        for z, up in ((W0 - 0.1, 1), (W1 + 0.1, -1)):
            tri = [(WX + 0.2, z), (WX - 0.85, z), (WX + 0.2, z + 0.85 * up)]
            m.solid([[(x * side, y, zz) for x, zz in tri] for y in (y0 + 0.24, y1 - 0.05)], STONE, DARK, 0.04)
        # The mullions.
        lean = 0.28
        m.solid([[(x * side, y, z) for x, y in ((c - 0.15, y0 + 0.2), (c + 0.15, y0 + 0.2), (c + 0.11, y1 - 0.1), (c - 0.11, y1 - 0.1))]
                 for z, c in ((W0 - 0.2, 1.95 + lean), (W1 + 0.2, 1.95 - lean))], METAL, 0.62, 0.04)
    # The sill is a step deep enough to lean on, with the light under its edge; the lintel hangs over the pane.
    box(m, -WX - 0.9, WX + 0.9, y0 - 0.22, y1, W0 - 0.35, W0 - 0.02, tone=EDGE, bevel=0.07)
    box(m, -WX - 0.5, WX + 0.5, y0 + 0.02, y1, W0 - 0.48, W0 - 0.41, GLOW, bevel=0)
    box(m, -WX - 0.9, WX + 0.9, y0 - 0.02, y1, W1 + 0.04, W1 + 0.45, tone=FACE, bevel=0.07)
    for x in (-3.9, 0.0, 3.9):
        box(m, x - 0.5, x + 0.5, y0 - 0.12, y0 + 0.4, W1 + 0.4, H + 0.1, tone=DARK, bevel=0.06)
    # Feet under the sill.
    for x in (-4.6, -1.55, 1.55, 4.6):
        box(m, x - 0.35, x + 0.35, y0 - 0.08, y0 + 0.4, -0.1, W0 - 0.3, tone=0.8, bevel=0.05)


def back_wall(m):
    """A sealed door of two leaves between heavy posts; the rest is calm."""
    y0 = -HY
    box(m, -HX - 1, HX + 1, y0 - 1.0, y0 - 0.3, -0.2, H + 0.4, tone=DEEP, bevel=0)
    for side in (-1, 1):
        side_box(m, side, 2.9, HX, y0 - 0.5, y0 - 0.12, 0.6, 4.6, mat=METAL, tone=0.7, bevel=0.03)
        side_box(m, side, 2.9, HX, y0 - 0.5, y0 + 0.16, -0.1, 0.5, tone=DARK, bevel=0.05)
        side_box(m, side, 2.9, HX, y0 - 0.5, y0 + 0.02, 0.56, 0.62, mat=GLOW, bevel=0)
        side_box(m, side, 2.9, HX, y0 - 0.5, y0 + 0.05, 4.6, 5.0, tone=FACE, bevel=0.05)
        side_box(m, side, 2.9, HX, y0 - 0.5, y0 - 0.1, 5.05, H, tone=DARK, bevel=0.04)
        # The post, wider at the foot, and the door's leaf with one deep notch.
        m.solid([[(x * side, y, z) for x, y in ((2.0 - a, y0 - 0.4), (2.9 + a, y0 - 0.4), (2.9 + a, y0 + 0.12 + a), (2.0 - a, y0 + 0.12 + a))]
                 for z, a in ((-0.05, 0.12), (4.7, 0.0))], STONE, FACE, 0.07)
        side_box(m, side, 0.03, 2.05, y0 - 0.4, y0 - 0.16, 0.0, 4.3, mat=METAL, tone=0.78, bevel=0.05)
        side_box(m, side, 0.3, 1.7, y0 - 0.3, y0 - 0.08, 0.5, 1.7, tone=DARK, bevel=0.05)
        side_box(m, side, 0.3, 1.7, y0 - 0.3, y0 - 0.08, 2.35, 3.8, tone=DARK, bevel=0.05)
        side_box(m, side, 0.03, 0.09, y0 - 0.3, y0 - 0.13, 1.9, 2.2, mat=GLOW, bevel=0)
    box(m, -3.1, 3.1, y0 - 0.4, y0 + 0.2, 4.3, 4.95, tone=EDGE, bevel=0.08)
    box(m, -1.2, 1.2, y0 - 0.4, y0 + 0.08, 4.95, 5.6, tone=DARK, bevel=0.08, taper=0.8)


def ceiling(m):
    box(m, -HX - 1, HX + 1, -HY - 1, HY + 1, H + 0.1, H + 0.5, tone=DEEP, bevel=0)
    # Beams from rib to rib, two girders along the room with a strip of light in each.
    for y in RIBS:
        box(m, -HX + 1.4, HX - 1.4, y - 0.25, y + 0.25, H - 0.34, H + 0.2, tone=DARK, bevel=0.05)
    for side in (-1, 1):
        side_box(m, side, 3.1, 4.1, -HY, HY, H - 0.5, H + 0.2, tone=0.8, bevel=0.06)
        for a, b in zip(RIBS, RIBS[1:]):
            side_box(m, side, 3.52, 3.68, a + 0.6, b - 0.6, H - 0.52, H - 0.4, mat=GLOW, bevel=0)
    for a, b in zip(RIBS, RIBS[1:]):
        box(m, -2.7, 2.7, a + 0.4, b - 0.4, H - 0.06, H + 0.2, METAL, 0.62, 0.04)


def bay():
    m = Part("bay")
    floor(m)
    shaft(m)
    for side in (-1, 1):
        side_wall(m, side)
    window(m)
    back_wall(m)
    ceiling(m)
    return m


def door(side):
    """Half of the hatch, with teeth that lock into the other's and a channel of light round its plate."""
    m = Part("door_l" if side < 0 else "door_r")
    y0, y1 = HATCH_Y - HATCH, HATCH_Y + HATCH
    side_box(m, side, 0.015, HATCH, y0, y1, -0.3, -0.03, mat=METAL, tone=DEEP, bevel=0)
    side_box(m, side, 0.03, HATCH - 0.04, y0 + 0.04, y1 - 0.04, -0.2, 0.0, mat=METAL, tone=0.8, bevel=0.03)
    # A chevron pointing down the hatch: this is the way.
    for k in range(3):
        y = HATCH_Y + 1.25 - k * 0.95
        a, b = (0.18 * side, y - 0.55), (1.35 * side, y + 0.25)
        m.strip(a, b, 0.13, -0.05, 0.006, HATCH_GLOW)
    side_box(m, side, HATCH - 0.42, HATCH - 0.12, y0 + 0.3, y1 - 0.3, -0.1, 0.012, tone=DARK, bevel=0.02)
    return m


def frame():
    """Four blocks round a board of 3.1 x 2.3 m, its face at y = 0 looking at -Y, the frame a little proud of it."""
    m = Part("frame")
    x, z, w = 1.55, 1.15, 0.16
    for side in (-1, 1):
        side_box(m, side, x - 0.02, x + w, -0.09, 0.3, -z - w, z + w, tone=DARK, bevel=0.04)
    box(m, -x - w - 0.06, x + w + 0.06, -0.13, 0.3, z - 0.02, z + w + 0.04, tone=FACE, bevel=0.05)
    box(m, -x - w - 0.06, x + w + 0.06, -0.13, 0.3, -z - w - 0.04, -z + 0.02, tone=FACE, bevel=0.05)
    box(m, -x - w, x + w, 0.03, 0.3, -z - w, z + w, tone=DEEP, bevel=0)
    box(m, -0.7, 0.7, -0.17, 0.0, -z - w - 0.1, -z - 0.06, tone=DARK, bevel=0.04)
    return m


def table():
    """A heavy stone table of the room's make: a stepped foot, a waisted stem, leaning legs at the corners as the ribs
    lean, and a broad top with a pale rim and cut corner blocks, a thread of light under it. Its origin is the floor
    under its middle."""
    m = Part("table")
    box(m, -1.05, 1.05, -1.05, 1.05, 0.0, 0.14, tone=DARK, bevel=0.05)
    box(m, -0.9, 0.9, -0.9, 0.9, 0.14, 0.24, tone=FACE, bevel=0.04)
    rings = [[(-h, -h, z), (h, -h, z), (h, h, z), (-h, h, z)] for h, z in ((0.72, 0.22), (0.5, 0.52), (0.92, 0.77))]
    m.solid(rings[:2], STONE, DARK, 0.04)
    m.solid(rings[1:], STONE, DARK, 0.04)
    for sx in (-1, 1):
        for sy in (-1, 1):
            low = [(sx * x, sy * y, 0.0) for x, y in ((1.02, 1.02), (1.32, 1.02), (1.32, 1.32), (1.02, 1.32))]
            high = [(sx * x, sy * y, 0.78) for x, y in ((1.12, 1.12), (1.36, 1.12), (1.36, 1.36), (1.12, 1.36))]
            m.solid([low, high], STONE, FACE, 0.045)
    box(m, -1.42, 1.42, -1.42, 1.42, 0.77, 0.9, tone=FACE, bevel=0.035)
    box(m, -BED - 0.02, BED + 0.02, -BED - 0.02, BED + 0.02, 0.88, TOP, METAL, DEEP, 0)
    for side in (-1, 1):
        # The rim: a pale bar on each side, stopping short of the corners.
        side_box(m, side, BED, TABLE, -1.0, 1.0, 0.88, 1.0, tone=EDGE, bevel=0.03)
        y = sorted((side * BED, side * TABLE))
        box(m, -1.0, 1.0, y[0], y[1], 0.88, 1.0, tone=EDGE, bevel=0.03)
        side_box(m, side, 1.33, 1.37, -1.02, 1.02, 0.72, 0.76, mat=GLOW, bevel=0)
        y = sorted((side * 1.33, side * 1.37))
        box(m, -1.02, 1.02, y[0], y[1], 0.72, 0.76, GLOW, bevel=0)
        for end in (-1, 1):
            # A corner block, its outer corner cut as the ancients' gates are.
            c = [(1.04, 1.04), (1.5, 1.04), (1.5, 1.34), (1.34, 1.5), (1.04, 1.5)]
            m.slab([(x * side, yy * end) for x, yy in c], 0.86, 1.04, STONE, FACE, 0.035)
    return m


def render(path):
    """The room as from behind a player on arrival, with stand-ins for the game's lights, boards and window."""
    def flat(name, color, strength):
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = (0, 0, 0, 1)
        bsdf.inputs["Emission Color"].default_value = (*color, 1)
        bsdf.inputs["Emission Strength"].default_value = strength
        return mat

    def ball(radius, at, mat):
        bpy.ops.mesh.primitive_uv_sphere_add(radius=radius, location=at, segments=48, ring_count=24)
        bpy.context.object.data.materials.append(mat)

    scene = bpy.context.scene
    bpy.data.objects["table"].location = (TABLE_X, TABLE_Y, 0.0)
    template = bpy.data.objects["frame"]
    template.hide_render = True
    board = flat("board", (0.02, 0.022, 0.03), 1.0)
    for x, y, turn in ((-7.82, 5.3, 90), (7.82, 5.3, -90), (-7.82, 1.8, 90), (7.82, 1.8, -90), (-7.82, -1.8, 90), (7.82, -1.8, -90)):
        copy = template.copy()
        copy.hide_render = False
        copy.location = (x, y, 2.75)
        copy.rotation_euler.z = math.radians(turn)
        scene.collection.objects.link(copy)
        bpy.ops.mesh.primitive_plane_add(size=1, location=(x, y, 2.75), rotation=(math.radians(90), 0, math.radians(turn)))
        bpy.context.object.scale = (3.1, 2.3, 1)
        bpy.context.object.data.materials.append(board)
    ball(22, (8, 72, 7), flat("planet", (0.5, 0.12, 0.02), 1.2))
    man = bpy.data.materials.new("man")
    bpy.ops.mesh.primitive_cylinder_add(radius=0.3, depth=1.8, location=(0, -3.0, 0.9))
    bpy.context.object.data.materials.append(man)
    for side in (-1, 1):
        bpy.ops.object.light_add(type="POINT", location=(3.6 * side, -1.6, H - 1.1))
        bpy.context.object.data.energy = 420
        bpy.context.object.data.color = (0.36, 0.62, 1.0)
    bpy.ops.object.light_add(type="SPOT", location=(1.5, 14.3, 3.9))
    lamp = bpy.context.object
    lamp.data.energy = 6500
    lamp.data.color = (1.0, 0.4, 0.14)
    lamp.data.spot_size = math.radians(104)
    lamp.rotation_euler = Vector((-0.18, -1.0, -0.32)).to_track_quat("-Z", "Y").to_euler()
    world = bpy.data.worlds.new("space")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.42, 0.54, 0.74, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.0
    scene.world = world
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 48
    scene.cycles.use_denoising = True
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.exposure = 0.6
    scene.render.resolution_x, scene.render.resolution_y = 1280, 720
    base, ext = os.path.splitext(path)
    shots = {"": ((0.7, -6.9, 2.5), (0.0, 4.0, 2.1), 75), "_back": ((-1.0, 5.8, 2.4), (0.6, -7.0, 2.3), 80),
             "_hatch": ((2.6, -3.6, 4.6), (0.0, 1.2, 0.0), 70)}
    for name, (eye, at, fov) in shots.items():
        bpy.ops.object.camera_add(location=eye)
        cam = bpy.context.object
        cam.rotation_euler = (Vector(at) - Vector(eye)).to_track_quat("-Z", "Y").to_euler()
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
    objects = [part.make() for part in (bay(), door(-1), door(1), frame(), table())]
    objects[-1].location = (TABLE_X, TABLE_Y, 0.0)
    for o in bpy.context.scene.objects:
        o.select_set(o in objects)
    path = os.path.join(out_dir, "ship_bay.glb")
    props = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
    colors = {"export_vertex_color": "ACTIVE"} if "export_vertex_color" in props else {}
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_normals=True, export_texcoords=False, export_animations=False, **colors)
    print("[models] ship_bay: %s triangles -> %s" % (" + ".join(
        str(sum(len(p.vertices) - 2 for p in o.data.polygons)) for o in objects), path))
    if "--render" in argv:
        render(argv[argv.index("--render") + 1])


if __name__ == "__main__":
    main()
