"""Things held, opened and looked at in the tales: letters, cups, ledgers, lamps, the strongbox and its cards.

Everything stands on 0 (or lies on it) with its face toward -Z, at the size it is in a hand; what opens is a
model of its own, its hinge at 0. A spot called Words is where the game writes.

    blender --background --python art/blender/tales.py -- [preview <folder>] [only ...]
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from talekit import (CREAM, DARK, FIRE, GLASS, GOLD, GREEN, IRON, LEAF, NAVY, PAPER, RED, STEEL, TEAL, WARM, WHITE, WOOD, WOOD_DARK, WOOD_PALE,  # noqa: E402,F401
                     Tale, build, move, rgb, turn_x, turn_y, turn_z)

INK, COFFEE, BURGUNDY = rgb(70, 66, 82), rgb(96, 58, 40), rgb(122, 44, 62)
LOOKS = {"Paper": (PAPER, "Trim"), "White": (WHITE, "Trim"), "Cream": (CREAM, "Trim"), "Ink": (INK, "Trim"), "Red": (RED, "Paint"), "Gold": (GOLD, "Metal"), "Steel": (STEEL, "Metal"),
         "Iron": (IRON, "Metal"), "Dark": (DARK, "Trim"), "Wood": (WOOD, "Trim"), "Brown": (WOOD_DARK, "Trim"), "Pale": (WOOD_PALE, "Trim"), "Green": (GREEN, "Seats"), "Leaf": (LEAF, "Seats"),
         "Coffee": (COFFEE, "Paint"), "Glass": (GLASS, "Glass"), "Glow": (WARM, "Headlight"), "Navy": (NAVY, "Paint"), "Teal": (TEAL, "Paint"), "Burgundy": (BURGUNDY, "Seats"),
         "Bill": (rgb(150, 184, 142), "Trim"), "Pink": (rgb(240, 158, 178), "Seats"), "Yellow": (rgb(248, 206, 92), "Seats"), "Violet": (rgb(170, 124, 206), "Seats"),
         "Honey": (rgb(244, 172, 56), "Glass"), "Sky": (rgb(150, 188, 208), "Trim"), "Sand": (rgb(222, 184, 132), "Trim"), "Tag": (rgb(232, 206, 150), "Trim")}


def prop(name, *keys, bevel=0.0):
    m = Tale(name)
    for k in keys:
        c, s = LOOKS[k]
        m.mat(k, c, s, bevel=bevel if s in ("Trim", "Paint", "Seats") else 0, angle=45, solid=False)
    return m


def lines(m, key, x0, x1, ys, z, short=0.6, h=0.03):
    """Writing, as strokes: on something standing up, facing -Z."""
    with m.hush():
        for i, y in enumerate(ys):
            to = x0 + (x1 - x0) * (short if i % 3 == 2 else 1)
            m.box(key, ((x0 + to) / 2, y, z), (to - x0, h, 0.012))


def sheet(m, key, w, h, t=0.03, curl=0.05):
    """A sheet standing on its lower edge, a little curled."""
    n = 6
    rows = []
    for i in range(n + 1):
        x = -w / 2 + w * i / n
        rows.append((x, curl * (1 - (2 * i / n - 1) ** 2)))
    pts = [(x, y, z) for y in (0, h) for x, z in rows] + [(x, y, z + t) for y in (0, h) for x, z in rows]
    k, o = n + 1, 2 * (n + 1)
    faces = []
    for i in range(n):
        faces += [(i, i + 1, k + i + 1, k + i), (o + i + 1, o + i, o + k + i, o + k + i + 1), (i + 1, i, o + i, o + i + 1), (k + i, k + i + 1, o + k + i + 1, o + k + i)]
    faces += [(0, k, o + k, o), (k - 1, o + k - 1, o + 2 * k - 1, 2 * k - 1)]
    m.add(key, pts, faces)
    m.note(key, "B", (0, h / 2, curl / 2), (1, 0, 0), (0, 1, 0), (w, h, 0.06))


def cup(m, key, at=(0, 0, 0), fill="Coffee", r=0.2, h=0.36, saucer=None):
    x, y, z = at
    if saucer:
        m.lathe(saucer, (x, y, z), [(0.2, 0), (0.38, 0.05), (0.4, 0.08), (0.2, 0.05)], 24)
        y += 0.05
    m.lathe(key, (x, y, z), [(r * 0.7, 0), (r * 0.92, h * 0.25), (r, h), (r * 0.88, h), (r * 0.86, h * 0.84)], 24)
    m.cyl(fill, (x, y + h * 0.78, z), (x, y + h * 0.86, z), r * 0.87, seg=24)
    m.tube(key, [(x + r * 0.94, y + h * 0.78, z), (x + r * 1.55, y + h * 0.7, z), (x + r * 1.6, y + h * 0.42, z), (x + r * 0.92, y + h * 0.26, z)], 0.028, 8)


def lamp(m, brass="Gold", glow="Glow"):
    m.lathe(brass, (0, 0, 0), [(0.42, 0), (0.44, 0.08), (0.36, 0.16), (0.38, 0.42), (0.2, 0.52)], 24)
    m.lathe("Glass", (0, 0.52, 0), [(0.2, 0), (0.32, 0.22), (0.3, 0.5), (0.2, 0.68)], 20)
    if glow:
        m.lathe(glow, (0, 0.56, 0), [(0.02, 0), (0.1, 0.14), (0.07, 0.3), (0.01, 0.44)], 10)
        m.light(0, 0.85, 0, WARM, 16, 1.2)
    m.lathe(brass, (0, 1.2, 0), [(0.26, 0), (0.28, 0.06), (0.14, 0.2), (0.12, 0.3)], 20)
    for i in range(4):
        a = math.tau * i / 4 + 0.4
        m.beam(brass, (0.34 * math.cos(a), 0.45, 0.34 * math.sin(a)), (0.25 * math.cos(a), 1.24, 0.25 * math.sin(a)), 0.035)
    m.tube(brass, [(-0.27, 1.22, 0), (-0.34, 1.5, 0), (0, 1.86, 0), (0.34, 1.5, 0), (0.27, 1.22, 0)], 0.03, 8)
    m.cyl(brass, (0.36, 0.3, 0), (0.52, 0.3, 0), 0.03, seg=8)
    m.cyl(brass, (0.52, 0.3, -0.06), (0.52, 0.3, 0.06), 0.07, seg=12)


# --- Saltline ----------------------------------------------------------------------------------------------

def cash_box():
    m = prop("CashBox", "Green", "Dark", "Gold", "Bill", bevel=0.03)
    m.box("Green", (0, 0, 0), (1.6, 0.08, 1.1))
    for s in (-1, 1):
        m.box("Green", (s * 0.77, 0.08, 0), (0.06, 0.52, 1.1))
        m.box("Green", (0, 0.08, s * 0.52), (1.48, 0.52, 0.06))
    for x, z, h in ((-0.42, 0.1, 0.34), (0.06, -0.08, 0.42), (0.5, 0.12, 0.28)):
        m.box("Bill", (x, 0.08, z), (0.4, h, 0.72))
        m.box("Paper" if "Paper" in m.batches else "Dark", (x, 0.08, z), (0.42, h + 0.01, 0.14))
    m.spot("Hinge", 0, 0.6, 0.55)
    return m


def cash_lid():
    m = prop("CashBoxLid", "Green", "Gold", "Dark", bevel=0.03)
    m.box("Green", (0, 0, -0.55), (1.64, 0.16, 1.14))
    m.box("Gold", (0, -0.1, -1.14), (0.24, 0.24, 0.05))
    m.tube("Dark", [(-0.3, 0.16, -0.55), (-0.26, 0.32, -0.55), (0.26, 0.32, -0.55), (0.3, 0.16, -0.55)], 0.04, 8)
    return m


def envelope(name="Envelope", open_=False):
    m = prop(name, "Cream", "Paper", "Bill", "Ink")
    m.box("Cream", (0, 0, 0), (1.1, 0.7, 0.05))
    if open_:
        m.prism("Paper", [(-0.55, 0.7), (0.55, 0.7), (0, 1.12)], -0.012, 0.012, "z")
        m.box("Bill", (0.06, 0.3, -0.035), (0.86, 0.62, 0.015), turn_z(3))
        m.box("Cream", (0, 0, -0.055), (1.1, 0.48, 0.02))
    else:
        m.prism("Paper", [(-0.53, 0.68), (0.53, 0.68), (0, 0.27)], -0.045, -0.026, "z")
        m.cyl("Ink", (0, 0.36, -0.045), (0, 0.36, -0.06), 0.06, seg=14)
    m.spot("Words", 0, 0.22, -0.07)
    return m


def envelope_open():
    return envelope("EnvelopeOpen", True)


def fifty():
    m = prop("FiftyDollars", "Bill", "Green", "Cream")
    sheet(m, "Bill", 1.0, 0.44, 0.02, 0.03)
    with m.hush():
        m.cyl("Cream", (0, 0.22, 0.026), (0, 0.22, 0.0), 0.13, seg=20)
        for s in (-1, 1):
            m.box("Green", (s * 0.36, 0.05, 0.0), (0.12, 0.34, 0.015))
    m.spot("Words", 0, 0.22, -0.03)
    return m


def tide_table():
    m = prop("TideTable", "Paper", "Navy", "Ink", "Red")
    sheet(m, "Paper", 1.3, 1.7, 0.02, 0.05)
    m.box("Navy", (0, 1.44, -0.005), (1.1, 0.16, 0.015))
    with m.hush():
        for r in range(7):
            for c in range(5):
                m.box("Ink", (-0.46 + c * 0.23, 0.16 + r * 0.17, 0.0), (0.13, 0.05, 0.02))
    m.tube("Red", [(0.0 + 0.13 * math.cos(math.tau * i / 16), 0.53 + 0.09 * math.sin(math.tau * i / 16), -0.012) for i in range(16)], 0.013, 6, loop=True)
    m.spot("Words", 0, 1.52, -0.02)
    return m


def boat_key():
    m = prop("BoatKey", "Gold", "Red", "White", "Steel")
    m.tube("Steel", [(0.12 * math.cos(math.tau * i / 14), 0.5 + 0.12 * math.sin(math.tau * i / 14), 0) for i in range(14)], 0.018, 6, loop=True)
    m.cyl("Gold", (0.3, 0.3, 0.03), (0.3, 0.3, -0.03), 0.14, seg=16)
    m.beam("Gold", (0.3, 0.18, 0), (0.42, -0.2, 0), 0.07, 0.04)
    for t in (0.55, 0.8):
        m.box("Gold", (0.3 + 0.12 * t + 0.06, 0.14 - 0.38 * t, 0), (0.08, 0.05, 0.04))
    m.ball("Red", (-0.24, 0.12, 0), (0.34, 0.5, 0.34), 14, 9)  # a float, so it's found if it's dropped
    m.cyl("White", (-0.24, 0.08, 0), (-0.24, 0.17, 0), 0.178, seg=16)
    return m


def frame(name, back, cut=False, wed=False):
    m = prop(name, "Brown", "Cream", "Sky", "Navy", "Ink", "Red", "White", "Sand", bevel=0.015)
    for s in (-1, 1):
        m.box("Brown", (s * 0.7, 0, 0), (0.1, 1.2, 0.09))
        m.box("Brown", (0, 0.55 + s * 0.55, 0), (1.3, 0.1, 0.09))
    m.box("Cream", (0, 0.1, 0.02), (1.3, 1.0, 0.03))
    m.box("Sky", (0, 0.42, -0.0), (1.1, 0.56, 0.012))
    m.box(back, (0, 0.2, -0.0), (1.1, 0.22, 0.012))
    folk = ((-0.3, "Navy", 0.3), (0.02, "Red", 0.26), (0.32, "Ink", 0.32)) if not wed else ((-0.16, "Ink", 0.34), (0.16, "White", 0.3))
    with m.hush():
        for i, (x, c, h) in enumerate(folk):
            m.box(c, (x, 0.24, -0.012), (0.19, h, 0.012), taper=0.8)
            if cut and i == 2:
                m.cyl("Cream", (x, 0.27 + h + 0.05, -0.008), (x, 0.27 + h + 0.05, -0.022), 0.1, seg=9)
            else:
                m.cyl("Sand", (x, 0.27 + h + 0.03, -0.008), (x, 0.27 + h + 0.03, -0.02), 0.075, seg=14)
        if wed:
            m.cyl("Red", (0.02, 0.4, -0.02), (0.02, 0.4, -0.034), 0.05, seg=10)
    return m


def cut_photo():
    return frame("CutPhoto", "Navy", cut=True)


def wedding_photo():
    return frame("WeddingPhoto", "Sand", wed=True)


def knife():
    m = prop("KitchenKnife", "Steel", "Brown", "Gold", bevel=0.015)
    m.prism("Steel", [(0, 0.24), (0, 0), (0.85, 0.04), (1.05, 0.2), (1.0, 0.24)], -0.014, 0.014, "z")
    m.box("Brown", (-0.3, 0.02, 0), (0.6, 0.17, 0.09))
    for x in (-0.45, -0.18):
        m.cyl("Gold", (x, 0.1, 0.05), (x, 0.1, -0.05), 0.026, seg=8)
    return m


def nameplate():
    m = prop("Nameplate", "Pale", "Red", "Gold", bevel=0.03)
    m.prism("Pale", [(-1.7, 0.06), (-1.55, 0), (1.55, 0), (1.7, 0.06), (1.7, 0.54), (1.55, 0.6), (-1.55, 0.6), (-1.7, 0.54)], -0.05, 0.05, "z")
    for x, y, w, h in ((-1.45, 0.02, 0.36, 0.16), (1.36, 0.4, 0.44, 0.17), (0.4, 0.51, 0.5, 0.07)):  # red paint not scraped off yet
        m.box("Red", (x, y, -0.052), (w, h, 0.02))
    for s in (-1, 1):
        m.cyl("Gold", (s * 1.58, 0.3, -0.05), (s * 1.58, 0.3, -0.075), 0.045, seg=10)
    m.spot("Words", 0, 0.3, -0.065)
    return m


def book(name, cover, w=1.2, h=1.55, t=0.26, band="Gold"):
    """A shut book standing up, its front toward -Z."""
    m = prop(name, cover, "Paper", band, "Cream", bevel=0.02)
    for s in (-1, 1):
        m.box(cover, (0, 0, s * (t / 2 - 0.02)), (w, h, 0.04))
    m.box(cover, (-w / 2 - 0.01, 0, 0), (0.05, h, t))
    m.box("Paper", (0.0, 0.04, 0), (w - 0.1, h - 0.08, t - 0.085))
    m.box("Cream", (0.03, h * 0.58, -t / 2 - 0.005), (w * 0.62, h * 0.22, 0.018))
    for y in (0.16, h - 0.24):
        m.box(band, (-w / 2 - 0.038, y, 0), (0.02, 0.07, t * 0.9))
    m.spot("Words", 0.03, h * 0.69, -t / 2 - 0.025)
    return m


def open_book(name, cover, torn=False, marked=False):
    """An open book lying flat, its top away from -Z. Pages: spots Left and Right."""
    m = prop(name, cover, "Paper", "Ink", "Red", bevel=0.0)
    for s in (-1, 1):
        m.box(cover, (s * 0.66, 0, 0), (1.28, 0.04, 1.7))
        if not (torn and s > 0):
            n = 7
            prof = [(s * (0.02 + 1.18 * i / n), 0.05 + 0.15 * math.sin(math.pi * min(1, (i / n) * 0.9 + 0.12)) ** 0.8) for i in range(n + 1)]
            m.prism("Paper", [(prof[0][0], 0.04)] + prof + [(prof[-1][0], 0.04)], -0.78, 0.78, "z")
        else:
            m.box("Paper", (0.6, 0.04, 0), (1.14, 0.06, 1.56))
            with m.hush():
                for k in range(12):
                    z = -0.75 + k * 0.13
                    m.prism("Paper", [(0.02, z), (0.02, z + 0.12), (0.1 + 0.07 * ((k * 5) % 3), z + 0.06)], 0.1, 0.17)
        with m.hush():
            if not (torn and s > 0):
                for k in range(9):
                    m.box("Ink", (s * 0.56, 0.203, 0.62 - k * 0.145), (0.62 if k % 3 else 0.46, 0.006, 0.03))
        m.spot("Left" if s < 0 else "Right", s * 0.6, 0.22, 0)
    if marked:
        m.box("Red", (0.95, 0.12, 0.6), (0.1, 0.02, 0.5))
    return m


def harbor_log():
    return book("HarborLog", "Navy")


def harbor_log_open():
    return open_book("HarborLogOpen", "Navy", torn=True)


def white_cup():
    m = prop("WhiteCup", "White", "Coffee", "Sky")
    cup(m, "White", saucer="White")
    return m


def cream_cup():
    """With cream just poured: a swirl on top."""
    m = prop("CreamCup", "White", "Coffee", "Cream", "Gold")
    cup(m, "White", saucer="White")
    m.tube("Cream", [((0.02 + 0.13 * t) * math.cos(t * 11), 0.362, (0.02 + 0.13 * t) * math.sin(t * 11)) for t in (i / 26 for i in range(27))], 0.014, 5)
    m.tube("Gold", [(0.205 * math.cos(math.tau * i / 24), 0.41, 0.205 * math.sin(math.tau * i / 24)) for i in range(24)], 0.01, 5, loop=True)
    return m


def spoon():
    m = prop("Spoon", "Steel")
    m.ball("Steel", (0, 0, 0), (0.15, 0.05, 0.22), 14, 7)
    m.beam("Steel", (0, 0.01, 0.1), (0, 0.06, 0.62), 0.035, 0.02)
    return m


def coffee_pot():
    m = prop("CoffeePot", "Steel", "Brown")
    m.lathe("Steel", (0, 0, 0), [(0.36, 0), (0.42, 0.12), (0.4, 0.5), (0.24, 0.82), (0.27, 0.92)], 26)
    m.lathe("Steel", (0, 0.92, 0), [(0.28, 0), (0.18, 0.1), (0.05, 0.13)], 22)
    m.ball("Brown", (0, 1.1, 0), 0.11, 10, 6)
    m.tube("Steel", [(-0.36, 0.28, 0), (-0.58, 0.42, 0), (-0.62, 0.72, 0), (-0.78, 0.84, 0)], 0.065, 10)
    m.tube("Brown", [(0.24, 0.82, 0), (0.56, 0.78, 0), (0.6, 0.4, 0), (0.4, 0.22, 0)], 0.05, 8)
    m.spot("Spout", -0.8, 0.84, 0)
    return m


def radio():
    m = prop("DannyRadio", "Teal", "Cream", "Dark", "Gold", bevel=0.05)
    m.box("Teal", (0, 0, 0), (1.5, 0.95, 0.5))
    m.box("Cream", (-0.32, 0.14, -0.25), (0.72, 0.68, 0.03))
    with m.hush():
        for k in range(7):
            m.box("Dark", (-0.32, 0.19 + k * 0.09, -0.268), (0.6, 0.035, 0.012))
    m.box("Cream", (0.4, 0.58, -0.25), (0.54, 0.22, 0.03))
    m.box("Dark", (0.44, 0.6, -0.27), (0.02, 0.18, 0.012))
    for x in (0.26, 0.54):
        m.cyl("Gold", (x, 0.3, -0.24), (x, 0.3, -0.32), 0.1, seg=16)
    m.tube("Dark", [(-0.6, 0.94, 0), (-0.55, 1.16, 0), (0.55, 1.16, 0), (0.6, 0.94, 0)], 0.035, 8)
    m.beam("Gold", (0.62, 0.94, 0.15), (0.92, 1.8, 0.15), 0.025)
    return m


def radio_box():
    m = prop("RadioBox", "Tag", "Teal", "Cream", "Ink", bevel=0.015)
    m.box("Tag", (0, 0, 0), (1.8, 1.2, 0.8))
    m.box("Cream", (0, 0.2, -0.4), (1.3, 0.8, 0.02))
    m.box("Teal", (0, 0.32, -0.41), (0.8, 0.46, 0.02))
    for s in (-1, 1):  # one flap up
        m.box("Tag", (s * 0.45, 1.2, 0.2 * s), (0.88, 0.03, 0.4), turn_x(14 if s > 0 else 0))
    m.spot("Words", 0, 0.88, -0.43)
    return m


def oil_can():
    m = prop("OilCan", "Red", "Gold", "Dark", bevel=0.02)
    m.lathe("Red", (0, 0, 0), [(0.36, 0), (0.38, 0.05), (0.36, 0.55), (0.12, 0.8)], 22)
    m.tube("Gold", [(0, 0.78, 0), (-0.06, 1.0, 0), (-0.5, 1.2, 0)], 0.04, 8)
    m.tube("Dark", [(0.3, 0.6, 0), (0.56, 0.66, 0), (0.56, 0.26, 0), (0.36, 0.18, 0)], 0.035, 8)
    m.spot("Spout", -0.52, 1.22, 0)
    return m


def brass_lamp():
    m = prop("BrassLamp", "Gold", "Glass", "Glow")
    lamp(m)
    return m


def drowned_lamp():
    """The Marigold's, after twelve years on the bottom."""
    m = prop("DrownedLamp", "Teal", "Glass", "Cream", "Leaf")
    lamp(m, "Teal", None)
    with m.hush():
        for i in range(12):
            a = i * 2.4
            m.ball("Cream", (0.38 * math.cos(a), 0.08 + (i % 5) * 0.09, 0.38 * math.sin(a)), 0.11, 7, 4)
        for i in range(4):
            a = i * 1.7
            m.tube("Leaf", [(0.24 * math.cos(a), 1.24, 0.24 * math.sin(a)), (0.4 * math.cos(a), 0.9, 0.4 * math.sin(a)), (0.44 * math.cos(a + 0.2), 0.5, 0.44 * math.sin(a + 0.2))], 0.03, 5)
    return m


