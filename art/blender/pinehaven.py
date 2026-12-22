"""Pinehaven's own buildings and street furniture: the chapel, Pine Diner (walk-in), the five shops and
inns that line its streets, and the small things on its sidewalks (see kit.py for the axes and rules).

The street buildings are drawn to stand where the city's generic ones stood: 31 x 62 (hardware, brick),
52 x 56 (inn, turret) and 44 x 30 (cottage), facing -Z. Each has a flat Face for the shop's name, a Body
the map tints and an Awning in the shop's color.

    blender --background --python art/blender/pinehaven.py                  # export art/export/bundles/Pinehaven*.*
    blender --background --python art/blender/pinehaven.py -- preview <dir> # and render them
"""

import importlib
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import intersect_point_tri_2d

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402
import joule  # noqa: E402
import timber  # noqa: E402

for mod in (kit, joule, timber):
    importlib.reload(mod)
from joule import LAMP, arc, faces_round, ledge, ring_points  # noqa: E402
from kit import DARK, GLASS, GOLD, STEEL, Model, move, place, rgb, turn_x, turn_y  # noqa: E402
from timber import chimney, planting, rail, roof, stones  # noqa: E402

CREAM = rgb(244, 236, 216)
IVORY = rgb(240, 238, 230)
SLATE = rgb(76, 86, 104)
PINE_ROOF = rgb(58, 96, 82)
RUST_ROOF = rgb(150, 78, 60)
STONE = rgb(166, 160, 152)
STONE_DARK = rgb(132, 128, 126)
OAK = rgb(122, 80, 52)
BEAM = rgb(88, 62, 48)
PLANK = rgb(172, 128, 90)
BRASS = rgb(206, 162, 78)


def mats(m, body, roof_color, trim=CREAM, door=rgb(52, 92, 88), plank=PLANK):
    """The batches every building here shares, under the names timber.py's helpers draw with."""
    m.mat("Body", body, "Wall")
    m.mat("Trim", trim, "Frame")
    m.mat("Sash", IVORY, "Frame")
    m.mat("Plank", plank, "Wall")
    m.mat("Roof", roof_color, "Roof")
    m.mat("Stone", STONE, "Concrete")
    m.mat("StoneDark", STONE_DARK, "Concrete")
    m.mat("Door", door, "Accent")
    m.mat("Metal", rgb(64, 66, 74), "Metal")
    m.mat("Brass", BRASS, "Metal")
    m.mat("Windows", GLASS, "Glass")
    m.mat("WindowsLitA", GLASS, "Glass")
    m.mat("WindowsLitB", GLASS, "Glass")
    m.mat("WindowsLitC", GLASS, "Glass")
    m.mat("WindowsShop", rgb(70, 96, 120), "Glass")
    m.mat("Lamp", LAMP, "Headlight")
    m.mat("Awning", rgb(60, 110, 96), "Accent")
    m.mat("AwningStripe", CREAM, "Accent")
    m.mat("Face", rgb(48, 78, 70), "Accent")


def clapboard(m, key, x0, x1, y0, y1, step=1.25, out=0.24, taper=None):
    """Overlapping boards on a wall facing -Z. `taper(y)` gives the half width at a height (gables)."""
    n = max(1, round((y1 - y0) / step))
    s = (y1 - y0) / n
    for i in range(n):
        a, b = y0 + i * s, y0 + (i + 1) * s
        l0, r0, l1, r1 = x0, x1, x0, x1
        if taper:
            h0, h1 = taper(a), max(0.05, taper(b))
            if h0 < 0.4:
                continue
            l0, r0, l1, r1 = -h0, h0, -h1, h1
        m.hexa(key, [(l0, a, 0.1), (r0, a, 0.1), (r1, b, 0.1), (l1, b, 0.1), (l0, a, -out), (r0, a, -out), (r1, b, -0.03), (l1, b, -0.03)])


def boarded(m, w, d, y0, y1, key="Body", skip=(), corner=1.0):
    """A clapboard box with corner boards."""
    m.box(key, (0, y0, 0), (w, y1 - y0, d))
    for side, length, frame in faces_round(m, w, d):
        if side in skip:
            continue
        with frame:
            clapboard(m, key, -length / 2 + corner - 0.1, length / 2 - corner + 0.1, y0, y1)
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.box("Trim", (sx * (w / 2 - corner / 2 + 0.33), y0, sz * (d / 2 - corner / 2 + 0.33)), (corner, y1 - y0, corner))


def window(m, x, y, w, h, glass="Windows", shutters=None, box=False, hood=True, bars=1, z=0.0):
    """A sash window on a wall facing -Z: casing, a sill on two brackets, a moulded hood."""
    m.box(glass, (x, y, z - 0.2), (w, h, 0.5))
    for s in (-1, 1):
        m.box("Trim", (x + s * (w / 2 + 0.3), y - 0.05, z - 0.3), (0.62, h + 0.1, 0.8))
        m.box("Trim", (x + s * (w / 2 - 0.2), y - 1.15, z - 0.4), (0.45, 0.7, 0.7))
    m.box("Trim", (x, y - 0.5, z - 0.5), (w + 1.9, 0.45, 1.2))
    m.box("Trim", (x, y + h, z - 0.35), (w + 1.5, 0.75, 0.95))
    if hood:
        m.box("Trim", (x, y + h + 0.75, z - 0.55), (w + 2.1, 0.35, 1.35))
    m.box("Sash", (x, y + h * 0.5, z - 0.5), (w, 0.3, 0.3))
    for i in range(bars):
        m.box("Sash", (x - w / 2 + (i + 1) * w / (bars + 1), y, z - 0.48), (0.2, h, 0.2))
    if shutters:
        for s in (-1, 1):
            sx = x + s * (w / 2 + 1.55)
            m.box(shutters, (sx, y - 0.02, z - 0.32), (1.7, h, 0.4))
            for k in range(int(h / 0.75)):
                m.box(shutters, (sx, y + 0.3 + k * 0.75, z - 0.56), (1.25, 0.36, 0.22), turn=turn_x(24))
    if box:
        m.box("Plank", (x, y - 1.8, z - 1.05), (w + 0.4, 1.2, 1.3))
        for i in range(int(w * 1.5)):
            fx = x - w / 2 + 0.45 + i / 1.5
            m.lathe("Leaves", (fx, y - 0.75, z - 1.05), [(0.1, 0), (0.5, 0.3), (0.36, 0.8), (0.05, 1)], 6)
            m.lathe("Flowers", (fx + 0.15, y - 0.1 + (i % 3) * 0.12, z - 1.3), [(0.1, 0), (0.33, 0.2), (0.05, 0.5)], 6)


def panel_door(m, x, y, w=4.2, h=7.6, z=0.0, double=False):
    """A panelled door with a lit upper pane, a transom and a lantern beside it."""
    m.box("Door", (x, y, z - 0.25), (w, h, 0.6))
    for s in (-1, 1):
        m.box("Trim", (x + s * (w / 2 + 0.4), y, z - 0.35), (0.8, h + 1.7, 0.9))
    m.box("Trim", (x, y + h, z - 0.35), (w, 0.35, 0.8))
    m.box("WindowsLitB", (x, y + h + 0.35, z - 0.25), (w, 1.35, 0.5))
    m.box("Trim", (x, y + h + 1.7, z - 0.45), (w + 2.2, 0.6, 1.2))
    leaves = (-0.25, 0.25) if double else (0,)
    lw = w / len(leaves)
    for k in leaves:
        cx = x + k * w
        m.box("WindowsLitA", (cx, y + h * 0.52, z - 0.5), (lw * 0.62, h * 0.36, 0.24))
        m.box("Trim", (cx, y + h * 0.7, z - 0.6), (lw * 0.62, 0.16, 0.16))
        for a in (0.08, 0.3):
            m.box("Door", (cx, y + h * a, z - 0.62), (lw * 0.62, h * 0.15, 0.2), taper=0.94)
        side = -1 if k > 0 else 1
        m.lathe("Brass", (cx + side * lw * 0.4, y + h * 0.42, z - 0.78), [(0.05, 0), (0.2, 0.08), (0.2, 0.3), (0.05, 0.38)], 8)
    if double:
        m.box("Trim", (x, y, z - 0.6), (0.2, h, 0.2))


def lantern(m, x, y, z=0.0):
    """A wall lantern on a wall facing -Z."""
    m.box("Metal", (x, y - 0.2, z - 0.15), (0.7, 1.5, 0.4))
    m.tube("Metal", [(x, y + 1, z - 0.3), (x, y + 1.5, z - 0.8), (x, y + 1.45, z - 1.3)], 0.1, 6)
    m.lathe("Lamp", (x, y, z - 1.3), [(0.2, 0), (0.34, 0.15), (0.4, 0.95), (0.2, 1.05)], 8)
    m.lathe("Metal", (x, y + 1.05, z - 1.3), [(0.58, 0), (0.5, 0.12), (0.12, 0.5), (0.05, 0.75)], 8)
    m.lathe("Metal", (x, y - 0.16, z - 1.3), [(0.1, 0), (0.32, 0.05), (0.32, 0.16)], 8)


def awning(m, x, y, w, reach=4.2, drop=1.7, z=0.0):
    """A striped canvas awning on a wall facing -Z, with a scalloped valance; y is its lower edge."""
    n = max(5, int(w / 1.7) | 1)
    s = w / n
    for i in range(n):
        key = "AwningStripe" if i % 2 else "Awning"
        a, b = x - w / 2 + i * s, x - w / 2 + (i + 1) * s
        t = 0.16
        m.hexa(key, [(a, y + drop, z - 0.3), (b, y + drop, z - 0.3), (b, y, z - reach), (a, y, z - reach),
                     (a, y + drop + t, z - 0.3), (b, y + drop + t, z - 0.3), (b, y + t, z - reach), (a, y + t, z - reach)])
        c, r = (a + b) / 2, s / 2
        edge = [(c - r, y + 0.1), (c - r, y - 0.55)] + [(c - r * math.cos(math.pi * k / 6), y - 0.55 - r * 0.6 * math.sin(math.pi * k / 6)) for k in range(1, 6)] + [(c + r, y - 0.55), (c + r, y + 0.1)]
        m.prism(key, edge, z - reach - 0.08, z - reach + 0.08, "z")
    for sx in (-1, 1):
        m.beam("Metal", (x + sx * (w / 2 - 0.2), y - 0.05, z - reach + 0.15), (x + sx * (w / 2 - 0.2), y - 1.2, z - 0.2), 0.14)
    m.box("Metal", (x, y + drop + 0.1, z - 0.25), (w + 0.4, 0.4, 0.5))


def bracketed_cornice(m, x0, x1, y, out=1.5, every=2.4, z=0.0, key="Trim"):
    """A deep moulded cornice on a wall facing -Z, on a row of scrolled brackets."""
    w, c = x1 - x0, (x0 + x1) / 2
    m.box(key, (c, y, z - 0.2), (w, 1.5, 0.6))
    m.box(key, (c, y + 1.5, z - out * 0.36), (w + out * 0.5, 0.4, out * 0.72))
    m.box(key, (c, y + 1.9, z - out * 0.5), (w + out, 0.5, out))
    m.box(key, (c, y + 2.4, z - out * 0.4), (w + out * 0.7, 0.25, out * 0.8))
    n = max(1, int(w / every))
    for i in range(n + 1):
        x = x0 + 0.5 + i * (w - 1) / n
        prof = [(z - 0.45, y + 0.1), (z - 0.75, y + 0.2), (z - 0.7, y + 0.8), (z - out * 0.72, y + 1.2), (z - out * 0.72, y + 1.52), (z - 0.45, y + 1.52)]
        m.prism(key, [(a, b) for a, b in prof], x - 0.22, x + 0.22, "x")


