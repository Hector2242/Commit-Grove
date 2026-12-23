extends Node3D
## The pines on the hills behind the lake, grown in small stands with clearings between them, and a few
## flat far trees from the PSX pack along the distant edge. Each outline is one MultiMesh, so the
## whole forest costs a few draw calls. Older, spreading pines stand in the middle of a stand and
## young, narrow ones at its edge, with the odd leaning pine.
const PlantKit := preload("res://world/plants/plant_kit.gd")
const World := preload("res://world/world.gd")
const OUTLINES := ["narrow", "spreading", "leaning", "standard"]
const FAR_CARDS := ["far_fir_a", "far_fir_b", "far_fir_c", "far_bush"]
const STANDS := 24
const STAND_RADIUS := 4.5
const STAND_GAP := 8.5
const FAR_TREES := 22

## Every tree's transform by outline name. Tests read this.
var spots := {}


func plant(terrain: Node) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var centers: Array[Vector2] = []
	var trees: Array[Vector2] = []
	for attempt in 3000:
		if centers.size() == STANDS:
			break
		var center := Vector2(rng.randf_range(-40.0, 40.0), rng.randf_range(-50.0, -9.5))
		if not good_ground(terrain, center) or near(centers, center, STAND_GAP):
			continue
		centers.append(center)
		for member in rng.randi_range(4, 10):
			var offset := Vector2.ZERO if member == 0 else Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(1.5, STAND_RADIUS)
			var spot := center + offset
			if not good_ground(terrain, spot) or near(trees, spot, 2.2):
				continue
			trees.append(spot)
			var edge := offset.length() / STAND_RADIUS
			var outline := "standard"
			if edge < 0.35 and rng.randf() < 0.6:
				outline = "spreading"
			elif edge > 0.6 and rng.randf() < 0.6:
				outline = "narrow"
			elif rng.randf() < 0.2:
				outline = "leaning"
			var size := rng.randf_range(0.8, 1.1) * lerpf(1.1, 0.75, edge)
			add(outline, Vector3(spot.x, terrain.height_at(spot.x, spot.y) - 0.1, spot.y), rng.randf() * TAU, size)
	for i in FAR_TREES:
		var spot := Vector2(rng.randf_range(-46.0, 46.0), rng.randf_range(-62.0, -42.0))
		var ground: float = terrain.height_at(spot.x, spot.y)
		var toward_camera := World.CAMERA_SPOT - spot
		var card: String = FAR_CARDS[rng.randi() % FAR_CARDS.size()]
		var size := rng.randf_range(2.6, 4.2) * (0.7 if card == "far_bush" else 1.0)
		add(card, Vector3(spot.x, ground - 0.2, spot.y), atan2(-toward_camera.y, toward_camera.x), size)
	# Frame wider desktops beyond the visible margins of the standard view.
	for i in 48:
		var side := -1.0 if i % 2 == 0 else 1.0
		var spot := Vector2(side * rng.randf_range(20.0, 34.0), rng.randf_range(-9.4, 0.5))
		if good_ground(terrain, spot) and not near(trees, spot, 3.2):
			trees.append(spot)
			add(OUTLINES[i % 4], Vector3(spot.x, terrain.height_at(spot.x, spot.y) - 0.1, spot.y),
				rng.randf() * TAU, rng.randf_range(0.70, 1.12))
	for name in spots:
		if name in FAR_CARDS:
			add_child(layer(name, "far_cards", spots[name]))
		else:
			add_child(layer("forest_%s_wood" % name, "forest_wood", spots[name]))
			add_child(layer("forest_%s_needles" % name, "forest_needles", spots[name]))


## High, gentle ground behind the lake, clear of the waterfall and of the hill behind the main tree,
## so the cherry's crown stands against open grass.
func good_ground(terrain: Node, spot: Vector2) -> bool:
	var along_margin := absf(spot.x) >= 20.0 and spot.y >= -9.5
	var behind_lake := spot.y < -9.5 or spot.x < -15.0 or along_margin
	var above_falls := absf(spot.x - World.FALLS_X) < 3.0 and spot.y > -26.0
	var behind_tree := distance_to_line(spot, World.CAMERA_SPOT, World.TREE_SPOT) < 3.5 and spot.y < World.TREE_SPOT.y
	return behind_lake and not above_falls and not behind_tree \
		and terrain.height_at(spot.x, spot.y) > (0.35 if along_margin else 1.0) and terrain.steepness_at(spot.x, spot.y) < 0.35


func add(name: String, base: Vector3, turn: float, size: float) -> void:
	# Keep the new spring clear of trunks and the ridge clear of pine tops.
	if base.x < -12.0 and base.x > -24.0 and base.z > -11.5 and base.z < -3.0:
		return
	var slope := base.x / (World.CAMERA_SPOT.y - base.z)
	if base.z < -14.0 and slope > -0.285 and slope < -0.052:
		return
	if not spots.has(name):
		spots[name] = []
	spots[name].append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * size), base))


func layer(mesh_name: String, material_name: String, transforms: Array) -> MultiMeshInstance3D:
	var instance := MultiMeshInstance3D.new()
	instance.name = mesh_name
	instance.multimesh = MultiMesh.new()
	instance.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	instance.multimesh.mesh = PlantKit.mesh(mesh_name)
	instance.multimesh.instance_count = transforms.size()
	for i in transforms.size():
		instance.multimesh.set_instance_transform(i, transforms[i])
	instance.material_override = PlantKit.material(material_name)
	if material_name == "far_cards":
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


static func near(others: Array[Vector2], spot: Vector2, gap: float) -> bool:
	for other in others:
		if other.distance_to(spot) < gap:
			return true
	return false


## Distance from `spot` to the endless line through `a` and `b`.
static func distance_to_line(spot: Vector2, a: Vector2, b: Vector2) -> float:
	var direction := (b - a).normalized()
	var offset := spot - a
	return absf(offset.x * direction.y - offset.y * direction.x)
