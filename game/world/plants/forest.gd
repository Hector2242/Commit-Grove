extends Node3D
## The pines on the hills behind the lake, grown in small stands with clearings between them, and a few
## flat far trees from the PSX pack along the distant edge. Each outline is one MultiMesh, so the
## whole forest costs a few draw calls. Older, spreading pines stand in the middle of a stand and
## young, narrow ones at its edge, with the odd leaning pine.
const PlantKit := preload("res://world/plants/plant_kit.gd")
const Snag := preload("res://world/plants/snag.gd")
const World := preload("res://world/world.gd")
const Mirror := preload("res://world/water/mirror.gd")
const OUTLINES := ["narrow", "spreading", "leaning", "standard"]
const FAR_CARDS := ["far_fir_a", "far_fir_b", "far_fir_c", "far_bush"]
const STANDS := 24
const STAND_RADIUS := 4.5
const STAND_GAP := 8.5
const FAR_TREES := 22
## Dwarf firs on the hills behind the falls: outline, x, z and size.
const KRUMMHOLZ := [
	["narrow", -3.4, -26.4, 0.20], ["standard", -2.0, -25.6, 0.17], ["narrow", -1.7, -23.9, 0.14], ["standard", -4.9, -28.6, 0.22],
	["narrow", -6.4, -41.0, 0.26], ["standard", -5.2, -42.6, 0.30], ["narrow", -4.1, -41.8, 0.22], ["narrow", -9.6, -45.0, 0.28],
	["standard", -12.6, -36.0, 0.25], ["narrow", -11.7, -37.0, 0.19], ["narrow", 0.2, -44.0, 0.33], ["standard", 1.2, -46.2, 0.40],
	# Down the flank beside the falls, where the slope stands against the distance.
	["narrow", -0.9, -34.0, 0.27], ["standard", -0.3, -30.2, 0.23], ["narrow", -1.4, -29.0, 0.17], ["narrow", 0.4, -26.0, 0.22],
	["standard", 0.9, -22.4, 0.18], ["narrow", -0.1, -21.4, 0.13], ["narrow", 1.5, -19.6, 0.20],
	["narrow", -2.5, -23.2, 0.15], ["standard", -2.0, -27.8, 0.20], ["narrow", -2.3, -35.6, 0.25], ["narrow", -1.7, -39.0, 0.30]]

## Every tree's transform by outline name. Tests read this.
var spots := {}
var snag := Snag.new()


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
	plant_wings(terrain, trees)
	# Wind keeps the firs up on the hills small. They give the slopes a scale.
	for fir: Array in KRUMMHOLZ:
		var spot := Vector2(fir[1], fir[2])
		if not spots.has(fir[0]):
			spots[fir[0]] = []
		spots[fir[0]].append(Transform3D(Basis(Vector3.UP, fir[2] * 7.0).scaled(Vector3(1.15, 1.0, 1.15) * fir[3]), Vector3(spot.x, terrain.height_at(spot.x, spot.y) - 0.05, spot.y)))
	snag.name = "Snag"
	add_child(snag)
	snag.stand(terrain)
	for name in spots:
		if name in FAR_CARDS:
			var cards := layer(name, "far_cards", spots[name])
			cards.layers = Mirror.HIDDEN
			add_child(cards)
			continue
		var tall := PlantKit.mesh("forest_%s_needles" % name).get_aabb().end.y
		var in_pond: Array = spots[name].filter(func(tree: Transform3D) -> bool: return Mirror.could_show(tree.origin, tall * tree.basis.y.length(), 1.8))
		for part in ["wood", "needles"]:
			var stand := layer("forest_%s_%s" % [name, part], "forest_" + part, spots[name])
			stand.layers = Mirror.HIDDEN
			add_child(stand)
			if not in_pond.is_empty():
				# The pond holds a handful of these firs. It need not be drawn the whole forest.
				var image := layer("forest_%s_%s" % [name, part], "forest_" + part, in_pond)
				image.name = "Mirrored_%s_%s" % [name, part]
				image.layers = Mirror.ONLY
				image.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(image)


## Firs that found a crack in the cliff to grow from, no taller than a goat. `ledges` are the spots where
## the goats stand. The firs keep to the ends, out of their way.
func cling(ledges: Array[Vector3]) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 23
	var rooted := {}
	for i in ledges.size():
		if i % 3 == 1:
			continue
		var side := -1.0 if dice.randf() < 0.5 else 1.0
		for k in dice.randi_range(1, 2):
			var spot := ledges[i] + Vector3(side * dice.randf_range(1.25, 1.75), -0.30 - 0.12 * k, -0.30 - 0.15 * k)
			var outline: String = ["narrow", "standard", "leaning"][dice.randi() % 3]
			if not rooted.has(outline):
				rooted[outline] = []
			rooted[outline].append(Transform3D(Basis(Vector3.UP, dice.randf() * TAU).scaled(Vector3(1.25, 1.0, 1.25) * dice.randf_range(0.085, 0.145)), spot))
	for outline in rooted:
		for part in ["wood", "needles"]:
			var bush := layer("forest_%s_%s" % [outline, part], "forest_" + part, rooted[outline])
			bush.name = "Cliff_%s_%s" % [outline, part]
			add_child(bush)


## Stands on the outer banks that only an ultrawide screen can see. Each side has its own layers, so
## the renderer skips them on every ordinary screen.
func plant_wings(terrain: Node, trees: Array[Vector2]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for side: float in [-1.0, 1.0]:
		var wing := {}
		for stand in 13:
			# The left hill hides everything past its crest, so its stands climb the near face.
			var center := Vector2(rng.randf_range(-41.0, -29.0), rng.randf_range(-13.0, 4.0)) if side < 0.0 \
				else Vector2(rng.randf_range(31.0, 78.0), rng.randf_range(-34.0, 5.0))
			for member in rng.randi_range(2, 6):
				var spot := center + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 5.0)
				if absf(spot.x) < 25.0 or terrain.steepness_at(spot.x, spot.y) > 0.35 or near(trees, spot, 2.9):
					continue
				# Leave the foreground slope open.
				if spot.y > (4.5 if side < 0.0 else -4.0) and absf(spot.x) < 36.0:
					continue
				trees.append(spot)
				var outline: String = OUTLINES[rng.randi() % 4]
				if not wing.has(outline):
					wing[outline] = []
				wing[outline].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.72, 1.1)),
					Vector3(spot.x, terrain.bank_height_at(spot.x, spot.y) - 0.1, spot.y)))
		for outline in wing:
			for part in ["wood", "needles"]:
				var trunk_layer := layer("forest_%s_%s" % [outline, part], "forest_" + part, wing[outline])
				trunk_layer.name = "Wing%s_%s_%s" % ["L" if side < 0.0 else "R", outline, part]
				trunk_layer.layers = Mirror.HIDDEN
				add_child(trunk_layer)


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
