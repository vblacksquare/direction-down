"""Tileable terrain and water textures for planet 1, written as PNG into mods/core/level/planet1/textures/.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/level_textures.py -- --out mods/core/level/planet1/textures

Optional: `--preview-dir DIR` also writes a shaded 3x3 tiled preview of every set (r4_<name>.png), which is how
the seams are checked by eye; the script also prints a numeric seam check (the jump across the wrap-around edge
against the jump between two neighbouring pixels inside the image).

The living ground (grass, moss, straw, mud, sand) is modelled and rendered from above (class Ground); rock, ash
and the works of the ancients (relic, hull, alloy, bone) are computed as height fields. `--only grass,hull` rebuilds
just these sets (`water` for the water), so several runs can share the work.

The textures are procedural and periodic by construction (value noise on a wrapped lattice, wrapped Worley cells,
strokes that wrap round the edges, sines with whole numbers of periods), so they tile exactly. Blender's own
noise nodes are not periodic, which is why this does not go through a Cycles bake.

Files per set (all 1024 x 1024, 8 bit):
- <set>_albedo.png   sRGB colour; alpha = height (hull and alloy: the glow of the engraving).
- <set>_normal.png   tangent-space normal map, OpenGL convention (+Y, green, points up the image; the same as
                     Godot expects, no green flip). Flat = (128, 128, 255).
- <set>_orm.png      packed: R = ambient occlusion, G = roughness, B = metallic. Linear data.
Water: water_normal_large.png, water_normal_small.png (same normal convention) and water_foam.png (grey, the foam
mask is every channel).
textures.json lists the sets, files and tile size in metres.
"""

import json
import math
import os
import struct
import sys
import zlib

import numpy as np

N = 1024


# ---------------------------------------------------------------------------------------------------------
# Periodic noise
# ---------------------------------------------------------------------------------------------------------

def smooth(t):
    return t * t * (3.0 - 2.0 * t)


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def pnoise(period, seed, px=None):
    """Value noise in [-1, 1] that repeats every N pixels: `period` lattice cells across (px across, if given)."""
    py = period
    px = period if px is None else px
    lattice = np.random.RandomState(seed).uniform(-1.0, 1.0, (py, px))
    u = np.arange(N) / N * px
    v = np.arange(N) / N * py
    i0, j0 = np.floor(u).astype(int), np.floor(v).astype(int)
    fu, fv = smooth(u - i0)[None, :], smooth(v - j0)[:, None]
    i0, i1 = i0 % px, (i0 + 1) % px
    j0, j1 = j0 % py, (j0 + 1) % py
    a = lattice[np.ix_(j0, i0)]
    b = lattice[np.ix_(j0, i1)]
    c = lattice[np.ix_(j1, i0)]
    d = lattice[np.ix_(j1, i1)]
    return (a * (1 - fu) + b * fu) * (1 - fv) + (c * (1 - fu) + d * fu) * fv


def fbm(period, octaves, seed, gain=0.5):
    total = np.zeros((N, N))
    norm = 0.0
    for o in range(octaves):
        amp = gain ** o
        total += amp * pnoise(period * 2 ** o, seed * 17 + o)
        norm += amp
    return total / norm


def worley(cells, seed):
    """Periodic Worley noise: F1, F2 (distances in cell units) and the id of the nearest feature point."""
    rng = np.random.RandomState(seed)
    pts = rng.uniform(0.0, 1.0, (cells, cells, 2))
    ids = rng.uniform(0.0, 1.0, (cells, cells))
    u = np.arange(N) / N * cells
    X, Y = np.meshgrid(u, u)
    ci, cj = np.floor(X).astype(int), np.floor(Y).astype(int)
    f1 = np.full((N, N), 1e9)
    f2 = np.full((N, N), 1e9)
    nid = np.zeros((N, N))
    for dj in (-1, 0, 1):
        for di in (-1, 0, 1):
            ii, jj = (ci + di) % cells, (cj + dj) % cells
            px = ci + di + pts[jj, ii, 0]
            py = cj + dj + pts[jj, ii, 1]
            d = np.hypot(X - px, Y - py)
            closer = d < f1
            f2 = np.where(closer, f1, np.minimum(f2, d))
            nid = np.where(closer, ids[jj, ii], nid)
            f1 = np.where(closer, d, f1)
    return f1, f2, nid


def blur(img, r):
    """Periodic box blur of radius r pixels."""
    out = np.zeros_like(img)
    for k in range(-r, r + 1):
        out += np.roll(img, k, axis=1)
    img2 = out / (2 * r + 1)
    out = np.zeros_like(img)
    for k in range(-r, r + 1):
        out += np.roll(img2, k, axis=0)
    return out / (2 * r + 1)


def strokes(count, seed, length, direction=(math.pi / 2, 0.7), curl=0.4, thick=2, hrange=(0.3, 1.0)):
    """Thin curved strokes (grass blades, straw) drawn wrapping round the image edges. Returns the height of
    the topmost stroke per pixel, a random tone per stroke (0..1) and a coverage mask. direction = (mean angle,
    spread); angles are in image space, so pi/2 points down the image."""
    rng = np.random.RandomState(seed)
    x0, y0 = rng.uniform(0, N, count), rng.uniform(0, N, count)
    ang = direction[0] + rng.uniform(-direction[1], direction[1], count)
    ln = rng.uniform(length[0], length[1], count)
    bend = rng.uniform(-curl, curl, count)
    base_h = rng.uniform(hrange[0], hrange[1], count)
    tone = rng.uniform(0.0, 1.0, count)
    steps = int(length[1] / 0.8) + 1
    t = np.linspace(0.0, 1.0, steps)[None, :]
    a = ang[:, None] + bend[:, None] * t ** 2
    # integrate the direction so the stroke bends
    xs = x0[:, None] + np.cos(a) * ln[:, None] * t
    ys = y0[:, None] + np.sin(a) * ln[:, None] * t
    hv = base_h[:, None] * (0.55 + 0.45 * t)  # tips stand higher than the roots
    tv = np.repeat(tone[:, None], steps, axis=1) * (0.6 + 0.4 * t)
    order = np.argsort(base_h)
    xs, ys, hv, tv = xs[order], ys[order], hv[order], tv[order]
    height = np.zeros((N, N))
    tonemap = np.zeros((N, N))
    cover = np.zeros((N, N))
    offsets = [(0, 0), (1, 0), (0, 1), (1, 1)][: max(1, thick)]
    for ox, oy in offsets:
        ix = (np.floor(xs).astype(int) + ox) % N
        iy = (np.floor(ys).astype(int) + oy) % N
        height[iy.ravel(), ix.ravel()] = hv.ravel()
        tonemap[iy.ravel(), ix.ravel()] = tv.ravel()
        cover[iy.ravel(), ix.ravel()] = 1.0
    return height, tonemap, cover


def lerp(a, b, t):
    t = np.asarray(t)[..., None] if np.ndim(t) == 2 else t
    return np.asarray(a) * (1 - t) + np.asarray(b) * t


def col(r, g, b):
    return np.array([r, g, b], float)


# ---------------------------------------------------------------------------------------------------------
# Maps from a height field
# ---------------------------------------------------------------------------------------------------------

