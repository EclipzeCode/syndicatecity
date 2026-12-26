"""The compounds south of Slackwater (see Slackwater Plan.md, step 4): walled lots somebody owns.

    FortWall, FortPost, FortGate, FortLeaf   concrete panels under wire, and a gate that slides
    FortHouse     one owner's: a dark concrete villa with a timber top floor hung over its door
    FortHall      a syndicate's: an old boiler house in black brick, buttressed, with a round window in its gable
    FortGarage    two bays with roller doors
    FortTower     the lookout; FortVault, the vault: each goes up when it's bought
    FortFlag      a pole whose Cloth takes the syndicate's color
    FortGuard     the gatehouse everyone shares when the lots are taken: two doors
    FortYard      a container and what's come out of it

Buildings face -Z, their door in the middle of the front.

    blender --background --python art/blender/slackforts.py                      (writes SlackForts.fbx)
    blender --background --python art/blender/slackforts.py -- preview <folder> [only fort_house]
"""

import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from finekit import build, rgb, rounded  # noqa: E402
from kit import move, turn_x, turn_y, turn_z  # noqa: E402,F401
from slackkit import ASH, DEEP, INK, IRON, RUST, SOOT, Slack  # noqa: E402

CONCRETE, DARK, PIT = rgb(112, 113, 120), rgb(70, 71, 80), rgb(48, 49, 57)
TIMBER, BRASS, OLIVE = rgb(108, 80, 62), rgb(196, 158, 92), rgb(84, 92, 78)
HAZARD, BRICK, MORTAR = rgb(206, 160, 64), rgb(70, 64, 70), rgb(92, 84, 88)


def fort(name, seed, wall=CONCRETE, **more):
    return Slack(name, wall, DARK, seed, PIT, rgb(70, 88, 106), Dark=(DARK, "Concrete"), Pit=(PIT, "Metal"), Timber=(TIMBER, "Wall"), Brass=(BRASS, "Metal"),
                 Hazard=(HAZARD, "Metal"), Leaves=(rgb(74, 92, 70), "Wall"), Bed=(rgb(84, 84, 92), "Concrete"), **more)


def ties(m, long, y0, y1, step=4.0, rows=2, skip=()):
    """The dimples left in poured concrete, over a wall that faces -Z."""
    n = max(1, round(long / step))
    for i in range(n):
        for k in range(rows):
            x, y = -long / 2 + (i + 0.5) * long / n, y0 + (k + 0.5) * (y1 - y0) / rows
            if not any(a - 0.6 < x < b + 0.6 and c - 0.6 < y < d + 0.6 for a, b, c, d in skip):
                m.cyl("Dark", (x, y, 0.05), (x, y, -0.06), 0.24, seg=10)


def seams(m, long, ys, skip=()):
    """Thin proud lines between one pour and the next."""
    for y in ys:
        spans = [(-long / 2, long / 2)]
        for a, b, c, d in skip:
            if c < y + 0.2 and d > y - 0.2:
                spans = [q for s, e in spans for q in ((s, min(e, a)), (max(s, b), e)) if q[1] - q[0] > 0.2]
        for s, e in spans:
            m.box("Dark", ((s + e) / 2, y - 0.08, 0), (e - s, 0.16, 0.12))


# --- the walls ------------------------------------------------------------------------------------------------


def fort_wall():
    """16 studs of it."""
    m = fort("FortWall", 301)
    m.box("Bed", (0, 0, 0), (16, 1.3, 2.4))
    m.box("Body", (0, 1.3, 0), (16, 9.2, 1.3))
    m.box("Dark", (0, 10.5, 0), (16, 0.6, 1.9))
    for s in (-1, 1):
        with m.at(turn_y(0 if s < 0 else 180) @ move(0, 0, -0.65)):
            for x in (-4, 4):
                m.soft("Body", (x, 1.75, -0.02), (6.5, 7.9, 0.36), 0.16)
                for u in (-2.2, 2.2):
                    for y in (3.2, 8.2):
                        m.cyl("Dark", (x + u, y, -0.18), (x + u, y, -0.26), 0.22, seg=10)
    m.soft("Dark", (-8, 0, 0), (1.9, 10.5, 2.5), 0.2)
    # arms leaning out over the street, and the wires on them
    for x in (-8, 0):
        m.beam("Pit", (x, 10.9, 0), (x, 13.1, -1.5), 0.3)
    for t in (0.35, 0.67, 0.98):
        y, z = 10.9 + 2.2 * t, -1.5 * t
        m.cyl("Pit", (-8, y, z), (8, y, z), 0.07, seg=6)
        for i in range(8):
            with m.at(move(-7 + i * 2, y, z)):
                m.box("Pit", (0, -0.24, 0), (0.08, 0.48, 0.08), turn_z(45).to_3x3())
                m.box("Pit", (0, -0.24, 0), (0.08, 0.48, 0.08), turn_z(-45).to_3x3())
    return m


def fort_post():
    """Where two walls meet."""
    m = fort("FortPost", 302)
    m.soft("Bed", (0, 0, 0), (4.2, 1.6, 4.2), 0.2)
    m.soft("Body", (0, 1.6, 0), (3.2, 10.6, 3.2), 0.22)
    m.soft("Dark", (0, 12.2, 0), (4.0, 0.8, 4.0), 0.16)
    m.soft("Pit", (0, 13.0, 0), (1.8, 0.4, 1.8), 0.1)
    m.lathe("Lamp", (0, 13.4, 0), [(0.62, 0), (0.62, 1.1)], 12)
    m.lathe("Pit", (0, 14.5, 0), [(0.95, 0), (0.9, 0.2), (0.12, 0.62)], 12)
    return m


