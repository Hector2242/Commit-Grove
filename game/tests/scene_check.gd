extends SceneTree
## Send all writes to a disposable save prefix. Never save into the practice slots.
const Main := preload("res://main.tscn")
const Store := preload("res://save_store.gd")
const PixelView := preload("res://world/pixel_view.gd")
const PlantKit := preload("res://world/plants/plant_kit.gd")
var failures := 0


func check(ok: bool, reason: String) -> void:
	print("PASS  " if ok else "FAIL  ", reason)
	if not ok:
		failures += 1


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	preload("res://world/wildlife/visitors.gd").fixed_seed = 21
	var lab = Main.instantiate()
	var prefix := "user://scene-test-%d" % Time.get_ticks_usec()
	lab.store = Store.new(prefix)
	root.add_child(lab)
	await process_frame
	lab.advance(1)
	lab.advance(30)
	var main_tree: Node3D = lab.world.garden_view.trees[0]
	var before := [main_tree.age, main_tree.position, main_tree.stage]
	for index in [0, 1, 2]:
		lab.change_species(index)
		await process_frame
	var saved = Store.new(prefix).restore()
	check(saved.active_days() == 31 and saved.species == "Pine" and lab.store.prefix == prefix,
		"UI actions, three species and save round-trip")
	check(before[0] == 31 and before[2] == "young" and main_tree.age == 31 and main_tree.position == before[1] and main_tree.species == "Pine",
		"a species swap keeps the main tree's age, stage and place")
	var flowers := 0
	for layer in lab.world.garden_view.layers.values():
		flowers += layer.multimesh.instance_count
	check(flowers > 0, "the founding flower patches are drawn by day 31 (%d flower parts)" % flowers)
	var camera: Node3D = lab.world.get_node("Camera")
	check(Vector2(camera.position.x, camera.position.z) == lab.world.CAMERA_SPOT, "world.gd CAMERA_SPOT matches the Camera node")
	check_layout(lab.world)
	check_rocks(lab.world)
	check_forest(lab.world)
	check_kit()
	check_palette()
	check_pixel_sizes()
	for path in [lab.store.slot(0), lab.store.slot(1), lab.store.backup_path()]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	quit(1 if failures else 0)


## The forest keeps clear of the waterfall and of the hill behind the main tree, and uses every outline.
func check_forest(world) -> void:
	var forest = world.get_node("Forest")
	var intruders := []
	for outline in forest.OUTLINES:
		if not forest.spots.has(outline):
			intruders.append("no " + outline)
			continue
		for tree: Transform3D in forest.spots[outline]:
			# The dwarf firs above the falls have places of their own.
			if forest.KRUMMHOLZ.any(func(fir: Array) -> bool: return Vector2(fir[1], fir[2]).distance_to(Vector2(tree.origin.x, tree.origin.z)) < 0.01):
				continue
			if not forest.good_ground(world.terrain, Vector2(tree.origin.x, tree.origin.z)):
				intruders.append("%s at (%.1f, %.1f)" % [outline, tree.origin.x, tree.origin.z])
	check(intruders.is_empty(), "every forest outline is used, all on allowed ground %s" % [intruders.slice(0, 3)])


## Every species and growth stage has its meshes and materials.
func check_kit() -> void:
	var missing := []
	for species in ["Cherry", "Oak", "Pine"]:
		for stage in PlantKit.TREE_PARTS:
			for part: Array in PlantKit.tree_parts(species, stage):
				if part[0] == null or part[1] == null:
					missing.append("%s %s" % [species, stage])
	for species in ["Daisy", "Daffodil"]:
		for stage in ["seed", "sprout", "leaves", "bloom"]:
			for part: Array in PlantKit.flower_parts(species, stage):
				if part[0] == null or part[1] == null:
					missing.append("%s %s" % [species, stage])
	check(missing.is_empty(), "every tree and flower stage has a mesh and a material %s" % [missing])


## Guards the composition against a repainted heightmap that floods the tree or drains the pool.
func check_layout(world) -> void:
	var terrain = world.terrain
	var tree_ground: float = terrain.height_at(world.TREE_SPOT.x, world.TREE_SPOT.y)
	check(tree_ground > 0.5, "the tree stands on dry ground (%.2f m)" % tree_ground)
	var foam: Vector3 = world.get_node("Foam").position
	var pool: float = terrain.height_at(foam.x, foam.z)
	check(pool < -0.3, "the waterfall lands in water (ground %.2f m)" % pool)
	check(terrain.height_at(-2.0, -3.0) < -1.5, "the middle of the lake is deep")
	check(world.meadow_cover(0) == 0.0 and world.meadow_cover(21) == 1.0, "the meadow is bare on day 0 and full on day 21")


