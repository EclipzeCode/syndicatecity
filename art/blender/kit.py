"""A small modeling kit for the docks and Joule Junction sets (docks.py, joule.py).

Everything is given in Roblox studs and axes, so a model can be laid out with the same numbers the
map scripts use: x, y up, z, with the front toward -Z and the origin on the ground. `box` takes the
middle of the underside, like the scripts' own helpers.

Geometry goes into named batches, one color each; every batch becomes one MeshPart. A batch called
Body is the one the map may tint. `bundle` writes several models to one FBX (one upload), and a
small manifest with what MeshImporter needs to know about each part.
"""

import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import roblox_export  # noqa: E402
import style  # noqa: E402

rgb = style.rgb


def mix(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


WHITE = rgb(240, 242, 246)
DARK = rgb(46, 50, 58)
BLACK = rgb(34, 34, 38)
STEEL = rgb(142, 152, 162)
YELLOW = rgb(240, 180, 40)
WOOD = rgb(150, 108, 74)
TRUNK = rgb(112, 82, 60)
GLASS = rgb(54, 74, 98)
RED = rgb(198, 74, 64)
GOLD = rgb(226, 182, 84)
MARBLE = rgb(238, 234, 224)
NAVY = rgb(30, 40, 68)
HEDGE = rgb(66, 122, 70)

# the six faces of a block given as bottom ring 0-3, top ring 4-7
HEX = [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]


def turn_y(deg):
    """Roblox's CFrame.Angles(0, deg, 0)."""
    return Matrix.Rotation(math.radians(deg), 4, "Y")


def turn_x(deg):
    return Matrix.Rotation(math.radians(deg), 4, "X")


def turn_z(deg):
    return Matrix.Rotation(math.radians(deg), 4, "Z")


def move(x, y, z):
    return Matrix.Translation((x, y, z))


TO_BLENDER = Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


class Model:
    def __init__(self, name):
        self.name = name
        self.batches = {}
        self.stack = [Matrix.Identity(4)]

    # --- batches and frames ---------------------------------------------------------------------
    def mat(self, key, color, surface="Wall", bevel=0.0, angle=35):
        self.batches[key] = {"bm": bmesh.new(), "color": color, "surface": surface, "bevel": bevel, "angle": angle}
        return key

    def at(self, matrix):
        """`with m.at(move(..) @ turn_y(..)):` draws in a frame of its own."""
        model = self

        class Frame:
            def __enter__(self):
                model.stack.append(model.stack[-1] @ matrix)

            def __exit__(self, *_):
                model.stack.pop()

        return Frame()

    def add(self, key, points, faces, closed=True):
        bm = self.batches[key]["bm"]
        m = self.stack[-1]
        vs = [bm.verts.new(TO_BLENDER @ (m @ Vector(p))) for p in points]
        fs = [bm.faces.new([vs[i] for i in f]) for f in faces]
        if closed:
            bmesh.ops.recalc_face_normals(bm, faces=fs)

    # --- solids ---------------------------------------------------------------------------------
    def hexa(self, key, points):
        """A block from its eight corners: one ring of four, then the ring across from it."""
        self.add(key, points, HEX)

    def slab(self, key, quad, thick):
        """A four-cornered plate, `thick` deep along its own normal (both ways)."""
        q = [Vector(p) for p in quad]
        n = (q[1] - q[0]).cross(q[2] - q[0]).normalized() * thick / 2
        self.add(key, [p - n for p in q] + [p + n for p in q], HEX)

    def box(self, key, at, size, turn=None, taper=1.0):
        """`taper` scales the top."""
        (x, y, z), (w, h, d) = at, size
        pts = []
        for level, k in ((0, 1.0), (h, taper)):
            for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                p = Vector((sx * w / 2 * k, level, sz * d / 2 * k))
                if turn:
                    p = turn @ p
                pts.append((x + p.x, y + p.y, z + p.z))
        self.add(key, pts, HEX)

    def beam(self, key, a, b, w, h=None):
        """A square bar from a to b."""
        a, b, h = Vector(a), Vector(b), h or w
        d = (b - a).normalized()
        side = d.cross(Vector((0, 1, 0)))
        side = Vector((1, 0, 0)) if side.length < 1e-3 else side.normalized()
        up = side.cross(d)
        self.add(key, [c + side * sx * w / 2 + up * sy * h / 2 for c in (a, b) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))], HEX)

    def cyl(self, key, a, b, r, r2=None, seg=16):
        """A cylinder (or cone) from a to b."""
        a, b = Vector(a), Vector(b)
        d = (b - a).normalized()
        u = d.orthogonal().normalized()
        v = d.cross(u)
        r2 = r if r2 is None else r2
        turn = [math.tau * (i + 0.5) / seg for i in range(seg)]
        pts = [c + (u * math.cos(t) + v * math.sin(t)) * rad for c, rad in ((a, r), (b, max(r2, 0.001))) for t in turn]
        faces = [tuple(range(seg)), tuple(range(seg, 2 * seg))]
        faces += [(i, (i + 1) % seg, seg + (i + 1) % seg, seg + i) for i in range(seg)]
        self.add(key, pts, faces)

    def prism(self, key, plan, lo, hi, axis="y"):
        """A flat outline pushed along an axis: (x, z) for y, (z, y) for x, (x, y) for z."""

        def p(u, v, w):
            return {"y": (u, w, v), "x": (w, v, u), "z": (u, v, w)}[axis]

        n = len(plan)
        pts = [p(u, v, lo) for u, v in plan] + [p(u, v, hi) for u, v in plan]
        self.add(key, pts, [tuple(range(n)), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)])

    def lathe(self, key, at, profile, seg=20, closed=True, flute=0.0):
        """A (radius, y) outline turned round an upright axis; `flute` grooves every other step."""
        n = len(profile)
        pts = []
        for r, y in profile:
            for i in range(seg):
                a = math.tau * (i + 0.5) / seg
                q = max(r - (flute if i % 2 else 0), 0.001)
                pts.append((at[0] + q * math.cos(a), at[1] + y, at[2] + q * math.sin(a)))
        faces = [(k * seg + i, k * seg + (i + 1) % seg, (k + 1) * seg + (i + 1) % seg, (k + 1) * seg + i) for k in range(n - 1) for i in range(seg)]
        if closed:
            faces += [tuple(range(seg)), tuple(range((n - 1) * seg, n * seg))]
        self.add(key, pts, faces)

    def loft(self, key, rings, caps=True):
        """Skins a list of closed rings, all the same length."""
        n = len(rings[0])
        pts = [p for r in rings for p in r]
        faces = [(k * n + i, k * n + (i + 1) % n, (k + 1) * n + (i + 1) % n, (k + 1) * n + i) for k in range(len(rings) - 1) for i in range(n)]
        if caps:
            faces += [tuple(range(n)), tuple(range((len(rings) - 1) * n, len(rings) * n))]
        self.add(key, pts, faces)

    def tube(self, key, path, r, seg=8, loop=False):
        path = [Vector(p) for p in path]
        n = len(path)
        rings = []
        for i, p in enumerate(path):
            before = path[(i - 1) % n] if loop or i > 0 else p
            after = path[(i + 1) % n] if loop or i < n - 1 else p
            d = (after - before).normalized()
            side = d.cross(Vector((0, 1, 0)))
            side = Vector((1, 0, 0)) if side.length < 1e-3 else side.normalized()
            up = side.cross(d)
            rings.append([p + (side * math.cos(t) + up * math.sin(t)) * r for t in (math.tau * k / seg for k in range(seg))])
        if loop:
            rings.append(rings[0])
        self.loft(key, rings, caps=not loop)

    def wheel(self, at, r, width, hub="Hub", tire="Tire", seg=18):
        """A tire on an axle along x, with a hub on both faces."""
        x, y, z = at
        w = width / 2
        self.cyl(tire, (x - w, y, z), (x + w, y, z), r, seg=seg)
        self.cyl(hub, (x - w - 0.08, y, z), (x + w + 0.08, y, z), r * 0.56, seg=12)
        self.cyl(tire, (x - w - 0.14, y, z), (x + w + 0.14, y, z), r * 0.2, seg=8)

    def window(self, x, y, w, h, frame="Trim", glass="Windows", bars=1, sill=True, z=0.0, arch=False, cross=True):
        """A framed window on a wall that faces -Z at `z`; y is its foot."""
        f = 0.32
        if arch:
            n, r = 8, w / 2
            curve = [(x + r * math.cos(math.pi * i / n), y + h - r + r * math.sin(math.pi * i / n)) for i in range(n + 1)]
            self.prism(glass, [(x - r, y), (x + r, y)] + curve, z - 0.12, z + 0.1, "z")
            for a, b in zip(curve, curve[1:]):
                self.beam(frame, (*a, z - 0.15), (*b, z - 0.15), 0.5, f)
            tall = h - r
        else:
            self.box(glass, (x, y, z - 0.01), (w, h, 0.22))
            self.box(frame, (x, y + h - f / 2, z - 0.15), (w + f, f, 0.5))
            tall = h
        for s in (-1, 1):
            self.box(frame, (x + s * w / 2, y, z - 0.15), (f, tall, 0.5))
        for i in range(bars):
            self.box(frame, (x - w / 2 + (i + 1) * w / (bars + 1), y, z - 0.1), (0.2, tall, 0.34))
        if cross:
            self.box(frame, (x, y + tall * 0.62, z - 0.1), (w, 0.2, 0.34))
        if sill:
            self.box(frame, (x, y - 0.35, z - 0.35), (w + 1, 0.4, 0.9))

    # --- output ---------------------------------------------------------------------------------
    def finish(self):
        coll = style.collection(self.name)
        root = bpy.data.objects.new(self.name, None)
        coll.objects.link(root)
        objs = []
        for key, b in self.batches.items():
            bm = b["bm"]
            if not bm.faces:
                bm.free()
                continue
            mesh = bpy.data.meshes.new(f"{self.name}_{key}")
            bm.to_mesh(mesh)
            bm.free()
            obj = bpy.data.objects.new(f"{self.name}_{key}", mesh)
            mesh.materials.append(style.material(f"{self.name}_{key}", b["color"], b["surface"]))
            coll.objects.link(obj)
            obj.parent = root
            if b["bevel"]:
                style.polish(obj, width=b["bevel"], segments=2, angle=b["angle"])
            else:
                for poly in mesh.polygons:
                    poly.use_smooth = True
                mesh.set_sharp_from_angle(angle=math.radians(b["angle"]))
            objs.append(obj)
        style.apply_modifiers(objs)
        total = 0
        for obj in objs:
            tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
            total += tris
            if tris > 19900:
                print(f"  WARNING {obj.name}: {tris} tris, over Roblox's 20k MeshPart limit")
        print(f"  {self.name}: {len(objs)} parts, {total} tris")
        return root


