"""Timber Cove: the lodges and cabins of the village in the north woods, what stands around them, and
the wild plants and trees of its forest (see kit.py for the axes and rules).

The Grand Lodge and the general store are shells around walk-in halls made of plain Parts
(TimberCove.luau `hall`), like Joule Junction's: they start at the hall's walls and leave the
doorway open. Everything else is solid.

    blender --background --python art/blender/timber.py                  # export art/export/bundles/Timber*.*
    blender --background --python art/blender/timber.py -- preview <dir> # and render them
"""

import importlib
import math
import os
import random
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402
import joule  # noqa: E402

importlib.reload(kit)
importlib.reload(joule)
from joule import LAMP, faces_round, shopfront  # noqa: E402
from kit import DARK, GLASS, TRUNK, Model, mix, move, place, rgb, turn_x, turn_y, turn_z  # noqa: E402

HONEY = rgb(186, 130, 84)
CEDAR = rgb(160, 100, 66)
UMBER = rgb(126, 84, 58)
ENDS = rgb(222, 182, 132)
BEAM = rgb(92, 62, 46)
PLANK = rgb(170, 126, 88)
STONE = rgb(158, 152, 146)
STONE_DARK = rgb(128, 124, 122)
PINE_ROOF = rgb(62, 104, 88)
SLATE_ROOF = rgb(84, 96, 112)
RUST_ROOF = rgb(158, 78, 58)
MOSS_ROOF = rgb(96, 118, 72)
CREAM = rgb(240, 230, 208)
PINE = rgb(62, 120, 84)
PINE_SHADE = rgb(44, 94, 72)
FERN = rgb(96, 158, 78)


def mats(m, logs, roof, door=rgb(52, 110, 112)):
    m.mat("Body", logs, "Wall", angle=50)
    m.mat("LogEnds", ENDS, "Wall")
    m.mat("Trim", BEAM, "Frame")
    m.mat("Plank", PLANK, "Wall")
    m.mat("Roof", roof, "Roof")
    m.mat("Stone", STONE, "Concrete")
    m.mat("StoneDark", STONE_DARK, "Concrete")
    m.mat("Sash", CREAM, "Frame")
    m.mat("Door", door, "Accent")
    m.mat("Windows", GLASS, "Glass")
    m.mat("WindowsLitA", GLASS, "Glass")
    m.mat("WindowsLitB", GLASS, "Glass")
    m.mat("Lamp", LAMP, "Headlight")


R = 0.8  # a wall log's radius


def logs(m, spans, y0, y1, offset=0.0, reach=1.5, r=R):
    """A wall of stacked logs facing -Z at z 0: spans = [(x0, x1, notch left, notch right)]. A
    notched end runs on past the corner and shows its cut face."""
    n = max(1, round((y1 - y0) / (r * 1.86)))
    step = (y1 - y0) / n
    for a, b, left, right in spans:
        for i in range(n):
            y = y0 + (i + 0.5) * step + offset
            if y + r * 0.5 > y1 + 0.6:
                continue
            k = reach * (1 + 0.18 * ((i * 7) % 3 - 1))
            x0, x1 = a - (k if left else 0), b + (k if right else 0)
            m.cyl("Body", (x0, y, 0), (x1, y, 0), r, seg=8)
            for on, x, s in ((left, x0, -1), (right, x1, 1)):
                if on:
                    m.cyl("LogEnds", (x, y, 0), (x + s * 0.06, y, 0), r * 0.78, seg=8)


def log_walls(m, w, d, y0, y1, core=True, skip=()):
    """Four log walls on a w x d plan with notched corners, around a solid core."""
    if core:
        m.box("Body", (0, y0, 0), (w, y1 - y0, d))
    for side, length, frame in faces_round(m, w, d):
        if side in skip:
            continue
        with frame:
            logs(m, [(-length / 2, length / 2, True, True)], y0, y1, 0 if side in ("front", "back") else R * 0.9)


def cobble(m, key, x0, x1, y0, y1, out):
    """One stone on a wall facing -Z, its edges cut back so it reads as rounded."""
    c = 0.17
    m.hexa(key, [(x0, y0, 0.05), (x1, y0, 0.05), (x1, y1, 0.05), (x0, y1, 0.05), (x0 + c, y0 + c, -out), (x1 - c, y0 + c, -out), (x1 - c, y1 - c, -out), (x0 + c, y1 - c, -out)])


def stones(m, w, d, y0, y1, seed=1, size=2.6):
    """A fieldstone block: a plain core with stones standing proud of it."""
    rng = random.Random(seed)
    m.box("Stone", (0, y0, 0), (w, y1 - y0, d))
    for _, length, frame in faces_round(m, w, d):
        with frame:
            y = y0 + 0.2
            while y < y1 - 0.8:
                h = min(rng.uniform(0.9, 1.5) * size / 2.6, y1 - y - 0.1)
                x = -length / 2 + rng.uniform(0.1, 0.8)
                while x < length / 2 - 0.7:
                    run = min(rng.uniform(1.2, 2.4) * size / 2.6, length / 2 - x - 0.1)
                    if run > 0.6 and rng.random() < 0.72:
                        cobble(m, "StoneDark" if rng.random() < 0.4 else "Stone", x + 0.07, x + run - 0.07, y, y + h - 0.14, rng.uniform(0.25, 0.5))
                    x += run
                y += h


def chimney(m, x, z, w, d, top, seed=1, base=1.35, shoulder=10):
    """A fieldstone chimney with a wider foot, a cap and two pots."""
    with m.at(move(x, 0, z)):
        stones(m, w * base, d * base, 0, shoulder, seed)
        stones(m, w, d, shoulder, top, seed + 1)
        m.box("StoneDark", (0, top, 0), (w + 1.2, 0.8, d + 1.2))
        for s in (-1, 1):
            m.cyl("Door", (s * w * 0.22, top + 0.8, 0), (s * w * 0.22, top + 2.4, 0), 0.6, 0.5, 10)


