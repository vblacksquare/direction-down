"""Renders a generated level from the player's eye, to look at the map without opening a Godot window.

First dump a level with headless Godot, then render it here (from the project root):

    godot --headless --path . --script res://tools/tests/run.gd -- res://tools/dump_level.gd --out=/tmp/level --seed=7
    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/preview_level.py -- --level /tmp/level --out /tmp/shot.png \
        --eye -52,8 --look -40,0,5

`--eye X,Z[,H]` is the camera (H metres above the ground, 2.4 by default), `--look X,Z[,H]` what it looks at.
`--put "altar_blood:-10,4;chest_small:3,8"` stands map objects there, in the colours of their definitions (the dump has
them); `--models DIR` takes their .glb from another folder, to compare. A sign over a structure is turned to the camera.
Several shots of one level: `--shots "name:eye:look;name:eye:look"` with `--out` a folder. `--size 1280x720`.

The materials imitate the game's shaders (terrain, relic, grass, sky, haze) with Blender nodes: it shows the
colours, the textures and the shapes, but it is not the game's renderer, so judge fine lighting in the game.
The dump carries the planet's air and, on a planet with a tide, the height of the sea (dump_level --tide).
"""

import json
import math
import os
import re
import sys

import bpy
import numpy as np

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
opts = dict(zip(argv[::2], argv[1::2]))
LEVEL = opts["--level"]
META = json.load(open(os.path.join(LEVEL, "meta.json")))
N = META["n"]
HALF = META["half"]
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))


## The air of the planet of the dumped level (LevelAtmosphere keys).
AIR = META.get("air", {})
## Shader uniform -> the key of the air that overrides it.
UNIFORMS = {"green_color": "meadow_green", "moss_color": "meadow_moss", "dry_color": "meadow_dry",
            "soil_color": "soil_color", "zenith_color": "sky_zenith", "horizon_color": "sky_horizon",
            "ground_color": "sky_ground", "cloud_color": "sky_cloud", "sun_color": "sky_sun",
            "cloud_cover": "cloud_cover", "planet_dark": "planet_dark", "planet_light": "planet_light",
            "planet_land": "planet_land", "atmosphere_color": "planet_air", "planet_radius": "planet_radius"}


def raw(name, kind=np.float32):
    return np.fromfile(os.path.join(LEVEL, name + ".bin"), dtype=kind)


def constants(path):
    """Colours and numbers of a GDScript file (const NAME := ...)."""
    out = {}
    for name, value in re.findall(r"^const (\w+) := (.+)$", open(os.path.join(ROOT, path)).read(), re.M):
        nums = re.findall(r"-?\d+\.?\d*(?:e-?\d+)?", value.split("##")[0])
        out[name] = [float(v) for v in nums] if value.startswith("Color") else float(nums[0]) if nums else value
    return out


def uniforms(path):
    out = {}
    for name, value in re.findall(r"^uniform \w+ (\w+)[^=\n]*= ([^;]+);", open(os.path.join(ROOT, path)).read(), re.M):
        nums = [float(v) for v in re.findall(r"-?\d+\.?\d*", value.replace("vec3", "").replace("vec4", "").replace("vec2", ""))]
        out[name] = nums if len(nums) > 1 else nums[0] if nums else value
        if UNIFORMS.get(name) in AIR:
            out[name] = AIR[UNIFORMS[name]]
    return out


LV = constants("src/game/level.gd")
for key in ("fog_color", "fog_begin", "fog_end", "fog_curve", "fog_max", "sun_pitch", "sun_yaw", "sun_color", "sun_energy"):
    if key in AIR:
        LV[key.upper()] = AIR[key]
TERRAIN = raw("terrain").reshape(N, N)


def srgb_linear(c):
    c = np.asarray(c, float)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def ground(x, z):
    i, j = int(np.clip(round(x + HALF), 0, N - 1)), int(np.clip(round(z + HALF), 0, N - 1))
    return float(TERRAIN[j, i])


# --- Node helpers ----------------------------------------------------------------------------------------

class Nodes:
    """Terse building of a node tree: every method returns the output socket."""

    def __init__(self, tree):
        self.t = tree

    def new(self, kind, **props):
        n = self.t.nodes.new(kind)
        for k, v in props.items():
            setattr(n, k, v)
        return n

    def put(self, sock, v):
        if isinstance(v, bpy.types.NodeSocket):
            self.t.links.new(v, sock)
        elif isinstance(v, (tuple, list, np.ndarray)):
            v = list(map(float, v))
            sock.default_value = v + [1.0] if len(sock.default_value) == 4 and len(v) == 3 else v
        else:
            sock.default_value = v

    def m(self, op, a, b=0.0, c=0.0, clamp=False):
        n = self.new("ShaderNodeMath", operation=op, use_clamp=clamp)
        for s, v in zip(n.inputs, (a, b, c)):
            self.put(s, v)
        return n.outputs[0]

    def v(self, op, a, b=(0, 0, 0), scale=None):
        n = self.new("ShaderNodeVectorMath", operation=op)
        self.put(n.inputs[0], a)
        self.put(n.inputs[1], b)
        if scale is not None:
            self.put(n.inputs["Scale"], scale)
        return n.outputs["Value"] if op in ("DOT_PRODUCT", "LENGTH") else n.outputs[0]

    def mix(self, t, a, b, blend="MIX"):
        n = self.new("ShaderNodeMix", data_type="RGBA", blend_type=blend)
        self.put(n.inputs[0], t)
        self.put(n.inputs[6], a)
        self.put(n.inputs[7], b)
        return n.outputs[2]

    def lerp(self, t, a, b):
        return self.m("ADD", a, self.m("MULTIPLY", t, self.m("SUBTRACT", b, a)))

    def step(self, e0, e1, x):
        n = self.new("ShaderNodeMapRange", interpolation_type="SMOOTHSTEP")
        lo, hi, a, b = (e0, e1, 0.0, 1.0) if e0 < e1 else (e1, e0, 1.0, 0.0)
        for s, v in zip(n.inputs, (x, lo, hi, a, b)):
            self.put(s, v)
        return n.outputs[0]

    def noise(self, vec, scale, detail=0.0):
        n = self.new("ShaderNodeTexNoise")
        self.put(n.inputs["Vector"], vec)
        n.inputs["Scale"].default_value = scale
        n.inputs["Detail"].default_value = detail
        return self.step(0.3, 0.7, n.outputs[0])

    def xyz(self, v):
        n = self.new("ShaderNodeSeparateXYZ")
        self.put(n.inputs[0], v)
        return n.outputs

    def join(self, x, y, z=0.0):
        n = self.new("ShaderNodeCombineXYZ")
        for s, v in zip(n.inputs, (x, y, z)):
            self.put(s, v)
        return n.outputs[0]

    def attr(self, name):
        return self.new("ShaderNodeAttribute", attribute_name=name).outputs

    def image(self, path, uv, colour):
        n = self.new("ShaderNodeTexImage")
        img = bpy.data.images.load(path, check_existing=True)
        img.colorspace_settings.name = "sRGB" if colour else "Non-Color"
        img.alpha_mode = "CHANNEL_PACKED"
        n.image = img
        self.put(n.inputs[0], uv)
        return n.outputs


