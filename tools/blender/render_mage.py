"""Renders the mage from the build scripts: views next to the concept, close-ups and poses out of her clips.

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/render_mage.py -- --out /tmp/mage --only sheet,face,poses

`--quick 1` paints small textures. `--clips idle:0,cast:0.4` names the poses (clip:seconds) of the `poses` shot.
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
spec = importlib.util.spec_from_file_location("mage", os.path.join(os.path.dirname(os.path.abspath(__file__)), "mage.py"))
mage = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mage)

skeleton, body = mage.build("--quick" in argv and opts.get("--quick") == "1")
scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE"
scene.view_settings.view_transform = "Standard"
world = scene.world or bpy.data.worlds.new("sky")
scene.world = world
world.use_nodes = True
# What the steel reflects: a cold sky, brighter over the horizon, dark ground. The camera sees a flat blue.
nodes, links = world.node_tree.nodes, world.node_tree.links
coord, ramp = nodes.new("ShaderNodeTexCoord"), nodes.new("ShaderNodeValToRGB")
split, add = nodes.new("ShaderNodeSeparateXYZ"), nodes.new("ShaderNodeMath")
add.operation, add.inputs[1].default_value, add.inputs[2].default_value = "MULTIPLY_ADD", 0.5, 0.5
links.new(coord.outputs["Generated"], split.inputs[0])
links.new(split.outputs["Z"], add.inputs[0])
links.new(add.outputs[0], ramp.inputs[0])
ramp.color_ramp.elements[0].color, ramp.color_ramp.elements[1].color = (0.035, 0.04, 0.055, 1), (0.20, 0.27, 0.40, 1)
for at, color in ((0.44, (0.07, 0.08, 0.10, 1)), (0.56, (0.62, 0.70, 0.85, 1)), (0.72, (0.30, 0.38, 0.52, 1))):
    ramp.color_ramp.elements.new(at).color = color
seen, flat = nodes.new("ShaderNodeLightPath"), nodes.new("ShaderNodeBackground")
flat.inputs["Color"].default_value = (0.125, 0.170, 0.250, 1.0)
links.new(ramp.outputs[0], nodes["Background"].inputs["Color"])
blend = nodes.new("ShaderNodeMixShader")
links.new(seen.outputs["Is Camera Ray"], blend.inputs[0])
links.new(nodes["Background"].outputs[0], blend.inputs[1])
links.new(flat.outputs[0], blend.inputs[2])
links.new(blend.outputs[0], nodes["World Output"].inputs["Surface"])


def light(energy, color, at, size=2.0):
    data = bpy.data.lights.new("l", "AREA")
    data.energy, data.color, data.size = energy, color, size
    obj = bpy.data.objects.new("l", data)
    obj.location = at
    obj.rotation_euler = (Vector((0, 0, 1.0)) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(obj)


light(240, (0.90, 0.95, 1.0), (2.5, 4.0, 4.0))
light(90, (0.6, 0.75, 1.0), (-4.0, 3.0, 2.0), 4.0)
light(200, (0.7, 0.85, 1.0), (-2.0, -4.0, 3.5))


def copy(turn, x, z=0.0):
    """A still of her as she is posed now, turned round Z."""
    bpy.context.view_layer.update()
    mesh = bpy.data.meshes.new_from_object(body.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    obj = bpy.data.objects.new("still", mesh)
    obj.matrix_world = Matrix.Translation((x, 0, z)) @ Matrix.Rotation(math.radians(turn), 4, "Z")
    scene.collection.objects.link(obj)
    return obj


def shoot(name, target, scale, size, pitch=0.0):
    data = bpy.data.cameras.new("cam")
    data.type, data.ortho_scale = "ORTHO", scale
    cam = bpy.data.objects.new("cam", data)
    a = math.radians(pitch)
    cam.location = Vector(target) + Vector((0, math.cos(a), math.sin(a))) * 8
    cam.rotation_euler = (math.radians(90 - pitch), 0, math.pi)
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.filepath = os.path.join(out, name + ".png")
    bpy.ops.render.render(write_still=True)


def clear(stills):
    for o in stills:
        bpy.data.objects.remove(o)


body.hide_render = True
if "sheet" in only:  # front, left side, back, three quarters
    stills = [copy(turn, 1.35 - 0.9 * i) for i, turn in enumerate((0, 90, 180, -35))]
    shoot("sheet", (0, 0, 0.92), 3.8, (2000, 1040))
    clear(stills)
if "face" in only:
    stills = [copy(0, 0.19), copy(-35, -0.19)]
    shoot("face", (0, 0, 1.60), 0.78, (1500, 1000))
    clear(stills)
if "torso" in only:
    stills = [copy(turn, 0.5 - 0.5 * i) for i, turn in enumerate((0, 90, 180))]
    shoot("torso", (0, 0, 1.15), 1.5, (1800, 900))
    clear(stills)
if "poses" in only:
    mage.load("mage_clips").author(skeleton)
    poses = [c.split(":") for c in opts.get("--clips", "idle:0,hover:0.5,fly:0.4,cast:0.4").split(",")]
    stills = []
    for i, (clip, at) in enumerate(poses):
        for track in skeleton.animation_data.nla_tracks:
            track.mute = track.name != clip
        scene.frame_set(0)
        scene.frame_set(round(float(at) * scene.render.fps) + 1)
        stills.append(copy(float(opts.get("--turn", "-40")), (len(poses) - 1) * 0.55 - 1.1 * i))
    shoot("poses", (0, 0, 0.95), 1.15 * len(poses), (480 * len(poses), 960))
print("[render] ->", out)
