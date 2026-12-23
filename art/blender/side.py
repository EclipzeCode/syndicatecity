"""Jobs on the side: the freight train and its line, the way in and out of the smuggling routes, a crate
that fell off a truck, and what's in the vault under the casino.

One FBX, art/export/bundles/Side.fbx, its parts named <Model>_<Part>, and a manifest beside it for
MeshImporter.adoptStreet. Everything stands on the ground (the train's cars on the top of the ballast) with
its front toward -Z; the names are what Server/Vehicles/SideProps and VaultRooms ask for.

    blender --background --python art/blender/side.py -- [preview <folder>]
"""

import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402
from kit import Model, rgb  # noqa: E402

DARK, STEEL, GOLD = rgb(46, 48, 58), rgb(166, 172, 184), rgb(240, 186, 76)
WOOD, WOOD_DARK, CREAM = rgb(186, 136, 92), rgb(122, 84, 58), rgb(236, 230, 214)
RED, NAVY, TEAL, ROCK = rgb(206, 78, 66), rgb(62, 84, 122), rgb(70, 150, 150), rgb(132, 134, 142)
STONE, GLASS = rgb(186, 180, 170), rgb(140, 200, 230)


def rod(m, mat, at, r, long, axis="y", seg=16):
    """A cylinder with its middle at `at`."""
    half = {"x": (long / 2, 0, 0), "y": (0, long / 2, 0), "z": (0, 0, long / 2)}[axis]
    m.cyl(mat, [a - h for a, h in zip(at, half)], [a + h for a, h in zip(at, half)], r, seg=seg)


def boulder(m, mat, at, size, seed, steps=5):
    """A rough block of rock: a tapering stack of uneven rings."""
    import random

    rng = random.Random(seed)
    (x, y, z), (w, h, d) = at, size
    n = 10
    push = [rng.uniform(0.9, 1.0) for _ in range(n)]
    rings = []
    for k in range(steps + 1):
        t = k / steps
        shrink = 1 - 0.22 * t ** 1.6 - (0.16 if k == steps else 0)
        ring = []
        for i in range(n):
            a = math.tau * (i + 0.5) / n
            # (a square's outline with its corners knocked off)
            c, s = math.cos(a), math.sin(a)
            q = 1 / max(abs(c), abs(s)) * (0.9 if abs(abs(c) - abs(s)) < 0.3 else 1)
            j = push[i] * rng.uniform(0.95, 1.0) * shrink
            ring.append((x + c * q * w / 2 * j, y + h * t, z + s * q * d / 2 * j))
        rings.append(ring)
    m.loft(mat, rings)


# --- the line ---------------------------------------------------------------------------------------

def track():
    m = Model("SideTrack")
    m.mat("Gravel", rgb(150, 142, 134), "Wall", angle=30)
    m.mat("Sleeper", WOOD_DARK, "Trim", angle=30)
    m.mat("Rail", STEEL, "Metal", angle=30)
    m.prism("Gravel", [(-6.4, -2.6), (6.4, -2.6), (6.4, -0.7), (5.0, 0), (-5.0, 0), (-6.4, -0.7)], -20, 20, "z")
    for i in range(8):
        z = -17.5 + i * 5
        m.box("Sleeper", (0, 0, z), (8.6, 0.24, 1.5))
        for s in (-1, 1):
            m.box("Rail", (s * 2.6, 0.24, z), (1.1, 0.08, 0.9))
    for s in (-1, 1):
        x = s * 2.6
        m.prism("Rail", [(x - 0.32, 0.32), (x + 0.32, 0.32), (x + 0.1, 0.38), (x + 0.1, 0.48), (x + 0.2, 0.5), (x + 0.2, 0.6), (x - 0.2, 0.6), (x - 0.2, 0.5), (x - 0.1, 0.48), (x - 0.1, 0.38)], -20, 20, "z")
    return m


