"""Joule Junction: the shells of its walk-in halls, its villas, and what stands round them.

The halls keep their plain Parts (floor, walls, glass, ceiling; JouleJunction.luau `hall`), so the
rooms, doorways and robberies are unchanged. A shell here is everything outside those walls: it
starts at the wall's outer face and leaves the door gap and the shop glass open. Its origin is the
middle of the hall's floor; a villa's is the middle of its block.

    blender --background --python art/blender/joule.py                  # export art/export/bundles/Joule*.*
    blender --background --python art/blender/joule.py -- preview <dir> # and render them
"""

import importlib
import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402

importlib.reload(kit)
from kit import DARK, GLASS, GOLD, HEDGE, MARBLE, NAVY, STEEL, TRUNK, WHITE, WOOD, Model, mix, move, place, rgb, turn_x, turn_y, turn_z  # noqa: E402

LAMP = rgb(255, 232, 180)
STONE = rgb(214, 206, 188)


def ring_points(r, y, n, cx=0.0, cz=0.0, start=0.0):
    return [(cx + r * math.cos(start + math.tau * i / n), y, cz + r * math.sin(start + math.tau * i / n)) for i in range(n)]


def arc(cx, cy, r, a0, a1, n):
    """Points on a circle, degrees, for prism outlines."""
    return [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)), cy + r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]


def faces_round(m, w, d):
    """Frames looking out from a w x d box: yields (side, length, frame) with the wall at z 0."""
    yield "front", w, m.at(move(0, 0, -d / 2))
    yield "back", w, m.at(move(0, 0, d / 2) @ turn_y(180))
    yield "right", d, m.at(move(w / 2, 0, 0) @ turn_y(-90))
    yield "left", d, m.at(move(-w / 2, 0, 0) @ turn_y(90))


def ledge(m, key, w, d, y, h, out, inset=0.0):
    """A band round a w x d box: `out` beyond the wall, `inset` back into it. Four mitered strips."""
    a, b = (w / 2 + out, d / 2 + out), (w / 2 - inset, d / 2 - inset)
    ca = [(-a[0], -a[1]), (a[0], -a[1]), (a[0], a[1]), (-a[0], a[1])]
    cb = [(-b[0], -b[1]), (b[0], -b[1]), (b[0], b[1]), (-b[0], b[1])]
    for i in range(4):
        j = (i + 1) % 4
        m.prism(key, [ca[i], ca[j], cb[j], cb[i]], y, y + h)


def shopfront(m, key, w, d, gap, top, panes):
    """Mullions and a transom over the hall's own glass, and a frame round the doorway."""
    z = -d / 2 - 0.2
    run = (w - gap) / 2 - 3
    for s in (-1, 1):
        x0 = s * (gap / 2 + 0.5)
        for i in range(panes + 1):
            m.box(key, (x0 + s * run * i / panes, 1.5, z), (0.35, top - 1.5, 0.5))
        for y, h in ((1.5, 0.35), (top * 0.74, 0.25), (top - 0.35, 0.35)):
            m.box(key, (x0 + s * run / 2, y, z), (run, h, 0.46))
        m.box(key, (s * (gap / 2 + 0.3), 0, z), (0.7, top + 0.4, 0.8))
    m.box(key, (0, top, z), (gap + 1.4, 0.6, 0.8))


def jeweler():
    """Joule Jewelers: 76 x 15 x 56, navy and gold art deco."""
    m = Model("JouleJeweler")
    w, h, d, gap = 76, 15, 56, 12
    m.mat("Body", NAVY, "Wall")
    m.mat("Light", rgb(62, 80, 124), "Wall")
    m.mat("Gold", GOLD, "Metal")
    m.mat("Stone", rgb(44, 48, 60), "Concrete")
    m.mat("Skylight", rgb(130, 206, 226), "Glass")
    m.mat("Lamp", LAMP, "Headlight")
    shopfront(m, "Gold", w, d, gap, 10, 4)
    for side, length, frame in faces_round(m, w, d):
        with frame:
            front = side == "front"
            spans = [(-length / 2 - 0.8, -gap / 2 - 0.8), (gap / 2 + 0.8, length / 2 + 0.8)] if front else [(-length / 2 - 0.8, length / 2 + 0.8)]
            for a, b in spans:
                m.box("Stone", ((a + b) / 2, 0, -0.4), (b - a, 1.5, 0.8))
                m.box("Gold", ((a + b) / 2, 1.4, -0.45), (b - a, 0.2, 0.9))
            at = [-length / 2 + 1, -22.5, -gap / 2 - 1.9, gap / 2 + 1.9, 22.5, length / 2 - 1] if front else [(-0.5 + i / 5) * (length - 2) for i in range(6)]
            for x in at:  # fluted pilasters with a gold cap
                m.box("Body", (x, 1.5, -0.5), (2.6, 13, 1.0))
                for k in (-0.8, 0, 0.8):
                    m.box("Light", (x + k, 2.2, -1.05), (0.42, 10.2 if front else 11.4, 0.3))
                m.box("Gold", (x, 14.2, -0.6), (3.2, 0.5, 1.4))
                m.box("Gold", (x, 1.5, -0.6), (3.2, 0.5, 1.4))
            if not front:
                for a, b in zip(at, at[1:]):  # recessed panels with a chevron
                    x, half = (a + b) / 2, (b - a) / 2 - 2.2
                    m.box("Light", (x, 3, -0.1), (2 * half, 10, 0.3))
                    for y in (4.2, 6.2, 8.2):
                        m.beam("Gold", (x - half * 0.8, y, -0.32), (x, y + 2, -0.32), 0.2, 0.3)
                        m.beam("Gold", (x, y + 2, -0.32), (x + half * 0.8, y, -0.32), 0.2, 0.3)
    ledge(m, "Gold", w, d, 14.7, 0.5, 1.5)
    ledge(m, "Body", w, d, 15.2, 2.2, 1.1, 1)
    ledge(m, "Gold", w, d, 17.4, 0.35, 1.4, 1.3)
    # the stepped crown over the door, with a sunburst
    z = -d / 2 - 0.4
    for wide, y, dz in ((34, 17.4, 2.4), (26, 19.6, 2.9), (17, 21.8, 3.4), (8, 24, 3.9)):
        m.box("Body", (0, 15.2, z), (wide, y + 2 - 15.2, dz))
        m.box("Gold", (0, y + 1.8, z), (wide + 0.6, 0.4, dz + 0.5))
    for i in range(9):
        a = math.radians(18 + i * 18)
        m.beam("Gold", (2.4 * math.cos(a), 17.6 + 2.4 * math.sin(a), z - 2.1), (7.2 * math.cos(a) * (1.1 if i % 2 else 0.85), 17.6 + 6.4 * math.sin(a) * (1 if i % 2 else 0.8), z - 2.1), 0.34, 0.5)
    m.prism("Gold", arc(0, 17.6, 2, 0, 180, 10), z - 2.4, z - 1.4, "z")
    # a rounded canopy with lamps under it
    plan = [(-8.4, -d / 2), (8.4, -d / 2), (8.4, -d / 2 - 2.4)] + arc(5.6, -d / 2 - 2.4, 2.8, 0, -90, 4)[1:] + arc(-5.6, -d / 2 - 2.4, 2.8, -90, -180, 4)
    m.prism("Body", plan, 10.5, 11)
    m.prism("Gold", [(x * 1.02, -d / 2 + (zz + d / 2) * 1.04) for x, zz in plan], 10.4, 10.6)
    for x in (-5, 0, 5):
        m.cyl("Lamp", (x, 10.2, -d / 2 - 3), (x, 10.45, -d / 2 - 3), 0.6, seg=12)
    # on the roof: a cut-gem skylight on a gold drum
    m.lathe("Gold", (0, 15.6, 6), [(12.4, 0), (12.4, 2), (11.6, 2.4)], 8)
    m.lathe("Skylight", (0, 17.8, 6), [(11.4, 0), (12.6, 2.6), (8.2, 6.4), (7.6, 6.8)], 8)
    for x, y, zz in ring_points(12.6, 20.4, 8, 0, 6, math.pi / 8):
        a = math.atan2(zz - 6, x)
        m.beam("Gold", (x, y, zz), (8.1 * math.cos(a), 24.3, 6 + 8.1 * math.sin(a)), 0.3)
    for x in (-28, 28):
        m.box("Stone", (x, 15.9, 12), (9, 3.4, 7))
    return m


def column(m, key, x, z, top, r, base=None):
    """A fluted column with entasis on a molded base, under a square capital."""
    base = base or key
    m.box(base, (x, 0, z), (r * 2.8, 0.8, r * 2.8))
    m.lathe(base, (x, 0.8, z), [(r * 1.3, 0), (r * 1.34, 0.3), (r * 1.2, 0.6), (r * 1.24, 0.9), (r * 1.02, 1.1)], 20)
    m.lathe(key, (x, 1.7, z), [(r, 0), (r * 1.01, (top - 4) * 0.4), (r * 0.86, top - 4)], 24, flute=r * 0.1)
    m.lathe(base, (x, top - 2.4, z), [(r * 0.86, 0), (r * 0.98, 0.2), (r * 0.9, 0.4), (r * 1.3, 1.5), (r * 1.3, 1.6)], 20)
    m.box(base, (x, top - 0.9, z), (r * 2.8, 0.9, r * 2.8))


