"""Brings the mage's metal into the game's flat style without changing her, and draws her hood closer to her head.

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/ruda_surface.py -- --from <the generator's ruda.glb> --out mods/core/models

Her model came from an image-to-3D generator with a realistic, painted surface: shades that run into each other, plates that
look melted into the body, specks of light everywhere. Beside heroes made of clean planes in flat colours that is what
stands out. Four things are done to the metal, and one to the cloth:

- mesh: the planes are flattened and the edges between them kept (bilateral filtering of the faces' normals, then the
  vertices follow them), so that the bands of light and the glint have clean borders;
- colour: the painted shades become a few flat tones, joints, body and plates, with borders that run smoothly over the
  surface and across the seams of the picture;
- glow: the specks too small to read are put out; the runes and the lines of blood stay;
- mask: the same shape, painted anew (ruda_mask.py);
- hood: there is no back of a head under it, only air, and from behind, as her player sees her, it was the biggest thing
  about her. It is narrower, lower and flatter there now; its opening round the mask stays. Her head sits lower with it.

It is run once, over the model as it was before it (`git show e8862944:mods/core/models/mage.glb`): over its own result it
would only flatten more. The clips and the weights pass through ruda.py unchanged.
"""

import importlib.util
import os
import sys
import tempfile

import bmesh
import bpy
import numpy as np
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))

# From the darkest: the picture's shade a tone begins at, and the tone itself, both as sRGB grey.
TONES = [(0.0, 0.13), (0.24, 0.25), (0.355, 0.43)]
TINT = np.array((0.965, 0.985, 1.05))  # cool, as all steel here
BORDER = 0.012  # how soft a border between two tones is, in shade


