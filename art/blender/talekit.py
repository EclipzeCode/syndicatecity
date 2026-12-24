"""What the story's places and props are built with (coast.py, estate.py, woods.py, tales.py, cast.py).

`Tale` is kit.Model with a memory: every shape it draws is also written down as a plain Roblox part, so
each model comes out twice. The mesh goes in the FBX, and the parts in src/server/Tales/<Bundle>Parts.luau,
which Server/Tales/Pieces builds from. The parts are what players walk on and bump into, and they're what
is seen until the FBX has been imported; after that they turn invisible under the meshes. So a place never
has to be laid out twice, and is the same shape for everybody.

It also keeps `spot`s (named places in it, for the story to stand people and things at) and `light`s.

Layout is in Roblox studs and axes, as in kit: y up, the front toward -Z, the origin on the ground.
"""

import math
import os
import random
import sys

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402
from kit import move, rgb, turn_x, turn_y, turn_z  # noqa: E402,F401

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

DARK, IRON, STEEL = rgb(44, 46, 56), rgb(72, 78, 92), rgb(160, 168, 180)
GOLD, BRASS = rgb(236, 188, 88), rgb(206, 156, 74)
WOOD, WOOD_DARK, WOOD_PALE, WOOD_GRAY = rgb(172, 122, 82), rgb(112, 76, 54), rgb(214, 170, 120), rgb(150, 142, 132)
CREAM, WHITE, PAPER = rgb(240, 232, 214), rgb(244, 244, 240), rgb(238, 226, 196)
RED, NAVY, TEAL = rgb(204, 74, 64), rgb(56, 78, 118), rgb(70, 146, 150)
STONE, ROCK, SLATE = rgb(182, 178, 170), rgb(116, 120, 130), rgb(88, 96, 112)
GREEN, LEAF, MOSS = rgb(86, 128, 84), rgb(104, 160, 82), rgb(132, 150, 90)
GLASS, WARM, FIRE = rgb(168, 212, 232), rgb(255, 214, 140), rgb(255, 150, 60)
CHAR, ASH = rgb(52, 48, 50), rgb(112, 106, 104)


