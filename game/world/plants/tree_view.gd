extends Node3D
## One tree, drawn at the stage its age has reached. garden_view.gd makes one for every tree.
## From the sapling stage on, each stage reuses the same wood from the Blender build, scaled down,
## so a young tree already has the bend and forks of the grown one.
const Garden := preload("res://garden.gd")
const PlantKit := preload("res://world/plants/plant_kit.gd")
const Petals := preload("res://world/plants/petals.gd")
## Size compared with the grown tree on a stage's first and last day.
## The first stages are drawn a little larger than life, so they read at wallpaper size.
const STAGE_SCALE := {"seed": [1.4, 1.4], "leaves": [1.3, 1.7], "stem": [1.0, 1.6],
	"sapling": [0.26, 0.4], "young": [0.48, 0.8], "mature": [1.0, 1.0]}
## Seconds a growth step takes on screen.
const GROW_SECONDS := 0.9

var species := ""
var age := -99
var stage := ""
var parts: Array[Node3D] = []
var tween: Tween


## Shows the tree at `new_age` earned days. With `animate`, it grows there over a moment.
func show_age(new_species: String, new_age: int, animate: bool) -> void:
	var new_stage := Garden.tree_stage(new_age)
	var target := Vector3.ONE * stage_scale(new_stage, new_age)
	if new_species != species or new_stage != stage:
		species = new_species
		stage = new_stage
		build_parts()
		if animate:
			scale = target * 0.7
	age = new_age
	if tween:
		tween.kill()
	if animate:
		tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tween.tween_property(self, "scale", target, GROW_SECONDS)
	else:
		scale = target


func build_parts() -> void:
	for part in parts:
		part.hide()
		if part is CPUParticles3D:
			part.emitting = false
			part.set_process(false)
		part.queue_free()
	parts.clear()
	for mesh_and_material in PlantKit.tree_parts(species, stage):
		var part := MeshInstance3D.new()
		part.mesh = mesh_and_material[0]
		part.material_override = mesh_and_material[1]
		add_child(part)
		parts.append(part)
	if species == "Cherry" and stage in ["young", "mature"]:
		var petals := Petals.new()
		petals.add_to_group("pausable")
		petals.setup(parts[-1].mesh)
		add_child(petals)
		parts.append(petals)


static func stage_scale(stage_name: String, tree_age: int) -> float:
	var span: Array = STAGE_SCALE[stage_name]
	var first: int = Garden.stage_start(Garden.TREE_STAGES, stage_name)
	var last: int = Garden.stage_end(Garden.TREE_STAGES, stage_name)
	var progress := 1.0 if last <= first else clampf(float(tree_age - first) / (last - first), 0.0, 1.0)
	return lerpf(span[0], span[1], progress)
