"""Makes a structure of the game out of a model grown from its concept (image-to-3D):

    Blender --background --factory-startup --python tools/blender/fit_structure.py -- --in raw.glb --name altar_blood
        [--out mods/core/models] [--faces 22000]

It is turned to face +Y, scaled to metres, sunk into the ground, thinned out, and its picture is read into what the
game's stone shader needs (vessel.gdshader): the surfaces "body" and "neon" and the vertex colours, red = 1 - edge,
green = occlusion. The picture itself is thrown away: the colours are the game's. The .glb this writes is the source
of the structure from then on; the grown model is not kept in the repository.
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

# turn: degrees about the vertical that make it face +Y; scale: metres per unit; sink: units of it under the ground.
FITS = {
    "altar_blood": {"turn": 90.0, "scale": 8.0, "sink": 0.045, "drape": True},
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


def picture(obj):
    """The grown picture read at every face: linear colours, one per polygon."""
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
    """Gives the marked faces the second surface, without lone faces and holes: thrice, what most neighbours say."""
    links = {}
    for p in mesh.polygons:
        for key in p.edge_keys:
            links.setdefault(key, []).append(p.index)
    for _ in range(3):
        votes = [[marked[q] for key in p.edge_keys for q in links[key] if q != p.index] for p in mesh.polygons]
        marked = [sum(v) >= 2 if v else m for m, v in zip(marked, votes)]
    for p, m in zip(mesh.polygons, marked):
        p.material_index = int(m)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    opt = dict(zip(argv[::2], argv[1::2]))
    name, fit = opt["--name"], FITS[opt["--name"]]
    faces = int(opt.get("--faces", "22000"))
    obj = load(opt["--in"])
    obj.data.transform(Matrix.Rotation(math.radians(fit["turn"]), 4, "Z"))
    seen = picture(obj)
    red = (seen[:, 0] > 1.4 * seen[:, 1]) & (seen[:, 0] > 1.3 * seen[:, 2]) & (seen[:, 0] > 0.13)
    light = seen.mean(axis=1)
    light = light / np.median(light[~red])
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
    # What of it is blood, light or water: by the picture on the grown surface under every face.
    for part in parts:
        mesh = part.data
        mesh.materials.clear()
        for surface in ("body", "neon"):
            mesh.materials.append(bpy.data.materials.get(surface) or bpy.data.materials.new(surface))
        if part is obj:
            settle(mesh, [bool(red[source.find_nearest(p.center)[2]]) for p in mesh.polygons])
    lit = [light[source.find_nearest(v.co)[2]] for v in obj.data.vertices]  # the painter's cracks and worn planes
    lit += [1.0] * sum(len(part.data.vertices) for part in parts[1:])
    for o in bpy.context.scene.objects:
        o.select_set(o in parts)
    bpy.context.view_layer.objects.active = obj
    if len(parts) > 1:
        bpy.ops.object.join()
    mesh = obj.data
    mesh.transform(Matrix.Scale(fit["scale"], 4) @ Matrix.Translation((0, 0, -floor - fit["sink"])))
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
    path = os.path.join(opt.get("--out", "mods/core/models"), name + ".glb")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    for o in bpy.context.scene.objects:
        o.select_set(o is obj)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_normals=True, export_texcoords=False,
                              export_animations=False, **bm._vertex_color_args())
    size = [max(v.co[i] for v in mesh.vertices) - min(v.co[i] for v in mesh.vertices) for i in range(3)]
    print("[models] %s: %d triangles (%d of light), %.1f x %.1f m, top %.1f, from %.1f to %.1f -> %s" % (
        name, len(mesh.polygons), sum(p.material_index for p in mesh.polygons), size[0], size[1], max(v.co.z for v in mesh.vertices),
        min(v.co.y for v in mesh.vertices), max(v.co.y for v in mesh.vertices), path))


if __name__ == "__main__":
    main()
