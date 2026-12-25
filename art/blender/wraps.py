"""The body shop's patterned wraps (Slackwater, step 3): seven designs for each car, the boat and the plane.

A wrap is cut out of the vehicle's own painted skin: the skin's outer faces are copied, split finely where
a pattern's edge crosses them and clipped there, lifted a hair off the paint, and thinned out again where
they're flat. So it follows every curve, arch and window, and shares no plane with what's under it.
A pattern is a function of a point on the vehicle that's above zero where there's vinyl; a design has one
or two of them ("", "B"), each its own color.

Everything goes in one FBX, art/export/bundles/Wraps.fbx, one model called Wraps with its parts named
<Vehicle><Kind> and <Vehicle><Kind>B, for MeshImporter.adoptVehicles. Shared/Looks fits them.

    blender --background --python art/blender/wraps.py -- [export] [preview <folder>] [only Sedan,Van] [kinds Camo]
    ... -- only Sedan save <folder>    (one of these for each vehicle, side by side)
    ... -- join <folder> export
"""

import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector, noise
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402
import style  # noqa: E402
import vehicles  # noqa: E402

rgb = style.rgb
CARS = ("Sedan", "Van", "Kestrel", "Seraph", "Voltaic", "Boat", "Plane")
LIFT = 0.032
# (the boat's stripes stand 0.03 off its hull: a wrap runs under them, and again over the painted ones)
LIFTS = {"Boat": 0.018}
FINE = {"Boat": 0.32, "Plane": 0.42}


# ---- patterns ---------------------------------------------------------------------------------------
# p: the point (front -Y, up +Z), v: the vehicle's box, as .y0 .y1 .z0 .z1 .w (half width)

class Box:
    def __init__(self, points, name):
        self.name = name
        self.y0, self.y1 = min(p.y for p in points), max(p.y for p in points)
        self.z0, self.z1 = min(p.z for p in points), max(p.z for p in points)
        # (a plane's designs go by its fuselage, not its wings)
        self.w = 3.0 if name == "Plane" else max(abs(p.x) for p in points)
        self.long = self.y1 - self.y0
        # (how big a design's shapes are: a plane's are twice a car's)
        self.scale = {"Boat": 1.45, "Plane": 1.9, "Van": 1.12}.get(name, 1.0)


def n3(p, size, seed):
    return noise.noise(Vector((p.x / size + seed, p.y / size + seed * 1.7, p.z / size - seed)))


def camo(p, v):
    s = v.scale
    return n3(p, 2.3 * s, 4.2) + 0.35 * n3(p, 1.0 * s, 9.0) - 0.07


def camo_b(p, v):
    s = v.scale
    return min(n3(p, 2.0 * s, 31.0) + 0.35 * n3(p, 0.9 * s, 12.0) - 0.12, -camo(p, v) - 0.05)


BELT = {"Sedan": 1.52, "Van": 1.95, "Kestrel": 1.32, "Seraph": 1.36, "Voltaic": 1.2}


def tongues(p, v, reach, thin):
    """Flames licking back from the nose, along the hood and the sides but not up the cabin. How far each
    one reaches swings from tongue to tongue."""
    if p.z > BELT.get(v.name, 99) or (v.name == "Plane" and abs(p.x) > 3.4):
        return -0.3
    s = v.scale
    back = (p.y - v.y0) / v.long
    # (round the body: across the top, then down the side)
    edge = v.w * (0.8 if v.name not in ("Boat", "Plane") else 0.7)
    top = BELT.get(v.name, v.z0 + (v.z1 - v.z0) * 0.5) - 0.3
    around = abs(p.x) if abs(p.x) < edge else edge + max(top - p.z, 0)
    a = around / s / 0.98 + 0.22 * math.sin(p.y / s * 0.9) + 0.5
    k = math.floor(a)
    lick = abs((a - k) - 0.5) * 2  # 0 in the middle of a tongue, 1 between two
    far = reach * (0.7 + 0.3 * math.sin(k * 2.4 + 0.8))
    if back > far:
        return -0.3
    return (1 - max(back, 0) / far) ** 0.7 - lick * thin - 0.02


def flames(p, v):
    inner = flames_b(p, v)
    return min(tongues(p, v, 0.74, 0.86), -0.05 - inner)


def flames_b(p, v):
    return tongues(p, v, 0.4, 1.3)


