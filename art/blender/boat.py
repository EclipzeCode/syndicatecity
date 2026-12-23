"""Boat: v0.5 polished-stylized speedboat replacing the Part-built boat in CarFactory.buildBoat.

Sizes are Config.Vehicles.Types.Boat (8 x 2.2 x 20 chassis) plus the 6-stud bow CarFactory hangs
off the front, so the hull runs from Blender y = -16 (bow) to +10 (transom). Seats, crate and
outboard sit where CarFactory puts them:
  helm seats (+-1.3, y -1), console y -3.2, crate on the aft deck y +6, outboard y +10.8.
Origin = Chassis center; front = -Y (Roblox -Z); left = +X (Roblox -X). Conventions in style.py.

Parts (one MeshPart each in Roblox): Hull, Body (owner's color: stripes, cowl, console cap),
Windows, Trim, Chrome, Vinyl, Teak, Engine, Propeller (spins), Headlight, NavRed, NavGreen.
"""

import importlib
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import style  # noqa: E402

importlib.reload(style)

STERN, BOW = 10.0, -16.0
HALF_W = 4.0
GUNWALE = 0.35  # gunwale thickness inside the sheer
STATIONS = 44


# ---- hull lines, t = 0 at the transom, 1 at the bow tip ------------------------------------

def y_at(t):
    return STERN + (BOW - STERN) * t


def half_w(t):
    if t < 0.42:
        return HALF_W * (1 - 0.03 * t)
    u = (t - 0.42) / 0.58
    return max(0.06, HALF_W * 0.987 * max(0.0, 1 - u ** 2.1) ** 0.5)


def sheer_z(t):
    return 1.7 + 0.9 * max(0.0, (t - 0.35) / 0.65) ** 2


def keel_z(t):
    # the forefoot sweeps up into a raked stem that meets the sheer at the bow tip
    return -1.5 + 3.9 * max(0.0, (t - 0.5) / 0.5) ** 2.2


def chine(t):
    hw = half_w(t)
    k = keel_z(t)
    cz = k + 0.75 + 0.6 * max(0.0, (t - 0.6) / 0.4) ** 1.5
    return hw * 0.84, min(cz, sheer_z(t) - 0.12)


def deck_z(t):
    cockpit, fore = 0.95, sheer_z(t) - 0.08
    if t <= 0.5:
        return cockpit
    if t >= 0.6:
        return fore
    u = (t - 0.5) / 0.1
    u = u * u * (3 - 2 * u)
    return cockpit + (fore - cockpit) * u


def ts():
    # denser toward the bow where the lines curve
    return [1 - (1 - i / (STATIONS - 1)) ** 1.0 if i < STATIONS - 1 else 0.995 for i in range(STATIONS)]


def side_point(t, s, side, out=0.0):
    """Point on the topsides between chine (s=0) and sheer (s=1), pushed `out` along the normal."""
    cx, cz = chine(t)
    sx, sz = half_w(t), sheer_z(t)
    dx, dz = sx - cx, sz - cz
    ln = math.hypot(dx, dz)
    nx, nz = dz / ln, -dx / ln
    x = cx + dx * s + nx * out
    z = cz + dz * s + nz * out
    return (side * x, y_at(t), z)


