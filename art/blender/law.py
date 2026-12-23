"""What police shifts and jail breaks need: an officer's cap, the sign-on stand outside the station, the hole
dug in the yard and the one blown in the wall.

One FBX, art/export/bundles/Law.fbx, its parts named <Model>_<Part>, and a manifest beside it for
MeshImporter.adoptStreet. Laid out for Server/Vehicles/LawProps: everything stands on the ground with its
front toward -Z; the cap's origin is where it sits on the head; the breach's is the foot of the wall.

    blender --background --python art/blender/law.py -- [preview <folder>]
"""

import math
import os
import random
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402
from kit import Model, move, rgb, turn_x, turn_y, turn_z  # noqa: E402

NAVY = rgb(38, 54, 104)
DARK = rgb(40, 40, 46)
GOLD = rgb(244, 190, 60)
WHITE = rgb(240, 242, 246)


def cap():
    m = Model("PoliceCap")
    m.mat("Cloth", NAVY, "Trim", angle=60)
    m.mat("Band", rgb(28, 38, 76), "Trim", angle=50)
    m.mat("Peak", rgb(30, 30, 36), "Paint", angle=60)
    m.mat("Badge", GOLD, "Metal", bevel=0.01)
    m.lathe("Band", (0, 0, 0), [(0.66, -0.02), (0.69, 0.0), (0.69, 0.26), (0.66, 0.28)], 28)
    # a crown that spreads out over the band and slopes up to the front
    n, rings = 28, []
    for r, y, lift in ((0.66, 0.27, 0.0), (0.82, 0.4, 0.03), (0.92, 0.52, 0.06), (0.9, 0.6, 0.08), (0.74, 0.66, 0.09), (0.3, 0.68, 0.05)):
        rings.append([(r * math.cos(math.tau * i / n), y - lift * math.sin(math.tau * i / n) * 1.4, r * math.sin(math.tau * i / n)) for i in range(n)])
    m.loft("Cloth", rings)
    # the peak: a curved shade out over the eyes
    top, low = [], []
    steps = 12
    for i in range(steps + 1):
        a = math.pi * (0.16 + 0.68 * i / steps)
        inner = (0.67 * math.cos(a), 0.05, -0.67 * math.sin(a))
        reach = 0.36 * math.sin(math.pi * i / steps) ** 0.6
        outer = ((0.67 + reach) * math.cos(a), 0.05 - reach * 0.42, -(0.67 + reach) * math.sin(a))
        top.append((inner, outer))
    pts, faces = [], []
    for inner, outer in top:
        for p, dy in ((inner, 0.035), (outer, 0.02), (outer, -0.02), (inner, -0.02)):
            pts.append((p[0], p[1] + dy, p[2]))
    for i in range(steps):
        a, b = i * 4, (i + 1) * 4
        faces += [(a + k, a + (k + 1) % 4, b + (k + 1) % 4, b + k) for k in range(4)]
    faces += [(0, 1, 2, 3), tuple(steps * 4 + k for k in range(4))]
    m.add("Peak", pts, faces)
    # a shield on the front
    m.prism("Badge", [(-0.17, 0.62), (0, 0.67), (0.17, 0.62), (0.16, 0.42), (0, 0.31), (-0.16, 0.42)], -0.96, -0.86, axis="z")
    return m


