"""Ironhold's buildings and yard: the Central Precinct and its garage, and the penitentiary's gatehouse,
cell blocks, guard towers, walls and yard gear (see kit.py for the axes and rules).

They're drawn to stand where Tools/Justice's plain ones stood, facing -Z: Precinct 140 x 64, its garage
120 x 30 (doors to the front), Gatehouse 72 x 16 round a 22-wide gate, CellBlock 150 x 36, GuardTower 16
across, JailWall in 30-stud lengths (outside to -Z). Every Face is a flat board the map letters.

    blender --background --python art/blender/ironhold.py                  # export art/export/bundles/Ironhold.*
    blender --background --python art/blender/ironhold.py -- preview <dir> # and render them
"""

import importlib
import math
import os
import random
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402
import pinehaven  # noqa: E402

importlib.reload(kit)
importlib.reload(pinehaven)
from joule import LAMP, arc, column, faces_round, ledge  # noqa: E402
from kit import GLASS, Model, move, place, rgb, turn_x, turn_y  # noqa: E402
from pinehaven import ac_unit, bracketed_cornice, separate, window  # noqa: E402

BRICK = rgb(158, 88, 72)
BRICK_DARK = rgb(132, 70, 60)
LIME = rgb(226, 218, 202)
LIME_DARK = rgb(178, 170, 156)
NAVY = rgb(36, 56, 108)
GRANITE = rgb(158, 158, 160)
GRANITE_DARK = rgb(120, 122, 128)
SLATE = rgb(70, 80, 98)
STEEL = rgb(74, 78, 88)
BRIGHT = rgb(176, 182, 190)


def mats(m, body, stone, dark, roof=SLATE):
    m.mat("Body", body, "Wall")
    m.mat("BodyDark", dark if body != BRICK else BRICK_DARK, "Wall")
    m.mat("Trim", stone, "Concrete")
    m.mat("Stone", rgb(212, 200, 178) if body == BRICK else stone, "Concrete")
    m.mat("StoneDark", dark, "Concrete")
    m.mat("Sash", rgb(238, 238, 234), "Frame")
    m.mat("Navy", NAVY, "Accent")
    m.mat("Face", NAVY, "Accent")
    m.mat("Door", rgb(44, 62, 92), "Accent")
    m.mat("Metal", STEEL, "Metal")
    m.mat("Bright", BRIGHT, "Metal")
    m.mat("Brass", rgb(222, 178, 84), "Metal")
    m.mat("Roof", roof, "Roof")
    m.mat("Windows", GLASS, "Glass")
    m.mat("WindowsLitA", GLASS, "Glass")
    m.mat("WindowsLitB", GLASS, "Glass")
    m.mat("WindowsLitC", GLASS, "Glass")
    m.mat("Lamp", LAMP, "Headlight")


LIT = ("Windows", "WindowsLitA", "Windows", "WindowsLitB", "WindowsLitC")


def scatter(m, key, x0, x1, y0, y1, holes, seed, size=(2.2, 0.75), share=0.07, out=0.14):
    """Odd bricks (or stones) standing a hair proud of a wall facing -Z, clear of `holes` (x0, y0, x1, y1)."""
    rng = random.Random(seed)
    w, h = size
    for r in range(int((y1 - y0) / h)):
        y = y0 + r * h
        off = w / 2 if r % 2 else 0
        for c in range(int((x1 - x0 - off) / w)):
            x = x0 + off + c * w
            if rng.random() > share or any(x + w > a - 0.3 and x < c1 + 0.3 and y + h > b - 0.3 and y < d + 0.3 for a, b, c1, d in holes):
                continue
            m.box(key, (x + w / 2, y + 0.06, -out / 2 + 0.05), (w - 0.14, h - 0.12, out + 0.1))


def quoins(m, key, x, y0, y1, side, z=0.0, tall=1.7):
    """Alternating corner stones at the end of a wall facing -Z; `side` is which way the wall runs."""
    n = max(1, round((y1 - y0) / tall))
    s = (y1 - y0) / n
    for i in range(n):
        w = 2.8 if i % 2 else 1.9
        m.box(key, (x + side * (w / 2 - 0.35), y0 + i * s + 0.07, z - 0.12), (w, s - 0.14, 0.7))


def arched(m, x, y, w, h, glass, bars=1, keystone=True):
    """A round-headed window in a stone surround."""
    r = w / 2
    m.window(x, y, w, h, "Sash", glass, bars, False, 0.0, True)
    path = [(x + r + 0.45, y)] + [(px, py) for px, py in arc(x, y + h - r, r + 0.45, 0, 180, 10)] + [(x - r - 0.45, y)]
    for a, b in zip(path, path[1:]):
        if a != b:
            m.beam("Trim", (*a, -0.35), (*b, -0.35), 0.9, 0.9)
    if keystone:
        m.box("StoneDark", (x, y + h - 0.35, -0.55), (1.1, 1.9, 1.1), taper=1.3)
    m.box("Trim", (x, y - 0.6, -0.45), (w + 2.4, 0.6, 1.3))


def star(m, key, x, y, z, r, thick):
    pts = []
    for i in range(10):
        a = math.pi / 2 + math.pi * i / 5
        q = r if i % 2 == 0 else r * 0.45
        pts.append((x + q * math.cos(a), y + q * math.sin(a)))
    m.prism(key, pts, z - thick, z, "z")


def globe_lamp(m, x, y, z, tall=3.0):
    """A white globe on a short iron post."""
    m.lathe("Metal", (x, y, z), [(0.6, 0), (0.6, 0.3), (0.22, 0.7), (0.2, tall), (0.55, tall + 0.2), (0.55, tall + 0.4)], 10)
    m.lathe("Lamp", (x, y + tall + 0.4, z), [(0.4, 0), (0.85, 0.35), (0.95, 0.9), (0.7, 1.45), (0.1, 1.75)], 12)


# --- the Central Precinct -----------------------------------------------------------------------------


