"""The Sunset Motel, remade for the city: a three-story brick motor hotel. A rounded corner tower with the
lobby in it and a tall MOTEL sign on its front, two open galleries of rooms under a flat roof, and a brick
stair tower at the other end.

    blender --background --python art/blender/motel.py                       (writes Motel.fbx and MotelSolids.luau)
    blender --background --python art/blender/motel.py -- preview <folder>

The meshes are only looked at. What's walked on and bumped into is a list of plain blocks (`solid`), written
to src/tools/MotelSolids.luau: the floors are flat, the walls are straight, and every flight of stairs is one
smooth ramp through the middle of its steps, so nobody catches on a tread or a rail post.

The crash pad's door (MapRooms' CRASH_PADS "ROOM 7") fills the ground-floor doorway at x = 20.
"""

import math
import os
import sys

from mathutils import Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import finekit  # noqa: E402
import kit  # noqa: E402
from finekit import DEEP, LAMP, LEAF, LIT, Fine, rgb, rounded  # noqa: E402
from kit import move, turn_y  # noqa: E402

BRICK, STONE, CREAM = rgb(180, 104, 84), rgb(226, 212, 188), rgb(244, 234, 212)
TEAL, IRON, WALK = rgb(44, 128, 132), rgb(52, 56, 66), rgb(188, 182, 172)

FLOOR, STORY, THICK = 0.5, 12.0, 0.8  # the walk's height off the lot, a story, a gallery's slab
FLOORS = [FLOOR, FLOOR + STORY, FLOOR + 2 * STORY]
ROOF = FLOOR + 3 * STORY
WALL, EDGE = -13.0, -22.0  # the rooms' front wall, the galleries' outer edge
LEFT, RIGHT = -33.0, 55.0  # the rooms run from the lobby tower to the stairs
DOORS = [-29.6 + i * 12.4 for i in range(7)]  # the fifth is ROOM 7
PAD = 4
# the stair tower: two flights side by side, the near one (by the rooms) arriving, the far one leaving
SX0, SX1 = 55.0, 69.6
NEAR, FAR, WIDE = (55.3, 61.5), (62.1, 68.3), 6.2
FOOT, HEAD, BACK = -17.0, -7.0, -1.4  # where the flights start (z), where they turn, the back wall
STEPS, RISE = 10, 0.6

SOLIDS = []


def solid(at, size, kind="wall", pitch=0.0):
    """A block that's bumped into: `at` is the middle of its underside (of the block itself, if it's tilted).
    wall: stops the camera too; rail: seen past; ramp: the same as a wall, tilted `pitch` degrees about x."""
    x, y, z = at
    SOLIDS.append((kind, (x, y if pitch else y + size[1] / 2, z), size, pitch))


# --- pieces -----------------------------------------------------------------------------------------------

def rail(m, a, b, y, posts=True):
    """An iron railing along a floor from a to b (x, z): a flat handrail, balusters, a low bar."""
    (ax, az), (bx, bz) = a, b
    long = math.hypot(bx - ax, bz - az)
    yaw = math.degrees(math.atan2(az - bz, bx - ax))
    with m.at(move((ax + bx) / 2, y, (az + bz) / 2) @ turn_y(yaw)):
        m.soft("Rail", (0, 3.3, 0), (long, 0.28, 0.46), 0.08)
        m.box("Frame", (0, 2.72, 0), (long, 0.14, 0.14))
        m.box("Frame", (0, 0.34, 0), (long, 0.16, 0.16))
        n = max(2, round(long / 0.95))
        for i in range(1, n):
            m.box("Frame", (-long / 2 + long * i / n, 0.5, 0), (0.13, 2.22, 0.13))
        if posts:
            for s in (-1, 1):
                m.box("Frame", (s * (long / 2 - 0.14), 0, 0), (0.28, 3.3, 0.28))
    cx, cz = (ax + bx) / 2, (az + bz) / 2
    solid((cx, y, cz), (long, 3.6, 0.4) if abs(bx - ax) > abs(bz - az) else (0.4, 3.6, long), "rail")


def slope_rail(m, x, z0, y0, z1, y1):
    """The same up a flight, over its step noses from (z0, y0) to (z1, y1)."""
    for key, up, w, h in (("Rail", 3.45, 0.46, 0.28), ("Frame", 2.8, 0.14, 0.14), ("Frame", 0.75, 0.16, 0.16)):
        m.beam(key, (x, y0 + up, z0), (x, y1 + up, z1), w, h)
    n = round(abs(z1 - z0))
    for i in range(n + 1):
        t = i / n
        thick = 0.28 if i in (0, n) else 0.13
        low = 0.0 if i in (0, n) else 0.8
        m.box("Frame", (x, y0 + (y1 - y0) * t + low, z0 + (z1 - z0) * t), (thick, 3.35 - low, thick))
    long, angle = math.hypot(z1 - z0, y1 - y0), math.degrees(math.atan2(y1 - y0, z1 - z0))
    solid((x, (y0 + y1) / 2 + 1.8, (z0 + z1) / 2), (0.4, 3.4, abs(long)), "rail", -angle if z1 > z0 else 180 - angle)


