"""What street racing and stunts need: a motorcycle, a stunt ramp, a race sign and a speed trap.

One FBX, art/export/bundles/Street.fbx, its parts named <Model>_<Part>, and a manifest beside it for
MeshImporter.adoptStreet. The motorcycle is laid out round its chassis like the cars (Config.Vehicles
.Types.Motorcycle: the road is 2.2 below the middle, wheels 1.3 across the radius at z -2.75 and
2.75, CarFactory.BikeHolds for the bars and pegs); the rest stand on the ground, front toward -Z, and
fit Server/Vehicles/StreetProps.

    blender --background --python art/blender/street.py -- [preview <folder>]
"""

import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402
from kit import Model, move, rgb, turn_x, turn_y  # noqa: E402

DARK = rgb(44, 46, 54)
CHROME = rgb(196, 200, 208)
CREAM = rgb(244, 240, 228)
ORANGE = rgb(255, 140, 40)
R = 1.3
AXLE_Y = -2.2 + R
FRONT, REAR = -2.75, 2.75


def ring(m, key, z, profile, seg=30):
    """A (radius, x) outline turned round a wheel's axle; the outline closes on itself."""
    n = len(profile)
    pts = [(x, AXLE_Y + r * math.sin(math.tau * i / seg), z + r * math.cos(math.tau * i / seg)) for r, x in profile for i in range(seg)]
    faces = [(k * seg + i, k * seg + (i + 1) % seg, ((k + 1) % n) * seg + (i + 1) % seg, ((k + 1) % n) * seg + i) for k in range(n) for i in range(seg)]
    m.add(key, pts, faces)


def section(z, y, w, h, k=0.42, n=14):
    """A rounded cross-section across the bike."""
    out = []
    for i in range(n):
        a = math.tau * (i + 0.5) / n
        c, s = math.cos(a), math.sin(a)
        p = 2 / (2 + k * 2)
        out.append((w / 2 * math.copysign(abs(c) ** p, c), y + h / 2 * math.copysign(abs(s) ** p, s), z))
    return out


