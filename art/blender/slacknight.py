"""Slackwater's night market, its smugglers' drain and a kettle (see Slackwater Plan.md, step 6).

    NightStallA, NightStallB  a stall on the quay: a striped awning on iron posts, or a tarpaulin on driftwood
    Night_<item>              what's on them, small and stylised, one for each thing on the phone's market
    SmugglerDrain             the mouth of an old storm drain, its grating swung open
    UmbrellaKettle            the Drowned Anchor's umbrella stand, which used to be a kettle

They face -Z, their origin at the foot. A stall's table top is 3.1 up and 3 deep (Config.Slackwater.NightMarket).

    blender --background --python art/blender/slacknight.py                      (writes SlackNight.fbx)
    blender --background --python art/blender/slacknight.py -- preview <folder> [only night_stall_a]
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from finekit import build, rgb  # noqa: E402
from kit import move, turn_x, turn_y, turn_z  # noqa: E402
from slackkit import Slack  # noqa: E402

COAL, IRON, PALE = rgb(40, 42, 50), rgb(58, 60, 70), rgb(206, 198, 180)
TEAL, PLUM, RUST = rgb(44, 104, 108), rgb(96, 62, 108), rgb(176, 88, 58)
PLANK, DRIFT = rgb(112, 80, 58), rgb(142, 128, 112)
COPPER, DULL = rgb(206, 116, 72), rgb(142, 78, 54)
WARM, STONE, MOSS = rgb(255, 208, 138), rgb(104, 106, 112), rgb(84, 104, 82)
LEN, HIGH, DEEP = 9.6, 3.1, 3.0  # a table


def thing(name, seed, **more):
    return Slack(name, COAL, PALE, seed, **more)


def lantern(m, x, y, z):
    """Hung by its ring from (x, y, z)."""
    m.tube("Iron", [(x + 0.2 * math.cos(math.tau * i / 10), y - 0.2 + 0.2 * math.sin(math.tau * i / 10), z) for i in range(10)], 0.045, 6, loop=True)
    m.lathe("Iron", (x, y - 1.6, z), [(0.03, 1.2), (0.14, 1.18), (0.46, 0.94), (0.46, 0.86), (0.03, 0.86)], 12)
    m.lathe("Iron", (x, y - 1.6, z), [(0.03, 0), (0.44, 0), (0.44, 0.14), (0.03, 0.14)], 12)
    for i in range(4):
        a = math.tau * (i + 0.5) / 4
        m.beam("Iron", (x + 0.38 * math.cos(a), y - 1.47, z + 0.38 * math.sin(a)), (x + 0.38 * math.cos(a), y - 0.73, z + 0.38 * math.sin(a)), 0.07)
    m.lathe("Lamp", (x, y - 1.46, z), [(0.03, 0), (0.27, 0.02), (0.31, 0.36), (0.27, 0.7), (0.03, 0.72)], 12)


def table(m, wood):
    """Planks on trestles with a skirt of cloth down the front."""
    n = 4
    for i in range(n):
        m.soft(wood, (0, HIGH - 0.24, -DEEP / 2 + DEEP / n * (i + 0.5)), (LEN, 0.24, DEEP / n - 0.05), 0.05)
    for s in (-1, 1):
        for z in (-0.95, 0.95):
            m.beam(wood, (s * 3.9, 0, z * 1.15), (s * 3.9, HIGH - 0.44, z * 0.6), 0.3)
        m.box(wood, (s * 3.9, HIGH - 0.46, 0), (0.3, 0.2, 2.4))
        m.box(wood, (s * 3.9, 0.95, 0), (0.2, 0.2, 2.1))
    m.box(wood, (0, 0.98, 0), (7.6, 0.18, 0.5))


def skirt(m, key, folds=16):
    """Cloth from the table's front edge, in soft folds."""
    top, z = [], -DEEP / 2 - 0.04
    n = folds * 2
    for i in range(n + 1):
        top.append((-LEN / 2 + LEN * i / n, z - (0.1 if i % 2 else 0)))
    outline = top + [(x, zz + 0.05) for x, zz in reversed(top)]
    m.prism(key, outline, 0.35, HIGH - 0.26)