def mouth():
    """48 deep, its opening at z = -24 and closed at the back."""
    m = Model("SideMouth")
    m.mat("Rock", ROCK, "Wall", bevel=0.25, angle=30)
    m.mat("Stone", STONE, "Trim", bevel=0.12, angle=30)
    m.mat("Dark", rgb(24, 24, 30), "Trim", angle=30)
    m.mat("Grass", rgb(112, 168, 82), "Wall", bevel=0.2, angle=40)
    for s in (-1, 1):
        for i in range(3):
            boulder(m, "Rock", (s * (13.8 + 0.6 * (i % 2)), -2, -13.5 + i * 15), (13.4, 21 - i * 1.2, 16), 10 + i + (5 if s > 0 else 0))
        # the lining, clear of the rock
        m.box("Dark", (s * 6.95, -1.4, 0), (0.5, 17.2, 46))
    m.box("Dark", (0, 15.8, 0), (14.4, 0.5, 46))
    m.box("Dark", (0, -1.4, 22.8), (13.4, 17.2, 0.5))
    for i in range(3):
        boulder(m, "Rock", (0, 16.4, -13.5 + i * 15), (17, 6.6 - i, 15.4), 30 + i, 3)
    for x, z, w in ((-4, -10, 9), (4.6, 2, 8), (-2, 14, 9)):
        m.lathe("Grass", (x, 20.6, z), [(0, 0), (w * 0.5, 0.1), (w * 0.52, 1.0), (w * 0.4, 1.9), (0, 2.3)], 12)
    # the wall it's set in
    m.mat("Wall", rgb(160, 154, 146), "Wall", bevel=0.12, angle=30)
    for s in (-1, 1):
        m.box("Wall", (s * 11.6, -2, -22.4), (8.8, 21.6, 1.6))
        m.box("Stone", (s * 11.6, 19.6, -22.4), (9.2, 0.9, 2.4))
    m.box("Wall", (0, 16.0, -22.4), (14.4, 3.6, 1.6))
    m.box("Stone", (0, 19.6, -22.4), (14.0, 0.9, 2.4))
    # the arch: blocks round the opening, with a keystone
    for s in (-1, 1):
        for i in range(5):
            m.box("Stone", (s * (8.0 + (0.18 if i % 2 else 0)), -1.4 + i * 2.6, -24.2), (2.6, 2.5, 2.6 if i % 2 else 2.3))
    n = 9
    for i in range(n):
        a = math.pi * (i + 0.5) / n
        r0, r1 = 6.7, 9.6 if i != n // 2 else 10.4
        half = math.pi / n / 2 * 0.97
        pts = []
        for z in (-25.4, -23.0):
            for r, t in ((r0, a - half), (r1, a - half), (r1, a + half), (r0, a + half)):
                pts.append((r * math.cos(t), 11.6 + r * 0.62 * math.sin(t), z))
        m.hexa("Stone", pts)
    return m


# --- the train --------------------------------------------------------------------------------------

def running_gear(m):
    """The frame, wheels and couplings every car stands on. Needs Dark, Steel and Wheel."""
    m.box("Dark", (0, 2.5, 0), (7.4, 0.9, 33))
    for s in (-1, 1):
        m.box("Dark", (0, 2.2, s * 16.7), (8.4, 1.3, 0.5))
        m.beam("Steel", (0, 2.75, s * 16.95), (0, 2.75, s * 18.2), 0.7, 0.7)
        for x in (-2.7, 2.7):
            rod(m, "Steel", (x, 2.9, s * 17.3), 0.22, 0.7, "z", 12)
            rod(m, "Steel", (x, 2.9, s * 17.75), 0.55, 0.2, "z", 16)
        # a bogie: side frames, springs, two axles
        for x in (-1, 1):
            m.prism("Dark", [(s * 10 - 4.6, 1.7), (s * 10 - 4.2, 1.1), (s * 10 + 4.2, 1.1), (s * 10 + 4.6, 1.7), (s * 10 + 1.4, 2.45), (s * 10 - 1.4, 2.45)], x * 3.5 - 0.22, x * 3.5 + 0.22, "x")
            for dz in (-2.6, 2.6):
                rod(m, "Steel", (x * 3.82, 1.5, s * 10 + dz), 0.5, 0.3, "x", 14)
        for dz in (-2.6, 2.6):
            z = s * 10 + dz
            rod(m, "Steel", (0, 1.55, z), 0.26, 5.6, "x", 10)
            for x in (-1, 1):
                rod(m, "Wheel", (x * 2.62, 1.55, z), 0.95, 0.5, "x", 22)
                rod(m, "Wheel", (x * 2.3, 1.55, z), 1.12, 0.14, "x", 22)
                rod(m, "Steel", (x * 2.92, 1.55, z), 0.5, 0.1, "x", 16)


def gear_mats(m):
    m.mat("Dark", DARK, "Trim", bevel=0.05, angle=35)
    m.mat("Steel", STEEL, "Metal", angle=40)
    m.mat("Wheel", rgb(66, 66, 76), "Metal", angle=40)


def ladder(m, mat, x, z, lo, hi):
    """A ladder up a side at `x`, sticking out from it."""
    out = 0.5 if x > 0 else -0.5
    for dz in (-0.85, 0.85):
        m.beam(mat, (x + out, lo, z + dz), (x + out, hi, z + dz), 0.18, 0.18)
        for y in (lo + 0.5, hi - 0.4):
            m.beam(mat, (x, y, z + dz), (x + out - math.copysign(0.09, out), y, z + dz), 0.14, 0.14)
    n = int((hi - lo) / 1.1)
    for i in range(n):
        m.beam(mat, (x + out, lo + 0.6 + i * 1.1, z - 0.76), (x + out, lo + 0.6 + i * 1.1, z + 0.76), 0.16, 0.16)