def flight(m, span, y, up, ground=False):
    """Ten steps from y to y + 6; `up` is 1 toward the back, -1 toward the front."""
    x0, x1 = span
    z = lambda t: FOOT + t if up > 0 else HEAD - t  # noqa: E731
    line = [(z(0), y)]
    for i in range(STEPS):
        line += [(z(i), y + RISE * (i + 1)), (z(i + 1), y + RISE * (i + 1))]
    top = y + RISE * STEPS
    line += [(z(STEPS), 0.0), (z(0), 0.0)] if ground else [(z(STEPS), top - THICK), (z(1.3), y)]
    m.prism("Deck", line, x0, x1, "x")
    for i in range(STEPS):  # a worn strip on every nose
        a, b = sorted((z(i) + up * 0.1, z(i) + up * 0.32))
        m.box("Nosing", ((x0 + x1) / 2, y + RISE * (i + 1) - 0.01, (a + b) / 2), (x1 - x0 - 0.7, 0.05, b - a))
    # one ramp from half a step before the first to half a step before the top
    a, b = z(-0.5), z(STEPS - 0.5)
    long, angle = math.hypot(b - a, top - y), math.atan2(top - y, abs(b - a))
    t = 1.0
    mid = ((a + b) / 2 + up * math.sin(angle) * t / 2, (y + top) / 2 - math.cos(angle) * t / 2)
    solid(((x0 + x1) / 2, mid[1], mid[0]), (x1 - x0, t, long), "ramp", -math.degrees(angle) * up)


def letter(m, ch, h, w, t=0.62):
    """A block letter standing on the frame's origin, facing -Z."""
    k = "Lamp"
    bar = lambda x, y, wide, high: m.box(k, (x, y, -0.16), (wide, high, 0.32))  # noqa: E731
    e = w / 2 - t / 2
    if ch == "M":
        for s in (-1, 1):
            bar(s * e, 0, t, h)
            m.hexa(k, [(s * (e - t / 2), h, -0.32), (s * (e - t / 2), h - t * 1.5, -0.32), (0, h * 0.34, -0.32), (0, h * 0.34 + t * 1.5, -0.32),
                       (s * (e - t / 2), h, 0), (s * (e - t / 2), h - t * 1.5, 0), (0, h * 0.34, 0), (0, h * 0.34 + t * 1.5, 0)])
    elif ch == "O":
        out, inn = rounded(w, h, 1.0, 4, 0, h / 2), rounded(w - 2 * t, h - 2 * t, 0.5, 4, 0, h / 2)
        n = len(out)
        for i in range(n):
            q = [out[i], out[(i + 1) % n], inn[(i + 1) % n], inn[i]]
            m.hexa(k, [(x, y, -0.32) for x, y in q] + [(x, y, 0) for x, y in q])
    elif ch == "T":
        bar(0, h - t, w, t)
        bar(0, 0, t, h - t)
    else:  # E, L: their stems on the reader's left, which is +x seen from the front
        bar(e, 0, t, h)
        for y in (0, (h - t) / 2, h - t) if ch == "E" else (0,):
            bar(-t / 2, y, w - t, t)


# --- the corner tower ---------------------------------------------------------------------------------------

LOBBY = (24.0, 37.0, 5.0, 5)
LX, LZ, LTOP = -45.0, -5.5, 41.0


