"""Trees, bushes, rocks and grass, remade (the first ones: nature.py): same names, sizes and part names, so
they stand where the old ones do. There are thousands of these on the map, so each is one clean skin with
nothing hidden inside it, and lighter than, or about as light as, the one it replaces.

    blender --background --python art/blender/greenery.py                      (writes Greenery.fbx)
    blender --background --python art/blender/greenery.py -- preview <folder> [only bush,rock_a]
"""

import math
import os
import random
import sys

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import finekit  # noqa: E402
import kit  # noqa: E402
from finekit import Fine, rgb  # noqa: E402

LEAVES, SHADE, PINE, PINE_SHADE = rgb(96, 168, 84), rgb(70, 130, 70), rgb(58, 128, 84), rgb(40, 98, 68)
TRUNK, ROCK, MOSS = rgb(116, 84, 62), rgb(152, 154, 162), rgb(114, 154, 82)


def prop(name, seed, **colors):
    m = Fine(name, None, seed)
    for key, color in colors.items():
        m.mat(key, color, "Accent" if key != "Rock" else "Concrete", angle=180 if key != "Rock" else 40)
    return m


def sphere(sub):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
    bm.verts.ensure_lookup_table()
    out = [v.co.copy() for v in bm.verts], [tuple(v.index for v in f.verts) for f in bm.faces]
    bm.free()
    return out


def crown(m, at, balls, sub=4, stretch=1.0, floor=None, split=0.0, leaves=26, size=1.0, light="Leaves", dark="LeavesShade"):
    """A mass of foliage: one skin drawn over several balls (x, y, z, radius) round its middle, lighter
    above and darker below, with loose leaves standing off it. `stretch` makes it taller."""
    rng = m.rng
    dirs, faces = sphere(sub)
    turn = Matrix.Rotation(rng.uniform(0, math.tau), 3, "Y")
    pts = []
    for d in dirs:
        d = turn @ d
        reach = []
        for x, y, z, r in balls:
            c = Vector((x, y, z))
            b = d.dot(c)
            gap = b * b - c.dot(c) + r * r
            if gap > 0:
                reach.append(b + math.sqrt(gap))
        top = max(reach)
        r = sum(q * math.exp((q - top) * 7) for q in reach) / sum(math.exp((q - top) * 7) for q in reach)
        p = d * r
        pts.append(Vector((at[0] + p.x, at[1] + p.y * stretch, at[2] + p.z)))
        if floor is not None:
            pts[-1].y = max(pts[-1].y, floor)
    lo, hi = min(p.y for p in pts), max(p.y for p in pts)
    ripple = [rng.uniform(0, math.tau) for _ in range(3)]
    tone = []
    for p in pts:  # above 0: the light side; the line between wanders round the crown
        ang = math.atan2(p.z - at[2], p.x - at[0])
        wave = sum(math.sin(ang * k + ripple[i]) for i, k in enumerate((3, 5, 8))) * 0.04
        tone.append((p.y - lo) / (hi - lo) + (p - Vector(at)).normalized().y * 0.15 + wave - 0.4 - split)
    up, down = [], []

    def between(i, j):
        """Where the line crosses an edge."""
        key = (min(i, j), max(i, j))
        if key not in seam:
            seam[key] = len(pts)
            i, j = key
            pts.append(pts[i].lerp(pts[j], tone[i] / (tone[i] - tone[j])))
        return seam[key]

    seam = {}
    for f in faces:
        a, b, c = (pts[i] for i in f)
        mid, n = (a + b + c) / 3, (b - a).cross(c - a)
        if n.dot(mid - Vector(at)) < 0:
            f, n = f[::-1], -n
        if n.length < 1e-7 or (floor is not None and max(a.y, b.y, c.y) < floor + 0.02):
            continue
        n.normalize()
        light_ones = [tone[i] > 0 for i in f]
        if all(light_ones) or not any(light_ones):
            (up if light_ones[0] else down).append((f, mid, n))
            continue
        k = next(i for i in range(3) if light_ones.count(light_ones[i]) == 1)  # the corner on its own
        i, j, l = f[k], f[(k + 1) % 3], f[(k + 2) % 3]
        p, q = between(i, j), between(i, l)
        lone, pair = (up, down) if light_ones[k] else (down, up)
        lone.append(((i, p, q), mid, n))
        pair.append(((p, j, l), mid, n))
        pair.append(((p, l, q), mid, n))
    for key, some in ((light, up), (dark, down)):
        used = {}
        for f, _, _ in some:
            for i in f:
                used.setdefault(i, len(used))
        m.add(key, [pts[i] for i in used], [tuple(used[i] for i in f) for f, _, _ in some], closed=False)
    for i in range(leaves):  # loose leaves, a few of them the other color
        some, key = (up, light) if rng.random() < 0.65 or not down else (down, dark)
        if rng.random() < 0.2:
            key = dark if key == light else light
        _, mid, n = rng.choice(some)
        side = n.cross(Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))).normalized()
        tip = (n * 0.4 + side.cross(n) * 0.8 + Vector((0, 0.15, 0))).normalized()
        s = size * rng.uniform(0.75, 1.2)
        root = mid - n * 0.08 * s
        q = [root, root + tip * 0.5 * s + side * 0.27 * s, root + tip * s, root + tip * 0.5 * s - side * 0.27 * s]
        if floor is None or min(p.y for p in q) > floor:
            over = side.cross(tip) * 0.03 * s
            m.sheet(key, [p + over for p in q], tuple(over))
            m.sheet(key, [p - over for p in q], tuple(-over))