def build_hull(part):
    rings = []
    for t in ts():
        hw, sz, kz = half_w(t), sheer_z(t), keel_z(t)
        cx, cz = chine(t)
        inner = hw - GUNWALE if hw - GUNWALE > 0.12 else hw * 0.5
        dz = deck_z(t)
        y = y_at(t)
        rings.append([
            (hw, y, sz), (cx, y, cz), (0, y, kz), (-cx, y, cz), (-hw, y, sz),
            (-inner, y, sz - 0.02), (-inner, y, dz), (inner, y, dz), (inner, y, sz - 0.02),
        ])
    hull = part("Hull", style.loft(rings), "HullWhite")
    style.polish(hull, width=0.08, segments=2, angle=28)
    # transom wall closing the cockpit at the stern
    inner = half_w(0) - GUNWALE
    wall = part("TransomWall", style.box((inner * 2 + 0.1, 0.3, sheer_z(0) - 0.95), (0, STERN - 0.15, (sheer_z(0) + 0.95) / 2)), "HullWhite")
    style.polish(wall, width=0.04)

    # teak cockpit sole
    rings = []
    for t in [i / 20 * 0.47 + 0.015 for i in range(21)]:
        x = half_w(t) - GUNWALE - 0.05
        y, z = y_at(t), deck_z(t)
        rings.append([(x, y, z + 0.01), (-x, y, z + 0.01), (-x, y, z + 0.07), (x, y, z + 0.07)])
    style.polish(part("Teak", style.loft(rings), "Teak"), width=0.02, segments=1)
    # the planking's dark joints, laid a little proud of the sole
    for k in range(-5, 6):
        x = k * 0.6
        ts_ = [t for t in [i / 40 * 0.47 + 0.02 for i in range(40)] if half_w(t) - GUNWALE - 0.12 > abs(x)]
        y0, y1 = y_at(ts_[0]), y_at(ts_[-1])
        part("Plank", style.box((0.05, abs(y1 - y0), 0.03), (x, (y0 + y1) / 2, deck_z(0.1) + 0.075)), "Trim")

    # a swim platform each side of the outboard, on the transom
    for side in (1, -1):
        pad = part("SwimPad", style.box((2.2, 1.5, 0.22), (side * 2.35, STERN + 0.72, 0.15)), "HullWhite")
        style.polish(pad, width=0.1, segments=3)
        mat = part("SwimMat", style.box((1.8, 1.1, 0.06), (side * 2.35, STERN + 0.75, 0.275)), "Teak")
        style.polish(mat, width=0.02)
        rail = [(side * 1.55, STERN + 1.3, 0.2), (side * 1.55, STERN + 1.3, 0.75), (side * 3.15, STERN + 1.3, 0.75), (side * 3.15, STERN + 1.3, 0.2)]
        part("SwimRail", style.tube(rail, 0.05), "Chrome")


def build_stripes(part, paint):
    for side in (1, -1):
        # main swoosh: wide at the stern, sweeping up to the sheer and thinning toward the bow
        rings = []
        for i in range(24):
            t = i / 23 * 0.8
            u = t / 0.8
            lo, hi = 0.42 + 0.47 * u ** 1.5, min(0.93, 0.7 + 0.23 * u)
            rings.append([side_point(t, lo, side, 0.0), side_point(t, hi, side, 0.0),
                          side_point(t, hi, side, 0.035), side_point(t, lo, side, 0.035)])
        part(f"Stripe{side}", style.loft(rings), "Paint", color=paint)
        # pinstripe under it
        rings = []
        for i in range(20):
            t = i / 19 * 0.66
            u = t / 0.66
            lo = 0.31 + 0.5 * u ** 1.6
            rings.append([side_point(t, lo, side, 0.0), side_point(t, lo + 0.035, side, 0.0),
                          side_point(t, lo + 0.035, side, 0.03), side_point(t, lo, side, 0.03)])
        part(f"Pinstripe{side}", style.loft(rings), "Paint", color=paint)
        # dark boot stripe just above the chine grounds the hull on the water
        rings = []
        for i in range(26):
            t = i / 25 * 0.9
            rings.append([side_point(t, 0.0, side, 0.0), side_point(t, 0.13, side, 0.0),
                          side_point(t, 0.13, side, 0.03), side_point(t, 0.0, side, 0.03)])
        part(f"BootStripe{side}", style.loft(rings), "Trim")
        # rub rail along the sheer
        rings = []
        for t in ts()[:-1]:
            rings.append([side_point(t, 0.93, side, -0.02), side_point(t, 1.0, side, -0.02),
                          side_point(t, 1.0, side, 0.13), side_point(t, 0.93, side, 0.13)])
        style.polish(part(f"RubRail{side}", style.loft(rings), "Trim"), width=0.03, segments=2, angle=40)


