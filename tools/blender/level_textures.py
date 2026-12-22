"""Tileable terrain and water textures for planet 1, written as PNG into mods/core/level/planet1/textures/.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/level_textures.py -- --out mods/core/level/planet1/textures

Optional: `--preview-dir DIR` also writes a shaded 3x3 tiled preview of every set (r4_<name>.png), which is how
the seams are checked by eye; the script also prints a numeric seam check (the jump across the wrap-around edge
against the jump between two neighbouring pixels inside the image).

The textures are procedural and periodic by construction (value noise on a wrapped lattice, wrapped Worley cells,
strokes that wrap round the edges, sines with whole numbers of periods), so they tile exactly. Blender's own
noise nodes are not periodic, which is why this does not go through a Cycles bake. Only numpy and the standard
library are used (Blender's Python is the interpreter that has numpy).

Files per set (all 1024 x 1024, 8 bit):
- <set>_albedo.png   sRGB colour.
- <set>_normal.png   tangent-space normal map, OpenGL convention (+Y, green, points up the image; the same as
                     Godot expects, no green flip). Flat = (128, 128, 255).
- <set>_orm.png      packed: R = ambient occlusion, G = roughness, B = metallic (always 0). Linear data.
Water: water_normal_large.png, water_normal_small.png (same normal convention) and water_foam.png (grey, the foam
mask is every channel).
textures.json lists the sets, files and tile size in metres.
"""

import json
import math
import os
import struct
import sys
import zlib

import numpy as np

N = 1024


# ---------------------------------------------------------------------------------------------------------
# Periodic noise
# ---------------------------------------------------------------------------------------------------------

def smooth(t):
    return t * t * (3.0 - 2.0 * t)


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def pnoise(period, seed, px=None):
    """Value noise in [-1, 1] that repeats every N pixels: `period` lattice cells across (px across, if given)."""
    py = period
    px = period if px is None else px
    lattice = np.random.RandomState(seed).uniform(-1.0, 1.0, (py, px))
    u = np.arange(N) / N * px
    v = np.arange(N) / N * py
    i0, j0 = np.floor(u).astype(int), np.floor(v).astype(int)
    fu, fv = smooth(u - i0)[None, :], smooth(v - j0)[:, None]
    i0, i1 = i0 % px, (i0 + 1) % px
    j0, j1 = j0 % py, (j0 + 1) % py
    a = lattice[np.ix_(j0, i0)]
    b = lattice[np.ix_(j0, i1)]
    c = lattice[np.ix_(j1, i0)]
    d = lattice[np.ix_(j1, i1)]
    return (a * (1 - fu) + b * fu) * (1 - fv) + (c * (1 - fu) + d * fu) * fv


def fbm(period, octaves, seed, gain=0.5):
    total = np.zeros((N, N))
    norm = 0.0
    for o in range(octaves):
        amp = gain ** o
        total += amp * pnoise(period * 2 ** o, seed * 17 + o)
        norm += amp
    return total / norm


def worley(cells, seed):
    """Periodic Worley noise: F1, F2 (distances in cell units) and the id of the nearest feature point."""
    rng = np.random.RandomState(seed)
    pts = rng.uniform(0.0, 1.0, (cells, cells, 2))
    ids = rng.uniform(0.0, 1.0, (cells, cells))
    u = np.arange(N) / N * cells
    X, Y = np.meshgrid(u, u)
    ci, cj = np.floor(X).astype(int), np.floor(Y).astype(int)
    f1 = np.full((N, N), 1e9)
    f2 = np.full((N, N), 1e9)
    nid = np.zeros((N, N))
    for dj in (-1, 0, 1):
        for di in (-1, 0, 1):
            ii, jj = (ci + di) % cells, (cj + dj) % cells
            px = ci + di + pts[jj, ii, 0]
            py = cj + dj + pts[jj, ii, 1]
            d = np.hypot(X - px, Y - py)
            closer = d < f1
            f2 = np.where(closer, f1, np.minimum(f2, d))
            nid = np.where(closer, ids[jj, ii], nid)
            f1 = np.where(closer, d, f1)
    return f1, f2, nid


