"""The dry country round Joule Junction and Joule Heights: what grows and stands between the green
plains and the sandy coast (src/tools/Drylands.luau lays it out). Golden hills with oaks and
poppies first, then sagebrush, Joshua trees and red rock, then sand, saguaros and agaves.

Rock is built up in level bands of three colors, each band a closed block standing a little way
into the one below, so no two faces share a plane.

    blender --background --python art/blender/desert.py                  # export art/export/bundles/Desert.*
    blender --background --python art/blender/desert.py -- preview <dir> # and render them

The bundle also carries the Golden Volt's shell (joule.py) with its rooftop crown mended.
"""

import importlib
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402

importlib.reload(kit)
import joule  # noqa: E402
from farm import ball, new  # noqa: E402
from farm_props import blade, spike  # noqa: E402
from kit import move, place, rgb, turn_x, turn_y, turn_z  # noqa: E402

SAND = rgb(232, 214, 162)
ROCK = rgb(206, 138, 96)
ROCK_DARK = rgb(172, 104, 78)
ROCK_PALE = rgb(230, 182, 134)
CACTUS = rgb(92, 146, 92)
CACTUS_LIGHT = rgb(128, 176, 108)
SPINE = rgb(244, 232, 190)
SAGE = rgb(138, 160, 122)
SAGE_LIGHT = rgb(172, 188, 146)
SAGE_DARK = rgb(110, 132, 102)
GOLD = rgb(222, 190, 104)
GOLD_LIGHT = rgb(240, 216, 142)
GOLD_DEEP = rgb(196, 158, 82)
BARK = rgb(120, 92, 70)
DEAD = rgb(176, 156, 134)
WOOD = rgb(168, 132, 98)
WOOD_DARK = rgb(134, 102, 76)
IRON = rgb(70, 68, 72)


# --- helpers -----------------------------------------------------------------------------------------


def sweep(m, key, path, radii, seg=8, flute=0.0, plane=None):
    """A bent, tapering tube with closed ends. `flute` sinks every other corner (a cactus's ribs)."""
    path = [Vector(p) for p in path]
    u = Vector(plane) if plane else None
    rings = []
    for i, p in enumerate(path):
        d = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        if u is None:
            u = d.orthogonal()
        u = (u - d * u.dot(d)).normalized()
        v = d.cross(u)
        ring = []
        for k in range(seg):
            a = math.tau * k / seg
            r = max(radii[i] * (1 - (flute if k % 2 else 0)), 0.01)
            ring.append(p + (u * math.cos(a) + v * math.sin(a)) * r)
        rings.append(ring)
    m.loft(key, rings)
    return rings


def dome(r, n=4):
    """(radius, height) steps of a rounded end."""
    return [(r * math.cos(math.pi / 2 * i / n), r * math.sin(math.pi / 2 * i / n)) for i in range(1, n + 1)]


def wobble(rng, waves=(2, 3, 5, 7), size=0.1):
    """A smooth bumpy ring: angle -> about 1."""
    parts = [(w, rng.uniform(0, math.tau), rng.uniform(0.5, 1) * size / (1 + i * 0.5)) for i, w in enumerate(waves)]
    return lambda a: 1 + sum(s * math.sin(w * a + p) for w, p, s in parts)


def layer(m, key, cx, cz, a, b, y0, y1, shape, rng, n=22, jag=0.03, top=0.93, power=2.6):
    """One band of rock: a rounded block `a` by `b` (half sizes), its shoulders worn."""
    jit = [rng.uniform(1 - jag, 1 + jag) for _ in range(n)]
    h = y1 - y0
    rings = []
    for y, k in ((y0, 0.97), (y0 + h * 0.22, 1.0), (y0 + h * 0.78, 0.99), (y1, top)):
        ring = []
        for i in range(n):
            t = math.tau * i / n
            c, s = math.cos(t), math.sin(t)
            q = (abs(c) ** power + abs(s) ** power) ** (-1 / power) * shape(t) * jit[i] * k
            ring.append((cx + a * q * c, y, cz + b * q * s))
        rings.append(ring)
    m.loft(key, rings)


BANDS = ("Rock", "RockPale", "Rock", "RockDark", "Rock", "RockPale", "RockDark")


def rock_mats():
    return dict(Rock=(ROCK, "Concrete", 0, 28), RockDark=(ROCK_DARK, "Concrete", 0, 28), RockPale=(ROCK_PALE, "Concrete", 0, 28))


def tower(m, cx, cz, a, b, y0, heights, sizes, rng, n=22, start=0, waves=(2, 3, 5, 7), rough=0.1, power=2.6):
    """Bands stacked up: `sizes` scales each one's footprint."""
    shape = wobble(rng, waves, rough)
    y = y0
    for i, (h, k) in enumerate(zip(heights, sizes)):
        layer(m, BANDS[(i + start) % len(BANDS)], cx + rng.uniform(-0.012, 0.012) * a, cz + rng.uniform(-0.012, 0.012) * b, a * k, b * k, y - (0.12 if i else 0), y + h, shape, rng, n, power=power)
        y += h
    return y


def leaf(m, key, a, b, w, thick, sag=0.0, tip=None):
    """A thick pointed leaf, hollowed along its top (agave, yucca)."""
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    side = d.cross(Vector((0, 1, 0)))
    side = Vector((1, 0, 0)) if side.length < 1e-3 else side.normalized()
    up = side.cross(d).normalized()
    rings = []
    for t, k in ((0, 0.62), (0.3, 1.0), (0.62, 0.8), (0.88, 0.34)):
        c = a.lerp(b, t) + Vector((0, sag * math.sin(math.pi * t), 0))
        h = w / 2 * k
        rings.append([c - side * h + up * thick * 0.9, c - up * thick * 0.7, c + side * h + up * thick * 0.9, c + up * thick * 0.25])
    end = b
    pts = [p for r in rings for p in r] + [end]
    faces = [(k * 4 + i, k * 4 + (i + 1) % 4, k * 4 + 4 + (i + 1) % 4, k * 4 + 4 + i) for k in range(3) for i in range(4)]
    faces += [(0, 1, 2, 3)] + [(12 + i, 12 + (i + 1) % 4, 16) for i in range(4)]
    m.add(key, pts, faces)
    if tip:
        m.cyl(tip, end - d * 0.22, end + d * 0.3, 0.075, 0.01, 5)