def fog_and_out(k, shader, sky=False):
    """The depth haze of Level._environment over a finished surface."""
    cam = k.new("ShaderNodeCameraData").outputs["View Distance"]
    t = k.step(LV["FOG_BEGIN"], LV["FOG_END"], cam)
    f = k.m("MULTIPLY", k.m("POWER", t, LV["FOG_CURVE"]), LV["FOG_MAX"])
    em = k.new("ShaderNodeEmission")
    em.inputs[0].default_value = (*srgb_linear(LV["FOG_COLOR"]), 1.0)
    mix = k.new("ShaderNodeMixShader")
    k.put(mix.inputs[0], f)
    k.t.links.new(shader, mix.inputs[1])
    k.t.links.new(em.outputs[0], mix.inputs[2])
    last = mix.outputs[0]
    if AIR.get("mist_density", 0.0) > 0.0:
        z = k.xyz(k.new("ShaderNodeNewGeometry").outputs["Position"])[2]
        low = k.m("SUBTRACT", 1.0, k.m("DIVIDE", k.m("MAXIMUM", z, 0.0), AIR["mist_height"]), clamp=True)
        high = k.xyz(k.new("ShaderNodeNewGeometry").outputs["Incoming"])[2]  # how steeply the way down looks
        inside = k.m("DIVIDE", AIR["mist_height"], k.m("MAXIMUM", k.m("MULTIPLY", cam, k.m("ABSOLUTE", high)), AIR["mist_height"]))
        way = k.m("MULTIPLY", k.m("MINIMUM", cam, 90.0), k.m("MULTIPLY", k.m("MULTIPLY", low, inside), AIR["mist_density"] * -0.3))
        thick = k.m("SUBTRACT", 1.0, k.m("POWER", math.e, way), clamp=True)
        veil = k.new("ShaderNodeEmission")
        veil.inputs[0].default_value = (*(srgb_linear(AIR["mist_color"]) * 0.42), 1.0)
        over = k.new("ShaderNodeMixShader")
        k.put(over.inputs[0], thick)
        k.t.links.new(last, over.inputs[1])
        k.t.links.new(veil.outputs[0], over.inputs[2])
        last = over.outputs[0]
    out = k.new("ShaderNodeOutputMaterial")
    k.t.links.new(last, out.inputs[0])


