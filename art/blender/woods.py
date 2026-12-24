"""Ridgeback's places and the legends': Ada's Mill (as it was, burned, and three stages of building it again),
the fire lookout, Boone's cabin, Cutter's camp, the hives and the old speedway.

    blender --background --python art/blender/woods.py -- [preview <folder>] [only mill,burned]
"""

import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from talekit import (ASH, CHAR, CREAM, DARK, FIRE, GLASS, GOLD, GREEN, IRON, LEAF, MOSS, NAVY, RED, ROCK, SLATE, STEEL, STONE, TEAL, WARM,  # noqa: E402,F401
                     WHITE, WOOD, WOOD_DARK, WOOD_GRAY, WOOD_PALE, Tale, build, move, rgb, turn_x, turn_y, turn_z)

LOG = rgb(156, 108, 72)


def log_pile(m, bark, end, at, rows=3, long=12, r=0.8, yaw=0):
    """Logs stacked along x."""
    with m.at(move(*at) @ turn_y(yaw)):
        for row in range(rows):
            n = rows + 2 - row
            for i in range(n):
                z = (i - (n - 1) / 2) * r * 2.02
                y = r + row * r * 1.76
                off = m.rng.uniform(-0.5, 0.5)
                m.cyl(bark, (-long / 2 + off, y, z), (long / 2 + off, y, z), r, seg=12)
                with m.hush():
                    for s in (-1, 1):
                        x = off + s * long / 2
                        m.cyl(end, (x - 0.04, y, z), (x + 0.04, y, z), r * 0.82, seg=12)


def generator(m, burnt=False):
    """In its shed, whatever's left of that; the tag hangs on its side (spot Tag)."""
    m.box("Iron", (0, 0.3, 0), (5, 0.5, 3))
    m.box("Machine", (-0.6, 0.8, 0), (3.2, 2.4, 2.4))
    m.cyl("Iron", (1.0, 2.0, 0), (2.4, 2.0, 0), 1.0, seg=16)
    m.cyl("Iron", (-1.6, 3.2, 0.6), (-1.6, 4.8, 0.6), 0.22, seg=10)
    m.box("Iron", (0.2, 3.2, 0), (1.4, 0.3, 1.6))
    for k in range(4):
        m.box("Iron", (-0.6 + (k - 1.5) * 0.6, 1.3, -1.24), (0.3, 1.3, 0.1))
    m.box("Tag", (0.75, 2.3, -1.3), (0.6, 0.8, 0.05), turn_z(8))
    m.spot("Tag", 0.75, 2.7, -1.4, 0)


def wheel(m, wood, iron, at, r=8.0, wide=3.4, broken=0):
    """A water wheel on an axle along x."""
    x, y, z = at
    n = 16
    for s in (-1, 1):
        ring = [(x + s * wide / 2, y + (r - 0.6) * math.cos(math.tau * i / 24), z + (r - 0.6) * math.sin(math.tau * i / 24)) for i in range(24)]
        if not broken:
            m.tube(wood, ring, 0.35, 6, loop=True)
        else:
            m.tube(wood, ring[: 24 - broken], 0.35, 6)
        for i in range(8):
            a = math.tau * i / 8
            if broken and i in (6, 7):
                continue
            m.beam(wood, (x + s * wide / 2, y, z), (x + s * wide / 2, y + (r - 0.6) * math.cos(a), z + (r - 0.6) * math.sin(a)), 0.45)
    for i in range(n):
        if broken and i > n - broken * 0.8:
            continue
        a = math.tau * i / n
        with m.at(move(x, y, z) @ turn_x(math.degrees(a))):
            m.box(wood, (0, r - 1.6, 0), (wide - 0.4, 1.7, 0.2), turn_x(14))
    m.cyl(iron, (x - wide / 2 - 1.5, y, z), (x + wide / 2 + 1.5, y, z), 0.5, seg=12)


def saw(m, at, burnt=False):
    """The saw bench: a long table on rollers, the round blade in the middle."""
    with m.at(move(*at)):
        m.box("Beam", (0, 2.0, 0), (16, 0.5, 4))
        for x in (-7, -2.5, 2.5, 7):
            for z in (-1.6, 1.6):
                m.box("Beam", (x, 0, z), (0.6, 2.0, 0.6))
        m.cyl("Iron", (0, 2.6, 0.12), (0, 2.6, -0.12), 2.2, seg=26)
        m.cyl("Dark", (0, 2.6, 0.2), (0, 2.6, -0.2), 0.5, seg=12)
        with m.hush():
            for i in range(26):
                a = math.tau * i / 26
                m.box("Iron", (2.24 * math.cos(a), 2.6 + 2.24 * math.sin(a) - 0.12, 0), (0.26, 0.26, 0.2), turn_z(math.degrees(a) + 45))
        for x in (-6.5, -4.5, 4.5, 6.5):
            m.cyl("Iron", (x, 2.6, -1.8), (x, 2.6, 1.8), 0.22, seg=10)


def mill_mats(m, wood, roof, beam):
    m.mat("Wood", wood, "Trim", bevel=0.05)
    m.mat("Beam", beam, "Trim", bevel=0.06)
    m.mat("Roof", roof, "Roof", bevel=0.05)
    m.mat("Stone", STONE, "Wall", bevel=0.12)
    m.mat("Iron", IRON, "Metal", angle=30)
    m.mat("Dark", DARK, "Trim", bevel=0.03)
    m.mat("Bark", WOOD_DARK, "Trim", angle=50)
    m.mat("End", WOOD_PALE, "Trim", angle=40)
    m.mat("Machine", rgb(196, 122, 62), "Paint", bevel=0.05)
    m.mat("Tag", CREAM, "Trim")


W, D = 46, 32  # the mill's floor


def frame(m, h=13, posts=None, rafters=True, rise=10, only=None):
    """Its timber frame: posts, plates and rafters, the ridge along x."""
    xs = [-W / 2 + 0.6 + i * (W - 1.2) / 5 for i in range(6)]
    for i, x in enumerate(xs):
        for s in (-1, 1):
            if posts and (i, s) not in posts:
                continue
            m.box("Beam", (x, 0.8, s * (D / 2 - 0.6)), (0.9, h, 0.9))
        if rafters and (only is None or i in only):
            m.beam("Beam", (x, 0.8 + h - 0.5, -D / 2 + 0.6), (x, 0.8 + h - 0.5, D / 2 - 0.6), 0.7, 0.9)
            for s in (-1, 1):
                m.beam("Beam", (x, 0.8 + h - 0.9, s * (D / 2 - 0.3)), (x, 0.8 + h + rise - 1.3, 0), 0.6, 0.8)
            m.box("Beam", (x, 0.8 + h, 0), (0.7, rise - 1.7, 0.7))
    return xs


def name_board(m, y):
    """Over the doors, out in front of the eaves so the roof doesn't cut it off."""
    m.box("Cream", (0, y + 10.7, -D / 2 - 2.25), (18, 2.4, 0.3))
    for s in (-1, 1):
        m.box("Iron", (s * 8, y + 11.0, -D / 2 - 1.15), (0.25, 0.25, 1.95))


def yard(m, burnt=False):
    """What's round it: the race the wheel stands in, the generator's lean-to, stumps."""
    # the wheel stands in a stone channel along the right-hand wall
    x = W / 2 + 4
    for s in (-1, 1):
        m.box("Stone", (x + s * 3.0, -1, 0), (1.2, 2.6, 40))
    m.box("Water", (x, -0.8, 0), (4.8, 1.0, 40))
    for i, (px, pz, r) in enumerate(((-30, -20, 1.4), (-34, -12, 1.1), (-29, 18, 1.5), (31, -26, 1.2))):
        m.cyl("Bark", (px, -0.4, pz), (px, 1.3, pz), r, seg=12)
        m.cyl("End", (px, 1.3, pz), (px, 1.36, pz), r * 0.9, seg=12)


