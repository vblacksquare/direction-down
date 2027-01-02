"""Takes the sharp edges off finished models (.glb): stones are remade as if a ball had rolled over them, what is not a
plain stone has a bevel along every hard edge, and normals stay flat on broad faces and turn softly over the rest.

Call it through tools/soften.sh, which first keeps what the models are solid as:

    tools/soften.sh mods/core/level/planet1 [more folders or files] [--normals-only] [--again]

`--normals-only`: no new edges, for what is far away, stands in thousands or is bevelled by its builder (chests, the
ship). A model that has been through it is marked (asset.extras.soft_edges) and passed over the next time; `--again`
takes it all the same, which bevels what is bevelled.

Not for creatures: their UVs are the numbers of their vertices in a baked animation (vat.py). They, and what has a
skeleton or pictures of its own, are passed over.

Only the corners of a shape are cut and nothing grows, but for the foot of a boulder, which goes down into the ground.
Everything of the file but the triangles of the hard materials, the snow on them and the icicles is kept to the byte:
nodes, materials, other surfaces.
"""

import json
import math
import os
import re
import struct
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import tessellate_polygon

MARK = 1
# What is soft already, is a light, or is a leaf, a blade or cloth: one material a pattern, without Blender's ".001".
LEFT = re.compile(r"^(tree_.*|bf_fieldstone|bf_boulder|bf_stalk|reed|leaf|vein|scatter|down|snow|weeds|.*glow.*|.*eye.*|.*lamp.*"
                  r"|nc_(window|puddle|smoke)|th_(void|slit|line|ember)|neon|glint|flame.*|glass|ship_window|hatch_glow)$")
CREATURE = re.compile(r"/mother/mother\.glb$")  # one that stands still: no skeleton tells it from a stone
# Twigs and the like: too many and too thin for a bevel, only their light is turned.
THIN = re.compile(r"^(twig|scatter|gill|fungus|cap|sac|root|yolk|shell|crack|th_far)$")

# What water and time have rounded, not cut: it has no edges left to bevel. Roots everywhere, and the loose and the grown
# stone of the Hollow (its cut blocks keep their shape).
ROUND = re.compile(r"^root$")
ROUND_STONE = re.compile(r"/hw_(boulders|heap|fallen|teeth|stubs|hang|ridge|fang|pillar|sc_fallroof|sc_cairn|sc_beast)[^/]*\.glb$")
ROUND_FACES = 260  # a part with more faces than this is round enough as it is
ROUND_LEAST = 0.45  # m, and one smaller than this is only a pebble

# What salt has eaten is a dense grid of small jagged faces: they are only drawn together, so that it reads as worn and not
# as broken glass. Not the statues.
EATEN = re.compile(r"/salt_waste/(sw_(cliff|stack|beacon|gateway|stelae|spires|terrace|shelf|ridge|needle|colonnade|stair|steps|blocks)"
                   r"|vista/(mesas|stacks|needles|shore|waist|backbone))[^/]*\.glb$")
EATEN_TOP = 0.15  # m, and how far a corner goes that is walked on
EATEN_FACES, EATEN_TIMES, EATEN_FAR = 600, 5, 0.3  # a part with at least so many faces is such a grid; m, how far a corner goes

# Rock that was never cut is worn rounder than a block: a wider bevel, in three bends, over blunter edges too.
WORN = re.compile(r"^(rock|rock_brown|cave)$")
WORN_WIDEST, WORN_SHARE = 0.9, 0.34
WORN_SHARP = math.cos(math.radians(24.0))
# A boulder of it, or a loose lump of the ancients' stone (_lump), of at most so many faces and so many metres, is rounded
# whole, as wide and as tall as it was; not the courses of a spire (one on another) and not a block somebody cut.
LUMPS = re.compile(r"^native_stone$")
LUMP_FACES, LUMP_MOST = (40, 64), 3.0
BOULDER_FACES, BOULDER_MOST = 200, 10.0
BOULDER_TWICE = 1.2  # m, and one larger than this in two rounds, or its faces would still be seen
BOULDER_FINE, BOULDER_WEAR = 40, 0.22  # one of more faces than this is worn on, by this share of its size: rounding only
# reaches as far as its faces are large
BOULDER_SINK, BOULDER_DEEP = 1.0, 0.4  # its lower half goes down by this share and at most so many metres: round, it would
# touch the ground in one place and seem to float
BOULDER_OUT = 0.05  # m, how far it may come out of what it was: held to its old faces it would be faceted as before
# Snow that frozen_blocks.py laid on a face of a stone, a triangle by itself, is laid anew on the stone as it is now.
SNOW_UP = 0.68  # what looks up at least so much has snow
SNOW_EDGE, SNOW_DEEP = 0.015, 0.075  # m, at its edge and on a level top
SNOW_WHOLE = 0.25  # m2, a level face as large as this has snow all over, whatever the light at its corners
# Where an icicle may move to hang from a stone that is round now: metres aside, and up or down.
ICICLE_ASIDE = (0.0, 0.06, 0.12, 0.2, 0.3, 0.45, 0.65, 0.9)
ICICLE_UP = (0.0, -0.06, 0.06, -0.14, 0.14, -0.25, 0.25, -0.4, 0.4, -0.6, -0.9, -1.3)

WIDEST = 0.55  # m, how much of a face the bevel takes at most
SHARE = 0.3  # ... and of the thinnest side of the part
COURSE = 0.55  # ... and this much of that on the courses of a spire: rounder, they would be beads on a string
ROOM = 0.42  # ... and of the room its faces leave it, each edge by itself: a small step does not keep a whole wall sharp
LEAST = 0.012  # m, a bevel narrower than this is none
CONTACT = 0.05  # m, two stones with sides this close lie against each other
SEAM = 0.7  # the share of its ball a stone is rounded with toward the next one of its wall
JOINT = math.cos(math.radians(14.0))  # a surface that turns inward more than this has a joint there
MOST_STONES, MOST_PARTS = 120, 600
SMALL = 0.14  # m, a ball or a bevel smaller than this needs no more faces
ONE_FACE = math.cos(math.radians(52.0))  # an edge that turns less than this is rolled over in one face, not two
SAME_COLOUR = 0.08  # colours and UVs this close are one at a corner, whatever face it is seen from
STAND, STAND_MISS, STAND_LEAST = 0.25, 0.2, 0.3  # the hero walks over the old shape: at most this share of a top of so many
# square metres may lie deeper than so many metres under it
BOULDER_TOP = 0.16  # m, how far the top of a boulder may lie under its old one
SHRINKS = 0.35  # m, a part whose tip would go back further is rolled with a smaller ball
THINNEST = 0.14  # m, a part thinner than this has no bevel
GOODS, GOODS_THINNEST = re.compile(r"^nc_goods$"), 0.3  # pots, crates and firewood stand by every house, by the thousand
SHARP = math.cos(math.radians(34.0))  # an edge that turns more than this is bevelled
SEAM_BACK = 0.1  # m, ... and a stone with others over and under it, or there would be a gap between them
TURNS = math.cos(math.radians(62.0))  # across an edge that turns less than this the light is soft
BROAD = math.cos(math.radians(34.0))  # ... where both its faces are broad: over more, light would smear in wedges
PLACE = 1e4  # vertices this close (1 / m) are one

COUNTS = {"rounded": 0, "rolled": 0, "parts": 0, "in places": 0, "given up": 0, "closed": 0, "torn": 0, "one body": 0}

KINDS = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDTHS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def read(path):
    with open(path, "rb") as fh:
        raw = fh.read()
    size = struct.unpack("<I", raw[12:16])[0]
    return json.loads(raw[20:20 + size]), raw[28 + size:]


def write(path, doc, chunk):
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    chunk += b"\0" * (-len(chunk) % 4)
    with open(path, "wb") as fh:
        fh.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(chunk)))
        fh.write(struct.pack("<I4s", len(text), b"JSON") + text + struct.pack("<I4s", len(chunk), b"BIN\0") + chunk)


