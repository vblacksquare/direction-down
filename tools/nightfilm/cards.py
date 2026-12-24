#!/usr/bin/env python3
"""Draws what is laid over the night film: cards.py <repo> <out dir>. Titles as transparent pictures, in the style of
the trailer's (tools/trailer/cards.py). Needs Pillow."""
import pathlib
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

repo, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)
W, H = 1920, 1080
BONE, INK = (233, 228, 214), (12, 16, 24)
TITLE = str(repo / "assets/fonts/SofiaSansExtraCondensed-Italic.ttf")


def line(text, size, color, spacing=0.03):
    """One line of text with a dark outline and a soft shadow, cut to its size."""
    f = ImageFont.truetype(TITLE, size)
    step = spacing * size
    width = sum(f.getlength(c) + step for c in text) - step
    pad = size // 2
    layer = Image.new("RGBA", (int(width) + pad * 2, int(size * 1.3) + pad * 2), (0, 0, 0, 0))

    def write(picture, fill, stroke):
        d = ImageDraw.Draw(picture)
        x = pad
        for c in text:
            d.text((x, pad), c, font=f, fill=fill, stroke_width=stroke, stroke_fill=(*INK, 255))
            x += f.getlength(c) + step

    shade, crisp = layer.copy(), layer.copy()
    write(shade, (*INK, 255), size // 12)
    write(crisp, (*INK, 255), max(2, size // 30))
    write(layer, (*color, 255), 0)
    soft = shade.filter(ImageFilter.GaussianBlur(size / 9))
    return Image.alpha_composite(Image.alpha_composite(soft, crisp), layer)


def card(name, text, size=108, at="left"):
    """A title: at the lower left (clear of the game's own panels and subtitles), or in the middle."""
    page = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    a = line(text, size, BONE, 0.04)
    if at == "middle":
        page.alpha_composite(a, ((W - a.width) // 2, int(H * 0.42 - a.height / 2)))
    else:
        page.alpha_composite(a, (120 - size // 2, H - 130 - size // 2 - int(size * 1.3)))
    page.save(out / f"{name}.png")


card("sky", "ДРУГОЕ НЕБО")
card("ruda", "RUDA", 130)
card("coast", "ПЕПЕЛЬНОЕ ВЗМОРЬЕ")
card("keeper", "БАКЕНЩИК")
card("city", "ПОСЛЕДНИЙ ГОРОД")
card("guardian", "СТРАЖ", 130)
card("title", "DIRECTION DOWN", 260, at="middle")