# --- Marlow ------------------------------------------------------------------------------------------------

def tray():
    m = prop("ServingTray", "Steel", "Glass", "Honey", "Red")
    m.lathe("Steel", (0, 0, 0), [(0.92, 0), (1.05, 0.05), (1.08, 0.12), (1.0, 0.09), (0.9, 0.04)], 32)
    for i in range(5):
        a = math.tau * i / 5
        x, z = 0.6 * math.cos(a), 0.6 * math.sin(a)
        m.lathe("Glass", (x, 0.04, z), [(0.13, 0), (0.025, 0.04), (0.025, 0.26), (0.11, 0.36), (0.12, 0.66)], 14)
        m.cyl("Honey", (x, 0.42, z), (x, 0.6, z), 0.1, seg=14)
    m.box("Red", (0, 0.04, 0), (0.5, 0.05, 0.5), turn_y(20))
    return m


def cufflink():
    m = prop("Cufflink", "Gold", "Burgundy")
    m.cyl("Gold", (0, 0.2, 0), (0, 0.2, 0.08), 0.2, seg=24)
    m.cyl("Burgundy", (0, 0.2, 0.0), (0, 0.2, -0.03), 0.15, seg=24)
    m.cyl("Gold", (0, 0.2, 0.08), (0, 0.2, 0.26), 0.035, seg=8)
    m.cyl("Gold", (-0.13, 0.2, 0.28), (0.13, 0.2, 0.28), 0.045, seg=10)
    return m