def motorcycle():
    m = Model("Motorcycle")
    m.mat("Body", rgb(220, 60, 50), "Paint", angle=50)
    m.mat("Stripe", CREAM, "Paint")
    m.mat("Frame", DARK, "Trim", bevel=0.025)
    m.mat("Engine", rgb(92, 96, 106), "Metal", bevel=0.03)
    m.mat("Chrome", CHROME, "Hubcap", angle=45)
    m.mat("Saddle", rgb(92, 62, 46), "Trim", angle=55)
    m.mat("Grips", rgb(34, 34, 38), "Tire", angle=50)
    m.mat("Headlight", rgb(255, 244, 214), "Headlight", angle=50)
    m.mat("Taillight", rgb(220, 40, 40), "Taillight", bevel=0.04)
    for name, z, width in (("F", FRONT, 0.56), ("R", REAR, 0.74)):
        tire, rim = f"Wheel{name}", f"Wheel{name}Rim"
        m.mat(tire, rgb(40, 40, 46), "Tire", angle=28)
        m.mat(rim, CHROME, "Hubcap", angle=30)
        w = width / 2
        ring(m, tire, z, [(R * 0.70, -w * 0.72), (R * 0.84, -w), (R * 0.955, -w * 0.78), (R, -w * 0.3), (R, w * 0.3), (R * 0.955, w * 0.78), (R * 0.84, w), (R * 0.70, w * 0.72)])
        ring(m, rim, z, [(R * 0.60, -w * 0.56), (R * 0.695, -w * 0.74), (R * 0.695, w * 0.74), (R * 0.60, w * 0.56)])
        m.cyl(rim, (-w * 0.95, AXLE_Y, z), (w * 0.95, AXLE_Y, z), 0.24, seg=14)
        # five fat spokes, run into the hub and the rim
        for i in range(5):
            a = math.tau * i / 5
            u = (0, math.sin(a), math.cos(a))
            a0 = (0, AXLE_Y + u[1] * 0.17, z + u[2] * 0.17)
            b0 = (0, AXLE_Y + u[1] * R * 0.63, z + u[2] * R * 0.63)
            m.beam(rim, a0, b0, w * 0.6, 0.2)

    # the tank: fat over the engine, narrow by the saddle, with a cream band down each side
    tank = [(-1.62, 0.98, 0.46, 0.44), (-1.42, 1.0, 0.86, 0.78), (-0.95, 1.02, 1.12, 0.98), (-0.4, 0.98, 1.08, 0.92), (0.1, 0.86, 0.8, 0.66), (0.32, 0.8, 0.6, 0.5)]
    m.loft("Body", [section(*t) for t in tank])
    for s in (-1, 1):
        m.loft("Stripe", [[(s * (w / 2 + o), y + dy, z) for o, dy in ((-0.05, -0.1), (0.035, -0.09), (0.035, 0.09), (-0.05, 0.1))] for z, y, w, _ in tank[1:5]])
    m.cyl("Chrome", (0, 1.44, -0.85), (0, 1.58, -0.87), 0.17, seg=14)
    # tail and side covers
    m.loft("Body", [section(*t) for t in ((2.5, 0.62, 0.62, 0.34), (2.95, 0.72, 0.72, 0.44), (3.35, 0.82, 0.6, 0.4), (3.55, 0.88, 0.36, 0.24))])
    for s in (-1, 1):
        m.prism("Body", [(0.35, 0.42), (1.35, 0.42), (1.15, -0.3), (0.55, -0.3)], s * 0.36, s * 0.5, "x")
    # fenders, close over the tires
    for z, half, a0, a1 in ((FRONT, 0.36, 40, 150), (REAR, 0.45, 25, 140)):
        rings = []
        for i in range(12):
            a = math.radians(a0 + (a1 - a0) * i / 11)
            if z > 0:
                a = math.pi - a
            rings.append([(x, AXLE_Y + r * math.sin(a), z + r * math.cos(a)) for r, x in ((R + 0.1, -half), (R + 0.2, -half * 0.7), (R + 0.2, half * 0.7), (R + 0.1, half), (R + 0.12, half * 0.6), (R + 0.12, -half * 0.6))])
        m.loft("Body", rings)
    # the saddle, stepped up for whoever's behind
    m.loft("Saddle", [section(*t) for t in ((0.22, 0.62, 0.5, 0.24), (0.45, 0.62, 0.86, 0.36), (1.1, 0.6, 1.04, 0.38), (1.5, 0.68, 0.98, 0.42), (1.8, 0.86, 0.9, 0.42), (2.5, 0.92, 0.84, 0.36), (2.9, 0.98, 0.6, 0.26))])
    # the frame
    for s in (-1, 1):
        m.tube("Frame", [(s * 0.2, 0.75, -1.72), (s * 0.34, -0.2, -1.5), (s * 0.4, -1.12, -0.95), (s * 0.4, -1.2, 0.3), (s * 0.42, -0.75, 1.0), (s * 0.34, 0.36, 1.3), (s * 0.3, 0.5, 2.7)], 0.085, 8)
        m.beam("Frame", (s * 0.52, -0.72, 0.85), (s * 0.52, AXLE_Y, REAR), 0.15, 0.24)
        # shocks: a spring round a rod
        m.cyl("Chrome", (s * 0.6, AXLE_Y + 0.15, 2.5), (s * 0.44, 0.44, 1.95), 0.05, seg=8)
        for i in range(6):
            t = 0.22 + i * 0.12
            a = [p + (q - p) * t for p, q in zip((s * 0.6, AXLE_Y + 0.15, 2.5), (s * 0.44, 0.44, 1.95))]
            b = [p + (q - p) * (t + 0.05) for p, q in zip((s * 0.6, AXLE_Y + 0.15, 2.5), (s * 0.44, 0.44, 1.95))]
            m.cyl("Engine", a, b, 0.13, seg=10)
        # pegs, where the feet go
        m.cyl("Frame", (s * 0.4, -1.2, -0.45), (s * 1.12, -1.2, -0.45), 0.08, seg=8)
        m.cyl("Frame", (s * 0.42, -0.98, 1.72), (s * 1.08, -0.98, 1.72), 0.07, seg=8)
        m.beam("Frame", (s * 0.44, -0.7, 1.1), (s * 0.44, -0.98, 1.72), 0.1, 0.14)
        # forks, from the axle to the bars
        m.cyl("Chrome", (s * 0.42, AXLE_Y, FRONT), (s * 0.42, 0.5, -2.12), 0.1, seg=12)
        m.cyl("Frame", (s * 0.42, 0.42, -2.155), (s * 0.42, 1.36, -1.72), 0.135, seg=12)
        m.cyl("Engine", (s * 0.3, AXLE_Y, FRONT), (s * 0.54, AXLE_Y, FRONT), 0.15, seg=12)
        m.cyl("Engine", (s * 0.4, AXLE_Y, REAR), (s * 0.64, AXLE_Y, REAR), 0.16, seg=12)
        # exhausts: down from the cylinders and back, one each side
        m.tube("Chrome", [(s * 0.3, -0.15, -0.95), (s * 0.5, -0.5, -1.22), (s * 0.66, -1.0, -1.0), (s * 0.72, -1.28, -0.3), (s * 0.74, -1.3, 0.9)], 0.13, 10)
        m.cyl("Chrome", (s * 0.75, -1.31, 0.8), (s * 0.82, -1.12, 3.05), 0.15, 0.24, seg=14)
        m.cyl("Frame", (s * 0.82, -1.12, 3.05), (s * 0.822, -1.115, 3.12), 0.17, seg=14)
    m.box("Frame", (0, 0.36, -2.12), (1.1, 0.16, 0.36), turn_x(-24))
    m.box("Frame", (0, 1.28, -1.75), (1.1, 0.16, 0.36), turn_x(-24))
    # the engine: a case, two finned cylinders in a V
    m.box("Engine", (0, -1.22, -0.15), (0.72, 0.78, 1.5))
    m.cyl("Engine", (-0.5, -0.8, 0.28), (0.5, -0.8, 0.28), 0.4, seg=18)
    m.cyl("Chrome", (-0.56, -0.8, 0.28), (0.56, -0.8, 0.28), 0.26, seg=18)
    for lean, z in ((-24, -0.45), (24, 0.12)):
        with m.at(move(0, -0.46, z) @ turn_x(lean)):
            m.cyl("Engine", (0, 0, 0), (0, 0.82, 0), 0.24, seg=14)
            for i in range(5):
                m.box("Engine", (0, 0.1 + i * 0.145, 0), (0.66, 0.075, 0.62))
            m.box("Chrome", (0, 0.8, 0), (0.56, 0.16, 0.54))
    # bars, out to where the hands are
    m.tube("Chrome", [(-1.36, 1.72, -1.6), (-0.8, 1.76, -1.78), (-0.4, 1.54, -1.8), (0.4, 1.54, -1.8), (0.8, 1.76, -1.78), (1.36, 1.72, -1.6)], 0.07, 8)
    for s in (-1, 1):
        m.cyl("Grips", (s * 0.98, 1.745, -1.722), (s * 1.42, 1.716, -1.581), 0.115, seg=12)
        # mirrors
        m.tube("Frame", [(s * 0.78, 1.8, -1.78), (s * 0.9, 2.1, -1.86), (s * 1.05, 2.22, -1.86)], 0.035, 6)
        m.cyl("Frame", (s * 1.12, 2.24, -1.94), (s * 1.12, 2.24, -1.82), 0.2, seg=16)
        m.cyl("Chrome", (s * 1.12, 2.24, -1.82), (s * 1.12, 2.24, -1.8), 0.165, seg=16)
    # the lamp in its bowl, and a clock above it
    m.cyl("Frame", (0, 0.98, -2.1), (0, 0.98, -2.42), 0.22, 0.42, seg=20)
    m.cyl("Chrome", (0, 0.98, -2.42), (0, 0.98, -2.5), 0.44, seg=20)
    m.cyl("Headlight", (0, 0.98, -2.5), (0, 0.98, -2.56), 0.36, 0.3, seg=20)
    with m.at(move(0, 1.62, -1.96) @ turn_x(-35)):
        m.cyl("Frame", (0, 0, 0), (0, 0.16, 0), 0.24, seg=16)
        m.cyl("Stripe", (0, 0.16, 0), (0, 0.18, 0), 0.19, seg=16)
    m.box("Taillight", (0, 0.74, 3.6), (0.46, 0.2, 0.14))
    m.box("Frame", (0, 0.05, 3.62), (0.7, 0.42, 0.06), turn_x(-12))
    m.box("Frame", (0, 0.4, 3.52), (0.14, 0.32, 0.1))
    return m


