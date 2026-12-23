"""Every vehicle, remodeled (v0.11), and the rims and liveries the garage sells.

The road cars are built with coach.py; the boat and the plane with their own scripts. All of them go
into one FBX, art/export/bundles/Vehicles.fbx, their parts named <Vehicle>_<Part>, with a manifest
beside it for MeshImporter.adoptVehicles. Sizes, seats and wheel positions are Config.Vehicles.Types'
and CarFactory's: only the looks change.

Besides the body, a car a player can own carries hidden parts LiveryStripes, LiveryTwoTone,
LiveryGetaway and LiverySquad (CarFactory shows the one fitted), and the "Rims" model holds one rim of
each kind as <Kind> and <Kind>Dark, facing the car's left, for a 1.5-stud wheel.

    blender --background --python art/blender/vehicles.py -- [export] [preview <folder>] [only Sedan,Van]
"""

import json
import math
import os
import sys
import tempfile

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import coach as c  # noqa: E402
import kit  # noqa: E402
import roblox_export  # noqa: E402
import style  # noqa: E402

rgb = style.rgb
V = Vector
RIMS = ("twin", "steel", "star", "multi", "swirl", "blade", "dish", "mesh", "turbine", "vault", "crown")


def both(d, fn):
    """fn(side name, view, sign) for the left and right of the car."""
    for side, view, sx in (("L", "left", 1), ("R", "right", -1)):
        fn(side, view, sx)


def lamp_pair(d, view, outline, name, mat, h=0.1, sink=0.05, housing=0.1, color=None, keep=True, dome=0.03, dark=c.DARK):
    """A lamp each side: `outline` (x, z) is the left one's (+X), with a dark housing round it."""
    for side, sx in (("L", 1), ("R", -1)):
        o = [V((p[0] * sx, p[1])) for p in outline]
        if sx < 0:
            o.reverse()
        if housing:
            c.patch(d, "Housing", "Dark", c.grow(o, housing), view, h=h * 0.5, color=dark)
        c.patch(d, f"{name}{side}" if keep else name, mat, o, view, h=h, sink=sink, color=color, keep=keep, dome=dome)


# ---- liveries ---------------------------------------------------------------------------------------

def liveries(d, hood, roof, deck, side_z, lower_z, door, slash, bonnet_w=0.82):
    """`hood`, `roof`, `deck`: (front y, rear y) of the flat areas from above; `side_z` (low, high) the
    band a side design uses, `lower_z` the two-tone's; `door` (y0, y1) between the wheel arches."""
    white = rgb(244, 244, 240)

    def add(name, make):
        make(lambda low, high, view, target="body", **kw: c.field(d, name, "Livery", low, high, view, target, h=0.022,
                                                                   color=white, keep=True, **kw))

    def stripes(put):
        for sx in (1, -1):
            a, b = sx * 0.28, sx * (0.28 + bonnet_w)
            for span, target in ((hood, "body"), (roof, "cabin"), (deck, "body")):
                if span:
                    put([(a, span[0]), (a, span[1])], [(b, span[0]), (b, span[1])], "top", target)

    def two_tone(put):
        for view in ("left", "right"):
            put([(door[0], lower_z[0]), (door[1], lower_z[0])], [(door[0], lower_z[1]), (door[1], lower_z[1])], view)
        if roof:
            w = d.gh.half(d.gh.roof - 0.5) - 0.55
            put([(-w, roof[0]), (-w, roof[1])], [(w, roof[0]), (w, roof[1])], "top", "cabin")

    def getaway(put):
        lo, hi = side_z
        for view in ("left", "right"):
            # a torn slash, thin at the front, opening toward the back
            y0, y1 = slash
            n = 9
            low = [(y0 + (y1 - y0) * i / n, lo + (hi - lo) * (0.62 - 0.6 * i / n) + (0.1 if i % 2 else -0.05)) for i in range(n + 1)]
            high = [(p[0] + 0.35, lo + (hi - lo) * (0.7 + 0.3 * i / n) + (0.08 if i % 2 else -0.04)) for i, p in enumerate(low)]
            put(low, high, view)
        m = (hood[0] + hood[1]) / 2
        put([(-2.0, m - 0.5), (0, m - 0.05), (2.0, m - 0.9)], [(-2.1, m - 0.1), (0, m + 0.35), (2.3, m - 0.35)], "top")

    def squad(put):
        lo, hi = side_z
        a, b = door
        for view in ("left", "right"):
            for i in range(3):
                y = a + (b - a) * (0.16 + 0.2 * i)
                w, lean = 0.55, 0.8
                mid = (lo + hi) / 2
                put([(y, lo), (y + lean, mid), (y, hi)], [(y + w, lo), (y + w + lean, mid), (y + w, hi)], view)
        for i in range(2):
            y = hood[0] + (hood[1] - hood[0]) * (0.25 + 0.38 * i)
            put([(-1.7, y + 0.75), (0, y), (1.7, y + 0.75)], [(-1.7, y + 1.2), (0, y + 0.45), (1.7, y + 1.2)], "top")

    add("LiveryStripes", stripes)
    add("LiveryTwoTone", two_tone)
    add("LiveryGetaway", getaway)
    add("LiverySquad", squad)


# ---- the sedan (and the patrol car) ---------------------------------------------------------------------

