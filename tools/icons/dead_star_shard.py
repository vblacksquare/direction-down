#!/usr/bin/env python3
"""Draws mods/core/icons/dead_star_shard.png: a black splinter of a star, its last light in the cracks.

uv run --with pillow --with numpy tools/icons/dead_star_shard.py [out.png]"""
import math
import random
import sys

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

SIZE = 1024
OUT = 256
LIGHT = np.array([-0.45, 0.75, 0.5]) / np.linalg.norm([-0.45, 0.75, 0.5])
DARK, MID, PALE = np.array([20, 17, 30]), np.array([96, 86, 128]), np.array([186, 176, 220])
GLOW = (190, 160, 255)

rng = random.Random(7)


def turn(points, tilt_x, tilt_z):
    cx, sx, cz, sz = math.cos(tilt_x), math.sin(tilt_x), math.cos(tilt_z), math.sin(tilt_z)
    rx = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])
    rz = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    return points @ rx.T @ rz.T


def splinter(foot, height, width, down, lean, sides=6):
    """A crystal with two points: its facets as (corners, normal)."""
    spin = rng.random()
    belt = np.array([[math.cos(math.tau * (k + spin) / sides) * width * rng.uniform(0.82, 1.15), rng.uniform(-0.1, 0.12) * height,
                      math.sin(math.tau * (k + spin) / sides) * width * rng.uniform(0.82, 1.15)] for k in range(sides)])
    shoulder = belt * np.array([0.72, 1, 0.72]) + np.array([0, height * 0.52, 0])
    top, low = np.array([[width * 0.15, height, 0]]), np.array([[-width * 0.1, -down, 0]])
    every = turn(np.vstack([belt, shoulder, top, low]), *lean) + np.array(foot)
    b, s, t, l = every[:sides], every[sides:2 * sides], every[-2], every[-1]
    faces = []
    for k in range(sides):
        n = (k + 1) % sides
        for face in ([b[k], b[n], s[n], s[k]], [s[k], s[n], t], [b[n], b[k], l]):
            normal = np.cross(face[1] - face[0], face[2] - face[0])
            normal = normal / np.linalg.norm(normal)
            middle = np.mean(face, axis=0)
            if normal @ (middle - (np.array(foot) + np.array([0, height * 0.2, 0]))) < 0:
                normal = -normal
            faces.append((face, normal))
    return faces


def flat(p):
    return (SIZE * (0.5 + p[0] * 0.41), SIZE * (0.565 - p[1] * 0.41))


def square(box, margin=26):
    """The icon fills its square, as the others do."""
    half = max(box[2] - box[0], box[3] - box[1]) / 2 + margin
    x, y = (box[0] + box[2]) / 2, (box[1] + box[3]) / 2
    return x - half, y - half, x + half, y + half


