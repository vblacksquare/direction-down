"""Makes a structure of the game out of a model grown from its concept (image-to-3D):

    Blender --background --factory-startup --python tools/blender/fit_structure.py -- --in raw.glb --name altar_blood
        [--out mods/core/models] [--turn 90] [--faces 22000] [--sign file.glb|none] [--preview look.png]

It is turned to face +Y, scaled to metres, sunk into the ground, rid of floating crumbs, thinned out, and its picture
is read into what the game's stone shader needs (vessel.gdshader): the surfaces "body", "plate", "neon" (and others, see FITS) and the
vertex colours, red = 1 - edge, green = occlusion. The picture itself is thrown away: the colours are the game's. The
sign over the structure that is there now (the node "emblem") is carried over to the new one. The .glb this writes is
the source of the structure from then on; the grown model is not kept in the repository.

What differs from one structure to the next is in FITS. --preview draws what came out, from four sides beside a hero's
height, to see that --turn is right. The last lines printed are what to put into mods/core (body_size, colours).
"""
import importlib.util
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("build_models", os.path.join(HERE, "build_models.py"))
bm = importlib.util.module_from_spec(spec)
spec.loader.exec_module(bm)

# What of the picture becomes another surface than "body": by its colours (rows of r, g, b, 0..1, as painted).
def red(c):
    return (c[:, 0] > 1.4 * c[:, 1]) & (c[:, 0] > 1.3 * c[:, 2]) & (c[:, 0] > 0.13)


def flame(c):  # the lit bell: warm and bright
    return (c[:, 0] > 0.66) & (c[:, 0] > 1.45 * c[:, 2]) & (c[:, 1] > 0.45)


def bronze(c):
    return (c[:, 0] > 1.18 * c[:, 2]) & (c[:, 0] > 1.04 * c[:, 1]) & (c[:, 0] > 0.3)


def violet(c):
    return (c[:, 2] > 1.12 * c[:, 1]) & (c[:, 0] > 1.04 * c[:, 1]) & (c[:, 2] > 0.3)


def candle(c):  # turquoise light and the flames in it
    return (c[:, 1] > 1.3 * c[:, 0]) & (c[:, 1] > 0.36) & (c[:, 2] > 0.3)


def linen(c):  # the wrapped ones in their niches
    return (c[:, 0] > 1.08 * c[:, 2]) & (c[:, 0] >= c[:, 1]) & (c[:, 0] > 0.38)


def glass(c):
    return (c[:, 1] > 1.07 * c[:, 0]) & (c[:, 1] >= 0.99 * c[:, 2]) & (c[:, 1] > 0.45)


def pale(c):  # the light half of the ring, the pages of the book
    return (c[:, 0] > 0.5) & (c[:, 0] >= c[:, 2])


# turn: degrees about the vertical that make it face +Y. size: the most it is wide and tall, metres as modelled (the game
# shows it at a third: STRUCTURE_SCALE), or scale: metres per unit of the grown model. sink: metres under the ground.
# paint: surface and which colours of the picture go to it, the first that fits. crumbs: loose bits with less than this
# share of the triangles are dropped. colors: what to give the map object in mods/core. A surface other than "body",
# "plate" and "neon" (the glass of the ring, which half a model of light would drown in) is coloured by its "paints".
STONE, DARK = (0.45, 0.45, 0.43), (0.5, 0.49, 0.46)
FITS = {
    "altar_blood": {"turn": 90.0, "scale": 8.0, "sink": 0.36, "drape": True, "paint": [("neon", red)],
                    "colors": {"glow": (0.36, 0.012, 0.012), "color": STONE, "trim": DARK}},
    "altar_chance": {"turn": 90.0, "size": (5.0, 8.0), "sink": 0.3, "faces": 30000, "crumbs": 0.0005,
                     "paint": [("neon", flame), ("plate", bronze)],
                     "colors": {"glow": (1.0, 0.68, 0.1), "color": STONE, "trim": (0.62, 0.45, 0.2)}},
    "altar_challenge": {"turn": 90.0, "size": (6.0, 7.5), "sink": 0.36, "crumbs": 0.002, "paint": [("neon", violet)],
                        "colors": {"glow": (0.62, 0.3, 1.0), "color": STONE, "trim": DARK}},
    "terminal": {"turn": 90.0, "size": (6.5, 6.0), "sink": 0.36, "crumbs": 0.002,
                 "paint": [("neon", candle), ("plate", linen)],
                 "colors": {"glow": (0.06, 0.9, 0.72), "color": STONE, "trim": (0.62, 0.52, 0.34)}},
    "exchanger": {"turn": 90.0, "size": (6.0, 6.5), "sink": 0.36, "crumbs": 0.002,
                  "paint": [("glass", glass), ("plate", pale)],
                  "colors": {"glow": (0.45, 1.0, 0.16), "color": (0.3, 0.31, 0.32), "trim": (0.75, 0.72, 0.64),
                             "paints": {"glass": (0.42, 0.66, 0.52)}}},
    "record_stone": {"turn": 90.0, "size": (7.0, 6.5), "sink": 0.36, "crumbs": 0.002, "paint": [("plate", pale)],
                     "colors": {"glow": (0.92, 0.95, 1.0), "color": (0.45, 0.445, 0.42), "trim": (0.72, 0.68, 0.56)}},
}