def sedan(name="Sedan", length=15.0, paint=style.CAR_COLORS[0], police=False):
    d = c.start(name, 7.4, 2.4, length, 3.0, 1.6, 1.5, 0.5, 0.04, paint=paint)
    hy, hz = d.hy, d.hz
    c.body(d, top=[(-hy, 0.95), (-hy + 0.9, 1.08), (-hy + 2.6, 1.24), (-3.6, 1.38), (0, 1.42), (4.2, 1.42), (hy - 1.2, 1.4), (hy, 1.32)],
           half=[(-hy, 3.25), (-hy + 1.2, 3.52), (-hy + 3, 3.62), (0, 3.68), (hy - 3, 3.62), (hy - 1, 3.5), (hy, 3.3)],
           bottom=[(-hy, -1.35), (-hy + 1.6, -1.6), (0, -1.65), (hy - 1.6, -1.6), (hy, -1.25)],
           square=4.6, tuck=0.06, tumble=0.07, bow=(0.6, 0.45), fillet=0.28, hump=(0.05, 0.05), swell=(0.16, 0.18),
           crease=(0.55, 0.07), crown=0.16)
    c.greenhouse(d, front=[(0.8, -4.35), (1.35, -3.9), (3.0, -2.55), (4.4, -1.55)], rear=[(0.8, 5.0), (1.35, 4.75), (3.0, 3.95), (4.4, 2.95)],
                 half=[(0.8, 3.36), (1.4, 3.32), (4.4, 2.75)], roof=4.42, bow=(0.7, 0.5), fillet=0.42)
    zl, zh = 1.72, 3.95
    pl = d.cabin_offset
    c.windows(d, sides=[
        c.rounded([(-2.85, zl), (pl - 0.12, zl), (pl - 0.12, zh), (-1.4, zh)], 0.16),
        c.rounded([(pl + 0.28, zl), (3.75, zl), (2.85, zh), (pl + 0.28, zh)], 0.16),
    ], front=c.rounded([(-2.7, 1.7), (2.7, 1.7), (2.28, 4.02), (-2.28, 4.02)], 0.22),
        rear=c.rounded([(-2.6, 1.82), (2.6, 1.82), (2.2, 3.98), (-2.2, 3.98)], 0.22))
    c.tub(d, -0.75, -2.9, 3.9)
    c.arches(d)
    c.cockpit(d, -2.6, 1.15, rear=2.25, rear_wide=4.6, color=c.DARK if police else c.CREAM)

    # face: slim lamps running into a wide grille, a black lower intake
    c.patch(d, "Grille", "Dark", c.rounded([(-1.65, 0.12), (1.65, 0.12), (1.8, 0.68), (-1.8, 0.68)], 0.14), "front", h=0.04, color=c.DARK)
    for k in range(3):
        c.ribbon(d, "Slat", "Chrome", [(-1.62, 0.26 + k * 0.14), (1.62, 0.26 + k * 0.14)], 0.055, "front", h=0.085, color=c.CHROME)
    c.patch(d, "Badge", "Chrome", c.ellipse(0, 0.4, 0.2, 0.2), "front", h=0.14, color=c.CHROME, step=0.08)
    lamp_pair(d, "front", c.rounded([(1.95, 0.2), (2.95, 0.26), (3.0, 0.64), (2.02, 0.64)], 0.12), "Headlight", "Headlight")
    c.patch(d, "Intake", "Dark", c.rounded([(-2.0, -1.0), (2.0, -1.0), (1.8, -0.62), (-1.8, -0.62)], 0.14), "front", h=0.035, color=c.DARK)
    lamp_pair(d, "front", c.ellipse(2.42, -0.8, 0.2, 0.14), "Fog", "Plate", keep=False, housing=0.12, h=0.08)
    # tail: wrapped lamps joined by a chrome bar
    lamp_pair(d, "rear", c.rounded([(1.6, 0.42), (2.98, 0.4), (3.0, 0.9), (1.7, 0.95)], 0.14), "Taillight", "Taillight")
    c.ribbon(d, "TailBar", "Chrome", [(-1.42, 0.8), (1.42, 0.8)], 0.1, "rear", h=0.06, color=c.CHROME)
    c.patch(d, "Valance", "Dark", c.rounded([(-2.5, -1.12), (2.5, -1.12), (2.3, -0.62), (-2.3, -0.62)], 0.16), "rear", h=0.035, color=c.DARK)
    c.plates(d, -0.24, 0.26, front=not police)
    c.exhausts(d, [(-2.0, -1.12), (2.0, -1.12)], radius=0.17, y=hy - 0.32)

    clear = d.wheel_y - d.arch - 0.3
    both(d, lambda s, view, sx: c.field(d, "Sill", "Cladding", [(-clear, -1.5), (clear, -1.5)], [(-clear, -1.16), (clear, -1.16)], view,
                                        h=0.06, color=c.CLADDING))
    c.seams(d, [
        [(-3.0, 1.2), (-3.05, 0.4), (-2.95, -1.05)],
        [(pl + 0.08, 1.25), (pl + 0.08, -1.05)],
        [(3.55, 1.2), (3.3, 0.5), (2.7, -0.4), (2.6, -1.05)],
    ])
    c.seams(d, [[(-2.75, -hy + 0.95), (-2.95, -3.9)], [(2.75, -hy + 0.95), (2.95, -3.9)],
                [(-2.7, 5.3), (-2.6, hy - 0.6)], [(2.7, 5.3), (2.6, hy - 0.6)]], view="top")
    c.handles(d, [(-0.35, 0.82), (2.75, 0.82)])
    c.mirrors(d, -2.6, 1.8)
    c.wheels(d, "steel" if police else "twin", c.SILVER)

    if police:
        navy = style.PALETTE["PoliceNavy"]
        both(d, lambda s, view, sx: c.field(d, "DoorStripe", "PoliceNavy", [(-clear, -0.45), (clear, -0.45)], [(-clear, 0.3), (clear, 0.3)],
                                            view, h=0.02, color=navy))
        # a five-pointed star on each front door, over the band
        star = [V((-1.45 + (0.62 if k % 2 == 0 else 0.27) * math.sin(k * math.pi / 5), -0.08 + (0.62 if k % 2 == 0 else 0.27) * math.cos(k * math.pi / 5)))
                for k in range(10)]
        both(d, lambda s, view, sx: c.patch(d, "Star", "Plate", star, view, h=0.06, step=0.12))
        z = d.cabin_top - 0.1
        y = pl + 0.15
        c.box(d, "BarFeet", "Dark", (3.6, 0.5, 0.3), (0, y, z - 0.02), color=c.DARK, width=0.08)
        c.box(d, "BarBase", "Dark", (4.9, 1.15, 0.2), (0, y, z + 0.2), color=c.DARK, width=0.08)
        for sx, siren in ((1, "SirenRed"), (-1, "SirenBlue")):
            c.box(d, siren, siren, (2.05, 1.0, 0.42), (sx * 1.32, y, z + 0.5), width=0.17, segments=4, keep=True)
        c.box(d, "BarMid", "Plate", (0.5, 0.9, 0.36), (0, y, z + 0.47), width=0.1)
        # the push bar
        for sx in (1, -1):
            c.box(d, "PushPost", "Dark", (0.24, 0.34, 1.75), (sx * 1.25, -hy - 0.5, -0.3), color=c.DARK, width=0.08)
            c.box(d, "PushArm", "Dark", (0.2, 0.9, 0.2), (sx * 1.25, -hy - 0.1, -0.75), color=c.DARK, width=0.05)
        for zz, w in ((0.42, 3.5), (-0.3, 2.9), (-0.95, 3.5)):
            c.box(d, "PushRail", "Dark", (w, 0.24, 0.22), (0, -hy - 0.56, zz), color=c.DARK, width=0.08)
        d.part("Aerial", style.tube([(1.6, 5.3, 1.2), (1.6, 5.9, 3.5)], 0.03, 6), "Dark", color=c.DARK)
    else:
        liveries(d, hood=(-hy + 0.45, -4.25), roof=(-1.05, 2.45), deck=(5.3, hy - 0.45), side_z=(-0.85, 0.75), lower_z=(-1.02, 0.05),
                 door=(-clear, clear), slash=(-clear, clear))
    return c.finish(d)


