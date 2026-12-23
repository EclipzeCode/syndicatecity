"""The Backlot: its hall, and what's in it. A pool table, a dart board, an arcade machine, a jukebox and the
car meet's sign.

One FBX, art/export/bundles/Backlot.fbx, its parts named <Model>_<Part>, and a manifest beside it for
MeshImporter.adoptStreet. Laid out for Server/Vehicles/BacklotProps, which draws the words, the balls, the
dart board's numbers, the arcade screen and the lamps itself: everything stands on the ground with its front
toward -Z; the dart board's origin is the middle of its face.

    blender --background --python art/blender/backlot.py -- [preview <folder>]
"""

import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402
from kit import Model, rgb, turn_x, turn_y, turn_z  # noqa: E402

NAVY, NAVY_LIGHT = rgb(78, 92, 146), rgb(104, 122, 178)
CREAM, WOOD, WOOD_DARK = rgb(244, 236, 220), rgb(206, 152, 104), rgb(140, 90, 58)
DARK, STEEL = rgb(42, 42, 50), rgb(170, 174, 184)
TEAL, CORAL, GOLD, FELT = rgb(60, 180, 176), rgb(240, 104, 92), rgb(246, 190, 70), rgb(40, 128, 104)

W, D = 76, 44  # Config.Backlot.HallWide, HallDeep


def rod(m, mat, at, r, long, axis="y", seg=16):
    """A cylinder with its middle at `at`."""
    half = {"y": (0, long / 2, 0), "z": (0, 0, long / 2)}[axis]
    m.cyl(mat, [a - h for a, h in zip(at, half)], [a + h for a, h in zip(at, half)], r, seg=seg)


