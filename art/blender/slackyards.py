"""The three syndicates' places in Slackwater, no two alike (see Slackwater Plan.md):

    The Rooks        the Rookery: a black and violet keep built like a chess set
    The Copperheads  the Smelter: a brick foundry under copper scales, a snake wound up its chimney
    Saltline Crew    the Upturn: a ship turned over for a roof, on the quay

Each has a building, a length of wall, a gate and something for the yard. Buildings face -Z.

    blender --background --python art/blender/slackyards.py                      (writes SlackYards.fbx)
    blender --background --python art/blender/slackyards.py -- preview <folder> [only rook_keep]
"""

import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from finekit import build, rgb, rounded  # noqa: E402
from kit import move, turn_x, turn_y, turn_z  # noqa: E402
from slackkit import ASH, DEEP, INK, RUST, SOOT, Slack  # noqa: E402

# the Rooks'
JET, VIOLET, IVORY, DUSK = rgb(46, 44, 54), rgb(104, 74, 150), rgb(196, 186, 168), rgb(78, 72, 92)
# the Copperheads'
COPPER, BRIGHT, PATINA, CINDER = rgb(160, 84, 52), rgb(192, 112, 68), rgb(74, 124, 112), rgb(66, 58, 58)
EMBER = rgb(255, 150, 60)
# the Saltliners'
TEAL, DEEPSEA, BLEACH, ROPE, BUOY = rgb(42, 104, 114), rgb(40, 66, 76), rgb(170, 172, 164), rgb(158, 136, 100), rgb(188, 78, 58)


# --- the Rooks ------------------------------------------------------------------------------------------------


def rooky(name, seed, **more):
    return Slack(name, JET, DUSK, seed, rgb(60, 56, 72), rgb(74, 60, 104), Violet=(VIOLET, "Wall"), Ivory=(IVORY, "Wall"), Stone=(rgb(70, 67, 80), "Wall"),
                 Gold=(rgb(206, 168, 92), "Metal"), Glow=(rgb(196, 140, 255), "Headlight"), **more)


def teeth(m, key, a, b, y, high=1.9, wide=1.7, deep=1.3, gap=1.5, cap=None):
    """Battlements along a line."""
    a, b = Vector((a[0], y, a[1])), Vector((b[0], y, b[1]))
    long = (b - a).length
    n = max(1, round((long + gap) / (wide + gap)))
    yaw = -math.degrees(math.atan2(b.z - a.z, b.x - a.x))
    for i in range(n):
        p = a.lerp(b, (i + 0.5) / n)
        with m.at(move(*p) @ turn_y(yaw)):
            m.box(key, (0, 0, 0), (long / n - gap, high, deep))
            if cap:
                m.soft(cap if i % 2 else "Ivory", (0, high, 0), (long / n - gap + 0.3, 0.45, deep + 0.3), 0.1)


def rook_piece(m, key, trim, x, z, y, r, h, seg=28):
    """The chess piece itself, `r` at the waist and `h` tall."""
    m.lathe(key, (x, y, z), [(r * 1.7, 0), (r * 1.7, h * 0.05), (r * 1.55, h * 0.07), (r * 1.6, h * 0.1), (r * 1.3, h * 0.15), (r * 1.05, h * 0.3),
                             (r * 0.94, h * 0.55), (r * 1.0, h * 0.7), (r * 1.3, h * 0.76), (r * 1.3, h * 0.79), (r * 1.18, h * 0.8), (r * 1.4, h * 0.86), (r * 1.4, h * 0.9)], seg)
    for yy, k in ((h * 0.115, 1.5), (h * 0.735, 1.18)):
        m.lathe(trim, (x, y + yy, z), [(r * k * 0.9, -h * 0.012), (r * k, 0), (r * k, h * 0.012), (r * k * 0.9, h * 0.024)], seg, closed=False)
    n = 7
    for i in range(n):
        a0, a1 = math.tau * (i + 0.16) / n, math.tau * (i + 0.84) / n
        plan = [(x + r * k * math.cos(a), z + r * k * math.sin(a)) for k, rng in ((1.4, range(5)), (0.98, range(4, -1, -1))) for a in [a0 + (a1 - a0) * j / 4 for j in rng]]
        m.prism(key, plan, y + h * 0.9, y + h)


def lancet(m, x, y, w, h, lit="WindowsLitA"):
    """A tall window with a pointed head, violet at night."""
    n = 6
    side = [(x - w / 2, y), (x - w / 2, y + h - w)]
    arc = [(x - w / 2 + w / 2 * (i / n), y + h - w + w * math.sin(math.pi / 2 * i / n)) for i in range(1, n + 1)]
    left = side + arc
    full = left + [(2 * x - p, q) for p, q in left[::-1][1:]]
    m.sheet(lit, [(p, q, -0.06) for p, q in full], (0, 0, -1))
    path = [(p, q, -0.2) for p, q in full]
    for a, b in zip(path, path[1:] + path[:1]):
        m.beam("Trim", a, b, 0.5, 0.5)
    m.box("Trim", (x, y, -0.16), (0.24, h - 0.3, 0.3))
    for t in (0.35, 0.62):
        m.box("Trim", (x, y + h * t, -0.16), (w, 0.2, 0.28))
    m.soft("Stone", (x, y - 0.6, -0.4), (w + 1.4, 0.6, 1.0), 0.1)


