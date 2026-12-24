"""Landmarks and working buildings, remade: the police station, Pinehaven Motors, the back-lot garage, the
hangar, both warehouses, the billboard, the old sawmill, the fountain and the parked trailer. Drop-in for
the first ones (buildings.py, fountain.py, docks.py): same names, sizes, fronts, and part names, with the
doors, signs, turntables, lift and water where the map and the game expect them.

    blender --background --python art/blender/cityworks.py                       (writes CityWorks.fbx)
    blender --background --python art/blender/cityworks.py -- preview <folder> [only showroom,hangar]
"""

import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import finekit  # noqa: E402
import kit  # noqa: E402
from cityblocks import back_door, core  # noqa: E402
from finekit import DEEP, LAMP, LEAF, LIT, PLINTH, Fine, mix, rgb, rounded, spread  # noqa: E402
from kit import move, turn_x, turn_y, turn_z  # noqa: E402,F401

YELLOW, RED, INK = rgb(244, 186, 52), rgb(204, 74, 62), rgb(40, 38, 42)


# --- the police station ---------------------------------------------------------------------------------------

def police_station():
    w, d, h = 100.0, 62.0, 30.0
    navy = rgb(36, 56, 108)
    m = Fine("PoliceStation", rgb(240, 242, 246), 7)
    m.mat("Stripe", navy, "Accent")
    m.mat("Sign", navy, "Accent")
    m.mat("Plinth", rgb(150, 152, 158), "Concrete")
    m.mat("Leaves", LEAF, "Accent", angle=180)
    m.mat("RollDoor", rgb(150, 158, 170), "Metal")
    core(m, w, d, h)
    m.foot("Plinth", w, d, 1.8, 0.4, {"front": [(-14.5, 14.5)], "back": [(-7.2, -2.0), (14.3, 49.7)]})
    for name in finekit.SIDES:
        long = w if name in ("front", "back") else d
        with m.side(name, w, d):
            us = spread(long, 9.2, 4.0)
            for u in us:
                if name == "front" and abs(u) < 14:
                    continue
                garage = name == "back" and u > 14
                if not garage and not (name == "back" and -9 < u < 0):
                    m.window(u, 3.6, 5.4, 6.8, head="flat")
                m.window(u, 15.0, 5.4, 6.0, head=None, bars=1, cross=(0.6,))
                m.box("Stripe", (u, 13.0, -0.02), (5.4, 1.5, 0.2))
            for i in range(len(us) + 1):  # slim piers between the bays
                u = us[0] + (i - 0.5) * (us[1] - us[0])
                if name == "front" and abs(u) < 14:
                    continue
                u = max(-long / 2 + 0.9, min(long / 2 - 0.9, u))
                m.box("Body", (u, 1.8, -0.25), (1.6, 20.0, 0.7))
            if name == "back":  # a garage for the patrol cars
                for u in (20, 32, 44):
                    m.opening(u, 0, 10, 10)
                    m.box("RollDoor", (u, 0, DEEP - 0.25), (10, 10, 0.3))
                    for k in range(8):
                        m.box("RollDoor", (u, 0.7 + k * 1.2, DEEP - 0.42), (10, 0.22, 0.2))
                    m.box("Trim", (u, 10, -0.36), (11.2, 0.9, 0.72))
                    for s in (-1, 1):
                        m.box("Stripe", (u + s * 5.3, 0, -0.2), (0.6, 10, 0.4))
                back_door(m, -4.6)
            if name == "front":
                # the entrance hall: glass two stories high behind four square columns
                m.opening(0, 1.2, 24, 20.4)
                g = DEEP - 0.1
                for a in range(6):
                    x0, x1 = -12 + a * 4, -8 + a * 4
                    m.pane([(x0, 11.2), (x0, 21.6), (x1, 21.6), (x1, 11.2)], g, 0.9)
                    if a not in (2, 3):
                        m.pane([(x0, 1.2), (x0, 11.2), (x1, 11.2), (x1, 1.2)], g, 0, None)
                for i in range(7):
                    m.box("Frame", (-12 + i * 4, 1.2, 0.42), (0.4, 20.4, 0.6))
                for y in (1.2, 10.8, 16.4, 21.2):
                    m.box("Frame", (0, y, 0.3), (24, 0.45, 0.8))
                m.sheet("Windows", [(-4, 1.2, g), (-4, 11, g), (4, 11, g), (4, 1.2, g)], (0, 0, -1))
                for s in (-1, 1):
                    m.box("Stripe", (s * 0.95, 1.5, 0.15), (0.24, 7.4, 0.3))
                    m.cyl("Trim", (s * 0.95, 3.6, -0.15), (s * 0.95, 6.4, -0.15), 0.14, seg=8)
                m.box("Frame", (0, 9.2, 0.2), (8, 0.4, 0.8))
                m.soft("Trim", (0, 11.0, -4.0), (30, 1.3, 9.0), 0.2)
                m.box("Stripe", (0, 11.3, -8.56), (28.6, 0.7, 0.14))
                for u in (-13, -5.5, 5.5, 13):
                    m.soft("Trim", (u, 1.2, -7.2), (1.7, 9.8, 1.7), 0.16)
                    m.soft("Plinth", (u, 0.0, -7.2), (2.3, 1.9, 2.3), 0.12)
                for i in range(3):
                    m.box("Plinth", (0, i * 0.4, -4.2 + i * 0.7), (30 - i * 1.6, 0.4, 10.4 - i * 1.4))
                for s in (-1, 1):  # blue station lanterns, and planters by the walls
                    m.lathe("Stripe", (s * 10.2, 5.8, -8.8), [(0.3, 0), (0.7, 0.3), (0.7, 1.5), (0.25, 2.1)], 12)
                    m.beam("Frame", (s * 10.2, 7.6, -8.8), (s * 10.2, 11.1, -8.8), 0.14)
                    m.planter(s * 31, 0, -2.6, 24, 2.4, 1.6, "Trim", 2.2)
            m.facade("Body", long, 0, h + 1.6)
    m.sweep("Stripe", (w, d), [(-0.5, 22.7), (0.35, 22.7), (0.35, 25.0), (-0.5, 25.0)])
    m.belt((w, d), 25.0, 0.55, 0.5)
    m.belt((w, d), 22.2, 0.55, 0.5)
    m.cornice((w, d), h, 1.0, 1.8, 0)
    m.parapet((w, d), h)
    # the sign over the door, on the parapet
    m.box("Sign", (0, 31.3, -31.3), (30, 5, 0.6))
    m.sweep("Trim", (30, 1.0), [(0.0, 31.3), (0.45, 31.3), (0.45, 30.9), (0.0, 30.9)], 0, -31.1)
    m.box("Trim", (0, 36.3, -31.1), (31, 0.4, 1.3))
    for s in (-1, 1):
        m.box("Trim", (s * 15.25, 31.2, -31.1), (0.5, 5.2, 1.3))
        m.beam("Frame", (s * 11, 30.4, -26.8), (s * 11, 35.6, -30.8), 0.35)
        m.box("Frame", (s * 11, 30.3, -26.8), (1, 0.4, 1))
    # the roof: a helipad, a radio mast, coolers
    r = h + 0.3
    m.cyl("Trim", (-26, r, 6), (-26, r + 0.7, 6), 13, seg=36)
    m.lathe("Stripe", (-26, r + 0.7, 6), [(11.6, 0), (11.6, 0.08), (10.6, 0.08), (10.6, 0)], 36, closed=False)
    for x in (-29, -23):
        m.box("Stripe", (x, r + 0.7, 6), (1.3, 0.1, 9))
    m.box("Stripe", (-26, r + 0.7, 6), (4.7, 0.1, 1.3))
    for i in range(8):
        a = math.tau * i / 8
        m.cyl("Frame", (-26 + 12.4 * math.cos(a), r + 0.7, 6 + 12.4 * math.sin(a)), (-26 + 12.4 * math.cos(a), r + 1.1, 6 + 12.4 * math.sin(a)), 0.3, seg=8)
    m.hut(4, 14, r, (10, 7.6, 10))
    m.cooler(20, 10, r, (8, 3.6, 5.4))
    m.cooler(20, 18, r, (8, 3.6, 5.4))
    m.duct((26, 10), (36, 10), r)
    m.skylight(24, -10, r, 14, 7)
    x, z = 41, 20
    for i in range(3):
        a, b = math.tau * i / 3, math.tau * (i + 1) / 3
        p, q = (math.cos(a), math.sin(a)), (math.cos(b), math.sin(b))
        m.beam("Frame", (x + p[0] * 2, r, z + p[1] * 2), (x + p[0] * 0.3, r + 24, z + p[1] * 0.3), 0.28)
        for k in range(8):
            t0, t1 = k * 3.0, (k + 1) * 3.0
            c0, c1 = 2 - 1.7 * t0 / 24, 2 - 1.7 * t1 / 24
            m.beam("Frame", (x + p[0] * c0, r + t0, z + p[1] * c0), (x + q[0] * c1, r + t1, z + q[1] * c1), 0.13)
    m.cyl("Frame", (x, r + 23.8, z), (x, r + 29, z), 0.14, seg=8)
    for y, yaw in ((13, 30), (17.5, -60)):
        with m.at(move(x, r + y, z) @ turn_y(yaw) @ turn_x(-90)):
            m.lathe("RoofUnits", (0, 1.0, 0), [(0.3, 0), (1.0, 0.35), (1.5, 1.0), (1.4, 1.0), (0.9, 0.5), (0.02, 0.3)], 16)
    # the flagpole on the lawn
    m.lathe("Plinth", (38, 0, -41), [(1.5, 0), (1.5, 0.5), (0.9, 0.7), (0.9, 1.1)], 16)
    m.cyl("Frame", (38, 1, -41), (38, 29.6, -41), 0.32, 0.2, seg=10)
    m.puff("Trim", (38, 30, -41), 0.5, 1.0, 2)
    wave = [(37.7 - 0.7 * i, -41 + 0.35 * math.sin(i * 1.0)) for i in range(9)]
    m.loft("Stripe", [[(x, y, z - 0.06) for y in (25.4,)] + [(x, 29.0, z - 0.06), (x, 29.0, z + 0.06), (x, 25.4, z + 0.06)] for x, z in wave])
    return m


