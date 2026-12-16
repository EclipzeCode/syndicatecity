"""The docks: everything DocksDetail.luau puts on the quay, the piers and the industrial lots.

blender --background --python art/blender/docks.py                  # export art/export/bundles/Docks.*
blender --background --python art/blender/docks.py -- preview <dir> # and render them
"""

import importlib
import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402

importlib.reload(kit)
from kit import BLACK, DARK, GLASS, RED, STEEL, TRUNK, WHITE, WOOD, YELLOW, Model, mix, move, place, rgb, turn_x, turn_y, turn_z  # noqa: E402

BLUE = rgb(62, 112, 172)
ORANGE = rgb(232, 112, 52)
CONCRETE = rgb(200, 194, 182)
ROPE = rgb(206, 180, 124)
LAMP = rgb(255, 240, 206)


def ring_points(r, y, n, cx=0.0, cz=0.0, start=0.0):
    return [(cx + r * math.cos(start + math.tau * i / n), y, cz + r * math.sin(start + math.tau * i / n)) for i in range(n)]


def container():
    """8 x 8.6 x 24, its middle at the origin like MapBuilder's container."""
    m = Model("Container")
    m.mat("Body", RED, "Paint")
    m.mat("Steel", STEEL, "Metal")
    y0, y1 = -4.3, 4.3

    def ribs(lo, hi, n, out, dip):  # one zigzag outline per corrugated side
        step, pts = (hi - lo) / n, []
        for i in range(n):
            a = lo + i * step
            pts += [(a, out), (a + step * 0.32, out), (a + step * 0.5, out - dip), (a + step * 0.82, out - dip)]
        return pts + [(hi, out)]

    for side in (-1, 1):
        line = ribs(-11.5, 11.5, 14, 3.86, 0.3)
        m.prism("Body", [(side * u, z) for z, u in line] + [(side * 3.3, 11.5), (side * 3.3, -11.5)], y0 + 0.5, y1 - 0.4)
    line = ribs(-11.5, 11.5, 14, y1 - 0.1, 0.18)
    m.prism("Body", line + [(11.5, 3.7), (-11.5, 3.7)], -3.7, 3.7, "x")
    m.box("Body", (0, y0 + 0.2, 0), (7.4, 0.5, 23))
    for x in (-3.75, 3.75):
        for z in (-11.75, 11.75):
            m.box("Body", (x, y0, z), (0.5, 8.6, 0.5))
            for y in (y0, y1 - 0.5):
                m.box("Steel", (x, y, z), (0.62, 0.5, 0.62))
        m.box("Body", (x, y0, 0), (0.5, 0.6, 23))
        m.box("Body", (x, y1 - 0.45, 0), (0.46, 0.45, 23))
    for z in (-11.75, 11.75):
        m.box("Body", (0, y0, z), (7, 0.6, 0.5))
        m.box("Body", (0, y1 - 0.5, z), (7, 0.5, 0.5))
    m.box("Body", (0, y0 + 0.6, 11.55), (7, 7.5, 0.4))
    for i in range(6):
        m.box("Body", (-2.9 + i * 1.16, y0 + 0.8, 11.8), (0.6, 7.1, 0.2))
    for x in (-1.75, 1.75):  # doors, hinges and lock rods
        m.box("Body", (x, y0 + 0.65, -11.6), (3.4, 7.4, 0.4))
        for y in (1.2, 3.4, 5.6):
            m.box("Body", (x, y0 + y, -11.85), (2.9, 0.3, 0.16))
        for dx in (-0.85, 0.85):
            m.cyl("Steel", (x + dx, y0 + 0.5, -11.9), (x + dx, y1 - 0.4, -11.9), 0.1, seg=6)
            m.box("Steel", (x + dx * 0.7, y0 + 2.9, -11.92), (1.0, 0.22, 0.16))
    return m


def reefer():
    """A white refrigerated container with its cooling unit, underside at the origin."""
    m = Model("Reefer")
    m.mat("Body", WHITE, "Paint")
    m.mat("Steel", STEEL, "Metal")
    m.mat("Dark", DARK, "Frame")
    m.mat("Stripe", BLUE, "Paint")
    m.box("Body", (0, 0.5, 0.2), (7.6, 7.7, 22.8))
    for z in range(-10, 11, 2):
        for s in (-1, 1):
            m.box("Body", (s * 3.84, 0.8, z + 0.3), (0.16, 7, 0.5))
    for s in (-1, 1):
        m.box("Stripe", (s * 3.86, 4.6, 0.2), (0.24, 1.1, 22.6))
    for x in (-3.75, 3.75):
        for z in (-11.75, 11.75):
            m.box("Steel", (x, 0, z), (0.5, 8.5, 0.5))
        m.box("Steel", (x, 0, 0), (0.5, 0.55, 23))
        m.box("Steel", (x, 8.05, 0), (0.5, 0.45, 23))
    for z in (-11.75, 11.75):
        m.box("Steel", (0, 0, z), (7, 0.55, 0.5))
        m.box("Steel", (0, 8.05, z), (7, 0.45, 0.5))
    m.box("Steel", (0, 1.2, -11.5), (6.4, 6.2, 0.6))
    m.box("Dark", (0, 4.3, -11.75), (5.6, 2.6, 0.3))
    for x in (-1.4, 1.4):
        m.cyl("Steel", (x, 5.6, -11.85), (x, 5.6, -12.05), 1.05, seg=16)
        m.cyl("Dark", (x, 5.6, -11.9), (x, 5.6, -12.15), 0.3, seg=8)
    for i in range(5):
        m.box("Dark", (-1.2, 1.7 + i * 0.4, -11.82), (3, 0.16, 0.14))
    m.box("Stripe", (2, 1.9, -11.85), (1.4, 1.8, 0.3))
    return m


def forklift():
    m = Model("Forklift")
    m.mat("Body", YELLOW, "Paint", 0.18)
    m.mat("Dark", DARK, "Frame", 0.06)
    m.mat("Steel", STEEL, "Metal")
    m.mat("Tire", BLACK, "Tire")
    m.mat("Hub", WHITE, "Metal")
    m.mat("Lamp", LAMP, "Headlight")
    m.prism("Body", [(-2.2, 1.0), (3.4, 1.0), (3.4, 3.8), (0.9, 3.8), (0.6, 2.2), (-1.0, 2.2), (-1.4, 3.6), (-2.2, 3.6)], -2.2, 2.2, "x")
    m.prism("Dark", [(3.2, 1.1), (5.0, 1.3), (5.6, 2.2), (5.6, 3.6), (5.0, 4.4), (3.2, 4.4)], -2.15, 2.15, "x")
    m.box("Dark", (0, 3.8, 1.9), (2, 0.5, 2))
    m.box("Dark", (0, 4.2, 2.9), (2, 2, 0.5), turn_x(8))
    m.beam("Dark", (0, 3.4, -1.5), (0, 4.9, -0.7), 0.25)
    m.tube("Dark", [(0.75 * math.cos(t), 5.0 + 0.45 * math.sin(t), -0.6 + 0.6 * math.sin(t)) for t in (math.tau * i / 12 for i in range(12))], 0.1, 6, True)
    for x in (-1.95, 1.95):
        m.beam("Body", (x, 3.5, -1.7), (x * 0.92, 8.2, -0.5), 0.34)
        m.beam("Body", (x, 3.8, 3.9), (x * 0.92, 8.2, 3.2), 0.34)
        m.box("Lamp", (x * 0.72, 7.6, -0.75), (0.7, 0.5, 0.3))
    m.box("Body", (0, 8.1, 1.35), (4.1, 0.3, 4.3))
    for i in range(6):
        m.box("Dark", (0, 8.4, -0.3 + i * 0.68), (3.5, 0.12, 0.28))
    # mast: two rails, cross bars, the ram, the carriage and the forks
    for x in (-1.35, 1.35):
        m.box("Dark", (x, 0.5, -2.6), (0.4, 8.6, 0.65))
        m.box("Steel", (x * 0.72, 0.6, -2.7), (0.3, 8.2, 0.45))
        m.box("Steel", (x * 0.8, 0.3, -5.0), (0.75, 0.22, 4.2))
        m.box("Steel", (x * 0.8, 0.3, -3.1), (0.75, 2.8, 0.3))
    for y in (0.9, 5, 8.6):
        m.box("Dark", (0, y, -2.6), (3, 0.5, 0.5))
    m.cyl("Steel", (0, 0.8, -2.5), (0, 7.6, -2.5), 0.26, seg=10)
    for y in (1.1, 2.6):
        m.box("Dark", (0, y, -3.05), (3.6, 0.5, 0.3))
    for i in range(5):
        m.box("Dark", (-1.4 + i * 0.7, 3.0, -3.05), (0.18, 1.9, 0.2))
    for x in (-2.05, 2.05):
        m.wheel((x, 1.25, -1.2), 1.25, 0.95)
        m.wheel((x, 1.05, 3.7), 1.05, 0.85)
    return m


def pallet_at(m, y, turn, key="Body", x=0.0, z=0.0):
    with m.at(move(x, y, z) @ turn_y(turn)):
        for i in range(6):
            m.box(key, (0, 0.53, -2.2 + i * 0.88), (5, 0.16, 0.62))
        for dx in (-2.2, 0, 2.2):
            m.box("Dark", (dx, 0.14, 0), (0.45, 0.4, 5))
        for dz in (-2.1, 0, 2.1):
            m.box(key, (0, 0, dz), (5, 0.14, 0.6))


def pallets():
    m = Model("Pallets")
    m.mat("Body", WOOD, "Accent")
    m.mat("Dark", TRUNK, "Accent")
    for i, t in enumerate((2, -4, 3, 0, 6, -3)):
        pallet_at(m, i * 0.7, t)
    return m