def build_console(part, paint):
    # side profile (y, z): flat back, sloped dash, rounded nose
    profile = [(-4.05, 0.95), (-2.4, 0.95), (-2.4, 2.15), (-2.75, 2.35), (-3.55, 2.2), (-4.05, 1.75)]
    console = part("Console", style.extrude_profile(profile, 3.6), "HullWhite")
    style.polish(console, width=0.18, segments=3)
    cap = part("ConsoleCap", style.box((3.7, 1.05, 0.1)), "Paint", color=paint)
    cap.location = (0, -2.95, 2.31)
    cap.rotation_euler.x = math.radians(-8)
    style.polish(cap, width=0.04)

    # wraparound windshield and its frame
    glass, rail = [], []
    for i in range(15):
        a = (i / 14 - 0.5) * math.radians(150)
        bx, by = 2.0 * math.sin(a), -3.15 - 0.85 * math.cos(a)
        base, top = Vector((bx, by, 2.2)), Vector((bx * 0.96, by + 0.5, 3.2))
        n = Vector((math.sin(a), -math.cos(a), 0)) * 0.03
        glass.append([base - n, base + n, top + n, top - n])
        rail.append(top + Vector((0, 0, 0.04)))
    part("Windscreen", style.loft(glass), "Glass")
    style.polish(part("WindscreenRail", style.tube(rail, 0.06), "Chrome"), width=0.01)

    # steering wheel, facing the driver (left helm seat, Roblox x -1.3 = Blender +1.3)
    hub = Vector((1.1, -2.3, 2.05))
    tilt = math.radians(35)
    axis_u = Vector((1, 0, 0))
    axis_v = Vector((0, -math.sin(tilt), math.cos(tilt)))
    rings = []
    for i in range(24):
        a = i / 24 * math.tau
        c = hub + (axis_u * math.cos(a) + axis_v * math.sin(a)) * 0.42
        radial = (c - hub).normalized()
        normal = axis_u.cross(axis_v)
        rings.append([c + (radial * math.cos(b) + normal * math.sin(b)) * 0.055
                      for b in (k / 6 * math.tau for k in range(6))])
    part("Wheel", style.loft(rings, wrap=True), "Trim")
    for a in (math.radians(90), math.radians(210), math.radians(330)):
        tip = hub + (axis_u * math.cos(a) + axis_v * math.sin(a)) * 0.4
        part("Spoke", style.tube([hub, tip], 0.035, 6), "Chrome")
    part("Column", style.tube([hub, hub + Vector((0, -0.35, -0.1))], 0.07), "Chrome")

    # dash gauges and the headlight in the console nose (CarFactory: y -3.9, z half.Y + 1.5)
    for x in (-0.6, 0.0):
        g = part("Gauge", style.cylinder_y(0.17, 0.06, (x, -2.43, 1.75), 14), "Chrome")
        g.rotation_euler.x = math.radians(0)
    head = part("Headlight", style.box((1.1, 0.12, 0.38), (0, -4.08, 1.38)), "Headlight")
    style.polish(head, width=0.05)


def build_hardtop(part, paint):
    """A hardtop over the helm on a raked chrome frame, high enough to stand under, with a light bar
    along its front edge and two aerials."""
    z = 6.35
    rings = []
    for i in range(11):
        u = i / 10
        y = -4.0 + 5.6 * u
        w = 2.75 * (1 - 0.1 * (2 * u - 1) ** 4)
        lift = 0.22 * (1 - (2 * u - 1) ** 2)
        ring = [(w * math.sin(a) if abs(math.sin(a)) < 1 else w * math.sin(a), y, z + lift * 0.6 + 0.16 * math.cos(a))
                for a in (k / 24 * math.tau for k in range(24))]
        rings.append([(math.copysign(abs(x / w) ** 0.45, x) * w, yy, zz + 0.18 * (1 - (x / w) ** 2)) for x, yy, zz in ring])
    top = part("Hardtop", style.loft(rings), "Paint", color=paint)
    style.polish(top, width=0.05, segments=2, angle=50)
    for side in (1, -1):
        front = [(side * 1.95, -2.55, 1.0), (side * 2.05, -2.75, 3.6), (side * 2.2, -2.9, z + 0.1)]
        back = [(side * 1.95, 0.55, 1.0), (side * 2.05, 0.75, 3.6), (side * 2.2, 0.95, z + 0.1)]
        for leg in (front, back):
            part("TopLeg", style.tube(leg, 0.09, 10), "Chrome")
        part("TopBrace", style.tube([front[1], back[1]], 0.06, 8), "Chrome")
        part("Aerial", style.tube([(side * 1.9, 1.1, z + 0.2), (side * 2.0, 2.0, z + 3.0)], 0.035, 6), "Chrome")
        for y in (4.2, 6.4):  # rod holders along the gunwale
            t = (STERN - y) / (STERN - BOW)
            x = side * (half_w(t) - GUNWALE / 2)
            part("RodHolder", style.tube([(x, y, sheer_z(t) - 0.05), (x + side * 0.1, y + 0.2, sheer_z(t) + 0.55)], 0.1, 10), "Chrome")
    bar = part("LightBar", style.box((2.6, 0.22, 0.24), (0, -4.08, z + 0.02)), "Engine")
    style.polish(bar, width=0.06, segments=2)
    for k in range(4):
        style.polish(part("BarLamp", style.box((0.5, 0.1, 0.16), (-0.93 + k * 0.62, -4.2, z + 0.02)), "Vinyl"), width=0.03)
    # the foredeck: a hatch and a sunpad
    hatch = part("Hatch", style.box((1.3, 1.3, 0.16), (0, -10.6, deck_z(0.79) + 0.08)), "Glass")
    style.polish(hatch, width=0.06, segments=2)
    style.polish(part("HatchRim", style.box((1.55, 1.55, 0.1), (0, -10.6, deck_z(0.79) + 0.05)), "Chrome"), width=0.04)
    for side in (1, -1):
        pad = part("SunPad", style.box((1.9, 3.0, 0.28), (side * 1.03, -7.6, deck_z(0.68) + 0.12)), "Vinyl")
        style.polish(pad, width=0.12, segments=3)
        # a stripe of the owner's color down each cushion
        style.polish(part("PadStripe", style.box((0.3, 2.6, 0.04), (side * 1.03, -7.6, deck_z(0.68) + 0.275)), "Paint", color=paint), width=0.015)


