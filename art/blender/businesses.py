"""The businesses players buy: the car wash, the diner and the arcade, and what their owners put outside them.
Every one of them made again from nothing, in place of the ones front.py had.

One FBX, art/export/bundles/Businesses.fbx, its parts named <Model>_<Part>, and a manifest beside it for
MeshImporter.adoptNamed. Laid out for Server/Vehicles/FrontProps: a building's 40 wide, from z = -2 back to
20, with its origin at the front of the middle of its lot; its door, name board and roof star go where PLANS
there says. "Main" and "Accent" take the owner's paint and the sign's color.

    blender --background --python art/blender/businesses.py -- [preview <folder>] [only wash,diner]
"""

import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402
from finekit import Fine, rounded  # noqa: E402
from kit import move, rgb, turn_x, turn_y, turn_z  # noqa: E402

CREAM, WOOD, WOOD_DARK = rgb(246, 238, 222), rgb(206, 152, 104), rgb(134, 88, 58)
DARK, STEEL, GLASS = rgb(46, 48, 58), rgb(186, 192, 204), rgb(112, 170, 198)
TEAL, CORAL, GOLD, NAVY = rgb(66, 176, 172), rgb(238, 104, 92), rgb(248, 196, 84), rgb(56, 62, 98)
GREEN, GREEN2, STONE, BLUE = rgb(92, 158, 84), rgb(132, 190, 98), rgb(216, 209, 196), rgb(82, 154, 222)
LAMP, WHITE, RUBBER = rgb(255, 232, 176), rgb(250, 250, 248), rgb(38, 38, 44)
DEEP = 0.8


class Biz(Fine):
    """Fine, with a business's own colors, and the names its shapes use led to them."""

    LED = {"Body": "Main", "Awning": "Accent", "AwningStripe": "Trim", "Sash": "Trim"}

    def __init__(self, name, main=None, accent=None, **more):
        super().__init__(name)
        if main:
            self.mat("Main", main)
            self.mat("Accent", accent, "Paint")
            self.mat("Trim", CREAM, "Trim")
            self.mat("Glass", GLASS, "Glass")
            self.mat("Frame", DARK, "Trim", 40)
            self.mat("Steel", STEEL, "Metal", 40)
            self.mat("Roof", rgb(112, 112, 122), "Roof")
            self.mat("RoofUnits", rgb(172, 176, 186), "Metal", 40)
        for key, (color, surface, *angle) in more.items():
            self.mat(key, color, surface, *angle)

    def add(self, key, points, faces, closed=True):
        super().add(key if key in self.batches else self.LED.get(key, key), points, faces, closed)

    def finish(self):
        for key in [k for k, b in self.batches.items() if not b["bm"].verts]:
            del self.batches[key]
        return super().finish()

    # --- shapes ---------------------------------------------------------------------------------------
    def round(self, key, at, profile, axis="z", seg=20):
        """A (along, radius) outline turned round an axis through `at`."""
        rings = []
        for along, r in profile:
            r = max(r, 0.002)
            ring = [(r * math.cos(math.tau * i / seg), r * math.sin(math.tau * i / seg)) for i in range(seg)]
            rings.append([(at[0] + along, at[1] + c, at[2] + s) if axis == "x" else (at[0] + c, at[1] + s, at[2] + along) for c, s in ring])
        self.loft(key, rings)

    def ball(self, key, at, r, seg=14, squash=1.0):
        n = seg // 2
        self.lathe(key, (at[0], at[1] - r * squash, at[2]), [(r * math.sin(math.pi * i / n), r * squash * (1 - math.cos(math.pi * i / n))) for i in range(n + 1)], seg)

    def bulb(self, x, y, z, r=0.2, key="Lamp"):
        """One of a marquee's, facing -Z, in a little cup."""
        self.round("Frame", (x, y, z), [(0.06, r + 0.08), (-0.05, r + 0.08), (-0.05, r)], "z", 8)
        self.round(key, (x, y, z), [(0, r), (-0.12, r * 0.95), (-0.24, r * 0.6), (-0.28, 0)], "z", 8)

    def ring(self, key, plan, lo, hi, thick=0.35, z=0.0):
        """A band standing off a wall: a closed outline (x, y) with one the same inside it."""
        n = len(plan)
        cx, cy = sum(p[0] for p in plan) / n, sum(p[1] for p in plan) / n
        rows = []
        for i, (x, y) in enumerate(plan):
            a, b = Vector(plan[i - 1]), Vector(plan[(i + 1) % n])
            p = Vector((x, y))
            d0, d1 = (p - a).normalized(), (b - p).normalized()
            n0, n1 = Vector((d0.y, -d0.x)), Vector((d1.y, -d1.x))
            out = (n0 + n1)
            out = out / max(0.4, out.length_squared / 2) if out.length > 1e-6 else n0
            if out.dot(p - Vector((cx, cy))) < 0:
                out = -out
            q = p + out * thick
            rows.append([(x, y, lo), (q.x, q.y, lo), (q.x, q.y, hi), (x, y, hi)])
        rows.append(rows[0])
        self.loft(key, rows, caps=False)

    def store(self, x, w, low, high, bays=2, transom=None, deep=DEEP):
        """A shop window set back in the wall: frame, posts, a bar with small lights over it, and a sill."""
        self.opening(x, low, w, high - low)
        g, f = deep - 0.08, deep - 0.4
        self.sheet("Glass", [(x - w / 2, low, g), (x - w / 2, high, g), (x + w / 2, high, g), (x + w / 2, low, g)], (0, 0, -1))
        for s in (-1, 1):
            self.box("Frame", (x + s * (w / 2 - 0.16), low, f), (0.32, high - low, 0.6))
        self.box("Frame", (x, low, f), (w - 0.64, 0.36, 0.6))
        self.box("Frame", (x, high - 0.32, f), (w - 0.64, 0.32, 0.6))
        for i in range(1, bays):
            self.box("Frame", (x - w / 2 + i * w / bays, low + 0.36, f + 0.06), (0.24, high - low - 0.68, 0.46))
        if transom:
            self.box("Frame", (x, transom, f + 0.02), (w - 0.64, 0.26, 0.54))
        # the sky in it
        for a, b in ((-0.34, -0.2), (-0.14, -0.08)):
            self.sheet("Trim", [(x + a * w, low + 0.4, g - 0.03), (x + (a + 0.16) * w, (transom or high) - 0.36, g - 0.03), (x + (b + 0.16) * w, (transom or high) - 0.36, g - 0.03), (x + b * w, low + 0.4, g - 0.03)], (0, 0, -1))
        self.soft("Trim", (x, low - 0.4, -0.22), (w + 0.9, 0.42, 0.9), 0.1)

    def door(self, x, w=5.0, h=7.8, leaves=2, deep=DEEP, port=False):
        """Glass doors set back in the wall, with kick plates, long handles and a step."""
        self.opening(x, 0, w, h)
        g, f = deep - 0.08, deep - 0.42
        self.sheet("Glass", [(x - w / 2, 0.2, g), (x - w / 2, h, g), (x + w / 2, h, g), (x + w / 2, 0.2, g)], (0, 0, -1))
        for s in (-1, 1):
            self.box("Frame", (x + s * (w / 2 - 0.17), 0, f), (0.34, h, 0.66))
        self.box("Frame", (x, h - 0.34, f), (w - 0.68, 0.34, 0.66))
        lw = (w - 0.68) / leaves
        for i in range(leaves):
            c = x - w / 2 + 0.34 + (i + 0.5) * lw
            for s in (-1, 1):
                self.box("Accent", (c + s * (lw / 2 - 0.2), 0.16, f + 0.1), (0.36, h - 0.54, 0.4))
            self.box("Accent", (c, 0.16, f + 0.1), (lw - 0.76, 1.3, 0.4))
            self.box("Steel", (c, 0.4, f - 0.14), (lw - 0.9, 0.8, 0.08))
            self.box("Accent", (c, h - 0.84, f + 0.1), (lw - 0.76, 0.46, 0.4))
            inner = (1 if i == 0 else -1) if leaves == 2 else 1
            hx = c + inner * (lw / 2 - 0.24)
            self.cyl("Steel", (hx, 2.5, f - 0.42), (hx, 5.0, f - 0.42), 0.1, seg=8)
            for y in (2.7, 4.8):
                self.box("Steel", (hx, y - 0.07, f - 0.24), (0.14, 0.14, 0.36))
            if port:
                self.tube("Steel", [(c + 0.95 * math.cos(math.tau * k / 24), 5.2 + 0.95 * math.sin(math.tau * k / 24), f + 0.02) for k in range(24)], 0.13, 8, loop=True)
        self.soft("Trim", (x, 0, -0.9), (w + 1.6, 0.3, 2.6), 0.1)

    def lantern(self, x, y):
        """On the wall beside a door."""
        self.box("Frame", (x, y - 0.6, -0.1), (0.6, 1.3, 0.2))
        self.beam("Frame", (x, y + 0.4, -0.1), (x, y + 0.7, -0.85), 0.16)
        self.lathe("Frame", (x, y + 0.24, -0.9), [(0.1, 0.72), (0.62, 0.2), (0.62, 0.06), (0.2, 0.06)], 12)
        self.lathe("Lamp", (x, y - 0.42, -0.9), [(0.2, 0), (0.38, 0.2), (0.38, 0.56), (0.28, 0.72)], 12)

    def board(self, x, y, w, h, z=-1.6, lo=11.0, bulbs=True):
        """What holds the name up: a frame round the dark panel FrontProps puts there, on struts."""
        W, H = w + 1.3, h + 1.1
        edge = rounded(W, H, 0.5, 3, x, y)
        self.ring("Accent", edge, z + 0.05, z + 0.95, 0.5)
        self.ring("Trim", rounded(W + 1.0, H + 1.0, 0.8, 3, x, y), z + 0.25, z + 0.85, 0.16)
        self.box("Frame", (x, y - H / 2, z + 0.82), (W, H, 0.16))
        for s in (-1, 1):
            for t in (0.22, 0.42):
                self.beam("Frame", (x + s * W * t, y, z + 0.95), (x + s * W * t, lo, z + 4.4), 0.24)
            self.box("Frame", (x + s * W * 0.36, lo - 0.2, z + 1.0), (0.4, y - lo, 0.3))
        if bulbs:
            n = round((W + 0.5) / 1.5)
            for i in range(n + 1):
                for s in (-1, 1):
                    self.bulb(x - (W + 0.5) / 2 + i * (W + 0.5) / n, y + s * (H / 2 + 0.25), z + 0.05, 0.17)
            for s in (-1, 1):
                for i in range(1, 3):
                    self.bulb(x + s * (W / 2 + 0.25), y - H / 2 - 0.25 + i * (H + 0.5) / 3, z + 0.05, 0.17)


