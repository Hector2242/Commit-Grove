extends SceneTree
## Rules for dates, saves and the garden. No scene and no rendering, only logic and temporary files.
const Grove := preload("res://grove.gd")
const Practice := preload("res://practice.gd")
const SaveStore := preload("res://save_store.gd")
const Garden := preload("res://garden.gd")
const Terrain := preload("res://world/terrain/terrain.gd")
var failures := 0
## The real ground heights, loaded without a scene, so the garden's rules see the actual land.
var land: Node


class AllWater:
	func height_at(_x: float, _z: float) -> float:
		return -1.0

	func steepness_at(_x: float, _z: float) -> float:
		return 0.0


func check(ok: bool, reason: String) -> void:
	print("PASS  " if ok else "FAIL  ", reason)
	if not ok:
		failures += 1


func _initialize() -> void:
	land = Terrain.new()
	land.load_heights(load(Terrain.HEIGHTMAP_PATH))
	check_dates_and_recovery()
	check_growth_stages()
	check_garden_rules()
	check_save_versions()
	land.free()
	quit(1 if failures else 0)


func check_dates_and_recovery() -> void:
	var grove := Grove.new()
	check(grove.earn_day(20261220), "first commit earns a day")
	check(not grove.earn_day(20261220) and grove.active_days() == 1, "duplicate ignored")
	check(grove.earn_day(20261227) and grove.active_days() == 2, "breaks cost nothing")
	check(not grove.earn_day(20260229) and grove.earn_day(20280229), "leap days validated")
	grove = Grove.new()
	Practice.advance(grove, 186)
	check(grove.tree_age(174) == 12 and grove.tree_age(0) == 186, "independent ages")
	Practice.advance(grove, 900)
	check(grove.active_days() == 1086, "no cap at day 30 or 365")
	grove.species = "Pine"
	var prefix := temp_prefix("test")
	var store := SaveStore.new(prefix)
	var garden := grown(grove.active_days(), grove.species)
	check(store.save(grove, garden), "first snapshot")
	Practice.advance(grove, 1)
	garden.grow_to(grove.active_days(), grove.species, land)
	check(store.save(grove, garden), "second snapshot")
	var latest := SaveStore.new(prefix).restore()
	check(latest.active_days() == 1087 and latest.species == "Pine", "restore after restart")
	write(store.slot(0), "{")
	var fallback := SaveStore.new(prefix).restore()
	check(fallback.active_days() == 1086, "recover from a truncated latest file")
	write(store.slot(0), '{"version":4}')
	var reader := SaveStore.new(prefix)
	reader.restore()
	check(not reader.save(grove, garden), "preserve unknown future versions")
	clean(prefix)


func check_growth_stages() -> void:
	var expected := {0: "seed", 1: "leaves", 3: "leaves", 4: "stem", 11: "stem", 12: "sapling",
		24: "sapling", 25: "young", 44: "young", 45: "mature", 1000: "mature"}
	var wrong := []
	for age: int in expected:
		if Garden.tree_stage(age) != expected[age]:
			wrong.append("%d is %s" % [age, Garden.tree_stage(age)])
	check(wrong.is_empty(), "tree stages turn on ages 1, 4, 12, 25 and 45 %s" % [wrong])
	check(Garden.flower_stage(-1) == "seed" and Garden.flower_stage(0) == "sprout" and Garden.flower_stage(2) == "leaves"
		and Garden.flower_stage(5) == "bloom" and Garden.flower_stage(900) == "bloom", "flowers: seed, sprout, leaves on 2, bloom on 5")
	var garden := grown(174)
	var late := garden.add_plant("tree", "Oak", Vector2(-12.0, -5.0), 174, -1)
	garden.grow_to(186, "Cherry", land)
	check(late.age(garden.day) == 12 and Garden.tree_stage(late.age(garden.day)) == "sapling" and garden.plants[0].age(garden.day) == 186,
		"a tree planted after 174 earned days is a 12-day sapling on day 186")


