"""More of Joule Junction: the shells of its hotel, restaurant, nightclub and boutique, and the
furniture inside its buildings (see joule.py, whose helpers and rules this shares).

    blender --background --python art/blender/joule2.py                  # export art/export/bundles/Joule*2.*
    blender --background --python art/blender/joule2.py -- preview <dir> # and render them
"""

import importlib
import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402
import joule  # noqa: E402

importlib.reload(kit)
importlib.reload(joule)
from joule import LAMP, STONE, arc, faces_round, ledge, ring_points, shopfront  # noqa: E402
from kit import DARK, GLASS, GOLD, HEDGE, MARBLE, STEEL, TRUNK, WHITE, WOOD, Model, move, place, rgb, turn_x, turn_y, turn_z  # noqa: E402

WALNUT = rgb(92, 62, 42)
CREAM = rgb(240, 232, 214)


def base_runs(m, key, length, gap, front, h=1.5, out=0.8):
    """The plinth along a wall, open at the door."""
    spans = [(-length / 2 - out, -gap / 2 - 0.8), (gap / 2 + 0.8, length / 2 + out)] if front else [(-length / 2 - out, length / 2 + out)]
    for a, b in spans:
        m.box(key, ((a + b) / 2, 0, -out / 2), (b - a, h, out))


# --- shells ---------------------------------------------------------------------------------------


