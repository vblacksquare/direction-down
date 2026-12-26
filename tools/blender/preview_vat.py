"""Renders an animated model the way the game draws it: its rest .glb moved by the frames of its .vat (vat.py),
cel shaded under the first planet's cold light, with the ink outline. What these pictures show is what the game plays.

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/preview_vat.py -- --model mods/core/models/treant --out /tmp/treant

`--what turn,views,strips` (the default) or a part of it, plus `video`:
  turn    the model from six sides, and the same as black silhouettes;
  views   from a player's height at 5, 15 and 40 m, a hero beside it for scale;
  close   a close look from the front and off it (`--at` height of the middle, `--width` of the picture);
  row     the model in one row with the hero and others of the game, `--height` its height there, `--with` the others with
          theirs: spider:0.7,golem:2.4 (a pose of one's own: coast_grabber:1.95:attack:0.8), `--angle` degrees off the front;
  strips  every clip as a row of frames (`--clips idle,walk` for some, `--frames 8` per row, `--side` and `--elev` in degrees
          from the front, `--times 0,0.5,0.95` for moments of one's own);
  video   every clip played at its real speed, one after another, in one .mp4.
`--pose clip:seconds` picks the pose of turn, views and row (default the first frame of idle). `--width` metres of one
figure's place in turn (9) and strips (9.5): 3 or so for an enemy of a man's size.
"""

import gzip
import json
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
opts = dict(zip(argv[::2], argv[1::2]))
MODEL = opts.get("--model", "mods/core/models/treant")
OUT = opts.get("--out", "/tmp/preview_vat")
WHAT = opts.get("--what", "turn,views,strips").split(",")
FRAMES = int(opts.get("--frames", "8"))
SIDE = float(opts.get("--side", "40"))
ELEV = float(opts.get("--elev", "9"))
HERO = "mods/core/models/player.glb"

# The first planet's air (src/shared/level_atmosphere.gd), linear.
SUN = (0.571 * 1.6, 0.708 * 1.6, 1.0 * 1.6)
SKY_AMBIENT = (0.27, 0.38, 0.56)
GROUND_AMBIENT = (0.14, 0.17, 0.2)
FOG = (0.214, 0.275, 0.342)
HORIZON = (0.272, 0.355, 0.448)
ZENITH = (0.055, 0.12, 0.262)
TINT = (0.93, 0.98, 1.04)
TO_SUN = Vector((-0.45, 0.62, 0.6)).normalized()
INK = (0.0016, 0.0009, 0.0016)


def use(model):
    """Reads the animations of `model`: what is posed from now on is it."""
    global MODEL, meta, BONES, DATA
    MODEL = model
    meta = json.load(open(MODEL + ".anim.json"))
    raw = gzip.decompress(open(os.path.join(os.path.dirname(MODEL), meta["data"]), "rb").read())
    BONES = meta.get("version", 1) == 2  # a table of the vertices, then a row of bone matrices a frame
    if BONES:
        DATA = np.frombuffer(raw, dtype="<f4").reshape(meta["table_rows"] + meta["frames"], meta["ids_per_row"] * 3, 4)
    else:
        DATA = np.frombuffer(raw, dtype="<f2").reshape(meta["frames"] * meta["rows_per_frame"], meta["ids_per_row"] * 2, 4)


use(MODEL)


def decode(oct_xy):
    n = np.column_stack((oct_xy, 1.0 - np.abs(oct_xy).sum(axis=1)))
    low = n[:, 2] < 0
    folded = (1.0 - np.abs(n[low][:, [1, 0]])) * np.where(n[low][:, :2] >= 0, 1.0, -1.0)
    n[low, :2] = folded
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-8)


def posed(ids, frame):
    """Positions and normals of the vertex ids at a frame of a texture of bones, as vat.gdshaderinc poses them."""
    row, col = ids // meta["ids_per_row"], (ids % meta["ids_per_row"]) * 3
    rest, second, normals = (DATA[row, col + k].astype(np.float64) for k in range(3))
    bones = DATA[meta["table_rows"] + frame, :meta["bones"] * 3].astype(np.float64).reshape(meta["bones"], 3, 4)
    first = bones[(rest[:, 3] + 0.5).astype(int)]
    m = first + (bones[(second[:, 0] + 0.5).astype(int)] - first) * second[:, 1, None, None]
    at = np.column_stack((rest[:, :3], np.ones(len(ids))))
    position = np.einsum("nij,nj->ni", m, at)
    down = np.minimum(np.einsum("nj,nj->n", first[:, 1], at) + second[:, 2], 0.03)
    position[:, 1] = np.where(second[:, 3] > 0, np.maximum(position[:, 1], down), position[:, 1])
    normal = np.einsum("nij,nj->ni", m[:, :, :3], decode(normals[:, :2]))
    return position, normal / np.maximum(np.linalg.norm(normal, axis=1, keepdims=True), 1e-8)