def flower(m, key, at, r, petals=5, cup=0.5, heart=None):
    """An open cup of petals."""
    x, y, z = at
    for i in range(petals):
        a = math.tau * i / petals
        c, s = math.cos(a), math.sin(a)
        blade(m, key, (x, y, z), (x + r * c, y + r * cup, z + r * s), r * 1.1, r * 0.08, r * 0.06)
    if heart:
        m.cyl(heart, (x, y + r * 0.08, z), (x, y + r * 0.42, z), r * 0.24, r * 0.12, 5)


# --- cactus --------------------------------------------------------------------------------------------


def saguaro(name, height, r, arms, seed):
    m = new(name, Trunk=(CACTUS, "Accent", 0, 60), Spines=(SPINE, "Accent"), Blossom=(rgb(255, 246, 232), "Accent"), Heart=(rgb(246, 196, 76), "Accent"))
    rng = random.Random(seed)
    ribs = 26

    def spines(rings, every=1, size=0.26):
        for ring in rings[1:-2:every]:
            mid = sum(ring, Vector()) / len(ring)
            for k in range(0, len(ring), 2):
                p = ring[k]
                out = (p - mid).normalized()
                q = (out + out.cross(Vector((0, 1, 0))) * (0.5 if k % 4 else -0.5) + Vector((0, 0.15, 0))).normalized()
                m.cyl("Spines", p - out * 0.05, p + q * size, 0.036, 0.008, 3)

    def crown(at, radius, n):
        x, y, z = at
        for i in range(n):
            a = math.tau * i / n + 0.4
            flower(m, "Blossom", (x + radius * math.cos(a), y, z + radius * math.sin(a)), 0.42, 6, 0.7, "Heart")

    steps = 11
    path = [(0, -0.6, 0)] + [(0.12 * math.sin(i * 0.8), height * i / steps, 0.1 * math.cos(i * 0.7)) for i in range(1, steps + 1)]
    radii = [r * 0.78] + [r * (0.84 + 0.16 * math.sin(math.pi * min(1, i / steps * 1.15))) for i in range(1, steps + 1)]
    last = Vector(path[-1])
    for rr, yy in dome(radii[-1], 5):
        path.append(tuple(last + Vector((0, yy, 0))))
        radii.append(rr)
    spines(sweep(m, "Trunk", path, radii, ribs, 0.17, (1, 0, 0)))
    crown(path[-3], radii[-3] * 0.95, 5)
    for angle, y0, out, up, rr in arms:
        with m.at(turn_y(angle)):
            pts = [(r * 0.35, y0, 0), (r + out * 0.35, y0 - 0.1, 0)]
            for i in range(1, 6):  # the elbow
                a = math.pi / 2 * i / 5
                pts.append((r + out * 0.35 + out * 0.65 * math.sin(a), y0 + out * 0.7 * (1 - math.cos(a)), 0))
            x, y, _ = pts[-1]
            for i in range(1, 5):
                pts.append((x + rng.uniform(-0.05, 0.05), y + up * i / 4, 0))
            rad = [rr * 0.8, rr * 0.88] + [rr * (0.9 + 0.1 * i / 9) for i in range(9)]
            end = Vector(pts[-1])
            for q, yy in dome(rr, 4):
                pts.append(tuple(end + Vector((0, yy, 0))))
                rad.append(q)
            spines(sweep(m, "Trunk", pts, rad, 18, 0.17, (0, 0, 1)), 1, 0.22)
            crown(pts[-3], rad[-3] * 0.9, 3)
    return m


def prickly_pear():
    m = new("CactusPear", Trunk=(rgb(112, 164, 104), "Accent", 0, 60), TrunkLight=(rgb(146, 188, 116), "Accent", 0, 60),
            Fruit=(rgb(206, 62, 92), "Accent"), Spines=(SPINE, "Accent"), Blossom=(rgb(255, 208, 70), "Accent"))
    rng = random.Random(12)

    def pad(matrix, w, h, depth, light):
        with m.at(matrix):
            key = "TrunkLight" if light else "Trunk"
            ball(m, key, (0, h / 2, 0), (w / 2, h / 2, 0.26 + w * 0.05), 11, 6)
            for i in range(3):  # dots of spines on both faces
                x, y = rng.uniform(-0.3, 0.3) * w, h * (0.5 + rng.uniform(-0.32, 0.34))
                inside = 1 - (2 * x / w) ** 2 - (2 * y / h - 1) ** 2
                z = (0.26 + w * 0.05) * math.sqrt(max(inside, 0.02))
                for s in (-1, 1):
                    m.cyl("Spines", (x, y, s * (z - 0.03)), (x + 0.06, y + 0.12, s * (z + 0.2)), 0.03, 0.008, 3)
        if depth == 0:
            for i in range(rng.randint(2, 4)):
                a = math.radians(rng.uniform(40, 140))
                with m.at(matrix):
                    x, y = w / 2 * math.cos(a), h / 2 + h / 2 * math.sin(a)
                    if rng.random() < 0.7:
                        ball(m, "Fruit", (x, y + 0.14, 0), (0.17, 0.27, 0.17), 6, 4)
                    else:
                        flower(m, "Blossom", (x, y, 0), 0.4, 5, 0.8)
            return
        spread = (-38, 34) if rng.random() < 0.6 else (-52, 4, 50)
        for a in spread:
            t = math.radians(90 - a)
            at = (w / 2 * 0.86 * math.cos(t), h / 2 + h / 2 * 0.86 * math.sin(t), 0)
            k = rng.uniform(0.74, 0.92)
            pad(matrix @ move(*at) @ turn_z(-a * 0.8) @ turn_y(rng.uniform(-40, 40)), w * k, h * k, depth - 1, not light if rng.random() < 0.6 else light)

    for x, z, yaw, size, lean in ((0, 0, 10, 2.5, 4), (1.7, 0.9, 70, 2.1, 16), (-1.6, 0.7, -40, 2.2, -14), (0.3, -1.6, 120, 1.8, 10)):
        pad(move(x, -0.25, z) @ turn_y(yaw) @ turn_z(lean), size * 0.86, size * 1.12, 2, rng.random() < 0.4)
    return m


