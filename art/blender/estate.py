"""Marlow's places: Marlow House with its grounds and the ledger room under it, the visitors' building at
Ironhold, the small apartment of fifteen years ago and Rosa's flower stand.

    blender --background --python art/blender/estate.py -- [preview <folder>] [only house,grounds]
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from talekit import (CREAM, DARK, FIRE, GLASS, GOLD, GREEN, IRON, LEAF, NAVY, PAPER, RED, STEEL, STONE, TEAL, WARM, WHITE, WOOD,  # noqa: E402,F401
                     WOOD_DARK, WOOD_PALE, Tale, build, move, rgb, turn_x, turn_y, turn_z)

BURGUNDY, FOREST = rgb(122, 44, 62), rgb(48, 84, 68)
MARBLE = rgb(232, 228, 218)


def candles(m, at, n=3):
    """A brass branch with `n` lit candles."""
    x, y, z = at
    m.cyl("Brass", (x, y, z), (x, y + 0.14, z), 0.42, seg=14)
    m.cyl("Brass", (x, y + 0.14, z), (x, y + 0.9, z), 0.09, seg=8)
    for i in range(n):
        dx = (i - (n - 1) / 2) * 0.62
        if dx:
            m.beam("Brass", (x, y + 0.7, z), (x + dx, y + 0.88, z), 0.09)
        m.cyl("Cream", (x + dx, y + 0.9, z), (x + dx, y + 1.5, z), 0.1, seg=8)
        m.ball("Glow", (x + dx, y + 1.64, z), (0.14, 0.26, 0.14), 8, 5)


def chandelier(m, x, y, z, up, r=2.2):
    m.cyl("Brass", (x, y, z), (x, up, z), 0.08, seg=6)
    m.lathe("Brass", (x, y - 0.6, z), [(0.1, 0), (0.45, 0.3), (0.2, 0.9)], 12)
    ring = [(x + r * math.cos(math.tau * i / 20), y, z + r * math.sin(math.tau * i / 20)) for i in range(20)]
    m.tube("Brass", ring, 0.1, 6, loop=True)
    for i in range(8):
        a = math.tau * i / 8
        px, pz = x + r * math.cos(a), z + r * math.sin(a)
        if i % 2 == 0:
            m.beam("Brass", (x, y + 0.7, z), (px, y, pz), 0.08)
        m.cyl("Cream", (px, y, pz), (px, y + 0.6, pz), 0.13, seg=8)
        m.ball("Glow", (px, y + 0.78, pz), (0.2, 0.34, 0.2), 8, 5)
    m.light(x, y - 1.5, z, WARM, 34, 1.0, night=False)


def house():
    """A mansion 120 by 64, its front toward -Z. The floor's at 2; a hall with the stairs, the dining room
    and its long table to the left (-X), the study to the right, a gallery and two rooms above, and the
    ledger room below, down the stairs behind the study."""
    m = Tale("MarlowHouse")
    m.mat("Wall", rgb(226, 214, 190), "Wall", bevel=0.05)
    m.mat("Stone", MARBLE, "Trim", bevel=0.08)
    m.mat("Roof", rgb(82, 92, 108), "Roof", bevel=0.06)
    m.mat("Panel", rgb(120, 78, 56), "Trim", bevel=0.04)
    m.mat("Oak", rgb(146, 96, 64), "Trim", bevel=0.04)
    m.mat("Forest", FOREST, "Wall", bevel=0.03)
    m.mat("Plum", rgb(134, 66, 80), "Wall", bevel=0.03)
    m.mat("Burgundy", BURGUNDY, "Seats", bevel=0.05)
    m.mat("Cream", CREAM, "Trim", bevel=0.03)
    m.mat("Black", rgb(50, 50, 58), "Trim", bevel=0.03)
    m.mat("Brass", GOLD, "Metal", angle=40)
    m.mat("Glass", GLASS, "Glass")
    m.mat("Iron", IRON, "Metal")
    m.mat("Glow", WARM, "Headlight", solid=False)
    m.mat("Fire", FIRE, "Headlight", solid=False)
    w, d, y, h, h2 = 120, 64, 2.0, 16, 13
    x0, x1, z0, z1 = -60, 60, -32, 32
    t = 1.0
    # the plinth and floors (open over the stairs to the ledger room: x 40..46, z 8..26)
    m.box("Stone", (0, -1, z0 + 20 - 0.5), (w + 2, 2.4, 41))
    m.box("Stone", (-10.5, -1, 20.5), (101, 2.4, 25))
    m.box("Stone", (53.5, -1, 20.5), (15, 2.4, 25))
    m.box("Stone", (43, -1, 29.6), (6, 2.4, 6.8))
    fy = 1.4
    def floor(key, ax, az, bx, bz, top, thick=0.6, wide=2.0):
        m.planks(key, ax, az, bx, bz, top, thick, wide)
    floor("Oak", -59, -31, -20, 31, y)
    with m.hush():  # the hall's a chessboard
        for i in range(8):
            for k in range(12):
                m.box("Stone" if (i + k) % 2 else "Black", (-17.5 + i * 5, fy, -28.6 + k * 5.2), (4.94, 0.6, 5.14))
    m.note("Stone", "B", (0, y - 0.3, 0), (1, 0, 0), (0, 1, 0), (40, 0.6, 62))
    floor("Oak", 20, -31, 59, 8, y)
    floor("Oak", 20, 8, 40, 31, y)
    floor("Oak", 46, 8, 59, 31, y)
    floor("Oak", 40, 26, 46, 31, y)
    # outer walls, two floors of tall windows
    lo, hi = y, y + h
    def tall(at):
        return (at, 5.4, 3.2, 9.6)
    def short(at):
        return (at, 5.0, 2.6, 7.4)
    front = [12, 22.5, 33, 87, 97.5, 108]
    for a, b, holes, holes2 in (
        ((x0, z0 + t / 2), (x1, z0 + t / 2), [tall(v) for v in front] + [(60, 8, 0, 11)], [short(v) for v in front + [48, 60, 72]]),
        ((x0, z1 - t / 2), (x1, z1 - t / 2), [tall(v) for v in (12, 22.5, 33, 88)] + [(60, 7, 0, 10)], [short(v) for v in (12, 22.5, 33, 50, 70, 88, 108)]),
        ((x0 + t / 2, z0 + t), (x0 + t / 2, z1 - t), [tall(v) for v in (12, 50)], [short(v) for v in (12, 31, 50)]),
        ((x1 - t / 2, z0 + t), (x1 - t / 2, z1 - t), [tall(v) for v in (12, 26)], [short(v) for v in (12, 31, 50)]),
    ):
        m.wall("Wall", a, b, lo, h, t, holes, "Stone", "Glass")
        m.wall("Wall", a, b, hi, h2, t, holes2, "Stone", "Glass")
    # stone bands and corners
    for yy, out, tall_ in ((hi - 0.5, 0.5, 1.0), (hi + h2 - 0.2, 1.1, 1.3)):
        m.box("Stone", (0, yy, z0 - out / 2 + 0.05), (w + out * 2, tall_, out))
        m.box("Stone", (0, yy, z1 + out / 2 - 0.05), (w + out * 2, tall_, out))
        m.box("Stone", (x0 - out / 2 + 0.05, yy, 0), (out, tall_, d))
        m.box("Stone", (x1 + out / 2 - 0.05, yy, 0), (out, tall_, d))
    with m.hush():
        for sx in (-1, 1):
            for sz in (-1, 1):
                for k in range(13):
                    m.box("Stone", (sx * (60 - (0.7 if k % 2 else 0.35)), lo + 0.2 + k * 2.18, sz * 31.77), (3.4 if k % 2 else 2.6, 1.7, 1.16))
    # a hipped roof with a flat top, dormers and chimneys
    ry, top_ = hi + h2 + 0.9, 11
    e = 1.6
    rx, rz = 60 + e, 32 + e
    ix, iz = 44, 12
    th = 0.8
    corners = [(-rx, -rz), (rx, -rz), (rx, rz), (-rx, rz)]
    inner = [(-ix, -iz), (ix, -iz), (ix, iz), (-ix, iz)]
    for k in range(4):
        a, b, c, dd = corners[k], corners[(k + 1) % 4], inner[(k + 1) % 4], inner[k]
        m.slab("Roof", [(a[0], ry, a[1]), (b[0], ry, b[1]), (c[0], ry + top_, c[1]), (dd[0], ry + top_, dd[1])], th)
    m.box("Roof", (0, ry + top_ - 0.4, 0), (ix * 2 + 1, 0.9, iz * 2 + 1))
    m.rail("Iron", [(-ix, ry + top_ + 0.4, -iz), (ix, ry + top_ + 0.4, -iz), (ix, ry + top_ + 0.4, iz), (-ix, ry + top_ + 0.4, iz), (-ix, ry + top_ + 0.4, -iz)], 2, 8)
    m.box("Cream", (0, hi + h2, 0), (w - 2.2, 0.5, d - 2.2))
    for x in (-36, -18, 18, 36):
        with m.at(move(x, ry + 1.2, -27.4)):
            m.box("Wall", (0, 0, 2.6), (6, 6, 7))
            m.box("Glass", (0, 1.3, -1.0), (3.4, 3.8, 0.3))
            for s in (-1, 1):
                m.box("Stone", (s * 1.9, 1.0, -1.05), (0.45, 4.6, 0.5))
            m.box("Stone", (0, 0.7, -1.1), (4.8, 0.45, 0.7))
            m.box("Stone", (0, 5.0, -1.05), (4.8, 0.45, 0.6))
            m.prism("Wall", [(-3, 6), (3, 6), (0, 8.2)], -0.9, 5.4, "z")
            for s in (-1, 1):
                m.slab("Roof", [(s * 3.7, 5.7, -1.6), (s * 3.7, 5.7, 6.5), (0, 8.6, 6.5), (0, 8.6, -1.6)], 0.4)
    for x, z in ((-48, 14), (48, 14), (-14, 10), (14, 10)):
        m.box("Wall", (x, ry + 4, z), (5, 13, 4))
        m.box("Stone", (x, ry + 17, z), (5.8, 0.8, 4.8))
        for s in (-1, 1):
            m.cyl("Panel", (x + s * 1.2, ry + 17.8, z), (x + s * 1.2, ry + 19.4, z), 0.6, seg=10)
    # the portico: steps, four columns, a pediment
    m.box("Stone", (0, -0.6, z0 - 6.4), (34, 2.5, 13))
    for k in range(4):
        m.box("Stone", (0, -0.6, z0 - 13.5 - k * 1.25), (26, 2.1 - k * 0.45, 1.25))
    for x in (-14, -7, 7, 14):
        m.box("Stone", (x, y - 0.1, z0 - 10.4), (3.2, 0.9, 3.2))
        m.lathe("Stone", (x, y + 0.8, z0 - 10.4), [(1.4, 0), (1.25, 0.5), (1.15, 1), (1.0, 15), (1.3, 15.4), (1.45, 16.2)], 18, flute=0.07)
        m.box("Stone", (x, y + 17.0, z0 - 10.4), (3.3, 0.6, 3.3))
    m.box("Stone", (0, y + 17.6, z0 - 6.4), (33, 2.0, 11.4))
    m.prism("Wall", [(-15, y + 19.6), (15, y + 19.6), (0, y + 25)], z0 - 11.2, z0 - 1.2, "z")
    for s in (-1, 1):
        m.slab("Stone", [(s * 17.5, y + 19.0, z0 - 12.4), (s * 17.5, y + 19.0, z0 - 0.2), (0, y + 25.6, z0 - 0.2), (0, y + 25.6, z0 - 12.4)], 0.8)
    m.cyl("Brass", (0, y + 21.6, z0 - 11.5), (0, y + 21.6, z0 - 11.15), 1.3, seg=22)
    for s in (-1, 1):
        m.door("Burgundy", "Brass", (s * 4.0, y, z0 + 3.0), (3.9, 10.4), yaw=s * 90)
        m.lantern("Iron", "Glow", (s * 6.4, y + 7.6, z0 - 1.1), 1.5, hang=True)
        m.lathe("Stone", (s * 11, y - 0.1, z0 - 4.0), [(1.1, 0), (0.7, 0.5), (0.9, 1.4), (1.6, 2.6), (1.7, 2.8)], 16)
    m.light(0, y + 11, z0 - 6, reach=44, bright=1.2)
    # --- inside: the hall
    m.wall("Cream", (-20, z0 + t), (-20, z1 - t), y, h - 0.8, 0.9, [(14, 8, 0, 11), (50, 6, 0, 10)], "Panel")
    m.wall("Cream", (20, z0 + t), (20, z1 - t), y, h - 0.8, 0.9, [(14, 8, 0, 11), (50, 6, 0, 10)], "Panel")
    with m.hush():
        for s in (-1, 1):
            for a, b in ((-31, -21.4), (-12.6, 15.6), (22.4, 31)):
                m.box("Panel", (s * 19.4, y, (a + b) / 2), (0.3, 4.4, b - a))
                m.box("Oak", (s * 19.3, y + 4.4, (a + b) / 2), (0.5, 0.3, b - a))
    m.box("Burgundy", (0, y, -12), (8, 0.1, 38))
    # the grand stair up the middle at the back, to a landing that joins the gallery
    m.stairs("Oak", (0, y, 6), (0, hi, 24), 9, "Panel", risers=18)
    chandelier(m, 0, y + 20.5, -10, hi + h2, 3.4)
    for s in (-1, 1):
        m.table("Panel", (s * 17.2, y, -2), (2.4, 3.2, 7))
        m.lathe("Forest", (s * 17.2, y + 3.2, -2), [(0.4, 0), (0.8, 0.9), (0.5, 1.6), (0.65, 1.9)], 14)
        with m.hush():
            for k in range(7):
                a = math.tau * k / 7
                m.ball("Burgundy", (s * 17.2 + 0.6 * math.cos(a), y + 5.5 + 0.4 * (k % 2), -2 + 0.6 * math.sin(a)), 0.55, 7, 4)
        m.box("Brass", (s * 19.35, y + 5.6, -2), (0.2, 6, 4.6))
        m.box("Forest" if s < 0 else "Plum", (s * 19.24, y + 6.0, -2), (0.2, 5.2, 3.8))
        # the knights nobody dusts
        m.box("Stone", (s * 8, y, 27), (2.4, 0.8, 2.4))
    # the gallery round the hall, and the rooms above
    gy = hi
    for ax, az, bx, bz in ((-59, -31, -20.4, 31), (20.4, -31, 59, 31), (-20.4, 24, 20.4, 31), (-20.4, -31, 20.4, -24), (-20.4, -24, -12, 24), (12, -24, 20.4, 24)):
        floor("Oak", ax, az, bx, bz, gy, 0.7, 2.4)
    m.rail("Panel", [(-4.8, gy, 24), (-12, gy, 24), (-12, gy, -24), (12, gy, -24), (12, gy, 24), (4.8, gy, 24)], 3.2, 3, 2, 0.24)
    m.wall("Plum", (-20, z0 + t), (-20, z1 - t), gy, h2, 0.9, [(31, 6, 0, 9)], "Panel")
    m.wall("Forest", (20, z0 + t), (20, z1 - t), gy, h2, 0.9, [(31, 6, 0, 9)], "Panel")
    # upstairs left: guests; upstairs right: Vincent's room
    m.bed("Panel", "Burgundy", "Cream", (44, gy, 24), 0, 8, 6)
    m.shelf("Panel", (30, gy, 29.6), (9, 7, 1.6), 4, things=["Burgundy", "Forest", "Cream"])
    m.table("Panel", (52, gy, -20), (7, 3, 3.6))
    m.chair("Panel", (52, gy, -17), 0, "Burgundy")
    m.box("Forest", (40, gy, 0), (18, 0.08, 14))
    m.lantern("Brass", "Glow", (54, gy + 3, -20), 1)
    m.light(42, gy + 8, 2, reach=34, bright=0.8, night=False)
    for x in (-50, -34):
        m.bed("Panel", "Forest", "Cream", (x, gy, 24), 0, 8, 5)
    m.box("Burgundy", (-42, gy, 0), (18, 0.08, 14))
    m.light(-42, gy + 8, 2, reach=34, bright=0.8, night=False)
    # --- the dining room (x -59..-20): the long table, the chair that turns, the fire
    cx = -40
    m.box("Forest", (cx, y, -1), (18, 0.1, 48))
    m.table("Panel", (cx, y, -1), (7, 3.2, 38), "Panel")
    m.box("Cream", (cx, y + 3.2, -1), (3, 0.06, 38.4))
    for i in range(7):
        z = -16 + i * 5
        for s in (-1, 1):
            m.chair("Panel", (cx + s * 5.0, y, z), s * 90, "Burgundy", 5)
            with m.hush():
                m.cyl("Cream", (cx + s * 2.5, y + 3.2, z), (cx + s * 2.5, y + 3.28, z), 0.62, seg=16)
                m.lathe("Glass", (cx + s * 1.9, y + 3.2, z - 0.9), [(0.2, 0), (0.05, 0.1), (0.05, 0.4), (0.22, 0.55), (0.24, 0.95)], 10)
    for z in (-11, -1, 9):
        candles(m, (cx, y + 3.26, z))
    m.light(cx, y + 7, -11, reach=22, bright=0.8, night=False)
    m.light(cx, y + 7, 9, reach=22, bright=0.8, night=False)
    # (the old man's chair is MarlowChair, by itself, since it turns)
    m.box("Stone", (cx, y, 29.6), (13, 7, 2.6))
    m.box("Black", (cx, y + 0.4, 28.24), (7, 4.6, 0.2))
    m.box("Stone", (cx, y + 7, 29.2), (15, 0.9, 3.6))
    m.box("Stone", (cx, y + 7.9, 30.2), (10, 7.3, 1.6))
    m.box("Panel", (cx, y, 28.6), (5, 0.7, 0.9))
    for k, (dx, hh) in enumerate(((-1.4, 1.5), (0, 2.4), (1.3, 1.7))):
        m.lathe("Fire", (cx + dx, y + 0.6, 27.95), [(0.1, 0), (0.55, hh * 0.35), (0.35, hh * 0.7), (0.02, hh)], 8)
    m.light(cx, y + 3, 26, FIRE, 26, 1.1, night=False)
    m.box("Brass", (cx, y + 9, 29.34), (7.4, 5.4, 0.2))
    m.box("Forest", (cx, y + 9.4, 29.22), (6.6, 4.6, 0.12))
    m.table("Panel", (-57, y, 0), (3, 3.6, 12))
    for k in range(3):
        m.lathe("Brass", (-57, y + 3.6, -4 + k * 4), [(0.8, 0), (0.95, 0.4), (0.5, 1.0), (0.1, 1.2)], 14)
    chandelier(m, cx, y + 12.2, -1, gy - 0.7, 2.6)
    # --- the study (x 20..59, z -31..8): Vincent's desk
    m.wall("Forest", (20.4, 8), (x1 - t, 8), y, h - 0.8, 0.8, [(10, 6, 0, 9.5)], "Panel")
    sx = 44
    m.box("Burgundy", (sx, y, -13), (22, 0.1, 18))
    m.box("Panel", (sx, y, -10), (11, 3.2, 1.0))
    for s in (-1, 1):
        m.box("Panel", (sx + s * 4.2, y, -12.4), (2.6, 3.2, 3.8))
        with m.hush():
            for k in range(3):
                m.box("Oak", (sx + s * 4.2, y + 0.3 + k * 0.95, -14.36), (2.1, 0.8, 0.12))
                m.ball("Brass", (sx + s * 4.2, y + 0.7 + k * 0.95, -14.5), 0.18, 7, 4)
    m.box("Panel", (sx, y + 3.2, -12), (12, 0.35, 6))
    m.box("Forest", (sx, y + 3.55, -12), (6, 0.05, 3.6))
    m.lantern("Brass", "Glow", (sx + 4.6, y + 3.55, -11), 1.1)
    m.light(sx, y + 8, -14, reach=32, bright=0.9, night=False)
    m.box("Black", (sx - 4.4, y + 3.55, -11.6), (1.3, 0.5, 0.9))
    m.lathe("Cream", (sx + 1.9, y + 3.6, -13), [(0.24, 0), (0.32, 0.4), (0.3, 0.5)], 12)
    m.chair("Panel", (sx, y, -7.0), 0, "Burgundy", 5.4)
    for x in (sx - 4, sx + 4):
        m.chair("Panel", (x, y, -18), 180, "Forest", 4.4)
    for x in (27, 37, 47):
        m.shelf("Panel", (x + 1.5, y, 6.6) if x > 30 else (57.6, y, -26), (9, 11, 1.7), 5, yaw=0 if x > 30 else -90, things=["Burgundy", "Forest", "Cream", "Black", "Brass"])
    m.ball("Forest", (24, y + 3.7, -28), 2.2, 18, 10)
    m.lathe("Panel", (24, y, -28), [(1.0, 0), (0.3, 0.4), (0.3, 2.2), (0.9, 2.6)], 14)
    # --- behind the study: the pantry, and the stairs down
    m.table("Oak", (27, y, 27), (10, 3.2, 3.4), "Panel")
    m.shelf("Oak", (57.4, y, 18), (14, 9, 1.8), 4, yaw=-90, things=["Cream", "Brass", "Forest"])
    m.rail("Panel", [(39.8, y, 26.2), (39.8, y, 8.6)], 3, 4)
    m.rail("Panel", [(46.2, y, 8.6), (46.2, y, 26.2)], 3, 4)
    by = y - 14
    m.stairs("Oak", (43, by, 10), (43, y, 26), 5.4, None, risers=16)
    # --- the ledger room, 40 by 34, under the back of the house
    lx0, lx1, lz0, lz1 = 8, 47, -2, 31
    m.box("Stone", ((lx0 + lx1) / 2, by - 1, (lz0 + lz1) / 2), (lx1 - lx0 + 3, 1, lz1 - lz0 + 3))
    for a, b in (((lx0, lz0), (lx1, lz0)), ((lx0, lz1), (lx1, lz1)), ((lx0, lz0 + 0.6), (lx0, lz1 - 0.6)), ((lx1, lz0 + 0.6), (lx1, lz1 - 0.6))):
        m.wall("Stone", a, b, by, 11.4, 1.2)
    m.box("Stone", (23.7, by + 11.4, 14.5), (32.6, 1.6, 34))
    m.box("Stone", (44, by + 11.4, 2.5), (7.4, 1.6, 10))
    with m.hush():
        for i in range(8):
            for k in range(7):
                m.box("Black" if (i + k) % 2 else "Cream", (10.9 + i * 4.8, by, 0.8 + k * 4.7), (4.74, 0.08, 4.64))
    for x in (14, 26, 38):
        if x < 38:
            m.shelf("Panel", (x, by, 29.6), (11, 9, 1.8), 5, things=["Forest", "Burgundy", "Black", "Cream"])
        m.shelf("Panel", (x, by, -0.5), (11, 9, 1.8), 5, yaw=180, things=["Burgundy", "Black", "Forest"])
    m.shelf("Panel", (9.6, by, 14.5), (22, 9, 1.8), 5, yaw=90, things=["Forest", "Black", "Burgundy", "Cream"])
    for x in (18, 30):
        m.table("Panel", (x, by, 14.5), (8, 3.1, 5))
        m.lantern("Brass", "Glow", (x + 2.6, by + 3.1, 15.6), 1)
        m.light(x, by + 7, 14.5, reach=24, bright=0.9, night=False)
        m.chair("Panel", (x, by, 18.6), 0, "Burgundy")
    for y_ in (0, 1):
        m.box("Cream", (17 + y_ * 12, by + 3.1, 14), (2.2, 0.3, 1.6), turn_y(6 - y_ * 14))
    # --- spots
    m.spot("Gate", 0, 0, -78, 180)
    m.spot("Steps", 0, 0, z0 - 22, 180)
    m.spot("Porch", 0, y, z0 - 6, 180)
    m.spot("Hall", 0, y, -20, 180)
    m.spot("HallLeft", -14, y, -12, -90)
    m.spot("HallRight", 14, y, -12, 90)
    m.spot("HallBack", -9, y, 16, 180)
    m.spot("Table", cx, y + 3.3, -1, 0)
    m.spot("Head", cx, y, 22.4, 0)
    m.spot("Foot", cx, y, -23.5, 180)
    for i, s in ((0, -1), (2, 1), (4, -1), (6, 1)):
        m.spot(f"Seat{i // 2 + 1}", cx + s * 5.0, y, -16 + i * 5, s * 90)
    m.spot("DiningDoor", -24, y, -18, 90)
    m.spot("SideTable", -54, y, 0, 90)
    m.spot("Study", sx, y, -21, 180)
    m.spot("Desk", sx, y + 3.6, -12.8, 0)
    m.spot("DeskChair", sx, y, -7.0, 0)
    m.spot("Drawer", sx - 4.2, y + 2, -14.8, 0)
    m.spot("StudyDoor", 24, y, -18, -90)
    m.spot("Pantry", 30, y, 16, 90)
    m.spot("CellarTop", 43, y, 28.4, 0)
    m.spot("CellarFoot", 43, by, 7, 0)
    m.spot("Ledgers", 24, by, 20, 0)
    m.spot("LedgerA", 17, by + 3.4, 14, 0)
    m.spot("LedgerB", 29, by + 3.4, 14, 0)
    m.spot("Ledger1", 14, by + 4, 28.4, 0)
    m.spot("Ledger2", 38, by + 4, 0.6, 180)
    m.spot("Ledger3", 10.8, by + 4, 14, 90)
    m.spot("Gallery", 0, gy, 27, 0)
    m.spot("VincentRoom", 40, gy, 0, 90)
    m.spot("Safe", 30, gy + 3, 28.4, 0)
    for i, (x, z, yaw) in enumerate(((-12, -26, 180), (30, -12, 90), (-30, -26, 180), (8, 12, 180), (50, -24, 0), (-14, 26, 180))):
        m.spot(f"Guard{i + 1}", x, y, z, yaw)
    for i, (x, z, yaw) in enumerate(((-8, -14, 30), (-10.5, -16, -110), (9, -22, 150), (11, -19.5, -20), (-34, -26, 60), (-31, -24.5, -120), (30, -26, 40), (12, 2, 90), (-13, 4, -60))):
        m.spot(f"Guest{i + 1}", x, y, z, yaw)
    return m


def big_chair():
    """The old man's chair: a high winged back. Whoever sits in it looks toward -Z."""
    m = Tale("MarlowChair")
    m.mat("Leather", FOREST, "Seats", bevel=0.14, angle=40)
    m.mat("Panel", rgb(120, 78, 56), "Trim", bevel=0.05)
    m.mat("Brass", GOLD, "Metal")
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.cyl("Panel", (sx * 1.5, 0, sz * 1.3), (sx * 1.5, 0.8, sz * 1.3), 0.16, 0.26, seg=10)
    m.box("Leather", (0, 0.8, 0), (3.8, 0.9, 3.6))
    m.box("Leather", (0, 1.7, -0.25), (2.7, 0.5, 2.9))
    m.box("Leather", (0, 1.7, 1.45), (3.4, 5.9, 0.75))
    m.cyl("Leather", (-1.3, 7.3, 1.45), (1.3, 7.3, 1.45), 0.5, seg=14)
    for s in (-1, 1):
        m.box("Leather", (s * 1.65, 1.7, -0.1), (0.7, 1.5, 3.2))
        m.box("Leather", (s * 1.65, 3.4, 0.9), (0.5, 3.4, 1.1))
        m.cyl("Leather", (s * 1.65, 3.2, -1.7), (s * 1.65, 3.2, 1.2), 0.42, seg=12)
        with m.hush():
            for k in range(6):
                m.ball("Brass", (s * 1.65, 1.0 + k * 0.36, -1.84), 0.1, 6, 4)
    with m.hush():
        for r in range(3):
            for k in range(3):
                m.ball("Brass", ((k - 1) * 0.9, 3.4 + r * 1.2, 1.06), 0.13, 6, 4)
    return m


