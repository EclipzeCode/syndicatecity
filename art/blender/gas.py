"""Sundial, the island's gas stations: the canopy, the pump island, the shop, the roadside price sign, the
air and water post, and Pinehaven's own timber canopy (see kit.py for the axes and rules).

The canopy stands over two islands 40 apart, each with a pump at either end (z -5.2 and 5.2); the shop is
40 x 24, facing -Z. Signs are flat Faces the map letters. Lamp is what lights up at night.

    blender --background --python art/blender/gas.py                  # export art/export/bundles/GasStations.*
    blender --background --python art/blender/gas.py -- preview <dir> # and render them
"""

import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402
import pinehaven  # noqa: E402
from joule import LAMP  # noqa: E402
from kit import GLASS, Model, move, place, rgb, turn_y  # noqa: E402
from pinehaven import rounded, separate  # noqa: E402

CREAM = rgb(246, 238, 220)
TEAL = rgb(44, 128, 136)
TEAL_DARK = rgb(30, 88, 98)
SUN = rgb(250, 188, 62)
CORAL = rgb(230, 98, 74)
STONE = rgb(176, 170, 160)
STEEL = rgb(176, 184, 194)
INK = rgb(42, 46, 56)
SOFFIT = rgb(226, 222, 210)
TILE = rgb(70, 150, 154)
LEAF = rgb(88, 148, 80)


def mats(m):
    m.mat("Body", CREAM, "Wall")
    m.mat("Teal", TEAL, "Accent")
    m.mat("TealDark", TEAL_DARK, "Accent")
    m.mat("Sun", SUN, "Accent")
    m.mat("Coral", CORAL, "Accent")
    m.mat("Stone", STONE, "Concrete")
    m.mat("Steel", STEEL, "Metal")
    m.mat("Ink", INK, "Frame")
    m.mat("Lamp", LAMP, "Headlight")
    m.mat("Face", TEAL_DARK, "Accent")
    m.mat("Leaves", LEAF, "Leaf")
    m.mat("Soffit", SOFFIT, "Wall")


def sun(m, x, y, z, r, depth=0.5, rays=9, back=True):
    """The brand: half a sun coming up over a line, its rays in two colors. Faces -Z (and +Z if `back`)."""
    lo, hi = z - depth / 2, z + depth / 2
    half = [(x + r * 0.5 * math.cos(math.pi * i / 16), y + r * 0.5 * math.sin(math.pi * i / 16)) for i in range(17)]
    m.prism("Sun", half, lo - 0.12, hi + (0.12 if back else 0), "z")
    for i in range(rays):
        a = math.pi * (i + 0.5) / rays
        w = math.pi / rays * 0.33
        far = r * (1.0 if i % 2 == 0 else 0.82)
        pts = [(r * 0.58, a - w * 1.1), (far, a - w * 0.8), (far, a + w * 0.8), (r * 0.58, a + w * 1.1)]
        m.prism("Coral" if i % 2 else "Sun", [(x + q * math.cos(t), y + q * math.sin(t)) for q, t in pts], lo, hi, "z")


