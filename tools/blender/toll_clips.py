"""How Toll moves. He is dead, tall and in no hurry: the greatsword is heavy, he lets it hang towards the ground,
starts a blow with his feet and hips and lets the blade go where its weight takes it.

author(skeleton) puts one NLA track per clip on the armature; toll.py exports them.

A pose says where the sword is, and everything else follows it: `G` is where the right fist holds, `B` which way the blade
points, `E` which way its edge looks; the arm finds its own way there, and holds() turns the hand round the handle, which
is round, so that the wrist stays as straight as it can. The left fist has the same three (LG, LB, LE) and
`two`, how far it is on the handle instead, 0 to 1. Fists are carried by the chest, given for him standing straight
(`held` 1), or stay in the room (0). `hang` 1 lets the arms hang as he was modelled; `GR`, `GL`: how far a fist is closed.
`carry` says what holds the sword: 0 the right fist, 1 his back, 2 the left fist; a clip changes it where two of them have
it in the same place. FR, FL: ankles over the floor; YR, YL which way the feet point, PR, PL how far their toes are up,
degrees. The torso is given in degrees: +X leans back, +Y to his left, +Z turns to his left. Metres: right, ahead, up.

The arms go round the body, not through it: aside() moves a fist out of its way where a pose has it too near, and holds()
turns the elbow so that the forearm passes by.

The robe is not posed: robe() lays it over the legs, out of their way and on the ground where it is too long, and `cloth`
lifts it, degrees. The game lets it swing on top of that (CharacterDef.swings).
"""

import math

import bpy
import numpy as np
from mathutils import Euler, Matrix, Quaternion, Vector

FPS = 30
BODY = {}  # what learn_body() found of his shape
J = {}  # bone -> its joint at rest; author() fills it, and GRIP
GRIP = {}

# Between the middles of the fists on the handle, metres.
APART = 0.150
# Half the handle's thickness, and how thick the bones of a finger are above it, from the knuckle to the tip.
HANDLE, HALF = 0.0225, (0.0100, 0.0090, 0.0075)
# The bones of the thumb round the handle: along the hand, to the blade, out of the palm.
THUMB = ((0.034, 0.022, 0.022), (0.017, 0.006, 0.029), (0.027, -0.005, 0.000))
# The sword on his back, for the chest at rest: its right fist's place, where the blade points, where its edge looks. The
# hilt stands over his left shoulder, as in the concept.
BACK = ((-0.363, -0.212, 1.681), (0.437, -0.040, -0.899), (0.899, 0.0, 0.437))
ROBE = ("robe_f", "robe_fr", "robe_r", "robe_br", "robe_b", "robe_bl", "robe_l", "robe_fl")
ROUND = (0.31, 0.20)  # half its width and half its depth
# How thick his legs are for the robe; more at the knee, for between two chains the cloth goes straight.
THIGH, SHIN, KNEE = 0.080, 0.080, 0.040
FLOOR = 0.065
# From his right fist to the point of the sword, and how close to the ground it comes.
POINT, TOUCH = 1.354, 0.025

BASE = {
    "root": (0, 0, -0.045), "yaw": (0,), "hips": (-2, 0, -10), "spine": (-4, 0, -2), "chest": (-6, 0, -3), "neck": (-3, 0, 5), "head": (0, 0, 9),
    "SR": (0, 0, 0), "SL": (0, 0, 0),
    # The fool's guard: both hands before his right hip, the point close to the ground.
    "G": (0.150, 0.315, 1.075), "B": (0.38, 0.68, -0.62), "E": (0.28, 0.62, 0.73), "held": (1,), "two": (1,),
    "LG": (-0.40, 0.10, 0.93), "LB": (0.20, 0.97, 0.05), "LE": (-0.15, 0.10, -0.98),
    "ER": (0.75, -0.45, -0.45), "EL": (-0.80, -0.20, -0.50), "GR": (1,), "GL": (0.35,), "hang": (0,), "carry": (0,),
    "FR": (0.235, -0.09, 0.115), "FL": (-0.215, 0.13, 0.115), "YR": (-24,), "YL": (8,), "PR": (0,), "PL": (0,),
    "KR": (0.22, 1, 0), "KL": (-0.18, 1, 0), "cloth": (0,),
}


def pose(*parts, **more):
    out = dict(BASE)
    for p in parts:
        out.update(p)
    out.update(more)
    return {k: np.array(v, float) for k, v in out.items()}


# ---------------------------------------------------------------- time

def through(keys, period=None):
    """keys: [(seconds, pose)]: a smooth way through them; with a period it comes round to where it began."""
    ts = [k[0] for k in keys]
    ps = [k[1] for k in keys]
    if period:
        ts = [ts[-1] - period] + ts + [ts[0] + period, ts[1] + period]
        ps = [ps[-1]] + ps + [ps[0], ps[1]]
    n = len(ts)

    def slope(i, k):
        if i == 0 or i == n - 1:
            return np.zeros_like(ps[0][k])
        a, b, c = ps[i - 1][k], ps[i][k], ps[i + 1][k]
        u, v = (b - a) / (ts[i] - ts[i - 1]), (c - b) / (ts[i + 1] - ts[i])
        # Where a value turns back it stands still for a moment: no key is overshot.
        same = u * v > 0
        return np.where(same, 3 * u * v / np.where(same, (u + v) + np.where(np.abs(u) < np.abs(v), u, v), 1), 0.0)
    slopes = [{k: slope(i, k) for k in ps[0]} for i in range(n)]

    def at(t):
        t = min(max(t, ts[0]), ts[-1])
        i = max(0, min(n - 2, int(np.searchsorted(ts, t, side="right")) - 1))
        h = ts[i + 1] - ts[i]
        s = (t - ts[i]) / h
        a, b, c, d = 2 * s ** 3 - 3 * s * s + 1, s ** 3 - 2 * s * s + s, -2 * s ** 3 + 3 * s * s, s ** 3 - s * s
        out = {k: a * ps[i][k] + b * h * slopes[i][k] + c * ps[i + 1][k] + d * h * slopes[i + 1][k] for k in ps[0]}
        out["carry"] = ps[i if s < 1 else i + 1]["carry"]
        return out
    return at


def also(f, **adds):
    """adds: key -> function of time whose value is added."""
    def at(t):
        p = dict(f(t))
        for k, g in adds.items():
            p[k] = p[k] + np.array(g(t), float)
        return p
    return at


def wave(period, size, late=0.0, beats=1):
    return lambda t: np.array(size, float) * math.sin(2 * math.pi * (beats * t / period - late))


# ---------------------------------------------------------------- from a pose to bones

def q(degrees):
    return Euler([math.radians(a) for a in degrees]).to_quaternion()


def basis(a, b):
    a = Vector(a).normalized()
    b = Vector(b)
    b = (b - a * b.dot(a)).normalized()
    return a, b, a.cross(b)


def turn(a0, b0, a1, b1):
    """What takes the directions a0, b0 to a1, b1."""
    m0, m1 = Matrix(basis(a0, b0)).transposed(), Matrix(basis(a1, b1)).transposed()
    return (m1 @ m0.transposed()).to_quaternion()


def two_bones(start, first, second, target, bend, hinge_rest):
    """Turns of both bones, in the space of start."""
    a, b = first.length, second.length
    way = target - start
    d = min(max(way.length, abs(a - b) + 0.03), (a + b) * 0.998)
    ahead = way.normalized()
    x = (a * a + d * d - b * b) / (2 * d)
    out = bend - ahead * bend.dot(ahead)
    out = out.normalized() * math.sqrt(max(a * a - x * x, 0.0))
    one = ahead * x + out
    two = ahead * d - one
    hinge = one.cross(two)
    return turn(first, hinge_rest, one, hinge), turn(second, hinge_rest, two, hinge)


FINGERS = ("index", "middle", "ring", "little", "thumb")
CLOSED = {}  # bone -> its turn when the hand is closed round the handle; learn() fills it


def close_hand(side):
    """Lays every finger round the handle: each of its bones touches it. The thumb goes round from the other side."""
    middle, y = (Vector(GRIP[k]) for k in ("at", "blade"))
    if side == ".L":
        middle.x, y.x = -middle.x, -y.x
    out_of_palm = middle - J["hand" + side]
    out_of_palm -= y * out_of_palm.dot(y)
    for finger in FINGERS:
        names = [finger + n + side for n in ("", "2", "3")]
        joints = [J[n] for n in names] + [J[names[2] + ">"]]
        at, up = joints[0].copy(), Quaternion()
        for i, name in enumerate(names):
            bone = joints[i + 1] - joints[i]
            if finger == "thumb":
                way = THUMB[i]
                across = (J["index" + side] - J["hand" + side])
                across = (across - y * across.dot(y)).normalized()
                palm = (out_of_palm - across * out_of_palm.dot(across)).normalized()
                whole = bone.rotation_difference(across * way[0] + y * way[1] + palm * way[2])
            else:
                radius = HANDLE + HALF[i]
                to = middle - at
                to -= y * to.dot(y)
                # The tangent from the joint to the circle its bones lie on, on the far side of the handle.
                off = math.asin(min(1.0, radius / to.length))
                turned = (J["index" + side] - J["hand" + side]).cross(out_of_palm).dot(y)
                way = Quaternion(y, -off if turned > 0 else off) @ to.normalized()
                flat = bone - y * bone.dot(y)
                whole = flat.rotation_difference(way)
            CLOSED[name] = up.inverted() @ whole
            at, up = at + whole @ bone, whole


def fist(out, side, closed):
    """The fingers round the handle; at rest they hang half open."""
    for finger in FINGERS:
        for n in ("", "2", "3"):
            out[finger + n + side] = Quaternion().slerp(CLOSED[finger + n + side], closed)


def carried(p):
    """The torso of a pose and what its fists hold: turns, joints, and per side (the middle of the fist, the way of the
    handle through it, how firmly it holds on, 0 to 1); under "sword" the right fist's place on it, the blade, its edge."""
    out = {}
    v = {k: Vector(x) for k, x in p.items() if len(x) == 3}
    base = J["hips"] + v["root"]
    whole, at = {}, {}
    whole["hips"], at["hips"] = q(p["hips"]), base
    for name, up in (("spine", "hips"), ("chest", "spine"), ("neck", "chest"), ("head", "neck")):
        at[name] = at[up] + whole[up] @ (J[name] - J[up])
        whole[name] = whole[up] @ q(p[name])
        out[name] = q(p[name])
    out["hips"] = whole["hips"]
    held = float(p["held"][0])

    def there(g, b, e):
        way = Quaternion().slerp(whole["chest"], held)
        return (at["chest"] + whole["chest"] @ (g - J["chest"])).lerp(g, 1 - held), way @ b, way @ e
    G, B, E = there(v["G"], v["B"], v["E"])
    if held > 0.5 and G.z + B.normalized().z * POINT < TOUCH:  # the point drags over the ground, not through it
        B = B.normalized()
        rise = max((TOUCH - G.z) / POINT, -0.95)
        flat = Vector((B.x, B.y, 0)).normalized() * math.sqrt(1 - rise * rise)
        B = Vector((flat.x, flat.y, rise))
    B, E, _ = basis(B, E)
    LG, LB, LE = there(v["LG"], v["LB"], v["LE"])
    LB, LE, _ = basis(LB, LE)
    for side in (".R", ".L"):
        whole["shoulder" + side] = whole["chest"] @ q(p["S" + side[1]])
        at["shoulder" + side] = at["chest"] + whole["chest"] @ (J["shoulder" + side] - J["chest"])
        at["upper_arm" + side] = at["shoulder" + side] + whole["shoulder" + side] @ (J["upper_arm" + side] - J["shoulder" + side])
    two = min(max(float(p["two"][0]), 0.0), 1.0)
    if two:  # both arms have to reach: the sword comes as much nearer as the left one is short
        way = G - B * APART - at["upper_arm.L"]
        short = way.length - 0.97 * ((J["forearm.L"] - J["upper_arm.L"]).length + (J["hand.L"] - J["forearm.L"]).length) - 0.7 * (GRIP["at"] - J["hand.R"]).length
        if short > 0:
            G = G - way.normalized() * short * two
    y, d = GRIP["blade"], GRIP["edge"]
    alone, along = turn(y, d, LB, LE), turn(y, d, B, E)
    if alone.dot(along) < 0:
        along = -along
    left = alone.slerp(along, two)
    LG, LB = LG.lerp(G - B * APART, two), left @ y
    carry = round(float(p["carry"][0]))
    if carry == 1:
        g, b, e = (Vector(a) for a in BACK)
        sword = at["chest"] + whole["chest"] @ (g - J["chest"]), whole["chest"] @ turn(y, d, b, e)
    elif carry == 2:
        sword = LG + LB * APART, left
    else:
        sword = G, along
    firm = max(two, min(max((float(p["GL"][0]) - 0.35) / 0.65, 0.0), 1.0))
    return out, whole, at, {".R": (G, B, float(p["GR"][0])), ".L": (LG, LB, firm)}, sword