def main():
    crystals = [splinter((0.0, 0.0, 0.0), 1.32, 0.34, 0.98, (0.12, -0.14)),
                splinter((0.36, -0.12, 0.12), 0.78, 0.2, 0.55, (0.2, -0.72)),
                splinter((-0.36, -0.16, 0.1), 0.72, 0.19, 0.5, (0.15, 0.66)),
                splinter((0.18, -0.3, 0.32), 0.46, 0.15, 0.42, (0.35, -0.32)),
                splinter((-0.16, -0.26, 0.3), 0.5, 0.13, 0.36, (0.3, 0.38))]
    faces = sorted((f for c in crystals for f in c if f[1][2] > 0.0), key=lambda f: np.mean(f[0], axis=0)[2])
    image = Image.new("RGBA", (SIZE, SIZE))
    draw = ImageDraw.Draw(image)
    outline = Image.new("L", (SIZE, SIZE))
    around = ImageDraw.Draw(outline)
    for corners, normal in faces:
        spots = [flat(p) for p in corners]
        around.polygon(spots, fill=255)
        lit = max(float(normal @ LIGHT), 0.0) ** 1.3
        tone = DARK + (MID - DARK) * min(lit * 1.7, 1.0) + (PALE - MID) * max(lit - 0.62, 0.0) * 1.5
        draw.polygon(spots, fill=tuple(int(c) for c in tone) + (255,))
        # A worn edge towards the light.
        for k, spot in enumerate(spots):
            after = spots[(k + 1) % len(spots)]
            edge = tuple(int(c) for c in np.minimum(tone * 1.5 + 14, 255))
            draw.line([spot, after], fill=edge + (255,), width=5 if lit > 0.35 else 2)
    body = outline.copy()

    # Strokes of a brush, along the crystals.
    strokes = Image.new("RGBA", (SIZE, SIZE))
    brush = ImageDraw.Draw(strokes)
    for _ in range(420):
        x, y = rng.uniform(150, 870), rng.uniform(60, 960)
        long, slope = rng.uniform(20, 90), rng.uniform(-0.25, 0.25)
        shade = (210, 200, 245) if rng.random() < 0.45 else (6, 4, 14)
        brush.line([(x, y), (x + long * slope, y - long)], fill=shade + (rng.randint(10, 34),), width=rng.randint(3, 11))
    strokes = strokes.filter(ImageFilter.GaussianBlur(1.6))
    strokes.putalpha(ImageChops.multiply(strokes.getchannel("A"), body))
    image = Image.alpha_composite(image, strokes)

    # The light in the cracks.
    cracks = Image.new("L", (SIZE, SIZE))
    line = ImageDraw.Draw(cracks)

    def crack(x, y, angle, length, width):
        while length > 0:
            step = rng.uniform(28, 62)
            nx, ny = x + math.cos(angle) * step, y + math.sin(angle) * step
            line.line([(x, y), (nx, ny)], fill=255, width=max(int(width), 2))
            line.ellipse([nx - width / 2, ny - width / 2, nx + width / 2, ny + width / 2], fill=255)
            if width > 6 and rng.random() < 0.5:
                crack(nx, ny, angle + rng.choice([-0.9, 0.9]), length * 0.4, width * 0.5)
            x, y, length, width, angle = nx, ny, length - step, width * 0.87, angle + rng.uniform(-0.5, 0.5)

    heart = (SIZE * 0.5, SIZE * 0.55)
    for angle in (-1.45, 0.6, 1.75, -2.8):
        crack(*heart, angle, 300 if angle < 0 else 210, 14)
    line.polygon([(heart[0] + math.cos(math.tau * k / 9) * r, heart[1] + math.sin(math.tau * k / 9) * r * 1.35)
                  for k, r in enumerate([30, 15, 34, 18, 27, 16, 35, 15, 24])], fill=255)
    cracks = ImageChops.multiply(cracks, body)
    for blur, strength in ((40, 0.3), (12, 0.45), (0, 1.0)):
        layer = Image.new("RGBA", (SIZE, SIZE), GLOW if blur else (240, 230, 255))
        mask = cracks.filter(ImageFilter.GaussianBlur(blur)) if blur else cracks
        mask = mask.point(lambda v, s=strength, b=blur: min(int(v * s * (2.4 if b else 1.0)), 255))
        layer.putalpha(ImageChops.multiply(mask, body))
        image = Image.alpha_composite(image, layer)

    # The dark outline the other icons have, and a breath of its light around.
    wide = body.filter(ImageFilter.MaxFilter(17)).filter(ImageFilter.GaussianBlur(2))
    halo = Image.new("RGBA", (SIZE, SIZE), GLOW)
    halo.putalpha(body.filter(ImageFilter.MaxFilter(25)).filter(ImageFilter.GaussianBlur(30)).point(lambda v: int(v * 0.3)))
    rim = Image.new("RGBA", (SIZE, SIZE), (15, 11, 26, 255))
    rim.putalpha(wide)
    image = Image.alpha_composite(Image.alpha_composite(halo, rim), image)
    image = image.crop(tuple(int(v) for v in square(body.getbbox())))
    image.resize((OUT, OUT), Image.LANCZOS).save(sys.argv[1] if len(sys.argv) > 1 else "mods/core/icons/dead_star_shard.png")


main()