def normal_map(h, strength):
    """OpenGL tangent-space normal (+Y up the image) from a height field in 0..1; `strength` scales the slope."""
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5 * strength  # per image row (down)
    n = np.stack([-dx, dy, np.ones_like(h)], axis=-1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n * 0.5 + 0.5


def occlusion(h, radius=7, strength=2.5):
    return np.clip(1.0 - np.clip(blur(h, radius) - h, 0.0, None) * strength, 0.35, 1.0)


def finish(albedo, h, rough, normal_strength, ao_strength=2.5, ao_radius=7):
    ao = occlusion(h, ao_radius, ao_strength)
    return {"albedo": np.clip(albedo, 0, 1), "normal": normal_map(h, normal_strength),
            "orm": np.stack([ao, np.clip(rough, 0, 1), np.zeros_like(ao)], axis=-1)}


# ---------------------------------------------------------------------------------------------------------
# Terrain sets. Colours are sRGB, muted and desaturated.
# ---------------------------------------------------------------------------------------------------------

class Ground:
    """A square of ground modelled for real (soil, matted blades, stones, litter) and seen from straight above, so
    the maps have true depth instead of painted strokes. Units are tiles (0..1); whatever crosses an edge is
    repeated on the other side, so the picture tiles. render() gives colour, normal and height."""

    def __init__(self, height, colour, relief):
        """`height` (N x N, 0..1) and `colour` (sRGB) of the soil; `relief` is the height of 1 in tiles."""
        step, pad = 2, 4
        n = N // step
        index = (np.arange(-pad, n + pad + 1) * step) % N  # a few cells past the edges, so the normals join up
        h = height[np.ix_(index, index)] * relief
        c = colour[np.ix_(index, index)]
        self.soil, self.relief = height, relief
        m = n + 2 * pad + 1
        jj, ii = np.meshgrid(np.arange(m), np.arange(m), indexing="ij")
        v = np.stack([(ii - pad) / n, 1.0 - (jj - pad) / n, h], -1).reshape(-1, 3)
        k = (jj[:-1, :-1] * m + ii[:-1, :-1]).ravel()
        quads = np.stack([k, k + m, k + m + 1, k + 1], -1)
        tris = np.concatenate([quads[:, [0, 1, 2]], quads[:, [0, 2, 3]]])
        self.v, self.c, self.f = [v], [c.reshape(-1, 3)], [tris]
        self.count = len(v)

    def soil_at(self, x, y):
        i = (np.floor(np.mod(x, 1.0) * N).astype(int)) % N
        j = (np.floor(np.mod(1.0 - y, 1.0) * N).astype(int)) % N
        return self.soil[j, i] * self.relief

    def add(self, v, c, f):
        """Many copies of one shape: v (n, k, 3), colours (n, k, 3), faces (m, 3) of the shape."""
        k = v.shape[1]
        lo, hi = v[..., :2].min(1), v[..., :2].max(1)
        for ox in (-1, 0, 1):
            for oy in (-1, 0, 1):
                off = np.array([ox, oy], float)
                keep = np.all((hi + off > 0) & (lo + off < 1), axis=1)
                if not keep.any():
                    continue
                w = v[keep] + np.array([ox, oy, 0.0])
                self.v.append(w.reshape(-1, 3))
                self.c.append(c[keep].reshape(-1, 3))
                self.f.append((f[None] + np.arange(len(w))[:, None, None] * k).reshape(-1, 3) + self.count)
                self.count += w.shape[0] * k

    def blades(self, count, seed, length, width, dark, light, rise=0.25, curl=1.2, lift=0.0, where=None):
        """Bent blades lying on the soil, each a strip of five segments with a raised middle rib."""
        rng = np.random.RandomState(seed)
        x, y = rng.uniform(0, 1, count), rng.uniform(0, 1, count)
        if where is not None:
            keep = rng.uniform(0, 1, count) < where[(np.floor((1 - y) * N).astype(int)) % N, (np.floor(x * N).astype(int)) % N]
            x, y = x[keep], y[keep]
            count = len(x)
        ang, bend = rng.uniform(0, 2 * math.pi, count), rng.uniform(-curl, curl, count)
        ln, wd = rng.uniform(*length, count), rng.uniform(*width, count)
        tone, up = rng.uniform(0, 1, count) ** 1.5, rng.uniform(0.15, 1.0, count) * rise
        t = np.linspace(0, 1, 6)
        a = ang[:, None] + bend[:, None] * t
        px = x[:, None] + np.cumsum(np.cos(a), 1) * ln[:, None] / 6
        py = y[:, None] + np.cumsum(np.sin(a), 1) * ln[:, None] / 6
        z = self.soil_at(px, py) + ln[:, None] * up[:, None] * np.sin(math.pi * (0.15 + 0.85 * t)) + lift
        half = wd[:, None] * 0.5 * np.minimum(1.0, (1.02 - t) * 2.2)
        nx, ny = -np.sin(a) * half, np.cos(a) * half
        rows = [np.stack([px + s * nx, py + s * ny, z + (0.45 * half if s == 0 else 0)], -1) for s in (-1, 0, 1)]
        v = np.stack(rows, 2).reshape(count, 18, 3)
        shade = np.clip(tone[:, None] * 0.75 + 0.35 * t, 0, 1)
        col = lerp(np.asarray(dark), np.asarray(light), shade)
        col = np.repeat(col[:, :, None], 3, 2) * np.array([0.82, 1.0, 0.9])[None, None, :, None]
        f = []
        for i in range(5):
            for q in (0, 1):
                p0 = i * 3 + q
                f += [(p0, p0 + 3, p0 + 4), (p0, p0 + 4, p0 + 1)]
        self.add(v, col.reshape(count, 18, 3), np.array(f))

    def stones(self, count, seed, radius, dark, light, where=None, squash=(0.4, 0.8), sink=0.35):
        rng = np.random.RandomState(seed)
        x, y = rng.uniform(0, 1, count), rng.uniform(0, 1, count)
        if where is not None:
            keep = rng.uniform(0, 1, count) < where[(np.floor((1 - y) * N).astype(int)) % N, (np.floor(x * N).astype(int)) % N]
            x, y = x[keep], y[keep]
            count = len(x)
        base, faces = _sphere()
        r = radius[0] + (radius[1] - radius[0]) * rng.uniform(0, 1, count) ** 3
        # a few planes cut from the sphere make it a broken stone, not a ball
        v = np.repeat(base[None], count, 0)
        for _ in range(7):
            d = rng.normal(size=(count, 3))
            d /= np.linalg.norm(d, axis=1, keepdims=True)
            over = np.maximum(np.einsum("nvk,nk->nv", v, d) - rng.uniform(0.45, 0.85, count)[:, None], 0)
            v = v - over[..., None] * d[:, None]
        v = v * np.stack([np.ones(count), rng.uniform(0.6, 1.0, count), rng.uniform(*squash, count)], -1)[:, None]
        a = rng.uniform(0, 2 * math.pi, count)
        ca, sa = np.cos(a)[:, None], np.sin(a)[:, None]
        v = np.stack([v[..., 0] * ca - v[..., 1] * sa, v[..., 0] * sa + v[..., 1] * ca, v[..., 2]], -1) * r[:, None, None]
        v += np.stack([x, y, self.soil_at(x, y) + r * (0.5 - sink)], -1)[:, None]
        tone = rng.uniform(0, 1, count)[:, None] * 0.7 + 0.3 * rng.uniform(0, 1, (count, len(base)))
        self.add(v, lerp(np.asarray(dark), np.asarray(light), tone), faces)

    def render(self):
        """(colour sRGB, normal 0..1 with green up the image, height 0..1), each N x N, first row at the top."""
        import bpy
        v, c, f = np.concatenate(self.v), np.concatenate(self.c), np.concatenate(self.f)
        for o in list(bpy.data.objects):
            bpy.data.objects.remove(o, do_unlink=True)
        me = bpy.data.meshes.new("ground")
        me.vertices.add(len(v))
        me.vertices.foreach_set("co", v.astype(np.float32).ravel())
        me.loops.add(f.size)
        me.loops.foreach_set("vertex_index", f.astype(np.int32).ravel())
        me.polygons.add(len(f))
        me.polygons.foreach_set("loop_start", np.arange(0, f.size, 3, dtype=np.int32))
        me.polygons.foreach_set("use_smooth", np.ones(len(f), bool))
        me.update()
        layer = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        layer.data.foreach_set("color", np.concatenate([c, np.ones((len(c), 1))], 1).astype(np.float32).ravel())
        ob = bpy.data.objects.new("ground", me)
        scene = bpy.context.scene
        scene.collection.objects.link(ob)
        cam = bpy.data.cameras.new("top")
        cam.type, cam.ortho_scale, cam.clip_end = "ORTHO", 1.0, 20.0
        eye = bpy.data.objects.new("top", cam)
        eye.location = (0.5, 0.5, 5.0)
        scene.collection.objects.link(eye)
        scene.camera = eye
        scene.render.engine = "BLENDER_EEVEE"
        scene.eevee.taa_render_samples = 32
        scene.render.resolution_x = scene.render.resolution_y = N
        scene.render.resolution_percentage = 100
        scene.view_settings.view_transform = "Raw"
        scene.render.image_settings.file_format = "OPEN_EXR"
        scene.render.image_settings.color_depth = "32"
        top = float(v[:, 2].max())
        out = []
        for what in ("colour", "normal", "height"):
            mat = bpy.data.materials.new(what)
            mat.use_nodes = True
            t = mat.node_tree
            t.nodes.clear()
            em, end = t.nodes.new("ShaderNodeEmission"), t.nodes.new("ShaderNodeOutputMaterial")
            t.links.new(em.outputs[0], end.inputs[0])
            if what == "colour":
                src = t.nodes.new("ShaderNodeAttribute")
                src.attribute_name = "Col"
                t.links.new(src.outputs["Color"], em.inputs[0])
            else:
                geo = t.nodes.new("ShaderNodeNewGeometry")
                mad = t.nodes.new("ShaderNodeVectorMath")
                mad.operation = "MULTIPLY_ADD"
                if what == "normal":  # blades are open strips: both sides face the camera
                    side = t.nodes.new("ShaderNodeVectorMath")
                    side.operation = "FACEFORWARD"
                    side.inputs[1].default_value = side.inputs[2].default_value = (0, 0, -1)
                    t.links.new(geo.outputs["Normal"], side.inputs[0])
                    t.links.new(side.outputs[0], mad.inputs[0])
                    mad.inputs[1].default_value = mad.inputs[2].default_value = (0.5, 0.5, 0.5)
                    t.links.new(mad.outputs[0], em.inputs[0])
                else:
                    sep = t.nodes.new("ShaderNodeSeparateXYZ")
                    t.links.new(geo.outputs["Position"], sep.inputs[0])
                    t.links.new(sep.outputs[2], em.inputs[1])
                    em.inputs[0].default_value = (1, 1, 1, 1)
            me.materials.clear()
            me.materials.append(mat)
            path = os.path.join(bpy.app.tempdir, "ground_%s.exr" % what)
            scene.render.filepath = path
            bpy.ops.render.render(write_still=True)
            img = bpy.data.images.load(path)
            img.colorspace_settings.name = "Non-Color"
            px = np.empty(N * N * 4, np.float32)
            img.pixels.foreach_get(px)
            bpy.data.images.remove(img)
            out.append(px.reshape(N, N, 4)[::-1, :, :3].astype(float))
        colour, normal, height = out[0], out[1], out[2][..., 0]
        return np.clip(colour, 0, 1), normal, np.clip(height / top, 0, 1)


def _sphere():
    """An icosphere of 162 vertices."""
    t = (1 + 5 ** 0.5) / 2
    v = [(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t),
         (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1)]
    f = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6),
         (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7),
         (9, 8, 1)]
    v = [np.array(p) / np.linalg.norm(p) for p in v]
    for _ in range(2):
        mids, out = {}, []

        def mid(a, b):
            key = (min(a, b), max(a, b))
            if key not in mids:
                p = v[a] + v[b]
                v.append(p / np.linalg.norm(p))
                mids[key] = len(v) - 1
            return mids[key]

        for a, b, c in f:
            ab, bc, ca = mid(a, b), mid(b, c), mid(c, a)
            out += [(a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca)]
        f = out
    return np.array(v), np.array(f)