def fort_gate():
    """The posts and header round a way in 24 wide; its board is blank for the owner's name."""
    m = fort("FortGate", 303)
    for s in (-1, 1):
        x = s * 14.2
        m.soft("Bed", (x, 0, 0), (5.2, 2.0, 5.2), 0.24)
        m.soft("Body", (x, 2.0, 0), (4.0, 14.6, 4.0), 0.26)
        for y in (5.6, 9.4, 13.2):
            m.box("Dark", (x, y, 0), (4.2, 0.3, 4.2))
        m.soft("Dark", (x, 16.6, 0), (4.9, 0.9, 4.9), 0.18)
        for i in range(4):  # the paint cars have been leaving
            m.hexa("Hazard", [(x - 2.06, 2.3 + i * 0.8, -2.08), (x + 2.06, 2.3 + i * 0.8 + 0.0, -2.08), (x + 2.06, 2.3 + i * 0.8, -1.9), (x - 2.06, 2.3 + i * 0.8, -1.9),
                              (x - 2.06, 2.7 + i * 0.8, -2.08), (x + 2.06, 2.7 + i * 0.8, -2.08), (x + 2.06, 2.7 + i * 0.8, -1.9), (x - 2.06, 2.7 + i * 0.8, -1.9)])
        with m.at(move(x, 10.6, -2.0)):
            m.box("Pit", (0, 1.5, -0.5), (0.3, 0.3, 1.1))
            m.lathe("Lamp", (0, -0.3, -1.0), [(0.3, 0), (0.55, 0.2), (0.55, 1.2), (0.3, 1.4)], 10)
            m.lathe("Pit", (0, 1.1, -1.0), [(0.9, 0), (0.85, 0.16), (0.12, 0.7)], 10)
    # a lattice girder across, carrying the board
    for y in (14.4, 17.0):
        for z in (-0.9, 0.9):
            m.beam("Pit", (-12.2, y, z), (12.2, y, z), 0.45, 0.45)
    for z in (-0.9, 0.9):
        for i in range(8):
            a, b = -12 + i * 3, -12 + (i + 1) * 3
            m.beam("Pit", (a, 14.4 if i % 2 else 17.0, z), (b, 17.0 if i % 2 else 14.4, z), 0.26)
    for i in range(9):
        for y in (14.4, 17.0):
            m.beam("Pit", (-12 + i * 3, y, -0.9), (-12 + i * 3, y, 0.9), 0.2)
    m.soft("Pit", (0, 14.0, -1.45), (18.6, 3.6, 0.5), 0.12)
    for s in (-1, 1):
        m.box("Brass", (0, 15.72 + s * 1.62, -1.74), (18.0, 0.16, 0.14))
        m.box("Brass", (s * 8.9, 14.18, -1.74), (0.16, 3.24, 0.14))
    # the rail it slides on, off to one side behind the wall
    m.box("Pit", (12.6, 0, 3.1), (50, 0.18, 0.5))
    return m


def fort_leaf():
    """The gate itself, 25 long: it runs along x."""
    m = fort("FortLeaf", 304)
    for y in (0.7, 5.2, 9.9):
        m.box("Pit", (0, y, 0), (25, 0.7, 0.7))
    for x in (-12.15, -4.1, 4.1, 12.15):
        m.box("Pit", (x, 0.7, 0), (0.7, 9.9, 0.72))
    for i, x in enumerate((-8.1, 0, 8.1)):
        for y, h in ((1.4, 3.8), (5.9, 4.0)):
            m.box("Dark", (x, y, 0), (7.4, h, 0.24))
            for k in range(7):  # pressed ribs
                m.box("Dark", (x - 3.0 + k, y + 0.2, 0), (0.34, h - 0.4, 0.5))
    for k in range(25):
        m.lathe("Pit", (-12 + k, 10.6, 0), [(0.16, 0), (0.16, 0.7), (0.02, 1.3)], 6)
    for i in range(6):  # a striped bumper
        m.box("Hazard" if i % 2 else "Pit", (-10.2 + i * 4.08, 3.0, -0.42), (4.0, 0.8, 0.2))
    for x in (-10, 10):
        with m.at(move(x, 0.42, 0)):
            m.cyl("Steel", (0, 0, -0.3), (0, 0, 0.3), 0.42, seg=14)
    return m


# --- the houses --------------------------------------------------------------------------------------------------


def big_window(m, x, y, w, h, wall="Body", bars=2, chance=0.85, trim="Dark"):
    m.window(x, y, w, h, bars=bars, cross=(), sash="Frame", wall=wall, trim=trim, head=None, sill=False, blinds=0.15, chance=chance, frame=0.35)
    m.box(trim, (x, y - 0.35, -0.2), (w + 0.8, 0.35, 0.5))
    m.box(trim, (x, y + h, -0.45), (w + 1.2, 0.4, 1.0))


