"""Meadow Farm's edges: what stands between the fields, the yard and the rest of the world, so the
farm runs into the countryside instead of stopping at a line (src/tools/Farmstead.luau lays it out).

Runs repeat along X: FieldVerge and Hedgerow every 24 studs (a crop tile), StoneWall every 12. The
rest stand alone. Plants are drawn in a few colors each so a long run doesn't look printed.

    blender --background --python art/blender/farm_edges.py                  # export art/export/bundles/FarmEdges.*
    blender --background --python art/blender/farm_edges.py -- preview <dir> # and render them
"""

import importlib
import math
import os
import random
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402

importlib.reload(kit)
import farm  # noqa: E402  (the barn's helpers and colors)
from farm import BEAM, IRON, STEEL, STONE, STONE_DARK, ball, new  # noqa: E402
from farm_props import blade, spike  # noqa: E402
from kit import move, place, rgb, turn_x, turn_y, turn_z  # noqa: E402

GRASS = rgb(108, 168, 74)
GRASS_LIGHT = rgb(148, 194, 92)
GRASS_DRY = rgb(196, 190, 112)
SEED = rgb(222, 204, 140)
LEAF = rgb(76, 140, 66)
LEAF_LIGHT = rgb(110, 170, 80)
LEAF_DARK = rgb(58, 112, 60)
BARK = rgb(104, 78, 60)
MOSS = rgb(110, 150, 72)
PETALS = {"FlowerWhite": rgb(250, 248, 240), "FlowerYellow": rgb(255, 210, 60), "FlowerBlue": rgb(124, 146, 236), "FlowerRed": rgb(232, 72, 60)}


def star(m, key, at, r, n=5, face=(0, 1, 0)):
    """A flat flower head of `n` petals round a point, facing up (or along `face`)."""
    x, y, z = at
    c = Vector(at)
    f = Vector(face).normalized()
    u = f.orthogonal().normalized()
    v = f.cross(u)
    pts = [c + f * 0.06]
    for k in range(n):
        a = math.tau * k / n
        pts.append(c + (u * math.cos(a) + v * math.sin(a)) * r)
        a2 = a + math.pi / n
        pts.append(c + (u * math.cos(a2) + v * math.sin(a2)) * r * 0.38)
    faces = [(0, 1 + i, 1 + (i + 1) % (2 * n)) for i in range(2 * n)]
    m.add(key, pts, faces, closed=False)


def tuft(m, rng, x, z, h, keys=("Grass", "GrassLight"), blades=6, spread=1.0):
    """A clump of blades leaning out from a point."""
    for i in range(blades):
        a = rng.uniform(0, math.tau)
        lean = rng.uniform(0.25, 0.7) * spread * h
        top = h * rng.uniform(0.6, 1.0)
        blade(m, keys[i % len(keys)], (x, 0, z), (x + lean * math.cos(a), top, z + lean * math.sin(a)), rng.uniform(0.18, 0.3), 0.1, 0.06)


def stem_flower(m, rng, x, z, h, key):
    m.cyl("Stems", (x, 0, z), (x, h, z), 0.035, 0.03, 4)
    star(m, key, (x, h, z), rng.uniform(0.28, 0.42), rng.choice((5, 6)))
    if key != "FlowerYellow" and rng.random() < 0.7:
        m.cyl("FlowerYellow", (x, h + 0.02, z), (x, h + 0.12, z), 0.1, 0.06, 5)


def plant_mats():
    return dict(Grass=(GRASS, "Accent", 0, 80), GrassLight=(GRASS_LIGHT, "Accent", 0, 80), GrassDry=(GRASS_DRY, "Accent", 0, 80),
                Seeds=(SEED, "Accent"), Stems=(rgb(92, 140, 70), "Accent"), **{k: (c, "Accent") for k, c in PETALS.items()})


# --- runs --------------------------------------------------------------------------------------------


