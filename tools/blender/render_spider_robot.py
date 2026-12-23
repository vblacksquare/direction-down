"""Renders the exported spider robot: presentation shots of the .glb files, not of the build script's scene.

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/render_spider_robot.py -- --dir mods/core/models --out /tmp/spider_robot

Shots (`--only hero,sheet` renders just these): hero, sheet (the layout of the concept), turrets (the robot
with each turret), views (front, side, back). `--samples 32` makes quick drafts.
"""

import importlib.util
import math
import os
import sys

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
opts = dict(zip(argv[::2], argv[1::2]))
src = opts.get("--dir", "mods/core/models")
out = opts.get("--out", "/tmp/spider_robot")
only = opts.get("--only", "hero,sheet,turrets,views").split(",")
samples = int(opts.get("--samples", "128"))

here = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("spider_robot", os.path.join(here, "spider_robot.py"))
model = importlib.util.module_from_spec(spec)
spec.loader.exec_module(model)

BACKDROP = (0.050, 0.085, 0.125)


def load(name):
    """Imports a .glb and gives it the build script's materials, which show the vertex colours."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(src, name + ".glb"))
    new = [o for o in bpy.data.objects if o not in before]
    for o in new:
        if o.type == "MESH":
            o.data.color_attributes[0].name = model.COLOR_LAYER
            for slot in o.material_slots:
                slot.material = model.material(slot.material.name.split(".")[0])
    return next(o for o in new if o.parent not in new), new


def place(turret=None, at=(0, 0, 0), turn=0.0, scale=1.0):
    root, parts = load("spider_robot")
    if turret:
        mount = next(o for o in parts if o.name.startswith("TurretMount"))
        load("spider_robot_turret_" + turret)[0].parent = mount
    pose(root, at, turn, scale)
    return root


def pose(root, at, turn, scale=1.0):
    root.rotation_mode = "XYZ"
    root.location = at
    root.rotation_euler.z += math.radians(turn)
    root.scale = [scale] * 3


def light(name, energy, color, size, at, target=(0, 0, 0.6)):
    data = bpy.data.lights.new(name, "AREA")
    data.energy, data.color, data.size = energy, color, size
    obj = bpy.data.objects.new(name, data)
    obj.location = at
    obj.rotation_euler = (Vector(target) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(obj)


def stage(floor=True):
    for data in (bpy.data.objects, bpy.data.meshes, bpy.data.lights, bpy.data.cameras):
        for item in list(data):
            data.remove(item)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    prefs = bpy.context.preferences.addons["cycles"].preferences
    try:
        prefs.compute_device_type = "METAL"
        prefs.get_devices()
        for d in prefs.devices:
            d.use = True
        scene.cycles.device = "GPU"
    except TypeError:
        scene.cycles.device = "CPU"
    scene.view_settings.view_transform = "Standard"
    world = scene.world or bpy.data.worlds.new("sky")
    scene.world = world
    world.use_nodes = True
    sky = world.node_tree.nodes["Background"]
    sky.inputs["Color"].default_value = (0.30, 0.42, 0.58, 1.0)
    sky.inputs["Strength"].default_value = 0.55
    for name in model.MATERIALS:  # before any import, so the imported ones cannot take the names
        model.material(name)
    if floor:
        bpy.ops.mesh.primitive_plane_add(size=200)
        mat = bpy.data.materials.get("backdrop") or bpy.data.materials.new("backdrop")
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = (*BACKDROP, 1.0)
        bsdf.inputs["Roughness"].default_value = 1.0
        bsdf.inputs["Specular IOR Level"].default_value = 0.0
        bpy.context.object.data.materials.append(mat)


def lights():
    """Relative to a camera that looks along -Y from +Y: a cold key from the upper left, a pale rim behind."""
    light("key", 420, (0.86, 0.94, 1.0), 2.5, (3.5, 4.0, 6.0))
    light("fill", 90, (0.55, 0.72, 1.0), 5.0, (-5.0, 4.0, 2.5))
    light("rim", 260, (0.6, 0.85, 1.0), 2.0, (-3.0, -4.5, 4.0))


def shoot(name, target, distance, pitch, scale, size):
    """Orthographic camera in front (+Y), raised by pitch degrees; scale = metres across the picture."""
    scene = bpy.context.scene
    data = bpy.data.cameras.new("cam")
    data.type = "ORTHO"
    data.ortho_scale = scale
    data.clip_end = 300
    cam = bpy.data.objects.new("cam", data)
    a = math.radians(pitch)
    cam.location = Vector(target) + Vector((0, math.cos(a), math.sin(a))) * distance
    cam.rotation_euler = (math.radians(90 - pitch), 0, math.pi)
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.filepath = os.path.join(out, name + ".png")
    bpy.ops.render.render(write_still=True)
    print("[render] ->", scene.render.filepath)


TURN = 40.0  # the robot looks to the right of the picture, as in the concept

if "hero" in only:
    stage()
    lights()
    place("twin", turn=TURN)
    shoot("hero", (0, 0, 0.72), 12, 20, 3.5, (1600, 1100))

if "sheet" in only:
    # The camera looks from +Y, so +X is the left of the picture.
    stage(floor=False)
    bpy.context.scene.world.node_tree.nodes["Background"].inputs["Color"].default_value = (*BACKDROP, 1.0)
    bpy.context.scene.world.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.0
    lights()
    place("twin", (0.60, 0, 0.35), TURN)
    place(None, (2.50, 0, -0.62), TURN, 0.38)
    for i, name in enumerate(("twin", "rail", "mortar", "rotary")):
        pose(load("spider_robot_turret_" + name)[0], (-1.45, 0, 1.72 - 0.76 * i), TURN + 12, 0.95)
    shoot("sheet", (0.35, 0, 0.72), 20, 20, 5.7, (1920, 1080))

if "turrets" in only:
    stage()
    lights()
    for i, name in enumerate(("twin", "rail", "mortar", "rotary")):
        place(name, (1.6 - 3.2 * (i % 2), -4.4 * (i // 2), 0), TURN)
    light("back", 420, (0.86, 0.94, 1.0), 3.0, (3.5, -0.2, 6.5), (0, -4.4, 0.6))
    shoot("turrets", (0, -2.1, 0.75), 20, 36, 6.4, (1600, 1400))

if "views" in only:
    stage()
    lights()
    for i, turn in enumerate((0, -90, 180)):
        place("twin", (2.9 - 2.9 * i, 0, 0), turn)
    shoot("views", (0, 0, 0.80), 14, 4, 8.8, (1920, 620))
