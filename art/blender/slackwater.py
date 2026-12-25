"""Slackwater's houses, shops and street furniture (see Slackwater Plan.md). The rivals' yards are in
slackyards.py.

    blender --background --python art/blender/slackwater.py                      (writes Slackwater.fbx)
    blender --background --python art/blender/slackwater.py -- preview <folder> [only guns,pawn]
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402
from finekit import build, rgb, rounded  # noqa: E402
from kit import mix, move, turn_x, turn_y, turn_z  # noqa: E402
from slackkit import ASH, BONE, COAL, DEEP, INK, PALE, RUST, SLATE, SOOT, STONE, Slack  # noqa: E402

BRICK, BRICK2 = rgb(82, 74, 78), rgb(100, 88, 90)
ROSE, MINT, AMBER, ICE = rgb(255, 92, 128), rgb(96, 240, 190), rgb(255, 176, 72), rgb(120, 214, 255)
TIRE, TARP = rgb(40, 40, 46), rgb(70, 92, 98)


def wall_core(m, w, d, top, key="Body"):
    m.box(key, (0, 0, 0), (w - 2 * DEEP, top, d - 2 * DEEP))


def cladding(m, side, w, d, y0, y1, worn=0.0, key="Body", step=1.25):
    """Closes a wall whose windows have been put in: the wall behind, and clapboard over it."""
    long = w if side in ("front", "back") else d
    holes = list(m.holes)
    m.facade(key, long, y0, y1)
    m.clad(long, y0, y1, holes, key, step, worn)
    return holes


# --- houses ---------------------------------------------------------------------------------------------


def tall_house():
    """The street's proudest: narrow, black and bone, not a board out of place. 28 by 34."""
    m = Slack("SlackHouseTall", COAL, BONE, 3)
    w, d, y0, y1 = 28, 34, 0, 25
    wall_core(m, w, d, y1)
    m.foot("Plinth", w, d, 1.8, 0.45, {"front": [(4.2, 10.8)]})
    with m.side("front", w, d):
        m.entry(7.5, 4.0, 7.6, 1.8)
        m.sashed(7.5, 15.2, 4.2, 7.0, shutters="Frame")
        m.sashed(-6, 15.2, 4.2, 7.0, shutters="Frame")
        cladding(m, "front", w, d, y0, y1)
        # a bay window under its own little roof
        with m.at(move(-6, 0, 0)):
            plan = [(-5, 0.1), (-3, -3.4), (3, -3.4), (5, 0.1)]
            m.prism("Plinth", plan, 0, 1.8)
            m.prism("Body", [(x * 0.97, z * 0.95 + 0.05) for x, z in plan], 1.8, 3.9)
            m.prism("Trim", [(x * 1.04, z * 1.08) for x, z in plan], 3.9, 4.3)
            m.prism("Body", [(x * 0.97, z * 0.95 + 0.05) for x, z in plan], 10.6, 12.4)
            m.prism("Trim", [(x * 1.1, z * 1.16) for x, z in plan], 12.4, 13.0)
            for (xa, za), (xb, zb) in zip(plan, plan[1:]):
                a, b = (xa * 0.95, za * 0.92 + 0.05), (xb * 0.95, zb * 0.92 + 0.05)
                m.sheet("WindowsLitB", [(*a[:1], 4.3, a[1]), (a[0], 10.6, a[1]), (b[0], 10.6, b[1]), (b[0], 4.3, b[1])], (a[0] + b[0], 0, -4))
                for t in (0.0, 0.5, 1.0):
                    m.box("Trim", (xa + (xb - xa) * t, 4.3, za + (zb - za) * t + 0.06), (0.5 if t != 0.5 else 0.26, 6.3, 0.5 if t != 0.5 else 0.26))
                m.beam("Trim", (xa, 8.4, za + 0.05), (xb, 8.4, zb + 0.05), 0.24)
                m.slab("Roof", [(xa * 1.14, 13.0, za * 1.2), (xb * 1.14, 13.0, zb * 1.2), (xb * 0.5, 15.0, 0.1), (xa * 0.5, 15.0, 0.1)], 0.3)
        # the porch over the door
        m.porch(7.5, 9.4, 0.0, 5.0, 1.8, 10.6, 2, 0.0, (7.5, 5.2))
    with m.side("back", w, d):
        for x in (-7, 7):
            m.sashed(x, 4.4, 4, 6.4)
            m.sashed(x, 15.2, 4, 7)
        cladding(m, "back", w, d, y0, y1)
    for s in ("left", "right"):
        with m.side(s, w, d):
            for z in (-9, 2, 11):
                m.sashed(z, 15.2, 3.8, 7.0)
                if z != 2 or s == "left":
                    m.sashed(z, 4.4, 3.8, 6.6)
            cladding(m, s, w, d, y0, y1)
            m.drain(-d / 2 + 1.3, y1 - 0.4)
    m.corners(w, d, 1.8, y1)
    m.belt((w, d), 13.2, 0.4, 0.8)
    # a steep roof, its gable to the street, with an attic window
    m.gable(d, w, y1, 15.5, 1.5, 0, rows=11, yaw=90)
    m.gable_ends(d, w, y1, 15.5, vent=False, yaw=90)
    with m.side("front", w, d):
        with m.at(move(0, 28.4, -0.3)):
            m.lathe_disc("Trim", 2.5, 0.35)
            with m.at(move(0, 0, -0.36)):
                m.lathe_disc("WindowsLitC", 1.95, 0.05)
            for a in (0, 90):
                m.box("Trim", (0, -2.0 if a == 0 else -0.12, -0.45), (0.24, 4.0, 0.2) if a == 0 else (4.0, 0.24, 0.2))
        for s in (-1, 1):  # gingerbread along the eaves
            for i in range(9):
                t = (i + 0.7) / 10
                m.soft("Trim", (s * 15.2 * (1 - t), y1 + 15.5 * t - 2.6, -1.35), (0.8, 1.1, 0.26), 0.12)
    m.lathe("Frame", (0, y1 + 15.4, -d / 2 - 1.3), [(0.45, 0), (0.3, 0.9), (0.55, 1.3), (0.12, 1.8), (0.04, 4.2)], 10)
    m.flue(6.5, 6, y1 + 5, 11, "Plinth")
    return m


def worn_house():
    """Seen better days: a dip in the ridge, a leaning porch, one window boarded. 32 by 30."""
    m = Slack("SlackHouseWorn", SLATE, PALE, 11)
    w, d, y1 = 32, 30, 22
    wall_core(m, w, d, y1)
    m.foot("Plinth", w, d, 1.8, 0.4, {"front": [(-3.4, 3.4)]})
    with m.side("front", w, d):
        m.entry(0, 4.0, 7.6, 1.8, "Under")
        m.sashed(-10, 4.2, 4.6, 6.0, "boarded")
        m.sashed(10, 4.2, 4.6, 6.0)
        m.sashed(-10, 14.4, 4.2, 5.8, "hanging", "Frame")
        m.sashed(0, 14.4, 3.6, 5.8, "dim")
        m.sashed(10, 14.4, 4.2, 5.8, shutters="Frame")
        cladding(m, "front", w, d, 0, y1, 1.0)
        m.porch(0, 30, 0.0, 6.4, 1.8, 10.0, 4, 1.0, (0, 5.4))
    for s in ("left", "right", "back"):
        with m.side(s, w, d):
            for x in (-8, 8):
                m.sashed(x, 4.2, 4, 6.0, "boarded" if s == "left" and x > 0 else "dim")
                m.sashed(x, 14.4, 4, 5.8, "fine" if s != "left" else "dim")
            cladding(m, s, w, d, 0, y1, 1.0)
    m.corners(w, d, 1.8, y1)
    m.gable(w, d, y1, 11, 1.6, 1.0, rows=9, sag=1.1)
    m.gable_ends(w, d, y1, 11, 0.6)
    m.flue(-9, 4, y1 + 4, 8.5, "Plinth", lean=-3)
    # a tarp tied down over the worst of it
    q = lambda x, t: (x, y1 - 1.0 + (11 + 1.0) * t + 0.75, -(d / 2 + 1.0) * (1 - t))  # noqa: E731
    m.mat("Tarp", TARP, "Vinyl")
    for i in range(4):
        x0, x1 = 6 + i * 1.7, 6 + (i + 1) * 1.7
        m.slab("Tarp", [q(x0, 0.22), q(x1, 0.22), q(x1, 0.66), q(x0, 0.66)], 0.12 + 0.1 * (i % 2))
    m.beam("Raw", q(5.6, 0.3), q(13.3, 0.27), 0.3)
    m.beam("Raw", q(5.7, 0.62), q(13.1, 0.6), 0.3)
    return m


