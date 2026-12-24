"""What the city's remade buildings are built with (cityblocks.py, cityworks.py, greenery.py).

`Fine` is kit.Model with the shapes that make a wall look built rather than painted: walls with real
openings in them, windows set back in those openings, moldings swept round a whole building, blocks with
soft edges, and the things that stand on roofs.

Same conventions as kit: Roblox studs and axes, y up, the front toward -Z, the origin on the ground, one
batch per color. On a wall, `with m.side("front", w, d):` gives a frame whose x runs along the wall and
whose -Z is out of it, so every wall is drawn as if it were the front.
"""

import math
import os
import random
import sys
import tempfile

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402
from kit import mix, move, rgb, turn_x, turn_y, turn_z  # noqa: E402,F401

STORY, DEEP = 12.0, 0.8
SIDES = {"front": 0, "back": 180, "left": 90, "right": -90}
LIT = ("WindowsLitA", "WindowsLitB", "WindowsLitC")

TRIM, SASH, IRON, ROOFING = rgb(214, 207, 194), rgb(245, 241, 232), rgb(66, 69, 78), rgb(98, 97, 104)
UNIT, PLINTH, PANE, BLIND = rgb(158, 162, 170), rgb(126, 121, 116), rgb(58, 74, 96), rgb(222, 212, 190)
LEAF, BLOOM, STRIPE = rgb(98, 158, 84), rgb(236, 120, 132), rgb(248, 243, 232)
CURTAIN, SILVER, LAMP = rgb(66, 108, 146), rgb(208, 214, 222), rgb(255, 236, 200)


def outline(x, y, w, h, rise=0.0, n=8):
    """An opening's edge, from its bottom left up and over; `rise` rounds its top by that much."""
    if rise <= 0:
        return [(x - w / 2, y), (x - w / 2, y + h), (x + w / 2, y + h), (x + w / 2, y)]
    arc = [(x - w / 2 * math.cos(math.pi * i / n), y + h - rise + rise * math.sin(math.pi * i / n)) for i in range(n + 1)]
    return [(x - w / 2, y)] + arc + [(x + w / 2, y)]


def rounded(w, d, r=0.0, seg=4, cx=0.0, cz=0.0):
    """A footprint's corners in order, each rounded by `r`."""
    out = []
    for sx, sz, start in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
        x, z = cx + sx * (w / 2 - r), cz + sz * (d / 2 - r)
        if r <= 0:
            out.append((x, z))
            continue
        for i in range(seg + 1):
            a = math.radians(start + 90 * i / seg)
            out.append((x + r * math.cos(a), z + r * math.sin(a)))
    return out


def spread(width, step, margin=3.0):
    """Middles of evenly spread bays along a wall."""
    room = width - 2 * margin
    n = max(1, int(room / step + 1e-6))
    return [-room / 2 + (i + 0.5) * room / n for i in range(n)]