def ramp():
    """Sixteen wide, twenty-eight long, nine and a half high; the way up is toward -Z from z = 0."""
    m = Model("StuntRamp")
    m.mat("Deck", ORANGE, "Paint")
    m.mat("Stripe", CREAM, "Paint")
    m.mat("Frame", DARK, "Metal", bevel=0.05)
    m.mat("Wood", rgb(168, 122, 82), "Wall", bevel=0.04)
    slope = 9.5 / 28

    def on(z, lift=0.0):
        return z * slope + lift

    # the deck lies just over the wedge the wheels are on
    m.slab("Deck", [(-8, on(0.4, 0.05), -0.4), (8, on(0.4, 0.05), -0.4), (8, on(28, 0.05), -28), (-8, on(28, 0.05), -28)], 0.3)
    for i in range(3):
        z = 5 + i * 8
        for s in (-1, 1):
            # chevrons, pointing up it
            m.slab("Stripe", [(0, on(z + 3.4, 0.215), -z - 3.4), (0, on(z + 5.0, 0.215), -z - 5.0), (s * 6, on(z + 1.6, 0.215), -z - 1.6), (s * 6, on(z, 0.215), -z)], 0.03)
    for s in (-1, 1):
        m.beam("Frame", (s * 8.12, on(0.6, 0.12), -0.6), (s * 8.12, on(28, 0.12), -28), 0.24, 0.5)
        for z in (7, 14, 21, 27.7):
            m.box("Wood", (s * 7.5, 0, -z), (0.6, on(z) - 0.15, 0.6))
        for z0, z1 in ((7, 14), (14, 21), (21, 27.7)):
            m.beam("Wood", (s * 7.9, 0.5, -z0), (s * 7.9, on(z1) - 0.7, -z1), 0.2, 0.42)
        m.box("Frame", (s * 7.5, 0, -14), (0.9, 0.16, 28))
    for z in (14, 21, 27.7):
        m.beam("Wood", (-7.2, on(z) - 0.75, -z), (7.2, on(z) - 0.75, -z), 0.3, 0.6)
    m.beam("Wood", (-7.1, 0.5, -28.05), (7.1, on(27.7) - 1.3, -28.05), 0.2, 0.42)
    m.beam("Wood", (7.1, 0.5, -27.3), (-7.1, on(27.7) - 1.3, -27.3), 0.2, 0.42)
    return m