def hall():
    m = Model("BacklotHall")
    m.mat("Floor", WOOD, "Wall", angle=30)
    m.mat("Boards", WOOD_DARK, "Wall", angle=30)
    m.mat("Navy", NAVY, "Wall", angle=30)
    m.mat("Panel", NAVY_LIGHT, "Wall", angle=30)
    m.mat("Cream", CREAM, "Trim", angle=30)
    m.mat("Coral", CORAL, "Paint", angle=30)
    m.mat("Gold", GOLD, "Paint", angle=30)
    m.mat("Steel", STEEL, "Metal", angle=40)
    # the floor: a deck with a dark edge and boards standing just clear of it
    m.box("Boards", (0, 0, 0), (W, 0.38, D))
    n = 15
    wide = D / n
    for i in range(n):
        z = -D / 2 + wide * (i + 0.5)
        m.box("Floor", (0, 0.38, z), (W, 0.12, wide - 0.12))
    m.box("Cream", (0, 0, -D / 2 - 0.85), (W - 10, 0.25, 1.6))
    # posts on feet, with brackets up to the beam
    xs = [-W / 2 + 1, -W / 6, W / 6, W / 2 - 1]
    for x in xs:
        for z in (-D / 2 + 1, D / 2 - 1.8) if abs(x) > W / 4 else (-D / 2 + 1,):
            m.box("Cream", (x, 0.5, z), (1.5, 0.7, 1.5))
            m.box("Navy", (x, 1.2, z), (1, 10.2, 1))
            m.box("Cream", (x, 11.4, z), (1.4, 0.4, 1.4))
        for s in (-1, 1):
            if abs(x + s * 2.4) < W / 2:
                m.beam("Navy", (x + s * 0.4, 9.2, -D / 2 + 1), (x + s * 2.2, 11.3, -D / 2 + 1), 0.45, 0.45)
    # beams along the front and back and across
    for z in (-D / 2 + 1, D / 2 - 1.8):
        m.box("Navy", (0, 11.8, z), (W, 0.8, 0.9))
    for x in xs:
        m.box("Navy", (x, 11.85, -0.4), (0.7, 0.7, D - 3.8))
    # the back wall: framed panels, a rail and a band of color
    m.box("Navy", (0, 0.5, D / 2 - 0.45), (W, 11.3, 0.7))
    count = 9
    pw = W / count
    for i in range(count):
        x = -W / 2 + pw * (i + 0.5)
        m.box("Panel", (x, 1.4, D / 2 - 0.87), (pw - 1.1, 2.4, 0.16))
        m.box("Panel", (x, 4.9, D / 2 - 0.87), (pw - 1.1, 5.6, 0.16))
    m.box("Coral", (0, 4.1, D / 2 - 0.9), (W - 0.4, 0.5, 0.24))
    # half walls down the sides, capped
    for s in (-1, 1):
        x = s * (W / 2 - 0.4)
        m.box("Navy", (x, 0.5, 0), (0.7, 3.6, D - 5.4))
        m.box("Cream", (x, 4.1, 0), (1.1, 0.35, D - 5.4))
        for i in range(5):
            z = -D / 2 + 6.4 + i * 7.8
            m.box("Panel", (x - s * 0.42, 1.2, z), (0.16, 2.3, 6.2))
    # the roof: a shallow lean with ribs, a fascia with scallops of color, and gutters
    lean = turn_x(-3)
    with m.at(kit.move(0, 13.2, -0.5) @ lean):
        m.box("Cream", (0, 0, 0), (W + 4, 0.55, D + 5))
        for i in range(12):
            m.box("Steel", (-W / 2 - 1 + i * (W + 2) / 11, 0.55, 0), (0.35, 0.22, D + 4.6))
        front = -(D + 5) / 2 - 0.22
        m.box("Navy", (0, -0.75, front), (W + 4.4, 1.5, 0.4))
        flags = 26
        fw = (W + 4) / flags
        for i in range(flags):
            x = -(W + 4) / 2 + fw * (i + 0.5)
            half = fw / 2 - 0.08
            m.prism("Coral" if i % 2 else "Gold", [(x - half, -0.8), (x - half, -1.7), (x - half * 0.5, -2.05), (x + half * 0.5, -2.05), (x + half, -1.7), (x + half, -0.8)], front - 0.42, front - 0.24, axis="z")
    # the name board on the roof's front edge, held up behind
    z = -D / 2 - 2.6
    m.box("Navy", (0, 14.0, z), (26, 4.4, 0.5))
    for y in (13.65, 18.4):
        m.box("Gold", (0, y, z), (27, 0.35, 0.8))
    for s in (-1, 1):
        m.box("Gold", (s * 13.25, 14.0, z), (0.5, 4.4, 0.8))
        m.beam("Steel", (s * 9, 17.4, z + 0.3), (s * 9, 14.1, z + 4.6), 0.3, 0.3)
    # shades for the lamps
    for x, lz in ((-19, -2), (-3, -2), (18, 8), (-15, 13), (26, -6)):
        m.box("Steel", (x, 12.1, lz), (0.12, 0.9, 0.12))
        m.lathe("Navy", (x, 11.6, lz), [(1.25, 0.0), (1.3, 0.06), (0.5, 0.62), (0.18, 0.66)], 20)
    return m


