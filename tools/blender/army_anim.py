"""Animations of the natives' army (army.py), baked by vat.py. army_<name>_anim.py call these.

Every part moves as a rigid piece about its joint. Blender space: front +Y, up +Z. A positive turn about X
swings what hangs down forwards, and so lifts what points forwards.

`appear` is how each one comes into the world; it ends in the first pose of `idle`.
"""

import math

from mathutils import Euler, Matrix, Vector

import army
import vat

## Slow clips are baked sparser: the shader blends the frames, and the texture stays small.
IDLE_FPS = 14.0


def _point(obj, old_top, at):
    """Where a blow comes from, `at` on a model `old_top` tall, on this one: the game scales a model by its height, so
    the point stays where it was in the world whatever the model's shape became."""
    return Vector(at) * (max(v.co.z for v in obj.data.vertices) / old_top)


def _weights(obj, name):
    bones = army.RIGS[name]["bones"]
    tags = obj.data.attributes["bone"].data
    return [bones[tags[v.index].value - 1] for v in obj.data.vertices]


def _turn(pivot, pitch=0.0, roll=0.0, yaw=0.0):
    return Matrix.Translation(pivot) @ Euler((pitch, roll, yaw)).to_matrix().to_4x4() @ Matrix.Translation(-pivot)


def _move(x=0.0, y=0.0, z=0.0):
    return Matrix.Translation(Vector((x, y, z)))


def _scale(pivot, x, y=None, z=None):
    y = x if y is None else y
    z = x if z is None else z
    return Matrix.Translation(pivot) @ Matrix.Diagonal((x, y, z, 1.0)) @ Matrix.Translation(-pivot)


def _root(p):
    """The whole body: lifted off the ground it arrives from (rise), squashed or stretched as it lands."""
    wide = 1.0 + p.get("wide", 0.0)
    return _move(z=p.get("rise", 0.0)) @ _turn(Vector(), 0.0, 0.0, p.get("spin", 0.0)) \
        @ _scale(Vector(), wide, wide, 1.0 + p.get("tall", 0.0))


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


def _walker(obj, out_dir, idle_time, move_time, swing, attack_keys, strike, old_top, at, pose_extra, appear_keys,
            idle_extra=lambda w: {}, walk_extra=lambda u: {}):
    """pose_extra(put, p, torso, arms) places what only one model carries. p: the pose's numbers. at: where the blow
    comes from. appear_keys must end in an empty pose, which idle(0) is."""
    name = obj.name
    joints = army.RIGS[name]["joints"]
    weights = _weights(obj, name)
    armature = vat.rig(obj, weights)
    bones = set(army.RIGS[name]["bones"])

    def apply(p):
        root = _root(p)

        def put(bone, matrix):
            if bone in bones:
                vat.set_bone(armature, bone, root @ matrix)

        torso = _move(y=p.get("lunge", 0.0), z=p.get("bob", 0.0)) \
            @ _turn(joints["hips"], p.get("lean", 0.0), p.get("roll", 0.0), p.get("twist", 0.0)) \
            @ _scale(joints["hips"], 1.0 + p.get("puff", 0.0), 1.0 + p.get("puff", 0.0), 1.0 - p.get("puff", 0.0) * 0.5)
        put("torso", torso)
        put("head", torso @ _move(z=p.get("duck", 0.0))
            @ _turn(joints["neck"], p.get("head", 0.0), p.get("tip", 0.0), p.get("look", 0.0)))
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
        out = {"bob": -0.02 * breath, "lean": -0.02 * breath, "head": 0.05 * math.sin(w), "look": 0.14 * math.sin(w),
               "arm_l": 0.05 * breath, "arm_r": 0.05 * breath, "sway": math.sin(w)}
        out.update(idle_extra(w))
        return out

    def walk(t):
        u = (t / move_time) % 1.0
        out = {"bob": 0.05 * abs(math.sin(math.tau * u)) - 0.03, "lean": -0.08, "twist": 0.1 * math.sin(math.tau * u),
               "roll": 0.06 * math.cos(math.tau * u), "head": 0.06, "sway": math.sin(2 * math.tau * u)}
        for side, shift in (("l", 0.0), ("r", 0.5)):
            v = math.tau * (u + shift)
            out["thigh_" + side] = swing * math.sin(v)
            out["knee_" + side] = swing * 1.4 * max(0.0, math.cos(v))
            out["arm_" + side] = -swing * 0.35 * math.sin(v)
        out.update(walk_extra(u))
        return out

    leg = joints["hip_r"].z
    speed = 4.0 * leg * math.sin(swing) / move_time
    appear = appear_keys + [(appear_keys[-1][0] + 0.2, idle(0.0))]
    socket = _point(obj, old_top, at)
    vat.bake_vat(obj, [
        vat.Clip("idle", idle_time, lambda t: apply(idle(t)), fps=IDLE_FPS),
        vat.Clip("move", move_time, lambda t: apply(walk(t)), speed=round(speed, 3)),
        vat.Clip("attack", attack_keys[-1][0], lambda t: apply(_keys(t, attack_keys)), loop=False),
        vat.Clip("appear", appear[-1][0], lambda t: apply(_keys(t, appear)), loop=False),
    ], out_dir, sockets=[vat.Socket("strike", "attack", strike, lambda: socket)], fps=20.0)