def precinct():
    m = Model("Precinct")
    mats(m, BRICK, LIME, LIME_DARK)
    w, d, top = 140, 64, 32.5
    floors = (4.6, 15.4, 24.4)
    m.box("StoneDark", (0, 0, 0), (w + 1.6, 2.4, d + 1.6))
    m.box("Trim", (0, 2.4, 0), (w + 1.2, 0.5, d + 1.2))
    m.box("Stone", (0, 2.9, 0), (w, 9.9, d))
    m.box("Body", (0, 12.8, 0), (w, top - 12.8, d))
    for side, length, frame in faces_round(m, w, d):
        half = length / 2
        front = side == "front"
        n = 14 if length > 100 else 6
        step = (length - 8) / n
        xs = [(-n / 2 + 0.5 + i) * step for i in range(n)]
        with frame:
            holes = []
            # the ground floor's courses of dressed stone, open round each window
            wide = 5.0
            for i in range(5):
                y = 3.0 + i * 1.95
                edges = [-half - 0.2] + [e for x in xs if not (front and abs(x) < 21) for e in (x - wide / 2 - 0.9, x + wide / 2 + 0.9)] + [half + 0.2]
                if front:
                    cut = [e for e in edges if e < -20] + [-20.2, 20.2] + [e for e in edges if e > 20]
                    edges = cut
                for a, b in zip(edges[::2], edges[1::2]):
                    if front and a >= -20.3 and b <= 20.3:
                        continue
                    m.box("Stone", ((a + b) / 2, y, -0.1), (b - a, 1.78, 0.6))
            m.box("Trim", (0, 12.7, -0.35), (length + 1.4, 0.7, 1.2))
            m.box("Trim", (0, 13.4, -0.2), (length + 0.8, 0.5, 0.8))
            for i, x in enumerate(xs):
                if front and abs(x) < 21:
                    continue
                arched(m, x, floors[0], wide, 7.4, LIT[(i * 3 + len(side)) % 5], 2)
                for f in (1, 2):
                    h = 6.0 if f == 1 else 5.2
                    window(m, x, floors[f], 4.2, h, LIT[(i * 2 + f * 3 + len(side)) % 5], hood=f == 1)
                    holes.append((x - 3, floors[f] - 1.4, x + 3, floors[f] + h + 1.4))
                # a navy panel between the floors
                m.box("Navy", (x, 22.45, -0.15), (3.4, 0.8, 0.4))
            scatter(m, "BodyDark", -half + 3, half - 3, 14.2, 31.4, holes + ([(-21, 0, 21, 40)] if front else []), len(side) * 7)
            for s in (-1, 1):
                quoins(m, "Trim", s * half, 13.9, 31.4, -s)
            # brick piers between the bays
            for i in range(n - 1):
                x = (xs[i] + xs[i + 1]) / 2
                if front and abs(x) < 23:
                    continue
                m.box("Body", (x, 13.9, -0.25), (1.7, 17, 0.8))
                m.box("Trim", (x, 30.6, -0.35), (2.1, 0.9, 1.0))
            if front:
                bracketed_cornice(m, -half, -21, 31.6, 1.8, 3.2)
                bracketed_cornice(m, 21, half, 31.6, 1.8, 3.2)
            else:
                bracketed_cornice(m, -half, half, 31.6, 1.8, 3.4)
    # the parapet, with a stone cap and a panel over each end
    ledge(m, "Body", w - 0.4, d - 0.4, 34.3, 1.9, 0.0, 0.9)
    ledge(m, "Trim", w - 0.4, d - 0.4, 36.2, 0.5, 0.35, 1.3)
    m.box("Roof", (0, top, 0), (w - 2, 1.0, d - 2))
    # the entrance: a stone pavilion, a portico on four columns, steps, a pediment with the badge
    z = -d / 2
    m.box("Stone", (0, 0, z - 1.3), (40, 34, 3.4))
    m.box("Trim", (0, 34, z - 1.3), (41.4, 0.9, 4.8))
    for i in range(4):
        m.box("Stone" if i % 2 else "Trim", (0, 0, z - 8 - (3 - i) * 0.85), (38 + (3 - i) * 1.7, 0.6 * (i + 1), 13))
    deck = 2.4
    with m.at(move(0, deck, 0)):
        for x in (-16.5, -6.6, 6.6, 16.5):
            column(m, "Stone", x, z - 12, 21.6, 1.35, "Trim")
            m.box("Stone", (x, 0.02, z - 3.3), (2.2, 21.6, 0.9))
            m.box("Trim", (x, 20.4, z - 3.4), (2.8, 1.2, 1.2))
    y = deck + 21.6
    m.box("Trim", (0, y, z - 8), (38.4, 0.8, 11.6))
    m.box("Stone", (0, y + 0.8, z - 8), (37.6, 3.4, 10.8))
    m.box("Face", (0, y + 1.1, z - 13.45), (31, 2.8, 0.36))
    m.box("Trim", (0, y + 4.2, z - 8), (39.6, 0.7, 12.8))
    pk = y + 4.9
    m.prism("Stone", [(-18.6, pk), (18.6, pk), (0, pk + 6.4)], z - 12.6, z - 2, "z")
    for s in (-1, 1):
        m.hexa("Trim", [(s * 20.2, pk - 0.02, z - 14.6), (0, pk + 6.7, z - 14.6), (0, pk + 6.7, z - 2), (s * 20.2, pk - 0.02, z - 2), (s * 20.2, pk + 0.9, z - 14.6), (0, pk + 7.7, z - 14.6), (0, pk + 7.7, z - 2), (s * 20.2, pk + 0.9, z - 2)])
    m.cyl("Navy", (0, pk + 2.7, z - 12.5), (0, pk + 2.7, z - 12.95), 2.15, seg=24)
    m.tube("Brass", [(2.15 * math.cos(math.tau * k / 24), pk + 2.7 + 2.15 * math.sin(math.tau * k / 24), z - 12.95) for k in range(24)], 0.18, 6, loop=True)
    star(m, "Brass", 0, pk + 2.7, z - 12.9, 1.75, 0.3)
    with m.at(move(0, deck, z - 3)):
        # three pairs of doors under tall fanlights, windows over them
        for x in (-11.6, 0, 11.6):
            m.box("Door", (x, 0, -0.2), (6.2, 8.2, 0.5))
            for s in (-1, 1):
                m.box("WindowsLitA", (x + s * 1.5, 2.6, -0.42), (2.1, 4.8, 0.22))
                m.box("Brass", (x + s * 0.42, 3, -0.7), (0.18, 2.4, 0.3))
                m.box("Brass", (x + s * 1.5, 0.35, -0.45), (2.4, 1.0, 0.16))
                m.box("Trim", (x + s * 3.5, 0, -0.3), (0.8, 12.6, 0.9))
            m.box("Door", (x, 0, -0.5), (0.16, 8.2, 0.2))
            m.box("Trim", (x, 8.2, -0.25), (6.2, 0.45, 0.7))
            m.box("WindowsLitB", (x, 8.65, -0.15), (6.2, 3.5, 0.4))
            for k in (-1, 1):
                m.box("Sash", (x + k * 1.05, 8.65, -0.38), (0.2, 3.5, 0.24))
            m.box("Trim", (x, 12.15, -0.4), (8.8, 0.7, 1.2))
            window(m, x, 14.4, 4.6, 4.8, "WindowsLitC" if x else "Windows")
        for x in (-6.6, 6.6):
            m.box("Metal", (x, 7.2, -1.3), (0.6, 1.4, 0.7))
            m.lathe("Lamp", (x, 7.0, -2.2), [(0.2, 0), (0.62, 0.3), (0.66, 1.1), (0.2, 1.5)], 10)
            m.lathe("Metal", (x, 8.5, -2.2), [(0.75, 0), (0.6, 0.2), (0.1, 0.7)], 10)
    for s in (-1, 1):  # the steps' cheek walls, a globe on each
        m.box("StoneDark", (s * 21.4, 0, z - 9.6), (3, 3.2, 14.4))
        m.box("Trim", (s * 21.4, 3.2, z - 9.6), (3.6, 0.5, 15))
        globe_lamp(m, s * 21.4, 3.7, z - 15)
        # a brass handrail
        m.tube("Brass", [(s * 4.6, 0.1, z - 17.2), (s * 4.6, 3, z - 17), (s * 4.6, 5.2, z - 14), (s * 4.6, 2.3, z - 13.8)], 0.14, 6)
    # the roof: plant, a stair head, a skylight, dishes and the radio mast
    r = top + 1.0
    for x, zz in ((22, 12), (34, 12), (22, 2), (34, 2)):
        ac_unit(m, x, r, zz)
    m.box("Body", (52, r, 14), (12, 8, 14))
    m.box("Trim", (52, r + 8, 14), (13.2, 0.7, 15.2))
    m.box("Door", (52, r, 6.85), (4, 6.6, 0.4))
    m.box("Trim", (0, r, 6), (22, 1.6, 14))
    m.hexa("WindowsLitB", [(-10, r + 1.6, -0.2), (10, r + 1.6, -0.2), (10, r + 1.6, 12.2), (-10, r + 1.6, 12.2), (-7.4, r + 4.4, 4.6), (7.4, r + 4.4, 4.6), (7.4, r + 4.4, 7.4), (-7.4, r + 4.4, 7.4)])
    for k in range(5):
        x = -9 + k * 4.5
        t = 7.0 / 9
        m.beam("Sash", (x, r + 1.6, -0.3), (x * t, r + 4.5, 4.5), 0.26)
        m.beam("Sash", (x, r + 1.6, 12.3), (x * t, r + 4.5, 7.5), 0.26)
    m.box("Sash", (0, r + 4.4, 6), (15.2, 0.3, 3.2))
    bx, bz = -48, 14
    m.box("StoneDark", (bx, r, bz), (8, 1.2, 8))
    legs = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    levels = [(1.2, 2.8), (9, 2.2), (17, 1.7), (25, 1.2), (33, 0.75)]
    for (y0, a), (y1, b) in zip(levels, levels[1:]):
        for i, (sx, sz) in enumerate(legs):
            tx, tz = legs[(i + 1) % 4]
            key = "Navy" if y0 in (9, 25) else "Bright"
            m.beam(key, (bx + sx * a, r + y0, bz + sz * a), (bx + sx * b, r + y1, bz + sz * b), 0.4)
            m.beam(key, (bx + sx * a, r + y0, bz + sz * a), (bx + tx * b, r + y1, bz + tz * b), 0.2)
            m.beam(key, (bx + tx * a, r + y0, bz + tz * a), (bx + sx * b, r + y1, bz + sz * b), 0.2)
            m.beam(key, (bx + sx * b, r + y1, bz + sz * b), (bx + tx * b, r + y1, bz + tz * b), 0.26)
    m.cyl("Bright", (bx, r + 33, bz), (bx, r + 41, bz), 0.24, seg=8)
    for k, side in ((22, 1), (27, -1)):
        m.lathe("Bright", (bx + side * 2.6, r + k, bz), [(0.2, 0), (1.5, 0.5), (1.6, 0.9), (0.3, 0.75)], 14)
        m.beam("Metal", (bx, r + k + 0.3, bz), (bx + side * 2.6, r + k + 0.3, bz), 0.24)
    for x in (-30, -20):
        m.cyl("Metal", (x, r, 18), (x, r + 2.4, 18), 0.3, seg=8)
        with m.at(move(x, r + 3.2, 18) @ turn_x(-50)):
            m.lathe("Sash", (0, 0, 0), [(0.3, 0), (1.5, 0.45), (2.3, 1.2), (2.2, 1.2), (1.4, 0.6), (0.2, 0.2)], 18)
            m.cyl("Metal", (0, 0.2, 0), (0, 1.9, 0), 0.1, seg=6)
    return m


