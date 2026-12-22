"""Supercars (v0.10): Kestrel, Seraph and Voltaic, the cars Joule Exotics sells.

Original designs on the shared car kit (car.py): each is a hull and greenhouse profile plus its
own lights, intakes and rims. Sizes are their Config.Vehicles.Types entries, laid out like
CarFactory.luau (cabin and seats moved by CabinLength, CabinOffset and SeatDrop).
Origin = Chassis center; front = -Y (Roblox -Z); left = +X (Roblox -X).

All three go into one FBX (art/export/bundles/Supercars.fbx), their parts named <Car>_<Part>, with
a manifest beside it (and in src/tools/MeshData/Supercars.txt for MeshImporter in Studio). The rear
wing (AeroWing) is its own part: CarFactory shows it only once the garage fits the aero kit.

    blender --background --python art/blender/supercar.py            (PREVIEW_DIR=... for stills)
"""

import importlib
import json
import math
import os
import sys
from types import SimpleNamespace

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import car  # noqa: E402
import style  # noqa: E402
import roblox_export  # noqa: E402

for mod in (style, car):
    importlib.reload(mod)

rgb = style.rgb
CARBON = rgb(34, 35, 40)
GUNMETAL = rgb(70, 72, 80)
GOLD = rgb(206, 166, 82)
CHROME = rgb(205, 210, 216)
LED = rgb(236, 244, 255)


# ---- layout ---------------------------------------------------------------------------------

def start(name, width, height, length, cabin_height, ride_height, wheel_radius, cabin_length, cabin_offset,
          seat_drop):
    """car.dims + car.start, without clearing the scene (the three cars share one)."""
    d = car.dims(width, height, length, cabin_height, ride_height, wheel_radius, cabin_length, cabin_offset)
    d.name = name
    d.length = length
    d.seat_drop = seat_drop
    d.coll = style.collection(name)
    d.root = bpy.data.objects.new(name, None)
    d.coll.objects.link(d.root)
    d.wheel_x = d.hx - 0.55

    def part(part_name, bm, mat, color=None, **kw):
        return style.object_from_bmesh(part_name, bm, mat, d.coll, parent=d.root, color=color)

    d.part = part
    return d


def _bvh(d):
    deps = bpy.context.evaluated_depsgraph_get()
    return BVHTree.FromObject(d.hull.evaluated_get(deps), deps)


def _grid(n_u, n_v):
    return [(i / n_u, j / n_v) for j in range(n_v + 1) for i in range(n_u + 1)]


def _sheet(d, name, mat, points, n_u, n_v, color=None):
    """A grid of points [(x, y, z) ...] (n_u+1 by n_v+1, row by row) as one smooth sheet, wound so
    it faces away from the body (the caller orders it)."""
    bm = bmesh.new()
    verts = [bm.verts.new(p) for p in points]
    w = n_u + 1
    for j in range(n_v):
        for i in range(n_u):
            a = j * w + i
            bm.faces.new((verts[a], verts[a + 1], verts[a + w + 1], verts[a + w]))
    obj = d.part(name, bm, mat, color=color)
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


def top_decal(d, name, mat, center, size, yaw=0.0, offset=0.05, color=None, n=6, bvh=None):
    """A panel lying on the body's upper surface: `size` (along x, along y) round `center` (x, y),
    turned `yaw` degrees, each point dropped onto the hull from above."""
    bvh = bvh or _bvh(d)
    c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    pts = []
    for u, v in _grid(n, n):
        lx, ly = (u - 0.5) * size[0], (v - 0.5) * size[1]
        x, y = center[0] + lx * c - ly * s, center[1] + lx * s + ly * c
        hit = bvh.ray_cast(Vector((x, y, 20)), Vector((0, 0, -1)))
        z = (hit[0].z if hit[0] else d.hz) + offset
        pts.append((x, y, z))
    return _sheet(d, name, mat, pts, n, n, color)


def end_decal(d, name, mat, x0, x1, z0, z1, rear, offset=0.05, color=None, n=6, bvh=None):
    """A panel on the nose (rear=False) or tail, each point pushed onto the hull along Y."""
    bvh = bvh or _bvh(d)
    sign = 1 if rear else -1
    x0, x1 = min(x0, x1), max(x0, x1)
    pts = []
    for u, v in _grid(n, n):
        # wound to face out: -Y on the nose, +Y on the tail
        x = x0 + (x1 - x0) * (1 - u if rear else u)
        z = z0 + (z1 - z0) * v
        hit = bvh.ray_cast(Vector((x, sign * 30, z)), Vector((0, -sign, 0)))
        y = (hit[0].y if hit[0] else sign * d.hy) + sign * offset
        pts.append((x, y, z))
    return _sheet(d, name, mat, pts, n, n, color)