def fort_house():
    """The villa: 56 wide, 40 deep, 27 high."""
    m = fort("FortHouse", 311)
    w, d, y1 = 56, 34, 12.6
    m.foot("Bed", w, d, 1.2, 0.5, {"front": [(-3.6, 3.6)]})
    # the ground floor, poured
    with m.side("front", w, d):
        m.entry(0, 4.6, 8.4, 0.0, light=False)
        m.window(5.0, 1.2, 2.2, 7.2, bars=0, cross=(), sash="Frame", trim="Dark", head=None, sill=False, chance=1, blinds=0)
        big_window(m, -15.5, 1.8, 14, 8.0, bars=3)
        big_window(m, 17.5, 3.4, 11, 6.0)
        skip = [*m.holes]
        m.facade("Body", w, 0, y1)
        seams(m, w, (4.2, 8.4), skip)
        ties(m, w, 0.8, y1, 7, 3, skip)
    for name, spots in (("left", ((-9, 9), (6, 7))), ("right", ((-7, 7), (8, 9))), ("back", ((-18, 9), (-4, 6), (14, 12)))):
        long = w if name == "back" else d
        with m.side(name, w, d):
            for x, ww in spots:
                big_window(m, x, 4.0, ww, 5.2, bars=1 if ww < 8 else 2, chance=0.6)
            skip = [*m.holes]
            m.facade("Body", long, 0, y1)
            seams(m, long, (4.2, 8.4), skip)
    m.box("Bed", (0, y1, 0), (w + 1.4, 0.8, d + 1.4))
    # upstairs: timber, longer than what it stands on and hung out over the door
    W, D, cx, cz, a, b = 38, 34, -6, -5.5, y1 + 0.8, y1 + 12.4
    m.sheet("Dark", [(cx - W / 2, a, cz - D / 2), (cx + W / 2, a, cz - D / 2), (cx + W / 2, a, cz + D / 2), (cx - W / 2, a, cz + D / 2)], (0, -1, 0))
    for name in ("front", "left", "right", "back"):
        long = W if name in ("front", "back") else D
        with m.side(name, W, D, cx, cz):
            if name == "front":
                big_window(m, -9.5, a + 1.8, 15, 7.6, "Timber", 3, 1)
                big_window(m, 10, a + 1.8, 13, 7.6, "Timber", 2, 0.9)
            elif name == "back":
                big_window(m, 0, a + 3, 12, 5.2, "Timber", 2)
            else:
                big_window(m, -7, a + 2.6, 9, 6.0, "Timber", 1)
                big_window(m, 8, a + 2.6, 6, 6.0, "Timber", 1)
            holes = [*m.holes]
            m.facade("Timber", long, a, b)
            n = round(long / 1.15)  # upright boards
            for i in range(n):
                x = -long / 2 + (i + 0.5) * long / n
                spans = [(a, b)]
                for p, q, r, s in holes:
                    if p - 0.75 < x < q + 0.75:
                        spans = [t for u, v in spans for t in ((u, min(v, r - 0.5)), (max(u, s + 0.5), v)) if t[1] - t[0] > 0.3]
                for u, v in spans:
                    m.box("Timber", (x, u, -0.08), (long / n - 0.22, v - u, 0.16))
    m.sweep("Dark", (W, D), [(-0.3, a - 0.02), (0.45, a - 0.02), (0.45, a + 0.55), (-0.3, a + 0.55)], cx, cz)
    m.block("Roof", (W - 0.6, D - 0.6), b, b + 0.4, cx, cz)
    m.sweep("Dark", (W, D), [(-0.6, b - 0.2), (0.9, b - 0.2), (0.9, b + 1.1), (-0.6, b + 1.1)], cx, cz)
    # two raked legs under the overhang, and a lit soffit over the door
    for x in (-22, 10):
        m.beam("Pit", (x + (2.4 if x < 0 else -2.4), 0, -21.4), (x, a, -21.4), 0.8)
        m.soft("Bed", (x + (2.4 if x < 0 else -2.4), 0, -21.4), (2.2, 0.7, 2.2), 0.14)
    for x in (-3.4, 3.4):
        m.cyl("Pit", (x, a - 0.3, -19.4), (x, a, -19.4), 0.6, seg=12)
        m.cyl("Lamp", (x, a - 0.38, -19.4), (x, a - 0.3, -19.4), 0.46, seg=12)
    m.soft("Bed", (0, 0, -19.6), (9, 0.55, 5.0), 0.12)
    m.soft("Bed", (0, 0, -22.9), (11, 0.28, 2.4), 0.08)
    # the terrace on the rest of the roof
    t = y1 + 0.8
    for i in range(12):
        m.box("Wood", (14.4 + i * 1.15, t, 0.4), (1.05, 0.16, 30))
    for p, q in (((13.6, -16.4), (27.6, -16.4)), ((27.6, -16.4), (27.6, 16.4)), ((13.6, 16.4), (27.6, 16.4))):
        p, q = Vector((p[0], t, p[1])), Vector((q[0], t, q[1]))
        n = max(1, round((q - p).length / 4))
        for i in range(n + 1):
            v = p.lerp(q, i / n)
            m.box("Pit", (v.x, t, v.z), (0.3, 3.5, 0.3))
        for y in (1.1, 2.2):
            m.beam("Pit", p + Vector((0, y, 0)), q + Vector((0, y, 0)), 0.12)
        m.beam("Pit", p + Vector((0, 3.5, 0)), q + Vector((0, 3.5, 0)), 0.4, 0.26)
    # the chimney, a slab through both floors
    m.soft("Bed", (cx - W / 2 - 1.3, 0, -4), (2.6, b + 5, 7), 0.2)
    m.box("Pit", (cx - W / 2 - 1.3, b + 5, -4), (1.6, 0.5, 5.6))
    m.cooler(-12, 2, b + 0.4, (6, 3, 4.6))
    m.pipe(2, 6, b + 0.4, 2.2)
    m.skylight(-3, -10, b + 0.3, 9, 5, 1.4)
    for x in (-24.5, 25):
        m.planter(x, 0, -19.6, 5.5, 2.6, 1.6, "Bed")
    # a table and two seats up there
    m.cyl("Pit", (21, t + 0.16, -6), (21, t + 2.4, -6), 0.18, seg=8)
    m.cyl("Wood", (21, t + 2.4, -6), (21, t + 2.65, -6), 2.0, seg=18)
    for z in (-9.6, -2.4):
        m.soft("Dark", (21, t + 0.16, z), (2.4, 1.3, 2.0), 0.18)
        m.soft("Dark", (21, t + 1.46, z + (0.8 if z > -6 else -0.8)), (2.4, 1.5, 0.45), 0.14)
    return m