def material(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes.clear()
    return m, Nodes(m.node_tree)


def principled(k, col, rough=1.0, normal=None, metal=0.0, spec=0.3, emit=None):
    b = k.new("ShaderNodeBsdfPrincipled")
    k.put(b.inputs["Base Color"], col)
    k.put(b.inputs["Roughness"], rough)
    k.put(b.inputs["Metallic"], metal)
    k.put(b.inputs["Specular IOR Level"], spec)
    if normal is not None:
        k.put(b.inputs["Normal"], normal)
    if emit is not None:
        k.put(b.inputs["Emission Color"], emit)
        b.inputs["Emission Strength"].default_value = 1.0
    return b.outputs[0]


AMBIENT = {}


def to_sun():
    """Where the light comes from: Basis.from_euler(YXZ) * +Z (Godot axes)."""
    pitch, yaw = math.radians(LV["SUN_PITCH"]), math.radians(LV["SUN_YAW"])
    return (math.sin(yaw) * math.cos(pitch), -math.sin(pitch), math.cos(yaw) * math.cos(pitch))


def painted(k, col, normal=None, ao=1.0, emit=(0, 0, 0)):
    """painted_light.gdshaderinc: the bands of the sun, its shadows read back from the renderer, and the sky."""
    u = uniforms("src/client/painted_light.gdshaderinc")
    s = to_sun()
    s = (s[0], -s[2], s[1])
    probe = k.new("ShaderNodeBsdfDiffuse")
    probe.inputs["Normal"].default_value = s
    k.put(probe.inputs["Normal"], k.join(*s))
    seen = k.new("ShaderNodeShaderToRGB")
    k.t.links.new(probe.outputs[0], seen.inputs[0])
    sun = srgb_linear(LV["SUN_COLOR"]) * LV["SUN_ENERGY"]
    full = float(sun.mean()) * 0.8  # the probe is 80% grey
    sky = float(AMBIENT["up"].mean()) * 0.8
    shadow = k.step(sky + full * 0.3, sky + full * 0.7, k.v("DOT_PRODUCT", seen.outputs[0], (1 / 3, 1 / 3, 1 / 3)))
    n = normal if normal is not None else k.new("ShaderNodeNewGeometry").outputs["Normal"]
    ndl = k.v("DOT_PRODUCT", n, s)
    band = k.m("ADD", k.m("MULTIPLY", k.step(-0.02, 0.06, ndl), u["half_level"]),
               k.m("MULTIPLY", k.step(0.2, 0.3, ndl), u["lit_level"] - u["half_level"]))
    up = k.m("ADD", 0.5, k.m("MULTIPLY", 0.5, k.xyz(n)[2]))
    light = k.v("ADD", k.v("SCALE", k.mix(up, AMBIENT["down"], AMBIENT["up"]), scale=ao), k.v("SCALE", sun, scale=k.m("MULTIPLY", band, shadow)))
    em = k.new("ShaderNodeEmission")
    k.put(em.inputs[0], k.v("ADD", k.v("MULTIPLY", col, light), emit))
    return em.outputs[0]


# --- Terrain ---------------------------------------------------------------------------------------------

def tex_path(res):
    return os.path.join(ROOT, res.replace("res://", ""))


def texture_set(name):
    sets = META["textures"]["terrain"]
    return {k: (tex_path(v) if isinstance(v, str) else v) for k, v in sets[name].items()}


def flat_sample(k, s, bxy):
    """(albedo, alpha, normal offset (Blender axes), occlusion, roughness) of a set seen from above."""
    uv = k.v("SCALE", bxy, scale=1.0 / s["tile"])
    a = k.image(s["albedo"], uv, True)
    n = k.v("SUBTRACT", k.v("SCALE", k.image(s["normal"], uv, False)[0], scale=2.0), (1, 1, 1))
    o = k.xyz(k.image(s["orm"], uv, False)[0])
    nx = k.xyz(n)
    return a[0], a[1], k.join(nx[0], nx[1], 0.0), o[0], o[1]


MEANS = {}


def mean_colour(path):
    """The mean colour of a picture, linear (the last mip level in the shaders)."""
    if path not in MEANS:
        img = bpy.data.images.load(path, check_existing=True)
        px = np.empty(len(img.pixels), np.float32)
        img.pixels.foreach_get(px)
        MEANS[path] = srgb_linear(px.reshape(-1, 4)[::37, :3]).mean(0)
    return MEANS[path]


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def meadow_color(xz, mossy, straw):
    """meadow_color of meadow.gdshaderinc (linear)."""
    u = uniforms("src/client/meadow.gdshaderinc")
    green, moss, dried = [srgb_linear(u[name]) for name in ("green_color", "moss_color", "dry_color")]
    dry = np.clip(straw + 0.6 * ss(0.52, 0.62, lattice(xz * 0.05 + 71.0) * 0.85 + lattice(xz * 0.4) * 0.15), 0, 1)[..., None]
    patches = ss(0.46, 0.56, lattice(xz * 0.085 + 23.0) * 0.8 + lattice(xz * 0.6 + 9.0) * 0.2)[..., None]
    col = green + (moss - green) * mossy[..., None]
    return (col + (dried - col) * dry) * (0.84 + 0.24 * patches)


def meadow_islands(xz):
    return ss(0.47, 0.57, lattice(xz * 0.075 + 3.0) * 0.6 + lattice(xz * 0.21 + 17.0) * 0.28 + lattice(xz * 0.9) * 0.12)


def meadow_height(xz, density):
    return (0.75 + 0.8 * lattice(xz * 0.09)) * (0.8 + 0.35 * lattice(xz * 0.55 + 31.0)) * (0.45 + 0.55 * density)


def calm(k, drawn, mean, base, share):
    """calm() of terrain.gdshader; mean is the light of the set's mean colour."""
    ratio = k.m("MINIMUM", k.m("MAXIMUM", k.m("DIVIDE", k.v("DOT_PRODUCT", drawn, (0.333, 0.333, 0.333)), mean), 0.3), 1.8)
    return k.v("SCALE", base, scale=k.lerp(share, 1.0, ratio))


def terrain_material():
    m, k = material("terrain")
    geo = k.new("ShaderNodeNewGeometry").outputs
    pos, nrm = geo["Position"], geo["Normal"]
    p = k.xyz(pos)
    bxy = k.join(p[0], p[1], 0.0)
    a, b = k.attr("splat_a"), k.attr("splat_b")
    ac, bc = k.xyz(a["Vector"]), k.xyz(b["Vector"])
    names = ["grass", "moss", "straw", "mud", "sand", "ash", "relic"]
    raw_w = [ac[0], ac[1], ac[2], a["Alpha"], bc[0], bc[1], bc[2]]
    ny = k.m("ADD", k.xyz(nrm)[2], k.m("MULTIPLY", k.m("SUBTRACT", k.noise(bxy, 0.35), 0.5), 0.12))
    rock = k.m("SUBTRACT", 1.0, k.step(0.62, 0.82, ny))
    ws = []
    for w, sc in zip(raw_w, (1.3, 1.7, 1.5, 2.1, 1.9, 2.3, 0.9)):
        ws.append(k.m("MULTIPLY", w, k.m("ADD", 0.7, k.m("MULTIPLY", 0.6, k.noise(bxy, sc)))))
    total = 0.0001
    for w in ws:
        total = k.m("ADD", total, w)
    col, off, occl, share = (0, 0, 0), (0, 0, 0), 0.0, 0.0001
    level = k.m("SUBTRACT", 1.0, rock)
    u = uniforms("src/client/terrain.gdshader")
    meadow = k.attr("meadow")["Color"]
    samples = []
    for n, w in zip(names, ws):
        sample = flat_sample(k, texture_set(n), bxy)
        mean = mean_colour(texture_set(n)["albedo"])
        base = meadow if n in ("grass", "moss", "straw") else mean
        drawn = calm(k, sample[0], float(mean.mean()), base, u["slab_detail"] if n == "relic" else u["detail"])
        samples.append((k.m("MULTIPLY", k.m("DIVIDE", w, total), level), (drawn, *sample[1:])))
    s = texture_set("rock")
    uv = k.v("SCALE", k.join(k.m("ADD", p[0], p[1]), p[2], 0.0), scale=1.0 / s["tile"])
    im = k.image(s["albedo"], uv, True)
    o = k.xyz(k.image(s["orm"], uv, False)[0])
    mean = mean_colour(s["albedo"])
    big = k.v("SCALE", k.join(k.m("ADD", p[0], p[1]), p[2], 0.0), scale=1.0 / (s["tile"] * 5.3))
    light = float(mean.mean())
    drawn = calm(k, k.image(s["albedo"], big, True)[0], light, calm(k, im[0], light, mean, u["detail"]), 0.4)
    samples.append((rock, (drawn, im[1], (0, 0, 0), o[0], o[1])))
    shares = dict(zip(names, [w for w, _ in samples]))
    bare = k.m("ADD", k.m("ADD", rock, k.m("ADD", shares["ash"], shares["relic"])), k.m("ADD", shares["mud"], shares["sand"]), clamp=True)
    for w, (alb, high, n, ao, _) in samples:
        w = k.m("MULTIPLY", w, k.m("POWER", 2.0, k.m("MULTIPLY", k.m("SUBTRACT", high, 0.5), 9.0)))
        share = k.m("ADD", share, w)
        col = k.v("ADD", col, k.v("SCALE", alb, scale=w))
        off = k.v("ADD", off, k.v("SCALE", n, scale=w))
        occl = k.m("ADD", occl, k.m("MULTIPLY", ao, w))
    inv = k.m("DIVIDE", 1.0, share)
    col = k.v("SCALE", col, scale=inv)
    dist = k.new("ShaderNodeCameraData").outputs["View Distance"]
    off = k.v("SCALE", off, scale=k.m("MULTIPLY", k.m("MULTIPLY", inv, u["normal_strength"]), k.m("SUBTRACT", 1.0, k.step(40.0, 120.0, dist))))
    spot = k.step(0.71, 0.78, k.m("ADD", k.m("MULTIPLY", 0.8, k.noise(bxy, 0.48)), k.m("MULTIPLY", 0.2, k.noise(bxy, 2.1))))
    spot = k.m("MULTIPLY", k.m("MULTIPLY", spot, 0.4), k.m("MULTIPLY", k.m("SUBTRACT", 1.0, bare), k.m("SUBTRACT", 1.0, k.attr("islands")["Fac"])))
    col = k.mix(spot, col, srgb_linear(u["soil_color"]))
    damp = k.m("MULTIPLY", k.m("MULTIPLY", k.step(0.5, 0.72, k.noise(k.v("ADD", bxy, (5, 5, 0)), 0.037)), level), bare)
    tone = k.attr("tone")["Color"]
    col = k.v("SCALE", k.v("MULTIPLY", col, tone), scale=k.m("MULTIPLY", 1.5, k.m("SUBTRACT", 1.0, k.m("MULTIPLY", 0.2, damp))))
    fog_and_out(k, painted(k, col, k.v("NORMALIZE", k.v("ADD", nrm, off)), k.lerp(0.5, 1.0, k.m("MULTIPLY", occl, inv))))
    return m


def grid_mesh(name, heights, mask=None):
    jj, ii = np.meshgrid(np.arange(N), np.arange(N), indexing="ij")
    co = np.stack([ii - HALF, -(jj - HALF), heights], -1).reshape(-1, 3)
    a = (jj[:-1, :-1] * N + ii[:-1, :-1])
    if mask is not None:
        a = a[mask]
    a = a.ravel()
    tris = np.concatenate([np.stack([a, a + N, a + N + 1], -1), np.stack([a, a + N + 1, a + 1], -1)])
    return mesh_from(name, co, tris, smooth=True)


def mesh_from(name, co, tris, smooth=False):
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(co))
    me.vertices.foreach_set("co", np.asarray(co, np.float32).ravel())
    me.loops.add(tris.size)
    me.loops.foreach_set("vertex_index", tris.astype(np.int32).ravel())
    me.polygons.add(len(tris))
    me.polygons.foreach_set("loop_start", np.arange(0, tris.size, 3, dtype=np.int32))
    me.polygons.foreach_set("use_smooth", np.full(len(tris), smooth))
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def colour_attr(ob, name, rgba):
    layer = ob.data.color_attributes.new(name, "FLOAT_COLOR", "POINT")
    layer.data.foreach_set("color", np.asarray(rgba, np.float32).ravel())