def shop_glass(m, x0, x1, y0, y1, z=0.0, bay=4.4, panel=True):
    """Display windows on a wall facing -Z: panelled below, small lights above."""
    w, c = x1 - x0, (x0 + x1) / 2
    n = max(1, round(w / bay))
    m.box("WindowsShop", (c, y0, z - 0.25), (w, y1 - y0, 0.5))
    if panel:
        m.box("Door", (c, 0.2, z - 0.4), (w, y0 - 0.2, 0.9))
        for i in range(n):
            m.box("Trim", (x0 + (i + 0.5) * w / n, 0.7, z - 0.9), (w / n - 1.1, y0 - 1.2, 0.18), taper=0.94)
    m.box("Trim", (c, y0, z - 0.5), (w + 0.4, 0.35, 1.3))
    m.box("Trim", (c, y1 - 0.4, z - 0.45), (w + 0.4, 0.5, 0.8))
    m.box("Sash", (c, y0 + (y1 - y0) * 0.72, z - 0.45), (w, 0.26, 0.42))
    for i in range(n + 1):
        m.box("Trim", (x0 + i * w / n, y0 + 0.35, z - 0.45), (0.45, y1 - y0 - 0.75, 0.7))
    for i in range(n * 3):
        if i % 3:
            m.box("Sash", (x0 + i * w / n / 3, y0 + (y1 - y0) * 0.72 + 0.26, z - 0.42), (0.16, (y1 - y0) * 0.28 - 0.66, 0.26))


def barrel(m, x, z, y=0.0, r=1.25, h=3.1):
    m.lathe("Plank", (x, y, z), [(r * 0.8, 0), (r, h * 0.35), (r, h * 0.62), (r * 0.8, h)], 14)
    for k in (0.16, 0.78):
        m.lathe("Metal", (x, y + h * k, z), [(r * 0.95, 0), (r * 0.95, 0.28)], 14)


def ac_unit(m, x, y, z):
    m.box("Metal", (x, y, z), (4.4, 0.4, 3.4))
    m.box("Sash", (x, y + 0.4, z), (4, 2.2, 3))
    m.cyl("Metal", (x, y + 2.6, z), (x, y + 2.85, z), 1.2, seg=14)
    for k in range(4):
        m.box("Metal", (x, y + 0.8 + k * 0.42, z - 1.55), (3.2, 0.16, 0.14))


# --- the chapel --------------------------------------------------------------------------------------


def lancet(m, x, y, w, h, glass, z=0.0):
    """A pointed stained-glass window on a wall facing -Z."""
    r = w * 0.95
    tall = h - r * 0.87
    left = [(x + w / 2 - w + (w - w * math.cos(math.radians(a))), y + tall + w * math.sin(math.radians(a))) for a in range(0, 61, 12)]
    right = [(2 * x - px, py) for px, py in reversed(left[:-1])]
    curve = left + right
    outline = [(x + w / 2, y), (x - w / 2, y)] + curve
    m.prism(glass, outline, z - 0.45, z + 0.05, "z")
    path = [(x - w / 2, y)] + curve + [(x + w / 2, y)]
    for a, b in zip(path, path[1:]):
        m.beam("Trim", (*a, z - 0.45), (*b, z - 0.45), 0.9, 0.55)
    m.box("Trim", (x, y - 0.5, z - 0.5), (w + 1.6, 0.5, 1.3))
    m.box("Metal", (x, y, z - 0.5), (0.14, h - 0.5, 0.2))
    for k in range(1, 4):
        m.box("Metal", (x, y + tall * k / 3.4, z - 0.5), (w, 0.14, 0.18))
    # a diamond in each light, and a round one in the point
    for k in range(3):
        cy = y + tall * (k + 0.5) / 3.4
        for s in (-1, 1):
            cx, a, b = x + s * w / 4, w * 0.17, tall / 3.4 * 0.38
            m.prism(("StainRed", "StainGold", "StainBlue")[(k + (s > 0)) % 3], [(cx - a, cy), (cx, cy - b), (cx + a, cy), (cx, cy + b)], z - 0.56, z - 0.4, "z")
    m.cyl("StainGold", (x, y + tall + 0.7, z - 0.58), (x, y + tall + 0.7, z - 0.4), w * 0.2, seg=10)


def chapel():
    """Pinehaven Chapel: a clapboard nave, 26 x 44, on fieldstone, its steeple 62 tall over the door."""
    m = Model("PineChapel")
    mats(m, IVORY, SLATE, rgb(250, 248, 240), rgb(134, 52, 46))
    planting(m, rgb(236, 226, 240))
    for key, color in (("StainRed", rgb(206, 78, 74)), ("StainGold", rgb(238, 190, 84)), ("StainBlue", rgb(84, 142, 204))):
        m.mat(key, color, "Glass")
    w, d, b, t, rise = 26, 44, 2, 17, 12.5
    with m.at(move(0, 0, 6)):
        stones(m, w + 1.4, d + 1.4, 0, b, 3)
        m.box("Trim", (0, b, 0), (w + 1.8, 0.35, d + 1.8))
        boarded(m, w, d, b + 0.35, t, corner=1.2)
        roof(m, w, d, t, rise, 2.2, 10, "z", gable="Body", battens=False)
        for side, length, frame in faces_round(m, w, d):
            with frame:
                m.box("Trim", (0, t - 1.2, -0.25), (length + 0.6, 1.2, 0.6))
                if side in ("left", "right"):
                    for k in range(5):
                        x = (k - 2) * 8.4
                        lancet(m, x, b + 3, 3.4, 10.4, "WindowsLitA" if k % 2 else "WindowsLitB")
                    for k in range(6):  # stepped buttresses between them
                        x = (k - 2.5) * 8.4
                        x = max(-length / 2 + 1.2, min(length / 2 - 1.2, x))
                        m.box("Stone", (x, 0, -1.1), (1.9, 7, 2.4))
                        m.hexa("StoneDark", [(x - 1.1, 7, -2.5), (x + 1.1, 7, -2.5), (x + 1.1, 7, 0), (x - 1.1, 7, 0), (x - 1.1, 7.4, -2.5), (x + 1.1, 7.4, -2.5), (x + 1.1, 9, -0.9), (x - 1.1, 9, -0.9)])
                        m.box("Trim", (x, 8, -0.45), (1.2, t - 9.4, 0.9))
                else:
                    clapboard(m, "Body", 0, 0, t, t + rise - 0.6, taper=lambda y: (w / 2) * (1 - (y - t) / rise) - 0.2)
                if side == "back":
                    lancet(m, 0, 7, 6, 14, "WindowsLitC")
                    for s in (-1, 1):
                        lancet(m, s * 7.4, 6, 3, 9, "WindowsLitA")
        # a low vestry on the west side
        with m.at(move(-w / 2 - 5, 0, 13)):
            stones(m, 11, 13, 0, b, 9)
            m.box("Body", (0, b, 0), (10, 8, 12))
            for side, length, frame in faces_round(m, 10, 12):
                if side == "right":
                    continue
                with frame:
                    clapboard(m, "Body", -length / 2, length / 2, b, b + 8)
                    if side == "left":
                        window(m, 0, b + 2.4, 3.4, 4, "WindowsLitC")
                    elif side == "front":
                        panel_door(m, 0, b, 3.6, 5.6)
            m.hexa("Roof", [(-6.4, b + 7.6, -7.2), (5.2, b + 11.6, -7.2), (5.2, b + 11.6, 7.2), (-6.4, b + 7.6, 7.2), (-6.4, b + 8.4, -7.2), (5.2, b + 12.4, -7.2), (5.2, b + 12.4, 7.2), (-6.4, b + 8.4, 7.2)])
            m.box("Stone", (0, 0, -7.6), (5, 1.3, 2.4))
    chimney(m, 8.5, 20, 2.6, 2.6, 33, 5, 1.01, 20)
    # the tower
    tw, tz = 12, -19
    with m.at(move(0, 0, tz)):
        stones(m, tw + 1.6, tw + 1.6, 0, 4, 21)
        m.box("Trim", (0, 4, 0), (tw + 2, 0.4, tw + 2))
        boarded(m, tw, tw, 4.4, 33, skip=("back",), corner=1.3)
        ledge(m, "Trim", tw, tw, 26.4, 0.7, 0.8, 0.2)
        ledge(m, "Trim", tw, tw, 31.6, 0.8, 0.7, 0.2)
        ledge(m, "Trim", tw, tw, 32.4, 0.6, 1.4, 0.2)
        ledge(m, "Trim", tw, tw, 33.0, 0.4, 1.0, 1)
        m.box("Trim", (0, 33.0, 0), (tw, 0.45, tw))
        for side, length, frame in faces_round(m, tw, tw):
            with frame:
                if side == "front":
                    # the doorway: a stone arch, double doors, a rose window over them
                    arch = arc(0, 7.6, 3.9, 0, 180, 12)
                    m.prism("Door", [(3.9, 1.2), (-3.9, 1.2)][::-1] + arch, -0.95, 0.2, "z")
                    path = [(3.9, 1.2)] + arch + [(-3.9, 1.2)]
                    for a, c in zip(path, path[1:]):
                        m.beam("Stone", (*a, -0.9), (*c, -0.9), 1.6, 1.1)
                    m.box("StoneDark", (0, 11.2, -1.2), (1.3, 2, 1.5), taper=1.25)
                    m.box("Trim", (0, 1.2, -1.02), (0.25, 10, 0.2))
                    for s in (-1, 1):
                        for y in (2, 5.2):
                            m.box("Door", (s * 1.9, y, -1.05), (2.4, 2.4, 0.24), taper=0.93)
                            m.box("Metal", (s * 2.5, y + 2.55, -1.1), (2.4, 0.22, 0.2))
                        m.tube("Brass", [(s * 0.5, 4.4, -1), (s * 0.5, 4.5, -1.4), (s * 0.5, 5.6, -1.4), (s * 0.5, 5.7, -1)], 0.09, 6)
                        lantern(m, s * 5.6 + s * 0.2, 7.2, -0.3)
                    cy, r = 18.6, 2.6
                    m.cyl("StainBlue", (0, cy, 0.1), (0, cy, -0.5), r, seg=24)
                    m.tube("Trim", [(r * math.cos(math.tau * k / 24), cy + r * math.sin(math.tau * k / 24), -0.5) for k in range(24)], 0.4, 8, loop=True)
                    for k in range(8):
                        a = math.tau * k / 8
                        m.beam("Trim", (0.6 * math.cos(a), cy + 0.6 * math.sin(a), -0.55), (r * math.cos(a), cy + r * math.sin(a), -0.55), 0.16)
                        a += math.tau / 16
                        m.cyl(("StainRed", "StainGold")[k % 2], (1.65 * math.cos(a), cy + 1.65 * math.sin(a), -0.4), (1.65 * math.cos(a), cy + 1.65 * math.sin(a), -0.62), 0.42, seg=8)
                    m.cyl("StainGold", (0, cy, -0.4), (0, cy, -0.7), 0.6, seg=12)
                elif side != "back":
                    lancet(m, 0, 11.5, 2.4, 7, "WindowsLitC")
                clock = 29.3
                if side != "back":
                    m.cyl("Sash", (0, clock, 0), (0, clock, -0.5), 1.9, seg=20)
                    m.tube("Metal", [(1.9 * math.cos(math.tau * k / 20), clock + 1.9 * math.sin(math.tau * k / 20), -0.45) for k in range(20)], 0.2, 6, loop=True)
                    m.beam("Metal", (0, clock, -0.6), (0.9, clock + 0.6, -0.6), 0.2, 0.12)
                    m.beam("Metal", (0, clock, -0.72), (-0.35, clock + 1.45, -0.72), 0.14, 0.1)
        # the belfry: corner piers, arched openings with louvers low down, the bell between them
        bw, by = 10.4, 33.45
        for sx in (-1, 1):
            for sz in (-1, 1):
                m.box("Body", (sx * (bw / 2 - 0.9), by, sz * (bw / 2 - 0.9)), (1.8, 9, 1.8))
                m.box("Trim", (sx * (bw / 2 - 0.9), by, sz * (bw / 2 - 0.9)), (2.2, 0.8, 2.2))
        for side, length, frame in faces_round(m, bw, bw):
            with frame:
                span = bw / 2 - 1.8
                curve = arc(0, by + 5.4, span, 0, 180, 10)
                m.prism("Body", [(span, by + 9), (-span, by + 9)][::-1] and [(-span, by + 9), (span, by + 9)] + curve, 0.3, 1.5, "z")
                for a, c in zip(curve, curve[1:]):
                    m.beam("Trim", (*a, 0.2), (*c, 0.2), 0.45, 0.4)
                for k in range(3):
                    m.box("Trim", (0, by + 0.5 + k * 0.85, 0.9), (span * 2, 0.2, 1.1), turn=turn_x(28))
        m.lathe("Brass", (0, by + 3.4, 0), [(2, 0), (1.85, 0.4), (1.3, 1.1), (1.05, 2.3), (0.5, 2.9), (0.1, 3)], 18)
        m.beam("Metal", (-3.4, by + 6.6, 0), (3.4, by + 6.6, 0), 0.5)
        top = by + 9
        ledge(m, "Trim", bw, bw, top, 0.6, 0.6, 1)
        ledge(m, "Trim", bw, bw, top + 0.6, 0.5, 1.4, 1)
        m.box("Trim", (0, top + 0.2, 0), (bw - 1, 0.88, bw - 1))
        # the spire: eight sides, shingled in courses, a flared foot
        rings = [(7.3, 0), (5.6, 1.4), (4.7, 3.4)] + [(4.7 * (1 - k / 11), 3.4 + 17.5 * k / 11) for k in range(1, 11)]
        for (r0, y0), (r1, y1) in zip(rings, rings[1:]):
            y = top + 1.1
            m.loft("Roof", [ring_points(r0 + 0.16, y + y0, 8, start=math.pi / 8), ring_points(r0 + 0.16, y + y0 + 0.3, 8, start=math.pi / 8), ring_points(max(r1, 0.3), y + y1 + 0.02, 8, start=math.pi / 8)])
        tip = top + 1.1 + rings[-1][1]
        m.lathe("Brass", (0, tip, 0), [(0.5, 0), (0.34, 0.7), (0.62, 1.3), (0.34, 1.9), (0.16, 2.3), (0.16, 3)], 10)
        m.box("Brass", (0, tip + 2.9, 0), (0.36, 3.6, 0.36))
        m.box("Brass", (0, tip + 4.7, 0), (2.2, 0.36, 0.34))
        for sx in (-1, 1):
            for sz in (-1, 1):
                m.lathe("Roof", (sx * 5.3, top + 1.1, sz * 5.3), [(0.8, 0), (0.8, 0.5), (0.1, 3.2)], 8)
                m.lathe("Brass", (sx * 5.3, top + 4.2, sz * 5.3), [(0.1, 0), (0.26, 0.3), (0.05, 0.7)], 8)
    # the steps, with stone cheeks and railings
    z = tz - tw / 2
    for i in range(3):
        m.box("StoneDark" if i == 0 else "Stone", (0, 0, z - 1.4 - (2 - i) * 1.1), (11 - i * 0.02, 0.4 * (i + 1), 2.6 + 0.0 * i))
    for s in (-1, 1):
        m.box("Stone", (s * 6.3, 0, z - 2.6), (1.4, 2, 5))
        m.box("StoneDark", (s * 6.3, 2, z - 2.6), (1.8, 0.35, 5.4))
        m.lathe("StoneDark", (s * 6.3, 2.35, z - 4.2), [(0.5, 0), (0.4, 0.4), (0.85, 1), (0.8, 1.4)], 12)
        m.lathe("Leaves", (s * 6.3, 3.6, z - 4.2), [(0.3, 0), (1, 0.4), (0.8, 1.1), (0.2, 1.5)], 9)
        for k in range(5):
            a = math.tau * k / 5
            m.lathe("Flowers", (s * 6.3 + 0.7 * math.cos(a), 4.3, z - 4.2 + 0.7 * math.sin(a)), [(0.1, 0), (0.3, 0.2), (0.05, 0.45)], 6)
    return m


