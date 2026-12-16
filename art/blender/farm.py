"""Farmstead: the barn, farmhouse and everything around them on the south farm road (see kit.py for
the axes and rules; src/tools/Farmstead.luau lays it out).

The barn is hollow and open at both ends, wide enough to drive a van through. Crops come as square
tiles, TILE studs a side, that repeat without a seam (farm_props.py); the windmill's wheel is a model
of its own so the game can turn it.

    blender --background --python art/blender/farm.py                  # export art/export/bundles/Farm*.*
    blender --background --python art/blender/farm.py -- preview <dir> # and render them
"""

import importlib
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402
import timber  # noqa: E402

importlib.reload(kit)
importlib.reload(timber)
from joule import LAMP, faces_round  # noqa: E402
from kit import GLASS, Model, move, place, rgb, turn_y, turn_z  # noqa: E402

BARN_RED = rgb(186, 62, 52)
CREAM = rgb(244, 238, 224)
WHITE = rgb(238, 238, 234)
TIN = rgb(96, 102, 114)
SLATE = rgb(74, 90, 108)
PLANK = rgb(166, 120, 80)
BEAM = rgb(112, 78, 56)
STONE = rgb(160, 154, 146)
STONE_DARK = rgb(130, 126, 122)
IRON = rgb(62, 66, 74)
STEEL = rgb(196, 202, 210)


def new(name, **mats):
    """A model with its batches: key=(color, surface[, bevel[, smooth angle]])."""
    m = Model(name)
    for key, spec in mats.items():
        m.mat(key, *spec)
    return m


def ball(m, key, at, r, seg=12, rings=7):
    """An ellipsoid: `r` is one radius or three."""
    rx, ry, rz = r if isinstance(r, tuple) else (r, r, r)
    profile = [(math.sin(math.pi * i / rings), -math.cos(math.pi * i / rings)) for i in range(rings + 1)]
    with m.at(move(*at) @ Matrix.Diagonal((rx, ry, rz, 1))):
        m.lathe(key, (0, 0, 0), profile, seg, closed=False)