def rook_keep():
    """The Rookery: 56 by 44, with a chess rook for a tower at each front corner."""
    m = rooky("RookKeep", 201)
    w, d, y1 = 48, 40, 34
    m.box("Body", (0, 0, 0), (w, y1, d))
    m.sweep("Stone", (w, d), [(-0.2, 0), (1.2, 0), (1.2, 1.6), (0.7, 2.4), (0.7, 4.2), (0.3, 4.8), (-0.2, 4.8)])
    m.belt((w, d), 18.6, 0.7, 1.1, "Violet")
    m.sweep("Stone", (w, d), [(-0.2, y1 + 1.0), (1.5, y1 + 1.0), (1.5, y1), (0.8, y1 - 1.2), (-0.2, y1 - 1.8)])
    m.box("Roof", (0, y1, 0), (w - 1, 1.2, d - 1))
    e = 0.7
    for a, b in (((-w / 2 - e, -d / 2 - e), (w / 2 + e, -d / 2 - e)), ((-w / 2 - e, d / 2 + e), (w / 2 + e, d / 2 + e)), ((-w / 2 - e, -d / 2 - e), (-w / 2 - e, d / 2 + e)), ((w / 2 + e, -d / 2 - e), (w / 2 + e, d / 2 + e))):
        teeth(m, "Body", a, b, y1 + 1.0, 2.4, cap="Violet")
    for side, long in (("left", d), ("right", d), ("back", w)):
        with m.side(side, w, d):
            for i, x in enumerate((-long * 0.3, 0, long * 0.3)):
                lancet(m, x, 7, 3.2, 9, ("WindowsLitA", "WindowsLitB", "WindowsLitC")[i])
                lancet(m, x, 22, 2.6, 8, ("WindowsLitC", "WindowsLitA", "WindowsLitB")[i])
            for x in (-long * 0.15, long * 0.15, -long * 0.45, long * 0.45):
                m.hexa("Stone", [(x - 1, 0, -2.6), (x + 1, 0, -2.6), (x + 1, 0, 0), (x - 1, 0, 0), (x - 1, y1 * 0.55, -0.7), (x + 1, y1 * 0.55, -0.7), (x + 1, y1 * 0.55, 0), (x - 1, y1 * 0.55, 0)])
    # quarry-faced blocks here and there
    for side, long in (("front", w), ("left", d), ("right", d), ("back", w)):
        with m.side(side, w, d):
            for _ in range(26):
                x, y = m.rng.uniform(-long / 2 + 2, long / 2 - 2), 5.5 + 1.5 * m.rng.randint(0, 17)
                if abs(abs(x) - long * 0.3) > 3.6 and abs(x) > (6.5 if side == "front" else 3.4) and abs(y - 18.8) > 1.6:
                    m.soft("Stone", (x, y, -0.02), (m.rng.uniform(1.8, 2.8), 1.2, 0.3), 0.1)
    # the front: a checkered gatehouse with doors three times a man's height
    with m.side("front", w, d):
        for s in (-1, 1):
            lancet(m, s * 13.4, 7, 3.4, 9.5, "WindowsLitB")
            lancet(m, s * 13.4, 22, 3.0, 8.5, "WindowsLitA")
        m.box("Body", (0, 0, -2.2), (17, 27, 4.4))
        m.sweep("Stone", (18, 5), [(-0.2, 27.8), (0.8, 27.8), (0.8, 27.2), (0.2, 26.2), (-0.2, 26.2)], 0, -2.2)
        teeth(m, "Body", (-8.6, -4.5), (8.6, -4.5), 27.6, 2.2, cap="Violet")
        z = -4.4
        sq = 1.7
        for i in range(10):  # squares round the arch
            for k in range(8):
                x, y = -7.65 + i * sq, 0.2 + k * sq
                if abs(x) > 5.0 or y > 11.9:
                    m.box("Ivory" if (i + k) % 2 else "Violet", (x, y, z - 0.08), (sq - 0.06, sq - 0.06, 0.3))
        for s in (-1, 1):
            m.box("Gold", (s * 4.77, 0, z - 0.25), (0.55, 7.4, 0.5))
        with m.at(move(0, 0, z)):
            m.arch("Gold", 0, 7.4, 4.5, 4.5, 0.55, 0.5, 18)
            half = [(4.5 * math.cos(math.pi * i / 20), 7.4 + 4.5 * math.sin(math.pi * i / 20)) for i in range(21)]
            m.prism("Door", [(4.5, 0)] + half + [(-4.5, 0)], -0.16, 0.0, "z")
            for i in range(9):
                x = -4 + i
                m.box("Violet", (x, 0.1, -0.2), (0.86, 7.2 + math.sqrt(max(0, 4.4 ** 2 - x ** 2)) - 0.3, 0.12))
            for y in (2.0, 6.2, 9.4):
                half_w = 4.4 if y < 7.4 else math.sqrt(4.4 ** 2 - (y - 7.4) ** 2)
                m.box("Frame", (0, y, -0.32), (half_w * 2, 0.6, 0.16))
                for i in range(-3, 4):
                    if abs(i * 1.2) < half_w - 0.4:
                        m.ball("Gold", (i * 1.2, y + 0.3, -0.42), 0.2, 8)
            m.box("Frame", (0, 0, -0.34), (0.16, 11.6, 0.12))
            for s in (-1, 1):
                m.tube("Gold", [(s * 0.9 + 0.5 * math.cos(math.tau * k / 14), 4.6 + 0.5 * math.sin(math.tau * k / 14), -0.5) for k in range(14)], 0.12, 6, loop=True)
        # the banner over it: a white rook on violet
        m.box("Gold", (0, 25.4, z - 0.5), (8.6, 0.4, 0.4))
        m.prism("Violet", [(-3.7, 25.4), (3.7, 25.4), (3.7, 15.6), (0, 14.2), (-3.7, 15.6)], z - 0.62, z - 0.42, "z")
        rook = [(-2.2, 16.4), (2.2, 16.4), (2.2, 17.1), (1.5, 17.7), (1.2, 21.0), (1.9, 21.7), (1.9, 23.6), (1.05, 23.6), (1.05, 22.7), (0.45, 22.7), (0.45, 23.6), (-0.45, 23.6), (-0.45, 22.7), (-1.05, 22.7), (-1.05, 23.6), (-1.9, 23.6), (-1.9, 21.7), (-1.2, 21.0), (-1.5, 17.7), (-2.2, 17.1)]
        m.prism("Ivory", rook, z - 0.74, z - 0.6, "z")
        for s in (-1, 1):  # lanterns
            with m.at(move(s * 7.2, 9.2, z - 0.3)):
                m.box("Frame", (0, 1.8, -0.6), (0.2, 0.2, 1.4))
                m.lathe("Glow", (0, 0, -1.2), [(0.3, 0), (0.55, 0.2), (0.55, 1.0), (0.3, 1.25)], 8)
                m.lathe("Frame", (0, 1.2, -1.2), [(0.75, 0), (0.7, 0.15), (0.1, 0.75)], 8)
                m.lathe("Frame", (0, -0.2, -1.2), [(0.1, 0), (0.5, 0.15), (0.5, 0.25)], 8)
    # the towers
    for s, key, trim in ((-1, "Body", "Violet"), (1, "Body", "Violet")):
        rook_piece(m, key, trim, s * (w / 2 + 0.5), -d / 2 - 0.5, 0, 5.4, 48, 32)
        x, z = s * (w / 2 + 0.5), -d / 2 - 0.5
        for a in (-90, -90 - s * 60, -90 + s * 60):
            c, q = math.cos(math.radians(a)), math.sin(math.radians(a))
            for y in (12, 25):
                with m.at(move(x + c * 5.55, y, z + q * 5.55) @ turn_y(-a - 90)):
                    lancet(m, 0, 0, 1.7, 6, "WindowsLitC")
        m.cyl("Frame", (x, 43, z), (x, 58, z), 0.2, seg=8)
        m.slab("Violet", [(x + s * 0.2, 57.6, z), (x + s * 6.4, 56.9, z + 0.6), (x + s * 6.0, 53.9, z + 0.2), (x + s * 0.2, 54.4, z)], 0.12)
        m.ball("Gold", (x, 58.2, z), 0.45, 12)
    # a smaller keep on the roof
    m.box("Body", (4, y1, 6), (20, 9, 18))
    m.sweep("Stone", (20, 18), [(-0.2, y1 + 9.6), (0.7, y1 + 9.6), (0.7, y1 + 9), (-0.2, y1 + 8.2)], 4, 6)
    for a, b in (((-6.4, -3.4), (14.4, -3.4)), ((-6.4, 15.4), (14.4, 15.4)), ((-6.4, -3.4), (-6.4, 15.4)), ((14.4, -3.4), (14.4, 15.4))):
        teeth(m, "Body", a, b, y1 + 9.6, 1.8, 1.5, 1.0, cap="Violet")
    with m.at(move(4, y1, -3)):
        for x in (-5, 0, 5):
            lancet(m, x, 2.2, 2.0, 5.4, "WindowsLitA")
    return m


def rook_wall():
    """16 studs of the Rooks' wall."""
    m = rooky("RookWall", 203)
    m.box("Body", (0, 0, 0), (16, 9.6, 1.8))
    m.box("Stone", (0, 0, 0), (16, 1.6, 2.6))
    m.box("Stone", (0, 8.8, 0), (16, 0.8, 2.4))
    for s in (-1, 1):
        for i in range(8):
            for k in range(2):
                m.box("Ivory" if (i + k + (s > 0)) % 2 else "Violet", (-7 + i * 2, 6.7 + k, s * 0.93), (1.94, 0.94, 0.14))
        for _ in range(6):
            m.soft("Stone", (m.rng.uniform(-6.6, 6.6), 1.9 + 1.4 * m.rng.randint(0, 2), s * 0.88), (2.4, 1.15, 0.24), 0.1)
    teeth(m, "Body", (-8, 0), (8, 0), 9.6, 1.9, cap="Violet", deep=1.5)
    m.box("Body", (-8, 0, 0), (2.2, 10.6, 2.8))
    m.soft("Ivory", (-8, 10.6, 0), (2.8, 0.5, 3.4), 0.12)
    return m


def rook_gate():
    """A way in 20 wide between a white rook and a black one, its grille drawn up."""
    m = rooky("RookGate", 205)
    rook_piece(m, "Ivory", "Gold", -13.4, 0, 0, 2.5, 21, 28)
    rook_piece(m, "Body", "Violet", 13.4, 0, 0, 2.5, 21, 28)
    m.box("Body", (0, 15, 0), (22.4, 3.6, 1.8))
    teeth(m, "Body", (-11, 0), (11, 0), 18.6, 1.7, cap="Violet")
    for s in (-1, 1):
        for i in range(11):
            m.box("Ivory" if (i + (s > 0)) % 2 else "Violet", (-10 + i * 2, 16, s * 0.93), (1.94, 1.7, 0.14))
    for i in range(12):
        x = -9.9 + i * 1.8
        m.beam("Frame", (x, 15, 0), (x, 12.4, 0), 0.3)
        m.lathe("Frame", (x, 11.7, 0), [(0.02, 0), (0.28, 0.7)], 6)
    m.box("Frame", (0, 13.4, 0), (21, 0.3, 0.4))
    return m


