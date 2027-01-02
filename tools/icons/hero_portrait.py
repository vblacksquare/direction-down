"""Turns painted busts, cut out of their backgrounds, into the heroes' portraits: an ink stencil in three tones
(ink, the hero's colour darkened, bone) on a torn plate of that colour, like the slabs of the interface. The head stands out
over the plate's upper edge.

    uv run --with pillow --with numpy python tools/icons/hero_portrait.py SOURCE_DIR OUT_DIR [ID...]

SOURCE_DIR holds <id>.png with a transparent background; OUT_DIR gets hero_<id>.png, 256x256.
"""

import sys

import numpy as np
from PIL import Image, ImageFilter

# id: the square to take (left, top, side), the hero's colour, the shares of the figure darker than each next tone, and how
# much is smoothed away (odd).
HEROES = {
    "navij": ((70, 40, 760), (74, 205, 214), (0.60, 0.88), 13),
    "toll": ((75, 45, 560), (158, 176, 146), (0.48, 0.86), 5),
    "ruda": ((80, 25, 650), (232, 88, 36), (0.46, 0.80), 7),
    "hex": ((30, 50, 745), (140, 172, 208), (0.46, 0.80), 9),
    "ante": ((60, 20, 740), (214, 168, 74), (0.46, 0.80), 5),
}
INK = np.array([9.0, 9.0, 12.0])
BONE = np.array([236.0, 228.0, 210.0])
SIDE = 512
# Where the plate begins, and down to where the figure may stand out over its sides.
PLATE_TOP = 92
FREE = 200
OUT = 256


def filtered(channel, *filters):
    """A 0..1 picture through Pillow's filters."""
    img = Image.fromarray((channel * 255).clip(0, 255).astype(np.uint8))
    for f in filters:
        img = img.filter(f)
    return np.asarray(img).astype(float) / 255


def torn(rng, rough, step=14):
    knots = rng.uniform(-1, 1, SIDE // step + 3)
    along = np.arange(SIDE)
    return np.interp(along / step, np.arange(len(knots)), knots) * rough + rng.uniform(-1, 1, SIDE) * rough * 0.12


def within(rng, top, bottom, left, right, rough):
    """A slab with ragged edges that leans like those of the interface: 1 inside, 0 outside."""
    y, x = np.mgrid[0:SIDE, 0:SIDE]
    lean = 26 * (1 - y / SIDE)
    over, under = (torn(rng, rough)[None, :] for _ in range(2))
    start, end = (torn(rng, rough)[:, None] for _ in range(2))
    return ((y - top - over).clip(0, 1) * (bottom + under - y).clip(0, 1)
        * (x - left - lean - start).clip(0, 1) * (right + lean + end - x).clip(0, 1))


def stencil(source, hero):
    (left, top, side), colour, shares, smooth = HEROES[hero]
    hue = np.array(colour, float)
    img = Image.open(source).convert("RGBA").crop((left, top, left + side, top + side)).resize((SIDE, SIDE), Image.LANCZOS)
    pixels = np.asarray(img).astype(float) / 255
    alpha = ((pixels[..., 3] - 0.35) / 0.4).clip(0, 1)
    light = filtered(pixels[..., :3] @ [0.3, 0.59, 0.11], ImageFilter.MedianFilter(smooth), ImageFilter.GaussianBlur(1.6))
    # What glows counts as bright, whatever its colour.
    light = np.maximum(light, filtered(pixels[..., :3].max(2), ImageFilter.MedianFilter(7)) * 0.8)
    # Each part against what is round it, so that a face in the shade of a hood is still drawn.
    light = light + 0.9 * (light - filtered(light * alpha, ImageFilter.GaussianBlur(45)) / np.maximum(filtered(alpha, ImageFilter.GaussianBlur(45)), 0.05))
    rgb = np.broadcast_to(INK, (SIDE, SIDE, 3))
    for tone, share in zip((hue * 0.5, BONE), shares):
        over = ((light - np.quantile(light[alpha > 0.5], share)) / 0.012 + 0.5).clip(0, 1)[..., None]
        rgb = rgb * (1 - over) + tone * over
    rng = np.random.default_rng(4)
    plate = within(rng, PLATE_TOP, SIDE - 14, 14, SIDE - 40, 7)
    # Nothing is cut off straight where the painting ends: a blade or a barrel is torn there too.
    free = within(rng, -40, SIDE, -12, SIDE - 24, 7)
    figure = alpha * np.where(np.arange(SIDE)[:, None] < FREE, free, plate)
    behind = plate * (1 - figure)
    whole = figure + behind
    rgb = (rgb * figure[..., None] + hue * 0.9 * behind[..., None]) / np.maximum(whole, 1e-4)[..., None]
    done = np.dstack([rgb, whole * 255]).clip(0, 255).astype(np.uint8)
    return Image.fromarray(done, "RGBA").resize((OUT, OUT), Image.LANCZOS)


if __name__ == "__main__":
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    for name in sys.argv[3:] or HEROES:
        stencil(f"{sys.argv[1]}/{name}.png", name).save(f"{sys.argv[2]}/hero_{name}.png")
        print(name)