def mill():
    """Six years ago, working: the door's toward -Z, 14 wide."""
    m = Tale("MillWorking")
    mill_mats(m, rgb(178, 122, 78), rgb(150, 74, 60), rgb(124, 84, 58))
    m.mat("Water", rgb(120, 190, 216), "Glass", solid=False)
    m.mat("Glass", GLASS, "Glass")
    m.mat("Cream", CREAM, "Trim", bevel=0.04)
    m.mat("Red", RED, "Seats", bevel=0.05)
    m.mat("Glow", WARM, "Headlight", solid=False)
    m.mat("Dust", rgb(232, 200, 146), "Wall", angle=60, solid=False)
    y, h = 0.8, 13
    m.box("Stone", (0, -0.8, 0), (W + 1.5, 1.2, D + 1.5))
    m.planks("Wood", -W / 2, -D / 2, W / 2, D / 2, y, 0.4, 1.8)
    frame(m, h)
    m.wall("Wood", (-W / 2, -D / 2), (W / 2, -D / 2), y, h, 0.5, [(8, 5, 4, 5), (23, 14, 0, 10.5), (38, 5, 4, 5)], "Cream", "Glass")
    m.wall("Wood", (-W / 2, D / 2), (W / 2, D / 2), y, h, 0.5, [(10, 5, 4, 5), (23, 5, 4, 5), (36, 5, 4, 5)], "Cream", "Glass")
    for x in (-W / 2, W / 2):
        m.wall("Wood", (x, -D / 2 + 0.25), (x, D / 2 - 0.25), y, h, 0.5, [(8, 4.6, 4, 5), (24, 4.6, 4, 5)] if x < 0 else [], "Cream", "Glass")
    m.gable("Wood", "Roof", W, D, y + h, 10, over=1.8, thick=0.6, t=0.5)
    m.box("Roof", (0, y + h + 10.3, 0), (W + 3.6, 0.6, 1.2))
    for s in (-1, 1):  # the big doors, open
        m.door("Beam", "Iron", (s * 10.4, y, -D / 2 - 0.55), (6.8, 10.2), yaw=0)
    name_board(m, y)
    m.spot("Sign", 0, y + 11.9, -D / 2 - 2.45)
    saw(m, (0, y, 3))
    m.cyl("Bark", (-7, y + 3.55, 3), (-0.6, y + 3.55, 3), 0.9, seg=12)
    for k in range(3):
        m.box("End", (13.5, y + k * 0.42, -6), (4, 0.4, 14))
    m.lathe("Dust", (3, y, 6.6), [(2.6, 0), (1.8, 0.9), (0.7, 1.7), (0.1, 1.9)], 14)
    m.lathe("Dust", (-5, y, 7.4), [(1.7, 0), (1.1, 0.6), (0.1, 1.2)], 12)
    m.table("Beam", (-17, y, 11), (8, 3, 3.6))
    m.box("Red", (-19, y + 3, 11), (1.8, 1.2, 1.0))  # the radio
    m.cyl("Cream", (-15.4, y + 3, 10.8), (-15.4, y + 3.6, 10.8), 0.28, seg=12)
    m.cyl("Cream", (-14.4, y + 3, 11.2), (-14.4, y + 3.6, 11.2), 0.28, seg=12)
    m.chair("Beam", (-17, y, 7.8), 180, "Red")
    for x in (-14, 0, 14):
        m.cyl("Iron", (x, y + 9.4, 0), (x, y + h - 0.6, 0), 0.06, seg=6)
        m.lathe("Iron", (x, y + 8.8, 0), [(1.2, 0), (0.8, 0.5), (0.2, 0.8)], 16)
        m.ball("Glow", (x, y + 8.7, 0), 0.7, 10, 5)
        m.light(x, y + 8, 0, WARM, 30, 1.2, night=False)
    wheel(m, "Beam", "Iron", (W / 2 + 4, 6.4, 0))
    with m.at(move(-W / 2 - 6, 0, 6)):  # the lean-to
        m.box("Stone", (0, -0.6, 0), (9, 0.9, 8))
        m.wall("Wood", (-4.2, 4), (4.2, 4), 0.3, 6, 0.4)
        m.wall("Wood", (-4.2, -3.8), (-4.2, 3.8), 0.3, 6.6, 0.4)
        m.slab("Roof", [(-5.4, 8.0, -5), (5, 8.0, -5), (5, 6.5, 5), (-5.4, 6.5, 5)], 0.35)
        m.box("Beam", (4.2, 0.3, -3.8), (0.5, 7.6, 0.5))
        generator(m)
        m.spot("Generator", 0, 0.3, -5.5, 180)
    yard(m)
    log_pile(m, "Bark", "End", (-14, 0, -32), 3, 14)
    log_pile(m, "Bark", "End", (16, 0, -34), 2, 12, yaw=20)
    # their truck's place, and a bench by the door with two cups
    m.box("Beam", (-17, 1.6, -D / 2 - 2.4), (7, 0.3, 1.8))
    for x in (-20, -14):
        m.box("Beam", (x, 0, -D / 2 - 2.4), (0.4, 1.6, 1.5))
    for x in (-17.6, -16.4):
        m.cyl("Cream", (x, 1.9, -D / 2 - 2.4), (x, 2.45, -D / 2 - 2.4), 0.26, seg=12)
    m.spot("Door", 0, y, -11, 180)
    m.spot("Outside", 0, 0, -28, 180)
    m.spot("Truck", 34, 0, -42, 200)
    m.spot("Saw", -6, y, -1, 180)
    m.spot("Ada", -13.6, y, 5, 150)
    m.spot("Cutter", 9, y, 5.6, 200)
    m.spot("Radio", -19, y + 4.3, 11, 0)
    m.spot("Log", -14, 0, -26, 0)
    m.spot("Dance", -9, y, 0, 180)
    m.spot("Handle", -2, y + 4, -D / 2 - 1.1, 0)
    m.spot("Doors", 0, 0, -D / 2 - 3.4, 180)
    return m