def rook_court():
    """The board in the yard, 40 square, and a game somebody's in the middle of."""
    m = rooky("RookCourt", 207)
    m.box("Stone", (0, 0, 0), (42, 0.35, 42))
    for i in range(8):
        for k in range(8):
            m.box("Ivory" if (i + k) % 2 else "Violet", (-17.5 + i * 5, 0.35, -17.5 + k * 5), (4.94, 0.12, 4.94))

    def sq(i, k):
        return -17.5 + i * 5, -17.5 + k * 5

    def pawn(key, i, k):
        x, z = sq(i, k)
        m.lathe(key, (x, 0.45, z), [(1.5, 0), (1.5, 0.4), (1.25, 0.6), (1.3, 0.9), (0.7, 1.6), (0.5, 3.2), (0.95, 3.5), (0.95, 3.7), (0.5, 3.8)], 20)
        m.ball(key, (x, 5.0, z), 0.98, 18)

    def bishop(key, i, k):
        x, z = sq(i, k)
        m.lathe(key, (x, 0.45, z), [(1.7, 0), (1.7, 0.45), (1.4, 0.7), (1.45, 1.0), (0.8, 2.0), (0.55, 5.0), (1.15, 5.3), (1.15, 5.55), (0.6, 5.7), (1.05, 6.6), (0.95, 7.6), (0.3, 8.8), (0.02, 9.0)], 22)
        m.ball("Gold", (x, 9.6, z), 0.36, 10)

    def king(key, i, k, down=False):
        x, z = sq(i, k)
        with m.at(move(x, 0.45, z) @ (move(0, 1.8, 3.5) @ turn_x(90) @ move(0, -4.5, 0) if down else move(0, 0, 0))):
            m.lathe(key, (0, 0, 0), [(1.9, 0), (1.9, 0.5), (1.6, 0.8), (1.65, 1.1), (0.95, 2.2), (0.65, 6.0), (1.35, 6.4), (1.35, 6.7), (0.75, 6.9), (1.3, 9.0), (1.1, 9.3), (0.3, 9.6)], 22)
            m.box("Gold", (0, 9.5, 0), (0.4, 1.8, 0.4))
            m.box("Gold", (0, 10.2, 0), (1.4, 0.4, 0.4))

    for i, k in ((1, 1), (3, 2), (6, 1)):
        pawn("Ivory", i, k)
    for i, k in ((0, 5), (4, 4), (7, 6)):
        pawn("Body", i, k)
    bishop("Ivory", 5, 0)
    bishop("Body", 2, 6)
    rook_piece(m, "Body", "Violet", *sq(6, 4), 0.45, 1.25, 7.4, 22)
    king("Body", 5, 7)
    king("Ivory", 1, 3, True)
    return m


# --- the Copperheads --------------------------------------------------------------------------------------------


def coppery(name, seed, **more):
    return Slack(name, CINDER, COPPER, seed, COPPER, rgb(92, 66, 52), Copper=(COPPER, "Metal"), Bright=(BRIGHT, "Metal"), Patina=(PATINA, "Metal"),
                 Brick=(rgb(92, 72, 66), "Wall"), Ember=(EMBER, "Headlight"), Rust=(RUST, "Wall"), Fang=(rgb(238, 230, 210), "Trim"), **more)


def snake(m, path, radius, band=3, keys=("Copper", "Rust"), seg=14):
    """A body along a smooth path; `radius(t)` from tail 0 to neck 1. Its back's in bands, like the
    snake's own."""
    p = [Vector(q) for q in path]
    n = len(p)
    rings, side = [], None
    for i in range(n):
        d = (p[min(i + 1, n - 1)] - p[max(i - 1, 0)]).normalized()
        if side is None:
            side = d.cross(Vector((0, 1, 0)))
            side = side.normalized() if side.length > 1e-3 else Vector((1, 0, 0))
        else:
            side = (side - d * side.dot(d)).normalized()
        up = side.cross(d)
        r = radius(i / (n - 1))
        rings.append([tuple(p[i] + (side * math.cos(math.tau * k / seg) + up * math.sin(math.tau * k / seg)) * r) for k in range(seg)])
    i = 0
    j = 0
    while i < n - 1:
        e = min(n - 1, i + (band if j % 2 else band + 2))
        m.loft(keys[j % 2], rings[i:e + 1], caps=False)
        i, j = e, j + 1
    m.sheet(keys[0], rings[0], p[0] - p[1])
    return p[-1], (p[-1] - p[-2]).normalized()


def head(m, at, yaw, size=1.0, pitch=0.0, open_=0.0):
    """A copperhead's head looking along -Z before it's turned: broad jaws, a heat pit, lit eyes."""
    with m.at(move(*at) @ turn_y(yaw) @ turn_x(pitch)):
        k = size
        def ring(z, w, up, low):
            pts = []
            for i in range(16):
                a = math.tau * i / 16
                c, s = math.cos(a), math.sin(a)
                pts.append((k * w * c * (1 - 0.18 * abs(s)), k * (up * s if s > 0 else low * s), k * z))
            return pts
        m.loft("Copper", [ring(1.6, 0.95, 0.9, 0.7), ring(0.4, 1.5, 1.05, 0.55), ring(-0.9, 1.85, 1.0, 0.35), ring(-2.2, 1.45, 0.85, 0.28), ring(-3.4, 0.95, 0.6, 0.2), ring(-4.1, 0.5, 0.35, 0.12)])
        with m.at(move(0, -0.42 * k, 0.6 * k) @ turn_x(-open_)):
            m.loft("Rust", [ring(0.4, 1.3, 0.1, 0.6), ring(-1.2, 1.6, 0.08, 0.55), ring(-2.8, 1.15, 0.06, 0.4), ring(-4.2, 0.45, 0.05, 0.2)])
        for s in (-1, 1):
            m.ball("Ember", (s * 1.28 * k, 0.5 * k, -1.7 * k), 0.36 * k, 12)
            m.slab("Bright", [(s * 0.75 * k, 1.0 * k, -0.6 * k), (s * 1.7 * k, 0.72 * k, -0.8 * k), (s * 1.42 * k, 0.72 * k, -2.5 * k), (s * 0.6 * k, 0.85 * k, -2.6 * k)], 0.2 * k)
            m.cyl("Rust", (s * 0.8 * k, 0.25 * k, -3.3 * k), (s * 0.95 * k, 0.25 * k, -3.4 * k), 0.14 * k, seg=8)
            if open_ > 8:
                m.cyl("Fang", (s * 0.62 * k, -0.05 * k, -3.1 * k), (s * 0.6 * k, -1.5 * k, -2.8 * k), 0.17 * k, 0.02, 8)
        for s in (-1, 1):
            m.tube("Rust", [(0, -0.4 * k, -3.4 * k), (0, -0.55 * k, -5.0 * k), (s * 0.35 * k, -0.4 * k, -6.0 * k)], 0.09 * k, 6)
        for z, w in ((-0.2, 0.5), (-1.3, 0.62)):  # the mark on its brow
            m.slab("Rust", [(-w * k, 1.03 * k, z * k), (0, 1.14 * k, (z - 0.7) * k), (w * k, 1.03 * k, z * k), (0, 1.14 * k, (z + 0.45) * k)], 0.1 * k)


def scales(m, w, y0, rows, z=0.0, size=2.0, keys=("Copper", "Bright", "Copper", "Patina")):
    """Overlapping round-ended plates on a wall facing -Z, from y0 up."""
    n = round(w / size)
    step = w / n
    for r in range(rows):
        y = y0 + r * size * 0.62
        off = step / 2 if r % 2 else 0
        for i in range(n + (0 if r % 2 == 0 else -1)):
            x = -w / 2 + (i + 0.5) * step + off
            q = step * 0.49
            plan = [(x - q, y + size), (x - q, y + size * 0.36)] + [(x - q * math.cos(math.pi * k / 6), y + size * 0.36 - size * 0.36 * math.sin(math.pi * k / 6)) for k in range(1, 6)] + [(x + q, y + size * 0.36), (x + q, y + size)]
            key = keys[(i * 5 + r * 3 + m.rng.randint(0, 1)) % len(keys)]
            m.add(key, [(u, v, z - 0.34 + 0.24 * (v - y) / size) for u, v in plan] + [(u, v, z - 0.16 + 0.16 * (v - y) / size) for u, v in plan],
                  [tuple(range(9)), tuple(range(9, 18))] + [(a, (a + 1) % 9, 9 + (a + 1) % 9, 9 + a) for a in range(9)])