def engine():
    m = Model("SideEngine")
    gear_mats(m)
    m.mat("Body", RED, "Paint", bevel=0.16, angle=35)
    m.mat("Trim", GOLD, "Paint", bevel=0.05, angle=35)
    m.mat("Windows", GLASS, "Glass", angle=35)
    m.mat("Lamp", rgb(255, 244, 206), "Lamp", angle=35)
    running_gear(m)
    m.box("Trim", (0, 3.4, 0), (9.0, 0.7, 33.4))
    # the hood behind, the cab, and a low nose
    m.prism("Body", [(-3.5, 4.1), (3.5, 4.1), (3.5, 10.0), (2.7, 11.0), (-2.7, 11.0), (-3.5, 10.0)], -4.6, 15.6, "z")
    m.box("Body", (0, 4.1, -9.1), (8.6, 8.0, 8.8))
    m.prism("Body", [(-13.6, 4.1), (-16.3, 4.1), (-16.3, 7.2), (-15.4, 8.0), (-13.6, 8.0)], -4.1, 4.1, "x")
    # the cab's roof, with a lip
    m.box("Dark", (0, 12.1, -9.1), (9.2, 0.5, 9.6))
    for x in (-1.9, 1.9):
        m.box("Windows", (x, 9.0, -13.55), (3.1, 2.3, 0.3))
        for s in (-1, 1):
            m.box("Dark", (x + s * 1.65, 8.9, -13.6), (0.22, 2.5, 0.36))
        m.box("Dark", (x, 11.3, -13.6), (3.5, 0.24, 0.42))
        m.box("Dark", (x, 8.7, -13.6), (3.5, 0.26, 0.5))
    for s in (-1, 1):
        m.box("Windows", (s * 4.33, 8.8, -10.6), (0.24, 2.4, 3.2))
        m.box("Dark", (s * 4.4, 8.5, -10.6), (0.36, 0.26, 3.6))
        m.box("Trim", (s * 4.38, 4.5, -6.9), (0.2, 6.4, 2.4))
        rod(m, "Dark", (s * 4.56, 7.6, -6.2), 0.12, 0.3, "x", 8)
        # vents down the hood, and a handrail
        for i in range(6):
            m.box("Dark", (s * 3.56, 6.2, -2.6 + i * 2.9), (0.24, 2.8, 1.9))
            for j in range(3):
                m.box("Body", (s * 3.7, 6.6 + j * 0.8, -2.6 + i * 2.9), (0.16, 0.3, 1.7))
        path = [(s * 4.3, 4.1, -4.0), (s * 4.3, 7.0, -4.0), (s * 4.3, 7.0, 15.8), (s * 4.3, 4.1, 15.8)]
        m.tube("Trim", path, 0.1, 6)
        for z in (2.6, 9.2):
            rod(m, "Trim", (s * 4.3, 5.5, z), 0.1, 2.9, "y", 6)
        # lights
        m.box("Dark", (s * 2.6, 5.5, -16.4), (1.7, 1.5, 0.3))
        rod(m, "Lamp", (s * 2.6, 6.25, -16.62), 0.56, 0.22, "z", 16)
        for i in range(3):
            m.box("Steel", (s * 4.62, 1.5 + i * 0.75, -14.9), (0.7, 0.14, 1.5))
    # gold stripes on the nose
    for i in range(4):
        m.prism("Trim", [(-3.9 + i * 2.05, 4.25), (-3.0 + i * 2.05, 4.25), (-2.45 + i * 2.05, 5.25), (-3.35 + i * 2.05, 5.25)], -16.46, -16.32, "z")
    # up top: stacks, a fan, a horn
    for z in (0.6, 3.0):
        m.lathe("Dark", (0, 11.0, z), [(0.75, 0), (0.62, 0.7), (0.78, 1.0), (0.78, 1.2)], 16)
    for z in (8.2, 12.6):
        m.lathe("Dark", (0, 11.0, z), [(1.9, 0), (1.9, 0.45), (1.5, 0.6)], 24)
        for i in range(4):
            a = math.pi * i / 4
            m.beam("Steel", (1.45 * math.cos(a), 11.68, z + 1.45 * math.sin(a)), (-1.45 * math.cos(a), 11.68, z - 1.45 * math.sin(a)), 0.18, 0.12)
    for x in (-0.5, 0.5):
        m.cyl("Steel", (x, 13.0, -10.2), (x, 13.0, -12.4), 0.16, 0.42, 14)
    m.box("Steel", (0, 12.6, -10.4), (1.5, 0.3, 0.5))
    # a plow under the nose
    m.prism("Dark", [(-4.2, -16.9), (4.2, -16.9), (0, -19.0)], 0.75, 2.1, "y")
    return m