def barrel():
    m = new("CactusBarrel", Trunk=(CACTUS_LIGHT, "Accent", 0, 60), Spines=(rgb(250, 214, 120), "Accent"), Blossom=(rgb(246, 116, 88), "Accent"), Heart=(rgb(255, 220, 110), "Accent"),
            Stone=(ROCK_PALE, "Concrete", 0, 28))
    rng = random.Random(6)
    for x, z, r, h in ((0, 0, 1.5, 3.1), (2.2, 0.7, 1.05, 1.9), (-1.6, 1.5, 0.9, 1.6), (0.9, -1.9, 0.75, 1.2)):
        steps = 9
        path, radii = [], []
        for i in range(steps + 1):
            t = i / steps
            path.append((x, -0.25 + (h + 0.25) * (1 - math.cos(math.pi * t)) / 2, z))
            radii.append(max(r * math.sin(math.pi * (0.16 + 0.84 * t)) ** 0.75 if t < 1 else 0.05, 0.05))
        rings = sweep(m, "Trunk", path, radii, 28, 0.15, (1, 0, 0))
        for ring in rings[2:-1]:
            mid = sum(ring, Vector()) / len(ring)
            for k in range(0, len(ring), 2):
                out = (ring[k] - mid).normalized()
                m.cyl("Spines", ring[k] - out * 0.04, ring[k] + (out + Vector((0, 0.45, 0))) * 0.24, 0.035, 0.008, 3)
        for i in range(5 if r > 1 else 3):
            a = math.tau * i / (5 if r > 1 else 3)
            flower(m, "Blossom", (x + r * 0.34 * math.cos(a), h * 0.955, z + r * 0.34 * math.sin(a)), 0.36, 6, 0.8, "Heart")
    for x, z, r in ((-2.6, -0.5, 0.7), (2.6, -1.2, 0.5), (-0.9, 2.9, 0.45)):
        layer(m, "Stone", x, z, r, r * 0.8, -0.2, r * 0.8, wobble(rng, size=0.14), rng, 10, 0.08, 0.6)
    return m


def agave(name, stalk):
    m = new(name, Leaves=(rgb(132, 172, 150), "Accent", 0, 50), LeavesLight=(rgb(170, 200, 168), "Accent", 0, 50), Tips=(rgb(112, 70, 58), "Accent"),
            Stalk=(rgb(150, 164, 98), "Accent"), Blossom=(rgb(248, 204, 78), "Accent"))
    rng = random.Random(3 if stalk else 8)
    count, golden = 34, 137.5
    for i in range(count):
        t = i / (count - 1)  # the outside first, lying low; the heart upright
        a = math.radians(i * golden)
        el = math.radians(12 + 68 * t ** 0.9 + rng.uniform(-3, 3))
        long = 3.3 - 1.1 * t + rng.uniform(-0.15, 0.15)
        c, s = math.cos(a), math.sin(a)
        a0 = 0.45 * (1 - t * 0.6)
        leaf(m, "LeavesLight" if i % 3 == 0 else "Leaves", (a0 * c, 0.2 + t * 0.35, a0 * s),
             (long * math.cos(el) * c, 0.25 + long * math.sin(el), long * math.cos(el) * s), 0.86 - 0.3 * t, 0.17, 0.16, "Tips")
    if stalk:
        top = 13.5
        sweep(m, "Stalk", [(0, 0.4, 0), (0.05, 5, 0), (0.2, 10, 0.05), (0.35, top, 0.1)], [0.3, 0.24, 0.17, 0.08], 8)
        for i in range(11):
            y = 6.8 + i * 0.6
            a = math.radians(i * golden)
            reach = 2.3 * (1 - i / 13)
            c, s = math.cos(a), math.sin(a)
            x0 = 0.05 + 0.3 * (y - 5) / 8.5
            sweep(m, "Stalk", [(x0, y, 0.05), (x0 + reach * 0.6 * c, y + 0.2, reach * 0.6 * s), (x0 + reach * c, y + 0.7, reach * s)], [0.09, 0.07, 0.05], 5)
            for k in range(7):
                b = math.tau * k / 7
                spike(m, "Blossom", (x0 + reach * c + 0.24 * math.cos(b), y + 0.68, reach * s + 0.24 * math.sin(b)), 0.62, 0.13, (0.24 * math.cos(b), 0.24 * math.sin(b)))
    return m


# --- trees ----------------------------------------------------------------------------------------------


