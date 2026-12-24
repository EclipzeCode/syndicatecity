"""The city's everyday buildings, remade: two shops, apartments, a brick block, two offices and the
downtown tower. Same names, sizes, fronts and part names as the first ones (buildings.py), so each drops
into the spot its old one stood in and takes the same wall color and night lights.

    blender --background --python art/blender/cityblocks.py                      (writes CityBlocks.fbx)
    blender --background --python art/blender/cityblocks.py -- preview <folder> [only shop,tower]
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import finekit  # noqa: E402
import kit  # noqa: E402
from finekit import BLOOM, CURTAIN, LAMP, LEAF, LIT, PLINTH, SILVER, STORY, STRIPE, Fine, rgb, rounded, spread  # noqa: E402
from kit import move, turn_y  # noqa: E402

DEEP = 0.8


def city(name, wall, seed, awning=None, glass=finekit.PANE):
    m = Fine(name, wall, seed, glass)
    m.mat("Plinth", PLINTH, "Concrete")
    m.mat("Door", finekit.PANE, "Glass")
    m.mat("WindowsShop", glass, "Glass")
    m.mat("Leaves", LEAF, "Accent", angle=180)
    m.mat("Flowers", BLOOM, "Accent", angle=180)
    if awning:
        m.mat("Awning", awning, "Accent")
        m.mat("AwningStripe", STRIPE, "Accent")
        m.mat("Sign", awning, "Accent")
    return m


def core(m, w, d, top):
    """What's behind the walls' openings."""
    m.box("Body", (0, 0, 0), (w - 2 * DEEP, top, d - 2 * DEEP))


def base(m, w, d, front_gap):
    """A plinth round the foot of the walls, open at the front for a shop."""
    for name in ("back", "left", "right"):
        long = w if name == "back" else d
        with m.side(name, w, d):
            m.box("Plinth", (0, 0, 0), (long + (0.6 if name == "back" else 0), 1.4, 0.6))
    with m.side("front", w, d):
        side = (w - front_gap) / 2
        for s in (-1, 1):
            m.box("Plinth", (s * (w / 2 + 0.3 - (side + 0.3) / 2), 0, 0), (side + 0.3, 1.4, 0.6))


def panels(m, long, n):
    """Sunk panels along a blank ground floor."""
    step = (long - 7) / n
    for i in range(n):
        u = -long / 2 + 3.5 + (i + 0.5) * step
        m.opening(u, 2.6, step - 1.6, 8.2)
        m.box("Trim", (u, 2.2, -0.2), (step - 1.0, 0.4, 0.4))


def back_door(m, x):
    m.box("Trim", (x, 0, -0.35), (6.2, 0.5, 2.2))
    m.box("Frame", (x, 0.5, -0.1), (4.6, 7.9, 0.6))
    m.box("RoofUnits", (x, 0.6, -0.3), (3.7, 7.2, 0.5))
    m.box("Frame", (x + 1.3, 3.8, -0.62), (0.25, 0.8, 0.2))
    m.box("Trim", (x, 8.7, -1.1), (6, 0.35, 2.4))


def fire_escape(m, x, floors, first, wide=9.0):
    """Iron landings with steps between them, on a back wall."""
    out = 3.4
    for f in range(floors):
        y = first + f * STORY - 0.7
        m.box("Frame", (x, y, -out / 2), (wide, 0.25, out))
        for k in range(3):
            m.box("Frame", (x, y + 0.25 + 1.05 * (k + 1), -out + 0.08), (wide, 0.14, 0.14))
            for s in (-1, 1):
                m.box("Frame", (x + s * (wide / 2 - 0.07), y + 0.25 + 1.05 * (k + 1), -out / 2 + 0.08), (0.14, 0.14, out - 0.3))
        for i in range(5):
            m.box("Frame", (x - wide / 2 + 0.1 + i * (wide - 0.2) / 4, y + 0.25, -out + 0.08), (0.2, 3.35, 0.2))
        for s in (-1, 1):
            m.beam("Frame", (x + s * (wide / 2 - 0.5), y, -out + 0.4), (x + s * (wide / 2 - 0.5), y - 2.6, -0.05), 0.2)
        if f:
            for z in (-2.9, -1.5):
                m.beam("Frame", (x - wide / 2 + 1.2, y - STORY + 0.25, z), (x + wide / 2 - 1.2, y, z), 0.16, 0.5)
            for i in range(1, 11):
                t = i / 11
                m.box("Frame", (x - wide / 2 + 1.2 + (wide - 2.4) * t, y - STORY + 0.3 + (STORY - 0.3) * t, -2.2), (0.8, 0.1, 1.3))


# --- shops ----------------------------------------------------------------------------------------------

def shops(name, h, wall, awning, seed, tall):
    w, d = 29.0, 56.0
    m = city(name, wall, seed, awning)
    top = h + 1.6
    core(m, w, d, h)
    base(m, w, d, 23.4)
    rows = [14.7, 26.1] if tall else [14.8]
    high = 4.9 if tall else 5.7
    for name_ in finekit.SIDES:
        long = w if name_ in ("front", "back") else d
        with m.side(name_, w, d):
            for f, y in enumerate(rows):
                last = f == len(rows) - 1
                for u in spread(long, 7.0 if name_ != "front" else 7.4):
                    if name_ == "front" and tall and abs(u) < 1:
                        continue  # (the bay window's there)
                    if name_ == "front":
                        m.window(u, y, 4.4, high, rise=2.0 if tall and last else 0, head="hood" if tall and last else "key", cross=(0.6,))
                        if not (tall and last):
                            m.flowers(u, y - 0.15, 4.2)
                    else:
                        m.window(u, y, 4.2, high)
            if name_ == "front":
                m.shopfront(0, 20.0)
                m.blade(12.3 if not tall else 12.6, 17.2)
            elif name_ == "back":
                back_door(m, 5)
                m.drain(-w / 2 + 1.5, h - 2.4)
                for s in (-1, 1):
                    m.box("Frame", (-6 + s * 1.7, 3.2, -0.3), (0.25, 4.4, 0.5))
                m.box("RoofUnits", (-6, 3.4, -0.35), (3.2, 4.0, 0.7))
            else:
                m.drain(-d / 2 + 2.6, h - 2.4)
                panels(m, d, 4)
            m.facade("Body", long, 0, top)
    if tall:  # a bay window over the door, two stories high
        with m.side("front", w, d):
            y0, y1 = 13.9, 31.3
            plan = [(-3.6, 0.0), (-2.3, -2.3), (2.3, -2.3), (3.6, 0.0)]
            for (ax, az), (bx, bz) in zip(plan, plan[1:]):
                long = math.hypot(bx - ax, bz - az)
                yaw = math.degrees(math.atan2(az - bz, bx - ax))
                with m.at(move((ax + bx) / 2, 0, (az + bz) / 2) @ turn_y(yaw)):
                    wide = long - 0.9
                    for y in rows:
                        m.window(0, y, wide, 5.0, deep=0.45, bars=1 if wide > 3 else 0, sill=False, head=None, chance=0.8)
                    m.facade("Body", long, y0, y1, deep=0.45)
                    m.box("Trim", (0, 20.6, -0.1), (long + 0.1, 0.5, 0.4))
                    m.box("Trim", (0, 25.2, -0.12), (long + 0.1, 0.5, 0.5))
            grow = lambda k: [(-3.6 - k, 0.0), (-2.3 - k * 0.6, -2.3 - k), (2.3 + k * 0.6, -2.3 - k), (3.6 + k, 0.0)]  # noqa: E731
            m.prism("Trim", grow(0.35), y0 - 0.5, y0 + 0.02)
            m.prism("Trim", grow(0.4), y1 - 0.02, y1 + 0.6)
            for a, b, lo, hi in ((0.35, -1.4, y0 - 0.5, y0 - 1.9), (0.3, -2.0, y1 + 0.6, y1 + 1.5)):  # a molded foot, a little copper roof
                rings = [[(x, lo, z) for x, z in grow(a)], [(x * (1 if k == 0 else 0.45), hi, min(0, z * 0.12)) for k, (x, z) in ((1, p) for p in grow(b))]]
                m.loft("Trim" if hi < lo else "Frame", rings)
    m.belt((w, d), 12.5, 0.4, 0.7)
    m.quoins(w, d, 13.3, h - 2.4)
    m.quoins(w, d, 1.5, 12.4)
    m.cornice((w, d), h)
    m.parapet((w, d), h)
    # over the front: a raised piece of the parapet
    with m.side("front", w, d):
        z0, z1 = -0.05, 0.95
        if tall:
            m.box("Body", (0, top, (z0 + z1) / 2), (9, 1.9, z1 - z0))
            m.soft("Trim", (0, top + 1.9, 0.45), (10.2, 0.5, 1.9), 0.12)
            m.soft("Trim", (0, top + 0.55, -0.12), (6.6, 0.95, 0.2), 0.06)
        else:
            curve = [(-6.0, top)] + [(-6.0 * math.cos(math.pi * i / 10), top + 0.2 + 2.6 * math.sin(math.pi * i / 10)) for i in range(11)] + [(6.0, top)]
            m.prism("Body", curve, z0, z1, "z")
            m.arch("Trim", 0, top + 0.2, 6.0, 2.6, 0.45, 0.4, 10)
            m.cyl("Trim", (0, top + 1.35, -0.2), (0, top + 1.35, 0.3), 0.85, seg=18)
        for s in (-1, 1):
            m.soft("Trim", (s * (w / 2 - 0.9), top + 0.36, 0.7), (2.2, 0.5, 2.2), 0.1)
            m.lathe("Trim", (s * (w / 2 - 0.9), top + 0.84, 0.7), [(0.55, 0), (0.3, 0.3), (0.72, 0.8), (0.7, 1.2), (0.35, 1.6), (0.02, 1.75)], 12)
    r = h + 0.3
    m.hut(-7, 14, r, (8, 6.6, 9))
    m.cooler(6, 12, r)
    m.chimney(-11, -6, r, 4.4)
    m.pipe(8, 2, r)
    m.pipe(-3, 3, r, 2.2)
    m.skylight(4, -10, r, 9, 6)
    return m


def shop():
    return shops("Shop", 24.0, rgb(206, 124, 94), rgb(222, 172, 62), 11, False)


def shop_tall():
    return shops("ShopTall", 34.0, rgb(152, 192, 172), rgb(62, 112, 172), 12, True)


# --- apartments ---------------------------------------------------------------------------------------------

def balcony(m, x, y, wide=7.0, out=3.0):
    """A stone balcony whose iron rail bellies out."""
    m.soft("Trim", (x, y - 0.7, -out / 2 - 0.02), (wide, 0.7, out), 0.14)
    for s in (-1, 1):
        m.prism("Trim", [(-out * 0.72, y - 0.7), (-0.0, y - 0.7), (-0.0, y - 2.5), (-0.5, y - 2.4), (-0.9, y - 1.5)], x + s * (wide / 2 - 1.1) - 0.3, x + s * (wide / 2 - 1.1) + 0.3, "x")
    hx, z = wide / 2 - 0.25, -out + 0.25
    m.box("Frame", (x, y + 3.2, z), (wide - 0.3, 0.22, 0.32))
    m.box("Frame", (x, y + 0.3, z), (wide - 0.5, 0.14, 0.14))
    for s in (-1, 1):
        m.box("Frame", (x + s * hx, y + 3.2, (z - 0.05) / 2 + 0.1), (0.32, 0.22, -z - 0.3))
        m.box("Frame", (x + s * hx, y, z), (0.3, 3.7, 0.3))
        for k in range(3):
            m.box("Frame", (x + s * hx, y, z * (0.2 + 0.25 * k)), (0.12, 3.2, 0.12))
    n = round((wide - 1) / 0.75)
    for i in range(1, n):
        u = x - hx + 2 * hx * i / n
        m.beam("Frame", (u, y, z), (u, y + 1.1, z - 0.32), 0.12)
        m.beam("Frame", (u, y + 1.1, z - 0.32), (u, y + 3.25, z), 0.12)


def midrise():
    w = d = 50.0
    h = 50.0
    m = city("Midrise", rgb(232, 220, 196), 13, rgb(222, 122, 52))
    core(m, w, d, h)
    base(m, w, d, 41.4)
    rows = [15.0, 27.0, 39.0]
    for name in finekit.SIDES:
        with m.side(name, w, d):
            for f, y in enumerate(rows):
                if name == "front":
                    # French windows onto balconies in the middle, pairs of sashes either side
                    for u in (-8.2, 0.0, 8.2):
                        m.window(u, y - 0.6, 4.6, 7.4, rise=2.3 if f == 2 else 0, cross=(0.72,), head="hood" if f == 2 else "key", sill=False)
                        balcony(m, u, y - 0.6)
                    for u in (-18.6, 18.6):
                        for e in (-2.35, 2.35):
                            m.window(u + e, y, 3.5, 6.4, head=None, sill=False, bars=0)
                        m.box("Trim", (u, y - 0.45, -0.26), (9.2, 0.45, 0.52))
                        m.box("Trim", (u, y + 6.4, -0.185), (9.0, 0.9, 0.37))
                        m.box("Trim", (u, y + 7.3, -0.25), (9.6, 0.3, 0.9))
                        m.box("Trim", (u, y, -0.05), (0.7, 6.4, 0.3))
                        if f != 1:
                            m.flowers(u, y - 0.1, 8.0)
                else:
                    for i, u in enumerate(spread(w, 8.6)):
                        m.window(u, y, 4.6, 6.2, rise=0, head="key" if f == 2 else "flat")
            if name == "front":
                m.shopfront(0, 38.0)
                for s in (-1, 1):  # tall flat piers up the front
                    for u in (13.1, 24.1):
                        m.box("Body", (s * u, 13.2, -0.25), (1.5, 34.6, 0.7))
                        m.box("Trim", (s * u, 13.1, -0.32), (1.9, 1.0, 0.9))
                        m.box("Trim", (s * u, 46.6, -0.32), (1.9, 1.1, 0.9))
            elif name == "back":
                back_door(m, 12)
                fire_escape(m, 0, 3, 14.6)
                m.drain(-23.4, 47)
            else:
                m.drain(22.2, 47)
                panels(m, w, 4)
            m.facade("Body", w, 0, h + 1.6)
    m.belt((w, d), 12.5, 0.4, 0.7)
    m.belt((w, d), 24.1, 0.3, 0.6)
    m.belt((w, d), 36.1, 0.3, 0.6)
    m.quoins(w, d, 1.5, 12.4)
    m.cornice((w, d), h, 1.5, 2.2, 3.0)
    m.parapet((w, d), h)
    r = h + 0.3
    m.hut(-14, 10, r, (9, 7.4, 10), 90)
    m.cooler(8, 16, r, (7, 3.4, 5))
    m.cooler(17, 16, r, (7, 3.4, 5))
    m.pipe(12, 9, r)
    m.pipe(-4, 18, r, 2.4)
    m.chimney(20, 2, r, 5)
    # a roof garden: boards, a pergola, planters and a table
    m.mat("Wood", rgb(176, 128, 86), "Wood")
    for i in range(9):
        m.box("Wood", (0, r, -19.6 + i * 1.5), (20, 0.25, 1.4))
    for sx in (-1, 1):
        for z in (-19, -9):
            m.box("Wood", (sx * 6, r + 0.25, z), (0.6, 8, 0.6))
        m.box("Wood", (sx * 6, r + 8.25, -14), (0.6, 0.7, 13))
    for i in range(7):
        m.box("Wood", (0, r + 8.95, -19.4 + i * 1.8), (15, 0.5, 0.4))
    for sx in (-1, 1):
        m.planter(sx * 9, r + 0.25, -14, 1.8, 11)
    m.cyl("Trim", (0, r + 2.6, -14), (0, r + 2.9, -14), 2.0, seg=20)
    m.cyl("Frame", (0, r + 0.25, -14), (0, r + 2.6, -14), 0.2, seg=8)
    return m


# --- the brick block ---------------------------------------------------------------------------------------

def brick_block():
    w = d = 104.0
    h = 36.0
    m = city("BrickBlock", rgb(178, 100, 72), 17, rgb(82, 142, 92))
    m.mat("WaterTower", rgb(158, 114, 78), "Wood")
    m.mat("RollDoor", rgb(150, 154, 160), "Metal")
    core(m, w, d, h)
    for name in ("back", "left", "right"):
        with m.side(name, w, d):
            m.box("Plinth", (0, 0, 0), (w + (0.6 if name == "back" else -0.1), 1.4, 0.6))
    n = 8
    step = (w - 4.0) / n
    for name in finekit.SIDES:
        with m.side(name, w, d):
            for i in range(n):
                u = -w / 2 + 2.0 + (i + 0.5) * step
                for f, y in enumerate((3.0, 15.0, 26.0)):
                    if f == 0 and name == "front":
                        continue
                    if name == "back" and f == 0 and i in (2, 5):  # loading doors
                        m.opening(u, 0, 10.0, 9.6)
                        m.box("RollDoor", (u, 0, DEEP - 0.2), (10, 9.6, 0.3))
                        for k in range(9):
                            m.box("RollDoor", (u, 0.5 + k * 1.0, DEEP - 0.4), (10, 0.2, 0.2))
                        m.box("Trim", (u, 9.6, -0.25), (11.2, 0.8, 0.5))
                        for s in (-1, 1):
                            m.box("Frame", (u + s * 5.7, 0, -0.75), (0.7, 3.4, 0.7))
                        continue
                    m.window(u, y, 8.0, 6.6, rise=1.5 if f == 2 else 0, bars=3, cross=(0.36, 0.7), sash="Frame", head="hood" if f == 2 else "flat", blinds=0.1)
            for i in range(n + 1):  # brick piers between the bays, up to a corbeled top
                u = -w / 2 + 2.0 + i * step
                u = max(-w / 2 + 1.0, min(w / 2 - 1.0, u))
                y0 = 0 if name != "front" or i in (0, n) or i == n // 2 else 12.6
                m.box("Body", (u, y0, -0.3), (2.0, 33.6 - y0, 0.8))
                m.box("Trim", (u, y0, -0.36), (2.4, 1.6 if y0 == 0 else 0.7, 1.0))
            if name == "front":
                for u in (-26, 26):
                    m.shopfront(u, 36.0, 10.0, band="Frame")
            m.facade("Body", w, 0, h + 2.2)
    m.belt((w, d), 12.4, 0.75, 0.6)
    m.belt((w, d), 24.2, 0.45, 0.5)
    m.sweep("Body", (w, d), [(-0.3, 33.6), (0.75, 33.6), (0.75, 34.4), (-0.3, 34.4)])
    m.cornice((w, d), h + 0.4, 1.5, 2.0, 3.2)
    m.parapet((w, d), h, 2.2)
    r = h + 0.3
    m.tank(-26, 26, r, 6.5, 9, 9.5)
    # north lights: four saw-tooth skylights in a row
    for i in range(4):
        z = -30 + i * 11
        x0, x1 = 8, 42
        m.prism("Body", [(z - 4.5, r), (z - 4.5, r + 5), (z + 4.5, r)], x0, x1, "x")
        m.sheet("Roof", [(x0 - 0.3, r + 5.12, z - 4.6), (x1 + 0.3, r + 5.12, z - 4.6), (x1 + 0.3, r + 0.1, z + 4.75), (x0 - 0.3, r + 0.1, z + 4.75)], (0, 1, 0.5))
        for k in range(6):
            a = x0 + 0.5 + k * (x1 - x0 - 1) / 6
            b = a + (x1 - x0 - 1) / 6
            m.sheet(m.lit.choice(LIT), [(a + 0.2, r + 0.9, z - 4.6), (b - 0.2, r + 0.9, z - 4.6), (b - 0.2, r + 4.4, z - 4.6), (a + 0.2, r + 4.4, z - 4.6)], (0, 0, -1))
            m.box("Frame", (a, r + 0.4, z - 4.6), (0.35, 4.6, 0.3))
        m.box("Frame", ((x0 + x1) / 2, r + 4.4, z - 4.65), (x1 - x0 + 0.4, 0.8, 0.5))
        m.box("Frame", ((x0 + x1) / 2, r, z - 4.65), (x1 - x0 + 0.4, 0.9, 0.5))
    m.hut(-34, -18, r, (12, 8, 12), 180)
    for x, z in ((-14, -30), (-24, -34), (-14, -8)):
        m.cooler(x, z, r, (8, 3.6, 5.4))
    m.duct((-14, -26), (-14, -12), r)
    m.chimney(-46, 0, r, 9, w=4.4, d=3.2)
    m.pipe(-40, 14, r)
    m.pipe(-8, 40, r)
    m.pipe(2, 14, r, 2.4)
    return m


# --- offices ---------------------------------------------------------------------------------------------------

def glass_floors(m, w, d, y0, floors, r, bay, cx=0.0, cz=0.0, fin=0.95, high=0.0, skip=()):
    """Office floors: a rounded band of wall at each, glass set back between them, and fins."""
    inset = 0.9
    gw, gd, gr = w - 2 * inset, d - 2 * inset, max(0.3, r - inset)
    sx, sz = w - 2 * r, d - 2 * r
    for f in range(floors):
        y = y0 + f * STORY
        m.sweep("Body", (w, d, r, 5), [(-1.6, y), (0.0, y), (0.25, y + 0.25), (0.25, y + 2.2), (0.0, y + 2.45), (-1.6, y + 2.45)], cx, cz)
        lo, hi = y + 2.45, y + STORY
        ring = rounded(gw, gd, gr, 5, cx, cz)
        for i, a in enumerate(ring):
            b = ring[(i + 1) % len(ring)]
            if math.hypot(b[0] - a[0], b[1] - a[1]) < 6 and r > 0 and (i + 1) % 6:
                mid = ((a[0] + b[0]) / 2 - cx, 0, (a[1] + b[1]) / 2 - cz)
                m.sheet("Windows", [(a[0], lo, a[1]), (b[0], lo, b[1]), (b[0], hi, b[1]), (a[0], hi, a[1])], mid)
        for name in finekit.SIDES:
            long = sx if name in ("front", "back") else sz
            n = max(1, round(long / bay))
            with m.side(name, gw, gd, cx, cz):
                for i in range(n):
                    a, b = -long / 2 + i * long / n, -long / 2 + (i + 1) * long / n
                    m.pane([(a, lo), (a, hi), (b, hi), (b, lo)], 0, 0.62)
                    if m.lit.random() < 0.22:
                        v = hi - (hi - lo) * m.lit.choice((0.25, 0.45))
                        m.sheet("Blinds", [(a + 0.3, v, -0.06), (a + 0.3, hi, -0.06), (b - 0.3, hi, -0.06), (b - 0.3, v, -0.06)], (0, 0, -1))
    top = y0 + floors * STORY
    for name in finekit.SIDES:
        long = sx if name in ("front", "back") else sz
        n = max(1, round(long / bay))
        with m.side(name, w, d, cx, cz):
            for i in range(n + 1):
                u = -long / 2 + i * long / n
                big = i % 2 == 0
                m.box("Mullions", (u, y0 + 0.1, inset / 2 - (fin if big else 0.45) / 2), (0.36, top - y0 + (high if big else 0) - 0.1, inset + (fin if big else 0.45)))
    m.block("Body", (gw - 0.4, gd - 0.4, gr, 5), y0, top, cx, cz)
    return top


def crown_edge(m, w, d, r, y, cx=0.0, cz=0.0, high=2.0):
    """The rim of a flat roof."""
    m.sweep("Body", (w, d, r, 5), [(-1.2, y), (0.0, y), (0.25, y + 0.25), (0.25, y + high), (-1.2, y + high)], cx, cz)
    m.sweep("Mullions", (w, d, r, 5), [(0.45, y + high), (0.45, y + high + 0.3), (-1.4, y + high + 0.3), (-1.4, y + high)], cx, cz)
    m.add("Roof", [(x, y + 0.5, z) for x, z in rounded(w - 2, d - 2, max(0.3, r - 1), 5, cx, cz)][::-1], [tuple(range(24))], closed=False)


def lobby(m, w, d, r, high=11.6):
    """A tall glass ground floor set back behind round columns, under a canopy with lamps in it."""
    gw, gd = w - 5, d - 5
    n = 7
    m.block("Plinth", (w - 1.5, d - 1.5, r, 5), 0, 0.6)
    ring = rounded(gw, gd, r, 5)
    for i, a in enumerate(ring):
        b = ring[(i + 1) % len(ring)]
        if (i + 1) % 6:
            m.sheet("WindowsShop", [(a[0], 0.6, a[1]), (b[0], 0.6, b[1]), (b[0], high, b[1]), (a[0], high, a[1])], ((a[0] + b[0]) / 2, 0, (a[1] + b[1]) / 2))
    for name in finekit.SIDES:
        long = gw - 2 * r
        with m.side(name, gw, gd):
            m.sheet("WindowsShop", [(-long / 2, 0.6, 0), (-long / 2, high, 0), (long / 2, high, 0), (long / 2, 0.6, 0)], (0, 0, -1))
            for i in range(n + 1):
                u = -long / 2 + i * long / n
                if name == "front" and abs(u) < 5:
                    continue
                m.box("Mullions", (u, 0.6, -0.02), (0.36, high - 0.6, 0.5))
            m.box("Mullions", (0, 8.6, -0.05), (long, 0.4, 0.6))
            m.box("Mullions", (0, 0.6, -0.05), (long, 0.5, 0.6))
        with m.side(name, w - 2.6, d - 2.6):
            for s in (-1, 0, 1):
                if name == "front" and s == 0:
                    continue
                u = s * (w / 2 - r - 1.5)
                m.lathe("Mullions", (u, 0.6, 0), [(1.15, 0), (1.15, 0.5), (0.85, 0.75), (0.85, high - 1.4), (1.25, high - 0.6)], 14)
    with m.side("front", gw, gd):
        # a revolving door between two plain ones
        m.cyl("Door", (0, 0.6, -0.6), (0, 8.2, -0.6), 2.7, seg=20)
        m.lathe("Mullions", (0, 8.2, -0.6), [(3.0, 0), (3.0, 0.75), (2.6, 0.95)], 20)
        m.lathe("Mullions", (0, 0.6, -0.6), [(2.95, 0), (2.95, 0.25), (2.75, 0.25)], 20)
        for k in range(6):
            a = math.pi * k / 5
            m.box("Mullions", (2.72 * math.cos(a), 0.6, -0.6 - 2.72 * math.sin(a)), (0.2, 7.6, 0.2), turn_y(math.degrees(a)))
        for s in (-1, 1):
            m.sheet("Door", [(s * 3.3, 0.7, -0.42), (s * 3.3, 8.2, -0.42), (s * 6.4, 8.2, -0.42), (s * 6.4, 0.7, -0.42)], (0, 0, -1))
            for u in (3.25, 6.45):
                m.box("Mullions", (s * u, 0.6, -0.3), (0.35, 7.9, 0.6))
        # the canopy
        m.block("Mullions", (17, 11, 2, 4), 9.2, 10.2, 0, -4.3)
        m.block("Lamp", (14.6, 8.4, 1.4, 4), 9.1, 9.25, 0, -4.4)
        for s in (-1, 1):
            m.beam("Mullions", (s * 6.5, 10.1, -8), (s * 6.5, 13.0, -0.6), 0.22)
            m.planter(s * 11.5, 0.6, -1.9, 5.5, 1.8, 1.3, "Trim")


def offices(name, floors, wall, seed, crown):
    w = d = 48.0
    r = 5.0
    m = city(name, wall, seed, None, CURTAIN)
    m.mat("Mullions", SILVER, "Metal")
    m.mat("Lamp", LAMP, "Headlight")
    lobby(m, w, d, r)
    m.sweep("Body", (w, d, r, 5), [(-3.5, 11.6), (0.0, 11.6), (0.25, 11.85), (0.25, 13.4), (-3.5, 13.4)])
    m.block("Body", (w - 6, d - 6, r - 2, 5), 11.7, 13.5)
    top = glass_floors(m, w, d, 13.4, floors, r, 6.4, high=1.2)
    # a slim tower of wall up one side of the front, with a slot of windows in it
    with m.side("front", w, d):
        x, wide, t = 14.4, 7.0, top + 5.0
        with m.at(move(x, 0, -0.9)):
            for f in range(floors):
                y = 13.4 + f * STORY
                m.window(0, y + 2.8, 2.6, 8.2, deep=0.7, sash="Mullions", bars=0, cross=(0.5,), sill=False, head=None, chance=0.75)
            m.facade("Body", wide, 11.6, t, deep=0.7)
            for s in (-1, 1):
                m.sheet("Body", [(s * wide / 2, 11.6, 0), (s * wide / 2, t, 0), (s * wide / 2, t, 3.4), (s * wide / 2, 11.6, 3.4)], (s, 0, 0))
                m.box("Mullions", (s * (wide / 2 - 0.05), 11.6, 0.1), (0.3, t - 11.5, 0.5))
            m.sheet("Body", [(-wide / 2, 11.6, 0), (wide / 2, 11.6, 0), (wide / 2, 11.6, 3.4), (-wide / 2, 11.6, 3.4)], (0, -1, 0))
            m.sheet("Body", [(-wide / 2, top, 3.4), (wide / 2, top, 3.4), (wide / 2, t, 3.4), (-wide / 2, t, 3.4)], (0, 0, 1))
            m.box("Mullions", (0, t, 1.7), (wide + 0.5, 0.45, 3.9))
    crown_edge(m, w, d, r, top)
    r0 = top + 0.5
    if crown:
        cw = 34.0
        t = glass_floors(m, cw, cw, r0, 1, 4.0, 4.4, high=0.6)
        m.sweep("Lamp", (cw, cw, 4.0, 5), [(-1.2, t), (0.35, t), (0.35, t + 0.5), (-1.2, t + 0.5)])
        crown_edge(m, cw, cw, 4.0, t + 0.5)
        for s in (-1, 1):
            m.planter(s * 20.4, r0, 0, 2.2, 26, 1.4)
            m.planter(0, r0, s * 20.4, 26 if s > 0 else 14, 2.2, 1.4)
        q = t + 1.0
        m.sweep("Mullions", (16, 14, 2, 3), [(-0.3, q), (0, q), (0, q + 4.5), (-0.3, q + 4.5)], 4, 3)
        m.cooler(1, 3, q, (6, 3.0, 5))
        m.cooler(8, 3, q, (6, 3.0, 5), yaw=180)
        x, z = -5, 5
        m.lathe("Mullions", (x, q, z), [(1.6, 0), (1.6, 0.8), (0.9, 1.4), (0.75, 9.5), (0.95, 9.7), (0.95, 10.1), (0.5, 10.3), (0.35, 17), (0.5, 17.2), (0.5, 17.5), (0.16, 17.8), (0.1, 149.2 - 0.6 - q)], 12)
        m.cyl("Lamp", (x, 148.6, z), (x, 149.25, z), 0.4, seg=10)
    else:
        # behind a louvered screen: the coolers; and a terrace of green in front of it
        for k in range(5):
            m.sweep("Mullions", (26, 18, 2, 3), [(-0.35, r0 + 0.6 + k), (0, r0 + 0.35 + k), (0, r0 + 0.85 + k), (-0.35, r0 + 1.1 + k)], 0, 9)
        for sx in (-1, 0, 1):
            for z in (0.4, 17.6):
                m.box("Frame", (sx * 10.6, r0, z), (0.4, 4.9, 0.4))
        m.cooler(-6.5, 9, r0, (9, 3.6, 7))
        m.cooler(5.5, 9, r0, (9, 3.6, 7))
        m.planter(-6, r0, -12, 22, 3.0, 1.4)
        m.planter(-6, r0, -5, 22, 2.2, 1.4)
        m.pipe(17, -8, r0)
    return m


def office():
    return offices("Office", 5, rgb(116, 136, 166), 14, False)


def office_tall():
    return offices("OfficeTall", 8, rgb(222, 192, 142), 15, True)


# --- the tower ---------------------------------------------------------------------------------------------------

def tree(m, x, y, z, k=1.0):
    m.lathe("Trunk", (x, y, z), [(0.5 * k, 0), (0.32 * k, 1.0 * k), (0.26 * k, 4.4 * k)], 8)
    for dx, dy, dz, r in ((0, 5.6, 0, 2.3), (1.3, 4.9, 0.6, 1.6), (-1.2, 5.0, -0.8, 1.6), (0.2, 7.0, -0.2, 1.5)):
        m.puff("Leaves", (x + dx * k, y + dy * k, z + dz * k), r * k, 0.9, 2)


def tower():
    w = d = 100.0
    ph, r = 26.0, 6.0
    m = city("Tower", rgb(168, 168, 176), 16, None, CURTAIN)
    m.mat("Mullions", SILVER, "Metal")
    m.mat("Lamp", LAMP, "Headlight")
    m.mat("Trunk", kit.TRUNK, "Wood")
    # the podium: a giant order of piers with arched windows two stories high between them
    m.box("Body", (0, 0, 0), (w - 2 * DEEP, ph, d - 2 * DEEP))
    m.foot("Plinth", w, d, 1.6, 0.3, {"front": [(-15, 15)]})
    step = 11.0
    for name in finekit.SIDES:
        with m.side(name, w, d):
            for i in range(9):
                u = (i - 4) * step
                if name == "front" and abs(i - 4) < 2:
                    continue
                m.window(u, 2.6, 6.8, 18.4, rise=3.4, bars=2, cross=(0.3, 0.42, 0.78), sash="Mullions", head="hood", sill=True, blinds=0, chance=0.7)
            for i in range(10):
                u = (i - 4.5) * step
                if name == "front" and abs(u) < 12:
                    continue
                u = max(-w / 2 + 1.3, min(w / 2 - 1.3, u))
                m.box("Body", (u, 1.6, -0.35), (2.4, 20.6, 0.9))
                m.soft("Trim", (u, 1.5, -0.4), (2.9, 1.6, 1.2), 0.14)
                m.soft("Trim", (u, 21.2, -0.4), (2.9, 1.3, 1.2), 0.14)
            if name == "front":
                # the way in: a tall glass wall in a stone frame, under a canopy
                m.opening(0, 0, 30, 20.6)
                g = DEEP - 0.1
                m.sheet("WindowsShop", [(-15, 0.6, g), (-15, 20.6, g), (15, 20.6, g), (15, 0.6, g)], (0, 0, -1))
                for i in range(9):
                    if i != 4:
                        m.box("Mullions", (-14.8 + i * 3.7, 0.3, 0.3), (0.4, 20.3, 0.9))
                m.box("Mullions", (0, 9.4, 0.2), (30, 0.5, 1.1))
                m.box("Mullions", (0, 14.8, 0.3), (30, 0.35, 0.9))
                m.box("Mullions", (0, 0, 0.3), (30, 0.6, 0.9))
                for s in (-1, 1):
                    m.soft("Trim", (s * 16.2, 0, -0.6), (2.6, 21.2, 2.4), 0.2)
                    m.sheet("Door", [(s * 0.2, 0.7, g - 0.95), (s * 0.2, 9.0, g - 0.95), (s * 3.5, 9.0, g - 0.95), (s * 3.5, 0.7, g - 0.95)], (0, 0, -1))
                    m.box("Mullions", (s * 0.2, 0.6, -0.3), (0.3, 8.6, 0.3))
                    m.cyl("Mullions", (s * 0.75, 3.2, -0.55), (s * 0.75, 6.2, -0.55), 0.12, seg=8)
                m.soft("Trim", (0, 21.2, -0.6), (35.4, 2.2, 2.4), 0.2)
                m.block("Mullions", (40, 8.6, 2.4, 4), 11.6, 12.7, 0, -3.9)
                m.block("Lamp", (37, 6.2, 1.6, 4), 11.5, 11.65, 0, -4.1)
                for s in (-1, 1):
                    m.beam("Mullions", (s * 12, 12.6, -7), (s * 12, 18, -0.4), 0.3)
                    m.planter(s * 25, 0, -2.6, 12, 2.6, 1.6, "Trim")
            m.facade("Body", w, 0, ph + 1.6)
    m.cornice((w, d), ph, 1.6, 2.4, 3.4)
    m.parapet((w, d), ph)
    # its roof: a garden round the shaft's foot
    g = ph + 0.3
    for s in (-1, 1):
        for i in range(6):
            t = -35 + i * 14
            tree(m, t, g + 1.0, s * 42.4, 1.0 + 0.15 * m.rng.random())
            m.soft("Trim", (t, g, s * 42.4), (4.4, 1.1, 4.4), 0.14)
            if abs(t) < 34:
                tree(m, s * 42.4, g + 1.0, t, 1.0 + 0.15 * m.rng.random())
                m.soft("Trim", (s * 42.4, g, t), (4.4, 1.1, 4.4), 0.14)
        m.planter(s * 38.2, g, 0, 1.8, 50, 1.2, step=2.6)
    # the shaft: five floors, a sky lobby open behind columns, and five more less one
    sw, sr = 70.0, 9.0
    y = ph + 2.0
    m.block("Body", (sw - 3, sw - 3, sr - 1.5, 5), ph + 0.1, y + 0.1)
    y1 = glass_floors(m, sw, sw, y, 5, sr, 5.8, fin=1.3)
    m.sweep("Body", (sw, sw, sr, 5), [(-1.6, y1), (0.4, y1), (0.7, y1 + 0.3), (0.7, y1 + 2.0), (0.4, y1 + 2.3), (-1.6, y1 + 2.3)])
    m.block("Body", (sw - 12, sw - 12, sr - 4, 5), y1, y1 + STORY)
    m.add("Roof", [(x, y1 + 2.31, z) for x, z in rounded(sw - 3.2, sw - 3.2, sr - 1.6, 5)][::-1], [tuple(range(24))], closed=False)
    for name in finekit.SIDES:
        with m.side(name, sw - 12, sw - 12):
            for i in range(8):
                u = -22 + i * 5.5
                m.pane([(u + 0.2, y1 + 2.6), (u + 0.2, y1 + 11), (u + 5.3, y1 + 11), (u + 5.3, y1 + 2.6)], -0.08, 0.8)
        with m.side(name, sw - 1.6, sw - 1.6):
            for i in range(6):
                m.lathe("Mullions", (-26 + i * 10.4, y1 + 2.3, 0), [(1.0, 0), (1.0, 0.5), (0.75, 0.8), (0.75, 8.6), (1.2, 9.7)], 12)
        with m.side(name, sw - 5, sw - 5):
            for i in range(5):
                m.bush(-20.8 + i * 10.4, y1 + 2.3, 0.6, 1.3)
    y2 = y1 + STORY
    y3 = glass_floors(m, sw, sw, y2, 4, sr, 5.8, fin=1.3, high=2.6)
    crown_edge(m, sw, sw, sr, y3, high=1.8)
    # the crown: narrower, lit along its top, then a spire
    cw = 50.0
    t = y3 + 0.5
    for x, z in ((-28.6, -28.6), (28.6, 28.6), (-28.6, 28.6)):
        m.cooler(x, z, t, (5, 2.8, 4), 1)
    y4 = glass_floors(m, cw, cw, t, 2, 7.0, 4.5, fin=1.1, high=4.5)
    m.sweep("Lamp", (cw, cw, 7.0, 5), [(-1.0, y4), (0.3, y4), (0.3, y4 + 0.6), (-1.0, y4 + 0.6)])
    crown_edge(m, cw, cw, 7.0, y4 + 0.6)
    s0 = y4 + 1.1
    m.block("Body", (24, 24, 5, 5), s0, s0 + 5)
    m.sweep("Mullions", (24, 24, 5, 5), [(-0.5, s0 + 5), (0.4, s0 + 5), (0.4, s0 + 5.6), (-0.5, s0 + 5.6)])
    m.block("Roof", (23, 23, 4.5, 5), s0 + 5, s0 + 5.3)
    m.block("Mullions", (12, 12, 3, 4), s0 + 5.3, s0 + 10)
    tip = 212.0 - (s0 + 10)
    m.lathe("Mullions", (0, s0 + 10, 0), [(5.0, 0), (4.2, 0.8), (2.0, 2.4), (1.5, 4), (1.2, tip * 0.45), (1.7, tip * 0.46), (1.7, tip * 0.48), (0.9, tip * 0.5), (0.55, tip * 0.78), (0.85, tip * 0.79), (0.85, tip * 0.81), (0.3, tip * 0.83), (0.12, tip)], 14)
    m.cyl("Lamp", (0, 212, 0), (0, 213, 0), 0.45, seg=10)
    return m


VIEWS = {
    "Shop": [("a", (-42, 26, -66), (0, 13, -14), 38), ("b", (46, 48, 62), (0, 12, 0), 38), ("c", (-10, 6, -58), (0, 11, -28), 30)],
    "ShopTall": [("a", (-44, 30, -72), (0, 18, -14), 38), ("b", (-10, 12, -58), (0, 17, -28), 28)],
    "Midrise": [("a", (-60, 44, -78), (0, 25, 0), 34), ("b", (60, 80, 60), (0, 30, 0), 36), ("c", (12, 18, -62), (0, 24, -25), 30)],
    "BrickBlock": [("a", (-95, 60, -120), (0, 16, 0), 34), ("b", (70, 20, 110), (0, 18, 30), 34), ("c", (0, 9, -92), (-18, 14, -52), 30)],
    "Office": [("a", (-62, 40, -90), (0, 38, 0), 30), ("b", (-14, 7, -58), (0, 10, -24), 28), ("c", (50, 120, -50), (0, 70, 0), 40)],
    "OfficeTall": [("a", (-90, 60, -140), (0, 72, 0), 32), ("c", (50, 165, -60), (0, 122, 0), 36)],
    "Tower": [("a", (-150, 90, -230), (0, 104, 0), 34), ("b", (-40, 12, -120), (0, 24, -50), 28), ("c", (110, 70, -120), (0, 60, 0), 34)],
}

if __name__ == "__main__":
    finekit.build([shop, shop_tall, midrise, brick_block, office, office_tall, tower], "CityBlocks", VIEWS)
