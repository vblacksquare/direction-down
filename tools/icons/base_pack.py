#!/usr/bin/env python3
"""Paints the icons of the base pack: things with materials and light, in 2D. Every item is a stack of
shapes; SVG filters give each shape volume, grain and gloss by its material, and the whole item an ink
outline and a cold rim light. Headless Chrome rasterises them (it has the filters Godot's SVG lacks).

Usage: tools/icons/base_pack.py [--sheet FILE] [id...]     (no ids: every icon)
Writes mods/core/icons/<id>.png. CHROME=path overrides the browser.
"""
import math
import os
import random
import subprocess
import sys
import tempfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
CHROME = os.environ.get("CHROME", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
SIZE = 256
INK = "#0b0a10"

# material: blur (roundness), height, light on flat, gloss, gloss sharpness, grain, grain frequency
MATERIALS = {
    "metal": (5, 9, .74, .85, 22, .10, ".015 .16"),
    "plate": (3, 6, .74, .60, 16, .16, ".05 .05"),
    "round": (13, 20, .70, .75, 26, .05, ".03 .03"),
    "flesh": (10, 16, .70, .80, 30, .16, ".045 .045"),
    "cloth": (8, 11, .72, .10, 6, .22, ".03 .2"),
    "stone": (6, 11, .70, .25, 9, .55, ".05 .05"),
    "gem": (2.5, 4, .80, .80, 20, .05, ".02 .02"),
    "leaf": (5, 9, .74, .45, 16, .12, ".05 .05"),
}


def filters():
    out = []
    for name, (blur, height, flat, gloss, sharp, grain, freq) in MATERIALS.items():
        out.append(f'''<filter id="m-{name}" x="-10%" y="-10%" width="120%" height="120%" color-interpolation-filters="sRGB">
<feGaussianBlur in="SourceAlpha" stdDeviation="{blur}" result="b"/>
<feTurbulence type="fractalNoise" baseFrequency="{freq}" numOctaves="4" seed="7"/>
<feColorMatrix type="matrix" values="0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 1 0 0 0 0" result="n"/>
<feComposite in="b" in2="n" operator="arithmetic" k2="1" k3="{grain}" result="h"/>
<feDiffuseLighting in="h" surfaceScale="{height}" diffuseConstant="{flat / math.sin(math.radians(48)):.3f}" lighting-color="#fff" result="d"><feDistantLight azimuth="235" elevation="48"/></feDiffuseLighting>
<feSpecularLighting in="h" surfaceScale="{height}" specularConstant="{gloss}" specularExponent="{sharp}" lighting-color="#fff6e2" result="s"><feDistantLight azimuth="235" elevation="52"/></feSpecularLighting>
<feComposite in="SourceGraphic" in2="d" operator="arithmetic" k1="1.5" k2="-.08" result="lit"/>
<feComposite in="lit" in2="s" operator="arithmetic" k2="1" k3=".85" result="g"/>
<feComposite in="g" in2="SourceAlpha" operator="in"/></filter>''')
    for r in (2, 4, 8, 14):
        out.append(f'<filter id="blur{r}" x="-60%" y="-60%" width="220%" height="220%"><feGaussianBlur stdDeviation="{r}"/></filter>')
    # Ink outline round the item, a cold rim on the side away from the light.
    out.append('''<filter id="item" x="-10%" y="-10%" width="120%" height="120%" color-interpolation-filters="sRGB">
<feMorphology in="SourceAlpha" operator="dilate" radius="3.2"/><feGaussianBlur stdDeviation=".8" result="o"/>
<feFlood flood-color="#0b0a10"/><feComposite in2="o" operator="in" result="ink"/>
<feOffset in="SourceAlpha" dx="-5" dy="-4"/><feGaussianBlur stdDeviation="1.6" result="sh"/>
<feFlood flood-color="#8fd0ff" flood-opacity=".75"/><feComposite in2="SourceAlpha" operator="in"/><feComposite in2="sh" operator="out" result="rim"/>
<feMerge><feMergeNode in="ink"/><feMergeNode in="SourceGraphic"/><feMergeNode in="rim"/></feMerge></filter>''')
    return "".join(out)


class Art:
    """One icon: `back` lies behind the outlined item, `front` over it (light, glass gloss)."""

    def __init__(self, id_):
        self.id, self.defs, self.back, self.body, self.front = id_, [], [], [], []
        self.fit = ""  # moves and scales the whole drawing into the frame

    def grad(self, *stops, a=90, radial=None):
        gid = f"{self.id}-g{len(self.defs)}"
        s = "".join(f'<stop offset="{i / max(len(stops) - 1, 1):.3f}" stop-color="{c[:7]}" stop-opacity="{int(c[7:9], 16) / 255 if len(c) == 9 else 1:.2f}"/>'
                    for i, c in enumerate(stops))
        if radial:
            cx, cy, r = radial
            self.defs.append(f'<radialGradient id="{gid}" gradientUnits="userSpaceOnUse" cx="{cx}" cy="{cy}" r="{r}">{s}</radialGradient>')
        else:
            x, y = math.cos(math.radians(a)) / 2, math.sin(math.radians(a)) / 2
            self.defs.append(f'<linearGradient id="{gid}" x1="{.5 - x:.3f}" y1="{.5 - y:.3f}" x2="{.5 + x:.3f}" y2="{.5 + y:.3f}">{s}</linearGradient>')
        return f"url(#{gid})"

    def s(self, d, fill, mat="metal", t="", line=2.4, edge=INK):
        """A solid shape of a material."""
        self.body.append(f'<g filter="url(#m-{mat})"><path transform="{t}" d="{d}" fill="{fill}"/></g>')
        if line:
            self.body.append(f'<path transform="{t}" d="{d}" fill="none" stroke="{edge}" stroke-width="{line}" stroke-linejoin="round"/>')

    def f(self, d, fill, t="", o=1.0, blur=0, to=None):
        """A flat shape: shadows, painted marks, glass."""
        fl = f' filter="url(#blur{blur})"' if blur else ""
        (self.body if to is None else to).append(f'<g{fl} opacity="{o}"><path transform="{t}" d="{d}" fill="{fill}"/></g>')

    def l(self, d, color, w, t="", o=1.0, blur=0, to=None, mat=""):
        """A stroke; with a material, a round bar."""
        fl = f' filter="url(#m-{mat})"' if mat else (f' filter="url(#blur{blur})"' if blur else "")
        out = self.body if to is None else to
        if mat:
            out.append(f'<path transform="{t}" d="{d}" fill="none" stroke="{INK}" stroke-width="{w + 4}" stroke-linecap="round" stroke-linejoin="round"/>')
        out.append(f'<g{fl} opacity="{o}"><path transform="{t}" d="{d}" fill="none" stroke="{color}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round"/></g>')

    def light(self, d, color, w=0, t="", core="#ffffff", size=8):
        """Something that glows: a filled shape, or a line of width w."""
        if w:
            self.l(d, color, w * 2.4, t, .75, size, self.front)
            self.l(d, color, w * 1.3, t, 1, 2, self.front)
            self.l(d, core, w * .6, t, 1, 0, self.front)
        else:
            self.f(d, color, t, .8, size, self.front)
            self.f(d, color, t, 1, 0, self.front)
            self.f(d, core, t, .55, 4, self.front)

    def halo(self, x, y, r, color, o=.5):
        self.f(ell(x, y, r), self.grad(color + "ff", color + "66", color + "00", radial=(x, y, r)), o=o, to=self.back)

    def svg(self):
        return (f'<svg class="i" width="{SIZE}" height="{SIZE}" viewBox="0 0 256 256"><defs>{"".join(self.defs)}</defs>'
                f'<g transform="{self.fit}">{"".join(self.back)}<g filter="url(#item)">{"".join(self.body)}</g>{"".join(self.front)}</g></svg>')


def poly(*p, r=0):
    """A closed polygon of (x, y), its corners rounded by r."""
    if not r:
        return "M" + "L".join(f"{x:.1f} {y:.1f}" for x, y in p) + "Z"
    d = ""
    for i, (x, y) in enumerate(p):
        q = []
        for ox, oy in (p[i - 1], p[(i + 1) % len(p)]):
            n = math.hypot(ox - x, oy - y)
            k = min(r / n, .5)
            q.append((x + (ox - x) * k, y + (oy - y) * k))
        d += f'{"L" if d else "M"}{q[0][0]:.1f} {q[0][1]:.1f}Q{x:.1f} {y:.1f} {q[1][0]:.1f} {q[1][1]:.1f}'
    return d + "Z"


def rect(x, y, w, h, r=0):
    return poly((x, y), (x + w, y), (x + w, y + h), (x, y + h), r=r)


def ell(x, y, a, b=None):
    b = b or a
    return f"M{x - a} {y}A{a} {b} 0 1 1 {x + a} {y}A{a} {b} 0 1 1 {x - a} {y}Z"


def flip(p):
    return [(256 - x, y) for x, y in p]


def rot(a, x=128, y=128):
    return f"rotate({a} {x} {y})"


STEEL = ("#dfe7ee", "#8e9cab", "#465160")
DARK = ("#7c8796", "#3f4856", "#1d222c")
GOLD = ("#ffe9a0", "#d99a32", "#7a4312")
COPPER = ("#ffc79a", "#c9692f", "#632711")
ORANGE = ("#ffb45c", "#e2661d", "#8a2c0c")
LEATHER = ("#a8703f", "#6d3f20", "#341a0d")


def cyl(a, c):
    """Across a cylinder: dark, light, mid, dark, bounced light."""
    return a.grad(c[2], c[1], c[0], c[1], c[2], c[2], c[1], a=0)


def reflex_booster(a):
    t = rot(24)
    a.halo(128, 128, 118, "#ffc21a", .55)
    a.s(rect(108, 4, 40, 26, 6), cyl(a, GOLD), t=t)
    a.f(rect(88, 52, 80, 152, 12), a.grad("#1a1406", "#4a340a", "#120b04", a=0), t=t)
    a.l(rect(88, 52, 80, 152, 12), INK, 3, t=t)
    a.s(rect(78, 24, 100, 38, 9), cyl(a, STEEL), t=t)
    a.s(rect(74, 48, 108, 14, 6), cyl(a, GOLD), t=t)
    a.s(rect(78, 196, 100, 38, 9), cyl(a, STEEL), t=t)
    a.s(rect(74, 192, 108, 14, 6), cyl(a, GOLD), t=t)
    a.s(rect(98, 232, 14, 20, 3), cyl(a, GOLD), t=t)
    a.s(rect(144, 232, 14, 20, 3), cyl(a, GOLD), t=t)
    a.light(poly((146, 66), (103, 134), (125, 134), (110, 190), (154, 116), (131, 116), (152, 66)), "#ffb800", t=t, core="#fff27a")
    a.f(rect(94, 66, 9, 122, 4), "#ffffff", t=t, o=.55, to=a.front)
    a.f(rect(156, 66, 5, 122, 2), "#bfe8ff", t=t, o=.4, to=a.front)


def leg_servos(a):
    a.l("M84 84L82 176", a.grad(*STEEL, a=0) if 0 else "#8b98a6", 11, mat="metal")
    a.s(rect(72, 74, 24, 58, 6), cyl(a, DARK))
    a.s(poly((92, 8), (166, 8), (156, 70), (102, 70), r=8), a.grad(*DARK, a=20))
    a.s(poly((116, 10), (172, 10), (162, 58), (124, 62), r=8), a.grad(*ORANGE, a=70), "plate")
    a.s(poly((96, 84), (156, 84), (150, 182), (102, 182), r=6), a.grad(*DARK, a=10))
    a.s(poly((114, 92), (176, 98), (170, 158), (150, 184), (116, 178), r=12), a.grad(*ORANGE, a=70), "plate")
    a.s(poly((130, 104), (160, 107), (155, 142), (134, 148), r=6), a.grad(*STEEL, a=70), "plate")
    a.s(ell(126, 78, 29), a.grad(*STEEL, a=60))
    a.s(ell(126, 78, 16), a.grad(*DARK, a=60))
    a.s(poly((92, 176), (154, 172), (218, 204), (236, 236), (84, 236), r=10), a.grad(*STEEL, a=70))
    a.s(poly((168, 184), (218, 202), (238, 236), (172, 236), r=9), a.grad(*ORANGE, a=70), "plate")
    a.s(rect(76, 230, 166, 17, 6), a.grad(*DARK))
    a.l("M112 196L152 206", INK, 4, o=.6)
    a.l("M108 210L152 218", INK, 4, o=.6)
    a.light(ell(126, 78, 6), "#36d8ff")
    a.light("M138 118L152 119M137 130L150 131", "#36d8ff", 4)


def power_cell(a):
    t = rot(-14)
    a.halo(128, 130, 116, "#ff5a1a", .5)
    a.s(rect(100, 6, 56, 34, 8), cyl(a, STEEL), t=t)
    a.s(rect(64, 44, 128, 176, 18), cyl(a, DARK), t=t)
    a.f(rect(82, 74, 92, 112, 8), a.grad("#2a0703", "#7a1c05", "#240502", a=0), t=t)
    a.l(rect(82, 74, 92, 112, 8), INK, 5, t=t)
    for i, y in enumerate((80, 116, 152)):
        a.light(rect(90, y, 76, 26, 5), ("#ff8a1f", "#ff6a14", "#ff4310")[i], t=t, core="#fff0b0", size=8)
    a.s(rect(56, 32, 144, 32, 10), cyl(a, STEEL), t=t)
    a.s(rect(56, 194, 144, 34, 10), cyl(a, STEEL), t=t)
    for x in (72, 128, 184):
        a.s(ell(x, 211, 6), a.grad(*GOLD, a=60), t=t, line=1.5)
    a.s(rect(60, 64, 16, 130, 4), a.grad(*GOLD, a=80), t=t)
    a.s(rect(180, 64, 16, 130, 4), a.grad(*GOLD, a=80), t=t)
    a.f(rect(92, 76, 9, 108, 4), "#ffffff", t=t, o=.5, to=a.front)


def targeting_module(a):
    a.s(poly((100, 56), (196, 36), (240, 60), (244, 146), (212, 178), (120, 208), r=14), a.grad(*DARK, a=60))
    a.s(poly((186, 44), (232, 62), (236, 142), (208, 166), r=10), a.grad(*STEEL, a=60), "plate")
    a.s(rect(150, 14, 44, 38, 8), cyl(a, GOLD), t=rot(-10, 172, 33))
    a.s(poly((132, 200), (222, 170), (230, 194), (144, 230), r=8), a.grad(*DARK, a=60))
    a.s(ell(100, 134, 86), a.grad(*STEEL, a=55))
    a.s(ell(100, 134, 70), a.grad(*DARK, a=235))
    a.f(ell(100, 134, 58), a.grad("#ffb09a", "#ff3b22", "#a30a0c", "#2d0207", radial=(112, 150, 74)))
    a.l(ell(100, 134, 58), INK, 5)
    for k in range(8):
        an = math.radians(k * 45 + 22)
        a.s(ell(100 + 78 * math.cos(an), 134 + 78 * math.sin(an), 4.5), a.grad(*GOLD), line=1.2)
    a.light("M100 86V112M100 156V182M52 134H78M122 134H148", "#ff5a3c", 4, core="#ffe6d8", size=4)
    a.light(ell(100, 134, 6), "#ff5a3c", size=4)
    a.f("M58 118Q66 86 98 82Q76 96 72 124Z", "#ffffff", o=.75, to=a.front)
    a.f(ell(134, 164, 9, 6), "#ffffff", o=.35, blur=2, to=a.front)


def vitality_gel(a):
    a.halo(128, 146, 112, "#ff2d3c", .45)
    body = "M84 74H172Q176 88 196 98Q216 110 216 138V204Q216 238 184 238H72Q40 238 40 204V138Q40 110 60 98Q80 88 84 74Z"
    a.f(body, a.grad("#ff8f86", "#f0263a", "#a30a24", "#4c0315", radial=(108, 132, 130)))
    a.f("M48 142Q88 128 128 140T208 136V148Q168 158 128 150T48 154Z", "#ffb0a8", o=.65)
    for x, y, r in ((74, 176, 8), (188, 166, 10), (178, 206, 6), (64, 208, 6), (196, 192, 4), (86, 156, 4)):
        a.f(ell(x, y, r), a.grad("#ffd6cf", "#ff6a6a", "#b80f2a", radial=(x - r / 3, y - r / 3, r * 1.3)), o=.9)
    a.l(body, "#3c0610", 6)
    a.l(body, "#ffc9c4", 2, o=.7)
    a.s(rect(80, 56, 96, 24, 6), cyl(a, STEEL))
    a.s(rect(66, 18, 124, 44, 12), cyl(a, DARK))
    for x in range(78, 184, 13):
        a.l(f"M{x} 26V54", INK, 3, o=.55)
    a.s(rect(90, 142, 76, 76, 12), a.grad("#fffdf4", "#e6ddcb", "#a89c8c", a=70), "plate")
    a.s(poly((118, 152), (138, 152), (138, 170), (156, 170), (156, 190), (138, 190), (138, 208), (118, 208), (118, 190), (100, 190), (100, 170), (118, 170), r=3), a.grad("#ff4b4b", "#c2122a"), "plate", line=1.5)
    a.f("M54 132Q56 112 78 104Q66 122 66 150V196Q54 190 54 170Z", "#ffffff", o=.7, to=a.front)
    a.f("M202 150Q208 180 200 216Q194 226 186 228Q196 200 196 150Z", "#ffd0d6", o=.4, to=a.front)


def nanobots(a):
    a.halo(128, 128, 104, "#2de0c0", .4)
    for q in (list, flip):
        for leg in ([(84, 104), (44, 72), (14, 98)], [(78, 134), (36, 128), (12, 164)], [(86, 162), (52, 186), (40, 234)]):
            p = q(leg)
            a.l("M" + "L".join(f"{x} {y}" for x, y in p), "#8997a8", 13, mat="metal")
            a.s(ell(*p[1], 11), a.grad(*GOLD, a=60))
    a.s("M62 140Q58 66 128 58Q198 66 194 140Q190 208 128 214Q66 208 62 140Z", a.grad(*STEEL, a=65), "round")
    a.s("M70 118Q76 70 126 64V96Q104 100 98 124Z", a.grad("#5af0d0", "#159c8c", "#07463f", a=60), "plate")
    a.s("M186 118Q180 70 130 64V96Q152 100 158 124Z", a.grad("#5af0d0", "#159c8c", "#07463f", a=60), "plate")
    a.s(ell(128, 136, 38), a.grad(*DARK, a=60))
    a.f(ell(128, 136, 28), a.grad("#eafffb", "#36f0d4", "#0a7a72", "#032a2c", radial=(128, 136, 30)))
    a.light(ell(128, 136, 11), "#4dffe4", size=8)
    a.f(ell(117, 124, 8, 6), "#ffffff", o=.95, to=a.front)
    a.s(poly((108, 186), (122, 192), (116, 212), r=3), a.grad(*GOLD))
    a.s(poly((148, 186), (134, 192), (140, 212), r=3), a.grad(*GOLD))
    a.l("M112 62Q104 34 84 26M144 62Q152 34 172 26", "#8997a8", 6, mat="metal")
    a.light(ell(84, 26, 5), "#4dffe4", size=4)
    a.light(ell(172, 26, 5), "#4dffe4", size=4)


def armor_plate(a):
    blue = ("#cfdcea", "#7187a1", "#2f3d54")
    for m in (0, 1):
        q = flip if m else list
        a.s(poly(*q([(52, 14), (88, 10), (96, 62), (58, 70)]), r=8), a.grad(*LEATHER, a=70), "cloth")
        a.s(rect(50 if not m else 170, 36, 36, 14, 4), a.grad(*GOLD))
    for i, (y, w) in enumerate(((160, 70), (184, 62), (208, 52))):
        a.s(poly((128 - w, y), (128 + w, y), (128 + w - 10, y + 34), (128, y + 44), (128 - w + 10, y + 34), r=8), a.grad(*blue, a=75), "plate")
    left = "M128 62Q112 58 100 40L60 58Q38 66 34 88Q46 104 42 128Q48 168 84 182L128 188Z"
    right = "M128 62Q144 58 156 40L196 58Q218 66 222 88Q210 104 214 128Q208 168 172 182L128 188Z"
    a.s(left, a.grad("#eaf2fa", "#8fa4bd", "#3e4e68", a=60))
    a.s(right, a.grad("#b9c9da", "#61748d", "#243044", a=60))
    a.s(poly((118, 60), (138, 60), (140, 182), (128, 196), (116, 182), r=5), a.grad(*GOLD, a=70))
    for x, y in ((62, 78), (54, 122), (76, 164), (194, 78), (202, 122), (180, 164)):
        a.s(ell(x, y, 6), a.grad(*GOLD, a=60), line=1.6)
    for d in ("M66 98L104 142", "M78 96L110 132", "M168 96L150 128"):
        a.l(d, "#1c2534", 4, o=.85)
        a.l(d, "#ffffff", 1.4, "translate(2 2)", .8)
    a.s(poly((180, 124), (198, 118), (192, 142), (176, 148), r=4), a.grad("#2b3547", "#141a26"), "plate", line=1.5)


def insulation(a):
    a.fit = "translate(4 8) scale(.94)"
    t = rot(-18)
    a.s("M92 176Q160 176 214 172L244 206Q180 224 98 214Z", a.grad("#ffb56b", "#c4551c", "#6b240c", a=60), "cloth", t=t)
    a.s(rect(76, 62, 162, 132, 20), a.grad("#ffcf94", "#f08a38", "#b2491a", "#5d1e0b"), "cloth", t=t)
    for x in range(112, 236, 30):
        a.l(f"M{x} 66Q{x + 8} 128 {x} 190", "#6b240c", 3, t=t, o=.6)
    for y in (94, 128, 162):
        a.l(f"M116 {y}H234", "#6b240c", 2.4, t=t, o=.5)
    for x in (124, 192):
        a.s(rect(x, 56, 20, 144, 5), a.grad(*LEATHER), "cloth", t=t)
        a.s(rect(x - 5, 100, 30, 28, 5), a.grad(*STEEL, a=60), t=t)
        a.f(rect(x + 3, 107, 14, 14, 2), "#2a150b", t=t)
    a.s(ell(78, 128, 46, 68), a.grad("#e9eef2", "#aab4bf", "#59636f", a=60), "cloth", t=t)
    d = ""
    for i in range(150):
        k = i / 149
        an = k * math.tau * 3.4
        d += f'{"L" if d else "M"}{78 + 42 * (1 - k * .93) * math.cos(an):.1f} {128 + 63 * (1 - k * .93) * math.sin(an):.1f}'
    a.l(d, "#8a3a14", 9, t=t)
    a.l(d, "#ffb066", 4.5, t=t)
    a.l(d, "#fff0d8", 1.3, t=t + " translate(-1.500 -2)", o=.8)


def phase_lining(a):
    cloak = "M128 14Q176 18 188 74Q192 104 208 140Q226 188 230 240Q206 232 192 242Q172 230 152 242Q128 230 104 242Q84 230 64 242Q50 232 26 240Q30 188 48 140Q64 104 68 74Q80 18 128 14Z"
    for dx, o in ((34, .3), (18, .5)):
        a.f(cloak, a.grad("#d6a6ffff", "#7b4bffcc", "#22d3ff00"), f"translate({dx} -2) scale(.94)", o, 2, a.back)
    a.halo(128, 128, 122, "#8a4dff", .4)
    t = "translate(-10 4) scale(.98)"
    a.s(cloak, a.grad("#a679ff", "#5a2fc0", "#2a1266", a=70), "cloth", t=t)
    for d in ("M84 120Q62 176 58 236", "M108 150Q96 196 98 238", "M150 150Q160 196 160 238", "M174 120Q194 176 202 236"):
        a.l(d, "#1a0a45", 9, t=t, o=.6, blur=2)
        a.l(d, "#cfb0ff", 3, t=t + " translate(-7 0)", o=.6)
    a.f("M128 40Q162 46 164 88Q160 126 128 140Q96 126 92 88Q94 46 128 40Z", a.grad("#04020c", "#0d0630", "#3a1c9a", radial=(128, 78, 74)), t=t)
    a.l("M128 40Q162 46 164 88Q160 126 128 140Q96 126 92 88Q94 46 128 40Z", "#d4b8ff", 4, t=t)
    a.s(poly((128, 128), (146, 146), (128, 166), (110, 146), r=3), a.grad(*GOLD, a=60), t=t)
    a.light(ell(128, 147, 6), "#46e8ff", t=t, size=4)
    a.light(poly((106, 86), (122, 92), (110, 96)), "#46e8ff", t=t, size=4)
    a.light(poly((150, 86), (134, 92), (146, 96)), "#46e8ff", t=t, size=4)
    a.light("M20 238Q50 230 64 240Q84 228 104 240Q128 228 152 240Q172 228 192 240Q206 230 226 238", "#8a6dff", 3, t=t, core="#d8f6ff", size=4)


def crystal(a, t=""):
    top, mid, low = (128, 10), 78, 178
    a.s(poly(top, (76, 70), (106, 84)), "#bfeaff", "gem", t)
    a.s(poly(top, (106, 84), (156, 82)), "#6fc4ff", "gem", t)
    a.s(poly(top, (156, 82), (182, 68)), "#2f7fe8", "gem", t)
    a.s(poly((76, 70), (106, 84), (104, 186), (78, 172)), a.grad("#6fd0ff", "#2b86ee", "#123fa8"), "gem", t)
    a.s(poly((106, 84), (156, 82), (154, 188), (104, 186)), a.grad("#e2f8ff", "#4fb2ff", "#1c55d6"), "gem", t)
    a.s(poly((156, 82), (182, 68), (180, 170), (154, 188)), a.grad("#2f7fe8", "#1746b4", "#0a1f66"), "gem", t)
    a.s(poly((78, 172), (104, 186), (128, 240)), "#1c58c8", "gem", t)
    a.s(poly((104, 186), (154, 188), (128, 240)), "#3a94f4", "gem", t)
    a.s(poly((154, 188), (180, 170), (128, 240)), "#0d2f8c", "gem", t)


def mana_cell(a):
    a.halo(128, 122, 122, "#2f8dff", .6)
    crystal(a)
    for m in (0, 1):
        q = flip if m else list
        a.s(poly(*q([(30, 196), (22, 116), (44, 64), (84, 48), (90, 66), (62, 82), (48, 122), (58, 190)]), r=7), a.grad(*GOLD, a=60))
        a.s(poly(*q([(70, 44), (92, 40), (98, 74), (80, 78)]), r=4), a.grad(*STEEL, a=60))
    a.s(poly((36, 186), (220, 186), (206, 246), (50, 246), r=12), a.grad(*DARK, a=80))
    a.s(poly((30, 180), (226, 180), (222, 204), (34, 204), r=7), a.grad(*GOLD, a=80))
    a.s(rect(98, 208, 60, 28, 6), a.grad(*STEEL), "plate")
    a.light("M108 222H148", "#46c8ff", 5)
    a.f(poly((112, 92), (122, 91), (118, 170), (111, 172)), "#ffffff", o=.7, to=a.front)
    a.f(ell(110, 62, 10), "#ffffff", o=.8, blur=4, to=a.front)


def mana_condenser(a):
    a.halo(128, 156, 108, "#2f9dff", .5)
    a.l("M56 246L76 176M200 246L180 176", "#c08a3a", 11, mat="metal")
    a.f(ell(128, 158, 76), a.grad("#b9e6ff", "#2f6fb0", "#0b2148", radial=(104, 126, 110)), o=.9)
    a.f("M54 150Q90 138 128 150T202 146Q206 232 128 234Q52 232 54 150Z", a.grad("#8af0ff", "#1f93ff", "#0a35b0", "#050f4a"))
    a.f("M54 150Q90 138 128 150T202 146Q198 160 164 160T54 156Z", "#d8fbff", o=.7)
    for x, y, r in ((98, 184, 7), (150, 200, 9), (124, 212, 5), (166, 176, 5), (112, 168, 4)):
        a.l(ell(x, y, r), "#d8fbff", 2.4, o=.85)
    a.l(ell(128, 158, 76), INK, 7)
    a.l(ell(128, 158, 74), "#c8f0ff", 2.5, o=.8)
    a.f(rect(108, 30, 40, 62), a.grad("#2c5a86", "#c4ecff", "#3a78ae", "#12305a", a=0))
    a.l("M108 30V90M148 30V90", INK, 4)
    for y in (84, 68, 52, 36):
        a.l(f"M100 {y}Q128 {y + 14} 158 {y - 6}", "#e07d3c", 10, mat="metal")
    a.l("M158 30Q206 22 210 66V116", "#e07d3c", 10, mat="metal")
    a.s(rect(98, 8, 60, 24, 7), cyl(a, GOLD))
    a.s("M44 164Q128 206 212 164L214 184Q128 226 42 184Z", a.grad(*GOLD, a=80))
    a.s(rect(198, 108, 24, 18, 5), cyl(a, STEEL))
    a.light("M210 132Q200 148 210 152Q220 148 210 132Z", "#4fd0ff", size=4)
    a.f("M66 142Q72 104 108 94Q86 116 82 150Z", "#ffffff", o=.75, to=a.front)


def combat_stimulant(a):
    t = "translate(128 128) rotate(42) scale(.98) translate(-128 -128)"
    a.halo(128, 128, 112, "#5dff3a", .45)
    a.s(poly((124, 208), (132, 208), (130, 262), (126, 252)), a.grad(*STEEL, a=0), t=t)
    a.s(rect(112, 192, 32, 24, 5), cyl(a, STEEL), t=t)
    a.s(rect(116, -8, 24, 60, 4), cyl(a, STEEL), t=t)
    a.s(rect(92, -22, 72, 20, 8), cyl(a, ORANGE), t=t)
    a.f(rect(92, 48, 72, 142, 12), a.grad("#1c3a20", "#5e8a60", "#1a3320", a=0), t=t)
    a.f(rect(97, 86, 62, 100, 9), a.grad("#0f6b12", "#8dff4a", "#e4ffa0", "#48d81e", "#0c5a10", a=0), t=t)
    a.f(ell(128, 86, 31, 7), "#d8ff9a", t=t)
    a.s(rect(98, 64, 60, 18, 5), cyl(a, DARK), t=t)
    for x, y, r in ((116, 150, 5), (138, 128, 6), (124, 112, 4), (142, 166, 4)):
        a.l(ell(x, y, r), "#f0ffd0", 2, t=t, o=.9)
    a.l(rect(92, 48, 72, 142, 12), INK, 5, t=t)
    a.l(rect(93, 49, 70, 140, 12), "#d8ffe0", 2, t=t, o=.7)
    for y in range(98, 182, 16):
        a.l(f"M146 {y}H160", "#0a2a10", 3.4, t=t, o=.8)
    a.s(rect(72, 38, 112, 18, 7), cyl(a, ORANGE), t=t)
    a.s(rect(86, 182, 84, 17, 6), cyl(a, ORANGE), t=t)
    a.f(rect(98, 60, 9, 120, 4), "#ffffff", t=t, o=.75, to=a.front)
    a.light("M127 268Q121 276 127 280Q133 276 127 268Z", "#8dff4a", t=t, size=4)


def overload_coil(a):
    a.fit = "translate(8 14) scale(.94)"
    a.halo(128, 80, 118, "#a24dff", .6)
    a.s(poly((44, 214), (212, 214), (226, 246), (30, 246), r=8), a.grad(*DARK, a=70))
    a.s(ell(128, 212, 84, 20), a.grad(*STEEL, a=60))
    a.s(ell(128, 204, 62, 14), a.grad(*DARK, a=60))
    for i in range(9):
        y, w = 200 - i * 12.5, 50 - i * 1.6
        a.s(f"M{128 - w} {y - 7:.1f}Q128 {y + 9:.1f} {128 + w} {y - 7:.1f}V{y + 5:.1f}Q128 {y + 21:.1f} {128 - w} {y + 5:.1f}Z", cyl(a, COPPER), line=2)
    a.s(rect(106, 70, 44, 24, 5), cyl(a, STEEL))
    a.s(ell(128, 58, 88, 34), a.grad("#f0f4fa", "#94a0b4", "#3a4258"), "round")
    a.s(ell(128, 46, 40, 11), a.grad(*DARK, a=250))
    a.light(ell(128, 45, 14, 5), "#b56bff", size=8)
    for d in ("M46 66L26 92L42 104L18 140L34 150L22 184", "M210 66L232 96L214 110L238 146L222 158L236 192", "M118 42L106 24L122 18L110 2", "M34 104L58 128L50 144"):
        a.light(d, "#b04dff", 4.5, core="#ffffff")
    for x in (56, 200):
        a.s(ell(x, 230, 7), a.grad(*GOLD, a=60), line=1.6)
    a.light("M96 232H160", "#b56bff", 4)


def weakness_scanner(a):
    a.fit = "translate(3 3) scale(.9)"
    t = rot(-45, 106, 106)
    a.halo(106, 106, 104, "#39ff7a", .4)
    a.s(rect(92, 176, 28, 34, 5), cyl(a, GOLD), t=t)
    a.s(rect(84, 204, 44, 90, 14), cyl(a, LEATHER), "cloth", t=t)
    for y in (222, 240, 258, 276):
        a.l(f"M86 {y}L126 {y - 8}", "#1d0d06", 4, t=t, o=.75)
    a.s(rect(80, 284, 52, 18, 7), cyl(a, GOLD), t=t)
    a.s(ell(106, 106, 92), a.grad(*GOLD, a=55))
    a.s(ell(106, 106, 77), a.grad(*DARK, a=235))
    a.f(ell(106, 106, 68), a.grad("#d8ffd0", "#37d877", "#0a6a48", "#032420", radial=(118, 124, 86)))
    # What it looks at: a skull with its weak spot lit.
    a.s("M106 52Q150 54 150 100Q150 120 138 128V150H74V128Q62 120 62 100Q62 54 106 52Z", a.grad("#eaffdc", "#8fce9c", "#2f7a5c"), "flesh", line=3, edge="#04241c")
    for x in (86, 126):
        a.f(ell(x, 104, 13, 15), "#04241c")
    a.f(poly((106, 116), (114, 132), (98, 132)), "#04241c")
    a.l("M90 138V150M106 138V150M122 138V150", "#04241c", 4)
    a.l("M128 54L116 72L130 82L120 96", "#04241c", 5)
    a.light("M128 54L116 72L130 82L120 96", "#ff3a24", 3.500, core="#ffe0b0", size=8)
    a.l(ell(106, 106, 68), INK, 6)
    for k in range(4):
        a.s(rect(98, 10, 16, 24, 4), a.grad(*STEEL), t=rot(k * 90, 106, 106))
    a.f("M48 98Q54 56 98 46Q68 66 62 108Z", "#ffffff", o=.6, to=a.front)
    a.f(ell(146, 146, 14, 8), "#ffffff", t=rot(-45, 146, 146), o=.3, blur=2, to=a.front)


def living_tissue(a):
    a.l("M126 128Q118 92 128 62", "#5fa836", 13, mat="leaf")
    a.s("M126 76Q70 84 40 28Q104 8 126 76Z", a.grad("#d6ff7a", "#6cc22e", "#1f6a20", a=40), "leaf")
    a.s("M130 66Q136 8 214 10Q214 74 130 66Z", a.grad("#c4f56a", "#4fa82a", "#145220", a=40), "leaf")
    a.l("M120 70Q84 56 56 34M136 60Q168 44 200 20", "#efffb0", 3, o=.8)
    a.s("M36 178Q28 136 68 130Q84 104 122 118Q160 96 186 126Q230 130 226 176Q236 226 184 236Q132 250 82 238Q28 230 36 178Z", a.grad("#ffb3a8", "#e2525e", "#94203e", "#470a24", a=65), "flesh")
    for d in ("M58 152Q84 160 88 190Q92 214 120 222", "M88 188Q70 196 60 214", "M198 150Q172 162 170 188Q164 212 142 218", "M170 186Q192 190 206 206", "M122 126Q112 146 124 164"):
        a.l(d, "#5a0c2c", 7, o=.8)
        a.l(d, "#ff9a9a", 2.4, "translate(-2 -2)", .75)
    a.f("M108 130Q126 118 146 128Q138 144 126 142Q114 142 108 130Z", "#3a0720")
    a.l("M106 130Q126 114 148 128", "#ffc4b8", 4, o=.9)
    for x, y, w, h in ((78, 142, 16, 7), (166, 132, 18, 7), (56, 176, 7, 12), (120, 190, 10, 5)):
        a.f(ell(x, y, w, h), "#fff2ea", o=.7, blur=2, to=a.front)
    a.light(ell(190, 176, 7), "#a8ff5a", size=8)
    a.light(ell(100, 204, 5), "#a8ff5a", size=8)
    a.light(ell(66, 190, 4), "#a8ff5a", size=4)


def leech_filter(a):
    a.fit = "translate(6 34) scale(.84)"
    pts = []
    for i in range(16):
        k = i / 15
        x = 226 - 150 * k + 34 * math.sin(k * math.pi * 1.9)
        y = 206 - 40 * k + 58 * math.sin(k * math.pi * 1.55) - 60 * k * k
        pts.append((x, y - 26 * math.sin(k * math.pi), 12 + 50 * k ** .75))
    for i, (x, y, r) in enumerate(pts):
        c = ("#a87a92", "#6b3458", "#2c1028") if i % 2 else ("#8a5a78", "#542446", "#200a1e")
        a.s(ell(x, y, r), a.grad(*c, a=70), "flesh")
    x, y, _ = pts[-1]
    drawn = len(a.body)
    a.s(ell(x, y, 66), a.grad("#e8a0a8", "#a83a56", "#521028", a=60), "flesh")
    a.f(ell(x, y, 50), a.grad("#1a0008", "#5e0618", "#b01c34", radial=(x, y, 52)))
    a.l(ell(x, y, 50), INK, 4)
    for ring, n, r1, r2, w in ((0, 14, 50, 29, .19), (1, 10, 31, 15, .24)):
        for k in range(n):
            an = math.tau * k / n + ring * .3
            p = [(x + r1 * math.cos(an - w), y + r1 * math.sin(an - w)), (x + r2 * math.cos(an), y + r2 * math.sin(an)), (x + r1 * math.cos(an + w), y + r1 * math.sin(an + w))]
            a.s(poly(*p), a.grad("#fffbe6", "#d8c49a", "#8a6a4a", a=60), "gem", line=1.6)
    a.light(ell(x, y, 7), "#ff2a3c", size=8)
    mouth = a.body[drawn:]
    del a.body[drawn:]
    # The filter collar, a third of the way up; the rest of the body lies over it.
    for i in (5, 6):
        x, y, r = pts[i]
        a.s(ell(x, y, r + 7), a.grad(*(GOLD if i == 5 else STEEL), a=50))
    x, y, r = pts[7]
    a.s(ell(x, y, r), a.grad("#a87a92", "#6b3458", "#2c1028", a=70), "flesh")
    for i in range(8, 16):
        x, y, r = pts[i]
        c = ("#b8849c", "#74395f", "#30122c") if i % 2 else ("#94607e", "#5a2849", "#230b20")
        a.s(ell(x, y, r), a.grad(*c, a=70), "flesh")
    a.body.extend(mouth)


def jump_implant(a):
    a.halo(128, 226, 92, "#36c8ff", .55)
    ys = (206, 180, 154, 128)
    for y in ys:
        a.l(f"M184 {y - 16}Q128 {y - 34} 72 {y - 20}", "#3c4654", 15, mat="metal")
    a.s(rect(114, 80, 28, 140, 6), cyl(a, DARK))
    for y in ys:
        a.l(f"M70 {y - 18}Q74 {y + 8} 128 {y + 8}Q180 {y + 6} 186 {y - 18}", "#c4d0dc", 15, mat="metal")
    a.s("M40 210H216Q222 226 208 236H48Q34 226 40 210Z", a.grad(*ORANGE, a=80), "plate")
    a.s(rect(56, 232, 144, 14, 5), a.grad(*DARK))
    a.s("M58 92Q56 108 72 112H184Q200 108 198 92Z", a.grad(*DARK))
    a.s("M22 74Q24 50 60 48L170 34Q232 32 238 68Q236 96 206 98H48Q22 96 22 74Z", a.grad("#ffc276", "#ea701f", "#8a2c0c", a=75), "plate")
    a.s("M46 62Q60 56 92 54L168 44Q208 42 216 60Q200 72 150 72H70Q48 74 46 62Z", a.grad(*DARK, a=250), "cloth")
    for x in (52, 128, 204):
        a.s(ell(x, 84, 6), a.grad(*STEEL, a=60), line=1.6)
    a.light(poly((128, 118), (150, 142), (137, 142), (137, 166), (119, 166), (119, 142), (106, 142), r=2), "#2fc4ff", size=8)
    a.light("M64 224H100M156 224H192", "#5ae0ff", 4.5)


def lucky_chip(a):
    t = rot(-10)
    a.halo(128, 128, 122, "#3dff6a", .4)
    for i in range(5):
        k = 66 + i * 28
        for d in (rect(k, 14, 13, 40, 3), rect(k, 202, 13, 40, 3), rect(14, k, 40, 13, 3), rect(202, k, 40, 13, 3)):
            a.s(d, a.grad(*GOLD, a=60), t=t, line=2)
    a.s(rect(40, 40, 176, 176, 16), a.grad("#5a6472", "#2a303c", "#12151d", a=55), "plate", t=t)
    a.s(rect(56, 56, 144, 144, 12), a.grad("#1f6a4a", "#0f3f30", "#06201c", a=55), "plate", t=t)
    for d in ("M64 86H84L96 98", "M64 170H84L96 158", "M192 86H172L160 98", "M192 170H172L160 158", "M128 62V78", "M128 194V206"):
        a.l(d, "#e0a83c", 3.500, t=t)
    for k in range(4):
        leaf = "M128 126C104 116 84 98 96 80C106 66 124 70 128 86C132 70 150 66 160 80C172 98 152 116 128 126Z"
        a.s(leaf, a.grad("#d4ff9a", "#4cd848", "#0f7a34", a=60), "round", t=f"{t} rotate({k * 90 + 45} 128 128) translate(0 2)", line=2.6, edge="#052a14")
    a.l("M128 128Q134 172 164 190", "#2ea83e", 7, t=t, mat="leaf")
    a.light(ell(128, 128, 7), "#d8ff8a", t=t, size=8)
    a.s(ell(66, 66, 6), a.grad(*GOLD), t=t, line=1.5)


def star_reactor(a):
    a.halo(128, 128, 128, "#ff9a1a", .9)
    ring = lambda up: f"M22 {128}A106 38 0 0 {1 if up else 0} 234 128"
    for an in (-28, 62):
        a.l(ring(True), "#8a5a1e", 14, t=rot(an), mat="metal")
    a.s(ell(128, 128, 64), a.grad("#ffffff", "#fff0a0", "#ffb01f", "#ff5a0a", "#a81c04", radial=(116, 114, 78)), "flesh", line=0)
    random.seed(4)
    for _ in range(9):
        an, r = random.random() * math.tau, random.uniform(8, 46)
        x, y = 128 + r * math.cos(an), 128 + r * math.sin(an)
        a.l(f"M{x:.0f} {y:.0f}q{random.randint(6, 16)} {random.randint(-14, 6)} {random.randint(18, 30)} {random.randint(-6, 12)}", "#ffffd8", 3, o=.55)
    for an in (-28, 62):
        a.l(ring(False), "#f0b040", 15, t=rot(an), mat="metal")
        for x in (22, 234):
            a.s(ell(x, 128, 13), a.grad(*STEEL, a=60), t=rot(an))
            a.s(ell(x, 128, 6), a.grad("#ff9a4a", "#c22a0a"), t=rot(an), line=1.5)
    a.f(ell(128, 128, 60), a.grad("#ffffffff", "#fff2a0aa", "#ffb01f00", radial=(118, 116, 52)), to=a.front, o=.9)
    a.f(poly((128, 40), (133, 122), (216, 128), (133, 134), (128, 216), (123, 134), (40, 128), (123, 122)), "#fffbe0", o=.55, blur=4, to=a.front, t=rot(17))


def executioner_eye(a):
    a.halo(128, 112, 116, "#ff1f2a", .5)
    a.s("M22 150Q60 236 128 250Q196 236 234 150Q190 196 128 198Q66 196 22 150Z", a.grad("#f0f3f8", "#8d98a8", "#2e3543", a=80))
    a.l("M40 178Q74 222 128 238Q182 222 216 178", "#ffffff", 3, o=.85)
    for m in (0, 1):
        q = flip if m else list
        for p in ([(56, 74), (18, 20), (88, 52)], [(94, 50), (84, 4), (122, 42)], [(36, 100), (2, 74), (52, 78)]):
            a.s(poly(*q(p), r=3), a.grad(*DARK, a=60))
    a.s("M12 116Q62 36 128 34Q194 36 244 116Q194 196 128 198Q62 196 12 116Z", a.grad("#8a8f9e", "#3e4352", "#15171f", a=70))
    a.s("M34 116Q76 62 128 62Q180 62 222 116Q180 172 128 172Q76 172 34 116Z", a.grad("#fff6ea", "#e8c8b8", "#9a5a58", "#4a141c", radial=(116, 102, 104)), "round", line=5)
    random.seed(9)
    for sx in (-1, 1):
        for y in (-22, -8, 6, 20):
            a.l(f"M{128 + sx * 84} {116 + y * .4:.0f}q{-sx * 14} {y * .3:.0f} {-sx * 24} {y * .5:.0f}t{-sx * 14} {random.randint(-5, 5)}", "#c21f2a", 2.4, o=.8)
    a.f(ell(128, 116, 45), a.grad("#ffd060", "#ff5a1a", "#d00f1a", "#4a0008", radial=(128, 124, 46)))
    for k in range(28):
        an = math.tau * k / 28
        a.l(f"M{128 + 16 * math.cos(an):.1f} {116 + 16 * math.sin(an):.1f}L{128 + 40 * math.cos(an):.1f} {116 + 40 * math.sin(an):.1f}", "#ffb040" if k % 2 else "#6a0008", 2, o=.6)
    a.l(ell(128, 116, 45), "#1c0004", 5)
    a.f("M128 74Q144 116 128 158Q112 116 128 74Z", "#050003")
    a.f("M34 116Q76 62 128 62Q180 62 222 116Q180 82 128 82Q76 82 34 116Z", "#10040a", o=.6, blur=4)
    for x, y in ((40, 100), (216, 100), (66, 164), (190, 164)):
        a.s(ell(x, y, 6), a.grad(*GOLD, a=60), line=1.6)
    a.light("M128 78Q132 116 128 154", "#ff3a1a", 1.6, core="#ff9a5a", size=4)
    a.f(ell(108, 94, 14, 10), "#ffffff", t=rot(-25, 108, 94), o=.95, to=a.front)
    a.f(ell(150, 142, 7, 4), "#ffffff", o=.5, to=a.front)


def titan_heart(a):
    st = ("#a9a5ae", "#5c5966", "#24222c")
    a.halo(128, 140, 122, "#ff4a10", .6)
    a.s("M96 84Q84 40 104 10L138 16Q124 48 138 82Z", a.grad(*st, a=20), "stone")
    a.s("M134 86Q132 46 168 24L196 48Q170 62 172 96Z", a.grad(*st, a=20), "stone")
    a.s("M60 96Q34 74 32 44L60 34Q66 62 92 80Z", a.grad(*st, a=20), "stone")
    for x, y, rx, ry, an in ((121, 13, 18, 7, 10), (182, 36, 18, 8, 40), (46, 39, 15, 6, -18)):
        a.f(ell(x, y, rx, ry), "#2a0602", t=rot(an, x, y))
        a.light(ell(x, y, rx * .6, ry * .5), "#ff5a14", t=rot(an, x, y), size=8)
    a.s("M124 92Q150 60 194 76Q236 96 224 152Q206 214 132 250Q62 222 38 160Q22 102 64 78Q100 66 124 92Z", a.grad("#c2bcc4", "#6e6876", "#312d3a", "#17151d", a=60), "stone")
    cracks = ("M124 94L112 126L134 148L116 178L132 204L128 242", "M112 126L78 118L56 134L42 128", "M134 148L170 138L188 110L214 112", "M116 178L84 182L70 206", "M132 204L160 196L178 172L206 168", "M78 118L76 92", "M170 138L178 172")
    for d in cracks:
        a.l(d, "#120304", 11)
    for d in cracks:
        a.light(d, "#ff4a0a", 4.5, core="#fff0a0")
    a.light(poly((112, 126), (134, 148), (116, 178), (100, 152), r=6), "#ff7a14", core="#fff6c0", size=14)
    a.f("M52 112Q60 90 84 86Q66 100 62 122Z", "#ffffff", o=.4, blur=2, to=a.front)


def blood_circuit(a):
    a.halo(128, 150, 112, "#e00f24", .55)
    for m in (0, 1):
        for p in ([(74, 128), (34, 128), (34, 88)], [(66, 164), (18, 164)], [(76, 200), (40, 200), (40, 232)], [(94, 92), (64, 92), (64, 48)]):
            q = flip(p) if m else p
            a.l("M" + "L".join(f"{x} {y}" for x, y in q), "#e8ac40", 9, mat="metal")
            x, y = q[-1]
            a.s(ell(x, y, 11), a.grad(*GOLD, a=60))
            a.light(ell(x, y, 4.5), "#ff2a34", size=4)
    drop = "M128 8Q142 60 176 110Q204 146 200 180Q192 244 128 246Q64 244 56 180Q52 146 80 110Q114 60 128 8Z"
    a.s(drop, a.grad(*GOLD, a=60))
    inner = "M128 38Q140 78 166 116Q188 148 186 178Q178 230 128 232Q78 230 70 178Q68 148 90 116Q116 78 128 38Z"
    a.s(inner, a.grad("#ff8a7a", "#e8142c", "#8f0418", "#2c0008", radial=(108, 148, 112)), "round", line=5)
    for d in ("M128 96V130L108 150V182", "M128 130L148 150V170", "M128 150V206", "M108 182L96 194", "M148 170L160 182V196"):
        a.l(d, "#4a0006", 9, o=.7)
        a.light(d, "#ff9a3a", 3.6, core="#fff2c0", size=4)
    for x, y in ((128, 96), (96, 194), (160, 196), (128, 206)):
        a.light(ell(x, y, 5.5), "#ffb04a", size=4)
    a.f("M86 164Q84 138 106 112Q100 140 102 168Q100 190 94 192Q86 184 86 164Z", "#ffffff", o=.65, to=a.front)
    a.f("M170 186Q166 212 142 222Q160 204 162 182Z", "#ffc0c0", o=.5, to=a.front)


def fate_core(a):
    a.halo(128, 128, 126, "#a83dff", .6)
    v = [(128 + 112 * math.sin(math.radians(60 * k)), 128 - 112 * math.cos(math.radians(60 * k))) for k in range(6)]
    tri = [(128, 58), (190, 164), (66, 164)]
    shades = [
        ((v[0], v[1], tri[0]), "#5a20a8", "#32106e"), ((v[5], v[0], tri[0]), "#c896ff", "#7030c8"),
        ((v[1], tri[1], tri[0]), "#421488", "#240850"), ((v[5], tri[0], tri[2]), "#9a58ec", "#4e1ca0"),
        ((v[1], v[2], tri[1]), "#280a58", "#140430"), ((v[4], v[5], tri[2]), "#6c30bc", "#38107a"),
        ((v[2], v[3], tri[1]), "#1a0540", "#0c0220"), ((v[3], v[4], tri[2]), "#3c1280", "#1e0648"),
        ((tri[1], v[3], tri[2]), "#240a54", "#10032c"), (tuple(tri), "#8438e0", "#3a0e90"),
    ]
    for p, c1, c2 in shades:
        a.s(poly(*p), a.grad(c1, c2, a=65), "gem", line=0)
    edges = "".join(f"M{x1:.0f} {y1:.0f}L{x2:.0f} {y2:.0f}" for (x1, y1), (x2, y2) in
                    [(tri[0], tri[1]), (tri[1], tri[2]), (tri[2], tri[0]), (tri[0], v[0]), (tri[0], v[1]), (tri[0], v[5]), (tri[1], v[1]),
                     (tri[1], v[2]), (tri[1], v[3]), (tri[2], v[3]), (tri[2], v[4]), (tri[2], v[5])] + [(v[k], v[(k + 1) % 6]) for k in range(6)])
    a.l(edges, "#f0b84a", 6.5, mat="metal")
    for x, y in v + tri:
        a.s(ell(x, y, 8), a.grad(*GOLD, a=60), line=1.6)
    # The number that always comes up: XX.
    a.light("M96 112L122 150M122 112L96 150M134 112L160 150M160 112L134 150", "#ff4ac8", 7, core="#fff0ff")
    a.f(poly((128, 24), (124, 50), (60, 88), (44, 80)), "#ffffff", o=.28, to=a.front)


ICONS = {f.__name__: f for f in (reflex_booster, leg_servos, power_cell, targeting_module, vitality_gel, nanobots, armor_plate,
    insulation, phase_lining, mana_cell, mana_condenser, combat_stimulant, overload_coil, weakness_scanner, living_tissue,
    leech_filter, jump_implant, lucky_chip, star_reactor, executioner_eye, titan_heart, blood_circuit, fate_core)}


def shoot(html, width, height, out):
    with tempfile.TemporaryDirectory() as tmp:
        page = os.path.join(tmp, "page.html")
        with open(page, "w") as f:
            f.write(html)
        subprocess.run([CHROME, "--headless", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1",
            "--default-background-color=00000000", f"--user-data-dir={tmp}/profile", f"--window-size={width},{height}",
            f"--screenshot={out}", "file://" + page], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def page(body, style=""):
    return (f'<!doctype html><style>html,body{{margin:0}}svg.i{{display:block;overflow:hidden}}{style}</style>'
            f'<svg width="0" height="0" style="position:absolute"><defs>{filters()}</defs></svg>{body}')


def draw(id_):
    art = Art(id_)
    ICONS[id_](art)
    return art.svg()


def main():
    args = sys.argv[1:]
    sheet = None
    if args[:1] == ["--sheet"]:
        sheet, args = os.path.abspath(args[1]), args[2:]
    ids = args or list(ICONS)
    if sheet:
        cells = "".join(f"<div>{draw(i)}</div>" for i in ids)
        small = "".join(f'<div class="s">{draw(i)}</div>' for i in ids)
        rows = math.ceil(len(ids) / 6)
        shoot(page(cells + small, "body{background:#15171c;display:flex;flex-wrap:wrap;width:1560px;align-content:start}div{width:260px;height:260px}"
            ".s{width:50px;height:50px}.s svg{width:44px;height:44px}"), 1560, rows * 260 + 60, sheet)
        return
    for i in ids:
        shoot(page(draw(i)), SIZE, SIZE, os.path.join(ROOT, "mods", "core", "icons", i + ".png"))
        print(i)


if __name__ == "__main__":
    main()