def sample(ids, clip, t):
    """Positions and normals of the vertex ids at t seconds of a clip, in Blender's space."""
    c = meta["clips"][clip]
    x = (t * c["fps"]) % c["frames"] if c["loop"] else min(max(t * c["fps"], 0.0), c["frames"] - 1)
    a = int(x)
    b = (a + 1) % c["frames"] if c["loop"] else min(a + 1, c["frames"] - 1)
    out = []
    for f in (c["start"] + a, c["start"] + b):
        if BONES:
            out.append(posed(ids, f))
            continue
        row = f * meta["rows_per_frame"] + ids // meta["ids_per_row"]
        col = (ids % meta["ids_per_row"]) * 2
        out.append((DATA[row, col, :3].astype(np.float64), decode(DATA[row, col + 1, :2].astype(np.float64))))
    k = x - a
    position = out[0][0] * (1 - k) + out[1][0] * k
    normal = out[0][1] * (1 - k) + out[1][1] * k
    normal /= np.maximum(np.linalg.norm(normal, axis=1, keepdims=True), 1e-8)
    swap = lambda v: np.column_stack((v[:, 0], -v[:, 2], v[:, 1]))  # Godot (x, y, z) -> Blender (x, -z, y)
    return swap(position), swap(normal)


def duration(clip):
    c = meta["clips"][clip]
    return (c["frames"] if c["loop"] else c["frames"] - 1) / c["fps"]


# ---------------------------------------------------------------- the look


