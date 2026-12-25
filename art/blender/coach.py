"""Coachwork (v0.11): the smooth road-vehicle builder behind vehicles.py.

Replaces car.py's cut-and-sculpt bodies. A body is lofted from curves (its top line, its plan and
its underside, all smooth), with real wheel wells, an open cabin with an interior, windows set into
their openings, and lamps, grilles and trim shaped to the skin they sit on.

Everything that lies on the body is made by projecting a flat outline onto it, raised in the middle
and sunk at its edges, so no two surfaces share a plane.

Conventions as style.py: studs, front = -Y (Roblox -Z), left = +X (Roblox -X), up = +Z, origin = the
Chassis center.
"""

import bisect
import math
import os
import sys
from types import SimpleNamespace

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import car  # noqa: E402
import style  # noqa: E402

rgb = style.rgb
CARBON = rgb(34, 35, 40)
DARK = rgb(28, 29, 33)
CLADDING = rgb(52, 54, 60)
CHROME = rgb(205, 210, 216)
SILVER = rgb(188, 192, 200)
GUNMETAL = rgb(78, 81, 90)
GOLD = rgb(206, 166, 82)
CLOTH = rgb(58, 57, 66)
LEATHER = rgb(150, 96, 62)
CREAM = rgb(214, 202, 180)
AMBER = rgb(255, 170, 60)



# ---- curves ---------------------------------------------------------------------------------

def curve(points):
    """A smooth line through [(t, value), ...] that never overshoots its points (monotone cubic)."""
    xs = [p[0] for p in points]
    ys = [p[1] for p in points]
    n = len(xs)
    h = [xs[i + 1] - xs[i] for i in range(n - 1)]
    s = [(ys[i + 1] - ys[i]) / h[i] for i in range(n - 1)]
    m = [s[0]] + [0.0] * (n - 2) + [s[-1]]
    for i in range(1, n - 1):
        if s[i - 1] * s[i] > 0:
            w1, w2 = 2 * h[i] + h[i - 1], h[i] + 2 * h[i - 1]
            m[i] = (w1 + w2) / (w1 / s[i - 1] + w2 / s[i])

    def at(t):
        if t <= xs[0]:
            return ys[0]
        if t >= xs[-1]:
            return ys[-1]
        i = min(bisect.bisect_right(xs, t) - 1, n - 2)
        u = (t - xs[i]) / h[i]
        return ((2 * u**3 - 3 * u**2 + 1) * ys[i] + (u**3 - 2 * u**2 + u) * h[i] * m[i]
                + (-2 * u**3 + 3 * u**2) * ys[i + 1] + (u**3 - u**2) * h[i] * m[i + 1])

    return at


def bell(t, middle, width):
    return math.exp(-(((t - middle) / width) ** 2))


def spow(c, e):
    return math.copysign(abs(c) ** e, c)


def rounded(points, radius, steps=5):
    """A closed 2D outline with its corners rounded off."""
    out = []
    n = len(points)
    for i in range(n):
        p, a, b = Vector(points[i]), Vector(points[i - 1]), Vector(points[(i + 1) % n])
        da, db = a - p, b - p
        r = min(radius, da.length * 0.45, db.length * 0.45)
        s, e = p + da.normalized() * r, p + db.normalized() * r
        for k in range(steps + 1):
            t = k / steps
            out.append(s * (1 - t) ** 2 + p * 2 * t * (1 - t) + e * t * t)
    return out


def resample(points, step, closed=True):
    """The outline (or path) with a point at least every `step`."""
    out = []
    n = len(points)
    for i in range(n if closed else n - 1):
        a, b = Vector(points[i]), Vector(points[(i + 1) % n])
        k = max(1, math.ceil((b - a).length / step))
        out.extend(a.lerp(b, j / k) for j in range(k))
    if not closed:
        out.append(Vector(points[-1]))
    return out


def ellipse(cx, cz, rx, rz, n=28, power=2.0):
    return [Vector((cx + rx * spow(math.cos(a), 2 / power), cz + rz * spow(math.sin(a), 2 / power)))
            for a in (k / n * math.tau for k in range(n))]


def mirror(points):
    return [Vector((-p[0], p[1])) for p in points]


# ---- the model ------------------------------------------------------------------------------

def start(name, width, height, length, cabin_height, ride_height, wheel_radius, cabin_length, cabin_offset,
          seat_drop=0.0, paint=None):
    d = car.dims(width, height, length, cabin_height, ride_height, wheel_radius, cabin_length, cabin_offset)
    d.name, d.length, d.seat_drop = name, length, seat_drop
    d.paint = paint or style.CAR_COLORS[0]
    d.coll = style.collection(name)
    d.root = bpy.data.objects.new(name, None)
    d.coll.objects.link(d.root)
    d.arch = wheel_radius + 0.3
    d.wheel_x -= 0.22  # (tucked in, flush with the body's sides)
    d.keep = set()

    def part(part_name, bm, mat, color=None, smooth=False, keep=False):
        # (materials are per car, so cars sharing a scene keep their own colors)
        tint = color or style.PALETTE.get(mat) or (1, 1, 1)
        key = f"{mat}_{name}_" + "".join(f"{round(c * 255):02x}" for c in tint)
        style.SURFACES[key] = style.SURFACES.get(mat, (0.5, 0.0, 0.0))
        obj = style.object_from_bmesh(part_name, bm, key, d.coll, parent=d.root,
                                      color=color or style.PALETTE.get(mat))
        if smooth:
            for poly in obj.data.polygons:
                poly.use_smooth = True
        if keep:
            obj["keep"] = part_name
        return obj

    d.part = part
    return d


def box(d, name, mat, size, center, color=None, width=0.06, rot=None, segments=2, keep=False):
    obj = d.part(name, style.box(size), mat, color=color, keep=keep)
    obj.location = center
    if rot is not None:
        obj.rotation_euler = rot
    style.polish(obj, width=width, segments=segments)
    return obj


# ---- the body -------------------------------------------------------------------------------

def rings_to_mesh(rings, cap=True):
    """Closed rings, front to back, as one skin; each end closed by shrinking its last ring."""
    bm = bmesh.new()

    def shrink(ring):
        mid = sum((Vector(p) for p in ring), Vector()) / len(ring)
        return [[mid.lerp(Vector(p), k) for p in ring] for k in (0.8, 0.55, 0.28)], mid

    first = last = None
    if cap:
        front, first = shrink(rings[0])
        back, last = shrink(rings[-1])
        rings = list(reversed(front)) + rings + back
    verts = [[bm.verts.new(p) for p in ring] for ring in rings]
    n = len(rings[0])
    for a, b in zip(verts, verts[1:]):
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((a[i], a[j], b[j], b[i]))
    if cap:
        for mid, ring in ((first, verts[0]), (last, verts[-1])):
            v = bm.verts.new(mid)
            for i in range(n):
                bm.faces.new((v, ring[i], ring[(i + 1) % n]))
    return solid(bm)