def polished_box(d, name, mat, size, center, color=None, width=0.06, rot=None):
    obj = d.part(name, style.box(size, center if rot is None else (0, 0, 0)), mat, color=color)
    if rot is not None:
        obj.location = center
        obj.rotation_euler = rot
    style.polish(obj, width=width, segments=2)
    return obj


# ---- shared pieces --------------------------------------------------------------------------

def body(d, hull_profile, gh_profile, paint, top_inset, glass_lo, glass_hi, plan=0.2, crown=0.18):
    car.hull(d, hull_profile, paint, plan=plan, crown=crown)
    car.greenhouse(d, gh_profile, paint, top_inset=top_inset)
    glass = car.Glass(d)
    glass.end_panel(True, glass_lo, glass_hi, 0.32)
    glass.end_panel(False, glass_lo + 0.15, glass_hi - 0.1, 0.45)
    glass.side_window([
        (glass.front_y(glass_lo) + 0.35, glass_lo),
        (glass.rear_y(glass_lo) - 0.5, glass_lo),
        (glass.rear_y(glass_hi) - 0.5, glass_hi),
        (glass.front_y(glass_hi) + 0.35, glass_hi),
    ])
    glass.build()


def sides(d, intake=True):
    """Skirts, the door seam and handle, the side intake ahead of the rear wheel, mirrors."""
    hz = d.hz
    clear = d.wheel_y - d.wheel_radius - 0.45
    for sx in (1, -1):
        car.decal(d, "Skirt", d.hull, sx, -clear, clear, -hz - 0.05, -hz + 0.4, "Trim", offset=0.03)
        for y in (d.cabin_front + 0.5, d.cabin_rear - 0.6):
            car.decal(d, "DoorSeam", d.hull, sx, y - 0.03, y + 0.03, -hz + 0.45, hz + 0.1, "Trim", offset=0.012)
        car.decal(d, "Handle", d.hull, sx, d.cabin_rear - 1.5, d.cabin_rear - 0.9, hz - 0.25, hz - 0.1, "Chrome",
                  offset=0.05)
        if intake:
            car.decal(d, "Intake", d.hull, sx, d.cabin_rear - 0.35, clear + 0.1, -0.35, hz - 0.15, "Carbon",
                      offset=0.03, color=CARBON)
    my = d.cabin_front + 0.9
    for sx in (1, -1):
        polished_box(d, "MirrorStalk", "Trim", (0.6, 0.14, 0.12), (sx * (d.hx - 0.2), my + 0.1, hz + 0.5), width=0.03)
        mirror = polished_box(d, "Mirror", "Paint", (0.38, 0.62, 0.36), (sx * (d.hx + 0.2), my, hz + 0.58),
                              color=d.paint, width=0.12)
        mirror.rotation_euler.z = math.radians(sx * 8)


def underbody(d, exhausts):
    """Front splitter, rear diffuser with fins, and the exhaust tips ([(x, z), ...])."""
    hy, hz = d.hy, d.hz
    polished_box(d, "Splitter", "Carbon", (d.width - 0.7, 1.1, 0.16), (0, -hy + 0.35, -hz + 0.02), color=CARBON)
    polished_box(d, "Diffuser", "Carbon", (d.width - 1.6, 1.1, 0.42), (0, hy - 0.3, -hz + 0.18), color=CARBON)
    for k in range(-2, 3):
        polished_box(d, "Fin", "Carbon", (0.1, 1.0, 0.5), (k * 0.9, hy - 0.25, -hz + 0.2), color=CARBON, width=0.03)
    for x, z in exhausts:
        tip = d.part("Exhaust", style.cylinder_y(0.26, 0.6, (x, hy + 0.05, z), segments=18), "Chrome")
        style.polish(tip, width=0.04, segments=2)
        d.part("ExhaustBore", style.cylinder_y(0.17, 0.62, (x, hy + 0.08, z), segments=18), "Tire")


