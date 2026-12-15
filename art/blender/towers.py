"""Syndicate City's skyscrapers: eight designs, each in a small-lot and a whole-block size.

Built on building.py's kit and placed by src/tools/Towers.luau. Two rules keep them clean:
- Nothing is laid over a window. Every bay of every floor is one pane of glass between its own
  mullions, and the panes that light up at night (building.LIT_GROUPS) are simply some of those, so
  the lit rooms always line up with the windows and no two faces share a plane (no flicker).
- `Core` is a plain solid inside the glass. It's the only part that collides, so a tower is solid
  right through, and setbacks don't leave invisible walls in the air.

Plans are lists of (x, y) corners, counter-clockwise from above, so walls can turn any way.

    blender --background --python art/blender/towers.py            # export every tower as FBX and JSON
    blender --background --python art/blender/towers.py -- preview # and render them to art/preview
"""

import importlib
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import building  # noqa: E402

importlib.reload(building)
style = building.style
rgb = building.rgb
B = building.BUILDINGS
Building = building.Building
UP = Vector((0, 0, 1))

FH = 12.0  # floor to floor
GOLD = rgb(206, 164, 88)
COPPER = rgb(98, 164, 144)
BRONZE = rgb(92, 82, 78)
CORE = rgb(150, 138, 118)
GRASS = rgb(112, 164, 82)
LEAF = rgb(86, 146, 78)
BLUE = rgb(62, 98, 132)
TEAL = rgb(56, 108, 120)
SMOKE = rgb(66, 76, 98)
SKY = rgb(86, 130, 160)


# --- plans ----------------------------------------------------------------------------------


def rect(w, d, ox=0.0, oy=0.0, chamfer=0.0):
    hw, hd, c = w / 2, d / 2, chamfer
    if c <= 0:
        pts = [(-hw, -hd), (hw, -hd), (hw, hd), (-hw, hd)]
    else:
        pts = [(-hw + c, -hd), (hw - c, -hd), (hw, -hd + c), (hw, hd - c), (hw - c, hd), (-hw + c, hd), (-hw, hd - c), (-hw, -hd + c)]
    return [(x + ox, y + oy) for x, y in pts]


def circle(r, n):
    # an edge, not a corner, faces the street
    return [(r * math.sin(math.tau * (i - 0.5) / n), -r * math.cos(math.tau * (i - 0.5) / n)) for i in range(n)]


def turned(pts, angle):
    c, s = math.cos(angle), math.sin(angle)
    return [(x * c - y * s, x * s + y * c) for x, y in pts]


def edges(pts):
    """(start, end, tangent, outward normal, length) of each wall."""
    out = []
    for i, a in enumerate(pts):
        a, b = Vector((*a, 0)), Vector((*pts[(i + 1) % len(pts)], 0))
        t = (b - a).normalized()
        out.append((a, b, t, Vector((t.y, -t.x, 0)), (b - a).length))
    return out


def grow(pts, by):
    """The plan with every wall moved out by `by` (in, if negative)."""
    es = edges(pts)
    out = []
    for i in range(len(pts)):
        n0, n1 = es[i - 1][3], es[i][3]
        m = (n0 + n1).normalized()
        p = Vector((*pts[i], 0)) + m * (by / max(0.2, m.dot(n1)))
        out.append((p.x, p.y))
    return out


# --- pieces ---------------------------------------------------------------------------------


def slab(b, key, pts, z0, z1):
    """The plan as a solid from z0 to z1."""
    bm = b.batch(key)
    lo = [bm.verts.new((x, y, z0)) for x, y in pts]
    hi = [bm.verts.new((x, y, z1)) for x, y in pts]
    bm.faces.new(list(reversed(lo)))
    bm.faces.new(hi)
    for i in range(len(pts)):
        j = (i + 1) % len(pts)
        bm.faces.new((lo[i], lo[j], hi[j], hi[i]))


def wall_ring(b, key, outer, inner, z0, z1):
    """A wall between two plans (parapets, copings): open in the middle."""
    bm = b.batch(key)
    o0, o1 = ([bm.verts.new((x, y, z)) for x, y in outer] for z in (z0, z1))
    i0, i1 = ([bm.verts.new((x, y, z)) for x, y in inner] for z in (z0, z1))
    for i in range(len(outer)):
        j = (i + 1) % len(outer)
        bm.faces.new((o0[i], o0[j], o1[j], o1[i]))
        bm.faces.new((i0[j], i0[i], i1[i], i1[j]))
        bm.faces.new((o1[i], o1[j], i1[j], i1[i]))
        bm.faces.new((o0[j], o0[i], i0[i], i0[j]))


def frustum(b, key, lower, upper, z0, z1):
    """A solid between two plans with the same number of corners (sloped roofs)."""
    bm = b.batch(key)
    lo = [bm.verts.new((x, y, z0)) for x, y in lower]
    hi = [bm.verts.new((x, y, z1)) for x, y in upper]
    bm.faces.new(list(reversed(lo)))
    bm.faces.new(hi)
    for i in range(len(lo)):
        j = (i + 1) % len(lo)
        bm.faces.new((lo[i], lo[j], hi[j], hi[i]))


def stick(b, key, at, t, n, su, sn, sz):
    """A box centered on `at`: su along the wall, sn out of it, sz up."""
    m = Matrix.Identity(4)
    for k, (axis, size) in enumerate(((t, su), (-n, sn), (UP, sz))):
        for r in range(3):
            m[r][k] = axis[r] * size
        m[k][3] = at[k]
    bmesh.ops.create_cube(b.batch(key), size=1.0, matrix=m)


def beam(b, key, p0, p1, thick):
    """A square bar from p0 to p1."""
    p0, p1 = Vector(p0), Vector(p1)
    d = p1 - p0
    m = Matrix.Translation((p0 + p1) / 2) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4() @ Matrix.Diagonal((thick, thick, d.length, 1))
    bmesh.ops.create_cube(b.batch(key), size=1.0, matrix=m)


