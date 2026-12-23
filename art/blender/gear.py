"""The weapons: pistol, shotgun, burst rifle, marksman rifle, stun baton and smoke can (see kit.py for the
axes and rules). One family: dark metal, soft edges, an amber stripe. Made-up designs, a little toy-like.

Everything's laid out from the middle of the tool's handle, front toward -Z, so a mesh sits exactly where
the part-built one in src/server/Combat/GearTools.luau does: grips, muzzles and sights line up. Batches
called Slide... run back with each shot, and Mag is what drops out in a reload.

    blender --background --python art/blender/gear.py                  # export art/export/bundles/Gear.*
    blender --background --python art/blender/gear.py -- preview <dir> # and render them
"""

import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402
from kit import Model, move, place, rgb, turn_x, turn_y, turn_z  # noqa: E402

AMBER = rgb(255, 176, 48)
METAL = rgb(72, 76, 90)
LIGHT = rgb(98, 103, 120)
DARK = rgb(38, 39, 47)
STEEL = rgb(206, 210, 220)
WOOD = rgb(142, 90, 52)
WOOD_DARK = rgb(104, 64, 38)
GREEN = rgb(88, 106, 82)
SHELL = rgb(200, 62, 54)
BRASS = rgb(222, 178, 92)
SPARK = rgb(120, 200, 255)
CAN = rgb(98, 118, 98)


def mats(m, **colors):
    for key, (color, surface, bevel) in colors.items():
        m.mat(key, color, surface, bevel=bevel)


def block(m, key, at, size, turn=None):
    """A box by its middle."""
    with m.at(move(*at) @ (turn or move(0, 0, 0))):
        m.box(key, (0, -size[1] / 2, 0), size)


def side(m, key, outline, width, x=0.0):
    """A (z, y) outline as seen from the side, `width` across."""
    m.prism(key, outline, x - width / 2, x + width / 2, "x")


def rod(m, key, at, profile, seg=18):
    """A (radius, how far forward) outline turned round a line pointing at -Z."""
    with m.at(move(*at) @ turn_x(-90)):
        m.lathe(key, (0, 0, 0), profile, seg)


def strap(m, key, path, thick, width, x=0.0):
    """A flat band along a (z, y) path."""
    n = len(path)
    left, right = [], []
    for i, (z, y) in enumerate(path):
        a, b = path[max(i - 1, 0)], path[min(i + 1, n - 1)]
        dz, dy = b[0] - a[0], b[1] - a[1]
        d = math.hypot(dz, dy)
        k = 1.0
        if 0 < i < n - 1:  # keep the band as thick through a corner
            ez, ey = z - a[0], y - a[1]
            k = 1 / max((dz * ez + dy * ey) / (d * math.hypot(ez, ey)), 0.5)
        nz, ny = -dy / d * thick / 2 * k, dz / d * thick / 2 * k
        left.append((z + nz, y + ny))
        right.append((z - nz, y - ny))
    side(m, key, left + right[::-1], width, x)


def guard(m, key, front, back, top, low, width=0.13):
    r = 0.12
    strap(m, key, [(front, top), (front, low + r), (front + r * 0.3, low + r * 0.3), (front + r, low), (back - r, low), (back - r * 0.3, low + r * 0.3), (back, low + r), (back, top)], 0.085, width)


def trigger(m, key, z, top):
    strap(m, key, [(z, top), (z + 0.05, top - 0.11), (z + 0.02, top - 0.2), (z - 0.05, top - 0.27)], 0.07, 0.09)


def bolts(m, key, x, spots, r=0.045):
    for z, y in spots:
        for s in (-1, 1):
            m.cyl(key, (s * (x - 0.05), y, z), (s * (x + 0.018), y, z), r, seg=10)