# --- Pinehaven Motors ---------------------------------------------------------------------------------------------

def showroom():
    w, d, h = 74.0, 32.0, 15.0
    red = rgb(188, 44, 48)
    m = Fine("Showroom", None, 42)
    glass = rgb(132, 170, 198)
    m.mat("Windows", glass, "Glass")
    m.mat("Steel", rgb(46, 50, 60), "Metal")
    m.mat("Fascia", red, "Accent")
    m.mat("Face", red, "Accent")
    m.mat("Floor", rgb(228, 231, 236), "Concrete")
    m.mat("Grout", rgb(200, 204, 212), "Concrete")
    m.mat("Turntable", rgb(188, 193, 202), "Metal")
    m.mat("Desk", rgb(246, 246, 248), "Accent")
    m.mat("Leaves", LEAF, "Accent", angle=180)
    m.mat("Pots", rgb(72, 76, 88), "Accent")
    m.mat("Wall", rgb(245, 245, 247), "Wall")
    m.mat("Lamp", LAMP, "Headlight")
    m.mat("RoofUnits", finekit.UNIT, "Metal")
    m.mat("Frame", finekit.IRON, "Frame")
    m.box("Floor", (0, 0, 0), (w + 1, 0.4, d + 1))
    for k in range(1, 12):
        m.box("Grout", (-w / 2 + k * w / 12, 0.4, 0), (0.12, 0.04, d - 0.4))
    for k in range(1, 5):
        m.sheet("Grout", [(-w / 2 + 0.2, 0.43, -d / 2 + k * d / 5 - 0.06), (w / 2 - 0.2, 0.43, -d / 2 + k * d / 5 - 0.06), (w / 2 - 0.2, 0.43, -d / 2 + k * d / 5 + 0.06), (-w / 2 + 0.2, 0.43, -d / 2 + k * d / 5 + 0.06)], (0, 1, 0))
    # the back wall, paneled outside, with a door to the lot (Roblox x -18)
    m.box("Wall", (0, 0.4, d / 2 - 0.6), (w, h - 2, 1.2))
    with m.side("back", w, d):
        for i in range(10):
            u = -w / 2 + (i + 0.5) * w / 10
            if abs(u - 18) > 4:
                m.soft("Wall", (u, 1.6, -0.12), (6.2, 10.4, 0.24), 0.08)
        m.box("Steel", (18, 0.2, -0.1), (6, 8.6, 0.5))
        m.box("Steel", (18, 9.4, -1.4), (8, 0.4, 3))
    m.box("Steel", (-18, 0.4, d / 2 - 1.3), (6, 8.4, 0.3))
    for s in (-1, 1):
        m.sheet("Windows", [(-18 + s * 0.2, 1.0, d / 2 - 1.5), (-18 + s * 2.6, 1.0, d / 2 - 1.5), (-18 + s * 2.6, 8.2, d / 2 - 1.5), (-18 + s * 0.2, 8.2, d / 2 - 1.5)], (0, 0, -1))
    # glass on three sides between slim steel posts
    for name in ("front", "left", "right"):
        long = w if name == "front" else d
        with m.side(name, w, d):
            n = 8 if name == "front" else 3
            m.sheet("Windows", [(-long / 2 + 0.3, 0.4, 0.3), (-long / 2 + 0.3, h - 1.6, 0.3), (long / 2 - 0.3, h - 1.6, 0.3), (long / 2 - 0.3, 0.4, 0.3)], (0, 0, -1))
            for k in range(n + 1):
                u = -long / 2 + k * long / n
                if name == "front" or 0 < k < n:
                    m.soft("Steel", (max(-long / 2 + 0.35, min(long / 2 - 0.35, u)), 0.4, 0.3), (0.7, h - 1.9, 0.8), 0.1)
            m.box("Steel", (0, 0.4, 0.33), (long - 0.4, 0.55, 0.56))
            m.box("Steel", (0, 9.6, 0.33), (long - 0.4, 0.32, 0.5))
    m.box("Steel", (0, 0.2, -d / 2 - 0.05), (5.2, 9.4, 0.5))  # the doors
    for s in (-1, 1):
        m.sheet("Windows", [(s * 0.2, 1.0, -d / 2 - 0.36), (s * 2.3, 1.0, -d / 2 - 0.36), (s * 2.3, 9.0, -d / 2 - 0.36), (s * 0.2, 9.0, -d / 2 - 0.36)], (0, 0, -1))
        m.cyl("Turntable", (s * 0.55, 3.4, -d / 2 - 0.55), (s * 0.55, 6.6, -d / 2 - 0.55), 0.12, seg=8)
    # the roof: a white ceiling, then the red band with rounded corners all round it
    m.box("Wall", (0, h - 1.6, 0), (w - 0.4, 0.5, d - 0.4))
    m.block("Steel", (w + 1.6, d + 1.6, 1.6, 4), h - 1.1, h - 0.6)
    plan = (w + 2.6, d + 2.6, 2.4, 5)
    m.sweep("Fascia", plan, [(-1.4, h - 0.6), (0, h - 0.6), (0, h + 1.9), (-1.4, h + 1.9)])
    m.sweep("Steel", plan, [(0.25, h + 1.9), (0.25, h + 2.2), (-1.6, h + 2.2), (-1.6, h + 1.9)])
    m.sweep("Wall", plan, [(0.12, h - 0.95), (0.12, h - 0.6), (-0.6, h - 0.6), (-0.6, h - 0.95)])
    m.block("Steel", (w, d, 1.4, 4), h - 0.6, h + 0.6)
    m.box("Face", (0, h - 0.4, -d / 2 - 1.36), (40, 2.0, 0.1))
    m.cooler(-20, 6, h + 0.6, (8, 3, 5))
    m.cooler(-8, 6, h + 0.6, (8, 3, 5))
    m.pipe(8, 8, h + 0.6, 2.4)
    # the canopy over the way in
    m.block("Fascia", (20, 8, 2, 4), 10.1, 11.1, 0, -d / 2 - 4)
    m.block("Steel", (20.5, 8.4, 2.1, 4), 11.1, 11.35, 0, -d / 2 - 4)
    m.block("Lamp", (17, 5.6, 1.4, 4), 9.95, 10.12, 0, -d / 2 - 4)
    for s in (-1, 1):
        m.lathe("Steel", (s * 8.6, 0, -d / 2 - 6.8), [(0.7, 0), (0.7, 0.35), (0.32, 0.5), (0.32, 10.2)], 14)
    # two turntables: cars stand on them, their tops at 0.75
    for s in (-1, 1):
        x = s * w / 4
        m.lathe("Turntable", (x, 0.4, 1), [(8.6, 0), (8.6, 0.27), (8.45, 0.35), (0.01, 0.35)], 40)
        m.lathe("Lamp", (x, 0.4, 1), [(8.95, 0), (8.95, 0.16), (8.62, 0.16), (8.62, 0)], 40, closed=False)
        m.lathe("Steel", (x, 0.4, 1), [(9.4, 0), (9.4, 0.22), (8.97, 0.22), (8.97, 0)], 40, closed=False)
    # the desk: a curve of white with a dark top
    arc = lambda r, k=10: [(r * math.sin(math.radians(-50 + 100 * i / k)), 16.4 - r * math.cos(math.radians(-50 + 100 * i / k))) for i in range(k + 1)]  # noqa: E731
    for key, a, b, lo, hi in (("Desk", 5.0, 6.4, 0.4, 3.4), ("Steel", 4.7, 6.8, 3.4, 3.7), ("Fascia", 6.3, 6.5, 1.4, 1.9)):
        out, inn = arc(b), arc(a)
        for i in range(10):
            q = [out[i], out[i + 1], inn[i + 1], inn[i]]
            m.prism(key, q, lo, hi)
    m.box("Steel", (-1.5, 3.7, 11.0), (1.6, 0.12, 0.7))
    m.box("Steel", (-1.5, 3.8, 11.0), (1.8, 1.1, 0.14))
    for x in (-w / 2 + 3, w / 2 - 3):
        for z in (-d / 2 + 3, d / 2 - 4.5):
            m.lathe("Pots", (x, 0.4, z), [(0.9, 0), (1.35, 1.9), (1.45, 1.9), (1.45, 2.2), (1.2, 2.2), (1.15, 1.9)], 16)
            for i in range(7):
                a = math.tau * i / 7 + x
                tip = (x + 1.9 * math.cos(a), 3.6 + 1.1 * (i % 3), z + 1.9 * math.sin(a))
                mid = (x + 0.9 * math.cos(a), 4.4 + 0.9 * (i % 3), z + 0.9 * math.sin(a))
                side = Vector((-math.sin(a), 0, math.cos(a))) * 0.42
                p, q, r = Vector((x, 2.3, z)), Vector(mid), Vector(tip)
                for a_, b_, k0, k1 in ((p, q, 0.3, 1.0), (q, r, 1.0, 0.05)):
                    quad = [a_ - side * k0, b_ - side * k1, b_ + side * k1, a_ + side * k0]
                    m.sheet("Leaves", quad, (0, 1, 0))
                    m.sheet("Leaves", [v - Vector((0, 0.05, 0)) for v in quad], (0, -1, 0))
    # the pylon at the corner of the lot
    x, z = -(w / 2 + 4), -d / 2 - 2
    m.soft("Floor", (x, 0, z), (4.4, 0.6, 4.4), 0.14)
    m.block("Fascia", (2.6, 2.6, 0.6, 3), 0.6, 21.4, x, z)
    m.block("Wall", (3.2, 3.2, 0.7, 3), 15.8, 19.4, x, z)
    m.block("Steel", (3.0, 3.0, 0.7, 3), 21.4, 22.0, x, z)
    for y in (12.8, 13.8, 14.8):
        m.block("Wall", (2.8, 2.8, 0.65, 3), y, y + 0.35, x, z)
    return m


