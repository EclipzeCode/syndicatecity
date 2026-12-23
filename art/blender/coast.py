"""Saltline's places: the Harbor Light, Halden Cottage and its dock, Voss's boathouse, the Skerry and its
bell buoy, and the Marigold.

    blender --background --python art/blender/coast.py -- [preview <folder>] [only light,cottage]
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from talekit import (ASH, BRASS, CREAM, DARK, FIRE, GLASS, GOLD, IRON, MOSS, NAVY, RED, ROCK, SLATE, STEEL, STONE, TEAL, WARM, WHITE,  # noqa: E402,F401
                     WOOD, WOOD_DARK, WOOD_GRAY, WOOD_PALE, Tale, build, move, rgb, turn_x, turn_y, turn_z)


def polar(r, deg):
    a = math.radians(deg)
    return r * math.cos(a), r * math.sin(a)


def ring_block(m, key, r0, r1, d0, d1, y, h):
    """A slice of a ring from y up."""
    a, b, c, d = polar(r0, d0), polar(r1, d0), polar(r1, d1), polar(r0, d1)
    m.prism(key, [a, b, c, d], y, y + h)


def light():
    """The tower at the end of the pier: you can climb it. Its door's toward -Z, its top deck at 50."""
    m = Tale("HarborLight")
    m.mat("White", WHITE, "Wall", bevel=0.05, angle=50)
    m.mat("Red", rgb(206, 72, 62), "Wall", bevel=0.05, angle=50)
    m.mat("Stone", STONE, "Wall", bevel=0.12)
    m.mat("Iron", IRON, "Metal", angle=35)
    m.mat("Wood", WOOD, "Trim", bevel=0.04)
    m.mat("Dark", DARK, "Trim", bevel=0.03)
    m.mat("Glass", GLASS, "Glass", angle=30)
    m.mat("Brass", GOLD, "Metal", angle=40)
    m.mat("Cloth", NAVY, "Seats", bevel=0.05)
    m.mat("Cream", CREAM, "Trim", bevel=0.03)
    m.mat("Glow", WARM, "Headlight", solid=False)
    n, top, step = 16, 50.0, 360 / 16
    # the foot: a stone drum down into the sea, with steps up from the pier
    m.lathe("Stone", (0, -20, 0), [(14.5, 0), (13.4, 12), (12.6, 20.2)], 24)
    m.cyl("Stone", (0, 0.2, 0), (0, 1.0, 0), 12.0, seg=24)
    # the wall, sixteen flat sides in bands of white and red; the side toward -Z has the door
    face = 2 * 10 * math.tan(math.radians(step / 2))
    bands = [(1.0, 9.2, "White"), (10.2, 9.95, "Red"), (20.15, 9.95, "White"), (30.1, 9.95, "Red"), (40.05, 9.15, "White")]
    for i in range(n):
        deg = -90 + i * step
        x, z = polar(9.65, deg)
        with m.at(move(x, 0, z) @ turn_y(-90 - deg)):
            for k, (y, h, key) in enumerate(bands):
                door = i == 0 and k == 0
                hole = (i in (4, 12) and k in (1, 3)) or (i in (0, 8) and k in (2, 4)) or (i in (3, 13) and k == 0)
                if door:
                    m.box(key, (0, y + 7.4, 0), (face, h - 7.4, 0.7))
                elif hole:
                    f = 4.6 if k == 0 else 3.2
                    m.box(key, (0, y, 0), (face, f, 0.7))
                    m.box(key, (0, y + f + 3, 0), (face, h - f - 3, 0.7))
                    for s in (-1, 1):
                        m.box(key, (s * (face / 2 - 0.5), y + f, 0), (1.0, 3, 0.7))
                        m.box("Cream", (s * (face / 2 - 1.14), y + f, 0), (0.28, 3, 0.95))
                    m.box("Cream", (0, y + f, 0), (face - 2.56, 0.28, 0.95))
                    m.box("Cream", (0, y + f + 2.72, 0), (face - 2.56, 0.28, 0.95))
                    m.box("Glass", (0, y + f + 0.28, 0), (face - 2.56, 2.44, 0.12))
                else:
                    m.box(key, (0, y, 0), (face, h, 0.7))
    # the doorway: a porch, and the door standing open inside
    for s in (-1, 1):
        m.box("Cream", (s * 2.35, 1, -10.1), (0.7, 7.9, 1.0))
    m.box("Cream", (0, 8.9, -10.3), (6.4, 0.7, 1.6))
    m.box("Red", (0, 9.6, -10.3), (7.0, 0.35, 2.2))
    for k in range(2):
        m.box("Stone", (0, 0.1 + 0.0 * k, -12.7 - k * 1.1), (6.4, 0.75 - 0.35 * k, 1.1))
    m.door("Wood", "Brass", (1.75, 1.0, -7.3), (3.6, 7.2), yaw=90, open=0)
    m.lantern("Iron", "Glow", (3.4, 7.2, -10.6), 0.9, hang=True)
    m.light(3.4, 7.4, -11.4, reach=20)
    # the keeper's room, round the foot of the stairs
    m.table("Wood", (0, 1, 1.6), (4.6, 2.7, 2.4), "Dark")
    m.chair("Wood", (0, 1, 3.7), 0, "Cloth")
    m.box("Cream", (-0.7, 3.7, 1.5), (1.5, 0.08, 1.1), turn_y(8))
    m.box("Dark", (1.4, 3.7, 1.9), (1.1, 0.75, 0.6))
    m.cyl("Brass", (1.15, 4.1, 1.58), (1.15, 4.1, 1.52), 0.2, seg=12)
    m.barrel("Wood", "Iron", (-3.6, 1, 3.4), 0.9, 2.3)
    m.barrel("Wood", "Iron", (-4.1, 1, 1.4), 0.75, 1.9)
    m.lantern("Iron", "Glow", (0.2, 3.7, 1.9), 0.8)
    m.light(0, 7, 0, reach=22, bright=0.9, night=False)
    # the stairs, out against the wall
    rise = 0.875
    steps = round((top - 1) / rise)
    turn = 17.6
    start = -90 + 34
    for i in range(steps):
        deg = start + i * turn
        x, z = polar(7.35, deg)
        y = 1 + (i + 1) * rise
        with m.at(move(x, y, z) @ turn_y(-deg)):
            m.box("Wood", (0, -0.32, 0), (3.9, 0.32, 2.75))
            m.box("Iron", (-1.85, 0, 0), (0.18, 3.0, 0.18))
        x2, z2 = polar(5.5, deg + turn)
        x1, z1 = polar(5.5, deg)
        if i < steps - 1:
            m.beam("Iron", (x1, y + 3.0, z1), (x2, y + rise + 3.0, z2), 0.2)
            m.beam("Dark", (x1, y - 0.5, z1), (x2, y + rise - 0.5, z2), 0.24, 0.7)
    end = (start + (steps - 1) * turn) % 360  # the last tread
    # the top deck, with a way up through it
    gap0, gap1 = end - 128, end + turn / 2 + 1
    m.cyl("Stone", (0, top - 0.8, 0), (0, top, 0), 5.35, seg=24)
    spans = 9
    wide = (360 - (gap1 - gap0)) / spans
    for i in range(spans):
        ring_block(m, "Stone", 5.32, 9.7, gap1 + i * wide, gap1 + (i + 1) * wide, top - 0.8, 0.8)
    for i in range(n):
        ring_block(m, "Stone", 9.7, 13.0, i * step, (i + 1) * step, top - 0.8, 0.8)
        x, z = polar(11.4, (i + 0.5) * step)
        with m.at(move(x, top - 2.6, z) @ turn_y(-(i + 0.5) * step)):
            m.box("Cream", (-0.6, 0, 0), (1.6, 1.8, 0.5))
    m.rail("Iron", [(*polar(12.7, i * step), 0) for i in range(0)], 3)
    for i in range(n):
        a, b = polar(12.7, i * step), polar(12.7, (i + 1) * step)
        m.box("Iron", (a[0], top, a[1]), (0.24, 3.3, 0.24))
        for y in (1.1, 2.2, 3.3):
            m.beam("Iron", (a[0], top + y, a[1]), (b[0], top + y, b[1]), 0.18)
    for r in (9.55,):
        k = 6
        for i in range(k):
            a, b = polar(r, gap0 + (gap1 - gap0 - 26) * i / k), polar(r, gap0 + (gap1 - gap0 - 26) * (i + 1) / k)
            m.box("Iron", (a[0], top, a[1]), (0.2, 3.1, 0.2))
            m.beam("Iron", (a[0], top + 3.1, a[1]), (b[0], top + 3.1, b[1]), 0.18)
    # the lamp room: glass all round, open where the stairs come up
    way = round(((end + 40) % 360) / 30) % 12
    for i in range(12):
        a = polar(5.1, i * 30 - 15)
        m.box("Red", (a[0], top, a[1]), (0.4, 8.2, 0.4))
        if i == way:
            continue
        x, z = polar(4.95, i * 30)
        with m.at(move(x, top, z) @ turn_y(-90 - i * 30)):
            m.box("Red", (0, 0, 0), (2.3, 1.5, 0.35))
            m.box("Glass", (0, 1.5, 0), (2.3, 6.7, 0.12))
            m.box("Red", (0, 4.8, 0), (2.3, 0.16, 0.24))
    m.lathe("Red", (0, top + 8.2, 0), [(6.6, 0), (6.6, 0.5), (4.4, 2.6), (1.3, 4.1), (1.0, 4.9), (0.2, 5.1)], 24)
    m.ball("Brass", (0, top + 13.9, 0), 1.3)
    m.cyl("Iron", (0, top + 14.4, 0), (0, top + 18, 0), 0.09, seg=8)
    # the lamp: a brass stand and a ribbed lens
    m.cyl("Dark", (0, top, 0), (0, top + 1.6, 0), 1.3, 0.9, seg=18)
    m.cyl("Brass", (0, top + 1.6, 0), (0, top + 2.0, 0), 1.5, seg=18)
    for k in range(5):
        y = top + 2.0 + k * 0.72
        r = 1.05 + 0.3 * math.sin(math.pi * (k + 0.5) / 5)
        m.cyl("Glass", (0, y, 0), (0, y + 0.6, 0), r, seg=20)
        m.cyl("Brass", (0, y + 0.6, 0), (0, y + 0.72, 0), r + 0.06, seg=20)
    m.cyl("Brass", (0, top + 5.6, 0), (0, top + 6.1, 0), 1.2, 0.4, seg=18)
    m.spot("Door", 0, 1, -8.4, 180)
    m.spot("Outside", 0, 0.1, -17, 180)
    m.spot("Keeper", 0, 1, -1.5, 180)
    m.spot("Desk", -0.7, 3.8, 1.5, 180)
    m.spot("Oil", -3.6, 3.3, 3.4)
    x, z = polar(11.3, end + 20)
    m.spot("Top", x, top, z, -90 - end)
    x, z = polar(3.0, way * 30)
    m.spot("LampSide", x, top, z, 90 - way * 30)
    m.spot("Lamp", 0, top + 3.8, 0)
    x, z = polar(11.3, 90)
    m.spot("Sea", x, top, z, 180)
    return m