def crates(m, x, z, turn=0):
    with m.at(move(x, 0, z) @ turn_y(turn)):
        m.box("Raw2", (0, 0.06, 0), (1.7, 1.3, 1.7))
        for y in (0.0, 1.16):
            for s in (-1, 1):
                m.soft("Plank", (0, y, s * 0.92), (2.0, 0.3, 0.14), 0.03)
                m.soft("Plank", (s * 0.92, y, 0), (0.14, 0.3, 1.7), 0.03)
        for sx in (-1, 1):
            for s in (-1, 1):
                m.box("Plank", (sx * 0.72, 0.3, s * 0.9), (0.26, 0.86, 0.1))


def awning(m, colors, front, back, y0, y1, w, scallop=True, n=8):
    """Stripes of cloth from the back rail down to the front one, with a cut edge hanging off it."""
    step = w / n
    for i in range(n):
        key = colors[i % len(colors)]
        a, b = -w / 2 + i * step, -w / 2 + (i + 1) * step
        t = 0.09
        mid, sag = (front + back) / 2, (y0 + y1) / 2 - 0.22
        for (za, ya), (zb, yb) in (((back, y1), (mid, sag)), ((mid, sag), (front, y0))):
            m.hexa(key, [(a, ya, za), (b, ya, za), (b, yb, zb), (a, yb, zb), (a, ya + t, za), (b, ya + t, za), (b, yb + t, zb), (a, yb + t, zb)])
        if scallop:
            r = step / 2
            c = (a + b) / 2
            m.prism(key, [(a, y0), (a, y0 - 0.35)] + [(c - r * math.cos(math.pi * k / 8), y0 - 0.35 - 0.42 * math.sin(math.pi * k / 8)) for k in range(1, 8)] + [(b, y0 - 0.35), (b, y0)], front - 0.08, front, "z")


def night_stall_a():
    m = thing("NightStallA", 611, Iron=(IRON, "Metal"), Plank=(PLANK, "Wall"), Raw2=(rgb(82, 62, 50), "Wall"), Cloth=(TEAL, "Accent"), Stripe=(PALE, "Accent"), Skirt=(COAL, "Accent"))
    table(m, "Plank")
    skirt(m, "Skirt")
    for s in (-1, 1):
        for z, y in ((-2.0, 7.55), (1.9, 9.0)):
            m.cyl("Iron", (s * 5.2, 0.16, z), (s * 5.2, y, z), 0.13, seg=10)
            m.lathe("Iron", (s * 5.2, 0, z), [(0.03, 0), (0.42, 0), (0.42, 0.1), (0.2, 0.24), (0.03, 0.24)], 12)
        m.beam("Iron", (s * 5.2, 7.45, -2.0), (s * 5.2, 8.9, 1.9), 0.14)
    m.cyl("Iron", (-5.4, 7.5, -2.0), (5.4, 7.5, -2.0), 0.11, seg=8)
    m.cyl("Iron", (-5.4, 8.95, 1.9), (5.4, 8.95, 1.9), 0.11, seg=8)
    awning(m, ("Cloth", "Stripe"), -3.0, 2.1, 7.45, 9.1, 11.4)
    m.cyl("Iron", (-5.2, 7.92, -0.6), (5.2, 7.92, -0.6), 0.07, seg=8)
    lantern(m, 0, 7.85, -0.6)
    crates(m, 6.6, 0.6, 14)
    return m


