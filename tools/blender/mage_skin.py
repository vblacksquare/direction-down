"""Paints the mage's skin: islands of steel and cloth in two atlases, each with colour, normal, metal/roughness and glow.

An Island is drawn in the coordinates of the surface it covers (degrees round it, place along it) and measured in metres,
so a seam is as wide on the wrist as on the hip. What is drawn is a height as well as a colour: the normal map comes
out of the heights. Needs numpy only.
"""

import math

import numpy as np

STEEL = np.array((0.60, 0.605, 0.64))
DARK = np.array((0.16, 0.16, 0.18))
CLOTH = np.array((0.315, 0.295, 0.355))
EMBER = np.array((0.93, 0.115, 0.045))
HOT = np.array((1.0, 0.46, 0.20))


def step(lo, hi, x):
    u = np.clip((x - lo) / (hi - lo), 0, 1)
    return u * u * (3 - 2 * u)


def noise(rng, h, w, cells_y, cells_x):
    """Smooth value noise, -1..1."""
    cells_y, cells_x = max(1, int(cells_y)), max(1, int(cells_x))
    grid = rng.uniform(-1, 1, (cells_y + 2, cells_x + 2))
    y, x = np.linspace(0, cells_y, h), np.linspace(0, cells_x, w)
    iy, ix = np.minimum(y.astype(int), cells_y), np.minimum(x.astype(int), cells_x)
    fy, fx = (y - iy)[:, None], (x - ix)[None]
    fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
    a, b = grid[iy][:, ix], grid[iy][:, ix + 1]
    c, d = grid[iy + 1][:, ix], grid[iy + 1][:, ix + 1]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


