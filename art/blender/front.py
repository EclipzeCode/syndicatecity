"""Front businesses and the headquarters: a car wash, a diner and an arcade, what their owners put outside
them, and the furniture in a syndicate's headquarters.

One FBX, art/export/bundles/Front.fbx, its parts named <Model>_<Part>, and a manifest beside it for
MeshImporter.adoptStreet. Laid out for Server/Vehicles/FrontProps and HqRooms, which draw the words, the lamps
and the paint: "Main" and "Accent" take the owner's colors. Everything stands on the ground with its front
toward -Z; the buildings' origin is the middle of their lot.

    blender --background --python art/blender/front.py -- [preview <folder>]
"""

import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402
from kit import Model, rgb, turn_x, turn_y, turn_z  # noqa: E402

CREAM, WOOD, WOOD_DARK = rgb(244, 236, 220), rgb(206, 152, 104), rgb(140, 90, 58)
DARK, STEEL, GLASS = rgb(42, 42, 50), rgb(176, 180, 190), rgb(120, 172, 190)
TEAL, CORAL, GOLD, NAVY = rgb(66, 176, 172), rgb(240, 108, 96), rgb(248, 196, 84), rgb(64, 70, 104)
GREEN, GREEN2, STONE = rgb(92, 158, 84), rgb(126, 186, 96), rgb(214, 208, 196)


def rod(m, mat, at, r, long, axis="y", seg=16):
    """A cylinder with its middle at `at`."""
    half = {"x": (long / 2, 0, 0), "y": (0, long / 2, 0), "z": (0, 0, long / 2)}[axis]
    m.cyl(mat, [a - h for a, h in zip(at, half)], [a + h for a, h in zip(at, half)], r, seg=seg)


def common(m, main, accent):
    m.mat("Main", main, "Wall", bevel=0.06, angle=35)
    m.mat("Accent", accent, "Paint", bevel=0.05, angle=35)
    m.mat("Cream", CREAM, "Trim", angle=30)
    m.mat("Glass", GLASS, "Glass", angle=30)
    m.mat("Steel", STEEL, "Metal", angle=40)
    m.mat("Dark", DARK, "Trim", angle=40)


def pane(m, x, y, w, h, z=-2, bars=1):
    """A shop window on the front wall."""
    m.box("Glass", (x, y, z - 0.08), (w, h, 0.12))
    for s in (-1, 1):
        m.box("Cream", (x + s * (w / 2 + 0.15), y - 0.3, z - 0.2), (0.3, h + 0.6, 0.4))
    m.box("Cream", (x, y + h, z - 0.2), (w, 0.3, 0.4))
    m.box("Cream", (x, y - 0.3, z - 0.3), (w, 0.3, 0.6))
    for i in range(bars):
        m.box("Cream", (x - w / 2 + (i + 1) * w / (bars + 1), y, z - 0.2), (0.18, h, 0.12))


def doorway(m, x, w=4.0, h=7.2, z=-2, double=False):
    m.box("Dark", (x, 0, z - 0.1), (w, h, 0.2))
    for s in (-1, 1):
        m.box("Cream", (x + s * (w / 2 + 0.2), 0, z - 0.25), (0.4, h + 0.4, 0.5))
    m.box("Cream", (x, h, z - 0.25), (w, 0.4, 0.5))
    leaves = (-1, 1) if double else (0,)
    lw = (w - 0.5) / 2 if double else w - 0.5
    for s in leaves:
        cx = x + s * (w / 4 if double else 0)
        m.box("Glass", (cx, 0.9, z - 0.24), (lw - 0.25, h - 1.4, 0.1))
        m.box("Steel", (cx + (lw / 2 - 0.45) * (1 if s <= 0 else -1), 2.6, z - 0.38), (0.14, 1.8, 0.16))


