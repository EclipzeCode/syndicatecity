"""The odd loads that ride on a car's roof, and the police helicopter.

One FBX, art/export/bundles/Odd.fbx, its parts named <Model>_<Part>, and a manifest beside it for
MeshImporter.adoptStreet (which puts everything but a motorcycle in Environment). The loads stand on the
ground, front toward -Z; the helicopter is laid out round the middle of its cabin (OddProps in
Server/Vehicles). Its Rotor and TailRotor turn about their own middles, so each is even about its hub.

    blender --background --python art/blender/odd.py -- [preview <folder>]
"""

import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402
from kit import Model, move, rgb, turn_x, turn_y  # noqa: E402

DARK = rgb(44, 46, 54)
CREAM = rgb(244, 238, 224)
WOODY = rgb(150, 108, 64)


def oval(z, y, w, h, x=0.0, k=0.35, n=16):
    """A rounded cross-section across the model at z."""
    out = []
    for i in range(n):
        a = math.tau * (i + 0.5) / n
        c, s = math.cos(a), math.sin(a)
        p = 2 / (2 + k * 2)
        out.append((x + w / 2 * math.copysign(abs(c) ** p, c), y + h / 2 * math.copysign(abs(s) ** p, s), z))
    return out


def goat():
    m = Model("Goat")
    m.mat("Hide", CREAM, "Trim", angle=60)
    m.mat("Patch", rgb(150, 104, 70), "Trim", angle=60)
    m.mat("Horns", rgb(150, 128, 100), "Trim", angle=50)
    m.mat("Hoof", rgb(66, 56, 54), "Trim", bevel=0.03)
    m.mat("Eyes", rgb(34, 30, 32), "Trim", angle=50)
    # a round barrel of a body
    m.loft("Hide", [oval(1.42, 2.02, 0.5, 0.6), oval(1.25, 2.0, 0.98, 1.08), oval(0.6, 1.92, 1.32, 1.38), oval(-0.2, 1.9, 1.34, 1.42), oval(-0.85, 2.0, 1.12, 1.3), oval(-1.2, 2.15, 0.78, 0.9)])
    # neck, then a long face
    m.loft("Hide", [[(x, y, z) for x, y, z in ring] for ring in (
        oval(-0.75, 2.2, 0.8, 0.85), oval(-1.1, 2.62, 0.66, 0.74), oval(-1.35, 3.02, 0.62, 0.68), oval(-1.5, 3.2, 0.6, 0.62))])
    m.loft("Hide", [oval(-1.02, 3.3, 0.5, 0.46), oval(-1.25, 3.32, 0.72, 0.68), oval(-1.65, 3.22, 0.66, 0.62), oval(-2.05, 3.02, 0.48, 0.46), oval(-2.24, 2.96, 0.36, 0.32)])
    m.loft("Patch", [oval(-2.2, 2.96, 0.4, 0.36), oval(-2.34, 2.94, 0.36, 0.3), oval(-2.42, 2.94, 0.2, 0.16)])
    m.loft("Patch", [oval(0.95, 2.42, 0.6, 0.3), oval(0.5, 2.48, 1.0, 0.34), oval(-0.1, 2.46, 0.98, 0.36), oval(-0.5, 2.46, 0.56, 0.28)])
    m.cyl("Patch", (0, 2.76, -1.98), (0, 2.2, -1.9), 0.15, 0.03, seg=10)
    m.cyl("Patch", (0, 2.2, 1.36), (0, 2.72, 1.72), 0.16, 0.07, seg=10)
    for s in (-1, 1):
        m.tube("Horns", [(s * 0.17, 3.56, -1.3), (s * 0.21, 3.9, -1.2), (s * 0.28, 4.12, -0.94), (s * 0.36, 4.14, -0.64)], 0.085, seg=8)
        m.cyl("Hide", (s * 0.3, 3.42, -1.2), (s * 0.78, 3.28, -1.08), 0.13, 0.05, seg=10)
        m.cyl("Eyes", (s * 0.27, 3.4, -1.62), (s * 0.37, 3.41, -1.64), 0.09, seg=12)
        for z in (-0.78, 0.92):
            m.cyl("Hide", (s * 0.42, 1.7, z), (s * 0.42, 0.24, z), 0.22, 0.14, seg=12)
            m.cyl("Hoof", (s * 0.42, 0.28, z), (s * 0.42, 0, z), 0.165, 0.19, seg=12)
    return m