def fort_hall():
    """The syndicate's: 60 wide, 40 deep, its gable 36 high."""
    m = fort("FortHall", 321, BRICK, Mortar=(MORTAR, "Wall"))
    w, d, y1, rise = 58, 38, 20, 13
    piers = [-28, -17, -7.5, 7.5, 17, 28]
    m.foot("Bed", w, d, 2.0, 0.6, {"front": [(-4.2, 4.2)]})

    def tall(x, y, ww, hh, lit=0.9):
        m.window(x, y, ww, hh, rise=ww / 2, bars=2, cross=(0.3, 0.6), sash="Frame", head=None, trim="Dark", chance=lit, blinds=0)
        m.arch("Mortar", x, y + hh - ww / 2, ww / 2 + 0.02, ww / 2 + 0.02, 0.8, 0.3, 10)

    with m.side("front", w, d):
        # doors for a truck, with one for people in them
        m.opening(0, 0, 7.6, 10.6)
        for x in (-22.5, -12.2, 12.2, 22.5):
            tall(x, 4.4, 5.6, 12.5)
        skip = [*m.holes]
        m.facade("Body", w, 0, y1)
        m.brick(w, 2.5, y1, skip, "Mortar", 34)
        for s in (-1, 1):
            m.box("Pit", (s * 4.1, 0, -0.3), (0.7, 11.2, 1.0))
            m.box("Dark", (s * 1.9, 0.1, 0.5), (3.7, 10.4, 0.3))
            for y in (0.6, 5.0, 9.4):
                m.box("Pit", (s * 1.9, y, 0.28), (3.6, 0.6, 0.2))
            m.beam("Pit", (s * 0.4, 1.2, 0.28), (s * 3.4, 5.0, 0.28), 0.34, 0.2)
            m.beam("Pit", (s * 0.4, 5.6, 0.28), (s * 3.4, 9.4, 0.28), 0.34, 0.2)
            m.cyl("Brass", (s * 0.42, 4.2, 0.05), (s * 0.42, 6.4, 0.05), 0.13, seg=8)
        m.box("Pit", (0, 10.6, -0.35), (9.6, 0.9, 1.1))
        # a hoist over them
        m.box("Pit", (0, 25.4, -2.2), (0.7, 0.9, 5.4))
        m.cyl("Pit", (0, 25.2, -4.2), (0, 22.4, -4.2), 0.1, seg=6)
        m.lathe("Brass", (0, 21.4, -4.2), [(0.1, 0), (0.55, 0.3), (0.55, 0.8), (0.1, 1.1)], 10)
        # and the blank board
        m.signboard(0, 12.6, 11.4, 4.2, -1.0, "Pit", "Brass")
    # the gables, with a round window high in each
    for name in ("front", "back"):
        with m.side(name, w, d):
            m.sheet("Body", [(-w / 2, y1, 0), (0, y1 + rise, 0), (w / 2, y1, 0)], (0, 0, -1))
            with m.at(move(0, y1 + 3.2 + (3.4 if name == "front" else 1.5), 0)):
                m.cyl("Mortar", (0, 0, 0.1), (0, 0, -0.35), 3.1, seg=24)
                m.cyl("WindowsLitB", (0, 0, 0), (0, 0, -0.42), 2.4, seg=24)
                for a in (0, 45, 90, 135):
                    m.box("Pit", (0, 0, -0.5), (4.8, 0.2, 0.16), turn_z(a).to_3x3()) if a else m.box("Pit", (0, -0.1, -0.5), (4.8, 0.2, 0.16))
    for name in ("left", "right", "back"):
        long = w if name == "back" else d
        with m.side(name, w, d):
            for x in ((-19, -6.5, 6.5, 19) if name == "back" else (-11, 0, 11)):
                tall(x, 5, 5.0, 11.5, 0.6)
            skip = [*m.holes]
            m.facade("Body", long, 0, y1)
            m.brick(long, 2.5, y1, skip, "Mortar", 22)
            for x in ((-25, -12.7, 0, 12.7, 25) if name == "back" else (-16.6, -5.5, 5.5, 16.6)):
                buttress(m, x, y1 - 2.4)
    with m.side("front", w, d):
        for x in piers:
            buttress(m, x, y1 - 1.4)
    m.belt((w, d), y1 - 1.2, 0.5, 1.0, "Mortar")
    # a slate roof whose ridge runs front to back
    m.gable(d, w, y1, rise, 1.5, 0, "Roof", "Pit", 9, yaw=90)
    # a lantern along the ridge, louvred
    m.box("Dark", (0, y1 + rise - 1.4, 2), (7, 4.4, 20))
    for s in (-1, 1):
        for i in range(8):
            for k in range(3):
                m.box("Pit", (s * 3.55, y1 + rise + 0.2 + k * 0.9, -6.2 + i * 2.35), (0.3, 0.3, 1.9))
    with m.at(move(0, 0, 2)):
        m.gable(20, 7, y1 + rise + 3.0, 2.0, 0.8, 0, "Roof", "Pit", 3, yaw=90)
    # two stacks at the back
    for s in (-1, 1):
        m.lathe("Body", (s * 17, 0, 23.4), [(3.0, 0), (3.0, 3), (2.5, 4), (2.0, 34), (2.5, 34.6), (2.5, 36), (1.6, 36), (1.6, 33)], 20)
        for y in (14, 24):
            m.lathe("Pit", (s * 17, y, 23.4), [(2.42 - (y - 4) * 0.0167 + 0.02, 0), (2.62 - (y - 4) * 0.0167, 0.1), (2.62 - (y - 4) * 0.0167, 0.7), (2.42 - (y - 4) * 0.0167 + 0.02, 0.8)], 20, closed=False)
    for s in (-1, 1):  # lamps either side of the doors
        with m.at(move(s * 5.6, 8.6, -d / 2 - 1.0)):
            m.box("Pit", (0, 1.5, -0.1), (0.3, 0.3, 1.9))
            m.lathe("Lamp", (0, -0.2, -0.9), [(0.3, 0), (0.55, 0.2), (0.55, 1.1), (0.3, 1.3)], 10)
            m.lathe("Pit", (0, 1.1, -0.9), [(0.95, 0), (0.9, 0.16), (0.12, 0.7)], 10)
    return m


