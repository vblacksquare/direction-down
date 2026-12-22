"""Builds the pieces of a planet ("level blocks") and the scatter models, and exports them as .glb + JSON.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/level_blocks.py -- --out mods/core/level/planet1

Optional: `--only hill_2x2_a,pond_2x2_a` builds just these pieces (blocks.json then lists only them),
`--no-verify` skips the re-import check, `--no-scatter` / `--no-vista` skip the scatter models / the vista.

The contract with the game code is docs/level-blocks.md (version 3). In short:
- a piece covers w x d blocks of 10 m; its terrain is a height field sampled every metre, in Godot space
  (Y up), row-major, sample (i, j) at x = -w*5 + i, z = -d*5 + j, relative to the piece origin;
- every sample on the border of the footprint is exactly 0.0, so any two pieces meet without a seam;
- the game builds and colours the terrain itself: a piece .glb holds only what stands on the terrain (rocks,
  structures, debris, reeds). Pieces without such props have no .glb;
- boxes are the collision of the props: [cx, cy, cz, sx, sy, sz], axis-aligned. The solid mesh of a piece is
  built from its boxes and stays inside them (decorative trims stick out at most 5 cm);
- `water_level` (below 0): a still water surface over the footprint; the bed stays within 1.5 m of it and the
  shore is well inside the border.

Each cell of the height field is split into two triangles along the diagonal from sample (i, j) to
(i+1, j+1); the game uses the same diagonal for collision.

Coordinates: Blender (x, y, z) -> Godot (x, z, -y), so sample (i, j) sits at Blender
x = -w*5 + i, y = d*5 - j. Every piece is verified after export: the .glb is re-imported and its vertices
are compared with the boxes and the heights of blocks.json.

Checked on every run (the run fails otherwise): no face steeper than 35 degrees, all cells of the border
walkable and connected around the boxes, water depth rule, towers climbable by steps of at most 0.5 m,
boxes inside the footprint.
"""

import json
import math
import os
import sys
import zlib
from collections import deque

import bpy
import numpy as np

BLOCK = 10.0
SAMPLE_STEP = 1.0
MAX_FACE_GRADIENT = math.tan(math.radians(35.0))  # rise over run of the steepest allowed face
MAX_STEP = 0.5  # highest stair step, metres
COLOR_LAYER = "Col"
TRIM_REACH = 0.05  # how far a decorative trim may stick out of the boxes, metres

# Preview colours (linear RGB), emission strength, double sided. Exported as they are (planet colours).
MATERIALS = {
    "rock": ((0.17, 0.17, 0.168), 0.0, False),  # cold grey stone
    "rock_brown": ((0.15, 0.122, 0.095), 0.0, False),  # rusty, wet rock
    "bone": ((0.5, 0.47, 0.4), 0.0, False),  # bleached bone
    "native_stone": ((0.07, 0.075, 0.085), 0.0, False),  # dark weathered stone
    "native_metal": ((0.13, 0.135, 0.15), 0.0, False),  # dull metal
    "native_glow": ((0.9, 0.3, 0.06), 0.9, False),  # thin warm seams, low emission
    "reed": ((0.22, 0.27, 0.1), 0.0, True),
    "scatter": ((1.0, 1.0, 1.0), 0.0, True),
}


# ---------------------------------------------------------------------------------------------------------
# Height fields
# ---------------------------------------------------------------------------------------------------------

def smoothstep(x):
    x = np.clip(x, 0.0, 1.0)
    return x * x * (3.0 - 2.0 * x)


def make_profile(ease):
    """Cross-section of a hill from the top (t = 0, value 1) to its foot (t = 1, value 0): the slope eases in
    over the first `ease` of the radius, stays constant, and eases out over the last `ease`. A constant slope
    keeps the steepest point as low as possible for the height, so hills stay walkable."""
    t = np.linspace(0.0, 1.0, 513)
    slope = np.minimum(np.minimum(t / ease, (1.0 - t) / ease), 1.0)
    area = np.concatenate([[0.0], np.cumsum((slope[1:] + slope[:-1]) * 0.5 * np.diff(t))])
    value = 1.0 - area / area[-1]

    def profile(x):
        return np.interp(np.clip(x, 0.0, 1.0), t, value)

    return profile


PROFILE = make_profile(0.22)


def value_noise(seed, U, V, scale):
    n = 64
    lattice = np.random.RandomState(seed % (2 ** 31)).uniform(-1.0, 1.0, (n, n))
    u = U / scale + 32.0
    v = V / scale + 32.0
    i0, j0 = np.floor(u).astype(int), np.floor(v).astype(int)
    fu, fv = smoothstep(u - i0), smoothstep(v - j0)
    a = lattice[j0 % n, i0 % n]
    b = lattice[j0 % n, (i0 + 1) % n]
    c = lattice[(j0 + 1) % n, i0 % n]
    d = lattice[(j0 + 1) % n, (i0 + 1) % n]
    return (a * (1 - fu) + b * fu) * (1 - fv) + (c * (1 - fu) + d * fu) * fv


def smooth_max(a, b, k=1.0):
    h = np.clip(0.5 + 0.5 * (a - b) / k, 0.0, 1.0)
    return b * (1 - h) + a * h + k * h * (1 - h)


def smooth_min(a, b, k=1.0):
    return -smooth_max(-a, -b, k)


class Field:
    """The sample grid of one piece: X and Z in metres relative to the piece origin, arrays indexed [j, i]."""

    def __init__(self, w, d):
        self.w, self.d = w, d
        self.nx, self.nz = w * 10 + 1, d * 10 + 1
        jj, ii = np.meshgrid(np.arange(self.nz), np.arange(self.nx), indexing="ij")
        self.X = (ii - w * 5).astype(float)
        self.Z = (jj - d * 5).astype(float)
        self.ex = np.minimum(ii, self.nx - 1 - ii).astype(float)  # distance to the nearest X border, metres
        self.ez = np.minimum(jj, self.nz - 1 - jj).astype(float)
        self.edge = np.minimum(self.ex, self.ez)
        self.border = (ii == 0) | (jj == 0) | (ii == self.nx - 1) | (jj == self.nz - 1)

    def window(self, fx, fz=None):
        """0 on the border, 1 further than fx (fz) metres from the borders along X (Z): eases the terrain into
        the border so that neighbouring pieces meet smoothly."""
        fz = fx if fz is None else fz
        return smoothstep(self.ex / fx) * smoothstep(self.ez / fz)

    def noise(self, seed, scale, octaves=3, stretch=1.0, angle=0.0):
        """Smooth value noise in about [-1, 1], deterministic for a seed. `stretch` > 1 elongates it along
        `angle` (degrees), so the relief has no round bumps of one size."""
        a = math.radians(angle)
        u = (math.cos(a) * self.X + math.sin(a) * self.Z) / stretch
        v = -math.sin(a) * self.X + math.cos(a) * self.Z
        total = np.zeros_like(self.X)
        norm = 0.0
        for o in range(octaves):
            amp = 0.5 ** o
            total += amp * value_noise(seed * 31 + o, u, v, scale / (2 ** o))
            norm += amp
        return total / norm

    def blob_t(self, cx, cz, rx, rz, angle=0.0, warp=0.0, seed=0):
        """Normalised distance from an (elliptic, rotated, wobbly) blob: 0 in the middle, 1 at its rim."""
        a = math.radians(angle)
        dx, dz = self.X - cx, self.Z - cz
        u = (math.cos(a) * dx + math.sin(a) * dz) / rx
        v = (-math.sin(a) * dx + math.cos(a) * dz) / rz
        t = np.sqrt(u * u + v * v)
        if warp:
            # the wobble grows in wavelength with the blob, so big hills do not get steep dents
            t = t * (1.0 + warp * self.noise(seed, max(6.0, 0.8 * math.sqrt(rx * rz)), 2))
        return t

    def blob(self, cx, cz, rx, rz, angle, height, flat=0.0, ease=None, warp=0.12, seed=0):
        """A hill (negative height: a hollow) of any outline. `flat` is the part of the radius that is the
        flat top."""
        t = (self.blob_t(cx, cz, rx, rz, angle, warp, seed) - flat) / (1.0 - flat)
        profile = PROFILE if ease is None else make_profile(ease)
        return height * profile(np.clip(t, 0.0, 1.0))


def random_relief(f, seed, count, rmin, rmax, hmin, hmax, margin=1.5, negative=0.4):
    """`count` irregular hills and hollows at random places, sizes and orientations."""
    rng = np.random.RandomState(seed)
    half_x, half_z = f.w * 5.0, f.d * 5.0
    h = np.zeros_like(f.X)
    for _ in range(count):
        rx = rng.uniform(rmin, rmax)
        rz = rx * rng.uniform(0.55, 1.5)
        cx = rng.uniform(-half_x + margin, half_x - margin) if half_x - margin > 0 else 0.0
        cz = rng.uniform(-half_z + margin, half_z - margin) if half_z - margin > 0 else 0.0
        height = rng.uniform(hmin, hmax) * (-1.0 if rng.uniform() < negative else 1.0)
        h += f.blob(cx, cz, rx, rz, rng.uniform(0, 180), height, warp=0.18, seed=int(rng.randint(10000)))
    return h


# ---------------------------------------------------------------------------------------------------------
# Meshes of the props (built in Godot space, converted to Blender when the object is made)
# ---------------------------------------------------------------------------------------------------------

class Mesh:
    """Triangles with a material name per face, a tint per face and an optional colour per vertex. Faces are
    flat shaded. The winding is fixed when a convex part is added (outwards from its centre)."""

    def __init__(self):
        self.v, self.col, self.f, self.mat, self.tint = [], [], [], [], []

    def vert(self, p, col=(1.0, 1.0, 1.0)):
        self.v.append((float(p[0]), float(p[1]), float(p[2])))
        self.col.append(col)
        return len(self.v) - 1

    def tri(self, a, b, c, mat, tint=1.0, centre=None):
        """Adds a triangle; with `centre` it is turned to face away from it."""
        if centre is not None:
            pa, pb, pc = (np.array(self.v[i]) for i in (a, b, c))
            normal = np.cross(pb - pa, pc - pa)
            if np.dot(normal, (pa + pb + pc) / 3.0 - np.array(centre)) < 0:
                b, c = c, b
        self.f.append((a, b, c))
        self.mat.append(mat)
        self.tint.append(tint)

    def quad(self, a, b, c, d, mat, tint=1.0, centre=None):
        self.tri(a, b, c, mat, tint, centre)
        self.tri(a, c, d, mat, tint, centre)

    def empty(self):
        return not self.f

    def tris(self):
        return len(self.f)


def box_part(m, box, mat, bevel=0.0, rng=None, base_tint=1.0):
    """A box with chamfered top edges (the solid mesh of a collision box); everything stays inside the box."""
    cx, cy, cz, sx, sy, sz = box
    x0, x1, y0, y1, z0, z1 = cx - sx / 2, cx + sx / 2, cy - sy / 2, cy + sy / 2, cz - sz / 2, cz + sz / 2
    c = min(bevel, sx * 0.3, sz * 0.3, sy * 0.4)
    centre = (cx, cy, cz)
    rings = [(y0, 0.0)]
    if c > 0:
        rings += [(y1 - c, 0.0), (y1, c)]
    else:
        rings += [(y1, 0.0)]
    ids = []
    for y, inset in rings:
        ids.append([m.vert((x, y, z)) for x, z in ((x0 + inset, z0 + inset), (x1 - inset, z0 + inset),
                                                   (x1 - inset, z1 - inset), (x0 + inset, z1 - inset))])

    def tint():
        return base_tint * (1.0 + (0.08 * rng.uniform(-1, 1) if rng is not None else 0.0))

    for r in range(len(ids) - 1):
        for k in range(4):
            k2 = (k + 1) % 4
            m.quad(ids[r][k], ids[r][k2], ids[r + 1][k2], ids[r + 1][k], mat, tint(), centre)
    top = ids[-1]
    m.quad(top[0], top[1], top[2], top[3], mat, tint() * 1.08, centre)


def rock_part(m, box, seed, mat="rock", layered=True):
    """An angular, layered rock that stays inside its box and reaches its top: rings of 6-8 corners with
    ledges (strata) between them."""
    cx, cy, cz, sx, sy, sz = box
    rng = np.random.RandomState(seed)
    a, b = sx / 2, sz / 2
    y0, y1 = cy - sy / 2, cy + sy / 2
    height = y1 - y0
    count = 6 + seed % 3
    if height < 1.0:  # a low stone: fewer strata
        levels = [(0.0, 0.96), (0.45, 1.0), (0.8, 0.82), (1.0, 0.6)]
    elif not layered:  # the foot of a monolith: a plain taper
        levels = [(0.0, 0.97), (0.35, 1.0), (0.7, 0.86), (1.0, 0.7)]
    else:
        levels = [(0.0, 0.92), (0.3, 1.0), (0.36, 0.92), (0.64, 0.88), (0.7, 0.78), (1.0, 0.52)]
    rings = []
    for li, (frac, scale) in enumerate(levels):
        ring = []
        for k in range(count):
            ang = (k + rng.uniform(-0.28, 0.28)) * 2 * math.pi / count
            dx, dz = math.cos(ang), math.sin(ang)
            s = 1.0 / max(abs(dx), abs(dz))  # onto the rectangle's boundary
            r = scale * (1.0 - 0.14 * rng.uniform(0.0, 1.0)) if li > 0 else scale
            y = y0 + height * frac
            if li == len(levels) - 1:
                y = y1 - height * 0.12 * rng.uniform(0.0, 1.0)
            elif li > 0:
                y += height * 0.03 * rng.uniform(-1.0, 1.0)
            ring.append([cx + a * dx * s * r, y, cz + b * dz * s * r])
        rings.append(ring)
    rings[-1][int(rng.randint(count))][1] = y1  # the top ring touches the top of the box
    centre = [cx + 0.08 * a * rng.uniform(-1, 1), y1, cz + 0.08 * b * rng.uniform(-1, 1)]
    ids = [[m.vert(p) for p in ring] for ring in rings]
    apex = m.vert(centre)
    middle = (cx, cy, cz)
    for li in range(len(ids) - 1):
        for k in range(count):
            k2 = (k + 1) % count
            high = li >= len(ids) - 2
            ledge = len(levels) > 4 and li in (1, 3) and layered  # the flat steps between strata are lighter
            for tri in ((ids[li][k], ids[li][k2], ids[li + 1][k2]), (ids[li][k], ids[li + 1][k2], ids[li + 1][k])):
                m.tri(*tri, mat, (1.25 if ledge else 1.1 if high else 0.9) + 0.12 * rng.uniform(-1, 1), middle)
    for k in range(count):
        m.tri(ids[-1][k], ids[-1][(k + 1) % count], apex, mat, 1.2 + 0.08 * rng.uniform(-1, 1), middle)


def blade(m, base, height, width, yaw, lean, mat, col_base, col_tip):
    """A tapering blade of three triangles (two segments), double sided material."""
    dx, dz = math.cos(yaw), math.sin(yaw)
    px, pz = -dz, dx  # across the blade
    bx, by, bz = base
    pts = []
    for frac, wf, bend in ((0.0, 1.0, 0.0), (0.5, 0.65, 0.3), (1.0, 0.0, 1.0)):
        cx = bx + dx * lean * height * bend * bend
        cz = bz + dz * lean * height * bend * bend
        y = by + height * frac
        col = tuple(a + (b - a) * frac for a, b in zip(col_base, col_tip))
        if wf > 0:
            pts.append((m.vert((cx - px * width * wf / 2, y, cz - pz * width * wf / 2), col),
                        m.vert((cx + px * width * wf / 2, y, cz + pz * width * wf / 2), col)))
        else:
            pts.append((m.vert((cx, y, cz), col),))
    (bl, br), (ml, mr), (tip,) = pts
    m.tri(bl, br, mr, mat)
    m.tri(bl, mr, ml, mat)
    m.tri(ml, mr, tip, mat)


def icosphere(m, centre, radius, mat, rng, squash=1.0, jitter=0.15, col_fn=None, tint=1.0):
    """A distorted 20-face blob (a bush lump, a pebble, a chunk of debris)."""
    t = (1 + 5 ** 0.5) / 2
    base = [(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t),
            (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1)]
    faces = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2),
             (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11),
             (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    ids = []
    for x, y, z in base:
        n = math.sqrt(x * x + y * y + z * z)
        k = radius * (1.0 + jitter * rng.uniform(-1, 1)) / n
        p = (centre[0] + x * k, centre[1] + y * k * squash, centre[2] + z * k)
        ids.append(m.vert(p, col_fn(p, centre, radius) if col_fn else (1.0, 1.0, 1.0)))
    for a, b, c in faces:
        m.tri(ids[a], ids[b], ids[c], mat, tint * (1.0 + 0.08 * rng.uniform(-1, 1)), centre)



# ---------------------------------------------------------------------------------------------------------
# Version 3 primitives: tapering and swept forms for huge, old, alien things
# ---------------------------------------------------------------------------------------------------------

SQ2 = math.sqrt(2.0)
SIDE_NORMALS = ((1, 0), (0, 1), (-1, 0), (0, -1))


def frustum(m, cx, cz, y0, y1, r0, r1, sides, mat, rot=0.0, col0=(1.0, 1.0, 1.0), col1=(1.0, 1.0, 1.0), tint=1.0,
            rng=None, jitter=0.0, bottom=False):
    """A regular `sides`-gon prism tapering from the circumradius r0 (at y0) to r1 (at y1), capped on top
    (r1 = 0 makes a point). Square frusta: sides=4, rot=pi/4, radius = half width * sqrt(2)."""
    centre = (cx, (y0 + y1) / 2, cz)
    ring0, ring1 = [], []
    for k in range(sides):
        a = rot + 2 * math.pi * k / sides
        j0 = 1.0 + (jitter * rng.uniform(-1, 1) if jitter else 0.0)
        j1 = 1.0 + (jitter * rng.uniform(-1, 1) if jitter else 0.0)
        ring0.append(m.vert((cx + r0 * j0 * math.cos(a), y0, cz + r0 * j0 * math.sin(a)), col0))
        if r1 > 1e-6:
            ring1.append(m.vert((cx + r1 * j1 * math.cos(a), y1, cz + r1 * j1 * math.sin(a)), col1))

    def face_tint():
        return tint * (1.0 + (0.1 * rng.uniform(-1, 1) if rng is not None else 0.0))

    if r1 > 1e-6:
        for k in range(sides):
            k2 = (k + 1) % sides
            m.quad(ring0[k], ring0[k2], ring1[k2], ring1[k], mat, face_tint(), centre)
        top = m.vert((cx, y1, cz), col1)
        for k in range(sides):
            m.tri(ring1[k], ring1[(k + 1) % sides], top, mat, tint * 1.12, centre)
    else:
        top = m.vert((cx, y1, cz), col1)
        for k in range(sides):
            m.tri(ring0[k], ring0[(k + 1) % sides], top, mat, face_tint(), centre)
    if bottom:
        low = m.vert((cx, y0, cz), col0)
        for k in range(sides):
            m.tri(ring0[k], ring0[(k + 1) % sides], low, mat, tint * 0.8, centre)


def sq_frustum(m, cx, cz, y0, y1, h0, h1, mat, **kw):
    """A square frustum from half width h0 to h1 (sides facing +-x, +-z)."""
    frustum(m, cx, cz, y0, y1, h0 * SQ2, h1 * SQ2, 4, mat, rot=math.pi / 4, **kw)


def sweep(m, pts, radii, sides, mat, col_fn=None, rot=0.0, caps=(True, True), closed=False, tint=1.0, rng=None):
    """A tube with a regular polygon section along a polyline (parallel transported frame). `radii` per point;
    `closed` joins the last point to the first (a ring); faces turn away from the axis."""
    pts = [np.array(p, float) for p in pts]
    n = len(pts)

    def tangent(i):
        if closed:
            t = pts[(i + 1) % n] - pts[(i - 1) % n]
        else:
            t = pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]
        return t / np.linalg.norm(t)

    tans = [tangent(i) for i in range(n)]
    ref = np.array([0.0, 1.0, 0.0])
    if abs(float(np.dot(tans[0], ref))) > 0.95:
        ref = np.array([1.0, 0.0, 0.0])
    u = np.cross(tans[0], ref)
    rings = []
    for i in range(n):
        t = tans[i]
        u = u - t * float(np.dot(u, t))
        norm = np.linalg.norm(u)
        if norm < 1e-6:
            u = np.cross(t, ref)
            norm = np.linalg.norm(u)
        u = u / norm
        v = np.cross(t, u)
        ring = []
        for k in range(sides):
            a = rot + 2 * math.pi * k / sides
            p = pts[i] + radii[i] * (math.cos(a) * u + math.sin(a) * v)
            ring.append(m.vert(p, col_fn(p, i / max(n - 1, 1)) if col_fn else (1.0, 1.0, 1.0)))
        rings.append(ring)
    last = n if closed else n - 1
    for i in range(last):
        j = (i + 1) % n
        centre = (pts[i] + pts[j]) / 2
        for k in range(sides):
            k2 = (k + 1) % sides
            t_ = tint * (1.0 + (0.08 * rng.uniform(-1, 1) if rng is not None else 0.0))
            m.quad(rings[i][k], rings[i][k2], rings[j][k2], rings[j][k], mat, t_, centre)
    if not closed:
        for want, idx, nb in ((caps[0], 0, 1), (caps[1], n - 1, n - 2)):
            if want:
                c = m.vert(pts[idx], col_fn(pts[idx], float(idx > 0)) if col_fn else (1.0, 1.0, 1.0))
                for k in range(sides):
                    m.tri(rings[idx][k], rings[idx][(k + 1) % sides], c, mat, tint, pts[nb])


