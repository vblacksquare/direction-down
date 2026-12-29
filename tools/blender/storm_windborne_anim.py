"""Animations of the Windborne (storm_windborne.py), baked by vat.py as bones (vat.bake_bones).

Poses are computed here and the vertices moved by them: the hips carry the chest and the legs, the chest the head and
arms, and every ribbon that streams is a chain of its own, blown by one wind, that the attacks take hold of. It floats:
nothing of it stands on the ground until it dies. A worn one has fewer ribbons (TORN), in its stance and in its blows.

Blender space: front +Y, up +Z, its right +X. A positive turn about X swings what hangs down forwards, a positive yaw
brings the right side forward.
"""

import json
import math
import os

import numpy as np
from mathutils import Euler, Matrix, Vector

import storm_windborne as g
import vat

# When each blow lands, and how long its clip goes on after.
ARRIVAL, ARRIVAL_END = 2.2, 1.6
SWEEP, SWEEP_END = 1.2, 0.9
LANES, LANES_END = 1.8, 1.0
FLING, FLING_END = 1.2, 1.0
GUST, GUST_END = 1.6, 0.9
BOLT, BOLT_END = 4.0, 1.6
STOOP, STOOP_END = 1.8, 1.8
REEL, REEL_END = 3.5, 0.4
IDLE_TIME, WALK_TIME, ROAR_TIME, DEATH_TIME = 4.0, 3.0, 2.4, 4.8

# What a worn one has left: segments of each streaming ribbon, of the one at its sword hand, and the wound ones.
TORN = {
    1: {"stream": (6, 6, 6, 6, 6, 6, 6, 6, 6), "hang": 4, "wrap": (True, True)},
    2: {"stream": (6, 6, 0, 6, 4, 6, 0, 6, 0), "hang": 4, "wrap": (False, True)},
    3: {"stream": (0, 5, 0, 0, 4, 0, 0, 3, 0), "hang": 2, "wrap": (False, False)},
}

UP = Vector((0.0, 0.0, 1.0))
CHEST_PIVOT = Vector((0.0, 0.0, 4.7))
WIND = Vector((-0.96, -0.29, 0.0)).normalized()

# ---------------------------------------------------------------- poses

REST = {
    "offset": Vector((0.0, 0.0, 0.0)), "pitch": 0.0, "roll": 0.0, "yaw": 0.0,
    "bend": 0.0, "lean": 0.0, "twist": 0.0, "nod": 0.0, "turn": 0.0, "tilt": 0.0,
    "to_r": g.HAND["r"].copy(), "to_l": g.HAND["l"].copy(),
    "pole_r": Vector((0.3, -1.0, -0.5)), "pole_l": Vector((-1.0, -0.6, -0.2)),
    "blade": g.BLADE.copy(), "flat": g.BLADE.cross(Vector((0.0, 1.0, 0.0))).cross(g.BLADE).normalized(),
    "kick_r": 0.0, "kick_l": 0.0, "knee_r": 0.0, "knee_l": 0.0, "splay": 0.0,
    "flare": 0.0, "wind": WIND.copy(), "blow": 1.0, "wave": 0.16, "beat": 0.0,
    "lay": 0.0, "ground": 0.0, "fling": 0.0, "burst": 0.0, "rise_ribbons": 0.0, "slack": 0.0, "stretch": 1.0,
}


def _pose(base=None, **changes):
    out = {k: (v.copy() if isinstance(v, Vector) else v) for k, v in (base or REST).items()}
    for k, v in changes.items():
        if k not in out:
            raise KeyError(k)
        out[k] = Vector(v) if isinstance(out[k], Vector) else v
    return out


DIRECTIONS = ("blade", "flat", "wind")


def _toward(way, goal, f, over=UP):
    """The direction `f` of the way from `way` to `goal`. Between near opposites it goes round by `over`, the same way
    on every frame."""
    f = min(max(f, 0.0), 1.0)
    against = max(-way.dot(goal), 0.0)
    out = way * (1.0 - f) + goal * f + over * (against * 2.4 * f * (1.0 - f))
    return out.normalized() if out.length > 1e-5 else goal.copy()


def _mix(a, b, f):
    out = {}
    for k, v in a.items():
        if k in DIRECTIONS:
            out[k] = _toward(v.normalized(), b[k].normalized(), f)
        elif isinstance(v, Vector):
            out[k] = v.lerp(b[k], f)
        else:
            out[k] = v + (b[k] - v) * f
    return out


EASE = {
    "smooth": lambda x: x * x * (3 - 2 * x),
    "in": lambda x: x * x * x,
    "out": lambda x: 1 - (1 - x) ** 3,
    "linear": lambda x: x,
}


def _keys(keys):
    """keys = [(time, pose, ease)]: the ease is of the way into that key."""

    def at(t):
        for (t0, a, _), (t1, b, ease) in zip(keys, keys[1:]):
            if t <= t1:
                return _mix(a, b, EASE[ease](min(1.0, max(0.0, (t - t0) / (t1 - t0)))))
        return _pose(keys[-1][1])

    return at


def _window(t, up, full, down):
    """0 before `up`, 1 from `full`, back to 0 at `down`."""
    if t <= up or t >= down:
        return 0.0
    if t < full:
        return EASE["smooth"]((t - up) / (full - up))
    return 1.0 - EASE["smooth"]((t - full) / (down - full))