def race_sign():
    m = Model("RaceSign")
    m.mat("Frame", DARK, "Metal", bevel=0.05)
    m.mat("Trim", rgb(255, 204, 51), "Paint", bevel=0.05)
    m.mat("Back", rgb(52, 54, 62), "Wall")
    m.mat("Light", CREAM, "Paint", bevel=0.03)
    m.mat("Dark", rgb(38, 40, 48), "Paint", bevel=0.03)
    for s in (-1, 1):
        m.cyl("Frame", (s * 4.6, 0, 0.45), (s * 4.6, 12.6, 0.45), 0.28, seg=14)
        m.lathe("Trim", (s * 4.6, 12.6, 0.45), [(0.3, 0), (0.44, 0.2), (0.36, 0.55), (0.02, 0.75)], 14)
        m.lathe("Frame", (s * 4.6, 0, 0.45), [(0.8, 0), (0.8, 0.2), (0.4, 0.6)], 14)
    m.box("Back", (0, 5.6, 0.0), (10.4, 5.7, 0.24))
    for y in (5.2, 11.3):
        m.box("Trim", (0, y, -0.05), (11.2, 0.4, 0.6))
    for s in (-1, 1):
        m.box("Trim", (s * 5.4, 5.6, -0.05), (0.4, 5.7, 0.6))
    # a checkered banner over it
    for i in range(10):
        for j in range(2):
            m.box("Light" if (i + j) % 2 else "Dark", (-3.87 + i * 0.86, 11.8 + j * 0.62, 0.1), (0.84, 0.6, 0.26 if (i + j) % 2 else 0.22))
    return m