# --- the back-lot garage -------------------------------------------------------------------------------------------

def tire_stack(m, x, z, n, key="Tyres", hub="Steel"):
    for k in range(n):
        ox, oz = 0.12 * math.sin(k * 2.3 + x), 0.12 * math.cos(k * 1.7 + z)
        m.lathe(key, (x + ox, k * 1.36, z + oz), [(1.05, 0.12), (1.7, 0), (2.0, 0.3), (2.0, 1.04), (1.7, 1.34), (1.05, 1.22)], 18, closed=False)
        m.lathe(key, (x + ox, k * 1.36, z + oz), [(1.05, 1.22), (0.95, 0.67), (1.05, 0.12)], 18, closed=False)


def drum(m, key, x, z):
    m.lathe(key, (x, 0, z), [(1.12, 0), (1.2, 0.1), (1.2, 0.2), (1.12, 0.28), (1.12, 1.15), (1.21, 1.25), (1.12, 1.35), (1.12, 2.3), (1.21, 2.4), (1.12, 2.5), (1.12, 3.35), (1.2, 3.42), (1.2, 3.58), (1.05, 3.58), (1.05, 3.46)], 18)


def auto_repair():
    w, d, h = 64.0, 40.0, 16.0
    m = Fine("AutoRepair", None, 43)
    for key, color, surface in (("Walls", rgb(196, 176, 146), "Wall"), ("Ribs", rgb(82, 122, 128), "Metal"), ("Block", rgb(166, 92, 70), "Wall"),
                                ("Rust", rgb(150, 92, 62), "Metal"), ("Roofing", rgb(92, 104, 106), "Metal"), ("Seams", rgb(78, 90, 92), "Metal"),
                                ("RollDoor", rgb(182, 184, 178), "Metal"), ("Steel", rgb(62, 65, 72), "Metal"), ("Face", rgb(46, 46, 50), "Accent"),
                                ("Yellow", YELLOW, "Accent"), ("Tyres", rgb(36, 36, 40), "Roof"), ("Drums", rgb(188, 60, 50), "Metal"),
                                ("DrumsBlue", rgb(48, 90, 158), "Metal"), ("Wood", rgb(158, 114, 76), "Wood"), ("Red", rgb(200, 48, 46), "Accent"),
                                ("Trim", finekit.TRIM, "Concrete"), ("Windows", finekit.PANE, "Glass"), ("WindowsLitA", finekit.PANE, "Glass"),
                                ("WindowsLitB", finekit.PANE, "Glass"), ("WindowsLitC", finekit.PANE, "Glass"), ("Blinds", finekit.BLIND, "Wall"),
                                ("RoofUnits", finekit.UNIT, "Metal"), ("Frame", finekit.IRON, "Frame")):
        m.mat(key, color, surface)
    # brick to waist height, plaster over it, ribbed steel under the eaves
    m.box("Walls", (0, 0, 0), (w - 2 * DEEP, h, d - 2 * DEEP))
    for name in finekit.SIDES:
        long = w if name in ("front", "back") else d
        with m.side(name, w, d):
            clear = []
            if name == "front":
                clear = [(0, 12.4), (20, 3.4)]
                for u, wide, tall in ((0, 22, 11.0), (20, 5, 8)):
                    m.opening(u, 0, wide, tall)
                    f = 0.7
                    for s in (-1, 1):
                        m.box("Steel", (u + s * (wide / 2 + f / 2), 0, -0.225), (f, tall + f, 0.45))
                    m.box("Steel", (u, tall, -0.225), (wide, f, 0.45))
                m.box("RollDoor", (0, 0, DEEP - 0.3), (22, 11, 0.3))
                for k in range(11):
                    m.prism("RollDoor", [(DEEP - 0.42, k + 0.06), (DEEP - 0.62, k + 0.3), (DEEP - 0.62, k + 0.7), (DEEP - 0.42, k + 0.94)], -11, 11, "x")
                m.box("Yellow", (0, 0, DEEP - 0.72), (21.8, 0.5, 0.3))
                m.box("Steel", (3, 1.2, DEEP - 0.74), (1.4, 0.25, 0.3))
                m.soft("Steel", (0, 11.7, -0.55), (23.6, 1.5, 1.5), 0.2)
                m.box("Ribs", (20, 0, DEEP - 0.3), (5, 8, 0.4))
                m.sheet("WindowsLitA", [(18.4, 4.4, DEEP - 0.53), (18.4, 7.2, DEEP - 0.53), (21.6, 7.2, DEEP - 0.53), (21.6, 4.4, DEEP - 0.53)], (0, 0, -1))
                m.box("Steel", (21.9, 3.4, DEEP - 0.65), (0.3, 0.6, 0.3))
                m.window(-20, 4.4, 10, 5.4, bars=3, cross=(0.5,), wall="Walls", sash="Steel", head=None)
            else:
                for u in spread(long, 13.0, 4.0):
                    m.window(u, 5.2, 7.4, 5.0, bars=2, cross=(0.5,), wall="Walls", sash="Steel", head=None)
            m.facade("Walls", long, 0, h)
            y = 11.6
            runs = [(-long / 2, long / 2)]
            if name == "front":
                runs = [(-long / 2, -12.4), (12.4, long / 2)]
            for a, b in runs:
                m.box("Ribs", ((a + b) / 2, y, -0.08), (b - a, h - y, 0.3))
                n = round((b - a) / 1.6)
                for i in range(n):
                    u = a + (i + 0.5) * (b - a) / n
                    m.prism("Ribs", [(u - 0.45, -0.2), (u - 0.22, -0.48), (u + 0.22, -0.48), (u + 0.45, -0.2)], y, h)
                m.box("Trim", ((a + b) / 2, y - 0.3, -0.14), (b - a + 0.05, 0.4, 0.5))
            x = -long / 2
            for u, half in sorted(clear) + [(long / 2 + 1, 1)]:
                if u - half - x > 0.4:
                    m.box("Block", ((x + u - half) / 2, 0, -0.1), (u - half - x, 3.6, 0.7))
                    m.box("Trim", ((x + u - half) / 2, 3.6, -0.14), (u - half - x, 0.35, 0.9))
                x = u + half
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.box("Steel", (sx * (w / 2 + 0.1), 0, sz * (d / 2 + 0.1)), (1.2, h, 1.2))
    # the roof
    rise, over = 3.5, 1.4
    for x in (-w / 2, w / 2):
        s = 1 if x > 0 else -1
        m.prism("Walls", [(-d / 2, h), (d / 2, h), (0, h + rise)], min(x, x - s * 0.8), max(x, x - s * 0.8), "x")
    slope = rise / (d / 2)
    for s in (-1, 1):
        lo, hi = h - over * slope + 0.3, h + rise + 0.3
        m.slab("Roofing", [(-w / 2 - 0.9, lo, s * (d / 2 + over)), (w / 2 + 0.9, lo, s * (d / 2 + over)), (w / 2 + 0.9, hi, 0), (-w / 2 - 0.9, hi, 0)], 0.45)
        n = 26
        for k in range(n + 1):
            x = -w / 2 - 0.7 + k * (w + 1.4) / n
            m.beam("Seams", (x, lo + 0.3, s * (d / 2 + over)), (x, hi + 0.3, 0), 0.22, 0.2)
        m.box("Steel", (0, lo - 0.35, s * (d / 2 + over + 0.25)), (w + 1.8, 0.6, 0.6))
    m.prism("Steel", [(-1.0, h + rise + 0.4), (1.0, h + rise + 0.4), (0.3, h + rise + 0.95), (-0.3, h + rise + 0.95)], -w / 2 - 1, w / 2 + 1, "x")
    m.cooler(-14, 9, h + 2.0, (7, 3.4, 5))
    m.lathe("Rust", (14, h + 1.5, -7), [(1.3, 0), (0.85, 0.8), (0.85, 7), (1.35, 7.0), (1.35, 7.3), (0.2, 8.1)], 14)
    # the lean-to over the apron, its sign hung from the front edge
    z0, z1, y0, y1 = -d / 2 - 0.4, -d / 2 - 13.4, 14.6, 12.7
    m.slab("Roofing", [(-30, y0, z0), (30, y0, z0), (30, y1, z1), (-30, y1, z1)], 0.3)
    for k in range(25):
        x = -29.8 + k * 59.6 / 24
        m.beam("Seams", (x, y0 + 0.24, z0), (x, y1 + 0.24, z1), 0.2, 0.18)
    m.box("Steel", (0, y1 - 1.0, z1 + 0.4), (60, 0.8, 0.5))
    for x in (-29, 29):
        m.soft("Steel", (x, 0, z1 + 0.4), (0.8, y1 - 0.9, 0.8), 0.1)
        m.box("Trim", (x, 0, z1 + 0.4), (1.8, 0.5, 1.8))
        m.beam("Steel", (x, y1 - 4.2, z1 + 0.4), (x * 0.88, y1 - 0.9, z1 + 0.4), 0.35)
    for x in (-15, 0, 15):
        m.beam("Steel", (x, y0 - 0.45, z0), (x, y1 - 0.45, z1 + 0.4), 0.35, 0.5)
    for x in (-8, 8):
        m.cyl("Steel", (x, 13.1, -33.6), (x, 12.2, -33.6), 0.1, seg=6)
    m.box("Yellow", (0, 9.0, -33.55), (23.4, 4.2, 0.4))
    m.box("Steel", (0, 9.25, -33.78), (22.6, 3.7, 0.12))
    m.box("Face", (0, 9.5, -33.9), (21.6, 3.2, 0.1))
    # the yard: the lift (its arms' tops at 5.5), tires, drums, a workbench and a toolbox
    for x in (-12.5, -27.5):
        m.soft("Yellow", (x, 0.3, -35), (1.3, 10.7, 1.6), 0.14)
        m.box("Steel", (x, 0, -35), (3.0, 0.3, 3.4))
        m.box("Steel", (x, 0.3, -35.9), (0.5, 10, 0.25))
        s = 1 if x < -20 else -1
        m.soft("Steel", (x + s * 0.5, 4.6, -35), (1.8, 1.4, 2.4), 0.12)
        for t in (-1, 1):
            m.beam("Steel", (x + s * 0.8, 5.2, -35 + t * 0.8), (x + s * 5.4, 5.2, -35 + t * 3.8), 0.6, 0.5)
            m.cyl("Tyres", (x + s * 5.4, 5.2, -35 + t * 3.8), (x + s * 5.4, 5.5, -35 + t * 3.8), 0.6, seg=12)
    m.box("Yellow", (-20, 10.6, -35), (14, 0.5, 0.8))
    tire_stack(m, 26, -24, 4)
    tire_stack(m, 27, -28.5, 4)
    tire_stack(m, 30.3, -24.2, 2)
    drum(m, "Drums", -27.4, -22)
    drum(m, "DrumsBlue", -24.8, -22)
    drum(m, "Drums", -22.2, -22)
    m.soft("Wood", (-16, 2.8, -21.8), (8, 0.4, 2.6), 0.1)
    for x in (-19.5, -12.5):
        for z in (-22.8, -20.8):
            m.box("Wood", (x, 0, z), (0.45, 2.8, 0.45))
    m.box("Wood", (-16, 0.8, -21.8), (7, 0.25, 2.0))
    m.soft("Red", (-18, 3.2, -21.8), (3, 1.2, 1.8), 0.14)
    m.box("Steel", (-18, 4.4, -21.8), (1.4, 0.2, 0.25))
    m.box("Steel", (-14.2, 3.2, -22.2), (0.8, 0.8, 1.2))
    return m


