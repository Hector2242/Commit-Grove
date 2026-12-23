extends SceneTree
## Run with or without the optional GLBs. Use an isolated wallpaper tile
## so the clock and all the day changes stay out of the practice save.
const Store := preload("res://save_store.gd")
const Rocks := preload("res://world/rocks/rocks.gd")
const Night := preload("res://world/wildlife/nocturnal.gd")
var failures := 0


class Preview extends "res://desktop.gd":
	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		set_process(false)


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, description: String) -> void:
	print("PASS  " if ok else "FAIL  ", description)
	if not ok:
		failures += 1


func installed(kind: String) -> bool:
	return ResourceLoader.exists(Night.PACK + kind + ".glb")


func run() -> void:
	var desktop := Preview.new()
	root.add_child(desktop)
	var store := Store.new("user://night-test-%d" % Time.get_ticks_usec())
	desktop.add_screen(Rect2i(0, 0, 960, 540), store)
	var main = desktop.primary
	var visitors = main.visitors
	var world = main.world
	world.paused = true
	visitors.session_seed = 534
	var revision: int = store.revision
	desktop.apply_lighting("night")
	main.preview_day(219)
	check(not visitors.night and visitors.buck.visible, "existing wildlife before day 220")
	main.preview_day(220)
	var night: Night = visitors.night
	check(is_instance_valid(night.owl) == installed("owl") and not night.wolf and night.bats.is_empty(),
		"day 220 only admits the local owl")
	main.preview_day(239)
	check(not night.raccoon and night.bats.is_empty(), "day 239 is before the shore milestone")
	main.preview_day(240)
	check(is_instance_valid(night.raccoon) == installed("raccoon") and night.bats.size() == (3 if installed("bat") else 0),
		"day 240 admits raccoon and bats")
	main.preview_day(279)
	check(not night.wolf, "day 279 has no wolf")
	main.preview_day(280)
	check(is_instance_valid(night.wolf) == installed("wolf"), "day 280 admits the local wolf")
	var count := night.get_child_count()
	if night.visible:
		check(not visitors.bear.visible and not visitors.buck.visible and visitors.near_frog.visible,
			"night retires the day animals but keeps the pond active")
		check_routes(night, world)
		check_twilight(visitors, world)
	else:
		check(visitors.bear.visible and visitors.buck.visible, "missing pack keeps the existing wildlife")
	desktop.apply_lighting("day")
	check(visitors.bear.visible and visitors.buck.visible and not night.hunting, "daylight restores the herd")
	visitors.present(280, true)
	desktop.apply_lighting("night")
	check(not visitors.is_processing() and (not night.wolf or night.wolf.visible), "reduced motion still follows lighting")
	main.preview_day(200)
	check(not night.visible and not night.hunting and visitors.bear.visible, "backward preview resets night activity")
	main.preview_day(365)
	check(night.get_child_count() == count, "revisiting a milestone reuses the pack")
	main.preview_day(0)
	check(not visitors.visible and not night.visible, "dry ground hides all residents")
	main.preview_day(-1)
	check(store.revision == revision and main.grove.active_days() == 0, "night previews never credit days")
	quit(1 if failures else 0)


func check_routes(night: Night, world: Node) -> void:
	world.paused = false
	var low := INF
	var at_rest := false
	var diving_on_prey := false
	var floor_ok := true
	var safe := true
	var old := {}
	var traveled := {}
	var smooth := true
	var before := night.bat_captures
	var visitors = world.weather.visitors
	var start: float = world.time
	for i in 1001:
		var t: float = start + i/25.0
		world.time = t
		world.sync_sky()
		visitors.sample(t)
		for actor in [night.wolf,night.raccoon]:
			if not actor:
				continue
			var at: Vector3 = actor.position
			floor_ok = floor_ok and at.y>0.08 and absf(at.y-world.terrain.height_at(at.x,at.z))<0.29
			for rock in Rocks.PLACED:
				var delta := Vector2(at.x-rock[1],at.z-rock[2])
				safe = safe and delta.length()>rock[3]*0.43+0.21
			if old.has(actor):
				var moved: float = old[actor].distance_to(at)
				smooth = smooth and moved<0.30
				traveled[actor] = traveled.get(actor,0.0)+moved
			old[actor] = at
		if night.owl:
			at_rest = at_rest or night.owl.position.distance_to(night.perch)<0.10
			diving_on_prey = diving_on_prey or (night.diving and is_instance_valid(night.owl_prey_node) and night.owl_prey_node.is_visible_in_tree())
		for bat in night.bats:
			low = minf(low,bat.position.y)
			if old.has(bat):
				smooth = smooth and old[bat].distance_to(bat.position)<0.39
			old[bat] = bat.position
	if night.wolf or night.raccoon:
		check(floor_ok and safe,"night foraging stays on dry ground and clear of boulders")
		check(smooth and traveled.values().max()>3.0,"night animals move without discontinuities")
	if night.owl:
		check(at_rest and (night.bats.is_empty() or diving_on_prey),"owl perches and reacts to visible prey")
	if not night.bats.is_empty():
		check(low>0.28 and night.bat_captures>before,"bats catch live insects above the water")
	world.paused = true


func check_twilight(visitors, world) -> void:
	var night: Night = visitors.night
	var shared := false
	var before := night.bat_captures
	var wolf_at := night.wolf.position if night.wolf else Vector3.ZERO
	for i in 241:
		world.lighting.sample(18.0+i*0.02)
		world.sync_sky()
		shared = shared or (night.hunting and visitors.buck.visible)
	if night.wolf:
		check(shared,"twilight leaves time for deer to notice the wolf")
		check(night.wolf.position.is_equal_approx(wolf_at),"paused lighting updates preserve wolf position")
	check(night.bat_captures==before,"paused lighting updates never capture prey")