def bulwark(obj, out_dir):
    """Marches with the shield held still in front; strikes by shoving it forward with all its weight. Arrives from
    above, plants the shield, ducks behind it and peeps over."""
    bash = [(0.0, {}),
            (0.34, {"lean": 0.12, "lunge": -0.16, "shield_y": -0.14, "shield_pitch": -0.1, "arm_l": -0.25, "arm_r": -0.25,
                    "thigh_r": -0.3, "duck": -0.1}),
            (0.52, {"lean": -0.3, "lunge": 0.3, "shield_y": 0.4, "shield_pitch": 0.16, "arm_l": 0.55, "arm_r": 0.55,
                    "thigh_l": 0.5, "knee_l": 0.3, "head": 0.1}),
            (0.72, {"lean": -0.26, "lunge": 0.26, "shield_y": 0.34, "shield_pitch": 0.1, "arm_l": 0.5, "arm_r": 0.5,
                    "thigh_l": 0.45, "knee_l": 0.3}),
            (1.2, {})]
    plant = [(0.0, {"rise": 1.1, "shield_z": 0.55, "shield_pitch": -0.35, "arm_l": 0.6, "arm_r": 0.6, "thigh_l": 0.7,
                    "thigh_r": 0.4, "knee_l": 1.0, "knee_r": 0.8, "lean": 0.15}),
             (0.28, {"shield_z": 0.45, "shield_pitch": -0.25, "arm_l": 0.55, "arm_r": 0.55, "wide": 0.1, "tall": -0.12,
                     "knee_l": 0.4, "knee_r": 0.4}),
             (0.44, {"shield_z": -0.04, "shield_pitch": 0.08, "lean": -0.18, "bob": -0.12, "duck": -0.34,
                     "thigh_l": 0.3, "knee_l": 0.6, "knee_r": 0.6, "wide": 0.04, "tall": -0.05}),
             (0.66, {"duck": -0.36, "bob": -0.12, "lean": -0.12, "knee_l": 0.5, "knee_r": 0.5}),
             (0.86, {"duck": 0.05, "bob": 0.02, "look": 0.3})]

    def shield(put, p, torso, arms):
        joint = army.RIGS[obj.name]["joints"]["shield"]
        # The shield goes with the body's place but not its twisting: it stays square to the front.
        put("shield", _move(y=p.get("lunge", 0.0) + p.get("shield_y", 0.0),
                            z=p.get("bob", 0.0) * 0.5 + p.get("shield_z", 0.0))
            @ _turn(joint, p.get("shield_pitch", 0.0), 0.02 * p.get("sway", 0.0), p.get("twist", 0.0) * 0.3))

    _walker(obj, out_dir, 2.8, 0.85, 0.45, bash, 0.52, 1.9408, (0.0, 0.95, 0.98), shield, plant)