def unit(a):
    return (a - a.min()) / (a.max() - a.min())


def from_ground(g, rough, cavity=0.55, gain=1.4):
    """The maps of a rendered ground: hollows are darker in the colour too, or the soil looks like a print."""
    colour, normal, h = g.render()
    h = unit(h)
    ao = np.clip(1.0 - np.clip(blur(h, 8) - h, 0, None) * 2.6, 0.3, 1.0)
    colour = colour * (1 - cavity + cavity * ao)[..., None] * gain
    rough = rough(h) if callable(rough) else rough
    return {"albedo": np.clip(colour, 0, 1), "normal": normal, "height": h,
            "orm": np.stack([ao, np.clip(np.broadcast_to(rough, h.shape), 0, 1), np.zeros_like(h)], axis=-1)}


def soil(seed, dark, light, clods=26):
    """Dark crumbly earth: height 0..1 and colour."""
    f1, _, nid = worley(clods, seed)
    crumbs, _, _ = worley(clods * 4, seed + 1)
    h = unit(0.5 * fbm(5, 4, seed + 2) + 0.35 * (1 - np.clip(f1, 0, 1)) * (0.4 + nid) + 0.12 * (1 - np.clip(crumbs, 0, 1))
             + 0.1 * fbm(90, 3, seed + 3))
    c = lerp(np.asarray(dark), np.asarray(light), np.clip(h * 0.8 + 0.25 * fbm(9, 4, seed + 4), 0, 1))
    return h, c


def set_grass():
    """The floor of the meadow, seen between the blades of the grass: black soil, matted dead blades, live ones."""
    h, c = soil(110, col(0.075, 0.068, 0.055), col(0.19, 0.17, 0.13))
    g = Ground(h, c, 0.022)
    g.stones(260, 111, (0.002, 0.011), col(0.13, 0.13, 0.13), col(0.33, 0.33, 0.32))
    g.blades(11000, 112, (0.03, 0.08), (0.0022, 0.0042), col(0.13, 0.11, 0.075), col(0.40, 0.35, 0.23), 0.12)
    g.blades(9000, 113, (0.025, 0.07), (0.0024, 0.0048), col(0.075, 0.09, 0.05), col(0.27, 0.31, 0.17), 0.3, lift=0.002)
    return from_ground(g, 0.92, 0.7)


