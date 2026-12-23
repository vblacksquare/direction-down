"""Draws what is laid over the trailer: cards.py <repo> <out dir>. Titles as transparent pictures and the frames of the
wall of items (icons fall into it one by one). Needs Pillow."""
import pathlib
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

repo, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)
W, H = 1920, 1080
SIDE = 214  # of an item on the wall
BONE, INK, COLD = (233, 228, 214), (12, 16, 24), (126, 205, 226)
TITLE = str(repo / "assets/fonts/SofiaSansExtraCondensed-Italic.ttf")
TEXT = str(repo / "assets/fonts/FiraSansCondensed-SemiBold.ttf")
RARITY = {"white": (226, 230, 240), "green": (98, 236, 122), "red": (255, 92, 98)}
ITEMS = {  # those that fall out of chests and have a picture (mods/core/base_pack.gd)
    "white": ["power_cell", "armor_plate", "vitality_gel", "leg_servos", "mana_cell", "reflex_booster", "targeting_module",
              "nanobots", "insulation", "phase_lining", "mana_condenser"],
    "green": ["overload_coil", "living_tissue", "leech_filter", "lucky_chip", "combat_stimulant", "weakness_scanner",
              "jump_implant"],
    "red": ["star_reactor", "titan_heart", "executioner_eye", "blood_circuit", "fate_core"],
}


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


def wall(fps=60, beat=0.25, hold=16):
    """The items: a new one lands every quarter of a second."""
    tiles = []
    for rarity, ids in ITEMS.items():
        for item in ids:
            icon = Image.open(repo / "mods/core/icons" / f"{item}.png").convert("RGBA").resize((190, 190), Image.LANCZOS)
            tile = Image.new("RGBA", (SIDE, SIDE), (0, 0, 0, 0))
            d = ImageDraw.Draw(tile)
            d.rounded_rectangle((3, 3, SIDE - 4, SIDE - 4), 12, fill=(*INK, 176), outline=(*RARITY[rarity], 90), width=2)
            d.rectangle((18, SIDE - 13, SIDE - 19, SIDE - 8), fill=(*RARITY[rarity], 255))
            tile.alpha_composite(icon, (12, 8))
            tiles.append(tile)
    per_row, gap = 8, 16
    rows = (len(tiles) + per_row - 1) // per_row
    top = (H - rows * SIDE - (rows - 1) * gap) // 2
    spots = []
    for i in range(len(tiles)):
        row = i // per_row
        in_row = min(per_row, len(tiles) - row * per_row)
        left = (W - in_row * SIDE - (in_row - 1) * gap) // 2
        spots.append((left + (i % per_row) * (SIDE + gap), top + row * (SIDE + gap)))
    (out / "wall").mkdir(exist_ok=True)
    for old in (out / "wall").glob("*.png"):
        old.unlink()
    page = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    settled, land = 0, 9
    total = int(len(tiles) * beat * fps) + hold
    for frame in range(total):
        while settled < len(tiles) and frame >= int(settled * beat * fps) + land:
            page.alpha_composite(tiles[settled], spots[settled])
            settled += 1
        now = page.copy()
        for i in range(settled, len(tiles)):
            age = frame - int(i * beat * fps)
            if age < 0:
                break
            u = age / land
            scale = 1.0 + 0.9 * (1.0 - u) ** 2
            t = tiles[i].resize((int(SIDE * scale),) * 2, Image.BILINEAR)
            t.putalpha(t.getchannel("A").point(lambda a, u=u: int(a * min(1.0, u * 1.6))))
            now.alpha_composite(t, (max(0, spots[i][0] + SIDE // 2 - t.width // 2), max(0, spots[i][1] + SIDE // 2 - t.height // 2)))
        now.save(out / "wall" / f"{frame:04d}.png", compress_level=1)
    print("wall:", len(tiles), "items,", total, "frames")


card("planet", "ТИХИЕ РАВНИНЫ", "Здесь было громко", size=150)
card("spearman", "КОПЕЙЩИК", size=190)
card("walker", "ШЕСТИНОГ", size=190)
card("climb", "ОНИ ЛЕЗУТ ПО СТЕНАМ", size=150)
card("storm", "ДЕРЖИТЕСЬ ВМЕСТЕ", size=150)
card("boss", "ГНИЛОЕ ДРЕВО", size=190)
card("away", "УСПЕЙ УЛЕТЕТЬ", size=170)
card("title", "DIRECTION DOWN", "КООПЕРАТИВНЫЙ РОУГЛАЙК", at="middle", size=290)
wall()
