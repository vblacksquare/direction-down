"""The icon of Ruda's field: an arrowhead of dark steel that gets stuck in a faceted ball of blood.

    uv run --with pillow python tools/icons/ruda_field.py

Writes mods/core/icons/ruda_field.png, 256 x 256: flat facets, one light from the upper left, like her other icons.
"""
import math
import os

from PIL import Image, ImageDraw

BIG = 1024
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "mods", "core", "icons", "ruda_field.png")
LINE = (28, 18, 22, 255)


def tone(color, light):
    return tuple(max(0, min(255, round(c * light))) for c in color) + (255,)


image = Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0))
draw = ImageDraw.Draw(image)

# The ball: rings of facets, lit from the upper left.
cx, cy, size = 400, 590, 350
rings, sides = [1.0, 0.72, 0.36], 10


def corner(ring, k):
    turn = math.tau * (k + 0.5 * (ring % 2)) / sides
    return cx + math.cos(turn) * size * rings[ring], cy + math.sin(turn) * size * rings[ring]


def facet(points):
    x = sum(p[0] for p in points) / len(points) - cx
    y = sum(p[1] for p in points) / len(points) - cy
    light = 0.72 - 0.55 * (x + 1.3 * y) / (size * 1.64)
    draw.polygon(points, fill=tone((205, 30, 36), light))


draw.polygon([corner(0, k) for k in range(sides)], fill=LINE, outline=LINE, width=44)
for ring in range(len(rings) - 1):
    for k in range(sides):
        step = ring % 2
        facet([corner(ring, k), corner(ring, k + 1), corner(ring + 1, k + step)])
        facet([corner(ring + 1, k + step), corner(ring + 1, k + step + 1), corner(ring, k + 1)])
facet([corner(2, k) for k in range(sides)])

# The shot, coming from the upper right, its point in the ball.
way = (-math.sqrt(0.5), math.sqrt(0.5))
side = (way[1], -way[0])


def on(along, aside):
    return 470 + way[0] * along + side[0] * aside, 520 + way[1] * along + side[1] * aside


tip, left, right, notch = on(0, 0), on(-330, -120), on(-330, 120), on(-255, 0)
shaft = [on(-255, -34), on(-255, 34), on(-560, 34), on(-560, -34)]
draw.polygon(shaft, fill=tone((92, 92, 100), 0.7), outline=LINE, width=16)
draw.polygon([tip, left, notch], fill=tone((120, 122, 132), 1.0))
draw.polygon([tip, right, notch], fill=tone((120, 122, 132), 0.55))
draw.line([tip, left, notch, right, tip], fill=LINE, width=18, joint="curve")
# Where the air thickens before it.
for far, wide in ((60, 150), (125, 105)):
    arc = [on(far - abs(a) * abs(a) * 60, a * wide) for a in (-1.0, -0.5, 0.0, 0.5, 1.0)]
    draw.line(arc, fill=(255, 128, 48, 255), width=20, joint="curve")

image.resize((256, 256), Image.LANCZOS).save(OUT)