def blur(img, r):
    """Periodic box blur of radius r pixels."""
    out = np.zeros_like(img)
    for k in range(-r, r + 1):
        out += np.roll(img, k, axis=1)
    img2 = out / (2 * r + 1)
    out = np.zeros_like(img)
    for k in range(-r, r + 1):
        out += np.roll(img2, k, axis=0)
    return out / (2 * r + 1)


def strokes(count, seed, length, direction=(math.pi / 2, 0.7), curl=0.4, thick=2, hrange=(0.3, 1.0)):
    """Thin curved strokes (grass blades, straw) drawn wrapping round the image edges. Returns the height of
    the topmost stroke per pixel, a random tone per stroke (0..1) and a coverage mask. direction = (mean angle,
    spread); angles are in image space, so pi/2 points down the image."""
    rng = np.random.RandomState(seed)
    x0, y0 = rng.uniform(0, N, count), rng.uniform(0, N, count)
    ang = direction[0] + rng.uniform(-direction[1], direction[1], count)
    ln = rng.uniform(length[0], length[1], count)
    bend = rng.uniform(-curl, curl, count)
    base_h = rng.uniform(hrange[0], hrange[1], count)
    tone = rng.uniform(0.0, 1.0, count)
    steps = int(length[1] / 0.8) + 1
    t = np.linspace(0.0, 1.0, steps)[None, :]
    a = ang[:, None] + bend[:, None] * t ** 2
    # integrate the direction so the stroke bends
    xs = x0[:, None] + np.cos(a) * ln[:, None] * t
    ys = y0[:, None] + np.sin(a) * ln[:, None] * t
    hv = base_h[:, None] * (0.55 + 0.45 * t)  # tips stand higher than the roots
    tv = np.repeat(tone[:, None], steps, axis=1) * (0.6 + 0.4 * t)
    order = np.argsort(base_h)
    xs, ys, hv, tv = xs[order], ys[order], hv[order], tv[order]
    height = np.zeros((N, N))
    tonemap = np.zeros((N, N))
    cover = np.zeros((N, N))
    offsets = [(0, 0), (1, 0), (0, 1), (1, 1)][: max(1, thick)]
    for ox, oy in offsets:
        ix = (np.floor(xs).astype(int) + ox) % N
        iy = (np.floor(ys).astype(int) + oy) % N
        height[iy.ravel(), ix.ravel()] = hv.ravel()
        tonemap[iy.ravel(), ix.ravel()] = tv.ravel()
        cover[iy.ravel(), ix.ravel()] = 1.0
    return height, tonemap, cover


def lerp(a, b, t):
    t = np.asarray(t)[..., None] if np.ndim(t) == 2 else t
    return np.asarray(a) * (1 - t) + np.asarray(b) * t


def col(r, g, b):
    return np.array([r, g, b], float)


# ---------------------------------------------------------------------------------------------------------
# Maps from a height field
# ---------------------------------------------------------------------------------------------------------