def tank():
    m = Model("SideTank")
    gear_mats(m)
    m.mat("Body", rgb(226, 222, 210), "Paint", angle=50)
    m.mat("Trim", TEAL, "Paint", angle=50)
    m.mat("Rung", GOLD, "Metal", angle=35)
    running_gear(m)
    y, r, seg = 7.5, 4.0, 36
    rings = []
    for z, k in ((-15.8, 0.25), (-15.6, 0.62), (-15.0, 0.88), (-14.2, 1.0), (14.2, 1.0), (15.0, 0.88), (15.6, 0.62), (15.8, 0.25)):
        rings.append([(r * k * math.cos(math.tau * i / seg), y + r * k * math.sin(math.tau * i / seg), z) for i in range(seg)])
    m.loft("Body", rings)
    for z, w in ((-9.6, 0.5), (0, 3.4), (9.6, 0.5)):
        rod(m, "Trim", (0, y, z), r + 0.1, w, "z", seg)
    for z in (-10, 10):
        m.box("Dark", (0, 3.4, z), (6.8, 1.1, 2.4))
    # the walk along the top, round a hatch
    m.box("Dark", (0, 11.75, 0), (3.6, 0.5, 30))
    for i in range(14):
        m.box("Steel", (0, 12.25, -14 + i * 2.15), (3.2, 0.1, 0.5))
    for s in (-1, 1):
        m.tube("Rung", [(s * 1.7, 12.25, -14.8), (s * 1.7, 12.55, -14.8), (s * 1.7, 12.55, 14.8), (s * 1.7, 12.25, 14.8)], 0.09, 6)
        # the ladder curves away from the tank: straight, on brackets
        for dz in (-0.85, 0.85):
            m.beam("Rung", (s * 4.6, 3.2, 12 + dz), (s * 4.6, 9.4, 12 + dz), 0.18, 0.18)
            m.beam("Rung", (s * 4.6, 9.4, 12 + dz), (s * 1.75, 12.2, 12 + dz), 0.18, 0.18)
            m.beam("Rung", (s * 3.6, 3.7, 12 + dz), (s * 4.5, 3.7, 12 + dz), 0.14, 0.14)
        for i in range(6):
            m.beam("Rung", (s * 4.6, 3.7 + i * 1.05, 11.24), (s * 4.6, 3.7 + i * 1.05, 12.76), 0.16, 0.16)
        for i in range(3):
            t = (i + 0.6) / 3.2
            m.beam("Rung", (s * (4.6 - 2.85 * t), 9.4 + 2.8 * t, 11.24), (s * (4.6 - 2.85 * t), 9.4 + 2.8 * t, 12.76), 0.16, 0.16)
    # a warning diamond
    for s in (-1, 1):
        m.prism("Rung", [(0, y - 1.15), (1.15, y), (0, y + 1.15), (-1.15, y)], s * 4.12, s * 4.2, "x")
    return m


def box_car():
    m = Model("SideBox")
    gear_mats(m)
    m.mat("Body", rgb(176, 92, 66), "Paint", bevel=0.08, angle=35)
    m.mat("Trim", rgb(214, 128, 88), "Paint", bevel=0.05, angle=35)
    m.mat("Rung", GOLD, "Metal", angle=35)
    running_gear(m)
    m.box("Body", (0, 3.4, 0), (8.2, 8.5, 32))
    m.prism("Dark", [(-4.5, 11.9), (4.5, 11.9), (4.5, 12.15), (1.4, 12.55), (-1.4, 12.55), (-4.5, 12.15)], -16.3, 16.3, "z")
    for s in (-1, 1):
        for i in range(12):
            z = -15.4 + i * 2.8
            if abs(z) > 4.6 and abs(z - 12) > 1.3:
                m.box("Trim", (s * 4.18, 3.8, z), (0.24, 7.6, 0.5))
        m.box("Trim", (s * 4.28, 3.9, 0), (0.3, 7.5, 7.6))
        for y in (4.2, 7.4, 10.4):
            m.box("Body", (s * 4.48, y, 0), (0.14, 0.5, 7.0))
        m.box("Dark", (s * 4.4, 11.5, 0.6), (0.3, 0.3, 12))
        m.box("Steel", (s * 4.62, 6.6, 3.1), (0.18, 1.7, 0.3))
        ladder(m, "Rung", s * 4.1, 12, 3.4, 12.3)
        for x in (-2.7, 0, 2.7):
            m.box("Trim", (x, 3.8, s * 16.1), (0.5, 7.6, 0.24))
    return m