def pool_table():
    m = Model("PoolTable")
    m.mat("Wood", WOOD_DARK, "Paint", angle=40)
    m.mat("Rail", WOOD, "Paint", angle=40)
    m.mat("Cloth", FELT, "Trim", angle=30)
    m.mat("Dark", DARK, "Trim", angle=40)
    m.mat("Gold", GOLD, "Metal", angle=40)
    bed, hx, hz = 3.1, 4.4, 2.2
    m.box("Cloth", (0, bed - 0.3, 0), (hx * 2 + 0.3, 0.3, hz * 2 + 0.3))
    m.box("Wood", (0, bed - 1.25, 0), (hx * 2 + 0.7, 0.93, hz * 2 + 0.7))
    m.box("Rail", (0, bed - 1.45, 0), (hx * 2 + 0.95, 0.2, hz * 2 + 0.95))
    pocket = 0.42
    # cushions between the pockets, and wooden rails over them
    for s in (-1, 1):
        for t in (-1, 1):
            a, b = pocket, hx - pocket + 0.05
            m.box("Cloth", (t * (a + b) / 2, bed, s * (hz + 0.09)), (b - a, 0.24, 0.18))
            m.box("Rail", (t * (a + b) / 2, bed - 0.3, s * (hz + 0.46)), (b - a, 0.62, 0.55))
            for k in range(3):
                m.box("Gold", (t * (a + (b - a) * (k + 1) / 4), bed + 0.325, s * (hz + 0.48)), (0.09, 0.012, 0.09), turn=turn_y(45))
        m.box("Cloth", (s * (hx + 0.09), bed, 0), (0.18, 0.24, hz * 2 - pocket * 2))
        m.box("Rail", (s * (hx + 0.46), bed - 0.3, 0), (0.55, 0.62, hz * 2 - pocket * 2))
    # pockets: a dark cup with a brass collar at the back
    for px, pz in ((-hx, -hz), (hx, -hz), (-hx, hz), (hx, hz), (0, -hz - 0.04), (0, hz + 0.04)):
        m.lathe("Dark", (px, bed, pz), [(0.0, 0.012), (0.33, 0.012), (0.33, 0.006)], 20)
        sx, sz = math.copysign(1, px), math.copysign(1, pz)
        if px == 0:
            m.box("Gold", (0, bed - 0.32, sz * (hz + 0.555)), (0.82, 0.66, 0.4))
        else:
            # round the corner from one rail's end to the other's, cut away for the pocket
            shape = [(-0.36, 0.19), (-0.36, 0.755), (0.5, 0.755), (0.755, 0.5), (0.755, -0.41), (0.19, -0.41), (0.33, 0.1), (0.24, 0.24), (0.1, 0.33)]
            m.prism("Gold", [(sx * (hx + x), sz * (hz + z)) for x, z in shape], bed - 0.32, bed + 0.34, axis="y")
    # turned legs
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.lathe("Wood", (sx * (hx - 0.35), 0, sz * (hz - 0.3)), [(0.0, 0), (0.42, 0), (0.42, 0.2), (0.26, 0.36), (0.24, 0.7), (0.4, 1.15), (0.42, 1.35), (0.3, 1.5), (0.3, 1.62), (0.0, 1.62)], 18)
    return m


def dart_board():
    m = Model("DartBoard")
    m.mat("Wood", WOOD, "Paint", angle=40)
    m.mat("Dark", DARK, "Trim", angle=40)
    m.mat("Cream", CREAM, "Trim", angle=30)
    m.mat("Red", CORAL, "Trim", angle=30)
    m.mat("Green", TEAL, "Trim", angle=30)
    m.mat("Chalk", rgb(48, 62, 60), "Trim", angle=30)
    R = 1.5
    # a cabinet with its doors open, a slate on each
    m.box("Wood", (0, -2.2, 0.32), (4.4, 4.4, 0.3))
    for s in (-1, 1):
        with m.at(kit.move(s * 2.2, 0, 0.2) @ turn_y(s * 14)):
            m.box("Wood", (s * 1.1, -2.2, 0), (2.2, 4.4, 0.24))
            m.box("Chalk", (s * 1.1, -1.85, -0.16), (1.7, 3.7, 0.1))
    n = 20

    def ring(mat, r0, r1, z, wedge):
        # one wedge of a ring, standing just proud of the board behind
        a0, a1 = (wedge - 0.5) / n * math.tau, (wedge + 0.5) / n * math.tau
        am = (a0 + a1) / 2
        pts = [(r * math.sin(a), r * math.cos(a)) for r, a in ((r0, a0), (r0, am), (r0, a1), (r1, a1), (r1, am), (r1, a0))]
        m.prism(mat, pts, z, z + 0.05, axis="z")

    # the board: a dark rim, then wedges of color
    rim = [(R * 1.18 * math.sin(i / 40 * math.tau), R * 1.18 * math.cos(i / 40 * math.tau)) for i in range(40)]
    m.prism("Dark", rim, 0.03, 0.17, axis="z")
    for i in range(n):
        plain, bright = ("Dark", "Red") if i % 2 == 0 else ("Cream", "Green")
        ring(bright, R * 0.92, R, -0.02, i)
        if plain == "Cream":
            ring(plain, R * 0.65, R * 0.92, -0.02, i)
            ring(plain, R * 0.105, R * 0.57, -0.02, i)
        ring(bright, R * 0.57, R * 0.65, -0.02, i)
    disc = lambda r: [(r * math.sin(i / 20 * math.tau), r * math.cos(i / 20 * math.tau)) for i in range(20)]
    m.prism("Green", disc(R * 0.105), -0.02, 0.03, axis="z")
    m.prism("Red", disc(R * 0.05), -0.04, -0.02, axis="z")
    return m


