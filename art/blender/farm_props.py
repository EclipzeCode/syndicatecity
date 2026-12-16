"""The farm's machines, props, animals and crops (farm.py builds and exports them with the rest)."""

import math
import random

from mathutils import Vector

import timber
from farm import BARN_RED, BEAM, CREAM, IRON, PLANK, STEEL, STONE, STONE_DARK, ball, new
from joule import LAMP
from kit import move, rgb, turn_x, turn_y

STRAW = rgb(232, 190, 92)
STRAW_DARK = rgb(204, 156, 70)
SOIL = rgb(112, 78, 56)
LEAF = rgb(94, 154, 72)
LEAF_DARK = rgb(66, 124, 66)
TIRE = rgb(44, 44, 50)
RIM = rgb(240, 222, 170)
TILE = 24  # a crop tile's side


def blade(m, key, a, b, w, lift=0.3, thick=0.12):
    """A leaf from a to b, `w` wide and bowed up by `lift`: six triangles."""
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    side = d.cross(Vector((0, 1, 0)))
    side = Vector((1, 0, 0)) if side.length < 1e-3 else side.normalized()
    mid = a.lerp(b, 0.45) + Vector((0, lift, 0))
    up = side.cross(d).normalized()
    m.add(key, [a, mid - side * w / 2, mid + side * w / 2, mid + up * max(thick, w * 0.25), b],
          [(0, 2, 1), (0, 1, 3), (0, 3, 2), (4, 1, 2), (4, 3, 1), (4, 2, 3)])


def spike(m, key, at, h, w, lean=(0, 0)):
    """An upright ear or tuft, fattest two thirds of the way up: six triangles."""
    x, y, z = at
    mid = (x + lean[0] * 0.6, y + h * 0.62, z + lean[1] * 0.6)
    ring = [(mid[0] + w * math.cos(a), mid[1], mid[2] + w * math.sin(a)) for a in (0.5, 2.6, 4.7)]
    m.add(key, [(x, y, z), *ring, (x + lean[0], y + h, z + lean[1])], [(0, 1, 2), (0, 2, 3), (0, 3, 1), (4, 2, 1), (4, 3, 2), (4, 1, 3)])


# --- machines and props -----------------------------------------------------------------------------


def tractor():
    """A red tractor, nose to -Z: 8 wide, 14 long, 10 high."""
    m = new("FarmTractor", Paint=(rgb(206, 62, 50), "Paint", 0.14), Dark=(IRON, "Metal", 0.06), Tire=(TIRE, "Wall"), Hub=(RIM, "Paint"),
            Chrome=(STEEL, "Metal"), Seat=(rgb(70, 60, 56), "Wall", 0.1), Headlights=(rgb(255, 244, 214), "Paint"))
    for s in (-1, 1):
        m.wheel((s * 3.1, 3, 3.4), 3, 1.7, seg=22)
        for i in range(22):  # lugs
            with m.at(move(s * 3.1, 3, 3.4) @ turn_x(360 * i / 22)):
                m.box("Tire", (0.42 * (1 if i % 2 else -1), 2.85, 0), (0.95, 0.42, 0.45))
        m.wheel((s * 2.6, 1.7, -4.6), 1.7, 1.1, seg=18)
        arc = [(3.4 + 3.6 * math.cos(a), 3 + 3.6 * math.sin(a)) for a in [math.radians(20 + 14 * k) for k in range(11)]]
        for (z0, y0), (z1, y1) in zip(arc, arc[1:]):  # mudguards
            m.beam("Paint", (s * 3, y0, z0), (s * 3, y1, z1), 2, 0.25)
        m.cyl("Dark", (s * 0.75, 5, -6.5), (s * 0.75, 5, -6.95), 0.42, seg=10)
        m.cyl("Headlights", (s * 0.75, 5, -6.9), (s * 0.75, 5, -7.02), 0.34, seg=10)
        for k in range(4):
            m.box("Dark", (s * 1.38, 3.9 + k * 0.45, -3), (0.1, 0.2, 3))
        for z in (0.6, 5.2):
            m.beam("Dark", (s * 1.9, 3.4, z), (s * 1.9, 10, z), 0.22)
    m.box("Dark", (0, 1.9, -0.6), (1.6, 1.8, 10.4))
    m.beam("Dark", (-2.6, 1.7, -4.6), (2.6, 1.7, -4.6), 0.5)
    m.beam("Dark", (-3, 3, 3.4), (3, 3, 3.4), 0.9)
    m.prism("Paint", [(-6.6, 3.2), (-6.8, 5.2), (-6.3, 5.8), (0.4, 6.3), (0.4, 3.2)], -1.35, 1.35, "x")
    m.box("Dark", (0, 3.3, -6.72), (2.1, 1.2, 0.25))
    for k in range(5):
        m.box("Chrome", (-0.8 + k * 0.4, 3.35, -6.88), (0.12, 1.1, 0.12))
    m.cyl("Dark", (0.8, 6, -3.4), (0.8, 8.8, -3.4), 0.2, seg=8)
    m.cyl("Chrome", (0.8, 7, -3.4), (0.8, 8.4, -3.4), 0.3, seg=8)
    m.box("Paint", (0, 3, 2.4), (4, 0.5, 4.4))
    m.box("Dark", (0, 3.4, 3.2), (0.8, 1.1, 0.8))
    m.box("Seat", (0, 4.4, 3.2), (2.2, 0.6, 2))
    m.slab("Seat", [(-1.1, 4.8, 4.2), (1.1, 4.8, 4.2), (1, 6.8, 4.7), (-1, 6.8, 4.7)], 0.4)
    m.cyl("Dark", (0, 5.6, 0.2), (0, 6.6, 1.5), 0.12, seg=6)
    with m.at(move(0, 6.65, 1.55) @ turn_x(35)):
        m.tube("Dark", [(0.95 * math.cos(math.tau * i / 14), 0, 0.95 * math.sin(math.tau * i / 14)) for i in range(14)], 0.12, 6, loop=True)
        m.box("Dark", (0, -0.06, 0), (1.8, 0.12, 0.25))
    m.prism("Paint", [(-0.4, 10), (-0.1, 10.5), (5.9, 10.5), (6.2, 10)], -2.5, 2.5, "x")
    m.box("Dark", (0, 2.2, 6.4), (0.6, 0.4, 1.6))
    return m


