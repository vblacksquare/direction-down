"""Animations of the wisp (wisp() in build_models.py): "idle", "move", "attack" and "appear", baked into a vertex
animation texture (see ANIMATION.md). build_models.py calls animate() when it builds the wisp.

The wisp is one lumpy glowing ball, so it is deformed by a light armature: a body bone that bobs, leans and
swells, a short bone chain in every flame and in the tail, and one bone per loose spark. Weights are smooth
by distance from the body's core, so nothing tears. The face (mouth, blink) uses shape keys that keep the
eyes and mouth lying on the curved surface.

Rig space: the wisp faces +Y, up is +Z, its lowest spark rests on the origin.
"""

import math

import bpy
from mathutils import Euler, Vector
from mathutils.bvhtree import BVHTree

import vat

FPS = 30
# clip -> (frames, loops). A looping clip of N frames repeats after frame N - 1; a one-shot clip starts and
# ends in the pose of idle's first frame.
# "appear": a spark that flares into its flame; its length is how long the wisp takes to come into the world.
CLIPS = {"idle": (48, True), "move": (24, True), "attack": (30, False), "appear": (27, False)}
# The frame of "attack" on which the fireball leaves the mouth.
RELEASE_FRAME = 12

BODY_CENTRE = Vector((0.0, 0.0, 0.55))
# The balls of the clot itself: what sticks out of them is flame or tail and follows a chain.
CORE = (((0.0, 0.0, 0.55), 0.23), ((0.1, 0.06, 0.6), 0.15), ((-0.1, 0.06, 0.6), 0.15), ((0.0, -0.08, 0.68), 0.17),
        ((0.09, -0.04, 0.44), 0.13), ((-0.1, -0.03, 0.45), 0.13))
# name -> joints from the root in the clot to the tip (the metaball capsules of wisp()).
CHAINS = {
    "crest": ((0.0, -0.05, 0.74), (0.0, -0.17, 0.95), (0.0, -0.27, 1.07), (0.0, -0.38, 1.18)),
    "flame_r": ((0.1, -0.02, 0.69), (0.17, -0.1, 0.81), (0.23, -0.19, 0.92), (0.29, -0.29, 1.01)),
    "flame_l": ((-0.1, -0.02, 0.69), (-0.17, -0.1, 0.81), (-0.23, -0.19, 0.92), (-0.29, -0.29, 1.01)),
    "tuft": ((0.045, 0.085, 0.72), (0.06, 0.05, 0.82), (0.07, 0.02, 0.92)),
    "tail": ((0.0, -0.05, 0.43), (0.0, -0.11, 0.31), (0.0, -0.17, 0.2), (0.0, -0.23, 0.08)),
}
EYE_X, EYE_Z = 0.09, 0.62
MOUTH_Z = 0.48


