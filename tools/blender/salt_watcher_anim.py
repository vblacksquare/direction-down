"""The pale gazer (salt_fauna.py), baked by vat.py.

Rigid parts on bones; the mace follows the right hand and is turned to where each pose wants it. Blender space: front
+Y, up +Z. A positive turn about X lifts what points forwards.

Clips: idle (breathes, looks about, blinks), move (waddles), gaze (plants itself and stares while its eye reddens; the
socket is the moment the look takes hold), gaze_end (loses sight and blinks), attack (the mace over its head and down),
appear (heaves up out of the crust and opens its eye) and death (the sack goes flat).
"""

import math

from mathutils import Matrix, Vector

import army
import salt_fauna
import vat
from army_anim import IDLE_FPS, _keys, _move, _root, _scale, _turn, _weights

# The mace at rest, from the right hand to its head.
AXIS = salt_fauna.HEAD - salt_fauna.HAND_R


def _with(*parts, **more):
    out = {}
    for part in parts:
        out.update(part)
    out.update(more)
    return out


def animate(obj, out_dir):
    joints = army.RIGS[obj.name]["joints"]
    armature = vat.rig(obj, _weights(obj, obj.name))
    bones = set(army.RIGS[obj.name]["bones"])

    def put(bone, matrix, root):
        if bone in bones:
            vat.set_bone(armature, bone, root @ matrix)

    def apply(p):
        root = _root(p)
        core = joints["core"]
        breath = p.get("breath", 0.0)
        body = _move(x=p.get("sway", 0.0), y=p.get("lunge", 0.0), z=p.get("bob", 0.0)) \
            @ _turn(core, p.get("pitch", 0.0), p.get("roll", 0.0), p.get("yaw", 0.0)) \
            @ _scale(Vector((0.0, 0.0, 0.66)), 1.0 + breath * 0.7 + p.get("fat", 0.0),
                     1.0 + breath * 0.7 + p.get("fat", 0.0), 1.0 - breath * 0.5 - p.get("flat", 0.0))
        put("body", body, root)
        lean = body.to_quaternion().to_matrix().to_4x4()

        def ride(joint):
            """What sits on the sack goes where the sack takes its root, but is not squashed with it."""
            return _move(*(body @ joint)) @ lean @ _move(*-joint)

        eye = joints["lid"]
        put("lid", ride(eye) @ _turn(eye, p.get("lid", 0.0)), root)
        look = _move(x=p.get("look_x", 0.0), z=p.get("look_z", 0.0))
        # the red spreads over the amber from the middle out
        iris = max(0.0, p.get("iris", 0.0))
        front = joints["iris"] + Vector((0.0, 0.075, 0.0))  # just over the amber ball
        shown = ride(front) @ _scale(front, iris, 1.0, iris) if iris > 0.02 \
            else ride(front) @ _move(y=-0.09) @ _scale(front, 0.05)
        put("iris", shown, root)
        put("pupil", ride(joints["pupil"]) @ look @ _scale(joints["pupil"], 1.0 - 0.45 * p.get("narrow", 0.0), 1.0, 1.0),
            root)
        for side, s in (("l", -1.0), ("r", 1.0)):
            put("ear_" + side, ride(joints["ear_" + side]) @ _turn(joints["ear_" + side], p.get("ears", 0.0), s * p.get("droop", 0.0)
                                            + s * p.get("flick_" + side, 0.0)), root)
            upper = ride(joints["shoulder_" + side]) @ _turn(joints["shoulder_" + side], p.get("arm_" + side, 0.0), 0.0,
                                 p.get("swing_" + side, 0.0))
            put("arm_" + side, upper, root)
            fore = upper @ _turn(joints["elbow_" + side], p.get("fore_" + side, 0.0))
            put("fore_" + side, fore, root)
            if side == "r":
                grip = joints["grip"]
                at = fore @ grip
                way = (AXIS.normalized() + Vector((p.get("mx", 0.0), p.get("my", 0.0), p.get("mz", 0.0)))).normalized()
                turn = AXIS.normalized().rotation_difference(way).to_matrix().to_4x4()
                put("mace", _move(*at) @ _move(*(lean @ way * p.get("slide", 0.0))) @ lean @ turn @ _move(*-grip),
                    root)
            # the legs stay under it: they go with it only a little way
            hips = _move(x=p.get("sway", 0.0) * 0.4, y=p.get("lunge", 0.0) * 0.4, z=p.get("bob", 0.0) * 0.6)
            leg = hips @ _turn(joints["hip_" + side], p.get("hip_" + side, 0.0), -s * p.get("splay", 0.0))
            put("leg_" + side, leg, root)
            put("shin_" + side, leg @ _turn(joints["knee_" + side], p.get("knee_" + side, 0.0)), root)

    def idle(t):
        w = math.tau * t / 3.2
        blink = max(0.0, 1.0 - abs(t - 2.3) / 0.13)
        return {"breath": 0.028 * math.sin(2 * w), "lid": -1.05 * blink + 0.05 * math.sin(w),
                "look_x": 0.05 * math.sin(w) ** 3, "look_z": 0.018 * math.sin(2 * w),
                "flick_r": 0.16 * max(0.0, 1.0 - abs(t - 1.1) / 0.12), "flick_l": 0.14 * max(0.0, 1.0 - abs(t - 2.7) / 0.12),
                "arm_r": 0.035 * math.sin(2 * w), "arm_l": 0.035 * math.sin(2 * w), "roll": 0.012 * math.sin(w)}

    def waddle(t):
        u = (t / 0.9) % 1.0
        a = math.tau * u
        out = {"roll": 0.11 * math.sin(a), "sway": 0.06 * math.sin(a), "bob": 0.05 * abs(math.cos(a)) - 0.02,
               "yaw": 0.07 * math.sin(a), "breath": 0.02 * math.sin(2 * a), "ears": 0.09 * math.sin(2 * a + 0.8),
               "arm_r": 0.07 * math.sin(a), "arm_l": 0.07 * math.sin(a), "lid": -0.1}
        for side, shift in (("l", 0.0), ("r", 0.5)):
            v = math.tau * (u + shift)
            out["hip_" + side] = 0.4 * math.sin(v)
            out["knee_" + side] = -0.6 * max(0.0, math.cos(v))
        return out

    planted = {"pitch": -0.09, "bob": -0.06, "lid": 0.42, "narrow": 1.0, "splay": 0.14, "arm_r": -0.18, "arm_l": -0.14,
               "fore_r": -0.1, "ears": 0.3, "droop": -0.12, "breath": 0.03}
    gaze = [(0.0, idle(0.0)),
            (0.35, _with(planted, iris=0.12, lid=0.3, breath=0.05)),
            (1.0, _with(planted, iris=0.62, breath=-0.01)),
            (1.6, _with(planted, iris=1.12, pitch=-0.17, lid=0.55, droop=-0.2, breath=0.07, lunge=0.08)),
            (1.72, _with(planted, iris=1.0, lid=-0.55, pitch=-0.02, breath=-0.04)),
            (2.1, idle(0.0))]
    gaze_end = [(0.0, _with(planted, iris=0.7)),
                (0.16, _with(planted, iris=0.3, lid=-1.05)),
                (0.34, {"lid": -0.2, "look_x": 0.08, "ears": -0.15, "droop": 0.2}),
                (0.52, {"look_x": -0.08}),
                (0.75, idle(0.0))]

    high = {"arm_r": 1.45, "fore_r": 0.45, "arm_l": -0.5, "swing_l": -0.5, "fore_l": -0.3, "mx": -0.85, "my": -0.45,
            "mz": 0.55, "slide": 0.12, "pitch": 0.24, "lunge": -0.1, "lid": 0.35, "iris": 0.75, "ears": 0.3,
            "swing_r": 0.15}
    low = {"arm_r": -0.55, "fore_r": -0.3, "swing_r": 0.42, "arm_l": -0.9, "swing_l": -0.7, "mx": -0.86, "my": 0.9,
           "mz": -0.72, "slide": 0.24, "pitch": -0.4, "lunge": 0.24, "bob": -0.2, "lid": -0.35, "iris": 0.75,
           "hip_l": 0.35, "knee_l": -0.4, "hip_r": -0.3, "ears": -0.3, "flat": 0.05, "fat": 0.04}
    slam = [(0.0, idle(0.0)),
            (0.42, high),
            (0.62, _with(high, arm_r=1.62, pitch=0.3, lunge=-0.14, fore_r=0.6)),
            (0.76, low),
            (0.95, _with(low, bob=-0.23, fat=0.09, flat=0.1, iris=0.5)),
            (1.4, idle(0.0))]

    under = {"rise": -2.75, "lid": -1.1, "ears": -0.5, "droop": 0.3, "spin": 0.35, "arm_r": -0.3}
    appear = [(0.0, under),
              (0.28, _with(under, rise=-1.75, spin=-0.2, droop=0.1, ears=0.0)),
              (0.46, _with(under, rise=-1.6, spin=0.16, flick_l=0.3)),
              (0.74, {"rise": 0.22, "lid": -1.1, "flat": -0.14, "fat": -0.06, "splay": 0.1, "arm_r": 0.5,
                      "arm_l": 0.3, "ears": 0.4, "hip_l": 0.3, "hip_r": -0.3}),
              (0.92, {"flat": 0.14, "fat": 0.1, "lid": -1.05, "ears": -0.25, "bob": -0.06, "splay": 0.18}),
              (1.12, {"lid": 0.45, "narrow": 1.0, "iris": 0.35, "ears": 0.3, "breath": 0.05}),
              (1.45, idle(0.0))]

    down = {"flat": 0.56, "fat": 0.3, "bob": -0.42, "pitch": 0.12, "lid": -1.05, "droop": 1.15, "ears": -0.2,
            "splay": 0.95, "hip_l": 0.7, "hip_r": 0.5, "knee_l": -0.5, "knee_r": -0.4, "arm_r": -1.05, "arm_l": -0.95,
            "swing_r": -0.45, "swing_l": 0.45, "mx": 0.1, "my": 0.35, "mz": -0.75, "slide": 0.3, "roll": 0.14}
    death = [(0.0, idle(0.0)),
             (0.18, {"flat": -0.1, "lid": 0.55, "narrow": 1.0, "iris": 0.4, "pitch": 0.22, "arm_r": 0.6, "arm_l": 0.5,
                     "ears": 0.35, "droop": -0.2}),
             (0.34, {"flat": -0.05, "lid": -0.6, "pitch": 0.3, "roll": -0.12, "arm_r": 0.35, "droop": 0.3}),
             (0.72, down),
             (0.88, _with(down, flat=0.5, fat=0.26, bob=-0.39)),
             (1.25, _with(down, flat=0.6, fat=0.34, bob=-0.44))]

    strike_at = Vector((0.0, 1.35, 0.3))
    eye_at = salt_fauna.EYE + Vector((0.0, 0.3, 0.0))
    vat.bake_vat(obj, [
        vat.Clip("idle", 3.2, lambda t: apply(idle(t)), fps=IDLE_FPS),
        vat.Clip("move", 0.9, lambda t: apply(waddle(t)), speed=1.15),
        vat.Clip("gaze", 2.1, lambda t: apply(_keys(t, gaze)), loop=False),
        vat.Clip("gaze_end", 0.75, lambda t: apply(_keys(t, gaze_end)), loop=False),
        vat.Clip("attack", 1.4, lambda t: apply(_keys(t, slam)), loop=False),
        vat.Clip("appear", 1.45, lambda t: apply(_keys(t, appear)), loop=False),
        vat.Clip("death", 1.25, lambda t: apply(_keys(t, death)), loop=False),
    ], out_dir, sockets=[vat.Socket("strike", "attack", 0.76, lambda: strike_at),
                         vat.Socket("gaze", "gaze", 1.6, lambda: eye_at)], fps=20.0, drop_bits=(1, 2))