def trunk(m, path, radii, seg=9, roots=5, flare=1.5):
    """A trunk along a path, swelling into roots at its foot."""
    rng, phase = m.rng, m.rng.uniform(0, math.tau)
    rings = []
    for k, (p, r) in enumerate(zip(path, radii)):
        ring = []
        for i in range(seg):
            a = math.tau * i / seg
            out = 1 + (flare - 1) * max(0, math.cos(a * roots + phase)) * (1.0 if k == 0 else 0.35 if k == 1 else 0) + rng.uniform(-0.04, 0.04)
            ring.append((p[0] + r * out * math.cos(a), p[1], p[2] + r * out * math.sin(a)))
        rings.append(ring)
    m.loft("Trunk", rings)


def branch(m, path, r0, r1, seg=6):
    pts = [Vector(p) for p in path]
    rings = []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        u = d.orthogonal().normalized()
        v = d.cross(u)
        r = r0 + (r1 - r0) * i / (len(pts) - 1)
        rings.append([p + (u * math.cos(t) + v * math.sin(t)) * r for t in (math.tau * k / seg for k in range(seg))])
    m.loft("Trunk", rings)


def tree_round():
    m = prop("TreeRound", 5, Trunk=TRUNK, Leaves=LEAVES, LeavesShade=SHADE)
    trunk(m, [(0, 0, 0), (0.05, 0.9, 0), (0.15, 3.2, 0.1), (0.0, 6.2, 0.25), (-0.3, 9.6, 0.1)], [1.55, 1.12, 0.92, 0.82, 0.55], 10)
    branch(m, [(0.05, 5.4, 0.2), (1.7, 7.2, 0.5), (3.2, 9.6, 0.7)], 0.48, 0.24)
    branch(m, [(0.0, 6.4, 0.2), (-1.5, 7.9, -0.8), (-3.0, 9.8, -1.6)], 0.44, 0.22)
    branch(m, [(-0.05, 6.8, 0.2), (0.3, 8.0, 1.4), (0.6, 9.8, 2.7)], 0.4, 0.2)
    crown(m, (0, 13.9, 0), [(0, 0.4, 0, 5.2), (3.3, 0.3, 1.0, 3.6), (-3.1, 0.6, -1.4, 3.7), (0.9, -0.2, 3.4, 3.5), (-1.7, 0.2, 3.0, 3.1),
                            (1.5, 0.2, -3.4, 3.5), (0.5, 3.7, 0.3, 3.4), (-1.9, 2.6, 0.9, 2.9), (2.2, 2.6, -1.2, 2.8), (0, -2.6, 0, 3.0)], 4, 0.98, None, 0.0, 60, 1.25)
    return m