def joshua(name, seed, height):
    m = new(name, Trunk=(rgb(142, 112, 86), "Accent", 0, 40), Shag=(rgb(186, 156, 112), "Accent"), Leaves=(rgb(108, 144, 92), "Accent"), LeavesLight=(rgb(150, 178, 110), "Accent"),
            Blossom=(rgb(248, 242, 214), "Accent"))
    rng = random.Random(seed)

    def head(at, axis, size):
        axis = Vector(axis).normalized()
        u = axis.orthogonal().normalized()
        v = axis.cross(u)
        n = 34
        for i in range(n):
            y = 1 - 1.5 * (i + 0.5) / n  # from straight on to a little behind
            r = math.sqrt(max(0, 1 - y * y))
            a = i * 2.39996
            d = axis * y + (u * math.cos(a) + v * math.sin(a)) * r
            start = Vector(at) + d * 0.25
            leaf(m, "LeavesLight" if i % 3 == 0 else "Leaves", start, start + d * size * rng.uniform(0.85, 1.1), 0.36, 0.08)
        for i in range(16):  # last year's leaves, hanging back along the branch
            a = math.tau * i / 16
            d = (u * math.cos(a) + v * math.sin(a)) * 0.75 - axis * 0.8
            start = Vector(at) - axis * rng.uniform(0.3, 1.0)
            blade(m, "Shag", start, start + d * size * 0.7, 0.24, 0.02, 0.05)
        if rng.random() < 0.4:
            for i in range(12):
                a = i * 2.39996
                p = Vector(at) + axis * (size * 0.65 + i * 0.09) + (u * math.cos(a) + v * math.sin(a)) * 0.3
                ball(m, "Blossom", tuple(p), 0.2, 6, 4)

    def limb(a, d, long, r, depth):
        a, d = Vector(a), Vector(d).normalized()
        mid = a + d * long * 0.5 + Vector((rng.uniform(-0.2, 0.2), 0, rng.uniform(-0.2, 0.2)))
        d2 = (d + Vector((0, 0.35, 0))).normalized()
        b = mid + d2 * long * 0.5
        sweep(m, "Trunk", [a - d * 0.25, mid, b], [r, r * 0.9, r * 0.82], 9)
        if depth == 0:
            head(tuple(b), d2, 1.75)
            return
        n = 2 if rng.random() < 0.55 else 3
        base = rng.uniform(0, math.tau)
        for i in range(n):
            t = base + math.tau * i / n
            out = Vector((math.cos(t), 0, math.sin(t)))
            limb(tuple(b), d2 * 0.55 + out * 0.8 + Vector((0, 0.25, 0)), long * rng.uniform(0.62, 0.82), r * 0.76, depth - 1)

    m.cyl("Trunk", (0, -0.5, 0), (0, 0.9, 0), 1.0, 0.72, 10)
    limb((0, 0.6, 0), (0.06, 1, 0.03), height * 0.42, 0.72, 2)
    return m


def ocotillo():
    m = new("DesertOcotillo", Trunk=(rgb(126, 118, 88), "Accent"), Leaves=(rgb(120, 158, 86), "Accent"), Blossom=(rgb(232, 82, 58), "Accent"))
    rng = random.Random(17)
    for i in range(14):
        a = math.tau * i / 14 + rng.uniform(-0.15, 0.15)
        out = rng.uniform(2.2, 4.4)
        h = rng.uniform(8, 11)
        c, s = math.cos(a), math.sin(a)
        path = [(0.25 * c, -0.2, 0.25 * s)] + [((0.25 + out * t ** 1.5) * c, h * (t - 0.08 * t * t), (0.25 + out * t ** 1.5) * s) for t in (0.2, 0.4, 0.6, 0.8, 1)]
        sweep(m, "Trunk", path, [0.2, 0.16, 0.14, 0.12, 0.09, 0.05], 5)
        for k in range(24):
            t = 0.12 + 0.8 * k / 24
            j = min(int(t * 5), 4)
            p = Vector(path[j]).lerp(Vector(path[j + 1]), t * 5 - j)
            b = k * 2.4
            q = p + Vector((math.cos(b) * 0.42, 0.22, math.sin(b) * 0.42))
            blade(m, "Leaves", p, q, 0.22, 0.03, 0.04)
        tip = Vector(path[-1])
        d = (tip - Vector(path[-2])).normalized()
        for k in range(12):
            b = k * 2.4
            p = tip + d * (-0.5 + k * 0.12)
            spike(m, "Blossom", tuple(p), 0.42, 0.09, (0.26 * math.cos(b), 0.26 * math.sin(b)))
    return m


def branches(m, key, rng, a, d, long, r, depth, ends):
    a, d = Vector(a), Vector(d).normalized()
    pts, rad = [a - d * r * 0.4], [r]
    p = a
    for i in range(3):
        d = (d + Vector((rng.uniform(-0.3, 0.3), rng.uniform(-0.05, 0.22), rng.uniform(-0.3, 0.3)))).normalized()
        p = p + d * long / 3
        pts.append(p)
        rad.append(r * (1 - 0.14 * (i + 1)))
    if depth == 0:
        rad[-1] = 0.03
    sweep(m, key, pts, rad, 8 if r > 0.3 else 5)
    ends.append((p, r))
    if depth:
        base = rng.uniform(0, math.tau)
        n = 3 if depth > 1 else 2
        for i in range(n):
            t = base + math.tau * i / n + rng.uniform(-0.3, 0.3)
            out = Vector((math.cos(t), rng.uniform(0.1, 0.6), math.sin(t)))
            branches(m, key, rng, p, d * 0.7 + out, long * rng.uniform(0.6, 0.8), r * 0.56, depth - 1, ends)


def snag():
    m = new("DesertSnag", Trunk=(DEAD, "Accent", 0, 45), Roots=(rgb(150, 128, 108), "Accent"))
    rng = random.Random(28)
    branches(m, "Trunk", rng, (0, 0, 0), (0.15, 1, 0.05), 5.2, 0.85, 3, [])
    for i in range(6):
        a = math.tau * i / 6 + 0.3
        c, s = math.cos(a), math.sin(a)
        sweep(m, "Roots", [(0.4 * c, 0.9, 0.4 * s), (1.1 * c, 0.25, 1.1 * s), (2.3 * c, -0.25, 2.3 * s)], [0.34, 0.26, 0.1], 6)
    return m