# --- the car wash ------------------------------------------------------------------------------------


def brush(m, key, x, z, lo, hi, r=1.4):
    """An upright roller, its bristles in tufts."""
    seg, n = 22, round((hi - lo) / 0.85)
    step = (hi - lo) / n
    for k in range(n):
        y = lo + k * step
        rings = []
        for h, wide in ((0.02, 0.5), (0.1, 0.92), (step * 0.5, 1.0), (step - 0.1, 0.92), (step - 0.02, 0.5)):
            rings.append([(x + r * wide * (1 if i % 2 else 0.84) * math.cos(math.tau * (i + 0.6 * (k % 2)) / seg), y + h, z + r * wide * (1 if i % 2 else 0.84) * math.sin(math.tau * (i + 0.6 * (k % 2)) / seg)) for i in range(seg)])
        m.loft(key, rings)
    m.cyl("Steel", (x, 0.2, z), (x, lo + 0.05, z), 0.26, seg=10)
    m.cyl("Steel", (x, hi - 0.05, z), (x, 9.6, z), 0.26, seg=10)
    m.lathe("Frame", (x, 0.2, z), [(0.75, 0), (0.75, 0.25), (0.4, 0.45)], 14)


def wash():
    m = Biz("FrontWash", CREAM, GOLD, Lamp=(LAMP, "Lamp"), Tile=(rgb(206, 232, 240), "Trim"), Brush=(BLUE, "Trim", 30), BrushB=(CORAL, "Trim", 30),
            Foam=(WHITE, "Trim", 180), Yellow=(rgb(250, 204, 70), "Paint"))
    # the office: x -20..2, with its corner by the road rounded off by a pier
    w, cx, H = 22, -9, 10.8
    with m.side("front", w, 22, cx, 9):
        m.store(-6.4, 7.6, 2.2, 8.4, bays=2, transom=6.9)
        m.store(6.2, 5.6, 2.2, 8.4, bays=2, transom=6.9)
        m.door(0, 4.4, 7.8, leaves=1)
        m.facade("Main", w, 0, H)
        m.lantern(-2.95, 7.3)
        m.lantern(2.95, 7.3)
        m.awning(17.6, 10.2, 0.2, depth=3.2, drop=1.4, valance=0.7, stripe=1.35)
        # a wave of tiles under the windows
        for a, b in ((-10.6, -2.7), (2.7, 10.6)):
            n = round((b - a) / 0.5)
            top = [(a + (b - a) * i / n, 1.2 + 0.22 * math.sin((a + (b - a) * i / n) * 1.9)) for i in range(n + 1)]
            m.prism("Accent", [(a, 0.9 - 0.3)] + top + [(b, 0.6)], -0.32, 0.05, "z")
            m.prism("Tile", [(a, 0)] + [(a, 0.6), (b, 0.6)] + [(b, 0)], -0.4, 0.05, "z")
    for name in ("left", "back"):
        with m.side(name, w, 22, cx, 9):
            for x in (-6, 0, 6):
                m.window(x, 4.6, 3.6, 3.4, trim="Trim", wall="Main", head=None, cross=(), glass="Glass", blinds=0)
            m.facade("Main", 22, 0, H)
            m.box("Accent", (0, 0.6, -0.12), (21.6, 0.7, 0.3))
            m.box("Tile", (0, 0, -0.16), (21.6, 0.6, 0.4))
            if name == "left":
                m.drain(-9.8, 10)
    # the vacuums down its side
    for z in (4.5, 11.5):
        with m.at(move(-21.2, 0, z)):
            m.soft("Frame", (0, 0, 0), (1.9, 0.4, 1.9), 0.1)
            m.lathe("Accent", (0, 0.4, 0), [(0.8, 0), (0.85, 0.15), (0.85, 3.0), (0.7, 3.4), (0.3, 3.65)], 18)
            m.lathe("Steel", (0, 1.4, 0), [(0.86, 0), (0.92, 0.05), (0.92, 0.25), (0.86, 0.3)], 18)
            m.round("Trim", (-0.86, 2.7, 0), [(0.1, 0.42), (-0.06, 0.42), (-0.1, 0)], "x", 14)
            m.tube("Frame", [(0, 4.0, 0), (-0.5, 4.8, 0.3), (-1.1, 4.4, 0.7), (-1.2, 2.8, 0.9), (-1.0, 1.4, 1.0), (-0.7, 1.1, 1.2)], 0.16, 8)
    m.sweep("Trim", (w, 22), [(-0.3, H), (0.3, H), (0.55, H - 0.35), (0.3, H - 0.6), (-0.3, H - 0.6)], cx, 9)
    m.parapet((w, 22), H, 0.9, 0.7, "Accent", "Trim", cx, 9)
    m.cooler(-14, 13, H + 0.3, (6, 2.6, 4.4))
    m.cooler(-6, 14.5, H + 0.3, (4.4, 2.2, 4), fans=1)
    m.pipe(-2, 9, H + 0.3, 1.6)
    m.duct((-14, 9), (-6, 9), H + 0.3, 0.6)
    m.board(-9, 13.6, 20, 3.6, lo=H + 0.4)
    # the tunnel: tiled walls, a vault over them, and an arch to drive in under
    T, R, mid = 10.6, 3.0, 11.0
    for s in (-1, 1):
        x = mid + s * 9
        m.box("Main", (x + s * 0.2, 0, 9), (1.0, T, 21.8))
        m.box("Tile", (x - s * 0.42, 0, 9), (0.24, 7.6, 21.8))
        for y in (2.4, 5.2):
            m.box("Accent", (x - s * 0.58, y, 9), (0.1, 0.4, 21.8))
        m.box("Steel", (x - s * 0.62, 0, 9), (0.2, 0.5, 21.8))
    for z in (3.5, 9, 14.5):  # little windows down the outside of it
        m.round("Trim", (mid + 9.7, 6.2, z), [(-0.1, 1.45), (0.25, 1.45), (0.3, 1.1), (-0.1, 1.1)], "x", 24)
        m.round("Glass", (mid + 9.7, 6.2, z), [(-0.05, 1.12), (0.12, 1.12), (0.16, 0.0)], "x", 24)
    m.box("Accent", (mid + 9.75, 0.6, 9), (0.3, 0.7, 21.6))
    m.box("Main", (mid, 0, 19.5), (18.2, T, 1.0))
    # the way out at the back, shut
    m.box("Frame", (mid, 0, 18.86), (13, 9.2, 0.3))
    for i in range(8):
        m.soft("Steel", (mid, 0.1 + i * 1.1, 18.64), (12.4, 1.02, 0.22), 0.08)
    n = 14

    def vault(rx, ry, y=T):
        return [(mid - rx * math.cos(math.pi * i / n), y + ry * math.sin(math.pi * i / n)) for i in range(n + 1)]

    outer, inner = vault(9.7, R), vault(9.0, R - 0.6)
    m.prism("Accent", outer + inner[::-1], -1.4, 20, "z")
    m.prism("Main", vault(9.7, R) , 19.0, 19.98, "z")
    for i in range(5):  # ribs over it (the star stands on the middle of it, between them)
        z = 0.6 + i * 4.6
        m.prism("Trim", vault(9.95, R + 0.2) + vault(9.6, R - 0.1)[::-1], z - 0.25, z + 0.25, "z")
    k = 7.4
    mouth = [(mid + k * 1.03, 0), (mid + k * 1.03, 6.6)] + [(mid + k * 1.03 * math.cos(math.pi * i / n), 6.6 + 2.9 * math.sin(math.pi * i / n)) for i in range(1, n)] + [(mid - k * 1.03, 6.6), (mid - k * 1.03, 0)]
    m.prism("Main", [(mid - 9.9, 0), (mid - 9.9, T)] + vault(9.9, R + 0.35)[1:-1] + [(mid + 9.9, T), (mid + 9.9, 0)] + mouth, -2.2, -1.2, "z")
    # rounded bands round the mouth, with lamps between them
    for key, out, wide, z in (("Accent", 0.0, 0.7, -2.75), ("Trim", 0.72, 0.4, -2.5)):
        rows = []
        for i, (x, y) in enumerate(mouth):
            c = Vector((mid, 6.6))
            d = Vector((1, 0)) if i < 2 else Vector((-1, 0)) if i > len(mouth) - 3 else Vector(((x - mid) / k, (y - 6.6) / 2.9)).normalized()
            p, q = Vector((x, y)) + d * out, Vector((x, y)) + d * (out + wide)
            rows.append([(p.x, p.y, -1.9), (p.x, p.y, z + 0.12), (p.x + d.x * 0.12, p.y + d.y * 0.12, z), (q.x - d.x * 0.12, q.y - d.y * 0.12, z), (q.x, q.y, z + 0.12), (q.x, q.y, -1.9)])
        m.loft(key, rows)
    for i in range(13):
        a = math.pi * (i + 0.5) / 13
        m.bulb(mid + (k + 1.7) * math.cos(a) * 0.98, 6.7 + 4.35 * math.sin(a), -2.22, 0.2)
    # a bar hung across at the height there's room for
    for s in (-1, 1):
        m.cyl("Steel", (mid + s * 4, 8.05, -3.0), (mid + s * 4, 9.6, -2.6), 0.05, seg=6)
    m.cyl("Yellow", (mid - 5.4, 7.9, -3.0), (mid + 5.4, 7.9, -3.0), 0.28, seg=12)
    for i in range(6):
        x = mid - 4.5 + i * 1.8
        m.cyl("Frame", (x - 0.4, 7.9, -3.0), (x + 0.4, 7.9, -3.0), 0.3, seg=12)
    # rails to follow, a drain down the middle, rollers to keep cars straight at the mouth
    for s in (-1, 1):
        m.box("Yellow", (mid + s * 4.9, 0, 8.4), (0.34, 0.5, 19.6))
        m.cyl("Yellow", (mid + s * 4.9, 0, -2.6), (mid + s * 4.9, 1.3, -2.6), 0.3, seg=12)
        m.ball("Yellow", (mid + s * 4.9, 1.3, -2.6), 0.3, 12)
    m.box("Frame", (mid, 0, 8.4), (1.2, 0.1, 19.6))
    for i in range(24):
        m.box("Steel", (mid, 0.1, -1.0 + i * 0.82), (1.0, 0.06, 0.24))
    # brushes, curtains and sprays
    for i, z in enumerate((2.6, 8.4, 14.2)):
        for s in (-1, 1):
            brush(m, "Brush" if i % 2 == 0 else "BrushB", mid + s * 6.7, z, 0.9, 8.6)
        m.box("Steel", (mid, 9.6, z), (16.6, 0.4, 0.6))
    for z, key in ((5.4, "BrushB"), (6.2, "Brush"), (11.2, "Brush"), (12.0, "BrushB")):
        m.cyl("Steel", (mid - 8.3, 9.9, z), (mid + 8.3, 9.9, z), 0.14, seg=8)
        for j in range(11):
            x = mid - 5 + j
            low = 4.6 + 0.4 * ((j * 7) % 3)
            m.hexa(key, [(x - 0.38, low, z - 0.06), (x + 0.38, low, z - 0.06), (x + 0.38, low, z + 0.06), (x - 0.38, low, z + 0.06), (x - 0.38, 9.85, z - 0.1), (x + 0.38, 9.85, z - 0.1), (x + 0.38, 9.85, z + 0.1), (x - 0.38, 9.85, z + 0.1)])
    # foam heaped on the corner of the roof, and running down the front
    for x, y, z, r in ((19.3, 12.4, -1.7, 1.5), (17.6, 13.4, -1.6, 1.1), (20.7, 11.0, -1.9, 1.1), (18.6, 14.3, -1.4, 0.75), (20.9, 13.0, -1.3, 0.85), (16.4, 14.1, -1.7, 0.62), (20.9, 9.5, -2.2, 0.7), (20.5, 8.6, -2.3, 0.45), (15.6, 14.0, -1.9, 0.4), (19.9, 15.0, -1.2, 0.4), (3.0, 11.6, -2.0, 0.95), (1.9, 10.9, -2.1, 0.6), (4.1, 12.4, -1.9, 0.6), (2.3, 9.9, -2.3, 0.42)):
        m.ball("Foam", (x, y, z), r, 20)
    return m