def _afloat(p, t, seconds, amount=1.0, beats=3):
    """The life every standing clip shares: it bobs on the wind, the ribbons run, the sword swings with the bob.
    `beats`: how many times the wave runs down a ribbon in the clip."""
    u = t / seconds
    a = math.tau * u
    p["offset"] = p["offset"] + Vector((0.05 * math.sin(a), 0.0, 0.16 * math.sin(a * 2.0) * amount))
    p["roll"] += 0.025 * math.sin(a) * amount
    p["beat"] += u * beats
    p["kick_r"] += 0.09 * math.sin(a * 2.0 - 0.8) * amount
    p["kick_l"] += 0.09 * math.sin(a * 2.0 - 1.9) * amount
    p["knee_r"] += -0.08 * (1.0 + math.sin(a * 2.0 - 1.6)) * amount
    p["knee_l"] += -0.08 * (1.0 + math.sin(a * 2.0 - 2.7)) * amount
    p["blade"] = (p["blade"] + Vector((0.0, 0.05 * math.sin(a - 0.7), 0.04 * math.sin(a * 2.0 - 1.4))) * amount).normalized()
    p["to_r"] = p["to_r"] + Vector((0.0, 0.0, 0.07 * math.sin(a * 2.0 - 0.9) * amount))
    p["flare"] += 0.06 * (1.0 + math.sin(a * 3.0)) * amount
    return p


def _bearing(n):
    """How it holds itself at each stage: the more it loses, the lower it hangs and the more it stoops."""
    if n == 1:
        return _pose(knee_l=-0.22, kick_l=0.12, knee_r=-0.05)
    if n == 2:
        return _pose(offset=(0.0, 0.0, -0.18), bend=-0.14, nod=0.06, tilt=0.1, to_l=(-2.23, 0.96, 4.71), wave=0.22,
                     blow=1.0)
    return _pose(offset=(0.0, 0.0, -0.34), bend=-0.28, nod=0.2, tilt=-0.12, roll=0.04, to_r=(3.61, 1.02, 5.69),
                 to_l=(-2.44, 1.25, 4.13), wave=0.3, knee_l=-0.25, kick_l=0.2)


def _idle(n):
    def pose(t):
        p = _bearing(n)
        _afloat(p, t, IDLE_TIME, 1.0, 3 + n - 1)
        a = math.tau * t / IDLE_TIME
        p["turn"] += 0.16 * math.sin(a)
        p["nod"] += 0.05 * math.sin(a * 2.0 + 1.0)
        return p

    return pose


def _walk(n):
    def pose(t):
        p = _bearing(n)
        p["bend"] -= 0.2
        p["nod"] += 0.14
        p["kick_r"] -= 0.28
        p["kick_l"] -= 0.16
        p["knee_r"] -= 0.3
        p["knee_l"] -= 0.42
        p["wind"] = Vector((-0.86, -0.51, 0.02)).normalized()
        p["wave"] += 0.04
        p["to_r"] = p["to_r"] + Vector((0.0, -0.45, 0.05))
        p["blade"] = Vector((0.62, -0.42, -0.66)).normalized()
        _afloat(p, t, WALK_TIME, 0.8, 4)
        return p

    return pose


# ---------------------------------------------------------------- the blows


def _sweep(n):
    stand = _bearing(n)
    back = _pose(stand, twist=-0.85, bend=0.06, lean=0.14, yaw=-0.12, turn=0.62, to_r=(3.61, -1.59, 7.7),
                 blade=(0.34, -0.88, 0.34), flat=(0.2, 0.4, 0.9), to_l=(-1.43, 2.2, 5.73), pole_r=(0.2, -1.0, -0.6),
                 offset=(0.1, -0.35, 0.3), flare=0.25, kick_r=-0.35, knee_r=-0.4, wave=0.08)
    hold = _pose(back, twist=-0.98, offset=(0.12, -0.45, 0.36), to_r=(3.48, -1.79, 7.86), blade=(0.24, -0.92, 0.3))
    mid = _pose(stand, twist=0.0, bend=-0.3, yaw=0.0, to_r=(3.34, 1.76, 5.29), blade=(0.55, 0.82, -0.16),
                flat=(0.0, 0.2, 1.0), to_l=(-2.73, 0.24, 5.44), pole_r=(0.2, -1.0, 0.2), offset=(0.0, 0.2, -0.45),
                flare=0.55)
    across = _pose(mid, twist=0.62, yaw=0.14, turn=-0.3, to_r=(0.93, 2.12, 5.22), blade=(-0.62, 0.76, -0.19),
                   to_l=(-2.88, -1.06, 5.29), offset=(-0.1, 0.45, -0.55), flare=0.75, kick_l=0.45, kick_r=0.2,
                   wind=(-0.9, 0.2, 0.05))
    through = _pose(across, twist=0.92, yaw=0.2, to_r=(-0.28, 1.69, 5.42), blade=(-0.98, -0.08, -0.14),
                    offset=(-0.12, 0.3, -0.4), flare=0.5)
    keys = _keys([(0.0, stand, "smooth"), (0.6, back, "smooth"), (SWEEP - 0.36, hold, "smooth"),
                  (SWEEP - 0.14, mid, "linear"), (SWEEP, across, "linear"), (SWEEP + 0.24, through, "out"),
                  (SWEEP + 0.55, through, "smooth"), (SWEEP + SWEEP_END, stand, "smooth")])

    def pose(t):
        p = keys(t)
        p["beat"] += t * 0.9
        return p

    return pose


def _lanes(n):
    stand = _bearing(n)
    gather = _pose(stand, bend=0.2, nod=-0.16, to_l=(-3.02, 0.67, 7.18), to_r=(3.94, -0.32, 6.9), offset=(0.0, -0.2, 0.55),
                   lay=0.35, flare=0.2, wave=0.34, pole_l=(-0.4, -0.6, -1.0), blade=(-0.55, -0.5, -0.66))
    laid = _pose(gather, bend=-0.34, nod=0.3, to_l=(-1.86, 2.49, 4.42), offset=(0.0, 0.15, -0.15), lay=1.0, wave=0.14,
                 stretch=1.55)
    taut = _pose(laid, bend=0.22, nod=-0.1, to_l=(-2.51, -0.34, 5.44), pole_l=(-0.8, -0.5, 0.9), twist=0.3, offset=(0.0, -0.45, 0.2), wave=0.0,
                 stretch=1.75, flare=0.4)
    keys = _keys([(0.0, stand, "smooth"), (0.7, gather, "smooth"), (1.3, laid, "out"),
                  (LANES - 0.24, _pose(laid, to_l=(-1.72, 2.71, 4.28), bend=-0.4), "smooth"), (LANES, taut, "smooth"),
                  (LANES + 0.4, _pose(taut, to_l=(-2.59, -0.85, 5.66)), "smooth"),
                  (LANES + LANES_END, stand, "smooth")])

    def pose(t):
        p = keys(t)
        p["beat"] += t * 1.3
        return p

    return pose


