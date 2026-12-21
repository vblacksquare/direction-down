"""Renders every .glb of a folder side by side into one PNG, to check models without opening Blender.

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/preview_models.py -- --dir mods/core/models --out /tmp/models.png

`--turns 0,35,90,180` shows every model several times, turned by these angles (0 = facing the camera).
`--only player` previews just these models.
`--look game` renders with EEVEE in a dark scene with a warm key light and coloured rim lights, close to
how the game should look; the default is flat Workbench shading, quicker and better for checking shapes.
"""

import math
import os
import sys

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
opts = dict(zip(argv[::2], argv[1::2]))
src = opts.get("--dir", "mods/core/models")
out = opts.get("--out", "/tmp/models.png")
turns = [float(a) for a in opts.get("--turns", "35").split(",")]
only = set(opts["--only"].split(",")) if "--only" in opts else None
look = opts.get("--look", "flat")
# "--frame 1.4,1.8": frame only this height range (a close-up), instead of the whole model.
frame = [float(a) for a in opts["--frame"].split(",")] if "--frame" in opts else None

for obj in list(bpy.data.objects):
    bpy.data.objects.remove(obj, do_unlink=True)

x = 0.0
top = 0.0
for name in sorted(f for f in os.listdir(src) if f.endswith(".glb")):
    if only and name[:-4] not in only:
        continue
    for turn in turns:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(src, name))
        new = [o for o in bpy.data.objects if o not in before]
        width = max(max(o.dimensions.x, o.dimensions.y) for o in new)
        top = max(top, max(o.dimensions.z for o in new))
        x += width / 2
        for o in new:
            o.location.x += x
            o.rotation_mode = "XYZ"
            o.rotation_euler.z += math.radians(180 + turn)  # models face +Y, the camera looks along +Y
        x += width / 2 + 0.3

scene = bpy.context.scene
if look == "game":
    engines = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    scene.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in engines else "BLENDER_EEVEE_NEXT"
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    world = bpy.data.worlds.new("dark")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.012, 0.008, 0.02, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.0
    scene.world = world

    def light(name, kind, energy, color, rot, size=None):
        data = bpy.data.lights.new(name, kind)
        data.energy = energy
        data.color = color
        if size is not None:
            data.angle = math.radians(size)
        obj = bpy.data.objects.new(name, data)
        obj.rotation_euler = [math.radians(a) for a in rot]
        scene.collection.objects.link(obj)

    light("key", "SUN", 3.0, (1.0, 0.85, 0.7), (55, 0, -30), 10)  # warm, from the front left
    light("fill", "SUN", 0.4, (0.45, 0.5, 1.0), (60, 0, 50))  # cold, weak
    light("rim_l", "SUN", 6.0, (1.0, 0.25, 0.35), (-70, 0, -40))  # from behind: coloured edges
    light("rim_r", "SUN", 5.0, (0.2, 0.8, 1.0), (-70, 0, 40))
else:
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "MATERIAL"
    scene.display.shading.show_cavity = True
scene.render.resolution_x = 1600
scene.render.resolution_y = 600
scene.render.filepath = out

cam_data = bpy.data.cameras.new("cam")
cam_data.type = "ORTHO"
cam_data.ortho_scale = max(x + 0.2, top * 1.15 * 1600 / 600)
if frame:
    cam_data.ortho_scale = max(x + 0.2, (frame[1] - frame[0]) * 1600 / 600)
cam = bpy.data.objects.new("cam", cam_data)
scene.collection.objects.link(cam)
mid = (frame[0] + frame[1]) / 2 if frame else top * 0.5
cam.location = Vector((x / 2, -12, mid + 12 * math.tan(math.radians(6))))
cam.rotation_euler = (math.radians(84), 0, 0)
scene.camera = cam
bpy.ops.render.render(write_still=True)
print("[preview] ->", out)