def pistol():
    m = Model("Pistol")
    mats(m, Body=(METAL, "Metal", 0.03), Dark=(DARK, "Dark", 0.018), Mag=(DARK, "Dark", 0.025), Slide=(LIGHT, "Metal", 0.03),
         SlideDark=(DARK, "Dark", 0.0), SlideStripe=(AMBER, "Accent", 0.0), Steel=(STEEL, "Metal", 0.0))
    # frame and grip in one
    side(m, "Body", [(-0.9, -0.1), (-0.9, 0.13), (0.9, 0.13), (1.1, 0.08), (1.1, 0.0), (0.92, -0.12), (0.9, -0.3), (1.03, -0.7), (1.13, -1.1), (0.64, -1.18), (0.5, -0.72), (0.42, -0.34), (0.3, -0.16), (-0.3, -0.16)], 0.36)
    guard(m, "Dark", -0.27, 0.36, -0.12, -0.5)
    trigger(m, "Dark", 0.12, -0.12)
    # grip panels
    panel = [(0.55, -0.4), (0.84, -0.36), (0.97, -0.76), (1.03, -1.0), (0.73, -1.05), (0.62, -0.72)]
    side(m, "Dark", panel, 0.44)
    for i in range(4):
        z, y = 0.72 + i * 0.045, -0.5 - i * 0.14
        block(m, "Body", (0, y, z), (0.475, 0.045, 0.24), turn_x(-15))
    # the rail under the barrel
    for i in range(3):
        block(m, "Dark", (0, -0.13, -0.78 + i * 0.15), (0.26, 0.1, 0.08))
    # the magazine's floor plate
    side(m, "Mag", [(0.6, -1.12), (1.17, -1.03), (1.2, -1.2), (0.6, -1.3)], 0.4)
    # the slide
    side(m, "Slide", [(-1.0, 0.11), (-1.0, 0.36), (-0.9, 0.47), (0.9, 0.47), (0.98, 0.4), (0.98, 0.11)], 0.43)
    for s in (-1, 1):
        for i in range(5):
            x = s * 0.216
            block(m, "SlideDark", (x, 0.3, 0.56 + i * 0.085), (0.05, 0.25, 0.035), turn_x(12))
        x = s * 0.2
        side(m, "SlideStripe", [(-0.86, 0.2), (-0.8, 0.3), (0.42, 0.3), (0.36, 0.2)], 0.08, x)
    block(m, "SlideDark", (0.1, 0.42, 0.06), (0.26, 0.14, 0.42))
    block(m, "Steel", (0.09, 0.405, 0.06), (0.29, 0.07, 0.34))
    block(m, "SlideStripe", (0, 0.5, -0.86), (0.07, 0.12, 0.13))
    for s in (-1, 1):
        block(m, "SlideDark", (s * 0.105, 0.5, 0.82), (0.11, 0.12, 0.13))
    rod(m, "Steel", (0, 0.27, -0.9), [(0.13, 0), (0.13, 0.17), (0.115, 0.18), (0.075, 0.18), (0.075, 0.06)], 18)
    bolts(m, "Steel", 0.18, [(-0.55, 0.02), (0.55, 0.0)], 0.04)
    return m


def shotgun():
    m = Model("Shotgun")
    mats(m, Body=(METAL, "Metal", 0.035), Dark=(DARK, "Dark", 0.02), Wood=(WOOD, "Teak", 0.05), Slide=(WOOD, "Teak", 0.03),
         SlideDark=(WOOD_DARK, "Teak", 0.0), Stripe=(AMBER, "Accent", 0.0), Shell=(SHELL, "Accent", 0.0), Brass=(BRASS, "Metal", 0.0), Steel=(STEEL, "Metal", 0.0))
    # receiver
    side(m, "Body", [(-0.92, -0.26), (-0.92, 0.26), (-0.78, 0.34), (0.55, 0.34), (0.86, 0.2), (0.9, -0.12), (0.78, -0.27)], 0.42)
    # stock and grip in one sweep
    side(m, "Wood", [(0.72, 0.16), (0.98, 0.06), (1.3, 0.02), (2.2, 0.06), (2.26, -0.72), (1.75, -0.56), (1.3, -0.34), (1.12, -0.44), (1.16, -0.76), (1.12, -1.08), (0.78, -1.08), (0.66, -0.7), (0.5, -0.3), (0.5, -0.22), (0.72, -0.2)], 0.33)
    side(m, "Dark", [(2.18, 0.09), (2.36, 0.07), (2.42, -0.34), (2.39, -0.76), (2.24, -0.76)], 0.38)
    guard(m, "Dark", -0.2, 0.52, -0.22, -0.58)
    trigger(m, "Dark", 0.18, -0.24)
    # barrel over the tube
    rod(m, "Dark", (0, 0.16, -0.85), [(0.2, 0), (0.2, 0.3), (0.15, 0.38), (0.135, 2.62), (0.175, 2.66), (0.175, 2.86), (0.1, 2.87), (0.1, 2.6)], 20)
    rod(m, "Body", (0, -0.15, -0.85), [(0.125, 0), (0.125, 2.12), (0.155, 2.14), (0.155, 2.3), (0.1, 2.38)], 18)
    # the band that holds them together
    side(m, "Dark", [(-3.02, -0.33), (-3.02, 0.35), (-2.88, 0.35), (-2.88, -0.33)], 0.36)
    # raised rib and bead
    block(m, "Dark", (0, 0.335, -2.1), (0.09, 0.06, 2.5))
    m.cyl("Stripe", (0, 0.3, -3.6), (0, 0.42, -3.6), 0.05, seg=12)
    for s in (-1, 1):
        side(m, "Stripe", [(-0.74, 0.2), (-0.65, 0.29), (0.5, 0.29), (0.41, 0.2)], 0.06, s * 0.2)
    # loading port, and the shells carried on the left
    block(m, "Dark", (0.17, -0.02, -0.12), (0.11, 0.16, 0.6))
    block(m, "Dark", (-0.225, -0.1, -0.1), (0.07, 0.17, 1.12))
    for i in range(4):
        z = -0.52 + i * 0.28
        m.cyl("Shell", (-0.31, -0.16, z), (-0.31, 0.13, z), 0.088, seg=14)
        m.cyl("Brass", (-0.31, -0.25, z), (-0.31, -0.13, z), 0.1, seg=14)
    bolts(m, "Steel", 0.21, [(0.68, 0.04), (-0.78, -0.14)], 0.05)
    # the pump
    with m.at(move(0, -0.15, -1.45) @ turn_x(-90)):
        m.lathe("Slide", (0, 0, 0), [(0.17, 0), (0.23, 0.06), (0.245, 0.5), (0.23, 0.94), (0.17, 1.0)], 14)
        for i in range(5):
            m.lathe("SlideDark", (0, 0.2 + i * 0.15, 0), [(0.2, -0.03), (0.262, -0.022), (0.262, 0.022), (0.2, 0.03)], 14)
    return m