def set_moss():
    f1, f2, nid = worley(17, 201)
    g1, _, gid = worley(60, 202)
    cushion = np.clip(1.0 - f1, 0, 1) ** 0.6 * (0.45 + 0.55 * nid)
    h = unit(0.62 * cushion + 0.16 * (1 - np.clip(g1, 0, 1)) + 0.25 * fbm(7, 4, 203) + 0.05 * fbm(170, 2, 206))
    c = lerp(col(0.05, 0.062, 0.035), col(0.19, 0.225, 0.095), np.clip(h * 1.1 - 0.1 + 0.2 * fbm(9, 4, 204), 0, 1))
    c = lerp(c, col(0.27, 0.25, 0.12), smoothstep(0.25, 0.7, fbm(12, 4, 205)) * 0.55)
    g = Ground(h, c, 0.03)
    g.blades(26000, 207, (0.006, 0.013), (0.0018, 0.003), col(0.07, 0.085, 0.04), col(0.33, 0.37, 0.16), 0.7, 0.5)
    g.stones(90, 208, (0.004, 0.02), col(0.12, 0.125, 0.125), col(0.3, 0.3, 0.3), squash=(0.3, 0.6))
    return from_ground(g, 0.88, 0.75)


def set_straw():
    """Dead grass beaten flat, grey as old bone."""
    h, c = soil(310, col(0.10, 0.085, 0.065), col(0.22, 0.19, 0.145))
    g = Ground(h, c, 0.02)
    g.blades(15000, 311, (0.05, 0.13), (0.0022, 0.0045), col(0.20, 0.175, 0.125), col(0.50, 0.455, 0.34), 0.1, 0.9)
    g.blades(6000, 312, (0.06, 0.15), (0.0022, 0.0045), col(0.27, 0.24, 0.17), col(0.62, 0.575, 0.44), 0.16, 0.9, lift=0.003)
    g.stones(120, 313, (0.002, 0.009), col(0.14, 0.14, 0.14), col(0.33, 0.33, 0.32))
    return from_ground(g, 0.93, 0.75)


def set_mud():
    """Wet black earth: clods and stones round flat films of water."""
    h, c = soil(410, col(0.055, 0.047, 0.038), col(0.17, 0.142, 0.11), 18)
    low = 0.5 + 0.5 * fbm(5, 4, 411)
    wet = smoothstep(0.45, 0.3, low + 0.3 * h - 0.12)
    h = np.maximum(h * (0.55 + 0.6 * low), 0.0)
    level = np.where(wet > 0, np.maximum(0.2, h * (1 - wet)), h)
    c = lerp(c, col(0.03, 0.028, 0.024), wet * 0.85)
    g = Ground(level, c, 0.03)
    g.stones(900, 412, (0.0025, 0.018), col(0.10, 0.10, 0.10), col(0.30, 0.29, 0.275), 1 - 0.8 * wet)
    g.blades(900, 413, (0.02, 0.06), (0.002, 0.004), col(0.12, 0.10, 0.07), col(0.30, 0.26, 0.18), 0.08, where=1 - wet)
    out = from_ground(g, 0.8, 0.7)
    out["orm"][..., 1] = np.clip(0.74 - 0.62 * wet + 0.1 * fbm(30, 2, 414), 0.08, 1)
    return out


def set_sand():
    """Grey river gravel in silt."""
    h = unit(0.6 * fbm(6, 4, 510) + 0.2 * fbm(120, 2, 511))
    c = lerp(col(0.17, 0.16, 0.14), col(0.33, 0.315, 0.28), np.clip(h + 0.25 * fbm(14, 3, 512), 0, 1))
    where = smoothstep(0.3, 0.65, 0.5 + 0.5 * fbm(7, 3, 513)) * 0.85 + 0.15
    g = Ground(h, c, 0.012)
    g.stones(5200, 514, (0.002, 0.013), col(0.13, 0.132, 0.135), col(0.44, 0.43, 0.41), where)
    return from_ground(g, 0.84, 0.75)


def afbm(rows, cols, octaves, seed, gain=0.5):
    """Anisotropic periodic fbm: `rows` lattice cells down the image, `cols` across it. Few cells across and many
    down gives streaks that run along X; the opposite gives vertical streaks."""
    total = np.zeros((N, N))
    norm = 0.0
    for o in range(octaves):
        amp = gain ** o
        total += amp * pnoise(rows * 2 ** o, seed * 19 + o, px=cols * 2 ** o)
        norm += amp
    return total / norm