def _fling(n):
    stand = _bearing(n)
    curl = _pose(stand, bend=-0.3, nod=0.2, to_l=(-0.99, 1.54, 5.0), to_r=(3.27, -0.45, 5.29), offset=(0.0, 0.0, -0.45),
                 wave=0.34, fling=-0.6, flare=0.1, kick_r=0.3, kick_l=0.3, knee_r=-0.5, knee_l=-0.5)
    thrown = _pose(stand, bend=0.3, nod=-0.38, to_l=(-2.08, 1.62, 8.77), to_r=(4.08, -0.59, 6.63),
                   pole_l=(-1.0, -0.3, -0.4), offset=(0.0, -0.15, 0.5), fling=1.0, wave=0.08, stretch=1.2, flare=0.6,
                   kick_r=-0.25, kick_l=-0.15, knee_r=-0.1, knee_l=-0.1, blade=(0.62, -0.4, -0.68))
    keys = _keys([(0.0, stand, "smooth"), (0.6, curl, "smooth"), (FLING - 0.34, _pose(curl, fling=-0.75), "smooth"),
                  (FLING, thrown, "smooth"), (FLING + 0.35, _pose(thrown, fling=0.8, nod=-0.3), "smooth"),
                  (FLING + FLING_END, stand, "smooth")])

    def pose(t):
        p = keys(t)
        p["beat"] += t * 1.2
        p["offset"] = p["offset"] + Vector((0.0, 0.0, 0.08 * math.sin(t * 9.0) * _window(t, FLING, FLING + 0.2,
                                                                                            FLING + FLING_END)))
        return p

    return pose


def _gust(n):
    """The squall: curled up round the air it draws in, then thrown wide open to let it go all round."""
    stand = _bearing(n)
    drawn = _pose(stand, bend=-0.4, nod=0.36, to_l=(-0.9, 1.69, 5.9), to_r=(2.6, 1.5, 6.0), offset=(0.0, 0.0, -0.35),
                  wave=0.07, blow=0.5, flare=0.0, kick_r=0.5, kick_l=0.45, knee_r=-0.9, knee_l=-0.8,
                  blade=(-0.5, -0.3, -0.81), pole_l=(-1.0, 0.2, -0.5))
    wide = _pose(stand, bend=0.34, nod=-0.5, to_l=(-4.04, 0.6, 7.62), to_r=(4.28, 0.35, 8.0), pole_l=(-0.4, -0.4, -1.0),
                 offset=(0.0, 0.0, 0.6), burst=1.0, wave=0.34, flare=1.0, stretch=1.25, kick_r=-0.3, kick_l=-0.2,
                 knee_r=-0.15, knee_l=-0.1, blade=(0.55, -0.3, -0.78))
    keys = _keys([(0.0, stand, "smooth"), (0.95, drawn, "smooth"),
                  (GUST - 0.16, _pose(drawn, twist=0.3, bend=-0.5, offset=(0.0, 0.0, -0.45)), "smooth"),
                  (GUST, wide, "in"), (GUST + 0.4, _pose(wide, burst=0.7, offset=(0.0, 0.0, 0.7)), "out"),
                  (GUST + GUST_END, stand, "smooth")])

    def pose(t):
        p = keys(t)
        p["beat"] += t * 1.2 + 2.0 * _window(t, GUST - 0.2, GUST + 0.2, GUST + GUST_END)
        p["turn"] += 0.1 * math.sin(t * 25.0) * _window(t, 0.8, 1.1, GUST)
        return p

    return pose


def _bolt(n):
    stand = _bearing(n)
    high = _pose(stand, bend=0.18, nod=-0.42, to_r=(2.27, 0.29, 9.71), blade=(0.0, -0.05, 1.0), flat=(0.0, 1.0, 0.0),
                 pole_r=(1.0, -0.3, 0.0), to_l=(-2.88, 0.82, 5.15), offset=(0.0, -0.1, 0.75), rise_ribbons=1.0, wave=0.2,
                 flare=0.4, knee_r=-0.3, knee_l=-0.45, lean=-0.1)
    struck = _pose(stand, bend=-0.6, nod=0.42, twist=0.2, to_r=(1.4, 2.43, 5.96), blade=(-0.08, 0.95, -0.35),
                   flat=(0.0, -0.35, -0.94), pole_r=(1.0, -0.4, 0.2), to_l=(-3.17, -0.78, 5.73), offset=(0.0, 0.35, -0.3),
                   burst=1.0, wave=0.34, flare=1.0, kick_r=0.55, kick_l=0.3, knee_r=-0.95, knee_l=-0.7)
    keys = _keys([(0.0, stand, "smooth"), (1.0, high, "smooth"),
                  (BOLT - 1.4, _pose(high, offset=(0.0, 0.0, 1.15), to_l=(-3.2, 0.9, 5.7), flare=0.6, nod=-0.5), "smooth"),
                  (BOLT - 0.36, _pose(high, to_r=(2.2, 0.08, 9.82), offset=(0.0, -0.15, 1.3), bend=0.24), "smooth"),
                  (BOLT - 0.17, _pose(struck, to_r=(2.07, 2.23, 7.57), blade=(0.0, 1.0, 0.1), flat=(0.0, 0.1, -1.0),
                                      bend=-0.2, offset=(0.0, 0.15, 0.1), burst=0.2), "in"),
                  (BOLT, struck, "linear"), (BOLT + 0.5, _pose(struck, burst=0.6, flare=0.6), "smooth"),
                  (BOLT + BOLT_END, stand, "smooth")])

    def pose(t):
        p = keys(t)
        p["beat"] += t * 1.5
        # the blade shakes with what runs into it
        hum = _window(t, 0.9, BOLT - 0.6, BOLT)
        p["to_r"] = p["to_r"] + Vector((math.sin(t * 46.0), 0.0, math.sin(t * 37.0))) * 0.07 * hum
        p["offset"] = p["offset"] + Vector((0.0, 0.0, 0.12 * math.sin(t * 2.6) * _window(t, 0.9, 1.6, BOLT - 0.4)))
        return p

    return pose