def toon(name, albedo, emission=(0, 0, 0), energy=0.0, vertex_color=None):
    """The game's cel shading (toon_light.gdshaderinc): shadow, half lit and lit bands of the sun, a rim, the sky's
    light, the haze."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    tree = mat.node_tree
    tree.nodes.clear()
    node = tree.nodes.new

    def math_(op, a, b=None):
        n = node("ShaderNodeMath")
        n.operation = op
        for i, v in enumerate((a, b)):
            if v is None:
                continue
            if isinstance(v, (int, float)):
                n.inputs[i].default_value = v
            else:
                tree.links.new(v, n.inputs[i])
        return n.outputs[0]

    def vec(op, a, b=None):
        n = node("ShaderNodeVectorMath")
        n.operation = op
        for i, v in enumerate((a, b)):
            if v is None:
                continue
            if isinstance(v, (tuple, list, Vector)):
                n.inputs[i].default_value = tuple(v)[:3]
            else:
                tree.links.new(v, n.inputs[i])
        return n.outputs[0]

    def smooth(low, high, value):
        n = node("ShaderNodeMapRange")
        n.interpolation_type = "SMOOTHSTEP"
        n.inputs["From Min"].default_value = low
        n.inputs["From Max"].default_value = high
        tree.links.new(value, n.inputs["Value"])
        return n.outputs["Result"]

    def splat(value):
        n = node("ShaderNodeCombineXYZ")
        for i in range(3):
            tree.links.new(value, n.inputs[i])
        return n.outputs[0]

    base = tuple(albedo)[:3]
    if vertex_color:
        attr = node("ShaderNodeAttribute")
        attr.attribute_name = vertex_color
        base = vec("MULTIPLY", attr.outputs["Color"], base)
    diffuse = node("ShaderNodeBsdfDiffuse")
    diffuse.inputs["Color"].default_value = (1, 1, 1, 1)
    lit = node("ShaderNodeShaderToRGB")
    tree.links.new(diffuse.outputs[0], lit.inputs[0])
    ndl = node("ShaderNodeSeparateColor")
    tree.links.new(lit.outputs[0], ndl.inputs[0])
    ndl = ndl.outputs[0]
    band = math_("ADD", math_("MULTIPLY", smooth(0.0, 0.04, ndl), 0.45), math_("MULTIPLY", smooth(0.42, 0.46, ndl), 0.55))
    facing = node("ShaderNodeLayerWeight")
    facing.inputs["Blend"].default_value = 0.5
    rim = math_("MULTIPLY", smooth(0.8, 0.88, facing.outputs["Facing"]), smooth(0.0, 0.2, ndl))
    sun = vec("MULTIPLY", splat(math_("ADD", band, math_("MULTIPLY", rim, 0.6))), SUN)
    geometry = node("ShaderNodeNewGeometry")
    up = node("ShaderNodeSeparateXYZ")
    tree.links.new(geometry.outputs["Normal"], up.inputs[0])
    mix = node("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.inputs["A"].default_value = (*GROUND_AMBIENT, 1)
    mix.inputs["B"].default_value = (*SKY_AMBIENT, 1)
    tree.links.new(math_("ADD", math_("MULTIPLY", up.outputs["Z"], 0.5), 0.5), mix.inputs["Factor"])
    light = vec("ADD", sun, mix.outputs["Result"])
    colour = vec("MULTIPLY", light, base)
    if energy > 0.0:
        colour = vec("ADD", colour, tuple(v * energy for v in tuple(emission)[:3]))
    distance = node("ShaderNodeCameraData").outputs["View Distance"]
    haze = math_("MULTIPLY", math_("POWER", smooth(0.0, 2500.0, distance), 0.35), 0.85)
    haze_mix = node("ShaderNodeMix")
    haze_mix.data_type = "RGBA"
    haze_mix.inputs["B"].default_value = (*FOG, 1)
    tree.links.new(colour, haze_mix.inputs["A"])
    tree.links.new(haze, haze_mix.inputs["Factor"])
    out = node("ShaderNodeEmission")
    tree.links.new(vec("MULTIPLY", haze_mix.outputs["Result"], TINT), out.inputs["Color"])
    tree.links.new(out.outputs[0], node("ShaderNodeOutputMaterial").inputs["Surface"])
    return mat


def flat(name, colour, cull=False):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    tree = mat.node_tree
    tree.nodes.clear()
    out = tree.nodes.new("ShaderNodeEmission")
    out.inputs["Color"].default_value = (*colour, 1)
    tree.links.new(out.outputs[0], tree.nodes.new("ShaderNodeOutputMaterial").inputs["Surface"])
    mat.use_backface_culling = cull
    if cull:
        mat.use_backface_culling_shadow = True
    return mat


def cel(obj):
    """Replaces the imported materials of obj by the game's look."""
    colours = obj.data.color_attributes
    vertex_color = colours[0].name if len(colours) else None
    for slot in obj.material_slots:
        src = slot.material
        albedo, emission, energy = (0.1, 0.1, 0.1), (0, 0, 0), 0.0
        name = src.name if src else "body"
        if src and src.use_nodes:
            bsdf = next((n for n in src.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if bsdf:
                base = bsdf.inputs["Base Color"]
                albedo = base.default_value[:3]
                if base.is_linked:  # factor x vertex colour
                    factor = next((i for n in src.node_tree.nodes if n.type == "MIX" for i in n.inputs
                                   if i.type == "RGBA" and not i.is_linked and i.enabled), None)
                    albedo = factor.default_value[:3] if factor else (1, 1, 1)
                emission = bsdf.inputs["Emission Color"].default_value[:3]
                energy = bsdf.inputs["Emission Strength"].default_value
        if name.startswith("body"):
            albedo = (0.004, 0.0045, 0.006)
        slot.material = toon("cel_" + name, albedo, emission, energy, vertex_color)


def ink(obj, width):
    """The outline: the back faces of the model pushed out."""
    obj.data.materials.append(flat("ink", INK, cull=True))
    m = obj.modifiers.new("ink", "SOLIDIFY")
    m.thickness = width
    m.offset = 1.0
    m.use_flip_normals = True
    m.use_rim = False
    m.material_offset = len(obj.data.materials)


# ---------------------------------------------------------------- the scene


def clear():
    Figure.base = None
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)


def world_and_light():
    scene = bpy.context.scene
    engines = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    scene.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in engines else "BLENDER_EEVEE_NEXT"
    scene.view_settings.view_transform = "Standard"
    scene.eevee.taa_render_samples = 16
    world = bpy.data.worlds.new("sky")
    world.use_nodes = True
    tree = world.node_tree
    tree.nodes.clear()
    coord = tree.nodes.new("ShaderNodeTexCoord")
    split = tree.nodes.new("ShaderNodeSeparateXYZ")
    tree.links.new(coord.outputs["Generated"], split.inputs[0])
    ramp = tree.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = (*HORIZON, 1)
    ramp.color_ramp.elements[1].color = (*ZENITH, 1)
    ramp.color_ramp.elements[1].position = 0.6
    tree.links.new(split.outputs["Z"], ramp.inputs[0])
    seen = tree.nodes.new("ShaderNodeBackground")
    tree.links.new(ramp.outputs[0], seen.inputs["Color"])
    none = tree.nodes.new("ShaderNodeBackground")
    none.inputs["Strength"].default_value = 0.0
    path = tree.nodes.new("ShaderNodeLightPath")
    mix = tree.nodes.new("ShaderNodeMixShader")  # seen by the camera, lights nothing: the materials add the sky
    tree.links.new(path.outputs["Is Camera Ray"], mix.inputs[0])
    tree.links.new(none.outputs[0], mix.inputs[1])
    tree.links.new(seen.outputs[0], mix.inputs[2])
    tree.links.new(mix.outputs[0], tree.nodes.new("ShaderNodeOutputWorld").inputs["Surface"])
    scene.world = world
    data = bpy.data.lights.new("sun", "SUN")
    data.energy = math.pi  # a lit white face reads 1 in Shader to RGB
    data.angle = 0.02
    sun = bpy.data.objects.new("sun", data)
    sun.rotation_euler = TO_SUN.to_track_quat("Z", "Y").to_euler()
    scene.collection.objects.link(sun)


def ground():
    mesh = bpy.data.meshes.new("ground")
    s = 300.0
    mesh.from_pydata([(-s, -s, 0), (s, -s, 0), (s, s, 0), (-s, s, 0)], [], [(0, 1, 2, 3)])
    obj = bpy.data.objects.new("ground", mesh)
    obj.data.materials.append(toon("ground", (0.06, 0.07, 0.035)))
    bpy.context.scene.collection.objects.link(obj)
    return obj


class Figure:
    """The model, posed from the texture."""

    base = None

    def __init__(self, name):
        if Figure.base is None:
            before = set(bpy.data.objects)
            bpy.ops.import_scene.gltf(filepath=MODEL + ".glb")
            new = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
            Figure.base = new[0]
            cel(Figure.base)
            Figure.base.hide_render = True
            Figure.base.hide_set(True)
        obj = Figure.base.copy()
        obj.data = Figure.base.data.copy()
        obj.name = name
        obj.parent = None
        obj.matrix_world = Matrix.Identity(4)
        bpy.context.scene.collection.objects.link(obj)
        obj.hide_render = False
        self.obj = obj
        mesh = obj.data
        uv = np.zeros(len(mesh.loops) * 2, dtype=np.float32)
        mesh.uv_layers[0].data.foreach_get("uv", uv)
        verts = np.zeros(len(mesh.loops), dtype=np.int32)
        mesh.loops.foreach_get("vertex_index", verts)
        self.ids = np.zeros(len(mesh.vertices), dtype=np.int64)
        self.ids[verts] = np.round(uv[0::2]).astype(np.int64)
        ink(obj, 0.022)

    def pose(self, clip, t):
        position, normal = sample(self.ids, clip, t)
        self.obj.data.vertices.foreach_set("co", position.astype(np.float32).ravel())
        self.obj.data.normals_split_custom_set_from_vertices(normal)
        self.obj.data.update()


def camera(at, look, ortho=None, fov=None):
    data = bpy.data.cameras.new("cam")
    if ortho:
        data.type = "ORTHO"
        data.ortho_scale = ortho
    else:
        data.sensor_fit = "VERTICAL"
        data.angle = math.radians(fov)
    data.clip_end = 2000.0
    cam = bpy.data.objects.new("cam", data)
    cam.location = at
    cam.rotation_euler = (Vector(look) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(cam)
    bpy.context.scene.camera = cam
    return cam


def render(path, width, height):
    scene = bpy.context.scene
    scene.render.resolution_x, scene.render.resolution_y = width, height
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("[preview] ->", path)


def label(text, at, facing, size=0.45):
    curve = bpy.data.curves.new("t", "FONT")
    curve.body = text
    curve.size = size
    curve.align_x = "CENTER"
    obj = bpy.data.objects.new("t", curve)
    obj.location = at
    obj.rotation_euler = facing.to_track_quat("Z", "Y").to_euler()
    obj.data.materials.append(flat("label", (0.8, 0.8, 0.8)))
    bpy.context.scene.collection.objects.link(obj)


def pose_of():
    clip, _, t = opts.get("--pose", "idle:0").partition(":")
    return clip, float(t or 0)


def row(items, path, spacing, height, side, labels, px=420):
    """Figures posed by items [(clip, time)...] side by side, seen orthographically from `side` degrees off the front."""
    a = math.radians(side)
    to_eye = Vector((math.sin(a), math.cos(a), math.tan(math.radians(ELEV)))).normalized()
    right = Vector((0, 0, 1)).cross(to_eye).normalized()
    width = spacing * len(items)
    for i, (clip, t) in enumerate(items):
        figure = Figure("f%d" % i)
        figure.pose(clip, t)
        at = right * (spacing * (i - (len(items) - 1) / 2))
        figure.obj.location = at
        if labels:
            label(labels[i], at + Vector((0, 0, -0.079 * spacing)) + to_eye * 4.0, to_eye, 0.047 * spacing)
    middle = Vector((0, 0, height / 2 - 0.063 * spacing))
    camera(middle + to_eye * 80.0, middle, ortho=width)
    render(path, px * len(items), int(px * height / spacing))


def turn():
    clip, t = pose_of()
    angles = [0, 45, 90, 180, 270, 315]
    wide = float(opts.get("--width", "9"))
    for silhouette in (False, True):
        clear()
        world_and_light()
        for i, angle in enumerate(angles):
            figure = Figure("f%d" % i)
            figure.pose(clip, t)
            figure.obj.location = Vector((-wide * (i - (len(angles) - 1) / 2), 0, 0))
            figure.obj.rotation_mode = "XYZ"
            figure.obj.rotation_euler = (0, 0, math.radians(angle))
            if silhouette:
                black = flat("black", (0.002, 0.002, 0.003))
                for slot in figure.obj.material_slots:
                    slot.material = black
        camera((0, 80, wide * 0.433), (0, 0, wide * 0.433), ortho=wide * len(angles))
        render(os.path.join(OUT, "silhouette.png" if silhouette else "turn.png"), 2400, 430)


def views():
    clip, t = pose_of()
    for metres in (5, 15, 40):
        clear()
        world_and_light()
        ground()
        figure = Figure("f")
        figure.pose(clip, t)
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=HERO)
        roots = [o for o in bpy.data.objects if o not in before and o.parent is None]
        for o in [o for o in bpy.data.objects if o not in before]:
            if o.type == "MESH":
                cel(o)
        for o in roots:
            o.location += Vector((-3.6, 2.2, 0))
        # A player's view: the camera behind and above a hero, the game's field of view.
        eye = Vector((metres * 0.34, metres * 0.94, 2.3))
        camera(eye, (0, 0, max(3.6, 2.3 + metres * 0.02)), fov=80 if metres > 5 else 90)
        render(os.path.join(OUT, "view_%02d.png" % metres), 1280, 720)


def line_up():
    """The model, the hero and others of the game in one row, each as tall as in the game."""
    clear()
    world_and_light()
    ground()
    clip, t = pose_of()
    wanted = [[MODEL, float(opts.get("--height", "2")), clip, t]]
    for other in opts.get("--with", "spider:0.7,golem:2.4,army_bulwark:1.9").split(","):
        name, height, *rest = other.split(":")
        wanted.append([os.path.join("mods/core/models", name), float(height), rest[0] if rest else "idle",
                       float(rest[1]) if len(rest) > 1 else 0.0])
    own = MODEL
    placed = []
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=HERO)
    hero = [o for o in bpy.data.objects if o not in before]
    for o in hero:
        if o.type == "MESH":
            cel(o)
    root = bpy.data.objects.new("hero", None)
    bpy.context.scene.collection.objects.link(root)
    for o in hero:
        if o.parent is None:
            o.parent = root
    placed.append((root, 0.9, 1.8))
    for model, height, name, at in wanted:
        use(model)
        Figure.base = None
        figure = Figure(os.path.basename(model))
        scale = height / max(v.co.z for v in figure.obj.data.vertices)  # the rest pose's top, as the game measures it
        figure.pose(name, at)
        figure.obj.scale = (scale, scale, scale)
        reach = max(max(abs(v.co.x), abs(v.co.y)) for v in figure.obj.data.vertices) * scale
        placed.append((figure.obj, reach * 1.8, max(v.co.z for v in figure.obj.data.vertices) * scale))
    use(own)
    Figure.base = None
    a = math.radians(float(opts.get("--angle", "25")))
    gap = 0.12 * max(tall for _, _, tall in placed)
    width = sum(w + gap for _, w, _ in placed) + gap
    x = -width / 2 + gap
    for obj, w, _ in placed:
        obj.location = Vector((-(x + w / 2), 0, 0))  # seen from the front, +X is to the left
        obj.rotation_mode = "XYZ"
        obj.rotation_euler = (0, 0, a)
        x += w + gap
    height = max(tall for _, _, tall in placed) * 1.3
    camera((0, 80, height * 0.42 + 9.0), (0, 0, height * 0.42), ortho=width)
    render(os.path.join(OUT, "row.png"), 2000, max(300, min(1400, int(2000 * height / width))))