def burned():
    """What's left of it: scorched posts, half a wall, the wheel, the generator."""
    m = Tale("MillBurned")
    mill_mats(m, rgb(74, 66, 66), rgb(62, 58, 64), CHAR)
    m.mat("Water", rgb(104, 150, 170), "Glass", solid=False)
    m.mat("Ash", ASH, "Wall", angle=60, solid=False)
    m.mat("Scorch", rgb(38, 34, 38), "Wall", solid=False)
    m.mat("Grass", rgb(120, 168, 88), "Wall", angle=60, solid=False)
    m.mat("Flower", rgb(244, 196, 84), "Seats", angle=60, solid=False)
    y = 0.8
    m.box("Stone", (0, -0.8, 0), (W + 1.5, 1.2, D + 1.5))
    m.box("Ash", (0, 0.4, 0), (W, 0.12, D))
    for (x, z, w, d) in ((-14, -6, 14, 16), (12, 7, 18, 14), (4, -10, 10, 7)):
        m.planks("Wood", x - w / 2, z - d / 2, x + w / 2, z + d / 2, y, 0.26, 1.8)
    xs = [-W / 2 + 0.6 + i * (W - 1.2) / 5 for i in range(6)]
    tall = {(0, -1): 9, (1, -1): 4, (2, -1): 12, (3, -1): 3, (4, -1): 7, (5, -1): 11, (0, 1): 12.6, (1, 1): 12.6, (2, 1): 12.6, (3, 1): 8, (4, 1): 5, (5, 1): 2.6}
    for (i, s), h in tall.items():
        m.box("Beam", (xs[i], y - 0.4, s * (D / 2 - 0.6)), (0.95, h, 0.95), turn_z(m.rng.uniform(-4, 4)) if h < 9 else None, taper=0.8 if h < 12 else 1)
    # the wall that's still standing, at the back on the left, and the plate along it
    m.beam("Beam", (xs[0] - 0.5, y + 12.2, D / 2 - 0.6), (xs[2] + 3, y + 12.2, D / 2 - 0.6), 0.8, 0.9)
    n = 11
    for k in range(n):
        x = -W / 2 + 0.8 + k * 1.8
        h = 12 - (0 if k < 7 else (k - 6) * 2.2) - m.rng.uniform(0, 1.0)
        m.box("Wood", (x + 0.7, y - 0.4, D / 2 - 0.02), (1.7, h, 0.4))
    for k in range(6):
        m.box("Wood", (-W / 2, y - 0.4, D / 2 - 1.6 - k * 1.8), (0.4, 9 - k * 1.3 - m.rng.uniform(0, 0.8), 1.7))
    for k in range(5):
        m.box("Wood", (W / 2 - 1.2 - k * 1.8, y - 0.4, -D / 2), (1.7, 6 - k * 0.9 - m.rng.uniform(0, 0.8), 0.4))
    # rafters come down
    for a, b in (((-20, 1.4, -10), (-6, 11.4, 14)), ((2, 1.2, -13), (12, 1.6, 6)), ((8, 1.3, 12), (20, 7, 13)), ((-4, 1.3, 10), (9, 1.5, 0)), ((16, 1.2, -9), (4, 5.4, -15))):
        m.beam("Beam", a, b, 0.7, 0.8)
    m.slab("Roof", [(-19, 1.4, 2), (-9, 1.2, -2), (-6, 3.6, 5), (-16, 4.4, 9)], 0.3)
    saw(m, (3, 0.8, 3))
    # where it started: black fanning out over the ground and wall from the generator
    with m.at(move(-W / 2 - 6, 0, 6)):
        m.box("Stone", (0, -0.6, 0), (9, 0.9, 8))
        for k, r in enumerate((5.6, 4.0, 2.4)):
            m.cyl("Scorch", (0.6, 0.3 + k * 0.02, 0), (0.6, 0.34 + k * 0.02, 0), r, seg=18)
        m.wall("Beam", (-4.2, 4), (4.2, 4), 0.3, 3, 0.4)
        m.box("Beam", (4.2, 0.3, -3.8), (0.5, 4, 0.5), turn_x(6))
        generator(m, True)
        m.spot("Generator", 0, 0.3, -5.5, 180)
        m.slab("Roof", [(-6, 0.5, -9), (-1, 0.45, -10), (0, 0.6, -6), (-5, 0.9, -5)], 0.25)
    for k in range(4):  # the marks lead inside
        m.cyl("Scorch", (-W / 2 + 1 + k * 4.4, y + 0.14, 5 - k * 1.6), (-W / 2 + 1 + k * 4.4, y + 0.17, 5 - k * 1.6), 2.6 - k * 0.45, seg=16)
        m.spot(f"Mark{k + 1}", -W / 2 + 1 + k * 4.4, y + 0.3, 5 - k * 1.6, 0)
    wheel(m, "Beam", "Iron", (W / 2 + 4, 6.4, 0), broken=6)
    yard(m)
    for k in range(26):  # things growing in it
        x, z = m.rng.uniform(-24, 22), m.rng.uniform(-17, 16)
        with m.hush():
            m.lathe("Grass", (x, 0.5, z), [(0.5, 0), (0.7, 0.4), (0.4, 1.1), (0.05, 1.6)], 6)
            if k % 3 == 0:
                m.ball("Flower", (x + 0.3, 2.2, z), 0.6, 7, 4)
        m.note("Grass", "S", (x, 0.9, z), (1, 0, 0), (0, 1, 0), (1.1, 1.3, 1.1))
    log_pile(m, "Bark", "End", (16, 0, -34), 2, 12, yaw=20)
    m.spot("Outside", 0, 0, -30, 180)
    m.spot("Door", 0, y, -14, 180)
    m.spot("Middle", -4, y, -2, 0)
    m.spot("Wall", -13, y, 10.5, 0)
    m.spot("Truck", -13, 0, 34, 0)
    m.spot("Jolene", -20, y, -8, 200)
    m.spot("Boone", -4, 0, 26, 180)
    m.spot("Lock", 2, y, -15.6, 0)
    return m


def rebuilt(stage):
    def make():
        m = Tale(f"MillStage{stage}")
        mill_mats(m, rgb(214, 164, 110), rgb(150, 74, 60), rgb(196, 146, 98))
        m.mat("Water", rgb(120, 190, 216), "Glass", solid=False)
        m.mat("Cream", CREAM, "Trim", bevel=0.04)
        m.mat("Glass", GLASS, "Glass")
        y, h = 0.8, 13
        m.box("Stone", (0, -0.8, 0), (W + 1.5, 1.2, D + 1.5))
        m.planks("Wood", -W / 2, -D / 2, W / 2 if stage > 1 else 4, D / 2, y, 0.4, 1.8)
        if stage == 1:
            frame(m, h, posts={(0, -1), (0, 1), (1, -1), (1, 1), (2, 1)}, only=(0,))
        else:
            frame(m, h)
        if stage >= 2:
            m.wall("Wood", (-W / 2, D / 2), (W / 2, D / 2), y, h if stage == 3 else 7, 0.5, [(10, 5, 4, 5), (23, 5, 4, 5), (36, 5, 4, 5)] if stage == 3 else [], "Cream", "Glass")
            m.wall("Wood", (-W / 2, -D / 2 + 0.25), (-W / 2, D / 2 - 0.25), y, h if stage == 3 else 7, 0.5)
            m.wall("Wood", (W / 2, -D / 2 + 0.25), (W / 2, D / 2 - 0.25), y, h if stage == 3 else 4, 0.5)
        if stage == 3:
            m.wall("Wood", (-W / 2, -D / 2), (W / 2, -D / 2), y, h, 0.5, [(8, 5, 4, 5), (23, 14, 0, 10.5), (38, 5, 4, 5)], "Cream", "Glass")
            m.gable("Wood", "Roof", W, D, y + h, 10, over=1.8, thick=0.6, t=0.5)
            name_board(m, y)
            m.spot("Sign", 0, y + 11.9, -D / 2 - 2.45)
            saw(m, (0, y, 3))
        # ladders, trestles and a stack of boards while there's work to do
        if stage < 3:
            for s in (-1, 1):
                m.beam("End", (-9 + s * 0.8, 0.8, -D / 2 - 5), (-9 + s * 0.8, 14, -D / 2 - 0.2), 0.22)
            for k in range(9):
                f = (k + 0.7) / 9.4
                m.beam("End", (-9.8, 0.8 + 13.2 * f, -D / 2 - 5 + 4.8 * f), (-8.2, 0.8 + 13.2 * f, -D / 2 - 5 + 4.8 * f), 0.16)
            m.table("End", (10, 0 if stage == 1 else y, -8), (8, 2.8, 2.4))
        for k in range(4 - stage):
            m.box("End", (13, k * 0.42, -26), (12, 0.4, 5))
        wheel(m, "Beam", "Iron", (W / 2 + 4, 6.4, 0), broken=0 if stage > 1 else 6)
        yard(m)
        log_pile(m, "Bark", "End", (-16, 0, -32), 2, 13)
        m.table("Beam", (-20, 0, -22), (5, 2.8, 2.6))
        for x in (-20.8, -19.4):
            m.cyl("Cream", (x, 2.8, -22), (x, 3.35, -22), 0.26, seg=12)
        m.spot("Boone", -8, y, -8, 150)
        m.spot("Cutter", -1, y, -9, 210)
        return m

    make.__name__ = f"stage{stage}"
    return make


