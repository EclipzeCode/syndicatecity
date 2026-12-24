"""What the tales' people wear, so each is known at a glance: hats, hair, beards, coats, glasses.

A piece is made round the part of the body it's worn on (that part's middle is 0, the face is toward -Z),
for the plain R15 body: a head 1.2 across, a chest 2 by 1.6 by 1, a hand 1 by 0.3 by 1.

    blender --background --python art/blender/cast.py -- [preview <folder>] [only ...]
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from talekit import CREAM, DARK, GOLD, STEEL, WHITE, WOOD_DARK, Tale, build, move, rgb, turn_x, turn_y, turn_z  # noqa: E402,F401

DUMMY = "preview" in sys.argv
YELLOW, COAT_NAVY = rgb(250, 200, 62), rgb(42, 56, 92)
GRAY, SILVER, SNOW = rgb(150, 150, 152), rgb(206, 208, 214), rgb(236, 236, 232)
HAIR_BLACK, HAIR_BROWN, HAIR_RED = rgb(46, 40, 46), rgb(104, 66, 44), rgb(156, 86, 48)


def shell(m, key, rows, thick=0.07, square=1.0, seg=28):
    """A cloth or hair surface round the body. Rows from the bottom up: (half wide, half deep, y, from,
    to), the angles in degrees round from the face. `square` under 1 makes it boxy, like a chest."""
    def p(rx, rz, y, a):
        s, c = math.sin(a), math.cos(a)
        f = lambda v: math.copysign(abs(v) ** square, v)
        return (rx * f(s), y, -rz * f(c))
    out, inn = [], []
    for rx, rz, y, a0, a1 in rows:
        for i in range(seg + 1):
            a = math.radians(a0 + (a1 - a0) * i / seg)
            out.append(p(rx, rz, y, a))
            inn.append(p(rx - thick, rz - thick, y, a))
    n, k = seg + 1, len(rows)
    faces, o = [], len(out)
    for r in range(k - 1):
        for i in range(seg):
            a, b, c, d = r * n + i, r * n + i + 1, (r + 1) * n + i + 1, (r + 1) * n + i
            faces += [(a, b, c, d), (o + d, o + c, o + b, o + a)]
    for i in range(seg):
        faces += [(i + 1, i, o + i, o + i + 1), ((k - 1) * n + i, (k - 1) * n + i + 1, o + (k - 1) * n + i + 1, o + (k - 1) * n + i)]
    for r in range(k - 1):
        for e in (0, seg):
            a, b = r * n + e, (r + 1) * n + e
            faces.append((a, b, o + b, o + a))
    m.add(key, out + inn, faces)


def cap_of(m, key, r=0.66, y=0.12, tall=0.62, drop=0.0, hairline=0.0, wide=1.0):
    """The top of a head covered, down to `drop` below `y` at the back; `hairline` degrees open in front."""
    rows = []
    if drop:
        rows.append((r * 0.99 * wide, r, y - drop, 62, 298))
        rows.append((r * 1.02 * wide, r * 1.03, y - drop * 0.5, 58, 302))
    for i in range(7):
        a = math.radians(90 * i / 6)
        cut = hairline * max(0, 1 - i / 3)
        rows.append((max(r * math.cos(a), 0.09) * wide, max(r * math.cos(a), 0.09), y + tall * math.sin(a), cut, 360 - cut))
    shell(m, key, rows)
    # (as plain blocks: the crown, clear of the eyes, and the back of the head)
    m.note(key, "B", (0, y + tall * 0.72, 0.02), (1, 0, 0), (0, 1, 0), (r * 1.96, tall * 0.62, r * 1.96))
    m.note(key, "B", (0, y + tall * 0.2, r * 0.42), (1, 0, 0), (0, 1, 0), (r * 1.94, tall * 0.44, r * 1.12))
    if drop:
        m.note(key, "B", (0, y - drop / 2, r * 0.8), (1, 0, 0), (0, 1, 0), (r * 1.8, drop, 0.3))


def fringe(m, key, r, rolls):
    """The front of `cap_of`'s hair, closed over the forehead down to just above the eyes, with soft rolls
    along its edge: (x, wide, tilt)."""
    shell(m, key, [(r * 1.03, r * 1.04, 0.31, -50, 50), (r * 0.98, r * 0.99, 0.42, -50, 50), (r * 0.84, r * 0.85, 0.58, -44, 44), (r * 0.55, r * 0.55, 0.7, -40, 40)], 0.09)
    for x, wide, tilt in rolls:
        z = -math.sqrt(max(0.01, (r * 1.0) ** 2 - x * x))
        with m.at(move(x, 0.36, z + 0.02) @ turn_y(-math.degrees(math.asin(x / r))) @ turn_z(tilt)):
            m.ball(key, (0, 0, 0), (wide, 0.18, 0.2), 14, 7)


def head(m):
    if DUMMY:
        m.mat("Skin", rgb(226, 178, 142), "Trim", angle=60)
        with m.hush():
            m.lathe("Skin", (0, -0.6, 0), [(0.42, 0), (0.56, 0.12), (0.6, 0.35), (0.6, 0.85), (0.5, 1.1), (0.2, 1.2)], 24)
            for s in (-1, 1):
                m.ball("Skin", (s * 0.2, 0.05, -0.6), 0.1, 8, 5)


def chest(m):
    if DUMMY:
        m.mat("Body", rgb(170, 176, 186), "Trim", bevel=0.12)
        with m.hush():
            m.box("Body", (0, -0.8, 0), (2, 1.6, 1))
            for s in (-1, 1):
                m.box("Body", (s * 1.5, -1.4, 0), (1, 2.2, 1))


def coat(m, key, trim, buttons=None, open_=0.2, foot=-0.84, collar=True, flare=1.0, lapel=None, long=0.0):
    """A jacket round the chest, open by `open_` studs each side of the middle; `long` hangs lower."""
    def row(rx, rz, y, gap):  # (the gap's half width, in studs)
        a = math.degrees(math.asin((gap / rx) ** (1 / 0.32)))
        return (rx, rz, y, a, 360 - a)
    rows = [row(1.07 * flare, 0.6 * flare, foot - long, open_ + 0.12)] if long else []
    rows += [row(1.05, 0.57, foot, open_ + 0.03), row(1.05, 0.57, 0.2, open_), row(1.05, 0.58, 0.7, open_ + 0.14), row(0.98, 0.54, 0.85, open_ + 0.3)]
    shell(m, key, rows, 0.055, 0.32, 44)
    m.note(key, "B", (0, (foot + 0.82) / 2, 0.03), (1, 0, 0), (0, 1, 0), (2.08, 0.82 - foot, 1.08))
    if collar:
        shell(m, trim, [(0.52, 0.5, 0.78, 34, 326), (0.6, 0.6, 1.0, 40, 320), (0.68, 0.68, 0.86, 44, 316)], 0.05, 0.8)
        m.note(trim, "B", (0, 0.9, 0.42), (1, 0, 0), (0, 1, 0), (1.1, 0.24, 0.2))
    if lapel:
        for s in (-1, 1):
            m.prism(lapel, [(s * 0.12, -0.25), (s * 0.5, 0.42), (s * 0.4, 0.5), (s * 0.56, 0.62), (s * 0.4, 0.84), (s * 0.2, 0.84)], -0.665, -0.6, "z")
    if buttons:
        for s in ((-1, 1) if buttons[1] else (1,)):
            for k in range(3):
                m.cyl(buttons[0], (s * (0.3 if buttons[1] else 0.12), -0.6 + k * 0.32, -0.57), (s * (0.3 if buttons[1] else 0.12), -0.6 + k * 0.32, -0.62), 0.055, seg=10)


def piece(name, on, mats):
    m = Tale(name)
    for key, color, *more in mats:
        m.mat(key, color, more[0] if more else "Seats", angle=50, solid=False)
    {"Head": head, "Torso": chest}.get(on, lambda _: None)(m)
    return m


# --- Saltline ----------------------------------------------------------------------------------------------

def marina_hair():
    m = piece("MarinaHair", "Head", [("Hair", HAIR_BLACK)])
    cap_of(m, "Hair", 0.68, 0.14, 0.62, 0.5, 40)
    fringe(m, "Hair", 0.68, [(0.2, 0.62, -9), (-0.3, 0.46, 13)])  # swept over
    return m


def raincoat():
    m = piece("Raincoat", "Torso", [("Coat", YELLOW), ("Edge", rgb(226, 168, 44)), ("Button", DARK, "Metal")])
    coat(m, "Coat", "Edge", ("Button", False), 0.02, -0.84, True, 1.08, None, 0.5)
    shell(m, "Coat", [(0.62, 0.62, 0.8, 70, 290), (0.8, 0.84, 0.92, 80, 280), (0.74, 0.86, 1.2, 96, 264), (0.5, 0.7, 1.3, 110, 250)], 0.07, 0.9)
    for s in (-1, 1):
        m.box("Edge", (s * 0.58, -0.62, -0.61), (0.56, 0.1, 0.05))
    return m


def rain_hood():
    """Up, for the storm: young Marina's."""
    m = piece("RainHood", "Head", [("Coat", YELLOW), ("Edge", rgb(226, 168, 44))])
    rows = [(0.7, 0.72, -0.62, 40, 320), (0.8, 0.82, -0.2, 34, 326), (0.82, 0.86, 0.25, 34, 326), (0.7, 0.78, 0.62, 36, 324), (0.4, 0.5, 0.84, 30, 330), (0.1, 0.12, 0.92, 10, 350)]
    shell(m, "Coat", rows, 0.07, 0.9)
    m.note("Coat", "B", (0, 0.1, 0.3), (1, 0, 0), (0, 1, 0), (1.56, 1.5, 0.95))
    m.box("Edge", (0, 0.66, -0.62), (0.95, 0.1, 0.36), turn_x(8))
    return m