def arm(side, start, grip, knuckles, tilt, elbow):
    """An arm from its shoulder to a fist on a handle: turns of the upper arm, the forearm and the hand. The knuckles say
    how the hand is turned round the handle, tilt how askew the handle lies in the palm, radians, elbow where it points."""
    m = 1 if side == ".R" else -1
    flip = lambda a: Vector((m * a.x, a.y, a.z))
    point, way, _ = grip
    upper, fore, hand = (J[n + side] for n in ("upper_arm", "forearm", "hand"))
    across = way.cross(knuckles).normalized()
    held = Quaternion(across, tilt) @ turn(flip(GRIP["blade"]), flip(GRIP["edge"]), way, knuckles)
    wrist = point - held @ (flip(GRIP["at"]) - hand)
    first, second = fore - upper, hand - fore
    one, two = two_bones(start, first, second, wrist, elbow, first.cross(second))
    return one, two, held, (wrist - start).length - first.length - second.length


def wrists(side, start, grip, hint, knuckles, tilt, swivel):
    """What arm() makes of many ways to hold a handle, all at once (numpy; knuckles (n, 3), tilt and swivel (n,), radians):
    how the wrist is bent over or back, how far sideways, how far the hand is turned round the arm, degrees; how much the
    arm is too short, metres; and where its elbow points."""
    m = np.array((1 if side == ".R" else -1, 1, 1))
    unit = lambda a: a / np.linalg.norm(a, axis=-1, keepdims=True)
    dot = lambda a, b: (a * b).sum(-1, keepdims=True)
    upper, fore, hand = (np.array(J[n + side]) for n in ("upper_arm", "forearm", "hand"))
    first, second = fore - upper, hand - fore
    y0, d0, m0 = (np.array(GRIP[k]) * m for k in ("blade", "edge", "at"))
    point, way = np.array(grip[0]), np.array(grip[1])
    across = np.cross(way, knuckles)
    c, s = np.cos(tilt)[:, None], np.sin(tilt)[:, None]
    held = np.stack((way * c + np.cross(across, way) * s, knuckles * c + np.cross(across, knuckles) * s, across), 2) @ np.stack((y0, d0, np.cross(y0, d0)))
    ahead = point - held @ (m0 - hand) - np.array(start)
    a, b, long = np.linalg.norm(first), np.linalg.norm(second), np.linalg.norm(ahead, axis=1, keepdims=True)
    ahead, d = ahead / long, np.clip(long, abs(a - b) + 0.03, (a + b) * 0.998)
    out = unit(hint - ahead * dot(ahead, hint))
    out = out * np.cos(swivel)[:, None] + np.cross(ahead, out) * np.sin(swivel)[:, None]
    x = (a * a + d * d - b * b) / (2 * d)
    one = ahead * x + out * np.sqrt(np.maximum(a * a - x * x, 0))
    two = ahead * d - one
    hinge = unit(np.cross(one, two))
    axis, over = unit(second), unit(y0 - unit(second) * (y0 @ unit(second)))
    side0, hinge0 = np.cross(axis, over), unit(np.cross(first, second))
    two = unit(two)
    fore = np.stack((two, hinge, np.cross(two, hinge)), 2) @ np.stack((axis, hinge0, np.cross(axis, hinge0)))
    extra = np.swapaxes(fore, 1, 2) @ held
    along = extra @ axis
    turned = np.cross(axis, along)
    sine, cosine = np.linalg.norm(turned, axis=1, keepdims=True), along @ axis
    angle = np.arctan2(sine[:, 0], cosine)[:, None]
    turned = turned / np.maximum(sine, 1e-9)
    # The turn round the arm is what is left when the hand is bent back.
    o = extra @ over
    o = o * np.cos(angle) - np.cross(turned, o) * np.sin(angle) + turned * dot(turned, o) * (1 - np.cos(angle))
    bend = np.degrees(turned * angle)
    elbow, wrist = np.array(start) + one, np.array(start) + ahead * d
    return bend @ over, bend @ side0, np.degrees(np.arctan2(o @ side0, o @ over)), np.maximum(long[:, 0] - a - b, 0), out, elbow, wrist


# ---------------------------------------------------------------- round the body

SLICE, LOW, HIGH, SECTORS = 0.03, 0.90, 1.36, 24
# How thick the forearm with its wraps and the hand are, and the places along them that must stay out of the body.
ALONG, THICK, HAND = (0.15, 0.35, 0.55, 0.75, 0.95), 0.040, 0.042


def learn_body(skeleton):
    """How far his clothes reach from the middle, for each height and way round him, at rest. The arms, and the mantle that
    goes along with them, are no part of it."""
    mesh = next(o for o in skeleton.children if o.type == "MESH")
    names = [g.name for g in mesh.vertex_groups]
    trunk = {i for i, n in enumerate(names) if n in ("hips", "spine", "chest") or n.startswith("robe_")}
    turned = skeleton.matrix_world.inverted() @ mesh.matrix_world
    at = np.array([turned @ v.co for v in mesh.data.vertices if sum(g.weight for g in v.groups if g.group in trunk) > 0.85])
    layers = round((HIGH - LOW) / SLICE) + 1
    far = np.full((layers, SECTORS), np.nan)
    way = np.arctan2(at[:, 1], at[:, 0]) / (2 * math.pi) * SECTORS
    for z in range(layers):
        near = np.abs(at[:, 2] - LOW - z * SLICE) < SLICE
        for a in range(SECTORS):
            off = np.abs((way - a + SECTORS / 2) % SECTORS - SECTORS / 2) < 0.8
            if (near & off).any():
                far[z, a] = np.percentile(np.hypot(at[near & off, 0], at[near & off, 1]), 97)
        known = ~np.isnan(far[z])
        far[z] = np.interp(np.arange(SECTORS), np.where(known)[0], far[z][known], period=SECTORS)
    BODY["far"] = far


def skirt(p, whole, at):
    """How far the robe of a pose reaches from the middle, for heights of SLICE from the floor up and 8 ways round."""
    top = at["hips"].z
    heights = np.arange(0, top + SLICE, SLICE)
    way, far = [], []
    for path in lower({}, p, whole["hips"], at["hips"]):
        flat = [np.array((a.x - at["hips"].x, a.y - at["hips"].y)) for a in path]
        way.append(math.atan2(*(flat[0] + flat[1])[::-1]))
        # Over his knees it goes ahead before it goes down: what is under it is inside.
        z = np.minimum.accumulate([a.z for a in path]) - np.arange(4) * 1e-4
        far.append(np.interp(heights, z[::-1], [np.linalg.norm(a) for a in flat][::-1]))
    order = np.argsort(way)
    return np.array(way)[order], np.array(far)[order]


def depth(points, whole, at):
    """How deep points (..., 3) are in the body of a pose, metres; below 0 outside. whole, at: the turns and joints of
    carried(), and "skirt" of the pose."""
    points = np.asarray(points, float)
    ways, reach = whole["skirt"]
    off = points - np.array(at["hips"])
    a = np.arctan2(off[..., 1], off[..., 0])
    n = np.searchsorted(ways, a) % 8
    span = (ways[n] - ways[n - 1]) % (2 * math.pi)
    v = ((a - ways[n - 1]) % (2 * math.pi)) / span
    i = np.clip((points[..., 2] / SLICE).astype(int), 0, reach.shape[1] - 1)
    out = np.where(off[..., 2] < 0, reach[n - 1, i] * (1 - v) + reach[n, i] * v + 0.01 - np.hypot(off[..., 0], off[..., 1]), -1.0)
    for name, turned, low, high in (("hips", whole["hips"], 0.95, 1.10), ("spine", whole["spine"], 1.10, 1.25), ("chest", whole["chest"], 1.25, HIGH)):
        p = (points - np.array(at[name])) @ np.array(turned.to_matrix()) + np.array(J[name])
        z = np.clip((p[..., 2] - LOW) / SLICE, 0, len(BODY["far"]) - 1.001)
        a = np.arctan2(p[..., 1], p[..., 0]) / (2 * math.pi) * SECTORS % SECTORS
        i, k = z.astype(int), a.astype(int) % SECTORS
        u, v, n = z - i, a % 1.0, (k + 1) % SECTORS
        far = BODY["far"]
        edge = (far[i, k] * (1 - v) + far[i, n] * v) * (1 - u) + (far[i + 1, k] * (1 - v) + far[i + 1, n] * v) * u
        inside = edge - np.hypot(p[..., 0], p[..., 1])
        beyond = np.maximum(np.maximum(low - 0.02 - p[..., 2], p[..., 2] - high - 0.02), 0)
        out = np.maximum(out, np.where(beyond > 0, -1.0, inside))
    return out


def pressed(elbow, wrist, point, whole, at):
    """How deep the forearm and the hand are in the body, with their thickness, metres: the sum over places along them."""
    places = [elbow + (wrist - elbow) * k for k in ALONG] + [wrist + (point - wrist) * 0.5, np.broadcast_to(point, wrist.shape)]
    thick = np.array([THICK] * len(ALONG) + [HAND] * 2)
    return np.maximum(depth(np.stack(places, 1), whole, at) + thick, 0).sum(1)


def aside(poses, comes_round):
    """The poses with the fists where both forearms can pass by the body: moved ahead, out to the side or up, as little as
    it takes, and smoothly from frame to frame."""
    rolls, swivels = np.radians(np.arange(0, 360, 40)), np.radians(np.arange(-70, 71, 35))
    roll, swivel = (g.ravel() for g in np.meshgrid(rolls, swivels, indexing="ij"))
    level = np.zeros_like(roll)
    steps = [Vector((x, y, z)) for y in (0, 0.03, 0.06, 0.09, 0.12, 0.16, 0.20) for x in (-0.12, -0.08, -0.04, 0, 0.04, 0.08) for z in (-0.04, 0, 0.05, 0.10, 0.17)]
    price = np.array([(m.length / 0.10) ** 2 for m in steps])

    def costs(p, side, moves, whole, at, grips):
        point, way, _ = grips[side]
        u = np.array(way.orthogonal().normalized())
        w = np.cross(np.array(way), u)
        knuckles = u * np.cos(roll)[:, None] + w * np.sin(roll)[:, None]
        hint = np.array(whole["chest"] @ Vector(p["E" + side[1]]))
        out = []
        for m in moves:
            there = point + whole["chest"] @ m
            over, askew, about, short, _, elbow, wrist = wrists(side, at["upper_arm" + side], (there, way), hint, knuckles, level, swivel)
            deep = pressed(elbow, wrist, np.array(there), whole, at)
            out.append(((over / OVER) ** 2 + (askew / ASIDE) ** 2 + (about / ROUND_ARM) ** 2 + (np.degrees(swivel) / ELBOW) ** 2
                        ).min() * 0.05 + ((deep / 0.012) ** 2 + (short / 0.01) ** 2 + 0.02 * (over / OVER) ** 4).min())
        return np.array(out)
    right, left = [], []
    every = 2  # half of the frames are enough: the way between them is made smooth anyway
    for p in poses[::every]:
        _, whole, at, grips, _ = carried(p)
        whole["skirt"] = skirt(p, whole, at)
        loose = 1 - min(max(float(p["hang"][0]), 0.0), 1.0)
        back = round(float(p["carry"][0])) == 1
        two = min(max(float(p["two"][0]), 0.0), 1.0)
        if loose < 0.05:
            right.append(np.zeros(3)), left.append(np.zeros(3))
            continue
        a, b = (costs(p, side, steps, whole, at, grips) for side in (".R", ".L"))
        one = np.array(steps[int((a + b * two + price).argmin())])
        # What the left hand does on its own; on the hilt over his shoulder it stays.
        own = np.zeros(3) if back and p["GL"][0] > 0.9 else np.array(steps[int((b + price).argmin())])
        right.append(one * loose), left.append((own * (1 - two) + one * two) * loose)
    out = []
    ways = [np.stack([np.interp(np.arange(len(poses)), np.arange(len(way)) * every, np.array(way)[:, i]) for i in range(3)], 1) for way in (right, left)]
    kernel = np.array((1, 4, 7, 8, 7, 4, 1), float)
    kernel /= kernel.sum()
    for n, way in enumerate(ways):
        for _ in range(2):
            long = np.r_[way[-4:-1], way, way[1:4]] if comes_round else np.r_[way[:1], way[:1], way[:1], way, way[-1:], way[-1:], way[-1:]]
            way = np.stack([np.convolve(long[:, i], kernel, "valid") for i in range(3)], 1)
        ways[n] = way
    for i, p in enumerate(poses):
        p = dict(p)
        held = min(max(float(p["held"][0]), 0.0), 1.0)
        turned = carried(p)[1]["chest"]
        for key, way in zip(("G", "LG"), ways):
            # Fists that stay in the room are given in its axes.
            p[key] = p[key] + way[i] * held + np.array(turned @ Vector(way[i])) * (1 - held)
        out.append(p)
    return out


# How far each of them goes before it hurts, degrees.
OVER, ASIDE, ROUND_ARM, ELBOW = 45.0, 24.0, 60.0, 40.0