def close():
    """A close look: --at height of the middle (metres), --width of the picture, from the front and off it."""
    clip, t = pose_of()
    at = Vector((0.0, 0.0, float(opts.get("--at", "4.8"))))
    wide = float(opts.get("--width", "3.6"))
    for name, side in (("close", 0.0), ("close_side", 45.0)):
        clear()
        world_and_light()
        figure = Figure("f")
        figure.pose(clip, t)
        a = math.radians(side)
        camera(at + Vector((math.sin(a), math.cos(a), 0.08)).normalized() * 40.0, at, ortho=wide)
        render(os.path.join(OUT, name + ".png"), 900, 900)


def strips():
    names = opts.get("--clips")
    names = names.split(",") if names else [n for n in meta["clips"] if n != "attack"]
    for name in names:
        clear()
        world_and_light()
        ground()
        length = duration(name)
        if "--times" in opts:
            times = [float(v) for v in opts["--times"].split(",")]
        elif meta["clips"][name]["loop"]:
            times = [length * i / FRAMES for i in range(FRAMES)]
        else:
            times = [length * i / (FRAMES - 1) for i in range(FRAMES)]
            strike = next((s["time"] for s in meta["sockets"].values() if s["clip"] == name), None)
            if strike is not None:  # the frame nearest to the blow shows the blow itself
                times[min(range(len(times)), key=lambda i: abs(times[i] - strike))] = strike
        spacing = float(opts.get("--width", "11.0" if name.startswith("death") else "9.5"))
        labels = ["%s %.2f" % (name, t) if i == 0 else "%.2f" % t for i, t in enumerate(times)]
        row([(name, t) for t in times], os.path.join(OUT, "strip_%s.png" % name), spacing,
            spacing * 1.1 if "--width" in opts else 10.5, SIDE, labels)