def fin(m, cx, cz, ang, y0, y1, r_in, r_out, thick, mat, tint=1.0):
    """A buttress: a triangular plate standing on y0, from the shaft (r_in) out to r_out at the bottom,
    rising to y1 against the shaft. `ang` is the direction in the x-z plane (radians)."""
    dx, dz = math.cos(ang), math.sin(ang)
    px, pz = -dz, dx
    profile = ((r_in, y0), (r_out, y0), (r_in, y1))
    ids = []
    for side in (-1, 1):
        ring = []
        for r, y in profile:
            ring.append(m.vert((cx + dx * r + px * side * thick / 2, y, cz + dz * r + pz * side * thick / 2)))
        ids.append(ring)
    centre = (cx + dx * (r_in * 2 + r_out) / 3, (2 * y0 + y1) / 3, cz + dz * (r_in * 2 + r_out) / 3)
    a, b = ids
    m.tri(a[0], a[1], a[2], mat, tint, centre)
    m.tri(b[0], b[1], b[2], mat, tint, centre)
    m.quad(a[1], b[1], b[2], a[2], mat, tint * 1.1, centre)  # the sloping edge
    m.quad(a[0], b[0], b[2], a[2], mat, tint * 0.9, centre)  # against the shaft
    m.quad(a[0], b[0], b[1], a[1], mat, tint * 0.8, centre)  # underneath


def seam_sq(m, cx, cz, yb, yt, hb, ht, side, u, width, y0, y1, mat="native_glow", push=0.05):
    """A thin glowing strip up the face `side` (0..3) of a square frustum (half width hb at yb, ht at yt), at
    the fraction u (-1..1) across the face, from y0 to y1."""
    nx, nz = SIDE_NORMALS[side]
    tx, tz = -nz, nx

    def pos(y, sign):
        t = (y - yb) / (yt - yb)
        half = hb + (ht - hb) * t
        off = half + push
        along = u * half + sign * width / 2
        return (cx + nx * off + tx * along, y, cz + nz * off + tz * along)

    ids = [m.vert(pos(y0, -1)), m.vert(pos(y0, 1)), m.vert(pos(y1, 1)), m.vert(pos(y1, -1))]
    m.quad(*ids, mat, 1.0, (cx, (y0 + y1) / 2, cz))


def gear(m, cx, cy, cz, radius, teeth, thick, depth, mat, axis="y", rng=None, hub=0.0):
    """A flat toothed wheel (root radius `radius`, teeth `depth` deep, `thick` thick) turning about the axis
    ('y': lies flat; 'z': stands in the x-y plane). Faces turn away from the wheel's centre."""
    def at(u, v, w):
        if axis == "y":
            return (cx + u, cy + w, cz + v)
        return (cx + u, cy + v, cz + w)

    outline = []
    for k in range(teeth * 4):
        a = 2 * math.pi * k / (teeth * 4)
        r = radius + (depth if k % 4 in (1, 2) else 0.0)
        outline.append((r * math.cos(a), r * math.sin(a)))
    top = [m.vert(at(u, v, thick / 2)) for u, v in outline]
    bot = [m.vert(at(u, v, -thick / 2)) for u, v in outline]
    c_top, c_bot = m.vert(at(0, 0, thick / 2)), m.vert(at(0, 0, -thick / 2))
    centre = at(0, 0, 0)
    n = len(outline)
    for k in range(n):
        k2 = (k + 1) % n
        t = 1.0 + (0.1 * rng.uniform(-1, 1) if rng is not None else 0.0)
        m.quad(bot[k], bot[k2], top[k2], top[k], mat, t, centre)
        m.tri(top[k], top[k2], c_top, mat, 1.15, centre)
        m.tri(bot[k], bot[k2], c_bot, mat, 0.8, centre)


def rock_mass(m, cx, cz, y0, y1, a0, b0, a1, b1, seed, mat="rock", lean=(0.0, 0.0), sides=7, strata=4.0):
    """A tall angular rock mass (monolith, crag) from half sizes (a0, b0) at y0 to (a1, b1) at y1, with ledges,
    a lean and uneven corners; pointed or broken at the top. No collision."""
    rng = np.random.RandomState(seed)
    count = max(4, int(round((y1 - y0) / strata)))
    rings, centres = [], []
    for i in range(count + 1):
        t = i / count
        shape = t ** 0.85
        a = a0 + (a1 - a0) * shape
        b = b0 + (b1 - b0) * shape
        if i % 2 == 1 and i < count:
            a, b = a * 1.12, b * 1.12  # a ledge
        y = y0 + (y1 - y0) * t + (rng.uniform(-0.12, 0.12) * strata if 0 < i < count else 0.0)
        c = (cx + lean[0] * t ** 1.6, cz + lean[1] * t ** 1.6)
        ring = []
        for k in range(sides):
            ang = (k + rng.uniform(-0.3, 0.3)) * 2 * math.pi / sides
            r = 1.0 + 0.16 * rng.uniform(-1, 1)
            ring.append(m.vert((c[0] + a * r * math.cos(ang), y, c[1] + b * r * math.sin(ang))))
        rings.append(ring)
        centres.append((c[0], y, c[1]))
    for i in range(count):
        mid = (np.array(centres[i]) + np.array(centres[i + 1])) / 2
        for k in range(sides):
            k2 = (k + 1) % sides
            m.quad(rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k], mat,
                   (1.2 if i % 2 == 0 else 0.9) + 0.12 * rng.uniform(-1, 1), mid)
    apex = m.vert((centres[-1][0] + rng.uniform(-0.3, 0.3), y1 + (y1 - y0) * 0.04, centres[-1][2]))
    for k in range(sides):
        m.tri(rings[-1][k], rings[-1][(k + 1) % sides], apex, mat, 1.25, np.array(centres[-1]) - np.array([0, 1.0, 0]))


# ---------------------------------------------------------------------------------------------------------
# What a piece carries: boxes, the solid mesh, decoration, pads under the props
# ---------------------------------------------------------------------------------------------------------

def tri_height(h, w, d, x, z):
    """Terrain height at a point, read on the same triangles as the mesh and the collision."""
    gx, gz = x + w * 5, z + d * 5
    i = int(min(max(math.floor(gx), 0), w * 10 - 1))
    j = int(min(max(math.floor(gz), 0), d * 10 - 1))
    fx, fz = gx - i, gz - j
    a, b, dd, c = h[j, i], h[j, i + 1], h[j + 1, i], h[j + 1, i + 1]
    if fz >= fx:
        return float(a + fx * (c - dd) + fz * (dd - a))
    return float(a + fx * (b - a) + fz * (c - b))


class Props:
    """The things standing on a piece's terrain. Rocks and reeds wait until the ground is final (`late`)."""

    def __init__(self, seed):
        self.rng = np.random.RandomState(seed)
        self.solid = Mesh()  # inside the boxes (plus trims)
        self.decor = Mesh()  # reeds and the like: no collision
        self.aerial = Mesh()  # tall parts above the reach of the boxes (spire tops, ribs): in the props node, no box
        self.boxes = []
        self.pads = []
        self.late = []
        self.lookouts = []  # (x, z, top) of the top of every climbable tower
        self.seed = seed
        self.half = (5.0, 5.0)  # half the footprint, set when the piece is built

    # -- boxes ---------------------------------------------------------------------------------------------
    def solid_box(self, cx, cz, sx, sz, y0, y1, mat="native_stone", bevel=0.0, collide=True, tint=1.0):
        box = [round(v, 3) for v in (cx, (y0 + y1) / 2, cz, sx, y1 - y0, sz)]
        if collide:
            self.boxes.append(box)
        box_part(self.solid, box, mat, bevel, self.rng, tint)
        return box

    def trim(self, cx, cz, sx, sz, y0, y1, mat="native_glow"):
        """Decoration without collision, sticking out of a box by at most TRIM_REACH."""
        self.solid_box(cx, cz, sx, sz, y0, y1, mat, 0.0, collide=False)

    def pad(self, cx, cz, hx, hz, base=None):
        pad = {"rect": (cx, cz, hx, hz), "base": base}
        self.pads.append(pad)
        return pad

    def structure_pad(self, cx, cz, hx, hz):
        """Level ground (y = 0) under a structure."""
        self.pad(cx, cz, hx, hz, 0.0)

    # -- props that need the final ground -------------------------------------------------------------------
    def rock(self, cx, cz, sx, sz, sy, mat="rock", base=None, free=False):
        """A rock on a flat pad (default), on a pad at y = `base`, or `free` on a slope (it sits on the lowest
        ground under it and is buried on the uphill side)."""
        pad = None if free else self.pad(cx, cz, sx / 2, sz / 2, base)
        seed = int(self.rng.randint(1_000_000))

        def late(f, h):
            if pad is not None and not pad.get("free"):
                bottom = pad["base"] - 0.05
            else:
                inside = (np.abs(f.X - cx) <= sx / 2 + 0.3) & (np.abs(f.Z - cz) <= sz / 2 + 0.3)
                bottom = float(h[inside].min()) - 0.05
            box = [round(v, 3) for v in (cx, bottom + (sy + 0.05) / 2, cz, sx, sy + 0.05, sz)]
            self.boxes.append(box)
            rock_part(self.solid, box, seed, mat if mat != "rock" or seed % 3 else "rock_brown")

        self.late.append(late)

    def reeds(self, level, count, seed):
        """Clusters of reeds along the shore (where the ground is near the water level)."""

        def late(f, h):
            rng = np.random.RandomState(seed)
            ok = (h >= level - 0.25) & (h <= level + 0.35) & (f.edge >= 1.0)
            js, is_ = np.nonzero(ok)
            order = rng.permutation(len(js))
            placed = []
            for n in order:
                if len(placed) >= count:
                    break
                x, z = f.X[js[n], is_[n]] + rng.uniform(-0.4, 0.4), f.Z[js[n], is_[n]] + rng.uniform(-0.4, 0.4)
                if any((x - px) ** 2 + (z - pz) ** 2 < 1.5 ** 2 for px, pz in placed):
                    continue
                placed.append((x, z))
                for _ in range(int(rng.randint(6, 11))):
                    off = rng.uniform(0, 0.5)
                    ang = rng.uniform(0, 2 * math.pi)
                    bx, bz = x + off * math.cos(ang), z + off * math.sin(ang)
                    ground = tri_height(h, f.w, f.d, bx, bz) - 0.15  # sunk, so no blade floats
                    blade(self.decor, (bx, ground, bz),
                          rng.uniform(1.0, 1.9), rng.uniform(0.08, 0.13), rng.uniform(0, 2 * math.pi),
                          rng.uniform(0.1, 0.35), "reed", (0.45, 0.45, 0.45), (1.0, 1.0, 0.8))

        self.late.append(late)

    def stones(self, level, count, seed):
        """Small stones on the dry shore."""

        def late(f, h):
            rng = np.random.RandomState(seed)
            ok = (h >= level + 0.15) & (h <= level + 0.8) & (f.edge >= 2.0)
            js, is_ = np.nonzero(ok)
            order = rng.permutation(len(js))
            placed = []
            for n in order:
                if len(placed) >= count:
                    break
                x, z = f.X[js[n], is_[n]], f.Z[js[n], is_[n]]
                sx, sz, sy = rng.uniform(0.6, 1.4), rng.uniform(0.6, 1.3), rng.uniform(0.3, 0.6)
                if any((x - px) ** 2 + (z - pz) ** 2 < 3.0 ** 2 for px, pz in placed):
                    continue
                placed.append((x, z))
                inside = (np.abs(f.X - x) <= sx / 2 + 0.3) & (np.abs(f.Z - z) <= sz / 2 + 0.3)
                if float(h[inside].min()) < level:  # keep stones out of the water
                    placed.pop()
                    continue
                bottom = float(h[inside].min()) - 0.05
                box = [round(v, 3) for v in (x, bottom + (sy + 0.05) / 2, z, sx, sy + 0.05, sz)]
                self.boxes.append(box)
                rock_part(self.solid, box, int(rng.randint(1_000_000)), "rock")

        self.late.append(late)


def apply_pads(f, h, props):
    """Levels the ground under every pad and blends it into the terrain over a couple of metres."""
    for pad in props.pads:
        cx, cz, hx, hz = pad["rect"]
        inside = (np.abs(f.X - cx) <= hx + 0.5) & (np.abs(f.Z - cz) <= hz + 0.5)
        if pad["base"] is None:
            spread = float(h[inside].max() - h[inside].min())
            if spread > 0.5:  # too sloped for a pad: the rock stands on the slope instead
                pad["free"] = True
                continue
            pad["base"] = round(float(h[inside].mean()) / 0.05) * 0.05
        base = pad["base"]
        ox = np.maximum(np.abs(f.X - cx) - (hx + 0.5), 0.0)
        oz = np.maximum(np.abs(f.Z - cz) - (hz + 0.5), 0.0)
        keep = smoothstep(np.sqrt(ox * ox + oz * oz) / 2.2)  # 0 on the pad, 1 away from it
        h[:] = base * (1.0 - keep) + h * keep



# ---------------------------------------------------------------------------------------------------------
# Version 3: more things a piece can carry, and weathering (colour variation, wear and grime in vertex colours)
# ---------------------------------------------------------------------------------------------------------

def _lowest(f, h, cx, cz, sx, sz):
    inside = (np.abs(f.X - cx) <= sx / 2 + 0.3) & (np.abs(f.Z - cz) <= sz / 2 + 0.3)
    return float(h[inside].min())


def _solid_frustum(self, cx, cz, y0, y1, r, mat="native_stone", sides=8, taper=1.0, collide=True):
    """A tapering round-ish mass whose box is the bounding box (sides a multiple of 4: the corners touch the
    box); the mesh stays inside it."""
    box = [round(v, 3) for v in (cx, (y0 + y1) / 2, cz, 2 * r, y1 - y0, 2 * r)]
    if collide:
        self.boxes.append(box)
    frustum(self.solid, cx, cz, y0, y1, r, r * taper, sides, mat, rng=self.rng)
    return box


def _monolith(self, cx, cz, a, b, height, mat="rock", solid_h=8.0, lean=(0.0, 0.0)):
    """A rock tower of half sizes a x b: two stacked rocks with collision up to `solid_h`, then an angular mass
    up to `height` that nobody can reach (no collision)."""
    pad = self.pad(cx, cz, a, b, None)
    seed = int(self.rng.randint(1_000_000))

    def late(f, h):
        if not pad.get("free"):
            bottom = pad["base"] - 0.05
        else:
            bottom = _lowest(f, h, cx, cz, 2 * a, 2 * b) - 0.05
        h1 = min(solid_h * 0.55, 5.0)
        box1 = [round(v, 3) for v in (cx, bottom + h1 / 2, cz, 2 * a, h1, 2 * b)]
        box2 = [round(v, 3) for v in (cx, bottom + h1 + (solid_h - h1) / 2, cz, 2 * a * 0.7, solid_h - h1, 2 * b * 0.7)]
        self.boxes += [box1, box2]
        rock_part(self.solid, box1, seed, mat, layered=False)
        rock_part(self.solid, box2, seed + 1, mat, layered=False)
        top = bottom + solid_h
        rock_mass(self.aerial, cx, cz, top - 0.3, bottom + height, a * 0.5, b * 0.5, a * 0.1, b * 0.1, seed + 2, mat,
                  lean)

    self.late.append(late)


def _stump(self, f, h, cx, cz, sx, sz, sy, mat="bone"):
    """A rock-like block with collision on the lowest ground under it (a vertebra, a bone stump). Returns the
    (bottom, top) of its box."""
    bottom = _lowest(f, h, cx, cz, sx, sz) - 0.05
    box = [round(v, 3) for v in (cx, bottom + (sy + 0.05) / 2, cz, sx, sy + 0.05, sz)]
    self.boxes.append(box)
    rock_part(self.solid, box, int(self.rng.randint(1_000_000)), mat)
    return bottom, bottom + sy + 0.05


Props.solid_frustum = _solid_frustum
Props.monolith = _monolith
Props.stump = _stump


def ground_fn(h, w, d):
    return lambda x, z: tri_height(h, w, d, min(max(x, -w * 5), w * 5), min(max(z, -d * 5), d * 5))


def weather(m, ground, seed, moss=0.5):
    """Colour variation in the vertex colours: noise in two scales, wear, and grime (soil, moss) near the
    ground. The materials multiply these into their base colour."""
    if m.empty() or "reed" in m.mat:
        return
    xs = np.array([v[0] for v in m.v])
    ys = np.array([v[1] for v in m.v])
    zs = np.array([v[2] for v in m.v])
    broad = value_noise(seed, xs, zs, 5.0) * 0.5 + value_noise(seed + 1, xs + ys * 0.7, zs - ys, 1.7) * 0.5
    fine = value_noise(seed + 2, xs * 1.3 + ys, zs * 1.3, 0.55)
    for i, (x, y, z) in enumerate(m.v):
        rel = max(y - ground(x, z), 0.0)
        near = math.exp(-rel / 1.4)
        k = 0.74 + 0.2 * float(broad[i]) + 0.08 * float(fine[i])
        r, g, b = (c * k for c in m.col[i])
        # wet dark soil and moss creep up the base; the colours are multiplied with the dark stone
        mix = 0.55 * near
        r, g, b = r * (1 - mix) + 0.55 * mix, g * (1 - mix) + 0.52 * mix, b * (1 - mix) + 0.42 * mix
        green = moss * near * 0.5 * (0.6 + 0.4 * float(broad[i]))
        r, g, b = r * (1 - green) + 0.5 * green, g * (1 - green) + 0.78 * green, b * (1 - green) + 0.35 * green
        m.col[i] = (r, g, b)


# ---------------------------------------------------------------------------------------------------------
# Version 3: ancient alien engineering parts
# ---------------------------------------------------------------------------------------------------------