def _stoop(n):
    """It rises on its wind and comes down sword first; the blade sticks in the ground before it pulls it out."""
    stand = _bearing(n)
    gather = _pose(stand, bend=-0.4, nod=0.3, offset=(0.0, -0.2, -0.45), knee_r=-0.9, knee_l=-0.85, kick_r=0.4,
                   kick_l=0.35, to_r=(3.3, -0.2, 5.4), flare=0.0, wave=0.07)
    top = _pose(stand, bend=0.3, nod=0.35, offset=(0.0, -0.4, 4.2), to_r=(3.2, 2.9, 9.2), blade=(-0.12, 0.3, -0.95),
                flat=(1.0, 0.0, 0.0), pole_r=(1.0, -0.4, 0.0), to_l=(-3.4, 0.2, 7.4), wind=(-0.2, -0.3, -0.93),
                blow=1.2, flare=0.7, kick_r=-0.3, kick_l=0.4, knee_r=-0.4, knee_l=-1.0, wave=0.2)
    down = _pose(stand, bend=-0.75, nod=0.5, offset=(0.0, 0.5, -1.3), to_r=(1.2, 2.9, 4.1), blade=(-0.06, 0.3, -0.95),
                 flat=(1.0, 0.0, 0.0), pole_r=(1.0, -0.5, 0.1), to_l=(-3.2, -0.6, 4.6), wind=(-0.15, -0.2, 0.97),
                 blow=1.3, burst=0.8, flare=1.0, kick_r=0.6, kick_l=0.4, knee_r=-1.2, knee_l=-1.0, wave=0.3)
    stuck = _pose(down, burst=0.0, flare=0.15, wind=stand["wind"], blow=0.8, offset=(0.0, 0.5, -1.45), wave=0.1,
                  nod=0.62)
    tug = _pose(stuck, bend=-0.3, offset=(0.0, -0.1, -0.7), nod=0.1, twist=0.35)
    keys = _keys([(0.0, stand, "smooth"), (0.4, gather, "smooth"), (1.15, top, "out"),
                  (STOOP - 0.3, _pose(top, offset=(0.0, -0.45, 4.6)), "smooth"), (STOOP, down, "in"),
                  (STOOP + 0.3, stuck, "out"), (STOOP + 1.0, stuck, "smooth"), (STOOP + 1.3, tug, "smooth"),
                  (STOOP + STOOP_END, stand, "smooth")])

    def pose(t):
        p = keys(t)
        p["beat"] += t * 1.4
        # it wrenches at the blade
        wrench = _window(t, STOOP + 0.7, STOOP + 1.0, STOOP + 1.35)
        p["twist"] += 0.1 * math.sin(t * 24.0) * wrench
        p["roll"] += 0.04 * math.sin(t * 19.0) * wrench
        return p

    return pose


def _reel(n):
    """Its lightning gone back into it: thrown open, then hung over its sword until it has its wits again."""
    stand = _bearing(n)
    hit = _pose(stand, bend=0.45, nod=-0.55, to_r=(3.9, -0.4, 8.6), to_l=(-3.6, -0.2, 7.6), offset=(0.0, -0.6, 0.5),
                burst=1.0, flare=1.0, wave=0.34, kick_r=-0.5, kick_l=-0.35, knee_r=-0.5, knee_l=-0.3,
                blade=(0.3, -0.2, 0.93), flat=(0.0, 1.0, 0.0))
    sag = _pose(stand, bend=-0.62, nod=0.55, tilt=0.25, offset=(0.0, 0.2, -1.55), slack=0.65, to_r=(2.3, 2.4, 4.3),
                blade=(-0.2, 0.42, -0.89), to_l=(-1.9, 1.3, 3.9), kick_r=0.55, kick_l=0.3, knee_r=-1.15, knee_l=-0.85,
                wave=0.05, flare=0.1, blow=0.5)
    keys = _keys([(0.0, stand, "smooth"), (0.2, hit, "out"), (0.85, sag, "in"),
                  (1.9, _pose(sag, tilt=-0.2, offset=(0.0, 0.2, -1.4), nod=0.45), "smooth"),
                  (REEL - 0.7, sag, "smooth"), (REEL, stand, "smooth"), (REEL + REEL_END, stand, "smooth")])

    def pose(t):
        p = keys(t)
        p["beat"] += min(t, 1.0) * 1.5
        # what is left of the lightning goes through it
        jolt = _window(t, 0.1, 0.3, 1.5)
        p["turn"] += 0.16 * math.sin(t * 34.0) * jolt
        p["to_r"] = p["to_r"] + Vector((math.sin(t * 43.0), 0.0, math.sin(t * 31.0))) * 0.09 * jolt
        return p

    return pose


# ---------------------------------------------------------------- arriving, raging, dying