def night_stall_b():
    m = thing("NightStallB", 612, Iron=(IRON, "Metal"), Plank=(DRIFT, "Wall"), Raw2=(rgb(96, 86, 78), "Wall"), Cloth=(PLUM, "Accent"), Stripe=(RUST, "Accent"), Skirt=(rgb(58, 48, 66), "Accent"), Rope=(rgb(196, 172, 130), "Trim"))
    table(m, "Plank")
    skirt(m, "Skirt", 13)
    for s in (-1, 1):  # driftwood, leaning a little
        m.cyl("Plank", (s * 5.35, 0, -2.0), (s * 5.1, 8.3, -2.1), 0.26, 0.19, seg=9)
        m.cyl("Plank", (s * 5.35, 0, 1.9), (s * 5.1, 8.9, 1.9), 0.26, 0.19, seg=9)
        for z, y in ((-2.08, 7.7), (1.9, 8.3)):  # lashings
            for k in range(3):
                m.lathe("Rope", (s * 5.12, y + k * 0.15, z), [(0.2, 0), (0.29, 0.03), (0.29, 0.1), (0.2, 0.13)], 10)
    m.cyl("Plank", (-5.8, 7.95, -2.38), (5.8, 7.95, -2.38), 0.16, seg=9)
    m.cyl("Plank", (-5.8, 8.55, 1.6), (5.8, 8.55, 1.6), 0.16, seg=9)
    awning(m, ("Cloth",), -3.1, 2.3, 7.95, 8.75, 11.2, scallop=False, n=1)
    for x, z in ((-3.2, 0.3), (2.7, 0.6)):  # patches
        m.hexa("Stripe", [(x - 0.8, 8.32, z - 0.5), (x + 0.8, 8.32, z - 0.5), (x + 0.8, 8.5, z + 0.6), (x - 0.8, 8.5, z + 0.6),
                          (x - 0.8, 8.44, z - 0.5), (x + 0.8, 8.44, z - 0.5), (x + 0.8, 8.62, z + 0.6), (x - 0.8, 8.62, z + 0.6)])
    m.cyl("Plank", (-5.1, 7.92, -0.5), (5.1, 7.92, -0.5), 0.11, seg=8)
    lantern(m, -2.2, 7.85, -0.5)
    lantern(m, 2.2, 7.85, -0.5)
    crates(m, -6.7, 0.2, -10)
    # a barrel with a rope thrown over it
    m.lathe("Raw2", (6.6, 0, 0.6), [(0.03, 0), (0.78, 0), (0.98, 0.7), (1.0, 1.1), (0.98, 1.5), (0.78, 2.2), (0.66, 2.2), (0.66, 2.05), (0.03, 2.05)], 18)
    for y, r in ((0.32, 0.88), (1.76, 0.92)):
        m.lathe("Iron", (6.6, y, 0.6), [(r - 0.06, 0), (r + 0.05, 0.02), (r + 0.05, 0.16), (r - 0.06, 0.18)], 18)
    return m


# --- what's for sale (each about 1.7 wide) --------------------------------------------------------------------------
def night_scanner():
    m = thing("Night_scanner", 621, Case=(COAL, "Metal"), Face=(rgb(88, 92, 104), "Metal"), Screen=(rgb(96, 206, 150), "Accent"), Red=(rgb(206, 74, 66), "Accent"))
    m.soft("Case", (0, 0, 0), (1.7, 1.0, 0.8), 0.09)
    m.soft("Face", (0, 0.1, -0.41), (1.5, 0.8, 0.06), 0.02)
    m.box("Screen", (-0.28, 0.5, -0.45), (0.76, 0.28, 0.05))
    for i in range(5):
        m.box("Case", (-0.6 + i * 0.16, 0.2, -0.45), (0.09, 0.2, 0.05))
    for x, r in ((0.42, 0.17), (0.42, 0.0)):
        if r:
            m.cyl("Case", (x, 0.62, -0.43), (x, 0.62, -0.56), r, seg=12)
    m.cyl("Red", (0.42, 0.3, -0.43), (0.42, 0.3, -0.5), 0.08, seg=10)
    m.cyl("Face", (0.66, 0.98, 0.2), (0.82, 2.0, 0.2), 0.035, seg=6)
    m.tube("Case", [(-0.6, 0.98, 0), (-0.55, 1.22, 0), (0.25, 1.22, 0), (0.3, 0.98, 0)], 0.06, 6)
    return m