def canopy():
    """60 x 36, its underside at 16.4: a soft-cornered roof in cream over a teal band and a yellow line,
    rising to an arched crest front and back, on two flared pylons."""
    m = Model("FuelCanopy")
    mats(m)
    w, d, r = 60, 36, 5
    # underneath: a pale soffit with recessed panels
    m.prism("Soffit", rounded(w - 1.6, d - 1.6, r - 0.8), 16.4, 17.0)
    for x in (-22.5, -7.5, 7.5, 22.5):
        for z in (-10, 10):
            m.prism("Steel", [(x + a, z + b) for a, b in rounded(8.2, 4.2, 0.8, 3)], 16.2, 16.5)
            m.prism("Lamp", [(x + a, z + b) for a, b in rounded(7.2, 3.2, 0.5, 3)], 16.08, 16.4)
    for x in (-15, 0, 15):
        m.box("Steel", (x, 16.3, 0), (0.25, 0.2, d - 5))
    # the edge, in rings
    m.prism("Teal", rounded(w, d, r), 16.7, 17.75)
    m.prism("Sun", rounded(w + 0.5, d + 0.5, r + 0.25), 17.75, 18.1)
    m.prism("Body", rounded(w + 1.1, d + 1.1, r + 0.55), 18.1, 19.9)
    m.prism("Coral", rounded(w + 1.5, d + 1.5, r + 0.75), 19.9, 20.2)
    m.prism("Body", rounded(w - 1.2, d - 1.2, r - 0.6), 20.2, 20.6)
    # the roof, stepped up to a shallow lantern, with seams, a hatch and a vent
    m.prism("Soffit", rounded(w - 9, d - 9, r - 1.5), 20.6, 21.0)
    m.prism("Steel", rounded(w - 24, d - 22, 3), 21.0, 21.7)
    m.prism("TealDark", rounded(w - 26, d - 24, 2.4), 21.7, 22.0)
    for s in (-1, 1):
        m.lathe("Steel", (s * 22, 21.0, 6), [(0.9, 0), (0.9, 0.7), (1.3, 0.8), (0.3, 1.4)], 14)
    # crests: an arch front and back, the sign under a rising sun
    for s in (-1, 1):
        with m.at(turn_y(0 if s < 0 else 180)):
            z = -d / 2 - 0.75
            arch = [(13.4 * math.cos(math.pi * i / 24), 18.6 + 5.4 * math.sin(math.pi * i / 24)) for i in range(25)]
            m.prism("Body", [(-13.4, 17.3)] + arch[::-1] + [(13.4, 17.3)], z - 0.5, z + 1.5, "z")
            for a, b in zip(arch, arch[1:]):
                m.beam("Coral", (*a, z + 0.4), (*b, z + 0.4), 2.3, 0.5)
            m.prism("Teal", [(-12.7, 16.95), (-12.7, 17.6), (12.7, 17.6), (12.7, 16.95)], z - 0.62, z + 0.6, "z")
            m.box("Face", (0, 17.8, z - 0.62), (17, 2.7, 0.3))
            sun(m, 0, 20.75, z - 0.6, 2.75, 0.3, back=False)
    # the pylons: a waisted slab flaring into the roof, a coral shoe, a yellow fin up each side
    for x in (-20, 20):
        rings = []
        for y, hw, hd in ((0.5, 0.95, 1.7), (3.5, 0.8, 1.35), (9, 0.8, 1.3), (12.5, 1.1, 1.9), (14.8, 2.0, 3.2), (16.5, 3.6, 5.2)):
            rings.append([(x + a, y, b) for a, b in rounded(hw * 2, hd * 2, min(hw, hd) * 0.6, 4)])
        m.loft("Body", rings)
        m.prism("Coral", [(x + a, b) for a, b in rounded(2.5, 4.0, 0.8, 4)], 0.4, 3.0)
        m.prism("Steel", [(x + a, b) for a, b in rounded(2.75, 4.25, 0.9, 4)], 3.0, 3.25)
        for s in (-1, 1):
            m.box("Sun", (x + s * 0.92, 3.25, 0), (0.3, 7.6, 0.5))
            m.box("Steel", (x + s * 1.35, 5.0, 0), (0.12, 2.0, 1.5))  # a notice on each side
            m.box("Coral", (x + s * 1.42, 6.2, 0), (0.1, 0.55, 1.3))
    return m


def nozzle(m, x, y, z, s):
    """A nozzle hung in its cradle on a pump's side (`s`: which way it faces along z), and its hose."""
    m.box("Ink", (x, y - 0.3, z + s * 0.12), (0.72, 1.5, 0.3))
    m.box("Coral", (x, y + 0.35, z + s * 0.42), (0.34, 0.62, 0.42))
    m.beam("Coral", (x, y + 0.5, z + s * 0.5), (x, y + 0.98, z + s * 0.62), 0.26)
    m.beam("Steel", (x, y + 0.2, z + s * 0.42), (x, y - 0.36, z + s * 0.34), 0.16)
    m.beam("Ink", (x, y + 0.36, z + s * 0.78), (x, y + 0.02, z + s * 0.7), 0.12)
    side = 1 if x > 0 else -1
    path = []
    for i in range(13):
        t = i / 12
        path.append((x + side * (0.1 + 1.0 * math.sin(math.pi * t)), y + 0.95 + (6.5 - y) * t - 2.9 * math.sin(math.pi * t), z + s * (0.62 - 0.5 * t)))
    m.tube("Ink", path, 0.11, 7)


def pump(m, z):
    with m.at(move(0, 0.62, z)):
        # the cabinet: a rounded body on a kick plate, a teal belt, a crown over it
        m.prism("Ink", rounded(3.0, 1.9, 0.3, 3), 0, 0.35)
        m.prism("Body", rounded(3.2, 2.1, 0.4, 4), 0.35, 6.3)
        m.prism("Teal", rounded(3.32, 2.22, 0.45, 4), 0.35, 2.1)
        m.prism("Sun", rounded(3.4, 2.3, 0.48, 4), 2.1, 2.28)
        m.prism("Coral", rounded(3.5, 2.4, 0.5, 4), 6.3, 6.6)
        m.prism("Steel", rounded(2.6, 1.2, 0.3, 3), 6.6, 7.0)
        # the topper: a half-sun sign with a rim
        m.prism("Body", [(1.75 * math.cos(math.pi * i / 16), 7.0 + 1.75 * math.sin(math.pi * i / 16)) for i in range(17)], -0.34, 0.34, "z")
        m.prism("Teal", [(1.92 * math.cos(math.pi * i / 16), 6.98 + 1.92 * math.sin(math.pi * i / 16)) for i in range(17)], -0.2, 0.2, "z")
        sun(m, 0, 7.12, 0, 1.45, 0.86, rays=7)
        for s in (-1, 1):
            f = s * 1.05
            # the display, tilted out in a hood, with two rows of figures
            m.box("Ink", (0, 4.55, f), (2.5, 1.5, 0.3))
            m.box("Steel", (0, 6.02, f + s * 0.12), (2.7, 0.14, 0.62))
            for y in (5.36, 4.76):
                m.box("Screen", (0.1, y, f + s * 0.17), (1.9, 0.44, 0.08))
                for k in range(4):
                    m.box("Digits", (-0.42 + k * 0.38, y + 0.1, f + s * 0.22), (0.22, 0.26, 0.06))
            # three grades to press, the card reader with its keys, a receipt slot
            for k, key in enumerate(("Sun", "Coral", "Teal")):
                m.box("Steel", (-0.78 + k * 0.78, 3.5, f + s * 0.02), (0.66, 0.78, 0.14))
                m.box(key, (-0.78 + k * 0.78, 3.6, f + s * 0.08), (0.48, 0.5, 0.14))
            m.box("Ink", (0.62, 2.42, f + s * 0.02), (0.9, 0.9, 0.2))
            m.box("Screen", (0.62, 3.0, f + s * 0.1), (0.66, 0.2, 0.1))
            for i in range(3):
                for j in range(3):
                    m.box("Steel", (0.4 + i * 0.22, 2.5 + j * 0.15, f + s * 0.1), (0.14, 0.09, 0.1))
            m.box("Steel", (-0.62, 2.5, f + s * 0.02), (0.9, 0.62, 0.16))
            m.box("Ink", (-0.62, 2.78, f + s * 0.08), (0.66, 0.1, 0.12))
            # louvers low down
            for k in range(3):
                m.box("TealDark", (0, 0.72 + k * 0.34, f + s * 0.06), (1.9, 0.14, 0.12))
        # nozzles on the two ends, one for each side of the island
        for s in (-1, 1):
            with m.at(turn_y(90)):
                nozzle(m, 0.55, 3.9, s * 1.62, s)