def holds(poses, comes_round):
    """[{side: (knuckles, tilt, elbow)}] for the poses of a clip. A handle is round, so a hand may be turned any way about
    it, and only few of those ways are good for the wrist. Of all of them this takes the most comfortable one that also goes
    smoothly from frame to frame; the elbow and how askew the handle lies in the palm (up to 20 degrees) help."""
    n = len(poses)
    order = list(range(n)) if not comes_round else [i % (n - 1) for i in range(3 * (n - 1) + 1)]
    seen = [carried(p) for p in poses]
    for p, (_, whole, at, _, _) in zip(poses, seen):
        whole["skirt"] = skirt(p, whole, at)
    plan = [{} for _ in poses]
    loose = [1 - min(max(float(p["hang"][0]), 0.0), 1.0) for p in poses]
    for side in (".R", ".L"):
        hints = [np.array(whole["chest"] @ Vector(p["E" + side[1]])) for p, (_, whole, _, _, _) in zip(poses, seen)]
        # Directions square to the handle, carried along with it from frame to frame.
        frames, last = [], np.array((0.0, 0.3, -1.0))
        for i in order:
            way = np.array(seen[i][3][side][1])
            last = last - way * (last @ way)
            last = last / np.linalg.norm(last)
            frames.append((last, np.cross(way, last)))

        def cost(k, roll, tilt, swivel):
            i = order[k]
            u, w = frames[k]
            r = roll[:, None]
            over, askew, about, short, _, elbow, wrist = wrists(side, seen[i][2]["upper_arm" + side], seen[i][3][side], hints[i], u * np.cos(r) + w * np.sin(r), tilt, swivel)
            hurts = lambda x: x ** 2 + 0.5 * x ** 6
            return (hurts(over / OVER) + hurts(askew / ASIDE) + hurts(about / ROUND_ARM) + (np.degrees(swivel) / ELBOW) ** 2 + 0.3 * (np.degrees(tilt) / 20) ** 2
                    + (pressed(elbow, wrist, np.array(seen[i][3][side][0]), seen[i][1], seen[i][2]) / 0.012) ** 2 * loose[i]
                    + (short / 0.01) ** 2 + (np.maximum(np.abs(about) - 105, 0) / 4) ** 2)  # nor does it ever come all the way round

        def best(rolls, tilts, swivels, steps):
            """The cheapest way through the grids, which are given for every frame."""
            total, came = None, []
            for k in range(len(order)):
                grid = np.meshgrid(rolls[k], tilts[k], swivels[k], indexing="ij")
                here = cost(k, *(g.ravel() for g in grid)).reshape(grid[0].shape)
                if total is not None:
                    back = []
                    for ax, (values, step) in enumerate(zip((rolls, tilts, swivels), steps)):
                        jump = values[k][:, None] - values[k - 1][None, :]
                        if ax == 0:
                            jump = (jump + math.pi) % (2 * math.pi) - math.pi
                        moved = np.moveaxis(total, ax, 0)
                        sums = (jump / step).reshape(jump.shape + (1, 1)) ** 2 + moved[None]
                        pick = sums.argmin(1)
                        total = np.moveaxis(np.take_along_axis(sums, pick[:, None], 1)[:, 0], 0, ax)
                        back.append(np.moveaxis(pick, 0, ax))
                    came.append(back)
                    total = total + here
                else:
                    total = here
            at = list(np.unravel_index(total.argmin(), total.shape))
            found = [tuple(at)]
            for back in reversed(came):
                for ax in (2, 1, 0):
                    at[ax] = back[ax][tuple(at)]
                found.append(tuple(at))
            found.reverse()
            return [np.array([values[k][f[ax]] for k, f in enumerate(found)]) for ax, values in enumerate((rolls, tilts, swivels))]
        steps = [math.radians(x) for x in (14, 6, 10)]
        turns = lambda *a: np.radians(np.arange(*a, dtype=float))
        many = len(order)
        got = best([turns(0, 360, 12)] * many, [turns(-20, 21, 10)] * many, [turns(-75, 76, 15)] * many, steps)
        got = best([g + turns(-12, 13, 3) for g in got[0]], [np.clip(g + turns(-6, 7, 3), -0.35, 0.35) for g in got[1]], [g + turns(-15, 16, 5) for g in got[2]], steps)
        got[0] = np.unwrap(got[0])
        for _ in range(3):  # off the steps of the grid
            got = [np.r_[g[0], 0.25 * g[:-2] + 0.5 * g[1:-1] + 0.25 * g[2:], g[-1]] for g in got]
        for i in range(n):
            k = i if not comes_round else i + n - 1
            u, w = frames[k]
            knuckles = u * math.cos(got[0][k]) + w * math.sin(got[0][k])
            told = wrists(side, seen[i][2]["upper_arm" + side], seen[i][3][side], hints[i], knuckles[None], got[1][k:k + 1], got[2][k:k + 1])
            plan[i][side] = (Vector(knuckles), float(got[1][k]), Vector(told[4][0]))
            plan[i]["wrist" + side] = [float(t[0]) for t in told[:4]]
    return plan


def solve(p, hold):
    """bone -> its turn from rest, in the armature's axes, on top of its parent's; "sword" -> its place and turn in the room.
    hold: side -> (knuckles, tilt, elbow) of that arm, from holds()."""
    out, whole, at, grips, sword = carried(p)
    base = at["hips"]
    hang = min(max(float(p["hang"][0]), 0.0), 1.0)
    for side, m in ((".R", 1), (".L", -1)):
        shoulder, upper, fore, hand = ("shoulder" + side, "upper_arm" + side, "forearm" + side, "hand" + side)
        first, second = J[fore] - J[upper], J[hand] - J[fore]
        one, two_, whole[hand], _ = arm(side, at[upper], grips[side], *hold[side])
        # A hand that holds nothing goes on where the forearm goes.
        whole[hand] = two_.slerp(whole[hand], grips[side][2])
        # Most of what the wrist turns round the arm, the forearm turns.
        extra, axis = two_.inverted() @ whole[hand], second.normalized()
        if extra.w < 0:
            extra.negate()
        roll = Quaternion((extra.w, *(axis * Vector((extra.x, extra.y, extra.z)).dot(axis)))).normalized()
        two_ = two_ @ Quaternion().slerp(roll, 0.55)
        if hang:
            loose = whole[shoulder].slerp(Quaternion(), 0.5)
            # The backs of the hands look half ahead, as in the concept.
            half, full = (loose @ Quaternion(axis, math.radians(-m * a)) for a in (42, 52))
            one, two_, whole[hand] = one.slerp(loose, hang), two_.slerp(half, hang), whole[hand].slerp(full, hang)
        whole[upper], whole[fore] = one, two_
        at[fore] = at[upper] + one @ first
        at[hand] = at[fore] + two_ @ second
        out[shoulder] = whole["chest"].inverted() @ whole[shoulder]
        out[upper] = whole[shoulder].inverted() @ one
        # The mantle goes half of the way with the arm, and more of it the higher the arm is, or the bone would come through.
        high = min(max((math.degrees(out[upper].angle) - 35) / 45, 0.0), 1.0)
        out["drape" + side] = Quaternion().slerp(out[upper], 0.5 + 0.4 * high * high * (3 - 2 * high))
        out[fore] = one.inverted() @ two_
        out[hand] = two_.inverted() @ whole[hand]
        fist(out, side, float(p["GR"][0]) if m > 0 else max(float(p["two"][0]), float(p["GL"][0])))
    lower(out, p, whole["hips"], base)
    out["sword"] = sword
    return out


def lower(out, p, hips, base):
    """The legs of a pose and the robe over them; gives back what robe() does."""
    legs = {}
    for side, s in ((".R", "R"), (".L", "L")):
        thigh, shin, foot, toe = ("thigh" + side, "shin" + side, "foot" + side, "toe" + side)
        start = base + hips @ (J[thigh] - J["hips"])
        pitch = float(p["P" + s][0])
        flat = Quaternion((0, 0, 1), math.radians(float(p["Y" + s][0])))
        one, two = two_bones(start, J[shin] - J[thigh], J[foot] - J[shin], Vector(p["F" + s]), flat @ Vector(p["K" + s]), Vector((-1, 0, 0)))
        turned = flat @ q((pitch, 0, 0))
        out[thigh] = hips.inverted() @ one
        out[shin] = one.inverted() @ two
        out[foot] = two.inverted() @ turned
        out[toe] = q((max(0.0, -pitch) * 0.6, 0, 0))
        knee = start + one @ (J[shin] - J[thigh])
        legs[side] = (start, knee, knee + two @ (J[foot] - J[shin]))
    return robe(out, hips, base, legs, float(p["cloth"][0]))


def soft(a, b, x):
    k = min(max((x - a) / (b - a), 0.0), 1.0)
    return k * k * (3 - 2 * k)


def robe(out, hips, base, legs, lift):
    """The robe hangs from the hips, straight down more than along with them; a leg under it pushes it out, and where it
    meets the ground it lies down on it. Gives back the joints of every chain, from the hips to the hem."""
    down = Vector((0, 0, -1))
    points = []
    for start, knee, ankle in legs.values():
        points += [(start.lerp(knee, k), THIGH + KNEE * k * k) for k in (0.3, 0.5, 0.7, 0.85, 1.0)]
        points += [(knee.lerp(ankle, k), SHIN + KNEE * (1 - k)) for k in (0.2, 0.4, 0.6, 0.8, 0.95)]
    level = Quaternion((0, 0, 1), hips.to_euler("ZXY").z)
    chains = []
    for name in ROBE:
        rest = [J["%s_%d" % (name, i)] for i in range(3)] + [J[name + "_2>"]]
        # Out of the robe here: it is wider than deep.
        way = Vector((rest[2].x / ROUND[0] ** 2, rest[2].y / ROUND[1] ** 2, 0)).normalized()
        chains.append({"name": name, "rest": rest, "way0": way, "way": level @ way, "at": base + hips @ (rest[0] - J["hips"]), "turned": hips, "path": []})
        chains[-1]["path"].append(chains[-1]["at"].copy())
    for i in range(3):
        for c in chains:
            s = c["rest"][i + 1] - c["rest"][i]
            tilt = hips @ down
            plain = math.degrees(math.atan2(s.dot(c["way0"]), -s.z)) + 0.35 * math.degrees(math.atan2(tilt.dot(c["way"]), -tilt.z)) + lift
            side = Vector((0, 0, 1)).cross(c["way"])
            aside = s.dot(Vector((0, 0, 1)).cross(c["way0"]))
            long = math.sqrt(s.length_squared - aside * aside)
            pushed = 0.0
            for place, thick in points:
                d = place - c["at"]
                far = d.length
                if far < 0.15 or far > s.length + 0.07:
                    continue
                over = math.degrees(math.atan2(d.dot(c["way"]), -d.z) + math.asin(min(1.0, thick / far))) - plain
                if over > 0 and over < 150:
                    pushed += (over * soft(0.30, 0.14, abs(d.dot(side) - aside * min(1.0, far / s.length)))) ** 20
            c["plain"], c["more"], c["long"], c["s"], c["aside"] = plain, pushed ** 0.05, long, s, side * aside
        more = [c["more"] for c in chains]
        for k, c in enumerate(chains):
            beside = 0.5 * (more[k - 1] + more[(k + 1) % 8])
            angle = min(c["plain"] + max(c["more"], 0.8 * beside), 125.0)
            drop = (c["at"].z - FLOOR) / c["long"]
            if drop < 1:
                angle = max(angle, math.degrees(math.acos(max(drop, -0.2))))
            a = math.radians(angle)
            to = (c["way"] * math.sin(a) + down * math.cos(a)) * c["long"] + c["aside"]
            now = (level @ c["s"]).rotation_difference(to) @ level
            out["%s_%d" % (c["name"], i)] = c["turned"].inverted() @ now
            c["turned"] = now
            c["at"] = c["at"] + to
            c["path"].append(c["at"].copy())
    return [c["path"] for c in chains]


# ---------------------------------------------------------------- walking

def step_cycle(period, stance, front, back, lift, width, toes=(16, -38), low=0.115):
    """Where an ankle is in a stride: on the ground `stance` of the time, going back from front to back."""
    def at(t, late):
        s = (t / period + late) % 1.0
        if s < stance:
            k = s / stance
            y = front + (back - front) * k
            heel = max(0.0, (k - 0.55) / 0.45) ** 1.6
            pitch = toes[0] * max(0.0, 1 - k / 0.18) + toes[1] * heel * 0.75
            z = low + 0.085 * heel
        else:
            k = (s - stance) / (1 - stance)
            e = k * k * (3 - 2 * k)
            y = back + (front - back) * e
            z = low + 0.085 * (1 - k) ** 2 + lift * math.sin(math.pi * min(1.0, k * 1.08)) ** 1.2 if k < 0.925 else low
            pitch = toes[1] * 0.75 * (1 - k) ** 1.5 * 1.3 + toes[0] * max(0.0, (k - 0.55) / 0.45)
        return np.array((width, y, z)), np.array((pitch,))
    return at


def gait(period, going, legs, sway, bob, nod):
    """legs: step_cycle. The sword holds the chest back, so it hardly turns; the blade nods with every step."""
    def at(t):
        a = 2 * math.pi * t / period
        p = dict(pose(going))
        for s, late in (("R", 0.0), ("L", 0.5)):
            p["F" + s], p["P" + s] = legs(t, late)
            if s == "L":
                p["FL"] = p["FL"] * np.array((-1, 1, 1))
            p["Y" + s] = np.array((-7.0 if s == "R" else 7.0,))
        # The right foot is ahead at t = 0: the hips lead it, the chest answers.
        turned = math.cos(a)
        p["root"] = p["root"] + np.array((0.022 * sway * math.sin(a), 0, bob * math.cos(2 * a + 0.9)))
        p["hips"] = p["hips"] + np.array((0, 3.0 * sway * math.sin(a), 8 * sway * turned))
        p["spine"] = p["spine"] + np.array((0, -1.0 * sway * math.sin(a), -4 * sway * turned))
        p["chest"] = p["chest"] + np.array((1.5 * sway * math.cos(2 * a), -2.0 * sway * math.sin(a), -7 * sway * turned))
        p["head"] = p["head"] + np.array((-1.0 * sway * math.cos(2 * a + 0.5), 0, 3 * sway * turned))
        p["G"] = p["G"] + np.array((0.010 * math.sin(a), 0.006, 0.012 * math.cos(2 * a + 0.5))) * sway
        p["B"] = p["B"] + np.array((0.02 * math.sin(a), 0, nod * math.cos(2 * a - 0.4)))
        return p
    return period, at