# --- the hangar -------------------------------------------------------------------------------------------------------

def hangar():
    w, d, foot = 120.0, 110.0, 8.0
    steel = rgb(150, 160, 170)
    m = Fine("Hangar", steel, 26)
    m.mat("BodyEnds", steel, "Wall")
    m.mat("Roof", rgb(178, 185, 194), "Metal")
    m.mat("Seams", rgb(146, 153, 164), "Metal")
    m.mat("Door", rgb(98, 112, 132), "Metal")
    m.mat("Accent", RED, "Accent")
    m.mat("Plinth", rgb(160, 156, 150), "Concrete")
    rise, thick, n = 32.0, 1.2, 32

    def arch(rx, ry, k=n, up=0.0):
        return [(math.cos(math.pi * i / k) * rx, foot + up + math.sin(math.pi * i / k) * ry) for i in range(k + 1)]

    def shell(key, a, b, z0, z1):
        rows = [[(p[0], p[1], z0), (p[0], p[1], z1), (q[0], q[1], z1), (q[0], q[1], z0)] for p, q in zip(a, b)]
        m.loft(key, rows)

    core(m, w, d, foot)
    m.foot("Plinth", w, d, 1.6, 0.6, {"front": [(-52.6, -47.4), (-44, 44)], "back": [(27.4, 32.6)]})
    outer, inner = arch(w / 2 + thick, rise + thick), arch(w / 2, rise)
    shell("Roof", outer, inner, -d / 2 - 1, d / 2 + 1)
    for z0, z1 in ((-d / 2, -d / 2 + 0.8), (d / 2 - 0.8, d / 2)):
        m.prism("BodyEnds", inner, z0, z1, "z")
    for k in range(1, 20):  # seams, and every other one a proper rib
        z, big = -d / 2 + k * d / 20, k % 2 == 0
        t = 0.45 if big else 0.18
        shell("Seams", arch(w / 2 + thick + t, rise + thick + t, 24, 0.05), arch(w / 2 + thick - 0.2, rise + thick - 0.2, 24, 0.05), z - (0.4 if big else 0.14), z + (0.4 if big else 0.14))
    for z0, z1 in ((-d / 2 - 2.0, -d / 2 - 0.6), (d / 2 + 0.6, d / 2 + 2.0)):
        shell("Accent", arch(w / 2 + thick + 0.5, rise + thick + 0.5, up=-0.12), arch(w / 2 - 0.3, rise - 0.3, up=-0.12), z0, z1)
        for s in (-1, 1):  # the arch stands on a leg each side
            m.box("Accent", (s * (w / 2 + 0.7), 1.0, (z0 + z1) / 2), (2.0, foot - 1.1, z1 - z0))
            m.soft("Plinth", (s * (w / 2 + 0.7), 0, (z0 + z1) / 2), (3.2, 1.3, z1 - z0 + 0.8), 0.14)
    for x in (-24, 0, 24):  # ventilators along the top
        top = foot + (rise + thick) * math.sqrt(1 - (x / (w / 2 + thick)) ** 2)
        for z in (-28, 28):
            m.lathe("RoofUnits", (x, top - 0.6, z), [(1.7, 0), (1.5, 1.6), (2.2, 1.8), (2.4, 2.8), (1.6, 3.7), (0.05, 4.0)], 14)
    for name in finekit.SIDES:
        long = w if name in ("front", "back") else d
        with m.side(name, w, d):
            if name in ("left", "right"):
                for u in range(-45, 46, 15):
                    m.window(u, 2.6, 8, 4.0, bars=3, cross=(), head="flat", blinds=0.1)
                    if u < 45:
                        m.soft("Body", (u + 7.5, 1.6, -0.4), (1.8, 6.2, 1.0), 0.16)
            elif name == "back":
                for u in (-40, -20, 0):
                    m.window(u, 2.6, 8, 4.0, bars=3, cross=(), head="flat", blinds=0.1)
                m.box("Frame", (30, 0, -0.1), (5, 8.6, 0.6))
                m.box("Door", (30, 0.1, -0.35), (4, 8, 0.4))
                m.box("Accent", (30, 9.0, -1.3), (6.4, 0.4, 2.8))
                for u in (-20, 20):  # louvers high up
                    m.box("Frame", (u, 27, -0.1), (10, 7, 0.5))
                    for k in range(6):
                        m.prism("Seams", [(-0.2, 27.6 + k), (-0.75, 27.4 + k), (-0.75, 27.55 + k), (-0.2, 28.2 + k)], u - 4.5, u + 4.5, "x")
            else:
                # big sliding doors, every other one on the outer track, each braced and with a window
                for k in range(8):
                    u, z = -38.5 + 11 * k, -0.35 if k % 2 else -0.8
                    m.box("Door", (u, 0.5, z), (10.9, 26.5, 0.4))
                    for s in (-1, 1):
                        m.box("Door", (u + s * 4.95, 0.5, z - 0.3), (1.0, 26.5, 0.3))
                    for y in (0.5, 9.2, 18.0, 26.0):
                        m.box("Door", (u, y, z - 0.28), (8.9, 1.0, 0.24))
                    m.beam("Door", (u - 4.2, 1.8, z - 0.24), (u + 4.2, 8.9, z - 0.24), 0.16, 0.7)
                    m.beam("Door", (u - 4.2, 17.7, z - 0.24), (u + 4.2, 10.5, z - 0.24), 0.16, 0.7)
                    m.pane([(u - 4.4, 19.6), (u - 4.4, 25.4), (u + 4.4, 25.4), (u + 4.4, 19.6)], z - 0.26, 0.75)
                    for e in (-4.3, 0, 4.3):
                        m.box("Frame", (u + e, 19.4, z - 0.34), (0.3, 6.2, 0.24))
                    m.box("Frame", (u, 22.3, z - 0.34), (8.8, 0.3, 0.24))
                m.soft("Frame", (0, 27.0, -0.8), (90, 1.6, 2.2), 0.2)
                m.box("Frame", (0, 0, -0.8), (90, 0.5, 2.0))
                for s in (-1, 1):
                    m.box("Frame", (s * 44.6, 0.4, -0.6), (1.0, 26.8, 1.6))
                m.soft("Accent", (0, 29.6, -0.35), (26, 5.4, 0.7), 0.16)
                m.box("Trim", (0, 30.4, -0.75), (23, 3.8, 0.14))
                m.box("Frame", (-50, 0, -0.1), (5, 8.6, 0.6))
                m.box("Door", (-50, 0.1, -0.35), (4, 8, 0.4))
                m.box("Accent", (-50, 9.0, -1.3), (6.4, 0.4, 2.8))
                for u in (-31, 31):  # floodlight arms, unlit
                    m.beam("Frame", (u, 31.0, 0), (u, 32.0, -3.2), 0.3)
                    m.soft("RoofUnits", (u, 31.0, -3.6), (2.6, 0.9, 1.6), 0.16)
            m.facade("Body", long, 0, foot)
    return m