def verge():
    """24 studs of uncut field edge, 7 deep: tall grass, seed heads and wildflowers, densest in the
    middle and thinning out to both sides so it fades into the lawn and the crop."""
    m = new("FieldVerge", **plant_mats())
    rng = random.Random(31)
    for i in range(95):
        x = rng.uniform(-11.6, 11.6)
        z = rng.gauss(0, 1.3)
        z = max(-3.4, min(3.4, z))
        h = 3.2 * (1 - abs(z) / 4.2) * rng.uniform(0.7, 1.15)
        tuft(m, rng, x, z, h, ("Grass", "GrassLight", "GrassDry") if rng.random() < 0.3 else ("Grass", "GrassLight"), rng.randint(4, 7))
        if rng.random() < 0.45:  # a seed head over the clump
            sx, sz = x + rng.uniform(-0.3, 0.3), z + rng.uniform(-0.3, 0.3)
            top = h * rng.uniform(1.05, 1.35)
            m.cyl("GrassDry", (sx, 0, sz), (sx, top, sz), 0.03, 0.02, 3)
            spike(m, "Seeds", (sx, top - 0.2, sz), 0.6, 0.1)
    for i in range(34):
        x, z = rng.uniform(-11.5, 11.5), max(-3, min(3, rng.gauss(0, 1.4)))
        key = rng.choices(list(PETALS), weights=(5, 4, 3, 1.4))[0]
        stem_flower(m, rng, x, z, rng.uniform(1.2, 2.8), key)
    return m


def hedgerow():
    """24 studs of old hedge, about 6 high and 5 thick, never quite level, with blossom and a
    sapling poking out of it now and then."""
    m = new("Hedgerow", Leaves=(LEAF, "Accent", 0, 80), LeavesLight=(LEAF_LIGHT, "Accent", 0, 80), LeavesDark=(LEAF_DARK, "Accent", 0, 80),
            Trunk=(BARK, "Wood"), Blossom=(rgb(252, 238, 244), "Accent"), Grass=(GRASS, "Accent", 0, 80), GrassLight=(GRASS_LIGHT, "Accent", 0, 80))
    rng = random.Random(44)
    for i in range(4):
        x = -9 + i * 6 + rng.uniform(-1, 1)
        m.cyl("Trunk", (x, 0, rng.uniform(-0.4, 0.4)), (x + rng.uniform(-0.5, 0.5), 1.6, rng.uniform(-0.4, 0.4)), 0.26, 0.18, 6)
    lumps = []
    # a low skirt of foliage down to the grass, and a ragged crown over it
    for i in range(12):
        x = -11.2 + i * 2.05 + rng.uniform(-0.4, 0.4)
        r = rng.uniform(1.6, 2.1)
        lumps.append((x, 1.2 + rng.uniform(-0.2, 0.2), rng.uniform(-0.5, 0.5), r))
    for i in range(9):
        x = -10.6 + i * 2.65 + rng.uniform(-0.6, 0.6)
        r = rng.uniform(2.0, 2.8)
        lumps.append((x, 3.0 + rng.uniform(-0.4, 0.8), rng.uniform(-0.5, 0.5), r))
    for i, (x, y, z, r) in enumerate(lumps):
        ball(m, ("Leaves", "LeavesDark", "Leaves")[i % 3], (x, y, z), (r * rng.uniform(1.0, 1.3), r * 0.85, r * 0.95), 10, 6)
    for x, y, z, r in lumps[1::2]:
        ball(m, "LeavesLight", (x + rng.uniform(-0.6, 0.6), y + r * 0.55, z + rng.uniform(-0.4, 0.4)), (r * 0.62, r * 0.5, r * 0.62), 9, 5)
    for _ in range(40):  # blossom on the outside
        x, y, z, r = rng.choice(lumps)
        a, e = rng.uniform(0, math.tau), rng.uniform(-0.2, 0.9)
        p = Vector((x + r * math.cos(a) * math.cos(e), y + r * 0.9 * math.sin(e), z + r * 0.95 * math.sin(a) * math.cos(e)))
        star(m, "Blossom", tuple(p), 0.3, 5, tuple((p - Vector((x, y, z))).normalized()))
    for _ in range(18):  # grass along its foot
        tuft(m, rng, rng.uniform(-11.5, 11.5), rng.choice((-1, 1)) * rng.uniform(2.2, 3.2), rng.uniform(1.2, 2), blades=5)
    return m