def cabinet():
    m = Model("ArcadeCabinet")
    m.mat("Body", DARK, "Paint", angle=40)
    m.mat("Side", NAVY_LIGHT, "Paint", angle=40)
    m.mat("Teal", TEAL, "Paint", angle=40)
    m.mat("Coral", CORAL, "Paint", angle=50)
    m.mat("Gold", GOLD, "Paint", angle=50)
    m.mat("Steel", STEEL, "Metal", angle=50)
    side = [(-1.35, 0), (1.3, 0), (1.3, 7.75), (-0.68, 7.75), (-0.68, 6.6), (-0.1, 6.3), (-0.1, 3.75), (-1.35, 3.25)]
    for s in (-1, 1):
        m.prism("Side", side, s * 1.4 - 0.1, s * 1.4 + 0.1, axis="x")
        stripe = [(-1.1, 0.5), (-0.6, 0.5), (1.1, 6.8), (0.6, 6.8)]
        m.prism("Teal", stripe, s * 1.52 - 0.02, s * 1.52 + 0.02, axis="x")
    inner = 2.6
    m.box("Body", (0, 0.1, 0.1), (inner, 3.0, 2.5))
    m.box("Body", (0, 3.1, 0.75), (inner, 4.5, 0.95))
    m.prism("Coral", [(-1.28, 3.1), (0.25, 3.3), (0.25, 3.7), (-0.1, 3.68), (-1.28, 3.26)], -inner / 2, inner / 2, axis="x")
    # the marquee, over the screen, where the name goes
    m.box("Gold", (0, 6.72, 0.26), (inner, 0.95, 1.8))
    m.box("Body", (0, 6.3, 0.35), (inner, 0.4, 1.2))
    # around the screen: BacklotProps puts the glass in at z 0.03
    m.box("Teal", (0, 3.75, 0.12), (inner, 0.16, 0.3))
    m.box("Teal", (0, 6.12, 0.12), (inner, 0.16, 0.3))
    # stick and buttons
    rod(m, "Steel", (-0.6, 3.75, -0.7), 0.07, 0.7, "y", 12)
    m.lathe("Gold", (-0.6, 4.0, -0.7), [(0.0, 0), (0.15, 0.05), (0.2, 0.18), (0.15, 0.31), (0.0, 0.36)], 16)
    for i, mat in enumerate(("Teal", "Gold", "Teal")):
        x = 0.1 + i * 0.42
        m.lathe(mat, (x, 3.32 + (0.03 if i == 1 else 0), -0.72 + (0.1 if i == 1 else 0)), [(0.17, 0), (0.17, 0.14), (0.12, 0.18), (0.0, 0.18)], 16)
    # coin door
    m.box("Steel", (0, 0.9, -1.2), (1.1, 1.3, 0.12))
    for s in (-1, 1):
        m.box("Gold", (s * 0.26, 1.5, -1.29), (0.26, 0.4, 0.08))
    return m