def normal_map(h, strength):
    """OpenGL tangent-space normal (+Y up the image) from a height field in 0..1; `strength` scales the slope."""
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5 * strength  # per image row (down)
    n = np.stack([-dx, dy, np.ones_like(h)], axis=-1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n * 0.5 + 0.5


def occlusion(h, radius=7, strength=2.5):
    return np.clip(1.0 - np.clip(blur(h, radius) - h, 0.0, None) * strength, 0.35, 1.0)


def finish(albedo, h, rough, normal_strength, ao_strength=2.5, ao_radius=7):
    ao = occlusion(h, ao_radius, ao_strength)
    return {"albedo": np.clip(albedo, 0, 1), "normal": normal_map(h, normal_strength),
            "orm": np.stack([ao, np.clip(rough, 0, 1), np.zeros_like(ao)], axis=-1)}


# ---------------------------------------------------------------------------------------------------------
# Terrain sets. Colours are sRGB, muted and desaturated.
# ---------------------------------------------------------------------------------------------------------

def set_grass():
    mid = fbm(12, 3, 102)
    fine_tone = fbm(48, 2, 104)
    base = lerp(col(0.17, 0.21, 0.09), col(0.27, 0.31, 0.13), 0.5 + 0.5 * mid)
    h1, t1, c1 = strokes(16000, 11, (8, 22), (math.pi / 2, 1.2), 0.5, 2, (0.15, 0.55))
    h2, t2, c2 = strokes(7000, 12, (24, 56), (math.pi / 2, 1.0), 0.6, 2, (0.5, 1.0))
    dry = smoothstep(0.0, 0.7, fbm(6, 4, 101)) * 0.5  # faint drier patches, small enough not to read as a landmark
    dark, light = col(0.17, 0.21, 0.09), col(0.50, 0.55, 0.26)
    straw = col(0.52, 0.47, 0.27)

    def blade_colour(t, h):
        c = lerp(dark, light, (t ** 1.3) * (0.4 + 0.6 * h))
        return lerp(c, straw * (0.6 + 0.4 * t[..., None]), dry)

    albedo = base
    albedo = np.where(c1[..., None] > 0, blade_colour(t1, h1), albedo)
    albedo = np.where(c2[..., None] > 0, blade_colour(t2, h2), albedo)
    h = np.maximum(h1 * 0.6, h2) + 0.08 * fbm(32, 2, 103)
    h = blur(h, 1)
    rough = 0.82 + 0.1 * mid + 0.06 * (c2 > 0)
    return finish(albedo * (0.92 + 0.16 * fine_tone[..., None]), h, rough, 26.0, 3.0, 6)


def set_moss():
    f1, f2, nid = worley(40, 201)
    cushion = 1.0 - np.clip(f1 / 0.8, 0, 1)
    bump = 0.55 * cushion + 0.3 * fbm(48, 3, 202) + 0.15 * fbm(16, 2, 203)
    tone = 0.5 + 0.5 * fbm(8, 3, 204)
    base = lerp(col(0.17, 0.22, 0.10), col(0.30, 0.35, 0.16), np.clip(tone * 0.6 + cushion * 0.5, 0, 1))
    lichen = smoothstep(0.62, 0.72, fbm(96, 2, 205))
    base = lerp(base, col(0.52, 0.54, 0.40), lichen * 0.5)
    base = base * (0.85 + 0.3 * nid[..., None])
    h = (bump - bump.min()) / (bump.max() - bump.min())
    return finish(base, h, 0.93 - 0.08 * cushion, 18.0, 3.5, 8)


def set_straw():
    h1, t1, c1 = strokes(7000, 301, (30, 90), (0.0, math.pi), 0.8, 2, (0.2, 1.0))
    h2, t2, c2 = strokes(4000, 302, (40, 110), (0.0, math.pi), 0.9, 2, (0.2, 1.0))
    under = lerp(col(0.26, 0.22, 0.12), col(0.36, 0.31, 0.17), 0.5 + 0.5 * fbm(10, 4, 303))
    dark, light = col(0.34, 0.28, 0.15), col(0.70, 0.64, 0.40)
    albedo = under
    for h_, t_, c_ in ((h1, t1, c1), (h2, t2, c2)):
        blade = lerp(dark, light, (t_ ** 1.1) * (0.5 + 0.5 * h_))
        albedo = np.where(c_[..., None] > 0, blade, albedo)
    h = np.maximum(h1, h2) * 0.8 + 0.1 * fbm(20, 2, 304)
    h = blur(h, 1)
    albedo = albedo * (0.92 + 0.16 * fbm(5, 3, 305)[..., None])
    return finish(albedo, h, 0.85 + 0.1 * fbm(30, 2, 306), 22.0, 3.0, 6)


def set_mud():
    mound = 0.5 + 0.5 * fbm(7, 4, 401)
    f1, f2, nid = worley(10, 402)
    radius = 0.1 + 0.28 * (0.5 + 0.5 * fbm(40, 2, 406))  # irregular outlines
    stones = (1.0 - smoothstep(radius * 0.6, radius, f1)) * (nid > 0.55)  # a few real stones, not speckle
    wet = smoothstep(0.48, 0.78, 0.5 + 0.5 * fbm(9, 4, 403))  # puddle films: darker and smooth
    h = 0.55 * mound + 0.25 * (0.5 + 0.5 * fbm(40, 3, 404)) + 0.35 * stones
    h = (h - h.min()) / (h.max() - h.min())
    base = lerp(col(0.15, 0.12, 0.09), col(0.27, 0.21, 0.15), np.clip(mound * 0.9, 0, 1))
    base = lerp(base, col(0.09, 0.075, 0.06), wet * 0.7)
    base = lerp(base, col(0.30, 0.28, 0.25) * (0.6 + 0.6 * nid[..., None]) * (0.7 + 0.5 * mound[..., None]), stones * 0.85)
    rough = 0.78 - 0.5 * wet + 0.1 * fbm(25, 2, 405)
    h = h * (1.0 - 0.5 * wet)  # puddles are flat
    return finish(base, h, rough, 16.0, 2.5, 8)


def set_sand():
    warp = fbm(5, 3, 501)
    ripple = np.sin(2 * math.pi * (26 * (np.arange(N)[:, None] / N) + 3 * (np.arange(N)[None, :] / N) + 1.6 * warp))
    grain = fbm(256, 2, 502)
    h = 0.5 + 0.28 * ripple + 0.12 * grain + 0.1 * fbm(10, 3, 503)
    h = (h - h.min()) / (h.max() - h.min())
    patch = 0.5 + 0.5 * fbm(8, 3, 504)
    base = lerp(col(0.58, 0.53, 0.41), col(0.40, 0.36, 0.28), np.clip(patch * 0.8, 0, 1))
    base = base * (0.93 + 0.07 * ripple[..., None]) * (0.95 + 0.1 * grain[..., None])
    return finish(base, h, 0.93 + 0.05 * grain, 7.0, 1.5, 5)


def afbm(rows, cols, octaves, seed, gain=0.5):
    """Anisotropic periodic fbm: `rows` lattice cells down the image, `cols` across it. Few cells across and many
    down gives streaks that run along X; the opposite gives vertical streaks."""
    total = np.zeros((N, N))
    norm = 0.0
    for o in range(octaves):
        amp = gain ** o
        total += amp * pnoise(rows * 2 ** o, seed * 19 + o, px=cols * 2 ** o)
        norm += amp
    return total / norm


def set_rock():
    """Weathered bedded cliff stone. Beds run along the image's X axis (horizontal stripes) with uneven
    thickness that pinches and swells, ragged bedding crevices, fractures that follow the bedding and others that
    wander across it, a few vertical joints, and dirt, moss and lichen gathered in the crevices. There are no
    cells, and the colour drifts broadly, so 8 m tiles do not repeat at a glance."""
    u = np.arange(N)[None, :] / N
    v = np.arange(N)[:, None] / N
    K = 14  # beds per tile on average
    vw = (v + 0.018 * np.sin(2 * math.pi * (2 * v) + 1.0) + 0.011 * np.sin(2 * math.pi * (5 * v) + 2.0)
          + 0.006 * np.sin(2 * math.pi * (13 * v) + 0.5))
    warp = 0.5 * fbm(2, 3, 601) + 0.35 * afbm(7, 2, 3, 602) + 0.12 * fbm(12, 3, 616)
    phase = K * vw + warp + 0.07 * afbm(60, 9, 3, 617)  # the last term makes the bed edges ragged
    band = np.floor(phase)
    frac = phase - band
    bi = band.astype(int) % K
    rng = np.random.RandomState(603)
    tone_b = rng.uniform(0.0, 1.0, K)[bi]
    warm_b = (rng.uniform(0.0, 1.0, K) > 0.7).astype(float)[bi]
    prot_b = rng.uniform(0.0, 1.0, K)[bi]
    strength_b = rng.uniform(0.4, 1.0, K)[bi]

    # bedding crevices: shallow, ragged and mostly broken up, only some beds have a deep one
    breaks = smoothstep(0.3, 0.6, 0.5 + 0.5 * afbm(40, 4, 3, 604))
    width = 0.025 + 0.05 * (0.5 + 0.5 * afbm(30, 4, 2, 605))
    bed_crev = (1.0 - smoothstep(0.0, width, frac)) * (0.2 + 0.8 * breaks) * strength_b
    # fractures parallel to the bedding but wandering off it, and sparse
    wobble = afbm(50, 4, 3, 606)
    crack_line = 1.0 - smoothstep(0.0, 0.05, np.abs(np.sin(math.pi * (phase * 2.0 + 1.6 * wobble))))
    crack_here = smoothstep(0.64, 0.82, 0.5 + 0.5 * afbm(24, 3, 3, 607))
    wander = crack_line * crack_here
    # irregular fissures that cut across the bedding in any direction
    fiss_n = np.abs(fbm(16, 4, 618))
    fissure = smoothstep(0.985, 0.998, 1.0 - fiss_n) * smoothstep(0.3, 0.6, 0.5 + 0.5 * fbm(6, 3, 619))
    # a few short vertical joints
    ux = u + 0.010 * fbm(16, 3, 608) + 0.02 * (frac - 0.5) * (rng.uniform(-1, 1, K)[bi])
    joints = rng.uniform(0.0, 1.0, (K, 3))
    active = (rng.uniform(0.0, 1.0, (K, 3)) > 0.62).astype(float)
    d = np.abs(((ux[..., None] - joints[bi] + 0.5) % 1.0) - 0.5)
    jd = d.min(axis=-1)
    jn_active = np.take_along_axis(active[bi], d.argmin(axis=-1)[..., None], axis=-1)[..., 0]
    seg = smoothstep(0.4, 0.6, 0.5 + 0.5 * fbm(26, 2, 620))
    joint = (1.0 - smoothstep(0.0008, 0.003, jd)) * jn_active * seg * smoothstep(0.05, 0.25, frac)

    crev = np.clip(np.maximum.reduce([bed_crev, 0.7 * wander, 0.6 * fissure, 0.9 * joint]), 0, 1)
    dirt_src = np.clip(np.maximum.reduce([bed_crev, 0.7 * wander, 0.9 * joint]), 0, 1)

    grain = afbm(64, 8, 3, 609)
    fine = fbm(110, 3, 610)
    low = fbm(3, 3, 611)
    chip = fbm(34, 4, 621)
    rounding = smoothstep(0.0, 0.18, frac) * (1.0 - 0.25 * frac)
    h = 0.25 * prot_b + 0.2 * rounding + 0.1 * grain + 0.09 * fine + 0.14 * chip + 0.08 * low - 0.3 * crev
    h = (h - h.min()) / (h.max() - h.min())

    # colour: low contrast between beds, broad drift, streaks and patches instead of flat stripes
    drift = 0.5 + 0.5 * afbm(5, 3, 3, 622)
    tone = np.clip(0.1 + 0.3 * tone_b + 0.3 * drift + 0.4 * (0.5 + 0.5 * fbm(7, 4, 624)) + 0.15 * (0.5 + 0.5 * low), 0, 1)
    grey = lerp(col(0.25, 0.255, 0.27), col(0.46, 0.46, 0.46), tone)
    brown = col(0.42, 0.36, 0.29)
    warm = np.clip(0.35 * warm_b + 0.6 * smoothstep(0.55, 0.8, 0.5 + 0.5 * fbm(4, 3, 623)), 0, 0.7)
    base = lerp(grey, brown, warm)
    base = base * (0.9 + 0.2 * grain[..., None]) * (0.93 + 0.14 * fine[..., None]) * (0.92 + 0.16 * chip[..., None])
    streaks = smoothstep(0.55, 0.9, 0.5 + 0.5 * afbm(3, 36, 3, 612))
    base = base * (1.0 - 0.2 * streaks)[..., None]
    base = base * (0.85 + 0.2 * rounding)[..., None]
    near = np.clip(blur(dirt_src, 5) * 3.0, 0, 1)
    wide = np.clip(blur(dirt_src, 18) * 2.5, 0, 1)
    base = lerp(base, col(0.12, 0.105, 0.085), np.clip(near * 0.4 + blur(crev, 1) * 0.4, 0, 1))
    moss = smoothstep(0.45, 0.7, 0.5 + 0.5 * fbm(30, 3, 613)) * wide
    base = lerp(base, col(0.22, 0.27, 0.13), moss * 0.45)
    lichen = smoothstep(0.62, 0.74, 0.5 + 0.5 * fbm(70, 3, 614)) * (0.2 + 0.8 * wide)
    base = lerp(base, col(0.58, 0.60, 0.45), lichen * 0.55)
    base = lerp(base, col(0.62, 0.40, 0.14), smoothstep(0.82, 0.9, 0.5 + 0.5 * fbm(55, 2, 615)) * wide * 0.4)

    rough = 0.78 + 0.12 * grain - 0.06 * rounding + 0.12 * lichen + 0.1 * moss
    out = finish(base, h, rough, 13.0, 2.5, 10)
    out["orm"][..., 0] = np.clip(out["orm"][..., 0] * (1.0 - 0.45 * near), 0.25, 1.0)
    return out


def set_ash():
    f1, f2, nid = worley(11, 701)
    crack = (1.0 - smoothstep(0.0, 0.035, f2 - f1)) * smoothstep(0.35, 0.6, 0.5 + 0.5 * fbm(7, 3, 708))
    flake = smoothstep(0.35, 0.65, 0.5 + 0.5 * fbm(14, 3, 706)) * (1.0 - smoothstep(0.6, 0.95, f1))
    tone = 0.5 + 0.5 * fbm(5, 4, 702)
    base = lerp(col(0.13, 0.122, 0.113), col(0.27, 0.26, 0.25), np.clip(0.55 * tone + 0.5 * flake, 0, 1))
    base = base * (0.9 + 0.2 * nid[..., None] * 0.5) * (0.92 + 0.16 * fbm(70, 2, 707)[..., None])
    ember = smoothstep(0.9, 0.96, 0.5 + 0.5 * fbm(150, 2, 703)) * crack
    base = lerp(base, col(0.50, 0.20, 0.06), ember * 0.7)  # a few dying embers in the cracks
    base = base * (1.0 - 0.5 * crack[..., None])
    h = 0.5 * fbm(9, 4, 704) + 0.3 * flake + 0.2 * fbm(60, 2, 705) - 0.5 * crack
    h = (h - h.min()) / (h.max() - h.min())
    return finish(base, h, 0.96 - 0.1 * ember, 14.0, 2.5, 8)


SETS = [
    ("grass", set_grass, 4.0, "muted olive meadow seen from above, blades and clumps"),
    ("moss", set_moss, 3.0, "cushions of moss with pale lichen"),
    ("straw", set_straw, 4.0, "dry matted grass, straw"),
    ("mud", set_mud, 3.0, "wet dark soil with glossy films and small stones"),
    ("sand", set_sand, 4.0, "silt and sand with soft ripples (river beach)"),
    ("rock", set_rock, 8.0, "cold grey layered rock for steep slopes"),
    ("ash", set_ash, 4.0, "scorched earth and ash for craters"),
]


# ---------------------------------------------------------------------------------------------------------
# Water
# ---------------------------------------------------------------------------------------------------------

def wave_height(kmin, kmax, count, seed, sharp=0.6):
    """Sum of periodic waves with whole-number wave vectors (so it tiles), bent by a little noise and with
    sharpened crests. Amplitude falls with wavelength."""
    rng = np.random.RandomState(seed)
    u = np.arange(N)[None, :] / N
    v = np.arange(N)[:, None] / N
    warp = fbm(4, 3, seed + 5) * 0.03
    total = np.zeros((N, N))
    norm = 0.0
    for _ in range(count):
        k = rng.uniform(kmin, kmax)
        a = rng.uniform(0.0, 2 * math.pi)
        kx, ky = int(round(k * math.cos(a))), int(round(k * math.sin(a)))
        if kx == 0 and ky == 0:
            continue
        amp = 1.0 / math.hypot(kx, ky) ** 0.8
        ph = 2 * math.pi * (kx * (u + warp) + ky * (v + warp)) + rng.uniform(0, 2 * math.pi)
        s_ = np.sin(ph)
        crest = 1.0 - np.abs(s_)  # sharp trough, soft crest
        total += amp * ((1 - sharp) * s_ + sharp * (crest * 2 - 1))
        norm += amp
    return total / norm


def water_normal(kmin, kmax, count, seed, strength):
    h = wave_height(kmin, kmax, count, seed)
    return normal_map(h * 0.5 + 0.5, strength)


def water_foam():
    f1, f2, nid = worley(30, 801)
    bubbles = 1.0 - smoothstep(0.18, 0.42, f1)
    rim = 1.0 - smoothstep(0.0, 0.1, f2 - f1)
    cloud = 0.5 + 0.5 * fbm(7, 4, 802)
    streak = smoothstep(0.35, 0.8, cloud)
    lace = np.clip(0.55 * bubbles * (0.5 + 0.5 * nid) + 0.5 * rim * 0.6, 0, 1)
    foam = np.clip(streak * (0.35 + lace), 0, 1)
    foam = foam * (0.8 + 0.2 * fbm(100, 2, 803))
    return np.clip(foam, 0, 1)


# ---------------------------------------------------------------------------------------------------------
# Files
# ---------------------------------------------------------------------------------------------------------

def write_png(path, arr):
    """8 bit PNG (grey or RGB) with the 'Sub' filter."""
    arr = np.asarray(arr)
    h, w = arr.shape[:2]
    ch = 1 if arr.ndim == 2 else arr.shape[2]
    rows = arr.reshape(h, w * ch).astype(np.uint8)
    filtered = rows.copy()
    filtered[:, ch:] = (rows[:, ch:].astype(np.int16) - rows[:, :-ch].astype(np.int16)).astype(np.uint8)
    raw = np.concatenate([np.ones((h, 1), np.uint8), filtered], axis=1).tobytes()

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 0 if ch == 1 else 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9))
    png += chunk(b"IEND", b"")
    with open(path, "wb") as fh:
        fh.write(png)