def wash():
    m = Model("FrontWash")
    common(m, CREAM, GOLD)
    m.mat("Brush", rgb(76, 150, 220), "Trim", angle=30)
    m.mat("BrushB", CORAL, "Trim", angle=30)
    m.mat("White", rgb(250, 250, 250), "Trim", angle=30)
    # the office
    m.box("Main", (-9.5, 0.8, 9), (21, 10, 22))
    m.box("Dark", (-9.5, 0, 9), (21.3, 0.8, 22.3))
    m.box("Accent", (-9.5, 10.8, 9), (22, 0.7, 23))
    m.box("Cream", (-9.5, 11.5, 9), (21, 0.35, 22))
    pane(m, -15.6, 3, 7, 5, bars=2)
    pane(m, -3, 3, 4.4, 5)
    doorway(m, -9, 4)
    m.box("Accent", (-9, 8.5, -3.1), (7, 0.4, 2.2))
    # a wavy band along the wall
    for i in range(14):
        x = -19.3 + i * 1.5
        m.box("Accent", (x + 0.3, 1.5 + 0.22 * math.sin(i * 1.3), -2.07), (1.38, 0.6, 0.14))
    # the tunnel: walls with an arched mouth, a roof with ribs, tracks and brushes
    for x in (2, 20):
        m.box("Main", (x + (-0.0 if x == 2 else 0), 0, 9), (1.4, 10.6, 22))
    m.box("Main", (11, 0, 19.4), (16.6, 10.6, 1.2))
    n = 12
    arch = [(2.7, 7.2)] + [(11 - 8.3 * math.cos(math.pi * i / n), 7.2 + 3.0 * math.sin(math.pi * i / n)) for i in range(1, n)] + [(19.3, 7.2), (19.3, 12.6), (2.7, 12.6)]
    m.prism("Accent", arch, -2.9, -1.4, axis="z")
    m.box("Accent", (1.7, 0, -2.15), (2, 12.6, 1.5))
    m.box("Accent", (20.3, 0, -2.15), (2, 12.6, 1.5))
    m.box("Accent", (11, 10.6, 9), (20, 1.0, 21.6))
    m.box("Cream", (11, 11.6, 9.3), (18.4, 0.5, 20.4))
    for i in range(3):
        z = 2.8 + i * 5.4
        for s in (-1, 1):
            x = 11 + s * 6.6
            mat = "Brush" if i % 2 == 0 else "BrushB"
            rod(m, "Steel", (x, 5, z), 0.22, 9.4)
            for k in range(9):
                m.lathe(mat, (x, 0.7 + k * 0.95, z), [(0.24, 0.0), (1.35, 0.12), (1.45, 0.45), (1.35, 0.78), (0.24, 0.9)], 14)
        m.box("Steel", (11, 9.7, z), (15, 0.4, 0.5))
    for s in (-1, 1):
        m.box("Steel", (11 + s * 3.4, 0, 8), (0.4, 0.22, 21))
    # bubbles on the corner
    for x, y, z, r in ((20.6, 14.0, -1.6, 1.3), (18.7, 13.6, -1.9, 0.8), (21.4, 12.2, -2.4, 0.75), (19.8, 15.6, -1.5, 0.6)):
        prof = [(r * math.sin(math.pi * i / 10), r - r * math.cos(math.pi * i / 10)) for i in range(11)]
        m.lathe("White", (x, y - r, z), prof, 18)
    return m


def rounded(w, d, r, z0, steps=6):
    """A floor plan with its two front corners rounded, (x, z)."""
    pts = []
    for cx, a0 in ((w / 2 - r, 0), (-(w / 2 - r), 90)):
        for i in range(steps + 1):
            a = math.radians(a0 + 90 * i / steps)
            pts.append((cx + r * math.cos(a), z0 + r - r * math.sin(a)))
    return pts + [(-w / 2, z0 + d), (w / 2, z0 + d)]