# --- the diner ----------------------------------------------------------------------------------------


def diner():
    m = Biz("FrontDiner", CREAM, CORAL, Lamp=(LAMP, "Lamp"), Check=(DARK, "Trim"), Shake=(rgb(255, 176, 192), "Paint", 180), Cherry=(rgb(216, 52, 58), "Paint", 180), Foam=(WHITE, "Trim", 180))
    plan = (40, 22, 5.0, 8)

    def band(key, lo, hi, out=0.0, inn=0.5, lip=0.0):
        m.sweep(key, plan, [(-inn, lo), (out, lo), (out + lip, lo + lip), (out + lip, hi - lip), (out, hi), (-inn, hi)] if lip else [(-inn, lo), (out, lo), (out, hi), (-inn, hi)], 0, 9)

    band("Frame", 0, 0.6, 0.12)
    # stainless steel in flutes, with the owner's paint in a stripe through it
    flutes = [(-0.5, 0.6)]
    for i in range(5):
        y = 0.6 + i * 0.2
        flutes += [(0.0, y + 0.02), (0.14, y + 0.07), (0.14, y + 0.13), (0.0, y + 0.18)]
    m.sweep("Steel", plan, flutes + [(-0.5, 1.6)], 0, 9)
    band("Main", 1.6, 3.2, 0.06)
    band("Accent", 2.2, 2.6, 0.2, lip=0.08)
    m.sweep("Steel", plan, [(-0.5, 3.2), (0.1, 3.2), (0.42, 3.36), (0.42, 3.56), (0.1, 3.72), (-0.5, 3.72)], 0, 9)
    # windows all the way round, between rounded posts
    m.block("Glass", (39.1, 21.1, 4.55, 8), 3.72, 8.2, 0, 9)
    edge = rounded(39.6, 21.6, 4.8, 8, 0, 9)

    def post(x, z, wide=0.42):
        d = Vector((x / 20, 0, (z - 9) / 11))
        m.cyl("Steel", (x, 3.7, z), (x, 8.2, z), wide / 2, seg=8)

    for x in (-13.6, -10.4, -7.2, 7.2, 10.4, 13.6):
        post(x, -1.75)
        post(x, 19.75)
    post(0, 19.75)
    post(-4, 19.75)
    post(4, 19.75)
    for s in (-1, 1):
        for z in (4.4, 7.5, 10.6, 13.7):
            post(s * 19.75, z)
    for i in range(0, len(edge), 3):
        post(*edge[i])
    m.sweep("Steel", (39.5, 21.5, 4.75, 8), [(-0.3, 6.75), (0.06, 6.75), (0.06, 6.95), (-0.3, 6.95)], 0, 9)
    # booths behind the glass: the backs of the seats and lamps over the tables
    for x in (-15.2, -12, -8.8, 8.8, 12, 15.2):
        m.soft("Accent", (x, 3.7, -1.72), (1.5, 1.15, 0.24), 0.1)
        m.lathe("Lamp", (x, 5.85, -1.7), [(0.1, 0.5), (0.42, 0.1), (0.42, 0)], 12)
    # over them: a painted band with checks, and steel
    m.sweep("Steel", plan, [(-0.5, 8.2), (0.1, 8.2), (0.36, 8.32), (0.36, 8.5), (0.1, 8.62), (-0.5, 8.62)], 0, 9)
    band("Main", 8.62, 10.5, 0.06)
    for row in range(2):
        for i in range(26):
            if (i + row) % 2 == 0:
                for s in (-1, 1):
                    x = -15.0 + i * 0.5 if s < 0 else 15.0 - i * 0.5
                    if abs(x) > 4.6:
                        m.box("Check", (x, 9.0 + row * 0.5, -2.1), (0.5, 0.5, 0.14))
        for i in range(24):
            if (i + row) % 2 == 0:
                for s in (-1, 1):
                    m.box("Check", (s * 20.1, 9.0 + row * 0.5, 3.2 + i * 0.5), (0.14, 0.5, 0.5))
    # the roof's rounded edge, with a line of light along under it
    m.sweep("Lamp", plan, [(-0.2, 10.3), (0.5, 10.3), (0.5, 10.5), (-0.2, 10.5)], 0, 9)
    m.sweep("Accent", plan, [(-0.5, 10.5), (0.9, 10.5), (1.35, 10.72), (1.5, 11.0), (1.35, 11.28), (0.9, 11.5), (-0.5, 11.5)], 0, 9)
    m.sweep("Steel", plan, [(-0.6, 11.46), (0.7, 11.46), (0.7, 11.62), (0.4, 11.78), (-0.6, 11.78)], 0, 9)
    m.block("Roof", (39.4, 21.4, 4.7, 8), 11.2, 11.7, 0, 9)
    # the way in: a rounded porch of glass blocks and steel, under a canopy
    with m.at(move(0, 0, -2.9)):
        m.door(0, 5.4, 8.0, port=True)
        m.facade("Main", 8.6, 0, 10.4)
        for s in (-1, 1):
            m.prism("Main", [(s * 4.3, 0), (s * 4.3, 2.0), (s * 4.0, 2.0), (s * 4.0, 0)], 0, 10.4)
            for i in range(9):  # glass blocks up beside the doors
                m.soft("Glass", (s * 3.5, 0.5 + i * 0.86, -0.02), (1.1, 0.78, 0.3), 0.1)
        m.box("Main", (0, 10.3, 0.9), (8.6, 0.2, 1.8))
        out = [(5.6 * math.cos(math.pi * i / 16), -3.6 * math.sin(math.pi * i / 16)) for i in range(17)]
        m.prism("Accent", [(5.6, 0.9)] + out + [(-5.6, 0.9)], 8.75, 9.35)
        m.prism("Steel", [(5.8, 0.9)] + [(x * 1.035, z * 1.055) for x, z in out] + [(-5.8, 0.9)], 8.95, 9.15)
        for i in range(9):
            a = math.pi * (i + 0.5) / 9
            m.lathe("Lamp", (4.7 * math.cos(a), 8.56, -2.75 * math.sin(a)), [(0.12, 0), (0.24, 0.08), (0.24, 0.2)], 10)
        for s in (-1, 1):
            m.cyl("Steel", (s * 4.4, 0.2, -2.0), (s * 4.4, 8.8, -2.0), 0.2, seg=12)
            m.lathe("Frame", (s * 4.4, 0, -2.0), [(0.5, 0), (0.5, 0.2), (0.24, 0.45)], 14)
        m.soft("Trim", (0, 0, -1.6), (10, 0.24, 4.2), 0.1)
    # awnings over the windows either side
    for s in (-1, 1):
        with m.at(move(s * 10.2, 0, -2.36)):
            m.awning(9.6, 8.5, 0, depth=2.7, drop=1.2, valance=0.6, stripe=1.2)
    m.board(0, 13.9, 25, 3.8, lo=11.7)
    # up top: a milkshake as tall as a person and then some, and what a kitchen needs
    with m.at(move(-15.2, 11.7, 4.5) @ turn_z(5)):
        m.lathe("Steel", (0, 0, 0), [(1.5, 0), (1.5, 0.2), (0.6, 0.45), (0.45, 0.9), (0.8, 1.1)], 24)
        m.lathe("Shake", (0, 1.0, 0), [(0.75, 0), (1.05, 0.5), (1.5, 3.4), (1.62, 3.9)], 24, flute=0.08)
        m.lathe("Steel", (0, 4.75, 0), [(1.6, 0), (1.76, 0.08), (1.76, 0.24), (1.6, 0.32)], 24)
        for y, r, h in ((5.0, 1.55, 0.8), (5.6, 1.15, 0.7), (6.15, 0.72, 0.6)):
            m.lathe("Foam", (0, y, 0), [(r * 0.7, 0), (r, h * 0.3), (r * 0.94, h * 0.65), (r * 0.5, h)], 20, flute=0.12)
        m.ball("Cherry", (0, 7.1, 0), 0.46, 16)
        m.tube("Frame", [(0, 7.5, 0), (0.08, 7.9, 0), (0.35, 8.2, 0)], 0.05, 6)
        for i in range(5):
            m.cyl("Accent" if i % 2 == 0 else "Trim", (0.7 + i * 0.13, 5.2 + i * 0.72, 0.3), (0.7 + (i + 1) * 0.13, 5.2 + (i + 1) * 0.72, 0.3), 0.2, seg=10)
    m.cooler(-6, 14, 11.7, (6, 2.8, 4.6))
    m.duct((3, 13), (10, 13), 11.7, 0.7)
    m.lathe("RoofUnits", (3, 13.2, 13), [(0.9, 0), (0.9, 1.2), (1.3, 1.3), (1.3, 1.6), (0.3, 2.1)], 16)
    m.pipe(8, 16.6, 11.7, 1.8)
    # the kitchen's door at the back
    m.box("Frame", (-11.9, 0, 20.1), (3.6, 7.4, 0.5))
    m.box("Accent", (-11.9, 0.2, 20.3), (2.9, 6.8, 0.3))
    m.box("Steel", (-11.9, 0.4, 20.48), (2.4, 1.0, 0.06))
    return m