def dry_bill():
    m = prop("CleaningBill", "Pink", "Ink", "White")
    sheet(m, "Pink", 0.9, 1.3, 0.02, 0.05)
    lines(m, "Ink", -0.34, 0.34, [0.2 + k * 0.12 for k in range(6)], 0.0)
    m.spot("Words", 0, 1.08, -0.02)
    return m


def old_list():
    """Folded and yellowed, the writing sloping left."""
    m = prop("RosaList", "Tag", "Ink", "Red")
    for i, (y, lean) in enumerate(((0, 12), (0.5, -12), (1.0, 12))):
        with m.at(move(0, y, 0.055 if i % 2 else -0.05) @ turn_x(lean if i % 2 == 0 else lean)):
            m.box("Tag", (0, 0, 0), (0.95, 0.51, 0.02))
            if True:
                for k in range(3):
                    for q in range(5):
                        m.box("Ink", (-0.3 + q * 0.12, 0.08 + k * 0.15, -0.013), (0.025, 0.09, 0.008), turn_z(20))
                    if i or k == 2:
                        m.box("Red", (-0.06, 0.11 + k * 0.15, -0.02), (0.66, 0.025, 0.008), turn_z(3))
    m.spot("Words", 0, 0.75, -0.09)
    return m


def bouquet():
    m = prop("Flowers", "Paper", "Leaf", "Pink", "Yellow", "Violet", "Red")
    m.lathe("Paper", (0, 0, 0), [(0.1, 0), (0.24, 0.6), (0.46, 1.2), (0.42, 1.2), (0.2, 0.6)], 14)
    m.cyl("Red", (0, 0.42, 0), (0, 0.52, 0), 0.215, 0.23, seg=14)
    m.ball("Leaf", (0, 1.16, 0), (0.86, 0.4, 0.86), 12, 6)
    for i in range(11):
        a = i * 2.4
        r = 0.06 + 0.034 * i
        x, y, z = r * math.cos(a), 1.5 - r * 0.35, r * math.sin(a)
        c = ("Pink", "Yellow", "Violet")[i % 3]
        m.ball(c, (x, y, z), (0.27, 0.19, 0.27), 10, 6)
        with m.hush():
            m.ball("Yellow" if c != "Yellow" else "Red", (x * 1.03, y + 0.08, z * 1.03), 0.09, 7, 4)
    return m