def lookout():
    """A timber tower, its cabin's floor at 34. The legs reach 14 below 0, for a hillside. The stairs start
    at the -Z side."""
    m = Tale("FireLookout")
    m.mat("Beam", rgb(138, 100, 72), "Trim", bevel=0.06)
    m.mat("Wood", rgb(178, 134, 94), "Trim", bevel=0.05)
    m.mat("Green", rgb(78, 112, 90), "Trim", bevel=0.05)
    m.mat("Roof", rgb(92, 82, 82), "Roof", bevel=0.05)
    m.mat("Stone", STONE, "Wall", bevel=0.12)
    m.mat("Glass", GLASS, "Glass")
    m.mat("Iron", IRON, "Metal")
    m.mat("Red", rgb(176, 72, 60), "Seats", bevel=0.05)
    m.mat("Cream", CREAM, "Trim", bevel=0.03)
    m.mat("Brass", GOLD, "Metal")
    m.mat("Glow", WARM, "Headlight", solid=False)
    top = 34.0
    def leg(y):  # half the width between the legs at a height
        return 11.5 - 3.5 * y / top
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.beam("Beam", (sx * leg(-14), -14, sz * leg(-14)), (sx * leg(top), top - 0.6, sz * leg(top)), 1.3)
            m.box("Stone", (sx * leg(0), -14, sz * leg(0)), (4, 14.6, 4))
    for y0, y1 in ((1, 12), (12, 23), (23, 33)):
        a, b = leg(y0), leg(y1)
        for k in range(4):
            with m.at(turn_y(90 * k)):
                m.beam("Beam", (-b, y1, -b), (b, y1, -b), 0.7, 0.8)
                if not (k == 0 and y0 == 1):
                    m.beam("Beam", (-a, y0, -a - 0.2), (b, y1, -b - 0.2), 0.5)
                    m.beam("Beam", (a, y0, -a + 0.2), (-b, y1, -b + 0.2), 0.5)
    # stairs up inside the legs, back and forth between landings
    levels = [0.4, 9, 17.5, 26, top]
    for i in range(4):
        y0, y1 = levels[i], levels[i + 1]
        s = 1 if i % 2 == 0 else -1
        x = -2.6 if i % 2 == 0 else 2.6
        m.stairs("Wood", (x, y0, -s * 5.2), (x, y1, s * 4.6), 4, "Beam", risers=10)
        if i < 3:
            m.box("Wood", (0, y1 - 0.4, s * 6.2), (10, 0.4, 3.4))
            m.rail("Beam", [(-4.9, y1, s * 4.6), (-4.9, y1, s * 7.8), (4.9, y1, s * 7.8), (4.9, y1, s * 4.6)], 3, 3)
    # the deck, open over the last flight, and the cabin on it
    e = 13.0
    hx0, hx1, hz0, hz1 = 0.4, 4.9, -4.8, 5.4  # (the last flight comes up at -Z inside)
    m.planks("Wood", -e, -e, hx0, e, top, 0.6, 1.5, "z")
    m.planks("Wood", hx1, -e, e, e, top, 0.6, 1.5, "z")
    m.planks("Wood", hx0, -e, hx1, hz0, top, 0.6, 1.5, "z")
    m.planks("Wood", hx0, hz1, hx1, e, top, 0.6, 1.5, "z")
    for k in range(4):
        with m.at(turn_y(90 * k)):
            m.box("Beam", (0, top - 1.5, -e + 0.4), (e * 2 - 0.8, 0.9, 0.8))
            m.beam("Beam", (-8.2, top - 7, -8.2), (-12, top - 0.8, -12), 0.6)
    m.rail("Beam", [(-e + 0.3, top, -e + 0.3), (e - 0.3, top, -e + 0.3), (e - 0.3, top, e - 0.3), (-e + 0.3, top, e - 0.3), (-e + 0.3, top, -e + 0.3)], 3.2, 4.2, 2, 0.24)
    m.rail("Beam", [(hx0 - 0.1, top, hz0), (hx0 - 0.1, top, hz1), (hx1 + 0.1, top, hz1), (hx1 + 0.1, top, hz0)], 3, 4)
    c = 8.6
    m.wall("Green", (-c, -c), (c, -c), top, 9, 0.5, [(3.7, 5.6, 3, 4.6), (9.6, 4, 0, 7.8), (14, 3.4, 3, 4.6)], "Wood", "Glass")
    m.wall("Green", (-c, c), (c, c), top, 9, 0.5, [(4.4, 6.4, 3, 4.6), (12.8, 6.4, 3, 4.6)], "Wood", "Glass")
    for x in (-c, c):
        m.wall("Green", (x, -c + 0.25), (x, c - 0.25), top, 9, 0.5, [(4.4, 6.4, 3, 4.6), (12.5, 6.4, 3, 4.6)], "Wood", "Glass")
    ry = top + 9
    for k in range(4):
        with m.at(turn_y(90 * k)):
            m.slab("Roof", [(-11.6, ry - 0.2, -11.6), (11.6, ry - 0.2, -11.6), (0.02, ry + 6, -0.02), (-0.02, ry + 6, -0.02)], 0.5)
    m.box("Wood", (0, ry - 0.3, 0), (c * 2, 0.3, c * 2))
    m.cyl("Iron", (0, ry + 5.9, 0), (0, ry + 10, 0), 0.1, seg=8)
    # his bed, his stove, the finder in the middle, one chair at the window that looks at the mill
    m.bed("Beam", "Red", "Cream", (-6.2, top, 4.6), 0, 6.4, 3.4)
    m.box("Iron", (7.0, top + 0.5, 6.8), (2.4, 2.8, 2.4))
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.box("Iron", (7 + sx, top, 6.8 + sz), (0.3, 0.5, 0.3))
    m.cyl("Iron", (7.4, top + 3.3, 7.2), (7.4, ry + 4.5, 7.2), 0.35, seg=12)
    m.cyl("Beam", (-1.6, top, 1.6), (-1.6, top + 3, 1.6), 0.5, seg=12)
    m.cyl("Brass", (-1.6, top + 3, 1.6), (-1.6, top + 3.2, 1.6), 1.5, seg=24)
    m.box("Iron", (-1.6, top + 3.2, 1.6), (2.4, 0.4, 0.14), turn_y(30))
    m.chair("Beam", (-5.4, top, -4.2), 60, "Red")
    m.table("Beam", (-6.9, top, -0.6), (2.4, 2.8, 3))
    m.lantern("Iron", "Glow", (-6.9, top + 2.8, -1.2), 1.1)
    m.light(-4, top + 6, 0, WARM, 26, 1.1, night=False)
    m.light(-1.6, top + 6, -10, WARM, 24, 1.0)
    m.spot("Foot", -2.6, -0.4, -9, 180)
    m.spot("Deck", -6, top, -10.8, 0)
    m.spot("Inside", -1.4, top, -5.6, 180)
    m.spot("Cutter", -3.0, top, 4.6, 10)
    m.spot("Window", -5.6, top, -6.8, 90)
    m.spot("Lantern", -1.2, top, -11.0, 0)
    m.spot("View", 0, top + 4, 11, 180)
    return m


