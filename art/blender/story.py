"""Bits of the story: what there is to fetch in it, and the lucky duck in its sunglasses.

One FBX, art/export/bundles/Story.fbx, its parts named <Model>_<Part>, and a manifest beside it for
MeshImporter.adoptStreet. Everything stands on the ground with its front toward -Z; the names are what
Server/Vehicles/StoryProps asks for.

    blender --background --python art/blender/story.py -- [preview <folder>]
"""

import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402
from kit import Model, rgb  # noqa: E402

DARK, STEEL, GOLD = rgb(40, 40, 50), rgb(172, 178, 190), rgb(244, 194, 86)
WOOD, WOOD_DARK, CREAM = rgb(202, 150, 100), rgb(142, 94, 60), rgb(246, 238, 222)
RED, PURPLE, PURPLE_DARK = rgb(228, 92, 78), rgb(126, 84, 178), rgb(88, 58, 128)
NAVY, NAVY_DARK = rgb(82, 108, 138), rgb(54, 70, 96)


def rod(m, mat, at, r, long, axis="y", seg=16):
    """A cylinder with its middle at `at`."""
    half = {"x": (long / 2, 0, 0), "y": (0, long / 2, 0), "z": (0, 0, long / 2)}[axis]
    m.cyl(mat, [a - h for a, h in zip(at, half)], [a + h for a, h in zip(at, half)], r, seg=seg)


def ball(m, mat, at, r, flat=1.0, seg=20):
    """A ball, squashed to `flat` of its height."""
    rings = [(0, 0)]
    for i in range(1, 10):
        a = math.pi * i / 10
        rings.append((r * math.sin(a), r * flat * (1 - math.cos(a))))
    rings.append((0, 2 * r * flat))
    m.lathe(mat, (at[0], at[1] - r * flat, at[2]), rings, seg)


def box():
    m = Model("StoryBox")
    m.mat("Body", NAVY, "Paint", bevel=0.06, angle=35)
    m.mat("Trim", NAVY_DARK, "Metal", bevel=0.03, angle=35)
    m.mat("Brass", GOLD, "Metal", angle=35)
    m.box("Body", (0, 0.12, 0), (2.5, 1.2, 1.7))
    m.box("Body", (0, 1.4, 0), (2.5, 0.42, 1.7))
    m.box("Trim", (0, 1.32, 0), (2.42, 0.08, 1.62))
    for x in (-1, 1):
        for z in (-1, 1):
            m.box("Trim", (x * 1.17, 0, z * 0.77), (0.34, 0.5, 0.34))
        m.box("Trim", (x * 1.31, 0.75, 0), (0.1, 0.16, 0.8))
        m.box("Trim", (x * 0.7, 1.82, 0), (0.12, 0.14, 0.16))
    m.box("Trim", (0, 1.96, 0), (1.52, 0.12, 0.2))
    m.box("Brass", (0, 0.72, -0.9), (0.62, 0.86, 0.12))
    rod(m, "Trim", (0, 1.12, -0.99), 0.13, 0.08, "z", 14)
    m.box("Trim", (0, 0.84, -0.98), (0.09, 0.24, 0.05))
    return m


def parts():
    m = Model("StoryParts")
    m.mat("Wood", WOOD, "Trim", bevel=0.03, angle=35)
    m.mat("Dark", WOOD_DARK, "Trim", angle=35)
    m.mat("Steel", STEEL, "Metal", angle=40)
    m.mat("Red", RED, "Paint", angle=40)
    w, d = 3.0, 2.2
    m.box("Dark", (0, 0.1, 0), (w - 0.3, 0.12, d - 0.3))
    for i in range(3):
        y = 0.1 + i * 0.5
        for z in (-1, 1):
            m.box("Wood", (0, y, z * (d / 2 - 0.06)), (w - 0.36, 0.4, 0.12))
        for x in (-1, 1):
            m.box("Wood", (x * (w / 2 - 0.06), y, 0), (0.12, 0.4, d - 0.36))
    for x in (-1, 1):
        for z in (-1, 1):
            m.box("Dark", (x * (w / 2 - 0.09), 0, z * (d / 2 - 0.09)), (0.18, 1.62, 0.18))
    # an engine head, a spring over its shock, a gear
    m.box("Steel", (-0.7, 0.24, 0.1), (1.0, 1.4, 1.3))
    for i in range(3):
        rod(m, "Red", (-0.7, 1.72, -0.3 + i * 0.4), 0.13, 0.18, "y", 12)
    rod(m, "Red", (0.65, 1.2, 0.45), 0.2, 1.9, "y", 16)
    for i in range(6):
        rod(m, "Steel", (0.65, 0.62 + i * 0.26, 0.45), 0.36, 0.11, "y", 20)
    rod(m, "Steel", (0.65, 2.2, 0.45), 0.13, 0.16, "y", 12)
    rod(m, "Steel", (0.62, 1.3, -0.45), 0.52, 0.2, "z", 24)
    for i in range(10):
        a = math.tau * i / 10
        m.beam("Steel", (0.62 + 0.5 * math.cos(a), 1.3 + 0.5 * math.sin(a), -0.45), (0.62 + 0.68 * math.cos(a), 1.3 + 0.68 * math.sin(a), -0.45), 0.16, 0.17)
    rod(m, "Dark", (0.62, 1.3, -0.57), 0.2, 0.06, "z", 16)
    return m