def set_rock():
    """Weathered bedded cliff stone. Beds run along the image's X axis (horizontal stripes) with uneven
    thickness that pinches and swells, ragged bedding crevices, fractures that follow the bedding and others that
    wander across it, a few vertical joints, and dirt, moss and lichen gathered in the crevices. There are no
    cells, and the colour drifts broadly, so 8 m tiles do not repeat at a glance."""
    u = np.arange(N)[None, :] / N
    v = np.arange(N)[:, None] / N
    K = 14  # beds per tile on average
    vw = (v + 0.018 * np.sin(2 * math.pi * (2 * v) + 1.0) + 0.011 * np.sin(2 * math.pi * (5 * v) + 2.0)
          + 0.006 * np.sin(2 * math.pi * (13 * v) + 0.5))
    warp = 0.5 * fbm(2, 3, 601) + 0.35 * afbm(7, 2, 3, 602) + 0.12 * fbm(12, 3, 616)
    phase = K * vw + warp + 0.07 * afbm(60, 9, 3, 617)  # the last term makes the bed edges ragged
    band = np.floor(phase)
    frac = phase - band
    bi = band.astype(int) % K
    rng = np.random.RandomState(603)
    tone_b = rng.uniform(0.0, 1.0, K)[bi]
    warm_b = (rng.uniform(0.0, 1.0, K) > 0.7).astype(float)[bi]
    prot_b = rng.uniform(0.0, 1.0, K)[bi]
    strength_b = rng.uniform(0.4, 1.0, K)[bi]

    # bedding crevices: shallow, ragged and mostly broken up, only some beds have a deep one
    breaks = smoothstep(0.3, 0.6, 0.5 + 0.5 * afbm(40, 4, 3, 604))
    width = 0.025 + 0.05 * (0.5 + 0.5 * afbm(30, 4, 2, 605))
    bed_crev = (1.0 - smoothstep(0.0, width, frac)) * (0.2 + 0.8 * breaks) * strength_b
    # fractures parallel to the bedding but wandering off it, and sparse
    wobble = afbm(50, 4, 3, 606)
    crack_line = 1.0 - smoothstep(0.0, 0.05, np.abs(np.sin(math.pi * (phase * 2.0 + 1.6 * wobble))))
    crack_here = smoothstep(0.64, 0.82, 0.5 + 0.5 * afbm(24, 3, 3, 607))
    wander = crack_line * crack_here
    # irregular fissures that cut across the bedding in any direction
    fiss_n = np.abs(fbm(16, 4, 618))
    fissure = smoothstep(0.985, 0.998, 1.0 - fiss_n) * smoothstep(0.3, 0.6, 0.5 + 0.5 * fbm(6, 3, 619))
    # a few short vertical joints
    ux = u + 0.010 * fbm(16, 3, 608) + 0.02 * (frac - 0.5) * (rng.uniform(-1, 1, K)[bi])
    joints = rng.uniform(0.0, 1.0, (K, 3))
    active = (rng.uniform(0.0, 1.0, (K, 3)) > 0.62).astype(float)
    d = np.abs(((ux[..., None] - joints[bi] + 0.5) % 1.0) - 0.5)
    jd = d.min(axis=-1)
    jn_active = np.take_along_axis(active[bi], d.argmin(axis=-1)[..., None], axis=-1)[..., 0]
    seg = smoothstep(0.4, 0.6, 0.5 + 0.5 * fbm(26, 2, 620))
    joint = (1.0 - smoothstep(0.0008, 0.003, jd)) * jn_active * seg * smoothstep(0.05, 0.25, frac)

    crev = np.clip(np.maximum.reduce([bed_crev, 0.7 * wander, 0.6 * fissure, 0.9 * joint]), 0, 1)
    dirt_src = np.clip(np.maximum.reduce([bed_crev, 0.7 * wander, 0.9 * joint]), 0, 1)

    grain = afbm(64, 8, 3, 609)
    fine = fbm(110, 3, 610)
    low = fbm(3, 3, 611)
    chip = fbm(34, 4, 621)
    rounding = smoothstep(0.0, 0.18, frac) * (1.0 - 0.25 * frac)
    h = 0.25 * prot_b + 0.2 * rounding + 0.1 * grain + 0.09 * fine + 0.14 * chip + 0.08 * low - 0.3 * crev
    h = (h - h.min()) / (h.max() - h.min())

    # colour: low contrast between beds, broad drift, streaks and patches instead of flat stripes
    drift = 0.5 + 0.5 * afbm(5, 3, 3, 622)
    tone = np.clip(0.1 + 0.3 * tone_b + 0.3 * drift + 0.4 * (0.5 + 0.5 * fbm(7, 4, 624)) + 0.15 * (0.5 + 0.5 * low), 0, 1)
    grey = lerp(col(0.25, 0.255, 0.27), col(0.46, 0.46, 0.46), tone)
    brown = col(0.42, 0.36, 0.29)
    warm = np.clip(0.35 * warm_b + 0.6 * smoothstep(0.55, 0.8, 0.5 + 0.5 * fbm(4, 3, 623)), 0, 0.7)
    base = lerp(grey, brown, warm)
    base = base * (0.9 + 0.2 * grain[..., None]) * (0.93 + 0.14 * fine[..., None]) * (0.92 + 0.16 * chip[..., None])
    streaks = smoothstep(0.55, 0.9, 0.5 + 0.5 * afbm(3, 36, 3, 612))
    base = base * (1.0 - 0.2 * streaks)[..., None]
    base = base * (0.85 + 0.2 * rounding)[..., None]
    near = np.clip(blur(dirt_src, 5) * 3.0, 0, 1)
    wide = np.clip(blur(dirt_src, 18) * 2.5, 0, 1)
    base = lerp(base, col(0.12, 0.105, 0.085), np.clip(near * 0.4 + blur(crev, 1) * 0.4, 0, 1))
    moss = smoothstep(0.45, 0.7, 0.5 + 0.5 * fbm(30, 3, 613)) * wide
    base = lerp(base, col(0.22, 0.27, 0.13), moss * 0.45)
    lichen = smoothstep(0.62, 0.74, 0.5 + 0.5 * fbm(70, 3, 614)) * (0.2 + 0.8 * wide)
    base = lerp(base, col(0.58, 0.60, 0.45), lichen * 0.55)
    base = lerp(base, col(0.62, 0.40, 0.14), smoothstep(0.82, 0.9, 0.5 + 0.5 * fbm(55, 2, 615)) * wide * 0.4)

    rough = 0.78 + 0.12 * grain - 0.06 * rounding + 0.12 * lichen + 0.1 * moss
    out = finish(base, h, rough, 13.0, 2.5, 10)
    out["orm"][..., 0] = np.clip(out["orm"][..., 0] * (1.0 - 0.45 * near), 0.25, 1.0)
    return out


def set_ash():
    f1, f2, nid = worley(11, 701)
    crack = (1.0 - smoothstep(0.0, 0.035, f2 - f1)) * smoothstep(0.35, 0.6, 0.5 + 0.5 * fbm(7, 3, 708))
    flake = smoothstep(0.35, 0.65, 0.5 + 0.5 * fbm(14, 3, 706)) * (1.0 - smoothstep(0.6, 0.95, f1))
    tone = 0.5 + 0.5 * fbm(5, 4, 702)
    base = lerp(col(0.13, 0.122, 0.113), col(0.27, 0.26, 0.25), np.clip(0.55 * tone + 0.5 * flake, 0, 1))
    base = base * (0.9 + 0.2 * nid[..., None] * 0.5) * (0.92 + 0.16 * fbm(70, 2, 707)[..., None])
    ember = smoothstep(0.9, 0.96, 0.5 + 0.5 * fbm(150, 2, 703)) * crack
    base = lerp(base, col(0.50, 0.20, 0.06), ember * 0.7)  # a few dying embers in the cracks
    base = base * (1.0 - 0.5 * crack[..., None])
    h = 0.5 * fbm(9, 4, 704) + 0.3 * flake + 0.2 * fbm(60, 2, 705) - 0.5 * crack
    h = (h - h.min()) / (h.max() - h.min())
    return finish(base, h, 0.96 - 0.1 * ember, 14.0, 2.5, 8)


def masonry(seed, courses, wide, split, least):
    """Plates (x, y, w, h, in pixels) that cover the wrapped square: courses of uneven height, each cut into plates of
    uneven width with its own offset (so no joint runs through), some of them cut again. `courses` are relative
    heights, `wide` the range of widths in pixels, `split` the chance of a second cut, `least` the smallest side."""
    rng = np.random.RandomState(seed)
    ys = np.round(np.concatenate([[0], np.cumsum(courses)]) / np.sum(courses) * N).astype(int)
    out = []

    def cut(x, y, w, h, chance):
        if rng.uniform() < chance and max(w, h) >= 2 * least:
            t = rng.choice([0.25, 0.33, 0.5, 0.67, 0.75])
            if w > h * 1.2 or (w >= h and rng.uniform() < 0.5):
                k = int(np.clip(w * t, least, w - least))
                cut(x, y, k, h, chance * 0.6)
                cut(x + k, y, w - k, h, chance * 0.6)
            elif h >= 2 * least:
                k = int(np.clip(h * t, least, h - least))
                cut(x, y, w, k, chance * 0.6)
                cut(x, y + k, w, h - k, chance * 0.6)
            else:
                out.append((x, y, w, h))
        else:
            out.append((x, y, w, h))

    for y0, y1 in zip(ys, ys[1:]):
        x0, x = rng.randint(N), 0
        while x < N:
            w = rng.randint(*wide)
            if N - x - w < wide[0]:
                w = N - x
            cut((x0 + x) % N, int(y0), int(w), int(y1 - y0), split)
            x += w
    return out