def add_terrain():
    ob = grid_mesh("terrain", TERRAIN)
    colour_attr(ob, "splat_a", raw("splat_a", np.uint8).reshape(-1, 4) / 255.0)
    b = raw("splat_b", np.uint8).reshape(-1, 4) / 255.0
    colour_attr(ob, "splat_b", b)
    colour_attr(ob, "tone", raw("colors").reshape(-1, 4))
    side = np.arange(N) - HALF
    spots = np.stack(np.meshgrid(side, side), -1).astype(float).reshape(-1, 2)
    a = raw("splat_a", np.uint8).reshape(-1, 4) / 255.0
    one = np.ones((len(spots), 1))
    colour_attr(ob, "meadow", np.concatenate([meadow_color(spots, a[:, 1], a[:, 2]), one], 1))
    colour_attr(ob, "islands", np.repeat(meadow_islands(spots)[:, None], 4, 1))
    ob.data.materials.append(terrain_material())
    water = raw("water").reshape(N, N)
    ok = water > -900
    mask = ok[:-1, :-1] & ok[1:, :-1] & ok[:-1, 1:] & ok[1:, 1:]
    if mask.any():
        w = grid_mesh("water", np.where(ok, water, 0.0), mask)
        m, k = material("water")
        n = k.new("ShaderNodeBump")
        k.put(n.inputs["Height"], k.noise(k.new("ShaderNodeNewGeometry").outputs["Position"], 1.4, 3.0))
        n.inputs["Strength"].default_value = 0.12
        fog_and_out(k, principled(k, (0.012, 0.018, 0.017), 0.08, n.outputs[0], spec=0.5))
        w.data.materials.append(m)


def add_tide():
    """The sheet of TideView, at the height the dump was made with."""
    if "tide" not in META:
        return
    r, y = 6000.0, META["tide"]
    co = [(-r, -r, y), (r, -r, y), (r, r, y), (-r, r, y)]
    ob = mesh_from("tide", co, np.array([[0, 1, 2], [0, 2, 3]]))
    m, k = material("tide_water")
    n = k.new("ShaderNodeBump")
    k.put(n.inputs["Height"], k.noise(k.new("ShaderNodeNewGeometry").outputs["Position"], 0.9, 3.0))
    n.inputs["Strength"].default_value = 0.1
    fog_and_out(k, principled(k, (0.01, 0.017, 0.022), 0.07, n.outputs[0], spec=0.6))
    ob.data.materials.append(m)


def add_far_ground():
    """far_ground.gdshader over the mesh of FarGround."""
    if not os.path.exists(os.path.join(LEVEL, "far_v.bin")):
        return
    v = raw("far_v").reshape(-1, 3)
    ob = mesh_from("far_ground", np.stack([v[:, 0], -v[:, 2], v[:, 1]], -1), raw("far_i", np.int32).reshape(-1, 3)[:, ::-1], smooth=True)
    m, k = material("far_ground")
    p = k.xyz(k.new("ShaderNodeNewGeometry").outputs["Position"])
    xz = k.join(p[0], p[1], 0.0)
    u = uniforms("src/client/meadow.gdshaderinc")
    green, moss, dry = (srgb_linear(u[n]) for n in ("green_color", "moss_color", "dry_color"))
    col = k.mix(k.step(0.35, 0.7, k.noise(xz, 0.006)), green, moss)
    col = k.mix(k.m("MULTIPLY", 0.6, k.step(0.52, 0.62, k.noise(xz, 0.05))), col, dry)
    bare = k.m("MULTIPLY", 0.7, k.step(0.6, 0.7, k.noise(xz, 0.011)))
    col = k.mix(bare, col, srgb_linear(uniforms("src/client/far_ground.gdshader")["soil_color"]))
    fog_and_out(k, painted(k, k.v("SCALE", col, scale=0.95)))
    ob.data.materials.append(m)


GROUND = {}


def ground_images():
    """The height and the colour of the terrain as images, one pixel per metre (GroundBlend)."""
    if not GROUND:
        u = uniforms("src/client/ground_blend.gdshaderinc")
        side = np.arange(N) - HALF
        spots = np.stack(np.meshgrid(side, side), -1).astype(float).reshape(-1, 2)
        a, b = (raw(n, np.uint8).reshape(-1, 4) / 255.0 for n in ("splat_a", "splat_b"))
        c = meadow_color(spots, a[:, 1], a[:, 2])
        for w, name in ((np.clip(a[:, 3] + b[:, 2] * 0.6, 0, 1), "ground_soil"), (b[:, 0], "ground_sand"), (b[:, 1], "ground_ash")):
            c = c + (srgb_linear(u[name]) - c) * w[:, None]
        for name, rgb in (("height", np.stack([TERRAIN.ravel(), b[:, 2], b[:, 2]], -1)), ("colour", c)):
            img = bpy.data.images.new("ground_" + name, N, N, float_buffer=True)
            img.colorspace_settings.name = "Non-Color"
            img.pixels.foreach_set(np.concatenate([rgb, np.ones((N * N, 1))], 1).astype(np.float32).ravel())
            img.update()
            GROUND[name] = img
    return GROUND


def meet_ground(k, col, reach, grime=1.0):
    """ground_blend.gdshaderinc."""
    pos = k.new("ShaderNodeNewGeometry").outputs["Position"]
    p = k.xyz(pos)
    uv = k.join(k.m("DIVIDE", k.m("ADD", p[0], HALF + 0.5), N), k.m("DIVIDE", k.m("SUBTRACT", HALF + 0.5, p[1]), N), 0.0)
    seen = {}
    for name, img in ground_images().items():
        n = k.new("ShaderNodeTexImage", image=img, extension="EXTEND")
        k.put(n.inputs[0], uv)
        seen[name] = n.outputs[0]
    above = k.m("SUBTRACT", p[2], k.xyz(seen["height"])[0])
    reach = k.m("MULTIPLY", reach, k.m("SUBTRACT", 1.0, k.m("MULTIPLY", 0.65, k.xyz(seen["height"])[1])))
    run = k.join(k.m("SUBTRACT", p[0], k.m("MULTIPLY", p[1], 1.31)), k.m("MULTIPLY", p[2], 0.65), 0.0)
    ragged = k.m("ADD", k.m("MULTIPLY", 0.5, k.noise(run, 1.1)), k.m("ADD", k.m("MULTIPLY", 0.3, k.noise(run, 4.3)), k.m("MULTIPLY", 0.2, k.noise(run, 13.0))))
    col = k.v("SCALE", col, scale=k.lerp(k.step(0.0, 1.0, k.m("DIVIDE", above, k.m("MULTIPLY", reach, 5.0))), 1.0 - 0.32 * grime, 1.0))
    climb = k.m("SUBTRACT", 1.0, k.step(0.75, 1.0, k.m("DIVIDE", above, k.m("MULTIPLY", reach, k.lerp(ragged, 0.25, 1.9)))))
    return k.mix(climb, col, k.v("SCALE", seen["colour"], scale=0.92))