def speed_trap():
    m = Model("SpeedTrap")
    m.mat("Frame", DARK, "Metal", bevel=0.05)
    m.mat("Body", rgb(240, 180, 40), "Paint", bevel=0.1)
    m.mat("Glass", rgb(40, 52, 72), "Glass")
    m.mat("Light", CREAM, "Paint", bevel=0.04)
    m.lathe("Frame", (0, 0, 0), [(1.0, 0), (1.0, 0.25), (0.42, 0.7)], 16)
    m.cyl("Frame", (0, 0.6, 0), (0, 10.4, 0), 0.32, 0.26, seg=14)
    m.box("Body", (0, 10.4, 0), (2.3, 2.7, 2.1))
    m.box("Frame", (0, 13.1, -0.25), (2.6, 0.24, 2.9))
    m.cyl("Frame", (0, 12.1, -1.0), (0, 12.1, -1.42), 0.62, seg=20)
    m.cyl("Glass", (0, 12.1, -1.42), (0, 12.1, -1.48), 0.46, seg=20)
    m.box("Light", (0, 10.7, -1.1), (1.5, 0.55, 0.16))
    # a speed-limit style plate halfway up
    m.box("Light", (0, 6.0, -0.42), (2.0, 2.4, 0.18))
    m.box("Frame", (0, 6.9, -0.53), (1.3, 0.22, 0.06))
    m.box("Frame", (0, 6.45, -0.53), (0.9, 0.22, 0.06))
    return m


def main():
    kit.style.reset_scene()
    roots = [make().finish() for make in (motorcycle, ramp, race_sign, speed_trap)]
    if "preview" in sys.argv:
        out = sys.argv[sys.argv.index("preview") + 1]
        kit.place(roots[0], 0, 2.2, 0)
        for i, r in enumerate(roots[1:]):
            kit.place(r, 200 + i * 60, 0, 0)
        shots = {
            "bike_front": ((-7, 4.4, -8), (0, 1.9, 0), 40),
            "bike_side": ((-12, 2.6, 0), (0, 2.0, 0), 45),
            "bike_rear": ((7, 5, 8.5), (0, 1.9, 0), 40),
            "ramp": ((200 - 30, 14, 22), (200, 4, -13), 32),
            "ramp_back": ((200 + 26, 10, -52), (200, 4, -16), 32),
            "sign": ((260 - 10, 8, -24), (260, 7, 0), 32),
            "trap": ((320 - 9, 9, -18), (320, 7.5, 0), 34),
        }
        for name, (a, b, lens) in shots.items():
            kit.shoot(out, name, a, b, lens, (960, 620))
        kit.reset(roots)
    kit.bundle(roots, "Street")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(kit.style.ART_DIR, "street.blend"))


if __name__ == "__main__":
    main()