def roller(m, x, w, h, lit="WindowsLitA"):
    """A sectional garage door on a wall facing -Z."""
    m.box("Door", (x, 0, -0.1), (w, h, 0.5))
    n = 6
    for i in range(n):
        y = i * h / n
        if i == n - 2:
            k = max(3, int(w / 3.4))
            for j in range(k):
                m.box(lit, (x - w / 2 + (j + 0.5) * w / k, y + 0.35, -0.42), (w / k - 0.9, h / n - 0.7, 0.22))
        else:
            m.box("Navy", (x, y + 0.14, -0.4), (w - 0.6, h / n - 0.28, 0.24))
    for s in (-1, 1):
        m.box("Trim", (x + s * (w / 2 + 0.7), 0, -0.4), (1.4, h + 0.2, 1.1))
        m.lathe("Brass", (x + s * (w / 2 + 1.0), 0, -1.9), [(0.45, 0), (0.45, 2.6), (0.1, 3)], 10)
    m.box("Trim", (x, h, -0.4), (w + 2.8, 1.2, 1.1))


def garage():
    m = Model("PrecinctGarage")
    mats(m, BRICK, LIME, LIME_DARK)
    w, d, h = 120, 30, 16
    m.box("StoneDark", (0, 0, 0), (w + 1, 1.6, d + 1))
    m.box("Body", (0, 1.6, 0), (w, h - 1.6, d))
    doors = (-40, -13.4, 13.4, 40)
    for side, length, frame in faces_round(m, w, d):
        half = length / 2
        with frame:
            holes = []
            if side == "front":
                for i, x in enumerate(doors):
                    roller(m, x, 19, 11.4, "WindowsLitA" if i % 2 else "Windows")
                    holes.append((x - 11.4, 0, x + 11.4, 13))
                    m.box("Metal", (x, 13.35, -0.9), (1.6, 0.4, 1.6))
                    m.box("Lamp", (x, 13.05, -1.1), (1.2, 0.3, 1.0))
            else:
                n = 10 if length > 60 else 3
                for i in range(n):
                    x = (-n / 2 + 0.5 + i) * (length - 6) / n
                    window(m, x, 6.6, 4.6, 4.4, LIT[(i * 2 + len(side)) % 5])
                    holes.append((x - 3.4, 5, x + 3.4, 12.4))
            scatter(m, "BodyDark", -half + 3, half - 3, 2.2, 14.6, holes, 40 + len(side))
            for s in (-1, 1):
                quoins(m, "Trim", s * half, 1.7, 14.7, -s)
            m.box("Trim", (0, 14.8, -0.3), (length + 1.2, 0.8, 1.1))
    ledge(m, "Body", w, d, 15.6, 1.6, 0.0, 0.9)
    ledge(m, "Trim", w, d, 17.2, 0.5, 0.4, 1.3)
    m.box("Roof", (0, h, 0), (w - 1.8, 0.5, d - 1.8))
    for x in (-38, 8, 42):
        ac_unit(m, x, h + 0.5, 2)
    return m


# --- the penitentiary -----------------------------------------------------------------------------------


def stonework(m, x0, x1, y0, y1, holes, seed):
    scatter(m, "StoneDark", x0, x1, y0, y1, holes, seed, (3.4, 1.5), 0.1, 0.18)
    scatter(m, "BodyDark", x0, x1, y0, y1, holes, seed + 50, (3.4, 1.5), 0.05, 0.1)


def merlons(m, x0, x1, y, z, deep, wide=2.4, tall=2.2):
    n = max(2, round((x1 - x0) / (wide * 1.8)))
    if n % 2 == 0:
        n += 1
    s = (x1 - x0) / n
    for i in range(0, n, 2):
        x = x0 + (i + 0.5) * s
        m.box("Stone", (x, y, z), (s, tall, deep))
        m.box("StoneDark", (x, y + tall, z), (s + 0.4, 0.45, deep + 0.4))


