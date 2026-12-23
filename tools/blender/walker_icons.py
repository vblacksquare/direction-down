"""Icons of the six-legged machine's abilities, rendered from its own models: mods/core/icons/<id>.png, 256 x 256.

    blender --background --factory-startup --python tools/blender/walker_icons.py [-- name ...]

Plain steel on nothing, lit cold from the upper left like the other icons; signs of motion are flat pale shapes.
"""
import math
import os
import sys

import bpy
from mathutils import Quaternion, Vector

here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
import spider_robot as model  # noqa: E402

MODELS = os.path.join(here, "..", "..", "mods", "core", "models")
ICONS = os.path.join(here, "..", "..", "mods", "core", "icons")
PALE = (0.20, 0.62, 0.72)
STEEL = (0.20, 0.215, 0.225)
STONE = (0.10, 0.135, 0.17)


def load(name):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS, name + ".glb"))
    new = [o for o in bpy.data.objects if o not in before]
    for o in new:
        if o.type == "MESH":
            o.data.color_attributes[0].name = model.COLOR_LAYER
            for slot in o.material_slots:
                slot.material = model.material(slot.material.name.split(".")[0])
    return next(o for o in new if o.parent not in new), {o.name.split(".")[0]: o for o in new}


def flat(name, color, shine=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = 1.0
    bsdf.inputs["Specular IOR Level"].default_value = 0.0
    if shine:
        bsdf.inputs["Emission Color"].default_value = (*color, 1.0)
        bsdf.inputs["Emission Strength"].default_value = shine
    return mat


def shape(points, faces, mat):
    mesh = bpy.data.meshes.new("shape")
    mesh.from_pydata(points, [], faces)
    obj = bpy.data.objects.new("shape", mesh)
    mesh.materials.append(mat)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def box(at, size, mat, turn=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=at, rotation=turn)
    obj = bpy.context.object
    obj.scale = size
    obj.data.materials.append(mat)
    return obj


def rod(a, b, radius, mat, tip=None):
    a, b = Vector(a), Vector(b)
    bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=radius, radius2=radius if tip is None else tip,
                                    depth=(b - a).length, location=(a + b) / 2)
    obj = bpy.context.object
    obj.rotation_euler = (b - a).to_track_quat("Z", "Y").to_euler()
    obj.data.materials.append(mat)
    return obj


def flash(at, size, mat):
    """A faceted burst at a muzzle that points along +Y, with splinters flying off."""
    x, y, z = at
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.36 * size, location=(x, y + 0.22 * size, z))
    bpy.context.object.data.materials.append(mat)
    for k in range(9):
        a = k * 2.4
        out = 0.35 + 0.5 * ((k * 5) % 9) / 9
        way = Vector((math.cos(a) * out, 1.0, math.sin(a) * out)).normalized()
        far = 1.0 if k % 2 else 0.72
        start = Vector((x, y + 0.1 * size, z))
        rod(start, start + way * far * size, 0.11 * size, mat, 0.0)


def ring(at, radius, thick, mat, turn=(0, 0, 0)):
    bpy.ops.mesh.primitive_torus_add(major_radius=radius, minor_radius=thick, major_segments=28, minor_segments=6,
                                     location=at, rotation=turn)
    bpy.context.object.data.materials.append(mat)
    return bpy.context.object


def robot(turret="twin", tilt=(0, 0, 0), at=(0, 0, 0)):
    root, parts = load("spider_robot")
    top, _ = load("spider_robot_turret_" + turret)
    top.parent = parts["TurretMount"]
    root.rotation_mode = "XYZ"
    root.rotation_euler = tilt
    root.location = at
    return root


def turret(kind):
    root, parts = load("spider_robot_turret_" + kind)
    return parts


# Each builds its picture and returns (degrees the picture is turned, room round it, direction to the camera).

def twin_guns():
    turret("twin")
    glow = flat("pale", PALE, 0.5)
    flash((-0.12, 0.72, 0.27), 0.3, glow)
    flash((0.12, 0.72, 0.27), 0.3, glow)
    return 28, 0.95, (-0.95, 0.6, 0.55)


def rail_shot():
    turret("rail")
    flash((0, 1.0, 0.3), 0.42, flat("pale", PALE, 0.5))
    return 32, 0.95, (-1.0, 0.45, 0.5)


def mortar_shot():
    turret("mortar")
    return 0, 1.0, (-1.0, 0.45, 0.4)


def wall_leap():
    robot(tilt=(math.radians(24), 0, 0), at=(0, 0.3, 0.6))
    steel = flat("steel", STEEL)
    for x, z, far in ((-0.75, 0.55, 1.75), (0.0, 0.2, 2.0), (0.75, 0.55, 1.75)):
        rod((x, -0.85, z), (x, -far, z - 0.5), 0.13, steel, 0.0)
    return 12, 0.95, (-1.0, 0.25, 0.5)


def surface_grip():
    robot(tilt=(math.radians(90), 0, 0), at=(0, 0, 0))
    box((0, 0.2, 0.0), (2.9, 0.4, 2.9), flat("stone", STONE))
    return 0, 0.98, (-1.0, -1.15, 0.6)