# How far under the ground it goes on, metres.
DEEP = 0.9


def load(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    obj = next(o for o in bpy.data.objects if o.type == "MESH")
    obj.data.transform(obj.matrix_world)
    obj.matrix_world = Matrix.Identity(4)
    obj.parent = None
    return obj


def decrumb(obj, share):
    """Drops what floats loose: connected parts with less than `share` of the triangles."""
    work = bmesh.new()
    work.from_mesh(obj.data)
    bmesh.ops.remove_doubles(work, verts=work.verts, dist=1e-5)
    seen, parts = set(), []
    for face in work.faces:
        if face in seen:
            continue
        seen.add(face)
        part, todo = [], [face]
        while todo:
            f = todo.pop()
            part.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g not in seen:
                        seen.add(g)
                        todo.append(g)
        parts.append(part)
    loose = [f for part in parts if len(part) < share * len(work.faces) for f in part]
    if loose:
        bmesh.ops.delete(work, geom=loose, context="FACES")
        work.to_mesh(obj.data)
        print("[models] dropped %d loose triangles" % len(loose))
    work.free()


def picture(obj):
    """The grown picture read at every face: its colours as painted, one per polygon."""
    img = next(i for i in bpy.data.images if i.size[0] > 0)
    w, h = img.size
    px = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)[..., :3]
    mesh = obj.data
    uv = np.empty(len(mesh.loops) * 2, np.float32)
    mesh.uv_layers[0].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    start = np.array([p.loop_start for p in mesh.polygons])
    mid = (uv[start] + uv[start + 1] + uv[start + 2]) / 3.0
    return px[np.clip((mid[:, 1] * h).astype(int), 0, h - 1), np.clip((mid[:, 0] * w).astype(int), 0, w - 1)]


def drape(tree):
    """A cloth of stone round the hips of a kneeling figure, hanging to the ground behind it. Units of the grown model."""
    axis = Vector((0.0, -0.2, 0.0))
    top, low, rows, cols, side = -0.035, -0.47, 34, 96, math.radians(112)
    angles = [side * (2.0 * k / (cols - 1) - 1.0) for k in range(cols)]
    far = np.zeros((rows, cols))
    for r in range(rows):
        z = top + (low - top) * r / (rows - 1)
        for k, a in enumerate(angles):
            out = Vector((math.sin(a), -math.cos(a), 0.0))
            hit = tree.ray_cast(axis + Vector((0, 0, z)) + out * 0.6, -out, 0.6)
            far[r, k] = 0.6 - hit[3] if hit[0] else 0.0
    # Cloth spans what is hollow and falls straight from what stands out most.
    span = 9
    wide = np.pad(far, ((0, 0), (span, span)), mode="edge")
    far = np.max([wide[:, s:s + cols] for s in range(2 * span + 1)], axis=0)
    for r in range(1, rows):
        far[r] = np.maximum(far[r], far[r - 1] + 0.0012)
    kernel = np.exp(-0.5 * (np.arange(-12, 13) / 5.0) ** 2)
    kernel /= kernel.sum()
    far = np.array([np.convolve(np.pad(row, 12, mode="edge"), kernel, mode="valid") for row in far])
    far = np.array([np.convolve(np.pad(col, 4, mode="edge"), np.ones(9) / 9, mode="valid") for col in far.T]).T
    mesh, grid = bmesh.new(), []
    for r in range(rows):
        t, row = r / (rows - 1), []
        z = top + (low - top) * t
        for k, a in enumerate(angles):
            fold = 0.5 + 0.5 * math.sin(a * 15.0 + 1.8 * math.sin(a * 3.0 + 0.7) + 1.1 * noise.noise(Vector((a * 2, z * 4, 0))))
            rad = far[r, k] + 0.012 + (0.012 + 0.055 * t) * fold ** 0.7 - 0.012 * t
            rad *= 1.0 - 0.22 * bm._smoothstep(0.86, 1.0, abs(a) / side)  # its edges go in under the arms
            brim = 0.012 * math.sin(a * 5.0 + 1.0) * (1.0 - t)
            row.append(mesh.verts.new(axis + Vector((math.sin(a) * rad, -math.cos(a) * rad, z + brim))))
        grid.append(row)
    for r in range(rows - 1):
        for k in range(cols - 1):
            mesh.faces.new((grid[r][k], grid[r + 1][k], grid[r + 1][k + 1], grid[r][k + 1]))
    data = bpy.data.meshes.new("drape")
    mesh.to_mesh(data)
    obj = bpy.data.objects.new("drape", data)
    bpy.context.scene.collection.objects.link(obj)
    thick = obj.modifiers.new("thick", "SOLIDIFY")
    thick.thickness, thick.offset = 0.022, -1.0
    return obj