def lobby(m):
    w, d, r, seg = LOBBY
    m.block("Dark", (w - 1.4, d - 1.4, r - 0.7, seg), 0.3, LTOP - 1, LX, LZ)
    # the wall, in rings: stone to the street, brick over it, and glass that runs round the corner
    def ring(key, y0, y1, out=0.0):
        m.sweep(key, LOBBY, [(out, y0), (out, y1), (-0.6, y1), (-0.6, y0)], LX, LZ)

    ring("Stone", 0.0, 2.0, 0.25)
    ring("Stone", 10.0, 13.4)
    bands = [(13.4, 15.4), (21.4, 27.4), (33.4, LTOP)]
    for a, b in bands:
        ring("Body", a, b)
    for y in (13.0, 21.3, 26.9, 33.3):
        m.sweep("Trim", LOBBY, [(-0.2, y), (0.42, y), (0.42, y + 0.45), (0.25, y + 0.65), (-0.2, y + 0.65)], LX, LZ)
    for y in (23.4, 24.4, 35.6, 36.6):  # speed lines
        m.sweep("Accent", LOBBY, [(-0.2, y), (0.16, y), (0.16, y + 0.35), (-0.2, y + 0.35)], LX, LZ)
    # the glass, pane by pane round the plan
    plan = rounded(w - 1.0, d - 1.0, r - 0.5, seg, LX, LZ)
    points = []
    for i, p in enumerate(plan):
        q = plan[(i + 1) % len(plan)]
        long = math.hypot(q[0] - p[0], q[1] - p[1])
        n = max(1, round(long / 3.9)) if long > 2 else 1
        points += [(p[0] + (q[0] - p[0]) * k / n, p[1] + (q[1] - p[1]) * k / n) for k in range(n)]
    bars = {y: [(0, 99)] for y in (2.0, 15.4, 27.4)}
    for i, p in enumerate(points):
        q = points[(i + 1) % len(points)]
        if (p[0] + q[0]) / 2 > LX + w / 2 - 1.5 and (p[1] + q[1]) / 2 > WALL - 0.3:
            continue  # (against the rooms)
        cx, cz = (p[0] + q[0]) / 2 - LX, (p[1] + q[1]) / 2 - LZ
        for y0, y1, key in ((2.0, 10.0, "WindowsShop"), (15.4, 21.4, None), (27.4, 33.4, None)):
            glass = key or (m.lit.choice(LIT) if m.lit.random() < 0.6 else "Windows")
            m.sheet(glass, [(p[0], y0, p[1]), (p[0], y1, p[1]), (q[0], y1, q[1]), (q[0], y0, q[1])], (cx, 0, cz))
            key = "Frame" if y0 < 3 else "Sash"
            if min(math.hypot(p[0] - o[0], p[1] - o[1]) for o in bars[y0]) > 2.5:  # (not every facet of a corner)
                m.beam(key, (p[0], y0, p[1]), (p[0], y1, p[1]), 0.34)
                bars[y0].append(p)
            for y in ((7.6,) if y0 < 3 else (y0 + 3.9,)):
                m.beam(key, (p[0], y, p[1]), (q[0], y, q[1]), 0.24)
    # top: a cornice and a parapet behind it
    m.cornice(LOBBY, LTOP, 0.9, 1.7, 0, cx=LX, cz=LZ)
    m.parapet(LOBBY, LTOP, 1.3, 0.8, cx=LX, cz=LZ)
    # the way in: a frame of its own, glass doors, a rounded canopy with lights under it
    front = LZ - d / 2
    with m.at(move(LX - 1, 0, front)):
        m.box("Frame", (0, FLOOR, -0.03), (8.6, 9.2, 0.54))
        for s in (-1, 1):
            m.sheet("Door", [(s * 0.2, 1.3, -0.36), (s * 0.2, 7.9, -0.36), (s * 3.9, 7.9, -0.36), (s * 3.9, 1.3, -0.36)], (0, 0, -1))
            m.cyl("Rail", (s * 0.75, 3.4, -0.55), (s * 0.75, 6.2, -0.55), 0.12, seg=8)
            for y in (3.5, 6.0):
                m.box("Rail", (s * 0.75, y, -0.42), (0.14, 0.14, 0.3))
        m.sheet("Door", [(-3.9, 8.25, -0.36), (-3.9, 9.3, -0.36), (3.9, 9.3, -0.36), (3.9, 8.25, -0.36)], (0, 0, -1))
        c = (19.0, 8.0, 2.4, 6)
        m.block("Accent", c, 10.5, 12.0, 0, -4.2)
        for y in (10.44, 11.62):
            m.sweep("Trim", c, [(-0.3, y), (0.2, y), (0.2, y + 0.3), (-0.3, y + 0.3)], 0, -4.2)
        m.block("Roof", (18.2, 7.2, 2.0, 6), 12.0, 12.12, 0, -4.2)
        m.block("Lamp", (14.0, 4.4, 1.2, 4), 10.36, 10.52, 0, -4.2)
        for s in (-1, 1):
            m.lathe("Trim", (s * 7.4, FLOOR, -6.6), [(0.85, 0), (0.85, 0.5), (0.5, 0.75), (0.5, 9.3), (0.8, 9.75), (0.8, 10.0)], 16)
            solid((LX - 1 + s * 7.4, 0, front - 6.6), (1.0, 10.5, 1.0))
            m.lathe("Trim", (s * 5.6, FLOOR, -1.5), [(0.95, 0), (1.25, 1.7), (1.35, 1.7), (1.35, 2.0), (1.1, 2.0), (1.1, 1.8)], 16)
            m.puff("Leaves", (s * 5.6, FLOOR + 2.7, -1.5), 1.2, 1.0, 2)
            solid((LX - 1 + s * 5.6, 0, front - 1.5), (2.2, 3.8, 2.2), "rail")
        m.box("Mat", (0, FLOOR, -2.6), (6.0, 0.06, 3.2))
        solid((0 + LX - 1, 10.5, front - 4.2), (19.0, 1.6, 8.0))
    # the sign: a fin off the front with letters on both sides
    x, z, y0, y1 = LX + 7.2, front - 2.35, 14.6, 39.0
    fin = [(-2.3, y0 + 1.4), (-0.9, y0), (2.5, y0), (2.5, y1), (1.0, y1)] + [(-2.3 + 3.3 * (1 - math.cos(a)), y1 - 3.3 + 3.3 * math.sin(a)) for a in [math.radians(75 - 15 * i) for i in range(6)]]
    grow = lambda k: [(u * (1 + k / 2.4), (v - 26.8) * (1 + k / 12.2) + 26.8) for u, v in fin]  # noqa: E731
    with m.at(move(x, 0, z)):
        m.prism("Accent", fin, -0.55, 0.55, "x")
        m.prism("Trim", grow(0.28), -0.3, 0.3, "x")
        for y in (18, 27, 35.6):
            m.box("Frame", (0, y, 2.3), (0.5, 0.5, 1.6))
        for s in (-1, 1):
            with m.at(move(s * 0.55, 0, 0) @ turn_y(-90 * s)):
                for i, ch in enumerate("MOTEL"):
                    with m.at(move(0, 32.0 - i * 4.05, 0)):
                        letter(m, ch, 3.3, 3.2)
    solid((x, y0, z), (1.1, y1 - y0, 4.8), "rail")
    # bumped into: a cross of two blocks and the four round corners
    solid((LX, 0, LZ), (w, LTOP + 1.3, d - 2 * r))
    solid((LX, 0, LZ), (w - 2 * r, LTOP + 1.3, d))
    for sx in (-1, 1):
        for sz in (-1, 1):
            solid((LX + sx * (w / 2 - r), 0, LZ + sz * (d / 2 - r)), (2 * r, LTOP + 1.3, 2 * r), "round")