def dazzle(p, v):
    """Ships' dazzle paint: bold bars that turn sharply from one panel to the next."""
    s = v.scale
    q = Vector((abs(p.x), p.y - v.y0, p.z)) / s
    panel = math.floor((q.y + 0.35 * q.z) / 3.4)
    lean = (0.9, -0.8, 0.25, -1.3, 1.2, -0.3)[panel % 6]
    wide = (1.5, 1.9, 1.25, 1.7)[panel % 4]
    u = ((q.y + lean * (q.z + 0.6 * q.x)) / wide) % 1.0
    return min(u, 0.54 - u) * wide


def drip(p, v):
    """Paint poured over the top, running down the sides in drips."""
    s = v.scale
    a = (p.y + (0.7 if p.x > 0 else 0)) / s
    k = math.floor(a / 0.82)
    u = (a / 0.82) % 1.0 - 0.5
    long = (0.2 + 0.8 * abs(math.sin(k * 12.9898 + (3 if p.x > 0 else 0)))) * s
    top = {"Van": 2.3, "Boat": 0.75, "Plane": 1.7}.get(v.name, 0.92 if v.name == "Sedan" else 0.7)
    if v.name == "Plane" and abs(p.x) > 3.4:
        return -0.3
    round_ = math.sqrt(max(0.0, 0.25 - u * u)) * 2
    edge = top - 0.16 - (long * 0.95 + 0.25) * max(0.0, round_ - 0.62) / 0.38 + 0.12 * (1 - round_)
    if v.name in ("Sedan", "Kestrel", "Seraph", "Voltaic", "Van") and abs(p.x) < v.w * 0.74:
        # (a hood dips lower than the doors: over it, only the nose and tail have an edge)
        end = min(p.y - v.y0, v.y1 - p.y)
        k = math.floor(p.x / 0.8)
        return p.z + 0.35 * abs(math.sin(k * 7.3)) * max(0.0, 1 - 9 * ((p.x / 0.8) % 1.0 - 0.5) ** 4 * 4) if end < 1.0 else 1.0
    return p.z - edge


def wave_line(y, s, phase, size):
    """A row of curling crests: a slow climb, then a steep fall."""
    u = (y / (3.1 * s) + phase) % 1.0
    return size * s * (u ** 1.8 if u < 0.86 else (1 - u) / 0.14 * 0.76)


def riptide(p, v):
    low = v.z0 + (v.z1 - v.z0) * {"Boat": 0.22, "Plane": 0.36, "Van": 0.3}.get(v.name, 0.33)
    if v.name == "Plane" and abs(p.x) > 3.4:
        return -0.3
    if abs(p.x) < v.w * 0.7 and v.name not in ("Boat", "Plane"):  # (across the nose and tail, not along the hood)
        return low - 0.1 + wave_line(p.x + 20, v.scale * 0.72, 0.0, 0.9) - p.z
    return low + wave_line(p.y, v.scale, 0.0, 1.25) - p.z


def riptide_b(p, v):
    if v.name == "Plane" and abs(p.x) > 3.4:
        return -0.3
    f = riptide(p, v)
    return min(-f - 0.09, f + 0.3 + 0.12 * math.sin(p.y * 2.1 / v.scale)) if f > -0.6 else -0.3


CELLS = {}


def shatter(p, v):
    """Cracked glass: the thin lines between scattered cells."""
    s = 2.1 * v.scale
    q = Vector((abs(p.x) + 0.3, p.y, p.z)) / s
    d, pts = noise.voronoi(q, distance_metric="DISTANCE", exponent=2.5)
    a, b = pts[0], pts[1]
    across = (q - (a + b) / 2).dot((b - a).normalized())
    return 0.075 * v.scale - abs(across) * s


def arm(y, base, h, turn, s, thick):
    """One arm: a tapering curve that climbs from `base`, sways and curls over at the top."""
    path = []
    curl = 0.78 * s
    for k in range(40):
        t = k / 39
        if t < 0.55:
            u = t / 0.55
            q = (y + turn * 0.7 * s * math.sin(u * math.pi), base + (h - curl) * u)
        else:
            u = (t - 0.55) / 0.45
            c = curl * (1 - 0.66 * u)
            a = u * math.tau * 1.05
            q = (y - turn * curl + turn * c * math.cos(a), base + h - curl + c * math.sin(a))
        path.append((q[0], q[1], thick * ((1 - t) ** 0.7 * 0.8 + 0.2)))
    return path