# --- the arcade ----------------------------------------------------------------------------------------


def arcade():
    m = Biz("FrontArcade", rgb(112, 134, 206), GOLD, Lamp=(LAMP, "Lamp"), Teal=(TEAL, "Paint"), Coral=(CORAL, "Paint"), Violet=(rgb(150, 110, 206), "Paint"), Base=(NAVY, "Wall"), Screen=(rgb(92, 214, 226), "Glass"))
    W, D, H = 40, 22, 16.6
    with m.side("front", W, D, 0, 9):
        for s in (-1, 1):
            m.store(s * 13.4, 8.6, 2.4, 8.8, bays=3, transom=7.3)
            # posters in frames by the doors
            x = s * 6.05
            m.soft("Accent", (x, 2.2, -0.22), (2.7, 5.0, 0.4), 0.1)
            m.box("Screen", (x, 2.5, -0.42), (2.2, 4.4, 0.12))
            if s < 0:  # a little ship and what it's shooting at
                m.prism("Trim", [(x, 4.0), (x - 0.5, 3.0), (x - 0.18, 3.2), (x + 0.18, 3.2), (x + 0.5, 3.0)], -0.56, -0.46, "z")
                for i in range(3):
                    m.box("Coral", (x - 0.6 + i * 0.6, 5.8, -0.51), (0.4, 0.4, 0.1))
                    m.box("Coral", (x - 0.75 + i * 0.6, 5.6, -0.51), (0.12, 0.2, 0.1))
                    m.box("Coral", (x - 0.45 + i * 0.6, 5.6, -0.51), (0.12, 0.2, 0.1))
                m.box("Accent", (x, 4.5, -0.51), (0.1, 0.6, 0.1))
            else:  # a joystick
                m.box("Violet", (x, 3.0, -0.51), (1.4, 0.7, 0.1))
                m.box("Base", (x, 3.7, -0.51), (0.2, 1.5, 0.1))
                m.round("Coral", (x, 5.5, -0.45), [(0, 0.46), (-0.12, 0.46), (-0.2, 0.3), (-0.24, 0)], "z", 16)
            for a, b in ((x - 1.35, 0), (x + 1.35, 0)):
                m.bulb(a + (0.2 if a < x else -0.2), 2.45, -0.42, 0.1)
                m.bulb(a + (0.2 if a < x else -0.2), 6.95, -0.42, 0.1)
        m.door(0, 8.0, 8.4, port=True)
        m.facade("Main", W, 0, H)
        # tiles along the bottom, and piers in three steps up the front with lamps at the top
        for a, b in ((-19.9, -7.9), (7.9, 19.9)):
            m.box("Base", ((a + b) / 2, 0, -0.18), (b - a, 1.7, 0.4))
            m.box("Accent", ((a + b) / 2, 1.7, -0.2), (b - a, 0.22, 0.5))
        for x in (-19.1, -8.3, 8.3, 19.1):
            m.soft("Base", (x, 0, -0.45), (1.9, 2.0, 1.1), 0.1)
            for wide, out, top in ((1.6, 0.4, 16.0), (1.05, 0.62, 16.9), (0.5, 0.84, 17.8)):
                m.box("Accent", (x, 2.0, -out / 2), (wide, top - 2.0, out + 0.1))
        # stripes of color across the top of the wall, seen either side of the marquee
        for s in (-1, 1):
            for i, key in enumerate(("Coral", "Teal", "Violet")):
                m.box(key, (s * 16.9, 11.0 + i * 1.3, -0.1), (3.0, 0.8, 0.3))
    for name in ("left", "right", "back"):
        long = D if name != "back" else W
        with m.side(name, W, D, 0, 9):
            if name == "back":
                for x in (-12, 0, 12):
                    m.window(x, 9.6, 5, 3, trim="Trim", wall="Main", head=None, cross=(), glass="Glass", blinds=0, bars=2)
                m.box("Frame", (6, 0, -0.1), (4.4, 7.6, 0.3))
                m.soft("Steel", (6, 0.1, -0.3), (3.7, 7.1, 0.2), 0.05)
            m.facade("Main", long, 0, H)
            m.box("Base", (0, 0, -0.18), (long - 0.1, 1.7, 0.4))
            m.box("Accent", (0, 1.7, -0.2), (long - 0.1, 0.22, 0.5))
            for x in (-long / 2 + 0.75, long / 2 - 0.75):
                m.box("Accent", (x, 1.9, -0.15), (1.1, H - 1.9, 0.4))
            if name != "back":
                # a rocket in raised blocks
                rows = ["....T....", "...TTT...", "...TST...", "...TST...", "...TTT...", "..CTTTC..", ".CCTTTCC.", ".C.TTT.C.", "....A....", "...AAA...", "....A...."]
                for r, row in enumerate(rows):
                    for c, k in enumerate(row):
                        if k != ".":
                            m.soft({"T": "Trim", "S": "Screen", "C": "Coral", "A": "Accent"}[k], ((c - 4) * 1.02, 13.4 - r * 1.02, -0.2), (0.96, 0.96, 0.5), 0.1)
                for x, y in ((-6.6, 12.4), (6.2, 13.2), (-7.0, 5.4), (6.8, 7.2), (5.6, 3.6)):
                    m.soft("Accent", (x, y - 0.66, -0.12), (0.44, 1.32, 0.3), 0.06)
                    m.soft("Accent", (x, y - 0.22, -0.12), (1.32, 0.44, 0.34), 0.06)
    m.cornice((W, D), H + 0.5, 0.9, 1.5, blocks=None, key="Trim", cz=9)
    m.parapet((W, D), H, 1.1, 0.8, "Main", "Accent", cz=9)
    # the marquee: a deep box with rounded ends, bulbs round its face and under it
    face, back = -4.5, -2.0
    box = [(-14.6, back), (-14.6, face + 0.8), (-14.3, face + 0.25), (-13.8, face), (13.8, face), (14.3, face + 0.25), (14.6, face + 0.8), (14.6, back)]
    m.prism("Base", box, 10.9, 15.5)

    def grown(o):
        return [(x + (o if x > 0 else -o), z - (o if z < back else 0)) for x, z in box]

    for y0, y1, o, key in ((10.35, 10.95, 0.5, "Accent"), (15.45, 16.05, 0.5, "Accent"), (10.2, 10.36, 0.3, "Trim"), (16.05, 16.25, 0.3, "Trim")):
        m.prism(key, grown(o), y0, y1)
    for s in (-1, 1):
        m.box("Accent", (s * 14.25, 10.9, face - 0.02), (0.7, 4.6, 0.5))
    for i in range(23):
        x = -14.3 + i * 28.6 / 22
        for y in (10.65, 15.75):
            m.bulb(x, y, face - 0.5, 0.2)
    for s in (-1, 1):
        for y in (11.7, 12.7, 13.7, 14.7):
            m.bulb(s * 14.25, y, face - 0.27, 0.18)
    for i in range(12):
        for z in (-3.0, -4.1):
            m.lathe("Lamp", (-12.65 + i * 2.3, 10.0, z), [(0.1, 0), (0.24, 0.08), (0.24, 0.22)], 8)
    for s in (-1, 1):  # what it hangs from
        m.cyl("Steel", (s * 11.5, 16.2, -3.9), (s * 8.4, 17.6, -1.9), 0.12, seg=8)
    # a crest over the middle: steps, with a heart in pixels on it
    for wide, y0, y1, out in ((15, 16.6, 18.6, 0.0), (11, 18.6, 20.2, 0.0), (7, 20.2, 21.6, 0.0)):
        m.box("Main", (0, y0, -1.2), (wide, y1 - y0, 1.7))
        m.soft("Accent", (0, y1, -1.2), (wide + 0.6, 0.36, 2.2), 0.1)
    pixels = ["0110110", "1111111", "1111111", "1111111", "0111110", "0011100", "0001000"]
    p = 0.56
    for r, row in enumerate(pixels):
        run = None
        for c, on in enumerate(row + "0"):
            if on == "1" and run is None:
                run = c
            elif on == "0" and run is not None:
                m.box("Coral", ((run + c - 1) / 2 * p - 3 * p, 20.9 - r * p, -2.2), ((c - run) * p, p, 0.3))
                run = None
    m.box("Trim", (-1.12, 20.34, -2.36), (p, p, 0.1))
    m.box("Trim", (-1.68, 19.78, -2.36), (p, p, 0.1))
    # a joystick on the roof, the size of a car
    with m.at(move(-12.5, H + 0.3, 8) @ turn_y(16)):
        m.soft("Base", (0, 0, 0), (7.6, 1.8, 6.2), 0.4)
        m.soft("Violet", (0, 1.8, 0), (6.9, 0.3, 5.5), 0.12)
        m.lathe("Frame", (-1.3, 2.05, 0.2), [(1.4, 0), (1.3, 0.25), (0.95, 0.4), (0.9, 0.6), (0.6, 0.72)], 22)
        m.cyl("Steel", (-1.3, 2.6, 0.2), (-1.75, 5.6, 0.2), 0.3, seg=14)
        m.ball("Coral", (-1.85, 6.3, 0.2), 1.15, 26)
        for x, z, key in ((1.4, -1.2, "Accent"), (2.5, 0.2, "Teal"), (1.2, 1.2, "Coral")):
            m.lathe("Frame", (x, 2.08, z), [(0.72, 0), (0.72, 0.14), (0.6, 0.18)], 18)
            m.lathe(key, (x, 2.2, z), [(0.56, 0), (0.56, 0.24), (0.42, 0.36), (0, 0.38)], 18)
    m.cooler(3, 15, H + 0.3, (6, 2.8, 4.4))
    m.pipe(-4, 16, H + 0.3, 1.8)
    return m