def cottage():
    """Weathered blue, two rooms and a porch, its front toward -Z. The floor's at 1.2."""
    m = Tale("HaldenCottage")
    m.mat("Blue", rgb(118, 152, 178), "Wall", bevel=0.05)
    m.mat("Inside", rgb(226, 220, 204), "Wall", bevel=0.03)
    m.mat("Roof", rgb(94, 98, 112), "Roof", bevel=0.05)
    m.mat("White", WHITE, "Trim", bevel=0.05)
    m.mat("Wood", WOOD_GRAY, "Trim", bevel=0.04)
    m.mat("Oak", WOOD, "Trim", bevel=0.04)
    m.mat("Brown", WOOD_DARK, "Trim", bevel=0.04)
    m.mat("Stone", STONE, "Wall", bevel=0.12)
    m.mat("Dark", DARK, "Trim", bevel=0.03)
    m.mat("Glass", GLASS, "Glass")
    m.mat("Brass", GOLD, "Metal")
    m.mat("Yellow", rgb(244, 196, 66), "Seats", bevel=0.05)
    m.mat("Red", RED, "Seats", bevel=0.05)
    m.mat("Navy", NAVY, "Seats", bevel=0.05)
    m.mat("Glow", WARM, "Headlight", solid=False)
    w, d, y, h = 34, 24, 1.2, 11
    m.box("Stone", (0, -1, 0), (w + 1, 1.7, d + 1))
    m.planks("Wood", -w / 2, -d / 2, w / 2, d / 2, y, 0.5, 1.5)
    x0, x1, z0, z1 = -w / 2 + 0.4, w / 2 - 0.4, -d / 2 + 0.4, d / 2 - 0.4
    # the outer walls, and a paler lining inside them
    m.wall("Blue", (-w / 2, z0), (w / 2, z0), y, h, 0.8, [(7, 5, 3.2, 4.8), (16, 4.4, 0, 8), (27, 5, 3.2, 4.8)], "White", "Glass")
    m.wall("Blue", (-w / 2, z1), (w / 2, z1), y, h, 0.8, [(7, 5, 3.2, 4.8), (26, 5, 3.2, 4.8)], "White", "Glass")
    m.wall("Blue", (x0, z0 + 0.4), (x0, z1 - 0.4), y, h, 0.8, [(11.2, 4, 3.4, 4.6)], "White", "Glass")
    m.wall("Blue", (x1, z0 + 0.4), (x1, z1 - 0.4), y, h, 0.8, [(11.2, 5, 3.4, 4.6)], "White", "Glass")
    with m.hush():  # clapboards
        for k in range(9):
            for s, z in ((-1, -d / 2 - 0.06), (1, d / 2 + 0.06)):
                for a, b in (((-17, -12.7), (-7.3, -3.4), (1.4, 7.3), (12.7, 17)) if s < 0 else ((-17, -12.7), (-7.3, 6.3), (11.7, 17))):
                    m.box("Blue", ((a + b) / 2, y + 0.4 + k * 1.2, z), (b - a, 0.16, 0.16))
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.box("White", (sx * w / 2, y - 0.3, sz * d / 2), (0.9, h + 0.3, 0.9))
    # Danny's room is behind a wall with a door, at the +X end
    px = 5.0
    m.wall("Inside", (px, z0 + 0.4), (px, z1 - 0.4), y, h, 0.6, [(8.5, 4.2, 0, 7.8)], "White")
    m.box("Inside", (0, y + h, 0), (w - 1.6, 0.4, d - 1.6))
    m.gable("Blue", "Roof", w, d, y + h, 8, over=1.6, thick=0.6)
    m.box("Roof", (0, y + h + 8.35, 0), (w + 3.2, 0.5, 1.1))
    with m.hush():
        for side in (-1, 1):
            for k in range(6):
                f = k / 6
                yy, zz = y + h + 8 * (1 - f) + 0.55, side * f * d / 2
                m.beam("Roof", (-w / 2 - 1.55, yy + 0.12, zz), (w / 2 + 1.55, yy + 0.12, zz), 0.22, 0.12)
    for x in (-w / 2 - 0.05, w / 2 + 0.05):
        m.cyl("White", (x - 0.1, y + h + 3.6, 0), (x + 0.1, y + h + 3.6, 0), 1.5, seg=20)
        m.cyl("Glass", (x - 0.16, y + h + 3.6, 0), (x + 0.16, y + h + 3.6, 0), 1.15, seg=20)
    # the porch
    m.planks("Wood", -12, -d / 2 - 8, 10, -d / 2, y - 0.05, 0.45, 1.4)
    for x in (-11.6, -4.4, 2.6, 9.6):
        m.box("Stone", (x, -0.6, -d / 2 - 7.5), (0.9, 1.35, 0.9))
        m.box("White", (x, y - 0.05, -d / 2 - 7.5), (0.6, 8.3, 0.6))
    m.box("White", (-1, y + 8.25, -d / 2 - 7.5), (23, 0.7, 0.8))
    m.slab("Roof", [(-13.2, y + 8.6, -d / 2 - 9), (11.2, y + 8.6, -d / 2 - 9), (11.2, y + 11, -d / 2 - 0.1), (-13.2, y + 11, -d / 2 - 0.1)], 0.45)
    m.rail("White", [(-11.6, y, -d / 2 - 7.5), (-4.4, y, -d / 2 - 7.5)], 3, 2.4)
    m.rail("White", [(2.6, y, -d / 2 - 7.5), (9.6, y, -d / 2 - 7.5)], 3, 2.4)
    m.stairs("Wood", (-0.9, 0, -d / 2 - 10), (-0.9, y - 0.05, -d / 2 - 8), 6, risers=2)
    m.door("Navy", "Brass", (1.5, y, -d / 2 + 2.5), (3.7, 7.6), yaw=-90)
    m.lantern("Dark", "Glow", (-4.4, y + 6.2, -d / 2 - 0.7), 0.9, hang=True)
    m.light(-4.4, y + 6.6, -d / 2 - 2, reach=18)
    m.chair("White", (6.4, y, -d / 2 - 3.6), 0, "Navy")
    # a yellow raincoat on its peg by the door
    m.box("Brown", (-5.6, y + 6.2, z0 + 0.5), (3, 0.3, 0.2))
    m.box("Yellow", (-5.9, y + 2.5, z0 + 0.72), (1.5, 3.6, 0.35), taper=0.72)
    m.box("Navy", (-4.9, y + 4.3, z0 + 0.68), (0.35, 1.8, 0.28))
    # the kitchen: counter, stove, sink under the window
    m.box("Oak", (-10, y, z1 - 1.6), (11.5, 3.1, 2.2))
    m.box("White", (-10, y + 3.1, z1 - 1.7), (11.9, 0.25, 2.5))
    m.box("Dark", (-1.8, y, z1 - 1.7), (3.4, 3.5, 2.6))
    for k in (-1, 1):
        m.cyl("Red", (-1.8 + k * 0.8, y + 3.5, z1 - 1.7), (-1.8 + k * 0.8, y + 3.62, z1 - 1.7), 0.55, seg=16)
    m.lathe("Navy", (-1.0, y + 3.62, z1 - 1.7), [(0.55, 0), (0.75, 0.35), (0.6, 0.95), (0.25, 1.1)], 16)
    with m.hush():
        for k in range(4):
            m.box("White", (-14.2 + k * 2.8, y + 0.4, z1 - 2.74), (2.4, 2.4, 0.1))
            m.box("Brass", (-13.3 + k * 2.8, y + 1.9, z1 - 2.84), (0.6, 0.14, 0.12))
    m.shelf("Oak", (-14.6, y + 5.6, z1 - 0.7), (3.4, 3.2, 1), 2, things=[TEALKEY(m), "White", "Red"])
    # a table for two, a lamp over it, an old radio and a chair by the fire
    m.table("Oak", (-9.2, y, -2.6), (5.6, 2.9, 3.6), "Brown")
    m.chair("Oak", (-9.2, y, 0.6), 0, "Navy")
    m.chair("Oak", (-9.2, y, -5.9), 180, "Navy")
    m.lathe("White", (-8.2, y + 2.9, -2.6), [(0.28, 0), (0.34, 0.5), (0.3, 0.62)], 12)
    m.cyl("Dark", (-9.2, y + 8.2, -2.6), (-9.2, y + h, -2.6), 0.06, seg=6)
    m.lathe("Navy", (-9.2, y + 7.4, -2.6), [(1.3, 0), (0.9, 0.6), (0.25, 0.9)], 18)
    m.ball("Glow", (-9.2, y + 7.4, -2.6), 0.6, 10, 5)
    m.light(-9.2, y + 7, -2.6, reach=24, night=False)
    m.box("Stone", (px - 1.6, y, z1 - 2.0), (2.4, h, 3.0))
    m.box("Dark", (px - 2.86, y + 0.3, z1 - 2.0), (0.14, 2.6, 2.0))
    m.box("Oak", (px - 3.0, y + 4.2, z1 - 2.0), (1.0, 0.4, 3.6))
    m.box("Red", (1.2, y, 5.2), (3.0, 1.7, 2.8))
    m.box("Red", (1.2, y + 1.7, 6.3), (3.0, 2.2, 0.6))
    for s in (-1, 1):
        m.box("Red", (1.2 + s * 1.3, y + 1.7, 5.0), (0.4, 0.9, 2.2))
    m.box("Navy", (-7.5, y, 4.3), (7, 0.08, 4.6))
    # Danny's room, as he left it
    rx = (px + x1) / 2
    m.bed("Oak", "Red", "White", (x1 - 2.6, y, z1 - 4.0))
    m.table("Oak", (px + 3.0, y, z1 - 2.0), (4.4, 2.8, 2.4), "Brown")
    m.chair("Oak", (px + 3.0, y, z1 - 4.6), 180)
    m.box("Red", (px + 2.2, y + 2.8, z1 - 1.8), (1.9, 1.15, 0.9))  # the radio, in its box
    m.box("White", (px + 2.2, y + 3.95, z1 - 1.8), (1.94, 0.1, 0.94))
    m.box("White", (px + 4.2, y + 2.8, z1 - 2.1), (0.9, 0.3, 1.2), turn_y(14))
    m.shelf("Oak", (px + 1.0, y, -6.6), (4.4, 6.5, 1.1), 4, yaw=-90, things=["Red", "Navy", "White", "Yellow"])
    m.box("Yellow", (rx, y, -2.8), (6.2, 0.08, 4.2))
    m.box("Navy", (rx + 1.4, y + 4.4, z1 - 0.52), (3.4, 2.4, 0.1))
    with m.hush():
        m.triangle("White", (0, 0, 0), (1, 0, 0), (0, 1, 0), 0.1)
        m.prism("Yellow", [(rx + 0.1, y + 4.8), (rx + 2.7, y + 4.8), (rx + 1.4, y + 6.4)], z1 - 0.62, z1 - 0.56, "z")
    # oars and a model boat over the bed
    for s in (-1, 1):
        a, b = Vector3(x1 - 0.55, y + 5.9 + s * 1.2, 0.5), Vector3(x1 - 0.55, y + 5.9 - s * 1.2, 9)
        m.beam("Oak", a, b, 0.16)
        m.box("Oak", (x1 - 0.55, y + 5.3 + s * 1.36, 0.0), (0.14, 1.2, 1.0))
    m.light(rx, y + 8.5, 0, reach=20, bright=0.7, night=False)
    # the net shed at the side, and things about the yard
    with m.at(move(-w / 2 - 9, 0, 4)):
        m.box("Stone", (0, -0.6, 0), (10.6, 0.9, 9.6))
        m.wall("Wood", (-5, 4.6), (5, 4.6), 0.3, 7, 0.4)
        m.wall("Wood", (-4.8, -4.4), (-4.8, 4.4), 0.3, 7, 0.4)
        m.wall("Wood", (4.8, -4.4), (4.8, 4.4), 0.3, 7, 0.4)
        m.slab("Roof", [(-6, 8.8, -5.8), (6, 8.8, -5.8), (6, 7.0, 5.8), (-6, 7.0, 5.8)], 0.35)
        for x in (-4.8, 4.8):
            m.box("White", (x, 0.3, -4.6), (0.4, 8.0, 0.4))
        m.barrel("Oak", "Dark", (-2.8, 0.3, 2.6))
        m.crate("Oak", "Brown", (0.6, 0.3, 2.8), 2.4, 6)
        m.crate("Oak", "Brown", (0.4, 2.7, 2.9), 1.8, 20)
        for k in range(4):
            m.ball("Yellow" if k % 2 else "Red", (3.9, 5.2 - k * 1.05, 0.4 + 0.4 * (k % 2)), 0.95, 12, 6)
    m.cyl("Stone", (13.6, -0.2, -d / 2 - 5), (13.6, 0.35, -d / 2 - 5), 1.6, seg=14)
    for k in range(7):
        a = math.tau * k / 7
        m.ball("Yellow", (13.6 + 0.9 * math.cos(a), 0.75, -d / 2 - 5 + 0.9 * math.sin(a)), 0.55, 8, 5)
    m.spot("Porch", -0.9, y, -d / 2 - 5, 0)
    m.spot("Steps", -0.9, 0, -d / 2 - 14, 180)
    m.spot("Table", -9.2, y + 3, -2.6, 0)
    m.spot("Room", -3.2, y, -1.2, 90)
    m.spot("DannyDoor", px - 3, y, z0 + 8.6, -90)
    m.spot("Danny", rx, y, 0.6, 180)
    m.spot("Radio", px + 2.2, y + 4, z1 - 1.8, 0)
    m.spot("Bed", x1 - 2.6, y + 1.8, z1 - 4.6, 0)
    m.spot("Desk", px + 4.2, y + 3.1, z1 - 2.1, 0)
    m.spot("Shelf", px + 1.4, y + 3.5, -6.6, 90)
    m.spot("Stand", -3.2, y, 4.0, 60)
    return m