# --- Props -----------------------------------------------------------------------------------------------

def plain_prop_material(src):
    """The exported look: base colour times the vertex colours."""
    m, k = material("p_" + src.name)
    bsdf = next(n for n in src.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    base = bsdf.inputs["Base Color"].default_value[:3]
    for l in src.node_tree.links:
        if l.to_socket == bsdf.inputs["Base Color"]:
            for s in l.from_node.inputs:
                if s.type == "RGBA" and not s.is_linked:
                    base = s.default_value[:3]
    strength = bsdf.inputs["Emission Strength"].default_value
    emit = [c * strength for c in bsdf.inputs["Emission Color"].default_value[:3]] if strength > 0 else None
    col = k.v("MULTIPLY", k.attr("Color")["Color"], base)
    fog_and_out(k, painted(k, col, emit=emit or (0, 0, 0)))
    return m


def relic_looks():
    """RelicMaterials.LOOKS: {material: (set, tint, metallic, moss, glow, detail)}."""
    text = open(os.path.join(ROOT, "src/client/relic_materials.gd")).read()
    out = {}
    for name, layer, tint, rest in re.findall(r'"(\w+)": \["(\w+)", Color\(([^)]+)\), ([^\]]+)\]', text):
        out[name] = (layer, srgb_linear([float(v) for v in tint.split(",")]), *[float(v) for v in rest.split(",")])
    glow = [float(v) for v in re.search(r"GLOW := Color\(([^)]+)\)", text).group(1).split(",")]
    return out, srgb_linear(glow) * float(re.search(r"GLOW_ENERGY := ([\d.]+)", text).group(1))


def relic_material(name, look, glow):
    """relic.gdshader."""
    layer, tint, metal, moss, shine, detail = look
    m, k = material("r_" + name)
    geo = k.new("ShaderNodeNewGeometry").outputs
    s = texture_set(layer)
    pos, nrm = geo["Position"], geo["Normal"]
    p, n = k.xyz(k.v("SCALE", pos, scale=1.0 / s["tile"])), k.xyz(nrm)
    b = [k.m("POWER", k.m("ABSOLUTE", c), 8.0) for c in (n[0], n[1], n[2])]
    total = k.m("ADD", k.m("ADD", b[0], b[1]), b[2])
    b = [k.m("DIVIDE", c, total) for c in b]
    sides = (k.join(p[1], p[2]), k.join(p[0], p[2]), k.join(p[0], p[1]))
    axes = (((0, 1, 0), (0, 0, 1)), ((1, 0, 0), (0, 0, 1)), ((1, 0, 0), (0, 1, 0)))
    col, off, ao, rough, light = (0, 0, 0), (0, 0, 0), 0.0, 0.0, 0.0
    for uv, w, (ax, ay) in zip(sides, b, axes):
        im = k.image(s["albedo"], uv, True)
        col = k.v("ADD", col, k.v("SCALE", im[0], scale=w))
        light = k.m("ADD", light, k.m("MULTIPLY", im[1], w))
        nn = k.xyz(k.v("SUBTRACT", k.v("SCALE", k.image(s["normal"], uv, False)[0], scale=2.0), (1, 1, 1)))
        off = k.v("ADD", off, k.v("SCALE", k.v("ADD", k.v("SCALE", ax, scale=nn[0]), k.v("SCALE", ay, scale=nn[1])), scale=w))
        o = k.xyz(k.image(s["orm"], uv, False)[0])
        ao, rough = k.m("ADD", ao, k.m("MULTIPLY", o[0], w)), k.m("ADD", rough, k.m("MULTIPLY", o[1], w))
    base = mean_colour(s["albedo"])
    mean = float(base.mean())
    big = k.v("SCALE", k.join(k.m("ADD", p[0], p[1]), p[2]), scale=0.19)
    broad = k.v("DOT_PRODUCT", k.image(s["albedo"], big, True)[0], (0.333, 0.333, 0.333))
    stain = k.m("MINIMUM", k.m("MAXIMUM", k.m("DIVIDE", broad, mean), 0.45), 1.6)
    col = calm(k, col, mean, base * tint * 1.35, detail)
    col = k.v("MULTIPLY", k.v("SCALE", col, scale=k.lerp(0.4, 1.0, stain)), k.attr("Color")["Color"])
    n2 = k.v("NORMALIZE", k.v("ADD", nrm, k.v("SCALE", off, scale=detail)))
    ragged = k.m("SUBTRACT", k.m("ADD", k.m("MULTIPLY", 0.6, k.noise(pos, 0.7)), k.m("MULTIPLY", 0.4, k.noise(pos, 3.1))), 0.5)
    lie = k.m("MULTIPLY", k.step(0.5, 0.62, k.m("ADD", n[2], k.m("MULTIPLY", 0.7, ragged))), min(moss * 1.4, 1.0))
    top = meadow_color(np.zeros((1, 2)), np.array([0.5]), np.array([0.0]))[0]
    col = k.mix(lie, col, top * 0.95)
    col = meet_ground(k, col, 0.38)
    emit = (0, 0, 0)
    if shine > 0:
        alive = k.step(0.66, 0.8, k.noise(pos, 0.15))
        emit = k.v("SCALE", glow * shine, scale=k.m("MULTIPLY", k.m("MULTIPLY", k.step(0.1, 0.7, light), alive), k.m("SUBTRACT", 1.0, lie)))
    fog_and_out(k, painted(k, col, n2, k.lerp(0.6, 1.0, ao), emit))
    return m


def seam_material(glow):
    m, k = material("seam")
    p = k.xyz(k.new("ShaderNodeNewGeometry").outputs["Position"])
    along = k.m("ADD", k.m("SUBTRACT", k.m("MULTIPLY", p[0], 0.9), k.m("MULTIPLY", p[1], 1.1)), k.m("MULTIPLY", p[2], 0.7))
    patches = k.m("ADD", 0.5, k.m("MULTIPLY", 0.5, k.m("MULTIPLY", k.m("SINE", k.m("MULTIPLY", along, 1.3)),
                                                    k.m("SINE", k.m("ADD", k.m("MULTIPLY", along, 0.37), 1.7)))))
    alive = k.m("ADD", 0.06, k.m("MULTIPLY", 0.94, k.step(0.25, 0.6, patches)))
    fog_and_out(k, principled(k, (0.05, 0.035, 0.03), 0.7, emit=k.v("SCALE", glow, scale=alive)))
    return m


MATS = {}
LOOKS, GLOW = relic_looks()


def prop_material(src):
    name = src.name.split(".")[0]
    if name not in MATS:
        MATS[name] = seam_material(GLOW) if name == "native_glow" else relic_material(name, LOOKS[name], GLOW) \
            if name in LOOKS else plain_prop_material(src)
    return MATS[name]


GLBS = {}


def glb(path, dressed=True):
    """The meshes of a .glb, imported once: [(name, mesh, matrix)]."""
    if path not in GLBS:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=path)
        out = []
        for o in [o for o in bpy.data.objects if o not in before]:
            if o.type == "MESH":
                for i, slot in enumerate(o.data.materials):
                    o.data.materials[i] = prop_material(slot) if dressed else plain_prop_material(slot)
                out.append((o.name, o.data, o.matrix_world.copy()))
            bpy.data.objects.remove(o)
        GLBS[path] = out
    return GLBS[path]