def build_seats(part):
    for x in (1.3, -1.3):
        part("Pedestal", style.cylinder_z(0.13, 0.5, (x, -0.9, 1.2), 12), "Chrome")
        seat = part("Cushion", style.box((1.55, 1.45, 0.38), (x, -0.95, 1.6)), "Vinyl")
        style.polish(seat, width=0.16, segments=3)
        back = part("Backrest", style.box((1.55, 0.36, 1.15), (0, 0, 0)), "Vinyl")
        back.location = (x, -0.2, 2.25)
        back.rotation_euler.x = math.radians(12)
        style.polish(back, width=0.15, segments=3)
        for s in (1, -1):  # bolsters, and grab rails behind
            bol = part("Bolster", style.box((0.26, 0.62, 0.85)), "Vinyl")
            bol.location = (x + s * 0.68, -0.38, 2.15)
            bol.rotation_euler.x = math.radians(12)
            style.polish(bol, width=0.11, segments=3)
        part("GrabRail", style.tube([(x - 0.55, 0.02, 2.3), (x - 0.55, 0.22, 2.75), (x + 0.55, 0.22, 2.75), (x + 0.55, 0.02, 2.3)], 0.045), "Chrome")
    # stern bench and backrest against the transom
    w = half_w(0.03) - GUNWALE - 0.1
    bench = part("Bench", style.box((w * 2, 1.4, 0.55), (0, 8.9, 1.25)), "Vinyl")
    style.polish(bench, width=0.18, segments=3)
    back = part("BenchBack", style.box((w * 2 - 0.2, 0.4, 0.9), (0, 9.55, 1.95)), "Vinyl")
    style.polish(back, width=0.16, segments=3)


def build_outboard(part, paint):
    y = 10.85
    style.polish(part("Bracket", style.box((1.3, 0.6, 1.0), (0, 10.25, 1.15)), "Engine"), width=0.06)
    cowl = part("Cowl", style.box((1.7, 2.0, 1.25), (0, y, 2.3)), "Paint", color=paint)
    style.polish(cowl, width=0.38, segments=4)
    style.polish(part("CowlBand", style.box((1.76, 2.06, 0.18), (0, y, 1.72)), "Chrome"), width=0.06, segments=2)
    lower = part("LowerCowl", style.box((1.45, 1.7, 0.6), (0, y, 1.35)), "Engine")
    style.polish(lower, width=0.15, segments=2)
    # leg tapering down to the gearcase
    rings = []
    for z, w, d in ((1.05, 0.62, 1.05), (-0.9, 0.42, 0.85), (-1.45, 0.34, 0.7)):
        rings.append([(w / 2, y - d / 2, z), (-w / 2, y - d / 2, z), (-w / 2, y + d / 2, z), (w / 2, y + d / 2, z)])
    style.polish(part("Leg", style.loft(rings), "Engine"), width=0.1, segments=2)
    style.polish(part("CavPlate", style.box((1.25, 1.5, 0.08), (0, y + 0.1, -0.85)), "Engine"), width=0.03)
    gear = part("Gearcase", style.cylinder_y(0.27, 1.5, (0, y - 0.05, -1.62), 14), "Engine")
    style.polish(gear, width=0.12, segments=3)
    style.polish(part("Skeg", style.box((0.08, 0.7, 0.7), (0, y + 0.15, -2.0)), "Engine"), width=0.03)

    # propeller: own object with its origin on the shaft so it can spin
    prop_y = y + 0.85
    hub = part("Propeller", style.cylinder_y(0.17, 0.4, (0, 0, 0), 12), "Chrome")
    hub.location = (0, prop_y, -1.62)
    blades = []
    for k in range(3):
        b = part("Blade", style.box((0.06, 0.32, 0.62), (0, 0, 0.4)), "Chrome")
        b.parent = hub
        b.location = (0, 0, 0)
        b.rotation_euler = (math.radians(0), math.radians(k * 120), 0)
        b.rotation_euler.rotate_axis("Z", math.radians(25))
        style.polish(b, width=0.025, segments=2)
        blades.append(b)
    return hub, blades