def copper_works():
    """The Smelter: 64 by 40, a barrel of copper scales for a roof, and the snake up its chimney."""
    m = coppery("CopperWorks", 221)
    w, d, y1 = 58, 40, 20
    m.box("Body", (0, 0, 0), (w - 0.4, y1, d - 0.4))
    m.sweep("Plinth", (w, d), [(-0.3, 0), (0.9, 0), (0.9, 1.8), (0.4, 2.4), (-0.3, 2.4)])
    m.sweep("Brick", (w, d), [(-0.3, y1 + 0.6), (1.0, y1 + 0.6), (1.0, y1), (0.5, y1 - 0.9), (0.5, y1 - 1.6), (-0.3, y1 - 1.6)])
    # the walls: brick piers, and tall round-headed windows with the furnace behind them
    for side, long, n in (("front", w, 5), ("back", w, 5), ("left", d, 3), ("right", d, 3)):
        with m.side(side, w, d):
            step = long / n
            for i in range(n + 1):
                x = -long / 2 + i * step
                m.box("Brick", (max(-long / 2 + 1.1, min(long / 2 - 1.1, x)), 2.2, -0.45), (2.2, y1 - 3.6, 1.3))
            for i in range(n):
                x = -long / 2 + (i + 0.5) * step
                if side == "front" and i == 2:
                    continue
                ww, base, straight = step * 0.5, 5.2, 7.0
                r = ww / 2
                curve = [(x - r * math.cos(math.pi * k / 12), base + straight + r * math.sin(math.pi * k / 12)) for k in range(13)]
                key = ("WindowsLitA", "WindowsLitB", "WindowsLitC")[i % 3]
                m.sheet(key, [(u, v, 0.1) for u, v in [(x - r, base)] + curve + [(x + r, base)]], (0, 0, -1))
                m.arch("Brick", x, base + straight, r, r, 0.9, 0.5, 12)
                for s in (-1, 1):
                    m.box("Brick", (x + s * (r + 0.45), base, -0.1), (0.9, straight, 0.7))
                m.soft("Copper", (x, base - 0.7, -0.4), (ww + 2.4, 0.7, 1.3), 0.12)
                for u in (-0.33, 0, 0.33):
                    top = straight + math.sqrt(max(0.0, r * r - (u * ww) ** 2))
                    m.box("Frame", (x + u * ww, base, -0.06), (0.22, top, 0.3))
                for v in (0.3, 0.62, 0.95):
                    m.box("Frame", (x, base + straight * v, -0.06), (ww, 0.22, 0.3))
    # the front doors: a furnace mouth
    with m.side("front", w, d):
        m.box("Brick", (0, 0, -1.6), (15, 17.6, 3.4))
        z = -3.4
        r = 5.0
        with m.at(move(0, 0, z)):
            m.arch("Copper", 0, 6.6, r, r, 1.2, 0.7, 18)
            for s in (-1, 1):
                m.box("Copper", (s * (r + 0.6), 0, -0.32), (1.2, 6.6, 0.7))
            arc = [(r * math.cos(math.pi * i / 20), 6.6 + r * math.sin(math.pi * i / 20)) for i in range(21)]
            m.prism("Door", [(r, 0)] + arc + [(-r, 0)], -0.12, 0, "z")
            for s in (-1, 1):  # iron leaves with a slot of fire in each
                m.box("Frame", (s * 2.45, 0.1, -0.24), (4.7, 6.6, 0.24))
                for i in range(4):
                    m.box("Ember", (s * 2.45, 1.4 + i * 1.3, -0.38), (3.2, 0.5, 0.06))
                    m.box("Frame", (s * 2.45, 1.95 + i * 1.3, -0.42), (3.7, 0.24, 0.24))
                m.cyl("Copper", (s * 0.5, 3.0, -0.6), (s * 0.5, 5.2, -0.6), 0.16, seg=8)
            for i in range(9):
                a = math.pi * (i + 0.5) / 9
                m.beam("Frame", (0.9 * math.cos(a), 6.8 + 0.9 * math.sin(a), -0.24), (4.9 * math.cos(a), 6.7 + 4.8 * math.sin(a), -0.24), 0.28)
            m.sheet("Ember", [(0.86 * math.cos(math.pi * i / 12), 6.75 + 0.86 * math.sin(math.pi * i / 12), -0.3) for i in range(13)], (0, 0, -1))
            for i in range(15):
                a = math.pi * i / 14
                m.ball("Bright", (5.6 * math.cos(a), 6.6 + 5.6 * math.sin(a), -0.75), 0.24, 8)
        m.box("Copper", (0, 17.6, -1.7), (16.2, 0.8, 4.4))
    # the roof: a barrel of scales, green where it's oldest
    R, rows, cols = 13.0, 15, 30
    half = d / 2 + 0.9

    def barrel(a):  # an angle from the front eave (0) to the back one (pi)
        return y1 + 0.6 + R * math.sin(a), -half * math.cos(a)

    for i in range(rows * 2):
        a0, a1 = math.pi * i / (rows * 2), math.pi * (i + 1) / (rows * 2)
        out = 0.32
        for k in range(cols):
            x0, x1 = -w / 2 - 0.9 + k * (w + 1.8) / cols, -w / 2 - 0.9 + (k + 1) * (w + 1.8) / cols
            front = i < rows
            lo, hi = (a0, a1) if front else (a1, a0)
            ya, za = barrel(lo)
            yb, zb = barrel(hi)
            na, nb = (math.sin(lo), -math.cos(lo)), (math.sin(hi), -math.cos(hi))
            old = abs(k - 22) + abs(i - 9) * 1.1 + m.rng.uniform(0, 5) < 9 or m.rng.random() < 0.05
            key = "Patina" if old else ("Bright" if m.rng.random() < 0.16 else "Copper")
            g = 0.05
            mid = (x0 + x1) / 2
            m.add(key, [(x0 + g, ya + na[0] * out, za + na[1] * out), (mid, ya - (0.42 if front else 0.42) * abs(math.cos(lo)) + na[0] * (out + 0.1), za + na[1] * (out + 0.1) + (-0.42 if front else 0.42) * math.sin(lo)), (x1 - g, ya + na[0] * out, za + na[1] * out),
                        (x1 - g, yb + nb[0] * 0.06, zb + nb[1] * 0.06), (x0 + g, yb + nb[0] * 0.06, zb + nb[1] * 0.06), (mid, ya, za)],
                  [(0, 1, 2, 3, 4), (0, 1, 5), (1, 2, 5)], closed=True)
    n = 24
    for s in (-1, 1):
        curve = [(barrel(math.pi * i / n)[1], barrel(math.pi * i / n)[0]) for i in range(n + 1)]
        m.prism("Body", curve, s * (w / 2 - 1.0) - 0.4, s * (w / 2 - 1.0) + 0.4, "x")
        for (z0, ya), (z1, yb) in zip(curve, curve[1:]):
            m.beam("Copper", (s * (w / 2 + 0.9), ya, z0), (s * (w / 2 + 0.9), yb, z1), 0.9, 0.8)
        with m.at(move(s * (w / 2 - 0.5), y1 + 6, 0) @ turn_y(-90 * s)):  # a fan in each end
            m.lathe_disc("Copper", 3.4, 0.5)
            with m.at(move(0, 0, -0.52)):
                m.lathe_disc("Door", 2.8, 0.05)
                for k in range(5):
                    with m.at(turn_z(72 * k)):
                        m.slab("Steel", [(-0.25, 0.3, -0.12), (0.25, 0.3, -0.3), (0.7, 2.6, -0.42), (-0.6, 2.6, -0.12)], 0.1)
                m.ball("Bright", (0, 0, -0.25), 0.5, 10)
    # the chimney, and the snake up it
    cx, cz, top = 20, 6, 74
    m.lathe("Brick", (cx, 0, cz), [(5.2, 0), (5.2, 26), (4.6, 27), (3.7, 60), (4.4, 62), (4.6, 65), (4.2, 65.5), (4.2, 68), (3.4, 68), (3.4, 60)], 24)
    for y, r in ((34, 4.45), (46, 4.15)):
        m.lathe("Copper", (cx, y, cz), [(r - 0.2, 0), (r + 0.25, 0.1), (r + 0.25, 1.0), (r - 0.2, 1.1)], 24, closed=False)
    m.lathe("Ember", (cx, 66.6, cz), [(3.38, 0), (0.01, 0.1)], 24, closed=False)
    turns, N = 3.6, 150
    path = []
    for i in range(N):
        t = i / (N - 1)
        y = 32.5 + 28 * t
        stack = 4.7 - 1.0 * (y - 27) / 33
        rad = stack + 1.55 - 0.5 * (1 - t)
        a = math.radians(-90) + math.tau * turns * (t - 1) - 0.4
        path.append((cx + rad * math.cos(a), y, cz + rad * math.sin(a)))
    # then out over the doors
    e = Vector(path[-1])
    back = (e - Vector(path[-2])).normalized()
    for i in range(1, 27):
        t = i / 26
        p1 = e + back * 7
        p2 = Vector((9, 66, cz - 17))
        p3 = Vector((4.5, 55.5, cz - 25))
        p = e * (1 - t) ** 3 + p1 * 3 * (1 - t) ** 2 * t + p2 * 3 * (1 - t) * t ** 2 + p3 * t ** 3
        path.append(tuple(p))
    at, way = snake(m, path, lambda t: 0.15 + 1.5 * min(1, t * 2.2) - (0.35 * max(0, (t - 0.85) / 0.15)), 4)
    head(m, tuple(at + way * 1.2), math.degrees(math.atan2(-way.x, -way.z)), 1.75, -18, 24)
    # pipes along the roof and down the side
    for z in (-8, -4):
        m.tube("Copper", [(-w / 2 - 2.4, 3, z), (-w / 2 - 2.4, 26 + z * 0.3, z), (-w / 2 - 1.6, 28 + z * 0.3, z), (-w / 2 + 3, 28 + z * 0.3, z)], 0.75, 12)
        for y in (6, 13, 20):
            m.lathe("Bright", (-w / 2 - 2.4, y, z), [(0.7, 0), (1.05, 0.05), (1.05, 0.55), (0.7, 0.6)], 12, closed=False)
    m.lathe("Copper", (-w / 2 - 5, 0, 8), [(3.4, 0), (3.4, 0.6), (3.0, 0.8), (3.0, 11), (2.4, 12.6), (0.9, 13.4), (0.9, 14.6), (1.1, 14.6), (1.1, 15.2), (0.02, 15.2)], 24)
    for y in (3, 7, 10.4):
        m.lathe("Rust", (-w / 2 - 5, y, 8), [(2.95, 0), (3.2, 0.05), (3.2, 0.4), (2.95, 0.45)], 24, closed=False)
    m.tube("Copper", [(-w / 2 - 5, 15, 8), (-w / 2 - 5, 17.5, 8), (-w / 2 - 3.5, 18.6, 8), (-w / 2 + 0.6, 18.6, 8)], 0.7, 12)
    return m


