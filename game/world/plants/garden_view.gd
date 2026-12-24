extends Node3D
## Draws the garden from garden.gd. Every tree gets a tree_view.gd node. Flowers are drawn in layers,
## one MultiMesh per mesh and material, so hundreds of flowers cost a handful of draw calls.
## When a day is earned, plants that changed stage grow for a moment and new seeds fly to where they
## landed. A jump of many days plays one short catch-up instead of every missed step.
const Garden := preload("res://garden.gd")
const TreeView := preload("res://world/plants/tree_view.gd")
const PlantKit := preload("res://world/plants/plant_kit.gd")
const GROW_SECONDS := 1.65
## Neighbours start up to this much later, so a bed never rises as one.
const STAGGER := 0.6
const FLIGHT_SECONDS := 1.6
## Limit visible flights, even during a multi-day import.
const MAX_FLIGHTS := 3
const LEAVES_SIZE := 0.75

var terrain: Node
var garden: RefCounted
## Tree views by plant id.
var trees := {}
## Slim and tall, low and spreading, and something in between, for the trees around the main one.
const FIGURES := [Vector3(0.94, 1.06, 0.94), Vector3(0.92, 1.52, 0.92), Vector3(1.18, 0.88, 1.18)]
## The stage each flower showed last time, by plant id.
var flower_stages := {}
## All the flowers in one commit share the same clock.
var growth_time := 0.0
var growing := {}
# Cache only the instance slots that are changing. Seed landings may
# reassign slots, so draw_flowers refreshes this list with each batch.
var moving: Array = []
## Plants whose seed is still in the air.
var flying := {}
## MultiMesh layers by mesh and material.
var layers := {}


## `same_grove` says that a new garden object is a later day of the one on screen, so its plants
## keep growing from where they stand.
func show_garden(new_garden: RefCounted, main_species: String, landed: Array, animate: bool, same_grove := false) -> void:
	clear_flights()
	growth_time = 0.0
	growing.clear()
	if new_garden != garden and not (same_grove and still_standing(new_garden)):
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
			if animate and flower_stages.get(plant.id, "") != stage:
				growing[plant.id] = true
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


## True when every tree on screen is also in `later`, at the same spot.
func still_standing(later: RefCounted) -> bool:
	if garden == null:
		return false
	var spots := {}
	for plant in later.plants:
		spots[plant.id] = plant.spot
	for plant in garden.plants:
		if spots.get(plant.id) != plant.spot:
			return false
	return true


func show_tree(plant, main_species: String, animate: bool) -> void:
	var view: Node3D = trees.get(plant.id)
	if view == null:
		view = TreeView.new()
		add_child(view)
		view.position = ground_at(plant.spot)
		# The main tree keeps its authored turn so its long limb reaches over the lake.
		view.rotation.y = 0.0 if plant.id == 0 else randomish(plant.id) * TAU
		view.figure = FIGURES[trees.size() % FIGURES.size()] if plant.id != 0 else Vector3.ONE
		trees[plant.id] = view
	var species: String = plant.species if plant.species != "" else main_species
	# A green canopy is reversible. The saved child and its descendants stay Cherry.
	if species == "Cherry" and main_species != "Cherry":
		species = "Oak"
	view.show_age(species, plant.age(garden.day), animate)


func flower_size(plant) -> float:
	# Keep the flowers, with shorter stems along the bear's path.
	var path := Vector2(clampf(plant.spot.x, -3.5, 2.6), -11.4)
	return (0.85 + 0.3 * randomish(plant.id + 7)) * lerpf(0.38, 1.0, smoothstep(0.80, 1.48, plant.spot.distance_to(path)))


## Writes every flower into the layer for its stage's meshes. Unused layers are emptied.
func draw_flowers() -> void:
	moving.clear()
	var batches := {}
	for plant in garden.plants:
		if plant.kind != "flower" or flying.has(plant.id):
			continue
		var stage: String = flower_stages[plant.id]
		var size := flower_size(plant) * (LEAVES_SIZE if stage == "leaves" else 1.0)
		var place := Transform3D(Basis(Vector3.UP, randomish(plant.id) * TAU).scaled(Vector3.ONE * size), ground_at(plant.spot))
		for part: Array in PlantKit.flower_parts(plant.species, stage):
			var key := "%d:%d" % [part[0].get_instance_id(), part[1].get_instance_id()]
			if not batches.has(key):
				batches[key] = [part[0], part[1], []]
			batches[key][2].append([plant.id, place])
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
			var id: int = places[i][0]
			var transform_at_root: Transform3D = places[i][1]
			if not growing.has(id):
				layer.multimesh.set_instance_transform(i, transform_at_root)
				continue
			var bounds := layer.multimesh.mesh.get_aabb()
			var pivot := bounds.get_center() if bounds.position.y > 0.2 else Vector3.ZERO
			moving.append([layer.multimesh, i, transform_at_root, id, pivot])
	animate_flowers()


func animate_flowers() -> void:
	for slot in moving:
		var id: int = slot[3]
		var start: Transform3D = slot[2]
		var center: Vector3 = slot[4]
		var t := maxf(0.0, growth_time - STAGGER * randomish(id + 31)) / GROW_SECONDS
		var bloom: bool = flower_stages[id] == "bloom"
		var height := lerpf(LEAVES_SIZE if bloom else 0.38, 1.0, smoothstep(0.0, 0.74, t))
		var spread := lerpf(LEAVES_SIZE if bloom else 0.24, 1.0, smoothstep(0.07, 0.94, t))
		var stem := Vector3(spread, height, spread)
		var size := stem
		# Raise the head with the stem. Only unfold its petals after the
		# stem is nearly at full height. Delay neighbouring blooms slightly.
		if center != Vector3.ZERO:
			var open := smoothstep(0.35 + 0.2 * randomish(id), 1.0, t)
			size = Vector3(open, sqrt(open), open).max(Vector3.ONE * 0.005)
		var pose := Transform3D(Basis.from_scale(size), center * (stem - size))
		slot[0].set_instance_transform(slot[1], start * pose)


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
	growth_time += delta
	animate_flowers()
	if growth_time >= GROW_SECONDS + STAGGER:
		growing.clear()
		moving.clear()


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