def oak(name, seed, spread, height):
    """A valley oak: a short leaning trunk, wide limbs, and a broad dusty crown in clumps."""
    m = new(name, Trunk=(BARK, "Accent", 0, 45), Leaves=(rgb(122, 150, 78), "Accent", 0, 70), LeavesLight=(rgb(160, 180, 94), "Accent", 0, 70), LeavesDark=(rgb(92, 120, 68), "Accent", 0, 70))
    rng = random.Random(seed)
    fork = height * 0.32
    sweep(m, "Trunk", [(0, -0.6, 0), (0.1, 1.2, 0), (0.45, fork * 0.6, 0.15), (0.6, fork, 0.2)], [1.75, 1.15, 0.98, 0.9], 10)
    for i in range(5):
        a = math.tau * i / 5
        sweep(m, "Trunk", [(0.5 * math.cos(a), 1.2, 0.5 * math.sin(a)), (1.4 * math.cos(a), 0.3, 1.4 * math.sin(a)), (2.4 * math.cos(a), -0.3, 2.4 * math.sin(a))], [0.5, 0.42, 0.18], 6)

    def clump(key, at, r):
        # a lumpy ball, flat underneath
        shape = wobble(rng, (3, 4, 6, 9), 0.09)
        rings, n = [], 13
        for y, k in ((-0.45, 0.5), (-0.36, 0.86), (0.0, 1.0), (0.38, 0.88), (0.68, 0.6), (0.86, 0.22)):
            rings.append([(at[0] + r * k * shape(math.tau * j / n + y) * math.cos(math.tau * j / n), at[1] + r * 0.82 * y * (1 + 0.06 * math.sin(3 * j)), at[2] + r * k * shape(math.tau * j / n + y) * math.sin(math.tau * j / n)) for j in range(n)])
        m.loft(key, rings)

    limbs = 6
    for i in range(limbs):
        a = math.tau * i / limbs + rng.uniform(-0.2, 0.2)
        out = spread * rng.uniform(0.62, 0.8)
        y = height * rng.uniform(0.56, 0.68)
        c, s = math.cos(a), math.sin(a)
        sweep(m, "Trunk", [(0.6, fork - 0.3, 0.2), (0.6 + out * 0.4 * c, fork + (y - fork) * 0.55, 0.2 + out * 0.4 * s), (0.6 + out * c, y, 0.2 + out * s)], [0.62, 0.42, 0.22], 7)
        clump("LeavesDark" if i % 3 == 0 else "Leaves", (0.6 + out * c, y + 0.6, 0.2 + out * s), spread * rng.uniform(0.36, 0.44))
        clump("LeavesLight", (0.6 + out * 0.82 * c, y + spread * 0.3, 0.2 + out * 0.82 * s), spread * rng.uniform(0.24, 0.3))
    clump("Leaves", (0.6, height * 0.76, 0.2), spread * 0.52)
    for i in range(4):
        a = math.tau * i / 4 + 0.5
        clump("LeavesLight", (0.6 + spread * 0.27 * math.cos(a), height * 0.91, 0.2 + spread * 0.27 * math.sin(a)), spread * 0.28)
    return m


# --- low plants --------------------------------------------------------------------------------------------


def sage(name, seed):
    m = new(name, Twigs=(rgb(128, 108, 88), "Accent"), Leaves=(SAGE, "Accent", 0, 70), LeavesLight=(SAGE_LIGHT, "Accent", 0, 70), LeavesDark=(SAGE_DARK, "Accent", 0, 70),
            Blossom=(rgb(166, 140, 206), "Accent"))
    rng = random.Random(seed)
    lumps = []
    for i in range(7):
        a = math.tau * i / 6
        d = 0 if i == 6 else rng.uniform(1.0, 1.5)
        r = rng.uniform(0.9, 1.2) if i < 6 else 1.45
        lumps.append((d * math.cos(a), r * 0.62 + (0.45 if i == 6 else 0), d * math.sin(a), r))
    for i, (x, y, z, r) in enumerate(lumps):
        ball(m, "LeavesDark" if i % 3 == 0 else "Leaves", (x, y, z), (r, r * 0.8, r), 10, 6)
        for _ in range(26):  # sprigs all over
            a, e = rng.uniform(0, math.tau), rng.uniform(0.05, 1.45)
            d = Vector((math.cos(a) * math.cos(e), math.sin(e), math.sin(a) * math.cos(e)))
            p = Vector((x, y, z)) + Vector((d.x * r, d.y * r * 0.8, d.z * r)) * 0.92
            blade(m, "LeavesLight" if rng.random() < 0.6 else "Leaves", p, p + d * rng.uniform(0.4, 0.62) + Vector((0, 0.12, 0)), 0.22, 0.03, 0.05)
        for _ in range(3):
            a = rng.uniform(0, math.tau)
            p = Vector((x + r * 0.45 * math.cos(a), y + r * 0.66, z + r * 0.45 * math.sin(a)))
            m.cyl("Twigs", p, p + Vector((0.1 * math.cos(a), 0.6, 0.1 * math.sin(a))), 0.03, 0.02, 4)
            spike(m, "Blossom", (p.x + 0.1 * math.cos(a), p.y + 0.5, p.z + 0.1 * math.sin(a)), 0.62, 0.1)
    return m


def grass(name, seed, clumps, size):
    """Dry golden bunchgrass."""
    m = new(name, Grass=(GOLD, "Accent", 0, 80), GrassLight=(GOLD_LIGHT, "Accent", 0, 80), GrassDry=(GOLD_DEEP, "Accent", 0, 80), Seeds=(rgb(250, 232, 180), "Accent"))
    rng = random.Random(seed)
    for i in range(clumps):
        a = i * 2.39996
        d = 0.85 * math.sqrt(i)
        x, z = d * math.cos(a), d * math.sin(a)
        h = size * rng.uniform(0.7, 1.1) * (1 - 0.06 * i)
        for k in range(15):
            b = k * 2.39996 + rng.uniform(-0.2, 0.2)
            lean = h * (0.12 + 0.55 * k / 15)
            top = h * (1 - 0.32 * k / 15)
            blade(m, ("Grass", "GrassLight", "GrassDry")[k % 3], (x + 0.1 * math.cos(b), -0.1, z + 0.1 * math.sin(b)), (x + lean * math.cos(b), top, z + lean * math.sin(b)), 0.2, 0.14, 0.05)
        for k in range(3):
            b = rng.uniform(0, math.tau)
            tx, tz = x + 0.4 * math.cos(b), z + 0.4 * math.sin(b)
            top = h * rng.uniform(1.15, 1.35)
            m.cyl("GrassDry", (x, 0, z), (tx, top, tz), 0.03, 0.02, 3)
            spike(m, "Seeds", (tx, top - 0.1, tz), 0.6, 0.09, (0.12 * math.cos(b), 0.12 * math.sin(b)))
    return m