def values(doc, chunk, index):
    a = doc["accessors"][index]
    view = doc["bufferViews"][a["bufferView"]]
    kind, width = KINDS[a["componentType"]], WIDTHS[a["type"]]
    assert view.get("byteStride", width * kind().nbytes) == width * kind().nbytes
    return np.frombuffer(chunk, kind, a["count"] * width, view.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, width)


def parts_of(faces, count):
    """The number of the part every face belongs to: faces that share corners are one part."""
    root = np.arange(count)
    while True:
        low = root[faces].min(axis=1)
        new = root.copy()
        for k in range(faces.shape[1]):
            np.minimum.at(new, faces[:, k], low)
        new = new[new]
        if (new == root).all():
            return root[faces[:, 0]]
        root = new


def _meet(edge):
    """The cosine between the two faces of an edge; None: not an edge between two."""
    if len(edge.link_faces) != 2 or not edge.is_contiguous:
        return None
    a, b = edge.link_faces
    return a.normal.dot(b.normal)


def _made(points, faces, corners):
    """The part as a BMesh and the layers of its corners."""
    bm = bmesh.new()
    verts = [bm.verts.new(p) for p in points]
    carried = [bm.loops.layers.float_color.new("c%d" % k) for k in range((corners.shape[2] + 3) // 4)]
    for face, own in zip(faces, corners):
        if len(set(face)) < 3:
            continue
        try:
            made = bm.faces.new([verts[i] for i in face])
        except ValueError:  # the same triangle twice: a sheet seen from both sides
            continue
        for loop, row in zip(made.loops, own):
            for k, layer in enumerate(carried):
                part = list(row[4 * k:4 * k + 4])
                loop[layer] = part + [0.0] * (4 - len(part))
    bm.normal_update()
    return bm, carried


def carried_of(bm, corners):
    """The layers of the corners of a part, by name: another BMesh has its own."""
    return [bm.loops.layers.float_color["c%d" % k] for k in range((corners.shape[2] + 3) // 4)]


def _wrong(old, new, cut):
    """Where the bevel did more than take a corner off: places of the one far from the other, and faces that turned over."""
    box = [[pick(v.co[a] for v in old.bm.verts) for a in range(3)] for pick in (min, max)]
    out = [v.co.copy() for v in new.bm.verts if any(not box[0][a] - 0.03 < v.co[a] < box[1][a] + 0.03 for a in range(3))]
    for one, other in ((old, new), (new, old)):
        for face in one.bm.faces:
            for at in [face.calc_center_median()] + [v.co for v in face.verts]:
                near, _, _, far = other.tree.find_nearest(at)
                if near is None or far > 2.5 * cut:
                    out.append(at.copy())
    for face in new.bm.faces:
        if face.calc_area() > 0.25 * cut * cut:
            middle = face.calc_center_median()
            _, normal, _, _ = old.tree.find_nearest(middle)
            if normal.dot(face.normal) < -0.1:
                out += [middle] + [v.co.copy() for v in face.verts]
    # A face the triangles do not fill leaves a gap.
    for face in new.torn:
        out += [face.calc_center_median()] + [v.co.copy() for v in face.verts]
    # Taking corners off makes no hollows: a new one is a fold.
    hollows = np.array([[v.co[:] for v in edge.verts] for edge in old.bm.edges if _hollow(edge)]).reshape(-1, 2, 3)
    for edge in new.bm.edges:
        if _hollow(edge) and edge.calc_length() > 0.5 * cut:
            middle = (edge.verts[0].co + edge.verts[1].co) * 0.5
            if _nearest(hollows, middle) > 1.5 * cut:
                out += [middle] + [v.co.copy() for v in edge.verts]
    return out


def _nearest(lines, at):
    """How far a place is from the nearest of many edges (rows of two ends)."""
    if not len(lines):
        return math.inf
    way, off = lines[:, 1] - lines[:, 0], np.array(at[:]) - lines[:, 0]
    along = np.clip((off * way).sum(axis=1) / np.maximum((way * way).sum(axis=1), 1e-12), 0.0, 1.0)
    return float(np.linalg.norm(off - way * along[:, None], axis=1).min())


def _hollow(edge):
    turn = _meet(edge)
    return turn is not None and turn < 0.97 and not edge.is_convex


def _join_flat(bm, carried):
    """Takes out the edges inside flat faces, where the colours run on over them: a bevel folds at every needless edge."""
    flat = []
    for edge in bm.edges:
        turn = _meet(edge)
        if turn is None or turn < 0.99999:
            continue
        a, b = edge.link_loops
        ends = ((a, b.link_loop_next), (a.link_loop_next, b))
        if all(max(abs(p - q) for p, q in zip(one[layer], other[layer])) < 0.004 for one, other in ends for layer in carried):
            flat.append(edge)
    if flat:
        bmesh.ops.dissolve_edges(bm, edges=flat, use_verts=False, use_face_split=False)
        bm.normal_update()


def _reach(edge, at):
    """How far a place is from an edge."""
    a, b = (v.co for v in edge.verts)
    way = b - a
    return (a + way * min(max((at - a).dot(way) / max(way.length_squared, 1e-12), 0.0), 1.0) - at).length


def _triangles(face):
    """The triangles an n-gon is drawn with: numbers of its corners."""
    return tessellate_polygon([[v.co for v in face.verts]])


def _room(edge):
    """How wide a bevel this edge has room for: by its own length and by how far its faces go from it at its ends."""
    least = ROOM * edge.calc_length()
    for loop in edge.link_loops:
        way = (loop.link_loop_next.vert.co - loop.vert.co).normalized()
        for side, at in ((loop.link_loop_prev, loop.vert), (loop.link_loop_next, loop.link_loop_next.vert)):
            off = side.edge.other_vert(at).co - at.co
            least = min(least, ROOM * max((off - way * off.dot(way)).length, 0.25 * off.length))
    return least


_bench = {}


def _bevelled(bm, widths, cut, bends):
    """A copy of the part with every edge bevelled as wide as `widths` (edge number -> m) says. Blender's operator has one
    width for all edges, and cuts it down for all to what the tightest place allows; its modifier takes a weight an edge."""
    if not _bench:
        _bench["object"] = bpy.data.objects.new("soft", bpy.data.meshes.new("soft"))
        bpy.context.scene.collection.objects.link(_bench["object"])
        made = _bench["object"].modifiers.new("soft", "BEVEL")
        made.limit_method, made.offset_type, made.profile = "WEIGHT", "OFFSET", 0.5
        made.use_clamp_overlap, made.loop_slide = False, True
    body, modifier = _bench["object"], _bench["object"].modifiers["soft"]
    weight = bm.edges.layers.float["bevel_weight_edge"]
    bm.edges.index_update()
    for edge in bm.edges:
        edge[weight] = widths.get(edge.index, 0.0) / cut
    bm.to_mesh(body.data)
    modifier.width, modifier.segments = cut, bends
    body.data.update()
    body.update_tag()
    depsgraph = bpy.context.evaluated_depsgraph_get()
    out = bmesh.new()
    out.from_mesh(body.evaluated_get(depsgraph).data)
    bmesh.ops.dissolve_degenerate(out, dist=1e-4, edges=out.edges[:])
    out.normal_update()
    return out


class _Solid:
    def __init__(self, bm):
        self.bm, self.tree = bm, BVHTree.FromBMesh(bm)
        self.torn = []
        for face in bm.faces:
            if len(face.verts) > 4:
                whole = face.calc_area()
                flat = [(b.co - a.co).cross(c.co - a.co) * 0.5 for a, b, c in
                        ([face.loops[i].vert for i in tri] for tri in _triangles(face))]
                if abs(sum(t.length for t in flat) - whole) > 0.01 * whole + 1e-5 or any(t.dot(face.normal) < -1e-5 for t in flat):
                    self.torn.append(face)


def _rounded(bm, rounds=1):
    """Every face in four, and the corners drawn in toward their neighbours; open ends stay where they are."""
    if rounds > 1:
        _rounded(bm, rounds - 1)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=1, use_grid_fill=True)
    inner = [v for v in bm.verts if not v.is_boundary]
    for _ in range(2):
        bmesh.ops.smooth_vert(bm, verts=inner, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.normal_update()


def _as_large(bm, points, old):
    """Smoothing draws a stone in: back to the height it had and most of the way to its width, or it would stand over its
    own foot, but hardly out of what it was (`old`, its tree), which stays solid."""
    low, high = points.min(axis=0), points.max(axis=0)
    now = np.array([v.co[:] for v in bm.verts])
    least, size = now.min(axis=0), np.maximum(np.ptp(now, axis=0), 1e-6)
    full = low + (now - least) / size * (high - low)
    full[:, [0, 2]] = now[:, [0, 2]] * 0.5 + full[:, [0, 2]] * 0.5
    for v, at in zip(bm.verts, full):
        v.co = at.tolist()
        near, normal, _, far = old.find_nearest(v.co)
        if near is not None and far > BOULDER_OUT and (v.co - near).dot(normal) > 0.0:
            v.co = near + (v.co - near) * (BOULDER_OUT / far)
    middle = float(low[1] + high[1]) * 0.5
    sink = min(BOULDER_SINK, BOULDER_DEEP / max(middle - float(low[1]), 1e-6))
    bm.normal_update()
    down = [min(max((0.3 - v.normal.y) / 0.8, 0.0), 1.0) for v in bm.verts]  # not what looks up: that is walked on
    for v, part in zip(bm.verts, down):
        v.co.y -= max(middle - v.co.y, 0.0) * sink * part
    for v in bm.verts:  # round at the rim, but not a dome: the hero walks over the old top
        if v.normal.y > 0.35:
            on = old.ray_cast((v.co.x, float(high[1]) + 1.0, v.co.z), (0.0, -1.0, 0.0))[0]
            if on is not None:
                v.co.y = max(v.co.y, on.y - BOULDER_TOP)
    bm.normal_update()


def _cut(points, faces):
    """Whether this part is a block: nearly all of its surface looks along three directions square to each other."""
    corner = points[np.asarray(faces)]
    turned = np.cross(corner[:, 1] - corner[:, 0], corner[:, 2] - corner[:, 0])
    area = np.linalg.norm(turned, axis=1)
    normal = turned / np.maximum(area, 1e-9)[:, None]
    first = normal[area.argmax()]
    second = normal[np.where(np.abs(normal @ first) < 0.15, area, -1.0).argmax()]
    third = np.cross(first, second)
    along = np.max(np.abs(normal @ np.stack([first, second, third / max(np.linalg.norm(third), 1e-9)]).T), axis=1) > 0.96
    return area[along].sum() > 0.8 * area.sum()


def _lump(points, faces):
    """Whether this part is loose rubble: a closed stone about as tall as it is wide, broken on all sides (no block, drum or
    slab: those look along few directions, and each of their faces has one that looks the other way)."""
    size = np.ptp(points, axis=0)
    if not LUMP_FACES[0] <= len(faces) <= LUMP_FACES[1] or size.max() > LUMP_MOST or size.min() < 0.42 * size.max():
        return False
    sides = {}
    for face in faces:
        for a, b in ((0, 1), (1, 2), (2, 0)):
            key = (min(face[a], face[b]), max(face[a], face[b]))
            sides[key] = sides.get(key, 0) + 1
    if any(n != 2 for n in sides.values()):
        return False
    corner = points[np.asarray(faces)]
    turned = np.cross(corner[:, 1] - corner[:, 0], corner[:, 2] - corner[:, 0])
    area = np.linalg.norm(turned, axis=1)
    normal = turned / np.maximum(area, 1e-9)[:, None]
    return area[(normal @ normal.T).min(axis=1) < -0.999].sum() < 0.85 * area.sum()


def _flat(corners):
    """Whether these triangles lie in one plane."""
    at = corners.reshape(-1, 3).astype(float)
    return np.linalg.svd(at - at.mean(axis=0), compute_uv=False)[-1] < 0.01


def _told(tree, points, faces, corners, at):
    """The numbers (colour, UV) the old surface has nearest to this place. Asked a little toward the middle of a face, so
    that a corner asks the side it belongs to."""
    place, _, which, _ = tree.find_nearest(at)
    a, b, c = (points[v].astype(float) for v in faces[which])
    uv = np.linalg.lstsq(np.stack([b - a, c - a]).T, np.array(place[:]) - a, rcond=None)[0]
    share = np.clip([1.0 - uv.sum(), uv[0], uv[1]], 0.0, 1.0)
    return (share / share.sum() @ corners[which]).tolist()


def _shrunk(points, now):
    """How far, in metres, a part fell short of where it reached: a sharp tip goes long before an edge does."""
    now = np.asarray(now)
    return float(max((now.min(axis=0) - points.min(axis=0)).max(), (points.max(axis=0) - now.max(axis=0)).max()))


def _sinks(points, faces, now):
    """Whether what the hero stands on of a part is no longer drawn close under it. `now`: places, three to a triangle."""
    at = points[np.asarray(faces)].astype(float)
    turned = np.cross(at[:, 1] - at[:, 0], at[:, 2] - at[:, 0])
    area = np.linalg.norm(turned, axis=1) * 0.5
    top = np.flatnonzero(turned[:, 1] > 1.4 * area)
    if not len(top) or area[top].sum() < STAND_LEAST:
        return False
    rng = np.random.RandomState(1)
    pick = rng.choice(top, 160, p=area[top] / area[top].sum())
    u, v = rng.rand(160), rng.rand(160)
    u, v = np.where(u + v > 1, 1 - u, u), np.where(u + v > 1, 1 - v, v)
    spots = at[pick, 0] + (at[pick, 1] - at[pick, 0]) * u[:, None] + (at[pick, 2] - at[pick, 0]) * v[:, None]
    tree = BVHTree.FromPolygons([tuple(p) for p in now], np.arange(len(now)).reshape(-1, 3).tolist())
    lost = sum(tree.ray_cast((x, y + 0.5, z), (0.0, -1.0, 0.0), 0.5 + STAND)[0] is None for x, y, z in spots)
    return lost > STAND_MISS * len(spots)


def _inner(tree, points, rows):
    """Whether a flat part is the wall two welded stones share: in front of it, too, one is inside a stone. Nobody saw it,
    and between the stones as they are now it would stick out. `tree`: of the part without what is flat."""
    inside = asked = 0
    for tri in points[rows].astype(float):
        way = np.cross(tri[1] - tri[0], tri[2] - tri[0])
        size = np.linalg.norm(way)
        if size < 1e-6:
            continue
        way /= size
        along = (tri[1] - tri[0]) / max(np.linalg.norm(tri[1] - tri[0]), 1e-9)
        # Aslant, to the sides of the stone: straight ahead there may be the next such wall.
        for turn in range(8):
            look = way * 0.35 + along * math.cos(turn * math.pi / 4) + np.cross(way, along) * math.sin(turn * math.pi / 4)
            hit, normal, _, _ = tree.ray_cast((tri.mean(axis=0) + way * 2e-3).tolist(), look.tolist())
            asked += 1
            inside += hit is not None and np.array(normal[:]) @ look > 0.0
    return inside > 0.8 * asked


def _touching(points, parts):
    """For each part (rows of three places) the planes [normal, distance] in which another part lies against it."""
    planes, boxes = [], []
    for rows in parts:
        at = points[rows].reshape(-1, 3, 3).astype(float)
        boxes.append((at.min(axis=(0, 1)), at.max(axis=(0, 1))))
        turned = np.cross(at[:, 1] - at[:, 0], at[:, 2] - at[:, 0])
        size = np.linalg.norm(turned, axis=1)
        keep = size > 0.04
        n = turned[keep] / size[keep][:, None]
        planes.append((n, (at[keep][:, 0] * n).sum(axis=1), at[keep].min(axis=1), at[keep].max(axis=1)))
    found = [[] for _ in parts]
    low, high = np.array([b[0] for b in boxes]), np.array([b[1] for b in boxes])
    for i in range(len(parts)):
        near = np.flatnonzero((low <= high[i] + CONTACT).all(axis=1) & (high >= low[i] - CONTACT).all(axis=1))
        for k in near:
            if k <= i or len(planes[i][0]) * len(planes[k][0]) > 250000:
                continue
            (n, d, lo, hi), (m, e, lo2, hi2) = planes[i], planes[k]
            against = (n @ m.T < -0.99) & (np.abs(d[:, None] + e[None]) < CONTACT)
            against &= (np.minimum(hi[:, None], hi2[None]) - np.maximum(lo[:, None], lo2[None]) > -CONTACT).all(axis=2)
            for a, b in zip(*np.nonzero(against)):
                found[i].append((n[a], d[a]))
                found[k].append((m[b], e[b]))
    return found


def _stones(points, faces, touching=False):
    """The stones one part was welded of: [which faces, edges it shares with its neighbours] each, edges in its own numbers. Where four faces meet in
    an edge two closed stones touch; where a surface turns inward round a stone its neighbour begins (a joint of a wall); not with `touching`: closed ones only."""
    faces = np.asarray(faces)
    at = points[faces].astype(float)
    normal = np.cross(at[:, 1] - at[:, 0], at[:, 2] - at[:, 0])
    normal /= np.maximum(np.linalg.norm(normal, axis=1), 1e-9)[:, None]
    edges = {}
    for i, face in enumerate(faces.tolist()):
        for a, b in ((0, 1), (1, 2), (2, 0)):
            edges.setdefault((min(face[a], face[b]), max(face[a], face[b])), []).append(i)
    owner, seams = list(range(len(faces))), []

    def find(i):
        while owner[i] != i:
            owner[i] = owner[owner[i]]
            i = owner[i]
        return i

    for key, two in edges.items():
        if len(two) == 2:
            one, other = two
            far = next((v for v in faces[other].tolist() if v not in key), key[0])
            if not touching and normal[one] @ normal[other] < JOINT and (points[far] - points[key[0]]) @ normal[one] > 0.004:
                seams.append(key)
            else:
                owner[find(one)] = find(other)
        elif len(two) > 2:
            seams.append(key)
    whole = np.array([find(i) for i in range(len(faces))])
    out = []
    for name in np.unique(whole):
        its = np.flatnonzero(whole == name)
        number = {v: k for k, v in enumerate(np.unique(faces[its]).tolist())}
        out.append((its, [(number[a], number[b]) for a, b in seams if any(whole[i] == name for i in edges[a, b])]))
    return out


def _rolled(points, faces, corners, wide, joints=(), touching=False, against=()):
    """A part that bulges everywhere, made anew as a ball of `wide` metres would wear it: its broad planes moved in by that
    much, and the ball rolled over what they enclose. So a narrow bevel the builder gave it goes, and no edge is skipped for
    want of room. `joints`: edges where a neighbour goes on; it is closed there, and round. `against`: planes [normal,
    distance] in which another part lies against it. Returns places, normals and rows as soften_part does, or None: not
    such a part."""
    faces, asked = np.asarray(faces), wide
    at = points[faces].astype(float)
    turned = np.cross(at[:, 1] - at[:, 0], at[:, 2] - at[:, 0])
    area = np.linalg.norm(turned, axis=1)
    keep = area > 1e-9
    normal, area = turned[keep] / area[keep][:, None], area[keep] * 0.5
    size = np.ptp(points, axis=0)
    off = (points[None].astype(float) @ normal.T[None])[0] - (at[keep][:, 0] * normal).sum(axis=1)
    if area[off.max(axis=0) > 0.012 + 0.01 * size.min()].sum() > 0.02 * area.sum():
        return None
    shared = points[np.array(joints)] if len(joints) else np.zeros((0, 2, 3))

    def ringed(own):
        """Whether shared edges run all the way round in this plane, not only along one side of it; of stones that only
        touch they need not: one lies on the other."""
        if touching and abs(own[0][1]) > 0.8:
            return (np.abs(shared.reshape(-1, 3) @ own[0] - own[1]) < 0.02).sum() >= 3
        inside = np.flatnonzero((np.abs(shared @ own[0] - own[1]) < 0.02).all(axis=1))
        ends = [v for k in inside for v in joints[k]]
        return len(inside) >= 3 and all(ends.count(v) > 1 for v in ends)

    # The planes of its hull; an open side, which another stone or the ground closes, is one of them.
    hull = bmesh.new()
    for p in points:
        hull.verts.new(p)
    bmesh.ops.convex_hull(hull, input=hull.verts[:])
    hull.normal_update()
    planes = []  # [normal, distance, area, places]
    for face in sorted(hull.faces, key=lambda f: -f.calc_area()):
        n, d = np.array(face.normal[:]), float(face.normal.dot(face.verts[0].co))
        for own in planes:
            if own[0] @ n > 0.9986 and all(abs(own[0] @ np.array(v.co[:]) - own[1]) < 0.01 for v in face.verts):
                own[2] += face.calc_area()
                own[3] += [v.co[:] for v in face.verts]
                break
        else:
            planes.append([n, d, face.calc_area(), [v.co[:] for v in face.verts]])
    hull.free()
    edges = {}
    for face in faces:
        for a, b in ((0, 1), (1, 2), (2, 0)):
            key = (min(face[a], face[b]), max(face[a], face[b]))
            edges[key] = edges.get(key, 0) + 1
    rim = points[sorted({v for key, n in edges.items() if n == 1 for v in key} - {v for pair in joints for v in pair})]
    caps, closed = [], np.zeros(len(rim), bool)
    for own in planes:
        on = np.abs(rim @ own[0] - own[1]) < 0.02 if len(rim) else closed
        if on.sum() >= 3 and not (normal @ own[0] > 0.99).any():
            caps.append(own)
            closed |= on
    if not closed.all():
        return None
    # Toward a neighbour it is rounded only a little, or a dark gap would open between them.
    seams = [own for own in planes if not any(own is cap for cap in caps)
             and (len(shared) and ringed(own) and (touching or not (normal @ own[0] > 0.99).any())
                  or any(n @ own[0] > 0.99 and abs(d - own[1]) < CONTACT for n, d in against))]

    def breadth(own):
        """How wide a plane's face is: a bevel is a long narrow one."""
        q = np.array(own[3])
        return own[2] / max(np.linalg.norm(q.max(axis=0) - q.min(axis=0)), 1e-6)
    broad = [own for own in planes if breadth(own) > 0.75 * wide or any(own is cap for cap in caps + seams)]
    if len(broad) < 4 or len(broad) > 60:
        return None
    for _ in range(3):
        n = np.array([own[0] for own in broad])
        d = np.array([own[1] + (wide if any(own is cap for cap in caps) else -SEAM * wide if any(own is seam for seam in seams) else -wide)
                      for own in broad])
        i, j, k = np.array([(a, b, c) for a in range(len(n)) for b in range(a) for c in range(b)]).T
        sets = np.stack([n[i], n[j], n[k]], axis=1)
        fit = np.abs(np.linalg.det(sets)) > 1e-4
        inner = np.linalg.solve(sets[fit], np.stack([d[i], d[j], d[k]], axis=1)[fit][:, :, None])[:, :, 0]
        inner = inner[(inner @ n.T <= d + 1e-5).all(axis=1)]
        if len(inner) >= 4:
            break
        wide *= 0.6  # thinner somewhere than the ball is
    else:
        return None
    _, first = np.unique(np.round(inner * 1e3).astype(np.int64), axis=0, return_index=True)
    places, ways = [], []
    for v in inner[first]:
        near = n[np.abs(n @ v - d) < 2e-4 * (1.0 + np.abs(d))]
        out = list(near)
        for a in range(len(near)):
            for b in range(a):
                if wide < SMALL or near[a] @ near[b] > ONE_FACE:
                    continue  # so blunt that one face and the light on it make it round
                between = near[a] + near[b]
                # Only two planes that share an edge: nothing else of this corner looks further that way.
                if np.linalg.norm(between) > 0.3 and ((near @ between) <= near[a] @ between + 1e-6).all():
                    out.append(between)
        if len(out) > len(near) + 1:
            out.append(near.sum(axis=0))
        for way in out:
            length = np.linalg.norm(way)
            if length > 1e-6:
                places.append(v + way / length * wide)
                ways.append(way / length)
    places, ways = np.array(places), np.array(ways)
    _, first = np.unique(np.round(places * 2e3).astype(np.int64), axis=0, return_index=True)
    places, ways = places[first], ways[first]
    made = bmesh.new()
    turn = [made.verts.new(p) for p in places]
    made.verts.index_update()
    bmesh.ops.convex_hull(made, input=turn)
    made.normal_update()
    light = made.loops.layers.float_color.new("light")
    for face in made.faces:
        for loop in face.loops:
            loop[light] = [*ways[loop.vert.index], 0.0]
    for seam in seams:
        cut = bmesh.ops.bisect_plane(made, geom=made.verts[:] + made.edges[:] + made.faces[:], plane_co=seam[0] * seam[1],
                                     plane_no=seam[0], clear_outer=True)["geom_cut"]
        ring = [e for e in cut if isinstance(e, bmesh.types.BMEdge) and e.is_boundary]
        for face in bmesh.ops.holes_fill(made, edges=ring, sides=0)["faces"] if ring else ():
            if face.normal.dot(seam[0]) < 0.0:
                face.normal_flip()
            for loop in face.loops:
                loop[light] = [*seam[0], 0.0]
    # The open sides last: a seam that reaches one could not be closed after it.
    for cap in caps:
        bmesh.ops.bisect_plane(made, geom=made.verts[:] + made.edges[:] + made.faces[:], plane_co=cap[0] * cap[1],
                               plane_no=cap[0], clear_outer=True)
    # Two seams close to one plane, or one along an edge, may leave a side open still: it is closed here, or the stone is
    # not made this way.
    def torn():
        return [e for e in made.edges if e.is_boundary
                and not any(all(abs(v.co.dot(cap[0]) - cap[1]) < 1e-3 for v in e.verts) for cap in caps)]
    bmesh.ops.remove_doubles(made, verts=made.verts[:], dist=1e-4)
    if torn():
        COUNTS["closed"] += 1
        for face in bmesh.ops.holes_fill(made, edges=torn(), sides=0)["faces"]:
            face.normal_update()
            if face.normal.dot(face.calc_center_median() - Vector(inner.mean(axis=0))) < 0.0:
                face.normal_flip()
            for loop in face.loops:
                loop[light] = [*face.normal, 0.0]
    if torn():
        COUNTS["torn"] += 1
        made.free()
        return _rolled(points, faces, corners, asked * 0.6, joints, touching, against) if asked > 0.05 else None
    # The colours run over the old corners: cuts at the heights where it had some keep the grime at its foot.
    level, heights = -math.inf, []
    for y in np.unique(np.round(points[:, 1], 2)):
        if y > level + 0.3:
            heights.append(float(y))
            level = y
    for y in heights[1:-1]:
        bmesh.ops.bisect_plane(made, geom=made.verts[:] + made.edges[:] + made.faces[:], plane_co=(0.0, y, 0.0), plane_no=(0.0, 1.0, 0.0))
    bmesh.ops.triangulate(made, faces=[f for f in made.faces if len(f.verts) > 3])
    made.normal_update()
    tree = BVHTree.FromPolygons(points.tolist(), faces.tolist())
    out_p, out_n, out_c = [], [], []
    told = {}
    for face in made.faces:
        if face.calc_area() < 1e-8:
            continue
        for loop in face.loops:
            row = _told(tree, points, faces, corners, loop.vert.co.lerp(face.calc_center_median(), 0.03))
            for other in told.setdefault(loop.vert, []):
                if np.abs(np.asarray(other) - np.asarray(row)).max(initial=0.0) < SAME_COLOUR:
                    row = other
                    break
            else:
                told[loop.vert].append(row)
            out_p.append(loop.vert.co[:])
            way = face.normal.copy()
            way.x, way.y, way.z = loop[light][0], loop[light][1], loop[light][2]
            out_n.append((way if way.length > 0.1 else face.normal).normalized()[:])
            out_c.append(row)
    made.free()
    # A tip that went too far back, or a stone that lost the plane that ended it.
    if len(out_p) < 12 or _shrunk(points, out_p) > (SEAM_BACK if len(joints) and touching else SHRINKS) or _shrunk(np.array(out_p), points) > 0.03 \
            or _sinks(points, faces, out_p):
        return _rolled(points, faces, corners, asked * 0.6, joints, touching, against) if asked > 0.05 else None
    return out_p, out_n, out_c


def joints_of(joints, used):
    """Edges in the numbers of `used`, those of them that are left."""
    number = {int(v): k for k, v in enumerate(used)}
    return [(number[a], number[b]) for a, b in joints if a in number and b in number]


def soften_part(points, faces, corners, bevel, rounded=False, worn=False, loose=False, lumps=False, joints=(), eaten=False, against=()):
    """One part. `corners`: a row of numbers (colour, UV) for each corner of each face. Returns places, normals and rows,
    three to a triangle."""
    bm, carried = _made(points, faces, corners)
    size = points.max(axis=0) - points.min(axis=0)
    boulder = loose and bevel and len(faces) <= BOULDER_FACES and size.max() <= BOULDER_MOST and size.min() >= THINNEST
    boulder = boulder and (worn or lumps and not _cut(points, faces) and _lump(points, faces))
    # Columns of basalt side by side are no boulders: each round by itself, one could see between them.
    boulder = boulder and sum(abs(n[1]) < 0.5 for n, _ in against) < 3
    rounded = (rounded and len(faces) <= ROUND_FACES or boulder) and size.max() >= ROUND_LEAST
    if rounded:
        old = BVHTree.FromBMesh(bm)
        _rounded(bm, 2 if boulder and size.max() > BOULDER_TWICE else 1)
        if boulder and len(faces) > BOULDER_FINE:
            step = sum(e.calc_length() for e in bm.edges) / len(bm.edges)
            for _ in range(min(int(2.0 * (BOULDER_WEAR * float(np.median(size)) / step) ** 2), 16)):
                bmesh.ops.smooth_vert(bm, verts=[v for v in bm.verts if not v.is_boundary], factor=0.5,
                                      use_axis_x=True, use_axis_y=True, use_axis_z=True)
        if boulder:
            _as_large(bm, points, old)
            if _sinks(points, faces, [v.co[:] for tri in bm.calc_loop_triangles() for v in (loop.vert for loop in tri)]):
                bm.free()  # not one to walk on
                return soften_part(points, faces, corners, bevel, False, worn, False, False, joints, eaten, against)
        bevel = False
        COUNTS["rounded"] += 1
    elif eaten and len(faces) >= EATEN_FACES:
        before, level = [v.co.copy() for v in bm.verts], [v.normal.y > 0.6 for v in bm.verts]
        for _ in range(EATEN_TIMES):
            bmesh.ops.smooth_vert(bm, verts=[v for v in bm.verts if not v.is_boundary], factor=0.5,
                                  use_axis_x=True, use_axis_y=True, use_axis_z=True)
        for v, was in zip(bm.verts, before):  # it stays solid where it was: no corner goes far from there
            way = v.co - was
            v.co = was + way * min(1.0, EATEN_FAR / max(way.length, 1e-6))
        # Those held back stand out as thorns: once more, and the silhouette still ends where it did.
        high = max(v.co.y for v in bm.verts)
        bmesh.ops.smooth_vert(bm, verts=[v for v in bm.verts if not v.is_boundary], factor=0.5,
                              use_axis_x=True, use_axis_y=True, use_axis_z=True)
        low = min(v.co.y for v in bm.verts)
        tall = max(max(v.co.y for v in bm.verts) - low, 1e-6)
        for v in bm.verts:
            v.co.y = low + (v.co.y - low) * (high - low) / tall
        for v, was, up in zip(bm.verts, before, level):
            if up:
                way = v.co - was
                v.co = was + way * min(1.0, EATEN_TOP / max(way.length, 1e-6))
        bm.normal_update()
        bevel, rounded = False, True
        COUNTS["rounded"] += 1
    widest, share = (WORN_WIDEST, WORN_SHARE) if worn else (WIDEST, SHARE)
    if not loose:
        widest, share = widest * COURSE, share * COURSE
    if bevel and size.min() >= THINNEST:
        ball = min(widest, share * float(size.min()))
        got = _rolled(points, np.asarray(faces), corners, ball, joints, True, against)
        if not got:
            stones = _stones(points, faces, True)
            # A few faces by themselves are the flat lid of a stone: the stone is left open there, and not rounded.
            if 1 < len(stones) <= MOST_STONES and all(len(mine) >= 8 or _flat(points[np.asarray(faces)[mine]]) for mine, _ in stones):
                got, body, all_round = [[], [], []], [], True
                touch = _touching(points, [np.asarray(faces)[mine] for mine, _ in stones])
                flat = [len(mine) < 8 for mine, _ in stones]
                bulk = [mine for (mine, _), thin in zip(stones, flat) if not thin]
                bulk = BVHTree.FromPolygons(points.tolist(), np.asarray(faces)[np.concatenate(bulk)].tolist()) if bulk else None
                before = dict(COUNTS)
                for (mine, shared), beside, thin in zip(stones, touch, flat):
                    if thin and bulk and _inner(bulk, points, np.asarray(faces)[mine]):
                        continue
                    body.append(mine)
                    used, own = np.unique(np.asarray(faces)[mine], return_inverse=True)
                    made = COUNTS["rolled"] + COUNTS["rounded"]
                    row = soften_part(points[used], own.reshape(-1, 3), corners[mine], bevel, False, worn, loose, False,
                                      () if worn else shared, False, [*beside, *against])
                    all_round = all_round and COUNTS["rolled"] + COUNTS["rounded"] > made
                    for all_, its in zip(got, row):
                        all_ += its
                bm.free()
                if len(body) < len(stones) and not all_round:
                    # Some stones of an arch round and some not, it would look broken: one body, without the walls inside.
                    COUNTS.update(before)
                    COUNTS["one body"] += 1
                    mine = np.sort(np.concatenate(body))
                    used, own = np.unique(np.asarray(faces)[mine], return_inverse=True)
                    return soften_part(points[used], own.reshape(-1, 3), corners[mine], bevel, False, worn, loose, False,
                                       joints_of(joints, used), False, against)
                return tuple(got)
            stones = _stones(points, faces)
            got = [[], [], []] if 1 < len(stones) <= MOST_STONES else None
            for mine, joints in stones if got else ():
                used, own = np.unique(np.asarray(faces)[mine], return_inverse=True)
                one = points[used]
                wide = min(widest, share * float(np.ptp(one, axis=0).min()), ball)
                row = _rolled(one, own.reshape(-1, 3), corners[mine], wide * (1.0 if loose and worn else COURSE),
                              joints, False, against) if wide > LEAST else None
                if not row:
                    got = None
                    break
                for all_, its in zip(got, row):
                    all_ += its
        if got:
            bm.free()
            COUNTS["rolled"] += 1
            return tuple(got)
    narrow = 0.0 if bevel else min(widest, share * float(size.min()))  # how wide its bevels are, or its builder's
    if bevel and size.min() >= THINNEST:
        old = _Solid(bm)
        cut = min(widest, share * float(size.min()))
        base, _ = _made(points, faces, corners)
        base.edges.layers.float.new("bevel_weight_edge")  # first of all: a new layer makes every edge held so far void
        _join_flat(base, carried_of(base, corners))
        base.edges.index_update()
        widths, ends = {}, {}
        for edge in base.edges:
            turn = _meet(edge)
            if turn is not None and turn < (WORN_SHARP if worn else SHARP) and edge.is_convex:
                wide = min(cut, _room(edge))
                if wide > LEAST:
                    widths[edge.index], ends[edge.index] = wide, edge
        for again in range(9):
            if not widths:
                COUNTS["given up"] += again > 0
                break
            new = _bevelled(base, widths, cut, 1 if cut < SMALL else 3 if worn else 2)
            wrong = _wrong(old, _Solid(new), cut)
            if not wrong:
                bm.free()
                bm, carried, narrow = new, carried_of(new, corners), cut  # its builder's own bevels are as wide
                COUNTS["in places"] += again > 0
                break
            new.free()
            tight = [i for i, edge in ends.items() if i in widths and any(_reach(edge, at) < 1.2 * widths[i] + 0.1 * cut for at in wrong)]
            for i in tight or list(widths):
                widths[i] *= 0.5
                if widths[i] < LEAST:
                    del widths[i]
        else:
            COUNTS["given up"] += 1
        base.free()
        COUNTS["parts"] += 1
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    bm.normal_update()
    bm.faces.index_update()
    bm.faces.ensure_lookup_table()
    # Triangles that lie in one plane count as the one broad face they are.
    plane = list(range(len(bm.faces)))

    def find(i):
        while plane[i] != i:
            plane[i] = plane[plane[i]]
            i = plane[i]
        return i

    for edge in bm.edges:
        turn = _meet(edge)
        if turn is not None and turn > 0.9995:
            a, b = edge.link_faces
            plane[find(a.index)] = find(b.index)
    area = {}
    for face in bm.faces:
        area[find(face.index)] = area.get(find(face.index), 0.0) + face.calc_area()

    def broad(edge):
        """Whether both faces of an edge go further from it than a bevel does."""
        return all(area[find(face.index)] > 1.7 * narrow * edge.calc_length() for face in edge.link_faces)

    wide = [area[find(face.index)] > 1.7 * narrow * max(edge.calc_length() for edge in face.edges) for face in bm.faces]

    out_p, out_n, out_c = [], [], []
    for face in bm.faces:
        if face.calc_area() < 1e-8:
            continue
        for loop in face.loops:
            # Every face round this corner that is reached over soft edges has its say, the broad ones far more.
            vert, seen, turned = loop.vert, {face}, face.normal * 0.0
            wait, told = [face], set()
            while wait:
                one = wait.pop()
                flat = find(one.index)
                if flat not in told:
                    told.add(flat)
                    turned = turned + one.normal * area[flat] ** 2
                for edge in one.edges:
                    if vert in edge.verts:
                        turn = _meet(edge)
                        if turn is not None and (rounded or turn > (BROAD if broad(edge) else TURNS)):
                            for other in edge.link_faces:
                                # Where a bevel runs out, two broad faces meet round it: they keep their own light.
                                least = BROAD if wide[face.index] and wide[other.index] else TURNS
                                if other not in seen and (rounded or other.normal.dot(face.normal) > least):
                                    seen.add(other)
                                    wait.append(other)
            if turned.length < 1e-12 or turned.normalized().dot(face.normal) < 0.2:
                turned = face.normal
            out_p.append(vert.co[:])
            out_n.append(turned.normalized()[:])
            out_c.append([x for layer in carried for x in loop[layer]][:corners.shape[2]])
    bm.free()
    return out_p, out_n, out_c


def _had_snow(places, index, white):
    """Whether snow lay on a surface: on what was laid out as decoration there is none. `white`: the tree of the old snow."""
    at = places[index].astype(float)
    turned = np.cross(at[:, 1] - at[:, 0], at[:, 2] - at[:, 0])
    size = np.linalg.norm(turned, axis=1)
    top = np.flatnonzero((turned[:, 1] > 0.75 * size) & (size > 1e-6))
    return sum(white.find_nearest(at[k].mean(axis=0).tolist(), 0.15)[0] is not None for k in top) > 0.5 * len(top)


def _snow(stones):
    """Snow on what looks up of `stones`, [places, normals] each, three rows to a triangle: thin at its edge, deeper where
    the stone is level. The same pair."""
    at = np.concatenate([p for p, _ in stones]).reshape(-1, 3, 3).astype(float)
    light = np.concatenate([n for _, n in stones]).reshape(-1, 3, 3).astype(float)
    turned = np.cross(at[:, 1] - at[:, 0], at[:, 2] - at[:, 0])
    size = np.linalg.norm(turned, axis=1)
    keep = (size > 1e-7) & (turned[:, 1] > 0.3 * size)
    # Cut where the light says it is too steep, not along the triangles: the edge of the snow is a line, not a row of teeth.
    held, lit = [], []
    whole = (turned[:, 1] > 0.72 * size) & (size > 2.0 * SNOW_WHOLE)
    for tri, ways, all_ in zip(at[keep], light[keep], whole[keep]):
        up = np.maximum(ways[:, 1] - SNOW_UP, 1e-3 if all_ else -2.0)
        ring = []
        for a, b in ((0, 1), (1, 2), (2, 0)):
            if up[a] >= 0.0:
                ring.append((tri[a], ways[a]))
            if (up[a] >= 0.0) != (up[b] >= 0.0):
                k = up[a] / (up[a] - up[b])
                ring.append((tri[a] + (tri[b] - tri[a]) * k, ways[a] + (ways[b] - ways[a]) * k))
        for k in range(1, len(ring) - 1):
            held += [ring[0][0], ring[k][0], ring[k + 1][0]]
            lit += [ring[0][1], ring[k][1], ring[k + 1][1]]
    if not held:
        return np.zeros((0, 3)), np.zeros((0, 3))
    at, light = np.array(held).reshape(-1, 3, 3), np.array(lit).reshape(-1, 3, 3)
    _, same = np.unique(np.round(at.reshape(-1, 3) * 1e3).astype(np.int64), axis=0, return_inverse=True)
    corner = same.ravel().reshape(-1, 3)
    edges = np.sort(np.concatenate([corner[:, [0, 1]], corner[:, [1, 2]], corner[:, [2, 0]]]), axis=1)
    edge, often = np.unique(edges, axis=0, return_counts=True)
    level = np.zeros((corner.max() + 1, 3))
    np.add.at(level, corner.ravel(), light.reshape(-1, 3))
    level /= np.maximum(np.linalg.norm(level, axis=1), 1e-9)[:, None]
    deep = np.clip((level[:, 1] - SNOW_UP) / (0.97 - SNOW_UP), 0.0, 1.0)
    deep[edge[often == 1].ravel()] = 0.0
    lift = SNOW_EDGE + (SNOW_DEEP - SNOW_EDGE) * deep[corner.ravel()]
    out = at.reshape(-1, 3).copy()
    out[:, 1] += lift
    return out, level[corner.ravel()]


def _spikes(points, index):
    """Which triangles of a surface of ice are icicles: [[their numbers, the middle of the top, the tip]]."""
    _, same = np.unique(np.round(points * PLACE).astype(np.int64), axis=0, return_inverse=True)
    faces = same.ravel()[index]
    part = parts_of(faces, int(faces.max()) + 1)
    found = []
    for which in np.unique(part):
        mine = np.flatnonzero(part == which)
        # Four sides that meet in one tip below (icicles() in frozen_blocks.py).
        if len(mine) != 4 or len(np.unique(faces[mine])) != 5:
            continue
        corner, times = np.unique(faces[mine], return_counts=True)
        at = np.array([points[index[mine]][faces[mine] == one][0] for one in corner], float)
        tip = at[times.argmax()]
        if times.max() == 4 and tip[1] <= at[:, 1].min():
            found.append([mine, at[times < 4].mean(axis=0), tip])
    return found


def _hung(tree, old, top, tip):
    """How far to move an icicle so that it hangs from the stones as they are now, its body outside them; None: nowhere.
    `old`: the tree of what they were. Where nothing changed it stays."""
    def depth(at):
        near, normal, _, far = tree.find_nearest(at.tolist())
        return 9.0 if near is None else math.copysign(far, (at - np.array(near[:])) @ np.array(normal[:]))

    same = [[tree_.find_nearest(at.tolist())[0] for tree_ in (tree, old)] for at in (top, top + (tip - top) * 0.5)]
    if all(a is not None and b is not None and (a - b).length < 0.05 for a, b in same):
        return np.zeros(3)
    moves = [np.array([math.cos(k * math.pi / 4) * aside, up, math.sin(k * math.pi / 4) * aside])
             for aside in ICICLE_ASIDE for up in ICICLE_UP for k in range(8 if aside else 1)]
    for move in sorted(moves, key=lambda m: float(np.linalg.norm(m))):
        if -0.12 < depth(top + move) < 0.05 and all(depth(top + (tip - top) * k + move) > 0.01 for k in (0.35, 0.6, 1.0)):
            return move
    return None


def _stacked(boxes):
    """Which of these parts, [low, high] each, are courses of one spire: another stands on them or they on it."""
    found = set()
    for i, (low, high) in enumerate(boxes):
        for k, (base, top) in enumerate(boxes):
            if i == k:
                continue
            middle = (base + top) * 0.5
            # The one above begins within the upper part of this one, goes on well over it and keeps to its middle.
            tall = high[1] - low[1]
            if (high[1] - 0.45 * tall < base[1] < high[1] + 0.1 * tall and top[1] > high[1] + 0.4 * tall
                    and all(abs(middle[a] - (low[a] + high[a]) * 0.5) < 0.3 * (high[a] - low[a]) for a in (0, 2))):
                found |= {i, k}
    return found


def soften_surface(doc, chunk, prim, bevel, rounded=False, worn=False, snow=(), lumps=False, eaten=False, made=None):
    """The new arrays of a surface: {attribute: values}, index. `snow`: the stones it lies on, for a surface of snow;
    `made`: its places and triangles, where they are not those of the file any more."""
    names = [n for n in prim["attributes"] if n not in ("POSITION", "NORMAL")]
    got = {n: values(doc, chunk, prim["attributes"][n]) for n in names}
    points, index = made or (values(doc, chunk, prim["attributes"]["POSITION"]),
                             values(doc, chunk, prim["indices"])[:, 0].astype(np.int64).reshape(-1, 3))
    extra = [got[n] / (np.iinfo(got[n].dtype).max if got[n].dtype != np.float32 else 1.0) for n in names]
    extra = np.concatenate(extra + [np.zeros((len(points), 0))], axis=1)
    _, first, same = np.unique(np.round(points * PLACE).astype(np.int64), axis=0, return_index=True, return_inverse=True)
    same = same.ravel()
    faces = same[index]
    part = parts_of(faces, len(first))
    p, n, c, loose = [], [], [], []
    light = values(doc, chunk, prim["attributes"]["NORMAL"])
    goods = bool(GOODS.match(doc["materials"][prim["material"]]["name"])) if "material" in prim else False
    stacked = set()
    if worn:
        every = np.unique(part)
        boxes = [points[index[part == which].ravel()] for which in every]
        stacked = {every[i] for i in _stacked([(b.min(axis=0), b.max(axis=0)) for b in boxes])}
    every = np.unique(part)
    near = {}
    if bevel and not snow and 1 < len(every) <= MOST_PARTS:
        near = dict(zip(every, _touching(points, [index[part == which] for which in every])))
    for which in every:
        mine = np.nonzero(part == which)[0]
        if snow:
            row = index[mine].ravel()
            if len(mine) == 1:
                loose += row.tolist()
            else:
                p += points[row].tolist()
                n += light[row].tolist()
                c += extra[row].tolist()
            continue
        used, local = np.unique(faces[mine], return_inverse=True)
        thick = not goods or np.ptp(points[first[used]], axis=0).min() >= GOODS_THINNEST
        a, b, d = soften_part(points[first[used]], local.reshape(-1, 3).tolist(), extra[index[mine]], bevel and thick, rounded, worn,
                              which not in stacked, lumps, (), eaten, near.get(which, ()))
        p += a
        n += b
        c += d
    if loose:
        a, b = _snow(snow)
        p += a.tolist()
        n += b.tolist()
        c += [extra[loose[0]].tolist()] * len(a)
    flat = np.concatenate([np.array(p, np.float32), np.array(n, np.float32), np.array(c, np.float32).reshape(len(p), -1)], axis=1)
    # As close as the game keeps them itself: what differs by less is one corner.
    fine = np.array([1e4] * 3 + [250.0] * 3 + [w for name in names for w in
                    [2e4 if name.startswith("TEXCOORD") else 128.0] * got[name].shape[1]])
    _, first, same = np.unique(np.round(flat * fine).astype(np.int64), axis=0, return_index=True, return_inverse=True)
    flat, out, at = flat[first], {"POSITION": None, "NORMAL": None}, 6
    out["POSITION"], out["NORMAL"] = flat[:, :3], flat[:, 3:6]
    for name in names:
        kind, width = got[name].dtype, got[name].shape[1]
        own = flat[:, at:at + width]
        out[name] = own if kind == np.float32 else np.round(np.clip(own, 0.0, 1.0) * np.iinfo(kind).max).astype(kind)
        at += width
    return out, same.ravel()


def _keep(fresh, prim, out, index):
    """Notes the new arrays of a surface by the numbers of their accessors; how many triangles it has."""
    for key, got in out.items():
        fresh[prim["attributes"][key]] = got
    fresh[prim["indices"]] = index.astype(np.uint32 if index.max() > 65534 else np.uint16)[:, None]
    return len(index) // 3


def soften(path, normals_only=False, again=False):
    """Returns (triangles before, after), or None: the file was left alone."""
    doc, chunk = read(path)
    mark = doc["asset"].setdefault("extras", {})
    if mark.get("soft_edges") and not again:
        return None
    if CREATURE.search("/" + path) or doc.get("skins") or doc.get("images") or os.path.exists(path[:-4] + ".vat"):
        return None
    fresh, before, after = {}, 0, 0  # number of an accessor -> its new values
    stones, late = [], []  # what snow lies on and ice hangs from, as it is now; what waits for it. Props and decor apart
    white = [values(doc, chunk, p["attributes"]["POSITION"])[values(doc, chunk, p["indices"])[:, 0].astype(np.int64)]
             for m in doc.get("meshes", []) for p in m["primitives"] if doc["materials"][p.get("material", 0)]["name"].startswith("snow")
             ] if doc.get("materials") else []
    if white:
        white = np.concatenate(white)
        white = BVHTree.FromPolygons(white.tolist(), np.arange(len(white)).reshape(-1, 3).tolist())
    for mesh in doc.get("meshes", []):
        for prim in mesh["primitives"]:
            count = doc["accessors"][prim["indices"]]["count"] // 3
            before += count
            name = re.sub(r"\.\d+$", "", doc["materials"][prim["material"]]["name"]) if "material" in prim else ""
            plain = not prim.get("targets") and prim.get("mode", 4) == 4
            if name in ("snow", "ice") and plain and not normals_only:
                late.append((name, prim))
                continue
            if LEFT.match(name) or not plain:
                after += count
                if plain and not name.startswith(("eye", "shade")):
                    row = values(doc, chunk, prim["indices"])[:, 0].astype(np.int64)
                    stones.append([values(doc, chunk, prim["attributes"][key])[row] for key in ("POSITION", "NORMAL")] + [name, False])
                continue
            rounded = not normals_only and bool(ROUND.match(name) or name == "cave" and ROUND_STONE.search("/" + path))
            out, index = soften_surface(doc, chunk, prim, not (normals_only or THIN.match(name)), rounded, bool(WORN.match(name)),
                                        (), bool(LUMPS.match(name)), bool(EATEN.search("/" + path)))
            stones.append([out["POSITION"][index], out["NORMAL"][index], name, bool(white) and _had_snow(
                values(doc, chunk, prim["attributes"]["POSITION"]),
                values(doc, chunk, prim["indices"])[:, 0].astype(np.int64).reshape(-1, 3), white)])
            after += _keep(fresh, prim, out, index)
    hanging = []
    for prim in [prim for name, prim in late if name == "ice"]:
        places = values(doc, chunk, prim["attributes"]["POSITION"])
        index = values(doc, chunk, prim["indices"])[:, 0].astype(np.int64).reshape(-1, 3)
        spikes = _spikes(places, index)
        body = np.ones(len(index), bool)
        for mine, _, _ in spikes:
            body[mine] = False
        out, got = soften_surface(doc, chunk, prim, True, made=(places, index[body])) if body.any() else (None, None)
        if body.any():
            stones.append([out["POSITION"][got], out["NORMAL"][got], "ice", False])
        hanging.append((prim, places, index, spikes, out, got))
    if any(spikes for _, _, _, spikes, _, _ in hanging) and stones:
        solid = np.concatenate([s[0] for s in stones])
        tree = BVHTree.FromPolygons(solid.tolist(), np.arange(len(solid)).reshape(-1, 3).tolist())
        was = [places[np.delete(index, np.concatenate([[], *[s[0] for s in spikes]]).astype(int), axis=0)].reshape(-1, 3)
               for _, places, index, spikes, _, _ in hanging]
        for m in doc["meshes"]:
            for p in m["primitives"]:
                name = doc["materials"][p["material"]]["name"] if "material" in p else ""
                if not name.startswith(("snow", "ice", "eye", "shade")) or name.startswith("ice_"):
                    was.append(values(doc, chunk, p["attributes"]["POSITION"])[values(doc, chunk, p["indices"])[:, 0].astype(np.int64)])
        was = np.concatenate(was).astype(float)
        old = BVHTree.FromPolygons(was.tolist(), np.arange(len(was)).reshape(-1, 3).tolist())
    for prim, places, index, spikes, out, got in hanging:
        places, stay = places.copy(), []
        for mine, top, tip in spikes:
            move = _hung(tree, old, top, tip) if stones else np.zeros(3)
            if move is not None:
                rows = np.unique(index[mine])
                places[rows] += move.astype(places.dtype)
                stay.append(mine)
        if stay:
            more, its = soften_surface(doc, chunk, prim, False, made=(places, index[np.concatenate(stay)]))
            its, out = (its, more) if out is None else (np.concatenate([got, its + len(out["POSITION"])]),
                                                        {key: np.concatenate([out[key], more[key]]) for key in out})
            got = its
        # Where nothing is left a surface still has a triangle, of no size.
        after += _keep(fresh, prim, *((out, got) if out is not None else ({}, np.zeros(3, np.int64))))
    for prim in [prim for name, prim in late if name == "snow"]:
        bare = [s[:2] for s in stones if s[3]]
        if bare:
            after += _keep(fresh, prim, *soften_surface(doc, chunk, prim, False, snow=bare))
        else:
            after += doc["accessors"][prim["indices"]]["count"] // 3
    if not fresh:
        return None
    # The file again from its accessors, one view for each.
    views, data = [], b""
    for i, a in enumerate(doc["accessors"]):
        got = fresh.get(i)
        view = dict(doc["bufferViews"][a["bufferView"]])
        if got is None:
            got = values(doc, chunk, i)
        else:
            a["count"] = len(got)
            a["componentType"] = {v: k for k, v in KINDS.items()}[got.dtype.type]
            if "min" in a:
                a["min"], a["max"] = got.min(axis=0).tolist(), got.max(axis=0).tolist()
        a.pop("byteOffset", None)
        a["bufferView"] = len(views)
        view.update(byteOffset=len(data), byteLength=got.nbytes)
        view.pop("byteStride", None)
        views.append(view)
        data += got.tobytes() + b"\0" * (-got.nbytes % 4)
    doc["bufferViews"] = views
    doc["buffers"] = [{"byteLength": len(data)}]
    mark["soft_edges"] = MARK
    write(path, doc, data)
    return before, after


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    files = []
    for arg in args:
        if os.path.isdir(arg):
            files += sorted(os.path.join(arg, f) for f in os.listdir(arg) if f.endswith(".glb"))
        elif not arg.startswith("--"):
            files.append(arg)
    total = [0, 0]
    for path in files:
        got = soften(path, "--normals-only" in args, "--again" in args)
        if got:
            total = [total[0] + got[0], total[1] + got[1]]
        print("[soft] %-60s %s" % (path, "%d -> %d" % got if got else "left alone"))
    print("[soft] %d models, %d -> %d triangles; bevels: %s" % (len(files), *total, COUNTS))


if __name__ == "__main__":
    main()