def diner():
    m = Model("FrontDiner")
    common(m, CREAM, CORAL)
    m.mat("Seat", CORAL, "Paint", angle=40)
    m.prism("Dark", rounded(40.6, 22.3, 5, -2.3), 0, 0.7)
    m.prism("Main", rounded(40, 22, 5, -2), 0.7, 3.6)
    m.prism("Steel", rounded(40.5, 22.2, 5, -2.25), 1.5, 1.8)
    m.prism("Steel", rounded(40.5, 22.2, 5, -2.25), 2.4, 2.7)
    m.prism("Steel", rounded(40.7, 22.3, 5, -2.35), 3.6, 4.0)
    m.prism("Glass", rounded(39.4, 21.6, 5, -1.7), 4.0, 8.4)
    # posts between the panes, following the curve
    plan = rounded(39.8, 21.8, 5, -1.9)
    for i, (x, z) in enumerate(plan[:14]):
        if i % 3 == 0:
            m.box("Cream", (x, 4.0, z), (0.36, 4.4, 0.36))
    for x in (-14, -11, -8, -5, 5, 8, 11, 14):
        m.box("Cream", (x, 4.0, -1.9), (0.3, 4.4, 0.3))
    for s in (-1, 1):
        for z in (7, 11, 15):
            m.box("Cream", (s * 19.85, 4.0, z), (0.3, 4.4, 0.3))
    m.prism("Main", rounded(40, 22, 5, -2), 8.4, 10.6)
    m.prism("Accent", rounded(40.5, 22.2, 5, -2.25), 9.1, 9.8)
    m.prism("Accent", rounded(42.4, 23.6, 6, -3.2), 10.6, 11.3)
    m.prism("Steel", rounded(41.6, 23.0, 5.6, -2.8), 11.3, 11.6)
    # a rounded porch over the doors
    m.box("Main", (0, 0.7, -2.35), (7.2, 9.8, 0.7))
    doorway(m, 0, 4.8, 7.4, z=-2.7, double=True)
    m.prism("Accent", [(4.6, -2.7), (4.2, -4.6), (2.6, -5.7), (0, -6.0), (-2.6, -5.7), (-4.2, -4.6), (-4.6, -2.7)], 8.2, 8.7)
    m.box("Cream", (0, 0, -4), (6.4, 0.3, 2.6))
    # striped awnings either side
    for s in (-1, 1):
        for i in range(9):
            x = s * (5.6 + i * 1.05)
            mat = "Accent" if i % 2 == 0 else "Cream"
            m.hexa(mat, [(x - 0.52, 8.35, -2.3), (x + 0.52, 8.35, -2.3), (x + 0.52, 8.2, -2.3), (x - 0.52, 8.2, -2.3),
                         (x - 0.52, 7.2, -4.4), (x + 0.52, 7.2, -4.4), (x + 0.52, 7.05, -4.3), (x - 0.52, 7.05, -4.3)])
            m.box(mat, (x, 6.75, -4.35), (1.04, 0.35, 0.12))
    return m


def arcade():
    m = Model("FrontArcade")
    common(m, rgb(112, 134, 206), GOLD)
    m.mat("Teal", TEAL, "Paint", angle=40)
    m.mat("Coral", CORAL, "Paint", angle=40)
    m.box("Dark", (0, 0, 9), (40.4, 0.8, 22.4))
    m.box("Main", (0, 0.8, 9), (40, 14.2, 22))
    m.box("Accent", (0, 15.0, 9), (41, 0.8, 23))
    # stepped parapet
    m.box("Main", (0, 15.8, -0.6), (20, 1.6, 2))
    m.box("Accent", (0, 17.4, -0.6), (20.8, 0.5, 2.6))
    # pillars up the front
    for x in (-19, -7.6, 7.6, 19):
        m.box("Accent", (x, 0.8, -2.35), (1.4, 14.2, 0.7))
        m.box("Cream", (x, 0, -2.45), (1.9, 1.4, 1.0))
    # the marquee
    m.box("Dark", (0, 10.9, -3.3), (28.4, 4.7, 2.4))
    m.box("Accent", (0, 10.4, -3.4), (29.6, 0.5, 3.0))
    m.box("Accent", (0, 15.6, -3.4), (29.6, 0.5, 3.0))
    for s in (-1, 1):
        m.box("Accent", (s * 14.5, 10.9, -3.4), (0.6, 4.7, 3.0))
    for i in range(22):
        x = -14 + i * 28 / 21
        for y in (10.65, 15.85):
            m.lathe("Cream", (x, y - 0.17, -5.0), [(0, 0), (0.13, 0.04), (0.18, 0.17), (0.13, 0.3), (0, 0.34)], 8)
    # windows and doors
    for s in (-1, 1):
        pane(m, s * 13.3, 2.6, 9.4, 6.0, bars=2)
    m.box("Dark", (0, 0.0, -2.1), (13.4, 9.6, 0.2))
    doorway(m, 0, 7, 8, z=-2.2, double=True)
    # blocks climbing the wall, as in a game
    cells = [(-1, 0, "Teal"), (0, 0, "Teal"), (0, 1, "Teal"), (1, 1, "Teal"), (3, 0, "Coral"), (4, 0, "Coral"), (5, 0, "Coral"), (4, 1, "Coral")]
    for s in (-1, 1):
        for cx, cy, mat in cells:
            m.box(mat, (s * 20.1, 3 + cy * 1.7, 5 + cx * 1.7), (0.3, 1.55, 1.55))
    return m