func check_garden_rules() -> void:
	var at_once := grown(40)
	at_once.grow_to(70, "Cherry", land)
	var day_by_day := grown(40)
	for day in range(41, 71):
		day_by_day.grow_to(day, "Cherry", land)
	check(snapshot(at_once) == snapshot(day_by_day), "+30 days at once grows exactly what thirty +1 days grow")

	var kept := grown(60)
	var reloaded := Garden.new()
	reloaded.read(JSON.parse_string(JSON.stringify(kept.to_dict())))
	kept.grow_to(90, "Cherry", land)
	reloaded.grow_to(90, "Cherry", land)
	check(snapshot(kept) == snapshot(reloaded), "saving and reloading changes nothing that grows later")

	var before := snapshot(kept)
	var landed := kept.grow_to(90, "Cherry", land)
	check(landed.is_empty() and snapshot(kept) == before, "a repeated day count grows nothing")

	var sprouting := grown(20)
	var event := {}
	for day in range(21, 80):
		var seeds := sprouting.grow_to(day, "Cherry", land)
		if not seeds.is_empty():
			event = seeds[0]
			break
	var child = find(sprouting, event.get("plant", -1))
	var waits: bool = child != null and Garden.flower_stage(child.age(sprouting.day)) == "seed" and child.planted_on == event.day + 1
	sprouting.grow_to(sprouting.day + 1, "Cherry", land)
	check(waits and Garden.flower_stage(child.age(sprouting.day)) == "sprout",
		"a seed that lands waits on the ground and sprouts on the next earned day")

	var drowned := Garden.new()
	drowned.grow_to(0, "Cherry", AllWater.new())
	drowned.add_plant("flower", "Daisy", Vector2(0.0, 0.0), 0, -1)
	drowned.grow_to(30, "Cherry", AllWater.new())
	check(drowned.plants.size() == 2 and drowned.lost_seeds > 0, "seeds with nowhere to land are skipped safely (%d lost)" % drowned.lost_seeds)

	var oaks := grown(45, "Oak")
	var first_offspring = null
	for day in range(46, 400):
		oaks.grow_to(day, "Oak", land)
		first_offspring = first_tree_child(oaks)
		if first_offspring != null:
			break
	var spot: Vector2 = first_offspring.spot if first_offspring != null else Vector2.ZERO
	oaks.grow_to(oaks.day + 60, "Pine", land)
	check(first_offspring != null and first_offspring.species == "Oak" and first_offspring.spot == spot and oaks.plants[0].species == "",
		"after a species swap, an existing seedling keeps its own species and place")

	var started := Time.get_ticks_msec()
	var thousand := grown(1000)
	var seconds := (Time.get_ticks_msec() - started) / 1000.0
	check(thousand.count("flower") <= Garden.MAX_FLOWERS and thousand.count("tree") <= Garden.MAX_TREES and thousand.count("flower") > 100,
		"day 1,000: %d flowers and %d trees, within limits, simulated in %.1f s" % [thousand.count("flower"), thousand.count("tree"), seconds])
	var misplaced := []
	for plant in thousand.plants:
		if plant.id == 0:
			continue
		var ground: float = land.height_at(plant.spot.x, plant.spot.y)
		if ground < 0.28 or land.steepness_at(plant.spot.x, plant.spot.y) > 0.3 or Garden.OPEN_GROUND.has_point(plant.spot):
			misplaced.append(plant.id)
		if plant.kind == "tree" and (thousand.in_view_lane(plant.spot, Garden.World.FALLS_SPOT) or thousand.in_view_lane(plant.spot, Garden.World.TREE_SPOT)):
			misplaced.append(plant.id)
	check(misplaced.is_empty(), "every plant grew on dry, gentle, allowed ground %s" % [misplaced.slice(0, 5)])


func check_save_versions() -> void:
	var prefix := temp_prefix("garden")
	var grove := Grove.new()
	Practice.advance(grove, 40)
	var garden := Garden.new()
	garden.grow_to(40, grove.species, land)
	var store := SaveStore.new(prefix)
	store.save(grove, garden)
	var reader := SaveStore.new(prefix)
	reader.restore()
	check(snapshot(reader.garden) == snapshot(garden), "the garden survives a save and restore")
	clean(prefix)

	var old := '{"version":1,"revision":3,"days":[20260101,20260102,20260104],"species":"Oak"}'
	write(SaveStore.new(prefix).slot(1), old)
	var migrating := SaveStore.new(prefix)
	var restored := migrating.restore()
	check(restored.active_days() == 3 and restored.species == "Oak" and migrating.garden.plants.is_empty(),
		"a version 1 save loads with its dates and species")
	migrating.garden.grow_to(3, restored.species, land)
	check(migrating.save(restored, migrating.garden) and FileAccess.get_file_as_string(migrating.backup_path()) == old,
		"the first version 3 write keeps a copy of the version 1 file")
	var upgraded := SaveStore.new(prefix)
	upgraded.restore()
	check(upgraded.revision == 4 and upgraded.garden.day == 3 and upgraded.old_snapshot == "", "the upgraded save restores as version 3")
	write(migrating.slot(0), '{"version":2,"revision":5,"days":[20260101')
	var recovered := SaveStore.new(prefix)
	check(recovered.restore().active_days() == 3 and recovered.revision == 3, "a truncated version 2 write falls back to the previous snapshot")
	write(migrating.slot(0), '{"version":2,"revision":6,"days":[20260101],"species":"Oak","garden":{"plants":7}}')
	var damaged := SaveStore.new(prefix)
	check(damaged.restore().active_days() == 3 and damaged.warning == "Damaged save detected", "a damaged garden is not trusted")
	clean(prefix)


func grown(days: int, species := "Cherry") -> Garden:
	var garden := Garden.new()
	garden.grow_to(days, species, land)
	return garden


func snapshot(garden: Garden) -> String:
	return JSON.stringify(garden.to_dict())


func find(garden: Garden, id: int):
	for plant in garden.plants:
		if plant.id == id:
			return plant
	return null


func first_tree_child(garden: Garden):
	for plant in garden.plants:
		if plant.kind == "tree" and plant.id != 0:
			return plant
	return null


func temp_prefix(name: String) -> String:
	return "user://%s-%d" % [name, Time.get_ticks_usec()]


func write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func clean(prefix: String) -> void:
	var store := SaveStore.new(prefix)
	for path in [store.slot(0), store.slot(1), store.backup_path()]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