# ---------------------------------------------------------------- poses

# The blade trails behind him, low on his right.
TAIL = dict(G=(0.235, 0.075, 1.020), B=(0.42, -0.80, -0.42), E=(0.45, 0.62, -0.62), ER=(0.75, -0.60, -0.15), EL=(-0.75, 0.05, -0.65), GL=(1,))
KNEELS = dict(root=(0, -0.03, -0.47), hips=(-8, 0, 0), spine=(-9, 0, 0), chest=(-12, 0, 0), neck=(-8, 0, 0), head=(-10, 0, 0),
              FR=(0.20, -0.40, 0.14), PR=(-60,), YR=(-6,), KR=(0.30, 1, -0.2), FL=(-0.20, 0.21, 0.115), YL=(8,), KL=(-0.4, 1, 0.3))
# The blade stands in the ground ahead of him and he hangs on it.
PLANTED = dict(held=(0,), G=(0.04, 0.80, 0.88), B=(-0.02, 0.76, -0.65), E=(0.10, 0.65, 0.76), ER=(0.97, 0.10, -0.20), EL=(-0.97, 0.10, -0.20))
# As in the concept: the sword on his back, the arms hanging, the head a little down and to his left.
RESTS = dict(root=(0, 0, 0), hips=(0, 0, 0), spine=(0, 0, 0), chest=(0, 0, 0), neck=(-4, 0, 4), head=(-7, 0, 7), hang=(1,), carry=(1,), two=(0,), GR=(0,), GL=(0.35,),
             G=(0.35, 0.05, 0.86), B=(0, 1, 0), E=(0.2, 0, -1), LG=(-0.35, 0.05, 0.86), LB=(0, 1, 0), LE=(-0.2, 0, -1),
             FR=(0.197, -0.022, 0.115), FL=(-0.197, -0.022, 0.115), YR=(0,), YL=(0,))


def stance():
    period = 4.0
    f = through([(0.0, pose(RESTS)), (2.0, pose(RESTS, root=(0.008, 0, -0.002), head=(-8, 0, 9)))], period)
    return period, also(f, chest=wave(period, (1.0, 0, 0), 0.0, 2), spine=wave(period, (0.5, 0, 0), 0.06, 2), SR=wave(period, (0, -1.2, 0), 0.02, 2),
                        SL=wave(period, (0, 1.2, 0), 0.02, 2))


def reaches(**more):
    """The left hand on the hilt over his shoulder."""
    g, b, e = BACK
    at = tuple(g[i] - b[i] * APART for i in range(3))
    return dict(RESTS, hang=(0,), LG=at, LB=b, LE=e, GL=(1,), EL=(-0.9, 0.35, 0.25), SL=(0, 14, 0), chest=(4, 0, 8), head=(-2, 0, 10), G=(0.33, 0.14, 0.93), **more)


def drawing(start):
    """[(seconds, pose)] from the sword on his back to the guard, `start` seconds in: the left hand takes it off, over the
    shoulder, and the right one meets it before his chest."""
    up = pose(root=(0, 0, -0.03), carry=(2,), two=(0,), LG=(-0.36, 0.06, 1.74), LB=(0.30, -0.80, 0.50), LE=(0.55, 0.60, 0.60), GL=(1,), EL=(-0.9, 0.3, 0.0), SL=(0, 12, 0),
              G=(0.22, 0.30, 1.20), B=(-0.2, 0.7, 0.6), E=(0.1, 0.6, -0.7), GR=(0.2,), chest=(5, 0, 10), head=(0, 0, 2), spine=(0, 0, 4), hips=(0, 0, 0))
    # The hand goes round ahead of the shoulder: close by it the elbow would whip about.
    ahead = pose(up, root=(0, 0, -0.04), LG=(-0.24, 0.40, 1.66), LB=(0.20, -0.42, 0.88), LE=(0.36, 0.84, 0.32), two=(0.3,), chest=(2, 0, 7), G=(0.10, 0.38, 1.32), GR=(0.6,), EL=(-0.9, 0.0, -0.3))
    meets = pose(root=(0, 0, -0.05), carry=(2,), two=(1,), G=(0.02, 0.44, 1.40), B=(0.10, 0.10, 0.99), E=(0.10, 0.99, -0.10), chest=(0, 0, 4), head=(2, 0, 0), hips=(-2, 0, -4),
                 ER=(0.85, -0.2, -0.4), EL=(-0.85, -0.2, -0.4))
    falls = pose(root=(0.01, 0.01, -0.075), chest=(-10, 0, -5), spine=(-6, 0, -3), G=(0.155, 0.36, 1.02), B=(0.38, 0.72, -0.58))
    taken = pose(reaches(), carry=(2,))
    return [(start, pose(reaches())), (start + 0.06, taken), (start + 0.28, up), (start + 0.41, ahead), (start + 0.54, meets), (start + 0.61, dict(meets, carry=np.zeros(1))),
            (start + 0.80, falls), (start + 1.30, guard())]


def draw():
    keys = [(0.0, pose(RESTS))] + drawing(0.34)
    return keys[-1][0], through(keys)


# How he stands: the sword is too heavy to be held up. It hangs from his right arm, the point lies in the ground behind him, and
# it draws the shoulder down and all of him after it. The left arm hangs. guard() is the pose, with the arms.
GUARD = dict(root=(0.012, 0, -0.050), hips=(-3, 3, -12), spine=(-6, 4, -3), chest=(-10, 7, -6), neck=(-2, -4, 6), head=(-2, -7, 14), SR=(0, 16, -5), SL=(0, -3, 0), two=(0,), ER=(0.60, -0.80, 0.0), GL=(0.25,))
# Where the blade lies then (swung()).
LIES = (-156, -60, -90)


def tows(f, back, out):
    """f with the right fist where its arm is nearly straight, however the torso leans: so far behind the shoulder and out
    to the side, degrees from straight down."""
    def at(t):
        p = dict(f(t))
        _, whole, joints, _, _ = carried(p)
        upper, fore, hand = (J[n + ".R"] for n in ("upper_arm", "forearm", "hand"))
        long = 0.965 * ((fore - upper).length + (hand - fore).length) + 0.7 * (GRIP["at"] - hand).length
        fist = joints["upper_arm.R"] + q((-back, 0, 0)) @ q((0, -out, 0)) @ Vector((0, 0, -long))
        p["G"] = np.array(J["chest"] + whole["chest"].inverted() @ (fist - joints["chest"]))
        return p
    return at


def hangs(f, swings):
    """f with the left arm hanging from its shoulder nearly straight, however the torso leans. swings(t): how far it is
    ahead and how far out to the side, degrees."""
    def at(t):
        p = dict(f(t))
        _, whole, joints, _, _ = carried(p)
        ahead, out = swings(t)
        turned = q((ahead, 0, 0)) @ q((0, out, 0))
        way, looks = turned @ Vector((0, 1, 0)), turned @ Vector((-0.2, 0, -1))
        upper, fore, hand = (J[n + ".L"] for n in ("upper_arm", "forearm", "hand"))
        flip = lambda a: Vector((-a[0], a[1], a[2]))
        wrist = joints["upper_arm.L"] + turned @ Vector((0, 0, -0.985 * ((fore - upper).length + (hand - fore).length)))
        fist = wrist + turn(flip(GRIP["blade"]), flip(GRIP["edge"]), way, looks) @ (flip(GRIP["at"]) - hand)
        chest, back = joints["chest"], whole["chest"].inverted()
        p["LG"], p["LB"], p["LE"] = (np.array(v) for v in (J["chest"] + back @ (fist - chest), back @ way, back @ looks))
        p["EL"] = np.array(back @ (turned @ Vector((-0.25, -0.95, 0))))
        return p
    return at


def towed(f, back=9, out=11, left=True):
    """f with the sword hanging from the right arm behind him; left: and the left arm hangs, too."""
    f = swung(tows(f, back, out), [(0.0, *LIES), (1.0, *LIES)])
    return hangs(f, lambda t: (1, 6)) if left else f


def guard(**more):
    return towed(lambda t: pose(GUARD, **more))(0.0)


def idle():
    """He only stands and breathes, and with every breath the sword draws him down again."""
    period = 4.2
    sags = pose(GUARD, root=(0.024, -0.004, -0.062), hips=(-3, 4, -13), spine=(-7, 5, -3), chest=(-12, 8, -7), head=(-6, -9, 12), SR=(0, 19, -5))
    f = through([(0.0, pose(GUARD)), (2.3, sags)], period)
    f = towed(also(f, chest=wave(period, (1.6, 0, 0.4), 0.0, 2), spine=wave(period, (0.8, 0, 0), 0.06, 2), root=wave(period, (0, 0, 0.004), 0.05, 2), SR=wave(period, (0, -1.5, 0), 0.0, 2),
                       SL=wave(period, (0, 1.5, 0), 0.0, 2)))
    g, b, _ = carried(f(0.0))[3][".R"]
    point = g + b * POINT
    # The point stays where it is, whatever he does.
    planted = swung(f, [(0.0, *LIES), (1.0, *LIES)], [(0.0, 99.0, (point.x, point.y))])
    return period, hangs(planted, lambda t: (1 + 1.2 * math.sin(2 * math.pi * t / period - 0.6), 6))


WALKS = dict(GUARD, hips=(-6, 3, -5), spine=(-7, 4, -2), chest=(-11, 7, -4), neck=(0, -3, 3), head=(3, -6, 9))


def walk():
    period, f = gait(1.06, WALKS, step_cycle(1.06, 0.62, 0.32, -0.33, 0.06, 0.165), 1.0, 0.016, 0.0)
    return period, hangs(towed(f, 18, 11, False), lambda t: (10 * math.cos(2 * math.pi * t / period - 0.5), 6))


# He tows the sword: his right arm is drawn out nearly straight behind him (tows()), the point ploughs the ground, and he leans into it like a horse
# into its collar. The left arm hangs down (hangs()).
RUNS = dict(root=(-0.02, 0.02, -0.120), hips=(-15, 3, -13), spine=(-10, 2, -5), chest=(-13, 4, -13), neck=(6, 0, 9), head=(15, -3, 20), two=(0,), SR=(0, 8, -8),
            ER=(0.60, -0.80, 0.0), GL=(0.25,))


def run(worn=False):
    """Long strides, as few as they can be: every foot comes down with all of his weight, his knees give, and he has to push
    himself off again. The step on the side of the sword is the heavier one. worn: he hardly can any more; shorter steps, his
    head hangs and the leg by the sword gives way."""
    period, stands = (0.86, 0.24) if worn else (1.0, 0.23)
    legs = step_cycle(period, stands, 0.46, -0.57, 0.100, 0.130, (14, -56)) if worn else step_cycle(period, stands, 0.52, -0.63, 0.150, 0.120, (16, -62))
    going = dict(RUNS, root=(-0.02, 0.03, -0.150), hips=(-20, 4, -13), spine=(-14, 2, -5), chest=(-17, 5, -13), neck=(0, 0, 9), head=(6, -5, 18)) if worn else RUNS
    limps = 0.075 if worn else 0.028
    # The middle of the first flight; he is at his lowest a moment after a foot has come down.
    flies = (stands + 0.5) / 2

    def at(t):
        a = 2 * math.pi * t / period
        p = dict(pose(going))
        for s, late in (("R", 0.0), ("L", 0.5)):
            p["F" + s], p["P" + s] = legs(t, late)
            if s == "L":
                p["FL"] = p["FL"] * np.array((-1, 1, 1))
            p["Y" + s] = np.array((-10.0 if s == "R" else 6.0,))
        # Up slowly, down at once: k is 1 at the top of a leap and -1 where his knees have given most.
        u = 2 * (t / period - flies) % 1.0
        k = math.cos(2 * math.pi * (0.5 * u / 0.36 if u < 0.36 else 0.5 + 0.5 * (u - 0.36) / 0.64))
        late = 2 * ((t - 0.045) / period - flies) % 1.0
        nods = math.cos(2 * math.pi * (0.5 * late / 0.36 if late < 0.36 else 0.5 + 0.5 * (late - 0.36) / 0.64))
        loaded = 0.5 + 0.5 * math.cos(a - 0.9)  # 1 while he stands on the foot by the sword
        turned, side = math.cos(a), math.sin(a + 0.4)
        p["root"] = p["root"] + np.array((0.045 * side, 0, 0.060 * k - limps * loaded * (1 - k) * 0.5))
        p["hips"] = p["hips"] + np.array((2.5 * k, 5.0 * side, 11 * turned))
        p["spine"] = p["spine"] + np.array((2.0 * k, -2.0 * side, -5 * turned))
        p["chest"] = p["chest"] + np.array((4.0 * nods, -4.0 * side, -9 * turned))
        p["neck"] = p["neck"] + np.array((3.0 * nods, 0, 2 * turned))
        p["head"] = p["head"] + np.array((5.0 * nods, 2.0 * side, 4 * turned))
        p["SL"] = p["SL"] + np.array((0, -3.0 * nods, 0))
        return p
    # The point is on the ground: it only swings a little from side to side behind him.
    towed = swung(tows(at, 24, 12), [(period * i / 8, -156 + 4 * math.sin(2 * math.pi * (i / 8 - 0.15)), -60, -90) for i in range(9)])
    # The left arm only sways a little with the right leg, and after it.
    return period, hangs(towed, lambda t: (-3 + 8 * math.cos(2 * math.pi * t / period - 0.7), 5 + 1.5 * math.sin(4 * math.pi * t / period)))