class Plates:
    """Paints a wall or a floor of plates into height, tone, glow and seam maps (wrapped)."""

    def __init__(self, seed, *layout):
        self.rng = np.random.RandomState(seed + 1)
        self.h, self.tone, self.glow = np.zeros((N, N)), np.zeros((N, N)), np.zeros((N, N))
        self.edge = np.zeros((N, N))  # distance to the edge of the plate, pixels
        self.engraved = np.zeros((N, N))
        self.list = masonry(seed, *layout)

    def window(self, plate):
        x, y, w, h = plate
        ix = np.ix_((y + np.arange(h)) % N, (x + np.arange(w)) % N)
        X, Y = np.meshgrid(np.arange(w) + 0.5, np.arange(h) + 0.5)
        return ix, X, Y, w, h

    def base(self, plate, gap, bevel, tilt=0.05, corner=0.0):
        ix, X, Y, w, h = self.window(plate)
        d = np.minimum(np.minimum(X, w - X), np.minimum(Y, h - Y))
        if corner:  # cut corners
            cx, cy = np.minimum(X, w - X), np.minimum(Y, h - Y)
            d = np.minimum(d, (cx + cy - corner) / math.sqrt(2))
        r = self.rng
        lift = r.uniform(0.62, 0.8)
        slope = tilt * (r.uniform(-1, 1) * (X / w - 0.5) + r.uniform(-1, 1) * (Y / h - 0.5))
        self.h[ix] = smoothstep(gap, gap + bevel, d) * (lift + slope)
        self.tone[ix] = r.uniform(0, 1)
        self.edge[ix] = d
        return ix, X, Y, w, h, d

    def carve(self, ix, mask, depth, glow=0.0):
        self.h[ix] = self.h[ix] - mask * depth
        self.engraved[ix] = np.maximum(self.engraved[ix], mask)
        if glow:
            self.glow[ix] = np.maximum(self.glow[ix], mask * glow)

    def traces(self, win, count, width=3.0, depth=0.22, glow=0.0, margin=16):
        """Channels that run straight, turn by 45 degrees and end in a round socket: circuitry cut in stone."""
        ix, X, Y, w, h, d = win
        r = self.rng
        grid = 14.0
        along = h >= w
        L, W = (h, w) if along else (w, h)
        for n in range(count):
            c = margin + grid * (n + 0.5) + (W - 2 * margin - grid * count) * 0.5
            c2 = np.clip(c + grid * r.randint(-3, 4), margin, W - margin)
            t0, t1 = sorted(r.uniform(margin, L - margin, 2))
            if t1 - t0 < L * 0.3:
                t0, t1 = margin, L * r.uniform(0.5, 0.95) - margin
            tm = r.uniform(t0, t1)
            te = min(tm + abs(c2 - c), t1)
            pts = [(c, t0), (c, tm), (c2 if te - tm >= abs(c2 - c) - 1 else c, te), (c2 if te - tm >= abs(c2 - c) - 1 else c, t1)]
            m = np.zeros_like(X)
            A, B = (X, Y) if along else (Y, X)
            for (ax, ay), (bx, by) in zip(pts, pts[1:]):
                vx, vy = bx - ax, by - ay
                q = np.clip(((A - ax) * vx + (B - ay) * vy) / max(vx * vx + vy * vy, 1e-6), 0, 1)
                m = np.maximum(m, 1 - smoothstep(width * 0.5, width * 0.5 + 1.5, np.hypot(A - ax - q * vx, B - ay - q * vy)))
            for px, py in (pts[0], pts[-1]):
                rr = np.hypot(A - px, B - py)
                m = np.maximum(m, (1 - smoothstep(5.0, 6.5, rr)) * smoothstep(1.5, 3.0, rr))
            self.carve(ix, m, depth, glow if r.uniform() < 0.6 else 0.0)

    def slots(self, win, pitch=13, depth=0.4, margin=20):
        ix, X, Y, w, h, d = win
        inside = smoothstep(margin, margin + 3, np.minimum(X, w - X)) * smoothstep(margin, margin + 3, np.minimum(Y, h - Y))
        self.carve(ix, inside * smoothstep(0.35, 0.55, np.abs(np.mod(Y / pitch, 1.0) - 0.5) * 2), depth)

    def ring(self, win, glow=0.0, depth=0.25):
        ix, X, Y, w, h, d = win
        rr = np.hypot(X - w / 2, Y - h / 2)
        R = min(w, h) * 0.34
        a = np.arctan2(Y - h / 2, X - w / 2)
        for k, (frac, wd) in enumerate(((1.0, 5.0), (0.72, 3.0), (0.3, 4.0))):
            m = 1 - smoothstep(wd * 0.5, wd * 0.5 + 1.5, np.abs(rr - R * frac))
            m = m * (np.mod(a * 3 / math.pi + k * 0.7, 1.0) > 0.16)
            self.carve(ix, m, depth, glow if k == 1 else 0.0)
        spokes = (np.abs(np.mod(a * 6 / math.pi, 1.0) - 0.5) * rr * math.pi / 6 < 1.6) & (rr > R * 0.75) & (rr < R * 0.95)
        self.carve(ix, spokes.astype(float), depth)

    def inset(self, win, margin=18, depth=0.18):
        ix, X, Y, w, h, d = win
        self.carve(ix, smoothstep(margin, margin + 4, d), depth)
        self.engraved[ix] *= 0.0


def aged(p, seed, dark, light, stain, scratches, rough, metal=0.0, chip=0.45, streaks=1.0, crack=1.0, normal=9.0, dirt=None):
    """Plates after ten thousand years: chipped edges, cracks, soot in the seams, streaks run down from them."""
    chips = fbm(38, 4, seed)
    worn = smoothstep(16, 3, p.edge) * smoothstep(-0.05, 0.4, chips)  # broken off along the edges
    line = np.abs(fbm(5, 5, seed + 1))
    cracks = (1 - smoothstep(0.004, 0.02, line)) * smoothstep(0.05, 0.35, fbm(4, 3, seed + 2)) * crack
    pits = smoothstep(0.42, 0.7, fbm(75, 3, seed + 3))
    h = p.h - chip * worn * 0.5 - 0.3 * cracks - 0.07 * pits + 0.05 * fbm(24, 4, seed + 4) + 0.02 * fbm(200, 2, seed + 5)
    h = np.clip(unit(h), 0, 1)
    seam = smoothstep(9, 1, p.edge)
    soot = np.clip(blur(np.maximum(seam, np.maximum(p.engraved * 0.6, cracks)), 7) * 1.5, 0, 1)
    # rain: whatever is under a seam is stained, fading downwards
    run = np.zeros((N, N))
    src = seam * (0.4 + 0.6 * smoothstep(0.0, 0.5, pnoise(4, seed + 6, px=90)))
    for k in range(1, 90, 3):
        run = np.maximum(run, np.roll(src, k, axis=0) * (1 - k / 90))
    run *= smoothstep(-0.2, 0.5, afbm(3, 60, 3, seed + 7)) * streaks
    tone = np.clip(0.55 * p.tone + 0.35 * (0.5 + 0.5 * fbm(6, 5, seed + 8)) + 0.15 * fbm(60, 3, seed + 9), 0, 1)
    c = lerp(np.asarray(dark), np.asarray(light), tone)
    c = lerp(c, np.asarray(light) * 1.45, np.clip(worn * 0.55 + scratches * smoothstep(0.35, 0.75, fbm(52, 4, seed + 10)), 0, 1) * 0.5)
    patch = smoothstep(0.1, 0.55, fbm(7, 5, seed + 11))
    c = lerp(c, np.asarray(stain), np.clip(patch * 0.45 + 0.4 * run, 0, 0.75))
    c = c * (1 - 0.62 * soot - 0.3 * run * (1 - soot))[..., None]
    if dirt is not None:
        fill = smoothstep(0.5, 0.2, h + 0.35 * fbm(6, 4, seed + 12))
        c = lerp(c, np.asarray(dirt) * (0.8 + 0.4 * unit(fbm(60, 3, seed + 13)))[..., None], fill * 0.9)
        rough = rough + 0.2 * fill
    out = finish(c, h, np.clip(rough + 0.18 * soot + 0.12 * patch - 0.1 * worn + 0.08 * fbm(40, 3, seed + 14), 0.12, 1), normal * 2.2, 3.0, 8)
    out["orm"][..., 2] = np.clip(metal * (1 - 0.7 * patch - 0.6 * soot), 0, 1)
    out["height"] = h
    # most of the light has died: what is left flickers along a channel in pieces
    out["glow"] = p.glow * smoothstep(-0.15, 0.25, fbm(6, 3, seed + 15))
    return out