def piano():
    m = Model("Piano")
    m.mat("Case", rgb(62, 40, 38), "Paint", bevel=0.05)
    m.mat("Gold", rgb(214, 172, 84), "Metal", bevel=0.02)
    m.mat("Ivory", rgb(248, 244, 234), "Trim", bevel=0.02)
    m.mat("Ebony", rgb(34, 32, 36), "Trim", bevel=0.02)
    m.mat("Strap", rgb(236, 140, 50), "Trim", bevel=0.01)
    # the wing-shaped case, straight on the left with a long curve on the right
    plan = [(-2.45, -1.75), (2.45, -1.75), (2.45, -0.4), (2.3, 0.25), (1.75, 0.8), (1.1, 1.15), (0.75, 1.7), (0.45, 2.3), (-0.2, 2.72), (-1.1, 2.82), (-1.95, 2.62), (-2.45, 2.1)]
    m.prism("Case", plan, 1.8, 2.75)
    grown = [(x * 1.03, z * 1.03) for x, z in plan]
    m.prism("Case", grown, 2.76, 2.92)
    m.box("Case", (0, 1.72, -2.15), (4.9, 0.34, 0.8))
    for s in (-1, 1):
        m.box("Case", (s * 2.3, 2.07, -2.15), (0.3, 0.42, 0.8))
    m.box("Ivory", (0, 2.07, -2.18), (4.2, 0.13, 0.66))
    x = -1.95
    for i in range(14):
        if i % 7 not in (2, 6):
            m.box("Ebony", (x + 0.15 + i * 0.3 - 0.1, 2.2, -2.04), (0.14, 0.1, 0.36))
    m.box("Case", (0, 2.92, -1.2), (2.2, 0.7, 0.1), turn=turn_x(-14))
    for px, pz in ((-1.95, -1.4), (1.95, -1.4), (-0.85, 2.1)):
        m.cyl("Case", (px, 1.8, pz), (px, 0.35, pz), 0.24, 0.15, seg=12)
        m.cyl("Gold", (px, 0.36, pz), (px, 0, pz), 0.18, seg=12)
    # the pedals
    m.box("Case", (0, 0.4, -1.0), (0.7, 1.4, 0.16))
    for dx in (-0.2, 0, 0.2):
        m.box("Gold", (dx, 0.42, -1.2), (0.1, 0.06, 0.32))
    # a strap over the top, holding it on
    m.box("Strap", (0, 2.93, 0.35), (4.5, 0.05, 0.3))
    return m


def ice():
    m = Model("IceBlock")
    m.mat("Ice", rgb(176, 222, 246), "Glass", bevel=0.16, angle=40)
    m.mat("Frost", rgb(236, 248, 255), "Trim", bevel=0.06)
    m.mat("Pallet", rgb(176, 130, 86), "Wall", bevel=0.03)
    for z in (-1.7, 0, 1.7):
        m.box("Pallet", (0, 0, z), (4.2, 0.2, 0.42))
    for i in range(5):
        m.box("Pallet", (-1.76 + i * 0.88, 0.2, 0), (0.62, 0.12, 4.1))
    m.box("Ice", (0, 0.32, 0), (3.5, 2.5, 3.5), taper=0.94)
    m.box("Frost", (0.2, 2.83, -0.15), (2.4, 0.1, 2.0))
    m.box("Frost", (-0.9, 0.33, -1.8), (1.0, 0.2, 0.22))
    m.box("Frost", (1.1, 0.33, 1.82), (0.8, 0.16, 0.2))
    return m


