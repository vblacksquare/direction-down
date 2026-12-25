"""Builds the things of the cards: what heroes wear (mods/core/worn.gd) and what cards put into the world. Each is a function of
an items_*.py beside this file, modelled in clay over the card's own icon and painted with it.

    BLENDER --background --factory-startup --python tools/blender/worn/build.py -- --cache DIR --only a,b    these, into DIR
    BLENDER --background --factory-startup --python tools/blender/worn/build.py -- --cache DIR --pack OUT    all of DIR: OUT/worn.glb,
                                                                                          OUT/worn.png, OUT/worn_cut.png

A mesh is called as the item, and one for each part of it that moves: "_hang" swings from its origin, "_flap" is cloth fixed at its
origin, "_flame" burns there, "_spin" floats. worn.png is the painted atlas, its alpha the glow; worn_cut.png has cloth and
flames, cut out by their alpha.
"""
import glob
import importlib
import math
import os
import sys

import bmesh
import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import clay as C  # noqa: E402
import paint as K  # noqa: E402

WIDE = 2048


class Item:
    def __init__(self, name):
        self.name = name
        self.icon = None
        self.scale = 0.001  # metres a pixel of the model
        self.at = (0.0, 0.0, 0.0)  # the point of the model at the item's origin, pixels
        self.pose = np.eye(3)  # the model's axes in the item's: rows for (x, out, up)
        self.view = K.View()
        self.mirrors = None  # by default: front for back
        self.glow = []  # [(polygon of the picture, how strong, least brightness)]
        self.tile = 256
        self.relief = None  # how much hollows are darkened and edges worn light; by default less where the picture's lines stay
        self.smooth = 38.0  # degrees: sharper edges stay sharp
        self.parts, self.clays, self.cards = [], [], []

    def look(self, name=None, drop=(), level=0.6, plain=False):
        self.icon = C.Icon(name or self.name, drop, level, plain)
        return self.icon

    def clay(self, low, high, step=1.5):
        return C.Clay(low, high, step)

    def part(self, suffix, clay, faces, pivot=None, swatch=None, crumbs=0.004):
        """A mesh of the item. pivot: the point it moves about. swatch: ((px, py), half): painted with this patch of the
        picture instead of by where it is."""
        obj = clay if isinstance(clay, bpy.types.Object) else clay.mesh(faces, crumbs)
        self.parts.append((suffix, obj, self.at if pivot is None else pivot, swatch))
        self.clays.append(None if obj is clay else clay)
        return obj

    def belt(self, top):
        """What hangs at the belt: the strap that holds it and a ring through the strap. `top` is the middle of that ring, 9 mm
        wide each way: the highest point of the thing itself belongs about 7 mm under it."""
        m = 0.001 / self.scale
        self.at = tuple(np.asarray(top, float) - np.array((0.0, 24.0, -34.0)) * m)
        at = np.asarray(self.at)
        c = self.clay(at + np.array((-16, -4, -46)) * m, at + np.array((16, 42, 30)) * m, 1.1 * m)
        c.melt(C.band(at + np.array((0, 16, -5)) * m, (1, 0, 0), 12 * m, 17 * m, 4.5 * m, 2.35, (0, 1, 0), 1.2 * m))
        c.melt(C.ball(at + np.array((0, 30, 4)) * m, np.array((4.5, 3.5, 4.5)) * m))
        self.part("", c, 240, self.at, ((180, 167), 4, "thorn_plate"))
        r = self.clay(np.asarray(top) - 14 * m, np.asarray(top) + 14 * m, 0.9 * m)
        r.melt(C.hoop(top, (0, 1, 0), 9 * m, 2.4 * m))
        self.part("_hang", r, 160, top, ((30, 180), 5, "ferrymans_chain"))

    def fit(self, yaw, pitch, roll=0.0, zoom=1.0, dx=0.0, dy=0.0, persp=0.0, **how):
        """Finds how the picture sees the model, near this guess."""
        pts = []
        for _, obj, _, _ in self.parts:
            v = np.empty(len(obj.data.vertices) * 3)
            obj.data.vertices.foreach_get("co", v)
            v = v.reshape(-1, 3)
            t = np.array([list(p.vertices) for p in obj.data.polygons])
            a = v[t]
            size = np.linalg.norm(np.cross(a[:, 1] - a[:, 0], a[:, 2] - a[:, 0]), axis=1)
            pick = np.random.default_rng(5).choice(len(t), 9000, p=size / size.sum())
            r = np.random.default_rng(6).random((9000, 2))
            r[r.sum(axis=1) > 1] = 1 - r[r.sum(axis=1) > 1]
            b = a[pick]
            pts.append(b[:, 0] + (b[:, 1] - b[:, 0]) * r[:, :1] + (b[:, 2] - b[:, 0]) * r[:, 1:])
        self.view = K.fit(np.concatenate(pts), K.View(yaw, pitch, roll, zoom, dx, dy, persp), self.icon.solid, **how)

    def card(self, suffix, box, pivot, out=0.0, glow=1.5, crossed=True, keep=None, cut=(), cols=1, rows=2, level=0.35, flat=None):
        """A cut-out of the picture, box = (px0, py0, px1, py1), standing at `out`; crossed: a second one across it. glow 0: it
        is lit as everything else."""
        self.cards.append(dict(suffix=suffix, box=box, pivot=pivot, out=out, glow=glow, crossed=crossed, cols=cols, rows=rows,
                               keep=keep, cut=cut, level=level, cloth=False, bend=None, flat=flat))

    def cloth(self, suffix, box, pivot, out=0.0, bend=None, keep=None, cut=(), cols=8, rows=12, level=0.5):
        """Cloth from the picture: a sheet that waves (worn_cloth.gdshader), bend(x, up) lifts it toward the viewer."""
        self.cards.append(dict(suffix=suffix, box=box, pivot=pivot, out=out, glow=0.0, crossed=False, cols=cols, rows=rows,
                               keep=keep, cut=cut, level=level, cloth=True, bend=bend, flat=None))

    # --- to the cache ---

    def world(self, p, pivot):
        """Model pixels to metres in the item's axes, from the pivot."""
        return (np.asarray(p, float) - np.asarray(pivot, float)) @ self.pose.T * self.scale

    def bake(self, path):
        data = {"name": self.name, "tile": self.tile}
        if self.parts:
            data.update(self._bake_parts())
        for i, c in enumerate(self.cards):
            data.update(self._bake_card(i, c))
        data["cards"] = len(self.cards)
        np.savez_compressed(path, **data)
        tris = sum(len(data["tris%d" % i]) for i in range(len(self.parts)))
        size = np.concatenate([data["pos%d" % i].reshape(-1, 3) for i in range(len(self.parts))]) if self.parts else np.zeros((1, 3))
        print("[worn] %s: %d triangles, %s mm" % (self.name, tris, np.round((size.max(0) - size.min(0)) * 1000).astype(int)))

    def _bake_parts(self):
        whole = []
        for i, (_, obj, _, _) in enumerate(self.parts):
            mesh = obj.data
            mesh.shade_smooth()
            mesh.set_sharp_from_angle(angle=math.radians(self.smooth))
            layer = mesh.attributes.new("part", "INT", "FACE")
            layer.data.foreach_set("value", [i] * len(mesh.polygons))
            whole.append(obj)
        for o in bpy.context.scene.objects:
            o.select_set(o in whole)
        bpy.context.view_layer.objects.active = whole[0]
        if len(whole) > 1:
            bpy.ops.object.join()
        obj = whole[0]
        if not obj.data.uv_layers:
            obj.data.uv_layers.new(name="UVMap")
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=0.012, area_weight=0.5, scale_to_bounds=False)
        bpy.ops.object.mode_set(mode="OBJECT")
        mesh = obj.data
        nt = len(mesh.polygons)
        tris = np.empty(nt * 3, np.int32)
        mesh.loops.foreach_get("vertex_index", tris)
        points = np.empty(len(mesh.vertices) * 3)
        mesh.vertices.foreach_get("co", points)
        uv = np.empty(nt * 6)
        mesh.uv_layers.active.data.foreach_get("uv", uv)
        normals = np.empty(nt * 9)
        mesh.corner_normals.foreach_get("vector", normals)
        which = np.empty(nt, np.int32)
        mesh.attributes["part"].data.foreach_get("value", which)
        tris, points, uv, normals = tris.reshape(-1, 3), points.reshape(-1, 3), uv.reshape(-1, 3, 2), normals.reshape(-1, 3, 3)
        uv[..., 1] = 1.0 - uv[..., 1]  # from the top, as the tile
        # The clay's axes are left-handed for Blender (out is toward the viewer), so its normals look inward here.
        mid = float((points[:, 1].max() + points[:, 1].min()) / 2)
        mirrors = self.mirrors or [K.same, K.mirrored(1, mid)]
        swatches = [(np.nonzero(which == i)[0], *s) for i, (_, _, _, s) in enumerate(self.parts) if s]
        relief = self.relief if self.relief is not None else 1.0 if self.icon.plain else 0.45
        wear = [(np.nonzero(which == i)[0], c.worn) for i, c in enumerate(self.clays) if c is not None and relief]
        out = {"image": K.lay(points, tris, normals, uv, self.view, self.icon, mirrors, self.tile, self.glow, swatches=swatches, wear=wear,
                              relief=relief)}
        for i, (suffix, _, pivot, _) in enumerate(self.parts):
            mine = which == i
            out["pos%d" % i] = self.world(points[tris[mine]].reshape(-1, 3), pivot).reshape(-1, 3, 3)
            out["nor%d" % i] = normals[mine] @ self.pose.T
            out["uv%d" % i] = uv[mine]
            out["tris%d" % i] = np.arange(mine.sum())
            out["suffix%d" % i] = suffix
            out["pivot%d" % i] = self.world(np.array(pivot)[None], self.at)[0]
        out["parts"] = len(self.parts)
        return out

    def _bake_card(self, i, c):
        x0, y0, x1, y1 = (int(v) for v in c["box"])
        icon = self.icon
        alpha = icon.rgba[..., 3].copy()
        m = np.ones((C.SIZE, C.SIZE), bool)
        if c["keep"] is not None:
            m &= C.inside(c["keep"])
        for p in c["cut"]:
            m &= ~C.inside(p)
        if c["glow"]:
            colour = icon.rgba[..., :3]
            alpha = np.where(m, alpha, 0.0)
        else:
            colour = icon.paint()
            alpha = np.where(m & icon.solid, 1.0, 0.0)
        alpha = np.clip((C.gauss(alpha, 0.7) - c["level"]) * 3.0 + 0.5, 0, 1)
        img = np.concatenate([colour, alpha[..., None]], -1)[max(y0, 0):y1, max(x0, 0):x1].astype(np.float32)
        img = np.repeat(np.repeat(img, 1, 0), 1, 1)
        img[[0, -1], :, 3] = 0
        img[:, [0, -1], 3] = 0
        cols, rows = c["cols"], c["rows"]
        grid = np.array([[(x0 + (x1 - x0) * u / cols, y0 + (y1 - y0) * v / rows) for u in range(cols + 1)] for v in range(rows + 1)], float)
        p = np.stack([grid[..., 0] - 128.0, np.full(grid.shape[:2], float(c["out"])), 128.0 - grid[..., 1]], -1)
        if c["bend"]:
            p[..., 1] += c["bend"](p[..., 0], p[..., 2])
        uv = np.stack([(grid[..., 0] - x0) / (x1 - x0), (grid[..., 1] - y0) / (y1 - y0)], -1)
        sheets = [p]
        if c["crossed"]:
            q = p.copy()
            mid = (x0 + x1) / 2 - 128.0 if c["flat"] is None else c["flat"] - 128.0
            q[..., 1] = c["out"] + (p[..., 0] - mid)
            q[..., 0] = mid
            sheets.append(q)
        pos, tex = [], []
        for s in sheets:
            for v in range(rows):
                for u in range(cols):
                    for a, b in ((v, u), (v + 1, u), (v + 1, u + 1), (v, u), (v + 1, u + 1), (v, u + 1)):
                        pos.append(s[a, b])
                        tex.append(uv[a, b])
        pos = np.array(pos).reshape(-1, 3, 3)
        inv = np.linalg.inv(K.turn(*self.view.v[:3])) if any(self.view.v[:3]) else np.eye(3)
        if any(self.view.v[:3]):  # drawn as the picture has it, then stood where the model is
            pos = ((pos - np.array([self.view.v[4], 0, -self.view.v[5]])) / self.view.v[3]) @ inv.T
        n = np.cross(pos[:, 2] - pos[:, 0], pos[:, 1] - pos[:, 0])
        n /= np.maximum(np.linalg.norm(n, axis=1), 1e-9)[:, None]
        k = "c%d_" % i
        return {k + "pos": self.world(pos.reshape(-1, 3), c["pivot"]).reshape(-1, 3, 3), k + "nor": np.repeat(n[:, None] @ self.pose.T, 3, 1),
                k + "uv": np.array(tex).reshape(-1, 3, 2), k + "image": img, k + "suffix": c["suffix"],
                k + "pivot": self.world(np.array(c["pivot"], float)[None], self.at)[0], k + "glow": c["glow"], k + "cloth": c["cloth"]}