def planter():
    m = Model("FrontPlanter")
    m.mat("Wood", WOOD, "Trim", angle=30)
    m.mat("Dark", WOOD_DARK, "Trim", angle=30)
    m.mat("Leaves", GREEN, "Leaves", angle=60)
    m.mat("LeavesB", GREEN2, "Leaves", angle=60)
    m.mat("Bloom", CORAL, "Paint", angle=60)
    for i in range(4):
        m.box("Wood", (0, 0.15 + i * 0.38, 0), (2.7, 0.34, 2.7))
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.box("Dark", (sx * 1.3, 0, sz * 1.3), (0.35, 1.85, 0.35))
    for x, y, z, r, mat in ((0, 2.6, 0, 1.3, "Leaves"), (-0.7, 2.2, -0.5, 0.95, "LeavesB"), (0.75, 2.3, 0.3, 0.95, "LeavesB"), (0.1, 3.5, 0.1, 0.9, "Leaves")):
        m.lathe(mat, (x, y - r * 0.9, z), [(r * math.sin(math.pi * i / 7) * 1.0, r * 0.9 - r * 0.9 * math.cos(math.pi * i / 7)) for i in range(8)], 9)
    for a in range(7):
        t = a * 0.9
        m.lathe("Bloom", (1.0 * math.cos(t), 2.75 + 0.35 * math.sin(a * 2.3), 1.0 * math.sin(t)), [(0, 0), (0.17, 0.05), (0.2, 0.18), (0.1, 0.32), (0, 0.34)], 7)
    return m


def table():
    m = Model("FrontTable")
    m.mat("Steel", STEEL, "Metal", angle=40)
    m.mat("Wood", WOOD, "Trim", angle=30)
    m.mat("Accent", CORAL, "Paint", angle=20)
    m.mat("Cream", CREAM, "Trim", angle=20)
    m.lathe("Steel", (0, 0, 0), [(0, 0), (1.2, 0), (1.2, 0.12), (0.2, 0.3), (0.14, 0.4), (0.12, 7.9), (0, 8.0)], 16)
    m.lathe("Wood", (0, 2.6, 0), [(0.14, 0), (2.0, 0), (2.08, 0.12), (2.0, 0.24), (0.14, 0.24)], 24)
    n = 8
    for i in range(n):
        a0, a1 = math.tau * i / n, math.tau * (i + 1) / n
        mat = "Accent" if i % 2 == 0 else "Cream"
        r, y0, y1 = 3.4, 6.5, 7.8
        p = [(0.1 * math.cos(a0), y1, 0.1 * math.sin(a0)), (0.1 * math.cos(a1), y1, 0.1 * math.sin(a1)), (r * math.cos(a1), y0, r * math.sin(a1)), (r * math.cos(a0), y0, r * math.sin(a0))]
        m.hexa(mat, [(x, y, z) for x, y, z in p] + [(x, y + 0.12, z) for x, y, z in p])
        q = [p[3], p[2]]
        m.hexa(mat, [(q[0][0], y0 - 0.4, q[0][2]), (q[1][0], y0 - 0.4, q[1][2]), (q[1][0], y0, q[1][2]), (q[0][0], y0, q[0][2])]
               + [(q[0][0] * 0.98, y0 - 0.4, q[0][2] * 0.98), (q[1][0] * 0.98, y0 - 0.4, q[1][2] * 0.98), (q[1][0] * 0.98, y0, q[1][2] * 0.98), (q[0][0] * 0.98, y0, q[0][2] * 0.98)])
    for k in range(3):
        a = math.tau * k / 3
        x, z = 2.7 * math.sin(a), 2.7 * math.cos(a)
        m.lathe("Steel", (x, 0, z), [(0, 0), (0.55, 0), (0.55, 0.1), (0.12, 0.2), (0.1, 1.5), (0, 1.5)], 12)
        m.lathe("Accent", (x, 1.5, z), [(0, 0), (0.62, 0), (0.7, 0.12), (0.62, 0.26), (0, 0.26)], 16)
    return m


