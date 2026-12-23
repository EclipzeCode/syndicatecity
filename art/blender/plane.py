"""Plane: v0.5 polished-stylized high-wing bush plane replacing the Part-built plane in
CarFactory.buildPlane.

Sizes are Config.Vehicles.Types.Plane (6 x 4.5 x 30 chassis, RideHeight 2.6, WheelRadius 1).
CarFactory layout, in Blender axes (Roblox z = Blender y, Roblox x = -Blender x):
  tandem seats on the centerline at y -6 and -2.5 (z 0.05), crate at y +4,
  nose to y -17.8, propeller y -18.4, wing span 46 round y -3, tail at y +12.5,
  gear wheels at z -3.85: nose (0, -12), mains (+-4, -2).
The cabin is taller than the graybox (its roof is the wing root) so seated players fit inside.
Origin = Chassis center; front = -Y; left = +X. Conventions in style.py.

Parts: Fuselage, Body (owner's color: cowling, cheatline, fin, wingtips, wheel spats), Windows,
Trim, Chrome, Vinyl, Engine, Tire wheels GearWheelN/L/R (spin), Propeller (spins), Headlight,
NavRed, NavGreen.
"""

import importlib
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import coach  # noqa: E402
import style  # noqa: E402

importlib.reload(style)

RING = 32
WHEEL_Z = -3.85
AXIS_Z = 0.1  # propeller shaft height

# fuselage stations: y, width, height, center z, squareness (superellipse exponent)
STATIONS = [
    (-17.6, 2.6, 2.4, 0.1, 2.0),
    (-17.0, 3.8, 3.4, 0.15, 2.3),
    (-15.5, 5.0, 4.1, 0.2, 2.6),
    (-13.0, 5.7, 4.5, 0.25, 2.8),
    (-11.0, 5.95, 4.7, 0.3, 3.0),
    (-10.0, 6.0, 5.4, 0.6, 3.2),
    (-8.0, 6.0, 6.25, 0.9, 3.4),
    (0.0, 6.0, 6.2, 0.9, 3.4),
    (2.0, 5.6, 5.5, 1.0, 3.1),
    (5.0, 4.8, 4.1, 1.2, 2.8),
    (8.5, 3.6, 2.9, 1.4, 2.6),
    (12.0, 2.3, 2.0, 1.6, 2.4),
    (15.5, 0.9, 1.0, 1.8, 2.2),
]
COWL_END = -11.0


def params(y):
    """Station values at y, cubic Hermite through the table so the skin has no creases."""
    ys = [s[0] for s in STATIONS]
    y = min(max(y, ys[0]), ys[-1])
    i = max(0, min(len(ys) - 2, next(k for k in range(len(ys) - 1) if y <= ys[k + 1])))
    y0, y1 = ys[i], ys[i + 1]
    t = (y - y0) / (y1 - y0)
    h00, h10, h01, h11 = 2 * t**3 - 3 * t**2 + 1, t**3 - 2 * t**2 + t, -2 * t**3 + 3 * t**2, t**3 - t**2
    out = []
    for k in range(1, 5):
        p = [s[k] for s in STATIONS]

        def slope(j):
            a, b = max(j - 1, 0), min(j + 1, len(ys) - 1)
            return (p[b] - p[a]) / (ys[b] - ys[a])

        m0, m1 = slope(i) * (y1 - y0), slope(i + 1) * (y1 - y0)
        out.append(h00 * p[i] + h10 * m0 + h01 * p[i + 1] + h11 * m1)
    return out


def skin(y, theta, out=0.0):
    w, h, zc, n = params(y)
    c, s = math.cos(theta), math.sin(theta)
    x = w / 2 * math.copysign(abs(c) ** (2 / n), c)
    z = h / 2 * math.copysign(abs(s) ** (2 / n), s)
    if out:
        ln = math.hypot(x, z) or 1
        x, z = x + x / ln * out, z + z / ln * out
    return (x, y, zc + z)