def makers():
    found = {}
    for path in sorted(glob.glob(os.path.join(HERE, "items_*.py"))):
        try:
            found.update(importlib.import_module(os.path.basename(path)[:-3]).ITEMS)
        except Exception as e:  # noqa: BLE001 - one broken file does not stop the others
            print("[worn] Error in %s: %r" % (os.path.basename(path), e))
    return found


def save_png(path, img):
    h, w = img.shape[:2]
    out = bpy.data.images.new(os.path.basename(path), w, h, alpha=True)
    out.colorspace_settings.name = "Non-Color"
    out.alpha_mode = "CHANNEL_PACKED"
    out.pixels.foreach_set(img[::-1].astype(np.float32).ravel())
    out.filepath_raw = path
    out.file_format = "PNG"
    out.save()


def shelves(sizes, wide, gap):
    """Where rectangles go, the tallest first, row by row; and how high it all is."""
    at, x, y, row = {}, 0, 0, 0
    for key, (w, h) in sorted(sizes.items(), key=lambda e: (-e[1][1], -e[1][0], e[0])):
        if x + w > wide:
            x, y, row = 0, y + row + gap, 0
        at[key] = (x, y)
        x += w + gap
        row = max(row, h)
    return at, y + row


def pack(cache, out):
    things = {os.path.basename(f)[:-4]: dict(np.load(f)) for f in sorted(glob.glob(os.path.join(cache, "*.npz")))}
    tiles, cuts = {}, {}
    for name, d in things.items():
        if "image" in d:
            tiles[name] = d["image"].shape[1::-1]
        for i in range(int(d["cards"])):
            cuts[(name, i)] = d["c%d_image" % i].shape[1::-1]
    at, high = shelves(tiles, WIDE, 0)
    high = max(256, int(math.ceil(high / 128.0) * 128))
    atlas = np.zeros((high, WIDE, 4), np.float32)
    for name, (x, y) in at.items():
        im = things[name]["image"]
        atlas[y:y + im.shape[0], x:x + im.shape[1]] = im
    cut_at, cut_high = shelves(cuts, 1024, 6)
    cut_high = max(128, int(math.ceil(cut_high / 128.0) * 128))
    cut = np.zeros((cut_high, 1024, 4), np.float32)
    for (name, i), (x, y) in cut_at.items():
        im = things[name]["c%d_image" % i]
        cut[y:y + im.shape[0], x:x + im.shape[1]] = im
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    total = 0
    meshes = {}
    for name, d in things.items():
        for i in range(int(d.get("parts", 0))):
            x, y = at[name]
            size = d["image"].shape[0]
            uv = (d["uv%d" % i] * size + (x, y)) / (WIDE, high)
            meshes.setdefault(name + str(d["suffix%d" % i]), []).append((d["pos%d" % i], d["nor%d" % i], uv, "worn", d["pivot%d" % i]))
        for i in range(int(d["cards"])):
            k = "c%d_" % i
            x, y = cut_at[(name, i)]
            h, w = d[k + "image"].shape[:2]
            uv = (d[k + "uv"] * (w, h) + (x, y)) / (1024, cut_high)
            glow = float(d[k + "glow"])
            kind = "cloth" if bool(d[k + "cloth"]) else "cut_%d" % round(glow * 100)
            meshes.setdefault(name + str(d[k + "suffix"]), []).append((d[k + "pos"], d[k + "nor"], uv, kind, d[k + "pivot"]))
    for name, bits in meshes.items():
        total += _object(name, bits)
    bpy.ops.export_scene.gltf(filepath=os.path.join(out, "worn.glb"), export_format="GLB", export_normals=True, export_texcoords=True,
                              export_animations=False, export_materials="EXPORT", export_yup=True)
    save_png(os.path.join(out, "worn.png"), atlas)
    save_png(os.path.join(out, "worn_cut.png"), cut)
    print("[worn] %d things, %d meshes, %d triangles, atlas %dx%d and 1024x%d" % (len(things), len(meshes), total, WIDE, high, cut_high))