def island():
    """A pump island, 4.4 x 21: two pumps (z -5.2, 5.2), hoops and bollards at the ends, and between them
    a squeegee bucket and a bin. The canopy's pylon comes down through its middle."""
    m = Model("FuelIsland")
    mats(m)
    m.mat("Screen", rgb(28, 58, 62), "Glass")
    m.mat("Digits", rgb(150, 236, 214), "Accent")
    m.prism("Stone", rounded(4.8, 21.4, 2.3, 6), 0, 0.32)
    m.prism("Body", rounded(4.4, 21, 2.1, 6), 0.32, 0.62)
    m.prism("Sun", rounded(4.95, 21.55, 2.36, 6), 0.1, 0.24)
    for s in (-1, 1):
        pump(m, s * 5.2)
        # a hoop guards each end
        z = s * 9.0
        hoop = [(-1.35, 0.6, z), (-1.35, 2.5, z), (-1.05, 3.05, z), (-0.5, 3.3, z), (0.5, 3.3, z), (1.05, 3.05, z), (1.35, 2.5, z), (1.35, 0.6, z)]
        m.tube("Sun", hoop, 0.24, 10)
        for x in (-1.35, 1.35):
            m.lathe("Steel", (x, 0.6, z), [(0.45, 0), (0.45, 0.14), (0.3, 0.2)], 12)
            m.cyl("Ink", (x, 1.4, z), (x, 1.75, z), 0.265, seg=10)
    # the squeegee bucket on its post, and the bin
    m.box("Steel", (0, 0.6, -2.75), (0.3, 3.0, 0.3))
    m.box("Teal", (0, 2.5, -2.75), (1.4, 1.1, 0.95), taper=1.12)
    for x in (-0.35, 0.35):
        m.beam("Ink", (x, 3.0, -2.75), (x * 1.5, 4.7, -2.75), 0.12)
        m.box("Coral", (x * 1.5, 4.6, -2.75), (0.62, 0.16, 0.24))
    m.prism("Teal", [(a, 2.85 + b) for a, b in rounded(1.6, 1.4, 0.35, 3)], 0.6, 3.0)
    m.prism("Steel", [(a, 2.85 + b) for a, b in rounded(1.75, 1.55, 0.4, 3)], 3.0, 3.2)
    m.prism("Ink", [(a, 2.85 + b) for a, b in rounded(0.95, 0.75, 0.3, 3)], 3.2, 3.26)
    return m