def copper_wall():
    """16 studs of the Copperheads' wall: brick below, scales above, a pipe along the top."""
    m = coppery("CopperWall", 223)
    m.box("Body", (0, 0, 0), (16, 9.6, 1.2))
    m.box("Brick", (0, 0, 0), (16, 3.4, 1.9))
    m.box("Copper", (0, 3.4, 0), (16, 0.35, 2.2))
    for yaw in (0, 180):
        with m.at(turn_y(yaw)):
            scales(m, 16, 4.1, 4, -0.6, 2.0)
    m.cyl("Copper", (-8, 10.0, 0), (8, 10.0, 0), 0.72, seg=14)
    for x in (-4, 4):
        m.round("Bright", (x, 10.0, 0), [(-0.35, 0.6), (-0.3, 0.98), (0.3, 0.98), (0.35, 0.6)], "x", 14)
    m.box("Brick", (-8, 0, 0), (2.4, 11.2, 2.6))
    m.soft("Copper", (-8, 11.2, 0), (3.0, 0.6, 3.2), 0.14)
    return m


def copper_gate():
    """A way in 20 wide, a snake reared up on either side of it."""
    m = coppery("CopperGate", 225)
    for s in (-1, 1):
        x = s * 13.6
        m.soft("Brick", (x, 0, 0), (6.4, 5.0, 6.4), 0.16)
        m.soft("Copper", (x, 5.0, 0), (7.2, 0.8, 7.2), 0.2)
        path = []
        for i in range(60):  # coiled, then up
            t = i / 59
            a = s * math.tau * 2.1 * t + (0 if s > 0 else math.pi)
            r = 2.5 - 0.9 * t
            path.append((x + r * math.cos(a), 5.75 + 0.2 + 0.85 * min(1, t * 60 / 84 * 3) + 3.7 * t ** 1.3, r * math.sin(a)))
        e = Vector(path[-1])
        back = (e - Vector(path[-2])).normalized()
        for i in range(1, 25):
            t = i / 24
            p1, p2, p3 = e + back * 3.5 + Vector((0, 1.5, 0)), Vector((x, 16, 2.6)), Vector((x - s * 0.5, 19.4, -1.6))
            path.append(tuple(e * (1 - t) ** 3 + p1 * 3 * (1 - t) ** 2 * t + p2 * 3 * (1 - t) * t ** 2 + p3 * t ** 3))
        at, _ = snake(m, path, lambda t: 0.2 + 0.85 * min(1, t * 3) - 0.2 * max(0, (t - 0.8) / 0.2), 3)
        head(m, tuple(at + Vector((0, 0.25, -0.7))), s * 14, 1.05, -8, 20)
    return m


def copper_yard():
    """What's in the works' yard: a ladle on its frame, stacked ingots, coils of tube."""
    m = coppery("CopperYard", 227)
    for s in (-1, 1):
        for z in (-1, 1):
            m.beam("Frame", (s * 7, 0, z * 3.4), (s * 6.2, 13, z * 0.5), 0.8)
        m.beam("Frame", (s * 6.7, 5, -2.2), (s * 6.7, 5, 2.2), 0.5)
    m.beam("Rust", (-7.4, 13.2, 0), (7.4, 13.2, 0), 1.0, 1.3)
    m.box("Frame", (0, 11.6, 0), (2.0, 1.4, 2.0))
    m.cyl("Frame", (0, 9.4, 0), (0, 11.8, 0), 0.18, seg=8)
    m.tube("Frame", [(-2.7, 6.2, 0), (-2.6, 9.0, 0), (0, 9.6, 0), (2.6, 9.0, 0), (2.7, 6.2, 0)], 0.24, 8)
    m.lathe("Rust", (0, 3.2, 0), [(1.7, 0), (2.4, 3.8), (2.6, 3.9), (2.6, 4.3), (2.2, 4.3), (2.1, 3.7)], 24)
    m.lathe("Ember", (0, 6.9, 0), [(2.15, 0), (0.01, 0.12)], 24, closed=False)
    for x, z, rows in ((13, -3, 4), (14, 4, 3)):
        for r in range(rows):
            for i in range(rows - r + 1):
                with m.at(move(x, r * 1.0, z)):
                    if r % 2:
                        m.box("Bright" if (i + r) % 3 else "Copper", (0, 0, -2 + i * 1.5 + r * 0.6), (4.2, 0.95, 1.3), taper=0.82)
                    else:
                        m.box("Copper" if (i + r) % 3 else "Bright", (0, 0, -2 + i * 1.5 + r * 0.6), (4.2, 0.95, 1.3), taper=0.82)
    for x, z in ((-13, -3), (-14, 4.4)):
        for k in range(5):
            m.tube("Copper" if k % 2 else "Bright", [(x + 2.4 * math.cos(math.tau * i / 28), 0.35 + k * 0.66, z + 2.4 * math.sin(math.tau * i / 28)) for i in range(28)], 0.33, 8, loop=True)
    return m