def goods(name, cartons):
    """A loaded pallet: strapped cartons, or sacks laid crosswise."""
    m = Model(name)
    m.mat("Wood", WOOD, "Accent")
    m.mat("Dark", TRUNK, "Accent")
    m.mat("Body", rgb(202, 170, 126) if cartons else rgb(214, 204, 182), "Accent", 0.1 if cartons else 0.32)
    m.mat("Strap", BLUE if cartons else rgb(82, 142, 92), "Paint")
    pallet_at(m, 0, 0, "Wood")
    if cartons:
        for layer in range(3):
            for i in range(2):
                for j in range(2):
                    if layer == 2 and (i, j) == (1, 0):
                        continue
                    x, y, z = -1.22 + i * 2.44, 0.7 + layer * 1.92, -1.22 + j * 2.44
                    m.box("Body", (x, y, z), (2.36, 1.86, 2.36))
                    m.box("Strap", (x, y + 0.74, z), (2.42, 0.3, 2.42))
    else:
        for layer in range(5):
            for i in range(3):
                if layer == 4 and i == 2:
                    continue
                turn, off = turn_y(90 if layer % 2 else 0), -1.6 + i * 1.6
                x, y, z = (0, 0.7 + layer * 0.95, off) if layer % 2 == 0 else (off, 0.7 + layer * 0.95, 0)
                m.box("Body", (x, y, z), (4.6, 0.98, 1.55), turn)
                m.box("Strap", (x, y + 0.2, z), (0.5, 0.6, 1.6), turn)
    return m


def drums():
    m = Model("Drums")
    m.mat("Body", BLUE, "Paint")
    m.mat("Steel", STEEL, "Metal")
    m.mat("Wood", WOOD, "Accent")
    m.mat("Dark", TRUNK, "Accent")
    prof = [(1.14, 0), (1.22, 0.1), (1.14, 0.24), (1.14, 1.16), (1.24, 1.24), (1.14, 1.32), (1.14, 2.3), (1.24, 2.38), (1.14, 2.46), (1.14, 3.4), (1.22, 3.5), (1.22, 3.62), (1.1, 3.62), (1.08, 3.5)]

    def drum(x, y, z):
        m.lathe("Body", (x, y, z), prof, 18)
        m.cyl("Steel", (x + 0.6, y + 3.46, z), (x + 0.6, y + 3.62, z), 0.2, seg=8)
        m.cyl("Steel", (x - 0.5, y + 3.46, z + 0.4), (x - 0.5, y + 3.6, z + 0.4), 0.12, seg=8)

    pallet_at(m, 0, 0, "Wood", -1.5, 0)
    for x in (-2.75, -0.25):
        for z in (-1.25, 1.25):
            drum(x, 0.7, z)
    drum(2.7, 0, -1.6)
    with m.at(move(3, 1.22, 2.2) @ turn_y(24) @ turn_z(90) @ move(0, -1.8, 0)):  # one on its side
        drum(0, 0, 0)
    return m


def crates(name, spots):
    m = Model(name)
    m.mat("Body", rgb(176, 130, 88), "Accent")
    m.mat("Dark", rgb(118, 82, 54), "Accent")
    for x, y, z, t in spots:
        with m.at(move(x, y, z) @ turn_y(t)):
            m.box("Dark", (0, 0.12, 0), (3.7, 3.76, 3.7))
            for side in range(4):  # planked walls with a frame and a brace
                with m.at(turn_y(90 * side)):
                    for i in range(5):
                        m.box("Body", (0, 0.2 + i * 0.73, -1.88), (3.6, 0.66, 0.14))
                    for dx in (-1.75, 1.75):
                        m.box("Dark", (dx, 0, -1.9), (0.48, 4, 0.24))
                    for dy in (0, 3.56):
                        m.box("Dark", (0, dy, -1.92), (3.1, 0.44, 0.2))
                    m.beam("Dark", (-1.5, 0.45, -1.95), (1.5, 3.55, -1.95), 0.14, 0.4)
            for i in range(5):
                m.box("Body", (-1.52 + i * 0.76, 3.84, 0), (0.68, 0.16, 3.9))
    return m


def pipes():
    m = Model("Pipes")
    m.mat("Body", STEEL, "Metal")
    m.mat("Dark", DARK, "Frame")
    m.mat("Wood", TRUNK, "Accent")
    seg, r, t = 14, 1.35, 0.2
    outline = ((r - t, -12), (r, -12), (r, -11.2), (r + 0.1, -11.1), (r + 0.1, -10.5), (r, -10.4), (r, 12), (r - t, 12), (r - t, -12))
    for layer in range(3):
        n = 4 - layer
        for i in range(n):
            x, y = (i - (n - 1) / 2) * 2.74, 1.85 + layer * 2.37
            m.loft("Body", [[(x + rad * math.cos(math.tau * k / seg), y + rad * math.sin(math.tau * k / seg), z) for k in range(seg)] for rad, z in outline], caps=False)
    for z in (-8, 0, 8):
        m.box("Wood", (0, 0, z), (12.4, 0.5, 0.9))
        for x in (-5.95, 5.95):
            m.box("Dark", (x, 0, z), (0.45, 6.4, 0.6))
    return m


def reel():
    m = Model("CableReel")
    m.mat("Wood", rgb(176, 130, 88), "Accent")
    m.mat("Dark", TRUNK, "Accent")
    m.mat("Body", DARK, "Frame")
    m.mat("Steel", STEEL, "Metal")
    for z in (-2, 2):
        m.cyl("Wood", (0, 3.5, z - 0.25), (0, 3.5, z + 0.25), 3.5, seg=28)
        out = 0.3 if z > 0 else -0.3
        for i in range(4):
            a = math.pi * i / 4
            m.beam("Dark", (-3.1 * math.cos(a), 3.5 - 3.1 * math.sin(a), z + out), (3.1 * math.cos(a), 3.5 + 3.1 * math.sin(a), z + out), 0.14 if i == 2 else 0.14, 0.55)
        m.cyl("Steel", (0, 3.5, z + out * 1.7), (0, 3.5, z), 0.75, seg=14)
    for i in range(9):  # wraps of cable
        z = -1.6 + i * 0.4
        m.tube("Body", [(2.5 * math.cos(t), 3.5 + 2.5 * math.sin(t), z) for t in (math.tau * k / 20 for k in range(20))], 0.23, 6, True)
    m.cyl("Body", (0, 3.5, -1.8), (0, 3.5, 1.8), 2.5, seg=20)
    for s in (-1, 1):  # chocks
        m.prism("Dark", [(s * 1.5, 0), (s * 2.9, 0), (s * 2.9, 1.1)], -2.2, 2.2, "z")
    return m


def tires():
    m = Model("Tires")
    m.mat("Body", rgb(44, 44, 48), "Tire")
    ring = [(0.95, 0.12), (1.25, 0), (1.6, 0), (1.8, 0.2), (1.82, 0.5), (1.8, 0.8), (1.6, 1.0), (1.25, 1.0), (0.95, 0.88), (0.95, 0.12)]

    def tire(x, y, z):
        m.lathe("Body", (x, y, z), ring, 20, closed=False)
        for i in range(20):
            a = math.tau * i / 20
            m.box("Body", (x + 1.8 * math.cos(a), y + 0.22, z + 1.8 * math.sin(a)), (0.2, 0.56, 0.26), turn_y(-math.degrees(a)))

    for x, z, n in ((-2, -0.6, 4), (2, -0.6, 3)):
        for i in range(n):
            tire(x + 0.12 * ((i * 7) % 3 - 1), i * 1.02, z + 0.1 * ((i * 5) % 3 - 1))
    with m.at(move(1.2, 1.95, 2.0) @ turn_x(72)):  # one leaning on the stacks
        tire(0, -0.5, 0)
    return m


def barriers():
    m = Model("Barriers")
    m.mat("Body", CONCRETE, "Concrete", 0.07)
    m.mat("Stripe", ORANGE, "Paint")
    m.mat("Lamp", rgb(255, 190, 70), "Headlight")
    prof = [(-1.25, 0), (1.25, 0), (1.25, 0.5), (0.65, 1.3), (0.42, 3.1), (-0.42, 3.1), (-0.65, 1.3), (-1.25, 0.5)]
    for i in (-1, 0, 1):
        x = i * 8.4
        m.prism("Body", prof, x - 4, x + 4, "x")
        for s in (-1, 1):
            for k in range(4):  # reflective chevrons
                cx = x - 2.9 + k * 1.95
                m.slab("Stripe", [(cx - 0.6, 1.75, s * 0.6), (cx + 0.1, 1.75, s * 0.6), (cx + 0.75, 2.7, s * 0.48), (cx + 0.05, 2.7, s * 0.48)], 0.1)
        m.cyl("Stripe", (x, 3.1, 0), (x, 3.35, 0), 0.4, seg=12)
        m.cyl("Lamp", (x, 3.35, 0), (x, 3.9, 0), 0.34, 0.26, seg=12)
    return m


