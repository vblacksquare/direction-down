"""Animations of the Holder (threshold_holder.py), baked by vat.bake_bones.

Its left fist is behind it on the chain and hardly ever moves: the game draws the rest of the chain from there to the
hole. It walks and strikes with the right hand (idle, walk); while it has let go it strikes with both arms free
(idle@3, walk@3: the game shows these in their place for as long as the pull lasts). Everything about it is heavy: it
sinks before it lifts, holds at the top, comes down fast and settles.

"wait" and "wake" are what it does before the fight (BossView): it stands north of its point with its back to the
party, then turns its head, turns round and steps back onto the point. "reel" and "death" end it on its knees facing the
hole, its hand coming open finger by finger.

Blender space: front +Y, up +Z. A positive turn about X lifts what points forwards; about Z it turns to the left.
"""

import math

from mathutils import Matrix, Vector

import threshold_holder as body
import vat
from army_anim import _keys, _turn
from hollow_listener_anim import _bone, _reach

GONE = Matrix.Diagonal((1e-6, 1e-6, 1e-6, 1.0))
# How far north of its point it stands before the fight, in the model's metres (Fx.STANDS_OFF / 1.5).
STANDS_OFF = 7.0 / 1.5
WAIT_LONG = 8.0


def _mix(a, b, f):
    return {n: a.get(n, 0.0) + (b.get(n, 0.0) - a.get(n, 0.0)) * f for n in set(a) | set(b)}


def _stretch(a, b, a2, b2):
    """The matrix that takes the piece from a to b to lie from a2 to b2, longer or shorter as they are."""
    axis = (b - a).normalized()
    k = (b2 - a2).length / (b - a).length - 1.0
    stretch = Matrix(((1 + k * axis.x * axis.x, k * axis.x * axis.y, k * axis.x * axis.z, 0),
                      (k * axis.y * axis.x, 1 + k * axis.y * axis.y, k * axis.y * axis.z, 0),
                      (k * axis.z * axis.x, k * axis.z * axis.y, 1 + k * axis.z * axis.z, 0),
                      (0, 0, 0, 1)))
    return _bone(a, b, a2, b2) @ Matrix.Translation(a) @ stretch @ Matrix.Translation(-a)


def _scaled(at, k):
    return Matrix.Translation(at) @ Matrix.Diagonal((k, k, k, 1.0)) @ Matrix.Translation(-at)