CROUCHES = dict(TAIL, root=(0, -0.04, -0.28), hips=(-14, 0, -14), spine=(-10, 0, -4), chest=(-10, 0, -8), neck=(8, 0, 10), head=(15, 0, 14), FR=(0.24, -0.24, 0.135), PR=(-14,),
                YR=(-28,), FL=(-0.21, 0.25, 0.115), YL=(6,), G=(0.250, 0.110, 1.080), B=(0.46, -0.84, -0.20))


def crouch():
    f = through([(0.0, pose(CROUCHES)), (1.5, pose(CROUCHES, root=(0, -0.04, -0.290)))], 3.0)
    return 3.0, also(f, chest=wave(3.0, (1.4, 0, 0), 0.0))


def crouch_walk():
    going = dict(CROUCHES, hips=(-14, 0, -4), spine=(-10, 0, -2), chest=(-10, 0, -6), neck=(8, 0, 4), head=(15, 0, 6))
    return gait(0.66, going, step_cycle(0.66, 0.58, 0.42, -0.44, 0.05, 0.19, (8, -36)), 0.7, 0.012, 0.015)


JUMPS = dict(TAIL, root=(0, 0, 0.02), hips=(-6, 0, -8), spine=(-3, 0, -2), chest=(2, 0, -8), neck=(0, 0, 6), head=(4, 0, 10), FR=(0.18, -0.20, 0.33), PR=(-46,), FL=(-0.18, 0.22, 0.42),
             PL=(-18,), YR=(-8,), YL=(8,), G=(0.255, 0.140, 1.060), B=(0.44, -0.72, -0.54), cloth=(6,))
# The sword stays where the jump has it, behind him and low; it only lags a little as he drops.
FALLS = dict(TAIL, root=(0, 0, 0.0), hips=(-5, 0, -8), spine=(1, 0, 0), chest=(4, 0, -4), head=(-10, 0, 8), FR=(0.24, -0.15, 0.25), PR=(-32,), FL=(-0.21, 0.19, 0.31), PL=(-20,), YR=(-16,),
             YL=(10,), G=(0.262, 0.120, 1.085), B=(0.44, -0.80, -0.36), cloth=(11,))


def jump():
    up = pose(TAIL, FR=(0.18, -0.13, 0.17), PR=(-44,), FL=(-0.18, 0.13, 0.22), PL=(-24,), chest=(4, 0, -8), root=(0, 0, 0), cloth=(1,))
    return 0.38, through([(0.0, up), (0.13, pose(JUMPS)), (0.38, pose(JUMPS, FL=(-0.18, 0.20, 0.39), cloth=(9,)))])


def air_jump():
    tuck = dict(JUMPS, root=(0, 0, 0.06), hips=(-16, 0, -4), chest=(-14, 0, -4), head=(8, 0, 4), FR=(0.18, 0.12, 0.58), PR=(-28,), FL=(-0.18, 0.18, 0.60), PL=(-28,), cloth=(4,))
    return 0.42, through([(0.0, pose(JUMPS)), (0.11, pose(tuck)), (0.26, pose(JUMPS, cloth=(12,))), (0.42, pose(FALLS))])


def fall():
    f = through([(0.0, pose(FALLS)), (0.4, pose(FALLS, FR=(0.25, -0.11, 0.27), FL=(-0.21, 0.15, 0.29)))], 0.8)
    return 0.8, also(f, B=wave(0.8, (0.02, 0.03, 0.0), 0.1), cloth=wave(0.8, (1.5,), 0.2, 2), chest=wave(0.8, (1.2, 0, 1.0), 0.0))


def land():
    """His knees give, and the sword comes down behind him where the guard has it."""
    down = guard(root=(0, -0.02, -0.25), hips=(-14, 0, -10), spine=(-10, 0, -2), chest=(-14, 0, -4), neck=(4, 0, 4), head=(12, 0, 8), cloth=(6,), FR=(0.27, -0.10, 0.115), FL=(-0.25, 0.15, 0.115))
    touches = pose(FALLS, FR=(0.25, -0.10, 0.15), FL=(-0.23, 0.14, 0.15), PR=(-14,), PL=(-8,))
    body = through([(0.0, touches), (0.10, down), (0.20, down), (0.55, guard())])
    # The knees take the blow at once; the arms are heavier and only then go down into the guard, or the sword and the left
    # hand would jump there. Meanwhile the blade is turned down as far as he bends over, so that its point never comes up.
    arms = through([(0.0, touches), (0.11, pose(touches, B=(0.44, -0.34, -0.84))), (0.42, guard()), (0.55, guard())])

    def at(t):
        a = arms(t)
        return dict(body(t), **{k: a[k] for k in ("G", "B", "E", "ER", "EL", "LG", "LB", "LE", "GR", "GL", "two")})
    return 0.55, at


def layered(f, **late):
    """The parts of the body one after the other instead of all at once: key -> seconds it comes later than the pose says,
    below 0 earlier. The hips lead, the torso follows, the cloth is last: that is what makes a blow heavy."""
    def at(t):
        p = dict(f(t))
        for k, by in late.items():
            p[k] = f(t - by)[k]
        return p
    return at


# How far ahead or behind the hands the rest of him is in a blow. The feet are down before the blade.
WHIP = dict(hips=-0.050, root=-0.040, spine=-0.032, chest=-0.018, FR=-0.050, PR=-0.050, YR=-0.050, FL=-0.030, YL=-0.030, neck=0.025, head=0.040)

# He is bones and the sword is iron, and every blow is a struggle with it. It never hangs in the air: its point lies on the
# ground, and he has to get his whole body under it before it comes up at all. It goes over in a tenth of a second, and then
# it is the sword that has him: it goes into the ground, or on round him, and tears him along until he hangs on it. The next
# blow begins where the last one has left him (toll.gd PERIOD, LANDS).
#
# In a blow the blade is told apart from the body, in the room: az, where it points, degrees, 0 ahead and more to his left;
# el, how far up, and on over his head past 90; edge, 0 where az grows, 90 where el sinks. An el too low for where his hands
# are lets the point drag over the ground (carried()). The fists (G) go with the chest as ever.

def swung(f, blade, stuck=()):
    """f with the blade of `blade`: [(seconds, az, el, edge)]. stuck: [(from, to, (x, y))]: the point is in the ground there
    all that time, whatever the body does."""
    track = through([(t, {"a": np.array(row, float), "carry": np.zeros(1)}) for t, *row in blade])

    def at(t):
        p = dict(f(t))
        az, el, edge = (math.radians(x) for x in track(t)["a"])
        way = Vector((-math.sin(az) * math.cos(el), math.cos(az) * math.cos(el), math.sin(el)))
        left = Vector((-math.cos(az), -math.sin(az), 0))
        sinks = Vector((-math.sin(az) * math.sin(el), math.cos(az) * math.sin(el), -math.cos(el)))
        looks = left * math.cos(edge) + sinks * math.sin(edge)
        _, whole, joints, _, _ = carried(p)
        chest, turned = joints["chest"], whole["chest"]
        g = chest + turned @ (Vector(p["G"]) - J["chest"])
        for start, end, (x, y) in stuck:
            k = soft(start, start + 0.05, t) * (1 - soft(end - 0.06, end, t)) if start > 0 else 1 - soft(end - 0.06, end, t)
            if k > 0:
                point = Vector((x, y, -0.05))
                there = (point - g).normalized()
                g = g.lerp(point - there * POINT, k)
                way = way.lerp(there, k).normalized()
        back = turned.inverted()
        p["G"], p["B"], p["E"] = (np.array(v) for v in (J["chest"] + back @ (g - chest), back @ way, back @ looks))
        return p
    return at


def strains(f, spans):
    """His bones shake under the load: spans: [(from, to, how much)]."""
    def at(t):
        p = dict(f(t))
        k = sum(much * soft(a, a + 0.08, t) * (1 - soft(b - 0.05, b, t)) for a, b, much in spans)
        if k:
            x, y, z = (math.sin(2 * math.pi * (w * t + o)) for w, o in ((9.0, 0.0), (11.0, 0.3), (7.0, 0.6)))
            for key, by in (("chest", (1.5 * x, 1.2 * y, 0.8 * z)), ("head", (2.2 * y, 1.6 * z, 1.4 * x)), ("G", (0.006 * y, 0.004 * z, 0.009 * x)), ("root", (0, 0, 0.005 * z))):
                p[key] = p[key] + np.array(by) * k
        return p
    return at


def feet(turned, at, right, left, up=(0.115, 0.115), toes=(0, 0)):
    """Where his feet are when he is turned about `at` that far: right, left: (aside, ahead) seen from there."""
    a = math.radians(turned)
    there = lambda x, y, z: (at[0] + x * math.cos(a) - y * math.sin(a), at[1] + x * math.sin(a) + y * math.cos(a), z)
    return dict(FR=there(*right, up[0]), FL=there(*left, up[1]), YR=(turned - 22,), YL=(turned + 10,), PR=(toes[0],), PL=(toes[1],))


# Where the first blow leaves him: turned to his left after the sword, which has gone into the ground there, and hanging on it.
SPENT_SIDE = dict(root=(-0.12, 0.10, -0.38), hips=(-17, -9, 60), spine=(-12, -6, 20), chest=(-15, -10, 40), neck=(0, 0, -22), head=(2, 6, -40), SR=(0, 8, 0), SL=(0, -6, 0), G=(-0.18, 0.44, 1.06),
                  FR=(0.24, -0.30, 0.19), PR=(-46,), YR=(2,), FL=(-0.27, 0.44, 0.115), YL=(24,), ER=(0.6, 0.6, -0.5), EL=(-0.8, -0.4, -0.3))
SINKS_SIDE = dict(root=(-0.12, 0.10, -0.42), chest=(-19, -10, 40), head=(-8, 6, -38))


def in_side():
    """Where the point is in the ground then."""
    side = swung(lambda t: pose(SPENT_SIDE), [(0.0, 110, -60, 0), (1.0, 110, -60, 0)])(0.0)
    g, b, _ = carried(side)[3][".R"]
    point = g + b * POINT
    return point.x, point.y


# Where the blow from above leaves him: folded over the sword that stands in the ground before him, on the knee that gave way.
SPENT_LEFT = dict(root=(-0.02, 0.17, -0.34), hips=(-22, -2, 20), spine=(-15, -2, 7), chest=(-17, -4, 10), neck=(-6, 0, -8), head=(-14, 5, -10), SR=(0, -8, 0), SL=(0, 8, 0), G=(0.03, 0.44, 1.50),
                  FR=(0.25, -0.34, 0.20), PR=(-48,), YR=(-14,), FL=(-0.23, 0.42, 0.115), YL=(12,), ER=(0.9, 0.0, -0.3), EL=(-0.9, 0.0, -0.3))
IN_LEFT = (-0.34, 1.72)
# And the wide one: on his knee, holding on to the sword that stands in the ground.
KNEELS_ON_IT = dict(root=(-0.03, 0.24, -0.50), hips=(-18, -2, 16), spine=(-13, -2, 8), chest=(-15, -3, 10), neck=(-10, 0, -8), head=(-24, 4, -12), SR=(0, -8, 0), SL=(0, 8, 0), G=(0.02, 0.36, 1.52),
                    FR=(0.24, -0.26, 0.20), PR=(-58,), YR=(-16,), FL=(-0.27, 0.46, 0.115), YL=(14,), ER=(0.9, 0.0, -0.3), EL=(-0.9, 0.0, -0.3), cloth=(2,))
IN_WIDE = (-0.36, 1.74)
# Where the second one does: it has gone over him and lies behind him on his right; he leans away from it and is held by it.
SPENT_RIGHT = dict(root=(0.02, -0.14, -0.26), hips=(-8, 7, -52), spine=(-8, 4, -18), chest=(-12, 8, -34), neck=(-2, 0, 26), head=(-6, -6, 44), SR=(0, 10, 0), G=(0.33, 0.16, 1.02),
                   FR=(0.33, -0.44, 0.115), YR=(-66,), FL=(-0.21, 0.10, 0.115), YL=(-8,), ER=(0.8, -0.5, -0.3), EL=(-0.3, 0.8, -0.5))