def case():
    m = Model("StoryCase")
    m.mat("Body", PURPLE, "Paint", bevel=0.07, angle=35)
    m.mat("Dark", DARK, "Trim", bevel=0.02, angle=35)
    m.mat("Brass", GOLD, "Metal", angle=35)
    m.box("Body", (0, 0.1, -0.24), (2.7, 1.75, 0.42))
    m.box("Body", (0, 0.1, 0.24), (2.7, 1.75, 0.42))
    m.box("Dark", (0, 0.16, 0), (2.6, 1.63, 0.08))
    for x in (-1, 1):
        m.box("Dark", (x * 0.42, 1.84, 0), (0.14, 0.3, 0.2))
        m.box("Brass", (x * 0.82, 1.42, -0.48), (0.28, 0.34, 0.07))
        m.box("Dark", (x * 1.05, 0, 0), (0.3, 0.1, 0.7))
        for z in (-1, 1):
            m.box("Brass", (x * 1.27, 0.06, z * 0.3), (0.2, 0.26, 0.36))
    m.box("Dark", (0, 2.1, 0), (0.98, 0.16, 0.24))
    # a chess rook on the front
    m.box("Brass", (0, 0.45, -0.47), (0.66, 0.13, 0.05))
    m.box("Brass", (0, 0.58, -0.47), (0.38, 0.46, 0.05))
    m.box("Brass", (0, 1.04, -0.47), (0.6, 0.12, 0.05))
    for i in (-1, 0, 1):
        m.box("Brass", (i * 0.23, 1.16, -0.47), (0.14, 0.13, 0.05))
    return m


def ledger():
    m = Model("StoryLedger")
    m.mat("Cover", PURPLE, "Trim", bevel=0.02, angle=35)
    m.mat("Pages", CREAM, "Trim", angle=35)
    m.mat("Brass", GOLD, "Metal", angle=35)
    m.box("Cover", (0, 0, 0), (1.24, 0.06, 1.66))
    m.box("Cover", (0, 0.32, 0), (1.24, 0.06, 1.66))
    m.box("Cover", (-0.65, 0, 0), (0.08, 0.38, 1.66))
    m.box("Pages", (0.0, 0.06, 0), (1.18, 0.26, 1.54))
    for x in (0.54,):
        for z in (-0.75, 0.75):
            m.box("Brass", (x, 0.38, z), (0.2, 0.03, 0.2))
    m.box("Brass", (0.0, 0.38, 0), (0.46, 0.03, 0.62))
    return m


def phone():
    m = Model("StoryPhone")
    m.mat("Dark", DARK, "Trim", bevel=0.03, angle=35)
    m.mat("Screen", rgb(120, 196, 206), "Glass", angle=35)
    m.mat("Keys", CREAM, "Trim", angle=35)
    # an old flip phone, open
    m.box("Dark", (0, 0, -0.36), (0.62, 0.14, 0.78))
    for row in range(3):
        for col in range(3):
            m.box("Keys", (-0.17 + col * 0.17, 0.14, -0.6 + row * 0.18), (0.12, 0.03, 0.12))
    rod(m, "Dark", (0, 0.13, 0.08), 0.09, 0.56, "x", 14)
    m.beam("Dark", (0, 0.2, 0.12), (0, 0.86, 0.42), 0.62, 0.12)
    m.beam("Screen", (0, 0.36, 0.115), (0, 0.76, 0.297), 0.46, 0.03)
    return m