def plank_door(m, x, y, w, h, z, key="Doors"):
    """A sliding door of boards with white trim and X braces, standing off a wall that faces -Z."""
    m.box(key, (x, y, z), (w, h, 0.5))
    n = int(w // 1.6)
    for i in range(1, n):
        m.box("Seams", (x - w / 2 + i * w / n, y + 0.2, z - 0.24), (0.12, h - 0.4, 0.12))
    for yy in (y, y + h * 0.5 - 0.4, y + h - 0.8):
        m.box("Trim", (x, yy, z - 0.35), (w, 0.8, 0.35))
    for s in (-1, 1):
        m.box("Trim", (x + s * (w / 2 - 0.4), y, z - 0.35), (0.8, h, 0.35))
    for y0, y1 in ((y + 0.8, y + h * 0.5 - 0.4), (y + h * 0.5 + 0.4, y + h - 0.8)):
        for s in (-1, 1):
            m.beam("Trim", (x - s * (w / 2 - 0.8), y0, z - 0.33), (x + s * (w / 2 - 0.8), y1, z - 0.33), 0.3, 0.55)


def barn():
    """44 wide, 60 deep, 35 to the ridge. Open front and back (18 x 15), a hayloft down both sides."""
    m = new("FarmBarn", Body=(BARN_RED, "Wall"), BodyBoards=(rgb(168, 54, 46), "Wall"), Trim=(CREAM, "Frame"), Roof=(TIN, "Roof"),
            Seams=(rgb(80, 86, 98), "Roof"), Doors=(rgb(172, 56, 48), "Wall"), Stone=(STONE, "Concrete"),
            Beams=(BEAM, "Wood"), Loft=(PLANK, "Wood"), Frame=(IRON, "Metal"), Windows=(GLASS, "Glass"), WindowsLitA=(GLASS, "Glass"),
            Interior=(rgb(58, 40, 36), "Roof"), Lamp=(LAMP, "Headlight"))
    W, D, eave = 22, 30, 18
    knee, kneeY, ridge = 14.5, 28, 35
    gap, door, t = 9, 15.5, 1.0
    # side walls on a stone footing
    for s in (-1, 1):
        m.box("Body", (s * (W - t / 2), 1.6, 0), (t, eave - 1.6, 2 * D))
        m.box("Stone", (s * (W - 0.3), 0, 0), (1.8, 1.8, 2 * D + 1))
        for i in range(29):
            m.box("BodyBoards", (s * (W + 0.1), 1.8, -D + 2 + i * 2), (0.24, eave - 1.8, 0.4))
    # the ends: piers either side of the way through, and the gable over it
    gable = [(-W, eave), (-knee, kneeY), (0, ridge), (knee, kneeY), (W, eave)]
    for e in (-1, 1):
        z = e * (D - t / 2)
        for s in (-1, 1):
            m.box("Body", (s * (gap + W) / 2, 1.6, z), (W - gap, eave - 1.6, t))
            m.box("Stone", (s * ((gap + W) / 2 + 0.3), 0, z + e * 0.3), (W - gap + 0.6, 1.8, 1.8))
        m.box("Body", (0, door, z), (2 * gap, eave - door, t))
        m.prism("Body", gable, z - t / 2, z + t / 2, "z")
        # board and batten over the gable
        for i in range(-10, 11):
            x = i * 2.0
            top = kneeY + (ridge - kneeY) * (1 - abs(x) / knee) if abs(x) < knee else eave + (kneeY - eave) * (W - abs(x)) / (W - knee)
            foot = door + 0.2 if abs(x) < gap else 1.8
            m.box("BodyBoards", (x, foot, e * (D + 0.1)), (0.4, top - foot - 0.3, 0.24))
    for frame, front in ((move(0, 0, -D), True), (move(0, 0, D) @ turn_y(180), False)):
        with m.at(frame):
            # the way through's frame, the rail and the doors slid open along it
            for s in (-1, 1):
                m.box("Trim", (s * (gap + 0.1), 0, -0.1), (1.1, door + 0.6, 1.5))
                plank_door(m, s * (gap + 6.1), 0.6, 10.4, door - 0.8, -0.95)
            m.box("Trim", (0, door, -0.1), (2 * gap + 1.3, 1.1, 1.5))
            m.box("Frame", (0, door + 0.2, -1.15), (42, 0.4, 0.4))
            for x in (-18, -12.5, 12.5, 18):
                m.box("Frame", (x, door - 0.5, -1.25), (0.5, 1.1, 0.3))
            # the hayloft door, its shutters thrown back
            m.box("Interior", (0, 20, -0.2), (7, 8, 0.3))
            for s in (-1, 1):
                m.box("Trim", (s * 3.8, 19.4, -0.3), (0.8, 9.2, 0.6))
                m.box("Doors", (s * 5.9, 20, -0.4), (3.4, 8, 0.35))
                m.beam("Trim", (s * 5.9 - 1.5, 20.3, -0.65), (s * 5.9 + 1.5, 27.7, -0.65), 0.2, 0.45)
                for y in (20, 27.5):
                    m.box("Trim", (s * 5.9, y, -0.65), (3.4, 0.5, 0.2))
            for y in (19.4, 28):
                m.box("Trim", (0, y, -0.3), (8.4, 0.8, 0.6))
            if front:  # the hoist
                m.beam("Beams", (0, 30.2, 1), (0, 30.2, -5), 0.9)
                m.beam("Beams", (0, 28.6, -0.3), (0, 29.9, -3), 0.5)
                m.cyl("Frame", (0.3, 29.4, -4.3), (-0.3, 29.4, -4.3), 0.65, seg=10)
                m.cyl("Frame", (0, 29, -4.3), (0, 25.4, -4.3), 0.08, seg=5)
                m.box("Frame", (0, 25, -4.3), (0.3, 0.6, 0.7))
            for (x0, y0), (x1, y1) in zip(gable, gable[1:]):  # a white edge along the gable
                m.beam("Trim", (x0, y0 - 0.45, -1.1), (x1, y1 - 0.45, -1.1), 0.5, 1.3)
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.box("Trim", (sx * (W + 0.05), 1.8, sz * (D + 0.05)), (1.3, eave - 1.8, 1.3))
    # the roof: two pitches a side with standing seams, out past the ends
    L, out = D + 2, 1.8
    foot = (W + out, eave - out * (kneeY - eave) / (W - knee))
    for s in (-1, 1):
        for a, b in ((foot, (knee, kneeY)), ((knee, kneeY), (0, ridge))):
            a, b = Vector((*a, 0)), Vector((*b, 0))
            d = (b - a).normalized()
            n = Vector((abs(d.y), abs(d.x), 0))
            m.prism("Roof", [(s * p.x, p.y) for p in (a + n * 0.05, b + n * 0.05, b + n, a + n)], -L, L, "z")
            for i in range(17):
                z = -L + 1 + i * (2 * L - 2) / 16
                p, q = a + n * 1.1, b + n * 1.1
                m.beam("Seams", (s * p.x, p.y, z), (s * q.x, q.y, z), 0.28, 0.35)
        m.box("Trim", (s * (W + out - 0.1), foot[1] - 0.4, 0), (0.4, 1, 2 * L))
    m.box("Roof", (0, ridge + 0.7, 0), (2.4, 0.7, 2 * L + 0.4))
    # a cupola, and a rooster on its weathervane
    with m.at(move(0, ridge, 0)):
        m.box("Trim", (0, 0.2, 0), (6, 1.6, 6))
        m.box("Body", (0, 1.6, 0), (5, 5, 5))
        for _, _, frame in faces_round(m, 5, 5):
            with frame:
                m.box("Interior", (0, 2.6, -0.05), (3, 3, 0.2))
                for k in range(4):
                    m.box("Trim", (0, 2.7 + k * 0.75, -0.2), (3, 0.3, 0.4))
        m.box("Trim", (0, 6.4, 0), (6.2, 0.6, 6.2))
        m.lathe("Roof", (0, 7, 0), [(4.6, 0), (2.4, 1.6), (0.3, 4.4)], 4)
        m.cyl("Frame", (0, 11, 0), (0, 16, 0), 0.16, seg=6)
        m.beam("Frame", (0, 13.4, -2), (0, 13.4, 1.8), 0.2)
        m.prism("Frame", [(-3, 13.5), (-1.9, 14.1), (-1.9, 12.9)], -0.1, 0.1, "x")
        m.prism("Frame", [(1.4, 13.5), (2.8, 14.4), (2.8, 12.6)], -0.1, 0.1, "x")
        m.prism("Frame", [(-0.9, 16), (0.5, 15.9), (1.5, 17.8), (0.6, 17), (-0.4, 17), (-0.7, 18.2), (-1.5, 17.9), (-1.1, 17.2)], -0.12, 0.12, "x")
    for _, length, frame in list(faces_round(m, 2 * W, 2 * D))[2:]:
        with frame:
            for i, x in enumerate((-22, -11, 0, 11, 22)):
                m.window(x, 7.5, 4.4, 4.8, "Trim", "WindowsLitA" if i % 2 else "Windows", z=-0.1)
    # inside: posts and beams, a loft along each side and stalls under it
    for z in (-28, -14, 0, 14, 28):
        for s in (-1, 1):
            m.box("Beams", (s * 11, 0, z), (1, eave + 7, 1))
            m.beam("Beams", (s * 11, 10, z), (s * 14.5, 13.6, z), 0.6)
            m.beam("Beams", (s * 11, 20.5, z), (s * 6.5, eave + 6.6, z), 0.6)
        m.box("Beams", (0, eave + 6.6, z), (30, 1, 1))
    for s in (-1, 1):
        m.box("Loft", (s * 16, 13.8, 0), (10, 0.6, 57))
        m.box("Beams", (s * 11, 13.2, 0), (0.8, 1.2, 57))
        for y in (15.8, 17.2):
            m.box("Beams", (s * 11, y, 0), (0.35, 0.35, 57))
        for z in (-14, 0, 14):
            for y in (0.8, 2.8, 4.8):
                m.box("Loft", (s * 16.2, y, z), (9.2, 1.3, 0.35))
    for z in (-14, 0, 14):  # lanterns along the middle
        m.cyl("Frame", (0, eave + 6.6, z), (0, eave + 3.2, z), 0.08, seg=5)
        m.lathe("Frame", (0, eave + 2, z), [(1.5, 0), (0.5, 1), (0.3, 1.3)], 10)
        m.cyl("Lamp", (0, eave + 1.2, z), (0, eave + 2, z), 0.6, 0.8, 10)
    return m


def clapboard(m, w, d, y0, y1, key="Body"):
    """A solid block with lapped boards on all four sides."""
    m.box(key, (0, y0, 0), (w, y1 - y0, d))
    n = max(1, round((y1 - y0) / 1.25))
    h = (y1 - y0) / n
    for _, length, frame in faces_round(m, w, d):
        with frame:
            a = length / 2 + 0.1
            for i in range(n):
                y = y0 + i * h
                m.hexa(key, [(-a, y, 0.1), (a, y, 0.1), (a, y + h, 0.1), (-a, y + h, 0.1),
                             (-a, y, -0.32), (a, y, -0.32), (a, y + h, -0.08), (-a, y + h, -0.08)])


def rail(m, u0, u1, y, v, along="x"):
    """A porch rail with balusters, from u0 to u1 along an axis, `v` on the other."""
    def p(u, yy):
        return (u, yy, v) if along == "x" else (v, yy, u)

    for yy, t in ((y + 0.7, 0.3), (y + 3.1, 0.45)):
        m.beam("Trim", p(u0, yy), p(u1, yy), t)
    n = max(2, int(abs(u1 - u0) / 0.95))
    for i in range(1, n):
        u = u0 + (u1 - u0) * i / n
        m.beam("Trim", p(u, y + 0.7), p(u, y + 3), 0.2)


def farmhouse():
    """Two floors of white clapboard (36 x 26) with a kitchen wing at -X, and a porch across the
    front and down the +X side."""
    m = new("FarmHouse", Body=(WHITE, "Wall"), Trim=(rgb(250, 248, 240), "Frame"), Plank=(WHITE, "Wall"), Roof=(SLATE, "Roof"), Stone=(STONE, "Concrete"),
            StoneDark=(STONE_DARK, "Concrete"), Sash=(CREAM, "Frame"), Door=(rgb(190, 66, 54), "Accent"), Shutters=(rgb(62, 104, 92), "Accent"),
            Deck=(rgb(170, 128, 92), "Wood"), Frame=(IRON, "Metal"), Windows=(GLASS, "Glass"), WindowsLitA=(GLASS, "Glass"), WindowsLitB=(GLASS, "Glass"),
            Lamp=(LAMP, "Headlight"), Cushion=(rgb(214, 120, 84), "Accent"))
    timber.planting(m, rgb(238, 120, 130))
    w, d, base, eave = 36, 26, 2, 22
    win = timber.window
    with m.at(move(0, 0, 4)):
        m.box("Stone", (0, 0, 0), (w + 0.8, base, d + 0.8))
        clapboard(m, w, d, base, eave)
        m.box("Trim", (0, 11.6, 0), (w + 1, 0.8, d + 1))
        for sx in (-1, 1):
            for sz in (-1, 1):
                m.box("Trim", (sx * w / 2, base, sz * d / 2), (1.3, eave - base, 1.3))
        m.box("Trim", (0, eave - 0.9, 0), (w + 1, 0.9, d + 1))
        timber.roof(m, w, d, eave, 10.5, over=2.2, courses=7, battens=False)
        with m.at(move(0, 0, -d / 2 + 3)):  # a gable in the middle of the front
            m.box("Body", (0, eave - 1, 0), (12, 3, 6.6))
            timber.roof(m, 12, 13, eave + 2, 6, over=1.5, courses=4, along="z", battens=False)
        frames = {side: frame for side, _, frame in faces_round(m, w, d)}
        with frames["front"]:
            for x, g in ((-12, "WindowsLitA"), (0, "Windows"), (12, "WindowsLitB")):
                win(m, x, 14, 4.4, 5.2, g, shutters="Shutters", z=0.1)
            for x, g in ((-12, "WindowsLitB"), (11, "WindowsLitA")):
                win(m, x, 4.4, 5, 5.4, g, shutters="Shutters", z=0.1)
            m.box("Trim", (0, base, -0.3), (6.2, 9.4, 0.9))
            m.box("Door", (0, base, -0.6), (4.2, 7.8, 0.9))
            for sx in (-1, 1):
                m.box("Windows", (sx * 0.9, base + 4.4, -0.75), (1.3, 2.6, 0.8))
                m.box("Trim", (sx * 0.95, base + 0.8, -0.72), (1.4, 2.8, 0.8))
            m.box("WindowsLitA", (0, base + 8.1, -0.65), (4.2, 0.9, 0.7))
            ball(m, "Frame", (1.6, base + 3.9, -1.25), 0.22, 8, 4)
        with m.at(move(0, 0, -d / 2 - 3.5)):
            win(m, 0, eave + 1.4, 3, 3.4, "WindowsLitA", z=0.1)
        with frames["back"]:
            for x, g in ((-12, "WindowsLitA"), (0, "WindowsLitB"), (12, "Windows")):
                win(m, x, 14, 4.4, 5.2, g, z=0.1)
                win(m, x, 4.4, 4.4, 5.2, "Windows", z=0.1)
        with frames["right"]:
            for x, g in ((-6, "Windows"), (6, "WindowsLitB")):
                win(m, x, 14, 4, 5.2, g, shutters="Shutters", z=0.1)
                win(m, x, 4.4, 4, 5.2, g, shutters="Shutters", z=0.1)
        with frames["left"]:
            for x, g in ((-7, "WindowsLitA"), (7, "Windows")):
                win(m, x, 14.6, 4, 4.8, g, z=0.1)
        with m.at(move(-w / 2 - 8, 0, 3)):  # the kitchen wing, with the chimney at its end
            m.box("Stone", (0, 0, 0), (16.8, base, 18.8))
            clapboard(m, 16, 18, base, 11.4)
            m.box("Trim", (0, 10.7, 0), (17, 0.7, 19))
            for sz in (-1, 1):
                m.box("Trim", (-8, base, sz * 9), (1.2, 9, 1.2))
            timber.roof(m, 16, 18, 11.4, 6, over=1.8, courses=5, battens=False)
            for side, _, frame in faces_round(m, 16, 18):
                if side in ("front", "back"):
                    with frame:
                        win(m, 0, 4.4, 6, 4.4, "WindowsLitB", bars=2, z=0.1, box=side == "front")
            timber.chimney(m, -9.6, 0, 3.4, 5, 23, seed=4, shoulder=9)
    # the porch: deck, posts and rails under a shingled lean-to, round the +X side too
    f, side, deep, deck = -9, w / 2, 8.5, base
    far = side + deep
    m.box("Deck", (deep / 2, deck - 0.5, f - deep / 2), (w + deep, 0.5, deep))
    m.box("Deck", (side + deep / 2, deck - 0.5, 4), (deep, 0.5, d))
    for x in range(-17, 27, 2):
        m.box("Trim", (x, 0, f - deep + 0.3), (0.9, deck - 0.5, 0.3))
    for z in range(-16, 18, 2):
        m.box("Trim", (far - 0.3, 0, z), (0.3, deck - 0.5, 0.9))
    front = f - deep + 0.6
    for x, z in [(x, front) for x in (-17.4, -8.5, -3.6, 3.6, 12, far - 0.6)] + [(far - 0.6, z) for z in (-8.5, 1, 9, 16.4)]:
        m.box("Trim", (x, deck, z), (0.8, 8.6, 0.8))
        m.box("Trim", (x, deck, z), (1.2, 1, 1.2))
        m.box("Trim", (x, 9.8, z), (1.3, 0.6, 1.3))
    rail(m, -17.4, -3.6, deck, front)
    rail(m, 3.6, far - 0.6, deck, front)
    rail(m, front, 16.4, deck, far - 0.6, "z")
    rail(m, side, far - 0.6, deck, 16.6)
    rail(m, front, f, deck, -17.6, "z")
    x0, x1, zf, back, hi, lo = -side - 0.8, far + 0.8, f - deep - 0.8, 17.6, 13.4, 10.5
    for k in range(4):
        a, b = k / 4, (k + 1) / 4 + 0.02
        za, zb = f + (zf - f) * a, f + (zf - f) * b
        ya, yb = hi + (lo - hi) * a, hi + (lo - hi) * b
        xa, xb = side + (x1 - side) * a, side + (x1 - side) * b
        m.hexa("Roof", [(x0, ya, za), (xa, ya, za), (xb, yb, zb), (x0, yb, zb), (x0, ya + 0.35, za), (xa, ya + 0.35, za), (xb, yb + 0.7, zb), (x0, yb + 0.7, zb)])
        m.hexa("Roof", [(xa, ya, back), (xa, ya, za), (xb, yb, zb), (xb, yb, back), (xa, ya + 0.35, back), (xa, ya + 0.35, za), (xb, yb + 0.7, zb), (xb, yb + 0.7, back)])
    m.box("Trim", ((x0 + x1) / 2, 9.9, zf + 0.5), (x1 - x0, 0.9, 0.5))
    m.box("Trim", (x1 - 0.5, 9.9, (zf + back) / 2), (0.5, 0.9, back - zf))
    for i in range(3):  # steps
        m.box("Deck", (0, 0, f - deep - 0.9 - (2 - i) * 1.3), (6.6, (i + 1) * 0.5, 1.5))
    for s in (-1, 1):
        m.box("StoneDark", (s * 3.9, 0, f - deep - 2.2), (0.8, 1.9, 4))
    rng = random.Random(3)
    for x in [-16 + i * 1.9 for i in range(6)] + [6 + i * 1.9 for i in range(10)]:
        z = f - deep - 1.5 + rng.uniform(-0.3, 0.3)
        m.lathe("Leaves", (x, -0.1, z), [(0.6, 0), (1.25, 0.9), (0.9, 1.8), (0.1, 2.2)], 7)
        for _ in range(3):
            a = rng.uniform(0, math.tau)
            ball(m, "Flowers", (x + math.cos(a) * 0.8, 1.6 + rng.uniform(-0.2, 0.5), z + math.sin(a) * 0.8 - 0.2), 0.32, 6, 4)
    # a porch lamp and two rocking chairs
    m.cyl("Frame", (0, 11, -13.4), (0, 10, -13.4), 0.1, seg=5)
    m.lathe("Lamp", (0, 9, -13.4), [(0.35, 0), (0.6, 0.5), (0.35, 1)], 8)
    for x in (8, 14):
        with m.at(move(x, deck, -12.6)):
            m.box("Deck", (0, 1.5, 0), (2.4, 0.3, 2.2))
            m.box("Cushion", (0, 1.8, -0.1), (2, 0.3, 1.8))
            m.slab("Deck", [(-1.2, 1.7, 1), (1.2, 1.7, 1), (1.2, 4.8, 1.9), (-1.2, 4.8, 1.9)], 0.25)
            for s in (-1, 1):
                m.beam("Deck", (s * 1.1, 2.9, -1.1), (s * 1.1, 2.9, 1.3), 0.3)
                m.beam("Deck", (s * 1.1, 0.2, -0.9), (s * 1.1, 2.9, -0.9), 0.25)
                m.beam("Deck", (s * 1.1, 0.2, 0.9), (s * 1.1, 1.7, 0.9), 0.25)
                m.tube("Deck", [(s * 1.1, 0.45, -1.8), (s * 1.1, 0.12, -0.7), (s * 1.1, 0.12, 0.8), (s * 1.1, 0.5, 2)], 0.14, 5)
    return m


def silo():
    """A tall ribbed steel silo with a red dome and a caged ladder: 15 across, 50 high."""
    m = new("FarmSilo", Body=(STEEL, "Metal"), BodyRibs=(rgb(178, 186, 196), "Metal"), Roof=(BARN_RED, "Roof"), Stone=(STONE, "Concrete"), Frame=(IRON, "Metal"))
    m.lathe("Stone", (0, 0, 0), [(8.2, 0), (8.2, 1.4), (7.8, 1.8)], 28)
    m.lathe("Body", (0, 1.6, 0), [(7.2, 0), (7.2, 38)], 28)
    for k in range(13):
        m.lathe("BodyRibs", (0, 3 + k * 2.9, 0), [(7.1, 0), (7.45, 0.15), (7.45, 0.45), (7.1, 0.6)], 28, closed=False)
    m.lathe("Roof", (0, 39.4, 0), [(7.9, 0), (7.9, 0.6), (7.4, 2.6), (6, 4.8), (3.8, 6.6), (1.4, 7.5), (1.3, 8.6), (1.9, 8.7), (0.2, 9.8)], 28)
    for k in range(8):
        a = math.tau * k / 8
        m.tube("Roof", [(r * math.cos(a), 39.5 + y, r * math.sin(a)) for r, y in ((7.95, 0.6), (7.45, 2.65), (6.05, 4.9), (3.85, 6.7), (1.4, 7.6))], 0.16, 5)
    for x in (-0.9, 0.9):
        m.cyl("Frame", (x, 2, -8), (x, 41, -8), 0.13, seg=6)
    for k in range(27):
        m.cyl("Frame", (-0.9, 2.6 + k * 1.4, -8), (0.9, 2.6 + k * 1.4, -8), 0.09, seg=5)
    for k in range(9):
        y = 10 + k * 3.6
        m.tube("Frame", [(1.4 * math.cos(math.pi * i / 6), y, -8 - 1.5 * math.sin(math.pi * i / 6)) for i in range(7)], 0.08, 5)
    for a in (0.2, 0.5, 0.8):
        x, z = 1.4 * math.cos(math.pi * a), -8 - 1.5 * math.sin(math.pi * a)
        m.cyl("Frame", (x, 10, z), (x, 39, z), 0.07, seg=5)
    return m


def grain_bin():
    """A squat grain bin under a cone roof: 18 across, 22 high."""
    m = new("GrainBin", Body=(STEEL, "Metal"), BodyRibs=(rgb(178, 186, 196), "Metal"), Roof=(rgb(214, 220, 226), "Metal"), Stone=(STONE, "Concrete"),
            Frame=(IRON, "Metal"), Door=(BARN_RED, "Accent"))
    m.lathe("Stone", (0, 0, 0), [(9.8, 0), (9.8, 1)], 28)
    m.lathe("Body", (0, 1, 0), [(9, 0), (9, 14)], 28)
    for k in range(7):
        m.lathe("BodyRibs", (0, 1.8 + k * 1.95, 0), [(8.9, 0), (9.25, 0.15), (9.25, 0.4), (8.9, 0.55)], 28, closed=False)
    m.lathe("Roof", (0, 15, 0), [(9.7, 0), (9.7, 0.4), (1.7, 5.4), (1.7, 6.2), (2.1, 6.3), (0.2, 7.2)], 28)
    for k in range(14):
        a = math.tau * k / 14
        m.beam("BodyRibs", (9.5 * math.cos(a), 15.6, 9.5 * math.sin(a)), (1.8 * math.cos(a), 20.5, 1.8 * math.sin(a)), 0.25)
    m.box("Frame", (0, 1, -9), (4.4, 7.4, 0.8))
    m.box("Door", (0, 1.4, -9.2), (3.6, 6.6, 0.7))
    m.box("Frame", (1.2, 4.2, -9.65), (0.3, 1, 0.3))
    # the chute a truck is filled by
    m.cyl("Frame", (6.5, 14, -6), (12, 7, -10.5), 0.6, seg=8)
    m.lathe("Frame", (12, 5.6, -10.5), [(0.95, 0), (0.6, 1.6)], 8)
    m.beam("Frame", (11, 0, -9.6), (11, 8.2, -9.6), 0.4)
    return m


def windmill():
    """The tower of a wind pump; its wheel (WindmillWheel) goes at (0, 34, -2.4)."""
    m = new("WindmillTower", Body=(rgb(222, 224, 226), "Metal"), Frame=(IRON, "Metal"), Red=(BARN_RED, "Accent"), Stone=(STONE, "Concrete"), Deck=(PLANK, "Wood"))
    top, b, t = 32, 5, 0.9

    def at(y, c):
        r = b + (t - b) * y / top
        return (c[0] * r, y, c[1] * r)

    corners = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    for c in corners:
        m.box("Stone", (c[0] * b, 0, c[1] * b), (1.8, 0.8, 1.8))
        m.beam("Body", at(0.4, c), at(top, c), 0.5)
    levels = [0.8, 7.5, 13.8, 19.6, 24.8, 29]
    for c, e in zip(corners, corners[1:] + corners[:1]):
        for y0, y1 in zip(levels, levels[1:]):
            m.beam("Body", at(y1, c), at(y1, e), 0.28)
            m.beam("Body", at(y0, c), at(y1, e), 0.18)
            m.beam("Body", at(y0, e), at(y1, c), 0.18)
    m.box("Deck", (0, 29, 0), (4.6, 0.4, 4.6))
    m.box("Frame", (0, 32, 0), (1.2, 1, 1.2))
    m.box("Red", (0, 33, 0.2), (1.8, 2, 3.4))
    m.beam("Frame", (0, 34, 1.5), (0, 34, 8), 0.3)
    m.prism("Red", [(5.2, 34.2), (9.4, 36.2), (9.4, 31.8), (5.2, 33.8)], -0.1, 0.1, "x")
    m.cyl("Frame", (0, 0, 0), (0, 32, 0), 0.16, seg=6)
    m.lathe("Frame", (0, 0, 0), [(0.8, 0), (0.6, 3), (0.8, 3.2), (0.2, 4)], 8)
    m.cyl("Frame", (0, 2.6, 0), (0, 2.2, -2.4), 0.25, seg=6)
    return m


def wheel():
    """The windmill's wheel, turning about z with its middle at the origin."""
    m = new("WindmillWheel", Body=(rgb(232, 234, 236), "Metal"), Frame=(IRON, "Metal"), Red=(BARN_RED, "Accent"))
    n = 16
    for i in range(n):
        with m.at(turn_z(360 * i / n)):
            m.slab("Red" if i % 4 == 0 else "Body", [(-0.55, 2.6, -0.18), (0.55, 2.6, 0.18), (1.25, 7.2, 0.35), (-1.25, 7.2, -0.35)], 0.12)
    for r in (3.2, 6.4):
        m.tube("Frame", [(r * math.cos(math.tau * i / 24), r * math.sin(math.tau * i / 24), 0.35) for i in range(24)], 0.1, 5, loop=True)
    for i in range(4):
        with m.at(turn_z(45 + 90 * i)):
            m.beam("Frame", (0, 0, 0.2), (0, 6.4, 0.35), 0.2)
    m.cyl("Frame", (0, 0, -0.5), (0, 0, 1.6), 0.75, seg=10)
    return m


def coop():
    """A henhouse on legs (14 x 10) with a ramp, and nest boxes on its +X side."""
    yellow = rgb(232, 178, 84)
    m = new("ChickenCoop", Body=(yellow, "Wall"), BodyBoards=(rgb(214, 158, 70), "Wall"), Trim=(CREAM, "Frame"), Plank=(yellow, "Wall"),
            Roof=(BARN_RED, "Roof"), Legs=(BEAM, "Wood"), Interior=(rgb(58, 42, 36), "Roof"), Windows=(GLASS, "Glass"))
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.box("Legs", (sx * 6, 0, sz * 4), (0.9, 2.6, 0.9))
    m.box("Legs", (0, 2.2, 0), (14.4, 0.6, 10.4))
    m.box("Body", (0, 2.8, 0), (14, 6.4, 10))
    for side, length, frame in faces_round(m, 14, 10):
        with frame:
            for i in range(int(length // 1.4)):
                m.box("BodyBoards", (-length / 2 + 0.7 + i * 1.4, 2.8, -0.08), (0.22, 6.4, 0.2))
            for s in (-1, 1):
                m.box("Trim", (s * length / 2, 2.8, 0), (0.8, 6.4, 0.8))
            if side == "front":
                m.box("Trim", (-3, 2.8, -0.25), (3.6, 4.2, 0.5))
                m.box("Interior", (-3, 3, -0.35), (2.6, 3.4, 0.5))
                m.slab("Legs", [(-4.2, 2.9, -0.3), (-1.8, 2.9, -0.3), (-1.8, 0.1, -6), (-4.2, 0.1, -6)], 0.25)
                for k in range(6):
                    u = (k + 0.5) / 6
                    m.box("Trim", (-3, 2.95 - u * 2.8, -0.3 - u * 5.7), (2.2, 0.22, 0.3))
                m.window(3, 4.6, 3.4, 2.8, z=-0.15)
            elif side == "right":
                m.box("Body", (0, 4, -1.4), (8, 2.4, 2.8))
                m.slab("Roof", [(-4.4, 7.2, 0), (4.4, 7.2, 0), (4.4, 6.4, -3.2), (-4.4, 6.4, -3.2)], 0.35)
                for x in (-2.7, 0, 2.7):
                    m.box("Trim", (x, 4.3, -2.85), (2.1, 1.5, 0.2))
    timber.roof(m, 14, 10, 9.2, 4, over=1.4, courses=4, battens=False)
    return m


BUILDINGS = [barn, farmhouse, silo, grain_bin, windmill, wheel, coop]


def main():
    import farm_props  # (it uses the helpers above)
    kit.style.reset_scene()
    buildings = [make().finish() for make in BUILDINGS]
    props = [make().finish() for make in farm_props.PROPS]
    if "preview" in sys.argv:
        out = sys.argv[sys.argv.index("preview") + 1]
        for i, r in enumerate(buildings):
            place(r, i * 150, 34 if r.name == "WindmillWheel" else 0, 0, 25)
        for i, r in enumerate(props):
            place(r, (i % 6) * 34, 0, 600 + (i // 6) * 60, 35 if i < 16 else 0)
        kit.shoot(out, "barn", (-10, 34, -100), (0, 17, 0), 30, (1100, 800))
        kit.shoot(out, "house", (150, 26, -82), (150, 13, 0), 30, (1100, 800))
        kit.shoot(out, "house2", (225, 34, -50), (150, 13, 0), 30, (1100, 800))
        kit.shoot(out, "others", (600, 60, -330), (600, 20, 0), 24, (1700, 800))
        for row in range(4):
            kit.shoot(out, f"p{row}", (85, 30, 490 + row * 60), (85, 4, 600 + row * 60), 18, (1700, 700))
        kit.reset(buildings + props)
    kit.bundle(buildings, "FarmBuildings")
    kit.bundle(props, "FarmProps")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(kit.style.ART_DIR, "farm.blend"))


if __name__ == "__main__":
    sys.modules["farm"] = sys.modules["__main__"]
    main()