def vault():
    """Crown Vault: 80 x 20 x 56, a marble temple front and a dome."""
    m = Model("CrownVaultShell")
    w, h, d, gap = 80, 20, 56, 12
    m.mat("Body", MARBLE, "Wall")
    m.mat("Stone", STONE, "Concrete")
    m.mat("Gold", GOLD, "Metal")
    m.mat("Dome", rgb(104, 164, 148), "Metal")
    m.mat("Windows", GLASS, "Glass")
    m.mat("WindowsLitA", GLASS, "Glass")
    m.mat("Lamp", LAMP, "Headlight")
    shopfront(m, "Gold", w, d, gap, 10, 3)
    for side, length, frame in faces_round(m, w, d):
        with frame:
            front = side == "front"
            spans = [(-length / 2 - 0.9, -gap / 2 - 0.8), (gap / 2 + 0.8, length / 2 + 0.9)] if front else [(-length / 2 - 0.9, length / 2 + 0.9)]
            for a, b in spans:
                m.box("Stone", ((a + b) / 2, 0, -0.45), (b - a, 1.5, 0.9))
            n = 8 if side == "back" else 6
            at = [-38, -24, -11, 11, 24, 38] if front else [(-0.5 + i / (n - 1)) * (length - 3) for i in range(n)]
            for x in at:
                m.box("Body", (x, 1.5, -0.4), (2.8, 16, 0.8))
                m.box("Stone", (x, 16.4, -0.55), (3.4, 1.3, 1.1))
                m.box("Stone", (x, 1.5, -0.55), (3.4, 0.9, 1.1))
            if not front:
                for i, (a, b) in enumerate(zip(at, at[1:])):
                    m.window((a + b) / 2, 4, 4.6, 10, "Stone", "WindowsLitA" if i % 2 else "Windows", 1, True, arch=True)
            else:
                for x in (-31, -17.5, 17.5, 31):  # blind panels over the glass
                    m.box("Stone", (x, 11.4, -0.1), (8, 4.6, 0.4))
                    m.box("Body", (x, 11.9, -0.2), (7, 3.6, 0.4))
    ledge(m, "Stone", w, d, 17.8, 1.0, 1.0)
    ledge(m, "Body", w, d, 18.8, 1.2, 0.8)
    ledge(m, "Stone", w, d, 20, 0.9, 2.0, 0.2)
    ledge(m, "Body", w, d, 20.9, 3, 0.6, 1)
    ledge(m, "Stone", w, d, 23.9, 0.5, 1, 1.3)
    # dentils under the cornice, round the sides and the back
    for side, length, frame in faces_round(m, w, d):
        if side != "front":
            with frame:
                n = int(length / 1.8)
                for i in range(n):
                    m.box("Stone", ((i + 0.5) / n * length - length / 2, 19.3, -1.1), (0.9, 0.7, 0.9))
    # the portico: columns, entablature and pediment
    for x in (-38, -24, -11, 11, 24, 38):
        column(m, "Body", x, -33, 18, 1.5, "Stone")
        m.lathe("Gold", (x, 16.6, -33), [(1.45, 0), (1.75, 0.15), (1.45, 0.3)], 20)
    m.box("Body", (0, 18, -31.4), (84, 3.2, 8))
    m.box("Stone", (0, 21.2, -31.6), (87, 0.9, 10.6))
    for i in range(46):
        m.box("Stone", (-41.4 + i * 1.84, 20.5, -35.8), (0.95, 0.7, 0.9))
    m.prism("Body", [(-41, 22.1), (41, 22.1), (0, 33.4)], -35, -27, "z")
    for s in (-1, 1):  # raking cornices
        m.beam("Stone", (s * 43.6, 22.3, -31.6), (0, 34.3, -31.6), 10.6, 1.1)
        m.box("Stone", (s * 43.4, 22, -35), (1.6, 3, 1.6))
        m.lathe("Gold", (s * 43.4, 25, -35), [(0.4, 0), (1, 0.6), (1.2, 1.5), (0.5, 2.4), (0.1, 3.2)], 12)
    # a gold crown in the pediment
    m.box("Gold", (0, 24.4, -35.2), (7, 1, 0.8))
    for x, top in ((-3, 28), (-1.5, 27.4), (0, 29.4), (1.5, 27.4), (3, 28)):
        m.prism("Gold", [(x - 0.8, 25.4), (x + 0.8, 25.4), (x, top)], -35.6, -34.9, "z")
        m.lathe("Gold", (x, top - 0.2, -35.2), [(0.1, 0), (0.4, 0.3), (0.1, 0.8)], 8)
    m.lathe("Lamp", (0, 34.6, -31.6), [(0.5, 0), (1, 0.8), (0.9, 1.8), (0.2, 2.4)], 14)
    # the dome on its drum
    c = (0, 20.9, 4)
    m.lathe("Stone", c, [(17.5, 0), (17.5, 1.2), (16.4, 1.6)], 32)
    m.lathe("Body", c, [(15, 0), (15, 7.4)], 32)
    for i in range(16):
        with m.at(move(*c) @ turn_y(360 * i / 16)):
            m.box("Stone", (0, 1.4, -15.2), (1, 5.6, 1))
            with m.at(turn_y(11.25)):
                m.box("WindowsLitA" if i % 2 else "Windows", (0, 2.2, -14.95), (2.7, 3.8, 0.4))
    m.lathe("Stone", c, [(15, 7), (16.4, 7.2), (16.4, 8), (15, 8.4)], 32)
    m.lathe("Dome", c, [(14.8 * math.cos(t), 8.3 + 13 * math.sin(t)) for t in (math.radians(a) for a in range(0, 85, 12))] + [(2, 21.3)], 32, flute=0.35)
    m.lathe("Stone", c, [(2.6, 20.6), (2.6, 21.4), (1.9, 21.6), (1.9, 24.4), (2.6, 24.6), (2.6, 25)], 14)
    m.lathe("Gold", c, [(2.3, 25), (2.1, 26), (1.2, 27.2), (0.4, 27.9), (0.25, 31), (0.05, 33)], 14)
    return m