def voss_cap():
    m = piece("VossCap", "Head", [("Navy", COAT_NAVY), ("White", WHITE), ("Peak", DARK, "Tire"), ("Brass", GOLD, "Metal")])
    m.cyl("Navy", (0, 0.32, 0), (0, 0.58, 0), 0.67, 0.7, seg=28)
    m.lathe("White", (0, 0.56, 0), [(0.7, 0), (0.84, 0.12), (0.82, 0.2), (0.3, 0.3)], 28)
    with m.at(move(0, 0.4, -0.6) @ turn_x(-6)):
        m.prism("Peak", [(-0.56, 0.12), (0.56, 0.12), (0.46, -0.24), (0.2, -0.36), (-0.2, -0.36), (-0.46, -0.24)], -0.03, 0.04)
    m.cyl("Brass", (0, 0.48, -0.68), (0, 0.48, -0.74), 0.12, seg=14)
    m.box("Brass", (0, 0.33, -0.64), (1.0, 0.06, 0.12))
    return m


def beard(name, color, long, full=1.0, mustache=True):
    m = piece(name, "Head", [("Beard", color)])
    rows = [(0.2, 0.44, -0.62 - long, -34, 34), (0.42 * full, 0.6, -0.56 - long * 0.5, -58, 58), (0.6 * full, 0.68, -0.42, -76, 76), (0.65, 0.68, -0.24, -90, 90)]
    shell(m, "Beard", rows, 0.12, 0.9, 22)
    for s in (-1, 1):
        shell(m, "Beard", [(0.66, 0.67, -0.26, s * 58, s * 92), (0.65, 0.65, 0.16, s * 74, s * 94)], 0.09, 0.9, 6)
    m.note("Beard", "B", (0, -0.45 - long / 2, -0.56), (1, 0, 0), (0, 1, 0), (0.95 * full, 0.34 + long, 0.26))
    if mustache:
        for s in (-1, 1):
            with m.at(move(s * 0.17, -0.2, -0.64) @ turn_z(s * -14)):
                m.ball("Beard", (0, 0, 0), (0.42, 0.15, 0.16), 12, 6)
    return m