def fuselage_rings(y0, y1, count):
    return [[skin(y0 + (y1 - y0) * i / (count - 1), k / RING * math.tau) for k in range(RING)]
            for i in range(count)]


def patch(y0, y1, th0, th1, out=0.025, thick=0.035, ny=10, nth=8):
    """A thin panel lying on the skin between y0..y1 and angles th0..th1 (either may be a
    function of y) - windows, stripes, door lines."""
    rings = []
    for i in range(ny):
        y = y0 + (y1 - y0) * i / (ny - 1)
        a = th0(y) if callable(th0) else th0
        b = th1(y) if callable(th1) else th1
        arc = [a + (b - a) * k / (nth - 1) for k in range(nth)]
        rings.append([skin(y, t, out) for t in arc] + [skin(y, t, out + thick) for t in reversed(arc)])
    return style.loft(rings)


def mirror_theta(t):
    return math.pi - t


def airfoil(chord, thick, le_y, z, camber=0.03, count=12):
    """Ring of (y, z) round a cambered airfoil, leading edge at le_y."""
    def yt(u):
        return 5 * thick * (0.2969 * math.sqrt(u) - 0.126 * u - 0.3516 * u**2 + 0.2843 * u**3 - 0.1036 * u**4)

    us = [0.5 * (1 - math.cos(math.pi * i / count)) for i in range(count + 1)]
    upper = [(le_y + u * chord, z + camber * chord * 4 * u * (1 - u) + yt(u) * chord) for u in reversed(us)]
    lower = [(le_y + u * chord, z + camber * chord * 4 * u * (1 - u) - yt(u) * chord) for u in us[1:-1]]
    return upper + lower


# ---- parts -----------------------------------------------------------------------------

def solid_between(y0, y1, th0, th1, r0, r1, ny=10, nth=14):
    """A block of the cabin wall: from r0 to r1 of the way out from the middle of the fuselage."""
    rings = []
    for i in range(ny):
        y = y0 + (y1 - y0) * i / (ny - 1)
        arc = [th0 + (th1 - th0) * k / (nth - 1) for k in range(nth)]
        zc = params(y)[2]

        def out(t, r):
            x, yy, z = skin(y, t)
            return (x * r, yy, zc + (z - zc) * r)

        rings.append([out(t, r0) for t in arc] + [out(t, r1) for t in reversed(arc)])
    bm = style.loft(rings)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    if bm.calc_volume(signed=True) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    return bm


WINDSCREEN = (-10.65, -8.25, 0.64, math.pi - 0.64)
SIDE_WINDOWS = ((-7.75, -4.65), (-4.15, -0.85))


def open_cabin(part, body):
    """Hollows out the cabin and cuts its windows through, so the cockpit shows."""
    room = style.loft([[(p[0] * 0.93, p[1], params(y)[2] + (p[2] - params(y)[2]) * 0.93) for p in
                        (skin(y, k / RING * math.tau) for k in range(RING))] for y in [-10.4 + 10.2 * i / 14 for i in range(15)]])
    bmesh.ops.triangulate(room, faces=room.faces)
    if room.calc_volume(signed=True) < 0:
        bmesh.ops.reverse_faces(room, faces=room.faces)
    cutters = [part("Cutter", room, "Trim")]
    y0, y1, a, b = WINDSCREEN
    cutters.append(part("Cutter", solid_between(y0 + 0.1, y1 - 0.1, a + 0.03, b - 0.03, 0.85, 1.1, nth=22), "Trim"))
    for y0, y1 in SIDE_WINDOWS:
        cutters.append(part("Cutter", solid_between(y0 + 0.08, y1 - 0.08, 0.15, 0.71, 0.85, 1.1), "Trim"))
        cutters.append(part("Cutter", solid_between(y0 + 0.08, y1 - 0.08, math.pi - 0.71, math.pi - 0.15, 0.85, 1.1), "Trim"))
    coach.cut(body, cutters)


