extends Node3D
## Draws the garden from garden.gd. Every tree gets a tree_view.gd node. Flowers are drawn in layers,
## one MultiMesh per mesh and material, so hundreds of flowers cost a handful of draw calls.
## When a day is earned, plants that changed stage grow for a moment and new seeds fly to where they
## landed. A jump of many days plays one short catch-up instead of every missed step.
const Garden := preload("res://garden.gd")
const TreeView := preload("res://world/plants/tree_view.gd")
const PlantKit := preload("res://world/plants/plant_kit.gd")
const GROW_SECONDS := 0.8
const FLIGHT_SECONDS := 1.6
## Limit visible flights, even during a multi-day import.
const MAX_FLIGHTS := 3
const LEAVES_SIZE := 0.75

var terrain: Node
var garden: RefCounted
## Tree views by plant id.
var trees := {}
## The stage each flower showed last time, by plant id.
var flower_stages := {}
## Seconds each growing flower has been growing, by plant id.
var growing := {}
## Plants whose seed is still in the air.
var flying := {}
## MultiMesh layers by mesh and material.
var layers := {}


func show_garden(new_garden: RefCounted, main_species: String, landed: Array, animate: bool) -> void:
	clear_flights()
	growing.clear()
	if new_garden != garden:
		for tree in trees.values():
			tree.hide()
			tree.queue_free()
		trees.clear()
		flower_stages.clear()
	garden = new_garden
	for plant in garden.plants:
		if plant.kind == "tree":
			show_tree(plant, main_species, animate)
		else:
			var stage := Garden.flower_stage(plant.age(garden.day))
			if animate and flower_stages.get(plant.id, stage) != stage:
				growing[plant.id] = 0.0
			flower_stages[plant.id] = stage
	if animate:
		var choices := []
		var camera := get_viewport().get_camera_3d()
		var bounds := get_viewport().get_visible_rect().grow(-8.0)
		for event: Dictionary in landed:
			if event.day != garden.day:
				continue
			var finish := ground_at(plant_by_id(event.plant).spot)
			if camera and bounds.has_point(camera.unproject_position(finish)):
				choices.append([finish.z, event])
		choices.sort_custom(func(a, b): return a[0] > b[0])
		for i in mini(MAX_FLIGHTS, choices.size()):
			fly_seed(choices[i][1])
	draw_flowers()


func show_tree(plant, main_species: String, animate: bool) -> void:
	var view: Node3D = trees.get(plant.id)
	if view == null:
		view = TreeView.new()
		add_child(view)
		view.position = ground_at(plant.spot)
		# The main tree keeps its authored turn so its long limb reaches over the lake.
		view.rotation.y = 0.0 if plant.id == 0 else randomish(plant.id) * TAU
		trees[plant.id] = view
	var species: String = plant.species if plant.species != "" else main_species
	# A green canopy is reversible. The saved child and its descendants stay Cherry.
	if species == "Cherry" and main_species != "Cherry":
		species = "Oak"
	view.show_age(species, plant.age(garden.day), animate)


## Writes every flower into the layer for its stage's meshes. Unused layers are emptied.
func draw_flowers() -> void:
	var batches := {}
	for plant in garden.plants:
		if plant.kind != "flower" or flying.has(plant.id):
			continue
		var stage: String = flower_stages[plant.id]
		var size := (0.85 + 0.3 * randomish(plant.id + 7)) * (LEAVES_SIZE if stage == "leaves" else 1.0)
		if growing.has(plant.id):
			size *= lerpf(0.35, 1.0, ease(growing[plant.id] / GROW_SECONDS, 0.5))
		# Keep the flowers, with shorter stems along the bear's path.
		var path := Vector2(clampf(plant.spot.x, -3.5, 2.6), -11.4)
		size *= lerpf(0.38, 1.0, smoothstep(0.80, 1.48, plant.spot.distance_to(path)))
		var place := Transform3D(Basis(Vector3.UP, randomish(plant.id) * TAU).scaled(Vector3.ONE * size), ground_at(plant.spot))
		for part: Array in PlantKit.flower_parts(plant.species, stage):
			var key := "%d:%d" % [part[0].get_instance_id(), part[1].get_instance_id()]
			if not batches.has(key):
				batches[key] = [part[0], part[1], []]
			batches[key][2].append(place)
	for key in layers:
		if not batches.has(key):
			layers[key].multimesh.instance_count = 0
	for key in batches:
		var layer: MultiMeshInstance3D = layers.get(key)
		if layer == null:
			layer = MultiMeshInstance3D.new()
			layer.multimesh = MultiMesh.new()
			layer.multimesh.transform_format = MultiMesh.TRANSFORM_3D
			layer.multimesh.mesh = batches[key][0]
			layer.material_override = batches[key][1]
			layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(layer)
			layers[key] = layer
		var places: Array = batches[key][2]
		layer.multimesh.instance_count = places.size()
		for i in places.size():
			layer.multimesh.set_instance_transform(i, places[i])


## A seed arcs from its parent's flower or crown to where it landed, then waits there to sprout.
func fly_seed(event: Dictionary) -> void:
	var parent = plant_by_id(event.parent)
	var child = plant_by_id(event.plant)
	var start := ground_at(parent.spot) + Vector3.UP * (0.35 if parent.kind == "flower" else 4.5)
	var finish := ground_at(child.spot)
	var seed_card := MeshInstance3D.new()
	seed_card.mesh = PlantKit.mesh("seed")
	seed_card.material_override = PlantKit.material("sprout")
	seed_card.scale = Vector3.ONE * 1.6
	add_child(seed_card)
	var arc := func(t: float) -> void:
		seed_card.position = start.lerp(finish, t) + Vector3.UP * sin(t * PI) * (0.5 + start.y - finish.y) * 0.4
	var tween := create_tween()
	flying[child.id] = [tween, seed_card]
	tween.tween_method(arc, 0.0, 1.0, FLIGHT_SECONDS).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(func() -> void:
		seed_card.queue_free()
		flying.erase(child.id)
		draw_flowers())


func clear_flights() -> void:
	for flight in flying.values():
		flight[0].kill()
		flight[1].hide()
		flight[1].queue_free()
	flying.clear()


func _process(delta: float) -> void:
	if growing.is_empty():
		return
	for id in growing.keys():
		growing[id] += delta
		if growing[id] >= GROW_SECONDS:
			growing.erase(id)
	draw_flowers()


func plant_by_id(id: int):
	for plant in garden.plants:
		if plant.id == id:
			return plant
	return null


func ground_at(spot: Vector2) -> Vector3:
	return Vector3(spot.x, terrain.height_at(spot.x, spot.y), spot.y)


## A repeatable number from 0 to 1 for a plant id, used for its turn and size.
static func randomish(id: int) -> float:
	return fposmod(sin(id * 12.9898 + 4.1) * 43758.5453, 1.0)