def barred(m, x, y, w, h, glass):
    """A round-headed cell window: a deep stone surround and an iron grille."""
    r = w / 2
    m.prism(glass, [(x - r, y), (x + r, y)] + arc(x, y + h - r, r, 0, 180, 8), -0.12, 0.1, "z")
    path = [(x + r + 0.35, y)] + arc(x, y + h - r, r + 0.35, 0, 180, 8) + [(x - r - 0.35, y)]
    for a, b in zip(path, path[1:]):
        m.beam("Stone", (*a, -0.35), (*b, -0.35), 0.8, 0.8)
    m.box("Stone", (x, y - 0.6, -0.45), (w + 1.8, 0.6, 1.2))
    for k in (-0.5, 0, 0.5):
        m.cyl("Metal", (x + k * w * 0.55, y, -0.45), (x + k * w * 0.55, y + h - r * 0.35 - abs(k) * r * 0.5, -0.45), 0.11, seg=6)
    for t in (0.3, 0.62):
        m.box("Metal", (x, y + h * t, -0.45), (w, 0.16, 0.14))


def gatehouse():
    m = Model("Gatehouse")
    mats(m, GRANITE, rgb(196, 194, 188), GRANITE_DARK)
    z = -8
    for s in (-1, 1):
        cx = s * 23.5
        m.box("StoneDark", (cx, 0, 0), (26, 2.2, 18), taper=0.97)
        m.box("Body", (cx, 2.2, 0), (24, 24, 16))
        with m.at(move(cx, 0, 0)):
            for side, length, frame in faces_round(m, 24, 16):
                with frame:
                    half = length / 2
                    holes = []
                    for x in ((-5, 5) if length > 20 else (0,)):
                        for y in (5, 15):
                            barred(m, x, y, 2.6, 5.6, "WindowsLitA" if y == 5 else "Windows")
                            holes.append((x - 2.2, y - 1, x + 2.2, y + 6.4))
                    stonework(m, -half + 2.8, half - 2.8, 2.6, 25, holes, 3 + len(side) + s)
                    for e in (-1, 1):
                        quoins(m, "Stone", e * half, 2.4, 25.6, -e, tall=1.9)
                    m.box("Stone", (0, 12.6, -0.25), (length + 0.7, 0.7, 0.8))
                    n = int(length / 2.6)
                    for k in range(n):  # corbels under the parapet
                        m.box("StoneDark", (-half + (k + 0.5) * length / n, 25.0, -0.5), (1.1, 1.4, 1.2), taper=1.15)
            m.box("Stone", (0, 26.3, 0), (26.6, 0.9, 18.6))
            for side, length, frame in faces_round(m, 26, 18):
                with frame:
                    m.box("Body", (0, 27.2, 0.8), (length - (0 if side in ("front", "back") else 3.2), 1.4, 1.6))
                    merlons(m, -length / 2, length / 2, 28.6, 0.8, 1.6) if side in ("front", "back") else merlons(m, -length / 2 + 2.6, length / 2 - 2.6, 28.6, 0.8, 1.6)
            m.box("Roof", (0, 27.2, 0), (23, 0.3, 15))
    # the arch between them, the name over it, the gate under it
    outer = [(11.7, 26), (11.7, 12), (11, 12)] + arc(0, 7.4, 11, 25, 155, 14) + [(-11, 12), (-11.7, 12), (-11.7, 26)]
    m.prism("Body", outer, z + 1, 7, "z")
    ring = arc(0, 7.4, 11, 25, 155, 13)
    for i, (a, b) in enumerate(zip(ring, ring[1:])):  # voussoirs
        ax, ay = a[0] / 11, (a[1] - 7.4) / 11
        bx, by = b[0] / 11, (b[1] - 7.4) / 11
        r0, r1 = 10.8, 13.4 if i == 6 else 12.7
        key = "StoneDark" if i % 2 else "Stone"
        zf = z + (0.0 if i == 6 else 0.35)
        m.hexa(key, [(ax * r0, 7.4 + ay * r0, zf), (bx * r0, 7.4 + by * r0, zf), (bx * r1, 7.4 + by * r1, zf), (ax * r1, 7.4 + ay * r1, zf), (ax * r0, 7.4 + ay * r0, z + 1.4), (bx * r0, 7.4 + by * r0, z + 1.4), (bx * r1, 7.4 + by * r1, z + 1.4), (ax * r1, 7.4 + ay * r1, z + 1.4)])
    m.box("Stone", (0, 26, -0.5), (23.6, 0.9, 16.4))
    merlons(m, -11.6, 11.6, 26.9, z + 1.2, 1.6)
    m.box("Stone", (0, 20.75, z + 0.35), (45, 4.15, 1.7))
    m.box("Face", (0, 21.15, z - 0.6), (43, 3.35, 0.3))
    # the gate: two riveted steel leaves
    for s in (-1, 1):
        m.box("Metal", (s * 5.6, 0.2, 2), (10.9, 17.6, 0.9))
        for y in (0.6, 5.8, 11, 16):
            m.box("Bright", (s * 5.6, y, 1.4), (10.4, 0.9, 0.4))
            for k in range(6):
                m.cyl("Metal", (s * (1.2 + k * 1.8), y + 0.45, 1.25), (s * (1.2 + k * 1.8), y + 0.45, 1.0), 0.2, seg=6)
        for x in (0.7, 10.4):
            m.box("Bright", (s * x, 0.6, 1.4), (0.8, 16.4, 0.38))
        m.beam("Bright", (s * 1, 1.4, 1.42), (s * 10, 5.6, 1.42), 0.6, 0.3)
        m.beam("Bright", (s * 1, 11.8, 1.42), (s * 10, 15.8, 1.42), 0.6, 0.3)
        m.box("Lamp", (s * 9.6, 18.0, z + 0.3), (1.4, 1.5, 0.5))
        m.box("Metal", (s * 9.6, 19.5, z + 0.1), (2, 0.4, 1.2))
    return m


