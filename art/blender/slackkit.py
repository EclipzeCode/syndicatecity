"""What Slackwater is built with (slackwater.py, slackyards.py): Fine's walls, plus clapboard, shingled
roofs that can sag or lose a few shingles, porches, boarded windows and rooms you can walk into.

`worn` runs from 0 (perfect) to 1 (a little fallen apart). Same conventions as finekit.
"""

import math
import os
import sys

from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import finekit  # noqa: E402
import kit  # noqa: E402
from businesses import Biz  # noqa: E402
from finekit import LIT, Fine, rgb  # noqa: E402
from kit import move, turn_x, turn_y, turn_z  # noqa: E402,F401

COAL, SOOT, SLATE, ASH = rgb(58, 60, 68), rgb(74, 76, 84), rgb(92, 98, 110), rgb(122, 124, 130)
INK, IRON, PALE, BONE = rgb(38, 39, 46), rgb(50, 52, 60), rgb(168, 168, 170), rgb(206, 202, 192)
SHINGLE, UNDER, PLANK, RAW = rgb(56, 57, 66), rgb(96, 80, 68), rgb(98, 84, 74), rgb(142, 112, 84)
PANE, LAMP, RUST = rgb(62, 80, 98), rgb(255, 226, 168), rgb(150, 88, 58)
TIN, STONE = rgb(134, 140, 148), rgb(108, 108, 114)
DEEP = 0.8