def build_details(part, paint):
    """Flaps, panel lines, aerials, steps and the pitot."""
    def le(x):
        return -7.0 + (8.0 - (8.0 if abs(x) < 9 else 8.0 - 1.8 * (abs(x) - 9) / 14)) * 0.3

    for side in (1, -1):
        # flap seam inboard of the aileron, with its two hinges
        x, z = side * 7.4, 3.95 + 7.4 * 0.035
        style.polish(part("Flap", style.box((8.0, 0.07, 0.04), (x, le(7.4) + 8.0 * 0.74, z + 0.395)), "Trim"), width=0.01)
        for dx in (-2.8, 2.8):
            hinge = part("Hinge", style.box((0.16, 1.5, 0.26), (x + dx, le(7.4) + 8.0 * 0.76, z - 0.12)), "HullWhite")
            style.polish(hinge, width=0.07, segments=2)
        # a step on the gear leg and a grab handle by the door
        style.polish(part("Step", style.box((0.7, 0.5, 0.1), (side * 2.9, -4.4, -2.15)), "Trim"), width=0.03)
        part("StepArm", style.tube([(side * 2.2, -4.4, -1.6), (side * 2.9, -4.4, -2.12)], 0.06, 8), "Trim")
        # the cowl's fasteners and side louvers
        for k in range(4):
            y = -12.6 - k * 0.42
            x_, _, z_ = skin(y, 0.12 if side > 0 else math.pi - 0.12, 0.02)
            style.polish(part("Louver", style.box((0.12, 0.26, 0.7), (x_, y, z_)), "Engine"), width=0.04)
    part("Pitot", style.tube([(-12.5, le(12.5) + 0.8, 4.0), (-12.5, le(12.5) + 0.8, 3.7), (-12.5, le(12.5) - 0.7, 3.7)], 0.05, 8), "Chrome")
    part("Mast", style.tube([(0, 2.5, 3.7), (0, 3.2, 5.1)], 0.05, 8), "Chrome")
    blade = part("BladeAerial", style.box((0.08, 0.8, 0.9), (0, 5.2, 3.6)), "HullWhite")
    style.polish(blade, width=0.03)
    # the fin's fillet, running forward onto the fuselage
    rings = []
    for i in range(8):
        u = i / 7
        y, top = 5.4 + 5.4 * u, 0.1 + 0.75 * u ** 1.6
        base = params(y)[2] + params(y)[1] / 2 - 0.25
        w = 0.1 + 0.14 * u
        rings.append([(-w, y, base), (w, y, base), (w * 0.4, y, base + 0.2 + top), (-w * 0.4, y, base + 0.2 + top)])
    style.polish(part("FinFillet", style.loft(rings), "Paint", color=paint), width=0.04, segments=2)