def row_house():
    """Two brick row houses side by side under one cornice, kept up. 44 by 32."""
    m = Slack("SlackHouseRow", BRICK, ASH, 21, Brick=(BRICK2, "Wall"))
    w, d, y1 = 44, 32, 33
    wall_core(m, w, d, y1)
    m.foot("Plinth", w, d, 3.2, 0.4, {"front": [(-9.2, -2.2), (12.8, 19.8)]})
    with m.side("front", w, d):
        for c in (-11, 11):
            m.entry(c + 5.3, 4.0, 7.8, 3.0, "Door")
            for f in range(3):
                y = 5.0 + f * 10
                for x in ((-5.5, 5.3) if f else (-5.5, )):
                    m.sashed(c + x, y, 4.4 if x > 0 else 5.2, 6.4, head="key")
            m.steps(c + 5.3, -1.6, 3.0, 5.4, "Plinth", 4)
            m.box("Plinth", (c + 5.3, 0, -0.9), (5.4, 3.0, 1.7))
            for s in (-1, 1):
                m.beam("Frame", (c + 5.3 + s * 2.8, 5.9, -0.5), (c + 5.3 + s * 2.8, 2.9, -5.8), 0.2)
                for k in range(5):
                    t = k / 4
                    m.beam("Frame", (c + 5.3 + s * 2.8, 2.9 * (1 - t) + 0.2 * t, -0.6 - 5.0 * t), (c + 5.3 + s * 2.8, 5.8 * (1 - t) + 3.0 * t, -0.6 - 5.0 * t), 0.15)
                m.soft("Frame", (c + 5.3 + s * 2.8, 0, -5.9), (0.6, 3.6, 0.6), 0.1)
        holes = list(m.holes)
        m.facade("Body", w, 0, y1)
        m.brick(w, 3, y1 - 3, holes, n=44)
        m.box("Trim", (0, 3.2, -0.2), (0.9, y1 - 4.6, 0.4))
        m.drain(-w / 2 + 1.2, y1 - 2)
    with m.side("back", w, d):
        for c in (-11, 11):
            for f in range(3):
                for x in (-5, 5):
                    m.sashed(c + x, 5 + f * 10, 4, 6)
        holes = list(m.holes)
        m.facade("Body", w, 0, y1)
        m.brick(w, 3, y1 - 3, holes, n=30)
    for s in ("left", "right"):
        with m.side(s, w, d):
            for f in range(3):
                m.sashed(6, 5 + f * 10, 4, 6)
            holes = list(m.holes)
            m.facade("Body", d, 0, y1)
            m.brick(d, 3, y1 - 3, holes, n=26)
    m.cornice((w, d), y1 + 0.4, 1.4, 2.2, 2.4)
    m.parapet((w, d), y1 + 0.3, 1.5)
    m.cooler(-12, 5, y1 + 0.6)
    m.hut(12, 5, y1 + 0.6, (7, 7, 8), 180)
    for x in (-2.5, 2.5):
        m.flue(x, -8, y1 + 0.5, 4.2, "Brick", 2.6, 2.6)
    return m


def low_house():
    """A one-floor place under a patched tin roof, with a lean-to for a car. 34 by 26, and 14 more."""
    m = Slack("SlackHouseLow", SOOT, ASH, 31, rgb(98, 104, 112), Patch=(RUST, "Metal"))
    w, d, y1 = 34, 26, 11.5
    wall_core(m, w, d, y1)
    m.foot("Plinth", w, d, 1.2, 0.35, {"front": [(-1.4, 5.4)]})
    with m.side("front", w, d):
        m.entry(2, 3.8, 7.4, 1.2, "Under")
        m.sashed(-9.5, 4.0, 6.0, 5.2, bars=2)
        m.sashed(11, 4.0, 5.0, 5.2, "dim")
        cladding(m, "front", w, d, 0, y1, 0.6)
        m.porch(2, 10, 0.0, 5.0, 1.2, 9.6, 2, 0.4, (2, 5))
    for s in ("left", "right", "back"):
        with m.side(s, w, d):
            for x in (-7, 6):
                if not (s == "right" and x > 0):
                    m.sashed(x, 4.0, 4, 5.0, "dim" if x > 0 else "fine")
            cladding(m, s, w, d, 0, y1, 0.6)
    m.corners(w, d, 1.2, y1)
    rise, over = 7.0, 1.5

    def tin(x0, x1, z0, y0, z1, y_1, key="Roof", rib=2.0):
        m.slab(key, [(x0, y0, z0), (x1, y0, z0), (x1, y_1, z1), (x0, y_1, z1)], 0.3)
        n = max(1, round((x1 - x0) / rib))
        for i in range(n + 1):
            x = x0 + (x1 - x0) * i / n
            m.beam(key, (x, y0 + 0.2, z0), (x, y_1 + 0.2, z1), 0.26, 0.28)

    for s in (-1, 1):
        tin(-w / 2 - over, w / 2 + over, s * (d / 2 + over), y1 - rise * over / (d / 2), 0, y1 + rise)
    m.beam("Roof", (-w / 2 - over, y1 + rise + 0.25, 0), (w / 2 + over, y1 + rise + 0.25, 0), 1.4, 0.4)
    for x0, x1, t0, t1, s in ((-12, -5, 0.2, 0.62, -1), (6, 11, 0.45, 0.8, -1), (-4, 4, 0.3, 0.7, 1)):
        q = lambda t: (y1 - rise * over / (d / 2) + (rise + rise * over / (d / 2)) * t + 0.34, s * (d / 2 + over) * (1 - t))  # noqa: E731,B023
        m.slab("Patch", [(x0, q(t0)[0], q(t0)[1]), (x1, q(t0)[0] + 0.05, q(t0)[1]), (x1 - 0.3, q(t1)[0] + 0.05, q(t1)[1]), (x0 + 0.2, q(t1)[0], q(t1)[1])], 0.16)
    m.gable_ends(w, d, y1, rise, 0.5)
    m.pipe(9, 5, y1 + 3.5, 5.0, 0.55)
    # the lean-to
    with m.at(move(w / 2, 0, 1)):
        for z in (-9, 9):
            m.beam("Wood", (12.8, 0, z), (12.8, 8.6, z), 0.7)
            m.beam("Wood", (12.8, 6.4, z), (10.6, 8.7, z), 0.4)
        m.beam("Wood", (12.8, 8.6, -10), (12.8, 8.6, 10), 0.6)
        m.slab("Roof", [(0.2, 10.6, -10.8), (14, 9.0, -10.8), (14, 9.0, 10.8), (0.2, 10.6, 10.8)], 0.3)
        for i in range(11):
            z = -10.6 + i * 2.12
            m.beam("Roof", (0.2, 10.8, z), (14, 9.2, z), 0.24, 0.26)
    m.mat("Tire", TIRE, "Tire")
    for i in range(3):
        m.lathe("Tire", (w / 2 + 3, 0.02 + i * 1.05, 8.4), [(1.0, 0.1), (1.9, 0.0), (2.1, 0.3), (2.1, 0.75), (1.9, 1.02), (1.0, 0.92), (1.0, 0.1)], 18, closed=False)
    return m