def buttress(m, x, high):
    m.hexa("Body", [(x - 1, 0, -2.0), (x + 1, 0, -2.0), (x + 1, 0, 0), (x - 1, 0, 0), (x - 1, high, -0.7), (x + 1, high, -0.7), (x + 1, high, 0), (x - 1, high, 0)])
    m.box("Bed", (x, 0, -1.2), (2.6, 2.2, 2.6))
    m.hexa("Mortar", [(x - 1.25, high, -1.0), (x + 1.25, high, -1.0), (x + 1.25, high, 0), (x - 1.25, high, 0), (x - 1.25, high + 0.5, -1.0), (x + 1.25, high + 0.5, -1.0), (x + 1.25, high + 1.2, 0), (x - 1.25, high + 1.2, 0)])


def fort_garage():
    """Two bays, 34 wide and 28 deep."""
    m = fort("FortGarage", 331)
    w, d, y1 = 34, 28, 13
    m.foot("Bed", w, d, 1.2, 0.4, {"front": [(-15, -1.6), (1.6, 15)]})
    with m.side("front", w, d):
        for x in (-8.3, 8.3):
            m.opening(x, 0, 13, 10)
        m.facade("Body", w, 0, y1, 1.0)
        for x in (-8.3, 8.3):
            for i in range(10):
                m.soft("Steel", (x, 0.05 + i, 0.75), (13, 0.94, 0.3), 0.1)
            m.box("Hazard", (x, 0.05, 0.52), (13, 0.5, 0.2))
            m.box("Pit", (x, 0.9, 0.5), (1.6, 0.3, 0.2))
            m.soft("Pit", (x, 10, -0.35), (13.8, 1.3, 1.2), 0.14)
            for s in (-1, 1):
                m.box("Pit", (x + s * 6.75, 0, -0.1), (0.5, 10, 0.5))
        for x in (-8.3, 8.3):
            m.box("Pit", (x, 11.9, -0.7), (0.3, 0.3, 1.3))
            m.lathe("Pit", (x, 11.3, -1.4), [(1.1, 0), (0.9, 0.3), (0.3, 0.8)], 12)
            m.cyl("Lamp", (x, 11.2, -1.4), (x, 11.34, -1.4), 0.6, seg=12)
    for name in ("left", "right", "back"):
        long = w if name == "back" else d
        with m.side(name, w, d):
            for x in ((-9, 9) if name == "back" else (-6, 6)):
                m.window(x, 7.4, 6, 3.0, bars=2, cross=(), sash="Frame", trim="Dark", head=None, chance=0.5, blinds=0)
            skip = [*m.holes]
            m.facade("Body", long, 0, y1)
            seams(m, long, (4.4, ), skip)
            ties(m, long, 1.0, y1, 7, 3, skip)
    m.parapet((w, d), y1, 1.5, 0.8, "Body", "Dark")
    m.cooler(-8, 4, y1 + 0.3, (6, 3, 4.6))
    m.duct((3, 6), (12, 6), y1 + 0.3)
    return m