def mortar(obj, out_dir):
    """Braces, and the stove kicks as the shell goes. Arrives by plopping down on its belly."""
    fire = [(0.0, {}),
            (0.16, {"lean": -0.3, "bob": -0.1, "barrel": -0.16, "thigh_l": 0.4, "knee_l": 0.6, "thigh_r": 0.3,
                    "knee_r": 0.6, "head": 0.3, "puff": 0.08}),
            (0.26, {"lean": 0.1, "bob": -0.14, "barrel": 0.34, "kick": -0.2, "thigh_l": 0.45, "knee_l": 0.75,
                    "thigh_r": 0.35, "knee_r": 0.75, "head": -0.25, "puff": -0.08, "stove": 0.16}),
            (0.55, {"lean": -0.02, "bob": -0.06, "barrel": 0.14, "kick": -0.08, "knee_l": 0.3, "knee_r": 0.3,
                    "puff": 0.03}),
            (1.2, {})]
    plop = [(0.0, {"rise": 1.5, "tall": 0.12, "wide": -0.06, "arm_l": 1.1, "arm_r": 1.1, "thigh_l": 0.5,
                   "thigh_r": -0.3, "head": 0.3}),
            (0.3, {"rise": 0.0, "tall": -0.3, "wide": 0.24, "bob": -0.1, "arm_l": 0.2, "arm_r": 0.2, "knee_l": 0.8,
                   "knee_r": 0.8, "head": -0.35, "barrel": -0.3}),
            (0.46, {"rise": 0.14, "tall": 0.14, "wide": -0.08, "arm_l": 0.6, "arm_r": 0.6, "barrel": 0.25,
                    "head": 0.2}),
            (0.62, {"tall": -0.1, "wide": 0.07, "bob": -0.05, "knee_l": 0.3, "knee_r": 0.3, "barrel": -0.1}),
            (0.8, {"stove": 0.18, "barrel": 0.1, "kick": -0.06, "head": 0.15, "look": -0.3})]

    def barrel(put, p, torso, arms):
        joint = army.RIGS[obj.name]["joints"]["barrel"]
        d = Vector((0.0, 0.34, 0.84)).normalized() * p.get("kick", 0.0)
        put("barrel", torso @ _move(y=d.y, z=d.z) @ _turn(joint, p.get("barrel", 0.0), 0.05 * p.get("sway", 0.0))
            @ _scale(joint, 1.0 + p.get("stove", 0.0)))

    _walker(obj, out_dir, 3.0, 0.9, 0.45, fire, 0.26, 1.6739, (0.0, 1.0, 0.78), barrel, plop,
            walk_extra=lambda u: {"roll": 0.11 * math.cos(math.tau * u), "puff": 0.035 * math.sin(2 * math.tau * u)})


def herald(obj, out_dir):
    """Lifts the banner high, fills its throat and strikes the ground with it: the pulse, and its own blow. Arrives
    with the banner first, and announces itself at the top of its voice."""
    slam = [(0.0, {}),
            (0.3, {"lift": 0.34, "tilt": 0.1, "arm_r": 0.4, "fore_r": 0.2, "lean": 0.14, "head": 0.25, "arm_l": 0.9,
                   "fore_l": 0.5, "throat": 0.34, "jaw": 0.16}),
            (0.46, {"lift": -0.1, "tilt": -0.22, "arm_r": -0.1, "lean": -0.22, "bob": -0.08, "knee_l": 0.3,
                    "knee_r": 0.3, "arm_l": 1.3, "fore_l": 0.4, "throat": -0.14, "jaw": -0.34, "head": 0.3}),
            (0.7, {"lift": -0.08, "tilt": -0.16, "lean": -0.16, "bob": -0.06, "knee_l": 0.22, "knee_r": 0.22,
                   "arm_l": 1.1, "throat": -0.06, "jaw": -0.3, "head": 0.25}),
            (1.1, {})]
    call = [(0.0, {"rise": 0.5, "tall": -0.4, "wide": 0.08, "lift": 0.75, "tilt": 0.4, "jaw": 0.2, "throat": -0.3,
                   "head": -0.3}),
            (0.26, {"tall": -0.22, "wide": 0.14, "lift": -0.1, "tilt": -0.04, "jaw": 0.2, "throat": -0.25,
                    "bob": -0.1, "knee_l": 0.4, "knee_r": 0.4, "head": -0.35}),
            (0.52, {"tall": 0.04, "throat": 0.5, "jaw": 0.2, "head": -0.2, "lean": 0.06, "arm_l": 0.5,
                    "fore_l": 0.3}),
            (0.68, {"throat": 0.28, "jaw": -0.42, "head": 0.45, "lean": 0.16, "arm_l": 1.4, "fore_l": 0.6,
                    "tilt": 0.06, "lift": 0.14}),
            (0.95, {"throat": 0.1, "jaw": -0.34, "head": 0.38, "lean": 0.1, "arm_l": 1.2, "fore_l": 0.5,
                    "tilt": -0.04})]

    def banner(put, p, torso, arms):
        joints = army.RIGS[obj.name]["joints"]
        joint = joints["pole"]
        # Carried upright whatever the arm does, swaying as it goes.
        held = arms["r"] @ joint
        put("pole", _move(*(held - joint)) @ _move(z=p.get("lift", 0.0))
            @ _turn(joint, p.get("tilt", 0.0), 0.05 * p.get("sway", 0.0)))
        swell = 1.0 + p.get("throat", 0.0)
        put("throat", torso @ _scale(joints["throat"], swell))
        put("jaw", torso @ _move(z=-0.05 * p.get("throat", 0.0)) @ _turn(joints["jaw"], p.get("jaw", 0.0)))

    # The throat never rests: it pumps even standing.
    _walker(obj, out_dir, 3.2, 0.95, 0.48, slam, 0.46, 2.89, (0.0, 0.98, 1.22), banner, call,
            idle_extra=lambda w: {"throat": 0.06 * (1 - math.cos(2 * w)), "jaw": -0.04 * (1 - math.cos(2 * w))},
            walk_extra=lambda u: {"throat": 0.06 * math.sin(2 * math.tau * u), "jaw": 0.06 * math.sin(2 * math.tau * u)})