def night_plates():
    m = thing("Night_plates", 622, Plate=(rgb(232, 230, 220), "Metal"), Blue=(rgb(58, 92, 156), "Trim"), Yellow=(rgb(232, 184, 74), "Metal"), Dark=(COAL, "Trim"))
    for i, (key, lean) in enumerate((("Yellow", 0), ("Plate", 1))):
        with m.at(move(0.12 - i * 0.24, 0, 0.3 - i * 0.42) @ turn_z(4 - i * 8) @ turn_x(16)):
            m.soft(key, (0, 0, 0), (1.9, 0.98, 0.09), 0.03)
            m.box("Blue" if i else "Dark", (0, 0.76, -0.055), (1.6, 0.13, 0.03))
            for k in range(6):
                if k != 3:
                    m.box("Dark", (-0.66 + k * 0.265, 0.22, -0.055), (0.17, 0.42, 0.03))
    return m


def night_compartment():
    m = thing("Night_compartment", 623, Steel2=(rgb(96, 102, 116), "Metal"), Dark=(COAL, "Metal"), Brass=(rgb(206, 164, 88), "Metal"), Cash=(rgb(104, 152, 98), "Accent"))
    for s in (-1, 1):
        m.box("Steel2", (0, 0, s * 0.56), (1.8, 0.6, 0.08))
        m.box("Steel2", (s * 0.86, 0, 0), (0.08, 0.6, 1.04))
    m.box("Dark", (0, 0, 0), (1.64, 0.08, 1.04))
    for i in range(3):
        m.soft("Cash", (-0.5 + i * 0.5, 0.08, -0.08), (0.42, 0.34, 0.76), 0.04)
    with m.at(move(0, 0.62, 0.6) @ turn_x(62)):
        m.soft("Steel2", (0, 0, -0.6), (1.84, 0.1, 1.2), 0.04)
        m.cyl("Brass", (0, 0.1, -0.6), (0, 0.17, -0.6), 0.2, seg=14)
        m.box("Dark", (0, 0.17, -0.6), (0.3, 0.06, 0.07))
    return m


def night_disguise():
    m = thing("Night_disguise", 624, Felt=(rgb(70, 64, 76), "Accent"), Band=(rgb(150, 62, 66), "Accent"), Dark=(COAL, "Trim"), Nose=(rgb(226, 172, 140), "Accent"))
    m.lathe("Felt", (0, 0, 0.12), [(0.03, 0), (0.92, 0), (0.98, 0.06), (0.92, 0.12), (0.54, 0.14), (0.5, 0.66), (0.4, 0.76), (0.03, 0.7)], 22)
    m.lathe("Band", (0, 0.13, 0.12), [(0.5, 0), (0.575, 0.01), (0.565, 0.17), (0.5, 0.18)], 22)
    # the glasses, nose and all
    for s in (-1, 1):
        m.tube("Dark", [(s * 0.3 + 0.21 * math.cos(math.tau * i / 14), 0.42 + 0.19 * math.sin(math.tau * i / 14), -0.98) for i in range(14)], 0.045, 6, loop=True)
        m.beam("Dark", (s * 0.52, 0.45, -0.96), (s * 0.56, 0.4, -0.55), 0.06)
        m.soft("Dark", (s * 0.17, 0.0, -1.08), (0.34, 0.12, 0.16), 0.03)
    m.soft("Nose", (0, 0.1, -1.1), (0.2, 0.36, 0.3), 0.06)
    return m


