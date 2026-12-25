"""The railway, made again: its track, a stone tunnel portal with the tunnel behind it, and the freight
train. Same sizes as side.py's (Shared/Rail): a car's 34 long and 9 wide with its roof at 12.6, its ladder at
z = 12, everything standing on the top of the ballast with its front toward -Z.

One FBX, art/export/bundles/Rail.fbx. SideProps uses a Rail... model where there is one, the old Side... one
where there isn't.

    blender --background --python art/blender/rail.py -- [preview <folder>] [only Engine,Portal]
"""

import math
import os
import random
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402
from kit import Model, rgb  # noqa: E402

DARK, STEEL, GOLD, CREAM = rgb(46, 48, 58), rgb(166, 172, 184), rgb(240, 186, 76), rgb(238, 230, 210)
RED, NAVY, TEAL, GLASS = rgb(196, 62, 54), rgb(54, 74, 114), rgb(58, 142, 146), rgb(120, 186, 218)
STONE, STONE_B, DRESSED = rgb(172, 162, 148), rgb(158, 148, 136), rgb(206, 198, 182)


def rod(m, key, at, r, long, axis="y", seg=16):
    half = {"x": (long / 2, 0, 0), "y": (0, long / 2, 0), "z": (0, 0, long / 2)}[axis]
    m.cyl(key, [a - h for a, h in zip(at, half)], [a + h for a, h in zip(at, half)], r, seg=seg)


def turned(m, key, at, profile, axis="x", seg=20):
    """A (along, radius) outline turned round an axis through `at`."""
    rings = []
    for along, r in profile:
        ring = []
        for i in range(seg):
            a = math.tau * i / seg
            c, s = max(r, 0.002) * math.cos(a), max(r, 0.002) * math.sin(a)
            ring.append({"x": (at[0] + along, at[1] + c, at[2] + s), "z": (at[0] + c, at[1] + s, at[2] + along)}[axis])
        rings.append(ring)
    m.loft(key, rings)


def ring(m, key, at, r, thick, axis="x", n=24):
    """A hand wheel's rim."""
    pts = []
    for i in range(n):
        a = math.tau * i / n
        c, s = r * math.cos(a), r * math.sin(a)
        pts.append({"x": (at[0], at[1] + c, at[2] + s), "z": (at[0] + c, at[1] + s, at[2])}[axis])
    m.tube(key, pts, thick, 8, loop=True)


def pebble(m, key, at, size, rng):
    """A low rounded stone."""
    n = 6
    rings = []
    for y, k in ((-0.5, 0.7), (0.0, 1.0), (0.35, 0.72)):
        rings.append([(at[0] + size * k * math.cos(math.tau * i / n + 0.3) * rng.uniform(0.85, 1.1), at[1] + y * size, at[2] + size * k * math.sin(math.tau * i / n + 0.3) * rng.uniform(0.85, 1.1)) for i in range(n)])
    m.loft(key, rings)


def clump(m, key, at, r, rng):
    x, y, z = at
    n = 9
    m.lathe(key, (x, y - r * 0.8, z), [(r * math.sin(math.pi * i / 6) * rng.uniform(0.92, 1.06), r * 0.85 - r * 0.85 * math.cos(math.pi * i / 6)) for i in range(7)], n)


# --- the line ---------------------------------------------------------------------------------------

def track():
    rng = random.Random(4)
    m = Model("RailTrack")
    m.mat("Gravel", rgb(142, 134, 126), "Wall", angle=30)
    m.mat("Stones", rgb(170, 162, 152), "Wall", angle=60)
    m.mat("StonesB", rgb(116, 110, 106), "Wall", angle=60)
    m.mat("Sleeper", rgb(112, 80, 58), "Trim", bevel=0.05, angle=30)
    m.mat("Plate", rgb(120, 104, 96), "Metal", angle=30)
    m.mat("Rail", rgb(178, 184, 196), "Metal", angle=30)
    m.prism("Gravel", [(-7.0, -2.6), (7.0, -2.6), (6.9, -1.2), (5.4, -0.12), (4.9, 0), (-4.9, 0), (-5.4, -0.12), (-6.9, -1.2)], -20, 20, "z")
    for i in range(16):
        z = -18.75 + i * 2.5
        m.box("Sleeper", (rng.uniform(-0.08, 0.08), -0.1, z), (8.4 + rng.uniform(-0.1, 0.1), 0.34, 1.15), turn=kit.turn_y(rng.uniform(-0.7, 0.7)))
        for s in (-1, 1):
            m.box("Plate", (s * 2.6, 0.22, z), (1.15, 0.1, 0.8))
            for e in (-1, 1):
                m.box("Plate", (s * 2.6 + e * 0.42, 0.32, z), (0.24, 0.14, 0.34))
    for s in (-1, 1):
        x = s * 2.6
        m.prism("Rail", [(x - 0.3, 0.32), (x + 0.3, 0.32), (x + 0.3, 0.36), (x + 0.08, 0.41), (x + 0.08, 0.5), (x + 0.2, 0.53), (x + 0.2, 0.6), (x + 0.15, 0.63), (x - 0.15, 0.63), (x - 0.2, 0.6), (x - 0.2, 0.53), (x - 0.08, 0.5), (x - 0.08, 0.41), (x - 0.3, 0.36)], -20, 20, "z")
    # loose stone down the shoulders and between the sleepers
    for i in range(110):
        s = rng.choice((-1, 1))
        t = rng.random()
        if t < 0.7:
            x = rng.uniform(4.7, 6.8)
            y = 0.02 if x < 5 else (-(x - 4.9) * 0.24 if x < 5.4 else -0.12 - (x - 5.4) * 0.72)
            z = rng.uniform(-19.5, 19.5)
        else:
            x, y = rng.choice((rng.uniform(0, 1.8), rng.uniform(3.4, 4.2))), 0.0
            z = -17.5 + rng.randrange(15) * 2.5 + rng.uniform(-0.3, 0.3)
        pebble(m, rng.choice(("Stones", "StonesB")), (s * x, y, z), rng.uniform(0.16, 0.36), rng)
    return m


# --- the tunnel -------------------------------------------------------------------------------------

HALF, SPRING, RISE = 8.0, 8.6, 8.4


def bore(half, spring, rise, n=16):
    """The outline of an opening from its right foot over to its left."""
    return [(half * math.cos(math.pi * i / n), spring + rise * math.sin(math.pi * i / n)) for i in range(n + 1)]