def tubeman():
    m = Model("FrontTubeMan")
    m.mat("Accent", GOLD, "Paint", angle=60)
    m.mat("Dark", DARK, "Trim", angle=40)
    m.mat("White", rgb(250, 250, 250), "Trim", angle=50)
    m.lathe("Dark", (0, 0, 0), [(0, 0), (1.3, 0), (1.4, 0.3), (1.25, 1.4), (0.95, 1.6), (0, 1.6)], 18)
    path = [(0, 1.5, 0), (0.35, 3.2, 0), (0.1, 5.0, 0), (-0.45, 6.6, 0), (-0.3, 8.2, 0), (0.35, 9.8, 0), (0.5, 11.4, 0)]
    # (level rings: a tube's own would twist where it bends back)
    m.loft("Accent", [[(x + 0.85 * math.cos(t), y, z + 0.85 * math.sin(t)) for t in (math.tau * k / 16 for k in range(16))] for x, y, z in path])
    for s, up in ((-1, 1), (1, -0.4)):
        x0 = -0.4 + s * 0.5
        m.tube("Accent", [(x0, 8.4, 0), (x0 + s * 1.4, 8.9 + up * 0.4, 0), (x0 + s * 2.4, 9.2 + up * 1.4, 0), (x0 + s * 2.8, 9.4 + up * 2.6, 0)], 0.38, seg=10)
    for i in range(6):
        a = math.tau * i / 6
        m.beam("Accent", (0.5 + 0.55 * math.cos(a), 11.3, 0.55 * math.sin(a)), (0.6 + 1.1 * math.cos(a), 12.5, 1.1 * math.sin(a)), 0.26, 0.1)
    for s in (-1, 1):
        rod(m, "White", (0.45 + s * 0.36, 10.7, -0.86), 0.28, 0.14, "z", 14)
        rod(m, "Dark", (0.45 + s * 0.33, 10.68, -0.95), 0.13, 0.08, "z", 12)
    m.tube("Dark", [(-0.05, 10.0, -0.82), (0.2, 9.78, -0.9), (0.5, 9.75, -0.9), (0.8, 9.95, -0.82)], 0.09, seg=8)
    return m


def star():
    m = Model("FrontStar")
    m.mat("Accent", GOLD, "Paint", bevel=0.06, angle=30)
    m.mat("Cream", CREAM, "Trim", angle=30)
    m.mat("Steel", STEEL, "Metal", angle=40)
    for s in (-1, 1):
        m.beam("Steel", (s * 1.6, 0, 0), (s * 0.7, 3.4, 0), 0.3, 0.3)
    m.beam("Steel", (0, 0, 2.2), (0, 3.6, 0.3), 0.25, 0.25)

    def shape(r0, r1):
        return [((r0 if i % 2 == 0 else r1) * math.sin(math.pi * i / 5), 5.4 + (r0 if i % 2 == 0 else r1) * math.cos(math.pi * i / 5)) for i in range(10)]

    m.prism("Accent", shape(3.6, 1.65), -0.35, 0.35, axis="z")
    m.prism("Cream", shape(2.5, 1.12), -0.52, -0.35, axis="z")
    return m