def rifle():
    m = Model("Rifle")
    mats(m, Body=(GREEN, "Trim", 0.04), Dark=(DARK, "Dark", 0.025), Metal=(METAL, "Metal", 0.0), Mag=(DARK, "Dark", 0.03),
         Stripe=(AMBER, "Accent", 0.0), Steel=(STEEL, "Metal", 0.0), Slide=(STEEL, "Metal", 0.02))
    side(m, "Body", [(-1.1, -0.2), (-1.1, 0.28), (-1.0, 0.33), (0.85, 0.33), (1.08, 0.2), (1.08, -0.14), (0.86, -0.29), (-0.02, -0.29), (-0.12, -0.42), (-0.82, -0.42), (-0.9, -0.24)], 0.44)
    side(m, "Dark", [(0.36, -0.25), (0.8, -0.25), (0.86, -0.5), (1.02, -1.02), (0.94, -1.12), (0.68, -1.12), (0.56, -0.8), (0.42, -0.42)], 0.32)
    guard(m, "Dark", -0.06, 0.42, -0.25, -0.58)
    trigger(m, "Dark", 0.18, -0.27)
    # a curved magazine
    curve = []
    for i in range(7):
        t = i / 6
        curve.append((-0.47 - 0.26 * t * t, -0.3 - 0.98 * t))
    strap(m, "Mag", curve, 0.56, 0.27)
    for z0 in (-0.13, 0.13):
        strap(m, "Mag", [(z + z0, y) for z, y in curve[1:-1]], 0.05, 0.31)
    # stock: a frame with a gap through it
    strap(m, "Dark", [(1.0, 0.1), (2.1, 0.1)], 0.22, 0.26)
    strap(m, "Dark", [(1.3, 0.06), (1.62, -0.42), (2.1, -0.44)], 0.15, 0.22)
    side(m, "Body", [(2.02, 0.26), (2.3, 0.26), (2.34, -0.2), (2.3, -0.62), (2.06, -0.62)], 0.38)
    # fore-end, with vents
    side(m, "Dark", [(-1.02, -0.17), (-1.02, 0.24), (-2.2, 0.2), (-2.34, 0.12), (-2.34, -0.12), (-2.2, -0.22)], 0.38)
    for s in (-1, 1):
        for i in range(4):
            z = -1.24 - i * 0.26
            side(m, "Metal", [(z, -0.06), (z + 0.06, 0.1), (z - 0.06, 0.1), (z - 0.12, -0.06)], 0.05, s * 0.185)
    rod(m, "Metal", (0, 0.06, -2.25), [(0.1, 0), (0.09, 0.8)], 16)
    rod(m, "Dark", (0, 0.06, -2.98), [(0.11, 0), (0.15, 0.04), (0.15, 0.14), (0.115, 0.16), (0.115, 0.2), (0.15, 0.22), (0.15, 0.38), (0.08, 0.39), (0.08, 0.2)], 16)
    # carry handle and sights
    strap(m, "Dark", [(-0.72, 0.3), (-0.58, 0.58), (0.5, 0.58), (0.66, 0.3)], 0.13, 0.17)
    block(m, "Stripe", (0, 0.68, -0.5), (0.055, 0.12, 0.09))
    for s in (-1, 1):
        block(m, "Metal", (s * 0.06, 0.68, 0.42), (0.05, 0.12, 0.09))
    strap(m, "Dark", [(-2.08, 0.16), (-2.02, 0.34)], 0.1, 0.1)
    for s in (-1, 1):
        side(m, "Stripe", [(-0.3, 0.02), (-0.2, 0.13), (0.86, 0.13), (0.76, 0.02)], 0.06, s * 0.208)
    block(m, "Dark", (0.19, 0.2, -0.28), (0.1, 0.13, 0.62))
    bolts(m, "Steel", 0.22, [(-0.92, 0.12), (0.92, 0.06), (-0.62, -0.2)], 0.045)
    # the cocking handle
    m.cyl("Slide", (0.2, 0.19, -0.55), (0.4, 0.19, -0.55), 0.05, seg=12)
    m.cyl("Slide", (0.36, 0.19, -0.55), (0.46, 0.19, -0.55), 0.085, seg=14)
    return m


