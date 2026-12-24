extends Node3D
## Grass clumps and leafy rosettes from the low-poly pack. Each clump has the meadow cover at which it
## appears, so the meadow fills in as days are earned and no clump ever moves. Clumps gather in drifts,
## thicker near water and rocks and thinner on the open meadow. One MultiMesh per shape.
const PlantKit := preload("res://world/plants/plant_kit.gd")
const World := preload("res://world/world.gd")
const Rocks := preload("res://world/rocks/rocks.gd")
const Garden := preload("res://garden.gd")
const COUNTS := {"grass_clump": 190, "rosette": 40}
## Clumps on the apron at the viewer's feet, which only tall screens show.
const FOREGROUND := {"grass_clump": 26, "rosette": 8}
const AREA := Rect2(-18.0, -14.0, 36.0, 24.0)

var layers := {}
## For each shape, the cover value at which each clump appears, sorted from first to last.
var thresholds := {}
var places := {}
## A clump rises over this much of the cover value.
const RISE := 0.05


func plant(terrain: Node) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var drifts := FastNoiseLite.new()
	drifts.seed = 21
	drifts.frequency = 0.18
	for shape in COUNTS:
		var placed: Array = []
		for attempt in COUNTS[shape] * 40:
			if placed.size() == COUNTS[shape]:
				break
			var spot := Vector2(rng.randf_range(AREA.position.x, AREA.end.x), rng.randf_range(AREA.position.y, AREA.end.y))
			if rng.randf() > liking(terrain, spot, drifts):
				continue
			var size := rng.randf_range(0.7, 1.3)
			# The bear's trail has short, trampled grass along the bank.
			var lane := Vector2(clampf(spot.x, -4.1, 2.8), -11.47)
			size *= lerpf(0.19, 1.0, smoothstep(0.9, 1.54, spot.distance_to(lane)))
			# Leave a similarly short path through the foreground for the deer.
			var trail := Vector2(clampf(spot.x, -4.5, 9.7), 6.94 - spot.x * 0.117)
			size *= lerpf(0.3, 1.0, smoothstep(0.83, 1.47, spot.distance_to(trail)))
			var place := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size),
				Vector3(spot.x, terrain.height_at(spot.x, spot.y) - 0.03, spot.y))
			placed.append([rng.randf() * 0.9 + 0.1 * (drifts.get_noise_2d(spot.x, spot.y) + 1.0) * 0.5, place])
		var feet := RandomNumberGenerator.new()
		feet.seed = 31
		for i in FOREGROUND[shape]:
			var spot := Vector2(feet.randf_range(-11.0, 11.0), feet.randf_range(10.2, 18.0))
			var place := Transform3D(Basis(Vector3.UP, feet.randf() * TAU).scaled(Vector3.ONE * feet.randf_range(0.7, 1.2)),
				Vector3(spot.x, terrain.height_at(spot.x, spot.y) - 0.03, spot.y))
			placed.append([feet.randf() * 0.95, place])
		placed.sort_custom(func(a, b): return a[0] < b[0])
		var instance := MultiMeshInstance3D.new()
		instance.name = shape
		instance.multimesh = MultiMesh.new()
		instance.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		instance.multimesh.mesh = PlantKit.mesh(shape)
		instance.multimesh.instance_count = placed.size()
		thresholds[shape] = []
		places[shape] = []
		for i in placed.size():
			instance.multimesh.set_instance_transform(i, placed[i][1])
			thresholds[shape].append(placed[i][0])
			places[shape].append(placed[i][1])
		instance.material_override = PlantKit.material("grass" if shape == "grass_clump" else shape)
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
		layers[shape] = instance


## 0 to 1: how likely a clump is to grow at a spot. None in water, on sand, on steep ground or under
## rocks; more near water and in drifts; fewer on the open meadow, so it stays calm.
func liking(terrain: Node, spot: Vector2, drifts: FastNoiseLite) -> float:
	var ground: float = terrain.height_at(spot.x, spot.y)
	if ground < 0.32 or terrain.steepness_at(spot.x, spot.y) > 0.32 or spot.distance_to(World.TREE_SPOT) < 1.0:
		return 0.0
	for rock: Array in Rocks.PLACED:
		if spot.distance_to(Vector2(rock[1], rock[2])) < 0.4 * rock[3]:
			return 0.0
	var drift := (drifts.get_noise_2d(spot.x, spot.y) + 1.0) * 0.5
	var near_water := 1.0 if ground < 0.8 else 0.0
	var open := 0.35 if Garden.OPEN_GROUND.has_point(spot) else 1.0
	return clampf((0.25 + 0.6 * drift + 0.3 * near_water) * open, 0.0, 1.0)


## Shows the clumps whose cover value is below `cover`. While the meadow is `spreading`, the newest
## ones are still on their way up.
func show_cover(cover: float, spreading := false) -> void:
	for shape in layers:
		var field: MultiMesh = layers[shape].multimesh
		var due: Array = thresholds[shape]
		var shown := due.bsearch(cover)
		var first := due.bsearch(maxf(0.0, cover - RISE * 1.6))
		for i in range(first, shown):
			var place: Transform3D = places[shape][i]
			var grown := smoothstep(0.0, RISE, cover - float(due[i])) if spreading else 1.0
			field.set_instance_transform(i, place.scaled_local(Vector3(lerpf(0.4, 1.0, grown), maxf(grown, 0.02), lerpf(0.4, 1.0, grown))))
		field.visible_instance_count = shown