def arms(v):
    """The kraken's arms: along a side (y, z), and across the top from its edge (y, |x| from the edge in)."""
    if v.name in CELLS:
        return CELLS[v.name]
    s = v.scale
    base = v.z0 + (0.3 if v.name != "Plane" else 2.4)
    tall = {"Van": 6.4, "Boat": 4.2, "Plane": 5.0, "Sedan": 3.3}.get(v.name, 2.7)
    side, top = [], []
    for i in range(5):
        y = v.y0 + v.long * (0.14 + 0.18 * i)
        side.append(arm(y, base, tall * (0.8 + 0.2 * math.sin(i * 2.2 + 1.4)), 1 if i % 2 else -1, s, 0.5 * s))
    for i, at in enumerate((0.1, 0.24, 0.55, 0.86)):
        top.append(arm(v.y0 + v.long * at, -0.6, v.w * (0.98 - 0.1 * (i % 2)), 1 if i % 2 else -1, s, 0.5 * s))
    CELLS[v.name] = side, top
    return CELLS[v.name]


def near(paths, a, b):
    """How far inside the nearest arm (a, b) is, less the suckers down its middle."""
    best, sucker = -1.0, 1.0
    for path in paths:
        for i in range(len(path) - 1):
            (y0, z0, r0), (y1, z1, r1) = path[i], path[i + 1]
            dy, dz = y1 - y0, z1 - z0
            t = max(0.0, min(1.0, ((a - y0) * dy + (b - z0) * dz) / max(dy * dy + dz * dz, 1e-9)))
            best = max(best, r0 + (r1 - r0) * t - math.hypot(a - y0 - dy * t, b - z0 - dz * t))
        for i in range(3, 24, 3):
            y, z, r = path[i]
            sucker = min(sucker, math.hypot(a - y, b - z) - r * 0.4)
    return min(best, sucker)


def kraken(p, v):
    if v.name == "Plane" and abs(p.x) > 3.4:
        return -0.3
    side, top = arms(v)
    edge = v.w * 0.8
    if v.name in ("Boat", "Plane", "Van") or p.z < BELT.get(v.name, 99) - 0.32:
        f = near(side, p.y, p.z) if abs(p.x) > v.w * 0.5 else -0.3
        low = v.z0 + (0.55 if v.name != "Plane" else 2.6) + 0.18 * math.sin(p.y * 1.6 / v.scale)
        return max(f, low - p.z)
    return near(top, p.y, edge - abs(p.x))


# kind -> its layers: suffix, function, a color to preview it in
KINDS = {
    "Camo": (("", camo, rgb(52, 56, 64)), ("B", camo_b, rgb(150, 156, 164))),
    "Flames": (("", flames, rgb(238, 92, 36)), ("B", flames_b, rgb(255, 206, 70))),
    "Dazzle": (("", dazzle, rgb(28, 30, 36)),),
    "Drip": (("", drip, rgb(126, 232, 92)),),
    "Riptide": (("", riptide, rgb(24, 120, 140)), ("B", riptide_b, rgb(214, 244, 240))),
    "Shatter": (("", shatter, rgb(240, 240, 244)),),
    "Kraken": (("", kraken, rgb(26, 92, 92)),),
}


# ---- cutting them out ----------------------------------------------------------------------------------

def skin(root):
    """The vehicle's painted outside as triangles: [(three points, three normals)], and its box."""
    # (what lies over the paint, and so over a wrap)
    over = {"Boat": ("Trim",), "Plane": ("Trim",)}.get(root.name, ())
    names = {"Boat": ("Body", "Hull"), "Plane": ("Body", "Fuselage")}.get(root.name, ("Body",))
    sources = [bpy.data.objects[f"{root.name}_{n}"] for n in names + over]
    whole = bmesh.new()
    faces = []
    for obj in sources:
        me = obj.data
        me.calc_loop_triangles()
        at = [obj.matrix_world @ x.co for x in me.vertices]
        turn = obj.matrix_world.to_3x3()
        corner = me.corner_normals
        for t in me.loop_triangles:
            pts = [at[i] for i in t.vertices]
            n = (pts[1] - pts[0]).cross(pts[2] - pts[0])
            if n.length < 1e-6:
                continue
            vs = [whole.verts.new(p) for p in pts]
            whole.faces.new(vs)
            if obj.name.split("_")[1] in over:
                continue
            faces.append((pts, [(turn @ corner[i].vector).normalized() for i in t.loops], n.normalized()))
    whole.normal_update()
    tree = BVHTree.FromBMesh(whole)
    whole.free()
    kept = []
    for pts, ns, n in faces:
        if n.z < -0.45:
            continue
        mid = sum(pts, Vector()) / 3
        found = tree.ray_cast(mid + n * 0.004, n)[0]
        # (under a stripe is still outside: see LIFTS)
        if found is None or (found - mid).length > 30 or (over and (found - mid).length < 0.15):
            kept.append((pts, ns))
    return kept, Box([p for pts, _ in kept for p in pts], root.name), tree


