"""Shared Blender style for Smuggling Game assets.

Every asset script imports this module so models share one look and one set of conventions:

- Units: 1 Blender unit = 1 Roblox stud. Sizes come straight from src/shared/Config.luau.
- Axes: Blender +Z is up and -Y is the front of a vehicle, so the vehicle's left is +X. Export
  turns the model 180 degrees about up: Blender -Y becomes Roblox -Z (LookVector, where
  CarFactory puts the headlights) and Blender +X becomes Roblox -X (CarFactory's left side).
  Name sides by the vehicle's own left/right (L = +X), never by the Blender axis.
- Origin: a vehicle's origin is the center of its v0.1 Chassis part, so meshes line up with the
  chassis CFrame when welded in Roblox.
- One material per object. Roblox imports each object as one MeshPart and colors it with
  MeshPart.Color, so splitting by material keeps every piece tintable (car paint included).
- Look: flat colors from src/shared/Palette.luau, low poly, small bevels, flat shading.

Run an asset script from Blender's Text Editor or with:
    blender --background --python art/blender/sedan.py
"""

import os

import bmesh
import bpy
from mathutils import Vector

ART_DIR = os.path.dirname(os.path.abspath(__file__))
EXPORT_DIR = os.path.join(os.path.dirname(ART_DIR), "export")


def rgb(r, g, b):
    return (r / 255, g / 255, b / 255)


# Mirrors src/shared/Palette.luau (plus the vehicle trims from CarFactory.luau).
PALETTE = {
    "Asphalt": rgb(62, 64, 72),
    "Sidewalk": rgb(200, 194, 182),
    "Grass": rgb(112, 164, 82),
    "Wood": rgb(150, 108, 74),
    "Glass": rgb(54, 62, 76),
    "Roof": rgb(92, 92, 100),
    "PoliceWhite": rgb(240, 242, 246),
    "PoliceNavy": rgb(36, 56, 108),
    "SirenRed": rgb(255, 60, 60),
    "SirenBlue": rgb(60, 120, 255),
    "Tire": rgb(34, 34, 38),
    "Trim": rgb(70, 72, 80),
    "Hubcap": rgb(196, 198, 204),
    "Headlight": rgb(255, 244, 214),
    "Taillight": rgb(220, 40, 40),
    # v0.5 polished-stylized additions
    "HullWhite": rgb(240, 238, 230),
    "Teak": rgb(176, 124, 78),
    "Vinyl": rgb(236, 230, 214),
    "Chrome": rgb(205, 210, 216),
    "Engine": rgb(40, 42, 48),
    "NavRed": rgb(230, 40, 40),
    "NavGreen": rgb(40, 210, 90),
    "Interior": rgb(46, 46, 54),
    "Plate": rgb(236, 236, 226),
}

CAR_COLORS = [
    rgb(214, 70, 62),
    rgb(60, 120, 200),
    rgb(240, 180, 50),
    rgb(90, 170, 110),
    rgb(170, 90, 180),
    rgb(240, 240, 236),
]

# name: (roughness, metallic, emission strength)
SURFACES = {
    "Paint": (0.35, 0.0, 0.0),
    "Glass": (0.1, 0.0, 0.0),
    "Tire": (0.9, 0.0, 0.0),
    "Trim": (0.6, 0.0, 0.0),
    "Hubcap": (0.3, 0.6, 0.0),
    "Headlight": (0.3, 0.0, 2.0),
    "Taillight": (0.3, 0.0, 2.0),
    "PoliceNavy": (0.35, 0.0, 0.0),
    "Wall": (0.8, 0.0, 0.0),
    "Concrete": (0.85, 0.0, 0.0),
    "Roof": (0.9, 0.0, 0.0),
    "Frame": (0.5, 0.0, 0.0),
    "Accent": (0.7, 0.0, 0.0),
    "Metal": (0.45, 0.3, 0.0),
    # sirens stay unlit here; EffectsController lights them in game
    "SirenRed": (0.2, 0.0, 0.0),
    "SirenBlue": (0.2, 0.0, 0.0),
    "HullWhite": (0.25, 0.0, 0.0),
    "Teak": (0.7, 0.0, 0.0),
    "Vinyl": (0.55, 0.0, 0.0),
    "Chrome": (0.2, 0.9, 0.0),
    "Engine": (0.4, 0.1, 0.0),
    "NavRed": (0.3, 0.0, 2.0),
    "NavGreen": (0.3, 0.0, 2.0),
    "Interior": (0.8, 0.0, 0.0),
    "Plate": (0.5, 0.0, 0.0),
    # v0.11 coach.py
    "Dark": (0.7, 0.0, 0.0),
    "Seats": (0.7, 0.0, 0.0),
    "Livery": (0.35, 0.0, 0.0),
}