def fort_tower():
    """The lookout: a cabin on legs, 34 up."""
    m = fort("FortTower", 341)
    hi = 24
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.beam("Pit", (sx * 5.0, 0, sz * 5.0), (sx * 3.9, hi, sz * 3.9), 0.9)
            m.soft("Bed", (sx * 5.0, 0, sz * 5.0), (2.4, 0.9, 2.4), 0.16)
    for k in range(3):
        y0, y1 = 1.2 + k * 7.6, 1.2 + (k + 1) * 7.6
        r0, r1 = 5.0 - 1.1 * y0 / hi, 5.0 - 1.1 * y1 / hi
        for a in range(4):
            with m.at(turn_y(90 * a)):
                m.beam("Pit", (-r0, y0, -r0), (r1, y1, -r1), 0.26)
                m.beam("Pit", (r0, y0, -r0), (-r1, y1, -r1), 0.26)
                m.beam("Pit", (-r1, y1, -r1), (r1, y1, -r1), 0.42)
    # a ladder up the back
    for s in (-1, 1):
        m.beam("Steel", (s * 0.9, 0, 5.3), (s * 0.9, hi + 0.4, 5.3), 0.22)
    for i in range(23):
        m.beam("Steel", (-0.9, 0.9 + i, 5.3), (0.9, 0.9 + i, 5.3), 0.16)
    m.soft("Dark", (0, hi, 0), (13, 0.7, 13), 0.12)
    y = hi + 0.7
    for a in range(4):  # the walk's rail
        with m.at(turn_y(90 * a)):
            for i in range(5):
                m.box("Pit", (-6.2 + i * 3.1, y, -6.2), (0.26, 3.3, 0.26))
            for h in (1.6, 3.3):
                m.beam("Pit", (-6.2, y + h, -6.2), (6.2, y + h, -6.2), 0.24)
    w = 8.4
    for name in ("front", "left", "right", "back"):
        with m.side(name, w, w):
            m.window(0, y + 3.4, 6.6, 3.6, bars=2, cross=(), sash="Frame", trim="Dark", head=None, chance=1, blinds=0)
            m.facade("Timber", w, y, y + 8)
            for i in range(3):
                m.box("Timber", (0, y + 0.1 + i * 1.02, -0.08), (w - 0.1, 0.9, 0.18))
    m.sweep("Pit", (w, w), [(-0.4, y + 8), (1.6, y + 8), (1.6, y + 8.4), (-0.4, y + 8.6)])
    top = y + 8.4
    for a in range(4):
        with m.at(turn_y(90 * a)):
            m.courses("Roof", [(-w / 2 - 1.7, top, -w / 2 - 1.7), (w / 2 + 1.7, top, -w / 2 - 1.7), (0.01, top + 3.6, 0), (-0.01, top + 3.6, 0)], 4)
    m.lathe("Pit", (0, top + 3.3, 0), [(0.7, 0), (0.5, 0.6), (0.14, 0.9), (0.14, 4), (0.02, 4.4)], 10)
    # the searchlight
    with m.at(move(0, y + 3.5, -6.4) @ turn_x(14)):
        m.box("Pit", (0, -0.1, 0), (0.5, 0.9, 0.5))
        m.cyl("Pit", (0, 1.5, 0.7), (0, 1.5, -1.0), 1.0, 1.15, seg=16)
        m.cyl("Lamp", (0, 1.5, -1.0), (0, 1.5, -1.1), 0.98, seg=16)
    return m


def fort_vault():
    """A bunker with a round door, 20 wide."""
    m = fort("FortVault", 351)
    w, d, h = 20, 15, 10
    m.hexa("Body", [(-w / 2, 0, -d / 2), (w / 2, 0, -d / 2), (w / 2, 0, d / 2), (-w / 2, 0, d / 2),
                    (-w / 2 + 1.4, h, -d / 2 + 1.4), (w / 2 - 1.4, h, -d / 2 + 1.4), (w / 2 - 1.4, h, d / 2), (-w / 2 + 1.4, h, d / 2)])
    m.soft("Dark", (0, h, 0.7), (w - 2.0, 0.9, d - 0.8), 0.18)
    m.box("Bed", (0, 0, 0), (w + 1, 1.0, d + 1))
    z = -d / 2
    m.soft("Dark", (0, 0, z + 0.4), (11.4, 9.6, 2.4), 0.3)
    with m.at(move(0, 4.9, z - 0.8)):
        m.lathe_disc("Steel", 4.0, 0.7)
        with m.at(move(0, 0, -0.7)):
            m.lathe_disc("Pit", 3.3, 0.25)
            with m.at(move(0, 0, -0.25)):
                m.lathe_disc("Steel", 2.6, 0.25)
                for k in range(10):
                    a = math.tau * k / 10
                    m.cyl("Brass", (2.1 * math.cos(a), 2.1 * math.sin(a), 0), (2.1 * math.cos(a), 2.1 * math.sin(a), -0.42), 0.22, seg=8)
                m.tube("Brass", [(1.25 * math.cos(math.tau * k / 18), 1.25 * math.sin(math.tau * k / 18), -0.9) for k in range(18)], 0.14, 8, loop=True)
                for k in range(3):
                    a = math.tau * k / 3 + 0.5
                    m.cyl("Brass", (0, 0, -0.9), (1.25 * math.cos(a), 1.25 * math.sin(a), -0.9), 0.11, seg=6)
                m.cyl("Brass", (0, 0, 0), (0, 0, -1.05), 0.32, seg=10)
        for y in (-2.4, 2.4):  # hinges
            m.box("Pit", (4.5, y - 0.6, -0.4), (1.8, 1.2, 0.9))
        for k in range(12):
            a = math.tau * (k + 0.5) / 12
            m.cyl("Pit", (3.65 * math.cos(a), 3.65 * math.sin(a), -0.68), (3.65 * math.cos(a), 3.65 * math.sin(a), -0.86), 0.18, seg=8)
    m.box("Pit", (0, 9.75, z - 0.6), (0.3, 0.3, 1.8))
    m.lathe("Pit", (0, 9.4, z - 1.5), [(1.0, 0), (0.85, 0.25), (0.3, 0.7)], 12)
    m.cyl("Lamp", (0, 9.3, z - 1.5), (0, 9.44, z - 1.5), 0.55, seg=12)
    for x in (-6.4, 6.4):
        m.pipe(x, 3, h + 0.9, 1.6, 0.5)
    for i in range(6):
        m.box("Hazard" if i % 2 else "Pit", (-4.17 + i * 1.667, 0.02, z - 2.5), (1.6, 0.1, 1.4))
    return m