def split(tri, fn, fine, out, most):
    """Halves a triangle's longest side until it's small or the pattern's edge is nowhere near it."""
    stack = [tri]
    while stack:
        pts, ns = stack.pop()
        sides = [(pts[i] - pts[(i + 1) % 3]).length for i in range(3)]
        long = max(sides)
        if long > fine:
            vals = [fn(p) for p in pts]
            mids = [fn((pts[i] + pts[(i + 1) % 3]) / 2) for i in range(3)] + [fn(sum(pts, Vector()) / 3)]
            crossed = min(vals + mids) < 0 < max(vals + mids)
            if crossed or long > most:
                i = sides.index(long)
                j, k = (i + 1) % 3, (i + 2) % 3
                m, mn = (pts[i] + pts[j]) / 2, (ns[i] + ns[j]).normalized()
                stack.append(([pts[i], m, pts[k]], [ns[i], mn, ns[k]]))
                stack.append(([m, pts[j], pts[k]], [mn, ns[j], ns[k]]))
                continue
        out.append((pts, ns))


def sunk(bm, tree):
    """The share of a wrap that dips under the paint, by area."""
    low = whole = 0.0
    for f in bm.faces:
        a = f.calc_area()
        whole += a
        spots = [f.calc_center_median()] + [(e.verts[0].co + e.verts[1].co) / 2 for e in f.edges]
        if any((s - tree.find_nearest(s)[0]).dot(f.normal) < 0.004 for s in spots):
            low += a
    return low / max(whole, 1e-6)


def cut(faces, box, fn, fine, lift):
    small = []
    memo = {}

    def value(p):
        key = (round(p.x, 4), round(p.y, 4), round(p.z, 4))
        if key not in memo:
            memo[key] = fn(p, box)
        return memo[key]

    for tri in faces:
        split(tri, value, fine, small, fine * 5)
    bm = bmesh.new()
    seen = {}

    def vert(p, n):
        key = (round(p.x, 3), round(p.y, 3), round(p.z, 3))
        if key not in seen:
            seen[key] = bm.verts.new(p + n * lift)
        return seen[key]

    for pts, ns in small:
        vals = [value(p) for p in pts]
        if max(vals) <= 0:
            continue
        poly = []
        for i in range(3):
            j = (i + 1) % 3
            if vals[i] > 0:
                poly.append((pts[i], ns[i]))
            if (vals[i] > 0) != (vals[j] > 0):
                t = vals[i] / (vals[i] - vals[j])
                # (to where it really crosses, not where a straight line would)
                lo, hi = (pts[i], pts[j]) if vals[i] > 0 else (pts[j], pts[i])
                a, b = 0.0, 1.0
                for _ in range(7):
                    m = (a + b) / 2
                    if value(lo.lerp(hi, m)) > 0:
                        a = m
                    else:
                        b = m
                t = a if vals[i] > 0 else 1 - a
                poly.append((pts[i].lerp(pts[j], t), ns[i].lerp(ns[j], t).normalized()))
        vs = []
        for p, n in poly:
            w = vert(p, n)
            if w not in vs:
                vs.append(w)
        if len(vs) >= 3:
            try:
                bm.faces.new(vs)
            except ValueError:
                pass
    # crumbs, then everything that's flat enough
    left = set(bm.faces)
    while left:
        island, edge = set(), [left.pop()]
        while edge:
            f = edge.pop()
            island.add(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g in left:
                        left.discard(g)
                        edge.append(g)
        if sum(f.calc_area() for f in island) < 0.12:
            bmesh.ops.delete(bm, geom=list(island), context="FACES")
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(0.7), use_dissolve_boundaries=False, verts=bm.verts, edges=bm.edges)
    # (straighten the edges: points that barely turn go)
    dull = []
    for w in bm.verts:
        rim = [e for e in w.link_edges if e.is_boundary]
        if len(w.link_edges) == 2 and len(rim) == 2:
            a, b = (e.other_vert(w).co - w.co for e in rim)
            if a.length > 1e-6 and b.length > 1e-6 and a.angle(b) > math.radians(172):
                dull.append(w)
    bmesh.ops.dissolve_verts(bm, verts=dull)
    bmesh.ops.triangulate(bm, faces=bm.faces, quad_method="BEAUTY", ngon_method="BEAUTY")
    bmesh.ops.dissolve_degenerate(bm, dist=0.002, edges=bm.edges)
    bm.normal_update()
    return bm