def voss_beard():
    return beard("VossBeard", SNOW, 0.06)


def voss_coat():
    m = piece("VossCoat", "Torso", [("Navy", COAT_NAVY), ("Edge", rgb(32, 42, 72)), ("Brass", GOLD, "Metal")])
    coat(m, "Navy", "Edge", ("Brass", True), 0.02, -0.84, True, 1.05, "Edge", 0.55)
    for s in (-1, 1):
        m.box("Brass", (s * 0.82, 0.8, 0), (0.34, 0.05, 0.5))
    return m


def pete_cap():
    m = piece("PeteCap", "Head", [("Wool", rgb(176, 74, 58)), ("Cuff", rgb(148, 58, 48))])
    cap_of(m, "Wool", 0.69, 0.3, 0.6)
    ring = [(0.7 * math.sin(math.tau * i / 28), 0.32, 0.7 * math.cos(math.tau * i / 28)) for i in range(28)]
    m.tube("Cuff", ring, 0.11, 8, loop=True)
    for i in range(14):
        a = math.tau * i / 14
        with m.hush():
            m.beam("Cuff", (0.7 * math.sin(a), 0.4, 0.7 * math.cos(a)), (0.44 * math.sin(a), 0.77, 0.44 * math.cos(a)), 0.05)
    return m