def interior(d):
    """Low bucket seats, a dash and a wheel, seen through the glass."""
    seat_top = d.hz - 1.1 - d.seat_drop  # where CarFactory's seat is (SeatDrop)
    fy = d.cabin_offset - 0.5
    polished_box(d, "Dash", "Interior", (d.width - 1.6, 0.9, 0.45), (0, d.cabin_front + 0.4, d.hz + 0.35), width=0.12)
    for x in (1.1, -1.1):
        # (the cushion stays inside the body even where the real seat sits lower)
        polished_box(d, "Seat", "Interior", (1.5, 1.5, 0.45), (x, fy, max(seat_top - 0.22, -d.hz + 0.4)), width=0.15)
        back = polished_box(d, "SeatBack", "Interior", (1.45, 0.45, 2.5), (x, fy + 0.9, seat_top + 1.15), width=0.15)
        back.rotation_euler.x = math.radians(18)
    hub = Vector((1.1, d.cabin_front + 1.5, d.hz + 0.5))
    u, v = Vector((1, 0, 0)), Vector((0, -math.sin(0.5), math.cos(0.5)))
    ring = [hub + (u * math.cos(a) + v * math.sin(a)) * 0.45 for a in (k / 16 * math.tau for k in range(17))]
    d.part("SteeringWheel", style.tube(ring, 0.06, 6), "Interior")


def aero_wing(d, height, chord=1.6, back=0.95):
    """The aero kit's wing: a blade on two struts with end plates, all one part (AeroWing)."""
    hy = d.hy
    y = hy - back
    deck = height
    pieces = [
        polished_box(d, "AeroWing", "Carbon", (d.width - 1.2, chord, 0.2), (0, y + 0.1, deck + 0.9), color=CARBON,
                     width=0.06, rot=(math.radians(-7), 0, 0)),
    ]
    for sx in (1, -1):
        pieces.append(polished_box(d, "AeroWingPlate", "Carbon", (0.12, chord + 0.3, 0.7),
                                   (sx * (d.width / 2 - 0.6), y + 0.15, deck + 0.82), color=CARBON, width=0.03))
        strut = polished_box(d, "AeroWingStrut", "Carbon", (0.2, 0.55, 0.95), (sx * 1.6, y + 0.15, deck + 0.4),
                             color=CARBON, width=0.03)
        strut.rotation_euler.x = math.radians(-10)
        pieces.append(strut)
    style.apply_modifiers(pieces)
    car.join(pieces[0], pieces[1:])
    pieces[0].name = "AeroWing"
    return pieces[0]


def rims(d, color, spokes=5, mat="Rim"):
    """Wide tires and spoked rims, origins at the hub so they spin and steer (Wheel.., Hubcap..)."""
    r = d.wheel_radius
    style.SURFACES.setdefault(mat, style.SURFACES["Hubcap"])
    for fy, fname in ((-1, "F"), (1, "R")):
        for sx, sname in ((1, "L"), (-1, "R")):
            center = Vector((sx * d.wheel_x, fy * d.wheel_y, d.wheel_z))
            tire = d.part(f"Wheel{fname}{sname}", style.cylinder_x(r, 1.6, segments=32), "Tire")
            tire.location = center
            style.polish(tire, width=0.3, segments=3, angle=40)

            out = sx

            def lathe(profile):
                rings = []
                for dx, rr in profile:
                    x = out * (0.8 + dx)
                    rings.append([(x, rr * r * math.cos(t), rr * r * math.sin(t))
                                  for t in (k / 32 * math.tau for k in range(32))])
                if out < 0:
                    rings = [list(reversed(ring)) for ring in rings]
                return style.loft(rings)

            # the rim's lip and barrel, and a center cap
            hub = d.part(f"Hubcap{fname}{sname}", lathe([(-0.12, 0.74), (0.02, 0.77), (0.07, 0.72), (0.03, 0.66),
                                                           (-0.1, 0.64)]), mat, color=color)
            hub.location = center
            parts = []
            cap = d.part("Cap", lathe([(0.0, 0.2), (0.1, 0.19), (0.15, 0.12), (0.17, 0.02)]), mat, color=color)
            cap.location = center
            parts.append(cap)
            for k in range(spokes):
                t = k / spokes * math.tau
                spoke = d.part("Spoke", style.box((0.14, 0.56 * r, 0.15 * r), (0, 0.42 * r, 0)), mat, color=color)
                spoke.location = center + Vector((out * 0.82, 0, 0))
                spoke.rotation_euler.x = t
                parts.append(spoke)
            bpy.context.view_layer.update()
            style.apply_modifiers(parts)
            # bake each piece's own placement into its mesh, relative to the hub, before joining
            for p in parts:
                p.data.transform(hub.matrix_world.inverted() @ p.matrix_world)
                p.matrix_world = hub.matrix_world
            car.join(hub, parts)
            for poly in hub.data.polygons:
                poly.use_smooth = True