def pane(b, key, a, t, n, u0, u1, z0, z1, out):
    p = lambda u, z: a + t * u + n * out + UP * z  # noqa: E731
    b.quad(key, [p(u0, z0), p(u1, z0), p(u1, z1), p(u0, z1)])


def window(b, a, t, n, u0, u1, z0, z1, out, lit=0.6, blinds=0.14):
    """One pane. Some have a blind part-way down: it fills the top of the opening, and the glass
    (which may light up) only the rest."""
    key = b.lit_group(lit)
    if b.lit_rng.random() < blinds:
        cut = z1 - (z1 - z0) * b.lit_rng.uniform(0.25, 0.5)
        pane(b, "Blinds", a, t, n, u0, u1, cut, z1, out)
        z1 = cut
    pane(b, key, a, t, n, u0, u1, z0, z1, out)


def bays(length, bay):
    k = max(1, round(length / bay))
    return k, length / k


# --- facades --------------------------------------------------------------------------------


def glazed(b, pts, z0, floors, bay=6.0, sill=2.6, fin=(0.4, 0.9), transom=True, ledge=True, fin_key="Mullions", core=True):
    """Glass office floors: on each a spandrel with a ledge over it, then a pane per bay between
    mullions that run the full height. Returns the top."""
    top = z0 + floors * FH
    if core:
        slab(b, "Core", grow(pts, -1.0), z0, top)
    for f in range(floors):
        z = z0 + f * FH
        slab(b, "Body", grow(pts, 0.35), z, z + sill - (0.2 if ledge else 0))
        if ledge:
            slab(b, "Trim", grow(pts, 0.65), z + sill - 0.5, z + sill)
    for a, _, t, n, length in edges(pts):
        k, step = bays(length, bay)
        for f in range(floors):
            lo, hi = z0 + f * FH + sill, z0 + (f + 1) * FH
            for i in range(k):
                window(b, a, t, n, i * step, (i + 1) * step, lo, hi, 0)
            if transom and length > 4:
                stick(b, "Mullions", a + t * length / 2 + n * 0.1 + UP * (lo + (hi - lo) * 0.72), t, n, length - 0.3, 0.36, 0.26)
        for i in range(k + 1):
            stick(b, fin_key, a + t * i * step + n * (fin[1] / 2 - 0.1) + UP * (z0 + top) / 2, t, n, fin[0], fin[1] + 0.2, top - z0)
    return top


def masonry(b, pts, z0, floors, bay=7.0, width=0.56, sill=3.4, panel="Panel", lintel=False, corner=2.4):
    """Stone or brick floors: piers the full height with the windows set back between them, and a
    panel under each. `lintel`: a pale sill and lintel to every window. Returns the top."""
    top = z0 + floors * FH
    slab(b, "Core", grow(pts, -1.6), z0, top)
    for a, _, t, n, length in edges(pts):
        run = length - 2 * corner
        k, step = bays(run, bay)
        win = step * width
        # piers, the end ones filling the corner
        for i in range(k + 1):
            u = corner + i * step
            lo = 0.0 if i == 0 else u - (step - win) / 2
            hi = length if i == k else u + (step - win) / 2
            # (corner piers stop short at one end, so the two at a corner don't share faces)
            if i == k:
                hi -= 1.5
            stick(b, "Body", a + t * (lo + hi) / 2 - n * 0.75 + UP * (z0 + top) / 2, t, n, hi - lo, 1.5, top - z0)
        for i in range(k):
            u0 = corner + i * step + (step - win) / 2
            u1 = u0 + win
            mid = a + t * (u0 + u1) / 2
            for f in range(floors):
                z = z0 + f * FH
                head = z + FH - 1.2
                stick(b, panel, mid - n * 1.0 + UP * (z + sill / 2), t, n, win, 1.0, sill)
                stick(b, panel, mid - n * 1.0 + UP * (head + 0.6), t, n, win, 1.0, 1.2)
                window(b, a, t, n, u0, u1, z + sill, head, -1.1)
                stick(b, "Sash", mid - n * 1.0 + UP * (z + sill + head) / 2, t, n, 0.26, 0.3, head - z - sill)
                stick(b, "Sash", mid - n * 1.0 + UP * (z + sill + (head - z - sill) * 0.62), t, n, win, 0.36, 0.26)
                if lintel:
                    stick(b, "Trim", mid - n * 0.2 + UP * (z + sill - 0.3), t, n, win + 1.0, 1.2, 0.6)
                    stick(b, "Trim", mid - n * 0.25 + UP * (head + 0.45), t, n, win + 0.8, 1.0, 0.9)
    return top


def roof(b, pts, z, parapet=2.4, band=1.8, key="Body"):
    """Closes a block off: a cornice, a parapet with a coping, and the flat roof inside it.
    Returns the level of the roof."""
    slab(b, key, grow(pts, 0.4), z, z + band * 0.6)
    slab(b, "Trim", grow(pts, 1.0), z + band * 0.6, z + band)
    wall_ring(b, key, grow(pts, 0.4), grow(pts, -0.8), z + band, z + band + parapet)
    wall_ring(b, "Trim", grow(pts, 0.75), grow(pts, -1.1), z + band + parapet, z + band + parapet + 0.45)
    slab(b, "Roof", grow(pts, -0.8), z + band, z + band + 0.35)
    slab(b, "Core", grow(pts, -0.6), z, z + band + 0.3)
    return z + band + 0.35