def pete_beard():
    return beard("PeteBeard", GRAY, 0.42, 1.08)


def danny_cap():
    m = piece("DannyCap", "Head", [("Wool", rgb(52, 92, 140)), ("Hair", HAIR_BLACK)])
    cap_of(m, "Wool", 0.68, 0.34, 0.5)
    ring = [(0.69 * math.sin(math.tau * i / 28), 0.36, 0.69 * math.cos(math.tau * i / 28)) for i in range(28)]
    m.tube("Wool", ring, 0.09, 8, loop=True)
    shell(m, "Hair", [(0.65, 0.66, -0.22, 74, 286), (0.67, 0.68, 0.3, 62, 298)], 0.07, 0.95)
    m.ball("Hair", (0.14, 0.26, -0.6), (0.62, 0.22, 0.2), 12, 6)
    return m


# --- Marlow ------------------------------------------------------------------------------------------------

def nadia_hair():
    m = piece("NadiaHair", "Head", [("Hair", rgb(58, 40, 40)), ("Pin", GOLD, "Metal")])
    cap_of(m, "Hair", 0.665, 0.12, 0.6, 0.34, 46)
    m.ball("Hair", (0, 0.42, 0.68), (0.62, 0.62, 0.5), 16, 10)
    m.tube("Hair", [(0.27 * math.sin(math.tau * i / 14), 0.42 + 0.27 * math.cos(math.tau * i / 14), 0.66) for i in range(14)], 0.08, 6, loop=True)
    m.cyl("Pin", (-0.4, 0.66, 0.74), (0.36, 0.22, 0.74), 0.025, seg=6)
    fringe(m, "Hair", 0.67, [(-0.18, 0.66, 9), (0.32, 0.42, -12)])
    return m


def suit(name, cloth, dark, shirt, tie, square=None):
    m = piece(name, "Torso", [("Cloth", cloth), ("Dark", dark), ("Shirt", shirt), ("Tie", tie), ("Button", DARK, "Metal")])
    coat(m, "Cloth", "Dark", ("Button", False), 0.1, -0.84, False, 1.0, "Dark", 0.32)
    m.box("Shirt", (0, -0.7, -0.515), (0.56, 1.5, 0.05))
    shell(m, "Shirt", [(0.45, 0.44, 0.74, 14, 346), (0.44, 0.43, 0.98, 18, 342)], 0.05, 0.9)
    m.prism("Tie", [(-0.07, 0.72), (0.07, 0.72), (0.1, -0.35), (0, -0.52), (-0.1, -0.35)], -0.585, -0.545, "z")
    m.box("Tie", (0, 0.68, -0.6), (0.17, 0.14, 0.09), taper=1.2)
    if square:
        m.mat("Square", square, "Seats", solid=False)
        m.prism("Square", [(-0.68, 0.26), (-0.42, 0.26), (-0.46, 0.42), (-0.55, 0.35), (-0.62, 0.44)], -0.625, -0.585, "z")
    return m


def nadia_suit():
    return suit("NadiaSuit", rgb(70, 74, 86), rgb(52, 56, 68), WHITE, rgb(52, 56, 68))


def vincent_suit():
    return suit("VincentSuit", rgb(124, 40, 58), rgb(92, 28, 44), CREAM, GOLD, GOLD)


def vincent_hair():
    m = piece("VincentHair", "Head", [("Hair", SILVER)])
    cap_of(m, "Hair", 0.675, 0.14, 0.58, 0.32, 44)
    with m.at(move(0, 0.56, -0.34) @ turn_x(24)):  # swept back
        m.ball("Hair", (0, 0, 0), (1.02, 0.44, 0.86), 18, 9)
    with m.hush():
        for x in (-0.24, 0.02, 0.26):
            m.tube("Hair", [(x, 0.5, -0.72), (x, 0.74, -0.5), (x, 0.8, -0.2), (x, 0.74, 0.1)], 0.045, 6)
    return m