# --- outside them ---------------------------------------------------------------------------------------


def planter():
    m = Biz("FrontPlanter", Wood=(WOOD, "Trim"), Dark=(WOOD_DARK, "Trim"), Soil=(rgb(96, 70, 54), "Trim"), Leaves=(GREEN, "Leaves", 180), LeavesB=(GREEN2, "Leaves", 180), Bloom=(CORAL, "Paint", 60), BloomB=(GOLD, "Paint", 60))
    for i in range(4):
        w = 2.5 + i * 0.09
        for a in range(4):
            with m.at(turn_y(a * 90).to_4x4()):
                m.soft("Wood", (0, 0.22 + i * 0.4, -w / 2), (w - 0.1, 0.36, 0.2), 0.05)
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.beam("Dark", (sx * 1.2, 0, sz * 1.2), (sx * 1.38, 1.95, sz * 1.38), 0.32)
            m.ball("Dark", (sx * 1.38, 2.02, sz * 1.38), 0.2, 10)
    m.box("Soil", (0, 1.4, 0), (2.4, 0.2, 2.4))
    # clipped into a ball over a skirt of flowers
    m.cyl("Dark", (0, 1.5, 0), (0, 2.8, 0), 0.16, seg=8)
    m.puff("Leaves", (0, 3.75, 0), 1.2, 0.95, 3)
    for i in range(9):
        a = math.tau * i / 9
        m.puff("LeavesB", (0.88 * math.cos(a), 1.78, 0.88 * math.sin(a)), 0.44, 0.9, 2)
        key = "Bloom" if i % 2 else "BloomB"
        x, y, z = 1.05 * math.cos(a + 0.2), 2.12 + 0.1 * (i % 3), 1.05 * math.sin(a + 0.2)
        for k in range(5):
            t = math.tau * k / 5
            m.puff(key, (x + 0.13 * math.cos(t), y, z + 0.13 * math.sin(t)), 0.11, 0.6, 1)
        m.puff("LeavesB", (x, y + 0.05, z), 0.07, 0.8, 1)
    return m