def ticking():
    m = Model("TickingCrate")
    m.mat("Crate", WOODY, "Wall", bevel=0.03)
    m.mat("Frame", rgb(112, 76, 46), "Wall", bevel=0.04)
    m.mat("Band", rgb(244, 186, 48), "Trim", bevel=0.02)
    m.mat("Brass", rgb(222, 170, 76), "Metal", bevel=0.03, angle=45)
    m.mat("Face", rgb(250, 246, 234), "Trim", angle=45)
    m.mat("Hands", rgb(214, 60, 50), "Trim", bevel=0.01)
    m.box("Crate", (0, 0.12, 0), (2.7, 2.2, 2.7))
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.box("Frame", (sx * 1.32, 0, sz * 1.32), (0.38, 2.46, 0.38))
    for y in (0.0, 2.1):
        for s in (-1, 1):
            m.box("Frame", (0, y, s * 1.36), (2.3, 0.36, 0.26))
            m.box("Frame", (s * 1.36, y, 0), (0.26, 0.36, 2.3))
    for s in (-1, 1):
        m.box("Band", (0, 0.98, s * 1.36), (2.3, 0.4, 0.1))
        m.box("Band", (s * 1.36, 0.98, 0), (0.1, 0.4, 2.3))
    # a fat brass alarm clock on top, both faces showing
    m.cyl("Brass", (0, 3.45, -0.32), (0, 3.45, 0.32), 0.78, seg=28)
    for s in (-1, 1):
        m.cyl("Face", (0, 3.45, s * 0.3), (0, 3.45, s * 0.37), 0.64, seg=28)
        m.beam("Hands", (0, 3.45, s * 0.4), (0, 3.93, s * 0.4), 0.09, 0.05)
        m.beam("Hands", (0, 3.45, s * 0.4), (s * -0.3, 3.62, s * 0.4), 0.09, 0.05)
        m.cyl("Brass", (s * 0.42, 4.14, 0), (s * 0.55, 4.38, 0), 0.3, 0.16, seg=16)
        m.cyl("Brass", (s * 0.42, 2.92, 0), (s * 0.62, 2.45, 0), 0.1, seg=10)
    m.beam("Brass", (0, 4.2, 0), (0, 4.62, 0), 0.1)
    return m


