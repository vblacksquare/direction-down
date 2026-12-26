"""The dry pincertail (salt_fauna.py), baked by vat.py.

Body, claws and legs are rigid parts on bones. The tail is not: its rings, its gut and the pincer are laid along a
spline again in every pose, so that it can draw back high over the crab and then throw itself six metres ahead,
stretching as it goes. Blender space: front +Y, up +Z.

Clips: idle, move, attack (a nip with the little claws), sting (the tail draws back and slams the pincer down far
ahead; its socket is the blow), sting_loop (stuck in the crust, tugging), sting_end (torn free), appear (heaves up out
of the crust, tail first) and death.
"""

import math

import numpy as np
from mathutils import Matrix, Vector

import army
import salt_fauna
import salt_kit as salt
import vat
from army_anim import IDLE_FPS, _keys, _move, _root, _turn, _weights

# The tail's control points (y, z) in the poses it is thrown through; salt_fauna.TAIL is the one it rests in.
REAR = [(-0.3, 0.48), (-0.92, 0.8), (-1.46, 1.42), (-1.74, 2.18), (-1.66, 2.96), (-1.24, 3.5), (-0.66, 3.66),
        (-0.22, 3.48), (-0.02, 3.12)]
STRIKE = [(-0.3, 0.48), (-0.6, 1.02), (-0.34, 1.72), (0.6, 2.3), (1.9, 2.52), (3.2, 2.42), (4.3, 2.04),
          (5.02, 1.5), (5.24, 0.92)]
TORN = [(-0.3, 0.48), (-0.72, 1.0), (-0.78, 1.8), (-0.05, 2.62), (0.95, 2.9), (1.95, 2.78), (2.6, 2.42),
        (2.92, 2.02), (3.02, 1.62)]
LIMP = [(-0.3, 0.42), (-0.8, 0.52), (-1.28, 0.42), (-1.66, 0.3), (-2.04, 0.24), (-2.44, 0.24), (-2.8, 0.26),
        (-3.1, 0.34), (-3.3, 0.55)]


def _tail(shape, sway=0.0):
    """The offsets that bend the resting tail into `shape`; sway bends it sideways, more towards the end."""
    out = {}
    for i, ((y, z), rest) in enumerate(zip(shape, salt_fauna.TAIL)):
        out["y%d" % i] = y - rest[1]
        out["z%d" % i] = z - rest[2]
        out["x%d" % i] = sway * (i / 8.0) ** 2
    return out


def _with(*parts, **more):
    out = {}
    for part in parts:
        out.update(part)
    out.update(more)
    return out


class Tail:
    """Remembers where every vertex of the tail sits along the resting line, and lays them along another one."""

    def __init__(self, obj, joints):
        self.rest = salt.Spline(salt_fauna.TAIL)
        self.joints = joints
        mesh = obj.data
        self.co = np.empty(len(mesh.vertices) * 3, dtype=np.float32)
        mesh.vertices.foreach_get("co", self.co)
        self.co = self.co.reshape(-1, 3)
        self.verts = []  # (vertex, kind, arc length, position in the frame there)
        bones = army.RIGS[obj.name]["bones"]
        tags = mesh.attributes["bone"].data
        for v in mesh.vertices:
            kind = bones[tags[v.index].value - 1]
            if not kind.startswith(("tail_", "core", "wrist", "jaw_")):
                continue
            if kind.startswith("tail_"):
                s = joints[kind].x
            elif kind == "core":
                s = self.rest.nearest(v.co)
            else:
                s = self.rest.length
            self.verts.append((v.index, kind, s, v.co.copy()))
        self.frames = {}
        self.local = [None if kind.startswith("jaw_") else self._frame(self.rest, s).inverted() @ co
                      for _, kind, s, co in self.verts]

    def _frame(self, line, s):
        return line.matrix(s)

    def lay(self, obj, p, body, root):
        points = [(p.get("x%d" % i, 0.0), y + p.get("y%d" % i, 0.0), z + p.get("z%d" % i, 0.0))
                  for i, (_, y, z) in enumerate(salt_fauna.TAIL)]
        line = salt.Spline(points)
        stretch = line.length / self.rest.length
        world = root @ body
        rest_end = self._frame(self.rest, self.rest.length).inverted()
        frames = {}
        co = self.co.copy()
        for n, (index, kind, s, at) in enumerate(self.verts):
            key = round(s, 3)
            if key not in frames:
                frames[key] = self._frame(line, s * stretch)
            local = self.local[n]
            if kind.startswith("jaw_"):
                side = -1.0 if kind.endswith("l") else 1.0
                pivot = self.joints[kind]
                opened = Matrix.Translation(pivot) @ Matrix.Rotation(-side * p.get("jaw", 0.0), 4, "Y") \
                    @ Matrix.Translation(-pivot)
                local = rest_end @ (opened @ at)
            elif kind.startswith("tail_") and stretch > 1.0:
                # the rings lengthen a little with the tail, so the gaps between them stay small
                local = Vector((local.x, local.y, local.z * stretch ** 0.7))
            co[index] = world @ (frames[key] @ local)
        obj.data.vertices.foreach_set("co", co.ravel())
        obj.data.update()