def finish(d):
    """Bake modifiers, merge every painted piece into Body and the trim by material (the wing,
    lamps, glass and wheels stay apart), and name every part <Car>_<Part>."""
    style.apply_modifiers([o for o in d.coll.objects if o.type == "MESH"])
    painted = [o for o in d.coll.objects if o.type == "MESH" and o.data.materials
               and o.data.materials[0].name == "Paint"]
    car.join(d.hull, [o for o in painted if o is not d.hull])
    d.hull.name = d.hull.data.name = "Body"
    keep = {o.name for o in d.coll.objects
            if o.name.startswith(("Body", "Windows", "Wheel", "Hubcap", "Headlight", "Taillight", "AeroWing"))}
    style.join_by_material(d.coll, keep=keep)
    for obj in list(d.coll.objects):
        if obj.type == "MESH":
            obj.name = obj.data.name = f"{d.name}_{obj.name.split('.')[0]}"
            tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
            if tris > 19900:
                print(f"  WARNING {obj.name}: {tris} tris")
    print(d.name, [o.name for o in d.coll.objects if o.type == "MESH"])
    return d.root


# ---- the cars -------------------------------------------------------------------------------

def kestrel():
    """Mid-engine wedge: a low nose, the cabin forward, a long engine deck and a ducktail."""
    d = start("Kestrel", 7.8, 2.0, 15.4, 1.9, 1.2, 1.45, 0.36, -0.02, 0.8)
    hy, hz = d.hy, d.hz
    paint = style.CAR_COLORS[0]
    body(d, [
        (-hy + 0.5, -hz), (hy - 0.4, -hz), (hy, -hz + 0.45), (hy + 0.05, 0.75), (hy - 0.15, 1.3),
        (hy - 1.2, 1.22), (d.cabin_rear + 0.4, 1.35), (d.cabin_front - 0.3, 1.3), (-5.1, 1.2), (-6.1, 0.9),
        (-6.8, 0.45), (-7.45, 0.0), (-hy - 0.05, -0.45), (-hy + 0.15, -hz + 0.2),
    ], [
        (d.cabin_front - 0.9, hz + 0.15), (d.cabin_rear + 1.0, hz + 0.15),
        (d.cabin_offset + 0.9, d.cabin_top - 0.15), (d.cabin_offset - 0.6, d.cabin_top - 0.15),
    ], paint, top_inset=2.6, glass_lo=hz + 0.45, glass_hi=d.cabin_top - 0.4)
    bvh = _bvh(d)
    for sx, side in ((1, "L"), (-1, "R")):
        top_decal(d, "LampHousing", "Carbon", (sx * 2.45, -6.55), (2.2, 0.7), yaw=sx * -18, offset=0.03, color=CARBON,
                  bvh=bvh)
        top_decal(d, f"Headlight{side}", "Headlight", (sx * 2.45, -6.55), (1.9, 0.36), yaw=sx * -18, offset=0.07, bvh=bvh)
        end_decal(d, f"Taillight{side}", "Taillight", sx * 0.25, sx * (d.hx - 0.5), 0.55, 0.78, True, bvh=bvh)
        top_decal(d, "HoodVent", "Carbon", (sx * 1.1, -4.9), (1.0, 1.2), color=CARBON, bvh=bvh)
        top_decal(d, "DeckLouver", "Carbon", (sx * 1.3, 4.6), (1.6, 2.4), color=CARBON, bvh=bvh)
    end_decal(d, "Intake", "Carbon", -2.4, 2.4, -0.75, -0.3, False, color=CARBON, bvh=bvh)
    end_decal(d, "Plate", "Plate", -0.9, 0.9, -0.2, 0.3, True, bvh=bvh)
    sides(d)
    underbody(d, [(-0.5, -0.55), (0.5, -0.55)])
    interior(d)
    aero_wing(d, 1.25)
    rims(d, GUNMETAL, spokes=5)
    return finish(d)