def night_jerrycan():
    m = thing("Night_jerrycan", 625, Red=(rgb(182, 60, 50), "Metal"), Deep=(rgb(132, 42, 38), "Metal"), Dark=(COAL, "Metal"))
    m.soft("Red", (0, 0, 0), (1.2, 1.5, 0.6), 0.14)
    for s in (-1, 1):
        for d in (-1, 1):
            m.slab("Deep", [(-0.42 * d, 0.22, s * 0.32), (-0.3 * d, 0.22, s * 0.32), (0.42 * d, 1.26, s * 0.32), (0.3 * d, 1.26, s * 0.32)], 0.05 if d > 0 else 0.03)
    for z in (-0.17, 0, 0.17):
        m.tube("Deep", [(-0.42, 1.46, z), (-0.36, 1.72, z), (0.16, 1.72, z), (0.22, 1.46, z)], 0.055, 6)
    m.cyl("Dark", (0.42, 1.42, 0), (0.56, 1.72, 0), 0.15, seg=12)
    return m


def night_burner():
    m = thing("Night_burner", 626, Case=(rgb(62, 68, 86), "Metal"), Key=(rgb(196, 200, 210), "Trim"), Screen=(rgb(140, 206, 220), "Accent"), Dark=(COAL, "Trim"))
    for x, turn in ((-0.42, 16), (0.46, -14)):  # two flip phones, open
        with m.at(move(x, 0, 0) @ turn_y(turn)):
            m.soft("Case", (0, 0, -0.35), (0.62, 0.15, 0.95), 0.05)
            for r in range(4):
                for c in range(3):
                    m.box("Key", (-0.17 + c * 0.17, 0.15, -0.68 + r * 0.17), (0.12, 0.03, 0.11))
            with m.at(move(0, 0.12, 0.16) @ turn_x(-68)):
                m.soft("Case", (0, -0.02, 0.44), (0.62, 0.13, 0.88), 0.05)
                m.box("Screen", (0, 0.11, 0.46), (0.46, 0.025, 0.56))
            m.cyl("Dark", (-0.27, 0.13, 0.15), (0.27, 0.13, 0.15), 0.085, seg=10)
    return m


def night_vest():
    m = thing("Night_vest", 627, Cloth=(rgb(56, 62, 74), "Accent"), Pad=(rgb(78, 86, 100), "Accent"), Strap=(rgb(34, 36, 44), "Trim"))
    with m.at(turn_x(8)):
        m.prism("Cloth", [(-0.78, 0), (0.78, 0), (0.78, 0.95), (0.6, 1.25), (0.6, 1.65), (0.28, 1.65), (0.2, 1.3), (-0.2, 1.3), (-0.28, 1.65), (-0.6, 1.65), (-0.6, 1.25), (-0.78, 0.95)], -0.2, 0.2, "z")
        m.soft("Pad", (0, 0.52, -0.2), (1.1, 0.62, 0.16), 0.06)
        for i in range(3):
            m.soft("Pad", (-0.42 + i * 0.42, 0.08, -0.2), (0.36, 0.38, 0.2), 0.05)
            m.box("Strap", (-0.42 + i * 0.42, 0.34, -0.31), (0.3, 0.07, 0.03))
        for s in (-1, 1):
            m.box("Strap", (s * 0.44, 1.32, -0.215), (0.22, 0.12, 0.05))
    return m


def night_baton():
    m = thing("Night_baton", 628, Dark=(COAL, "Metal"), Grip=(rgb(70, 74, 88), "Trim"), Tip=(rgb(120, 200, 250), "Metal"), Stand=(PLANK, "Wall"))
    for x in (-0.5, 0.5):
        m.soft("Stand", (x, 0, 0), (0.18, 0.34, 0.5), 0.04)
    m.cyl("Grip", (-0.95, 0.44, 0), (-0.25, 0.44, 0), 0.14, seg=12)
    for i in range(4):
        m.cyl("Dark", (-0.86 + i * 0.16, 0.44, 0), (-0.8 + i * 0.16, 0.44, 0), 0.165, seg=12)
    m.cyl("Dark", (-0.25, 0.44, 0), (0.78, 0.44, 0), 0.1, seg=12)
    m.cyl("Grip", (-0.27, 0.44, 0), (-0.19, 0.44, 0), 0.21, seg=14)
    m.cyl("Tip", (0.78, 0.44, 0), (0.86, 0.44, 0), 0.12, seg=12)
    for s in (-1, 1):
        m.cyl("Tip", (0.86, 0.44, s * 0.06), (1.0, 0.44, s * 0.06), 0.025, seg=6)
    return m