# --- warehouses ---------------------------------------------------------------------------------------------------------

def warehouses(name, h, wall, seed, dh):
    """`dh`: how high its doors are."""
    w, d = 126.0, 122.0
    m = Fine(name, wall, seed)
    m.mat("BodyRibs", wall, "Wall")
    m.mat("RollDoor", rgb(196, 200, 204), "Metal")
    m.mat("Bollards", YELLOW, "Accent")
    m.mat("Plinth", rgb(158, 154, 148), "Concrete")
    m.mat("Sign", rgb(244, 240, 230), "Accent")
    m.mat("Seams", mix(finekit.ROOFING, (0, 0, 0), 0.12), "Roof")
    m.mat("Lamp", LAMP, "Headlight")
    m.mat("Tire", rgb(38, 38, 42), "Roof")
    core(m, w, d, h)
    doors = [(-0.5 + (i + 0.5) / 4) * w for i in range(4)]
    for side in finekit.SIDES:
        long = w if side in ("front", "back") else d
        with m.side(side, w, d):
            front = side == "front"
            us = spread(long, 10.4, 5.0)
            for u in us:  # a long band of windows under the eaves
                m.window(u, h - 7.4, 8.6, 3.6, bars=3, cross=(), sash="Frame", sill=False, head=None, blinds=0.08, chance=0.55)
            gaps = []
            if front:
                for u in doors:
                    m.opening(u, 0, 16, dh)
                    m.box("RollDoor", (u, 0, DEEP - 0.3), (16, dh, 0.3))
                    for k in range(int(dh / 1.2)):
                        y = 0.1 + k * 1.2
                        m.prism("RollDoor", [(DEEP - 0.42, y), (DEEP - 0.6, y + 0.25), (DEEP - 0.6, y + 0.85), (DEEP - 0.42, y + 1.1)], u - 8, u + 8, "x")
                    m.box("Bollards", (u, 0, DEEP - 0.75), (15.8, 0.5, 0.3))
                    for s in (-1, 1):
                        m.box("Frame", (u + s * 8.6, 0, -0.325), (1.2, dh + 1.2, 0.65))
                        for k in range(2):  # rubber buffers
                            m.soft("Tire", (u + s * 8.6, 2.2 + k * 2.0, -0.95), (0.9, 1.6, 0.7), 0.14)
                        m.lathe("Bollards", (u + s * 9.9, 0, -2.2), [(0.62, 0), (0.62, 3.3), (0.45, 3.65), (0.05, 3.8)], 12)
                        m.cyl("Frame", (u + s * 9.9, 2.4, -2.2), (u + s * 9.9, 2.9, -2.2), 0.66, seg=12)
                        m.beam("Frame", (u + s * 9.4, dh + 0.6, -0.3), (u + s * 9.4, dh + 3.9, -4.6), 0.35)
                    m.soft("Frame", (u, dh, -0.6), (18.4, 1.8, 1.6), 0.24)
                    m.hexa("Frame", [(u + s * 10.6, dh + y, z) for a, b in ((4.2, 3.7), (5.1, 4.3)) for s, y, z in ((-1, a, 0), (1, a, 0), (1, b, -5.4), (-1, b, -5.4))])
                    m.box("Lamp", (u, dh + 3.66, -4.0), (12, 0.12, 0.8))
                    gaps.append((u - 9.4, u + 9.4))
                u = -(w / 2 - 6)  # the small door
                m.box("Frame", (u + 0.6, 0.4, -0.15), (4.8, 8.6, 0.7))
                m.box("RollDoor", (u + 0.6, 0.5, -0.5), (3.8, 8.0, 0.4))
                m.box("Frame", (u + 0.6, 9.4, -1.5), (6, 0.4, 3.0))
                m.box("Plinth", (u + 0.6, 0, -1.4), (6, 0.5, 2.6))
            n = round(long / 3.0)
            y0, y1 = 3.4, h - 8.6
            for k in range(n):  # ribbed steel
                u = -long / 2 + (k + 0.5) * long / n
                if front and (any(a < u < b for a, b in gaps) or u < -w / 2 + 6.6):
                    low = 10.0 if u < -w / 2 + 6.6 else dh + 5.4
                    if low > y1 - 1:
                        continue
                else:
                    low = y0
                m.prism("BodyRibs", [(u - 0.85, 0.05), (u - 0.45, -0.4), (u + 0.45, -0.4), (u + 0.85, 0.05)], low, y1)
            for a, b in ([(-long / 2, long / 2)] if not front else [(-w / 2, gaps[0][0]), *[(p[1], q[0]) for p, q in zip(gaps, gaps[1:])], (gaps[-1][1], w / 2)]):
                m.box("Plinth", ((a + b) / 2, 0, -0.15), (b - a, 3.1, 0.9))
                m.box("Plinth", ((a + b) / 2, 3.1, -0.05), (b - a, 0.3, 0.6))
            if front:  # the company's board, standing on the eaves: a crate and two stripes
                y, z = h + 1.0, -1.9
                m.soft("Sign", (0, y, z), (30, 6.4, 0.6), 0.14)
                m.sweep("Frame", (30, 0.6), [(-0.1, y - 0.1), (0.35, y - 0.1), (0.35, y + 0.35), (-0.1, y + 0.35)], 0, z)
                m.sweep("Frame", (30, 0.6), [(-0.1, y + 6.05), (0.35, y + 6.05), (0.35, y + 6.5), (-0.1, y + 6.5)], 0, z)
                hexa = lambda r: [(-10 + r * math.sin(math.radians(60 * i)), y + 3.2 + r * math.cos(math.radians(60 * i))) for i in range(6)]  # noqa: E731
                m.prism("Frame", hexa(2.3), z - 0.42, z - 0.28, "z")
                for a in (0, 120, 240):
                    m.beam("Sign", (-10, y + 3.2, z - 0.44), (-10 + 2.2 * math.sin(math.radians(a + 60)), y + 3.2 + 2.2 * math.cos(math.radians(a + 60)), z - 0.44), 0.22, 0.12)
                m.box("Frame", (3.2, y + 3.5, z - 0.35), (19, 1.5, 0.14))
                m.box("Frame", (0.2, y + 1.5, z - 0.35), (13, 1.0, 0.14))
                for u in (-13, -4.5, 4.5, 13):
                    m.box("Frame", (u, h - 1.2, z + 0.5), (0.5, 7.4, 0.4))
                    m.beam("Frame", (u, y + 5.6, z + 0.6), (u, h + 1.6, 4.6), 0.35)
            m.facade("Body", long, 0, h)
    for y, out, tall in ((h - 8.5, 0.5, 0.6), (h - 3.3, 0.5, 0.5)):
        m.sweep("Frame", (w, d), [(-0.3, y), (out, y), (out, y + tall), (-0.3, y + tall)])
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.box("Frame", (sx * (w / 2 - 0.5), 3.2, sz * (d / 2 - 0.5)), (2.0, h - 3.4, 2.0))
            m.cyl("Frame", (sx * (w / 2 + 0.95), 0, sz * (d / 2 - 2.4)), (sx * (w / 2 + 0.95), h, sz * (d / 2 - 2.4)), 0.42, seg=10)
    # the roof: standing seams, a gutter, skylights, a raised vent along the ridge
    rise, over = 8.0, 1.2
    for s in (-1, 1):
        x = s * w / 2
        m.prism("Body", [(-d / 2, h), (d / 2, h), (0, h + rise)], min(x, x - s * 0.8), max(x, x - s * 0.8), "x")
        with m.side("left" if s < 0 else "right", w, d):
            m.box("Frame", (0, h + 1.4, -0.05), (10, 4.0, 0.5))
            for k in range(5):
                m.prism("RollDoor", [(-0.25, h + 1.7 + k * 0.72), (-0.6, h + 1.6 + k * 0.72), (-0.6, h + 1.7 + k * 0.72), (-0.25, h + 2.2 + k * 0.72)], -4.6, 4.6, "x")
    hd = d / 2 + over
    slope = rise / (d / 2)
    lo, hi = h - over * slope + 0.35, h + rise + 0.35
    tilt = math.atan(slope)
    for s in (-1, 1):
        m.slab("Roof", [(-w / 2 - over, lo, s * hd), (w / 2 + over, lo, s * hd), (w / 2 + over, hi, 0), (-w / 2 - over, hi, 0)], 0.6)
        n = 34
        lights = (-42, -14, 14, 42)
        for k in range(n + 1):
            x = -w / 2 - 0.9 + k * (w + 1.8) / n
            m.beam("Seams", (x, lo + 0.36, s * hd), (x, hi + 0.36, 0), 0.26, 0.26)
        m.box("Frame", (0, lo - 0.55, s * (hd + 0.35)), (w + 2.6, 0.9, 0.8))
        for x in lights:
            y, z = lo + (hi - lo) * 0.5 + 0.3, s * hd * 0.5
            with m.at(move(x, y, z) @ turn_x(math.degrees(tilt) * s)):
                m.box("Frame", (0, 0, 0), (9.4, 0.75, 15.4))
                m.sheet("Windows", [(-4.3, 0.85, -7.3), (4.3, 0.85, -7.3), (4.3, 0.85, 7.3), (-4.3, 0.85, 7.3)], (0, 1, 0))
                for i in range(1, 4):
                    m.box("Frame", (0, 0.7, -7.3 + i * 3.65), (8.6, 0.24, 0.24))
        m.prism("Frame", [(s * 0.2, hi + 1.9), (s * 3.2, hi + 1.0), (s * 3.2, hi + 1.35), (s * 0.2, hi + 2.3)], -w / 2 + 10, w / 2 - 10, "x")
    m.box("RoofUnits", (0, hi - 0.1, 0), (w - 21, 1.5, 3.2))
    for k in range(9):
        m.box("Frame", (-w / 2 + 10.4 + k * (w - 20.8) / 8, hi - 0.1, 0), (0.6, 1.4, 4.4))
    return m