def flat_car():
    m = Model("SideFlat")
    gear_mats(m)
    m.mat("Wood", WOOD, "Trim", bevel=0.04, angle=35)
    m.mat("Body", NAVY, "Paint", bevel=0.06, angle=35)
    m.mat("Trim", GOLD, "Paint", bevel=0.06, angle=35)
    m.mat("Rung", CREAM, "Metal", angle=35)
    running_gear(m)
    for i in range(16):
        m.box("Wood", (0, 3.4, -15 + i * 2), (8.8, 0.45, 1.86))
    for mat, z in (("Body", -8), ("Trim", 8)):
        # a shipping container: ribbed sides, corner posts, doors at one end
        m.box(mat, (0, 3.95, z), (7.3, 8.5, 14.6))
        for s in (-1, 1):
            for i in range(10):
                m.box(mat, (s * 3.74, 4.6, z - 6.0 + i * 1.33), (0.3, 7.2, 0.66))
            for e in (-1, 1):
                m.box(mat, (s * 3.7, 3.88, z + e * 7.2), (0.7, 8.72, 0.7))
            m.box(mat, (s * 3.72, 3.88, z), (0.5, 0.6, 13.6))
            m.box(mat, (s * 3.72, 12.0, z), (0.5, 0.6, 13.6))
        e = -1 if z < 0 else 1
        for x in (-2.4, -0.7, 0.7, 2.4):
            rod(m, "Steel", (x, 8.1, z + e * 7.5), 0.11, 7.6, "y", 8)
        for x in (-1.55, 1.55):
            m.box("Steel", (x, 7.2, z + e * 7.5), (1.3, 0.2, 0.3))
    for s in (-1, 1):
        ladder(m, "Rung", s * 3.9, 12, 3.9, 12.5)
    return m


def cargo_car():
    m = Model("SideCargo")
    gear_mats(m)
    m.mat("Body", rgb(74, 80, 104), "Paint", bevel=0.08, angle=35)
    m.mat("Trim", rgb(112, 120, 148), "Metal", bevel=0.05, angle=35)
    m.mat("Gold", GOLD, "Paint", bevel=0.05, angle=35)
    running_gear(m)
    m.box("Body", (0, 3.4, 0), (8.2, 8.6, 32))
    m.box("Dark", (0, 12.0, 0), (9.0, 0.55, 32.6))
    for s in (-1, 1):
        for z in (-15.2, -10.2, -5.0, 5.0, 10.2, 15.2):
            m.box("Trim", (s * 4.2, 3.5, z), (0.4, 8.4, 0.9))
            for y in (4.4, 6.4, 8.4, 10.4):
                rod(m, "Steel", (s * 4.44, y, z), 0.17, 0.16, "x", 8)
        m.box("Trim", (s * 4.14, 7.3, 0), (0.28, 0.6, 29.6))
        # armored doors with a wheel, and a stripe that says so
        m.box("Gold", (s * 4.26, 3.9, 0), (0.36, 7.6, 7.4))
        for z in (-1.75, 1.75):
            m.box("Body", (s * 4.42, 4.4, z), (0.3, 6.6, 3.1))
        rod(m, "Steel", (s * 4.7, 7.6, 0), 1.0, 0.24, "x", 24)
        rod(m, "Dark", (s * 4.86, 7.6, 0), 0.34, 0.2, "x", 14)
        for z in (-12.7, -7.6, 7.6, 12.7):
            m.box("Dark", (s * 4.14, 9.4, z), (0.16, 1.1, 2.4))
        for x in (-2.6, 2.6):
            m.box("Trim", (x, 3.6, s * 16.1), (0.8, 8.2, 0.3))
    return m


# --- the routes ---------------------------------------------------------------------------------------

def doorway():
    m = Model("SideDoorway")
    m.mat("Rock", rgb(156, 118, 96), "Wall", bevel=0.25, angle=30)
    m.mat("Wood", WOOD, "Trim", bevel=0.08, angle=35)
    m.mat("Dark", rgb(18, 18, 24), "Trim", angle=30)
    m.mat("Steel", STEEL, "Metal", angle=35)
    for s in (-1, 1):
        boulder(m, "Rock", (s * 12.8, -1, 8.2), (9.6, 15.2, 16), 50 + s)
        boulder(m, "Rock", (s * 18.6, -1, 10.6), (6.4, 9, 10.4), 60 + s, 4)
        for z in (-0.6, 4.4):
            m.box("Wood", (s * 7.1, -0.4, z), (1.4, 12.3, 1.4))
            m.beam("Wood", (s * 6.5, 9.0, z), (s * 4.0, 11.8, z), 0.8, 0.8)
    # rock packed in behind the posts
    for s in (-1, 1):
        m.box("Rock", (s * 8.3, -1, 7.0), (3.4, 14.6, 5.6))
    m.box("Rock", (0, 11.95, 7.6), (13.2, 2.4, 3.4))
    for z in (-0.7, 4.4):
        m.box("Wood", (0, 11.9, z), (17.6, 1.5, 1.6))
    for i in range(5):
        m.box("Wood", (-6 + i * 3, 13.45, 2.2), (2.8, 0.4, 8.4))
    boulder(m, "Rock", (0, 13.9, 8.6), (19, 5.6, 13.6), 71, 3)
    m.box("Dark", (0, 0, 7.4), (13.4, 11.9, 0.6))
    # rails for a mine cart, going in
    for s in (-1, 1):
        m.box("Steel", (s * 1.7, 0.16, 1.4), (0.22, 0.22, 11))
    for i in range(5):
        m.box("Wood", (0, 0, -3.2 + i * 2.2), (4.6, 0.16, 0.8))
    return m