def hotel():
    """Joule Grand: an 80 x 16 x 52 lobby under five floors of rooms with balconies."""
    m = Model("JouleGrandShell")
    w, h, d, gap = 80, 16, 52, 14
    m.mat("Body", CREAM, "Wall")
    m.mat("Stone", STONE, "Concrete")
    m.mat("Accent", rgb(60, 128, 130), "Metal")
    m.mat("Gold", GOLD, "Metal")
    m.mat("Windows", GLASS, "Glass")
    m.mat("WindowsLitA", GLASS, "Glass")
    m.mat("WindowsLitB", GLASS, "Glass")
    m.mat("Lamp", LAMP, "Headlight")
    shopfront(m, "Gold", w, d, gap, 10, 5)
    for side, length, frame in faces_round(m, w, d):
        with frame:
            front = side == "front"
            base_runs(m, "Stone", length, gap, front)
            if not front:
                n = int(length // 10)
                for i in range(n + 1):
                    m.box("Stone", ((i / n - 0.5) * (length - 2), 1.5, -0.4), (2, 13, 0.8))
                    if i < n:
                        m.window((i / n - 0.5) * (length - 2) + (length - 2) / n / 2, 3.6, 4.6, 9, "Stone", "WindowsLitA" if i % 2 else "Windows", 1, arch=True)
    ledge(m, "Stone", w, d, 14.6, 1.6, 1.4)
    ledge(m, "Gold", w, d, 16.2, 0.4, 1.8, 0.2)
    ledge(m, "Body", w, d, 16.6, 1.4, 1.0, 1)
    # the canopy over the door on four gold columns
    z = -d / 2
    m.box("Accent", (0, 11.2, z - 6), (30, 1.2, 12))
    m.box("Gold", (0, 12.4, z - 6), (31, 0.35, 13))
    m.box("Gold", (0, 10.95, z - 6), (31, 0.25, 13))
    for x in (-13, 13):
        for dz in (-10.5, -4):
            m.lathe("Gold", (x, 0, z + dz), [(0.9, 0), (0.9, 0.5), (0.5, 0.8), (0.42, 10.4), (0.8, 11)], 14)
    for x in (-8, 0, 8):
        m.cyl("Lamp", (x, 10.7, z - 6), (x, 10.95, z - 6), 0.8, seg=12)
    # the rooms: five floors, the middle bay standing forward
    tw, td, floors, fh, y0 = 68, 38, 5, 10.5, 17
    top = y0 + floors * fh
    m.box("Body", (0, y0 - 0.6, 2), (tw, floors * fh + 0.6, td))
    m.box("Body", (0, y0 - 0.6, -17.6), (24, floors * fh + 5, 3))
    for f in range(floors):
        y = y0 + f * fh
        m.box("Stone", (0, y - 0.3, 2), (tw + 1, 0.6, td + 1))
        with m.at(move(0, 0, 2)):
            for side, length, frame in faces_round(m, tw, td):
                with frame:
                    n = 7 if length > 50 else 4
                    for i in range(n):
                        x = ((i + 0.5) / n - 0.5) * (length - 3)
                        if side == "front" and abs(x) < 13:
                            continue
                        lit = ("WindowsLitA", "Windows", "WindowsLitB")[(i * 2 + f * 3) % 3]
                        m.window(x, y + 1.6, 5, 6.4, "Stone", lit, 1, sill=side != "front")
                        if side == "front":  # a balcony with a gold rail
                            m.box("Stone", (x, y + 0.4, -1.7), (7.4, 0.5, 3.2))
                            for k in range(8):
                                m.box("Gold", (x - 3.5 + k, y + 0.9, -3.1), (0.14, 2, 0.14))
                            m.box("Gold", (x, y + 2.9, -3.1), (7.4, 0.22, 0.3))
                            for s in (-1, 1):
                                m.box("Gold", (x + s * 3.6, y + 2.9, -1.6), (0.22, 0.22, 3))
                                m.box("Accent", (x + s * 3.2, y + 1.4, -0.35), (0.9, 7, 0.4))
        with m.at(move(0, 0, -19.1)):  # the middle bay: tall glass
            for k, x in enumerate((-7.5, 0, 7.5)):
                m.box(("WindowsLitB", "WindowsLitA", "Windows")[(f + k) % 3], (x, y + 1, -0.02), (6, 8.6, 0.24))
            for x in (-11.4, -3.75, 3.75, 11.4):
                m.box("Gold", (x, y - 0.4, -0.2), (0.6, fh, 0.6))
            m.box("Accent", (0, y - 0.4, -0.15), (23, 1.2, 0.5))
    with m.at(move(0, 0, 2)):
        ledge(m, "Stone", tw, td, top - 0.5, 1.2, 1.4, 0.4)
        ledge(m, "Body", tw, td, top + 0.7, 2.4, 0.6, 0.8)
        ledge(m, "Gold", tw, td, top + 3.1, 0.35, 0.9, 1.1)
    m.box("Gold", (0, top + 4.4, -17.6), (25, 0.5, 4))
    # a green-roofed pavilion on top
    m.box("Body", (0, top, 4), (34, 7, 20))
    for x in range(-14, 15, 7):
        m.box("WindowsLitA", (x, top + 1.4, -6.05), (4.4, 4.4, 0.3))
    m.box("Stone", (0, top + 7, 4), (37, 0.8, 23))
    m.hexa("Accent", [(-18, top + 7.8, -7), (18, top + 7.8, -7), (18, top + 7.8, 15), (-18, top + 7.8, 15), (-11, top + 14, 0), (11, top + 14, 0), (11, top + 14, 8), (-11, top + 14, 8)])
    for x in (-11, 11):
        m.lathe("Gold", (x, top + 13.8, 4), [(0.8, 0), (0.5, 0.8), (0.9, 1.6), (0.2, 2.6), (0.12, 6)], 12)
    return m


def restaurant():
    """The Filament: 70 x 14 x 46, warm brick, striped awnings and a roof terrace under a pergola."""
    m = Model("FilamentShell")
    w, h, d, gap = 70, 14, 46, 10
    m.mat("Body", rgb(176, 98, 74), "Wall")
    m.mat("Stone", CREAM, "Concrete")
    m.mat("Dark", rgb(48, 64, 60), "Frame")
    m.mat("Awning", rgb(44, 104, 88), "Accent")
    m.mat("Stripe", rgb(246, 238, 220), "Accent")
    m.mat("Wood", rgb(150, 104, 68), "Accent")
    m.mat("Leaves", HEDGE, "Leaf", angle=70)
    m.mat("WindowsLitA", GLASS, "Glass")
    m.mat("Lamp", rgb(255, 214, 140), "Headlight")
    shopfront(m, "Dark", w, d, gap, 10, 4)
    z = -d / 2
    for side, length, frame in faces_round(m, w, d):
        with frame:
            front = side == "front"
            base_runs(m, "Stone", length, gap, front, 1.4)
            if not front:
                for i in range(5):
                    m.window(((i + 0.5) / 5 - 0.5) * (length - 2), 4, 5.4, 7, "Stone", "WindowsLitA", 2)
            for s in (-1, 1):  # quoins up the corners
                for k in range(7):
                    m.box("Stone", (s * (length / 2 - (1.1 if k % 2 else 0.7)), 1.6 + k * 1.85, -0.2), (2.2 if k % 2 else 1.4, 1.5, 0.5))
    # awnings, striped, scalloped at the edge
    for s in (-1, 1):
        for i in range(14):
            x = s * (gap / 2 + 2.2 + i * 1.95)
            key = "Awning" if i % 2 else "Stripe"
            m.slab(key, [(x - 0.975, 10.9, z - 0.3), (x + 0.975, 10.9, z - 0.3), (x + 0.975, 8.8, z - 5), (x - 0.975, 8.8, z - 5)], 0.25)
            m.prism(key, [(x - 0.975, 8.9), (x + 0.975, 8.9)] + arc(x, 8.2, 0.975, 0, -180, 5), z - 5.1, z - 4.9, "z")
    m.box("Wood", (0, 10.6, z - 1.4), (gap + 3, 1, 3))
    for x in (-gap / 2 - 1, gap / 2 + 1):
        m.lathe("Lamp", (x, 7, z - 1.2), [(0.2, 0), (0.6, 0.4), (0.6, 1.5), (0.2, 1.9)], 10)
        m.box("Dark", (x, 8.9, z - 0.8), (0.3, 0.3, 1.2))
    ledge(m, "Stone", w, d, 13.4, 0.9, 1.1)
    ledge(m, "Body", w, d, 14.3, 2.6, 0.6, 0.8)
    ledge(m, "Stone", w, d, 16.9, 0.5, 0.9, 1.1)
    # the terrace: pergola, hanging bulbs, planting, a brick chimney
    for x in (-30, -18, -6, 6, 18, 30):
        for zz in (-18, -2):
            m.box("Wood", (x, 15, zz), (0.9, 9.4, 0.9))
        m.box("Wood", (x, 24.2, -10), (0.7, 1, 20))
    for zz in range(-19, 1, 3):
        m.box("Wood", (0, 25.2, zz), (64, 0.6, 0.5))
    for zz in (-14, -6):
        for k in range(10):
            x = -27 + k * 6
            m.box("Dark", (x, 22.7 - 0.3 * (k % 2), zz), (0.1, 1.6 + 0.3 * (k % 2), 0.1))
            m.lathe("Lamp", (x, 21.9 - 0.3 * (k % 2), zz), [(0.1, 0), (0.5, 0.3), (0.5, 0.6), (0.15, 1)], 8)
    for i in range(16):
        t = 0.45 * (i % 3)
        m.lathe("Leaves", (-31 + i * 4.1, 15.4, -20.6), [(0.3, 0), (1.9, 0.7), (2.2, 1.8 + t), (1.3, 3 + t), (0.1, 3.6 + t)], 9)
    m.box("Body", (24, 15, 14), (7, 14, 6))
    m.box("Stone", (24, 29, 14), (8, 0.8, 7))
    for x in (22.4, 25.6):
        m.cyl("Dark", (x, 29.8, 14), (x, 31.6, 14), 0.9, seg=10)
    m.box("Body", (-20, 15, 12), (20, 8, 14))
    m.box("Stone", (-20, 23, 12), (21.4, 0.7, 15.4))
    return m


def club():
    """Arc Lounge: 76 x 18 x 54, black ribs with light running up and over them."""
    m = Model("ArcLoungeShell")
    w, h, d, gap = 76, 18, 54, 12
    m.mat("Body", rgb(44, 36, 62), "Wall")
    m.mat("Dark", rgb(28, 24, 40), "Frame")
    m.mat("Accent", rgb(110, 84, 160), "Metal")
    m.mat("Lamp", rgb(240, 110, 220), "Headlight")
    m.mat("Glow", rgb(110, 220, 250), "Headlight")
    shopfront(m, "Dark", w, d, gap, 10, 3)
    z = -d / 2
    for side, length, frame in faces_round(m, w, d):
        with frame:
            front = side == "front"
            base_runs(m, "Dark", length, gap, front)
            n = int(length // 7.5)
            for i in range(n + 1):
                x = (i / n - 0.5) * (length - 1.6)
                if front and abs(x) < gap / 2 + 2:
                    continue
                m.prism("Dark", [(0.3, 1.5), (-1.6, 1.5), (-3.4, 14), (-2.2, 19.4), (0.3, 19.4)], x - 0.6, x + 0.6, "x")
                key = "Glow" if i % 2 else "Lamp"
                for a, b in (((-1.72, 1.6), (-3.52, 14)), ((-3.52, 14), (-2.32, 19.4))):
                    m.beam(key, (x, a[1], a[0]), (x, b[1], b[0]), 0.34, 0.2)
                if i < n and not front:  # quilted panels between the ribs
                    bay = (length - 1.6) / n
                    for k in range(5):
                        m.box("Accent" if (k + i) % 2 else "Body", (x + bay / 2, 2 + k * 3.1, -0.3), (bay - 1.6, 2.8, 0.6))
    ledge(m, "Dark", w, d, 17.6, 2.6, 0.8, 0.8)
    ledge(m, "Accent", w, d, 20.2, 0.5, 1.2, 1)
    # the arc over the door: three nested hoops
    for r, dz, key in ((17, 1.4, "Dark"), (14.5, 2.2, "Accent"), (12, 3, "Dark")):
        outer, inner = arc(0, 10.6, r, 0, 180, 24), arc(0, 10.6, r - 1.6, 0, 180, 24)
        for i in range(24):
            m.prism(key, [outer[i], outer[i + 1], inner[i + 1], inner[i]], z - dz, z + 0.6, "z")
    for r, dz, key in ((16.2, 1.6, "Lamp"), (13.7, 2.4, "Glow"), (11.2, 3.2, "Lamp")):
        m.tube(key, [(x, y, z - dz) for x, y in arc(0, 10.6, r, 0, 180, 24)], 0.22, 6)
    m.box("Dark", (0, 10.6, z - 2.6), (34, 0.9, 5.4))
    m.box("Lamp", (0, 10.35, z - 2.6), (30, 0.25, 0.5))
    # a lit drum on the roof
    m.lathe("Dark", (0, 18.8, 6), [(13, 0), (13, 1.2), (12, 1.6)], 24)
    for i in range(24):
        with m.at(move(0, 20.2, 6) @ turn_y(i * 15)):
            m.box("Glow" if i % 2 else "Lamp", (0, 0, -11.6), (1.4, 5.5 + 2.2 * math.sin(i * math.pi / 6), 0.5))
    m.lathe("Body", (0, 20.2, 6), [(11, 0), (11, 6), (7, 7.6)], 24)
    return m


def boutique():
    """Maison Ohm: 64 x 15 x 46, blush and white with arches, a mansard and round dormers."""
    m = Model("MaisonOhmShell")
    w, h, d, gap = 64, 15, 46, 10
    m.mat("Body", rgb(240, 206, 200), "Wall")
    m.mat("Stone", rgb(250, 246, 240), "Concrete")
    m.mat("Gold", GOLD, "Metal")
    m.mat("Roof", rgb(86, 96, 120), "Metal")
    m.mat("Windows", GLASS, "Glass")
    m.mat("WindowsLitA", GLASS, "Glass")
    m.mat("Lamp", LAMP, "Headlight")
    m.mat("Leaves", HEDGE, "Leaf", angle=70)
    shopfront(m, "Gold", w, d, gap, 10, 3)
    z = -d / 2
    for side, length, frame in faces_round(m, w, d):
        with frame:
            front = side == "front"
            base_runs(m, "Stone", length, gap, front)
            xs = [-31, -19, -7.2, 7.2, 19, 31] if front else [(i / 5 - 0.5) * (length - 2) for i in range(6)]
            for x in xs:
                m.box("Stone", (x, 1.5, -0.5), (1.8, 12, 1))
                m.box("Gold", (x, 13.1, -0.6), (2.4, 0.5, 1.4))
            for i, (a, b) in enumerate(zip(xs, xs[1:])):
                mid, r = (a + b) / 2, (b - a) / 2 - 0.9
                if front:  # arched hoods over the glass and the door
                    pts = [(x, 10.4 + (y - 10.4) * 0.5) for x, y in arc(mid, 10.4, r, 0, 180, 12)]
                    for p, q in zip(pts, pts[1:]):
                        m.beam("Stone", (*p, -0.6), (*q, -0.6), 0.5, 1)
                else:
                    m.window(mid, 3.6, min(5, 2 * r), 8.6, "Stone", "WindowsLitA" if i % 2 else "Windows", 1, arch=True)
    ledge(m, "Stone", w, d, 13.8, 1.4, 1.3)
    ledge(m, "Gold", w, d, 15.2, 0.3, 1.6, 0.2)
    # the mansard
    a, b = (w / 2 + 0.8, d / 2 + 0.8), (w / 2 - 4, d / 2 - 4)
    m.hexa("Roof", [(-a[0], 15.5, -a[1]), (a[0], 15.5, -a[1]), (a[0], 15.5, a[1]), (-a[0], 15.5, a[1]), (-b[0], 25, -b[1]), (b[0], 25, -b[1]), (b[0], 25, b[1]), (-b[0], 25, b[1])])
    ledge(m, "Gold", w - 8, d - 8, 24.8, 0.6, 0.6, 1)
    for side, length, frame in faces_round(m, w - 2, d - 2):
        with frame:
            n = 5 if length > 50 else 3
            for i in range(n):
                x = ((i + 0.5) / n - 0.5) * (length - 6)
                m.cyl("Stone", (x, 19.8, 3.4), (x, 19.8, -0.2), 2.5, seg=20)
                m.cyl("Windows" if i % 2 else "WindowsLitA", (x, 19.8, 0), (x, 19.8, -0.35), 1.9, seg=20)
                m.box("Stone", (x, 18, -0.4), (0.25, 3.6, 0.3))
                m.box("Stone", (x, 19.7, -0.4), (3.6, 0.25, 0.3))
    # window boxes and lanterns
    for x in (-25, -13, 13, 25):
        m.box("Stone", (x, 0, z - 1.8), (8, 1.8, 1.8))
        for k in range(4):
            m.lathe("Leaves", (x - 3 + k * 2, 1.7, z - 1.8), [(0.4, 0), (1.1, 0.6), (0.9, 1.5), (0.1, 2)], 8)
    for x in (-7.2, 7.2):
        m.lathe("Lamp", (x, 8, z - 1.7), [(0.2, 0), (0.6, 0.5), (0.5, 1.5), (0.15, 2)], 8)
    return m


# --- furniture -------------------------------------------------------------------------------------


def chandelier():
    """Hangs from the origin: 7 across, 5 down."""
    m = Model("Chandelier")
    m.mat("Gold", GOLD, "Metal")
    m.mat("Lamp", LAMP, "Headlight")
    m.mat("Glass", rgb(214, 238, 244), "Glass")
    m.cyl("Gold", (0, -0.3, 0), (0, 0, 0), 0.8, seg=12)
    m.cyl("Gold", (0, -4.4, 0), (0, 0, 0), 0.12, seg=8)
    for r, y, n in ((3.3, -3.2, 10), (2, -2, 6)):
        m.tube("Gold", ring_points(r, y, 28), 0.12, 6, loop=True)
        for x, yy, z in ring_points(r, y, n):
            m.cyl("Gold", (0, y + 0.5, 0), (x, yy, z), 0.07, seg=6)
            m.lathe("Lamp", (x, yy + 0.1, z), [(0.1, 0), (0.24, 0.2), (0.2, 0.6), (0.05, 0.95)], 8)
            m.lathe("Glass", (x, yy - 1.1, z), [(0.03, 0), (0.2, 0.35), (0.03, 0.9)], 6)
    m.lathe("Glass", (0, -5.2, 0), [(0.05, 0), (0.5, 0.5), (0.7, 1.1), (0.2, 1.6)], 10)
    return m


def reception():
    """A front desk, 22 x 3.8 x 4.4, its front toward -Z."""
    m = Model("ReceptionDesk")
    m.mat("Wood", WALNUT, "Accent", 0.05)
    m.mat("Top", MARBLE, "Concrete", 0.05)
    m.mat("Gold", GOLD, "Metal")
    m.mat("Dark", DARK, "Frame")
    m.mat("Lamp", LAMP, "Headlight")
    m.box("Wood", (0, 0, 0), (22, 3.4, 3.2))
    m.box("Top", (0, 3.4, -0.2), (23, 0.4, 4.4))
    m.box("Gold", (0, 0, -1.65), (22.2, 0.4, 0.3))
    for i in range(11):
        m.box("Gold", (-10 + i * 2, 0.5, -1.65), (0.2, 2.8, 0.2))
    for x in (-6, 6):
        m.box("Dark", (x, 3.8, 0.8), (2.4, 0.15, 1))
        m.box("Dark", (x, 4.1, 0.9), (2.6, 1.7, 0.2), turn_x(-8))
    m.lathe("Gold", (0, 3.8, -1), [(0.5, 0), (0.5, 0.1), (0.35, 0.4), (0.05, 0.55), (0.1, 0.7)], 12)
    for x in (-10, 10):
        m.lathe("Gold", (x, 3.8, 0), [(0.6, 0), (0.15, 0.3), (0.12, 1.8)], 10)
        m.lathe("Lamp", (x, 5.4, 0), [(0.9, 0), (0.5, 1.2), (0.4, 1.2)], 12)
    return m


def armchair():
    """A round-backed chair facing -Z, 4.4 across."""
    m = Model("Armchair")
    m.mat("Cushion", rgb(60, 128, 130), "Accent", 0.15)
    m.mat("Gold", GOLD, "Metal")
    m.box("Cushion", (0, 0.9, 0), (3.2, 1, 3.2))
    n = 12
    outer, inner = arc(0, 0.2, 2.2, -10, 190, n), arc(0, 0.2, 1.6, -10, 190, n)
    for i in range(n):
        tall = 3.5 + 0.9 * math.sin(math.pi * (i + 0.5) / n)
        m.prism("Cushion", [outer[i], outer[i + 1], inner[i + 1], inner[i]], 0.9, tall)
    for x in (-1.3, 1.3):
        for z in (-1.3, 1.3):
            m.cyl("Gold", (x, 0, z), (x, 0.95, z), 0.12, 0.18, 8)
    return m


def sofa():
    """A long sofa facing -Z, 13 x 4.4."""
    m = Model("SofaLong")
    m.mat("Cushion", rgb(170, 70, 84), "Accent", 0.2)
    m.mat("Pillow", rgb(236, 214, 170), "Accent", 0.2)
    m.mat("Gold", GOLD, "Metal")
    m.box("Cushion", (0, 0.6, 0.2), (13, 1.1, 4))
    m.box("Cushion", (0, 0.7, 1.9), (13, 3.2, 1))
    for s in (-1, 1):
        m.box("Cushion", (s * 6.2, 0.6, 0.2), (1, 2.3, 4.2))
        m.box("Pillow", (s * 4.6, 1.9, 0.9), (1.8, 1.7, 0.6), turn_x(14))
        for z in (-1.5, 1.9):
            m.cyl("Gold", (s * 6, 0, z), (s * 6, 0.65, z), 0.15, seg=8)
    for x in (-3.8, 0, 3.8):
        m.box("Cushion", (x, 1.6, -0.1), (3.6, 0.6, 3.3))
    return m


def dining_table():
    """A round table laid for four, 10 across with its chairs."""
    m = Model("DiningTable")
    m.mat("Cloth", rgb(250, 246, 238), "Accent")
    m.mat("Wood", WALNUT, "Accent")
    m.mat("Cushion", rgb(44, 104, 88), "Accent", 0.1)
    m.mat("Gold", GOLD, "Metal")
    m.mat("Glass", rgb(200, 226, 232), "Glass")
    m.mat("Lamp", rgb(255, 206, 130), "Headlight")
    m.lathe("Cloth", (0, 0.5, 0), [(2.7, 0), (2.55, 1.2), (2.5, 2.4), (2.4, 2.5)], 24, flute=0.14)
    m.lathe("Lamp", (0, 3, 0), [(0.16, 0), (0.16, 0.8), (0.02, 1.1)], 8)
    m.lathe("Gold", (0, 2.98, 0), [(0.5, 0), (0.4, 0.2)], 10)
    for k in range(4):
        with m.at(turn_y(k * 90)):
            m.lathe("Gold", (0, 2.98, -1.7), [(0.62, 0), (0.7, 0.08)], 16)
            m.lathe("Cloth", (0, 3.02, -1.7), [(0.5, 0), (0.55, 0.08)], 16)
            m.lathe("Glass", (0.95, 2.98, -1.4), [(0.2, 0), (0.05, 0.1), (0.05, 0.5), (0.22, 0.7), (0.2, 1.1)], 8)
            m.box("Cushion", (0, 1.6, -4), (2, 0.4, 2))
            m.box("Cushion", (0, 2, -4.9), (2, 2.6, 0.35), turn_x(-6))
            for x in (-0.8, 0.8):
                for z in (-4.8, -3.2):
                    m.box("Wood", (x, 0, z), (0.22, 1.65, 0.22))
    return m


def bar():
    """A bar 26 long facing -Z: counter, five stools, and shelves of bottles behind; 12 deep."""
    m = Model("CocktailBar")
    m.mat("Wood", rgb(74, 48, 40), "Accent")
    m.mat("Top", rgb(46, 46, 56), "Concrete")
    m.mat("Gold", GOLD, "Metal")
    m.mat("Cushion", rgb(170, 50, 70), "Accent")
    m.mat("Lamp", LAMP, "Headlight")
    m.mat("BottleA", rgb(60, 140, 100), "Accent")
    m.mat("BottleB", rgb(200, 130, 60), "Accent")
    m.mat("BottleC", rgb(130, 180, 210), "Accent")
    m.box("Wood", (0, 0, -1), (26, 3.8, 2.6))
    m.box("Top", (0, 3.8, -1.2), (27, 0.4, 3.8))
    m.box("Gold", (0, 0.8, -2.8), (26, 0.2, 0.2))
    for i in range(9):
        m.box("Gold", (-12 + i * 3, 0.3, -2.35), (0.25, 3.3, 0.15))
    for i in range(5):
        x = -10 + i * 5
        m.lathe("Gold", (x, 0, -5), [(0.9, 0), (0.9, 0.12), (0.14, 0.25), (0.14, 2.6), (0.6, 2.8)], 12)
        m.lathe("Cushion", (x, 2.75, -5), [(0.9, 0), (1.05, 0.25), (0.9, 0.5)], 14)
    # the back bar
    m.box("Wood", (0, 0, 5.4), (26, 3.4, 2))
    m.box("Wood", (0, 3.4, 6.2), (26, 7, 0.4))
    for x in (-13, -4.4, 4.4, 13):
        m.box("Gold", (x, 0, 5.6), (0.35, 10.6, 2))
    for s in range(3):
        y = 3.5 + s * 2.3
        if s:
            m.box("Wood", (0, y - 0.2, 5.6), (26, 0.2, 1.5))
            m.box("Lamp", (0, y - 0.3, 5), (25, 0.1, 0.15))
        for i in range(24):
            if (i * 7 + s * 5) % 11 == 0:
                continue
            key = ("BottleA", "BottleB", "BottleC")[(i * 5 + s * 2) % 3]
            t = 1.1 + 0.17 * ((i * 3 + s) % 3)
            m.lathe(key, (-12 + i * 1.04, y, 5.4), [(0.26, 0), (0.26, t * 0.6), (0.09, t * 0.75), (0.09, t)], 6)
    m.box("Gold", (0, 10.6, 5.6), (27, 0.4, 2.4))
    return m


def booth():
    """A curved booth round a small table, open toward -Z; 12 across."""
    m = Model("RoundBooth")
    m.mat("Cushion", rgb(110, 60, 130), "Accent", angle=50)
    m.mat("Dark", rgb(30, 28, 40), "Accent")
    m.mat("Gold", GOLD, "Metal")
    m.mat("Lamp", rgb(240, 140, 220), "Headlight")
    n = 16
    for r0, r1, lo, hi, key in ((3.4, 6, 0.4, 1.9, "Cushion"), (5.2, 6, 1.9, 4.4, "Cushion"), (3.5, 5.9, 0, 0.4, "Dark")):
        a, b = arc(0, 0, r1, -20, 200, n), arc(0, 0, r0, -20, 200, n)
        for i in range(n):
            m.prism(key, [a[i], a[i + 1], b[i + 1], b[i]], lo, hi + (0.12 if hi > 4 and i % 2 else 0))
    m.lathe("Gold", (0, 0, 0), [(1.2, 0), (1.1, 0.2), (0.2, 0.4), (0.2, 2.5)], 14)
    m.lathe("Dark", (0, 2.5, 0), [(2.2, 0), (2.2, 0.25)], 20)
    m.lathe("Lamp", (0, 2.75, 0), [(0.3, 0), (0.4, 0.4), (0.2, 0.8)], 10)
    for k in (-1, 1):
        m.lathe("Gold", (k * 1.1, 2.75, 0.5), [(0.15, 0), (0.05, 0.1), (0.05, 0.5), (0.3, 1)], 8)
    return m


def bed():
    """A made-up double bed with side tables, head toward +Z; 13 x 10."""
    m = Model("GrandBed")
    m.mat("Wood", WALNUT, "Accent", 0.05)
    m.mat("Cloth", rgb(248, 244, 236), "Accent", 0.2)
    m.mat("Cushion", rgb(94, 140, 156), "Accent", 0.15)
    m.mat("Gold", GOLD, "Metal")
    m.mat("Lamp", LAMP, "Headlight")
    m.box("Wood", (0, 0.3, 0), (7.4, 0.8, 9.4))
    m.box("Cloth", (0, 1.1, 0), (7, 1.2, 9))
    m.box("Cushion", (0, 1.5, -1.6), (7.3, 1, 6))
    m.box("Cushion", (0, 1.1, 4.9), (8, 4.8, 0.7))
    for i in range(4):
        m.box("Wood", (-3 + i * 2, 1.4, 4.5), (0.12, 4.2, 0.12))
    for s in (-1, 1):
        m.box("Cloth", (s * 1.75, 2.3, 3.4), (2.9, 0.8, 1.8), turn_x(16))
        m.box("Wood", (s * 5.4, 0, 3.8), (2.2, 2, 2))
        m.box("Gold", (s * 5.4, 1.2, 2.76), (0.6, 0.15, 0.1))
        m.lathe("Gold", (s * 5.4, 2, 3.8), [(0.4, 0), (0.1, 0.2), (0.1, 1)], 8)
        m.lathe("Lamp", (s * 5.4, 2.8, 3.8), [(0.75, 0), (0.45, 1), (0.3, 1)], 10)
    return m


def kitchen():
    """A kitchen run 16 long against +Z, facing -Z: units, hob, hood, fridge, and an island; 10 deep."""
    m = Model("KitchenSet")
    m.mat("Body", rgb(236, 232, 224), "Accent")
    m.mat("Top", rgb(60, 62, 72), "Concrete")
    m.mat("Steel", STEEL, "Metal")
    m.mat("Gold", GOLD, "Metal")
    m.mat("Dark", DARK, "Frame")
    m.mat("Wood", WOOD, "Accent")
    m.box("Body", (-1.6, 0.2, 4), (12.4, 2.8, 2))
    m.box("Top", (-1.6, 3, 3.9), (12.6, 0.25, 2.3))
    for i in range(6):
        x = -6.8 + i * 2.07
        m.box("Gold", (x + 0.7, 1.4, 2.95), (0.12, 1, 0.12))
        m.box("Dark", (x - 0.35, 0.3, 2.98), (0.06, 2.6, 0.04))
    for i in (0, 1, 4, 5):
        m.box("Body", (-6.45 + i * 2.07, 6.2, 4.5), (1.98, 3, 1.1))
        m.box("Gold", (-5.8 + i * 2.07, 6.4, 3.9), (0.12, 0.8, 0.12))
    for x in (-2.55, -0.75):
        for z in (3.4, 4.4):
            m.cyl("Dark", (x, 3.25, z), (x, 3.34, z), 0.38, seg=12)
    m.hexa("Steel", [(-3.7, 6.2, 3), (0.4, 6.2, 3), (0.4, 6.2, 5), (-3.7, 6.2, 5), (-2.4, 7.4, 4), (-0.9, 7.4, 4), (-0.9, 7.4, 5), (-2.4, 7.4, 5)])
    m.box("Steel", (-1.65, 7.4, 4.5), (1.5, 2.4, 1))
    m.box("Steel", (6.4, 0.2, 3.9), (3.2, 7.4, 2.4))
    m.box("Dark", (6.4, 4.2, 2.68), (3.1, 0.08, 0.06))
    for y in (2.4, 4.8):
        m.box("Gold", (5.2, y, 2.6), (0.15, 1.5, 0.15))
    m.box("Body", (-0.6, 0, -2.2), (9, 2.9, 3))
    m.box("Top", (-0.6, 2.9, -2.4), (10, 0.3, 4))
    for x in (-3.6, -0.6, 2.4):
        m.lathe("Gold", (x, 0, -5.4), [(0.7, 0), (0.1, 0.2), (0.1, 2.1), (0.5, 2.2)], 10)
        m.lathe("Wood", (x, 2.2, -5.4), [(0.8, 0), (0.85, 0.2), (0.7, 0.35)], 12)
    m.lathe("Wood", (1.6, 3.2, -2.2), [(0.4, 0), (1, 0.5), (0.95, 0.6)], 14)
    for a, b in ((0.3, 0), (-0.3, 0.2), (0, -0.35)):
        m.lathe("Gold", (1.6 + a, 3.5, -2.2 + b), [(0.1, 0), (0.33, 0.2), (0.3, 0.45), (0.08, 0.6)], 8)
    return m


def bookshelf():
    """8 x 9 x 1.6 of books and vases, its back toward +Z."""
    m = Model("Bookshelf")
    m.mat("Wood", WALNUT, "Accent")
    m.mat("BookA", rgb(160, 60, 60), "Accent")
    m.mat("BookB", rgb(60, 100, 130), "Accent")
    m.mat("BookC", rgb(220, 190, 130), "Accent")
    m.mat("Gold", GOLD, "Metal")
    m.box("Wood", (0, 0, 0.7), (8, 9, 0.2))
    for x in (-4, 0, 4):
        m.box("Wood", (x, 0, 0), (0.3, 9, 1.6))
    for i in range(5):
        m.box("Wood", (0, i * 2.18, 0), (8, 0.24, 1.6))
    for row in range(4):
        for side in (-1, 1):
            x = side * 2 - 1.7
            if (row + side) % 3 == 0:
                m.lathe("Gold", (side * 2, row * 2.18 + 0.24, 0), [(0.3, 0), (0.6, 0.5), (0.25, 1.1), (0.35, 1.4)], 12)
                continue
            k = 0
            while x < side * 2 + 1.6:
                t = 0.24 + 0.08 * ((k * 5 + row) % 3)
                m.box(("BookA", "BookB", "BookC")[(k * 2 + row) % 3], (x, row * 2.18 + 0.24, 0), (t, 1.3 + 0.12 * ((k * 7 + row) % 4), 1.1))
                x += t + 0.02
                k += 1
    return m


def piano():
    """A grand piano, its keys toward -Z, with a bench; 7 x 12."""
    m = Model("GrandPiano")
    m.mat("Dark", rgb(26, 26, 32), "Frame", 0.04)
    m.mat("White", WHITE, "Accent")
    m.mat("Gold", GOLD, "Metal")
    plan = [(-3.2, -2), (3.2, -2), (3.2, 1), (2.6, 2.4), (1, 3.2), (0.4, 5), (-0.8, 6.2), (-2.4, 6.2), (-3.2, 5.2)]
    m.prism("Dark", plan, 2.2, 3.6)
    with m.at(move(-3.2, 3.7, 0) @ turn_z(32) @ move(3.2, -3.7, 0)):
        m.prism("Dark", plan, 3.7, 3.85)
    m.beam("Dark", (2, 3.6, 0.6), (1.2, 6.2, 0.6), 0.12)
    m.box("Dark", (0, 2, -2.8), (6.4, 0.8, 1.7))
    m.box("White", (0, 2.8, -3), (5.8, 0.12, 1.1))
    for i in range(24):
        if i % 7 not in (2, 6):
            m.box("Dark", (-2.7 + i * 0.235, 2.92, -2.75), (0.12, 0.1, 0.6))
    m.box("Dark", (0, 3.6, -1.6), (3.4, 1.3, 0.12), turn_x(14))
    for x, z in ((-2.7, -2), (2.7, -2), (-1.6, 5)):
        m.lathe("Dark", (x, 0.2, z), [(0.2, 0), (0.28, 0.4), (0.4, 2)], 10)
        m.lathe("Gold", (x, 0, z), [(0.22, 0), (0.22, 0.25)], 10)
    m.box("Dark", (0, 1.5, -5.4), (3.4, 0.5, 1.5))
    for x in (-1.4, 1.4):
        m.box("Dark", (x, 0, -5.4), (0.25, 1.5, 1.2))
    return m


def mannequin():
    """A dressed shop dummy on a disc, 6.6 tall."""
    m = Model("Mannequin")
    m.mat("Body", rgb(246, 240, 232), "Accent", angle=80)
    m.mat("Cloth", rgb(150, 60, 90), "Accent", angle=80)
    m.mat("Gold", GOLD, "Metal")
    m.lathe("Gold", (0, 0, 0), [(1.2, 0), (1.2, 0.15), (0.1, 0.25), (0.1, 1.8)], 20)
    m.lathe("Cloth", (0, 1.1, 0), [(1.25, 0), (0.85, 1.2), (0.46, 2.3), (0.62, 3.1), (0.66, 3.6), (0.3, 4)], 18, flute=0.06)
    m.lathe("Body", (0, 5, 0), [(0.3, 0), (0.18, 0.2), (0.18, 0.5), (0.36, 0.8), (0.4, 1.15), (0.2, 1.5)], 14)
    for s in (-1, 1):
        m.cyl("Body", (s * 0.62, 4.7, 0), (s * 0.95, 3.4, -0.1), 0.17, 0.13, 8)
        m.cyl("Body", (s * 0.95, 3.4, -0.1), (s * 0.8, 2.5, -0.55), 0.13, 0.1, 8)
    m.tube("Gold", ring_points(0.33, 4.95, 14), 0.06, 6, loop=True)
    return m


def clothes_rack():
    """A gold rail of clothes, 8 long along x."""
    m = Model("ClothesRack")
    m.mat("Gold", GOLD, "Metal")
    m.mat("ClothA", rgb(60, 90, 130), "Accent")
    m.mat("ClothB", rgb(226, 206, 180), "Accent")
    m.mat("ClothC", rgb(160, 60, 74), "Accent")
    for s in (-1, 1):
        m.cyl("Gold", (s * 3.9, 0.2, 0), (s * 3.9, 5.4, 0), 0.12, seg=8)
        m.box("Gold", (s * 3.9, 0, 0), (0.3, 0.25, 2.4))
    m.cyl("Gold", (-4.1, 5.4, 0), (4.1, 5.4, 0), 0.12, seg=8)
    for i in range(14):
        x, low = -3.4 + i * 0.52, 2.4 - 0.5 * ((i * 5) % 3)
        ring = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
        m.hexa(("ClothA", "ClothB", "ClothC")[(i // 2 + i) % 3], [(x + a * 0.14, low, b) for a, b in ring] + [(x + a * 0.1, 4.9, b * 0.7) for a, b in ring])
        m.beam("Gold", (x, 4.9, 0), (x, 5.4, 0), 0.06)
    return m


def dj_booth():
    """Decks on a lit desk facing -Z between two speaker stacks; 22 x 4."""
    m = Model("DjBooth")
    m.mat("Dark", rgb(30, 28, 40), "Frame", 0.05)
    m.mat("Steel", STEEL, "Metal")
    m.mat("Lamp", rgb(240, 110, 220), "Headlight")
    m.mat("Glow", rgb(110, 220, 250), "Headlight")
    m.box("Dark", (0, 0, 0), (10, 3.8, 3.4))
    for i in range(9):
        m.box("Glow" if i % 2 else "Lamp", (-4 + i, 0.7, -1.75), (0.6, 1.04 + 1.43 * abs(math.sin(i * 1.3)), 0.12))
    for x in (-2.8, 2.8):
        m.lathe("Steel", (x, 3.8, 0), [(1.2, 0), (1.2, 0.2)], 24)
        m.lathe("Dark", (x, 4, 0), [(1.1, 0), (1.1, 0.08)], 24)
        m.beam("Steel", (x + 1.3, 4.2, 0.9), (x + 0.4, 4.15, -0.3), 0.1)
    m.box("Steel", (0, 3.8, 0), (1.8, 0.3, 2))
    for k in range(5):
        m.box("Glow", (-0.6 + k * 0.3, 4.1, -0.3 + 0.2 * (k % 2)), (0.12, 0.06, 0.9))
    for s in (-1, 1):
        for y, h, r in ((0, 4.6, 1.55), (4.7, 3.4, 1.15)):
            c = y + h * 0.5
            m.box("Dark", (s * 8.6, y, 0), (4, h, 3.4))
            m.cyl("Steel", (s * 8.6, c, -1.65), (s * 8.6, c, -1.85), r, seg=24)
            m.cyl("Dark", (s * 8.6, c, -1.7), (s * 8.6, c, -1.95), r * 0.84, r * 0.4, 24)
            m.cyl("Lamp", (s * 8.6, c, -1.9), (s * 8.6, c, -2), r * 0.3, seg=14)
    return m


def roulette():
    """A roulette table, 13 x 6, its wheel at -X."""
    m = Model("RouletteTable")
    m.mat("Felt", rgb(34, 110, 78), "Accent")
    m.mat("Wood", rgb(96, 44, 34), "Accent", 0.06)
    m.mat("Gold", GOLD, "Metal")
    m.mat("Red", rgb(190, 44, 48), "Accent")
    m.mat("Dark", rgb(28, 28, 34), "Accent")
    m.box("Wood", (0, 2.5, 0), (13, 0.7, 6))
    m.box("Felt", (1.8, 3.15, 0), (8.6, 0.12, 5))
    for x in (-5, 5):
        m.lathe("Wood", (x, 0, 0), [(1.5, 0), (1.4, 0.3), (0.6, 0.6), (0.7, 1.6), (1.3, 2.6)], 14)
    m.lathe("Wood", (-4.4, 3.1, 0), [(2.2, 0), (2.3, 0.4), (2, 0.5)], 28)
    wedge = [(-0.24, -1.9), (0.24, -1.9), (0.13, -1), (-0.13, -1)]
    for i in range(24):
        with m.at(move(-4.4, 3.62, 0) @ turn_y(i * 15)):
            m.prism("Red" if i % 2 else "Dark", wedge, 0, 0.08)
    m.lathe("Gold", (-4.4, 3.6, 0), [(0.9, 0), (0.5, 0.2), (0.15, 0.5), (0.25, 0.8), (0.05, 1)], 14)
    for i in range(10):
        for k in range(3):
            m.box("Red" if (i + k) % 2 else "Dark", (-1.2 + i * 0.68, 3.27, -1.3 + k * 1.2), (0.58, 0.03, 1.05))
    for i, key in enumerate(("Red", "Gold", "Dark", "Gold")):
        m.cyl(key, (0.4 + i * 1.5, 3.28, 2), (0.4 + i * 1.5, 3.6 + 0.2 * (i % 2), 2), 0.28, seg=12)
    return m


def pot_plant():
    """A leafy plant in a tall pot, 7 high."""
    m = Model("PottedPlant")
    m.mat("Stone", rgb(240, 236, 228), "Concrete", angle=60)
    m.mat("Soil", TRUNK, "Accent")
    m.mat("Leaves", rgb(70, 134, 78), "Leaf", angle=70)
    m.lathe("Stone", (0, 0, 0), [(0.8, 0), (1.2, 1.4), (1.3, 2.4), (1.12, 2.4)], 18)
    m.lathe("Soil", (0, 2.1, 0), [(1.1, 0), (1.1, 0.15)], 14)
    for k in range(11):
        a, out = k * 2.4, 1 + 0.3 * ((k * 3) % 4)
        top = 6.9 - 0.36 * k + 0.5 * (k % 2)
        c, s = math.cos(a), math.sin(a)
        mid = (c * out * 0.5, 2.2 + (top - 2.2) * 0.65, s * out * 0.5)
        tip = (c * out * 1.7, top - 0.5, s * out * 1.7)
        left = (mid[0] - s * 0.55, mid[1], mid[2] + c * 0.55)
        right = (mid[0] + s * 0.55, mid[1], mid[2] - c * 0.55)
        pts = [(c * 0.2, 2.2, s * 0.2), left, tip, right, (mid[0], mid[1] + 0.25, mid[2])]
        m.add("Leaves", pts, [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (0, 3, 2, 1)])
    return m


def vase_stand():
    """A tall vase of flowers on a marble stand, 8 high."""
    m = Model("VaseStand")
    m.mat("Stone", MARBLE, "Concrete", 0.05)
    m.mat("Body", rgb(50, 88, 140), "Metal", angle=70)
    m.mat("Flowers", rgb(236, 130, 150), "Accent", angle=70)
    m.mat("Leaves", HEDGE, "Leaf")
    m.box("Stone", (0, 0, 0), (2.2, 0.4, 2.2))
    m.box("Stone", (0, 0.4, 0), (1.7, 2.8, 1.7))
    m.box("Stone", (0, 3.2, 0), (2.2, 0.35, 2.2))
    m.lathe("Body", (0, 3.55, 0), [(0.4, 0), (0.85, 0.7), (0.8, 1.3), (0.35, 1.9), (0.5, 2.2)], 18)
    for k in range(9):
        a, r = k * 2.4, 0.2 + 0.1 * k
        x, z, y = r * math.cos(a), r * math.sin(a), 7.6 - 0.15 * k
        m.beam("Leaves", (0, 5.6, 0), (x, y, z), 0.08)
        m.lathe("Flowers", (x, y - 0.1, z), [(0.1, 0), (0.42, 0.25), (0.3, 0.6), (0.05, 0.7)], 8)
    return m


def luggage_cart():
    """A hotel luggage cart with cases, 5 x 7 x 3."""
    m = Model("LuggageCart")
    m.mat("Gold", GOLD, "Metal")
    m.mat("Red", rgb(150, 40, 56), "Accent")
    m.mat("CaseA", rgb(120, 78, 52), "Accent", 0.1)
    m.mat("CaseB", rgb(60, 90, 120), "Accent", 0.1)
    m.mat("Tire", rgb(40, 40, 46), "Accent")
    m.box("Red", (0, 0.8, 0), (5, 0.25, 2.8))
    m.box("Gold", (0, 0.7, 0), (5.2, 0.15, 3))
    for x in (-2.3, 2.3):
        for z in (-1.2, 1.2):
            m.wheel((x * 0.9, 0.4, z * 0.9), 0.4, 0.2, "Gold")
            m.cyl("Gold", (x, 0.9, z), (x, 5.2, z), 0.1, seg=8)
        m.tube("Gold", [(x, 5.2 + 0.9 * math.sin(math.pi * i / 8), -1.2 * math.cos(math.pi * i / 8)) for i in range(9)], 0.1, 8)
    m.cyl("Gold", (-2.3, 6.1, 0), (2.3, 6.1, 0), 0.1, seg=8)
    m.box("CaseA", (-0.9, 1.05, 0), (2.4, 1.6, 1.8))
    m.box("CaseB", (-0.8, 2.65, 0), (2, 1.1, 1.5))
    m.box("CaseB", (1.4, 1.05, 0), (1.1, 2.6, 1.8))
    m.box("Gold", (-0.9, 1.8, -0.95), (0.6, 0.15, 0.1))
    return m


SHELLS = [hotel, restaurant, club, boutique]
PROPS = [
    chandelier, reception, armchair, sofa, dining_table, bar, booth, bed, kitchen, bookshelf, piano, mannequin, clothes_rack, dj_booth, roulette,
    pot_plant, vase_stand, luggage_cart,
]


def main():
    kit.style.reset_scene()
    shells = [make().finish() for make in SHELLS]
    props = [make().finish() for make in PROPS]
    if "preview" in sys.argv:
        out = sys.argv[sys.argv.index("preview") + 1]
        for i, r in enumerate(shells):
            place(r, i * 160, 0, 0)
        for i, r in enumerate(props):
            place(r, (i % 9) * 20, 6 if r.name == "Chandelier" else 0, 600 + (i // 9) * 60, 20)
        for i, r in enumerate(shells):
            kit.shoot(out, f"s{i}_{r.name}", (i * 160 - 66, 44, -104), (i * 160, 26 if i == 0 else 12, 0), 28, (1200, 800))
        for row in range(2):
            for half in range(2):
                x = 30 + half * 90
                kit.shoot(out, f"q{row}{half}", (x + 8, 20, 556 + row * 60), (x + 8, 3, 600 + row * 60), 18, (1700, 700))
        kit.reset(shells + props)
    kit.bundle(shells, "JouleShells2")
    kit.bundle(props, "JouleProps2")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(kit.style.ART_DIR, "joule2.blend"))


if __name__ == "__main__":
    main()