def marksman():
    m = Model("Marksman")
    mats(m, Body=(METAL, "Metal", 0.03), Dark=(DARK, "Dark", 0.02), Wood=(WOOD, "Teak", 0.045), Mag=(DARK, "Dark", 0.03), Stripe=(AMBER, "Accent", 0.0),
         Steel=(STEEL, "Metal", 0.0), Lens=(SPARK, "Glass", 0.0), Slide=(STEEL, "Metal", 0.0), SlideDark=(DARK, "Dark", 0.0))
    # one long piece of wood, butt to fore-end
    side(m, "Wood", [(-2.86, -0.04), (-2.8, 0.03), (0.9, 0.03), (1.12, -0.04), (1.36, 0.08), (2.46, 0.1), (2.5, -0.64), (1.95, -0.54), (1.42, -0.36), (1.22, -0.42), (1.24, -0.72), (1.18, -0.96), (0.86, -0.96), (0.74, -0.62), (0.56, -0.3), (-0.8, -0.3), (-1.1, -0.27), (-2.72, -0.22), (-2.84, -0.15)], 0.34)
    side(m, "Dark", [(2.42, 0.13), (2.58, 0.11), (2.64, -0.26), (2.61, -0.68), (2.46, -0.68)], 0.38)
    # cheek rest on two posts
    side(m, "Dark", [(1.4, 0.2), (1.46, 0.29), (2.1, 0.29), (2.16, 0.2)], 0.29)
    for z in (1.58, 1.98):
        m.cyl("Steel", (0, 0.04, z), (0, 0.24, z), 0.05, seg=10)
    # action
    side(m, "Body", [(-1.0, -0.06), (-1.0, 0.2), (-0.9, 0.26), (0.86, 0.26), (1.0, 0.16), (1.0, -0.06)], 0.385)
    for s in (-1, 1):
        side(m, "Stripe", [(-0.84, 0.05), (-0.74, 0.14), (0.24, 0.14), (0.14, 0.05)], 0.06, s * 0.18)
    block(m, "Dark", (0.15, 0.19, 0.06), (0.12, 0.1, 0.56))
    guard(m, "Dark", 0.02, 0.58, -0.26, -0.58)
    trigger(m, "Dark", 0.27, -0.27)
    side(m, "Mag", [(-0.66, -0.25), (-0.06, -0.25), (-0.09, -0.64), (-0.69, -0.58)], 0.26)
    # barrel: heavy, then slim, with a ported brake
    rod(m, "Dark", (0, 0.13, -0.9), [(0.17, 0), (0.17, 0.5), (0.115, 0.85), (0.095, 3.4)], 18)
    rod(m, "Body", (0, 0.13, -4.24), [(0.12, 0), (0.16, 0.05), (0.16, 0.14), (0.12, 0.16), (0.12, 0.21), (0.16, 0.23), (0.16, 0.32), (0.12, 0.34), (0.12, 0.39), (0.155, 0.41), (0.145, 0.51), (0.075, 0.52), (0.075, 0.3)], 18)
    # scope, on two rings
    for z in (-0.5, 0.42):
        side(m, "Dark", [(z - 0.09, 0.22), (z - 0.06, 0.44), (z + 0.06, 0.44), (z + 0.09, 0.22)], 0.2)
        rod(m, "Steel", (0, 0.6, z + 0.06), [(0.14, 0), (0.187, 0.012), (0.187, 0.108), (0.14, 0.12)], 20)
    rod(m, "Dark", (0, 0.6, 0.86), [(0.12, 0.04), (0.19, 0.0), (0.21, 0.03), (0.21, 0.24), (0.155, 0.4), (0.155, 1.42), (0.235, 1.72), (0.235, 2.02), (0.2, 2.06), (0.185, 2.05), (0.185, 1.98)], 22)
    rod(m, "Lens", (0, 0.6, -1.1), [(0.18, 0), (0.18, 0.04), (0.09, 0.075), (0.02, 0.085)], 22)
    m.cyl("Dark", (0, 0.72, -0.04), (0, 0.84, -0.04), 0.095, seg=14)
    m.cyl("Stripe", (0, 0.83, -0.04), (0, 0.87, -0.04), 0.07, seg=14)
    m.cyl("Dark", (0.12, 0.6, -0.04), (0.24, 0.6, -0.04), 0.095, seg=14)
    # legs, folded up under the fore-end
    block(m, "Dark", (0, -0.27, -2.55), (0.24, 0.13, 0.2))
    for s in (-1, 1):
        m.cyl("Steel", (s * 0.09, -0.32, -2.5), (s * 0.1, -0.37, -1.42), 0.042, seg=10)
        m.cyl("Dark", (s * 0.1, -0.367, -1.5), (s * 0.102, -0.375, -1.3), 0.062, seg=10)
    bolts(m, "Steel", 0.17, [(1.75, -0.24), (-2.3, -0.1)], 0.05)
    # the bolt
    m.cyl("Slide", (0, 0.16, 0.8), (0, 0.16, 1.16), 0.09, seg=14)
    m.cyl("Slide", (0.1, 0.16, 0.45), (0.44, 0.04, 0.5), 0.042, seg=10)
    with m.at(move(0.48, 0.025, 0.505)):
        m.lathe("SlideDark", (0, 0, 0), [(0.03, -0.1), (0.075, -0.07), (0.1, 0), (0.075, 0.07), (0.03, 0.1)], 14)
    return m