def animate(obj, out_dir):
    joints = army.RIGS[obj.name]["joints"]
    armature = vat.rig(obj, _weights(obj, obj.name))
    bones = set(army.RIGS[obj.name]["bones"])
    tail = Tail(obj, joints)

    def put(bone, matrix, root):
        if bone in bones:
            vat.set_bone(armature, bone, root @ matrix)

    def apply(p):
        root = _root(p)
        core = joints["core"]
        body = _move(y=p.get("lunge", 0.0), z=p.get("bob", 0.0)) @ _turn(core, p.get("pitch", 0.0), p.get("roll", 0.0),
                                                                          p.get("yaw", 0.0))
        put("body", body, root)
        for side, s in (("l", -1.0), ("r", 1.0)):
            upper = body @ _turn(joints["shoulder_" + side], p.get("arm", 0.0), 0.0, -s * p.get("spread", 0.0))
            put("arm_" + side, upper, root)
            put("fore_" + side, upper @ _turn(joints["elbow_" + side], p.get("fore", 0.0), 0.0,
                                              s * p.get("close", 0.0)), root)
            for n in range(3):
                key = "%d_%s" % (n, side)
                lift = p.get("lift_" + key, 0.0) + p.get("lift", 0.0)
                swing = p.get("swing_" + key, 0.0)
                # the feet stay on the ground while the body sways above them
                feet = _move(y=p.get("lunge", 0.0) * 0.25)
                put("leg" + key, feet @ _turn(joints["leg" + key], 0.0, -s * lift, s * swing), root)
        tail.lay(obj, p, body, root)

    def idle(t):
        w = math.tau * t / 2.4
        sway = 0.22 * math.sin(w)
        out = _tail([(y, z + 0.07 * math.sin(2 * w) * (i / 8.0)) for i, (_, y, z) in enumerate(salt_fauna.TAIL)], sway)
        out.update({"bob": -0.015 * (1 - math.cos(2 * w)), "jaw": 0.12 * max(0.0, math.sin(3 * w)),
                    "fore": 0.08 * math.sin(2 * w), "close": 0.1 * max(0.0, math.sin(4 * w))})
        return out

    def scuttle(t):
        u = (t / 0.5) % 1.0
        out = _tail([(y - 0.06 * (i / 8.0), z + 0.06 * math.sin(2 * math.tau * u - i * 0.45))
                     for i, (_, y, z) in enumerate(salt_fauna.TAIL)], 0.16 * math.sin(math.tau * u))
        out.update({"bob": 0.035 * abs(math.sin(math.tau * u)), "roll": 0.035 * math.sin(math.tau * u),
                    "yaw": 0.05 * math.sin(math.tau * u), "arm": 0.08 * math.sin(math.tau * u)})
        for side, shift in (("l", 0.0), ("r", 0.5)):
            for n in range(3):
                v = math.tau * (u + shift + n * 0.5)
                out["lift_%d_%s" % (n, side)] = 0.34 * max(0.0, math.sin(v))
                out["swing_%d_%s" % (n, side)] = 0.36 * math.cos(v)
        return out

    nip = [(0.0, idle(0.0)),
           (0.24, _with(_tail(REAR, 0.0), lunge=-0.14, pitch=0.12, arm=0.35, spread=0.55, fore=0.2)),
           (0.38, _with(_tail(salt_fauna_points(), 0.0), lunge=0.32, pitch=-0.08, arm=-0.1, spread=-0.1, close=0.75,
                        jaw=0.3)),
           (0.55, _with(lunge=0.26, arm=-0.05, close=0.6)),
           (0.8, idle(0.0))]

    back = _with(_tail(REAR), jaw=0.55, lunge=-0.22, pitch=0.16, bob=-0.05, spread=0.3, arm=0.2)
    blow = _with(_tail(STRIKE), jaw=0.5, lunge=0.34, pitch=-0.1, bob=-0.06, spread=0.45, fore=-0.2)
    sting = [(0.0, idle(0.0)),
             (0.42, back),
             (0.82, _with(_tail([(y - (0.2 if i > 3 else 0.0), z + (0.14 if i > 3 else 0.0))
                                 for i, (y, z) in enumerate(REAR)]), jaw=0.62, lunge=-0.26, pitch=0.2, bob=-0.06,
                          spread=0.35, arm=0.2)),
             (0.91, _with(_tail([(y, z + (0.6 if i > 3 else 0.0)) for i, (y, z) in enumerate(
                 _between(REAR, STRIKE, 0.55))]), jaw=0.6, lunge=0.1)),
             (1.0, blow),
             (1.15, _with(blow, jaw=0.12, bob=-0.1))]

    def stuck(t):
        u = (t / 0.8) % 1.0
        pull = max(0.0, math.sin(math.tau * u)) ** 2
        shape = [(y - 0.2 * pull * min(1.0, i / 4.0) * (1.0 if i < 7 else 0.2), z + 0.16 * pull * (3 <= i <= 6))
                 for i, (y, z) in enumerate(STRIKE)]
        return _with(_tail(shape, 0.1 * math.sin(2 * math.tau * u)), jaw=0.12, lunge=0.34 - 0.5 * pull,
                     pitch=-0.1 + 0.22 * pull, bob=-0.1 + 0.03 * pull, spread=0.45, fore=-0.2,
                     roll=0.05 * math.sin(2 * math.tau * u))

    torn = [(0.0, stuck(0.0)),
            (0.16, _with(_tail(TORN), jaw=0.4, lunge=-0.3, pitch=0.3, bob=0.05)),
            (0.36, _with(_tail(REAR), jaw=0.1, lunge=-0.14, pitch=0.08)),
            (0.7, idle(0.0))]

    buried = _with(_tail(salt_fauna_points()), rise=-3.1, spin=0.6, spread=0.6, lift=0.5)
    appear = [(0.0, buried),
              (0.3, _with(rise=-1.55, spin=0.25, lift=0.5, jaw=0.6)),
              (0.5, _with(_tail(salt_fauna_points(), 0.35), rise=-1.5, spin=-0.12, lift=0.45, jaw=0.05)),
              (0.78, _with(_tail(TORN, -0.2), rise=0.28, lift=-0.25, arm=0.4, spread=0.6, jaw=0.6, tall=0.08)),
              (0.98, _with(rise=-0.06, lift=0.25, tall=-0.1, wide=0.07, jaw=0.2)),
              (1.25, idle(0.0))]

    death = [(0.0, idle(0.0)),
             (0.2, _with(_tail(REAR, 0.3), jaw=0.6, pitch=0.3, bob=0.1, arm=0.5, spread=0.5)),
             (0.55, _with(_tail(TORN, 0.9), jaw=0.5, roll=0.2, bob=-0.12, lift=-0.1)),
             (0.9, _with(_tail(LIMP, 1.0), jaw=0.45, roll=0.12, bob=-0.24, lift=0.32, arm=-0.2, spread=0.5,
                         fore=-0.3)),
             (1.2, _with(_tail(LIMP, 1.15), jaw=0.45, roll=0.12, bob=-0.26, lift=0.36, arm=-0.2, spread=0.55,
                         fore=-0.3))]

    nip_at = Vector((0.0, 1.25, 0.35))
    sting_at = Vector((0.0, 5.45, 0.15))
    vat.bake_vat(obj, [
        vat.Clip("idle", 2.4, lambda t: apply(idle(t)), fps=IDLE_FPS),
        vat.Clip("move", 0.5, lambda t: apply(scuttle(t)), speed=2.5),
        vat.Clip("attack", 0.8, lambda t: apply(_keys(t, nip)), loop=False),
        vat.Clip("sting", 1.15, lambda t: apply(_keys(t, sting)), loop=False),
        vat.Clip("sting_loop", 0.8, lambda t: apply(stuck(t)), fps=IDLE_FPS),
        vat.Clip("sting_end", 0.7, lambda t: apply(_keys(t, torn)), loop=False),
        vat.Clip("appear", 1.25, lambda t: apply(_keys(t, appear)), loop=False),
        vat.Clip("death", 1.2, lambda t: apply(_keys(t, death)), loop=False),
    ], out_dir, sockets=[vat.Socket("strike", "attack", 0.38, lambda: nip_at),
                         vat.Socket("sting", "sting", 1.0, lambda: sting_at)], fps=20.0, drop_bits=(1, 2))


def salt_fauna_points():
    """The resting tail as (y, z) points."""
    return [(y, z) for _, y, z in salt_fauna.TAIL]


def _between(a, b, f):
    return [(y0 + (y1 - y0) * f, z0 + (z1 - z0) * f) for (y0, z0), (y1, z1) in zip(a, b)]
