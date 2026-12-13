"""Shared car builder: the pieces every road vehicle has, laid out like CarFactory.luau.

A car script calls dims() with its Config.Vehicles.Types sizes, start() to open the model, then
supplies its own side profiles (hull(), greenhouse()) and window layout (Glass), and finishes
with trim_and_lights(), interior(), wheels() and finish(). Conventions are in style.py.

v0.5 polished-stylised: the extruded profiles are cut into a grid and sculpted (corners rounded
in plan, roof and hood crowned, sides leaning in towards the top), then smooth-shaded with soft
bevels. Glass, door seams and trim strips are built flat and projected onto the sculpted body,
so they follow its curves.
"""

import importlib
import math
import os
import sys
from types import SimpleNamespace

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import style  # noqa: E402

importlib.reload(style)


def dims(width, height, length, cabin_height, ride_height, wheel_radius, cabin_length, cabin_offset):
    """Config sizes plus CarFactory's derived layout. cabin_length/offset are fractions of length."""
    d = SimpleNamespace(width=width, height=height, length=length, cabin_height=cabin_height,
                        wheel_radius=wheel_radius)
    d.hx, d.hz, d.hy = width / 2, height / 2, length / 2  # half extents (Blender X, Z, Y)
    d.cabin_length = length * cabin_length
    d.cabin_offset = length * cabin_offset  # towards the rear (+Y)
    d.cabin_front = d.cabin_offset - d.cabin_length / 2 - 0.25
    d.cabin_rear = d.cabin_offset + d.cabin_length / 2
    d.cabin_top = d.hz + cabin_height + 0.2  # roof included, as in CarFactory
    d.wheel_x = d.hx - 0.5
    d.wheel_y = d.hy - 2.6
    d.wheel_z = -d.hz - ride_height + wheel_radius
    return d


def start(d, name):
    style.reset_scene()
    d.name = name
    d.coll = style.collection(name)
    d.root = bpy.data.objects.new(name, None)
    d.root.empty_display_type = "ARROWS"
    d.coll.objects.link(d.root)

    def part(part_name, bm, mat, **kw):
        return style.object_from_bmesh(part_name, bm, mat, d.coll, parent=d.root, **kw)

    d.part = part
    d.paint = None
    return d


# ---- sculpting -----------------------------------------------------------------------------

def _grid(bm, step_y=0.4, step_x=0.45):
    """Cut the mesh with planes across Y and X so it has vertices to bend."""
    ys = [v.co.y for v in bm.verts]
    xs = [v.co.x for v in bm.verts]
    for axis, lo, hi, step in ((1, min(ys), max(ys), step_y), (0, min(xs), max(xs), step_x)):
        k = lo + step
        while k < hi - step * 0.5:
            co = [0, 0, 0]
            no = [0, 0, 0]
            co[axis], no[axis] = k, 1
            geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
            bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=no)
            k += step


def sculpt(bm, plan=0.1, crown=0.12, tumble=0.04, plan_start=0.7):
    """plan: how much the corners pull in at the ends (fraction of width); crown: how far the
    top domes up in the middle (studs); tumble: how much the sides lean in towards the top."""
    _grid(bm)
    vs = bm.verts
    z0, z1 = min(v.co.z for v in vs), max(v.co.z for v in vs)
    y0, y1 = min(v.co.y for v in vs), max(v.co.y for v in vs)
    hxw = max(abs(v.co.x) for v in vs)
    yc, hy = (y0 + y1) / 2, (y1 - y0) / 2
    for v in vs:
        h = (v.co.z - z0) / (z1 - z0)
        ty = abs(v.co.y - yc) / hy
        e = max(0.0, (ty - plan_start) / (1 - plan_start))
        v.co.x *= 1 - plan * e * e - tumble * h * h
        v.co.z += crown * h * h * (1 - (v.co.x / hxw) ** 2)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def project(obj, target, offset=0.04, subdivide=6):
    """Wrap a flat panel onto target's surface (evaluated, modifiers included), `offset` above it."""
    if subdivide:
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=subdivide, use_grid_fill=True)
        bm.to_mesh(obj.data)
        bm.free()
    deps = bpy.context.evaluated_depsgraph_get()
    bvh = BVHTree.FromObject(target.evaluated_get(deps), deps)
    # both objects share the root parent with identity transforms, so local spaces agree
    shift = target.matrix_world.inverted() @ obj.matrix_world
    back = shift.inverted()
    for v in obj.data.vertices:
        loc, normal, _, _ = bvh.find_nearest(shift @ v.co)
        if loc is not None:
            v.co = back @ (loc + normal * offset)
    obj.data.update()
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