def goes_round():
    """What leads the sword round before him from behind his right side: he leans against it, coils, and it moves, comes, and is
    before him."""
    leans = pose(root=(-0.02, -0.06, -0.29), hips=(-22, 6, -48), spine=(-16, 4, -18), chest=(-18, 8, -34), neck=(2, 0, 28), head=(12, -4, 48), SR=(0, 16, 0), G=(0.36, 0.10, 1.00),
                 FR=(0.33, -0.42, 0.13), PR=(-12,), YR=(-58,), FL=(-0.23, 0.22, 0.115), YL=(-4,), ER=(0.7, -0.6, -0.3), EL=(-0.2, 0.9, -0.4))
    coils = pose(leans, root=(0.04, -0.14, -0.33), hips=(-18, 8, -66), spine=(-13, 5, -22), chest=(-14, 10, -42), neck=(0, 0, 34), head=(8, -5, 60), G=(0.36, 0.05, 1.03), FR=(0.34, -0.42, 0.115), PR=(0,), YR=(-70,), YL=(-10,))
    moves = pose(leans, root=(0.0, 0.0, -0.30), hips=(-14, 4, -40), spine=(-10, 3, -20), chest=(-12, 6, -42), head=(8, -3, 46), G=(0.37, 0.14, 1.08), FR=(0.32, -0.42, 0.16), PR=(-24,), YR=(-48,), FL=(-0.25, 0.40, 0.115))
    comes = pose(root=(0.02, 0.10, -0.28), hips=(-12, 0, -4), spine=(-9, 0, -4), chest=(-12, 0, -16), neck=(0, 0, 8), head=(6, 0, 14), G=(0.24, 0.42, 1.14), FR=(0.28, -0.38, 0.17), PR=(-28,), YR=(-34,),
                 FL=(-0.26, 0.46, 0.115), ER=(0.9, 0.0, -0.3), EL=(-0.8, 0.3, -0.5))
    lands = pose(root=(0.0, 0.17, -0.27), hips=(-11, 0, 26), spine=(-9, 0, 8), chest=(-12, 0, 8), neck=(2, 0, -8), head=(8, 0, -14), G=(0.03, 0.54, 1.16), FR=(0.25, -0.40, 0.23), PR=(-44,), YR=(-14,),
                 FL=(-0.26, 0.48, 0.115), ER=(0.9, 0.0, -0.4), EL=(-0.9, 0.0, -0.4))
    return leans, coils, moves, comes, lands


def attack(kneels=False):
    """Wide, from his right to his left, out of the hold he stands in: his left hand comes to the hilt, he bends to the ground and
    goes against the sword until it moves; it comes round before him at the height of a chest, 0.55 s in, and goes on to his
    left, turns him after it and falls into the ground there, and he hangs on it, bent over the foot he has caught himself on.
    kneels: out of the wide blow, which has left him on his knee and the sword in the ground: he climbs up it first."""
    _, coils, moves, comes, lands = goes_round()
    grabs = pose(root=(0.03, -0.09, -0.20), hips=(-13, 4, -42), spine=(-12, 3, -16), chest=(-15, 6, -30), neck=(0, 0, 22), head=(4, 0, 40), SR=(0, 12, 0), G=(0.34, 0.10, 1.00),
                 FR=(0.28, -0.24, 0.115), YR=(-52,), FL=(-0.22, 0.14, 0.115), ER=(0.7, -0.6, -0.3), EL=(-0.4, 0.7, -0.5))
    coils = pose(coils, FL=(-0.22, 0.20, 0.115))
    past = pose(root=(-0.05, 0.20, -0.25), hips=(-6, -8, 56), spine=(-4, -5, 18), chest=(-6, -9, 32), neck=(2, 0, -20), head=(6, 4, -36), SR=(0, 12, 0), SL=(0, -10, 0), G=(-0.10, 0.54, 1.18), FR=(0.24, -0.34, 0.25), PR=(-48,), YR=(4,),
                FL=(-0.26, 0.46, 0.115), YL=(18,), ER=(0.8, 0.3, -0.4), EL=(-0.9, -0.1, -0.4), cloth=(8,))
    # It has fallen, he has not stopped.
    falls = pose(SPENT_SIDE, root=(-0.15, 0.14, -0.44), hips=(-20, -11, 72), chest=(-19, -13, 48), head=(-2, 8, -44), cloth=(5,))
    spent = pose(SPENT_SIDE)
    sinks = pose(SPENT_SIDE, **SINKS_SIDE)
    pulls = pose(root=(-0.03, 0.02, -0.24), hips=(-12, -2, 26), spine=(-9, -1, 9), chest=(-13, -2, 16), neck=(0, 0, -8), head=(2, 0, -12), G=(0.00, 0.44, 1.02), FR=(0.25, -0.22, 0.13), PR=(-14,), YR=(-14,),
                 FL=(-0.24, 0.34, 0.115), YL=(12,), ER=(0.8, 0.0, -0.6), EL=(-0.8, 0.0, -0.6))
    back = pose(two=(0.3,), root=(0.01, 0.03, -0.18), hips=(-11, 3, -10), spine=(-9, 2, -4), chest=(-13, 4, -14), head=(2, -3, 4), SR=(0, 12, 0), G=(0.30, 0.26, 0.99), FR=(0.24, -0.18, 0.13), PR=(-14,), YR=(-18,), FL=(-0.22, 0.26, 0.115))
    begins, sword, stuck = [(0.0, guard()), (0.14, grabs)], [(0.0, *LIES), (0.14, -160, -60, -80)], []
    if kneels:
        climbs = pose(root=(-0.03, 0.06, -0.30), hips=(-16, -3, -4), spine=(-12, -2, 0), chest=(-13, -4, -4), neck=(0, 0, 4), head=(2, 3, 6), SR=(0, 4, 0), G=(0.05, 0.50, 1.24), FR=(0.25, -0.26, 0.15), PR=(-24,), YR=(-28,),
                      FL=(-0.24, 0.34, 0.115), YL=(10,), ER=(0.9, -0.2, -0.4), EL=(-0.9, 0.0, -0.4))
        begins = [(0.0, pose(KNEELS_ON_IT)), (0.12, climbs), (0.22, pose(grabs, root=(0.01, -0.07, -0.24)))]
        sword, stuck = [(0.0, 14, -44, 90), (0.09, 12, -50, 60), (0.17, -56, -60, -20), (0.25, -136, -60, -60)], [(0.0, 0.12, IN_WIDE)]
    f = through(begins + [(0.33, coils), (0.42, pose(coils, root=(0.04, -0.14, -0.36))), (0.475, moves), (0.520, comes), (0.550, lands), (0.605, past), (0.70, falls), (0.84, spent), (1.00, sinks), (1.26, pulls), (1.56, back), (2.00, guard())])
    f = strains(layered(f, **WHIP), [(0.16, 0.45, 1.2), (0.76, 1.25, 0.8)])
    return 2.00, swung(f, sword + [(0.34, -172, -60, -20), (0.42, -176, -60, 0), (0.455, -168, -36, 0), (0.492, -126, -8, 0), (0.522, -66, 2, 0), (0.550, 0, 0, 0), (0.590, 74, -4, 0), (0.635, 116, -20, 0), (0.685, 124, -60, 0),
                                   (0.84, 110, -60, 0), (1.04, 108, -60, 0), (1.26, 44, -60, -30), (1.56, -78, -60, -70), (2.00, *LIES)], stuck + [(0.70, 1.10, in_side())])


def attack_down():
    """From where it lies behind him: his left hand comes to the hilt, he throws himself forward against the weight like a horse
    into its collar, heaves it up with his back and his legs until it hangs down behind him and pulls him over backwards, up on
    his toes; then all of it comes over his head and he falls after it into the ground before him. It lands 0.55 s in.
    No blow of the combo: a dead star makes it of them (star_toll.gd, blade_slab)."""
    grabs = pose(root=(0.03, -0.09, -0.20), hips=(-13, 4, -42), spine=(-12, 3, -16), chest=(-15, 6, -30), neck=(0, 0, 22), head=(4, 0, 40), SR=(0, 12, 0), G=(0.34, 0.10, 1.00),
                 FR=(0.28, -0.24, 0.115), YR=(-52,), FL=(-0.22, 0.14, 0.115), ER=(0.7, -0.6, -0.3), EL=(-0.4, 0.7, -0.5))
    leans = pose(grabs, root=(-0.01, 0.10, -0.27), hips=(-24, 2, -32), spine=(-16, 1, -14), chest=(-19, 2, -30), neck=(4, 0, 18), head=(14, 0, 34), G=(0.35, 0.06, 1.10), FR=(0.28, -0.32, 0.13), PR=(-16,), FL=(-0.22, 0.26, 0.115))
    heaves = pose(root=(0.04, -0.13, -0.12), hips=(4, 3, -40), spine=(6, 2, -14), chest=(10, 4, -26), neck=(3, 0, 20), head=(2, -3, 36), SR=(0, -14, 0), SL=(0, 8, 0), G=(0.22, 0.18, 1.52),
                  FR=(0.30, -0.34, 0.115), YR=(-58,), FL=(-0.20, 0.16, 0.115), ER=(0.9, 0.0, 0.1), EL=(-0.6, 0.7, -0.2))
    hangs = pose(root=(0.05, -0.20, 0.035), hips=(17, 4, -28), spine=(16, 3, -10), chest=(24, 5, -18), neck=(4, 0, 14), head=(-10, -3, 24), SR=(0, -20, 0), SL=(0, 18, 0), G=(0.12, 0.12, 1.82),
                 FR=(0.30, -0.36, 0.15), PR=(-20,), YR=(-56,), FL=(-0.20, 0.26, 0.34), PL=(-30,), ER=(0.9, 0.4, 0.1), EL=(-0.7, 0.7, 0.0), cloth=(2,))
    over = pose(root=(0.0, 0.10, 0.0), hips=(-4, 0, -4), spine=(-4, 0, -2), chest=(-2, 0, -4), neck=(0, 0, 2), head=(0, 0, 6), SR=(0, -14, 0), SL=(0, 14, 0), G=(0.06, 0.38, 1.74),
                FR=(0.27, -0.34, 0.18), PR=(-34,), YR=(-36,), FL=(-0.22, 0.46, 0.16), ER=(0.9, 0.2, -0.2), EL=(-0.9, 0.2, -0.2))
    lands = pose(root=(-0.01, 0.22, -0.31), hips=(-26, 0, 10), spine=(-19, 0, 4), chest=(-24, -1, 6), neck=(4, 0, -4), head=(12, 0, -8), G=(0.03, 0.52, 1.16),
                 FR=(0.25, -0.38, 0.21), PR=(-42,), YR=(-18,), FL=(-0.23, 0.44, 0.115), ER=(0.9, 0.0, -0.4), EL=(-0.9, 0.0, -0.4))
    # The blade has stopped, he has not.
    falls = pose(SPENT_LEFT, root=(-0.02, 0.26, -0.42), hips=(-30, -1, 18), spine=(-21, -1, 7), chest=(-25, -2, 10), head=(-28, 2, -8), G=(0.03, 0.42, 1.56), FR=(0.25, -0.36, 0.24), PR=(-54,), cloth=(6,))
    spent = pose(SPENT_LEFT)
    sinks = pose(SPENT_LEFT, root=(-0.02, 0.17, -0.37), chest=(-20, -4, 10), head=(-22, 5, -10))
    back = pose(two=(0.3,), root=(0.01, 0.05, -0.18), hips=(-12, 3, -8), spine=(-10, 2, -4), chest=(-14, 4, -14), head=(2, -3, 0), SR=(0, 12, 0), G=(0.30, 0.26, 0.99), FR=(0.24, -0.18, 0.13), PR=(-14,), YR=(-18,), FL=(-0.22, 0.26, 0.115))
    f = through([(0.0, guard()), (0.13, grabs), (0.27, leans), (0.38, heaves), (0.475, hangs), (0.520, over), (0.550, lands), (0.60, falls), (0.74, spent), (0.92, sinks), (1.42, back), (1.90, guard())])
    f = strains(layered(f, **WHIP), [(0.18, 0.50, 1.0), (0.70, 1.2, 0.7)])
    return 1.90, swung(f, [(0.0, *LIES), (0.13, -158, -60, -90), (0.27, -162, -60, -90), (0.38, -160, -52, -90), (0.475, -166, -40, -90), (0.520, -166, 70, -90), (0.550, -166, 178, -90), (0.580, -166, 218, -90),
                           (1.02, -166, 222, -90), (1.42, -250, 240, 0), (1.90, LIES[0] - 180, 240, LIES[2] + 180)], [(0.575, 1.05, IN_LEFT)])