def tree_tall():
    m = prop("TreeTall", 6, Trunk=TRUNK, Leaves=LEAVES, LeavesShade=SHADE)
    trunk(m, [(0, 0, 0), (0.03, 0.7, 0), (0.05, 3.5, 0.05), (0, 7.6, 0)], [0.95, 0.72, 0.6, 0.42], 9)
    branch(m, [(0, 4.4, 0), (0.9, 5.8, 0.4), (1.7, 7.6, 0.8)], 0.3, 0.16)
    branch(m, [(0, 4.9, 0), (-0.8, 6.2, -0.5), (-1.6, 7.8, -1.0)], 0.28, 0.15)
    crown(m, (0, 15.6, 0), [(0, -1.4, 0, 4.0), (1.7, -1.3, 0.9, 3.0), (-1.7, -1.6, -0.7, 3.1), (0.4, -1.1, -1.9, 2.9), (-0.6, -0.6, 1.9, 2.9),
                            (0.3, 1.2, 0.2, 3.3), (-0.9, 1.7, -0.6, 2.5), (0.9, 1.6, 0.8, 2.4), (0, 3.5, 0, 2.2), (0.1, 4.8, 0, 1.1)], 4, 1.86, None, -0.06, 56, 1.15)
    return m


def tree_pine():
    m = prop("TreePine", 7, Trunk=TRUNK, Leaves=PINE, LeavesShade=PINE_SHADE)
    trunk(m, [(0, 0, 0), (0, 0.8, 0), (0, 5.4, 0)], [1.05, 0.72, 0.55], 9)
    rng = m.rng
    tiers = [(3.6, 7.0, 4.6), (6.6, 6.1, 4.4), (9.5, 5.1, 4.2), (12.3, 4.1, 4.0), (15.0, 3.0, 3.8), (17.6, 1.9, 4.0)]
    for t, (y, r, h) in enumerate(tiers):
        n = 9 if t < 4 else 7
        spin, key = rng.uniform(0, 1), "LeavesShade" if t % 2 == 0 else "Leaves"
        reach = [r * rng.uniform(0.9, 1.06) for _ in range(n)]
        rows = []
        for up, wide, notch in ((0.0, 1.0, 0.70), (0.30, 0.66, 0.9), (0.66, 0.30, 1.0)):
            row = []
            for k in range(2 * n):
                a = math.tau * (k + spin) / (2 * n)
                tip = k % 2 == 0
                q = (reach[k // 2] if tip else r * notch) * wide
                lift = up * h + (0.55 if not tip and up == 0 else 0) + (-0.35 if tip and up == 0 else 0)
                row.append((q * math.cos(a), y + lift, q * math.sin(a)))
            rows.append(row)
        under = [(0.42 * r * math.cos(math.tau * (k + spin) / (2 * n)), y + 0.95, 0.42 * r * math.sin(math.tau * (k + spin) / (2 * n))) for k in range(2 * n)]
        pts = under + [p for row in rows for p in row] + [(0, y + h, 0), (0, y + 1.0, 0)]
        s, faces = 2 * n, []
        for j in range(3):
            faces += [(j * s + i, j * s + (i + 1) % s, (j + 1) * s + (i + 1) % s, (j + 1) * s + i) for i in range(s)]
        faces += [(3 * s + i, 3 * s + (i + 1) % s, 4 * s) for i in range(s)] + [((i + 1) % s, i, 4 * s + 1) for i in range(s)]
        m.batches[key]["angle"] = 62
        m.add(key, pts, faces)
    return m


def bush():
    m = prop("Bush", 8, Leaves=rgb(110, 176, 92), LeavesShade=SHADE, Flowers=rgb(252, 246, 236))
    crown(m, (0.2, 2.1, 0.1), [(0, 0.2, 0, 2.6), (2.2, -0.2, 0.7, 2.1), (-2.3, -0.3, 0.5, 2.1), (0.7, -0.2, -2.0, 2.0), (-0.9, -0.2, 1.8, 2.0), (0.4, 0.9, 0.3, 1.9), (-1.4, 0.0, -1.5, 1.8)],
          4, 1.0, 0.0, -0.02, 34, 1.0)
    skin = [v.co for v in m.batches["Leaves"]["bm"].verts if v.co.z > 2.2]
    for i in range(14):  # five-petaled flowers on the light side
        p = m.rng.choice(skin)
        at = Vector((-p.x, p.z, p.y))
        n = (at - Vector((0.2, 1.2, 0.1))).normalized()
        u = n.orthogonal().normalized()
        v = n.cross(u)
        c, r = at + n * 0.1, m.rng.uniform(0.38, 0.52)
        ring = [c + (u * math.cos(math.tau * k / 10) + v * math.sin(math.tau * k / 10)) * r * (1 if k % 2 else 0.5) + n * (0.08 if k % 2 else 0) for k in range(10)]
        for k in range(10):
            m.sheet("Flowers", [c, ring[k], ring[(k + 1) % 10]], tuple(n))
    return m


def boulder(m, at, size, cuts=13, seed=1, mossy=True):
    """A stone cut to clean facets by planes, its edges worn soft, with moss lying on its top."""
    rng = random.Random(seed)
    w, h, d = size
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=2.6)
    for i in range(cuts):
        a = math.tau * (i * 0.382 + rng.uniform(-0.06, 0.06))
        tilt = rng.uniform(-0.15, 0.95) if i < cuts - 2 else rng.uniform(1.15, 1.45)
        n = Vector((math.cos(a) * math.cos(tilt), math.sin(a) * math.cos(tilt), math.sin(tilt)))
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        cut = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=n * rng.uniform(0.84, 1.0), plane_no=n, clear_outer=True, dist=0.001)
        edges = [e for e in cut["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
        if edges:
            bmesh.ops.contextual_create(bm, geom=edges)
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    cut = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0, 0, -0.45), plane_no=(0, 0, -1), clear_outer=True, dist=0.001)
    bmesh.ops.contextual_create(bm, geom=[e for e in cut["geom_cut"] if isinstance(e, bmesh.types.BMEdge)])
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.09)
    lo, hi = [min(v.co[i] for v in bm.verts) for i in range(3)], [max(v.co[i] for v in bm.verts) for i in range(3)]
    for v in bm.verts:  # Blender's axes here: x, depth, up
        v.co = Vector(((v.co.x - (lo[0] + hi[0]) / 2) / (hi[0] - lo[0]) * w, (v.co.y - (lo[1] + hi[1]) / 2) / (hi[1] - lo[1]) * d, (v.co.z - lo[2]) / (hi[2] - lo[2]) * h))
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(6), verts=bm.verts, edges=bm.edges)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    cap = None
    if mossy:  # the faces that look up, as one sheet: lifted in the middle, its rim drawn in unevenly
        cap = bm.copy()
        bmesh.ops.delete(cap, geom=[f for f in cap.faces if f.normal.z < 0.55 or f.calc_center_median().z < h * 0.45], context="FACES")
        bmesh.ops.triangulate(cap, faces=cap.faces)
        bmesh.ops.subdivide_edges(cap, edges=cap.edges, cuts=2, use_grid_fill=True)
        cap.normal_update()
        rim = {v for v in cap.verts if v.is_boundary}
        pull = {}
        for v in rim:
            inner = [e.other_vert(v).co for e in v.link_edges if e.other_vert(v) not in rim] or [e.other_vert(v).co for e in v.link_edges]
            pull[v] = v.co.lerp(sum(inner, Vector()) / len(inner), rng.uniform(0.2, 0.75))
        lift = {v: v.co + v.normal * h * rng.uniform(0.045, 0.075) for v in cap.verts if v not in rim}
        for v, co in {**pull, **lift}.items():
            v.co = co
        for v in rim:
            v.co -= v.normal * 0.015 * h
    upper = [e for e in bm.edges if min(v.co.z for v in e.verts) > 0.01 or abs(e.verts[0].co.z - e.verts[1].co.z) > 0.01]
    bmesh.ops.bevel(bm, geom=upper, offset=0.055 * min(w, h, d), offset_type="OFFSET", segments=1, profile=0.5, affect="EDGES", clamp_overlap=True)
    x, y, z = at
    swap = lambda v: (x - v.x, y + v.z, z + v.y)  # noqa: E731
    bm.verts.index_update()
    m.add("Rock", [swap(v.co) for v in bm.verts], [tuple(v.index for v in f.verts) for f in bm.faces if not (f.normal.z < -0.9 and f.calc_center_median().z < 0.02)], closed=False)
    bm.free()
    if cap:
        cap.verts.index_update()
        m.add("Moss", [swap(v.co) for v in cap.verts], [tuple(v.index for v in f.verts) for f in cap.faces], closed=False)
        cap.free()