def warehouse_large():
    return warehouses("WarehouseLarge", 34.0, rgb(142, 152, 162), 21, 18.0)


def warehouse_small():
    return warehouses("WarehouseSmall", 28.0, rgb(64, 132, 142), 22, 14.0)


# --- the billboard ----------------------------------------------------------------------------------------------------------

def billboard():
    m = Fine("Billboard", None, 32)
    m.mat("Body", rgb(222, 172, 62), "Accent")
    m.mat("Trim", rgb(246, 242, 232), "Accent")
    m.mat("Post", rgb(84, 88, 98), "Metal")
    m.mat("Face", rgb(40, 72, 128), "Accent")
    m.mat("Stone", rgb(158, 154, 148), "Concrete")
    m.mat("Grate", rgb(68, 71, 80), "Metal")
    m.mat("Lamp", LAMP, "Headlight")
    bz = 34.0
    for x in (-14, 14):
        m.soft("Stone", (x, 0, 0.8), (4.4, 1.4, 4.4), 0.2)
        m.lathe("Post", (x, 1.4, 0.8), [(1.6, 0), (1.6, 0.4), (1.0, 0.7), (0.9, 40.0), (0.5, 40.4)], 16)
        for i in range(6):
            a = math.tau * i / 6
            m.cyl("Post", (x + 1.3 * math.cos(a), 1.8, 0.8 + 1.3 * math.sin(a)), (x + 1.3 * math.cos(a), 2.05, 0.8 + 1.3 * math.sin(a)), 0.18, seg=6)
    for a, b in (((-14, 8), (14, 22)), ((14, 8), (-14, 22))):  # a cross-brace between the posts
        m.beam("Post", (a[0], a[1], 0.8 + (0.2 if a[0] < 0 else -0.2)), (b[0], b[1], 0.8 + (0.2 if a[0] < 0 else -0.2)), 0.35)
    for y in (7.8, 22.2):
        m.beam("Post", (-14, y, 0.8), (14, y, 0.8), 0.6)
    # the board, in a double frame
    plan = lambda w, h, r: [(x, bz + y) for x, y in rounded(w, h, r, 4)]  # noqa: E731
    m.prism("Trim", plan(45.6, 17.6, 1.6), -0.35, 0.6, "z")
    m.prism("Body", plan(44.2, 16.2, 1.1), -0.55, 0.3, "z")
    m.box("Face", (0, bz - 7, -0.6), (42, 14, 0.1))
    for y in (bz - 5, bz, bz + 5):
        m.box("Post", (0, y - 0.35, 0.95), (43, 0.7, 0.7))
    for i in range(8):
        m.box("Post", (-19.6 + i * 5.6, bz - 7.6, 0.8), (0.45, 15.2, 0.4))
    # the catwalk along its foot, and a ladder up to it
    y = bz - 9.4
    m.box("Grate", (0, y, -1.9), (44, 0.3, 3.2))
    for i in range(6):
        x = -20 + i * 8
        m.box("Post", (x, y - 0.35, -1.75), (0.35, 0.35, 3.6))
        m.beam("Post", (x, y - 2.6, -0.3), (x, y - 0.3, -3.2), 0.28)
        m.box("Post", (x, y + 0.3, -3.4), (0.24, 3.2, 0.24))
    for k in (1.6, 3.4):
        m.box("Post", (0, y + k, -3.4), (44, 0.22, 0.22))
        for s in (-1, 1):
            m.box("Post", (s * 21.9, y + k, -1.9), (0.2, 0.2, 2.9))
    m.box("Post", (0, y + 0.3, -3.45), (44, 0.5, 0.14))
    for s in (-1, 1):
        m.box("Post", (14 + s * 0.7, 3, 2.3), (0.18, y + 0.6, 0.18))
    for i in range(round((y + 0.4) / 1.1)):
        m.box("Post", (14, 3.4 + i * 1.1, 2.3), (1.3, 0.14, 0.14))
    for k in range(4):
        m.box("Post", (14, 5 + k * 6, 1.9), (0.3, 0.3, 0.8))
    # three swan-neck lamps over the top
    for x in (-14, 0, 14):
        path = [(x, bz + 8.4, 0.3), (x, bz + 9.8, 0.3)] + [(x, bz + 9.8 + 1.0 * math.sin(math.radians(a)), -0.7 + 1.0 * math.cos(math.radians(a))) for a in (30, 60, 90)] + [(x, bz + 10.8, -3.6), (x, bz + 10.5, -4.4)]
        m.tube("Post", path, 0.17, 8)
        m.lathe("Post", (x, bz + 9.72, -4.4), [(1.3, 0), (1.25, 0.15), (0.6, 0.8), (0.3, 1.0)], 16)
        m.cyl("Lamp", (x, bz + 9.6, -4.4), (x, bz + 9.73, -4.4), 1.1, seg=16)
    return m


# --- the old sawmill --------------------------------------------------------------------------------------------------------------

