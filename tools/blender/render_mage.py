"""Renders the mage as she stands in mods/core/models/mage.glb, with the clips of mage_clips.py: views, close-ups, poses.

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/render_mage.py -- --out /tmp/mage --only sheet,face,poses

--only    sheet (front, side, back, three quarters), face, torso, poses, strip
--light   concept (the soft studio of the drawing), level (the game's day), menu (the game's menu)
--clips   the poses of `poses`: idle:0,cast:0.18 (clip:seconds)
--strip   the clip of `strip`, --frames of it side by side from its first to its last
--turn    degrees she is turned by in `poses` and `strip`; --height the picture's height in pixels
"""

import importlib.util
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
spec = importlib.util.spec_from_file_location("mage", os.path.join(os.path.dirname(os.path.abspath(__file__)), "mage.py"))
mage = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mage)

skeleton, body = mage.read(opts.get("--from", mage.MODEL))
clips = mage.load("mage_clips")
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
    scene.frame_set(0)
    whole = second * scene.render.fps
    scene.frame_set(int(whole), subframe=whole % 1)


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
print("[render] ->", out)