def baton():
    m = Model("Baton")
    mats(m, Body=(DARK, "Dark", 0.0), Metal=(LIGHT, "Metal", 0.0), Stripe=(AMBER, "Accent", 0.02), Steel=(STEEL, "Metal", 0.0), Arc=(SPARK, "Headlight", 0.0), Dark=(DARK, "Dark", 0.0))
    ribs = [(0.12, -0.72), (0.2, -0.7), (0.24, -0.64), (0.24, -0.54)]
    for i in range(6):
        y = -0.48 + i * 0.18
        ribs += [(0.19, y), (0.225, y + 0.03), (0.225, y + 0.12), (0.19, y + 0.15)]
    rod(m, "Body", (0, 0, 0), ribs + [(0.21, 0.66)], 18)
    # a six-sided collar, so it doesn't roll
    rod(m, "Stripe", (0, 0, -0.62), [(0.22, 0), (0.31, 0.05), (0.31, 0.17), (0.22, 0.22)], 6)
    rod(m, "Metal", (0, 0, -0.8), [(0.19, 0), (0.185, 0.5), (0.215, 0.53), (0.215, 0.62), (0.175, 0.65), (0.165, 1.35)], 18)
    rod(m, "Dark", (0, 0, -2.1), [(0.17, 0), (0.22, 0.04), (0.22, 0.3), (0.18, 0.36)], 18)
    for i in range(3):
        rod(m, "Stripe", (0, 0, -1.62 - i * 0.13), [(0.15, 0), (0.186, 0.008), (0.186, 0.05), (0.15, 0.058)], 18)
    # prongs, bent toward each other
    for s in (-1, 1):
        m.cyl("Steel", (s * 0.12, 0, -2.42), (s * 0.15, 0, -2.62), 0.045, seg=10)
        m.cyl("Steel", (s * 0.15, 0, -2.6), (s * 0.09, 0, -2.8), 0.045, 0.02, seg=10)
    path = [(-0.13, 0, -2.6), (-0.06, 0.05, -2.66), (0.0, -0.05, -2.58), (0.06, 0.04, -2.66), (0.13, 0, -2.6)]
    for a, b in zip(path, path[1:]):
        m.cyl("Arc", a, b, 0.024, seg=6)
    # switch and wrist loop
    block(m, "Stripe", (0, 0.225, -0.42), (0.12, 0.06, 0.2))
    n = 16
    for i in range(n):
        a, b = (math.tau * k / n for k in (i, i + 1))
        m.cyl("Dark", (0, 0.2 * math.sin(a), 0.92 + 0.24 * math.cos(a)), (0, 0.2 * math.sin(b), 0.92 + 0.24 * math.cos(b)), 0.032, seg=6)
    return m


