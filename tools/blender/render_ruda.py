"""Renders the mage as she stands in mods/core/models/ruda.glb, with the clips of ruda_clips.py: views, close-ups, poses.

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/render_ruda.py -- --out /tmp/mage --only sheet,face,poses

--only    sheet (front, side, back, three quarters), face, torso, poses, strip, motion, film
--light   concept (the soft studio of the drawing), level (the game's day), menu (the game's menu)
--clips   the poses of `poses`: idle:0,cast:0.18 (clip:seconds)
--strip   the clip of `strip`, --frames of it side by side from its first to its last
--motion  what tools/tests/ruda_motion.gd --dump wrote: her flight as the game shows it, layers and springs in it.
          --part names a part of the flight, or its number (all of them by default), --span from:to seconds of it, --frames of it
--turn    degrees she is turned by in `poses` and `strip`; --height the picture's height in pixels
--wide    metres each figure of `motion` has for herself

`film` draws the whole of --motion: every --every-th frame of it (2: thirty a second) from the front and from behind her, as the
player sees her, over a floor with a grid. --piece 0/6 draws a sixth of it, for several Blenders at a time. The pictures
are front_<n>.png and behind_<n>.png, for ffmpeg to put together.
"""

import importlib.util
import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
opts = dict(zip(argv[::2], argv[1::2]))
out = opts.get("--out", "/tmp/mage")
only = opts.get("--only", "sheet,face").split(",")
turn = float(opts.get("--turn", "-35"))
height = int(opts.get("--height", "1100"))
spec = importlib.util.spec_from_file_location("ruda", os.path.join(os.path.dirname(os.path.abspath(__file__)), "ruda.py"))
mage = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mage)

skeleton, body = mage.read(opts.get("--from", mage.MODEL))
clips = mage.load("ruda_clips")
clips.author(skeleton)
scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE"
scene.eevee.taa_render_samples = 48
scene.render.film_transparent = opts.get("--clear") == "1"
world = scene.world or bpy.data.worlds.new("sky")
scene.world = world
world.use_nodes = True


def linear(color):
    return [((c + 0.055) / 1.055) ** 2.4 if c > 0.04 else c / 12.92 for c in color]


def sky(zenith, horizon, ground, energy, seen):
    """What the steel reflects: a sky brighter over the horizon and the ground under it. The camera sees a flat colour."""
    nodes, links = world.node_tree.nodes, world.node_tree.links
    coord, split, ramp = (nodes.new(n) for n in ("ShaderNodeTexCoord", "ShaderNodeSeparateXYZ", "ShaderNodeValToRGB"))
    span = nodes.new("ShaderNodeMapRange")
    span.inputs[1].default_value, span.inputs[2].default_value = -1, 1
    links.new(coord.outputs["Generated"], split.inputs[0])
    links.new(split.outputs[2], span.inputs[0])
    links.new(span.outputs[0], ramp.inputs[0])
    zenith, horizon, ground = linear(zenith), linear(horizon), linear(ground)
    stops = [(0, ground), (0.375, ground), (0.5, horizon)]
    stops += [(0.5 + 0.5 * h, [a + (b - a) * h ** 0.5 for a, b in zip(horizon, zenith)]) for h in (0.08, 0.25, 0.5)] + [(1, zenith)]
    marks = ramp.color_ramp.elements
    while len(marks) < len(stops):
        marks.new(0.5)
    for mark, (at, color) in zip(marks, stops):
        mark.position, mark.color = at, (*color, 1)
    lit, flat, path, blend = (nodes.new(n) for n in ("ShaderNodeBackground", "ShaderNodeBackground", "ShaderNodeLightPath", "ShaderNodeMixShader"))
    links.new(ramp.outputs[0], lit.inputs[0])
    lit.inputs[1].default_value = energy
    flat.inputs[0].default_value = (*linear(seen), 1)
    links.new(path.outputs["Is Camera Ray"], blend.inputs[0])
    links.new(lit.outputs[0], blend.inputs[1])
    links.new(flat.outputs[0], blend.inputs[2])
    links.new(blend.outputs[0], nodes["World Output"].inputs["Surface"])