def sawmill():
    w, d, eave, rise = 44.0, 28.0, 13.0, 6.0
    m = Fine("Sawmill", None, 9)
    for key, color, surface in (("Body", rgb(158, 114, 78), "Wood"), ("Battens", rgb(120, 86, 60), "Wood"), ("Roof", rgb(168, 100, 66), "Roof"),
                                ("Seams", rgb(140, 82, 54), "Roof"), ("Interior", INK, "Roof"), ("Logs", rgb(136, 98, 68), "Wood"),
                                ("LogEnds", rgb(228, 194, 146), "Wood"), ("Lumber", rgb(222, 184, 130), "Wood"), ("Stone", rgb(150, 148, 150), "Concrete"),
                                ("Frame", rgb(176, 182, 190), "Metal"), ("Trim", finekit.TRIM, "Concrete"), ("Windows", finekit.PANE, "Glass"),
                                ("WindowsLitA", finekit.PANE, "Glass"), ("WindowsLitB", finekit.PANE, "Glass"), ("WindowsLitC", finekit.PANE, "Glass"),
                                ("Blinds", finekit.BLIND, "Wall")):
        m.mat(key, color, surface)
    # a stone foot; boards over it; an open front with the saw inside
    for i in range(22):
        for s in (-1, 1):
            if s < 0 and abs(-21 + i * 2) < 10.6:
                continue
            k = 0.86 + 0.28 * m.rng.random()
            m.soft("Stone", (-21.05 + i * 2.005, 0, s * d / 2), (1.94, 1.3 * k, 1.4 + 0.3 * m.rng.random()), 0.2)
    for i in range(13):
        for s in (-1, 1):
            k = 0.86 + 0.28 * m.rng.random()
            m.soft("Stone", (s * w / 2, 0, -12.1 + i * 2.02), (1.4 + 0.3 * m.rng.random(), 1.3 * k, 1.94), 0.2)
    t, room = 0.7, 11.0  # the front bay is really open, this deep
    m.box("Interior", (0, 0.9, (room - t) / 2), (w - 2 * t, eave - 0.9, d - room - t))
    m.box("Interior", (0, 0.6, -0.4), (w - 2 * t - 0.1, 0.35, d - 1.0))
    for name in finekit.SIDES:
        long = w if name in ("front", "back") else d
        with m.side(name, w, d):
            if name == "front":
                m.opening(0, 0.9, 20, 9.8)
                for u in (-16, 16):
                    m.window(u, 5.2, 4.6, 4, deep=t, bars=1, cross=(0.5,), wall="Body", sash="Battens", trim="Battens", head=None)
            else:
                for u in ((0,) if name != "back" else (-13, 0, 13)):
                    m.window(u, 5.2, 5, 4, deep=t, bars=1, cross=(0.5,), wall="Body", sash="Battens", trim="Battens", head=None)
            m.facade("Body", long, 0.9, eave, deep=t)
            busy = {"front": [(0, 11.4), (-16, 2.9), (16, 2.9)], "back": [(-13, 3.1), (0, 3.1), (13, 3.1)]}.get(name, [(0, 3.1)])
            n = round(long / 2.0)
            for k in range(n + 1):
                u = max(-long / 2 + 0.2, min(long / 2 - 0.2, -long / 2 + k * long / n))
                near = [b for b in busy if abs(u - b[0]) < b[1]]
                if near and name == "front" and near[0][0] == 0:
                    m.box("Battens", (u, 11.8, -0.12), (0.34, eave - 11.8, 0.26))
                elif near:
                    m.box("Battens", (u, 1.0, -0.12), (0.34, 3.6, 0.26))
                    m.box("Battens", (u, 9.5, -0.12), (0.34, eave - 9.5, 0.26))
                else:
                    m.box("Battens", (u, 1.0, -0.12), (0.34, eave - 1, 0.26))
    # inside walls of the open bay
    for s in (-1, 1):
        m.sheet("Body", [(s * (w / 2 - t), 0.9, -d / 2 + t), (s * (w / 2 - t), eave, -d / 2 + t), (s * (w / 2 - t), eave, -d / 2 + room), (s * (w / 2 - t), 0.9, -d / 2 + room)], (-s, 0, 0))
        m.sheet("Body", [(s * 10, 0.9, -d / 2 + t), (s * 10, eave, -d / 2 + t), (s * (w / 2 - t), eave, -d / 2 + t), (s * (w / 2 - t), 0.9, -d / 2 + t)], (0, 0, 1))
        m.soft("Battens", (s * 10.6, 0, -d / 2 - 0.2), (1.3, 10.8, 1.3), 0.14)
        m.beam("Battens", (s * 10.4, 7.4, -d / 2 - 0.2), (s * 7.2, 10.7, -d / 2 - 0.2), 0.7)
        x = s * w / 2
        m.prism("Body", [(-d / 2, eave), (d / 2, eave), (0, eave + rise)], min(x, x - s * t), max(x, x - s * t), "x")
        with m.side("left" if s < 0 else "right", w, d):
            for k in range(1, 12):
                z = -d / 2 + k * d / 12
                tall = rise * (1 - abs(z) / (d / 2)) - 0.5
                if tall > 0.4 and abs(z) > 2.4:
                    m.box("Battens", (z, eave, -0.12), (0.34, tall, 0.26))
            m.box("Battens", (0, eave - 0.3, -0.16), (d, 0.6, 0.36))
            m.box("Battens", (0, eave + 0.6, -0.14), (4.2, 3.2, 0.3))
            m.box("Interior", (0, eave + 0.95, -0.28), (3.4, 2.5, 0.06))
            for k in range(4):
                m.box("Battens", (0, eave + 1.2 + k * 0.6, -0.34), (3.4, 0.28, 0.14))
    m.soft("Battens", (0, 10.6, -d / 2 - 0.2), (24.4, 1.3, 1.5), 0.16)
    m.sheet("Interior", [(-w / 2 + t, eave - 0.05, -d / 2 + t), (w / 2 - t, eave - 0.05, -d / 2 + t), (w / 2 - t, eave - 0.05, -d / 2 + room), (-w / 2 + t, eave - 0.05, -d / 2 + room)], (0, -1, 0))
    # the bench, its rails, a blade with teeth and a log half through it
    z = -d / 2 + 3.6
    m.box("Battens", (0, 3.2, z), (15, 0.7, 3.2))
    for x in (-6.6, 0, 6.6):
        for e in (-1.2, 1.2):
            m.box("Battens", (x, 0.9, z + e), (0.6, 2.3, 0.6))
    for e in (-1.35, 1.35):
        m.box("Frame", (0, 3.9, z + e), (15, 0.2, 0.25))
    teeth, r = 22, 2.2
    ring = [((r if i % 2 else r - 0.28) * math.cos(math.tau * i / (2 * teeth)), 4.6 + (r if i % 2 else r - 0.28) * math.sin(math.tau * i / (2 * teeth))) for i in range(2 * teeth)]
    m.prism("Frame", ring, z - 0.06, z + 0.06, "z")
    m.cyl("Battens", (0, 4.6, z - 0.16), (0, 4.6, z + 0.16), 0.5, seg=12)
    for s in (-1, 1):
        m.cyl("Logs", (2.7, 4.9, z + s * 0.62), (8.4, 4.9, z + s * 0.62), 0.55, seg=10)
        m.cyl("LogEnds", (8.4, 4.9, z + s * 0.62), (8.46, 4.9, z + s * 0.62), 0.46, seg=10)
    # a rusty roof
    slope = rise / (d / 2)
    over = 1.5
    for s in (-1, 1):
        lo, hi = eave - over * slope + 0.3, eave + rise + 0.3
        m.slab("Roof", [(-w / 2 - 1.2, lo, s * (d / 2 + over)), (w / 2 + 1.2, lo, s * (d / 2 + over)), (w / 2 + 1.2, hi, 0), (-w / 2 - 1.2, hi, 0)], 0.4)
        for k in range(24):
            x = -w / 2 - 1.05 + k * (w + 2.1) / 23
            m.beam("Seams", (x, lo + 0.26, s * (d / 2 + over)), (x, hi + 0.26, 0), 0.24, 0.2)
        for x in (-w / 2 - 0.9, w / 2 + 0.9):
            m.beam("Battens", (x, lo - 0.4, s * (d / 2 + over - 0.1)), (x, hi - 0.4, 0), 0.4, 0.6)
    m.prism("Seams", [(-0.9, eave + rise + 0.35), (0.9, eave + rise + 0.35), (0.25, eave + rise + 0.95), (-0.25, eave + rise + 0.95)], -w / 2 - 1.3, w / 2 + 1.3, "x")
    # logs on one side of the front, sawn boards on the other
    for row, count in enumerate((4, 3, 2)):
        for i in range(count):
            x, y = 16 + (i - (count - 1) / 2) * 2.24, 1.1 + row * 1.94
            z0, z1 = -d / 2 - 7 + 0.3 * m.rng.random(), -d / 2 - 1.9
            m.cyl("Logs", (x, y, z0), (x, y, z1), 1.1, seg=14)
            m.cyl("LogEnds", (x, y, z0 - 0.05), (x, y, z0), 0.95, seg=14)
            m.cyl("Logs", (x, y, z0 - 0.09), (x, y, z0 - 0.05), 0.5, seg=12)
            m.cyl("LogEnds", (x, y, z0 - 0.12), (x, y, z0 - 0.09), 0.36, seg=12)
    for s in (-1, 1):
        m.box("Battens", (16 + s * 4.75, 0, -d / 2 - 4.4), (0.4, 3.4, 0.6))
    for x in (-19, -13):
        m.box("Battens", (x, 0, -d / 2 - 4.2), (0.8, 0.6, 6.2))
    for layer in range(5):
        for i in range(6):
            m.box("Lumber", (-16 + m.rng.uniform(-0.25, 0.25), 0.6 + layer * 0.56, -d / 2 - 6.7 + i * 1.0), (8.2, 0.45, 0.88))
        if layer < 4:
            for x in (-18.5, -13.5):
                m.box("Battens", (x, 1.05 + layer * 0.56, -d / 2 - 4.2), (0.3, 0.11, 5.8))
    return m


# --- the fountain -------------------------------------------------------------------------------------------------------------------

def fountain():
    stone = rgb(218, 210, 196)
    m = Fine("Fountain", None, 1)
    for key, color, surface in (("Stone", stone, "Concrete"), ("StoneTop", stone, "Concrete"), ("Tile", rgb(58, 140, 170), "Concrete"),
                                ("Water", rgb(96, 196, 224), "Paint"), ("WaterTop", rgb(96, 196, 224), "Paint"),
                                ("Fall", rgb(196, 236, 246), "Glass"), ("FallTop", rgb(196, 236, 246), "Glass")):
        m.mat(key, color, surface, angle=180 if "Fall" in key else 50)
    seg = 48
    # a step, a paneled basin, a rolled rim
    ring = lambda prof, key="Stone", n=seg: m.lathe(key, (0, 0, 0), prof + [prof[0]], n, closed=False)  # noqa: E731
    ring([(14.6, 0), (14.6, 0.35), (14.4, 0.55), (13.4, 0.55), (13.2, 0.95), (12.95, 1.15), (12.95, 2.35), (13.35, 2.6), (13.75, 2.8), (13.85, 3.1), (13.7, 3.38), (13.3, 3.5), (12.5, 3.5), (12.1, 3.38), (11.8, 3.05), (11.8, 0.4), (12.6, 0)])
    m.lathe("Tile", (0, 0, 0), [(11.8, 2.4), (11.6, 0.8), (0.1, 0.7)], seg, closed=False)
    for i in range(16):
        with m.at(turn_y(360 * i / 16)):
            m.soft("Stone", (0, 0.9, -13.05), (1.3, 1.7, 0.7), 0.12)
        with m.at(turn_y(360 * (i + 0.5) / 16)):
            m.soft("Stone", (0, 1.3, -12.98), (3.1, 0.95, 0.28), 0.08)
    disc = lambda key, r, y: m.sheet(key, [(r * math.cos(math.tau * i / seg), y, r * math.sin(math.tau * i / seg)) for i in range(seg)], (0, 1, 0))  # noqa: E731
    disc("Water", 11.82, 2.7)
    # a fluted column under a scalloped bowl
    m.lathe("Stone", (0, 0, 0), [(3.4, 0.6), (3.4, 2.9), (3.1, 3.2), (2.5, 3.35), (2.3, 3.6), (1.6, 3.9)], 24)
    m.lathe("Stone", (0, 0, 0), [(1.65, 3.8), (1.4, 4.2), (1.3, 5.2), (1.5, 5.75), (2.1, 6.05)], 28, flute=0.12)
    bowl = [(1.6, 5.95), (3.2, 6.2), (4.7, 6.8), (5.7, 7.6), (6.05, 8.0), (6.3, 8.1), (6.32, 8.4), (6.1, 8.58), (5.8, 8.58), (5.5, 8.2), (5.2, 7.9), (0.5, 7.6)]
    m.lathe("Stone", (0, 0, 0), bowl, 40)
    for i in range(20):  # gadroons under it
        a = math.tau * i / 20
        c, s = math.cos(a), math.sin(a)
        m.tube("Stone", [(r * c, y, r * s) for r, y in ((2.5, 6.05), (3.6, 6.33), (4.7, 6.8), (5.6, 7.5))], 0.24, 6)
    disc("Water", 5.62, 8.35)
    m.lathe("StoneTop", (0, 0, 0), [(1.5, 7.7), (1.5, 8.75), (1.05, 9.1), (0.8, 9.8), (0.85, 10.4), (1.1, 10.8), (1.6, 11.05)], 20)
    m.lathe("StoneTop", (0, 0, 0), [(1.0, 10.95), (2.0, 11.15), (2.8, 11.65), (3.05, 11.95), (3.15, 12.05), (3.15, 12.25), (3.0, 12.4), (2.8, 12.4), (2.6, 12.1), (0.4, 11.9)], 32)
    disc("WaterTop", 2.72, 12.2)
    m.lathe("StoneTop", (0, 0, 0), [(0.75, 11.95), (0.5, 12.5), (0.4, 12.75), (0.75, 12.95), (0.8, 13.15), (0.55, 13.5), (0.2, 13.72), (0.02, 13.76)], 16)

    def streams(key, prof, count, share=0.6):
        for i in range(count):
            mid = math.tau * i / count
            rows = []
            for k, (r, y) in enumerate(prof):
                half = math.pi / count * share * (0.6 + 0.4 * k / (len(prof) - 1))
                rows.append([((r + (0.08 if j == 0 else 0)) * math.cos(mid + j * half), y, (r + (0.08 if j == 0 else 0)) * math.sin(mid + j * half)) for j in (-1, 0, 1)])
            for lo, hi in zip(rows, rows[1:]):
                for j in (0, 1):
                    m.sheet(key, [lo[j], lo[j + 1], hi[j + 1], hi[j]], (math.cos(mid), 0.2, math.sin(mid)))

    streams("Fall", [(7.17, 2.75), (7.14, 3.8), (7.05, 5.2), (6.9, 6.6), (6.7, 7.7), (6.45, 8.4), (6.2, 8.66), (5.7, 8.66)], 16)
    streams("FallTop", [(3.75, 8.4), (3.72, 9.4), (3.62, 10.6), (3.45, 11.7), (3.25, 12.3), (3.05, 12.46), (2.7, 12.46)], 10)
    return m