def photo():
    m = Model("StoryPhoto")
    m.mat("Frame", GOLD, "Metal", bevel=0.03, angle=35)
    m.mat("Card", CREAM, "Trim", angle=35)
    m.mat("Sea", rgb(98, 172, 204), "Trim", angle=35)
    m.mat("Coat", rgb(226, 116, 92), "Trim", angle=35)
    m.mat("Skin", rgb(150, 102, 72), "Trim", angle=35)
    m.mat("Dark", DARK, "Trim", angle=35)
    for x in (-1, 1):
        m.box("Frame", (x * 0.79, 0, 0), (0.18, 1.5, 0.16))
    m.box("Frame", (0, 0, 0), (1.4, 0.18, 0.16))
    m.box("Frame", (0, 1.32, 0), (1.4, 0.18, 0.16))
    m.box("Card", (0, 0.18, 0.02), (1.4, 1.14, 0.06))
    m.box("Sea", (0, 0.28, -0.025), (1.2, 0.4, 0.03))
    # a brother with an awful haircut
    m.box("Coat", (0.05, 0.24, -0.065), (0.42, 0.36, 0.05))
    m.box("Skin", (0.05, 0.6, -0.055), (0.24, 0.26, 0.03))
    m.box("Dark", (0.05, 0.86, -0.055), (0.34, 0.12, 0.03))
    m.box("Dark", (-0.09, 0.68, -0.05), (0.04, 0.18, 0.02))
    m.beam("Dark", (0, 0.86, 0.09), (0, 0.04, 0.52), 0.16, 0.06)
    return m


def duck():
    m = Model("StoryDuck")
    m.mat("Body", rgb(255, 206, 54), "Paint", angle=60)
    m.mat("Beak", rgb(244, 132, 44), "Paint", bevel=0.02, angle=40)
    m.mat("Shades", rgb(34, 34, 42), "Glass", bevel=0.03, angle=35)
    # the body: rings from the floor up, wider and longer in the middle, the tail lifting at the back
    seg = 28
    rings = []
    for y, wx, wz, back in ((0.0, 0.62, 0.78, 0.0), (0.1, 0.82, 1.0, 0.02), (0.35, 0.98, 1.18, 0.06), (0.65, 0.98, 1.2, 0.12), (0.92, 0.84, 1.08, 0.2), (1.1, 0.58, 0.8, 0.2), (1.2, 0.3, 0.46, 0.1)):
        ring = []
        for i in range(seg):
            a = math.tau * i / seg
            z = wz * math.cos(a)
            tail = max(0.0, math.cos(a)) ** 6
            ring.append((wx * math.sin(a), y + tail * 0.34 * min(1, y / 0.65), z + back + tail * 0.22 * min(1, y / 0.65)))
        rings.append(ring)
    m.loft("Body", rings)
    ball(m, "Body", (0, 1.72, -0.42), 0.66, 0.96, 24)
    for s in (-1, 1):
        # a wing, folded: flat rings standing off the side
        wing = []
        for out, k in ((0.86, 1.0), (1.04, 0.92), (1.13, 0.55)):
            ring = []
            for i in range(16):
                a = math.tau * i / 16
                ring.append((s * out, 0.66 + 0.25 * k * math.sin(a) + 0.16 * k * max(0, math.cos(a)), 0.24 + 0.56 * k * math.cos(a)))
            wing.append(ring if s > 0 else ring[::-1])
        m.loft("Body", wing)
    # beak
    m.beam("Beak", (0, 1.62, -0.98), (0, 1.58, -1.42), 0.52, 0.12)
    m.beam("Beak", (0, 1.48, -0.96), (0, 1.45, -1.3), 0.42, 0.09)
    # sunglasses
    for s in (-1, 1):
        m.box("Shades", (s * 0.3, 1.74, -1.06), (0.48, 0.32, 0.14))
        m.beam("Shades", (s * 0.6, 1.98, -1.0), (s * 0.7, 1.96, -0.36), 0.07, 0.09)
    m.box("Shades", (0, 1.98, -1.06), (0.14, 0.08, 0.12))
    return m


def main():
    kit.style.reset_scene()
    makers = (box, parts, case, ledger, phone, photo, duck)
    roots = [make().finish() for make in makers]
    if "preview" in sys.argv:
        out = sys.argv[sys.argv.index("preview") + 1]
        for i, r in enumerate(roots):
            kit.place(r, i * 20, 0, 0)
        for i, r in enumerate(roots):
            x = i * 20
            k = 0.5 if i in (3, 4, 5) else 1
            kit.shoot(out, r.name, (x - 4.4 * k, 4 * k, -6.6 * k), (x, 0.95 * (0.6 if k < 1 else 1), 0), 32, (460, 400))
        kit.reset(roots)
    kit.bundle(roots, "Story")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(kit.style.ART_DIR, "story.blend"))


if __name__ == "__main__":
    main()
