# Builds Commit Grove's plants from the two CC BY 4.0 packs listed in ASSET_CREDITS.md and exports
# meshes for Godot into game/art/plants/. Copy the packs, unchanged, into art_src/packs/ first.
# Run from the project root in PowerShell:
#   & "C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" -b --factory-startup `
#     --python art_src/blender/build_plants.py -- $PWD [preview folder]
# With a preview folder it also renders each plant on its own, textured and bare.
#
# Blender is Z-up. The glTF exporter turns that into Godot's Y-up, so Blender +Y becomes Godot -Z (away
# from the camera) and Blender X stays Godot X. Every plant's origin is the center of its root.
# Godot assigns the materials, so the files carry shapes and texture coordinates only.
import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector, noise

args = sys.argv[sys.argv.index("--") + 1:]
ROOT = args[0].replace("\\", "/")
PREVIEW = args[1].replace("\\", "/") if len(args) > 1 else None
LOW_POLY = ROOT + "/art_src/packs/low_poly_trees/low_poly_trees_flowers_and_grass.glb"
PSX = ROOT + "/art_src/packs/psx_trees/game_ready_psx_trees_asset_pack.glb"
OUT = ROOT + "/game/art/plants/"
UP = Vector((0.0, 0.0, 1.0))


# ---------------------------------------------------------------- loading and saving