def shop():
    """The shop, 40 x 24: a tiled base, a glass front in a deep teal frame under a curved coral eyebrow, a
    round-shouldered crest with the sign, and everything a gas station leaves by its door."""
    m = Model("FuelShop")
    mats(m)
    m.mat("Tile", TILE, "Accent")
    m.mat("WindowsShop", rgb(70, 104, 126), "Glass")
    m.mat("Windows", GLASS, "Glass")
    m.mat("White", rgb(240, 242, 244), "Accent")
    m.mat("Wood", rgb(166, 118, 78), "Wall")
    m.mat("Goods", rgb(214, 128, 84), "Accent")
    w, d, h = 40, 24, 14
    fz = -d / 2
    # walls, on a stone foot
    m.prism("Stone", rounded(w + 1.0, d + 1.0, 2.3, 5), 0, 0.6)
    m.prism("Body", rounded(w, d, 1.8, 5), 0.6, h)
    # tile: a band of small slabs round the sides and back
    m.prism("Tile", rounded(w + 0.4, d + 0.4, 2.0, 5), 0.6, 3.4)
    m.prism("Steel", rounded(w + 0.7, d + 0.7, 2.15, 5), 3.4, 3.62)
    for s in (-1, 1):
        for k in range(12):
            m.box("TealDark", (s * (w / 2 + 0.2), 0.62, -9 + k * 1.7), (0.08, 2.76, 0.07))
    # the crown: a yellow line, a teal band, a coral lip
    m.prism("Sun", rounded(w + 0.5, d + 0.5, 2.05, 5), 11.0, 11.35)
    m.prism("Teal", rounded(w + 1.2, d + 1.2, 2.4, 5), 11.35, 13.3)
    m.prism("Coral", rounded(w + 1.8, d + 1.8, 2.7, 5), 13.3, 13.65)
    m.prism("Body", rounded(w + 0.8, d + 0.8, 2.2, 5), 13.65, 15.2)
    m.prism("Steel", rounded(w + 1.1, d + 1.1, 2.35, 5), 15.2, 15.42)
    # the glass front: x -15..15
    m.box("TealDark", (0, 0.6, fz - 0.15), (31.4, 10.0, 0.9))
    for x0, x1 in ((-15.0, -10.1), (-9.7, -4.8), (4.8, 9.7), (10.1, 15.0)):
        cx, ww = (x0 + x1) / 2, x1 - x0
        m.box("WindowsShop", (cx, 2.3, fz - 0.62), (ww - 0.3, 7.6, 0.3))
        m.box("Tile", (cx, 0.62, fz - 0.7), (ww, 1.55, 0.5))
        m.box("Steel", (cx, 2.12, fz - 0.85), (ww + 0.3, 0.2, 0.8))
        m.box("Steel", (cx, 7.6, fz - 0.8), (ww - 0.3, 0.16, 0.2))
        # shelves of goods against the glass, seen as a frieze low down
        for k in range(6):
            tall = 0.7 + 0.35 * ((k * 5 + int(cx * 3)) % 3)
            m.box(("Goods", "Sun", "White", "Coral")[(k + int(abs(cx))) % 4], (x0 + 0.7 + k * 0.7, 2.32, fz - 0.8), (0.5, tall, 0.12))
    for x in (-15.35, -9.9, -4.55, 4.55, 9.9, 15.35):
        m.box("Steel", (x, 0.6, fz - 0.7), (0.42, 9.6, 0.62))
    m.box("Steel", (0, 9.95, fz - 0.7), (31.1, 0.42, 0.62))
    # posters on the glass
    for x, key in ((-12.6, "Coral"), (7.2, "Sun")):
        m.box("White", (x, 5.0, fz - 0.82), (2.5, 2.4, 0.1))
        m.box(key, (x, 5.9, fz - 0.88), (2.1, 1.3, 0.1))
        m.box("Ink", (x, 5.3, fz - 0.88), (1.6, 0.2, 0.1))
    # double doors, handles and a mat
    for s in (-1, 1):
        m.box("Steel", (s * 2.2, 0.62, fz - 0.62), (4.1, 8.1, 0.34))
        m.box("WindowsShop", (s * 2.2, 1.5, fz - 0.78), (3.2, 6.7, 0.2))
        m.cyl("Sun", (s * 0.62, 3.3, fz - 1.15), (s * 0.62, 6.0, fz - 1.15), 0.12, seg=8)
        for y in (3.5, 5.8):
            m.beam("Sun", (s * 0.62, y, fz - 1.15), (s * 0.62, y, fz - 0.75), 0.12)
    m.box("WindowsShop", (0, 8.85, fz - 0.66), (8.2, 1.0, 0.24))
    m.box("Ink", (0, 0.0, fz - 3.2), (7, 0.16, 3.6))
    # the eyebrow over it all: a curved slab on two thin posts, lamps set in underneath
    def brow(reach, half):
        return [(-half, fz + 0.3)] + [(-half * math.cos(math.pi * i / 20), fz - 1.6 - reach * math.sin(math.pi * i / 20)) for i in range(21)] + [(half, fz + 0.3)]

    m.prism("Coral", brow(5.0, 17.6), 10.35, 11.0)
    m.prism("Sun", brow(5.3, 17.9), 11.0, 11.25)
    m.prism("Soffit", brow(4.6, 17.0), 10.2, 10.35)
    for x in (-10, 0, 10):
        m.lathe("Lamp", (x, 10.02, fz - 3.0), [(0.9, 0), (0.9, 0.2)], 16)
        m.lathe("Steel", (x, 10.08, fz - 3.0), [(1.15, 0), (1.15, 0.14)], 16)
    for x in (-9.5, 9.5):
        m.lathe("Stone", (x, 0, fz - 4.6), [(0.7, 0), (0.7, 0.5), (0.45, 0.6)], 14)
        m.cyl("Steel", (x, 0.5, fz - 4.6), (x, 10.25, fz - 4.6), 0.28, seg=12)
    # the crest: round shoulders, the sign, the sun over it
    z = fz - 1.0
    top = [(11.5 * math.cos(math.pi * i / 24), 15.0 + 4.6 * math.sin(math.pi * i / 24)) for i in range(25)]
    m.prism("Body", [(-11.5, 11.9)] + top[::-1] + [(11.5, 11.9)], z - 0.2, z + 1.8, "z")
    for a, b in zip(top, top[1:]):
        m.beam("Coral", (*a, z + 0.8), (*b, z + 0.8), 2.3, 0.45)
    m.box("Steel", (0, 11.95, z - 0.25), (21.2, 3.5, 0.3))
    m.box("Face", (0, 12.15, z - 0.4), (20.6, 3.1, 0.3))
    sun(m, 0, 15.6, z - 0.3, 3.2, 0.3, back=False)
    # side windows, high up, and a poster frame; a back door with a light
    for s in (-1, 1):
        with m.at(turn_y(90 * s)):
            zz = -w / 2 - 0.05
            for x in (-5.5, 0.5):
                m.box("Steel", (x, 5.5, zz - 0.05), (4.9, 3.8, 0.4))
                m.box("Windows", (x, 5.8, zz - 0.2), (4.3, 3.2, 0.3))
                m.box("Steel", (x, 5.8, zz - 0.34), (0.2, 3.2, 0.2))
                m.box("Body", (x, 5.2, zz - 0.35), (5.4, 0.3, 0.9))
            m.tube("Steel", [(8.2, 0.6, zz - 0.35), (8.2, 13.2, zz - 0.55)], 0.24, 8)
            for y in (2, 6, 10):
                m.box("Steel", (8.2, y, zz - 0.3), (0.8, 0.24, 0.5))
    with m.at(turn_y(180)):
        zz = -d / 2
        m.box("Steel", (-10, 0.6, zz - 0.1), (4.8, 8.4, 0.5))
        m.box("TealDark", (-10, 0.62, zz - 0.25), (4.0, 7.8, 0.45))
        m.box("Steel", (-8.6, 4.2, zz - 0.6), (0.3, 0.7, 0.3))
        m.box("Lamp", (-10, 9.5, zz - 0.4), (1.2, 0.5, 0.6))
        for x in (0, 7):
            m.box("Steel", (x, 6.6, zz - 0.05), (4.4, 2.6, 0.4))
            for k in range(5):
                m.box("Ink", (x, 6.85 + k * 0.46, zz - 0.25), (3.8, 0.2, 0.3))
        # the electric box and its pipe
        m.box("Steel", (12, 3.8, zz - 0.5), (2.2, 3.0, 0.9))
        m.box("Sun", (12, 5.4, zz - 1.0), (0.7, 0.6, 0.1))
        m.cyl("Steel", (12, 6.8, zz - 0.5), (12, 11, zz - 0.5), 0.16, seg=8)
    # on the roof: two units, a dish, vents, a hatch
    m.prism("Stone", rounded(w - 1.4, d - 1.4, 1.4, 4), 13.9, 14.3)
    for x, zz, ww in ((-9, 3, 7), (8, 4, 5.6)):
        m.box("Stone", (x, 14.3, zz), (ww + 0.6, 0.4, 5.0))
        m.box("Steel", (x, 14.7, zz), (ww, 2.6, 4.4))
        for k in range(5):
            m.box("Ink", (x, 15.0 + k * 0.42, zz - 2.2), (ww - 0.9, 0.18, 0.16))
        m.cyl("Ink", (x, 17.3, zz), (x, 17.5, zz), 1.5, seg=18)
        m.cyl("Steel", (x, 17.5, zz), (x, 17.6, zz), 0.4, seg=10)
    m.lathe("Steel", (15.5, 14.3, -2), [(0.5, 0), (0.5, 2.0), (0.9, 2.1), (0.2, 2.8)], 12)
    m.box("Steel", (0, 14.3, 7), (3.2, 0.8, 3.2))
    # --- by the door ---
    # the ice chest
    with m.at(move(-18.2, 0.0, fz - 2.2)):
        m.box("White", (0, 0.3, 0), (4.2, 5.2, 2.6))
        m.box("Ink", (0, 0.0, 0), (4.0, 0.3, 2.4))
        m.box("Teal", (0, 5.5, 0), (4.4, 1.1, 2.8))
        for s in (-1, 1):
            m.box("Steel", (s * 1.02, 0.7, -1.36), (1.9, 4.5, 0.16))
            m.box("WindowsShop", (s * 1.02, 2.1, -1.44), (1.5, 2.7, 0.1))
            m.box("Ink", (s * 0.28, 2.6, -1.56), (0.16, 1.2, 0.2))
        for k in range(4):  # icicles on its sign
            m.box("White", (-1.4 + k * 0.95, 5.45 - (k % 2) * 0.2, -1.42), (0.5, 0.8 + (k % 2) * 0.2, 0.12))
    # the propane cage
    with m.at(move(18.4, 0.0, fz - 2.2)):
        m.box("Stone", (0, 0, 0), (4.4, 0.4, 2.8))
        for x in (-2.1, 2.1):
            for zz in (-1.3, 1.3):
                m.box("Sun", (x, 0.4, zz), (0.24, 6.0, 0.24))
        for y in (0.4, 3.2, 6.2):
            for zz in (-1.3, 1.3):
                m.box("Sun", (0, y, zz), (4.2, 0.22, 0.2))
            for x in (-2.1, 2.1):
                m.box("Sun", (x, y, 0), (0.2, 0.22, 2.6))
        m.box("Coral", (0, 6.42, 0), (4.6, 0.3, 3.0))
        for k in range(9):
            m.box("Steel", (-1.72 + k * 0.43, 0.5, -1.3), (0.07, 5.7, 0.07))
        for y in (0.4, 3.4):
            for x in (-1.2, 0.1, 1.3):
                m.lathe("White", (x, y, 0.1), [(0.42, 0), (0.56, 0.25), (0.56, 1.35), (0.25, 1.7)], 12)
                m.lathe("Coral", (x, y + 1.7, 0.1), [(0.24, 0), (0.24, 0.34)], 8)
    # a paper box and a bench
    with m.at(move(-13.6, 0, fz - 2.6)):
        m.box("Steel", (0, 0, 0), (0.4, 1.4, 0.4))
        m.box("Coral", (0, 1.4, 0), (1.7, 2.6, 1.4))
        m.box("WindowsShop", (0, 2.6, -0.72), (1.2, 1.0, 0.1))
        m.box("White", (0, 2.7, -0.76), (0.9, 0.7, 0.08))
    with m.at(move(12.6, 0, fz - 2.4)):
        for x in (-1.9, 1.9):
            m.box("Ink", (x, 0, 0), (0.24, 1.7, 1.4))
            m.beam("Ink", (x, 1.6, 0.62), (x, 3.5, 0.95), 0.2)
        for k in range(3):
            m.box("Wood", (0, 1.7, -0.5 + k * 0.5), (5.0, 0.2, 0.42))
        for k in range(2):
            m.box("Wood", (0, 2.4 + k * 0.62, 0.72 + k * 0.11), (5.0, 0.48, 0.18))
    # planters at the corners of the glass
    for x in (-6.9, 6.9):
        with m.at(move(x, 0, fz - 2.2)):
            m.prism("Stone", rounded(4.2, 1.9, 0.6, 4), 0, 1.4)
            m.prism("Body", rounded(4.5, 2.2, 0.7, 4), 1.4, 1.7)
            for k in range(5):
                m.lathe("Leaves", (-1.5 + k * 0.75, 1.6, (k % 2) * 0.4 - 0.2), [(0.3, 0), (0.62, 0.35), (0.5, 0.95), (0.1, 1.3)], 8)
                m.lathe(("Sun", "Coral")[k % 2], (-1.5 + k * 0.75, 2.75, (k % 2) * 0.4 - 0.4), [(0.08, 0), (0.24, 0.14), (0.06, 0.34)], 6)
    # bollards along the curb
    for x in (-15.5, -5.2, 5.2, 15.5):
        m.lathe("Sun", (x, 0, fz - 6.8), [(0.42, 0), (0.42, 2.7), (0.3, 2.95), (0.05, 3.05)], 14)
        for y in (1.1, 1.9):
            m.lathe("Ink", (x, y, fz - 6.8), [(0.44, 0), (0.44, 0.34)], 14)
    return m


