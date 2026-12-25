"""What Dead Reckoning Arms sells that gear.py doesn't make: the revolver, the double-barrel, the compact
SMG and the lever-action, and the shooting range behind the shop with its targets. Same family as gear.py
(dark metal, soft edges, an amber stripe) and laid out the same way: from the middle of the tool's handle,
front toward -Z. Made-up designs.

What's called Slide... moves (client: ShootingAnimation): the revolver's cylinder turns, the double-barrel's
barrels drop open, the lever-action's lever swings. Its part in GearTools sits where it turns about.

    blender --background --python art/blender/arms.py                  # export art/export/bundles/Arms.*
    blender --background --python art/blender/arms.py -- preview <dir> # and render them
"""

import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402
from gear import AMBER, BRASS, DARK, LIGHT, METAL, STEEL, WOOD, WOOD_DARK, block, bolts, guard, mats, rod, side, strap, trigger  # noqa: E402
from kit import Model, move, place, rgb, turn_x, turn_y  # noqa: E402
from slackkit import Slack  # noqa: E402

SLATE = rgb(70, 86, 104)
WALNUT = rgb(120, 70, 44)
OILED = rgb(156, 98, 54)


def revolver():
    m = Model("Revolver")
    mats(m, Body=(METAL, "Metal", 0.03), Dark=(DARK, "Dark", 0.018), Wood=(WALNUT, "Teak", 0.045), Slide=(LIGHT, "Metal", 0.0),
         SlideDark=(DARK, "Dark", 0.0), Stripe=(AMBER, "Accent", 0.0), Steel=(STEEL, "Metal", 0.0), Brass=(BRASS, "Metal", 0.0))
    # the frame: a window for the cylinder, closed over the top
    side(m, "Body", [(-0.62, -0.18), (-0.62, 0.62), (-0.45, 0.62), (-0.45, -0.1), (0.3, -0.1), (0.3, 0.52), (-0.45, 0.52), (-0.45, 0.62), (0.42, 0.62), (0.62, 0.4), (0.7, 0.1),
                     (0.86, 0.0), (0.84, -0.1), (0.68, -0.2), (0.6, -0.4), (0.3, -0.2)], 0.3)
    # the grip, swept back with a flared butt
    side(m, "Wood", [(0.4, -0.14), (0.74, -0.08), (0.8, -0.3), (0.94, -0.62), (1.16, -0.98), (1.2, -1.2), (0.78, -1.3), (0.7, -1.02), (0.56, -0.66), (0.42, -0.4)], 0.38)
    side(m, "Dark", [(0.78, -1.24), (1.21, -1.14), (1.23, -1.24), (0.79, -1.35)], 0.42)
    for s in (-1, 1):
        m.cyl("Brass", (s * 0.17, -0.62, 0.77), (s * 0.215, -0.62, 0.77), 0.085, seg=18)
    guard(m, "Dark", -0.3, 0.38, -0.16, -0.54)
    trigger(m, "Steel", 0.08, -0.14)
    # the hammer
    strap(m, "Steel", [(0.56, 0.36), (0.72, 0.56), (0.92, 0.66)], 0.1, 0.12)
    # a long barrel with a rib over it and a rod under it
    rod(m, "Body", (0, 0.4, -0.58), [(0.2, 0), (0.2, 0.18), (0.155, 0.26), (0.145, 1.5), (0.17, 1.54), (0.17, 1.72), (0.1, 1.73), (0.1, 1.5)], 22)
    side(m, "Body", [(-0.6, 0.5), (-0.6, 0.62), (-2.16, 0.62), (-2.2, 0.56), (-2.2, 0.5)], 0.11)
    rod(m, "Dark", (0, 0.13, -0.58), [(0.1, 0), (0.1, 0.8), (0.065, 0.84), (0.065, 1.0), (0.085, 1.02), (0.085, 1.1), (0.04, 1.14)], 14)
    for i in range(4):
        z = -0.92 - i * 0.28
        block(m, "Dark", (0, 0.632, z), (0.075, 0.03, 0.14))
    side(m, "Stripe", [(-2.02, 0.6), (-2.12, 0.6), (-2.12, 0.76), (-2.06, 0.76)], 0.07)
    for s in (-1, 1):
        side(m, "Stripe", [(-0.61, 0.5), (-0.61, 0.58), (0.36, 0.58), (0.44, 0.5)], 0.05, s * 0.14)
        block(m, "Dark", (s * 0.08, 0.65, 0.3), (0.08, 0.1, 0.12))
    bolts(m, "Steel", 0.15, [(0.5, 0.12), (-0.53, -0.04), (0.2, -0.15)], 0.042)
    # the cylinder: six chambers, fluted between them
    n, prof = 48, []
    for i in range(n):
        a = math.tau * i / n
        k = abs(math.cos(3 * a))
        r = 0.325 - 0.055 * max(0.0, k - 0.72) / 0.28
        prof.append((r * math.cos(a), 0.21 + r * math.sin(a)))
    m.prism("Slide", prof, -0.41, 0.02, "z")
    m.cyl("Slide", (0, 0.21, 0.02), (0, 0.21, 0.26), 0.325, seg=36)
    for i in range(6):
        a = math.tau * (i + 0.5) / 6
        x, y = 0.2 * math.cos(a), 0.21 + 0.2 * math.sin(a)
        m.cyl("SlideDark", (x, y, -0.425), (x, y, -0.4), 0.075, seg=14)
        a2 = a
        x, y = 0.318 * math.cos(a2), 0.21 + 0.318 * math.sin(a2)
        m.cyl("SlideDark", (x, y, 0.12), (x * 1.06, 0.21 + (y - 0.21) * 1.06, 0.12), 0.035, seg=8)
    return m