# ---- the van -----------------------------------------------------------------------------------------------

def van():
    d = c.start("Van", 8.4, 3.0, 17.0, 4.4, 1.8, 1.7, 0.78, 0.1, paint=style.CAR_COLORS[1])
    hy, hz = d.hy, d.hz
    c.body(d, top=[(-hy, 1.1), (-hy + 0.8, 1.32), (-hy + 2.2, 1.55), (-5.0, 1.75), (-3, 1.8), (hy - 0.6, 1.8), (hy, 1.75)],
           half=[(-hy, 3.75), (-hy + 1.2, 4.02), (-4, 4.14), (hy - 1, 4.14), (hy, 4.02)],
           bottom=[(-hy, -1.55), (-hy + 1.4, -1.85), (0, -1.9), (hy - 1.2, -1.85), (hy, -1.6)],
           square=6.0, tuck=0.04, tumble=0.02, bow=(1.0, 0.12), fillet=0.4, swell=(0.12, 0.12), crease=(0.75, 0.06), crown=0.08)
    c.greenhouse(d, front=[(1.0, -6.3), (1.6, -5.8), (3.6, -4.45), (6.0, -3.2)], rear=[(1.0, 8.42), (6.0, 8.3)],
                 half=[(1.0, 4.02), (1.8, 3.98), (6.0, 3.62)], roof=6.0, square=11.0, bow=(0.9, 0.1), fillet=0.42, crown=0.12)
    zl, zh = 2.2, 4.75
    c.windows(d, sides=[c.rounded([(-4.35, zl), (-1.55, zl), (-1.55, zh), (-3.1, zh)], 0.2)],
              front=c.rounded([(-3.3, 2.0), (3.3, 2.0), (3.0, 5.0), (-3.0, 5.0)], 0.28),
              rear=[c.rounded([(0.35, 2.7), (2.85, 2.7), (2.75, 4.95), (0.35, 4.95)], 0.22),
                    c.rounded([(-2.85, 2.7), (-0.35, 2.7), (-0.35, 4.95), (-2.75, 4.95)], 0.22)])
    c.tub(d, -0.95, -4.9, 7.9, color=rgb(74, 74, 82))
    c.arches(d, mat="Cladding", color=c.CLADDING, lip=0.34, rise=0.12)
    c.cockpit(d, -4.2, 1.65, rear=None, color=c.CLOTH)
    for x in (1.1, -1.1):  # the two seats behind (CarFactory's RearSeats)
        c.bucket(d, x, d.cabin_offset + 2.1, hz - 1.1, c.CLOTH)

    c.patch(d, "Grille", "Dark", c.rounded([(-2.1, 0.02), (2.1, 0.02), (2.3, 0.78), (-2.3, 0.78)], 0.18), "front", h=0.05, color=c.DARK)
    for k in range(4):
        c.ribbon(d, "Slat", "Chrome", [(-2.05, 0.15 + k * 0.165), (2.05, 0.15 + k * 0.165)], 0.06, "front", h=0.095, color=c.CHROME)
    c.patch(d, "Badge", "Chrome", c.ellipse(0, 0.4, 0.27, 0.27), "front", h=0.15, color=c.CHROME, step=0.08)
    lamp_pair(d, "front", c.rounded([(2.5, 0.0), (3.55, 0.05), (3.6, 0.82), (2.62, 0.8)], 0.2), "Headlight", "Headlight")
    lamp_pair(d, "front", c.rounded([(2.6, -0.28), (3.5, -0.26), (3.5, -0.12), (2.6, -0.12)], 0.06), "Blinker", "Amber", keep=False, housing=0,
              color=c.AMBER, h=0.06)
    # black bumpers, front and back
    c.field(d, "Bumper", "Cladding", [(-3.6, -1.45), (3.6, -1.45)], [(-3.62, -0.55), (3.62, -0.55)], "front", h=0.2, sink=0.05, color=c.CLADDING)
    c.field(d, "Bumper", "Cladding", [(-3.8, -1.45), (3.8, -1.45)], [(-3.82, -0.65), (3.82, -0.65)], "rear", h=0.22, sink=0.05, color=c.CLADDING)
    c.box(d, "Step", "Cladding", (3.4, 0.5, 0.12), (0, hy + 0.1, -0.6), color=c.CLADDING, width=0.05)
    for sx in (1, -1):
        c.patch(d, f"Taillight{'L' if sx > 0 else 'R'}", "Taillight", [V((sx * p[0], p[1])) for p in c.rounded([(3.3, -0.35), (3.78, -0.35), (3.78, 1.3), (3.3, 1.3)], 0.16)],
                "rear", h=0.1, keep=True, dome=0.03)
    c.plates(d, -0.98, 0.15)
    c.exhausts(d, [(-2.6, -1.6)], radius=0.18, y=hy - 0.2)
    clear = d.wheel_y - d.arch - 0.4
    both(d, lambda s, view, sx: c.field(d, "Sill", "Cladding", [(-clear, -1.72), (clear, -1.72)], [(-clear, -1.2), (clear, -1.2)], view,
                                        h=0.07, color=c.CLADDING))
    both(d, lambda s, view, sx: c.field(d, "SideTrim", "Cladding", [(-clear, -0.5), (clear, -0.5)], [(-clear, -0.24), (clear, -0.24)], view,
                                        h=0.06, color=c.CLADDING))
    c.seams(d, [[(-4.3, 1.7), (-4.45, 0.6), (-4.0, -0.15), (-3.85, -1.12)], [(-1.35, 1.7), (-1.35, -1.12)], [(3.3, 1.7), (3.3, -1.12)]])
    c.seams(d, [[(-1.35, 1.95), (-1.35, 5.35)], [(3.3, 1.95), (3.3, 5.35)], [(-1.35, 5.35), (3.3, 5.35)]], target="cabin")
    # the sliding door's rail, and the roof's ribs
    both(d, lambda s, view, sx: c.ribbon(d, "Rail", "Dark", [(3.5, 2.05), (7.6, 2.05)], 0.12, view, "cabin", h=0.04, color=c.DARK))
    for x in (-2.2, -1.1, 0, 1.1, 2.2):
        c.ribbon(d, "Rib", "Paint", [(x, -2.0), (x, 7.6)], 0.26, "top", "cabin", h=0.06, color=d.paint)
    c.seams(d, [[(0, -0.6), (0, 1.75)]], view="rear")
    c.seams(d, [[(0, 1.95), (0, 5.4)]], view="rear", target="cabin")
    c.patch(d, "DoorPull", "Dark", c.rounded([(0.16, 1.0), (0.42, 1.0), (0.42, 1.55), (0.16, 1.55)], 0.06), "rear", h=0.12, color=c.DARK, step=0.1)
    c.handles(d, [(-1.85, 0.95), (-0.75, 0.95)], color=c.DARK, mat="Dark")
    c.mirrors(d, -4.2, 2.75, reach=0.55, size=(0.6, 0.42, 1.0), color=c.CLADDING)
    c.wheels(d, "steel", c.SILVER, width=1.55)
    liveries(d, hood=(-hy + 1.1, -6.0), roof=(-2.2, 7.5), deck=None, side_z=(-0.1, 1.4), lower_z=(-0.16, 0.6), door=(-clear, clear),
             slash=(-clear, clear), bonnet_w=0.9)
    return c.finish(d)