BEVEL = 0.12  # studs; keeps silhouettes soft without adding many faces


def _srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def material(name, color=None, surface=None):
    """Return the material `name`, colored from PALETTE (or `color`) with the SURFACES finish
    of `surface` (default: `name`)."""
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
    color = color or PALETTE.get(name, (1, 1, 1))
    rough, metal, emit = SURFACES.get(surface or name, (0.5, 0.0, 0.0))
    linear = tuple(_srgb_to_linear(c) for c in color) + (1.0,)
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = linear
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emit > 0:
        bsdf.inputs["Emission Color"].default_value = linear
        bsdf.inputs["Emission Strength"].default_value = emit
    mat.diffuse_color = linear  # viewport solid mode
    return mat


def reset_scene():
    if bpy.context.object and bpy.context.object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for block in (bpy.data.meshes, bpy.data.materials, bpy.data.cameras, bpy.data.lights):
        for item in list(block):
            if item.users == 0:
                block.remove(item)
    for coll in list(bpy.data.collections):
        bpy.data.collections.remove(coll)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0


def collection(name):
    coll = bpy.data.collections.get(name) or bpy.data.collections.new(name)
    if coll.name not in bpy.context.scene.collection.children:
        bpy.context.scene.collection.children.link(coll)
    return coll


def object_from_bmesh(name, bm, mat_name, coll, parent=None, color=None):
    mesh = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.data.materials.append(material(mat_name, color))
    coll.objects.link(obj)
    if parent is not None:
        obj.parent = parent
    for poly in mesh.polygons:
        poly.use_smooth = False
    return obj