def hot_swap():
    turret("twin")
    steel = flat("steel", STEEL)
    # Two arrows of steel that chase each other round the socket.
    for start in (35, 215):
        n, inner, outer = 14, 0.60, 0.80
        flat_shape = []
        for k in range(n + 1):
            a = math.radians(start + 95 * k / n)
            flat_shape.append(((math.cos(a) * inner, math.sin(a) * inner), (math.cos(a) * outer, math.sin(a) * outer)))
        a, b = math.radians(start + 95), math.radians(start + 138)
        head = [(math.cos(a) * 0.46, math.sin(a) * 0.46), (math.cos(a) * 0.94, math.sin(a) * 0.94),
                (math.cos(b) * 0.70, math.sin(b) * 0.70)]
        outline = [p[0] for p in flat_shape] + [head[0], head[2], head[1]] + [p[1] for p in reversed(flat_shape)]
        count = len(outline)
        pts = [(x, y, z) for z in (-0.06, 0.06) for x, y in outline]
        faces = [tuple(range(count, 2 * count)), tuple(reversed(range(count)))]
        faces += [(k, (k + 1) % count, count + (k + 1) % count, count + k) for k in range(count)]
        obj = shape(pts, faces, steel)
        edge = obj.modifiers.new("bevel", "BEVEL")
        edge.width, edge.segments = 0.03, 1
    return 0, 0.98, (-0.6, 0.7, 1.15)


def overrun():
    robot("rotary", tilt=(math.radians(18), 0, 0), at=(0, 0, 0.1))
    stone = flat("stone", (0.16, 0.2, 0.24))
    pale = flat("pale", PALE, 0.4)
    ring((0, 0.1, 0.0), 1.5, 0.06, pale)
    for k in range(14):
        a = k * math.tau / 14 + 0.13 * (k % 3)
        far = 1.62 + 0.12 * (k % 2)
        out = Vector((math.cos(a), math.sin(a), 0))
        rod(out * far + Vector((0, 0.1, -0.05)), out * (far + 0.22) + Vector((0, 0.1, 0.3 + 0.18 * (k % 3))), 0.13, stone, 0.0)
    return 0, 0.98, (-0.7, 1.0, 0.6)


def rotary():
    turret("rotary")
    flash((0, 0.74, 0.3), 0.42, flat("pale", PALE, 0.5))
    return 25, 0.95, (-0.95, 0.7, 0.5)


# picture -> the ids that use it
PICTURES = {
    twin_guns: ["twin_guns", "walker_guns"], rail_shot: ["rail_shot", "walker_rail"],
    mortar_shot: ["mortar_shot", "walker_mortar"], wall_leap: ["wall_leap", "walker_leap"],
    surface_grip: ["surface_grip"], hot_swap: ["hot_swap", "effect_overdrive"], overrun: ["overrun", "walker_overrun"],
    rotary: ["effect_rotary"],
}


def light(energy, color, way):
    data = bpy.data.lights.new("sun", "SUN")
    data.energy, data.color, data.angle = energy, color, 0.1
    obj = bpy.data.objects.new("sun", data)
    obj.rotation_euler = (-Vector(way)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(obj)


def render(build):
    for data in (bpy.data.objects, bpy.data.meshes, bpy.data.lights, bpy.data.cameras, bpy.data.materials):
        for item in list(data):
            data.remove(item)
    scene = bpy.context.scene
    for name in model.MATERIALS:
        model.material(name)
    turn, margin, way = build()
    bpy.context.view_layer.update()
    way = Vector(way).normalized()
    facing = way.to_track_quat("Z", "Y") @ Quaternion((0, 0, 1), math.radians(turn))
    # Fit the camera to everything there is.
    points = [facing.inverted() @ (o.matrix_world @ v.co) for o in bpy.data.objects if o.type == "MESH" for v in o.data.vertices]
    low = [min(p[k] for p in points) for k in range(3)]
    high = [max(p[k] for p in points) for k in range(3)]
    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = max(high[0] - low[0], high[1] - low[1]) * 1.1 * margin
    cam = bpy.data.objects.new("cam", cam_data)
    cam.location = facing @ Vector(((low[0] + high[0]) / 2, (low[1] + high[1]) / 2, high[2] + 5))
    cam.rotation_euler = facing.to_euler()
    scene.collection.objects.link(cam)
    scene.camera = cam
    light(7.5, (0.88, 0.95, 1.0), facing @ Vector((-0.7, 1.0, 0.8)))
    light(2.2, (0.45, 0.72, 1.0), facing @ Vector((1.0, 0.1, -0.35)))
    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.taa_render_samples = 64
    scene.render.film_transparent = True
    scene.render.resolution_x = scene.render.resolution_y = 256
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "Standard"
    world = scene.world or bpy.data.worlds.new("sky")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.32, 0.45, 0.6, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.45
    for name in PICTURES[build]:
        scene.render.filepath = os.path.join(ICONS, name + ".png")
        bpy.ops.render.render(write_still=True)


wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
for picture in PICTURES:
    if not wanted or picture.__name__ in wanted:
        render(picture)