def portal():
    """Its face is at z = 0; a cutting's walls come 36 out in front, the hill goes on top and behind."""
    rng = random.Random(9)
    m = Model("RailPortal")
    m.mat("Wall", STONE_B, "Wall", bevel=0.08, angle=30)
    m.mat("Ashlar", STONE, "Wall", bevel=0.07, angle=30)
    m.mat("AshlarB", rgb(184, 173, 156), "Wall", bevel=0.07, angle=30)
    m.mat("Dressed", DRESSED, "Trim", bevel=0.1, angle=30)
    m.mat("Dark", DARK, "Trim", bevel=0.03, angle=35)
    m.mat("Lamp", rgb(255, 232, 180), "Lamp", angle=35)
    m.mat("Leaves", rgb(92, 150, 78), "Leaves", angle=70)
    m.mat("LeavesB", rgb(122, 176, 88), "Leaves", angle=70)
    W, TOP = 23.0, 24.0
    arch = bore(HALF, SPRING, RISE)
    m.prism("Wall", [(-W, -3), (-W, TOP), (W, TOP), (W, -3)] + [(HALF, -3)] + arch + [(-HALF, -3)], 0, 3.2, "z")

    # courses of dressed blocks on its face, clear of the arch and the pilasters
    def free(x0, x1, y0, y1):
        for x in (x0, x1):
            for y in (y0, y1):
                r = math.hypot(x / (HALF + 2.75), max(0, y - SPRING) / (RISE + 2.75))
                if r < 1:
                    return False
        return not (x0 < 0 < x1 and y0 < SPRING + RISE + 3)

    high = 1.72
    for row in range(12):
        y = -0.3 + row * high
        x = -W + 3.5 + (0 if row % 2 else -1.6)
        while x < W - 3.4:
            w = rng.uniform(2.7, 3.7)
            x0, x1 = max(x, -W + 3.55), min(x + w, W - 3.55)
            for a, b in ((x0, x1),):
                if b - a > 0.9:
                    # (a block the arch would cut is trimmed back to it)
                    while b - a > 0.9 and not free(a + 0.08, b - 0.08, y, y + high):
                        if (a + b) / 2 < 0:
                            b -= 0.2
                        else:
                            a += 0.2
                    if b - a > 0.9 and free(a + 0.08, b - 0.08, y, y + high):
                        d = rng.uniform(0.3, 0.46)
                        m.box("Ashlar" if rng.random() < 0.62 else "AshlarB", ((a + b) / 2, y + 0.06, -d / 2 + 0.05), (b - a - 0.14, high - 0.13, d + 0.1))
            x += w
    # the arch: long and short stones round it, down to the ground, and a keystone
    n = 15
    for i in range(n):
        key = i == n // 2
        a0, a1 = math.pi * (i + 0.03) / n, math.pi * (i + 0.97) / n
        out = 3.4 if key else (2.6 if i % 2 else 2.15)
        z0 = -1.35 if key else -0.95
        pts = []
        for z in (z0, 0.6):
            for k, t in ((0, a0), (out, a0), (out, a1), (0, a1)):
                pts.append(((HALF - 0.12 + k) * math.cos(t), SPRING + (RISE - 0.12 + k) * math.sin(t), z))
        m.hexa("Dressed", pts)
    for s in (-1, 1):
        for i in range(5):
            wide = 2.6 if i % 2 else 2.15
            m.box("Dressed", (s * (HALF - 0.12 + wide / 2), -0.6 + i * 1.83, -0.18), (wide, 1.76, 1.55))
        # pilasters at the ends, with a base and a cap
        x = s * (W - 1.9)
        m.box("Dressed", (x, -3, -0.55), (4.2, 5.0, 2.6))
        for i in range(8):
            m.box("AshlarB" if i % 2 else "Ashlar", (x, 2.1 + i * 2.4, -0.3), (3.3, 2.3, 2.0))
        m.box("Dressed", (x, 21.4, -0.5), (4.0, 0.7, 2.5))
        m.box("Dressed", (x, 22.1, -0.7), (4.6, 0.8, 3.0))
    # the cornice, on little brackets, and the parapet
    m.prism("Dressed", [(0.4, 22.0), (-0.7, 22.0), (-1.0, 22.5), (-1.5, 22.8), (-1.5, 23.4), (0.4, 23.4)], -W + 4.3, W - 4.3, "x")
    for i in range(17):
        x = -16 + i * 2.0
        m.box("Dressed", (x, 21.1, -0.55), (0.7, 0.88, 0.9))
    m.box("Ashlar", (0, 23.42, 0.9), (2 * W - 9.4, 2.0, 1.9))
    m.box("Dressed", (0, 25.44, 0.9), (2 * W - 9.0, 0.6, 2.5))
    for s in (-1, 1):
        x = s * (W - 1.9)
        m.box("Ashlar", (x, 22.92, 0.2), (3.7, 3.0, 3.3))
        m.box("Dressed", (x, 25.94, 0.2), (4.3, 0.6, 3.9))
        m.box("Dressed", (x, 26.56, 0.2), (3.0, 0.9, 2.6), taper=0.5)
    # the tablet in the middle, for the line's name
    m.box("Dressed", (0, 23.44, -0.3), (15, 3.2, 1.0))
    m.prism("Dressed", [(-8, 26.7), (8, 26.7), (7.4, 27.4), (0, 29.0), (-7.4, 27.4)], -0.9, 1.5, "z")
    m.box("Dark", (0, 23.94, -0.84), (13.4, 2.2, 0.1))
    # walls down the sides of the cutting, stepped back as the ground comes down
    for s in (-1, 1):
        def line(z):
            return 2.6 + (z + 36) * (20.6 - 2.6) / 36
        x0, x1 = s * 17.4, s * 19.8
        m.prism("Wall", [(-0.2, -3), (-36, -3), (-36, line(-36)), (-0.2, line(-0.2))], min(x0, x1), max(x0, x1), "x")
        y = -0.3
        row = 0
        while y < 20:
            z = -35.6 + (0 if row % 2 else 1.5)
            while z < -1.4:
                w = rng.uniform(2.6, 3.6)
                z1 = min(z + w, -1.3)
                z0 = z
                while z1 - z0 > 0.9 and line(z0) < y + high + 0.15:
                    z0 += 0.3
                if z1 - z0 > 0.9:
                    d = rng.uniform(0.26, 0.42)
                    m.box("Ashlar" if rng.random() < 0.62 else "AshlarB", (s * (17.4 - d / 2 + 0.05), y + 0.06, (z0 + z1) / 2), (d + 0.1, high - 0.13, z1 - z0 - 0.14))
                z += w
            y += high
            row += 1
        a, b = (s * 18.6, line(-36) + 0.3, -36), (s * 18.6, line(-1.4) + 0.3, -1.4)
        m.beam("Dressed", a, b, 3.2, 0.7)
        # a pier at the far end
        m.box("Ashlar", (s * 18.6, -3, -37.4), (3.4, 7.2, 3.0))
        m.box("Dressed", (s * 18.6, 4.22, -37.4), (4.0, 0.6, 3.6))
        m.box("Dressed", (s * 18.6, 4.84, -37.4), (2.8, 0.7, 2.4), taper=0.5)
        # a lantern on a bracket either side of the arch
        x = s * 14.0
        m.box("Dark", (x, 11.0, -0.62), (0.9, 2.0, 0.3))
        m.beam("Dark", (x, 12.4, -0.6), (x, 12.9, -2.2), 0.24, 0.24)
        m.lathe("Dark", (x, 12.4, -2.4), [(0.12, 0.9), (0.95, 0.45), (0.95, 0.3), (0.2, 0.3)], 14)
        m.lathe("Lamp", (x, 11.2, -2.4), [(0.38, 0), (0.62, 0.4), (0.62, 1.2), (0.5, 1.48)], 14)
        for k in range(4):
            t = math.tau * k / 4 + 0.4
            m.beam("Dark", (x + 0.5 * math.cos(t), 11.1, -2.4 + 0.5 * math.sin(t)), (x + 0.72 * math.cos(t), 12.7, -2.4 + 0.72 * math.sin(t)), 0.1, 0.1)
        # a drain down the wall
        x = s * 16.4
        m.tube("Dark", [(x, 20.6, -0.8), (x, 1.0, -0.8), (x, 0.4, -1.4)], 0.3, 10)
        for y in (4.5, 10.5, 16.5):
            m.box("Dark", (x, y, -0.62), (1.0, 0.3, 0.7))
        # a footway into it
        m.box("Dressed", (s * 7.0, -0.7, -3.2), (2.0, 1.5, 9.6))
    # green coming over the top and down one side
    for i in range(26):
        s = -1 if i % 3 else 1
        x = s * rng.uniform(8.6, 21) if i > 6 else rng.uniform(-21, -15)
        y = 26.1 - (rng.uniform(0.2, 5.0) if i < 9 else 0)
        z = -1.5 if i < 9 else rng.uniform(0.0, 1.8)
        clump(m, rng.choice(("Leaves", "LeavesB")), (x, y, z), rng.uniform(0.6, 1.15), rng)
    for s in (-1, 1):
        for i in range(7):
            z = rng.uniform(-34, -3)
            clump(m, rng.choice(("Leaves", "LeavesB")), (s * rng.uniform(18.0, 19.4), 2.6 + (z + 36) * 0.5 + 0.9, z), rng.uniform(0.5, 1.0), rng)
    return m