def price_sign():
    """The roadside sign, 27 tall, the same both ways: a sun on a boomerang mast, the name, and a board of
    three prices (Price1 to Price3, which the map writes on), over a stone bed."""
    m = Model("FuelSign")
    mats(m)
    for key in ("Price1", "Price2", "Price3"):
        m.mat(key, INK, "Accent")
    m.prism("Stone", rounded(12, 5, 1.6, 5), 0, 1.5)
    m.prism("Body", rounded(12.5, 5.5, 1.8, 5), 1.5, 1.85)
    for k in range(11):
        x = -5.0 + k
        zz = (1.35 if k % 2 else -1.35)
        m.lathe("Leaves", (x, 1.7, zz), [(0.35, 0), (0.85, 0.45), (0.65, 1.2), (0.1, 1.6)], 9)
        m.lathe("Coral" if k % 3 else "Sun", (x + 0.15, 3.05, zz * 1.2), [(0.1, 0), (0.32, 0.2), (0.06, 0.46)], 6)
    # two masts, one straight, one raked, tied together
    m.prism("Teal", [(-5.2, 1.6), (-3.9, 1.6), (-3.9, 24.6), (-4.9, 25.4), (-5.2, 25.0)], -0.75, 0.75, "z")
    m.prism("Coral", [(2.8, 1.6), (4.1, 1.6), (5.4, 21.2), (4.2, 21.2)], -0.6, 0.6, "z")
    # the name, in a soft-cornered cabinet, then the prices under it
    m.prism("Body", [(x, 17.6 + y) for x, y in rounded(15.6, 5.2, 1.7, 5)], -1.15, 1.15, "z")
    m.prism("Sun", [(x, 17.6 + y) for x, y in rounded(16.2, 5.8, 1.95, 5)], -0.85, 0.85, "z")
    m.box("Face", (0, 15.75, 0), (13.8, 3.7, 2.7))
    m.prism("Body", [(x, 9.2 + y) for x, y in rounded(10.8, 10.0, 1.0, 4)], -0.95, 0.95, "z")
    m.prism("Teal", [(x, 9.2 + y) for x, y in rounded(11.3, 10.5, 1.2, 4)], -0.7, 0.7, "z")
    for i, key in enumerate(("Price1", "Price2", "Price3")):
        y = 11.25 - i * 3.05
        m.box(key, (0, y, 0), (9.6, 2.5, 2.2))
        for s in (-1, 1):
            m.box(("Sun", "Coral", "Teal")[i], (-0.0, y - 0.24, s * 1.0), (9.6, 0.16, 0.24))
    # the sun over it
    sun(m, 1.9, 20.45, 0, 5.6, 0.7, rays=11)
    # two lamps on arms over the board
    for s in (-1, 1):
        for x in (-4.5, 4.5):
            m.tube("Steel", [(x, 20.1, s * 0.6), (x, 21.0, s * 1.6), (x, 21.0, s * 2.6)], 0.11, 6)
            m.lathe("Steel", (x, 20.5, s * 2.75), [(0.62, 0), (0.5, 0.35), (0.15, 0.65)], 12)
            m.lathe("Lamp", (x, 20.4, s * 2.75), [(0.5, 0), (0.5, 0.12)], 12)
    return m