def solid(bm):
    """Triangles (so every copy of the skin bends the same way), wound to face out."""
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bm.calc_volume(signed=True) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.normal_update()
    return bm


def creased(points, corner=3):
    """A path through (x, z, radius, points along the straight up to it): each corner a small, even bend
    and everything between them straight, so panels read as panels."""
    n = len(points)
    P = [Vector(p[:2]) for p in points]
    out = [P[0]]
    last = P[0]
    for i in range(1, n):
        p, r, along = P[i], points[i][2], points[i][3]
        if i < n - 1:
            da, db = P[i - 1] - p, P[i + 1] - p
            k = min(r, da.length * 0.45, db.length * 0.45)
            s, e = p + da.normalized() * k, p + db.normalized() * k
        else:
            s = e = p
        out.extend(last.lerp(s, j / along) for j in range(1, along))
        if i < n - 1:
            out.extend(s * (1 - t) ** 2 + p * 2 * t * (1 - t) + e * t * t for t in (j / corner for j in range(corner + 1)))
        else:
            out.append(p)
        last = e
    return out


def body(d, top, half, bottom, crease=0.3, lean=(0.05, 0.09), shoulder=(0.2, 0.42), bow=(0.45, 0.3), fillet=0.2,
         hump=(0.0, 0.0), swell=(0.1, 0.12), crown=0.05, edge=0.14, stations=56, fender=0.75):
    """The lower body, as panels. `top`, `half`, `bottom`: the center line's height, half the width and
    the underside, each [(y, value), ...]. `crease`: the height of the line along the side, where it's
    widest (a number or [(y, z), ...]); `lean`: how far the side draws in below and above it.
    `shoulder` = (drop, inset): the bevel between the side and the hood. `hump` raises the fenders over
    the front and rear wheels, `swell` widens them, `fender` is how broad they are, `bow` curves the nose and tail in plan."""
    top, half, bottom = curve(top), curve(half), curve(bottom)
    line = curve(crease) if isinstance(crease, list) else (lambda y: crease)
    y0, y1 = -d.hy, d.hy
    d.top, d.half, d.bottom = top, half, bottom

    def section(y, inset, y_at):
        front, rear = bell(y, -d.wheel_y, 2.0), bell(y, d.wheel_y, 2.1)
        w = half(y) + swell[0] * front + swell[1] * rear
        zt, zb = top(y), bottom(y)
        zc = min(max(line(y), zb + 0.4), zt - shoulder[0] - 0.12)
        up = hump[0] * front + hump[1] * rear
        zs = zt - shoulder[0] + up
        ws = w - lean[1] * (zs - zc)
        path = creased([
            (0, zb, 0, 1), (w - 0.5, zb, 0.12, 3), (w - lean[0] * 2 - 0.06, zb + 0.24, 0.14, 2), (w, zc, 0.1, 4),
            (ws, zs, edge, 4), (ws - shoulder[1], zt + up * 0.96, edge, 3),
            (max(ws - shoulder[1] - fender, 0.6), zt + up * 0.25 + crown * 0.4, 0.3, 3), (0, zt + crown, 0, 4)])
        mid = (zt + zb) / 2
        right, left = [], []
        for q in path:
            x, z = q.x, q.y
            f = x / max(w, 0.01)
            if inset:  # (the ends' rounding: everything draws in toward the middle)
                x = max(0.0, x - inset * min(1.0, x))
                z += (mid - z) * min(1.0, inset / max(abs(mid - z), 0.05))
            bend = bow[0] * f**2.2 * max(0.0, 1 - (y_at - y0) / 5) ** 2 - bow[1] * f**2.2 * max(0.0, 1 - (y1 - y_at) / 5) ** 2
            right.append((x, y_at + bend, z))
            left.append((-x, y_at + bend, z))
        return right + list(reversed(left[1:-1]))

    rings = []
    turn = 5
    for i in range(turn):
        a = i / turn * math.pi / 2
        rings.append(section(y0, fillet * (1 - math.sin(a)), y0 + fillet * (1 - math.cos(a))))
    for i in range(stations + 1):
        y = y0 + fillet + (y1 - y0 - 2 * fillet) * i / stations
        rings.append(section(y, 0.0, y))
    for i in range(turn - 1, -1, -1):
        a = i / turn * math.pi / 2
        rings.append(section(y1, fillet * (1 - math.sin(a)), y1 - fillet * (1 - math.cos(a))))
    bm = rings_to_mesh(rings)
    d.body_bvh = BVHTree.FromBMesh(bm)
    d.hull = d.part("Hull", bm, "Paint", color=d.paint, smooth=True)
    return d.hull


