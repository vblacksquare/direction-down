"""Animations of the Pillar (hollow_pillar.py), baked by vat.bake_bones.

Its left hand is up under the brim, holding the slab it tore off the ceiling, and it walks and strikes with the right
one (idle, walk). While it lets go of the vault it fights with both (idle@3, walk@3: the game shows these in their place
for as long as the vault sinks). Everything about it is heavy: it sinks before it lifts, holds at the top, comes down
fast and settles. Its legs go on stepping as it throws rock, for it walks meanwhile.

Blender space: front +Y, up +Z. A positive turn about X lifts what points forwards.
"""

import math

from mathutils import Matrix, Vector

import army
import vat
from army_anim import _keys, _root, _turn
from hollow_listener_anim import _bone, _reach

SIDES = (("l", -1.0), ("r", 1.0))
# Where each fist and foot is in the walk cycle.
ARM_PHASE = {"l": 0.5, "r": 0.0}
LEG_PHASE = {"l": 0.05, "r": 0.55}


def _mix(a, b, f):
    return {n: a.get(n, 0.0) + (b.get(n, 0.0) - a.get(n, 0.0)) * f for n in set(a) | set(b)}


def animate(obj, out_dir):
    rigging = army.RIGS[obj.name]
    joints, names = rigging["joints"], rigging["bones"]
    layer = obj.data.attributes["bone"].data
    armature = vat.rig(obj, [names[layer[i].value - 1] for i in range(len(obj.data.vertices))])
    core, neck, jaw = joints["core"], joints["neck"], joints["jaw"]

    def put(name, matrix):
        vat.set_bone(armature, name, matrix)

    def apply(p):
        root = _root(p)
        body = Matrix.Translation((p.get("sway", 0.0), p.get("lunge", 0.0), p.get("bob", 0.0))) \
            @ _turn(core, p.get("pitch", 0.0), p.get("roll", 0.0), p.get("twist", 0.0))
        hood = body @ _turn(neck, p.get("nod", 0.0), p.get("tilt", 0.0), p.get("look", 0.0))
        put("body", root @ body)
        put("hood", root @ hood)
        put("jaw", root @ hood @ _turn(jaw, -p.get("gape", 0.0), 0.0, 0.0))
        for side, s in SIDES:
            shoulder, elbow, wrist = (joints[n + side] for n in ("shoulder_", "elbow_", "wrist_"))
            step = Vector((s * p.get("hx_" + side, 0.0), p.get("hy_" + side, 0.0), p.get("hz_" + side, 0.0)))
            shoulder2 = body @ shoulder
            elbow2, wrist2 = _reach(shoulder2, wrist + step, (elbow - shoulder).length, (wrist - elbow).length,
                                    Vector((s, -0.55, 0.1)))
            put("arm_" + side, root @ _bone(shoulder, elbow, shoulder2, elbow2))
            put("fore_" + side, root @ _bone(elbow, wrist, elbow2, wrist2))
            # the fist keeps level with the ground unless the pose turns it
            put("hand_" + side, root @ Matrix.Translation(wrist2)
                @ _turn(Vector(), p.get("curl_" + side, 0.0), s * p.get("roll_" + side, 0.0), 0.0)
                @ Matrix.Translation(-wrist))
            hip, knee, foot = (joints[n + side] for n in ("hip_", "knee_", "foot_"))
            step = Vector((s * p.get("fx_" + side, 0.0), p.get("fy_" + side, 0.0), p.get("fz_" + side, 0.0)))
            hip2 = body @ hip
            knee2, foot2 = _reach(hip2, foot + step, (knee - hip).length, (foot - knee).length,
                                  Vector((s * 0.35, 1.0, 0.3)))
            put("thigh_" + side, root @ _bone(hip, knee, hip2, knee2))
            put("shin_" + side, root @ _bone(knee, foot, knee2, foot2))

    # The left hand under the brim, palm up.
    hold = {"hx_l": -0.1, "hy_l": -0.9, "hz_l": 9.7, "curl_l": 0.2, "roll_l": 3.0, "roll": -0.05, "tilt": -0.08}

    def held(pose):
        """A pose of the first two thirds: whatever it does, the left hand stays where it holds the slab."""
        out = dict(pose)
        for name in ("hx_l", "hy_l", "hz_l", "curl_l", "roll_l"):
            out[name] = hold[name]
        out["roll"] = out.get("roll", 0.0) + hold["roll"]
        out["tilt"] = out.get("tilt", 0.0) + hold["tilt"]
        return out

    def bell(t, at, long):
        u = (t - at) / long
        return math.sin(math.pi * u) if 0.0 <= u <= 1.0 else 0.0

    idle_long = 4.4

    def breathe(t):
        w = math.tau * t / idle_long
        return {"bob": 0.09 * math.sin(w), "pitch": 0.016 * math.sin(w), "nod": 0.022 * math.sin(w - 0.8),
                "gape": 0.04 + 0.05 * math.sin(w - 0.5), "look": 0.11 * math.sin(w), "twist": 0.025 * math.sin(w + 1.0)}

    def idle(t):
        out = held(breathe(t))
        out["hz_l"] += 0.09 * math.sin(math.tau * t / idle_long)  # the weight of it
        return out

    def idle_free(t):
        out = breathe(t)
        out.update({"pitch": out["pitch"] - 0.07, "bob": out["bob"] - 0.2, "gape": out["gape"] + 0.18,
                    "hz_r": 0.34 * bell(t, 1.0, 0.7), "hz_l": 0.34 * bell(t, 3.1, 0.7)})
        return out

    hand_stride, hand_duty, foot_stride, cycle = 2.6, 0.66, 2.0, 1.7
    speed = hand_stride / (hand_duty * cycle)
    foot_duty = foot_stride / (speed * cycle)

    def step(u, stride, duty, lift):
        if u < duty:   # on the ground, carried back under the body
            return stride * (0.5 - u / duty), 0.0
        s = (u - duty) / (1.0 - duty)
        return stride * (-0.5 + s * s * (3.0 - 2.0 * s)), lift * math.sin(math.pi * s)

    def gait(t, arms):
        u = (t / cycle) % 1.0
        w = math.tau * u
        out = {"bob": -0.4 + 0.16 * math.cos(w * 2.0 + 0.7), "pitch": -0.07 + 0.025 * math.sin(w * 2.0),
               "roll": 0.055 * math.sin(w), "twist": 0.07 * math.cos(w), "sway": -0.18 * math.sin(w),
               "nod": 0.045 * math.sin(w * 2.0 + 1.2), "gape": 0.1 + 0.05 * math.sin(w * 2.0)}
        for side in arms:
            y, z = step((u + ARM_PHASE[side]) % 1.0, hand_stride, hand_duty, 1.3)
            out["hy_" + side], out["hz_" + side] = y + 0.15, z
        for side, _s in SIDES:
            y, z = step((u + LEG_PHASE[side]) % 1.0, foot_stride, foot_duty, 0.7)
            out["fy_" + side], out["fz_" + side] = y, z
        return out

    def walk(t):
        out = held(gait(t, "r"))
        out["hz_l"] += 0.4 - 0.16 * math.cos(math.tau * 2.0 * t / cycle + 0.7)  # it keeps the slab level as it goes
        return out

    def keyed(keys, shake=None):
        def pose(t):
            out = _keys(t, keys)
            if shake:
                at, long, amount = shake
                out["sway"] = out.get("sway", 0.0) + amount * bell(t, at, long) * math.sin(t * 47.0)
                out["tilt"] = out.get("tilt", 0.0) + amount * 0.25 * bell(t, at, long) * math.sin(t * 39.0)
            return out

        return pose

    rest = {}
    one = held(rest)
    # The right fist goes up and back over its shoulder and comes down flat in front.
    slam = [(0.0, one),
            (0.45, held({"bob": -0.35, "pitch": -0.06, "twist": -0.12})),
            (1.0, held({"bob": 0.35, "pitch": 0.2, "twist": -0.3, "hz_r": 8.0, "hy_r": -0.9, "hx_r": 0.8,
                        "curl_r": 0.7, "gape": 0.45, "nod": 0.1})),
            (1.3, held({"bob": 0.45, "pitch": 0.25, "twist": -0.36, "hz_r": 8.5, "hy_r": -1.1, "hx_r": 0.8,
                        "curl_r": 0.8, "gape": 0.55, "nod": 0.12})),
            (1.5, held({"bob": -0.95, "pitch": -0.3, "twist": 0.22, "lunge": 0.7, "hz_r": -0.15, "hy_r": 1.7,
                        "hx_r": -0.9, "gape": 0.15, "nod": -0.1, "wide": 0.02})),
            (1.95, held({"bob": -0.85, "pitch": -0.26, "twist": 0.2, "lunge": 0.65, "hz_r": -0.15, "hy_r": 1.7,
                         "hx_r": -0.9, "gape": 0.25})),
            (2.5, one)]
    # It reaches up behind itself, tears a block out of its own back, and flings it.
    reach_back = held({"pitch": 0.14, "twist": -0.5, "hz_r": 8.2, "hy_r": -4.4, "hx_r": -0.7, "curl_r": 1.8,
                       "gape": 0.2, "look": 0.2})
    cocked = held({"pitch": 0.22, "twist": -0.34, "hz_r": 8.6, "hy_r": -2.2, "hx_r": 1.1, "curl_r": 0.9,
                   "gape": 0.4, "bob": 0.2})
    flung = held({"pitch": -0.24, "twist": 0.34, "lunge": 0.5, "bob": -0.5, "hz_r": 3.6, "hy_r": 3.0, "hx_r": -0.9,
                  "curl_r": -0.5, "gape": 0.55})
    throw = [(0.0, one), (0.3, held({"bob": -0.3, "twist": 0.1})), (0.8, reach_back), (1.0, cocked), (1.2, flung)]
    hurl_again = [(0.0, flung), (0.22, reach_back), (0.42, cocked), (0.6, flung)]
    throw_end = [(0.0, flung), (0.35, held({"pitch": -0.12, "bob": -0.3, "hz_r": 1.4, "hy_r": 1.6})), (0.9, one)]
    # Half its walking pace, under whatever the arm does: a leg cycle of 1.2 s, so that the throw and its loop join.
    pace, step_duty, step_stride = 1.2, 0.65, 0.6

    def stepping(pose, amount):
        """`pose(t)` with the legs stepping on the spot, `amount(t)` of the full step."""
        def out(t):
            own = dict(pose(t))
            for side, _s in SIDES:
                y, z = step((t / pace + LEG_PHASE[side]) % 1.0, step_stride, step_duty, 0.45)
                own["fy_" + side] = own.get("fy_" + side, 0.0) + y * amount(t)
                own["fz_" + side] = own.get("fz_" + side, 0.0) + z * amount(t)
            own["sway"] = own.get("sway", 0.0) - 0.12 * amount(t) * math.sin(math.tau * t / pace)
            return own

        return out

    def throwing(keys):
        """The three clips of a throw made from its keys: [windup, loop of two throws, end]."""
        first, again, last = keyed(keys[0]), keyed(keys[1]), keyed(keys[2])
        return (stepping(first, lambda t: min(t / 0.3, 1.0)), stepping(lambda t: again(t % 0.6), lambda t: 1.0),
                stepping(last, lambda t: max(1.0 - t / 0.6, 0.0)))
    # The same with both hands its own: the left one stays on the floor and bears it.
    def freed(keys):
        out = []
        for t, pose in keys:
            own = {n: v for n, v in pose.items() if n not in ("hx_l", "hy_l", "hz_l", "curl_l", "roll_l")}
            own["roll"] = own.get("roll", 0.0) - hold["roll"]
            own["tilt"] = own.get("tilt", 0.0) - hold["tilt"]
            own["bob"] = own.get("bob", 0.0) - 0.2
            out.append((t, own))
        return out

    # It takes its hand from the slab, throws both fists up and brings them down on the floor: they are its own now.
    flail = {"bob": 0.6, "pitch": 0.3, "nod": 0.2, "gape": 0.8, "hz_r": 5.6, "hz_l": 7.4, "hx_r": 1.6, "hx_l": 1.6,
             "curl_r": 1.0, "curl_l": 1.0, "tall": 0.05}
    stomp = {"bob": -1.2, "pitch": -0.24, "nod": -0.1, "gape": 0.4, "hx_r": 1.1, "hx_l": 1.1, "hy_r": 0.7,
             "hy_l": 0.7, "wide": 0.05, "tall": -0.04}
    loose = {"bob": -0.2, "pitch": -0.07, "gape": 0.2}
    letgo = [(0.0, one), (0.45, held({"bob": -0.6, "pitch": -0.14})), (1.1, flail),
             (1.3, _mix(flail, {"bob": 0.9, "pitch": 0.4}, 0.8)), (1.5, stomp), (1.75, _mix(stomp, loose, 0.15)),
             (2.2, loose)]
    # It reaches up and takes the vault on its back again, and its knees give under the weight.
    under = held({"bob": -0.2, "pitch": 0.08, "nod": 0.1, "gape": 0.55})
    landed = held({"bob": -1.4, "pitch": -0.24, "nod": -0.3, "gape": 0.1, "tall": -0.05, "wide": 0.03})
    catch = [(0.0, loose), (0.6, under), (0.75, landed), (1.4, held({"bob": -0.6, "pitch": -0.1})), (2.0, one)]
    # ... the same when it was made to: down to its knees, and it stays there heaving.
    knelt = held({"bob": -2.1, "pitch": -0.28, "nod": -0.46, "gape": -0.1, "hz_r": -0.15, "hx_r": 1.5, "hy_r": 0.6,
                  "fx_l": 0.5, "fx_r": 0.5, "wide": 0.05, "tall": -0.07})
    heaves = held({"bob": -1.8, "pitch": -0.2, "nod": -0.3, "gape": 0.6, "hz_r": -0.15, "hx_r": 1.5, "hy_r": 0.6,
                   "fx_l": 0.5, "fx_r": 0.5})
    caught = [(0.0, loose), (0.6, under), (0.8, knelt), (1.35, heaves), (1.9, knelt), (2.45, heaves),
              (3.2, one)]
    # Both hands up to meet what comes down.
    raised = {"hz_r": 8.4, "hz_l": 8.8, "hx_r": 0.5, "hx_l": 0.3, "hy_r": -0.5, "hy_l": -0.7, "curl_r": 1.0,
              "curl_l": 0.4, "roll_l": 1.8, "bob": 0.2, "pitch": 0.2, "nod": 0.24, "gape": 0.45}
    brace = [(0.0, loose), (0.6, {"bob": -0.9, "pitch": -0.18, "gape": 0.2}), (1.4, raised),
             (2.4, _mix(raised, {"bob": -0.7, "gape": 0.7}, 0.85)), (2.6, raised)]
    # A stone in its throat: it gags, doubles over and heaves.
    gagging = held({"pitch": 0.26, "nod": 0.36, "gape": 0.9, "hz_r": 3.2, "hx_r": 0.9, "curl_r": 1.0, "bob": 0.2,
                    "lunge": -0.3})
    doubled = held({"bob": -1.5, "pitch": -0.36, "nod": -0.3, "gape": 0.75, "lunge": 0.8, "hz_r": -0.1, "hy_r": 0.8})
    shut = held({"bob": -0.9, "pitch": -0.18, "nod": -0.1, "gape": -0.4, "lunge": 0.4})
    choke = [(0.0, held({"bob": -0.55, "nod": 0.3, "gape": 0.8, "wide": 0.06})),
             (0.3, held({"bob": -0.8, "pitch": -0.26, "gape": -0.4, "lunge": 1.0})), (0.75, gagging), (1.15, doubled),
             (1.55, shut), (1.95, doubled), (2.45, held({"bob": -0.6, "pitch": -0.1, "gape": 0.2})), (3.0, one)]
    # It rears and drives the slab up into what is left of the ceiling, and shakes it.
    up = held({"bob": 0.7, "pitch": 0.34, "nod": 0.22, "gape": 0.7, "hz_r": 6.2, "hy_r": 0.4, "hx_r": 0.5,
               "curl_r": 1.2, "tall": 0.05, "wide": -0.02})
    shake = [(0.0, one), (0.55, held({"bob": -0.75, "pitch": -0.14, "nod": -0.14, "gape": 0.05, "tall": -0.04})),
             (1.45, up), (1.8, _mix(up, held({"bob": 0.95, "pitch": 0.38, "nod": 0.3}), 1.0)),
             (2.25, held({"bob": -0.55, "pitch": -0.08, "hz_r": 0.0, "gape": 0.2})), (2.8, one)]
    # The mouth opens to its widest and draws the air of the hall in, then shuts on what it drew.
    wide = held({"bob": -0.45, "pitch": -0.1, "nod": 0.24, "gape": 0.62, "lunge": 0.2, "wide": 0.05, "hz_r": 0.0,
                 "hx_r": 0.7})
    bite = held({"bob": -0.9, "pitch": -0.32, "lunge": 1.35, "nod": -0.14, "gape": -0.42, "hx_r": 0.4})
    inhale = [(0.0, one), (0.5, held({"bob": -0.2, "pitch": 0.12, "gape": 0.1})), (1.2, wide),
              (2.35, held(dict({"bob": -0.55, "pitch": -0.04, "nod": 0.34, "gape": 0.8, "wide": 0.08, "tall": 0.03,
                                "hx_r": 0.8}))),
              (2.6, bite), (3.05, bite), (3.6, one)]
    # Both fists over its head, and everything it weighs after them.
    high = {"bob": 0.7, "pitch": 0.38, "nod": 0.16, "gape": 0.7, "lunge": -0.3, "hz_r": 8.4, "hz_l": 8.4,
            "hy_r": -0.3, "hy_l": -0.3, "hx_r": -0.6, "hx_l": -0.6, "curl_r": 0.8, "curl_l": 0.8}
    down = {"bob": -1.5, "pitch": -0.36, "nod": -0.14, "gape": 0.2, "lunge": 0.7, "hz_r": -0.1, "hz_l": -0.1,
            "hy_r": 1.7, "hy_l": 1.7, "hx_r": -0.5, "hx_l": -0.5, "wide": 0.04, "tall": -0.03}
    smash = [(0.0, rest), (0.45, {"bob": -0.55, "pitch": -0.12}), (1.15, high),
             (1.4, _mix(high, {"bob": 0.9, "pitch": 0.44, "hz_r": 8.9, "hz_l": 8.9, "gape": 0.9}, 0.6)),
             (1.6, down), (2.1, _mix(down, rest, 0.08)), (2.8, rest)]
    # Rears and roars; the slab shudders over it.
    reared = {"bob": 0.35, "pitch": 0.24, "nod": 0.24, "gape": 0.75, "hz_r": 1.8, "hx_r": 1.2, "curl_r": 0.6}
    roar = [(0.0, one), (0.35, held({"bob": -0.45, "pitch": -0.12, "nod": -0.1})), (0.7, held(reared)),
            (1.7, held(dict(reared, gape=0.68))), (2.4, one)]
    # A heap of fallen rock that heaves itself up: the slab first, then its fists, then all of it.
    heap = {"rise": -13.0, "nod": -0.45, "pitch": -0.2, "gape": -0.3, "bob": -1.2}
    arrival = [(0.0, heap), (0.9, {"rise": -6.0, "nod": -0.4, "pitch": -0.18, "gape": -0.3, "bob": -1.2}),
               (1.7, {"rise": -2.6, "nod": -0.3, "bob": -1.6, "pitch": -0.2, "gape": -0.2, "hz_r": 3.4,
                      "hz_l": 2.4, "hy_r": 0.8}),
               (2.3, {"rise": -0.5, "bob": -1.7, "pitch": -0.22, "nod": -0.25, "hz_r": -0.1, "hz_l": -0.1,
                      "hy_r": 0.6, "hy_l": 0.6}),
               (2.7, {"bob": -0.9, "pitch": -0.1, "nod": -0.1, "gape": 0.1}),
               (3.0, held({"bob": 0.6, "pitch": 0.3, "nod": 0.22, "gape": 0.8, "hz_r": 2.4, "hx_r": 1.3,
                           "curl_r": 0.7, "tall": 0.04})),
               (3.8, held(reared)), (4.6, one)]
    # The hand that held the slab gives way; it goes to its knees, and the ceiling it carried comes down on it.
    death = [(0.0, one),
             (0.5, {"bob": 0.3, "pitch": 0.22, "nod": 0.2, "gape": 0.7, "hz_r": 2.2, "hz_l": 5.0, "hx_l": 0.6,
                    "roll_l": 1.2}),
             (1.3, {"bob": -0.6, "pitch": 0.0, "roll": 0.1, "tilt": 0.14, "gape": 0.3, "hz_l": 6.2, "hx_l": 0.3,
                    "roll_l": 1.4, "hz_r": 0.0, "hx_r": 0.4}),
             (2.2, {"bob": -1.5, "pitch": -0.1, "roll": -0.04, "nod": -0.12, "gape": 0.4, "hz_l": 3.0, "hx_l": 1.2,
                    "hx_r": 0.8, "hy_r": 0.8, "fx_l": 0.4, "fx_r": 0.4}),
             (2.95, {"bob": -2.7, "pitch": -0.26, "nod": -0.5, "gape": -0.05, "hz_l": -0.2, "hz_r": -0.2,
                     "hx_l": 2.0, "hx_r": 2.0, "hy_l": 0.6, "hy_r": 1.0, "fx_l": 0.8, "fx_r": 0.8, "fy_l": -0.4,
                     "fy_r": -0.4, "wide": 0.06, "tall": -0.06}),
             (3.2, {"bob": -2.55, "pitch": -0.24, "nod": -0.4, "gape": 0.05, "hx_l": 2.0, "hx_r": 2.0, "hy_l": 0.6,
                    "hy_r": 1.0, "fx_l": 0.8, "fx_r": 0.8, "fy_l": -0.4, "fy_r": -0.4, "wide": 0.04,
                    "tall": -0.04}),
             (3.5, {"bob": -2.75, "pitch": -0.26, "nod": -0.52, "gape": -0.1, "hz_l": -0.2, "hz_r": -0.2,
                    "hx_l": 2.05, "hx_r": 2.05, "hy_l": 0.6, "hy_r": 1.0, "fx_l": 0.8, "fx_r": 0.8, "fy_l": -0.4,
                    "fy_r": -0.4, "wide": 0.07, "tall": -0.08}),
             (4.6, {"bob": -2.75, "pitch": -0.26, "nod": -0.52, "gape": -0.1, "hz_l": -0.2, "hz_r": -0.2,
                    "hx_l": 2.05, "hx_r": 2.05, "hy_l": 0.6, "hy_r": 1.0, "fx_l": 0.8, "fx_r": 0.8, "fy_l": -0.4,
                    "fy_r": -0.4, "wide": 0.07, "tall": -0.08})]

    def clip(name, seconds, pose, loop=False, speed=0.0, fps=12.0):
        return vat.Clip(name, seconds, lambda t: apply(pose(t)), loop=loop, speed=speed, fps=fps)

    def socket(name, time, point):
        return vat.Socket(name, name, time, lambda: Vector(point))

    held_throw = throwing((throw, hurl_again, throw_end))
    free_throw = throwing((freed(throw), freed(hurl_again), freed(throw_end)))

    vat.bake_bones(obj, armature, [
        clip("idle", idle_long, idle, loop=True, fps=6.0),
        clip("idle@3", idle_long, idle_free, loop=True, fps=8.0),
        clip("walk", cycle, walk, loop=True, speed=speed, fps=14.0),
        clip("walk@3", cycle, lambda t: gait(t, "lr"), loop=True, speed=speed, fps=14.0),
        clip("slam", 2.5, keyed(slam)),
        clip("throw", 1.2, held_throw[0]),
        clip("throw_loop", 1.2, held_throw[1], loop=True, fps=16.0),
        clip("throw_end", 0.9, held_throw[2]),
        clip("shake", 2.8, keyed(shake, shake=(1.5, 0.8, 0.3))),
        clip("inhale", 3.6, keyed(inhale, shake=(1.3, 1.1, 0.07))),
        clip("smash", 2.8, keyed(smash)),
        clip("throw_free", 1.2, free_throw[0]),
        clip("throw_free_loop", 1.2, free_throw[1], loop=True, fps=16.0),
        clip("throw_free_end", 0.9, free_throw[2]),
        clip("inhale_free", 3.6, keyed(freed(inhale), shake=(1.3, 1.1, 0.07))),
        clip("letgo", 2.2, keyed(letgo, shake=(0.5, 0.7, 0.12))),
        clip("catch", 2.0, keyed(catch, shake=(0.75, 0.8, 0.16))),
        clip("caught", 3.2, keyed(caught, shake=(0.8, 1.8, 0.16))),
        clip("brace", 2.6, keyed(brace, shake=(1.5, 1.1, 0.14))),
        clip("choke", 3.0, keyed(choke, shake=(0.6, 1.8, 0.22))),
        clip("choke_free", 3.0, keyed(freed(choke), shake=(0.6, 1.8, 0.22))),
        clip("roar", 2.4, keyed(roar, shake=(0.7, 1.1, 0.14))),
        clip("arrival", 4.6, keyed(arrival, shake=(0.2, 2.2, 0.16))),
        clip("death", 4.6, keyed(death, shake=(0.5, 1.6, 0.2))),
    ], out_dir, sockets=[
        socket("slam", 1.5, (2.9, 4.6, 0.2)),
        socket("throw", 1.2, (2.6, 3.6, 7.5)),
        socket("shake", 1.8, (0.0, 2.0, 12.0)),
        socket("inhale", 2.6, (0.0, 3.6, 5.5)),
        socket("smash", 1.6, (0.0, 4.6, 0.2)),
        socket("throw_free", 1.2, (2.6, 3.6, 7.5)),
        socket("inhale_free", 2.6, (0.0, 3.6, 5.5)),
        socket("letgo", 1.5, (0.0, 4.6, 0.2)),
        socket("catch", 0.6, (0.0, 0.0, 12.0)),
        socket("caught", 0.6, (0.0, 0.0, 12.0)),
        socket("brace", 2.4, (0.0, 0.0, 12.0)),
        socket("choke", 0.5, (0.0, 3.6, 5.5)),
        socket("choke_free", 0.5, (0.0, 3.6, 5.5)),
        socket("arrival", 3.0, (0.0, 2.6, 6.0)),
    ])
    _alias(obj.name, out_dir, "attack", "slam")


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