def apply(obj):
    for o in bpy.context.scene.objects:
        o.select_set(o is obj)
    bpy.context.view_layer.objects.active = obj
    for m in list(obj.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)


def thin(obj, faces):
    mesh = obj.data
    if len(mesh.polygons) > faces:
        m = obj.modifiers.new("thin", "DECIMATE")
        m.ratio = faces / len(mesh.polygons)
        apply(obj)


def settle(mesh, marked):
    """Gives each face its surface (marked: a number for each, 0 is the body), without lone faces and holes: thrice,
    what most neighbours say."""
    links = {}
    for p in mesh.polygons:
        for key in p.edge_keys:
            links.setdefault(key, []).append(p.index)
    for _ in range(3):
        votes = [[marked[q] for key in p.edge_keys for q in links[key] if q != p.index] for p in mesh.polygons]
        marked = [next((k for k in v if k and v.count(k) >= 2), 0) if v else m for m, v in zip(marked, votes)]
    for p, m in zip(mesh.polygons, marked):
        p.material_index = int(m)


def take_sign(path, top):
    """The sign of the model that is there now, put over the new one's top; None where there is none."""
    before = set(bpy.data.objects)
    if not path or path == "none" or not os.path.exists(path):
        return None
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    sign = next((o for o in new if o.name.split(".")[0] == "emblem"), None)
    if sign:
        sign.parent = None
        for slot in sign.material_slots:  # one material of each name: the game tells surfaces by it
            name = slot.material.name.split(".")[0]
            slot.material = bpy.data.materials.get(name) or slot.material
            slot.material.name = name
        sign.location = (0.0, 0.0, top + 0.35 - min(v.co.z for v in sign.data.vertices) * sign.scale.z)
    for o in new:
        if o is not sign:
            bpy.data.objects.remove(o)
    return sign