def attack_back():
    """The sword is in the ground on his left and does not want to come: he throws himself back against it, it breaks loose, he
    gets under it and tears it up across him, and it goes over him and takes him along backwards. It lands 0.55 s in."""
    left = pose(SPENT_SIDE, **SINKS_SIDE)
    pulls = pose(root=(0.01, -0.06, -0.31), hips=(-6, 2, 44), spine=(-3, 2, 14), chest=(-3, 3, 24), neck=(4, 0, -16), head=(12, -2, -32), SR=(0, 6, 0), SL=(0, -8, 0), G=(-0.08, 0.52, 1.15),
                 FR=(0.27, -0.30, 0.115), YR=(-18,), FL=(-0.26, 0.36, 0.115), PL=(10,), YL=(22,), ER=(0.7, 0.3, -0.6), EL=(-0.9, -0.2, -0.4))
    loose = pose(pulls, root=(-0.07, -0.13, -0.30), hips=(-10, -6, 52), spine=(-7, -4, 18), chest=(-8, -8, 36), neck=(3, 0, -26), head=(10, 4, -46), G=(-0.16, 0.44, 1.03), FL=(-0.27, 0.26, 0.115), YL=(26,), PL=(0,),
                 ER=(0.6, 0.6, -0.5), EL=(-0.8, -0.4, -0.3))
    coils = pose(loose, root=(-0.12, -0.08, -0.36), hips=(-14, -8, 62), spine=(-10, -5, 22), chest=(-14, -10, 46), head=(8, 5, -56), G=(-0.24, 0.36, 1.00), FR=(0.24, -0.26, 0.13), PR=(-14,), YR=(-8,))
    comes = pose(root=(-0.02, 0.06, -0.24), hips=(-12, -2, 16), spine=(-8, -1, 6), chest=(-12, -2, 22), neck=(2, 0, -12), head=(8, 0, -22), G=(-0.12, 0.46, 1.06), FR=(0.25, -0.28, 0.13), PR=(-16,), YR=(-22,),
                 FL=(-0.24, 0.32, 0.115), YL=(10,), ER=(0.8, 0.3, -0.4), EL=(-0.9, -0.2, -0.4))
    lands = pose(root=(0.03, 0.08, -0.12), hips=(-2, 1, -14), spine=(0, 1, -6), chest=(0, 2, -8), neck=(0, 0, 8), head=(4, 0, 14), G=(0.06, 0.53, 1.28), FR=(0.28, -0.28, 0.115), YR=(-38,),
                 FL=(-0.21, 0.32, 0.13), PL=(-8,), ER=(0.9, 0.0, -0.4), EL=(-0.9, 0.0, -0.4))
    flies = pose(root=(0.07, -0.06, 0.0), hips=(12, 6, -44), spine=(12, 4, -16), chest=(18, 7, -30), neck=(0, 0, 24), head=(-4, -4, 42), SR=(0, -16, 0), SL=(0, 10, 0), G=(0.26, 0.26, 1.70),
                 FR=(0.31, -0.32, 0.115), YR=(-56,), FL=(-0.20, 0.32, 0.30), PL=(-30,), ER=(0.9, 0.0, 0.0), EL=(-0.6, 0.7, -0.2), cloth=(4,))
    # Over his shoulder and down behind him: he reels back a step.
    reels = pose(flies, root=(0.09, -0.24, -0.10), hips=(16, 9, -56), spine=(12, 6, -20), chest=(16, 11, -38), head=(-8, -6, 50), G=(0.33, 0.10, 1.46), FR=(0.35, -0.48, 0.14), YR=(-66,), FL=(-0.20, 0.18, 0.24), PL=(-22,))
    spent = pose(SPENT_RIGHT)
    back = pose(two=(0.3,), root=(0.02, -0.03, -0.16), hips=(-8, 3, -28), spine=(-7, 2, -8), chest=(-10, 4, -16), head=(0, -3, 24), SR=(0, 12, 0), G=(0.33, 0.14, 0.98), FR=(0.28, -0.24, 0.115), YR=(-42,), FL=(-0.21, 0.13, 0.115))
    f = through([(0.0, left), (0.15, pulls), (0.27, loose), (0.42, coils), (0.505, comes), (0.550, lands), (0.61, flies), (0.71, reels), (0.84, spent), (0.98, pose(SPENT_RIGHT, root=(0.02, -0.14, -0.29))), (1.30, back), (1.65, guard())])
    f = strains(layered(f, **WHIP), [(0.0, 0.48, 1.1), (0.78, 1.2, 0.7)])
    return 1.65, swung(f, [(0.0, 108, -60, 0), (0.17, 104, -60, 90), (0.27, 108, -60, 160), (0.42, 120, -60, 180), (0.465, 114, -34, 180), (0.505, 66, -16, 180), (0.550, 0, 6, 180), (0.585, -62, 32, 180), (0.65, -122, 50, 180),
                           (0.73, -150, 28, 150), (0.80, -160, -50, 100), (1.0, -162, -60, 90), (1.30, -160, -60, 0), (1.65, *LIES)], [(0.0, 0.20, in_side())])


def attack_wide():
    """The finisher: the sword lies behind him and he goes against it with all he has, bent to the ground, until it moves; and
    then nothing stops it: it goes round before him, on round his back, spins him once about himself and throws him down on his
    knee, and into the ground beside him. It is before him 0.75 s in."""
    begins = pose(SPENT_RIGHT, root=(0.02, -0.14, -0.29))
    leans, coils, moves, comes, lands = goes_round()
    # From here on the sword has him: his arms are drawn out after it, the left foot is what he turns on, the right one flies.
    out = dict(spine=(2, -4, 12), chest=(4, -8, 22), neck=(2, 0, -16), head=(6, 3, -30), SR=(0, 12, 0), SL=(0, -10, 0), G=(-0.06, 0.55, 1.22), ER=(0.8, 0.3, -0.4), EL=(-0.9, -0.1, -0.4), cloth=(12,))
    past = pose(out, root=(-0.06, 0.24, -0.22), hips=(-2, -10, 78), **feet(70, (-0.10, 0.36), (0.26, -0.20), (-0.14, 0.08), (0.26, 0.115), (-36, 0)))
    behind = pose(out, root=(-0.10, 0.28, -0.14), hips=(8, -10, 172), **feet(160, (-0.12, 0.34), (0.32, -0.10), (-0.12, 0.05), (0.32, 0.12), (-28, -4)))
    round_ = pose(out, root=(-0.06, 0.30, -0.13), hips=(6, -10, 268), **feet(262, (-0.10, 0.32), (0.30, 0.02), (-0.14, 0.02), (0.26, 0.14), (-14, -10)))
    # Down: it goes into the ground, and he after it on his knee.
    down = pose(root=(-0.04, 0.26, -0.38), hips=(-20, -4, 366), spine=(-14, -2, 10), chest=(-18, -4, 14), neck=(-2, 0, -12), head=(-4, 3, -20), SR=(0, -8, 0), SL=(0, 8, 0), G=(0.02, 0.44, 1.42),
                FR=(0.24, -0.20, 0.19), PR=(-50,), YR=(344,), FL=(-0.27, 0.46, 0.115), YL=(374,), ER=(0.9, 0.0, -0.3), EL=(-0.9, 0.0, -0.3), cloth=(8,))
    kneels = pose(KNEELS_ON_IT, hips=(-18, -2, 376), YR=(344,), YL=(374,))
    pants = pose(kneels, root=(-0.03, 0.22, -0.46), spine=(-10, -2, 8), chest=(-10, -3, 10), head=(-14, 4, -12))
    sags = pose(kneels, root=(-0.03, 0.23, -0.51), head=(-27, 3, -10))
    rises = pose(two=(0.3,), root=(0.01, 0.08, -0.22), hips=(-15, 3, 356), spine=(-12, 2, -2), chest=(-17, 4, -10), head=(0, -3, 0), SR=(0, 12, 0), G=(0.30, 0.26, 0.99), FR=(0.24, -0.18, 0.13), PR=(-16,), YR=(340,), FL=(-0.24, 0.32, 0.115), YL=(370,))
    stands = guard(hips=(-3, 3, 348), YR=(336,), YL=(368,))
    f = through([(0.0, begins), (0.20, leans), (0.42, coils), (0.56, pose(coils, root=(0.04, -0.14, -0.36))), (0.655, moves), (0.712, comes), (0.750, lands), (0.805, past), (0.895, behind), (0.985, round_), (1.075, down), (1.15, kneels),
                 (1.32, pants), (1.48, sags), (1.84, rises), (2.30, stands)])
    f = strains(layered(f, **WHIP), [(0.0, 0.62, 1.3), (1.16, 1.75, 1.0)])
    return 2.30, swung(f, [(0.0, -162, -60, 60), (0.20, -160, -60, 40), (0.42, -172, -60, 20), (0.56, -176, -60, 0), (0.62, -170, -38, 0), (0.672, -132, -10, 0), (0.712, -66, 0, 0), (0.750, 0, -2, 0), (0.805, 98, 2, 0),
                           (0.895, 206, 8, 0), (0.985, 304, 14, 20), (1.045, 352, 0, 60), (1.085, 372, -40, 80), (1.54, 374, -44, 90), (1.84, 290, -60, 0), (2.30, LIES[0] + 360, *LIES[1:])], [(1.08, 1.60, IN_WIDE)])


def chain():
    """His left hand throws the chain out, 0.12 s in, and hauls it back."""
    side = dict(two=(0,), SR=(0, 12, -5), ER=GUARD["ER"])
    cocks = pose(side, root=(0.0, -0.03, -0.07), hips=(0, 0, 14), spine=(0, 0, 6), chest=(2, 0, 14), neck=(0, 0, -10), head=(0, 0, -20), SL=(0, 8, 0), LG=(-0.40, 0.02, 1.44), LB=(-0.10, 0.60, 0.79),
                 LE=(0.2, 0.75, -0.6), GL=(0.8,), EL=(-0.9, -0.3, -0.2))
    out = pose(side, root=(0.0, 0.10, -0.12), hips=(-6, 0, -18), spine=(-5, 0, -8), chest=(-8, 0, -20), neck=(2, 0, 14), head=(4, 0, 26), SL=(0, 6, 0), LG=(-0.16, 0.62, 1.40), LB=(0.05, 0.99, 0.10),
               LE=(0.0, 0.10, -0.99), GL=(0.15,), EL=(-0.9, 0.0, -0.4), FL=(-0.21, 0.32, 0.115), FR=(0.24, -0.24, 0.13), PR=(-14,))
    grips = pose(out, GL=(1,), LG=(-0.17, 0.59, 1.38))
    hauls = pose(side, root=(0.0, -0.05, -0.15), hips=(-2, 0, 16), spine=(2, 0, 8), chest=(3, 0, 18), neck=(0, 0, -12), head=(2, 0, -26), LG=(-0.42, 0.08, 1.12), LB=(-0.05, 0.95, 0.30),
                 LE=(0.1, 0.3, -0.95), GL=(1,), EL=(-0.7, -0.7, 0.0), FL=(-0.21, 0.24, 0.115), FR=(0.26, -0.22, 0.115))
    return 0.90, towed(through([(0.0, guard()), (0.05, cocks), (0.12, out), (0.17, grips), (0.32, hauls), (0.50, hauls), (0.90, guard())]), left=False)


def attack_heavy():
    """The sword goes all the way up, he hangs under it for a moment, and it comes down with him into the ground, 0.50 s in."""
    coil = pose(root=(0.0, -0.05, -0.14), hips=(-8, 0, -20), spine=(-8, 0, -8), chest=(-10, 0, -14), head=(10, 0, 24), G=(0.21, 0.27, 1.26), B=(0.30, 0.10, 0.95), E=(0.10, 0.95, -0.13),
                ER=(0.8, -0.5, -0.2), EL=(-0.7, 0.1, -0.6))
    high = pose(root=(0.0, -0.04, 0.0), hips=(6, 0, -6), spine=(7, 0, -2), chest=(13, 0, -4), neck=(4, 0, 2), head=(-6, 0, 6), SR=(0, -14, 0), SL=(0, 14, 0), G=(0.05, 0.20, 1.86),
                B=(0.12, -0.72, 0.68), E=(0.0, 0.68, 0.72), FR=(0.24, -0.20, 0.15), PR=(-18,), FL=(-0.21, 0.16, 0.115), ER=(0.8, 0.5, 0.0), EL=(-0.8, 0.5, 0.0), cloth=(1,))
    over = pose(root=(0.0, 0.06, -0.10), hips=(-8, 0, 0), spine=(-8, 0, 0), chest=(-12, 0, 0), head=(8, 0, 0), G=(0.03, 0.46, 1.56), B=(0.03, 0.62, 0.78), E=(0.0, 0.78, -0.62),
                FR=(0.24, -0.28, 0.17), PR=(-28,), FL=(-0.21, 0.32, 0.115), ER=(0.9, 0.1, -0.3), EL=(-0.9, 0.1, -0.3))
    lands = pose(root=(0.0, 0.14, -0.32), hips=(-22, 0, 4), spine=(-14, 0, 2), chest=(-18, 0, 4), neck=(10, 0, -2), head=(22, 0, -4), G=(0.02, 0.43, 1.60), B=(0.02, 0.93, 0.35),
                 E=(0.0, 0.35, -0.93), FR=(0.24, -0.38, 0.21), PR=(-42,), YR=(-12,), FL=(-0.22, 0.42, 0.115), ER=(0.9, 0.0, -0.3), EL=(-0.9, 0.0, -0.3), cloth=(5,))
    sits = pose(lands, root=(0.0, 0.13, -0.34), head=(18, 0, -4))
    pulls = pose(root=(0.0, 0.03, -0.14), hips=(-8, 0, -4), spine=(-7, 0, 0), chest=(-10, 0, 0), head=(6, 0, 2), G=(0.09, 0.36, 1.08), B=(0.18, 0.84, -0.50), FR=(0.24, -0.20, 0.14), PR=(-12,),
                 FL=(-0.21, 0.24, 0.115))
    return 1.60, through([(0.0, guard()), (0.12, coil), (0.31, high), (0.38, high), (0.45, over), (0.50, lands), (0.56, sits), (0.92, sits), (1.26, pulls), (1.60, guard())])