def raft():
    m = Model("SideRaft")
    m.mat("Wood", WOOD, "Trim", bevel=0.06, angle=35)
    m.mat("Dark", NAVY, "Paint", angle=45)
    m.mat("Post", WOOD_DARK, "Trim", bevel=0.04, angle=35)
    m.mat("Rope", rgb(222, 200, 150), "Trim", angle=50)
    m.mat("Steel", STEEL, "Metal", angle=40)
    for i in range(10):
        m.box("Wood", (0, 1.0, -9 + i * 2), (16, 0.45, 1.84))
    for x in (-6, 0, 6):
        m.box("Post", (x, 0.6, 0), (0.7, 0.4, 19.4))
    for x in (-1, 1):
        for z in (-6.4, 0, 6.4):
            rod(m, "Dark", (x * 6.0, -0.25, z), 0.85, 4.8, "z", 18)
            for dz in (-1.3, 1.3):
                rod(m, "Dark", (x * 6.0, -0.25, z + dz), 0.93, 0.22, "z", 18)
        posts = (-9, -3, 3, 9)
        for z in posts:
            m.box("Post", (x * 7.6, 1.45, z), (0.5, 3.2, 0.5))
        for a, b in zip(posts, posts[1:]):
            path = [(x * 7.6, 4.2 - 0.7 * math.sin(math.pi * t / 6), a + (b - a) * t / 6) for t in range(7)]
            m.tube("Rope", path, 0.11, 6)
    # a winch in the corner, on the cable
    m.box("Steel", (-6.2, 1.45, 7.6), (1.5, 0.3, 2.2))
    for z in (-0.8, 0.8):
        m.box("Steel", (-6.2, 1.75, 7.6 + z), (0.9, 1.9, 0.2))
    rod(m, "Rope", (-6.2, 2.9, 7.6), 0.62, 1.36, "z", 18)
    rod(m, "Steel", (-6.2, 2.9, 8.7), 0.5, 0.16, "z", 16)
    # a ramp at the front
    m.slab("Wood", [(-6, 1.2, -10.05), (6, 1.2, -10.05), (6, 0.1, -13.6), (-6, 0.1, -13.6)], 0.3)
    return m


def plane():
    m = Model("SidePlane")
    m.mat("Body", CREAM, "Paint", angle=50)
    m.mat("Trim", RED, "Paint", bevel=0.05, angle=40)
    m.mat("Dark", DARK, "Trim", angle=40)
    m.mat("Steel", STEEL, "Metal", angle=40)
    m.mat("Windows", GLASS, "Glass", angle=40)
    seg = 28
    rings = []
    # nose to tail: how round, how high its middle is
    for z, w, h, y in ((-13.6, 0.5, 0.5, 4.6), (-13.0, 1.5, 1.4, 4.7), (-11.6, 2.4, 2.3, 4.95), (-9.6, 3.0, 2.95, 5.2), (-7, 3.2, 3.2, 5.4), (4, 3.2, 3.2, 5.4), (8, 2.6, 2.6, 5.9), (12, 1.5, 1.6, 6.7), (14.6, 0.5, 0.8, 7.3)):
        rings.append([(w * math.cos(math.tau * i / seg), y + h * math.sin(math.tau * i / seg), z) for i in range(seg)])
    m.loft("Body", rings)
    # the cockpit's glass stands proud of the nose
    for s in (-1, 1):
        m.slab("Windows", [(s * 0.15, 7.45, -11.5), (s * 1.75, 6.95, -11.1), (s * 1.95, 8.0, -9.0), (s * 0.15, 8.6, -9.2)], 0.24)
        for i in range(4):
            rod(m, "Windows", (s * 3.14, 6.1, -4.6 + i * 2.6), 0.6, 0.2, "x", 16)
        # wings on top, tapering
        x0, x1 = s * 0.2, s * 19
        m.hexa("Trim", [(x0, 8.3, -7), (x0, 8.3, 0), (x0, 9.1, 0), (x0, 9.1, -7), (x1, 9.3, -5.6), (x1, 9.3, -1.6), (x1, 9.6, -1.6), (x1, 9.6, -5.6)])
        m.beam("Steel", (s * 3.1, 4.6, -3.6), (s * 10, 8.6, -3.6), 0.3, 0.5)
        # an engine under each, with a propeller
        e = s * 8.4
        m.cyl("Dark", (e, 7.7, -8.6), (e, 7.9, -1.8), 1.3, 0.6, 20)
        m.cyl("Steel", (e, 7.7, -8.75), (e, 7.7, -9.7), 0.5, 0.1, 14)
        for k in range(3):
            a = math.tau * k / 3 + 0.4
            m.beam("Dark", (e + 0.42 * math.cos(a), 7.7 + 0.42 * math.sin(a), -9.05), (e + 2.7 * math.cos(a), 7.7 + 2.7 * math.sin(a), -9.05), 0.12, 0.5)
        # legs and wheels
        m.beam("Steel", (s * 2.6, 3.7, -4), (s * 3.9, 1.4, -4), 0.4, 0.5)
        rod(m, "Dark", (s * 4.4, 1.3, -4), 1.3, 0.8, "x", 20)
        rod(m, "Steel", (s * 4.4, 1.3, -4), 0.6, 0.96, "x", 14)
        # tailplane
        m.hexa("Trim", [(s * 0.3, 7.6, 10.8), (s * 0.3, 7.6, 14.6), (s * 0.3, 8.0, 14.6), (s * 0.3, 8.0, 10.8), (s * 6.6, 7.8, 12.2), (s * 6.6, 7.8, 14.6), (s * 6.6, 8.0, 14.6), (s * 6.6, 8.0, 12.2)])
    m.prism("Trim", [(9.4, 8.2), (15.0, 8.1), (15.6, 13.4), (13.4, 13.4)], -0.24, 0.24, "x")
    m.beam("Steel", (0, 5.6, 12.6), (0, 0.9, 13.2), 0.3, 0.4)
    rod(m, "Dark", (0, 0.6, 13.2), 0.6, 0.4, "x", 16)
    m.box("Trim", (3.14, 2.95, 5.2), (0.24, 4.2, 2.6))
    return m