def rooms():
    """The rooming house: four floors, a fire escape down the front, ROOMS up its side. 40 by 36."""
    m = Slack("SlackRooms", rgb(72, 68, 74), ASH, 41, Brick=(rgb(90, 82, 86), "Wall"), Neon=(ROSE, "Headlight", 180))
    w, d, y1 = 40, 36, 46
    wall_core(m, w, d, y1)
    m.foot("Plinth", w, d, 2.4, 0.4, {"front": [(-4, 4)]})
    with m.side("front", w, d):
        m.entry(0, 5.0, 8.4, 0.0, "Door")
        for x in (-12, 12):
            m.sashed(x, 3.6, 7.5, 6.6, bars=2)
        for f in range(1, 4):
            for i, x in enumerate((-14, -5, 5, 14)):
                m.sashed(x, 3.6 + f * 11, 4.2, 6.6, "boarded" if (f, i) == (2, 3) else "fine", head="flat")
        holes = list(m.holes)
        m.facade("Body", w, 0, y1)
        m.brick(w, 3, y1 - 3, holes, n=50)
        m.box("Frame", (0, 10.0, -2.4), (12, 0.5, 5.0))
        m.box("Trim", (0, 9.7, -4.8), (12.4, 1.0, 0.4))
        for s in (-1, 1):
            m.beam("Frame", (s * 5.4, 10.4, -4.4), (s * 5.4, 14.6, -0.1), 0.2)
        # the fire escape
        for f in range(1, 4):
            y = 2.7 + f * 11
            a, b = -8.2, 8.2
            m.box("Frame", (0, y, -2.1), (b - a, 0.22, 4.0))
            for x in (a, b):
                m.rail((x, y, -0.1), (x, y, -4.0), 3.2, "Frame", 0.8)
            m.rail((a, y, -4.0), (b, y, -4.0), 3.2, "Frame", 0.9)
            for x in (-6.4, 6.4):
                m.beam("Frame", (x, y - 2.6, -0.1), (x, y, -3.4), 0.24)
            if f < 3:
                s = 1 if f % 2 else -1
                p, q = (-s * 4.4, y + 0.2, -3.0), (s * 4.4, y + 11, -3.0)
                for o in (-0.8, 0.8):
                    m.beam("Frame", (p[0], p[1], p[2] + o), (q[0], q[1], q[2] + o), 0.2, 0.42)
                for k in range(1, 13):
                    t = k / 13
                    m.box("Frame", (p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t, p[2]), (0.75, 0.12, 1.5))
        # the sign: a tall blade with the word down it in tubes
        x, z0 = 18.2, -4.4
        m.soft("Frame", (x, 17, z0), (1.0, 25, 5.2), 0.16)
        for y in (20, 38):
            m.box("Frame", (x, y, -1.0), (0.4, 0.4, 2.0))
        LET = {"R": [[(0, 0), (0, 3), (1.5, 3), (2, 2.5), (2, 1.9), (1.5, 1.4), (0, 1.4)], [(0.9, 1.4), (2, 0)]],
               "O": [[(0.4, 0), (0, 0.5), (0, 2.5), (0.4, 3), (1.6, 3), (2, 2.5), (2, 0.5), (1.6, 0), (0.4, 0)]],
               "M": [[(0, 0), (0, 3), (1, 1.4), (2, 3), (2, 0)]],
               "S": [[(0, 0.4), (0.5, 0), (1.5, 0), (2, 0.5), (2, 1.1), (1.5, 1.5), (0.5, 1.5), (0, 1.9), (0, 2.5), (0.5, 3), (1.5, 3), (2, 2.6)]]}
        for s in (-1, 1):
            for i, c in enumerate("ROOMS"):
                for path in LET[c]:
                    m.tube("Neon", [(x + s * 0.66, 37.0 - i * 4.7 + v * 1.1, z0 - s * (1.15 * (u - 1))) for u, v in path], 0.16, 8)
            edge = [(x + s * 0.62, y, z) for y, z in ((17.8, z0 - 2.1), (41.2, z0 - 2.1), (41.2, z0 + 2.1), (17.8, z0 + 2.1))]
            m.tube("Trim", edge, 0.11, 6, loop=True)
    for s in ("left", "right", "back"):
        with m.side(s, w, d):
            for f in range(4):
                for x in (-10, 0, 10):
                    m.sashed(x, 3.6 + f * 11, 4, 6.4, "dim" if (f + int(x)) % 3 == 0 else "fine")
            holes = list(m.holes)
            m.facade("Body", w if s == "back" else d, 0, y1)
            m.brick(w if s == "back" else d, 3, y1 - 3, holes, n=34)
            m.drain(-(w if s == "back" else d) / 2 + 1.4, y1 - 1.5)
    m.cornice((w, d), y1 + 0.4, 1.3, 2.0, 2.6)
    m.parapet((w, d), y1 + 0.3, 1.6)
    m.tank(-10, 6, y1 + 0.6, 4.0, 5.0, 6.5, "Wood")
    m.hut(9, 8, y1 + 0.6, (8, 7.5, 8), 0)
    m.cooler(6, -8, y1 + 0.6)
    return m


# --- shops you can walk into ------------------------------------------------------------------------------


def hall(m, w, d, high, front, floor="Floor", ceiling="Inside", top=None, back=(), left=(), right=(), clad=False):
    """A room with walls DEEP thick. `front` draws its own openings; the others are windows
    (x, y, w, h). The floor's at 0.3."""
    top = top or high + 1.2

    def close(side, long, y0=0.0):
        holes = list(m.holes)
        m.facade("Body", long, y0, top)
        m.lining(long, 0.3, high, holes)
        if clad:
            m.clad(long, y0, top, holes, "Body", 1.25, 0.0)
        else:
            m.brick(long, 2, top - 1.5, holes, n=round(long * 0.8))

    with m.side("front", w, d):
        front()
        close("front", w)
    for side, spots in (("back", back), ("left", left), ("right", right)):
        with m.side(side, w, d):
            for x, y, ww, hh in spots:
                m.sashed(x, y, ww, hh, blinds=0)
            close(side, w if side == "back" else d)
    m.box(floor, (0, 0, 0), (w - 0.2, 0.3, d - 0.2))
    m.sheet(ceiling, [(-w / 2 + DEEP, high, -d / 2 + DEEP), (w / 2 - DEEP, high, -d / 2 + DEEP), (w / 2 - DEEP, high, d / 2 - DEEP), (-w / 2 + DEEP, high, d / 2 - DEEP)], (0, -1, 0))
    m.foot("Plinth", w, d, 1.4, 0.35, {"front": [(-w / 2, w / 2)], "back": []})


def bars_on(m, x, y, w, h, z=-0.35, gap=0.8):
    """Iron bars over a window."""
    n = round(w / gap)
    for i in range(n + 1):
        m.cyl("Frame", (x - w / 2 + i * w / n, y - 0.3, z), (x - w / 2 + i * w / n, y + h + 0.3, z), 0.1, seg=6)
    for v in (y + 0.5, y + h / 2, y + h - 0.5):
        m.box("Frame", (x, v - 0.1, z), (w + 0.5, 0.2, 0.3))


def hanging(m, x, y, z, drop=1.6):
    m.cyl("Frame", (x, y - drop, z), (x, y, z), 0.05, seg=6)
    m.lathe("Frame", (x, y - drop - 0.9, z), [(1.15, 0), (1.05, 0.22), (0.35, 0.8), (0.15, 1.0), (0.1, 0.95), (0.3, 0.7), (1.0, 0.12)], 16, closed=False)
    m.ball("Lamp", (x, y - drop - 0.62, z), 0.34, 10)


def guns():
    """The gun shop: black brick with a steel front, a wall of racks behind a long glass counter, and a
    turntable for whatever's being looked at. 44 by 36."""
    m = Slack("SlackGuns", rgb(60, 60, 68), rgb(150, 126, 88), 51, Brick=(rgb(76, 76, 84), "Wall"), Neon=(AMBER, "Headlight", 180),
              Inside=(rgb(84, 80, 84), "Wall"), Floor=(rgb(78, 66, 60), "Wall"), Peg=(rgb(122, 92, 68), "Wall"), Felt=(rgb(120, 44, 48), "Wall"), Glass=(rgb(150, 196, 214), "Glass"))
    w, d, h = 44, 36, 13

    def front():
        m.opening(0, 0, 9, 9.6)
        for s in (-1, 1):
            m.window(s * 13, 3.0, 11, 6.2, head=None, bars=3, cross=(), glass="WindowsShop", sash="Frame", sill=True, blinds=0)
            bars_on(m, s * 13, 3.0, 11, 6.2)
            m.box("Trim", (s * 4.9, 0, -0.25), (0.9, 9.6, 0.7))
            # the doors, folded back against the front
            m.box("Frame", (s * 7.0, 0.2, -0.3), (3.6, 9.2, 0.35))
            for v in (0.7, 5.0):
                m.soft("RoofUnits", (s * 7.0, v, -0.5), (2.8, 3.9 if v < 1 else 3.7, 0.16), 0.08)
        m.box("Trim", (0, 9.6, -0.3), (11.6, 0.8, 0.8))
        m.signboard(0, 11.4, 30, 4.4, -1.0)
        for x in (-10, 0, 10):  # lamps over the name
            m.tube("Frame", [(x, 16.6, -0.1), (x, 17.4, -1.4), (x, 17.0, -2.8)], 0.12, 8)
            m.lathe("Frame", (x, 16.2, -2.9), [(0.8, 0), (0.3, 0.75), (0.1, 0.8)], 12)
            m.ball("Lamp", (x, 16.2, -2.9), 0.36, 10)

    hall(m, w, d, h, front, top=18, back=((-14, 7, 5, 3.2), (14, 7, 5, 3.2)))
    m.corners(w, d, 0, 18, "Trim", 1.4)
    m.cornice((w, d), 18.4, 0.9, 1.6, 0)
    m.parapet((w, d), 18.3, 1.4)
    m.cooler(10, 6, 18.6)
    m.duct((-12, -4), (-12, 9), 18.6)
    # a target in neon over the roof line
    zt = -d / 2 + 1.0
    m.cyl("Frame", (0, 23.6, zt + 0.35), (0, 23.6, zt + 0.7), 3.7, seg=32)
    for r in (3.2, 1.9):
        m.tube("Neon", [(r * math.cos(math.tau * k / 32), 23.6 + r * math.sin(math.tau * k / 32), zt) for k in range(32)], 0.17, 8, loop=True)
    m.ball("Neon", (0, 23.6, zt), 0.5, 12)
    for a in range(4):
        c, s = math.cos(math.tau * a / 4), math.sin(math.tau * a / 4)
        m.tube("Neon", [(c * 2.5, 23.6 + s * 2.5, zt - 0.1), (c * 4.3, 23.6 + s * 4.3, zt - 0.1)], 0.15, 8)
    for s in (-1, 1):
        m.beam("Frame", (s * 1.6, 18.6, zt + 0.5), (s * 1.6, 21.5, zt + 0.5), 0.35)
    # inside: racks on the back wall
    zb = d / 2 - DEEP
    m.box("Peg", (0, 3.4, zb - 0.2), (34, 8.4, 0.3))
    for x in (-17.2, -5.8, 5.8, 17.2):
        m.box("Trim", (x, 0.3, zb - 0.35), (0.6, 12, 0.6))
    for y in (4.6, 6.6, 8.6, 10.6):
        for c in (-11.5, 0, 11.5):
            for s in (-1, 1):
                m.box("Steel", (c + s * 2.6, y, zb - 0.7), (0.22, 0.2, 0.8))
                m.box("Steel", (c + s * 2.6, y + 0.2, zb - 1.02), (0.22, 0.35, 0.16))
    m.box("Wood", (0, 0.3, zb - 1.4), (34, 2.8, 2.6))
    for i in range(12):
        m.soft("Frame", (-15.6 + i * 2.84, 0.7, zb - 2.75), (2.5, 2.0, 0.16), 0.06)
        m.box("Steel", (-15.6 + i * 2.84, 1.6, zb - 2.9), (0.8, 0.16, 0.16))
    # the counter, felt under glass
    zc = 5.6
    m.box("Wood", (0, 0.3, zc), (30, 2.2, 3.2))
    for i in range(10):
        m.soft("Frame", (-13.5 + i * 3, 0.65, zc - 1.66), (2.6, 1.6, 0.16), 0.06)
    m.box("Felt", (0, 2.5, zc), (29.6, 0.16, 2.9))
    for z in (-1.5, 1.5):
        m.box("Trim", (0, 3.75, zc + z), (30, 0.2, 0.22))
        for x in (-14.9, -5, 5, 14.9):
            m.box("Trim", (x, 2.5, zc + z), (0.22, 1.3, 0.22))
    m.box("Glass", (0, 3.8, zc), (29.7, 0.1, 2.9))
    m.box("Frame", (12, 3.95, zc), (2.2, 1.2, 1.8))
    m.box("Steel", (12, 5.15, zc + 0.5), (2.0, 0.7, 0.3))
    # the turntable
    m.lathe("Frame", (0, 0.3, -4.5), [(2.7, 0), (2.7, 0.3), (2.3, 0.5), (1.1, 0.7), (0.9, 2.3), (2.0, 2.7), (2.0, 3.0)], 28)
    m.lathe("Felt", (0, 3.3, -4.5), [(1.8, 0), (1.8, 0.12)], 28)
    m.lathe("Trim", (0, 3.1, -4.5), [(2.0, 0), (2.12, 0.05), (2.12, 0.22), (1.84, 0.24)], 28, closed=False)
    # ammunition crates, a rug, lamps
    for x, z, a in ((-17.5, 1, 8), (-17.8, -3.4, -6), (17.6, 0, 4)):
        for k in range(2 if x < 0 else 3):
            with m.at(move(x, 0.3 + k * 1.75, z) @ turn_y(a * (1 if k % 2 else -1))):
                m.soft("Wood", (0, 0, 0), (4.2, 1.7, 2.7), 0.07)
                for s in (-1, 1):
                    m.box("Raw", (s * 1.4, -0.0, 0), (0.4, 1.74, 2.82))
    for x in (-11, 0, 11):
        hanging(m, x, h, zc, 2.0)
    hanging(m, 0, h, -4.5, 1.6)
    return m