# --- the rooms -----------------------------------------------------------------------------------------------

def rooms(m):
    x0, x1 = LEFT - 3, RIGHT
    cx, long = (x0 + x1) / 2, x1 - x0
    m.box("Body", ((x0 + x1) / 2, 0, 0), (long - 2 * DEEP, ROOF, 26 - 2 * DEEP))
    for f, y in enumerate(FLOORS):
        wall = "Stone" if f == 0 else "Body"
        low, high = (0, 12.4) if f == 0 else (y - 0.1, y + 11.9 if f == 1 else ROOF + 0.2)
        with m.at(move(cx, 0, WALL)):
            for i, door in enumerate(DOORS):
                u = door - cx
                m.opening(u, y, 5.0, 8.1)
                for s in (-1, 1):
                    m.box("Sash", (u + s * 2.75, y, -0.14), (0.5, 8.6, 0.28))
                m.box("Sash", (u, y + 8.1, -0.14), (5.0, 0.5, 0.28))
                if f == 0 and i == PAD:  # the game's own door goes here
                    m.sheet("Dark", [(u - 2.5, y, 0.6), (u - 2.5, y + 8.1, 0.6), (u + 2.5, y + 8.1, 0.6), (u + 2.5, y, 0.6)], (0, 0, -1))
                else:
                    m.box("MotelDoors", (u, y, 0.5), (5.0, 8.1, 0.4))
                    for v, h in ((0.7, 2.6), (3.9, 3.5)):  # two sunk panels, drawn as raised frames
                        for s in (-1, 1):
                            m.box("MotelDoors", (u + s * 1.65, y + v, 0.24), (0.3, h, 0.14))
                            m.box("MotelDoors", (u, y + v + (h - 0.3 if s > 0 else 0), 0.24), (3.0, 0.3, 0.14))
                    m.puff("Brass", (u - 2.0, y + 3.6, 0.1), 0.2, 1, 1)
                    m.box("Brass", (u - 2.0, y + 3.2, 0.24), (0.42, 0.9, 0.1))
                    m.soft("Brass", (u, y + 6.3, 0.2), (0.9, 0.55, 0.14), 0.05)
                    m.box("Sill", (u, y, 0.05), (5.0, 0.12, 0.5))
                w = u + 6.1
                m.window(w, y + 3.1, 4.6, 5.0, wall=wall, head="flat" if f else None, bars=1, cross=(), chance=0.6, blinds=0.5)
                # its air conditioner, through the wall under it
                m.soft("RoofUnits", (w, y + 0.75, -0.3), (3.0, 1.5, 0.7), 0.08)
                for k in range(3):
                    m.box("Frame", (w, y + 1.05 + k * 0.38, -0.66), (2.4, 0.14, 0.08))
                # a lamp by the door
                m.box("Frame", (u + 3.45, y + 6.3, -0.14), (0.44, 1.2, 0.28))
                m.soft("Lamp", (u + 3.45, y + 6.45, -0.44), (0.5, 0.9, 0.34), 0.1)
            m.facade(wall, long, low, high)
        # the back: smaller windows, pipes
        with m.at(move(cx, 0, 13) @ turn_y(180)):
            for i, door in enumerate(DOORS):
                u = -(door - cx)
                for v, w in ((-4.2, 4.6), (2.2, 2.4)):
                    m.window(u + v, y + 3.4, w, 4.6 if w > 3 else 3.0, wall=wall, head="flat" if f else None, bars=1 if w > 3 else 0)
            m.facade(wall, long, low, high)
        with m.at(move(RIGHT, 0, 6.5) @ turn_y(-90)):
            m.window(0, y + 3.2, 4.6, 5.0, wall=wall, head="flat" if f else None)
            m.facade(wall, 13.0, low, high)
    with m.at(move(RIGHT, 0, -6.5) @ turn_y(-90)):  # the side the stairs are on
        m.facade("Stone", 13.0, 0, 12.4)
        m.facade("Body", 13.0, 12.4, ROOF + 0.2)
    # string courses along the back and round its corner, and the cornice
    course = lambda y, o: [(o, y), (o, y + 0.5), (o * 0.5, y + 0.7), (-0.2, y + 0.7), (-0.2, y)]  # noqa: E731
    for y in (12.3, 24.3):
        m.prism("Trim", [(13 + o, v) for o, v in course(y, 0.45)], x0, RIGHT + 0.45, "x")
        m.prism("Trim", [(RIGHT + o, v) for o, v in course(y, 0.45)], 0.0, 13.0, "z")
    for u in (DOORS[0] + 0.4, 8.0, RIGHT - 1.2):
        with m.at(move(u, 0, 13) @ turn_y(180)):
            m.drain(0, ROOF - 1)
    solid(((LEFT + RIGHT) / 2, 0, 0), (RIGHT - LEFT, ROOF + 0.3, 26))


