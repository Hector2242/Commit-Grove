# Builds the Commit Grove rock kit and exports game/art/models/rocks.glb.
# Run from the project root in PowerShell:
#   & "C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" -b --factory-startup `
#     --python art_src/blender/make_rocks.py -- $PWD
# Add an image path after the project folder to also render a preview sheet of the kit.
#
# Each rock is the convex hull of a seeded point cloud, so a seed always gives the same rock.
# Flat cuts chip corners off. Flat faces catch Godot's stepped light as clean planes of color,
# which reads as hand-shaded pixel art. Rocks sit with their lowest point at height 0.
import math
import random
import sys

import bmesh
import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
ROOT = args[0].replace("\\", "/")
PREVIEW = args[1] if len(args) > 1 else None


def clip(points, normal, distance):
    """Moves every point beyond the plane onto it. The hull then has a flat face there."""
    normal = normal.normalized()
    return [p - normal * (p.dot(normal) - distance) if p.dot(normal) > distance else p for p in points]


def chip(rng, points, cuts, depth):
    """Slices `cuts` corners off. `depth` is how far in each cut goes, as a share of the rock's reach."""
    for _ in range(cuts):
        normal = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.2, 1.0))).normalized()
        reach = max(p.dot(normal) for p in points)
        points = clip(points, normal, reach * (1.0 - depth * rng.uniform(0.6, 1.0)))
    return points


def flatten_base(points, share):
    """Cuts the bottom flat so the rock rests on the ground instead of a point."""
    low = min(p.z for p in points)
    high = max(p.z for p in points)
    return clip(points, Vector((0, 0, -1)), -(low + (high - low) * share))


def blob_points(rng, count, size):
    points = []
    for _ in range(count):
        direction = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))).normalized()
        reach = 0.8 + 0.2 * rng.random()
        points.append(Vector((direction.x * size[0], direction.y * size[1], direction.z * size[2])) * reach)
    return points


def block_points(rng, half_width, half_depth, height):
    """Nudged box corners plus points on its sides: an uneven prism, blockier than a blob."""
    points = []
    for x in (-1, 1):
        for y in (-1, 1):
            for z in (0.0, height):
                points.append(Vector((x * half_width * rng.uniform(0.65, 1.0), y * half_depth * rng.uniform(0.65, 1.0), z)))
    for _ in range(8):
        side = rng.choice((-1, 1))
        if rng.random() < 0.5:
            points.append(Vector((side * half_width, rng.uniform(-half_depth, half_depth), rng.uniform(0, height))))
        else:
            points.append(Vector((rng.uniform(-half_width, half_width), side * half_depth, rng.uniform(0, height))))
    return points


def add_hull(bm, points):
    verts = [bm.verts.new(p) for p in points]
    hull = bmesh.ops.convex_hull(bm, input=verts)
    leftovers = list({v for v in hull["geom_interior"] + hull["geom_unused"] if isinstance(v, bmesh.types.BMVert)})
    bmesh.ops.delete(bm, geom=leftovers, context="VERTS")


def make_object(name, hulls):
    bm = bmesh.new()
    for points in hulls:
        add_hull(bm, points)
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(4), verts=bm.verts[:], edges=bm.edges[:])
    low = min(v.co.z for v in bm.verts)
    middle_x = sum(v.co.x for v in bm.verts) / len(bm.verts)
    middle_y = sum(v.co.y for v in bm.verts) / len(bm.verts)
    bmesh.ops.translate(bm, verts=bm.verts[:], vec=Vector((-middle_x, -middle_y, -low)))
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for polygon in mesh.polygons:
        polygon.use_smooth = False
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def boulder(name, seed, size, cuts):
    rng = random.Random(seed)
    points = chip(rng, blob_points(rng, 24, size), cuts, 0.3)
    return make_object(name, [flatten_base(points, 0.18)])


def pebble(name, seed, size):
    rng = random.Random(seed)
    points = chip(rng, blob_points(rng, 12, size), 1, 0.25)
    return make_object(name, [flatten_base(points, 0.25)])


def column(name, seed, tiers):
    """A cliff column one unit tall: stacked uneven blocks that step back as they rise, leaving ledges."""
    rng = random.Random(seed)
    hulls = []
    bottom = 0.0
    for tier in range(tiers):
        height = (1.0 / tiers) * rng.uniform(0.95, 1.2)
        half_width = 0.19 * (1.0 - 0.16 * tier) * rng.uniform(0.8, 1.1)
        half_depth = 0.15 * (1.0 - 0.12 * tier) * rng.uniform(0.85, 1.1)
        points = chip(rng, block_points(rng, half_width, half_depth, height), 4, 0.3)
        if tier == tiers - 1:
            slope = Vector((rng.uniform(-0.6, 0.6), rng.uniform(-0.3, 0.3), 1.0))
            points = clip(points, slope, max(p.dot(slope.normalized()) for p in points) * 0.85)
        shift = Vector((rng.uniform(-0.08, 0.08), -0.04 * tier, bottom))
        hulls.append([p + shift for p in points])
        bottom += height * 0.9
    scale = 1.0 / max(p.z for points in hulls for p in points)
    return make_object(name, [[p * scale for p in points] for points in hulls])


def build_kit():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kit = [
        boulder("boulder_a", 11, (0.55, 0.45, 0.42), 3),
        boulder("boulder_b", 12, (0.6, 0.4, 0.33), 4),
        boulder("boulder_c", 13, (0.5, 0.5, 0.48), 2),
        boulder("boulder_d", 14, (0.62, 0.38, 0.4), 3),
        boulder("boulder_e", 15, (0.5, 0.48, 0.3), 4),
        boulder("slab_a", 21, (0.7, 0.5, 0.17), 2),
        boulder("slab_b", 22, (0.6, 0.55, 0.14), 3),
        pebble("pebble_a", 31, (0.5, 0.4, 0.3)),
        pebble("pebble_b", 32, (0.45, 0.45, 0.25)),
        pebble("pebble_c", 33, (0.55, 0.35, 0.3)),
        column("column_a", 41, 3),
        column("column_b", 42, 2),
        column("column_c", 43, 3),
        column("column_d", 44, 2),
    ]
    return kit


def export(path):
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_materials="NONE")


def render_preview(kit, path):
    """Lays the kit out in a row and renders it flat-shaded from slightly above."""
    x = 0.0
    for obj in kit:
        width = obj.dimensions.x
        obj.location.x = x + width / 2
        x += width + 0.3
    camera_data = bpy.data.cameras.new("preview")
    camera_data.type = "ORTHO"
    camera_data.ortho_scale = x + 0.4
    camera = bpy.data.objects.new("preview", camera_data)
    camera.location = (x / 2, -10.0, 4.2)
    camera.rotation_euler = (math.radians(68), 0.0, 0.0)
    bpy.context.scene.collection.objects.link(camera)
    scene = bpy.context.scene
    scene.camera = camera
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "SINGLE"
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 420
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


kit = build_kit()
export(ROOT + "/game/art/models/rocks.glb")
print("rocks:", ", ".join(f"{o.name} {len(o.data.polygons)} faces" for o in kit))
if PREVIEW:
    render_preview(kit, PREVIEW)