class Island:
    """`wide(t)` is how many metres a unit of the first coordinate is at place t, `long` a unit of the second."""

    def __init__(self, name, a, t, wide, long, density=1.0, cloth=False):
        self.name, self.a, self.t, self.wide, self.long, self.density, self.cloth = name, a, t, wide, long, density, cloth
        self.mid = (a[0] + a[1]) / 2
        self.w_m = max(wide(t[0] + (t[1] - t[0]) * k / 20) for k in range(21)) * (a[1] - a[0])
        self.h_m = long * (t[1] - t[0])

    def allocate(self, px, seed):
        self.W, self.H = max(8, round(self.w_m * px * self.density)), max(8, round(self.h_m * px * self.density))
        self.A = np.linspace(self.a[0], self.a[1], self.W)
        self.T = np.linspace(self.t[0], self.t[1], self.H)
        self.k = np.array([self.wide(t) for t in self.T])
        self.X = (self.A[None] - self.mid) * self.k[:, None]
        self.Y = np.repeat(self.T[:, None] * self.long, self.W, 1)
        self.height = np.zeros((self.H, self.W))
        self.color = np.ones((self.H, self.W, 3)) * (CLOTH if self.cloth else DARK)
        self.metal = np.full((self.H, self.W), 0.0 if self.cloth else 0.55)
        self.rough = np.full((self.H, self.W), 0.88 if self.cloth else 0.50)
        self.glow = np.zeros((self.H, self.W, 3))
        self.alpha = np.ones((self.H, self.W))
        self.rng = np.random.default_rng(seed)

    def uv(self, a, t):
        """Place in the island, 0..1 in the atlas (set by pack())."""
        x = (a - self.a[0]) / (self.a[1] - self.a[0]) * (self.W - 1) + 0.5
        y = (t - self.t[0]) / (self.t[1] - self.t[0]) * (self.H - 1) + 0.5
        return (self.x0 + x) / self.sheet[0], (self.y0 + y) / self.sheet[1]

    # ---- distances

    def metric(self, p):
        return (p[0] - self.mid) * self.wide(p[1]), p[1] * self.long

    def window(self, points, margin):
        xs, ys = [p[0] for p in points], [p[1] for p in points]
        rows = np.flatnonzero((self.Y[:, 0] > min(ys) - margin) & (self.Y[:, 0] < max(ys) + margin))
        if not len(rows):
            return None
        r = slice(rows[0], rows[-1] + 1)
        cols = np.flatnonzero(((self.X[r] > min(xs) - margin) & (self.X[r] < max(xs) + margin)).any(0))
        return (r, slice(cols[0], cols[-1] + 1)) if len(cols) else None

    def to_line(self, pts, win):
        X, Y = self.X[win], self.Y[win]
        best = np.full(X.shape, 1e9)
        for (x0, y0), (x1, y1) in zip(pts[:-1], pts[1:]):
            dx, dy = x1 - x0, y1 - y0
            u = np.clip(((X - x0) * dx + (Y - y0) * dy) / max(dx * dx + dy * dy, 1e-12), 0, 1)
            best = np.minimum(best, np.hypot(X - x0 - u * dx, Y - y0 - u * dy))
        return best

    def inside(self, pts, win):
        """Distance to the outline, above 0 within it."""
        X, Y = self.X[win], self.Y[win]
        far = self.to_line(pts + pts[:1], win)
        odd = np.zeros(X.shape, bool)
        for (x0, y0), (x1, y1) in zip(pts, pts[1:] + pts[:1]):
            if y0 != y1:
                odd ^= ((y0 > Y) != (y1 > Y)) & (X < (x1 - x0) * (Y - y0) / (y1 - y0) + x0)
        return np.where(odd, far, -far)

    # ---- marks

    def panel(self, poly, tone=1.0, high=0.0022, bevel=0.0022, gap=0.0007, base=0.0, color=None, wear=1.0, rough=0.36, grad=0.22,
              shade=0.6):
        pts = [self.metric(p) for p in poly]
        win = self.window(pts, 0.014)
        if win is None:
            return
        d = self.inside(pts, win) - gap
        on = step(-0.0004, 0.0004, d)
        up = np.clip(d / bevel, 0, 1)
        up = np.sin(up * math.pi / 2)
        self.height[win] = self.height[win] * (1 - on) + (base + high * up) * on
        ys = [p[1] for p in pts]
        rise = np.clip((self.Y[win] - min(ys)) / max(max(ys) - min(ys), 1e-6), 0, 1) - 0.5
        paint = (STEEL if color is None else color) * tone
        rim = np.exp(-((d - bevel * 0.75) / 0.0007) ** 2)
        n = noise(self.rng, *d.shape, d.shape[0] / 14, d.shape[1] / 14)
        light = 1 + grad * rise + wear * rim * (0.42 + 0.25 * n)
        dark = 1 - shade * np.exp(-np.maximum(-d, 0) / 0.0032)
        c = self.color[win]
        self.color[win] = c * dark[..., None] * (1 - on[..., None]) + (paint * light[..., None]) * on[..., None]
        self.metal[win] = self.metal[win] * (1 - on) + 0.74 * on
        self.rough[win] = self.rough[win] * (1 - on) + (rough - 0.08 * rim * wear) * on
        self.glow[win] *= (1 - on)[..., None]

    def groove(self, line, width=0.0007, deep=0.0011, lip=0.10):
        pts = [self.metric(p) for p in line]
        win = self.window(pts, 0.006)
        if win is None:
            return
        d = self.to_line(pts, win)
        cut = 1 - step(width * 0.5, width * 1.6, d)
        self.height[win] -= deep * cut
        self.color[win] *= (1 - 0.78 * cut + lip * np.exp(-((d - width * 2.4) / (width * 0.7)) ** 2))[..., None]
        self.rough[win] += 0.25 * cut

    def ridge(self, line, width=0.02, high=0.002, light=0.10):
        """Two planes meeting along a crisp line."""
        pts = [self.metric(p) for p in line]
        win = self.window(pts, width)
        if win is None:
            return
        d = self.to_line(pts, win)
        self.height[win] += high * np.clip(1 - d / width, 0, 1)
        self.color[win] *= (1 + light * np.exp(-d / 0.0012) + light * 0.5 * np.clip(1 - d / width, 0, 1))[..., None]

    def slot(self, poly, deep=0.004, edge=0.0016):
        """A hole into the dark inside."""
        pts = [self.metric(p) for p in poly]
        win = self.window(pts, 0.008)
        if win is None:
            return
        d = self.inside(pts, win)
        on = step(-0.0005, edge, d)
        self.height[win] -= deep * on
        lip = np.exp(-((d + 0.0010) / 0.0008) ** 2)
        self.color[win] = self.color[win] * (1 + 0.45 * lip[..., None]) * (1 - on[..., None]) + DARK * 0.55 * on[..., None]
        self.metal[win] = self.metal[win] * (1 - on) + 0.3 * on
        self.rough[win] = self.rough[win] * (1 - on) + 0.6 * on

    def shine(self, d, win, width, level, halo, color=EMBER):
        core = 1 - step(width * 0.35, width * 0.75, d)
        heart = (1 - step(0, width * 0.40, d)) * (width > 0.002)
        light = core[..., None] * color * level + heart[..., None] * (HOT - EMBER) * 0.80 * level
        spill = np.exp(-np.maximum(d - width * 0.5, 0) / max(halo, 1e-5)) * (1 - core)
        self.glow[win] = np.maximum(self.glow[win], light + spill[..., None] * color * np.array((1, 0.55, 0.4)) * 0.16 * level * (halo > 0))
        self.color[win] = self.color[win] * (1 - core[..., None]) + color * 0.5 * core[..., None]
        self.metal[win] *= 1 - core

    def vein(self, line, width=0.0045, level=1.0, halo=0.007, bed=True):
        """A tube of glowing blood in a groove; its light spills on the steel beside it."""
        pts = [self.metric(p) for p in line]
        win = self.window(pts, 0.03)
        if win is None:
            return
        d = self.to_line(pts, win)
        if bed:
            cut = 1 - step(width * 0.8, width * 1.35, d)
            self.color[win] *= (1 - 0.8 * cut)[..., None]
            self.height[win] -= 0.002 * cut
        self.height[win] += 0.0022 * np.sqrt(np.clip(1 - (d / (width * 0.6)) ** 2, 0, 1))
        self.shine(d, win, width, level, halo)

    def ember(self, poly, level=1.0, halo=0.005):
        """A glowing pane."""
        pts = [self.metric(p) for p in poly]
        win = self.window(pts, 0.03)
        if win is None:
            return
        d = self.inside(pts, win)
        far = np.maximum(-d, 0)
        self.shine(np.where(d > 0, np.maximum(0.001 - d, 0), far + 0.001), win, 0.0022, level, halo)

    def glyph(self, at, size, strokes, width=None, level=0.8, halo=0.0035, narrow=0.62, color=EMBER, flip=False):
        """An engraved rune, standing along the second coordinate (`flip`: upside down, for what runs downwards)."""
        x, y = self.metric(at)
        width = width or size * 0.13
        s = -1 if flip else 1
        win = self.window([(x - size, y - size), (x + size, y + size)], 0.012)
        if win is None:
            return
        d = np.full(self.X[win].shape, 1e9)
        for x0, y0, x1, y1 in strokes:
            d = np.minimum(d, self.to_line([(x + s * (px - .5) * size * narrow, y + s * (py - .5) * size)
                                            for px, py in ((x0, y0), (x1, y1))], win))
        self.height[win] -= 0.0008 * (1 - step(width * 0.4, width * 1.2, d))
        self.color[win] *= (1 - 0.45 * (1 - step(width * 0.6, width * 1.7, d)))[..., None]
        self.shine(d, win, width, level, halo, color)

    def ring(self, at, radius, width=0.0011, deep=0.0014):
        x, y = self.metric(at)
        win = self.window([(x - radius, y - radius), (x + radius, y + radius)], 0.006)
        if win is None:
            return
        r = np.hypot(self.X[win] - x, self.Y[win] - y)
        d = np.abs(r - radius)
        cut = 1 - step(width * 0.4, width * 1.4, d)
        self.height[win] -= deep * cut
        self.color[win] *= (1 - 0.75 * cut + 0.22 * np.exp(-((r - radius + width * 2) / width) ** 2))[..., None]

    def bolt(self, at, radius=0.0028):
        x, y = self.metric(at)
        win = self.window([(x - radius, y - radius), (x + radius, y + radius)], 0.004)
        if win is None:
            return
        r = np.hypot(self.X[win] - x, self.Y[win] - y)
        self.height[win] += 0.0012 * (1 - step(radius * 0.6, radius, r)) - 0.0008 * np.exp(-((r - radius * 1.2) / 0.0005) ** 2)
        self.color[win] *= (1 - 0.6 * np.exp(-((r - radius * 1.2) / 0.0006) ** 2) + 0.25 * (r < radius * 0.8))[..., None]

    # ---- the end

    def finish(self):
        """Grain and scratches, then height -> normal."""
        h, w, rng = self.H, self.W, self.rng
        if self.cloth:
            y, x = np.mgrid[0:h, 0:w]
            weave = np.sin(x * math.pi / 1.5) * np.sin(y * math.pi / 1.5)
            self.height += 0.00012 * weave
            self.color *= (1 + 0.035 * weave + 0.07 * noise(rng, h, w, h / 60, w / 40) + 0.05 * noise(rng, h, w, h / 9, w / 9))[..., None]
        else:
            brushed = noise(rng, h, w, h / 40, w / 1.6)
            cloud = noise(rng, h, w, h / 70, w / 70)
            fine = noise(rng, h, w, h / 7, w / 7)
            self.color *= (1 + 0.018 * brushed + 0.07 * cloud + 0.03 * fine)[..., None]
            self.rough += 0.025 * brushed + 0.10 * cloud + 0.03 * fine
            for _ in range(int(self.w_m * self.h_m * 1500)):  # scratches
                x, y, a, n = rng.uniform(0, w), rng.uniform(0, h), rng.uniform(0, math.pi), rng.uniform(6, 34)
                k = np.arange(int(n))
                xs, ys = (x + k * math.cos(a)).astype(int), (y + k * math.sin(a)).astype(int)
                ok = (xs >= 0) & (xs < w) & (ys >= 0) & (ys < h)
                self.color[ys[ok], xs[ok]] *= rng.uniform(1.06, 1.30)
        du = self.k * (self.a[1] - self.a[0]) / max(w - 1, 1)
        dv = self.h_m / max(h - 1, 1)
        gx = np.gradient(self.height, axis=1) / du[:, None]
        gy = np.gradient(self.height, axis=0) / dv
        n = np.dstack([-gx, -gy, np.ones_like(gx)])
        self.normal = n / np.linalg.norm(n, axis=2, keepdims=True)