def dash():
    low = dict(TAIL, root=(0, 0.10, -0.29), hips=(-26, 0, -10), spine=(-12, 0, -4), chest=(-12, 0, -10), neck=(12, 0, 8), head=(24, 0, 14), FR=(0.17, -0.58, 0.21), PR=(-54,), YR=(-6,),
               FL=(-0.18, 0.42, 0.115), PL=(4,), YL=(4,), G=(0.250, 0.060, 1.060), B=(0.34, -0.93, 0.02), cloth=(2,))
    return 0.48, through([(0.0, pose(TAIL, root=(0, 0, -0.18), hips=(-12, 0, -8), chest=(-10, 0, -8), head=(12, 0, 14))), (0.08, pose(low)), (0.48, pose(low, root=(0, 0.10, -0.27)))])


def slide():
    low = dict(TAIL, root=(0.0, -0.16, -0.56), hips=(22, 0, -14), spine=(-4, 0, -4), chest=(-12, 0, -8), neck=(-4, 0, 8), head=(-2, 0, 12), FR=(0.22, 0.16, 0.14), PR=(-10,), YR=(-30,),
               KR=(0.9, 0.7, 0.8), FL=(-0.18, 0.60, 0.13), PL=(28,), YL=(4,), KL=(-0.3, 0.6, 1), G=(0.300, 0.130, 1.120), B=(0.62, -0.76, 0.18), cloth=(0,))
    return 0.9, through([(0.0, pose(low)), (0.45, pose(low, chest=(-10, 0, -10)))], 0.9)


def hurt():
    back = dict(root=(0.02, -0.06, -0.08), hips=(4, 3, -16), spine=(6, 3, -4), chest=(9, 5, -13), neck=(4, 0, 6), head=(10, 4, 10), FL=(-0.22, 0.10, 0.115), cloth=(2,))
    f = through([(0.0, pose(GUARD)), (0.06, pose(GUARD, **back)), (0.15, pose(GUARD, **back)), (0.34, pose(GUARD))])
    return 0.34, towed(f)


def stunned():
    period = 1.9
    hang = dict(root=(0, 0.0, -0.12), hips=(-6, 0, -6), spine=(-9, 0, 0), chest=(-15, 0, 0), neck=(-12, 0, 0), head=(-18, 0, 0), G=(0.27, 0.26, 0.99), B=(0.22, 0.42, -0.88), E=(0.2, 0.85, 0.45),
                two=(0,), LG=(-0.47, 0.22, 0.95), LB=(0.3, 0.9, -0.2), LE=(-0.1, -0.2, -1), GL=(0.2,))
    round_ = lambda t: 2 * math.pi * t / period
    f = through([(0.0, pose(hang)), (0.95, pose(hang))], period)
    return period, also(f, root=lambda t: (0.045 * math.sin(round_(t)), 0.03 * math.cos(round_(t)), 0), hips=wave(period, (0, 5, 0)),
                        chest=lambda t: (4 * math.cos(round_(t)), 6 * math.sin(round_(t) - 0.5), 0),
                        head=lambda t: (7 * math.cos(round_(t) - 0.8), 12 * math.sin(round_(t) - 1.0), 0), G=wave(period, (0.02, 0.03, 0), 0.2))


SLUMPS = dict(KNEELS, **PLANTED)
SLUMPS.update(root=(0, 0.03, -0.50), spine=(-11, 0, 0), chest=(-13, 0, 3), neck=(-16, 0, 0), head=(-26, 6, 4), G=(0.05, 0.83, 0.80), B=(-0.02, 0.81, -0.58))


# What is left upright of him by the time he is dust (toll_bloom.gd): he sinks together in front of the blade.
HEAP = dict(SLUMPS, root=(0, 0.02, -0.66), hips=(-20, 0, 0), spine=(-24, 0, 2), chest=(-26, 0, 5), neck=(-14, 0, 0), head=(-6, 8, 8))


def death():
    """His knees give; he drives the blade into the ground and hangs on it, and as he falls to dust he sinks together."""
    reel = guard(root=(0, -0.10, -0.11), hips=(8, 0, -4), spine=(8, 0, 0), chest=(12, 2, -4), neck=(6, 0, 0), head=(16, 0, 0), FR=(0.24, -0.25, 0.115))
    raised = pose(KNEELS, root=(0, -0.05, -0.32), held=(0,), G=(0.08, 0.70, 1.10), B=(0.04, 0.70, -0.71), E=(0.10, 0.71, 0.70), ER=(0.88, -0.25, -0.40), EL=(-0.88, -0.25, -0.40), chest=(-2, 0, 0), head=(0, 0, 0))
    down = pose(KNEELS, PLANTED)
    return 2.7, through([(0.0, guard()), (0.16, reel), (0.36, reel), (0.74, raised), (0.88, down), (1.20, down), (1.60, pose(SLUMPS)), (2.7, pose(HEAP))])


def revive():
    wakes = pose(KNEELS, PLANTED, head=(12, 0, 0), chest=(-6, 0, 0))
    up = pose(root=(0, -0.02, -0.15), G=(0.12, 0.38, 1.18), B=(0.26, 0.60, -0.75))
    return 1.5, through([(0.0, pose(HEAP)), (0.15, pose(HEAP)), (0.58, wakes), (0.76, wakes), (1.10, up), (1.5, guard())])


def appear():
    """He comes down on one knee with the sword on his back, rises, and takes it."""
    drop = pose(RESTS, root=(0, 0, 0.30), hips=(-6, 0, 0), chest=(4, 0, 0), FR=(0.2, -0.2, 0.55), FL=(-0.2, 0.15, 0.62), PR=(-30,), PL=(-20,), hang=(0.6,), LG=(-0.55, 0.05, 1.20),
                G=(0.55, 0.05, 1.20), cloth=(14,))
    hit = pose(KNEELS, carry=(1,), two=(0,), hang=(0,), G=(0.22, 0.42, 0.98), B=(-0.5, 0.8, 0), E=(0.2, 0.2, -0.9), GR=(0.3,), LG=(-0.38, -0.10, 1.02), LB=(0, 0.9, 0.2), LE=(-0.4, 0.2, -0.9), GL=(0.4,))
    looks = pose(hit, chest=(-4, 0, 0), neck=(4, 0, 0), head=(14, 0, 0))
    return 2.45, through([(0.0, drop), (0.20, hit), (0.66, hit), (0.84, looks), (0.96, looks)] + drawing(1.25))


WEARY = dict(root=(0, 0, -0.10), hips=(-8, 0, -8), spine=(-10, 0, 0), chest=(-14, 0, 0), neck=(-2, 0, 2), head=(6, 0, 6), two=(0,), SR=(0, 16, -5), ER=(0.60, -0.80, 0.0), LG=(-0.12, 0.215, 1.16), LB=(0.75, 0.35, 0.5), LE=(0.4, 0.2, -0.85), EL=(-0.9, -0.2, -0.2), GL=(0.1,))


def weak_idle():
    f = through([(0.0, pose(WEARY)), (0.9, pose(WEARY, root=(0.01, 0, -0.12)))], 1.8)
    return 1.8, towed(also(f, chest=wave(1.8, (4, 0, 0)), head=wave(1.8, (-3, 0, 0), 0.1), SR=wave(1.8, (0, -3, 0)), SL=wave(1.8, (0, 3, 0))), left=False)


def weak_walk():
    period, f = gait(1.20, {**WEARY, "hips": (-8, 0, 0)}, step_cycle(1.20, 0.66, 0.26, -0.29, 0.04, 0.17), 1.1, 0.018, 0.0)
    return period, towed(f, 18, 11, False)


def weak_run():
    return run(worn=True)


CLIPS = {"idle": idle, "stance": stance, "draw": draw, "walk": walk, "run": run, "crouch": crouch, "crouch_walk": crouch_walk, "jump": jump, "air_jump": air_jump, "fall": fall, "land": land,
         "dash": dash, "slide": slide, "attack": attack, "attack_up": lambda: attack(True), "attack_down": attack_down, "attack_back": attack_back, "attack_wide": attack_wide, "chain": chain, "attack_heavy": attack_heavy, "hurt": hurt, "stunned": stunned, "death": death, "revive": revive, "appear": appear,
         "weak_idle": weak_idle, "weak_walk": weak_walk, "weak_run": weak_run}


# ---------------------------------------------------------------- onto the skeleton

def learn(skeleton):
    """Where the joints are at rest and how the sword lies in the fist."""
    for b in skeleton.data.bones:
        J[b.name], J[b.name + ">"] = b.head_local.copy(), b.tail_local.copy()
    # A glb keeps no ends of the last bones: the hem goes on the way the chain above it goes, down to where the robe ends.
    for name in ROBE:
        knee, low = J[name + "_1"], J[name + "_2"]
        J[name + "_2>"] = Vector((low.x + (low.x - knee.x) * 0.6, low.y + (low.y - knee.y) * 0.6, low.z - 0.26))
    sword = skeleton.data.bones["sword"]
    GRIP["at"] = sword.head_local.copy()
    GRIP["blade"] = (sword.tail_local - sword.head_local).normalized()
    along = J["hand.R"] - J["forearm.R"]
    GRIP["edge"] = (along - GRIP["blade"] * along.dot(GRIP["blade"])).normalized()
    for side in (".R", ".L"):
        close_hand(side)


def told(name, poses, plan):
    """Says where a wrist is bent more than a living one can be, and where a fist does not reach the handle."""
    for side in (".R", ".L"):
        rows = np.array([hold["wrist" + side] if carried(p)[3][side][2] > 0.9 and p["hang"][0] < 0.1 else (0, 0, 0, 0) for p, hold in zip(poses, plan)])
        most = np.abs(rows).max(0)
        if most[0] > 65 or most[1] > 38 or most[2] > 95 or most[3] > 0.012:
            print("[toll] %s%s: wrist %.0f over at %.2f, %.0f aside at %.2f, %.0f round at %.2f; short by %.0f mm" % (
                name, side, *(x for k in range(3) for x in (most[k], np.abs(rows[:, k]).argmax() / FPS)), most[3] * 1000))


def author(skeleton, only=None):
    bpy.context.scene.render.fps = FPS
    learn(skeleton)
    learn_body(skeleton)
    bones = skeleton.pose.bones
    for b in bones:
        b.rotation_mode = "QUATERNION"
    rests = {b.name: b.bone.matrix_local.to_quaternion() for b in bones}
    data = skeleton.animation_data_create()
    for name, make in CLIPS.items():
        if only and name not in only:
            continue
        length, f = make()
        steps = round(length * FPS)
        rows = {b.name: [] for b in bones}
        places = {"root": [], "sword": []}
        poses = [f(length * i / steps) for i in range(steps + 1)]
        comes_round = all(np.allclose(poses[0][k], poses[-1][k], atol=1e-6) for k in poses[0])
        poses = aside(poses, comes_round)
        plan = holds(poses, comes_round)
        told(name, poses, plan)
        for p, hold in zip(poses, plan):
            turns = solve(p, hold)
            turns["root"] = Quaternion((0, 0, 1), math.radians(float(p["yaw"][0])))
            # The sword is a child of the right hand, wherever it is.
            at, way = turns["sword"]
            hand, there = Quaternion(), J["hips"] + Vector(p["root"])
            for a, b in (("hips", "spine"), ("spine", "chest"), ("chest", "shoulder.R"), ("shoulder.R", "upper_arm.R"), ("upper_arm.R", "forearm.R"), ("forearm.R", "hand.R")):
                hand = hand @ turns[a]
                there = there + hand @ (J[b] - J[a])
            hand = hand @ turns["hand.R"]
            turns["sword"] = hand.inverted() @ way
            places["sword"].append(rests["sword"].inverted() @ (hand.inverted() @ (at - there) - (J["sword"] - J["hand.R"])))
            for bone, row in rows.items():
                got = rests[bone].inverted() @ turns.get(bone, Quaternion()) @ rests[bone]
                if row and row[-1].dot(got) < 0:
                    got.negate()
                row.append(got)
            places["root"].append(rests["root"].inverted() @ Vector(p["root"]))
        action = bpy.data.actions.new(name)
        data.action = action
        for bone in rows:
            bones[bone].keyframe_insert("rotation_quaternion", frame=0)
        for bone in places:
            bones[bone].keyframe_insert("location", frame=0)
        frames = np.arange(steps + 1, dtype=np.float32)
        for c in curves(action):
            bone = c.data_path.split('"')[1]
            values = [v[c.array_index] for v in (places if c.data_path.endswith("location") else rows)[bone]]
            c.keyframe_points.clear()
            c.keyframe_points.add(steps + 1)
            c.keyframe_points.foreach_set("co", np.stack([frames, np.array(values, np.float32)], 1).ravel())
            c.keyframe_points.foreach_set("interpolation", [1] * (steps + 1))
            c.update()
        data.action = None
        track = data.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, 0, action)
        strip.name = name
        track.mute = True
    for b in bones:
        b.rotation_quaternion, b.location = (1, 0, 0, 0), (0, 0, 0)
    for track in data.nla_tracks:
        track.mute = False


def curves(action):
    return [c for layer in action.layers for strip in layer.strips for bag in strip.channelbags for c in bag.fcurves]