def slips():
    m = prop("VisitorSlips", "White", "Sky", "Ink", "Dark", "Red")
    for k in range(9):
        m.box(("White", "Sky")[k % 2], (0.02 * ((k * 3) % 4 - 1.5), k * 0.05, 0.02 * ((k * 5) % 3 - 1)), (1.1, 0.045, 0.7), turn_y((k * 7) % 9 - 4))
    with m.hush():
        for r in range(3):
            m.box("Ink", (-0.1, 0.446, 0.18 - r * 0.14), (0.6, 0.008, 0.035))
        m.box("Red", (0.34, 0.446, -0.14), (0.22, 0.008, 0.12), turn_y(12))
    m.box("Dark", (0, 0.44, 0.33), (0.3, 0.05, 0.12))
    m.spot("Words", 0, 0.48, 0)
    return m


def ledger():
    return book("Ledger", "Green", 1.3, 1.7, 0.34)


def ledger_open():
    return open_book("LedgerOpen", "Green", marked=True)


def page_forty():
    m = prop("PageForty", "Paper", "Ink", "Red", "Gold")
    sheet(m, "Paper", 1.3, 1.75, 0.02, 0.05)
    if True:  # (in the plain one too: it's read close up)
        for r in range(9):
            for c, w in ((-0.36, 0.4), (0.1, 0.18), (0.4, 0.2)):
                m.box("Ink", (c, 0.3 + r * 0.13, -0.006), (w * (0.7 if (r + int(c * 10)) % 3 == 0 else 1), 0.04, 0.02))
        for x in (-0.06, 0.24):
            m.box("Red", (x, 0.24, -0.008), (0.012, 1.24, 0.02))
        # the forger's mark: a tiny bird
        m.prism("Ink", [(0.36, 0.13), (0.42, 0.17), (0.5, 0.16), (0.56, 0.2), (0.52, 0.12), (0.44, 0.09)], -0.02, 0.01, "z")
    m.spot("Words", 0, 1.6, -0.02)
    m.spot("Bird", 0.46, 0.14, -0.02)
    return m