def night_smoke():
    m = thing("Night_smoke", 629, Can=(rgb(96, 112, 92), "Metal"), Band=(rgb(226, 222, 206), "Trim"), Dark=(COAL, "Metal"), Ring=(rgb(206, 164, 88), "Metal"))
    for x, z, y in ((-0.5, 0.1, 0), (0.12, -0.2, 0), (0.62, 0.3, 0)):
        m.lathe("Can", (x, y, z), [(0.03, 0), (0.26, 0), (0.28, 0.04), (0.28, 0.8), (0.22, 0.88), (0.03, 0.88)], 16)
        m.lathe("Band", (x, y + 0.42, z), [(0.27, 0), (0.295, 0.01), (0.295, 0.17), (0.27, 0.18)], 16)
        m.cyl("Dark", (x, y + 0.88, z), (x, y + 1.02, z), 0.12, seg=10)
        m.beam("Dark", (x, y + 1.0, z), (x + 0.24, y + 0.72, z - 0.22), 0.06)
        m.tube("Ring", [(x - 0.2 + 0.11 * math.cos(math.tau * i / 10), y + 0.95 + 0.11 * math.sin(math.tau * i / 10), z) for i in range(10)], 0.025, 5, loop=True)
    return m


def night_spikes():
    m = thing("Night_spikes", 630, Dark=(COAL, "Metal"), Spike=(rgb(196, 200, 210), "Metal"), Tab=(rgb(232, 184, 74), "Trim"))
    n = 9
    pts = [(-0.96 + 1.92 * i / (n - 1), 0.36 if i % 2 else -0.36) for i in range(n)]
    for i in range(n - 1):  # folded like a gate
        (x0, z0), (x1, z1) = pts[i], pts[i + 1]
        m.beam("Dark", (x0, 0.08 + 0.13 * (i % 2), z0), (x1, 0.08 + 0.13 * (i % 2), z1), 0.16, 0.12)
    for x, z in pts:
        m.cyl("Tab", (x, 0.0, z), (x, 0.3, z), 0.12, seg=10)
        m.cyl("Spike", (x, 0.3, z), (x, 0.72, z), 0.08, 0.0, seg=8)
    return m


def night_emp():
    m = thing("Night_emp", 631, Dark=(COAL, "Metal"), Coil=(COPPER, "Metal"), Core=(rgb(110, 190, 250), "Metal"), Grip=(rgb(84, 88, 104), "Trim"))
    m.soft("Dark", (0, 0, 0), (1.5, 0.3, 1.1), 0.08)
    m.lathe("Core", (0, 0.3, 0), [(0.03, 0), (0.24, 0), (0.24, 0.84), (0.03, 0.84)], 14)
    for i in range(5):
        m.lathe("Coil", (0, 0.36 + i * 0.15, 0), [(0.24, 0), (0.41, 0.02), (0.41, 0.09), (0.24, 0.11)], 18)
    m.lathe("Dark", (0, 1.12, 0), [(0.03, 0), (0.5, 0), (0.5, 0.12), (0.3, 0.24), (0.03, 0.24)], 18)
    for s in (-1, 1):
        m.beam("Grip", (s * 0.6, 0.28, 0), (s * 0.6, 1.0, 0), 0.12)
        m.beam("Grip", (s * 0.6, 1.0, 0), (s * 0.44, 1.17, 0), 0.12)
        m.cyl("Coil", (s * 0.55, 0.3, -0.36), (s * 0.55, 0.38, -0.36), 0.09, seg=10)
    return m


