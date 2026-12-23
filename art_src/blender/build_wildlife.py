"""Blender 5.2 background build. The optional argument after -- is the source directory."""
import json
import struct
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
PACK = Path(sys.argv[sys.argv.index("--") + 1]) if "--" in sys.argv else ROOT / "art_src/packs"
OUTPUT = ROOT / "game/art/wildlife"
OUTPUT.mkdir(parents=True, exist_ok=True)


def coat_marks(model, data):
    """Widen the pale bib and rump in bind space so markings follow the skin."""
    def offset(accessor):
        return model["bufferViews"][accessor["bufferView"]]["byteOffset"] + accessor.get("byteOffset", 0)

    for part in model["meshes"][0]["primitives"]:
        position = model["accessors"][part["attributes"]["POSITION"]]
        color = model["accessors"][part["attributes"]["COLOR_0"]]
        assert position["componentType"] == color["componentType"] == 5126
        assert color["type"] == "VEC4"
        base = offset(position)
        tint = offset(color)
        stride = model["bufferViews"][position["bufferView"]].get("byteStride", 12)
        color_step = model["bufferViews"][color["bufferView"]].get("byteStride", 16)
        points = []
        coat_uv = bytearray()
        for i in range(position["count"]):
            x, y, z = struct.unpack_from("<3f", data, base + i * stride)
            lateral, forward, up = abs(x) * 100, -y * 100, z * 100
            # The skin moves before the vertex shader runs. Store the coat's
            # grain in the rest pose so it follows the legs and bending neck.
            if part["material"] == 1:
                coat_uv.extend(struct.pack("<2f", forward + lateral * 0.37, up + lateral * 0.48))
            bib = up > 2.14 and up < 3.48 and forward > 0.465 * up + 0.28
            tail = forward < -1.33 and up > 2.08 and up < 2.69
            belly = -0.95 < forward < 0.78 and 1.61 < up < 1.98 and lateral < 0.43
            pale = float(bib or tail or belly)
            # Preserve the eye's dark center at the native pixel scale.
            if part["material"] in (4, 5, 6):
                forward = 2.09 + (forward - 2.09) * 1.39
                up = 3.91 + (up - 3.91) * 1.42
                struct.pack_into("<3f", data, base + i * stride, x * 1.035, -forward / 100, up / 100)
            points.append(struct.unpack_from("<3f", data, base + i * stride))
            struct.pack_into("<4f", data, tint + i * color_step, pale, min(1, max(0, up / 3)), 0, 1)
        if coat_uv:
            part["attributes"]["TEXCOORD_0"] = len(model["accessors"])
            model["accessors"].append({"bufferView": len(model["bufferViews"]), "componentType": 5126,
                                       "type": "VEC2", "count": position["count"]})
            model["bufferViews"].append({"buffer": 0, "byteOffset": len(data), "byteLength": len(coat_uv)})
            data.extend(coat_uv)
            model["buffers"][0]["byteLength"] = len(data)
        # glTF requires the exact bounds of the stored float32 coordinates.
        position["min"] = [min(axis) for axis in zip(*points)]
        position["max"] = [max(axis) for axis in zip(*points)]


def deer():
    """Keep the bind matrices and authored keyframes intact, dropping duplicate and combat clips."""
    data = (PACK / "Deer by Quaternius - T6Cs7tmMHJ.glb").read_bytes()
    length, = struct.unpack_from("<I", data, 12)
    model = json.loads(data[20:20 + length])
    geometry = data[28 + length:]
    keep = {"Idle", "Walk", "Eating"}
    model["animations"] = [a for a in model["animations"] if a["name"] in keep]
    assert {a["name"] for a in model["animations"]} == keep
    refs = []
    for animation in model["animations"]:
        for sampler in animation["samplers"]:
            refs.extend([(sampler, "input"), (sampler, "output")])
    for mesh in model["meshes"]:
        for part in mesh["primitives"]:
            refs.append((part, "indices"))
            refs.extend((part["attributes"], key) for key in part["attributes"])
    refs.extend((skin, "inverseBindMatrices") for skin in model["skins"])
    accessors = sorted({obj[key] for obj, key in refs})
    remap = {old: new for new, old in enumerate(accessors)}
    for obj, key in refs:
        obj[key] = remap[obj[key]]
    model["accessors"] = [model["accessors"][i] for i in accessors]
    views = []
    buffer = bytearray()
    used = {}
    for accessor in model["accessors"]:
        old = accessor["bufferView"]
        if old not in used:
            used[old] = len(views)
            view = model["bufferViews"][old]
            start = view.get("byteOffset", 0)
            view["byteOffset"] = len(buffer)
            buffer.extend(geometry[start:start + view["byteLength"]])
            buffer.extend(bytes(-len(buffer) % 4))
            views.append(view)
        accessor["bufferView"] = used[old]
    model["bufferViews"] = views
    model["buffers"] = [{"byteLength": len(buffer)}]
    coat_marks(model, buffer)
    header = json.dumps(model, separators=(",", ":")).encode()
    header += b" " * (-len(header) % 4)
    total = 28 + len(header) + len(buffer)
    (OUTPUT / "deer.glb").write_bytes(
        struct.pack("<4sIII4s", b"glTF", 2, total, len(header), b"JSON") + header
        + struct.pack("<I4s", len(buffer), b"BIN\0") + buffer)