class Surface:
    """The metal as one welded surface: the generator's mesh is cut at the seams of the picture."""

    def __init__(self, mesh, slot):
        self.mesh = mesh
        count = len(mesh.vertices)
        co = np.empty(count * 3)
        mesh.vertices.foreach_get("co", co)
        self.co = co.reshape(-1, 3)
        faces = [p for p in mesh.polygons if p.material_index == slot]
        assert all(len(p.vertices) == 3 for p in faces)
        self.tri = np.array([p.vertices[:] for p in faces])
        self.loops = np.array([p.loop_indices[:] for p in faces])
        uv = np.empty(len(mesh.loops) * 2)
        mesh.uv_layers.active.data.foreach_get("uv", uv)
        self.uv = uv.reshape(-1, 2)[self.loops]
        _, self.weld = np.unique(np.round(self.co / 1e-5).astype(np.int64), axis=0, return_inverse=True)
        self.weld = self.weld.ravel()
        self.count = self.weld.max() + 1
        self.at = np.zeros((self.count, 3))
        self.at[self.weld] = self.co
        self.face = self.weld[self.tri]
        # Neighbours: over an edge for the faces, along an edge for the points.
        edges = np.sort(np.concatenate([self.face[:, [0, 1]], self.face[:, [1, 2]], self.face[:, [2, 0]]]), axis=1)
        owner = np.tile(np.arange(len(self.face)), 3)
        order = np.lexsort((edges[:, 1], edges[:, 0]))
        e, o = edges[order], owner[order]
        same = (e[1:] == e[:-1]).all(1)
        self.across = np.stack([o[:-1][same], o[1:][same]], 1)
        self.along = np.unique(edges, axis=0)
        self.along = self.along[self.along[:, 0] != self.along[:, 1]]

    def back(self):
        """The mesh's own points, where they are now; those of the cloth have not moved."""
        out = self.co.copy()
        mine = np.zeros(len(out), bool)
        mine[self.tri.ravel()] = True
        out[mine] = self.at[self.weld[mine]]
        return out

    def normals(self):
        a, b, c = (self.at[self.face[:, k]] for k in range(3))
        n = np.cross(b - a, c - a)
        size = np.linalg.norm(n, axis=1)
        return n / np.maximum(size, 1e-15)[:, None], size / 2

    def flatten(self, rounds, sharp, moves):
        """Bilateral filtering of the faces' normals; sharp: a turn from one face to the next that counts as an edge."""
        n, area = self.normals()
        i, j = self.across.T
        for _ in range(rounds):
            w = np.exp(-((n[i] - n[j]) ** 2).sum(1) / (sharp * sharp))
            new = n * area[:, None]
            for axis in range(3):
                new[:, axis] += np.bincount(i, w * area[j] * n[j, axis], len(n)) + np.bincount(j, w * area[i] * n[i, axis], len(n))
            n = new / np.maximum(np.linalg.norm(new, axis=1), 1e-15)[:, None]
        start = self.at.copy()
        degree = np.bincount(self.face.ravel(), minlength=self.count)[:, None]
        for _ in range(moves):
            middle = self.at[self.face].mean(1)
            step = np.zeros_like(self.at)
            for k in range(3):
                p = self.face[:, k]
                d = ((middle - self.at[p]) * n).sum(1)[:, None] * n
                for axis in range(3):
                    step[:, axis] += np.bincount(p, d[:, axis], self.count)
            self.at += step / np.maximum(degree, 1)
        moved = self.at - start
        far = np.linalg.norm(moved, axis=1)
        self.at = start + moved * np.minimum(1.0, 0.004 / np.maximum(far, 1e-9))[:, None]
        return n, far

    def smooth(self, value, rounds, apart):
        """Evens a value out over the surface but not over a step bigger than `apart`."""
        i, j = self.along.T
        for _ in range(rounds):
            w = np.exp(-((value[i] - value[j]) / apart) ** 2)
            total = 1.0 + np.bincount(i, w, self.count) + np.bincount(j, w, self.count)
            value = (value + np.bincount(i, w * value[j], self.count) + np.bincount(j, w * value[i], self.count)) / total
        return value

    def even(self, n, rounds, sharp):
        """Normals for the light: evened out within a plane, the edges as they were at the start stand as walls. So a
        curved plate keeps its curve and does not fall apart into facets."""
        i, j = self.across.T
        w = np.exp(-((n[i] - n[j]) ** 2).sum(1) / (sharp * sharp))
        for _ in range(rounds):
            new = n.copy()
            for axis in range(3):
                new[:, axis] += np.bincount(i, w * n[j, axis], len(n)) + np.bincount(j, w * n[i, axis], len(n))
            n = new / np.maximum(np.linalg.norm(new, axis=1), 1e-15)[:, None]
        return n

    def iron(self, much, rounds):
        """Smooths the shape itself where `much` (0 to 1, by point) says so."""
        i, j = self.along.T
        many = np.maximum(np.bincount(i, minlength=self.count) + np.bincount(j, minlength=self.count), 1)[:, None]
        for _ in range(rounds):
            mean = np.stack([np.bincount(i, self.at[j, axis], self.count) + np.bincount(j, self.at[i, axis], self.count)
                             for axis in range(3)], 1) / many
            self.at += (mean - self.at) * 0.6 * much[:, None]

    def rasterize(self, side):
        """For every pixel of the picture that the metal uses: (row, column, triangle, its three weights)."""
        uv = self.uv * side - 0.5
        low = np.maximum(np.floor(uv.min(1)).astype(int), 0)
        high = np.minimum(np.ceil(uv.max(1)).astype(int), side - 1)
        size = np.maximum(high - low + 1, 0)
        out = []
        many = size.prod(1)
        cuts = np.searchsorted(np.cumsum(many), np.arange(0, many.sum(), 4_000_000), side="left")
        for first, last in zip(cuts, list(cuts[1:]) + [len(many)]):
            t = np.repeat(np.arange(first, last), many[first:last])
            if not len(t):
                continue
            k = np.arange(len(t)) - np.repeat(np.cumsum(many[first:last]) - many[first:last], many[first:last])
            x, y = low[t, 0] + k % size[t, 0], low[t, 1] + k // size[t, 0]
            a, b, c = uv[t, 0], uv[t, 1], uv[t, 2]
            whole = (b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (c[:, 0] - a[:, 0]) * (b[:, 1] - a[:, 1])
            whole = np.where(np.abs(whole) < 1e-9, 1e-9, whole)
            v = ((x - a[:, 0]) * (c[:, 1] - a[:, 1]) - (c[:, 0] - a[:, 0]) * (y - a[:, 1])) / whole
            w = ((b[:, 0] - a[:, 0]) * (y - a[:, 1]) - (x - a[:, 0]) * (b[:, 1] - a[:, 1])) / whole
            u = 1 - v - w
            slack = -0.02
            keep = (u >= slack) & (v >= slack) & (w >= slack)
            out.append((y[keep], x[keep], t[keep], np.stack([u, v, w], 1)[keep]))
        return tuple(np.concatenate(p) for p in zip(*out))


def pixels(image):
    wide, high = image.size
    out = np.empty(wide * high * 4, np.float32)
    image.pixels.foreach_get(out)
    return out.reshape(high, wide, 4)[..., :3].copy()


def bled(picture, used, rounds=24):
    """The colours run out over the borders of the pieces, so that no gap shows in the smaller copies of the picture."""
    picture, used = picture.copy(), used.copy()
    for _ in range(rounds):
        total, many = np.zeros_like(picture), np.zeros(used.shape, np.float32)
        for axis, way in ((0, 1), (0, -1), (1, 1), (1, -1)):
            near = np.roll(used, way, axis)
            total += np.roll(picture, way, axis) * near[..., None]
            many += near
        new = ~used & (many > 0)
        picture[new] = total[new] / many[new][:, None]
        used |= new
    return picture


def replaced(node, picture, colour):
    old = node.image
    name = old.name
    old.name = name + "_old"
    high, wide = picture.shape[:2]
    space = "sRGB" if colour else "Non-Color"
    image = bpy.data.images.new("draft", wide, high, alpha=False)
    image.colorspace_settings.name = space
    out = np.ones((high, wide, 4), np.float32)
    out[..., :3] = np.clip(picture, 0, 1)
    image.pixels.foreach_set(out.ravel())
    # A JPEG, as it came: the pictures the game imports keep their names.
    path = os.path.join(tempfile.mkdtemp(), name + ".jpg")
    image.filepath_raw, image.file_format = path, "JPEG"
    image.save(filepath=path, quality=95)
    kept = bpy.data.images.load(path)
    kept.name = name
    kept.colorspace_settings.name = space
    kept.pack()
    for user in node.id_data.nodes:  # the light in the corners is read by a node of its own
        if user.type == "TEX_IMAGE" and user.image == old:
            user.image = kept


def pieces(mask):
    """Numbers the connected patches of a mask: 0 is outside."""
    label = np.where(mask, np.arange(1, mask.size + 1).reshape(mask.shape), 0)
    while True:
        new = label.copy()
        for axis, way in ((0, 1), (0, -1), (1, 1), (1, -1)):
            new = np.maximum(new, np.roll(label, way, axis))
        new = np.where(mask, new, 0)
        # Jump along: a patch takes the number its number has got.
        flat = new.ravel()
        flat = np.where(flat > 0, np.maximum(flat, flat[flat - 1]), 0)
        new = flat.reshape(mask.shape)
        if (new == label).all():
            return label
        label = new


def step(a, b, x):
    u = np.clip((x - a) / (b - a), 0, 1)
    return u * u * (3 - 2 * u)


def breast(at):
    """0 to 1: how far a point belongs to the front of the chest. Its ridge, hollows and notch made a face there, nose,
    eyes and mouth."""
    x, y, z = np.abs(at[:, 0]), at[:, 1], at[:, 2]
    return step(1.215, 1.245, z) * (1 - step(1.385, 1.405, z)) * step(0.015, 0.045, y) * (1 - step(0.085, 0.1, x))


CHEST = {"x": 0.112, "low": 1.252, "high": 1.425, "ahead": 0.0, "channel": 0.0105, "edge": 1.270, "slant": 0.32}


# Tones of the breastplate, which is not painted but cut into the mesh: (sRGB grey, how metallic).
CHEST_TONES = {"plate": (0.36, 1.0), "dim": (0.25, 1.0), "frame": (0.13, 0.0)}


def iron_chest(body, rounds=60):
    slot = [m.name.split(".")[0] for m in body.data.materials].index("ruda_steel")
    s = Surface(body.data, slot)
    s.iron(breast(s.at), rounds)
    body.data.vertices.foreach_set("co", s.back().ravel())


def cut_chest(body):
    """Cuts the mesh along the borders of the new breastplate, so that they are straight: the picture is too coarse there."""
    bm = bmesh.new()
    bm.from_mesh(body.data)
    slot = [m.name.split(".")[0] for m in body.data.materials].index("ruda_steel")
    c = CHEST
    planes = [((0, 0, c["low"]), (0, 0, 1)), ((0, 0, c["high"]), (0, 0, 1)), ((0, c["ahead"], 0), (0, 1, 0))]
    for side in (1, -1):
        planes += [((side * c["x"], 0, 0), (1, 0, 0)), ((side * c["channel"], 0, 0), (1, 0, 0)), ((0, 0, c["edge"]), (-side * c["slant"], 0, 1))]
    for at, way in planes:
        near = [f for f in bm.faces if f.material_index == slot and c["low"] - 0.01 < f.calc_center_median().z < c["high"] + 0.01
                and f.calc_center_median().y > c["ahead"] - 0.01]
        bmesh.ops.bisect_plane(bm, geom=near + list({e for f in near for e in f.edges}) + list({v for f in near for v in f.verts}),
                               dist=1e-6, plane_co=at, plane_no=way)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    bm.to_mesh(body.data)
    bm.free()
    # Told now: the faces are ironed out later and their middles leave the borders.
    return {p.index: plate_of(p.center) for p in body.data.polygons if p.material_index == slot and plate_of(p.center)}


def plate_of(at):
    """The tone of a face of the chest by its middle: a plate a side, a dark channel between them, a darker belly under a
    slanting edge. None: it is not of the chest."""
    c = CHEST
    if not (abs(at.x) < c["x"] and c["low"] < at.z < c["high"] and at.y > c["ahead"]):
        return None
    if at.z < c["edge"] + c["slant"] * abs(at.x):
        return "dim"
    return "frame" if abs(at.x) < c["channel"] else "plate"


LOWER = 0.028  # the head comes down by this much, hood and all: her neck was long


def closer(at):
    """Where a point of the hood goes: from the scarf up it is drawn in at the sides, forward at the back and down at the
    crown. at: (n, 3), metres; the front edge round the mask hardly moves."""
    x, y, z = at.T
    up = step(1.495, 1.56, z)
    skirt = 1 - step(1.58, 1.68, z)  # it flares most over the scarf
    narrow = 1 - up * (0.085 + 0.155 * skirt + 0.05 * step(0.08, 0.0, y))
    soft = 0.015
    behind = soft * np.logaddexp(0.0, -y / soft)
    crown = np.maximum(z - 1.70, 0.0) * step(0.10, -0.01, y)
    return np.stack([x * narrow, y + up * 0.42 * behind, z - 0.36 * crown - LOWER * up], 1)


def small_hood(body):
    mesh = body.data
    cloth = [m.name.split(".")[0] for m in mesh.materials].index("ruda_cloth")
    at = np.empty(len(mesh.vertices) * 3)
    mesh.vertices.foreach_get("co", at)
    at = at.reshape(-1, 3)
    points = np.unique([i for p in mesh.polygons if p.material_index == cloth for i in p.vertices])
    points = points[at[points, 2] > 1.495]
    normals = np.empty(len(mesh.loops) * 3)
    mesh.corner_normals.foreach_get("vector", normals)
    normals = normals.reshape(-1, 3)
    owner = np.empty(len(mesh.loops), int)
    mesh.loops.foreach_get("vertex_index", owner)
    corners = np.flatnonzero(np.isin(owner, points))
    # The normals turn as the cloth does: by the inverse transpose of how the space round the point is pressed.
    here, tiny = at[owner[corners]], 1e-4
    press = np.stack([(closer(here + tiny * axis) - closer(here - tiny * axis)) / (2 * tiny) for axis in np.eye(3)], 2)
    turned = np.einsum("nji,nj->ni", np.linalg.inv(press), normals[corners])
    normals[corners] = turned / np.linalg.norm(turned, axis=1)[:, None]
    at[points] = closer(at[points])
    mesh.vertices.foreach_set("co", at.ravel())
    mesh.normals_split_custom_set(normals.tolist())


def lower_head(skeleton, body):
    """The mask comes down whole, the neck is pressed together under it, and the bones go with them (the hood: closer)."""
    names = {g.index: g.name for g in body.vertex_groups}
    steel = [m.name.split(".")[0] for m in body.data.materials].index("ruda_steel")
    for i in {i for p in body.data.polygons if p.material_index == steel for i in p.vertices}:
        v = body.data.vertices[i]
        if v.co.z > 1.44:
            whole = min(sum(g.weight for g in v.groups if names[g.group] == "head"), 1.0)
            v.co.z -= LOWER * (whole + (1.0 - whole) * min((v.co.z - 1.44) / 0.1, 1.0))
    bpy.ops.object.select_all(action="DESELECT")
    skeleton.select_set(True)
    bpy.context.view_layer.objects.active = skeleton
    bpy.ops.object.mode_set(mode="EDIT")
    bones = skeleton.data.edit_bones
    ends = {(name, end): getattr(bones[name], end) - Vector((0, 0, LOWER)) for name, end in (("neck", "tail"), ("head", "head"), ("head", "tail"))}
    for (name, end), at in ends.items():
        setattr(bones[name], end, at)
    bpy.ops.object.mode_set(mode="OBJECT")


def free_cells(used, many, side=32):
    """Corners of the picture that nothing uses, with room around them: [(row, column)] in pixels."""
    n = used.shape[0] // side
    taken = used.reshape(n, side, n, side).any((1, 3))
    cells = np.argwhere(~taken)
    assert len(cells) >= many, "no room left in the picture"
    return [(r * side, c * side) for r, c in cells[:many]]


def mask_of(at, ahead):
    """Which points are of the mask, and which of those look forward: behind, all of it is dark."""
    x, y, z = np.abs(at[:, 0]), at[:, 1], at[:, 2]
    mask = (z > 1.53) & (y > -0.03) & ((z > 1.605) | (y > 0.05) | (x > 0.037))
    return mask, mask & (ahead > -0.05)


class Outermost:
    """Tells which points lie under another layer of the mask when it is seen from the front: no sign goes there."""

    CELL = 0.0015

    def __init__(self, at):
        self.top = np.full((200, 200), -np.inf)
        np.maximum.at(self.top, self.cells(at), at[:, 1])

    def cells(self, at):
        return tuple(np.clip(((at[:, k] - low) / self.CELL).astype(int), 0, 199) for k, low in ((0, -0.15), (2, 1.5)))

    def covered(self, at):
        return at[:, 1] < self.top[self.cells(at)] - 0.008


def refine(body, plates, opts, mask):
    mesh = body.data
    slot = [m.name.split(".")[0] for m in mesh.materials].index("ruda_steel")
    nodes = {n.image.name.split(".")[0]: n for n in mesh.materials[slot].node_tree.nodes if n.type == "TEX_IMAGE" and n.image}
    s = Surface(mesh, slot)
    colour, orm, glow = (pixels(nodes["ruda_steel_" + k].image) for k in ("color", "orm", "glow"))
    side = colour.shape[0]
    # First of all, as the drawing on the mask is laid by where things are.
    filtered, far = s.flatten(int(opts.get("--flat", "12")), float(opts.get("--sharp", "0.3")), 20)
    mesh.vertices.foreach_set("co", s.back().ravel())
    y, x, t, w = s.rasterize(side)
    used = np.zeros((side, side), bool)
    used[y, x] = True

    def to_points(values):
        points = s.face[t]
        total = sum(np.bincount(points[:, k], values * w[:, k], s.count) for k in range(3))
        many = sum(np.bincount(points[:, k], w[:, k], s.count) for k in range(3))
        out = total / np.maximum(many, 1e-6)
        out[many < 1e-3] = np.median(values)
        return out

    def to_picture(points, into):
        into[y, x] = (points[s.face[t]] * w).sum(1)
        return into

    grey = colour.mean(2)
    lit = (glow @ np.array((0.6, 0.3, 0.1)))
    shade = s.smooth(to_points(grey[y, x]), int(opts.get("--even", "40")), 0.045)
    shade = s.smooth(shade, 6, 1.0)
    flat = to_picture(shade, np.zeros((side, side)))
    tones = np.full((side, side), TONES[0][1])
    for (start, tone), (_, before) in zip(TONES[1:], TONES[:-1]):
        u = np.clip((flat - start + BORDER) / (2 * BORDER), 0, 1)
        tones += (tone - before) * u * u * (3 - 2 * u)
    chest = to_picture(breast(s.at), np.zeros((side, side)))
    place = (s.at[s.face[t]] * w[..., None]).sum(1)
    normals, area = s.normals()
    ahead = np.bincount(s.face.ravel(), np.repeat(normals[:, 1] * area, 3), s.count) / np.maximum(
        np.bincount(s.face.ravel(), np.repeat(area, 3), s.count), 1e-15)
    ahead = s.smooth(ahead, 6, 1.0)  # by the lie of the whole place: the small folds in it are not its back
    face, front = mask_of(place, (ahead[s.face[t]] * w).sum(1))
    drawn, signs = mask.paint(place[front, 0], place[front, 2])
    outer = Outermost(place[front])
    signs[outer.covered(place[front])] = 0
    tones[y[face], x[face]] = mask.GAP
    tones[y[front], x[front]] = drawn
    cells = {}
    paint = bled(tones[..., None] * TINT, used).astype(np.float32)
    for (row, column), (tone, (level, _)) in zip(free_cells(used, len(CHEST_TONES)), CHEST_TONES.items()):
        cells[tone] = (column / side, row / side, 32 / side)
        paint[row:row + 32, column:column + 32] = level * TINT
    replaced(nodes["ruda_steel_color"], paint, True)

    dark = s.smooth(to_points(orm[..., 0][y, x]), 20, 0.12)
    occlusion = to_picture(dark, np.ones((side, side)))
    occlusion = np.where(chest > 0.2, np.maximum(occlusion, 0.8), occlusion)
    occlusion[y[face], x[face]] = 0.85
    plate = step(TONES[0][1] + 0.03, TONES[1][1] - 0.02, tones)
    new = np.stack([occlusion, np.full_like(flat, 0.6), plate], -1)
    new = np.round(bled(new, used) * 63) / 63
    for tone, (left, bottom, _) in cells.items():
        row, column = int(round(bottom * side)), int(round(left * side))
        new[row:row + 32, column:column + 32] = (0.85, 0.6, CHEST_TONES[tone][1])
    replaced(nodes["ruda_steel_orm"], new.astype(np.float32), False)
    # The old seams of the chest are gone from the picture of the normals too.
    bumps = pixels(nodes["ruda_steel_normal"].image)
    bumps = np.where((chest > 0.2)[..., None], np.array((0.5, 0.5, 1.0), np.float32), bumps)
    bumps[y[face], x[face]] = (0.5, 0.5, 1.0)
    for left, bottom, _ in cells.values():
        row, column = int(round(bottom * side)), int(round(left * side))
        bumps[row:row + 32, column:column + 32] = (0.5, 0.5, 1.0)
    replaced(nodes["ruda_steel_normal"], bumps, False)

    # A speck's size is that of its patch on her body, square centimetres.
    _, area = s.normals()
    per_pixel = np.zeros((side, side))
    many = np.bincount(t, minlength=len(area))
    per_pixel[y, x] = (area / np.maximum(many, 1))[t] * 1e4
    label = pieces(lit > 0.10)
    size = np.bincount(label.ravel(), per_pixel.ravel(), label.size + 1)
    small = (size[label] < float(opts.get("--speck", "0.25"))) & (label > 0)
    # On the mask and in the rows of runes the small signs are what is meant.
    height = np.zeros((side, side))
    to_picture(s.at[:, 2], height)
    small &= height < 1.52
    # The sparks on her collar and chest: two more eyes for the face that was there.
    small |= (label > 0) & np.isin(label, np.unique(label[(chest > 0.2) & (label > 0)])) & (height > 1.27)
    near = small.copy()
    for _ in range(6):
        near |= np.roll(near, 1, 0) | np.roll(near, -1, 0) | np.roll(near, 1, 1) | np.roll(near, -1, 1)
    keep = (label > 0) & ~small
    glow = glow * (1 - (near & ~keep)[..., None])
    glow[glow.max(2) < 0.03] = 0
    glow[y[face], x[face]] = 0
    glow[y[front], x[front]] = signs
    for left, bottom, _ in cells.values():
        row, column = int(round(bottom * side)), int(round(left * side))
        glow[row:row + 32, column:column + 32] = 0
    replaced(nodes["ruda_steel_glow"], bled(glow, used).astype(np.float32), True)

    # The generator's own normals go: the mesh has better ones now, sharp where it has an edge.
    ns = s.even(filtered, int(opts.get("--calm", "120")), 0.33)
    fine = own_normals(s, ns, np.cos(np.radians(float(opts.get("--crease", "34")))))
    all_normals = np.empty(len(mesh.loops) * 3)
    mesh.corner_normals.foreach_get("vector", all_normals)
    all_normals = all_normals.reshape(-1, 3)
    all_normals[s.loops] = fine
    mesh.normals_split_custom_set(all_normals.tolist())
    print("[ruda_surface] %d faces, moved %.2f mm on average, %.2f at most; tones %s; %d of %d lights kept" % (
        len(s.face), far.mean() * 1e3, far.max() * 1e3,
        [round(float(((tones > a[1] - 0.02) & (tones < a[1] + 0.02) & used).sum() / used.sum()), 2) for a in TONES],
        len(np.unique(label[keep])), len(np.unique(label)) - 1))
    uv = mesh.uv_layers.active.data
    # Where the generator laid two places of the mask over each other in the picture, a sign of one shows on the other too.
    middle = s.at[s.face].mean(1)
    seen, _ = mask_of(middle, ahead[s.face].mean(1))
    spot = np.clip((s.uv.mean(1) * side).astype(int), 1, side - 2)
    shown = np.min([glow[spot[:, 1] + i, spot[:, 0] + j].max(1) for i in (-1, 0, 1) for j in (-1, 0, 1)], 0)
    unlit = (mask.paint(middle[:, 0], middle[:, 2])[1].max(1) == 0) | outer.covered(middle)
    alien = seen & (shown > 0.3) & unlit
    x, y, size_of = cells["plate"]
    for k, corner in enumerate(s.loops.reshape(-1, 3)[alien].ravel()):
        uv[corner].uv = (x + size_of * (0.5 + 0.02 * (k % 3 - 1)), y + size_of * (0.5 + 0.02 * (k % 3 == 0)))
    for index, tone in plates.items():
        x, y, size_of = cells[tone]
        for k, corner in enumerate(mesh.polygons[index].loop_indices):
            uv[corner].uv = (x + size_of * (0.5 + 0.02 * (k % 3 - 1)), y + size_of * (0.5 + 0.02 * (k == 0)))


def own_normals(s, n, crease):
    """Normals by corner: the mean over the faces round a point that turn less than the crease from the corner's own."""
    order = np.argsort(s.face.ravel(), kind="stable")
    points = s.face.ravel()[order]
    owner = np.repeat(np.arange(len(s.face)), 3)[order]
    starts = np.searchsorted(points, np.arange(s.count))
    many = np.bincount(points, minlength=s.count)
    _, area = s.normals()
    f = np.repeat(np.arange(len(s.face)), 3)
    p = s.face.ravel()
    out = np.zeros((len(f), 3))
    for k in range(many.max()):
        has = many[p] > k
        o = owner[starts[p[has]] + k]
        good = (n[f[has]] * n[o]).sum(1) > crease
        out[has] += n[o] * (area[o] * good)[:, None]
    out /= np.maximum(np.linalg.norm(out, axis=1), 1e-15)[:, None]
    return out.reshape(-1, 3, 3)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    opts = dict(zip(argv[::2], argv[1::2]))
    spec = importlib.util.spec_from_file_location("ruda", os.path.join(HERE, "ruda.py"))
    ruda = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(ruda)
    skeleton, body = ruda.read(opts["--from"])
    iron_chest(body)
    plates = cut_chest(body)
    small_hood(body)
    refine(body, plates, opts, ruda.load("ruda_mask"))
    lower_head(skeleton, body)
    ruda.load("ruda_clips").author(skeleton)
    path = os.path.join(opts.get("--out", os.path.dirname(ruda.MODEL)), "ruda.glb")
    ruda.write(path)
    print("[ruda_surface] -> %s, %.1f MB" % (path, os.path.getsize(path) / 1e6))


if __name__ == "__main__":
    main()