def double():
    m = Model("DoubleBarrel")
    mats(m, Body=(LIGHT, "Metal", 0.035), Dark=(DARK, "Dark", 0.02), Wood=(WALNUT, "Teak", 0.05), Slide=(DARK, "Dark", 0.0), SlideWood=(WALNUT, "Teak", 0.04),
         SlideStripe=(AMBER, "Accent", 0.0), Brass=(BRASS, "Metal", 0.0), Steel=(STEEL, "Metal", 0.0), Stripe=(AMBER, "Accent", 0.0))
    # the action, scooped at the back
    side(m, "Body", [(-0.72, -0.3), (-0.72, -0.08), (-0.22, -0.04), (-0.22, 0.36), (0.1, 0.36), (0.42, 0.26), (0.8, 0.1), (0.84, -0.14), (0.6, -0.26), (-0.5, -0.32)], 0.52)
    # stock
    side(m, "Wood", [(0.62, 0.17), (0.94, 0.05), (1.26, 0.0), (2.12, 0.04), (2.18, -0.78), (1.72, -0.62), (1.28, -0.38), (1.1, -0.46), (1.14, -0.78), (1.1, -1.06), (0.78, -1.06), (0.66, -0.7), (0.5, -0.28), (0.62, -0.2)], 0.34)
    side(m, "Dark", [(2.08, 0.07), (2.27, 0.05), (2.33, -0.36), (2.3, -0.82), (2.14, -0.82)], 0.39)
    guard(m, "Dark", -0.16, 0.56, -0.26, -0.62)
    trigger(m, "Steel", 0.12, -0.28)
    trigger(m, "Steel", 0.32, -0.28)
    # two hammers, the opening lever, and a little brass on the sides
    for s in (-1, 1):
        strap(m, "Steel", [(0.16, 0.3), (0.3, 0.5), (0.48, 0.58)], 0.09, 0.09, s * 0.14)
        m.cyl("Brass", (s * 0.24, 0.06, 0.12), (s * 0.285, 0.06, 0.12), 0.15, seg=24)
        m.cyl("Body", (s * 0.28, 0.06, 0.12), (s * 0.297, 0.06, 0.12), 0.09, seg=20)
        side(m, "Stripe", [(-0.62, -0.24), (-0.56, -0.15), (-0.1, -0.12), (-0.16, -0.21)], 0.05, s * 0.25)
    strap(m, "Steel", [(0.3, 0.33), (0.62, 0.27), (0.76, 0.26)], 0.07, 0.14)
    # the barrels
    for s in (-1, 1):
        rod(m, "Slide", (s * 0.155, 0.18, -0.24), [(0.175, 0), (0.175, 0.5), (0.15, 0.7), (0.143, 2.62), (0.165, 2.65), (0.165, 2.8), (0.105, 2.81), (0.105, 2.55)], 22)
    side(m, "Slide", [(-0.3, 0.2), (-0.3, 0.36), (-3.0, 0.32), (-3.0, 0.2)], 0.1)
    side(m, "Slide", [(-0.24, -0.02), (-0.24, 0.14), (-0.7, 0.14), (-0.7, -0.04)], 0.34)
    m.cyl("SlideStripe", (0, 0.3, -2.92), (0, 0.42, -2.92), 0.05, seg=12)
    # fore-end under them
    side(m, "SlideWood", [(-0.76, 0.1), (-0.76, -0.16), (-1.0, -0.22), (-1.86, -0.12), (-2.0, 0.0), (-1.96, 0.1)], 0.46)
    for z in (-1.12, -1.6):
        side(m, "Slide", [(z - 0.05, 0.1), (z - 0.05, -0.22), (z + 0.05, -0.225), (z + 0.05, 0.1)], 0.48)
    bolts(m, "Steel", 0.26, [(-0.6, -0.2), (0.64, -0.06)], 0.05)
    return m