def straw_bale(m, at, turn=0, w=4, h=2, d=2.2):
    with m.at(move(*at) @ turn_y(turn)):
        c = 0.14
        rings = [[(sx * (w / 2 - i), y, sz * (d / 2 - i)) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for y, i in ((0, c), (c, 0), (h - c, 0), (h, c))]
        m.loft("Straw", rings)
        for s in (-1, 1):
            m.box("Twine", (s * w * 0.24, -0.02, 0), (0.12, h + 0.04, d + 0.06))


def hay_stack():
    """Square bales stacked three high: 12 x 5."""
    m = new("HayStack", Straw=(STRAW, "Wall"), Twine=(STRAW_DARK, "Wall"))
    rng = random.Random(6)
    for row, n in ((0, 3), (1, 2), (2, 1)):
        for i in range(n):
            for k in range(2):
                straw_bale(m, ((i - (n - 1) / 2) * 4.15 + rng.uniform(-0.1, 0.1), row * 2, (k - 0.5) * 2.3), rng.uniform(-3, 3))
    return m


def hay_round():
    """A big round bale on its side."""
    m = new("HayRound", Straw=(STRAW, "Wall"), Twine=(STRAW_DARK, "Wall"))
    m.cyl("Straw", (-2.2, 2.5, 0), (2.2, 2.5, 0), 2.6, seg=20)
    for x in (-1.4, 0, 1.4):
        m.cyl("Twine", (x - 0.08, 2.5, 0), (x + 0.08, 2.5, 0), 2.64, seg=20)
    for s in (-1, 1):
        for r in (1.9, 1.2, 0.55):
            m.tube("Twine", [(s * 2.2, 2.5 + r * math.cos(math.tau * i / 16), r * math.sin(math.tau * i / 16)) for i in range(16)], 0.1, 4, loop=True)
    return m


def wagon():
    """A hay wagon, its drawbar to -Z: 7 x 13."""
    m = new("HayWagon", Paint=(rgb(70, 128, 88), "Wall"), Wood=(PLANK, "Wood"), Tire=(TIRE, "Wall"), Hub=(RIM, "Paint"), Dark=(IRON, "Metal"),
            Straw=(STRAW, "Wall"), Twine=(STRAW_DARK, "Wall"))
    for z in (-4, 4):
        for s in (-1, 1):
            m.wheel((s * 2.9, 1.4, z), 1.4, 0.9)
        m.beam("Dark", (-2.9, 1.4, z), (2.9, 1.4, z), 0.4)
    m.box("Dark", (0, 1.8, 0), (1.4, 0.7, 11))
    m.box("Wood", (0, 2.5, 0), (7, 0.5, 13))
    for s in (-1, 1):
        for z in (-6, -2, 2, 6):
            m.box("Paint", (s * 3.4, 2.5, z), (0.35, 4, 0.5))
        for y in (3.6, 5.2):
            m.box("Paint", (s * 3.25, y, 0), (0.25, 0.8, 13))
    for y in (3.6, 5.2):
        m.box("Paint", (0, y, 6.3), (6.6, 0.8, 0.25))
    m.beam("Dark", (0, 1.9, -5.5), (0, 1.6, -10), 0.35)
    rng = random.Random(8)
    for y, n in ((3, 4), (5, 3)):
        for i in range(n):
            straw_bale(m, (rng.uniform(-0.1, 0.1), y, (i - (n - 1) / 2) * 2.7 + 0.3), rng.uniform(-3, 3), 5.6, 2, 2.5)
    return m


def fence():
    """Twelve studs of white rail fence, two posts to a piece."""
    m = new("FarmFence", Body=(rgb(236, 232, 222), "Frame"))
    for x in (-3, 3):
        m.box("Body", (x, 0, 0), (0.8, 4.5, 0.8))
        m.box("Body", (x, 4.5, 0), (1, 0.3, 1), taper=0.5)
    for y in (0.9, 2.2, 3.5):
        m.box("Body", (0, y, -0.45), (12, 0.65, 0.22))
    return m


def picket():
    """Eight studs of white picket fence."""
    m = new("PicketFence", Body=(rgb(246, 244, 238), "Frame"))
    for y in (0.8, 2.3):
        m.box("Body", (0, y, 0.15), (8, 0.4, 0.2))
    for i in range(8):
        x = -3.5 + i
        m.prism("Body", [(x - 0.3, 0.25), (x + 0.3, 0.25), (x + 0.3, 3), (x, 3.5), (x - 0.3, 3)], -0.1, 0.06, "z")
    return m


def gateway():
    """The farm's entrance: stone piers 28 apart, a beam over them and a board for the name."""
    m = new("FarmGateway", Body=(BEAM, "Wood"), Stone=(STONE, "Concrete"), StoneDark=(STONE_DARK, "Concrete"), Board=(BARN_RED, "Wall"), Trim=(CREAM, "Frame"),
            Frame=(IRON, "Metal"), Lamp=(LAMP, "Headlight"))
    for s in (-1, 1):
        with m.at(move(s * 16, 0, 0)):
            timber.stones(m, 4, 4, 0, 5, seed=7 + s)
            m.box("StoneDark", (0, 5, 0), (4.8, 0.6, 4.8))
            m.box("Body", (0, 5.6, 0), (1.8, 12.4, 1.8))
            m.beam("Body", (-s * 0.5, 13.5, 0), (-s * 4.6, 17.4, 0), 0.9)
            m.beam("Frame", (0, 11, -0.8), (0, 11, -2.2), 0.2)
            m.lathe("Frame", (0, 10.4, -2.2), [(0.8, 0), (0.2, 0.7)], 8)
            m.lathe("Lamp", (0, 9.3, -2.2), [(0.35, 0), (0.6, 0.5), (0.5, 1.1)], 8)
        m.cyl("Frame", (s * 7.5, 16.5, 0), (s * 7.5, 17.6, 0), 0.12, seg=5)
    m.box("Body", (0, 17.4, 0), (38, 1.7, 2))
    m.box("Trim", (0, 12.5, 0), (19, 4.2, 0.7))
    m.box("Board", (0, 12.8, 0), (18.4, 3.6, 0.9))
    return m


def scarecrow():
    m = new("Scarecrow", Post=(BEAM, "Wood"), Shirt=(rgb(196, 66, 58), "Accent", 0.1), Pants=(rgb(72, 98, 146), "Accent", 0.1), Straw=(STRAW, "Wall"), Face=(rgb(232, 204, 152), "Wall"),
            Dark=(rgb(60, 48, 44), "Wall"))
    m.box("Post", (0, 0, 0.2), (0.5, 8, 0.5))
    m.beam("Post", (-3.6, 5.4, 0.2), (3.6, 5.4, 0.2), 0.4)
    m.box("Shirt", (0, 3.6, -0.1), (2.2, 2.6, 1.2))
    for s in (-1, 1):
        m.beam("Shirt", (s * 0.9, 5.4, 0), (s * 3, 5.3, 0), 0.95)
        m.box("Pants", (s * 0.6, 1.4, -0.1), (1, 2.4, 1.1))
        for k in range(5):
            a = k * 1.25
            blade(m, "Straw", (s * 2.9, 5.3, 0), (s * 4.3, 5.3 + 0.5 * math.cos(a), 0.5 * math.sin(a)), 0.25, 0)
            blade(m, "Straw", (s * 0.6, 1.6, 0), (s * 0.6 + 0.5 * math.cos(a), 0.6, 0.5 * math.sin(a)), 0.25, 0)
        ball(m, "Dark", (s * 0.35, 7.3, -0.98), 0.14, 6, 4)
    ball(m, "Face", (0, 7.1, -0.1), (0.95, 1, 0.95), 10, 6)
    m.tube("Dark", [(-0.45, 6.8, -0.95), (0, 6.62, -1.0), (0.45, 6.8, -0.95)], 0.06, 4)
    m.lathe("Straw", (0, 7.8, -0.1), [(2, 0), (2, 0.15), (1, 0.3), (0.8, 1.4), (0.1, 1.6)], 12)
    m.lathe("Shirt", (0, 8.05, -0.1), [(1.08, 0), (1, 0.35)], 12)
    return m


def trough():
    m = new("WaterTrough", Body=(PLANK, "Wood"), Frame=(IRON, "Metal"), Water=(rgb(96, 170, 206), "Accent"))
    m.hexa("Body", [(-4, 0.5, -1), (4, 0.5, -1), (4, 0.5, 1), (-4, 0.5, 1), (-4.3, 2.5, -1.5), (4.3, 2.5, -1.5), (4.3, 2.5, 1.5), (-4.3, 2.5, 1.5)])
    for x in (-3, 0, 3):
        m.box("Frame", (x, 0, 0), (0.4, 2.3, 2.9))
    for s in (-1, 1):
        m.box("Body", (0, 2.4, s * 1.45), (8.8, 0.4, 0.35))
        m.box("Body", (s * 4.25, 2.4, 0), (0.35, 0.4, 3.1))
    m.box("Water", (0, 2.5, 0), (8.2, 0.12, 2.6))
    return m


def well():
    m = new("StoneWell", Stone=(STONE, "Concrete"), StoneDark=(STONE_DARK, "Concrete"), Trim=(BEAM, "Wood"), Plank=(PLANK, "Wood"), Roof=(BARN_RED, "Roof"), Body=(PLANK, "Wood"),
            Frame=(IRON, "Metal"), Water=(rgb(62, 120, 160), "Accent"))
    for row in range(3):
        for i in range(12):
            with m.at(turn_y(30 * (i + 0.5 * (row % 2)))):
                m.box("StoneDark" if (i + row * 2) % 5 == 0 else "Stone", (0, row * 1.1, -2.9), (1.5, 1.02, 1.1), taper=0.93)
    m.lathe("StoneDark", (0, 0, 0), [(2.6, 0), (2.6, 2.8)], 16)
    m.lathe("Water", (0, 2.8, 0), [(2.3, 0), (2.3, 0.15)], 16)
    for i in range(12):
        with m.at(turn_y(30 * i + 15)):
            m.box("Stone", (0, 3.3, -2.9), (1.62, 0.5, 1.5))
    for s in (-1, 1):
        m.box("Trim", (s * 3, 0, 0), (0.6, 8.4, 0.6))
    m.cyl("Plank", (-3, 6.4, 0), (3.4, 6.4, 0), 0.35, seg=8)
    m.beam("Frame", (3.5, 6.4, 0), (3.5, 5.2, 0), 0.2)
    m.cyl("Frame", (0, 6.4, -0.3), (0, 4.9, -0.3), 0.08, seg=5)
    m.lathe("Body", (0, 3.9, -0.3), [(0.5, 0), (0.7, 1.1)], 10)
    timber.roof(m, 7, 5, 8.2, 2.4, over=0.8, courses=3, battens=False, gable="Plank")
    return m


def crates():
    """Produce in crates (apples, carrots, lettuce) and two milk cans."""
    m = new("ProduceCrates", Wood=(PLANK, "Wood"), Red=(rgb(208, 56, 50), "Accent"), Green=(LEAF, "Accent"), Orange=(rgb(238, 134, 48), "Accent"), Steel=(STEEL, "Metal"))
    rng = random.Random(2)
    for x, y, z, turn, key in ((-1.9, 0, 0, 4, "Red"), (1.8, 0, 0.2, -5, "Orange"), (0, 1.75, 0.1, 2, "Green")):
        with m.at(move(x, y, z) @ turn_y(turn)):
            m.box("Wood", (0, 0, 0), (3.2, 0.2, 2.2))
            for s in (-1, 1):
                for k in (0.15, 0.95):
                    m.box("Wood", (0, k, s * 1.05), (3.2, 0.62, 0.16))
                    m.box("Wood", (s * 1.52, k, 0), (0.16, 0.62, 2.2))
                for t in (-1, 1):
                    m.box("Wood", (s * 1.4, 0, t * 0.92), (0.3, 1.7, 0.3))
            for i in range(5):
                for j in range(3):
                    ball(m, key, (-1.16 + i * 0.58, 1.35 + rng.uniform(0, 0.18), -0.62 + j * 0.62), (0.36, 0.34, 0.36), 7, 4)
    for x, z in ((4.8, 0.2), (6.1, -0.9)):
        m.lathe("Steel", (x, 0, z), [(0.7, 0), (0.75, 1.9), (0.4, 2.6), (0.42, 3), (0.6, 3.1), (0.5, 3.4)], 12)
    return m


def beehive():
    m = new("Beehive", Body=(rgb(244, 236, 214), "Wall"), Roof=(STEEL, "Metal"), Legs=(BEAM, "Wood"), Band=(rgb(236, 182, 70), "Accent"))
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.box("Legs", (sx * 1, 0, sz * 0.9), (0.35, 1.1, 0.35))
    for k, key in enumerate(("Body", "Band", "Body")):
        m.box(key, (0, 1.1 + k * 1.15, 0), (2.8 - k * 0.04, 1.08, 2.5 - k * 0.04))
        m.box("Legs", (0, 1.6 + k * 1.15, -1.28), (0.9, 0.22, 0.12))
    m.box("Legs", (0, 1.1, -1.6), (2.2, 0.15, 0.8))
    m.box("Roof", (0, 4.5, 0), (3.2, 0.4, 2.9))
    return m


# --- animals (nose to -Z) ---------------------------------------------------------------------------


def eyes(m, key, x, y, z, r=0.13):
    for s in (-1, 1):
        ball(m, key, (s * x, y, z), r, 6, 4)


def cow():
    m = new("Cow", Body=(rgb(244, 240, 232), "Wall", 0, 70), Patch=(rgb(58, 50, 50), "Wall", 0, 70), Pink=(rgb(236, 164, 156), "Wall", 0, 70), Horn=(rgb(226, 206, 168), "Wall"),
            Band=(rgb(206, 62, 50), "Accent"), Bell=(rgb(230, 180, 70), "Metal"))
    ball(m, "Body", (0, 3.7, 0), (1.65, 1.6, 3), 14, 9)
    for sx in (-1, 1):
        for z in (-1.9, 1.9):
            m.cyl("Body", (sx * 0.95, 3.2, z), (sx * 0.98, 0.5, z), 0.5, 0.38, 8)
            m.cyl("Patch", (sx * 0.98, 0.55, z), (sx * 0.98, 0, z), 0.4, 0.46, 8)
    ball(m, "Patch", (0.62, 4.35, -0.9), (1.15, 1.02, 1.2), 10, 6)
    ball(m, "Patch", (-0.7, 4.1, 1.2), (1.06, 1.15, 1.4), 10, 6)
    m.cyl("Body", (0, 4.2, -2.4), (0, 5, -3.5), 0.95, 0.75, 10)
    ball(m, "Body", (0, 5.3, -3.8), (0.95, 0.95, 1.1), 12, 7)
    ball(m, "Patch", (0.42, 5.6, -3.75), (0.64, 0.74, 0.95), 8, 6)
    ball(m, "Pink", (0, 4.85, -4.75), (0.78, 0.6, 0.6), 10, 6)
    eyes(m, "Patch", 0.28, 4.95, -5.28, 0.11)
    eyes(m, "Patch", 0.62, 5.6, -4.62, 0.17)
    for s in (-1, 1):
        blade(m, "Patch" if s > 0 else "Body", (s * 0.7, 5.7, -3.6), (s * 2, 5.5, -3.5), 0.8, 0.12, 0.2)
        m.cyl("Horn", (s * 0.5, 6, -3.6), (s * 0.95, 6.75, -3.6), 0.2, 0.05, 6)
    m.cyl("Band", (0, 4.35, -2.75), (0, 4.55, -3.02), 0.98, 0.94, 12)
    m.lathe("Bell", (0, 3.1, -3.5), [(0.36, 0), (0.28, 0.5), (0.1, 0.6)], 8)
    ball(m, "Pink", (0, 2.2, 1.3), (0.7, 0.5, 0.8), 8, 5)
    m.tube("Body", [(0, 4.5, 2.85), (0, 4, 3.35), (0, 2.6, 3.45)], 0.13, 5)
    ball(m, "Patch", (0, 2.3, 3.45), (0.24, 0.5, 0.24), 6, 4)
    return m


def pig():
    m = new("Pig", Body=(rgb(244, 172, 166), "Wall", 0, 70), Pink=(rgb(228, 134, 132), "Wall", 0, 70), Dark=(rgb(70, 48, 50), "Wall"))
    ball(m, "Body", (0, 1.85, 0), (1.2, 1.15, 1.85), 12, 8)
    for sx in (-1, 1):
        for z in (-1, 1.1):
            m.cyl("Body", (sx * 0.65, 1.4, z), (sx * 0.68, 0.25, z), 0.36, 0.28, 7)
            m.cyl("Pink", (sx * 0.68, 0.3, z), (sx * 0.68, 0, z), 0.29, 0.31, 7)
        blade(m, "Pink", (sx * 0.5, 2.95, -1.75), (sx * 0.85, 3.5, -2.2), 0.7, 0.1, 0.15)
    ball(m, "Body", (0, 2.3, -1.8), (0.92, 0.88, 0.85), 12, 7)
    m.cyl("Pink", (0, 2.1, -2.45), (0, 2.08, -2.95), 0.46, 0.42, 10)
    eyes(m, "Dark", 0.16, 2.1, -2.95, 0.09)
    eyes(m, "Dark", 0.45, 2.55, -2.5, 0.12)
    m.tube("Pink", [(0.22 * math.cos(i * 1.2), 2.3 + 0.22 * math.sin(i * 1.2), 1.8 + i * 0.09) for i in range(9)], 0.07, 5)
    return m


def sheep():
    m = new("Sheep", Body=(rgb(246, 242, 232), "Wall", 0, 70), Dark=(rgb(66, 58, 58), "Wall", 0, 70), White=(rgb(250, 250, 250), "Wall"))
    ball(m, "Body", (0, 2.6, 0), (1.2, 1.1, 1.7), 10, 7)
    rng = random.Random(4)
    for i in range(22):  # the fleece
        y, a = 1 - 2 * (i + 0.5) / 22, i * 2.4
        r = math.sqrt(1 - y * y)
        ball(m, "Body", (1.15 * r * math.cos(a), 2.65 + y, 1.6 * r * math.sin(a)), rng.uniform(0.5, 0.66), 7, 5)
    for sx in (-1, 1):
        for z in (-0.9, 0.9):
            m.cyl("Dark", (sx * 0.6, 1.8, z), (sx * 0.6, 0, z), 0.24, 0.2, 7)
        blade(m, "Dark", (sx * 0.4, 3.75, -2), (sx * 1.25, 3.5, -1.95), 0.45, 0.06, 0.12)
        ball(m, "White", (sx * 0.34, 3.7, -2.62), 0.16, 7, 5)
        ball(m, "Dark", (sx * 0.36, 3.7, -2.75), 0.08, 5, 4)
    ball(m, "Dark", (0, 3.45, -2.2), (0.55, 0.68, 0.72), 10, 7)
    ball(m, "Body", (0, 4.15, -1.95), (0.55, 0.35, 0.5), 8, 5)
    return m


def chicken():
    m = new("Chicken", Body=(rgb(248, 244, 234), "Wall", 0, 70), Red=(rgb(214, 56, 48), "Accent"), Beak=(rgb(238, 166, 58), "Accent"), Dark=(rgb(50, 44, 44), "Wall"))
    ball(m, "Body", (0, 0.95, 0.05), (0.52, 0.5, 0.68), 10, 6)
    m.cyl("Body", (0, 1.15, -0.4), (0, 1.75, -0.6), 0.32, 0.22, 8)
    ball(m, "Body", (0, 1.85, -0.62), 0.28, 8, 6)
    for k in (-1, 0, 1):
        blade(m, "Body", (0, 1.1, 0.5), (k * 0.25, 1.75, 1.05), 0.35, 0.1, 0.1)
        ball(m, "Red", (0, 2.14 - abs(k) * 0.04, -0.62 + k * 0.13), 0.1, 5, 4)
    ball(m, "Red", (0, 1.6, -0.86), (0.07, 0.14, 0.07), 5, 4)
    m.cyl("Beak", (0, 1.82, -0.85), (0, 1.78, -1.12), 0.1, 0.01, 5)
    eyes(m, "Dark", 0.2, 1.92, -0.8, 0.05)
    for s in (-1, 1):
        ball(m, "Body", (s * 0.46, 1, 0.1), (0.14, 0.32, 0.46), 7, 5)
        m.cyl("Beak", (s * 0.2, 0.6, 0), (s * 0.2, 0, 0), 0.05, seg=5)
        m.box("Beak", (s * 0.2, 0, -0.12), (0.22, 0.05, 0.34))
    return m


# --- what grows -------------------------------------------------------------------------------------


def crop(name, rows=5, ridge=0.55, **mats):
    """A tile with `rows` ridges of soil along z; returns the model and the rows' x."""
    m = new(name, Soil=(SOIL, "Wall"), **mats)
    step = TILE / rows
    xs = [-TILE / 2 + step * (i + 0.5) for i in range(rows)]
    for x in xs:
        m.prism("Soil", [(x - step * 0.42, 0), (x - step * 0.2, ridge), (x + step * 0.2, ridge), (x + step * 0.42, 0)], -TILE / 2, TILE / 2, "z")
    return m, xs


def corn():
    m, xs = crop("CropCorn", Stalk=(LEAF_DARK, "Accent"), Leaves=(LEAF, "Accent"), Cob=(rgb(246, 204, 76), "Accent"), Tassel=(rgb(226, 196, 120), "Accent"))
    rng = random.Random(11)
    for x in xs:
        for i in range(6):
            z = -TILE / 2 + (i + 0.5) * 4 + rng.uniform(-0.4, 0.4)
            px, h, a0 = x + rng.uniform(-0.3, 0.3), rng.uniform(7, 8.4), rng.uniform(0, 6)
            m.cyl("Stalk", (px, 0.4, z), (px, h, z), 0.2, 0.1, 4)
            for k in range(6):
                a, y, r = a0 + k * 2.5, 1.2 + k * h * 0.12, 2.2 - k * 0.14
                blade(m, "Leaves", (px, y, z), (px + r * math.cos(a), y + 0.7, z + r * math.sin(a)), 0.7, 1.0)
            a = a0 + 1
            spike(m, "Cob", (px + 0.25 * math.cos(a), h * 0.48, z + 0.25 * math.sin(a)), 1.7, 0.32, (0.45 * math.cos(a), 0.45 * math.sin(a)))
            spike(m, "Tassel", (px, h - 0.1, z), 1.2, 0.26)
    return m


def wheat():
    m, xs = crop("CropWheat", 8, 0.3, Stalk=(rgb(214, 172, 78), "Accent"), Grain=(rgb(244, 206, 104), "Accent"))
    rng = random.Random(12)
    for x in xs:
        m.prism("Stalk", [(x - 1.2, 0.2), (x - 0.95, 2.5), (x + 0.95, 2.5), (x + 1.2, 0.2)], -TILE / 2, TILE / 2, "z")
        for i in range(16):
            z = -TILE / 2 + (i + 0.5) * 1.5
            for dx in (-0.65, 0.05, 0.7):
                spike(m, "Grain", (x + dx + rng.uniform(-0.2, 0.2), 1.9, z + rng.uniform(-0.5, 0.5)), rng.uniform(1.7, 2.5), 0.28, (rng.uniform(-0.3, 0.5), rng.uniform(-0.3, 0.3)))
    return m


def cabbage():
    m, xs = crop("CropCabbage", Leaves=(rgb(110, 172, 96), "Accent", 0, 60), Heart=(rgb(176, 214, 130), "Accent", 0, 60))
    rng = random.Random(13)
    for x in xs:
        for i in range(6):
            z, s = -TILE / 2 + (i + 0.5) * 4, rng.uniform(0.85, 1.1)
            ball(m, "Heart", (x, 1.2, z), (0.85 * s, 0.75 * s, 0.85 * s), 8, 5)
            a0 = rng.uniform(0, 2)
            for k in range(7):
                a = a0 + k * math.tau / 7
                blade(m, "Leaves", (x + 0.3 * math.cos(a), 0.5, z + 0.3 * math.sin(a)), (x + 1.7 * s * math.cos(a), 1.25, z + 1.7 * s * math.sin(a)), 1.4, 0.15, 0.2)
    return m


def pumpkins():
    m, xs = crop("CropPumpkin", 4, 0.35, Leaves=(LEAF_DARK, "Accent"), Pumpkin=(rgb(236, 128, 44), "Accent", 0, 50), Stem=(rgb(120, 132, 70), "Accent"))
    rng = random.Random(14)
    for j, x in enumerate(xs):
        m.tube("Stem", [(x + 0.7 * math.sin(i * 1.3 + j), 0.5, -TILE / 2 + i * 3) for i in range(9)], 0.12, 4)
        for i in range(8):
            z = -TILE / 2 + (i + 0.5) * 3
            if (i + j) % 2 == 0:
                s, px = rng.uniform(0.8, 1.35), x + rng.uniform(-0.6, 0.6)
                m.lathe("Pumpkin", (px, 0.2, z), [(0.5 * s, 0), (1.25 * s, 0.4 * s), (1.45 * s, 1 * s), (1.1 * s, 1.65 * s), (0.3 * s, 1.75 * s)], 14, flute=0.16 * s)
                m.cyl("Stem", (px, 0.2 + 1.6 * s, z), (px + 0.25, 0.2 + 2.3 * s, z), 0.2, 0.14, 6)
            for _ in range(3):
                a, cx, cz = rng.uniform(0, math.tau), x + rng.uniform(-1, 1), z + rng.uniform(-1, 1)
                blade(m, "Leaves", (cx, 0.4, cz), (cx + 1.7 * math.cos(a), 0.9, cz + 1.7 * math.sin(a)), 1.5, 0.7, 0.15)
    return m


def sunflowers():
    """(They look toward -Z.)"""
    m, xs = crop("CropSunflower", Stalk=(LEAF_DARK, "Accent"), Leaves=(LEAF, "Accent"), Petals=(rgb(252, 200, 52), "Accent"), Heart=(rgb(108, 70, 46), "Accent"))
    rng = random.Random(15)
    for x in xs:
        for i in range(5):
            z, h, px = -TILE / 2 + (i + 0.5) * 4.8 + rng.uniform(-0.4, 0.4), rng.uniform(6, 7.4), x + rng.uniform(-0.3, 0.3)
            m.cyl("Stalk", (px, 0.4, z), (px, h, z), 0.2, 0.15, 5)
            for k in range(4):
                a = rng.uniform(0, 1) + k * 1.8
                blade(m, "Leaves", (px, 1.6 + k * 1.1, z), (px + 1.7 * math.cos(a), 1.9 + k * 1.1, z + 1.7 * math.sin(a)), 1.1, 0.4)
            with m.at(move(px, h, z - 0.15) @ turn_y(rng.uniform(-14, 14)) @ turn_x(18)):
                for k in range(11):
                    c, s = math.cos(math.tau * k / 11), math.sin(math.tau * k / 11)
                    x1, y1, dx, dy = 1.1 * c, 1.1 * s, -0.3 * s, 0.3 * c
                    m.add("Petals", [(0.6 * c, 0.6 * s, -0.1), (x1 + dx, y1 + dy, -0.2), (x1 - dx, y1 - dy, -0.2), (x1, y1, -0.32), (1.65 * c, 1.65 * s, -0.25)],
                          [(0, 2, 1), (0, 1, 3), (0, 3, 2), (4, 1, 2), (4, 3, 1), (4, 2, 3)])
                m.cyl("Heart", (0, 0, 0.05), (0, 0, -0.4), 0.85, 0.7, 10)
    return m


def apple_tree():
    m = new("AppleTree", Trunk=(rgb(120, 86, 62), "Wood"), Leaves=(rgb(92, 160, 76), "Accent", 0, 80), LeavesTop=(rgb(122, 186, 88), "Accent", 0, 80), Apples=(rgb(218, 56, 48), "Accent"))
    m.lathe("Trunk", (0, 0, 0), [(1.3, -0.4), (0.85, 1), (0.7, 5.5)], 9)
    for a, l in ((0.4, 3), (2.4, 3.2), (4.5, 2.8)):
        m.cyl("Trunk", (0, 4.4, 0), (l * math.cos(a), 8, l * math.sin(a)), 0.5, 0.25, 7)
    rng = random.Random(5)
    lumps = [(0, 10, 0, 4.4), (3.2, 8.8, 1.4, 3.1), (-2.8, 9, 2.2, 3.2), (0.6, 8.7, -3.3, 3.1), (-2.6, 9.6, -1.8, 2.9)]
    for x, y, z, r in lumps:
        ball(m, "Leaves", (x, y, z), (r, r * 0.86, r), 10, 7)
    for x, y, z, r in ((0.4, 12.3, -0.2, 3), (2.9, 10.4, 1.2, 2.1), (-2.7, 10.7, 1.9, 2.2)):
        ball(m, "LeavesTop", (x, y, z), (r, r * 0.78, r), 10, 6)
    for i in range(40):
        x, y, z, r = lumps[i % 5]
        a, e = rng.uniform(0, math.tau), rng.uniform(-0.6, 0.35)
        out = Vector((x + r * math.cos(a) * math.cos(e), y + r * 0.86 * math.sin(e), z + r * math.sin(a) * math.cos(e)))
        if not any((out - Vector(l[:3])).length < l[3] * 0.84 for l in lumps):
            ball(m, "Apples", tuple(out), 0.42, 7, 5)
    return m


PROPS = [tractor, wagon, hay_stack, hay_round, fence, picket, gateway, scarecrow, trough, well, crates, beehive,
         cow, pig, sheep, chicken, corn, wheat, cabbage, pumpkins, sunflowers, apple_tree]