def ribbed_box(p, cx, cz, sx, sz, y0, y1, mat="native_stone", ribs=3, depth=0.24, rib_w=0.32, seams=True,
               collide=True):
    """A collision box whose mesh is a recessed core with full-size ribs on its four faces (all inside the box),
    with sparse thin glowing seams in the recesses of two opposite faces."""
    box = [round(v, 3) for v in (cx, (y0 + y1) / 2, cz, sx, y1 - y0, sz)]
    if collide:
        p.boxes.append(box)
    rng = p.rng
    d = min(depth, sx * 0.2, sz * 0.2)
    box_part(p.solid, [cx, (y0 + y1) / 2, cz, sx - 2 * d, y1 - y0, sz - 2 * d], mat, 0.0, rng, 0.9)
    ribs = max(2, ribs)

    def positions(size):
        lo, hi = -size / 2 + rib_w / 2, size / 2 - rib_w / 2
        return [lo + (hi - lo) * i / (ribs - 1) for i in range(ribs)]

    for u in positions(sx):
        for sign in (-1, 1):
            box_part(p.solid, [cx + u, (y0 + y1) / 2, cz + sign * (sz / 2 - d / 2), rib_w, y1 - y0, d], mat, 0.0, rng, 1.0)
    for u in positions(sz):
        for sign in (-1, 1):
            box_part(p.solid, [cx + sign * (sx / 2 - d / 2), (y0 + y1) / 2, cz + u, d, y1 - y0, rib_w], mat, 0.0, rng, 1.0)
    if seams and y1 - y0 > 2.0:
        gap = (ribs - 1) // 2
        xs, zs = positions(sx), positions(sz)
        ux = (xs[gap] + xs[gap + 1]) / 2
        uz = (zs[gap] + zs[gap + 1]) / 2
        for sign in (-1, 1):
            p.trim(cx + ux, cz + sign * (sz / 2 - d), 0.07, 0.05, y0 + 0.9, y1 - 0.5, "native_glow")
            p.trim(cx + sign * (sx / 2 - d), cz + uz, 0.05, 0.07, y0 + 0.9, y1 - 0.5, "native_glow")
    return box


def stairs(p, edge_x, edge_z, out, n, g, width, base=0.0, mat="native_stone"):
    """A straight flight of n steps (rise 0.5 m, tread g) leading up to a structure whose face is at
    (edge_x, edge_z); `out` is the unit axis (dx, dz) pointing away from it. The step next to the structure
    is the highest; returns the height of the platform it leads to (base + 0.5 * (n + 1))."""
    dx, dz = out
    for i in range(1, n + 1):
        along = ((n - i) + 0.5) * g
        x, z = edge_x + dx * along, edge_z + dz * along
        sx, sz = (g, width) if dx else (width, g)
        top = round(base + MAX_STEP * i, 3)
        p.solid_box(x, z, sx, sz, base - 0.05, top, mat, bevel=0.05)
    return base + MAX_STEP * (n + 1)


def crown(p, cx, cz, y0, half, height, rng, sides=8):
    """A tapering mast over a platform with collars and fins (no collision), pale-ish orange seam at one collar."""
    m = p.aerial
    rb = half
    sections = [(0.0, 0.42, 1.0, 0.55), (0.42, 0.78, 0.55, 0.22), (0.78, 1.0, 0.22, 0.03)]
    for t0, t1, r0, r1 in sections:
        frustum(m, cx, cz, y0 + height * t0, y0 + height * t1, rb * r0, rb * r1, sides, "native_stone", rot=math.pi / sides,
                rng=rng)
    for t in (0.42, 0.78):
        frustum(m, cx, cz, y0 + height * t - 0.15, y0 + height * t + 0.35, rb * 1.4 * (1.0 - 0.45 * t), rb * 1.05 * (1.0 - 0.45 * t),
                sides, "native_metal", rot=math.pi / sides, rng=rng)
    frustum(m, cx, cz, y0 + height * 0.78 + 0.6, y0 + height * 0.78 + 0.75, rb * 0.34, rb * 0.34, sides, "native_glow",
            rot=math.pi / sides)
    for k in range(4):
        fin(m, cx, cz, k * math.pi / 2 + math.pi / 4, y0, y0 + height * 0.38, rb * 0.55, rb * 1.9, 0.18 * max(rb, 0.6),
            "native_metal")

# ---------------------------------------------------------------------------------------------------------
# Terrain pieces
# ---------------------------------------------------------------------------------------------------------

def gentle(seed, amp, scale, octaves=2, fade=2.0, stretch=1.0, angle=0.0):
    def build(f, p):
        return amp * f.noise(seed, scale, octaves, stretch, angle) * f.window(fade)
    return build


def relief(seed, count, rmin, rmax, hmin, hmax, noise=0.0, fade=2.0, margin=1.5, rocks=(), free_rocks=()):
    """Irregular hills and hollows (and rocks) at random places."""
    def build(f, p):
        h = random_relief(f, seed, count, rmin, rmax, hmin, hmax, margin)
        if noise:
            h = h + noise * f.noise(seed + 1, 6.0, 2, 1.6, seed * 7 % 180)
        for r in rocks:
            p.rock(*r)
        for r in free_rocks:
            p.rock(*r, free=True)
        return h * f.window(fade)
    return build


def knoll(seed, cx, cz, rx, rz, angle, height, noise=0.06, flat=0.0):
    def build(f, p):
        h = f.blob(cx, cz, rx, rz, angle, height, flat=flat, warp=0.2, seed=seed)
        h = h + noise * f.noise(seed + 1, 4.0, 2)
        return h * f.window(2.0)
    return build


def hill(seed, blobs, noise=0.08, fade=2.5, rocks=(), free_rocks=()):
    """Several explicit blobs (cx, cz, rx, rz, angle, height, flat)."""
    def build(f, p):
        h = np.zeros_like(f.X)
        for n, (cx, cz, rx, rz, ang, height, flat) in enumerate(blobs):
            h = h + f.blob(cx, cz, rx, rz, ang, height, flat=flat, warp=0.12, seed=seed + n)
        h = h + noise * f.noise(seed + 50, 6.0, 2, 1.5, seed % 180)
        for r in rocks:
            p.rock(*r)
        for r in free_rocks:
            p.rock(*r, free=True)
        return h * f.window(fade)
    return build


def bluff(seed, cx, cz, hx, hz, top, ramp_dir, ramp_len=8.0):
    """A low mesa with steeper flanks on three sides and a long gentle ramp on one."""
    def build(f, p):
        ox = np.maximum(np.abs(f.X - cx) - hx, 0.0)
        oz = np.maximum(np.abs(f.Z - cz) - hz, 0.0)
        t = np.sqrt(ox * ox + oz * oz) / (top * 2.9)
        mesa = top * make_profile(0.3)(t)
        # ramp along `ramp_dir` (+z, -z, +x, -x) from the mesa edge
        if ramp_dir in ("+z", "-z"):
            s = 1.0 if ramp_dir == "+z" else -1.0
            far = s * (f.Z - cz) - hz
            side = np.abs(f.X - cx)
            half = hx
            start = smoothstep(s * (f.Z - cz) / (hz + 0.01))
        else:
            s = 1.0 if ramp_dir == "+x" else -1.0
            far = s * (f.X - cx) - hx
            side = np.abs(f.Z - cz)
            half = hz
            start = smoothstep(s * (f.X - cx) / (hx + 0.01))
        along = np.clip(far / ramp_len, 0.0, 1.0)
        lateral = np.clip((side - 0.3 * half) / (top * 3.0), 0.0, 1.0)
        ramp = top * (1.0 - along) * (1.0 - smoothstep(lateral)) * start
        h = smooth_max(mesa, ramp, 0.4) + 0.05 * f.noise(seed, 4.0, 2)
        return h * f.window(1.5)
    return build


# ---------------------------------------------------------------------------------------------------------
# Water pieces
# ---------------------------------------------------------------------------------------------------------

def water(seed, level, blobs, depth, bank_in, bank_out, islands=(), reeds=14, stones=4, warp=0.1, relief_amp=0.1,
          fade=1.2):
    """A pond or lake. blobs: (cx, cz, rx, rz, angle) of overlapping ponds; islands: (cx, cz, rx, rz, angle,
    top). The shore (where the ground crosses `level`) eases in over `bank_in` metres into the bed and out
    over `bank_out` metres to the dry ground."""
    def build(f, p):
        sd = np.full_like(f.X, 1000.0)
        for n, (cx, cz, rx, rz, ang) in enumerate(blobs):
            t = f.blob_t(cx, cz, rx, rz, ang, warp, seed + n)
            sd = smooth_min(sd, (t - 1.0) * math.sqrt(rx * rz), 1.5)
        inner = np.maximum(-sd, 0.0)
        outer = np.maximum(sd, 0.0)
        bed = level - depth * smoothstep(inner / bank_in)
        bank = level * (1.0 - smoothstep(outer / bank_out))
        h = np.where(sd < 0, bed, bank)
        noise = f.noise(seed + 90, 5.0, 2, 1.4, seed % 180)
        h = h + relief_amp * noise * smoothstep(inner / 2.0) * 0.8  # bed
        h = h + relief_amp * noise * smoothstep(outer / 2.5) * f.window(2.5)  # banks
        h = np.where(sd >= 0, np.maximum(h, level), h)
        for n, (cx, cz, rx, rz, ang, top) in enumerate(islands):
            t = (f.blob_t(cx, cz, rx, rz, ang, 0.12, seed + 20 + n))
            bed_ref = level - depth
            isle = bed_ref + (top - bed_ref) * PROFILE(np.clip(t, 0.0, 1.0))
            h = smooth_max(h, isle, 0.4)
        h = h * f.window(fade)
        p.reeds(level, reeds, seed + 5)
        p.stones(level, stones, seed + 6)
        return h
    return build


# ---------------------------------------------------------------------------------------------------------
# Structures of the native civilisation
# ---------------------------------------------------------------------------------------------------------

def ring_cells(K):
    """The cells of a square ring (K x K cells), in climbing order: along one side, round the corners."""
    cells = [(a, K - 1) for a in range(K)]
    cells += [(K - 1, b) for b in range(K - 2, -1, -1)]
    cells += [(a, 0) for a in range(K - 2, -1, -1)]
    cells += [(0, b) for b in range(1, K - 1)]
    return cells


def rotate_cell(a, b, K, turns):
    for _ in range(turns % 4):
        a, b = K - 1 - b, a
    return a, b


def stair_tower(p, cx, cz, k, g, n, turns=0, glow_every=6, parapet=True, crown_h=None, bands=True):
    """A ribbed shaft of k x k cells of g metres with a one-cell ring of stair steps climbing round it (each
    step 0.5 m higher than the one before) to a lookout on top of the shaft, crowned by a mast. n steps; the last
    one must touch the shaft. Returns the lookout height."""
    K = k + 2
    s = k * g
    cells = ring_cells(K)[:n]
    assert 1 <= n <= len(cells)
    assert cells[-1][0] in (0, K - 1) and cells[-1][1] in range(1, K - 1) or \
        cells[-1][1] in (0, K - 1) and cells[-1][0] in range(1, K - 1), "the last step must touch the shaft"
    ht = round(MAX_STEP * (n + 1), 3)

    def centre(a, b):
        return cx + (a - (K - 1) / 2) * g, cz + (b - (K - 1) / 2) * g

    ribbed_box(p, cx, cz, s, s, -0.05, ht, ribs=max(3, int(s / 1.0)))
    last = None
    for i, (a, b) in enumerate(cells, start=1):
        a, b = rotate_cell(a, b, K, turns)
        x, z = centre(a, b)
        top = round(MAX_STEP * i, 3)
        p.solid_box(x, z, g, g, -0.05, top, "native_stone", bevel=0.05)
        if glow_every and i % glow_every == 0:
            p.trim(x, z, 0.5 * g, 0.5 * g, top, top + 0.02, "native_glow")
        last = (a, b)
    a, b = last
    side = "-x" if a == 0 else "+x" if a == K - 1 else "-z" if b == 0 else "+z"
    if parapet:
        # low walls round the edge of the lookout, open in front of the last step
        t_, hh = 0.4, 0.8
        gap = g + 0.5
        for sd, (nx_, nz_) in {"-x": (-1, 0), "+x": (1, 0), "-z": (0, -1), "+z": (0, 1)}.items():
            ex, ez = cx + nx_ * (s / 2 - t_ / 2), cz + nz_ * (s / 2 - t_ / 2)
            along_x = nx_ == 0  # the wall runs along x when its normal is z
            if sd != side:
                if along_x:
                    p.solid_box(ex, ez, s, t_, ht, ht + hh, "native_stone", bevel=0.04)
                else:
                    p.solid_box(ex, ez, t_, s, ht, ht + hh, "native_stone", bevel=0.04)
            else:
                x, z = centre(a, b)
                lo, hi = (x - gap / 2, x + gap / 2) if along_x else (z - gap / 2, z + gap / 2)
                c0, c1 = (cx - s / 2, cx + s / 2) if along_x else (cz - s / 2, cz + s / 2)
                for seg0, seg1 in ((c0, lo), (hi, c1)):
                    if seg1 - seg0 > 0.2:
                        mid, ln = (seg0 + seg1) / 2, seg1 - seg0
                        if along_x:
                            p.solid_box(mid, ez, ln, t_, ht, ht + hh, "native_stone", bevel=0.04)
                        else:
                            p.solid_box(ex, mid, t_, ln, ht, ht + hh, "native_stone", bevel=0.04)
    height = crown_h if crown_h else 8.0 + 1.6 * ht
    if s >= 3.6:  # a heavy plinth on the platform carries the mast
        p.solid_box(cx, cz, 1.0, 1.0, ht, ht + 2.6, "native_stone", bevel=0.08)
        crown(p, cx, cz, ht + 2.6, 0.5, height, p.rng)
    else:  # a thin mast you can walk through
        crown(p, cx, cz, ht + (0.8 if parapet else 0.0), 0.2, height * 0.5, p.rng, sides=6)
    nx_, nz_ = {"-x": (-1, 0), "+x": (1, 0), "-z": (0, -1), "+z": (0, 1)}[side]
    x, z = centre(a, b)
    gx = cx + nx_ * (s / 2 - 0.55) if nx_ else x
    gz = cz + nz_ * (s / 2 - 0.55) if nz_ else z
    p.lookouts.append((gx, gz, ht))
    return ht


def rubble(p, cx, cz, count, spread_x, spread_z, rmin=0.6, rmax=1.4, hmax=0.9, mat="native_stone", avoid=()):
    """Fallen blocks round a ruin: rocks on level ground (y = 0)."""
    rng = p.rng
    placed = 0
    tries = 0
    spots = []
    while placed < count and tries < 200:
        tries += 1
        x, z = cx + rng.uniform(-spread_x, spread_x), cz + rng.uniform(-spread_z, spread_z)
        sx, sz = rng.uniform(rmin, rmax), rng.uniform(rmin, rmax)
        if abs(x) + sx / 2 > p.half[0] - 1.8 or abs(z) + sz / 2 > p.half[1] - 1.8:
            continue
        if any(abs(x - bx) < (sx + bsx) / 2 + 0.4 and abs(z - bz) < (sz + bsz) / 2 + 0.4 for bx, bz, bsx, bsz in spots):
            continue
        if any(abs(x - ax) < (sx + asx) / 2 + 0.3 and abs(z - az) < (sz + asz) / 2 + 0.3
               for ax, az, asx, asz in avoid):
            continue
        spots.append((x, z, sx, sz))
        p.rock(x, z, sx, sz, rng.uniform(0.3, hmax), mat, base=0.0)
        placed += 1
    return spots


def wall_run(p, axis, c, lo, hi, thick, heights, glow_above=2.0, avoid=None):
    """A wall along `axis` ("x" or "z") at the coordinate `c`, from lo to hi, cut into segments of the given
    (length, height); a height of 0 leaves a gap. The lengths are scaled to fit."""
    total = sum(length for length, _ in heights)
    scale = (hi - lo) / total
    pos = lo
    for length, height in heights:
        ln = length * scale
        if height > 0:
            mid = pos + ln / 2
            if axis == "x":
                p.solid_box(mid, c, ln, thick, -0.05, height, "native_stone", bevel=0.07)
                if height >= glow_above and ln > 1.2:
                    p.trim(mid, c, ln - 0.5, thick + 0.07, height * 0.62, height * 0.62 + 0.06, "native_glow")
            else:
                p.solid_box(c, mid, thick, ln, -0.05, height, "native_stone", bevel=0.07)
                if height >= glow_above and ln > 1.2:
                    p.trim(c, mid, thick + 0.07, ln - 0.5, height * 0.62, height * 0.62 + 0.12, "native_glow")
        pos += ln


def broken(rng, n, lo=0.8, hi=2.3, gaps=0.15):
    """(length, height) segments of a broken wall."""
    out = []
    for _ in range(n):
        out.append((rng.uniform(1.2, 2.6), 0.0 if rng.uniform() < gaps else rng.uniform(lo, hi)))
    if all(h == 0 for _, h in out):
        out[0] = (out[0][0], 1.5)
    return out


def column(p, cx, cz, size, y0, y1, glow=True):
    p.solid_box(cx, cz, size, size, y0, y1, "native_stone", bevel=0.08)
    if glow and y1 - y0 > 1.2:
        p.trim(cx, cz, size + 0.07, size + 0.07, y1 - 0.5, y1 - 0.43, "native_glow")