def manifest(root):
    """What MeshImporter needs about each part: name, color, kind, middle and size."""
    roblox_export.dump(root, root.name)
    path = os.path.join(roblox_export.OUT_DIR, f"{root.name}.json")
    with open(path) as f:
        data = json.load(f)
    os.remove(path)  # the geometry is in the FBX; the manifest is all the importer reads
    parts = []
    for p in data["parts"]:
        pos = p["positions"]
        size = [round(2 * max(pos[i::3]), 3) for i in range(3)]
        parts.append({"name": p["name"], "color": p["color"], "kind": p["kind"], "center": p["center"], "size": size})
    return {"name": root.name, "parts": parts}


def bundle(roots, filename):
    """Every model in one FBX, and their manifests in one JSON beside it."""
    bpy.ops.object.select_all(action="DESELECT")
    for root in roots:
        for o in root.children:
            o.select_set(True)
    folder = os.path.join(style.EXPORT_DIR, "bundles")
    os.makedirs(folder, exist_ok=True)
    path = os.path.join(folder, f"{filename}.fbx")
    bpy.ops.export_scene.fbx(filepath=path, use_selection=True, object_types={"MESH"}, apply_unit_scale=True,
                             apply_scale_options="FBX_SCALE_ALL", axis_forward="Z", axis_up="Y", mesh_smooth_type="FACE",
                             use_mesh_modifiers=True, bake_space_transform=True)
    with open(os.path.join(folder, f"{filename}.json"), "w") as f:
        json.dump([manifest(r) for r in roots], f, separators=(",", ":"))
    print(f"{filename}: {len(roots)} models, {os.path.getsize(path) // 1024} KB")