def stand():
    m = Model("PatrolStand")
    m.mat("Body", NAVY, "Paint", bevel=0.08)
    m.mat("Top", WHITE, "Paint", bevel=0.06)
    m.mat("Gold", GOLD, "Paint", bevel=0.03)
    m.mat("Dark", DARK, "Trim", bevel=0.03, angle=45)
    m.mat("Paper", rgb(250, 246, 234), "Trim", bevel=0.01)
    m.mat("Lamp", rgb(90, 150, 255), "Headlight", angle=50)
    m.box("Dark", (0, 0, 0), (4.7, 0.24, 2.3))
    m.box("Body", (0, 0.24, 0), (4.4, 2.9, 2.0))
    m.box("Gold", (0, 2.4, 0), (4.5, 0.22, 2.1))
    m.box("Top", (0, 3.16, -0.05), (4.9, 0.26, 2.6))
    # a badge on the front
    m.prism("Gold", [(-0.62, 2.05), (0, 2.25), (0.62, 2.05), (0.58, 1.25), (0, 0.75), (-0.58, 1.25)], -1.12, -0.98, axis="z")
    # a clipboard, a radio and a mug
    m.box("Dark", (-1.2, 3.42, -0.3), (1.0, 0.08, 1.4), turn=turn_y(12))
    m.box("Paper", (-1.2, 3.5, -0.26), (0.84, 0.05, 1.16), turn=turn_y(12))
    m.box("Dark", (1.3, 3.42, 0.0), (0.5, 1.0, 0.36))
    m.cyl("Dark", (1.47, 4.4, 0.0), (1.47, 5.1, 0.0), 0.05, seg=8)
    m.cyl("Top", (0.45, 3.42, -0.5), (0.45, 3.95, -0.5), 0.23, 0.25, seg=16)
    # the board over it on two posts, with a blue light on top
    for s in (-1, 1):
        m.cyl("Dark", (s * 1.95, 3.42, 0.72), (s * 1.95, 6.3, 0.72), 0.13, seg=12)
    m.box("Body", (0, 6.3, 0.62), (4.9, 1.9, 0.34))
    m.box("Gold", (0, 6.14, 0.62), (5.1, 0.16, 0.5))
    m.box("Gold", (0, 8.2, 0.62), (5.1, 0.16, 0.5))
    m.cyl("Dark", (0, 8.36, 0.62), (0, 8.5, 0.62), 0.36, seg=16)
    m.lathe("Lamp", (0, 8.5, 0.62), [(0.3, 0), (0.3, 0.3), (0.2, 0.5), (0.05, 0.56)], 16)
    return m


def heap(m, key, x, z, r, h, seed, seg=12):
    """A lumpy mound of dirt."""
    rnd = random.Random(seed)
    rings = []
    for k, (a, b) in enumerate(((1.0, 0.0), (0.9, 0.35), (0.62, 0.72), (0.28, 0.96))):
        rings.append([(x + r * a * rnd.uniform(0.86, 1.12) * math.cos(math.tau * i / seg), 0.0 if k == 0 else h * b * rnd.uniform(0.9, 1.08), z + r * a * rnd.uniform(0.86, 1.12) * math.sin(math.tau * i / seg)) for i in range(seg)])
    m.loft(key, rings)


def hole():
    m = Model("DigHole")
    m.mat("Dirt", rgb(136, 100, 70), "Trim", angle=30)
    m.mat("Rim", rgb(112, 82, 58), "Trim", angle=30)
    m.mat("Dark", rgb(26, 22, 24), "Trim", angle=40)
    m.mat("Metal", rgb(178, 184, 194), "Metal", bevel=0.02, angle=45)
    m.mat("Wood", rgb(160, 114, 70), "Wall", bevel=0.03, angle=45)
    m.cyl("Dark", (0, 0.02, 0), (0, 0.12, 0), 1.9, seg=22)
    rnd = random.Random(4)
    # a ring of thrown-up earth round it
    n, rings = 22, []
    wob = [rnd.uniform(0.9, 1.1) for _ in range(n)]
    for r, y in ((2.7, 0.0), (2.45, 0.32), (2.1, 0.42), (1.8, 0.2), (1.78, 0.0)):
        rings.append([(r * wob[i] * math.cos(math.tau * i / n), y * wob[(i * 3) % n], r * wob[i] * math.sin(math.tau * i / n)) for i in range(n)])
    pts = [p for ring in rings for p in ring]
    k = len(rings)
    m.add("Rim", pts, [(a * n + i, a * n + (i + 1) % n, ((a + 1) % k) * n + (i + 1) % n, ((a + 1) % k) * n + i) for a in range(k) for i in range(n)])
    heap(m, "Dirt", 4.0, 0.7, 1.7, 1.5, 1)
    heap(m, "Dirt", 3.1, -2.3, 1.1, 0.8, 2)
    # planks over the edge and a big spoon stuck in the heap
    m.box("Wood", (-2.0, 0.42, 0.5), (2.6, 0.14, 0.5), turn=turn_z(-7))
    m.cyl("Metal", (4.0, 1.2, 0.7), (4.5, 3.1, 0.4), 0.09, seg=10)
    m.cyl("Metal", (4.5, 3.05, 0.4), (4.72, 3.85, 0.27), 0.34, 0.3, seg=14)
    return m