def make_tower_piece(seed, cx, cz, k, g, n, turns, **kw):
    def build(f, p):
        extent = (k + 2) * g / 2 + 0.6
        p.structure_pad(cx, cz, extent, extent)
        stair_tower(p, cx, cz, k, g, n, turns, **kw)
        return 0.1 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def make_pylon_tower_piece(seed, cx, cz, k, g, n, turns, pylons):
    """A tower with obelisks standing round it."""
    def build(f, p):
        extent = (k + 2) * g / 2 + 0.6
        p.structure_pad(cx, cz, extent, extent)
        stair_tower(p, cx, cz, k, g, n, turns)
        for px, pz, height in pylons:
            p.structure_pad(cx + px, cz + pz, 0.9, 0.9)
            column(p, cx + px, cz + pz, 0.9, -0.05, height)
        return 0.1 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def make_citadel(seed):
    """A big tower in a walled yard with a gate on every side and pylons at the corners."""
    def build(f, p):
        rng = p.rng
        p.structure_pad(0.0, 0.0, 6.2, 6.2)
        stair_tower(p, 0.0, 0.0, 4, 1.3, 20, turns=1)
        half = 10.5
        for sign in (-1, 1):
            for axis in ("x", "z"):
                p.structure_pad(0.0 if axis == "x" else sign * half, sign * half if axis == "x" else 0.0,
                                half + 0.6 if axis == "x" else 1.0, 1.0 if axis == "x" else half + 0.6)
                segs = [(2.5, rng.uniform(1.2, 1.9)), (2.2, rng.uniform(0.9, 1.9)), (2.8, 0.0),
                        (2.4, rng.uniform(1.2, 1.9)), (2.3, rng.uniform(0.9, 1.9)), (2.2, rng.uniform(1.2, 1.9))]
                if rng.uniform() < 0.5:
                    segs.reverse()
                wall_run(p, axis, sign * half, -half, half, 0.9, segs)
        for sx in (-1, 1):
            for sz in (-1, 1):
                column(p, sx * half, sz * half, 1.3, -0.05, 3.2)
        return 0.1 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def make_ruined_tower(seed, cx, cz, k, g, n, turns, rubble_n):
    """A collapsed tower: the shaft stands in columns of different heights, the stairs stop half way."""
    def build(f, p):
        rng = p.rng
        K = k + 2
        extent = K * g / 2 + 0.6
        p.structure_pad(cx, cz, extent + 2.5, extent + 2.5)
        top = MAX_STEP * (n + 2)
        for a in range(k):
            for b in range(k):
                x = cx + (a - (k - 1) / 2) * g
                z = cz + (b - (k - 1) / 2) * g
                height = round(float(np.clip(top + rng.uniform(-2.0, 1.6), 1.0, top + 1.8)), 2)
                column(p, x, z, g, -0.05, height, glow=False)
        cells = ring_cells(K)[:n]
        for i, (a, b) in enumerate(cells, start=1):
            a, b = rotate_cell(a, b, K, turns)
            x, z = cx + (a - (K - 1) / 2) * g, cz + (b - (K - 1) / 2) * g
            p.solid_box(x, z, g, g, -0.05, round(MAX_STEP * i, 3), "native_stone", bevel=0.05)
        p.trim(cx, cz, k * g + 0.08, k * g + 0.08, 0.55, 0.75, "native_metal")
        rubble(p, cx, cz, rubble_n, extent + 2.3, extent + 2.3, avoid=[(cx, cz, K * g + 0.6, K * g + 0.6)])
        return 0.1 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def make_tower_base(seed, cx, cz, size, turns, rubble_n):
    """The foot of a tower: a two-tier plinth, broken columns and a stub of the shaft."""
    def build(f, p):
        rng = p.rng
        p.structure_pad(cx, cz, size / 2 + 3.0, size / 2 + 3.0)
        p.solid_box(cx, cz, size, size, -0.05, 0.5, "native_stone", bevel=0.08)
        inner = size - 1.6
        p.solid_box(cx, cz, inner, inner, 0.5, 1.0, "native_stone", bevel=0.08)
        p.trim(cx, cz, inner + 0.08, inner + 0.08, 0.6, 0.72, "native_glow")
        shaft = inner * 0.55
        p.solid_box(cx + rng.uniform(-0.2, 0.2), cz + rng.uniform(-0.2, 0.2), shaft, shaft, 1.0,
                    round(rng.uniform(2.2, 3.0), 2), "native_stone", bevel=0.1)
        for sx in (-1, 1):
            for sz in (-1, 1):
                column(p, cx + sx * (size / 2 - 0.55), cz + sz * (size / 2 - 0.55), 0.8, 0.5,
                       round(rng.uniform(1.0, 2.6), 2))
        rubble(p, cx, cz, rubble_n, size / 2 + 2.6, size / 2 + 2.6, avoid=[(cx, cz, size + 0.5, size + 0.5)])
        return 0.1 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def make_obelisk(seed, cx, cz, fallen=False):
    def build(f, p):
        rng = p.rng
        p.structure_pad(cx, cz, 3.2, 3.2)
        p.solid_box(cx, cz, 3.4, 3.4, -0.05, 0.5, "native_stone", bevel=0.08)
        p.solid_box(cx, cz, 2.4, 2.4, 0.5, 1.0, "native_stone", bevel=0.08)
        if not fallen:
            p.solid_box(cx, cz, 1.2, 1.2, 1.0, 5.6, "native_stone", bevel=0.18)
            for off in (-0.2, 0.2):
                for sign in (-1, 1):
                    p.trim(cx + sign * 0.61, cz + off, 0.06, 0.12, 1.5, 4.6, "native_glow")
                    p.trim(cx + off, cz + sign * 0.61, 0.12, 0.06, 1.5, 4.6, "native_glow")
            p.trim(cx, cz, 1.28, 1.28, 5.0, 5.08, "native_glow")
            sq_frustum(p.aerial, cx, cz, 5.6, 17.0, 0.6, 0.04, "native_stone", rng=rng)
            seam_sq(p.aerial, cx, cz, 5.6, 17.0, 0.6, 0.04, 0, 0.0, 0.07, 6.2, 12.0)
            frustum(p.aerial, cx, cz, 10.0, 10.5, 0.55, 0.55, 8, "native_metal", rng=rng)
        else:
            p.solid_box(cx, cz, 1.2, 1.2, 1.0, 1.9, "native_stone", bevel=0.1)  # the broken stump
            p.trim(cx, cz, 1.28, 1.28, 1.75, 1.85, "native_glow")
            lx = cx + 0.4
            p.pad(lx, cz + 3.4, 0.6, 2.4, 0.0)
            p.solid_box(lx, cz + 3.4, 1.1, 4.2, -0.05, 1.1, "native_stone", bevel=0.12)  # fallen on its side
            p.trim(lx, cz + 3.4, 1.18, 3.0, 0.6, 0.72, "native_glow")
        rubble(p, cx, cz, 5, 5.0, 5.0, avoid=[(cx, cz, 4.2, 4.2), (cx + 0.4, cz + 3.4, 2.0, 5.2)])
        return 0.08 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def make_walls(seed, layout):
    """Broken walls of a building that has fallen down. layout: list of (axis, c, lo, hi, thick, segments)."""
    def build(f, p):
        rng = p.rng
        for axis, c, lo, hi, thick, nseg in layout:
            mid = (lo + hi) / 2
            span = (hi - lo) / 2 + 0.6
            if axis == "x":
                p.structure_pad(mid, c, span, thick / 2 + 0.6)
            else:
                p.structure_pad(c, mid, thick / 2 + 0.6, span)
            wall_run(p, axis, c, lo, hi, thick, broken(rng, nseg))
        rubble(p, 0.0, 0.0, 6, 3.6, 3.6, avoid=[])
        return 0.1 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def make_court(seed):
    """A courtyard with broken walls, an altar and column stumps."""
    def build(f, p):
        rng = p.rng
        hx, hz = 7.0, 5.5
        p.structure_pad(0.0, 0.0, hx + 0.6, hz + 0.6)
        wall_run(p, "x", -hz, -hx, hx, 0.9, [(3, 1.8), (2.2, 1.0), (2.4, 0.0), (2.6, 1.9), (2.8, 1.2), (2.0, 1.7)])
        wall_run(p, "x", hz, -hx, hx, 0.9, [(2.6, 1.7), (3.0, 1.9), (2.0, 0.8), (2.2, 0.0), (3.2, 1.8)])
        wall_run(p, "z", -hx, -hz, hz, 0.9, [(2.6, 1.9), (2.2, 0.0), (2.4, 1.2), (3.0, 1.8)])
        wall_run(p, "z", hx, -hz, hz, 0.9, [(2.4, 1.6), (2.0, 0.9), (2.6, 0.0), (2.8, 1.9)])
        p.solid_box(0.8, -0.4, 3.0, 1.8, -0.05, 0.9, "native_stone", bevel=0.1)
        p.solid_box(0.8, -0.4, 1.8, 1.0, 0.9, 1.3, "native_metal", bevel=0.06)
        p.trim(0.8, -0.4, 1.7, 0.9, 1.3, 1.34, "native_glow")
        for sx, sz, hh in ((-3.2, 1.8, 2.4), (-3.4, -1.9, 1.3), (4.0, 2.2, 1.8)):
            column(p, sx, sz, 0.9, -0.05, hh)
        rubble(p, 0.0, 0.0, 6, 5.6, 4.2, avoid=[(0.8, -0.4, 3.4, 2.2), (-3.2, 1.8, 1.4, 1.4), (-3.4, -1.9, 1.4, 1.4),
                                              (4.0, 2.2, 1.4, 1.4)])
        return 0.1 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def make_ruins_3x3(seed):
    def build(f, p):
        rng = p.rng
        # a collapsed tower to one side
        p.structure_pad(-6.0, 4.5, 5.2, 5.2)
        k, g = 3, 1.3
        for a in range(k):
            for b in range(k):
                x, z = -6.0 + (a - 1) * g, 4.5 + (b - 1) * g
                column(p, x, z, g, -0.05, round(float(rng.uniform(1.0, 3.8)), 2), glow=False)
        for i, (a, b) in enumerate(ring_cells(5)[:6], start=1):
            x, z = -6.0 + (a - 2) * g, 4.5 + (b - 2) * g
            p.solid_box(x, z, g, g, -0.05, MAX_STEP * i, "native_stone", bevel=0.05)
        # two broken buildings
        for ox, oz, w_, d_ in ((6.5, -5.5, 7.0, 5.0), (-4.5, -7.0, 5.0, 4.0)):
            p.structure_pad(ox, oz, w_ / 2 + 0.6, d_ / 2 + 0.6)
            wall_run(p, "x", oz - d_ / 2, ox - w_ / 2, ox + w_ / 2, 0.9, broken(rng, 4))
            wall_run(p, "x", oz + d_ / 2, ox - w_ / 2, ox + w_ / 2, 0.9, broken(rng, 4))
            wall_run(p, "z", ox - w_ / 2, oz - d_ / 2, oz + d_ / 2, 0.9, broken(rng, 3))
            wall_run(p, "z", ox + w_ / 2, oz - d_ / 2, oz + d_ / 2, 0.9, broken(rng, 3))
        column(p, 2.0, 5.5, 1.0, -0.05, 2.6)
        p.pad(2.0, 5.5, 1.0, 1.0, 0.0)
        rubble(p, 0.0, 0.0, 9, 11.0, 11.0, avoid=[(-6.0, 4.5, 7.5, 7.5), (6.5, -5.5, 8.0, 6.0), (-4.5, -7.0, 6.0, 5.0),
                                                   (2.0, 5.5, 2.0, 2.0)])
        return 0.1 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build



# ---------------------------------------------------------------------------------------------------------
# Version 3: megastructures (60-200 m), giant bones, fallen pipes, monoliths
# ---------------------------------------------------------------------------------------------------------

def stone_col(p, t):
    return (1.0, 1.0, 1.0)


def flat_noise(seed, amp=0.1):
    return lambda f, p: amp * f.noise(seed, 6.0, 2) * f.window(2.0)


def make_spire(seed, S, H):
    """A colossal spire on a stepped base. The base climbs by stairs to a ledge 4.5 m up (walkable); the shaft
    up to 10 m is a solid obstacle; above that only a mesh (no collision) rising to H metres. S scales the base."""
    def build(f, p):
        rng = p.rng
        t1, t2, sh = 9.0 * S, 5.0 * S, 2.7 * S
        p.structure_pad(0.0, 0.0, t1 + 6.5, t1 + 6.5)
        zs = -3.0 * S
        ribbed_box(p, 0.0, 0.0, 2 * t1, 2 * t1, -0.05, 2.5, ribs=int(5 * S), rib_w=0.4, depth=0.3)
        stairs(p, t1, zs, (1, 0), 4, 1.2, 3.0 * S)
        stairs(p, t2, zs, (1, 0), 3, 1.3, 3.0 * S, base=2.5)
        ribbed_box(p, 0.0, 0.0, 2 * t2, 2 * t2, 2.5, 4.5, ribs=int(4 * S) + 1, rib_w=0.35, depth=0.28)
        ribbed_box(p, 0.0, 0.0, 2 * sh, 2 * sh, 4.5, 10.0, ribs=3 + int(S), rib_w=0.4, depth=0.3)
        p.lookouts.append(((t2 + sh) / 2, zs, 4.5))
        m = p.aerial
        # the shaft above the collision: a square taper with four buttress fins and seams
        ya = 10.0 + 0.3 * (H - 10.0)
        sq_frustum(m, 0, 0, 10.0, ya, sh, 1.7 * S, "native_stone", rng=rng)
        for k in range(4):
            fin(m, 0, 0, k * math.pi / 2, 10.0, 10.0 + 0.24 * H, sh * 0.8, sh + 6.5 * S, 1.1 * S, "native_stone")
        for side in (0, 2):
            seam_sq(m, 0, 0, 10.0, ya, sh, 1.7 * S, side, 0.0, 0.14 * S, 12.0, ya - 3.0)
        if S > 1.2:  # satellites: four lesser needles round the base
            for sx_ in (-1, 1):
                for sz_ in (-1, 1):
                    x, z = sx_ * 18.0, sz_ * 18.0
                    ribbed_box(p, x, z, 4.0, 4.0, -0.05, 8.0, ribs=3, rib_w=0.4, depth=0.28)
                    sq_frustum(m, x, z, 8.0, 74.0, 1.9, 0.25, "native_stone", rng=rng)
                    sq_frustum(m, x, z, 30.0, 32.0, 2.1, 1.8, "native_metal", rng=rng)
                    frustum(m, x, z, 60.0, 60.8, 0.55, 0.55, 8, "native_glow", rot=math.pi / 8)
                    fin(m, x, z, math.atan2(-sz_, -sx_), 8.0, 28.0, 1.6, 6.0, 0.8, "native_stone")
        # transition collar and the octagonal needle
        frustum(m, 0, 0, ya - 1.0, ya + 2.5 * S, 3.1 * S, 2.2 * S, 8, "native_metal", rot=math.pi / 8, rng=rng)
        yb = 10.0 + 0.74 * (H - 10.0)
        frustum(m, 0, 0, ya + 2.5 * S, yb, 1.9 * S, 0.8 * S, 8, "native_stone", rot=math.pi / 8, rng=rng)
        for frac in (0.18, 0.4, 0.7):
            y = ya + 2.5 * S + (yb - ya - 2.5 * S) * frac
            frustum(m, 0, 0, y, y + 1.6 * S, 2.1 * S * (1 - 0.5 * frac), 1.5 * S * (1 - 0.5 * frac), 8, "native_metal",
                    rot=math.pi / 8, rng=rng)
        frustum(m, 0, 0, yb, H, 0.8 * S, 0.0, 8, "native_stone", rot=math.pi / 8, rng=rng)
        frustum(m, 0, 0, yb - 3.0 * S, yb - 2.2 * S, 1.0 * S, 1.0 * S, 8, "native_glow", rot=math.pi / 8)
        return 0.1 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def make_pylons(seed):
    """Two huge tapering pylons with an arch and a hanging cable between them."""
    def build(f, p):
        rng = p.rng
        p.structure_pad(0.0, 0.0, 19.0, 19.0)
        top = 118.0
        for sx in (-1, 1):
            cx = sx * 12.0
            ribbed_box(p, cx, 0.0, 8.0, 8.0, -0.05, 3.0, ribs=4, rib_w=0.4, depth=0.3)
            ribbed_box(p, cx, 0.0, 5.2, 5.2, 3.0, 9.0, ribs=3, rib_w=0.4, depth=0.3)
            m = p.aerial
            sq_frustum(m, cx, 0, 9.0, 40.0, 2.6, 1.9, "native_stone", rng=rng)
            sq_frustum(m, cx, 0, 40.0, 90.0, 1.9, 1.2, "native_stone", rng=rng)
            sq_frustum(m, cx, 0, 90.0, top, 1.2, 0.45, "native_stone", rng=rng)
            for y, hw in ((24.0, 2.35), (52.0, 1.7), (78.0, 1.4), (100.0, 1.0)):
                sq_frustum(m, cx, 0, y, y + 2.2, hw + 0.45, hw + 0.2, "native_metal", rng=rng)
            for k in range(4):
                fin(m, cx, 0, k * math.pi / 2, 9.0, 9.0 + 26.0, 2.2, 8.0, 1.0, "native_stone")
            for side in (0, 2):
                seam_sq(m, cx, 0, 9.0, 40.0, 2.6, 1.9, side, 0.0, 0.14, 14.0, 39.0)
                seam_sq(m, cx, 0, 40.0, 90.0, 1.9, 1.2, side, 0.0, 0.12, 41.0, 88.0)
            frustum(m, cx, 0, top, top + 9.0, 0.5, 0.0, 6, "native_metal", rot=0.0, rng=rng)
        stairs(p, -12.0, 4.0, (0, 1), 5, 1.1, 3.0)
        p.lookouts.append((-12.0, 3.3, 3.0))
        # the arch above, the cable below
        arch = [(-12.0 + 24.0 * t, 92.0 + 14.0 * math.sin(math.pi * t), 0.0) for t in np.linspace(0.0, 1.0, 20)]
        sweep(p.aerial, arch, [2.0 - 0.8 * math.sin(math.pi * t) for t in np.linspace(0, 1, 20)], 6, "native_metal", rng=rng)
        seam = []
        for x in np.linspace(-9.0, 9.0, 10):
            sn = math.sin(math.pi * (x + 12.0) / 24.0)
            seam.append((x, 92.0 + 14.0 * sn + 0.9 * (2.0 - 0.8 * sn), 0.0))
        sweep(p.aerial, seam, [0.22] * 10, 4, "native_glow", caps=(False, False))
        cable = [(x, 62.0 - 9.0 * (1 - (x / 12.0) ** 2), 0.0) for x in np.linspace(-12.0, 12.0, 14)]
        sweep(p.aerial, cable, [0.7] * 14, 5, "native_metal", rng=rng)
        return 0.08 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def make_ring_gate(seed):
    """Two pylons and a huge ring standing between them, high enough to walk under."""
    def build(f, p):
        rng = p.rng
        p.structure_pad(0.0, 0.0, 24.0, 24.0)
        px, ring_r, ring_c = 19.5, 14.5, 20.5
        top = 104.0
        m = p.aerial
        for sx in (-1, 1):
            cx = sx * px
            ribbed_box(p, cx, 0.0, 6.4, 6.4, -0.05, 4.0, ribs=3, rib_w=0.4, depth=0.3)
            ribbed_box(p, cx, 0.0, 4.4, 4.4, 4.0, 10.0, ribs=3, rib_w=0.4, depth=0.28)
            sq_frustum(m, cx, 0, 10.0, 55.0, 2.2, 1.5, "native_stone", rng=rng)
            sq_frustum(m, cx, 0, 55.0, top, 1.5, 0.5, "native_stone", rng=rng)
            for y, hw in ((30.0, 1.9), (70.0, 1.2)):
                sq_frustum(m, cx, 0, y, y + 2.0, hw + 0.4, hw + 0.2, "native_metal", rng=rng)
            fin(m, cx, 0, 0.0 if sx < 0 else math.pi, 10.0, 34.0, 1.9, 7.0, 0.9, "native_stone")  # towards the gate
            frustum(m, cx, 0, top, top + 8.0, 0.4, 0.0, 6, "native_metal", rng=rng)
            seam_sq(m, cx, 0, 10.0, 55.0, 2.2, 1.5, 1, 0.0, 0.12, 14.0, 54.0)
            # braces from the pylon to the ring, and a spoke at ring height
            ang = math.radians(60)
            sweep(m, [(cx - sx * 1.2, 52.0, 0.0), (sx * ring_r * math.sin(ang), ring_c + ring_r * math.cos(ang), 0.0)],
                  [0.9, 0.9], 6, "native_metal", rng=rng)
            sweep(m, [(cx - sx * 1.2, ring_c, 0.0), (sx * (ring_r - 0.3), ring_c, 0.0)], [1.0, 1.0], 6, "native_metal",
                  rng=rng)
        pts = [(ring_r * math.sin(a), ring_c + ring_r * math.cos(a), 0.0) for a in np.linspace(0, 2 * math.pi, 36, endpoint=False)]
        sweep(m, pts, [1.9] * 36, 8, "native_stone", rot=math.pi / 8, closed=True, rng=rng)
        inner = [(x * (ring_r - 1.9) / ring_r, ring_c + (y - ring_c) * (ring_r - 1.9) / ring_r, z) for x, y, z in pts]
        sweep(m, inner, [0.22] * 36, 4, "native_glow", closed=True)
        stairs(p, px, 3.2, (0, 1), 7, 1.1, 3.0)
        p.lookouts.append((px, 2.7, 4.0))
        p.solid_box(0.0, 0.0, 14.0, 5.0, -0.05, 0.45, "native_stone", bevel=0.1)
        p.trim(0.0, 0.0, 12.0, 0.2, 0.45, 0.49, "native_glow")
        return 0.06 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def make_machine(seed):
    """A colossal machine half buried in a mound: a drum, a stack, gears and pipes. Walk up the mound."""
    def build(f, p):
        rng = p.rng
        base = 3.8
        h = f.blob(0.0, 0.0, 19.0, 19.0, 0.0, base, flat=0.55, warp=0.06, seed=seed)
        h = h + 0.1 * f.noise(seed + 1, 5.0, 2)
        p.pad(0.0, 0.0, 7.0, 7.0, base)
        y0 = base - 0.45
        m = p.aerial
        p.solid_frustum(-1.5, 1.0, y0, 10.5, 5.2, "native_stone", sides=8, taper=0.96)
        ribbed_box(p, 3.2, -4.0, 4.0, 3.2, y0, 8.0, ribs=3, rib_w=0.4, depth=0.3)
        p.solid_frustum(4.0, 3.5, y0, 9.0, 2.2, "native_metal", sides=8, taper=0.92)
        # above the collision
        frustum(m, -1.5, 1.0, 10.5, 24.0, 5.0, 7.0, 8, "native_stone", rng=rng)
        frustum(m, -1.5, 1.0, 24.0, 30.0, 7.0, 3.6, 8, "native_metal", rng=rng)
        frustum(m, -1.5, 1.0, 30.0, 52.0, 3.6, 1.8, 8, "native_stone", rng=rng)
        frustum(m, -1.5, 1.0, 52.0, 68.0, 1.8, 0.0, 8, "native_metal", rng=rng)
        gear(m, -1.5, 36.0, 1.0, 11.0, 18, 2.2, 1.6, "native_metal", "y", rng)
        gear(m, -1.5, 40.5, 1.0, 8.0, 14, 1.6, 1.2, "native_stone", "y", rng)
        frustum(m, 4.0, 3.5, 9.0, 34.0, 2.2, 1.9, 8, "native_metal", rng=rng)
        frustum(m, 4.0, 3.5, 34.0, 62.0, 1.9, 1.5, 8, "native_stone", rng=rng)
        frustum(m, 4.0, 3.5, 62.0, 63.2, 2.2, 2.2, 8, "native_glow")
        frustum(m, 4.0, 3.5, 63.2, 70.0, 1.5, 0.9, 8, "native_metal", rng=rng)
        for k in range(6):  # buttress fins round the drum
            fin(m, -1.5, 1.0, k * math.pi / 3 + 0.3, 10.5, 22.0, 5.0, 10.5, 1.0, "native_stone")
        for a_, (ox, oz) in enumerate(((-16.0, 6.0), (2.0, -16.0), (14.0, -6.0))):
            path = []
            for t in np.linspace(0.0, 1.0, 9):
                x = ox + (-1.5 - ox) * t
                z = oz + (1.0 - oz) * t
                y = -0.4 + (15.0 + 3 * a_) * t ** 2.2
                path.append((x, y, z))
            sweep(m, path, [1.5 - 0.1 * a_] * 9, 6, "native_metal", rng=rng)
        return h * f.window(3.0)
    return build