def add_props():
    from mathutils import Matrix
    for p in META["placements"] + META["vista"]:
        yaw = p["yaw"] if "yaw" in p else p["rot"] * math.pi / 2
        mat = Matrix.Translation((p["x"], -p["z"], p["y"])) @ Matrix.Rotation(yaw, 4, "Z")
        for name, mesh, local in glb(p["glb"], "yaw" not in p):
            if "props" in p and not p["props"] and "_decor" not in name:
                continue
            o = bpy.data.objects.new(name, mesh)
            o.matrix_world = mat @ local
            o.visible_shadow = "yaw" not in p
            bpy.context.scene.collection.objects.link(o)


def object_material(kind, name, height):
    """vessel.gdshader, and the glow of the neon parts."""
    look = META["objects"][kind]
    m, k = material("o_%s_%s" % (kind, name))
    if name == "neon":
        fog_and_out(k, principled(k, (0.05, 0.05, 0.05), 0.7, emit=tuple(srgb_linear(look["glow"]) * 1.8)))
        return m
    tone = {"body": look["color"], "plate": look["trim"], "iron": (0.035, 0.035, 0.05), "weeds": (0.27, 0.29, 0.185),
            **look.get("paints", {})}[name]
    where = k.xyz(k.new("ShaderNodeTexCoord").outputs["Object"])
    worn = k.xyz(k.attr("Color")["Color"])
    up = k.lerp(k.step(0.0, 0.8, k.m("DIVIDE", where[2], height)), 0.72, 1.12)
    stain = k.lerp(k.noise(k.new("ShaderNodeNewGeometry").outputs["Position"], 2.0), 0.82, 1.14)
    shade = k.m("MULTIPLY", k.m("MULTIPLY", up, stain), k.lerp(k.step(0.2, 0.85, worn[1]), 0.4, 1.0))
    col = k.v("SCALE", tuple(srgb_linear(tone)), scale=shade)
    if name != "weeds":
        col = k.mix(k.m("SUBTRACT", 1.0, worn[0]), col, k.v("ADD", k.v("SCALE", col, scale=1.55), (0.025, 0.028, 0.032)))
    fog_and_out(k, painted(k, col))
    return m


def add_objects():
    """The map objects of --put. Returns their signs, which face whoever looks."""
    signs = []
    for entry in filter(None, opts.get("--put", "").split(";")):
        kind, at = entry.split(":")
        x, z = [float(v) for v in at.split(",")]
        look = META["objects"][kind]
        path = look["glb"]
        if "--models" in opts:
            path = os.path.join(opts["--models"], os.path.basename(path))
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=path)
        new = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
        height = max(o.dimensions.z for o in new)
        for o in new:
            for i, slot in enumerate(o.data.materials):
                o.data.materials[i] = object_material(kind, slot.name.split(".")[0], height)
            local = o.matrix_world.translation.copy() * look["scale"]
            o.rotation_mode = "XYZ"
            o.scale = (look["scale"],) * 3
            o.location = (x + local.x, -z + local.y, ground(x, z) - 0.05 + local.z)
            if o.name.startswith("emblem"):
                signs.append(o)
    return signs


# --- Scatter ---------------------------------------------------------------------------------------------

def lattice(p):
    """vnoise of grass.gdshader."""
    def hsh(x, y):
        q = np.stack([np.mod(x * 0.1031, 1), np.mod(y * 0.1031, 1), np.mod(x * 0.1031, 1)], -1)
        q = q + (q * (q[..., [1, 2, 0]] + 33.33)).sum(-1, keepdims=True)
        return np.mod((q[..., 0] + q[..., 1]) * q[..., 2], 1)
    i = np.floor(p)
    f = p - i
    f = f * f * (3 - 2 * f)
    x, y = i[..., 0], i[..., 1]
    a, b = hsh(x, y), hsh(x + 1, y)
    c, d = hsh(x, y + 1), hsh(x + 1, y + 1)
    return (a + (b - a) * f[..., 0]) * (1 - f[..., 1]) + (c + (d - c) * f[..., 0]) * f[..., 1]


def sample_map(img, xz):
    """Bilinear read of a map with one pixel per sample at world (x, z)."""
    g = np.clip(xz + HALF, 0, N - 1.001)
    i = np.floor(g).astype(int)
    f = (g - i).reshape(g.shape + (1,) * (img.ndim - 2))
    fx, fz = f[..., 0, :] if img.ndim > 2 else f[..., 0], f[..., 1, :] if img.ndim > 2 else f[..., 1]
    x, z = i[..., 0], i[..., 1]
    return (img[z, x] * (1 - fx) + img[z, x + 1] * fx) * (1 - fz) + (img[z + 1, x] * (1 - fx) + img[z + 1, x + 1] * fx) * fz


def grass_layer(n, g, basis, eye, mat):
    """grass.gdshader over one group of patches."""
    u = uniforms("src/client/grass.gdshader")
    v = raw("g%d_v" % n).reshape(-1, 3)
    tone = raw("g%d_c" % n).reshape(-1, 4)
    uv, uv2 = raw("g%d_uv" % n).reshape(-1, 2), raw("g%d_uv2" % n).reshape(-1, 2)
    idx = raw("g%d_i" % n, np.int32).reshape(-1, 3)
    density = raw("density").reshape(N, N)
    splat = raw("splat_a", np.uint8).reshape(N, N, 4) / 255.0

    # work per blade (first vertex of each), then spread over its vertices
    starts = np.concatenate([[0], np.nonzero(np.any(np.diff(uv, axis=0) != 0, axis=1))[0] + 1])
    blade = np.zeros(len(v), int)
    blade[starts[1:]] = 1
    blade = np.cumsum(blade)
    root = np.stack([uv[starts, 0], np.zeros(len(starts)), uv[starts, 1]], -1)
    at = np.einsum("nij,vj->nvi", basis[:, :, :3], root) + basis[:, None, :, 3]
    xz = at[..., [0, 2]]
    dn, ground_ = sample_map(density, xz) * meadow_islands(xz), sample_map(splat, xz)
    rank, r, ph = uv2[starts, 0], tone[starts, 0], tone[starts, 1]
    grows = ss(0, 0.12, dn - rank * 0.9)
    lo, hi = g["params"]["fade_start"], g["params"]["fade_end"]
    mine = lo + (hi - 3.0 - lo) * np.mod(rank * 7.31 + ph, 1.0)
    near = 1 - ss(0, 3.0, np.linalg.norm(at - np.array(eye), axis=-1) - mine)
    size = grows * near * meadow_height(xz, dn)
    tip = meadow_color(xz, ground_[..., 1], ground_[..., 2])
    keep = size > 0.05
    alive = keep[:, blade]
    local = root[blade] + (v - root[blade]) * size[:, blade][..., None]
    t = uv2[:, 1]
    swirl = (lattice(xz * 0.45 + 7.0) * 12.566)[:, blade]
    local[..., 0] += np.cos(swirl) * 0.12 * t * t * size[:, blade]
    local[..., 2] += np.sin(swirl) * 0.12 * t * t * size[:, blade]
    local[..., 0] += 0.8 * 0.5 * 0.16 * t * t * size[:, blade]
    world = np.einsum("nij,nvj->nvi", basis[:, :, :3], local) + basis[:, None, :, 3]
    col = tip[:, blade] * (u["root_light"] + (u["tip_light"] - u["root_light"] + 0.25 * (r[blade] - 0.5)) * t)[None, :, None]
    # Lit as the ground: the patch is sheared along the slope.
    n_ = np.cross(basis[:, :, 2], basis[:, :, 0])
    n_ = np.broadcast_to((n_ / np.linalg.norm(n_, axis=1, keepdims=True))[:, None], world.shape)
    number = np.cumsum(alive.ravel()) - 1
    tris = (idx[None] + np.arange(len(basis))[:, None, None] * len(v))[alive[:, idx[:, 0]]]
    world, col, n_ = world[alive], col[alive], n_[alive]
    ob = mesh_from("scatter_" + g["name"], np.stack([world[:, 0], -world[:, 2], world[:, 1]], -1), number[tris])
    colour_attr(ob, "Col", np.concatenate([col, np.ones((len(col), 1))], 1))
    colour_attr(ob, "Facing", np.concatenate([np.stack([n_[:, 0], -n_[:, 2], n_[:, 1]], -1), np.ones((len(n_), 1))], 1))
    ob.data.materials.append(mat)
    ob.visible_shadow = False
    return len(tris)