def _arrival():
    stand = _bearing(1)
    high = _pose(offset=(0.0, 0.0, 13.0), bend=-0.2, nod=0.25, to_r=(3.81, 0.35, 6.9), to_l=(-3.02, 0.53, 6.17),
                 wind=(-0.1, -0.15, 1.0), blow=1.4, wave=0.22, flare=1.0, kick_r=0.35, kick_l=0.15, knee_r=-0.6,
                 knee_l=-0.35, blade=(0.4, -0.2, -0.9))
    near = _pose(high, offset=(0.0, 0.0, 2.6))
    stop = _pose(offset=(0.0, 0.0, -0.75), bend=-0.5, nod=0.3, to_r=(4.15, 1.02, 5.16), to_l=(-3.46, 1.25, 4.28),
                 burst=1.0, wave=0.3, flare=1.0, kick_r=0.5, kick_l=0.4, knee_r=-0.9, knee_l=-0.85,
                 blade=(-0.78, 0.56, -0.24))
    up = _pose(offset=(0.0, 0.0, 0.25), bend=0.14, nod=-0.2, burst=0.35, flare=0.4)
    keys = _keys([(0.0, high, "linear"), (ARRIVAL - 0.45, near, "linear"), (ARRIVAL, stop, "out"),
                  (ARRIVAL + 0.55, up, "smooth"), (ARRIVAL + ARRIVAL_END, stand, "smooth")])

    def pose(t):
        p = keys(t)
        p["beat"] += t * 1.6
        return p

    return pose


def _roar():
    stand = _bearing(2)
    fold = _pose(stand, bend=-0.6, nod=0.45, to_l=(-0.7, 1.69, 5.88), to_r=(2.74, 1.42, 5.96), offset=(0.0, 0.0, -0.45),
                 flare=0.0, wave=0.06, kick_r=0.6, kick_l=0.5, knee_r=-1.0, knee_l=-0.9)
    open_ = _pose(bend=0.34, nod=-0.55, to_l=(-4.04, 0.6, 7.62), to_r=(4.28, 0.35, 8.24), pole_l=(-0.4, -0.4, -1.0),
                  offset=(0.0, 0.0, 0.7), burst=1.0, wave=0.34, flare=1.0, stretch=1.2, kick_r=-0.3, kick_l=-0.2,
                  blade=(0.55, -0.3, -0.78))
    keys = _keys([(0.0, stand, "smooth"), (0.5, fold, "smooth"), (0.95, open_, "smooth"),
                  (1.7, _pose(open_, offset=(0.0, 0.0, 0.85), burst=0.85), "smooth"), (ROAR_TIME, stand, "smooth")])

    def pose(t):
        p = keys(t)
        p["beat"] += t * 2.0
        shake = _window(t, 0.75, 0.95, 1.9)
        p["turn"] += 0.14 * math.sin(t * 27.0) * shake
        p["roll"] += 0.03 * math.sin(t * 21.0) * shake
        return p

    return pose


def _death():
    stand = _bearing(3)
    hit = _pose(stand, bend=0.34, nod=-0.4, to_r=(3.94, 0.22, 7.03), to_l=(-3.17, 0.53, 6.31), offset=(0.0, -0.3, 0.25),
                burst=0.35, flare=0.5)
    hang = _pose(stand, bend=-0.3, nod=0.35, offset=(0.0, -0.1, 0.45), slack=0.3, to_r=(3.54, 0.49, 5.56))
    drop = _pose(stand, bend=-0.2, nod=0.3, offset=(0.0, 0.0, -1.2), slack=0.7, to_r=(3.68, 0.62, 5.42),
                 to_l=(-2.73, 0.96, 3.99), kick_r=0.5, kick_l=0.2, knee_r=-0.9, knee_l=-0.6, flare=0.7)
    knees = _pose(drop, offset=(0.0, 0.1, -2.4), bend=-0.36, nod=0.5, slack=0.9, kick_r=0.55, kick_l=0.5,
                  knee_r=-2.0, knee_l=-1.95, splay=0.1, blade=(-0.3, 0.55, -0.78), to_r=(3.27, 1.42, 4.89))
    last = _pose(knees, nod=-0.1, bend=-0.16, turn=0.25, tilt=0.2)
    down = _pose(knees, offset=(0.15, 1.6, -3.5), pitch=-1.0, roll=0.12, bend=-0.3, nod=0.15, tilt=0.3, slack=1.0,
                 ground=1.0, to_l=(-3.17, 1.11, 6.02), kick_r=0.2, kick_l=0.1, knee_r=-1.3, knee_l=-1.15, flare=0.3)
    keys = _keys([(0.0, stand, "smooth"), (0.25, hit, "out"), (1.1, hang, "smooth"), (1.55, drop, "in"),
                  (2.1, _pose(drop, offset=(0.0, 0.0, -1.0)), "out"), (2.7, knees, "in"), (3.45, last, "smooth"),
                  (4.25, down, "in"), (4.4, _pose(down, offset=(0.15, 1.6, -3.35)), "out"),
                  (4.6, down, "in"), (DEATH_TIME, down, "smooth")])

    def pose(t):
        p = keys(t)
        p["beat"] += min(t, 2.0) * (1.0 - min(t, 2.0) / 4.0) * 1.4
        return p

    return pose


# ---------------------------------------------------------------- from a pose to bones


def _turn(pivot, pitch=0.0, roll=0.0, yaw=0.0):
    return Matrix.Translation(pivot) @ Euler((pitch, roll, yaw)).to_matrix().to_4x4() @ Matrix.Translation(-pivot)


def _frame(along, ref):
    x = along.normalized()
    z = ref - x * ref.dot(x)
    z = z.normalized() if z.length > 1e-6 else x.orthogonal().normalized()
    return Matrix((x, z.cross(x), z)).transposed()


def _carry(rest_at, posed_at, rotation, scale=None):
    """The matrix that takes what is at `rest_at` to `posed_at`, turned by the 3x3 `rotation`."""
    linear = rotation if scale is None else rotation @ scale
    out = linear.to_4x4()
    out.translation = posed_at - linear @ rest_at
    return out