def dumpster():
    m = Model("Dumpster")
    m.mat("Body", rgb(52, 104, 74), "Paint", 0.06)
    m.mat("Lid", rgb(40, 46, 50), "Frame", 0.08)
    m.mat("Steel", STEEL, "Metal")
    m.mat("Tire", BLACK, "Tire")
    m.prism("Body", [(-2.9, 0.9), (2.9, 0.9), (3.0, 5.0), (-3.0, 4.2)], -5.5, 5.5, "x")
    for x in (-5.4, -2.75, 0, 2.75, 5.4):
        m.beam("Body", (x, 0.95, -3.0), (x, 4.2, -3.1), 0.4, 0.3)
        m.beam("Body", (x, 0.95, 3.0), (x, 5.0, 3.1), 0.4, 0.3)
    m.beam("Body", (-5.7, 4.2, -3.1), (5.7, 4.2, -3.1), 0.4)
    for s in (-1, 1):
        m.beam("Body", (s * 5.6, 4.2, -3.1), (s * 5.6, 5.0, 3.1), 0.4)
        m.box("Steel", (s * 5.7, 2.4, 0), (0.6, 0.8, 4))  # the truck's fork pockets
    for x in (-2.8, 2.8):
        m.slab("Lid", [(x - 2.7, 4.55, -3.4), (x + 2.7, 4.55, -3.4), (x + 2.7, 5.4, 3.3), (x - 2.7, 5.4, 3.3)], 0.28)
        m.box("Steel", (x, 4.5, -3.5), (1.6, 0.16, 0.2))
    for x in (-4.6, 4.6):
        for z in (-2.2, 2.2):
            m.box("Steel", (x, 0.6, z), (0.8, 0.4, 0.8))
            m.cyl("Tire", (x - 0.2, 0.42, z), (x + 0.2, 0.42, z), 0.42, seg=10)
    return m


def office():
    """A site cabin: ribbed walls, shallow roof, steps, a porch light and an air conditioner."""
    m = Model("SiteOffice")
    m.mat("Body", rgb(222, 192, 142), "Paint")
    m.mat("Trim", WHITE, "Frame")
    m.mat("Dark", DARK, "Frame")
    m.mat("Windows", GLASS, "Glass")
    m.mat("WindowsLitA", GLASS, "Glass")
    m.mat("Door", BLUE, "Paint", 0.05)
    m.mat("Steel", STEEL, "Metal")
    m.mat("Lamp", LAMP, "Headlight")
    m.box("Body", (0, 1.2, 1), (25.4, 8.8, 9.4))
    for x in range(-12, 13):
        m.box("Body", (x, 1.6, 5.82), (0.4, 7.9, 0.24))
        if abs(x - 8.6) > 2.2:
            m.box("Body", (x, 1.6, -3.82), (0.4, 2.1 if min(abs(x + 8), abs(x - 1)) < 3.6 else 7.9, 0.24))
    for z in range(-3, 6):
        for s in (-1, 1):
            if s < 0 or abs(z + 0.5 - 1) > 2.6:
                m.box("Body", (s * 12.8, 1.6, z + 0.5), (0.24, 7.9, 0.4))
    for x in (-12.8, 12.8):
        for z in (-3.8, 5.8):
            m.box("Trim", (x, 1, z), (0.7, 9.2, 0.7))
    for z in (-3.8, 5.8):
        m.box("Trim", (0, 1, z), (25, 0.6, 0.5))
        m.box("Trim", (0, 9.6, z), (25, 0.6, 0.6))
    m.prism("Dark", [(-4.6, 10.1), (6.6, 10.1), (6.6, 10.4), (1, 11), (-4.6, 10.4)], -13.5, 13.5, "x")
    for x in (-11, -4, 4, 11):
        m.box("Dark", (x, 0, 1), (1, 1.2, 9.6))
    m.window(-8, 4.4, 6, 3.4, glass="Windows", z=-3.8)
    m.window(1, 4.4, 6, 3.4, glass="WindowsLitA", z=-3.8)
    with m.at(move(12.75, 0, 1) @ turn_y(-90)):
        m.window(0, 4.6, 4.5, 3)
    m.box("Trim", (8.6, 1.2, -3.8), (4.2, 7.7, 0.5))
    m.box("Door", (8.6, 1.3, -4.0), (3.4, 7.1, 0.4))
    m.box("Windows", (8.6, 5.4, -4.15), (1.8, 2, 0.2))
    m.cyl("Steel", (9.9, 4.4, -4.5), (9.9, 4.4, -4.2), 0.2, seg=8)
    for i in range(3):
        m.box("Steel", (8.6, 0.1 + i * 0.4, -6.0 + i * 0.75), (4.4, 0.3, 1.1))
    for s in (-1, 1):
        m.tube("Steel", [(8.6 + s * 2.2, 0, -6.2), (8.6 + s * 2.2, 3.4, -6.2), (8.6 + s * 2.2, 4.3, -4.2)], 0.12, 6)
    m.box("Trim", (8.6, 9.0, -5), (5, 0.25, 2.2))
    m.box("Lamp", (8.6, 8.75, -5), (1.6, 0.25, 0.7))
    m.box("Steel", (-6, 10.5, 2), (4, 1.9, 3))
    m.cyl("Dark", (-6, 12.4, 2), (-6, 12.52, 2), 1.1, seg=14)
    m.cyl("Steel", (10, 10.4, 4), (10, 13.8, 4), 0.1, seg=6)
    return m


def truck():
    """A conventional tractor (nose to -Z) and a ribbed box trailer; Trailer is tinted apart."""
    m = Model("Truck")
    m.mat("Body", RED, "Paint", 0.16)
    m.mat("Trailer", rgb(226, 222, 212), "Paint")
    m.mat("Chrome", rgb(206, 212, 220), "Hubcap", 0.06)
    m.mat("Dark", DARK, "Frame")
    m.mat("Glass", GLASS, "Glass")
    m.mat("Tire", BLACK, "Tire")
    m.mat("Hub", rgb(206, 212, 220), "Metal")
    m.mat("Lamp", LAMP, "Headlight")
    m.mat("Tail", rgb(206, 50, 44), "Paint")
    m.prism("Body", [(-23.2, 2.0), (-17.4, 2.0), (-17.4, 6.5), (-21.4, 6.1), (-23.2, 5.5)], -3.1, 3.1, "x")
    m.prism("Body", [(-18.4, 2.0), (-12.8, 2.0), (-12.8, 11.4), (-14.5, 11.9), (-16.6, 10.8), (-17.4, 9.8), (-18.4, 6.4)], -3.8, 3.8, "x")
    m.slab("Glass", [(-3.3, 6.75, -18.32), (3.3, 6.75, -18.32), (3.05, 9.5, -17.5), (-3.05, 9.5, -17.5)], 0.3)
    m.beam("Dark", (0, 6.75, -18.42), (0, 9.5, -17.6), 0.2, 0.3)
    for s in (-1, 1):
        m.prism("Glass", [(-17.9, 6.8), (-15, 6.8), (-15, 9.4), (-17.2, 9.4)], s * 3.7, s * 3.88, "x")
        m.box("Dark", (s * 3.86, 5.6, -15.5), (0.14, 0.25, 0.9))
        m.beam("Dark", (s * 3.8, 8.6, -18), (s * 4.7, 8.8, -18.4), 0.14)
        m.box("Chrome", (s * 4.8, 7.2, -18.5), (0.35, 2.2, 0.8))
        # fenders, tanks, stacks
        arch = [(-22.9, 2.0), (-22.6, 3.5), (-21.6, 4.3), (-20.2, 4.3), (-19.0, 3.4), (-18.4, 2.0), (-18.8, 2.0), (-19.4, 3.1), (-20.4, 3.75), (-21.4, 3.75), (-22.1, 3.2), (-22.4, 2.0)]
        for a in range(5):  # (in convex pieces, so the collision keeps its shape)
            b = 11 - a
            m.prism("Body", [arch[a], arch[a + 1], arch[b - 1], arch[b]], s * 2.7, s * 4.15, "x")
        m.cyl("Chrome", (s * 3.3, 1.9, -17.6), (s * 3.3, 1.9, -13.6), 0.95, seg=14)
        for z in (-17, -15.6, -14.2):
            m.cyl("Dark", (s * 3.3, 1.9, z - 0.12), (s * 3.3, 1.9, z + 0.12), 1.0, seg=14)
        m.cyl("Chrome", (s * 4.2, 3, -12.3), (s * 4.2, 12.2, -12.3), 0.36, seg=12)
        m.cyl("Dark", (s * 4.2, 5, -12.3), (s * 4.2, 9, -12.3), 0.48, seg=12)
        m.cyl("Chrome", (s * 4.2, 12.1, -12.3), (s * 4.2, 13, -11.9), 0.36, seg=12)
        m.box("Chrome", (s * 2.5, 3.4, -23.15), (1.3, 1.3, 0.3))
        m.box("Lamp", (s * 2.5, 3.6, -23.28), (1.0, 0.9, 0.3))
    m.box("Chrome", (0, 2.6, -23.3), (3.2, 2.9, 0.35))
    for i in range(6):
        m.box("Dark", (-1.25 + i * 0.5, 2.8, -23.45), (0.2, 2.5, 0.12))
    m.box("Chrome", (0, 1.1, -23.6), (7.8, 1.2, 0.7))
    for i in range(5):
        m.box("Lamp", (-2.4 + i * 1.2, 11.5, -15.2), (0.5, 0.35, 0.5))
    m.box("Dark", (0, 1.7, -13.5), (2.9, 0.9, 18))
    m.box("Dark", (0, 2.6, -9.3), (3.4, 0.5, 3.4))
    # trailer: ribbed sides, rails, legs, rear doors
    m.box("Trailer", (0, 3.5, 5), (7.9, 9.2, 33.6))
    for i in range(18):
        for s in (-1, 1):
            m.box("Trailer", (s * 4.0, 4.1, -11 + i * 1.9), (0.22, 8.1, 0.28))
    for s in (-1, 1):
        m.box("Chrome", (s * 4.0, 3.2, 5), (0.35, 0.8, 34))
        m.box("Chrome", (s * 4.0, 12.3, 5), (0.35, 0.5, 34))
        m.box("Dark", (s * 2.6, 0.2, -4), (0.6, 3.2, 0.6))
        m.box("Dark", (s * 2.6, 0, -4), (1.4, 0.25, 1.4))
        m.box("Chrome", (s * 3.8, 3.4, 21.85), (0.4, 9.3, 0.4))
        m.box("Tail", (s * 3, 2.5, 22), (1.2, 0.6, 0.3))
        for dx in (0.9, 2.6):
            m.cyl("Chrome", (s * dx, 3.8, 21.95), (s * dx, 12.2, 21.95), 0.12, seg=6)
        m.box("Dark", (s * 1.75, 6, 21.9), (1.5, 0.25, 0.3))
        m.box("Dark", (s * 2.6, 1.2, 21.7), (0.4, 1.6, 0.4))
    m.box("Dark", (0, 3.7, 21.8), (0.15, 8.8, 0.12))
    m.box("Dark", (0, 2.6, 5), (3.2, 0.9, 33))
    m.box("Dark", (0, 1.0, 21.8), (7.4, 0.5, 0.4))
    for s in (-1, 1):
        m.wheel((s * 3.5, 1.65, -20.7), 1.65, 1.1)
        for z in (-11.4, -7.6, 12.6, 16.6):
            m.wheel((s * 3.1, 1.65, z), 1.65, 1.9)
    return m