def decal(d, name, target, side, y0, y1, z0, z1, mat, offset=0.02, color=None):
    """A strip lying on a body side (side=+1 left/+X, -1 right): door seams, skirts, stripes."""
    bm = bmesh.new()
    x = side * (d.hx + 2)
    pts = [(x, y0, z0), (x, y1, z0), (x, y1, z1), (x, y0, z1)]
    bm.faces.new([bm.verts.new(p) for p in (pts if side > 0 else list(reversed(pts)))])
    obj = d.part(name, bm, mat, color=color)
    return project(obj, target, offset, subdivide=8)


# ---- body ----------------------------------------------------------------------------------

def flare(d, bm, amount=0.28, reach=1.4):
    """Haunches: swell the body sides outward round each wheel arch."""
    r = d.wheel_radius + 0.3
    for v in bm.verts:
        f = 0.0
        for wy in (-d.wheel_y, d.wheel_y):
            dist = math.hypot(v.co.y - wy, v.co.z - d.wheel_z)
            f = max(f, max(0.0, 1 - max(0.0, dist - r) / reach))
        lower = max(0.0, min(1.0, (d.hz + 0.2 - v.co.z) / 0.8))
        v.co.x += math.copysign(amount * f * f * lower * min(1.0, abs(v.co.x) / d.hx), v.co.x)


def hull(d, profile, paint, plan=0.16, crown=0.2):
    """Lower body: side profile [(y, z), ...] extruded to full width, sculpted, arches cut."""
    d.paint = paint
    bm = sculpt(style.extrude_profile(profile, d.width), plan=plan, crown=crown, tumble=0.05)
    flare(d, bm)
    obj = d.part("Hull", bm, "Paint", color=paint)
    for i, y in enumerate((-d.wheel_y, d.wheel_y)):
        cutter = d.part(f"ArchCutter{i}",
                        style.cylinder_x(d.wheel_radius + 0.3, d.width + 2, (0, y, d.wheel_z), 24), "Trim")
        style.boolean_cut(obj, cutter)
    style.polish(obj, width=0.3, segments=4, angle=35)
    d.hull = obj
    return obj


def greenhouse(d, profile, paint, top_inset=1.2):
    """Cabin: side profile extruded to CarFactory's cabin width, roof narrowed by top_inset."""
    base_w = d.width - 0.5
    top_scale = (base_w - top_inset) / base_w
    bm = style.extrude_profile(profile, base_w)
    for v in bm.verts:
        if v.co.z > d.hz + 1:
            v.co.x *= top_scale
    sculpt(bm, plan=0.06, crown=0.2, tumble=0.09, plan_start=0.6)
    obj = d.part("Greenhouse", bm, "Paint", color=paint)
    style.polish(obj, width=0.2, segments=4, angle=35)
    d.greenhouse = obj
    d.gh_profile = profile
    d.gh_base_x, d.gh_top_x = base_w / 2, base_w / 2 * top_scale
    d.cabin_top = max(v.co.z for v in obj.data.vertices)
    return obj


def _lerp(a, b, t):
    return a + (b - a) * t