def stone_wall():
    """12 studs of dry-stone wall: three courses of rough stones, a row of upright coping stones and
    a little moss. About 3.6 high, 2.4 thick at the foot."""
    m = new("StoneWall", Stone=(STONE, "Concrete"), StoneDark=(STONE_DARK, "Concrete"), StoneWarm=(rgb(176, 164, 146), "Concrete"),
            Moss=(MOSS, "Accent"), Grass=(GRASS, "Accent", 0, 80), GrassLight=(GRASS_LIGHT, "Accent", 0, 80))
    rng = random.Random(9)
    keys = ("Stone", "StoneDark", "StoneWarm")
    y = 0
    for row, (h, thick) in enumerate(((1.0, 2.4), (0.9, 2.1), (0.8, 1.8))):
        x = -6 + (0.6 if row % 2 else 0)
        while x < 6:
            w = min(rng.uniform(1.3, 2.3), 6 - x)
            if w < 0.5:
                break
            for side in (-1, 1):
                m.box(rng.choice(keys), (x + w / 2, y, side * thick / 4), (w - 0.08, h * rng.uniform(0.9, 1.05), thick / 2 - 0.05), turn_y(rng.uniform(-3, 3)), taper=0.9)
            x += w
        if row % 2:
            m.box("StoneDark", (-5.7, y, 0), (0.6, h, thick * 0.9))
        y += h - 0.04
    x = -5.85
    while x < 5.9:  # coping: stones on edge
        w = rng.uniform(0.45, 0.7)
        h = rng.uniform(0.75, 1.0)
        m.box(rng.choice(keys), (x + w / 2, y, 0), (w - 0.06, h, 1.5), turn_z(rng.uniform(-6, 6)), taper=0.85)
        x += w
    for _ in range(9):
        mx = rng.uniform(-5.5, 5.5)
        m.box("Moss", (mx, y + 0.65, rng.uniform(-0.3, 0.3)), (rng.uniform(0.6, 1.4), 0.25, rng.uniform(0.8, 1.3)), taper=0.7)
    rng2 = random.Random(3)
    for _ in range(12):
        tuft(m, rng2, rng2.uniform(-5.8, 5.8), rng2.choice((-1, 1)) * rng2.uniform(1.2, 1.7), rng2.uniform(0.8, 1.6), blades=5)
    return m


# --- standing pieces -------------------------------------------------------------------------------


def field_gate():
    """A galvanised five-bar gate, 12 wide, between two timber posts, shut (its hinges at -X)."""
    m = new("FieldGate", Posts=(BEAM, "Wood", 0.1), Bars=(STEEL, "Metal"), Iron=(IRON, "Metal"))
    for s in (-1, 1):
        m.box("Posts", (s * 6.6, 0, 0), (1.1, 5.4, 1.1))
        m.box("Posts", (s * 6.6, 5.4, 0), (1.3, 0.3, 1.3), taper=0.4)
    x0, x1 = -5.9, 5.8
    for k in range(5):
        y = 0.9 + k * 0.85
        m.cyl("Bars", (x0, y, 0), (x1, y, 0), 0.12 if k else 0.16, seg=8)
    for x in (x0, x1, -1.5):
        m.cyl("Bars", (x, 0.7, 0), (x, 4.6, 0), 0.16, seg=8)
    m.cyl("Bars", (x0, 0.9, 0), (-1.5, 4.3, 0), 0.11, seg=6)
    m.cyl("Bars", (-1.5, 4.3, 0), (x1, 0.9, 0), 0.11, seg=6)
    for y in (1.2, 4.2):
        m.box("Iron", (-6.1, y - 0.2, 0), (0.6, 0.4, 0.5))
    m.box("Iron", (6.05, 2.6, 0), (0.7, 0.35, 0.4))
    return m