def make_arch(seed):
    """A tall pointed arch standing on two stepped legs."""
    def build(f, p):
        rng = p.rng
        p.structure_pad(0.0, 0.0, 14.0, 14.0)
        for sx in (-1, 1):
            cx = sx * 9.5
            ribbed_box(p, cx, 0.0, 7.0, 7.0, -0.05, 3.5, ribs=3, rib_w=0.4, depth=0.3)
            ribbed_box(p, cx, 0.0, 4.6, 4.6, 3.5, 10.0, ribs=3, rib_w=0.4, depth=0.28)
        stairs(p, -9.5, 3.5, (0, 1), 6, 1.2, 3.0)
        p.lookouts.append((-9.5, 3.0, 3.5))
        path = []
        a, b, y0 = 9.5, 52.0, 10.0
        for t in np.linspace(0.0, 1.0, 26):
            ang = math.pi * t
            path.append((-a * math.cos(ang), y0 + b * math.sin(ang) ** 0.9, 0.0))
        radii = [2.4 - 0.9 * math.sin(math.pi * t) for t in np.linspace(0, 1, 26)]
        sweep(p.aerial, path, radii, 6, "native_stone", rot=math.pi / 6, rng=rng)
        seam = [(x, y, 0.92 * radii[i]) for i, (x, y, z) in enumerate(path) if 2 <= i < len(path) - 2]
        sweep(p.aerial, seam, [0.2] * len(seam), 4, "native_glow", caps=(False, False))
        for sx in (-1, 1):
            for k in range(2):
                fin(p.aerial, sx * 9.5, 0.0, (math.pi / 2 if k else -math.pi / 2), 10.0, 30.0, 2.0, 6.5, 0.9, "native_stone")
        return 0.08 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


# -- giant bones ------------------------------------------------------------------------------------------

def bone_colour(p, t):
    return (1.0, 0.97, 0.9)


def make_ribcage(seed, w, d, n, spacing, span, height, spine_x, tip_max=2.9):
    """Rows of huge curved ribs rising from a row of vertebrae: walk under them. Collision only on the
    vertebrae (bone stumps)."""
    def build(f, p):
        rng = p.rng
        zs = [(i - (n - 1) / 2) * spacing for i in range(n)]

        def late(f_, h_):
            for i, z in enumerate(zs):
                shrink = math.sin(math.pi * (i + 0.6) / (n + 0.2)) ** 0.5
                a = span * 0.5 * (0.55 + 0.45 * shrink)
                b = height * (0.5 + 0.5 * shrink)
                bottom, top = p.stump(f_, h_, spine_x, z, 2.1, 2.1, 1.7, "bone")
                p.stump(f_, h_, spine_x, z + spacing / 2, 1.3, 1.3, 1.0, "bone") if i < n - 1 else None
                phi_max = rng.uniform(2.3, tip_max)
                path = []
                for t in np.linspace(0.0, 1.0, 14):
                    phi = phi_max * t
                    path.append((spine_x + a * (1 - math.cos(phi)), top - 0.6 + b * math.sin(phi), z + 0.35 * math.sin(phi * 2)))
                radii = [0.95 - 0.78 * t for t in np.linspace(0.0, 1.0, 14)]
                sweep(p.aerial, path, radii, 5, "bone", rot=0.3, rng=rng,
                      col_fn=lambda q, t: (1.0 - 0.18 * t, 0.97 - 0.2 * t, 0.9 - 0.25 * t))
        p.late.append(late)
        return 0.14 * f.noise(seed, 7.0, 2) * f.window(2.5)
    return build


def make_tusks(seed):
    """A pair of colossal curved tusks rising from a mound of bone."""
    def build(f, p):
        rng = p.rng

        def late(f_, h_):
            for sx in (-1, 1):
                x0 = sx * 3.4
                bottom, top = p.stump(f_, h_, x0, 0.0, 3.4, 3.4, 2.4, "bone")
                p0 = np.array([x0, top - 0.8, 0.0])
                p1 = np.array([x0 * 1.05, top + 15.0, 0.0])
                p2 = np.array([-x0 * 1.15, top + 23.0, 0.0])
                path = []
                for t in np.linspace(0.0, 1.0, 14):
                    q = (1 - t) ** 2 * p0 + 2 * (1 - t) * t * p1 + t * t * p2
                    path.append((q[0], q[1], q[2] + 0.8 * math.sin(math.pi * t)))
                radii = [1.5 * (1 - t) + 0.08 for t in np.linspace(0, 1, 14)]
                sweep(p.aerial, path, radii, 6, "bone", rot=0.2, rng=rng,
                      col_fn=lambda q, t: (1.0 - 0.2 * t, 0.97 - 0.2 * t, 0.9 - 0.3 * t))
            p.stump(f_, h_, 0.0, 4.6, 2.2, 1.6, 1.1, "bone")
            p.stump(f_, h_, 1.0, -5.0, 1.8, 1.8, 0.9, "bone")
        p.late.append(late)
        return 0.14 * f.noise(seed, 7.0, 2) * f.window(2.5)
    return build


# -- fallen pipes and cables -------------------------------------------------------------------------------

def pipe_run(p, axis, c, lo, hi, cy, R, mat="native_metal", flanges=(), sides=8):
    """A straight pipe of radius R along `axis` ("x" or "z") at the other coordinate c, from lo to hi, centred
    at height cy. Its collision box is the bounding box, the mesh an octagon inside it."""
    if axis == "x":
        box = [round(v, 3) for v in ((lo + hi) / 2, cy, c, hi - lo, 2 * R, 2 * R)]
        pts = [(lo, cy, c), (hi, cy, c)]
    else:
        box = [round(v, 3) for v in (c, cy, (lo + hi) / 2, 2 * R, 2 * R, hi - lo)]
        pts = [(c, cy, lo), (c, cy, hi)]
    p.boxes.append(box)
    sweep(p.solid, pts, [R, R], sides, mat, rng=p.rng)
    for s_ in flanges:
        if axis == "x":
            p.trim(s_, c, 0.5, 2 * R + 0.08, cy - R + 0.05, cy + R + 0.05 - 0.1, "native_stone")
        else:
            p.trim(c, s_, 2 * R + 0.08, 0.5, cy - R + 0.05, cy + R + 0.05 - 0.1, "native_stone")
    return box


def make_pipe_lying(seed, R=1.55, dune=2.7):
    """A fallen cable the width of a road, lying across the piece. A dune on one side leads up onto it."""
    def build(f, p):
        rng = p.rng
        top = 2 * R - 0.05
        cy = R - 0.05
        pipe_run(p, "x", 0.0, -13.5, 13.5, cy, R, flanges=(-9.0, -3.0, 3.0, 9.0))
        p.lookouts.append((0.0, 0.0, round(top, 3)))
        # a long dune climbs to the pipe from the north; it falls away more steeply (under the pipe) to the south
        ramp = np.where(f.Z <= -R, dune * smoothstep((f.Z + 9.7) / (9.7 - R)),
                        dune * (1.0 - smoothstep((f.Z + R) / 6.5)))
        return ramp * smoothstep(f.ex / 7.0)
    return build


def make_pipe_arch(seed, R=1.8, cy=5.4):
    """A cable raised on two pylons: walk under it."""
    def build(f, p):
        rng = p.rng
        p.structure_pad(0.0, 0.0, 14.0, 9.0)
        lo, hi = -13.5, 13.5
        pipe_run(p, "x", 0.0, lo, hi, cy, R, flanges=(-9.5, 0.0, 9.5))
        for x in (-9.5, 9.5):
            ribbed_box(p, x, 0.0, 3.4, 3.4, -0.05, cy - R, ribs=3, rib_w=0.4, depth=0.25)
        return 0.05 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def make_pipe_bend(seed, R=1.5):
    """A fallen cable with a right-angle bend (an L), lying on the ground."""
    def build(f, p):
        rng = p.rng
        p.structure_pad(0.0, 0.0, 14.0, 14.0)
        cy = R - 0.05
        pipe_run(p, "x", -8.0, -13.5, 6.5, cy, R, flanges=(-10.0, -3.0))
        p.solid_box(8.0, -8.0, 2 * R + 0.6, 2 * R + 0.6, -0.05, 2 * R, "native_metal", bevel=0.35)
        pipe_run(p, "z", 8.0, -6.0, 13.5, cy, R, flanges=(-1.0, 6.0, 11.5))
        return 0.06 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


# -- monoliths ----------------------------------------------------------------------------------------------

def make_monoliths(seed, towers, rocks=()):
    """Rock towers (cx, cz, a, b, height, lean x, lean z) on gentle ground, plus ordinary rocks."""
    def build(f, p):
        for cx, cz, a, b, height, lx, lz in towers:
            p.monolith(cx, cz, a, b, height, "rock", 8.0, (lx, lz))
        for r in rocks:
            p.rock(*r)
        return 0.1 * f.noise(seed, 6.0, 2) * f.window(2.5)
    return build


# ---------------------------------------------------------------------------------------------------------
# The catalogue
# ---------------------------------------------------------------------------------------------------------

SPECS = []  # dicts: id, size, weight, tags, build, level


def add(pid, size, weight, tags, build, level=None):
    SPECS.append({"id": pid, "size": size, "weight": weight, "tags": tags, "build": build, "level": level})


