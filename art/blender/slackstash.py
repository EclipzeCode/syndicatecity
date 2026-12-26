"""What Slackwater's rivals keep in their yards (see Slackwater Plan.md, step 5): something to break open in each.

    RookChest, RookLid        a black strongbox with a turret at each corner and a battlement for a lid
    CopperKettle, CopperLid   a riveted copper vat with a snake asleep round its foot
    SaltChest, SaltLid        a sea chest with a barrel top, bound in brass, with rope handles
    StashLoot                 what's in any of them: bundles of cash and a few gold bars

They face -Z. A lid's origin is its hinge, at the back of the rim, so it opens by turning about x.

    blender --background --python art/blender/slackstash.py                      (writes SlackStash.fbx)
    blender --background --python art/blender/slackstash.py -- preview <folder> [only rook_chest]
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from finekit import build, rgb  # noqa: E402
from kit import move, turn_x, turn_y, turn_z  # noqa: E402,F401
from slackkit import Slack  # noqa: E402

BLACK, VIOLET, IVORY = rgb(44, 42, 54), rgb(112, 82, 164), rgb(222, 214, 200)
COPPER, PATINA, CHAR = rgb(196, 104, 62), rgb(74, 146, 134), rgb(52, 48, 50)
TEAL, PLANK, BRASS, ROPE = rgb(48, 116, 124), rgb(112, 80, 58), rgb(206, 164, 88), rgb(204, 178, 132)
CASH, BAND, GOLD = rgb(104, 152, 98), rgb(236, 230, 208), rgb(240, 190, 74)

RIM = {"rook": (3.5, 2.05), "copper": (3.9, 2.55), "salt": (3.0, 1.9)}  # a hinge's height, and how far back it is


def stash(name, seed, **more):
    return Slack(name, BLACK, IVORY, seed, **more)


def rook_chest():
    m = stash("RookChest", 401, Iron=(BLACK, "Metal"), Violet=(VIOLET, "Metal"), Ivory=(IVORY, "Trim"), Dark=(rgb(30, 29, 38), "Metal"))
    m.soft("Dark", (0, 0, 0), (7.6, 0.6, 4.9), 0.14)
    m.box("Dark", (0, 0.6, 0), (6.4, 0.3, 3.5))
    for s in (-1, 1):
        m.box("Iron", (0, 0.6, s * 1.85), (6.4, 2.9, 0.4))
        m.box("Iron", (s * 3.0, 0.6, 0), (0.4, 2.9, 3.3))
        # a band of checks round it
        for i in range(8):
            m.box("Violet" if i % 2 else "Ivory", (-2.45 + i * 0.7, 1.05, s * 2.09), (0.66, 0.6, 0.12))
        for i in range(4):
            m.box("Ivory" if i % 2 else "Violet", (s * 3.24, 1.05, -1.05 + i * 0.7), (0.12, 0.6, 0.66))
        m.box("Violet", (0, 3.0, s * 2.1), (5.4, 0.24, 0.14))
    for sx in (-1, 1):  # a turret at each corner
        for sz in (-1, 1):
            x, z = sx * 3.25, sz * 1.95
            m.lathe("Iron", (x, 0.6, z), [(0.86, 0), (0.86, 0.3), (0.62, 0.55), (0.56, 2.3), (0.84, 2.6), (0.84, 2.88), (0.05, 2.88)], 14)
            m.lathe("Violet", (x, 1.5, z), [(0.56, 0), (0.7, 0.05), (0.7, 0.24), (0.56, 0.29)], 14)
    # the lock
    m.soft("Ivory", (0, 1.85, -2.16), (1.3, 1.1, 0.26), 0.1)
    m.cyl("Dark", (0, 2.52, -2.28), (0, 2.52, -2.36), 0.2, seg=12)
    m.box("Dark", (0, 2.02, -2.32), (0.16, 0.44, 0.08))
    return m


def rook_lid():
    m = stash("RookLid", 402, Iron=(BLACK, "Metal"), Violet=(VIOLET, "Metal"), Ivory=(IVORY, "Trim"))
    back = RIM["rook"][1]
    with m.at(move(0, 0, -back)):
        m.soft("Iron", (0, 0.02, 0), (7.9, 0.7, 5.2), 0.14)
        m.soft("Violet", (0, 0.72, 0), (6.0, 0.2, 3.4), 0.08)
        for s in (-1, 1):  # merlons
            for i in range(6):
                m.soft("Ivory" if i % 2 else "Iron", (-3.5 + i * 1.4, 0.72, s * 2.28), (0.8, 0.62, 0.5), 0.07)
            for z in (-0.95, 0.95):
                m.soft("Ivory" if z * s > 0 else "Iron", (s * 3.64, 0.72, z), (0.5, 0.62, 0.8), 0.07)
        # a rook, for a handle
        m.lathe("Ivory", (0, 0.92, 0), [(0.95, 0), (0.95, 0.22), (0.58, 0.5), (0.46, 1.3), (0.74, 1.56), (0.74, 1.9), (0.5, 1.9), (0.5, 1.72), (0.03, 1.72)], 18)
        for i in range(5):
            with m.at(move(0, 2.82, 0) @ turn_y(i * 72)):
                m.box("Ivory", (0, 0, -0.62), (0.36, 0.28, 0.23))
    return m


def copper_kettle():
    m = stash("CopperKettle", 403, Copper=(COPPER, "Metal"), Patina=(PATINA, "Metal"), Char=(CHAR, "Metal"), Eye=(GOLD, "Metal"))
    for i in range(4):
        with m.at(turn_y(45 + i * 90)):
            m.soft("Char", (0, 0, -1.75), (0.7, 0.62, 0.9), 0.08)
    m.lathe("Copper", (0, 0.6, 0), [(0.05, 0), (1.9, 0.02), (2.35, 0.35), (2.55, 1.0), (2.55, 3.1), (2.72, 3.14), (2.72, 3.3), (2.3, 3.3), (2.3, 1.1), (0.05, 1.05)], 32)
    for y in (1.75, 3.05):
        m.sweep("Patina", (5.1, 5.1, 2.55, 8), [(-0.06, y), (0.12, y + 0.04), (0.12, y + 0.38), (-0.06, y + 0.42)])
        for i in range(16):
            a = math.tau * (i + 0.5) / 16
            m.cyl("Copper", (2.66 * math.cos(a), y + 0.21, 2.66 * math.sin(a)), (2.78 * math.cos(a), y + 0.21, 2.78 * math.sin(a)), 0.11, seg=8)
    # a dial, for something to look at on the front
    m.cyl("Char", (0, 2.62, -2.5), (0, 2.62, -2.74), 0.42, seg=18)
    m.cyl("Eye", (0, 2.62, -2.74), (0, 2.62, -2.79), 0.32, seg=18)
    # the snake: once and a half round, its head resting toward whoever's looking
    path = []
    for i in range(46):
        t = i / 45
        a = math.radians(-45 - 470 * (1 - t))
        r = 2.95 + 1.0 * t
        path.append((r * math.sin(a), 0.3 + max(0, t - 0.94) * 6, -r * math.cos(a)))
    m.tube("Patina", path, 0.29, 10)
    x, y, z = path[-1]
    px, _, pz = path[-2]
    yaw = math.degrees(math.atan2(-(x - px), -(z - pz)))
    with m.at(move(x, y - 0.4, z) @ turn_y(yaw)):
        m.soft("Patina", (0, 0, -0.6), (1.3, 0.8, 1.7), 0.26)
        for s in (-1, 1):
            m.cyl("Eye", (s * 0.6, 0.52, -0.85), (s * 0.72, 0.52, -0.85), 0.17, seg=10)
    return m


def copper_lid():
    m = stash("CopperLid", 404, Copper=(COPPER, "Metal"), Patina=(PATINA, "Metal"), Char=(CHAR, "Metal"))
    back = RIM["copper"][1]
    with m.at(move(0, 0, -back)):
        m.lathe("Copper", (0, 0.02, 0), [(0.05, 0), (2.85, 0), (2.85, 0.3), (2.6, 0.42), (2.2, 0.85), (1.5, 1.25), (0.7, 1.45), (0.03, 1.5)], 32)
        m.lathe("Patina", (0, 1.4, 0), [(0.75, 0), (0.75, 0.16), (0.3, 0.26), (0.26, 0.5), (0.52, 0.72), (0.5, 1.0), (0.03, 1.16)], 16)
        for i in range(12):
            a = math.tau * (i + 0.5) / 12
            m.cyl("Patina", (2.72 * math.cos(a), 0.3, 2.72 * math.sin(a)), (2.72 * math.cos(a), 0.46, 2.72 * math.sin(a)), 0.11, seg=8)
    m.cyl("Char", (-0.7, 0.05, 0.36), (0.7, 0.05, 0.36), 0.18, seg=10)
    return m


def salt_chest():
    m = stash("SaltChest", 405, Teal=(TEAL, "Wall"), Plank=(PLANK, "Wall"), Brass=(BRASS, "Metal"), Rope=(ROPE, "Wall"), Dark=(rgb(40, 52, 58), "Wall"))
    for x in (-2.6, 2.6):
        m.soft("Plank", (x, 0, 0), (0.7, 0.4, 4.1), 0.08)
    m.box("Dark", (0, 0.4, 0), (6.2, 0.3, 3.0))
    for s in (-1, 1):
        for i in range(3):  # planks, front and back, then the ends
            m.soft("Teal", (0, 0.4 + i * 0.87, s * 1.7), (6.6, 0.83, 0.4), 0.06)
            m.soft("Teal", (s * 3.1, 0.4 + i * 0.87, 0), (0.4, 0.83, 2.96), 0.06)
        for x in (-2.0, 2.0):
            m.box("Brass", (x, 0.42, s * 1.95), (0.5, 2.5, 0.14))
            for y in (0.8, 1.7, 2.6):
                m.cyl("Brass", (x, y, s * 2.01), (x, y, s * 2.1), 0.12, seg=8)
        for z in (-1, 1):
            m.box("Brass", (s * 3.24, 0.42, z * 1.68), (0.24, 2.52, 0.56))
        # a rope handle
        for z in (-0.6, 0.6):
            m.cyl("Brass", (s * 3.3, 2.1, z), (s * 3.5, 2.1, z), 0.2, seg=10)
        m.tube("Rope", [(s * 3.5, 2.1, -0.6), (s * 3.62, 1.7, -0.5), (s * 3.68, 1.42, -0.2), (s * 3.68, 1.42, 0.2), (s * 3.62, 1.7, 0.5), (s * 3.5, 2.1, 0.6)], 0.13, 8)
    # an anchor on the lock plate
    m.soft("Brass", (0, 1.35, -2.0), (1.5, 1.5, 0.2), 0.08)
    m.box("Dark", (0, 1.62, -2.13), (0.14, 0.92, 0.07))
    m.box("Dark", (0, 2.28, -2.13), (0.56, 0.12, 0.07))
    for s in (-1, 1):
        m.beam("Dark", (s * 0.06, 1.62, -2.13), (s * 0.45, 1.86, -2.13), 0.13, 0.07)
    return m


def salt_lid():
    m = stash("SaltLid", 406, Teal=(TEAL, "Wall"), Plank=(PLANK, "Wall"), Brass=(BRASS, "Metal"), Dark=(rgb(40, 52, 58), "Wall"))
    back = RIM["salt"][1]
    n, r = 7, 1.88

    def arc(radius, i, of):
        a = math.pi * i / of
        return -radius * math.cos(a), 0.3 + radius * 0.72 * math.sin(a)

    with m.at(move(0, 0.02, -back)):
        m.box("Plank", (0, 0, 0), (6.7, 0.3, 3.8))
        for i in range(n):  # staves
            (z0, y0), (z1, y1) = arc(r, i + 0.05, n), arc(r, i + 0.95, n)
            (w0, v0), (w1, v1) = arc(r - 0.3, i + 0.05, n), arc(r - 0.3, i + 0.95, n)
            m.hexa("Teal", [(-3.3, y0, z0), (3.3, y0, z0), (3.3, v0, w0), (-3.3, v0, w0), (-3.3, y1, z1), (3.3, y1, z1), (3.3, v1, w1), (-3.3, v1, w1)])
        for s in (-1, 1):  # the ends
            pts = [arc(r - 0.34, i, 12) for i in range(13)]
            for i in range(12):
                (z0, y0), (z1, y1) = pts[i], pts[i + 1]
                x = s * 3.12
                if abs(z1 - z0) > 0.02:
                    m.hexa("Plank", [(x - 0.12, 0.3, z0), (x + 0.12, 0.3, z0), (x + 0.12, 0.3, z1), (x - 0.12, 0.3, z1),
                                     (x - 0.12, y0 + 0.001, z0), (x + 0.12, y0 + 0.001, z0), (x + 0.12, y1 + 0.001, z1), (x - 0.12, y1 + 0.001, z1)])
        for x in (-2.0, 2.0):  # and brass over the lot
            for i in range(12):
                (z0, y0), (z1, y1) = arc(r + 0.14, i, 12), arc(r + 0.14, i + 1, 12)
                (w0, v0), (w1, v1) = arc(r - 0.05, i, 12), arc(r - 0.05, i + 1, 12)
                m.hexa("Brass", [(x - 0.25, y0, z0), (x + 0.25, y0, z0), (x + 0.25, v0, w0), (x - 0.25, v0, w0), (x - 0.25, y1, z1), (x + 0.25, y1, z1), (x + 0.25, v1, w1), (x - 0.25, v1, w1)])
        m.soft("Brass", (0, -0.35, -2.06), (0.7, 0.95, 0.2), 0.06)
    return m


def stash_loot():
    """Its origin is the floor of whatever it's in."""
    m = stash("StashLoot", 407, Cash=(CASH, "Wall"), Band=(BAND, "Wall"), Gold=(GOLD, "Metal"))

    def bundle(x, y, z, yaw=0.0):
        with m.at(move(x, y, z) @ turn_y(yaw)):
            m.soft("Cash", (0, 0, 0), (1.25, 0.42, 0.62), 0.05)
            m.box("Band", (0, -0.01, 0), (0.3, 0.44, 0.65))

    for layer, (yaw, xs, zs) in enumerate((([0], (-1.32, 0, 1.32), (-0.68, 0, 0.68)), ([4], (-1.3, 0.02, 1.3), (-0.66, 0.02, 0.67)), ([-5], (-0.68, 0.66), (-0.36, 0.36)))):
        for i, x in enumerate(xs):
            for j, z in enumerate(zs):
                if layer == 1 and i == 2 and j == 0:
                    continue
                bundle(x, layer * 0.45, z, yaw[0] * (1 if (i + j) % 2 else -1) * 0.7)
    for x, z, y, yaw in ((1.32, -0.68, 0.45, 8), (-1.32, 0.2, 0.9, 82), (0.1, 0.05, 1.35, 20)):  # bars
        with m.at(move(x, y, z) @ turn_y(yaw)):
            m.hexa("Gold", [(-0.55, 0, -0.26), (0.55, 0, -0.26), (0.55, 0, 0.26), (-0.55, 0, 0.26), (-0.45, 0.32, -0.17), (0.45, 0.32, -0.17), (0.45, 0.32, 0.17), (-0.45, 0.32, 0.17)])
    return m


MAKERS = [rook_chest, rook_lid, copper_kettle, copper_lid, salt_chest, salt_lid, stash_loot]

VIEWS = {name: [("a", (-9, 8, -13), (0, 1.6, 0), 34)] for name in ("RookChest", "CopperKettle", "SaltChest")}
VIEWS.update({name: [("a", (-8, 7, -13), (0, 0.6, -2), 34)] for name in ("RookLid", "CopperLid", "SaltLid")})
VIEWS["StashLoot"] = [("a", (-4, 4, -6), (0, 0.6, 0), 34)]

if __name__ == "__main__":
    build(MAKERS, "SlackStash", VIEWS)