def preview(obj, sign, colors, path):
    """What came out, from the front (+Y), three quarters, the side and behind, each beside a hero's height."""
    scene = bpy.context.scene
    tint = {"body": colors["color"], "plate": colors["trim"], "neon": colors["glow"], **colors.get("paints", {})}
    width = max(obj.dimensions.x, obj.dimensions.y) + 3.0
    shown = []
    for part in [o for o in (obj, sign) if o]:
        mesh = part.data
        old = mesh.color_attributes.get(bm.COLOR_LAYER)
        shade = [old.data[i].color[1] if old else 1.0 for i in range(len(mesh.loops))]
        paint = mesh.color_attributes.new("shown", "FLOAT_COLOR", "CORNER")
        for p in mesh.polygons:
            name = part.material_slots[p.material_index].material.name.split(".")[0]
            for i in p.loop_indices:
                k = 1.0 if name == "neon" else 0.35 + 0.65 * shade[i]
                paint.data[i].color = tuple(min(1.0, v * k) for v in tint.get(name, colors["color"])) + (1.0,)
        mesh.color_attributes.active_color = paint
        mesh.color_attributes.render_color_index = list(mesh.color_attributes).index(paint)
    for n, turn in enumerate((0.0, -40.0, -90.0, 180.0)):
        place = Matrix.Translation((-n * width, 0, 0)) @ Matrix.Rotation(math.radians(turn), 4, "Z")
        for part in [o for o in (obj, sign) if o]:
            twin = part.copy()
            scene.collection.objects.link(twin)
            twin.matrix_world = place @ part.matrix_world
            shown.append(twin)
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-n * width - width * 0.42, obj.dimensions.y * 0.5, 2.55))
        hero = bpy.context.object  # 1.7 m in the game
        hero.scale = (0.9, 0.5, 5.1)
    bpy.data.objects.remove(obj)
    if sign:
        bpy.data.objects.remove(sign)
    cam = bpy.data.cameras.new("cam")
    cam.type, cam.ortho_scale = "ORTHO", width * 4.1
    eye = bpy.data.objects.new("cam", cam)
    scene.collection.objects.link(eye)
    tilt = math.radians(12)  # looking down a little, so that the ground hides what is in it
    eye.location = Vector((-1.5 * width, 0.0, 3.6)) + 100.0 * Vector((0.0, math.cos(tilt), math.sin(tilt)))
    eye.rotation_euler = (math.radians(90) - tilt, 0, math.radians(180))
    bpy.ops.mesh.primitive_plane_add(size=1.0, location=(-1.5 * width, 0.0, 0.0))
    ground = bpy.context.object
    ground.scale = (width * 4.4, width * 5.0, 1.0)
    soil = ground.data.color_attributes.new("shown", "FLOAT_COLOR", "CORNER")
    for c in soil.data:
        c.color = (0.16, 0.17, 0.15, 1.0)
    scene.camera = eye
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light, scene.display.shading.color_type = "STUDIO", "VERTEX"
    scene.world = bpy.data.worlds.new("sky")
    scene.world.color = (0.36, 0.42, 0.48)
    scene.render.resolution_x, scene.render.resolution_y = 1600, max(400, int(1600 * 12.0 / (width * 4.1)))
    scene.view_settings.view_transform = "Standard"
    scene.render.filepath = os.path.abspath(path)
    bpy.ops.render.render(write_still=True)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    opt = dict(zip(argv[::2], argv[1::2]))
    name, fit = opt["--name"], FITS[opt["--name"]]
    obj = load(opt["--in"])
    obj.data.transform(Matrix.Rotation(math.radians(float(opt.get("--turn", fit["turn"]))), 4, "Z"))
    faces = int(opt.get("--faces", fit.get("faces", 22000)))
    if fit.get("crumbs"):
        decrumb(obj, fit["crumbs"])
    seen = picture(obj)
    surfaces = ["body"] + [surface for surface, _ in fit["paint"]]
    kind = np.zeros(len(seen), np.int32)
    for n, (_, rule) in enumerate(fit["paint"], 1):
        kind[(kind == 0) & rule(seen)] = n
    light = seen.mean(axis=1)
    light = light / np.median(light[kind == 0])
    source = BVHTree.FromPolygons([v.co.copy() for v in obj.data.vertices], [tuple(p.vertices) for p in obj.data.polygons])
    floor = min(v.co.z for v in obj.data.vertices)
    weld = bmesh.new()
    weld.from_mesh(obj.data)
    bmesh.ops.remove_doubles(weld, verts=weld.verts, dist=1e-5)
    weld.to_mesh(obj.data)
    thin(obj, faces)
    parts = [obj]
    if fit.get("drape"):
        cloth = drape(source)
        apply(cloth)
        thin(cloth, 4200)
        parts.append(cloth)
    # What of it is blood, light or bronze: by the picture on the grown surface under every face.
    for part in parts:
        mesh = part.data
        mesh.materials.clear()
        for surface in surfaces:
            mesh.materials.append(bpy.data.materials.get(surface) or bpy.data.materials.new(surface))
        if part is obj:
            settle(mesh, [int(kind[source.find_nearest(p.center)[2]]) for p in mesh.polygons])
    lit = [light[source.find_nearest(v.co)[2]] for v in obj.data.vertices]  # the painter's cracks and worn planes
    lit += [1.0] * sum(len(part.data.vertices) for part in parts[1:])
    for o in bpy.context.scene.objects:
        o.select_set(o in parts)
    bpy.context.view_layer.objects.active = obj
    if len(parts) > 1:
        bpy.ops.object.join()
    mesh = obj.data
    scale = fit.get("scale")
    if not scale:
        wide, tall = fit["size"]
        span = [max(v.co[i] for v in mesh.vertices) - min(v.co[i] for v in mesh.vertices) for i in range(3)]
        scale = min(wide / max(span[0], span[1]), (tall + fit["sink"]) / span[2])
    mesh.transform(Matrix.Scale(scale, 4) @ Matrix.Translation((0, 0, -floor - fit["sink"] / scale)))
    for v in mesh.vertices:  # what is in the ground goes on down, for the low side of a slope
        if v.co.z < 0.0:
            v.co.z -= DEEP * min(1.0, -v.co.z / 0.2)
    while mesh.uv_layers:
        mesh.uv_layers.remove(mesh.uv_layers[0])
    for a in list(mesh.color_attributes):
        mesh.color_attributes.remove(a)

    # Edges are what bulges, hollows are what the surface round about closes in.
    work = bmesh.new()
    work.from_mesh(mesh)
    work.normal_update()
    bulge = np.zeros(len(work.verts))
    for v in work.verts:
        if v.link_edges:
            bulge[v.index] = np.mean([(v.co - e.other_vert(v).co).normalized().dot(v.normal) for e in v.link_edges])
    tree = BVHTree.FromBMesh(work)
    rays = [Vector(d).normalized() for d in ((0, 0, 1), (1, 0, .6), (-1, 0, .6), (0, 1, .6), (0, -1, .6), (.7, .7, .25), (-.7, .7, .25), (.7, -.7, .25), (-.7, -.7, .25))]
    shut = np.zeros(len(work.verts))
    for v in work.verts:
        turn = Vector((0, 0, 1)).rotation_difference(v.normal)
        hits = 0.0
        for d in rays:
            hit = tree.ray_cast(v.co + v.normal * 0.02, turn @ d, 1.1)
            if hit[0]:
                hits += 1.0 - hit[3] / 1.1
        shut[v.index] = hits / len(rays)
    layer = mesh.color_attributes.new(bm.COLOR_LAYER, "BYTE_COLOR", "CORNER")
    for loop in mesh.loops:
        n = loop.vertex_index
        edge = max(bm._smoothstep(0.1, 0.34, bulge[n]), 0.7 * bm._smoothstep(1.2, 1.9, lit[n]))
        hollow = max(min(1.0, 1.5 * shut[n]), 0.85 * (1.0 - bm._smoothstep(0.35, 0.75, lit[n])))
        layer.data[loop.index].color = (1.0 - edge, 1.0 - hollow, 1.0, 1.0)
    mesh.color_attributes.active_color = layer
    for p in mesh.polygons:
        p.use_smooth = True
    mesh.set_sharp_from_angle(angle=math.radians(38.0))
    obj.name = mesh.name = name
    sign = take_sign(opt.get("--sign", os.path.join(HERE, "..", "..", "mods", "core", "models", name + ".glb")),
                     max(v.co.z for v in mesh.vertices))
    path = os.path.join(opt.get("--out", "mods/core/models"), name + ".glb")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    for o in bpy.context.scene.objects:
        o.select_set(o is obj or o is sign)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_normals=True, export_texcoords=False,
                              export_animations=False, **bm._vertex_color_args())
    size = [max(v.co[i] for v in mesh.vertices) - min(v.co[i] for v in mesh.vertices) for i in range(3)]
    of = {surface: sum(p.material_index == n for p in mesh.polygons) for n, surface in enumerate(surfaces)}
    top = max(v.co.z for v in mesh.vertices)
    print("[models] %s: %d triangles (%s)%s, %.1f x %.1f m, top %.1f, from %.1f to %.1f -> %s" % (
        name, len(mesh.polygons), ", ".join("%s %d" % (k, v) for k, v in of.items() if k != "body") or "stone only",
        " and its sign" if sign else "", size[0], size[1], top,
        min(v.co.y for v in mesh.vertices), max(v.co.y for v in mesh.vertices), path))
    # The solid box: what a hero walks into, so what is between the ground and a hero's head (the game's third).
    low = np.array([v.co for v in mesh.vertices if 0.0 < v.co.z < 5.5])
    box = 2.0 * np.percentile(np.abs(low[:, :2]), 97, axis=0)
    colors = ['"%s": Color%s' % (k, v) for k, v in fit["colors"].items() if k != "paints"]
    if "paints" in fit["colors"]:
        colors.append('"paints": {%s}' % ", ".join('"%s": Color%s' % p for p in fit["colors"]["paints"].items()))
    print('[models] mods/core: "body_size": Vector3(%.1f, %.1f, %.1f), %s' % (box[0], min(top, 8.0), box[1], ", ".join(colors)))
    if "--preview" in opt:
        preview(obj, sign, fit["colors"], opt["--preview"])


if __name__ == "__main__":
    main()
