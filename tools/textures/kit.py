"""What the drawn surfaces of the planets share (tools/textures/<planet>.py): tileable noise, painted blades, leaves and
cushions, the tones the shaders can show, and the files of a set.

The shaders (terrain.gdshader and relic.gdshader) take light and shade from a picture, from 0.3 to 1.8 of its mean,
and with `colourful` its hues; the mean colour of grass, moss and straw is the meadow's.
"""

import math

import numpy as np
from PIL import Image, ImageDraw

SIZE = 1024
OVER = 2  # drawn this many times larger, for smooth edges


def soft(a, radius):
    """A gaussian blur that wraps round the edges, so that the tile stays one."""
    f = np.fft.fftfreq(a.shape[0])
    k = np.exp(-2.0 * (np.pi * radius) ** 2 * (f[:, None] ** 2 + f[None, :] ** 2))
    return np.real(np.fft.ifft2(np.fft.fft2(a) * k))


def clouds(rng, radius):
    """Soft tileable noise, 0..1."""
    a = soft(rng.standard_normal((SIZE, SIZE)), radius)
    low, high = np.percentile(a, (2, 98))
    return np.clip((a - low) / (high - low), 0.0, 1.0)


def ink(tone, color=None):
    """A fill for an image of light (no colour) or of colour."""
    if color is None:
        return int(255 * min(tone, 1.0))
    return tuple(int(255 * min(max(c * tone, 0.0), 1.0)) for c in color)


def blade(draws, x, y, way, bend, long, wide, tone, high, color=None, lean=0.66):
    """One tapered, bent blade with a lit and a shaded half (`lean` of the light), drawn again past every edge it crosses.
    `draws`: what draws the light (or the colour, with `color`) and what draws the height."""
    left, right, middle = [], [], []
    steps = 7
    for i in range(steps + 1):
        t = i / steps
        a = way + bend * t
        half = wide * (1.0 - t) ** 0.7 * min(1.0, 0.55 + t * 2.0)
        nx, ny = -math.sin(a) * half, math.cos(a) * half
        middle.append((x, y))
        left.append((x + nx, y + ny))
        right.append((x - nx, y - ny))
        x += math.cos(a) * long / steps
        y += math.sin(a) * long / steps
    xs = [p[0] for p in left + right]
    ys = [p[1] for p in left + right]
    span = SIZE * OVER
    for ox in (-span, 0, span):
        if max(xs) + ox < 0 or min(xs) + ox > span:
            continue
        for oy in (-span, 0, span):
            if max(ys) + oy < 0 or min(ys) + oy > span:
                continue
            at = lambda line: [(px + ox, py + oy) for px, py in line]
            light, height = draws
            light.polygon(at(left + right[::-1]), fill=ink(tone, color))
            light.polygon(at(middle + right[::-1]), fill=ink(tone * lean, color))
            height.polygon(at(left + right[::-1]), fill=int(255 * high))


def leaf(draws, x, y, way, long, wide, tone, high, color):
    """One fallen leaf: a pointed oval, its one half in shade, a pale vein between them."""
    upper, lower, steps = [], [], 7
    ca, sa = math.cos(way), math.sin(way)
    for i in range(steps + 1):
        t = i / steps
        half = wide * math.sin(math.pi * t ** 0.8) * (1.0 - 0.25 * t)
        px, py = x + ca * long * (t - 0.5), y + sa * long * (t - 0.5)
        upper.append((px - sa * half, py + ca * half))
        lower.append((px + sa * half, py - ca * half))
    vein = [(x - ca * long * 0.62, y - sa * long * 0.62), (x + ca * long * 0.42, y + sa * long * 0.42)]
    for ox, oy in around(upper + lower + vein):
        at = lambda line: [(px + ox, py + oy) for px, py in line]
        draws[0].polygon(at(upper + lower[::-1]), fill=ink(tone, color))
        draws[0].polygon(at(upper + vein[::-1]), fill=ink(tone * 0.74, color))
        draws[0].line(at(vein), fill=ink(tone * 1.25, color), width=OVER)
        draws[1].polygon(at(upper + lower[::-1]), fill=int(255 * high))


def around(points):
    """The offsets at which a shape must be drawn to run on past the edges of the tile."""
    xs, ys, span = [p[0] for p in points], [p[1] for p in points], SIZE * OVER
    return [(ox, oy) for ox in (-span, 0, span) for oy in (-span, 0, span)
            if max(xs) + ox >= 0 and min(xs) + ox <= span and max(ys) + oy >= 0 and min(ys) + oy <= span]


def canvas(color, height):
    """Images to draw on, from a picture (light 0..1, or colour) and a height 0..1."""
    span = (SIZE * OVER, SIZE * OVER)
    up = lambda a: Image.fromarray((np.clip(a, 0.0, 1.0) * 255).astype(np.uint8)).resize(span, Image.BILINEAR)
    return up(color), up(height)


def shrink(image):
    return np.asarray(image.resize((SIZE, SIZE), Image.LANCZOS), float) / 255.0


def fit_tones(tone):
    """Bends light into what the shader shows, round a mean of 1: what goes past bends softly, nothing is cut flat."""
    for _ in range(4):
        away = tone / tone.mean() - 1.0
        tone = 1.0 + np.where(away > 0.0, 0.76 * np.tanh(away / 0.76), 0.68 * np.tanh(away / 0.68))
    return tone


def drawn_tones(light, broad_share, fine_share, radius=6.0):
    """Light in which a tuft as a whole stays quiet and its single blades stand out against each other."""
    broad = soft(light, radius)
    return fit_tones(1.0 + broad_share * (broad / broad.mean() - 1.0) + fine_share * (light - broad) / broad.mean())


def painted(hues, tone, mean):
    """sRGB picture of these hues with this light, of this mean (linear)."""
    return np.clip(hues / hues.mean(axis=2, keepdims=True) * tone[..., None] * mean, 0.0, 1.0) ** (1.0 / 2.2)


def relief(height, depth):
    slope_x = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * depth
    slope_y = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * depth
    normal = np.dstack([-slope_x, slope_y, np.ones_like(height)])
    return normal / np.linalg.norm(normal, axis=2)[..., None] * 0.5 + 0.5


def save(out, color, alpha, normal, occlusion, roughness):
    orm = np.dstack([occlusion, np.full_like(alpha, roughness), np.zeros_like(alpha)])
    for kind, data in (("albedo", np.dstack([color, np.clip(alpha, 0.0, 1.0)])), ("normal", normal), ("orm", orm)):
        Image.fromarray((data * 255.0).round().astype(np.uint8)).save(f"{out}_{kind}.png", optimize=True)
