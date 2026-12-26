"""The sign of being held by roots (the effect `roots_held`): three hooked roots out of the ground, chipped and dark-rimmed
like the other signs: mods/core/icons/effect_roots_held.png, 256 x 256.

    blender --background --factory-startup --python tools/blender/roots_sign.py

Every part is rendered alone and laid over the ones behind it, so each keeps a rim of its own.
"""
import os
import tempfile

import bmesh
import bpy
import numpy as np
from mathutils import Vector

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "mods", "core", "icons",
                   "effect_roots_held.png")
SIDE = 256
OVER = 4  # rendered this many times larger, then shrunk
RIM = 5  # pixels of the finished sign
RIM_COLOR = (0.13, 0.08, 0.05)
BARK = ((0.34, 0.21, 0.12), (0.82, 0.62, 0.37))  # in shadow, in light (sRGB)
PALE_BARK = ((0.42, 0.29, 0.15), (0.92, 0.75, 0.46))
LEAF = ((0.24, 0.38, 0.11), (0.66, 0.82, 0.32))
LIGHT = Vector((-0.55, 0.6, 0.6)).normalized()
SHADES = 6


def linear(c):
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c)


def materials(name, ramp):
    out = []
    for i in range(SHADES):
        t = i / (SHADES - 1)
        mat = bpy.data.materials.new("%s%d" % (name, i))
        mat.use_nodes = True
        nodes = mat.node_tree.nodes
        nodes.clear()
        glow = nodes.new("ShaderNodeEmission")
        glow.inputs["Color"].default_value = (*linear([a + (b - a) * t for a, b in zip(*ramp)]), 1.0)
        mat.node_tree.links.new(glow.outputs[0], nodes.new("ShaderNodeOutputMaterial").inputs["Surface"])
        out.append(mat)
    return out


