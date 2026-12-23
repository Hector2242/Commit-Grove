"""Install local wildlife for Commit Grove. Run before importing the Godot project."""
import argparse
import json
import struct
import subprocess
from pathlib import Path

LOCAL_MODELS = {
    "ducks": "low_polly_ducks",
    "squirrel": "low_poly_3d_squirrel",
    "turtle": "seaturtle_-_animated_low_poly",
}
FILES = {
    **LOCAL_MODELS,
    "wolf": "wolf_with_animations",
    "raccoon": "low-poly_racoon_run_animation",
    "owl": "lowpoly_owl_-_px_poly_paint_script_for_3ds_max",
    "bat": "lowpoly_bats_flying_to_moon",
}
DEST = Path(__file__).resolve().parents[1] / "game/art/night_local"


def prepare(scene, kind):
    if kind == "wolf":
        # Convert the old diffuse/specular texture slots before Godot import.
        scene["nodes"][63].pop("mesh")
        scene["meshes"].pop()
        for material in scene["materials"]:
            legacy = material.pop("extensions", {}).get("KHR_materials_pbrSpecularGlossiness", {})
            paint = {"metallicFactor": 0, "roughnessFactor": 1}
            if "diffuseTexture" in legacy:
                paint["baseColorTexture"] = legacy["diffuseTexture"]
            else:
                paint["baseColorFactor"] = legacy.get("diffuseFactor", [1, 1, 1, 1])
            material.pop("occlusionTexture", None)
            material["pbrMetallicRoughness"] = paint
        scene.pop("extensionsRequired", None)
        scene.pop("extensionsUsed", None)
        scene["materials"][0]["alphaMode"] = "MASK"
        scene["materials"][0]["alphaCutoff"] = 0.35
    if kind in ("owl", "bat"):
        # These uploads are still scenes. Keep one animal in its original
        # coordinates for the articulated wing and head shaders.
        scene["meshes"] = scene["meshes"][:1]
        scene["nodes"] = [{"name": kind, "mesh": 0}]
        scene["scenes"] = [{"nodes": [0]}]
        scene["scene"] = 0
        scene.pop("skins", None)
        attributes = scene["meshes"][0]["primitives"][0]["attributes"]
        for key in ("JOINTS_0", "WEIGHTS_0", "TEXCOORD_1"):
            attributes.pop(key, None)
        scene["materials"][0].pop("emissiveTexture", None)
    # Drop all unused maps, including the large specular/glossiness maps.
    images, textures = [], []
    for material in scene["materials"]:
        material.pop("emissiveTexture", None)
        material.pop("normalTexture", None)
        material.pop("occlusionTexture", None)
        paint = material["pbrMetallicRoughness"]
        paint.pop("metallicRoughnessTexture", None)
        entry = paint.get("baseColorTexture")
        if entry:
            source = scene["textures"][entry["index"]]["source"]
            entry["index"] = len(images)
            textures.append({"source": len(images)})
            images.append(scene["images"][source])
    scene["images"], scene["textures"] = images, textures


def pack(source, kind):
    raw = source.read_bytes()
    if raw[:4] != b"glTF":
        raise ValueError(source)
    n = struct.unpack_from("<I", raw, 12)[0]
    scene = json.loads(raw[20:20+n])
    binary = raw[28+n:]
    if any("uri" in resource for resource in scene["buffers"] + scene["images"]):
        raise ValueError("Expected a self-contained model")
    prepare(scene, kind)
    # Compact the binary chunk, retaining only referenced buffer views.
    if kind == "bat":
        primitive = scene["meshes"][0]["primitives"][0]
        chosen = [primitive["indices"], *primitive["attributes"].values()]
        scene["accessors"] = [scene["accessors"][i] for i in chosen]
        primitive["indices"] = 0
        for i, key in enumerate(primitive["attributes"], 1):
            primitive["attributes"][key] = i
    data = bytearray()
    views, mapping = [], {}
    for obj in scene["accessors"] + scene["images"]:
        old = obj["bufferView"]
        if old not in mapping:
            view = dict(scene["bufferViews"][old])
            offset = view.get("byteOffset", 0)
            view["byteOffset"] = len(data)
            data += binary[offset:offset + view["byteLength"]]
            data += bytes(-len(data) % 4)
            mapping[old] = len(views)
            views.append(view)
        obj["bufferView"] = mapping[old]
    scene["bufferViews"] = views
    scene["buffers"] = [{"byteLength": len(data)}]
    header = json.dumps(scene, separators=(",", ":")).encode()
    header += b" " * (-len(header) % 4)
    glb = struct.pack("<4sIII4s", b"glTF", 2, len(header)+len(data)+28, len(header), b"JSON")
    glb += header + struct.pack("<I4s", len(data), b"BIN\0") + data
    path = DEST / (kind + ".glb")
    path.write_bytes(glb)
    print(path.name, len(glb))


def import_pack(executable):
    # Let Godot generate its own import files and UIDs. Limit the two large
    # wolf textures at import time so the original downloads stay untouched.
    command = [str(executable.resolve()), "--headless", "--path", str(DEST.parents[1]), "--import"]
    subprocess.run(command, check=True)
    changed = False
    for name in ("wolf_0.png.import", "wolf_1.jpg.import"):
        path = DEST / name
        if path.is_file():
            options = path.read_text(encoding="utf-8")
            if "process/size_limit=0\n" in options:
                options = options.replace("process/size_limit=0\n", "process/size_limit=1024\n")
                path.write_text(options, encoding="utf-8")
                changed = True
    if changed:
        subprocess.run(command, check=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("--godot", type=Path, help="Path to the Godot executable for immediate import")
    args = parser.parse_args()
    DEST.mkdir(parents=True, exist_ok=True)
    for kind, stem in FILES.items():
        files = [args.source / (stem + suffix + ".glb") for suffix in ("", "(1)", " (1)")]
        path = next((file for file in files if file.is_file()), None)
        if path:
            if kind in LOCAL_MODELS:
                (DEST / (kind + ".glb")).write_bytes(path.read_bytes())
                print("Installed", kind)
            else:
                pack(path, kind)
        else:
            print("Skipped", stem)
    if args.godot:
        import_pack(args.godot)
