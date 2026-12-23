"""Animations of the natives' army (army.py), baked by vat.py. army_<name>_anim.py call these.

Every part moves as a rigid piece about its joint. Blender space: front +Y, up +Z. A positive turn about X
swings what hangs down forwards.
"""

import math

from mathutils import Euler, Matrix, Vector

import army
import vat


def _weights(obj, name):
    bones = army.RIGS[name]["bones"]
    tags = obj.data.attributes["bone"].data
    return [bones[tags[v.index].value - 1] for v in obj.data.vertices]


def _turn(pivot, pitch=0.0, roll=0.0, yaw=0.0):
    return Matrix.Translation(pivot) @ Euler((pitch, roll, yaw)).to_matrix().to_4x4() @ Matrix.Translation(-pivot)


def _move(x=0.0, y=0.0, z=0.0):
    return Matrix.Translation(Vector((x, y, z)))


def _smooth(x):
    x = min(1.0, max(0.0, x))
    return x * x * (3 - 2 * x)


def _keys(t, keys):
    """keys = [(time, {name: value})]: the values eased from key to key; a name a key lacks is 0."""
    names = {n for _, k in keys for n in k}
    for (t0, a), (t1, b) in zip(keys, keys[1:]):
        if t <= t1:
            f = _smooth((t - t0) / (t1 - t0))
            return {n: a.get(n, 0.0) + (b.get(n, 0.0) - a.get(n, 0.0)) * f for n in names}
    return {n: keys[-1][1].get(n, 0.0) for n in names}


# ---------------------------------------------------------------- the two-legged ones


def _walker(obj, out_dir, idle_time, move_time, swing, attack_keys, strike, pose_extra):
    """pose_extra(set, p, torso, arms) places what only one model carries. p: the pose's numbers."""
    name = obj.name
    joints = army.RIGS[name]["joints"]
    weights = _weights(obj, name)
    armature = vat.rig(obj, weights)
    bones = set(army.RIGS[name]["bones"])

    def put(bone, matrix):
        if bone in bones:
            vat.set_bone(armature, bone, matrix)

    def apply(p):
        torso = _move(y=p.get("lunge", 0.0), z=p.get("bob", 0.0)) \
            @ _turn(joints["hips"], p.get("lean", 0.0), p.get("roll", 0.0), p.get("twist", 0.0))
        put("torso", torso)
        put("head", torso @ _turn(joints["neck"], p.get("head", 0.0), 0.0, p.get("look", 0.0)))
        arms = {}
        for side in ("l", "r"):
            upper = torso @ _turn(joints["shoulder_" + side], p.get("arm_" + side, 0.0))
            fore = upper @ _turn(joints["elbow_" + side], p.get("fore_" + side, 0.0))
            arms[side] = fore
            put("arm_" + side, upper)
            put("fore_" + side, fore)
            thigh = _move(z=p.get("bob", 0.0) * 0.5) @ _turn(joints["hip_" + side], p.get("thigh_" + side, 0.0))
            put("thigh_" + side, thigh)
            put("shin_" + side, thigh @ _turn(joints["knee_" + side], -p.get("knee_" + side, 0.0)))
        pose_extra(put, p, torso, arms)

    def idle(t):
        w = math.tau * t / idle_time
        breath = (1.0 - math.cos(w)) / 2
        return {"bob": -0.02 * breath, "lean": -0.02 * breath, "head": 0.05 * math.sin(w), "look": 0.14 * math.sin(w),
                "arm_l": 0.05 * breath, "arm_r": 0.05 * breath, "sway": math.sin(w)}

    def walk(t):
        u = (t / move_time) % 1.0
        out = {"bob": 0.045 * abs(math.sin(math.tau * u)) - 0.03, "lean": -0.08, "twist": 0.08 * math.sin(math.tau * u),
               "roll": 0.035 * math.cos(math.tau * u), "head": 0.06, "sway": math.sin(2 * math.tau * u)}
        for side, shift in (("l", 0.0), ("r", 0.5)):
            v = math.tau * (u + shift)
            out["thigh_" + side] = swing * math.sin(v)
            out["knee_" + side] = swing * 1.4 * max(0.0, math.cos(v))
            out["arm_" + side] = -swing * 0.35 * math.sin(v)
        return out

    leg = joints["hip_r"].z
    speed = 4.0 * leg * math.sin(swing) / move_time
    socket_at = lambda: army.RIGS[name]["joints"]["hips"] + Vector((0.0, 1.0, 0.2))
    vat.bake_vat(obj, [
        vat.Clip("idle", idle_time, lambda t: apply(idle(t))),
        vat.Clip("move", move_time, lambda t: apply(walk(t)), speed=round(speed, 3)),
        vat.Clip("attack", attack_keys[-1][0], lambda t: apply(_keys(t, attack_keys)), loop=False),
    ], out_dir, sockets=[vat.Socket("strike", "attack", strike, socket_at)], fps=20.0)


def bulwark(obj, out_dir):
    """Marches with the shield held still in front; strikes by shoving it forward with all its weight."""
    bash = [(0.0, {}),
            (0.34, {"lean": 0.12, "lunge": -0.16, "shield_y": -0.14, "shield_pitch": -0.1, "arm_l": -0.25, "arm_r": -0.25,
                    "thigh_r": -0.3}),
            (0.52, {"lean": -0.3, "lunge": 0.3, "shield_y": 0.4, "shield_pitch": 0.16, "arm_l": 0.55, "arm_r": 0.55,
                    "thigh_l": 0.5, "knee_l": 0.3, "head": 0.1}),
            (0.72, {"lean": -0.26, "lunge": 0.26, "shield_y": 0.34, "shield_pitch": 0.1, "arm_l": 0.5, "arm_r": 0.5,
                    "thigh_l": 0.45, "knee_l": 0.3}),
            (1.2, {})]

    def shield(put, p, torso, arms):
        joint = army.RIGS[obj.name]["joints"]["shield"]
        # The shield goes with the body's place but not its twisting: it stays square to the front.
        put("shield", _move(y=p.get("lunge", 0.0) + p.get("shield_y", 0.0), z=p.get("bob", 0.0) * 0.5)
            @ _turn(joint, p.get("shield_pitch", 0.0), 0.0, p.get("twist", 0.0) * 0.3))

    _walker(obj, out_dir, 2.8, 1.0, 0.42, bash, 0.52, shield)