def smoke():
    m = Model("Smoke")
    mats(m, Body=(CAN, "Paint", 0.0), Stripe=(AMBER, "Accent", 0.0), Dark=(DARK, "Dark", 0.018), Metal=(LIGHT, "Metal", 0.018), Steel=(STEEL, "Metal", 0.0))
    m.lathe("Body", (0, 0, 0), [(0.3, -0.6), (0.355, -0.58), (0.375, -0.53), (0.355, -0.48), (0.35, -0.44), (0.35, 0.42), (0.36, 0.46), (0.375, 0.5), (0.355, 0.55), (0.24, 0.61)], 26)
    m.lathe("Stripe", (0, 0, 0), [(0.33, 0.02), (0.366, 0.03), (0.366, 0.23), (0.33, 0.24)], 26)
    m.lathe("Dark", (0, 0, 0), [(0.33, -0.05), (0.362, -0.045), (0.362, -0.005), (0.33, 0.0)], 26)
    # vents round the bottom
    for i in range(8):
        with m.at(turn_y(i * 45 + 22.5)):
            m.cyl("Dark", (0, -0.28, 0.3), (0, -0.28, 0.358), 0.055, seg=10)
    m.lathe("Dark", (0, 0.58, 0), [(0.25, 0), (0.25, 0.1), (0.17, 0.14), (0.17, 0.24), (0.13, 0.28)], 16)
    block(m, "Dark", (0, 0.86, 0.04), (0.2, 0.13, 0.36))
    # the lever, down the side
    strap(m, "Metal", [(-0.1, 0.95), (0.26, 0.93), (0.42, 0.78), (0.44, 0.4), (0.415, -0.08)], 0.05, 0.17)
    # pin and ring
    m.cyl("Steel", (-0.16, 0.85, 0.02), (0.18, 0.85, 0.02), 0.028, seg=8)
    n = 18
    for i in range(n):
        a, b = (math.tau * k / n for k in (i, i + 1))
        m.cyl("Steel", (0.3 + 0.13 * math.cos(a), 0.74 + 0.13 * math.sin(a), 0.02), (0.3 + 0.13 * math.cos(b), 0.74 + 0.13 * math.sin(b), 0.02), 0.026, seg=6)
    return m


MODELS = [pistol, shotgun, rifle, marksman, baton, smoke]


def main():
    kit.style.reset_scene()
    roots = [make().finish() for make in MODELS]
    if "preview" in sys.argv:
        out = sys.argv[sys.argv.index("preview") + 1]
        views = {"Pistol": 5.2, "Shotgun": 9.0, "Rifle": 8.4, "Marksman": 11.0, "Baton": 6.0, "Smoke": 4.4}
        for i, r in enumerate(roots):
            place(r, i * 30, 3, 0)
        for i, r in enumerate(roots):
            d, x = views[r.name], i * 30
            mid = -0.7 if r.name in ("Shotgun", "Marksman", "Baton") else 0
            kit.shoot(out, r.name + "_right", (x + d, 3 + d * 0.22, mid - d * 0.45), (x, 2.85, mid), 50, (1200, 640))
            kit.shoot(out, r.name + "_left", (x - d, 3 + d * 0.3, mid + d * 0.4), (x, 2.85, mid), 50, (1200, 640))
        kit.reset(roots)
    if "geometry" in sys.argv:  # the shapes as JSON too, to look at in Studio before the import
        for r in roots:
            kit.roblox_export.dump(r, r.name)
    else:
        kit.bundle(roots, "Gear")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(kit.style.ART_DIR, "gear.blend"))


if __name__ == "__main__":
    main()