def import_meshes(path):
    """Imports a glTF file and bakes every mesh into world space, so sizes are in meters, Z-up."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    added = set(bpy.data.objects) - before
    meshes = {}
    for obj in added:
        if obj.type == "MESH":
            obj.data = obj.data.copy()
            obj.data.transform(obj.matrix_world)
            meshes[obj.name] = obj
    for obj in meshes.values():
        obj.parent = None
        obj.matrix_world = Matrix()
        obj.hide_render = True
    for obj in added - set(meshes.values()):
        bpy.data.objects.remove(obj)
    return meshes


def base_color_image(obj):
    for slot in obj.material_slots:
        for node in slot.material.node_tree.nodes:
            if node.type == "TEX_IMAGE" and node.image:
                for link in node.outputs["Color"].links:
                    if link.to_socket.name == "Base Color":
                        return node.image
    raise ValueError("no base color image on " + obj.name)


PALETTE_ROWS = None
GRASS, EARTH, ROCK, FOREST, BARK, BLOSSOM, HAZE, ACCENT = 2, 3, 4, 5, 6, 7, 8, 9


def palette_colors(ramps):
    """The colors of the listed palette rows, read from game/art/palette.png."""
    global PALETTE_ROWS
    if PALETTE_ROWS is None:
        palette = bpy.data.images.load(ROOT + "/game/art/palette.png")
        PALETTE_ROWS = np.array(palette.pixels[:]).reshape(palette.size[1], palette.size[0], 4)[::-1]
        bpy.data.images.remove(palette)
    rows = PALETTE_ROWS[list(ramps)].reshape(-1, 4)
    return rows[rows[:, 3] > 0][:, :3]


def export_texture(image, name, width, height, ramps, alpha_cut=0.5):
    """Saves a small copy of a pack texture: every pixel snapped to the nearest color of the listed
    palette rows and alpha cut to fully on or off, so pack art follows the rules of the textures
    painted in Aseprite. Choosing the rows keeps leaves green instead of drifting to bark browns."""
    colors = palette_colors(ramps)
    small = image.copy()
    small.scale(width, height)
    pixels = np.array(small.pixels[:]).reshape(height, width, 4)
    rgb = pixels[..., :3].reshape(-1, 3)
    nearest = ((rgb[:, None, :] - colors[None, :, :]) ** 2).sum(axis=2).argmin(axis=1)
    pixels[..., :3] = colors[nearest].reshape(height, width, 3)
    pixels[..., 3] = (pixels[..., 3] >= alpha_cut).astype(float)
    small.pixels = pixels.ravel().tolist()
    small.filepath_raw = OUT + name + ".png"
    small.file_format = "PNG"
    small.save()
    bpy.data.images.remove(small)


def copy_object(src, name):
    obj = src.copy()
    obj.data = src.data.copy()
    obj.name = name
    obj.data.name = name
    obj.hide_render = False
    bpy.context.scene.collection.objects.link(obj)
    return obj


def new_object(name, bm):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def export(path, objects):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True,
                              export_materials="NONE", export_normals=True)


# ---------------------------------------------------------------- shape helpers

def root_center(obj):
    """The middle of the lowest band of vertices: where the trunk meets the ground."""
    low = min(v.co.z for v in obj.data.vertices)
    band = [v.co for v in obj.data.vertices if v.co.z < low + 0.12]
    return sum(band, Vector()) / len(band)


def top_of(obj):
    return max(v.co.z for v in obj.data.vertices)


def fork_height(obj, start=0.6):
    """The height where the trunk splits: the first band whose spread is much wider than the trunk."""
    z = start
    while z < top_of(obj):
        band = [v.co for v in obj.data.vertices if z <= v.co.z < z + 0.25]
        if band:
            middle = sum(band, Vector()) / len(band)
            if max((p - middle).xy.length for p in band) > 0.75:
                return z
        z += 0.25
    return top_of(obj) * 0.5


def spread_crown(obj, fork, factor):
    """Pushes everything above the fork outward from the trunk, so the crown widens but the trunk stays slim."""
    top = top_of(obj)
    for v in obj.data.vertices:
        t = min(1.0, max(0.0, (v.co.z - fork) / (top - fork)))
        t = t * t * (3 - 2 * t)
        v.co.x *= 1.0 + (factor - 1.0) * t
        v.co.y *= 1.0 + (factor - 1.0) * t


def thicken_base(obj, factor, height):
    """Widens the trunk near the ground, fading to no change at `height`, for a heavier, rooted base."""
    for v in obj.data.vertices:
        if v.co.z < height:
            grow = 1.0 + (factor - 1.0) * (1.0 - v.co.z / height)
            v.co.x *= grow
            v.co.y *= grow


def bark_window(obj):
    """The patch of the bark texture that the lowest meter of trunk uses. New limbs reuse it, so they match."""
    mesh = obj.data
    loops = mesh.uv_layers.active.data
    low = min(v.co.z for v in mesh.vertices)
    uvs = [loops[i].uv.copy() for poly in mesh.polygons if all(mesh.vertices[k].co.z < low + 1.0 for k in poly.vertices)
           for i in poly.loop_indices]
    u0, v0 = min(uv.x for uv in uvs), min(uv.y for uv in uvs)
    return u0, v0, max(uv.x for uv in uvs) - u0, max(uv.y for uv in uvs) - v0


def tube(bm, uv, path, radii, window, sides=6):
    """A tapered branch along `path`, with a pointed tip. Its bark UVs wrap around inside `window`."""
    rings = []
    for i, point in enumerate(path):
        direction = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        side = direction.cross(UP)
        if side.length < 1e-4:
            side = direction.cross(Vector((1.0, 0.0, 0.0)))
        side.normalize()
        up = side.cross(direction).normalized()
        rings.append([bm.verts.new(point + (side * math.cos(a) + up * math.sin(a)) * radii[i])
                      for a in (2 * math.pi * k / sides for k in range(sides))])
    along = 0.0
    for i in range(len(rings) - 1):
        step = (path[i + 1] - path[i]).length
        for k in range(sides):
            face = bm.faces.new((rings[i][k], rings[i][(k + 1) % sides], rings[i + 1][(k + 1) % sides], rings[i + 1][k]))
            face.smooth = True
            for loop, (u, v) in zip(face.loops, ((k, along), (k + 1, along), (k + 1, along + step), (k, along + step))):
                loop[uv].uv = (window[0] + u / sides * window[2], window[1] + (v * 0.3) % 1.0 * window[3])
        along += step
    tip = bm.verts.new(path[-1] + (path[-1] - path[-2]).normalized() * radii[-1] * 2.0)
    for k in range(sides):
        face = bm.faces.new((rings[-1][k], rings[-1][(k + 1) % sides], tip))
        for loop in face.loops:
            loop[uv].uv = (window[0] + window[2] / 2, window[1] + window[3] / 2)


def bent_path(start, offsets):
    return [start + Vector(o) for o in [(0, 0, 0)] + offsets]


def add_limbs(obj, limbs):
    window = bark_window(obj)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    uv = bm.loops.layers.uv.active or bm.loops.layers.uv.new()
    for path, radii in limbs:
        tube(bm, uv, path, radii, window)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(obj.data)
    bm.free()


def spread_points(points, count, weight, rng):
    """Picks `count` points spread over the set: each pick is the point farthest from those
    already chosen, favoring points with a high weight."""
    chosen = [max(points, key=weight)]
    nearest = [(p - chosen[0]).length for p in points]
    while len(chosen) < count:
        best = max(range(len(points)), key=lambda i: nearest[i] * (0.6 + weight(points[i])) * rng.uniform(0.85, 1.15))
        chosen.append(points[best])
        for i, p in enumerate(points):
            nearest[i] = min(nearest[i], (p - points[best]).length)
    return chosen


def atlas_cell(index, columns, rows):
    column, row = index % columns, index // columns
    u0, v1 = column / columns, 1.0 - row / rows
    return u0, v1 - 1.0 / rows, u0 + 1.0 / columns, v1


def card(bm, uv, center, facing, size, roll, cell):
    """A flat sprite card of `size` (width, height), turned to face `facing` and rolled by `roll` radians."""
    facing = facing.normalized()
    across = facing.cross(UP)
    if across.length < 1e-3:
        across = Vector((1.0, 0.0, 0.0))
    across.normalize()
    upward = across.cross(facing).normalized()
    across, upward = across * math.cos(roll) + upward * math.sin(roll), upward * math.cos(roll) - across * math.sin(roll)
    u0, v0, u1, v1 = cell
    corners = ((-1, -1, u0, v0), (1, -1, u1, v0), (1, 1, u1, v1), (-1, 1, u0, v1))
    verts = [bm.verts.new(center + across * x * size[0] / 2 + upward * y * size[1] / 2) for x, y, _, _ in corners]
    face = bm.faces.new(verts)
    face.smooth = True
    for loop, (_, _, u, v) in zip(face.loops, corners):
        loop[uv].uv = (u, v)
    return verts


def apply_normals(obj, vertex_normals):
    """Sets lighting normals by vertex index. Vertices not listed keep their shape normals."""
    mesh = obj.data
    mesh.normals_split_custom_set_from_vertices([tuple(vertex_normals.get(v.index, v.normal)) for v in mesh.vertices])


def cards_mesh(name, specs):
    """A mesh of sprite cards. Each spec is (center, facing, (width, height), roll, uv cell, lighting normal).
    The lighting normal lets a crown of cards shade like one rounded mass instead of each card on its own."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new()
    normals = {}
    for center, facing, size, roll, cell, normal in specs:
        for v in card(bm, uv, center, facing, size, roll, cell):
            normals[v] = normal
    bm.verts.index_update()
    by_index = {v.index: n for v, n in normals.items()}
    obj = new_object(name, bm)
    apply_normals(obj, by_index)
    return obj