def podium(b, w, d, h=15.0, bay=8.0):
    """The ground floor: shop glass set back between stone piers, a fascia and cornice over it, and
    a canopied double door in the middle of the street side. Returns the top."""
    pts = rect(w, d)
    slab(b, "Core", grow(pts, -2.6), 0, h - 0.2)
    slab(b, "Plinth", grow(pts, -1.0), 0, 1.3)
    glass = h - 4.0
    for index, (a, _, t, n, length) in enumerate(edges(pts)):
        k = max(3, round(length / bay))
        k += 1 - k % 2  # odd, so there's a bay in the middle for the door
        step = length / k
        for i in range(k):
            u0, u1 = i * step, (i + 1) * step
            if index == 0 and i == k // 2:
                continue
            pane(b, "WindowsShop", a, t, n, u0, u1, 1.3, glass, -1.6)
            stick(b, "Frame", a + t * (u0 + u1) / 2 - n * 1.5 + UP * (1.3 + (glass - 1.3) * 0.74), t, n, step, 0.4, 0.3)
            stick(b, "Frame", a + t * (u0 + u1) / 2 - n * 1.5 + UP * (1.2 + glass) / 2, t, n, 0.3, 0.4, glass - 1.4)
        for i in range(k + 1):
            end = i in (0, k)
            su = 3.0 if end else 1.8
            u = 1.5 if i == 0 else length - 3.2 if i == k else i * step
            if i == k:
                su = 2.8
            stick(b, "Body", a + t * u - n * 0.95 + UP * glass / 2, t, n, su, 2.1, glass)
            if not end:
                stick(b, "Trim", a + t * u - n * 0.75 + UP * (glass - 0.5), t, n, su + 0.7, 2.3, 0.7)
                stick(b, "Plinth", a + t * u - n * 0.75 + UP * 0.7, t, n, su + 0.6, 2.4, 1.4)
    slab(b, "Body", pts, glass, h - 1.2)
    slab(b, "Trim", grow(pts, 0.5), glass, glass + 0.6)
    slab(b, "Trim", grow(pts, 0.9), h - 1.2, h)
    slab(b, "Roof", grow(pts, -0.6), h, h + 0.15)
    # the door
    a, _, t, n, length = edges(pts)[0]
    k = max(3, round(length / bay))
    step = length / (k + 1 - k % 2)
    mid = a + t * length / 2
    half = step / 2 - 0.9
    b.batch("Door", color=building.PAL["Glass"], surface="Glass")
    for s in (-1, 1):
        u0, u1 = sorted((s * 0.2, s * (half - 0.4)))
        pane(b, "Door", mid, t, n, u0, u1, 0.3, 8.0, -1.0)
        stick(b, "Accent", mid + t * s * 0.9 - n * 0.8 + UP * 4.0, t, n, 0.22, 0.5, 2.4)
        stick(b, "Frame", mid + t * s * (half - 0.2) - n * 1.1 + UP * 4.2, t, n, 0.5, 0.8, 8.4)
    stick(b, "Frame", mid - n * 1.1 + UP * 4.2, t, n, 0.4, 0.8, 8.4)
    stick(b, "Frame", mid - n * 1.1 + UP * 8.2, t, n, half * 2, 0.9, 0.5)
    pane(b, "WindowsShop", mid, t, n, -half, half, 8.5, glass, -1.2)
    wide = step + 6
    stick(b, "Accent", mid + n * 2.2 + UP * (glass - 0.9), t, n, wide, 5.6, 0.9)
    stick(b, "Lamp", mid + n * 2.2 + UP * (glass - 1.45), t, n, wide - 1.6, 4.4, 0.14)
    for s in (-1, 1):
        beam(b, "Frame", mid + t * s * (wide / 2 - 0.8) + n * 4.4 + UP * (glass - 0.5), mid + t * s * (wide / 2 - 0.8) + n * 0.1 + UP * (h - 1.6), 0.25)
        # a planter either side
        at = mid + t * s * (wide / 2 + 3.4) + n * 1.9
        stick(b, "Plinth", at + UP * 0.9, t, n, 5.0, 2.4, 1.8)
        for k_ in (-1, 1):
            shrub(b, at + t * k_ * 1.15 + UP * 2.2, 1.3)
    return h


def shrub(b, at, r):
    m = Matrix.Translation(Vector(at)) @ Matrix.Rotation(b.rng.uniform(0, 6), 4, "Z") @ Matrix.Diagonal((r, r, r * 0.9, 1))
    bmesh.ops.create_icosphere(b.batch("Leaves"), subdivisions=1, radius=1.0, matrix=m)


def small_tree(b, x, y, z, s=1.0):
    b.cylinder("Trunk", 0.35 * s, 3.2 * s, (x, y, z), segments=6)
    shrub(b, (x, y, z + 4.4 * s), 2.3 * s)
    shrub(b, (x + 0.9 * s, y - 0.5 * s, z + 5.8 * s), 1.6 * s)


def plant(b, x, y, z, s=1.0):
    """Air handling on a roof: a housing with a louvered side and two fans, and a duct."""
    b.box("RoofUnits", (11 * s, 7 * s, 4 * s), (x, y, z + 2 * s + 0.4))
    b.box("Frame", (11.4 * s, 7.4 * s, 0.4), (x, y, z + 0.2))
    for k in range(3):
        b.box("Frame", (9 * s, 0.3, 0.45 * s), (x, y - 3.55 * s, z + (1.4 + k) * s))
    for k in (-1, 1):
        b.cylinder("Frame", 2.2 * s, 0.5, (x + k * 2.7 * s, y, z + 4 * s + 0.4), segments=12)
        b.cylinder("RoofUnits", 0.6 * s, 0.35, (x + k * 2.7 * s, y, z + 4 * s + 0.9), segments=8)
    b.box("RoofUnits", (2 * s, 8 * s, 1.6 * s), (x + 7.4 * s, y + 1.5 * s, z + 0.8 * s))


def spire(b, z, tall, r=1.0, at=(0, 0)):
    b.cylinder("Accent", r * 1.7, 1.4, (*at, z), segments=10)
    bm = b.batch("Accent")
    bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=r, radius2=0.15, depth=tall, matrix=Matrix.Translation((*at, z + 1.2 + tall / 2)))
    for k in (0.3, 0.55):
        b.cylinder("Accent", r * 1.4, 0.5, (*at, z + tall * k), segments=10)


