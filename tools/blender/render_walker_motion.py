"""Renders the motion of the walking robot as a film, from what tools/tests/walker_rig.gd --dump wrote.

The game moves it by code (src/client/walker_rig.gd) and no window of the engine is needed to look at it:
    godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/walker_rig.gd --dump=<motion.json>
    blender --background --factory-startup --python tools/blender/render_walker_motion.py -- <motion.json> <out dir>
        [from=0] [to=0] [every=2] [size=640] [sheet=0]
    ffmpeg -framerate 30 -pattern_type glob -i '<out dir>/*.png' -pix_fmt yuv420p walker.mp4

every: one picture for so many of the 60 frames a second. sheet: only so many pictures, evenly spread.
"""
import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

args = sys.argv[sys.argv.index("--") + 1:]
source, out = args[0], args[1]
opts = dict(a.split("=") for a in args[2:])
here = os.path.dirname(os.path.abspath(__file__))
models = os.path.join(here, "..", "..", "mods", "core", "models")
sys.path.insert(0, here)
import spider_robot as model  # noqa: E402

TURN = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # the engine's axes to Blender's


def point(v):
    return Vector((v[0], -v[2], v[1]))


def flat(name, color):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = 1.0
    bsdf.inputs["Specular IOR Level"].default_value = 0.0
    return mat


def load(name):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(models, name + ".glb"))
    parts = {}
    for o in [o for o in bpy.data.objects if o not in before]:
        if o.type != "MESH":
            continue
        o.data.color_attributes[0].name = model.COLOR_LAYER
        for slot in o.material_slots:
            slot.material = model.material(slot.material.name.split(".")[0])
        parts[o.name.split(".")[0]] = o
    for o in parts.values():
        o.parent = None
    return parts


def checked(a, b):
    """Metre squares, so that a foot that slid would show."""
    mat = flat("ground", a)
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    tex = nodes.new("ShaderNodeTexChecker")
    tex.inputs["Color1"].default_value = (*a, 1.0)
    tex.inputs["Color2"].default_value = (*b, 1.0)
    tex.inputs["Scale"].default_value = 1.0
    place = nodes.new("ShaderNodeNewGeometry")
    shift = nodes.new("ShaderNodeVectorMath")
    shift.inputs[1].default_value = (0.013, 0.013, 0.013)  # no face lies on a border of the squares
    links.new(place.outputs["Position"], shift.inputs[0])
    links.new(shift.outputs[0], tex.inputs["Vector"])
    links.new(tex.outputs["Color"], nodes["Principled BSDF"].inputs["Base Color"])
    return mat


def main():
    with open(source) as f:
        dump = json.load(f)
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.taa_render_samples = 12
    size = int(opts.get("size", 640))
    scene.render.resolution_x, scene.render.resolution_y = size, size * 9 // 16
    scene.view_settings.view_transform = "Standard"
    world = scene.world or bpy.data.worlds.new("sky")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.20, 0.30, 0.42, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
    for name in model.MATERIALS:
        model.material(name)
    files = {"": load("spider_robot")}
    for name in ("twin", "rail", "mortar", "rotary"):
        files[name] = load("spider_robot_turret_" + name)
    parts = []
    for path in dump["names"]:
        kind = next((k for k in files if k and "Turret_" + k.capitalize() in path), "")
        parts.append(files[kind][path.split("/")[-1]])
    ground = checked((0.085, 0.125, 0.165), (0.10, 0.145, 0.19))
    for block in dump["blocks"]:  # centre, size and, for a tilted one, its turn (radians about x, y, z)
        bpy.ops.mesh.primitive_cube_add(size=1)
        box = bpy.context.object
        x, y, z = block[2] if len(block) > 2 else (0.0, 0.0, 0.0)
        turn = Matrix.Rotation(y, 4, "Y") @ Matrix.Rotation(x, 4, "X") @ Matrix.Rotation(z, 4, "Z")
        box.matrix_world = Matrix.Translation(point(block[0])) @ TURN @ turn @ Matrix.Diagonal((*block[1], 1.0)) @ TURN.inverted()
        box.data.materials.append(ground)
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy, sun.color, sun.angle = 3.2, (0.86, 0.93, 1.0), 0.05
    lamp = bpy.data.objects.new("sun", sun)
    lamp.rotation_euler = (math.radians(38), math.radians(28), 0)
    scene.collection.objects.link(lamp)
    cam_data = bpy.data.cameras.new("cam")
    cam_data.lens = 40
    cam = bpy.data.objects.new("cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam

    frames = dump["frames"]
    first, last = int(opts.get("from", 0)), int(opts.get("to", 0)) or len(frames)
    every, sheet = int(opts.get("every", 2)), int(opts.get("sheet", 0))
    wanted = set(range(first, last, every))
    if sheet:
        wanted = {first + (last - first) * i // sheet for i in range(sheet)}
    os.makedirs(out, exist_ok=True)
    look = None
    side = Vector([float(v) for v in opts.get("side", "6.2,-1.6,2.0").split(",")])
    for i in range(last):
        frame = frames[i]
        at = point(frame["at"]) + Vector((0, 0, 0.6))
        look = at if look is None else look.lerp(at, 0.09)
        if i not in wanted:
            continue
        for obj, place in zip(parts, frame["parts"]):
            obj.hide_render = not place
            if place:
                x, y, z, o = place
                obj.matrix_world = TURN @ Matrix(((x[0], y[0], z[0], o[0]), (x[1], y[1], z[1], o[1]),
                                                  (x[2], y[2], z[2], o[2]), (0, 0, 0, 1))) @ TURN.inverted()
        cam.location = look + side
        cam.rotation_euler = (look - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(out, "%05d.png" % i)
        bpy.ops.render.render(write_still=True)


main()