def save(name, body):
    bpy.ops.object.select_all(action="SELECT")
    bpy.context.view_layer.objects.active = body
    if len(bpy.context.selected_objects) > 1:
        bpy.ops.object.join()
    body.name = name
    body.data.name = name
    body.data.materials.clear()
    bpy.ops.object.shade_flat()
    bpy.ops.export_scene.gltf(filepath=str(OUTPUT / (name + ".glb")), export_format="GLB",
                              export_materials="NONE", export_texcoords=False, export_animations=False)


def eye(position, scale):
    # Extra geometry keeps the eyes legible when the animal is only a few pixels tall.
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=1, location=position)
    bpy.context.object.scale = scale


def bear():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(PACK / "Black bear by Poly by Google - 56ym_pyVnel.glb"))
    body = next(o for o in bpy.context.scene.objects if o.type == "MESH")
    # Weld the split flat faces before rounding the skull and shoulders.
    mesh = bmesh.new()
    mesh.from_mesh(body.data)
    bmesh.ops.remove_doubles(mesh, verts=list(mesh.verts), dist=0.001)
    for vertex in mesh.verts:
        x, y, z = vertex.co
        if -y > 7.1:
            cheek = min(1, (-y - 7.1) / 1.4)
            vertex.co.x *= 1 + cheek * (0.56 if z < 7.85 else 0.12)
            if -y > 8.4 and z < 7.1:
                vertex.co.z += 0.26 * (-y - 8.4)
    mesh.to_mesh(body.data)
    mesh.free()
    bpy.context.view_layer.objects.active = body
    modifier = body.modifiers.new("Soften silhouette", "SUBSURF")
    modifier.levels = 1
    bpy.ops.object.modifier_apply(modifier=modifier.name)

    # The jaw still meets the fish at the original bite point.
    eye((0, -8.79, 6.59), (1.03, 1.04, 0.84))
    eye((0, -9.61, 6.83), (0.65, 0.47, 0.43))
    for side in [-1, 1]:
        eye((1.71 * side, -7.01, 8.86), (0.69, 0.52, 0.74))
        eye((1.69 * side, -7.41, 8.92), (0.43, 0.17, 0.46))
        # Set the eyes just proud of the face, even if the skull is reshaped.
        found, hit, _, _ = body.ray_cast((side * 1.13, -12, 7.63), (0, 1, 0))
        assert found
        eye(hit, (0.245, 0.195, 0.216))
    save("bear", body)


def frog():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.wm.stl_import(filepath=str(PACK / "frog-without-roc.stl"))
    body = bpy.context.object
    # The STL has Y up and faces -X. Rest the toes on the lily pad.
    for point in body.data.vertices:
        x, y, z = point.co
        point.co = z, x, y + 0.349
    decimate = body.modifiers.new("Pond scale", "DECIMATE")
    decimate.ratio = 0.035
    bpy.ops.object.modifier_apply(modifier=decimate.name)
    for side in [-1, 1]:
        eye((0.148 * side, -0.303, 0.636), (0.111, 0.118, 0.111))
    save("frog", body)


def antlers():
    """Tapered, asymmetrical tines in deer rest space. The game binds them to the head."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for side in [-1, 1]:
        def point(x, y, z):
            return Vector((side * x, -y, z + (0.04 if side < 0 else 0)))

        root = point(0.13, 1.91, 3.98)
        brow = point(0.27, 1.93, 4.32)
        fork = point(0.60, 1.64, 4.68)
        beam = point(0.70, 1.23, 4.87)
        for start, end, r1, r2 in [
            (root, brow, 0.106, 0.082), (brow, fork, 0.089, 0.074),
            (fork, beam, 0.078, 0.064), (beam, point(0.80, 1.10, 5.30), 0.072, 0.025),
            (brow, point(0.27, 2.25, 4.78), 0.074, 0.023),
            (fork, point(0.64, 1.76, 5.27), 0.067, 0.027),
            (beam, point(0.86, 0.95, 5.00), 0.065, 0.023)
        ]:
            axis = end - start
            bpy.ops.mesh.primitive_cone_add(vertices=5, radius1=r1 * 1.32, radius2=max(0.060, r2 * 1.28),
                                            depth=axis.length + 0.045, location=(start + end) / 2)
            bpy.context.object.rotation_euler = axis.to_track_quat("Z", "Y").to_euler()
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    save("antlers", bpy.context.object)


deer()
bear()
frog()
antlers()