def start(name, wall, seed, glass, accent=building.MULLION, trim=None):
    b = Building(name, wall, seed)
    b.batch("Body")
    b.batches["Body"]["bevel"] = 0.0  # too many small pieces to round
    b.batch("Windows", color=glass, surface="Glass")
    b.batch("Core", color=CORE, surface="Wall")
    b.batch("Accent", color=accent, surface="Metal")
    b.batch("Blinds", color=rgb(206, 204, 194), surface="Wall")
    b.batch("Panel", color=BRONZE, surface="Metal")
    b.batch("Leaves", color=LEAF, surface="Wall")
    b.batch("Trunk", color=building.TRUNK, surface="Wall")
    if trim:
        b.batch("Trim", color=trim, surface="Concrete")
    b.batch("RoofUnits")
    b.batches["RoofUnits"]["bevel"] = 0.0
    return b


# --- the towers -----------------------------------------------------------------------------


def deco(name, w, floors, seed):
    """An old-money stone tower stepping in as it climbs to a gilded lantern."""
    b = start(name, B["cream"], seed, SMOKE, accent=GOLD)
    big = w > 70
    z = podium(b, w, w, 24 if big else 16)
    for share, part in zip((0.94, 0.74, 0.52), floors):
        pts = rect(w * share, w * share)
        z = masonry(b, pts, z, part, bay=7.5 if big else 6.6, width=0.56)
        # fins breaking the skyline over the cornice
        level = roof(b, pts, z, parapet=2.6)
        for a, _, t, n, length in edges(pts):
            for u in (length * 0.3, length * 0.5, length * 0.7):
                stick(b, "Trim", a + t * u + n * 0.5 + UP * (z + 1.6), t, n, 1.6, 1.4, 7.4)
        last, z = level, level - 0.2
    cw = w * 0.3
    pts = rect(cw, cw, chamfer=cw * 0.16)
    slab(b, "Body", pts, last, last + 3)
    slab(b, "Lamp", grow(pts, -0.9), last + 3, last + 12)
    for a, _, t, n, length in edges(pts):
        k, step = bays(length, 3.2)
        for i in range(k + 1):
            stick(b, "Body", a + t * i * step - n * 0.4 + UP * (last + 7.5), t, n, 1.0, 1.2, 9)
    slab(b, "Trim", grow(pts, 0.8), last + 12, last + 13.2)
    top = last + 13.2
    for k, (s0, s1, h) in enumerate(((1.0, 0.72, 5), (0.62, 0.4, 5), (0.32, 0.12, 6))):
        frustum(b, "Accent", rect(cw * s0, cw * s0, chamfer=cw * 0.16 * s0), rect(cw * s1, cw * s1, chamfer=cw * 0.16 * s1), top, top + h)
        top += h
    spire(b, top, 24 if big else 16, 0.9 if big else 0.6)
    slab(b, "Core", grow(pts, -1.2), last, last + 11.8)
    return b


def drum(name, w, floors, seed):
    """A round glass tower ringed with ledges, under a ribbed dome."""
    b = start(name, B["sand"], seed, BLUE, accent=COPPER)
    big = w > 70
    z = podium(b, w, w, 24 if big else 15)
    r = w * 0.455
    n = 44 if big else 26
    pts = circle(r, n)
    done = 0
    while done < floors:
        k = min(4, floors - done)
        z = glazed(b, pts, z, k, bay=12, fin=(0.45, 0.8))
        done += k
        if done < floors:
            slab(b, "Trim", grow(pts, 1.5), z - 0.3, z + 0.7)
    level = roof(b, pts, z, parapet=3.0)
    # the dome, on a ring of columns
    dr = r * 0.74
    ring = circle(dr, 24)
    slab(b, "Body", grow(ring, 1.2), level, level + 1.6)
    slab(b, "Lamp", grow(ring, -2.2), level + 1.6, level + 8)
    for i in range(24):
        x, y = circle(dr - 0.4, 24)[i]
        b.cylinder("Trim", 0.75 if big else 0.5, 6.4, (x, y, level + 1.6), segments=8)
    slab(b, "Trim", grow(ring, 0.9), level + 8, level + 9.4)
    base, steps = level + 9.4, 7
    prev = ring
    for i in range(1, steps + 1):
        a = i / steps * math.pi / 2 * 0.94
        nxt = circle(dr * math.cos(a), 24)
        z0 = base + dr * 0.86 * math.sin((i - 1) / steps * math.pi / 2 * 0.94)
        z1 = base + dr * 0.86 * math.sin(a)
        frustum(b, "Accent", prev, nxt, z0, z1)
        for j in range(0, 24, 3):
            p0, p1 = Vector((*prev[j], z0)), Vector((*nxt[j], z1))
            beam(b, "Trim", p0, p1, 0.7 if big else 0.5)
        prev = nxt
    top = base + dr * 0.86 * math.sin(math.pi / 2 * 0.94)
    cup = circle(dr * 0.16, 10)
    slab(b, "Trim", grow(cup, 0.5), top - 0.4, top + 0.8)
    slab(b, "Lamp", grow(cup, -0.3), top + 0.8, top + 4)
    frustum(b, "Accent", grow(cup, 0.4), circle(0.3, 10), top + 4, top + 7.5)
    spire(b, top + 7, 12, 0.5)
    slab(b, "Core", circle(dr * 0.8 - 1, 16), level, base + dr * 0.4)
    return b