def roof(m, w, d, y, rise, over=2.6, courses=7, along="x", gable="Plank", battens=True, fill=True, ends=(True, True)):
    """A shingled gable roof on a w x d plan whose walls stop at y: the ridge runs along x or z. Its
    gables are solid, with board and batten on their faces."""
    if along == "z":
        with m.at(turn_y(90)):
            roof(m, d, w, y, rise, over, courses, "x", gable, battens, fill, ends)
        return
    half, top = d / 2, y + rise + 0.5
    run, fall = half + over, rise * (half + over) / half
    slope = math.hypot(run, fall)
    ny, nz = run / slope, fall / slope
    long = w / 2 + over * 0.8
    if fill:
        m.prism(gable, [(-half, y), (half, y), (0, y + rise)], -w / 2, w / 2, "x")

    def at(x, s, t, out):
        return (x, top - t * fall + ny * out, s * (t * run + nz * out))

    for s in (-1, 1):
        m.hexa("Trim", [at(-long, s, 0, -0.5), at(long, s, 0, -0.5), at(long, s, 1, -0.5), at(-long, s, 1, -0.5),
                        at(-long, s, 0, 0.05), at(long, s, 0, 0.05), at(long, s, 1, 0.05), at(-long, s, 1, 0.05)])
        e = long + 0.35
        for k in range(courses):
            t0, t1 = max(0, k / courses - 0.01), min(1.015, (k + 1) / courses + 0.015)
            m.hexa("Roof", [at(-e, s, t0, 0), at(e, s, t0, 0), at(e, s, t1, 0), at(-e, s, t1, 0),
                            at(-e, s, t0, 0.3), at(e, s, t0, 0.3), at(e, s, t1, 0.72), at(-e, s, t1, 0.72)])
        for end in (-1, 1):  # bargeboards
            x = end * (long + 0.1)
            m.beam("Trim", at(x, s, -0.01, -0.5), at(x, s, 1.02, -0.5), 0.6, 1.5)
        n = int(long * 2 // 5)  # rafter tails
        for i in range(n + 1):
            x = (i / n - 0.5) * (long * 2 - 2)
            m.beam("Trim", at(x, s, half / run, -0.8), at(x, s, 1, -0.8), 0.5, 0.6)
    m.box("Roof", (0, top + 0.1, 0), (long * 2 + 1.2, 0.7, 1.5))
    for end in (-1, 1):
        if fill and battens and ends[0 if end < 0 else 1]:
            for i in range(int(d // 2.6) + 1):
                z = -half + 1.3 + i * 2.6
                tall = rise * (1 - abs(z) / half) - 0.6
                if tall > 0.6:
                    m.box("Trim", (end * (w / 2 + 0.1), y, z), (0.3, tall, 0.35))
            m.box("Trim", (end * (w / 2 + 0.15), y - 0.4, 0), (0.6, 0.9, d + 1))


def window(m, x, y, w, h, glass="Windows", bars=1, shutters=None, box=False, z=0.0, cross=True):
    """A window cased out past the logs of a wall facing -Z, maybe with shutters and a flower box."""
    z0 = z - 0.55
    m.box(glass, (x, y, z0), (w, h, 1.1))
    for s in (-1, 1):
        m.box("Trim", (x + s * (w / 2 + 0.3), y - 0.5, z0 - 0.1), (0.7, h + 1, 1.5))
    m.box("Trim", (x, y + h, z0 - 0.1), (w + 2, 0.8, 1.6))
    m.box("Trim", (x, y - 0.6, z0 - 0.25), (w + 2, 0.6, 1.9))
    for i in range(bars):
        m.box("Sash", (x - w / 2 + (i + 1) * w / (bars + 1), y, z0 - 0.55), (0.25, h, 0.2))
    if cross:
        m.box("Sash", (x, y + h * 0.55, z0 - 0.55), (w, 0.25, 0.2))
    if shutters:
        for s in (-1, 1):
            sx = x + s * (w / 2 + 1.75)
            m.box(shutters, (sx, y - 0.4, z0 - 0.15), (2.1, h + 0.8, 1.2))
            for k in (0.12, 0.72):
                m.box("Trim", (sx, y + h * k, z0 - 0.85), (2.1, 0.4, 0.2))
    if box:
        m.box("Plank", (x, y - 1.9, z0 - 0.9), (w + 0.6, 1.2, 1.5))
        rng = random.Random(int(x * 10 + y))
        for i in range(int(w * 1.6)):
            fx = x - w / 2 + 0.4 + i / 1.6
            m.lathe("Leaves", (fx, y - 0.9, z0 - 0.9 + rng.uniform(-0.3, 0.3)), [(0.1, 0), (0.5, 0.3), (0.35, 0.8), (0.05, 1)], 6)
            m.lathe("Flowers", (fx + 0.2, y - 0.2 + rng.uniform(0, 0.3), z0 - 1.1), [(0.1, 0), (0.34, 0.2), (0.05, 0.5)], 6)


def planting(m, bloom=rgb(222, 84, 92)):
    m.mat("Leaves", rgb(84, 144, 76), "Leaf", angle=70)
    m.mat("Flowers", bloom, "Accent", angle=70)


def door(m, x, y, w=4.6, h=8, z=0.0, key="Door"):
    z0 = z - 0.6
    m.box(key, (x, y, z0), (w, h, 1.2))
    for s in (-1, 1):
        m.box("Trim", (x + s * (w / 2 + 0.4), y, z0 - 0.15), (0.9, h + 0.2, 1.6))
    m.box("Trim", (x, y + h, z0 - 0.15), (w + 2.6, 0.9, 1.7))
    m.box("WindowsLitA", (x, y + h * 0.56, z0 - 0.5), (w * 0.6, h * 0.3, 0.4))
    m.box("Trim", (x, y + h * 0.56, z0 - 0.6), (0.2, h * 0.3, 0.4))
    for k in (0.1, 0.46):
        m.box("Trim", (x, y + h * k, z0 - 0.55), (w - 0.4, 0.4, 0.3))
    m.lathe("Lamp", (x + w / 2 + 2, y + h * 0.78, z0 - 1), [(0.15, 0), (0.42, 0.3), (0.42, 1), (0.1, 1.3)], 8)
    m.box("Trim", (x + w / 2 + 2, y + h * 0.78 + 1.25, z0 - 0.7), (1.1, 0.3, 1.4))


def post(m, x, z, y0, y1, r=0.75, stone=0.0):
    if stone:
        m.box("Stone", (x, y0, z), (r * 3.4, stone, r * 3.4), taper=0.84)
        m.box("StoneDark", (x, y0 + stone, z), (r * 3.2, 0.4, r * 3.2))
        y0 += stone
    m.cyl("Body", (x, y0, z), (x, y1, z), r * 1.08, r * 0.95, 10)


def rail(m, a, b, y, posts=True, h=3.4):
    """A porch rail from a to b (x, z), square bars between two rails."""
    (ax, az), (bx, bz) = a, b
    n = max(1, round(math.hypot(bx - ax, bz - az) / 1.5))
    m.beam("Trim", (ax, y + h, az), (bx, y + h, bz), 0.6, 0.5)
    m.beam("Trim", (ax, y + 0.6, az), (bx, y + 0.6, bz), 0.4, 0.4)
    for i in range(1, n):
        x, z = ax + (bx - ax) * i / n, az + (bz - az) * i / n
        m.box("Plank", (x, y + 0.6, z), (0.32, h - 0.6, 0.32))
    if posts:
        for x, z in (a, b):
            m.box("Trim", (x, y, z), (0.8, h + 0.5, 0.8))


def deck(m, x0, x1, z0, z1, y, skirt=True):
    """A plank deck with its top at y."""
    m.box("Plank", ((x0 + x1) / 2, y - 0.5, (z0 + z1) / 2), (x1 - x0, 0.5, z1 - z0))
    m.box("Trim", ((x0 + x1) / 2, y - 1, (z0 + z1) / 2), (x1 - x0 - 0.5, 0.5, z1 - z0 - 0.5))
    if skirt and y > 1.2:
        m.box("StoneDark", ((x0 + x1) / 2, 0, (z0 + z1) / 2), (x1 - x0 - 1.2, y - 1, z1 - z0 - 1.2))


def steps(m, x, z, w, y):
    """Plank steps down from a deck's front edge at z (toward -Z). Rises of a stud at most."""
    n = max(1, math.ceil(y / 0.9))
    for i in range(n - 1):
        h = y * (n - 1 - i) / n
        m.box("Plank", (x, 0, z - 0.7 - i * 1.4), (w, h, 1.5))
    for s in (-1, 1):
        m.box("Trim", (x + s * (w / 2 + 0.3), 0, z - (n - 1) * 0.7), (0.6, y * 0.6, (n - 1) * 1.4 + 0.2))


def braces(m, x, z, top, reach=2.6, axis="x"):
    """Two diagonal braces from a post up to the beam over it."""
    for s in (-1, 1):
        dx, dz = (s * reach, 0) if axis == "x" else (0, s * reach)
        m.beam("Trim", (x, top - reach, z), (x + dx, top, z + dz), 0.5, 0.6)


def truss(m, w, y, rise, z, key="Trim", t=0.9):
    """An open timber truss in the plane of a gable that faces -Z."""
    half = w / 2
    m.beam(key, (-half, y, z), (half, y, z), t, t)
    m.beam(key, (0, y, z), (0, y + rise - 0.4, z), t, t)
    for s in (-1, 1):
        m.beam(key, (s * half, y, z), (0, y + rise - 0.3, z), t, t)
        m.beam(key, (0, y + 0.2, z), (s * half * 0.5, y + rise * 0.48, z), t * 0.8, t * 0.8)


def dormer(m, x, y, z, w=7, h=5, rise=4, depth=10, glass="WindowsLitB"):
    """A little gabled window standing out of a roof that faces -Z; z is its front."""
    with m.at(move(x, 0, z + depth / 2)):
        m.box("Plank", (0, y, 0), (w, h, depth))
        with m.at(move(0, 0, -depth / 2)):
            window(m, 0, y + 1.1, w - 3.2, h - 1.9, glass, 1)
        roof(m, w, depth, y + h, rise, 1.1, 3, "z", battens=False)


# --- buildings --------------------------------------------------------------------------------------


def grand_lodge():
    """The Grand Lodge, about 136 x 78 and 48 tall: a glass-gabled hall (56 x 18 x 48, walk-in) between
    two log wings with balconies."""
    m = Model("TimberLodge")
    mats(m, HONEY, PINE_ROOF)
    planting(m)
    w, h, d, gap = 56, 18, 48, 14
    shopfront(m, "Trim", w, d, gap, 10, 4)
    # the hall's front over the doors, and its back
    with m.at(move(0, 0, -d / 2 - R * 0.6)):
        logs(m, [(-w / 2, w / 2, False, False)], 10.6, h + 1)
        for s in (-1, 1):
            m.box("Stone", (s * (w / 2 - 1.4), 0, -0.3), (3.4, 10.8, 1.8))
            run = (w - gap) / 2 - 3
            m.box("Stone", (s * (gap / 2 + 0.5 + run / 2), 0, -0.1), (run, 1.7, 1.2))
    with m.at(move(0, 0, d / 2 + R * 0.6) @ turn_y(180)):
        logs(m, [(-w / 2, w / 2, False, False)], 0.2, h + 1)
        for x in (-19, 19):
            window(m, x, 4.5, 8, 9, "WindowsLitA", 2)
    # its roof, with a wall of glass in the front gable
    rise = 23
    roof(m, w, d + 1, h + 1, rise, 4, 9, "z", ends=(False, True))
    z = -d / 2 - 0.5
    y0 = h + 1.2

    def under(x):
        return rise * (1 - abs(x) / (w / 2))

    bays = [-21, -14, -7, 0, 7, 14, 21]
    for i, (a, b) in enumerate(zip(bays, bays[1:])):
        key = ("WindowsLitA", "WindowsLitB", "WindowsLitA")[i % 3]
        m.prism(key, [(a, y0 + 0.6), (b, y0 + 0.6), (b, y0 + under(b) - 1.6), (a, y0 + under(a) - 1.6)], z - 0.5, z - 0.1, "z")
    for x in bays:
        m.box("Trim", (x, y0, z - 0.55), (0.8, max(0.8, under(x) - 1.2), 1))
    for y in (y0, y0 + 7):
        half = (w / 2) * (1 - (y - y0 + 1.4) / rise)
        m.box("Trim", (0, y, z - 0.55), (half * 2, 0.8, 0.9))
    # the carriage porch: four log columns on stone, under an open truss
    pw, pz, py = 46, -d / 2 - 22, 15
    deck(m, -pw / 2 - 1, pw / 2 + 1, pz - 2, -d / 2 - 0.6, 0.35, False)
    for x in (-pw / 2 + 3, -10, 10, pw / 2 - 3):
        post(m, x, pz, 0.3, py, 1.15, 3.4)
        braces(m, x, pz, py, 3.2)
    for x in (-pw / 2 + 3, pw / 2 - 3):
        post(m, x, pz + 11, 0.3, py, 1.15, 3.4)
        m.beam("Trim", (x, py + 0.6, pz - 2), (x, py + 0.6, -d / 2), 1.3, 1.3)
        braces(m, x, pz + 11, py, 3.2, "z")
    m.beam("Trim", (-pw / 2 - 1, py + 0.6, pz), (pw / 2 + 1, py + 0.6, pz), 1.4, 1.4)
    with m.at(move(0, 0, pz + 11)):
        roof(m, pw, 23, py + 1.4, 11, 2.6, 6, "z", fill=False)
    truss(m, pw - 1, py + 1.8, 10.6, pz - 0.4, t=1.1)
    m.box("Door", (0, py - 2.6, pz - 1.3), (26, 4.4, 0.7))  # the sign's board
    m.box("Plank", (0, py - 2.9, pz - 1.1), (27.2, 5, 0.5))
    for x in (-15, 15):
        m.lathe("Lamp", (x, py - 2.4, pz), [(0.2, 0), (0.8, 0.5), (0.8, 1.9), (0.2, 2.4)], 8)
        m.box("Trim", (x, py, pz), (2, 0.4, 2))
    # the wings: two floors of rooms, porches below and balconies above
    ww, wd, floor = 38, 40, 11
    for s in (-1, 1):
        with m.at(move(s * (w / 2 + ww / 2), 0, 2)):
            m.box("Body", (0, 0, 0), (ww, floor * 2, wd))
            with m.at(move(s, 0, 0)):  # (clear of the hall's wall)
                stones(m, ww, wd + 2, 0, 2, 4 + s)
            for side, length, frame in faces_round(m, ww, wd):
                inner = side == ("left" if s > 0 else "right")
                with frame:
                    if inner:
                        continue
                    toward = side in ("front", "back")
                    left = not toward or (side == "front") == (s < 0)
                    right = not toward or not left
                    logs(m, [(-length / 2, length / 2, left, right)], 2, floor * 2, 0 if toward else R * 0.9)
                    if side == "front":
                        for i, x in enumerate((-12.5, 0, 12.5)):
                            window(m, x, 4.2, 5.6, 5.6, ("WindowsLitA", "Windows", "WindowsLitB")[i], 1, "Door", True)
                            window(m, x, floor + 1.6, 5.6, 7, ("WindowsLitB", "WindowsLitA", "Windows")[i], 1)
                    else:
                        for i, x in enumerate((-12, 0, 12) if side == "back" else (-11, 11)):
                            window(m, x, 4.2, 5.4, 5.4, "WindowsLitB" if i % 2 else "Windows", 1, "Door")
                            window(m, x, floor + 2.4, 5.4, 5.4, "Windows" if i % 2 else "WindowsLitA", 1, "Door")
            # the balcony
            f = -wd / 2
            m.box("Plank", (0, floor - 0.6, f - 3.6), (ww, 0.7, 7.2))
            m.box("Trim", (0, floor - 1.4, f - 6.6), (ww, 0.9, 0.9))
            rail(m, (-ww / 2 + 0.4, f - 6.8), (ww / 2 - 0.4, f - 6.8), floor)
            rail(m, (s * (ww / 2 - 0.4), f - 6.8), (s * (ww / 2 - 0.4), f - 1), floor, False)
            for x in (-ww / 2 + 1, 0, ww / 2 - 1):
                post(m, x, f - 6.2, 0, floor - 1.2, 0.7, 1.6)
                m.cyl("Body", (x, floor, f - 6.2), (x, floor * 2 - 0.4, f - 6.2), 0.6, 0.55, 8)
                braces(m, x, f - 6.2, floor - 1.2, 2)
            m.box("Trim", (0, floor * 2 - 0.4, f - 6.2), (ww, 0.9, 0.9))
            # (the roof comes forward over the balcony)
            with m.at(move(0, 0, -3.4)):
                roof(m, ww, wd + 7, floor * 2 + 0.6, 15, 2.6, 8, ends=(s < 0, s > 0))
            for x in (-9, 9):
                dormer(m, x, floor * 2 + 3.4, f - 4.4)
    for s in (-1, 1):
        chimney(m, s * (w / 2 + ww + 1.4), 9, 7, 5.5, 45, 7 + s, 1.3, 20)
    return m


def store():
    """The general store: a 44 x 13 x 30 hall under a long shingled roof, with a full porch."""
    m = Model("TimberStore")
    mats(m, CEDAR, RUST_ROOF, rgb(58, 92, 116))
    planting(m, rgb(240, 190, 70))
    w, h, d, gap = 44, 13, 30, 10
    shopfront(m, "Trim", w, d, gap, 10, 3)
    with m.at(move(0, 0, -d / 2 - R * 0.6)):
        logs(m, [(-w / 2, w / 2, True, True)], 10.6, h + 1)
        for s in (-1, 1):
            run = (w - gap) / 2 - 3
            m.box("Trim", (s * (w / 2 - 1.2), 0, -0.2), (2.8, 10.8, 1.5))
            m.box("Plank", (s * (gap / 2 + 0.5 + run / 2), 0, -0.1), (run, 1.7, 1.2))
    for side, length, frame in faces_round(m, w + R, d + R):
        if side == "front":
            continue
        with frame:
            logs(m, [(-length / 2, length / 2, True, True)], 0.2, h + 1, 0 if side == "back" else R * 0.9)
            for i, x in enumerate((-13, 0, 13) if side == "back" else (-7, 7)):
                window(m, x, 4, 5, 5.4, "WindowsLitB" if i % 2 else "WindowsLitA", 1, "Door")
    with m.at(move(0, 0, -4)):
        roof(m, w, d + 9, h + 1, 12, 2.6, 7)
    # the porch
    z = -d / 2 - 8
    deck(m, -w / 2, w / 2, z - 1, -d / 2 - 0.4, 0.35, False)
    for x in (-w / 2 + 1, -8, 8, w / 2 - 1):
        post(m, x, z, 0.2, h - 0.6, 0.75, 1.4)
        braces(m, x, z, h - 0.6, 2.4)
    m.box("Trim", (0, h - 0.6, z), (w + 1, 1.2, 1.2))
    for s in (-1, 1):
        rail(m, (s * (w / 2 - 1), z), (s * 8, z), 0.35)
    # the false front's board, standing on the porch roof
    m.box("Trim", (0, h + 1.6, z - 1.8), (27, 6.4, 0.8))
    m.box("Door", (0, h + 2.2, z - 2.3), (25.6, 5.2, 0.5))
    for x in (-9, 0, 9):
        m.tube("Trim", [(x, h + 8, z - 1.8), (x, h + 9.2, z - 2.6), (x, h + 9, z - 4)], 0.14, 6)
        m.lathe("Lamp", (x, h + 8.2, z - 4), [(0.7, 0), (0.5, 0.5), (0.2, 0.8)], 10)
    chimney(m, w / 2 + 3, 5, 5, 4.6, 32, 31, 1.3, 12)
    # goods out front
    for x, r in ((-18, 1.5), (-14.6, 1.3)):
        m.lathe("Plank", (x, 0.35, -d / 2 - 2.6), [(r * 0.8, 0), (r, 1.4), (r, 2), (r * 0.8, 3.4)], 12)
        for y in (0.7, 2.7):
            m.lathe("Trim", (x, 0.35 + y, -d / 2 - 2.6), [(r * 0.97, 0), (r * 0.97, 0.3)], 12)
    m.box("Plank", (16, 0.35, -d / 2 - 2.6), (6, 1.8, 2.6))
    for i in range(5):
        m.lathe("Flowers" if i % 2 else "Leaves", (13.8 + i * 1.1, 2.1, -d / 2 - 2.6), [(0.2, 0), (0.7, 0.4), (0.5, 0.9), (0.1, 1.2)], 8)
    return m


def family_cabin():
    """A big family cabin, 42 x 30 with a full porch, a gabled entry and a stone chimney."""
    m = Model("CabinFamily")
    mats(m, HONEY, SLATE_ROOF, rgb(160, 62, 54))
    planting(m, rgb(246, 206, 92))
    w, d, b, t = 42, 28, 2.2, 13.4
    stones(m, w + 1.6, d + 1.6, 0, b, 11)
    log_walls(m, w, d, b, t)
    with m.at(move(0, 0, -d / 2)):
        door(m, 0, b)
        for x in (-13, 13):
            window(m, x, b + 2.8, 6.4, 5.4, "WindowsLitA" if x < 0 else "WindowsLitB", 2, "Door", True)
    for a, z in ((180, d / 2), (90, 0), (-90, 0)):
        x0 = 0 if a == 180 else (-w / 2 if a == 90 else w / 2)
        with m.at(move(x0, 0, z) @ turn_y(a)):
            for i, x in enumerate((-12, 0, 12) if a == 180 else ((-7, 7) if a == 90 else (8,))):
                window(m, x, b + 3, 4.8, 5, ("Windows", "WindowsLitA")[i % 2], 1, "Door")
    roof(m, w, d, t + 0.4, 14, 2.8, 8)
    for s in (-1, 1):  # attic windows
        with m.at(move(s * w / 2, 0, 0) @ turn_y(-90 * s)):
            window(m, 0, t + 3.4, 4.4, 5, "WindowsLitB", 1)
    # the porch, its own roof lower down, and a gable over the steps
    z = -d / 2 - 9
    deck(m, -w / 2, w / 2, z - 1, -d / 2 - 0.5, b)
    for s in (-1, 1):
        for x in (w / 2 - 1, w / 2 - 12.5, 4.6):
            post(m, s * x, z, b, t - 1.8, 0.7)
            braces(m, s * x, z, t - 1.8, 1.9)
        rail(m, (s * (w / 2 - 1), z), (s * 4.6, z), b, False)
        rail(m, (s * (w / 2 - 1), z), (s * (w / 2 - 1), -d / 2 - 1), b, False)
    m.box("Trim", (0, t - 1.8, z), (w + 1, 1, 1))
    for k in range(4):
        t0, t1 = k / 4, (k + 1) / 4 + 0.02
        za, zb = -d / 2 - 2 + (z + 0.2 + d / 2) * t0, -d / 2 - 2 + (z + 0.2 + d / 2) * t1
        ya, yb = t + 1.6 - 2.6 * t0, t + 1.6 - 2.6 * t1
        e = w / 2 + 2
        m.hexa("Roof", [(-e, ya, za), (e, ya, za), (e, yb, zb), (-e, yb, zb), (-e, ya + 0.35, za), (e, ya + 0.35, za), (e, yb + 0.75, zb), (-e, yb + 0.75, zb)])
    with m.at(move(0, 0, z + 3)):
        roof(m, 14, 10, t - 0.4, 8, 1.6, 4, "z", ends=(True, False))
    with m.at(move(0, 0, z - 2.2)):
        window(m, 0, t + 1, 3.6, 3, "WindowsLitA", 1, cross=False)
    steps(m, 0, z - 1, 8, b)
    for x in (-12, 12):
        dormer(m, x, t + 3.4, -d / 2 + 0.6, 7.4, 5, 4, 9, "WindowsLitB" if x > 0 else "WindowsLitA")
    chimney(m, w / 2 + 2.6, -5, 6, 5, t + 20, 13, 1.35, 11)
    return m


def aframe():
    """An A-frame, 30 across its foot, 40 deep and 33 tall, its front all glass."""
    m = Model("CabinAFrame")
    mats(m, CEDAR, MOSS_ROOF, rgb(216, 128, 56))
    planting(m, rgb(232, 120, 150))
    w, d, b, rise = 28, 34, 2, 29
    m.box("StoneDark", (0, 0, 0), (w + 1, b, d + 1))
    roof(m, w, d, b, rise, 1.2, 14, "z", ends=(True, False))
    z = -d / 2

    def span(y):
        return (w / 2) * (1 - y / rise)

    # floor to ridge glass, behind a grid of timber
    for y0, y1, key in ((0.6, 10, "WindowsLitA"), (11, 25.5, "WindowsLitB")):
        m.prism(key, [(-span(y0) + 1.2, b + y0), (span(y0) - 1.2, b + y0), (span(y1) - 1, b + y1), (-span(y1) + 1, b + y1)], z - 0.4, z + 0.1, "z")
    for y in (0, 10, 18):
        m.box("Trim", (0, b + y, z - 0.5), (span(y + 1) * 2, 1, 1))
    for x in (-8, -3.2, 3.2, 8):
        m.box("Trim", (x, b, z - 0.5), (0.7, rise * (1 - abs(x) / (w / 2)) - 0.8, 0.9))
    m.box("Trim", (0, b + 10, z - 0.5), (0.7, 16, 0.9))
    door(m, 0, b, 5, 8.4, z - 0.3)
    # the deck, and a balcony off the loft
    deck(m, -w / 2, w / 2, z - 11, z - 0.2, b)
    for s in (-1, 1):
        rail(m, (s * (w / 2 - 0.4), z - 10.6), (s * 4.6, z - 10.6), b)
        rail(m, (s * (w / 2 - 0.4), z - 10.6), (s * (w / 2 - 0.4), z - 1.5), b, False)
        post(m, s * 8, z - 5.2, b, b + 10, 0.55)
    m.box("Plank", (0, b + 10, z - 3), (18, 0.7, 6))
    rail(m, (-8.6, z - 5.6), (8.6, z - 5.6), b + 10.7, True, 3)
    for s in (-1, 1):
        rail(m, (s * 8.6, z - 5.6), (s * 8.6, z - 1), b + 10.7, False, 3)
    steps(m, 0, z - 11, 8, b)
    with m.at(move(0, 0, d / 2) @ turn_y(180)):
        window(m, 0, b + 12, 7, 7, "WindowsLitA", 1)
        for x in (-6, 6):
            window(m, x, b + 3, 4.6, 5.4, "Windows", 1)
    # a skylight either side, lying on the slope, and the stovepipe
    for s in (-1, 1):
        a = math.degrees(math.atan2(rise, w / 2))
        with m.at(move(s * (w / 4 + 0.5), b + rise / 2 + 1, 1) @ turn_z(-s * a)):
            m.box("WindowsLitB", (0, 0.5, 0), (7, 0.9, 5))
            for k in (-1, 1):
                m.box("Trim", (0, 0.4, k * 2.8), (8, 1.2, 0.6))
                m.box("Trim", (k * 3.7, 0.4, 0), (0.6, 1.2, 6))
    m.cyl("StoneDark", (5, b + 12, 9), (5, b + rise + 4, 9), 1, seg=10)
    m.cyl("Trim", (5, b + rise + 4, 9), (5, b + rise + 5.6, 9), 1.7, 0.4, 10)
    return m


def ranch_cabin():
    """A long, low cabin, 58 x 26: a stone-fronted gable wing at one end and a porch along the rest."""
    m = Model("CabinRanch")
    mats(m, UMBER, PINE_ROOF, rgb(206, 148, 66))
    planting(m, rgb(236, 232, 240))
    w, d, b, t = 56, 24, 1.6, 12
    stones(m, w + 1.6, d + 1.6, 0, b, 21)
    log_walls(m, w, d, b, t)
    roof(m, w, d, t + 0.4, 10, 3, 6)
    # the wing
    gx, gw, gd = 17, 20, 10
    front = -d / 2 - gd
    with m.at(move(gx, 0, -d / 2 - gd / 2 + 2)):
        m.box("Body", (0, b, 0), (gw, t - b, gd + 4))
        for side, length, frame in faces_round(m, gw, gd + 4):
            if side in ("left", "right"):
                with frame:
                    logs(m, [(-length / 2, length / 2, side == "left", side == "right")], b, t, R * 0.9)
    with m.at(move(gx, 0, front)):
        stones(m, gw, 1.8, 0, t, 23)
        window(m, 0, b + 2.2, 10, 6.6, "WindowsLitA", 3, None, True, -0.9)
    with m.at(move(gx, 0, -d / 2 - gd / 2 + 5)):
        roof(m, gw, gd + 10, t + 0.4, 10, 2.6, 6, "z", ends=(True, False))
    with m.at(move(gx, 0, front)):
        window(m, 0, t + 2, 4.4, 4, "WindowsLitB", 1)
    # the porch
    x0, x1, z = -w / 2, gx - gw / 2 - 1.2, -d / 2 - 8
    deck(m, x0, x1, z - 0.8, -d / 2 - 0.5, b)
    with m.at(move(0, 0, -d / 2)):
        door(m, -4, b)
        for x, key in ((-21, "WindowsLitB"), (-12.4, "Windows")):
            window(m, x, b + 2.8, 4.8, 5, key, 1, "Door", x < -20)
    for x in (x0 + 1, -18, -8.6, 0.6, x1 - 0.6):
        post(m, x, z, b, t - 2.4, 0.65)
        braces(m, x, z, t - 2.4, 1.7)
    m.box("Trim", ((x0 + x1) / 2, t - 2.4, z), (x1 - x0, 0.9, 0.9))
    rail(m, (x0 + 1, z), (-8.6, z), b, False)
    rail(m, (x0 + 1, z), (x0 + 1, -d / 2 - 1), b, False)
    for k in range(4):
        t0, t1 = k / 4, (k + 1) / 4 + 0.02
        za, zb = -d / 2 - 2.4 - 7.2 * t0, -d / 2 - 2.4 - 7.2 * t1
        ya, yb = t + 0.5 - 1.9 * t0, t + 0.5 - 1.9 * t1
        m.hexa("Roof", [(x0 - 2, ya, za), (x1, ya, za), (x1, yb, zb), (x0 - 2, yb, zb), (x0 - 2, ya + 0.35, za), (x1, ya + 0.35, za), (x1, yb + 0.7, zb), (x0 - 2, yb + 0.7, zb)])
    steps(m, -4, z - 0.8, 7, b)
    for a, z1 in ((180, d / 2), (90, 0), (-90, 0)):
        at = 0 if a == 180 else (-w / 2 if a == 90 else w / 2)
        with m.at(move(at, 0, z1) @ turn_y(a)):
            for i, x in enumerate((-20, -7, 7, 20) if a == 180 else (-5.5, 5.5)):
                window(m, x, b + 2.8, 4.8, 5, ("WindowsLitA", "Windows", "WindowsLitB")[i % 3], 1, "Door")
    chimney(m, -10, 5, 5.4, 4.6, t + 15, 25, 1, 12)
    return m


def chalet():
    """A tall chalet, 34 x 34 and 37 high: log floors on a stone one, with a balcony right across."""
    m = Model("CabinChalet")
    mats(m, HONEY, RUST_ROOF, rgb(58, 104, 84))
    planting(m, rgb(224, 74, 84))
    w, d, g, t = 32, 32, 10.5, 21.5
    stones(m, w, d, 0, g, 41, 3)
    m.box("Trim", (0, g - 0.4, 0), (w + 2.4, 0.9, d + 2.4))
    log_walls(m, w + 1, d + 1, g + 0.5, t)
    roof(m, w + 1, d + 1, t + 0.4, 13, 4.4, 8, "z", ends=(True, True))
    z = -d / 2
    with m.at(move(0, 0, z)):
        door(m, 0, 0.4, 5, 8, -0.4)
        for x in (-10.5, 10.5):
            window(m, x, 3, 5.6, 5, "WindowsLitA" if x > 0 else "WindowsLitB", 1, "Door", z=-0.4)
        for x, key in ((-10.5, "Windows"), (0, "WindowsLitA"), (10.5, "WindowsLitB")):
            window(m, x, g + 2, 5.4, 7, key, 1, "Door", z=-0.5)
        window(m, 0, t + 3.4, 6, 5, "WindowsLitB", 1, "Door", z=-0.4)
    m.box("Plank", (0, g - 0.1, z - 4), (w + 4, 0.7, 7.4))
    rail(m, (-w / 2 - 1.6, z - 7.3), (w / 2 + 1.6, z - 7.3), g + 0.6)
    for s in (-1, 1):
        rail(m, (s * (w / 2 + 1.6), z - 7.3), (s * (w / 2 + 1.6), z - 1), g + 0.6, False)
        post(m, s * (w / 2 + 0.6), z - 6.6, 0, g - 0.2, 0.75, 2)
        post(m, s * 6, z - 6.6, 0, g - 0.2, 0.75, 2)
        m.beam("Trim", (s * (w / 2 + 0.6), g + 0.6, z - 6.6), (s * (w / 2 + 0.6), t + 1, z - 4), 0.9, 0.9)
    m.box("Trim", (0, g - 0.9, z - 6.6), (w + 3, 0.9, 0.9))
    for i in range(9):  # flowers along the balcony
        x = -14 + i * 3.5
        m.box("Plank", (x, g + 2.6, z - 8), (3, 1, 1))
        for k in (-0.8, 0, 0.8):
            m.lathe("Leaves", (x + k, g + 3.4, z - 8), [(0.1, 0), (0.5, 0.3), (0.05, 0.9)], 6)
            m.lathe("Flowers", (x + k, g + 3.9, z - 8.2), [(0.1, 0), (0.36, 0.2), (0.05, 0.5)], 6)
    for a, at in ((180, (0, d / 2)), (90, (-w / 2, 0)), (-90, (w / 2, 0))):
        with m.at(move(at[0], 0, at[1]) @ turn_y(a)):
            for i, x in enumerate((-9, 9)):
                window(m, x, 3, 4.6, 4.6, "Windows", 1, z=-0.4)
                window(m, x, g + 2.6, 4.8, 5.4, ("WindowsLitA", "WindowsLitB")[i], 1, "Door", z=-0.5)
    chimney(m, w / 2 + 2, 8, 5.4, 4.6, t + 15, 43, 1.2, 10)
    return m


def small_cabin():
    """A rental cabin, 24 x 20, its gable out over a little porch."""
    m = Model("CabinSmall")
    mats(m, CEDAR, PINE_ROOF, rgb(196, 78, 60))
    planting(m, rgb(250, 214, 110))
    w, d, b, t = 24, 22, 1.8, 11
    stones(m, w + 1.4, d + 1.4, 0, b, 51)
    log_walls(m, w, d, b, t)
    with m.at(move(0, 0, -3.6)):
        roof(m, w, d + 7, t + 0.4, 10.5, 2.4, 7, "z", fill=False)
    with m.at(move(0, 0, 0)):
        m.prism("Plank", [(-w / 2, t), (w / 2, t), (0, t + 10.5)], -d / 2, d / 2, "z")
    z = -d / 2
    with m.at(move(0, 0, z)):
        door(m, -4.6, b, 4.4, 7.6)
        window(m, 5.6, b + 2.6, 5.4, 4.8, "WindowsLitA", 1, None, True)
        window(m, 0, t + 1.8, 4, 3.8, "WindowsLitB", 1)
    deck(m, -w / 2, w / 2, z - 7.4, z - 0.5, b)
    truss(m, w, t - 0.4, 10, z - 6.8)
    for s in (-1, 1):
        post(m, s * (w / 2 - 0.8), z - 6.8, b, t - 0.6, 0.7)
        rail(m, (s * (w / 2 - 0.8), z - 6.8), (s * (w / 2 - 0.8), z - 1), b, False)
    post(m, 0.4, z - 6.8, b, t - 0.6, 0.6)
    rail(m, (0.4, z - 6.8), (w / 2 - 0.8, z - 6.8), b, False)
    steps(m, -5.4, z - 7.4, 7, b)
    for a, at in ((180, (0, d / 2)), (90, (-w / 2, 0))):
        with m.at(move(at[0], 0, at[1]) @ turn_y(a)):
            for i, x in enumerate((-5.4, 5.4)):
                window(m, x, b + 2.8, 4.4, 4.4, ("Windows", "WindowsLitB")[i], 1, "Door")
    chimney(m, w / 2 + 2, 2, 4.4, 4, t + 13, 53, 1.3, 9)
    return m


def lookout():
    """The fire lookout: an open-windowed cab 45 up on braced log legs. The stairs climb inside the legs,
    up through a hatch in the cab's floor, and a door leads out to the walkway around it."""
    m = Model("TimberLookout")
    mats(m, HONEY, RUST_ROOF)
    m.mat("Steps", PLANK, "Wall")
    m.mat("Deck", PLANK, "Wall")
    top, foot, head = 44, 11, 7.6
    corners = ((-1, -1), (1, -1), (1, 1), (-1, 1))

    def leg(c, y):
        r = foot + (head - foot) * y / top
        return (c[0] * r, y, c[1] * r)

    for c in corners:
        m.box("Stone", (c[0] * foot, 0, c[1] * foot), (3.6, 1.6, 3.6), taper=0.8)
        m.cyl("Body", leg(c, 1), leg(c, top), 0.95, 0.75, 10)
    levels = [1.6, 12, 22.5, 33, top - 0.5]
    for i, (a, b) in enumerate(zip(levels, levels[1:])):
        for k in range(4):
            c, e = corners[k], corners[(k + 1) % 4]
            m.beam("Trim", leg(c, b), leg(e, b), 0.8, 0.9)
            if i == 0 and k == 1:
                continue  # the way in to the stairs
            p, q = (c, e) if (i + k) % 2 else (e, c)
            m.beam("Trim", leg(p, a), leg(q, b), 0.55, 0.7)
    # stairs: a flight up the inside of each side in turn
    for i in range(4):
        a, b = levels[i] - (1.2 if i == 0 else 0), levels[i + 1] + (0.4 if i < 3 else 1.2)
        s = 1 if i % 2 else -1
        for k in range(12):
            t = (k + 0.5) / 12
            m.box("Steps", (s * (-5 + 10 * t), a + (b - a) * t, s * 3), (1.3, 0.35, 3.4))
        for dz in (-1.7, 1.7):
            m.beam("Trim", (-5 * s, a, s * 3 + dz), (5 * s, b, s * 3 + dz), 0.35, 0.8)
        if i < 3:
            m.box("Steps", (s * 5.6, b - 0.3, 0), (3, 0.5, 9.4))
    # the cab
    hx0, hx1, hz0, hz1 = -2.4, 5.1, 0.9, 5.1  # the hatch
    for x0, x1, z0, z1 in ((-12, 12, -12, hz0), (-12, 12, hz1, 12), (-12, hx0, hz0, hz1), (hx1, 12, hz0, hz1)):
        m.box("Deck", ((x0 + x1) / 2, top, (z0 + z1) / 2), (x1 - x0, 0.9, z1 - z0))
    # (short of the last steps, for room to walk off them)
    rail(m, (hx0, hz0 - 0.2), (1.6, hz0 - 0.2), top + 0.9, True, 3)
    for k in range(4):
        with m.at(turn_y(90 * k)):
            rail(m, (-11.6, -11.6), (11.6, -11.6), top + 0.9, False)
            m.box("Trim", (-11.6, top + 0.9, -11.6), (0.9, 4, 0.9))
            if k == 0:  # the door out
                for x in (-4.95, 4.95):
                    m.box("Plank", (x, top + 0.9, -7), (5.1, 3.2, 1))
            else:
                m.box("Plank", (0, top + 0.9, -7), (15, 3.2, 1))
            for x in (-7.2, -2.4, 2.4, 7.2):
                m.box("Trim", (x, top + 0.9, -7), (0.6, 7.6, 1.1))
            m.box("Trim", (0, top + 8.3, -7), (15.4, 0.8, 1.2))
    m.box("Plank", (-4.6, top + 0.9, -1), (2.6, 2.8, 5))  # the map table
    m.lathe("Lamp", (0, top + 7.4, 0), [(0.3, 0), (1, 0.4), (0.3, 1.2)], 10)
    y = top + 9.1
    for k in range(4):
        with m.at(turn_y(90 * k)):
            for i in range(5):
                a, b = 1 - i / 5, 1 - (i + 1) / 5 - 0.01
                ra, rb = max(0.3, 11.4 * (1 - a)), 11.4 * (1 - b)
                ya, yb = y + 7.4 * a, y + 7.4 * b
                m.hexa("Roof", [(-ra, ya, -ra), (ra, ya, -ra), (rb, yb, -rb), (-rb, yb, -rb), (-ra, ya + 0.3, -ra), (ra, ya + 0.3, -ra), (rb, yb + 0.6, -rb - 0.1), (-rb, yb + 0.6, -rb - 0.1)])
    m.box("Trim", (0, y - 0.3, 0), (20, 0.6, 20))
    m.cyl("Trim", (0, y + 7, 0), (0, y + 15, 0), 0.3, 0.15, 8)
    m.lathe("Lamp", (0, y + 15, 0), [(0.1, 0), (0.7, 0.6), (0.1, 1.3)], 10)
    return m


def gazebo():
    """An eight-sided log pavilion, 28 across."""
    m = Model("TimberPavilion")
    mats(m, HONEY, PINE_ROOF)

    def ring(r, y, n=8):
        return [(r * math.cos(math.tau * (i + 0.5) / n), y, r * math.sin(math.tau * (i + 0.5) / n)) for i in range(n)]

    m.loft("Stone", [ring(14.4, 0), ring(14.4, 0.7)])
    m.loft("Plank", [ring(13.8, 0.7), ring(13.8, 1)])
    edge = ring(12.6, 0)
    for i, (x, _, z) in enumerate(edge):
        m.cyl("Body", (x, 1, z), (x, 10.4, z), 0.75, 0.68, 10)
        nx, _, nz = edge[(i + 1) % 8]
        m.beam("Trim", (x, 10.6, z), (nx, 10.6, nz), 0.9, 1)
        if i not in (1, 5):
            rail(m, (x, z), (nx, nz), 1, False)
    for k in range(6):
        a, b = 1 - k / 6, 1 - (k + 1) / 6 - 0.01
        for outer in (0,):
            ra, rb = max(0.4, 16.4 * (1 - a)), 16.4 * (1 - b)
            ya, yb = 10.8 + 8.4 * a, 10.8 + 8.4 * b
            m.loft("Roof", [ring(rb, yb), ring(rb + 0.1, yb + 0.6), ring(ra, ya + 0.35), ring(ra, ya)])
    m.lathe("Trim", (0, 19, 0), [(0.9, 0), (0.5, 0.8), (0.8, 1.6), (0.1, 3)], 10)
    m.cyl("Trim", (0, 12, 0), (0, 10, 0), 0.12, seg=6)
    m.lathe("Lamp", (0, 8.2, 0), [(0.3, 0), (0.9, 0.6), (0.9, 1.4), (0.3, 1.9)], 10)
    return m


# --- props ------------------------------------------------------------------------------------------


def prop(name, **extra):
    m = Model(name)
    m.mat("Body", HONEY, "Wall", angle=50)
    m.mat("LogEnds", ENDS, "Wall")
    m.mat("Trim", BEAM, "Frame")
    for key, (color, surface) in extra.items():
        m.mat(key, color, surface, 0.0, 70 if key in ("Leaves", "Flowers", "Petals") else 35)
    return m


def log(m, a, b, r, ends=True):
    m.cyl("Body", a, b, r, r * 0.94, 10)
    if ends:
        d = [(q - p) for p, q in zip(a, b)]
        n = math.sqrt(sum(v * v for v in d))
        u = [v / n * 0.05 for v in d]
        m.cyl("LogEnds", tuple(p - v for p, v in zip(a, u)), a, r * 0.82, seg=10)
        m.cyl("LogEnds", b, tuple(q + v for q, v in zip(b, u)), r * 0.77, seg=10)


def gateway():
    """The village's gateway: two pairs of great logs and a hanging board, clear 40 wide, 17 high."""
    m = prop("TimberGate", Stone=(STONE, "Concrete"), StoneDark=(STONE_DARK, "Concrete"), Roof=(PINE_ROOF, "Roof"), Face=(rgb(52, 92, 80), "Accent"), Lamp=(LAMP, "Headlight"), Plank=(PLANK, "Wall"))
    for s in (-1, 1):
        with m.at(move(s * 23, 0, 0)):
            stones(m, 6, 5, 0, 5, 61 + s)
            m.box("StoneDark", (0, 5, 0), (6.8, 0.7, 5.8))
        for x in (21.6, 24.4):
            m.cyl("Body", (s * x, 5, 0), (s * x, 21.6, 0), 1.05, 0.95, 12)
        m.beam("Trim", (s * 21, 13.5, 0), (s * 15, 20, 0), 0.9, 1)
        m.lathe("Lamp", (s * 23, 9, -2.4), [(0.3, 0), (0.75, 0.5), (0.75, 1.7), (0.3, 2.2)], 8)
        m.box("Trim", (s * 23, 11.3, -1.4), (1.2, 0.4, 3.2))
    log(m, (-29, 20.6, 0), (29, 20.6, 0), 1.15)
    log(m, (-27, 24.4, 0), (27, 24.4, 0), 0.9)
    for x in (-15, -5, 5, 15):
        m.box("Trim", (x, 21.5, 0), (0.8, 2.2, 0.8))
    m.box("Trim", (0, 12.6, 0), (33, 6.6, 0.8))
    m.box("Face", (0, 13.1, 0), (31.6, 5.6, 1.1))
    for x in (-13, 13):
        m.box("Trim", (x, 19, 0), (0.5, 1.6, 0.5))
    with m.at(move(0, 0, 0)):
        roof(m, 52, 5, 25.2, 2.6, 1.4, 2, fill=False)
    return m


def rail_fence():
    """Twelve studs of split-rail fence, its post at the left end."""
    m = prop("LogFence")
    m.cyl("Body", (-6, 0, 0), (-6, 4.6, 0), 0.5, 0.44, 8)
    m.cyl("LogEnds", (-6, 4.6, 0), (-6, 4.65, 0), 0.36, seg=8)
    for y, a, b in ((1.4, 0.1, -0.05), (3.2, -0.05, 0.1)):
        m.cyl("Trim", (-6.3, y + a, 0.12), (6.3, y + b, -0.12), 0.3, 0.26, 7)
    return m


def lantern():
    """A log lamp post with a hanging lantern, 12 tall."""
    m = prop("TimberLamp", Stone=(STONE, "Concrete"), Lamp=(LAMP, "Headlight"))
    m.box("Stone", (0, 0, 0), (2.2, 1.2, 2.2), taper=0.8)
    m.cyl("Body", (0, 1, 0), (0, 12, 0), 0.55, 0.45, 9)
    m.cyl("LogEnds", (0, 12, 0), (0, 12.05, 0), 0.36, seg=9)
    m.beam("Trim", (0, 10.6, 0.4), (0, 10.6, -3.4), 0.5, 0.6)
    m.beam("Trim", (0, 8.4, 0), (0, 10.4, -2), 0.35, 0.4)
    m.cyl("Trim", (0, 10.4, -2.9), (0, 9.8, -2.9), 0.08, seg=6)
    m.lathe("Trim", (0, 9, -2.9), [(1, 0), (0.3, 0.8)], 8)
    m.lathe("Lamp", (0, 7.5, -2.9), [(0.55, 0), (0.7, 0.2), (0.7, 1.5)], 8)
    m.lathe("Trim", (0, 7.2, -2.9), [(0.5, 0), (0.8, 0.3)], 8)
    return m


def bench():
    m = prop("LogBench")
    for x in (-2.6, 2.6):
        m.cyl("Trim", (x, 0, 0), (x, 1.5, 0), 0.6, seg=9)
        m.beam("Trim", (x, 1.4, 0.7), (x, 4, 1.4), 0.5, 0.5)
    log(m, (-4, 1.9, 0), (4, 1.9, 0), 0.75)
    log(m, (-4, 3.6, 1.35), (4, 3.6, 1.35), 0.5)
    return m


def fire_pit():
    """A stone-ringed camp fire, 9 across, with log seats around it (24 across)."""
    m = prop("CampFire", Stone=(STONE, "Concrete"), StoneDark=(STONE_DARK, "Concrete"), Ash=(DARK, "Concrete"), Flame=(rgb(255, 150, 50), "Headlight"), FlameCore=(rgb(255, 214, 110), "Headlight"))
    rng = random.Random(8)
    m.cyl("Ash", (0, 0, 0), (0, 0.4, 0), 3.4, seg=16)
    for i in range(12):
        a = math.tau * i / 12
        with m.at(move(3.8 * math.cos(a), 0, 3.8 * math.sin(a)) @ turn_y(-math.degrees(a) + rng.uniform(-12, 12))):
            m.box("StoneDark" if i % 3 == 0 else "Stone", (0, 0, 0), (1.5, rng.uniform(1.1, 1.6), 1.9), taper=0.8)
    for i in range(5):
        a = math.tau * i / 5 + 0.3
        m.cyl("Trim", (2.4 * math.cos(a), 0.4, 2.4 * math.sin(a)), (0.2 * math.cos(a), 2.6, 0.2 * math.sin(a)), 0.36, seg=7)
    for key, r, h, n in (("Flame", 1.5, 4.6, 5), ("FlameCore", 0.9, 3.2, 4)):
        m.lathe(key, (0, 0.7, 0), [(r * 0.6, 0), (r, h * 0.22), (r * 0.6, h * 0.6), (0.05, h)], 7)
        for i in range(n):
            a = math.tau * i / n
            m.lathe(key, (r * 0.8 * math.cos(a), 0.6, r * 0.8 * math.sin(a)), [(0.4, 0), (0.5, h * 0.15), (0.05, h * (0.45 + 0.1 * (i % 2)))], 6)
    for i in range(4):
        with m.at(turn_y(90 * i + 45)):
            log(m, (-3.6, 0.95, -10), (3.6, 0.95, -10), 0.95)
    return m


def wood_pile():
    """Split firewood under a lean-to, 12 x 8 x 5."""
    m = prop("WoodPile", Roof=(PINE_ROOF, "Roof"), Plank=(PLANK, "Wall"))
    rng = random.Random(5)
    for x in (-5.6, 5.6):
        m.box("Trim", (x, 0, -2), (0.6, 7.6, 0.6))
        m.box("Trim", (x, 0, 2), (0.6, 6.4, 0.6))
    m.hexa("Roof", [(-7, 7.7, -3.4), (7, 7.7, -3.4), (7, 6, 3.2), (-7, 6, 3.2), (-7, 8.3, -3.4), (7, 8.3, -3.4), (7, 6.6, 3.2), (-7, 6.6, 3.2)])
    m.box("Plank", (0, 0, 2.2), (11.4, 6, 0.3))
    for row in range(6):
        n = 10 - row % 2
        for i in range(n):
            x, r = (i - (n - 1) / 2) * 1.04, rng.uniform(0.46, 0.54)
            y, z = 0.5 + row * 0.9, rng.uniform(-0.15, 0.15)
            m.cyl("Body", (x, y, -1.7 + z), (x, y, 1.8), r, seg=7)
            m.cyl("LogEnds", (x, y, -1.75 + z), (x, y, -1.7 + z), r * 0.8, seg=7)
    return m


def picnic():
    m = prop("PicnicTable", Plank=(PLANK, "Wall"))
    for i in range(4):
        m.box("Plank", (0, 3, -1.5 + i), (8, 0.35, 0.92))
    for s in (-1, 1):
        for k in (0, 1):
            m.box("Plank", (0, 1.7, s * (3.2 + k * 0.9)), (8, 0.3, 0.84))
        m.beam("Trim", (s * 2.8, 0, -2.8), (s * 2.8, 3, -1), 0.4, 0.6)
        m.beam("Trim", (s * 2.8, 0, 2.8), (s * 2.8, 3, 1), 0.4, 0.6)
        m.box("Trim", (s * 2.8, 1.35, 0), (0.4, 0.4, 8))
        m.box("Trim", (s * 2.8, 2.7, 0), (0.4, 0.35, 3.8))
    return m


def canoe_rack():
    """Two canoes on a log rack, 18 long."""
    m = prop("CanoeRack", Red=(rgb(190, 66, 56), "Accent"), Green=(rgb(60, 118, 98), "Accent"), Inside=(PLANK, "Wall"))
    for x in (-5, 5):
        for z in (-2.4, 2.4):
            m.cyl("Trim", (x, 0, z), (x, 6.2, z), 0.35, seg=8)
        for y in (1.4, 4.6):
            m.cyl("Body", (x, y, -3), (x, y, 3), 0.32, seg=8)

    def canoe(key, y, length=17):
        rings_out, n = [], 11
        for i in range(n):
            t = i / (n - 1) * 2 - 1
            wide = max(0.06, (1 - t * t) ** 0.7)
            up = 0.9 * abs(t) ** 4
            ring = []
            for k in range(7):  # gunwale, around the hull, gunwale
                a = math.pi * k / 6
                ring.append((t * length / 2, y + 1.7 + up - 1.7 * math.sin(a) * (0.55 + 0.45 * wide), -1.45 * wide * math.cos(a)))
            rings_out.append(ring)
        m.loft(key, rings_out)
        for s in (-1, 1):
            m.tube("Inside", [(r[0][0], r[0][1] + 0.05, s * abs(r[0][2])) for r in rings_out], 0.14, 5)
        for x in (-4, 0.5, 4.5):
            m.box("Inside", (x, y + 1.72, 0), (0.7, 0.14, 2.3))

    canoe("Red", 1.75)
    canoe("Green", 4.95)
    return m


def pier():
    """A stretch of timber pier, 16 long (z) and 14 wide; its deck is at y 0, its piles go 14 down."""
    m = prop("TimberPier", Plank=(PLANK, "Wall"))
    for i in range(12):
        m.box("Plank", (0, -0.5, -8 + 16 * (i + 0.5) / 12), (14, 0.5, 1.22))
    for x in (-5.4, 0, 5.4):
        m.box("Trim", (x, -1.4, 0), (0.8, 0.9, 16))
    for x in (-6.6, 6.6):
        m.cyl("Body", (x, -14, -4), (x, 2.6, -4), 0.75, 0.66, 9)
        m.cyl("LogEnds", (x, 2.6, -4), (x, 2.65, -4), 0.5, seg=9)
        m.lathe("LogEnds", (x, 1.4, -4), [(0.78, 0), (0.9, 0.2), (0.78, 0.4)], 9)
    m.box("Trim", (0, -2.2, -4), (14.4, 0.9, 0.9))
    return m


def signpost():
    """A finger post: three boards (Board1-3) on a log, 10 tall."""
    m = prop("TrailSign", Stone=(STONE, "Concrete"), Board1=(rgb(52, 92, 80), "Accent"), Board2=(rgb(140, 78, 58), "Accent"), Board3=(rgb(58, 84, 112), "Accent"))
    m.box("Stone", (0, 0, 0), (2.4, 0.8, 2.4), taper=0.8)
    m.cyl("Body", (0, 0.5, 0), (0, 10, 0), 0.5, 0.42, 9)
    m.lathe("Trim", (0, 10, 0), [(0.7, 0), (0.1, 0.9)], 9)
    for i, (y, s) in enumerate(((8, 1), (6.3, -1), (4.6, 1))):
        plan = [(-1.2 * s, y), (5.4 * s, y), (6.2 * s, y + 0.7), (5.4 * s, y + 1.4), (-1.2 * s, y + 1.4)]
        m.prism(f"Board{i + 1}", plan, -0.75, -0.45, "z")
    return m


def deck_chair():
    """An Adirondack chair."""
    m = prop("DeckChair", Paint=(rgb(206, 88, 70), "Accent"))
    for i in range(5):
        x = (i - 2) * 0.56
        with m.at(move(x, 1.1, 0.9) @ turn_x(18)):
            m.box("Paint", (0, 0, 0), (0.5, 3.6 - 0.28 * abs(i - 2), 0.18))
    for i in range(5):
        m.box("Paint", (0, 1.45 - i * 0.1, -1.4 + (4 - i) * 0.5), (2.8, 0.16, 0.44))
    for s in (-1, 1):
        m.box("Paint", (s * 1.7, 2.3, -0.4), (0.75, 0.18, 3))
        m.box("Trim", (s * 1.6, 0, -1.5), (0.35, 2.3, 0.5))
        m.box("Trim", (s * 1.6, 0, 0.9), (0.35, 2.3, 0.5))
        m.beam("Trim", (s * 1.35, 1.35, -1.6), (s * 1.35, 0.5, 1.5), 0.25, 0.5)
    return m


def hearth():
    """The lodge's fireplace, 16 wide and 17 tall, its fire lit."""
    m = prop("StoneHearth", Stone=(STONE, "Concrete"), StoneDark=(STONE_DARK, "Concrete"), Ash=(DARK, "Concrete"), Flame=(rgb(255, 150, 50), "Headlight"), FlameCore=(rgb(255, 214, 110), "Headlight"))
    for s in (-1, 1):
        with m.at(move(s * 6, 0, 0)):
            stones(m, 4, 5, 0.8, 7.4, 71 + s)
    with m.at(move(0, 0, 0)):
        stones(m, 16, 5, 7.4, 9.4, 75)
    with m.at(move(0, 0, 0.8)):
        stones(m, 11, 3.4, 10.4, 17, 77)
    m.box("Ash", (0, 0.8, 2.1), (8, 6.6, 0.8))
    m.box("StoneDark", (0, 0, -1.2), (18, 0.8, 8))
    log(m, (-9, 9.9, -1.2), (9, 9.9, -1.2), 0.8)
    m.box("Trim", (0, 9.4, 0), (17, 1, 5.4))
    for x in (-1.4, 0, 1.4):
        m.cyl("Trim", (x - 1.6, 1.3 + 0.3 * abs(x), 0), (x + 1.6, 1.3, -0.4), 0.42, seg=8)
    for i, x in enumerate((-2, -1, 0, 1, 2)):
        h = (2.2, 3.4, 4.2, 3.2, 2)[i]
        m.lathe("Flame", (x, 1.4, 0), [(0.5, 0), (0.75, h * 0.25), (0.35, h * 0.65), (0.04, h)], 7)
        m.lathe("FlameCore", (x, 1.4, -0.45), [(0.3, 0), (0.42, h * 0.15), (0.04, h * 0.6)], 6)
    # an antler over the mantel
    m.box("Trim", (0, 12, -1.15), (2.6, 3, 0.4), taper=0.7)
    for s in (-1, 1):
        m.tube("LogEnds", [(s * 0.4, 13.4, -1.5), (s * 1.8, 14, -1.9), (s * 2.9, 15.2, -2), (s * 3, 16.4, -1.8)], 0.17, 6)
        m.tube("LogEnds", [(s * 1.8, 14, -1.9), (s * 1.9, 15.4, -2.2)], 0.13, 6)
        m.tube("LogEnds", [(s * 2.7, 14.9, -2), (s * 3.9, 15.6, -2.2)], 0.12, 6)
    return m


def store_shelf():
    """A shelf of dry goods, 10 x 8 x 2.4."""
    m = prop("StoreShelf", Plank=(PLANK, "Wall"), Red=(rgb(196, 76, 62), "Accent"), Blue=(rgb(70, 112, 150), "Accent"), Cream=(CREAM, "Accent"), Green=(rgb(88, 140, 92), "Accent"))
    rng = random.Random(12)
    m.box("Plank", (0, 0, 1), (10, 8, 0.3))
    for s in (-1, 1):
        m.box("Trim", (s * 4.9, 0, 0), (0.4, 8.2, 2.4))
    for y in (0.3, 2.2, 4.1, 6):
        m.box("Trim", (0, y, 0), (9.6, 0.25, 2.2))
        x = -4.3
        while x < 4.2:
            key, w = rng.choice(("Red", "Blue", "Cream", "Green")), rng.uniform(0.6, 1.2)
            if rng.random() < 0.45:
                m.lathe(key, (x + w / 2, y + 0.25, -0.1), [(w * 0.4, 0), (w * 0.42, 0.9), (w * 0.28, 1.1), (w * 0.3, 1.3)], 9)
            else:
                m.box(key, (x + w / 2, y + 0.25, 0), (w * 0.9, rng.uniform(0.8, 1.45), 1.5))
            x += w + 0.12
    return m


# --- the forest -------------------------------------------------------------------------------------


def flora(name, trunk=TRUNK, leaves=PINE, shade=PINE_SHADE):
    m = Model(name)
    m.mat("Trunk", trunk, "Wall", angle=50)
    m.mat("Leaves", leaves, "Accent", angle=20)
    m.mat("LeavesShade", shade, "Accent", angle=20)
    return m


def skirt(m, key, y, r, h, n, rng, lean=(0, 0)):
    """One tier of a conifer: a star-edged cone whose points droop."""
    turn = rng.uniform(0, 1)
    rim, under = [], []
    for k in range(n * 2):
        a = math.tau * (k + turn) / (n * 2)
        q = r * (rng.uniform(0.94, 1.08) if k % 2 == 0 else 0.74)
        rim.append((lean[0] + q * math.cos(a), y - (r * 0.17 if k % 2 == 0 else 0), lean[1] + q * math.sin(a)))
        under.append((lean[0] + r * 0.4 * math.cos(a), y + r * 0.16, lean[1] + r * 0.4 * math.sin(a)))
    c = n * 2
    pts = rim + under + [(lean[0], y + h, lean[1]), (lean[0], y + r * 0.16, lean[1])]
    faces = []
    for k in range(c):
        j = (k + 1) % c
        faces += [(k, j, 2 * c), (c + k, c + j, j, k), (c + j, c + k, 2 * c + 1)]
    m.add(key, pts, faces)


def fir(name, height, spread, tiers, seed, bare=0.14):
    """A tall fir: ragged tiers in two greens on a straight, bare-footed trunk."""
    m = flora(name)
    rng = random.Random(seed)
    r = height * 0.026 + 0.35
    m.lathe("Trunk", (0, 0, 0), [(r * 1.9, -0.6), (r * 1.25, 1.2), (r, 3.4), (r * 0.55, height * 0.6)], 9)
    for i in range(4):  # roots
        a = math.tau * i / 4 + 0.5
        m.cyl("Trunk", (0, 1, 0), (r * 3 * math.cos(a), -0.4, r * 3 * math.sin(a)), r * 0.5, r * 0.2, 6)
    foot = height * bare
    step = (height - foot) / (tiers + 0.75)
    for i in range(tiers):
        t = i / (tiers - 1)
        skirt(m, "LeavesShade" if i % 2 == 0 else "Leaves", foot + i * step, spread * (1 - 0.78 * t ** 1.1), step * 1.9, 8 if i < tiers / 2 else 7, rng, (rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2)))
    return m


def clump(m, key, at, r, squash, rng, seg=9):
    """A soft, slightly lumpy ball of leaves."""
    rings = []
    for k in range(1, 6):
        a = math.pi * k / 6
        rings.append([(at[0] + r * math.sin(a) * rng.uniform(0.9, 1.08) * math.cos(math.tau * (i + k / 2) / seg), at[1] - r * squash * math.cos(a),
                       at[2] + r * math.sin(a) * rng.uniform(0.9, 1.08) * math.sin(math.tau * (i + k / 2) / seg)) for i in range(seg)])
    m.loft(key, rings)


def birch():
    """A pale-barked birch in gold-green leaf, 27 tall."""
    m = flora("TreeBirch", rgb(232, 226, 214), rgb(168, 190, 84), rgb(132, 164, 74))
    m.mat("Bark", rgb(74, 66, 64), "Wall")
    rng = random.Random(14)
    m.batches["Leaves"]["angle"] = m.batches["LeavesShade"]["angle"] = 60
    for lean, h in (((0.9, 0.2), 17), ((-2.2, 1.2), 14)):
        a, b = (lean[0] * 0.2, -0.5, lean[1] * 0.2), (lean[0] * 1.6, h, lean[1] * 1.6)
        m.cyl("Trunk", a, b, 0.62, 0.32, 9)
        for k in range(5):
            t = 0.12 + k * 0.16 + rng.uniform(-0.03, 0.03)
            p = [q + (s - q) * t for q, s in zip(a, b)]
            m.cyl("Bark", (p[0], p[1], p[2]), (p[0] + lean[0] * 0.02, p[1] + 0.22, p[2]), 0.63 - 0.3 * t, seg=9)
    for at, r, sq, key in (((1.4, 14, 0.3), 4.4, 0.95, "LeavesShade"), ((-3.2, 14.6, 1.6), 3.9, 1, "Leaves"), ((1.2, 18.8, 0.4), 4.2, 1.05, "Leaves"), ((-1, 16.4, -2.4), 3.4, 1, "LeavesShade"), ((0.8, 23.2, 0.4), 2.9, 1.15, "Leaves")):
        clump(m, key, at, r, sq, rng)
    return m


def fern():
    """A fern, 6 across."""
    m = Model("Fern")
    m.mat("Leaves", FERN, "Accent", angle=40)
    rng = random.Random(3)
    for i in range(9):
        a, long = math.tau * i / 9 + rng.uniform(-0.15, 0.15), rng.uniform(2.6, 3.4)
        tall = rng.uniform(1.5, 2.2)
        c, s = math.cos(a), math.sin(a)
        pts = []
        for k in range(6):
            t = k / 5
            r, y = long * t, tall * math.sin(math.pi * min(1, t * 0.82)) * 1.05
            w = 0.62 * math.sin(math.pi * (0.12 + 0.86 * t)) + 0.02
            for e in (-1, 0, 1):
                pts.append((c * r - s * w * e, y - 0.16 * abs(e), s * r + c * w * e))
        n = len(pts)
        pts += [(x, y - 0.1, z) for x, y, z in pts]
        faces = []
        for k in range(5):
            for e in (0, 1):
                q = k * 3 + e
                faces += [(q, q + 1, q + 4, q + 3), (n + q + 3, n + q + 4, n + q + 1, n + q)]
        m.add("Leaves", pts, faces, False)
    return m


def wildflowers(name, petal, heart, seed):
    """A patch of wildflowers, 6 across."""
    m = Model(name)
    m.mat("Leaves", rgb(104, 160, 84), "Accent", angle=60)
    m.mat("Petals", petal, "Accent", angle=60)
    m.mat("Hearts", heart, "Accent", angle=60)
    rng = random.Random(seed)
    for _ in range(13):
        a, r = rng.uniform(0, math.tau), 2.9 * math.sqrt(rng.random())
        x, z, h = r * math.cos(a), r * math.sin(a), rng.uniform(1.1, 2.3)
        m.cyl("Leaves", (x, 0, z), (x, h, z), 0.07, seg=5)
        for k in (-1, 1):
            m.slab("Leaves", [(x, 0.1, z), (x + k * 0.5, 0.6, z + 0.2), (x + k * 0.8, 0.9, z), (x + k * 0.4, 0.5, z - 0.2)], 0.05)
        m.lathe("Petals", (x, h - 0.05, z), [(0.1, 0), (0.48, 0.16), (0.42, 0.24), (0.08, 0.2)], 7)
        m.lathe("Hearts", (x, h + 0.1, z), [(0.2, 0), (0.12, 0.16)], 6)
    return m


def fallen_log():
    """A mossy fallen trunk, 16 long, with mushrooms."""
    m = prop("FallenLog", Leaves=(rgb(112, 152, 78), "Accent"), Caps=(rgb(214, 92, 72), "Accent"), Stalks=(CREAM, "Accent"))
    m.batches["Body"]["color"] = TRUNK
    log(m, (-8, 1.2, 0), (8, 1, 0.8), 1.35)
    log(m, (2, 1.4, 0.4), (4.4, 3.6, -2.2), 0.45)
    rng = random.Random(2)
    for x in (-5, -2.6, 0.2, 5.4):
        m.lathe("Leaves", (x, 2, 0.1 + x * 0.04), [(1.1, 0), (0.9, 0.4), (0.2, 0.62)], 8)
    for _ in range(6):
        x = rng.uniform(-7, 7)
        z, h = -1.6 - rng.uniform(0, 1), rng.uniform(0.5, 1)
        m.cyl("Stalks", (x, 0, z), (x, h, z), 0.14, seg=6)
        m.lathe("Caps", (x, h - 0.05, z), [(0.46, 0), (0.34, 0.26), (0.06, 0.4)], 8)
    return m


def stump():
    m = prop("Stump", Steel=(rgb(176, 184, 192), "Metal"))
    m.batches["Body"]["color"] = TRUNK
    m.lathe("Body", (0, 0, 0), [(2.3, -0.4), (1.7, 0.7), (1.55, 2)], 11)
    m.cyl("LogEnds", (0, 2, 0), (0, 2.06, 0), 1.35, seg=11)
    m.beam("Trim", (0.3, 2.3, 0), (2.8, 4.4, 0.3), 0.24, 0.3)
    m.prism("Steel", [(-0.5, 2), (0.6, 2.2), (0.7, 2.7), (-0.4, 3)], -0.12, 0.12, "z")
    return m


BUILDINGS = [grand_lodge, store, family_cabin, aframe, ranch_cabin, chalet, small_cabin, lookout, gazebo]
PROPS = [gateway, rail_fence, lantern, bench, fire_pit, wood_pile, picnic, canoe_rack, pier, signpost, deck_chair, hearth, store_shelf]
FOREST = [
    lambda: fir("FirGiant", 46, 10.5, 8, 5),
    lambda: fir("FirTall", 34, 7.6, 7, 9, 0.18),
    lambda: fir("FirYoung", 15, 5, 5, 3, 0.08),
    birch,
    fern,
    lambda: wildflowers("FlowersWhite", rgb(250, 248, 240), rgb(244, 196, 70), 4),
    lambda: wildflowers("FlowersPurple", rgb(150, 112, 198), rgb(250, 226, 140), 6),
    fallen_log,
    stump,
]


def main():
    kit.style.reset_scene()
    buildings = [make().finish() for make in BUILDINGS]
    props = [make().finish() for make in PROPS + FOREST]
    if "preview" in sys.argv:
        out = sys.argv[sys.argv.index("preview") + 1]
        for i, r in enumerate(buildings):
            place(r, i * 200, 0, 0)
        for i, r in enumerate(props):
            place(r, (i % 8) * 60, 14 if r.name == "TimberPier" else 0, 600 + (i // 8) * 90, 20)
        for i, r in enumerate(buildings):
            far = 1.7 if i == 0 else (1.0 if i in (1, 4) else (1.1 if i == 7 else 0.82))
            kit.shoot(out, f"b{i}_{r.name}", (i * 200 - 52 * far, 34 * far, -82 * far), (i * 200, 14 if i != 7 else 28, 0), 30, (1100, 750))
        kit.shoot(out, "lodge_back", (80, 50, 110), (0, 12, 0), 28, (1100, 750))
        for row in range(3):
            for half in range(2):
                x = 90 + half * 240
                kit.shoot(out, f"p{row}{half}", (x + 20, 44, 490 + row * 90), (x, 8, 600 + row * 90), 22, (1700, 700))
        kit.reset(buildings + props)
    kit.bundle(buildings, "TimberBuildings")
    kit.bundle(props, "TimberProps")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(kit.style.ART_DIR, "timber.blend"))


if __name__ == "__main__":
    main()
