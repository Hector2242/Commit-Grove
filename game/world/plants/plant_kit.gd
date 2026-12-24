extends RefCounted
## Finds the meshes and materials for every plant and growth stage.
## Meshes come from the Blender build in art/plants/*.glb. Materials are the .tres files in
## world/plants/materials/, so you can tune a plant's look or sway in the Inspector.
const SCENES := ["res://art/plants/cherry.glb", "res://art/plants/oak.glb", "res://art/plants/pine.glb",
	"res://art/plants/small_plants.glb", "res://art/plants/forest.glb"]
const Puffs := preload("res://world/plants/puffs.gd")
const MATERIALS := "res://world/plants/materials/%s.tres"
## The meshes that make each tree stage, as [mesh, material]. "%s" becomes the species in lower case.
const TREE_PARTS := {
	"seed": [["seed_mound", "soil"], ["seed", "sprout"]],
	"leaves": [["sprout_pair", "sprout"], ["grass_patch", "grass"]],
	"stem": [["%s_stem", "sprout"]],
	"sapling": [["%s_wood", "%s_wood"], ["%s_buds", "%s_buds"]],
	"young": [["%s_wood", "%s_wood"], ["%s_foliage_young", "%s_foliage"]],
	"mature": [["%s_wood", "%s_wood"], ["%s_foliage", "%s_foliage"]],
}

static var meshes := {}


## [mesh, material] pairs for one species at one stage.
static func tree_parts(species: String, stage: String) -> Array:
	var result := []
	for part: Array in TREE_PARTS[stage]:
		var mesh_name: String = part[0] % species.to_lower() if "%s" in part[0] else part[0]
		var material_name: String = part[1] % species.to_lower() if "%s" in part[1] else part[1]
		result.append([mesh(mesh_name), material(material_name)])
	return result


static func mesh(mesh_name: String) -> Mesh:
	if meshes.is_empty():
		for path in SCENES:
			if not ResourceLoader.exists(path):
				continue
			var scene: Node = load(path).instantiate()
			for child in scene.find_children("*", "MeshInstance3D"):
				meshes[String(child.name)] = Puffs.rebuild(String(child.name), child.mesh)
			scene.free()
	if not meshes.has(mesh_name):
		push_error("No plant mesh named " + mesh_name)
		return null
	return meshes[mesh_name]


static func material(material_name: String) -> Material:
	return load(MATERIALS % material_name)


## [mesh, material] pairs for one flower species at one stage. The leaves stage reuses the bloom's stem.
static func flower_parts(species: String, stage: String) -> Array:
	var name := species.to_lower()
	match stage:
		"seed":
			return [[mesh("seed"), material("sprout")]]
		"sprout":
			return [[mesh("flower_sprout"), material("sprout")]]
		"leaves":
			return [[mesh(name + "_stem"), material(name + "_stem")]]
	return [[mesh(name + "_stem"), material(name + "_stem")], [mesh(name + "_head"), material(name + "_head")]]