# --- the drain and the kettle ---------------------------------------------------------------------------------------
def smuggler_drain():
    """The way through is 12 wide and 10.4 high; it runs back 16 (as SideProps' plain one does)."""
    m = thing("SmugglerDrain", 641, Stone2=(STONE, "Concrete"), Ring=(rgb(128, 128, 130), "Concrete"), Dark=(rgb(14, 16, 20), "Wall"), Iron=(IRON, "Metal"), Rust=(rgb(132, 74, 52), "Metal"),
              Moss=(MOSS, "Accent"), Glow=(rgb(120, 240, 200), "Headlight"))
    n, r, spring = 14, 6.0, 4.4
    arch = [(-r, 0.0)] + [(-r * math.cos(math.pi * i / n), spring + r * math.sin(math.pi * i / n)) for i in range(n + 1)] + [(r, 0.0)]
    # the wall it's let into, in pieces round the arch, and the barrel behind
    outer = [(-r - 1.6, 0.0)] + [(-(r + 1.6) * math.cos(math.pi * i / n), spring + (r + 1.6) * math.sin(math.pi * i / n)) for i in range(n + 1)] + [(r + 1.6, 0.0)]
    for i in range(len(arch) - 1):
        a, b, c, d = arch[i], arch[i + 1], outer[i + 1], outer[i]
        m.hexa("Stone2", [(a[0], a[1], 0.3), (b[0], b[1], 0.3), (c[0], c[1], 0.3), (d[0], d[1], 0.3), (a[0], a[1], 16), (b[0], b[1], 16), (c[0], c[1], 16), (d[0], d[1], 16)])
    # voussoirs: dressed stones, proud of the wall, a joint between each
    for i in range(n):
        a0, a1 = math.pi * (i + 0.05) / n, math.pi * (i + 0.95) / n
        o = r + (1.5 if i % 2 else 1.15)
        ring = [(-q * math.cos(t), spring + q * math.sin(t)) for q, t in ((r - 0.02, a0), (r - 0.02, a1), (o, a1), (o, a0))]
        m.hexa("Ring", [(x, y, -0.55) for x, y in ring] + [(x, y, 0.29) for x, y in ring])
    for s in (-1, 1):
        for k in range(3):
            m.soft("Ring", (s * (r + (0.72 if k % 2 else 0.58)), k * 1.46, -0.14), (1.44 if k % 2 else 1.16, 1.4, 0.84), 0.08)
        # wing walls, stepping down
        for k in range(4):
            h = 9.6 - k * 2.2
            with m.at(move(s * (8.6 + k * 2.5), 0, 0.9 - k * 0.55)):
                m.soft("Stone2", (0, 0, 0), (2.6, h, 1.9 + k * 0.02), 0.1)
                m.soft("Ring", (0, h, 0), (2.86, 0.42, 2.3 + k * 0.02), 0.08)
        m.lathe("Moss", (s * 8.4, 10.0, 1.0), [(0.03, 0.62), (0.7, 0.5), (1.05, 0.14), (1.0, 0.02), (0.03, 0.0)], 10)
        # a lamp on each side
        m.beam("Iron", (s * 7.7, 7.9, -0.1), (s * 7.7, 7.9, -1.3), 0.14)
        m.lathe("Iron", (s * 7.7, 7.55, -1.3), [(0.03, 0.42), (0.16, 0.4), (0.5, 0.1), (0.5, 0.0), (0.03, 0.0)], 12)
        m.lathe("Glow", (s * 7.7, 6.95, -1.3), [(0.03, 0), (0.22, 0.06), (0.3, 0.3), (0.22, 0.59), (0.03, 0.59)], 12)
    m.prism("Dark", [(x * 0.985, y * 0.985) for x, y in arch], 13.4, 13.6, "z")
    # the grating, swung out to one side
    with m.at(move(6.2, 0, -0.7) @ turn_y(50)):
        w = 11.4
        for i in range(8):
            x = 0.5 + i * (w - 1.0) / 7
            top = spring + math.sqrt(max(0, 5.7 ** 2 - (x - w / 2) ** 2))
            m.cyl("Rust", (x, 0.5, 0), (x, top - 0.12, 0), 0.13, seg=8)
        for y in (0.4, 3.9):
            m.box("Rust", (w / 2, y, 0), (w - 0.3, 0.36, 0.34))
        m.tube("Rust", [(w / 2 - 5.55 * math.cos(math.pi * i / n), spring + 5.7 * math.sin(math.pi * i / n), 0) for i in range(n + 1)], 0.2, 8)
        for x in (0.15, w - 0.15):
            m.box("Rust", (x, 0.2, 0), (0.36, spring, 0.36))
    return m