def body_shop():
    """The body shop: two bays you drive into, tools round the walls, a spray booth at the back. 60 by 42."""
    m = Slack("SlackBody", rgb(70, 74, 84), rgb(196, 96, 60), 61, Neon=(ICE, "Headlight", 180), Brick=(rgb(86, 90, 100), "Wall"),
              Inside=(rgb(112, 112, 118), "Wall"), Floor=(rgb(104, 104, 110), "Concrete"), Yellow=(rgb(232, 178, 62), "Paint"), Red=(rgb(176, 54, 50), "Paint"),
              Tire=(TIRE, "Tire"), Curtain=(rgb(150, 196, 214), "Glass"))
    w, d, h = 60, 42, 15

    def front():
        for x in (-18, 4):
            m.opening(x, 0, 17, 12.6)
            for s in (-1, 1):
                m.box("Trim", (x + s * 8.9, 0, -0.2), (0.9, 12.6, 0.8))
                m.cyl("Yellow", (x + s * 9.4, 0, -2.4), (x + s * 9.4, 3.4, -2.4), 0.45, seg=12)
                m.cyl("Frame", (x + s * 9.4, 1.5, -2.4), (x + s * 9.4, 2.3, -2.4), 0.47, seg=12)
            m.box("Trim", (x, 12.6, -0.25), (18.8, 0.9, 0.9))
            for k in range(6):  # the shutter, rolled up
                m.cyl("RoofUnits", (x - 8.4, 12.3 - k * 0.42, 0.5), (x + 8.4, 12.3 - k * 0.42, 0.5), 0.24, seg=8)
            m.box("Yellow", (x, 9.95, 0.5), (16.8, 0.3, 0.4))
        m.entry(21, 4.2, 7.8, 0.0, "Red")
        m.sashed(26.6, 3.4, 4.0, 5.2, bars=1)
        m.signboard(-7, 15.2, 34, 4.6, -1.0)
        # a spray gun in neon
        with m.at(move(22, 13.6, -0.5)):
            gun = [(0, 0), (0.5, 3.2), (-2.6, 3.4), (-2.6, 5.0), (3.4, 5.0), (3.4, 3.6), (2.0, 3.2), (1.6, 0), (0, 0)]
            m.tube("Neon", [(x, y, 0) for x, y in gun], 0.17, 8)
            m.tube("Neon", [(1.0, 5.1, 0), (0.4, 7.0, 0), (3.4, 7.0, 0), (2.6, 5.1, 0)], 0.17, 8)
            for a in (-12, 0, 12):
                r = math.radians(a)
                m.tube("Neon", [(-3.3, 4.3 + 0.5 * math.sin(r) * 2, 0), (-3.3 - 2.4 * math.cos(r), 4.3 + 3.4 * math.sin(r), 0)], 0.12, 6)

    hall(m, w, d, h, front, top=20, back=((-20, 8, 7, 4), (0, 8, 7, 4), (20, 8, 7, 4)), left=((-9, 7, 7, 4), (9, 7, 7, 4)), right=((8, 7, 7, 4),))
    m.corners(w, d, 0, 20, "Trim", 1.3)
    m.parapet((w, d), 20, 1.4)
    for x in (-18, 0, 18):
        m.skylight(x, 4, 20.4, 9, 14, 2.0)
    m.cooler(18, -12, 20.4)
    m.pipe(24, 12, 20.4, 6, 0.9)
    # inside: a post lift in each bay
    for x in (-18, 4):
        for s in (-1, 1):
            m.box("Red", (x + s * 6.6, 0.3, 1), (1.3, 11.5, 1.5))
            m.box("Frame", (x + s * 6.6, 0.3, 1), (2.4, 0.4, 3.0))
            for z in (-1, 1):
                m.beam("Frame", (x + s * 6.0, 1.0, 1 + z * 0.3), (x + s * 3.2, 1.0, 1 + z * 4.6), 0.45, 0.4)
                m.cyl("Tire", (x + s * 3.2, 1.1, 1 + z * 4.6), (x + s * 3.2, 1.45, 1 + z * 4.6), 0.6, seg=12)
        m.box("Red", (x, 11.4, 1), (14.4, 0.8, 1.2))
        for s in (-1, 1):  # painted lines on the floor
            m.box("Yellow", (x + s * 8.2, 0.3, 0), (0.4, 0.04, 34))
    # benches and tool boards along the left wall, a tire rack, paint shelves
    xl = -w / 2 + DEEP
    for z in (-10, 2):
        m.box("Wood", (xl + 1.7, 3.2, z), (3.2, 0.35, 9.5))
        for a in (-4.3, 4.3):
            m.box("Frame", (xl + 1.7, 0.3, z + a), (3.0, 2.9, 0.4))
        m.box("Frame", (xl + 0.2, 4.4, z), (0.2, 4.2, 9.0))
        for i in range(6):
            m.box("Steel", (xl + 0.42, 5.0, z - 3.6 + i * 1.44), (0.16, 2.6 - (i % 3) * 0.5, 0.32))
            m.box("Red", (xl + 0.42, 4.8, z - 3.6 + i * 1.44), (0.22, 0.9, 0.4))
    m.box("Red", (xl + 1.6, 0.3, 13), (2.8, 4.6, 5))
    for i in range(5):
        m.box("Steel", (xl + 3.04, 0.8 + i * 0.86, 13), (0.14, 0.16, 3.6))
    zb = d / 2 - DEEP
    for y in (3.2, 7.0):
        for x in (-26, -10):
            m.box("Frame", (x, 0.3, zb - 1.4), (0.4, 10.5, 2.4))
        m.box("Frame", (-18, y, zb - 1.4), (16.4, 0.3, 2.2))
        for i in range(8):
            x = -25 + i * 2.0
            with m.at(move(x, y + 0.3, zb - 1.4) @ turn_z(90)):
                m.lathe("Tire", (1.6, -0.55, 0), [(0.9, 0.08), (1.45, 0), (1.6, 0.25), (1.6, 0.8), (1.45, 1.05), (0.9, 0.97), (0.9, 0.08)], 16, closed=False)
    colors = ("Red", "Yellow", "Curtain", "Trim", "Steel")
    for y in (3.0, 5.6, 8.2):
        m.box("Wood", (3, y, zb - 0.9), (15, 0.25, 1.7))
        for i in range(10):
            m.cyl(colors[(i + int(y)) % 5], (-3.6 + i * 1.46, y + 0.25, zb - 0.9), (-3.6 + i * 1.46, y + 1.45, zb - 0.9), 0.5, seg=12)
    # the counter by the door
    m.box("Wood", (22, 0.3, -6), (10, 3.4, 2.6))
    m.box("Trim", (22, 3.7, -6), (10.6, 0.3, 3.2))
    m.box("Frame", (25, 4.0, -6), (2.0, 1.5, 1.6))
    # the booth: a frame with strips hanging across it
    m.box("RoofUnits", (22, 0.3, 11.9), (14, 0.2, 16.4))
    for x in (15.2, 28.8):
        m.box("RoofUnits", (x, 0.5, 3.9), (0.7, 12, 0.7))
    m.box("RoofUnits", (22, 12.5, 3.9), (14.3, 0.8, 0.9))
    for i in range(6):
        m.box("Curtain", (16.2 + i * 1.1, 0.9, 3.9), (1.0, 11.6, 0.12))
    m.box("RoofUnits", (15.2, 0.5, 12), (0.35, 12, 15.6))
    for x in (-18, 4):
        for z in (-9, 9):
            hanging(m, x, h, z, 1.0)
    hanging(m, 22, h, -8, 2.6)
    return m