def galleries(m):
    x0 = LEFT - 2
    mid, long = (x0 + RIGHT) / 2, RIGHT - x0
    # the walk along the ground, from the tower round to the stairs
    m.box("Deck", ((x0 + SX1) / 2, 0, (EDGE + WALL) / 2 - 0.2), (SX1 - x0, FLOOR, WALL - EDGE + 0.4))
    m.box("Curb", ((x0 + SX1) / 2, 0, EDGE - 0.65), (SX1 - x0 + 0.02, FLOOR + 0.02, 0.5))
    m.block("Deck", (LOBBY[0] + 5, LOBBY[1] + 5, 7.5, 6), 0, FLOOR - 0.04, LX, LZ)
    m.block("Deck", (21.5, 11.5, 2.6, 5), 0, FLOOR - 0.02, LX - 1, -28.2)
    solid(((LEFT + SX1) / 2, 0, (EDGE - 0.9 + WALL) / 2), (SX1 - LEFT, FLOOR, WALL - EDGE + 0.9))
    solid((LX, 0, LZ), (LOBBY[0] + 5, FLOOR, LOBBY[1] + 5))
    solid((LX - 1, 0, -28.2), (21.5, FLOOR, 11.5))
    posts = [d + 9.0 for d in DOORS[:-1]]
    for f in (1, 2):
        y = FLOORS[f]
        m.box("Deck", (mid, y - THICK, (EDGE + WALL) / 2 + 0.1), (long, THICK, WALL - EDGE - 0.2))
        # its edge: a cream band with a teal line along it
        m.prism("Trim", [(EDGE + 0.2, y + 0.06), (EDGE - 0.12, y + 0.06), (EDGE - 0.12, y - 0.95), (EDGE + 0.08, y - 1.15), (EDGE + 0.5, y - 1.15), (EDGE + 0.5, y - THICK), (EDGE + 0.2, y - THICK)], x0, SX1 - 0.9, "x")
        m.box("Accent", ((x0 + SX1 - 0.9) / 2, y - 0.6, EDGE - 0.16), (SX1 - 0.9 - x0, 0.3, 0.12))
        solid(((LEFT + RIGHT) / 2, y - THICK, (EDGE - 0.1 + WALL) / 2), (RIGHT - LEFT, THICK, WALL - EDGE + 0.1))
        ends = [LEFT - 0.6] + posts + [RIGHT - 0.5]
        for a, b in zip(ends, ends[1:]):
            rail(m, (a + 0.45, EDGE + 0.55), (b - 0.45, EDGE + 0.55), y)
    for x in posts:
        for f, y in enumerate(FLOORS):
            top = (FLOORS[f + 1] - 1.15) if f < 2 else ROOF - 0.7
            m.soft("Trim", (x, y, EDGE + 0.6), (0.9, top - y, 0.9), 0.12)
            m.box("Accent", (x, y, EDGE + 0.6), (1.2, 0.8, 1.2))
            m.box("Trim", (x, top - 0.5, EDGE + 0.6), (1.3, 0.5, 1.3))
            solid((x, y, EDGE + 0.6), (0.9, top - y, 0.9), "rail")
    for f in range(3):  # lights in the soffits, one before every second room
        y = (FLOORS[f + 1] - THICK) if f < 2 else ROOF - 0.7
        for i in (1, 3, 5):
            m.cyl("Lamp", (DOORS[i] + 3, y - 0.14, -17.4), (DOORS[i] + 3, y + 0.05, -17.4), 0.8, seg=14)
    for i in (0, 1, 5):  # green against the ground floor's posts
        m.planter(posts[i], 0.5, EDGE + 2.0, 4.6, 1.5, 1.3, "Curb")
        solid((posts[i], 0.5, EDGE + 2.0), (4.6, 1.3, 1.5))