def table():
    m = Biz("FrontTable", Steel=(STEEL, "Metal", 40), Wood=(WOOD, "Trim", 40), Accent=(CORAL, "Paint", 30), Trim=(CREAM, "Trim", 30), Frame=(DARK, "Trim", 40), Red=(rgb(206, 58, 52), "Paint", 50))
    m.lathe("Frame", (0, 0, 0), [(1.3, 0), (1.3, 0.14), (0.9, 0.34), (0.2, 0.44)], 22)
    m.cyl("Steel", (0, 0.3, 0), (0, 8.1, 0), 0.13, seg=12)
    m.lathe("Wood", (0, 2.6, 0), [(1.98, 0), (2.1, 0.06), (2.1, 0.2), (2.02, 0.26)], 32)
    m.lathe("Steel", (0, 2.58, 0), [(2.1, 0.04), (2.16, 0.07), (2.16, 0.2), (2.1, 0.23)], 32, closed=False)
    m.ball("Accent", (0, 8.2, 0), 0.24, 12)
    # an umbrella that bellies between its ribs, its edge in scallops
    ribs, sub = 8, 4
    curve = [(0.12, 8.0), (1.1, 7.72), (2.1, 7.24), (3.0, 6.62), (3.55, 6.08)]
    for i in range(ribs):
        key = "Accent" if i % 2 == 0 else "Trim"
        for j in range(sub):
            t0, t1 = [math.tau * (i + (j + e) / sub) / ribs for e in (0, 1)]

            def at(r, y, t, u, drop=0.0):
                sag = 1 - 0.05 * math.sin(math.pi * u)
                return (r * sag * math.cos(t), y - 0.16 * math.sin(math.pi * u) * (r / 3.5) - drop, r * sag * math.sin(t))

            u0, u1 = j / sub, (j + 1) / sub
            for (r0, y0), (r1, y1) in zip(curve, curve[1:]):
                q = [at(r0, y0, t0, u0), at(r0, y0, t1, u1), at(r1, y1, t1, u1), at(r1, y1, t0, u0)]
                m.sheet(key, q, (math.cos(t0) * 0.3, 1, math.sin(t0) * 0.3))
                m.sheet(key, [(x, y - 0.07, z) for x, y, z in q], (-math.cos(t0) * 0.3, -1, -math.sin(t0) * 0.3))
            r, y = curve[-1]
            q = [at(r, y, t0, u0), at(r, y, t1, u1), at(r, y, t1, u1, 0.3 + 0.24 * math.sin(math.pi * u1)), at(r, y, t0, u0, 0.3 + 0.24 * math.sin(math.pi * u0))]
            m.sheet(key, q, (math.cos(t0), 0, math.sin(t0)))
            m.sheet(key, [(x * 0.985, y_, z * 0.985) for x, y_, z in q], (-math.cos(t0), 0, -math.sin(t0)))
        a = math.tau * i / ribs
        m.beam("Steel", (0.12 * math.cos(a), 6.7, 0.12 * math.sin(a)), (2.05 * math.cos(a), 7.14, 2.05 * math.sin(a)), 0.07)
    # stools round it, and lunch on it
    for k in range(3):
        a = math.tau * k / 3
        x, z = 2.7 * math.sin(a), 2.7 * math.cos(a)
        m.lathe("Frame", (x, 0, z), [(0.62, 0), (0.62, 0.1), (0.18, 0.24)], 16)
        m.cyl("Steel", (x, 0.2, z), (x, 1.5, z), 0.12, seg=10)
        m.lathe("Steel", (x, 0.62, z), [(0.42, 0), (0.48, 0.05), (0.42, 0.1)], 16)
        m.lathe("Steel", (x, 1.44, z), [(0.66, 0), (0.74, 0.05), (0.74, 0.16)], 20)
        m.lathe("Accent", (x, 1.58, z), [(0.72, 0), (0.78, 0.1), (0.7, 0.24), (0.4, 0.3), (0, 0.31)], 20)
    m.lathe("Trim", (0.9, 2.86, -0.7), [(0.3, 0), (0.55, 0.08), (0.58, 0.1)], 18)
    m.lathe("Wood", (0.9, 2.93, -0.7), [(0.3, 0), (0.32, 0.1), (0.3, 0.14)], 14)
    m.lathe("Red", (0.9, 3.05, -0.7), [(0.33, 0), (0.33, 0.08)], 14)
    m.lathe("Wood", (0.9, 3.13, -0.7), [(0.32, 0), (0.3, 0.12), (0.18, 0.22), (0, 0.25)], 14)
    m.lathe("Trim", (-0.9, 2.86, -0.5), [(0.2, 0), (0.27, 0.62)], 14)
    m.cyl("Red", (-0.9, 3.4, -0.5), (-0.8, 3.95, -0.45), 0.04, seg=6)
    for x, key in ((-0.35, "Red"), (-0.1, "Trim")):
        m.lathe(key, (x, 2.86, 1.0), [(0.12, 0), (0.13, 0.4), (0.05, 0.56), (0.03, 0.68)], 10)
    return m