def video():
    """Every clip at its real speed, the loops twice over."""
    clear()
    world_and_light()
    ground()
    fps = 24
    frames = []
    for name in (opts["--clips"].split(",") if "--clips" in opts else [n for n in meta["clips"] if n != "attack"]):
        c = meta["clips"][name]
        seconds = duration(name) * (max(2, math.ceil(2.0 / duration(name))) if c["loop"] else 1)
        frames += [(name, i / fps) for i in range(int(seconds * fps) + 1)]
        if not c["loop"]:
            frames += [(name, seconds)] * (fps // 3)
    figure = Figure("f")
    a = math.radians(SIDE)
    camera((math.sin(a) * 19, math.cos(a) * 19, 3.0), (0, 0, 3.8), fov=42)
    where = os.path.join(OUT, "frames")
    os.makedirs(where, exist_ok=True)
    name_text = None
    for i, (clip, t) in enumerate(frames):
        figure.pose(clip, t)
        if name_text is None:
            label(clip, Vector((0, 0, -0.55)) + Vector((math.sin(a), math.cos(a), 0)) * 5.0,
                  Vector((math.sin(a), math.cos(a), 0.05)), 0.5)
            name_text = bpy.context.scene.collection.objects[-1]
        name_text.data.body = clip
        render(os.path.join(where, "%05d.png" % i), 960, 720)
    scene = bpy.context.scene
    scene.render.fps = fps
    editor = scene.sequence_editor_create()
    strips_of = editor.strips if hasattr(editor, "strips") else editor.sequences
    strip = strips_of.new_image("frames", os.path.join(where, "00000.png"), 1, 1)
    for i in range(1, len(frames)):
        strip.elements.append("%05d.png" % i)
    scene.frame_start, scene.frame_end = 1, len(frames)
    scene.render.image_settings.media_type = "VIDEO"
    scene.render.ffmpeg.format = "MPEG4"
    scene.render.ffmpeg.codec = "H264"
    scene.render.ffmpeg.constant_rate_factor = "MEDIUM"
    scene.render.filepath = os.path.join(OUT, "clips.mp4")
    bpy.ops.render.render(animation=True)
    print("[preview] ->", scene.render.filepath)


os.makedirs(OUT, exist_ok=True)
for part in WHAT:
    {"turn": turn, "views": views, "close": close, "row": line_up, "strips": strips, "video": video}[part]()