def tunnel():
    """24 of the inside, from z = 0 back."""
    m = Model("RailTunnel")
    m.mat("Lining", rgb(150, 142, 132), "Wall", angle=50)
    m.mat("Rib", rgb(170, 160, 148), "Wall", bevel=0.05, angle=40)
    m.mat("Walk", rgb(164, 158, 148), "Trim", bevel=0.05, angle=30)
    m.mat("Cable", DARK, "Trim", angle=50)
    m.mat("Lamp", rgb(255, 214, 140), "Lamp", angle=50)
    inner, outer = bore(HALF + 0.5, SPRING, RISE + 0.5, 20), bore(HALF + 1.7, SPRING, RISE + 1.7, 20)
    m.prism("Lining", [(HALF + 0.5, -2.6)] + inner + [(-HALF - 0.5, -2.6), (-HALF - 1.7, -2.6)] + outer[::-1] + [(HALF + 1.7, -2.6)], 0, 24, "z")
    lo, hi = bore(HALF + 0.08, SPRING, RISE + 0.08, 20), bore(HALF + 0.9, SPRING, RISE + 0.9, 20)
    for z in (4, 12, 20):
        m.prism("Rib", [(HALF + 0.08, 0.7)] + lo + [(-HALF - 0.08, 0.7), (-HALF - 0.9, 0.7)] + hi[::-1] + [(HALF + 0.9, 0.7)], z - 0.6, z + 0.6, "z")
    for s in (-1, 1):
        m.box("Walk", (s * 7.2, -0.7, 12), (2.4, 1.36, 23.98))
        for i in range(8):
            m.box("Cable", (s * 7.2, 0.66, 1.5 + i * 3), (1.6, 0.03, 0.14))
    for y in (6.3, 6.9, 7.5):
        m.cyl("Cable", (7.85, y, 0), (7.85, y, 24), 0.17, seg=8)
    m.cyl("Cable", (-7.75, 7.2, 0), (-7.75, 7.2, 24), 0.32, seg=12)
    for z in (8, 16):
        m.box("Cable", (7.95, 5.9, z), (0.9, 2.1, 0.3))
        m.box("Cable", (-7.95, 6.6, z), (0.9, 1.2, 0.3))
    # caged lamps
    for s in (-1, 1):
        m.box("Cable", (s * 7.9, 9.5, 12), (0.5, 1.4, 1.0))
        m.lathe("Lamp", (s * 7.4, 9.6, 12), [(0.2, 0), (0.4, 0.25), (0.4, 0.85), (0.2, 1.1)], 12)
        m.lathe("Cable", (s * 7.4, 10.62, 12), [(0.55, 0), (0.5, 0.18), (0.12, 0.34)], 12)
    return m


# --- the train --------------------------------------------------------------------------------------

def gear_mats(m, frame=DARK):
    m.mat("Dark", frame, "Trim", bevel=0.05, angle=35)
    m.mat("Steel", STEEL, "Metal", angle=40)
    m.mat("Wheel", rgb(78, 78, 88), "Metal", angle=40)
    m.mat("Spring", rgb(206, 120, 70), "Metal", angle=60)


def bogie(m, z0):
    for s in (-1, 1):
        x = s * 3.45
        # the side frame: an arch bar with a window in it for the springs
        m.prism("Dark", [(z0 - 4.5, 1.25), (z0 - 3.6, 0.95), (z0 - 1.7, 1.1), (z0 - 1.3, 0.72), (z0 + 1.3, 0.72), (z0 + 1.7, 1.1), (z0 + 3.6, 0.95), (z0 + 4.5, 1.25), (z0 + 4.4, 1.9), (z0 + 2.0, 2.45), (z0 - 2.0, 2.45), (z0 - 4.4, 1.9)], x - 0.2, x + 0.2, "x")
        for dz in (-0.7, 0, 0.7):
            for k in range(4):
                m.lathe("Spring", (x + s * 0.3, 0.98 + k * 0.3, z0 + dz), [(0.2, 0), (0.3, 0.06), (0.3, 0.17), (0.2, 0.23)], 10)
        for dz in (-2.7, 2.7):
            m.box("Dark", (x + s * 0.24, 1.0, z0 + dz), (0.3, 1.05, 1.3))
            turned(m, "Steel", (x + s * 0.38, 1.52, z0 + dz), [(-0.02, 0.44), (s * 0.12, 0.44), (s * 0.2, 0.3), (s * 0.2, 0.0)], "x", 16)
            # a wheel: tread, flange, dished plate
            turned(m, "Wheel", (s * 2.6, 1.52, z0 + dz), [(-s * 0.32, 1.14), (-s * 0.22, 1.18), (-s * 0.14, 0.96), (s * 0.28, 0.92), (s * 0.3, 0.74), (s * 0.12, 0.62), (s * 0.16, 0.34), (s * 0.36, 0.3), (s * 0.36, 0.0)], "x", 26)
        # brake gear
        m.box("Dark", (s * 2.6, 0.95, z0 + 1.32), (0.5, 1.0, 0.24))
        m.box("Dark", (s * 2.6, 0.95, z0 - 1.32), (0.5, 1.0, 0.24))
    for dz in (-2.7, 2.7):
        rod(m, "Steel", (0, 1.52, z0 + dz), 0.26, 4.6, "x", 12)
    m.box("Dark", (0, 1.4, z0), (6.4, 0.9, 1.5))