def Vector3(x, y, z):
    return (x, y, z)


def TEALKEY(m):
    if "Teal" not in m.batches:
        m.mat("Teal", TEAL, "Seats", bevel=0.03)
    return "Teal"


def dock():
    """From the shore out over the water toward -Z: planks at 0.6, then steps down to a float. The water's
    at -8."""
    m = Tale("HaldenDock")
    m.mat("Wood", WOOD_GRAY, "Trim", bevel=0.04)
    m.mat("Post", WOOD_DARK, "Trim", bevel=0.06)
    m.mat("Rope", rgb(222, 200, 156), "Trim")
    m.mat("Iron", IRON, "Metal")
    m.mat("Red", RED, "Trim", bevel=0.04)
    m.mat("Glow", WARM, "Headlight", solid=False)
    m.planks("Wood", -4, -40, 4, 8, 0.6, 0.45, 1.5, "z")
    for x in (-3.4, 3.4):
        m.beam("Post", (x, -0.1, -39.5), (x, -0.1, 6), 0.5, 0.6)
    for z in (-38, -26, -14, -2):
        for s in (-1, 1):
            m.cyl("Post", (s * 4.4, -24, z), (s * 4.4, 3.4, z), 0.5, seg=12)
            m.cyl("Rope", (s * 4.4, 2.2, z), (s * 4.4, 2.7, z), 0.58, seg=12)
    for s in (-1, 1):
        for a, b in ((-38, -26), (-26, -14), (-14, -2)):
            if s > 0 and a == -38:
                continue
            pts = [(s * 4.4, 2.5 - 1.0 * math.sin(math.pi * k / 6), a + (b - a) * k / 6) for k in range(7)]
            m.tube("Rope", pts, 0.12, 6)
    # down to the float, off the right-hand side near the end
    m.stairs("Wood", (12.5, -7.0, -32), (4.2, 0.55, -32), 5, "Post", risers=9)
    m.planks("Wood", 12.4, -46, 21, -22, -7.0, 0.5, 1.5, "x")
    for x, z in ((12.8, -45), (20.6, -45), (12.8, -23), (20.6, -23)):
        m.cyl("Post", (x, -24, z), (x, -3.6, z), 0.45, seg=12)
    for z in (-41, -27):
        m.box("Iron", (20.2, -7, z), (0.5, 0.5, 1.4))
    m.lantern("Iron", "Glow", (4.4, 3.4, -38), 1.1)
    m.light(4.4, 4.4, -38, reach=26)
    m.barrel("Wood", "Iron", (-2.4, 0.6, -36.5), 0.9, 2.3)
    # a life ring on a post
    m.box("Post", (3.4, 0.6, -5.5), (0.5, 5, 0.5))
    ring = [(3.4 + 0.95 * math.cos(math.tau * i / 18), 4.6 + 0.95 * math.sin(math.tau * i / 18), -5.95) for i in range(18)]
    m.tube("Red", ring, 0.26, 8, loop=True)
    m.spot("End", 0, 0.6, -36, 0)
    m.spot("Middle", 0, 0.6, -18, 0)
    m.spot("Shore", 0, 0.6, 5, 0)
    m.spot("Float", 16, -7, -30, -90)
    m.spot("Boat", 27, -8, -34, 0)
    return m