def catalogue():
    # --- 1x1: mostly flat, only gentle irregular relief ---
    for n, (amp, scale) in enumerate(((0.04, 6.0), (0.05, 8.0), (0.07, 5.0))):
        add("flat_1x1_%s" % "abc"[n], (1, 1), 6.0 - n * 0.5, ["terrain"], gentle(101 + n, amp, scale))
    swells = ((0.18, 5.5, 1.8, 20), (0.22, 7.0, 1.3, 110), (0.26, 4.5, 2.2, 60), (0.30, 8.0, 1.5, 150),
              (0.2, 6.0, 2.0, 95), (0.28, 5.0, 1.2, 30))
    for n, (amp, scale, stretch, angle) in enumerate(swells):
        add("swell_1x1_%s" % "abcdef"[n], (1, 1), 3.0, ["terrain"], gentle(111 + n, amp, scale, 3, 2.0, stretch, angle))
    knolls = ((-2.1, 1.4, 3.6, 2.4, 25, 0.7), (2.4, -1.8, 3.0, 3.8, -40, 0.55), (0.9, 2.6, 3.2, 2.0, 70, 0.75),
              (-2.6, -1.9, 2.6, 3.4, 130, 0.6))
    for n, (cx, cz, rx, rz, ang, hh) in enumerate(knolls):
        add("knoll_1x1_%s" % "abcd"[n], (1, 1), 1.5, ["terrain"], knoll(121 + n, cx, cz, rx, rz, ang, hh))
    dips = ((1.8, -1.6, 3.2, 2.6, -20, -0.5), (-2.0, -2.2, 2.8, 3.6, 50, -0.6), (-0.5, 2.0, 3.8, 2.4, 10, -0.45))
    for n, (cx, cz, rx, rz, ang, hh) in enumerate(dips):
        add("dip_1x1_%s" % "abc"[n], (1, 1), 1.5, ["terrain"], knoll(131 + n, cx, cz, rx, rz, ang, hh))
    add("rise_1x1_a", (1, 1), 1.0, ["terrain"], knoll(141, -1.0, 0.6, 6.0, 1.8, 30, 0.6))
    add("rise_1x1_b", (1, 1), 1.0, ["terrain"], knoll(142, 1.2, -0.8, 5.5, 1.7, -50, 0.5))
    add("rocks_1x1_a", (1, 1), 1.0, ["terrain", "rocks"],
        relief(151, 2, 2.5, 3.5, 0.15, 0.3, rocks=((-1.9, 1.5, 2.8, 2.2, 1.5), (1.6, -1.6, 1.4, 1.2, 0.7),
                                                   (1.9, 2.2, 0.9, 0.8, 0.45))))
    add("rocks_1x1_b", (1, 1), 1.0, ["terrain", "rocks"],
        relief(152, 2, 2.5, 3.5, 0.15, 0.3, rocks=((0.8, -0.5, 3.6, 2.6, 2.0), (-2.2, 2.0, 1.1, 1.0, 0.6))))
    add("rocks_1x1_c", (1, 1), 1.0, ["terrain", "rocks"],
        relief(153, 2, 2.5, 3.5, 0.15, 0.3, rocks=((-2.2, -1.0, 1.6, 1.3, 0.9), (0.4, 1.6, 1.2, 1.4, 0.7),
                                                   (2.0, -1.5, 1.0, 1.0, 0.5))))
    add("rocks_1x1_d", (1, 1), 1.0, ["terrain", "rocks"],
        relief(154, 2, 2.5, 3.5, 0.15, 0.3, rocks=((-1.0, 0.2, 4.2, 1.6, 0.9), (2.0, 2.0, 1.8, 1.8, 0.6))))

    # --- 1x2 ---
    add("swell_1x2_a", (1, 2), 2.5, ["terrain"], gentle(211, 0.28, 7.0, 3, 2.0, 1.8, 80))
    add("swell_1x2_b", (1, 2), 2.5, ["terrain"], gentle(212, 0.22, 5.5, 3, 2.0, 1.4, 20))
    add("ridge_1x2_a", (1, 2), 1.2, ["terrain"], hill(213, [(-0.8, -2.5, 3.2, 9.0, 12, 1.3, 0.0), (1.2, 6.0, 2.6, 3.0, 40, 0.6, 0.0)]))
    add("gully_1x2_a", (1, 2), 1.2, ["terrain"], hill(214, [(0.7, 0.5, 2.2, 8.5, -15, -0.7, 0.0)], noise=0.08))
    add("rocks_1x2_a", (1, 2), 1.0, ["terrain", "rocks"],
        relief(215, 3, 2.5, 4.0, 0.2, 0.45, rocks=((-1.2, -3.5, 3.0, 2.4, 1.6), (1.5, 2.5, 1.6, 1.4, 0.8),
                                                   (-1.0, 6.0, 1.2, 1.3, 0.6))))

    # --- 2x2 ---
    add("swell_2x2_a", (2, 2), 2.0, ["terrain"], gentle(311, 0.30, 8.0, 3, 2.5, 1.5, 40))
    add("swell_2x2_b", (2, 2), 2.0, ["terrain"], relief(312, 6, 3.5, 6.0, 0.2, 0.55, noise=0.1))
    add("hill_2x2_a", (2, 2), 1.0, ["terrain"], hill(313, [(2.5, -1.5, 7.5, 6.5, 30, 2.3, 0.1), (-6.0, 5.0, 3.5, 3.0, 0, 0.7, 0.0)]))
    add("hill_2x2_b", (2, 2), 1.0, ["terrain"], hill(314, [(-2.0, 2.5, 6.0, 7.5, -20, 2.0, 0.1), (5.0, -4.0, 4.5, 3.0, 40, 0.9, 0.0)],
                                                   free_rocks=((6.5, 4.5, 1.8, 1.6, 0.9),)))
    add("bluff_2x2_a", (2, 2), 0.8, ["terrain"], bluff(315, -1.5, -2.8, 3.0, 2.6, 1.5, "+z"))
    add("bluff_2x2_b", (2, 2), 0.8, ["terrain"], bluff(316, 1.2, 2.0, 2.4, 3.2, 1.3, "-x"))
    add("rocks_2x2_a", (2, 2), 0.8, ["terrain", "rocks"],
        relief(317, 4, 3.5, 6.0, 0.2, 0.45, rocks=((-4.5, 3.0, 4.0, 3.0, 2.2), (3.5, -3.8, 3.2, 3.6, 2.8), (5.0, 4.5, 2.0, 2.2, 1.2),
                                                   (-3.0, -4.2, 2.4, 2.0, 1.5), (0.5, 0.2, 1.6, 1.4, 0.9))))
    add("rocks_2x2_b", (2, 2), 0.8, ["terrain", "rocks"],
        relief(318, 4, 3.5, 6.0, 0.2, 0.45, rocks=((2.0, 2.0, 5.0, 3.0, 2.4), (-5.0, -2.0, 2.2, 3.4, 1.8), (-1.0, 5.5, 1.6, 1.4, 0.8),
                                                   (4.8, -5.2, 1.4, 1.2, 0.7), (-4.0, 4.8, 1.0, 1.0, 0.5))))

    # --- 2x3 (two blocks wide along x, three deep along z) ---
    add("swell_2x3_a", (2, 3), 1.5, ["terrain"], relief(411, 8, 3.5, 6.5, 0.2, 0.55, noise=0.1))
    add("hill_2x3_a", (2, 3), 0.8, ["terrain"], hill(412, [(-1.5, 3.5, 6.0, 10.0, 15, 2.7, 0.1), (5.0, -8.0, 4.0, 3.5, 0, 0.9, 0.0)]))
    add("rocks_2x3_a", (2, 3), 0.7, ["terrain", "rocks"],
        relief(413, 6, 3.5, 6.5, 0.2, 0.45, rocks=((-5.0, -6.0, 3.6, 3.0, 2.0), (4.0, 1.0, 4.4, 2.8, 2.4), (-2.0, 8.0, 2.0, 2.2, 1.2),
                                                   (6.0, 9.0, 1.4, 1.4, 0.8), (-6.5, 2.5, 1.2, 1.2, 0.6))))

    # --- 3x3 ---
    add("swell_3x3_a", (3, 3), 1.2, ["terrain"], relief(511, 11, 4.0, 7.5, 0.25, 0.7, noise=0.12))
    add("hill_3x3_a", (3, 3), 0.6, ["terrain"], hill(512, [(-3.0, 2.5, 12.0, 10.0, -25, 4.0, 0.1), (7.0, -6.0, 5.0, 4.0, 0, 1.1, 0.0)],
                                                   free_rocks=((-3.0, 2.5, 2.2, 1.8, 1.0),)))
    add("hills_3x3_b", (3, 3), 0.6, ["terrain"], hill(513, [(-6.0, -3.0, 8.5, 7.0, 20, 2.9, 0.1), (7.0, 5.0, 7.0, 6.0, -30, 2.4, 0.1)]))
    add("rocks_3x3_a", (3, 3), 0.5, ["terrain", "rocks"],
        relief(514, 7, 4.0, 7.0, 0.25, 0.55, rocks=((-5.0, -4.0, 5.0, 3.6, 2.8), (6.0, 2.0, 3.4, 3.0, 2.0), (-2.0, 7.0, 2.6, 2.4, 1.4),
                                                    (4.0, -8.0, 2.0, 1.8, 1.0), (-9.0, 4.0, 1.4, 1.4, 0.8),
                                                    (9.5, 9.0, 1.2, 1.2, 0.6))))

    # --- 3x4 (three along x, four along z) ---
    add("hill_3x4_a", (3, 4), 0.5, ["terrain"], hill(611, [(1.0, -3.0, 8.5, 15.0, 20, 3.3, 0.1), (-5.0, 13.0, 6.0, 5.0, 0, 1.5, 0.0)]))
    add("swell_3x4_a", (3, 4), 1.0, ["terrain"], relief(612, 14, 4.0, 7.5, 0.25, 0.7, noise=0.12))

    # --- 4x4 and 5x5 ---
    add("hill_4x4_a", (4, 4), 0.35, ["terrain"], hill(711, [(-3.0, 2.0, 14.5, 12.5, 30, 5.0, 0.1), (10.0, -9.0, 6.0, 5.0, 0, 1.6, 0.0)],
                                                    fade=3.0, free_rocks=((-3.0, 2.0, 2.2, 1.8, 1.2),)))
    add("rolling_4x4_a", (4, 4), 0.5, ["terrain"], relief(712, 16, 4.5, 8.5, 0.3, 0.9, noise=0.12))
    add("rolling_5x5_a", (5, 5), 0.3, ["terrain"], relief(811, 24, 5.0, 9.0, 0.3, 1.0, noise=0.12))
    add("hill_5x5_a", (5, 5), 0.2, ["terrain"], hill(812, [(3.0, -3.0, 17.0, 14.0, -25, 6.2, 0.1), (-14.0, 13.0, 8.0, 7.0, 0, 2.0, 0.0),
                                                           (16.0, 15.0, 6.0, 5.0, 30, 1.2, 0.0)], fade=3.0,
                                                   free_rocks=((3.0, -3.0, 2.4, 2.0, 1.3),)))

    # --- water ---
    add("pond_1x1_a", (1, 1), 1.0, ["water"],
        water(901, -0.3, [(0.5, -0.4, 2.3, 1.8, 25)], 0.6, 1.8, 2.0, reeds=7, stones=2), level=-0.3)
    add("pond_1x1_b", (1, 1), 1.0, ["water"],
        water(902, -0.3, [(-0.5, 0.6, 1.8, 2.3, -30)], 0.6, 1.8, 2.0, reeds=7, stones=2), level=-0.3)
    add("pond_1x2_a", (1, 2), 1.0, ["water"],
        water(903, -0.35, [(0.3, -3.0, 1.8, 3.4, 12), (-0.5, 4.0, 1.5, 1.3, 0)], 0.7, 2.2, 2.2, reeds=12, stones=3), level=-0.35)
    add("pond_2x2_a", (2, 2), 1.0, ["water"],
        water(904, -0.4, [(-1.5, 1.0, 5.0, 3.6, 20), (3.0, -2.5, 3.0, 2.4, -30)], 1.0, 3.0, 3.2, reeds=18, stones=5), level=-0.4)
    add("pond_2x2_b", (2, 2), 1.0, ["water"],
        water(905, -0.35, [(1.2, 0.8, 4.4, 5.2, -40), (-3.5, -3.0, 2.6, 2.2, 0)], 1.0, 3.0, 3.2, reeds=18, stones=5), level=-0.35)
    add("pond_2x3_a", (2, 3), 0.8, ["water"],
        water(906, -0.4, [(-2.0, -5.0, 4.0, 5.0, 25), (3.0, 3.0, 4.5, 3.5, -20), (-4.0, 8.0, 2.4, 2.0, 0)], 0.9, 3.4, 3.2,
              reeds=24, stones=6), level=-0.4)
    add("lake_3x3_a", (3, 3), 0.7, ["water"],
        water(907, -0.5, [(0.0, 0.5, 9.0, 7.0, 15), (-5.5, -5.5, 4.0, 3.5, 0), (6.0, 5.0, 4.0, 3.0, 30)], 1.3, 4.0, 4.0,
              reeds=30, stones=8), level=-0.5)
    add("lake_3x4_a", (3, 4), 0.6, ["water"],
        water(908, -0.5, [(-1.0, -4.0, 7.0, 8.0, 15), (2.0, 7.0, 6.5, 6.0, -30), (-7.0, 12.0, 3.5, 3.0, 0)], 1.3, 4.0, 4.0,
              islands=[(1.0, 2.0, 6.0, 5.0, 20, 0.5)], reeds=34, stones=8), level=-0.5)
    add("lake_4x4_islet", (4, 4), 0.5, ["water"],
        water(909, -0.5, [(0.0, 0.0, 13.0, 11.0, 20), (-9.0, 8.0, 5.0, 4.0, 0), (10.0, -9.0, 5.0, 4.5, 30)], 1.3, 4.5, 4.5,
              islands=[(2.0, -1.0, 7.5, 6.0, 20, 0.7), (-7.0, 6.0, 5.5, 4.5, 0, 0.4)], reeds=44, stones=10), level=-0.5)
    add("lake_5x5_islets", (5, 5), 0.4, ["water"],
        water(910, -0.5, [(0.0, 0.0, 18.0, 15.0, 35), (-14.0, 12.0, 7.0, 6.0, 0), (15.0, -14.0, 7.0, 5.5, 20), (-17.0, -11.0, 5.0, 4.0, 0)],
              1.3, 5.0, 5.0, islands=[(4.0, 2.0, 8.0, 6.5, 30, 0.8), (-8.0, -5.0, 6.4, 5.6, 0, 0.5), (9.0, -8.0, 5.2, 4.6, 40, 0.4)],
              reeds=60, stones=12), level=-0.5)

    # --- structures of the natives: old, dark, tall ---
    add("tower_alien_1x1_a", (1, 1), 1.0, ["structure"], make_tower_piece(1001, 0.6, -0.4, 2, 1.2, 12, 0, crown_h=14.0))
    add("tower_alien_1x1_b", (1, 1), 1.0, ["structure"], make_tower_piece(1002, -0.5, 0.5, 2, 1.2, 9, 2, crown_h=11.0))
    add("tower_alien_2x2_a", (2, 2), 0.9, ["structure"],
        make_pylon_tower_piece(1003, 1.0, -1.0, 3, 1.3, 16, 1, [(-6.0, -2.0, 2.6), (6.8, 4.5, 3.2), (-3.0, 7.0, 2.0)]))
    add("tower_alien_2x2_b", (2, 2), 0.7, ["structure"], make_tower_piece(1014, 0.0, 0.0, 3, 1.5, 16, 3, crown_h=26.0))
    add("tower_alien_3x3_a", (3, 3), 0.6, ["structure"], make_citadel(1004))
    add("tower_alien_3x3_b", (3, 3), 0.5, ["structure"], make_tower_piece(1015, 0.0, 0.0, 5, 1.5, 20, 1, crown_h=44.0))
    add("tower_ruined_2x2_a", (2, 2), 0.9, ["structure"], make_ruined_tower(1005, -0.8, 0.6, 3, 1.3, 7, 3, 9))
    add("tower_base_1x1_a", (1, 1), 1.0, ["structure"], make_tower_base(1006, 0.4, -0.3, 6.0, 0, 3))
    add("tower_base_2x2_a", (2, 2), 0.8, ["structure"], make_tower_base(1007, -1.5, 1.5, 7.5, 0, 7))
    add("obelisk_1x1_a", (1, 1), 1.0, ["structure"], make_obelisk(1008, -0.4, -0.8))
    add("obelisk_fallen_1x1_a", (1, 1), 0.8, ["structure"], make_obelisk(1009, 0.3, -2.4, fallen=True))
    add("ruins_walls_1x1_a", (1, 1), 1.0, ["structure"],
        make_walls(1010, [("x", -1.0, -3.2, 3.0, 0.9, 5), ("z", 3.0, -1.0, 3.6, 0.9, 3)]))
    add("ruins_walls_1x1_b", (1, 1), 1.0, ["structure"],
        make_walls(1011, [("z", -2.5, -3.5, 2.5, 0.9, 4), ("x", 2.5, -2.5, 3.0, 0.9, 3)]))
    add("ruins_court_2x2_a", (2, 2), 0.8, ["structure"], make_court(1012))
    add("ruins_3x3_a", (3, 3), 0.6, ["structure"], make_ruins_3x3(1013))

    # --- megastructures: only the foot has collision, the rest is a mesh 60-200 m high ---
    add("mega_spire_3x3_a", (3, 3), 0.35, ["structure", "mega"], make_spire(1101, 1.0, 92.0))
    add("mega_spire_5x5_b", (5, 5), 0.2, ["structure", "mega"], make_spire(1102, 1.5, 190.0))
    add("mega_pylons_4x4_a", (4, 4), 0.25, ["structure", "mega"], make_pylons(1103))
    add("mega_ring_gate_5x5_a", (5, 5), 0.2, ["structure", "mega"], make_ring_gate(1104))
    add("mega_machine_4x4_a", (4, 4), 0.25, ["structure", "mega"], make_machine(1105))
    add("mega_arch_3x3_a", (3, 3), 0.3, ["structure", "mega"], make_arch(1106))

    # --- giant natural forms and fallen cables ---
    add("monolith_2x2_a", (2, 2), 0.5, ["terrain", "rocks"],
        make_monoliths(1201, [(1.0, -1.0, 4.6, 4.2, 30.0, 1.2, 0.5)], rocks=((-6.0, 5.5, 2.4, 2.0, 1.2), (6.5, 5.5, 1.6, 1.4, 0.8))))
    add("monolith_2x2_b", (2, 2), 0.4, ["terrain", "rocks"],
        make_monoliths(1202, [(-4.2, -2.0, 3.4, 3.2, 19.0, -0.6, 0.8), (4.6, 3.0, 3.6, 3.4, 26.0, 0.9, -0.6)]))
    add("monolith_3x3_c", (3, 3), 0.4, ["terrain", "rocks"],
        make_monoliths(1203, [(-6.0, -6.0, 3.8, 3.4, 16.0, 0.5, 0.5), (6.5, -3.0, 4.4, 4.0, 34.0, -0.8, 1.0),
                              (0.0, 7.5, 3.2, 3.0, 22.0, 0.8, -0.4)], rocks=((-8.0, 8.0, 2.0, 1.8, 1.0),)))
    add("cliff_3x2_a", (3, 2), 0.4, ["terrain", "rocks"],
        make_monoliths(1204, [(-2.0, -1.0, 9.0, 3.6, 36.0, 1.5, 0.8), (9.5, 1.5, 3.2, 3.2, 22.0, 0.4, -0.4)]))
    add("cliff_3x3_b", (3, 3), 0.35, ["terrain", "rocks"],
        make_monoliths(1205, [(-4.0, -6.5, 10.0, 3.6, 28.0, 1.2, 0.4), (6.0, 6.0, 3.6, 8.0, 38.0, -0.9, -0.8)]))
    add("bones_ribs_2x2_a", (2, 2), 0.45, ["terrain"], make_ribcage(1301, 2, 2, 5, 3.6, 14.0, 11.0, -7.2))
    add("bones_ribs_3x3_a", (3, 3), 0.35, ["terrain"], make_ribcage(1302, 3, 3, 7, 3.6, 22.0, 17.0, -11.0))
    add("bones_tusks_2x2_a", (2, 2), 0.4, ["terrain"], make_tusks(1303))
    add("pipe_lying_3x2_a", (3, 2), 0.5, ["terrain"], make_pipe_lying(1401))
    add("pipe_arch_3x2_a", (3, 2), 0.4, ["terrain"], make_pipe_arch(1402))
    add("pipe_bend_3x3_a", (3, 3), 0.4, ["terrain"], make_pipe_bend(1403))
    add("rocks_2x2_c", (2, 2), 0.6, ["terrain", "rocks"],
        relief(319, 3, 3.5, 6.0, 0.2, 0.45, rocks=((-3.5, 3.5, 6.0, 5.0, 5.5), (5.0, -3.0, 3.6, 3.4, 3.4), (-5.5, -5.5, 2.2, 2.0, 1.5),
                                                    (4.5, 6.0, 1.8, 1.6, 0.9))))
    add("rocks_3x3_b", (3, 3), 0.45, ["terrain", "rocks"],
        relief(515, 6, 4.0, 7.0, 0.25, 0.55, rocks=((-6.0, 4.0, 7.0, 5.0, 7.5), (6.0, -6.0, 4.4, 4.0, 4.6), (8.0, 8.0, 2.4, 2.2, 1.6),
                                                     (-9.0, -8.0, 2.8, 2.4, 2.0), (0.0, -2.0, 1.4, 1.2, 0.8))))


# ---------------------------------------------------------------------------------------------------------
# Building a piece and checking it against the contract
# ---------------------------------------------------------------------------------------------------------

def build_piece(spec):
    f = Field(*spec["size"])
    pid = spec["id"]
    props = Props(zlib.crc32(pid.encode()) % 100000)
    props.half = (spec["size"][0] * 5.0, spec["size"][1] * 5.0)
    h = np.array(spec["build"](f, props), dtype=float)
    apply_pads(f, h, props)
    h[f.border] = 0.0
    h = np.round(h, 3) + 0.0  # + 0.0 turns -0.0 into 0.0
    for late in props.late:
        late(f, h)
    ground = ground_fn(h, f.w, f.d)
    weather(props.solid, ground, props.seed, 0.5)
    weather(props.aerial, ground, props.seed + 7, 0.4)
    weather(props.decor, ground, props.seed + 13, 0.4)
    return f, h, props


def face_gradients(h):
    """Gradient magnitude (rise over run) of the two triangles of every cell, as arrays [cell j, cell i]."""
    a, b = h[:-1, :-1], h[:-1, 1:]
    d, c = h[1:, :-1], h[1:, 1:]
    return np.hypot(c - d, d - a), np.hypot(b - a, c - b)  # triangles (A, D, C) and (A, C, B)


def box_cells(size, boxes, res):
    """For every box the slice of a grid of `res` metres it covers: (j0, j1, i0, i1), rounded outwards."""
    w, d = size
    out = []
    for cx, cy, cz, sx, sy, sz in boxes:
        i0 = int(math.floor((cx - sx / 2 + w * 5) / res + 0.02))
        i1 = int(math.ceil((cx + sx / 2 + w * 5) / res - 0.02))
        j0 = int(math.floor((cz - sz / 2 + d * 5) / res + 0.02))
        j1 = int(math.ceil((cz + sz / 2 + d * 5) / res - 0.02))
        out.append((j0, j1, i0, i1))
    return out


def walkable_connected(h, boxes, size):
    """True if all border cells are walkable (not too steep, not behind a tall box) and connected to each other
    through walkable cells, 4-connected."""
    g1, g2 = face_gradients(h)
    ok = (g1 <= MAX_FACE_GRADIENT) & (g2 <= MAX_FACE_GRADIENT)
    ground = np.maximum.reduce([h[:-1, :-1], h[:-1, 1:], h[1:, :-1], h[1:, 1:]])
    for box, (j0, j1, i0, i1) in zip(boxes, box_cells(size, boxes, 1.0)):
        sub = ground[j0:j1, i0:i1]
        blocked = (box[1] + box[4] / 2) - sub > 0.55  # a step of up to half a metre can be climbed
        ok[j0:j1, i0:i1] &= ~blocked
    nz, nx = ok.shape
    border = [(j, i) for j in range(nz) for i in range(nx) if j in (0, nz - 1) or i in (0, nx - 1)]
    if not all(ok[c] for c in border):
        return False
    seen = {border[0]}
    stack = [border[0]]
    while stack:
        j, i = stack.pop()
        for dj, di in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (j + dj, i + di)
            if 0 <= n[0] < nz and 0 <= n[1] < nx and ok[n] and n not in seen:
                seen.add(n)
                stack.append(n)
    return all(c in seen for c in border)


def climb_reaches(h, boxes, size, goals):
    """True if every goal (x, z, height) can be reached from the ground on foot, stepping up at most
    MAX_STEP at a time (on a 10 cm grid of the highest of the terrain and the boxes)."""
    w, d = size
    res = 0.1
    nx, nz = int(round(w * 10 / res)), int(round(d * 10 / res))
    xs = (np.arange(nx) + 0.5) * res - w * 5
    zs = (np.arange(nz) + 0.5) * res - d * 5
    ii = np.clip(np.floor(xs + w * 5).astype(int), 0, w * 10 - 1)
    jj = np.clip(np.floor(zs + d * 5).astype(int), 0, d * 10 - 1)
    height = h[np.ix_(jj, ii)].copy()
    for box, (j0, j1, i0, i1) in zip(boxes, box_cells(size, boxes, res)):
        height[j0:j1, i0:i1] = np.maximum(height[j0:j1, i0:i1], box[1] + box[4] / 2)
    start = (0, 0)
    seen = np.zeros_like(height, bool)
    seen[start] = True
    queue = deque([start])
    while queue:
        j, i = queue.popleft()
        for dj, di in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            b = (j + dj, i + di)
            if 0 <= b[0] < nz and 0 <= b[1] < nx and not seen[b] and height[b] - height[j, i] <= MAX_STEP + 0.02:
                seen[b] = True
                queue.append(b)
    for gx, gz, gh in goals:
        j, i = int((gz + d * 5) / res), int((gx + w * 5) / res)
        if not (seen[j, i] and abs(height[j, i] - gh) < 0.05):
            return False
    return True


def validate(spec, f, h, props, problems):
    pid, size = spec["id"], spec["size"]
    w, d = size
    nx, nz = w * 10 + 1, d * 10 + 1
    if h.shape != (nz, nx):
        problems.append("%s: bad shape %s" % (pid, h.shape))
        return 0.0, 0.0
    border = np.zeros(h.shape, bool)
    border[0, :] = border[-1, :] = border[:, 0] = border[:, -1] = True
    if not np.all(h[border] == 0.0):
        problems.append("%s: border not exactly 0" % pid)
    g1, g2 = face_gradients(h)
    gmax = float(max(g1.max(), g2.max()))
    edge = float(max(np.abs(np.diff(h, axis=0)).max(), np.abs(np.diff(h, axis=1)).max()))
    if gmax > MAX_FACE_GRADIENT:
        worst = g1 if g1.max() >= g2.max() else g2
        j, i = np.unravel_index(np.argmax(worst), worst.shape)
        problems.append("%s: face gradient %.3f > %.3f, at x=%d z=%d" % (
            pid, gmax, MAX_FACE_GRADIENT, -w * 5 + i, -d * 5 + j))
    for cx, cy, cz, sx, sy, sz in props.boxes:
        if abs(cx) + sx / 2 > w * 5 + 1e-6 or abs(cz) + sz / 2 > d * 5 + 1e-6:
            problems.append("%s: box %s leaves the footprint" % (pid, [cx, cy, cz, sx, sy, sz]))
    if not walkable_connected(h, props.boxes, size):
        problems.append("%s: the border is not walkable around the boxes" % pid)
    if props.lookouts and not climb_reaches(h, props.boxes, size, props.lookouts):
        problems.append("%s: the lookout cannot be reached by steps of at most %.1f m" % (pid, MAX_STEP))
    level = spec["level"]
    if level is not None:
        wet = h < level
        if not level < 0:
            problems.append("%s: water_level must be below 0" % pid)
        if h.min() < level - 1.5 + 1e-9:
            problems.append("%s: the bed is %.2f m below the water level (max 1.5)" % (pid, level - h.min()))
        if wet.sum() < 6:
            problems.append("%s: no water (%d wet samples)" % (pid, wet.sum()))
        elif f.edge[wet].min() < 2.0:
            problems.append("%s: water %.1f m from the border (min 2)" % (pid, f.edge[wet].min()))
    elif (h < -1.5).any():
        problems.append("%s: dips %.2f m without water" % (pid, h.min()))
    return gmax, edge


# ---------------------------------------------------------------------------------------------------------
# Blender objects and export
# ---------------------------------------------------------------------------------------------------------

def _material(name, color, emission, double_sided):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.diffuse_color = (*color, 1.0)
    mat.use_backface_culling = not double_sided
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.95
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*color, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission
    # Multiply by the vertex colours (per-face tint), as the game does.
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    attr = nodes.new("ShaderNodeVertexColor")
    attr.layer_name = COLOR_LAYER
    mix = nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 1.0
    mix.inputs[6].default_value = (*color, 1.0)
    links.new(attr.outputs["Color"], mix.inputs[7])
    links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    return mat


def make_materials():
    return {name: _material(name, *spec) for name, spec in MATERIALS.items()}


def _vertex_color_args():
    props = bpy.ops.export_scene.gltf.get_rna_type().properties
    if "export_vertex_color" in props:
        return {"export_vertex_color": "ACTIVE"}
    return {"export_colors": True}