def trailer():
    """A parked box trailer, 8 x 11 x 30, Body tintable, underside at the origin."""
    m = Model("ParkedTrailer")
    m.mat("Body", WHITE, "Paint")
    m.mat("Steel", STEEL, "Metal")
    m.mat("Dark", DARK, "Frame")
    m.mat("Tire", BLACK, "Tire")
    m.mat("Hub", STEEL, "Metal")
    m.mat("Tail", rgb(206, 50, 44), "Paint")
    m.box("Body", (0, 2.6, 0), (7.6, 8.2, 29.4))
    for i in range(15):
        for s in (-1, 1):
            m.box("Body", (s * 3.86, 3.2, -13.7 + i * 1.96), (0.22, 7.2, 0.28))
    for s in (-1, 1):
        m.box("Steel", (s * 3.86, 2.3, 0), (0.35, 0.8, 29.8))
        m.box("Steel", (s * 3.86, 10.5, 0), (0.35, 0.5, 29.8))
        m.box("Steel", (s * 3.7, 2.4, 14.75), (0.4, 8.6, 0.4))
        m.box("Steel", (s * 3.7, 2.4, -14.75), (0.4, 8.6, 0.4))
        m.box("Dark", (s * 2.6, 0.1, -9), (0.6, 2.6, 0.6))
        m.box("Dark", (s * 2.6, 0, -9), (1.4, 0.25, 1.4))
        m.box("Tail", (s * 3, 1.7, 14.9), (1.2, 0.5, 0.2))
        for dx in (0.9, 2.5):
            m.cyl("Steel", (s * dx, 2.9, 14.85), (s * dx, 10.4, 14.85), 0.11, seg=6)
        for z in (6.8, 10.6):
            m.wheel((s * 2.9, 1.5, z), 1.5, 1.7)
    m.box("Dark", (0, 2.9, 14.65), (0.15, 7.8, 0.16))
    m.box("Dark", (0, 1.8, 0), (3, 0.9, 28.6))
    return m


def light_mast():
    m = Model("LightMast")
    m.mat("Body", YELLOW, "Paint", 0.12)
    m.mat("Steel", rgb(168, 176, 184), "Metal")
    m.mat("Dark", DARK, "Frame")
    m.mat("Lamp", LAMP, "Headlight")
    m.box("Body", (0, 0, 0), (5, 1.8, 5), taper=0.8)
    m.lathe("Steel", (0, 1.8, 0), [(1.5, 0), (1.5, 0.35), (1.0, 0.5), (0.95, 1), (0.55, 40.6)], 12)
    for x, y, z in ring_points(1.3, 2.1, 8):
        m.cyl("Dark", (x, y, z), (x, y + 0.35, z), 0.14, seg=6)
    m.box("Dark", (0, 3.2, -0.95), (0.9, 1.8, 0.25))
    for i in range(20):
        m.box("Dark", (0, 6 + i * 1.75, 0.85), (1.1, 0.12, 0.12))
    for x in (-0.55, 0.55):
        m.beam("Dark", (x, 5, 0.95), (x, 41, 0.75), 0.12)
    m.lathe("Dark", (0, 41.2, 0), [(0.1, 0), (3.2, 0), (3.2, 0.25), (0.1, 0.25)], 16)
    for y in (42.4, 43.3):
        m.tube("Steel", ring_points(3.1, y, 16), 0.09, 5, True)
    for i in range(8):
        with m.at(turn_y(45 * i)):
            m.box("Steel", (0, 41.4, -3.1), (0.14, 2, 0.14))
            m.box("Dark", (0, 40.4, -3.7), (1.9, 0.9, 1.5), turn_x(28))
            m.box("Lamp", (0, 40.28, -3.75), (1.6, 0.16, 1.2), turn_x(28))
    return m


def traps():
    m = Model("LobsterTraps")
    m.mat("Body", rgb(190, 156, 98), "Accent")
    m.mat("Dark", rgb(70, 108, 98), "Accent")
    m.mat("Rope", ROPE, "Accent")
    m.mat("Buoy", ORANGE, "Paint")
    m.mat("White", WHITE, "Paint")
    arcs = [(1.35 * math.cos(math.pi * i / 8), 0.18 + 1.75 * math.sin(math.pi * i / 8)) for i in range(9)]

    def trap(x, y, z, t):
        with m.at(move(x, y, z) @ turn_y(t)):
            m.box("Body", (0, 0, 0), (2.9, 0.18, 4.6))
            for dz in (-2.15, -0.72, 0.72, 2.15):
                for a, b in zip(arcs, arcs[1:]):
                    m.beam("Body", (*a, dz), (*b, dz), 0.26, 0.2)
            for px, py in arcs:
                m.box("Body", (px, py, 0), (0.2, 0.14, 4.6))
            m.loft("Dark", [[(px * 0.88, 0.16 + (py - 0.18) * 0.9, dz) for px, py in arcs] for dz in (-2.05, 2.05)])

    for row, xs in ((0, (-3.6, -0.4, 2.8)), (1, (-2.1, 1.2)), (2, (-0.5,))):
        for k, x in enumerate(xs):
            trap(x, row * 1.95, 0, (3, -2, 4, -3)[(row + k) % 4])
    m.lathe("Buoy", (4.6, 0, -2.9), [(0.2, 0), (0.75, 0.3), (0.9, 0.9), (0.6, 1.6), (0.3, 1.9)], 14)
    m.lathe("White", (4.6, 0, -2.9), [(0.89, 0.72), (0.94, 0.9), (0.84, 1.2), (0.8, 1.2)], 14)
    m.cyl("Dark", (4.6, 1.8, -2.9), (4.6, 2.8, -2.9), 0.1, seg=6)
    m.tube("Rope", [(4.4 - 0.8 * i, 0.15, -3.1 - 0.5 * math.sin(i * 0.9)) for i in range(9)], 0.14, 6)
    return m


def rope():
    m = Model("RopeCoil")
    m.mat("Body", ROPE, "Accent")
    m.mat("Dark", mix(ROPE, (0.15, 0.1, 0.05), 0.35), "Accent")
    path = []
    for i in range(5 * 22 + 1):
        a, turn = math.tau * i / 22, i / 22
        r = 2.05 + 0.12 * math.sin(turn * 2.1)
        path.append((r * math.cos(a), 0.24 + turn * 0.36, r * math.sin(a)))
    m.tube("Body", path, 0.27, 7)
    m.tube("Dark", [(1.5 * math.cos(math.tau * i / 22), 0.24 + i / 22 * 0.4, 1.5 * math.sin(math.tau * i / 22)) for i in range(3 * 22 + 1)], 0.25, 7)
    m.tube("Body", [(2.1, 0.27, 0), (2.7, 0.27, 0.8), (2.7, 0.27, 1.8), (2.0, 0.27, 2.6), (0.8, 0.27, 2.7)], 0.27, 7)
    return m