class Glass:
    """Window panes laid out on a greenhouse built from a 4-point profile
    [front-bottom, rear-bottom, rear-top, front-top], then wrapped onto its sculpted surface."""

    OUT = 0.04

    def __init__(self, d):
        self.d = d
        self.bm = bmesh.new()
        p = d.gh_profile
        self.z0, self.z1 = p[0][1], p[3][1]
        self.front_line = (p[0][0], p[3][0])
        self.rear_line = (p[1][0], p[2][0])

    def _t(self, z):
        return (z - self.z0) / (self.z1 - self.z0)

    def side_x(self, z):
        return _lerp(self.d.gh_base_x, self.d.gh_top_x, self._t(z)) + self.OUT

    def front_y(self, z):
        return _lerp(*self.front_line, self._t(z))

    def rear_y(self, z):
        return _lerp(*self.rear_line, self._t(z))

    def quad(self, points):
        self.bm.faces.new([self.bm.verts.new(p) for p in points])

    def end_panel(self, front, z_lo, z_hi, margin, x_lo=None):
        """Windshield (front=True) or rear window across the end face. x_lo splits it into a
        left and right pane with a centre bar of width 2 * x_lo."""
        y_of = self.front_y if front else self.rear_y
        push = -self.OUT if front else self.OUT
        xs_lo = self.side_x(z_lo) - self.OUT - margin
        xs_hi = self.side_x(z_hi) - self.OUT - margin
        spans = [(-1, 1)] if x_lo is None else [(-1, -x_lo), (x_lo, 1)]
        for a, b in spans:
            def x(s, xs):
                return xs * s if abs(s) == 1 else s
            pts = [
                (x(a, xs_lo), y_of(z_lo) + push, z_lo),
                (x(b, xs_lo), y_of(z_lo) + push, z_lo),
                (x(b, xs_hi), y_of(z_hi) + push, z_hi),
                (x(a, xs_hi), y_of(z_hi) + push, z_hi),
            ]
            # this order faces -Y (forward); the rear window has to face +Y
            self.quad(pts if front else list(reversed(pts)))

    def side_window(self, window):
        """window = [(y, z), ...] running front to back along the bottom edge, mirrored to both
        sides; wound to face outward (+X, then reversed for -X)."""
        for sx in (-1, 1):
            pts = [(sx * self.side_x(z), y, z) for y, z in window]
            self.quad(pts if sx > 0 else list(reversed(pts)))

    def build(self):
        # Every pane is wound outward above. Don't recalc normals: on lone quads it picks a side
        # at random, and Roblox doesn't draw the back of a face, so flipped panes vanish.
        obj = self.d.part("Windows", self.bm, "Glass")
        return project(obj, self.d.greenhouse, offset=0.035)


# ---- details -------------------------------------------------------------------------------

def _front_z(d):
    return d.hz - 0.7