def boathouse():
    """Over the water: its front (-Z) is on the shore, its two boat bays open at the back. The floor's at
    1.6 and the water at -8; the office is upstairs."""
    m = Tale("VossBoathouse")
    m.mat("Wall", rgb(142, 78, 68), "Wall", bevel=0.05)
    m.mat("Inside", rgb(196, 176, 148), "Wall", bevel=0.03)
    m.mat("Roof", SLATE, "Roof", bevel=0.05)
    m.mat("White", CREAM, "Trim", bevel=0.05)
    m.mat("Wood", WOOD_GRAY, "Trim", bevel=0.04)
    m.mat("Post", WOOD_DARK, "Trim", bevel=0.06)
    m.mat("Oak", WOOD, "Trim", bevel=0.04)
    m.mat("Iron", IRON, "Metal", angle=30)
    m.mat("Glass", GLASS, "Glass")
    m.mat("Navy", NAVY, "Seats", bevel=0.05)
    m.mat("Red", rgb(214, 62, 54), "Paint", bevel=0.03)
    m.mat("Brass", GOLD, "Metal")
    m.mat("Dark", DARK, "Trim", bevel=0.03)
    m.mat("Glow", WARM, "Headlight", solid=False)
    w, y = 52, 1.6
    zf, zb, bay = -30.0, 30.0, -8.0
    # floors: the front platform, a walk down the middle, one along each side
    m.planks("Wood", -w / 2, zf, w / 2, bay, y, 0.6, 1.6)
    m.planks("Wood", -3.5, bay, 3.5, zb, y, 0.6, 1.4, "z")
    for s in (-1, 1):
        a, b = sorted((s * 26, s * 21.5))
        m.planks("Wood", a, bay, b, zb, y, 0.6, 1.5, "z")
    for x in (-25, -21.9, -3.1, 3.1, 21.9, 25):
        for z in (-26, -9, 4, 17, 29):
            m.cyl("Post", (x, -24, z), (x, y - 0.6, z), 0.55, seg=10)
    m.box("Post", (0, -1.4, -29.6), (w, 2.4, 0.7))
    h = 13
    x0, x1, z0, z1 = -w / 2 + 0.4, w / 2 - 0.4, zf + 0.4, zb - 0.4
    m.wall("Wall", (-w / 2, z0), (w / 2, z0), y, h, 0.8, [(9, 6, 3.4, 5), (26, 9, 0, 9.5), (43, 6, 3.4, 5)], "White", "Glass")
    for s, x in ((-1, x0), (1, x1)):
        m.wall("Wall", (x, z0 + 0.4), (x, z1 - 0.4), y, h, 0.8, [(13, 5, 3.4, 5), (36, 5, 3.4, 5), (50, 5, 3.4, 5)], "White", "Glass")
    # the back: two openings down to the water
    m.box("Wall", (0, y + 10, z1), (w, h - 10, 0.8))
    for x, ww in ((-23.75, 4.5), (0, 7), (23.75, 4.5)):
        m.box("Wall", (x, y, z1), (ww, 10, 0.8))
    for x in (-12.5, 12.5):
        m.box("White", (x, y + 9.4, z1), (18, 0.6, 1.2))
    # upstairs: a floor over the front platform
    up = y + h
    m.planks("Wood", -w / 2 + 0.8, zf + 0.8, 9.2, -11, up, 0.6, 1.6)
    m.planks("Wood", 14.8, zf + 0.8, w / 2 - 0.8, -11, up, 0.6, 1.6)
    m.planks("Wood", 9.2, zf + 0.8, 14.8, -27, up, 0.6, 1.1)
    for x in (-13, 0, 18):
        m.box("Post", (x, y, -11.6), (0.9, h - 0.6, 0.9))
        m.beam("Post", (x, up - 3.4, -11.6), (x, up - 0.8, -14), 0.5)
    m.beam("Post", (-w / 2 + 0.8, up - 1.05, -11.6), (w / 2 - 0.8, up - 1.05, -11.6), 0.8, 0.9)
    hu = 9
    m.wall("Wall", (-10.4, z0), (10.4, z0), up, hu, 0.8, [(5.4, 6, 2.6, 5), (15.4, 6, 2.6, 5)], "White", "Glass")
    m.rail("White", [(-w / 2 + 0.9, up, -11.3), (9.3, up, -11.3), (9.3, up, -26.6)], 3.2, 4)
    m.rail("White", [(14.7, up, -26.6), (14.7, up, -11.3), (w / 2 - 0.9, up, -11.3)], 3.2, 4)
    # one roof over the lot, its ridge from front to back
    m.gable("Wall", "Roof", w, 60, up, 15, over=2, thick=0.7, axis="z", ends=False)
    m.prism("Wall", [(-26, up), (26, up), (0, up + 15)], z1 - 0.4, z1 + 0.4, "z")
    m.prism("Wall", [(-10.4, up + hu), (10.4, up + hu), (0, up + 15)], z0 - 0.4, z0 + 0.4, "z")
    for s in (-1, 1):
        m.prism("Wall", [(s * 26, up), (s * 10.4, up), (s * 10.4, up + hu)], z0 - 0.4, z0 + 0.4, "z")
        m.box("White", (s * 26, y - 0.6, zf), (1.1, h + 0.6, 1.1))
        m.box("White", (s * 26, y - 0.6, zb), (1.1, h + 0.6, 1.1))
        for z in (zf - 1.9, zb + 1.9):
            m.beam("White", (s * 28, up - 1.3, z), (0, up + 14.9, z), 0.5, 1.1)
    for z in (-6, 6, 18):
        m.beam("Post", (-25.4, up - 0.6, z), (25.4, up - 0.6, z), 0.8, 1.0)
        m.box("Post", (0, up - 0.1, z), (0.8, 14, 0.8))
        for s in (-1, 1):
            m.beam("Post", (0, up + 1, z), (s * 11, up + 8, z), 0.5)
    # the stairs up, along the right-hand wall
    m.stairs("Oak", (12, y, -11), (12, up, -27), 4.4, "Post", risers=15)
    # the winch over the first bay, with its hook
    m.beam("Iron", (-12.5, up - 1.6, -4), (-12.5, up - 1.6, 26), 0.8, 1.0)
    m.box("Iron", (-12.5, up - 3.4, 8), (2.2, 1.8, 2.6))
    m.cyl("Dark", (-13.9, up - 2.6, 8), (-11.1, up - 2.6, 8), 0.8, seg=14)
    m.cyl("Dark", (-12.5, 4.4, 8), (-12.5, up - 3.4, 8), 0.08, seg=6)
    hook = [(-12.5, 4.4, 8), (-12.5, 3.7, 8.0), (-12.5, 3.2, 8.5), (-12.5, 3.4, 9.0), (-12.5, 3.9, 9.1)]
    m.tube("Iron", hook, 0.16, 8)
    # the paint store: shelves of cans, a bench, a cloth with red on it
    m.shelf("Oak", (-21, y, -27.9), (8, 7, 1.6), 3)
    cans = ("Red", "White", "Navy", "Red", "Iron", "White")
    for r in range(3):
        for k in range(6):
            yy = y + r * 6.8 / 3 + 0.2
            xx = -24.0 + k * 1.2
            m.cyl(cans[(k + r) % 6], (xx, yy, -28), (xx, yy + 1.0, -28), 0.42, seg=12)
    m.table("Oak", (-20, y, -16), (9, 3, 3.4), "Post")
    m.cyl("Red", (-22, y + 3, -16), (-22, y + 4.0, -16), 0.5, seg=14)
    m.box("White", (-18.6, y + 3, -15.8), (2.6, 0.06, 1.9), turn_y(12))
    m.box("Red", (-18.3, y + 3.06, -15.7), (1.1, 0.03, 0.8), turn_y(30))
    m.box("Red", (-14, y, -15), (4.2, 0.03, 3.2), turn_y(16))
    m.barrel("Oak", "Iron", (8, y, -27))
    m.barrel("Oak", "Iron", (10.6, y, -27.2))
    m.crate("Oak", "Post", (14.2, y, -26.8), 3, 8)
    m.crate("Oak", "Post", (14.4, y + 3, -26.8), 2.2, 24)
    for k in range(3):
        with m.at(move(24.6, y + 5.0 + k * 1.1, -19) @ turn_y(90)):
            m.beam("Oak", (-6, 0, 0.6), (5, 0, 0.6), 0.16)
            m.box("Oak", (6, -0.4, 0.6), (2, 0.8, 0.14))
    # the office: a desk by the window, a map, a safe, a lamp
    m.table("Oak", (-10, up, -24), (7, 3, 3.4), "Post")
    m.chair("Post", (-10, up, -26.6), 180, "Navy", 4.6)
    m.box("White", (-11, up + 3, -24), (1.8, 0.06, 1.3), turn_y(-8))
    m.lantern("Brass", "Glow", (-7.4, up + 3, -24.4), 0.9)
    m.light(-8, up + 6, -22, reach=26, night=False)
    m.shelf("Post", (-16.6, up, -21), (7, 4.4, 1.2), 2, yaw=90, things=["Navy", "Red", "White"])
    m.box("Iron", (5, up, -27.6), (3.2, 3.6, 2.8))
    m.cyl("Brass", (5, up + 1.9, -26.2), (5, up + 1.9, -25.9), 0.7, seg=18)
    m.box("Navy", (-9, up, -19), (10, 0.08, 7))
    m.chair("Post", (-6, up, -19.6), 0, "Navy")
    m.box("Dark", (3, up + 3.6, -29.0), (0.2, 0.2, 0.2))
    # lamps, the sign and the front
    for x in (-6, 6):
        m.lantern("Iron", "Glow", (x, y + 8.6, zf - 0.9), 1.1, hang=True)
    m.light(0, y + 9, zf - 4, reach=30)
    m.light(-12, y + 11, 4, reach=34, bright=0.8, night=False)
    m.light(12, y + 11, 10, reach=34, bright=0.8, night=False)
    m.box("White", (0, y + 10.6, zf - 0.3), (22, 2.6, 0.4))
    m.box("Wood", (0, 0.1, zf - 2.6), (12, 1.0, 1.9))
    m.box("Wood", (0, -0.4, zf - 4.4), (12, 1.0, 1.7))
    # the drive
    m.box("Wood", (0, -0.5, zf - 0.95), (12, 2.08, 1.4))
    m.spot("Sign", 0, y + 11.9, zf - 0.56)
    m.spot("Front", 0, 0, zf - 14, 180)
    m.spot("Inside", 0, y, -24, 180)
    m.spot("Bay", 0, y, 8, 90)
    m.spot("BoatA", -12.5, -8, 10, 180)
    m.spot("BoatB", 12.5, -8, 10, 180)
    m.spot("Paint", -14, y, -15, 90)
    m.spot("Bench", -19, y + 3.1, -15.8, 180)
    m.spot("Office", -10, up, -20, 0)
    m.spot("OfficeDesk", -11, up + 3.1, -24, 0)
    m.spot("Wall", 3, up + 4, -28.9, 180)
    m.spot("StairTop", 6.6, up, -23, 90)
    m.spot("Post1", 18, y, -20, 90)
    m.spot("Post2", -2, y, 20, 180)
    m.spot("Post3", 23.7, y, 12, 180)
    return m