def grounds():
    """Marlow House's garden, 230 by 230, the house standing at its middle: walls, gates, drive, hedges and
    the fountain. The gate's at -Z."""
    m = Tale("MarlowGrounds")
    m.mat("Stone", MARBLE, "Trim", bevel=0.1)
    m.mat("Wall", rgb(206, 194, 170), "Wall", bevel=0.08)
    m.mat("Gravel", rgb(222, 206, 172), "Concrete")
    m.mat("Hedge", rgb(72, 122, 74), "Wall", bevel=0.35, angle=60)
    m.mat("Leaf", rgb(92, 146, 84), "Wall", angle=70)
    m.mat("Iron", rgb(52, 56, 70), "Metal")
    m.mat("Brass", GOLD, "Metal")
    m.mat("Water", rgb(120, 200, 226), "Glass", solid=False)
    m.mat("Rose", rgb(206, 78, 98), "Seats", angle=60, solid=False)
    m.mat("White", WHITE, "Trim", bevel=0.05)
    m.mat("Glow", WARM, "Headlight", solid=False)
    r = 114
    # the wall, with piers
    gate = 13
    def run(a, b):
        ax, az = a
        bx, bz = b
        long = math.hypot(bx - ax, bz - az)
        m.wall("Wall", a, b, -0.5, 7.5, 1.6)
        n = max(1, round(long / 28))
        m.beam("Stone", (ax, 7.3, az), (bx, 7.3, bz), 2.3, 0.7)
        for i in range(n + 1):
            x, z = ax + (bx - ax) * i / n, az + (bz - az) * i / n
            m.box("Wall", (x, -0.5, z), (3, 9, 3))
            m.box("Stone", (x, 8.5, z), (3.7, 0.7, 3.7))
            m.ball("Stone", (x, 10.1, z), 2.0, 14, 8)
    run((-r, -r), (-gate, -r))
    run((gate, -r), (r, -r))
    run((r, -r), (r, r))
    run((r, r), (-r, r))
    run((-r, r), (-r, -r))
    # the gates, standing open
    for s in (-1, 1):
        with m.at(move(s * (gate - 1.6), 0, -r) @ turn_y(s * 72)):
            for k in range(9):
                x = -s * (0.8 + k * 1.3)
                m.box("Iron", (x, 0.3, 0), (0.24, 8.2 + 1.8 * math.sin(math.pi * k / 16), 0.24))
                m.ball("Brass", (x, 8.8 + 1.8 * math.sin(math.pi * k / 16), 0), (0.4, 0.7, 0.4), 8, 5)
            for y in (0.7, 4.4, 7.6):
                m.box("Iron", (-s * 6, y, 0), (11.6, 0.3, 0.3))
            m.cyl("Brass", (-s * 6, 5.9, -0.2), (-s * 6, 5.9, 0.2), 1.0, seg=20)
        m.lantern("Iron", "Glow", (s * gate, 11.1, -r), 1.7)
        m.light(s * gate, 12.6, -r, reach=34)
    # gravel: the drive in, round the fountain and off to the garage side
    def gravel(x, z, w, d):
        m.box("Gravel", (x, -0.5, z), (w, 0.62, d))
    gravel(0, -99, 22, 32)
    n = 28
    for i in range(n):
        a0, a1 = math.tau * i / n, math.tau * (i + 1) / n
        plan = [(q * math.cos(a), -66 + q * math.sin(a)) for q, a in ((11, a0), (26, a0), (26, a1), (11, a1))]
        with m.hush():
            m.prism("Gravel", plan, -0.5, 0.12)
        mid = (a0 + a1) / 2
        m.note("Gravel", "B", (18.5 * math.cos(mid), -0.19, -66 + 18.5 * math.sin(mid)), (math.cos(mid), 0, math.sin(mid)), (0, 1, 0), (15, 0.62, 5.8))
    gravel(66, -62, 82, 15)
    gravel(92, -24, 30, 61)
    # the fountain
    m.lathe("Stone", (0, -0.5, -66), [(10.6, 0), (10.6, 2.2), (11.0, 2.5), (11.0, 3.0), (9.6, 3.0), (9.4, 1.4)], 32, closed=False)
    m.cyl("Stone", (0, -0.5, -66), (0, 0.4, -66), 10.4, seg=32)
    m.cyl("Water", (0, 1.8, -66), (0, 2.05, -66), 9.5, seg=32)
    m.lathe("Stone", (0, 0.2, -66), [(2.4, 0), (1.5, 1.4), (1.0, 3.8), (2.6, 5.0), (5.2, 6.0), (5.3, 6.4), (4.8, 6.4)], 24)
    m.cyl("Water", (0, 6.35, -66), (0, 6.5, -66), 4.8, seg=24)
    m.lathe("Stone", (0, 6.4, -66), [(1.0, 0), (0.6, 0.8), (0.55, 2.6), (1.3, 3.4), (2.6, 3.9), (2.6, 4.1)], 20)
    m.ball("Brass", (0, 11.6, -66), 1.9, 16, 9)
    # clipped hedges: along the drive, and a square garden each side of the house's front
    for s in (-1, 1):
        for z, d in ((-102, 18),):
            m.box("Hedge", (s * 14, -0.3, z), (3, 4.6, d))
        for k in range(2):
            m.lathe("Hedge", (s * (30 + k * 0), -0.3, -86 + k * 40), [(2.6, 0), (2.9, 1), (2.2, 5), (0.9, 9), (0.1, 10.5)], 12)
        gx = s * 66
        if s < 0:
            for z in (-94, -44):
                for x in (-86, -46):
                    m.box("Hedge", (x, -0.3, z), (26, 3.6, 2.6))
            for x in (-97.7, -34.3):
                for z in (-84, -54):
                    m.box("Hedge", (x, -0.3, z), (2.6, 3.6, 17.4))
            m.box("Gravel", (gx, -0.5, -69), (58, 0.6, 5))
            m.box("Gravel", (gx, -0.5, -69), (5, 0.62, 44))
            m.lathe("Stone", (gx, 0, -69), [(2.0, 0), (1.2, 0.6), (0.8, 2.4), (1.8, 3.8), (1.9, 4.2)], 18)
            for x in (-82, -50):
                for z in (-82, -56):
                    m.box("Stone", (x, -0.4, z), (12, 1.0, 8))
                    with m.hush():
                        for i in range(8):
                            m.ball("Leaf", (x - 4.4 + (i % 4) * 2.9, 1.2, z - 1.8 + (i // 4) * 3.6), (2.7, 1.8, 2.7), 9, 5)
                            m.ball("Rose", (x - 4.4 + (i % 4) * 2.9, 2.2, z - 1.8 + (i // 4) * 3.6), 0.9, 7, 4)
                            m.ball("Rose", (x - 3.5 + (i % 4) * 2.9, 1.9, z - 2.6 + (i // 4) * 3.6), 0.7, 7, 4)
                    m.note("Leaf", "B", (x, 1.3, z), (1, 0, 0), (0, 1, 0), (11, 1.6, 7))
    for x, z, k in ((-90, 30, 0), (-84, 84, 1), (84, 78, 2), (40, 92, 3), (-34, 90, 4), (92, 36, 5)):
        h = 15 + (k % 3) * 2
        m.cyl("Wall", (x, -1, z), (x, h * 0.55, z), 1.3, 0.9, seg=10)
        for j, (dx, dy, dz, q) in enumerate(((0, 0.95, 0, 13), (4.4, 0.72, 1.5, 9), (-3.8, 0.74, -2.4, 9.5), (0.6, 0.7, -4.2, 8), (-1.6, 0.68, 4.2, 8.5))):
            m.ball("Leaf" if j % 2 == 0 else "Hedge", (x + dx, h * dy, z + dz), (q, q * 0.8, q), 12, 7)
    # a terrace behind the house, with tables
    m.box("Stone", (0, -0.5, 44), (70, 1.3, 23))
    m.stairs("Stone", (0, 0, 57), (0, 0.8, 55.5), 14, risers=2)
    m.box("Stone", (0, 0.8, 33.4), (10, 0.7, 1.8))
    for x in (-24, -10, 12, 26):
        m.cyl("White", (x, 0.8, 45), (x, 3.7, 45), 0.2, seg=8)
        m.cyl("White", (x, 3.7, 45), (x, 3.9, 45), 2.0, seg=18)
        for s in (-1, 1):
            m.chair("White", (x + s * 3.1, 0.8, 45), s * 90)
    for x in (-34, 34):
        for z in (36, 54):
            m.lathe("Stone", (x, 0.8, z), [(1.2, 0), (0.8, 0.5), (1.0, 1.5), (1.9, 2.8), (2.0, 3.0)], 16)
            m.ball("Leaf", (x, 4.8, z), 3.4, 12, 7)
    for x, z in ((-24, -50), (24, -50), (52, -52), (-20, 56), (20, 56)):
        m.cyl("Iron", (x, -0.3, z), (x, 9, z), 0.24, 0.18, seg=10)
        m.cyl("Iron", (x, -0.3, z), (x, 0.7, z), 0.6, 0.35, seg=12)
        m.lantern("Iron", "Glow", (x, 9, z), 1.5)
        m.light(x, 9.6, z, reach=36)
    m.spot("Gate", 0, 0, -122, 180)
    m.spot("Sign", 20, 4, -r - 0.95)
    m.spot("Drive", 0, 0.2, -100, 180)
    m.spot("Fountain", 0, 0.2, -86, 180)
    m.spot("Parking", 92, 0.2, -20, 0)
    m.spot("Terrace", 0, 0.8, 48, 180)
    m.spot("Garden", -66, 0.2, -62, 0)
    m.spot("Back", 0, 0, 84, 0)
    for i, (x, z, yaw) in enumerate(((-26, -58, 0), (30, -76, 0), (70, -60, 90), (-30, 50, 180), (32, 48, 180))):
        m.spot(f"Guard{i + 1}", x, 0.2, z, yaw)
    return m


def visitors():
    """Ironhold's visitors' building, 44 by 34, its front toward -Z: a waiting room, then the booths."""
    m = Tale("VisitBuilding")
    m.mat("Brick", rgb(158, 150, 146), "Wall", bevel=0.05)
    m.mat("Inside", rgb(196, 206, 200), "Wall", bevel=0.03)
    m.mat("Floor", rgb(176, 178, 180), "Concrete")
    m.mat("Trim", rgb(74, 92, 112), "Trim", bevel=0.05)
    m.mat("Glass", GLASS, "Glass")
    m.mat("Steel", STEEL, "Metal", bevel=0.03)
    m.mat("Orange", rgb(226, 134, 62), "Seats", bevel=0.06)
    m.mat("Dark", DARK, "Trim", bevel=0.03)
    m.mat("Cream", CREAM, "Trim", bevel=0.03)
    m.mat("Oak", WOOD, "Trim", bevel=0.04)
    m.mat("Red", RED, "Seats", bevel=0.04)
    m.mat("Glow", rgb(236, 244, 255), "Headlight", solid=False)
    m.mat("Asphalt", rgb(92, 94, 104), "Concrete")
    m.mat("Line", WHITE, "Concrete", solid=False)
    w, d, y, h = 44, 36, 0.8, 11
    m.box("Floor", (0, -0.6, 0), (w + 1, 1.4, d + 1))
    m.wall("Brick", (-22, -17.6), (22, -17.6), y, h, 0.8, [(9, 9, 3.6, 4.4), (22, 7, 0, 8), (35, 9, 3.6, 4.4)], "Trim", "Glass")
    m.wall("Brick", (-22, 17.6), (22, 17.6), y, h, 0.8, [(33, 4.4, 0, 8)], "Trim")
    for x in (-21.6, 21.6):
        m.wall("Brick", (x, -17.2), (x, 17.2), y, h, 0.8, [(9, 6, 4.4, 3.4)], "Trim", "Glass")
    m.box("Trim", (0, y + h, 0), (w + 1.8, 1.0, d + 1.8))
    m.box("Brick", (0, y + h + 1.0, 0), (w - 1, 0.3, d - 1))
    m.box("Trim", (0, y + 8.4, -20.4), (12, 0.6, 5))
    for s in (-1, 1):
        m.cyl("Steel", (s * 5.2, 0, -22.2), (s * 5.2, y + 8.4, -22.2), 0.25, seg=10)
    m.box("Floor", (0, -0.4, -20.4), (12, 1.0, 5))
    m.box("Trim", (0, y + 9.4, -18.2), (24, 2.2, 0.5))
    m.spot("Sign", 0, y + 10.5, -18.5)
    m.light(0, y + 7.6, -21, rgb(236, 244, 255), 30)
    # the waiting room: rows of chairs, a desk, notices, a clock
    for r in range(2):
        for k in range(5):
            x = -19 + k * 2.6
            z = -11 + r * 5
            m.box("Orange", (x, y + 1.7, z), (2.1, 0.3, 2))
            m.box("Orange", (x, y + 2.0, z + 0.9), (2.1, 2.0, 0.3))
        m.box("Steel", (-13.8, y + 1.3, -11 + r * 5), (13, 0.25, 0.5))
        for x in (-19, -8.6):
            m.box("Steel", (x, y, -11 + r * 5), (0.25, 1.3, 1.6))
    m.box("Trim", (13.5, y, -8), (12, 3.6, 2.6))
    m.box("Cream", (13.5, y + 3.6, -8.1), (12.6, 0.25, 3.2))
    m.box("Dark", (15.6, y + 3.85, -7.8), (2.0, 1.5, 0.3))
    m.box("Cream", (11.2, y + 3.85, -8.2), (1.3, 0.12, 0.9), turn_y(8))
    m.box("Oak", (-20.9, y + 3.4, 1.4), (0.2, 4, 5.6))
    with m.hush():
        for k, (dy, dz) in enumerate(((0.4, -1.8), (0.6, 0.2), (0.3, 1.9), (2.3, -1.2), (2.2, 1.3))):
            m.box(("Cream", "Orange", "Cream", "Red", "Cream")[k], (-20.75, y + 3.4 + dy, 1.4 + dz), (0.1, 1.3, 1.1))
    m.cyl("Cream", (8, y + 8.2, 3.44), (8, y + 8.2, 3.3), 0.95, seg=22)
    m.cyl("Dark", (8, y + 8.2, 3.5), (8, y + 8.2, 3.42), 1.1, seg=22)
    # the wall across, with the door to the booths
    m.wall("Inside", (-21.2, 4), (21.2, 4), y, h, 0.7, [(5, 4.6, 0, 8)], "Trim")
    # the booths: a glass wall with a counter through it, four places a side, phones
    bz = 11.2
    m.box("Trim", (2.6, y, bz), (37.2, 3.2, 0.5))
    m.box("Steel", (2.6, y + 3.2, bz), (37.2, 0.25, 3.8))
    m.box("Glass", (2.6, y + 3.45, bz), (37.2, 5.0, 0.16))
    m.box("Trim", (2.6, y + 8.45, bz), (37.2, h - 8.45, 0.5))
    m.wall("Inside", (-16, bz + 0.25), (-16, 17.2), y, h, 0.6)
    for k in range(5):
        x = -15.6 + k * 9.1
        for s in (-1, 1):
            m.box("Inside", (x, y + 3.45, bz + s * 1.05), (0.4, 5, 1.8))
    for k in range(4):
        x = -11 + k * 9.1
        for s in (-1, 1):
            m.cyl("Steel", (x, y, bz + s * 3.4), (x, y + 1.7, bz + s * 3.4), 0.18, seg=8)
            m.cyl("Orange", (x, y + 1.7, bz + s * 3.4), (x, y + 2.0, bz + s * 3.4), 0.95, seg=16)
            m.box("Dark", (x + 3.9, y + 4.6, bz + s * 1.0), (0.3, 1.6, 0.8))
            m.box("Dark", (x + 3.66, y + 4.7, bz + s * 1.0), (0.26, 1.3, 0.34))
    for x, z in ((-12, -7), (10, -4), (-6, 7.4), (12, 7.4), (0, 14.6)):
        m.box("Glow", (x, y + h - 0.35, z), (5, 0.2, 1.4))
        m.light(x, y + h - 2, z, rgb(236, 244, 255), 22, 0.8, night=False)
    # the lot in front
    m.box("Asphalt", (0, -0.5, -45), (74, 0.6, 44))
    for k in range(8):
        m.box("Line", (-31.5 + k * 9, 0.1, -56), (0.5, 0.04, 17))
    for s in (-1, 1):
        x = s * 34
        m.cyl("Steel", (x, 0, -30), (x, 15, -30), 0.3, 0.2, seg=10)
        m.beam("Steel", (x, 14.8, -30), (x - s * 5, 15.6, -30), 0.24)
        m.box("Glow", (x - s * 5, 15.2, -30), (2.4, 0.3, 1.1))
        m.light(x - s * 5, 14.4, -30, rgb(236, 244, 255), 44)
    m.cyl("Steel", (25, 0, -27), (25, 3, -27), 1.1, 1.25, seg=14)
    m.cyl("Dark", (25, 3, -27), (25, 3.2, -27), 1.3, seg=14)
    m.spot("Lot", 0, 0.1, -40, 0)
    m.spot("ParkA", -9, 0.1, -56, 0)
    m.spot("ParkB", 18, 0.1, -56, 0)
    m.spot("Trash", 25, 3.4, -27, 0)
    m.spot("Door", 0, y, -14.4, 180)
    m.spot("Clerk", 13.5, y, -5, 0)
    m.spot("Counter", 11.2, y + 4, -8.2, 180)
    m.spot("BoothDoor", -16.8, y, 1, 180)
    m.spot("Visitor", 7.2, y, bz - 3.4, 180)
    m.spot("Inmate", 7.2, y, bz + 3.4, 0)
    m.spot("Inmate2", -1.9, y, bz + 3.4, 0)
    m.spot("Visitor2", -1.9, y, bz - 3.4, 180)
    m.spot("Watch", -30, 0.1, -36, -120)
    return m


def apartment():
    """Fifteen years ago: one warm room and a kitchen, built where nobody can wander in. 34 by 26, its
    door toward -Z."""
    m = Tale("Apartment")
    m.mat("Paper", rgb(226, 186, 138), "Wall", bevel=0.03)
    m.mat("Stripe", rgb(214, 168, 118), "Wall", solid=False)
    m.mat("Cream", CREAM, "Trim", bevel=0.04)
    m.mat("Oak", WOOD, "Trim", bevel=0.04)
    m.mat("Brown", WOOD_DARK, "Trim", bevel=0.04)
    m.mat("Teal", TEAL, "Seats", bevel=0.05)
    m.mat("Red", rgb(200, 84, 70), "Seats", bevel=0.05)
    m.mat("Green", GREEN, "Seats", bevel=0.05)
    m.mat("Dark", DARK, "Trim", bevel=0.03)
    m.mat("Night", rgb(44, 58, 100), "Headlight", solid=False)
    m.mat("Brass", GOLD, "Metal")
    m.mat("Glow", WARM, "Headlight", solid=False)
    m.mat("Steel", STEEL, "Metal")
    w, d, h = 34, 26, 11
    m.planks("Oak", -17, -13, 17, 13, 0, 0.6, 1.5)
    m.box("Cream", (0, h, 0), (w, 0.5, d))
    m.wall("Paper", (-17, -12.6), (17, -12.6), 0, h, 0.8, [(25, 4.4, 0, 8)], "Cream")
    m.wall("Paper", (-17, 12.6), (17, 12.6), 0, h, 0.8, [(9, 6, 3.6, 5), (27, 5, 4, 4)], "Cream")
    m.wall("Paper", (-16.6, -12.2), (-16.6, 12.2), 0, h, 0.8, [(12, 6, 3.6, 5)], "Cream")
    m.wall("Paper", (16.6, -12.2), (16.6, 12.2), 0, h, 0.8)
    for x, z, a, b in ((-8, 13.2, 7, 0.2), (10, 13.2, 6, 0.2), (-17.3, -0.2, 0.2, 7)):
        m.box("Night", (x, 3, z), (a, 6, b))
    with m.hush():
        for k in range(13):
            for z, s in ((12.17, -1),):
                x = -15.6 + k * 2.6
                if not (-11.6 < x < -4.4 or 6.9 < x < 13.1):
                    m.box("Stripe", (x, 0.6, z), (0.8, h - 0.8, 0.06))
        for k in range(9):
            m.box("Stripe", (16.17, 0.6, -10.4 + k * 2.6), (0.06, h - 0.8, 0.8))
        for a, b, z in ((-16.2, 5.6, -12.1), (10.4, 16.2, -12.1), (-16.2, 16.2, 12.1)):
            m.box("Cream", ((a + b) / 2, 0, z), (b - a, 0.6, 0.2))
    m.door("Brown", "Brass", (8, 0, -12.5), (3.7, 7.6), open=0)
    m.box("Red", (-8, 8.6, 11.9), (8.6, 0.5, 0.4))
    for s in (-1, 1):
        m.box("Red", (-8 + s * 3.7, 2.4, 11.9), (1.3, 6.3, 0.3))
    # the table, set for dinner, and the books beside it
    m.table("Oak", (-2, 0, -1), (8, 2.9, 5), "Brown")
    m.box("Red", (-2, 2.9, -1), (8.2, 0.05, 2.2))
    for x, z, yaw in ((-4, 2.8, 0), (0, 2.8, 0), (-2, -5, 180)):
        m.chair("Brown", (x, 0, z), yaw, "Teal")
    m.cyl("Dark", (-2, 7.6, -1), (-2, h, -1), 0.06, seg=6)
    m.lathe("Green", (-2, 6.7, -1), [(1.5, 0), (1.1, 0.6), (0.3, 1.0)], 18)
    m.ball("Glow", (-2, 6.7, -1), 0.7, 10, 5)
    m.light(-2, 6.2, -1, WARM, 30, 1.3, night=False)
    # the kitchen along the right-hand wall
    m.box("Cream", (14.8, 0, 5), (2.8, 3.0, 13))
    m.box("Oak", (14.7, 3.0, 5), (3.1, 0.25, 13.3))
    m.box("Steel", (14.8, 0.0, -4.2), (3, 3.4, 3.6))
    for dz in (-0.8, 0.8):
        m.cyl("Dark", (14.8, 3.4, -4.2 + dz), (14.8, 3.5, -4.2 + dz), 0.6, seg=14)
    m.lathe("Red", (14.8, 3.5, -5), [(0.75, 0), (0.8, 0.8), (0.76, 0.85), (0.1, 1.05)], 16)
    m.light(13, 6.8, -4, WARM, 14, 0.7, night=False)
    m.box("Teal", (14.7, 0, -8.8), (3.2, 7, 3.6))
    m.box("Steel", (13.0, 3.6, -7.6), (0.2, 2.2, 0.2))
    m.shelf("Oak", (15.6, 5.6, 6), (8, 3.6, 1.2), 2, yaw=-90, things=["Cream", "Teal", "Red"])
    # the couch, a radio, her mother's desk with the ledgers
    m.box("Green", (-12.6, 0, 8.6), (6.6, 1.7, 3.2))
    m.box("Green", (-12.6, 1.7, 9.9), (6.6, 2.2, 0.8))
    for s in (-1, 1):
        m.box("Green", (-12.6 + s * 3.0, 1.7, 8.4), (0.7, 1.0, 2.6))
    m.box("Teal", (-11, 0, 3), (8, 0.07, 6))
    m.table("Brown", (-14.4, 0, -8), (3.6, 2.9, 6.4))
    m.chair("Brown", (-11.4, 0, -8), 90, "Red")
    for k in range(3):
        m.box("Green" if k % 2 else "Red", (-14.6, 2.9 + k * 0.32, -9.6), (1.6, 0.3, 2.1), turn_y(k * 7))
    m.box("Cream", (-14, 2.9, -7), (1.5, 0.05, 2.0), turn_y(-6))
    m.lathe("Green", (-15.2, 2.9, -5.6), [(0.4, 0), (0.1, 0.12), (0.1, 1.1), (0.7, 1.2), (0.45, 1.8)], 14)
    m.light(-14, 5, -6, WARM, 13, 0.8, night=False)
    m.shelf("Oak", (3, 0, 11.6), (5, 3.4, 1.4), 2, things=["Red", "Teal", "Green", "Cream"])
    m.box("Brown", (3, 3.4, 11.6), (2.6, 1.5, 1.0))
    m.box("Cream", (2.6, 3.7, 11.06), (1.4, 0.9, 0.08))
    m.cyl("Brass", (3.9, 4.15, 11.1), (3.9, 4.15, 10.98), 0.24, seg=12)
    m.spot("Start", -8, 0, 5, 0)
    m.spot("Table", -2, 3.0, -1, 0)
    m.spot("Plates", 13.4, 0, 5, -90)
    m.spot("Homework", -3.4, 3.0, 0.4, 0)
    m.spot("Rosa", 11.2, 0, -3.6, -90)
    m.spot("Ledger", -14, 3.0, -7, 90)
    m.spot("Door", 8, 0, -9, 0)
    m.spot("Outside", 8, 0, -15.5, 180)
    m.spot("OfficerA", 6.2, 0, -10.5, 180)
    m.spot("OfficerB", 10.4, 0, -10.6, 180)
    m.spot("Vincent", 8, 0, -8.2, 180)
    m.spot("Radio", 3, 4.9, 11.4, 0)
    return m


def flowers():
    """Rosa's stand: an awning, buckets of flowers and a chair."""
    m = Tale("RosaStand")
    m.mat("Wood", WOOD_PALE, "Trim", bevel=0.05)
    m.mat("Green", GREEN, "Trim", bevel=0.05)
    m.mat("White", WHITE, "Trim", bevel=0.04)
    m.mat("Tin", STEEL, "Metal")
    m.mat("Leaf", LEAF, "Wall", angle=70, solid=False)
    colors = (("Red", rgb(220, 84, 92)), ("Yellow", rgb(248, 204, 84)), ("Violet", rgb(168, 118, 206)), ("Pink", rgb(244, 164, 184)))
    for k, c in colors:
        m.mat(k, c, "Seats", angle=70, solid=False)
    for r in range(3):
        m.box("Wood", (0, 0, -1.8 + r * 1.9), (10, 0.9 + r * 1.0, 1.9))
    for x in (-5.2, 5.2):
        for z in (-3, 4):
            m.box("Green", (x, 0, z), (0.36, 8.6 if z > 0 else 7.4, 0.36))
    n = 10
    for i in range(n):
        x0, x1 = -5.8 + i * 11.6 / n, -5.8 + (i + 1) * 11.6 / n
        m.slab("Green" if i % 2 else "White", [(x0, 7.2, -4.2), (x1, 7.2, -4.2), (x1, 8.9, 4.4), (x0, 8.9, 4.4)], 0.16)
        m.box("Green" if i % 2 else "White", ((x0 + x1) / 2, 6.3, -4.2), (x1 - x0, 0.95, 0.12))
    for r in range(3):
        for k in range(5):
            x, y, z = -4 + k * 2, 0.9 + r * 1.0, -1.8 + r * 1.9
            m.cyl("Tin", (x, y, z), (x, y + 1.1, z), 0.55, 0.7, seg=14)
            key = colors[(k + r) % 4][0]
            m.ball("Leaf", (x, y + 1.35, z), (1.5, 1.0, 1.5), 9, 5)
            with m.hush():
                for j in range(6):
                    a = math.tau * j / 6
                    m.ball(key, (x + 0.5 * math.cos(a), y + 1.95 + 0.2 * (j % 2), z + 0.5 * math.sin(a)), 0.5, 7, 4)
            m.note(key, "S", (x, y + 1.95, z), (1, 0, 0), (0, 1, 0), (1.3, 0.8, 1.3))
    m.chair("Wood", (7.4, 0, 1), 0, "Green")
    m.box("White", (0, 5.2, 4.05), (7, 1.6, 0.2))
    m.box("White", (0, 6.2, -4.33), (7.4, 1.15, 0.14))
    m.spot("Sign", 0, 6.78, -4.46)
    m.spot("Rosa", 7.4, 0, -1.6, 0)
    m.light(0, 6.6, -1, WARM, 18, 0.9)
    return m



def desk():
    """Rosa's writing desk: two ledgers, a green lamp, a cup of pencils and a cup of black coffee."""
    m = Tale("LedgerDesk")
    m.mat("Wood", WOOD, "Trim", bevel=0.05)
    m.mat("Leather", FOREST, "Seats", bevel=0.02)
    m.mat("Brass", GOLD, "Metal")
    m.mat("Paper", PAPER, "Trim")
    m.mat("Teal", TEAL, "Trim", bevel=0.03)
    m.mat("Red", RED, "Trim", bevel=0.03)
    m.mat("White", WHITE, "Trim", angle=50)
    m.mat("Glow", FIRE, "Headlight", solid=False)
    for x in (-1.75, 1.75):
        for z in (-0.85, 0.85):
            m.cyl("Wood", (x, 0, z), (x, 2.5, z), 0.1, 0.17, seg=10)
    m.box("Wood", (0, 1.85, 0), (3.7, 0.66, 1.9))
    m.box("Wood", (0, 2.51, 0), (4.3, 0.18, 2.4))
    m.box("Leather", (0, 2.69, -0.25), (2.5, 0.04, 1.4))
    for x in (-1.1, 0, 1.1):
        m.box("Wood", (x, 1.95, -0.99), (0.98, 0.46, 0.08))
        m.ball("Brass", (x, 2.18, -1.08), 0.13, 10, 6)
    m.box("Wood", (0, 2.69, 1.02), (4.1, 0.5, 0.24))
    # one open, with its pages up either side of the spine, and one shut
    for s in (-1, 1):
        m.slab("Paper", [(0, 2.8, -0.75), (s * 0.74, 2.87, -0.75), (s * 0.74, 2.87, 0.25), (0, 2.8, 0.25)], 0.08)
        for k in range(4):
            z = -0.6 + k * 0.2
            m.slab("Teal", [(s * 0.12, 2.858, z), (s * 0.64, 2.908, z), (s * 0.64, 2.908, z + 0.035), (s * 0.12, 2.858, z + 0.035)], 0.012)
    m.box("Red", (-1.62, 2.69, -0.3), (0.74, 0.2, 1.0))
    m.box("Paper", (-1.62, 2.89, -0.3), (0.66, 0.05, 0.92))
    m.box("Red", (-1.62, 2.94, -0.3), (0.74, 0.05, 1.0))
    m.cyl("Brass", (1.55, 2.69, 0.5), (1.55, 2.79, 0.5), 0.34, seg=16)
    m.cyl("Brass", (1.55, 2.79, 0.5), (1.55, 3.7, 0.5), 0.06, seg=10)
    m.cyl("Leather", (1.05, 3.72, 0.4), (2.05, 3.72, 0.4), 0.27, seg=16)
    m.ball("Glow", (1.55, 3.42, 0.4), (0.3, 0.18, 0.22), 10, 6)
    m.lathe("White", (1.6, 2.69, -0.5), [(0, 0.0), (0.16, 0.0), (0.21, 0.32), (0.18, 0.32), (0.15, 0.06), (0, 0.06)], 14)
    m.cyl("Teal", (-1.7, 2.69, 0.62), (-1.7, 3.05, 0.62), 0.16, seg=12)
    for i, key in enumerate(("Red", "Brass", "Wood")):
        a = math.tau * i / 3
        m.beam(key, (-1.7 + 0.05 * math.cos(a), 2.95, 0.62 + 0.05 * math.sin(a)), (-1.7 + 0.12 * math.cos(a), 3.4, 0.62 + 0.12 * math.sin(a)), 0.045)
    return m


VIEWS = {
    "LedgerDesk": [("a", (-4.6, 6, -6.5), (0, 2.2, 0), 34)],
    "MarlowHouse": [("a", (-96, 50, -124), (0, 14, -6), 34), ("hall", (0, 10, -29), (0, 9, 10), 17), ("dine", (-24, 11, -28), (-42, 5, 14), 17), ("study", (24, 11, -29), (46, 4, -4), 17), ("cellar", (42, -5, 3), (18, -9, 22), 17)],
    "MarlowChair": [("a", (-7, 6, -9), (0, 3.6, 0), 34)],
    "MarlowGrounds": [("a", (-150, 90, -210), (0, 0, -30), 34), ("b", (40, 26, -140), (-20, 0, -60), 30)],
    "VisitBuilding": [("a", (-50, 26, -90), (0, 4, -18), 34), ("in", (19, 9, -15), (-10, 3, 2), 17), ("booth", (-14, 8, 5), (8, 3.4, 12), 17)],
    "Apartment": [("in", (12, 8.6, -11), (-6, 2, 5), 17), ("in2", (-14, 8, 11), (8, 2, -8), 17)],
    "RosaStand": [("a", (-13, 9, -17), (0, 3.6, 0), 34)],
}

if __name__ == "__main__":
    build([house, big_chair, grounds, visitors, apartment, flowers, desk], "Estate", "Marlow's places as plain parts: the house and its grounds, the visitors' building, the apartment.", VIEWS)