def tank():
    """A storage tank, 38 across and 30 tall: plated shell, domed roof with a handrail, a spiral
    stair and the fill pipes. (DocksDetail scales it for other sizes.)"""
    m = Model("StorageTank")
    r, height, seg = 19, 30, 40
    m.mat("Body", WHITE, "Paint")
    m.mat("Band", mix(WHITE, (0, 0, 0), 0.22), "Metal")
    m.mat("Stripe", BLUE, "Paint")
    m.mat("Yellow", YELLOW, "Paint")
    m.mat("Dark", DARK, "Frame")
    m.mat("Steel", STEEL, "Metal")
    m.lathe("Body", (0, 0, 0), [(r, 0), (r, height), (r * 0.7, height + 2), (r * 0.35, height + 3), (0.01, height + 3.4)], seg)
    m.lathe("Band", (0, 0, 0), [(r - 0.2, 0), (r + 0.7, 0), (r + 0.7, 0.8), (r - 0.2, 1)], seg)
    for y in (7.5, 15, 22.5):
        m.lathe("Band", (0, y, 0), [(r - 0.1, -0.16), (r + 0.12, -0.12), (r + 0.12, 0.12), (r - 0.1, 0.16)], seg)
    m.lathe("Band", (0, height, 0), [(r - 0.1, -0.5), (r + 0.5, -0.4), (r + 0.5, 0.2), (r - 0.1, 0.3)], seg)
    m.lathe("Stripe", (0, 17.6, 0), [(r - 0.1, 0), (r + 0.08, 0), (r + 0.08, 2.7), (r - 0.1, 2.7)], seg)
    rail = r - 0.3
    for y in (height + 1.7, height + 3):
        m.tube("Yellow", ring_points(rail, y, seg), 0.12, 5, True)
    for x, y, z in ring_points(rail, height, 20):
        m.cyl("Yellow", (x, y, z), (x, y + 3, z), 0.11, seg=5)
    # the stair wraps from the front (-Z) round the side
    steps, span = int(height / 0.9), 1.9
    inner, outer = [], []
    for i in range(steps + 1):
        a, y = -math.pi / 2 + span * i / steps, 0.5 + height * i / steps
        c, s = math.cos(a), math.sin(a)
        if i < steps:
            m.box("Dark", ((r + 1.35) * c, y, (r + 1.35) * s), (2.3, 0.2, 1.3), turn_y(-math.degrees(a)))
        outer.append(((r + 2.5) * c, y + 2.8, (r + 2.5) * s))
        inner.append(((r + 2.5) * c, y, (r + 2.5) * s))
        if i % 4 == 0:
            m.cyl("Yellow", inner[-1], outer[-1], 0.1, seg=5)
    m.tube("Yellow", outer, 0.13, 5)
    m.tube("Dark", inner, 0.24, 5)
    m.cyl("Steel", (0, height + 3, 0), (0, height + 5, 0), 1, seg=12)
    m.lathe("Dark", (0, height + 5, 0), [(1.6, 0), (1.6, 0.3), (0.3, 1)], 12)
    m.tube("Steel", [(-4, 2.6, -r + 2), (-4, 2.6, -r - 1.6), (-4, 1.9, -r - 2.4), (-4, 0, -r - 2.5)], 0.8, 12)
    m.cyl("Yellow", (-4, 2.6, -r - 1.2), (-4, 2.6, -r - 0.9), 1.3, seg=14)
    m.box("Stripe", (4, 4, -r + 0.05), (3.4, 3.4, 0.7), turn_z(45))
    return m


def bollard():
    m = Model("Bollard")
    m.mat("Body", DARK, "Metal")
    m.mat("Cap", YELLOW, "Paint")
    m.lathe("Body", (0, 0, 0), [(1.5, 0), (1.5, 0.25), (1.2, 0.35), (0.8, 0.6), (0.7, 1.2), (0.75, 1.5)], 18)
    m.lathe("Cap", (0, 1.45, 0), [(0.75, 0), (1.2, 0.15), (1.3, 0.45), (1.15, 0.75), (0.7, 0.95), (0.01, 1)], 18)
    m.cyl("Cap", (-1.5, 1.9, 0), (1.5, 1.9, 0), 0.28, seg=10)
    for x, y, z in ring_points(1.28, 0.2, 6):
        m.cyl("Cap", (x, y, z), (x, y + 0.22, z), 0.13, seg=6)
    return m


def lifebuoy():
    m = Model("Lifebuoy")
    m.mat("Post", WHITE, "Paint", 0.06)
    m.mat("Body", ORANGE, "Paint")
    m.mat("Rope", ROPE, "Accent")
    m.mat("Board", BLUE, "Paint", 0.05)
    m.box("Post", (0, 0, 0), (0.6, 7, 0.6))
    m.box("Board", (0, 3.0, -0.4), (3.8, 3.8, 0.25))
    m.prism("Board", [(-2.4, 6.9), (2.4, 6.9), (0, 8.0)], -1.2, 0.6, "z")
    with m.at(move(0, 4.9, -0.85) @ turn_x(90)):
        m.tube("Body", ring_points(1.2, 0, 24), 0.4, 10, True)
        for i in range(4):
            a = math.tau * i / 4 + 0.4
            m.tube("Post", [(1.2 * math.cos(a + d), 0, 1.2 * math.sin(a + d)) for d in (-0.2, 0, 0.2)], 0.44, 10)
        m.tube("Rope", ring_points(1.68, 0, 24), 0.07, 5, True)
    return m


def pier_lamp():
    m = Model("PierLamp")
    m.mat("Body", DARK, "Metal")
    m.mat("Lamp", rgb(255, 232, 180), "Headlight")
    m.lathe("Body", (0, 0, 0), [(0.75, 0), (0.75, 0.5), (0.5, 0.8), (0.4, 1.6), (0.28, 2), (0.24, 9.4), (0.4, 9.6), (0.4, 9.8)], 12)
    m.tube("Body", [(0, 9.6, 0), (0, 10.8, -0.2), (0, 11.4, -0.9), (0, 11.3, -1.7), (0, 10.9, -1.9)], 0.16, 8)
    m.lathe("Body", (0, 9.9, -1.9), [(1.35, 0), (1.3, 0.2), (0.6, 0.75), (0.3, 1.1)], 16)
    m.lathe("Lamp", (0, 9.2, -1.9), [(0.05, 0), (0.5, 0.15), (0.7, 0.45), (0.7, 0.75)], 12)
    return m


def fender():
    """A tire hung on the quay wall, its face toward +X; the wall is at x -0.7."""
    m = Model("Fender")
    m.mat("Body", BLACK, "Tire")
    m.mat("Chain", STEEL, "Metal")
    with m.at(turn_z(90)):
        m.lathe("Body", (0, -0.7, 0), [(1.3, 0.1), (1.7, 0), (2.2, 0.05), (2.5, 0.35), (2.5, 1.05), (2.2, 1.35), (1.7, 1.4), (1.3, 1.3), (1.3, 0.1)], 22, closed=False)
    for z in (-0.9, 0.9):
        m.beam("Chain", (-0.1, 2.1, z), (-0.7, 3.9, z * 1.5), 0.2)
    return m


def stall():
    m = Model("FishStall")
    m.mat("Wood", rgb(176, 130, 88), "Accent")
    m.mat("Dark", TRUNK, "Accent")
    m.mat("Body", RED, "Accent")
    m.mat("Stripe", rgb(246, 242, 232), "Accent")
    m.mat("Ice", rgb(222, 240, 246), "Concrete")
    m.mat("FishA", rgb(126, 152, 172), "Paint")
    m.mat("FishB", rgb(236, 140, 108), "Paint")
    m.mat("Crate", BLUE, "Paint")
    m.mat("Steel", STEEL, "Metal")
    m.box("Dark", (0, 0, -2), (13.6, 2.9, 3.6))
    for i in range(14):
        m.box("Wood", (-6.5 + i, 0.15, -3.85), (0.9, 2.7, 0.2))
    for s in (-1, 1):
        for i in range(4):
            m.box("Wood", (s * 6.9, 0.15, -3.35 + i * 0.9), (0.2, 2.7, 0.8))
    m.box("Wood", (0, 2.9, -2), (14.4, 0.3, 4.4))
    fish = [(0.0, -1.15), (0.3, -0.5), (0.3, 0.2), (0.1, 0.75), (0.36, 1.2), (0, 1.0), (-0.36, 1.2), (-0.1, 0.75), (-0.3, 0.2), (-0.3, -0.5)]
    for i in range(3):
        with m.at(move(-4.6 + i * 4.6, 3.45, -2) @ turn_x(-10)):  # sloping trays of fish on ice
            m.box("Wood", (0, 0, 0), (4.3, 0.4, 3.7))
            m.box("Ice", (0, 0.3, 0), (3.9, 0.3, 3.3))
            for k in range(5):
                fx, fz = -1.5 + k * 0.75, 0.1 * ((k * 3) % 4 - 1.5)
                m.prism("FishA" if (k + i) % 2 else "FishB", [(fx + u, fz + v) for u, v in fish], 0.6, 0.84)
    for x in (-7, 7):
        for z in (-4, 4):
            m.box("Dark", (x, 0, z), (0.5, 8.7, 0.5))
            m.beam("Dark", (x, 7, z), (x - math.copysign(1.5, x), 8.6, z), 0.3)
    for i in range(8):  # a pitched, striped awning with scalloped ends
        key, x = ("Body" if i % 2 == 0 else "Stripe"), -7.0 + i * 2
        m.slab(key, [(x - 1, 8.3, -5.6), (x + 1, 8.3, -5.6), (x + 1, 10.7, 0.02), (x - 1, 10.7, 0.02)], 0.28)
        m.slab(key, [(x - 1, 10.7, -0.02), (x + 1, 10.7, -0.02), (x + 1, 8.5, 5.2), (x - 1, 8.5, 5.2)], 0.28)
        for z, y in ((-5.6, 8.3), (5.2, 8.5)):
            m.prism(key, [(x - 1, y), (x + 1, y), (x + 1, y - 0.8), (x + 0.6, y - 1.1), (x, y - 1.25), (x - 0.6, y - 1.1), (x - 1, y - 0.8)], z - 0.1, z + 0.1, "z")
    for x, y, z, t in ((4.2, 0, 2.2, 6), (4.4, 1.7, 2.3, -5), (0.4, 0, 2.6, 3)):  # crates of catch
        with m.at(move(x, y, z) @ turn_y(t)):
            for dz in (-1.2, 1.2):
                m.box("Crate", (0, 0.1, dz), (3.6, 1.5, 0.2))
            for dx in (-1.75, 1.75):
                m.box("Crate", (dx, 0.1, 0), (0.2, 1.5, 2.5))
            m.box("Crate", (0, 0, 0), (3.6, 0.2, 2.5))
            m.box("Ice", (0, 0.2, 0), (3.2, 1.0, 2.1))
    return m