def tubeman():
    m = Biz("FrontTubeMan", Accent=(GOLD, "Paint", 180), Frame=(DARK, "Trim", 40), Steel=(STEEL, "Metal", 40), Trim=(WHITE, "Trim", 60), Mouth=(rgb(120, 40, 50), "Trim", 60))
    m.soft("Frame", (0, 0, 0), (2.9, 0.3, 2.9), 0.08)
    m.lathe("Frame", (0, 0.3, 0), [(1.25, 0), (1.36, 0.15), (1.36, 1.1), (1.1, 1.3), (0.95, 1.4)], 24)
    for y in (0.5, 0.75, 1.0):
        m.lathe("Steel", (0, y, 0), [(1.37, 0), (1.42, 0.04), (1.42, 0.1), (1.37, 0.14)], 24)
    # one smooth body, pinched where it folds
    n = 40
    rings = []
    for i in range(n + 1):
        t = i / n
        y = 1.6 + 10.0 * t
        x = 0.55 * math.sin(t * 7.2) * (0.3 + 0.7 * t)
        z = 0.2 * math.sin(t * 5 + 1)
        r = 0.86 - 0.1 * t - 0.07 * max(0, math.cos(t * math.tau * 5)) ** 3
        if t > 0.94:
            r *= 1 - (t - 0.94) * 3
        rings.append([(x + r * math.cos(a), y, z + r * math.sin(a)) for a in (math.tau * k / 20 for k in range(20))])
    m.loft("Accent", rings)
    for s, path in ((-1, [(-0.3, 8.3, 0), (-1.2, 8.6, -0.1), (-2.0, 9.3, -0.2), (-2.3, 10.3, -0.2), (-2.9, 11.2, -0.1)]), (1, [(0.3, 8.3, 0), (1.3, 8.7, 0.1), (2.2, 8.5, 0.1), (2.9, 7.9, 0), (3.6, 7.9, -0.1)])):
        m.tube("Accent", path, 0.36, 12)
        x, y, z = path[-1]
        d = (Vector(path[-1]) - Vector(path[-2])).normalized()
        for k in range(4):  # streamers for fingers
            side = Vector((-d.y, d.x, 0)) * (k - 1.5) * 0.22
            a = Vector(path[-1]) + side - d * 0.1
            m.beam("Accent", a, a + d * 0.75 + side * 0.7, 0.16, 0.08)
    top = rings[-1]
    cx = sum(p[0] for p in top) / 20
    for i in range(9):
        a = math.tau * i / 9
        m.tube("Accent", [(cx + 0.4 * math.cos(a), 11.45, 0.4 * math.sin(a)), (cx + 0.62 * math.cos(a), 12.1, 0.62 * math.sin(a)), (cx + 1.1 * math.cos(a), 12.5, 1.1 * math.sin(a))], 0.1, 6)
    fx = rings[33][0][0] - 0.78
    for s in (-1, 1):
        m.round("Trim", (fx + s * 0.32, 10.2, -0.86), [(0.1, 0.3), (-0.1, 0.3), (-0.2, 0.2), (-0.24, 0)], "z", 18)
        m.round("Frame", (fx + s * 0.28, 10.16, -1.08), [(0.05, 0.14), (-0.04, 0.12), (-0.07, 0)], "z", 12)
    m.prism("Mouth", [(fx - 0.45, 9.62)] + [(fx - 0.45 * math.cos(math.pi * i / 10), 9.62 - 0.42 * math.sin(math.pi * i / 10)) for i in range(1, 10)] + [(fx + 0.45, 9.62)], -1.03, -0.5, "z")
    return m


def star():
    m = Biz("FrontStar", Accent=(GOLD, "Paint", 30), Trim=(CREAM, "Trim", 30), Frame=(DARK, "Trim", 40), Steel=(STEEL, "Metal", 40), Lamp=(LAMP, "Lamp"))

    def shape(r0, r1):
        return [((r0 if i % 2 == 0 else r1) * math.sin(math.pi * i / 5), 5.4 + (r0 if i % 2 == 0 else r1) * math.cos(math.pi * i / 5)) for i in range(10)]

    for s in (-1, 1):
        m.beam("Frame", (s * 1.7, 0, 0.1), (s * 0.9, 4.4, 0.1), 0.3)
        m.beam("Frame", (s * 1.7, 0.1, 2.3), (s * 0.9, 4.6, 0.4), 0.24)
        m.beam("Frame", (s * 1.7, 0.15, 0.1), (s * 1.7, 0.15, 2.3), 0.3)
    m.beam("Frame", (-1.5, 1.2, 0.1), (1.5, 1.2, 0.1), 0.2)
    m.prism("Accent", shape(3.9, 1.8), -0.3, 0.5, "z")
    m.ring("Trim", shape(3.6, 1.62), -0.62, 0.1, 0.34)
    # each arm folded down its middle, as a tin star is
    c = (0, 5.4, -0.95)
    pts = shape(3.3, 1.42)
    for i in range(10):
        a, b = pts[i], pts[(i + 1) % 10]
        m.sheet("Accent", [(*a, -0.34), (*b, -0.34), c], (0, 0, -1))
    for i in range(10):
        a, b = Vector(shape(3.72, 1.7)[i]), Vector(shape(3.72, 1.7)[(i + 1) % 10])
        for t in (0.0, 0.34, 0.67):
            q = a.lerp(b, t)
            m.bulb(q.x, q.y, -0.62, 0.15)
    return m


def fish():
    m = Biz("FrontFish", Stone=(STONE, "Wall"), StoneB=(rgb(190, 182, 170), "Wall"), Frame=(NAVY, "Trim"), Gold=(GOLD, "Metal", 60), GoldB=(rgb(222, 158, 58), "Metal", 60), Eye=(RUBBER, "Trim", 60), Water=(rgb(126, 200, 226), "Glass", 70))
    m.soft("StoneB", (0, 0, 0), (4.8, 0.5, 4.8), 0.12)
    m.soft("Stone", (0, 0.5, 0), (4.0, 0.5, 4.0), 0.1)
    m.box("Stone", (0, 1.0, 0), (3.2, 1.6, 3.2))
    m.sweep("Stone", (3.2, 3.2), [(-0.3, 2.6), (0.1, 2.6), (0.4, 2.85), (0.4, 3.05), (0.2, 3.2), (-0.3, 3.2)])
    m.box("Stone", (0, 2.6, 0), (2.8, 0.58, 2.8))
    for a in range(4):
        with m.at(turn_y(a * 90).to_4x4()):
            m.soft("Frame", (0, 1.25, -1.62), (2.3, 1.1, 0.12), 0.05)
    # the splash it comes out of
    for i in range(11):
        a = math.tau * i / 11
        h = 1.0 + 0.5 * ((i * 5) % 3)
        m.tube("Water", [(0.5 * math.cos(a), 3.1, 0.5 * math.sin(a)), (0.95 * math.cos(a), 3.1 + h * 0.7, 0.95 * math.sin(a)), (1.45 * math.cos(a), 3.1 + h, 1.45 * math.sin(a))], 0.17, 8)
        m.ball("Water", (1.55 * math.cos(a), 3.15 + h, 1.55 * math.sin(a)), 0.22, 10)
    m.lathe("Water", (0, 3.18, 0), [(1.4, 0), (1.3, 0.2), (0.7, 0.3)], 20)
    # the fish: a smooth curve, its scales in rows
    keys = [(0.95, 3.5, 0.3, 0.2), (0.75, 4.2, 0.52, 0.36), (0.35, 5.1, 0.95, 0.64), (-0.1, 6.2, 1.28, 0.9), (-0.3, 7.3, 1.3, 0.94), (-0.2, 8.3, 1.05, 0.8), (0.1, 9.1, 0.66, 0.56), (0.3, 9.6, 0.3, 0.3)]

    def spine(t):
        t = min(max(t, 0), len(keys) - 1.0001)
        i = int(t)
        p = [Vector(keys[min(max(j, 0), len(keys) - 1)]) for j in (i - 1, i, i + 1, i + 2)]
        f = t - i
        return 0.5 * ((2 * p[1]) + (p[2] - p[0]) * f + (2 * p[0] - 5 * p[1] + 4 * p[2] - p[3]) * f * f + (3 * p[1] - p[0] - 3 * p[2] + p[3]) * f ** 3)

    def frame(t):
        c, d = spine(t), spine(t + 0.05) - spine(t - 0.05)
        d = Vector((d.x, d.y)).normalized()
        return c, Vector((-d.y, d.x)), d

    rings, N = [], 28
    for i in range(N + 1):
        c, nn, _ = frame(i * (len(keys) - 1) / N)
        rings.append([(c.x + nn.x * c.z * math.cos(a), c.y + nn.y * c.z * math.cos(a), c.w * math.sin(a)) for a in (math.tau * k / 24 for k in range(24))])
    m.loft("Gold", rings)
    for row in range(8):
        c, nn, d = frame(1.5 + row * 0.42)
        for k in range(-2, 3):
            u = (k + (0.5 if row % 2 else 0)) * 0.36
            if abs(u) < 0.9:
                for s in (-1, 1):
                    q = Vector((c.x, c.y)) + nn * c.z * math.sin(u)
                    z = s * c.w * math.cos(u)
                    m.ball("GoldB", (q.x, q.y, z * 0.95), 0.2, 8, 0.9)
    # tail, back and side fins, ribbed
    def fin(root, tips, z, thick):
        for a, b in zip(tips, tips[1:]):
            m.prism("GoldB", [root, a, b], z - thick, z + thick, "z")
        for t in tips:
            m.beam("Gold", (*root, z), (*t, z), 0.12, thick * 2 + 0.1)

    fin((0.95, 3.75), [(2.6, 2.95), (2.9, 3.6), (2.5, 4.0), (3.0, 4.6), (2.7, 5.2)], 0, 0.1)
    fin((0.75, 6.4), [(1.6, 5.5), (2.3, 6.3), (2.4, 7.1), (2.0, 7.8), (1.0, 8.2)], 0, 0.09)
    for s in (-1, 1):
        fin((0.0, 6.9), [(0.9, 5.6), (0.6, 5.2), (0.1, 5.1), (-0.2, 5.4)], s * 1.02, 0.07)
        m.round("Gold", (-0.05, 8.45, s * 0.7), [(-0.1 * s, 0.34), (0.08 * s, 0.34), (0.12 * s, 0.26), (0.12 * s, 0)], "z", 18)
        m.round("Eye", (-0.05, 8.45, s * 0.8), [(-0.02 * s, 0.22), (0.08 * s, 0.18), (0.12 * s, 0)], "z", 16)
    m.tube("GoldB", [(0.2, 9.68, -0.34), (-0.16, 9.45, -0.2), (-0.26, 9.38, 0), (-0.16, 9.45, 0.2), (0.2, 9.68, 0.34)], 0.13, 8)
    # and its crown, a little crooked
    with m.at(move(0.42, 9.55, 0) @ turn_z(-18).to_4x4()):
        m.lathe("Gold", (0, 0, 0), [(0.58, 0), (0.66, 0.06), (0.64, 0.42), (0.5, 0.42), (0.5, 0)], 24)
        for k in range(6):
            a = math.tau * k / 6
            m.cyl("Gold", (0.57 * math.cos(a), 0.36, 0.57 * math.sin(a)), (0.68 * math.cos(a), 0.92, 0.68 * math.sin(a)), 0.18, 0.05, seg=8)
            m.ball("GoldB", (0.7 * math.cos(a), 0.98, 0.7 * math.sin(a)), 0.1, 8)
    return m