def running_gear(m, belly=True):
    """The frame, wheels and couplings under every car."""
    for x in (-2.9, 2.9):
        m.box("Dark", (x, 2.52, 0), (0.7, 0.86, 32.8))
    m.box("Dark", (0, 2.6, 0), (5.0, 0.66, 32.6))
    for z0 in (-10.4, 10.4):
        bogie(m, z0)
    for s in (-1, 1):
        m.box("Dark", (0, 2.1, s * 16.7), (8.3, 1.28, 0.46))
        # the coupler: a shank, a knuckle, an air hose
        m.box("Steel", (0, 2.4, s * 17.35), (0.66, 0.7, 0.9))
        m.prism("Steel", [(-0.72, s * 17.8), (0.5, s * 17.8), (0.74, s * 18.1), (0.6, s * 18.42), (0.05, s * 18.3), (-0.2, s * 18.05), (-0.72, s * 18.3)], 2.3, 3.2, "y")
        m.tube("Dark", [(1.5, 2.5, s * 16.9), (1.5, 2.1, s * 17.5), (1.35, 1.7, s * 17.9), (1.1, 1.75, s * 18.3)], 0.13, 8)
        for x in (-3.6, 3.6):
            # a step at each corner
            m.box("Steel", (x, 1.2, s * 15.7), (0.9, 0.12, 1.3))
            for e in (-1, 1):
                m.beam("Steel", (x + math.copysign(0.3, x), 1.25, s * 15.7 + e * 0.58), (x + math.copysign(0.3, x), 2.6, s * 15.7 + e * 0.58), 0.12, 0.12)
    if belly:
        # brake cylinder, reservoir and rods under the middle
        turned(m, "Steel", (1.6, 1.75, 0.4), [(-1.9, 0.0), (-1.8, 0.4), (-1.55, 0.58), (1.55, 0.58), (1.8, 0.4), (1.9, 0.0)], "z", 16)
        turned(m, "Dark", (-1.7, 1.8, -0.8), [(-1.2, 0.0), (-1.2, 0.5), (0.9, 0.5), (1.1, 0.3), (1.1, 0.0)], "z", 16)
        m.beam("Steel", (-1.7, 1.8, 0.2), (-1.7, 1.7, 5.0), 0.16, 0.16)


def ladder(m, key, x, z, lo, hi, off=0.5):
    """Up a side at `x`, on brackets."""
    out = math.copysign(off, x)
    for dz in (-0.85, 0.85):
        m.cyl(key, (x + out, lo, z + dz), (x + out, hi, z + dz), 0.11, seg=8)
        for y in (lo + 0.5, (lo + hi) / 2, hi - 0.4):
            m.beam(key, (x - math.copysign(0.02, x), y, z + dz), (x + out, y, z + dz), 0.13, 0.13)
    n = int((hi - lo - 0.5) / 1.0)
    for i in range(n):
        m.cyl(key, (x + out, lo + 0.6 + i * 1.0, z - 0.85), (x + out, lo + 0.6 + i * 1.0, z + 0.85), 0.1, seg=8)


def walkway(m, y, z0, z1, wide=2.8, feet=0.3):
    """Grating along a roof on short feet."""
    n = int((z1 - z0) / 3.4)
    for i in range(n + 1):
        z = z0 + 0.4 + (z1 - z0 - 0.8) * i / n
        m.box("Dark", (0, y - feet, z), (wide * 0.9, feet, 0.24))
    for x in (-wide / 2, -wide / 6, wide / 6, wide / 2):
        m.box("Steel", (x, y, (z0 + z1) / 2), (0.2, 0.14, z1 - z0))
    for i in range(int((z1 - z0) / 0.75)):
        m.box("Steel", (0, y + 0.02, z0 + 0.4 + i * 0.75), (wide - 0.24, 0.08, 0.16))


def section(half, y0, y1, r, n=6):
    """A body's cross section: square at the bottom, rounded at the shoulders."""
    pts = [(half, y0)]
    for i in range(n + 1):
        a = math.pi / 2 * i / n
        pts.append((half - r + r * math.cos(a), y1 - r + r * math.sin(a)))
    for i in range(n + 1):
        a = math.pi / 2 + math.pi / 2 * i / n
        pts.append((-half + r + r * math.cos(a), y1 - r + r * math.sin(a)))
    return pts + [(-half, y0)]


def nose(half, front, back=-8.0, start=-9.6, n=18, power=0.62):
    """A plan of the front at one height, from its right side round to its left: (x, z)."""
    pts = [(half, back)]
    for i in range(n + 1):
        a = math.pi * i / n
        c, s = math.cos(a), math.sin(a)
        pts.append((half * math.copysign(abs(c) ** power, c), start - (abs(front) - abs(start)) * max(s, 0) ** (power if s > 0 else 1)))
    return pts + [(-half, back)]