def lamp(kind, energy, color, at=(0, 0, 0), size=0.0):
    data = bpy.data.lights.new("lamp", kind)
    data.energy, data.color = energy, color
    obj = bpy.data.objects.new("lamp", data)
    obj.location = at
    if kind == "AREA":
        data.size = size
        obj.rotation_euler = (Vector((0, 0, 1)) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(obj)
    return obj


def sun(energy, color, pitch, yaw):
    """A Godot light turned by pitch and yaw: energy 1 there is pi here."""
    p, y = math.radians(pitch), math.radians(yaw)
    way = Vector((-math.sin(y) * math.cos(p), math.cos(y) * math.cos(p), math.sin(p)))
    lamp("SUN", energy * math.pi, linear(color)).rotation_euler = (-way).to_track_quat("Z", "Y").to_euler()


light = opts.get("--light", "concept")
scene.view_settings.view_transform = "Standard" if light == "concept" else "AgX"
if light == "concept":
    sky((0.66, 0.68, 0.72), (0.52, 0.55, 0.60), (0.34, 0.33, 0.36), 0.8, (0.39, 0.46, 0.54))
    lamp("AREA", 122, (1, 0.98, 0.96), (-0.7, 3.6, 3.2), 4.2)
    lamp("AREA", 45, (0.88, 0.93, 1), (2.6, 2.2, 2.0), 3.0)
    lamp("AREA", 138, (0.95, 0.96, 1), (0, -3.4, 3.2), 3.6)
elif light == "level":
    sky((0.26, 0.38, 0.55), (0.56, 0.63, 0.70), (0.30, 0.34, 0.38), 1.8, (0.46, 0.54, 0.62))
    sun(1.6, (0.78, 0.86, 1), -26, 35)
else:
    sky((0.10, 0.12, 0.20), (0.20, 0.24, 0.36), (0.05, 0.06, 0.10), 1.0, (0.13, 0.16, 0.24))
    sun(1.5, (0.8, 0.88, 1), -38, 38)
    lamp("POINT", 110, (1, 0.25, 0.08), (-1.6, -1.8, 2.3))


def still(angle, x):
    """She as she is posed now, frozen, turned round Z."""
    bpy.context.view_layer.update()
    mesh = bpy.data.meshes.new_from_object(body.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    obj = bpy.data.objects.new("still", mesh)
    obj.matrix_world = Matrix.Translation((x, 0, 0)) @ Matrix.Rotation(math.radians(angle), 4, "Z")
    scene.collection.objects.link(obj)
    return obj


def pose(clip, second):
    for track in skeleton.animation_data.nla_tracks:
        track.mute = track.name != clip
    whole = second * scene.render.fps
    scene.frame_set(int(whole) + 1)  # a frame it is already on would not be looked at again
    scene.frame_set(int(whole), subframe=whole % 1)


ENGINE = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, -1, 0, 0), (0, 0, 0, 1)))  # Blender's axes to the engine's


def as_drawn(names, frame):
    """Puts the skeleton as the engine had it: every bone's place in the model, twelve numbers each."""
    for track in skeleton.animation_data.nla_tracks:
        track.mute = True
    placed = {}
    for name, n in zip(names, frame):
        there = Matrix(((n[0], n[3], n[6], n[9]), (n[1], n[4], n[7], n[10]), (n[2], n[5], n[8], n[11]), (0, 0, 0, 1)))
        placed[name] = ENGINE.inverted() @ there
    for b in skeleton.pose.bones:
        rest = b.bone.matrix_local if b.parent is None else b.parent.bone.matrix_local.inverted() @ b.bone.matrix_local
        carried = placed[b.name] if b.parent is None else placed[b.parent.name].inverted() @ placed[b.name]
        b.matrix_basis = rest.inverted() @ carried


def floor():
    """The ground she flies over: a grid of metres."""
    bpy.ops.mesh.primitive_plane_add(size=400)
    plane = bpy.context.object
    material = bpy.data.materials.new("floor")
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    coord, grid = nodes.new("ShaderNodeTexCoord"), nodes.new("ShaderNodeTexBrick")
    grid.offset, grid.squash = 0.0, 1.0
    for name, value in (("Scale", 1.0), ("Mortar Size", 0.012), ("Mortar Smooth", 0.4), ("Brick Width", 1.0), ("Row Height", 1.0)):
        grid.inputs[name].default_value = value
    for name, color in (("Color1", (0.47, 0.46, 0.45)), ("Color2", (0.48, 0.47, 0.46)), ("Mortar", (0.60, 0.59, 0.57))):
        grid.inputs[name].default_value = (*linear(color), 1)
    links.new(coord.outputs["Object"], grid.inputs["Vector"])
    links.new(grid.outputs["Color"], nodes["Principled BSDF"].inputs["Base Color"])
    nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.95
    plane.data.materials.append(material)