# ---------------------------------------------------------------- the flyer


def stinger(obj, out_dir):
    name = obj.name
    joints = army.RIGS[name]["joints"]
    armature = vat.rig(obj, _weights(obj, name))

    def apply(p):
        root = _root(p)
        body = _move(y=p.get("lunge", 0.0), z=p.get("bob", 0.0)) @ _turn(joints["core"], p.get("pitch", 0.0))
        vat.set_bone(armature, "body", root @ body)
        # A positive turn lifts the lid; it shuts downwards.
        vat.set_bone(armature, "lid", root @ body @ _turn(joints["eye"], -p.get("lid", 0.0)))
        vat.set_bone(armature, "tail", root @ body @ _turn(joints["tail"], p.get("tail", 0.0)))
        for side, s in (("l", -1.0), ("r", 1.0)):
            # A positive roll about Y lowers the right tip.
            vat.set_bone(armature, "wing_" + side,
                         root @ body @ _turn(joints["wing_" + side], p.get("sweep_pitch", 0.0), -s * p.get("flap", 0.0),
                                             -s * p.get("sweep", 0.0)))

    def fly(t, seconds, beats, amount, lean):
        w = math.tau * t / seconds
        return {"flap": amount * math.sin(w * beats), "bob": 0.04 * math.sin(w * 2), "pitch": lean + 0.04 * math.sin(w),
                "tail": 0.12 * math.sin(w)}

    def idle(t):
        out = fly(t, 1.2, 4, 0.42, 0.0)
        out["lid"] = 0.95 * max(0.0, 1.0 - abs(t - 0.8) / 0.09)  # a blink
        return out

    dive = [(0.0, {}),
            (0.5, {"pitch": 0.5, "tail": -0.4, "flap": 0.6, "bob": 0.14, "lunge": -0.1, "lid": -0.15}),
            (0.75, {"pitch": -0.6, "tail": 0.7, "flap": 0.5, "sweep": 0.8, "lunge": 0.12, "lid": 0.45}),
            (1.0, {"pitch": -0.35, "tail": 1.35, "flap": -0.35, "sweep": 0.3, "bob": -0.12, "lunge": 0.2, "lid": 0.5}),
            (1.6, {"pitch": -0.1, "tail": 0.9, "flap": -0.5, "bob": -0.16, "lid": 0.8}),
            (2.2, {})]
    # Falls folded up and shut, throws its wings open at the bottom, then opens its eye and blinks.
    unfold = [(0.0, {"rise": 2.0, "flap": -1.25, "sweep": 1.2, "tail": 1.3, "lid": 1.1, "pitch": 0.5, "spin": -2.4}),
              (0.3, {"rise": 0.35, "flap": -1.15, "sweep": 1.0, "tail": 1.1, "lid": 1.1, "pitch": 0.2, "spin": -0.5}),
              (0.45, {"rise": -0.14, "flap": 0.85, "sweep": -0.15, "tail": -0.3, "lid": 1.0, "pitch": -0.15}),
              (0.62, {"rise": 0.06, "flap": -0.45, "lid": -0.2, "pitch": 0.05, "tail": 0.2}),
              (0.74, {"flap": 0.4, "lid": 0.95}),
              (0.86, {"flap": -0.2, "lid": 0.0}),
              (1.0, idle(0.0))]
    socket = _point(obj, 0.896, (0.0, 0.0, 0.1))
    vat.bake_vat(obj, [
        vat.Clip("idle", 1.2, lambda t: apply(idle(t))),
        vat.Clip("move", 0.8, lambda t: apply(fly(t, 0.8, 4, 0.55, -0.22))),
        vat.Clip("attack", 2.2, lambda t: apply(_keys(t, dive)), loop=False),
        vat.Clip("appear", 1.0, lambda t: apply(_keys(t, unfold)), loop=False),
    ], out_dir, sockets=[vat.Socket("strike", "attack", 1.0, lambda: socket)], fps=20.0)