def cell_block():
    m = Model("CellBlock")
    mats(m, GRANITE, rgb(196, 194, 188), GRANITE_DARK)
    m.mat("FaceA", NAVY, "Accent")
    m.mat("FaceB", NAVY, "Accent")
    w, d, h = 150, 36, 26
    m.box("StoneDark", (0, 0, 0), (w + 1.6, 2.4, d + 1.6))
    m.box("Body", (0, 2.4, 0), (w, h - 2.4, d))
    for side, length, frame in faces_round(m, w, d):
        half = length / 2
        n = 16 if length > 100 else 3
        step = (length - 8) / n
        with frame:
            holes = []
            for i in range(n):
                x = (-n / 2 + 0.5 + i) * step
                door = side == "back" and i in (3, 4, 11, 12)
                for f in range(3):
                    y = 4 + f * 7.4
                    if door and f == 0:
                        continue
                    barred(m, x, y, 2.8, 5, LIT[(i * 3 + f * 2 + len(side)) % 5])
                    holes.append((x - 2.4, y - 1, x + 2.4, y + 5.8))
            if side == "back":  # doors to the yard
                for x in (-40, 40):
                    m.box("Metal", (x, 0.2, -0.75), (6, 8.2, 0.5))
                    m.box("WindowsLitB", (x, 5.6, -0.98), (1.8, 1.4, 0.2))
                    for y in (1.2, 4.2, 7.4):
                        m.box("Bright", (x, y, -1.05), (5.4, 0.4, 0.2))
                    for s in (-1, 1):
                        m.box("Stone", (x + s * 3.6, 0, -0.7), (1.3, 9.4, 1.5))
                    m.box("Stone", (x, 8.6, -0.7), (8.6, 1.2, 1.7))
                    m.box("FaceA" if x < 0 else "FaceB", (x, 10, -0.85), (14, 2.2, 0.36))
                    holes.append((x - 7.6, 0, x + 7.6, 12.6))
            stonework(m, -half + 3, half - 3, 3, h - 2.4, holes, 11 + len(side))
            for s in (-1, 1):
                quoins(m, "Stone", s * half, 2.6, h - 1.6, -s, tall=1.9)
            for i in range(1, n):  # stepped buttresses between every other pair
                if i % 2:
                    continue
                x = (-n / 2 + i) * step
                if side == "back" and abs(abs(x) - 40) < 8:
                    continue
                m.box("Stone", (x, 0, -0.9), (2, 13, 2.2))
                m.hexa("StoneDark", [(x - 1.2, 13, -2.2), (x + 1.2, 13, -2.2), (x + 1.2, 13, 0), (x - 1.2, 13, 0), (x - 1.2, 13.4, -2.2), (x + 1.2, 13.4, -2.2), (x + 1.2, 15.4, -0.8), (x - 1.2, 15.4, -0.8)])
                m.box("Stone", (x, 14, -0.45), (1.5, h - 15.8, 0.9))
            m.box("Stone", (0, h - 1.7, -0.35), (length + 1.2, 0.7, 1.2))
            m.box("StoneDark", (0, h - 1.0, -0.5), (length + 2, 0.6, 1.6))
    # a hipped slate roof in courses, with three louvred lanterns along the ridge
    y0, rise, over, n = h - 0.4, 8.4, 2.2, 7
    for i in range(n):
        a, b = i / n, (i + 1) / n
        run = d / 2 + over
        x0, x1 = w / 2 + over - a * run * 0.96, w / 2 + over - b * run * 0.96
        z0, z1 = run * (1 - a * 0.96), run * (1 - b * 0.96)
        lift = 0.34
        m.hexa("Roof", [(-x0, y0 + a * rise + lift, -z0), (x0, y0 + a * rise + lift, -z0), (x0, y0 + a * rise + lift, z0), (-x0, y0 + a * rise + lift, z0), (-x1, y0 + b * rise + lift, -z1), (x1, y0 + b * rise + lift, -z1), (x1, y0 + b * rise + lift, z1), (-x1, y0 + b * rise + lift, z1)])
        m.box("Roof", (0, y0 + a * rise, 0), (2 * x0, lift, 2 * z0))
    m.box("Metal", (0, y0 + rise + 0.2, 0), (w - d + 2, 0.5, 1.4))
    for x in (-40, 0, 40):
        yy = y0 + rise - 1.4
        m.box("Stone", (x, yy, 0), (8, 5, 8))
        for s in (-1, 1):
            for k in range(4):
                m.box("Metal", (x, yy + 2.2 + k * 0.62, s * 4.06), (5.4, 0.4, 0.3))
                m.box("Metal", (x + s * 4.06, yy + 2.2 + k * 0.62, 0), (0.3, 0.4, 5.4))
        m.box("StoneDark", (x, yy + 5, 0), (9.4, 0.6, 9.4))
        m.box("Roof", (x, yy + 5.6, 0), (9, 3.6, 9), taper=0.08)
        m.lathe("Metal", (x, yy + 9.1, 0), [(0.35, 0), (0.12, 0.6), (0.4, 1.1), (0.05, 1.6)], 8)
    return m


def octagon(r, y, x=0.0, z=0.0):
    return [(x + r * math.cos(math.tau * (i + 0.5) / 8), y, z + r * math.sin(math.tau * (i + 0.5) / 8)) for i in range(8)]


def guard_tower():
    m = Model("GuardTower")
    mats(m, GRANITE, rgb(196, 194, 188), GRANITE_DARK, NAVY)
    m.box("StoneDark", (0, 0, 0), (12.4, 3, 12.4), taper=0.94)
    m.box("Body", (0, 3, 0), (11, 28, 11), taper=0.9)
    for side, length, frame in faces_round(m, 10.6, 10.6):
        with frame:
            for y, half in ((4, 5.2), (10, 5.1), (16, 5.0), (22, 4.8)):
                with m.at(move(0, 0, 0)):
                    for s in (-1, 1):
                        quoins(m, "Stone", s * half, y, y + 5.8, -s, 0.0 + (y - 3) * 0.018, 1.9)
            for y in (9, 19):
                barred(m, 0, y, 1.9, 5, "WindowsLitB" if y == 19 else "Windows")
            m.box("Stone", (0, 15.6, -0.15), (length + 0.5, 0.8, 0.9))
            if side == "back":
                m.box("Metal", (0, 0.2, -0.75), (3.6, 7, 0.5))
                m.box("Stone", (0, 7.2, -0.8), (5.4, 0.8, 1.2))
            for k in (-1, 0, 1):  # corbels up to the deck
                m.prism("Stone", [(0.6, 27.6), (0.4, 31.2), (-3.2, 31.2), (-3.2, 30.4)], k * 3.6 - 0.6, k * 3.6 + 0.6, "x")
    m.box("Stone", (0, 31, 0), (16.4, 0.9, 16.4))
    m.box("StoneDark", (0, 31.9, 0), (17.2, 0.5, 17.2))
    for side, length, frame in faces_round(m, 16, 16):
        with frame:
            for k in range(9):
                x = -7.7 + k * 1.925
                m.box("Metal", (x, 32.4, 0.3), (0.22 if k % 4 else 0.5, 3.4, 0.22 if k % 4 else 0.5))
            m.box("Metal", (0, 35.6, 0.3), (15.9, 0.35, 0.5))
            m.box("Metal", (0, 34.0, 0.3), (15.4, 0.18, 0.18))
    # the cab: eight-sided, glazed all round
    base, sill, head = octagon(5.6, 32.4), octagon(5.6, 34.9), octagon(5.9, 39.4)
    m.loft("Navy", [base, sill])
    m.loft("Stone", [octagon(5.95, 34.9), octagon(5.95, 35.3)])
    m.loft("WindowsShop" if "WindowsShop" in m.batches else "WindowsLitA", [octagon(5.35, 35.3), octagon(5.6, 39.4)])
    for a, b in zip(octagon(5.6, 35.3), octagon(5.9, 39.4)):
        m.beam("Sash", a, b, 0.5)
    ring = octagon(5.62, 37.6)
    for a, b in zip(ring, ring[1:] + ring[:1]):
        m.beam("Sash", a, b, 0.24)
    m.loft("Stone", [octagon(6.6, 39.4), octagon(6.8, 40.2)])
    m.loft("Roof", [octagon(8.2, 40.0), octagon(8.0, 40.7), octagon(4.6, 42.9), octagon(1.0, 45.4)])
    for a, b in zip(octagon(8.15, 40.65), octagon(0.95, 45.45)):
        mid = [(p + q) / 2 for p, q in zip(a, b)]
        m.beam("Metal", a, (mid[0] * 1.02, 42.95, mid[2] * 1.02), 0.34)
        m.beam("Metal", (mid[0] * 1.02, 42.95, mid[2] * 1.02), b, 0.34)
    m.lathe("Metal", (0, 45.3, 0), [(1.1, 0), (0.7, 0.5), (0.2, 0.9), (0.16, 4.6), (0.05, 5.2)], 8)
    return m