# ---- the supercars ----------------------------------------------------------------------------------------

def aero(d, z, y, chord=1.35, arch=0.0):
    """The aero kit's wing: a cambered blade on swan-neck struts with end plates (AeroWing, hidden
    until the garage fits it)."""
    w = d.hx - 0.75
    rings = []
    for i in range(13):
        x = -w + 2 * w * i / 12
        lift = arch * (1 - (x / w) ** 2)
        ring = []
        for u, t in ((0, 0), (0.12, 0.09), (0.4, 0.13), (0.75, 0.08), (1, 0.01), (0.75, -0.02), (0.4, -0.02), (0.12, -0.04)):
            ring.append((x, y - chord / 2 + u * chord, z + 1.05 + lift + t + 0.16 * u))
        rings.append(ring)
    blade = d.part("AeroWing", style.loft(rings), "Carbon", color=c.CARBON, keep=True, smooth=True)
    c.sharpen(blade, 40)
    for sx in (1, -1):
        c.box(d, "AeroWing", "Carbon", (0.1, chord + 0.35, 0.62), (sx * (w + 0.03), y + 0.05, z + 1.05), color=c.CARBON, width=0.03, keep=True)
        d.part("AeroWing", style.loft([[(sx * 1.5 - 0.07, yy - b, zz), (sx * 1.5 + 0.07, yy - b, zz), (sx * 1.5 + 0.07, yy + b, zz),
                                        (sx * 1.5 - 0.07, yy + b, zz)] for yy, zz, b in ((y - 0.5, z - 0.35, 0.32), (y - 0.45, z + 0.5, 0.2), (y - 0.1, z + 1.12 + arch * 0.8, 0.26))]),
               "Carbon", color=c.CARBON, keep=True)


def edge_y(d, view, x, z):
    """Where the nose or tail is at this height."""
    return c.onto(d, view)(x, z + 0.3, (0, z + 0.4))[0].y


def blade(d, name, view, z, width, reach, depth):
    """A flat carbon blade under the nose or tail that follows its curve."""
    s = -1 if view == "front" else 1
    n = 20
    xs = [width * (i / n - 0.5) for i in range(n + 1)]
    ys = [edge_y(d, view, x, z) + s * reach * (1 - (2 * abs(x) / width) ** 6 * 0.8) for x in xs]
    rings = [[(x, y, z - 0.06), (x, y, z + 0.06), (x, y - s * depth, z + 0.06), (x, y - s * depth, z - 0.06)] for x, y in zip(xs, ys)]
    style.polish(d.part(name, style.loft(rings), "Carbon", color=c.CARBON), width=0.03, segments=2)


def splitter(d, z, width, reach=0.22):
    blade(d, "Splitter", "front", z, width, reach, 1.4)


def diffuser(d, z, width, fins=5):
    blade(d, "Diffuser", "rear", z, width, 0.12, 1.4)
    for k in range(fins):
        x = (k - (fins - 1) / 2) * (width - 0.6) / (fins - 1)
        c.box(d, "Fin", "Carbon", (0.09, 1.2, 0.42), (x, edge_y(d, "rear", x, z) - 0.5, z - 0.12), color=c.CARBON, width=0.03)


def super_common(d, seat, dash, floor=-0.7):
    c.cockpit(d, dash[0], dash[1], color=seat, wheel_r=0.45)
    clear = d.wheel_y - d.arch - 0.25
    z = -d.hz
    both(d, lambda s, view, sx: c.field(d, "Skirt", "Carbon", [(-clear, z - 0.12), (clear, z - 0.12)], [(-clear, z + 0.22), (clear, z + 0.22)], view,
                                        h=0.12, sink=0.05, color=c.CARBON))
    return clear