# --- the Saltline Crew ------------------------------------------------------------------------------------------------


def salty(name, seed, **more):
    return Slack(name, DEEPSEA, BLEACH, seed, TEAL, rgb(56, 92, 104), Teal=(TEAL, "Paint"), Bleach=(BLEACH, "Wall"), Rope=(ROPE, "Wall"), Buoy=(BUOY, "Paint"),
                 Brass=(rgb(206, 164, 86), "Metal"), Beacon=(rgb(150, 255, 236), "Headlight"), Net=(rgb(120, 130, 112), "Wall"), Keel=(rgb(170, 74, 60), "Paint"), **more)


def porthole(m, x, y, r, lit="WindowsLitA"):
    m.cyl("Frame", (x, y, 0), (x, y, -0.12), r * 0.98, seg=20)
    m.sheet(lit, [(x + r * 0.9 * math.cos(math.tau * i / 20), y + r * 0.9 * math.sin(math.tau * i / 20), -0.14) for i in range(20)], (0, 0, -1))
    m.tube("Brass", [(x + r * math.cos(math.tau * i / 20), y + r * math.sin(math.tau * i / 20), -0.22) for i in range(20)], 0.24, 8, loop=True)
    for i in range(6):
        a = math.tau * (i + 0.5) / 6
        m.ball("Brass", (x + r * math.cos(a), y + r * math.sin(a), -0.44), 0.15, 8)


def anchor(m, key, x, y, z, k=1.0):
    m.cyl(key, (x, y + 0.6 * k, z), (x, y + 6.4 * k, z), 0.38 * k, 0.3 * k, 10)
    m.cyl(key, (x - 2.0 * k, y + 5.4 * k, z), (x + 2.0 * k, y + 5.4 * k, z), 0.26 * k, seg=10)
    pts = [(-3.1, 2.6), (-2.7, 1.5), (-1.6, 0.6), (0, 0.3), (1.6, 0.6), (2.7, 1.5), (3.1, 2.6)]
    m.tube(key, [(x + u * k, y + v * k, z) for u, v in pts], 0.38 * k, 10)
    for s in (-1, 1):
        m.slab(key, [(x + s * 3.1 * k, y + 3.6 * k, z - 0.1), (x + s * 2.2 * k, y + 2.4 * k, z - 0.1), (x + s * 3.1 * k, y + 1.9 * k, z - 0.1), (x + s * 3.8 * k, y + 2.4 * k, z - 0.1)], 0.42 * k)
    m.tube(key, [(x + 0.8 * k * math.cos(math.tau * i / 16), y + 7.1 * k + 0.8 * k * math.sin(math.tau * i / 16), z) for i in range(16)], 0.22 * k, 8, loop=True)


def buoy(m, x, y, z, k=1.0, key="Buoy"):
    m.lathe(key, (x, y, z), [(0.1, 0), (0.7 * k, 0.35 * k), (0.8 * k, 0.9 * k)], 14)
    m.lathe("Bleach", (x, y + 0.9 * k, z), [(0.8 * k, 0), (0.8 * k, 0.6 * k)], 14)
    m.lathe(key, (x, y + 1.5 * k, z), [(0.8 * k, 0), (0.7 * k, 0.5 * k), (0.2 * k, 0.9 * k), (0.16 * k, 1.4 * k)], 14)