def jail_wall():
    """30 studs of the outer wall: battered foot, panels between buttresses, a coping and coiled wire."""
    m = Model("JailWall")
    mats(m, GRANITE, rgb(196, 194, 188), GRANITE_DARK)
    h, t = 22, 3
    m.box("Body", (0, 0, 0), (30, h, t))
    for s in (-1, 1):
        with m.at(turn_y(0 if s < 0 else 180)):
            with m.at(move(0, 0, -t / 2)):
                m.hexa("StoneDark", [(-15, 0, -1), (15, 0, -1), (15, 0, 0.2), (-15, 0, 0.2), (-15, 2.6, -0.35), (15, 2.6, -0.35), (15, 2.6, 0.2), (-15, 2.6, 0.2)])
                m.box("Stone", (0, 17.6, -0.12), (30, 0.7, 0.5))
                stonework(m, -12.6, 12.6, 3.2, 17.4, [], 5 if s < 0 else 9)
                if s < 0:
                    m.box("Stone", (0, 0, -0.9), (2.8, 18.4, 2.0))
                    m.hexa("StoneDark", [(-1.7, 18.4, -2.1), (1.7, 18.4, -2.1), (1.7, 18.4, 0.1), (-1.7, 18.4, 0.1), (-1.7, 18.8, -2.1), (1.7, 18.8, -2.1), (1.7, 20.8, -0.3), (-1.7, 20.8, -0.3)])
    m.box("Stone", (0, h, 0), (30, 0.6, t + 1.2))
    m.box("StoneDark", (0, h + 0.6, 0), (30, 0.4, t + 0.4))
    top = h + 1.0
    for x in (-10, 0, 10):
        m.beam("Metal", (x, top, 0), (x, top + 2.6, 0), 0.26)
    loops, seg = 13, 9
    r = 1.0
    path = [(-15 + 30 * k / (loops * seg), top + 1.15 + r * math.sin(math.tau * k / seg), r * math.cos(math.tau * k / seg)) for k in range(loops * seg + 1)]
    m.tube("Bright", path, 0.09, 4)
    for y in (0.7, 1.9):
        m.beam("Bright", (-15, top + y, 0), (15, top + y, 0), 0.1)
    return m


def guard_booth():
    """The booth at the barrier: 7 x 7, glazed, with the arm up."""
    m = Model("GuardBooth")
    mats(m, rgb(236, 236, 232), rgb(196, 194, 188), GRANITE_DARK, NAVY)
    m.mat("Red", rgb(214, 62, 52), "Accent")
    m.box("StoneDark", (0, 0, 0), (9, 0.6, 9))
    m.box("Body", (0, 0.6, 0), (7, 3.4, 7))
    m.box("Navy", (0, 1.6, 0), (7.24, 0.9, 7.24))
    m.box("Stone", (0, 4, 0), (7.6, 0.4, 7.6))
    m.box("WindowsLitA", (0, 4.4, 0), (6.6, 3.8, 6.6))
    for side, length, frame in faces_round(m, 6.8, 6.8):
        with frame:
            for x in (-3.3, 0, 3.3):
                m.box("Sash", (x, 4.4, 0), (0.4, 3.8, 0.4))
            if side == "right":
                m.box("Door", (-1.6, 0.6, -0.25), (2.8, 7, 0.4))
                m.box("WindowsLitB", (-1.6, 4.4, -0.45), (1.8, 2.6, 0.2))
    m.box("Sash", (0, 8.2, 0), (7.6, 0.6, 7.6))
    m.box("Roof", (0, 8.8, 0), (9.6, 0.5, 9.6))
    m.box("Roof", (0, 9.3, 0), (9, 1.8, 9), taper=0.2)
    m.lathe("Lamp", (0, 11, 0), [(0.7, 0), (0.8, 0.5), (0.3, 1.0)], 10)
    # the barrier: a striped arm raised beside it
    m.box("Metal", (-6.6, 0, 0), (1.8, 3.8, 1.8))
    m.box("Navy", (-6.6, 3.8, 0), (2.1, 0.5, 2.1))
    a, b = (-6.6, 3.3, -1.15), (-12.5, 25.0, -1.15)
    for i in range(8):
        p = [a[k] + (b[k] - a[k]) * i / 8 for k in range(3)]
        q = [a[k] + (b[k] - a[k]) * (i + 1) / 8 for k in range(3)]
        m.beam("Red" if i % 2 else "Body", p, q, 0.6)
    m.box("Metal", (-5.9, 1.6, -1.15), (1.6, 1.6, 0.9))
    return m


def prop(name, **colors):
    m = Model(name)
    m.mat("Metal", STEEL, "Metal")
    m.mat("Bright", BRIGHT, "Metal")
    m.mat("Stone", rgb(178, 174, 166), "Concrete")
    m.mat("StoneDark", rgb(134, 130, 124), "Concrete")
    for key, color in colors.items():
        m.mat(key, color, "Accent")
    return m