def marlow_head():
    m = piece("MarlowHead", "Head", [("Hair", SNOW), ("Wire", GOLD, "Metal"), ("Glass", rgb(200, 224, 232), "Glass")])
    shell(m, "Hair", [(0.65, 0.66, -0.2, 84, 276), (0.69, 0.71, 0.1, 78, 282), (0.62, 0.64, 0.34, 84, 276)], 0.1, 0.95)
    m.note("Hair", "B", (0, 0.08, 0.6), (1, 0, 0), (0, 1, 0), (1.2, 0.5, 0.2))
    for s in (-1, 1):
        with m.at(move(s * 0.16, -0.18, -0.63) @ turn_z(s * -20)):
            m.ball("Hair", (0, 0, 0), (0.4, 0.17, 0.16), 12, 6)
        m.ball("Hair", (s * 0.22, 0.27, -0.6), (0.28, 0.08, 0.1), 10, 5)
        glasses(m, s)
    m.cyl("Wire", (-0.08, 0.08, -0.68), (0.08, 0.08, -0.68), 0.022, seg=6)
    return m


def glasses(m, s, r=0.16):
    m.tube("Wire", [(s * 0.23 + r * math.cos(math.tau * i / 18), 0.06 + r * math.sin(math.tau * i / 18), -0.67) for i in range(18)], 0.022, 6, loop=True)
    m.cyl("Glass", (s * 0.23, 0.06, -0.665), (s * 0.23, 0.06, -0.68), r * 0.94, seg=18)
    m.beam("Wire", (s * 0.39, 0.08, -0.66), (s * 0.63, 0.1, 0), 0.035)


def cardigan():
    m = piece("Cardigan", "Torso", [("Wool", rgb(82, 122, 84)), ("Rib", rgb(64, 100, 70)), ("Shirt", CREAM), ("Button", WOOD_DARK)])
    coat(m, "Wool", "Rib", ("Button", False), 0.22, -0.84, False, 1.02, None, 0.24)
    m.box("Shirt", (0, -0.7, -0.515), (0.56, 1.5, 0.05))
    for s in (-1, 1):
        m.beam("Rib", (s * 0.27, -1.0, -0.6), (s * 0.24, 0.5, -0.6), 0.09, 0.05)
        m.beam("Rib", (s * 0.24, 0.5, -0.6), (s * 0.42, 0.88, -0.44), 0.09, 0.05)
    return m


def cane():
    """Its handle's at 0."""
    m = piece("Cane", None, [("Wood", rgb(96, 60, 44), "Trim"), ("Silver", STEEL, "Metal")])
    m.cyl("Wood", (0, -3.0, 0), (0, -0.1, 0), 0.07, 0.1, seg=10)
    m.cyl("Silver", (0, -0.34, 0), (0, -0.22, 0), 0.13, seg=12)
    m.tube("Wood", [(0, -0.12, 0), (0, 0.12, -0.03), (0, 0.24, -0.18), (0, 0.2, -0.38), (0, 0.06, -0.48)], 0.1, 8)
    m.cyl("Silver", (0, -3.08, 0), (0, -2.94, 0), 0.09, seg=10)
    return m


def rosa_head():
    m = piece("RosaHead", "Head", [("Hair", rgb(120, 108, 110)), ("Wire", rgb(150, 60, 60), "Metal"), ("Glass", rgb(200, 224, 232), "Glass")])
    cap_of(m, "Hair", 0.67, 0.12, 0.6, 0.4, 44)
    m.ball("Hair", (0, -0.1, 0.72), (0.56, 0.5, 0.42), 14, 9)
    fringe(m, "Hair", 0.68, [(-0.26, 0.5, 11), (0.26, 0.5, -11)])
    for s in (-1, 1):
        glasses(m, s, 0.17)
    m.cyl("Wire", (-0.07, 0.08, -0.68), (0.07, 0.08, -0.68), 0.022, seg=6)
    return m


def rosa_young():
    m = piece("RosaYoung", "Head", [("Hair", rgb(66, 44, 40)), ("Wire", rgb(150, 60, 60), "Metal"), ("Glass", rgb(200, 224, 232), "Glass")])
    cap_of(m, "Hair", 0.68, 0.12, 0.6, 0.85, 44)
    fringe(m, "Hair", 0.68, [(-0.26, 0.5, 11), (0.26, 0.5, -11)])
    for s in (-1, 1):
        glasses(m, s, 0.17)
    m.cyl("Wire", (-0.07, 0.08, -0.68), (0.07, 0.08, -0.68), 0.022, seg=6)
    return m