class Fine(kit.Model):
    def __init__(self, name, wall=None, seed=1, glass=PANE):
        super().__init__(name)
        self.rng = random.Random(seed)
        self.lit = random.Random(seed * 7919 + 13)
        self.holes = []
        self.wall_color = wall
        if wall:
            self.mat("Body", wall)
            self.mat("Trim", TRIM, "Concrete")
            self.mat("Sash", SASH, "Frame")
            self.mat("Frame", IRON, "Frame")
            self.mat("Roof", ROOFING, "Roof")
            self.mat("RoofUnits", UNIT, "Metal")
            for key in ("Windows", *LIT):
                self.mat(key, glass, "Glass")
            self.mat("Blinds", BLIND)

    def mat(self, key, color, surface="Wall", angle=50, **_):
        return super().mat(key, color, surface, 0.0, angle)

    # --- frames -----------------------------------------------------------------------------------------
    def side(self, name, w, d, cx=0.0, cz=0.0):
        deep = d if name in ("front", "back") else w
        return self.at(move(cx, 0, cz) @ turn_y(SIDES[name]) @ move(0, 0, -deep / 2))

    # --- faces ------------------------------------------------------------------------------------------
    def sheet(self, key, pts, toward):
        """One flat face that looks `toward`."""
        p = [Vector(q) for q in pts]
        n = Vector()
        for i in range(len(p)):  # (Newell's: right for any flat outline)
            a, b = p[i], p[(i + 1) % len(p)]
            n += Vector(((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y)))
        if n.dot(Vector(toward)) < 0:
            p.reverse()
        self.add(key, p, [tuple(range(len(p)))], closed=False)

    def pane(self, pts, z, chance=0.6, glass=None):
        """Window glass that may be one of those lit at night."""
        key = glass or (self.lit.choice(LIT) if self.lit.random() < chance else "Windows")
        self.sheet(key, [(x, y, z) for x, y in pts], (0, 0, -1))

    # --- solids -----------------------------------------------------------------------------------------
    def soft(self, key, at, size, c=0.12, turn=None):
        """A block with its edges taken off; `at` is the middle of its underside, as for box."""
        w, h, d = size
        c = min(c, w * 0.3, h * 0.3, d * 0.3)
        m = move(*at) @ (turn.to_4x4() if turn else Matrix.Identity(4)) @ move(0, h / 2, 0)
        pts, where = [], {}
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    for axis in range(3):
                        v = [sx * (w / 2 - c), sy * (h / 2 - c), sz * (d / 2 - c)]
                        v[axis] += (sx, sy, sz)[axis] * c
                        where[sx, sy, sz, axis] = len(pts)
                        pts.append(tuple(m @ Vector(v)))
        faces = []
        for axis in range(3):
            u, v = [i for i in range(3) if i != axis]
            for s in (-1, 1):
                f = []
                for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    k = [0, 0, 0]
                    k[axis], k[u], k[v] = s, a, b
                    f.append(where[(*k, axis)])
                faces.append(tuple(f))
            for a in (-1, 1):  # the edges that run along `axis`
                for b in (-1, 1):
                    lo, hi = [0, 0, 0], [0, 0, 0]
                    lo[axis], hi[axis] = -1, 1
                    lo[u] = hi[u] = a
                    lo[v] = hi[v] = b
                    faces.append((where[(*lo, u)], where[(*hi, u)], where[(*hi, v)], where[(*lo, v)]))
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    faces.append(tuple(where[sx, sy, sz, i] for i in range(3)))
        self.add(key, pts, faces)

    def sweep(self, key, plan, profile, cx=0.0, cz=0.0):
        """A molding all the way round a footprint: `plan` = (w, d, corner radius, corner steps), and
        `profile` a closed outline of (out from the wall, y)."""
        w, d, r, seg = (*plan, 0.0, 4)[:4] if len(plan) == 2 else plan
        rings = []
        for out, y in profile:
            ring = rounded(w + 2 * out, d + 2 * out, max(0.02, r + out) if r > 0 else 0.0, seg, cx, cz)
            rings.append([(x, y, z) for x, z in ring])
        n, k = len(rings[0]), len(rings)
        self.add(key, [p for r_ in rings for p in r_],
                 [(j * n + i, j * n + (i + 1) % n, (j + 1) % k * n + (i + 1) % n, (j + 1) % k * n + i) for j in range(k) for i in range(n)])

    def block(self, key, plan, y0, y1, cx=0.0, cz=0.0):
        """A solid with a (rounded) footprint."""
        w, d, r, seg = (*plan, 0.0, 4)[:4] if len(plan) == 2 else plan
        self.prism(key, rounded(w, d, r, seg, cx, cz), y0, y1)

    # --- walls and windows --------------------------------------------------------------------------------
    def opening(self, x, y, w, h):
        self.holes.append((x - w / 2, x + w / 2, y, y + h))

    def facade(self, key, width, y0, y1, deep=0.8):
        """The wall itself, with every opening made since the last one cut through it."""
        holes, self.holes = self.holes, []
        cut = lambda vs: [v for i, v in enumerate(sorted(vs)) if i == 0 or v - sorted(vs)[i - 1] > 1e-4]  # noqa: E731
        xs = cut([-width / 2, width / 2] + [v for h in holes for v in h[:2]])
        ys = cut([y0, y1] + [min(max(v, y0), y1) for h in holes for v in h[2:]])
        where, pts, faces = {}, [], []

        def at(i, j):
            if (i, j) not in where:
                where[i, j] = len(pts)
                pts.append((xs[i], ys[j], 0))
            return where[i, j]

        for i in range(len(xs) - 1):
            for j in range(len(ys) - 1):
                x, y = (xs[i] + xs[i + 1]) / 2, (ys[j] + ys[j + 1]) / 2
                if not any(a < x < b and c < y < e for a, b, c, e in holes):
                    faces.append((at(i, j), at(i, j + 1), at(i + 1, j + 1), at(i + 1, j)))
        self.add(key, pts, faces, closed=False)
        for a, b, c, e in holes:
            for p, q, n in (((a, c), (a, e), (1, 0, 0)), ((b, c), (b, e), (-1, 0, 0)), ((a, e), (b, e), (0, -1, 0)), ((a, c), (b, c), (0, 1, 0))):
                if n[1] == 1 and c <= y0 + 1e-3:
                    continue
                self.sheet(key, [(*p, 0), (*q, 0), (*q, deep), (*p, deep)], n)

    def window(self, x, y, w, h, deep=0.8, rise=0.0, bars=1, cross=(0.6,), sash="Sash", wall="Body", trim="Trim",
               sill=True, head="flat", blinds=0.3, chance=0.6, glass=None, frame=0.3, cut=True):
        """A window set back in the wall: its opening, glass, sash, sill and what's over it (`head`: flat,
        key, hood or None)."""
        if cut:
            self.opening(x, y, w, h)
        n = 8
        if rise > 0:  # the wall's own arch
            edge = outline(x, y, w, h, rise, n)[1:-1]
            for corner, some in (((x - w / 2, y + h), edge[:n // 2 + 1]), ((x + w / 2, y + h), edge[n // 2:])):
                for a, b in zip(some, some[1:]):
                    self.sheet(wall, [(*corner, 0), (*a, 0), (*b, 0)], (0, 0, -1))
                    mid = Vector((x, y + h - rise)) - (Vector(a) + Vector(b)) / 2
                    self.sheet(wall, [(*a, 0), (*b, 0), (*b, deep), (*a, deep)], (mid.x, mid.y, 0))
        out, inn = outline(x, y, w, h, rise, n), outline(x, y + frame, w - 2 * frame, h - 2 * frame, max(0, rise - frame * 0.6) if rise > 0 else 0, n)
        f, g = deep - 0.42, deep - 0.08
        low, high = y + frame, y + h - frame
        self.pane(inn, g, chance, glass)
        for i in range(len(out)):
            j = (i + 1) % len(out)
            self.sheet(sash, [(*out[i], f), (*out[j], f), (*inn[j], f), (*inn[i], f)], (0, 0, -1))
            mid = Vector((x, y + h / 2)) - (Vector(inn[i]) + Vector(inn[j])) / 2
            self.sheet(sash, [(*inn[i], f), (*inn[j], f), (*inn[j], g), (*inn[i], g)], (mid.x, mid.y, 0))
        wide = w - 2 * frame

        def bar(x0, x1, a, b, z):
            self.sheet(sash, [(x0, a, z), (x0, b, z), (x1, b, z), (x1, a, z)], (0, 0, -1))
            if x1 - x0 < b - a:
                for v, s in ((x0, -1), (x1, 1)):
                    self.sheet(sash, [(v, a, z), (v, b, z), (v, b, g), (v, a, g)], (s, 0, 0))
            else:
                for v, s in ((a, -1), (b, 1)):
                    self.sheet(sash, [(x0, v, z), (x1, v, z), (x1, v, g), (x0, v, g)], (0, s, 0))

        def over(v):  # how high the glass goes there
            return high if rise <= 0 else high - max(0, rise - frame * 0.6) * (1 - math.sqrt(max(0, 1 - (2 * (v - x) / wide) ** 2)))

        t = 0.11
        for i in range(bars):
            v = x - wide / 2 + (i + 1) * wide / (bars + 1)
            bar(v - t, v + t, low, over(v), f + 0.08)
        for part in cross:
            v = low + (high - low) * part
            bar(x - wide / 2, x + wide / 2, v - t, v + t, f + 0.13)
        if rise <= 0 and self.lit.random() < blinds:
            v = high - (high - low) * self.lit.choice((0.26, 0.4, 0.55))
            self.sheet("Blinds", [(x - wide / 2, v, g - 0.05), (x - wide / 2, high, g - 0.05), (x + wide / 2, high, g - 0.05), (x + wide / 2, v, g - 0.05)], (0, 0, -1))
        if sill:
            self.box(trim, (x, y - 0.45, -0.24), (w + 1.0, 0.45, 0.48))
        if head in ("flat", "key"):
            self.box(trim, (x, y + h, -0.185), (w + 1.0, 0.9, 0.37))
            if head == "key":
                self.hexa(trim, [(x - 0.32, y + h - 0.12, -0.6), (x + 0.32, y + h - 0.12, -0.6), (x + 0.32, y + h - 0.12, 0), (x - 0.32, y + h - 0.12, 0),
                                 (x - 0.5, y + h + 1.3, -0.6), (x + 0.5, y + h + 1.3, -0.6), (x + 0.5, y + h + 1.3, 0), (x - 0.5, y + h + 1.3, 0)])
            else:
                self.box(trim, (x, y + h + 0.9, -0.22), (w + 1.5, 0.28, 0.8))
        elif head == "hood":
            self.arch(trim, x, y + h - rise, w / 2 + 0.02, rise + 0.02, 0.62, 0.34, n)
            self.box(trim, (x, y + h - 0.12, -0.23), (0.8, 1.15, 0.6))

    def arch(self, key, x, y, r, rise, wide, out, n=8):
        """A band round the top of an arched opening whose arch starts at y."""
        rows = []
        for i in range(n + 1):
            a = math.pi * i / n
            rows.append([(x - (r + k) * math.cos(a), y + (rise + k) * math.sin(a), z) for k, z in ((0, 0.0), (0, -out), (wide, -out), (wide, 0.0))])
        self.loft(key, rows)

    # --- shop fronts -----------------------------------------------------------------------------------------
    def awning(self, width, top, x=0.0, depth=4.3, drop=2.3, valance=1.1, stripe=1.7):
        """A striped canvas awning whose front hangs in scallops."""
        n = max(3, round(width / stripe) | 1)
        step = width / n
        curve = [(depth * s, top - drop * s ** 1.5) for s in (0, 0.3, 0.6, 0.85, 1.0)]
        for i in range(n):
            key = "Awning" if i % 2 == 0 else "AwningStripe"
            a, b = x - width / 2 + i * step, x - width / 2 + (i + 1) * step
            for (o0, y0), (o1, y1) in zip(curve, curve[1:]):
                self.sheet(key, [(a, y0, -o0), (b, y0, -o0), (b, y1, -o1), (a, y1, -o1)], (0, 1, -0.3))
                self.sheet(key, [(a, y0 - 0.16, -o0), (b, y0 - 0.16, -o0), (b, y1 - 0.16, -o1), (a, y1 - 0.16, -o1)], (0, -1, 0.3))
            foot = curve[-1][1] - valance + step * 0.3
            arc = [((a + b) / 2 - step / 2 * math.cos(math.pi * k / 6), foot - step * 0.3 * math.sin(math.pi * k / 6)) for k in range(7)]
            for z, s in ((-depth, -1), (-depth + 0.14, 1)):
                self.sheet(key, [(u, v, z) for u, v in [(b, curve[-1][1]), (a, curve[-1][1])] + arc], (0, 0, s))
        for s in (-1, 1):  # the ends, closed
            e = x + s * width / 2
            for (o0, y0), (o1, y1) in zip(curve, curve[1:]):
                low = lambda o: top - drop - valance * 0.35 - (valance * 0.35) * o / depth  # noqa: E731
                q = [(e, y0, -o0), (e, y1, -o1), (e, low(o1), -o1), (e, low(o0), -o0)]
                self.sheet("Awning", q, (s, 0, 0))
                self.sheet("Awning", [(p[0] - s * 0.12, p[1], p[2]) for p in q], (-s, 0, 0))

    def shopfront(self, x, width, high=10.4, deep=0.8, door=0.0, band="Awning", awning=True, bay=5.0):
        """A shop's front: panels under tall glass, a row of small lights over it, a door in the middle,
        pilasters, a painted band for the name, and an awning."""
        self.opening(x, 0, width, high)
        g, f = deep - 0.1, deep - 0.55
        left, right = x - width / 2, x + width / 2
        dw = 5.2
        dx = x + door
        self.box("Frame", (x, high - 0.5, deep - 0.4), (width, 0.5, 0.75))  # head
        self.box("Frame", (x, 7.9, deep - 0.35), (width, 0.35, 0.6))  # the bar under the small lights
        runs = [(left, dx - dw / 2), (dx + dw / 2, right)]
        for a, b in runs:
            if b - a < 0.5:
                continue
            c = (a + b) / 2
            self.box("Frame", (c, 0, deep - 0.4), (b - a, 2.0, 0.7))
            self.box("Trim", (c, 2.0, deep - 0.5), (b - a, 0.28, 1.0))
            n = max(1, round((b - a) / bay))
            for i in range(n):
                p, q = a + (b - a) * i / n, a + (b - a) * (i + 1) / n
                self.soft("Awning", ((p + q) / 2, 0.45, deep - 0.8), (q - p - 1.0, 1.15, 0.16), 0.07)
                if i:
                    self.box("Frame", (p, 2.28, deep - 0.35), (0.3, 5.62, 0.55))
            self.sheet("WindowsShop", [(a, 2.28, g), (a, 7.9, g), (b, 7.9, g), (b, 2.28, g)], (0, 0, -1))
        self.sheet("WindowsShop", [(left, 8.25, g), (left, high - 0.5, g), (right, high - 0.5, g), (right, 8.25, g)], (0, 0, -1))
        for i in range(1, round(width / 2.5)):
            self.box("Frame", (left + i * width / round(width / 2.5), 8.25, deep - 0.3), (0.18, high - 8.75, 0.36))
        # the door: two leaves in a frame of their own, a step before them
        for s in (-1, 1):
            self.box("Frame", (dx + s * (dw / 2 - 0.2), 0, deep - 0.45), (0.4, 7.9, 0.8))
            self.box("Frame", (dx + s * 0.14, 0.15, deep - 0.3), (0.24, 7.75, 0.4))
            self.box("Frame", (dx + s * 1.24, 0.15, deep - 0.3), (1.96, 0.95, 0.4))
            self.cyl("Trim", (dx + s * 0.42, 3.0, deep - 0.62), (dx + s * 0.42, 5.0, deep - 0.62), 0.09, seg=6)
        self.sheet("Door", [(dx - 2.2, 1.1, g), (dx - 2.2, 7.9, g), (dx + 2.2, 7.9, g), (dx + 2.2, 1.1, g)], (0, 0, -1))
        self.soft("Trim", (dx, 0, -0.5), (dw + 0.8, 0.3, 2.0), 0.08)
        for s in (-1, 1):  # pilasters
            px = x + s * (width / 2 + 0.75)
            self.box("Frame", (px, 0, -0.225), (1.5, high + 0.3, 0.45))
            self.box("Frame", (px, 0, -0.2), (1.8, 1.6, 0.9))
            self.box("Awning", (px, 2.4, -0.5), (0.8, high - 4.0, 0.14))
        wide = width + 3.4
        self.box(band, (x, high + 0.3, -0.3), (wide, 1.5, 1.0))
        self.box("AwningStripe", (x, high + 0.62, -0.84), (wide - 1.6, 0.86, 0.1))
        self.box("Frame", (x, high + 1.8, -0.45), (wide + 0.5, 0.3, 1.5))
        if awning:
            self.awning(width + 0.8, high + 0.25, x)

    def blade(self, x, y, reach=3.2, high=5.0):
        """A shop sign that sticks out from the wall on an iron bracket."""
        self.box("Frame", (x, y + high / 2 + 0.35, -reach / 2 - 0.2), (0.25, 0.25, reach + 0.8))
        self.box("Frame", (x, y - high / 2 - 0.6, -reach / 2 - 0.2), (0.25, 0.25, reach + 0.8))
        self.soft("Sign", (x, y - high / 2, -reach / 2 - 0.6), (0.6, high, reach), 0.14)
        self.soft("AwningStripe", (x, y - high / 2 + 0.45, -reach / 2 - 0.6), (0.76, high - 0.9, reach - 0.9), 0.06)

    # --- up on the walls ---------------------------------------------------------------------------------------
    def cornice(self, plan, y, out=1.3, high=2.0, blocks=2.6, key="Trim", cx=0.0, cz=0.0):
        """A molded cornice whose top is at y, with little blocks under its overhang."""
        self.sweep(key, plan, [(-0.4, y), (out, y), (out, y - 0.35), (out - 0.18, y - 0.5), (out - 0.42, y - 0.95), (0.35, y - 1.15), (0.35, y - 1.5), (0.14, y - high), (-0.4, y - high)], cx, cz)
        if blocks:
            w, d = plan[0], plan[1]
            for name in SIDES:
                long = (w if name in ("front", "back") else d) - 2 * (plan[2] if len(plan) > 2 else 0)
                n = max(2, round(long / blocks))
                with self.side(name, w, d, cx, cz):
                    for i in range(n):
                        u = -long / 2 + (i + 0.5) * long / n
                        self.box(key, (u, y - 1.62, -0.55), (0.62, 0.62, 0.8))

    def belt(self, plan, y, out=0.45, high=0.9, key="Trim", cx=0.0, cz=0.0):
        """A string course."""
        self.sweep(key, plan, [(-0.4, y + high), (out * 0.5, y + high), (out, y + high * 0.7), (out, y + high * 0.35), (out * 0.4, y), (-0.4, y)], cx, cz)

    def foot(self, key, w, d, high, out=0.4, gaps=None):
        """A plinth round the walls, left open at `gaps` = {side: [(from, to), ...]} for the doors."""
        for name in SIDES:
            long = w + 2 * out if name in ("front", "back") else d - 0.1
            with self.side(name, w, d):
                x = -long / 2
                for a, b in sorted((gaps or {}).get(name, [])) + [(long / 2, long / 2)]:
                    if a - x > 0.05:
                        self.box(key, ((x + a) / 2, 0, -out / 2 + 0.2), (a - x, high, out + 0.4))
                    x = b

    def parapet(self, plan, y, high=1.6, thick=0.9, body="Body", cap="Trim", cx=0.0, cz=0.0):
        """The wall carried up round a flat roof (its floor a little over y), with a coping."""
        w, d, r, seg = (*plan, 0.0, 4)[:4] if len(plan) == 2 else plan
        inner = (w - 2 * thick, d - 2 * thick, max(0.0, r - thick), seg)
        self.sweep(body, plan, [(0, y), (0, y + high), (-thick, y + high), (-thick, y)], cx, cz)
        self.sweep(cap, plan, [(0.28, y + high), (0.28, y + high + 0.22), (0.1, y + high + 0.38), (-thick - 0.1, y + high + 0.38), (-thick - 0.24, y + high + 0.2), (-thick - 0.24, y + high)], cx, cz)
        self.add("Roof", [(x, y + 0.3, z) for x, z in rounded(*inner, cx, cz)][::-1], [tuple(range(len(rounded(*inner))))], closed=False)

    def quoins(self, w, d, y0, y1, key="Trim", big=1.9, small=1.3, high=1.5):
        """Corner stones, long and short in turn."""
        n = max(1, int((y1 - y0) / high))
        step = (y1 - y0) / n
        for sx in (-1, 1):
            for sz in (-1, 1):
                for i in range(n):
                    a, b = (big, small) if i % 2 == 0 else (small, big)
                    self.box(key, (sx * (w / 2 - a / 2 + 0.22), y0 + i * step + 0.06, sz * (d / 2 - b / 2 + 0.22)), (a, step - 0.12, b))

    def drain(self, x, y1, key="Frame"):
        """A gutter pipe down a wall."""
        self.cyl(key, (x, 0.4, -0.45), (x, y1, -0.45), 0.26, seg=8)
        self.box(key, (x, y1 - 0.2, -0.5), (1.1, 1.0, 0.9))
        for i in range(max(1, int(y1 // 9))):
            self.box(key, (x, 4 + i * 9, -0.36), (0.8, 0.22, 0.72))

    def flowers(self, x, y, wide, out=0.9):
        """A window box in bloom."""
        self.box("Frame", (x, y, -out / 2 - 0.1), (wide, 0.75, out))
        n = max(2, round(wide / 0.9))
        for i in range(n):
            u = x - wide / 2 + (i + 0.5) * wide / n
            self.puff("Leaves", (u, y + 0.95, -out / 2 - 0.12), 0.62)
            if i % 2 == 0:
                self.puff("Flowers", (u + 0.2, y + 1.36, -out / 2 - 0.3), 0.3)

    def puff(self, key, at, r, squash=0.85, sub=1):
        """A small round clump."""
        bm = self.batches[key]["bm"]
        m = kit.TO_BLENDER @ self.stack[-1] @ move(*at) @ turn_y(self.rng.uniform(0, 72)) @ Matrix.Diagonal((r, r * squash, r, 1))
        bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0, matrix=m)

    # --- on the roofs ---------------------------------------------------------------------------------------------
    def cooler(self, x, z, y, size=(6, 3.2, 4.6), fans=2, yaw=0):
        """An air conditioner: a cabinet on feet with fans in its top and slats down its side."""
        w, h, d = size
        with self.at(move(x, y, z) @ turn_y(yaw)):
            for s in (-1, 1):
                self.box("Frame", (s * (w / 2 - 0.6), 0, 0), (0.5, 0.45, d - 0.4))
            self.soft("RoofUnits", (0, 0.45, 0), (w, h, d), 0.16)
            r = min(w / fans, d) * 0.36
            for i in range(fans):
                u = -w / 2 + (i + 0.5) * w / fans
                self.lathe("RoofUnits", (u, h + 0.4, 0), [(r + 0.2, 0), (r + 0.2, 0.34), (r, 0.34), (r, 0.05)], 14, closed=False)
                self.cyl("Frame", (u, h + 0.38, 0), (u, h + 0.5, 0), r, seg=14)
                for k in range(2):
                    self.box("RoofUnits", (u, h + 0.5, 0), (r * 1.8, 0.1, 0.34), turn_y(45 + 90 * k))
            for i in range(3):
                self.box("Frame", (0, 1.0 + i * (h - 1.2) / 3, -d / 2 - 0.02), (w - 1.0, 0.32, 0.12))

    def pipe(self, x, z, y, h=3.0, r=0.42):
        self.cyl("RoofUnits", (x, y, z), (x, y + h, z), r, seg=10)
        self.lathe("RoofUnits", (x, y + h - 0.25, z), [(r + 0.5, 0), (r + 0.5, 0.18), (0.12, 0.75)], 10)

    def duct(self, a, b, y, r=0.8):
        """A square duct over the roof from (x, z) to (x, z), turned down at both ends."""
        a, b = Vector((a[0], 0, a[1])), Vector((b[0], 0, b[1]))
        d = (b - a).normalized()
        up = Vector((0, y + 1.6, 0))
        self.beam("RoofUnits", a + up - d * r, b + up + d * r, r * 2, r * 2)
        for p in (a, b):
            self.box("RoofUnits", (p.x, y, p.z), (r * 2 - 0.1, 1.6 - r + 0.1, r * 2 - 0.1))
        n = max(1, int((b - a).length / 3))
        for i in range(1, n):
            p = a.lerp(b, i / n) + up
            self.beam("Frame", p - d * 0.12, p + d * 0.12, r * 2 + 0.2, r * 2 + 0.2)

    def hut(self, x, z, y, size=(8, 7.5, 9), yaw=0, body="Body"):
        """The top of the stairs: a small room with a door and a lamp-less overhang."""
        w, h, d = size
        with self.at(move(x, y, z) @ turn_y(yaw)):
            self.box(body, (0, 0, 0), (w, h, d))
            self.sweep("Trim", (w, d), [(-0.3, h + 0.6), (0.4, h + 0.6), (0.6, h + 0.4), (0.6, h), (-0.3, h)])
            self.box("Roof", (0, h, 0), (w - 0.5, 0.5, d - 0.5))
            self.box("Frame", (0, 0, -d / 2 - 0.05), (3.8, 6.6, 0.3))
            self.box("RoofUnits", (0, 0.1, -d / 2 - 0.16), (3.0, 6.1, 0.3))
            self.box("Trim", (0, 6.7, -d / 2 - 0.7), (4.8, 0.3, 1.6))

    def skylight(self, x, z, y, w=8, d=5, rise=1.6):
        self.sweep("Sash", (w, d), [(0.2, y), (0.2, y + 0.9), (-0.35, y + 0.9), (-0.35, y)], x, z)
        e = d / 2 - 0.3
        for s in (-1, 1):
            quad = [(x - w / 2 + 0.3, y + 0.85, z + s * e), (x + w / 2 - 0.3, y + 0.85, z + s * e), (x + w / 2 - 0.3, y + 0.85 + rise, z), (x - w / 2 + 0.3, y + 0.85 + rise, z)]
            self.sheet("Windows", quad, (0, 1, s))
            self.sheet("Sash", [(x + s * (w / 2 - 0.3), y + 0.85, z - e), (x + s * (w / 2 - 0.3), y + 0.85, z + e), (x + s * (w / 2 - 0.3), y + 0.85 + rise, z)], (s, 0, 0))
            for i in range(1, round(w / 2.6)):
                u = x - w / 2 + i * w / round(w / 2.6)
                self.beam("Sash", (u, y + 0.9, z + s * e), (u, y + 0.9 + rise, z), 0.2)
        self.beam("Sash", (x - w / 2 + 0.2, y + 0.9 + rise, z), (x + w / 2 - 0.2, y + 0.9 + rise, z), 0.3)

    def chimney(self, x, z, y, h=5.0, key="Body", w=3.4, d=2.4):
        self.box(key, (x, y, z), (w, h, d))
        self.sweep("Trim", (w, d), [(-0.2, y + h + 0.14), (0.3, y + h + 0.14), (0.3, y + h - 0.5), (0.0, y + h - 0.9), (-0.2, y + h - 0.9)], x, z)
        for s in (-1, 1):
            self.lathe("Frame", (x + s * w * 0.24, y + h - 0.05, z), [(0.5, 0), (0.42, 1.0), (0.55, 1.1), (0.55, 1.35), (0.3, 1.35)], 10)

    def tank(self, x, z, y, r=4.0, legs=5.0, h=6.5, wood="WaterTower"):
        """A wooden water tank on iron legs."""
        k = r * 0.72
        for sx in (-1, 1):
            for sz in (-1, 1):
                self.beam("Frame", (x + sx * k * 1.1, y, z + sz * k * 1.1), (x + sx * k, y + legs, z + sz * k), 0.5)
                self.box("Frame", (x + sx * k * 1.1, y, z + sz * k * 1.1), (1.2, 0.3, 1.2))
        for s in (-1, 1):
            for t in (-1, 1):
                self.beam("Frame", (x - k * 1.05, y + 0.6 if t > 0 else y + legs - 0.6, z + s * k * 1.05), (x + k * 1.05, y + legs - 0.6 if t > 0 else y + 0.6, z + s * k * 1.05), 0.18)
                self.beam("Frame", (x + s * k * 1.05, y + 0.6 if t > 0 else y + legs - 0.6, z - k * 1.05), (x + s * k * 1.05, y + legs - 0.6 if t > 0 else y + 0.6, z + k * 1.05), 0.18)
            self.beam("Frame", (x - r, y + legs, z + s * k), (x + r, y + legs, z + s * k), 0.6)
        base = y + legs + 0.3
        self.lathe(wood, (x, base, z), [(r, 0), (r * 0.96, h)], 24, flute=0.07)
        for t in (0.08, 0.36, 0.64, 0.92):
            self.lathe("Frame", (x, base + h * t, z), [(r * (1 - 0.04 * t) + 0.02, -0.14), (r * (1 - 0.04 * t) + 0.1, -0.1), (r * (1 - 0.04 * t) + 0.1, 0.1), (r * (1 - 0.04 * t) + 0.02, 0.14)], 24, closed=False)
        self.lathe("Frame", (x, base + h, z), [(r + 0.45, -0.1), (r + 0.45, 0.15), (r * 0.5, r * 0.36), (0.25, r * 0.62), (0.25, r * 0.62 + 0.7), (0.02, r * 0.62 + 0.8)], 16)

    def bush(self, x, y, z, r=1.0, key="Leaves"):
        self.puff(key, (x, y + r * 0.6, z), r, 0.9, 2)

    def planter(self, x, y, z, w, d, h=1.2, key="Trim", step=1.7):
        """A trough of clipped green."""
        self.soft(key, (x, y, z), (w, h, d), 0.1)
        n = max(1, round(max(w, d) / step))
        for i in range(n):
            t = (i + 0.5) / n - 0.5
            self.bush(x + (t * w if w >= d else 0), y + h * 0.75, z + (t * d if d > w else 0), min(w, d) * 0.48 + 0.15 * self.rng.random())

    # --- out ------------------------------------------------------------------------------------------------------
    def finish(self):
        """As kit's, with flat faces kept flat where soft edges meet them."""
        for key, b in self.batches.items():
            if b["angle"] >= 180:  # what's round all over is one skin
                bmesh.ops.remove_doubles(b["bm"], verts=b["bm"].verts, dist=0.001)
            many = [f for f in b["bm"].faces if len(f.verts) > 4]
            if many:  # (so nobody else has to work out how to fill a hollow outline)
                bmesh.ops.triangulate(b["bm"], faces=many)
        root = super().finish()
        for obj in root.children:
            mod = obj.modifiers.new("Flat", "WEIGHTED_NORMAL")
            mod.keep_sharp = True
            mod.weight = 90
        kit.style.apply_modifiers(list(root.children))
        return root


def build(makers, filename, views=None):
    """As talekit's `build`, for models with no plain parts: preview and only as there."""
    import talekit

    kit.style.reset_scene()
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out, only = talekit.shots(args)
    roots = [make().finish() for make in makers if not only or make.__name__ in only]
    for r in roots:
        talekit.split(r)
    if out:
        os.makedirs(out, exist_ok=True)
        for i, r in enumerate(roots):
            kit.place(r, i * 900, 0, 0)
        for i, r in enumerate(roots):
            for name, at, to, lens in (views or {}).get(r.name, [("a", (-30, 20, -40), (0, 5, 0), 34)]):
                kit.shoot(out, f"{r.name}_{name}", (at[0] + i * 900, at[1], at[2]), (to[0] + i * 900, to[1], to[2]), lens, (1000, 700))
        kit.reset(roots)
    # (the manifests are worked out in a folder of their own: the old models' data has the same names)
    folder = args[args.index("data") + 1] if "data" in args else tempfile.mkdtemp()
    kit.roblox_export.OUT_DIR = folder
    if "data" in args:  # every triangle too, for trying them in Studio before they're imported
        for r in roots:
            kit.roblox_export.dump(r, r.name)
    elif not only:
        kit.bundle(roots, filename)
