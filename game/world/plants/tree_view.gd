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
## Stages that reuse the same wood. Only their leaves are swapped.
const WOODY := ["sapling", "young", "mature"]
## Seconds a growth step takes on screen, and a step that swaps the meshes.
const GROW_SECONDS := 1.8
const CHANGE_SECONDS := 3.6

var species := ""
var age := -99
## No two trees grow alike. The main tree keeps the shape it was modeled with.
var figure := Vector3.ONE
var stage := ""
var parts: Array[Node3D] = []
## The previous stage. It stays on screen until the new one has grown over it.
var leaving: Array[Node3D] = []
var tween: Tween


## Shows the tree at `new_age` earned days. With `animate`, it grows there over a moment.
func show_age(new_species: String, new_age: int, animate: bool) -> void:
	var new_stage := Garden.tree_stage(new_age)
	var target := (figure if new_stage in WOODY else Vector3.ONE) * stage_scale(new_stage, new_age)
	var changed := new_species != species or new_stage != stage
	if tween:
		tween.kill()
	drop_leaving()
	age = new_age
	if not animate or stage.is_empty():
		if changed:
			species = new_species
			stage = new_stage
			remove_parts(parts)
			build_parts()
		restore_leaves()
		scale = target
		return
	if not changed:
		tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(self, "scale", target, GROW_SECONDS)
		return
	var same_wood := new_species == species and stage in WOODY and new_stage in WOODY
	var before := scale
	leaving = parts
	parts = []
	species = new_species
	stage = new_stage
	build_parts()
	if same_wood:
		# One trunk is enough. The old leaves thin out from the rim while the
		# new crown opens from the heart outward.
		leaving[0].hide()
	else:
		scale = target
	var step := grow_over.bind(before, target, same_wood)
	step.call(0.0)
	tween = create_tween()
	tween.tween_method(step, 0.0, 1.0, CHANGE_SECONDS)
	tween.tween_callback(func() -> void:
		drop_leaving()
		restore_leaves())


func grow_over(t: float, before: Vector3, target: Vector3, same_wood: bool) -> void:
	if same_wood:
		scale = before.lerp(target, smoothstep(0.0, 1.0, t))
		for i in range(1, parts.size()):
			unfurl(parts[i], smoothstep(0.05, 0.92, t))
		for i in range(1, leaving.size()):
			unfurl(leaving[i], 1.0 - smoothstep(0.42, 0.86, t))
		return
	# A seedling is replaced whole. The new shoot rises through the old one.
	for part in parts:
		part.scale = Vector3.ONE * lerpf(0.12, 1.0, smoothstep(0.12, 1.0, t))
	for part in leaving:
		var left := 1.0 - smoothstep(0.1, 0.7, t)
		part.visible = left > 0.0
		part.scale = before / target * maxf(left, 0.001)


## Open or close a crown from its heart. The material is shared by every tree
## of the species, so a crown gets its own copy only while it is changing.
func unfurl(part: Node3D, amount: float) -> void:
	if part is CPUParticles3D:
		return
	if not part.has_meta("shared"):
		var box: AABB = part.mesh.get_aabb()
		var own: ShaderMaterial = part.material_override.duplicate()
		own.set_shader_parameter("crown", Vector4(0.0, box.get_center().y, 0.0, maxf(box.size.x, maxf(box.size.y, box.size.z)) * 0.5))
		part.set_meta("shared", part.material_override)
		part.material_override = own
	part.material_override.set_shader_parameter("unfurl", amount)


func restore_leaves() -> void:
	for part in parts:
		part.scale = Vector3.ONE
		if part.has_meta("shared"):
			part.material_override = part.get_meta("shared")
			part.remove_meta("shared")


func drop_leaving() -> void:
	remove_parts(leaving)


func remove_parts(old: Array[Node3D]) -> void:
	for part in old:
		part.hide()
		if part is CPUParticles3D:
			part.emitting = false
			part.set_process(false)
		part.queue_free()
	old.clear()


func build_parts() -> void:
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