def build_fuselage(part, paint):
    skin_ = style.loft(fuselage_rings(COWL_END, 15.5, 60))
    bmesh.ops.triangulate(skin_, faces=skin_.faces)
    if skin_.calc_volume(signed=True) < 0:
        bmesh.ops.reverse_faces(skin_, faces=skin_.faces)
    body = part("FuselageSkin", skin_, "HullWhite")
    open_cabin(part, body)
    cowl = part("Cowl", style.loft(fuselage_rings(-17.6, COWL_END, 20)), "Paint", color=paint)
    for obj in (body, cowl):
        style.polish(obj, width=0.06, segments=2, angle=40)

    # cheatline sweeping up the fuselage with the tail, and a pinstripe over it
    def lo(y):
        return -0.16 + 0.1 * max(0.0, (y + 11) / 25)

    def hi(y):
        return -0.02 + 0.03 * max(0.0, (y + 11) / 25)

    for flip in (False, True):
        a, b = (lo, hi) if not flip else (lambda y: math.pi - hi(y), lambda y: math.pi - lo(y))
        part("Cheatline", patch(-11.0, 14.0, a, b, ny=28, nth=4), "Paint", color=paint)
        p0 = (lambda y: hi(y) + 0.05) if not flip else (lambda y: math.pi - hi(y) - 0.075)
        p1 = (lambda y: hi(y) + 0.075) if not flip else (lambda y: math.pi - hi(y) - 0.05)
        part("Pinstripe", patch(-11.0, 12.0, p0, p1, ny=24, nth=2), "Paint", color=paint)

    # windows: windshield across the sloping nose, two side windows a side split by the door post
    part("Windscreen", patch(*WINDSCREEN, out=-0.05, ny=10, nth=16), "Glass")
    for y0, y1 in SIDE_WINDOWS:
        part("SideWindow", patch(y0, y1, 0.13, 0.73, out=-0.05, ny=6, nth=6), "Glass")
        part("SideWindow", patch(y0, y1, math.pi - 0.73, math.pi - 0.13, out=-0.05, ny=6, nth=6), "Glass")
    # door seams and handle (the cabin door is the front window bay)
    for y in (-8.0, -4.4):
        for a, b in ((-0.55, 0.85), (math.pi - 0.85, math.pi + 0.55)):
            part("DoorLine", patch(y - 0.04, y + 0.04, a, b, out=0.02, thick=0.02, ny=2, nth=10), "Trim")
    for a in (-0.05, math.pi + 0.05):
        x, y, z = skin(-4.9, a, 0.08)
        style.polish(part("Handle", style.box((0.1, 0.5, 0.12), (x, y, z)), "Chrome"), width=0.03)

    # cowl intakes, exhaust stub
    for x in (0.85, -0.85):
        style.polish(part("Intake", style.box((0.65, 0.12, 0.36), (x, -17.62, -0.7)), "Engine"), width=0.05)
    part("Exhaust", style.tube([(1.3, -12.6, -1.95), (1.45, -11.9, -2.55)], 0.16, 10), "Chrome")


def build_interior(part):
    style.polish(part("Panel", style.box((5.2, 0.5, 1.1), (0, -9.2, 1.65)), "Engine"), width=0.12, segments=2)
    for x in (-1.4, -0.5, 0.4):
        part("Gauge", style.cylinder_y(0.2, 0.08, (x, -8.93, 1.8), 14), "Chrome")
    part("Yoke", style.tube([(0, -8.95, 1.4), (0, -8.1, 1.4)], 0.07), "Trim")
    part("YokeBar", style.tube([(-0.6, -8.1, 1.4), (0.6, -8.1, 1.4)], 0.08), "Trim")
    for y in (-6.0, -2.5):
        style.polish(part("Cushion", style.box((2.3, 2.0, 0.5), (0, y, -0.15)), "Vinyl"), width=0.16, segments=3)
        back = part("Backrest", style.box((2.3, 0.45, 2.3)), "Vinyl")
        back.location = (0, y + 1.05, 1.0)
        back.rotation_euler.x = math.radians(10)
        style.polish(back, width=0.16, segments=3)


def wing_rings(xs, chord_at, le_at, z_at, thick):
    rings = []
    for x in xs:
        rings.append([(x, y, z) for y, z in airfoil(chord_at(x), thick, le_at(x), z_at(x))])
    return rings