def set_relic():
    """Floor of the ancients under the soil: heavy slabs with worn engraving, earth in the joints."""
    p = Plates(901, (3, 2, 3.4, 1, 2.6), (190, 430), 0.45, 80)
    ringed = False
    for plate in p.list:
        w, h = plate[2:]
        win = p.base(plate, 3.0, 8.0, 0.2, 20.0 if min(w, h) > 150 else 0.0)
        if min(w, h) > 200 and not ringed:
            p.ring(win)
            ringed = True
        elif min(w, h) > 90 and p.rng.uniform() < 0.6:
            p.traces(win, int(min(w, h) / 45), 4.0, 0.2)
        elif p.rng.uniform() < 0.4:
            p.inset(win, 20, 0.12)
    return aged(p, 910, col(0.15, 0.155, 0.158), col(0.32, 0.32, 0.31), col(0.2, 0.195, 0.13), 0.3, 0.72, streaks=0.0,
                chip=1.0, dirt=col(0.16, 0.14, 0.105))


def set_hull():
    """The walls of the ancients: black fused stone in fitted plates, circuitry cut into it, a few veins alive."""
    p = Plates(927, (5, 1.1, 3.2, 0.7, 4.2, 1.6), (150, 420), 0.5, 48)
    for plate in p.list:
        w, h = plate[2:]
        win = p.base(plate, 1.2, 3.5, 0.08, 16.0 if min(w, h) > 130 and p.rng.uniform() < 0.4 else 0.0)
        roll = p.rng.uniform()
        if min(w, h) > 90:
            if roll < 0.5:
                p.traces(win, max(2, int(min(w, h) / 24)), 2.6, 0.24, 1.0)
            elif roll < 0.72:
                p.inset(win, 14, 0.16)
        elif max(w, h) > 90:
            if roll < 0.35:
                p.slots(win, 11, 0.35, 12)
            elif roll < 0.6:
                p.traces(win, max(1, int(min(w, h) / 30)), 2.4, 0.22, 0.7)
    return aged(p, 930, col(0.115, 0.12, 0.128), col(0.245, 0.248, 0.25), col(0.2, 0.17, 0.13), 0.35, 0.62)


def set_alloy():
    """Machine metal gone dull: long plates, ribs, rivets, brown corrosion."""
    p = Plates(941, (4, 1, 2.6, 3.4, 0.8), (260, 620), 0.35, 60)
    for plate in p.list:
        win = p.base(plate, 1.6, 3.0, 0.04)
        ix, X, Y, pw, ph, d = win
        roll = p.rng.uniform()
        if min(pw, ph) > 110 and roll < 0.35:
            p.slots(win, 20, 0.28, 30)
        elif min(pw, ph) > 110 and roll < 0.7:
            p.inset(win, 28, 0.12)
        # rivets along the edges
        q = 28.0
        gx, gy = np.mod(X, q) - q / 2, np.mod(Y, q) - q / 2
        p.h[ix] += 0.12 * (1 - smoothstep(2.5, 4.0, np.hypot(gx, gy))) * (np.abs(d - q / 2) < 5)
    return aged(p, 950, col(0.18, 0.175, 0.17), col(0.35, 0.34, 0.325), col(0.24, 0.155, 0.095), 0.5, 0.5, 0.7, 0.2, 1.3, 0.0, 7.0)


def set_bone():
    """Weathered bone: smooth swellings, fine cracks along the grain, pitted patches, soil in the hollows."""
    grain = afbm(8, 34, 4, 960)
    fiss = (1 - smoothstep(0.0, 0.03, np.abs(afbm(3, 9, 5, 961)))) * smoothstep(0.05, 0.4, fbm(5, 4, 962))
    f1, _, nid = worley(70, 963)
    pores = smoothstep(0.45, 0.2, f1) * (nid > 0.35) * smoothstep(0.05, 0.4, fbm(4, 4, 964))
    h = unit(0.1 * grain + 0.45 * fbm(4, 5, 965) - 0.35 * fiss - 0.3 * pores)
    c = lerp(col(0.30, 0.28, 0.235), col(0.56, 0.53, 0.46), np.clip(0.5 + 0.5 * fbm(4, 6, 966) + 0.1 * grain, 0, 1))
    dirt = np.clip(blur(np.maximum(fiss, pores * 0.8), 3) * 1.4 + 0.6 * smoothstep(0.45, 0.2, h), 0, 1)
    c = lerp(c, col(0.15, 0.13, 0.10), dirt * 0.75)
    out = finish(c, h, 0.85 + 0.08 * grain, 14.0, 2.5, 6)
    out["height"] = h
    return out


SETS = [
    ("grass", set_grass, 2.6, "black soil under the grass, matted dead and live blades"),
    ("moss", set_moss, 2.6, "dark cushions of moss, stones"),
    ("straw", set_straw, 2.6, "dead grass beaten flat"),
    ("mud", set_mud, 3.0, "wet black earth, stones, films of water"),
    ("sand", set_sand, 2.4, "grey river gravel in silt"),
    ("rock", set_rock, 8.0, "cold grey layered rock for steep slopes"),
    ("ash", set_ash, 4.0, "scorched earth and ash for craters"),
    ("relic", set_relic, 6.0, "engraved slabs of the ancients showing through the soil"),
    ("hull", set_hull, 7.0, "structures: black fused stone plates with circuitry"),
    ("alloy", set_alloy, 4.0, "structures: corroded machine metal"),
    ("bone", set_bone, 4.0, "giant bones"),
]


# Sets whose albedo alpha is the light of the engraving; in the others it is the height, which decides what lies
# on top where two sets meet.
GLOWING = ("hull", "alloy")


# ---------------------------------------------------------------------------------------------------------
# Water
# ---------------------------------------------------------------------------------------------------------

def wave_height(kmin, kmax, count, seed, sharp=0.6):
    """Sum of periodic waves with whole-number wave vectors (so it tiles), bent by a little noise and with
    sharpened crests. Amplitude falls with wavelength."""
    rng = np.random.RandomState(seed)
    u = np.arange(N)[None, :] / N
    v = np.arange(N)[:, None] / N
    warp = fbm(4, 3, seed + 5) * 0.03
    total = np.zeros((N, N))
    norm = 0.0
    for _ in range(count):
        k = rng.uniform(kmin, kmax)
        a = rng.uniform(0.0, 2 * math.pi)
        kx, ky = int(round(k * math.cos(a))), int(round(k * math.sin(a)))
        if kx == 0 and ky == 0:
            continue
        amp = 1.0 / math.hypot(kx, ky) ** 0.8
        ph = 2 * math.pi * (kx * (u + warp) + ky * (v + warp)) + rng.uniform(0, 2 * math.pi)
        s_ = np.sin(ph)
        crest = 1.0 - np.abs(s_)  # sharp trough, soft crest
        total += amp * ((1 - sharp) * s_ + sharp * (crest * 2 - 1))
        norm += amp
    return total / norm


def water_normal(kmin, kmax, count, seed, strength):
    h = wave_height(kmin, kmax, count, seed)
    return normal_map(h * 0.5 + 0.5, strength)