def child_hair():
    """Nadia at twelve: two braids."""
    m = piece("ChildHair", "Head", [("Hair", rgb(58, 40, 40)), ("Bow", rgb(214, 88, 84))])
    cap_of(m, "Hair", 0.67, 0.12, 0.6, 0.36, 44)
    fringe(m, "Hair", 0.67, [(-0.24, 0.48, 4), (0.24, 0.48, -4)])
    for s in (-1, 1):
        for k in range(5):
            m.ball("Hair", (s * (0.62 + 0.05 * (k % 2)), -0.16 - k * 0.2, 0.24), (0.27 - k * 0.02, 0.27, 0.26 - k * 0.02), 10, 6)
        m.ball("Bow", (s * 0.64, -1.02, 0.24), (0.24, 0.14, 0.24), 10, 6)
    return m


def police_cap():
    m = piece("OfficerCap", "Head", [("Navy", rgb(52, 66, 104)), ("Peak", DARK, "Tire"), ("Badge", GOLD, "Metal")])
    m.cyl("Navy", (0, 0.32, 0), (0, 0.56, 0), 0.67, 0.7, seg=28)
    m.lathe("Navy", (0, 0.54, 0), [(0.7, 0), (0.88, 0.16), (0.84, 0.26), (0.3, 0.34)], 28)
    with m.at(move(0, 0.4, -0.6) @ turn_x(-6)):
        m.prism("Peak", [(-0.56, 0.12), (0.56, 0.12), (0.46, -0.24), (0.2, -0.34), (-0.2, -0.34), (-0.46, -0.24)], -0.03, 0.04)
    m.prism("Badge", [(-0.12, 0.62), (0, 0.7), (0.12, 0.62), (0.09, 0.44), (0, 0.38), (-0.09, 0.44)], -0.82, -0.7, "z")
    return m


def waiter():
    m = suit("WaiterJacket", WHITE, rgb(228, 226, 216), rgb(250, 250, 248), DARK)
    m.box("Tie", (0, 0.62, -0.66), (0.42, 0.17, 0.07))
    return m


# --- Ridgeback ---------------------------------------------------------------------------------------------

def boone_beard():
    return beard("BooneBeard", HAIR_RED, 0.2, 1.1)


def boone_cap():
    m = piece("BooneCap", "Head", [("Green", rgb(74, 112, 76)), ("Front", CREAM), ("Hair", HAIR_RED)])
    rows = [(0.68, 0.69, 0.38, 52, 308), (0.68, 0.69, 0.5, 52, 308), (0.56, 0.57, 0.74, 52, 308), (0.1, 0.1, 0.9, 52, 308)]
    shell(m, "Green", rows, 0.06, 0.95)
    shell(m, "Front", [(r, d, y, -52, 52) for r, d, y, _, _ in rows], 0.06, 0.95, 14)
    m.note("Green", "B", (0, 0.7, 0.04), (1, 0, 0), (0, 1, 0), (1.26, 0.42, 1.26))
    with m.at(move(0, 0.5, -0.6) @ turn_x(2)):
        m.prism("Green", [(-0.52, 0.12), (0.52, 0.12), (0.48, -0.28), (0.24, -0.42), (-0.24, -0.42), (-0.48, -0.28)], -0.03, 0.04)
    m.ball("Green", (0, 0.91, 0), 0.12, 8, 5)
    shell(m, "Hair", [(0.64, 0.66, -0.18, 80, 280), (0.665, 0.675, 0.27, 72, 288), (0.65, 0.66, 0.44, 72, 288)], 0.07, 0.95)
    return m


def jolene_hair():
    m = piece("JoleneHair", "Head", [("Hair", HAIR_RED), ("Tie", rgb(70, 146, 150))])
    cap_of(m, "Hair", 0.675, 0.12, 0.6, 0.38, 44)
    fringe(m, "Hair", 0.675, [(0.18, 0.64, -9), (-0.32, 0.42, 12)])
    for k in range(7):  # one braid, over the shoulder
        t = k / 6
        m.ball("Hair", (0.3 + 0.38 * math.sin(t * 1.9), -0.3 - t * 1.25, 0.6 - t * 1.22), (0.34 - 0.08 * t, 0.3, 0.32 - 0.08 * t), 10, 7)
    m.ball("Tie", (0.66, -1.72, -0.68), (0.24, 0.14, 0.24), 10, 6)
    return m