def fort_flag():
    m = fort("FortFlag", 361, Cloth=(rgb(150, 60, 60), "Wall"))
    m.soft("Bed", (0, 0, 0), (3.6, 1.0, 3.6), 0.18)
    m.cyl("Steel", (0, 1.0, 0), (0, 30, 0), 0.26, 0.18, seg=10)
    m.lathe("Brass", (0, 30, 0), [(0.1, 0), (0.5, 0.3), (0.5, 0.6), (0.1, 0.95)], 12)
    # flying, with a few folds in it
    n, rows = 14, []
    for i in range(n + 1):
        t = i / n
        x, z = 0.25 + 12.2 * t, 0.95 * t * math.sin(t * 9.5)
        top, low = 29.2 - 1.0 * t * t, 21.4 - 1.5 * t * t
        rows.append([(x, low, z - 0.07), (x, top, z - 0.07), (x, top, z + 0.07), (x, low, z + 0.07)])
    m.loft("Cloth", rows)
    for y in (21.8, 28.9):
        m.box("Steel", (0.2, y, 0), (0.6, 0.18, 0.5))
    return m


def fort_guard():
    """The shared gatehouse: 46 wide, two doors at -10 and 10, a room over them looking up the road."""
    m = fort("FortGuard", 371)
    w, d, y1 = 46, 26, 13
    m.foot("Bed", w, d, 1.2, 0.5, {"front": [(-13, -7), (7, 13)]})
    with m.side("front", w, d):
        for x in (-10, 10):
            m.entry(x, 4.4, 8.2, 0.0, glass=False)
        big_window(m, 0, 3.4, 8, 5.4)
        for x in (-18.5, 18.5):
            m.window(x, 4.4, 4.0, 4.4, bars=1, cross=(0.5,), sash="Frame", trim="Dark", head=None)
        skip = [*m.holes]
        m.facade("Body", w, 0, y1)
        seams(m, w, (4.3, 8.7), skip)
        ties(m, w, 0.8, y1, 6, 3, skip)
        for x in (-10, 10):  # a board over each
            m.signboard(x, 9.9, 11, 1.9, -1.0, "Pit", "Brass")
            m.soft("Bed", (x, 0, -1.6), (6.6, 0.5, 3.0), 0.1)
    for name in ("left", "right", "back"):
        long = w if name == "back" else d
        with m.side(name, w, d):
            for x in ((-14, 0, 14) if name == "back" else (-6, 6)):
                m.window(x, 4.4, 5, 4.4, bars=1, cross=(0.5,), sash="Frame", trim="Dark", head=None, chance=0.6)
            skip = [*m.holes]
            m.facade("Body", long, 0, y1)
            seams(m, long, (4.3, 8.7), skip)
    m.parapet((w, d), y1, 1.6, 0.9, "Body", "Dark")
    # upstairs: a glazed watch room
    W, D, a = 20, 15, y1 + 0.3
    for name in ("front", "left", "right", "back"):
        long = W if name in ("front", "back") else D
        with m.side(name, W, D):
            m.window(0, a + 3.0, long - 2.4, 5.0, bars=4 if long > 16 else 3, cross=(), sash="Frame", wall="Timber", trim="Dark", head=None, chance=1, blinds=0)
            m.facade("Timber", long, a, a + 9)
            for i in range(3):
                m.box("Timber", (0, a + 0.1 + i * 0.88, -0.08), (long - 0.1, 0.78, 0.18))
    m.sweep("Dark", (W, D), [(-0.6, a + 9), (2.0, a + 9), (2.0, a + 9.9), (-0.6, a + 9.9)])
    m.block("Roof", (W + 2, D + 2), a + 9.3, a + 10.2)
    m.lathe("Pit", (6, a + 10.2, 3), [(0.5, 0), (0.16, 0.5), (0.12, 9), (0.02, 9.3)], 8)
    for y in (4, 6, 8):
        m.beam("Pit", (6 - 1.6, a + 10.2 + y, 3), (6 + 1.6, a + 10.2 + y, 3), 0.14)
    m.cooler(-17, 3, y1 + 0.3, (6, 3, 4.6))
    m.pipe(17, 5, y1 + 0.3, 2.4)
    for x in (-22, 22):
        m.planter(x, 0, -15.6, 3.2, 3.2, 1.6, "Bed")
    return m