def hoop():
    """A yard hoop: the rim's middle is 4.9 in front of the pole, 10.5 up and 1.5 round (YardService)."""
    m = prop("YardHoop", Board=rgb(240, 242, 246), Paint=rgb(226, 88, 44), Pad=NAVY, Net=rgb(236, 236, 230))
    m.box("StoneDark", (0, 0, 0), (3, 0.35, 3))
    m.lathe("Metal", (0, 0.35, 0), [(0.6, 0), (0.42, 0.4), (0.4, 8.6)], 12)
    m.lathe("Pad", (0, 0.8, 0), [(0.85, 0), (0.95, 0.15), (0.95, 5.6), (0.85, 5.75)], 12)
    m.tube("Metal", [(0, 8.6, 0), (0, 10.2, -0.3), (0, 11.4, -1.4), (0, 11.6, -2.7)], 0.38, 10)
    m.beam("Metal", (0, 8.2, -0.2), (0, 10.2, -2.7), 0.36)
    for s in (-1, 1):
        m.beam("Metal", (0, 11.4, -1.5), (s * 2.4, 12.6, -2.75), 0.22)
    # the board: rounded at its shoulders, a painted square over the rim
    plan = [(-3.6, 9.7), (3.6, 9.7), (3.6, 13.0)] + arc(2.6, 13.0, 1, 0, 90, 4)[1:] + arc(-2.6, 13.0, 1, 90, 180, 4) + [(-3.6, 13.0)]
    m.prism("Board", plan[:-1], -3.1, -2.8, "z")
    for x0, y0, x1, y1 in ((-3.6, 9.7, 3.6, 9.7), (-1.2, 11, 1.2, 11), (-1.2, 12.7, 1.2, 12.7)):
        m.box("Paint", ((x0 + x1) / 2, y0, -3.14), (x1 - x0, 0.26, 0.14))
    for x in (-1.2, 1.2):
        m.box("Paint", (x, 11, -3.14), (0.26, 1.9, 0.14))
    for x in (-3.5, 3.5):
        m.box("Paint", (x, 9.96, -3.14), (0.24, 3.0, 0.14))
    r, cz, y = 1.5, -4.9, 10.5
    m.box("Paint", (0, y - 0.35, -3.25), (1.2, 0.7, 0.3))
    m.tube("Paint", [(r * math.cos(math.tau * k / 20), y, cz + r * math.sin(math.tau * k / 20)) for k in range(20)], 0.12, 8, loop=True)
    # the net: crossing cords, narrowing
    n = 10
    rows = [(1.46, y - 0.05), (1.22, y - 0.7), (1.0, y - 1.35), (0.9, y - 2.0)]

    def at(row, i):
        q, h = rows[row]
        a = math.tau * (i + row * 0.5) / n
        return (q * math.cos(a), h, cz + q * math.sin(a))

    for row in range(3):
        for i in range(n):
            m.beam("Net", at(row, i), at(row + 1, i), 0.07)
            m.beam("Net", at(row, i), at(row + 1, i - 1), 0.07)
    return m


def scoreboard():
    m = prop("YardScoreboard", Navy=NAVY, Face=rgb(22, 26, 36), Paint=rgb(240, 180, 40))
    for s in (-1, 1):
        m.box("StoneDark", (s * 6, 0, 0), (2.2, 0.8, 2.2))
        m.box("Metal", (s * 6, 0.8, 0), (0.8, 13.2, 0.8))
    m.beam("Metal", (-6, 5.4, 0), (6, 5.4, 0), 0.4)
    m.box("Navy", (0, 6.6, 0), (15, 7, 1.4))
    m.box("Paint", (0, 13.6, 0), (15.6, 0.5, 2.0))
    m.box("Paint", (0, 6.2, 0), (15.6, 0.4, 2.0))
    m.box("Face", (0, 7.2, -0.75), (13.8, 5.8, 0.2))
    for s in (-1, 1):
        m.lathe("Bright", (s * 6, 14.1, 0), [(0.2, 0), (0.9, 0.6), (1.0, 1.1), (0.4, 0.9)], 10)
    return m


def plates(m, x, y, z, side):
    for i, (r, key) in enumerate(((1.15, "Black"), (1.15, "Paint"), (0.8, "Black"))):
        a = x + side * (i * 0.34)
        m.cyl(key, (a, y, z), (a + side * 0.28, y, z), r, seg=18)
    m.cyl("Bright", (x + side * 1.0, y, z), (x + side * 1.35, y, z), 0.3, seg=10)


def weight_bench():
    """A padded bench under a racked barbell; you lie along z with your head at +z."""
    m = prop("YardBench", Pad=rgb(176, 54, 50), Black=rgb(38, 38, 44), Paint=rgb(60, 104, 178))
    for zz in (-2.8, 2.4):
        m.box("Metal", (0, 0, zz), (2.6, 0.3, 0.5))
        m.box("Metal", (0, 0.3, zz), (0.5, 1.4, 0.5))
    m.box("Metal", (0, 1.4, 0), (0.6, 0.3, 6))
    m.box("Pad", (0, 1.7, 0), (2.0, 0.5, 7))
    for s in (-1, 1):
        m.box("Metal", (s * 2.2, 0, 2.6), (0.5, 5.0, 0.5))
        m.box("Metal", (s * 2.2, 0, 2.6), (0.5, 0.3, 3))
        m.box("Metal", (s * 2.2, 4.6, 2.2), (0.42, 0.3, 0.9))
        m.box("Metal", (s * 2.2, 4.8, 1.85), (0.42, 0.5, 0.24))
    m.box("Metal", (0, 1.5, 2.6), (4.4, 0.35, 0.35))
    # a tree of spare plates beside it
    m.box("Metal", (-5, 0, 2.6), (2, 0.3, 2))
    m.box("Metal", (-5, 0.3, 2.6), (0.4, 3.6, 0.4))
    for y, key, r in ((1.4, "Black", 1.1), (3.2, "Paint", 0.85)):
        for s in (-1, 1):
            m.cyl(key, (-5, y, 2.6 + s * 0.3), (-5, y, 2.6 + s * 0.85), r, seg=16)
    return m


def barbell():
    """The bench's bar, about its own middle (YardService lifts it)."""
    m = prop("YardBarbell", Black=rgb(38, 38, 44), Paint=rgb(60, 104, 178))
    m.cyl("Bright", (-3.2, 0, 0), (3.2, 0, 0), 0.13, seg=8)
    for s in (-1, 1):
        plates(m, s * 3.1, 0, 0, s)
    return m


def pull_bars():
    m = prop("YardBars", Paint=rgb(240, 180, 40))
    for i, h in enumerate((8.2, 9.0, 8.2)):
        x = (i - 1) * 6
        m.cyl("Bright", (x - 3, h, 0), (x + 3, h, 0), 0.16, seg=8)
    for x, h in ((-9, 8.8), (-3, 9.6), (3, 9.6), (9, 8.8)):
        m.lathe("StoneDark", (x, 0, 0), [(0.9, 0), (0.8, 0.4)], 12)
        m.lathe("Metal", (x, 0.4, 0), [(0.32, 0), (0.32, h - 0.6), (0.1, h - 0.4)], 10)
        m.lathe("Paint", (x, h - 1.4, 0), [(0.38, 0), (0.38, 0.5)], 10)
    return m


def bag_stand():
    """The heavy bag's gallows: the bag hangs from 11 up, 3.4 in front of the post."""
    m = prop("YardBagStand")
    m.box("StoneDark", (0, 0, 0), (4, 0.6, 4))
    m.box("Metal", (0, 0.6, 0), (0.8, 10.4, 0.8))
    m.box("Metal", (0, 11, -1.7), (0.7, 0.7, 4.4))
    m.beam("Metal", (0, 8.4, -0.2), (0, 11.1, -2.6), 0.4)
    return m


def heavy_bag():
    """The bag itself, hanging from its origin (YardService swings it)."""
    m = prop("YardBag", Bag=rgb(170, 58, 50), Black=rgb(38, 38, 44))
    for s in (-1, 1):
        m.beam("Bright", (0, 0, 0), (s * 0.7, -2.4, 0), 0.12)
        m.beam("Bright", (0, 0, 0), (0, -2.4, s * 0.7), 0.12)
    m.lathe("Bag", (0, -8.4, 0), [(0.8, 0), (1.15, 0.25), (1.2, 3), (1.15, 5.7), (0.8, 6)], 16)
    for y in (-7.4, -3.8):
        m.lathe("Black", (0, y, 0), [(1.19, 0), (1.26, 0.06), (1.26, 0.4), (1.19, 0.46)], 16)
    return m