def poppies():
    m = new("DesertPoppies", Grass=(rgb(146, 172, 118), "Accent", 0, 80), Stems=(rgb(128, 156, 98), "Accent"), FlowerRed=(rgb(255, 146, 44), "Accent"), FlowerYellow=(rgb(255, 200, 66), "Accent"),
            FlowerBlue=(rgb(134, 122, 208), "Accent"))
    rng = random.Random(40)
    for i in range(34):
        a = i * 2.39996
        d = 0.62 * math.sqrt(i) + rng.uniform(-0.15, 0.15)
        x, z = d * math.cos(a), d * math.sin(a)
        for k in range(4):
            b = rng.uniform(0, math.tau)
            blade(m, "Grass", (x, -0.05, z), (x + 0.45 * math.cos(b), rng.uniform(0.3, 0.6), z + 0.45 * math.sin(b)), 0.16, 0.08, 0.04)
        h = rng.uniform(0.9, 1.5)
        m.cyl("Stems", (x, 0, z), (x, h, z), 0.035, 0.03, 4)
        if i % 6 == 5:  # a lupine among them
            for k in range(7):
                b = k * 2.4
                ball(m, "FlowerBlue", (x + 0.12 * math.cos(b), h - 0.1 + k * 0.11, z + 0.12 * math.sin(b)), 0.13 - k * 0.008, 5, 4)
        else:
            flower(m, "FlowerRed", (x, h, z), rng.uniform(0.32, 0.42), 4, 0.75, "FlowerYellow")
    return m


# --- rock ----------------------------------------------------------------------------------------------------


def boulders(name, seed, stones):
    m = new(name, **rock_mats())
    rng = random.Random(seed)
    for i, (x, z, a, b, h, yaw) in enumerate(stones):
        with m.at(move(x, 0, z) @ turn_y(yaw)):
            n = 3 if h < 3 else 5
            each = [rng.uniform(0.7, 1.3) for _ in range(n)]
            total = sum(each)
            sizes = [0.94, 1.0, 0.95, 0.84, 0.66][:n] if n == 5 else [0.98, 1.0, 0.8]
            tower(m, 0, 0, a, b, -0.5, [(h + 0.5) * e / total for e in each], sizes, rng, 13, i, (2, 3, 4), 0.09)
    return m


def hoodoo():
    """A wind-worn column with a slab balanced on it, 24 high, and a stump beside it."""
    m = new("RockStack", **rock_mats())
    rng = random.Random(33)
    tower(m, 0, 0, 4.4, 4.0, -0.6, [2.2, 1.6, 2.4, 2.0, 2.6, 1.8, 1.6, 2.2], [1.2, 1.02, 0.84, 0.88, 0.68, 0.72, 0.54, 0.5], rng, 16, 0, (2, 3, 5), 0.1)
    tower(m, 0.5, 0.2, 4.6, 4.2, 15.6, [1.4, 2.6, 1.5, 0.9], [0.7, 1.05, 0.96, 0.7], rng, 16, 1, (2, 3, 5), 0.1)
    tower(m, 7.2, 2.6, 2.7, 2.5, -0.6, [2.0, 1.8, 1.4, 2.0, 1.3], [1.2, 0.98, 0.84, 0.88, 0.66], rng, 13, 2, (2, 3, 4), 0.1)
    tower(m, -5.6, -2.6, 2.4, 2.1, -0.5, [1.4, 1.2, 0.9], [1, 0.95, 0.72], rng, 12, 1, (2, 3), 0.1)
    return m


def arch():
    """A natural arch, 66 wide and 36 high; the way through is 30 wide and 26 high at its middle."""
    m = new("MesaArch", **rock_mats())
    rng = random.Random(52)
    edges = [-1, 2.6, 6.4, 9.0, 12.8, 16.0, 19.6, 23.0, 26.6, 30.2, 33.4, 36.0]
    outer = [33, 32, 30.6, 31, 29.2, 28.6, 28.8, 27.4, 25.6, 22, 16]
    inner = [13.6, 14.6, 15.4, 15.4, 14.6, 12.8, 9.4, 4.4]  # half the opening, band by band
    deep = [10.5, 9.6, 8.6, 9.0, 8.0, 8.2, 7.6, 7.8, 7.4, 6.8, 5.2]
    left, right, over = wobble(rng, (2, 3, 5), 0.06), wobble(rng, (2, 3, 5), 0.06), wobble(rng, (2, 3, 5, 7), 0.05)
    for i, (y0, y1) in enumerate(zip(edges, edges[1:])):
        key = BANDS[i % len(BANDS)]
        lo = y0 - (0.12 if i else 0)
        if i < len(inner):
            half = (outer[i] - inner[i]) / 2
            for s, shape, wide in ((-1, left, 1.0), (1, right, 0.92)):
                layer(m, key, s * (inner[i] + half), rng.uniform(-0.2, 0.2), half * wide, deep[i], lo, y1, shape, rng, 18, 0.03, 0.95, 3)
        else:
            layer(m, key, rng.uniform(-0.3, 0.3), 0, outer[i], deep[i], lo, y1, over, rng, 30, 0.03, 0.95, 3)
    tower(m, -24, -13, 4.5, 3.6, -0.6, [2, 1.7, 1.4], [1, 0.94, 0.7], rng, 13, 1, (2, 3), 0.1)
    tower(m, 26, 12, 3.8, 3.2, -0.6, [1.7, 1.6, 1.2], [1, 0.92, 0.68], rng, 13, 3, (2, 3), 0.1)
    return m


