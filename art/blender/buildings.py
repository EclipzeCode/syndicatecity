"""Building variants for the v0.1 map, sized to the lots MapBuilder.luau builds on.

Each variant is exported to art/export/buildings/<Name>.fbx with its origin at the center of
the footprint on the ground and its street face at -Y (Roblox -Z). Body is the tintable wall,
so MapBuilder can keep picking colors from Palette.Buildings / Palette.Industrial.

    blender --background --python art/blender/buildings.py
"""

import importlib
import math
import os
import sys

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import building  # noqa: E402

importlib.reload(building)
style = building.style
B = building.BUILDINGS
PAL = building.PAL
FLOOR = building.FLOOR
Building, faces = building.Building, building.faces


def offset_face(face, dx, dy):
    name, c, t, n, width = face
    return (name, c + Vector((dx, dy, 0)), t, n, width)


# --- downtown -------------------------------------------------------------------------------


def shop(name, w, d, h, wall, awning, seed):
    """lowBlock storefront: shop on the ground floor, flats above (MapBuilder: ~29 x 56, 18-32 tall)."""
    b = Building(name, wall, seed)
    b.box("Body", (w, d, h), (0, 0, h / 2))
    b.plinth(w, d)
    b.quoins(w, d, 1.4, h - 1.8)
    front = faces(w, d)[0]
    b.storefront(front, w - 9, height=10.5, awning=awning)
    b.band("Trim", w, d, 12.4, 13.4, 0.45)
    b.blade_sign(front, -w / 2 + 2.2, 17.0, awning, height=5.5)
    floors = int((h - 15) // FLOOR) + 1
    b.punched_windows(w, d, floors, 15.0, win_w=4.4, win_h=6.0, spacing=7.0)
    b.parapet(w, d, h)
    b.roof_units(w, d, h, count=2)
    return b


def midrise(name, w, d, h, wall, awning, seed):
    """Apartments over a shop, with railed balconies on the street face."""
    b = Building(name, wall, seed)
    b.box("Body", (w, d, h), (0, 0, h / 2))
    b.plinth(w, d)
    b.quoins(w, d, 1.4, h - 1.8)
    front = faces(w, d)[0]
    b.storefront(front, w - 12, height=10.5, awning=awning)
    b.band("Trim", w, d, 12.4, 13.4, 0.45)
    floors = int((h - 15) // FLOOR) + 1
    b.punched_windows(w, d, floors, 15.0, win_w=4.6, win_h=6.2, spacing=8.0)
    for f in range(1, floors):
        z = 15.0 + f * FLOOR
        for u in building.bays(w, 8.0)[1::2]:
            # slab, front and side rails, balusters
            b.face_box("Trim", front, u, z - 0.55, 6.4, 2.8, 0.5, 0)
            b.face_box("Sash", front, u, z + 2.6, 6.4, 0.25, 0.25, 2.55)
            for side in (-1, 1):
                b.face_box("Sash", front, u + side * 3.1, z + 1.25, 0.25, 2.8, 0.25, 0)
                b.face_box("Sash", front, u + side * 3.1, z + 1.0, 0.25, 0.25, 3.0, 2.55)
            for k in range(9):
                b.face_box("Sash", front, u - 2.8 + k * 0.7, z + 1.0, 0.12, 0.12, 3.0, 2.6)
    b.parapet(w, d, h)
    b.roof_units(w, d, h, count=3)
    return b


def glass_shaft(b, w, d, z0, floors, chamfer, offset=(0, 0), bay=6.0):
    """Curtain-wall office floors: a Body core with a tinted spandrel per floor, a near
    full-height glass band and light metal fins on every bay. Returns the top height."""
    for f in range(floors):
        zf = z0 + f * FLOOR
        b.prism("Body", w + 0.5, d + 0.5, chamfer + 0.2, zf, zf + 2.4, offset)
        b.prism("Windows", w, d, chamfer, zf + 2.4, zf + FLOOR, offset)
        b.lit_bays(w, d, zf + 2.7, zf + FLOOR - 0.3, bay, offset, straight=chamfer)
    top = z0 + floors * FLOOR
    b.prism("Body", w - 1, d - 1, chamfer, z0, top, offset)
    ox, oy = offset
    for name, c, t, n, width in faces(w, d):
        straight = width - 2 * chamfer
        k = max(1, int(straight // bay))
        c = c + Vector((ox, oy, 0))
        for i in range(k + 1):
            u = -straight / 2 + i * straight / k
            b.face_box("Mullions", (name, c, t, n, width), u, (z0 + top) / 2, 0.35, 0.55, top - z0, 0)
    return top


def office_top(b, w, d, h, chamfer, offset=(0, 0), units=3):
    """Parapet as a solid chamfered cap, a dark roof inset into it and a metal coping."""
    b.prism("Body", w + 0.5, d + 0.5, chamfer + 0.2, h, h + 2.0, offset)
    b.prism("Mullions", w + 0.9, d + 0.9, chamfer + 0.35, h + 2.0, h + 2.35, offset)
    b.prism("Roof", w - 1.6, d - 1.6, max(0.5, chamfer - 0.6), h + 2.35, h + 2.45, offset)
    b.roof_units(w - 6, d - 6, h + 1.0, count=units, offset=offset)


def lobby(b, w, d, height, chamfer, canopy_w=16):
    """Recessed double-height glass lobby under the first floor slab, with a front canopy."""
    b.batch("Door", color=PAL["Glass"], surface="Glass")
    b.prism("WindowsShop", w - 3, d - 3, max(0.5, chamfer - 1), 0, height)
    for name, c, t, n, width in faces(w - 3, d - 3):
        straight = width - 2 * chamfer
        for i in range(5):
            u = -straight / 2 + i * straight / 4
            b.face_box("Mullions", (name, c, t, n, width), u, height / 2, 0.5, 0.3, height, 0)
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.box("Mullions", (1.4, 1.4, height), (sx * (w / 2 - chamfer - 1), sy * (d / 2 - 1.2), height / 2))
    front = faces(w - 3, d - 3)[0]
    b.face_quad("Door", front, -4, 4, 0.2, 8, out=0.1)
    b.face_box("Mullions", front, 0, 8.4, canopy_w, 7.5, 0.8, 0)
    b.face_box("Lamp", front, 0, 7.95, canopy_w - 2, 6.5, 0.1, 0.5)
    b.plinth(w - 3, d - 3, height=0.6, out=0.5)


def office(name, w, d, floors, wall, seed, crown=False):
    """Glass office: lobby, curtain-wall floors, flat roof; `crown` adds a set-back lantern and mast."""
    b = Building(name, wall, seed)
    b.batch("Windows", color=building.CURTAIN_GLASS, surface="Glass")
    ch = 4.0
    lobby(b, w, d, 11.6, ch)
    b.prism("Body", w + 0.5, d + 0.5, ch + 0.2, 11.6, 13.4)
    h = glass_shaft(b, w, d, 13.4, floors, ch)
    if crown:
        cw = w - 14
        office_top(b, w, d, h, ch, units=0)
        top = glass_shaft(b, cw, cw, h + 2.45, 1, ch - 1, bay=4.0)
        b.prism("Lamp", cw + 0.6, cw + 0.6, ch - 0.8, top, top + 0.5)
        office_top(b, cw, cw, top + 0.5, ch - 1, units=1)
        b.cylinder("Mullions", 0.6, 22, (5, 5, top + 2.9), segments=8)
        b.cylinder("Lamp", 0.7, 0.8, (5, 5, top + 24.9), segments=8)
        h = top + 2.9
    else:
        office_top(b, w, d, h, ch)
    print(f"  {name}: {w} x {d}, {h:.0f} tall")
    return b


def tower(name, wall, seed):
    """Downtown tower (MapBuilder's single-building blocks): stone podium plus a chamfered
    glass shaft, a set-back lantern crown and a spire."""
    w, d, ph = 100, 100, 26
    b = Building(name, wall, seed)
    b.batch("Windows", color=building.CURTAIN_GLASS, surface="Glass")
    # podium: two stories of punched stone with a lobby cut into the front
    b.prism("Body", w, d, 6, 0, ph)
    b.plinth(w, d, height=1.6)
    front = faces(w, d)[0]
    for face in faces(w, d):
        for u in building.bays(face[4] - 12, 8.0):
            if face[0] == "front" and abs(u) < 22:
                continue
            b.window(face, u, 3.0, 5.0, 8.0, mullions=1, key="Mullions")
            b.window(face, u, 15.0, 5.0, 7.0, mullions=1, key="Mullions")
    b.face_quad("WindowsShop", front, -20, 20, 0.6, 11.5, out=0.08)
    for u in range(-20, 21, 5):
        b.face_box("Mullions", front, u, 6, 0.5, 0.35, 11.5, 0)
    b.face_box("Mullions", front, 0, 12.2, 46, 8, 0.9, 0)
    b.face_box("Lamp", front, 0, 11.7, 44, 7, 0.1, 0.5)
    b.batch("Door", color=PAL["Glass"], surface="Glass")
    b.face_quad("Door", front, -5, 5, 0.2, 9, out=0.2)
    b.cornice(w - 2, d - 2, ph, dentils=False)
    b.prism("Body", w + 0.6, d + 0.6, 6.2, ph, ph + 1.6)
    b.prism("Mullions", w + 1.0, d + 1.0, 6.4, ph + 1.6, ph + 1.9)
    b.prism("Roof", w - 1, d - 1, 5.5, ph + 1.9, ph + 2.0)
    # shaft
    sw, floors = 70, 10
    sh = glass_shaft(b, sw, sw, ph + 2.0, floors, 7.0)
    b.prism("Body", sw + 0.5, sw + 0.5, 7.2, sh, sh + 1.4)
    # lantern crown
    cw = 50
    top = glass_shaft(b, cw, cw, sh + 1.4, 2, 6.0, bay=4.0)
    b.prism("Lamp", cw + 0.6, cw + 0.6, 6.2, top, top + 0.6)
    office_top(b, cw, cw, top + 0.6, 6.0, units=0)
    b.roof_units(sw - 6, sw - 6, sh + 1.4, count=0)
    b.prism("Mullions", 14, 14, 3, top + 3.0, top + 9.0)
    b.cylinder("Mullions", 1.2, 4, (0, 0, top + 9.0), segments=10)
    _cone(b, "Mullions", (0, 0, top + 13.0), 26, 1.0, 0.15, segments=10)
    b.cylinder("Lamp", 0.5, 0.8, (0, 0, top + 39.0), segments=8)
    # roof units on the shaft's setback ring
    for x, y in ((-24, -24), (24, 24), (-24, 24)):
        b.box("RoofUnits", (7, 5, 3), (x, y, sh + 2.9))
        b.cylinder("Frame", 1.1, 0.15, (x, y, sh + 4.42), segments=12)
    print(f"  {name}: {w} x {d}, {top + 39:.0f} tall")
    return b


def brick_block(name, w, d, h, wall, seed):
    """Old brick block between downtown and industrial (MapBuilder: ~110 x 110, 24-44 tall)."""
    b = Building(name, wall, seed)
    b.batch("Trim", color=building.SIDEWALK)
    b.box("Body", (w, d, h), (0, 0, h / 2))
    front = faces(w, d)[0]
    for u in (-w / 4, w / 4):
        b.storefront(offset_face(front, u, 0), 36, height=10, awning=building.CONTAINERS[2])
    b.punched_windows(w, d, 1, 3.0, win_w=5, win_h=6.5, spacing=9.0, skip=("front",))
    b.punched_windows(w, d, 2, 3.0 + FLOOR, win_w=5, win_h=6.5, spacing=9.0)
    b.band("Trim", w, d, 11.8, 12.6, 0.3)
    b.parapet(w, d, h, height=2.2)
    # rooftop water tower
    b.batch("WaterTower", color=PAL["Wood"], surface="Wood")
    tx, ty, base = w / 4, d / 4, h + 0.3
    for lx in (-4, 4):
        for ly in (-4, 4):
            b.cylinder("Frame", 0.4, 10, (tx + lx, ty + ly, base), segments=6)
    b.cylinder("WaterTower", 6.5, 10, (tx, ty, base + 10), segments=12)
    bm = b.batch("WaterTower")
    bmesh.ops.create_cone(bm, cap_ends=True, segments=12, radius1=7.2, radius2=0.3, depth=4,
                          matrix=Matrix.Translation((tx, ty, base + 22)))
    b.roof_units(w / 2, d / 2, h, count=2, offset=(-w / 4, -d / 4))
    return b


# --- landmarks ------------------------------------------------------------------------------


def police_station(name):
    """MapBuilder's PoliceStation (100 x 62 x 30). Its street faces Roblox +Z there, so rotate the
    model 180 degrees when placing it. Sign is a flat panel for the "POLICE" SurfaceGui."""
    w, d, h = 100, 62, 30
    b = Building(name, PAL["PoliceWhite"], seed=7)
    b.batch("Stripe", color=PAL["PoliceNavy"], surface="Accent")
    b.batch("Sign", color=PAL["PoliceNavy"], surface="Accent")
    b.box("Body", (w, d, h), (0, 0, h / 2))
    for face in faces(w, d):
        for f, z in enumerate((3.5, 3.5 + FLOOR)):
            for u in building.bays(face[4], 8.0):
                if face[0] == "front" and f == 0 and abs(u) < 10:
                    continue  # entrance
                b.window(face, u, z, 4.4, 6.5)
    b.band("Stripe", w, d, 22.5, 25.0, 0.25)
    b.parapet(w, d, h)
    front = faces(w, d)[0]
    b.face_box("Sign", front, 0, h + 3.8, 30, 0.6, 5, 0)  # stands on the parapet
    # entrance: glass doors, canopy on two columns, steps
    b.face_quad("Windows", front, -6, 6, 1.2, 9.5, out=0.08)
    b.face_box("Frame", front, 0, 5.3, 12.8, 0.4, 0.4, 0)
    b.face_box("Frame", front, 0, 9.7, 12.8, 0.4, 0.4, 0)
    b.face_box("Frame", front, 0, 5.3, 0.4, 0.4, 8.6, 0)
    b.face_box("Trim", front, 0, 11.0, 20, 8, 0.8, 0)
    for u in (-9, 9):
        b.face_box("Trim", front, u, 5.3, 1.2, 1.2, 10.6, 6.5)
    for i in range(3):
        b.face_box("Trim", front, 0, 0.2 + i * 0.4, 16 - i * 2, 9.5 - i * 2, 0.4, 0)
    # flag pole on the front lawn
    b.cylinder("Frame", 0.3, 30, (-38, -d / 2 - 10, 0), segments=6)
    b.box("Stripe", (5, 0.15, 3), (-35.3, -d / 2 - 10, 27.6))
    b.roof_units(w, d, h, count=4)
    return b


def warehouse(name, w, d, h, wall, seed):
    """Industrial warehouse (MapBuilder: ~126 x 122, 28-34 tall): ribbed cladding on a concrete
    base, roll doors under canopies, clerestory windows and a standing-seam roof with a ridge vent."""
    b = Building(name, wall, seed)
    b.batch("RollDoor", color=tuple(c * 0.8 for c in B["steel"]), surface="Metal")
    b.batch("Bollards", color=building.YELLOW, surface="Accent", bevel=0.15)
    b.batch("Plinth", color=rgb(150, 146, 140))
    b.batch("Sign", color=rgb(244, 240, 230), surface="Accent", bevel=0.12)
    # ribs are tinted with the wall (MapBuilder tints every part named Body*) but not beveled
    b.batch("BodyRibs", color=wall, surface="Wall")
    b.batch("Seams", color=PAL["Roof"], surface="Roof")
    b.box("Body", (w, d, h), (0, 0, h / 2))
    b.plinth(w, d, height=3.2, out=0.5)
    front = faces(w, d)[0]
    doors = max(2, int(w // 30))
    door_us = [(-0.5 + (i + 0.5) / doors) * w for i in range(doors)]
    # ribbed cladding, kept clear of the doors and the clerestory
    for face in faces(w, d):
        for k in range(int(face[4] // 4)):
            u = -face[4] / 2 + 2 + k * 4
            if face[0] == "front" and any(abs(u - du) < 9.5 for du in door_us):
                continue
            b.face_box("BodyRibs", face, u, (3.2 + h - 8.5) / 2, 0.7, 0.35, h - 8.5 - 3.2, 0)
            b.face_box("BodyRibs", face, u, h - 1.4, 0.7, 0.35, 2.8, 0)
        for u in building.bays(face[4], 10.0, margin=4.0):
            b.window(face, u, h - 7.6, 7.0, 3.2, frame=0.3, depth=0.35, mullions=2, transom=False,
                     sill=False, header=False, key="Frame")
    b.band("Frame", w, d, h - 8.3, h - 7.8, 0.45)
    b.band("Frame", w, d, h - 0.9, h, 0.55)  # eave fascia
    b.quoins(w, d, 3.2, h - 0.9, size=1.6, key="Frame")
    for du in door_us:
        b.face_box("Frame", front, du, 9.5, 18.2, 0.45, 19.0, 0)
        b.face_box("RollDoor", front, du, 9, 16, 0.6, 18, 0)
        for s_ in range(14):
            b.face_box("RollDoor", front, du, 0.9 + s_ * 1.3, 16, 0.75, 0.18, 0)
        b.face_box("Frame", front, du, 19.7, 18.4, 1.6, 1.6, 0)  # coil housing
        # canopy on two raked brackets, with a light under it
        b.face_box("Frame", front, du, 22.4, 21, 5.2, 0.6, 0)
        for side in (-1, 1):
            c = front[1] + front[2] * (du + side * 9.8)
            m = Matrix.Translation(c + front[3] * 2.4 + Vector((0, 0, 20.9))) @ Matrix.Rotation(math.radians(-34), 4, "X") @ Matrix.Diagonal((0.35, 5.4, 0.35, 1))
            bmesh.ops.create_cube(b.batch("Frame"), size=1.0, matrix=m)
        b.face_box("Lamp", front, du, 22.05, 12, 0.8, 0.12, 3.6)
        for side in (-1, 1):
            c = front[1] + front[2] * (du + side * 9.8) + front[3] * 1.4
            b.cylinder("Bollards", 0.55, 3.6, c, segments=10)
            b.cylinder("Frame", 0.6, 0.4, c + Vector((0, 0, 2.6)), segments=10)
    # personnel door with a little hood and steps, and the company sign beside the doors
    b.face_box("Frame", front, w / 2 - 6, 4.2, 4.6, 0.45, 8.4, 0)
    b.face_box("RollDoor", front, w / 2 - 6, 4.0, 3.6, 0.6, 7.8, 0)
    b.face_box("Frame", front, w / 2 - 6, 9.1, 6, 2.8, 0.4, 0)
    b.face_box("Plinth", front, w / 2 - 6, 0.25, 6, 2.4, 0.5, 0)
    b.face_box("Sign", front, 0, h - 11.6, 30, 0.5, 5.0, 0)
    b.face_box("Frame", front, 0, h - 11.6, 31, 0.3, 5.8, 0)
    # downspouts at the corners
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.cylinder("Frame", 0.45, h - 1, (sx * (w / 2 + 0.9), sy * (d / 2 + 0.9), 0), segments=8)
    # standing-seam roof, ridge vent and skylights
    rise = 8
    b.gable("Roof", w, d, h, rise=rise, overhang=1.2)
    b.gable_wall("Body", w, d, h, rise)
    hd = d / 2 + 1.2
    slope = math.atan2(rise, hd)
    length = math.hypot(hd, rise)
    for side in (-1, 1):
        for k in range(int((w + 2) // 3)):
            x = -w / 2 - 0.6 + k * 3 + 1.5
            center = Vector((x, side * hd / 2, h + 0.6 + rise / 2 + 0.12))
            m = Matrix.Translation(center) @ Matrix.Rotation(side * -slope, 4, "X") @ Matrix.Diagonal((0.22, length, 0.22, 1))
            bmesh.ops.create_cube(b.batch("Seams"), size=1.0, matrix=m)
        for x in (-w / 3, 0, w / 3):
            center = Vector((x, side * hd * 0.45, h + 0.6 + rise * 0.55 + 0.1))
            m = Matrix.Translation(center) @ Matrix.Rotation(side * -slope, 4, "X") @ Matrix.Diagonal((12, 9, 0.3, 1))
            bmesh.ops.create_cube(b.batch("Windows"), size=1.0, matrix=m)
    b.box("RoofUnits", (w - 20, 3.0, 1.8), (0, 0, h + rise + 1.2))
    b.box("Frame", (w - 19, 3.8, 0.4), (0, 0, h + rise + 2.2))
    return b


# The crash pad's door (MapBuilder's CRASH_PADS "ROOM 7") fills this ground-floor doorway, so the
# motel leaves it open. Blender x of the room (Roblox x is -x).
MOTEL_PAD_ROOM = -20.0


def motel(name):
    """Sunset Motel (110 x 26 x 22): a retro two-story motor court. Pink stucco over a stone
    base, teal-and-cream trim, a deep balcony on square posts with white railings, framed doors
    with number plates and porch lamps, windows over AC units, a shingled hip roof on a wide
    overhang, the office at the west end and the stair, ice machine and vending at the east end."""
    w, d, h = 110, 26, 22
    teal = rgb(64, 150, 150)
    cream = rgb(246, 236, 214)
    b = Building(name, B["pink"], seed=3)
    b.batch("Roof", color=rgb(196, 98, 72))
    b.batch("Shingles", color=rgb(172, 82, 60), surface="Roof")
    b.batch("Sash", color=rgb(250, 246, 238))
    b.batch("Trim", color=cream)
    b.batch("Accent", color=teal, surface="Accent", bevel=0.12)
    b.batch("MotelDoors", color=rgb(56, 118, 176), surface="Accent", bevel=0.08)
    b.batch("Plates", color=rgb(236, 196, 92), surface="Accent")
    b.batch("Interior", color=building.INTERIOR, surface="Roof")
    b.batch("Stone", color=rgb(170, 160, 150), surface="Concrete", bevel=0.12)
    b.batch("Deck", color=rgb(200, 192, 180), surface="Concrete")
    b.box("Body", (w, d, h), (0, 0, h / 2))
    b.box("Stone", (w + 0.6, d + 0.6, 1.4), (0, 0, 0.7))
    front = faces(w, d)[0]
    yf = -d / 2
    # floor line: a cream band all round with a teal pinstripe
    b.band("Trim", w, d, 10.6, 11.6, 0.35)
    b.band("Accent", w, d, 11.6, 11.9, 0.3)
    b.cornice(w, d, h, dentils=False)
    # rooms: u = -46 .. 45 every 13 (Blender x), both floors
    rooms = [-46 + i * 13 for i in range(8)]
    office = rooms[-1]  # the west end, nearest the road sign
    for z in (0.6, 11.9):
        for u in rooms:
            if z < 1 and u == office:
                continue
            b.face_box("Sash", front, u, z + 4.3, 5.8, 0.4, 8.8, 0)
            b.face_box("Accent", front, u, z + 8.95, 6.6, 0.7, 0.5, 0)
            if not (z < 1 and abs(u - MOTEL_PAD_ROOM) < 0.1):
                b.face_box("MotelDoors", front, u, z + 4.1, 4.6, 0.5, 8.0, 0)
                b.face_box("Frame", front, u - 1.6, z + 3.9, 0.3, 0.75, 0.3, 0)  # knob
            else:
                b.face_quad("Interior", front, u - 2.4, u + 2.4, z + 0.1, z + 8.1, out=0.05)
            b.face_box("Plates", front, u, z + 6.8, 1.4, 0.6, 0.7, 0)
            b.face_box("Lamp", front, u + 3.4, z + 7.4, 0.6, 0.5, 0.8, 0)
            b.face_box("Frame", front, u + 3.4, z + 7.95, 0.8, 0.7, 0.2, 0)
            b.window(front, u + 6.4, z + 3.0, 4.4, 4.2, mullions=1, transom=False)
            b.face_box("RoofUnits", front, u + 6.4, z + 1.55, 3.0, 1.4, 1.6, 0)
            b.face_box("Frame", front, u + 6.4, z + 1.55, 2.2, 1.45, 1.0, 0)
    # the office: a big window, a glass door and an OFFICE plate in teal
    b.window(front, office + 2.5, 2.4, 8.5, 6.0, mullions=2, transom=True)
    b.face_box("Sash", front, office - 4.2, 4.3, 3.8, 0.4, 8.6, 0)
    b.face_quad("WindowsShop", front, office - 5.8, office - 2.6, 0.7, 8.0, out=0.45)
    b.face_box("Accent", front, office + 1.0, 9.4, 13, 0.8, 1.2, 0)
    b.face_box("Lamp", front, office + 1.0, 9.4, 11, 0.85, 0.5, 0.05)
    # balcony: slab with a teal fascia, square posts with bases and caps, white railing
    b.box("Deck", (w + 1.2, 8.6, 0.9), (0, yf - 4.3, 11.05))
    b.box("Accent", (w + 1.6, 0.5, 1.5), (0, yf - 8.6, 10.95))
    b.box("Trim", (w + 1.8, 0.6, 0.3), (0, yf - 8.6, 11.85))
    post_xs = [-52 + k * 13 for k in range(9)]
    for x in post_xs:
        for z0, z1 in ((0.0, 10.2), (11.9, h)):
            b.box("Sash", (1.3, 1.3, z1 - z0), (x, yf - 7.8, (z0 + z1) / 2))
            b.box("Trim", (1.9, 1.9, 0.5), (x, yf - 7.8, z0 + 0.25))
        b.box("Trim", (1.9, 1.9, 0.5), (x, yf - 7.8, 9.95))
    for k in range(len(post_xs) - 1):
        x0, x1 = post_xs[k] + 0.65, post_xs[k + 1] - 0.65
        mid, span = (x0 + x1) / 2, x1 - x0
        b.box("Sash", (span, 0.4, 0.35), (mid, yf - 7.8, 15.4))
        b.box("Sash", (span, 0.25, 0.25), (mid, yf - 7.8, 12.6))
        n = int(span // 1.0)
        for i in range(1, n):
            b.box("Sash", (0.14, 0.14, 2.8), (x0 + span * i / n, yf - 7.8, 14.0))
    # stair at the east end (Blender -x): treads, stringers, posts and a rail
    sx0 = -w / 2 - 1.5
    for s_ in range(12):
        b.box("Deck", (1.1, 4.2, 0.5), (sx0 - s_ * 1.0, yf - 5.6, 11 - (s_ + 1) * 0.95 + 0.7))
    run, ang = math.hypot(12, 11.4), math.atan2(11.4, 12)
    for y in (yf - 7.8, yf - 3.4):
        m = Matrix.Translation((sx0 - 5.5, y, 5.6)) @ Matrix.Rotation(-ang, 4, "Y") @ Matrix.Diagonal((run, 0.35, 0.9, 1))
        bmesh.ops.create_cube(b.batch("Accent"), size=1.0, matrix=m)
        m = Matrix.Translation((sx0 - 5.5, y, 8.9)) @ Matrix.Rotation(-ang, 4, "Y") @ Matrix.Diagonal((run, 0.25, 0.25, 1))
        bmesh.ops.create_cube(b.batch("Sash"), size=1.0, matrix=m)
        b.box("Sash", (0.4, 0.4, 3.0), (sx0 - 11.6, y, 1.5))
    # ice machine and vending under the balcony by the stair
    b.box("Sash", (3.2, 2.6, 6.0), (-w / 2 + 3.0, yf - 1.4, 3.6))
    b.box("Accent", (3.3, 2.7, 1.2), (-w / 2 + 3.0, yf - 1.4, 6.0))
    b.box("Frame", (2.6, 0.1, 1.8), (-w / 2 + 3.0, yf - 2.75, 3.4))
    b.box("MotelDoors", (3.0, 2.4, 7.0), (-w / 2 + 7.0, yf - 1.3, 4.1))
    b.box("Windows", (2.2, 0.1, 3.6), (-w / 2 + 7.0, yf - 2.55, 5.0))
    # planters along the front, between the posts
    for x in post_xs[1:-1:2]:
        b.box("Stone", (3.2, 1.6, 1.4), (x + 6.5, yf - 8.3, 0.7))
        b.batch("Leaves", color=rgb(92, 160, 86), surface="Accent")
        bmesh.ops.create_icosphere(b.batch("Leaves"), subdivisions=2, radius=1.1, matrix=Matrix.Translation((x + 5.8, yf - 8.3, 2.0)))
        bmesh.ops.create_icosphere(b.batch("Leaves"), subdivisions=2, radius=0.9, matrix=Matrix.Translation((x + 7.2, yf - 8.3, 1.9)))
    # hipped roof over the rooms and the balcony, on a teal fascia, with shingle courses
    ry0, ry1 = yf - 9.8, d / 2 + 1.6
    x0, x1 = -w / 2 - 2.2, w / 2 + 2.2
    b.box("Accent", (x1 - x0 + 0.4, ry1 - ry0 + 0.4, 1.0), (0, (ry0 + ry1) / 2, h + 0.5))
    z0, rise = h + 1.0, 7.0
    inset = (ry1 - ry0) / 2 - 0.05  # the hips meet in a ridge along the building
    bm = b.batch("Roof")
    lo = [(x0, ry0), (x1, ry0), (x1, ry1), (x0, ry1)]
    hi = [(x0 + inset, ry0 + inset), (x1 - inset, ry0 + inset), (x1 - inset, ry1 - inset), (x0 + inset, ry1 - inset)]
    vl = [bm.verts.new((x, y, z0)) for x, y in lo]
    vh = [bm.verts.new((x, y, z0 + rise)) for x, y in hi]
    new = [bm.faces.new(list(reversed(vl))), bm.faces.new(vh)]
    for i in range(4):
        j = (i + 1) % 4
        new.append(bm.faces.new((vl[i], vl[j], vh[j], vh[i])))
    bmesh.ops.recalc_face_normals(bm, faces=new)
    # shingle courses on the long slopes, front and back, and a cap along the ridge
    for k in range(1, 8):
        t = k / 8
        for sgn, y_edge in ((-1, ry0), (1, ry1)):
            y = y_edge - sgn * inset * t
            xa, xb = x0 + inset * t, x1 - inset * t
            _beam(b, "Shingles", (xa, y, z0 + rise * t + 0.12), (xb, y, z0 + rise * t + 0.12), 0.35, 0.18)
    ym = (ry0 + ry1) / 2
    _beam(b, "Trim", (x0 + inset - 0.3, ym, z0 + rise + 0.15), (x1 - inset + 0.3, ym, z0 + rise + 0.15), 0.9, 0.5)
    # small bathroom windows on the back, one per room and floor
    back = faces(w, d)[1]
    for z in (4.5, 15.8):
        for u in rooms:
            b.window(back, -u, z, 2.6, 2.4, mullions=0, transom=False, header=False)
    for face in faces(w, d)[2:]:
        for z in (3.5, 14.8):
            b.window(face, 0, z, 4.0, 4.0, mullions=1, transom=False)
    for x in (-30, 0, 30):
        b.cylinder("RoofUnits", 0.6, 3.0, (x, 7.0, z0 + 2.6), segments=8)
    return b


def gas_station(name):
    """Gas station: a rounded canopy over two pump islands at the origin, the shop 50 studs
    behind (Roblox +Z)."""
    b = Building(name, PAL["PoliceWhite"], seed=5)
    red = building.CONTAINERS[0]
    b.batch("Body", bevel=0.6)
    b.batch("Accent", color=red, surface="Accent", bevel=0.2)
    b.batch("Shop", color=B["sand"], surface="Wall", bevel=0.3)
    b.batch("Pumps", color=rgb(244, 244, 240), surface="Accent", bevel=0.25)
    b.batch("Lights", color=PAL["Headlight"], surface="Headlight")
    b.batch("Bollards", color=building.YELLOW, surface="Accent", bevel=0.15)
    # canopy: thick rounded slab, red fascia stripe with a white pinline, recessed lights
    b.box("Body", (60, 36, 3.2), (0, 0, 18.2))
    b.box("Accent", (60.5, 36.5, 1.3), (0, 0, 18.0))
    b.box("Trim", (60.7, 36.7, 0.25), (0, 0, 18.95))
    for x in (-21, -7, 7, 21):
        for y in (-9, 9):
            b.box("Frame", (6.4, 3.4, 0.2), (x, y, 16.55))
            b.box("Lights", (5.6, 2.6, 0.12), (x, y, 16.42))
    for x in (-20, 20):
        # column with a red skirt and a pump island around it
        b.box("Trim", (1.8, 1.8, 16.6), (x, 0, 8.3))
        b.box("Accent", (2.4, 2.4, 3.0), (x, 0, 2.0))
        b.box("Trim", (5, 22, 0.6), (x, 0, 0.3))
        b.box("Plinth", (5.4, 22.4, 0.3), (x, 0, 0.15))
        for y in (-6, 6):
            # pump: white cabinet, red header, screen, holster and hose
            b.box("Pumps", (2.6, 1.6, 6.0), (x, y, 3.6))
            b.box("Accent", (2.8, 1.8, 1.2), (x, y, 7.2))
            for sy in (-1, 1):
                b.box("Windows", (1.6, 0.1, 1.2), (x, y + sy * 0.82, 5.0))
                b.box("Frame", (0.7, 0.4, 1.2), (x + 0.7, y + sy * 0.9, 3.2))
            b.cylinder("Frame", 0.12, 3.6, (x - 0.9, y, 1.0), segments=6)
        for y in (-10.6, 10.6):
            b.cylinder("Bollards", 0.45, 3.2, (x, y, 0.6), segments=10)
    # price sign at the corner of the forecourt
    b.box("Trim", (1.2, 1.2, 14), (-34, -16, 7))
    b.box("Accent", (7, 1.2, 4.2), (-34, -16, 15.6))
    b.box("Pumps", (6.0, 1.3, 2.4), (-34, -16, 11.8))
    b.box("Pumps", (6.0, 1.3, 2.4), (-34, -16, 9.0))
    # shop
    sw, sd, sh, sy = 40, 24, 16, 50
    b.box("Shop", (sw, sd, sh), (0, sy, sh / 2))
    b.plinth(sw, sd, offset=(0, sy))
    shop_front = offset_face(faces(sw, sd)[0], 0, sy)
    b.storefront(shop_front, 28, height=9)
    b.box("Accent", (sw + 0.8, sd + 0.8, 2.4), (0, sy, 12.4))
    b.box("Trim", (sw + 1.0, sd + 1.0, 0.25), (0, sy, 13.7))
    b.face_box("Body", shop_front, 0, 10.2, 18, 6, 0.8, 0)  # entrance canopy
    b.face_box("Lights", shop_front, 0, 9.75, 16, 5, 0.1, 0.5)
    for u in (-17, 17):
        b.face_box("Accent", shop_front, u, 3, 3.2, 1.8, 6, 0)  # ice chest, propane cage
    b.parapet(sw, sd, sh, offset=(0, sy), body="Shop")
    b.roof_units(sw, sd, sh, count=1, offset=(0, sy))
    return b


def sawmill(name):
    """Old Sawmill shed (44 x 28, about 20 tall): board-and-batten walls, an open front with the
    saw bench inside, a rusty standing-seam roof, a log pile and stacked lumber."""
    w, d, eave, rise = 44, 28, 13, 6
    b = Building(name, PAL["Wood"], seed=9)
    b.batch("Roof", color=B["rust"])
    b.batch("Seams", color=rgb(128, 78, 52), surface="Roof")
    b.batch("Battens", color=building.TRUNK, surface="Wood")
    b.batch("Interior", color=building.INTERIOR, surface="Roof")
    b.batch("Logs", color=rgb(132, 96, 66), surface="Wood")
    b.batch("LogEnds", color=rgb(222, 188, 140), surface="Wood")
    b.batch("Lumber", color=rgb(214, 176, 124), surface="Wood")
    b.batch("Stone", color=building.ROCK, surface="Concrete", bevel=0.1)
    b.box("Body", (w, d, eave), (0, 0, eave / 2))
    wall = [(-d / 2, eave), (0, eave + rise), (d / 2, eave)]
    _gable_infill(b, "Body", w, wall)
    b.box("Stone", (w + 0.8, d + 0.8, 1.0), (0, 0, 0.5))
    front = faces(w, d)[0]
    for face in faces(w, d):
        for k in range(int(face[4] // 2.5)):
            u = -face[4] / 2 + 1.25 + k * 2.5
            if face[0] == "front" and abs(u) < 11:
                continue
            b.face_box("Battens", face, u, eave / 2 + 0.5, 0.4, 0.2, eave - 1, 0)
    b.face_quad("Interior", front, -10, 10, 1.0, 10.5, out=0.03)
    b.face_box("Battens", front, 0, 11.0, 22, 0.6, 1.0, 0)
    for side in (-1, 1):
        b.face_box("Battens", front, side * 10.5, 5.75, 1.0, 0.6, 9.5, 0)
    # the saw bench and blade, just inside the opening
    b.box("Battens", (14, 3, 3.2), (0, -d / 2 + 3, 2.6))
    bm = b.batch("Frame")
    bmesh.ops.create_cone(bm, cap_ends=True, segments=16, radius1=2.2, radius2=2.2, depth=0.15,
                          matrix=Matrix.Translation((0, -d / 2 + 3, 4.4)) @ Matrix.Rotation(math.pi / 2, 4, "Y"))
    for face in faces(w, d)[2:]:
        b.window(face, 0, 6, 4, 3, frame=0.3, depth=0.45, mullions=1, transom=False, key="Battens")
    under = _profile_roof(b, "Roof", w, wall, overhang=1.5, thick=0.5, end_overhang=1.0)
    for k in range(int((w + 2) // 2) + 1):
        x = -w / 2 - 1.0 + k * 2
        for p, q in zip(under, under[1:]):
            _beam(b, "Seams", (x, p.x, p.y + 0.55), (x, q.x, q.y + 0.55), 0.18, 0.12)
    # a log pile by the left wall and stacked lumber by the right, on bearers
    for row, count in enumerate((4, 3, 2)):
        for i in range(count):
            x = -w / 2 + 6 + (i - (count - 1) / 2) * 2.3
            z = 1.1 + row * 1.95
            _rod(b, "Logs", (x, -d / 2 - 7, z), (x, -d / 2 - 1.5, z), 1.1, 8)
            _rod(b, "LogEnds", (x, -d / 2 - 7.08, z), (x, -d / 2 - 6.95, z), 0.85, 8)
    for x in (w / 2 - 9, w / 2 - 3):
        b.box("Battens", (0.8, 6, 0.6), (x, -d / 2 - 4.2, 0.3))
    for layer in range(5):
        for i in range(6):
            b.box("Lumber", (8.4, 0.9, 0.45), (w / 2 - 6, -d / 2 - 6.6 + i * 1.0, 0.85 + layer * 0.55))
    return b


def rest_stop(name):
    """Highway rest stop (40 x 20 x 14): restrooms, a vending machine and a shady overhang."""
    w, d, h = 40, 20, 14
    b = Building(name, B["mint"], seed=11)
    b.batch("Doors", color=building.CONTAINERS[1], surface="Accent", bevel=0.08)
    b.batch("Accent", color=building.CONTAINERS[0], surface="Accent", bevel=0.15)
    b.box("Body", (w, d, h), (0, 0, h / 2))
    b.plinth(w, d, height=1.0)
    b.quoins(w, d, 1.0, h - 1.8, size=1.4)
    front = faces(w, d)[0]
    for u in (-13, 13):
        b.face_box("Sash", front, u, 4.3, 5.2, 0.3, 8.6, 0)
        b.face_box("Doors", front, u, 4, 4.2, 0.45, 8, 0)
        b.face_box("Sash", front, u, 9.6, 2.2, 0.35, 1.6, 0)
    b.window(front, 0, 3.2, 11, 5.0, mullions=2, transom=False)
    for face in faces(w, d)[1:]:
        b.window(face, 0, 6.0, 4.0, 3.0, mullions=1, transom=False)
    # overhang on round posts with a fascia
    b.box("Trim", (w + 4, 9, 0.7), (0, -d / 2 - 4, 11.35))
    b.box("Body", (w + 4.4, 0.5, 1.4), (0, -d / 2 - 8.6, 11.3))
    for x in (-19, -7, 7, 19):
        b.cylinder("Sash", 0.4, 11, (x, -d / 2 - 8, 0), segments=10)
        b.box("Plinth", (1.2, 1.2, 0.5), (x, -d / 2 - 8, 0.25))
    for x in (-12, 0, 12):
        b.box("Lamp", (3, 1.2, 0.12), (x, -d / 2 - 4, 10.95))
    b.box("Accent", (3, 2.4, 7), (17.5, -d / 2 - 1.4, 3.5))
    b.face_quad("Windows", ("vend", Vector((17.5, -d / 2 - 2.6, 0)), Vector((1, 0, 0)), Vector((0, -1, 0)), 3),
                -1, 1, 3.5, 6, out=0.02)
    b.parapet(w, d, h)
    b.roof_units(w, d, h, count=1)
    return b


rgb = style.rgb


# --- outskirts and landmarks ----------------------------------------------------------------


def _cone(b, key, base, height, r0, r1, segments=12):
    """Tapered cylinder (or cone, r1 = 0) standing on `base`, into batch `key`."""
    m = Matrix.Translation(Vector(base) + Vector((0, 0, height / 2)))
    bmesh.ops.create_cone(b.batch(key), cap_ends=True, segments=segments, radius1=r0, radius2=r1,
                          depth=height, matrix=m)


def _dome(b, key, center, radius):
    """Upper half of a faceted ball."""
    bm = b.batch(key)
    before = set(bm.verts)
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=radius, matrix=Matrix.Translation(Vector(center)))
    for v in bm.verts:
        if v not in before:
            v.co.z = max(v.co.z, center[2])


def _beam(b, key, p0, p1, thick=0.5, thick_z=None):
    """A square timber or strut from p0 to p1."""
    p0, p1 = Vector(p0), Vector(p1)
    d = p1 - p0
    up = "Y" if abs(d.normalized().z) > 0.99 else "Z"
    rot = d.to_track_quat("X", up).to_matrix().to_4x4()
    m = Matrix.Translation((p0 + p1) / 2) @ rot @ Matrix.Diagonal((d.length, thick, thick_z or thick, 1))
    bmesh.ops.create_cube(b.batch(key), size=1.0, matrix=m)


def _rod(b, key, p0, p1, r, segments=8):
    """A round log, pipe or rail from p0 to p1."""
    p0, p1 = Vector(p0), Vector(p1)
    d = p1 - p0
    up = "X" if abs(d.normalized().y) > 0.99 else "Y"
    rot = d.to_track_quat("Z", up).to_matrix().to_4x4()
    bmesh.ops.create_cone(b.batch(key), cap_ends=True, segments=segments, radius1=r, radius2=r, depth=d.length,
                          matrix=Matrix.Translation((p0 + p1) / 2) @ rot)


def _ring_rail(b, key, center, radius, z, r=0.18, segments=24):
    """A round handrail: short rods around a circle."""
    pts = [Vector((center[0] + math.cos(k / segments * math.tau) * radius,
                   center[1] + math.sin(k / segments * math.tau) * radius, z)) for k in range(segments)]
    for k in range(segments):
        _rod(b, key, pts[k], pts[(k + 1) % segments], r, segments=6)


def _profile_roof(b, key, length, wall, overhang=1.5, thick=0.7, end_overhang=1.2):
    """A roof over walls whose top edge, across the building, is `wall` [(y, z), ...] from one
    eave to the other (gable, gambrel...). The ridge runs along X; eaves overhang the walls."""
    pts = [Vector(p) for p in wall]
    first = pts[0] + (pts[0] - pts[1]).normalized() * overhang
    last = pts[-1] + (pts[-1] - pts[-2]).normalized() * overhang
    under = [first] + pts + [last]
    outline = under + [p + Vector((0, thick)) for p in reversed(under)]
    bm = b.batch(key)
    x0, x1 = -length / 2 - end_overhang, length / 2 + end_overhang
    a = [bm.verts.new((x0, p.x, p.y)) for p in outline]
    c = [bm.verts.new((x1, p.x, p.y)) for p in outline]
    new = [bm.faces.new(a), bm.faces.new(list(reversed(c)))]
    for i in range(len(outline)):
        j = (i + 1) % len(outline)
        new.append(bm.faces.new((a[i], a[j], c[j], c[i])))
    bmesh.ops.recalc_face_normals(bm, faces=new)
    return under


def _gable_infill(b, key, w, wall):
    """Wall infill under a `_profile_roof`, at both ends (x = -w/2 and +w/2)."""
    bm = b.batch(key)
    for x in (-w / 2, w / 2):
        vs = [bm.verts.new((x, y, z)) for y, z in wall]
        f = bm.faces.new(vs)
        if (f.normal.x > 0) != (x > 0):
            f.normal_flip()


def _shingles(b, key, under, length, step=1.3, end_overhang=1.2):
    """Shingle courses: thin strips across each roof slope, following the roof's top."""
    for p, q in zip(under, under[1:]):
        seg = q - p
        n = max(1, int(seg.length // step))
        for k in range(1, n):
            t = k / n
            y, z = p.x + seg.x * t, p.y + seg.y * t
            _beam(b, key, (-length / 2 - end_overhang, y, z + 0.78), (length / 2 + end_overhang, y, z + 0.78), 0.25, 0.14)


def _brace(b, key, face, u, z, length, angle, thick=0.6, out=0.0):
    """A board on a wall, turned `angle` radians in the wall's plane (barn door X braces)."""
    _, c, t, n, _ = face
    center = c + t * u + n * (out + thick / 2) + Vector((0, 0, z))
    turn = Matrix.Rotation(math.atan2(n.x, -n.y), 4, "Z")
    m = Matrix.Translation(center) @ turn @ Matrix.Rotation(angle, 4, "Y") @ Matrix.Diagonal((length, thick, thick, 1))
    bmesh.ops.create_cube(b.batch(key), size=1.0, matrix=m)


def cabin(name):
    """Pine Ridge cabin (18 x 14, about 16 tall): round log walls with crossed corners, green
    shutters, a railed porch, shingled roof and a stone chimney."""
    w, d, eave, rise = 18, 14, 9, 5
    b = Building(name, PAL["Wood"], seed=21)
    b.batch("Logs", color=building.TRUNK, surface="Wood")
    b.batch("Roof", color=rgb(70, 92, 70))
    b.batch("Shingles", color=rgb(58, 78, 60), surface="Roof")
    b.batch("Shutters", color=rgb(78, 140, 92), surface="Accent", bevel=0.06)
    b.batch("Stone", color=building.ROCK, surface="Concrete", bevel=0.15)
    b.batch("Sash", color=rgb(236, 226, 200))
    b.box("Body", (w, d, eave), (0, 0, eave / 2))
    wall = [(-d / 2, eave), (0, eave + rise), (d / 2, eave)]
    _gable_infill(b, "Body", w, wall)
    b.box("Stone", (w + 1.2, d + 1.2, 1.2), (0, 0, 0.6))
    # log courses on every wall, their ends crossing past the corners
    z = 1.9
    while z < eave:
        _rod(b, "Logs", (-w / 2 - 1.0, -d / 2 - 0.35, z), (w / 2 + 1.0, -d / 2 - 0.35, z), 0.55, 8)
        _rod(b, "Logs", (-w / 2 - 1.0, d / 2 + 0.35, z), (w / 2 + 1.0, d / 2 + 0.35, z), 0.55, 8)
        _rod(b, "Logs", (-w / 2 - 0.35, -d / 2 - 1.0, z + 0.55), (-w / 2 - 0.35, d / 2 + 1.0, z + 0.55), 0.55, 8)
        _rod(b, "Logs", (w / 2 + 0.35, -d / 2 - 1.0, z + 0.55), (w / 2 + 0.35, d / 2 + 1.0, z + 0.55), 0.55, 8)
        z += 1.1
    front = faces(w, d)[0]
    b.face_box("Sash", front, 0, 3.7, 4.4, 0.95, 7.6, 0)
    b.face_box("Shutters", front, 0, 3.5, 3.4, 1.05, 7.0, 0)
    b.face_box("Frame", front, 1.2, 3.6, 0.3, 1.25, 0.3, 0)  # door knob
    for u in (-5.5, 5.5):
        b.window(front, u, 3.4, 3.2, 3.2, frame=0.28, depth=1.1, mullions=1, transom=True, sill=False, header=False)
        for side in (-1, 1):
            b.face_box("Shutters", front, u + side * 2.45, 5.0, 1.5, 1.0, 3.6, 0)
    for face in faces(w, d)[2:]:
        b.window(face, 0, 3.4, 3.0, 3.0, frame=0.28, depth=1.1, mullions=1, transom=True, sill=False, header=False)
    # porch: plank deck, steps, posts, railing and a lean-to roof
    b.box("Logs", (w + 2, 5, 0.8), (0, -d / 2 - 2.5, 0.4))
    for k in range(2):
        b.box("Logs", (4.5, 1.1, 0.4), (0, -d / 2 - 5.55 - k * 1.1, 0.6 - k * 0.4 - 0.2))
    for x in (-w / 2, -2.6, 2.6, w / 2):
        _rod(b, "Logs", (x, -d / 2 - 4.6, 0.8), (x, -d / 2 - 4.6, 7.4), 0.4, 8)
    for x0, x1 in ((-w / 2, -2.6), (2.6, w / 2)):
        _rod(b, "Logs", (x0, -d / 2 - 4.6, 3.2), (x1, -d / 2 - 4.6, 3.2), 0.22, 6)
        k = int(abs(x1 - x0) // 0.9)
        for i in range(1, k):
            x = x0 + (x1 - x0) * i / k
            _beam(b, "Logs", (x, -d / 2 - 4.6, 0.8), (x, -d / 2 - 4.6, 3.2), 0.18)
    b.box("Roof", (w + 3, 6.4, 0.5), (0, -d / 2 - 2.8, 7.9), rot_x=math.radians(-12))
    under = _profile_roof(b, "Roof", w, wall, overhang=1.4, thick=0.6, end_overhang=1.0)
    _shingles(b, "Shingles", under, w, step=1.0, end_overhang=1.0)
    _beam(b, "Shingles", (-w / 2 - 1.0, 0, eave + rise + 0.75), (w / 2 + 1.0, 0, eave + rise + 0.75), 0.7, 0.4)
    # stone chimney up the right gable end, wider at the base, with a cap
    cx = w / 2 + 1.3
    b.box("Stone", (3.4, 3.4, 5), (cx, 2.5, 2.5))
    b.box("Stone", (2.6, 2.6, eave + rise + 3), (cx, 2.5, (eave + rise + 3) / 2))
    b.box("Stone", (3.2, 3.2, 0.6), (cx, 2.5, eave + rise + 3.2))
    b.box("Frame", (1.6, 1.6, 0.5), (cx, 2.5, eave + rise + 3.4))
    return b


def barn(name):
    """Farmstead barn (36 wide, 50 deep, about 30 tall): red board walls on a stone footing, a
    gambrel roof with a louvered cupola and weathervane, white-trimmed X-braced doors and a
    hayloft with a hoist beam in the gable that faces the street."""
    # built with the ridge along X (the gables face +-X), doors on the -X gable, then turned a
    # quarter so that gable is the -Y street face
    w, d, eave, rise = 50, 36, 15, 13
    b = Building(name, rgb(178, 62, 50), seed=22)
    b.batch("Trim", color=rgb(244, 240, 230))
    b.batch("Roof", color=rgb(84, 84, 92))
    b.batch("Seams", color=rgb(70, 70, 78), surface="Roof")
    b.batch("Interior", color=building.INTERIOR, surface="Roof")
    b.batch("Stone", color=building.ROCK, surface="Concrete", bevel=0.15)
    b.batch("BodyBoards", color=rgb(178, 62, 50), surface="Wall")
    b.box("Body", (w, d, eave), (0, 0, eave / 2))
    wall = [(-d / 2, eave), (-d * 0.3, eave + rise * 0.7), (0, eave + rise), (d * 0.3, eave + rise * 0.7), (d / 2, eave)]
    _gable_infill(b, "Body", w, wall)
    b.box("Stone", (w + 0.8, d + 0.8, 1.6), (0, 0, 0.8))
    # board-and-batten: battens every 2 studs on the long walls (tinted with the walls)
    for face in faces(w, d)[:2]:
        for k in range(int(face[4] // 2)):
            u = -face[4] / 2 + 1 + k * 2
            b.face_box("BodyBoards", face, u, (1.6 + eave) / 2, 0.35, 0.2, eave - 1.6, 0)
    for y in (-d / 2, d / 2):
        for x in (-w / 2, w / 2):
            b.box("Trim", (1.0, 1.0, eave - 1.6), (x, y, (1.6 + eave) / 2))
    b.band("Trim", w, d, eave - 0.7, eave, 0.3)
    gable = faces(w, d)[3]  # the -X wall
    for u in (-6, 6):
        b.face_box("Body", gable, u, 7.4, 11.6, 0.4, 13.2, 0.1)
        for z in (1.8, 7.4, 13.0):
            b.face_box("Trim", gable, u, z, 12, 0.3, 0.8, 0.5)
        for side in (-1, 1):
            b.face_box("Trim", gable, u + side * 5.6, 7.4, 0.8, 0.3, 11.8, 0.5)
            _brace(b, "Trim", gable, u, 7.4, 12.6, side * math.atan2(11.0, 10.8), out=0.5)
    # hayloft door, its trim and the hoist beam above it
    b.face_quad("Interior", gable, -3.5, 3.5, eave + 1.0, eave + 7.5, out=0.03)
    for z in (eave + 0.8, eave + 7.7):
        b.face_box("Trim", gable, 0, z, 8.4, 0.4, 0.6, 0)
    for side in (-1, 1):
        b.face_box("Trim", gable, side * 3.9, eave + 4.25, 0.6, 0.4, 7.5, 0)
    b.face_box("Trim", gable, 0, eave + 9.2, 0.9, 4.5, 0.9, 0)
    b.face_box("Frame", gable, 0, eave + 7.9, 0.2, 0.2, 2.4, 4.0)
    for face in faces(w, d)[:2]:
        for u in (-15, -5, 5, 15):
            b.window(face, u, 8.2, 3.6, 3.6, frame=0.35, depth=0.5, mullions=1, transom=True, key="Trim")
    under = _profile_roof(b, "Roof", w, wall, overhang=1.8, thick=0.8, end_overhang=1.0)
    for k in range(int((w + 2) // 2.5) + 1):
        x = -w / 2 - 1.0 + k * 2.5
        for p, q in zip(under, under[1:]):
            _beam(b, "Seams", (x, p.x, p.y + 0.85), (x, q.x, q.y + 0.85), 0.2, 0.14)
    # cupola on the ridge: louvered box, little roof, weathervane
    top = eave + rise + 0.6
    b.box("Trim", (5, 5, 4.5), (0, 0, top + 2.0))
    for k in range(4):
        b.box("Interior", (5.2, 3.6, 0.35), (0, 0, top + 0.9 + k * 0.85))
        b.box("Interior", (3.6, 5.2, 0.35), (0, 0, top + 0.9 + k * 0.85))
    _cone(b, "Roof", (0, 0, top + 4.2), 3.2, 4.4, 0.2, segments=4)
    _rod(b, "Frame", (0, 0, top + 7.3), (0, 0, top + 10.5), 0.12, 6)
    _beam(b, "Frame", (-1.6, 0, top + 9.6), (1.6, 0, top + 9.6), 0.15)
    bm = b.batch("Frame")
    bmesh.ops.create_cone(bm, cap_ends=True, segments=3, radius1=0.6, radius2=0.0, depth=0.8,
                          matrix=Matrix.Translation((2.0, 0, top + 9.6)) @ Matrix.Rotation(-math.pi / 2, 4, "Y"))
    turn = Matrix.Rotation(math.pi / 2, 3, "Z")
    for batch in b.batches.values():
        bmesh.ops.rotate(batch["bm"], verts=batch["bm"].verts, cent=(0, 0, 0), matrix=turn)
    return b


def silo(name):
    """Grain silo (15 across, about 40 tall): corrugated steel on a concrete ring, a domed cap
    with a vent, and a caged ladder up the front."""
    b = Building(name, rgb(206, 208, 214), seed=23)
    b.batch("Roof", color=rgb(178, 62, 50), bevel=0.1)
    b.batch("Plinth", color=rgb(170, 166, 158))
    b.batch("BodyRibs", color=rgb(206, 208, 214), surface="Metal")
    _cone(b, "Plinth", (0, 0, 0), 1.6, 7.9, 7.9, segments=28)
    _cone(b, "Body", (0, 0, 1.6), 28.4, 7, 7, segments=28)
    for k in range(28):
        a = k / 28 * math.tau
        b.box("BodyRibs", (0.3, 0.3, 28.4), (math.cos(a) * 7.05, math.sin(a) * 7.05, 15.8))
    for z in range(5, 30, 6):
        _cone(b, "Trim", (0, 0, z), 0.5, 7.3, 7.3, segments=28)
    _cone(b, "Trim", (0, 0, 29.6), 0.6, 7.5, 7.5, segments=28)
    _dome(b, "Roof", (0, 0, 30), 7.4)
    _cone(b, "Roof", (0, 0, 34.5), 2.4, 1.6, 1.6, segments=10)
    _cone(b, "Roof", (0, 0, 36.9), 1.4, 2.4, 0.3, segments=10)
    # caged ladder up the front
    for x in (-0.8, 0.8):
        _rod(b, "Frame", (x, -7.6, 2), (x, -7.6, 31), 0.12, 6)
    for k in range(29):
        _rod(b, "Frame", (-0.8, -7.6, 2.5 + k), (0.8, -7.6, 2.5 + k), 0.08, 5)
    for z in range(10, 31, 3):
        for a0 in range(0, 6):
            a1, a2 = math.pi * a0 / 6, math.pi * (a0 + 1) / 6
            p0 = (math.cos(a1) * 1.4, -7.6 - math.sin(a1) * 1.4, z)
            p1 = (math.cos(a2) * 1.4, -7.6 - math.sin(a2) * 1.4, z)
            _rod(b, "Frame", p0, p1, 0.08, 5)
    for a in (0.15, 0.5, 0.85):
        x, y = math.cos(math.pi * a) * 1.4, -7.6 - math.sin(math.pi * a) * 1.4
        _rod(b, "Frame", (x, y, 10), (x, y, 31), 0.07, 5)
    # chute from the top down to a hopper
    _rod(b, "Frame", (5.2, -4.8, 29), (11, -9, 6), 0.45, 8)
    b.box("Frame", (2.4, 2.4, 2.0), (11, -9, 5.0))
    for dx in (-0.9, 0.9):
        for dy in (-0.9, 0.9):
            _rod(b, "Frame", (11 + dx, -9 + dy, 0), (11 + dx, -9 + dy, 4.2), 0.12, 5)
    return b


def lighthouse(name):
    """Harbor lighthouse (about 58 tall): smooth tapered tower with red bands and slit windows,
    a railed gallery, a glazed lantern with mullions, a domed roof and a framed door."""
    b = Building(name, rgb(244, 242, 236), seed=24)
    b.batch("Bands", color=rgb(206, 64, 58), surface="Accent")
    b.batch("Roof", color=rgb(206, 64, 58), bevel=0.1)
    b.batch("Lamp", color=rgb(255, 236, 190), surface="Headlight")
    b.batch("Plinth", color=rgb(150, 146, 140))
    h, levels, seg = 42, 6, 28
    _cone(b, "Plinth", (0, 0, 0), 1.4, 8.0, 7.8, segments=seg)
    for i in range(levels):
        z0, z1 = h * i / levels, h * (i + 1) / levels
        r0, r1 = 7 - 2.4 * i / levels, 7 - 2.4 * (i + 1) / levels
        _cone(b, "Bands" if i % 2 == 1 else "Body", (0, 0, max(z0, 1.4)), z1 - max(z0, 1.4), r0, r1, segments=seg)
    # slit windows up the street side, framed
    for z in (12, 22, 32):
        r = 7 - 2.4 * z / h
        for a in (-math.pi / 2, math.pi / 2):
            x, y = math.cos(a) * (r + 0.05), math.sin(a) * (r + 0.05)
            sx, sy = (1.4, 0.2) if abs(math.cos(a)) < 0.5 else (0.2, 1.4)
            b.box("Windows", (sx, sy, 3.2), (x, y, z + 1.6))
            b.box("Frame", (sx + 0.6 if sx > 1 else 0.4, sy + 0.6 if sy > 1 else 0.4, 0.4), (x, y, z - 0.1))
    # gallery: corbelled deck, posts and a double rail
    _cone(b, "Frame", (0, 0, h - 1.2), 1.2, 4.6, 6.6, segments=seg)
    _cone(b, "Frame", (0, 0, h), 0.6, 6.8, 6.8, segments=seg)
    for k in range(20):
        a = k / 20 * math.tau
        _rod(b, "Frame", (math.cos(a) * 6.4, math.sin(a) * 6.4, h + 0.6), (math.cos(a) * 6.4, math.sin(a) * 6.4, h + 3.4), 0.12, 5)
    _ring_rail(b, "Frame", (0, 0), 6.4, h + 3.4, r=0.2, segments=28)
    _ring_rail(b, "Frame", (0, 0), 6.4, h + 2.0, r=0.1, segments=28)
    # lantern: a low wall, glazing with mullions, the lamp, a domed roof, vent ball and rod
    _cone(b, "Body", (0, 0, h + 0.6), 1.6, 3.9, 3.9, segments=16)
    _cone(b, "Windows", (0, 0, h + 2.2), 4.6, 3.6, 3.6, segments=16)
    for k in range(8):
        a = k / 8 * math.tau
        _rod(b, "Frame", (math.cos(a) * 3.65, math.sin(a) * 3.65, h + 2.2), (math.cos(a) * 3.65, math.sin(a) * 3.65, h + 6.8), 0.14, 5)
    _cone(b, "Lamp", (0, 0, h + 2.8), 3.0, 1.6, 1.6, segments=10)
    _cone(b, "Roof", (0, 0, h + 6.8), 0.6, 4.4, 4.4, segments=20)
    _dome(b, "Roof", (0, 0, h + 7.4), 4.0)
    bm = b.batch("Roof")
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.8, matrix=Matrix.Translation((0, 0, h + 11.9)))
    _rod(b, "Frame", (0, 0, h + 12.5), (0, 0, h + 15.5), 0.1, 5)
    # door at the foot, with a small pediment
    door = ("front", Vector((0, -6.95, 0)), Vector((1, 0, 0)), Vector((0, -1, 0)), 4)
    b.face_box("Frame", door, 0, 3.8, 3.6, 0.5, 6.4, 0)
    b.face_box("Trim", door, 0, 3.9, 4.6, 0.4, 7.0, -0.2)
    b.face_box("Bands", door, 0, 7.8, 5.4, 1.4, 0.7, 0)
    for k in range(2):
        b.face_box("Trim", door, 0, 0.7 - k * 0.4, 5 + k * 1.2, 1.2 + k * 1.0, 0.4, 0)
    return b


def water_tower(name):
    """Rail yard water tower (about 94 tall): four battered legs with X braces, a catwalk round
    the tank, a riveted tank, a pointed roof with a finial and a ladder up one leg."""
    b = Building(name, rgb(156, 96, 64), seed=25)
    b.batch("Legs", color=PAL["Roof"], surface="Metal")
    b.batch("Roof", color=rgb(120, 74, 52), bevel=0.1)
    b.batch("Rail", color=rgb(70, 72, 80), surface="Frame")
    foot, head = 11.0, 8.5
    legs = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    at = lambda sx, sy, z: Vector((sx * (foot + (head - foot) * z / 60), sy * (foot + (head - foot) * z / 60), z))  # noqa: E731
    for sx, sy in legs:
        _rod(b, "Legs", at(sx, sy, 0), at(sx, sy, 60), 1.0, 8)
        b.box("Plinth", (3.4, 3.4, 1.2), (sx * foot, sy * foot, 0.6))
    for z0, z1 in ((4, 22), (22, 42), (42, 59)):
        for i in range(4):
            (ax, ay), (bx, by) = legs[i], legs[(i + 1) % 4]
            _beam(b, "Legs", at(ax, ay, z0), at(bx, by, z1), 0.4)
            _beam(b, "Legs", at(bx, by, z0), at(ax, ay, z1), 0.4)
            _beam(b, "Legs", at(ax, ay, z1), at(bx, by, z1), 0.55)
    _rod(b, "Legs", (0, 0, 0), (0, 0, 60), 1.3, 10)  # riser pipe
    # catwalk round the tank with a railing
    _cone(b, "Rail", (0, 0, 59.4), 0.5, 16.6, 16.6, segments=24)
    for k in range(24):
        a = k / 24 * math.tau
        _rod(b, "Rail", (math.cos(a) * 16.2, math.sin(a) * 16.2, 59.9), (math.cos(a) * 16.2, math.sin(a) * 16.2, 63.2), 0.12, 5)
    _ring_rail(b, "Rail", (0, 0), 16.2, 63.2, r=0.16, segments=32)
    # tank, hoops and rivet bands, roof and finial
    _cone(b, "Body", (0, 0, 60), 22, 14, 14, segments=28)
    for z in (61, 66.5, 72, 77.5, 81.5):
        _cone(b, "Trim", (0, 0, z), 0.5, 14.25, 14.25, segments=28)
    _cone(b, "Roof", (0, 0, 82), 0.6, 15.0, 15.0, segments=28)
    _cone(b, "Roof", (0, 0, 82.6), 9, 15, 0.8, segments=28)
    bm = b.batch("Roof")
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.2, matrix=Matrix.Translation((0, 0, 92.3)))
    # ladder up the front-left leg to the catwalk
    lx, ly = -foot + 0.4, -foot - 1.0
    for dx in (-0.8, 0.8):
        _beam(b, "Rail", (lx + dx, ly, 0), (-head + 0.4 + dx, -head - 1.0, 59.4), 0.2)
    for k in range(0, 58, 2):
        t = k / 59.4
        x = lx + (-head + 0.4 - lx) * t
        y = ly + (-head - 1.0 - ly) * t
        _beam(b, "Rail", (x - 0.8, y, k + 1), (x + 0.8, y, k + 1), 0.15)
    return b


def hangar(name):
    """Old Airstrip hangar (120 x 110, about 42 tall): a ribbed quonset arch on a concrete
    footing, big sliding doors with a window band, framed side windows and a number board.

    The arch's end walls are solid slabs (not single faces), so they show from outside and
    inside alike and the back of the hangar is closed. Ribs are plain beams every 11 studs,
    which keeps the mesh light."""
    w, d, wall = 120, 110, 8
    b = Building(name, rgb(150, 160, 170), seed=26)
    b.batch("Roof", color=rgb(170, 176, 184), surface="Metal")
    b.batch("Seams", color=rgb(140, 146, 156), surface="Metal")
    b.batch("Door", color=rgb(96, 104, 116), surface="Metal", bevel=0.1)
    b.batch("Accent", color=building.CONTAINERS[0], surface="Accent")
    b.batch("Plinth", color=rgb(160, 156, 150))
    # the arch's end walls: same paint as the footing, no bevel (they're thin slabs)
    b.batch("BodyEnds", color=rgb(150, 160, 170), surface="Wall")
    b.box("Body", (w, d, wall), (0, 0, wall / 2))
    b.plinth(w, d, height=1.6, out=0.6)
    rise, segments, thick = 32, 24, 1.2

    def arch(radius_x, radius_z, n):
        return [(math.cos(math.pi * i / n) * radius_x, wall + math.sin(math.pi * i / n) * radius_z) for i in range(n + 1)]

    outer = arch(w / 2 + thick, rise + thick, segments)
    inner = arch(w / 2, rise, segments)

    def extrude(key, profile, y0, y1):
        """A closed (x, z) profile extruded along Y from y0 to y1, capped both ends."""
        bm = b.batch(key)
        a = [bm.verts.new((x, y0, z)) for x, z in profile]
        c = [bm.verts.new((x, y1, z)) for x, z in profile]
        new = [bm.faces.new(a), bm.faces.new(list(reversed(c)))]
        for i in range(len(profile)):
            j = (i + 1) % len(profile)
            new.append(bm.faces.new((a[i], a[j], c[j], c[i])))
        bmesh.ops.recalc_face_normals(bm, faces=new)

    # arched roof shell: the half-ring between the two arches, a little past each end wall
    extrude("Roof", outer + list(reversed(inner)), -d / 2 - 1, d / 2 + 1)
    # end walls filling the arch above the footing, 0.8 thick, flush with the footing's faces
    extrude("BodyEnds", inner, -d / 2, -d / 2 + 0.8)
    extrude("BodyEnds", inner, d / 2 - 0.8, d / 2)
    # ribs over the roof every 11 studs, and a heavier red rib round each end
    rib = arch(w / 2 + thick + 0.15, rise + thick + 0.15, 16)
    for k in range(1, 10):
        y = -d / 2 + k * d / 10
        for i in range(16):
            (x0, z0), (x1, z1) = rib[i], rib[i + 1]
            _beam(b, "Seams", (x0, y, z0), (x1, y, z1), 0.5, 0.35)
    for y in (-d / 2 - 1.2, d / 2 + 1.2):
        for i in range(segments):
            (x0, z0), (x1, z1) = outer[i], outer[i + 1]
            _beam(b, "Accent", (x0, y, z0), (x1, y, z1), 1.0, 1.4)
    front_face = faces(w, d)[0]
    back_face = faces(w, d)[1]
    # sliding door panels with a window band, on a track, and a header beam
    for k, u in enumerate(range(-33, 34, 11)):
        b.face_box("Door", front_face, u, 13.5, 10.6, 0.6 + (k % 2) * 0.4, 27, 0)
        b.window(front_face, u, 21.5, 8.6, 3.2, frame=0.3, depth=0.4 + (k % 2) * 0.4 + 0.6, mullions=2, transom=False,
                 sill=False, header=False, key="Frame")
    b.face_box("Frame", front_face, 0, 27.6, 80, 1.6, 1.2, 0)
    b.face_box("Frame", front_face, 0, 0.2, 80, 1.6, 0.4, 0)
    # the hangar number board over the doors
    b.face_box("Accent", front_face, 0, 32, 24, 0.6, 5, 0)
    b.face_box("Trim", front_face, 0, 32, 20, 0.7, 3.4, 0)
    # personnel doors: one by the big doors, one at the back
    for face, u in ((front_face, 47), (back_face, 30)):
        b.face_box("Frame", face, u, 4.2, 4.6, 0.5, 8.4, 0)
        b.face_box("Door", face, u, 4.0, 3.6, 0.7, 7.8, 0)
        b.face_box("Accent", face, u, 9.2, 6, 2.4, 0.4, 0)
    # louvred vents high on the back wall
    for u in (-20, 20):
        b.face_box("Frame", back_face, u, 30, 9, 0.5, 6, 0)
        for k in range(4):
            b.face_box("Seams", back_face, u, 27.9 + k * 1.4, 8, 0.9, 0.35, 0.2)
    # a row of windows along the back wall's footing
    for u in (-40, -20, 0):
        b.window(back_face, u, 2.6, 6, 3.6, frame=0.3, depth=0.4, mullions=1, transom=False, sill=True, header=False)
    for face in faces(w, d)[2:]:
        for u in range(-45, 46, 15):
            b.window(face, u, 2.6, 6, 3.6, frame=0.3, depth=0.4, mullions=1, transom=False, sill=True, header=False)
    return b


# --- Pinehaven -------------------------------------------------------------------------------
# These stand over MapBuilder's gameplay Parts (the jail's yard, cell box and walls, the showroom
# floor and counters, the garage's collision box), which stay in place, invisible where they're
# only collision. So nothing here needs to collide: MapBuilder turns collision off on them.


def jail(name):
    """Pinehaven County Jail (82 x 148 yard): a concrete perimeter wall with pilasters, coping and
    a barbed-wire fence on top, a barred sally-port gate under a lettered sign, the cell block
    behind the front wall with barred windows and a navy band, a watchtower with a glazed cab and
    a searchlight in the back corner, floodlights and benches in the yard."""
    W, D, H = 82, 148, 16
    b = Building(name, rgb(172, 166, 156), seed=41)
    navy = PAL["PoliceNavy"]
    b.batch("Walls", color=rgb(172, 166, 156), surface="Concrete", bevel=0.2)
    b.batch("Coping", color=rgb(200, 196, 188), surface="Concrete")
    b.batch("Wire", color=rgb(70, 72, 80), surface="Metal")
    b.batch("Bars", color=rgb(60, 62, 70), surface="Metal")
    b.batch("Navy", color=navy, surface="Accent", bevel=0.12)
    b.batch("CellBlock", color=rgb(196, 188, 174), surface="Concrete", bevel=0.25)
    b.batch("Face", color=navy, surface="Accent")
    b.batch("Bench", color=rgb(150, 112, 78), surface="Wood")
    b.batch("Lines", color=rgb(236, 232, 220), surface="Paint")
    # perimeter wall with pilasters and coping, the wire fence on top
    t = 2.0
    for (cx, cy, sx, sy) in ((0, -D / 2, W + t, t), (0, D / 2, W + t, t), (-W / 2, 0, t, D + t), (W / 2, 0, t, D + t)):
        if cy == -D / 2:
            # the front wall leaves a 14-wide gate opening
            for side in (-1, 1):
                seg = (W + t) / 2 - 7
                b.box("Walls", (seg, sy, H), (side * (7 + seg / 2), cy, H / 2))
        else:
            b.box("Walls", (sx, sy, H), (cx, cy, H / 2))
        b.box("Coping", (sx + 0.6, sy + 0.6, 0.5), (cx, cy, H + 0.25))
    for x in [-W / 2 + 6 + k * 10 for k in range(8)]:
        for y in (-D / 2, D / 2):
            if abs(x) > 8:
                b.box("Walls", (1.4, t + 0.8, H - 0.4), (x, y, (H - 0.4) / 2))
    for y in [-D / 2 + 8 + k * 11 for k in range(13)]:
        for x in (-W / 2, W / 2):
            b.box("Walls", (t + 0.8, 1.4, H - 0.4), (x, y, (H - 0.4) / 2))
    # barbed-wire fence: angled arms every 4 studs carrying three wires, all round
    corners = [(-W / 2, -D / 2), (W / 2, -D / 2), (W / 2, D / 2), (-W / 2, D / 2)]
    for i in range(4):
        (ax, ay), (bx, by) = corners[i], corners[(i + 1) % 4]
        length = math.hypot(bx - ax, by - ay)
        n = int(length // 4)
        inward = Vector((-(by - ay), bx - ax, 0)).normalized()
        for k in range(n + 1):
            p = Vector((ax + (bx - ax) * k / n, ay + (by - ay) * k / n, H + 0.5))
            _beam(b, "Wire", p, p + Vector((0, 0, 2.4)) + inward * 1.2, 0.18)
        for z, off in ((H + 1.4, 0.55), (H + 2.1, 0.9), (H + 2.8, 1.25)):
            pa = Vector((ax, ay, z)) + inward * off
            pb = Vector((bx, by, z)) + inward * off
            _rod(b, "Wire", pa, pb, 0.08, 5)
    # sally-port gate: a navy frame, a barred gate and the lettered sign over it
    b.box("Navy", (16, t + 1.0, 1.6), (0, -D / 2, H - 0.8))
    for side in (-1, 1):
        b.box("Navy", (1.6, t + 1.0, H), (side * 7.8, -D / 2, H / 2))
    b.box("Bars", (14, 0.3, 0.4), (0, -D / 2, 12.6))
    b.box("Bars", (14, 0.3, 0.4), (0, -D / 2, 0.4))
    for k in range(15):
        b.box("Bars", (0.22, 0.22, 12.4), (-7 + 0.5 + k * 0.93, -D / 2, 6.5))
    b.box("Navy", (26, 0.8, 4.6), (0, -D / 2 - 1.2, H + 3.2))
    b.box("Face", (24, 0.1, 3.4), (0, -D / 2 - 1.65, H + 3.2))
    for side in (-1, 1):
        b.box("Navy", (0.6, 0.6, 3.0), (side * 10, -D / 2 - 1.0, H + 0.9))
    # the cell block behind the front wall
    cw, cd, ch, cy = W - 20, 26, 14, -D / 2 + 22
    cb = ("cell", Vector((0, cy + cd / 2, 0)), Vector((-1, 0, 0)), Vector((0, 1, 0)), cw)  # its yard face
    b.box("CellBlock", (cw, cd, ch), (0, cy, ch / 2))
    b.plinth(cw, cd, height=1.2, offset=(0, cy))
    b.box("Navy", (cw + 0.6, cd + 0.6, 1.4), (0, cy, ch - 3.2))
    b.box("Coping", (cw + 1.0, cd + 1.0, 0.6), (0, cy, ch + 0.3))
    for u in [-24 + k * 8 for k in range(7)]:
        for z in (3.5, 7.8):
            b.face_quad("Windows", cb, u - 1.6, u + 1.6, z, z + 2.4, out=0.05)
            for kk in range(4):
                b.face_box("Bars", cb, u - 1.2 + kk * 0.8, z + 1.2, 0.16, 0.3, 2.4, 0)
            b.face_box("Coping", cb, u, z - 0.25, 4.0, 0.5, 0.4, 0)
    b.face_box("Navy", cb, 0, 4.2, 5.4, 0.4, 8.4, 0)
    b.face_box("Bars", cb, 0, 4.0, 4.4, 0.6, 7.8, 0)
    b.roof_units(cw - 10, cd - 8, ch, count=3, offset=(0, cy))
    # watchtower in the back corner (Roblox +x, so Blender -x), its cab and searchlight
    tx, ty = -W / 2 + 4, D / 2 - 4
    b.box("Walls", (8, 8, 26), (tx, ty, 13))
    b.box("Navy", (11.6, 11.6, 0.8), (tx, ty, 26.2))
    b.box("CellBlock", (11, 11, 1.4), (tx, ty, 27.3))
    for face in faces(11, 11):
        c = face[1] + Vector((tx, ty, 0))
        f = (face[0], c, face[2], face[3], face[4])
        b.face_quad("Windows", f, -4.6, 4.6, 28.2, 31.6, out=0.05)
        for u in (-4.9, 0, 4.9):
            b.face_box("Navy", f, u, 29.9, 0.5, 0.4, 3.6, 0)
    b.box("CellBlock", (11, 11, 0.6), (tx, ty, 32.0))
    b.box("Navy", (13, 13, 0.8), (tx, ty, 32.7))
    b.box("Wire", (1.6, 1.6, 1.2), (tx + 3, ty - 3, 33.7))
    b.box("Lamp", (1.2, 0.2, 1.0), (tx + 3, ty - 3.85, 33.7))
    for k in range(25):
        _beam(b, "Wire", (tx + 4.2, ty - 4.3, 1 + k), (tx + 5.8, ty - 4.3, 1 + k), 0.12)
    for xx in (tx + 4.2, tx + 5.8):
        _rod(b, "Wire", (xx, ty - 4.3, 0), (xx, ty - 4.3, 26), 0.1, 5)
    # floodlights on poles, benches and a painted court in the yard (clear of the drain corner)
    for x, y in ((-W / 2 + 3, -D / 2 + 42), (W / 2 - 3, -D / 2 + 42), (W / 2 - 3, D / 2 - 3)):
        _rod(b, "Wire", (x, y, 0), (x, y, 20), 0.35, 8)
        b.box("Wire", (3.0, 1.2, 1.0), (x, y, 20.4))
        b.box("Lamp", (2.6, 1.0, 0.12), (x, y, 19.86))
    for y in (-10, 6):
        b.box("Bench", (8, 1.4, 0.4), (W / 2 - 8, y, 1.6))
        for x in (W / 2 - 11, W / 2 - 5):
            b.box("Coping", (0.6, 1.2, 1.4), (x, y, 0.7))
    court = [(-14, -2, 28, 0.4), (-14, 26, 28, 0.4), (-14, -2, 0.4, 28), (14, -2, 0.4, 28.4), (-14, 12, 28, 0.4)]
    for x, y, sx, sy in court:
        b.box("Lines", (sx, sy, 0.06), (x + sx / 2, y + sy / 2, 0.24))
    _rod(b, "Wire", (0, 28, 0), (0, 28, 10), 0.25, 8)
    b.box("Coping", (3.6, 0.3, 2.6), (0, 27.6, 10.6))
    return b


def showroom(name):
    """Pinehaven Motors showroom (74 x 32, 15 tall): a glass box in a dark steel frame on a
    polished floor, a red fascia lettered PINEHAVEN MOTORS, a canopy over the entrance, two
    turntables for the display cars, a sales desk and plants. MapBuilder makes the glass
    see-through and parks real car models on the turntables."""
    w, d, h = 74, 32, 15
    red = rgb(176, 40, 46)
    b = Building(name, rgb(244, 244, 246), seed=42)
    b.batch("Windows", color=rgb(120, 156, 184), surface="Glass")
    b.batch("Steel", color=rgb(44, 48, 58), surface="Metal", bevel=0.08)
    b.batch("Fascia", color=red, surface="Accent", bevel=0.2)
    b.batch("Face", color=red, surface="Accent")
    b.batch("Floor", color=rgb(222, 226, 232), surface="Concrete")
    b.batch("Grout", color=rgb(196, 200, 208), surface="Concrete")
    b.batch("Turntable", color=rgb(186, 190, 198), surface="Metal", bevel=0.06)
    b.batch("Desk", color=rgb(246, 246, 248), surface="Accent", bevel=0.1)
    b.batch("Leaves", color=rgb(84, 156, 84), surface="Accent")
    b.batch("Pots", color=rgb(70, 74, 86), surface="Accent", bevel=0.1)
    b.batch("Wall", color=rgb(244, 244, 246), surface="Wall", bevel=0.2)
    # floor slab with tile lines, a solid back wall with the door to the lot
    b.box("Floor", (w + 1, d + 1, 0.4), (0, 0, 0.2))
    for k in range(1, 9):
        b.box("Grout", (0.12, d, 0.04), (-w / 2 + k * w / 9, 0, 0.42))
    for k in range(1, 4):
        b.box("Grout", (w, 0.12, 0.04), (0, -d / 2 + k * d / 4, 0.42))
    b.box("Wall", (w, 1.2, h - 1.5), (0, d / 2 - 0.6, (h - 1.5) / 2 + 0.4))
    back = ("back", Vector((0, d / 2 - 1.2, 0)), Vector((-1, 0, 0)), Vector((0, -1, 0)), w)
    b.face_box("Steel", back, 18, 4.4, 6, 0.3, 8.4, 0)
    b.face_quad("Windows", back, 15.6, 20.4, 0.6, 8.2, out=0.32)
    # glass front and sides, steel posts, mullions and transoms
    for face in faces(w, d)[:1] + faces(w, d)[2:]:
        b.face_quad("Windows", face, -face[4] / 2 + 0.4, face[4] / 2 - 0.4, 0.4, h - 1.6, out=-0.2)
        n = max(2, int(face[4] // 9))
        for k in range(n + 1):
            u = -face[4] / 2 + k * face[4] / n
            b.face_box("Steel", face, u, (h - 1.2) / 2 + 0.2, 0.7, 0.7, h - 1.2, -0.7)
        b.face_box("Steel", face, 0, 0.7, face[4], 0.7, 0.6, -0.7)
        b.face_box("Steel", face, 0, 9.6, face[4], 0.5, 0.4, -0.6)
    # roof slab, red fascia wrapping it, the lettered face on the front
    b.box("Steel", (w + 2, d + 2, 1.0), (0, 0, h - 1.0))
    b.box("Fascia", (w + 2.6, d + 2.6, 2.6), (0, 0, h + 0.6))
    b.box("Steel", (w + 2.9, d + 2.9, 0.3), (0, 0, h + 2.05))
    b.box("Face", (40, 0.1, 2.0), (0, -d / 2 - 1.36, h + 0.6))
    # entrance canopy on two slim columns, with lights underneath
    b.box("Fascia", (20, 8, 0.9), (0, -d / 2 - 4, 10.6))
    b.box("Lamp", (18, 6.6, 0.1), (0, -d / 2 - 4, 10.1))
    for x in (-9, 9):
        _rod(b, "Steel", (x, -d / 2 - 7.4, 0), (x, -d / 2 - 7.4, 10.2), 0.3, 10)
    b.box("Steel", (4.4, 0.4, 8.0), (0, -d / 2 - 0.3, 4.4))
    # two turntables (cars stand on them: top at 0.75), the sales desk and plants
    for x in (-w / 4, w / 4):
        _cone(b, "Turntable", (x, 1.0, 0.4), 0.35, 8.6, 8.6, segments=32)
        _cone(b, "Lamp", (x, 1.0, 0.4), 0.3, 8.9, 8.9, segments=32)
    b.box("Desk", (8, 2.6, 3.0), (0, d / 2 - 5, 1.9))
    b.box("Steel", (8.4, 3.0, 0.3), (0, d / 2 - 5, 3.55))
    b.box("Steel", (1.4, 0.2, 1.0), (1.5, d / 2 - 5.2, 4.3))
    for x in (-w / 2 + 3, w / 2 - 3):
        for y in (-d / 2 + 3, d / 2 - 4):
            _cone(b, "Pots", (x, y, 0.4), 2.0, 1.1, 1.4, segments=12)
            bm = b.batch("Leaves")
            bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.6, matrix=Matrix.Translation((x, y, 3.6)))
    # a pylon sign at the front corner, red with a white band
    b.box("Fascia", (2.4, 2.4, 22), (w / 2 + 4, -d / 2 - 2, 11))
    b.box("Wall", (3.0, 3.0, 2.4), (w / 2 + 4, -d / 2 - 2, 18))
    return b


def auto_repair(name):
    """The back-lot garage (64 wide, 40 deep, 16 tall, its doors to the edge of town): rusty
    corrugated walls on a block base, a seamed gable roof, a big roll door and a side door, a
    lean-to over the apron with the AUTO REPAIR sign hung from it, a two-post lift, tire stacks,
    oil drums, a workbench and a toolbox, vents and a stove pipe. MapBuilder lifts a real car
    onto the lift."""
    w, d, h = 64, 40, 16
    b = Building(name, rgb(122, 108, 92), seed=43)
    b.batch("Walls", color=rgb(122, 108, 92), surface="Metal", bevel=0.15)
    b.batch("Ribs", color=rgb(108, 96, 82), surface="Metal")
    b.batch("Rust", color=rgb(132, 82, 54), surface="Metal")
    b.batch("Block", color=rgb(150, 146, 138), surface="Concrete", bevel=0.12)
    b.batch("Roofing", color=rgb(96, 104, 98), surface="Metal")
    b.batch("Seams", color=rgb(84, 92, 86), surface="Metal")
    b.batch("RollDoor", color=rgb(160, 160, 150), surface="Metal")
    b.batch("Steel", color=rgb(62, 64, 70), surface="Metal", bevel=0.06)
    b.batch("Face", color=rgb(46, 46, 50), surface="Accent")
    b.batch("Yellow", color=rgb(240, 196, 40), surface="Accent", bevel=0.1)
    b.batch("Tyres", color=rgb(30, 30, 32), surface="Roof")
    b.batch("Drums", color=rgb(176, 52, 44), surface="Metal", bevel=0.05)
    b.batch("DrumsBlue", color=rgb(44, 82, 150), surface="Metal", bevel=0.05)
    b.batch("Wood", color=rgb(120, 86, 56), surface="Wood", bevel=0.08)
    b.batch("Red", color=rgb(190, 40, 40), surface="Accent", bevel=0.08)
    b.box("Walls", (w, d, h), (0, 0, h / 2))
    b.box("Block", (w + 0.6, d + 0.6, 2.4), (0, 0, 1.2))
    front = faces(w, d)[0]
    # corrugated ribs and a few rust streaks, clear of the doors
    for face in faces(w, d):
        for k in range(int(face[4] // 2)):
            u = -face[4] / 2 + 1 + k * 2
            if face[0] == "front" and (abs(u) < 12.5 or abs(u + 20) < 3.5):
                continue
            b.face_box("Ribs", face, u, (2.4 + h) / 2, 0.45, 0.25, h - 2.4, 0)
        for u in (-face[4] * 0.3, face[4] * 0.12, face[4] * 0.38):
            if face[0] == "front" and abs(u) < 13:
                continue
            b.face_box("Rust", face, u, h - 4, 1.2, 0.3, 5 + abs(u) % 3, 0)
        for u in building.bays(face[4], 12.0, margin=6):
            if face[0] == "front":
                continue
            b.window(face, u, h - 5.2, 5, 2.4, frame=0.3, depth=0.35, mullions=2, transom=False, sill=False,
                     header=False, key="Steel")
    # roll door in a steel frame with its coil box, and the side door
    b.face_box("Steel", front, 0, 6.0, 23.4, 0.5, 12.0, 0)
    b.face_box("RollDoor", front, 0, 5.5, 22, 0.6, 11, 0)
    for k in range(13):
        b.face_box("RollDoor", front, 0, 0.6 + k * 0.85, 22, 0.75, 0.16, 0)
    b.face_box("Steel", front, 0, 12.4, 23.6, 1.4, 1.4, 0)
    b.face_box("Steel", front, -20, 4.3, 5.8, 0.45, 8.6, 0)
    b.face_box("Walls", front, -20, 4.0, 5, 0.6, 8, 0)
    # low gable roof with seams, vents and a stove pipe
    rise = 3.5
    wall = [(-d / 2, h), (0, h + rise), (d / 2, h)]
    _gable_infill(b, "Walls", w, wall)
    under = _profile_roof(b, "Roofing", w, wall, overhang=1.2, thick=0.4, end_overhang=0.8)
    for k in range(int((w + 1.6) // 2) + 1):
        x = -w / 2 - 0.8 + k * 2
        for p_, q_ in zip(under, under[1:]):
            _beam(b, "Seams", (x, p_.x, p_.y + 0.45), (x, q_.x, q_.y + 0.45), 0.16, 0.1)
    b.box("Steel", (6, 6, 3), (12, 6, h + 3.0))
    _rod(b, "Steel", (-14, -6, h + 1), (-14, -6, h + 9), 0.8, 10)
    b.cylinder("Steel", 1.3, 0.6, (-14, -6, h + 9), segments=10)
    # lean-to over the apron on two posts, the sign hung from its front edge
    lean_d = 13.4
    m = Matrix.Translation((0, -d / 2 - lean_d / 2, 13.6)) @ Matrix.Rotation(math.radians(-10), 4, "X") @ Matrix.Diagonal((w - 4, lean_d, 0.4, 1))
    bmesh.ops.create_cube(b.batch("Roofing"), size=1.0, matrix=m)
    for x in (-(w - 6) / 2, (w - 6) / 2):
        _rod(b, "Steel", (x, -d / 2 - 13, 0), (x, -d / 2 - 13, 12.6), 0.3, 8)
    b.box("Steel", (w - 4, 0.4, 0.4), (0, -d / 2 - 13, 12.6))
    for x in (-8, 8):
        _rod(b, "Steel", (x, -d / 2 - 13.6, 12.5), (x, -d / 2 - 13.6, 11.1 + 1.75), 0.08, 5)
    b.box("Steel", (22.6, 0.5, 4.0), (0, -d / 2 - 13.6, 11.1))
    b.box("Face", (21.6, 0.1, 3.2), (0, -d / 2 - 13.9, 11.1))
    # the yard: a two-post lift, tires, drums, workbench and toolbox (MapBuilder's layout)
    for x in (12.5, 27.5):
        b.box("Yellow", (1.2, 1.2, 11), (x, -d / 2 - 15, 5.5))
        b.box("Steel", (2.0, 2.0, 0.5), (x, -d / 2 - 15, 0.25))
    b.box("Steel", (15, 8, 0.5), (20, -d / 2 - 15, 5.25))
    for (x, y, n) in ((-26, -d / 2 - 4, 4), (-27, -d / 2 - 8.5, 4), (-30.5, -d / 2 - 4, 2)):
        for k in range(n):
            _cone(b, "Tyres", (x, y, k * 1.4), 1.3, 2.0, 2.0, segments=14)
            _cone(b, "Steel", (x, y, k * 1.4 + 1.31), 0.02, 1.1, 1.1, segments=10)
    for k, key in ((1, "Drums"), (2, "DrumsBlue"), (3, "Drums")):
        x = 30 - 2.6 * k
        _cone(b, key, (x, -d / 2 - 2, 0), 3.6, 1.2, 1.2, segments=14)
        _cone(b, "Steel", (x, -d / 2 - 2, 1.2), 0.15, 1.25, 1.25, segments=14)
        _cone(b, "Steel", (x, -d / 2 - 2, 2.6), 0.15, 1.25, 1.25, segments=14)
    b.box("Wood", (8, 2.6, 0.4), (16, -d / 2 - 1.8, 3.0))
    for x in (12.5, 19.5):
        b.box("Wood", (0.4, 2.2, 2.8), (x, -d / 2 - 1.8, 1.4))
    b.box("Red", (3, 2, 1.2), (18, -d / 2 - 1.8, 3.8))
    return b


# --- signs ------------------------------------------------------------------------------------
# Freestanding signs. Each has a flat "Face" box whose front (Roblox -Z) MapBuilder letters with a
# SurfaceGui, so one mesh serves any text. Origin on the ground under the sign, front at -Y.


def _xz_prism(b, key, outline, y0, y1):
    """An outline [(x, z), ...] in the wall plane, extruded along Y from y0 to y1."""
    bm = b.batch(key)
    a = [bm.verts.new((x, y0, z)) for x, z in outline]
    c = [bm.verts.new((x, y1, z)) for x, z in outline]
    new = [bm.faces.new(a), bm.faces.new(list(reversed(c)))]
    for i in range(len(outline)):
        j = (i + 1) % len(outline)
        new.append(bm.faces.new((a[i], a[j], c[j], c[i])))
    bmesh.ops.recalc_face_normals(bm, faces=new)


def _rounded_rect(cx, cz, w, h, r, seg=5):
    pts = []
    for (sx, sz), a0 in (((1, 1), 0), ((-1, 1), 90), ((-1, -1), 180), ((1, -1), 270)):
        ox, oz = cx + sx * (w / 2 - r), cz + sz * (h / 2 - r)
        for k in range(seg + 1):
            a = math.radians(a0 + 90 * k / seg)
            pts.append((ox + r * math.cos(a), oz + r * math.sin(a)))
    return pts


def _bulbs(b, outline, y, spacing=1.7, r=0.32):
    """Marquee bulbs every `spacing` studs round a closed outline."""
    bm = b.batch("Lamp")
    pts = [Vector(p) for p in outline]
    carry = 0.0
    for i in range(len(pts)):
        p, q = pts[i], pts[(i + 1) % len(pts)]
        seg = (q - p).length
        t = carry
        while t < seg:
            c = p + (q - p) * (t / seg)
            bmesh.ops.create_icosphere(bm, subdivisions=1, radius=r, matrix=Matrix.Translation((c.x, y, c.y)))
            t += spacing
        carry = t - seg


def motel_sign(name):
    """Sunset Motel's roadside pylon: a rounded marquee board with bulbs, a bulb-lit arrow
    pointing at the motel (Roblox +X), a VACANCY panel and a star on top."""
    b = Building(name, building.CONTAINERS[4], seed=31)
    b.batch("Body", bevel=0.2)
    b.batch("Pylon", color=rgb(246, 236, 214), surface="Wall", bevel=0.2)
    b.batch("Trim", color=rgb(246, 236, 214))
    b.batch("Accent", color=rgb(64, 150, 150), surface="Accent", bevel=0.1)
    b.batch("Arrow", color=rgb(244, 196, 64), surface="Accent", bevel=0.1)
    b.batch("Face", color=rgb(196, 86, 44), surface="Accent")
    b.batch("Vacancy", color=rgb(40, 84, 96), surface="Accent", bevel=0.1)
    b.batch("VacancyFace", color=rgb(30, 64, 74), surface="Accent")
    b.batch("Stone", color=building.ROCK, surface="Concrete", bevel=0.15)
    b.batch("Flowers", color=rgb(236, 96, 120), surface="Accent")
    # planter and pylon (the pylon stands behind the board, as the old post did)
    b.box("Stone", (7, 5, 2.2), (0, 0, 1.1))
    b.box("Roof", (6.2, 4.2, 0.3), (0, 0, 2.2))
    for x in (-2.2, -0.7, 0.8, 2.3):
        for y in (-1.2, 1.0):
            b.batch("Flowers")
            bmesh.ops.create_icosphere(b.batch("Flowers"), subdivisions=1, radius=0.55, matrix=Matrix.Translation((x, y, 2.7)))
    b.box("Pylon", (2.6, 2.6, 38.5), (0, 0, 21.2))
    for z in (8, 14):
        b.box("Accent", (2.8, 2.8, 1.2), (0, 0, z))
    # marquee board: teal back, cream rim, orange board, lettering face, bulbs
    board_z, bw, bh = 29.0, 26.0, 9.0
    _xz_prism(b, "Accent", _rounded_rect(0, board_z, bw + 2.4, bh + 2.4, 2.2), -1.0, 0.0)
    _xz_prism(b, "Trim", _rounded_rect(0, board_z, bw + 1.4, bh + 1.4, 1.9), -1.7, -0.6)
    _xz_prism(b, "Body", _rounded_rect(0, board_z, bw, bh, 1.5), -1.85, -0.8)
    b.box("Face", (bw - 3.0, 0.1, bh - 2.6), (0, -1.9, board_z))
    _bulbs(b, _rounded_rect(0, board_z, bw + 0.7, bh + 0.7, 1.7), -1.85)
    # arrow toward the motel: Blender -X is Roblox +X
    az = 20.5
    arrow = [(1.2, az - 1.4), (-14, az - 1.4), (-14, az - 3.0), (-19.5, az), (-14, az + 3.0), (-14, az + 1.4), (1.2, az + 1.4)]
    _xz_prism(b, "Arrow", arrow, -1.7, -0.7)
    _bulbs(b, [(0, az), (-17.2, az)], -1.75, spacing=1.9, r=0.3)
    # VACANCY panel on the other side
    _xz_prism(b, "Vacancy", _rounded_rect(7.6, az, 11.4, 3.6, 0.9), -1.6, -0.6)
    b.box("VacancyFace", (9.6, 0.1, 2.4), (7.6, -1.65, az))
    b.box("Frame", (0.6, 0.6, 2.6), (1.8, -0.9, az))
    # star on top
    star = []
    for k in range(10):
        a = math.pi / 2 + k * math.pi / 5
        r = 3.2 if k % 2 == 0 else 1.35
        star.append((math.cos(a) * r, 44.2 + math.sin(a) * r))
    _xz_prism(b, "Arrow", star, -0.5, 0.5)
    b.box("Pylon", (1.0, 1.0, 1.8), (0, 0, 40.8))
    bmesh.ops.create_icosphere(b.batch("Lamp"), subdivisions=2, radius=0.6, matrix=Matrix.Translation((0, -0.55, 44.2)))
    return b


def billboard_sign(name):
    """Roadside billboard (44 x 16 board on two posts): a framed board, a catwalk with a rail
    and three gooseneck lamps over the top."""
    b = Building(name, building.CONTAINERS[3], seed=32)
    b.batch("Body", bevel=0.2)
    b.batch("Trim", color=rgb(246, 242, 232))
    b.batch("Post", color=rgb(84, 88, 98), surface="Metal", bevel=0.1)
    b.batch("Face", color=rgb(40, 72, 128), surface="Accent")
    b.batch("Stone", color=rgb(150, 146, 140), surface="Concrete", bevel=0.1)
    b.batch("Grate", color=rgb(70, 72, 80), surface="Metal")
    bz = 34.0
    for x in (-14, 14):
        b.box("Stone", (3.6, 3.6, 1.4), (x, 0.8, 0.7))
        b.box("Post", (1.8, 1.8, bz + 6), (x, 0.8, (bz + 6) / 2 + 1.4 - 0.7))
        _beam(b, "Post", (x, 0.8, 18), (x - 6 if x > 0 else x + 6, 1.0, bz - 6), 0.5)
    # board: frame, backing and face
    _xz_prism(b, "Trim", _rounded_rect(0, bz, 45.6, 17.6, 0.8, seg=3), -0.35, 0.6)
    _xz_prism(b, "Body", _rounded_rect(0, bz, 44.4, 16.4, 0.6, seg=3), -0.55, 0.5)
    b.box("Face", (42, 0.1, 14), (0, -0.6, bz))
    for z in (bz - 4, bz + 4):  # back rails
        b.box("Post", (44, 0.6, 0.6), (0, 0.9, z))
    # catwalk with a grating, brackets and a rail
    cz = bz - 8.6
    b.box("Grate", (44, 3.2, 0.3), (0, -1.9, cz))
    for x in range(-20, 21, 8):
        _beam(b, "Post", (x, -0.4, cz - 0.2), (x, -3.4, cz - 0.2), 0.3)
        _beam(b, "Post", (x, -0.4, cz - 2.6), (x, -3.3, cz - 0.3), 0.25)
        _beam(b, "Post", (x, -3.4, cz), (x, -3.4, cz + 3.2), 0.18)
    _beam(b, "Post", (-22, -3.4, cz + 3.2), (22, -3.4, cz + 3.2), 0.2)
    _beam(b, "Post", (-22, -3.4, cz + 1.6), (22, -3.4, cz + 1.6), 0.14)
    # gooseneck lamps over the top edge
    for x in (-14, 0, 14):
        _beam(b, "Post", (x, 0.2, bz + 8.8), (x, 0.2, bz + 10.4), 0.3)
        _beam(b, "Post", (x, 0.2, bz + 10.4), (x, -4.0, bz + 10.4), 0.3)
        b.box("Post", (2.6, 1.6, 0.8), (x, -4.4, bz + 10.1))
        b.box("Lamp", (2.2, 1.2, 0.12), (x, -4.4, bz + 9.66))
    return b


def town_sign(name):
    """Welcome sign: a two-sided wooden board between stone pillars, a pine emblem on top and
    a flower bed along the foot. The board itself is the Face (lettered both sides)."""
    b = Building(name, rgb(40, 92, 70), seed=33)
    b.batch("Body", bevel=0.15)
    b.batch("Face", color=rgb(40, 92, 70), surface="Accent")
    b.batch("Trim", color=rgb(236, 222, 186))
    b.batch("Stone", color=rgb(150, 146, 140), surface="Concrete", bevel=0.2)
    b.batch("Pine", color=rgb(52, 112, 70), surface="Accent")
    b.batch("Soil", color=rgb(104, 78, 58), surface="Concrete")
    b.batch("Flowers", color=rgb(240, 200, 70), surface="Accent")
    b.batch("Flowers2", color=rgb(226, 96, 120), surface="Accent")
    bz = 9.0
    for x in (-14.6, 14.6):
        b.box("Stone", (3.4, 3.4, 1.2), (x, 0, 0.6))
        b.box("Stone", (2.8, 2.8, 12.4), (x, 0, 6.8))
        b.box("Stone", (3.6, 3.6, 0.8), (x, 0, 13.4))
        _cone(b, "Stone", (x, 0, 13.8), 1.4, 1.4, 0.2, segments=4)
    # board: cream rim (thinner than the board so the lettered board shows both sides)
    _xz_prism(b, "Trim", _rounded_rect(0, bz, 27.4, 7.4, 0.9, seg=4), -0.25, 0.25)
    b.box("Face", (26, 0.6, 6), (0, 0, bz))
    _xz_prism(b, "Body", _rounded_rect(0, bz + 4.6, 10, 3.0, 1.2, seg=4), -0.3, 0.3)
    for k, (h, r) in enumerate(((2.6, 1.8), (2.2, 1.4), (1.8, 1.0))):
        _cone(b, "Pine", (0, 0, bz + 5.6 + k * 1.4), h, r, 0.0, segments=8)
    # flower bed
    b.box("Stone", (30, 3.6, 0.9), (0, 0, 0.45))
    b.box("Soil", (28.8, 2.6, 0.2), (0, 0, 0.95))
    rng = b.rng
    for k in range(18):
        x = -13.5 + k * 1.6 + rng.uniform(-0.3, 0.3)
        y = rng.uniform(-0.8, 0.8)
        bm = b.batch("Flowers" if k % 2 else "Flowers2")
        bmesh.ops.create_icosphere(bm, subdivisions=1, radius=rng.uniform(0.45, 0.7), matrix=Matrix.Translation((x, y, 1.4)))
    return b


def marina_office(name):
    """v0.6 marina office (20 wide, 14 deep, about 15 tall), where Captains buy and take out their
    boats: white clapboard walls on a stone footing, a navy standing-seam gable roof, a plank
    porch with railings and a lean-to roof (MapBuilder stands the marina's name sign on its
    front edge, local (0, 9.5, -14) in Roblox studs), a navy door, sash windows, a life ring, a
    lamp and a flagpole with a pennant."""
    w, d, eave, rise = 20, 14, 10, 4.5
    navy = rgb(46, 78, 120)
    b = Building(name, rgb(238, 236, 228), seed=61)
    b.batch("Siding", color=rgb(222, 220, 212), surface="Wall")
    b.batch("Roof", color=navy, surface="Metal")
    b.batch("Seams", color=rgb(38, 64, 100), surface="Metal")
    b.batch("Navy", color=navy, surface="Accent", bevel=0.06)
    b.batch("Deck", color=rgb(150, 108, 74), surface="Wood", bevel=0.05)
    b.batch("Posts", color=rgb(236, 232, 220), surface="Frame", bevel=0.05)
    b.batch("Stone", color=building.ROCK, surface="Concrete", bevel=0.12)
    b.batch("Ring", color=rgb(236, 84, 56), surface="Accent")
    b.batch("RingBand", color=rgb(240, 240, 236), surface="Accent")
    b.batch("Pole", color=rgb(200, 200, 204), surface="Metal")
    b.batch("Flag", color=rgb(220, 60, 50), surface="Accent")
    b.box("Body", (w, d, eave), (0, 0, eave / 2))
    wall = [(-d / 2, eave), (0, eave + rise), (d / 2, eave)]
    _gable_infill(b, "Body", w, wall)
    b.box("Stone", (w + 0.8, d + 0.8, 1.0), (0, 0, 0.5))
    front = faces(w, d)[0]
    # clapboard: a thin board edge every stud up the walls, clear of the door and windows
    openings = {"front": [(-4, 1.8), (4, 2.9)], "back": [(0, 2.9)], "right": [(0, 2.4)], "left": [(0, 2.4)]}
    for face in faces(w, d):
        z = 1.6
        while z < eave - 0.4:
            gaps = [(u - hw - 0.4, u + hw + 0.4) for u, hw in openings[face[0]] if 1.0 < z < 8.0]
            u0 = -face[4] / 2
            for g0, g1 in sorted(gaps) + [(face[4] / 2, face[4] / 2)]:
                if g0 - u0 > 0.3:
                    b.face_box("Siding", face, (u0 + g0) / 2, z, g0 - u0, 0.12, 0.18, 0)
                u0 = g1
            z += 0.9
    # door and windows
    b.face_box("Navy", front, -4, 3.7, 3.6, 0.3, 7.0, 0)
    b.face_box("Posts", front, -4, 7.45, 4.4, 0.4, 0.5, 0)
    for side in (-1, 1):
        b.face_box("Posts", front, -4 + side * 2.0, 3.7, 0.4, 0.4, 7.4, 0)
    b.face_box("Frame", front, -2.8, 3.6, 0.3, 0.5, 0.3, 0)  # knob
    b.window(front, 4, 3.2, 5.0, 4.0, frame=0.3, depth=0.5, mullions=1, transom=True, key="Posts")
    for face in faces(w, d)[1:]:
        hw = openings[face[0]][0][1]
        b.window(face, 0, 3.4, hw * 2 - 0.8, 3.6, frame=0.3, depth=0.5, mullions=1, transom=True, key="Posts")
    # a life ring on the front wall beside the window, in four red and white quarters
    _, c, t, n, _ = front
    center = c + t * 8.3 + n * 0.45 + Vector((0, 0, 5.2))
    seg = 16
    for k in range(seg):
        a0, a1 = k / seg * math.tau, (k + 1) / seg * math.tau
        p0 = center + t * math.cos(a0) * 1.05 + Vector((0, 0, math.sin(a0) * 1.05))
        p1 = center + t * math.cos(a1) * 1.05 + Vector((0, 0, math.sin(a1) * 1.05))
        _rod(b, "Ring" if (k // 4) % 2 == 0 else "RingBand", p0, p1, 0.32, segments=6)
    # a lamp by the door
    b.face_box("Navy", front, -6.6, 6.6, 0.6, 0.5, 0.6, 0)
    b.face_box("Lamp", front, -6.6, 6.0, 0.5, 0.8, 0.7, 0)
    # the porch: plank deck, steps down the middle, posts, railings and a lean-to roof
    py = -d / 2 - 3.2
    b.box("Deck", (w + 2, 6.4, 0.6), (0, py, 0.7))
    for k in range(2):
        b.box("Deck", (5, 1.1, 0.4), (0, -d / 2 - 6.95 - k * 1.1, 0.5 - k * 0.3))
    for x in (-w / 2 - 0.6, -2.9, 2.9, w / 2 + 0.6):
        _beam(b, "Posts", (x, -d / 2 - 6.1, 1.0), (x, -d / 2 - 6.1, 8.2), 0.45)
    for x0, x1 in ((-w / 2 - 0.6, -2.9), (2.9, w / 2 + 0.6)):
        _beam(b, "Posts", (x0, -d / 2 - 6.1, 3.6), (x1, -d / 2 - 6.1, 3.6), 0.3, 0.25)
        k = int(abs(x1 - x0) // 0.8)
        for i in range(1, k):
            x = x0 + (x1 - x0) * i / k
            _beam(b, "Posts", (x, -d / 2 - 6.1, 1.0), (x, -d / 2 - 6.1, 3.6), 0.16)
    for x in (-w / 2 - 0.6, w / 2 + 0.6):
        _beam(b, "Posts", (x, -d / 2 - 6.1, 3.6), (x, -d / 2, 3.6), 0.3, 0.25)
    # sloping down from under the eaves to the posts
    b.box("Roof", (w + 3, 7.6, 0.45), (0, -d / 2 - 3.5, 8.95), rot_x=math.radians(12))
    b.box("Navy", (w + 3, 0.35, 1.0), (0, -d / 2 - 7.2, 7.95))  # fascia, under the sign
    # the main roof, with standing seams down each slope
    under = _profile_roof(b, "Roof", w, wall, overhang=1.3, thick=0.5, end_overhang=0.9)
    for x in [-w / 2 - 0.6 + k * 1.6 for k in range(int((w + 1.2) // 1.6) + 1)]:
        for p, q in zip(under, under[1:]):
            _beam(b, "Seams", (x, p.x, p.y + 0.62), (x, q.x, q.y + 0.62), 0.16, 0.14)
    _beam(b, "Seams", (-w / 2 - 0.9, 0, eave + rise + 0.62), (w / 2 + 0.9, 0, eave + rise + 0.62), 0.6, 0.3)
    # a flagpole at the front corner with a pennant
    fx, fy = w / 2 + 4.0, -d / 2 + 1.5
    b.box("Stone", (1.4, 1.4, 0.8), (fx, fy, 0.4))
    # (the cap first: _dome flattens everything already in its batch onto its base)
    _dome(b, "Pole", (fx, fy, 17.5), 0.42)
    _rod(b, "Pole", (fx, fy, 0.8), (fx, fy, 17.5), 0.26, segments=10)
    bm = b.batch("Flag")
    vs = [bm.verts.new(v) for v in ((fx, fy, 17.2), (fx, fy, 14.8), (fx - 4.2, fy, 16.0))]
    bm.faces.new(vs)
    vs = [bm.verts.new(v) for v in ((fx, fy + 0.05, 17.2), (fx - 4.2, fy + 0.05, 16.0), (fx, fy + 0.05, 14.8))]
    bm.faces.new(vs)
    return b


def bank(name):
    """v0.6 Island Savings Bank (76 wide, 56 deep, 30 tall), downtown across from the police: a
    pale stone hall on a rusticated ground floor, tall windows, a dentil cornice and a flat roof
    with a skylight. In front, a portico of six columns on a stepped base under a pediment with a
    gold medallion; its frieze carries a "Face" panel MapBuilder letters ISLAND SAVINGS BANK.
    Bronze doors behind the columns and a bronze lantern on a pedestal either side of the steps.
    The portico and steps stand 11 studs out from the front wall (local -Y)."""
    w, d, h = 76, 56, 30
    stone = rgb(226, 220, 204)
    trim = rgb(196, 188, 170)
    bronze = rgb(112, 80, 46)
    gold = rgb(214, 176, 86)
    b = Building(name, stone, seed=83)
    b.batch("Trim", color=trim, surface="Concrete")
    b.batch("Rustic", color=rgb(214, 207, 190), surface="Wall", bevel=0.08)
    b.batch("Columns", color=rgb(236, 232, 220), surface="Wall")
    b.batch("Steps", color=rgb(184, 178, 166), surface="Concrete", bevel=0.06)
    b.batch("Bronze", color=bronze, surface="Metal", bevel=0.05)
    b.batch("Gold", color=gold, surface="Metal")
    b.batch("Face", color=rgb(32, 70, 56), surface="Accent")
    b.batch("Medallion", color=rgb(32, 70, 56), surface="Accent")  # apart from Face: MapBuilder letters all of Face
    b.batch("Windows", color=rgb(70, 96, 112), surface="Glass")
    b.box("Body", (w, d, h), (0, 0, h / 2))
    # the ground floor: a plinth, then rusticated courses up to a string course
    b.band("Trim", w, d, 0, 1.4, 0.6)
    z = 1.4
    while z < 11.6:
        b.band("Rustic", w, d, z + 0.12, z + 1.48, 0.28)
        z += 1.6
    b.band("Trim", w, d, 12.0, 13.0, 0.7)
    front = faces(w, d)[0]
    # tall windows: a ground row and an upper row, clear of the portico on the front
    for face in faces(w, d):
        for u in building.bays(face[4], 9.0, margin=5.0):
            if face[0] == "front" and abs(u) < 24:
                continue
            b.window(face, u, 3.0, 4.2, 7.6, frame=0.35, depth=0.6, mullions=1, transom=True, key="Bronze")
            b.pane(face, u - 2.1, u + 2.1, 3.0, 10.6, out=0.34)  # in front of the rustication
            b.window(face, u, 15.5, 4.6, 9.0, frame=0.35, depth=0.6, mullions=1, transom=True, key="Bronze")
            b.face_box("Trim", face, u, 25.4, 6.6, 0.8, 0.6, 0)  # hood over the upper window
    b.parapet(w, d, h, height=2.0)
    # the portico: a stepped base, six columns, an entablature with the lettered frieze, and a
    # pediment with a raking cornice
    pw, py0, py1 = 48, -d / 2, -d / 2 - 9.0
    b.box("Steps", (pw, py0 - py1, 3.0), (0, (py0 + py1) / 2, 1.5))
    for k in range(3):
        top = 3.0 - k
        b.box("Steps", (pw + 2 + k * 2, 1.4, top), (0, py1 - 0.7 - k * 1.4, top / 2))
    for i in range(6):
        x = -17.5 + i * 7
        y = py1 + 2.0
        b.box("Trim", (3.2, 3.2, 0.8), (x, y, 3.4))
        b.box("Trim", (2.8, 2.8, 0.5), (x, y, 4.05))
        _cone(b, "Columns", (x, y, 4.3), 19.0, 1.3, 1.08, segments=20)
        b.box("Trim", (2.6, 2.6, 0.5), (x, y, 23.55))
        b.box("Trim", (3.4, 3.4, 0.7), (x, y, 24.15))
    ey = (py0 + py1 - 1.0) / 2
    b.box("Trim", (pw + 1, py0 - py1 + 1.0, 1.2), (0, ey, 25.1))
    b.box("Columns", (pw, py0 - py1, 2.6), (0, (py0 + py1) / 2, 27.0))
    b.box("Trim", (pw + 2, py0 - py1 + 1.6, 0.9), (0, ey - 0.3, 28.75))
    b.box("Face", (34, 0.1, 2.0), (0, py1 - 0.06, 27.0))
    peak = 36.0
    _xz_prism(b, "Columns", [(-pw / 2, 29.2), (pw / 2, 29.2), (0, peak)], py1 + 0.4, py0 + 1.0)
    run = math.hypot(pw / 2, peak - 29.2)
    for s in (-1, 1):
        mid = (s * pw / 4, (29.2 + peak) / 2 + 0.45)
        ang = math.atan2(peak - 29.2, pw / 2) * s
        bm = b.batch("Trim")
        m = (Matrix.Translation((mid[0], (py1 + py0) / 2 - 0.2, mid[1]))
             @ Matrix.Rotation(ang, 4, "Y") @ Matrix.Diagonal((run + 1.6, py0 - py1 + 1.8, 0.9, 1)))
        bmesh.ops.create_cube(bm, size=1.0, matrix=m)
    # the gold medallion in the pediment
    _rod(b, "Gold", (0, py1 + 0.1, 31.6), (0, py1 + 0.6, 31.6), 2.0, segments=24)
    _rod(b, "Medallion", (0, py1 - 0.05, 31.6), (0, py1 + 0.2, 31.6), 1.4, segments=24)
    # bronze doors with a glass transom in a stone surround, on the front wall behind the columns
    b.face_box("Trim", front, 0, 9.0, 14.0, 0.6, 12.0, 0)
    b.face_box("Bronze", front, 0, 7.5, 10.0, 0.8, 9.0, 0)
    b.face_box("Trim", front, 0, 7.5, 0.3, 0.9, 9.0, 0)
    for u in (-2.5, 2.5):
        b.face_box("Gold", front, u * 0.5, 7.5, 0.25, 1.0, 1.6, 0)  # handles
    b.face_quad("Windows", front, -5, 5, 12.3, 14.6, out=0.66)
    b.face_box("Bronze", front, 0, 12.15, 10.4, 0.9, 0.3, 0)
    for u in (-2.5, 0, 2.5):
        b.face_box("Bronze", front, u, 13.45, 0.2, 0.8, 2.3, 0)
    # lanterns on stone pedestals either side of the steps
    for x in (-pw / 2 - 4.5, pw / 2 + 4.5):
        y = py1 - 2.0
        b.box("Trim", (2.4, 2.4, 3.2), (x, y, 1.6))
        b.box("Trim", (2.8, 2.8, 0.4), (x, y, 3.4))
        _rod(b, "Bronze", (x, y, 3.6), (x, y, 8.0), 0.22, segments=8)
        b.box("Bronze", (1.5, 1.5, 0.3), (x, y, 8.1))
        b.box("Lamp", (1.1, 1.1, 1.8), (x, y, 9.15))
        _cone(b, "Bronze", (x, y, 10.05), 0.9, 1.0, 0.1, segments=4)
    # a glass skylight on the roof, and a couple of plant units behind it
    b.box("Trim", (24, 16, 1.2), (0, 4, h + 0.9))
    b.box("Windows", (22, 14, 2.2), (0, 4, h + 2.6))
    for k in range(5):
        b.box("Bronze", (0.3, 14.2, 0.3), (-8.8 + k * 4.4, 4, h + 3.8))
    b.box("Bronze", (22.4, 14.4, 0.3), (0, 4, h + 3.8))
    b.roof_units(w, d, h, count=2)
    return b


# --- build everything ---------------------------------------------------------------------

CATALOG = [
    lambda: shop("Shop", 29, 56, 24, B["terracotta"], building.CONTAINERS[3], 1),
    lambda: shop("ShopTall", 29, 56, 34, B["mint"], building.CONTAINERS[1], 2),
    lambda: midrise("Midrise", 50, 50, 50, B["cream"], building.CONTAINERS[4], 3),
    lambda: office("Office", 50, 50, 5, B["slate"], 4),
    lambda: office("OfficeTall", 50, 50, 8, B["sand"], 5, crown=True),
    lambda: tower("Tower", B["concrete"], 6),
    lambda: brick_block("BrickBlock", 104, 104, 36, B["brick"], 7),
    lambda: police_station("PoliceStation"),
    lambda: warehouse("WarehouseLarge", 126, 122, 34, B["steel"], 8),
    lambda: warehouse("WarehouseSmall", 126, 122, 28, B["teal"], 9),
    lambda: motel("Motel"),
    lambda: gas_station("GasStation"),
    lambda: sawmill("Sawmill"),
    lambda: rest_stop("RestStop"),
    lambda: cabin("Cabin"),
    lambda: barn("Barn"),
    lambda: silo("Silo"),
    lambda: lighthouse("Lighthouse"),
    lambda: water_tower("WaterTower"),
    lambda: hangar("Hangar"),
    lambda: motel_sign("MotelSign"),
    lambda: billboard_sign("Billboard"),
    lambda: town_sign("TownSign"),
    lambda: jail("PinehavenJail"),
    lambda: showroom("Showroom"),
    lambda: auto_repair("AutoRepair"),
    lambda: marina_office("MarinaOffice"),
    lambda: bank("Bank"),
]


def build_all(export=True):
    style.reset_scene()
    roots = []
    for make in CATALOG:
        b = make()
        roots.append(b.finish(export=export))
    # lay them out in rows for review; exports above were made at the origin
    x = 0.0
    for root in roots:
        root.location = (x, 0, 0)
        x += 180
    return roots


if __name__ == "__main__":
    import bpy

    build_all()
    blend = os.path.join(style.ART_DIR, "buildings.blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend)
    print("saved", blend)
