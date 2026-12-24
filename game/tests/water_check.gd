extends SceneTree

const Pond := preload("res://world/wildlife/pond.gd")
const Run := preload("res://world/ecology/run.gd")
const Terrain := preload("res://world/terrain/terrain.gd")
const SAMPLE := 1.0 / 30.0

var failures := 0


func _initialize() -> void:
	verify.call_deferred()


func check(condition: bool, message: String) -> void:
	if condition:
		print("PASS  ",message)
	else:
		failures += 1
		push_error(message)


func verify() -> void:
	var land := Terrain.new()
	root.add_child(land)
	verify_run(land)
	var caught := 0
	var escaped := 0
	for seed_value in [42,0,7,87,106,222]:
		var results := verify_hunt(seed_value)
		caught += results.x
		escaped += results.y
	check(caught>0 and escaped>0, "Living insects produce both catches and escapes (%d caught, %d escaped)" % [caught,escaped])
	if failures == 0:
		print("Water ecology checks passed")
	quit(1 if failures > 0 else 0)


func verify_run(land: Node3D) -> void:
	var run := Run.new()
	root.add_child(run)
	run.setup(7)
	run.terrain = land
	# Along the far bank, where the bear stands, and as far as it looks.
	var origins := [Vector3(1.31, 0.0, -11.15), Vector3(-1.9, 0.0, -10.4), Vector3(4.4, 0.0, -9.6), Vector3(6.4, 0.0, -7.2)]
	var seen_school := false
	var seen_fry := false
	var caught := false
	var continuous := true
	var held_before_unlock := true
	var last_id := -1
	var was_visible := false
	var previous := Vector3.ZERO
	for frame in 3900:
		var t := frame * SAMPLE
		var unlocked := t >= 20.0
		run.sample(t, unlocked, null, 1.0)
		if not unlocked:
			held_before_unlock = held_before_unlock and run.adults == 0 and run.misses == 0 and run.juveniles == 0
		var swimmer := run.population[0]
		var rendered := run.fish[0].position
		if swimmer.id == last_id and was_visible and run.fish[0].visible:
			if rendered.distance_to(previous) >= 0.31:
				print("      fish moved %.2f m at %.2f s while %s (jump %.2f, leap %.2f)" % [rendered.distance_to(previous), t, swimmer.mode, swimmer.jump, swimmer.leap])
			continuous = continuous and rendered.distance_to(previous) < 0.31
		last_id = swimmer.id
		was_visible = run.fish[0].visible
		previous = rendered
		seen_school = seen_school or run.density >= 2
		if run.juveniles > 0:
			seen_fry = seen_fry or run.adults > 0
		if not caught and unlocked and t > 52.0:
			var prey := -1
			for origin: Vector3 in origins:
				prey = maxi(prey, run.prey_at(origin, 2.7, 0.0))
			if prey >= 0:
				var contact := run.prey_position(prey)
				var visible_target := false
				for actor in run.fish:
					visible_target = visible_target or (actor.visible and actor.position.is_equal_approx(contact))
				check(visible_target, "A predator sees the fish at its rendered point")
				check(not run.take_prey(prey, contact + Vector3.ONE, 0.10), "A miss preserves the live fish")
				caught = run.take_prey(prey, contact, 0.10)
				check(run.prey_position(prey) == Vector3.INF, "A hit removes only the selected live fish")
	check(held_before_unlock, "Lake fish do not migrate before their unlock")
	check(seen_school and caught and continuous, "The school gathers and its fish swim to the catch point without snapping (%s, %s, %s)" % [seen_school, caught, continuous])
	check(run.adults > 0 and run.misses > 0 and seen_fry, "Brood follows successful ascents and other fish fail at the rapids")
	var frozen := run.fish[0].position
	run.sample(run.last_time, true, null, 1.0)
	check(run.fish[0].position.is_equal_approx(frozen), "Repeating a sample does not advance swimming")
	run.sample(0.0, true, null, 1.0)
	check(run.adults == 0 and run.spawned.is_empty(), "Rewinding clears prior breeding state")
	run.free()


func verify_hunt(seed_value: int) -> Vector2i:
	var pond := Pond.new()
	root.add_child(pond)
	pond.setup(Vector2(-5.4, -1.16), Vector2(1.58, -0.26), 0.38, 9.7, seed_value)
	var landed := {}
	var attempts := {}
	var resolved := Vector2i.ZERO
	var removed := true
	var alive := true
	for frame in 3300:
		pond.pose(frame * SAMPLE)
		landed[pond.hop_to] = true
		var flies := pond.flies
		if flies.resolved and not attempts.has(flies.contact):
			attempts[flies.contact] = flies.hit
			if flies.hit:
				resolved.x += 1
				removed = removed and flies.point(flies.target)==Vector3.INF
			else:
				resolved.y += 1
				alive = alive and flies.point(flies.target)!=Vector3.INF
	check(landed.size()>=3, "The frog uses several reachable pads")
	check(resolved.x>0 and removed, "A captured fly no longer belongs to the swarm")
	check(alive, "A miss leaves a live, moving insect in the swarm")
	pond.free()
	return resolved