def smg():
    m = Model("Smg")
    mats(m, Body=(SLATE, "Trim", 0.04), Dark=(DARK, "Dark", 0.025), Metal=(METAL, "Metal", 0.0), Mag=(DARK, "Dark", 0.03), Stripe=(AMBER, "Accent", 0.0),
         Steel=(STEEL, "Metal", 0.0), Slide=(STEEL, "Metal", 0.02))
    # upper and lower
    side(m, "Body", [(-1.12, 0.0), (-1.12, 0.34), (-1.02, 0.42), (0.9, 0.42), (1.0, 0.32), (1.0, 0.0)], 0.42)
    side(m, "Dark", [(-0.98, 0.02), (0.92, 0.02), (0.98, -0.08), (0.84, -0.22), (0.36, -0.24), (-0.24, -0.24), (-0.3, -0.4), (-0.78, -0.4), (-0.86, -0.18)], 0.36)
    # grip, with a finger swell
    side(m, "Dark", [(0.36, -0.2), (0.78, -0.2), (0.84, -0.46), (0.98, -0.98), (0.92, -1.08), (0.6, -1.08), (0.54, -0.86), (0.58, -0.7), (0.46, -0.5)], 0.32)
    for i in range(4):
        block(m, "Body", (0, -0.5 - i * 0.13, 0.7 + i * 0.035), (0.35, 0.04, 0.24), turn_x(-14))
    guard(m, "Dark", -0.18, 0.42, -0.22, -0.56)
    trigger(m, "Steel", 0.14, -0.24)
    # a straight stick of a magazine
    side(m, "Mag", [(-0.72, -0.3), (-0.32, -0.3), (-0.4, -1.42), (-0.8, -1.38)], 0.25)
    side(m, "Mag", [(-0.84, -1.34), (-0.36, -1.39), (-0.37, -1.52), (-0.85, -1.47)], 0.31)
    for i in range(3):
        for s in (-1, 1):
            m.cyl("Steel", (s * 0.115, -0.62 - i * 0.24, -0.575 - i * 0.017), (s * 0.135, -0.62 - i * 0.24, -0.575 - i * 0.017), 0.05, seg=12)
    # barrel shroud: drilled, with a stop at the end so fingers stay behind it
    rod(m, "Metal", (0, 0.2, -1.1), [(0.17, 0), (0.17, 0.72), (0.12, 0.76)], 20)
    for i in range(3):
        for a in range(6):
            b = math.tau * (a + 0.5) / 6
            z = -1.26 - i * 0.2
            m.cyl("Dark", (0.15 * math.cos(b), 0.2 + 0.15 * math.sin(b), z), (0.178 * math.cos(b), 0.2 + 0.178 * math.sin(b), z), 0.055, seg=10)
    rod(m, "Dark", (0, 0.2, -1.8), [(0.11, 0), (0.11, 0.1), (0.15, 0.12), (0.15, 0.36), (0.08, 0.37), (0.08, 0.2)], 18)
    side(m, "Dark", [(-1.02, -0.02), (-1.16, -0.32), (-1.3, -0.34), (-1.24, 0.04)], 0.2)
    # sights and a rail
    for i in range(8):
        block(m, "Dark", (0, 0.45, -0.72 + i * 0.17), (0.2, 0.09, 0.09))
    strap(m, "Dark", [(-1.0, 0.4), (-0.96, 0.66)], 0.09, 0.09)
    block(m, "Stripe", (0, 0.68, -0.955), (0.05, 0.08, 0.07))
    for s in (-1, 1):
        block(m, "Dark", (s * 0.08, 0.56, 0.78), (0.07, 0.2, 0.12))
        side(m, "Stripe", [(-0.24, 0.13), (-0.14, 0.24), (0.84, 0.24), (0.74, 0.13)], 0.06, s * 0.196)
    # a wire stock, folded out
    for s in (-1, 1):
        m.tube("Steel", [(s * 0.13, 0.22, 0.95), (s * 0.13, 0.22, 1.7), (s * 0.13, 0.14, 1.86), (s * 0.13, -0.42, 1.98)], 0.042, 10)
    side(m, "Dark", [(1.88, -0.3), (2.02, -0.3), (2.06, -0.56), (1.92, -0.56)], 0.36)
    side(m, "Dark", [(1.76, 0.24), (1.9, 0.2), (1.94, 0.02), (1.82, 0.04)], 0.36)
    block(m, "Dark", (0, 0.2, 1.0), (0.36, 0.26, 0.14))
    block(m, "Dark", (0.185, 0.28, -0.36), (0.09, 0.13, 0.5))
    bolts(m, "Steel", 0.18, [(0.82, -0.1), (-0.2, -0.1)], 0.045)
    # the cocking handle, on the left, forward
    m.cyl("Slide", (-0.18, 0.3, -0.86), (-0.36, 0.3, -0.86), 0.045, seg=12)
    m.cyl("Slide", (-0.33, 0.3, -0.86), (-0.44, 0.3, -0.86), 0.08, seg=14)
    return m