def twist(name, w, floors, seed):
    """Glass floors that each turn a little further than the one below."""
    b = start(name, B["cream"], seed, TEAL, accent=building.MULLION)
    big = w > 70
    z = podium(b, w, w, 24 if big else 15)
    s = w * 0.74
    plan = rect(s, s, chamfer=s * 0.16)
    turn = math.radians(min(90 / floors, 7.5))
    z += 0.2
    base = z
    for f in range(floors):
        pts = turned(plan, turn * f)
        # the slab: a deep white edge, with the glass set back over it
        slab(b, "Body", grow(pts, 1.5), z, z + 1.7)
        slab(b, "Trim", grow(pts, 1.75), z + 0.5, z + 1.1)
        for a, _, t, n, length in edges(pts):
            k, step = bays(length, 6.2)
            for i in range(k):
                window(b, a, t, n, i * step, (i + 1) * step, z + 1.7, z + FH, 0)
            for i in range(k + (1 if length > 12 else 0)):
                stick(b, "Mullions", a + t * i * step + n * 0.15 + UP * (z + 1.7 + (FH - 1.7) / 2), t, n, 0.4, 0.6, FH - 1.7)
            stick(b, "Mullions", a + t * length / 2 + n * 0.1 + UP * (z + 4.4), t, n, length, 0.34, 0.26)
        z += FH
    pts = turned(plan, turn * floors)
    slab(b, "Core", circle(s / 2 - 0.9, 20), base, z + 1)
    level = roof(b, grow(pts, 1.0), z, parapet=2.0)
    plant(b, -s * 0.16, s * 0.12, level, 1.5 if big else 0.9)
    slab(b, "Body", rect(s * 0.3, s * 0.24, s * 0.16, -s * 0.18), level, level + 6)
    slab(b, "Trim", rect(s * 0.3 + 1, s * 0.24 + 1, s * 0.16, -s * 0.18), level + 6, level + 6.6)
    b.cylinder("Accent", 0.35, 14, (s * 0.16, -s * 0.18, level + 6.6), segments=8)
    return b