def engine():
    m = Model("RailEngine")
    gear_mats(m)
    m.mat("Body", RED, "Paint", bevel=0.05, angle=40)
    m.mat("Cream", CREAM, "Paint", angle=40)
    m.mat("Trim", GOLD, "Paint", bevel=0.03, angle=40)
    m.mat("Windows", GLASS, "Glass", angle=40)
    m.mat("Lamp", rgb(255, 244, 206), "Lamp", angle=40)
    running_gear(m, belly=False)
    # the fuel tank
    m.prism("Dark", [(-3.4, 1.0), (-2.6, 0.62), (2.6, 0.62), (3.4, 1.0), (3.4, 2.5), (-3.4, 2.5)], -4.6, 4.6, "z")
    for z in (-3.2, 0, 3.2):
        m.box("Steel", (0, 0.56, z), (6.0, 0.1, 0.4))
    # the body, and the front of it drawn out into a rounded nose under a raked windshield
    H = 4.3
    m.prism("Body", section(H, 3.4, 12.2, 1.5), -7.9, 16.4, "z")
    levels = [(3.0, -16.7, H - 0.25), (3.5, -17.0, H), (5.4, -17.0, H), (6.6, -16.7, H), (7.6, -15.9, H), (8.3, -14.8, H - 0.02), (8.65, -13.3, H - 0.04),
              (8.8, -12.5, H - 0.05), (10.4, -11.75, H - 0.12), (11.5, -11.2, H - 0.45), (12.05, -10.6, H - 1.1), (12.3, -10.0, H - 1.9)]
    m.loft("Body", [[(x, y, z) for x, z in nose(h, f)] for y, f, h in levels])
    # a cream band with a gold line under it, all the way round
    for key, y0, y1, out in (("Cream", 5.5, 6.9, 0.07), ("Trim", 5.1, 5.4, 0.1), ("Trim", 7.0, 7.2, 0.1)):
        f0, f1 = (-17.0 if y0 < 5.5 else -17.0), (-16.62 if y1 < 7.0 else -16.35) if y1 > 5.6 else -17.0
        m.loft(key, [[(x, y, z) for x, z in nose(H + out, f - out, back=-7.7)] for y, f in ((y0, f0), (y1, f1))])
        for s in (-1, 1):
            m.box(key, (s * (H + out / 2), y0, 4.35), (out * 1.9, y1 - y0, 24.1))
    # the windshield: two panes raked with it, a post between, visors over
    for s in (-1, 1):
        a = (s * 0.22, 9.15, -12.42)
        b = (s * 2.75, 9.15, -12.02)
        c = (s * 2.62, 10.95, -11.2)
        d = (s * 0.22, 10.95, -11.62)
        m.slab("Dark", [a, b, c, d], 0.3)
        def inset(p, q, t=0.09):
            return tuple(u + (v - u) * t for u, v in zip(p, q))
        glass = [inset(a, c), inset(b, d), inset(c, a), inset(d, b)]
        nrm = (Vector(b) - Vector(a)).cross(Vector(d) - Vector(a)).normalized()
        if nrm.z > 0:
            nrm = -nrm
        m.slab("Windows", [tuple(Vector(p) + nrm * 0.17) for p in glass], 0.1)
        # the cab's side windows and doors
        m.box("Dark", (s * (H + 0.02), 8.5, -9.3), (0.24, 2.4, 2.5))
        m.box("Windows", (s * (H + 0.11), 8.7, -9.3), (0.16, 2.0, 2.1))
        m.box("Dark", (s * (H + 0.02), 3.7, -5.9), (0.16, 7.4, 2.5))
        m.box("Body", (s * (H + 0.06), 3.86, -5.9), (0.2, 7.08, 2.2))
        m.box("Cream", (s * (H + 0.1), 5.5, -5.9), (0.2, 1.4, 2.16))
        m.box("Windows", (s * (H + 0.12), 8.6, -5.9), (0.16, 1.7, 1.4))
        for dz in (-1.6, 1.6):
            m.cyl("Trim", (s * (H + 0.42), 3.6, -5.9 + dz), (s * (H + 0.42), 7.9, -5.9 + dz), 0.1, seg=8)
            for y in (3.7, 7.8):
                m.beam("Trim", (s * H, y, -5.9 + dz), (s * (H + 0.42), y, -5.9 + dz), 0.12, 0.12)
        for k in range(3):
            m.box("Steel", (s * 3.95, 0.95 + k * 0.72, -5.9), (0.9, 0.12, 2.0))
        # round windows and panels of louvers down the side
        for z in (-2.6, 4.2, 11.0):
            turned(m, "Dark", (s * H, 9.3, z), [(-0.05, 0.98), (s * 0.12, 0.98), (s * 0.18, 0.86), (s * 0.18, 0.0)], "x", 24)
            turned(m, "Windows", (s * (H + 0.16), 9.3, z), [(-0.05, 0.74), (s * 0.08, 0.74), (s * 0.12, 0.6), (s * 0.12, 0.0)], "x", 24)
        for z in (0.8, 7.6, 14.2):
            w = 4.4 if z < 14 else 2.6
            m.box("Dark", (s * (H - 0.02), 7.9, z), (0.14, 2.8, w))
            for k in range(6):
                y = 8.02 + k * 0.45
                m.hexa("Steel", [(s * (H + 0.03), y, z - w / 2 + 0.15), (s * (H + 0.24), y, z - w / 2 + 0.15), (s * (H + 0.24), y, z + w / 2 - 0.15), (s * (H + 0.03), y, z + w / 2 - 0.15),
                                 (s * (H + 0.03), y + 0.3, z - w / 2 + 0.15), (s * (H + 0.08), y + 0.3, z - w / 2 + 0.15), (s * (H + 0.08), y + 0.3, z + w / 2 - 0.15), (s * (H + 0.03), y + 0.3, z + w / 2 - 0.15)])
        # lamps low on the nose, and flag brackets
        turned(m, "Dark", (s * 2.75, 4.35, -16.35), [(0.3, 0.62), (-0.52, 0.62), (-0.6, 0.5), (-0.6, 0.0)], "z", 18)
        turned(m, "Lamp", (s * 2.75, 4.35, -16.93), [(0, 0.44), (-0.08, 0.4), (-0.14, 0.0)], "z", 18)
        # number boards beside the big lamp
        m.box("Dark", (s * 2.05, 7.55, -15.75), (1.7, 0.75, 0.5), turn=kit.turn_y(s * -17) @ kit.turn_x(16))
        m.beam("Steel", (s * 1.2, 11.2, -11.5), (s * 1.55, 9.4, -12.45), 0.07, 0.07)
        # skirts between the bogies
        m.box("Body", (s * 3.95, 2.3, 0), (0.4, 1.2, 10.4))
    # the big headlamp in the nose, in a chrome ring
    turned(m, "Steel", (0, 7.75, -15.2), [(0.6, 1.0), (-0.95, 1.0), (-1.1, 0.88), (-1.02, 0.78), (0.6, 0.78)], "z", 26)
    turned(m, "Lamp", (0, 7.75, -16.0), [(0.2, 0.8), (-0.08, 0.8), (-0.2, 0.5), (-0.24, 0.0)], "z", 26)
    # a winged badge under it
    m.prism("Trim", [(0, 5.55), (0.55, 6.0), (2.3, 6.05), (3.0, 6.55), (0.7, 6.7), (0, 6.85), (-0.7, 6.7), (-3.0, 6.55), (-2.3, 6.05), (-0.55, 6.0)], -17.2, -16.6, "z")
    # the pilot
    m.loft("Dark", [[(x, y, z) for x, z in nose(h, f, back=-12.6, start=-13.4)] for y, f, h in ((0.75, -18.3, 4.0), (1.3, -18.1, 4.15), (3.0, -17.2, 4.1))])
    for i in range(7):
        x = -2.7 + i * 0.9
        front = 17.9 - 0.12 * x * x
        m.beam("Steel", (x, 0.95, -front - 0.42), (x * 0.96, 2.8, -front + 0.42), 0.22, 0.16)
    # up top: a walk, fans, exhausts, a vent, a horn, a beacon
    for z in (6.2, 10.4, 14.0):
        r = 1.75 if z < 14 else 1.35
        m.lathe("Dark", (0, 12.1, z), [(r + 0.1, 0), (r + 0.1, 0.42), (r - 0.12, 0.52), (r - 0.2, 0.3)], 28)
        for i in range(5):
            a = math.pi * i / 5
            m.beam("Steel", ((r - 0.2) * math.cos(a), 12.48, z + (r - 0.2) * math.sin(a)), (-(r - 0.2) * math.cos(a), 12.48, z - (r - 0.2) * math.sin(a)), 0.13, 0.1)
        m.lathe("Steel", (0, 12.45, z), [(0.4, 0), (0.36, 0.14), (0.0, 0.18)], 14)
    for z in (-0.6, 2.0):
        m.prism("Dark", [(-0.8, z - 0.55), (0.8, z - 0.55), (0.95, z), (0.8, z + 0.55), (-0.8, z + 0.55), (-0.95, z)], 12.1, 12.85, "y")
    m.box("Dark", (0, 12.1, -3.6), (3.4, 0.4, 2.6))
    for i in range(5):
        m.box("Steel", (0, 12.5, -4.6 + i * 0.5), (3.0, 0.08, 0.2))
    for x, long in ((-0.55, 1.9), (0, 2.3), (0.55, 1.6)):
        turned(m, "Trim", (x - 1.0, 12.75, -8.2), [(0, 0.12), (-long * 0.55, 0.14), (-long * 0.85, 0.24), (-long, 0.4), (-long + 0.06, 0.3), (-long * 0.8, 0.1)], "z", 14)
    m.box("Steel", (-1.0, 12.15, -8.4), (1.7, 0.5, 0.3))
    m.lathe("Trim", (1.4, 12.2, -8.4), [(0.42, 0), (0.42, 0.2), (0.34, 0.24), (0.34, 0.6), (0.2, 0.76), (0, 0.8)], 16)
    # the back: a door and the diaphragm to the next car
    m.box("Dark", (0, 3.4, 16.45), (3.0, 7.4, 0.5))
    m.box("Body", (0, 3.6, 16.62), (2.2, 6.8, 0.3))
    m.box("Windows", (0, 7.8, 16.72), (1.2, 1.6, 0.18))
    return m