def air_post():
    """Air and water, by the edge of the lot: a stout little machine with a gauge and a coiled hose."""
    m = Model("FuelAir")
    mats(m)
    m.prism("Stone", rounded(6, 3.4, 1.0, 4), 0, 0.5)
    with m.at(move(-1.2, 0.5, 0)):
        m.prism("Teal", rounded(2.0, 1.7, 0.4, 4), 0, 2.2)
        m.prism("Body", rounded(2.1, 1.8, 0.42, 4), 2.2, 4.9)
        m.prism("Coral", rounded(2.3, 2.0, 0.5, 4), 4.9, 5.2)
        for s in (-1, 1):
            m.cyl("Steel", (0, 6.2, 0), (0, 6.2, s * 0.42), 1.05, seg=24)
            m.cyl("Body", (0, 6.2, s * 0.36), (0, 6.2, s * 0.48), 0.86, seg=24)
            m.beam("Coral", (0, 6.2, s * 0.52), (0.42, 6.72, s * 0.52), 0.1)
            m.cyl("Ink", (0, 6.2, s * 0.46), (0, 6.2, s * 0.58), 0.14, seg=10)
            m.box("Ink", (0, 3.2, s * 0.9), (1.2, 0.9, 0.16))
            m.box("Sun", (0, 2.6, s * 0.92), (1.2, 0.3, 0.14))
        # the hose, wound on a peg
        for k in range(3):
            m.tube("Ink", [(1.25 + k * 0.19, 3.3 + 1.05 * math.cos(math.tau * i / 18), 0.95 * math.sin(math.tau * i / 18)) for i in range(18)], 0.12, 6, loop=True)
        m.cyl("Steel", (0.9, 4.1, 0), (2.0, 4.1, 0), 0.18, seg=10)
    with m.at(move(1.6, 0.5, 0)):
        m.lathe("Steel", (0, 0, 0), [(0.7, 0), (0.7, 0.2), (0.2, 0.3), (0.2, 3.6)], 14)
        m.tube("Steel", [(0, 3.5, 0), (0, 4.0, 0), (0, 4.2, -0.3), (0, 4.1, -0.8), (0, 3.7, -0.9)], 0.16, 8)
        m.lathe("Coral", (0, 4.15, 0), [(0.36, 0), (0.36, 0.16)], 8)
        m.prism("Teal", rounded(1.5, 1.5, 0.5, 4), 0, 0.9)
    return m