def basketball():
    """0.8 round, about its middle, with its seams."""
    m = prop("YardBall", Ball=rgb(226, 118, 52), Seam=rgb(60, 40, 34))
    r, n = 0.8, 12
    m.lathe("Ball", (0, 0, 0), [(r * math.sin(math.pi * k / n), -r * math.cos(math.pi * k / n)) for k in range(n + 1)], 20)

    def ring(point):
        m.tube("Seam", [tuple(c * 1.004 for c in point(math.tau * k / 24)) for k in range(24)], 0.03, 5, loop=True)

    ring(lambda a: (r * math.cos(a), 0, r * math.sin(a)))
    ring(lambda a: (r * math.cos(a), r * math.sin(a), 0))
    for s in (-1, 1):
        x = 0.5 * r
        ring(lambda a: (0 + r * 0.866 * math.cos(a), r * 0.866 * math.sin(a), s * x))
    return m


def yard_table():
    """A concrete table and its two benches, a checkerboard set in the top."""
    m = prop("YardTable", Dark=rgb(70, 74, 86), Light=rgb(232, 228, 216))
    m.box("StoneDark", (0, 0, 0), (3, 2.2, 1.8), taper=0.75)
    m.box("Stone", (0, 2.2, 0), (8.4, 0.5, 4))
    for s in (-1, 1):
        m.box("Stone", (0, 1.35, s * 3.7), (8.4, 0.4, 1.7))
        for x in (-2.8, 2.8):
            m.box("StoneDark", (x, 0, s * 3.7), (0.9, 1.35, 1.2), taper=0.85)
    q = 0.36
    m.box("Light", (0, 2.7, 0), (8 * q + 0.3, 0.05, 8 * q + 0.3))
    for i in range(8):
        for j in range(8):
            if (i + j) % 2:
                m.box("Dark", ((i - 3.5) * q, 2.75, (j - 3.5) * q), (q, 0.035, q))
    return m


def guard_post():
    """The post in the middle of the yard: 10 square, glazed, up four steps' worth of plinth."""
    m = Model("GuardPost")
    mats(m, GRANITE, rgb(196, 194, 188), GRANITE_DARK, NAVY)
    m.box("StoneDark", (0, 0, 0), (11.6, 0.8, 11.6))
    m.box("Body", (0, 0.8, 0), (10, 3, 10))
    m.box("Stone", (0, 3.8, 0), (10.8, 0.5, 10.8))
    m.box("WindowsLitA", (0, 4.3, 0), (9.4, 4.2, 9.4))
    for side, length, frame in faces_round(m, 9.6, 9.6):
        with frame:
            for x in (-4.6, -1.55, 1.55, 4.6):
                m.box("Sash", (x, 4.3, 0), (0.42, 4.2, 0.42))
            stonework(m, -4.6, 4.6, 0.9, 3.8, [], 60 + len(side))
            if side == "back":
                m.box("Metal", (0, 0.8, -0.4), (3.4, 7.2, 0.5))
                m.box("WindowsLitB", (0, 5, -0.7), (1.8, 2, 0.2))
    m.box("Stone", (0, 8.5, 0), (10.8, 0.6, 10.8))
    m.box("Roof", (0, 9.1, 0), (13, 0.5, 13))
    m.box("Roof", (0, 9.6, 0), (12.2, 2.6, 12.2), taper=0.3)
    m.lathe("Metal", (0, 12.2, 0), [(1.4, 0), (0.4, 0.5), (0.16, 1), (0.14, 4), (0.04, 4.4)], 8)
    return m


def monument():
    """The precinct's sign by the road: a stone slab on a planted bed, 34 long."""
    m = Model("PrecinctSign")
    mats(m, BRICK, LIME, LIME_DARK)
    m.mat("Leaves", rgb(84, 142, 80), "Foliage" if "Foliage" in kit.style.SURFACES else "Wall")
    m.box("StoneDark", (0, 0, 0), (38, 1.3, 8))
    m.box("Trim", (0, 1.3, 0), (38.6, 0.4, 8.6))
    m.box("Body", (0, 1.7, 0.6), (30, 5.6, 2))
    for s in (-1, 1):
        m.box("Trim", (s * 16, 1.7, 0.6), (3.4, 7, 3.2))
        m.box("StoneDark", (s * 16, 8.7, 0.6), (4, 0.5, 3.8))
        m.lathe("Lamp", (s * 16, 9.2, 0.6), [(0.5, 0), (0.95, 0.4), (1.0, 1.0), (0.1, 1.9)], 12)
    m.box("Trim", (0, 7.3, 0.6), (28.6, 0.6, 2.6))
    m.box("Face", (0, 2.5, -0.6), (27, 4, 0.36))
    rng = random.Random(4)
    for i in range(15):
        m.lathe("Leaves", (-16.8 + i * 2.4, 1.6, -2.5 + rng.uniform(-0.3, 0.3)), [(0.4, 0), (1.15, 0.5), (0.9, 1.3), (0.1, 1.7)], 8)
    return m


BUILDINGS = (precinct, garage, gatehouse, cell_block, guard_tower, jail_wall, guard_booth, guard_post, monument)
PROPS = (hoop, scoreboard, weight_bench, barbell, pull_bars, bag_stand, heavy_bag, basketball, yard_table)


def main():
    kit.style.reset_scene()
    roots = [make().finish() for make in BUILDINGS + PROPS]
    for r in roots:
        separate(r)
    if "preview" in sys.argv:
        out = sys.argv[sys.argv.index("preview") + 1]
        only = sys.argv[sys.argv.index("preview") + 2 :]
        big = len(BUILDINGS)
        for i, r in enumerate(roots):
            place(r, i * 300 if i < big else (i - big) * 14, 6 if r.name in ("YardBag", "YardBarbell", "YardBall") else 0, 0 if i < big else 900)
        shots = {
            "precinct": ((-80, 34, -130), (0, 16, -10), 30),
            "precinct_door": ((22, 9, -84), (0, 14, -34), 30),
            "garage": ((300 - 60, 22, -80), (300, 7, 0), 30),
            "gatehouse": ((600 - 34, 16, -62), (600, 14, 0), 28),
            "cells": ((900 - 90, 40, -100), (900, 13, 0), 30),
            "tower": ((1200 - 34, 22, -52), (1200, 25, 0), 28),
            "wall": ((1500 - 16, 14, -34), (1500, 12, 0), 28),
            "booth": ((1800 - 18, 9, -26), (1803, 8, 0), 28),
            "post": ((2100 - 16, 9, -26), (2100, 6, 0), 28),
            "sign": ((2400 - 16, 9, -40), (2400, 4, 0), 28),
            "props": ((55, 16, 846), (55, 5, 900), 24),
        }
        for name, (a, b, lens) in shots.items():
            if not only or name in only:
                kit.shoot(out, name, a, b, lens, (1200, 760))
        kit.reset(roots)
    kit.bundle(roots, "Ironhold")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(kit.style.ART_DIR, "ironhold.blend"))


if __name__ == "__main__":
    main()