def tank():
    m = Model("RailTank")
    gear_mats(m)
    m.mat("Body", rgb(232, 228, 216), "Paint", angle=50)
    m.mat("Trim", TEAL, "Paint", angle=50)
    m.mat("Rung", GOLD, "Metal", angle=40)
    running_gear(m)
    y, r, seg = 7.55, 3.95, 40
    rings = []
    for z, k in ((-15.7, 0.02), (-15.6, 0.3), (-15.3, 0.6), (-14.7, 0.84), (-13.9, 0.96), (-13.0, 1.0), (13.0, 1.0), (13.9, 0.96), (14.7, 0.84), (15.3, 0.6), (15.6, 0.3), (15.7, 0.02)):
        rings.append([(r * k * math.cos(math.tau * i / seg), y + r * k * math.sin(math.tau * i / seg), z) for i in range(seg)])
    m.loft("Body", rings)
    turned(m, "Trim", (0, y, 0), [(-2.9, r - 0.1), (-2.9, r + 0.07), (2.9, r + 0.07), (2.9, r - 0.1)], "z", seg)
    for z in (-3.35, 3.35):
        turned(m, "Trim", (0, y, z), [(-0.16, r - 0.1), (-0.16, r + 0.07), (0.16, r + 0.07), (0.16, r - 0.1)], "z", seg)
    # straps with buckles, over saddles
    for z in (-12.2, -7.0, 7.0, 12.2):
        turned(m, "Steel", (0, y, z), [(-0.2, r - 0.1), (-0.2, r + 0.09), (0.2, r + 0.09), (0.2, r - 0.1)], "z", seg)
        for s in (-1, 1):
            m.box("Dark", (s * (r + 0.08), y - 0.5, z), (0.34, 1.0, 0.62))
    for z in (-10.4, 10.4):
        m.prism("Dark", [(-3.7, 3.3), (3.7, 3.3), (3.5, 5.6), (2.3, 4.5), (0, 3.75), (-2.3, 4.5), (-3.5, 5.6)], z - 1.1, z + 1.1, "z")
    # an end platform with a rail round it
    for s in (-1, 1):
        m.box("Dark", (0, 3.3, s * 15.7), (8.4, 0.24, 1.9))
        for x in (-4.0, -1.4, 1.4, 4.0):
            m.cyl("Rung", (x, 3.5, s * 16.4), (x, 6.2, s * 16.4), 0.1, seg=8)
        for h in (4.9, 6.2):
            m.tube("Rung", [(-4.0, h, s * 14.9), (-4.0, h, s * 16.4), (4.0, h, s * 16.4), (4.0, h, s * 14.9)], 0.1, 8)
        ring(m, "Rung", (2.7, 5.4, s * 16.62), 0.78, 0.09, "z")
        m.beam("Rung", (1.95, 5.4, s * 16.62), (3.45, 5.4, s * 16.62), 0.1, 0.1)
        m.beam("Rung", (2.7, 4.65, s * 16.62), (2.7, 6.15, s * 16.62), 0.1, 0.1)
        # the way down one side
        ladder(m, "Rung", s * 4.05, 12, 3.4, 9.3, 0.6)
        for dz in (-0.85, 0.85):
            m.tube("Rung", [(s * 4.65, 9.3, 12 + dz), (s * 4.3, 10.4, 12 + dz), (s * 3.3, 11.5, 12 + dz), (s * 1.9, 12.15, 12 + dz)], 0.11, 8)
        for t in ((4.42, 10.05), (3.82, 10.95), (2.9, 11.72)):
            m.cyl("Rung", (s * t[0], t[1], 11.15), (s * t[0], t[1], 12.85), 0.1, seg=8)
        # a warning diamond on a plate
        m.prism("Rung", [(8.8, y - 1.2), (10.0, y), (8.8, y + 1.2), (7.6, y)], *sorted((s * (r - 0.1), s * (r + 0.14))), "x")
        m.prism("Dark", [(8.8, y - 0.8), (9.6, y), (8.8, y + 0.8), (8.0, y)], *sorted((s * (r - 0.1), s * (r + 0.18))), "x")
    # the valve dome and its hatch, the walk either side of it
    m.lathe("Body", (0, 11.2, 0), [(1.7, 0), (1.7, 0.75), (1.55, 0.95), (0, 1.0)], 26)
    m.lathe("Steel", (0, 12.18, 0), [(1.0, 0), (1.0, 0.16), (0.85, 0.24), (0, 0.24)], 22)
    for i in range(6):
        a = math.tau * i / 6
        m.lathe("Dark", (1.3 * math.cos(a), 12.1, 1.3 * math.sin(a)), [(0.14, 0), (0.14, 0.2), (0, 0.24)], 8)
    walkway(m, 12.25, -12.9, -2.1, feet=0.95)
    walkway(m, 12.25, 2.1, 12.9, feet=0.95)
    m.cyl("Steel", (0, 3.8, 0), (0, 2.0, 0), 0.5, seg=16)
    m.lathe("Steel", (0, 1.6, 0), [(0.7, 0), (0.7, 0.35), (0.4, 0.5)], 16)
    return m