def helicopter():
    m = Model("PoliceHelicopter")
    navy, white = rgb(42, 62, 118), rgb(240, 242, 246)
    m.mat("Body", navy, "Paint", angle=50)
    m.mat("White", white, "Paint", bevel=0.05, angle=45)
    m.mat("Gold", rgb(244, 190, 60), "Paint", bevel=0.02)
    m.mat("Glass", rgb(70, 104, 140), "Glass", angle=60)
    m.mat("Dark", DARK, "Trim", bevel=0.04, angle=45)
    m.mat("Rotor", rgb(58, 60, 68), "Trim", bevel=0.02)
    m.mat("TailRotor", rgb(58, 60, 68), "Trim", bevel=0.02)
    m.mat("Lamp", rgb(255, 250, 232), "Headlight", angle=50)
    m.mat("Red", rgb(232, 60, 50), "Taillight", angle=50)
    m.mat("Blue", rgb(60, 120, 240), "Headlight", angle=50)
    # an egg of a cabin: glass nose, then the body back to the boom
    m.loft("Glass", [oval(-5.6, -0.5, 0.5, 0.5, k=0.1), oval(-5.3, -0.45, 1.7, 1.5, k=0.12), oval(-4.6, -0.25, 3.0, 2.7, k=0.15), oval(-3.7, -0.05, 3.95, 3.6, k=0.2), oval(-2.6, 0.08, 4.45, 4.15, k=0.25)])
    m.loft("Body", [oval(-2.6, 0.08, 4.6, 4.3, k=0.25), oval(-1.4, 0.1, 4.8, 4.5, k=0.28), oval(0.8, 0.12, 4.75, 4.45, k=0.28), oval(2.4, 0.4, 4.1, 3.8, k=0.25), oval(3.7, 0.9, 2.7, 2.6, k=0.2), oval(4.6, 1.15, 1.7, 1.75, k=0.15)])
    # the chin under the glass
    m.loft("Body", [oval(-5.0, -1.35, 1.2, 0.5), oval(-4.2, -1.5, 2.6, 0.9), oval(-2.5, -1.55, 3.6, 1.2)])
    m.loft("White", [oval(4.5, 1.15, 1.72, 1.77, k=0.1), oval(8.0, 1.5, 1.16, 1.2, k=0.1), oval(13.0, 1.95, 0.72, 0.8, k=0.1)])
    # the windshield's post, doors and a gold line
    m.box("Dark", (0, 0.9, -4.12), (0.18, 0.16, 2.5), turn=turn_x(-42))
    for s in (-1, 1):
        m.box("Glass", (s * 2.34, 0.45, -0.4), (0.22, 1.35, 2.5))
        m.box("Gold", (s * 2.4, -0.5, 0), (0.1, 0.24, 4.4))
        m.box("White", (s * 2.38, -1.05, 0), (0.12, 0.36, 4.0))
        # skids on two bent legs each
        m.tube("Dark", [(s * 2.3, -2.75, -4.6), (s * 2.3, -3.25, -4.0), (s * 2.3, -3.25, 3.6)], 0.17, seg=10)
        for z in (-1.9, 1.9):
            m.beam("Dark", (s * 1.5, -1.8, z), (s * 2.3, -3.22, z), 0.24)
        # tail plane
        m.box("Body", (s * 1.2, 1.78, 10.6), (2.0, 0.18, 1.3))
        m.box("Gold", (s * 2.22, 1.5, 10.6), (0.16, 0.8, 1.5))
    m.prism("Body", [(11.8, 1.6), (13.4, 5.2), (14.6, 5.2), (14.0, 2.2), (13.8, 0.4), (12.6, 0.7)], -0.16, 0.16, axis="x")
    m.cyl("Dark", (0.12, 3.0, 13.6), (0.5, 3.0, 13.6), 0.2, seg=14)
    # the engine housing and mast
    m.loft("Body", [oval(-1.7, 2.5, 1.3, 0.7), oval(-0.9, 2.75, 2.0, 1.3), oval(1.4, 2.7, 1.9, 1.3), oval(2.9, 2.2, 1.0, 0.8)])
    m.cyl("Dark", (0, 3.2, 0), (0, 4.3, 0), 0.28, seg=14)
    for s in (-1, 1):
        m.cyl("Dark", (s * 0.85, 2.7, 1.5), (s * 1.15, 2.85, 2.7), 0.28, 0.32, seg=14)
    # rotors, even about their hubs
    m.cyl("Rotor", (0, 4.2, 0), (0, 4.62, 0), 0.62, 0.5, seg=18)
    for i in range(4):
        with m.at(turn_y(90 * i)):
            m.box("Rotor", (0, 4.38, -6.1), (0.78, 0.11, 11.4))
    m.cyl("TailRotor", (0.44, 3.0, 13.6), (0.74, 3.0, 13.6), 0.24, seg=14)
    for i in range(2):
        with m.at(move(0.6, 3.0, 13.6) @ turn_x(90 * i)):
            m.box("TailRotor", (0, -1.7, 0), (0.09, 3.4, 0.36))
    # the searchlight under the nose, and the lights on its belly and tail
    m.cyl("Dark", (0, -1.95, -3.4), (0, -2.3, -3.4), 0.2, seg=12)
    m.cyl("Dark", (0, -2.55, -2.9), (0, -2.85, -3.75), 0.42, 0.56, seg=18)
    m.cyl("Lamp", (0, -2.83, -3.7), (0, -2.88, -3.84), 0.5, seg=18)
    m.cyl("Red", (-0.7, -2.1, 0.5), (-0.7, -2.42, 0.5), 0.26, 0.2, seg=14)
    m.cyl("Blue", (0.7, -2.1, 0.5), (0.7, -2.42, 0.5), 0.26, 0.2, seg=14)
    return m


def main():
    kit.style.reset_scene()
    roots = [make().finish() for make in (goat, piano, ice, ticking, helicopter)]
    if "preview" in sys.argv:
        out = sys.argv[sys.argv.index("preview") + 1]
        for i, r in enumerate(roots[:4]):
            kit.place(r, i * 7 - 10, 0, 0)
        kit.place(roots[4], 200, 6, 0)
        shots = {
            "loads": ((-3, 7, -21), (0.5, 1.9, 0), 34),
            "goat": ((-15, 4.5, -6), (-10, 2.2, 0), 40),
            "piano": ((-8.5, 6.5, -7.5), (-3, 1.8, 0), 36),
            "heli_front": ((200 - 17, 9, -19), (200, 6.5, 2), 30),
            "heli_back": ((200 + 20, 12, 26), (200, 6.5, 4), 30),
        }
        for name, (a, b, lens) in shots.items():
            kit.shoot(out, name, a, b, lens, (960, 620))
        kit.reset(roots)
    kit.bundle(roots, "Odd")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(kit.style.ART_DIR, "odd.blend"))


if __name__ == "__main__":
    main()