def kestrel():
    """Mid-engine wedge: pointed nose, cabin forward, buttresses over a louvred engine deck."""
    d = c.start("Kestrel", 7.8, 2.0, 15.4, 1.9, 1.2, 1.45, 0.36, -0.02, 0.8, paint=style.CAR_COLORS[0])
    d.arch = d.wheel_radius + 0.2
    hy, hz = d.hy, d.hz
    c.body(d, top=[(-hy, 0.0), (-hy + 0.8, 0.42), (-hy + 2.4, 0.82), (-3.9, 1.05), (-2.2, 1.14), (2.5, 1.2), (5, 1.26), (hy - 0.9, 1.3), (hy, 1.22)],
           half=[(-hy, 3.15), (-hy + 0.8, 3.6), (-hy + 2, 3.72), (-4, 3.7), (-0.5, 3.52), (3, 3.78), (hy - 1.2, 3.76), (hy, 3.5)],
           bottom=[(-hy, -0.95), (-hy + 1.2, -1.14), (0, -1.18), (hy - 1.6, -1.12), (hy, -0.72)],
           square=5.0, waist=0.42, tuck=0.08, tumble=0.07, bow=(0.75, 0.45), fillet=0.24, hump=(0.5, 0.32), swell=(0.26, 0.26),
           crease=(0.3, 0.12), crown=0.12)
    c.greenhouse(d, front=[(0.6, -4.3), (1.1, -3.75), (2.0, -2.3), (3.1, -1.05)], rear=[(0.6, 4.6), (1.1, 3.9), (2.0, 2.7), (3.1, 1.3)],
                 half=[(0.6, 3.1), (1.2, 3.0), (3.1, 2.15)], roof=3.12, square=5.0, bow=(1.1, 0.4), fillet=0.36, crown=0.1)
    c.windows(d, sides=[c.rounded([(-2.55, 1.42), (1.45, 1.42), (0.85, 2.72), (-0.95, 2.72)], 0.14)],
              front=c.rounded([(-2.3, 1.32), (2.3, 1.32), (1.62, 2.76), (-1.62, 2.76)], 0.2),
              rear=c.rounded([(-1.7, 1.75), (1.7, 1.75), (1.45, 2.72), (-1.45, 2.72)], 0.16))
    c.tub(d, -0.8, -2.7, 1.7)
    c.arches(d, lip=0.2, rise=0.07)
    clear = super_common(d, c.DARK, (-2.2, 0.72))
    # blade lamps on the nose, a split intake with a body-color bridge
    for sx in (1, -1):
        s = "L" if sx > 0 else "R"
        o = c.rounded([(sx * 1.35, -6.95), (sx * 2.75, -6.5), (sx * 3.1, -5.75), (sx * 1.45, -6.6)], 0.1)
        c.patch(d, "Housing", "Carbon", c.grow(o, 0.12), "top", h=0.03, color=c.CARBON)
        c.patch(d, f"Headlight{s}", "Headlight", o, "top", h=0.07, keep=True)
        c.patch(d, "Intake", "Carbon", c.rounded([(sx * 0.5, -0.82), (sx * 2.45, -0.78), (sx * 2.3, -0.4), (sx * 0.5, -0.38)], 0.1), "front", h=0.03, color=c.CARBON)
        c.patch(d, "HoodVent", "Carbon", c.rounded([(sx * 0.55, -5.0), (sx * 1.45, -4.7), (sx * 1.5, -4.0), (sx * 0.7, -4.25)], 0.12), "top", h=0.025, color=c.CARBON)
        # the side scoop feeding the engine
        view = "left" if sx > 0 else "right"
        c.patch(d, "Scoop", "Carbon", c.rounded([(1.1, -0.35), (2.75, -0.35), (3.05, 0.75), (2.2, 0.8)], 0.16), view, h=0.03, color=c.CARBON)
        c.ribbon(d, "ScoopBlade", "Paint", [(1.0, -0.4), (2.15, 0.86)], 0.2, view, h=0.16, color=d.paint)
        c.ribbon(d, "Taillight" + s, "Taillight", [(sx * 0.35, 0.72), (sx * 3.1, 0.72)], 0.13, "rear", h=0.09, keep=True)
        c.ribbon(d, "TailUnder", "Carbon", [(sx * 0.3, 0.72), (sx * 3.2, 0.72)], 0.4, "rear", h=0.03, color=c.CARBON)
    for k in range(5):  # louvres over the engine
        y = 4.75 + k * 0.48
        c.ribbon(d, "Louvre", "Carbon", [(-1.35 + k * 0.06, y), (1.35 - k * 0.06, y)], 0.3, "top", h=0.05, color=c.CARBON)
    c.ribbon(d, "Lip", "Carbon", [(-3.2, hy - 0.5), (3.2, hy - 0.5)], 0.42, "top", h=0.16, color=c.CARBON)
    c.patch(d, "TailMesh", "Dark", c.rounded([(-2.7, -0.4), (2.7, -0.4), (2.9, 0.38), (-2.9, 0.38)], 0.16), "rear", h=0.025, color=c.DARK)
    c.plates(d, 0, 0.0, front=False)
    splitter(d, -1.05, 5.4)
    diffuser(d, -0.95, 5.6)
    c.exhausts(d, [(-0.42, -0.6), (0.42, -0.6)], radius=0.23, y=hy + 0.02)
    c.seams(d, [[(-2.75, 1.0), (-2.65, 0.1), (-2.5, -0.72)], [(0.95, 1.08), (0.85, 0.2), (0.55, -0.72)]])
    c.seams(d, [[(-2.4, -6.1), (-2.6, -4.4)], [(2.4, -6.1), (2.6, -4.4)]], view="top")
    c.handles(d, [(0.35, 0.62)], color=c.CARBON, mat="Carbon", long=0.6)
    c.mirrors(d, -2.35, 1.42, reach=0.42, size=(0.62, 0.5, 0.34))
    aero(d, 1.3, hy - 0.9)
    c.wheels(d, "star", c.GUNMETAL, width=1.45)
    liveries(d, hood=(-hy + 0.9, -4.1), roof=(-0.5, 0.7), deck=(4.75, hy - 0.8), side_z=(-0.7, 0.75), lower_z=(-0.75, 0.0), door=(-clear, clear),
             slash=(-clear, clear), bonnet_w=0.6)
    return c.finish(d)