def skerry():
    """Rocks in the open sea (the water's at 0 here), a broken mast, and what's under them."""
    m = Tale("Skerry")
    m.mat("Rock", rgb(84, 88, 100), "Wall", bevel=0.2, angle=30)
    m.mat("Pale", rgb(196, 198, 196), "Wall", angle=40, solid=False)
    m.mat("Weed", rgb(70, 112, 92), "Wall", angle=40, solid=False)
    m.mat("Wood", WOOD_GRAY, "Trim", bevel=0.05)
    m.mat("Yellow", rgb(238, 190, 70), "Paint", bevel=0.05)
    m.mat("Rope", rgb(222, 200, 156), "Trim", solid=False)
    m.mat("Iron", IRON, "Metal")
    m.mat("Cloth", rgb(226, 222, 208), "Trim", angle=60, solid=False)
    for i, (x, z, w, h, d) in enumerate([(0, 0, 34, 7.5, 26), (-19, 8, 20, 10, 18), (15, -9, 18, 5, 16), (4, 13, 20, 4.5, 14), (-12, -14, 15, 6, 13), (25, 6, 10, 8.5, 9),
                                          (-34, -6, 9, 4, 10), (32, -18, 8, 2.6, 7), (-26, 24, 12, 3, 9), (14, 28, 7, 1.8, 7)]):
        flat = i == 0  # (where people stand)
        m.rock("Rock", (x, -14, z), (w * 1.35, 14 + h * (1 if flat else 1.25), d * 1.35), 40 + i, 6, sharp=0.15 if flat else 1)
    for x, z, r in ((-9, -4, 1.2), (-6.5, -6, 0.7), (9, 3, 1.0)):
        m.cyl("Pale", (x, 7.3, z), (x, 7.56, z), r, seg=8)
    # a flat place to stand and to tie up at
    m.box("Rock", (2, -10, -15), (13, 11.4, 9), turn_y(6))
    m.stairs("Rock", (2, 1.3, -11), (0, 7.2, -4), 6, risers=7)
    m.box("Iron", (6.5, 1.4, -18), (0.5, 1.0, 0.5))
    # the mast, snapped, with a rag of sail and its lines
    with m.at(move(-6, 6, 2) @ turn_z(16) @ turn_x(-8)):
        m.cyl("Wood", (0, 0, 0), (0, 17, 0), 0.55, 0.42, seg=12)
        m.cyl("Wood", (0, 17, 0), (0.3, 18.6, 0.2), 0.4, 0.05, seg=7)
        m.beam("Wood", (0, 11, 0), (9, 9, 1), 0.4)
        m.slab("Cloth", [(0.4, 10.7, 0.1), (7.6, 9.2, 0.9), (5.2, 5.4, 1.4), (0.4, 4.2, 0.4)], 0.08)
    m.tube("Rope", [(-6, 20, 1), (-10, 12, 5), (-16, 10.5, 9)], 0.1, 5)
    # ribs of a hull and planks down among the rocks, and the bow with her color still on it
    with m.at(move(22, -11, 22) @ turn_y(35) @ turn_z(14)):
        for k in range(6):
            r = 4.2 - 0.35 * k
            pts = [(r * math.cos(math.pi + math.pi * j / 8), r * math.sin(math.pi + math.pi * j / 8) + 4.4, k * 3) for j in range(9)]
            m.tube("Wood", pts, 0.28, 6)
        m.beam("Wood", (0, 0.2, -2), (0, 0.8, 18), 0.7)
        for s in (-1, 1):
            m.slab("Yellow", [(s * 3.9, 1.6, -1), (s * 3.4, 2.0, 9), (s * 3.9, 3.8, 9), (s * 4.3, 3.4, -1)], 0.25)
    for i, (x, y, z, yaw) in enumerate([(12, -13, 32, 20), (30, -13.4, 30, 70), (34, -13, 14, -30), (18, -13.6, 40, 5)]):
        m.box("Wood", (x, y, z), (7, 0.3, 1.1), turn_y(yaw))
        m.lathe("Weed", (x + 3, y - 0.4, z + 3), [(0.1, 0), (0.9, 0.5), (0.7, 2.6), (0.1, 4.2)], 7)
    # somewhere to step off a boat, and up
    m.planks("Wood", -6, -27, 2, -21, 1.4, 0.5, 1.2, "z")
    for x in (-5.6, 1.6):
        m.cyl("Wood", (x, -12, -26.4), (x, 3.4, -26.4), 0.35, seg=8)
    m.stairs("Wood", (-2, 1.4, -21.4), (-2, 6.6, -14.4), 4.5, risers=6)
    m.spot("Landing", -2, 1.4, -24, 0)
    m.spot("Rocks", 1, 7.2, -2, 0)
    m.spot("Sit", -2, 7.2, 2, 20)
    m.spot("Boat", 4, 0, -29, 90)
    m.spot("Wreck", 22, -9.6, 25)
    m.spot("Lamp", 27, -12.4, 32)
    m.spot("DiveA", 14, -12.4, 34)
    m.spot("DiveB", 33, -12.4, 20)
    return m