def roof(m):
    x0, x1 = LEFT - 1, RIGHT + 0.0
    m.box("Trim", ((x0 + x1) / 2, ROOF - 0.7, (EDGE + WALL) / 2 - 0.1), (x1 - x0, 0.7, WALL - EDGE + 0.2))
    m.sheet("Roof", [(x0, ROOF + 0.3, EDGE), (x1, ROOF + 0.3, EDGE), (x1, ROOF + 0.3, 12.5), (x0, ROOF + 0.3, 12.5)], (0, 1, 0))
    def eave(z, s):  # the cornice and the wall behind it, as a section: out from z toward s
        q = [(-0.2, ROOF - 0.78), (0.5, ROOF - 0.78), (0.5, ROOF - 0.2), (0.85, ROOF + 0.1), (0.85, ROOF + 0.5), (1.15, ROOF + 0.9), (1.15, ROOF + 1.3), (-0.2, ROOF + 1.3)]
        m.prism("Trim", [(z + s * o, v) for o, v in q], x0, x1 + 0.04, "x")
        m.box("Body", ((x0 + x1) / 2, ROOF + 0.3, z - s * 0.25), (x1 - x0, 1.9, 0.9))
        m.box("Trim", ((x0 + x1) / 2, ROOF + 2.2, z - s * 0.25), (x1 - x0, 0.35, 1.3))
    eave(EDGE, -1)
    eave(13.0, 1)
    m.box("Accent", ((x0 + x1) / 2, ROOF + 1.55, EDGE - 0.24), (x1 - x0, 0.35, 0.12))
    m.box("Body", (RIGHT - 0.45, ROOF + 0.3, 6.1), (0.9, 1.9, 13.0))
    m.box("Trim", (RIGHT - 0.4, ROOF + 2.2, 6.0), (1.3, 0.34, 12.7))
    solid(((LEFT + RIGHT) / 2, ROOF - 0.7, (EDGE + WALL) / 2), (RIGHT - LEFT, 1.0, WALL - EDGE))
    for z in (EDGE - 0.2, 13.0):
        solid(((LEFT + RIGHT) / 2, ROOF + 0.3, z), (RIGHT - LEFT, 2.2, 1.3))
    solid((RIGHT - 0.45, ROOF + 0.3, 6.5), (1.2, 2.2, 13))
    r = ROOF + 0.3
    m.tank(-14, 2, r, 4.6, 6.0, 7.5)
    solid((-14, r, 2), (8, 6, 8), "rail")
    solid((-14, r + 6, 2), (9.2, 9, 9.2), "round")
    m.hut(38, 5, r, (9, 7.4, 9), 0)
    solid((38, r, 5), (9, 8, 9))
    for x in (8, 17):
        m.cooler(x, 6, r, (7, 3.4, 5))
        solid((x, r, 6), (7, 4.2, 5))
    m.duct((23, 6), (31, 6), r)
    m.skylight(12, -8, r, 12, 6)
    for x, z in ((-25, -4), (-3, 8), (28, -6), (48, -12)):
        m.pipe(x, z, r, 2.6)


# --- the stairs ------------------------------------------------------------------------------------------------