def twin(name, w, floors, seed):
    """Two slim towers on one base, one taller, joined by glazed bridges."""
    b = start(name, B["slate"], seed, BLUE, accent=GOLD)
    big = w > 70
    z = podium(b, w, w * 0.94, 24 if big else 15)
    slim, deep = w * 0.36, w * 0.8
    gap = w * 0.275
    for side, count in ((-1, floors), (1, floors - 3)):
        pts = rect(slim, deep, side * gap, 0, chamfer=w * 0.035)
        top = glazed(b, pts, z, count, bay=6.0 if big else 5.4, fin=(0.4, 1.0))
        level = roof(b, pts, top, parapet=3.0)
        if side < 0:
            crown = rect(slim * 0.62, deep * 0.6, side * gap, 0, chamfer=1.5)
            t2 = glazed(b, crown, level, 1, bay=4.4)
            slab(b, "Lamp", grow(crown, 0.2), t2, t2 + 0.5)
            r2 = roof(b, crown, t2 + 0.5, parapet=1.2)
            spire(b, r2, 18, 0.6, at=(side * gap, 0))
        else:
            plant(b, side * gap - 0.6, 0, level, 1.4 if big else 0.75)
    inner = gap * 2 - slim
    for f in (floors // 3, floors - 5):
        zb = z + f * FH
        pts = rect(inner - 0.8, deep * 0.28)
        slab(b, "Accent", grow(pts, 0.39), zb - 1.0, zb + 0.6)
        slab(b, "Accent", grow(pts, 0.39), zb + 9.4, zb + 10.8)
        slab(b, "Core", rect(inner - 0.6, deep * 0.28 - 2), zb, zb + 10)
        for e in (0, 2):
            a, _, t, n, length = edges(pts)[e]
            k, step = bays(length, 4.5)
            for i in range(k):
                window(b, a, t, n, i * step, (i + 1) * step, zb + 0.6, zb + 9.4, 0, blinds=0)
            for i in range(1, k):
                stick(b, "Mullions", a + t * i * step + n * 0.1 + UP * (zb + 5), t, n, 0.35, 0.5, 8.8)
    return b


def slant(name, w, floors, seed):
    """Glass, sliced off at an angle: the cut is one big skylight."""
    b = start(name, B["concrete"], seed, SKY, accent=building.MULLION)
    big = w > 70
    z = podium(b, w, w, 24 if big else 15)
    s = w * 0.9
    pts = rect(s, s)
    z = glazed(b, pts, z, floors, bay=6.4 if big else 5.6, fin=(0.45, 1.0))
    # the slice: low at the front, `rise` floors up at the back
    rise = 4 if big else 3
    hgt = rise * FH
    h = s / 2
    slab(b, "Body", grow(pts, 0.35), z, z + 2.0)
    slab(b, "Trim", grow(pts, 0.9), z + 2.0, z + 2.7)
    z += 2.7
    zc = z + hgt
    bm = b.batch("Core")
    c = h - 1.2
    lo = [bm.verts.new(p) for p in ((-c, -c, z), (c, -c, z), (c, c, z), (-c, c, z))]
    hi = [bm.verts.new(p) for p in ((-c, c, zc - 1.6), (c, c, zc - 1.6))]
    bm.faces.new((lo[3], lo[2], lo[1], lo[0]))
    bm.faces.new((lo[0], lo[1], hi[1], hi[0]))
    bm.faces.new((lo[2], lo[3], hi[0], hi[1]))
    bm.faces.new((lo[1], lo[2], hi[1]))
    bm.faces.new((lo[3], lo[0], hi[0]))
    # back wall: floors of windows like the rest
    a, _, t, n, length = edges(pts)[2]
    k, step = bays(length, 6.4 if big else 5.6)
    for f in range(rise):
        zf = z + f * FH
        stick(b, "Body", a + t * length / 2 + n * -0.3 + UP * (zf + 1.0), t, n, length - 0.5, 1.3, 2.0)
        for i in range(k):
            window(b, a, t, n, i * step, (i + 1) * step, zf + 2.0, zf + FH, 0)
    for i in range(k + 1):
        stick(b, "Mullions", a + t * i * step + n * 0.35 + UP * (z + zc) / 2, t, n, 0.45, 1.1, hgt)
    # the two sides: panes cut to the slope
    for e in (1, 3):
        a, bb, t, n, length = edges(pts)[e]
        # height of the slope above u along the wall
        line = (lambda u: hgt * u / s) if e == 1 else (lambda u: hgt * (1 - u / s))
        k, step = bays(length, 6.4 if big else 5.6)
        for i in range(k):
            u0, u1 = i * step, (i + 1) * step
            h0, h1 = line(u0), line(u1)
            p = lambda u, zz: a + t * u + UP * (z + zz)  # noqa: E731
            for f in range(rise):
                lo_, hi_ = f * FH, (f + 1) * FH
                # clip this floor's pane to under the slope
                poly = [(u0, lo_), (u1, lo_), (u1, hi_), (u0, hi_)]
                cut = []
                for j in range(4):
                    q0, q1 = poly[j], poly[(j + 1) % 4]
                    d0, d1 = line(q0[0]) - q0[1], line(q1[0]) - q1[1]
                    if d0 >= 0:
                        cut.append(q0)
                    if (d0 > 0 > d1) or (d0 < 0 < d1):
                        m = d0 / (d0 - d1)
                        cut.append((q0[0] + (q1[0] - q0[0]) * m, q0[1] + (q1[1] - q0[1]) * m))
                cut = [q for j, q in enumerate(cut) if (Vector(q) - Vector(cut[j - 1])).length > 0.01]
                if len(cut) >= 3:
                    b.quad(b.lit_group(0.5) if len(cut) == 4 else "Windows", [p(*q) for q in cut])
        for i in range(1, k):
            hh = line(i * step)
            stick(b, "Mullions", a + t * i * step + n * 0.35 + UP * (z + hh / 2), t, n, 0.45, 1.1, hh)
        for f in range(1, rise):
            # a spandrel as far as the slope
            u = s * f / rise
            u0, u1 = (u, s) if e == 1 else (0, s - u)
            stick(b, "Body", a + t * (u0 + u1) / 2 + n * 0.05 + UP * (z + f * FH), t, n, u1 - u0 - 0.5, 0.6, 1.6)
        beam(b, "Body", p_end(a, t, 0, z + line(0), n), p_end(a, t, s, z + line(s), n), 2.0)
    # the skylight
    slope = Vector((0, s, hgt))
    d = slope.normalized()
    nrm = Vector((0, -d.z, d.y))
    o = Vector((-h, -h, z))
    cols, rows = (9, 8) if big else (6, 6)
    for i in range(cols):
        for j in range(rows):
            q = lambda i_, j_: o + Vector((s * i_ / cols, 0, 0)) + slope * (j_ / rows) + nrm * 0.1  # noqa: E731
            b.quad(b.lit_group(0.45), [q(i, j), q(i + 1, j), q(i + 1, j + 1), q(i, j + 1)])
    for i in range(1, cols):
        x = Vector((s * i / cols, 0, 0))
        beam(b, "Mullions", o + x + nrm * 0.3, o + x + slope + nrm * 0.3, 0.55)
    for j in range(1, rows):
        beam(b, "Mullions", o + slope * (j / rows) + nrm * 0.25, o + slope * (j / rows) + nrm * 0.25 + Vector((s, 0, 0)), 0.45)
    beam(b, "Body", o + Vector((-0.6, 0, 0.6)), o + Vector((s + 0.6, 0, 0.6)), 2.2)
    beam(b, "Body", o + slope + Vector((-0.9, 0, 0)), o + slope + Vector((s + 0.9, 0, 0)), 2.6)
    return b


def p_end(a, t, u, z, n):
    return a + t * u + n * 0.1 + UP * z


def copper(name, w, floors, seed):
    """Brick and stone under a steep copper roof with dormers."""
    b = start(name, B["brick"], seed, SMOKE, accent=COPPER)
    big = w > 70
    z = podium(b, w, w, 24 if big else 15)
    pts = rect(w * 0.93, w * 0.93)
    split = max(2, floors - 3)
    z = masonry(b, pts, z, split, bay=7.6 if big else 6.4, width=0.5, panel="Body", lintel=True)
    slab(b, "Trim", grow(pts, 0.9), z, z + 1.4)
    z = masonry(b, pts, z + 1.4, floors - split, bay=7.6 if big else 6.4, width=0.5, panel="Body", lintel=True)
    for i, out in enumerate((0.5, 1.2, 2.0)):
        slab(b, "Trim", grow(pts, out), z + i * 0.9, z + (i + 1) * 0.9)
    for a, _, t, n, length in edges(pts):
        k = int(length // 3)
        for i in range(k + 1):
            stick(b, "Trim", a + t * (0.8 + i * (length - 1.6) / k) + n * 0.8 + UP * (z - 0.6), t, n, 1.0, 1.4, 1.2)
    z += 2.7
    # mansard: a steep slope, a deck with a rail, then a shallower cap
    half = w * 0.93
    rise = w * 0.26
    up1 = rect(half * 0.66, half * 0.66)
    frustum(b, "Accent", grow(pts, 0.6), up1, z, z + rise)
    frustum(b, "Core", grow(pts, -1.0), grow(up1, -1.0), z - 0.2, z + rise - 0.6)
    for p0, p1 in zip(grow(pts, 0.6), up1):
        beam(b, "Trim", (*p0, z), (*p1, z + rise), 0.9)
    # dormers: lit windows in the roof
    run = (half + 1.2 - half * 0.66) / 2
    for a, _, t, n, length in edges(pts):
        for u in ((0.25, 0.5, 0.75) if not big else (0.18, 0.34, 0.5, 0.66, 0.82)):
            dw, dh = w * (0.058 if big else 0.085), rise * 0.36
            at = a + t * length * u + n * (0.6 - run * 0.2)
            stick(b, "Trim", at - n * run * 0.2 + UP * (z + rise * 0.16 + dh / 2), t, n, dw + 1.6, run * 0.42, dh + 1.4)
            window(b, at + n * (run * 0.01 + 0.12), t, n, -dw / 2, dw / 2, z + rise * 0.16, z + rise * 0.16 + dh, 0, lit=1, blinds=0)
            stick(b, "Sash", at + n * (run * 0.01 + 0.15) + UP * (z + rise * 0.16 + dh / 2), t, n, 0.3, 0.3, dh)
            stick(b, "Accent", at - n * run * 0.2 + UP * (z + rise * 0.16 + dh + 1.1), t, n, dw + 2.6, run * 0.42 + 1.2, 0.8)
    z += rise
    slab(b, "Trim", grow(up1, 0.7), z, z + 1.0)
    for a, _, t, n, length in edges(grow(up1, 0.1)):
        stick(b, "Frame", a + t * length / 2 + UP * (z + 3.2), t, n, length, 0.22, 0.22)
        k = int(length // 3)
        for i in range(k + 1):
            stick(b, "Frame", a + t * i * length / k + UP * (z + 2.0), t, n, 0.2, 0.2, 2.2)
    cap = rect(half * 0.5, half * 0.5)
    frustum(b, "Accent", cap, rect(half * 0.2, half * 0.2), z + 1.0, z + 1.0 + rise * 0.45)
    z += 1.0 + rise * 0.45
    lw = half * 0.17
    slab(b, "Lamp", rect(lw - 1, lw - 1), z, z + 6)
    for x, y in rect(lw, lw):
        b.box("Trim", (1.1, 1.1, 6), (x, y, z + 3))
    slab(b, "Trim", rect(lw + 2, lw + 2), z + 6, z + 6.8)
    frustum(b, "Accent", rect(lw + 1.4, lw + 1.4), rect(0.6, 0.6), z + 6.8, z + 6.8 + lw)
    spire(b, z + 6.4 + lw, 10, 0.45)
    return b


def terrace(name, w, floors, seed):
    """Glass blocks stacked back from the street, with a garden on every roof they leave."""
    b = start(name, B["mint"], seed, TEAL, accent=building.MULLION)
    b.batch("Lawn", color=GRASS, surface="Wall")
    big = w > 70
    z = podium(b, w, w, 24 if big else 15)
    scale = 1.4 if big else 1.0
    spans = []
    for share, off, count in zip((0.95, 0.7, 0.46), (0.0, 0.13, 0.25), floors):
        spans.append((w * share, w * off, count))
    for i, (s, off, count) in enumerate(spans):
        # (the open sides are the street's, -Y, and -X)
        pts = rect(s, s, off, off)
        top = glazed(b, pts, z, count, bay=6.0, fin=(0.4, 0.8))
        # roof: coping, glass rail and a lawn with planting on the open sides
        slab(b, "Body", grow(pts, 0.4), top, top + 1.4)
        slab(b, "Trim", grow(pts, 0.9), top + 1.4, top + 2.0)
        wall_ring(b, "Trim", grow(pts, 0.5), grow(pts, -0.5), top + 2.0, top + 3.2)
        slab(b, "Lawn", grow(pts, -0.5), top + 2.0, top + 2.5)
        slab(b, "Core", grow(pts, -0.8), top, top + 2.3)
        for a, _, t, n, length in edges(pts):
            stick(b, "Mullions", a + t * length / 2 + UP * (top + 5.6), t, n, length, 0.3, 0.3)
            k = max(2, int(length // 6))
            for j in range(k + 1):
                stick(b, "Mullions", a + t * j * length / k + UP * (top + 4.4), t, n, 0.25, 0.25, 2.4)
        nxt = spans[i + 1] if i + 1 < len(spans) else None
        level = top + 2.5
        lo = off - s / 2
        if nxt:
            depth = (nxt[1] - nxt[0] / 2) - lo
            k = max(3, int(s // (9 * scale)))
            for j in range(k):
                u = lo + (j + 0.6) * s / k
                for x, y in ((u, lo + depth * 0.42), (lo + depth * 0.42, u)):
                    if x < lo + depth * 0.7 and y < lo + depth * 0.7 and (x, y) != (u, lo + depth * 0.42):
                        continue
                    if j % 2 == 0:
                        small_tree(b, x, y, level, scale * b.rng.uniform(0.8, 1.05))
                    else:
                        shrub(b, (x, y, level + 0.7), 1.3 * scale)
                        shrub(b, (x + 1.5 * scale, y + 0.4, level + 0.5), 0.95 * scale)
            z = level
        else:
            for x, y, sc in ((-0.22, -0.2, 1.1), (0.2, -0.24, 0.85), (-0.25, 0.22, 0.9)):
                small_tree(b, off + x * s, off + y * s, level, sc * scale)
            # a glass garden room
            g = rect(s * 0.4, s * 0.36, off + s * 0.14, off + s * 0.14)
            slab(b, "Windows", g, level, level + 7)
            slab(b, "Trim", grow(g, 0.9), level + 7, level + 7.8)
            for x, y in g:
                b.box("Mullions", (0.7, 0.7, 7), (x, y, level + 3.5))
    return b


def fins(name, w, floors, seed):
    """Glass behind tall stone blades that carry on past the roof and hold up an open crown."""
    b = start(name, B["sand"], seed, SMOKE, accent=GOLD)
    big = w > 70
    z = podium(b, w, w, 24 if big else 15)
    s = w * 0.86
    pts = rect(s, s, chamfer=s * 0.08)
    bay = 7.4 if big else 6.0
    base = z
    z = glazed(b, pts, z, floors, bay=bay, sill=2.2, fin=(0.35, 0.5), ledge=False)
    level = roof(b, pts, z, parapet=1.0)
    crown = z + w * 0.17
    for a, _, t, n, length in edges(pts):
        if length < s * 0.5:
            continue
        k, step = bays(length, bay)
        for i in range(k + 1):
            stick(b, "Body", a + t * i * step + n * 1.7 + UP * (base + crown) / 2, t, n, 0.95, 2.2, crown - base)
    # rings round the blades: at the foot, half way and round the crown
    for at, deep in ((base + 0.1, 1.2), (base + (z - base) * 0.5, 1.2), (crown - 1.4, 1.8)):
        wall_ring(b, "Accent", grow(pts, 3.2), grow(pts, 0.75 if at < z - 1 else 0.45), at, at + deep)
    for a, _, t, n, length in edges(pts):
        if length > s * 0.5:
            stick(b, "Accent", a + t * length / 2 + n * 1.7 + UP * (z + (crown - z) * 0.55), t, n, length, 0.8, 0.8)
    q = s * 0.2
    plant(b, -q * 0.7, q * 0.6, level, 1.7 if big else 0.95)
    core = rect(s * 0.34, s * 0.3, q * 0.7, -q * 0.9)
    slab(b, "Body", core, level, level + 8)
    slab(b, "Trim", grow(core, 0.6), level + 8, level + 8.8)
    b.cylinder("Accent", 0.5, 18, (q * 0.7, -q * 0.9, level + 8.8), segments=8)
    return b


CATALOG = [
    lambda: deco("TowerDeco", 48, (5, 4, 3), 21),
    lambda: drum("TowerDrum", 48, 10, 22),
    lambda: twist("TowerTwist", 48, 8, 23),
    lambda: twin("TowerTwin", 48, 10, 24),
    lambda: slant("TowerSlant", 48, 6, 25),
    lambda: copper("TowerCopper", 48, 9, 26),
    lambda: terrace("TowerTerrace", 48, (4, 3, 3), 27),
    lambda: fins("TowerFins", 48, 8, 28),
    lambda: deco("TowerDecoBig", 96, (7, 5, 4), 31),
    lambda: drum("TowerDrumBig", 96, 12, 32),
    lambda: twist("TowerTwistBig", 96, 13, 33),
    lambda: twin("TowerTwinBig", 96, 14, 34),
    lambda: slant("TowerSlantBig", 96, 9, 35),
    lambda: copper("TowerCopperBig", 96, 12, 36),
    lambda: terrace("TowerTerraceBig", 96, (6, 5, 4), 37),
    lambda: fins("TowerFinsBig", 96, 13, 38),
]


def clashes(root):
    """Faces of two different pieces lying in the same plane, facing the same way and overlapping:
    these flicker in game. Returns {(piece, piece): (how many, where)}."""
    planes = {}
    for o in root.children:
        o.data.calc_loop_triangles()
        vs = [v.co for v in o.data.vertices]
        for tri in o.data.loop_triangles:
            p = [vs[i] for i in tri.vertices]
            n = (p[1] - p[0]).cross(p[2] - p[0])
            if n.length < 0.02:
                continue
            n.normalize()
            d = n.dot(p[0])
            planes.setdefault((round(n.x, 2) + 0.0, round(n.y, 2) + 0.0, round(n.z, 2) + 0.0), []).append((d, p, n, o.name.split("_")[1]))
    found = {}
    for tris in planes.values():
        tris.sort(key=lambda q: q[0])
        for i, (d, p, n, key) in enumerate(tris):
            if n.z < -0.9:
                continue  # undersides
            mid = (p[0] + p[1] + p[2]) / 3
            for step in (1, -1):
                j = i + step
                while 0 <= j < len(tris) and abs(tris[j][0] - d) < 0.03:
                    q, other = tris[j][1], tris[j][3]
                    if other != key and all((q[(k + 1) % 3] - q[k]).cross(mid - q[k]).dot(n) > 1e-4 for k in range(3)):
                        pair = tuple(sorted((key, other)))
                        count = found.get(pair, (0, None))[0]
                        found[pair] = (count + 1, tuple(round(c, 1) for c in mid))
                    j += step
    return found


def build_all():
    """Every tower as Blender objects at the origin, each exported to art/export/buildings."""
    return [make().finish(export=True) for make in CATALOG]


def preview(roots, path):
    """One picture of the lot, in two rows."""
    for i, root in enumerate(roots):
        big = i >= 8
        root.location = ((i % 8) * (150 if big else 80) - (525 if big else 280), 190 if big else 0, 0)
    scene = bpy.context.scene
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy = 3.5
    sun.rotation_euler = (0.8, 0.15, 0.6)
    scene.collection.objects.link(sun)
    world = bpy.data.worlds.new("W")
    world.use_nodes = True
    next(n for n in world.node_tree.nodes if n.type == "BACKGROUND").inputs[0].default_value = (0.45, 0.62, 0.85, 1)
    scene.world = world
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    cam.data.clip_end = 5000
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.resolution_x, scene.render.resolution_y = 1900, 900
    scene.view_settings.view_transform = "Standard"
    try:
        scene.render.engine = "BLENDER_EEVEE"
    except TypeError:
        scene.render.engine = "BLENDER_EEVEE_NEXT"
    shots = {
        "small": ((-40, -560, 260), (0, 0, 75), 45, lambda i: i < 8),
        "big": ((-60, -900, 420), (0, 190, 110), 42, lambda i: i >= 8),
    }
    for shot, (at, to, lens, want) in shots.items():
        for i, root in enumerate(roots):
            for o in root.children:
                o.hide_render = not want(i)
        cam.location = at
        cam.rotation_euler = (Vector(to) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
        cam.data.lens = lens * 0.8
        scene.render.filepath = os.path.join(path, f"towers_{shot}.png")
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    import roblox_export

    style.reset_scene()
    made = build_all()
    for made_root in made:
        roblox_export.dump(made_root, made_root.name)
        for pair, (count, where) in clashes(made_root).items():
            print(f"  CLASH {made_root.name}: {pair[0]} / {pair[1]} x{count} at {where}")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(style.ART_DIR, "towers.blend"))
    if "preview" in sys.argv:
        preview(made, sys.argv[sys.argv.index("preview") + 1])