def fountain():
    m = Biz("FrontFountain", Stone=(STONE, "Wall", 45), StoneB=(rgb(190, 182, 170), "Wall", 45), Water=(rgb(112, 196, 224), "Glass", 70), Gold=(GOLD, "Metal", 60))
    m.lathe("StoneB", (0, 0, 0), [(5.0, 0), (5.0, 0.2), (4.8, 0.32)], 40)
    m.lathe("Stone", (0, 0.3, 0), [(4.3, 0), (4.4, 0.2), (4.05, 0.4), (4.05, 0.9), (4.5, 1.15), (4.6, 1.3), (4.6, 1.5), (4.45, 1.6), (3.9, 1.6), (3.8, 1.5), (3.8, 0.3)], 40, closed=False)
    m.lathe("StoneB", (0, 0.3, 0), [(3.9, 0), (3.9, 0.3)], 40)
    for i in range(16):
        a = math.tau * i / 16
        with m.at(turn_y(-math.degrees(a)).to_4x4()):
            m.soft("StoneB", (4.12, 0.72, 0), (0.3, 0.6, 1.1), 0.08)
    m.lathe("Water", (0, 1.45, 0), [(3.86, 0), (3.86, 0.08)], 40)
    for r in (1.7, 2.6):  # ripples
        m.lathe("Water", (0, 1.5, 0), [(r, 0.02), (r + 0.1, 0.09), (r + 0.2, 0.02)], 36, closed=False)
    m.lathe("Stone", (0, 0.5, 0), [(1.2, 0), (1.2, 0.9), (1.0, 1.15), (0.62, 1.3)], 28)
    m.lathe("Stone", (0, 1.75, 0), [(0.5, 0), (0.42, 0.3), (0.46, 0.9), (0.62, 1.3), (0.5, 1.5)], 28, flute=0.06)
    m.lathe("Stone", (0, 3.2, 0), [(0.5, 0), (1.2, 0.16), (2.0, 0.55), (2.15, 0.8), (2.1, 0.9), (1.9, 0.9), (1.8, 0.72)], 36)
    m.lathe("Water", (0, 3.95, 0), [(1.86, 0), (1.86, 0.06)], 36)
    m.lathe("Stone", (0, 3.9, 0), [(0.42, 0), (0.3, 0.2), (0.28, 0.55), (0.4, 0.72)], 20)
    m.lathe("Gold", (0, 4.6, 0), [(0.2, 0), (0.36, 0.16), (0.3, 0.36), (0.1, 0.5)], 16)
    # water spilling from the bowl
    for i in range(12):
        a = math.tau * (i + 0.5) / 12
        c, s = math.cos(a), math.sin(a)
        m.tube("Water", [(1.95 * c, 4.08, 1.95 * s), (2.3 * c, 4.02, 2.3 * s), (2.5 * c, 3.4, 2.5 * s), (2.62 * c, 2.4, 2.62 * s), (2.68 * c, 1.5, 2.68 * s)], 0.1, 7)
        m.ball("Water", (2.68 * c, 1.56, 2.68 * s), 0.24, 8, 0.5)
    return m


def lease():
    m = Biz("FrontLease", Wood=(WOOD, "Trim"), Dark=(WOOD_DARK, "Trim"), Trim=(CREAM, "Trim"), Accent=(CORAL, "Paint"), Steel=(STEEL, "Metal", 40), Leaves=(GREEN, "Leaves", 180), Bloom=(GOLD, "Paint", 60))
    for s in (-1, 1):
        x = s * 6.0
        m.soft("Wood", (x, 0, 0.3), (0.8, 9.0, 0.8), 0.1)
        m.soft("Dark", (x, 0, 0.3), (1.2, 0.8, 1.2), 0.12)
        m.soft("Dark", (x, 9.0, 0.3), (1.1, 0.3, 1.1), 0.1)
        m.ball("Accent", (x, 9.55, 0.3), 0.34, 14)
        for y in (3.4, 7.6):
            m.beam("Steel", (x, y, 0.3), (s * 5.2, y, 0.1), 0.18)
        # grass and flowers round its feet
        for i in range(6):
            a = math.tau * i / 6
            m.puff("Leaves", (x + 0.85 * math.cos(a), 0.3, 0.3 + 0.8 * math.sin(a)), 0.42, 0.9, 2)
            if i % 2 == 0:
                m.puff("Bloom", (x + 1.0 * math.cos(a), 0.78, 0.3 + 0.95 * math.sin(a)), 0.15, 0.8, 1)
    m.soft("Trim", (0, 2.9, 0.02), (10.4, 5.2, 0.44), 0.08)
    edge = rounded(10.5, 5.3, 0.1, 2, 0, 5.5)
    m.ring("Wood", edge, -0.34, 0.4, 0.36)
    # a little pitched roof over it
    m.prism("Dark", [(-1.0, 8.55), (0.2, 9.35), (1.4, 8.55), (1.4, 8.8), (0.2, 9.6), (-1.0, 8.8)], -5.55, 5.55, "x")
    m.box("Wood", (0, 8.35, 0.2), (11.2, 0.3, 0.5))
    m.box("Accent", (0, 3.15, -0.24), (9.4, 0.22, 0.06))
    return m


MAKERS = (wash, diner, arcade, planter, table, tubeman, star, fish, fountain, lease)


def main():
    kit.style.reset_scene()
    only = sys.argv[sys.argv.index("only") + 1].split(",") if "only" in sys.argv else None
    makers = [k for k in MAKERS if not only or k.__name__ in only]
    roots = [make().finish() for make in makers]
    if "preview" in sys.argv:
        out = sys.argv[sys.argv.index("preview") + 1]
        os.makedirs(out, exist_ok=True)
        for i, r in enumerate(roots):
            kit.place(r, i * 200, 0, 0)
        for i, (make, r) in enumerate(zip(makers, roots)):
            x = i * 200
            if make in MAKERS[:3]:
                kit.shoot(out, r.name + "_a", (x - 30, 14, -46), (x, 7, 2), 36, (1200, 760))
                kit.shoot(out, r.name + "_b", (x + 34, 26, -40), (x, 7, 6), 36, (1200, 760))
            else:
                size = 6 if make in (planter, lease) else 7
                kit.shoot(out, r.name, (x - 9 * size / 6, size * 1.2, -15 * size / 6), (x, size * 0.72 if make is not planter else 2.2, 0), 34, (640, 560))
        kit.reset(roots)
    if not only:
        kit.bundle(roots, "Businesses")
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(kit.style.ART_DIR, "businesses.blend"))


if __name__ == "__main__":
    main()