def seraph():
    """Grand tourer: long hood, fastback, a tall oval grille and round lamps."""
    d = c.start("Seraph", 7.8, 2.1, 16.4, 2.0, 1.25, 1.5, 0.34, 0.1, 0.8, paint=style.CAR_COLORS[1])
    d.arch = d.wheel_radius + 0.2
    hy, hz = d.hy, d.hz
    c.body(d, top=[(-hy, 0.55), (-hy + 0.7, 0.82), (-hy + 2.2, 1.08), (-4, 1.25), (-1.5, 1.32), (3, 1.32), (6, 1.3), (hy - 0.7, 1.24), (hy, 1.12)],
           half=[(-hy, 3.1), (-hy + 0.8, 3.55), (-hy + 2.2, 3.72), (-1, 3.52), (4, 3.74), (hy - 1.4, 3.74), (hy, 3.35)],
           bottom=[(-hy, -0.95), (-hy + 1.2, -1.18), (0, -1.22), (hy - 1.4, -1.18), (hy, -0.8)],
           square=4.4, waist=0.44, tuck=0.08, tumble=0.08, bow=(0.75, 0.6), fillet=0.26, hump=(0.38, 0.28), swell=(0.24, 0.3),
           crease=(0.35, 0.09), crown=0.18)
    c.greenhouse(d, front=[(0.6, -2.9), (1.2, -2.25), (2.2, -0.95), (3.2, 0.15)], rear=[(0.6, 7.0), (1.2, 6.3), (2.2, 4.6), (3.2, 2.9)],
                 half=[(0.6, 3.05), (1.3, 2.95), (3.2, 2.2)], roof=3.28, square=4.2, bow=(1.0, 0.8), fillet=0.36, crown=0.12)
    c.windows(d, sides=[c.rounded([(-0.95, 1.52), (2.55, 1.52), (2.35, 2.85), (0.45, 2.85)], 0.16),
                        c.rounded([(2.85, 1.52), (4.1, 1.58), (3.0, 2.62), (2.7, 2.68)], 0.2)],
              front=c.rounded([(-2.15, 1.45), (2.15, 1.45), (1.5, 2.88), (-1.5, 2.88)], 0.22),
              rear=c.rounded([(-1.75, 1.6), (1.75, 1.6), (1.25, 2.82), (-1.25, 2.82)], 0.22))
    c.tub(d, -0.85, -1.3, 3.5)
    c.arches(d, lip=0.22, rise=0.08)
    clear = super_common(d, c.LEATHER, (-0.75, 0.82))
    grille = c.ellipse(0, -0.16, 1.6, 0.4, 36, 2.6)
    c.patch(d, "GrilleRim", "Chrome", c.grow(grille, 0.09), "front", h=0.05, color=c.CHROME)
    c.patch(d, "Grille", "Dark", grille, "front", h=0.075, color=c.DARK)
    for k in range(9):
        x = -1.28 + k * 0.32
        tall = 0.32 * (1 - (x / 1.6) ** 2) ** 0.4
        c.ribbon(d, "GrilleBar", "Chrome", [(x, -0.16 - tall), (x, -0.16 + tall)], 0.06, "front", h=0.11, color=c.CHROME, step=0.15)
    lamp_pair(d, "front", c.ellipse(2.45, 0.06, 0.36, 0.3), "Headlight", "Headlight", h=0.12, dome=0.08)
    c.ribbon(d, "Chin", "Dark", [(-2.2, -0.76), (2.2, -0.76)], 0.16, "front", h=0.03, color=c.DARK)
    # two round lamps a side
    for sx in (1, -1):
        for x in (1.55, 2.45):
            o = c.ellipse(sx * x, 0.4, 0.31, 0.31)
            c.patch(d, "LampRing", "Chrome", c.grow(o, 0.08), "rear", h=0.05, color=c.CHROME, step=0.12)
            c.patch(d, "Taillight" + ("L" if sx > 0 else "R"), "Taillight", o, "rear", h=0.1, keep=True, dome=0.05, step=0.12)
        view = "left" if sx > 0 else "right"
        o = c.rounded([(-3.35, -0.1), (-2.35, -0.05), (-2.2, 0.55), (-3.15, 0.5)], 0.14)
        c.patch(d, "FenderVent", "Dark", o, view, h=0.03, color=c.DARK)
        for k in range(3):
            c.ribbon(d, "VentBar", "Chrome", [(-3.2 + k * 0.03, 0.05 + k * 0.17), (-2.35 + k * 0.03, 0.08 + k * 0.17)], 0.05, view, h=0.07, color=c.CHROME)
        c.patch(d, "HoodVent", "Dark", c.rounded([(sx * 0.9, -5.2), (sx * 1.45, -5.1), (sx * 1.55, -3.9), (sx * 1.05, -4.0)], 0.14), "top", h=0.025, color=c.DARK)
    c.ribbon(d, "TailSpoiler", "Paint", [(-2.4, hy - 0.75), (2.4, hy - 0.75)], 0.5, "top", h=0.15, color=d.paint)
    c.patch(d, "Valance", "Carbon", c.rounded([(-2.3, -0.82), (2.3, -0.82), (2.4, -0.42), (-2.4, -0.42)], 0.14), "rear", h=0.03, color=c.CARBON)
    c.plates(d, 0, -0.05, front=False)
    splitter(d, -1.1, 4.8, reach=0.1)
    diffuser(d, -1.02, 4.8)
    c.exhausts(d, [(-2.0, -0.68), (-1.5, -0.68), (1.5, -0.68), (2.0, -0.68)], radius=0.18, y=hy - 0.12)
    c.seams(d, [[(-1.15, 1.2), (-1.2, 0.3), (-1.0, -0.78)], [(2.7, 1.25), (2.75, 0.4), (2.35, -0.3), (2.25, -0.78)]])
    c.seams(d, [[(-2.3, -hy + 1.5), (-2.65, -2.9)], [(2.3, -hy + 1.5), (2.65, -2.9)]], view="top")
    both(d, lambda s, view, sx: c.ribbon(d, "Molding", "Chrome", [(-1.2, 1.34), (4.6, 1.42)], 0.07, view, "cabin", h=0.05, color=c.CHROME))
    c.handles(d, [(2.1, 0.72)], long=0.65)
    c.mirrors(d, -0.85, 1.55, reach=0.4, size=(0.58, 0.48, 0.38))
    aero(d, 1.2, hy - 1.0, arch=0.12)
    c.wheels(d, "multi", c.CHROME, width=1.45)
    liveries(d, hood=(-hy + 1.1, -2.75), roof=(0.85, 1.9), deck=(6.95, hy - 1.1), side_z=(-0.75, 0.8), lower_z=(-0.8, 0.0), door=(-2.1, clear),
             slash=(-clear, clear), bonnet_w=0.62)
    return c.finish(d)