def gallery():
    """Halcyon Gallery: 78 x 16 x 52, a white modern box in a deep frame, sawtooth skylights."""
    m = Model("HalcyonShell")
    w, h, d, gap = 78, 16, 52, 14
    m.mat("Body", rgb(244, 243, 240), "Wall")
    m.mat("Dark", rgb(54, 56, 64), "Frame")
    m.mat("Wood", rgb(186, 134, 92), "Accent")
    m.mat("Windows", rgb(120, 168, 190), "Glass")
    m.mat("Stone", rgb(150, 150, 154), "Concrete")
    m.mat("Lamp", LAMP, "Headlight")
    shopfront(m, "Dark", w, d, gap, 10, 5)
    # timber over the glass, a white frame standing out round the whole front
    z = -d / 2
    for i in range(52):
        m.box("Wood", (-38.25 + i * 1.5, 10.6, z - 0.35), (0.8, 5.2, 0.6))
    for s in (-1, 1):
        m.box("Body", (s * 40.4, 0, z - 3.2), (2, 18.4, 9))
    m.box("Body", (0, 16.4, z - 3.2), (82.8, 2, 9))
    m.box("Dark", (0, 16.2, z - 3.4), (78.6, 0.25, 8))
    for x in (-30, -18, -6, 6, 18, 30):
        m.cyl("Lamp", (x, 15.95, z - 4.4), (x, 16.2, z - 4.4), 0.7, seg=12)
    # a dark portal pushed forward over the door
    for s in (-1, 1):
        m.box("Dark", (s * (gap / 2 + 1.5), 0, z - 2.4), (1.4, 10.6, 5))
    m.box("Dark", (0, 10.3, z - 2.4), (gap + 4.4, 0.8, 5.4))
    m.box("Lamp", (0, 10.1, z - 2.4), (gap, 0.22, 0.6))
    # sides and back: tall slot windows between fins
    for side, length, frame in faces_round(m, w, d):
        if side == "front":
            continue
        with frame:
            m.box("Stone", (0, 0, -0.35), (length + 1.2, 1.2, 0.7))
            n = int(length // 6.4)
            for i in range(n + 1):
                x = (i / n - 0.5) * (length - 2)
                m.box("Body", (x, 1.2, -0.9), (0.7, 14.6, 1.8))
                if i < n:
                    xx = x + (length - 2) / n / 2
                    m.box("Windows" if i % 3 == 1 else "Wood", (xx, 3, -0.08), (2.2, 10.6, 0.4))
                    m.box("Dark", (xx, 2.6, -0.2), (2.8, 0.4, 0.6))
                    m.box("Dark", (xx, 13.6, -0.2), (2.8, 0.4, 0.6))
    ledge(m, "Body", w, d, 15.8, 2.4, 1.9, 0.8)
    ledge(m, "Dark", w, d, 18.2, 0.3, 2.1, 1)
    for i in range(4):  # the sawtooth, glass to the north
        z0 = -14 + i * 11
        m.prism("Body", [(z0, 17), (z0 + 9, 17), (z0 + 9, 18), (z0 + 0.6, 23.4), (z0, 23.4)], -30, 30, "x")
        m.box("Windows", (0, 18, z0 - 0.02), (57, 4.6, 0.3))
        for k in range(9):
            m.box("Dark", (-28.6 + k * 7.15, 17.8, z0 - 0.1), (0.35, 5, 0.4))
        m.box("Dark", (0, 23.3, z0 + 0.2), (60.8, 0.4, 1))
    return m


def casino():
    """Golden Volt Casino: 84 x 20 x 60, a marquee with bulbs, a bolt and a pylon."""
    m = Model("GoldenVoltShell")
    w, h, d, gap = 84, 20, 60, 16
    red = rgb(150, 36, 52)
    m.mat("Body", red, "Wall")
    m.mat("Dark", rgb(84, 18, 32), "Wall")
    m.mat("Gold", GOLD, "Metal")
    m.mat("Stone", rgb(70, 52, 56), "Concrete")
    m.mat("WindowsLitA", rgb(150, 96, 60), "Glass")
    m.mat("WindowsLitB", rgb(150, 96, 60), "Glass")
    m.mat("Lamp", rgb(255, 226, 150), "Headlight")
    m.mat("Bolt", rgb(255, 214, 80), "Headlight")
    shopfront(m, "Gold", w, d, gap, 10, 4)
    z = -d / 2
    for side, length, frame in faces_round(m, w, d):
        with frame:
            front = side == "front"
            spans = [(-length / 2 - 0.9, -gap / 2 - 0.8), (gap / 2 + 0.8, length / 2 + 0.9)] if front else [(-length / 2 - 0.9, length / 2 + 0.9)]
            for a, b in spans:
                m.box("Stone", ((a + b) / 2, 0, -0.45), (b - a, 1.5, 0.9))
            if front:
                for x in (-length / 2 + 1, length / 2 - 1, -27.2, 27.2):
                    m.box("Gold", (x, 1.5, -0.5), (2, 17, 1))
                continue
            n = 6 if side == "back" else 5
            for i in range(n + 1):
                x = (i / n - 0.5) * (length - 2.6)
                m.box("Dark", (x, 1.5, -0.45), (3, 17, 0.9))
                m.prism("Gold", [(x - 0.7, -0.8), (x + 0.7, -0.8), (x, -1.6)], 2.4, 17.4)
                if i < n:
                    xx = x + (length - 2.6) / n / 2
                    m.window(xx, 4.4, 6, 10, "Gold", "WindowsLitA" if i % 2 else "WindowsLitB", 2, True, arch=True)
    ledge(m, "Gold", w, d, 18.4, 0.7, 1.6)
    ledge(m, "Body", w, d, 19.1, 4, 1.1, 1)
    ledge(m, "Gold", w, d, 23.1, 0.5, 1.5, 1.3)
    for side, length, frame in faces_round(m, w, d):  # bulbs all the way round
        with frame:
            n = int(length / 4)
            for i in range(n + 1):
                m.lathe("Lamp", ((i / n - 0.5) * length, 20.6, -1.4), [(0.1, 0), (0.45, 0.2), (0.5, 0.5), (0.45, 0.8), (0.1, 1)], 8)
    # the crown: three stepped fans behind the sign
    # (stepped at the back as well: ending on one plane, the four colors flickered there)
    for r, dz, key in ((26, 0.8, "Gold"), (24.6, 1.4, "Dark"), (17, 2.0, "Gold"), (15.8, 2.6, "Body")):
        foot = 19 - dz * 0.12  # (nor do their undersides share one)
        pts = [(x, 19 + y * 0.72) for x, y in arc(0, 0, r, 0, 180, 24)] + [(-r, foot), (r, foot)]
        m.prism(key, pts, z - dz, z + 0.7 + dz, "z")
    for i in range(15):
        a = math.radians(12 * i + 6)
        m.lathe("Lamp", (21 * math.cos(a), 18.6 + 21 * 0.72 * math.sin(a), z - 1.6), [(0.1, 0), (0.5, 0.2), (0.6, 0.6), (0.5, 1), (0.1, 1.2)], 8)
    bolt = [(1.5, 46), (-6.4, 33.2), (-0.9, 33.2), (-3.6, 21.6), (6.6, 36.2), (1.0, 36.2), (5.4, 46)]
    m.prism("Bolt", [bolt[0], bolt[1], bolt[2], bolt[5], bolt[6]], z - 4, z - 2.7, "z")
    m.prism("Bolt", [bolt[2], bolt[3], bolt[4], bolt[5]], z - 4, z - 2.7, "z")
    big = [(x * 1.16 + 0.1, 34 + (y - 34) * 1.08) for x, y in bolt]
    m.prism("Gold", [big[0], big[1], big[2], big[5], big[6]], z - 2.9, z - 1.8, "z")
    m.prism("Gold", [big[2], big[3], big[4], big[5]], z - 2.9, z - 1.8, "z")
    # a canopy out over the door on gold columns, bulbs along its edge
    m.box("Body", (0, 11.2, z - 5.6), (34, 2.2, 11))
    m.box("Gold", (0, 10.9, z - 5.6), (34.8, 0.4, 11.8))
    m.box("Gold", (0, 13.4, z - 5.6), (34.8, 0.4, 11.8))
    for i in range(14):
        m.lathe("Lamp", (-16.2 + i * 2.49, 11.8, z - 11.2), [(0.1, 0), (0.45, 0.2), (0.5, 0.5), (0.45, 0.8), (0.1, 1)], 8)
    for s in (-1, 1):
        for i in range(4):
            m.lathe("Lamp", (s * 17.1, 11.8, z - 10 + i * 2.6), [(0.1, 0), (0.45, 0.2), (0.5, 0.5), (0.45, 0.8), (0.1, 1)], 8)
        column(m, "Gold", s * 15, z - 9.4, 11, 0.9, "Dark")
        for x in (3, 9):
            m.cyl("Lamp", (s * x, 10.7, z - 5), (s * x, 10.95, z - 5), 0.7, seg=12)
    # a finned pylon at the corner
    m.box("Dark", (36, 0, z - 1.3), (8.8, 24, 2.6))  # (its foot stands before the wall)
    for x in (33.2, 36, 38.8):
        m.box("Gold", (x, 2.4, z - 2.6), (0.6, 18, 0.5))
    for y, half in ((21, 4.4), (22, 3.8), (34, 3), (42, 2.2)):
        top = {21: 24, 22: 35, 34: 43, 42: 49}[y]
        m.box("Dark", (36, y, z + 2.8), (half * 2, top - y, half * 2))
        m.box("Gold", (36, top - 0.4, z + 2.8), (half * 2 + 0.8, 0.5, half * 2 + 0.8))
        if y > 21:
            for s in (-1, 1):
                m.box("Gold", (36 + s * half, y, z + 2.8), (0.5, top - y, 0.8))
                m.box("Gold", (36, y, z + 2.8 + s * half), (0.8, top - y, 0.5))
    m.lathe("Bolt", (36, 49, z + 2.8), [(0.4, 0), (1.6, 0.9), (2, 2.2), (1.6, 3.5), (0.4, 4.4)], 14)
    m.cyl("Gold", (36, 53, z + 2.8), (36, 58, z + 2.8), 0.25, 0.06, seg=8)
    return m


# --- villas --------------------------------------------------------------------------------------
# In the villa's block frame (m = -1 mirrors it): the hall is 54 x 12 x 32 round (11m, 10) with a 9
# wide door, its upper floor 38 x 26 round (16m, 12) from y 13, the garage 20 x 24 round (-29m, 12).

HALL_Z, HALL_Y = 10, 0.2


def windows_round(m, w, d, y, ww, hh, frame, glass, skip=(), every=8.0, arch=False, bars=1, shutter=None):
    for side, length, at in faces_round(m, w, d):
        if side in skip:
            continue
        with at:
            n = max(1, int((length - 4) // every))
            for i in range(n):
                x = (i - (n - 1) / 2) * every
                m.window(x, y, ww, hh, frame, glass[i % len(glass)], bars, True, arch=arch)
                if shutter:
                    for s in (-1, 1):
                        m.box(shutter, (x + s * (ww / 2 + 1.15), y - 0.1, -0.15), (1.7, hh - (0.6 if arch else 0), 0.4))
                        for k in range(5):
                            m.box(shutter, (x + s * (ww / 2 + 1.15), y + 0.3 + k * hh / 5.6, -0.42), (1.3, 0.3, 0.2))


def villa_front(m, key, sign):
    """Mullions over the hall's front glass (door in the middle, panes either side)."""
    with m.at(move(11 * sign, HALL_Y, HALL_Z)):
        shopfront(m, key, 54, 32, 9, 9, 4)


def garage_door(m, x, panel, frame, arch=False):
    m.box(frame, (x, 0.2, -0.15), (16, 8.8, 0.5))
    for i in range(4):
        for k in range(4):
            m.box(panel, (x - 5.6 + k * 3.73, 0.5 + i * 2.05, -0.4), (3.5, 1.85, 0.4))


def villa_modern(sign=1):
    m = Model("VillaModern")
    m.mat("Body", rgb(242, 238, 230), "Wall")
    m.mat("Wood", rgb(150, 104, 70), "Accent")
    m.mat("Stone", rgb(156, 150, 142), "Concrete")
    m.mat("Dark", rgb(50, 54, 62), "Frame")
    m.mat("Windows", GLASS, "Glass")
    m.mat("WindowsLitA", GLASS, "Glass")
    m.mat("Lamp", LAMP, "Headlight")
    villa_front(m, "Dark", sign)
    with m.at(move(11 * sign, HALL_Y, HALL_Z)):  # the ground floor
        windows_round(m, 54, 32, 3, 5, 6.4, "Dark", ["Windows", "WindowsLitA"], ("front",), 9, bars=0)
        for i in range(22):
            m.box("Wood", (-26.6 + i * 0.62 if sign > 0 else 26.6 - i * 0.62, 9.6, -16.35), (0.4, 2.4, 0.6))
        m.box("Body", (0, 12.05, 0), (59, 1.3, 37))
        m.box("Dark", (0, 11.75, 0), (58, 0.35, 0.1))
        ledge(m, "Dark", 59, 37, 12.1, 0.3, 0.15)
        m.box("Stone", (25.4 * sign, 0, -18.1), (5.4, 26, 3.6))  # a stone fin, both floors tall
        m.box("Stone", (25.4 * sign, 13.3, -13.5), (5.4, 12.7, 6))
        for k in range(12):
            m.box("Stone", (25.4 * sign, 0.6 + k * 2.1, -18.1), (5.8, 0.5, 3.8))
    with m.at(move(16 * sign, HALL_Y + 13.3, 12)):  # the upper floor: glass between white slabs
        m.box("Body", (0, 0, 0), (38, 10.6, 26))
        for side, length, at in faces_round(m, 38, 26):
            with at:
                n = 5 if length > 30 else 3
                for i in range(n):
                    x = (i - (n - 1) / 2) * (length - 5) / n
                    if side in ("front", "left", "right") or i % 2:
                        m.box("WindowsLitA" if i % 3 == 1 else "Windows", (x, 1.2, 0), ((length - 5) / n - 0.5, 7.6, 0.3))
                        for s in (-1, 1):
                            m.box("Dark", (x + s * (length - 5) / n / 2, 0.9, -0.1), (0.4, 8.2, 0.5))
                        m.box("Dark", (x, 0.9, -0.1), ((length - 5) / n, 0.35, 0.5))
                        m.box("Dark", (x, 8.7, -0.1), ((length - 5) / n, 0.35, 0.5))
        m.box("Body", (0, 10.6, -1.5), (44, 1.4, 35))
        m.box("Dark", (0, 10.45, -1.5), (43, 0.2, 34))
        for x in (-12, -4, 4, 12):
            m.cyl("Lamp", (x, 10.3, -15.6), (x, 10.5, -15.6), 0.6, seg=12)
        m.box("Stone", (-13 * sign, 12, 6), (5, 4.6, 4))
        m.box("Dark", (-13 * sign, 16.5, 6), (5.6, 0.4, 4.6))
        for i in range(3):  # solar panels
            a, b = sign * (2 + i * 5.6), sign * (7.2 + i * 5.6)
            m.slab("Windows", [(a, 12.3, 1), (b, 12.3, 1), (b, 14.4, 7), (a, 14.4, 7)], 0.3)
        # the balcony rail
        for x in range(-18, 19, 6):
            m.box("Dark", (x, 0, -18.4), (0.25, 3.6, 0.25))
        m.box("Dark", (0, 3.4, -18.4), (36.6, 0.3, 0.4))
        for i in range(6):
            m.box("Body", (-15 + i * 6, 0.5, -18.4), (5.4, 2.6, 0.2))
    with m.at(move(8 * sign, HALL_Y, -10)):  # the porch, a slab on two slim posts
        m.box("Body", (0, 10.2, 0), (20, 0.9, 8))
        m.box("Dark", (0, 10.05, 0), (19, 0.2, 7.2))
        for x in (-9, 9):
            m.box("Dark", (x, 0, -3), (0.8, 10.2, 0.8))
        for x in (-4, 4):
            m.cyl("Lamp", (x, 9.85, 0), (x, 10.08, 0), 0.6, seg=12)
    with m.at(move(-29 * sign, 0, 0)):  # the garage
        m.box("Body", (0, 0, 12), (20, 11, 24))
        garage_door(m, 0, "Wood", "Dark")
        m.box("Body", (0, 11, 11), (23, 1.3, 28.4))
        m.box("Dark", (0, 10.85, 11), (22, 0.2, 27.4))
        for s in (-1, 1):
            m.box("Lamp", (s * 9.1, 6.6, -0.4), (0.6, 1.6, 0.6))
        with m.at(move(-10 * sign, 0, 12) @ turn_y(90 * sign)):
            for x in (-6, 0, 6):
                m.window(x, 5.6, 4, 3, "Dark", "Windows", 0)
    return m


def hip_roof(m, key, rib, w, d, y, rise, over=1.8):
    """A tiled hip roof over a w x d box: the planes, then rows of barrel tiles on them."""
    a, b = w / 2 + over, d / 2 + over
    ridge = max(a - b, 0.6)
    deep = 0.0 if a >= b else b - a
    top = [(-ridge, y + rise, -deep), (ridge, y + rise, -deep), (ridge, y + rise, deep + 0.01), (-ridge, y + rise, deep + 0.01)]
    m.hexa(key, [(-a, y, -b), (a, y, -b), (a, y, b), (-a, y, b)] + top)
    m.box(rib, (0, y - 0.5, 0), (2 * a, 0.55, 2 * b))
    n = int(2 * a / 1.5)
    for i in range(n + 1):  # front and back rows
        x = -a + 2 * a * i / n
        t = 1 if abs(x) <= ridge else (a - abs(x)) / (a - ridge)
        if t > 0.06:
            for s in (-1, 1):
                m.beam(rib, (x, y + 0.1, s * b), (x, y + 0.1 + rise * t, s * (b + (deep - b) * t)), 0.5, 0.45)
    n = int(2 * b / 1.5)
    for i in range(n + 1):  # the ends
        z = -b + 2 * b * i / n
        t = 1 if abs(z) <= deep else (b - abs(z)) / (b - deep)
        if t > 0.06:
            for s in (-1, 1):
                m.beam(rib, (s * a, y + 0.1, z), (s * (a + (ridge - a) * t), y + 0.1 + rise * t, z), 0.5, 0.45)
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.beam(rib, (sx * a, y + 0.1, sz * b), (sx * ridge, y + rise + 0.1, sz * deep), 0.8, 0.6)
    m.beam(rib, (-ridge, y + rise + 0.1, 0), (ridge, y + rise + 0.1, 0), 0.9, 0.7)


def villa_mediterranean(sign, name):
    m = Model(name)
    m.mat("Body", rgb(234, 214, 182), "Wall")
    m.mat("Tile", rgb(176, 92, 64), "Accent")
    m.mat("Ridge", rgb(196, 112, 80), "Accent")
    m.mat("Stone", rgb(240, 232, 214), "Concrete")
    m.mat("Wood", rgb(92, 60, 42), "Accent")
    m.mat("Shutter", rgb(64, 116, 116), "Accent")
    m.mat("Windows", GLASS, "Glass")
    m.mat("WindowsLitA", GLASS, "Glass")
    m.mat("Dark", DARK, "Metal")
    m.mat("Lamp", LAMP, "Headlight")
    villa_front(m, "Wood", sign)
    with m.at(move(11 * sign, HALL_Y, HALL_Z)):
        windows_round(m, 54, 32, 3, 4, 6.6, "Stone", ["Windows", "WindowsLitA"], ("front",), 10, True, 1, "Shutter")
        for side, length, at in faces_round(m, 54, 32):
            if side != "front":
                with at:
                    m.box("Stone", (0, 0, -0.3), (length + 1, 1.2, 0.6))
        for x in (-27, 27):
            m.box("Stone", (x, 0, -16.3), (2.6, 11.4, 1.4))
        # the low roof, round the upper floor
        hip_roof(m, "Tile", "Ridge", 54, 32, 12.6, 4.2)
    with m.at(move(16 * sign, HALL_Y, 12)):
        m.box("Body", (0, 12.6, 0), (38, 12.4, 26))
        windows_round(m, 38, 26, 17.2, 4, 5.6, "Stone", ["WindowsLitA", "Windows"], (), 10, True, 1, "Shutter")
        ledge(m, "Stone", 38, 26, 24.2, 0.8, 0.6)
        hip_roof(m, "Tile", "Ridge", 38, 26, 25.4, 6.4)
        m.box("Body", (11 * sign, 27, 5), (3.6, 8, 3.2))
        m.box("Stone", (11 * sign, 35, 5), (4.4, 0.6, 4))
        for s in (-1, 1):
            m.cyl("Tile", (11 * sign + s * 0.9, 35.6, 5), (11 * sign + s * 0.9, 37, 5), 0.6, seg=10)
    # a round corner tower with a conical roof
    tx, tz = (11 + 22.6) * sign, -11.4
    m.box("Body", (tx, 0, -8.6), (8, 12.6, 4.8))
    m.lathe("Body", (tx, 0, tz), [(5, 0), (5, 24)], 24)
    m.lathe("Stone", (tx, 0, tz), [(5.4, 0), (5.4, 1.4), (5, 1.6)], 24)
    m.lathe("Stone", (tx, 12.4, tz), [(5, 0), (5.4, 0.1), (5.4, 0.8), (5, 0.9)], 24)
    m.lathe("Tile", (tx, 24, tz), [(6.4, 0), (6.4, 0.5), (0.2, 7.6)], 24)
    for i in range(24):
        a = math.tau * i / 24
        m.beam("Ridge", (tx + 6.4 * math.cos(a), 24.5, tz + 6.4 * math.sin(a)), (tx + 0.5 * math.cos(a), 31.4, tz + 0.5 * math.sin(a)), 0.5, 0.4)
    m.lathe("Dark", (tx, 31.4, tz), [(0.4, 0), (0.5, 0.6), (0.1, 1.2), (0.08, 3.4)], 8)
    for a in (-40, 0, 40):
        with m.at(move(tx, 0, tz) @ turn_y(a) @ move(0, 0, -4.95)):
            m.window(0, 4, 2.2, 5.4, "Stone", "WindowsLitA", 0, True, arch=True)
            m.window(0, 16, 2.2, 5, "Stone", "Windows", 0, True, arch=True)
    # the porch: three arches on columns under a tiled lean-to
    with m.at(move(8 * sign, HALL_Y, -10)):
        for x in (-9, -5, 5, 9):
            column(m, "Stone", x, -3.4, 8, 0.6)
        for x0, x1 in ((-9, -5), (-5, 5), (5, 9)):
            r, c = (x1 - x0) / 2 - 0.5, (x0 + x1) / 2
            lift = min(r, 2.0)
            curve = [(c + r * math.cos(math.radians(a)), 8 + lift * 0.9 * math.sin(math.radians(a))) for a in range(0, 181, 20)]
            for (xa, ya), (xb, yb) in zip(curve, curve[1:]):
                m.hexa("Body", [(xa, ya, -4), (xb, yb, -4), (xb, yb, -2.8), (xa, ya, -2.8), (xa, 10.4, -4), (xb, 10.4, -4), (xb, 10.4, -2.8), (xa, 10.4, -2.8)])
        for x in (-9, -5, 5, 9):
            m.box("Body", (x, 8, -3.4), (1.1, 2.4, 1.2))
        m.slab("Tile", [(-10.6, 10.6, -5), (10.6, 10.6, -5), (10.6, 12.6, 3.6), (-10.6, 12.6, 3.6)], 0.5)
        for i in range(15):
            x = -10.3 + i * 1.47
            m.beam("Ridge", (x, 10.95, -5), (x, 12.95, 3.6), 0.5, 0.4)
        m.beam("Dark", (0, 11, -0.6), (0, 9.4, -0.6), 0.12)
        m.box("Lamp", (0, 8.3, -0.6), (0.9, 1.2, 0.9))
    with m.at(move(-29 * sign, 0, 0)):
        m.box("Body", (0, 0, 12), (20, 11, 24))
        garage_door(m, 0, "Wood", "Stone")
        with m.at(move(0, 0, 12)):
            hip_roof(m, "Tile", "Ridge", 20, 24, 11.4, 5)
        for s in (-1, 1):
            m.box("Lamp", (s * 9.1, 6.6, -0.5), (0.8, 1.4, 0.8))
            m.box("Dark", (s * 9.1, 8, -0.5), (1.1, 0.3, 1.1))
        with m.at(move(-10 * sign, 0, 12) @ turn_y(90 * sign)):
            for x in (-6, 2):
                m.window(x, 4, 3, 4.6, "Stone", "Windows", 1, True, arch=True)
    return m


def villa_deco(sign=-1):
    m = Model("VillaDeco")
    m.mat("Body", rgb(240, 228, 232), "Wall")
    m.mat("Band", rgb(150, 96, 132), "Wall")
    m.mat("Stone", rgb(250, 246, 240), "Concrete")
    m.mat("Gold", GOLD, "Metal")
    m.mat("Windows", GLASS, "Glass")
    m.mat("WindowsLitA", GLASS, "Glass")
    m.mat("Dark", DARK, "Frame")
    m.mat("Lamp", LAMP, "Headlight")

    def rounded(w, d, r, n=6):
        x, z = w / 2 - r, d / 2 - r
        return arc(x, z, r, 0, 90, n) + arc(-x, z, r, 90, 180, n) + arc(-x, -z, r, 180, 270, n) + arc(x, -z, r, 270, 360, n)

    villa_front(m, "Gold", sign)
    with m.at(move(11 * sign, HALL_Y, HALL_Z)):
        windows_round(m, 54, 32, 3.4, 5.4, 5.6, "Stone", ["Windows", "WindowsLitA"], ("front",), 10, bars=2)
        m.prism("Stone", rounded(58, 36, 4), 12.05, 13.3)
        m.prism("Band", rounded(58.5, 36.5, 4), 12.4, 12.8)
        for side, length, at in faces_round(m, 54, 32):
            if side != "front":
                with at:
                    m.box("Band", (0, 0, -0.3), (length + 1, 1.4, 0.6))
                    for y in (1.9, 10.2, 10.9):
                        m.box("Band", (0, y, -0.12), (length + 0.4, 0.3, 0.3))
    with m.at(move(16 * sign, HALL_Y + 13.3, 12)):
        m.prism("Body", rounded(38, 26, 6, 8), 0, 10.4)
        for y in (1.2, 1.9, 8.6, 9.3):
            m.prism("Band", rounded(38.4, 26.4, 6.2, 8), y, y + 0.3)
        for y0, y1, key in ((2.9, 7.7, "Windows"),):  # a ribbon window sweeping round the corners
            m.prism(key, rounded(38.3, 26.3, 6.15, 8), y0, y1)
            for px, pz in rounded(38.5, 26.5, 6.25, 4):
                m.box("Stone", (px, y0, pz), (0.5, y1 - y0, 0.5))
            for k in range(-2, 3):
                for s in (-1, 1):
                    m.box("Stone", (k * 5, y0, s * 13.2), (0.5, y1 - y0, 0.4))
            for k in (-4, 0, 4):
                for s in (-1, 1):
                    m.box("Stone", (s * 19.2, y0, k), (0.4, y1 - y0, 0.5))
        m.prism("Stone", rounded(40.6, 28.6, 7, 8), 10.4, 11.6)
        m.prism("Band", rounded(41, 29, 7.1, 8), 10.8, 11.2)
        m.prism("Body", rounded(22, 16, 5, 6), 11.6, 15)
        m.prism("Stone", rounded(23.4, 17.4, 5.4, 6), 15, 15.8)
        # the balcony rail: three bars sweeping round
        for y in (1.2, 2.2, 3.2):
            path = [(-17, y, -13.5), (-17, y, -15.4), (-15, y, -17.4), (15, y, -17.4), (17, y, -15.4), (17, y, -13.5)]
            m.tube("Gold", path, 0.16, 6)
        for x in (-15, -9, -3, 3, 9, 15):
            m.cyl("Gold", (x, 0, -17.4), (x, 3.2, -17.4), 0.14, seg=6)
    # the stepped fin beside the door, with portholes
    with m.at(move((11 + 11) * sign, HALL_Y, -8.7)):
        for half, top, dz in ((4.6, 27, 2), (3.2, 31, 2.8), (1.8, 35, 3.6)):
            m.box("Stone", (0, 0, 0.6), (half * 2, top, dz))
        m.box("Gold", (0, 13, -1.4), (0.7, 22.6, 0.6))
        for y in (5, 9.4):
            m.cyl("Gold", (0, y, -1.5), (0, y, -1), 1.5, seg=20)
            m.cyl("WindowsLitA", (0, y, -1.6), (0, y, -1), 1.1, seg=20)
    with m.at(move(8 * sign, HALL_Y, -10)):
        m.prism("Stone", [(x, z) for x, z in rounded(20, 9, 4)], 10.2, 11.2)
        m.prism("Gold", rounded(20.4, 9.4, 4.1), 10.5, 10.8)
        for x in (-8, 8):
            m.cyl("Stone", (x, 0, -2.6), (x, 10.2, -2.6), 0.9, seg=18)
            m.cyl("Gold", (x, 9.4, -2.6), (x, 9.8, -2.6), 1.05, seg=18)
            m.cyl("Gold", (x, 0, -2.6), (x, 0.5, -2.6), 1.1, seg=18)
        for x in (-3, 3):
            m.cyl("Lamp", (x, 9.95, 0), (x, 10.25, 0), 0.7, seg=12)
    with m.at(move(-29 * sign, 0, 0)):
        with m.at(move(0, 0, 12)):
            m.box("Body", (0, 0, 0), (20, 11, 24))
            m.prism("Stone", rounded(23, 27, 4), 11, 12.2)
            m.prism("Band", rounded(23.4, 27.4, 4.1), 11.4, 11.8)
            for y in (1, 9.2, 9.9):
                for s in (-1, 1):
                    m.box("Band", (s * 10.05, y, 0), (0.3, 0.3, 24))
                m.box("Band", (0, y, 12.05), (20, 0.3, 0.3))
        garage_door(m, 0, "Stone", "Band")
        for s in (-1, 1):
            m.cyl("Lamp", (s * 9.1, 6, -0.5), (s * 9.1, 8, -0.5), 0.35, seg=10)
        with m.at(move(-10 * sign, 0, 12) @ turn_y(90 * sign)):
            for x in (-6, 0, 6):
                m.cyl("Gold", (x, 6, -0.3), (x, 6, 0.1), 1.5, seg=18)
                m.cyl("Windows", (x, 6, -0.4), (x, 6, 0.1), 1.15, seg=18)
    return m


# --- props ---------------------------------------------------------------------------------------


def palm(name, height, lean):
    m = Model(name)
    m.mat("Trunk", rgb(150, 118, 88), "Accent")
    m.mat("Ring", rgb(118, 90, 66), "Accent")
    m.mat("LeavesA", rgb(86, 152, 82), "Accent")
    m.mat("LeavesB", rgb(112, 172, 92), "Accent")
    m.mat("Nuts", TRUNK, "Accent")

    def spine(t):
        return (lean * t * t, height * t, 0)

    n = 14
    for i in range(n):  # ringed trunk, each section flaring over the one below
        a, b = spine(i / n), spine((i + 1) / n)
        r = 0.95 - 0.45 * i / n + (0.45 if i == 0 else 0)
        m.cyl("Trunk", a, b, r * 0.86, r * 1.08, seg=10)
        m.cyl("Ring", (b[0] - 0.02, b[1] - 0.18, 0), b, r * 1.1, r * 1.1, seg=10)
    top = spine(1)
    for i in range(5):
        a = math.tau * i / 5
        m.lathe("Nuts", (top[0] + 0.7 * math.cos(a), top[1] - 0.8, 0.7 * math.sin(a)), [(0.1, 0), (0.45, 0.3), (0.45, 0.7), (0.1, 1)], 8)
    m.lathe("Ring", (top[0], top[1] - 0.3, 0), [(0.6, 0), (0.75, 0.5), (0.3, 1.3)], 10)
    fronds = 13
    for i in range(fronds):  # arched fronds, folded along the rib, with notched edges
        a = 360 * i / fronds + (7 if i % 2 else 0)
        up = 34 if i % 2 else 12
        reach = 7.8 if i % 2 else 8.8
        key = "LeavesA" if i % 2 else "LeavesB"
        with m.at(move(top[0], top[1] + 0.5, 0) @ turn_y(a)):
            rib, seg = [], 8
            for k in range(seg + 1):
                t = k / seg
                rib.append((0, reach * (math.tan(math.radians(up)) * t - 0.95 * t * t) * 0.8, -reach * t))
            pts, faces = [], []
            for k, (x, y, z) in enumerate(rib):
                t = k / seg
                half = 1.35 * math.sin(math.pi * min(1, 0.12 + t * 0.9)) + 0.05
                if k % 2:
                    half *= 0.78
                pts += [(0, y + 0.12, z), (half, y - half * 0.42, z - 0.35), (-half, y - half * 0.42, z - 0.35), (0, y - 0.06, z)]
            for k in range(seg):
                p, q = k * 4, k * 4 + 4
                faces += [(p, p + 1, q + 1, q), (p, q, q + 2, p + 2), (p + 3, q + 3, q + 1, p + 1), (p + 3, p + 2, q + 2, q + 3)]
            faces += [(0, 2, 3, 1), (seg * 4, seg * 4 + 1, seg * 4 + 3, seg * 4 + 2)]
            m.add(key, pts, faces)
    return m


def planter():
    """A marble planter, 6.4 across, its soil at 1.7."""
    m = Model("JoulePlanter")
    m.mat("Stone", MARBLE, "Concrete", 0.08)
    m.mat("Gold", GOLD, "Metal")
    m.mat("Soil", rgb(88, 64, 48), "Accent")
    m.mat("Leaves", HEDGE, "Accent")
    m.mat("Flowers", rgb(236, 120, 146), "Paint")
    m.box("Stone", (0, 0, 0), (5.6, 0.5, 5.6))
    m.hexa("Stone", [(-2.4, 0.5, -2.4), (2.4, 0.5, -2.4), (2.4, 0.5, 2.4), (-2.4, 0.5, 2.4), (-2.9, 1.8, -2.9), (2.9, 1.8, -2.9), (2.9, 1.8, 2.9), (-2.9, 1.8, 2.9)])
    ledge(m, "Stone", 5.8, 5.8, 1.7, 0.45, 0.35, 0.5)
    ledge(m, "Gold", 5.6, 5.6, 1.5, 0.2, 0.3)
    m.box("Soil", (0, 1.5, 0), (5, 0.4, 5))
    for i, (x, y, z) in enumerate(ring_points(1.9, 1.7, 10)):
        m.lathe("Leaves", (x, y, z), [(0.5, 0), (0.85, 0.4), (0.6, 0.95), (0.1, 1.2)], 8)
        if i % 2:
            m.lathe("Flowers", (x * 1.05, y + 0.95, z * 1.05), [(0.05, 0), (0.4, 0.2), (0.3, 0.45), (0.05, 0.5)], 7)
    return m


def arch_gate():
    """The arch over the avenue: pillars at x ±25, the sign board 50 x 8 at y 19.4."""
    m = Model("JouleArch")
    m.mat("Body", MARBLE, "Wall")
    m.mat("Stone", STONE, "Concrete")
    m.mat("Navy", NAVY, "Paint")
    m.mat("Gold", GOLD, "Metal")
    m.mat("Jewel", rgb(120, 222, 236), "Glass")
    m.mat("Lamp", LAMP, "Headlight")
    for s in (-1, 1):
        x = s * 25
        m.box("Stone", (x, 0, 0), (8, 1.4, 8))
        m.box("Body", (x, 1.4, 0), (7, 2.4, 7), taper=0.92)
        m.box("Gold", (x, 3.7, 0), (6.8, 0.4, 6.8))
        m.box("Body", (x, 4, 0), (4.6, 24, 4.6))
        for dx in (-1, 1):
            for dz in (-1, 1):  # clustered corner shafts
                m.cyl("Stone", (x + dx * 2.3, 4, dz * 2.3), (x + dx * 2.3, 27, dz * 2.3), 0.6, seg=12)
        for y in (10, 16, 27):
            m.box("Gold", (x, y, 0), (6.2, 0.5, 6.2))
        m.box("Stone", (x, 27.5, 0), (7.4, 1, 7.4))
        m.box("Body", (x, 28.5, 0), (5.4, 1.6, 5.4), taper=0.8)
        m.lathe("Gold", (x, 30.1, 0), [(1.6, 0), (1.6, 0.4), (0.7, 0.8), (0.9, 1.4)], 14)
        m.lathe("Lamp", (x, 31.4, 0), [(0.6, 0), (1.7, 0.9), (2, 2), (1.6, 3.1), (0.5, 3.9)], 16)
        m.lathe("Gold", (x, 35.1, 0), [(0.7, 0), (0.5, 0.5), (0.1, 2)], 10)
        # scrolled brackets under the sign
        for i in range(5):
            a0, a1 = math.radians(18 * i), math.radians(18 * (i + 1))
            m.beam("Gold", (x - s * (2.6 + 7 * math.sin(a0)), 19 - 7 * math.cos(a0) + 0.2, 0), (x - s * (2.6 + 7 * math.sin(a1)), 19 - 7 * math.cos(a1) + 0.2, 0), 0.8, 0.8)
    m.box("Navy", (0, 19.4, 0), (46, 8, 1.9))
    for y in (18.9, 27.2):
        m.box("Gold", (0, y, 0), (46, 0.7, 2.8))
    pts = [(x, 27.8 + 0.34 * y) for x, y in arc(0, 0, 18, 0, 180, 20)]
    m.prism("Navy", pts, -0.8, 0.8, "z")
    for a, b in zip(pts, pts[1:]):
        m.beam("Gold", (*a, 0), (*b, 0), 2.2, 0.6)
    for s in (-1, 1):  # a jewel with rays on both faces of the crest
        m.lathe("Jewel", (0, 28.6, s * 0.9), [(0.1, 0), (1.9, 2.2), (1.2, 3.4), (0.9, 3.5)], 8)
        for i in range(7):
            a = math.radians(30 + i * 20)
            m.beam("Gold", (3.4 * math.cos(a) * 1.6, 29.2 + 1.6 * math.sin(a), s * 0.95), (9.4 * math.cos(a) * 1.3, 28.6 + 4 * math.sin(a), s * 0.95), 0.3, 0.3)
    return m


def jewel():
    """A cut diamond 9 across and 11 tall on a gold setting; its point at the origin."""
    m = Model("JouleJewel")
    m.mat("Jewel", rgb(118, 222, 240), "Glass", angle=5)
    m.mat("Table", rgb(206, 248, 252), "Glass", angle=5)
    m.mat("Gold", GOLD, "Metal")
    n, pts, faces = 12, [(0, 0, 0)], []
    r0 = [(4.6 * math.cos(math.tau * i / n), 6.4, 4.6 * math.sin(math.tau * i / n)) for i in range(n)]
    r1 = [(4.6 * math.cos(math.tau * i / n), 7.0, 4.6 * math.sin(math.tau * i / n)) for i in range(n)]
    r2 = [(3.5 * math.cos(math.tau * (i + 0.5) / n), 8.8, 3.5 * math.sin(math.tau * (i + 0.5) / n)) for i in range(n)]
    pts += r0 + r1 + r2
    for i in range(n):
        j = (i + 1) % n
        faces += [(0, 1 + i, 1 + j), (1 + i, 1 + j, 1 + n + j, 1 + n + i), (1 + n + i, 1 + n + j, 1 + 2 * n + i), (1 + n + j, 1 + 2 * n + j, 1 + 2 * n + i)]
    faces.append(tuple(1 + 2 * n + i for i in range(n)))
    m.add("Jewel", pts, faces)
    m.lathe("Table", (0, 8.7, 0), [(2.5, 0), (2.5, 0.25)], 12)
    m.tube("Gold", ring_points(2.9, 3.6, 24), 0.2, 6, True)
    for x, y, z in ring_points(2.9, 3.6, 6):
        m.beam("Gold", (x * 0.3, -2, z * 0.3), (x, 3.6, z), 0.3)
        m.beam("Gold", (x, 3.6, z), (x * 1.55, 6.5, z * 1.55), 0.3)
    m.lathe("Gold", (0, -3, 0), [(1.6, 0), (1.5, 0.5), (0.8, 1), (0.9, 1.6)], 16)
    return m


def wall_panel():
    """Ten studs of garden wall, 5 tall: plinth, framed panel, coping. Stretched to fit a run."""
    m = Model("GardenWall")
    m.mat("Body", MARBLE, "Wall")
    m.mat("Stone", STONE, "Concrete")
    m.box("Stone", (0, 0, 0), (10, 0.7, 1.6))
    m.box("Body", (0, 0.7, 0), (10, 3.6, 1.0))
    for s in (-1, 1):
        m.box("Body", (0, 1.2, s * 0.5), (8.6, 0.35, 0.3))
        m.box("Body", (0, 3.5, s * 0.5), (8.6, 0.35, 0.3))
        for x in (-4.15, 4.15):
            m.box("Body", (x, 1.2, s * 0.5), (0.35, 2.6, 0.3))
    m.prism("Stone", [(-0.95, 4.3), (0.95, 4.3), (0.95, 4.65), (0, 5.0), (-0.95, 4.65)], -5, 5, "x")
    # (prism along x takes (z, y): the coping's ridge runs the length of the wall)
    return m


def hedge_row():
    """Eight studs of clipped hedge, 3.2 tall, 2.4 deep, its sides gently lumpy."""
    m = Model("HedgeRow")
    m.mat("Leaves", HEDGE, "Accent", angle=80)
    m.mat("LeavesB", mix(HEDGE, rgb(150, 200, 110), 0.3), "Accent", angle=80)
    rings, n = [], 9
    for i in range(n):
        x = -4 + 8 * i / (n - 1)
        k = 1 + 0.06 * math.sin(i * math.pi / 2) if 0 < i < n - 1 else 1
        prof = [(-1.1, 0), (-1.2, 0.9), (-1.16, 2.4), (-0.85, 3.05), (0, 3.2), (0.85, 3.05), (1.16, 2.4), (1.2, 0.9), (1.1, 0)]
        rings.append([(x, y * (1 + (k - 1) * 0.6), z * k) for z, y in prof])
    m.loft("Leaves", rings)
    for i, (x, y, z) in enumerate(((-3, 2.9, 0.3), (-1.6, 2.2, -1.0), (0.4, 2.95, -0.2), (1.9, 1.5, -1.1), (3.1, 2.8, 0.2), (-2.6, 1.2, 1.05), (0.2, 2.0, 1.05), (2.5, 1.4, 1.05))):
        m.lathe("LeavesB", (x, y - 0.35, z), [(0.1, 0), (0.5, 0.15), (0.55, 0.45), (0.1, 0.7)], 8)
    return m


def gate_lamp():
    """A gate post with a lantern, 2.4 across and 9 tall."""
    m = Model("GatePost")
    m.mat("Body", MARBLE, "Wall")
    m.mat("Stone", STONE, "Concrete")
    m.mat("Dark", DARK, "Metal")
    m.mat("Lamp", LAMP, "Headlight")
    m.box("Stone", (0, 0, 0), (2.6, 0.9, 2.6))
    m.box("Body", (0, 0.9, 0), (2, 4.6, 2))
    for s in (-1, 1):
        m.box("Stone", (0, 1.6, s * 0.98), (1.3, 3.2, 0.2))
        m.box("Stone", (s * 0.98, 1.6, 0), (0.2, 3.2, 1.3))
    m.box("Stone", (0, 5.5, 0), (2.8, 0.5, 2.8))
    m.box("Dark", (0, 6, 0), (1.3, 0.3, 1.3))
    m.box("Lamp", (0, 6.3, 0), (1.0, 1.6, 1.0), taper=1.2)
    for dx in (-1, 1):
        for dz in (-1, 1):
            m.beam("Dark", (dx * 0.55, 6.3, dz * 0.55), (dx * 0.66, 7.9, dz * 0.66), 0.16)
    m.box("Dark", (0, 7.9, 0), (1.9, 0.8, 1.9), taper=0.3)
    m.lathe("Dark", (0, 8.6, 0), [(0.2, 0), (0.28, 0.2), (0.05, 0.6)], 8)
    return m


def topiary():
    m = Model("JouleTopiary")
    m.mat("Stone", MARBLE, "Concrete", 0.05)
    m.mat("Trunk", TRUNK, "Accent")
    m.mat("Leaves", HEDGE, "Accent", angle=80)
    m.mat("Gold", GOLD, "Metal")
    m.lathe("Stone", (0, 0, 0), [(0.8, 0), (0.85, 0.2), (0.6, 0.4), (1.15, 1.5), (1.25, 1.5), (1.25, 1.8), (1, 1.8)], 16)
    m.lathe("Gold", (0, 1.2, 0), [(1.0, 0), (1.14, 0.05), (1.18, 0.2), (1.0, 0.25)], 16)
    m.cyl("Trunk", (0, 1.6, 0), (0, 6, 0), 0.2, seg=8)
    for y, r in ((3.3, 1.35), (5.4, 1.05), (7.0, 0.72)):
        m.lathe("Leaves", (0, y, 0), [(r * math.cos(math.radians(a)), r * math.sin(math.radians(a))) for a in range(-80, 81, 20)], 16)
    return m


def bench():
    m = Model("JouleBench")
    m.mat("Wood", rgb(164, 116, 78), "Accent", 0.05)
    m.mat("Dark", DARK, "Metal")
    for i in range(4):
        m.box("Wood", (0, 1.7, -0.95 + i * 0.5), (7, 0.22, 0.42))
    for i in range(3):
        with m.at(move(0, 2.25 + i * 0.55, 1.05 + i * 0.12) @ turn_x(78)):
            m.box("Wood", (0, 0, 0), (7, 0.2, 0.44))
    for x in (-2.9, 2.9):
        m.box("Dark", (x, 1.5, 0), (0.3, 0.22, 2.2))
        m.tube("Dark", [(x, 0, -1), (x, 1.6, -0.8), (x, 2.6, -0.9), (x, 2.7, 0), (x, 2.5, 1.0)], 0.14, 6)
        m.tube("Dark", [(x, 0, 1.3), (x, 1.6, 0.8), (x, 2.4, 1.15), (x, 3.8, 1.5)], 0.14, 6)
    return m


def deco_lamp():
    """The town's street lamp, 13.5 tall, two globes on a gold crossarm."""
    m = Model("JouleLamp")
    m.mat("Body", NAVY, "Metal")
    m.mat("Gold", GOLD, "Metal")
    m.mat("Lamp", LAMP, "Headlight")
    m.lathe("Body", (0, 0, 0), [(1, 0), (1, 0.5), (0.7, 0.9), (0.62, 2.2), (0.4, 2.6), (0.28, 12.4)], 12)
    for y, r in ((0.5, 1.04), (2.2, 0.72), (7, 0.46), (12.2, 0.5)):
        m.lathe("Gold", (0, y, 0), [(r * 0.7, 0), (r, 0.05), (r, 0.25), (r * 0.7, 0.3)], 12)
    m.lathe("Gold", (0, 12.4, 0), [(0.3, 0), (0.5, 0.4), (0.15, 1), (0.05, 1.8)], 10)
    for s in (-1, 1):
        m.tube("Gold", [(0, 10.6, 0), (s * 0.9, 10.2, 0), (s * 1.8, 10.6, 0), (s * 2.1, 11.4, 0)], 0.14, 6)
        m.lathe("Body", (s * 2.1, 11.3, 0), [(0.25, 0), (0.7, 0.2), (0.75, 0.4)], 12)
        m.lathe("Lamp", (s * 2.1, 11.6, 0), [(0.5, 0), (0.85, 0.45), (0.9, 0.9), (0.65, 1.5), (0.1, 1.8)], 14)
        m.lathe("Gold", (s * 2.1, 13.3, 0), [(0.3, 0), (0.1, 0.3), (0.04, 0.7)], 8)
    return m


def pool():
    """58 x 13 of pool deck (its pool 2 studs toward the villa's side), ladder, loungers, parasol."""
    m = Model("JoulePool")
    m.mat("Stone", rgb(222, 214, 198), "Concrete")
    m.mat("Body", MARBLE, "Concrete")
    m.mat("Tile", rgb(84, 168, 206), "Paint")
    m.mat("Steel", rgb(206, 212, 220), "Metal")
    m.mat("Wood", rgb(164, 116, 78), "Accent")
    m.mat("Cushion", rgb(52, 110, 140), "Accent", 0.1)
    m.mat("White", WHITE, "Accent")
    m.box("Stone", (0, 0.1, 0), (58, 0.3, 13))
    with m.at(move(-4, 0, 0)):
        for s in (-1, 1):
            m.box("Body", (0, 0.4, s * 4.3), (34, 0.45, 1.2))
            m.box("Body", (s * 16.4, 0.4, 0), (1.2, 0.45, 7.4))
            m.box("Tile", (0, 0.4, s * 3.65), (31.6, 0.3, 0.2))
        for z in (-0.8, 0.8):  # the ladder's rails
            m.tube("Steel", [(-15.2, 0.5, z), (-15.6, 2.4, z), (-16.4, 2.8, z), (-17.1, 2.4, z), (-17.1, 0.6, z)], 0.14, 6)
    for x in (18, 25):  # loungers
        with m.at(move(x, 0.4, 0)):
            for z in (-2.6, 2.2):
                for s in (-1, 1):
                    m.box("Wood", (s * 1.05, 0, z), (0.25, 0.8, 0.25))
            m.box("Wood", (0, 0.7, -0.6), (2.5, 0.2, 5))
            m.box("Cushion", (0, 0.88, -1), (2.2, 0.35, 4.2))
            m.slab("Cushion", [(-1.1, 1.1, 1.2), (1.1, 1.1, 1.2), (1.1, 2.7, 3.1), (-1.1, 2.7, 3.1)], 0.35)
            m.slab("Wood", [(-1.25, 0.8, 1.3), (1.25, 0.8, 1.3), (1.25, 2.4, 3.3), (-1.25, 2.4, 3.3)], 0.2)
    m.cyl("Steel", (21.5, 0.4, 2), (21.5, 9.4, 2), 0.18, seg=8)
    m.cyl("Body", (21.5, 0.4, 2), (21.5, 1, 2), 1.2, seg=14)
    n = 8
    for i in range(n):  # the parasol's gores, striped
        a0, a1 = math.tau * i / n, math.tau * (i + 1) / n
        p = [(21.5 + 4.6 * math.cos(a), 7.4, 2 + 4.6 * math.sin(a)) for a in (a0, a1)]
        q = [(21.5 + 2.4 * math.cos(a), 8.8, 2 + 2.4 * math.sin(a)) for a in (a0, a1)]
        t = (21.5, 9.5, 2)
        low = [(x, y - 0.2, z) for x, y, z in p + q + [t]]
        key = "Cushion" if i % 2 else "White"
        pts = p + q + [t] + low
        m.add(key, pts, [(0, 1, 3, 2), (2, 3, 4), (5, 7, 8, 6), (7, 9, 8), (0, 5, 6, 1), (1, 6, 8, 3), (3, 8, 9, 4), (4, 9, 7, 2), (2, 7, 5, 0)])
    return m


def slot_machine():
    """4 x 8 x 3, its screen toward -Z."""
    m = Model("SlotMachine")
    m.mat("Body", rgb(64, 40, 120), "Paint", 0.1)
    m.mat("Gold", GOLD, "Metal")
    m.mat("Screen", rgb(250, 226, 160), "Headlight")
    m.mat("Dark", DARK, "Frame")
    m.mat("Reel", rgb(206, 60, 60), "Paint")
    m.prism("Body", [(1.5, 0), (-1.3, 0), (-1.3, 2.4), (-1.7, 2.8), (-1.7, 3.2), (-1.1, 3.4), (-0.8, 6), (-1.2, 6.3), (-1.2, 7.3), (-0.6, 7.8), (1.5, 7.8)], -1.8, 1.8, "x")
    m.slab("Screen", [(-1.35, 3.6, -1.12), (1.35, 3.6, -1.12), (1.35, 5.7, -0.9), (-1.35, 5.7, -0.9)], 0.16)
    for x in (-0.85, 0, 0.85):
        m.slab("Dark", [(x - 0.36, 4.1, -1.14), (x + 0.36, 4.1, -1.14), (x + 0.36, 5.2, -1.02), (x - 0.36, 5.2, -1.02)], 0.12)
        m.slab("Reel", [(x - 0.2, 4.45, -1.18), (x + 0.2, 4.45, -1.18), (x + 0.2, 4.85, -1.14), (x - 0.2, 4.85, -1.14)], 0.1)
        m.cyl("Gold", (x, 3.0, -1.75), (x, 3.0, -1.62), 0.18, seg=8)
    m.box("Screen", (0, 6.5, -1.25), (3, 0.65, 0.12))
    for s in (-1, 1):
        m.box("Gold", (s * 1.8, 0, 0), (0.16, 7.8, 2.2))
    m.box("Gold", (0, 7.75, 0.3), (3.8, 0.25, 2.6))
    m.box("Dark", (0, 0.8, -1.34), (2.4, 1, 0.12))
    m.cyl("Gold", (1.95, 3.6, -0.4), (2.25, 3.6, -0.4), 0.3, seg=10)
    m.cyl("Gold", (2.15, 3.6, -0.4), (2.15, 5.6, -0.7), 0.1, seg=6)
    m.lathe("Reel", (2.15, 5.5, -0.7), [(0.05, 0), (0.28, 0.2), (0.28, 0.4), (0.05, 0.6)], 8)
    m.lathe("Screen", (0, 8, 0.3), [(0.5, 0), (0.55, 0.4), (0.3, 0.8), (0.05, 0.9)], 10)
    return m


def card_table():
    """An oval card table, 12 x 8, with six stools round it."""
    m = Model("CardTable")
    m.mat("Wood", rgb(94, 58, 38), "Accent")
    m.mat("Felt", rgb(34, 116, 78), "Accent")
    m.mat("Gold", GOLD, "Metal")
    m.mat("Seat", rgb(168, 48, 62), "Accent")
    m.mat("Card", WHITE, "Paint")
    m.mat("Chip", rgb(206, 60, 60), "Paint")

    def oval(a, b, n=28):
        return [(a * math.cos(math.tau * i / n), b * math.sin(math.tau * i / n)) for i in range(n)]

    m.lathe("Gold", (0, 0, 0), [(2, 0), (2, 0.25), (0.9, 0.6), (0.7, 1.8), (1.3, 2.4)], 16)
    m.prism("Wood", oval(5.8, 4.2), 2.4, 2.75)
    ring = [(x, 2.85, z) for x, z in oval(5.6, 4.0)]
    m.tube("Wood", ring, 0.32, 8, True)
    m.prism("Felt", oval(5.4, 3.8), 2.7, 2.86)
    for x, z, t in ((-2.4, -1.8, 10), (-1.8, -1.7, -8), (2.2, 1.7, 170), (2.8, 1.6, 190), (0.3, 0.2, 40), (-0.6, 0.4, 70)):
        with m.at(move(x, 2.85, z) @ turn_y(t)):
            m.box("Card", (0, 0, 0), (0.5, 0.05, 0.75))
    for x, z, n in ((3.4, -1.4, 5), (3.9, -0.9, 3), (-3.6, 1.2, 4), (-0.2, -1.3, 6)):
        m.cyl("Chip", (x, 2.85, z), (x, 2.85 + 0.09 * n, z), 0.24, seg=10)
    for i in range(6):
        a = math.tau * (i + 0.5) / 6
        x, z = 7.6 * math.cos(a), 6.2 * math.sin(a)
        m.lathe("Gold", (x, 0, z), [(0.8, 0), (0.8, 0.15), (0.2, 0.35), (0.18, 1.7)], 12)
        m.lathe("Seat", (x, 1.7, z), [(0.5, 0), (0.95, 0.1), (1, 0.35), (0.8, 0.55), (0.1, 0.6)], 14)
    return m


def lounge():
    """A villa's living room: sofa facing -Z, coffee table and floor lamp; 14 x 6.6 x 11."""
    m = Model("VillaLounge")
    m.mat("Body", rgb(226, 220, 210), "Accent", 0.18)
    m.mat("Cushion", rgb(94, 140, 156), "Accent", 0.2)
    m.mat("Wood", rgb(92, 62, 42), "Accent", 0.05)
    m.mat("Glass", rgb(170, 206, 214), "Glass")
    m.mat("Gold", GOLD, "Metal")
    m.mat("Lamp", LAMP, "Headlight")
    m.box("Body", (0, 0.4, 4.2), (12, 1.2, 4))
    m.box("Body", (0, 0.6, 5.9), (12, 3.2, 1))
    for s in (-1, 1):
        m.box("Body", (s * 5.7, 0.4, 4.2), (1.2, 2.3, 4.2))
        for z in (2.6, 5.9):
            m.box("Wood", (s * 5.4, 0, z), (0.4, 0.5, 0.4))
        m.box("Cushion", (s * 4, 1.9, 5), (1.7, 1.6, 0.6), turn_x(12))
    for x in (-3.4, 0, 3.4):
        m.box("Body", (x, 1.55, 3.9), (3.2, 0.6, 3.3))
    m.box("Glass", (0, 1.5, -1.6), (7, 0.18, 3))
    m.box("Wood", (0, 0.5, -1.6), (6, 0.2, 2.2))
    for x in (-3.1, 3.1):
        for z in (-2.8, -0.4):
            m.box("Gold", (x, 0, z), (0.2, 1.55, 0.2))
    m.box("Cushion", (1.4, 1.68, -1.6), (1.2, 0.25, 0.9))
    m.lathe("Gold", (-1.4, 1.68, -1.6), [(0.3, 0), (0.45, 0.3), (0.2, 0.7), (0.3, 0.9)], 10)
    m.lathe("Gold", (7.6, 0, 5.2), [(0.9, 0), (0.9, 0.15), (0.12, 0.3), (0.1, 5.2)], 12)
    m.lathe("Lamp", (7.6, 5, 5.2), [(1.1, 0), (0.7, 1.4), (0.6, 1.4)], 14)
    return m


def rope_stand():
    """Two gold posts ten studs apart along x with a draped velvet rope."""
    m = Model("RopeStand")
    m.mat("Gold", GOLD, "Metal")
    m.mat("Rope", rgb(150, 30, 48), "Accent")
    for s in (-1, 1):
        m.lathe("Gold", (s * 5, 0, 0), [(0.75, 0), (0.75, 0.12), (0.3, 0.3), (0.16, 0.5), (0.16, 2.7), (0.3, 2.8), (0.3, 3), (0.12, 3.1), (0.28, 3.35), (0.05, 3.6)], 12)
    m.tube("Rope", [(-5 + i, 2.85 - 0.75 * (1 - ((i - 5) / 5) ** 2), 0) for i in range(11)], 0.17, 8)
    return m


def sculpture(name, kind):
    """A gallery piece on its plinth, 4 x 9."""
    m = Model(name)
    m.mat("Stone", rgb(244, 243, 240), "Concrete", 0.06)
    m.mat("Body", GOLD if kind == "loop" else rgb(84, 150, 170), "Metal", angle=80)
    m.box("Stone", (0, 0, 0), (4, 0.4, 4))
    m.box("Stone", (0, 0.4, 0), (3.6, 2.6, 3.6))
    if kind == "loop":  # a twisted ring
        rings, n = [], 48
        for i in range(n + 1):
            t = math.tau * i / n
            c = (2.1 * math.cos(t), 5.7 + 2.3 * math.sin(t))
            q = t * 1.5
            ring = []
            for k in range(10):
                a = math.tau * k / 10
                u, v = 0.8 * math.cos(a), 0.22 * math.sin(a)
                r, z = u * math.cos(q) - v * math.sin(q), u * math.sin(q) + v * math.cos(q)
                ring.append((c[0] + r * math.cos(t), c[1] + r * math.sin(t), z))
            rings.append(ring)
        m.loft("Body", rings, caps=False)
        m.lathe("Body", (0, 2.9, 0), [(0.9, 0), (0.6, 0.4), (0.3, 0.6)], 14)
    else:  # stacked, turning slabs
        for k in range(9):
            s = 2.6 - k * 0.2
            m.box("Body", (0.12 * math.sin(k), 3 + k * 0.62, 0), (s, 0.5, s * 0.62), turn_y(k * 19))
            m.cyl("Body", (0, 3.4 + k * 0.62, 0), (0, 3.7 + k * 0.62, 0), 0.35, seg=8)
    return m


def car_plinth():
    """A display turntable, 20 across and 0.7 high, with a gold lip and a ring of lights."""
    m = Model("CarPlinth")
    m.mat("Stone", MARBLE, "Concrete")
    m.mat("Dark", rgb(46, 50, 62), "Frame")
    m.mat("Gold", GOLD, "Metal")
    m.mat("Lamp", LAMP, "Headlight")
    m.lathe("Stone", (0, 0, 0), [(10.4, 0), (10.4, 0.3), (10, 0.5), (10, 0.64)], 48)
    m.lathe("Gold", (0, 0.25, 0), [(10.2, 0), (10.55, 0.05), (10.5, 0.22), (10.1, 0.3)], 48)
    m.lathe("Dark", (0, 0.5, 0), [(9.2, 0), (9.2, 0.2)], 48)
    for x, y, z in ring_points(9.6, 0.55, 24):
        m.cyl("Lamp", (x, y, z), (x, y + 0.14, z), 0.2, seg=8)
    return m


def case_plinth():
    """The base of a jeweler's case, 12 x 3, 2.8 high; stretched for other lengths."""
    m = Model("CasePlinth")
    m.mat("Body", rgb(70, 44, 34), "Accent")
    m.mat("Dark", rgb(46, 28, 24), "Accent")
    m.mat("Gold", GOLD, "Metal")
    m.box("Dark", (0, 0, 0), (11.4, 0.5, 2.6))
    m.box("Body", (0, 0.5, 0), (11.8, 2.1, 2.9))
    for i in range(4):
        x = -4.3 + i * 2.87
        for s in (-1, 1):
            m.box("Dark", (x, 0.8, s * 1.46), (2.3, 1.5, 0.12))
            m.box("Gold", (x, 1.45, s * 1.5), (0.5, 0.2, 0.16))
    for x in (-5.8, 5.8):
        for z in (-1.4, 1.4):
            m.box("Gold", (x, 0.4, z), (0.3, 2.3, 0.3))
    m.box("Gold", (0, 2.6, 0), (12.2, 0.2, 3.2))
    return m


SHELLS = [jeweler, vault, gallery, casino, villa_modern, lambda: villa_mediterranean(-1, "VillaTuscan"), lambda: villa_mediterranean(1, "VillaTuscanEast"), villa_deco]
PROPS = [
    lambda: palm("PalmTall", 21, 1.8), lambda: palm("PalmShort", 16, -1.4), planter, arch_gate, jewel, wall_panel, hedge_row, gate_lamp, topiary, bench,
    deco_lamp, pool, slot_machine, card_table, lounge, rope_stand, lambda: sculpture("SculptureLoop", "loop"), lambda: sculpture("SculptureStack", "stack"),
    car_plinth, case_plinth,
]


def main():
    kit.style.reset_scene()
    shells = [make().finish() for make in SHELLS]
    props = [make().finish() for make in PROPS]
    if "preview" in sys.argv:
        out = sys.argv[sys.argv.index("preview") + 1]
        for i, r in enumerate(shells):
            place(r, i * 160, 0, 0)
        x = 0
        wide = {"JouleArch": 60, "JoulePool": 62, "CarPlinth": 24, "CardTable": 18, "VillaLounge": 18, "PalmTall": 18, "PalmShort": 18, "GardenWall": 13, "CasePlinth": 14, "RopeStand": 13}
        spots = {}
        for r in props:
            half = wide.get(r.name, 11) / 2
            x += half
            spots[r.name] = x
            place(r, x, 5 if r.name == "JouleJewel" else 0, 600, 20 if r.name not in ("JouleArch", "JoulePool") else 0)
            x += half
        for i, r in enumerate(shells):
            villa = r.name.startswith("Villa")
            kit.shoot(out, f"j{i}_{r.name}", (i * 160 - 62, 34 if villa else 30, -92), (i * 160, 9 if villa else 14, 0), 32, (1200, 750))
        mid = spots["JouleArch"]
        kit.shoot(out, "p_arch", (mid - 14, 20, 530), (mid, 16, 600), 26, (1400, 700))
        a = spots["JouleJewel"]
        kit.shoot(out, "p_mid", (a + 40, 20, 546), (a + 38, 4, 600), 28, (1600, 700))
        a = spots["JoulePool"]
        kit.shoot(out, "p_pool", (a + 10, 24, 562), (a + 6, 1, 600), 28, (1400, 700))
        a = spots["CardTable"]
        kit.shoot(out, "p_in", (a + 42, 20, 552), (a + 42, 3, 600), 25, (1600, 700))
        kit.reset(shells + props)
    kit.bundle(shells, "JouleShells")
    kit.bundle(props, "JouleProps")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(kit.style.ART_DIR, "joule.blend"))


if __name__ == "__main__":
    main()
