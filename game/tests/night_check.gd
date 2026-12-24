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
	preload("res://world/wildlife/visitors.gd").fixed_seed = 534
	var desktop := Preview.new()
	root.add_child(desktop)
	var store := Store.new("user://night-test-%d" % Time.get_ticks_usec())
	desktop.add_screen(Rect2i(0, 0, 960, 540), store)
	var main = desktop.primary
	var visitors = main.visitors
	var world = main.world
	world.paused = true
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
		check(visitors.bear.visible and visitors.buck.visible and visitors.bear.life.bed>0.99
			and visitors.buck.life.bed>0.99 and visitors.near_frog.visible,
			"night finds the day animals asleep in view and the pond still active")
		check_routes(night, world)
		check_twilight(visitors, world)
	else:
		check(visitors.bear.visible and visitors.buck.visible, "missing pack keeps the existing wildlife")
	desktop.apply_lighting("day")
	world.paused = false
	# A drink on the way, and a detour round the bear.
	for i in 3600:
		world.time += 0.05
		world.sync_sky()
		visitors.sample(world.time)
	world.paused = true
	check(visitors.minds["Bear"].action!="sleep" and visitors.minds["Buck"].action!="sleep" and not night.hunting, "daylight gets the herd up and sends the wolf home (%.2f, %.2f, %s %s)" %
		[visitors.bear.life.bed,visitors.buck.life.bed,visitors.minds["Buck"].action,visitors.minds.get("Bear").action])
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
	var lookouts := {}
	for i in 5001:
		var t: float = start + i/25.0
		world.time = t
		world.sync_sky()
		visitors.sample(t)
		for actor in [night.wolf,night.raccoon]:
			if not actor:
				continue
			var at: Vector3 = actor.position
			# Between the lowest and the highest ground under its feet. At the foot of the cliff that is a lot.
			var low_foot := INF
			var high_foot := -INF
			for foot: Vector2 in [Vector2.ZERO,Vector2(0.6,0.0),Vector2(-0.6,0.0),Vector2(0.0,0.6),Vector2(0.0,-0.6)]:
				var ground: float = world.terrain.height_at(at.x+foot.x,at.z+foot.y)
				low_foot = minf(low_foot,ground)
				high_foot = maxf(high_foot,ground)
			# The raccoon stands in the shallows to wash.
			var dry := 0.02 if actor==night.wolf else -0.16
			var planted := at.y>dry and at.y>low_foot-0.12 and at.y<high_foot+0.12
			if not planted:
				print("      %s stands at %s over ground from %.2f to %.2f" % [actor.name,at.snappedf(0.01),low_foot,high_foot])
			floor_ok = floor_ok and planted
			for rock in Rocks.PLACED:
				var delta := Vector2(at.x-rock[1],at.z-rock[2])
				if delta.length()<=rock[3]*0.43+0.09:
					print("      %s is %.2f m from the middle of %s" % [actor.name,delta.length(),rock[0]])
				safe = safe and delta.length()>rock[3]*0.43+0.09
			if old.has(actor):
				var moved: float = old[actor].distance_to(at)
				if moved>=0.30:
					print("      jump of %.2f m at %.1f s" % [moved,t-start])
				smooth = smooth and moved<0.30
				traveled[actor] = traveled.get(actor,0.0)+moved
			old[actor] = at
			# What happens inside the den stays there.
			if not actor.visible:
				old.erase(actor)
		if night.owl:
			if night.owl_state == "perched" and night.owl.position.distance_to(night.seat)<0.10:
				at_rest = true
				lookouts[night.seat.snappedf(0.5)] = true
			diving_on_prey = diving_on_prey or night.diving
			if old.has(night.owl):
				if old[night.owl].distance_to(night.owl.position)>=0.36:
					print("      owl jump of %.2f m, %s" % [old[night.owl].distance_to(night.owl.position),night.owl_state])
				smooth = smooth and old[night.owl].distance_to(night.owl.position)<0.36
			old[night.owl] = night.owl.position
		for bat in night.bats:
			low = minf(low,bat.position.y)
			if old.has(bat):
				if old[bat].distance_to(bat.position)>=0.39:
					print("      bat jump of %.2f m" % old[bat].distance_to(bat.position))
				smooth = smooth and old[bat].distance_to(bat.position)<0.39
			old[bat] = bat.position
	if night.wolf or night.raccoon:
		check(floor_ok and safe,"night foraging stays on dry ground and clear of boulders")
		check(smooth and traveled.values().max()>3.0,"night animals move without discontinuities")
	if night.owl:
		check(at_rest and diving_on_prey and lookouts.size()>1,"the owl hunts from more than one lookout (%d)" % lookouts.size())
	if not night.bats.is_empty():
		check(low>0.28 and night.bat_captures>before,"bats catch live insects above the water")
	world.paused = true


## Evening comes while the clock runs. The wolf is out before the last deer has lain down.
func check_twilight(visitors, world) -> void:
	var night: Night = visitors.night
	world.paused = false
	var shared := false
	var hour := 17.0
	while hour < 23.5:
		hour += 0.004
		world.time += 0.05
		world.lighting.sample(hour)
		world.sync_sky()
		visitors.sample(world.time)
		shared = shared or (night.hunting and visitors.buck.life.bed<0.5)
	world.paused = true
	if night.wolf:
		check(shared,"twilight leaves time for deer to notice the wolf")
		var wolf_at := night.wolf.position
		for i in 60:
			world.lighting.sample(20.0+i*0.02)
			world.sync_sky()
			visitors.sample(world.time)
		check(night.wolf.position.is_equal_approx(wolf_at),"paused lighting updates preserve wolf position")