def seraph():
    """Grand tourer: a long hood, the cabin set back, a fastback roof and four round tail lamps."""
    d = start("Seraph", 7.8, 2.1, 16.4, 2.0, 1.25, 1.5, 0.34, 0.1, 0.8)
    hy, hz = d.hy, d.hz
    paint = style.CAR_COLORS[1]
    body(d, [
        (-hy + 0.5, -hz), (hy - 0.5, -hz), (hy, -hz + 0.4), (hy + 0.05, 0.8), (hy - 0.25, 1.25),
        (d.cabin_rear + 0.3, 1.3), (d.cabin_front - 0.2, 1.35), (-5.6, 1.25), (-6.9, 1.05), (-7.8, 0.6),
        (-hy - 0.05, 0.0), (-hy + 0.1, -hz + 0.25),
    ], [
        (d.cabin_front - 0.8, hz + 0.15), (d.cabin_rear + 1.6, hz + 0.15),
        (d.cabin_offset + 0.5, d.cabin_top - 0.15), (d.cabin_offset - 0.9, d.cabin_top - 0.15),
    ], paint, top_inset=2.4, glass_lo=hz + 0.45, glass_hi=d.cabin_top - 0.4, plan=0.22, crown=0.2)
    bvh = _bvh(d)
    for sx, side in ((1, "L"), (-1, "R")):
        top_decal(d, "LampHousing", "Carbon", (sx * 2.2, -7.0), (1.6, 0.85), yaw=sx * -8, offset=0.03, color=CARBON,
                  bvh=bvh)
        top_decal(d, f"Headlight{side}", "Headlight", (sx * 2.2, -7.0), (1.3, 0.55), yaw=sx * -8, offset=0.07, bvh=bvh)
        # two round lamps a side, as one part
        lamps = []
        for x in (1.4, 2.6):
            lamp = d.part("Lamp", style.cylinder_y(0.38, 0.2, (sx * x, hy + 0.1, 0.75), segments=20), "Taillight")
            style.polish(lamp, width=0.05, segments=2)
            lamps.append(lamp)
        style.apply_modifiers(lamps)
        car.join(lamps[0], lamps[1:])
        lamps[0].name = f"Taillight{side}"
        top_decal(d, "HoodVent", "Carbon", (sx * 1.6, -5.4), (0.8, 1.6), color=CARBON, bvh=bvh)
    end_decal(d, "Grille", "Carbon", -1.8, 1.8, -0.6, 0.35, False, color=CARBON, bvh=bvh)
    for k in range(4):
        z = -0.45 + k * 0.24
        end_decal(d, "GrilleBar", "Chrome", -1.7, 1.7, z, z + 0.05, False, offset=0.08, n=4, bvh=bvh)
    end_decal(d, "Plate", "Plate", -0.9, 0.9, -0.25, 0.25, True, bvh=bvh)
    sides(d, intake=False)
    for sx in (1, -1):  # a vent behind each front wheel instead
        car.decal(d, "FenderVent", d.hull, sx, -d.wheel_y + 1.9, -d.wheel_y + 2.6, 0.0, 0.7, "Carbon", offset=0.03,
                  color=CARBON)
    underbody(d, [(-2.2, -0.6), (-1.6, -0.6), (1.6, -0.6), (2.2, -0.6)])
    interior(d)
    aero_wing(d, 1.3, back=0.8)
    rims(d, CHROME, spokes=7, mat="RimChrome")
    return finish(d)


def voltaic():
    """Hypercar: a bubble canopy, tall front fenders, a dorsal fin and light bars front and back."""
    d = start("Voltaic", 8.0, 1.9, 16.0, 1.85, 1.15, 1.45, 0.34, -0.03, 0.75)
    hy, hz = d.hy, d.hz
    paint = style.CAR_COLORS[4]
    body(d, [
        (-7.5, -hz), (7.6, -hz), (8.0, -0.5), (8.05, 0.7), (7.9, 1.15), (6.6, 1.35), (5.4, 1.4),
        (d.cabin_rear + 0.3, 1.3), (d.cabin_front - 0.3, 1.28), (-5.4, 1.32), (-6.4, 1.0), (-7.2, 0.45),
        (-7.85, -0.05), (-8.05, -0.5), (-7.85, -0.8),
    ], [
        (d.cabin_front - 1.0, hz + 0.15), (d.cabin_rear + 1.0, hz + 0.15),
        (d.cabin_offset + 0.8, d.cabin_top - 0.1), (d.cabin_offset - 0.5, d.cabin_top - 0.1),
    ], paint, top_inset=3.0, glass_lo=hz + 0.45, glass_hi=d.cabin_top - 0.35, plan=0.24, crown=0.22)
    bvh = _bvh(d)
    for sx, side in ((1, "L"), (-1, "R")):
        end_decal(d, "LampHousing", "Carbon", sx * 0.2, sx * (d.hx - 0.55), -0.02, 0.3, False, offset=0.03,
                  color=CARBON, bvh=bvh)
        end_decal(d, f"Headlight{side}", "Headlight", sx * 0.3, sx * (d.hx - 0.7), 0.05, 0.22, False, offset=0.07,
                  bvh=bvh)
        end_decal(d, f"Taillight{side}", "Taillight", sx * 0.2, sx * (d.hx - 0.4), 0.82, 0.95, True, offset=0.06,
                  bvh=bvh)
        top_decal(d, "FenderVent", "Carbon", (sx * 2.6, -5.8), (1.1, 1.3), color=CARBON, bvh=bvh)
    end_decal(d, "Intake", "Carbon", -3.0, 3.0, -0.8, -0.2, False, color=CARBON, bvh=bvh)
    end_decal(d, "Plate", "Plate", -0.9, 0.9, -0.15, 0.35, True, bvh=bvh)
    # the dorsal fin down the engine cover
    fin = d.part("Fin", style.extrude_profile([(d.cabin_rear + 0.6, 1.2), (7.2, 1.2), (6.9, 1.6),
                                               (d.cabin_rear + 1.0, 1.95)], 0.14), "Paint", color=paint)
    style.polish(fin, width=0.05, segments=2)
    sides(d)
    underbody(d, [(0, -0.45)])
    interior(d)
    aero_wing(d, 1.4, back=0.7)
    rims(d, GOLD, spokes=10, mat="RimGold")
    return finish(d)