# --- the diner ----------------------------------------------------------------------------------------


def rounded(w, d, r, seg=6):
    """A rounded rectangle's outline (x, z), counting on from the front's left end."""
    pts = []
    for cx, cz, a in ((w / 2 - r, -d / 2 + r, -90), (w / 2 - r, d / 2 - r, 0), (-w / 2 + r, d / 2 - r, 90), (-w / 2 + r, -d / 2 + r, 180)):
        for k in range(seg + 1):
            t = math.radians(a + 90 * k / seg)
            pts.append((cx + r * math.cos(t), cz + r * math.sin(t)))
    return pts


def wall_ring(m, key, w, d, r, y, h, out=0.0, thick=0.6, door=0.0):
    """A band following a rounded rectangle, open for a door of width `door` in the middle of its front."""
    o, i = rounded(w + out * 2, d + out * 2, r + out), rounded(w - thick * 2 + out * 2, d - thick * 2 + out * 2, max(0.2, r - thick + out))
    n = len(o)
    if door:
        fo, fi = o[0][1], i[0][1]
        path = [((door / 2, fo), (door / 2, fi))] + list(zip(o, i)) + [((-door / 2, fo), (-door / 2, fi))]
        for (a, b), (c, e) in zip(path, path[1:]):
            m.prism(key, [a, c, e, b], y, y + h)
    else:
        for k in range(n):
            j = (k + 1) % n
            m.prism(key, [o[k], o[j], i[j], i[k]], y, y + h)


def stool(m, x, z, y):
    m.lathe("Chrome", (x, y, z), [(0.85, 0), (0.75, 0.2), (0.2, 0.4), (0.2, 2)], 12)
    m.lathe("Seat", (x, y + 2, z), [(0.8, 0), (0.95, 0.12), (0.95, 0.42), (0.7, 0.6)], 14)
    m.lathe("Chrome", (x, y + 1.96, z), [(0.98, 0), (0.98, 0.14)], 14)