def fishing_boat():
    """A trawler, bow to -Z, waterline at the origin."""
    m = Model("FishingBoat")
    m.mat("Body", BLUE, "Paint")
    m.mat("White", WHITE, "Paint")
    m.mat("Red", rgb(150, 50, 46), "Paint")
    m.mat("Deck", rgb(186, 146, 104), "Accent")
    m.mat("Dark", DARK, "Frame")
    m.mat("Glass", GLASS, "Glass")
    m.mat("Steel", STEEL, "Metal")
    m.mat("Net", rgb(64, 128, 116), "Accent")
    m.mat("Buoy", ORANGE, "Paint")
    m.mat("Lamp", LAMP, "Headlight")
    stations = [(15, 4.7, 4.2), (11, 5.4, 4.0), (4, 5.8, 3.9), (-3, 5.7, 4.2), (-9, 4.9, 4.9), (-13.5, 3.3, 5.8), (-16.5, 1.5, 6.6), (-18.2, 0.12, 7.1)]

    def ring(z, w, top, lo, hi, out=0.0):
        rake = max(0, -z - 13) * 0.45
        ys = [lo + (hi - lo) * k / 3 for k in range(4)]

        def half(y):  # flares with height
            t = min(1.0, max(0.0, (y + 3) / (top + 3)))
            return w * (0.55 + 0.45 * t ** 0.6) + out

        def back(y):
            return z + rake * (1 - (y + 3) / (top + 3))

        return [(-half(y), y, back(y)) for y in ys] + [(half(y), y, back(y)) for y in reversed(ys)]

    m.loft("Body", [ring(z, w, t, 0.2, t) for z, w, t in stations])
    m.loft("Red", [ring(z, w, t, -3, 0.5, 0.05) for z, w, t in stations])
    m.loft("White", [ring(z, w, t, t - 0.6, t + 0.15, 0.16) for z, w, t in stations])
    for (z0, w0, t0), (z1, w1, t1) in zip(stations[:-2], stations[1:-1]):
        a, b = w0 - 0.5, w1 - 0.5
        lo0, lo1 = t0 - 0.2, t1 - 0.2
        m.hexa("Deck", [(-a, lo0, z0 - 0.3), (a, lo0, z0 - 0.3), (b, lo1, z1 - 0.3), (-b, lo1, z1 - 0.3), (-a, lo0 + 0.42, z0 - 0.3), (a, lo0 + 0.42, z0 - 0.3), (b, lo1 + 0.42, z1 - 0.3), (-b, lo1 + 0.42, z1 - 0.3)])
    # wheelhouse
    m.prism("White", [(-8, 4.2), (1.5, 4.2), (1.5, 11), (-6.4, 11), (-7.4, 8)], -3.4, 3.4, "x")
    m.box("Body", (0, 11, -2.7), (7.8, 0.5, 10))
    m.slab("Glass", [(-2.9, 8.2, -7.4), (2.9, 8.2, -7.4), (2.9, 10.5, -6.64), (-2.9, 10.5, -6.64)], 0.3)
    for x in (-1, 1):
        m.beam("White", (x, 8.2, -7.45), (x, 10.5, -6.69), 0.25, 0.35)
    for s in (-1, 1):
        for z in (-4.6, -1.6):
            m.box("Glass", (s * 3.4, 8, z), (0.2, 2.2, 2.2))
    m.box("Dark", (0, 4.4, 1.5), (2.2, 5, 0.3))
    m.cyl("Dark", (2.2, 11.4, -0.2), (2.2, 14, -0.2), 0.5, seg=12)
    m.cyl("Steel", (0, 11.4, -3.5), (0, 16.5, -3.5), 0.16, seg=8)
    m.box("Steel", (0, 13.6, -3.5), (3.6, 0.35, 0.5))
    m.cyl("Lamp", (0, 16.5, -3.5), (0, 17, -3.5), 0.3, seg=8)
    # gantry aft with a net drum and boom
    for x in (-3.6, 3.6):
        m.beam("Steel", (x, 4.1, 12.5), (x * 0.72, 13.5, 11.5), 0.45)
    m.beam("Steel", (-2.9, 13.4, 11.5), (2.9, 13.4, 11.5), 0.5)
    m.beam("Steel", (0, 13.4, 11.5), (0, 11.2, 1), 0.3)
    for x in (-1.6, 1.6):
        m.cyl("Dark", (x, 13.2, 11.5), (x, 11.4, 11.5), 0.07, seg=5)
        m.cyl("Buoy", (x, 11.5, 11.5), (x, 10.7, 11.5), 0.4, seg=10)
    m.cyl("Net", (-2.6, 6.4, 8), (2.6, 6.4, 8), 1.6, seg=14)
    for x in (-2.8, 2.8):
        m.cyl("Steel", (x - 0.15, 6.4, 8), (x + 0.15, 6.4, 8), 2.1, seg=16)
        m.box("Dark", (x, 4.1, 8), (0.4, 2.3, 1.4))
    m.lathe("Net", (-2.4, 4, 4.0), [(1.6, 0), (1.7, 0.6), (1.1, 1.2), (0.2, 1.4)], 12)
    m.box("Deck", (2.3, 4.0, 4.0), (2.6, 1.5, 2.6))
    for k in range(4):  # floats along the rail
        for s in (-1, 1):
            m.lathe("Buoy", (s * (6.1 - k * 0.04), 2.4, k * 3.2), [(0.1, 0), (0.5, 0.25), (0.5, 0.9), (0.1, 1.2)], 10)
    path = [(-4.6, 7.4, -9), (-3.1, 8.1, -13.5), (-1.4, 8.9, -16.5), (0, 9.2, -17.9), (1.4, 8.9, -16.5), (3.1, 8.1, -13.5), (4.6, 7.4, -9)]
    m.tube("Steel", path, 0.12, 6)
    for x, y, z in path:
        m.cyl("Steel", (x, y - 2.6, z), (x, y, z), 0.1, seg=5)
    return m


def locomotive():
    """A switcher diesel, its hood toward -Z, standing on the rails."""
    m = Model("Locomotive")
    m.mat("Body", RED, "Paint", 0.16)
    m.mat("Stripe", WHITE, "Paint")
    m.mat("Dark", DARK, "Frame")
    m.mat("Glass", GLASS, "Glass")
    m.mat("Steel", STEEL, "Metal")
    m.mat("Yellow", YELLOW, "Paint")
    m.mat("Lamp", LAMP, "Headlight")
    m.box("Dark", (0, 1.9, 0), (8.6, 1.0, 35))
    m.prism("Body", [(-2.9, 2.9), (2.9, 2.9), (2.9, 8.2), (2.2, 9), (-2.2, 9), (-2.9, 8.2)], -15, 8, "z")
    m.prism("Body", [(-4.2, 2.9), (4.2, 2.9), (4.2, 10.8), (3.2, 12), (-3.2, 12), (-4.2, 10.8)], 8, 15.5, "z")
    m.box("Dark", (0, 11.9, 11.75), (6.4, 0.3, 8.4))
    for s in (-1, 1):
        m.box("Stripe", (s * 2.9, 4.8, -3.5), (0.2, 0.9, 22.6))
        m.box("Stripe", (s * 4.2, 4.8, 11.75), (0.2, 0.9, 7))
        for i in range(9):  # hood doors and louvers
            m.box("Dark", (s * 2.92, 3.1, -13.4 + i * 2.5), (0.2, 5, 0.12))
        for z in (-12, -9.5, -2, 3):
            for k in range(4):
                m.box("Dark", (s * 2.92, 6.3 + k * 0.4, z), (0.2, 0.18, 1.6))
        m.box("Glass", (s * 4.18, 7.4, 11.75), (0.24, 2.9, 4.6))
        m.box("Body", (s * 4.2, 7.3, 11.75), (0.3, 3.1, 0.4))
        m.tube("Yellow", [(s * 4.1, 2.8, -16.6), (s * 4.1, 6, -16.6), (s * 4.1, 6, 6.6), (s * 4.1, 2.8, 6.6)], 0.13, 6)
        for z in (-11, -5.5, 0):
            m.cyl("Yellow", (s * 4.1, 2.8, z), (s * 4.1, 6, z), 0.1, seg=5)
        m.cyl("Steel", (s * 2.4, 1.2, -3.4), (s * 2.4, 1.2, 3.4), 1.0, seg=14)
        for z in (-11.5, 11.5):  # bogies
            m.box("Dark", (s * 3.5, 0.9, z), (0.6, 1.1, 9), taper=0.92)
            for dz in (-2.8, 2.8):
                m.cyl("Steel", (s * 2.6, 1.3, z + dz), (s * 3.2, 1.3, z + dz), 1.3, seg=18)
                m.cyl("Dark", (s * 3.2, 1.3, z + dz), (s * 4.0, 1.3, z + dz), 0.5, seg=10)
    for x in (-2, 2):
        m.box("Glass", (x, 7.8, 15.5), (2.6, 2.5, 0.25))
        m.cyl("Lamp", (x * 0.3, 7.6, -15.25), (x * 0.3, 7.6, -14.9), 0.45, seg=12)
    for k in range(6):
        m.box("Dark", (0, 3.8 + k * 0.45, -15.0), (3.8, 0.22, 0.2))
    for z in (-17.2, 17.2):
        for k in range(8):
            m.box("Yellow" if k % 2 == 0 else "Dark", (-3.7 + k * 1.06, 0.7, z), (1.06, 2.2, 0.5))
        m.box("Steel", (0, 1.2, z * 1.035), (1.1, 0.9, 1.3))
    m.lathe("Dark", (0, 9, -11), [(0.9, 0), (0.8, 1.4), (1.0, 1.6), (1.0, 2), (0.6, 2)], 14)
    m.box("Dark", (0, 8.9, -3), (3, 0.7, 5))
    m.cyl("Steel", (0, 9.5, -3), (0, 9.8, -3), 1.1, seg=14)
    for x, r in ((-1.2, 0.4), (-0.5, 0.35)):
        m.cyl("Steel", (x, 12.4, 9.4), (x, 12.5, 7.6), 0.2, r, seg=8)
    return m