def merged(*meshes):
    out = Mesh()
    for m in meshes:
        off = len(out.v)
        out.v += m.v
        out.col += m.col
        out.f += [(a + off, b + off, c + off) for a, b, c in m.f]
        out.mat += m.mat
        out.tint += m.tint
    return out


def mesh_object(name, m, materials):
    """Blender object of a Mesh (Godot space -> Blender: (x, y, z) -> (x, -z, y), a rotation, so windings hold)."""
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([(x, -z, y) for x, y, z in m.v], [], [tuple(t) for t in m.f])
    names = sorted(set(m.mat))
    for n in names:
        mesh.materials.append(materials[n])
    mesh.polygons.foreach_set("material_index", [names.index(x) for x in m.mat])
    mesh.polygons.foreach_set("use_smooth", [False] * len(m.f))
    layer = mesh.color_attributes.new(COLOR_LAYER, "FLOAT_COLOR", "CORNER")
    colors = []
    for tri, tint in zip(m.f, m.tint):
        for v in tri:
            r, g, b = m.col[v]
            colors.extend([min(r * tint, 1.0), min(g * tint, 1.0), min(b * tint, 1.0), 1.0])
    layer.data.foreach_set("color", colors)
    mesh.color_attributes.active_color = layer
    mesh.color_attributes.render_color_index = mesh.color_attributes.active_color_index
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def _clear_scene():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for mesh in list(bpy.data.meshes):
        bpy.data.meshes.remove(mesh)


def export_objects(path, objects):
    for o in bpy.context.scene.objects:
        o.select_set(o in objects)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_normals=True,
        export_texcoords=False,
        export_animations=False,
        **_vertex_color_args(),
    )


def verify_roundtrip(pid, size, h, props, path):
    """Re-imports the .glb. The solid mesh must stay inside the boxes (a trim may stick out by TRIM_REACH) and
    reach the top of every box that is not buried; the aerial parts (above the reach of the boxes) are exempt;
    reeds must stand on the terrain. Returns (max overshoot of a solid vertex out of every box, max distance of
    a box top from the nearest mesh vertex, worst reed base height relative to the terrain)."""
    _clear_scene()
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    imported = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    w, d = size
    over, top_gap, reed = -1e9, 0.0, -1e9
    aerial = np.array(props.aerial.v) if not props.aerial.empty() else np.zeros((0, 3))
    solid_pts = []
    for obj in imported:
        assert "terrain" not in obj.name, "%s: the .glb must not hold terrain" % pid
        pts = [obj.matrix_world @ v.co for v in obj.data.vertices]
        godot = [(p.x, p.z, -p.y) for p in pts]  # Blender -> Godot
        if obj.name.endswith("decor"):
            for x, y, z in godot:  # the lowest vertices of the blades must not float above the ground
                gap = y - tri_height(h, w, d, x, z)
                if gap < 0.12:
                    reed = max(reed, gap)
            continue
        got = np.array(godot)
        if len(aerial):
            keep = np.ones(len(got), bool)
            for i in range(0, len(got), 200):
                near = np.abs(got[i:i + 200, None, :] - aerial[None, :, :]).max(axis=2).min(axis=1) < 2e-3
                keep[i:i + 200] = ~near
            got = got[keep]
        solid_pts.extend(map(tuple, got))
        for gx, gy, gz in got:
            outside = min(max(abs(gx - cx) - sx / 2, abs(gy - cy) - sy / 2, abs(gz - cz) - sz / 2)
                          for cx, cy, cz, sx, sy, sz in props.boxes)
            over = max(over, outside)
    pts = np.array(solid_pts)
    for cx, cy, cz, sx, sy, sz in props.boxes:
        near = (np.abs(pts[:, 0] - cx) <= sx / 2 + 0.01) & (np.abs(pts[:, 2] - cz) <= sz / 2 + 0.01)
        if not near.any():
            top_gap = max(top_gap, 99.0)
            continue
        top_gap = max(top_gap, float(np.abs(pts[near, 1] - (cy + sy / 2)).min()))
    return over, top_gap, reed


def piece_json(spec, h, props, has_glb):
    out = {"id": spec["id"], "size": list(spec["size"]), "weight": spec["weight"], "tags": spec["tags"]}
    if spec["level"] is not None:
        out["water_level"] = spec["level"]
    if has_glb:
        out["glb"] = spec["id"] + ".glb"
    out["heights"] = [float(v) for v in h.ravel()]
    out["boxes"] = props.boxes
    return out


def write_blocks_json(path, pieces):
    lines = ["{", '  "block_size": %s,' % json.dumps(BLOCK), '  "sample_step": %s,' % json.dumps(SAMPLE_STEP),
             '  "pieces": [']
    keys = ("id", "size", "weight", "tags", "water_level", "glb", "heights", "boxes")
    for n, p in enumerate(pieces):
        lines.append("    {")
        present = [k for k in keys if k in p]
        for key in present:
            comma = "," if key != present[-1] else ""
            lines.append("      %s: %s%s" % (json.dumps(key), json.dumps(p[key]), comma))
        lines.append("    }" + ("," if n < len(pieces) - 1 else ""))
    lines += ["  ]", "}"]
    with open(path, "w") as fh:
        fh.write("\n".join(lines) + "\n")



# ---------------------------------------------------------------------------------------------------------
# Scatter models: grass, flowers, bushes, pebbles, debris (muted, thin, a little wild)
# ---------------------------------------------------------------------------------------------------------

def thin_blade(m, base, height, width, yaw, lean, mat, col_base, col_tip):
    """A single narrow triangle, bent by `lean`: the cheapest blade."""
    dx, dz = math.cos(yaw), math.sin(yaw)
    px, pz = -dz, dx
    bx, by, bz = base
    a = m.vert((bx - px * width / 2, by, bz - pz * width / 2), col_base)
    b = m.vert((bx + px * width / 2, by, bz + pz * width / 2), col_base)
    t = m.vert((bx + dx * lean * height, by + height, bz + dz * lean * height), col_tip)
    m.tri(a, b, t, mat)


GRASS_BASE = (0.045, 0.065, 0.028)
GRASS_TIP = (0.3, 0.34, 0.13)
STRAW_BASE = (0.16, 0.14, 0.07)
STRAW_TIP = (0.46, 0.4, 0.2)


def grass_tuft(seed, blades, hmin, hmax, spread, width, lean, base=GRASS_BASE, tip=GRASS_TIP, heads=0, straw=0.15):
    """Many thin blades in olive tones with yellowish-grey tips, a few straw-coloured; one in four is a
    two-segment blade that bends, the rest single triangles."""
    m = Mesh()
    rng = np.random.RandomState(seed)
    for n in range(blades):
        ang, r = rng.uniform(0, 2 * math.pi), spread * math.sqrt(rng.uniform())
        k = rng.uniform(0.8, 1.2)
        tone = rng.uniform(0.85, 1.15)
        dry = rng.uniform() < straw
        cb, ct = (STRAW_BASE, STRAW_TIP) if dry else (base, tip)
        h = rng.uniform(hmin, hmax) * (0.8 if dry else 1.0)
        w = width * rng.uniform(0.7, 1.2)
        yaw = ang + rng.uniform(-0.6, 0.6)
        ln = lean * rng.uniform(0.4, 1.3)
        cbase = tuple(c * tone * k for c in cb)
        ctip = tuple(c * tone for c in ct)
        if n % 4 == 0:
            blade(m, (r * math.cos(ang), 0.0, r * math.sin(ang)), h, w * 1.2, yaw, ln, "scatter", cbase, ctip)
        else:
            thin_blade(m, (r * math.cos(ang), 0.0, r * math.sin(ang)), h, w, yaw, ln, "scatter", cbase, ctip)
    for _ in range(heads):  # seed heads: pale, dry
        ang, r = rng.uniform(0, 2 * math.pi), spread * 0.5 * rng.uniform()
        y = rng.uniform(hmax * 0.85, hmax)
        a = m.vert((r * math.cos(ang), y, r * math.sin(ang)), (0.34, 0.3, 0.16))
        b = m.vert((r * math.cos(ang) + 0.025, y + 0.02, r * math.sin(ang)), (0.45, 0.4, 0.22))
        c = m.vert((r * math.cos(ang), y + 0.13, r * math.sin(ang) + 0.01), (0.6, 0.55, 0.34))
        m.tri(a, b, c, "scatter")
    return m


def flower_clump(seed, petal, centre, count=2, hmin=0.22, hmax=0.38, size=0.05):
    """A few small pale flowers on thin dark stems."""
    m = Mesh()
    rng = np.random.RandomState(seed)
    for n in range(count):
        ang, r = rng.uniform(0, 2 * math.pi), 0.1 * math.sqrt(rng.uniform()) * (n > 0)
        x, z = r * math.cos(ang), r * math.sin(ang)
        hh = rng.uniform(hmin, hmax)
        lean = rng.uniform(-0.04, 0.04)
        thin_blade(m, (x, 0.0, z), hh, 0.025, rng.uniform(0, 6.28), 0.1, "scatter", (0.04, 0.06, 0.025), (0.12, 0.15, 0.06))
        thin_blade(m, (x, 0.02, z), hh * 0.4, 0.07, rng.uniform(0, 6.28), 1.0, "scatter", (0.05, 0.07, 0.03), (0.14, 0.17, 0.07))
        cx, cy, cz = x + lean, hh, z
        c = m.vert((cx, cy + 0.02, cz), centre)
        ring = []
        for k in range(5):
            a = k * 2 * math.pi / 5 + rng.uniform(-0.15, 0.15)
            tint = rng.uniform(0.9, 1.08)
            ring.append(m.vert((cx + size * math.cos(a), cy - 0.01, cz + size * math.sin(a)),
                               tuple(min(v * tint, 1.0) for v in petal)))
        for k in range(5):
            m.tri(c, ring[k], ring[(k + 1) % 5], "scatter")
    return m


def shrub(seed, twigs, height, spread, leaf_density, dark, light, bark=(0.07, 0.06, 0.05), leaf_size=(0.1, 0.2), dead=0.0):
    """A ragged shrub: thin bent twigs with jagged leaf triangles hanging at odd angles (no round blob)."""
    m = Mesh()
    rng = np.random.RandomState(seed)
    for n in range(twigs):
        ang = n * 2 * math.pi / twigs + rng.uniform(-0.5, 0.5)
        h = height * rng.uniform(0.55, 1.1)
        lean = rng.uniform(0.35, 0.95)
        off = spread * rng.uniform(0.0, 0.5)
        bx, bz = off * math.cos(ang), off * math.sin(ang)
        blade(m, (bx, 0.0, bz), h, 0.04, ang, lean, "scatter", bark, tuple(c * 0.8 for c in bark))
        if rng.uniform() < dead:
            continue
        for _ in range(leaf_density):
            t = rng.uniform(0.3, 1.0)
            px = bx + math.cos(ang) * lean * h * t * t + rng.uniform(-0.08, 0.08)
            pz = bz + math.sin(ang) * lean * h * t * t + rng.uniform(-0.08, 0.08)
            py = h * t
            size = rng.uniform(*leaf_size)
            yaw = rng.uniform(0, 2 * math.pi)
            tilt = rng.uniform(-0.8, 0.8)
            col = tuple(a + (b - a) * rng.uniform() for a, b in zip(dark, light))
            a_ = m.vert((px, py, pz), col)
            b_ = m.vert((px + math.cos(yaw) * size, py + tilt * size, pz + math.sin(yaw) * size), col)
            c_ = m.vert((px + math.cos(yaw + 2.2) * size * 0.8, py - tilt * size * 0.5 + size * 0.3,
                         pz + math.sin(yaw + 2.2) * size * 0.8), tuple(v * 1.12 for v in col))
            m.tri(a_, b_, c_, "scatter")
    return m


def scrub(seed, lumps, radius, dark, light, squash=0.7):
    """A low, dense, ragged scrub: strongly distorted lumps with spikes sticking out of them."""
    m = Mesh()
    rng = np.random.RandomState(seed)

    def colour(p, centre, r):
        t = float(np.clip((p[1] - centre[1]) / r * 0.5 + 0.5, 0, 1))
        return tuple(a + (b - a) * t * rng.uniform(0.6, 1.2) for a, b in zip(dark, light))

    for n in range(lumps):
        ang = n * 2 * math.pi / lumps + rng.uniform(-0.4, 0.4)
        off = 0.0 if n == 0 else 0.5 * radius * rng.uniform(0.7, 1.3)
        r = radius * rng.uniform(0.6, 1.0)
        c = (off * math.cos(ang), r * squash * 0.7, off * math.sin(ang))
        icosphere(m, c, r, "scatter", rng, squash, 0.38, colour)
    for _ in range(10):
        ang, rr = rng.uniform(0, 2 * math.pi), radius * rng.uniform(0.2, 0.9)
        x, z = rr * math.cos(ang), rr * math.sin(ang)
        blade(m, (x, radius * 0.3, z), radius * rng.uniform(0.8, 1.5), 0.05, ang, rng.uniform(0.2, 0.7), "scatter",
              (0.08, 0.07, 0.05), (0.16, 0.15, 0.1))
    return m


def pebbles(seed, count, rmin, rmax, colour, spread=0.2):
    m = Mesh()
    rng = np.random.RandomState(seed)
    for n in range(count):
        r = rng.uniform(rmin, rmax)
        off = 0.0 if n == 0 else spread * rng.uniform(0.6, 1.2)
        a = rng.uniform(0, 2 * math.pi)
        tone = rng.uniform(0.8, 1.1)
        col = tuple(min(c * tone, 1.0) for c in colour)
        icosphere(m, (off * math.cos(a), r * 0.45, off * math.sin(a)), r, "scatter", rng, 0.55, 0.3,
                  lambda *_: col)
    return m


def debris(seed, kind):
    m = Mesh()
    rng = np.random.RandomState(seed)
    dark, rim = (0.03, 0.03, 0.035), (0.6, 0.22, 0.05)
    if kind == "chunk":  # a scorched rock chunk with a faint glowing crack at the top
        icosphere(m, (0, 0.14, 0), 0.22, "scatter", rng, 0.65, 0.3,
                  lambda p, c, r: tuple(a + (b - a) * max(0.0, (p[1] - c[1]) / r - 0.35) for a, b in zip(dark, rim)))
    elif kind == "plate":  # a bent metal plate: a slab with a lifted corner
        pts = [(-0.28, 0.0, -0.2), (0.28, 0.0, -0.2), (0.28, 0.0, 0.2), (-0.28, 0.0, 0.2)]
        lift = (0.0, 0.0, 0.0, 0.18)
        top = [m.vert((x, y + 0.03 + lf, z), (0.1, 0.1, 0.12)) for (x, y, z), lf in zip(pts, lift)]
        bot = [m.vert((x, y, z), (0.04, 0.04, 0.05)) for x, y, z in pts]
        centre = (0, 0.05, 0)
        m.quad(*top, "scatter", 1.0, centre)
        for k in range(4):
            k2 = (k + 1) % 4
            m.quad(bot[k], bot[k2], top[k2], top[k], "scatter", 0.8, centre)
        edge = m.vert((0.28, 0.04, 0.2), rim)
        m.tri(top[2], top[3], edge, "scatter", 1.0, centre)
    elif kind == "pipe":  # a broken pipe section
        ring0, ring1 = [], []
        for k in range(8):
            a = k * math.pi / 4
            ring0.append(m.vert((-0.3, 0.1 + 0.1 * math.sin(a), 0.1 * math.cos(a)), (0.06, 0.06, 0.07)))
            ring1.append(m.vert((0.3, 0.1 + 0.1 * math.sin(a) + (0.04 if k % 2 else 0.0), 0.1 * math.cos(a)),
                                (0.4, 0.17, 0.05) if k % 2 else (0.1, 0.1, 0.12)))
        for k in range(8):
            k2 = (k + 1) % 8
            m.quad(ring0[k], ring0[k2], ring1[k2], ring1[k], "scatter", 1.0, (0, 0.1, 0))
    else:  # shards: three scorched splinters
        for n in range(3):
            ang = n * 2.1 + rng.uniform(-0.3, 0.3)
            base = (0.12 * math.cos(ang), 0.0, 0.12 * math.sin(ang))
            h_ = rng.uniform(0.18, 0.34)
            tip = (base[0] * 1.6, h_, base[2] * 1.6)
            w_ = 0.07
            a = m.vert((base[0] - w_, 0, base[2]), dark)
            b = m.vert((base[0] + w_, 0, base[2] + w_), dark)
            c = m.vert((base[0], 0, base[2] - w_), dark)
            t = m.vert(tip, rim if n == 0 else (0.18, 0.12, 0.1))
            centre = (base[0], h_ / 3, base[2])
            for tri in ((a, b, t), (b, c, t), (c, a, t)):
                m.tri(*tri, "scatter", 1.0, centre)
    return m


SCATTER = {
    "grass": [
        ("grass_a", lambda: grass_tuft(1, 34, 0.45, 0.85, 0.13, 0.03, 0.5)),
        ("grass_b", lambda: grass_tuft(2, 36, 0.7, 1.3, 0.15, 0.025, 0.4, heads=3)),
        ("grass_c", lambda: grass_tuft(3, 26, 0.25, 0.5, 0.11, 0.04, 0.7, (0.05, 0.075, 0.03), (0.28, 0.33, 0.12))),
        ("grass_d", lambda: grass_tuft(4, 34, 0.55, 1.0, 0.11, 0.03, 0.75, (0.04, 0.06, 0.03), (0.26, 0.3, 0.11), straw=0.1)),
        ("grass_e", lambda: grass_tuft(5, 32, 0.5, 1.0, 0.16, 0.03, 0.6, (0.07, 0.075, 0.03), (0.4, 0.38, 0.16), straw=0.35)),
        # Round 4: short dense ground-cover patches (0.2-0.4 m, wide) and taller clumps.
        ("grass_patch_a", lambda: grass_tuft(51, 54, 0.2, 0.4, 0.35, 0.03, 0.5, straw=0.1)),
        ("grass_patch_b", lambda: grass_tuft(52, 54, 0.22, 0.42, 0.32, 0.03, 0.55, (0.06, 0.085, 0.035), (0.22, 0.28, 0.1), straw=0.05)),
        ("grass_clump_a", lambda: grass_tuft(53, 38, 1.1, 1.7, 0.18, 0.03, 0.55, heads=4)),
        ("grass_clump_b", lambda: grass_tuft(54, 40, 0.9, 1.5, 0.22, 0.03, 0.6, (0.07, 0.075, 0.03), (0.4, 0.38, 0.16), straw=0.4)),
    ],
    "flower": [
        ("flower_pale", lambda: flower_clump(11, (0.74, 0.74, 0.68), (0.6, 0.5, 0.2))),
        ("flower_straw", lambda: flower_clump(12, (0.66, 0.6, 0.34), (0.35, 0.25, 0.1))),
        ("flower_mauve", lambda: flower_clump(13, (0.5, 0.42, 0.52), (0.6, 0.55, 0.3))),
        ("flower_ash", lambda: flower_clump(14, (0.5, 0.56, 0.64), (0.6, 0.55, 0.3), size=0.045)),
    ],
    "bush": [
        ("bush_a", lambda: shrub(21, 9, 1.0, 0.35, 5, (0.05, 0.065, 0.03), (0.14, 0.16, 0.07))),
        ("bush_b", lambda: scrub(22, 4, 0.42, (0.03, 0.045, 0.02), (0.11, 0.13, 0.055))),
        ("bush_c", lambda: shrub(23, 13, 0.9, 0.4, 2, (0.09, 0.08, 0.05), (0.19, 0.16, 0.09), dead=0.4)),
    ],
    "pebble": [
        ("pebble_a", lambda: pebbles(31, 1, 0.07, 0.11, (0.26, 0.26, 0.25))),
        ("pebble_b", lambda: pebbles(32, 3, 0.04, 0.08, (0.22, 0.18, 0.13))),
        ("pebble_c", lambda: pebbles(33, 2, 0.06, 0.1, (0.36, 0.34, 0.3))),
    ],
    "debris": [
        ("debris_chunk", lambda: debris(41, "chunk")),
        ("debris_plate", lambda: debris(42, "plate")),
        ("debris_pipe", lambda: debris(43, "pipe")),
        ("debris_shards", lambda: debris(44, "shards")),
    ],
}