def town_canopy():
    """Pinehaven's own, 56 x 27, its underside at 15: a shingled hip roof with a lantern, on stone-footed
    timber posts. The posts stand on the islands (x -18 and 18)."""
    m = Model("FuelCanopyTown")
    mats(m)
    m.mat("Roof", pinehaven.PINE_ROOF, "Roof")
    m.mat("RoofLight", rgb(74, 116, 98), "Roof")
    m.mat("Beam", pinehaven.BEAM, "Wall")
    m.mat("Plank", pinehaven.PLANK, "Wall")
    m.mat("StoneDark", pinehaven.STONE_DARK, "Concrete")
    w, d = 56, 27
    m.box("Plank", (0, 15.0, 0), (w - 1.4, 0.5, d - 1.4))
    for k in range(13):
        m.box("Beam", (-24.6 + k * 4.1, 14.86, 0), (0.3, 0.3, d - 2.4))
    for x in (-18, -6, 6, 18):
        for z in (-7.5, 7.5):
            m.box("Beam", (x, 14.5, z), (6.2, 0.5, 3.0))
            m.box("Lamp", (x, 14.38, z), (5.2, 0.2, 2.2))
    # a cream fascia with a green line and brackets' ends
    for s in (-1, 1):
        m.box("Body", (0, 14.9, s * (d / 2 - 0.4)), (w, 2.0, 0.8))
        m.box("Body", (s * (w / 2 - 0.4), 14.9, 0), (0.8, 2.0, d - 1.6))
        m.box("Teal", (0, 15.35, s * (d / 2 + 0.02)), (w + 0.2, 0.5, 0.3))
        m.box("Teal", (s * (w / 2 + 0.02), 15.35, 0), (0.3, 0.5, d + 0.2))
    # shingles: courses of the hip, each a thin frustum a little over the one above
    n, rise = 9, 6.6
    hw, hd = w / 2 + 1.6, d / 2 + 1.6
    ridge = hw - hd
    for k in range(n):
        t0, t1 = k / n, (k + 1) / n
        a0, a1 = hd * (1 - t0), max(hd * (1 - t1), 0.3)
        y0 = 16.9 + rise * t0
        low = [(-(ridge + a0), y0, -a0), (ridge + a0, y0, -a0), (ridge + a0, y0, a0), (-(ridge + a0), y0, a0)]
        a0i = a0 - 0.12
        mid = [(-(ridge + a0i), y0 + 0.34, -a0i), (ridge + a0i, y0 + 0.34, -a0i), (ridge + a0i, y0 + 0.34, a0i), (-(ridge + a0i), y0 + 0.34, a0i)]
        top = [(-(ridge + a1), y0 + rise / n + 0.1, -a1), (ridge + a1, y0 + rise / n + 0.1, -a1), (ridge + a1, y0 + rise / n + 0.1, a1), (-(ridge + a1), y0 + rise / n + 0.1, a1)]
        m.loft("Roof" if k % 2 else "RoofLight", [low, mid, top])
    m.box("Beam", (0, 23.3, 0), (ridge * 2 + 1.6, 0.6, 1.0))
    # the lantern on the ridge
    m.box("Body", (0, 21.6, 0), (6, 4.4, 5))
    for s in (-1, 1):
        for k in range(5):
            m.box("Beam", (0, 23.0 + k * 0.5, s * 2.5), (4.6, 0.22, 0.24))
    m.hexa("Roof", [(-3.9, 26.0, -3.4), (3.9, 26.0, -3.4), (3.9, 26.0, 3.4), (-3.9, 26.0, 3.4), (-1.0, 28.4, -0.2), (1.0, 28.4, -0.2), (1.0, 28.4, 0.2), (-1.0, 28.4, 0.2)])
    m.lathe("Sun", (0, 28.3, 0), [(0.25, 0), (0.45, 0.4), (0.15, 0.8), (0.05, 2.0)], 10)
    # gables front and back with the sign
    for s in (-1, 1):
        with m.at(turn_y(0 if s < 0 else 180)):
            z = -d / 2 - 1.9
            m.prism("Body", [(-9, 16.2), (9, 16.2), (9, 18.4), (0, 22.6), (-9, 18.4)], z, z + 6.0, "z")
            for q in (-1, 1):
                m.slab("Roof", [(q * 10.2, 17.95, z - 0.8), (0, 22.7, z - 0.8), (0, 22.7, z + 9.0), (q * 10.2, 17.95, z + 9.0)], 0.5)
                m.beam("Beam", (q * 9.6, 17.85, z - 0.35), (0, 22.3, z - 0.35), 0.6, 0.7)
            m.box("Face", (0, 16.6, z - 0.15), (15.6, 2.3, 0.4))
            m.box("Beam", (0, 16.2, z - 0.2), (17, 0.35, 0.6))
            sun(m, 0, 19.3, z - 0.1, 1.9, 0.4, rays=7, back=False)
    # posts: stone feet, square timber, knee braces
    for x in (-18, 18):
        m.box("StoneDark", (x, 0.4, 0), (2.8, 0.5, 2.8))
        m.box("Stone", (x, 0.9, 0), (2.4, 2.9, 2.4), taper=0.86)
        m.box("StoneDark", (x, 3.8, 0), (2.5, 0.35, 2.5))
        m.box("Beam", (x, 4.1, 0), (1.35, 10.8, 1.35))
        for s in (-1, 1):
            m.beam("Beam", (x, 10.4, 0), (x + s * 4.6, 14.8, 0), 0.75)
            m.beam("Beam", (x, 10.4, 0), (x, 14.8, s * 4.6), 0.75)
        m.box("Beam", (x, 14.2, 0), (11, 0.7, 1.1))
    return m