def cabin():
    """Boone's: logs, a porch toward -Z with a rail for two cups, a truck shed on the right."""
    m = Tale("BooneCabin")
    m.mat("Log", LOG, "Trim", angle=50)
    m.mat("End", WOOD_PALE, "Trim", angle=40)
    m.mat("Wood", rgb(134, 94, 64), "Trim", bevel=0.05)
    m.mat("Roof", rgb(84, 104, 88), "Roof", bevel=0.05)
    m.mat("Stone", STONE, "Wall", bevel=0.14)
    m.mat("Inside", rgb(196, 146, 98), "Wall", bevel=0.03)
    m.mat("Glass", GLASS, "Glass")
    m.mat("Red", rgb(190, 70, 60), "Seats", bevel=0.05)
    m.mat("Green", GREEN, "Seats", bevel=0.05)
    m.mat("Cream", CREAM, "Trim", bevel=0.03)
    m.mat("Iron", IRON, "Metal")
    m.mat("Dark", DARK, "Trim", bevel=0.03)
    m.mat("Glow", WARM, "Headlight", solid=False)
    m.mat("Fire", FIRE, "Headlight", solid=False)
    w, d, y, h = 32, 24, 1.4, 10.8
    m.box("Stone", (0, -0.8, 0), (w + 1, 1.7, d + 1))
    m.planks("Wood", -w / 2, -d / 2, w / 2, d / 2, y, 0.5, 1.6)
    r, n = 0.6, 9
    # log walls: a flat lining inside, logs outside, gaps for the door and windows
    def side(a, b, holes):
        m.wall("Inside", a, b, y, h, 0.5, holes, "Cream", "Glass")
        a2, b2 = Vector((a[0], 0, a[1])), Vector((b[0], 0, b[1]))
        u = (b2 - a2).normalized()
        out = Vector((u.z, 0, -u.x)) * 0.62
        if (a2 + b2).dot(out) < 0:
            out = -out
        long = (b2 - a2).length
        for k in range(n):
            yy = y + 0.6 + k * 1.2
            x = -1.0
            for mid, ww, foot, tall in sorted(holes) + [(long + 1.0, 0, -9, 99)]:
                if not foot - 0.3 < yy - y < foot + tall + 0.3:
                    continue
                lo = mid - ww / 2 - (0.1 if ww else 0)
                p, q = a2 + u * x + out + Vector((0, yy, 0)), a2 + u * lo + out + Vector((0, yy, 0))
                with m.hush():
                    m.cyl("Log", p, q, r, seg=10)
                    for e, s in ((p, -1), (q, 1)):
                        m.cyl("End", e - u * 0.03 * -s * 0, e + u * 0.05 * s, r * 0.86, seg=10)
                x = mid + ww / 2 + 0.1
        # (plain: the logs of a side as one thickness, in the same pieces as the wall)
        with_t = Vector((0, 0, 0)) + out * 0.7
        q = m.quiet
        yaw = math.degrees(math.atan2(-u.z, u.x))
        x = 0.0
        with m.at(move(a2.x + with_t.x, y, a2.z + with_t.z) @ turn_y(yaw)):
            for mid, ww, foot, tall in sorted(holes) + [(long, 0, 0, 0)]:
                if mid - ww / 2 - x > 0.05:
                    m.note("Log", "B", ((x + mid - ww / 2) / 2, h / 2, 0), (1, 0, 0), (0, 1, 0), (mid - ww / 2 - x, h, 0.8))
                if ww and foot > 0:
                    m.note("Log", "B", (mid, foot / 2, 0), (1, 0, 0), (0, 1, 0), (ww, foot, 0.8))
                if ww:
                    m.note("Log", "B", (mid, (foot + tall + h) / 2, 0), (1, 0, 0), (0, 1, 0), (ww, h - foot - tall, 0.8))
                x = mid + ww / 2
        m.quiet = q
    side((-w / 2, -d / 2), (w / 2, -d / 2), [(6, 5, 3.4, 4.4), (16, 4.4, 0, 8), (26, 5, 3.4, 4.4)])
    side((-w / 2, d / 2), (w / 2, d / 2), [(8, 5, 3.4, 4.4)])
    side((-w / 2, -d / 2 + 0.25), (-w / 2, d / 2 - 0.25), [(14, 5, 3.4, 4.4)])
    side((w / 2, -d / 2 + 0.25), (w / 2, d / 2 - 0.25), [(6, 4, 3.4, 4.4)])
    m.gable("Inside", "Roof", w + 1.6, d + 1.6, y + h, 9, over=1.6, thick=0.7, t=1.2)
    m.box("Roof", (0, y + h + 9.4, 0), (w + 5, 0.6, 1.3))
    m.box("Inside", (0, y + h - 0.02, 0), (w - 0.6, 0.3, d - 0.6))
    # the porch and its rail
    pz = -d / 2 - 8.6
    m.planks("Wood", -15, pz, 15, -d / 2 - 0.4, y - 0.1, 0.5, 1.5)
    for x in (-14.4, -4.6, 4.6, 14.4):
        m.cyl("Log", (x, -0.6, pz + 0.6), (x, y + 8.3, pz + 0.6), 0.5, seg=10)
    m.cyl("Log", (-15.6, y + 8.6, pz + 0.6), (15.6, y + 8.6, pz + 0.6), 0.55, seg=10)
    m.slab("Roof", [(-16.4, y + 8.9, pz - 1), (16.4, y + 8.9, pz - 1), (16.4, y + 11.4, -d / 2 - 0.9), (-16.4, y + 11.4, -d / 2 - 0.9)], 0.5)
    for s in (-1, 1):
        for yy in (1.5, 3.0):
            m.cyl("Log", (s * 14.4, y + yy, pz + 0.6), (s * 4.6, y + yy, pz + 0.6), 0.26, seg=8)
        m.box("Wood", (s * 9.5, y + 3.2, pz + 0.6), (9.6, 0.24, 1.0))
    m.stairs("Wood", (0, 0, pz - 2.2), (0, y - 0.1, pz), 7, risers=2)
    m.door("Wood", "Iron", (2.0, y, -d / 2 + 2.4), (3.7, 7.6), yaw=-90)
    for k, x in enumerate((-11, -7)):  # two rocking chairs
        m.chair("Wood", (x, y, -d / 2 - 4), 0, "Green" if k else "Red", 4.6)
    m.lantern("Iron", "Glow", (4.6, y + 6.4, -d / 2 - 1.5), 0.9, hang=True)
    m.light(4.6, y + 6.8, -d / 2 - 3, reach=22)
    # inside: the stove wall, a table, a bed for two, the photo turned round
    m.box("Stone", (11, y, d / 2 - 2.2), (8, h, 3.6))
    m.box("Dark", (11, y + 0.4, d / 2 - 4.06), (4.6, 3.4, 0.16))
    m.box("Wood", (11, y + 4.8, d / 2 - 4.4), (8.6, 0.5, 1.4))
    for k, (dx, hh) in enumerate(((-1.0, 1.3), (0, 2.1), (1.0, 1.4))):
        m.lathe("Fire", (11 + dx, y + 0.5, d / 2 - 4.4), [(0.1, 0), (0.45, hh * 0.35), (0.3, hh * 0.7), (0.02, hh)], 8)
    m.light(11, y + 2.6, d / 2 - 6, FIRE, 24, 1.0, night=False)
    m.box("Dark", (8.4, y + 5.3, d / 2 - 4.4), (1.5, 1.8, 0.14))  # the photo, facing the wall
    m.box("Wood", (8.4, y + 5.35, d / 2 - 4.49), (1.2, 1.5, 0.05))
    m.table("Wood", (3, y, -2), (6, 2.9, 4))
    m.chair("Wood", (3, y, 1.6), 0, "Red")
    m.chair("Wood", (3, y, -5.4), 180, "Green")
    m.lantern("Iron", "Glow", (4.6, y + 2.9, -2.4), 0.8)
    m.light(3, y + 6.6, -2, WARM, 24, 0.9, night=False)
    m.bed("Wood", "Red", "Cream", (-11, y, 7), 0, 7, 5.6)
    m.box("Green", (-2, y, 5), (9, 0.08, 7))
    m.box("Wood", (-13.4, y, -7), (3, 3.4, 5))
    m.box("Cream", (-13.4, y + 3.4, -7), (3.2, 0.2, 5.4))
    m.shelf("Wood", (-3, y, d / 2 - 1.1), (5.4, 7, 1.3), 3, things=["Red", "Green", "Cream"])
    for s in (-1, 1):  # antlers of driftwood over the door
        m.tube("Log", [(0, y + 8.9, -d / 2 + 0.6), (s * 1.4, y + 9.4, -d / 2 + 0.7), (s * 2.0, y + 10.2, -d / 2 + 0.7)], 0.13, 6)
    # the truck shed and a woodpile
    with m.at(move(w / 2 + 12, 0, 0)):
        for sx in (-7, 7):
            for sz in (-10, 0, 10):
                m.cyl("Log", (sx, -0.5, sz), (sx, 10.4 if sx < 0 else 9, sz), 0.45, seg=10)
        m.slab("Roof", [(-8.6, 10.9, -11.6), (8.6, 9.1, -11.6), (8.6, 9.1, 11.6), (-8.6, 10.9, 11.6)], 0.45)
        m.wall("Wood", (-7, 10.6), (7, 10.6), 0, 8.4, 0.4)
        m.spot("Truck", 0, 0, 0, 0)
    log_pile(m, "Log", "End", (-w / 2 - 4, 0, 3), 4, 8, 0.6, yaw=90)
    m.cyl("Log", (-w / 2 - 6, -0.3, -9), (-w / 2 - 6, 1.7, -9), 1.3, seg=12)
    m.box("Iron", (-w / 2 - 6, 1.9, -9), (0.9, 0.7, 0.2), turn_z(24))
    m.beam("Wood", (-w / 2 - 5.8, 2.3, -9), (-w / 2 - 3.6, 4.2, -9), 0.2)
    m.spot("Porch", 0, y, pz + 4, 180)
    m.spot("Steps", 0, 0, pz - 7, 180)
    m.spot("Boone", -4, y, pz + 4.4, 40)
    m.spot("RailA", 7.4, y + 3.44, pz + 0.6, 0)
    m.spot("RailB", 9.0, y + 3.44, pz + 0.6, 0)
    m.spot("Inside", -3.4, y, -5, 180)
    m.spot("Table", 3, y + 3, -2, 0)
    m.spot("Photo", 8.4, y + 6.2, d / 2 - 4.6, 0)
    m.spot("Cups", -13.2, y + 3.6, -7, 90)
    m.spot("Dog", 13, y - 0.1, pz + 4, 0)
    return m