def greenhouse(d, front, rear, half, roof, bow=(0.3, 0.2), fillet=0.26, crown=0.1, wall=0.17, levels=7, corner=0.26):
    """The cabin: `front` and `rear` [(z, y), ...] are the windshield's and the back window's lines and
    `half` [(z, half width), ...] the sides, up to `roof`. Four faces, the sides flat and the front and
    back bowed only a little (`bow`), meeting in tight corners: the pillars. Hollow, open underneath."""
    front, rear, half = curve(front), curve(rear), curve(half)
    z0 = min(d.top(front(d.hz)), d.top(rear(d.hz)), d.hz) - 0.45
    along, turn = 9, 4

    def ring(z, inset, level):
        yf, yr, w = front(z) + inset, rear(z) - inset, half(z) - inset
        r = max(0.05, min(corner - inset * 0.4, (yr - yf) * 0.2))

        def end(y, b, s):
            """Across the front (s = 1, from -x to +x) or the back (s = -1)."""
            at = lambda x: y + s * b * (x / w) ** 2  # noqa: E731
            pts = [Vector((x * s, at(x))) for x in (-(w - r) + 2 * (w - r) * i / along for i in range(along + 1))]
            a, c, e = pts[-1], Vector((w * s, at(w))), Vector((w * s, at(w) + s * r))
            return pts + [a * (1 - t) ** 2 + c * 2 * t * (1 - t) + e * t * t for t in (i / turn for i in range(1, turn + 1))]

        first, last = end(yf, bow[0], 1), end(yr, bow[1], -1)

        def lead(y, s):
            """The corner a side runs into: the back one at +x (s = 1), the front one at -x (s = -1)."""
            a, c, e = Vector((w * s, y(w) - s * r)), Vector((w * s, y(w))), Vector(((w - r) * s, y(w - r)))
            return [a * (1 - t) ** 2 + c * 2 * t * (1 - t) + e * t * t for t in (i / turn for i in range(turn))]

        back = lead(lambda x: yr - bow[1] * (x / w) ** 2, 1)
        fore = lead(lambda x: yf + bow[0] * (x / w) ** 2, -1)
        out = first + [first[-1].lerp(back[0], i / along) for i in range(1, along)] + back + last
        out += [last[-1].lerp(fore[0], i / along) for i in range(1, along)] + fore
        return [Vector((p.x, p.y, level)) for p in out]

    n = len(ring((z0 + roof) / 2, 0.0, 0.0))

    def shell(shrink, height):
        rings = [ring(z0 + (height - fillet - z0) * i / levels, shrink, z0 + (height - fillet - z0) * i / levels)
                 for i in range(levels + 1)]
        for i in range(1, 6):
            a = i / 5 * math.pi / 2
            z = height - fillet + fillet * math.sin(a)
            rings.append(ring(z, shrink + fillet * (1 - math.cos(a)), z))
        edge = rings[-1]
        mid = sum(edge, Vector()) / n
        for k in (0.9, 0.6, 0.3):
            rings.append([mid.lerp(p, k) + Vector((0, 0, crown * (1 - k * k))) for p in edge])
        return rings, mid + Vector((0, 0, crown))

    def skin(bm, rings, tip, flip):
        verts = [[bm.verts.new(p) for p in r] for r in rings]
        for a, b in zip(verts, verts[1:]):
            for i in range(n):
                j = (i + 1) % n
                f = (a[i], a[j], b[j], b[i])
                bm.faces.new(tuple(reversed(f)) if flip else f)
        v = bm.verts.new(tip)
        for i in range(n):
            f = (verts[-1][i], verts[-1][(i + 1) % n], v)
            bm.faces.new(tuple(reversed(f)) if flip else f)
        return verts[0]

    outer, tip = shell(0.0, roof)
    probe = bmesh.new()
    skin(probe, outer, tip, False)
    bmesh.ops.triangulate(probe, faces=probe.faces)
    d.cabin_bvh = BVHTree.FromBMesh(probe)
    probe.free()
    bm = bmesh.new()
    inner, inner_tip = shell(wall, roof - wall)
    a = skin(bm, outer, tip, False)
    b = skin(bm, inner, inner_tip, True)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((a[j], a[i], b[i], b[j]))
    bmesh.ops.triangulate(bm, faces=bm.faces)
    if bm.calc_volume(signed=True) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    d.greenhouse = d.part("Greenhouse", bm, "Paint", color=d.paint, smooth=True)
    d.gh = SimpleNamespace(front=front, rear=rear, half=half, roof=roof, z0=z0, wall=wall)
    d.cabin_top = roof + crown
    return d.greenhouse


# ---- laying things on the skin -----------------------------------------------------------------

FAR = 40.0


def hit(bvh, origin, direction):
    loc, normal, _, _ = bvh.ray_cast(Vector(origin), Vector(direction))
    if loc is None:
        return None
    if normal.dot(Vector(direction)) > 0:
        normal = -normal
    return loc, normal


def onto(d, view, target="body"):
    """Turns flat outline points into points on the skin. `view`: left/right take (y, z), front/rear
    (x, z), top (x, y). `target`: body, cabin or both (whichever's outermost)."""
    trees = {"body": [d.body_bvh], "cabin": [getattr(d, "cabin_bvh", None)],
             "both": [d.body_bvh, getattr(d, "cabin_bvh", None)]}[target]
    rays = {
        "left": lambda u, v: ((FAR, u, v), (-1, 0, 0)),
        "right": lambda u, v: ((-FAR, u, v), (1, 0, 0)),
        "front": lambda u, v: ((u, -FAR, v), (0, 1, 0)),
        "rear": lambda u, v: ((u, FAR, v), (0, -1, 0)),
        "top": lambda u, v: ((u, v, FAR), (0, 0, -1)),
    }[view]

    def at(u, v):
        origin, direction = rays(u, v)
        best = None
        for tree in trees:
            h = tree and hit(tree, origin, direction)
            if h and abs(h[1].dot(Vector(direction))) < 0.2:
                h = None  # the skin's turning away here: anything laid on it would smear
            if h and (best is None or (h[0] - Vector(origin)).length < (best[0] - Vector(origin)).length):
                best = h
        return best

    def safe(u, v, mid):
        """The point, or the nearest toward `mid` that's on the car at all."""
        def toward(t):
            return at(u + (mid[0] - u) * t, v + (mid[1] - v) * t)

        for k in range(25):
            h = toward(k / 24)
            if h:
                lo, hi = (k - 1) / 24, k / 24
                for _ in range(5 if k else 0):
                    m = (lo + hi) / 2
                    better = toward(m)
                    if better:
                        hi, h = m, better
                    else:
                        lo = m
                return h
        return Vector((0, 0, 0)), Vector((0, 0, 1))

    return safe


def face_out(bm):
    """Winds a sheet's faces to agree with the normals its points were raised along."""
    return bm


def sheet(d, name, mat, rows, normals, color=None, keep=False, closed=False):
    """A grid of points as a smooth sheet facing the way `normals` do."""
    bm = bmesh.new()
    verts = [[bm.verts.new(p) for p in row] for row in rows]
    w = len(rows[0])
    for j in range(len(rows) - 1):
        for i in range(w if closed else w - 1):
            i2 = (i + 1) % w
            quad = [verts[j][i], verts[j][i2], verts[j + 1][i2], verts[j + 1][i]]
            a, b, c = quad[0].co, quad[1].co, quad[2].co
            n = (b - a).cross(c - a) + (c - a).cross(quad[3].co - a)
            if n.length < 1e-9:
                continue
            if n.dot(normals[j][i]) < 0:
                quad.reverse()
            bm.faces.new(quad)
    if closed:  # the middle
        f = bm.faces.new(verts[-1])
        f.normal_update()
        if f.normal.dot(normals[-1][0]) < 0:
            f.normal_flip()
    return d.part(name, bm, mat, color=color, smooth=True, keep=keep)


PILLOW = ((1.0, 0.0), (0.985, 0.6), (0.95, 0.9), (0.85, 1.0), (0.65, 1.0), (0.4, 1.0), (0.2, 1.0), (0.02, 1.0))


def patch(d, name, mat, outline, view, target="body", h=0.06, sink=0.05, color=None, keep=False, dome=0.0, step=0.18,
          profile=PILLOW):
    """A raised panel (a lamp, a grille, a badge) of any rounded outline, its edge sunk into the skin."""
    at = onto(d, view, target)
    pts = resample(outline, step)
    mid = sum(pts, Vector((0, 0))) / len(pts)
    rows, normals = [], []
    for k, rise in profile:
        row, ns = [], []
        for p in pts:
            q = mid.lerp(p, k)
            loc, n = at(q[0], q[1], mid)
            row.append(loc + n * (-sink + (h + sink) * rise + dome * (1 - k * k)))
            ns.append(n)
        rows.append(row)
        normals.append(ns)
    return sheet(d, name, mat, rows, normals, color=color, keep=keep, closed=True)


