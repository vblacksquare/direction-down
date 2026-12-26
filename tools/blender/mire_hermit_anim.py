"""Animations of the Hermit of the Mire (mire_hermit.py), baked by vat.py as bones.

The house on its back is what shows how far the fight has gone: its parts are bones of their own, and every clip is
made for one of three looks of it. Whole (the clips as they are), broken open ("<clip>@2": half the roof, the upper
logs and the chimney's top are gone) and gutted ("<clip>@3": the roof and the light are out of it, and the light hangs
before its face). "break2" and "break3" are the moments the pieces are torn off. The game picks "<clip>@n" for
standing and walking by the boss's health; its attacks name theirs (mods/core/mire_hermit.gd), and their timing matches
the windups there.

Blender space: front +Y, up +Z. A positive turn about X lifts what points forwards.
"""

import json
import math
import os

from mathutils import Matrix, Vector

import vat
from army_anim import _keys
from mire_hermit import GONE_2, GONE_3, HUT_BONES, LANTERN
from mire_rig import Rig, carry, move, reach, scale, turn

IDLE_TIME = 4.0
WALK_TIME = 1.1
STRIDE = 2.2  # metres a planted foot travels back under the body
DUTY = 0.6
SIDES = (("l", -1.0), ("r", 1.0))
# Windups and what follows them, seconds: as the attacks in mods/core/mire_hermit.gd.
ARRIVAL = 3.6
ARRIVAL_END = 1.4
LUNGE = 1.0
LUNGE_END = 0.9
TAIL = 0.85
TAIL_END = 0.8
TIMBER = 1.2
TIMBER_END = 0.9
BOG = 1.4
BOG_END = 1.0
LIGHTS = 2.0
LIGHTS_END = 1.0
BREAK = 1.6
BREAK_END = 0.8
DEATH_TIME = 3.6
# How deep it lies before it comes: the house alone stands over the bog, its window lit.
SUNK = 6.8
# Where the pieces torn off the house fly, metres: out, forwards, up.
FLIES = {
    "roof_r": (3.6, -0.5, 1.4), "wall_top": (3.0, -1.6, 0.4), "chimney_top": (1.6, -2.4, 2.2),
    "roof_l": (-3.6, -0.8, 1.6), "ridge": (0.6, -3.0, 2.6), "wall_front": (-2.6, 1.6, 0.6),
    "chimney": (2.4, -2.0, 1.0),
}
HIDDEN = 0.001


# The tip of its lower jaw as modelled, and how low a pose may take it.
CHIN = Vector((0.0, 6.6, 3.45))
CHIN_FLOOR = 0.35