# --- the parked trailer ----------------------------------------------------------------------------------------------------------------

def parked_trailer():
    m = Fine("ParkedTrailer", None, 1)
    for key, color, surface in (("Body", kit.WHITE, "Paint"), ("Steel", rgb(150, 160, 170), "Metal"), ("Dark", kit.DARK, "Frame"),
                                ("Tire", kit.BLACK, "Tire"), ("Hub", rgb(176, 184, 194), "Metal"), ("Tail", rgb(214, 54, 46), "Paint")):
        m.mat(key, color, surface)
    # a box with rounded front corners, panel ribs, rails and corner castings
    r = 0.7
    front = [(-3.8 + r - r * math.cos(math.radians(a)), -14.6 + r - r * math.sin(math.radians(a))) for a in (0, 30, 60, 90)]
    plan = [(-3.8, 14.5)] + front + [(-x, z) for x, z in reversed(front)] + [(3.8, 14.5)]
    m.prism("Body", plan, 2.7, 10.7)
    for s in (-1, 1):
        for i in range(14):
            m.box("Body", (s * 3.84, 3.3, -12.7 + i * 2.0), (0.2, 6.9, 0.36))
        m.box("Steel", (s * 3.83, 2.45, 0.35), (0.42, 0.85, 28.4))
        m.box("Steel", (s * 3.83, 10.2, 0.35), (0.42, 0.6, 28.4))
        for k in range(7):  # reflector tape
            m.box("Tail" if k % 2 else "Hub", (s * 4.03, 2.72, -12 + k * 4), (0.06, 0.24, 1.6))
    for y in (2.45, 10.2):
        m.prism("Steel", [(x * 1.03, z - 0.08) for x, z in plan[1:-1]] + [(3.7, -13.4), (-3.7, -13.4)], y, y + 0.55)
    # the back: two doors in a frame, locking bars, hinges, lamps and a bumper
    for s in (-1, 1):
        m.box("Steel", (s * 3.72, 2.4, 14.65), (0.5, 8.4, 0.6))
        m.soft("Body", (s * 1.76, 3.1, 14.55), (3.3, 7.1, 0.3), 0.08)
        for dx in (0.75, 2.4):
            m.cyl("Steel", (s * dx, 2.95, 14.85), (s * dx, 10.4, 14.85), 0.1, seg=8)
            for y in (3.4, 6.2, 9.4):
                m.box("Steel", (s * dx, y, 14.76), (0.36, 0.3, 0.2))
        m.box("Steel", (s * 1.5, 5.3, 14.9), (1.7, 0.2, 0.12))
        for y in (3.8, 6.6, 9.4):
            m.box("Steel", (s * 3.3, y, 14.78), (0.7, 0.36, 0.14))
        m.soft("Tail", (s * 2.9, 1.65, 14.88), (1.3, 0.5, 0.2), 0.06)
        m.box("Dark", (s * 2.9, 0.75, 13.0), (1.9, 1.7, 0.1))  # mudflaps
        # landing legs
        m.box("Dark", (s * 2.6, 1.0, -9), (0.7, 1.8, 0.7))
        m.box("Steel", (s * 2.6, 0.2, -9), (0.48, 1.0, 0.48))
        m.soft("Dark", (s * 2.6, 0, -9), (1.5, 0.24, 1.5), 0.06)
        m.beam("Dark", (s * 2.6, 1.2, -9), (s * 1.3, 2.4, -7.2), 0.2)
        m.box("Dark", (s * 1.2, 1.8, 0.4), (0.5, 0.9, 27.4))
        for z in (6.8, 10.6):  # wheels
            for o in (2.15, 3.35):
                x = s * o
                with m.at(move(x, 1.5, z) @ turn_z(90)):
                    m.lathe("Tire", (0, 0, 0), [(0.9, -0.5), (1.32, -0.5), (1.5, -0.34), (1.5, 0.34), (1.32, 0.5), (0.9, 0.5)], 20)
            with m.at(move(s * 3.35, 1.5, z) @ turn_z(-90 * s)):
                m.lathe("Hub", (0, 0, 0), [(0.92, 0.3), (0.92, 0.54), (0.8, 0.54), (0.62, 0.3), (0.34, 0.34), (0.34, 0.62), (0.2, 0.7), (0.02, 0.7)], 16, closed=False)
                for i in range(6):
                    a = math.tau * i / 6
                    m.cyl("Steel", (0.5 * math.cos(a), 0.3, 0.5 * math.sin(a)), (0.5 * math.cos(a), 0.44, 0.5 * math.sin(a)), 0.07, seg=6)
    m.box("Steel", (0, 10.2, 14.65), (6.9, 0.6, 0.6))
    m.box("Steel", (0, 2.4, 14.65), (6.9, 0.55, 0.6))
    m.box("Dark", (0, 1.4, 14.7), (7.4, 0.3, 0.3))
    for z in (6.8, 10.6):
        m.cyl("Dark", (-3.0, 1.5, z), (3.0, 1.5, z), 0.24, seg=8)
        m.box("Dark", (0, 1.7, z), (2.4, 0.5, 0.8))
    m.box("Dark", (0, 0.2, -8.9), (4.4, 0.2, 0.2))
    m.cyl("Steel", (0, 1.7, -12.6), (0, 2.5, -12.6), 0.36, seg=12)
    m.box("Dark", (0, 2.3, -12.4), (5, 0.4, 3.4))
    return m


VIEWS = {
    "PoliceStation": [("a", (-70, 44, -100), (0, 14, -6), 34), ("b", (80, 60, 90), (0, 16, 0), 36), ("c", (6, 9, -72), (0, 14, -31), 30)],
    "Showroom": [("a", (-46, 22, -66), (-4, 7, -8), 34), ("b", (10, 9, -50), (0, 8, -10), 26), ("c", (50, 40, 50), (0, 7, 0), 34)],
    "AutoRepair": [("a", (-48, 24, -84), (0, 8, -18), 34), ("b", (14, 9, -62), (4, 7, -20), 26), ("c", (60, 40, 50), (0, 8, 0), 34)],
    "Hangar": [("a", (-80, 40, -160), (0, 16, -20), 32), ("b", (120, 60, 110), (0, 14, 0), 32), ("c", (-14, 8, -110), (0, 16, -55), 30)],
    "WarehouseLarge": [("a", (-100, 60, -150), (0, 16, 0), 32), ("b", (-20, 8, -108), (-10, 14, -60), 28)],
    "WarehouseSmall": [("a", (100, 40, -150), (0, 14, 0), 32)],
    "Billboard": [("a", (-22, 14, -62), (0, 26, 0), 34), ("b", (30, 20, 50), (0, 26, 0), 34)],
    "Sawmill": [("a", (-34, 20, -52), (0, 7, -8), 34), ("b", (10, 8, -42), (2, 6, -14), 28), ("c", (40, 26, 40), (0, 8, 0), 34)],
    "Fountain": [("a", (-14, 17, -34), (0, 5.5, 0), 36), ("b", (8, 6, -22), (0, 6, 0), 30)],
    "ParkedTrailer": [("a", (-18, 10, -26), (0, 5, 0), 36), ("b", (16, 9, 28), (0, 5, 3), 36)],
}

if __name__ == "__main__":
    finekit.build([police_station, showroom, auto_repair, hangar, warehouse_large, warehouse_small, billboard, sawmill, fountain, parked_trailer], "CityWorks", VIEWS)