class Tale(kit.Model):
    def __init__(self, name):
        super().__init__(name)
        self.shapes, self.spots, self.lights = {}, [], []
        self.quiet = 0
        self.rng = random.Random(name)

    def mat(self, key, color, surface="Wall", bevel=0.0, angle=35, solid=True):
        self.shapes[key] = {"color": color, "surface": surface, "solid": solid, "list": []}
        return super().mat(key, color, surface, bevel, angle)

    # --- writing down ---------------------------------------------------------------------------------
    def note(self, key, kind, center, x, y, size):
        """A part of `kind` (B block, C cylinder along x, W wedge, S ball) with its x and y axes."""
        if self.quiet or min(size) <= 0:
            return
        m = self.stack[-1]
        at = m @ Vector(center)
        x = (m.to_3x3() @ Vector(x)).normalized()
        y = (m.to_3x3() @ Vector(y)).normalized()
        z = x.cross(y).normalized()
        y = z.cross(x)
        q = Matrix((x, y, z)).transposed().to_quaternion()
        self.shapes[key]["list"].append((kind, at, [max(s, 0.05) for s in size], q))

    def around(self, key, pts, kind="B", shrink=1.0):
        lo = Vector([min(p[i] for p in pts) for i in range(3)])
        hi = Vector([max(p[i] for p in pts) for i in range(3)])
        self.note(key, kind, (lo + hi) / 2, (1, 0, 0), (0, 1, 0), [(hi - lo)[i] * shrink for i in range(3)])

    def hush(self):
        """`with m.hush():` draws detail that's in the mesh only."""
        model = self

        class Hush:
            def __enter__(self):
                model.quiet += 1

            def __exit__(self, *_):
                model.quiet -= 1

        return Hush()

    def triangle(self, key, a, b, c, thick):
        """Two wedges, for a triangular plate."""
        p = [Vector(a), Vector(b), Vector(c)]
        k = max(range(3), key=lambda i: (p[(i + 1) % 3] - p[i]).length)
        a, b, c = p[k], p[(k + 1) % 3], p[(k + 2) % 3]
        along = (b - a).normalized()
        f = a + along * (c - a).dot(along)
        up = c - f
        if up.length < 0.05:
            return
        for e in (a, b):
            back = f - e
            if back.length < 0.05:
                continue
            x = up.normalized().cross(back.normalized())
            self.note(key, "W", (e + c) / 2, x, up, (thick, up.length, back.length))

    # --- the shapes, drawn and written ------------------------------------------------------------------
    def box(self, key, at, size, turn=None, taper=1.0):
        t = turn.to_3x3() if turn else Matrix.Identity(3)
        w, h, d = size
        k = (1 + taper) / 2
        self.note(key, "B", Vector(at) + t @ Vector((0, h / 2, 0)), t @ Vector((1, 0, 0)), t @ Vector((0, 1, 0)), (w * k, h, d * k))
        super().box(key, at, size, turn, taper)

    def beam(self, key, a, b, w, h=None):
        a, b = Vector(a), Vector(b)
        d = (b - a).normalized()
        side = d.cross(Vector((0, 1, 0)))
        side = Vector((1, 0, 0)) if side.length < 1e-3 else side.normalized()
        self.note(key, "B", (a + b) / 2, side, side.cross(d), (w, h or w, (b - a).length))
        super().beam(key, a, b, w, h)

    def cyl(self, key, a, b, r, r2=None, seg=16):
        a, b = Vector(a), Vector(b)
        d = (b - a).normalized()
        mean = r if r2 is None else (r + r2) / 2
        self.note(key, "C", (a + b) / 2, d, d.orthogonal(), ((b - a).length, mean * 2, mean * 2))
        super().cyl(key, a, b, r, r2, seg)

    def slab(self, key, quad, thick):
        q = [Vector(p) for p in quad]
        u, v = q[1] - q[0], q[3] - q[0]
        if (q[2] - q[1] - v).length < 0.05 and abs(u.normalized().dot(v.normalized())) < 0.05:
            self.note(key, "B", sum(q, Vector()) / 4, u, v, (u.length, v.length, thick))
        else:
            self.triangle(key, q[0], q[1], q[2], thick)
            self.triangle(key, q[0], q[2], q[3], thick)
        with self.hush():
            super().slab(key, quad, thick)

    def prism(self, key, plan, lo, hi, axis="y"):
        def p(u, v, w):
            return Vector({"y": (u, w, v), "x": (w, v, u), "z": (u, v, w)}[axis])

        mid, n = (lo + hi) / 2, len(plan)
        if n <= 6:
            q = [p(u, v, mid) for u, v in plan]
            if n == 4 and abs((q[1] - q[0]).normalized().dot((q[3] - q[0]).normalized())) < 0.02 and (q[2] - q[1] - q[3] + q[0]).length < 0.05:
                self.note(key, "B", sum(q, Vector()) / 4, q[1] - q[0], q[3] - q[0], ((q[1] - q[0]).length, (q[3] - q[0]).length, hi - lo))
            else:
                for i in range(1, n - 1):
                    self.triangle(key, q[0], q[i], q[i + 1], hi - lo)
        else:
            us, vs = [u for u, _ in plan], [v for _, v in plan]
            c = ((min(us) + max(us)) / 2, (min(vs) + max(vs)) / 2)
            if abs((max(us) - min(us)) - (max(vs) - min(vs))) < 0.2:
                d = p(0, 0, 1) - p(0, 0, 0)
                self.note(key, "C", p(*c, mid), d, d.orthogonal(), (hi - lo, max(us) - min(us), max(us) - min(us)))
            else:
                self.around(key, [p(u, v, w) for u, v in plan for w in (lo, hi)])
        super().prism(key, plan, lo, hi, axis)

    def lathe(self, key, at, profile, seg=20, closed=True, flute=0.0):
        for (r0, y0), (r1, y1) in zip(profile, profile[1:]):
            r = (r0 + r1) / 2
            if abs(y1 - y0) > 0.06 and r > 0.03:
                self.note(key, "C", (at[0], at[1] + (y0 + y1) / 2, at[2]), (0, 1, 0), (1, 0, 0), (abs(y1 - y0), r * 2, r * 2))
        super().lathe(key, at, profile, seg, closed, flute)

    def tube(self, key, path, r, seg=8, loop=False):
        pts = [Vector(p) for p in path] + ([Vector(path[0])] if loop else [])
        step = max(1, len(pts) // 10)
        some = pts[::step] + ([pts[-1]] if (len(pts) - 1) % step else [])
        for a, b in zip(some, some[1:]):
            if (b - a).length > 0.05:
                d = b - a
                self.note(key, "C", (a + b) / 2, d, d.orthogonal(), (d.length, r * 2, r * 2))
        with self.hush():
            super().tube(key, path, r, seg, loop)

    def hexa(self, key, points):
        self.around(key, [Vector(p) for p in points])
        super().hexa(key, points)

    # --- more shapes ---------------------------------------------------------------------------------
    def ball(self, key, at, size, seg=14, rows=7):
        """A ball or an egg: `size` across each way. Its middle's at `at`."""
        w, h, d = (size,) * 3 if isinstance(size, (int, float)) else size
        self.note(key, "S", at, (1, 0, 0), (0, 1, 0), (min(w, h, d) if max(w, h, d) < 1.2 * min(w, h, d) else w, h, d))
        with self.at(move(*at) @ Matrix.Diagonal((w / 2, h / 2, d / 2, 1))), self.hush():
            super().lathe(key, (0, 0, 0), [(math.sin(math.pi * i / rows), -math.cos(math.pi * i / rows)) for i in range(rows + 1)], seg)

    def rock(self, key, at, size, seed=None, steps=4, yaw=None, sharp=0.0):
        """A rough block of rock, its foot at `at`; `sharp` (to 1) leans it to a broken peak."""
        rng = random.Random(seed if seed is not None else self.rng.random())
        w, h, d = size
        yaw = rng.uniform(0, 90) if yaw is None else yaw
        n = 9
        with self.at(move(*at) @ turn_y(yaw)):
            high = 0.99 if 0 < sharp < 0.5 else 0.94  # (one to stand on: right up to its top)
            self.note(key, "B", (0, h * high / 2, 0), (1, 0, 0), (0, 1, 0), (w * 0.86, h * high, d * 0.86))
            push = [rng.uniform(0.82 - 0.24 * sharp, 1.0) for _ in range(n)]
            sx, sz = rng.uniform(-0.3, 0.3) * sharp * w, rng.uniform(-0.3, 0.3) * sharp * d
            tip = [rng.uniform(-0.16, 0.1) * sharp for _ in range(n)]
            rings = []
            for k in range(steps + 1):
                t = k / steps
                shrink = 1 - (0.3 + 0.3 * sharp) * t ** (1.7 - 0.6 * sharp) - (0.2 - 0.08 * sharp if k == steps else 0)
                rings.append([(sx * t * t + math.cos(a) * w / 2 * 1.1 * push[i] * shrink * rng.uniform(0.94, 1),
                               h * (t + (rng.uniform(-0.05, 0.05) if 0 < k < steps else 0) + (tip[i] * t)),
                               sz * t * t + math.sin(a) * d / 2 * 1.1 * push[i] * shrink * rng.uniform(0.94, 1))
                              for i, a in enumerate(math.tau * (i + 0.5) / n for i in range(n))])
            with self.hush():
                self.loft(key, rings)

    # --- the story's -----------------------------------------------------------------------------------
    def spot(self, name, x, y, z, yaw=0.0):
        """Somewhere to stand someone or something; yaw 0 looks toward -Z."""
        m = self.stack[-1]
        p = m @ Vector((x, y, z))
        d = m.to_3x3() @ (turn_y(yaw).to_3x3() @ Vector((0, 0, -1)))
        self.spots.append((name, p, math.degrees(math.atan2(-d.x, -d.z))))

    def light(self, x, y, z, color=WARM, reach=24, bright=1.0, night=True):
        """A lamp that's really there: lit after dark, or always (indoors)."""
        self.lights.append((self.stack[-1] @ Vector((x, y, z)), color, reach, bright, night))

    # --- pieces of buildings -----------------------------------------------------------------------------
    def wall(self, key, a, b, y, h, t=0.8, holes=(), trim=None, glass=None, sill=None):
        """A straight wall from (x, z) to (x, z), `holes` = (middle along it, width, foot, height) left
        open; a hole that starts above the floor gets a frame (`trim`) and a pane (`glass`)."""
        a, b = Vector((a[0], 0, a[1])), Vector((b[0], 0, b[1]))
        long = (b - a).length
        yaw = math.degrees(math.atan2(-(b - a).z, (b - a).x))
        with self.at(move(a.x, y, a.z) @ turn_y(yaw)):
            x = 0.0
            for mid, w, foot, tall in sorted(holes):
                lo, hi = mid - w / 2, mid + w / 2
                if lo - x > 0.02:
                    self.box(key, ((x + lo) / 2, 0, 0), (lo - x, h, t))
                if foot > 0.02:
                    self.box(key, (mid, 0, 0), (w, foot, t))
                if h - foot - tall > 0.02:
                    self.box(key, (mid, foot + tall, 0), (w, h - foot - tall, t))
                if trim:
                    f = 0.35
                    for s in (-1, 1):
                        self.box(trim, (mid + s * (w / 2 - f / 2), foot, 0), (f, tall, t + 0.3))
                    self.box(trim, (mid, foot + tall - f, 0), (w - 2 * f, f, t + 0.3))
                    if foot > 0.02:
                        self.box(trim, (mid, foot, 0), (w - 2 * f, f, t + 0.6))
                        if glass:
                            self.box(glass, (mid, foot + f, 0), (w - 2 * f, tall - 2 * f, 0.12))
                            self.box(trim, (mid, foot + f, 0), (0.18, tall - 2 * f, 0.3))
                            if tall > 3:
                                for s in (-1, 1):
                                    self.box(trim, (mid + s * (w - 2 * f + 0.18) / 4, foot + tall * 0.55, 0), ((w - 2 * f - 0.18) / 2, 0.18, 0.3))
                x = hi
            if long - x > 0.02:
                self.box(key, ((x + long) / 2, 0, 0), (long - x, h, t))

    def gable(self, wall, roof, w, d, y, rise, over=1.4, thick=0.5, axis="x", t=0.8, ends=True):
        """A pitched roof over a w by d room whose ridge runs along `axis`, its walls' tops at y."""
        with self.at(turn_y(0 if axis == "x" else 90)):
            if axis != "x":
                w, d = d, w
            s = rise / (d / 2)
            lift = thick / 2 * math.sqrt(1 + s * s)
            for side in (-1, 1):
                lo, hi = y - over * s + lift, y + rise + lift
                self.slab(roof, [(-w / 2 - over, lo, side * (d / 2 + over)), (w / 2 + over, lo, side * (d / 2 + over)),
                                 (w / 2 + over, hi, 0), (-w / 2 - over, hi, 0)], thick)
            if ends:
                for side in (-1, 1):
                    x = side * (w / 2 - t / 2)
                    self.prism(wall, [(-d / 2, y), (d / 2, y), (0, y + rise)], x - t / 2, x + t / 2, "x")

    def planks(self, key, x0, z0, x1, z1, y, thick=0.4, wide=1.4, along="x"):
        """A floor of boards, its top at y; one part underfoot."""
        self.note(key, "B", ((x0 + x1) / 2, y - thick / 2, (z0 + z1) / 2), (1, 0, 0), (0, 1, 0), (x1 - x0, thick, z1 - z0))
        with self.hush():
            across = (z1 - z0) if along == "x" else (x1 - x0)
            n = max(1, round(across / wide))
            step = across / n
            for i in range(n):
                c = (i + 0.5) * step
                if along == "x":
                    self.box(key, ((x0 + x1) / 2, y - thick, z0 + c), (x1 - x0, thick, step - 0.06))
                else:
                    self.box(key, (x0 + c, y - thick, (z0 + z1) / 2), (step - 0.06, thick, z1 - z0))

    def stairs(self, key, a, b, wide, rail=None, risers=None):
        """Steps up from a to b (their front edges); a ramp's worth of treads."""
        a, b = Vector(a), Vector(b)
        rise = b.y - a.y
        n = risers or max(2, math.ceil(rise / 0.9))
        run = Vector((b.x - a.x, 0, b.z - a.z))
        yaw = math.degrees(math.atan2(-run.x, -run.z))
        step = run.length / n
        with self.at(move(*a) @ turn_y(yaw)):
            for i in range(n):
                self.box(key, (0, rise * (i + 1) / n - 0.35, -(i + 0.5) * step), (wide, 0.35, step + 0.12))
            slope = (0, rise, -run.length)
            if rail:
                for s in (-1, 1):
                    x = s * (wide / 2 + 0.12)
                    self.beam(rail, (x, -0.1, 0), (x, slope[1] - 0.1, slope[2]), 0.22, 0.8)
                    self.beam(rail, (x, 3, 0), (x, slope[1] + 3, slope[2]), 0.2, 0.2)
                    for k in range(0, n + 1, 3):
                        self.box(rail, (x, rise * k / n, -k * step), (0.2, 3, 0.2))

    def rail(self, key, path, high=3.0, every=4.0, bars=2, r=0.2):
        """A railing along a path of (x, y, z)."""
        pts = [Vector(p) for p in path]
        for a, b in zip(pts, pts[1:]):
            for k in range(1, bars + 1):
                up = Vector((0, high * k / bars, 0))
                self.beam(key, a + up, b + up, r, r)
            n = max(1, round((b - a).length / every))
            for i in range(n + 1):
                p = a.lerp(b, i / n)
                self.box(key, p, (r * 1.3, high + 0.1, r * 1.3))

    # --- furniture ----------------------------------------------------------------------------------------
    def table(self, key, at, size, legs=None):
        (x, y, z), (w, h, d) = at, size
        self.box(key, (x, y + h - 0.25, z), (w, 0.25, d))
        for sx in (-1, 1):
            for sz in (-1, 1):
                self.box(legs or key, (x + sx * (w / 2 - 0.25), y, z + sz * (d / 2 - 0.25)), (0.28, h - 0.25, 0.28))

    def chair(self, key, at, yaw=0, seat=None, high=4.0):
        """Someone sitting in it looks toward -Z."""
        with self.at(move(*at) @ turn_y(yaw)):
            for sx in (-1, 1):
                self.box(key, (sx * 0.72, 0, -0.72), (0.2, 1.7, 0.2))
                self.box(key, (sx * 0.72, 0, 0.78), (0.2, high, 0.2))
            self.box(seat or key, (0, 1.7, 0), (1.7, 0.22, 1.7))
            for k in range(2):
                self.box(key, (0, high - 0.55 - k * 0.85, 0.78), (1.24, 0.42, 0.14))

    def bed(self, key, cloth, sheet, at, yaw=0, long=6.6, wide=3.8):
        """Its head toward +Z."""
        with self.at(move(*at) @ turn_y(yaw)):
            self.box(key, (0, 0.5, 0), (wide, 0.5, long))
            for sx in (-1, 1):
                for sz in (-1, 1):
                    self.box(key, (sx * (wide / 2 - 0.2), 0, sz * (long / 2 - 0.2)), (0.4, 0.5, 0.4))
            self.box(key, (0, 0, long / 2 + 0.15), (wide + 0.2, 3.6, 0.3))
            self.box(sheet, (0, 1.0, 0), (wide - 0.15, 0.7, long - 0.1))
            self.box(cloth, (0, 1.62, -long * 0.14), (wide + 0.06, 0.18, long * 0.7))
            self.box(sheet, (0, 1.7, long / 2 - 0.9), (wide * 0.62, 0.36, 1.2))

    def shelf(self, key, at, size, rows=3, yaw=0, things=()):
        """Open shelves against a wall behind them (+Z); `things` = colors to stand books of on them."""
        (w, h, d) = size
        with self.at(move(*at) @ turn_y(yaw)):
            for s in (-1, 1):
                self.box(key, (s * (w / 2 - 0.1), 0, 0), (0.2, h, d))
            self.box(key, (0, 0, d / 2 - 0.06), (w - 0.4, h, 0.12))
            for r in range(rows + 1):
                self.box(key, (0, r * (h - 0.2) / rows, -0.06), (w - 0.4, 0.2, d - 0.12))
            if things:
                flat = {}
                for c in things:  # (books with square edges: there are hundreds)
                    flat[c] = c + "Book"
                    if flat[c] not in self.batches:
                        self.mat(flat[c], self.batches[c]["color"], "Trim")
                with self.hush():
                    for r in range(rows):
                        x = -w / 2 + 0.35
                        y = r * (h - 0.2) / rows + 0.2
                        room = (h - 0.2) / rows - 0.3
                        while x < w / 2 - 0.5:
                            t = self.rng.uniform(0.16, 0.34)
                            if self.rng.random() < 0.85:
                                self.box(flat[self.rng.choice(things)], (x + t / 2, y, 0.05), (t - 0.02, room * self.rng.uniform(0.62, 0.9), d * 0.6))
                            x += t
                for r in range(rows):
                    self.note(flat[things[r % len(things)]], "B", (0, r * (h - 0.2) / rows + 0.2 + (h - 0.2) / rows * 0.32, 0.05), (1, 0, 0), (0, 1, 0), (w - 0.8, (h - 0.2) / rows * 0.6, d * 0.6))

    def lantern(self, iron, glow, at, size=1.0, hang=False):
        x, y, z = at
        k = size
        if not hang:
            self.cyl(iron, (x, y, z), (x, y + 0.16 * k, z), 0.36 * k, seg=12)
        self.cyl(glow, (x, y + 0.16 * k, z), (x, y + 0.84 * k, z), 0.24 * k, seg=12)
        with self.hush():
            for i in range(4):
                a = math.tau * (i + 0.5) / 4
                self.beam(iron, (x + 0.31 * k * math.cos(a), y + 0.1 * k, z + 0.31 * k * math.sin(a)), (x + 0.31 * k * math.cos(a), y + 0.9 * k, z + 0.31 * k * math.sin(a)), 0.05 * k)
        self.cyl(iron, (x, y + 0.84 * k, z), (x, y + 1.08 * k, z), 0.36 * k, 0.14 * k, seg=12)
        self.tube(iron, [(x - 0.24 * k, y + 1.0 * k, z), (x - 0.2 * k, y + 1.38 * k, z), (x + 0.2 * k, y + 1.38 * k, z), (x + 0.24 * k, y + 1.0 * k, z)], 0.035 * k, 6)

    def crate(self, wood, dark, at, size=2.4, yaw=0):
        with self.at(move(*at) @ turn_y(yaw)):
            s = size
            self.box(wood, (0, 0.06, 0), (s - 0.16, s - 0.12, s - 0.16))
            with self.hush():
                for y in (0, s - 0.3):
                    for sz in (-1, 1):
                        self.box(dark, (0, y, sz * (s / 2 - 0.08)), (s, 0.3, 0.16))
                    for sx in (-1, 1):
                        self.box(dark, (sx * (s / 2 - 0.08), y, 0), (0.16, 0.3, s - 0.32))
                for sx in (-1, 1):
                    for sz in (-1, 1):
                        self.box(dark, (sx * (s / 2 - 0.1), 0.3, sz * (s / 2 - 0.1)), (0.24, s - 0.6, 0.24))

    def barrel(self, wood, hoop, at, r=1.1, h=2.8):
        self.lathe(wood, at, [(r * 0.82, 0), (r * 0.96, h * 0.25), (r, h * 0.5), (r * 0.96, h * 0.75), (r * 0.82, h)], 16)
        with self.hush():
            for y in (0.12, 0.34, 0.66, 0.88):
                k = 0.82 + 0.18 * math.sin(math.pi * y) + 0.02
                self.cyl(hoop, (at[0], at[1] + h * y - 0.08, at[2]), (at[0], at[1] + h * y + 0.08, at[2]), r * k, seg=16)

    def door(self, key, knob, at, size, yaw=0, open=0.0):
        """A door hung on its left side (seen from -Z), `open` degrees ajar."""
        w, h = size
        with self.at(move(*at) @ turn_y(yaw) @ move(-w / 2, 0, 0) @ turn_y(-open)):
            self.box(key, (w / 2, 0.05, 0), (w - 0.1, h - 0.1, 0.24))
            with self.hush():
                for y, tall in ((0.6, h * 0.34), (h * 0.5, h * 0.38)):
                    for s in (-1, 1):
                        self.box(key, (w / 2, y, s * 0.13), (w * 0.62, tall, 0.1))
                for s in (-1, 1):
                    self.cyl(knob, (w - 0.5, h * 0.45, s * 0.1), (w - 0.5, h * 0.45, s * 0.36), 0.14, seg=10)

    def sign(self, wood, face, at, size=(8, 3), yaw=0, high=4):
        """A board on two posts with a spot called Sign on its face for the words."""
        w, h = size
        with self.at(move(*at) @ turn_y(yaw)):
            for s in (-1, 1):
                self.box(wood, (s * (w / 2 - 0.4), 0, 0.3), (0.5, high + h, 0.4))
            self.box(wood, (0, high, 0), (w, h, 0.3))
            self.box(face, (0, high + 0.2, -0.18), (w - 0.4, h - 0.4, 0.12))
            self.spot("Sign", 0, high + h / 2, -0.26)


def split(root, most=19000):
    """Shares a mesh over Roblox's limit out among several, whole pieces at a time."""
    for obj in list(root.children):
        tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
        if tris <= most:
            continue
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bm.faces.ensure_lookup_table()
        seen, pieces = set(), []
        for f in bm.faces:
            if f.index in seen:
                continue
            todo, piece = [f], []
            seen.add(f.index)
            while todo:
                g = todo.pop()
                piece.append(g.index)
                for v in g.verts:
                    for o in v.link_faces:
                        if o.index not in seen:
                            seen.add(o.index)
                            todo.append(o)
            size = sum(len(bm.faces[i].verts) - 2 for i in piece)
            pieces.append((bm.faces[piece[0]].calc_center_median().x, size, piece))
        bm.free()
        pieces.sort(key=lambda p: p[0])
        groups, room = [[]], most
        for _, size, piece in pieces:
            if size > room and groups[-1]:
                groups.append([])
                room = most
            groups[-1].extend(piece)
            room -= size
        for k, group in enumerate(groups[1:], 2):
            copy = obj.copy()
            copy.data = obj.data.copy()
            copy.name = copy.data.name = f"{obj.name}{k}"
            root.users_collection[0].objects.link(copy)
            keep_only(copy.data, set(group))
        keep_only(obj.data, set(groups[0]))
        print(f"  {obj.name}: shared out among {len(groups)}")


def keep_only(mesh, faces):
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in faces], context="FACES")
    bm.to_mesh(mesh)
    bm.free()