def diner():
    """Pine Diner: a walk-in streamliner, 48 x 22, ribbed chrome with rounded ends and a sign on its roof."""
    m = Model("PineDiner")
    m.mat("Chrome", rgb(206, 212, 220), "Metal")
    m.mat("Body", rgb(174, 222, 206), "Wall")
    m.mat("Red", rgb(200, 52, 56), "Accent")
    m.mat("Seat", rgb(190, 44, 52), "Vinyl")
    m.mat("Cream", CREAM, "Wall")
    m.mat("Dark", rgb(48, 52, 62), "Frame")
    m.mat("TileLight", rgb(240, 238, 230), "Concrete")
    m.mat("TileDark", rgb(60, 66, 78), "Concrete")
    m.mat("WindowsClear", rgb(150, 196, 214), "Glass")
    m.mat("Wood", rgb(150, 100, 64), "Wall")
    m.mat("Lamp", LAMP, "Headlight")
    m.mat("NeonRed", rgb(255, 96, 90), "Headlight")
    m.mat("Face", rgb(200, 52, 56), "Accent")
    m.mat("Pie", rgb(222, 164, 88), "Accent")
    w, d, r, dr = 48, 22, 6, 6
    f = 0.5  # the floor
    # the floor: a rounded plinth and a checkerboard on it
    m.prism("Dark", rounded(w + 1, d + 1, r + 0.5), 0, 0.3)
    m.prism("TileLight", rounded(w - 1.4, d - 1.4, r - 0.7), 0.3, f)
    for i in range(-9, 10):
        for j in range(-4, 5):
            x, z = i * 2.2, j * 2.2
            if (i + j) % 2 and (abs(x) < w / 2 - r or abs(z) < d / 2 - r):
                m.box("TileDark", (x, f, z), (2.2, 0.04, 2.2))
    # walls: ribbed chrome, a red band, glass right round, then the mint fascia
    wall_ring(m, "Chrome", w, d, r, 0.3, 3.1, 0, 0.7, dr)
    for k in range(5):
        wall_ring(m, "Chrome", w, d, r, 0.55 + k * 0.5, 0.24, 0.16, 0.2, dr)
    wall_ring(m, "Red", w, d, r, 3.05, 0.5, 0.2, 0.3, dr)
    wall_ring(m, "Chrome", w, d, r, 3.4, 0.22, 0.35, 1.3, dr)
    wall_ring(m, "WindowsClear", w, d, r, 3.62, 4.6, -0.2, 0.25, dr)
    wall_ring(m, "Body", w, d, r, 8.2, 2.7, 0, 0.7)
    for y, key in ((8.2, "Chrome"), (9.3, "Red"), (10.5, "Chrome")):
        wall_ring(m, key, w, d, r, y, 0.3, 0.2, 0.3)
    # mullions
    line = rounded(w - 0.4, d - 0.4, r - 0.2, 3)
    marks = [(x, z) for x, z in line]
    for x in (-15.5, -11, -6.8, 6.8, 11, 15.5):
        marks.append((x, -d / 2 + 0.3))
    for x in (-15.5, -10, -5, 0, 5, 10, 15.5):
        marks.append((x, d / 2 - 0.3))
    for s in (-1, 1):
        marks += [(s * (w / 2 - 0.3), 0)]
    for x, z in marks:
        m.box("Chrome", (x, 3.6, z), (0.42, 4.65, 0.62))
    # the entrance: a chrome portal with a red hood and two doors standing open
    z = -d / 2
    for s in (-1, 1):
        m.box("Chrome", (s * (dr / 2 + 0.35), 0.3, z - 0.3), (0.7, 7.95, 1.6))
        m.box("Red", (s * (dr / 2 + 0.35), 0.3, z - 1.2), (0.36, 7.9, 0.2))
        m.box("WindowsClear", (s * (dr / 2 + 0.1), 0.9, z - 2.5), (0.12, 6.4, 2.4))
        for y in (0.5, 3.6, 7.2):
            m.box("Chrome", (s * (dr / 2 + 0.1), y, z - 2.5), (0.28, 0.35, 2.7))
        m.box("Chrome", (s * (dr / 2 + 0.1), 0.5, z - 3.75), (0.28, 7.05, 0.25))
    m.prism("Red", [(-4.6, z + 0.1), (-4.6, z - 2.6)] + [(4.6 * -math.cos(math.pi * k / 10), z - 2.6 - 1.6 * math.sin(math.pi * k / 10)) for k in range(1, 10)] + [(4.6, z - 2.6), (4.6, z + 0.1)], 8.3, 9.0)
    m.prism("Chrome", [(-4.8, z + 0.0), (-4.8, z - 2.6)] + [(4.8 * -math.cos(math.pi * k / 10), z - 2.6 - 1.8 * math.sin(math.pi * k / 10)) for k in range(1, 10)] + [(4.8, z - 2.6), (4.8, z + 0.0)], 9.0, 9.25)
    # the roof: two rounded steps, a neon tube between them
    m.prism("Chrome", rounded(w + 2.4, d + 2.4, r + 1.2), 10.9, 11.3)
    m.prism("Body", rounded(w + 1.6, d + 1.6, r + 0.8), 11.3, 11.9)
    m.tube("NeonRed", [(x, 11.6, zz) for x, zz in rounded(w + 2.1, d + 2.1, r + 1.05)], 0.16, 6, loop=True)
    m.prism("Chrome", rounded(w - 5, d - 5, r - 1), 11.9, 13)
    m.prism("Red", rounded(w - 4.4, d - 4.4, r - 0.8), 13, 13.35)
    # the sign on the roof
    with m.at(move(0, 13.35, -d / 2 + 5)):
        for x in (-10.5, -3.5, 3.5, 10.5):
            m.beam("Dark", (x, 0, 0.9), (x, 5.6, 0.9), 0.35)
            m.beam("Dark", (x, 0, 4.2), (x, 4.4, 1), 0.28)
        m.box("Chrome", (0, 1.05, 0.45), (26.8, 5.9, 0.5))
        m.box("Face", (0, 1.4, 0), (25.8, 5.2, 0.35))
        m.tube("NeonRed", [(-13.1, 1.25, 0), (13.1, 1.25, 0), (13.1, 6.75, 0), (-13.1, 6.75, 0)], 0.15, 6, loop=True)
        for s in (-1, 1):  # a stylized pine on either end
            with m.at(move(s * 16, 0, 0.5)):
                m.box("Wood", (0, 0, 0), (0.8, 1.6, 0.5))
                for k in range(3):
                    y, hw = 1.2 + k * 1.9, 2.5 - k * 0.6
                    m.prism("Body", [(-hw, y), (hw, y), (0, y + 3)], -0.3 - k * 0.05, 0.3 + k * 0.05, "z")
    for x in (-14, 9):
        m.box("Chrome", (x, 13.35, 5), (4.2, 2.2, 3.4))
        m.cyl("Dark", (x, 15.55, 5), (x, 15.8, 5), 1.2, seg=14)
    m.lathe("Chrome", (17, 13.35, 5.5), [(0.7, 0), (0.7, 2.4), (1.1, 2.6), (0.2, 3.4)], 12)
    # inside: the counter, its stools, the back bar
    cz = 2.6
    m.box("Red", (0, f, cz), (28, 2.9, 1.7))
    for k in range(14):
        m.box("Chrome", (-13 + k * 2, f + 0.3, cz - 0.92), (0.2, 2.4, 0.16))
    m.box("Chrome", (0, f + 2.9, cz - 0.2), (28.8, 0.34, 2.9))
    m.box("Cream", (0, f + 3.24, cz - 0.2), (28.4, 0.1, 2.5))
    m.cyl("Chrome", (-13.6, f + 0.6, cz - 1.7), (13.6, f + 0.6, cz - 1.7), 0.13, seg=8)
    for k in range(8):
        stool(m, -12.25 + k * 3.5, cz - 3.1, f)
    bz = d / 2 - 1.8
    m.box("Chrome", (0, f, bz), (26, 3.1, 1.8))
    m.box("Cream", (0, f + 3.1, bz + 0.65), (26, 4.6, 0.4))
    for y in (4.6, 6.3):
        m.box("Wood", (-6.5, f + y, bz + 0.1), (11, 0.2, 1))
        for k in range(8):
            m.lathe(("Cream", "Red", "Body")[k % 3], (-11.2 + k * 1.35, f + y + 0.2, bz + 0.1), [(0.3, 0), (0.36, 0.1), (0.36, 0.7), (0.2, 0.72)], 10)
    m.box("Dark", (6.5, f + 4.2, bz + 0.36), (10.4, 3, 0.2))  # the menu
    for k in range(4):
        for s in (-1, 1):
            m.box("Cream", (6.5 + s * 2.5, f + 4.6 + k * 0.6, bz + 0.22), (3.8 - (k % 2) * 0.8, 0.14, 0.1))
    m.box("Chrome", (4.4, f + 3.1, bz - 0.1), (2.6, 1, 1.2))  # the coffee machine, a grill, pies under glass
    for x in (3.8, 5):
        m.lathe("Dark", (x, f + 4.1, bz - 0.1), [(0.4, 0), (0.45, 0.5), (0.2, 0.7)], 10)
    for x in (-9, 7.5):
        m.lathe("Chrome", (x, f + 3.34, cz - 0.1), [(0.9, 0), (0.25, 0.1), (0.25, 0.5), (0.9, 0.6)], 14)
        m.lathe("Pie", (x, f + 3.94, cz - 0.1), [(0.62, 0), (0.75, 0.26), (0.5, 0.36)], 12)
        m.lathe("WindowsClear", (x, f + 3.95, cz - 0.1), [(0.86, 0), (0.86, 0.5), (0.5, 0.9), (0.1, 1)], 14)
    for x in (-4, 1, 11.5):
        for i, key in enumerate(("Red", "Pie", "Cream")):
            m.lathe(key, (x + i * 0.5, f + 3.34, cz - 0.6), [(0.17, 0), (0.17, 0.6), (0.06, 0.85)], 8)
    # booths at both ends and along the front
    spots = [(s * 19.2, zz, 90) for s in (-1, 1) for zz in (-1.6, 4.6)] + [(s * x, -d / 2 + 3.1, 0) for s in (-1, 1) for x in (8.2, 14.6)]
    for x, zz, a in spots:
        with m.at(move(x, f, zz) @ turn_y(a)):
            for s in (-1, 1):
                m.box("Red", (s * 2.35, 0, 0), (1.2, 0.8, 3.8))
                m.box("Seat", (s * 2.2, 0.8, 0), (1.4, 0.6, 3.8))
                m.box("Seat", (s * 2.9, 0.8, 0), (0.5, 2.9, 3.8), taper=0.95)
                m.box("Chrome", (s * 2.9, 3.68, 0), (0.6, 0.16, 3.85))
            m.lathe("Chrome", (0, 0, 0), [(0.8, 0), (0.2, 0.2), (0.2, 2.2)], 10)
            m.box("Chrome", (0, 2.2, 0), (2.4, 0.16, 3.6))
            m.box("Cream", (0, 2.36, 0), (2.3, 0.1, 3.5))
            m.lathe("Red", (0.4, 2.46, 1.1), [(0.16, 0), (0.16, 0.5), (0.05, 0.7)], 8)
            m.box("Dark", (-0.2, 2.46, 1.2), (0.5, 0.5, 0.3))
    # pendants, and a jukebox by the door
    m.prism("Cream", rounded(w - 1.6, d - 1.6, r - 0.8), 10.55, 10.88)
    for x in (-12, -4, 4, 12):
        m.cyl("Dark", (x, 8.3, cz - 0.6), (x, 10.6, cz - 0.6), 0.06, seg=6)
        m.lathe("Red", (x, 7.5, cz - 0.6), [(1.05, 0), (0.9, 0.35), (0.25, 0.8), (0.12, 1)], 14)
        m.lathe("Lamp", (x, 7.3, cz - 0.6), [(0.1, 0), (0.42, 0.15), (0.42, 0.5)], 10)
    with m.at(move(16.6, f, 8.3)):
        m.prism("Wood", [(-1.4, 0), (1.4, 0)] + arc(0, 3.4, 1.4, 0, 180, 10), -0.8, 0.8, "z")
        m.prism("NeonRed", arc(0, 3.4, 1.15, 0, 180, 10) + arc(0, 3.4, 0.85, 180, 0, 10), -0.95, -0.75, "z")
        m.box("Chrome", (0, 0.6, -0.85), (2, 1.6, 0.2))
        m.box("Lamp", (0, 2.5, -0.84), (1.7, 0.8, 0.2))
    return m


# --- the street's buildings ----------------------------------------------------------------------------