def ribbon(d, name, mat, path, width, view, target="body", h=0.025, sink=0.03, color=None, keep=False, closed=False,
           step=0.3, across=((-1, 0.0), (-0.7, 1.0), (0.7, 1.0), (1, 0.0))):
    """A strip along a flat path: seams, moldings, light bars, stripes."""
    at = onto(d, view, target)
    pts = resample(path, step, closed)
    n = len(pts)
    mid = sum(pts, Vector((0, 0))) / n
    rows, normals = [], []
    for i, p in enumerate(pts):
        a = pts[i - 1] if (closed or i > 0) else p
        b = pts[(i + 1) % n] if (closed or i < n - 1) else p
        t = (b - a).normalized()
        side = Vector((-t.y, t.x))
        end = not closed and i in (0, n - 1)
        w = width(i / max(n - 1, 1)) if callable(width) else width
        # (the same width on the skin wherever it slopes away from the view)
        iu, iv, iw = {"left": (1, 2, 0), "right": (1, 2, 0), "front": (0, 2, 1), "rear": (0, 2, 1), "top": (0, 1, 2)}[view]
        nm = at(p[0], p[1], mid)[1]
        lean = (nm[iu] * side.x + nm[iv] * side.y) / max(abs(nm[iw]), 0.15)
        w /= min(math.sqrt(1 + lean * lean), 3.5)
        row, ns = [], []
        for u, rise in across:
            q = p + side * (u * w / 2)
            loc, nn = at(q[0], q[1], mid)
            row.append(loc + nn * (-sink + (h + sink) * (0.0 if end else rise)))
            ns.append(nn)
        rows.append(row)
        normals.append(ns)
    if closed:
        rows.append(rows[0])
        normals.append(normals[0])
    return sheet(d, name, mat, rows, normals, color=color, keep=keep)


def field(d, name, mat, low, high, view, target="body", h=0.03, sink=0.03, color=None, keep=False, across=8, step=0.25):
    """A broad panel between two flat paths of the same number of points: liveries, cladding."""
    at = onto(d, view, target)
    length = max(sum((Vector(b) - Vector(a)).length for a, b in zip(line, line[1:])) for line in (low, high))
    count = max(4, math.ceil(length / step))

    def along(line, t):
        s = t * (len(line) - 1)
        i = min(int(s), len(line) - 2)
        return Vector(line[i]).lerp(Vector(line[i + 1]), s - i)

    mid = (along(low, 0.5) + along(high, 0.5)) / 2
    ts = [0.0, 0.004] + [i / count for i in range(1, count)] + [0.996, 1.0]
    vs = [0.0, 0.02] + [i / across for i in range(1, across)] + [0.98, 1.0]
    rows, normals = [], []
    for j, v in enumerate(vs):
        row, ns = [], []
        for i, t in enumerate(ts):
            q = along(low, t).lerp(along(high, t), v)
            loc, n = at(q[0], q[1], mid)
            edge = i in (0, len(ts) - 1) or j in (0, len(vs) - 1)
            row.append(loc + n * (-sink if edge else h))
            ns.append(n)
        rows.append(row)
        normals.append(ns)
    return sheet(d, name, mat, rows, normals, color=color, keep=keep)


# ---- cutting ----------------------------------------------------------------------------------

def volume(obj):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    v = bm.calc_volume()
    bm.free()
    return v


def cut(obj, cutters):
    """Takes the cutters out of `obj` now, one at a time, checking each cut left a sound solid."""
    for c in cutters:
        before, size = obj.data.copy(), volume(obj)
        for solver in ("MANIFOLD", "EXACT", "FLOAT"):
            mod = obj.modifiers.new("Cut", "BOOLEAN")
            mod.operation, mod.object = "DIFFERENCE", c
            try:
                mod.solver = solver
            except TypeError:
                obj.modifiers.remove(mod)
                continue
            mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
            obj.modifiers.clear()
            obj.data = mesh
            after = volume(obj)
            if size * 0.4 < after < size * 1.001:
                break
            obj.data = before.copy()
        else:
            print(f"  WARNING {obj.name}: a cut failed")
        bpy.data.objects.remove(c, do_unlink=True)
    while len(obj.data.materials) > 1:
        obj.data.materials.pop()