def rock(name, seed, main, others):
    m = prop(name, seed, Rock=ROCK, Moss=MOSS)
    boulder(m, (0, 0, 0), main, 14, seed)
    for i, (at, size) in enumerate(others):
        boulder(m, at, size, 10, seed + 7 * (i + 1), False)
    return m


def rock_a():
    return rock("RockA", 21, (5.6, 3.7, 5.2), [((-3.2, 0, 0.9), (2.4, 1.7, 2.3))])


def rock_b():
    return rock("RockB", 34, (6.6, 2.9, 6.0), [((-3.6, 0, -1.0), (2.6, 1.5, 2.8)), ((2.7, 0, -2.7), (1.6, 0.9, 1.5))])


def rock_c():
    return rock("RockC", 58, (4.8, 4.0, 4.4), [((2.3, 0, 1.6), (1.6, 1.2, 1.5))])


def grass_tuft():
    """Blades that arch out from one root, paler at their ends."""
    m = prop("GrassTuft", 9, Blades=rgb(118, 184, 88), BladesTip=rgb(172, 212, 106))
    rng = m.rng
    for i in range(13):
        a = math.tau * i / 13 + rng.uniform(-0.25, 0.25)
        out, h, w = (rng.uniform(1.2, 1.9), rng.uniform(1.5, 2.2), 0.12) if i % 3 else (rng.uniform(0.4, 0.8), rng.uniform(2.4, 2.9), 0.14)
        d = Vector((math.cos(a), 0, math.sin(a)))
        side, foot = Vector((-d.z, 0, d.x)), rng.uniform(0.1, 0.42)
        mid = lambda t: d * (foot + out * t ** 1.8) + Vector((0, h * (1 - (1 - t) ** 1.7) * (1 - 0.12 * t * t), 0))  # noqa: E731
        ts, ws = (0, 0.32, 0.62, 1.0), (0.8, 1.0, 0.75, 0.0)
        rows = [(mid(t) - side * w * k, mid(t) + side * w * k) for t, k in zip(ts, ws)]
        for j in range(3):
            key = "BladesTip" if j == 2 else "Blades"
            (p0, q0), (p1, q1) = rows[j], rows[j + 1]
            pts = [p0, q0, q1, p1] if j < 2 else [p0, q0, p1]
            face = (q0 - p0).cross(p1 - p0)
            m.sheet(key, pts, tuple(face))
            m.sheet(key, [p - face.normalized() * 0.02 for p in pts], tuple(-face))
    return m


VIEWS = {n: [("a", (-a * 0.5, a * 0.42, -a), (0, y, 0), 38)] for n, a, y in
         (("TreeRound", 42, 10), ("TreePine", 42, 10.5), ("TreeTall", 46, 12.5), ("Bush", 17, 2.2), ("RockA", 15, 1.5), ("RockB", 16, 1.2), ("RockC", 14, 1.6), ("GrassTuft", 8, 1.1))}

if __name__ == "__main__":
    finekit.build([tree_pine, tree_round, tree_tall, bush, rock_a, rock_b, rock_c, grass_tuft], "Greenery", VIEWS)