def camp(wrecked):
    def make():
        m = Tale("CampWrecked" if wrecked else "CutterCamp")
        m.mat("Cloth", rgb(214, 158, 82), "Seats", angle=40)
        m.mat("Wood", WOOD, "Trim", bevel=0.05)
        m.mat("Bark", WOOD_DARK, "Trim", angle=50)
        m.mat("End", WOOD_PALE, "Trim", angle=40)
        m.mat("Red", rgb(188, 72, 58), "Paint", angle=50)
        m.mat("Stone", ROCK, "Wall", bevel=0.1)
        m.mat("Iron", IRON, "Metal")
        m.mat("Green", rgb(92, 116, 86), "Seats", bevel=0.06)
        m.mat("Rope", rgb(222, 200, 156), "Trim", solid=False)
        m.mat("Ash", ASH, "Wall", angle=60, solid=False)
        if not wrecked:
            m.mat("Fire", FIRE, "Headlight", solid=False)
        # the tent
        with m.at(move(-13, 0, 4) @ turn_y(-24)):
            if not wrecked:
                for s in (-1, 1):
                    m.slab("Cloth", [(s * 5, 0, -5.6), (s * 5, 0, 5.6), (0, 7.4, 5.2), (0, 7.4, -5.2)], 0.12)
                m.prism("Cloth", [(-4.8, 0), (4.8, 0), (0, 7.3)], 5.2, 5.3, "z")
                m.prism("Cloth", [(-4.8, 0), (-1.6, 0), (0, 7.3)], -5.3, -5.2, "z")
                for z in (-5.6, 5.6):
                    m.cyl("Wood", (0, 0, z), (0, 8, z), 0.16, seg=8)
                m.cyl("Wood", (0, 7.5, -6), (0, 7.5, 6), 0.14, seg=8)
                m.box("Green", (1.6, 0.1, 0.6), (2.6, 0.5, 7))
                for s in (-1, 1):
                    m.beam("Rope", (0, 7.9, s * 5.6), (0, 0, s * 9.4), 0.08)
            else:
                m.rock("Cloth", (0, -0.1, 0), (11, 1.5, 12), 5, 4, 10)
                m.cyl("Wood", (-4, 0.9, -4), (5, 1.8, 3), 0.16, seg=8)
                m.cyl("Wood", (3, 0.3, -6), (6, 0.4, 1), 0.16, seg=8)
        # the fire
        for i in range(9):
            a = math.tau * i / 9
            m.rock("Stone", (2.1 * math.cos(a), -0.1, 2.1 * math.sin(a)), (1.2, 0.8, 1.1), i, 2)
        m.cyl("Ash", (0, 0.0, 0), (0, 0.12, 0), 1.7, seg=14)
        for k in range(4):
            a = math.radians(k * 90 + 20)
            m.cyl("Bark", (1.3 * math.cos(a), 0.2, 1.3 * math.sin(a)), (-0.2 * math.cos(a), 1.1, -0.2 * math.sin(a)), 0.2, seg=8)
        if not wrecked:
            for dx, dz, hh in ((0, 0, 2.6), (0.5, 0.3, 1.7), (-0.5, -0.2, 1.9)):
                m.lathe("Fire", (dx, 0.4, dz), [(0.1, 0), (0.5, hh * 0.35), (0.32, hh * 0.7), (0.02, hh)], 8)
            m.light(0, 2.6, 0, FIRE, 30, 1.4)
            for s in (-1, 1):
                m.beam("Iron", (s * 2.6, 0, 0), (0, 5.6, 0), 0.12)
            m.cyl("Iron", (0, 4.0, 0), (0, 5.6, 0), 0.04, seg=6)
            m.lathe("Iron", (0, 2.9, 0), [(0.5, 0), (0.75, 0.3), (0.7, 1.0), (0.6, 1.1)], 14)
        else:
            m.lathe("Iron", (4, 0.1, 2.4), [(0.5, 0), (0.75, 0.3), (0.7, 1.0), (0.6, 1.1)], 14)
        for x, z, yaw in ((6, 2.6, 60), (-1, -7, 4)):
            with m.at(move(x, 0.75, z) @ turn_y(yaw)):
                m.cyl("Bark", (-3.6, 0, 0), (3.6, 0, 0), 0.8, seg=12)
                for s in (-1, 1):
                    m.cyl("End", (s * 3.6 - 0.04, 0, 0), (s * 3.6 + 0.04, 0, 0), 0.66, seg=12)
        # the canoe, on its two rests or on its side
        with m.at(move(12, 1.5 if not wrecked else 0.4, -8) @ turn_y(28) @ turn_z(0 if not wrecked else 58)):
            rings = []
            for i in range(13):
                t = i / 12 * 2 - 1
                b, dy = 1.7 * (1 - abs(t) ** 2.6) + 0.04, 1.0 * abs(t) ** 3
                prof = [(b * math.cos(math.pi + math.pi * j / 8), 1.7 * math.sin(math.pi + math.pi * j / 8) * (0.9 if 0 < j < 8 else 1) + 1.7 + dy, t * 8) for j in range(9)]
                rings.append(prof + [(x * 0.88, y + 0.14 if y < 1.6 + dy else y, z * 0.985) for x, y, z in reversed(prof)])
            with m.hush():
                m.loft("Red", rings)
                for z in (-3.4, 0.4, 3.8):
                    m.box("Wood", (0, 1.4, z), (3.0, 0.14, 0.8))
            m.note("Red", "B", (0, 0.9, 0), (1, 0, 0), (0, 1, 0), (2.9, 1.7, 11))
            for s in (-1, 1):
                m.note("Red", "W", (0, 1.2, s * 6.6), (-s, 0, 0), (0, 1, 0), (1.9, 1.9, 3))
        if not wrecked:
            for z in (-12, -4):
                m.cyl("Bark", (10, 0.7, z + 1.8), (14, 0.7, z + 0), 0.6, seg=10)
        m.crate("Wood", "Bark", (7.6, 0, 8.6), 2.4, 12)
        m.barrel("Wood", "Iron", (10.6, 0, 9.4), 0.9, 2.2)
        log_pile(m, "Bark", "End", (-3, 0, 13), 2, 6, 0.45)
        if not wrecked:
            for z in (12.5, 17):
                m.cyl("Wood", (9 + z / 4, 0, z), (9 + z / 4, 6.6, z), 0.2, seg=8)
            m.beam("Rope", (12.1, 6.3, 12.5), (13.2, 6.3, 17), 0.08)
            m.box("Green", (12.7, 3.6, 14.8), (0.16, 2.7, 2.6), turn_y(13))
        m.spot("Tent", -9, 0, -6, 200)
        m.spot("Fire", 0, 0, -4, 180)
        m.spot("Canoe", 6, 0, -14, 180)
        m.spot("Truck", 22, 0, 10, 200)
        m.spot("Crate", 7.6, 2.6, 8.6, 0)
        m.spot("Trail", 2, 0, -24, 180)
        return m

    make.__name__ = "wrecked" if wrecked else "camp"
    return make