def build_wing(part, paint):
    root_z = 3.95

    def chord(x):
        return 8.0 if abs(x) < 9 else 8.0 - 1.8 * (abs(x) - 9) / 14

    def le(x):
        return -7.0 + (8.0 - chord(x)) * 0.3

    def z(x):
        return root_z + abs(x) * 0.035

    xs = [-21.5 + 43 * i / 24 for i in range(25)]
    style.polish(part("Wing", style.loft(wing_rings(xs, chord, le, z, 0.1)), "HullWhite"), width=0.04, angle=40)
    # wingtips in the owner's color, rounded off
    for side in (1, -1):
        tip = [21.45, 22.2, 22.8, 23.1]
        scale = [1.0, 0.97, 0.88, 0.7]
        rings = []
        for x, sc in zip(tip, scale):
            c = chord(x) * sc
            for_x = [(side * x, y, zz) for y, zz in airfoil(c, 0.1 * sc, le(x) + (chord(x) - c) * 0.5, z(x))]
            rings.append(for_x)
        part("WingTip", style.loft(rings), "Paint", color=paint)
        # aileron seam on the upper surface
        style.polish(part("Aileron", style.box((8.5, 0.07, 0.04), (side * 16.5, le(16.5) + chord(16.5) * 0.74,
                                                                    z(16.5) + 0.35)), "Trim"), width=0.01)
        # nav light on the tip's leading edge: red to port (+X), green to starboard
        mat = "NavRed" if side > 0 else "NavGreen"
        style.polish(part(mat, style.box((0.25, 0.5, 0.25), (side * 23.0, le(23) + 0.35, z(23) + 0.2)), mat), width=0.06)
        # struts from the lower fuselage to the wing
        a = (side * 2.7, -3.3, -1.0)
        b = (side * 11.0, -3.6, z(11.0) - 0.1)
        part("Strut", style.tube([a, b], 0.16, 10), "HullWhite")
    # landing light in the left leading edge
    style.polish(part("Headlight", style.box((1.0, 0.15, 0.35), (6.0, le(6) + 0.02, z(6) + 0.3)), "Headlight"), width=0.05)


def build_tail(part, paint):
    def chord(x):
        return 4.6 - 1.6 * abs(x) / 8

    def le(x):
        return 10.6 + 1.0 * abs(x) / 8

    xs = [-8 + 16 * i / 12 for i in range(13)]
    style.polish(part("Stabilizer", style.loft(wing_rings(xs, chord, le, lambda x: 1.55, 0.09)), "HullWhite"),
                 width=0.03, angle=40)
    # fin: airfoil rings stacked up z, swept back, in the owner's color
    rings = []
    zs = [1.8 + 6.2 * i / 10 for i in range(11)]
    for zz in zs:
        u = (zz - 1.8) / 6.2
        c = 6.0 - 3.0 * u
        le_y = 9.6 + 3.6 * u
        sc = 1.0 if u < 0.9 else 1 - (u - 0.9) * 3
        prof = airfoil(c * sc, 0.09, le_y + c * (1 - sc) * 0.5, 0.0, camber=0.0)
        rings.append([(pz, py, zz) for py, pz in prof])
    style.polish(part("Fin", style.loft(rings), "Paint", color=paint), width=0.03, angle=40)
    part("NavRed", style.cylinder_z(0.16, 0.25, (0, 13.6, 8.1), 10), "NavRed")


def build_nose(part):
    rings = []
    for i in range(12):
        u = i / 11
        r = max(0.04, 1.0 * (1 - u ** 1.7) ** 0.5)
        y = -17.62 - 2.0 * u
        rings.append([(r * math.cos(a), y, AXIS_Z + r * math.sin(a))
                      for a in (k / 20 * math.tau for k in range(20))])
    spinner = part("Spinner", style.loft(rings), "Chrome")
    for p in spinner.data.polygons:
        p.use_smooth = True

    blades = []
    for k in range(3):
        rings = []  # (4-stud radius clears the ground)
        for i in range(10):
            u = i / 9
            z = 0.7 + 3.3 * u
            w = (0.3 + 0.42 * math.sin(math.pi * min(1.0, u * 0.85 + 0.12))) * (1 if u < 0.93 else 0.75)
            a = math.radians(48 - 32 * u)
            c, s = math.cos(a), math.sin(a)
            t = 0.13 - 0.07 * u
            rings.append([(x * c - y * s, x * s + y * c, z) for x, y in ((-w, 0), (0, -t), (w, 0), (0, t))])
        b = part("Blade", style.loft(rings), "Trim")
        b.rotation_euler = (0, math.radians(k * 120), 0)
        style.polish(b, width=0.06, segments=2)
        blades.append(b)
    return blades