def _solve(shoulder, target, upper, lower, pole):
    """The elbow and hand of an arm of bones `upper` and `lower` long reaching for `target`, bent towards `pole`."""
    to = target - shoulder
    d = min(max(to.length, abs(upper - lower) + 0.02), upper + lower - 0.01)
    way = to.normalized()
    side = pole - way * pole.dot(way)
    side.normalize()
    along = (upper * upper - lower * lower + d * d) / (2.0 * d)
    out = math.sqrt(max(upper * upper - along * along, 0.0))
    return shoulder + way * along + side * out, shoulder + way * d


def _off_line(a, b, c):
    """How the joint b stands off the line a-c."""
    way = (c - a).normalized()
    return (b - a) - way * (b - a).dot(way)


HEADING = math.atan2(WIND.y, WIND.x)


def _angles(v):
    """A direction as (heading off the wind, height), the heading from -200 to 160 degrees: the seam is where no
    ribbon goes."""
    v = v.normalized()
    off = math.atan2(v.y, v.x) - HEADING
    low = math.radians(-200.0)
    return (off - low) % math.tau + low, math.asin(min(max(v.z, -1.0), 1.0))


def _blend(angles, goal, f):
    heading, height = _angles(goal)
    f = min(max(f, 0.0), 1.0)
    return angles[0] + (heading - angles[0]) * f, angles[1] + (height - angles[1]) * f


def _way(angles):
    heading, height = angles
    return Vector((math.cos(heading + HEADING) * math.cos(height), math.sin(heading + HEADING) * math.cos(height),
                   math.sin(height)))


def _laid(way, wind, down):
    """The direction a piece of ribbon takes that has reached the ground: `down` of its length is left to fall."""
    down = min(max(down, -0.9), 0.9)
    flat = Vector((way.x + wind.x * 0.15, way.y + wind.y * 0.15, 0.0))
    flat = flat.normalized() if flat.length > 1e-4 else Vector((wind.x, wind.y, 0.0)).normalized()
    return flat * math.sqrt(1.0 - down * down) - UP * down


def _streamer(i, p, start, visible, out):
    """The chain of streaming ribbon i from `start`, segment by segment."""
    anchor, rest_dir, length, _ = g.STREAMS[i]
    rest_dir = rest_dir.normalized()
    step = length / g.SEGMENTS
    at = start.copy()
    spread = rest_dir - WIND
    wind = (p["wind"].normalized() + spread * 0.85).normalized()
    # where the blows take hold: a fan of lanes on the ground ahead, a throw up and forward, a burst all round
    lane = math.radians((-46.0, -18.0, -62.0, 30.0, 8.0, 56.0, -32.0, 44.0, 20.0)[i])
    ahead = Vector((math.sin(lane), math.cos(lane), 0.0))
    throw = Vector((math.sin(lane) * 0.7, math.cos(lane) * 0.55, 0.9)).normalized()
    round_ = math.radians((-105.0, 150.0, -55.0, 75.0, -160.0, 105.0, -30.0, 35.0, 180.0)[i])
    burst = Vector((math.sin(round_), math.cos(round_), 0.3 + 0.25 * (i % 3) - 0.25)).normalized()
    for j in range(g.SEGMENTS):
        name = "stream_%d_%d" % (i, j)
        rest_at = anchor + rest_dir * (step * j)
        if j >= visible:
            out[name] = Matrix.Translation(at) @ Matrix.Scale(0.0, 4)
            continue
        f = (j + 0.5) / g.SEGMENTS
        phase = math.tau * p["beat"] - j * 1.05 - i * 1.7
        swing = p["wave"] * (0.5 + f)
        way = wind * p["blow"]
        way = way + Vector((-wind.y, wind.x, 0.0)) * (math.sin(phase) * swing * 2.2) \
            + UP * (math.cos(phase * 1.0 + 0.9) * swing * 1.5 - 0.1 * f)
        way.normalize()
        # A ribbon is turned by heading and height, not through the air between: from streaming back to reaching
        # forward there is one way round, and it takes it on every frame.
        angles = _angles(way)
        if p["lay"] > 0.0:  # forward, then down along the ground
            angles = _blend(angles, ahead + UP * (0.75 - 2.4 * f), p["lay"])
        if p["fling"] > 0.0:
            angles = _blend(angles, throw + UP * (math.sin(phase) * 0.2), p["fling"])
        elif p["fling"] < 0.0:  # wound in close before the throw
            curl = Vector((math.cos(j * 0.8 + i), math.sin(j * 0.8 + i) - 0.3, 0.45))
            angles = _blend(angles, curl, -p["fling"])
        if p["burst"] > 0.0:
            angles = _blend(angles, burst + UP * (math.sin(phase) * 0.3), p["burst"])
        if p["rise_ribbons"] > 0.0:
            up = wind * 0.45 + UP + Vector((math.sin(phase), math.cos(phase), 0.0)) * 0.25
            angles = _blend(angles, up, p["rise_ribbons"])
        if p["slack"] > 0.0:
            angles = _blend(angles, -UP + WIND * 0.3, p["slack"])
        way = _way(angles)
        long = step * p["stretch"]
        end = at + way * long
        if end.z < 0.1:  # lies along the ground
            way = _laid(way, wind, (at.z - 0.1) / long)
            end = at + way * long
        upright = _frame(rest_dir, UP)
        turn = _frame(way, UP) @ upright.transposed()
        stretch = upright @ Matrix.Diagonal((p["stretch"], 1.0, 1.0)) @ upright.transposed()
        out[name] = _carry(rest_at, at, turn, stretch)
        at = end