def hives():
    """Rows of painted hives in wildflowers, and the honey shed, its door toward -Z."""
    m = Tale("Hives")
    paints = (("Yellow", rgb(246, 204, 96)), ("Blue", rgb(134, 180, 212)), ("Pink", rgb(236, 164, 170)), ("Mint", rgb(150, 206, 174)), ("White", WHITE))
    for k, c in paints:
        m.mat(k, c, "Paint", bevel=0.05)
    m.mat("Wood", WOOD, "Trim", bevel=0.05)
    m.mat("Dark", WOOD_DARK, "Trim", bevel=0.05)
    m.mat("Tin", STEEL, "Metal", bevel=0.04)
    m.mat("Honey", rgb(244, 172, 56), "Glass")
    m.mat("Cream", CREAM, "Trim", bevel=0.04)
    m.mat("Glass", GLASS, "Glass")
    m.mat("Leaf", LEAF, "Wall", angle=70, solid=False)
    m.mat("FlowerA", rgb(170, 122, 210), "Seats", angle=70, solid=False)
    m.mat("FlowerB", rgb(250, 214, 96), "Seats", angle=70, solid=False)
    m.mat("FlowerC", rgb(246, 246, 240), "Seats", angle=70, solid=False)
    m.mat("Glow", WARM, "Headlight", solid=False)
    m.mat("Dirt", rgb(196, 164, 118), "Concrete")
    k = 0
    for row in range(3):
        for i in range(6):
            if row == 1 and i == 2:
                continue
            x, z = -38 + i * 9.4, -24 + row * 14
            key = paints[(k * 2 + row) % 5][0]
            k += 1
            with m.at(move(x, 0, z) @ turn_y(m.rng.uniform(-9, 9))):
                for s in (-1, 1):
                    m.box("Dark", (s * 1.1, 0, 0), (0.4, 1.1, 2.6))
                boxes = 2 + (k % 2)
                m.box("Cream", (0, 1.1, -0.3), (3.0, 0.24, 3.6))
                for b in range(boxes):
                    m.box(key, (0, 1.34 + b * 1.5, 0), (2.9, 1.44, 2.9))
                    with m.hush():
                        m.box("Dark", (0, 1.95 + b * 1.5, -1.48), (0.8, 0.22, 0.1))
                m.box("Dark", (0, 1.36, -1.47), (1.8, 0.24, 0.08))
                m.box("Tin", (0, 1.34 + boxes * 1.5, 0), (3.3, 0.4, 3.3))
    for j in range(70):
        x, z = m.rng.uniform(-48, 14), m.rng.uniform(-36, 14)
        if min(abs((x + 38) % 9.4 - 0), abs((x + 38) % 9.4 - 9.4)) < 2.4 and min(abs(z + 24), abs(z + 10), abs(z - 4)) < 2.6:
            continue
        c = ("FlowerA", "FlowerB", "FlowerC")[j % 3]
        with m.hush():
            m.lathe("Leaf", (x, -0.1, z), [(0.9, 0), (1.1, 0.4), (0.6, 0.9), (0.05, 1.2)], 7)
            for q in range(3):
                m.ball(c, (x + 0.6 * math.cos(q * 2.1), 1.3 + 0.3 * (q % 2), z + 0.6 * math.sin(q * 2.1)), 0.5, 6, 4)
        m.note("Leaf", "S", (x, 0.5, z), (1, 0, 0), (0, 1, 0), (1.9, 1.2, 1.9))
        m.note(c, "S", (x, 1.35, z), (1, 0, 0), (0, 1, 0), (1.3, 0.6, 1.3))
    m.box("Dirt", (-16, -0.5, -30.5), (62, 0.56, 4))
    # the shed
    with m.at(move(30, 0, -4)):
        w, d, h = 22, 18, 9
        m.box("Dark", (0, -0.6, 0), (w + 1, 1.2, d + 1))
        m.planks("Wood", -w / 2, -d / 2, w / 2, d / 2, 0.7, 0.3, 1.5)
        m.wall("Yellow", (-w / 2, -d / 2), (w / 2, -d / 2), 0.7, h, 0.6, [(6, 4.6, 0, 7.6), (15.6, 6, 3, 4)], "Cream", "Glass")
        m.wall("Yellow", (-w / 2, d / 2), (w / 2, d / 2), 0.7, h, 0.6)
        for x in (-w / 2 + 0.3, w / 2 - 0.3):
            m.wall("Yellow", (x, -d / 2 + 0.3), (x, d / 2 - 0.3), 0.7, h, 0.6, [(9, 5, 3, 4)], "Cream", "Glass")
        m.gable("Yellow", "Tin", w, d, 0.7 + h, 6, over=1.4, thick=0.4, t=0.6)
        m.door("Cream", "Tin", (-7.2, 0.7, -d / 2 + 2.2), (3.8, 7.2), yaw=90)
        for s in (0, 1):
            m.shelf("Wood", (-3 + s * 7, 0.7, d / 2 - 1.2), (6.4, 7.4, 1.5), 3)
            for r in range(3):
                for q in range(6):
                    x, y = -5.4 + s * 7 + q * 0.98, 0.92 + r * 2.4
                    m.cyl("Honey", (x, y, d / 2 - 1.3), (x, y + 1.0, d / 2 - 1.3), 0.36, seg=10)
                    m.cyl("Cream", (x, y + 1.0, d / 2 - 1.3), (x, y + 1.2, d / 2 - 1.3), 0.38, seg=10)
        m.table("Wood", (5, 0.7, -3), (8, 3, 4), "Dark")
        m.cyl("Tin", (3, 3.7, -3), (3, 5.9, -3), 1.1, seg=18)
        m.cyl("Honey", (3, 5.9, -3), (3, 5.96, -3), 1.0, seg=18)
        m.cyl("Honey", (6.4, 3.7, -2.4), (6.4, 4.7, -2.4), 0.36, seg=10)
        m.cyl("Cream", (6.4, 4.7, -2.4), (6.4, 4.9, -2.4), 0.38, seg=10)
        m.box("Cream", (7.6, 3.7, -3.6), (1.3, 0.05, 1.7), turn_y(12))
        m.lantern("Tin", "Glow", (0, 7.4, 0), 1.0, hang=True)
        m.light(0, 7.4, 0, WARM, 22, 0.9, night=False)
        m.spot("Jar", 6.4, 5, -2.4, 0)
        m.spot("Recipe", 7.6, 3.9, -3.6, 0)
        m.spot("Shed", 0, 0.7, -2, 0)
        m.spot("Door", -5, 0, -14, 180)
    m.box("Wood", (18, 0, -34), (0.5, 5, 0.5))
    m.box("Cream", (18, 3.4, -34.3), (5, 2.0, 0.25))
    m.spot("Sign", 18, 4.4, -34.5)
    m.spot("Keeper", -10, 0, -16, 200)
    m.spot("Gate", 6, 0, -44, 180)
    return m