## Every rock rests on the ground and shows above it. None hides the waterfall or crowds the tree.
## Reads rocks.spots, the placements the rocks were merged from.
func check_rocks(world) -> void:
	var terrain = world.terrain
	var rocks = world.get_node("Rocks")
	var problems := {"floats": [], "buried": [], "blocks the waterfall": [], "crowds the tree": []}
	var count := 0
	for mesh_name in rocks.spots:
		var shape: AABB = rocks.kit[mesh_name].get_aabb()
		for rock: Transform3D in rocks.spots[mesh_name]:
			var size := rock.basis.get_scale().y
			var spot := Vector2(rock.origin.x, rock.origin.z)
			var ground: float = terrain.height_at(spot.x, spot.y)
			var top := rock.origin.y + shape.size.y * size
			var radius := 0.5 * maxf(shape.size.x, shape.size.z) * size
			var label := "%s at (%.1f, %.1f)" % [mesh_name, spot.x, spot.y]
			count += 1
			if rock.origin.y > ground + 0.05:
				problems["floats"].append(label)
			if top < maxf(ground, 0.0) + 0.25 * shape.size.y * size:
				problems["buried"].append(label)
			if absf(spot.x - world.FALLS_X) < 1.1 + radius and spot.y > -15.5 and spot.y < -11.0 and top > 0.3:
				problems["blocks the waterfall"].append(label)
			if spot.distance_to(world.TREE_SPOT) < 1.5 + radius:
				problems["crowds the tree"].append(label)
	check(count > 40, "rocks were placed (%d)" % count)
	for problem in problems:
		check(problems[problem].is_empty(), "no rock %s %s" % [problem, problems[problem].slice(0, 4)])


## Every texture pixel is one of the palette's colors, so the world keeps one consistent look.
func check_palette() -> void:
	var allowed := {}
	var palette: Image = load("res://art/palette.png").get_image()
	for y in palette.get_height():
		for x in palette.get_width():
			if palette.get_pixel(x, y).a > 0.0:
				allowed[palette.get_pixel(x, y).to_html(false)] = true
	var textures := 0
	var strays := []
	var files := []
	for folder in ["res://art/textures/", "res://art/plants/"]:
		for file in DirAccess.get_files_at(folder):
			# The leaves of the crowns are gray on purpose. plant.gdshader gives them their greens.
			if file.ends_with(".png") and file != "leaf_puffs.png":
				files.append(folder + file)
	for file: String in files:
		textures += 1
		var image: Image = load(file).get_image()
		if image == null or image.is_empty():
			strays.append(file + " did not load")
			continue
		for y in image.get_height():
			for x in image.get_width():
				var color := image.get_pixel(x, y).to_html(false)
				if image.get_pixel(x, y).a > 0.0 and not allowed.has(color):
					strays.append("%s (%d, %d) #%s" % [file, x, y, color])
	check(textures >= 19 and strays.is_empty(), "all %d ground and plant textures use only palette colors %s" % [textures, strays.slice(0, 3)])


func check_pixel_sizes() -> void:
	check(PixelView.pixel_size(Vector2i(1920, 1080), 216) == 5
		and PixelView.view_size(Vector2i(1920, 1080), 5) == Vector2i(384, 216), "1080p shows 384x216 at 5x")
	check(PixelView.pixel_size(Vector2i(1920, 1080), 270) == 4
		and PixelView.view_size(Vector2i(1920, 1080), 4) == Vector2i(480, 270), "1080p shows 480x270 at 4x")
	check(PixelView.pixel_size(Vector2i(2560, 1440), 270) == 5
		and PixelView.view_size(Vector2i(2560, 1440), 5) == Vector2i(512, 288), "1440p keeps whole pixels")
	check(PixelView.view_size(Vector2i(1366, 768), PixelView.pixel_size(Vector2i(1366, 768), 216)) == Vector2i(342, 192),
		"an odd width rounds up instead of leaving a blank strip")