def buoy():
    """A bell buoy, the water at 0."""
    m = Tale("BellBuoy")
    m.mat("Red", RED, "Paint", bevel=0.06)
    m.mat("White", WHITE, "Paint", bevel=0.05)
    m.mat("Iron", IRON, "Metal")
    m.mat("Brass", GOLD, "Metal", angle=50)
    m.mat("Glow", rgb(255, 96, 80), "Headlight", solid=False)
    m.lathe("Red", (0, -2.6, 0), [(1.6, 0), (4.2, 1.2), (4.4, 3.2), (3.8, 4.0), (0.6, 4.2)], 24)
    m.cyl("White", (0, 0.35, 0), (0, 0.95, 0), 4.5, seg=24)
    for i in range(4):
        a = math.tau * (i + 0.5) / 4
        m.beam("Iron", (2.6 * math.cos(a), 1.3, 2.6 * math.sin(a)), (0.9 * math.cos(a), 9.4, 0.9 * math.sin(a)), 0.28)
    for y, r in ((4.2, 2.05), (7.0, 1.42)):
        for i in range(4):
            a, b = math.tau * (i + 0.5) / 4, math.tau * (i + 1.5) / 4
            m.beam("Iron", (r * math.cos(a), y, r * math.sin(a)), (r * math.cos(b), y, r * math.sin(b)), 0.18)
    m.lathe("Brass", (0, 4.5, 0), [(1.15, 0), (1.0, 0.35), (0.72, 1.2), (0.5, 1.7), (0.1, 1.9)], 20)
    m.cyl("Iron", (0, 6.3, 0), (0, 7.0, 0), 0.08, seg=6)
    m.cyl("Iron", (0, 9.3, 0), (0, 9.7, 0), 1.2, seg=16)
    m.cyl("Glow", (0, 9.7, 0), (0, 10.9, 0), 0.6, seg=14)
    m.cyl("Red", (0, 10.9, 0), (0, 11.4, 0), 0.8, 0.2, seg=14)
    m.light(0, 10.4, 0, rgb(255, 96, 80), 40, 1.4)
    return m