def fish():
    m = Model("FrontFish")
    m.mat("Stone", STONE, "Wall", bevel=0.06, angle=30)
    m.mat("Dark", NAVY, "Trim", angle=30)
    m.mat("Gold", GOLD, "Metal", angle=60)
    m.mat("Eye", DARK, "Trim", angle=50)
    m.box("Stone", (0, 0, 0), (4.2, 0.5, 4.2))
    m.box("Stone", (0, 0.5, 0), (3.4, 2.0, 3.4))
    m.box("Stone", (0, 2.5, 0), (3.9, 0.35, 3.9))
    m.box("Dark", (0, 1.0, -1.74), (2.2, 1.0, 0.1))
    # a big fish leaping, nose up
    rings = []
    spine = [(1.9, 3.0, 0.32, 0.22), (1.35, 3.7, 0.55, 0.4), (0.5, 4.6, 1.05, 0.72), (-0.1, 5.8, 1.35, 0.92), (-0.35, 7.0, 1.3, 0.9), (-0.25, 8.1, 0.95, 0.7), (0.1, 8.9, 0.5, 0.42)]
    for i, (x, y, h, w) in enumerate(spine):
        a, b = spine[max(i - 1, 0)], spine[min(i + 1, len(spine) - 1)]
        tx, ty = b[0] - a[0], b[1] - a[1]
        d = math.hypot(tx, ty)
        nx, ny = -ty / d, tx / d
        rings.append([(x + nx * h * math.cos(t), y + ny * h * math.cos(t), w * math.sin(t)) for t in (math.tau * k / 14 for k in range(14))])
    m.loft("Gold", rings)
    m.prism("Gold", [(1.7, 3.2), (3.4, 2.95), (3.0, 3.6), (3.6, 4.5), (2.0, 3.6)], -0.12, 0.12, axis="z")
    m.prism("Gold", [(0.9, 5.4), (2.2, 6.3), (1.9, 7.2), (0.9, 7.6), (0.7, 7.0)], -0.1, 0.1, axis="z")
    for s in (-1, 1):
        m.prism("Gold", [(0.1, 5.9), (1.0, 5.0), (0.9, 5.9), (0.3, 6.5)], s * 0.98 - 0.08, s * 0.98 + 0.08, axis="z")
        m.lathe("Eye", (-0.3, 7.75, s * 0.68), [(0, -0.2), (0.17, -0.1), (0.2, 0.02), (0.14, 0.14), (0, 0.2)], 12)
    # a crown, a little crooked
    with m.at(kit.move(0.05, 9.05, 0) @ turn_z(-14)):
        m.lathe("Gold", (0, 0, 0), [(0.62, 0), (0.66, 0.4), (0.56, 0.4), (0.52, 0)], 16)
        for k in range(5):
            a = math.tau * k / 5
            m.cyl("Gold", (0.6 * math.cos(a), 0.38, 0.6 * math.sin(a)), (0.7 * math.cos(a), 0.95, 0.7 * math.sin(a)), 0.16, 0.02, seg=8)
    return m


def fountain():
    m = Model("FrontFountain")
    m.mat("Stone", STONE, "Wall", angle=35)
    m.mat("Water", rgb(104, 190, 220), "Glass", angle=60)
    m.lathe("Stone", (0, 0, 0), [(0, 0), (4.5, 0), (4.6, 0.25), (4.3, 0.45), (4.3, 1.2), (4.6, 1.35), (4.6, 1.7), (3.95, 1.7), (3.95, 0.5), (0, 0.5)], 32)
    m.lathe("Water", (0, 1.3, 0), [(0, 0), (3.94, 0), (3.94, 0.06), (0, 0.06)], 32)
    m.lathe("Stone", (0, 0.5, 0), [(0, 0), (1.1, 0), (0.9, 0.5), (0.5, 0.9), (0.42, 2.2), (0.7, 2.8), (2.1, 3.3), (2.2, 3.6), (1.9, 3.6), (0.6, 3.25), (0.3, 3.3), (0.24, 4.0), (0, 4.1)], 24)
    m.lathe("Water", (0, 3.98, 0), [(0.5, 0), (1.85, 0), (1.85, 0.05), (0.5, 0.05)], 24)
    return m


def lease():
    m = Model("FrontLease")
    m.mat("Wood", WOOD, "Trim", angle=30)
    m.mat("Dark", WOOD_DARK, "Trim", angle=30)
    m.mat("Cream", CREAM, "Trim", angle=30)
    for s in (-1, 1):
        m.box("Wood", (s * 4.4, 0, 0.5), (0.6, 8.6, 0.6))
        m.cyl("Dark", (s * 4.4, 8.6, 0.5), (s * 4.4, 9.1, 0.5), 0.5, 0.05, seg=4)
    m.box("Cream", (0, 2.9, 0), (10.4, 5.0, 0.4))
    for y in (2.6, 7.9):
        m.box("Wood", (0, y, 0), (11, 0.3, 0.6))
    for s in (-1, 1):
        m.box("Wood", (s * 5.35, 2.9, 0), (0.3, 5.0, 0.6))
    return m