def crown_normal(point, center, upward):
    return (point - center).normalized().lerp(UP, upward).normalized()


def loose_parts(obj):
    """Groups a mesh's faces into its separate pieces, such as single leaf cards."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()
    seen, parts = set(), []
    for face in bm.faces:
        if face.index in seen:
            continue
        seen.add(face.index)
        stack, part = [face], []
        while stack:
            current = stack.pop()
            part.append(current.index)
            for edge in current.edges:
                for other in edge.link_faces:
                    if other.index not in seen:
                        seen.add(other.index)
                        stack.append(other)
        parts.append(part)
    bm.free()
    return parts


def keep_faces(obj, name, faces):
    """A copy of `obj` with only the listed faces."""
    copy = copy_object(obj, name)
    bm = bmesh.new()
    bm.from_mesh(copy.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in faces], context="FACES")
    bm.to_mesh(copy.data)
    bm.free()
    return copy


def crown_lighting(obj, center, upward):
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    apply_normals(obj, {v.index: crown_normal(v.co, center, upward) for v in obj.data.vertices})


def tip_points(wood, count, rng, above=0.55):
    """Spread-out points high on the wood, where buds and leaves attach."""
    top = top_of(wood)
    points = [v.co.copy() for v in wood.data.vertices if v.co.z > top * above]
    return spread_points(points, min(count, len(points)), lambda p: p.xy.length + p.z * 0.3, rng)


def stem_cards(name, cell, height, rng):
    """A young stem: two crossed cards showing a slim stem with leaves, and a smaller side shoot."""
    specs = []
    for turn in (0.0, math.pi / 2):
        specs.append((Vector((0, 0, height / 2)), Vector((math.cos(turn), math.sin(turn), 0)), (height * 0.7, height), 0.0, cell, UP))
    side = Vector((0.12, 0.05, height * 0.42))
    specs.append((side, Vector((0.3, 1.0, 0.0)), (height * 0.4, height * 0.5), -0.6, cell, UP))
    return cards_mesh(name, specs)


# ---------------------------------------------------------------- trees

def cherry(pack, rng):
    """Cherry from tree-stylized-01: its bent trunk and real forks on a flared base, the crown spread wider, a long limb
    reaching toward the lake (Blender -X), a shorter one toward the viewer on the right, one reaching back,
    and blossom sprays placed on points sampled from the actual branches."""
    wood = copy_object(pack["tree-stylized-01_tree-wood_0"], "cherry_wood")
    wood.data.transform(Matrix.Translation(-root_center(wood)))
    wood.data.transform(Matrix.Scale(0.92, 4))
    thicken_base(wood, 1.45, 0.7)
    fork = fork_height(wood)
    spread_crown(wood, fork, 1.3)
    trunk = root_center(wood)
    start = Vector((trunk.x, trunk.y, fork - 0.15))
    lake = bent_path(start, [(-0.6, 0.05, 0.7), (-1.4, 0.1, 1.25), (-2.3, 0.15, 1.6), (-3.1, 0.2, 1.75), (-3.7, 0.22, 1.7)])
    front = bent_path(start, [(0.5, -0.4, 0.8), (1.2, -0.8, 1.4), (1.9, -1.0, 1.75), (2.4, -1.1, 1.9)])
    back = bent_path(start, [(0.2, 0.6, 0.9), (0.5, 1.2, 1.7), (0.7, 1.6, 2.2)])
    twigs = [bent_path(lake[2], [(-0.3, -0.3, 0.5), (-0.6, -0.4, 0.8)]),
             bent_path(lake[3], [(-0.2, 0.4, 0.45), (-0.5, 0.6, 0.7)]),
             bent_path(lake[4], [(-0.4, -0.2, 0.35), (-0.7, -0.3, 0.45)]),
             bent_path(lake[4], [(0.1, 0.3, 0.5), (0.2, 0.5, 0.8)]),
             bent_path(front[2], [(0.4, -0.4, 0.4), (0.7, -0.6, 0.6)]),
             bent_path(back[2], [(-0.4, 0.3, 0.4), (-0.7, 0.5, 0.6)])]
    # Twigs stay at least about one screen pixel thick, so every blossom spray has visible support.
    add_limbs(wood, [(lake, [0.17, 0.14, 0.11, 0.085, 0.065, 0.05]), (front, [0.13, 0.1, 0.08, 0.06, 0.045]),
                     (back, [0.11, 0.085, 0.065, 0.045])] + [(t, [0.06, 0.045, 0.032]) for t in twigs])
    top = top_of(wood)

    branch_points = [v.co.copy() for v in wood.data.vertices
                     if v.co.z > fork + 0.4 and ((v.co - trunk).xy.length > 0.7 or v.co.z > fork + 1.3)]
    for path in [lake, front, back] + twigs:
        branch_points += [path[i].lerp(path[i + 1], t) for i in range(1, len(path) - 1) for t in (0.0, 0.33, 0.66)]
    center = Vector((trunk.x, trunk.y, (fork + top) / 2 + 0.4))
    reach = max((p - center).xy.length for p in branch_points)

    def outerness(p):
        return (p - center).xy.length / reach + 0.5 * (p.z - fork) / (top - fork)

    clusters = spread_points(branch_points, 130, outerness, rng)
    # Smooth 3D noise thins the blossom in irregular patches, so sky and hillside show through.
    kept = [p for p in clusters if noise.noise(p * 0.55 + Vector((3.1, 7.7, 1.3))) > -0.3]
    mature, young = [], []
    for index, point in enumerate(kept):
        outward = point - center
        outward.z *= 0.35
        outward = outward.normalized() if outward.length > 1e-3 else UP
        normal = crown_normal(point, center, 0.6)
        for layer in range(3 if outerness(point) > 0.9 else 2):
            facing = outward.lerp(UP, rng.uniform(0.1, 0.55)) + Vector((rng.uniform(-0.6, 0.6), rng.uniform(-0.6, 0.6), 0.0))
            size = rng.uniform(1.5, 2.3) * (0.8 if layer else 1.0)
            spot = point + outward * rng.uniform(0.05, 0.3) + Vector((0, 0, rng.uniform(-0.05, 0.25)))
            cell = atlas_cell(rng.randrange(3), 2, 2)
            roll = rng.uniform(-0.6, 0.6)
            mature.append((spot, facing, (size, size * 0.85), roll, cell, normal))
            if index % 3 == 0 and layer == 0:
                young.append((spot, facing, (size * 0.9, size * 0.75), roll, cell, normal))
    buds = [(p + UP * 0.1, (p - center).normalized().lerp(UP, 0.4), (1.2, 1.2), rng.uniform(-0.5, 0.5), atlas_cell(3, 2, 2), UP)
            for p in rng.sample(kept, min(14, len(kept)))]
    print("CHERRY fork %.2f top %.2f reach %.2f clusters %d kept %d cards %d" % (fork, top, reach, len(clusters), len(kept), len(mature)))
    return [wood, cards_mesh("cherry_foliage", mature), cards_mesh("cherry_foliage_young", young),
            cards_mesh("cherry_buds", buds), stem_cards("cherry_stem", atlas_cell(1, 2, 2), 1.0, rng)]


def oak(pack, rng):
    """Oak from tree-stylized-04-green: widened into a broad, heavy crown on a stout, flared trunk."""
    wood = copy_object(pack["tree-stylized-04-green_tree-04_0"], "oak_wood")
    leaves = copy_object(pack["tree-stylized-04-green_tree-branches-mix-diffuse_0"], "oak_foliage")
    shift = Matrix.Translation(-root_center(wood))
    for obj in (wood, leaves):
        obj.data.transform(shift)
        obj.data.transform(Matrix.Diagonal((1.45, 1.45, 0.9, 1.0)))
    thicken_base(wood, 1.18, 1.2)
    low = min(v.co.z for v in leaves.data.vertices)
    center = Vector((0.0, 0.0, (low + top_of(leaves)) / 2))
    parts = loose_parts(leaves)
    faces = leaves.data.polygons

    def part_height(part):
        return sum(faces[i].center.z for i in part) / len(part)

    parts.sort(key=part_height, reverse=True)
    young_faces = {i for k, part in enumerate(parts) if k % 5 < 2 for i in part}
    young = keep_faces(leaves, "oak_foliage_young", young_faces)
    for obj in (leaves, young):
        crown_lighting(obj, center, 0.55)
    buds = [(p + UP * 0.1, p.normalized().lerp(UP, 0.4), (1.0, 1.0), rng.uniform(-0.5, 0.5), atlas_cell(1, 2, 2), UP)
            for p in tip_points(wood, 12, rng)]
    print("OAK parts %d young %d top %.2f" % (len(parts), len(young_faces), top_of(leaves)))
    return [wood, leaves, young, cards_mesh("oak_buds", buds), stem_cards("oak_stem", atlas_cell(1, 2, 2), 1.0, rng)]


def pine_shape(rng, height, width, lean, tiers, bare):
    """A pine: a leader that runs to the top, tiers of drooping branches that shorten toward it,
    a few tiers missing, and needle clumps on every branch.
    Returns the wood as a bmesh and the needle cards as specs for cards_mesh()."""
    wood = bmesh.new()
    uv = wood.loops.layers.uv.new()
    whole = (0.0, 0.0, 1.0, 1.0)
    trunk = [Vector((lean * t ** 1.5, 0.0, height * t)) for t in (0.0, 0.25, 0.5, 0.75, 1.0)]
    base = 0.05 + height * 0.02
    tube(wood, uv, trunk, [base, base * 0.8, base * 0.6, base * 0.38, base * 0.12], whole)
    needles = []
    middle_z = height * (bare + 1.0) / 2.0
    for tier in range(tiers):
        t = tier / max(1, tiers - 1)
        if 0 < tier < tiers - 2 and rng.random() < 0.22:
            continue
        z = height * (bare + (0.9 - bare) * t) + rng.uniform(-0.12, 0.12)
        at = Vector((lean * (z / height) ** 1.5, 0.0, z))
        reach = width / 2.0 * (1.0 - t) ** 0.85 * rng.uniform(0.7, 1.1) + 0.3
        count = rng.randint(4, 6)
        for k in range(count):
            angle = 2 * math.pi * k / count + rng.uniform(-0.35, 0.35) + tier * 0.9
            direction = Vector((math.cos(angle), math.sin(angle), -0.22)).normalized()
            end = at + direction * reach
            tube(wood, uv, [at, at.lerp(end, 0.5) + Vector((0, 0, 0.04)), end], [0.03 + 0.025 * (1 - t), 0.02, 0.008], whole, sides=4)
            side = Vector((-direction.y, direction.x, 0.0))
            normal = crown_normal(at.lerp(end, 0.7), Vector((at.x, 0.0, middle_z)), 0.5)
            for along, length in ((0.45, reach * 0.95), (0.9, reach * 0.6)):
                spot = at.lerp(end, along)
                cell = atlas_cell(rng.randrange(2), 2, 1)
                needles.append((spot, side, (length, 1.15), 0.0, cell, normal))
                needles.append((spot + UP * 0.08, side.lerp(UP, 0.65), (length, 1.0), 0.0, cell, normal))
            needles.append((end, direction.lerp(UP, 0.3), (0.9, 0.9), rng.uniform(0, 3), atlas_cell(rng.randrange(2), 2, 1), normal))
    tip = trunk[-1]
    for turn in (0.0, math.pi / 2):
        needles.append((tip - UP * 0.35, Vector((math.cos(turn), math.sin(turn), 0.0)), (0.55, 1.0), math.pi / 2, atlas_cell(0, 2, 1), UP))
    return wood, needles


def pine(rng):
    wood_bm, needles = pine_shape(rng, height=8.0, width=4.4, lean=0.15, tiers=9, bare=0.22)
    wood = new_object("pine_wood", wood_bm)
    tufts = [(Vector(s[0]) + UP * 0.05, s[1], (0.7, 0.7), 0.0, atlas_cell(2, 2, 2), UP) for s in needles[::6]]
    return [wood, cards_mesh("pine_foliage", needles), cards_mesh("pine_foliage_young", needles[::2]),
            cards_mesh("pine_buds", tufts), stem_cards("pine_stem", atlas_cell(2, 2, 2), 0.9, rng)]


FOREST_PINES = {
    "narrow": dict(height=7.0, width=2.4, lean=0.05, tiers=8, bare=0.25),
    "spreading": dict(height=11.0, width=6.0, lean=0.1, tiers=8, bare=0.4),
    "leaning": dict(height=8.5, width=3.6, lean=0.9, tiers=8, bare=0.28),
    "standard": dict(height=9.0, width=4.2, lean=0.2, tiers=9, bare=0.3),
}


def forest(rng, psx):
    """Background pines in four outlines, and distant PSX cards for the far edge."""
    objects = []
    for name, shape in FOREST_PINES.items():
        wood_bm, needles = pine_shape(rng, **shape)
        objects += [new_object("forest_%s_wood" % name, wood_bm), cards_mesh("forest_%s_needles" % name, needles)]
    for source, name in (("SM_Spring_Tree_Type_3_001", "far_fir_a"), ("SM_Spring_Tree_Type_4_001", "far_fir_b"),
                         ("SM_Spring_Tree_Type_5_001", "far_fir_c"), ("SM_Bush_Type_5_001", "far_bush")):
        card_obj = copy_object(next(o for n, o in psx.items() if n.startswith(source)), name)
        low = min(v.co.z for v in card_obj.data.vertices)
        middle = sum((v.co for v in card_obj.data.vertices), Vector()) / len(card_obj.data.vertices)
        card_obj.data.transform(Matrix.Translation(Vector((-middle.x, -middle.y, -low))))
        objects.append(card_obj)
    return objects


# ---------------------------------------------------------------- small plants

def resized(src, name, height):
    """A copy of a pack plant with its root at the origin, scaled to `height` meters."""
    obj = copy_object(src, name)
    obj.data.transform(Matrix.Translation(-root_center(obj)))
    obj.data.transform(Matrix.Scale(height / top_of(obj), 4))
    return obj


def small_plants(pack, rng):
    daisy_head = pack["daisy-flower-diffuse-02_daisy-flower-diffuse_0"]
    daisy_stem = pack["daisy-flower-diffuse-02_daisy-stem-diffuse_0"]
    daffodil_head = pack["daffodil-flower-01_daffodil-flower-yellow_0"]
    daffodil_stem = pack["daffodil-flower-01_daffodil-stem-01-diffuse_0"]
    objects = []
    for head_src, stem_src, species, height in ((daisy_head, daisy_stem, "daisy", 0.6), (daffodil_head, daffodil_stem, "daffodil", 0.65)):
        root = root_center(stem_src)
        scale = height / (max(top_of(head_src), top_of(stem_src)) - root.z)
        for src, part in ((head_src, "head"), (stem_src, "stem")):
            obj = copy_object(src, "%s_%s" % (species, part))
            obj.data.transform(Matrix.Translation(-root))
            obj.data.transform(Matrix.Scale(scale, 4))
            objects.append(obj)
    objects.append(resized(pack["grass-bushes-02_grass-stylized-02_0"], "grass_clump", 0.42))
    objects.append(resized(pack["plant-ground-green-01_plant-ground-green-01_0"], "rosette", 0.45))
    objects.append(cards_mesh("flower_sprout", [(Vector((0, 0, 0.16)), Vector((math.cos(t), math.sin(t), 0)), (0.32, 0.32), 0.0, atlas_cell(0, 2, 2), UP)
                                                 for t in (0.0, math.pi / 2)]))
    objects.append(cards_mesh("seed", [(Vector((0, 0, 0.07)), Vector((math.cos(t), math.sin(t), 0)), (0.14, 0.14), 0.0, atlas_cell(3, 2, 2), UP)
                                        for t in (0.0, math.pi / 2)]))
    objects.append(cards_mesh("sprout_pair", [(Vector((0, 0, 0.17)), Vector((math.cos(t), math.sin(t), 0)), (0.34, 0.34), 0.0, atlas_cell(0, 2, 2), UP)
                                               for t in (0.0, math.pi / 2)]))
    patch = resized(pack["grass-bushes-02_grass-stylized-02_0"], "grass_patch", 0.28)
    bm = bmesh.new()
    bm.from_mesh(patch.data)
    original = bm.copy()
    bm.clear()
    for k in range(6):
        angle = k * math.pi / 3 + rng.uniform(-0.3, 0.3)
        piece = original.copy()
        bmesh.ops.rotate(piece, verts=piece.verts[:], cent=(0, 0, 0), matrix=Matrix.Rotation(angle * 2.1, 3, "Z"))
        bmesh.ops.translate(piece, verts=piece.verts[:], vec=Vector((math.cos(angle), math.sin(angle), 0)) * rng.uniform(0.35, 0.6))
        temp = bpy.data.meshes.new("temp")
        piece.to_mesh(temp)
        bm.from_mesh(temp)
        bpy.data.meshes.remove(temp)
        piece.free()
    original.free()
    bm.to_mesh(patch.data)
    bm.free()
    objects.append(patch)
    mound = bmesh.new()
    bmesh.ops.create_uvsphere(mound, u_segments=7, v_segments=4, radius=0.3, calc_uvs=True)
    bmesh.ops.delete(mound, geom=[v for v in mound.verts if v.co.z < -1e-4], context="VERTS")
    bmesh.ops.scale(mound, vec=(1.0, 1.0, 0.3), verts=mound.verts[:])
    objects.append(new_object("seed_mound", mound))
    return objects


# ---------------------------------------------------------------- textures

def export_textures(pack, psx):
    bark = (BARK, EARTH)
    green = (GRASS, FOREST)
    export_texture(base_color_image(pack["tree-stylized-01_tree-wood_0"]), "bark_cherry", 64, 64, bark)
    export_texture(base_color_image(pack["tree-stylized-04-green_tree-04_0"]), "bark_oak", 64, 64, bark)
    export_texture(base_color_image(pack["tree-stylized-05-autumn-brown_tree-bark-03_0"]), "bark_pine", 64, 64, bark)
    leaves = base_color_image(pack["tree-stylized-04-green_tree-branches-mix-diffuse_0"])
    export_texture(leaves, "oak_leaves", 128, max(32, 128 * leaves.size[1] // leaves.size[0]), green)
    for key, name, ramps in (("daisy-flower-diffuse-02_daisy-flower-diffuse_0", "daisy_head", (ACCENT, GRASS)),
                             ("daisy-flower-diffuse-02_daisy-stem-diffuse_0", "daisy_stem", green),
                             ("daffodil-flower-01_daffodil-flower-yellow_0", "daffodil_head", (ACCENT, GRASS)),
                             ("daffodil-flower-01_daffodil-stem-01-diffuse_0", "daffodil_stem", green),
                             ("grass-bushes-02_grass-stylized-02_0", "grass_blades", green),
                             ("plant-ground-green-01_plant-ground-green-01_0", "rosette", green)):
        image = base_color_image(pack[key])
        export_texture(image, name, 64, max(16, 64 * image.size[1] // image.size[0]), ramps)
    atlas = base_color_image(next(o for n, o in psx.items() if n.startswith("SM_Spring_Tree_Type_3")))
    export_texture(atlas, "far_cards", 256, 256, (FOREST, GRASS, BARK, HAZE))
    print("TEXTURES", {n: tuple(base_color_image(o).size) for n, o in pack.items() if "tree-stylized-04" in n or "daisy-flower-diffuse-02" in n})


# ---------------------------------------------------------------- preview renders

def preview_material(name, image_path, alpha):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    nodes = material.node_tree.nodes
    shader = nodes["Principled BSDF"]
    texture = nodes.new("ShaderNodeTexImage")
    texture.image = bpy.data.images.load(image_path, check_existing=True)
    texture.interpolation = "Closest"
    material.node_tree.links.new(texture.outputs["Color"], shader.inputs["Base Color"])
    if alpha:
        material.node_tree.links.new(texture.outputs["Alpha"], shader.inputs["Alpha"])
        material.surface_render_method = "DITHERED"
    return material


def render_preview(objects, path):
    scene = bpy.context.scene
    for obj in bpy.data.objects:
        if obj.type == "MESH":
            obj.hide_render = obj not in objects
    points = [obj.matrix_world @ Vector(c) for obj in objects for c in obj.bound_box]
    low = Vector([min(p[i] for p in points) for i in range(3)])
    high = Vector([max(p[i] for p in points) for i in range(3)])
    camera = scene.camera
    camera.data.ortho_scale = max(high.x - low.x, (high.z - low.z) * 1.25) * 1.08
    camera.location = ((low.x + high.x) / 2, low.y - 30.0, (low.z + high.z) / 2)
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def render_previews(groups):
    scene = bpy.context.scene
    for engine in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE"):
        try:
            scene.render.engine = engine
            break
        except TypeError:
            pass
    scene.render.resolution_x, scene.render.resolution_y = 480, 400
    world = bpy.data.worlds.new("sky")
    world.color = (0.5, 0.6, 0.66)
    scene.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.rotation_euler = (math.radians(35), 0.0, math.radians(-30))
    scene.collection.objects.link(sun)
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    camera.data.type = "ORTHO"
    camera.rotation_euler = (math.radians(90), 0.0, 0.0)
    scene.collection.objects.link(camera)
    scene.camera = camera
    textures = {"cherry_wood": "bark_cherry", "cherry_foliage": "blossoms", "oak_wood": "bark_oak", "oak_foliage": "oak_leaves",
                "pine_wood": "bark_pine", "pine_foliage": "needles", "daisy_head": "daisy_head", "daisy_stem": "daisy_stem",
                "daffodil_head": "daffodil_head", "daffodil_stem": "daffodil_stem", "grass_clump": "grass_blades", "rosette": "rosette"}
    for obj_name, texture in textures.items():
        obj = bpy.data.objects[obj_name]
        obj.data.materials.clear()
        obj.data.materials.append(preview_material(obj_name, OUT + texture + ".png", "wood" not in obj_name))
    for name, members in groups.items():
        render_preview([bpy.data.objects[m] for m in members], PREVIEW + "/" + name + ".png")


# ---------------------------------------------------------------- build

def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(OUT, exist_ok=True)
    pack = import_meshes(LOW_POLY)
    psx = import_meshes(PSX)
    rng = random.Random(7)
    export_textures(pack, psx)
    export(OUT + "cherry.glb", cherry(pack, rng))
    export(OUT + "oak.glb", oak(pack, rng))
    export(OUT + "pine.glb", pine(rng))
    export(OUT + "forest.glb", forest(rng, psx))
    export(OUT + "small_plants.glb", small_plants(pack, rng))
    if PREVIEW:
        render_previews({"cherry": ["cherry_wood", "cherry_foliage"], "cherry_bare": ["cherry_wood"],
                         "oak": ["oak_wood", "oak_foliage"], "oak_bare": ["oak_wood"],
                         "pine": ["pine_wood", "pine_foliage"], "pine_bare": ["pine_wood"],
                         "flowers": ["daisy_head", "daisy_stem", "daffodil_head", "daffodil_stem", "grass_clump", "rosette"]})
    print("BUILD DONE")


main()