def mortar(obj, out_dir):
    """Braces, and the kiln kicks as the shell goes."""
    fire = [(0.0, {}),
            (0.16, {"lean": -0.3, "bob": -0.14, "barrel": -0.16, "thigh_l": 0.4, "knee_l": 0.6, "thigh_r": 0.3,
                    "knee_r": 0.6, "head": 0.3}),
            (0.26, {"lean": 0.1, "bob": -0.2, "barrel": 0.34, "kick": -0.2, "thigh_l": 0.45, "knee_l": 0.75,
                    "thigh_r": 0.35, "knee_r": 0.75, "head": -0.2}),
            (0.55, {"lean": -0.02, "bob": -0.08, "barrel": 0.14, "kick": -0.08, "knee_l": 0.3, "knee_r": 0.3}),
            (1.2, {})]

    def barrel(put, p, torso, arms):
        joint = army.RIGS[obj.name]["joints"]["barrel"]
        d = Vector((0.0, 0.34, 0.84)).normalized() * p.get("kick", 0.0)
        put("barrel", torso @ _move(y=d.y, z=d.z) @ _turn(joint, p.get("barrel", 0.0), 0.04 * p.get("sway", 0.0)))

    _walker(obj, out_dir, 3.0, 1.1, 0.4, fire, 0.26, barrel)


def herald(obj, out_dir):
    """Lifts the banner high and strikes the ground with it: the pulse, and its own blow."""
    slam = [(0.0, {}),
            (0.3, {"lift": 0.34, "tilt": 0.1, "arm_r": 0.4, "fore_r": 0.2, "lean": 0.14, "head": 0.2, "arm_l": 0.9,
                   "fore_l": 0.5}),
            (0.46, {"lift": -0.1, "tilt": -0.22, "arm_r": -0.1, "lean": -0.22, "bob": -0.08, "knee_l": 0.3,
                    "knee_r": 0.3, "arm_l": 1.3, "fore_l": 0.4}),
            (0.7, {"lift": -0.08, "tilt": -0.16, "lean": -0.16, "bob": -0.06, "knee_l": 0.22, "knee_r": 0.22,
                   "arm_l": 1.1}),
            (1.1, {})]

    def pole(put, p, torso, arms):
        joint = army.RIGS[obj.name]["joints"]["pole"]
        # Carried upright whatever the arm does, swaying as it goes.
        held = arms["r"] @ joint
        put("pole", _move(*(held - joint)) @ _move(z=p.get("lift", 0.0))
            @ _turn(joint, p.get("tilt", 0.0), 0.05 * p.get("sway", 0.0)))

    _walker(obj, out_dir, 3.2, 1.05, 0.45, slam, 0.46, pole)


# ---------------------------------------------------------------- the flyer


def stinger(obj, out_dir):
    name = obj.name
    joints = army.RIGS[name]["joints"]
    armature = vat.rig(obj, _weights(obj, name))

    def apply(p):
        body = _move(y=p.get("lunge", 0.0), z=p.get("bob", 0.0)) @ _turn(joints["core"], p.get("pitch", 0.0))
        vat.set_bone(armature, "body", body)
        vat.set_bone(armature, "tail", body @ _turn(joints["tail"], p.get("tail", 0.0)))
        for side, s in (("l", -1.0), ("r", 1.0)):
            # A positive roll about Y lowers the right tip.
            vat.set_bone(armature, "wing_" + side,
                         body @ _turn(joints["wing_" + side], p.get("sweep_pitch", 0.0), -s * p.get("flap", 0.0),
                                      -s * p.get("sweep", 0.0)))

    def fly(t, seconds, beats, amount, lean):
        w = math.tau * t / seconds
        return {"flap": amount * math.sin(w * beats), "bob": 0.04 * math.sin(w * 2), "pitch": lean + 0.04 * math.sin(w),
                "tail": 0.12 * math.sin(w)}

    dive = [(0.0, {}),
            (0.5, {"pitch": 0.5, "tail": -0.4, "flap": 0.6, "bob": 0.14, "lunge": -0.1}),
            (0.75, {"pitch": -0.75, "tail": 0.7, "flap": 0.5, "sweep": 0.8, "lunge": 0.12}),
            (1.0, {"pitch": -0.4, "tail": 1.35, "flap": -0.35, "sweep": 0.3, "bob": -0.12, "lunge": 0.2}),
            (1.6, {"pitch": -0.1, "tail": 0.9, "flap": -0.5, "bob": -0.16}),
            (2.2, {})]
    vat.bake_vat(obj, [
        vat.Clip("idle", 1.2, lambda t: apply(fly(t, 1.2, 4, 0.42, 0.0))),
        vat.Clip("move", 0.8, lambda t: apply(fly(t, 0.8, 4, 0.55, -0.22))),
        vat.Clip("attack", 2.2, lambda t: apply(_keys(t, dive)), loop=False),
    ], out_dir, sockets=[vat.Socket("strike", "attack", 1.0, lambda: Vector((0.0, 0.0, 0.1)))], fps=20.0)