def lever():
    m = Model("Lever")
    mats(m, Body=(LIGHT, "Metal", 0.03), Dark=(DARK, "Dark", 0.02), Wood=(OILED, "Teak", 0.045), Brass=(BRASS, "Metal", 0.0), Stripe=(AMBER, "Accent", 0.0),
         Steel=(STEEL, "Metal", 0.0), Slide=(LIGHT, "Metal", 0.02))
    # receiver: slab-sided, with a brass loading gate
    side(m, "Body", [(-0.88, -0.24), (-0.88, 0.28), (-0.8, 0.34), (0.5, 0.34), (0.78, 0.18), (0.86, -0.06), (0.8, -0.24)], 0.36)
    side(m, "Brass", [(-0.34 + (0.08 if math.cos(a) > 0 else -0.08) + 0.13 * math.cos(a), -0.06 + 0.13 * math.sin(a)) for a in (math.tau * (k + 0.5) / 20 for k in range(20))], 0.05, 0.178)
    block(m, "Dark", (0.01, 0.335, -0.1), (0.2, 0.05, 0.62))
    strap(m, "Steel", [(0.6, 0.24), (0.74, 0.44), (0.92, 0.5)], 0.1, 0.11)
    # a straight stock, brass at the butt
    side(m, "Wood", [(0.76, 0.16), (1.0, 0.05), (1.3, 0.0), (2.4, 0.0), (2.44, -0.76), (1.9, -0.62), (1.3, -0.38), (0.94, -0.26), (0.76, -0.22)], 0.32)
    side(m, "Brass", [(2.36, 0.04), (2.5, 0.03), (2.53, -0.3), (2.54, -0.81), (2.38, -0.79)], 0.35)
    trigger(m, "Steel", 0.34, -0.24)
    # fore-end, bands, barrel over its tube
    side(m, "Wood", [(-0.86, 0.06), (-0.86, -0.27), (-1.06, -0.31), (-2.2, -0.26), (-2.3, -0.2), (-2.3, 0.06)], 0.36)
    rod(m, "Dark", (0, 0.17, -0.86), [(0.16, 0), (0.16, 0.2), (0.125, 0.3), (0.11, 3.06), (0.135, 3.08), (0.135, 3.2), (0.075, 3.21), (0.075, 3.0)], 20)
    rod(m, "Body", (0, -0.1, -2.2), [(0.105, 0), (0.105, 1.52), (0.125, 1.54), (0.125, 1.66), (0.06, 1.7)], 16)
    for z in (-2.24, -3.5):
        side(m, "Brass" if z > -3 else "Dark", [(z - 0.07, 0.3), (z - 0.07, -0.28 if z > -3 else -0.22), (z + 0.07, -0.28 if z > -3 else -0.22), (z + 0.07, 0.3)], 0.385 if z > -3 else 0.29)
    # sights and stripe
    m.cyl("Stripe", (0, 0.27, -3.9), (0, 0.44, -3.9), 0.045, seg=12)
    for s in (-1, 1):
        block(m, "Dark", (s * 0.075, 0.37, -1.16), (0.07, 0.14, 0.1))
        side(m, "Stripe", [(-0.74, 0.17), (-0.65, 0.26), (0.42, 0.26), (0.33, 0.17)], 0.05, s * 0.166)
    bolts(m, "Steel", 0.18, [(0.6, 0.0), (0.62, -0.17), (-0.74, -0.14)], 0.045)
    # the lever: a plate under the receiver and a big loop for the hand
    side(m, "Slide", [(-0.24, -0.2), (-0.24, -0.33), (0.84, -0.33), (0.84, -0.2)], 0.15)
    loop = [(0, -0.3, 0.02), (0, -0.52, 0.06), (0, -0.62, 0.2), (0, -0.6, 0.42), (0, -0.52, 0.56), (0, -0.6, 0.7), (0, -0.82, 0.86), (0, -0.94, 1.06), (0, -0.9, 1.26), (0, -0.74, 1.34), (0, -0.56, 1.24), (0, -0.4, 0.98), (0, -0.3, 0.78)]
    m.tube("Slide", loop, 0.052, 12)
    return m