# --- the headquarters -----------------------------------------------------------------------------


def sofa():
    m = Model("HqSofa")
    m.mat("Accent", CORAL, "Paint", bevel=0.16, angle=40)
    m.mat("Dark", WOOD_DARK, "Trim", angle=40)
    m.mat("Cream", CREAM, "Trim", bevel=0.12, angle=40)
    m.box("Accent", (0, 0.5, 0.1), (8, 1.0, 3.2))
    m.box("Accent", (0, 1.5, 1.35), (8, 2.4, 0.9))
    for s in (-1, 1):
        m.box("Accent", (s * 3.65, 1.5, -0.35), (0.9, 1.1, 2.4))
        m.box("Accent", (s * 1.6, 1.52, -0.45), (3.0, 0.6, 2.2))
        with m.at(kit.move(s * 2.4, 2.2, 0.55) @ turn_x(-16) @ turn_z(s * 8)):
            m.box("Cream", (0, 0, 0), (1.4, 1.3, 0.45))
        for z in (-1.2, 1.4):
            m.cyl("Dark", (s * 3.5, 0, z), (s * 3.5, 0.5, z), 0.14, 0.22, seg=10)
    return m


def war_table():
    m = Model("HqTable")
    m.mat("Wood", WOOD_DARK, "Trim", bevel=0.08, angle=35)
    m.mat("Top", rgb(74, 110, 104), "Trim", angle=35)
    m.mat("Paper", rgb(206, 192, 158), "Trim", angle=35)
    m.mat("Red", CORAL, "Paint", angle=50)
    m.mat("Gold", GOLD, "Metal", angle=50)
    m.box("Wood", (0, 2.7, 0), (11, 0.4, 5.6))
    m.box("Top", (0, 3.1, 0), (10.2, 0.06, 4.8))
    for s in (-1, 1):
        m.box("Wood", (s * 4, 0.35, 0), (0.7, 2.35, 3.6))
        m.box("Wood", (s * 4, 0, 0), (1.2, 0.35, 4.6))
    m.box("Wood", (0, 1.0, 0), (7.3, 0.5, 0.5))
    m.box("Paper", (-0.6, 3.16, 0), (6.4, 0.03, 3.8), turn=turn_y(4))
    for x, z in ((-2.4, -0.9), (0.6, 0.7), (1.4, -1.1)):
        m.lathe("Red", (x, 3.19, z), [(0, 0), (0.05, 0), (0.05, 0.3), (0.16, 0.38), (0.16, 0.56), (0, 0.66)], 10)
    for i in range(3):
        m.lathe("Gold", (3.9, 3.16 + i * 0.13, 1.2), [(0, 0), (0.4, 0), (0.4, 0.11), (0, 0.11)], 16)
    for x, z in ((-3.4, 3.9), (0, 3.9), (3.4, 3.9), (-3.4, -3.9), (0, -3.9), (3.4, -3.9)):
        m.lathe("Wood", (x, 0, z), [(0, 0), (0.7, 0), (0.7, 0.12), (0.16, 0.25), (0.16, 1.5), (0.8, 1.62), (0.86, 1.8), (0.8, 1.95), (0, 1.95)], 16)
    return m


def trophy():
    m = Model("HqTrophy")
    m.mat("Cup", GOLD, "Metal", angle=50)
    m.mat("Base", DARK, "Trim", bevel=0.04, angle=35)
    m.box("Base", (0, 0, 0), (1.5, 0.5, 1.5))
    m.lathe("Cup", (0, 0.5, 0), [(0, 0), (0.55, 0), (0.5, 0.15), (0.16, 0.35), (0.14, 0.8), (0.3, 0.95), (0.75, 1.4), (0.9, 2.0), (0.95, 2.6), (1.02, 2.7), (0.88, 2.7), (0.8, 2.0), (0.6, 1.5), (0, 1.2)], 24)
    for s in (-1, 1):
        m.tube("Cup", [(s * 0.88, 2.95, 0), (s * 1.4, 2.95, 0), (s * 1.55, 2.5, 0), (s * 1.3, 2.05, 0), (s * 0.78, 1.95, 0)], 0.1, seg=8)
    return m