def car_keys():
    m = prop("CarKeys", "Steel", "Dark", "Burgundy")
    m.tube("Steel", [(0.13 * math.cos(math.tau * i / 14), 0.5 + 0.13 * math.sin(math.tau * i / 14), 0) for i in range(14)], 0.018, 6, loop=True)
    for x, r in ((-0.12, -16), (0.14, 14)):
        with m.at(move(x, 0.36, 0) @ turn_z(r)):
            m.box("Dark", (0, -0.2, 0), (0.18, 0.24, 0.05))
            m.box("Steel", (0, -0.56, 0), (0.07, 0.36, 0.025))
    m.box("Burgundy", (0, 0.02, 0.05), (0.2, 0.34, 0.04))
    return m


def place_setting():
    m = prop("PlaceSetting", "White", "Sky", "Steel", "Glass")
    m.lathe("White", (0, 0, 0), [(0.36, 0), (0.62, 0.07), (0.6, 0.09), (0.36, 0.03)], 28)
    m.tube("Sky", [(0.55 * math.cos(math.tau * i / 28), 0.075, 0.55 * math.sin(math.tau * i / 28)) for i in range(28)], 0.02, 5, loop=True)
    m.box("Steel", (-0.8, 0, 0), (0.05, 0.02, 0.9))
    m.box("Steel", (-0.8, 0, 0.34), (0.15, 0.022, 0.26))
    m.box("Steel", (0.8, 0, 0), (0.07, 0.02, 0.96))
    m.lathe("Glass", (0.72, 0, 0.72), [(0.14, 0), (0.17, 0.46), (0.15, 0.46), (0.12, 0.04)], 16)
    return m