def to8(a):
    return np.round(np.clip(a, 0, 1) * 255).astype(np.uint8)


def seam_error(img):
    """(jump across the wrap-around edge, jump between neighbours inside the image), both horizontal and vertical,
    as mean absolute difference on a 0..1 scale. A seamless texture has the first about equal to the second."""
    a = np.asarray(img, float)
    if a.ndim == 3:
        a = a.mean(axis=2)
    across = 0.5 * (np.abs(a[:, 0] - a[:, -1]).mean() + np.abs(a[0, :] - a[-1, :]).mean())
    inside = 0.5 * (np.abs(a[:, N // 2] - a[:, N // 2 + 1]).mean() + np.abs(a[N // 2, :] - a[N // 2 + 1, :]).mean())
    return across, inside


def shaded_preview(albedo, normal, orm, tiles=3, down=2):
    """The set shaded with a low light from the upper left, tiled tiles x tiles and shrunk by `down`."""
    n = normal * 2.0 - 1.0
    light = np.array([-0.55, 0.45, 0.7])
    light /= np.linalg.norm(light)
    lam = np.clip((n * light).sum(axis=-1), 0.0, 1.0)
    lit = albedo ** 2.2 * (0.25 + 1.1 * lam[..., None]) * orm[..., 0:1]
    img = np.clip(lit, 0, 1) ** (1 / 2.2)
    img = img.reshape(N // down, down, N // down, down, 3).mean(axis=(1, 3))
    return np.tile(img, (tiles, tiles, 1))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = "mods/core/level/planet1/textures"
    preview = None
    for i, a in enumerate(argv):
        if a == "--out":
            out = argv[i + 1]
        elif a == "--preview-dir":
            preview = argv[i + 1]
    os.makedirs(out, exist_ok=True)
    if preview:
        os.makedirs(preview, exist_ok=True)
    manifest = {
        "size": N,
        "convention": {
            "albedo": "sRGB colour",
            "normal": "tangent space, OpenGL (+Y, green up the image; Godot's expected convention, no green flip); flat is (128,128,255)",
            "orm": "linear data: R = ambient occlusion, G = roughness, B = metallic (0)",
        },
        "sets": {},
        "water": {},
    }
    print("[tex] %-14s %-14s %-14s" % ("file", "seam (across)", "inside (neighbours)"))
    for name, make, tile_m, note in SETS:
        maps = make()
        files = {}
        for key in ("albedo", "normal", "orm"):
            fname = "%s_%s.png" % (name, key)
            write_png(os.path.join(out, fname), to8(maps[key]))
            files[key] = fname
            across, inside = seam_error(to8(maps[key]) / 255.0)
            print("[tex] %-14s %.4f         %.4f" % (fname, across, inside))
        manifest["sets"][name] = dict(files, tile_m=tile_m, note=note)
        if preview:
            write_png(os.path.join(preview, "r4_%s.png" % name),
                      to8(shaded_preview(maps["albedo"], maps["normal"], maps["orm"])))
    for key, periods, seed, strength, tile_m, note in (
            ("normal_large", (2, 9, 44), 811, 60.0, 24.0, "broad slow swell, for the first water normal scroll"),
            ("normal_small", (10, 48, 160), 821, 60.0, 5.0, "fine ripples, for the second scroll")):
        nm = water_normal(*periods, seed, strength)
        fname = "water_%s.png" % key
        write_png(os.path.join(out, fname), to8(nm))
        across, inside = seam_error(to8(nm) / 255.0)
        print("[tex] %-14s %.4f         %.4f" % (fname, across, inside))
        manifest["water"][key] = {"file": fname, "tile_m": tile_m, "note": note}
        if preview:
            lit = np.clip(((nm * 2 - 1) * np.array([-0.4, 0.5, 0.77])).sum(axis=-1), 0, 1)
            sky = np.stack([0.16 + 0.6 * lit * 0.5, 0.2 + 0.6 * lit * 0.5, 0.26 + 0.6 * lit * 0.55], axis=-1)
            sky = sky.reshape(N // 2, 2, N // 2, 2, 3).mean(axis=(1, 3))
            write_png(os.path.join(preview, "r4_water_%s.png" % key), to8(np.tile(sky, (3, 3, 1))))
    foam = water_foam()
    write_png(os.path.join(out, "water_foam.png"), to8(foam))
    across, inside = seam_error(to8(foam) / 255.0)
    print("[tex] %-14s %.4f         %.4f" % ("water_foam.png", across, inside))
    manifest["water"]["foam"] = {"file": "water_foam.png", "tile_m": 6.0,
                                 "note": "grey foam mask (all channels equal), white = foam"}
    if preview:
        f = foam.reshape(N // 2, 2, N // 2, 2).mean(axis=(1, 3))
        write_png(os.path.join(preview, "r4_water_foam.png"), to8(np.tile(f, (3, 3))))
    with open(os.path.join(out, "textures.json"), "w") as fh:
        json.dump(manifest, fh, indent=2)
        fh.write("\n")
    print("[tex] %d sets + water -> %s" % (len(SETS), out))


if __name__ == "__main__":
    main()