def crane():
    """The ship-to-shore gantry: legs at x ±12, z ±14, the boom out over the water (+X)."""
    m = Model("QuayCrane")
    m.mat("Body", YELLOW, "Paint")
    m.mat("White", WHITE, "Paint", 0.15)
    m.mat("Dark", DARK, "Frame")
    m.mat("Steel", STEEL, "Metal")
    m.mat("Glass", GLASS, "Glass")
    m.mat("Red", RED, "Paint")
    m.mat("Lamp", LAMP, "Headlight")
    for z in (-14, 14):
        for x in (-12, 12):
            m.box("Body", (x, 4, z), (3.2, 66, 3.2), taper=0.86)
            m.box("Dark", (x, 2, z), (4.4, 2.4, 9))  # sill and wheels
            for dz in (-3.2, -1.1, 1.1, 3.2):
                m.cyl("Steel", (x - 0.8, 1.05, z + dz), (x + 0.8, 1.05, z + dz), 1.05, seg=14)
            for k in range(3):
                m.box("Red", (x, 5.5 + k * 2.2, z), (3.36, 1.1, 3.36))
        for y in (18, 42, 66):
            m.beam("Body", (-12, y, z), (12, y, z), 2.2)
        for a, b in (((-12, 19), (12, 41)), ((12, 43), (-12, 65))):
            m.beam("Body", (*a, z), (*b, z), 1.3)
    for x in (-12, 12):
        for y in (42, 67):
            m.beam("Body", (x, y, -14), (x, y, 14), 2.0)
        for z in (-14, 14):
            m.beam("Body", (x, 43, z), (x, 66, 0), 1.1)
    # the boom: a trussed pair of girders from x -35 to 95
    for z in (-3.2, 3.2):
        m.beam("Body", (-35, 70, z), (95, 70, z), 1.5, 2.2)
        m.beam("Body", (-35, 76, z), (88, 76, z), 1.0)
        for i in range(20):
            xa, xb = -35 + i * 6.15, -35 + (i + 1) * 6.15
            ya, yb = (70.6, 75.6) if i % 2 == 0 else (75.6, 70.6)
            m.beam("Body", (xa, ya, z), (xb, yb, z), 0.6)
    for i in range(14):
        x = -34.6 + i * 9.9
        m.beam("Body", (x, 69.6, -3.2), (x, 69.6, 3.2), 0.8)
        if x <= 88:
            m.beam("Body", (x, 76, -3.2), (x, 76, 3.2), 0.6)
    for y in (71.4, 72.6):  # walkway
        m.beam("Steel", (-35, y, -4.9), (95, y, -4.9), 0.14)
    for i in range(27):
        m.box("Steel", (-35 + i * 5, 69.7, -4.9), (0.14, 3, 0.14))
    m.box("Dark", (30, 69.6, -4.4), (130, 0.2, 1.4))
    # the A-frame over it and its stays
    for z in (-5, 5):
        m.beam("Body", (12, 68, z * 2.4), (4, 96, z * 0.5), 1.6)
        m.beam("Body", (-12, 68, z * 2.4), (4, 96, z * 0.5), 1.2)
        for x in (48, 86, -33):
            m.cyl("Steel", (4, 95, z * 0.5), (x, 76, z * 0.62), 0.26, seg=6)
    m.beam("Body", (4, 96, -3), (4, 96, 3), 1.8)
    m.cyl("Lamp", (4, 96.8, 0), (4, 98.2, 0), 0.6, seg=10)
    # machinery house, operator's cab, trolley and spreader on its ropes
    m.box("White", (-24, 76.4, 0), (16, 8, 10))
    m.box("Dark", (-24, 84.3, 0), (16.6, 0.5, 10.6))
    for x in (-28, -24, -20):
        m.box("Glass", (x, 79.6, -5), (2.4, 2.4, 0.3))
    m.prism("White", [(24, 58.5), (30, 58.5), (33, 61.5), (33, 66.5), (24, 66.5)], -2.8, 2.8, "z")
    m.slab("Glass", [(30.2, 58.6, -2.4), (33, 61.4, -2.4), (33, 61.4, 2.4), (30.2, 58.6, 2.4)], 0.3)
    m.box("Glass", (33.0, 61.9, 0), (0.3, 3.8, 4.8))
    for z in (-2.8, 2.8):
        m.box("Glass", (28.6, 61.6, z), (7, 3.4, 0.3))
    m.box("Dark", (28, 66.5, 0), (9, 2.4, 7))
    m.box("Dark", (44, 67.2, 0), (7, 1.7, 8))
    for x in (41.5, 46.5):
        for z in (-3, 3):
            m.cyl("Dark", (x, 67.4, z), (x, 51, z), 0.13, seg=5)
    m.box("Red", (44, 49.6, 0), (5.6, 1.4, 5))
    for s in (-1, 1):
        m.box("Red", (44 + s * 3.4, 49, 0), (0.7, 0.9, 23))
        m.box("Red", (44, 49, s * 11.4), (7.4, 0.9, 0.8))
    for x in (41, 47):
        for z in (-11.4, 11.4):
            m.box("Dark", (x, 47.9, z), (0.6, 1.2, 0.6))
    for k in range(6):  # a zigzag stair up one leg
        y0, y1 = 8 + k * 9.6, 17.6 + k * 9.6
        z0, z1 = (9, 18) if k % 2 == 0 else (18, 9)
        m.beam("Dark", (-15, y0, z0), (-15, y1, z1), 2, 0.25)
        m.beam("Steel", (-16, y0 + 2.8, z0), (-16, y1 + 2.8, z1), 0.14)
        m.box("Dark", (-15, y1 - 0.1, z1 + (1 if z1 > 12 else -1)), (2.6, 0.25, 2.6))
    return m