def jolene_jacket():
    m = piece("DenimJacket", "Torso", [("Denim", rgb(92, 128, 172)), ("Seam", rgb(70, 100, 142)), ("Brass", GOLD, "Metal"), ("Lining", CREAM)])
    coat(m, "Denim", "Lining", None, 0.3, -0.8)
    for s in (-1, 1):
        m.box("Seam", (s * 0.56, 0.1, -0.61), (0.5, 0.34, 0.05))
        m.box("Denim", (s * 0.56, 0.36, -0.63), (0.54, 0.14, 0.06))
        m.ball("Brass", (s * 0.56, 0.42, -0.66), 0.07, 8, 5)
        m.beam("Seam", (s * 0.34, -0.8, -0.6), (s * 0.34, 0.6, -0.6), 0.07, 0.05)
    shell(m, "Seam", [(1.08, 0.6, -0.9, 1.1, 358.9), (1.08, 0.6, -0.72, 1.1, 358.9)], 0.06, 0.32, 44)
    return m


def cutter_hat():
    m = piece("CutterHat", "Head", [("Felt", rgb(112, 90, 72)), ("Band", rgb(62, 50, 46)), ("Hair", rgb(92, 84, 82))])
    m.lathe("Felt", (0, 0.3, 0), [(1.16, 0.06), (1.12, 0.0), (0.69, 0.02), (0.69, 0.1), (1.14, 0.1)], 32, closed=False)
    m.lathe("Felt", (0, 0.32, 0), [(0.7, 0), (0.66, 0.36), (0.56, 0.52), (0.28, 0.5), (0.1, 0.46)], 28)
    m.cyl("Band", (0, 0.41, 0), (0, 0.55, 0), 0.715, 0.705, seg=28)
    shell(m, "Hair", [(0.65, 0.67, -0.32, 80, 280), (0.67, 0.68, 0.3, 74, 286)], 0.07, 0.95)
    return m


def cutter_stubble():
    return beard("CutterBeard", rgb(92, 84, 82), -0.06, 1.0)


def glove():
    """Over a hand, the arm coming down into it from above."""
    m = piece("Glove", None, [("Leather", rgb(150, 104, 66)), ("Cuff", rgb(120, 80, 52))])
    m.mat("Leather", rgb(150, 104, 66), "Seats", bevel=0.1, angle=50, solid=False)
    m.box("Leather", (0, -0.2, 0), (1.1, 0.5, 1.1))
    m.box("Cuff", (0, 0.3, 0), (1.14, 0.36, 1.14), taper=1.02)
    return m


def ada_scarf():
    m = piece("AdaScarf", "Head", [("Scarf", rgb(222, 96, 74)), ("Dot", CREAM), ("Hair", HAIR_BROWN)])
    cap_of(m, "Hair", 0.665, 0.1, 0.58, 0.8, 46)
    ring = [(0.71, 0.73, 0.22, 0, 360), (0.72, 0.74, 0.36, 0, 360), (0.66, 0.68, 0.5, 0, 360)]
    shell(m, "Scarf", ring, 0.06, 0.95)
    m.note("Scarf", "B", (0, 0.36, 0), (1, 0, 0), (0, 1, 0), (1.42, 0.26, 1.42))
    for s in (-1, 1):
        with m.at(move(0.2 + s * 0.13, 0.62, -0.62) @ turn_z(-s * 38)):
            m.ball("Scarf", (0, 0.05, 0), (0.17, 0.4, 0.14), 10, 6)
    for i in range(11):
        a = math.tau * i / 11
        with m.hush():
            m.ball("Dot", (0.71 * math.sin(a), 0.36, -0.73 * math.cos(a)), 0.09, 7, 4)
    return m


def plaid():
    m = piece("PlaidShirt", "Torso", [("Red", rgb(186, 66, 56)), ("Dark", rgb(92, 38, 42)), ("Tee", CREAM)])
    coat(m, "Red", "Red", None, 0.34, -0.84, True, 1.03, None, 0.26)
    m.box("Tee", (0, -0.78, -0.515), (0.74, 1.56, 0.05))
    for y in (-0.72, -0.34, 0.04, 0.42):
        shell(m, "Dark", [(1.064, 0.584, y, 1.9, 358.1), (1.064, 0.584, y + 0.1, 1.9, 358.1)], 0.03, 0.32, 44)
    for s in (-1, 1):
        for x in (0.42, 0.78):
            for z in (-0.6, 0.595):
                m.box("Dark", (s * x, -0.84, z), (0.09, 1.5, 0.03))
    return m