def bar():
    """The bar on the corner: dark clapboard, a warm window, an anchor in neon. 38 by 34."""
    m = Slack("SlackBar", rgb(54, 62, 66), rgb(150, 112, 74), 71, Neon=(MINT, "Headlight", 180), Neon2=(ROSE, "Headlight", 180),
              Inside=(rgb(92, 64, 52), "Wall"), Floor=(rgb(86, 62, 50), "Wall"), Leather=(rgb(132, 48, 46), "Vinyl"), Bottle=(rgb(84, 150, 108), "Glass"),
              Amber=(rgb(214, 142, 60), "Glass"), Green=(rgb(62, 124, 92), "Wall"))
    w, d, h = 38, 34, 12

    def front():
        m.opening(9, 0, 6.4, 9.2)
        for s in (-1, 1):
            m.box("Trim", (9 + s * 3.6, 0, -0.25), (0.8, 9.2, 0.7))
        m.box("Trim", (9, 9.2, -0.3), (9.4, 0.8, 0.8))
        with m.at(move(12.0, 0.3, -0.2) @ turn_y(-78)):  # its door stands open
            m.box("Wood", (-2.8, 0, 0), (5.6, 8.6, 0.35))
            for v in (0.6, 4.8):
                m.soft("Trim", (-2.8, v, -0.2), (4.2, 3.4, 0.16), 0.08)
        m.window(-7.5, 3.2, 15, 6.0, head=None, bars=4, cross=(0.7,), glass="WindowsShop", sash="Trim", blinds=0)
        m.box("Trim", (-7.5, 9.2, -0.3), (17, 0.8, 0.8))
        for x in (-12, -3, 14.6):
            m.sashed(x, 14.6, 4, 5.4)
        m.signboard(-5.5, 10.6, 21, 3.2, -1.0, "Wood")

    hall(m, w, d, h, front, top=22, clad=True, left=((-6, 4, 5, 5), (7, 4, 5, 5)), right=((6, 4, 5, 5),), back=((8, 5, 4, 4),))
    m.corners(w, d, 0, 22, "Trim", 1.0)
    m.gable(w, d, 22, 9, 1.5, 0.35, rows=8)
    m.gable_ends(w, d, 22, 9)
    m.flue(-12, 5, 26, 8, "Plinth")
    # the sign over the door: an anchor on an iron arm
    with m.side("front", w, d):
        z = -5.0
        m.box("Frame", (17, 19.6, -3.6), (0.4, 0.4, 7.4))
        m.beam("Frame", (17, 16.4, -0.2), (17, 19.6, -5.0), 0.24)
        for y in (19.4,):
            for a in (-1.6, 1.6):
                m.cyl("Frame", (17, 18.4, z + a), (17, 19.6, z + a), 0.08, seg=6)
        m.cyl("Wood", (16.75, 15.4, z), (17.25, 15.4, z), 3.3, seg=32)
        m.cyl("Trim", (16.85, 15.4, z), (17.15, 15.4, z), 3.55, seg=32)
        for s in (-1, 1):
            x = 17 + s * 0.42
            m.tube("Neon", [(x, 17.2, z), (x, 13.4, z)], 0.15, 8)
            m.tube("Neon", [(x, 16.4, z - 1.1), (x, 16.4, z + 1.1)], 0.15, 8)
            m.tube("Neon", [(x, 14.9, z - 1.9), (x, 13.9, z - 1.4), (x, 13.35, z), (x, 13.9, z + 1.4), (x, 14.9, z + 1.9)], 0.15, 8)
            m.tube("Neon2", [(x, 17.7 + 0.45 * math.sin(math.tau * k / 14), z + 0.45 * math.cos(math.tau * k / 14)) for k in range(14)], 0.12, 6, loop=True)
    # inside: the bar down the right, stools, bottles, booths, a pool-less back room door
    xr = w / 2 - DEEP
    m.box("Wood", (11.6, 0.3, 5), (2.8, 3.9, 19))
    m.soft("Trim", (11.3, 4.2, 5), (4.0, 0.4, 19.8), 0.12)
    m.cyl("Steel", (9.9, 1.0, -4.2), (9.9, 1.0, 14.2), 0.14, seg=8)
    for i in range(6):
        z = -2.8 + i * 3.1
        m.lathe("Steel", (8.2, 0.3, z), [(1.0, 0), (0.95, 0.15), (0.16, 0.3), (0.16, 2.6), (0.6, 2.75)], 16)
        m.lathe("Leather", (8.2, 3.0, z), [(1.0, 0), (1.12, 0.2), (1.05, 0.5), (0.4, 0.62)], 16)
    m.box("Wood", (xr - 0.7, 0.3, 5), (1.3, 3.6, 19))
    for y in (4.6, 6.8, 9.0):
        m.box("Wood", (xr - 0.6, y, 5), (1.1, 0.22, 18))
        for i in range(17):
            z = -3 + i
            k = "Bottle" if (i * 7 + int(y)) % 3 else "Amber"
            m.lathe(k, (xr - 0.55, y + 0.22, z), [(0.26, 0), (0.28, 0.1), (0.28, 0.85), (0.1, 1.15), (0.1, 1.5), (0.02, 1.5)], 8)
    xl = -w / 2 + DEEP
    for z in (-10.5, -2.5, 5.5):
        for s in (-1, 1):
            m.soft("Leather", (xl + 3.2, 0.3, z + s * 2.8), (6.0, 1.7, 1.7), 0.2)
            m.soft("Leather", (xl + 3.2, 1.9, z + s * 3.4), (6.0, 3.0, 0.6), 0.2)
        m.soft("Wood", (xl + 3.2, 2.8, z), (5.6, 0.3, 2.9), 0.1)
        m.cyl("Frame", (xl + 3.6, 0.3, z), (xl + 3.6, 2.8, z), 0.3, seg=10)
        hanging(m, xl + 3.4, h, z, 3.4)
    for z in (0, 8):
        hanging(m, 11, h, z, 2.8)
    # a round table for whoever's got work going
    m.cyl("Frame", (-1.5, 0.3, 11), (-1.5, 2.8, 11), 0.35, seg=12)
    m.lathe("Frame", (-1.5, 0.3, 11), [(1.6, 0), (1.5, 0.2), (0.3, 0.4)], 16)
    m.lathe("Wood", (-1.5, 2.8, 11), [(3.0, 0), (3.1, 0.1), (3.1, 0.35), (2.9, 0.42)], 28)
    m.lathe("Green", (-1.5, 3.2, 11), [(2.6, 0), (2.6, 0.06)], 28)
    for i in range(4):
        a = math.tau * (i + 0.5) / 4
        with m.at(move(-1.5 + 4.5 * math.cos(a), 0.3, 11 + 4.5 * math.sin(a)) @ turn_y(-math.degrees(a) + 90)):
            m.soft("Leather", (0, 1.7, 0), (2.0, 0.4, 2.0), 0.14)
            m.box("Wood", (0, 2.1, 0.9), (1.9, 2.4, 0.22))
            for sx in (-0.8, 0.8):
                for sz in (-0.8, 0.8):
                    m.box("Wood", (sx, 0, sz), (0.24, 1.7, 0.24))
    return m