def box_car():
    m = Model("RailBox")
    gear_mats(m)
    m.mat("Body", rgb(172, 88, 62), "Paint", bevel=0.06, angle=35)
    m.mat("Trim", rgb(206, 118, 80), "Paint", bevel=0.05, angle=35)
    m.mat("Cream", CREAM, "Paint", angle=35)
    m.mat("Rung", GOLD, "Metal", angle=40)
    running_gear(m)
    m.box("Trim", (0, 3.36, 0), (8.5, 0.6, 32.4))
    m.box("Body", (0, 3.98, 0), (8.0, 7.7, 31.8))
    # a corrugated roof with a walk along it
    m.prism("Trim", [(-4.4, 11.5), (4.4, 11.5), (4.4, 11.8), (1.3, 12.12), (-1.3, 12.12), (-4.4, 11.8)], -16.2, 16.2, "z")
    for i in range(12):
        z = -14.85 + i * 2.7
        for s in (-1, 1):
            m.beam("Body", (s * 1.45, 12.12, z), (s * 4.3, 11.84, z), 0.4, 0.2)
    walkway(m, 12.42, -15.6, 15.6, 2.4)
    for s in (-1, 1):
        # pressed ribs, posts at the corners
        for i in range(17):
            z = -14.4 + i * 1.8
            if abs(z) > 4.4 and abs(z - 12) > 1.2:
                m.hexa("Body", [
                    (s * 3.95, 4.3, z - 0.45), (s * 4.2, 4.3, z - 0.22), (s * 4.2, 4.3, z + 0.22), (s * 3.95, 4.3, z + 0.45),
                    (s * 3.95, 11.2, z - 0.45), (s * 4.2, 11.2, z - 0.22), (s * 4.2, 11.2, z + 0.22), (s * 3.95, 11.2, z + 0.45)])
        for z in (-15.75, 15.75):
            m.box("Trim", (s * 3.95, 3.98, z), (0.7, 7.5, 0.7))
        # the door: a frame, panels, a rail to slide on, bars and a hasp
        m.box("Trim", (s * 4.08, 3.98, 0), (0.36, 7.5, 8.2))
        for k in range(3):
            y = 4.3 + k * 2.35
            for z in (-1.95, 1.95):
                m.box("Body", (s * 4.24, y, z), (0.24, 2.1, 3.5))
                m.box("Trim", (s * 4.35, y + 0.35, z), (0.14, 1.4, 2.8))
        m.box("Dark", (s * 4.35, 11.2, 1.8), (0.4, 0.3, 12.4))
        m.box("Dark", (s * 4.35, 3.72, 1.8), (0.4, 0.24, 12.4))
        for z in (-3.0, 3.0):
            rod(m, "Dark", (s * 4.5, 11.1, z), 0.3, 0.22, "x", 14)
        for z in (-3.72, 3.72):
            m.cyl("Steel", (s * 4.48, 4.0, z), (s * 4.48, 11.0, z), 0.12, seg=8)
            m.box("Steel", (s * 4.56, 6.7, z - 0.4 * (1 if z > 0 else -1)), (0.16, 0.24, 1.1))
        # a stenciled panel: stripes and a roundel
        m.box("Cream", (s * 4.24, 8.4, -10.0), (0.06, 1.5, 4.8))
        for k in range(3):
            m.box("Body", (s * 4.29, 8.62 + k * 0.42, -10.6 + k * 0.3), (0.05, 0.2, 3.0))
        ladder(m, "Rung", s * 4.0, 12, 3.6, 12.3, 0.55)
        # the ends: ribs across, and a brake wheel on one
        for k in range(6):
            m.hexa("Body", [(-3.5, 4.5 + k * 1.15, s * 15.85), (3.5, 4.5 + k * 1.15, s * 15.85), (3.5, 5.2 + k * 1.15, s * 15.85), (-3.5, 5.2 + k * 1.15, s * 15.85),
                            (-3.4, 4.65 + k * 1.15, s * 16.12), (3.4, 4.65 + k * 1.15, s * 16.12), (3.4, 5.05 + k * 1.15, s * 16.12), (-3.4, 5.05 + k * 1.15, s * 16.12)])
    ring(m, "Rung", (-2.6, 9.4, 16.4), 0.82, 0.09, "z")
    for a in (0, 60, 120):
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        m.beam("Rung", (-2.6 - 0.8 * c, 9.4 - 0.8 * s, 16.4), (-2.6 + 0.8 * c, 9.4 + 0.8 * s, 16.4), 0.1, 0.1)
    rod(m, "Dark", (-2.6, 9.4, 16.2), 0.2, 0.7, "z", 10)
    return m


def container(m, key, z, door):
    """7.4 wide, 8.5 high, 14.8 long: corrugated walls between posts, doors at the `door` end."""
    y0, y1, w, d = 3.98, 12.44, 3.7, 7.4
    m.box(key, (0, y0 + 0.2, z), (2 * w - 0.7, y1 - y0 - 0.4, 2 * d - 0.7))
    for s in (-1, 1):
        for e in (-1, 1):
            m.box(key, (s * (w - 0.24), y0, z + e * (d - 0.24)), (0.5, y1 - y0, 0.5))
            for y in (y0 - 0.02, y1 - 0.56):
                m.box("Steel", (s * (w - 0.27), y, z + e * (d - 0.3)), (0.66, 0.6, 0.72))
        for y in (y0 + 0.02, y1 - 0.5):
            m.box(key, (s * (w - 0.2), y, z), (0.42, 0.48, 2 * d - 1.4))
            m.box(key, (0, y, z + s * (d - 0.2)), (2 * w - 1.3, 0.48, 0.42))
        for i in range(12):
            q = z - 5.95 + i * 1.08
            m.hexa(key, [(s * (w - 0.38), y0 + 0.5, q - 0.42), (s * (w - 0.08), y0 + 0.5, q - 0.22), (s * (w - 0.08), y0 + 0.5, q + 0.22), (s * (w - 0.38), y0 + 0.5, q + 0.42),
                         (s * (w - 0.38), y1 - 0.5, q - 0.42), (s * (w - 0.08), y1 - 0.5, q - 0.22), (s * (w - 0.08), y1 - 0.5, q + 0.22), (s * (w - 0.38), y1 - 0.5, q + 0.42)])
    for i in range(12):
        q = z - 5.95 + i * 1.08
        m.box(key, (0, y1 - 0.24, q), (6.2, 0.12, 0.5))
    f = z + door * (d - 0.2)
    for x in (-1.6, 1.6):
        m.box(key, (x, y0 + 0.55, f - door * 0.1), (3.0, y1 - y0 - 1.1, 0.3))
        for dx in (-0.85, 0.85):
            m.cyl("Steel", (x + dx, y0 + 0.3, f + door * 0.16), (x + dx, y1 - 0.3, f + door * 0.16), 0.1, seg=8)
            for y in (y0 + 0.7, y0 + 4.0, y1 - 0.9):
                m.box("Steel", (x + dx, y, f + door * 0.12), (0.34, 0.24, 0.2))
        m.box("Steel", (x, y0 + 3.0, f + door * 0.24), (1.4, 0.18, 0.14))
    e = z - door * (d - 0.2)
    for i in range(6):
        m.box(key, (-2.5 + i, y0 + 0.5, e + door * 0.06), (0.5, y1 - y0 - 1.0, 0.24))


def flat_car():
    m = Model("RailFlat")
    gear_mats(m)
    m.mat("Wood", rgb(186, 136, 92), "Trim", bevel=0.04, angle=35)
    m.mat("Body", NAVY, "Paint", bevel=0.04, angle=35)
    m.mat("Trim", rgb(224, 142, 58), "Paint", bevel=0.04, angle=35)
    m.mat("Cream", CREAM, "Paint", angle=35)
    m.mat("Rung", GOLD, "Metal", angle=40)
    running_gear(m)
    for i in range(20):
        m.box("Wood", (0, 3.4, -15.4 + i * 1.62), (8.6, 0.42, 1.5))
    for s in (-1, 1):
        m.box("Dark", (s * 4.38, 2.95, 0), (0.3, 0.8, 32.2))
        for i in range(9):
            m.box("Steel", (s * 4.6, 3.0, -14 + i * 3.5), (0.22, 0.6, 0.5))
    container(m, "Body", -8, -1)
    container(m, "Trim", 8, 1)
    for s in (-1, 1):
        # what's on them: a cream wave on the blue, stripes on the orange
        m.box("Cream", (s * 3.64, 8.0, -8), (0.1, 1.7, 9.0))
        m.box("Body", (s * 3.7, 8.35, -8), (0.06, 0.3, 7.6))
        m.box("Body", (s * 3.7, 8.95, -8), (0.06, 0.3, 7.6))
        for k in range(3):
            m.box("Cream", (s * 3.65, 6.3 + k * 0.9, 4.6), (0.08, 0.5, 5.6 - k * 1.2))
        ladder(m, "Rung", s * 3.62, 12, 4.1, 12.5, 0.75)
    return m