def marigold():
    """The Haldens' boat, about 24 long, its keel at -1.8 and the waterline at 0; the bow's toward -Z.
    Hull is what gets repainted, Scrape and Name what's under the red."""
    m = Tale("Marigold")
    m.mat("Hull", rgb(188, 56, 50), "Paint", angle=50)
    m.mat("Keel", rgb(70, 74, 88), "Paint", angle=50)
    m.mat("Trim", CREAM, "Trim", bevel=0.05)
    m.mat("Deck", WOOD_PALE, "Trim", bevel=0.04)
    m.mat("Wood", WOOD, "Trim", bevel=0.04)
    m.mat("Glass", GLASS, "Glass")
    m.mat("Iron", IRON, "Metal")
    m.mat("Glow", WARM, "Headlight", solid=False)
    L, n = 12.0, 14
    def half(t):  # half the beam at the rail, bow (0) to stern (1)
        return 3.9 * min(1, (1 - (1 - min(t / 0.55, 1)) ** 2.2)) * (1 - 0.12 * max(0, t - 0.7) / 0.3)
    def sheer(t):
        return 2.6 + 1.7 * (1 - t) ** 2.4
    def shell(key, lo, hi, out=0.0):
        rings = []
        for i in range(n + 1):
            t = i / n
            z, b, top = -L + 2 * L * t, max(half(t), 0.12) + out, sheer(t)
            zz = lambda v: z + (1 - t) ** 3 * 2.2 * (1 - v)  # noqa: E731  (the stem rakes)
            rows = []
            for v in (lo, (lo + hi) / 2, hi):
                y = -1.7 + (top + 1.7) * v
                rows.append((b * (0.34 + 0.66 * v**0.55), y, zz(v)))
            rings.append(rows + [(-x, y, zzz) for x, y, zzz in reversed(rows)])
        with m.hush():
            m.loft(key, rings)
    shell("Keel", 0.0, 0.3)
    shell("Hull", 0.3, 0.88)
    shell("Trim", 0.88, 0.97, 0.12)
    for i in range(0, n, 2):  # (plain: slices)
        t = (i + 1) / n
        z, b, top = -L + 2 * L * t, max(half(t), 0.3), sheer(t)
        m.note("Hull", "B", (0, (top - 0.4) / 2 - 0.3, z), (1, 0, 0), (0, 1, 0), (b * 1.9, top + 0.2, 2 * L / n * 2.02))
        m.note("Keel", "B", (0, -1.0, z + 0.05), (1, 0, 0), (0, 1, 0), (b * 1.3, 1.2, 2 * L / n * 1.98))
    m.note("Deck", "B", (0, 2.1, 1.4), (1, 0, 0), (0, 1, 0), (7.0, 0.3, 20))
    with m.hush():
        for i in range(n):  # the deck, inside the rail
            t0, t1 = i / n, (i + 1) / n
            z0, z1 = -L + 2 * L * t0 + 0.05, -L + 2 * L * t1
            b0, b1 = max(half(t0) - 0.3, 0.05), max(half(t1) - 0.3, 0.05)
            m.hexa("Deck", [(-b0, sheer(t0) - 0.4, z0), (b0, sheer(t0) - 0.4, z0), (b1, sheer(t1) - 0.4, z1), (-b1, sheer(t1) - 0.4, z1),
                            (-b0, sheer(t0) - 0.1, z0), (b0, sheer(t0) - 0.1, z0), (b1, sheer(t1) - 0.1, z1), (-b1, sheer(t1) - 0.1, z1)])
    # the wheelhouse
    y = 2.5
    m.box("Trim", (0, y, 1), (5, 2.6, 5))
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.box("Trim", (sx * 2.3, y + 2.6, 1 + sz * 2.3), (0.4, 2.7, 0.4))
    for s in (-1, 1):
        m.box("Glass", (0, y + 2.6, 1 + s * 2.35), (4.2, 2.7, 0.1))
        m.box("Glass", (s * 2.35, y + 2.6, 1), (0.1, 2.7, 4.2))
    m.box("Wood", (0, y + 5.3, 1), (5.9, 0.4, 6.1))
    m.cyl("Iron", (0, y + 5.7, 2.2), (0, y + 13.5, 2.2), 0.2, 0.12, seg=10)
    m.beam("Iron", (0, y + 7.2, 2.4), (0, y + 9.4, 9.4), 0.2)
    m.lantern("Iron", "Glow", (0, y + 5.7, -0.8), 1.1)
    m.light(0, y + 6.6, -0.8, reach=26)
    m.box("Wood", (0, y, 7.4), (4, 0.9, 3))
    m.box("Trim", (0, y + 0.9, 7.4), (4.3, 0.2, 3.3))
    for s in (-1, 1):
        ring = [(s * 2.62, y + 1.4 + 0.8 * math.cos(math.tau * i / 16), 1 + 0.8 * math.sin(math.tau * i / 16)) for i in range(16)]
        m.tube("Hull", ring, 0.2, 7, loop=True)
    m.spot("NameL", -3.6, 1.9, -7.0, 118)
    m.spot("NameR", 3.6, 1.9, -7.0, -118)
    m.spot("Bow", 0, 3.4, -8.5, 0)
    m.spot("Stern", 0, 2.6, 10, 180)
    return m