def extrude_profile(profile, width, x=0.0):
    """Side profile [(y, z), ...] (counter-clockwise seen from +X) extruded across X."""
    bm = bmesh.new()
    left = [bm.verts.new((x - width / 2, y, z)) for y, z in profile]
    right = [bm.verts.new((x + width / 2, y, z)) for y, z in profile]
    n = len(profile)
    bm.faces.new(list(reversed(left)))
    bm.faces.new(right)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((left[i], left[j], right[j], right[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def box(size, center=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2])) + Vector(center)
    return bm


def cylinder_x(radius, width, center=(0, 0, 0), segments=12):
    """Cylinder whose axis runs along X (wheels)."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segments, radius1=radius, radius2=radius, depth=width)
    # (x, y, z) -> (z, x, y) is a rotation, so create_cone's outward winding survives. Don't
    # recalc normals here: it guesses inside-out for short, wide cylinders like tires.
    for v in bm.verts:
        v.co = Vector((v.co.z, v.co.x, v.co.y)) + Vector(center)
    return bm


def loft(rings, wrap=False, caps=True):
    """Skin a list of closed rings [(x, y, z), ...] (all the same length) into one closed mesh.
    wrap joins the last ring back to the first (a torus); otherwise caps closes both ends."""
    bm = bmesh.new()
    verts = [[bm.verts.new(p) for p in ring] for ring in rings]
    n = len(rings[0])
    pairs = list(zip(verts, verts[1:]))
    if wrap:
        pairs.append((verts[-1], verts[0]))
    for a, b in pairs:
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((a[i], a[j], b[j], b[i]))
    if caps and not wrap:
        bm.faces.new(verts[0])
        bm.faces.new(list(reversed(verts[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def tube(path, radius, segments=8):
    """A round tube following path [(x, y, z), ...] (rails, pipes, rims)."""
    import math

    rings = []
    for i, p in enumerate(path):
        p = Vector(p)
        a = Vector(path[max(i - 1, 0)])
        b = Vector(path[min(i + 1, len(path) - 1)])
        t = (b - a).normalized()
        up = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
        u = t.cross(up).normalized()
        v = t.cross(u).normalized()
        rings.append([p + (u * math.cos(k / segments * math.tau) + v * math.sin(k / segments * math.tau)) * radius
                      for k in range(segments)])
    return loft(rings)


def cylinder_z(radius, depth, center=(0, 0, 0), segments=16, radius_top=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segments, radius1=radius,
                          radius2=radius if radius_top is None else radius_top, depth=depth)
    for v in bm.verts:
        v.co += Vector(center)
    return bm


def cylinder_y(radius, depth, center=(0, 0, 0), segments=16):
    """Cylinder whose axis runs along Y (propeller shafts, lamps facing forward)."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segments, radius1=radius, radius2=radius, depth=depth)
    for v in bm.verts:  # (x, y, z) -> (x, z, -y)... keep it a proper rotation about X
        v.co = Vector((v.co.x, -v.co.z, v.co.y)) + Vector(center)
    return bm


def polish(obj, width=0.08, segments=2, angle=30):
    """The polished-stylized finish: smooth shading, soft bevels on hard edges and weighted
    normals so big faces read flat while every edge catches a highlight."""
    for poly in obj.data.polygons:
        poly.use_smooth = True
    mod = bevel(obj, width=width, segments=segments, angle=angle)
    mod.harden_normals = True
    mod.miter_outer = "MITER_ARC"
    wn = obj.modifiers.new("WeightedNormal", "WEIGHTED_NORMAL")
    wn.keep_sharp = True
    return obj


def join_by_material(coll, keep=()):
    """Merge every mesh in coll that shares a material into one object named after it (Roblox
    makes one MeshPart per object, so fewer objects = fewer parts). Names in keep stay apart."""
    groups = {}
    for obj in list(coll.objects):
        if obj.type != "MESH" or obj.name in keep or not obj.data.materials:
            continue
        groups.setdefault(obj.data.materials[0].name, []).append(obj)
    for name, objs in groups.items():
        target = objs[0]
        if len(objs) > 1:
            bpy.ops.object.select_all(action="DESELECT")
            for obj in objs:
                obj.select_set(True)
            bpy.context.view_layer.objects.active = target
            bpy.ops.object.join()
        target.name = target.data.name = name


def bevel(obj, width=BEVEL, segments=1, angle=30):
    import math

    mod = obj.modifiers.new("Bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = math.radians(angle)
    mod.harden_normals = False
    return mod


def boolean_cut(obj, cutter):
    mod = obj.modifiers.new(f"Cut_{cutter.name}", "BOOLEAN")
    mod.operation = "DIFFERENCE"
    mod.object = cutter
    try:
        mod.solver = "EXACT"
    except TypeError:
        pass
    cutter.hide_viewport = True
    cutter.hide_render = True
    return mod


def apply_modifiers(objs):
    """Bake modifiers into the meshes, then delete boolean cutters that are no longer needed."""
    deps = bpy.context.evaluated_depsgraph_get()
    cutters = {m.object for o in objs for m in o.modifiers if m.type == "BOOLEAN" and m.object}
    for obj in objs:
        if obj.type != "MESH" or not obj.modifiers:
            continue
        evaluated = obj.evaluated_get(deps)
        mesh = bpy.data.meshes.new_from_object(evaluated)
        old = obj.data
        obj.modifiers.clear()
        obj.data = mesh
        mesh.name = old.name
        if old.users == 0:
            bpy.data.meshes.remove(old)
    for cutter in cutters:
        bpy.data.objects.remove(cutter, do_unlink=True)


def preview_setup(target_size=16.0):
    """Studio-style key light, sun and camera so `look`/renders read the same across assets."""
    scene = bpy.context.scene
    world = scene.world or bpy.data.worlds.new("World")
    scene.world = world
    world.use_nodes = True
    bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs["Color"].default_value = (0.62, 0.68, 0.76, 1)
    bg.inputs["Strength"].default_value = 0.8

    sun_data = bpy.data.lights.new("Sun", "SUN")
    sun_data.energy = 3.0
    sun = bpy.data.objects.new("Sun", sun_data)
    sun.rotation_euler = (0.9, 0.2, 0.7)
    scene.collection.objects.link(sun)

    cam_data = bpy.data.cameras.new("Camera")
    cam = bpy.data.objects.new("Camera", cam_data)
    d = target_size * 1.4
    cam.location = (d * 0.8, -d, d * 0.55)
    direction = Vector((0, 0, 1.5)) - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(cam)
    scene.camera = cam


def preview_render(out_dir, prefix, shots, look_at=(0, 0, 0), ground_z=0.0, ground="water", lens=40):
    """Sky, sun and a ground plane (water or asphalt), then one still per camera position in
    shots {name: (x, y, z)}, saved as out_dir/prefix_name.png. Call after export: the preview
    objects sit outside the asset's collection, but they do end up in the scene."""
    import math

    scene = bpy.context.scene
    world = scene.world or bpy.data.worlds.new("World")
    scene.world = world
    world.use_nodes = True
    bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs["Color"].default_value = (0.55, 0.7, 0.9, 1)
    bg.inputs["Strength"].default_value = 0.9

    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy = 3.5
    sun.data.angle = math.radians(3)
    sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(35))
    scene.collection.objects.link(sun)

    mesh = bpy.data.meshes.new("PreviewGround")
    bm = box((600, 600, 0.02), (0, 0, ground_z - 0.01))
    bm.to_mesh(mesh)
    bm.free()
    floor = bpy.data.objects.new("PreviewGround", mesh)
    color, surface = (rgb(40, 110, 150), "Glass") if ground == "water" else (PALETTE["Asphalt"], "Concrete")
    floor.data.materials.append(material("Preview_" + ground, color, surface))
    scene.collection.objects.link(floor)

    for engine in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT", "CYCLES"):
        try:
            scene.render.engine = engine
            break
        except TypeError:
            continue
    scene.render.resolution_x, scene.render.resolution_y = 1280, 720
    try:
        scene.view_settings.view_transform = "AgX"
    except TypeError:
        pass

    cam = bpy.data.objects.new("PreviewCamera", bpy.data.cameras.new("PreviewCamera"))
    cam.data.lens = lens
    cam.data.clip_end = 2000
    scene.collection.objects.link(cam)
    scene.camera = cam
    paths = []
    for name, loc in shots.items():
        cam.location = Vector(loc)
        cam.rotation_euler = (Vector(look_at) - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(out_dir, f"{prefix}_{name}.png")
        bpy.ops.render.render(write_still=True)
        paths.append(scene.render.filepath)
    return paths


def export_fbx(coll, filename):
    """Export one collection as FBX for Roblox's 3D importer: Y up, Blender -Y -> Roblox -Z.

    axis_forward names the target axis Blender's +Y maps to, so "Z" (not "-Z") is what puts a
    vehicle's -Y front at Roblox -Z.
    """
    path = os.path.join(EXPORT_DIR, filename)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in coll.objects:
        if obj and obj.type == "MESH" and not obj.hide_render:
            obj.hide_viewport = False
            obj.select_set(True)
    bpy.ops.export_scene.fbx(
        filepath=path,
        use_selection=True,
        object_types={"EMPTY", "MESH"},
        apply_unit_scale=True,
        apply_scale_options="FBX_SCALE_ALL",
        axis_forward="Z",
        axis_up="Y",
        mesh_smooth_type="FACE",
        use_mesh_modifiers=True,
        bake_space_transform=True,
    )
    return path