def water_foam():
    f1, f2, nid = worley(30, 801)
    bubbles = 1.0 - smoothstep(0.18, 0.42, f1)
    rim = 1.0 - smoothstep(0.0, 0.1, f2 - f1)
    cloud = 0.5 + 0.5 * fbm(7, 4, 802)
    streak = smoothstep(0.35, 0.8, cloud)
    lace = np.clip(0.55 * bubbles * (0.5 + 0.5 * nid) + 0.5 * rim * 0.6, 0, 1)
    foam = np.clip(streak * (0.35 + lace), 0, 1)
    foam = foam * (0.8 + 0.2 * fbm(100, 2, 803))
    return np.clip(foam, 0, 1)


# ---------------------------------------------------------------------------------------------------------
# Files
# ---------------------------------------------------------------------------------------------------------

def write_png(path, arr):
    """8 bit PNG (grey, RGB or RGBA) with the 'Sub' filter."""
    arr = np.asarray(arr)
    h, w = arr.shape[:2]
    ch = 1 if arr.ndim == 2 else arr.shape[2]
    rows = arr.reshape(h, w * ch).astype(np.uint8)
    filtered = rows.copy()
    filtered[:, ch:] = (rows[:, ch:].astype(np.int16) - rows[:, :-ch].astype(np.int16)).astype(np.uint8)
    raw = np.concatenate([np.ones((h, 1), np.uint8), filtered], axis=1).tobytes()

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, {1: 0, 3: 2, 4: 6}[ch], 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9))
    png += chunk(b"IEND", b"")
    with open(path, "wb") as fh:
        fh.write(png)


def to8(a):
    return np.round(np.clip(a, 0, 1) * 255).astype(np.uint8)


def seam_error(img):
    """(jump across the wrap-around edge, jump between neighbours inside the image), both horizontal and vertical,
    as mean absolute difference on a 0..1 scale. A seamless texture has the first about equal to the second."""
    a = np.asarray(img, float)
    if a.ndim == 3:
        a = a.mean(axis=2)
    across = 0.5 * (np.abs(a[:, 0] - a[:, -1]).mean() + np.abs(a[0, :] - a[-1, :]).mean())
    inside = 0.5 * (np.abs(a[:, N // 2] - a[:, N // 2 + 1]).mean() + np.abs(a[N // 2, :] - a[N // 2 + 1, :]).mean())
    return across, inside


def shaded_preview(albedo, normal, orm, tiles=3, down=2):
    """The set shaded with a low light from the upper left, tiled tiles x tiles and shrunk by `down`."""
    n = normal * 2.0 - 1.0
    light = np.array([-0.55, 0.45, 0.7])
    light /= np.linalg.norm(light)
    lam = np.clip((n * light).sum(axis=-1), 0.0, 1.0)
    lit = albedo ** 2.2 * (0.25 + 1.1 * lam[..., None]) * orm[..., 0:1]
    img = np.clip(lit, 0, 1) ** (1 / 2.2)
    img = img.reshape(N // down, down, N // down, down, 3).mean(axis=(1, 3))
    return np.tile(img, (tiles, tiles, 1))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = "mods/core/level/planet1/textures"
    preview = None
    only = None
    for i, a in enumerate(argv):
        if a == "--out":
            out = argv[i + 1]
        elif a == "--only":
            only = argv[i + 1].split(",")
        elif a == "--preview-dir":
            preview = argv[i + 1]
    os.makedirs(out, exist_ok=True)
    if preview:
        os.makedirs(preview, exist_ok=True)
    manifest = {
        "size": N,
        "convention": {
            "albedo": "sRGB colour; alpha: the height (0..1), for hull and alloy the glow of the engraving",
            "normal": "tangent space, OpenGL (+Y, green up the image; Godot's expected convention, no green flip); flat is (128,128,255)",
            "orm": "linear data: R = ambient occlusion, G = roughness, B = metallic",
        },
        "sets": {},
        "water": {},
    }
    print("[tex] %-14s %-14s %-14s" % ("file", "seam (across)", "inside (neighbours)"))
    for name, make, tile_m, note in SETS:
        if only and name not in only:  # keep the files, list the set
            manifest["sets"][name] = dict({k: "%s_%s.png" % (name, k) for k in ("albedo", "normal", "orm")}, tile_m=tile_m, note=note)
            continue
        maps = make()
        files = {}
        extra = maps["glow"] if "glow" in maps and name in GLOWING else maps.get("height")
        if extra is None:
            lum = maps["albedo"].mean(axis=-1)
            extra = unit(blur(lum, 2))
        # never 0: Godot's importer repaints the colour of fully transparent pixels
        maps["albedo"] = np.concatenate([maps["albedo"], np.clip(extra, 0.02, 1.0)[..., None]], -1)
        for key in ("albedo", "normal", "orm"):
            fname = "%s_%s.png" % (name, key)
            write_png(os.path.join(out, fname), to8(maps[key]))
            files[key] = fname
            across, inside = seam_error(to8(maps[key]) / 255.0)
            print("[tex] %-14s %.4f         %.4f" % (fname, across, inside))
        manifest["sets"][name] = dict(files, tile_m=tile_m, note=note)
        if preview:
            write_png(os.path.join(preview, "r4_%s.png" % name),
                      to8(shaded_preview(maps["albedo"][..., :3], maps["normal"], maps["orm"])))
    for key, periods, seed, strength, tile_m, note in (
            ("normal_large", (2, 9, 44), 811, 60.0, 24.0, "broad slow swell, for the first water normal scroll"),
            ("normal_small", (10, 48, 160), 821, 60.0, 5.0, "fine ripples, for the second scroll")):
        fname = "water_%s.png" % key
        manifest["water"][key] = {"file": fname, "tile_m": tile_m, "note": note}
        if only and "water" not in only:
            continue
        nm = water_normal(*periods, seed, strength)
        write_png(os.path.join(out, fname), to8(nm))
        across, inside = seam_error(to8(nm) / 255.0)
        print("[tex] %-14s %.4f         %.4f" % (fname, across, inside))
        if preview:
            lit = np.clip(((nm * 2 - 1) * np.array([-0.4, 0.5, 0.77])).sum(axis=-1), 0, 1)
            sky = np.stack([0.16 + 0.6 * lit * 0.5, 0.2 + 0.6 * lit * 0.5, 0.26 + 0.6 * lit * 0.55], axis=-1)
            sky = sky.reshape(N // 2, 2, N // 2, 2, 3).mean(axis=(1, 3))
            write_png(os.path.join(preview, "r4_water_%s.png" % key), to8(np.tile(sky, (3, 3, 1))))
    manifest["water"]["foam"] = {"file": "water_foam.png", "tile_m": 6.0,
                                 "note": "grey foam mask (all channels equal), white = foam"}
    if not only or "water" in only:
        foam = water_foam()
        write_png(os.path.join(out, "water_foam.png"), to8(foam))
        across, inside = seam_error(to8(foam) / 255.0)
        print("[tex] %-14s %.4f         %.4f" % ("water_foam.png", across, inside))
        if preview:
            f = foam.reshape(N // 2, 2, N // 2, 2).mean(axis=(1, 3))
            write_png(os.path.join(preview, "r4_water_foam.png"), to8(np.tile(f, (3, 3))))
    with open(os.path.join(out, "textures.json"), "w") as fh:
        json.dump(manifest, fh, indent=2)
        fh.write("\n")
    print("[tex] %d sets + water -> %s" % (len(SETS), out))


if __name__ == "__main__":
    main()