def prism(d, outline, view, near, far):
    """A solid with a flat outline, running from `near` to `far` along the view's axis."""
    bm = bmesh.new()

    def place(p, depth):
        return {"side": (depth, p[0], p[1]), "end": (p[0], depth, p[1]), "top": (p[0], p[1], depth)}[view]

    a = [bm.verts.new(place(p, near)) for p in outline]
    b = [bm.verts.new(place(p, far)) for p in outline]
    bm.faces.new(a)
    bm.faces.new(list(reversed(b)))
    n = len(outline)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((a[i], b[i], b[j], a[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bm.calc_volume(signed=True) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    return d.part("Cutter", bm, "Dark")


def grow(outline, by):
    """The outline moved outward (`by` > 0) or inward."""
    n = len(outline)
    pts = [Vector(p) for p in outline]
    area = sum(pts[i].x * pts[(i + 1) % n].y - pts[(i + 1) % n].x * pts[i].y for i in range(n))
    s = 1 if area > 0 else -1
    out = []
    for i in range(n):
        t = pts[(i + 1) % n] - pts[i - 1]
        if t.length < 1e-6:
            out.append(pts[i])
            continue
        t.normalize()
        out.append(pts[i] + Vector((t.y, -t.x)) * by * s)
    return out


def windows(d, sides, front, rear, gasket=0.1, glass_in=0.05):
    """Cuts the openings and sets the glass in them. `sides`: outlines (y, z), one per pane, for both
    sides; `front` and `rear`: outlines (x, z), or None."""
    cutters, panes = [], []

    def pane(outline, view, axis, near, far):
        cutters.append(prism(d, outline, axis, near, far))
        at = onto(d, view, "cabin")
        big = resample(grow(outline, 0.05), 0.3)
        mid = sum(big, Vector((0, 0))) / len(big)
        rows, normals = [], []
        for k in (1.0, 0.85, 0.65, 0.4, 0.2, 0.02):
            row, ns = [], []
            for p in big:
                q = mid.lerp(p, k)
                loc, n = at(q[0], q[1], mid)
                row.append(loc - n * glass_in)
                ns.append(n)
            rows.append(row)
            normals.append(ns)
        panes.append(sheet(d, "Pane", "Glass", rows, normals, closed=True))
        ribbon(d, "Gasket", "Dark", grow(outline, gasket / 2 - 0.02), gasket, view, "cabin", h=0.03, sink=0.05,
               color=DARK, closed=True, step=0.25)

    for outline in sides:
        pane(outline, "left", "side", 0.2, 12)
        pane(outline, "right", "side", -0.2, -12)
    mid = (d.gh.front(d.gh.roof) + d.gh.rear(d.gh.roof)) / 2
    if front:
        pane(front, "front", "end", mid, -30)
    if rear:
        for outline in (rear if isinstance(rear[0], list) else [rear]):
            pane(outline, "rear", "end", mid, 30)
    cut(d.greenhouse, cutters)
    return panes


def tub(d, floor, front, back, margin=0.45, color=CLOTH, steps=10):
    """Opens the body under the cabin and lines it, so the interior shows through the glass."""
    z_top = d.hz + 6
    w = d.gh.half(d.hz) - margin
    outline = rounded([(-w, front), (w, front), (w, back), (-w, back)], 0.5)
    cut(d.hull, [prism(d, outline, "top", floor, z_top)])
    inner = grow(outline, -0.04)
    bm = bmesh.new()
    low = [bm.verts.new((p.x, p.y, floor + 0.04)) for p in inner]
    high = []
    for p in inner:
        h = hit(d.body_bvh, (p.x, p.y, FAR), (0, 0, -1))
        high.append(bm.verts.new((p.x, p.y, (h[0].z if h else d.hz) - 0.03)))
    n = len(inner)
    mid = Vector((0, (front + back) / 2, 0))
    for i in range(n):
        j = (i + 1) % n
        quad = [low[i], low[j], high[j], high[i]]
        nrm = (quad[1].co - quad[0].co).cross(quad[3].co - quad[0].co)
        if nrm.dot(mid - quad[0].co) < 0:
            quad.reverse()
        bm.faces.new(quad)
    f = bm.faces.new(low)
    f.normal_update()
    if f.normal.z < 0:
        f.normal_flip()
    d.part("Tub", bm, "Interior", color=color)
    d.floor = floor


# ---- wheels and their arches --------------------------------------------------------------------

def arches(d, lip=0.17, rise=0.06, mat="Paint", color=None, depth=1.95, reach=None, spread=1.0):
    """Cuts the four wheel wells, lines them, and puts a rolled lip round each."""
    r = d.arch
    cutters = []
    for wy in (-d.wheel_y, d.wheel_y):
        for sx in (1, -1):
            x_in, x_out = sx * (d.hx - depth), sx * (d.hx + 3)
            cutters.append(d.part("Cutter", style.cylinder_x(r, abs(x_out - x_in), ((x_in + x_out) / 2, wy, d.wheel_z), 48), "Dark"))
            # the well: a dark drum, open to the outside
            bm = bmesh.new()
            n = 32
            at = [(math.cos(k / n * math.tau), math.sin(k / n * math.tau)) for k in range(n)]
            rr = r - 0.03

            def edge(c, s):
                side = onto(d, "left" if sx > 0 else "right")
                loc, _ = side(wy + c * rr, max(d.wheel_z + s * rr, -d.hz - 0.2), (wy, d.wheel_z + rr * 0.6))
                return sx * max(abs(loc.x) - 0.05, abs(x_in) + 0.2)

            back = [bm.verts.new((x_in + sx * 0.03, wy + c * rr, d.wheel_z + s * rr)) for c, s in at]
            front = [bm.verts.new((edge(c, s), wy + c * rr, d.wheel_z + s * rr)) for c, s in at]
            low = max(d.bottom(wy - r), d.bottom(wy + r)) + 0.12  # nothing hangs below the body
            for i in range(n):
                j = (i + 1) % n
                if back[i].co.z < low or back[j].co.z < low:
                    continue
                quad = [back[i], back[j], front[j], front[i]]
                nrm = (quad[1].co - quad[0].co).cross(quad[3].co - quad[0].co)
                if nrm.dot(Vector((0, wy, d.wheel_z)) - Vector((0, quad[0].co.y, quad[0].co.z))) < 0:
                    quad.reverse()
                bm.faces.new(quad)
            up = [v for v in back if v.co.z >= low]
            f = bm.faces.new(up)
            f.normal_update()
            if f.normal.x * sx < 0:
                f.normal_flip()
            d.part("Well", bm, "Dark", color=DARK)
            if rise:
                view = "left" if sx > 0 else "right"
                start_a, end_a = arch_span(d, wy, r)
                path = [Vector((wy + math.cos(a) * (r + lip * 0.42), d.wheel_z + math.sin(a) * (r + lip * 0.42)))
                        for a in (start_a + (end_a - start_a) * k / 30 for k in range(31))]
                ribbon(d, "ArchLip", mat, path, lip, view, h=rise, sink=0.06, color=color or d.paint, step=0.2,
                       across=((-1, 0.0), (-0.92, 1.0), (0.3, 1.0), (0.75, 0.6), (1, 0.0)))
    cut(d.hull, cutters)


def arch_span(d, wy, r):
    """The angles between which the arch is above the sill."""
    low = max(d.bottom(wy - r), d.bottom(wy + r)) + 0.12
    s = max(-0.99, min(0.99, (low - d.wheel_z) / r))
    a = math.asin(s)
    return a, math.pi - a


def lathe(profile, out, segments=40):
    """[(x, radius), ...] spun round the axle, from the back over the outside to the front; out = which
    side faces away from the car. (Blender draws both sides of a face and Roblox only the front one, so
    faces wound the wrong way don't show up in previews.)"""
    rings = [[(out * x, r * math.cos(t), r * math.sin(t)) for t in (k / segments * math.tau for k in range(segments))]
             for x, r in profile]
    bm = bmesh.new()
    verts = [[bm.verts.new(p) for p in ring] for ring in rings]
    for a, b in zip(verts, verts[1:]):
        for i in range(segments):
            j = (i + 1) % segments
            f = (a[i], a[j], b[j], b[i])
            bm.faces.new(f if out > 0 else tuple(reversed(f)))
    return bm


def merge(into, bm, matrix=None):
    mesh = bpy.data.meshes.new("tmp")
    if matrix is not None:
        bm.transform(matrix)
    bm.to_mesh(mesh)
    bm.free()
    into.from_mesh(mesh)
    bpy.data.meshes.remove(mesh)


def spoke(sections, corner=0.3):
    """One spoke up +Z from [(radius, x, width, thickness), ...]; x is how far out its face sits."""
    rings = []
    for r, x, w, t in sections:
        c = min(w, t) * corner
        rings.append([(x, -w / 2 + c, r), (x, w / 2 - c, r), (x - c, w / 2, r), (x - t, w / 2, r),
                      (x - t, -w / 2, r), (x - c, -w / 2, r)])
    bm = bmesh.new()
    verts = [[bm.verts.new(p) for p in ring] for ring in rings]
    for a, b in zip(verts, verts[1:]):
        for i in range(6):
            j = (i + 1) % 6
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(verts[0])
    bm.faces.new(list(reversed(verts[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


# every rim fits a 1.5-stud wheel, its face at x = 0 (the tire's outer wall), +X outward
RIM_R = 1.5


def rim(kind):
    """(bright metal, dark metal) of one rim, facing +X."""
    R = RIM_R
    metal, dark = bmesh.new(), bmesh.new()
    merge(metal, lathe([(-0.16, 0.665 * R), (-0.05, 0.69 * R), (0.03, 0.735 * R), (0.065, 0.725 * R), (0.055, 0.695 * R),
                        (-0.06, 0.665 * R), (-0.5, 0.64 * R)], 1))
    merge(dark, lathe([(-0.42, 0.655 * R), (-0.42, 0.02 * R)], 1))  # the brake, behind the spokes
    merge(dark, lathe([(-0.36, 0.5 * R), (-0.33, 0.49 * R), (-0.33, 0.2 * R)], 1))
    cap_r = 0.13

    def turn(k, n, extra=0.0):
        return Matrix.Rotation((k + extra) / n * math.tau, 4, "X")

    def star(n, sections, extra=0.0, lean=0.0):
        for k in range(n):
            bm = spoke(sections)
            if lean:
                for v in bm.verts:
                    r = v.co.z
                    v.co.y += lean * (r / R - 0.15) ** 1.3 if r / R > 0.15 else 0
                    v.co.z = math.sqrt(max(r * r - v.co.y**2, 0.01)) if r / R > 0.3 else r  # (still inside the lip)
            merge(metal, bm, turn(k, n, extra))

    def twin(n, gap, sections):
        for k in range(n):
            for s in (-1, 1):
                bm = spoke(sections)
                for v in bm.verts:
                    v.co.y += s * gap * (v.co.z / R)
                merge(metal, bm, turn(k, n))

    if kind == "twin":  # five pairs
        twin(5, 0.16, [(0.1 * R, 0.0, 0.22, 0.2), (0.4 * R, -0.02, 0.15, 0.18), (0.69 * R, 0.0, 0.17, 0.2)])
    elif kind == "steel":  # a pressed steel wheel with round holes
        merge(metal, lathe([(-0.1, 0.67 * R), (-0.16, 0.6 * R), (-0.14, 0.5 * R), (-0.04, 0.42 * R), (0.0, 0.34 * R),
                            (-0.03, 0.26 * R), (-0.03, 0.03 * R)], 1))
        for k in range(10):
            merge(dark, style.cylinder_x(0.085, 0.05, (-0.115, 0, 0.545 * R), 14), turn(k, 10))
        cap_r = 0.2
    elif kind == "star":  # five broad blades
        star(5, [(0.08 * R, 0.02, 0.36, 0.24), (0.38 * R, -0.04, 0.3, 0.2), (0.69 * R, 0.0, 0.46, 0.2)])
    elif kind == "multi":  # fourteen fine spokes
        star(14, [(0.1 * R, 0.03, 0.1, 0.2), (0.45 * R, -0.05, 0.085, 0.16), (0.69 * R, 0.0, 0.11, 0.2)])
        cap_r = 0.17
    elif kind == "swirl":  # seven leaning blades
        star(7, [(0.08 * R, 0.02, 0.26, 0.22), (0.4 * R, -0.05, 0.2, 0.18), (0.69 * R, 0.0, 0.34, 0.2)], lean=0.55)
    elif kind == "blade":  # six machined blades with a slot down each
        star(6, [(0.08 * R, 0.0, 0.34, 0.22), (0.4 * R, -0.02, 0.24, 0.2), (0.69 * R, 0.0, 0.3, 0.2)])
        for k in range(6):
            merge(dark, style.box((0.04, 0.07, 0.36 * R), (0.0, 0, 0.44 * R)), turn(k, 6))
    elif kind == "dish":  # a deep polished bowl
        merge(metal, lathe([(-0.05, 0.665 * R), (-0.2, 0.6 * R), (-0.3, 0.45 * R), (-0.32, 0.3 * R), (-0.2, 0.22 * R),
                            (-0.12, 0.14 * R), (-0.12, 0.02 * R)], 1))
        for k in range(20):
            merge(dark, style.cylinder_x(0.032, 0.06, (-0.18, 0, 0.62 * R), 8), turn(k, 20))
        cap_r = 0.16
    elif kind == "mesh":  # crossed wires
        for lean in (0.38, -0.38):
            star(10, [(0.1 * R, 0.0, 0.1, 0.12), (0.4 * R, -0.03, 0.08, 0.12), (0.69 * R, 0.0, 0.1, 0.14)], lean=lean)
        cap_r = 0.18
    elif kind == "turbine":  # a jet engine's fan
        star(18, [(0.12 * R, 0.02, 0.12, 0.1), (0.4 * R, -0.02, 0.2, 0.08), (0.69 * R, 0.0, 0.25, 0.1)], lean=0.7)
        merge(metal, lathe([(-0.02, 0.24 * R), (0.08, 0.2 * R), (0.13, 0.12 * R), (0.17, 0.02 * R)], 1))
        cap_r = 0.0
    elif kind == "vault":  # a bank vault's door: a bolted plate and a three-armed handwheel
        merge(metal, lathe([(-0.04, 0.665 * R), (-0.03, 0.6 * R), (-0.03, 0.55 * R), (-0.1, 0.53 * R), (-0.1, 0.02 * R)], 1))
        for k in range(12):
            merge(dark, style.cylinder_x(0.045, 0.07, (0.0, 0, 0.605 * R), 10), turn(k, 12))
        ring = [Vector((0.06, 0.34 * R * math.cos(a), 0.34 * R * math.sin(a))) for a in (k / 28 * math.tau for k in range(28))]
        merge(dark, torus(ring, 0.045))
        for k in range(3):
            merge(dark, style.box((0.08, 0.09, 0.4 * R), (0.05, 0, 0.2 * R)), turn(k, 3))
        cap_r = 0.15
    elif kind == "crown":  # a crown's points, all the way round
        star(8, [(0.12 * R, 0.03, 0.16, 0.2), (0.36 * R, 0.0, 0.34, 0.18), (0.52 * R, -0.02, 0.1, 0.16), (0.69 * R, 0.0, 0.08, 0.18)])
        for k in range(8):
            bm = bmesh.new()
            bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.075, matrix=Matrix.Translation((0.03, 0, 0.57 * R)))
            merge(metal, bm, turn(k, 8, 0.5))
        merge(metal, torus([Vector((0.0, 0.57 * R * math.cos(a), 0.57 * R * math.sin(a)))
                            for a in (k / 32 * math.tau for k in range(32))], 0.03))
        cap_r = 0.17
    if cap_r:
        merge(metal, lathe([(-0.06, cap_r * 1.1), (0.05, cap_r), (0.085, cap_r * 0.8), (0.1, 0.01)], 1, 20))
        if kind not in ("vault", "mesh"):
            for k in range(5):
                merge(dark, style.cylinder_x(0.03, 0.08, (0.04, 0, cap_r + 0.055), 8), turn(k, 5, 0.5))
    return metal, dark


def torus(path, radius, segments=8):
    """A round wire along a closed path."""
    rings = []
    n = len(path)
    for i, p in enumerate(path):
        t = (path[(i + 1) % n] - path[i - 1]).normalized()
        up = Vector((1, 0, 0)) if abs(t.x) < 0.9 else Vector((0, 0, 1))
        u = t.cross(up).normalized()
        v = t.cross(u).normalized()
        rings.append([p + (u * math.cos(k / segments * math.tau) + v * math.sin(k / segments * math.tau)) * radius
                      for k in range(segments)])
    return style.loft(rings, wrap=True)


def tire(r, width, out):
    """Solid right through: a rounded sidewall, a bead the rim sits in, the barrel behind it and a closed
    back, so there's nothing to see through between the spokes."""
    w = width / 2
    s = r / 1.5
    side = [(w - 0.26 * s, 0.745 * r), (w * 0.95, 0.75 * r), (w, 0.79 * r), (w, 0.86 * r), (w * 0.95, 0.94 * r), (w * 0.8, r)]
    tread = [(0.24 * s, r), (0.22 * s, r - 0.05), (0.14 * s, r - 0.05), (0.12 * s, r),
             (-0.12 * s, r), (-0.14 * s, r - 0.05), (-0.22 * s, r - 0.05), (-0.24 * s, r)]
    profile = [(-w * 0.55, 0.69 * r), *side, *tread, *[(-x, y) for x, y in reversed(side)], (-w * 0.78, 0.02 * r)]
    return lathe(list(reversed(profile)), out)


# how far inside the tire's outer wall a rim's face sits, so nothing on it stands out past the rubber
RIM_IN = 0.2


def wheels(d, kind, color, width=1.5):
    """A tire, a rim and its dark parts per corner, their origins at the hub so they spin and steer."""
    r = d.wheel_radius
    k = r / RIM_R
    for fy, fname in ((-1, "F"), (1, "R")):
        for sx, sname in ((1, "L"), (-1, "R")):
            center = Vector((sx * d.wheel_x, fy * d.wheel_y, d.wheel_z))
            rubber = d.part(f"Wheel{fname}{sname}", tire(r, width, sx), "Tire", keep=True, smooth=True)
            rubber.location = center
            sharpen(rubber, 40)
            metal, dark = rim(kind)
            for name, bm, mat, tint in ((f"Hubcap{fname}{sname}", metal, "Hubcap", color), (f"HubcapNut{fname}{sname}", dark, "Dark", DARK)):
                # turned to face out, not mirrored, so leaning spokes keep their winding
                m = Matrix.Translation((sx * (width / 2 - RIM_IN * k), 0, 0)) @ (Matrix.Rotation(math.pi, 4, "Z") if sx < 0 else Matrix()) @ Matrix.Scale(k, 4)
                bm.transform(m)
                obj = d.part(name, bm, mat, color=tint, keep=True, smooth=True)
                obj.location = center
                sharpen(obj, 32)


def sharpen(obj, angle):
    """Smooth, but for edges sharper than `angle`."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    for e in bm.edges:
        e.smooth = not (len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(angle))
    bm.to_mesh(obj.data)
    bm.free()


# ---- the cabin's insides ---------------------------------------------------------------------------

def bucket(d, x, y, seat_top, color, tall=2.35, lean=14, wide=1.5):
    """A shaped seat: cushion, side bolsters, back and headrest."""
    deep = min(0.42, seat_top - d.floor)  # (a low car's seats rest on its floor, not through it)
    box(d, "Seat", "Seats", (wide, 1.7, deep), (x, y, seat_top - deep / 2), color=color, width=min(0.16, deep * 0.4), segments=3)
    tilt = math.radians(lean)

    def up(h, back=0.0):
        return (0, y + 0.8 + math.sin(tilt) * h + back, seat_top - 0.1 + math.cos(tilt) * h)

    px, py, pz = up(tall / 2)
    box(d, "SeatBack", "Seats", (wide - 0.1, 0.4, tall), (x, py, pz), color=color, width=0.16, segments=3, rot=(-tilt, 0, 0))
    for s in (1, -1):
        box(d, "Bolster", "Seats", (0.22, 0.56, tall * 0.62), (x + s * (wide / 2 - 0.1), py - 0.12, pz - 0.2), color=color,
            width=0.1, segments=3, rot=(-tilt, 0, 0))
    _, hy_, hz_ = up(tall + 0.28)
    box(d, "Headrest", "Seats", (wide * 0.56, 0.32, 0.44), (x, hy_, hz_), color=color, width=0.13, segments=3, rot=(-tilt, 0, 0))


def cockpit(d, dash_y, dash_z, seat_x=1.1, seat_y=None, color=CLOTH, rear=None, rear_wide=None, wheel_r=0.52):
    """Dash, screen, steering wheel, console and seats. The seats are where CarFactory's are."""
    y = d.cabin_offset - 0.5 if seat_y is None else seat_y
    seat_top = d.hz - 1.1 - d.seat_drop
    w = d.gh.half(d.hz) * 2 - 1.7
    box(d, "Dash", "Interior", (w, 1.0, 0.55), (0, dash_y, dash_z), color=DARK, width=0.18, segments=3)
    box(d, "DashTop", "Interior", (1.4, 0.7, 0.24), (seat_x, dash_y + 0.1, dash_z + 0.32), color=DARK, width=0.1, segments=3)
    box(d, "Screen", "Screen", (1.0, 0.08, 0.5), (0, dash_y + 0.54, dash_z + 0.16), color=rgb(60, 92, 120), width=0.03)
    box(d, "Console", "Interior", (0.56, 2.7, seat_top + 0.15 - max(d.floor, seat_top - 0.35)),
        (0, y - 0.3, (seat_top + 0.15 + max(d.floor, seat_top - 0.35)) / 2), color=DARK, width=0.1, segments=3)
    for x in (seat_x, -seat_x):
        bucket(d, x, y, seat_top, color)
    if rear is not None:
        bw = rear_wide or w
        box(d, "Bench", "Seats", (bw, 1.6, 0.42), (0, rear, seat_top - 0.1), color=color, width=0.16, segments=3)
        box(d, "BenchBack", "Seats", (bw, 0.42, 2.0), (0, rear + 1.0, seat_top + 0.9), color=color, width=0.16, segments=3,
            rot=(math.radians(-14), 0, 0))
    hub = Vector((seat_x, dash_y + 0.95, dash_z + 0.18))
    u, v = Vector((1, 0, 0)), Vector((0, math.sin(0.42), math.cos(0.42)))
    ring = [hub + (u * math.cos(a) + v * math.sin(a)) * wheel_r for a in (k / 24 * math.tau for k in range(24))]
    d.part("SteeringWheel", torus(ring, 0.065), "Dark", color=DARK, smooth=True)
    box(d, "SteeringHub", "Dark", (0.34, 0.12, 0.26), hub, color=DARK, width=0.05, rot=(-0.42, 0, 0))
    for a in (0, math.pi, -math.pi / 2):
        d.part("SteeringArm", style.tube([hub, hub + (u * math.cos(a) + v * math.sin(a)) * wheel_r], 0.045, 6), "Dark", color=DARK)
    d.part("Column", style.tube([hub, hub + Vector((0, -0.7, -0.1))], 0.09, 8), "Dark", color=DARK)


# ---- trim ------------------------------------------------------------------------------------------

def seams(d, paths, width=0.055, view="both", target="body"):
    """Panel gaps: thin dark lines. `view` both = the same on the left and right sides."""
    for path in paths:
        for v in (("left", "right") if view == "both" else (view,)):
            ribbon(d, "Seam", "Dark", path, width, v, target, h=0.016, sink=0.02, color=DARK, step=0.22,
                   across=((-1, 0.0), (0, 1.0), (1, 0.0)))


def handles(d, spots, color=CHROME, mat="Chrome", long=0.75):
    for y, z in spots:
        for v in ("left", "right"):
            patch(d, "Handle", mat, rounded([(y - long / 2, z - 0.07), (y + long / 2, z - 0.07), (y + long / 2, z + 0.07),
                                              (y - long / 2, z + 0.07)], 0.07), v, h=0.1, sink=0.04, color=color, step=0.1)


def mirrors(d, y, z, reach=0.5, size=(0.62, 0.42, 0.46), color=None):
    for sx in (1, -1):
        base = onto(d, "left" if sx > 0 else "right", "both")(y, z, (y + 0.4, z - 0.3))[0]
        x = abs(base.x)
        d.part("MirrorArm", style.tube([(sx * (x - 0.15), y + 0.05, z - 0.08), (sx * (x + reach * 0.7), y, z)], 0.07, 8), "Dark", color=DARK)
        shell = box(d, "Mirror", "Paint" if color is None else "Cladding", size, (sx * (x + reach + size[0] * 0.2), y, z + 0.06), color=color or d.paint,
                    width=0.17, segments=4, rot=(0, 0, math.radians(sx * 10)))
        glass = box(d, "MirrorGlass", "Chrome", (size[0] * 0.74, 0.05, size[2] * 0.66),
                    (sx * (x + reach + size[0] * 0.2) - sx * 0.035, y + size[1] / 2 + 0.005, z + 0.06), color=SILVER, width=0.02,
                    rot=(0, 0, math.radians(sx * 10)))
        del shell, glass


def plates(d, front_z, rear_z, front=True, out=0.0):
    """Flat plates in a frame, standing just clear of the skin behind them (`out`:
    and of a bumper on it, in front)."""
    for view, z, s in (("front", front_z, -1), ("rear", rear_z, 1)):
        if view == "front" and not front:
            continue
        at = onto(d, view)
        ys = [at(x, zz, (0, z))[0].y * s for x in (-0.9, 0, 0.9) for zz in (z - 0.22, z + 0.22)]
        y = (max(ys) + (out if view == "front" else 0)) * s
        box(d, "PlateFrame", "Dark", (1.94, 0.2, 0.58), (0, y - s * 0.04, z), color=DARK, width=0.04)
        box(d, "Plate", "Plate", (1.76, 0.06, 0.42), (0, y + s * 0.065, z), width=0.02)


def badge(d, z, radius, view="front", color=CHROME):
    """A flat round badge, proud of whatever's behind it."""
    s = -1 if view == "front" else 1
    y = onto(d, view)(0, z, (0, z + 0.1))[0].y
    style.polish(d.part("Badge", style.cylinder_y(radius, 0.24, (0, y + s * 0.04, z), 28), "Chrome", color=color), width=0.03, segments=2)
    style.polish(d.part("BadgeFace", style.cylinder_y(radius * 0.68, 0.08, (0, y + s * 0.16, z), 24), "Dark", color=DARK), width=0.015, segments=1)


def exhausts(d, spots, radius=0.2, y=None):
    for x, z in spots:
        yy = d.hy if y is None else y
        bm = bmesh.new()
        pipe = [(-0.5, radius), (0.12, radius), (0.14, radius * 0.93), (0.12, radius * 0.82), (-0.3, radius * 0.8), (-0.3, 0.01)]
        merge(bm, lathe(pipe, 1, 20))
        bm.transform(Matrix.Translation((x, yy, z)) @ Matrix.Rotation(math.pi / 2, 4, "Z"))
        d.part("Exhaust", bm, "Chrome", color=CHROME, smooth=True)
        d.part("Bore", style.cylinder_y(radius * 0.8, 0.04, (x, yy + 0.02, z), 20), "Dark", color=DARK)


# ---- finishing ---------------------------------------------------------------------------------------

def finish(d):
    """Bakes everything, joins the paint into Body and the rest by color, and names the parts
    <Car>_<Part>. Lamps, glass, wheels and liveries stay apart (they were made with keep)."""
    bpy.context.view_layer.update()
    meshes = [o for o in d.coll.objects if o.type == "MESH"]
    style.apply_modifiers(meshes)
    for obj in (d.hull, d.greenhouse):
        if obj:
            tidy(obj)
    groups, kept = {}, []
    for obj in list(d.coll.objects):
        if obj.type != "MESH":
            continue
        bpy.context.view_layer.objects.active = obj
        if obj.get("keep"):
            kept.append(obj)
            continue
        groups.setdefault(obj.data.materials[0].name, []).append(obj)
    used = {}
    for key, objs in sorted(groups.items()):
        # one part per color: Body is the paint, a second dark or chrome gets a number
        base = {"Paint": "Body", "Glass": "Windows"}.get(key.split("_")[0], key.split("_")[0])
        used[base] = used.get(base, 0) + 1
        name = base if used[base] == 1 else f"{base}{used[base]}"
        obj = car.join(objs[0], objs[1:])
        obj.name = obj.data.name = name
        kept.append(obj)
    named = {}
    for obj in kept:
        named.setdefault(obj.get("keep") or obj.name, []).append(obj)
    for name, objs in named.items():
        obj = car.join(objs[0], objs[1:])
        name = name.split(".")[0]
        obj.name = obj.data.name = f"{d.name}_{name}"
        while len(obj.data.materials) > 1:
            obj.data.materials.pop()
    total = 0
    for obj in d.coll.objects:
        if obj.type == "MESH":
            tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
            total += tris
            if tris > 19500:
                print(f"  WARNING {obj.name}: {tris} tris")
    print(d.name, total, "tris:", sorted(o.name.split("_", 1)[1] for o in d.coll.objects if o.type == "MESH"))
    return d.root


def tidy(obj):
    """After cutting: drop slivers, and keep the cut edges crisp while the skin stays smooth."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.004)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=0.002)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        e.smooth = not (len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(38))
    bm.to_mesh(obj.data)
    bm.free()