def butte():
    """A flat-topped mesa, about 130 by 90 and 58 high, on a skirt of fallen sand and stone."""
    m = new("MesaButte", Skirt=(rgb(226, 188, 138), "Concrete", 0, 50), **rock_mats())
    rng = random.Random(71)
    shape = wobble(rng, (2, 3, 5, 9, 13), 0.075)
    n = 44
    rings = []
    for y, k in ((-1.5, 1.0), (0.6, 0.95), (5, 0.86), (11, 0.77), (17, 0.7)):
        rings.append([(66 * k * shape(math.tau * i / n) * math.cos(math.tau * i / n), y + rng.uniform(-0.5, 0.5) * (1 if y > 0 else 0), 47 * k * shape(math.tau * i / n) * math.sin(math.tau * i / n)) for i in range(n)])
    m.loft("Skirt", rings)
    heights = [5.5, 4, 7.5, 3, 8, 4.5, 6, 3.2]
    sizes = [0.735, 0.71, 0.685, 0.7, 0.655, 0.64, 0.665, 0.62]
    y = 14.5
    for i, (h, k) in enumerate(zip(heights, sizes)):
        layer(m, BANDS[i % len(BANDS)], rng.uniform(-0.4, 0.4), rng.uniform(-0.4, 0.4), 66 * k, 47 * k, y - (0.12 if i else 0), y + h, shape, rng, n, 0.022, 0.965, 2.4)
        y += h
    # a lone tower standing off one end, and boulders down the skirt
    tower(m, 57, 12, 9, 8, 0, [7, 5, 6, 4, 7, 3.5, 5], [1.25, 1.05, 0.92, 0.95, 0.8, 0.84, 0.62], rng, 18, 2, (2, 3, 5), 0.1)
    for i in range(11):
        a = math.tau * i / 11 + rng.uniform(-0.15, 0.15)
        r = rng.uniform(2.2, 4.4)
        q = 0.93 * shape(a)
        tower(m, 66 * q * math.cos(a), 47 * q * math.sin(a), r, r * 0.85, -0.8, [r * 0.6, r * 0.5, r * 0.4], [1, 0.95, 0.7], rng, 11, i, (2, 3), 0.1)
    return m


def drift():
    """Sand blown up against something: 16 by 6 and under a stud high, thinning out to nothing."""
    m = new("SandDrift", Sand=(SAND, "Concrete", 0, 80))
    rng = random.Random(9)
    shape = wobble(rng, (2, 3, 5), 0.12)
    n, rings = 28, []
    for k, y in ((1.0, -0.3), (0.9, 0.05), (0.72, 0.34), (0.48, 0.66), (0.24, 0.86), (0.05, 0.92)):
        rings.append([(8 * k * shape(math.tau * i / n) * math.cos(math.tau * i / n) + (1 - k) * 0.8, y, 3 * k * shape(math.tau * i / n) * math.sin(math.tau * i / n) + (1 - k) * 0.7) for i in range(n)])
    m.loft("Sand", rings)
    return m


# --- by the road -------------------------------------------------------------------------------------------------


def fence():
    """12 studs of old split-rail fence. One post, at its left end: a run needs a last one."""
    m = new("TrailFence", Wood=(DEAD, "Wood", 0.05), WoodDark=(rgb(150, 130, 110), "Wood", 0.05))
    m.box("WoodDark", (-6, -0.8, 0), (0.8, 5.0, 0.8), turn_y(8), 0.86)
    for y0, y1, z in ((1.3, 1.1, -0.5), (3.0, 3.3, -0.5)):
        m.hexa("Wood", [(-6.7, y0, z - 0.2), (-6.7, y0 + 0.5, z - 0.16), (-6.7, y0 + 0.46, z + 0.2), (-6.7, y0 - 0.04, z + 0.16),
                        (5.1, y1 + 0.02, z - 0.16), (5.1, y1 + 0.42, z - 0.2), (5.1, y1 + 0.48, z + 0.16), (5.1, y1 - 0.02, z + 0.2)])
    return m


def billboard():
    """A roadside billboard on timber legs, 30 wide and 21 high; the map letters its Face."""
    m = new("TrailBillboard", Wood=(WOOD, "Wood", 0.06), WoodDark=(WOOD_DARK, "Wood", 0.06), Face=(rgb(54, 126, 132), "Accent"), Trim=(rgb(244, 232, 204), "Accent", 0.05), Iron=(IRON, "Metal"),
            Sun=(rgb(250, 190, 84), "Accent"), SunRay=(rgb(240, 146, 76), "Accent"), Rock=(ROCK, "Concrete", 0, 28), RockPale=(ROCK_PALE, "Concrete", 0, 28))
    rng = random.Random(4)
    for x in (-11, 0, 11):
        m.box("WoodDark", (x, -1, 0.9), (1, 19.4, 1))
        m.beam("WoodDark", (x, 0, 6.4), (x, 11, 1.3), 0.6)
        m.box("WoodDark", (x, -0.8, 6.6), (0.9, 1.6, 0.9))
        layer(m, "Rock" if x else "RockPale", x, 0.9, 1.5, 1.3, -0.4, 0.8, wobble(rng, size=0.12), rng, 11, 0.06, 0.8)
    for x0, x1 in ((-11, 0), (11, 0)):
        m.beam("Wood", (x0, 1.6, 1.65), (x1, 7.4, 1.65), 0.45, 0.35)
    for i in range(4):  # the backing boards
        m.box("Wood", (0, 8.1 + i * 2.75, 0.14), (29.2, 2.6, 0.36))
    m.box("Face", (0, 8.4, -0.27), (28.9, 10.1, 0.3))
    for y in (8.0, 18.3):
        m.box("Trim", (0, y, -0.4), (29.8, 0.6, 0.62))
    for s in (-1, 1):
        m.box("Trim", (s * 14.6, 8.6, -0.4), (0.6, 9.7, 0.62))
    # a half sun coming up over the top
    pts = [(5.2 * math.cos(math.pi * i / 16), 18.86 + 5.2 * math.sin(math.pi * i / 16)) for i in range(17)]
    m.prism("Sun", pts, -0.45, 0.1, "z")
    for i in range(9):
        a = math.pi * (i + 0.5) / 9
        c, s = math.cos(a), math.sin(a)
        m.prism("SunRay", [(5.6 * c + 0.55 * s, 18.86 + 5.6 * s - 0.55 * c + 0.3), (5.6 * c - 0.55 * s, 18.86 + 5.6 * s + 0.55 * c + 0.3), (7.9 * c, 18.86 + 7.9 * s + 0.3)], -0.35, 0.0, "z")
    m.box("Wood", (0, 6.9, -1.4), (28, 0.3, 2.2))  # a catwalk to stand on
    for x in (-13, -4.5, 4.5, 13):
        m.beam("Iron", (x, 6.95, -2.3), (x, 5.2, 0.35), 0.2)
    return m