def animate(obj, bones, out_dir):
    layer = obj.data.attributes["bone"].data
    armature = vat.rig(obj, [bones[layer[i].value - 1] for i in range(len(obj.data.vertices))])
    known = set(bones)

    def put(name, matrix):
        if name in known:
            vat.set_bone(armature, name, matrix)

    upper_r = (body.ELBOW_R - body.SHOULDER_R).length
    lower_r = (body.WRIST_R - body.ELBOW_R).length
    upper_l = (body.ELBOW_L - body.SHOULDER_L).length
    lower_l = (body.WRIST_L - body.ELBOW_L).length

    def arm(p, side, chest, shoulder, elbow, wrist, upper, lower, pole, root):
        """Poses an arm to reach its hand's target; returns what moves the hand."""
        step = Vector((p.get(side + "x", 0.0), p.get(side + "y", 0.0), p.get(side + "z", 0.0)))
        shoulder2 = chest @ shoulder
        # The target is where the model stands, not on its bent back: a blow lands where it was aimed.
        elbow2, wrist2 = _reach(shoulder2, wrist + step, upper, lower, pole)
        put("arm_" + side, root @ _bone(shoulder, elbow, shoulder2, elbow2))
        put("fore_" + side, root @ _bone(elbow, wrist, elbow2, wrist2))
        turned = (wrist - elbow).rotation_difference(wrist2 - elbow2)
        follow = Matrix.Identity(3).to_quaternion().slerp(turned, p.get(side + "follow", 0.35)).to_matrix().to_4x4()
        hand = Matrix.Translation(wrist2) @ _turn(Vector(), p.get(side + "pitch", 0.0), p.get(side + "roll", 0.0),
                                                   p.get(side + "yaw", 0.0)) @ follow @ Matrix.Translation(-wrist)
        put("hand_" + side, root @ hand)
        return hand, elbow2, wrist2

    def apply(p):
        root = Matrix.Translation((0.0, p.get("off", 0.0), p.get("rise", 0.0))) @ _turn(Vector(), 0, 0, p.get("spin", 0.0))
        pelvis = Matrix.Translation((p.get("sway", 0.0), p.get("lunge", 0.0), p.get("bob", 0.0))) \
            @ _turn(body.CORE, p.get("pitch", 0.0), p.get("roll", 0.0), p.get("twist", 0.0))
        chest = pelvis @ _turn(body.CHEST, p.get("cpitch", 0.0), p.get("croll", 0.0), p.get("ctwist", 0.0))
        head = chest @ _turn(body.NECK, p.get("nod", 0.0), p.get("tilt", 0.0), p.get("look", 0.0))
        put("pelvis", root @ pelvis)
        put("chest", root @ chest)
        put("head", root @ head)
        wob = p.get("ringwob", 0.0)
        put("ring", root @ head @ _turn(body.FACE, math.sin(wob) * 0.16, math.cos(wob) * 0.16, 0.0)
            @ _scaled(body.FACE, max(p.get("ringsize", 0.0) + 1.0, 0.05)))
        turn, wide = p.get("orbit", 0.0), 1.0 + p.get("orbwide", 0.0)
        for k in range(body.ORBS):
            rest = body.orbit_point(k)
            at = body.FACE + (body.orbit_point(k, turn) - body.FACE) * wide
            fall = max(min(p.get("orbfall", 0.0) * 1.6 - 0.12 * k, 1.0), 0.0)
            where = head @ at
            if fall > 0.0:
                down = Vector((where.x * 1.15, where.y + 0.8, 0.3))
                where = where.lerp(down, fall * fall)
            shown = 1.0 - max(min(p.get("h%d" % k, 0.0), 1.0), 0.0)
            put("orb%d" % k, GONE if shown < 0.05 else
                root @ Matrix.Translation(where - rest) @ _scaled(rest, shown))
        # The free hand and its fingers.
        hand_r, _, _ = arm(p, "r", chest, body.SHOULDER_R, body.ELBOW_R, body.WRIST_R, upper_r, lower_r,
                           Vector((1.0, -0.6, 0.15)), root)
        knuckles = (body.finger_line(1)[0] + body.finger_line(2)[0]) * 0.5
        put("fing_r", root @ hand_r @ _turn(knuckles, -p.get("curl", 0.0), 0.0, 0.0))
        put("thumb_r", root @ hand_r @ _turn(Vector((4.0, 1.9, 3.0)), -p.get("curl", 0.0) * 0.6, 0.0, 0.0))
        # The chain hand.
        hand_l, elbow_l, wrist_l = arm(p, "l", chest, body.SHOULDER_L, body.ELBOW_L, body.WRIST_L, upper_l, lower_l,
                                       Vector((-1.0, -0.45, 0.25)), root)
        for k in range(body.FINGERS):
            knuckle = body.left_finger_line(k)[0]
            opened = max(min(p.get("open%d" % k, 0.0) + p.get("open", 0.0), 1.5), -0.2)
            # An open hand fans its fingers, long and apart: each can be counted against what is behind it.
            wide = max(opened, 0.0)
            put("fl%d" % k, root @ hand_l @ _turn(knuckle, 0.0, (1.0 - 0.5 * k) * wide, -1.3 * opened)
                @ _scaled(knuckle, 1.0 + 0.55 * wide))
        put("thumb_l", root @ hand_l @ _turn(Vector((-5.6, -2.95, 6.2)), -0.9 * max(min(p.get("open", 0.0), 1.0), 0.0),
                                             0.0, 0.0))
        # The chains on the arm: gone once it has let go.
        if p.get("bare", 0.0) > 0.5 or p.get("slip", 0.0) > 0.97:
            for name in ("coil_u", "coil_f", "coil_h", "loop", "tail"):
                put(name, GONE)
        else:
            shoulder2 = chest @ body.SHOULDER_L
            # "slip": 0 to 1, the turns coming off the arm and running to where the chain lies behind it.
            slip = max(min(p.get("slip", 0.0), 1.0), 0.0)

            def slid(matrix, middle):
                if slip <= 0.0:
                    return matrix
                on_arm = matrix @ middle
                return Matrix.Translation(on_arm.lerp(body.TAIL, slip * slip)) @ Matrix.Diagonal(
                    (1.0 - 0.85 * slip,) * 3 + (1.0,)) @ Matrix.Translation(-on_arm) @ matrix

            put("coil_u", root @ slid(_bone(body.SHOULDER_L, body.ELBOW_L, shoulder2, elbow_l),
                                      body.SHOULDER_L.lerp(body.ELBOW_L, 0.5)))
            put("coil_f", root @ slid(_bone(body.ELBOW_L, body.WRIST_L, elbow_l, wrist_l),
                                      body.ELBOW_L.lerp(body.WRIST_L, 0.5)))
            put("coil_h", root @ slid(hand_l, body.WRIST_L))
            # The run of chain from the fist to the deck: its far end stays where the game's chain begins.
            fist = (hand_l @ body.GRIP).lerp(body.TAIL, slip * 0.96)
            put("tail", root @ _stretch(body.GRIP, body.TAIL, fist, body.TAIL))
            # What has slipped off hangs from the elbow and swings.
            put("loop", root @ slid(Matrix.Translation(elbow_l - body.ELBOW_L)
                @ _turn(body.ELBOW_L, p.get("swing", 0.0), p.get("swing", 0.0) * 0.5, 0.0), body.ELBOW_L))
        for side, s in (("l", -1.0), ("r", 1.0)):
            hip, knee, ankle = (body.mirror(j, s) for j in (body.HIP, body.KNEE, body.ANKLE))
            step = Vector((s * p.get("fx" + side, 0.0), p.get("fy" + side, 0.0), p.get("fz" + side, 0.0)))
            hip2 = pelvis @ hip
            knee2, ankle2 = _reach(hip2, ankle + step, (knee - hip).length, (ankle - knee).length,
                                   Vector((s * 0.3, 1.0, 0.25)))
            put("thigh_" + side, root @ _bone(hip, knee, hip2, knee2))
            put("shin_" + side, root @ _bone(knee, ankle, knee2, ankle2))
            put("foot_" + side, root @ Matrix.Translation(ankle2 - ankle)
                @ _turn(ankle, p.get("toe" + side, 0.0), 0.0, 0.0))
        for k in range(3):
            swing = p.get("cape", 0.0) + p.get("flap", 0.0) * math.sin(k * 2.1 + p.get("flapat", 0.0))
            put("cape%d" % k, root @ chest @ _turn(Vector(((k - 1) * 1.6, -2.3, 10.0)), -swing, 0.0, 0.0))

    # --- the clips ----------------------------------------------------------------------------------------------

    def bell(t, at, long):
        u = (t - at) / long
        return math.sin(math.pi * u) if 0.0 <= u <= 1.0 else 0.0

    idle_long = 4.8

    def breathe(t, long=idle_long):
        w = math.tau * t / long
        return {"bob": 0.09 * math.sin(w), "cpitch": 0.022 * math.sin(w), "nod": 0.03 * math.sin(w - 0.9),
                "look": 0.08 * math.sin(w), "rz": 0.14 * math.sin(w - 0.6), "curl": 0.12 + 0.1 * math.sin(w - 1.2),
                "orbit": w, "ringwob": w, "cape": 0.03 + 0.03 * math.sin(w - 0.4), "flap": 0.04,
                "flapat": w, "swing": 0.07 * math.sin(w + 1.0)}

    def idle(t):
        out = breathe(t)
        tug = bell(t, 2.7, 0.9)  # the chain tugs at it
        out.update({"ly": -0.3 * tug, "lx": -0.1 * tug, "ctwist": 0.05 * tug, "roll": -0.02 * tug})
        return out

    # What both arms free look like: the chain arm comes forward, the back straightens.
    free = {"bare": 1.0, "lx": 0.9, "ly": 4.6, "lz": -1.7, "open": 0.75, "lfollow": 0.5, "cpitch": 0.1, "nod": 0.14,
            "bob": -0.15, "orbwide": 0.18, "ringsize": 0.14}

    def idle_free(t):
        out = _mix(breathe(t), free, 1.0)
        w = math.tau * t / idle_long
        out.update({"orbit": w * 2.0, "rx": 0.35 * math.sin(w), "lx": free["lx"] - 0.35 * math.sin(w),
                    "ry": 0.8 + 0.2 * math.sin(w * 2.0), "rz": 0.3 * math.sin(w), "flap": 0.14, "cape": 0.16,
                    "bare": 1.0})
        return out

    cycle, stride, duty = 2.6, 2.6, 0.62
    speed = stride / (duty * cycle)

    def step(u, lift):
        if u < duty:   # on the ground, carried back under the body
            return stride * (0.5 - u / duty), 0.0, 0.0
        s = (u - duty) / (1.0 - duty)
        return stride * (-0.5 + s * s * (3.0 - 2.0 * s)), lift * math.sin(math.pi * s), 0.25 * math.sin(math.tau * s)

    def gait(t, long=cycle):
        u = (t / long) % 1.0
        w = math.tau * u
        out = {"bob": -0.32 + 0.17 * math.cos(w * 2.0 + 0.6), "pitch": -0.06 + 0.02 * math.sin(w * 2.0),
               "roll": 0.055 * math.sin(w), "ctwist": 0.08 * math.cos(w), "sway": -0.22 * math.sin(w),
               "nod": 0.04 * math.sin(w * 2.0 + 1.1), "ry": -0.95 * math.cos(w), "rz": 0.25 + 0.3 * math.cos(w * 2.0),
               "curl": 0.2, "orbit": w, "ringwob": w, "cape": 0.13 + 0.05 * math.sin(w * 2.0), "flap": 0.08,
               "flapat": w * 2.0, "swing": 0.2 * math.sin(w)}
        for side, at in (("l", 0.5), ("r", 0.0)):
            y, z, toe = step((u + at) % 1.0, 1.15)
            out["fy" + side], out["fz" + side], out["toe" + side] = y, z, toe
        return out

    def walk(t):
        out = gait(t)
        out["ly"] = -0.2 + 0.14 * math.sin(math.tau * 2.0 * t / cycle)  # the chain holds it back
        return out

    def walk_free(t):
        out = _mix(gait(t), free, 1.0)
        w = math.tau * (t / cycle % 1.0)
        out.update({"ry": 0.4 - 1.1 * math.cos(w), "ly": free["ly"] + 1.1 * math.cos(w), "orbit": w * 2.0,
                    "cape": 0.24, "bare": 1.0, "pitch": -0.09 + 0.02 * math.sin(w * 2.0)})
        return out

    def keyed(keys, shake=None):
        def pose(t):
            out = _keys(t, keys)
            if shake:
                at, long, amount = shake
                out["sway"] = out.get("sway", 0.0) + amount * bell(t, at, long) * math.sin(t * 43.0)
                out["tilt"] = out.get("tilt", 0.0) + amount * 0.3 * bell(t, at, long) * math.sin(t * 37.0)
                out["swing"] = out.get("swing", 0.0) + amount * 2.5 * bell(t, at, long) * math.sin(t * 29.0)
            return out

        return pose

    rest = {"curl": 0.15}
    # The free hand goes out wide and back, then sweeps low across everything before it.
    wide = {"rx": 2.4, "ry": -1.6, "rz": 2.2, "ctwist": -0.5, "pitch": -0.05, "bob": -0.3, "rpitch": 0.4,
            "look": -0.2, "curl": -0.1, "orbit": 0.8}
    low = {"rx": -3.6, "ry": 4.2, "rz": -2.0, "ctwist": 0.18, "pitch": -0.3, "cpitch": -0.14, "bob": -1.0,
           "lunge": 0.5, "rpitch": 1.05, "rfollow": 0.0, "curl": 0.25, "nod": -0.1, "orbit": 2.2}
    past = {"rx": -7.6, "ry": 2.4, "rz": -1.5, "ctwist": 0.55, "pitch": -0.24, "cpitch": -0.1, "bob": -0.9,
            "lunge": 0.3, "rpitch": 0.9, "rfollow": 0.0, "curl": 0.35, "orbit": 3.0}
    sweep = [(0.0, rest), (0.75, wide), (1.05, _mix(wide, {"rz": 2.6, "rx": 2.6, "ctwist": -0.58}, 0.6)),
             (1.3, low), (1.55, past), (2.0, _mix(past, rest, 0.25)), (2.6, rest)]
    # Up over its head, held, and flat down in front.
    up = {"rx": -1.6, "ry": 0.4, "rz": 9.2, "pitch": 0.14, "cpitch": 0.14, "nod": 0.14, "bob": 0.3, "rpitch": -0.5,
          "curl": -0.15, "ctwist": -0.2, "ringsize": 0.12}
    flat = {"rx": -3.1, "ry": 4.6, "rz": -2.35, "pitch": -0.34, "cpitch": -0.2, "nod": -0.12, "bob": -1.35,
            "lunge": 0.6, "rpitch": 1.35, "rfollow": 0.0, "curl": -0.05, "ctwist": 0.2, "fyr": 0.6}
    palm = [(0.0, rest), (0.4, {"bob": -0.55, "pitch": -0.1, "rz": 1.0}), (1.05, up),
            (1.32, _mix(up, {"rz": 9.6, "pitch": 0.2, "cpitch": 0.18}, 0.7)), (1.5, flat),
            (2.1, _mix(flat, rest, 0.1)), (2.8, rest)]
    # It takes the slack loop by its own elbow, raises it, and whips it down.
    grab = {"rx": -7.0, "ry": 1.7, "rz": 3.0, "ctwist": 0.42, "look": 0.3, "curl": 1.0, "bob": -0.2, "swing": 0.4}
    high = {"rx": -4.0, "ry": 1.0, "rz": 8.6, "ctwist": 0.1, "pitch": 0.16, "cpitch": 0.12, "curl": 1.1, "lz": 0.9,
            "nod": 0.12, "swing": -0.7}
    whip = {"rx": -3.0, "ry": 4.8, "rz": -1.7, "ctwist": -0.14, "pitch": -0.28, "cpitch": -0.16, "bob": -1.0,
            "lunge": 0.5, "curl": 1.0, "lz": -0.5, "rfollow": 0.15, "rpitch": 0.7, "swing": 1.1}
    lash = [(0.0, rest), (0.65, grab), (1.3, high), (1.6, whip), (2.1, _mix(whip, rest, 0.15)), (2.8, rest)]
    # It crouches and presses its palm into the deck, slowly.
    reach = {"rx": -2.6, "ry": 3.4, "rz": 0.3, "pitch": -0.18, "bob": -0.7, "rpitch": 1.1, "rfollow": 0.0,
             "nod": -0.1, "orbwide": -0.3, "orbit": 1.5}
    pressed = {"rx": -3.0, "ry": 4.2, "rz": -2.4, "pitch": -0.34, "cpitch": -0.18, "bob": -1.6, "lunge": 0.4,
               "rpitch": 1.4, "rfollow": 0.0, "curl": -0.15, "nod": -0.24, "orbwide": -0.45, "orbit": 4.5,
               "ringsize": -0.18}
    press = [(0.0, rest), (0.8, reach), (1.4, pressed), (1.9, _mix(pressed, {"bob": -1.75}, 0.3)), (2.6, rest)]
    # It reaches back to the chain with its free hand too, and wrenches it: the deck jolts.
    take = {"rx": -7.6, "ry": -2.3, "rz": 2.6, "ctwist": 0.62, "twist": 0.14, "look": 0.55, "curl": 1.1,
            "bob": -0.5, "pitch": -0.1, "ly": -0.5}
    wrench = {"rx": -5.2, "ry": 3.2, "rz": 3.6, "ly": 2.2, "lz": 0.6, "ctwist": -0.3, "twist": -0.1, "pitch": 0.2,
              "cpitch": 0.16, "bob": 0.25, "lunge": -0.5, "curl": 1.1, "nod": 0.2, "swing": -0.9, "ringsize": 0.2}
    haul = [(0.0, rest), (0.8, take), (1.45, _mix(take, {"ly": -0.9, "bob": -0.9, "ctwist": 0.72}, 0.8)),
            (1.8, wrench), (2.3, _mix(wrench, rest, 0.2)), (3.0, rest)]
    # The hand opens. The chain runs out, and it is light for the first time.
    stare = {"look": 0.7, "nod": -0.05, "ctwist": 0.3, "open0": 0.25, "bob": -0.3}
    opening = {"look": 0.75, "ctwist": 0.34, "open0": 0.9, "open1": 0.6, "open2": 0.3, "bob": -0.45, "pitch": -0.08}
    flung = _mix(free, {"bare": 1.0, "open": 1.0, "rx": 1.8, "ry": 0.4, "rz": 4.6, "lx": -0.4, "ly": 3.4, "lz": 2.6,
                        "pitch": 0.2, "cpitch": 0.24, "nod": 0.42, "bob": 0.45, "cape": 0.4, "orbwide": 0.7,
                        "ringsize": 0.45, "orbit": 3.0}, 1.0)
    flung["cpitch"], flung["nod"] = 0.24, 0.42
    letgo = [(0.0, rest), (0.7, stare), (1.6, opening), (1.95, _mix(opening, {"open": 1.0, "ly": -1.0}, 1.0)),
             (2.02, _mix(opening, {"bare": 1.0, "open": 1.0, "ly": -1.2}, 1.0)), (2.5, flung),
             (3.2, _mix(free, {"orbit": math.tau, "ry": 0.8, "bare": 1.0}, 1.0))]
    # The hand snaps shut on the chain and it goes down to its knee under the jerk.
    snatch = {"ly": -0.8, "lz": 0.5, "open": -0.1, "bob": -0.6, "ctwist": 0.3, "pitch": -0.05, "curl": 1.0}
    knelt = {"ly": -0.3, "bob": -2.45, "pitch": -0.22, "cpitch": -0.2, "nod": -0.42, "rx": -0.9, "ry": 2.2,
             "rz": -2.25, "rpitch": 0.3, "rfollow": 0.0, "curl": 0.7, "fyl": -1.6, "fyr": 0.9, "ringsize": -0.3,
             "orbwide": 0.1, "swing": 0.3}
    heave = _mix(knelt, {"bob": -2.15, "cpitch": -0.1, "nod": -0.24}, 1.0)
    caught = [(0.0, _mix(free, {"bare": 1.0}, 1.0)), (0.42, _mix(snatch, {"bare": 1.0, "open": 0.6}, 1.0)),
              (0.6, snatch), (0.95, knelt), (1.5, heave), (2.1, knelt), (2.65, heave), (3.0, knelt), (3.6, rest)]
    # It takes the chain again and hauls it home with both arms: the deck answers in a ring.
    both = {"rx": -7.4, "ry": -2.0, "rz": 3.0, "ly": -0.8, "open": 0.0, "ctwist": 0.55, "bob": -0.7, "pitch": -0.1,
            "curl": 1.1, "look": 0.3}
    heaved = {"rx": -4.6, "ry": 0.8, "rz": 7.6, "ly": 2.0, "lz": 2.6, "pitch": 0.24, "cpitch": 0.2, "nod": 0.3,
              "bob": 0.4, "curl": 1.1, "swing": -0.8, "ringsize": 0.3}
    driven = {"rx": -3.6, "ry": 4.2, "rz": -2.3, "ly": 0.9, "lz": -1.6, "pitch": -0.34, "cpitch": -0.22, "nod": -0.1,
              "bob": -1.5, "lunge": 0.6, "rpitch": 1.2, "rfollow": 0.0, "curl": 0.9, "swing": 1.0}
    haulback = [(0.0, _mix(free, {"bare": 1.0, "ry": 0.8}, 1.0)),
                (0.6, _mix(both, {"bare": 1.0, "open": 0.9, "ly": -1.2}, 1.0)), (0.85, both), (1.35, heaved),
                (1.7, driven), (2.4, _mix(driven, rest, 0.2)), (3.2, rest)]
    # Thrown stones: it lifts its face, and they leave it one after another.
    draw = {"cpitch": 0.2, "nod": 0.3, "bob": 0.3, "pitch": 0.1, "rx": 1.2, "rz": 2.0, "ry": -0.6, "curl": -0.2,
            "orbwide": 0.6, "orbit": math.tau, "ringsize": 0.3, "cape": 0.2}
    stones_start = [(0.0, rest), (0.9, _mix(draw, {"orbit": 3.4}, 1.0)), (1.4, draw)]

    def stones_loop(t):
        out = dict(draw)
        long = 2.0
        jab = max(bell(t, 0.4 * k - 0.02, 0.34) for k in range(5))
        out.update({"nod": draw["nod"] - 0.5 * jab, "lunge": 0.35 * jab, "cpitch": draw["cpitch"] - 0.14 * jab,
                    "orbit": math.tau + math.tau * t / long, "ringsize": 0.3 - 0.2 * jab})
        for k in range(5):
            out["h%d" % k] = 1.0 if t >= 0.4 * k else 0.0
        return out

    def stones_end(t):
        out = _keys(t, [(0.0, dict(draw, h0=1.0, h1=1.0, h2=1.0, h3=1.0, h4=1.0)),
                        (0.8, dict(rest, orbit=0.0))])
        out["orbit"] = math.tau + 0.0 * t
        return out

    # A roar that has no mouth: it opens to the sky, and the stones fly wide.
    bellow = {"cpitch": 0.28, "nod": 0.5, "pitch": 0.12, "bob": 0.25, "rx": 1.8, "rz": 2.8, "ry": -0.5, "curl": -0.3,
              "orbwide": 0.9, "orbit": 3.4, "ringsize": 0.5, "lz": 0.8, "swing": -0.5, "cape": 0.35}
    roar = [(0.0, rest), (0.4, {"bob": -0.5, "pitch": -0.12, "nod": -0.2}), (0.85, bellow),
            (1.7, _mix(bellow, {"orbit": 5.6, "nod": 0.42}, 1.0)), (2.4, dict(rest, orbit=math.tau))]
    # Before the fight it stands with its back to the party, looking at the hole.
    stood = {"spin": math.pi, "off": -STANDS_OFF, "nod": 0.12, "cpitch": 0.04, "curl": 0.2, "ringsize": -0.1}

    def wait(t):
        out = _mix(breathe(t, WAIT_LONG), stood, 1.0)
        out["nod"] = stood["nod"] + 0.03 * math.sin(math.tau * t / WAIT_LONG)
        out["spin"], out["off"], out["ringsize"] = math.pi, -STANDS_OFF, -0.1
        return out

    ready = {"bob": -0.1, "nod": 0.06, "curl": 0.15, "orbit": math.tau, "ringsize": 0.1}
    looked = dict(stood, look=1.25, ctwist=0.25, nod=0.02, ringsize=0.35)

    def wake(t):
        out = _keys(t, [(0.0, stood), (0.35, stood), (1.15, looked), (1.6, looked),
                        (2.2, dict(_mix(looked, {}, 0.5), spin=math.pi * 0.5, off=-STANDS_OFF * 0.55, look=0.6,
                                   ringsize=0.3)),
                        (3.0, ready)])
        # Two heavy steps as it comes round.
        out["fzr"] = 1.0 * bell(t, 1.55, 0.65)
        out["fzl"] = 1.0 * bell(t, 2.25, 0.65)
        out["bob"] = out.get("bob", 0.0) - 0.45 * bell(t, 2.1, 0.3) - 0.45 * bell(t, 2.8, 0.3)
        out["orbit"] = math.tau * t / 3.0
        out["ringwob"] = math.tau * t / 3.0
        return out

    heap = {"bob": -3.0, "pitch": -0.3, "cpitch": -0.26, "nod": -0.45, "rx": -0.8, "ry": 2.0, "rz": -2.2,
            "rpitch": 0.4, "rfollow": 0.0, "fyl": -1.4, "fyr": 1.0, "ringsize": -0.6, "orbfall": 0.62, "curl": 0.7}
    arrival = [(0.0, heap), (1.0, _mix(heap, {"nod": 0.1, "ringsize": 0.2, "orbfall": 0.45}, 0.7)),
               (2.1, {"bob": -1.2, "pitch": -0.14, "nod": 0.05, "orbit": 3.0, "rz": -0.9, "ry": 1.0}), (3.0, ready),
               (3.75, up), (4.2, flat), (4.7, _mix(flat, rest, 0.3)), (5.2, rest)]
    # It reels, goes down on its knees to the hole, reaches for it, and its hand comes open.
    hurt = {"cpitch": 0.24, "nod": 0.4, "bob": 0.2, "rx": 1.4, "rz": 3.0, "curl": -0.2, "lunge": -0.4,
            "ringsize": 0.4, "orbwide": 0.5, "orbit": 1.6, "ly": 0.4}
    buckle = {"bob": -1.6, "pitch": -0.2, "nod": -0.2, "rx": 0.6, "ry": 1.0, "rz": -0.4, "fyl": -0.8, "fyr": 0.5,
              "orbit": 2.6, "ly": 1.0, "lz": -0.4}
    kneel = {"bob": -2.55, "pitch": -0.04, "cpitch": 0.04, "nod": 0.06, "rx": -0.6, "ry": 2.4, "rz": -2.3,
             "rpitch": 0.35, "rfollow": 0.0, "curl": 0.55, "fyl": -1.7, "fyr": 0.9, "ringsize": 0.0, "orbit": 3.4}
    # The hand it has left goes up before the hole, where it can be seen from anywhere behind it, shuts on nothing, and
    # then its fingers come away one by one.
    reaching = dict(kneel, lx=0.4, ly=6.8, lz=4.8, lfollow=0.6, open=0.6, slip=1.0, cpitch=0.06, nod=0.2,
                    ctwist=-0.18, orbfall=0.15, orbit=4.0)
    closing = dict(reaching, open=0.0, lz=5.1, nod=0.24, orbfall=0.3)
    one = dict(closing, open0=1.45, orbfall=0.45)
    two = dict(one, open1=1.45, orbfall=0.55)
    three = dict(two, open2=1.45, lz=4.7)
    four = dict(three, open3=1.45, lz=4.3, nod=0.1)
    gone = dict(kneel, lx=3.2, ly=6.6, lz=-2.7, lfollow=0.5, slip=1.0, bare=1.0, open=0.0, open0=1.0, open1=1.0,
                open2=1.0, open3=1.0, nod=-0.3, cpitch=-0.1, orbfall=1.0, ringsize=-0.96, orbit=4.6)
    death_keys = [(0.0, rest), (0.45, hurt), (1.2, buckle), (2.0, kneel), (2.15, dict(kneel, ly=1.6)),
                  (2.6, dict(_mix(kneel, reaching, 0.6), slip=0.6)), (3.0, reaching), (3.6, closing), (4.05, closing),
                  (4.2, one), (4.45, one), (4.6, two), (4.85, two), (5.0, three), (5.25, three), (5.4, four),
                  (5.75, _mix(four, {"ringsize": -0.1}, 0.1)), (6.4, gone)]
    death = keyed(death_keys, shake=(3.0, 1.0, 0.05))

    # What it does with both arms free: the blow of its right hand as ever, the left flung wide of it, no chain.
    def unbound(pose):
        def freed(t):
            out = dict(pose(t))
            for key, value in (("lx", 0.9), ("ly", 4.4), ("lz", -1.3)):
                out[key] = out.get(key, 0.0) * 0.3 + value
            out.update({"open": 0.75, "bare": 1.0, "lfollow": 0.5})
            return out

        return freed

    def clip(name, seconds, pose, loop=False, speed=0.0, fps=24.0):
        return vat.Clip(name, seconds, lambda t: apply(pose(t)), loop=loop, speed=speed, fps=fps)

    def socket(name, time, point):
        return vat.Socket(name, name, time, lambda: Vector(point))

    vat.bake_bones(obj, armature, [
        clip("idle", idle_long, idle, loop=True, fps=12.0),
        clip("idle@3", idle_long, idle_free, loop=True, fps=16.0),
        clip("walk", cycle, walk, loop=True, speed=speed, fps=20.0),
        clip("walk@3", cycle, walk_free, loop=True, speed=speed, fps=20.0),
        clip("sweep", 2.6, keyed(sweep)),
        clip("palm", 2.8, keyed(palm)),
        clip("sweep@3", 2.6, unbound(keyed(sweep))),
        clip("palm@3", 2.8, unbound(keyed(palm))),
        clip("stones@3", 1.4, unbound(keyed(stones_start))),
        clip("stones_loop@3", 2.0, unbound(stones_loop), loop=True),
        clip("stones_end@3", 0.8, unbound(stones_end)),
        clip("lash", 2.8, keyed(lash)),
        clip("stones", 1.4, keyed(stones_start)),
        clip("stones_loop", 2.0, stones_loop, loop=True, fps=24.0),
        clip("stones_end", 0.8, stones_end),
        clip("press", 2.6, keyed(press, shake=(1.3, 1.0, 0.06))),
        clip("haul", 3.0, keyed(haul, shake=(1.0, 0.7, 0.08))),
        clip("letgo", 3.2, keyed(letgo, shake=(1.1, 0.9, 0.1))),
        clip("caught", 3.6, keyed(caught, shake=(0.7, 0.9, 0.12))),
        clip("haulback", 3.2, keyed(haulback, shake=(0.8, 0.8, 0.1))),
        clip("roar", 2.4, keyed(roar, shake=(0.85, 1.1, 0.1))),
        clip("arrival", 5.2, keyed(arrival, shake=(0.5, 1.6, 0.1))),
        clip("wait", WAIT_LONG, wait, loop=True, fps=8.0),
        clip("wake", 3.0, wake),
        clip("reel", 1.2, death),
        clip("death", 6.4, death),
    ], out_dir, sockets=[
        socket("sweep", 1.3, (0.0, 6.0, 1.0)),
        socket("palm", 1.5, (1.5, 7.0, 0.3)),
        socket("lash", 1.6, (1.5, 7.0, 0.5)),
        socket("stones", 1.4, (0.0, 3.5, 10.5)),
        socket("press", 1.4, (1.5, 6.5, 0.3)),
        socket("haul", 1.8, (-3.0, -3.0, 6.0)),
        socket("letgo", 2.0, (-5.7, -3.7, 5.2)),
        socket("caught", 0.6, (-5.7, -3.7, 5.2)),
        socket("haulback", 1.7, (0.0, 6.0, 0.5)),
        socket("roar", 0.85, (0.0, 3.5, 10.5)),
        socket("arrival", 4.2, (1.5, 7.0, 0.3)),
    ])
    _alias(obj.name, out_dir, "attack", "palm")
    for of in ("sweep", "palm", "stones"):
        _strike(obj.name, out_dir, of + "@3", of)


def _strike(name, out_dir, alias, of):
    """The clip `alias` strikes when the clip `of` does."""
    import json
    import os

    path = os.path.join(out_dir, name + ".anim.json")
    with open(path) as fh:
        meta = json.load(fh)
    meta["sockets"][alias] = dict(meta["sockets"][of], clip=alias)
    with open(path, "w") as fh:
        json.dump(meta, fh, indent="\t")
        fh.write("\n")


def _alias(name, out_dir, alias, of):
    """The clip `alias` is the clip `of`, strike and all, without baking its frames twice."""
    import json
    import os

    path = os.path.join(out_dir, name + ".anim.json")
    with open(path) as fh:
        meta = json.load(fh)
    meta["clips"][alias] = meta["clips"][of]
    meta["sockets"][alias] = dict(meta["sockets"][of], clip=alias)
    with open(path, "w") as fh:
        json.dump(meta, fh, indent="\t")
        fh.write("\n")