# --- odds and ends ------------------------------------------------------------------------------------

def crate():
    m = Model("SideCrate")
    m.mat("Wood", WOOD, "Trim", bevel=0.05, angle=35)
    m.mat("Trim", WOOD_DARK, "Trim", bevel=0.05, angle=35)
    m.mat("Mark", RED, "Paint", angle=35)
    # it landed on a corner of something: a little tilted
    with m.at(kit.turn_z(4) @ kit.move(0.1, 0.05, 0)):
        for i in range(4):
            y = 0.12 + i * 0.78
            for s in (-1, 1):
                m.box("Wood", (0, y, s * 2.08), (4.0, 0.72, 0.2))
                m.box("Wood", (s * 2.08, y, 0), (0.2, 0.72, 3.94))
        for x in (-1, 1):
            for z in (-1, 1):
                m.box("Trim", (x * 2.12, 0, z * 2.12), (0.44, 3.3, 0.44))
        for s in (-1, 1):
            m.box("Trim", (0, 3.02, s * 2.12), (3.78, 0.34, 0.4))
            m.box("Trim", (s * 2.12, 3.02, 0), (0.4, 0.34, 3.78))
            m.beam("Trim", (-1.8, 0.35, s * 2.25), (1.8, 2.85, s * 2.25), 0.12, 0.4)
        for i in range(5):
            m.box("Wood", (-1.55 + i * 0.775, 3.06, 0), (0.7, 0.2, 3.7))
        m.box("Mark", (0, 3.27, 0), (1.9, 0.03, 0.44))
        m.box("Mark", (0, 3.27, 0.7), (1.9, 0.03, 0.22))
    # a plank come loose beside it
    m.box("Wood", (3.2, 0, 1.0), (0.7, 0.18, 3.6), turn=kit.turn_y(24))
    return m


def drill():
    m = Model("SideDrill")
    m.mat("Body", GOLD, "Paint", bevel=0.07, angle=35)
    m.mat("Dark", DARK, "Trim", bevel=0.03, angle=35)
    m.mat("Steel", STEEL, "Metal", angle=40)
    m.box("Dark", (0, 0, 0.1), (2.0, 0.24, 3.0))
    for s in (-1, 1):
        m.beam("Steel", (s * 0.8, 0.24, 1.2), (s * 0.42, 1.0, 0.7), 0.2, 0.2)
        m.beam("Steel", (s * 0.8, 0.24, -0.9), (s * 0.42, 1.0, -0.3), 0.2, 0.2)
        m.tube("Dark", [(s * 0.72, 1.5, 0.9), (s * 1.15, 1.6, 1.1), (s * 1.2, 1.6, 1.6)], 0.11, 8)
        for i in range(4):
            m.box("Dark", (s * 0.73, 1.0 + i * 0.22, 0.35), (0.06, 0.1, 0.9))
    m.box("Body", (0, 0.85, 0.3), (1.4, 1.15, 1.9))
    rod(m, "Dark", (0, 1.45, -0.85), 0.52, 0.4, "z", 20)
    rod(m, "Steel", (0, 1.45, -1.2), 0.34, 0.32, "z", 16)
    m.cyl("Steel", (0, 1.45, -1.36), (0, 1.45, -2.9), 0.2, 0.2, 12)
    # the thread
    turns, n = 5, 60
    path = [(0.2 * math.cos(math.tau * turns * i / n), 1.45 + 0.2 * math.sin(math.tau * turns * i / n), -1.45 - 1.35 * i / n) for i in range(n + 1)]
    m.tube("Steel", path, 0.07, 6)
    m.cyl("Dark", (0, 1.45, -2.92), (0, 1.45, -3.25), 0.3, 0.02, 12)
    rod(m, "Dark", (0, 1.45, 1.36), 0.4, 0.22, "z", 18)
    return m