def build_gear(part, paint):
    wheels = {}
    for name, (x, y) in {"GearWheelN": (0.0, -12.0), "GearWheelL": (4.0, -2.0), "GearWheelR": (-4.0, -2.0)}.items():
        r = 1.0
        tire = part(name, style.cylinder_x(r, 0.7, segments=20), "Tire")
        tire.location = (x, y, WHEEL_Z)
        style.polish(tire, width=0.18, segments=3)
        hub = part("Hub", style.cylinder_x(0.45, 0.76, (x, y, WHEEL_Z), 14), "Chrome")
        style.polish(hub, width=0.05)
        wheels[name] = tire
        # wheel spat: a teardrop fairing over the top of the wheel
        rings = []
        y0, y1 = y - 1.45, y + 3.0
        for i in range(16):
            u = i / 15
            # teardrop: blunt nose round the wheel, tapering to a point behind it
            f = max(0.06, math.sin(math.pi * u ** 0.7) ** 0.55)
            yy = y0 + (y1 - y0) * u
            w, h, zc = 1.15 * f, 1.7 * f, WHEEL_Z + 0.45
            rings.append([(x + w / 2 * math.copysign(abs(math.cos(a)) ** (2 / 2.4), math.cos(a)), yy,
                           zc + h / 2 * math.copysign(abs(math.sin(a)) ** (2 / 2.4), math.sin(a)))
                          for a in (k / 20 * math.tau for k in range(20))])
        spat = part("Spat", style.loft(rings), "Paint", color=paint)
        for p in spat.data.polygons:
            p.use_smooth = True
        # leg from the belly to the spat
        top = (x * 0.6, y, -1.9) if x else (0, y, -1.6)
        part("Leg", style.tube([top, (x, y, WHEEL_Z + 1.1)], 0.15, 10), "Trim")
    return wheels


def build(paint=style.CAR_COLORS[0], fresh=True):
    if fresh:
        style.reset_scene()
    coll = style.collection("Plane")
    root = bpy.data.objects.new("Plane", None)
    root.empty_display_type = "ARROWS"
    coll.objects.link(root)

    def part(name, bm, mat, **kw):
        return style.object_from_bmesh(name, bm, mat, coll, parent=root, **kw)

    build_fuselage(part, paint)
    build_interior(part)
    build_wing(part, paint)
    build_tail(part, paint)
    build_details(part, paint)
    blades = build_nose(part)
    wheels = build_gear(part, paint)

    style.apply_modifiers([o for o in coll.objects if o.type == "MESH"])
    # the blades become one Propeller with its origin on the shaft
    bpy.ops.object.select_all(action="DESELECT")
    for b in blades:
        b.select_set(True)
    bpy.context.view_layer.objects.active = blades[0]
    bpy.ops.object.join()
    prop = blades[0]
    prop.name = prop.data.name = "Propeller"
    prop.location = (0, -18.4, AXIS_Z)

    style.join_by_material(coll, keep={"Propeller", *wheels})
    for old, new in (("Paint", "Body"), ("HullWhite", "Fuselage"), ("Glass", "Windows")):
        obj = coll.objects.get(old)
        if obj:
            obj.name = obj.data.name = new
    return coll


def preview(out_dir):
    shots = {"front": (-42, -52, 18), "rear": (40, 44, 16), "side": (-70, -2, 4)}
    return style.preview_render(out_dir, "plane", shots, look_at=(0, -2, 0.5), ground_z=WHEEL_Z - 1.0,
                                ground="asphalt", lens=45)


if __name__ == "__main__":
    coll = build()
    for obj in coll.objects:
        if obj.type == "MESH":
            print(f"{obj.name:12s} tris={sum(len(p.vertices) - 2 for p in obj.data.polygons)}")
    blend = os.path.join(style.ART_DIR, "plane.blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend)
    print("exported", style.export_fbx(coll, "Plane.fbx"))
    out = os.environ.get("PREVIEW_DIR")
    if out:
        print("rendered", preview(out))