MODELS = [canopy, island, shop, price_sign, air_post, town_canopy]


def main():
    kit.style.reset_scene()
    roots = [make().finish() for make in MODELS]
    for r in roots:
        separate(r)
    if "preview" in sys.argv:
        out = sys.argv[sys.argv.index("preview") + 1]
        by = {r.name: r for r in roots}
        place(by["FuelShop"], 0, 0, 50)
        place(by["FuelSign"], -44, 0, -16, 0)
        place(by["FuelAir"], 34, 0, 30)
        place(by["FuelCanopyTown"], 160, 0, 0)
        kit.shoot(out, "island", (7.5, 6.5, -13), (0, 3.6, 0), 30, (1500, 1000))
        place(by["FuelIsland"], -20, 0, 0)
        kit.shoot(out, "front", (-48, 14, -66), (-2, 9, 12), 30, (1700, 900))
        kit.shoot(out, "shop", (17, 9, 12), (0, 8, 40), 24, (1700, 1000))
        kit.shoot(out, "back", (52, 30, 100), (0, 8, 40), 30, (1500, 900))
        kit.shoot(out, "under", (4, 5, -26), (-16, 12, 6), 22, (1500, 900))
        kit.shoot(out, "sign", (-34, 9, -52), (-44, 13, -16), 30, (1000, 1200))
        kit.shoot(out, "air", (39, 5.5, 20), (34, 3.4, 30), 34, (1000, 900))
        kit.shoot(out, "town", (118, 22, -50), (160, 12, 0), 32, (1500, 900))
        kit.reset(roots)
    kit.bundle(roots, "GasStations")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(kit.style.ART_DIR, "gas.blend"))


if __name__ == "__main__":
    main()