def homework():
    m = open_book("Homework", "Red")
    m.mat("Pencil", rgb(248, 196, 72), "Trim", solid=False)
    with m.at(move(0.9, 0.24, -0.3) @ turn_y(28)):
        m.cyl("Pencil", (0, 0, -0.4), (0, 0, 0.4), 0.04, seg=6)
        m.cyl("Ink", (0, 0, 0.4), (0, 0, 0.5), 0.04, 0.006, seg=6)
    return m


# --- Ridgeback ---------------------------------------------------------------------------------------------

def mug(name, color):
    m = prop(name, "Coffee", "Cream")
    m.mat("Mug", color, "Paint", angle=45, solid=False)
    cup(m, "Mug", r=0.25, h=0.5)
    m.tube("Cream", [(0.249 * math.cos(math.tau * i / 24), 0.49, 0.249 * math.sin(math.tau * i / 24)) for i in range(24)], 0.014, 5, loop=True)
    m.spot("Words", 0, 0.27, -0.27)
    return m


def ada_mug():
    return mug("AdaMug", rgb(222, 96, 74))


def boone_mug():
    return mug("BooneMug", rgb(74, 112, 90))


def generator_tag():
    m = prop("GeneratorTag", "Tag", "Ink", "Iron", "Brown")
    m.prism("Tag", [(-0.6, 0), (0.6, 0), (0.6, 0.62), (0.44, 0.78), (-0.44, 0.78), (-0.6, 0.62)], -0.02, 0.02, "z")
    m.prism("Brown", [(-0.6, 0), (-0.2, 0), (-0.36, 0.1), (-0.5, 0.22), (-0.6, 0.3)], -0.028, -0.021, "z")  # scorched
    m.tube("Iron", [(0.07 * math.cos(math.tau * i / 12), 0.66 + 0.07 * math.sin(math.tau * i / 12), 0) for i in range(12)], 0.026, 6, loop=True)
    m.tube("Iron", [(0, 0.73, 0), (0.08, 0.95, 0.03), (0.02, 1.16, 0), (0.16, 1.3, 0)], 0.018, 6)
    m.spot("Words", 0.03, 0.33, -0.035)
    return m


def trail_sign():
    m = prop("TrailSign", "Brown", "Pale", "Red", bevel=0.04)
    m.box("Brown", (0, -1, 0.14), (0.42, 5.4, 0.3), turn_z(3))
    m.prism("Pale", [(-1.5, 3.0), (1.1, 3.0), (1.7, 3.4), (1.1, 3.8), (-1.5, 3.8)], -0.12, 0.0, "z")
    m.box("Red", (-1.1, 3.16, -0.13), (0.4, 0.46, 0.02))
    m.spot("Words", 0.2, 3.4, -0.14)
    return m


def pie():
    m = prop("PieSlice", "White", "Sand", "Red", "Cream")
    m.lathe("White", (0, 0, 0), [(0.36, 0), (0.6, 0.06), (0.58, 0.08), (0.36, 0.03)], 26)
    m.prism("Red", [(-0.02, -0.4), (0.36, 0.28), (-0.36, 0.28)], 0.06, 0.26)
    m.prism("Sand", [(-0.02, -0.42), (0.38, 0.3), (-0.38, 0.3)], 0.26, 0.32)
    m.cyl("Sand", (-0.4, 0.26, 0.33), (0.4, 0.26, 0.33), 0.1, seg=10)
    m.ball("Cream", (0.02, 0.4, 0.06), (0.32, 0.22, 0.32), 12, 7)
    return m


def chain():
    """Four studs of heavy chain along z, to be put end to end."""
    m = prop("HeavyChain", "Iron")
    for k in range(7):
        ring = [((0.17 * math.cos(math.tau * i / 12)), 0, 0.28 * k * 2 + (0.34 * math.sin(math.tau * i / 12)) - 1.7) for i in range(12)]
        with m.at(turn_z(90 * (k % 2))):
            m.tube("Iron", ring, 0.06, 6, loop=True)
    return m


# --- the finale --------------------------------------------------------------------------------------------

def strongbox():
    m = prop("OpenStrongbox", "Navy", "Iron", "Gold", "Burgundy", bevel=0.04)
    m.box("Navy", (0, 0, 0), (2.2, 0.12, 1.5))
    for s in (-1, 1):
        m.box("Navy", (s * 1.04, 0.12, 0), (0.12, 0.96, 1.5))
        m.box("Navy", (0, 0.12, s * 0.69), (1.96, 0.96, 0.12))
        m.box("Iron", (s * 0.7, 0.0, -0.76), (0.16, 1.08, 0.04))
        m.box("Iron", (s * 0.7, 0.0, 0.76), (0.16, 1.08, 0.04))
        m.tube("Gold", [(s * 1.1, 0.7, -0.25), (s * 1.24, 0.6, -0.22), (s * 1.24, 0.6, 0.22), (s * 1.1, 0.7, 0.25)], 0.04, 8)
    m.box("Burgundy", (0, 0.12, 0), (1.94, 0.04, 1.24))
    m.cyl("Gold", (0, 0.66, -0.74), (0, 0.66, -0.8), 0.15, seg=18)
    m.box("Iron", (0, 0.58, -0.8), (0.045, 0.13, 0.02))
    m.spot("Hinge", 0, 1.08, 0.75)
    m.spot("Cards", 0, 0.18, 0)
    return m