def vault():
    m = Model("HqVault")
    m.mat("Steel", STEEL, "Metal", bevel=0.05, angle=40)
    m.mat("Dark", rgb(84, 88, 100), "Metal", angle=40)
    m.mat("Gold", GOLD, "Metal", angle=50)
    m.box("Dark", (0, 0, 0.5), (10, 10, 1))
    rod(m, "Steel", (0, 5, -0.2), 4.2, 0.6, "z", 40)
    rod(m, "Dark", (0, 5, -0.6), 3.5, 0.25, "z", 40)
    rod(m, "Steel", (0, 5, -0.85), 1.0, 0.3, "z", 24)
    for i in range(12):
        a = math.tau * i / 12
        rod(m, "Gold", (3.85 * math.cos(a), 5 + 3.85 * math.sin(a), -0.58), 0.2, 0.2, "z", 12)
    for i in range(5):
        a = math.tau * i / 5 + 0.3
        m.beam("Gold", (0, 5, -1.1), (1.9 * math.cos(a), 5 + 1.9 * math.sin(a), -1.1), 0.24, 0.24)
        m.lathe("Gold", (1.95 * math.cos(a), 5 + 1.95 * math.sin(a) - 0.25, -1.1), [(0, 0), (0.2, 0.07), (0.26, 0.25), (0.2, 0.43), (0, 0.5)], 10)
    for y in (2.6, 7.4):
        m.box("Steel", (4.5, y - 0.6, -0.4), (0.9, 1.2, 0.8))
    return m


def bench():
    m = Model("HqBench")
    m.mat("Wood", WOOD, "Trim", angle=35)
    m.mat("Red", CORAL, "Paint", bevel=0.05, angle=35)
    m.mat("Steel", STEEL, "Metal", angle=40)
    m.mat("Dark", DARK, "Trim", angle=40)
    m.box("Wood", (0, 3.0, 0), (9, 0.4, 2.8))
    for s in (-1, 1):
        m.box("Red", (s * 3.2, 0.2, 0), (2.2, 2.8, 2.4))
        for i in range(4):
            m.box("Steel", (s * 3.2, 0.55 + i * 0.62, -1.26), (1.5, 0.12, 0.12))
    m.box("Dark", (0, 4.2, 1.3), (9, 4.2, 0.2))
    for i in range(6):
        x = -3.8 + i * 1.1
        m.box("Steel", (x, 5.0, 1.12), (0.18, 1.7 + 0.2 * (i % 3), 0.12))
        rod(m, "Steel", (x, 5.0 + 1.75 + 0.2 * (i % 3), 1.12), 0.26, 0.14, "z", 8)
    m.wheel((3.4, 4.3, 0.7), 0.9, 0.8, hub="Steel", tire="Dark", seg=20)
    m.box("Steel", (-2.6, 3.4, -0.2), (1.1, 0.7, 0.8))
    m.box("Red", (0.2, 3.4, 0), (1.8, 0.8, 1.0))
    m.box("Steel", (0.2, 4.2, 0), (0.9, 0.12, 0.2))
    return m


def main():
    kit.style.reset_scene()
    makers = (wash, diner, arcade, planter, table, tubeman, star, fish, fountain, lease, sofa, war_table, trophy, vault, bench)
    roots = [make().finish() for make in makers]
    if "preview" in sys.argv:
        out = sys.argv[sys.argv.index("preview") + 1]
        for i, r in enumerate(roots):
            kit.place(r, i * 60, 0, 0)
        for i, r in enumerate(roots):
            x = i * 60
            if i < 3:
                kit.shoot(out, r.name, (x - 30, 18, -50), (x, 6, 4), 36, (800, 520))
            elif i in (3, 5, 7, 9) or i == 10:
                kit.shoot(out, r.name, (x - 9, 8, -16), (x, 5 if i in (5, 7) else 3, 0), 32, (560, 460))
            else:
                kit.shoot(out, r.name, (x - 8, 9, -14), (x, 3.4, 0), 32, (560, 460))
        kit.reset(roots)
    kit.bundle(roots, "Front")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(kit.style.ART_DIR, "front.blend"))


if __name__ == "__main__":
    main()