def pawn():
    """The pawn shop: thin, crooked and crammed, three gold balls over the door. 26 by 32."""
    m = Slack("SlackPawn", rgb(76, 72, 82), rgb(186, 150, 82), 81, Brick=(rgb(94, 88, 100), "Wall"), Neon=(AMBER, "Headlight", 180),
              Inside=(rgb(96, 84, 78), "Wall"), Gold=(rgb(230, 180, 70), "Metal"), Teal=(rgb(70, 132, 134), "Wall"), Red=(rgb(150, 56, 54), "Wall"), Glass=(rgb(150, 196, 214), "Glass"))
    w, d, h = 26, 32, 12

    def front():
        m.opening(6.5, 0, 6, 9)
        for s in (-1, 1):
            m.box("Trim", (6.5 + s * 3.4, 0, -0.25), (0.8, 9, 0.7))
        m.box("Trim", (6.5, 9, -0.3), (8.8, 0.7, 0.8))
        m.window(-5, 2.8, 12, 6.4, head=None, bars=3, cross=(), glass="WindowsShop", sash="Trim", blinds=0)
        bars_on(m, -5, 2.8, 12, 6.4)
        m.signboard(0, 11.0, 22, 3.2, -1.0)
        for x in (-7, 0, 7):
            m.sashed(x, 17, 3.8, 5.8, "boarded" if x == 7 else "fine")

    hall(m, w, d, h, front, top=26, left=((-6, 5, 4, 4),), back=((0, 5, 4, 4),))
    m.corners(w, d, 0, 26, "Trim", 1.0)
    m.cornice((w, d), 26.4, 1.1, 1.8, 2.4)
    m.parapet((w, d), 26.3, 1.4)
    m.hut(5, 6, 26.6, (7, 7, 8), 180)
    with m.side("front", w, d):
        m.box("Frame", (10.6, 22.6, -2.6), (0.4, 0.4, 5.4))
        m.beam("Frame", (10.6, 20.0, -0.2), (10.6, 22.6, -3.8), 0.24)
        for y, z in ((21.0, -2.8), (21.0, -5.0), (19.0, -3.9)):
            m.cyl("Frame", (10.6, y + 0.9, z), (10.6, 22.6, z), 0.07, seg=6)
            m.ball("Gold", (10.6, y, z), 1.05, 18)
    xl, xr, zb = -w / 2 + DEEP, w / 2 - DEEP, d / 2 - DEEP
    m.box("Wood", (0, 0.3, 6), (18, 3.6, 2.8))
    m.box("Trim", (0, 3.9, 6), (18.6, 0.3, 3.4))
    for i in range(16):  # the cage over the counter
        m.cyl("Trim", (-8.6 + i * 1.147, 4.2, 6), (-8.6 + i * 1.147, 9.4, 6), 0.07, seg=6)
    m.box("Trim", (0, 9.4, 6), (18.6, 0.4, 0.4))
    for side, x in ((1, xl), (-1, xr)):  # shelves of everybody else's things
        for y in (2.4, 4.9, 7.4):
            m.box("Wood", (x + side * 1.1, y, -4), (2.0, 0.25, 14))
            for i in range(6):
                k = ("Teal", "Red", "Gold", "Frame", "Raw")[(i * 3 + int(y)) % 5]
                z = -9.6 + i * 2.2
                if (i + int(y)) % 3 == 0:
                    m.lathe(k, (x + side * 1.1, y + 0.25, z), [(0.45, 0), (0.75, 0.5), (0.5, 1.1), (0.28, 1.3), (0.42, 1.55), (0.2, 1.55)], 14)
                elif (i + int(y)) % 3 == 1:
                    m.soft(k, (x + side * 1.1, y + 0.25, z), (1.4, 1.2, 1.6), 0.12)
                    m.cyl("Glass", (x + side * 1.84, y + 0.85, z), (x + side * 1.78, y + 0.85, z), 0.42, seg=14)
                else:
                    m.ball(k, (x + side * 1.1, y + 0.95, z), 0.7, 12)
        for z in (-11, 3):
            m.box("Wood", (x + side * 1.1, 0.3, z), (2.0, 9.6, 0.3))
    for i in range(2):  # guitars on the back wall
        with m.at(move(-6 + i * 12, 5.6, zb - 0.3) @ turn_z(8 - 16 * i)):
            m.prism("Red" if i else "Teal", [(-1.1, 0), (-1.25, 0.7), (-0.8, 1.5), (-0.95, 2.3), (0, 2.8), (0.95, 2.3), (0.8, 1.5), (1.25, 0.7), (1.1, 0), (0, -0.4)], -0.25, 0.1, "z")
            m.box("Wood", (0, 1.6, -0.36), (0.4, 4.4, 0.2))
            m.box("Frame", (0, 5.9, -0.36), (0.6, 0.8, 0.22))
    hanging(m, -4, h, -5, 1.6)
    hanging(m, 4, h, 9, 1.6)
    return m


# --- the waterfront and the streets ---------------------------------------------------------------------------


def fish_shed():
    """An open-fronted shed on the quay with a tin roof and ice tables. 40 by 24."""
    m = Slack("SlackShed", rgb(88, 98, 104), ASH, 91, rgb(104, 112, 118), Patch=(RUST, "Metal"), Ice=(rgb(206, 226, 234), "Trim"), Fish=(rgb(120, 146, 160), "Metal"), Red=(rgb(170, 76, 62), "Wall"))
    w, d, y1 = 40, 24, 12
    for i in range(6):
        x = -w / 2 + 0.5 + i * (w - 1) / 5
        for z, top in ((-d / 2 + 0.5, y1 + 2.2), (d / 2 - 0.5, y1)):
            m.beam("Wood", (x, 0, z), (x, top, z), 0.8)
        m.beam("Wood", (x, y1 + 2.0, -d / 2), (x, y1 - 0.2, d / 2), 0.5, 0.7)
        if 0 < i < 5:
            m.beam("Wood", (x, y1 - 0.4, -d / 2 + 0.5), (x + 1.8, y1 + 1.8, -d / 2 + 0.5), 0.4)
    m.beam("Wood", (-w / 2, y1 + 2.2, -d / 2 + 0.5), (w / 2, y1 + 2.2, -d / 2 + 0.5), 0.6)
    m.box("Floor", (0, 0, 0), (w + 1, 0.3, d + 1))
    with m.side("back", w, d):
        m.clad(w, 0.3, y1 - 0.6, [(-4, 4, 4.5, 8.5)], "Body", 1.3, 0.7)
        m.sheet("Body", [(-w / 2, 0.3, 0.1), (-w / 2, y1, 0.1), (-4, y1, 0.1), (-4, 0.3, 0.1)], (0, 0, -1))
        m.sheet("Body", [(4, 0.3, 0.1), (4, y1, 0.1), (w / 2, y1, 0.1), (w / 2, 0.3, 0.1)], (0, 0, -1))
        for a, b in ((-w / 2, -4), (4, w / 2)):
            m.sheet("Inside", [(a, 0.3, 0.12), (a, y1, 0.12), (b, y1, 0.12), (b, 0.3, 0.12)], (0, 0, 1))
        for a, b in ((0.3, 4.5), (8.5, y1)):
            m.sheet("Body", [(-4, a, 0.1), (-4, b, 0.1), (4, b, 0.1), (4, a, 0.1)], (0, 0, -1))
            m.sheet("Inside", [(-4, a, 0.12), (-4, b, 0.12), (4, b, 0.12), (4, a, 0.12)], (0, 0, 1))
    for s, name in ((-1, "left"), (1, "right")):
        with m.side(name, w, d):
            m.clad(d, 0.3, 7.0, [], "Body", 1.3, 0.7)
            m.sheet("Body", [(-d / 2, 0.3, 0.1), (-d / 2, 7, 0.1), (d / 2, 7, 0.1), (d / 2, 0.3, 0.1)], (0, 0, -1))
            m.sheet("Inside", [(-d / 2, 0.3, 0.12), (-d / 2, 7, 0.12), (d / 2, 7, 0.12), (d / 2, 0.3, 0.12)], (0, 0, 1))
    n = 20
    for i in range(n):  # corrugated
        x0, x1 = -w / 2 - 1.4 + i * (w + 2.8) / n, -w / 2 - 1.4 + (i + 1) * (w + 2.8) / n
        k = "Patch" if i in (4, 5, 13) else "Roof"
        m.slab(k, [(x0, y1 + 2.9 + 0.12 * (i % 2), -d / 2 - 3), (x1, y1 + 2.9 + 0.12 * (i % 2), -d / 2 - 3), (x1, y1 + 0.35 + 0.12 * (i % 2), d / 2 + 1.4), (x0, y1 + 0.35 + 0.12 * (i % 2), d / 2 + 1.4)], 0.26)
    for x in (-13, 0, 13):  # the tables
        with m.at(move(x, 0.3, -6)):
            m.box("Wood", (0, 2.4, 0), (9, 0.3, 4.6))
            for sx in (-4.1, 4.1):
                m.box("Wood", (sx, 0, 0), (0.4, 2.4, 4.2))
            for s in (-1, 1):
                m.box("Wood", (0, 2.7, s * 2.2), (9, 0.6, 0.25))
            m.soft("Ice", (0, 2.7, 0), (8.6, 0.5, 4.1), 0.18)
            for i in range(5):
                with m.at(move(-3.2 + i * 1.6, 3.28, 0.2 * (i % 2)) @ turn_y(8 * (i % 3) - 8)):
                    m.loft("Fish", [[(r * a, r2 * b, z) for a, b in ((-1, 0), (-0.7, 0.8), (0, 1), (0.7, 0.8), (1, 0), (0, -0.5))]
                                    for r, r2, z in ((0.04, 0.04, -1.6), (0.34, 0.22, -1.0), (0.42, 0.26, -0.3), (0.26, 0.18, 0.7), (0.08, 0.08, 1.2))])
                    m.slab("Fish", [(-0.05, 0, 1.15), (0.05, 0, 1.15), (0.5, 0.05, 1.8), (-0.5, 0.05, 1.8)], 0.08)
    for x, z, n in ((-16, 6, 3), (-11.5, 7, 2), (14, 6.5, 3)):
        for k in range(n):
            with m.at(move(x + 0.2 * k, 0.3 + k * 1.7, z) @ turn_y(k * 7)):
                m.box("Red" if k % 2 else "Raw", (0, 0, 0), (3.6, 0.25, 2.6))
                for s in (-1, 1):
                    m.box("Red" if k % 2 else "Raw", (0, 0.25, s * 1.2), (3.6, 1.4, 0.2))
                    m.box("Red" if k % 2 else "Raw", (s * 1.7, 0.25, 0), (0.2, 1.4, 2.2))
    for x in (-10, 10):
        hanging(m, x, y1 + 1.2, -4, 1.4)
    return m