def umbrella_kettle():
    m = thing("UmbrellaKettle", 642, Copper=(COPPER, "Metal"), Dull=(DULL, "Metal"), Dark=(COAL, "Trim"), Teal=(TEAL, "Accent"), Plum=(PLUM, "Accent"), Red=(rgb(166, 58, 56), "Accent"), Wood2=(rgb(128, 86, 56), "Wall"))
    m.lathe("Copper", (0, 0, 0), [(0.03, 0.12), (0.8, 0.12), (1.02, 0.36), (1.1, 0.86), (0.98, 1.4), (0.66, 1.78), (0.58, 1.8), (0.58, 1.68), (0.86, 1.34), (0.03, 0.3)], 28)
    m.lathe("Dull", (0, 0, 0), [(0.03, 0), (0.86, 0), (0.86, 0.11), (0.03, 0.11)], 24)
    m.lathe("Dull", (0, 1.77, 0), [(0.57, 0), (0.7, 0.02), (0.7, 0.13), (0.57, 0.15)], 24)
    m.tube("Copper", [(1.02, 0.72, 0), (1.36, 0.9, 0), (1.5, 1.24, 0), (1.6, 1.62, 0), (1.82, 1.72, 0)], 0.15, 10)
    m.tube("Dull", [(0, 1.5, 0.9), (0, 2.1, 1.02), (0, 2.6, 0.7), (0, 2.76, 0), (0, 2.6, -0.7), (0, 2.1, -1.02), (0, 1.5, -0.9)], 0.07, 8)
    m.cyl("Dark", (0, 2.76, -0.42), (0, 2.76, 0.42), 0.13, seg=10)
    for key, a, lean in (("Teal", 20, 13), ("Plum", 150, 15), ("Red", 265, 11)):
        with m.at(move(0, 0.4, 0) @ turn_y(a) @ turn_z(-lean)):
            m.lathe(key, (0.12, 0, 0), [(0.02, 0), (0.05, 0.05), (0.15, 1.5), (0.17, 2.3), (0.1, 2.7), (0.03, 2.74)], 10)
            m.tube("Wood2", [(0.12, 2.7, 0), (0.12, 3.3, 0), (0.18, 3.46, 0), (0.32, 3.5, 0), (0.43, 3.4, 0), (0.45, 3.26, 0)], 0.055, 7)
    return m


ITEMS = [night_scanner, night_plates, night_compartment, night_disguise, night_jerrycan, night_burner, night_vest, night_baton, night_smoke, night_spikes, night_emp]
MAKERS = [night_stall_a, night_stall_b, *ITEMS, smuggler_drain, umbrella_kettle]
VIEWS = {"NightStallA": [("a", (-13, 9, -17), (0, 4, 0), 34)], "NightStallB": [("a", (13, 8, -17), (0, 4, 0), 34)],
         "SmugglerDrain": [("a", (-20, 11, -28), (0, 5, 2), 34)], "UmbrellaKettle": [("a", (3.5, 4.5, -6.5), (0, 1.8, 0), 40)]}
for one in ITEMS:
    VIEWS["Night_" + one.__name__[6:]] = [("a", (-2.6, 2.6, -4), (0, 0.6, 0), 44)]

if __name__ == "__main__":
    build(MAKERS, "SlackNight", VIEWS)