def freighter():
    """MV Saltline Star: bow to -Z, waterline at the origin, deck 17 up, 52 wide. Amidships the
    side is straight, so the gangway and container bays sit where DocksDetail puts them."""
    m = Model("Freighter")
    m.mat("Body", rgb(34, 58, 92), "Paint")
    m.mat("Red", rgb(150, 50, 46), "Paint")
    m.mat("White", WHITE, "Paint")
    m.mat("Deck", rgb(116, 78, 70), "Roof")
    m.mat("Windows", GLASS, "Glass")
    m.mat("WindowsLitA", GLASS, "Glass")
    m.mat("Steel", STEEL, "Metal")
    m.mat("Dark", DARK, "Frame")
    m.mat("Yellow", YELLOW, "Paint")
    m.mat("Orange", ORANGE, "Paint", 0.2)
    m.mat("Lamp", LAMP, "Headlight")
    # hull sections: (z, half width at deck, at the waterline, deck height, how far the foot trails)
    st = [(146, 24.5, 21, 17, -6), (138, 26, 24.5, 17, -2), (120, 26, 26, 17, 0), (-112, 26, 26, 17, 0), (-122, 25, 23.5, 17.5, 0), (-134, 21, 16.5, 19, 1), (-146, 14, 8, 21, 4), (-155, 7, 2.2, 22.5, 8), (-162, 0.3, 0.15, 24, 13)]

    def section(s, lo, hi, out=0.0):
        z, top, foot, deck, trail = s
        ys = [lo + (hi - lo) * k / 4 for k in range(5)]

        def half(y):
            t = max(0.0, min(1.0, y / deck))
            return (foot + (top - foot) * t ** 1.5) * (1 if y >= 0 else 1 + y * 0.012) + out

        def back(y):
            return z + trail * (1 - max(-0.3, min(1, y / deck)))

        return [(-half(y), y, back(y)) for y in ys] + [(half(y), y, back(y)) for y in reversed(ys)]

    m.loft("Body", [section(s, 2, s[3]) for s in st])
    m.loft("Red", [section(s, -9, 2.1, 0.04) for s in st])
    m.loft("White", [section(s, 13.4, 14.4, 0.35) for s in st])
    for z in range(-105, 120, 15):  # plating seams
        for s in (-1, 1):
            m.box("Body", (s * 26.0, 2.4, z), (0.24, 10.6, 0.3))
    for (z0, w0, _, d0, _), (z1, w1, _, d1, _) in zip(st[:-1], st[1:]):
        a, b = max(w0 - 0.6, 0.1), max(w1 - 0.6, 0.1)
        m.hexa("Deck", [(-a, d0 - 0.5, z0), (a, d0 - 0.5, z0), (b, d1 - 0.5, z1), (-b, d1 - 0.5, z1), (-a, d0 + 0.06, z0), (a, d0 + 0.06, z0), (b, d1 + 0.06, z1), (-b, d1 + 0.06, z1)])
    # bulwark at the bow, rails elsewhere (a gap at z 47 for the gangway)
    for (z0, w0, _, d0, _), (z1, w1, _, d1, _) in zip(st[3:-1], st[4:]):
        for s in (-1, 1):
            xa, xb, i = s * (w0 - 0.2), s * max(w1 - 0.2, 0.7), s * 0.6
            m.hexa("Body", [(xa, d0 - 0.4, z0), (xb, d1 - 0.4, z1), (xb - i, d1 - 0.4, z1 + 0.4), (xa - i, d0 - 0.4, z0), (xa, d0 + 3.4, z0), (xb, d1 + 3.4, z1), (xb - i, d1 + 3.4, z1 + 0.4), (xa - i, d0 + 3.4, z0)])
            m.beam("White", (xa - i / 2, d0 + 3.5, z0), (xb - i / 2, d1 + 3.5, z1), 0.9, 0.3)
    for s, runs in ((-1, ((-112, 41), (53, 145))), (1, ((-112, 145),))):
        for lo, hi in runs:
            for y in (18.6, 19.9):
                m.beam("White", (s * 25.6, y, lo), (s * (25.6 if hi < 140 else 24.2), y, hi), 0.2)
            k = int((hi - lo) / 8)
            for i in range(k + 1):
                z = lo + (hi - lo) * i / k
                m.box("White", (s * (25.6 - (1.4 * (z - lo) / (hi - lo) if hi > 140 else 0)), 17, z), (0.26, 2.9, 0.26))
    # forecastle: windlasses, anchors, foremast
    for s in (-1, 1):
        m.cyl("Steel", (s * 4, 21.6, -137), (s * 8, 21.6, -137), 1.5, seg=14)
        m.box("Dark", (s * 6, 19.3, -137), (5, 1.8, 3))
        m.beam("Dark", (s * 13.2, 14, -146.5), (s * 10.6, 8.5, -144.9), 1)
        m.beam("Dark", (s * 13.2, 9.4, -142.2), (s * 8.4, 8.2, -147.8), 1)
    m.cyl("White", (0, 18, -128), (0, 44, -128), 0.8, 0.4, seg=10)
    m.box("White", (0, 37, -128), (8, 0.6, 0.8))
    m.box("Lamp", (0, 43.6, -128), (1, 1, 1))
    # the house: stepped decks with windows, rails, the bridge and its wings, a funnel, lifeboats
    z0 = 122
    for i, (w, d, y, h) in enumerate(((44, 28, 17, 8), (42, 26, 25, 6.4), (40, 24, 31.4, 6.4), (38, 22, 37.8, 6.4))):
        m.box("White", (0, y, z0), (w, h, d))
        m.box("White", (0, y + h - 0.5, z0), (w + 4, 0.5, d + 4))
        glass, n = ("WindowsLitA" if i % 2 else "Windows"), int(w // 5)
        for k in range(n):
            x = -w / 2 + (k + 0.5) * w / n
            for o in (-1, 1):
                m.box(glass, (x, y + 2.4, z0 + o * d / 2), (2.2, 2.4, 0.3))
                m.box("Steel", (x, y + 2.1, z0 + o * (d / 2 + 0.1)), (2.8, 0.25, 0.5))
        for s in (-1, 1):
            for k in range(4):
                m.box(glass, (s * w / 2, y + 2.4, z0 - d / 2 + (k + 0.5) * d / 4), (0.3, 2.4, 2.2))
            xr, zr, yr = w / 2 + 1.8, d / 2 + 1.8, y + h
            for yy in (1.2, 2.4):
                m.beam("White", (s * xr, yr + yy, z0 - zr), (s * xr, yr + yy, z0 + zr), 0.16)
                m.beam("White", (-xr, yr + yy, z0 + s * zr), (xr, yr + yy, z0 + s * zr), 0.16)
            for k in range(6):
                m.box("White", (s * xr, yr - 0.1, z0 - zr + k * zr / 2.5), (0.2, 2.5, 0.2))
    by = 44.2
    m.prism("White", [(z0 - 13, by), (z0 + 5, by), (z0 + 5, by + 7), (z0 - 12, by + 7), (z0 - 14, by + 3)], -18, 18, "x")
    for s in (-1, 1):
        m.box("White", (s * 22, by - 0.4, z0 - 8), (9, 0.6, 8))
        m.box("White", (s * 22, by, z0 - 11.8), (9, 3.2, 0.4))
        m.box("White", (s * 26.3, by, z0 - 8), (0.4, 3.2, 8))
        m.beam("White", (s * 25, by - 0.6, z0 - 8), (s * 19, by - 6, z0 - 8), 0.8)
        m.box("Windows", (s * 18, by + 3.2, z0 - 3), (0.3, 3, 12))
    for k in range(9):  # the raked bridge windows
        x = -15.6 + k * 3.9
        m.slab("Windows", [(x - 1.6, by + 3.3, z0 - 13.85), (x + 1.6, by + 3.3, z0 - 13.85), (x + 1.6, by + 6.5, z0 - 12.25), (x - 1.6, by + 6.5, z0 - 12.25)], 0.35)
    m.box("Red", (0, by + 7, z0 - 4), (39, 0.7, 20))
    m.lathe("Red", (0, by - 1, z0 + 10), [(5.2, 0), (4.8, 15)], 18)
    m.lathe("White", (0, by + 8, z0 + 10), [(4.8, 0), (5.1, 0.1), (5, 3), (4.7, 3.1)], 18)
    m.lathe("Dark", (0, by + 13.9, z0 + 10), [(4.9, 0), (4.9, 1.8), (3.8, 1.8), (3.8, 0.8)], 18)
    for x in (-1.4, 1.4):
        m.cyl("Dark", (x, by + 14, z0 + 10), (x, by + 17.6, z0 + 10), 0.6, seg=10)
    m.cyl("White", (0, by + 7.6, z0 - 6), (0, by + 20, z0 - 6), 0.6, 0.35, seg=10)
    m.box("White", (0, by + 14, z0 - 6), (10, 0.5, 0.6))
    m.box("Steel", (0, by + 17, z0 - 6.6), (8, 0.9, 0.5))
    m.lathe("White", (6, by + 7.6, z0 + 1), [(0.6, 0), (0.6, 1), (1.6, 2), (1.5, 3.2), (0.4, 3.9)], 14)
    m.lathe("White", (-7, by + 7.6, z0), [(0.6, 0), (0.6, 1), (1.2, 1.8), (1.1, 2.8), (0.3, 3.3)], 14)
    for s in (-1, 1):
        with m.at(move(s * 24.2, 32.6, z0)):
            m.prism("Orange", [(-1.2, 0), (1.2, 0), (2.1, 1.6), (2.0, 3), (1, 4), (-1, 4), (-2.0, 3), (-2.1, 1.6)], -6, 6, "z")
            m.box("Orange", (0, 0.8, 0), (2.6, 2.6, 14.4))
            for z in (-5, 5):
                m.beam("Yellow", (-s * 3.4, -1, z), (0, 5.4, z), 0.5)
        m.box("Lamp", (s * 22, by + 2.4, z0 - 12.1), (1.2, 0.6, 0.4))
    return m


def gangway():
    """A ramp 6 wide and 35 long along z, its walking surface at y 0."""
    m = Model("Gangway")
    m.mat("Body", STEEL, "Metal")
    m.mat("Yellow", YELLOW, "Paint")
    m.box("Body", (0, -0.5, 0), (5.6, 0.5, 35))
    for s in (-1, 1):
        m.box("Body", (s * 2.8, -0.7, 0), (0.4, 1.1, 35))
        for y in (1.6, 3.0):
            m.beam("Yellow", (s * 2.8, y, -17.5), (s * 2.8, y, 17.5), 0.2)
        for i in range(8):
            m.box("Yellow", (s * 2.8, 0, -17.2 + i * 4.91), (0.22, 3, 0.22))
    return m


MODELS = [
    container, reefer, forklift, pallets, lambda: goods("GoodsCartons", True), lambda: goods("GoodsSacks", False), drums,
    lambda: crates("CratesSmall", ((-2.2, 0, 0, 5), (2.2, 0, 0.2, -6), (0.1, 4, 0.1, 9))),
    lambda: crates("CrateOne", ((0, 0, 0, 0),)),
    pipes, reel, tires, barriers, dumpster, office, truck, trailer, light_mast, traps, rope,
    tank, bollard, lifebuoy, pier_lamp, fender, stall, fishing_boat, locomotive, crane, freighter, gangway,
]


def main():
    kit.style.reset_scene()
    roots = [make().finish() for make in MODELS]
    if "preview" in sys.argv:
        out = sys.argv[sys.argv.index("preview") + 1]
        rows = [
            ["Container", "Reefer", "Forklift", "Pallets", "GoodsCartons", "GoodsSacks", "Drums", "CratesSmall", "Pipes", "CableReel"],
            ["Tires", "Barriers", "Dumpster", "SiteOffice", "LobsterTraps", "RopeCoil", "Bollard", "Lifebuoy", "PierLamp", "Fender", "FishStall"],
        ]
        gap = {"Pipes": 18, "Barriers": 32, "SiteOffice": 34, "FishStall": 20, "RopeCoil": 8, "Bollard": 6, "Lifebuoy": 7, "PierLamp": 6, "Fender": 8, "Dumpster": 15}
        by = {r.name: r for r in roots}
        for i, row in enumerate(rows):
            x = 400 * i
            for n in row:
                half = gap.get(n, 12) / 2
                x += half
                place(by[n], x, 4.3 if n == "Container" else (2.5 if n == "Fender" else 0), 0, 25)
                x += half
        for n, x, y, yaw in (("Truck", 800, 0, 50), ("ParkedTrailer", 840, 0, 50), ("FishingBoat", 880, 3, 50), ("Locomotive", 920, 0, 50), ("StorageTank", 975, 0, 0), ("LightMast", 1005, 0, 0), ("QuayCrane", 1300, 0, 0), ("Freighter", 1700, 9, 0), ("Gangway", 1030, 5, 0)):
            place(by[n], x, y, 0, yaw)
        kit.shoot(out, "docks_a", (64, 34, -90), (62, 2, 0), 38)
        kit.shoot(out, "docks_b", (485, 34, -105), (482, 3, 0), 36)
        kit.shoot(out, "docks_c", (890, 40, -110), (905, 10, 0), 28)
        kit.shoot(out, "docks_crane", (1230, 45, -130), (1325, 48, 0), 30)
        kit.shoot(out, "docks_ship", (1550, 70, -260), (1700, 25, -10), 30)
        kit.shoot(out, "docks_stern", (1590, 70, 250), (1700, 30, 90), 34)
        kit.reset(roots)
    kit.bundle(roots, "Docks")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(kit.style.ART_DIR, "docks.blend"))


if __name__ == "__main__":
    main()