# --- out ------------------------------------------------------------------------------------------------

def num(v):
    s = f"{v:.2f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def luau(models, filename, about):
    """src/server/Tales/<filename>Parts.luau: every model's parts, spots and lamps."""
    folder = os.path.join(ROOT, "src", "server", "Tales")
    os.makedirs(folder, exist_ok=True)
    out = ["--!strict", f"-- {about}", f"-- Written by art/blender/{filename.lower()}.py; change it there. How to read it: Server/Tales/Pieces.", "", "return {"]
    for m in models:
        out.append(f"\t{m.name} = {{")
        out.append("\t\tmats = {")
        count = 0
        for key, s in m.shapes.items():
            if not s["list"]:
                continue
            c = [round(v * 255) for v in s["color"]]
            rough, _, emit = kit.style.SURFACES[s["surface"]]
            kind = "neon" if emit > 0 else ("glass" if rough < 0.15 else "plain")
            words = []
            for shape, at, size, q in s["list"]:
                count += 1
                w = [shape, *(num(v) for v in at), *(num(v) for v in size)]
                if abs(q.w) < 0.99995:
                    w += [num4(v) for v in (q.x, q.y, q.z, q.w)]
                words.append(" ".join(w))
            out.append(f'\t\t\t{{ key = "{key}", color = {{ {c[0]}, {c[1]}, {c[2]} }}, kind = "{kind}", solid = {"true" if s["solid"] else "false"}, parts = "{";".join(words)}" }},')
        out.append("\t\t},")
        out.append("\t\tspots = {" + "".join(f' {{ "{n}", {num(p.x)}, {num(p.y)}, {num(p.z)}, {num(y)} }},' for n, p, y in m.spots) + " },")
        out.append("\t\tlights = {" + "".join(f" {{ {num(p.x)}, {num(p.y)}, {num(p.z)}, {round(c[0] * 255)}, {round(c[1] * 255)}, {round(c[2] * 255)}, {num(r)}, {num(b)}, {'true' if n else 'false'} }}," for p, c, r, b, n in m.lights) + " },")
        out.append("\t},")
        print(f"  {m.name}: {count} plain parts")
    out.append("}")
    text = "\n".join(out) + "\n"
    path = os.path.join(folder, f"{filename}Parts.luau")
    with open(path, "w", newline="\n") as f:
        f.write(text)
    print(f"{filename}Parts.luau: {len(text) // 1024} KB" + ("  WARNING: over the 200k limit" if len(text) > 195000 else ""))


def num4(v):
    s = f"{v:.4f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def shots(args):
    """What was asked for after `--`: the preview folder and which models, or None."""
    out = args[args.index("preview") + 1] if "preview" in args else None
    only = args[args.index("only") + 1].split(",") if "only" in args else None
    return out, only


def build(makers, filename, about, views=None):
    """Makes everything, previews what's asked for, and writes the bundle and the parts (unless only a
    few were made)."""
    kit.style.reset_scene()
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out, only = shots(args)
    models = [make() for make in makers if not only or make.__name__ in only]
    if out:
        os.makedirs(out, exist_ok=True)
    roots = [m.finish() for m in models]
    for r in roots:
        split(r)
    if out:
        for i, r in enumerate(roots):
            kit.place(r, i * 700, 0, 0)
        for i, r in enumerate(roots):
            for name, at, to, lens in (views or {}).get(r.name, [("a", (-30, 20, -40), (0, 5, 0), 34)]):
                kit.shoot(out, f"{r.name}_{name}", (at[0] + i * 700, at[1], at[2]), (to[0] + i * 700, to[1], to[2]), lens, (1000, 640))
        kit.reset(roots)
    if not only:
        kit.bundle(roots, filename)
        luau(models, filename, about)
    return models