def _object(name, bits):
    """One mesh of parts and cards that share a name; the origin is the first one's pivot."""
    home = bits[0][4]
    points, normals, uvs, kinds, names = [], [], [], [], []
    for pos, nor, uv, kind, pivot in bits:
        if kind not in names:
            names.append(kind)
        points.append(pos.reshape(-1, 3) + (pivot - home))
        normals.append(nor.reshape(-1, 3))
        uvs.append(uv.reshape(-1, 2))
        kinds += [names.index(kind)] * len(pos)
    p, n, t = np.concatenate(points), np.concatenate(normals), np.concatenate(uvs)
    p, n = p * (1, -1, 1), n * (1, -1, 1)  # (x, out, up) to Blender, whose front is -Y
    p, n, t = (a.reshape(-1, 3, a.shape[1])[:, ::-1].reshape(-1, a.shape[1]) for a in (p, n, t))
    keys, back = np.unique(np.round(p, 6), axis=0, return_inverse=True)
    faces = back.reshape(-1, 3)
    good = (faces[:, 0] != faces[:, 1]) & (faces[:, 1] != faces[:, 2]) & (faces[:, 0] != faces[:, 2])
    faces, kinds = faces[good], np.array(kinds)[good]
    n, t = n.reshape(-1, 3, 3)[good].reshape(-1, 3), t.reshape(-1, 3, 2)[good].reshape(-1, 2)
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(keys.tolist(), [], faces.tolist())
    layer = mesh.uv_layers.new(name="UVMap")
    layer.data.foreach_set("uv", np.stack([t[:, 0], 1.0 - t[:, 1]], 1).ravel())
    for k in names:
        mesh.materials.append(bpy.data.materials.get(k) or bpy.data.materials.new(k))
    mesh.polygons.foreach_set("material_index", kinds.astype(np.int32))
    mesh.shade_smooth()
    mesh.normals_split_custom_set((n / np.maximum(np.linalg.norm(n, axis=1), 1e-6)[:, None]).tolist())
    obj = bpy.data.objects.new(name, mesh)
    obj.location = (home[0], -home[1], home[2])
    bpy.context.scene.collection.objects.link(obj)
    return len(faces)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    arg = lambda key, other="": args[args.index(key) + 1] if key in args else other  # noqa: E731
    cache = os.path.abspath(arg("--cache", "build/worn"))
    os.makedirs(cache, exist_ok=True)
    if "--pack" in args:
        pack(cache, os.path.abspath(arg("--pack")))
        return
    all_ = makers()
    only = arg("--only").split(",") if "--only" in args else list(all_)
    share, of = (int(v) for v in arg("--share", "0/1").split("/"))
    for name in only[share::of]:
        for o in list(bpy.data.objects):
            bpy.data.objects.remove(o)
        it = Item(name)
        all_[name](it)
        it.bake(os.path.join(cache, name + ".npz"))


main()