# --- the range ------------------------------------------------------------------------------------------
RANGE_W, RANGE_D = 44, 104
LANES = (-15, -5, 5, 15)


def gun_range():
    """Behind the gun shop: four lanes under a tin roof by the street, timber walls down both sides and a
    bank of earth and tires at the far end. You come in at -Z and shoot toward +Z."""
    m = Slack("GunRange", rgb(66, 66, 74), rgb(150, 126, 88), 71, Neon=(AMBER, "Headlight", 180), Dirt=(rgb(104, 88, 72), "Wall"), Gravel=(rgb(98, 96, 98), "Concrete"),
              Tire=(rgb(40, 41, 48), "Tire"), Line=(rgb(236, 230, 214), "Trim"), Mat=(rgb(120, 44, 48), "Wall"))
    w, d = RANGE_W, RANGE_D
    z0, z1 = -d / 2, d / 2
    rng = m.rng
    # ground: concrete under the roof, gravel beyond
    m.box("Plinth", (0, 0, z0 + 11), (w - 0.6, 0.35, 21.6))
    m.box("Gravel", (0, 0, z0 + 22 + (d - 22) / 2), (w - 0.6, 0.2, d - 22.2))
    # side walls: posts, sleepers laid between them, a cap
    for s in (-1, 1):
        x = s * (w / 2 - 0.7)
        n = 9
        for i in range(n + 1):
            m.box("Frame", (x, 0, z0 + 0.9 + i * (d - 1.8) / n), (1.3, 11.4 if i > 1 else 10.6, 1.3))
        run = (d - 1.8) / n
        for i in range(n):
            zc = z0 + 0.9 + (i + 0.5) * run
            for k in range(8):
                m.soft("Wood" if (i + k) % 3 else "Under", (x, 0.2 + k * 1.32, zc), (0.8, 1.24, run - 1.4), 0.09)
        m.box("Trim", (x, 11.4, 6), (1.7, 0.4, d - 26))
    # the back: earth heaped against a sleeper wall, tires along its foot
    m.box("Under", (0, 0, z1 - 0.9), (w - 2.8, 13, 1.4))
    m.prism("Dirt", [(z1 - 1.5, 0.1), (z1 - 1.5, 10.4), (z1 - 4.0, 9.8), (z1 - 9.0, 4.6), (z1 - 12.5, 1.0), (z1 - 13.6, 0.1)], -w / 2 + 1.5, w / 2 - 1.5, "x")
    for i in range(15):
        with m.at(move(-19.6 + i * 2.8, 0.2, z1 - 14.2 + rng.uniform(-0.2, 0.2)) @ turn_y(rng.uniform(0, 90))):
            for k in range(2 if i % 4 else 3):
                m.lathe("Tire", (rng.uniform(-0.12, 0.12), k * 0.86, 0), [(0.75, 0.0), (1.2, 0.0), (1.34, 0.14), (1.34, 0.68), (1.2, 0.82), (0.75, 0.82)], 18, closed=False)
                m.lathe("Tire", (0, k * 0.86, 0), [(0.76, 0.05), (0.7, 0.4), (0.76, 0.77)], 18, closed=False)
    # the roof over the firing line
    front, back = z0 + 1.6, z0 + 21
    for x in (-20.6, -10, 0, 10, 20.6):
        for z in (front, back):
            if x == 0 and z == front:  # (the way in)
                continue
            m.box("Frame", (x, 0, z), (0.8, 12.2 if z == front else 10.8, 0.8))
        m.beam("Frame", (x, 12.4, front - 1.4), (x, 10.8, back + 1.4), 0.6, 0.7)
    ang = math.degrees(math.atan2(1.6, back - front + 2.8))
    with m.at(move(0, 11.95, (front + back) / 2) @ turn_x(ang)):
        m.box("RoofUnits", (0, 0, 0), (w + 1.2, 0.3, back - front + 4.6))
        for i in range(23):
            m.box("RoofUnits", (-w / 2 + i * w / 22, 0.3, 0), (0.35, 0.28, back - front + 4.6))
    # the lanes: a bench each, boards between them, a mat to stand on, a lamp over it
    zb = z0 + 17
    for x in LANES:
        m.box("Wood", (x, 2.9, zb), (8.2, 0.4, 2.2))
        for s in (-1, 1):
            m.box("Frame", (x + s * 3.8, 0.3, zb), (0.4, 2.6, 1.9))
        m.box("Mat", (x, 0.35, zb - 5.2), (5.4, 0.12, 4.4))
        for s in (-1, 1):
            m.box("Line", (x + s * 2.45, 0.44, zb - 5.2), (0.18, 0.05, 4.0))
        m.cyl("Frame", (x, 10.2, zb - 4), (x, 11.6, zb - 4), 0.06, seg=6)
        m.lathe("Frame", (x, 9.4, zb - 4), [(1.2, 0), (1.1, 0.22), (0.35, 0.8), (0.15, 1.0), (0.1, 0.95), (0.3, 0.7), (1.05, 0.12)], 16, closed=False)
        m.ball("Lamp", (x, 9.66, zb - 4), 0.36, 10)
        # a box of rounds and a pair of ear defenders
        m.soft("Raw", (x + 2.6, 3.3, zb + 0.1), (1.3, 0.6, 0.9), 0.05)
        m.tube("Mat", [(x - 2.9, 3.4, zb), (x - 2.85, 3.95, zb), (x - 2.4, 4.2, zb), (x - 1.95, 3.95, zb), (x - 1.9, 3.4, zb)], 0.09, 8)
        for s in (-1, 1):
            m.ball("Mat", (x - 2.4 + s * 0.52, 3.55, zb), 0.27, 10)
    for x in (-20.2, -10, 0, 10, 20.2):
        m.box("Body", (x, 0.3, zb - 1.6), (0.45, 7.6, 7.4))
        m.box("Trim", (x, 7.9, zb - 1.6), (0.7, 0.35, 7.7))
    # distances, painted across the ground, with a post at each side
    for k, z in enumerate((zb + 20, zb + 42, zb + 66)):
        m.box("Line", (0, 0.2, z + 2.4), (w - 4.5, 0.05, 0.35))
        for s in (-1, 1):
            m.box("Frame", (s * 19.7, 0.2, z + 2.4), (0.4, 4.4, 0.4))
            m.box("Trim", (s * 19.4, 4.2, z + 2.2), (1.9, 1.5, 0.2))
            for j in range(k + 1):  # one, two or three marks
                m.box("Neon", (s * 19.4 + (j - k / 2) * 0.5, 4.5, z + 2.06), (0.24, 0.9, 0.1))
    # the way in: a gap in a low front wall, the name goes over it
    for s in (-1, 1):
        m.box("Body", (s * 14, 0, z0 + 0.6), (15.2, 4.6, 0.9))
        m.box("Trim", (s * 14, 4.6, z0 + 0.6), (15.6, 0.4, 1.3))
    m.beam("Frame", (-20.6, 12.0, front), (20.6, 12.0, front), 0.6, 0.6)
    m.box("Frame", (0, 12.4, z0 - 0.2), (26, 3.6, 0.5))
    m.box("Trim", (0, 12.1, z0 - 0.25), (26.6, 0.3, 0.8))
    m.box("Trim", (0, 16.0, z0 - 0.25), (26.6, 0.3, 0.8))
    for s in (-1, 1):
        m.beam("Frame", (s * 11, 11.8, z0 + 1.6), (s * 11, 15.4, z0 + 0.1), 0.35)
    return m