def pier():
    """24 studs of pier, 14 wide, running along z: planks on pilings that go down into the water."""
    m = Slack("SlackPier", COAL, ASH, 95, Rope=(rgb(176, 150, 108), "Wall"))
    for i in range(20):
        z = -12 + (i + 0.5) * 1.2
        j = m.rng.uniform(-0.25, 0.25)
        m.box("Wood" if i % 5 else "Under", (j, 0.68, z), (14, 0.32, 1.1))
    for x in (-5.6, 0, 5.6):
        m.box("Under", (x, -0.1, 0), (0.7, 0.78, 24))
    for z in (-8, 4):
        m.box("Under", (0, -0.9, z), (14.2, 0.8, 0.9))
        for s in (-1, 1):
            m.cyl("Wood", (s * 6.7, -18, z), (s * 6.7, 3.4, z), 0.72, seg=12)
            m.lathe("Frame", (s * 6.7, 3.3, z), [(0.8, 0), (0.8, 0.25), (0.3, 0.55)], 12)
            for k in range(3):
                m.lathe("Rope", (s * 6.7, 1.7 + k * 0.26, z), [(0.72, 0), (0.88, 0.05), (0.88, 0.19), (0.72, 0.24)], 12, closed=False)
        m.beam("Under", (-6.7, -7, z), (6.7, -1, z), 0.4, 0.5)
    return m


def lamp():
    """A street lamp with a crooked neck."""
    m = Slack("SlackLamp", COAL, ASH, 97)
    m.lathe("Frame", (0, 0, 0), [(1.1, 0), (1.1, 0.35), (0.75, 0.6), (0.6, 1.8), (0.42, 2.2), (0.36, 13.0), (0.44, 13.1), (0.44, 13.5), (0.3, 13.7)], 14)
    m.tube("Frame", [(0, 13.4, 0), (0, 15.2, -0.3), (0, 16.3, -1.5), (0, 16.4, -3.0), (0, 15.8, -4.2)], 0.24, 10)
    m.lathe("Frame", (0, 14.6, -4.3), [(1.7, 0), (1.55, 0.25), (0.6, 0.95), (0.3, 1.3), (0.2, 1.5)], 18)
    m.lathe("Lamp", (0, 14.1, -4.3), [(0.35, 0), (0.75, 0.15), (0.85, 0.5)], 16)
    for a in (0.0, 0.6):
        m.beam("Frame", (0, 12.0 + a, -0.2), (0, 15.6 + a * 0.4, -2.6 - a), 0.1)
    return m


def fence():
    """12 studs of board fence, a little uneven."""
    m = Slack("SlackFence", rgb(84, 80, 82), ASH, 99)
    for s in (-1, 1):
        m.box("Under", (s * 5.8, 0, 0.35), (0.6, 6.4, 0.6))
    for y in (1.4, 4.9):
        m.box("Under", (0, y, 0.25), (12, 0.5, 0.3))
    for i in range(11):
        x = -6 + (i + 0.5) * 12 / 11
        h = 6.4 + m.rng.uniform(-0.35, 0.35)
        with m.at(move(x, 0, -0.05) @ turn_z(m.rng.uniform(-1.6, 1.6))):
            m.prism("Body", [(-0.49, 0.1), (-0.49, h - 0.4), (0, h), (0.49, h - 0.4), (0.49, 0.1)], -0.14, 0.12, "z")
    return m


def dumpster():
    m = Slack("SlackDumpster", rgb(66, 84, 82), ASH, 101, Bag=(rgb(44, 44, 52), "Vinyl", 180), Tire=(TIRE, "Tire"))
    m.hexa("Body", [(-4, 0.7, -2.2), (4, 0.7, -2.2), (4, 0.7, 2.4), (-4, 0.7, 2.4), (-4.3, 4.4, -2.8), (4.3, 4.4, -2.8), (4.3, 5.2, 2.6), (-4.3, 5.2, 2.6)])
    for x in (-3, -1, 1, 3):
        m.hexa("Body", [(x - 0.2, 0.9, -2.5), (x + 0.2, 0.9, -2.5), (x + 0.2, 0.9, -2.1), (x - 0.2, 0.9, -2.1), (x - 0.2, 4.2, -3.05), (x + 0.2, 4.2, -3.05), (x + 0.2, 4.2, -2.6), (x - 0.2, 4.2, -2.6)])
    m.box("Frame", (0, 4.3, -2.95), (9, 0.35, 0.35))
    m.slab("Frame", [(-4.4, 4.62, -2.9), (-0.1, 4.62, -2.9), (-0.1, 5.42, 2.7), (-4.4, 5.42, 2.7)], 0.22)
    with m.at(move(0, 5.4, 2.6) @ turn_x(52)):
        m.box("Frame", (2.25, -0.1, -2.7), (4.3, 0.22, 5.4))
    for x, z, r in ((1.4, -0.6, 1.3), (2.9, 0.8, 1.2)):
        m.ball("Bag", (x, 4.7, z), r, 12, 0.8)
    m.ball("Bag", (-5.8, 1.0, -0.8), 1.3, 12, 0.8)
    m.lathe("Bag", (-5.8, 1.9, -0.8), [(0.4, 0), (0.16, 0.25), (0.4, 0.6)], 8)
    for s in (-1, 1):
        m.box("Frame", (s * 4.5, 3.0, 0), (0.5, 0.5, 3.0))
        for z in (-1.4, 1.6):
            m.cyl("Tire", (s * 3.4 - 0.2, 0.4, z), (s * 3.4 + 0.2, 0.4, z), 0.4, seg=12)
    return m


def junk():
    """Barrels, a pallet, tires and a crate, the way things end up behind a building."""
    m = Slack("SlackJunk", rgb(92, 104, 110), ASH, 103, Tire=(TIRE, "Tire"), Patch=(RUST, "Metal"))
    for x, z, k in ((-3.2, 0.6, "Body"), (-0.6, 1.5, "Patch")):
        m.lathe(k, (x, 0, z), [(1.15, 0), (1.15, 0.9), (1.23, 1.0), (1.15, 1.1), (1.15, 2.1), (1.23, 2.2), (1.15, 2.3), (1.15, 3.3), (1.05, 3.4), (1.05, 3.28)], 20)
    for i in range(3):
        m.lathe("Tire", (2.6, i * 1.0, 0.8), [(1.0, 0.1), (1.75, 0), (1.95, 0.28), (1.95, 0.72), (1.75, 1.0), (1.0, 0.9), (1.0, 0.1)], 18, closed=False)
    with m.at(move(0.4, 0.1, -2.6) @ turn_x(-6) @ turn_y(9)):
        for z in (-1.8, 0, 1.8):
            m.box("Raw", (0, 0, z), (4.4, 0.45, 0.4))
        for i in range(5):
            m.box("Raw", (-1.9 + i * 0.95, 0.45, 0), (0.72, 0.18, 4.2))
    m.soft("Wood", (-3.6, 0, -2.6), (2.6, 2.4, 2.6), 0.08)
    for s in (-1, 1):
        for t in (-1, 1):
            m.box("Raw", (-3.6 + s * 1.14, -0.0, -2.6 + t * 1.14), (0.42, 2.45, 0.42))
    return m