def shrub(name, flowers, seed):
    """A wild bush, about 5 across and 4 high."""
    m = new(name, Leaves=(LEAF, "Accent", 0, 80), LeavesLight=(LEAF_LIGHT, "Accent", 0, 80), Trunk=(BARK, "Wood"),
            Blossom=(flowers, "Accent"), Grass=(GRASS, "Accent", 0, 80), GrassLight=(GRASS_LIGHT, "Accent", 0, 80))
    rng = random.Random(seed)
    lumps = [(0, 2.2, 0, 2.1)] + [(1.6 * math.cos(a), 1.5 + rng.uniform(-0.2, 0.3), 1.6 * math.sin(a), rng.uniform(1.3, 1.7)) for a in (0.3, 2.3, 4.3)]
    m.cyl("Trunk", (0, 0, 0), (0.2, 1.4, 0.1), 0.3, 0.2, 6)
    for i, (x, y, z, r) in enumerate(lumps):
        ball(m, "Leaves" if i else "LeavesLight", (x, y, z), (r, r * 0.85, r), 10, 6)
    for _ in range(26):
        x, y, z, r = rng.choice(lumps)
        a, e = rng.uniform(0, math.tau), rng.uniform(-0.1, 1.0)
        p = Vector((x + r * math.cos(a) * math.cos(e), y + r * 0.85 * math.sin(e), z + r * math.sin(a) * math.cos(e)))
        star(m, "Blossom", tuple(p), 0.32, 5, tuple((p - Vector((x, y, z))).normalized()))
    for _ in range(7):
        a = rng.uniform(0, math.tau)
        tuft(m, rng, 2.6 * math.cos(a), 2.6 * math.sin(a), rng.uniform(0.9, 1.5), blades=5)
    return m


def meadow(name, seed, flowers):
    """A loose clump of long grass, 4 across, for the edges of everything."""
    m = new(name, **plant_mats())
    rng = random.Random(seed)
    for _ in range(9):
        r, a = rng.uniform(0, 1.6), rng.uniform(0, math.tau)
        x, z = r * math.cos(a), r * math.sin(a)
        h = rng.uniform(1.6, 3.0) * (1 - r / 3)
        tuft(m, rng, x, z, h, ("Grass", "GrassLight", "GrassDry") if rng.random() < 0.4 else ("Grass", "GrassLight"), rng.randint(4, 6))
        if rng.random() < 0.5:
            top = h * rng.uniform(1.05, 1.3)
            m.cyl("GrassDry", (x, 0, z), (x, top, z), 0.03, 0.02, 3)
            spike(m, "Seeds", (x, top - 0.2, z), 0.55, 0.1)
    for _ in range(flowers):
        r, a = rng.uniform(0, 1.8), rng.uniform(0, math.tau)
        stem_flower(m, rng, r * math.cos(a), r * math.sin(a), rng.uniform(1, 2.4), rng.choice(list(PETALS)))
    return m


def woodpile():
    """Split logs stacked between end posts, 9 long, with the chopping block beside them."""
    m = new("WoodPile", Logs=(rgb(132, 96, 66), "Wood"), Ends=(rgb(226, 196, 146), "Wood"), Rings=(rgb(190, 150, 104), "Wood"), Posts=(BEAM, "Wood", 0.08),
            Axe=(IRON, "Metal"), Handle=(rgb(196, 150, 96), "Wood"))
    rng = random.Random(12)
    r = 0.55
    for row in range(5):
        n = 8 - (row % 2)
        for i in range(n):
            x = -3.85 + (0.55 if row % 2 else 0) + i * 1.1
            y = r + row * 0.95
            dz = rng.uniform(-0.15, 0.15)
            m.cyl("Logs", (x, y, -1.35 + dz), (x, y, 1.35 + dz), r * rng.uniform(0.9, 1.05), seg=7)
            for s in (-1, 1):
                m.cyl("Ends", (x, y, s * 1.36 + dz), (x, y, s * 1.4 + dz), r * 0.86, seg=7)
                m.cyl("Rings", (x, y, s * 1.4 + dz), (x, y, s * 1.42 + dz), r * 0.4, seg=6)
    for s in (-1, 1):
        for z in (-1, 1):
            m.box("Posts", (s * 4.7, 0, z), (0.5, 5.2, 0.5))
    m.cyl("Logs", (6.6, 0, 0.6), (6.6, 1.6, 0.6), 1.0, seg=10)
    m.cyl("Ends", (6.6, 1.6, 0.6), (6.6, 1.65, 0.6), 0.92, seg=10)
    with m.at(move(6.4, 1.65, 0.4) @ turn_z(-28)):
        m.box("Axe", (0, 0, 0), (0.25, 0.8, 1.0))
        m.cyl("Handle", (0, 0.6, 0.2), (0, 3.2, 0.2), 0.12, seg=6)
    return m