class Slack(Biz):
    LED = {}

    def __init__(self, name, wall=COAL, trim=PALE, seed=1, roof=SHINGLE, glass=PANE, **more):
        Fine.__init__(self, name, None, seed)
        for key, color, surface in (("Body", wall, "Wall"), ("Trim", trim, "Trim"), ("Sash", trim, "Trim"), ("Frame", IRON, "Frame"),
                                    ("Roof", roof, "Roof"), ("RoofUnits", TIN, "Metal"), ("Plinth", STONE, "Concrete"), ("Door", INK, "Trim"),
                                    ("Steel", rgb(150, 156, 166), "Metal"), ("Wood", PLANK, "Wall"), ("Raw", RAW, "Wall"), ("Under", UNDER, "Wall"),
                                    ("Blinds", rgb(150, 142, 126), "Wall"), ("Inside", rgb(104, 92, 86), "Wall"), ("Floor", rgb(110, 84, 66), "Wall"),
                                    ("Lamp", LAMP, "Headlight")):
            self.mat(key, color, surface)
        for key in ("Windows", "WindowsShop", *LIT):
            self.mat(key, glass, "Glass")
        for key, (color, surface, *angle) in more.items():
            self.mat(key, color, surface, *angle)

    # --- walls ----------------------------------------------------------------------------------------
    def clad(self, long, y0, y1, holes, key="Body", step=1.25, worn=0.0, top=None):
        """Clapboard over a wall that faces -Z, cut round its `holes`; `top(y)` = half width at a height
        (for a gable). Worn: a board or two slipped, or gone."""
        n = max(1, round((y1 - y0) / step))
        h = (y1 - y0) / n
        for k in range(n):
            a, b = y0 + k * h, y0 + (k + 1) * h
            half = min(top(a), top(b)) if top else long / 2
            if half < 0.6:
                continue
            spans = [(-half, half)]
            for x0, x1, c, d in holes:
                if c < b - 0.05 and d > a + 0.05:
                    spans = [q for s, e in spans for q in ((s, min(e, x0)), (max(s, x1), e)) if q[1] - q[0] > 0.15]
            for s, e in spans:
                r = self.rng.random()
                if worn and e - s > 5 and r < 0.045 * worn:
                    self.sheet("Under", [(s, a, -0.03), (s, b, -0.03), (e, b, -0.03), (e, a, -0.03)], (0, 0, -1))
                    continue
                slip = 0.45 * worn if worn and e - s > 4 and r > 1 - 0.07 * worn else 0
                self.hexa(key, [(s, a - slip, -0.24), (e, a, -0.24), (e, a, 0.02), (s, a - slip, 0.02),
                                (s, b - slip, -0.07), (e, b, -0.07), (e, b, 0.02), (s, b - slip, 0.02)])

    def brick(self, long, y0, y1, holes, key="Brick", n=26):
        """A few proud bricks scattered over a plain wall."""
        for _ in range(n):
            x, y = self.rng.uniform(-long / 2 + 1.5, long / 2 - 1.5), y0 + 0.7 * round(self.rng.uniform(0.6, y1 - y0 - 1) / 0.7)
            for i in range(self.rng.randint(1, 3)):
                u, v = x + i * 1.7 + (0.85 if round(y / 0.7) % 2 else 0), y
                if u + 0.9 < long / 2 and not any(p - 1.3 < u < q + 1.3 and c - 1.4 < v < e + 1.6 for p, q, c, e in holes):
                    self.soft(key, (u, v, -0.05), (1.5, 0.58, 0.24), 0.06)

    def corners(self, w, d, y0, y1, key="Trim", wide=0.9):
        for sx in (-1, 1):
            for sz in (-1, 1):
                self.box(key, (sx * (w / 2 - wide / 2 + 0.3), y0, sz * (d / 2 - wide / 2 + 0.3)), (wide, y1 - y0, wide))

    def lining(self, long, y0, y1, holes, deep=DEEP, key="Inside"):
        """The room side of a wall that faces -Z."""
        xs = sorted({-long / 2 + deep, long / 2 - deep, *[min(max(v, -long / 2 + deep), long / 2 - deep) for h in holes for v in h[:2]]})
        ys = sorted({y0, y1, *[min(max(v, y0), y1) for h in holes for v in h[2:]]})
        for a, b in zip(xs, xs[1:]):
            for c, e in zip(ys, ys[1:]):
                x, y = (a + b) / 2, (c + e) / 2
                if b - a > 1e-3 and e - c > 1e-3 and not any(p < x < q and s < y < t for p, q, s, t in holes):
                    self.sheet(key, [(a, c, deep), (a, e, deep), (b, e, deep), (b, c, deep)], (0, 0, 1))

    # --- openings ---------------------------------------------------------------------------------------
    def sashed(self, x, y, w, h, state="fine", shutters=None, **more):
        """A window: fine, dim (never lit), boarded, or with one of its shutters hanging."""
        self.window(x, y, w, h, head=more.pop("head", "flat"), chance=0 if state in ("dim", "boarded") else 0.75, **more)
        if state == "boarded":
            for i, tilt in enumerate((7, -5, 11)):
                self.box("Raw", (x, y + 0.9 + i * (h - 1.4) / 3, -0.42 - 0.02 * i), (w + 1.7, 0.95, 0.16), turn_z(tilt).to_3x3())
        if shutters:
            for s in (-1, 1):
                hang = state == "hanging" and s > 0
                sw = w * 0.46
                with self.at(move(x + s * (w / 2 + 0.35), y + h, -0.3) @ (turn_z(-13) if hang else Matrix.Identity(4)) @ move(s * sw / 2, -h, 0)):
                    for u in (-1, 1):
                        self.box(shutters, (u * (sw / 2 - 0.16), 0, 0), (0.32, h, 0.26))
                    n = max(4, round(h / 0.62))
                    for k in range(n):
                        self.box(shutters, (0, 0.05 + k * (h - 0.1) / n, 0.02), (sw - 0.6, (h - 0.1) / n - 0.13, 0.16))

    def entry(self, x, w=3.8, h=7.6, y=0.0, key="Door", light=True, deep=DEEP, glass=True):
        """A paneled front door set back in the wall."""
        self.opening(x, y, w, h)
        z = deep - 0.3
        for s in (-1, 1):
            self.box("Trim", (x + s * (w / 2 + 0.25), y, -0.18), (0.55, h + 0.2, 0.5))
        self.box("Trim", (x, y + h, -0.24), (w + 1.7, 0.75, 0.7))
        self.box("Trim", (x, y + h + 0.75, -0.34), (w + 2.2, 0.25, 0.95))
        self.box(key, (x, y, z + 0.1), (w, h, 0.24))
        for s in (-1, 1):
            for a, b in ((0.6, 2.7), (3.1, 4.5)):
                self.soft(key, (x + s * w * 0.22, y + a, z - 0.08), (w * 0.34, b - a, 0.2), 0.07)
        if glass:
            self.sheet("WindowsLitA", [(x - w * 0.36, y + 4.9, z - 0.04), (x - w * 0.36, y + h - 0.6, z - 0.04), (x + w * 0.36, y + h - 0.6, z - 0.04), (x + w * 0.36, y + 4.9, z - 0.04)], (0, 0, -1))
            self.box(key, (x, y + 4.9, z - 0.1), (0.18, h - 5.5, 0.14))
        self.cyl("Steel", (x + w * 0.37, y + 3.0, z - 0.02), (x + w * 0.37, y + 3.0, z - 0.42), 0.17, seg=10)
        self.lathe("Steel", (x + w * 0.37, y + 2.84, z - 0.45), [(0.05, 0), (0.2, 0.08), (0.2, 0.24), (0.05, 0.32)], 10)
        if light:
            self.lantern(x + w / 2 + 1.4, y + 6.4)

    def steps(self, x, z, y, wide=5.0, key="Plinth", n=None, tread=1.1):
        """Down toward -Z from a landing whose edge is at z."""
        n = n or max(1, round(y / 0.75))
        for i in range(n):
            top = y * (n - i) / (n + 1)
            self.soft(key, (x, 0, z - (i + 0.5) * tread), (wide, top, tread + 0.05), 0.07)

    def rail(self, a, b, high=3.0, key="Trim", gap=1.0, skip=0.0, lean=0.0):
        """Posts with a rail over spindles, from a to b along their feet."""
        a, b = Vector(a), Vector(b)
        up = Vector((0, high, 0))
        n = max(1, round((b - a).length / gap))
        for i in range(1, n):
            if self.rng.random() >= skip:
                p = a.lerp(b, i / n)
                self.beam(key, p + Vector((0, 0.35, 0)), p + up * 0.95, 0.2)
        self.beam(key, a + Vector((0, 0.42, 0)), b + Vector((0, 0.42, 0)), 0.24)
        self.beam(key, a + up, b + up - Vector((0, lean, 0)), 0.42, 0.3)

    def porch(self, x, w, z, out=6.0, y=1.8, top=9.6, posts=3, worn=0.0, gap=None, roof="Roof", key="Trim", deck="Wood"):
        """Across a front whose wall is at z: a plank deck, posts, rails and a lean-to roof. `gap` = the
        steps' (middle, width). Worn: it dips to one side, a post leans and a spindle or two is gone."""
        gx, gw = gap or (x, 5.0)
        n = round(w / 1.05)
        for i in range(n):
            u = x - w / 2 + (i + 0.5) * w / n
            if worn and i not in (0, n - 1) and abs(u - gx) > gw / 2 and self.rng.random() < 0.06 * worn:
                continue
            self.box(deck, (u, y - 0.28, z - out / 2), (w / n - 0.07, 0.28, out))
        self.box("Frame", (x, 0, z - out / 2 + 0.3), (w - 0.8, y - 0.3, out - 0.9))
        self.box(key, (x, y - 0.95, z - out + 0.2), (w, 0.66, 0.3))
        sag = 0.9 * worn

        def high(u):
            t = (u - x) / w + 0.5
            return top - sag * t ** 2

        spots = [x - w / 2 + 0.5 + i * (w - 1) / (posts - 1) for i in range(posts)]
        for i, u in enumerate(spots):
            lean = 0.55 * worn if i == posts - 1 else 0
            p, q = (u - lean, y, z - out + 0.5), (u, high(u), z - out + 0.5)
            self.beam(key, p, q, 0.55)
            self.box(key, (p[0], y, p[2]), (0.95, 0.7, 0.95))
            self.box(key, (u, high(u) - 0.6, p[2]), (0.95, 0.5, 0.95))
            if i:
                a, b = spots[i - 1], u
                if not (a < gx < b):
                    self.rail((a + 0.3, y, p[2]), (b - 0.3 - lean, y, p[2]), 2.9, key, 0.95, 0.16 * worn, 0.35 * worn if i == posts - 1 else 0)
                else:
                    for s, e in ((a + 0.3, gx - gw / 2), (gx + gw / 2, b - 0.3)):
                        if e - s > 1.2:
                            self.box(key, ((e if s < gx - gw / 2 else s), y, p[2]), (0.5, 3.4, 0.5))
                            self.rail((s, y, p[2]), (e, y, p[2]), 2.9, key, 0.95)
        for s in (-1, 1):
            self.rail((x + s * (w / 2 - 0.5), y, z - 0.2), (x + s * (w / 2 - 0.5), y, z - out + 0.8), 2.9, key, 0.95)
        m = 8
        e = 0.7
        for i in range(m):
            a, b = x - w / 2 - e + i * (w + 2 * e) / m, x - w / 2 - e + (i + 1) * (w + 2 * e) / m
            ya, yb = high(max(a, x - w / 2)), high(min(b, x + w / 2))
            self.hexa(key, [(a, ya - 0.1, z - out - 0.1), (b, yb - 0.1, z - out - 0.1), (b, yb - 0.1, z - out + 0.9), (a, ya - 0.1, z - out + 0.9),
                            (a, ya + 0.5, z - out - 0.1), (b, yb + 0.5, z - out - 0.1), (b, yb + 0.5, z - out + 0.9), (a, ya + 0.5, z - out + 0.9)])
            self.courses(roof, [(a, ya + 0.55, z - out - e), (b, yb + 0.55, z - out - e), (b, yb + 0.55 + out * 0.36, z + 0.1), (a, ya + 0.55 + out * 0.36, z + 0.1)], 5, 0.0, i)
        self.steps(gx, z - out, y, gw, "Plinth")

    # --- roofs --------------------------------------------------------------------------------------------
    def courses(self, key, quad, n, worn=0.0, seed=0, thick=0.26, tab=1.9):
        """Shingles in overlapping rows up a slope: quad = eave left, eave right, ridge right, ridge left.
        Worn: some have gone, down to the boards."""
        a, b, c, d = [Vector(p) for p in quad]
        up = (b - a).cross(d - a).normalized()
        if up.y < 0:
            up = -up
        if worn:
            self.slab("Under", [p - up * 0.1 for p in (a, b, c, d)], 0.14)
        for k in range(n):
            t0, t1 = k / n, (k + 1) / n
            p, q = a.lerp(d, t0), b.lerp(c, t0)
            r, s = b.lerp(c, t1), a.lerp(d, t1)
            count = max(1, round((q - p).length / tab)) if worn else 1
            for i in range(count):
                if worn and 0 < k < n - 1 and self.rng.random() < 0.09 * worn:
                    continue
                u0, u1 = i / count, (i + 1) / count
                g = 0.03 if worn else 0
                e0, e1 = p.lerp(q, u0 + (g if i else 0)), p.lerp(q, u1)
                f0, f1 = s.lerp(r, u0 + (g if i else 0)), s.lerp(r, u1)
                self.add(key, [*(v - up * 0.02 for v in (e0, e1, f1, f0)), e0 + up * thick, e1 + up * thick, f1 + up * 0.05, f0 + up * 0.05],
                         [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)])

    def gable(self, w, d, y, rise, over=1.4, worn=0.0, key="Roof", trim="Trim", rows=8, sag=0.0, cx=0.0, cz=0.0, yaw=0):
        """A pitched roof on walls w by d whose ridge runs along x (yaw turns it). `sag`: how far the
        ridge dips in its middle."""
        with self.at(move(cx, 0, cz) @ turn_y(yaw)):
            W, D = w / 2 + over, d / 2 + over
            low = y - rise * over / (d / 2)
            m = 6 if sag else (4 if worn else 1)
            dip = lambda x: -sag * (1 - (x / W) ** 2)  # noqa: E731
            for s in (-1, 1):
                for i in range(m):
                    x0, x1 = -W + i * 2 * W / m, -W + (i + 1) * 2 * W / m
                    quad = [(x0, low + dip(x0) * 0.35, s * D), (x1, low + dip(x1) * 0.35, s * D), (x1, y + rise + dip(x1), 0), (x0, y + rise + dip(x0), 0)]
                    self.courses(key, quad, rows, worn, i)
                    self.beam(trim, (x0, low + dip(x0) * 0.35 - 0.12, s * (D - 0.1)), (x1, low + dip(x1) * 0.35 - 0.12, s * (D - 0.1)), 0.3, 0.6)
                for e in (-1, 1):
                    self.beam(trim, (e * (W - 0.14), low - 0.25, s * D), (e * (W - 0.14), y + rise - 0.25, 0), 0.34, 0.75)
            for i in range(m):
                x0, x1 = -W + i * 2 * W / m, -W + (i + 1) * 2 * W / m
                self.beam(key, (x0, y + rise + dip(x0) + 0.18, 0), (x1, y + rise + dip(x1) + 0.18, 0), 0.9, 0.4)

    def gable_ends(self, w, d, y, rise, worn=0.0, key="Body", sides=("left", "right"), cx=0.0, cz=0.0, yaw=0, vent=True):
        """The triangles under a gable's ends, clapboarded."""
        with self.at(move(cx, 0, cz) @ turn_y(yaw)):
            for name in sides:
                with self.side(name, w, d):
                    self.sheet(key, [(-d / 2, y, 0), (0, y + rise, 0), (d / 2, y, 0)], (0, 0, -1))
                    self.clad(d, y, y + rise * 0.94, [], key, 1.25, worn, lambda v: d / 2 * (1 - (v - y) / rise) - 0.05)
                    if vent and rise > 5:
                        with self.at(move(0, y + rise * 0.42, -0.32)):
                            self.lathe_disc("Trim", 1.3, 0.2)
                            for k in range(4):
                                self.box("Frame", (0, -0.8 + k * 0.42, -0.24), (1.7 - abs(k - 1.5) * 0.3, 0.24, 0.12))

    def lathe_disc(self, key, r, thick):
        self.cyl(key, (0, 0, 0), (0, 0, -thick), r, seg=20)

    def flue(self, x, z, y, h=6.0, key="Brick", w=2.8, d=2.4, lean=0.0):
        """A brick chimney with a corbelled top and a clay pot."""
        with self.at(move(x, y, z) @ turn_z(lean)):
            self.box(key, (0, 0, 0), (w, h, d))
            for i, o in enumerate((0.25, 0.5, 0.3)):
                self.box(key, (0, h + i * 0.4, 0), (w + o, 0.4, d + o))
            self.lathe("Under", (0, h + 1.2, 0), [(0.75, 0), (0.58, 1.3), (0.72, 1.4), (0.72, 1.65), (0.4, 1.65), (0.36, 0.3)], 12)

    # --- signs and light -------------------------------------------------------------------------------------
    def neon(self, key, path, r=0.13, z=-0.5, loop=False):
        """A glass tube along (x, y) points, on little standoffs."""
        self.tube(key, [(x, y, z) for x, y in path], r, 8, loop)

    def signboard(self, x, y, w, h, z=-0.9, key="Frame", edge="Trim"):
        """A blank board for the name, which the map writes on: its face is at z."""
        self.box(key, (x, y, z + 0.25), (w, h, 0.5))
        for s in (-1, 1):
            self.box(edge, (x, y + h / 2 + s * h / 2 - 0.16 * (1 + s) + (0 if s > 0 else 0), z + 0.12), (w + 0.5, 0.32, 0.5))
            self.box(edge, (x + s * (w / 2 + 0.09), y, z + 0.12), (0.32, h, 0.5))
            self.beam("Frame", (x + s * w * 0.36, y + h * 0.6, z + 0.4), (x + s * w * 0.36, y + h * 0.6, 0.1), 0.24)