def stairs(m):
    cx, wide = (SX0 + SX1) / 2, SX1 - SX0
    near, far = sum(NEAR) / 2, sum(FAR) / 2
    gap = (NEAR[1] + FAR[0]) / 2
    top = 41.0
    # under it all: the first flight is solid, and a wall closes what's too low to walk under
    m.box("Deck", (cx, 0, (WALL - 0.0 + BACK) / 2), (wide, FLOOR, BACK - WALL))
    solid((cx, 0, (WALL + BACK) / 2), (wide, FLOOR, BACK - WALL))
    m.box("Stone", ((SX0 + NEAR[1]) / 2 + 0.1, FLOOR, HEAD - 1.4), (NEAR[1] - SX0 + 0.3, 5.2, 0.5))
    solid(((SX0 + NEAR[1]) / 2 + 0.1, 0, (HEAD - 1.6 + BACK) / 2), (NEAR[1] - SX0 + 0.3, 5.6, BACK - HEAD + 1.6))
    solid((far, 0, (HEAD + BACK) / 2), (WIDE, 5.6, BACK - HEAD))
    for x, body in ((FAR[1] + 0.3, 0.6), (FAR[0] - 0.15, 0.3)):  # the sides of the solid flight
        m.prism("Stone", [(FOOT + 0.2, 0), (FOOT + 0.2, FLOOR + 0.9), (HEAD, FLOOR + 6.4), (BACK, FLOOR + 6.4), (BACK, 0)], x - body / 2, x + body / 2, "x")
    solid((FAR[0] - 0.15, FLOOR, (HEAD + BACK) / 2 - 2), (0.3, 5.4, 8.0))
    for f in (0, 1):
        y = FLOORS[f]
        flight(m, FAR, y, 1, ground=f == 0)
        flight(m, NEAR, y + 6, -1)
        # the turn, halfway up
        m.box("Deck", (cx - 0.4, y + 6 - THICK, (HEAD + BACK) / 2), (wide - 0.9, THICK, BACK - HEAD))
        solid((cx, y + 6 - THICK, (HEAD - 0.5 + BACK) / 2), (wide, THICK, BACK - HEAD + 0.5))  # (out to where the ramps end)
        # rails: between the flights, and down the open side
        slope_rail(m, gap, FOOT + 0.3, y + 0.7, HEAD - 0.2, y + 6.5)
        slope_rail(m, gap, HEAD - 0.5, y + 6.9, FOOT + 0.3, y + 12.4)
        slope_rail(m, FAR[1] + 0.35, FOOT + 0.3, y + 0.7, HEAD - 0.1, y + 6.5)
        # the landing the galleries open onto
        up = FLOORS[f + 1]
        m.box("Deck", (cx - 0.4, up - THICK, (EDGE + FOOT) / 2 + 0.1), (wide - 0.9, THICK, FOOT - EDGE - 0.2))
        m.box("Trim", (cx + 6.81, up - 1.15, (EDGE + FOOT) / 2 + 0.35), (0.9, 1.2, FOOT - EDGE - 0.7))
        m.box("Trim", (far + 0.05, up - 1.15, FOOT + 0.06), (WIDE + 0.6, 1.14, 0.12))
        solid((cx, up - THICK, (EDGE + 0.4 + FOOT) / 2), (wide, THICK, FOOT - EDGE + 0.6))
        # (a strip of floor the rooms' wall leaves beside the flight)
        rail(m, (SX0 + 1.2, EDGE + 0.55), (SX1 - 1.6, EDGE + 0.55), up)
        rail(m, (FAR[1] + 0.35, EDGE + 1.7), (FAR[1] + 0.35, FOOT + 0.1), up)
    rail(m, (gap, FOOT + 0.15), (FAR[1] + 0.3, FOOT + 0.15), FLOORS[2])  # nothing goes up from the last
    # brick: piers at the street corners, a wall behind with slots of glass, and a wall round the turn
    for x in (SX0 + 0.35, SX1 - 0.75):
        m.box("Body", (x, 0, EDGE + 0.45), (1.5, ROOF - 0.7, 1.5))
        m.box("Stone", (x, 0, EDGE + 0.45), (1.8, 2.4, 1.8))
        solid((x, 0, EDGE + 0.45), (1.5, ROOF, 1.5))
    for u, side in ((cx, 0), (SX1, -90)):
        deep = BACK + 0.8 if side == 0 else 0
        if side == 0:
            with m.at(move(cx, 0, deep) @ turn_y(180)):
                for y in (8.5, 20.5):
                    for k in (-1, 1):
                        m.window(k * 3.1, y, 3.2, 8.0, bars=0, cross=(0.33, 0.66), head="flat", chance=1, blinds=0)
                m.facade("Body", wide, 0, top)
            m.sheet("Body", [(SX0, 0, BACK), (SX0, top - 4, BACK), (SX1 - 0.6, top - 4, BACK), (SX1 - 0.6, 0, BACK)], (0, 0, -1))
        else:
            m.box("Body", (SX1 - 0.3, FLOOR + 6.4, (HEAD + BACK) / 2), (0.6, ROOF - FLOOR - 7.1, BACK - HEAD))
            m.box("Body", (SX1 - 0.3, 0, BACK + 0.4), (0.6, top - 4.5, 0.7))
    solid((cx, 0, BACK + 0.4), (wide, top, 0.8))
    solid((SX1 - 0.3, 0, (HEAD + BACK) / 2), (0.6, ROOF, BACK - HEAD))
    # the top of the tower: a brick box on a cream band, its own cornice
    plan = (wide + 0.5, BACK + 0.8 - EDGE + 0.5)
    tx, tz = cx, (EDGE + BACK + 0.8) / 2
    m.box("Trim", (tx, ROOF - 0.73, tz), (plan[0] - 0.3, 0.5, plan[1] - 0.3))
    m.box("Body", (tx, ROOF - 0.26, tz), (plan[0], top - ROOF + 0.31, plan[1]))
    m.belt(plan, ROOF - 0.2, 0.45, 0.8, cx=tx, cz=tz)
    m.sweep("Accent", plan, [(-0.2, ROOF + 1.6), (0.14, ROOF + 1.6), (0.14, ROOF + 2.0), (-0.2, ROOF + 2.0)], tx, tz)
    m.cornice(plan, top, 0.9, 1.5, 0, cx=tx, cz=tz)
    m.parapet(plan, top, 1.2, 0.8, cx=tx, cz=tz)
    solid((tx, ROOF - 0.7, tz), (plan[0], top + 2 - ROOF, plan[1]))
    m.cooler(tx, tz + 4, top + 0.3, (6, 3.2, 4.6))
    for y in (FLOORS[1] - THICK, FLOORS[2] - THICK, ROOF - 0.7):
        m.cyl("Lamp", (cx, y - 0.14, -19.3), (cx, y + 0.05, -19.3), 0.9, seg=14)
    # an ice machine and a drinks machine against the wall under the second flight
    z = HEAD - 1.65
    for x, key in ((56.9, "RoofUnits"), (59.9, "Accent")):
        m.soft(key, (x, FLOOR, z - 1.1), (2.6, 5.0, 2.1), 0.14)
        m.box("Frame", (x, FLOOR + 0.5, z - 2.18), (2.0, 0.7, 0.1))
        solid((x, FLOOR, z - 1.1), (2.6, 5.0, 2.1))
    m.box("Frame", (56.9, FLOOR + 1.9, z - 2.19), (1.9, 1.4, 0.12))
    m.box("Trim", (56.9, FLOOR + 3.7, z - 2.18), (2.1, 0.8, 0.1))
    m.box("WindowsShop", (59.6, FLOOR + 1.6, z - 2.19), (1.6, 2.9, 0.12))
    m.box("Trim", (60.8, FLOOR + 2.6, z - 2.18), (0.45, 1.4, 0.1))