# --- the legends -------------------------------------------------------------------------------------------

def gambler_hat():
    m = piece("GamblerHat", "Head", [("Felt", rgb(54, 48, 60)), ("Band", rgb(176, 58, 62)), ("Card", WHITE), ("Pip", rgb(200, 60, 60))])
    m.lathe("Felt", (0, 0.32, 0), [(1.02, 0.12), (0.98, 0.02), (0.69, 0.0), (0.69, 0.08), (0.98, 0.12)], 32, closed=False)
    m.lathe("Felt", (0, 0.34, 0), [(0.69, 0), (0.7, 0.42), (0.6, 0.46), (0.1, 0.4)], 28)
    m.cyl("Band", (0, 0.42, 0), (0, 0.56, 0), 0.71, 0.715, seg=28)
    with m.at(move(0.5, 0.42, -0.58) @ turn_y(-40) @ turn_z(14)):
        m.box("Card", (0, 0, 0), (0.3, 0.42, 0.02))
        m.prism("Pip", [(-0.06, 0.24), (0, 0.33), (0.06, 0.24), (0, 0.15)], -0.025, -0.012, "z")
    return m


def bee_hat():
    m = piece("BeeHat", "Head", [("Straw", rgb(238, 208, 140)), ("Band", rgb(92, 70, 52)), ("Veil", rgb(220, 226, 226), "Glass"), ("Hem", WHITE)])
    m.lathe("Straw", (0, 0.36, 0), [(1.3, 0.0), (1.28, 0.06), (0.7, 0.1), (0.69, 0.0)], 32, closed=False)
    m.lathe("Straw", (0, 0.4, 0), [(0.7, 0), (0.66, 0.34), (0.5, 0.46), (0.1, 0.48)], 28)
    m.cyl("Band", (0, 0.46, 0), (0, 0.6, 0), 0.71, 0.7, seg=28)
    shell(m, "Veil", [(0.98, 0.98, -0.86, 0, 360), (1.16, 1.16, 0.34, 0, 360)], 0.02, 1, 32)
    m.tube("Hem", [(0.98 * math.sin(math.tau * i / 32), -0.88, 0.98 * math.cos(math.tau * i / 32)) for i in range(32)], 0.05, 6, loop=True)
    m.note("Veil", "C", (0, -0.26, 0), (0, 1, 0), (1, 0, 0), (1.2, 2.1, 2.1))
    return m


MAKERS = [marina_hair, raincoat, rain_hood, voss_cap, voss_beard, voss_coat, pete_cap, pete_beard, danny_cap,
          nadia_hair, nadia_suit, vincent_suit, vincent_hair, marlow_head, cardigan, cane, rosa_head, rosa_young, child_hair, police_cap, waiter,
          boone_beard, boone_cap, jolene_hair, jolene_jacket, cutter_hat, cutter_stubble, glove, ada_scarf, plaid, gambler_hat, bee_hat]
TORSO = {"Raincoat", "VossCoat", "NadiaSuit", "VincentSuit", "Cardigan", "WaiterJacket", "DenimJacket", "PlaidShirt"}

if __name__ == "__main__":
    names = [f().name for f in []] or ["MarinaHair", "Raincoat", "RainHood", "VossCap", "VossBeard", "VossCoat", "PeteCap", "PeteBeard", "DannyCap", "NadiaHair", "NadiaSuit", "VincentSuit",
                                       "VincentHair", "MarlowHead", "Cardigan", "Cane", "RosaHead", "RosaYoung", "ChildHair", "OfficerCap", "WaiterJacket", "BooneBeard", "BooneCap", "JoleneHair",
                                       "DenimJacket", "CutterHat", "CutterBeard", "Glove", "AdaScarf", "PlaidShirt", "GamblerHat", "BeeHat"]
    views = {n: [("a", (-3.6, 1.6, -5.6), (0, -0.1, 0), 50)] if n in TORSO else [("a", (-2.2, 1.0, -3.4), (0, -0.05, 0), 50)] for n in names}
    build(MAKERS, "Cast", "What the tales' people wear, as plain parts.", views)
