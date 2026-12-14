"""Building kit: parametric low-poly buildings in the same style as the cars.

Roblox can't resize a MeshPart without stretching its windows, so buildings are exported as a
fixed set of variants (buildings.py) built from these pieces at the sizes MapBuilder.luau uses.

Conventions on top of style.py:
- Origin at the centre of the footprint, on the ground (MapBuilder's `base`).
- The street face is the front, -Y (Roblox -Z), like the cars.
- Each Building collects geometry into a few batches, one material each, so a building imports
  as a handful of MeshParts: Body (tintable wall color), Trim, Windows, Roof and a few extras.
"""

import importlib
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import style  # noqa: E402

importlib.reload(style)

PAL = style.PALETTE
rgb = style.rgb
BUILDINGS = {  # src/shared/Palette.luau Buildings / Industrial
    "cream": rgb(232, 220, 196),
    "terracotta": rgb(206, 124, 94),
    "sand": rgb(222, 192, 142),
    "slate": rgb(116, 136, 166),
    "mint": rgb(152, 192, 172),
    "pink": rgb(212, 164, 162),
    "concrete": rgb(168, 168, 176),
    "brick": rgb(178, 100, 72),
    "steel": rgb(142, 152, 162),
    "rust": rgb(156, 96, 64),
    "teal": rgb(64, 132, 142),
}
CONTAINERS = [rgb(198, 74, 64), rgb(62, 112, 172), rgb(82, 142, 92), rgb(222, 172, 62), rgb(222, 122, 52)]
CURB = rgb(170, 164, 154)
SIDEWALK = rgb(200, 194, 182)
ROCK = rgb(140, 140, 146)
TRUNK = rgb(112, 82, 60)
YELLOW = rgb(240, 180, 40)
INTERIOR = rgb(40, 38, 42)
# v0.5 polished-stylized building finishes
SASH = rgb(242, 238, 228)  # window frames and railings
PLINTH = rgb(118, 114, 110)  # base course
MULLION = rgb(206, 212, 220)  # curtain-wall fins
CURTAIN_GLASS = rgb(62, 98, 132)  # office glass, bluer than the dark punched windows
AWNING_STRIPE = rgb(246, 242, 232)
LAMP = rgb(255, 236, 200)

FLOOR = 12.0  # studs per storey, as in MapBuilder


def faces(w, d):
    """The four walls of a w x d footprint: (name, centre, tangent, outward normal, width).
    tangent x up = normal, so (u, z) quads built from them face outward."""
    return [
        ("front", Vector((0, -d / 2, 0)), Vector((1, 0, 0)), Vector((0, -1, 0)), w),
        ("back", Vector((0, d / 2, 0)), Vector((-1, 0, 0)), Vector((0, 1, 0)), w),
        ("right", Vector((w / 2, 0, 0)), Vector((0, 1, 0)), Vector((1, 0, 0)), d),
        ("left", Vector((-w / 2, 0, 0)), Vector((0, -1, 0)), Vector((-1, 0, 0)), d),
    ]


def bays(width, spacing, margin=3.0):
    """Centres of evenly spread bays along a wall of `width`."""
    usable = width - 2 * margin
    n = max(1, int(usable / spacing))
    return [-usable / 2 + (i + 0.5) * usable / n for i in range(n)]


# the night-light groups a building's glass is split into (see Building.lit_group); MapBuilder
# picks which of them glow on each copy at night. WindowsShop is the street-level shop glass.
LIT_GROUPS = ("WindowsLitA", "WindowsLitB", "WindowsLitC", "WindowsShop")