def build_bow(part):
    # stainless bow rail on stanchions round the foredeck
    path, posts = [], []
    for side in (1, -1):
        span = [0.6 + 0.37 * i / 10 for i in range(11)]
        pts = []
        for t in span:
            x = (half_w(t) - 0.28) * side
            pts.append((max(abs(x), 0.0) * (1 if x >= 0 else -1), y_at(t), sheer_z(t) + 0.55))
        if side == -1:
            pts.reverse()
        path += pts
        posts += [pts[i] for i in (0, 4, 8)]
    style.polish(part("BowRail", style.tube(path, 0.055), "Chrome"), width=0.01)
    for p in posts:
        part("Stanchion", style.tube([(p[0], p[1], p[2] - 0.55), p], 0.045, 6), "Chrome")
    # nav lights on the bow flare: red to port (left, +X), green to starboard
    t = 0.86
    for side, mat in ((1, "NavRed"), (-1, "NavGreen")):
        x, y, z = side_point(t, 0.9, side, 0.08)
        lamp = part(mat, style.box((0.08, 0.45, 0.2), (x, y, z)), mat)
        style.polish(lamp, width=0.03)
    # cleats
    for x in (0.35, -0.35):
        part("Cleat", style.box((0.12, 0.7, 0.12), (x, -12.5, sheer_z(0.83) + 0.02)), "Chrome")


def build(paint=style.CAR_COLORS[1], fresh=True):
    if fresh:
        style.reset_scene()
    coll = style.collection("Boat")
    root = bpy.data.objects.new("Boat", None)
    root.empty_display_type = "ARROWS"
    coll.objects.link(root)

    def part(name, bm, mat, **kw):
        return style.object_from_bmesh(name, bm, mat, coll, parent=root, **kw)

    build_hull(part)
    build_stripes(part, paint)
    build_console(part, paint)
    build_seats(part)
    build_hardtop(part, paint)
    prop, blades = build_outboard(part, paint)
    build_bow(part)

    style.apply_modifiers([o for o in coll.objects if o.type == "MESH"])
    # the blades join the propeller hub so it spins as one part
    bpy.ops.object.select_all(action="DESELECT")
    for b in blades:
        b.select_set(True)
    prop.select_set(True)
    bpy.context.view_layer.objects.active = prop
    bpy.ops.object.join()
    prop.name = prop.data.name = "Propeller"
    for name in ("Headlight", "NavRed", "NavGreen"):
        obj = coll.objects.get(name)
        if obj:
            obj.name = obj.data.name = name + "_keep"
    style.join_by_material(coll, keep={"Propeller", "Headlight_keep", "NavRed_keep", "NavGreen_keep"})
    for obj in list(coll.objects):
        if obj.name.endswith("_keep"):
            obj.name = obj.data.name = obj.name[:-5]
    body = coll.objects.get("Paint")
    if body:
        body.name = body.data.name = "Body"
    hw = coll.objects.get("HullWhite")
    if hw:
        hw.name = hw.data.name = "Hull"
    if coll.objects.get("Glass"):
        coll.objects["Glass"].name = "Windows"
    return coll


def preview(out_dir):
    shots = {"front": (-24, -30, 12), "rear": (20, 24, 10), "side": (-34, -4, 4)}
    return style.preview_render(out_dir, "boat", shots, look_at=(0, -3, 0.8), ground_z=-0.25, ground="water")


if __name__ == "__main__":
    coll = build()
    for obj in coll.objects:
        if obj.type == "MESH":
            print(f"{obj.name:12s} tris={sum(len(p.vertices) - 2 for p in obj.data.polygons)}")
    blend = os.path.join(style.ART_DIR, "boat.blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend)
    print("exported", style.export_fbx(coll, "Boat.fbx"))
    out = os.environ.get("PREVIEW_DIR")
    if out:
        print("rendered", preview(out))