def salt_hall():
    """The Upturn: walls of tarred plank 34 wide and 64 long under a ship's hull, keel to the sky."""
    m = salty("SaltHall", 241)
    w, d, y1 = 34, 60, 13
    m.box("Body", (0, 0, 0), (w - 0.6, y1, d - 0.6))
    for side, long in (("front", w), ("back", w), ("left", d), ("right", d)):
        with m.side(side, w, d):
            holes = [(-4.4, 4.4, 0, 10.6)] if side == "front" else []
            m.clad(long, 0.8, y1, holes, "Body", 1.35)
            n = 2 if side in ("front", "back") else 5
            for i in range(n):
                x = -long / 2 + (i + 0.5) * long / n if n > 2 else (-11.2 + 22.4 * i)
                porthole(m, x, 7.0, 1.9, ("WindowsLitA", "WindowsLitB", "WindowsLitC")[i % 3])
            m.box("Plinth", (0, 0, -0.2), (long + 1.2, 0.9, 1.0))
            for i in range(n + 1):  # timbers
                x = -long / 2 + 0.4 + i * (long - 0.8) / n
                if side == "front" and i == 1:
                    continue
                m.box("Wood", (x, 0, -0.5), (1.0, y1 + 1, 0.8))
    # the hull: strakes from the rail (down here) to the keel (up there), bow over the doors
    L0, L1, H = -d / 2 - 12, d / 2 + 5, 21
    st, sk = 26, 11

    def half(t):  # how wide, bow 0 to stern 1
        return (w / 2 + 2.4) * (min(1.0, math.sin(min(1, t / 0.55) * math.pi / 2) ** 0.62) if t < 0.55 else 1 - 0.3 * ((t - 0.55) / 0.45) ** 2.2)

    def rail(t):  # the rail rises (so hangs lower here) toward the ends
        return y1 + 0.5 - 1.6 * (abs(t - 0.52) / 0.5) ** 2.4

    def keel(t):
        return y1 + H - 4.2 * max(0, (0.22 - t) / 0.22) ** 1.7 - 2.0 * max(0, (t - 0.8) / 0.2) ** 2

    def skin(t, v, out=0.0):  # v: 0 at the rail, 1 at the keel
        a = math.pi / 2 * v
        ww, lo, hi = half(t), rail(t), keel(t)
        x = ww * math.cos(a) ** 0.72
        y = lo + (hi - lo) * math.sin(a) ** 1.12
        z = L0 + (L1 - L0) * t + (5.0 * (1 - v) * max(0, 0.25 - t) / 0.25 * -0.0)
        nx, ny = math.cos(a), math.sin(a)
        return x + nx * out, y + ny * out, z

    for s in (-1, 1):
        for k in range(sk):
            v0, v1 = k / sk, (k + 1) / sk
            key = "Bleach" if k == 1 else ("Keel" if k >= 8 else "Teal")
            for i in range(st):
                t0, t1 = i / st, (i + 1) / st
                p = [skin(t0, v0, 0.42), skin(t1, v0, 0.42), skin(t1, v1, 0.08), skin(t0, v1, 0.08), skin(t0, v0, -0.1), skin(t1, v0, -0.1), skin(t1, v1, -0.2), skin(t0, v1, -0.2)]
                p = [(s * x, y, z) for x, y, z in p]
                if half(t0) < 0.05:
                    p[0] = (s * 0.02, p[0][1], p[0][2])
                m.add(key, p, [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)])
        rails = [skin(i / st, 0, 0.35) for i in range(st + 1)]
        for a, b in zip(rails, rails[1:]):
            m.beam("Wood", (s * a[0], a[1] - 0.2, a[2]), (s * b[0], b[1] - 0.2, b[2]), 0.8, 0.9)
    ks = [skin(i / st, 1, 0.3) for i in range(st + 1)]
    for a, b in zip(ks, ks[1:]):
        m.beam("Wood", (0, a[1], a[2]), (0, b[1], b[2]), 0.9, 1.7)
    # the stem, down from the keel to the rail at the bow
    stem = [(0, keel(0) - (keel(0) - rail(0)) * i / 8, L0 - 0.4 - 2.6 * math.sin(math.pi / 2 * i / 8)) for i in range(9)]
    for a, b in zip(stem, stem[1:]):
        m.beam("Wood", a, b, 1.0, 1.6)
    # the transom and what's under the overhang
    tr = [skin(1, k / sk, 0.05) for k in range(sk + 1)]
    plan = [(x, y) for x, y, _ in tr] + [(-x, y) for x, y, _ in tr[::-1][1:]]
    m.prism("Teal", plan, L1 - 0.4, L1 + 0.2, "z")
    with m.at(move(0, 0, L1 + 0.2) @ turn_y(180)):
        for x in (-7, 7):
            porthole(m, x, y1 + 6.5, 2.0, "WindowsLitB")
        porthole(m, 0, y1 + 13, 2.0, "WindowsLitC")
        m.soft("Brass", (0, y1 + 1.6, -0.3), (17, 2.2, 0.4), 0.14)
    m.box("Wood", (0, y1 - 0.1, 1), (w + 2, 0.7, d + 4))
    # the rudder, and a screw, still on
    m.prism("Wood", [(L1 + 0.4, y1 + 4), (L1 + 3.6, y1 + 5), (L1 + 4.2, y1 + 11), (L1 + 2.6, y1 + 18), (L1 + 0.4, y1 + 18.6)], -0.35, 0.35, "x")
    # the doors, and the figurehead over them
    with m.side("front", w, d):
        for s in (-1, 1):
            m.box("Wood", (s * 4.8, 0, -0.5), (1.0, 11.2, 1.1))
            m.box("Teal", (s * 2.15, 0.1, -0.1), (4.2, 10.2, 0.3))
            for i in range(4):
                m.box("Bleach", (s * 2.15 + (-1.5 + i), 0.2, -0.28), (0.12, 10, 0.1))
            for y in (2.0, 7.6):
                m.box("Frame", (s * 2.15, y, -0.32), (4.0, 0.6, 0.16))
            m.beam("Frame", (s * 0.5, 2.4, -0.3), (s * 3.9, 7.8, -0.3), 0.5, 0.14)
            m.tube("Rope", [(s * 0.6 + 0.45 * math.cos(math.tau * k / 12), 5.0 + 0.55 * math.sin(math.tau * k / 12), -0.55) for k in range(12)], 0.13, 6, loop=True)
        m.box("Wood", (0, 10.6, -0.5), (10.6, 1.0, 1.1))
        for s in (-1, 1):  # storm lamps
            m.box("Frame", (s * 7.4, 10.0, -1.2), (0.24, 0.24, 1.8))
            m.lathe("Lamp", (s * 7.4, 8.2, -1.9), [(0.4, 0), (0.5, 0.2), (0.5, 0.95), (0.35, 1.15)], 10)
            m.lathe("Brass", (s * 7.4, 9.3, -1.9), [(0.62, 0), (0.55, 0.2), (0.12, 0.6)], 10)
            m.lathe("Brass", (s * 7.4, 7.95, -1.9), [(0.3, 0), (0.6, 0.12), (0.6, 0.3)], 10)
    z = L0 - 2.6
    # a gull with its wings half open, under the bow
    y = rail(0) - 1.6
    m.loft("Bleach", [[(r * math.cos(math.tau * i / 14), y + yy + r * 0.9 * math.sin(math.tau * i / 14), z + zz) for i in range(14)] for r, yy, zz in ((0.2, -0.9, 3.4), (1.0, -0.5, 2.2), (1.45, 0, 0.6), (1.2, 0.7, -0.9), (0.75, 1.6, -1.8), (0.85, 2.3, -2.4), (0.6, 2.5, -3.1), (0.1, 2.4, -3.5))])
    m.cyl("Brass", (0, y + 2.4, z - 3.2), (0, y + 2.0, z - 4.7), 0.34, 0.04, 8)
    for s in (-1, 1):
        m.ball("Frame", (s * 0.62, y + 2.7, z - 2.75), 0.16, 8)
        for k, (l, up) in enumerate(((7.4, 3.4), (6.6, 2.3), (5.4, 1.3))):
            m.slab("Bleach" if k else "Teal", [(s * 0.9, y + 0.9 - k * 0.3, z - 0.9 + k * 0.7), (s * (l * 0.55), y + 0.9 + up, z - 1.0 + k * 0.8), (s * l, y + 0.4 + up * 0.7, z + 0.9 + k * 0.8), (s * 1.1, y - 0.1 - k * 0.3, z + 0.6 + k * 0.7)], 0.26)
    # a mast through the keel, a crow's nest and a light the boats steer by
    mz = 8
    m.cyl("Wood", (0, y1 + H - 2, mz), (0, 70, mz), 0.95, 0.55, 14)
    m.lathe("Wood", (0, 58, mz), [(1.6, 0), (2.7, 0.4), (3.0, 3.6), (3.2, 3.7), (3.2, 4.0), (2.8, 4.0), (2.5, 0.7), (0.6, 0.6)], 18)
    m.lathe("Rope", (0, 60, mz), [(2.9, 0), (3.15, 0.05), (3.15, 0.4), (2.9, 0.45)], 18, closed=False)
    m.cyl("Wood", (-12, 50, mz), (12, 50, mz), 0.42, seg=10)
    m.lathe("Brass", (0, 70, mz), [(1.3, 0), (1.3, 0.3), (0.3, 0.5)], 14)
    m.lathe("Beacon", (0, 70.4, mz), [(0.9, 0), (1.05, 0.3), (1.05, 1.7), (0.8, 2.1)], 14)
    m.lathe("Brass", (0, 72.4, mz), [(1.35, 0), (1.2, 0.3), (0.2, 1.3), (0.05, 2.4)], 14)
    for sx, sz in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
        foot = skin(0.42 if sz < 0 else 0.74, 0.12, 0.5)
        a, b = Vector((sx * foot[0], foot[1], foot[2])), Vector((sx * 0.5, 57, mz))
        m.beam("Rope", a, b, 0.24)
        if sz < 0:
            c = Vector((sx * skin(0.56, 0.12, 0.5)[0], foot[1], skin(0.56, 0, 0)[2]))
            m.beam("Rope", c, b, 0.24)
            for k in range(1, 15):  # ratlines
                t = k / 17
                m.beam("Rope", a.lerp(b, t), c.lerp(b, t), 0.14)
    # a sail furled on the yard, and flags
    m.loft("Bleach", [[(x, 49.0 + r * math.sin(math.tau * i / 12), mz - 0.3 + r * math.cos(math.tau * i / 12)) for i in range(12)] for x, r in ((-11.4, 0.2), (-9, 0.85), (-5, 1.1), (0, 0.9), (5, 1.15), (9, 0.85), (11.4, 0.2))])
    for x in (-8, -4, 0, 4, 8):
        m.round("Rope", (x, 49.0, mz - 0.3), [(-0.15, 0.9), (-0.12, 1.24), (0.12, 1.24), (0.15, 0.9)], "x", 12)
    # nets and floats down one side
    with m.side("left", w, d):
        for i in range(12):
            m.beam("Net", (-20 + i * 1.6, 12.4, -1.5), (-20.6 + i * 1.7, 2.6 + (i % 3) * 0.5, -2.2), 0.12)
        for k in range(8):
            m.beam("Net", (-20.4, 3.6 + k * 1.15, -2.0 + k * 0.05), (-1.8, 3.4 + k * 1.15, -2.0 + k * 0.05), 0.12)
        for i, x in enumerate((-19, -14.5, -9, -4)):
            buoy(m, x, 10.2 - (i % 2) * 2.4, -2.5, 0.9, "Buoy" if i % 2 else "Teal")
    with m.side("right", w, d):
        anchor(m, "Frame", 17, 0.3, -1.6, 1.25)
    return m


def salt_wall():
    """16 studs of the Saltliners' wall: mooring posts of every height, roped together."""
    m = salty("SaltWall", 243)
    n = 8
    for i in range(n):
        x = -8 + (i + 0.5) * 2
        h = (9.4, 11.2, 8.8, 10.4, 12.0, 9.2, 10.8, 9.8)[i]
        m.cyl("Wood", (x, 0, 0), (x, h, 0), 0.98, 0.9, 12)
        m.lathe("Teal" if i % 3 else "Bleach", (x, h - 1.1, 0), [(0.94, 0), (1.03, 0.05), (1.03, 1.0), (0.6, 1.5), (0.02, 1.62)], 12)
    for y, sag in ((7.2, 0.6), (3.6, 0.45)):
        for s in (-1, 1):
            for k in range(2):
                a = -8 + k * 8
                m.tube("Rope", [(a + 8 * t / 6, y - sag * math.sin(math.pi * t / 6), s * 1.12) for t in range(7)], 0.24, 8)
    buoy(m, -0.2, 4.6, -1.7, 0.95)
    buoy(m, 4.1, 0.9, -1.8, 0.9, "Teal")
    m.tube("Buoy", [(-5 + 1.25 * math.cos(math.tau * i / 20), 5.0 + 1.25 * math.sin(math.tau * i / 20), 1.5) for i in range(20)], 0.38, 10, loop=True)
    return m