def wheelbarrow():
    """An old green barrow, handles to +Z."""
    m = new("Wheelbarrow", Paint=(rgb(70, 132, 92), "Paint", 0.08), Frame=(IRON, "Metal"), Tire=(rgb(44, 44, 50), "Wall"), Hub=(STEEL, "Metal"),
            Handles=(rgb(176, 130, 86), "Wood"), Soil=(rgb(108, 76, 54), "Wall"))
    m.wheel((0, 0.9, -2.2), 0.9, 0.5, seg=14)
    corners = ((-1, -1), (1, -1), (1, 1), (-1, 1))
    # (open topped: out over the rim and back down inside to the soil)
    m.loft("Paint", [[(sx * 1.0, 1.4, -0.3 + sz * 1.5) for sx, sz in corners],
                     [(sx * 1.6, 3.0, -0.4 + sz * 2.2) for sx, sz in corners],
                     [(sx * 1.42, 3.0, -0.4 + sz * 2.02) for sx, sz in corners],
                     [(sx * 1.15, 2.2, -0.35 + sz * 1.7) for sx, sz in corners]])
    m.box("Soil", (0, 2.35, -0.38), (2.5, 0.2, 3.6), taper=0.98)
    for s in (-1, 1):
        m.beam("Handles", (s * 0.9, 1.3, -2.2), (s * 1.1, 2.0, 3.6), 0.28)
        m.cyl("Handles", (s * 1.1, 2.0, 3.4), (s * 1.12, 2.06, 4.1), 0.18, seg=6)
        m.beam("Frame", (s * 0.9, 1.3, 0.8), (s * 0.95, 0, 1.2), 0.18)
        m.box("Frame", (s * 0.95, 0, 1.2), (0.4, 0.12, 0.6))
    m.beam("Frame", (-0.3, 0.9, -2.2), (0.3, 0.9, -2.2), 0.15)
    return m


def utility_pole():
    """A wooden power pole, 30 high, with a cross-arm and three insulators. The wires are drawn by
    the game from the WireA, WireB and WireC points (the insulators' tops)."""
    m = new("UtilityPole", Pole=(rgb(118, 92, 70), "Wood"), Arm=(rgb(130, 102, 76), "Wood", 0.06), Glass=(rgb(120, 188, 172), "Glass"), Iron=(IRON, "Metal"))
    m.cyl("Pole", (0, -1, 0), (0, 30, 0), 0.6, 0.45, 10)
    m.box("Arm", (0, 26.6, 0), (9, 0.7, 0.7))
    for s in (-1, 1):
        m.beam("Iron", (s * 0.4, 25, 0.4), (s * 3.2, 26.6, 0.4), 0.14)
    for x in (-4, 0.9, 4):
        m.cyl("Iron", (x, 27.3, 0), (x, 27.6, 0), 0.08, seg=5)
        m.lathe("Glass", (x, 27.5, 0), [(0.34, 0), (0.34, 0.2), (0.2, 0.3), (0.28, 0.5), (0.12, 0.8)], 8)
    m.cyl("Iron", (0, 22.5, 0.55), (0, 24.8, 0.55), 0.12, seg=5)
    return m


EDGES = [verge, hedgerow, stone_wall, field_gate,
         lambda: shrub("ShrubWhite", rgb(250, 246, 236), 5), lambda: shrub("ShrubPink", rgb(246, 168, 196), 8),
         lambda: meadow("MeadowClump", 21, 3), lambda: meadow("MeadowClumpB", 22, 0),
         woodpile, wheelbarrow, utility_pole]


def main():
    kit.style.reset_scene()
    models = [make().finish() for make in EDGES]
    if "preview" in sys.argv:
        out = sys.argv[sys.argv.index("preview") + 1]
        for i, r in enumerate(models):
            place(r, (i % 6) * 30, 0, (i // 6) * 40, 20 if i > 3 else 0)
        kit.shoot(out, "edges0", (45, 16, -34), (45, 3, 0), 30, (1800, 700))
        kit.shoot(out, "edges1", (105, 12, -26), (105, 3, 0), 30, (1800, 700))
        kit.shoot(out, "edges2", (75, 18, 6), (75, 6, 40), 30, (1800, 700))
        kit.shoot(out, "verge", (0, 5, -12), (0, 1.5, 0), 34, (1400, 700))
        kit.reset(models)
    kit.bundle(models, "FarmEdges")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(kit.style.ART_DIR, "farm_edges.blend"))


if __name__ == "__main__":
    main()