def strong_lid():
    m = prop("OpenStrongboxLid", "Navy", "Iron", "Gold", "Burgundy", bevel=0.04)
    m.box("Navy", (0, 0, -0.75), (2.24, 0.3, 1.54))
    for s in (-1, 1):
        m.box("Iron", (s * 0.7, 0.3, -0.75), (0.16, 0.035, 1.54))
        m.cyl("Gold", (s * 0.7 - 0.12, 0, 0), (s * 0.7 + 0.12, 0, 0), 0.06, seg=10)
    m.box("Gold", (0, -0.24, -1.54), (0.26, 0.4, 0.04))
    return m


def card(name, face, art):
    m = prop(name, *dict.fromkeys((face, "White", "Red", "Gold", "Yellow", "Pink", "Ink", "Leaf", "Glow")))
    m.box("White", (0, 0, 0.03), (0.9, 1.2, 0.015))
    m.box(face, (0, 0, 0), (0.92, 1.22, 0.02))
    with m.hush():
        if art == "cake":
            m.box("Pink", (0, 0.3, -0.02), (0.56, 0.24, 0.02))
            m.box("White", (0, 0.54, -0.02), (0.6, 0.07, 0.022))
            for x in (-0.18, 0, 0.18):
                m.box("Yellow", (x, 0.61, -0.02), (0.04, 0.18, 0.02))
                m.ball("Red", (x, 0.84, -0.02), (0.05, 0.09, 0.03), 8, 5)
        elif art == "balloons":
            for x, y, c in ((-0.18, 0.78, "Red"), (0.06, 0.9, "Yellow"), (0.24, 0.72, "Pink")):
                m.ball(c, (x, y, -0.02), (0.24, 0.3, 0.05), 12, 7)
                m.beam("Ink", (x, y - 0.15, -0.018), (0, 0.2, -0.018), 0.012)
        else:
            for i in range(6):
                a = math.tau * i / 6
                m.ball("Pink", (0.14 * math.cos(a), 0.68 + 0.14 * math.sin(a), -0.02), (0.17, 0.17, 0.04), 9, 5)
            m.ball("Yellow", (0, 0.68, -0.025), (0.14, 0.14, 0.05), 9, 5)
            m.box("Leaf", (0, 0.24, -0.018), (0.03, 0.32, 0.015))
    m.spot("Words", 0, 0.13, -0.03)
    return m


def card_a():
    return card("BirthdayCardA", "Sky", "cake")


def card_b():
    return card("BirthdayCardB", "Cream", "balloons")


def card_c():
    return card("BirthdayCardC", "Green", "flower")


def card_open():
    m = prop("BirthdayCardOpen", "White", "Cream")
    for s in (-1, 1):
        with m.at(turn_y(s * -14)):
            m.box("White", (s * 0.46, 0, 0), (0.92, 1.22, 0.025))
    m.spot("Words", 0.46, 0.62, -0.14)
    m.spot("Left", -0.46, 0.62, -0.14)
    return m


def card_stack():
    m = prop("CardStack", "Sky", "Cream", "Pink", "White", "Yellow", "Green", "Red")
    keys = ("Sky", "Cream", "Pink", "White", "Yellow", "Green")
    for k in range(22):
        m.box(keys[(k * 5) % 6], (0.015 * ((k * 7) % 5 - 2), k * 0.032, 0.012 * ((k * 3) % 5 - 2)), (1.22, 0.026, 0.92), turn_y((k * 11) % 7 - 3))
    m.box("Red", (0, 0.0, 0), (0.09, 0.725, 0.98))
    return m


def matchbook():
    m = prop("Matchbook", "Burgundy", "Yellow", "Cream", "Dark", "Red")
    m.box("Burgundy", (0, 0, 0.04), (0.6, 0.72, 0.02))
    m.box("Burgundy", (0, 0, -0.03), (0.6, 0.16, 0.02))
    m.box("Dark", (0, 0.04, -0.045), (0.56, 0.05, 0.012))
    with m.at(move(0, 0.72, 0.04) @ turn_x(38)):
        m.box("Burgundy", (0, 0, 0), (0.6, 0.7, 0.02))
    with m.hush():
        for r in range(2):
            for k in range(7):
                m.box("Cream", (-0.24 + k * 0.08, 0.1, 0.01 - r * 0.02), (0.045, 0.44, 0.014))
                m.ball("Red", (-0.24 + k * 0.08, 0.56, 0.01 - r * 0.02), (0.065, 0.09, 0.03), 7, 4)
    m.spot("Words", 0, 0.1, -0.06)
    return m


def handset():
    """A phone's handset hanging from its cord: the hook's at 0."""
    m = prop("SwingingPhone", "Dark", "Iron", bevel=0.03)
    m.tube("Iron", [(0.05 * math.cos(i * 1.1), -i * 0.035, 0.05 * math.sin(i * 1.1)) for i in range(46)], 0.016, 5)
    m.box("Dark", (0, -2.5, 0), (0.2, 0.95, 0.16))
    for y in (-2.55, -1.75):
        m.cyl("Dark", (0, y, 0.02), (0, y, -0.2), 0.2, 0.17, seg=16)
    return m


# --- the legends -------------------------------------------------------------------------------------------

def playing_card():
    m = prop("PlayingCard", "White", "Red", "Ink")
    m.box("White", (0, 0, 0), (0.62, 0.86, 0.015))
    m.prism("Red", [(-0.13, 0.43), (0, 0.6), (0.13, 0.43), (0, 0.26)], -0.014, -0.008, "z")
    m.box("Red", (0, 0.05, 0.01), (0.52, 0.76, 0.006))
    return m


def deck():
    m = prop("CardDeck", "White", "Red", "Gold")
    m.box("White", (0, 0, 0), (0.62, 0.24, 0.86))
    m.box("Red", (0, 0.24, 0), (0.62, 0.02, 0.86))
    m.box("Gold", (0, 0.26, 0), (0.3, 0.005, 0.44))
    return m