# ---- export ---------------------------------------------------------------------------------

def manifest(root):
    """What MeshImporter needs about each part: name, color, kind, middle, size (and pivot)."""
    roblox_export.dump(root, root.name)
    path = os.path.join(roblox_export.OUT_DIR, f"{root.name}.json")
    with open(path) as f:
        data = json.load(f)
    parts = []
    for p in data["parts"]:
        pos = p["positions"]
        size = [round(2 * max(pos[i::3]), 3) for i in range(3)]
        entry = {"name": p["name"], "color": p["color"], "kind": p["kind"], "center": p["center"], "size": size}
        if "pivot" in p:
            entry["pivot"] = p["pivot"]
        parts.append(entry)
    return {"name": root.name, "parts": parts}


def export(roots):
    bpy.ops.object.select_all(action="DESELECT")
    for root in roots:
        for o in root.children:
            o.select_set(True)
    folder = os.path.join(style.EXPORT_DIR, "bundles")
    os.makedirs(folder, exist_ok=True)
    path = os.path.join(folder, "Supercars.fbx")
    bpy.ops.export_scene.fbx(filepath=path, use_selection=True, object_types={"MESH"}, apply_unit_scale=True,
                             apply_scale_options="FBX_SCALE_ALL", axis_forward="Z", axis_up="Y",
                             mesh_smooth_type="FACE", use_mesh_modifiers=True, bake_space_transform=True)
    text = json.dumps([manifest(r) for r in roots], separators=(",", ":"))
    with open(os.path.join(folder, "Supercars.json"), "w") as f:
        f.write(text)
    mesh_data = os.path.join(os.path.dirname(style.ART_DIR), "..", "src", "tools", "MeshData", "Supercars.txt")
    with open(os.path.normpath(mesh_data), "w") as f:
        f.write(text)
    print(f"Supercars: {os.path.getsize(path) // 1024} KB")


def previews(roots, out):
    """Each car alone, from the front three-quarter, the rear three-quarter and the side."""
    import kit

    importlib.reload(kit)
    for root in roots:
        root.location = (0, 0, 2.25)  # wheels on the ground
    for root in roots:
        for other in roots:
            for o in other.children:
                o.hide_render = other is not root
        bpy.context.view_layer.update()
        name = root.name.lower()
        kit.shoot(out, f"{name}_front", (-17, 7, -20), (0, 1.2, 0), lens=50, size=(1200, 700))
        kit.shoot(out, f"{name}_rear", (16, 8, 20), (0, 1.2, 0), lens=50, size=(1200, 700))
        kit.shoot(out, f"{name}_side", (-30, 2.5, 0), (0, 1.5, 0), lens=55, size=(1200, 520))
    for root in roots:
        root.location = (0, 0, 0)
        for o in root.children:
            o.hide_render = False


def main():
    style.reset_scene()
    roots = [kestrel(), seraph(), voltaic()]
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(style.ART_DIR, "supercars.blend"))
    export(roots)
    out = os.environ.get("PREVIEW_DIR")
    if out:
        previews(roots, out)


if __name__ == "__main__":
    main()