def add_scatter(eye):
    m, k = material("grass")
    fog_and_out(k, painted(k, k.attr("Col")["Color"], k.join(0.0, 0.0, 1.0)))
    blades, k = material("blades")
    fog_and_out(k, painted(k, k.attr("Col")["Color"], k.v("NORMALIZE", k.attr("Facing")["Vector"])))
    solid, k = material("stone")
    fog_and_out(k, painted(k, k.attr("Col")["Color"]))
    shown = 0
    for n, g in enumerate(META["groups"]):
        buf = raw("g%d_b" % n).reshape(-1, 16)
        v = raw("g%d_v" % n).reshape(-1, 3)
        c = raw("g%d_c" % n).reshape(-1, 4)[:, :3]
        idx = raw("g%d_i" % n, np.int32).reshape(-1, 3)[:, ::-1]
        if not len(buf):
            continue
        basis = buf[:, :12].reshape(-1, 3, 4)
        dist = np.linalg.norm(basis[:, :, 3] - np.array(eye), axis=1)
        end = g["params"].get("fade_end", g["range"])
        basis, tint, dist = basis[dist < end], buf[dist < end][:, 12:15], dist[dist < end]
        if not len(basis):
            continue
        if g["kind"].startswith("grass"):
            shown += grass_layer(n, g, basis, eye, blades)
            continue
        start = g["params"].get("fade_start", end - 1.0)
        t = np.clip((dist - start) / max(end - start, 0.01), 0, 1)
        fade = 1.0 - t * t * (3 - 2 * t)
        world = np.einsum("nij,vj->nvi", basis[:, :, :3], v) * fade[:, None, None] + basis[:, None, :, 3]
        col = c[None] * tint[:, None]
        co = np.stack([world[..., 0], -world[..., 2], world[..., 1]], -1).reshape(-1, 3)
        tris = (idx[None] + np.arange(len(basis))[:, None, None] * len(v)).reshape(-1, 3)
        ob = mesh_from("scatter_" + g["name"], co, tris)
        rgba = np.ones((len(co), 4), np.float32)
        rgba[:, :3] = col.reshape(-1, 3)
        colour_attr(ob, "Col", rgba)
        ob.data.materials.append(solid if g["kind"] in ("pebble", "debris") else m)
        ob.visible_shadow = False
        shown += len(tris)
    print("[preview] scatter: %d triangles in range" % shown)


# --- Sky and light ---------------------------------------------------------------------------------------

def sky_image(to_sun, w=2048):
    """sky.gdshader as an equirectangular picture (linear)."""
    u = uniforms("src/client/sky.gdshader")
    for key in list(u):
        if key.endswith("_color") or key.startswith("planet_") and isinstance(u[key], list) and key != "planet_dir":
            u[key] = srgb_linear(u[key])
    h = w // 2
    az = (np.arange(w) + 0.5) / w * 2 * math.pi - math.pi
    el = (np.arange(h) + 0.5) / h * math.pi - math.pi / 2
    A, E = np.meshgrid(az, el)
    # Blender's equirect: u = 0.5 looks along +X at azimuth 0 ... direction (cos az, sin az) with u running down
    bx, by, bz = np.cos(E) * np.cos(A), -np.cos(E) * np.sin(A), np.sin(E)
    d = np.stack([bx, bz, -by], -1)  # Godot axes

    def hsh(px, py):
        px, py = np.mod(px * 123.34, 1.0), np.mod(py * 456.21, 1.0)
        dt = px * (px + 45.32) + py * (py + 45.32)
        return np.mod((px + dt) * (py + dt), 1.0)

    def vn(p):
        i = np.floor(p)
        f = p - i
        f = f * f * (3 - 2 * f)
        a, b = hsh(i[..., 0], i[..., 1]), hsh(i[..., 0] + 1, i[..., 1])
        c, e = hsh(i[..., 0], i[..., 1] + 1), hsh(i[..., 0] + 1, i[..., 1] + 1)
        return (a + (b - a) * f[..., 0]) * (1 - f[..., 1]) + (c + (e - c) * f[..., 0]) * f[..., 1]

    def fbm(p):
        s, a = 0.0, 0.5
        for _ in range(5):
            s = s + a * vn(p)
            p = p * 2.03 + np.array([17.0, 9.0])
            a *= 0.5
        return s

    def ss(e0, e1, x):
        t = np.clip((x - e0) / (e1 - e0), 0, 1)
        return t * t * (3 - 2 * t)

    def lerp(a, b, t):
        return a + (b - a) * np.asarray(t)[..., None]

    H = d[..., 1]
    ones = np.ones_like(d)
    col = lerp(ones * u["horizon_color"], ones * u["zenith_color"], np.clip(H, 0, 1) ** 0.5)
    col = lerp(col, ones * u["ground_color"], ss(0.0, 0.25, -H))
    sd = np.array(to_sun) / np.linalg.norm(to_sun)
    pd = np.array([-to_sun[2], 0.0, to_sun[0]])
    pd = pd / np.linalg.norm(pd) * 0.86 + np.array([0, 0.5, 0])
    pd /= np.linalg.norm(pd)
    R = u["planet_radius"]
    ang = np.arccos(np.clip(d @ pd, -1, 1))
    col = col + u["atmosphere_color"] * ((1 - ss(R, R * 1.5, ang)) * 0.28 * ss(-0.05, 0.15, H))[..., None]
    right = np.cross(pd, [0, 1, 0])
    right /= np.linalg.norm(right)
    up = np.cross(right, pd)
    q = np.stack([d @ right, d @ up], -1) / math.sin(R)
    z = np.sqrt(np.clip(1 - (q ** 2).sum(-1), 0, 1))
    n = q[..., :1] * right + q[..., 1:] * up + z[..., None] * pd
    lit = np.clip(n @ sd * 1.1 + 0.08, 0, 1)
    bands = fbm(np.stack([n[..., 0] * 2.2 + n[..., 2] * 1.3, n[..., 1] * 7], -1))
    land = ss(0.5, 0.62, fbm(n[..., :2] * 3.1 + n[..., 2:] * 2 + 5))
    surf = lerp(ones * u["planet_light"], ones * u["planet_land"], land * 0.8)
    surf = lerp(surf, ones * u["planet_light"] * 0.8, bands * 0.4)
    pc = lerp(ones * u["planet_dark"], surf, lit) + u["atmosphere_color"] * ((1 - z) ** 3 * (0.25 + 0.75 * lit))[..., None]
    col = lerp(col, pc, (ang < R) * (1 - ss(R * 0.985, R, ang)) * 0.92)
    sa = np.arccos(np.clip(d @ sd, -1, 1))
    col = col + u["sun_color"] * ((1 - ss(0, 0.05, sa)) * 0.6 + (1 - ss(0, 0.5, sa)) * 0.18)[..., None]
    uv = d[..., [0, 2]] / (np.maximum(H, 0.0) + 0.22)[..., None]
    c = fbm(uv * 0.9 + np.array([3.0, 7.0]))
    cover = ss(1 - u["cloud_cover"], 1.35 - u["cloud_cover"], c)
    cc = lerp(u["cloud_color"] * 0.82 * ones, u["cloud_color"] * ones, ss(0.3, 0.75, c))
    cc = lerp(cc, u["sun_color"] * 0.9 * ones, (1 - ss(0, 0.7, sa)) * 0.35)
    col = lerp(col, cc, np.where(H > 0, cover * 0.72 * ss(0, 0.3, H), 0))
    col = lerp(col, u["horizon_color"] * ones, (1 - ss(0, 0.16, np.abs(H))) * 0.55)
    # What the sky gives a surface facing up and one facing down.
    energy = ambient_energy()
    for side, face in (("up", H), ("down", -H)):
        weight = np.maximum(face, 0) * np.cos(E)
        AMBIENT[side] = energy * (col * weight[..., None]).sum((0, 1)) / weight.sum()
    img = bpy.data.images.new("sky", w, h, float_buffer=True)
    img.colorspace_settings.name = "Linear Rec.709"
    img.pixels.foreach_set(np.concatenate([col, np.ones((h, w, 1))], -1).astype(np.float32).ravel())
    img.pack()