def fort_yard():
    """A container, open at one end, with crates, drums, reels and a generator round it."""
    m = fort("FortYard", 381, Can=(rgb(84, 62, 58), "Metal"), Olive=(OLIVE, "Metal"))
    L, W, H = 22, 8.4, 9
    m.box("Can", (0, 0.5, 0), (L - 0.6, H - 0.8, W - 0.7))
    for s in (-1, 1):
        for i in range(17):
            m.box("Can", (-L / 2 + 1.3 + i * (L - 2.6) / 16, 0.9, s * (W / 2 - 0.3)), (0.7, H - 1.7, 0.34))
        for y in (0.2, H - 0.7):
            m.box("Pit", (0, y, s * (W / 2 - 0.25)), (L, 0.7, 0.5))
        for e in (-1, 1):
            m.box("Pit", (e * (L / 2 - 0.3), 0.2, s * (W / 2 - 0.3)), (0.7, H, 0.7))
    for e in (-1, 1):
        for y in (0.2, H - 0.7):
            m.box("Pit", (e * (L / 2 - 0.25), y, 0), (0.5, 0.7, W - 1))
    for s in (-1, 1):  # its doors
        m.box("Can", (L / 2 - 0.18, 0.95, s * 1.85), (0.3, H - 1.7, 3.5))
        for z in (0.7, 2.9):
            m.cyl("Steel", (L / 2 + 0.1, 0.9, s * z), (L / 2 + 0.1, H - 0.8, s * z), 0.11, seg=6)
        m.box("Steel", (L / 2 + 0.16, 3.6, s * 1.4), (0.14, 0.3, 1.5))

    def crate(x, y, z, k=3.4, yaw=0):
        with m.at(move(x, y, z) @ turn_y(yaw)):
            m.box("Raw", (0, 0.15, 0), (k - 0.4, k - 0.3, k - 0.4))
            for s in (-1, 1):
                for yy in (0, k - 0.5):
                    m.box("Wood", (0, yy, s * (k / 2 - 0.16)), (k, 0.5, 0.34))
                    m.box("Wood", (s * (k / 2 - 0.16), yy, 0), (0.34, 0.5, k - 0.7))
                for e in (-1, 1):
                    m.box("Wood", (e * (k / 2 - 0.25), 0.5, s * (k / 2 - 0.16)), (0.5, k - 1.0, 0.34))

    crate(14.6, 0, -2.2, 3.8, 8)
    crate(18.6, 0, -1.6, 3.4, -12)
    crate(16.4, 3.8, -2.0, 3.0, 20)
    crate(15.2, 0, 2.6, 3.4, -6)
    for x, z in ((-3, -6.6), (-0.4, -6.9), (-1.6, -9.0)):  # drums
        m.lathe("Olive", (x, 0, z), [(1.12, 0), (1.18, 0.1), (1.12, 0.25), (1.12, 1.1), (1.2, 1.2), (1.12, 1.3), (1.12, 2.3), (1.2, 2.4), (1.12, 2.5), (1.12, 3.4), (1.18, 3.5), (1.05, 3.6), (1.02, 3.48), (0.05, 3.48)], 16)
    with m.at(move(-8.6, 0, -7.4)):  # a generator on its skid
        for z in (-1.3, 1.3):
            m.box("Pit", (0, 0, z), (6.4, 0.5, 0.5))
        m.soft("Olive", (0, 0.5, 0), (6, 3.6, 3.2), 0.2)
        for i in range(5):
            m.box("Pit", (-1.8 + i * 0.7, 1.2, -1.62), (0.36, 2.0, 0.16))
        m.box("Pit", (2.0, 1.8, -1.62), (1.4, 1.3, 0.16))
        m.cyl("Pit", (2.1, 4.0, 0.6), (2.1, 5.6, 0.6), 0.26, seg=8)
    with m.at(move(8.4, 0, -7.2) @ turn_y(24)):  # a cable reel on its side
        m.cyl("Wood", (0, 0, 0), (0, 0.4, 0), 2.5, seg=20)
        m.cyl("Pit", (0, 0.4, 0), (0, 2.2, 0), 1.7, seg=20)
        m.cyl("Wood", (0, 2.2, 0), (0, 2.6, 0), 2.5, seg=20)
    return m


MAKERS = [fort_wall, fort_post, fort_gate, fort_leaf, fort_house, fort_hall, fort_garage, fort_tower, fort_vault, fort_flag, fort_guard, fort_yard]

VIEWS = {
    "FortWall": [("a", (-14, 10, -24), (0, 6, 0), 34)], "FortPost": [("a", (-12, 12, -20), (0, 7, 0), 34)],
    "FortGate": [("a", (-24, 12, -50), (2, 9, 0), 34)], "FortLeaf": [("a", (-14, 9, -28), (0, 5, 0), 30)],
    "FortHouse": [("a", (-52, 26, -76), (0, 12, 0), 32), ("b", (56, 40, -62), (0, 12, 0), 32), ("c", (-60, 34, 66), (0, 12, 0), 32)],
    "FortHall": [("a", (-58, 26, -88), (0, 17, 0), 32), ("b", (66, 46, 74), (0, 17, 0), 32)],
    "FortGarage": [("a", (-34, 20, -50), (0, 6, 0), 32)], "FortTower": [("a", (-26, 26, -54), (0, 20, 0), 30), ("b", (22, 44, -30), (0, 29, 0), 34)],
    "FortVault": [("a", (-16, 13, -30), (0, 5, 0), 32)], "FortFlag": [("a", (4, 22, -50), (4, 16, 0), 34)],
    "FortGuard": [("a", (-36, 24, -58), (0, 11, 0), 32)], "FortYard": [("a", (-20, 18, -38), (3, 3, -2), 32)],
}

if __name__ == "__main__":
    build(MAKERS, "SlackForts", VIEWS)