def build(only, kinds):
    coll = style.collection("Wraps")
    root = bpy.data.objects.new("Wraps", None)
    coll.objects.link(root)
    for name in only:
        source = vehicles.BUILDERS[name]()
        bpy.context.view_layer.update()
        faces, box, tree = skin(source)
        fine, lift = FINE.get(name, 0.24), LIFTS.get(name, LIFT)
        for kind in kinds:
            for suffix, fn, color in KINDS[kind]:
                bm = cut(faces, box, fn, fine, lift if not suffix else lift * 1.05)
                under = sunk(bm, tree)
                key = f"Wrap{kind}{suffix}"
                style.SURFACES[key] = style.SURFACES["Livery"]
                obj = style.object_from_bmesh(f"Wraps_{name}{kind}{suffix}", bm, key, coll, parent=root, color=color)
                for poly in obj.data.polygons:
                    poly.use_smooth = True
                vehicles.c.sharpen(obj, 38)
                print("WRAP", name, kind + suffix, len(obj.data.polygons), "tris", f"{under:.1%} sunk")
    return root


def previews(root, only, kinds, out, shots):
    views = {"front": (-14, 7, -19), "side": (-26, 4, 0), "rear": (15, 8, 19), "top": (-9, 16, -9)}
    if bpy.data.objects.get("KitSun"):
        bpy.data.objects["KitSun"].data.energy = 2.2
    for name in only:
        for o in bpy.data.objects:
            if o.type == "MESH" and "_" in o.name:
                o.hide_render = not (o.name.startswith(name + "_") and "Livery" not in o.name and "AeroWing" not in o.name)
        for kind in kinds:
            worn = [f"Wraps_{name}{kind}{s}" for s, _, _ in KINDS[kind]]
            for w in worn:
                bpy.data.objects[w].hide_render = False
            for shot in shots:
                far = {"Van": 1.2, "Boat": 1.5, "Plane": 2.1}.get(name, 1.0)
                kit.shoot(out, f"{name}_{kind}_{shot}", tuple(x * far for x in views[shot]), (0, 0.6, 0), lens=48, size=(760, 440))
            for w in worn:
                bpy.data.objects[w].hide_render = True
    for o in bpy.data.objects:
        o.hide_render = False


def export(root):
    bpy.ops.object.select_all(action="DESELECT")
    for o in root.children:
        o.select_set(True)
    folder = os.path.join(style.EXPORT_DIR, "bundles")
    path = os.path.join(folder, "Wraps.fbx")
    bpy.ops.export_scene.fbx(filepath=path, use_selection=True, object_types={"MESH"}, apply_unit_scale=True,
                             apply_scale_options="FBX_SCALE_ALL", axis_forward="Z", axis_up="Y",
                             mesh_smooth_type="FACE", use_mesh_modifiers=True, bake_space_transform=True)
    with open(os.path.join(folder, "Wraps.json"), "w") as f:
        json.dump([vehicles.manifest(root)], f, separators=(",", ":"))
    print(f"Wraps.fbx: {len(root.children)} parts, {os.path.getsize(path) // 1024} KB")


def save(root, path):
    """Just the wraps, for `join`: each vehicle can be made in a Blender of its own, all at once."""
    bpy.data.libraries.write(path, {root, *root.children}, fake_user=True)


def join(folder, names):
    coll = style.collection("Wraps")
    root = bpy.data.objects.new("All", None)
    coll.objects.link(root)
    for name in names:
        with bpy.data.libraries.load(os.path.join(folder, f"{name}.blend")) as (have, want):
            want.objects = [n for n in have.objects if n.startswith("Wraps_")]
        for o in want.objects:
            coll.objects.link(o)
            o.parent = root
    for o in list(bpy.data.objects):
        if o.type == "EMPTY" and o is not root:
            bpy.data.objects.remove(o)
    root.name = "Wraps"
    return root


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []

    def given(word, usual):
        return args[args.index(word) + 1].split(",") if word in args else usual

    only, kinds = given("only", list(CARS)), given("kinds", list(KINDS))
    style.reset_scene()
    root = join(args[args.index("join") + 1], only) if "join" in args else build(only, kinds)
    if "save" in args:
        save(root, os.path.join(args[args.index("save") + 1], f"{only[0]}.blend"))
    if "preview" in args:
        previews(root, only, kinds, args[args.index("preview") + 1], given("shots", ["front"]))
    if "export" in args:
        export(root)


if __name__ == "__main__":
    main()