def ambient_energy():
    if "ambient_energy" in AIR:
        return AIR["ambient_energy"]
    return float(re.search(r"ambient_light_energy = ([\d.]+)", open(os.path.join(ROOT, "src/game/level.gd")).read()).group(1))


def add_light(scene):
    from mathutils import Vector
    sun = bpy.data.lights.new("sun", "SUN")
    sun.color = srgb_linear(LV["SUN_COLOR"])
    sun.energy = LV["SUN_ENERGY"] * math.pi / 1.0
    sun.angle = 0.01
    so = bpy.data.objects.new("sun", sun)
    so.rotation_mode = "QUATERNION"
    s = to_sun()
    so.rotation_quaternion = Vector((s[0], -s[2], s[1])).to_track_quat("Z", "Y")
    scene.collection.objects.link(so)
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    k = Nodes(world.node_tree)
    world.node_tree.nodes.clear()
    env = k.new("ShaderNodeTexEnvironment")
    env.image = bpy.data.images["sky"]
    lit, seen = k.new("ShaderNodeBackground"), k.new("ShaderNodeBackground")
    k.put(lit.inputs[0], env.outputs[0])
    lit.inputs[1].default_value = ambient_energy()
    k.put(seen.inputs[0], k.mix(0.5 * LV["FOG_MAX"], env.outputs[0], srgb_linear(LV["FOG_COLOR"])))
    mix = k.new("ShaderNodeMixShader")
    k.put(mix.inputs[0], k.new("ShaderNodeLightPath").outputs["Is Camera Ray"])
    world.node_tree.links.new(lit.outputs[0], mix.inputs[1])
    world.node_tree.links.new(seen.outputs[0], mix.inputs[2])
    out = k.new("ShaderNodeOutputWorld")
    world.node_tree.links.new(mix.outputs[0], out.inputs[0])
    scene.world = world


def grade(path):
    """The colour adjustments of the environment (saturation, contrast, cool tint) and a soft glow."""
    if "saturation" in AIR:
        sat, con, tint = AIR["saturation"], AIR["contrast"], AIR["tint"]
    else:
        text = open(os.path.join(ROOT, "src/game/level.gd")).read()
        sat = float(re.search(r"adjustment_saturation = ([\d.]+)", text).group(1))
        con = float(re.search(r"adjustment_contrast = ([\d.]+)", text).group(1))
        tint = [float(v) for v in re.search(r"set_color\(1, Color\(([^)]+)\)", text).group(1).split(",")]
    img = bpy.data.images.load(path)
    w, h = img.size
    px = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    c = px[..., :3]
    c = (c - 0.5) * con + 0.5
    c = c.mean(-1, keepdims=True) * (1 - sat) + c * sat
    px[..., :3] = np.clip(c * np.array(tint), 0, 1)
    img.pixels.foreach_set(px.ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()


def main():
    from mathutils import Vector
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.taa_render_samples = int(opts.get("--samples", "24"))
    scene.view_settings.view_transform = "AgX"
    w, h = map(int, opts.get("--size", "1280x720").split("x"))
    scene.render.resolution_x, scene.render.resolution_y = w, h
    sky_image(to_sun())
    add_terrain()
    add_far_ground()
    add_tide()
    add_props()
    signs = add_objects()
    add_light(scene)
    cam = bpy.data.cameras.new("cam")
    cam.clip_end = 6000
    cam.sensor_fit = "VERTICAL"
    cam.angle = math.radians(float(opts.get("--fov", "70")))
    co = bpy.data.objects.new("cam", cam)
    scene.collection.objects.link(co)
    scene.camera = co
    shots = [s.split(":") for s in opts["--shots"].split(";")] if "--shots" in opts else [["", opts["--eye"], opts["--look"]]]
    for name, eye, look in shots:
        e, l = [[float(v) for v in s.split(",")] for s in (eye, look)]
        ey = ground(e[0], e[1]) + (e[2] if len(e) > 2 else 2.4)
        ly = ground(l[0], l[1]) + (l[2] if len(l) > 2 else 1.5)
        for o in [o for o in bpy.data.objects if o.name.startswith("scatter_")]:
            bpy.data.objects.remove(o, do_unlink=True)
        add_scatter((e[0], ey, e[1]))
        co.location = (e[0], -e[1], ey)
        for o in signs:
            o.rotation_euler = (0, 0, math.atan2(co.location.y - o.location.y, co.location.x - o.location.x) + math.pi / 2)
        co.rotation_euler = (Vector((l[0], -l[1], ly)) - co.location).to_track_quat("-Z", "Y").to_euler()
        path = os.path.join(opts["--out"], name + ".png") if name else opts["--out"]
        scene.render.filepath = os.path.abspath(path)
        bpy.ops.render.render(write_still=True)
        grade(scene.render.filepath)
        print("[preview] %s" % path)


main()