def _hang(p, start, visible, out):
    """The ribbon at its sword hand hangs by its own weight and stirs in the wind."""
    step = g.HANG_LENGTH / g.HANG
    at = start.copy()
    wind = p["wind"].normalized()
    for j in range(g.HANG):
        name = "hang_%d" % j
        rest_at = g.HANG_FROM + Vector((0.0, 0.0, -step * j))
        if j >= visible:
            out[name] = Matrix.Translation(at) @ Matrix.Scale(0.0, 4)
            continue
        phase = math.tau * p["beat"] - j * 1.2
        lift = (0.25 + 0.2 * j) * (1.0 - p["slack"])
        way = -UP + wind * lift + Vector((math.sin(phase), math.cos(phase), 0.0)) * p["wave"] * 0.9 * (1.0 - p["slack"])
        way.normalize()
        way = _toward(way, (wind + UP * 0.8).normalized(), p["burst"] * 0.7)
        way = _toward(way, (wind - UP * 0.2).normalized(), p["rise_ribbons"] * 0.5)
        end = at + way * step
        if end.z < 0.1:
            way = _laid(way, wind, (at.z - 0.1) / step)
            end = at + way * step
        out[name] = _carry(rest_at, at, (-UP).rotation_difference(way).to_matrix())
        at = end


def _bones(p, torn):
    """The matrix of every bone, rest to posed."""
    out = {}
    hips = Matrix.Translation(p["offset"]) @ _turn(g.HIPS, p["pitch"], p["roll"], p["yaw"])
    chest = hips @ _turn(CHEST_PIVOT, p["bend"], p["lean"], p["twist"])
    out["hips"], out["chest"] = hips, chest
    out["head"] = chest @ _turn(g.NECK, p["nod"], p["tilt"], p["turn"])
    to_r, blade, flat = p["to_r"], p["blade"], p["flat"]
    if p["ground"] > 0.0:  # the sword arm comes to lie on the ground, wherever the body has fallen
        back = chest.inverted()
        to_r = to_r.lerp(back @ Vector((3.9, 2.1, 0.55)), p["ground"])
        level = back.to_3x3() @ Vector((0.72, 0.69, -0.02)).normalized()
        blade = _toward(blade.normalized(), level.normalized(), p["ground"])
        flat = _toward(flat.normalized(), (back.to_3x3() @ UP).normalized(), p["ground"])
    for side in ("r", "l"):
        shoulder, elbow, hand = g.SHOULDER[side], g.ELBOW[side], g.HAND[side]
        upper, lower = (elbow - shoulder).length, (hand - elbow).length
        new_elbow, new_hand = _solve(shoulder, to_r if side == "r" else p["to_l"], upper, lower, p["pole_" + side])
        bend_rest = _off_line(shoulder, elbow, hand)
        bend = _off_line(shoulder, new_elbow, new_hand)
        bend = bend if bend.length > 1e-3 else p["pole_" + side]
        a = _frame(new_elbow - shoulder, bend) @ _frame(elbow - shoulder, bend_rest).transposed()
        b = _frame(new_hand - new_elbow, bend) @ _frame(hand - elbow, bend_rest).transposed()
        out["arm_" + side] = chest @ _carry(shoulder, shoulder, a)
        out["fore_" + side] = chest @ _carry(elbow, new_elbow, b)
        if side == "r":
            turn = _frame(blade, flat) @ _frame(g.BLADE, REST["flat"]).transposed()
        else:
            turn = b
        out["hand_" + side] = chest @ _carry(hand, new_hand, turn)
    for side, s in (("r", 1.0), ("l", -1.0)):
        thigh = hips @ _turn(g.HIP[side], p["kick_" + side], -s * p["splay"])
        out["thigh_" + side] = thigh
        out["shin_" + side] = thigh @ _turn(g.KNEE[side], p["knee_" + side])
    for name, degrees, give in (("skirt_r", 25.0, 0.6), ("skirt_l", 155.0, 0.75), ("skirt_b", 270.0, 1.0)):
        a = math.radians(degrees)
        radial = Vector((math.cos(a), math.sin(a), 0.0))
        rx, ry, cy = g.coat_at(g.BELT)
        pivot = Vector((rx * radial.x, cy + ry * radial.y, g.BELT))
        lag = p["wind"].normalized().dot(radial) * 0.12 + 0.05 * math.sin(math.tau * p["beat"] + a)
        swing = max(p["flare"] * 0.55 * give + lag, -0.05) * (1.0 - 0.7 * p["slack"])
        axis = radial.cross(UP)  # turning about it lifts the hem outwards
        out[name] = hips @ Matrix.Translation(pivot) @ Matrix.Rotation(swing, 4, axis) @ Matrix.Translation(-pivot)
    for i in range(2):
        out["wrap_%d" % i] = chest if torn["wrap"][i] else chest @ Matrix.Translation((0.0, 0.0, 6.0)) \
            @ Matrix.Scale(0.0, 4)
    _hang(p, out["hand_r"] @ g.HANG_FROM, torn["hang"], out)
    for i in range(g.STREAMERS):
        _streamer(i, p, chest @ g.STREAMS[i][0], torn["stream"][i], out)
    return out