def voltaic():
    """Electric hypercar: a teardrop canopy between tall fenders, light bars, flying buttresses."""
    d = c.start("Voltaic", 8.0, 1.9, 16.0, 1.85, 1.15, 1.45, 0.34, -0.03, 0.75, paint=style.CAR_COLORS[4])
    d.arch = d.wheel_radius + 0.2
    hy, hz = d.hy, d.hz
    c.body(d, top=[(-hy, 0.12), (-hy + 0.7, 0.42), (-hy + 2.2, 0.68), (-4.2, 0.85), (-2, 0.95), (2, 1.02), (5, 1.02), (hy - 0.8, 1.02), (hy, 0.85)],
           half=[(-hy, 3.3), (-hy + 0.8, 3.7), (-5.3, 3.82), (-1.5, 3.4), (1, 3.42), (4, 3.82), (hy - 1.0, 3.78), (hy, 3.5)],
           bottom=[(-hy, -0.92), (-hy + 1.0, -1.1), (0, -1.14), (hy - 1.8, -1.08), (hy, -0.5)],
           square=5.0, waist=0.42, tuck=0.1, tumble=0.07, bow=(0.8, 0.5), fillet=0.24, hump=(0.72, 0.6), swell=(0.26, 0.26),
           crease=(0.15, 0.16), crown=0.1)
    c.greenhouse(d, front=[(0.5, -4.7), (1.0, -4.1), (1.9, -2.6), (3.0, -1.15)], rear=[(0.5, 6.0), (1.0, 5.1), (1.9, 3.3), (3.0, 1.6)],
                 half=[(0.5, 2.75), (1.1, 2.68), (3.0, 1.85)], roof=3.0, square=3.2, bow=(1.5, 1.4), fillet=0.4, crown=0.1)
    c.windows(d, sides=[c.rounded([(-2.1, 1.35), (2.3, 1.35), (1.25, 2.5), (-0.75, 2.5)], 0.24)],
              front=c.rounded([(-1.95, 1.22), (1.95, 1.22), (1.2, 2.6), (-1.2, 2.6)], 0.3),
              rear=c.rounded([(-1.35, 1.5), (1.35, 1.5), (1.0, 2.5), (-1.0, 2.5)], 0.24))
    c.tub(d, -0.75, -2.8, 1.9, margin=0.35)
    c.arches(d, lip=0.2, rise=0.07)
    clear = super_common(d, rgb(226, 228, 232), (-2.3, 0.62))
    c.field(d, "Mask", "Carbon", [(-2.85, -0.36), (2.85, -0.36)], [(-2.85, -0.02), (2.85, -0.02)], "front", h=0.03, color=c.CARBON)
    for sx in (1, -1):
        s = "L" if sx > 0 else "R"
        view = "left" if sx > 0 else "right"
        c.ribbon(d, f"Headlight{s}", "Headlight", [(sx * 0.1, -0.2), (sx * 2.2, -0.2), (sx * 2.75, -0.12)], 0.11, "front", h=0.08, keep=True)
        c.ribbon(d, f"Taillight{s}", "Taillight", [(sx * 0.05, 0.55), (sx * 2.6, 0.55), (sx * 3.2, 0.68)], 0.12, "rear", h=0.1, keep=True)
        c.patch(d, "Intake", "Carbon", c.rounded([(sx * 0.35, -0.84), (sx * 2.6, -0.8), (sx * 2.75, -0.5), (sx * 0.35, -0.5)], 0.1), "front", h=0.03, color=c.CARBON)
        c.patch(d, "Scoop", "Carbon", c.rounded([(0.6, -0.5), (2.9, -0.5), (3.15, 0.42), (1.8, 0.5)], 0.2), view, h=0.03, color=c.CARBON)
        c.ribbon(d, "Blade", "Rim", [(-2.4, -0.72), (0.4, -0.62), (1.9, 0.6)], 0.12, view, h=0.1, color=c.GOLD)
        c.ribbon(d, "Buttress", "Paint", [(sx * 1.55, 2.4), (sx * 2.05, 4.4), (sx * 2.5, 6.6)], lambda t: 0.42 - 0.12 * t, "top", "both", h=0.2, sink=0.08, color=d.paint)
    c.field(d, "TailMask", "Carbon", [(-3.0, -0.22), (3.0, -0.22)], [(-3.1, 0.7), (3.1, 0.7)], "rear", h=0.03, color=c.CARBON)
    # the dorsal fin
    fin = d.part("Fin", style.extrude_profile([(1.6, 2.4), (3.3, 1.6), (5.1, 0.8), (6.9, 0.8), (7.05, 1.25), (5.1, 1.42), (3.3, 2.08), (2.0, 2.62)], 0.12), "Paint", color=d.paint)
    style.polish(fin, width=0.05, segments=2)
    c.plates(d, 0, 0.12, front=False)
    splitter(d, -1.02, 5.6)
    diffuser(d, -0.85, 6.0, fins=7)
    c.seams(d, [[(-2.3, 0.85), (-2.35, 0.0), (-2.15, -0.62)], [(1.2, 0.9), (1.0, 0.2), (0.4, -0.45)]])
    c.mirrors(d, -2.2, 1.3, reach=0.55, size=(0.56, 0.52, 0.26))
    aero(d, 1.1, hy - 0.8)
    c.wheels(d, "swirl", c.GOLD, width=1.45)
    liveries(d, hood=(-hy + 0.9, -4.6), roof=(-0.6, 0.7), deck=(6.2, hy - 0.5), side_z=(-0.65, 0.55), lower_z=(-0.7, -0.1), door=(-clear, clear),
             slash=(-clear, clear), bonnet_w=0.5)
    return c.finish(d)