def ramada():
    """A picnic shade by the road: 22 by 14, timber on stone feet, a table and benches under it."""
    m = new("TrailRamada", Wood=(WOOD, "Wood", 0.05), WoodDark=(WOOD_DARK, "Wood", 0.05), Trim=(rgb(212, 176, 128), "Wood"), Floor=(rgb(222, 190, 150), "Concrete", 0.08), Iron=(IRON, "Metal"), **rock_mats())
    rng = random.Random(15)
    m.box("Floor", (0, -0.4, 0), (22, 0.7, 14))
    for sx in (-1, 1):
        for sz in (-1, 1):
            x, z = sx * 9, sz * 5
            tower(m, x, z, 1.35, 1.35, 0.28, [1.1, 1.0, 0.8], [1, 0.95, 0.86], rng, 12, sx + sz + 2, (2, 3), 0.06, 4)
            m.box("WoodDark", (x, 3.0, z), (0.9, 6.9, 0.9))
            for d in (-1, 1):
                if d != sx:
                    m.beam("WoodDark", (x + d * 0.35, 7.6, z), (x + d * 2.3, 9.75, z), 0.4)
    for sz in (-1, 1):
        m.box("WoodDark", (0, 9.8, sz * 5), (24, 0.9, 0.8))
    for i in range(9):
        x = -10.4 + i * 2.6
        m.box("Wood", (x, 10.6, 0), (0.45, 0.8, 16))
    for i in range(17):
        m.box("Trim", (0, 11.32, -7.6 + i * 0.95), (24, 0.24, 0.52))
    # the table and its benches
    for s in (-1, 1):
        m.beam("WoodDark", (s * 2.8, 0.25, -1.9), (s * 2.8, 3.1, 0.7), 0.4)
        m.beam("WoodDark", (s * 2.32, 0.25, 1.9), (s * 2.32, 3.1, -0.7), 0.4)
        m.box("WoodDark", (s * 2.56, 1.45, 0), (0.3, 0.36, 6))
        for k in range(2):
            m.box("Wood", (0, 1.82, s * (2.35 + k * 0.78)), (8.4, 0.3, 0.7))
    for i in range(4):
        m.box("Wood", (0, 3.05, -1.26 + i * 0.84), (8.4, 0.32, 0.76))
    # a barrel for the rubbish
    m.lathe("Iron", (7.6, 0.28, -2), [(0.85, 0), (0.95, 0.12), (0.95, 2.4), (0.85, 2.55)], 16)
    for y in (0.7, 1.9):
        m.lathe("WoodDark", (7.6, 0.28 + y, -2), [(0.93, 0), (1.03, 0.06), (1.03, 0.24), (0.93, 0.3)], 16)
    return m


# --- all of it --------------------------------------------------------------------------------------------------------

DESERT = [
    lambda: saguaro("CactusTall", 17, 1.35, ((20, 7.2, 2.5, 5.6, 0.9), (205, 9.6, 2.3, 3.9, 0.82), (115, 5.6, 2.2, 3.0, 0.76)), 1),
    lambda: saguaro("CactusYoung", 9.5, 1.15, ((-30, 4.4, 1.9, 2.4, 0.66),), 2),
    prickly_pear, barrel,
    lambda: agave("DesertAgave", False), lambda: agave("DesertAgaveTall", True),
    lambda: joshua("DesertJoshua", 5, 15), lambda: joshua("DesertJoshuaB", 9, 12),
    ocotillo, snag,
    lambda: oak("DesertOak", 14, 9.5, 17), lambda: oak("DesertOakB", 23, 7.2, 13),
    lambda: sage("DesertSage", 18), lambda: sage("DesertSageB", 19),
    lambda: grass("DesertGrass", 21, 5, 2.3), lambda: grass("DesertGrassTall", 22, 8, 3.4), poppies,
    lambda: boulders("RockSandA", 61, ((0, 0, 3.4, 2.7, 3.6, 15), (3.6, 1.6, 1.9, 1.6, 2.0, 60), (-2.8, 2.2, 1.4, 1.2, 1.2, 0))),
    lambda: boulders("RockSandB", 62, ((0, 0, 6.4, 4.6, 8.6, -12), (6.4, 2.6, 3.4, 2.9, 4.6, 40), (-5.6, 2.4, 3.0, 2.5, 3.2, 10), (2.6, -5.0, 2.0, 1.7, 1.7, 80))),
    hoodoo, arch, butte, drift, fence, billboard, ramada,
]


def main():
    kit.style.reset_scene()
    models = [make().finish() for make in DESERT]
    shell = joule.casino().finish()
    if "preview" in sys.argv:
        out = sys.argv[sys.argv.index("preview") + 1]
        big = {"MesaArch": (0, 300), "MesaButte": (180, 300), "RockStack": (-70, 300)}
        small = [r for r in models if r.name not in big]
        for i, r in enumerate(small):
            place(r, (i % 6) * 26, 0, (i // 6) * 60, 20)
        for r in models:
            if r.name in big:
                place(r, big[r.name][0], 0, big[r.name][1], 12)
        place(shell, 0, 0, 600)
        for row in range((len(small) + 5) // 6):
            kit.shoot(out, f"d{row}", (65, 20, row * 60 - 54), (65, 6, row * 60), 24, (1800, 700))
        kit.shoot(out, "big", (40, 40, 110), (60, 20, 300), 26, (1800, 800))
        kit.shoot(out, "casino_back", (20, 60, 680), (0, 30, 575), 30, (1400, 700))
        kit.reset(models + [shell])
    kit.bundle(models + [shell], "Desert")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(kit.style.ART_DIR, "desert.blend"))


if __name__ == "__main__":
    main()