def city_motel():
    SOLIDS.clear()
    m = Fine("CityMotel", BRICK, 21)
    m.mat("Trim", CREAM, "Concrete")
    for key, color, surface in (("Stone", STONE, "Concrete"), ("Accent", TEAL, "Accent"), ("Deck", WALK, "Concrete"), ("Curb", rgb(150, 144, 136), "Concrete"),
                                ("Frame", IRON, "Frame"), ("Rail", rgb(232, 224, 204), "Frame"), ("MotelDoors", TEAL, "Accent"),
                                ("Brass", rgb(226, 182, 84), "Metal"), ("Sill", rgb(120, 112, 104), "Concrete"), ("Nosing", rgb(112, 106, 102), "Roof"),
                                ("Dark", rgb(44, 44, 54), "Roof"), ("Door", finekit.PANE, "Glass"), ("WindowsShop", finekit.PANE, "Glass"),
                                ("Mat", rgb(112, 62, 58), "Roof"), ("WaterTower", rgb(168, 110, 72), "Wall")):
        m.mat(key, color, surface)
    m.mat("Lamp", LAMP, "Headlight")
    m.mat("Leaves", LEAF, "Accent", angle=180)
    lobby(m)
    rooms(m)
    galleries(m)
    roof(m)
    stairs(m)
    return m


def write_solids():
    path = os.path.join(kit.style.ART_DIR, "..", "..", "src", "tools", "MotelSolids.luau")
    num = lambda v: f"{round(v, 3) + 0.0:g}" if abs(v) < 1000 else str(round(v, 3))  # noqa: E731
    lines = [
        "--!strict",
        "-- What's walked on and bumped into at the Sunset Motel. Written by art/blender/motel.py along with its",
        "-- mesh: change it there. { kind, x, y, z, width, height, depth, pitch in degrees }, from the motel's origin.",
        "-- wall, ramp and round (an upright cylinder) stop the camera; rail only stops people.",
        "return {",
    ]
    for kind, at, size, pitch in SOLIDS:
        vals = [*at, *size] + ([pitch] if pitch else [])
        lines.append(f'\t{{ "{kind}", {", ".join(num(v) for v in vals)} }},')
    lines.append("} :: { { any } }")
    with open(os.path.normpath(path), "w", newline="\n") as f:
        f.write("\n".join(lines) + "\n")
    print(f"MotelSolids: {len(SOLIDS)} blocks")


VIEWS = {"CityMotel": [
    ("front", (-70, 34, -120), (4, 17, -6), 30),
    ("east", (118, 26, -78), (40, 15, -10), 32),
    ("stairs", (76, 9, -44), (61, 13, -10), 28),
    ("lobby", (-74, 9, -58), (-44, 15, -22), 28),
    ("walk", (16, 6.5, -34), (30, 7, -12), 24),
    ("gallery", (-20, 18.5, -19.5), (50, 15, -16), 20),
    ("back", (110, 50, 90), (10, 16, 0), 32),
    ("landing", (52, 21, -26), (64, 16, -8), 24),
    ("turn", (64, 17, -20), (62, 18, -4), 20),
    ("roof", (100, 75, -60), (20, 36, -4), 34),
    ("sign", (-4, 24, -62), (-38, 27, -26), 34),
]}

if __name__ == "__main__":
    finekit.build([city_motel], "Motel", VIEWS)
    write_solids()