def range_target():
    """A steel plate on a stand: rings, and an edge that shows up against the earth."""
    m = Slack("RangeTarget", rgb(214, 208, 196), rgb(150, 126, 88), 72, Red=(rgb(196, 62, 54), "Paint"), White=(rgb(238, 232, 220), "Paint"), Dark=(rgb(48, 50, 58), "Metal"))
    m.box("Dark", (0, 0, 0), (3.0, 0.35, 0.5))
    m.box("Dark", (0, 0, 0.6), (0.5, 0.35, 2.4))
    m.box("Dark", (0, 0.3, 0.25), (0.35, 2.6, 0.35))
    m.beam("Dark", (0, 0.3, 1.6), (0, 2.2, 0.35), 0.22)
    # a round plate over a wide one, like a head on shoulders without being anyone
    body = [(-1.25, 2.3), (-1.45, 3.0), (-1.45, 4.5), (-1.1, 5.1), (1.1, 5.1), (1.45, 4.5), (1.45, 3.0), (1.25, 2.3)]
    m.prism("White", body, -0.1, 0.1, "z")
    m.cyl("White", (0, 5.95, -0.1), (0, 5.95, 0.1), 0.86, seg=30)
    m.box("Dark", (0, 2.4, 0.2), (0.45, 3.9, 0.2))
    for r0, r1, key in ((1.12, 0.86, "Red"), (0.6, 0.34, "Red")):
        ring(m, key, (0, 3.75), r0, r1)
    m.cyl("Red", (0, 3.75, -0.15), (0, 3.75, -0.08), 0.16, seg=20)
    ring(m, "Red", (0, 5.95), 0.56, 0.36)
    m.cyl("Red", (0, 5.95, -0.15), (0, 5.95, -0.08), 0.14, seg=18)
    return m