VIEWS = {
    "HarborLight": [("a", (-58, 34, -74), (0, 26, 0), 34), ("in", (-3, 6, -6.5), (3, 8, 6), 18), ("top", (-24, 66, -26), (0, 53, 0), 34)],
    "HaldenCottage": [("a", (-34, 18, -46), (0, 6, 0), 34), ("in", (3, 7.5, -9), (-10, 4, 6), 18), ("danny", (6.4, 8, -9.5), (13, 3, 9), 18)],
    "HaldenDock": [("a", (44, 16, -70), (6, -3, -22), 34)],
    "VossBoathouse": [("a", (-62, 26, -80), (0, 12, 0), 34), ("back", (50, 8, 84), (0, 6, 0), 34), ("in", (2, 9, -27), (-8, 4, 12), 16), ("up", (14, 21, -13), (-14, 16, -27), 18)],
    "Skerry": [("a", (-50, 26, -66), (0, 2, 0), 34)],
    "BellBuoy": [("a", (-12, 7, -16), (0, 4, 0), 34)],
    "Marigold": [("a", (-22, 11, -26), (0, 3, 0), 34)],
}

if __name__ == "__main__":
    build([light, cottage, dock, boathouse, skerry, buoy, marigold], "Coast", "Saltline's places as plain parts: the Harbor Light, the cottage, the boathouse, the Skerry.", VIEWS)