def trim_and_lights(d):
    """Bumpers, grille, lamp housings, plates, mirrors, skirts and door details."""
    hx, hy, hz = d.hx, d.hy, d.hz
    part = d.part
    for part_name, y in (("BumperFront", -hy - 0.25), ("BumperRear", hy + 0.25)):
        bm = sculpt(style.box((d.width - 0.1, 0.9, 1.0), (0, y, -hz + 0.6)), plan=0.16, crown=0.0,
                    tumble=0.0, plan_start=0.0)
        # the plan rounding works along Y; bend the bumper ends round in X instead
        for v in bm.verts:
            e = max(0.0, (abs(v.co.x) - (hx - 1.2)) / 1.2)
            v.co.y -= math.copysign(0.45 * e * e, y)
        style.polish(part(part_name, bm, "Trim"), width=0.18, segments=3, angle=35)
        plate = part("Plate", style.box((2.0, 0.08, 0.6), (0, y + math.copysign(0.47, y), -hz + 0.65)), "Plate")
        style.polish(plate, width=0.04)

    # grille: a dark recess with chrome slats
    gz = _front_z(d)
    style.polish(part("Grille", style.box((3.0, 0.16, 0.75), (0, -hy - 0.03, gz)), "Trim"), width=0.08, segments=2)
    for k in range(3):
        slat = part("Slat", style.box((2.8, 0.08, 0.07), (0, -hy - 0.12, gz - 0.22 + k * 0.22)), "Chrome")
        style.polish(slat, width=0.02)

    for sx, side in ((1, "L"), (-1, "R")):  # facing -Y, the car's left is +X
        x = sx * (hx - 1.45)
        for y, kind in ((-hy, "Headlight"), (hy, "Taillight")):
            push = -0.06 if y < 0 else 0.06
            housing = part("LampHousing", style.box((1.75, 0.3, 0.68), (x, y + push * 0.5, gz)), "Trim")
            style.polish(housing, width=0.12, segments=2)
            lens = part(f"{kind}{side}", style.box((1.5, 0.3, 0.48), (x, y + push * 1.6, gz)), kind)
            style.polish(lens, width=0.1, segments=2)

    # mirrors at the base of the A-pillar
    my = d.cabin_front + 1.0
    for sx in (1, -1):
        stalk = part("MirrorStalk", style.box((0.5, 0.15, 0.12), (sx * (hx - 0.05), my + 0.1, hz + 0.45)), "Trim")
        style.polish(stalk, width=0.03)
        mirror = part("Mirror", style.box((0.35, 0.55, 0.42), (sx * (hx + 0.3), my, hz + 0.55)), "Paint",
                      color=d.paint)
        style.polish(mirror, width=0.12, segments=3)

    # dark side skirts between the arches, door seams and handles
    clear = d.wheel_y - d.wheel_radius - 0.45
    for sx in (1, -1):
        decal(d, "Skirt", d.hull, sx, -clear, clear, -hz - 0.05, -hz + 0.45, "Trim", offset=0.03)
        for y in (d.cabin_front + 0.35, d.cabin_offset, d.cabin_offset + 3.3):
            if y < clear:
                decal(d, "DoorSeam", d.hull, sx, y - 0.03, y + 0.03, -hz + 0.5, hz - 0.1, "Trim", offset=0.012)
        for y in (d.cabin_front + 1.6, d.cabin_offset + 1.2):
            if y < clear - 0.5:
                decal(d, "Handle", d.hull, sx, y - 0.3, y + 0.3, hz - 0.55, hz - 0.4, "Chrome", offset=0.06)


def interior(d, rear_bench=True):
    """Dark seats, dash and wheel, seen through the glass."""
    part, hz = d.part, d.hz
    dash = part("Dash", style.box((d.width - 1.6, 0.9, 0.5), (0, d.cabin_front + 1.6, hz + 0.3)), "Interior")
    style.polish(dash, width=0.15, segments=2)
    fy = d.cabin_front + 2.6
    for x in (1.3, -1.3):
        style.polish(part("Seat", style.box((1.6, 1.5, 0.5), (x, fy, hz + 0.05)), "Interior"), width=0.15, segments=2)
        back = part("SeatBack", style.box((1.5, 0.45, 1.7)), "Interior")
        back.location = (x, fy + 0.85, hz + 1.0)
        back.rotation_euler.x = math.radians(10)
        style.polish(back, width=0.15, segments=2)
    if rear_bench:
        ry = fy + 2.6
        style.polish(part("Bench", style.box((d.width - 1.6, 1.5, 0.5), (0, ry, hz + 0.05)), "Interior"),
                     width=0.15, segments=2)
        style.polish(part("BenchBack", style.box((d.width - 1.6, 0.45, 1.5), (0, ry + 0.85, hz + 0.95)), "Interior"),
                     width=0.15, segments=2)
    # steering wheel on the driver's side (Roblox left = Blender +X)
    hub = Vector((1.3, d.cabin_front + 2.1, hz + 0.95))
    u, v = Vector((1, 0, 0)), Vector((0, -math.sin(0.5), math.cos(0.5)))
    ring = [hub + (u * math.cos(a) + v * math.sin(a)) * 0.5 for a in (k / 16 * math.tau for k in range(17))]
    part("SteeringWheel", style.tube(ring, 0.06, 6), "Interior")


