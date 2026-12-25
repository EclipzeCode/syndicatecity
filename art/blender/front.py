"""The furniture in a syndicate's headquarters. (The businesses that used to be here are in businesses.py.)

One FBX, art/export/bundles/Front.fbx, its parts named <Model>_<Part>, and a manifest beside it for
MeshImporter.adoptNamed. Laid out for Server/Vehicles/HqRooms. Everything stands on the ground with its front
toward -Z.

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
    makers = (sofa, war_table, trophy, vault, bench)
    roots = [make().finish() for make in makers]
    if "preview" in sys.argv:
        out = sys.argv[sys.argv.index("preview") + 1]
        for i, r in enumerate(roots):
            kit.place(r, i * 60, 0, 0)
        for i, r in enumerate(roots):
            x = i * 60
            kit.shoot(out, r.name, (x - 9, 8, -16), (x, 3, 0), 32, (560, 460))
        kit.reset(roots)
    kit.bundle(roots, "Front")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(kit.style.ART_DIR, "front.blend"))


if __name__ == "__main__":
    main()