class Building:
    def __init__(self, name, wall, seed=1):
        self.name = name
        self.wall = wall
        self.rng = random.Random(seed)
        self.coll = style.collection(name)
        self.root = bpy.data.objects.new(name, None)
        self.root.empty_display_type = "ARROWS"
        self.coll.objects.link(self.root)
        self.batches = {}
        # which window panes light up at night: its own random numbers, so the rest of the
        # building's layout (roof units, signs) doesn't move
        self.lit_rng = random.Random(seed * 7919 + 13)

    # --- batches -------------------------------------------------------------------------------
    def batch(self, key, color=None, surface=None, bevel=0.0):
        """Geometry bucket that becomes one object/material. Common keys get house defaults."""
        if key not in self.batches:
            defaults = {
                "Body": (self.wall, "Wall", 0.3),
                "Trim": (SIDEWALK, "Concrete", 0.0),  # too small to bevel at building scale
                "Windows": (PAL["Glass"], "Glass", 0.0),
                "Roof": (PAL["Roof"], "Roof", 0.0),
                "Frame": (PAL["Trim"], "Frame", 0.0),
                "RoofUnits": (ROCK, "Metal", 0.15),
                "Sash": (SASH, "Frame", 0.0),
                "Plinth": (PLINTH, "Concrete", 0.0),
                "Mullions": (MULLION, "Metal", 0.0),
                "Awning": (CONTAINERS[0], "Accent", 0.0),
                "AwningStripe": (AWNING_STRIPE, "Accent", 0.0),
                "Lamp": (LAMP, "Headlight", 0.0),
            }
            if key in LIT_GROUPS:
                # same glass as the dark panes by day; MapBuilder makes these glow at night
                glass = self.batches.get("Windows")
                defaults[key] = (glass["color"], glass["surface"], 0.0) if glass else defaults["Windows"]
            dc, ds, db = defaults.get(key, (None, "Accent", 0.0))
            self.batches[key] = {
                "bm": bmesh.new(),
                "color": color or dc,
                "surface": surface or ds,
                "bevel": bevel or db,
            }
        return self.batches[key]["bm"]

    def box(self, key, size, center, rot_x=0.0):
        """Axis-aligned box (optionally tilted about X) added to batch `key`."""
        bm = self.batch(key)
        m = Matrix.Translation(Vector(center)) @ Matrix.Rotation(rot_x, 4, "X") @ Matrix.Diagonal((*size, 1))
        bmesh.ops.create_cube(bm, size=1.0, matrix=m)

    def cylinder(self, key, radius, height, base, segments=10):
        bm = self.batch(key)
        m = Matrix.Translation(Vector(base) + Vector((0, 0, height / 2)))
        bmesh.ops.create_cone(bm, cap_ends=True, segments=segments, radius1=radius, radius2=radius,
                              depth=height, matrix=m)

    def quad(self, key, points):
        bm = self.batch(key)
        bm.faces.new([bm.verts.new(p) for p in points])

    def ring(self, key, w, d, z0, z1, thick, out=0.0):
        """Four boxes around a w x d footprint (parapets, cornices, ledges), `out` past the wall."""
        h, zc = z1 - z0, (z0 + z1) / 2
        ow, od = w + 2 * out, d + 2 * out
        self.box(key, (ow, thick, h), (0, -od / 2 + thick / 2, zc))
        self.box(key, (ow, thick, h), (0, od / 2 - thick / 2, zc))
        self.box(key, (thick, od - 2 * thick, h), (ow / 2 - thick / 2, 0, zc))
        self.box(key, (thick, od - 2 * thick, h), (-ow / 2 + thick / 2, 0, zc))

    def band(self, key, w, d, z0, z1, out):
        """A solid slab slightly bigger than the footprint: reads as a band on all four walls."""
        self.box(key, (w + 2 * out, d + 2 * out, z1 - z0), (0, 0, (z0 + z1) / 2))

    # --- facade helpers ------------------------------------------------------------------------
    def face_box(self, key, face, u, z, su, sn, sz, out):
        """Box on a wall: su along the wall, sn out of it, its inner face `out` from the wall."""
        _, c, t, n, _ = face
        center = c + t * u + n * (out + sn / 2) + Vector((0, 0, z))
        size = (su, sn, sz) if abs(t.x) > 0.5 else (sn, su, sz)
        self.box(key, size, center)

    def lit_group(self, chance=0.6):
        """The batch a window pane goes in: one of the night-light groups (MapBuilder lights a
        random few of them on each copy of the building) or, often, the always-dark Windows."""
        if self.lit_rng.random() < chance:
            return self.lit_rng.choice(LIT_GROUPS[:3])
        return "Windows"

    def pane(self, face, u0, u1, z0, z1, out=0.06, chance=0.6):
        """A window pane on a wall that may light up at night."""
        self.face_quad(self.lit_group(chance), face, u0, u1, z0, z1, out=out)

    def face_quad(self, key, face, u0, u1, z0, z1, out=0.05):
        _, c, t, n, _ = face
        p = lambda u, z: c + t * u + n * out + Vector((0, 0, z))  # noqa: E731
        self.quad(key, [p(u0, z0), p(u1, z0), p(u1, z1), p(u0, z1)])

    def punched_windows(self, w, d, floors, z_first, win_w=4.0, win_h=5.5, spacing=8.0,
                        skip=(), sill=True, z_offset=0.0):
        """One glass pane per bay per floor with a sill and header in Trim."""
        for face in faces(w, d):
            if face[0] in skip:
                continue
            for f in range(floors):
                z = z_offset + z_first + f * FLOOR
                for u in bays(face[4], spacing):
                    self.window(face, u, z, win_w, win_h, sill=sill, header=sill)

    def window(self, face, u, z, w, h, frame=0.32, depth=0.4, mullions=1, transom=True,
               sill=True, header=True, key="Sash"):
        """A framed window: glass pane, a raised frame with mullions and a transom bar, and a
        Trim sill and header. The frame's shadow on the glass is what gives it depth."""
        self.pane(face, u - w / 2, u + w / 2, z, z + h, out=0.06)
        f = frame
        self.face_box(key, face, u - w / 2 + f / 2, z + h / 2, f, depth, h, 0)
        self.face_box(key, face, u + w / 2 - f / 2, z + h / 2, f, depth, h, 0)
        self.face_box(key, face, u, z + f / 2, w, depth, f, 0)
        self.face_box(key, face, u, z + h - f / 2, w, depth, f, 0)
        for i in range(1, mullions + 1):
            self.face_box(key, face, u - w / 2 + i * w / (mullions + 1), z + h / 2, 0.16, depth * 0.6, h, 0)
        if transom:
            self.face_box(key, face, u, z + h * 0.7, w, depth * 0.6, 0.16, 0)
        if sill:
            self.face_box("Trim", face, u, z - 0.22, w + 1.2, 0.75, 0.45, 0)
        if header:
            self.face_box("Trim", face, u, z + h + 0.35, w + 0.8, 0.45, 0.7, 0)

    def lit_bays(self, w, d, z0, z1, bay, offset=(0, 0), straight=None, chance=0.6):
        """Lit panes laid just over a floor's glass band, one per bay on each wall, so a glass
        floor lights up office by office instead of all at once."""
        ox, oy = offset
        for face in faces(w, d):
            span = face[4] if straight is None else face[4] - 2 * straight
            k = max(1, int(span // bay))
            step = span / k
            c = face[1] + Vector((ox, oy, 0))
            f = (face[0], c, *face[2:])
            for i in range(k):
                key = self.lit_group(chance)
                if key != "Windows":
                    u = -span / 2 + (i + 0.5) * step
                    self.face_quad(key, f, u - step / 2 + 0.3, u + step / 2 - 0.3, z0, z1, out=0.1)

    def curtain_wall(self, w, d, z0, floors, bay=7.0, glass=0.62, offset=(0, 0)):
        """Office facade: glass band per floor, spandrel ledges between, pilasters between bays."""
        ox, oy = offset
        for f in range(floors):
            zf = z0 + f * FLOOR
            self.box("Windows", (w + 0.1, d + 0.1, FLOOR * glass), (ox, oy, zf + 1.6 + FLOOR * glass / 2))
            self.lit_bays(w, d, zf + 1.8, zf + 1.4 + FLOOR * glass, bay, offset)
            self.box("Trim", (w + 0.7, d + 0.7, 0.7), (ox, oy, zf + 0.35))
        top = z0 + floors * FLOOR
        for face in faces(w, d):
            ups = bays(face[4], bay, margin=0.0)
            step = ups[1] - ups[0] if len(ups) > 1 else face[4]
            for u in [x - step / 2 for x in ups] + [ups[-1] + step / 2]:
                c = face[1] + Vector((ox, oy, 0))
                self.face_box("Body", (face[0], c, *face[2:]), u, (z0 + top) / 2, 0.9, 0.5, top - z0, 0)

    def parapet(self, w, d, h, height=1.6, cornice=True, offset=(0, 0), body="Body"):
        """Flat roof inside a parapet (in the `body` batch), with an optional Trim cornice."""
        ox, oy = offset
        self.box("Roof", (w - 1.2, d - 1.2, 0.3), (ox, oy, h + 0.15))
        bm_offset = Vector((ox, oy, 0))
        self._ring_at(body, w, d, h, h + height, 0.8, 0.0, bm_offset)
        # coping cap on the parapet
        self._ring_at("Trim", w, d, h + height, h + height + 0.35, 1.3, 0.25, bm_offset)
        if cornice:
            self.cornice(w, d, h, offset=offset)

    def cornice(self, w, d, h, offset=(0, 0), dentils=True):
        """Stepped cornice just under the roof line: three Trim tiers and a row of dentils."""
        ox, oy = offset
        for z0, z1, out in ((h - 1.8, h - 1.2, 0.3), (h - 1.2, h - 0.6, 0.65), (h - 0.6, h, 1.0)):
            self.box("Trim", (w + 2 * out, d + 2 * out, z1 - z0), (ox, oy, (z0 + z1) / 2))
        if dentils:
            for name, c, t, n, width in faces(w, d):
                c = c + Vector((ox, oy, 0))
                k = int((width - 1) // 1.8)
                for i in range(k + 1):
                    u = -width / 2 + 0.5 + i * (width - 1) / max(k, 1)
                    self.face_box("Trim", (name, c, t, n, width), u, h - 2.15, 0.6, 0.5, 0.7, 0)

    def plinth(self, w, d, height=1.4, out=0.3, offset=(0, 0)):
        """Darker base course around the foot of the walls."""
        self.box("Plinth", (w + 2 * out, d + 2 * out, height), (offset[0], offset[1], height / 2))

    def quoins(self, w, d, z0, z1, size=1.8, key="Trim", offset=(0, 0)):
        """Corner pilasters, slightly proud of both walls."""
        for sx in (-1, 1):
            for sy in (-1, 1):
                self.box(key, (size, size, z1 - z0),
                         (offset[0] + sx * (w / 2 - size / 2 + 0.3), offset[1] + sy * (d / 2 - size / 2 + 0.3), (z0 + z1) / 2))

    def face_solid(self, key, face, u0, u1, profile):
        """A closed (out, z) profile on a wall, extruded along the wall from u0 to u1."""
        _, c, t, n, _ = face
        bm = self.batch(key)
        a = [bm.verts.new(c + t * u0 + n * o + Vector((0, 0, z))) for o, z in profile]
        b = [bm.verts.new(c + t * u1 + n * o + Vector((0, 0, z))) for o, z in profile]
        new = [bm.faces.new(a), bm.faces.new(list(reversed(b)))]
        for i in range(len(profile)):
            j = (i + 1) % len(profile)
            new.append(bm.faces.new((a[i], a[j], b[j], b[i])))
        bmesh.ops.recalc_face_normals(bm, faces=new)

    def awning(self, face, width, z_top, depth=4.5, drop=2.4, valance=1.1, stripe=1.6, color=None):
        """Curved, striped fabric awning with a front valance (alternating color and white)."""
        if color:
            self.batches.setdefault("Awning", {"bm": bmesh.new(), "color": color, "surface": "Accent", "bevel": 0.0})
            self.batches["Awning"]["color"] = color
        steps, th = 6, 0.22
        top = []
        for i in range(steps + 1):
            s_ = i / steps
            top.append((depth * s_, z_top - drop * s_ ** 1.6))
        bottom = [(o, z - th) for o, z in top]
        lip = [(depth, z_top - drop - valance), (depth - th, z_top - drop - valance)]
        profile = top + [lip[0], lip[1]] + list(reversed(bottom))[:-1] + [(0.0, z_top - th)]
        n = max(2, int(round(width / stripe)))
        for i in range(n):
            u0 = -width / 2 + i * width / n
            self.face_solid("Awning" if i % 2 == 0 else "AwningStripe", face, u0, u0 + width / n, profile)
        # end caps hide the stripes' cut edges
        cap = [(0.0, z_top + 0.05)] + [(o, z + 0.05) for o, z in top[1:]] + [(depth + 0.05, z_top - drop - valance - 0.05), (0.0, z_top - drop - 0.2)]
        for side in (-1, 1):
            u = side * (width / 2 + 0.06)
            self.face_solid("Awning", face, u - 0.08, u + 0.08, cap)

    def blade_sign(self, face, u, z, color, height=5.0, reach=3.6):
        """A sign board sticking out from the wall on a bracket."""
        self.batches.setdefault("Sign", {"bm": bmesh.new(), "color": color, "surface": "Accent", "bevel": 0.12})
        self.face_box("Frame", face, u, z + height / 2 + 0.4, 0.3, reach + 0.6, 0.3, 0)
        self.face_box("Frame", face, u, z - height / 2 - 0.4, 0.3, reach + 0.6, 0.3, 0)
        self.face_box("Sign", face, u, z, 0.6, reach, height, 0.6)
        self.face_box("AwningStripe", face, u, z, 0.7, reach - 0.8, height - 0.8, 1.0)

    def prism(self, key, w, d, chamfer, z0, z1, offset=(0, 0)):
        """A w x d block with its four vertical corners cut by `chamfer`."""
        ox, oy = offset
        hw, hd, c = w / 2, d / 2, chamfer
        plan = [(hw - c, -hd), (hw, -hd + c), (hw, hd - c), (hw - c, hd), (-hw + c, hd), (-hw, hd - c), (-hw, -hd + c), (-hw + c, -hd)]
        bm = self.batch(key)
        lo = [bm.verts.new((ox + x, oy + y, z0)) for x, y in plan]
        hi = [bm.verts.new((ox + x, oy + y, z1)) for x, y in plan]
        bm.faces.new(list(reversed(lo)))
        bm.faces.new(hi)
        for i in range(8):
            j = (i + 1) % 8
            bm.faces.new((lo[i], lo[j], hi[j], hi[i]))

    def _ring_at(self, key, w, d, z0, z1, thick, out, offset):
        before = len(self.batch(key).verts)
        self.ring(key, w, d, z0, z1, thick, out)
        bm = self.batch(key)
        bm.verts.ensure_lookup_table()
        for v in bm.verts[before:]:
            v.co += offset

    def roof_units(self, w, d, h, count=3, offset=(0, 0)):
        ox, oy = offset
        for _ in range(count):
            sx, sy = self.rng.uniform(4, 8), self.rng.uniform(4, 7)
            x = ox + self.rng.uniform(-w / 2 + sx, w / 2 - sx)
            y = oy + self.rng.uniform(-d / 2 + sy, d / 2 - sy)
            self.box("RoofUnits", (sx, sy, 3.0), (x, y, h + 1.8))
            self.box("RoofUnits", (sx * 0.6, sy * 0.6, 0.4), (x, y, h + 3.5))
            r = min(sx, sy) * 0.22
            for k in (-1, 1):
                self.cylinder("Frame", r, 0.15, (x + k * sx * 0.25, y, h + 3.25), segments=12)
            px, py = x + sx / 2 + 1.5, y
            if abs(px - ox) < w / 2 - 1.5:
                self.cylinder("RoofUnits", 0.45, 2.6, (px, py, h + 0.3), segments=8)
                self.cylinder("RoofUnits", 0.7, 0.4, (px, py, h + 2.9), segments=8)

    def storefront(self, face, width, height=10.0, awning=None, door=True, z=0.0):
        """Ground-floor shop glass with mullions, a door and an optional sloped awning."""
        half = width / 2
        self.face_quad("WindowsShop", face, -half, half, z + 0.8, z + height - 1.0, out=0.08)
        self.face_box("Frame", face, 0, z + 0.4, width + 0.6, 0.5, 0.8, 0)
        self.face_box("Frame", face, 0, z + height - 0.8, width + 0.6, 0.5, 0.6, 0)
        for u in bays(width, 6.0, margin=0)[:-1]:
            step = width / max(1, len(bays(width, 6.0, margin=0)))
            self.face_box("Frame", face, u + step / 2, z + height / 2, 0.35, 0.3, height - 1.4, 0)
        if door:
            self.batch("Door", color=PAL["Glass"], surface="Glass")
            self.face_box("Frame", face, 0, z + 3.8, 4.6, 0.35, 7.6, 0)
            self.face_quad("Door", face, -1.9, 1.9, z + 0.2, z + 7.4, out=0.4)
        for side in (-1, 1):  # piers framing the shop window
            self.face_box("Frame", face, side * (half + 0.9), z + height / 2, 1.4, 0.7, height, 0)
        self.face_box("Frame", face, 0, z + height + 0.2, width + 3.2, 0.9, 0.8, 0)
        if awning:
            self.awning(face, width + 1.0, z + height + 0.6, color=awning)

    def gable(self, key, w, d, z0, rise, overhang=1.5, thick=0.6):
        """Pitched roof with the ridge along X."""
        bm = self.batch(key)
        hw, hd = w / 2 + overhang, d / 2 + overhang
        # roof slab cross-section (a chevron) extruded along X
        profile = [(-hd, z0), (0, z0 + rise), (hd, z0), (hd, z0 + thick), (0, z0 + rise + thick), (-hd, z0 + thick)]
        # the profile runs counter-clockwise seen from +X; faces are wound to point outward
        left = [bm.verts.new((-hw, y, z)) for y, z in profile]
        right = [bm.verts.new((hw, y, z)) for y, z in profile]
        bm.faces.new(list(reversed(left)))
        bm.faces.new(right)
        for i in range(len(profile)):
            j = (i + 1) % len(profile)
            bm.faces.new((left[i], left[j], right[j], right[i]))

    def gable_wall(self, key, w, d, z0, rise):
        """Triangular wall infill under a gable, both ends."""
        bm = self.batch(key)
        for x in (-w / 2, w / 2):
            tri = [bm.verts.new((x, -d / 2, z0)), bm.verts.new((x, d / 2, z0)), bm.verts.new((x, 0, z0 + rise))]
            bm.faces.new(tri if x > 0 else list(reversed(tri)))

    # --- output --------------------------------------------------------------------------------
    def finish(self, export=True):
        """Turn batches into objects (one material each), export FBX, return the root."""
        objs = []
        for key, b in self.batches.items():
            bm = b["bm"]
            if not bm.faces:
                bm.free()
                continue
            # every piece is built wound outward; recalculating would flip lone glass quads
            mesh = bpy.data.meshes.new(f"{self.name}_{key}")
            bm.to_mesh(mesh)
            bm.free()
            obj = bpy.data.objects.new(f"{self.name}_{key}", mesh)
            mesh.materials.append(style.material(f"{self.name}_{key}", b["color"], b["surface"]))
            for poly in mesh.polygons:
                poly.use_smooth = False
            self.coll.objects.link(obj)
            obj.parent = self.root
            if b["bevel"]:
                # merge the overlapping boxes first so the bevel only rounds outside edges
                style.polish(obj, width=b["bevel"], segments=2, angle=35)
            objs.append(obj)
        style.apply_modifiers(objs)
        report = []
        for obj in objs:
            tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
            report.append(f"{obj.name.split('_', 1)[1]} {tris}")
            if tris > 20000:
                print(f"  WARNING {obj.name}: {tris} tris, over Roblox's 20k MeshPart limit")
        print(f"  {self.name}: " + ", ".join(report))
        if export:
            style.export_fbx(self.coll, os.path.join("buildings", f"{self.name}.fbx"))
        return self.root