def film(record, every, piece, pieces):
    """The recorded flight in the world, each picture twice: from the front and from behind."""
    floor()
    body.hide_render = False
    scene.eevee.taa_render_samples = 20
    scene.render.resolution_x, scene.render.resolution_y = round(height * 0.72), height
    eyes = {}
    for name, lens in (("front", 66), ("behind", 48)):
        data = bpy.data.cameras.new(name)
        data.sensor_fit, data.sensor_height, data.lens = "VERTICAL", 36, lens
        eyes[name] = bpy.data.objects.new(name, data)
        scene.collection.objects.link(eyes[name])
    facing = 0.0
    for k, (carried, bones) in enumerate(record["frames"]):
        there = Matrix(((carried[0], carried[3], carried[6], carried[9]), (carried[1], carried[4], carried[7], carried[10]),
                        (carried[2], carried[5], carried[8], carried[11]), (0, 0, 0, 1)))
        at = ENGINE.inverted() @ there @ ENGINE
        yaw = at.to_euler().z
        facing += (((yaw - facing + math.pi) % (2 * math.pi)) - math.pi) * 0.08  # the cameras come round after her
        if k % every or (k // every) % pieces != piece:
            continue
        as_drawn(record["bones"], bones)
        skeleton.matrix_world = at
        round_her = Matrix.Translation(at.translation) @ Matrix.Rotation(facing, 4, "Z")
        for name, eye, aim in (("front", (-2.3, 4.0, 1.25), (0, 0, 0.92)), ("behind", (0.7, -3.9, 2.0), (0.05, 0.6, 0.92))):
            eye, aim = round_her @ Vector(eye), round_her @ Vector(aim)
            eyes[name].location = eye
            eyes[name].rotation_euler = (aim - eye).to_track_quat("-Z", "Y").to_euler()
            scene.camera = eyes[name]
            scene.render.filepath = os.path.join(out, "%s_%04d.png" % (name, k // every))
            bpy.ops.render.render(write_still=True)


def shoot(name, stills, middle, tall, wide):
    """Everything between middle -/+ tall / 2, seen straight from the front. tall and wide are metres."""
    data = bpy.data.cameras.new("cam")
    data.type, data.ortho_scale = "ORTHO", max(tall, wide)
    cam = bpy.data.objects.new("cam", data)
    cam.location, cam.rotation_euler = (0, 8, middle), (math.radians(90), 0, math.pi)
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.resolution_x, scene.render.resolution_y = round(height * wide / tall), height
    scene.render.filepath = os.path.join(out, name + ".png")
    bpy.ops.render.render(write_still=True)
    for o in stills:
        bpy.data.objects.remove(o)


body.hide_render = True
pose("idle", 0.5)  # the first pose after loading comes out as the rest pose now and then: it is not used
bpy.data.objects.remove(still(0, 0))
pose("", 0)
if "sheet" in only:  # front, her left side, back, three quarters
    shoot("sheet", [still(a, 1.17 - 0.78 * i) for i, a in enumerate((0, 90, 180, -35))], 0.93, 1.92, 3.2)
if "face" in only:
    shoot("face", [still(0, 0.21), still(-38, -0.21)], 1.60, 0.52, 0.86)
if "torso" in only:
    shoot("torso", [still(a, 0.62 - 0.62 * i) for i, a in enumerate((0, 90, 180))], 1.17, 0.95, 1.9)
if "poses" in only:
    named = [c.split(":") for c in opts.get("--clips", "idle:0,hover:0.5,fly:0.4,cast:0.18,call:0.3,burst:0.4").split(",")]
    stills = []
    for i, (clip, at) in enumerate(named):
        pose(clip, float(at))
        stills.append(still(turn, 1.05 * ((len(named) - 1) / 2 - i)))
    shoot("poses", stills, 0.95, 2.3, 1.05 * len(named))
if "strip" in only:
    clip, frames = opts.get("--strip", "cast"), int(opts.get("--frames", "9"))
    stills = []
    for i in range(frames):
        pose(clip, clips.CLIPS[clip][0] * i / (frames - 1))
        stills.append(still(turn, 1.0 * ((frames - 1) / 2 - i)))
    shoot("strip_" + clip, stills, 0.95, 2.3, 1.0 * frames)
if "motion" in only:
    record = json.load(open(opts["--motion"]))
    starts = [first for name, first in record["parts"]] + [len(record["frames"])]
    count, apart = int(opts.get("--frames", "10")), float(opts.get("--wide", "1"))
    for i, (name, first) in enumerate(record["parts"]):
        if not {name, str(i)} & set(opts.get("--part", name).split(",")):
            continue
        a, b = (float(v) for v in opts.get("--span", "0:%f" % ((starts[i + 1] - 1 - first) / 60)).split(":"))
        stills = []
        for k in range(count):
            at = first + round(60 * (a + (b - a) * k / max(count - 1, 1)))
            as_drawn(record["bones"], record["frames"][min(at, len(record["frames"]) - 1)][1])
            stills.append(still(turn, apart * ((count - 1) / 2 - k)))
        shoot("motion_%02d_%s" % (i, name), stills, 0.95, 2.3, apart * count)
if "film" in only:
    nth, of = (int(v) for v in opts.get("--piece", "0/1").split("/"))
    film(json.load(open(opts["--motion"])), int(opts.get("--every", "2")), nth, of)
print("[render] ->", out)