def speedway():
    """An old banked oval, 400 by 234, going to seed: two straights along x and a bend at each end; the
    grandstand's across the start line at -Z, the pits are on the infield."""
    m = Tale("Speedway")
    m.mat("Track", rgb(104, 104, 112), "Concrete", angle=20)
    m.mat("Line", rgb(230, 226, 214), "Concrete", solid=False)
    m.mat("Wall", rgb(204, 200, 190), "Wall", bevel=0.08)
    m.mat("Red", rgb(196, 84, 70), "Paint", bevel=0.06)
    m.mat("Wood", WOOD_GRAY, "Trim", bevel=0.05)
    m.mat("Beam", IRON, "Metal")
    m.mat("Roof", rgb(138, 150, 158), "Roof", bevel=0.05)
    m.mat("Tire", DARK, "Tire", angle=40)
    m.mat("Dark", DARK, "Trim", bevel=0.04)
    m.mat("Cream", CREAM, "Trim", bevel=0.04)
    m.mat("Rust", rgb(166, 98, 66), "Paint", bevel=0.08)
    m.mat("Grass", rgb(128, 166, 86), "Wall", angle=60, solid=False)
    m.mat("Glass", GLASS, "Glass")
    half, R, wide = 83.0, 100.0, 34.0
    ri, ro = R - wide / 2, R + wide / 2
    # stations round it, counterclockwise from the start line in the middle of the -Z straight
    st = []
    n_s, n_b = 6, 22
    for i in range(n_s):
        st.append((half * i / n_s, 0, -90, 0.0))
    for i in range(n_b):
        a = -90 + 180 * i / n_b
        st.append((half, 0, a, 1))
    for i in range(2 * n_s):
        st.append((half - half * i / n_s, 0, 90, 0.0))
    for i in range(n_b):
        st.append((-half, 0, 90 + 180 * i / n_b, 1))
    for i in range(n_s):
        st.append((-half + half * i / n_s, 0, -90, 0.0))
    count = len(st)
    def bank(i):
        # full on the bends, easing off along the straights
        x, _, a, bend = st[i % count]
        if bend:
            return 5.6
        near = max(0.0, 1 - (half - abs(x)) / 42)
        return 0.6 + 5.0 * near * near * (3 - 2 * near)
    def edge(i, r, up):
        x, z, a, _ = st[i % count]
        a = math.radians(a)
        return Vector((x + r * math.cos(a), up, z + r * math.sin(a)))
    for i in range(count):
        j = i + 1
        A, B = edge(i, ri, 0.25), edge(i, ro, 0.25 + bank(i))
        C, E = edge(j, ro, 0.25 + bank(j)), edge(j, ri, 0.25)
        flat = [Vector((p.x, -1.2, p.z)) for p in (A, B, C, E)]
        with m.hush():
            m.add("Track", flat + [A, B, C, E], [(0, 1, 2, 3), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6), (4, 6, 7)])
        for tri in ((A, B, C), (A, C, E)):
            nrm = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
            if nrm.y < 0:
                nrm = -nrm
            m.triangle("Track", *[p - nrm * 0.4 for p in tri], 0.8)
        # the wall outside, in worn red and white
        B2, C2 = edge(i, ro + 0.6, 0.25 + bank(i)), edge(j, ro + 0.6, 0.25 + bank(j))
        gone = i in (9, 41)
        if not gone:
            m.beam("Red" if i % 2 else "Wall", B2 + Vector((0, 1.2, 0)), C2 + Vector((0, 1.2, 0)), 0.9, 2.6)
        with m.hush():
            m.beam("Line", A.lerp(B, 0.03) + Vector((0, 0.06, 0)), E.lerp(C, 0.03) + Vector((0, 0.06, 0)), 0.5, 0.05)
    # the start line, checkered
    for r in range(17):
        for c in range(2):
            x, z = c * 2 - 1, -(ri + 1 + r * 2)
            m.quiet += (r + c) % 2
            m.box("Line" if (r + c) % 2 == 0 else "Dark", (x, 0.27 + bank(0) * (1 + r * 2) / wide, z), (2, 0.05, 2))
            m.quiet -= (r + c) % 2
    # the grandstand
    gz = -(ro + 10)
    for k in range(6):
        m.box("Wall", (0, -0.5, gz + 4.5 - k * 2.4), (66, 2.2 + k * 1.7, 2.4))
        for s in (-1, 1):
            m.box("Wood", (s * 16.8, 1.7 + k * 1.7, gz + 4.2 - k * 2.4), (31, 0.3, 1.2))
    for x in (-32, -11, 11, 32):
        m.box("Beam", (x, 10, gz - 8), (0.6, 11, 0.6))
        m.box("Beam", (x, 1.7, gz + 5.9), (0.5, 16.6, 0.5))
        m.beam("Beam", (x, 20.6, gz - 8.6), (x, 18.2, gz + 7), 0.5, 0.7)
    m.slab("Roof", [(-34.5, 21.4, gz - 10), (34.5, 21.4, gz - 10), (34.5, 18.7, gz + 8), (-34.5, 18.7, gz + 8)], 0.4)
    m.box("Cream", (0, 15.4, gz + 6.4), (40, 3, 0.4))
    m.spot("Sign", 0, 16.9, gz + 6.66, 180)
    # the gantry over the line, one side hanging
    for z in (-(ri - 1.6), -(ro + 1.8)):
        m.box("Beam", (0, -0.5, z), (1, 17.5, 1))
    m.beam("Beam", (0, 16.6, -(ri - 1.6)), (0, 16.6, -(ro + 1.8)), 0.9, 1.1)
    m.box("Cream", (0, 13.2, -100), (0.5, 3, 18), turn_x(0))
    # the pits: four bays on the infield, one with a car in it
    with m.at(move(0, 0, -52)):
        m.box("Wall", (0, -0.6, 3), (62, 0.9, 22))
        for k in range(5):
            m.box("Wall", (-28 + k * 14, 0.3, 5), (0.9, 9, 15))
        m.box("Wall", (0, 0.3, 12.7), (56.9, 9, 0.8))
        m.box("Red", (0, 9.3, -2.7), (58, 1.6, 0.8))
        m.box("Roof", (0, 9.3, 5.1), (58, 0.6, 14.6))
        for k in (1, 3):
            m.box("Wood", (-21 + k * 14, 4.8 if k == 1 else 0.3, -1.9), (12.6, 4.4 if k == 1 else 8.8, 0.3))
        # what's left of a stock car
        with m.at(move(-21, 0.3, 4)):
            m.box("Rust", (0, 1.2, 0), (6.4, 1.9, 13.4))
            m.box("Rust", (0, 3.1, 0.6), (5.2, 1.7, 5.4), taper=0.84)
            m.box("Glass", (0, 3.2, 0.6), (5.0, 1.2, 5.5), taper=0.86)
            m.box("Cream", (0, 1.7, -6.75), (4, 0.8, 0.1))
            for sx in (-1, 1):
                for z in (-4.2, 4.2):
                    if (sx, z) != (1, 4.2):
                        m.cyl("Tire", (sx * 2.5, 1.25, z), (sx * 3.4, 1.25, z), 1.25, seg=16)
            m.box("Wood", (2.8, 0, 4.2), (1.4, 1.2, 1.4))
            m.spot("BrakeLine", -4.4, 0, 3.4, 90)
        m.table("Wood", (7, 0.3, 11), (9, 3, 2.4))
        m.box("Red", (5, 3.3, 11), (2.4, 1.2, 1.4))
        m.spot("Pits", 7, 0.3, 4, 180)
        m.spot("Bench", 8.6, 3.6, 11, 0)
    # the scoreboard, letters gone
    with m.at(move(-46, 0, 30) @ turn_y(0)):
        for x in (-11, 11):
            m.box("Beam", (x, -0.5, 0), (0.9, 26, 0.9))
        m.box("Dark", (0, 12, 0), (30, 13, 1))
        m.box("Cream", (0, 22.2, -0.6), (27, 2.2, 0.16))
        for r in range(3):
            for c in range(7):
                if (r * 7 + c) % 5 != 3:
                    m.box("Cream", (-11.4 + c * 3.8, 13 + r * 3, -0.58), (2.6, 2.2, 0.14))
        m.spot("Score", 0, 23.3, -0.75)
    # tire stacks, and grass coming up everywhere
    for x, z, k in ((62, -66, 3), (65.4, -64, 2), (-64, -64, 3), (-60, 62, 3), (-56.6, 64, 2), (58, 64, 3), (24, -36, 2), (-30, -34, 3)):
        for i in range(k):
            m.cyl("Tire", (x, i * 1.1, z), (x, i * 1.1 + 1.0, z), 1.5, seg=16)
    for i in range(64):
        a, r = m.rng.uniform(0, math.tau), m.rng.uniform(0.2, 0.98)
        x, z = (half + ri - 8) * r * math.cos(a), (ri - 8) * r * math.sin(a)
        if abs(x) < 36 and -62 < z < -30:
            continue
        s = m.rng.uniform(0.8, 1.7)
        with m.hush():
            m.lathe("Grass", (x, -0.1, z), [(0.8 * s, 0), (1.0 * s, 0.6 * s), (0.5 * s, 1.6 * s), (0.05, 2.4 * s)], 6)
        m.note("Grass", "S", (x, 0.7 * s, z), (1, 0, 0), (0, 1, 0), (1.9 * s, 1.9 * s, 1.9 * s))
    # lap gates, in the order they're raced (the start's toward +X)
    for k, i in enumerate((0, 6 + 5, 6 + 11, 6 + 17, 6 + 22 + 6, 6 + 22 + 12 + 5, 6 + 22 + 12 + 11, 6 + 22 + 12 + 17)):
        p, q = edge(i, ri, 0.25), edge(i, ro, 0.25 + bank(i))
        mid = p.lerp(q, 0.42)
        a = math.radians(st[i][2])
        dx, dz = -math.sin(a), math.cos(a)
        m.spot(f"Gate{k + 1}", mid.x, mid.y, mid.z, math.degrees(math.atan2(-dx, -dz)))
    m.spot("Stand", 0, 4.6, gz + 2.1, 180)
    m.spot("Way", 24, 0, -74, 0)
    return m


VIEWS = {
    "MillWorking": [("a", (-52, 26, -66), (0, 8, 0), 34), ("in", (18, 9, -13), (-10, 3, 6), 17)],
    "MillBurned": [("a", (-56, 26, -60), (-2, 4, 0), 34)],
    "MillStage1": [("a", (-52, 26, -66), (0, 8, 0), 34)], "MillStage2": [("a", (-52, 26, -66), (0, 8, 0), 34)], "MillStage3": [("a", (-52, 26, -66), (0, 8, 0), 34)],
    "FireLookout": [("a", (-52, 34, -66), (0, 22, 0), 34), ("in", (6.6, 41, -7), (-6, 36, 6), 17)],
    "BooneCabin": [("a", (-38, 20, -58), (4, 6, -4), 34), ("in", (13, 9.6, -10.4), (-8, 3, 8), 17)],
    "CutterCamp": [("a", (-24, 16, -36), (0, 2, 0), 34)], "CampWrecked": [("a", (-24, 16, -36), (0, 2, 0), 34)],
    "Hives": [("a", (-40, 34, -88), (0, 2, -4), 34)],
    "Speedway": [("a", (-190, 130, -300), (0, 0, -20), 34), ("b", (70, 14, -76), (-30, 6, -110), 24)],
}

if __name__ == "__main__":
    build([mill, burned, rebuilt(1), rebuilt(2), rebuilt(3), lookout, cabin, camp(False), camp(True), hives, speedway], "Woods",
          "Ridgeback's places and the legends' as plain parts: the mill, the lookout, the cabin, the camp, the hives, the speedway.", VIEWS)