def shoot(out, name, at, to, lens=40, size=(1600, 800)):
    """One still; `at` and `to` in Roblox axes."""
    scene = bpy.context.scene
    if not bpy.data.objects.get("KitSun"):
        sun = bpy.data.objects.new("KitSun", bpy.data.lights.new("KitSun", "SUN"))
        sun.data.energy = 3.4
        sun.rotation_euler = (0.75, 0.2, 0.7)
        cam = bpy.data.objects.new("KitCam", bpy.data.cameras.new("KitCam"))
        cam.data.clip_end = 5000
        ground = bpy.data.objects.new("KitGround", bpy.data.meshes.new("KitGround"))
        bm = bmesh.new()
        bmesh.ops.create_grid(bm, size=2500)
        bm.to_mesh(ground.data)
        bm.free()
        ground.location.z = -0.05
        ground.data.materials.append(style.material("KitGround", rgb(196, 188, 172), "Concrete"))
        for o in (sun, cam, ground):
            scene.collection.objects.link(o)
        world = bpy.data.worlds.new("KitWorld")
        world.use_nodes = True
        bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
        bg.inputs[0].default_value = (0.5, 0.66, 0.88, 1)
        scene.world = world
        scene.camera = cam
        scene.view_settings.view_transform = "Standard"
        for engine in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
            try:
                scene.render.engine = engine
            except TypeError:
                pass
    cam = scene.camera
    a, b = TO_BLENDER @ Vector(at), TO_BLENDER @ Vector(to)
    cam.location = a
    cam.rotation_euler = (b - a).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = lens
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.filepath = os.path.join(out, f"{name}.png")
    bpy.ops.render.render(write_still=True)


def place(root, x, y, z, yaw=0):
    """Stands a finished model somewhere for a preview (Roblox axes)."""
    root.matrix_world = TO_BLENDER @ move(x, y, z) @ turn_y(yaw) @ TO_BLENDER.inverted()


def reset(roots):
    for r in roots:
        r.matrix_world = Matrix.Identity(4)
    bpy.context.view_layer.update()