def animate(obj, out_dir):
    rig = Rig(obj)
    j = rig.joints

    def hidden():
        return scale(j["core"], HIDDEN)

    def apply(p, stage):
        g = p.get
        rig.root = move(z=-g("sink", 0.0)) @ turn(Vector((0.0, 0.0, 0.1)), g("topple", 0.0), g("tip", 0.0),
                                                  g("spin", 0.0))
        body = move(g("sway", 0.0), g("lunge", 0.0), g("bob", 0.0)) @ turn(
            j["core"], g("pitch", 0.0), g("roll", 0.0), g("yaw", 0.0))
        stoop = (0.0, -0.05, -0.1)[stage - 1]  # the worse it goes, the lower it carries itself
        torso = body @ turn(j["waist"], g("bend", 0.0) + stoop, g("list", 0.0), g("twist", 0.0))
        rig.put("hips", body)
        rig.put("torso", torso)
        # The head hangs low: in a deep pose the neck lifts it so that the chin stays on the mud and not in it.
        gape = g("gape", 0.0) + (0.0, 0.02, 0.1)[stage - 1]
        lift = 0.0
        for _ in range(3):
            neck = torso @ turn(j["neck"], g("neck", 0.0) - stoop * 0.6 + lift, 0.0, g("neck_yaw", 0.0)) \
                @ move(y=g("crane", 0.0))
            head = neck @ turn(j["head"], g("nod", 0.0), g("tilt", 0.0), g("look", 0.0))
            jaw = head @ turn(j["jaw"], -gape)
            chin = jaw @ CHIN
            if chin.z >= CHIN_FLOOR:
                break
            lift += math.atan2(CHIN_FLOOR - chin.z, (chin - neck @ j["neck"]).length)
        rig.put("neck", neck)
        rig.put("head", head)
        rig.put("jaw", jaw)
        for side, s in SIDES:
            rig.put("whisk_" + side, head @ turn(j["whisk_" + side], g("whisk_lift", 0.0), s * g("whisk", 0.0)))
        sail = torso @ turn(j["curtain"], g("neck", 0.0) * 0.8 + g("nod", 0.0) * 0.35 + g("sail", 0.0))
        rig.put("curtain", sail)
        rig.put("curtain_l", sail @ turn(j["curtain_l"], g("flap", 0.0), g("billow", 0.0)))
        rig.put("curtain_r", hidden() if stage >= 3 else sail @ turn(j["curtain_r"], g("flap", 0.0) * 0.8,
                                                                     -g("billow", 0.0)))
        tail = body @ turn(j["tail_a"], g("tail_up", 0.0), 0.0, g("tail", 0.0))
        rig.put("tail_a", tail)
        tail = tail @ turn(j["tail_b"], g("tail_up", 0.0) * 0.5, 0.0, g("tail", 0.0) * 0.6 + g("tail_b", 0.0))
        rig.put("tail_b", tail)
        rig.put("tail_c", tail @ turn(j["tail_c"], g("tail_up", 0.0) * 0.4, 0.0, g("tail", 0.0) * 0.5 + g("tail_c", 0.0)))

        # ---- legs: the knee and the thigh reach for the heel, the long foot bone stands under it
        for side, s in SIDES:
            hip, knee, hock, ankle = (j[n + "_" + side] for n in ("hip", "knee", "hock", "ankle"))
            foot = ankle + Vector((s * g("fx_" + side, 0.0), g("fy_" + side, 0.0), g("fz_" + side, 0.0)))
            heel = foot + turn(Vector(), g("heel_" + side, 0.0)) @ (hock - ankle)
            start = body @ hip
            middle, end = reach(start, heel, (knee - hip).length, (hock - knee).length, Vector((s * 0.45, 1.0, 0.1)))
            rig.put("thigh_" + side, carry(hip, knee, start, middle))
            rig.put("shin_" + side, carry(knee, hock, middle, end))
            low = end + (foot - heel)
            rig.put("shank_" + side, carry(hock, ankle, end, low))
            rig.put("foot_" + side, Matrix.Translation(low) @ turn(Vector(), g("toe_" + side, 0.0))
                    @ Matrix.Translation(-ankle))

        # ---- arms: hands follow the body, or are planted where they are told ("plant_l", "plant_r": 1)
        hand_at = {}
        for side, s in SIDES:
            shoulder, elbow, wrist = (j[n + "_" + side] for n in ("shoulder", "elbow", "wrist"))
            goal = wrist + Vector((s * g("hx_" + side, 0.0), g("hy_" + side, 0.0), g("hz_" + side, 0.0)))
            goal = (torso @ goal).lerp(goal, min(max(g("plant_" + side, 0.0), 0.0), 1.0))
            start = torso @ shoulder
            pole = Vector((s * 1.0, -0.7, g("elbow_" + side, -0.1)))
            middle, end = reach(start, goal, (elbow - shoulder).length, (wrist - elbow).length, pole)
            rig.put("arm_" + side, carry(shoulder, elbow, start, middle))
            rig.put("fore_" + side, carry(elbow, wrist, middle, end))
            spin = turn(Vector(), g("grasp_" + side, 0.0))
            rig.put("hand_" + side, Matrix.Translation(end) @ spin @ Matrix.Translation(-wrist))
            hand_at[side] = end

        _house(p, stage, torso, hand_at)

    def _house(p, stage, torso, hand_at):
        g = p.get
        lean = (0.0, 0.08, 0.05)[stage - 1]
        hut = torso @ turn(j["hut"], g("hut_pitch", 0.0), g("hut_roll", 0.0) + lean)
        fling = g("fling", -1.0)  # 0..1: the pieces this break takes, on their way off
        for bone in HUT_BONES:
            gone = (stage == 2 and bone in GONE_2) or (stage == 3 and bone in GONE_3)
            torn = bone in FLIES and ((g("breaks", 0) == 2 and bone in GONE_2)
                                      or (g("breaks", 0) == 3 and bone in GONE_3 and bone not in GONE_2))
            if torn and fling >= 0.0:
                u = min(fling, 1.0)
                out = Vector(FLIES[bone]) * u + Vector((0.0, 0.0, -6.5 * u * u))
                about = j["hut"] + Vector((0.0, 0.0, 1.8))
                small = max(HIDDEN, 1.0 - max(0.0, u - 0.7) / 0.3)
                rig.put(bone, hut @ move(*out) @ turn(about, u * 3.5, u * 2.5 * (1 if out.x > 0 else -1), u * 2.0)
                        @ scale(about, small))
            elif gone and not torn:
                rig.put(bone, hidden())
            elif bone == "glow":
                # the light in the window: it gutters, and leaves the house for the lantern
                low = max(HIDDEN, g("window", 1.0))
                rig.put(bone, hidden() if stage >= 3 else hut @ scale(j["hut"] + Vector((0.0, 1.35, 1.2)), low, 1.0, low))
            else:
                rig.put(bone, hut)

        # the lantern: out on its pole once the house is gutted
        out = 1.0 if stage >= 3 else 0.0
        out = max(out if g("breaks", 0) != 3 else 0.0, g("lantern", 0.0))
        if out <= 0.0:
            rig.put("lantern", hidden())
        else:
            swing = torso @ turn(j["lantern"], g("lamp_lift", 0.0) * 0.45, g("lamp_swing", 0.0) * 0.4)
            drop = g("lamp_drop", 0.0)
            if drop > 0.0:
                swing = move(0.6 * drop, 0.5 * drop, -5.6 * drop * drop) @ swing
            flare = g("flare", 0.0)
            rig.put("lantern", swing @ scale(j["lantern"], min(out, 1.0) * (1.0 + flare * 0.35)))

        # the log: hidden but while it is being thrown
        held = g("log", 0.0)
        if held <= 0.0:
            rig.put("timber", hidden())
        else:
            at = hand_at["r"] + Vector((-0.2, 0.3, 0.35))
            rest = j["timber"]
            pull = min(held, 1.0)
            where = (torso @ (rest + Vector((1.2, 0.0, 1.0)))).lerp(at, pull)
            rig.put("timber", Matrix.Translation(where) @ turn(Vector(), g("log_spin", 0.3), 0.0, g("log_turn", 0.2))
                    @ Matrix.Translation(-rest))

    def both(name, value):
        return {name + "_l": value, name + "_r": value}

    # ------------------------------------------------------------ standing and walking

    def stand(t):
        w = math.tau * t / IDLE_TIME
        breath = math.sin(w)
        return {"bob": 0.09 * breath, "bend": 0.018 * breath, "nod": 0.035 * math.sin(w - 0.8),
                "look": 0.14 * math.sin(w), "neck_yaw": 0.06 * math.sin(w), "gape": 0.08 + 0.05 * math.sin(2 * w),
                "tail": 0.17 * math.sin(w - 1.0), "tail_c": 0.12 * math.sin(w - 2.0), "flap": 0.04 * math.sin(w),
                "billow": 0.03 * math.sin(2 * w), "whisk": 0.07 * math.sin(2 * w), "hut_roll": 0.014 * math.sin(w - 1.4),
                "hz_l": 0.1 * math.sin(w - 0.6), "hz_r": 0.1 * math.sin(w - 1.4), "lamp_swing": 0.06 * math.sin(2 * w),
                "window": 0.9 + 0.1 * math.sin(3 * w)}

    def walk(t):
        u = t / WALK_TIME
        p = {}
        for side, shift in (("l", 0.0), ("r", 0.5)):
            q = (u + shift) % 1.0
            if q < DUTY:
                y, z, heel = STRIDE * (0.5 - q / DUTY), 0.0, 0.0
            else:
                a = (q - DUTY) / (1.0 - DUTY)
                y = STRIDE * (-0.5 + a * a * (3 - 2 * a))
                z = 0.85 * math.sin(math.pi * a)
                heel = -0.5 * math.sin(math.pi * a)
            p.update({"fy_" + side: y, "fz_" + side: z, "heel_" + side: heel, "toe_" + side: heel * 0.6})
        w = math.tau * u
        p.update({"bob": -0.22 + 0.2 * abs(math.sin(w + 0.4)), "roll": 0.055 * math.sin(w), "bend": -0.07,
                  "twist": 0.07 * math.cos(w), "nod": 0.06 * math.sin(2 * w), "neck": 0.05, "gape": 0.1,
                  "tail": -0.3 * math.cos(w), "tail_c": 0.25 * math.sin(w), "flap": 0.1 + 0.07 * math.sin(2 * w),
                  "billow": 0.08 * math.sin(w), "whisk_lift": 0.2 * abs(math.sin(w)), "hut_roll": -0.05 * math.sin(w - 0.7),
                  "hut_pitch": 0.025 * math.sin(2 * w - 1.0), "hy_l": 0.55 * math.cos(w), "hy_r": -0.55 * math.cos(w),
                  "hz_l": 0.25 * max(0.0, math.cos(w)), "hz_r": 0.25 * max(0.0, -math.cos(w)),
                  "lamp_swing": 0.2 * math.sin(w), "lamp_lift": 0.06 * math.sin(2 * w), "window": 1.0})
        return p

    # ------------------------------------------------------------ the blows

    def lunge(t):
        """Sinks back on its haunches, jaws opening, and shoots forwards low; the jaws snap as it stops."""
        ready = {"bob": -0.85, "lunge": -0.7, "pitch": 0.06, "bend": 0.1, "neck": 0.14, "crane": -0.3, "gape": 0.55,
                 "tail_up": -0.2, "hy_l": -0.9, "hy_r": -0.9, "hz_l": 0.4, "hz_r": 0.4, "hx_l": 0.3, "hx_r": 0.3,
                 "fy_l": 0.35, "fy_r": -0.5, "flap": -0.1}
        coil = dict(ready, bob=-1.05, lunge=-0.9, gape=0.75, neck=0.2)
        flung = {"bob": -1.0, "lunge": 1.25, "pitch": -0.2, "bend": -0.22, "neck": -0.06, "nod": 0.1, "crane": 0.85,
                 "gape": 0.85, "tail_up": -0.35, "hy_l": -1.5, "hy_r": -1.5, "hz_l": 0.7, "hz_r": 0.7, "hx_l": 0.45,
                 "hx_r": 0.45, "fy_l": 0.6, "fy_r": -1.2, "heel_r": -0.7, "flap": 0.55, "billow": 0.2,
                 "whisk_lift": 0.7, "hut_pitch": -0.06}
        bite = dict(flung, gape=-0.06, crane=0.55, lunge=1.0, nod=-0.05)
        return _keys(t, [(0.0, {}), (0.62, ready), (0.88, coil), (LUNGE, flung), (LUNGE + 0.14, bite),
                         (LUNGE + 0.42, dict(bite, bob=-0.7, lunge=0.6)), (LUNGE + LUNGE_END, {})])

    def tail(t):
        """Draws the tail out to one side, glancing back, and whips it round behind."""
        ready = {"yaw": -0.28, "twist": -0.14, "bob": -0.45, "bend": -0.12, "tail": -0.5, "tail_up": 0.3,
                 "neck_yaw": 0.5, "look": 0.45, "gape": 0.25, "hz_l": 0.5, "hx_l": 0.4, "hy_r": -0.6}
        cocked = dict(ready, yaw=-0.45, tail=-0.7, bob=-0.6, tail_up=0.4)
        whipped = {"yaw": 0.65, "twist": 0.18, "bob": -0.5, "bend": 0.04, "tail": 0.75, "tail_up": 0.05, "tail_b": 0.15,
                   "tail_c": 0.15, "neck_yaw": -0.25, "look": -0.2, "gape": 0.4, "hz_r": 0.6, "hx_r": 0.5, "roll": 0.1,
                   "flap": 0.3, "billow": -0.25, "hut_roll": -0.09, "lamp_swing": -0.4}
        over = dict(whipped, yaw=0.85, tail=0.9, tail_c=0.3)
        return _keys(t, [(0.0, {}), (0.45, ready), (TAIL - 0.16, cocked), (TAIL, whipped), (TAIL + 0.16, over),
                         (TAIL + TAIL_END, {})])

    def timber(t):
        """Reaches back over its shoulder, wrenches a log out of its own house and hurls it overarm."""
        back = {"bend": 0.16, "twist": 0.3, "yaw": 0.16, "neck_yaw": -0.3, "look": -0.25, "hx_r": -0.3, "hy_r": -2.6,
                "hz_r": 4.1, "grasp_r": -1.4, "elbow_r": 1.5, "hz_l": 0.9, "hy_l": 0.4, "hut_roll": 0.05}
        wrench = dict(back, hy_r=-1.6, hz_r=4.6, hut_roll=-0.08, log=1.0, log_turn=0.1, twist=0.38)
        high = {"bend": 0.24, "twist": 0.34, "yaw": 0.2, "bob": -0.2, "hx_r": 0.2, "hy_r": -1.0, "hz_r": 4.9,
                "grasp_r": -0.9, "elbow_r": 1.2, "hy_l": 1.0, "hz_l": 1.3, "gape": 0.45, "neck": 0.1, "log": 1.0,
                "log_turn": 0.0, "flap": -0.15}
        thrown = {"bend": -0.3, "twist": -0.34, "yaw": -0.2, "bob": -0.6, "hx_r": -0.4, "hy_r": 1.3, "hz_r": 1.0,
                  "grasp_r": 0.5, "hy_l": -0.8, "hz_l": 0.5, "gape": 0.7, "nod": 0.12, "flap": 0.4, "billow": 0.15,
                  "hut_pitch": -0.08, "tail": 0.3}
        p = _keys(t, [(0.0, {}), (0.45, back), (0.68, wrench), (TIMBER - 0.2, high), (TIMBER, thrown),
                      (TIMBER + 0.8, dict(thrown, bend=-0.22)), (TIMBER + 0.8 + TIMBER_END, {})])
        if t >= TIMBER - 0.02:
            p["log"] = 0.0
        return p

    def bog(t):
        """Raises both hands high and drives them into the bog; it holds them there while the mud boils."""
        up = {"bend": 0.28, "bob": 0.15, "neck": 0.18, "gape": 0.6, "hx_l": 0.2, "hx_r": 0.2, "hy_l": -0.5,
              "hy_r": -0.5, "hz_l": 4.4, "hz_r": 4.4, "grasp_l": -1.2, "grasp_r": -1.2, "elbow_l": 0.8,
              "elbow_r": 0.8, "tail_up": -0.3, "flap": -0.2, "whisk_lift": 0.4}
        down = {"bend": -0.42, "pitch": -0.12, "bob": -1.35, "neck": 0.05, "nod": -0.1, "gape": 0.3, "plant_l": 1.0,
                "plant_r": 1.0, "hx_l": -0.35, "hx_r": -0.35, "hy_l": 0.9, "hy_r": 0.9, "hz_l": -1.75, "hz_r": -1.75,
                "grasp_l": 0.35, "grasp_r": 0.35, "tail_up": 0.3, "flap": 0.35, "hut_pitch": -0.07, "fy_l": 0.4,
                "fy_r": -0.3}
        p = _keys(t, [(0.0, {}), (0.7, up), (BOG - 0.2, dict(up, hz_l=4.7, hz_r=4.7, bend=0.33)), (BOG, down),
                      (BOG + 0.45, dict(down, bob=-1.25)), (BOG + BOG_END, {})])
        if BOG < t < BOG + 0.45:
            p["roll"] = p.get("roll", 0.0) + 0.03 * math.sin(t * 40.0)
        return p

    def lights(t):
        """Lifts its light over its head and shakes the wandering lights out of it."""
        rise = {"bend": 0.14, "neck": 0.25, "nod": 0.2, "gape": 0.4, "lamp_lift": 0.4, "hz_l": 2.6, "hz_r": 1.0,
                "hy_l": -0.2, "grasp_l": -0.8, "flare": 0.4, "tail_up": -0.2}
        high = {"bend": 0.22, "neck": 0.32, "nod": 0.3, "gape": 0.8, "lamp_lift": 0.62, "hz_l": 3.6, "hz_r": 2.0,
                "hx_l": 0.5, "hx_r": 0.3, "grasp_l": -1.0, "grasp_r": -0.7, "flare": 1.0, "bob": 0.2, "flap": -0.2}
        cast = {"bend": -0.24, "neck": -0.06, "nod": -0.1, "gape": 0.5, "lamp_lift": -0.25, "hy_l": 1.4, "hz_l": 1.0,
                "hx_l": 0.6, "hy_r": 0.6, "bob": -0.7, "flare": 1.6, "flap": 0.4}
        p = _keys(t, [(0.0, {}), (0.8, rise), (LIGHTS - 0.35, high), (LIGHTS, cast), (LIGHTS + 0.35, dict(cast, flare=0.3)),
                      (LIGHTS + LIGHTS_END, {})])
        if 0.8 < t < LIGHTS - 0.2:
            p["lamp_swing"] = 0.25 * math.sin(t * 13.0)
        return p

    def shed(t, which):
        """It throws itself about to be rid of what hangs off it: the house comes apart and the pieces fly."""
        hunch = {"bob": -1.0, "bend": -0.3, "neck": -0.1, "nod": -0.15, "hz_l": 1.2, "hz_r": 1.2, "hy_l": -0.5,
                 "hy_r": -0.5, "gape": 0.2, "tail_up": 0.2}
        burst = {"bob": 0.35, "bend": 0.3, "neck": 0.3, "nod": 0.25, "gape": 0.95, "hx_l": 1.2, "hx_r": 1.2,
                 "hz_l": 2.2, "hz_r": 2.2, "hy_l": -0.7, "hy_r": -0.7, "tail_up": -0.3, "flap": -0.25, "billow": 0.35,
                 "whisk_lift": 0.8}
        p = _keys(t, [(0.0, {}), (0.6, hunch), (BREAK - 0.2, dict(hunch, bob=-1.2)), (BREAK, burst),
                      (BREAK + 0.3, dict(burst, gape=0.8)), (BREAK + BREAK_END, {})])
        if 0.5 < t < BREAK:  # shaking
            shake = math.sin(t * 34.0) * min((t - 0.5) / 0.6, 1.0)
            p["hut_roll"] = 0.11 * shake
            p["twist"] = 0.09 * shake
            p["hut_pitch"] = 0.06 * math.sin(t * 23.0)
        if t >= BREAK - 0.08:
            p["fling"] = (t - BREAK + 0.08) / 0.75
            p["breaks"] = which
        if which == 3:  # the light leaves the window and takes its place before its face
            p["breaks"] = which
            moved = min(max((t - 0.9) / 0.8, 0.0), 1.0)
            p["lantern"] = moved
            p["window"] = 1.0 - moved
            p["flare"] = 1.2 * math.sin(math.pi * moved)
        return p

    def break2(t):
        return shed(t, 2)

    def break3(t):
        return shed(t, 3)

    def arrival(t):
        """A house stands in the bog with its window lit. Then it stands up."""
        low = {"sink": SUNK, "neck": -0.1, "bend": 0.06, "tail_up": -0.5}
        peek = {"sink": SUNK - 1.2, "neck": 0.25, "nod": 0.1, "bend": 0.08, "gape": 0.1, "tail_up": -0.5}
        rising = {"sink": 2.6, "bend": -0.3, "neck": -0.15, "nod": -0.25, "bob": -0.9, "gape": 0.25, "plant_l": 1.0,
                  "plant_r": 1.0, "hy_l": 0.8, "hy_r": 0.8, "hz_l": -1.3, "hz_r": -1.3, "hut_roll": 0.1}
        out = {"sink": 0.0, "bend": 0.28, "neck": 0.3, "nod": 0.2, "gape": 1.0, "hx_l": 1.0, "hx_r": 1.0, "hz_l": 2.4,
               "hz_r": 2.4, "hy_l": -0.4, "hy_r": -0.4, "tail_up": -0.3, "flap": -0.2, "whisk_lift": 0.8, "bob": 0.3,
               "hut_roll": -0.06}
        p = _keys(t, [(0.0, low), (0.9, low), (1.6, peek), (2.1, dict(peek, look=0.4, neck_yaw=0.2)),
                      (2.3, dict(peek, look=-0.4, neck_yaw=-0.2)), (2.9, rising), (ARRIVAL, out),
                      (ARRIVAL + 0.6, dict(out, gape=0.85)), (ARRIVAL + ARRIVAL_END, {})])
        p["window"] = 0.75 + 0.25 * math.sin(t * 11.0) if t < 1.0 else 1.0
        if ARRIVAL < t < ARRIVAL + 0.6:
            p["roll"] = 0.025 * math.sin(t * 36.0)
        return p

    def death(t):
        """Reels, comes down on its knees and then its chest; the light falls before it and goes out."""
        reel = {"bend": 0.3, "neck": 0.3, "nod": 0.25, "gape": 0.9, "lunge": -0.5, "hx_l": 0.9, "hx_r": 0.5,
                "hz_l": 2.6, "hz_r": 1.6, "tip": 0.08, "lamp_lift": 0.3, "tail_up": -0.3}
        knees = {"bob": -2.0, "bend": -0.12, "neck": -0.1, "nod": -0.2, "gape": 0.5, "tip": -0.08, "hz_l": -0.3,
                 "hz_r": -0.3, "fy_l": -0.5, "fy_r": -0.8, "heel_l": -0.6, "heel_r": -0.7, "tail_up": 0.15,
                 "hut_roll": 0.12, "lamp_drop": 0.2}
        down = {"bob": -2.4, "lunge": 0.4, "bend": -0.22, "pitch": -0.07, "neck": -0.04, "nod": 0.0, "gape": 0.35,
                "plant_l": 1.0, "plant_r": 1.0, "hx_l": 1.0, "hx_r": 1.0, "hy_l": 1.0, "hy_r": 1.0, "hz_l": -1.55,
                "hz_r": -1.55, "fx_l": 0.5, "fx_r": 0.5, "fy_l": -0.9, "fy_r": -1.2, "heel_l": -1.0, "heel_r": -1.1,
                "tail_up": 0.28, "tail": 0.35, "hut_roll": 0.3, "hut_pitch": -0.1, "flap": 0.3, "lamp_drop": 0.95}
        rest = dict(down, gape=0.55, hut_roll=0.34, nod=-0.06)
        p = _keys(t, [(0.0, {"lamp_drop": 0.0}), (0.55, reel), (1.4, knees), (2.25, down), (2.5, dict(down, bob=-2.25)),
                      (2.8, rest), (DEATH_TIME, rest)])
        p["lantern"] = max(HIDDEN, 1.0 - max(0.0, (t - 2.4) / 1.0))
        return p

    def clip(pose, stage):
        return lambda t: apply(pose(t), stage)

    def looks(name, seconds, pose, loop, speed, fps, strike, point, stages=(1, 2, 3)):
        for stage in stages:
            called = name if stage == 1 else "%s@%d" % (name, stage)
            clips.append(vat.Clip(called, seconds, clip(pose, stage), loop=loop, speed=speed, fps=fps))
            if strike is not None:
                sockets.append(vat.Socket(called, called, strike, point))

    def of(bone, at):
        """Where the point `at` of the rest pose is when `bone` has carried it."""
        def point():
            armature = rig.armature
            rest = armature.data.bones[bone].matrix_local
            return armature.pose.bones[bone].matrix @ rest.inverted() @ Vector(at)

        return point

    nose = of("head", (0.0, 6.3, 5.25))
    clips, sockets = [], []
    looks("idle", IDLE_TIME, stand, True, 0.0, 6, None, None)
    looks("walk", WALK_TIME, walk, True, round(STRIDE / (DUTY * WALK_TIME), 3), 12, None, None)
    looks("lunge", LUNGE + LUNGE_END, lunge, False, 0.0, 13, LUNGE, nose)
    looks("tail", TAIL + TAIL_END, tail, False, 0.0, 13, TAIL, of("tail_c", (0.0, -6.0, 1.8)))
    looks("timber", TIMBER + 0.8 + TIMBER_END, timber, False, 0.0, 11, TIMBER, of("hand_r", (2.6, 2.6, 2.3)))
    looks("bog", BOG + BOG_END, bog, False, 0.0, 11, BOG, of("torso", (0.0, 3.6, 0.6)), stages=(2, 3))
    looks("lights", LIGHTS + LIGHTS_END, lights, False, 0.0, 10, LIGHTS, of("lantern", LANTERN), stages=(3,))
    # The moments it is broken: they begin with the look before and end with the next.
    looks("break2", BREAK + BREAK_END, break2, False, 0.0, 13, BREAK, of("hut", (0.0, -0.7, 8.0)), stages=(1,))
    clips.append(vat.Clip("break3", BREAK + BREAK_END, lambda t: apply(break3(t), 2), loop=False, fps=13))
    sockets.append(vat.Socket("break3", "break3", BREAK, of("hut", (0.0, -0.7, 8.0))))
    looks("arrival", ARRIVAL + ARRIVAL_END, arrival, False, 0.0, 9, ARRIVAL, nose, stages=(1,))
    clips.append(vat.Clip("death", DEATH_TIME, lambda t: apply(death(t), 3), loop=False, fps=10))

    vat.bake_bones(obj, rig.armature, clips, out_dir, sockets=sockets)
    _alias(os.path.join(out_dir, obj.name + ".anim.json"), "attack", "lunge")


def _alias(path, name, of):
    """The clip `name` is the clip `of`, strike and all, without baking its frames twice."""
    with open(path) as fh:
        meta = json.load(fh)
    meta["clips"][name] = meta["clips"][of]
    meta["sockets"][name] = dict(meta["sockets"][of], clip=name)
    with open(path, "w") as fh:
        json.dump(meta, fh, indent="\t")
        fh.write("\n")