def pack(islands, size, px):
    """Shelves, tallest first; the density is lowered until all of them fit. Returns the density."""
    while True:
        for i, s in enumerate(islands):
            s.allocate(px, i + 7)
        x = y = shelf = 0
        ok = True
        for s in sorted(islands, key=lambda s: -s.H):
            if x + s.W + 6 > size[0]:
                x, y, shelf = 0, y + shelf, 0
            s.x0, s.y0, s.sheet = x + 3, y + 3, size
            x, shelf = x + s.W + 6, max(shelf, s.H + 6)
            ok = ok and y + s.H + 6 <= size[1] and s.W + 6 <= size[0]
        if ok:
            return px
        px *= 0.97


def sheets(islands, size):
    """(color RGBA, normal, metal/rough, glow), rows from the bottom as Blender keeps them. Edges run over by 3 pixels."""
    W, H = size
    out = [np.zeros((H, W, 4)), np.zeros((H, W, 3)), np.zeros((H, W, 3)), np.zeros((H, W, 3))]
    out[1][:] = (0.5, 0.5, 1.0)
    for s in islands:
        s.finish()
        packed = [np.dstack([np.clip(s.color, 0, 1), s.alpha]), s.normal * 0.5 + 0.5,
                  np.dstack([np.ones_like(s.metal), np.clip(s.rough, 0.12, 1), np.clip(s.metal, 0, 1)]), np.clip(s.glow, 0, 1)]
        for sheet, part in zip(out, packed):
            part = np.pad(part, ((3, 3), (3, 3), (0, 0)), mode="edge")
            sheet[s.y0 - 3:s.y0 + s.H + 3, s.x0 - 3:s.x0 + s.W + 3] = part
    return out