def jukebox():
    m = Model("Jukebox")
    m.mat("Wood", WOOD, "Paint", angle=40)
    m.mat("Dark", WOOD_DARK, "Paint", angle=40)
    m.mat("Coral", CORAL, "Paint", angle=40)
    m.mat("Gold", GOLD, "Metal", angle=40)
    m.mat("Teal", TEAL, "Paint", angle=40)
    m.mat("Glass", rgb(255, 224, 160), "Paint", angle=40)
    m.mat("Black", DARK, "Trim", angle=40)

    def arch(w, base, spring, steps=14):
        pts = [(w, base)]
        for i in range(steps + 1):
            a = math.pi * i / steps
            pts.append((w * math.cos(a), spring + w * math.sin(a)))
        pts.append((-w, base))
        return pts

    m.box("Dark", (0, 0, 0), (3.5, 0.35, 2.1))
    m.prism("Wood", arch(1.6, 0.35, 4.0), -0.8, 0.85, axis="z")
    m.prism("Coral", arch(1.42, 0.5, 4.0), -0.94, -0.8, axis="z")
    m.prism("Gold", arch(1.2, 0.65, 4.0), -1.02, -0.94, axis="z")
    m.prism("Glass", arch(1.05, 3.0, 4.0), -1.1, -1.02, axis="z")
    # records on a rack behind the arch window
    for i in range(5):
        x = -0.62 + i * 0.31
        rod(m, "Black", (x, 3.7, -1.13 - i * 0.012), 0.36, 0.06 + i * 0.024, "z", 20)
        rod(m, "Teal" if i % 2 else "Coral", (x, 3.7, -1.19 - i * 0.024), 0.13, 0.03, "z", 16)
    # the grille
    m.box("Black", (0, 0.8, -1.06), (1.9, 1.7, 0.08))
    for i in range(7):
        m.box("Gold", (-0.78 + i * 0.26, 0.85, -1.13), (0.08, 1.6, 0.07))
    # keys to choose with
    for i in range(6):
        m.box("Coral" if i % 2 else "Teal", (-0.75 + i * 0.3, 2.62, -1.08), (0.22, 0.24, 0.12))
    return m


def meet_sign():
    m = Model("MeetSign")
    m.mat("Navy", NAVY, "Paint", angle=40)
    m.mat("Gold", GOLD, "Paint", angle=40)
    m.mat("Steel", STEEL, "Metal", angle=40)
    m.mat("White", CREAM, "Trim", angle=40)
    m.mat("Black", DARK, "Trim", angle=40)
    for s in (-1, 1):
        m.box("Black", (s * 4, 0, 0), (1.4, 0.4, 1.4))
        rod(m, "Steel", (s * 4, 5.2, 0.1), 0.24, 9.6, "y", 14)
        m.lathe("Gold", (s * 4, 10.0, 0.1), [(0.24, 0), (0.42, 0.1), (0.42, 0.3), (0.2, 0.5), (0, 0.55)], 16)
    m.box("Navy", (0, 4.8, -0.02), (9.0, 4.8, 0.44))
    for y in (4.45, 9.6):
        m.box("Gold", (0, y, 0), (9.6, 0.35, 0.66))
    for s in (-1, 1):
        m.box("Gold", (s * 4.65, 4.8, 0), (0.3, 4.8, 0.66))
    # a checkered strip under it
    n = 18
    for i in range(n):
        for j in range(2):
            m.box("White" if (i + j) % 2 else "Black", (-4.5 + (i + 0.5) * 0.5, 3.4 + j * 0.5, 0), (0.5, 0.5, 0.3))
    return m


def main():
    kit.style.reset_scene()
    roots = [make().finish() for make in (hall, pool_table, dart_board, cabinet, jukebox, meet_sign)]
    if "preview" in sys.argv:
        out = sys.argv[sys.argv.index("preview") + 1]
        for i, r in enumerate(roots[1:]):
            kit.place(r, 120 + i * 40, 3 if i == 1 else 0, 0)
        shots = {
            "hall": ((-46, 22, -70), (0, 6, 0), 32),
            "table": ((120 - 8, 8.5, -9), (120, 2.2, 0), 36),
            "darts": ((160 - 2.4, 4, -9), (160, 3, 0), 40),
            "cabinet": ((200 - 6, 7, -10), (200, 3.8, 0), 38),
            "jukebox": ((240 - 4, 5, -8), (240, 2.8, 0), 38),
            "sign": ((280 - 8, 7, -18), (280, 5.5, 0), 38),
        }
        for name, (a, b, lens) in shots.items():
            kit.shoot(out, name, a, b, lens, (800, 560))
        kit.reset(roots)
    kit.bundle(roots, "Backlot")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(kit.style.ART_DIR, "backlot.blend"))


if __name__ == "__main__":
    main()