def salt_gate():
    """A way in 20 wide between two anchors, under a boat's keel."""
    m = salty("SaltGate", 245)
    for s in (-1, 1):
        x = s * 12.6
        for o, z, h in ((0, 0, 19), (s * 2.2, 0.6, 13), (s * 0.6, 2.2, 10)):
            m.cyl("Wood", (x + o, 0, z), (x + o, h, z), 1.15, 1.0, 14)
            m.lathe("Teal", (x + o, h - 1.0, z), [(1.05, 0), (1.18, 0.05), (1.18, 1.0), (0.02, 1.7)], 14)
        anchor(m, "Frame", x + s * 0.8, 1.2, -1.9, 1.2)
        for y in (9.0, 9.4, 9.8):
            m.lathe("Rope", (x, y, 0), [(1.1, 0), (1.38, 0.06), (1.38, 0.32), (1.1, 0.38)], 14, closed=False)
    # a rowing boat, keel up, across the top
    rows = []
    for i in range(17):
        t = i / 16
        r = max(0.05, 2.5 * math.sin(math.pi * (0.04 + 0.92 * t)) ** 0.6)
        x = -15.5 + 31 * t
        base = 18.6 + 0.9 * (2 * t - 1) ** 2
        rows.append([(x, base + 2.9 * math.sin(a) * (r / 2.5) ** 0.5, r * math.cos(a)) for a in [math.pi * k / 10 for k in range(11)]])
    for k in range(10):
        m.loft("Bleach" if k in (1, 8) else "Teal", [[row[k], row[k + 1], (row[k + 1][0], row[k + 1][1] - 0.35, row[k + 1][2] * 0.9), (row[k][0], row[k][1] - 0.35, row[k][2] * 0.9)] for row in rows])
    for a, b in zip(rows, rows[1:]):
        m.beam("Wood", (a[5][0], a[5][1] + 0.1, 0), (b[5][0], b[5][1] + 0.1, 0), 0.5, 0.6)
        for q in (0, 10):
            m.beam("Wood", a[q], b[q], 0.4, 0.5)
    for s in (-1, 1):
        m.cyl("Frame", (s * 6, 15.9, 0), (s * 6, 18.8, 0), 0.08, seg=6)
        m.lathe("Beacon", (s * 6, 14.6, 0), [(0.35, 0), (0.55, 0.2), (0.55, 1.0), (0.35, 1.2)], 10)
        m.lathe("Brass", (s * 6, 15.7, 0), [(0.7, 0), (0.6, 0.2), (0.1, 0.6)], 10)
    return m


def salt_yard():
    """What's in the Saltliners' yard: a boat up on trestles, lobster pots, an oar rack."""
    m = salty("SaltYard", 247)
    rows = []
    for i in range(19):
        t = i / 18
        r = 3.1 * max(0.02, math.sin(math.pi / 2 * min(1, t / 0.5)) ** 0.8) if t < 0.5 else 3.1 - 0.7 * ((t - 0.5) / 0.5) ** 2
        z = -10 + 20 * t
        base = 7.0 + 1.5 * max(0, (0.5 - t) / 0.5) ** 2
        deep = 3.9 - 0.8 * max(0, (0.3 - t) / 0.3)
        rows.append([(r * math.cos(a), base - deep * abs(math.sin(a)) ** 0.8, z) for a in [math.pi * k / 12 for k in range(13)]])
    for k in range(12):
        m.loft("Keel" if 3 <= k <= 8 else ("Bleach" if k in (0, 11) else "Teal"), [[row[k], row[k + 1], (row[k + 1][0] * 0.92, row[k + 1][1] + 0.25, row[k + 1][2]), (row[k][0] * 0.92, row[k][1] + 0.25, row[k][2])] for row in rows])
    for a, b in zip(rows, rows[1:]):
        for q in (0, 12):
            m.beam("Wood", a[q], b[q], 0.45, 0.4)
        m.beam("Wood", (0, a[6][1] - 0.2, a[6][2]), (0, b[6][1] - 0.2, b[6][2]), 0.5, 0.7)
    m.prism("Bleach", [(x, y) for x, y, _ in rows[-1]], 9.8, 10.1, "z")
    for z in (-4, 1.5, 6):
        m.box("Wood", (0, 5.6, z), (5.4, 0.3, 1.4))
    for z in (-5, 5):
        m.box("Wood", (0, 2.4, z), (6.4, 0.7, 0.9))
        for s in (-1, 1):
            m.beam("Wood", (s * 3.6, 0, z - 1.2), (s * 2.6, 2.7, z), 0.5)
            m.beam("Wood", (s * 3.6, 0, z + 1.2), (s * 2.6, 2.7, z), 0.5)
    for x, y, z in ((9, 0, -5), (9, 0, -1.6), (9.2, 2.3, -3.4), (12.4, 0, -4)):  # lobster pots
        with m.at(move(x, y, z)):
            m.box("Raw", (0, 0, 0), (3.0, 0.25, 2.9))
            for u in (-1.35, 0, 1.35):
                m.tube("Raw", [(u, 0.2 + 1.9 * math.sin(math.pi * k / 8), 1.3 * math.cos(math.pi * k / 8)) for k in range(9)], 0.12, 6)
            for k in range(1, 8):
                m.beam("Net", (-1.4, 0.2 + 1.9 * math.sin(math.pi * k / 8), 1.3 * math.cos(math.pi * k / 8)), (1.4, 0.2 + 1.9 * math.sin(math.pi * k / 8), 1.3 * math.cos(math.pi * k / 8)), 0.12)
    for x in (-13, -7):
        m.beam("Wood", (x, 0, 3), (x, 6.5, 3), 0.5)
    for y in (2.2, 6.0):
        m.beam("Wood", (-13.4, y, 3), (-6.6, y, 3), 0.4)
    for i in range(5):
        x = -12 + i * 1.0
        m.beam("Raw", (x, 0.2, 2.0), (x, 8.6, 2.7), 0.24)
        m.slab("Teal" if i % 2 else "Buoy", [(x - 0.42, 8.2, 2.66), (x + 0.42, 8.2, 2.66), (x + 0.36, 11.2, 2.9), (x - 0.36, 11.2, 2.9)], 0.16)
    for k in range(4):
        m.tube("Rope", [(-9 + (1.7 - k * 0.12) * math.cos(math.tau * i / 22), 0.24 + k * 0.42, -4 + (1.7 - k * 0.12) * math.sin(math.tau * i / 22)) for i in range(22)], 0.24, 8, loop=True)
    return m


MAKERS = [rook_keep, rook_wall, rook_gate, rook_court, copper_works, copper_wall, copper_gate, copper_yard, salt_hall, salt_wall, salt_gate, salt_yard]

VIEWS = {
    "RookKeep": [("a", (-70, 34, -96), (0, 22, 0), 32), ("b", (22, 14, -62), (0, 14, -20), 34)], "RookWall": [("a", (-14, 10, -24), (0, 5, 0), 34)],
    "RookGate": [("a", (-24, 12, -46), (0, 10, 0), 34)], "RookCourt": [("a", (-34, 26, -44), (0, 2, 0), 34)],
    "CopperWorks": [("a", (-70, 40, -100), (2, 28, 0), 32), ("b", (26, 30, -70), (6, 36, -10), 32)], "CopperWall": [("a", (-14, 10, -24), (0, 5, 0), 34)],
    "CopperGate": [("a", (-22, 12, -44), (0, 11, 0), 34)], "CopperYard": [("a", (-22, 16, -32), (0, 4, 0), 34)],
    "SaltHall": [("a", (-66, 34, -96), (0, 26, 0), 32), ("b", (24, 12, -78), (0, 14, -20), 34)], "SaltWall": [("a", (-14, 10, -24), (0, 5, 0), 34)],
    "SaltGate": [("a", (-22, 11, -44), (0, 11, 0), 34)], "SaltYard": [("a", (-22, 16, -32), (0, 4, 0), 34)],
}

if __name__ == "__main__":
    build(MAKERS, "SlackYards", VIEWS)