# ---- the boat and the plane -------------------------------------------------------------------------------

def craft(module, name):
    """boat.py's or plane.py's model, its parts named like the cars'."""
    import importlib

    coll = importlib.import_module(module).build(fresh=False)
    for obj in list(coll.objects):
        if obj.type == "MESH":
            obj.name = obj.data.name = f"{name}_{obj.name.split('.')[0]}"
    print(name, sum(len(p.vertices) - 2 for o in coll.objects if o.type == "MESH" for p in o.data.polygons), "tris:",
          sorted(o.name.split("_", 1)[1] for o in coll.objects if o.type == "MESH"))
    return bpy.data.objects[name]


# ---- the rims -------------------------------------------------------------------------------------------------

def rims():
    """One of each rim (bright and dark halves), centered on its hub, for CarFactory to fit."""
    coll = style.collection("Rims")
    root = bpy.data.objects.new("Rims", None)
    coll.objects.link(root)
    for i, kind in enumerate(RIMS):
        metal, dark = c.rim(kind)
        for suffix, bm, color in (("", metal, c.SILVER), ("Dark", dark, c.DARK)):
            name = "Wheel" + kind.capitalize() + suffix  # (Wheel..: roblox_export notes the hub as its pivot)
            style.SURFACES[f"Rims{suffix}"] = style.SURFACES["Hubcap" if not suffix else "Dark"]
            obj = style.object_from_bmesh(f"Rims_{name}", bm, f"Rims{suffix}", coll, parent=root, color=color)
            for poly in obj.data.polygons:
                poly.use_smooth = True
            c.sharpen(obj, 32)
            obj.location = (0, i * 4.0, 0)
    bpy.context.view_layer.update()
    print("Rims:", max(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in root.children), "tris at most")
    return root


# ---- export ---------------------------------------------------------------------------------------------------

BUILDERS = {
    "Sedan": sedan,
    "Police": lambda: sedan("Police", 15.5, style.PALETTE["PoliceWhite"], police=True),
    "Van": van,
    "Kestrel": kestrel,
    "Seraph": seraph,
    "Voltaic": voltaic,
    "Boat": lambda: craft("boat", "Boat"),
    "Plane": lambda: craft("plane", "Plane"),
    "Rims": rims,
}


def manifest(root):
    # (somewhere of its own: art/export/roblox has the older models' files)
    roblox_export.OUT_DIR = tempfile.mkdtemp()
    roblox_export.dump(root, root.name)
    path = os.path.join(roblox_export.OUT_DIR, f"{root.name}.json")
    with open(path) as f:
        data = json.load(f)
    os.remove(path)
    parts = []
    for p in data["parts"]:
        pos = p["positions"]
        entry = {"name": p["name"], "color": p["color"], "kind": p["kind"], "center": p["center"],
                 "size": [round(2 * max(pos[i::3]), 3) for i in range(3)]}
        if "pivot" in p:
            entry["pivot"] = p["pivot"]
        parts.append(entry)
    return {"name": root.name, "parts": parts}


def previews(roots, out, shots, livery=None):
    views = {"front": ((-14, 7, -19), 1.0), "rear": ((15, 8, 19), 1.0), "side": ((-30, 3, 0), 1.3), "top": ((-9, 14, -9), 1.0), "close": ((-9, 3.4, -11), 1.0)}
    for mat in bpy.data.materials:
        if mat.name.startswith("Glass"):
            next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Alpha"].default_value = 0.55
    for root in roots:
        for other in roots:
            for o in other.children:
                o.hide_render = other is not root or ("Livery" in o.name and not o.name.endswith(livery or "?")) or "AeroWing" in o.name
        root.location = (0, 0, 2.8)
        bpy.context.view_layer.update()
        for shot in shots:
            at, _ = views[shot]
            far = {"Van": 1.2, "Boat": 1.4, "Plane": 2.1}.get(root.name, 1.0)
            at = tuple(v * far for v in at)
            if bpy.data.objects.get("KitSun"):
                bpy.data.objects["KitSun"].data.energy = 2.2
            kit.shoot(out, f"{root.name}_{livery or shot}", at, (0, 2.6, 0), lens=48, size=(1100, 640))
        root.location = (0, 0, 0)
    for root in roots:
        for o in root.children:
            o.hide_render = False


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    only = args[args.index("only") + 1].split(",") if "only" in args else list(BUILDERS)
    style.reset_scene()
    roots = [BUILDERS[name]() for name in BUILDERS if name in only]
    if "preview" in args:
        out = args[args.index("preview") + 1]
        shots = args[args.index("shots") + 1].split(",") if "shots" in args else ["front", "rear"]
        previews([r for r in roots if r.name != "Rims"], out, shots, args[args.index("livery") + 1] if "livery" in args else None)
    if "export" in args:
        export(roots)
    return roots


def export(roots):
    """Everything in one FBX, with its manifest beside it."""
    bpy.ops.object.select_all(action="DESELECT")
    for root in roots:
        for o in root.children:
            o.hide_render = o.hide_viewport = False
            o.select_set(True)
    folder = os.path.join(style.EXPORT_DIR, "bundles")
    path = os.path.join(folder, "Vehicles.fbx")
    bpy.ops.export_scene.fbx(filepath=path, use_selection=True, object_types={"MESH"}, apply_unit_scale=True,
                             apply_scale_options="FBX_SCALE_ALL", axis_forward="Z", axis_up="Y",
                             mesh_smooth_type="FACE", use_mesh_modifiers=True, bake_space_transform=True)
    with open(os.path.join(folder, "Vehicles.json"), "w") as f:
        json.dump([manifest(r) for r in roots], f, separators=(",", ":"))
    print(f"Vehicles.fbx: {sum(len(r.children) for r in roots)} parts, {os.path.getsize(path) // 1024} KB")


if __name__ == "__main__":
    main()