def wheels(d):
    """Tire per corner plus a spoked rim (the Hubcap), origins at the hub so both spin."""
    r = d.wheel_radius
    for fy, fname in ((-1, "F"), (1, "R")):
        for sx, sname in ((1, "L"), (-1, "R")):
            center = Vector((sx * d.wheel_x, fy * d.wheel_y, d.wheel_z))
            tire = d.part(f"Wheel{fname}{sname}", style.cylinder_x(r, 1.4, segments=28), "Tire")
            tire.location = center
            style.polish(tire, width=0.3, segments=3, angle=40)

            # cartoon hubcap on the outer face: a domed light dish with a fat lip, and a dark
            # centre cap with five lug nuts (HubcapNut). Their origin is the hub, like the tire's,
            # so all three steer and spin about the same point (roblox_export records it as each
            # part's pivot).
            out = sx  # outward along the axle

            def lathe(profile):
                rings = []
                for dx, rr in profile:
                    x = out * (0.7 + dx)
                    rings.append([(x, rr * r * math.cos(t), rr * r * math.sin(t)) for t in (k / 28 * math.tau for k in range(28))])
                if out < 0:
                    rings = [list(reversed(ring)) for ring in rings]
                return style.loft(rings)

            dish = lathe([(-0.06, 0.72), (0.07, 0.74), (0.17, 0.69), (0.2, 0.62), (0.14, 0.55), (0.13, 0.42),
                          (0.15, 0.36), (0.15, 0.30)])
            hub = d.part(f"Hubcap{fname}{sname}", dish, "Hubcap")
            hub.location = center
            cap = lathe([(0.1, 0.33), (0.22, 0.31), (0.29, 0.25), (0.33, 0.15), (0.345, 0.05), (0.35, 0.01)])
            mesh = bpy.data.meshes.new("nut")
            cap.to_mesh(mesh)
            cap.free()
            bm = bmesh.new()
            bm.from_mesh(mesh)
            bpy.data.meshes.remove(mesh)
            for k in range(5):
                t = k / 5 * math.tau + math.pi / 2
                c = Vector((out * (0.7 + 0.16), 0.47 * r * math.cos(t), 0.47 * r * math.sin(t)))
                bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.07 * r,
                                           matrix=Matrix.Translation(c) @ Matrix.Diagonal((0.8, 1, 1, 1)))
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            nut = d.part(f"HubcapNut{fname}{sname}", bm, "Trim")
            nut.location = center
            for obj in (hub, nut):
                for poly in obj.data.polygons:
                    poly.use_smooth = True


def finish(d, export_name):
    """Bake modifiers, merge every painted piece into one Body mesh and the small trim by
    material, then save the .blend, export FBX and (with PREVIEW_DIR set) render previews."""
    style.apply_modifiers([o for o in d.coll.objects if o.type == "MESH"])
    painted = [o for o in d.coll.objects if o.type == "MESH" and o.data.materials
               and o.data.materials[0].name == "Paint"]
    join(d.hull, [o for o in painted if o is not d.hull])
    d.hull.name = d.hull.data.name = "Body"
    keep = {o.name for o in d.coll.objects
            if o.name.startswith(("Body", "Windows", "Wheel", "Hubcap", "Headlight", "Taillight", "Siren"))}
    style.join_by_material(d.coll, keep=keep)

    blend = os.path.join(style.ART_DIR, f"{export_name.lower()}.blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend)
    fbx = style.export_fbx(d.coll, f"{export_name}.fbx")
    print("saved", blend, "and", fbx)
    for obj in d.coll.objects:
        if obj.type == "MESH":
            print(f"  {obj.name:14s} tris={sum(len(p.vertices) - 2 for p in obj.data.polygons)}")
    out = os.environ.get("PREVIEW_DIR")
    if out:
        L = d.length
        shots = {"front": (-L * 1.1, -L * 1.3, L * 0.45), "rear": (L * 1.0, L * 1.2, L * 0.4),
                 "side": (-L * 2.0, -0.5, L * 0.12)}
        print("rendered", style.preview_render(out, export_name.lower(), shots, look_at=(0, 0, 0.3),
                                               ground_z=d.wheel_z - d.wheel_radius, ground="tarmac", lens=38))


def join(target, others):
    if not others:
        return target
    bpy.ops.object.select_all(action="DESELECT")
    for obj in [target, *others]:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = target
    bpy.ops.object.join()
    return target