def side_windows(m, length, floors, every, w, h, shutters=None):
    lit = ("Windows", "WindowsLitA", "WindowsLitB", "Windows", "WindowsLitC")
    n = max(1, int((length - 4) // every))
    for j, y in enumerate(floors):
        for i in range(n):
            window(m, (i - (n - 1) / 2) * every, y, w, h, lit[(i * 2 + j * 3) % 5], shutters)


def hardware():
    """A clapboard store, 28 x 54, with a stepped false front and a full porch."""
    m = Model("TownFalseFront")
    mats(m, rgb(206, 182, 140), PINE_ROOF)
    planting(m)
    w, d, h = 28, 50, 23
    with m.at(move(0, 0, 4)):
        stones(m, w + 1, d + 1, 0, 1, 31)
        boarded(m, w, d, 1, h, skip=("front",))
        with m.at(move(0, 0, 1.6)):  # (starts behind the false front)
            roof(m, w, d - 1.4, h, 8, 1.4, 6, "z", gable="Body", battens=False)
        for side, length, frame in faces_round(m, w, d):
            with frame:
                if side == "front":
                    continue
                m.box("Trim", (0, 11.6, -0.25), (length + 0.4, 0.8, 0.65))
                if side == "back":
                    with m.at(move(0, 0, -0.9)):
                        clapboard(m, "Body", 0, 0, h, h + 7.4, taper=lambda y: (w / 2) * (1 - (y - h) / 8) - 0.2)
                    panel_door(m, -7, 1, 4, 7)
                    side_windows(m, length, (14.6,), 8, 3.4, 5)
                else:
                    side_windows(m, length, (4, 14.6), 9, 3.4, 5.2, "Door")
        z = -d / 2
        with m.at(move(0, 0, z)):
            # the shop's front: a recess with the door in it
            clapboard(m, "Body", -w / 2, w / 2, 11.4, h + 4.6)
            m.box("Body", (0, h, 0.6), (w, 4.6, 1.4))
            m.box("Body", (0, h + 4.6, 0.6), (15, 3.4, 1.4))
            clapboard(m, "Body", -7.5, 7.5, h + 4.6, h + 8)
            for x in (-w / 2 + 0.6, w / 2 - 0.6):
                m.box("Trim", (x, 0, -0.4), (1.5, h + 4.6, 1.1))
            for s in (-1, 1):
                bracketed_cornice(m, s * (w / 2 + 0.2) if s < 0 else 7.6, -7.6 if s < 0 else w / 2 + 0.2, h + 3.4, 1.4)
                shop_glass(m, -12.6 if s < 0 else 3.3, -3.3 if s < 0 else 12.6, 3.2, 10.4)
            bracketed_cornice(m, -7.7, 7.7, h + 6.4, 1.9)
            m.prism("Trim", [(-6, h + 9.05), (6, h + 9.05), (0, h + 11.6)], -0.8, 0.6, "z")
            m.cyl("Brass", (0, h + 9.9, -1), (0, h + 9.9, -0.7), 0.7, seg=12)
            panel_door(m, 0, 0.6, 4.6, 7.6, double=True)
            for x, g in ((-9, "WindowsLitA"), (0, "WindowsLitB"), (9, "WindowsLitC")):
                window(m, x, 13.6, 4, 5.4, g, "Door", box=True)
            m.box("Trim", (0, h - 0.9, -0.55), (21.6, 4.1, 0.5))
            m.box("Face", (0, h - 0.6, -0.95), (20.8, 3.5, 0.3))
            for x in (-7, 0, 7):
                m.tube("Metal", [(x, h + 3.2, -0.6), (x, h + 4.2, -1.6), (x, h + 3.9, -2.8)], 0.1, 6)
                m.lathe("Metal", (x, h + 3.1, -2.8), [(0.75, 0), (0.6, 0.3), (0.2, 0.8)], 10)
                m.lathe("Lamp", (x, h + 2.95, -2.8), [(0.3, 0), (0.45, 0.2)], 8)
            # the porch
            pz = -8
            m.box("Plank", (0, 0, pz / 2), (w + 1, 0.5, -pz + 0.6))
            for i in range(14):
                m.box("StoneDark", (-w / 2 + 1 + i * 2, 0.5, pz / 2 - 0.3), (0.12, 0.03, -pz - 0.8))
            for x in (-w / 2 + 0.9, -4.8, 4.8, w / 2 - 0.9):
                m.box("Trim", (x, 0.5, pz + 0.7), (1.3, 1.4, 1.3))
                m.lathe("Trim", (x, 1.9, pz + 0.7), [(0.5, 0), (0.38, 0.5), (0.42, 3), (0.34, 6.4), (0.62, 7)], 10)
                m.box("Trim", (x, 8.9, pz + 0.7), (1.3, 0.6, 1.3))
                for s in (-1, 1):
                    if abs(x + s * 2) < w / 2:
                        m.tube("Trim", [(x + s * 0.3, 7.4, pz + 0.7), (x + s * 0.9, 8.6, pz + 0.7), (x + s * 2.2, 9.4, pz + 0.7)], 0.2, 6)
            m.box("Trim", (0, 9.4, pz + 0.7), (w + 0.6, 0.9, 1))
            for k in range(4):
                t0, t1 = k / 4, (k + 1) / 4 + 0.03
                a, b, e = -0.3 + (pz - 0.5) * t0, -0.3 + (pz - 0.5) * t1, w / 2 + 0.9
                ya, yb = 12.6 - 2.4 * t0, 12.6 - 2.4 * t1
                m.hexa("Roof", [(-e, ya, a), (e, ya, a), (e, yb, b), (-e, yb, b), (-e, ya + 0.3, a), (e, ya + 0.3, a), (e, yb + 0.62, b), (-e, yb + 0.62, b)])
            for s in (-1, 1):
                rail(m, (s * (w / 2 - 0.9), pz + 0.7), (s * 4.8, pz + 0.7), 0.5, False, 2.8)
            # goods
            barrel(m, -11.4, -2.4, 0.5)
            barrel(m, -8.4, -2.2, 0.5, 1.05, 2.7)
            for k in range(4):  # rakes and shovels in the barrel
                m.beam("Plank", (-11.6 + k * 0.3, 2.6, -2.4), (-12.4 + k * 0.7, 7.4, -1.8 - k * 0.3), 0.16)
                m.box("Metal", (-12.4 + k * 0.7, 7.3, -1.8 - k * 0.3), (0.8, 1.1, 0.14))
            m.box("Plank", (9.8, 0.5, -2.4), (5, 1.6, 2.4))
            for k in range(4):
                m.lathe("Flowers" if k % 2 else "Leaves", (8 + k * 1.2, 2.1, -2.4), [(0.3, 0), (0.6, 0.4), (0.4, 1), (0.05, 1.3)], 8)
    chimney(m, 8, 18, 3, 3, 35, 14, 1.01, 20)
    return m


def brick():
    """A two-story brick shop, 28 x 58: a bracketed cornice, a copper-roofed bay and arched windows."""
    m = Model("TownBrickShop")
    mats(m, rgb(176, 92, 74), rgb(80, 78, 88), CREAM, rgb(46, 74, 98))
    planting(m, rgb(246, 200, 96))
    m.mat("Copper", rgb(98, 160, 140), "Metal")
    w, d, h = 28, 56, 27
    with m.at(move(0, 0, 1.5)):
        m.box("Body", (0, 0, 0), (w, h + 2.6, d))
        m.box("Roof", (0, h + 2.61, 0), (w - 2, 0.02, d - 2))
        for side, length, frame in faces_round(m, w, d):
            with frame:
                front = side == "front"
                if not front:
                    m.box("Stone", (0, 0, -0.3), (length + 1.2, 1.8, 0.7))
                    m.box("StoneDark", (0, 1.8, -0.3), (length + 1.2, 0.3, 0.8))
                n = 3 if length < 40 else 5
                bay = (length - 1.6) / n
                for i in range(n + 1):  # piers
                    x = -length / 2 + 0.8 + i * bay
                    if not front or i in (0, n):
                        m.box("Body", (x, 0 if front else 2.1, -0.45), (1.6, h - (0 if front else 2.1), 0.9))
                        m.box("Trim", (x, 12.4, -0.6), (2, 0.6, 1.2))
                m.box("Trim", (0, 12.5, -0.3), (length, 0.45, 0.7))
                for k in range(int(length / 1.3)):  # corbel table
                    m.box("Body", (-length / 2 + 0.8 + k * (length - 1.6) / (int(length / 1.3) - 1), h - 1.7, -0.4), (0.6, 1.2, 0.8))
                m.box("Body", (0, h - 0.5, -0.45), (length + 0.9, 1.1, 0.9))
                if not front:
                    m.box("Trim", (0, h + 2.6, 0.2), (length + 0.6, 0.5, 1.6))
                    for i in range(n):
                        x = -length / 2 + 0.8 + (i + 0.5) * bay
                        lit = ("WindowsLitA", "Windows", "WindowsLitB", "WindowsLitC", "Windows")
                        for y, hh in ((4.6, 5.6), (15.6, 7)):
                            g = lit[(i + int(y)) % 5]
                            m.window(x, y, 4, hh, "Trim", g, 1, arch=y > 10)
                            if y > 10:
                                m.box("Trim", (x, y + hh - 0.1, -0.4), (0.8, 1.2, 0.8), taper=1.25)
        with m.at(move(0, 0, -d / 2)):
            # the shop
            m.box("Stone", (0, 0, -0.1), (w - 3.2, 0.6, 0.5))
            for s in (-1, 1):
                shop_glass(m, -11.8 if s < 0 else 3.4, -3.4 if s < 0 else 11.8, 3, 10.2)
                lantern(m, s * 13.2, 7, -0.9)
            panel_door(m, 0, 0.3, 4.8, 7.6, double=True)
            m.box("Door", (0, 10.3, -0.35), (24.4, 2.2, 0.9))
            m.box("Trim", (0, 10.05, -0.6), (24.8, 0.35, 1.3))
            m.box("Face", (0, 13.4, -0.35), (21, 3, 0.5))
            m.box("Trim", (0, 13.15, -0.2), (21.8, 3.5, 0.6))
            awning(m, 0, 9.5, 24, 4.4, 1.5, -0.6)
            # the bay above
            by, bh = 17.6, 7.4
            plan = [(-5.4, 0.2), (-3.2, -2.6), (3.2, -2.6), (5.4, 0.2)]
            m.prism("Trim", plan, by - 0.9, by)
            m.prism("Trim", [(x * 0.8, zz * 0.75) for x, zz in plan], by - 1.4, by - 0.9)
            m.prism("WindowsLitB", [(x * 0.96, zz * 0.95) for x, zz in plan], by, by + bh)
            for (ax, az), (bx, bz) in zip(plan, plan[1:]):
                for t in (0, 0.5, 1):
                    m.box("Trim", (ax + (bx - ax) * t, by, az + (bz - az) * t), (0.5, bh, 0.5))
                m.beam("Trim", (ax, by + 1.2, az), (bx, by + 1.2, bz), 0.34, 2.4)
                m.beam("Sash", (ax, by + 5.2, az), (bx, by + 5.2, bz), 0.24)
            m.prism("Trim", [(x * 1.08, zz * 1.1) for x, zz in plan], by + bh, by + bh + 0.6)
            m.hexa("Copper", [(-5.9, by + bh + 0.6, 0.2), (-3.5, by + bh + 0.6, -2.9), (3.5, by + bh + 0.6, -2.9), (5.9, by + bh + 0.6, 0.2), (-3.4, by + bh + 2.4, 0.2), (-2.6, by + bh + 2.4, -0.4), (2.6, by + bh + 2.4, -0.4), (3.4, by + bh + 2.4, 0.2)])
            for x, g in ((-9.4, "WindowsLitA"), (9.4, "WindowsLitC")):
                m.window(x, 17.4, 4, 7, "Trim", g, 1, arch=True)
                m.box("Trim", (x, 24.3, -0.4), (0.8, 1.2, 0.8), taper=1.25)
            bracketed_cornice(m, -w / 2 - 0.3, w / 2 + 0.3, h + 0.6, 2.2, 2.6, -0.2)
            m.prism("Trim", [(-7, h + 3.25)] + arc(0, h + 3.25, 5, 180, 0, 10) + [(7, h + 3.25)], -0.9, 0.5, "z")
            m.cyl("Copper", (0, h + 5.4, -1.15), (0, h + 5.4, -0.85), 1.4, seg=16)
        ac_unit(m, -6, h + 2.6, 8)
        ac_unit(m, 5, h + 2.6, 14)
        m.box("Body", (6, h + 2.6, -6), (5.4, 6, 6))
        m.box("Trim", (6, h + 8.6, -6), (6.2, 0.4, 6.8))
        m.box("Door", (6, h + 2.7, -9.05), (3, 5, 0.25))
    return m


def half_timber(m, length, y0, y1, bays, key="Plank", z=0.0):
    """Exposed framing over plaster on a wall facing -Z."""
    m.box(key, (0, y0, z - 0.3), (length + 0.6, 0.9, 0.7))
    m.box(key, (0, y1 - 0.9, z - 0.3), (length + 0.6, 0.9, 0.7))
    for i in range(bays + 1):
        x = -length / 2 + 0.3 + i * (length - 0.6) / bays
        m.box(key, (x, y0 + 0.9, z - 0.25), (0.8, y1 - y0 - 1.8, 0.6))
    bay = (length - 0.6) / bays
    for i in (0, bays - 1):
        x = -length / 2 + 0.3 + (i + 0.5) * bay
        s = 1 if i == 0 else -1
        m.beam(key, (x - s * (bay / 2 - 0.4), y0 + 0.8, z - 0.2), (x - s * (bay / 2 - 2.4), y1 - 0.8, z - 0.2), 0.5, 0.6)


def inn():
    """The inn, 50 x 50: a fieldstone ground floor, two timbered floors, cross gables and balconies."""
    m = Model("TownInn")
    mats(m, rgb(236, 222, 192), PINE_ROOF, CREAM, rgb(140, 60, 48), BEAM)
    planting(m, rgb(224, 84, 96))
    w, d, g, h = 48, 46, 13, 35
    with m.at(move(0, 0, 3)):
        stones(m, w, d, 0, g, 41, 3)
        m.box("Body", (0, g, 0), (w, h - g, d))
        m.box("Plank", (0, g - 0.4, 0), (w + 1.8, 0.9, d + 1.8))
        for side, length, frame in faces_round(m, w, d):
            with frame:
                n = 6 if side in ("front", "back") else 5
                for y0, y1 in ((g + 0.5, 24), (24, h)):
                    half_timber(m, length, y0, y1, n)
                bay = (length - 0.6) / n
                for i in range(n):
                    x = -length / 2 + 0.3 + (i + 0.5) * bay
                    lit = ("WindowsLitA", "Windows", "WindowsLitB", "WindowsLitC")
                    inner = 0 < i < n - 1
                    if inner and not (side == "front" and i in (2, 3)):
                        window(m, x, 16.4, 3.4, 5, lit[i % 4], box=side == "front")
                        window(m, x, 26.6, 3.4, 5, lit[(i + 2) % 4], hood=False)
                    if side != "front" and i % 2:
                        window(m, x, 4, 4, 5, lit[(i + 1) % 4], z=-0.4)
        roof(m, w, d, h, 17, 3, 9)
        for s in (-1, 1):  # the gable ends' framing and attic window
            with m.at(move(s * w / 2, 0, 0) @ turn_y(-90 * s)):
                m.box("Body", (0, h, 0.6), (9, 9, 1.6))
                window(m, 0, h + 3, 4, 4.6, "WindowsLitC", z=-0.25, hood=False)
        # the front gable: a timbered bay over the entrance, standing forward
        z = -d / 2
        bw = 17
        with m.at(move(0, 0, z - 1.6)):
            m.box("Body", (0, g + 0.5, 1.6), (bw, h - g + 1, 3.6))
            with m.at(move(0, 0, -0.2)):
                half_timber(m, bw, g + 0.5, 24, 2)
                half_timber(m, bw, 24, h + 1.5, 2)
                for x in (-4.2, 4.2):
                    window(m, x, 26.6, 3.8, 5.4, "WindowsLitB", box=True)
            with m.at(move(0, 0, 9)):
                roof(m, bw, 21.6, h + 1.5, 12, 2.4, 7, "z", gable="Body", battens=False, ends=(True, False))
            with m.at(move(0, 0, -1.8)):
                half = bw / 2
                for s in (-1, 1):
                    m.beam("Plank", (s * 4.6, h + 1.5, -0.2), (0, h + 8, -0.2), 0.6, 0.7)
                m.box("Plank", (0, h + 1.5, -0.2), (0.7, 11, 0.6))
                m.box("Plank", (0, h + 6.4, -0.26), (half * 0.95, 0.7, 0.5))
        # the balcony over the door on heavy posts, the sign on its front
        with m.at(move(0, 0, z)):
            m.box("Plank", (0, g - 1.1, -5.4), (23, 1, 7.4))
            for x in (-10.6, -4.6, 4.6, 10.6):
                m.box("Stone", (x, 0, -8.2), (2.2, 3, 2.2), taper=0.86)
                m.box("Plank", (x, 3, -8.2), (1.2, g - 4.1, 1.2))
                for s in (-1, 1):
                    if abs(x + s * 2.4) < 11.6:
                        m.beam("Plank", (x, g - 3.6, -8.2), (x + s * 2.4, g - 1.1, -8.2), 0.5, 0.6)
            m.box("Trim", (0, g + 0.2, -9.25), (15.8, 3.7, 0.3))
            m.box("Face", (0, g + 0.45, -9.55), (15, 3.2, 0.3))
            for s in (-1, 1):
                a, b = 8, 11.2
                m.box("Plank", (s * 9.6, g + 2.9, -8.9), (3.6, 0.5, 0.5))
                for k in range(4):
                    m.box("Plank", (s * (a + 0.2 + k * 1), g - 0.1, -8.9), (0.3, 3, 0.3))
                m.box("Plank", (s * 11.2, g + 2.9, -5.4), (0.5, 0.5, 7))
                for k in range(6):
                    m.box("Plank", (s * 11.2, g - 0.1, -8 + k * 1.1), (0.3, 3, 0.3))
                m.box("Trim", (s * 3.4, g + 0.55, -3.7), (0.7, 8.4, 0.5))
                m.box("WindowsLitA", (s * 1.6, g + 0.55, -3.55), (3, 7.6, 0.4))
                m.box("Sash", (s * 1.6, g + 4.2, -3.8), (3, 0.25, 0.2))
            m.box("Trim", (0, g + 8.1, -3.75), (7.8, 0.8, 0.7))
            m.box("Trim", (0, g + 0.55, -3.72), (0.5, 7.6, 0.5))
            # the way in, and the bar's windows either side
            panel_door(m, 0, 0.4, 6, 8.4, -0.45, True)
            for s in (-1, 1):
                lantern(m, s * 5.4, 6.4, -0.4)
                shop_glass(m, 13.6 if s > 0 else -22, 22 if s > 0 else -13.6, 3.6, 10, -0.5, 4, False)
                m.box("Plank", (s * 17.8, 10, -1), (9.6, 0.9, 1.5))
                m.box("Plank", (s * 17.8, 2, -1.5), (8, 1.4, 1.6))
                for k in range(8):
                    m.lathe("Leaves", (s * 17.8 - 3.5 + k, 3.2, -1.5), [(0.2, 0), (0.6, 0.4), (0.4, 1), (0.05, 1.2)], 7)
                    m.lathe("Flowers", (s * 17.8 - 3.3 + k, 4 + (k % 2) * 0.2, -1.8), [(0.1, 0), (0.34, 0.2), (0.05, 0.5)], 6)
            m.box("Stone", (0, 0, -3.6), (22.8, 0.4, 7.2))
        for x in (-16.4, 16.4):  # dormers either side
            timber.dormer(m, x, h + 3.4, z + 2.4, 7.4, 5, 4.4, 10, "WindowsLitA" if x < 0 else "WindowsLitC")
        chimney(m, 14, 9, 5.4, 4.2, 57, 17, 1.01, 40)
        chimney(m, -17, 6, 4, 4, 54, 19, 1.01, 40)
    return m


def turret():
    """The corner block, 50 x 50 and three stories: painted brick, shops below and a round turret with a
    slate witch's hat."""
    m = Model("TownTurret")
    mats(m, rgb(168, 98, 82), SLATE, CREAM, rgb(38, 78, 82))
    planting(m, rgb(240, 180, 90))
    w, d, h = 46, 48, 38
    with m.at(move(0, 0, 2.5)):
        m.box("Body", (0, 0, 0), (w, h + 2, d))
        lit = ("WindowsLitA", "Windows", "WindowsLitB", "WindowsLitC", "Windows")
        for side, length, frame in faces_round(m, w, d):
            with frame:
                front = side == "front"
                if not front:
                    m.box("Stone", (0, 0, -0.3), (length + 1, 2.4, 0.7))
                for y in (13, 25.4):
                    m.box("Trim", (0, y, -0.35), (length + 0.8, 0.8, 0.8))
                    m.box("Trim", (0, y + 0.8, -0.45), (length + 1.2, 0.35, 1.1))
                for s in (-1, 1):  # quoins
                    for k in range(16):
                        if front and k < 5:
                            continue
                        y = 2.6 + k * 2.2
                        if 12 < y < 14.2 or 24.2 < y < 26.6:
                            continue
                        m.box("Trim", (s * (length / 2 - (1.1 if k % 2 else 0.8)), y, -0.2), (2.2 if k % 2 else 1.6, 1.8, 0.6))
                n = 5
                for i in range(n):
                    x = (i - 2) * (length - 6) / n
                    if front and i == 4:
                        continue
                    window(m, x, 16.6, 3.8, 6.4, lit[(i + 1) % 5], box=front)
                    m.window(x, 28.6, 3.8, 6.2, "Trim", lit[(i * 2 + 3) % 5], 1, arch=True)
                    m.box("Trim", (x, 34.7, -0.4), (0.8, 1.1, 0.8), taper=1.25)
                    if not front and i % 2 == 0:
                        window(m, x, 4.6, 4, 5.4, lit[i % 5])
                bracketed_cornice(m, -length / 2, length / 2, h - 0.4, 2.2, 2.6)
        # a mansard: a steep slate band with dormers, flat above
        a, b, y0, y1 = 0.2, 4.4, h + 2.2, h + 11
        for k in range(6):
            t0, t1 = k / 6, (k + 1) / 6
            i0, i1 = a + (b - a) * t0, a + (b - a) * t1
            ya, yb = y0 + (y1 - y0) * t0, y0 + (y1 - y0) * t1
            m.hexa("Roof", [(-w / 2 + i0 - 0.25, ya, -d / 2 + i0 - 0.25), (w / 2 - i0 + 0.25, ya, -d / 2 + i0 - 0.25), (w / 2 - i0 + 0.25, ya, d / 2 - i0 + 0.25), (-w / 2 + i0 - 0.25, ya, d / 2 - i0 + 0.25),
                            (-w / 2 + i1, yb, -d / 2 + i1), (w / 2 - i1, yb, -d / 2 + i1), (w / 2 - i1, yb, d / 2 - i1), (-w / 2 + i1, yb, d / 2 - i1)])
        ledge(m, "Trim", w - 2 * b, d - 2 * b, y1, 0.7, 0.5, 0.8)
        for x in (-12, 0):
            with m.at(move(x, y0 + 0.6, -d / 2 + 0.2)):
                m.box("Body", (0, 0, 2.6), (5, 6, 5))
                window(m, 0, 1, 2.8, 4, "WindowsLitB" if x else "WindowsLitA", hood=False)
                with m.at(move(0, 0, 2.6)):
                    roof(m, 5, 5, 6, 2.6, 0.8, 3, "z", battens=False)
        ac_unit(m, -8, y1, 8)
        chimney(m, -15, 12, 4, 3, y1 + 7, 23, 1.01, 40)
        # the ground floor's shops
        with m.at(move(0, 0, -d / 2)):
            for x0, x1 in ((-22, -13), (-6, 3), (3.6, 11.6)):
                shop_glass(m, x0, x1, 3, 10)
            panel_door(m, -9.5, 0.3, 4.6, 7.6, double=True)
            m.box("Stone", (-4.6, 0, -0.1), (33.4, 0.5, 0.6))
            m.box("Face", (-5, 10.35, -0.75), (24, 2.5, 0.3))
            m.box("Trim", (-5, 10.15, -0.4), (33.6, 2.9, 0.5))
            for x in (-22.4, -12.6, -6.4, 12.1):
                m.box("Trim", (x, 0, -0.4), (1, 10.2, 1.2))
            awning(m, -5, 8.7, 32, 4.4, 1.4, -0.85)
        # the turret on the front right corner
        with m.at(move(w / 2 - 2.6, 0, -d / 2 + 2.6)):
            r = 6.2
            m.lathe("Stone", (0, 0, 0), [(r + 0.7, 0), (r + 0.7, 2), (r + 0.3, 2.4)], 20)
            m.lathe("Body", (0, 2.4, 0), [(r, 0), (r, h + 5)], 20)
            for y in (13, 25.4, h + 0.2):
                m.lathe("Trim", (0, y, 0), [(r + 0.3, 0), (r + 0.5, 0.6), (r + 0.9, 0.9), (r + 0.9, 1.3), (r + 0.1, 1.4)], 20)
            for y, hh in ((3.6, 6.6), (16.4, 6.6), (28.6, 6.6)):
                for k in range(5):
                    a = math.radians(-60 + k * 42 - 5)
                    with m.at(turn_y(math.degrees(a) * -1) @ move(0, 0, -r + 0.12)):
                        g = ("WindowsShop" if y < 10 else lit[(k + int(y)) % 5])
                        m.box(g, (0, y, -0.1), (2.7, hh, 0.5))
                        for s in (-1, 1):
                            m.box("Trim", (s * 1.5, y - 0.1, -0.2), (0.42, hh + 0.2, 0.75))
                        m.box("Trim", (0, y + hh, -0.25), (3.6, 0.7, 0.95))
                        m.box("Trim", (0, y - 0.5, -0.35), (3.8, 0.45, 1.1))
                        m.box("Sash", (0, y + hh * 0.55, -0.4), (2.6, 0.22, 0.2))
            top = h + 7.4
            m.lathe("Trim", (0, top, 0), [(r + 0.2, 0), (r + 0.8, 0.5), (r + 1.3, 0.9), (r + 1.3, 1.4), (r, 1.5)], 20)
            prof = [(r + 1.5, 0), (r - 0.2, 1.9), (r - 1.5, 4.6)] + [((r - 1.5) * (1 - k / 7), 4.6 + 11 * k / 7) for k in range(1, 7)]
            for (r0, a), (r1, b) in zip(prof, prof[1:]):
                m.lathe("Roof", (0, top + 1.45, 0), [(r0 + 0.12, a), (r0 + 0.12, a + 0.26), (max(r1, 0.3), b + 0.02)], 20)
            m.lathe("Brass", (0, top + 1.45 + prof[-1][1], 0), [(0.75, 0), (0.3, 0.9), (0.6, 1.5), (0.3, 2.1), (0.1, 2.5), (0.08, 5)], 10)
            m.prism("Brass", [(0.1, top + 19.2), (2.6, top + 19.7), (0.1, top + 20.2)], -0.08, 0.08, "z")
    return m


def cottage():
    """A little gabled shop, 42 x 28: plaster and timber, an eyebrow of dormers, a bow window."""
    m = Model("TownCottage")
    mats(m, rgb(238, 214, 176), RUST_ROOF, CREAM, rgb(64, 104, 84), BEAM)
    planting(m, rgb(226, 98, 130))
    w, d, h = 40, 24, 12.5
    with m.at(move(0, 0, 1.4)):
        stones(m, w + 0.8, d + 0.8, 0, 2.2, 51)
        m.box("Body", (0, 2.2, 0), (w, h - 2.2, d))
        for side, length, frame in faces_round(m, w, d):
            with frame:
                n = 6 if length > 30 else 3
                if side == "front":
                    m.box("Plank", (0, h - 1, -0.3), (length + 0.6, 1, 0.8))
                    for x in (-length / 2 + 0.3, length / 2 - 0.3):
                        m.box("Plank", (x, 2.2, -0.25), (0.9, h - 3.2, 0.7))
                else:
                    half_timber(m, length, 2.2, h, n)
                    bay = (length - 0.6) / n
                    for i in range(1, n - 1):
                        window(m, -length / 2 + 0.3 + (i + 0.5) * bay, 5, 3.4, 4.4, ("WindowsLitA", "Windows", "WindowsLitC")[i % 3], hood=False)
        roof(m, w, d, h, 13, 2.2, 8, gable="Body", battens=False)
        for s in (-1, 1):
            with m.at(move(s * w / 2, 0, 0) @ turn_y(-90 * s)):
                window(m, 0, h + 3, 3.4, 4, "WindowsLitB", "Door")
                for t in (-1, 1):
                    m.beam("Plank", (t * 9, h + 0.4, -0.2), (t * 2.6, h + 8.6, -0.2), 0.6, 0.7)
        z = -d / 2
        for x, g in ((-13, "WindowsLitA"), (13, "WindowsLitB")):
            timber.dormer(m, x, h + 2, z + 2.2, 6.4, 4.4, 3.8, 8, g)
        # the middle gable over the door carries the name
        with m.at(move(0, 0, z + 3)):
            m.box("Body", (0, h - 0.2, -0.2), (15, 4.4, 8))
            with m.at(move(0, 0, -0.2)):
                roof(m, 15, 8, h + 4.2, 7.6, 1.6, 5, "z", gable="Body", battens=False)
        with m.at(move(0, 0, z - 1.2)):
            m.box("Trim", (0, h + 0.1, -0.15), (13.4, 3.4, 0.4))
            m.box("Face", (0, h + 0.35, -0.5), (12.6, 2.9, 0.3))
            m.cyl("WindowsLitC", (0, h + 7, 0.1), (0, h + 7, -0.3), 1.3, seg=16)
            m.tube("Trim", [(1.4 * math.cos(math.tau * k / 16), h + 7 + 1.4 * math.sin(math.tau * k / 16), -0.25) for k in range(16)], 0.25, 6, loop=True)
        with m.at(move(0, 0, z)):
            panel_door(m, 0, 0.5, 4.6, 7.2, -0.3)
            for s in (-1, 1):
                lantern(m, s * 4.4, 6, -0.3)
                awning(m, s * 12.4, 9.2, 11, 3.6, 1.5, -0.4)
                # a bow window under each awning
                pts = [(s * 12.4 + 4.8 * math.sin(math.radians(a)), 2.4 - 4.8 * math.cos(math.radians(a)) * 0.95) for a in (-62, -37, -12.5, 12.5, 37, 62)]
                m.prism("Door", pts, 0, 2.9)
                m.prism("Trim", [(s * 12.4 + (x - s * 12.4) * 1.08, zz * 1.1 - 0.05) for x, zz in pts], 2.9, 3.25)
                m.prism("WindowsShop", [(s * 12.4 + (x - s * 12.4) * 0.97, zz * 0.97) for x, zz in pts], 3.25, 8.2)
                m.prism("Trim", [(s * 12.4 + (x - s * 12.4) * 1.05, zz * 1.06) for x, zz in pts], 8.2, 8.8)
                for x, zz in pts:
                    m.box("Trim", (x, 3.25, zz), (0.4, 4.95, 0.4))
                for (ax, az), (bx, bz) in zip(pts, pts[1:]):
                    m.beam("Sash", (ax, 6.4, az), (bx, 6.4, bz), 0.2)
            m.box("Stone", (0, 0, -1.7), (7, 0.5, 3.4))
        chimney(m, w / 2 - 6, 5, 3.6, 3.6, 31, 27, 1.01, 20)
    return m


# --- on the sidewalks ----------------------------------------------------------------------------------


def prop(name, *mats_):
    m = Model(name)
    for key, color, surface in mats_:
        m.mat(key, color, surface, 0.04 if key in ("Wood", "Body", "Stone") and name in ("TownBench", "TownMailbox", "ChapelBoard") else 0.0)
    return m


IRON = ("Iron", rgb(44, 62, 58), "Metal")


def bench():
    """A slatted park bench with scrolled iron ends; its back to +Z."""
    m = prop("TownBench", ("Wood", rgb(162, 106, 66), "Wall"), IRON)
    for k in range(4):
        m.box("Wood", (0, 1.55, -0.75 + k * 0.45), (5.6, 0.18, 0.36))
    for k in range(4):
        m.box("Wood", (0, 2.1 + k * 0.45, 0.86 + k * 0.1), (5.6, 0.36, 0.16))
    for s in (-1, 1):
        x = s * 2.4
        m.tube("Iron", [(x, 0, -0.9), (x, 0.7, -0.75), (x, 1.45, -0.9), (x, 1.45, 0.75), (x, 2.4, 0.98), (x, 3.85, 1.3)], 0.13, 8)
        m.tube("Iron", [(x, 0, 1.15), (x, 0.7, 0.8), (x, 1.45, 0.75)], 0.13, 8)
        m.tube("Iron", [(x, 2.6, 1.05), (x, 2.6, -0.5), (x, 2.45, -0.85), (x, 2.1, -0.85), (x, 1.5, -0.7)], 0.12, 8)
        for z in (-0.9, 1.15):
            m.lathe("Iron", (x, 0, z), [(0.28, 0), (0.2, 0.15)], 8)
    m.beam("Iron", (-2.4, 0.7, 0), (2.4, 0.7, 0), 0.12)
    return m


def hydrant():
    m = prop("TownHydrant", ("Body", rgb(206, 58, 50), "Accent"), ("Cap", rgb(236, 226, 206), "Metal"), IRON)
    m.lathe("Iron", (0, 0, 0), [(0.85, 0), (0.85, 0.16)], 14)
    m.lathe("Body", (0, 0.16, 0), [(0.68, 0), (0.68, 0.16), (0.48, 0.24), (0.46, 1.5), (0.64, 1.56), (0.64, 1.74), (0.5, 1.8), (0.44, 2.1), (0.2, 2.3)], 14)
    m.cyl("Cap", (0, 2.44, 0), (0, 2.7, 0), 0.16, seg=5)
    for s in (-1, 1):
        m.cyl("Body", (s * 0.4, 1.35, 0), (s * 0.7, 1.35, 0), 0.27, seg=10)
        m.cyl("Cap", (s * 0.7, 1.35, 0), (s * 0.9, 1.35, 0), 0.31, seg=10)
        m.cyl("Cap", (s * 0.9, 1.35, 0), (s * 1.02, 1.35, 0), 0.1, seg=5)
    m.cyl("Body", (0, 1.2, -0.4), (0, 1.2, -0.72), 0.34, seg=12)
    m.cyl("Cap", (0, 1.2, -0.72), (0, 1.2, -0.94), 0.39, seg=12)
    for k in range(6):
        a = math.tau * k / 6
        m.cyl("Iron", (0.75 * math.cos(a), 0.16, 0.75 * math.sin(a)), (0.75 * math.cos(a), 0.26, 0.75 * math.sin(a)), 0.07, seg=6)
    return m


def mailbox():
    """A round-topped street mailbox on four legs; its slot to -Z."""
    m = prop("TownMailbox", ("Body", rgb(48, 92, 86), "Paint"), ("Trim", BRASS, "Metal"), IRON)
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.box("Iron", (sx * 0.75, 0, sz * 0.7), (0.2, 0.8, 0.2))
    side = [(-0.95, 0.75), (0.95, 0.75)] + arc(0, 2.9, 0.95, 0, 180, 12)
    m.prism("Body", side, -1, 1, "x")
    for s in (-1, 1):
        m.prism("Body", [(z * 1.05, 2.9 + (y - 2.9) * 1.05) for z, y in side], s * 1.0 - 0.07, s * 1.0 + 0.07, "x")
    m.box("Iron", (0, 2.95, -0.92), (1.5, 0.42, 0.2))
    m.box("Trim", (0, 2.75, -1.02), (1.7, 0.16, 0.3))
    m.box("Trim", (0, 1.2, -0.98), (1.2, 1.1, 0.1))
    m.box("Body", (0, 1.28, -1.02), (1.04, 0.94, 0.1))
    return m


def power_pole():
    """A round, weathered power pole 26 tall: braced cross-arms along X, insulators, a transformer. Wires
    hang from x -2.6 and 2.6 at 23.1."""
    m = prop("TownPowerPole", ("Wood", rgb(122, 90, 68), "Wall"), ("Metal", rgb(150, 156, 162), "Metal"), ("Glass", rgb(120, 176, 168), "Accent"), IRON)
    m.cyl("Wood", (0, 0, 0), (0, 26, 0), 0.62, 0.42, 12)
    for y, half in ((22, 3.4), (19.4, 2.4)):
        m.box("Wood", (0, y, -0.55), (half * 2, 0.55, 0.42))
        for s in (-1, 1):
            m.beam("Metal", (s * half * 0.6, y + 0.1, -0.7), (0, y - 1.7, -0.55), 0.12, 0.2)
            for k in ((1,) if half < 3 else (1, 0.45)):
                x = s * (2.6 if (half > 3 and k == 1) else half * 0.86 * k)
                m.lathe("Glass", (x, y + 0.55, -0.55), [(0.1, 0), (0.24, 0.05), (0.14, 0.16), (0.24, 0.28), (0.14, 0.4), (0.18, 0.55)], 8)
    m.cyl("Metal", (1.35, 14.8, 0), (1.35, 17.8, 0), 0.85, seg=14)
    m.lathe("Metal", (1.35, 17.8, 0), [(0.92, 0), (0.92, 0.14), (0.4, 0.4)], 14)
    for y in (15.4, 17):
        m.box("Iron", (0.55, y, 0), (0.9, 0.2, 0.5))
    m.tube("Iron", [(1.35, 18.1, 0), (1.5, 19, -0.2), (1.8, 19.8, -0.5)], 0.06, 6)
    for k in range(9):
        m.cyl("Iron", (-0.75 if k % 2 else 0.75, 7 + k * 1.0, 0), (0, 7 + k * 1.0, 0), 0.06, seg=6)
    m.lathe("Iron", (0, 0, 0), [(0.68, 0), (0.66, 1.4)], 12)
    m.lathe("Iron", (0, 25.95, 0), [(0.5, 0), (0.44, 0.12), (0.05, 0.3)], 12)
    return m


def planter():
    """A half barrel full of flowers."""
    m = prop("TownPlanter", ("Wood", rgb(150, 102, 66), "Wall"), IRON, ("Leaves", rgb(84, 144, 76), "Leaf"), ("Flowers", rgb(228, 92, 104), "Accent"), ("FlowersB", rgb(248, 206, 96), "Accent"))
    n = 12
    for k in range(n):  # staves
        a = math.tau * k / n
        with m.at(turn_y(math.degrees(a))):
            m.hexa("Wood", [(-0.34, 0, -1.22), (0.34, 0, -1.22), (0.3, 0, -0.9), (-0.3, 0, -0.9), (-0.41, 1.9, -1.5), (0.41, 1.9, -1.5), (0.36, 1.9, -1.2), (-0.36, 1.9, -1.2)])
    m.lathe("Iron", (0, 0.35, 0), [(1.34, 0), (1.38, 0.24)], n * 2)
    m.lathe("Iron", (0, 1.35, 0), [(1.5, 0), (1.54, 0.24)], n * 2)
    m.lathe("Leaves", (0, 1.5, 0), [(1.2, 0), (1.3, 0.35), (0.9, 0.9), (0.2, 1.2)], 10)
    for k in range(13):
        a, r = k * 2.4, 0.32 * math.sqrt(k)
        m.lathe("Flowers" if k % 3 else "FlowersB", (r * math.cos(a), 2.75 - r * 0.62, r * math.sin(a)), [(0.12, 0), (0.36, 0.2), (0.3, 0.36), (0.06, 0.42)], 7)
    return m


def litter_bin():
    m = prop("TownBin", ("Wood", rgb(162, 106, 66), "Wall"), IRON)
    m.lathe("Iron", (0, 0, 0), [(1, 0), (1, 0.25), (0.8, 0.3)], 14)
    m.lathe("Iron", (0, 0.3, 0), [(0.78, 0), (0.78, 2.6)], 14)
    for k in range(14):
        with m.at(turn_y(360 * k / 14)):
            m.box("Wood", (0, 0.4, -0.9), (0.3, 2.3, 0.14))
    m.lathe("Iron", (0, 2.75, 0), [(1.02, 0), (1.02, 0.24), (0.7, 0.3)], 14)
    for k in range(4):
        a = math.tau * (k + 0.5) / 4
        m.cyl("Iron", (0.8 * math.cos(a), 3, 0.8 * math.sin(a)), (0.8 * math.cos(a), 3.7, 0.8 * math.sin(a)), 0.08, seg=6)
    m.lathe("Iron", (0, 3.7, 0), [(1.05, 0), (1, 0.16), (0.5, 0.5), (0.1, 0.62)], 14)
    return m


def street_lamp():
    """An old-fashioned twin lantern on a fluted post, 13 tall, its arms along X."""
    m = prop("TownLantern", IRON, ("Lamp", LAMP, "Headlight"), ("Brass", BRASS, "Metal"))
    m.lathe("Iron", (0, 0, 0), [(0.95, 0), (0.95, 0.4), (0.7, 0.7), (0.62, 1.8), (0.42, 2.2)], 12)
    m.lathe("Iron", (0, 2.2, 0), [(0.32, 0), (0.24, 8.6)], 16, flute=0.05)
    m.lathe("Brass", (0, 10.7, 0), [(0.36, 0), (0.36, 0.22)], 12)
    m.lathe("Iron", (0, 10.9, 0), [(0.24, 0), (0.18, 1.5), (0.36, 1.7), (0.1, 2.3)], 12)
    for s in (-1, 1):
        m.tube("Iron", [(0, 10.6, 0), (s * 0.7, 10.3, 0), (s * 1.5, 10.8, 0), (s * 1.9, 11.7, 0), (s * 1.9, 12.3, 0)], 0.12, 8)
        m.tube("Iron", [(0, 11.9, 0), (s * 0.9, 12.3, 0), (s * 1.9, 12.3, 0)], 0.1, 8)
        m.lathe("Lamp", (s * 1.9, 10.3, 0), [(0.28, 0), (0.55, 0.3), (0.62, 1.3), (0.4, 1.4)], 10)
        m.lathe("Iron", (s * 1.9, 11.7, 0), [(0.82, 0), (0.7, 0.14), (0.16, 0.6)], 10)
        m.lathe("Iron", (s * 1.9, 10.05, 0), [(0.08, 0), (0.3, 0.25)], 10)
    return m


def diner_sign():
    """The diner's roadside sign, 21 tall: two poles, a face both ways, an arrow down to the lot."""
    m = prop("DinerRoadSign", ("Pole", rgb(206, 212, 220), "Metal"), ("Body", rgb(174, 222, 206), "Accent"), ("Red", rgb(200, 52, 56), "Accent"), ("Face", rgb(246, 238, 216), "Accent"), ("Lamp", LAMP, "Headlight"), ("NeonRed", rgb(255, 96, 90), "Headlight"), ("Stone", STONE, "Concrete"))
    m.box("Stone", (0, 0, 0), (7, 1.2, 2.8), taper=0.92)
    for x in (-1.6, 1.6):
        m.cyl("Pole", (x, 1.2, 0), (x, 20.6, 0), 0.36, seg=12)
        m.lathe("Red", (x, 20.6, 0), [(0.5, 0), (0.5, 0.4), (0.1, 1)], 12)
    m.prism("Body", [(x, 14.6 + z) for x, z in rounded(12.6, 6.6, 1.6)], -0.7, 0.7, "z")
    m.box("Face", (0, 12.1, 0), (10.8, 5, 1.6))
    for s in (-1, 1):
        m.tube("NeonRed", [(x, 14.6 + z, s * 0.78) for x, z in rounded(11.9, 5.9, 1.3)], 0.13, 6, loop=True)
    # the arrow: over the top and down the side, set with bulbs
    curve = [(-6.6, 18.4)] + [(4.4 + 3.6 * math.sin(math.radians(a)), 15.2 + 3.6 * math.cos(math.radians(a))) for a in range(0, 91, 15)] + [(8, 9.6)]
    for a, b in zip(curve, curve[1:]):
        m.beam("Red", (*a, 0), (*b, 0), 1.0, 1.5)
    m.prism("Red", [(6, 10), (10, 10), (8, 7)], -0.6, 0.6, "z")
    dist = 0
    for a, b in zip(curve, curve[1:]):
        length = math.dist(a, b)
        while dist < length:
            t = dist / length
            for s in (-1, 1):
                m.lathe("Lamp", (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t - 0.18, s * 0.6), [(0.05, 0), (0.22, 0.12), (0.22, 0.26), (0.05, 0.38)], 6)
            dist += 1.25
        dist -= length
    return m


def chapel_board():
    """The chapel's notice board: a shingled little roof over a face to -Z, on stone feet."""
    m = prop("ChapelBoard", ("Wood", rgb(244, 240, 230), "Frame"), ("Roof", SLATE, "Roof"), ("Face", rgb(48, 78, 70), "Accent"), ("Stone", STONE, "Concrete"), ("Leaves", rgb(84, 144, 76), "Leaf"), ("Flowers", rgb(236, 200, 226), "Accent"))
    for s in (-1, 1):
        m.box("Stone", (s * 5, 0, 0), (1.5, 0.9, 1.5), taper=0.85)
        m.box("Wood", (s * 5, 0.9, 0), (0.6, 5.6, 0.6))
    m.box("Wood", (0, 1.9, 0), (10, 4.2, 0.4))
    m.box("Face", (0, 2.2, -0.3), (9, 3.6, 0.2))
    for s in (-1, 1):
        for k in range(3):
            t0, t1 = k / 3, (k + 1) / 3 + 0.04
            m.hexa("Roof", [(-6.3, 7.7 - 1.4 * t0, s * 1.6 * t0), (6.3, 7.7 - 1.4 * t0, s * 1.6 * t0), (6.3, 7.7 - 1.4 * t1, s * 1.6 * t1), (-6.3, 7.7 - 1.4 * t1, s * 1.6 * t1),
                            (-6.3, 7.88 - 1.4 * t0, s * 1.6 * t0), (6.3, 7.88 - 1.4 * t0, s * 1.6 * t0), (6.3, 8 - 1.4 * t1, s * 1.6 * t1), (-6.3, 8 - 1.4 * t1, s * 1.6 * t1)])
        m.prism("Wood", [(-1.2, 6.4), (1.2, 6.4), (0, 7.5)], s * 5 - 0.2, s * 5 + 0.2, "x")
    for k in range(9):
        x = -4 + k
        m.lathe("Leaves", (x, 0, -0.5 + (k % 2) * 0.5), [(0.3, 0), (0.75, 0.4), (0.5, 1), (0.1, 1.3)], 8)
        m.lathe("Flowers", (x + 0.2, 1.05, -0.7 + (k % 2) * 0.5), [(0.1, 0), (0.3, 0.2), (0.05, 0.45)], 6)
    return m


BUILDINGS = [chapel, diner, hardware, brick, inn, turret, cottage]
PROPS = [bench, hydrant, mailbox, power_pole, planter, litter_bin, street_lamp, diner_sign, chapel_board]


def flush_pairs(tris, tree, off):
    """Faces of two colors within 0.012 of one plane, facing the same way and in plain sight: they'd
    flicker. `off` is how far out each part's surface has been moved. Returns {(part, part): where}."""
    found = {}
    for group in tris.values():
        n = group[0][1]
        for i, a in enumerate(group):
            for b in group:
                if a[0] >= b[0] or abs(a[3] + off[a[0]] - b[3] - off[b[0]]) > 0.012 or (a[0], b[0]) in found:
                    continue
                if a[4][0] > b[4][2] or b[4][0] > a[4][2] or a[4][1] > b[4][3] or b[4][1] > a[4][3]:
                    continue
                for one, other in ((a, b), (b, a)):
                    for p, q in one[5]:
                        if intersect_point_tri_2d(q, *other[2]) and tree.ray_cast(p + n * 0.06, n, 1.5)[0] is None:
                            found[(a[0], b[0])] = (round(-p.x, 1), round(p.z, 1), round(p.y, 1))
                            break
                    if (a[0], b[0]) in found:
                        break
    return found


def separate(root):
    """Moves each part's surface out by a hair, a different one for any two that meet flush, so no two
    colors ever share a plane. Prints what it couldn't part."""
    verts, polys, groups = [], [], {}
    for o in root.children:
        base = len(verts)
        verts += [v.co.copy() for v in o.data.vertices]
        o.data.calc_loop_triangles()
        for t in o.data.loop_triangles:
            polys.append([base + i for i in t.vertices])
            if t.area < 0.05 or t.normal.z < -0.9:  # (nobody sees an underside)
                continue
            n = t.normal.copy()
            u = Vector((0, 0, 1)).cross(n)
            u = Vector((1, 0, 0)) if u.length < 0.01 else u.normalized()
            v = n.cross(u)
            c = [o.data.vertices[i].co.copy() for i in t.vertices]
            flat = [Vector((q.dot(u), q.dot(v))) for q in c]
            mid = sum(c, Vector()) / 3
            points = [(q, Vector((q.dot(u), q.dot(v)))) for q in [mid] + [mid * 0.4 + q * 0.6 for q in c]]
            box = (min(q.x for q in flat), min(q.y for q in flat), max(q.x for q in flat), max(q.y for q in flat))
            d = n.dot(c[0])
            entry = (o.name, n, flat, d, box, points)
            for k in {math.floor(d / 0.4), math.floor(d / 0.4 + 0.5) + 0.5}:
                groups.setdefault((round(n.x, 2), round(n.y, 2), round(n.z, 2), k), []).append(entry)
    groups = {k: g for k, g in groups.items() if len({e[0] for e in g}) > 1}
    tree = BVHTree.FromPolygons(verts, polys)
    rng = random.Random(7)
    off = {o.name: 0.0 for o in root.children}
    best = flush_pairs(groups, tree, off)
    start = len(best)
    for _ in range(140):
        if not best:
            break
        name = rng.choice(rng.choice(sorted(best)))
        trial = dict(off, **{name: rng.randrange(0, 9) * 0.0165})
        got = flush_pairs(groups, tree, trial)
        if len(got) <= len(best):
            off, best = trial, got
    print(f"  {root.name}: {start} flush pairs, {len(best)} left")
    for pair, at in best.items():
        print(f"  FLUSH {pair[0]} / {pair[1]} at {at}")
    for o in root.children:
        if off[o.name]:
            bm = bmesh.new()
            bm.from_mesh(o.data)
            bm.normal_update()
            for v, step in [(v, v.normal * min(v.calc_shell_factor(), 3) * off[o.name]) for v in bm.verts]:
                v.co += step
            bm.to_mesh(o.data)
            bm.free()


def main():
    kit.style.reset_scene()
    buildings = [make().finish() for make in BUILDINGS]
    props = [make().finish() for make in PROPS]
    for r in buildings + props:
        separate(r)
    if "preview" in sys.argv:
        out = sys.argv[sys.argv.index("preview") + 1]
        for i, r in enumerate(buildings):
            place(r, i * 200, 0, 0)
        for i, r in enumerate(props):
            place(r, i * 14, 0, 600, 0)
        for i, r in enumerate(buildings):
            tall = 24 if i in (0, 4, 5) else 12
            kit.shoot(out, f"b{i}_{r.name}", (i * 200 - 52, 30, -86), (i * 200, tall, 0), 30, (1100, 900))
        kit.shoot(out, "b1_inside", (200 - 3, 7, -9), (200 + 14, 3.5, 9), 20, (1100, 700))
        kit.shoot(out, "b0_back", (62, 34, 80), (0, 18, 0), 30, (1100, 900))
        kit.shoot(out, "props", (56, 14, 545), (56, 7, 600), 26, (1700, 600))
        kit.shoot(out, "props_near", (20, 6, 582), (20, 2, 600), 26, (1700, 600))
        kit.reset(buildings + props)
    kit.bundle(buildings, "PinehavenBuildings")
    kit.bundle(props, "PinehavenProps")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(kit.style.ART_DIR, "pinehaven.blend"))


if __name__ == "__main__":
    main()