def cart():
    m = Model("SideCart")
    m.mat("Steel", STEEL, "Metal", bevel=0.03, angle=35)
    m.mat("Dark", DARK, "Trim", angle=40)
    m.mat("Gold", GOLD, "Metal", bevel=0.03, angle=35)
    m.box("Steel", (0, 1.2, 0), (4.0, 0.3, 5.0))
    m.box("Steel", (0, 0.86, 0), (3.2, 0.34, 0.4))
    for x in (-1.5, 1.5):
        for z in (-1.95, 1.95):
            rod(m, "Dark", (x, 0.5, z), 0.5, 0.34, "x", 18)
            for s in (-1, 1):
                m.box("Steel", (x + s * 0.26, 0.42, z), (0.1, 0.78, 0.4))
    for s in (-1, 1):
        m.box("Gold", (s * 1.94, 1.5, 0), (0.14, 0.42, 4.6))
        m.tube("Steel", [(s * 1.72, 1.5, 2.36), (s * 1.72, 4.2, 2.36), (s * 1.45, 4.5, 2.36), (0, 4.5, 2.36)], 0.13, 8)
    m.box("Steel", (0, 2.7, 2.36), (3.2, 0.14, 0.14))
    m.box("Gold", (0, 1.5, -2.42), (3.6, 0.42, 0.14))
    return m


def vault_door():
    """Closed, its wheel toward +Z (whoever's outside)."""
    m = Model("SideVaultDoor")
    m.mat("Steel", STEEL, "Metal", bevel=0.1, angle=35)
    m.mat("Dark", rgb(104, 110, 126), "Metal", bevel=0.05, angle=35)
    m.mat("Gold", GOLD, "Metal", bevel=0.04, angle=40)
    m.box("Steel", (0, 0.1, 0), (15.6, 13.1, 1.4))
    rod(m, "Dark", (0, 6.6, 0.86), 5.9, 0.34, "z", 48)
    rod(m, "Steel", (0, 6.6, 1.18), 5.3, 0.32, "z", 48)
    rod(m, "Dark", (0, 6.6, 1.42), 3.5, 0.18, "z", 40)
    for i in range(16):
        a = math.tau * i / 16
        rod(m, "Gold", (4.45 * math.cos(a), 6.6 + 4.45 * math.sin(a), 1.4), 0.26, 0.16, "z", 12)
    # the wheel: a ring, five spokes, a boss
    ring = [(2.3 * math.cos(math.tau * i / 40), 6.6 + 2.3 * math.sin(math.tau * i / 40), 2.3) for i in range(40)]
    m.tube("Gold", ring, 0.2, 10, loop=True)
    rod(m, "Gold", (0, 6.6, 1.95), 0.62, 0.9, "z", 24)
    for i in range(5):
        a = math.tau * i / 5 + math.pi / 2
        m.beam("Gold", (0.58 * math.cos(a), 6.6 + 0.58 * math.sin(a), 2.3), (2.15 * math.cos(a), 6.6 + 2.15 * math.sin(a), 2.3), 0.22, 0.22)
        rod(m, "Gold", (2.78 * math.cos(a), 6.6 + 2.78 * math.sin(a), 2.3), 0.3, 0.34, "z", 14)
    # bolts into the frame, hinges at the left
    for s in (-1, 1):
        for x in (-6.7, 6.7):
            m.box("Dark", (x, 6.6 + s * 4.9 - 0.5, 0.86), (1.3, 1.0, 0.36))
    for y in (2.2, 9.8):
        rod(m, "Gold", (-7.5, y + 0.6, 0.98), 0.42, 1.9, "y", 18)
    return m


def main():
    kit.style.reset_scene()
    makers = (track, mouth, engine, tank, box_car, flat_car, cargo_car, doorway, raft, plane, crate, drill, cart, vault_door)
    roots = [make().finish() for make in makers]
    if "preview" in sys.argv:
        out = sys.argv[sys.argv.index("preview") + 1]
        for i, r in enumerate(roots):
            kit.place(r, i * 90, 0, 0)
        looks = {"SideTrack": 34, "SideMouth": 62, "SideRaft": 32, "SideDoorway": 52, "SidePlane": 46, "SideCrate": 11, "SideDrill": 7, "SideCart": 11, "SideVaultDoor": 24}
        for i, r in enumerate(roots):
            x, far = i * 90, looks.get(r.name, 40)
            back = 1 if r.name == "SideVaultDoor" else -1
            high = 0.12 if far > 20 else 0.16
            kit.shoot(out, r.name, (x - far * 0.62, far * 0.42, back * far * 0.8), (x, far * high, 0), 34, (460, 400))
        kit.reset(roots)
    kit.bundle(roots, "Side")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(kit.style.ART_DIR, "side.blend"))


if __name__ == "__main__":
    main()