def wreck():
    """A stripped car up on blocks: original, and nobody's model in particular."""
    m = Slack("SlackWreck", rgb(120, 96, 84), ASH, 107, Patch=(RUST, "Metal"), Tire=(TIRE, "Tire"), Seat=(rgb(70, 60, 58), "Vinyl"))
    side = [(-7.6, 1.6), (-7.7, 3.0), (-7.2, 3.5), (-3.0, 3.9), (3.9, 3.95), (7.2, 3.7), (7.7, 3.1), (7.6, 1.6)]
    m.prism("Body", [(z, y) for z, y in side], -3.1, 3.1, "x")
    for s in (-1, 1):  # empty arches
        for z in (-4.8, 4.8):
            m.cyl("Frame", (s * 3.14, 1.9, z), (s * 2.2, 1.9, z), 1.55, seg=20)
        m.box("Patch", (s * 3.13, 1.7, 0.2), (0.12, 1.9, 4.2))
        m.beam("Body", (s * 2.7, 3.9, -2.7), (s * 2.3, 6.1, -0.9), 0.3)
        m.beam("Body", (s * 2.7, 3.9, 3.8), (s * 2.3, 6.1, 2.2), 0.4)
        m.beam("Body", (s * 2.6, 3.9, 0.6), (s * 2.35, 6.1, 0.6), 0.3)
        for z in (-4.8, 4.8):
            m.box("Plinth", (s * 2.2, 0, z), (1.6, 0.8, 1.0))
            m.box("Plinth", (s * 2.2, 0.8, z), (1.0, 0.8, 1.6))
    m.soft("Body", (0, 6.0, 0.65), (5.0, 0.35, 3.6), 0.15)
    with m.at(move(0, 3.8, -3.0) @ turn_x(38)):
        m.soft("Patch", (0, 0, -2.1), (5.6, 0.25, 4.0), 0.1)
    m.box("Frame", (0, 3.4, -5.2), (4.4, 0.5, 3.2))
    for x in (-1.3, 1.3):
        m.soft("Seat", (x, 3.7, 0.6), (1.9, 0.7, 1.8), 0.2)
        m.soft("Seat", (x, 4.0, 1.6), (1.9, 2.0, 0.5), 0.2)
        m.cyl("Glass" if "Glass" in m.batches else "Steel", (x * 1.6, 2.8, -7.75), (x * 1.6, 2.8, -7.5), 0.6, seg=14)
    m.box("Steel", (0, 1.5, -7.9), (6.2, 0.6, 0.4))
    m.lathe("Tire", (5.4, 0, 3.6), [(1.0, 0.1), (1.75, 0), (1.95, 0.28), (1.95, 0.72), (1.75, 1.0), (1.0, 0.9), (1.0, 0.1)], 18, closed=False)
    return m


def arch():
    """The way in: SLACKWATER's board between two dock pilings over a road 36 wide. The board is blank
    here; the map writes on it."""
    m = Slack("SlackArch", COAL, rgb(150, 112, 74), 109, Rope=(rgb(176, 150, 108), "Wall"), Neon=(MINT, "Headlight", 180))
    for s in (-1, 1):
        for o, h in ((0, 25), (3.0, 17), (-0.4, 12)):
            z = 0 if o >= 0 else 2.6
            x = s * (22.5 + max(0, o))
            m.cyl("Wood", (x, 0, z), (x, h, z), 1.15, 1.0, 14)
            m.lathe("Frame", (x, h - 0.1, z), [(1.12, 0), (1.12, 0.3), (0.4, 0.8)], 14)
        for y in (5, 5.35, 5.7, 14, 14.35):
            m.sweep("Rope", (6.0, 5.4, 1.2, 4), [(0, y), (0.28, y + 0.05), (0.28, y + 0.28), (0, y + 0.33)], s * 23.9, 0.9)
        m.beam("Wood", (s * 22.5, 16, 0), (s * 17, 21.4, 0), 0.7)
    m.beam("Wood", (-23.5, 21.8, 0), (23.5, 21.8, 0), 1.1, 1.1)
    m.beam("Wood", (-23.5, 16.2, 0.2), (23.5, 16.2, 0.2), 0.8, 0.8)
    m.box("Frame", (0, 16.8, 0), (32, 4.5, 0.9))
    for s in (-1, 1):
        m.tube("Neon", [(-15.6, 17.1, s * 0.6), (-15.6, 21.0, s * 0.6), (15.6, 21.0, s * 0.6), (15.6, 17.1, s * 0.6)], 0.14, 8, loop=True)
    # an anchor on top
    m.cyl("Frame", (0, 22.2, 0), (0, 27.4, 0), 0.34, seg=10)
    m.cyl("Frame", (-1.9, 26.2, 0), (1.9, 26.2, 0), 0.28, seg=10)
    m.tube("Frame", [(-3.0, 24.6, 0), (-2.5, 23.4, 0), (-1.4, 22.7, 0), (0, 22.4, 0), (1.4, 22.7, 0), (2.5, 23.4, 0), (3.0, 24.6, 0)], 0.36, 10)
    m.tube("Frame", [(0.75 * math.cos(math.tau * k / 16), 28.0 + 0.75 * math.sin(math.tau * k / 16), 0) for k in range(16)], 0.2, 8, loop=True)
    return m


def pole():
    """A power pole, leaning a little; the map hangs the wires."""
    m = Slack("SlackPole", COAL, ASH, 113, Cup=(rgb(150, 176, 170), "Glass"))
    m.cyl("Wood", (0, 0, 0), (0, 30, 0), 0.7, 0.48, 12)
    for y, w in ((27.5, 9), (24.5, 7)):
        m.box("Wood", (0, y, -0.5), (w, 0.6, 0.5))
        for s in (-1, 1):
            m.beam("Frame", (s * w * 0.3, y, -0.5), (0, y - 1.8, -0.4), 0.16)
            for t in (0.46, 0.24):
                m.lathe("Cup", (s * w * t, y + 0.6, -0.5), [(0.12, 0), (0.12, 0.2), (0.3, 0.25), (0.3, 0.5), (0.16, 0.6), (0.26, 0.7), (0.1, 0.9)], 10)
    m.lathe("RoofUnits", (1.5, 19.5, 0), [(0.9, 0), (1.0, 0.15), (1.0, 3.2), (0.85, 3.4), (0.3, 3.6)], 16)
    m.box("Frame", (0.7, 20.4, 0), (0.5, 1.4, 0.6))
    for i in range(5):
        m.box("Frame", ((0.75 if i % 2 else -0.75), 8 + i * 1.6, 0), (0.9, 0.16, 0.16))
    return m


MAKERS = [tall_house, worn_house, row_house, low_house, rooms, guns, body_shop, bar, pawn, fish_shed, pier, lamp, fence, dumpster, junk, wreck, arch, pole]


def around(x, y, z, look=8, lens=34):
    return [("a", (-x, y, -z), (0, look, 0), lens), ("b", (x, y * 1.1, z), (0, look, 0), lens)]


VIEWS = {
    "SlackHouseTall": around(48, 24, 62, 18), "SlackHouseWorn": around(46, 22, 58, 13), "SlackHouseRow": around(50, 30, 70, 16),
    "SlackHouseLow": around(40, 20, 52, 7), "SlackRooms": around(60, 36, 84, 24),
    "SlackGuns": [("a", (-36, 14, -58), (0, 9, 0), 34), ("in", (0, 7.5, -20), (0, 5, 10), 18)],
    "SlackBody": [("a", (-44, 18, -72), (0, 9, 0), 34), ("in", (4, 8, -24), (-6, 5, 10), 16)],
    "SlackBar": [("a", (-36, 16, -58), (0, 12, 0), 34), ("in", (4, 8, -15.5), (-2, 4, 10), 16)],
    "SlackPawn": [("a", (-32, 16, -56), (0, 13, 0), 34), ("in", (5, 7.5, -15), (-1, 5, 10), 16)],
    "SlackShed": [("a", (-28, 13, -42), (0, 5, 0), 34)], "SlackPier": [("a", (-22, 14, -28), (0, -2, 0), 34)],
    "SlackLamp": [("a", (-16, 9, -20), (0, 8, 0), 34)], "SlackFence": [("a", (-7, 6, -14), (0, 3, 0), 34)],
    "SlackDumpster": [("a", (-10, 9, -15), (0, 3, 0), 34)], "SlackJunk": [("a", (-7, 8, -12), (0, 1.5, 0), 34)],
    "SlackWreck": [("a", (-16, 10, -20), (0, 3, 0), 34)], "SlackArch": [("a", (-30, 14, -66), (0, 14, 0), 34)], "SlackPole": [("a", (-20, 14, -34), (0, 15, 0), 34)],
}

if __name__ == "__main__":
    build(MAKERS, "Slackwater", VIEWS)