def _ss(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


# ---------------------------------------------------------------- the mesh's parts

def _components(me):
    """Connected parts of the mesh: lists of vertex indices."""
    near = [[] for _ in me.vertices]
    for e in me.edges:
        a, b = e.vertices
        near[a].append(b)
        near[b].append(a)
    seen, parts = set(), []
    for v in range(len(me.vertices)):
        if v in seen:
            continue
        seen.add(v)
        stack, part = [v], []
        while stack:
            a = stack.pop()
            part.append(a)
            for b in near[a]:
                if b not in seen:
                    seen.add(b)
                    stack.append(b)
        parts.append(part)
    return parts


def _parts(me):
    """Sorts the connected parts into the clot, the eyes, the mouth, the flame tips and the sparks."""
    parts = _components(me)
    out = {"sparks": [], "tips": [], "eyes": []}
    out["clot"] = max(parts, key=len)
    for part in parts:
        if part is out["clot"]:
            continue
        mats = {me.materials[p.material_index].name for p in me.polygons if p.vertices[0] in set(part)}
        centre = sum((me.vertices[i].co for i in part), Vector()) / len(part)
        if "coal" in mats:
            if centre.z > 0.55:
                out["eyes"].append(part)
            else:
                out["mouth"] = part
        elif "ember" in mats:
            out["tips"].append((part, centre))
        else:
            out["sparks"].append((part, centre))
    out["sparks"].sort(key=lambda s: s[1].z)
    return out


# ---------------------------------------------------------------- skeleton and weights

def _make_rig(parts):
    arm = bpy.data.armatures.new("wisp_bones")
    rig = bpy.data.objects.new("wisp_armature", arm)
    bpy.context.scene.collection.objects.link(rig)
    for o in bpy.context.scene.objects:
        o.select_set(o == rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")

    def bone(name, head, tail, parent=None, connect=False, scale="FULL"):
        b = arm.edit_bones.new(name)
        b.head, b.tail = head, tail
        b.roll = 0.0
        if parent:
            b.parent = arm.edit_bones[parent]
            b.use_connect = connect
        b.inherit_scale = scale
        return b

    bone("root", (0, 0, 0), (0, 0, 0.1))
    bone("body", BODY_CENTRE, BODY_CENTRE + Vector((0, 0, 0.2)), "root")
    for name, joints in CHAINS.items():
        parent = "body"
        for j in range(len(joints) - 1):
            bone("%s_%d" % (name, j), joints[j], joints[j + 1], parent, j > 0, "FULL" if j == 0 else "NONE")
            parent = "%s_%d" % (name, j)
    for i, (_part, c) in enumerate(parts["sparks"]):
        bone("spark_%d" % i, c, c + Vector((0, 0, 0.05)), "root")
    for _part, c in parts["tips"]:
        side = "r" if c.x > 0 else "l"
        bone("tip_" + side, c, c + Vector((0, 0, 0.05)), "flame_%s_2" % side, False, "NONE")
    bpy.ops.object.mode_set(mode="OBJECT")
    for b in rig.pose.bones:
        b.rotation_mode = "QUATERNION"
    return rig


def _along(point, joints):
    """(distance from the chain's line, position along it in segments) of the nearest point of the chain."""
    best = (1e9, 0.0)
    for j in range(len(joints) - 1):
        a, b = Vector(joints[j]), Vector(joints[j + 1])
        d = b - a
        t = max(0.0, min(1.0, (point - a).dot(d) / d.length_squared))
        r = (point - a - d * t).length
        if r < best[0]:
            best = (r, j + t)
    return best


def _clot_weights(co):
    """bone -> weight of a vertex of the clot."""
    out = min((co - Vector(c)).length - r for c, r in CORE)  # how far it sticks out of the ball
    free = _ss(-0.015, 0.09, out)
    if free <= 0.0:
        return {"body": 1.0}
    near = {name: _along(co, joints) for name, joints in CHAINS.items()}
    pull = {name: 1.0 / (r + 0.012) ** 6 for name, (r, _s) in near.items()}
    total = sum(pull.values())
    weights = {"body": 1.0 - free}
    for name, p in pull.items():
        share = free * p / total
        if share < 0.002:
            continue
        s = near[name][1]
        bones = len(CHAINS[name]) - 1
        # Blend between neighbouring bones across the joint: bone j holds the middle of segment j.
        x = max(0.0, min(bones - 1.0, s - 0.5))
        j = int(x)
        f = _ss(0.0, 1.0, x - j)
        weights["%s_%d" % (name, j)] = weights.get("%s_%d" % (name, j), 0.0) + share * (1.0 - f)
        if f > 0.0:
            k = "%s_%d" % (name, j + 1)
            weights[k] = weights.get(k, 0.0) + share * f
    return weights


def _skin(obj, rig, parts):
    groups = {b.name: obj.vertex_groups.new(name=b.name) for b in rig.data.bones}
    me = obj.data
    for i in parts["clot"]:
        for name, w in _clot_weights(me.vertices[i].co).items():
            groups[name].add([i], w, "REPLACE")
    for part in parts["eyes"] + [parts["mouth"]]:
        groups["body"].add(part, 1.0, "REPLACE")
    for k, (part, _c) in enumerate(parts["sparks"]):
        groups["spark_%d" % k].add(part, 1.0, "REPLACE")
    for part, c in parts["tips"]:
        groups["tip_r" if c.x > 0 else "tip_l"].add(part, 1.0, "REPLACE")
    obj.parent = rig
    obj.modifiers.new("armature", "ARMATURE").object = rig


# ---------------------------------------------------------------- face shape keys

def _face_keys(obj, parts):
    """Shape keys "open" (1 = mouth wide open), "purse" (1 = mouth drawn small) and "blink" (1 = eyes shut,
    below 0 = wide). The features slide along the clot's surface, so a wide mouth neither floats off the ball
    nor sinks into it."""
    me = obj.data
    clot = set(parts["clot"])
    faces = [list(p.vertices) for p in me.polygons if p.vertices[0] in clot]
    tree = BVHTree.FromPolygons([v.co for v in me.vertices], faces)

    def surface(x, z):
        hit, normal = tree.ray_cast(Vector((x, 1.0, z)), Vector((0, -1, 0)))[:2]
        return (hit, normal) if hit else (Vector((x, 0.2, z)), Vector((0, 1, 0)))

    def slide(co, x, z, keep=1.0):
        """co moved to (x, z) on the face, at the same height above the surface (times keep)."""
        hit, normal = surface(co.x, co.z)
        height = (co - hit).dot(normal) * keep
        hit, normal = surface(x, z)
        return hit + normal * height

    obj.shape_key_add(name="Basis", from_mix=False)
    opened = obj.shape_key_add(name="open", from_mix=False)
    purse = obj.shape_key_add(name="purse", from_mix=False)
    mouth = sum((me.vertices[i].co for i in parts["mouth"]), Vector()) / len(parts["mouth"])
    for i in parts["mouth"]:
        co = me.vertices[i].co
        dx, dz = co.x - mouth.x, co.z - mouth.z
        opened.data[i].co = slide(co, mouth.x + dx * 1.25, mouth.z - 0.008 + dz * 2.1, keep=0.6)
        opened.data[i].co.y += 0.008
        purse.data[i].co = slide(co, mouth.x + dx * 0.55, mouth.z + 0.006 + dz * 0.7)
    blink = obj.shape_key_add(name="blink", from_mix=False)
    blink.slider_min = -0.3
    for part in parts["eyes"]:
        c = sum((me.vertices[i].co for i in part), Vector()) / len(part)
        side = 1 if c.x > 0 else -1
        tilt = math.radians(25)  # the eyes slant down towards the nose
        up = Vector((-side * math.sin(tilt), 0.0, math.cos(tilt)))
        for i in part:
            co = me.vertices[i].co
            flat = co - up * (co - c).dot(up) * 0.84
            blink.data[i].co = slide(co, flat.x, flat.z)


def rig_wisp(obj):
    parts = _parts(obj.data)
    rig = _make_rig(parts)
    _face_keys(obj, parts)
    _skin(obj, rig, parts)
    return rig, parts


# ---------------------------------------------------------------- posing

class Pose:
    """What one frame does. Offsets and turns are in rig space, relative to the parent's pose."""

    def __init__(self):
        self.move = {}  # bone -> Vector
        self.turn = {}  # bone -> [pitch, roll] degrees: pitch > 0 bends an upright flame back, roll > 0 to +X
        self.size = {}  # bone -> (across, along the bone); "body" takes (x, y, z) of the rig
        self.drip = {}  # tail spark -> offset from the tail's posed tip
        self.mouth = 0.0  # 1 = wide open, -1 = pursed
        self.blink = 0.0

    def add_turn(self, bone, pitch=0.0, roll=0.0):
        t = self.turn.setdefault(bone, [0.0, 0.0])
        t[0] += pitch
        t[1] += roll


def _wave(t, cycles, phase=0.0):
    """A sine that closes the loop: `cycles` whole waves over t = 0..1; phase in turns."""
    return math.sin(2 * math.pi * (cycles * t + phase))


# Per chain: (phase, bend back-and-forth in degrees, sideways, licking stretch).
FLICKER = {"crest": (0.0, 9.0, 8.0, 0.16), "flame_r": (0.37, 8.0, 9.0, 0.18), "flame_l": (0.71, 8.0, 9.0, 0.18),
           "tuft": (0.18, 12.0, 10.0, 0.24)}


def _flicker(p, t, slow, fast, bend=1.0, lick=1.0):
    """Flames wave from root to tip (each joint lags behind the one below) and lick upwards."""
    for name, (phase, back, side, stretch) in FLICKER.items():
        for j in range(len(CHAINS[name]) - 1):
            bone = "%s_%d" % (name, j)
            grow = 0.55 + 0.35 * j
            p.add_turn(bone, bend * back * grow * (0.7 * _wave(t, slow, phase - 0.17 * j)
                                                  + 0.3 * _wave(t, fast, phase * 2 - 0.23 * j)),
                       bend * side * grow * _wave(t, slow, phase + 0.25 - 0.2 * j))
            k = 1.0 + lick * stretch * (0.65 * _wave(t, fast, phase - 0.3 * j) + 0.35 * _wave(t, fast + 1, phase * 3))
            across, along = p.size.get(bone, (1.0, 1.0))
            p.size[bone] = (across / math.sqrt(k), along * k)


def _tail(p, t, cycles, sway, trail=0.0):
    for j in range(3):
        p.add_turn("tail_%d" % j, trail + sway * 0.45 * _wave(t, cycles, 0.3 - 0.2 * j),
                   sway * _wave(t, cycles, -0.18 * j))


def _sparks(p, t, fall, back, orbit):
    """The three sparks under the tail drip from its tip and shrink away, one after another; the two at the
    sides circle where they are."""
    for i in range(3):
        u = (t + i / 3.0) % 1.0
        # Born at the tail's tip, falling and drifting back; gone before it starts again.
        born = Vector((0.035 * math.sin(7.0 * i + 1), -0.02, 0.02))
        pos = born + Vector((0.03 * math.sin(2 * math.pi * (u + i / 3.0)), -back * u, -fall * u * u - 0.03 * u))
        s = _ss(0.0, 0.2, u) * (1.0 - _ss(0.55, 0.94, u)) * 1.15
        if s < 0.45:  # shrunk to nothing, not to a speck: the outline would draw that as a dark dot
            s = 0.0
        p.drip["spark_%d" % i] = pos
        p.size["spark_%d" % i] = (s, s)
    for i in (3, 4):
        ph = 0.5 * (i - 3)
        p.move["spark_%d" % i] = Vector((orbit * _wave(t, 1, ph + 0.25), orbit * 1.3 * _wave(t, 1, ph),
                                         orbit * 1.6 * _wave(t, 2, ph)))
        s = 1.0 + 0.3 * _wave(t, 3, ph)
        p.size["spark_%d" % i] = (s, s)
    for k, side in enumerate(("r", "l")):
        x = 1 if side == "r" else -1
        p.move["tip_" + side] = Vector((x * 0.012 * _wave(t, 3, 0.4 * k), -0.01 - 0.015 * _wave(t, 2, 0.3 * k),
                                        0.02 * _wave(t, 3, 0.5 * k + 0.25)))
        s = 1.0 + 0.3 * _wave(t, 4, 0.35 * k)
        p.size["tip_" + side] = (s, s)


def idle(t):
    p = Pose()
    p.move["body"] = Vector((0.0, 0.0, 0.035 * _wave(t, 1)))
    breathe = 0.022 * _wave(t, 2, 0.1)
    p.size["body"] = (1.0 + breathe, 1.0 + breathe, 1.0 - breathe)
    p.add_turn("body", -2.0 * _wave(t, 1, 0.2), 2.5 * _wave(t, 1, 0.55))
    _flicker(p, t, 2, 3)
    _tail(p, t, 1, 14.0)
    _sparks(p, t, 0.1, 0.03, 0.025)
    p.blink = _ss(0.64, 0.69, t) * (1.0 - _ss(0.73, 0.79, t))
    p.mouth = 0.07 * _wave(t, 2, 0.35)
    return p


def move(t):
    p = Pose()
    p.move["body"] = Vector((0.0, 0.02, 0.022 * _wave(t, 1)))
    stretch = 0.02 * _wave(t, 2)
    p.size["body"] = (0.97 - stretch, 1.04 + stretch, 1.0 - stretch * 0.5)
    p.add_turn("body", -17.0 - 2.0 * _wave(t, 1, 0.25), 3.0 * _wave(t, 1))  # nose down, into the flight
    for name in FLICKER:  # flames stream back and grow long
        for j in range(len(CHAINS[name]) - 1):
            bone = "%s_%d" % (name, j)
            p.add_turn(bone, (19.0, 14.0, 10.0)[j] + (8.0 if name == "tuft" and j == 0 else 0.0))
            p.size[bone] = (0.93, 1.16)
    _flicker(p, t, 2, 3, bend=0.75, lick=0.8)
    _tail(p, t, 2, 7.0, trail=-9.0)
    p.size["tail_1"] = (0.93, 1.14)
    p.size["tail_2"] = (0.9, 1.2)
    _sparks(p, t, 0.04, 0.2, 0.03)
    for i in (3, 4):
        p.move["spark_%d" % i].y -= 0.07
    p.blink = 0.15
    p.mouth = 0.04 * _wave(t, 2)
    return p


def _curve(keys, t):
    """Smooth interpolation through (time, value) keys."""
    if t <= keys[0][0]:
        return keys[0][1]
    for (t0, v0), (t1, v1) in zip(keys, keys[1:]):
        if t <= t1:
            return v0 + (v1 - v0) * _ss(t0, t1, t)
    return keys[-1][1]


def attack(t):
    """Inhale (swell, squint), lurch and spit on RELEASE_FRAME, recoil, settle. t = 0 and t = 1 are the pose
    of idle(0)."""
    frames = CLIPS["attack"][0] - 1
    f = t * frames

    def c(*keys):
        return _curve(keys, f)

    r = RELEASE_FRAME
    p = idle(0.0)
    base_body = p.size["body"]
    # Flames keep flickering through it; whole cycles, so both ends match idle(0).
    p.turn, p.size = {"body": p.turn["body"]}, {}
    _flicker(p, t, 2, 4, bend=c((0, 1.0), (r - 2, 0.6), (r + 5, 1.3), (frames, 1.0)))
    _tail(p, t, 2, 14.0)
    _sparks(p, t, 0.1, 0.03, 0.025)

    lurch = c((0, 0.0), (8, -0.07), (10, -0.08), (r, 0.15), (r + 2, 0.1), (r + 6, -0.06), (23, 0.01), (frames, 0.0))
    rise = c((0, 0.0), (9, 0.04), (r, -0.02), (r + 5, 0.02), (frames, 0.0))
    p.move["body"] += Vector((0.0, lurch, rise))
    puff = c((0, 0.0), (8, 0.15), (10, 0.18), (r, -0.02), (r + 3, -0.07), (r + 7, 0.03), (24, -0.012), (frames, 0.0))
    reach = c((0, 0.0), (10, -0.06), (r, 0.2), (r + 3, -0.02), (r + 7, 0.0), (frames, 0.0))
    p.size["body"] = (base_body[0] + puff - reach * 0.35, base_body[1] + puff * 0.6 + reach,
                      base_body[2] + puff - reach * 0.35)
    p.add_turn("body", c((0, 0.0), (9, 14.0), (r, -11.0), (r + 2, -8.0), (r + 6, 11.0), (23, -3.0), (frames, 0.0)))

    bend = c((0, 0.0), (9, -9.0), (r, 14.0), (r + 3, 22.0), (r + 7, -10.0), (23, 4.0), (frames, 0.0))
    grow = c((0, 0.0), (9, -0.18), (r, 0.2), (r + 3, 0.3), (r + 7, -0.06), (frames, 0.0))
    for name in FLICKER:
        for j in range(len(CHAINS[name]) - 1):
            bone = "%s_%d" % (name, j)
            p.add_turn(bone, bend * (1.0, 0.8, 0.6)[j])
            across, along = p.size.get(bone, (1.0, 1.0))
            p.size[bone] = (across / math.sqrt(1.0 + grow), along * (1.0 + grow))
    for j in range(3):
        p.add_turn("tail_%d" % j, c((0, 0.0), (9, 8.0), (r, -10.0), (r + 4, -5.0), (r + 8, 8.0), (frames, 0.0)))

    p.mouth = c((0, idle(0.0).mouth), (6, -0.85), (10, -1.0), (r - 1, 0.65), (r, 1.0), (r + 2, 0.92),
                (r + 7, 0.3), (24, -0.1), (frames, idle(0.0).mouth))
    p.blink = c((0, 0.0), (7, 0.62), (10, 0.72), (r, -0.25), (r + 3, -0.1), (r + 7, 0.7), (r + 11, 0.3),
                (frames, 0.0))
    return p



def appear(t):
    """A spark in the air: it wavers, flares up past its size, the flames licking high, and draws together into the
    wisp, which opens its eyes. t = 1 is the pose of idle(0)."""
    def c(*keys):
        return _curve(keys, t)

    p = idle(0.0)
    base_body = p.size["body"]
    p.turn, p.size = {"body": p.turn["body"]}, {}
    flare = c((0.0, 0.25), (0.45, 2.0), (0.7, 1.5), (1.0, 1.0))
    _flicker(p, t, 3, 5, bend=flare, lick=flare)
    _tail(p, t, 2, 14.0)
    _sparks(p, t, 0.1, 0.03, 0.025)

    clot = c((0.0, 0.07), (0.1, 0.17), (0.17, 0.1), (0.26, 0.22), (0.34, 0.17), (0.56, 1.24), (0.72, 0.9),
             (0.86, 1.05), (1.0, 1.0))
    # Tall as it flares, then squat as it draws itself together.
    tall = c((0.0, 1.0), (0.34, 1.0), (0.52, 1.35), (0.72, 0.9), (0.88, 1.04), (1.0, 1.0))
    p.size["body"] = (base_body[0] * clot / math.sqrt(tall), base_body[1] * clot / math.sqrt(tall),
                      base_body[2] * clot * tall)
    p.move["body"] = p.move["body"] + Vector((0.02 * math.sin(33.0 * t) * (1.0 - _ss(0.3, 0.55, t)), 0.0,
                                              c((0.0, -0.06), (0.34, -0.08), (0.58, 0.09), (0.8, -0.025), (1.0, 0.0))))
    # The flames' outer joints do not inherit the body's size: theirs grows and shrinks of its own.
    flame = c((0.0, 0.0), (0.3, 0.1), (0.55, 1.3), (0.72, 1.05), (1.0, 1.0))
    lick = c((0.0, 1.0), (0.4, 1.0), (0.56, 1.7), (0.75, 0.85), (1.0, 1.0))
    for name in FLICKER:
        for j in range(len(CHAINS[name]) - 1):
            bone = "%s_%d" % (name, j)
            own = flame if j else 1.0
            across, along = p.size.get(bone, (1.0, 1.0))
            p.size[bone] = (across * own, along * own * (lick if j else 1.0 + (lick - 1.0) * 0.5))
    for j in (1, 2):
        p.size["tail_%d" % j] = (flame, flame)
    shown = _ss(0.45, 0.7, t)
    for side in ("r", "l"):
        across, along = p.size["tip_" + side]
        p.size["tip_" + side] = (across * shown, along * shown)
    # The loose sparks fly out of the flare and take their places.
    out = _ss(0.36, 0.6, t)
    thrown = 1.0 + 1.4 * math.sin(math.pi * _ss(0.4, 0.95, t))
    for i in range(5):
        across, along = p.size["spark_%d" % i]
        p.size["spark_%d" % i] = (across * out, along * out)
    for i in (3, 4):
        side = 1.0 if i == 3 else -1.0
        p.move["spark_%d" % i] = p.move["spark_%d" % i] * thrown \
            + Vector((side * 0.16, -0.03, 0.1 * (i - 3))) * (thrown - 1.0)
    p.mouth = c((0.0, -0.6), (0.6, -0.8), (0.74, 0.7), (0.86, 0.3), (1.0, idle(0.0).mouth))
    p.blink = c((0.0, 1.0), (0.62, 1.0), (0.72, -0.25), (0.82, 0.0), (1.0, 0.0))
    return p


def apply(rig, obj, p):
    """Poses the rig and sets the face's shape keys."""
    for bone in rig.pose.bones:
        rest = bone.bone.matrix_local.to_quaternion()
        inv = rest.inverted()
        pitch, roll = p.turn.get(bone.name, (0.0, 0.0))
        # Rig space: positive pitch turns +Z towards -Y (back), positive roll turns +Z towards +X.
        q = Euler((math.radians(pitch), math.radians(roll), 0.0)).to_quaternion()
        if bone.name.startswith("tail"):  # hangs down: mirror, so that roll > 0 still swings it to +X
            q = Euler((math.radians(pitch), math.radians(-roll), 0.0)).to_quaternion()
        bone.rotation_quaternion = inv @ q @ rest
        bone.location = inv @ p.move.get(bone.name, Vector())
        size = p.size.get(bone.name)
        if size is None:
            bone.scale = (1.0, 1.0, 1.0)
        elif bone.name == "body":
            bone.scale = (size[0], size[2], size[1])  # an upright bone's Y is up, its Z is back
        else:
            bone.scale = (size[0], size[1], size[0])
    keys = obj.data.shape_keys.key_blocks
    keys["open"].value = max(0.0, p.mouth)
    keys["purse"].value = max(0.0, -p.mouth)
    keys["blink"].value = p.blink
    if p.drip:  # the tail is posed now: hang the sparks off its tip
        bpy.context.view_layer.update()
        tip = rig.pose.bones["tail_2"].tail.copy()
        for name, offset in p.drip.items():
            bone = rig.pose.bones[name]
            bone.location = bone.bone.matrix_local.to_quaternion().inverted() @ (tip + offset - bone.bone.head_local)


# ---------------------------------------------------------------- baking

def animate(obj, out_dir):
    """obj: the assembled static wisp in its rest pose. Rigs it and bakes the clips."""
    rig, parts = rig_wisp(obj)

    def clip(name, pose):
        frames, loops = CLIPS[name]
        seconds = (frames if loops else frames - 1) / FPS
        return vat.Clip(name, seconds, lambda t: apply(rig, obj, pose((t / seconds) % 1.0 if loops else t / seconds)),
                        loop=loops)

    def mouth():  # just in front of the open mouth
        posed = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
        centre = sum((posed.vertices[i].co for i in parts["mouth"]), Vector()) / len(parts["mouth"])
        return centre + Vector((0.0, 0.06, 0.0))

    vat.bake_vat(obj, [clip("idle", idle), clip("move", move), clip("attack", attack),
                       clip("appear", appear)], out_dir,
                 sockets=[vat.Socket("mouth", "attack", RELEASE_FRAME / FPS, mouth)], fps=FPS)