def cargo_car():
    m = Model("RailCargo")
    gear_mats(m)
    m.mat("Body", rgb(66, 74, 100), "Paint", bevel=0.07, angle=35)
    m.mat("Plate", rgb(92, 102, 132), "Paint", bevel=0.06, angle=35)
    m.mat("Gold", GOLD, "Paint", bevel=0.04, angle=35)
    m.mat("Slit", rgb(24, 26, 34), "Trim", angle=35)
    m.mat("Lamp", rgb(255, 92, 72), "Lamp", angle=40)
    running_gear(m)
    m.prism("Body", section(4.05, 3.4, 12.0, 0.9, 4), -16.0, 16.0, "z")
    m.box("Gold", (0, 3.3, 0), (8.5, 0.5, 32.3))
    for s in (-1, 1):
        # armor plates, bolted on, with gun slits and grilles
        for z in (-13.0, -8.0, 8.0, 13.0):
            m.box("Plate", (s * 4.08, 4.1, z), (0.34, 6.6, 4.5))
            for y in (4.45, 10.1):
                for dz in (-1.9, -0.65, 0.65, 1.9):
                    rod(m, "Steel", (s * 4.28, y, z + dz), 0.15, 0.14, "x", 8)
            m.box("Slit", (s * 4.24, 8.4, z), (0.1, 0.55, 2.6))
            m.box("Steel", (s * 4.3, 9.0, z), (0.3, 0.16, 3.0))
            for k in range(3):
                m.box("Slit", (s * 4.24, 5.1 + k * 0.6, z), (0.1, 0.24, 1.8))
        for z in (-15.72, -10.5, -5.4, 5.4, 10.5, 15.72):
            m.box("Body", (s * 4.1, 3.85, z), (0.5, 7.3, 0.42))
        # the way in: a vault door in a gold frame
        m.box("Gold", (s * 4.1, 3.85, 0), (0.44, 7.4, 8.6))
        m.box("Plate", (s * 4.24, 4.2, 0), (0.34, 6.7, 7.8))
        turned(m, "Steel", (s * 4.4, 7.55, 0), [(-s * 0.05, 2.95), (s * 0.16, 2.95), (s * 0.24, 2.8), (s * 0.24, 0.0)], "x", 36)
        turned(m, "Body", (s * 4.62, 7.55, 0), [(-s * 0.05, 2.45), (s * 0.08, 2.45), (s * 0.12, 2.35), (s * 0.12, 0.0)], "x", 36)
        for i in range(12):
            a = math.tau * i / 12
            rod(m, "Gold", (s * 4.7, 7.55 + 2.62 * math.cos(a), 2.62 * math.sin(a)), 0.15, 0.12, "x", 10)
        ring(m, "Gold", (s * 4.9, 7.55, 0), 1.25, 0.13, "x", 28)
        for i in range(3):
            a = math.pi * i / 3 + 0.3
            m.beam("Gold", (s * 4.86, 7.55 + 1.16 * math.cos(a), 1.16 * math.sin(a)), (s * 4.86, 7.55 - 1.16 * math.cos(a), -1.16 * math.sin(a)), 0.16, 0.16)
        rod(m, "Gold", (s * 4.82, 7.55, 0), 0.34, 0.36, "x", 16)
        # stripes along the bottom of the door
        for k in range(8):
            z = -3.4 + k * 0.97
            m.hexa("Gold" if k % 2 else "Slit", [(s * 4.3, 4.25, z - 0.45), (s * 4.46, 4.25, z - 0.45), (s * 4.46, 4.25, z + 0.45), (s * 4.3, 4.25, z + 0.45),
                                                 (s * 4.3, 4.7, z - 0.15), (s * 4.46, 4.7, z - 0.15), (s * 4.46, 4.7, z + 0.75), (s * 4.3, 4.7, z + 0.75)])
        # the ends: a cross brace and a red lamp each side
        m.box("Plate", (0, 4.2, s * 16.05), (6.6, 6.6, 0.3))
        for e in (-1, 1):
            m.beam("Body", (-3.0 * e, 4.6, s * 16.26), (3.0 * e, 10.4, s * 16.26), 0.5 - 0.06 * e, 0.4)
            rod(m, "Dark", (e * 3.55, 10.9, s * 16.1), 0.42, 0.5, "z", 16)
            rod(m, "Lamp", (e * 3.55, 10.9, s * 16.4), 0.3, 0.16, "z", 16)
    # the roof: plates and hatches, low enough to walk on
    for i in range(6):
        m.box("Plate", (0, 11.94, -13.3 + i * 5.32), (5.6, 0.34, 4.9))
    for z in (-10.6, 10.6):
        m.lathe("Steel", (0, 12.26, z), [(1.2, 0), (1.2, 0.14), (1.0, 0.24), (0, 0.24)], 24)
        m.tube("Gold", [(-0.5, 12.5, z), (-0.5, 12.66, z), (0.5, 12.66, z), (0.5, 12.5, z)], 0.08, 6)
    return m


MAKERS = (track, portal, tunnel, engine, tank, box_car, flat_car, cargo_car)
VIEWS = {
    "RailTrack": ((-13, 9, -26), (0, 0, -8), 34),
    "RailPortal": ((-16, 13, -72), (0, 12, 0), 38),
    "RailTunnel": ((-3, 5, -14), (0, 8, 12), 24),
    "RailEngine": ((-30, 13, -38), (0, 6.6, -2), 40),
}


def main():
    kit.style.reset_scene()
    only = sys.argv[sys.argv.index("only") + 1].split(",") if "only" in sys.argv else None
    roots = [r for r in (make().finish() for make in MAKERS if not only or any(o.lower() in make.__name__ for o in only))]
    if "preview" in sys.argv:
        out = sys.argv[sys.argv.index("preview") + 1]
        for i, r in enumerate(roots):
            kit.place(r, i * 120, 0, 0)
        for i, r in enumerate(roots):
            at, to, lens = VIEWS.get(r.name, ((-32, 14, -34), (0, 6.6, 0), 42))
            kit.shoot(out, r.name, (at[0] + i * 120, at[1], at[2]), (to[0] + i * 120, to[1], to[2]), lens, (1100, 700))
            if r.name == "RailEngine":
                kit.shoot(out, "RailEngine2", (i * 120 + 9, 9, -52), (i * 120, 6.4, -14), 60, (1100, 700))
        kit.reset(roots)
    if not only:
        kit.bundle(roots, "Rail")
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(kit.style.ART_DIR, "rail.blend"))


if __name__ == "__main__":
    main()