def ring(m, key, at, outer, inner, n=30):
    """A flat ring on the front of a plate."""
    for i in range(n):
        a, b = math.tau * i / n, math.tau * (i + 1) / n
        quad = [(at[0] + r * math.cos(t), at[1] + r * math.sin(t)) for r, t in ((outer, a), (outer, b), (inner, b), (inner, a))]
        m.sheet(key, [(x, y, -0.135) for x, y in quad], (0, 0, -1))


GUNS = [revolver, double, smg, lever]
MODELS = GUNS + [gun_range, range_target]


def main():
    kit.style.reset_scene()
    roots = [make().finish() for make in MODELS]
    if "preview" in sys.argv:
        out = sys.argv[sys.argv.index("preview") + 1]
        views = {"Revolver": 5.6, "DoubleBarrel": 8.4, "Smg": 6.8, "Lever": 9.6}
        for i, r in enumerate(roots):
            place(r, i * 200, 3 if r.name in views else 0, 0)
        for i, r in enumerate(roots):
            x = i * 200
            if r.name in views:
                d, mid = views[r.name], -0.6 if r.name in ("DoubleBarrel", "Lever") else -0.1
                kit.shoot(out, r.name + "_right", (x + d, 3 + d * 0.22, mid - d * 0.45), (x, 2.85, mid), 50, (1200, 640))
                kit.shoot(out, r.name + "_left", (x - d, 3 + d * 0.3, mid + d * 0.4), (x, 2.85, mid), 50, (1200, 640))
            elif r.name == "GunRange":
                kit.shoot(out, "GunRange_street", (x - 34, 22, -96), (x, 6, -40), 34, (1200, 640))
                kit.shoot(out, "GunRange_line", (x + 5, 6.4, -48), (x + 2, 4, 20), 24, (1200, 640))
                kit.shoot(out, "GunRange_top", (x + 70, 70, -70), (x, 0, 0), 34, (1200, 640))
            else:
                kit.shoot(out, r.name + "_front", (x - 5, 6, -10), (x, 3.3, 0), 45, (1200, 640))
        kit.reset(roots)
    kit.bundle(roots, "Arms")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(kit.style.ART_DIR, "arms.blend"))


if __name__ == "__main__":
    main()