def finish(name, bm, mats):
    """A flat-shaded object, each face in the shade its turn to the light gives it."""
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.normal_update()
    for f in bm.faces:
        lit = max(0.0, min(1.0, 0.15 + 0.95 * f.normal.dot(LIGHT)))
        f.material_index = round(lit * (SHADES - 1))
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for mat in mats:
        mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def root(name, path, thick, mats, sides=5):
    """A chipped, tapering root along `path` (x right, y up, z to the eye), `thick` wide at its foot."""
    pts = [Vector(p) for p in path]
    bm = bmesh.new()
    rings = []
    for i, p in enumerate(pts):
        along = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        across = along.cross(Vector((0, 0, 1))).normalized()
        up = across.cross(along).normalized()
        r = thick * (1.0 - 0.86 * (i / (len(pts) - 1)) ** 1.3) * (1.12 if i % 2 else 0.94)  # knotty
        turn = 0.45 * i
        rings.append([bm.verts.new(p + (across * np.cos(turn + k * 6.2832 / sides)
                                        + up * np.sin(turn + k * 6.2832 / sides)) * r) for k in range(sides)])
    for a, b in zip(rings, rings[1:]):
        for k in range(sides):
            bm.faces.new((a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[-1])
    return finish(name, bm, mats)


def leaf(name, base, tip, width, mats):
    base, tip = Vector(base), Vector(tip)
    across = (tip - base).cross(Vector((0, 0, 1))).normalized() * width
    mid = base.lerp(tip, 0.45)
    bm = bmesh.new()
    a, b, c, d = (bm.verts.new(v) for v in (base, mid + across, tip, mid - across))
    spine = bm.verts.new(mid + Vector((0, 0, width * 0.7)))
    for f in ((a, b, spine), (b, c, spine), (c, d, spine), (d, a, spine), (a, d, c, b)):
        bm.faces.new(f)
    return finish(name, bm, mats)


def rimmed(shot):
    """The part with its dark rim, as premultiplied colour and cover."""
    alpha = shot[:, :, 3]
    reach = RIM * OVER
    grown = alpha.copy()
    for dy in range(-reach, reach + 1):
        half = int((reach * reach - dy * dy) ** 0.5)
        row = np.roll(alpha, dy, axis=0)
        for dx in range(-half, half + 1, 2):
            np.maximum(grown, np.roll(row, dx, axis=1), out=grown)
    rim = np.array(RIM_COLOR, dtype=np.float32)
    color = shot[:, :, :3] * alpha[:, :, None] + rim * (grown - alpha)[:, :, None]
    return color, grown


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = scene.render.resolution_y = SIDE * OVER
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "Standard"
    scene.render.dither_intensity = 0.0
    camera = bpy.data.cameras.new("eye")
    camera.type = "ORTHO"
    camera.ortho_scale = 2.0
    eye = bpy.data.objects.new("eye", camera)
    eye.location = (0.0, 0.0, 5.0)
    scene.collection.objects.link(eye)
    scene.camera = eye

    bark, pale, green = materials("bark", BARK), materials("pale", PALE_BARK), materials("leaf", LEAF)
    # Back to front.
    parts = [
        root("middle", [(0.02, -0.68, 0), (-0.14, -0.4, 0), (-0.08, -0.08, 0.02), (0.1, 0.14, 0), (0.18, 0.4, 0.02),
                        (0.05, 0.54, 0), (-0.12, 0.48, 0)], 0.19, bark),
        root("left", [(-0.4, -0.68, 0), (-0.62, -0.36, 0.02), (-0.68, 0.04, 0), (-0.66, 0.4, 0.02),
                      (-0.52, 0.72, 0), (-0.3, 0.84, 0.02), (-0.16, 0.7, 0)], 0.23, pale),
        root("right", [(0.42, -0.68, 0), (0.62, -0.4, 0.02), (0.7, -0.04, 0), (0.7, 0.3, 0.02), (0.56, 0.58, 0),
                       (0.36, 0.64, 0.02), (0.28, 0.46, 0)], 0.22, pale),
        leaf("left_leaf", (-0.7, 0.1, 0.2), (-0.93, 0.42, 0.2), 0.15, green),
        leaf("right_leaf", (0.7, -0.08, 0.2), (0.94, 0.2, 0.2), 0.14, green),
        root("ground_left", [(0.1, -0.7, 0), (-0.22, -0.68, 0.04), (-0.5, -0.76, 0), (-0.72, -0.72, 0.04),
                             (-0.9, -0.82, 0)], 0.21, bark, sides=6),
        root("ground_right", [(-0.04, -0.72, 0), (0.28, -0.7, 0.04), (0.54, -0.79, 0), (0.74, -0.74, 0.04),
                              (0.9, -0.83, 0)], 0.19, bark, sides=6),
    ]

    color = np.zeros((SIDE * OVER, SIDE * OVER, 3), dtype=np.float32)
    cover = np.zeros((SIDE * OVER, SIDE * OVER), dtype=np.float32)
    with tempfile.TemporaryDirectory() as tmp:
        for shown in parts:
            for part in parts:
                part.hide_render = part != shown
            scene.render.filepath = os.path.join(tmp, shown.name + ".png")
            bpy.ops.render.render(write_still=True)
            image = bpy.data.images.load(scene.render.filepath)
            image.colorspace_settings.name = "sRGB"
            shot = np.empty(len(image.pixels), dtype=np.float32)
            image.pixels.foreach_get(shot)
            top, grown = rimmed(shot.reshape(SIDE * OVER, SIDE * OVER, 4))
            color = top + color * (1.0 - grown)[:, :, None]
            cover = grown + cover * (1.0 - grown)

    def shrunk(a):
        return a.reshape(SIDE, OVER, SIDE, OVER, -1).mean(axis=(1, 3))

    color, cover = shrunk(color), shrunk(cover)
    out = bpy.data.images.new("sign", SIDE, SIDE, alpha=True)
    rgba = np.concatenate([color / np.maximum(cover, 1e-5), cover], axis=2).astype(np.float32)
    out.pixels.foreach_set(rgba.ravel())
    out.filepath_raw = os.path.abspath(OUT)
    out.file_format = "PNG"
    out.save()
    print("[sign]", os.path.abspath(OUT))


main()
