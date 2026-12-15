"""The park fountain: a round stone basin with two bowls on a turned column.

Still water and the sheets falling off the bowls are modeled; src/tools/Fountains.luau adds the jets
and the splashing. StoneTop, WaterTop and FallTop are the upper bowl, so Joule Junction can leave
them out and hang its jewel there instead.

    blender --background --python art/blender/fountain.py
"""

import importlib
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import building  # noqa: E402

importlib.reload(building)
style = building.style
rgb = building.rgb
SEGMENTS = 32


def lathe(b, key, profile, segments=SEGMENTS):
    """A (radius, z) outline turned round the middle: list it from the outside bottom, over the top
    and back in, so the faces point out."""
    bm = b.batch(key)

    def ring(r, z):
        out = []
        for i in range(segments):
            a = math.tau * i / segments
            out.append(bm.verts.new((r * math.cos(a), r * math.sin(a), z)))
        return out

    rings = [ring(r, z) for r, z in profile]
    for lo, hi in zip(rings, rings[1:]):
        for i in range(segments):
            j = (i + 1) % segments
            bm.faces.new((lo[i], lo[j], hi[j], hi[i]))


def streams(b, key, profile, count, share=0.62):
    """Water falling in separate ribbons: the outline swept through part of each of `count` turns,
    narrowing a little on the way down."""
    bm = b.batch(key)
    for i in range(count):
        mid = math.tau * i / count
        rows = []
        for k, (r, z) in enumerate(profile):
            half = math.pi / count * share * (0.72 + 0.28 * k / (len(profile) - 1))
            rows.append([bm.verts.new((r * math.cos(mid + a) * (1.015 if a == 0 else 1), r * math.sin(mid + a) * (1.015 if a == 0 else 1), z)) for a in (-half, 0, half)])
        for lo, hi in zip(rows, rows[1:]):
            for j in (0, 1):
                bm.faces.new((lo[j], lo[j + 1], hi[j + 1], hi[j]))


def disc(b, key, r, z):
    b.batch(key).faces.new([b.batch(key).verts.new((r * math.cos(math.tau * i / SEGMENTS), r * math.sin(math.tau * i / SEGMENTS), z)) for i in range(SEGMENTS)])


def fountain():
    b = building.Building("Fountain", rgb(214, 206, 192), 1)
    b.batch("Stone", color=rgb(214, 206, 192), surface="Concrete")
    b.batch("StoneTop", color=rgb(214, 206, 192), surface="Concrete")
    b.batch("Tile", color=rgb(58, 140, 170), surface="Concrete")
    for key in ("Water", "WaterTop"):
        b.batch(key, color=rgb(96, 196, 224), surface="Paint")
    for key in ("Fall", "FallTop"):
        b.batch(key, color=rgb(196, 236, 246), surface="Glass")  # (drawn from both sides)

    # the basin: a step, a paneled wall and a rolled rim, with a tiled inside
    lathe(b, "Stone", [(14.6, 0), (14.6, 0.5), (13.9, 0.7), (13.2, 0.7), (13.0, 1.0), (13.0, 2.3), (13.5, 2.5), (13.8, 2.9), (13.7, 3.3), (13.2, 3.5), (12.3, 3.5), (11.9, 3.2), (11.8, 2.4)])
    lathe(b, "Tile", [(11.8, 2.4), (11.6, 0.8), (0.1, 0.7)])
    for i in range(16):  # pilasters round the wall
        a = math.tau * (i + 0.5) / 16
        n = Vector((math.cos(a), math.sin(a), 0))
        t = Vector((-n.y, n.x, 0))
        bm = b.batch("Stone")
        pts = [n * r + t * u for r, u in ((12.8, -0.7), (13.35, -0.6), (13.35, 0.6), (12.8, 0.7))]
        lo = [bm.verts.new((p.x, p.y, 0.7)) for p in pts]
        hi = [bm.verts.new((p.x, p.y, 2.45)) for p in pts]
        bm.faces.new(hi)
        for j in range(4):
            k = (j + 1) % 4
            bm.faces.new((lo[j], lo[k], hi[k], hi[j]))
    disc(b, "Water", 11.84, 2.7)

    # the column and the first bowl
    lathe(b, "Stone", [(3.0, 0.7), (3.0, 3.2), (2.6, 3.5), (2.1, 3.7), (1.5, 4.2), (1.25, 5.0), (1.5, 5.8), (2.3, 6.2)], 20)
    lathe(b, "Stone", [(1.6, 6.0), (3.4, 6.3), (5.0, 7.0), (5.9, 7.9), (6.25, 8.1), (6.25, 8.5), (5.8, 8.6), (5.5, 8.2)])
    disc(b, "Water", 5.66, 8.35)
    # water coming over the rim in a sheet, thrown out a little as it falls
    streams(b, "Fall", [(7.15, 2.75), (7.1, 4.5), (6.95, 6.4), (6.65, 7.9), (6.3, 8.55), (5.75, 8.66)], 14)

    # the second bowl and a finial
    lathe(b, "StoneTop", [(1.5, 8.2), (1.5, 8.8), (1.0, 9.1), (0.8, 10.0), (1.0, 10.8), (1.5, 11.1)], 16)
    lathe(b, "StoneTop", [(1.0, 10.9), (2.0, 11.2), (2.8, 11.8), (3.15, 12.0), (3.15, 12.3), (2.85, 12.4), (2.65, 12.1)])
    disc(b, "WaterTop", 2.75, 12.2)
    lathe(b, "StoneTop", [(0.7, 12.1), (0.45, 12.7), (0.75, 13.1), (0.6, 13.5), (0.25, 13.7), (0.02, 13.72)], 12)
    streams(b, "FallTop", [(3.75, 8.4), (3.7, 9.8), (3.5, 11.4), (3.2, 12.35), (2.8, 12.46)], 9)
    return b


def build():
    return fountain().finish(export=True)


if __name__ == "__main__":
    import roblox_export

    style.reset_scene()
    root = build()
    roblox_export.dump(root, root.name)
    if "preview" in sys.argv:
        out = sys.argv[sys.argv.index("preview") + 1]
        scene = bpy.context.scene
        sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
        sun.data.energy = 4
        sun.rotation_euler = (0.8, 0.2, 0.6)
        cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
        for o in (sun, cam):
            scene.collection.objects.link(o)
        scene.camera = cam
        cam.location = (0, -42, 26)
        cam.rotation_euler = (Vector((0, 0, 5)) - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.resolution_x, scene.render.resolution_y = 900, 640
        scene.render.filepath = os.path.join(out, "fountain.png")
        bpy.ops.render.render(write_still=True)