# ---------------------------------------------------------------------------------------------------------
# Vista: far, huge silhouettes seen through haze (no collision, real size in metres, origin at the base)
# ---------------------------------------------------------------------------------------------------------

def vista_spire_a():
    m = Mesh()
    rng = np.random.RandomState(1)
    H, W = 1100.0, 38.0
    frustum(m, 0, 0, 0, 40, W * 2.2, W * 1.5, 8, "native_stone", rot=math.pi / 8, rng=rng)
    sq_frustum(m, 0, 0, 40, 520, W * 1.25, W * 0.45, "native_stone", rng=rng)
    for k in range(4):
        fin(m, 0, 0, k * math.pi / 2, 40, 330, W, W * 3.4, W * 0.5, "native_stone")
    for y, hw in ((210, W * 0.95), (380, W * 0.7)):
        sq_frustum(m, 0, 0, y, y + 16, hw + W * 0.2, hw + W * 0.08, "native_stone", rng=rng)
    frustum(m, 0, 0, 520, H * 0.85, W * 0.62, W * 0.2, 8, "native_stone", rot=math.pi / 8, rng=rng)
    frustum(m, 0, 0, H * 0.85, H, W * 0.2, 0, 8, "native_stone", rot=math.pi / 8)
    frustum(m, 0, 0, H * 0.8, H * 0.8 + 8, W * 0.3, W * 0.3, 8, "native_glow", rot=math.pi / 8)
    return m


def vista_spire_b():
    """A bent twin: two needles leaning apart, the taller one in an S curve."""
    m = Mesh()
    rng = np.random.RandomState(2)
    frustum(m, 0, 0, 0, 50, 150, 100, 8, "native_stone", rot=math.pi / 8, rng=rng)
    path = [(110 * math.sin(t * 2.4) * t, 40 + 1500 * t, 40 * math.sin(t * 5)) for t in np.linspace(0, 1, 18)]
    sweep(m, path, [64 * (1 - t) ** 0.8 + 3 for t in np.linspace(0, 1, 18)], 6, "native_stone", rng=rng)
    path2 = [(60 + 150 * t ** 1.6, 40 + 1050 * t, -50 * t) for t in np.linspace(0, 1, 12)]
    sweep(m, path2, [40 * (1 - t) ** 0.8 + 3 for t in np.linspace(0, 1, 12)], 6, "native_stone", rng=rng)
    for t in (0.35, 0.62):
        i = int(t * 17)
        x, y, z = path[i]
        frustum(m, x, z, y - 5, y + 9, 70 * (1 - t) + 14, 60 * (1 - t) + 10, 8, "native_glow", rot=math.pi / 8)
    return m


def vista_spire_c():
    """A broken spire: a jagged stump, a toppled section leaning on it, rubble."""
    m = Mesh()
    rng = np.random.RandomState(3)
    sides = 8
    rings = []
    for y, r in ((0, 95), (200, 76), (420, 58), (640, 46)):
        ring = []
        for k in range(sides):
            a = 2 * math.pi * k / sides
            yy = y + (rng.uniform(-60, 40) if y == 640 else 0.0)
            ring.append(m.vert((r * math.cos(a), yy, r * math.sin(a))))
        rings.append(ring)
    for i in range(3):
        for k in range(sides):
            k2 = (k + 1) % sides
            m.quad(rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k], "native_stone", 1.0 + 0.1 * rng.uniform(-1, 1),
                   (0, 100 + 200 * i, 0))
    crater = m.vert((0, 520, 0))
    for k in range(sides):
        m.tri(rings[3][k], rings[3][(k + 1) % sides], crater, "native_stone", 0.7, (0, 200, 0))
    path = [(130 + 330 * t, 20 + 130 * t * (1 - t) * 2.0, 60 - 40 * t) for t in np.linspace(0, 1, 8)]
    sweep(m, path, [55 - 25 * t for t in np.linspace(0, 1, 8)], 8, "native_stone", rng=rng)
    for k in range(7):
        x, z = rng.uniform(-220, 260), rng.uniform(-220, 220)
        if abs(x) < 130 and abs(z) < 130:
            continue
        s = rng.uniform(18, 46)
        box_part(m, [x, s * 0.5, z, s * 1.4, s, s * 1.1], "native_stone", s * 0.1, rng)
    return m


def vista_mountains(seed, length, hmax, depth, rows=2):
    """A range as a strip of triangular sections: broad shoulders and a few peaks, two rows deep."""
    m = Mesh()
    rng = np.random.RandomState(seed)
    N = 96
    xs = np.linspace(-length / 2, length / 2, N + 1)
    for row in range(rows):
        ctrl = rng.uniform(0.2, 1.0, N // 8 + 2) * (1.0 - 0.35 * row)
        hs = np.interp(np.arange(N + 1) / 8.0, np.arange(len(ctrl)), ctrl) * (0.9 + 0.1 * rng.uniform(0, 1, N + 1)) * hmax
        zc = row * depth * 1.2
        secs = []
        for i, x in enumerate(xs):
            D = depth * (0.5 + 0.5 * hs[i] / hmax)
            lo = m.vert((x, 0.0, zc - D), (0.5, 0.52, 0.56))
            apex = m.vert((x, hs[i], zc + rng.uniform(-0.1, 0.1) * depth), (0.85, 0.87, 0.9))
            hi = m.vert((x, 0.0, zc + D), (0.5, 0.52, 0.56))
            secs.append((lo, apex, hi, hs[i]))
        for i in range(N):
            a, b = secs[i], secs[i + 1]
            centre = ((xs[i] + xs[i + 1]) / 2, (a[3] + b[3]) / 6, zc)
            m.quad(a[0], a[1], b[1], b[0], "rock", 1.0 + 0.12 * rng.uniform(-1, 1), centre)
            m.quad(a[1], a[2], b[2], b[1], "rock", 1.0 + 0.12 * rng.uniform(-1, 1), centre)
        for sec, end in ((secs[0], xs[0] - 1), (secs[-1], xs[-1] + 1)):
            m.tri(sec[0], sec[1], sec[2], "rock", 0.8, (end, 0, zc))
    return m


def vista_ring():
    """A ring standing on its edge, held by two stubby pylons."""
    m = Mesh()
    rng = np.random.RandomState(7)
    R, tube = 430.0, 26.0
    cy = R + tube - 8.0
    pts = [(R * math.sin(a), cy + R * math.cos(a), 0.0) for a in np.linspace(0, 2 * math.pi, 48, endpoint=False)]
    sweep(m, pts, [tube] * 48, 8, "native_stone", rot=math.pi / 8, closed=True, rng=rng)
    inner = [(x * (R - tube) / R, cy + (y - cy) * (R - tube) / R, z) for x, y, z in pts]
    sweep(m, inner, [3.5] * 48, 4, "native_glow", closed=True)
    for sx in (-1, 1):
        sq_frustum(m, sx * 120, 0, 0, 80, 70, 38, "native_stone", rng=rng)
    return m


def catenary(x0, x1, y0, y1, sag, n, z=0.0):
    pts = []
    for t in np.linspace(0, 1, n):
        x = x0 + (x1 - x0) * t
        pts.append((x, y0 + (y1 - y0) * t - sag * 4.0 * t * (1 - t), z))
    return pts


def vista_cables_a():
    m = Mesh()
    rng = np.random.RandomState(8)
    span = 2200.0
    for x in (0.0, span):
        sq_frustum(m, x, 0, 0, 780, 50, 14, "native_stone", rng=rng)
        for k in range(4):
            fin(m, x, 0, k * math.pi / 2, 0, 300, 40, 120, 18, "native_stone")
        sq_frustum(m, x, 0, 740, 780, 36, 28, "native_stone")
    for z in (-34.0, 0.0, 34.0):
        pts = catenary(0, span, 745, 745, 300, 22, z)
        sweep(m, pts, [9.0] * 22, 5, "native_stone", rng=rng, caps=(False, False))
    sweep(m, catenary(0, span, 700, 700, 270, 22, 0.0), [3.0] * 22, 4, "native_glow", caps=(False, False))
    return m


def vista_cables_b():
    m = Mesh()
    rng = np.random.RandomState(9)
    xs = (0.0, 1500.0, 3000.0)
    hs = (620.0, 900.0, 560.0)
    for x, h in zip(xs, hs):
        sq_frustum(m, x, 0, 0, h, 46, 12, "native_stone", rng=rng)
        sq_frustum(m, x, 0, h - 60, h, 30, 22, "native_stone")
    for (x0, h0), (x1, h1) in zip(zip(xs[:-1], hs[:-1]), zip(xs[1:], hs[1:])):
        for z in (-16.0, 16.0):
            sweep(m, catenary(x0, x1, h0 - 20, h1 - 20, 210, 20, z), [12.0] * 20, 5, "native_stone", rng=rng,
                  caps=(False, False))
    return m


def vista_hull():
    """A colossal hull crashed nose first: half buried, tail broken and raised."""
    m = Mesh()
    rng = np.random.RandomState(10)
    L = 1300.0
    n = 17
    pts, radii = [], []
    for t in np.linspace(0.0, 1.0, n):
        x = -L / 2 + L * t
        r = 150.0 * (math.sin(math.pi * min(t * 1.05 + 0.02, 1.0)) ** 0.55) * (1.0 + 0.2 * t) + 4.0
        pts.append((x, 28.0 + 0.22 * (x + L / 2) + r * 0.2, 0.0))
        radii.append(r)
    sweep(m, pts, radii, 8, "native_metal", rot=math.pi / 8, rng=rng,
          col_fn=lambda p, t: (0.75 + 0.25 * t, 0.75 + 0.25 * t, 0.8 + 0.2 * t), caps=(True, False))
    tail = pts[-1]
    for z, dy in ((-70, 60), (0, 110), (75, 40)):  # torn frames
        sweep(m, [(tail[0] - 20, tail[1] + dy * 0.2, z), (tail[0] + 90, tail[1] + dy * 0.8, z * 1.3),
                  (tail[0] + 150, tail[1] + dy * 1.6, z * 1.5)], [14, 10, 5], 5, "native_metal", rng=rng)
    for z in (-1, 1):  # nacelles
        i = 11
        sweep(m, [(pts[i][0] - 120, pts[i][1] + 10, z * 150), (pts[i][0] + 200, pts[i][1] + 40, z * 150)], [34, 34], 8,
              "native_metal", rot=math.pi / 8, rng=rng)
    box_part(m, [pts[9][0], pts[9][1] + radii[9] + 38, 0, 230, 80, 8], "native_metal", 6, rng)
    glow = [(x, y + r * 0.35, r * 0.93) for (x, y, z), r in zip(pts[3:14], radii[3:14])]
    sweep(m, glow, [3.2] * len(glow), 4, "native_glow", caps=(False, False))
    return m


VISTA = [
    ("spire_a", vista_spire_a, {"min_distance": 900, "max_distance": 3200, "count": [2, 4]}),
    ("spire_b", vista_spire_b, {"min_distance": 1400, "max_distance": 3800, "count": [1, 2]}),
    ("spire_c", vista_spire_c, {"min_distance": 700, "max_distance": 2600, "count": [1, 3]}),
    ("mountains_a", lambda: vista_mountains(21, 3200.0, 520.0, 700.0), {"min_distance": 1500, "max_distance": 3800, "count": [2, 3]}),
    ("mountains_b", lambda: vista_mountains(22, 2400.0, 360.0, 520.0), {"min_distance": 900, "max_distance": 2800, "count": [2, 3]}),
    ("ring_a", vista_ring, {"min_distance": 2000, "max_distance": 4000, "count": [1, 1]}),
    ("cables_a", vista_cables_a, {"min_distance": 1500, "max_distance": 3600, "count": [1, 2]}),
    ("cables_b", vista_cables_b, {"min_distance": 1800, "max_distance": 3800, "count": [1, 2]}),
    ("hull_a", vista_hull, {"min_distance": 1800, "max_distance": 3800, "count": [1, 1]}),
]


def export_vista(out_dir, materials, verify):
    folder = os.path.join(out_dir, "vista")
    os.makedirs(folder, exist_ok=True)
    for name in os.listdir(folder):
        if name.endswith(".glb") or name.endswith(".glb.import"):
            os.remove(os.path.join(folder, name))
    entries = []
    print("[vista] %-12s %5s  %-26s %s" % ("id", "tris", "size (x y z) m", "materials"))
    for name, make, params in VISTA:
        m = make()
        ys = [v[1] for v in m.v]
        assert min(ys) > -30.0, "%s: %.1f m under the base" % (name, min(ys))
        assert len(set(m.mat)) <= 2, "%s: more than two materials" % name
        assert m.tris() < 3000, "%s: %d triangles" % (name, m.tris())
        weather_far(m)
        _clear_scene()
        obj = mesh_object(name, m, materials)
        path = os.path.join(folder, name + ".glb")
        export_objects(path, [obj])
        xs = [v[0] for v in m.v]
        zs = [v[2] for v in m.v]
        line = "[vista] %-12s %5d  %7.0f %7.0f %7.0f   %s" % (name, m.tris(), max(xs) - min(xs), max(ys) - min(ys),
                                                           max(zs) - min(zs), "+".join(sorted(set(m.mat))))
        if verify:
            _clear_scene()
            before = set(bpy.data.objects)
            bpy.ops.import_scene.gltf(filepath=path)
            got = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
            assert len(got) == 1, "%s: expected one mesh" % name
            low = min(v.co.z for v in got[0].data.vertices)
            top = max(v.co.z for v in got[0].data.vertices)
            assert abs(low - min(ys)) < 0.01 and abs(top - max(ys)) < 0.01, "%s: height changed in export" % name
            line += "  ok (height %.0f after export)" % (top - low)
        print(line)
        entry = {"file": name + ".glb"}
        entry.update(params)
        entries.append(entry)
    with open(os.path.join(folder, "vista.json"), "w") as fh:
        json.dump({"models": entries}, fh, indent=2)
        fh.write("\n")
    return entries


def weather_far(m):
    """A touch of colour variation for far models (they are seen through haze): darker at the foot."""
    for i, (x, y, z) in enumerate(m.v):
        k = 0.75 + 0.25 * min(y / 300.0, 1.0)
        r, g, b = m.col[i]
        m.col[i] = (r * k, g * k, b * k)



def export_scatter(out_dir, materials, verify):
    folder = os.path.join(out_dir, "scatter")
    os.makedirs(folder, exist_ok=True)
    for name in os.listdir(folder):  # models that are no longer built must not linger
        if name.endswith(".glb") or name.endswith(".glb.import"):
            os.remove(os.path.join(folder, name))
    index = {}
    print("[scatter] %-16s %5s  %s" % ("id", "tris", "size (x y z)"))
    for kind, items in SCATTER.items():
        index[kind] = []
        for name, make in items:
            m = make()
            low = min(v[1] for v in m.v)
            m.v = [(x, y - low, z) for x, y, z in m.v]  # origin at the base
            assert m.tris() < 100 or kind == "bush", "%s: %d triangles" % (name, m.tris())
            _clear_scene()
            obj = mesh_object(name, m, materials)
            path = os.path.join(folder, name + ".glb")
            export_objects(path, [obj])
            index[kind].append(name + ".glb")
            ys = [v[1] for v in m.v]
            xs = [v[0] for v in m.v]
            zs = [v[2] for v in m.v]
            line = "[scatter] %-16s %5d  %.2f %.2f %.2f" % (name, m.tris(), max(xs) - min(xs), max(ys) - min(ys),
                                                             max(zs) - min(zs))
            if verify:
                _clear_scene()
                before = set(bpy.data.objects)
                bpy.ops.import_scene.gltf(filepath=path)
                got = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
                assert len(got) == 1 and len(got[0].data.materials) == 1, "%s: not one mesh and one material" % name
                assert got[0].data.color_attributes, "%s: no vertex colours" % name
                low = min(v.co.z for v in got[0].data.vertices)
                assert abs(low) < 1e-4, "%s: the base is not at the origin (%.4f)" % (name, low)
                line += "  ok (%d tris after export)" % sum(len(p.vertices) - 2 for p in got[0].data.polygons)
            print(line)
    with open(os.path.join(folder, "scatter.json"), "w") as fh:
        json.dump(index, fh, indent=2)
        fh.write("\n")
    # scatter.json sits next to the models, as the contract says
    return index


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir = "mods/core/level/planet1"
    only = None
    verify = True
    scatter = True
    vista = True
    for i, a in enumerate(argv):
        if a == "--out":
            out_dir = argv[i + 1]
        elif a == "--only":
            only = set(argv[i + 1].split(","))
        elif a == "--no-verify":
            verify = False
        elif a == "--no-scatter":
            scatter = False
        elif a == "--no-vista":
            vista = False
    os.makedirs(out_dir, exist_ok=True)
    for name in os.listdir(out_dir):  # pieces that are no longer built must not linger
        if only is None and (name.endswith(".glb") or name.endswith(".glb.import")):
            os.remove(os.path.join(out_dir, name))
    materials = make_materials()
    catalogue()
    pieces = []
    problems = []
    worst = [-1e9, 0.0, -1e9]
    print("[level] %-22s %-4s %6s %6s %6s %6s %5s %s" % ("id", "size", "min", "max", "face", "edge", "boxes", "tags"))
    for spec in SPECS:
        if only is not None and spec["id"] not in only:
            continue
        f, h, props = build_piece(spec)
        gmax, edge = validate(spec, f, h, props, problems)
        has_glb = not (props.solid.empty() and props.decor.empty() and props.aerial.empty())
        tris = props.solid.tris() + props.aerial.tris() + props.decor.tris()
        if "mega" in spec["tags"] and tris > 5000:
            problems.append("%s: %d triangles (max 5000 for a mega piece)" % (spec["id"], tris))
        tall = max([v[1] for v in props.aerial.v] + [cy + sy / 2 for cx, cy, cz, sx, sy, sz in props.boxes] + [0.0])
        line = "[level] %-22s %dx%d  %+6.2f %+6.2f %6.3f %6.3f %5d %s%s" % (
            spec["id"], spec["size"][0], spec["size"][1], h.min(), h.max(), gmax, edge, len(props.boxes),
            "+".join(spec["tags"]), "" if spec["level"] is None else " water %.2f" % spec["level"])
        if has_glb:
            _clear_scene()
            objects = []
            if not (props.solid.empty() and props.aerial.empty()):
                objects.append(mesh_object(spec["id"] + "_props", merged(props.solid, props.aerial), materials))
            if not props.decor.empty():
                objects.append(mesh_object(spec["id"] + "_decor", props.decor, materials))
            path = os.path.join(out_dir, spec["id"] + ".glb")
            export_objects(path, objects)
            if verify:
                over, gap, reed = verify_roundtrip(spec["id"], spec["size"], h, props, path)
                worst = [max(worst[0], over), max(worst[1], gap), max(worst[2], reed)]
                line += "  tris %d+%d/%d, top %.0f m, overshoot %.3f, gap %.3f" % (
                    props.solid.tris(), props.aerial.tris(), props.decor.tris(), tall, over, gap)
                if over > TRIM_REACH + 1e-3:
                    problems.append("%s: the mesh sticks out of its boxes by %.3f m" % (spec["id"], over))
                if gap > 0.1:
                    problems.append("%s: a box top is %.2f m away from the mesh" % (spec["id"], gap))
        pieces.append(piece_json(spec, h, props, has_glb))
        print(line)
    if problems:
        raise SystemExit("[level] FAILED:\n  " + "\n  ".join(problems))
    write_blocks_json(os.path.join(out_dir, "blocks.json"), pieces)
    if verify:
        print("[level] round trip: mesh out of its boxes at most %.4f m, box tops %.4f m from the mesh, reed bases at most %.3f m above the ground (negative: sunk)"
              % tuple(worst))
    print("[level] %d pieces -> %s" % (len(pieces), out_dir))
    if scatter and only is None:
        export_scatter(out_dir, materials, verify)
    if vista and only is None:
        export_vista(out_dir, materials, verify)


if __name__ == "__main__":
    main()