class Rig:
    """The mesh of storm_windborne.py and how its vertices follow the bones: itself a skin for vat.bake_bones."""

    def __init__(self, obj):
        self.obj = obj
        mesh = obj.data
        n = len(mesh.vertices)
        self.bones = list(g.BONES)
        self.rest = np.array([v.co for v in mesh.vertices], dtype=np.float64)
        read = {}
        for name in ("bone", "bone_second", "bone_share"):
            data = mesh.attributes[name].data
            read[name] = np.array([data[i].value for i in range(n)])
        self.first = read["bone"].astype(np.int64) - 1
        self.second = np.where(read["bone_second"] > 0, read["bone_second"].astype(np.int64) - 1, self.first)
        self.share = np.where(read["bone_second"] > 0, read["bone_share"], 0.0).astype(np.float64)
        if (self.first < 0).any():
            raise ValueError("storm_windborne: %d vertices follow no bone" % int((self.first < 0).sum()))
        names = np.array(self.bones)[self.first]
        ribbon = np.array([b.startswith(("stream_", "hang_")) for b in names])
        # A ribbon that reaches the ground lies on it, never below.
        self.hangs = ribbon.astype(np.float64)
        self.depth = np.where(ribbon, np.maximum(6.5 - self.rest[:, 2], 0.0) + 0.05, 0.0)
        self.posed = np.tile(np.eye(4), (len(self.bones), 1, 1))
        self.homogeneous = np.column_stack((self.rest, np.ones(n)))

    def matrices(self):
        return self.posed

    def apply(self, p, torn):
        bones = _bones(p, torn)
        self.posed = np.array([np.array(bones[b]) for b in self.bones])
        one = np.einsum("nij,nj->ni", self.posed[self.first], self.homogeneous)[:, :3]
        two = np.einsum("nij,nj->ni", self.posed[self.second], self.homogeneous)[:, :3]
        out = one + (two - one) * self.share[:, None]
        floor = np.minimum(one[:, 2] + self.depth, 0.03)
        out[:, 2] = np.where(self.hangs > 0.0, np.maximum(out[:, 2], floor), out[:, 2])
        self.write(out)

    def write(self, positions):
        self.obj.data.vertices.foreach_set("co", positions.astype(np.float32).ravel())
        self.obj.data.update()

    def of(self, material):
        """The vertices of a material."""
        mesh = self.obj.data
        slot = [m.name for m in mesh.materials].index(material)
        return sorted({v for f in mesh.polygons if f.material_index == slot for v in f.vertices})


def _ink(obj, rig):
    """Little ink on the face and on the thin ribbons, which the line would fill with black from afar."""
    ink = np.ones(len(obj.data.vertices))
    names = np.array(rig.bones)[rig.first]
    for i, name in enumerate(names):
        if name.startswith(("stream_", "hang_", "wrap_")):
            ink[i] = 0.4
        elif name == "head":
            ink[i] = 0.6
    ink[rig.of(g.EYE)] = 0.0
    ink[rig.of(g.CRACK)] = 0.0
    return ink


def _fps(seconds, strike, fps):
    """A frame rate near `fps` at which a frame falls on the moment of the blow."""
    steps = round(seconds * fps)
    for d in range(steps):
        for n in (steps + d, steps - d):
            if abs(strike * n / seconds - round(strike * n / seconds)) < 1e-6:
                return n / seconds
    return fps


def _clips():
    """(name, seconds, pose(t), loop, fps, strike time or None, bearing whose ribbons it has)"""
    out = []
    for n in (1, 2, 3):
        at = "" if n == 1 else "@%d" % n
        out.append(("idle" + at, IDLE_TIME, _idle(n), True, 12, None, n))
        out.append(("walk" + at, WALK_TIME, _walk(n), True, 12, None, n))
    out += [
        ("arrival", ARRIVAL + ARRIVAL_END, _arrival(), False, 20, ARRIVAL, 1),
        ("roar", ROAR_TIME, _roar(), False, 20, None, 2),
        ("death", DEATH_TIME, _death(), False, 12, None, 3),
    ]
    # a blow worn to each stage, with the ribbons that stage has left
    for name, seconds, make, strike, fps in (
            ("sweep", SWEEP + SWEEP_END, _sweep, SWEEP, 30),
            ("lanes", LANES + LANES_END, _lanes, LANES, 24),
            ("fling", FLING + FLING_END, _fling, FLING, 24),
            ("gust", GUST + GUST_END, _gust, GUST, 24),
            ("bolt", BOLT + BOLT_END, _bolt, BOLT, 15),
            ("stoop", STOOP + STOOP_END, _stoop, STOOP, 20),
            ("reel", REEL + REEL_END, _reel, REEL, 15)):
        for n in (1, 2, 3):
            out.append((name + _suffix(n), seconds, make(n), False, fps, strike, n))
    return out


def _suffix(n):
    return {1: "", 2: "_torn", 3: "_bare"}[n]


def animate(obj, out_dir):
    rig = Rig(obj)
    edge = rig.of(g.EDGE)
    far = max(edge, key=lambda i: (Vector(rig.rest[i]) - g.HAND["r"]).length)

    def vertex(index):
        return lambda: obj.data.vertices[index].co.copy()

    def middle(bone):
        ids = np.nonzero(rig.first == rig.bones.index(bone))[0]
        return lambda: Vector(np.mean([obj.data.vertices[int(i)].co for i in ids], axis=0))

    where = {"sweep": vertex(far), "bolt": vertex(far), "lanes": middle("chest"), "fling": middle("head"),
             "gust": middle("hand_l"), "arrival": middle("hips"), "stoop": vertex(far), "reel": middle("head")}
    clips, sockets = [], []
    for name, seconds, pose, loop, fps, strike, stage in _clips():
        torn = TORN[stage]
        if strike is not None:
            fps = _fps(seconds, strike, fps)
        clips.append(vat.Clip(name, seconds, lambda t, pose=pose, torn=torn: rig.apply(pose(t), torn), loop=loop,
                              fps=fps))
        if strike is not None:
            sockets.append(vat.Socket(name, name, strike, where[name.split("_")[0]]))
    # The frames are blended by the game: the calm clips need few, a blow that whips round needs more.
    vat.bake_bones(obj, rig, clips, out_dir, sockets=sockets, ink=_ink(obj, rig), fps=12.0, quick=(0.35, 30.0))
    _alias(os.path.join(out_dir, obj.name + ".anim.json"), "attack", "sweep")
    rig.write(rig.rest)


def _alias(path, name, of):
    """The clip `name` is the clip `of`, strike and all, without baking its frames twice."""
    with open(path) as fh:
        meta = json.load(fh)
    meta["clips"][name] = meta["clips"][of]
    meta["sockets"][name] = dict(meta["sockets"][of], clip=name)
    with open(path, "w") as fh:
        json.dump(meta, fh, indent="\t")
        fh.write("\n")