def breach():
    m = Model("WallBreach")
    m.mat("Dark", rgb(24, 22, 26), "Trim", angle=40)
    m.mat("Edge", rgb(150, 148, 146), "Wall", bevel=0.05)
    m.mat("Rubble", rgb(172, 170, 166), "Wall", bevel=0.06)
    m.mat("Bars", rgb(120, 92, 78), "Metal", angle=45)
    rnd = random.Random(9)
    n = 16
    # a ragged arch of black, with broken blocks round its edge on the yard side
    outline = []
    for i in range(n + 1):
        a = math.pi * i / n
        r = 4.0 * rnd.uniform(0.9, 1.08)
        outline.append((r * math.cos(a), max(0.0, 7.6 * math.sin(a) * rnd.uniform(0.93, 1.05))))
    outline[0], outline[-1] = (4.0, 0.0), (-4.0, 0.0)
    m.prism("Dark", outline, -0.5, 0.5, axis="z")
    for i in range(1, n):
        x, y = outline[i]
        s = rnd.uniform(0.9, 1.4)
        m.box("Edge", (x * 1.06, y * 1.02 - s * 0.4, -0.5), (s, s * 0.8, 0.7), turn=turn_z(math.degrees(math.pi * i / n) - 90 + rnd.uniform(-14, 14)))
    for i in range(13):
        x, z, s = rnd.uniform(-5, 5), -rnd.uniform(1.8, 5.2), rnd.uniform(0.55, 1.5)
        m.box("Rubble", (x, 0, z), (s, s * 0.7, s * 0.9), turn=turn_y(rnd.uniform(0, 90)), taper=0.86)
    # bent bars sticking out of the top
    for x in (-2.2, -0.7, 0.9, 2.3):
        y = 7.4 * math.sqrt(max(0.0, 1 - (x / 4) ** 2))
        m.tube("Bars", [(x, y + 0.3, -0.2), (x + 0.1, y - 0.9, -0.4), (x + 0.35, y - 1.6, -1.0)], 0.1, seg=8)
    return m


def main():
    kit.style.reset_scene()
    roots = [make().finish() for make in (cap, stand, hole, breach)]
    if "preview" in sys.argv:
        out = sys.argv[sys.argv.index("preview") + 1]
        kit.place(roots[0], 0, 3, 0)
        for i, r in enumerate(roots[1:]):
            kit.place(r, 60 + i * 60, 0, 0)
        shots = {
            "cap": ((-2.2, 4.0, -3.0), (0, 3.25, 0), 45),
            "stand": ((60 - 8, 8, -14), (60, 4.4, 0), 36),
            "hole": ((120 - 7, 8, -11), (121, 0.8, 0), 36),
            "breach": ((180 - 9, 7, -18), (180, 3.4, 0), 34),
        }
        for name, (a, b, lens) in shots.items():
            kit.shoot(out, name, a, b, lens, (800, 560))
        kit.reset(roots)
    kit.bundle(roots, "Law")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(kit.style.ART_DIR, "law.blend"))


if __name__ == "__main__":
    main()
