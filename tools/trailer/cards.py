"""Draws what is laid over the trailer: cards.py <repo> <out dir>. Titles as transparent
pictures. Needs Pillow."""
import pathlib
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

repo, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)
W, H = 1920, 1080
BONE, INK, COLD = (233, 228, 214), (12, 16, 24), (126, 205, 226)
TITLE = str(repo / "assets/fonts/SofiaSansExtraCondensed-Italic.ttf")
TEXT = str(repo / "assets/fonts/FiraSansCondensed-SemiBold.ttf")


def line(text, font, size, color, spacing=0.0):
    """One line of text with a dark outline and a soft shadow, cut to its size."""
    f = ImageFont.truetype(font, size)
    step = spacing * size
    width = sum(f.getlength(c) + step for c in text) - step
    pad = size // 2
    layer = Image.new("RGBA", (int(width) + pad * 2, int(size * 1.3) + pad * 2), (0, 0, 0, 0))
    shade = Image.new("RGBA", layer.size, (0, 0, 0, 0))
    for picture, fill, stroke in ((shade, (*INK, 255), size // 12), (layer, (*color, 255), 0)):
        d = ImageDraw.Draw(picture)
        x = pad
        for c in text:
            d.text((x, pad), c, font=f, fill=fill, stroke_width=stroke, stroke_fill=(*INK, 255))
            x += f.getlength(c) + step
    soft = shade.filter(ImageFilter.GaussianBlur(size / 9))
    crisp = Image.new("RGBA", layer.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(crisp)
    x = pad
    for c in text:
        d.text((x, pad), c, font=f, fill=(*INK, 255), stroke_width=max(2, size // 30), stroke_fill=(*INK, 255))
        x += f.getlength(c) + step
    return Image.alpha_composite(Image.alpha_composite(soft, crisp), layer)


def card(name, big, small="", at="left", size=170):
    """A title: at the lower left, or in the middle."""
    page = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    a = line(big, TITLE, size, BONE, 0.03)
    b = line(small, TEXT, int(size * 0.27), COLD, 0.12) if small else None
    if at == "middle":
        page.alpha_composite(a, ((W - a.width) // 2, int(H * 0.40 - a.height / 2)))
        if b:
            page.alpha_composite(b, ((W - b.width) // 2, int(H * 0.40 + size * 0.52)))
    else:
        page.alpha_composite(a, (110 - size // 2, H - 170 - size // 2 - int(size * 1.3)))
        if b:
            page.alpha_composite(b, (116 - int(size * 0.27) // 2, H - 190 - int(size * 0.13)))
    page.save(out / f"{name}.png")


card("planet", "ТИХИЕ РАВНИНЫ", "Здесь было громко", size=150)
card("spearman", "КОПЕЙЩИК", size=190)
card("walker", "ШЕСТИНОГ", size=190)
card("climb", "ОНИ ЛЕЗУТ ПО СТЕНАМ", size=150)
card("storm", "ДЕРЖИТЕСЬ ВМЕСТЕ", size=150)
card("boss", "ГНИЛОЕ ДРЕВО", size=190)
card("away", "УСПЕЙ УЛЕТЕТЬ", size=170)
card("title", "DIRECTION DOWN", "КООПЕРАТИВНЫЙ РОУГЛАЙК", at="middle", size=290)