def empty_chair():
    m = prop("EmptyChair", "Burgundy", "Brown", "Gold", bevel=0.06)
    for sx in (-1, 1):
        m.box("Brown", (sx * 1.0, 0, -0.95), (0.24, 2.0, 0.24))
        m.box("Brown", (sx * 1.0, 0, 0.95), (0.24, 5.2, 0.24))
        m.box("Brown", (sx * 1.1, 2.9, -0.05), (0.28, 0.2, 2.1))
        m.box("Brown", (sx * 1.1, 2.0, -0.9), (0.2, 0.9, 0.2))
    m.box("Burgundy", (0, 1.8, 0), (2.2, 0.45, 2.1))
    m.box("Burgundy", (0, 2.7, 0.95), (1.7, 2.1, 0.26))
    m.box("Brown", (0, 4.8, 0.95), (2.3, 0.36, 0.3))
    with m.hush():
        for r in range(2):
            for k in range(3):
                m.ball("Gold", (-0.5 + k * 0.5, 3.3 + r * 0.8, 0.8), 0.1, 7, 4)
    m.spot("Seat", 0, 2.25, 0, 0)
    return m


def brake_line():
    m = prop("BrakeLine", "Dark", "Gold")
    m.tube("Dark", [(-0.9, 0.06, 0.2), (-0.5, 0.06, -0.15), (-0.1, 0.06, 0.1), (0.2, 0.08, 0.0)], 0.05, 8)
    m.tube("Dark", [(0.36, 0.08, 0.04), (0.6, 0.06, 0.2), (0.9, 0.06, 0.0)], 0.05, 8)
    m.cyl("Gold", (-1.06, 0.06, 0.32), (-0.88, 0.06, 0.18), 0.085, seg=6)
    m.cyl("Gold", (0.88, 0.06, 0.02), (1.08, 0.06, -0.12), 0.085, seg=6)
    return m


def honey_jar():
    m = prop("HoneyJar", "Honey", "Cream", "Yellow", "Glass", "Red")
    m.lathe("Honey", (0, 0, 0), [(0.3, 0), (0.36, 0.08), (0.36, 0.62), (0.28, 0.72)], 22)
    m.lathe("Cream", (0, 0.72, 0), [(0.32, 0), (0.34, 0.06), (0.34, 0.16), (0.3, 0.2)], 22)
    m.box("Cream", (0, 0.2, -0.355), (0.4, 0.32, 0.03))
    m.tube("Red", [(0.3 * math.cos(math.tau * i / 20), 0.72, 0.3 * math.sin(math.tau * i / 20)) for i in range(20)], 0.03, 6, loop=True)
    m.spot("Words", 0, 0.36, -0.38)
    return m


def hand_map():
    m = prop("HandMap", "Tag", "Ink", "Red", "Navy")
    sheet(m, "Tag", 1.9, 1.4, 0.02, 0.07)
    m.spot("Words", 0, 0.7, -0.02)
    return m


def desert_photo():
    m = prop("DesertPhoto", "White", "Sky", "Sand", "Brown", "Ink")
    m.box("White", (0, 0, 0), (1.3, 1.0, 0.025))
    m.box("Sky", (0, 0.44, -0.012), (1.14, 0.48, 0.02))
    m.box("Sand", (0, 0.08, -0.012), (1.14, 0.36, 0.02))
    m.spot("Words", 0, 0.5, -0.03)
    return m


def cork_board():
    m = prop("CorkBoard", "Wood", "Tag", "White", "Red", "Sky", "Yellow", bevel=0.03)
    m.box("Tag", (0, 0.2, 0), (5.6, 3.6, 0.14))
    for s in (-1, 1):
        m.box("Wood", (s * 2.9, 0, 0), (0.22, 4.0, 0.26))
        m.box("Wood", (0, 2 + s * 1.89, 0), (5.58, 0.22, 0.26))
    pins = [(-2.0, 3.0), (-0.4, 2.4), (1.6, 3.1), (-1.6, 1.2), (0.6, 0.9), (2.0, 1.5)]
    for i, (x, y) in enumerate(pins):
        m.box(("White", "Sky", "Yellow")[i % 3], (x, y - 0.7, -0.08), (0.9, 0.75, 0.02), turn_z((i * 5) % 9 - 4))
        m.ball("Red", (x, y - 0.06, -0.13), 0.12, 8, 5)
    for a, b in ((0, 1), (1, 2), (1, 3), (1, 4), (4, 5)):
        m.beam("Red", (pins[a][0], pins[a][1] - 0.06, -0.15), (pins[b][0], pins[b][1] - 0.06, -0.15), 0.025)
    return m


MAKERS = [cash_box, cash_lid, envelope, envelope_open, fifty, tide_table, boat_key, cut_photo, knife, nameplate, harbor_log, harbor_log_open, white_cup, cream_cup, spoon, coffee_pot, radio, radio_box,
          oil_can, brass_lamp, drowned_lamp, tray, cufflink, dry_bill, old_list, bouquet, slips, ledger, ledger_open, page_forty, car_keys, place_setting, homework, ada_mug, boone_mug, wedding_photo,
          generator_tag, trail_sign, pie, chain, strongbox, strong_lid, card_a, card_b, card_c, card_open, card_stack, matchbook, handset, playing_card, deck, empty_chair, brake_line, honey_jar, hand_map,
          desert_photo, cork_board]


class Views(dict):
    FAR = {"TrailSign": 9, "EmptyChair": 9, "CorkBoard": 9, "SwingingPhone": 5, "HeavyChain": 6, "Nameplate": 5, "OpenStrongbox": 5, "OpenStrongboxLid": 5}
    MID = {"TrailSign": 2, "EmptyChair": 2.4, "CorkBoard": 2, "SwingingPhone": -1.4}

    def get(self, name, _=None):
        d, y = self.FAR.get(name, 3.2), self.MID.get(name, 0.5)
        return [("a", (-0.45 * d, y + 0.55 * d, -0.8 * d), (0, y, 0), 50)]


if __name__ == "__main__":
    build(MAKERS, "Tales", "Things held and looked at in the tales, as plain parts.", Views(x=1))
