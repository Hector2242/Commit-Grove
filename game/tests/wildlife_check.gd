extends SceneTree
## Check the rendered scene's rewards and camera without touching a user's saves.
const Main := preload("res://main.tscn")
const Store := preload("res://save_store.gd")
const SIZES := [
	Vector2i(800, 600), Vector2i(1024, 768), Vector2i(1280, 800), Vector2i(1280, 1024),
	Vector2i(1366, 768), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160),
	Vector2i(7680, 4320), Vector2i(3440, 1440), Vector2i(5120, 1440), Vector2i(5760, 1080),
	Vector2i(1600, 1600), Vector2i(1200, 1600), Vector2i(1080, 1920), Vector2i(1080, 2520)
]
var failures := 0


func check(ok: bool, label: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failures += 1


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var prefix := "user://wildlife-%d" % Time.get_ticks_usec()
	var lab = Main.instantiate()
	lab.visitors.session_seed = 0
	lab.store = Store.new(prefix)
	root.add_child(lab)
	await process_frame
	check(not lab.visitors.visible and not lab.visitors.is_processing(), "empty grove starts quiet")
	var milestones := {69: [], 70: [70], 159: [70], 160: [70, 160], 199: [70, 160], 200: [70, 160, 200]}
	for day in milestones:
		lab.advance(day - lab.grove.active_days())
		lab.extra_commit()
		check(lab.visitors.unlocked == milestones[day] and lab.visitors.visible == (day >= 70)
			and lab.grove.active_days() == day, "day %d and extra same-day commit" % day)
	check_models(lab.visitors)
	for walker in [lab.visitors.buck, lab.visitors.doe, lab.visitors.bear]:
		check_steps(walker, lab.visitors.FPS)
		if walker.skeleton:
			check_replay(walker)
	for pond in [lab.visitors.near_frog, lab.visitors.far_frog]:
		check_jump(pond, lab.visitors.FPS)
	check_ecosystem(lab)
	check_roaming(lab.visitors)
	check_rustle(lab)
	check_resume(lab)
	var before: float = lab.visitors.clock
	await process_frame
	check(not lab.visitors.is_processing() and lab.visitors.clock == before, "reduced motion holds the poses")
	lab.queue_free()
	await process_frame
	lab = Main.instantiate()
	lab.store = Store.new(prefix)
	root.add_child(lab)
	check(lab.visitors.unlocked == [70, 160, 200] and lab.visitors.reduced, "reload restores animals and motion choice")
	lab.set_reduced(false)
	check(lab.visitors.is_processing(), "resuming motion restarts wildlife")
	lab.pending = {"repo": "test/grove", "author": "test", "since": "2025-01-01"}
	lab.receive([{"id": "1".repeat(40), "day": 20250102}])
	var live: String = lab.store.prefix
	check(not lab.visitors.visible and not lab.visitors.is_processing(), "fresh GitHub profile hides Practice wildlife")
	lab.use_practice()
	lab.advance(165)
	check(lab.visitors.unlocked == [70, 160, 200], "returning and catching up keeps one group of each kind")
	check(lab.visitors.get_child_count() == 5, "refreshing a mature grove reuses the five animal groups")
	check_water(lab.world)
	for screen in SIZES:
		lab.landscape.fit_to(screen)
		await process_frame
		check_screen(lab, screen)
	if "--window" in OS.get_cmdline_user_args():
		await check_live_sizes(lab)
	lab.queue_free()
	await process_frame
	for path in [prefix, live]:
		for slot in 2:
			var file := Store.new(path).slot(slot)
			if FileAccess.file_exists(file):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	quit(1 if failures else 0)


## Inspect the output of the deer rig and the paw transforms passed to
## the bear shader. In both directions a planted foot must stay put.
func check_steps(animal, fps: float) -> void:
	var last := {}
	var peak := 0.0
	var slide := 0.0
	var dry := true
	var fewest := 4
	var steps := 0
	var turn_steps := 0
	for frame in range(ceili(60.0 * fps) + 1):
		var t := frame / fps
		animal.pose(t)
		var cycle: float = animal.trail.cycle(t)
		var leg = animal.trail.outing(t)
		var support := 0
		for i in 4:
			var p: Vector3
			var delay: float
			if animal.fur:
				var paw: Vector4 = animal.fur.get_shader_parameter(animal.PAWS[i])
				var side := 1.0 if i < 2 else -1.0
				var front := i % 2 == 1
				delay = (0.5 if i >= 2 else 0.0) + (0.2 if front else 0.0)
				p = animal.model.to_global(Vector3(paw.x + side * (1.87 if front else 1.77),
					paw.y, paw.z + (3.89 if front else -3.20)))
			else:
				var sk: Skeleton3D = animal.skeleton
				p = sk.to_global(sk.get_bone_global_pose(animal.legs[i].ankle).origin)
				delay = animal.legs[i].delay
			var planted := fposmod(cycle - delay, 1.0) < 0.60
			if planted:
				support += 1
				dry = dry and animal.terrain.height_at(p.x, p.z) > 0.1
			if last.has(i):
				var delta := p.distance_to(last[i].pos)
				peak = maxf(peak, delta)
				if planted and last[i].down:
					slide = maxf(slide, delta)
				elif planted:
					if t < leg.start + leg.turn:
						turn_steps += 1
					elif t < leg.finish() - leg.pause:
						steps += 1
			last[i] = {"pos": p, "down": planted}
		fewest = mini(fewest, support)
	check(dry, "%s keeps planted feet above the pond" % animal.name)
	check(slide < 0.0001 and fewest >= 2 and steps >= 20 and turn_steps >= 16,
		"%s keeps support through walks and turns (%.6f m maximum drift)" % [animal.name, slide])
	check(peak > 0.01 and peak < 0.26, "%s continuous foot motion (%.3f m peak/frame)" % [animal.name, peak])


func check_ecosystem(lab) -> void:
	var v = lab.visitors
	var bear = v.bear
	var shoal = bear.trail.shoal
	var bank = bear.trail.outing(0.0)
	var pass_by = shoal.survey(bank)
	var retreat = bear.trail.outing(bank.finish())
	var step: Vector3 = retreat.sample(retreat.start + retreat.turn * 0.18)
	var axis := Vector2(sin(retreat.facing), cos(retreat.facing))
	check((Vector2(step.x, step.y) - bank.goal).dot(axis) < -0.23 and is_equal_approx(step.z, retreat.facing),
		"bear backs away from the bank before pivoting")
	var salmon: Vector3 = shoal.swim(pass_by.selected, pass_by.strike)
	bear.pose(pass_by.strike)
	check(pass_by.hooked and salmon.distance_to(bear.school.mouth) < 0.001,
		"the bear's bite meets a swimming salmon in world space")
	bear.pose(pass_by.strike + 0.94)
	check(bear.school.mouth.y - salmon.y > 0.75 and bear.school.lift > 0.93,
		"the bear lifts the fish out of the shallows")
	bear.pose(pass_by.strike + 1.28)
	check(bear.school.lift > 0.99 and bear.school.chew == 0.0, "bear holds its catch before swallowing")
	shoal.enabled = false
	check(shoal.survey(bank).selected == -1, "no fishing strike without salmon")
	shoal.enabled = true
	var escape := false
	for session in 50:
		var other = bear.trail.Shoal.new(session)
		var run = other.survey(bank)
		if run.selected >= 0 and not run.hooked:
			escape = run.target.distance_to(other.swim(run.selected, run.strike)) > 0.04
			if escape:
				break
	check(escape, "salmon outside the bite can escape")
	var walks := 0
	var time := 0.0
	var longest_wait := 0.0
	var blocked := 0.0
	while time < 360.0:
		var leg = bear.trail.outing(time)
		if leg.fishing:
			walks += 1
		blocked = blocked + leg.pause if leg.travel == 0.0 else 0.0
		longest_wait = maxf(longest_wait, blocked)
		time = leg.finish() + 0.001
	check(walks > 1 and longest_wait < 8.0, "the bear clears the rocks and finds water again")
	bear.pose(0.0)
	var frog = v.near_frog
	var swarm = frog.flies
	var hits := 0
	var misses := 0
	var accurate := true
	var previous_meal := -INF
	var rested := true
	for hop in 26:
		frog.pose(frog.jump_time(hop) + 1.0)
		if swarm.target < 0:
			continue
		var i: int = swarm.target
		var t: float = swarm.contact
		frog.pose(t - 0.025)
		accurate = accurate and swarm.alive(t - 0.025, i)
		frog.pose(t)
		if swarm.hit:
			rested = rested and t - previous_meal >= 11.8
			previous_meal = t
			hits += 1
			accurate = accurate and not swarm.alive(t, i) and swarm.tongue > 0.99
			accurate = accurate and swarm.aim.distance_to(swarm.flight(t, i)) < 0.001
			frog.pose(t + 0.114)
			accurate = accurate and swarm.tongue > 0.5 and not swarm.alive(t + 0.114, i)
			frog.pose(t + 0.35)
			accurate = accurate and swarm.gulp > 0.90 and swarm.tongue == 0.0
		else:
			misses += 1
			accurate = accurate and swarm.alive(t, i)
	check(accurate and hits > 0 and misses > 0, "tongue meets the insect, misses leave prey alive (%d caught, %d missed)" % [hits, misses])
	check(rested and hits + misses < 26, "fed frogs take a break even with insects in the pond")
	check(frog.choices.size() <= 8 and swarm.eaten.size() <= swarm.COUNT,
		"long-running pond keeps bounded prey and pad history")
	swarm.enabled = false
	frog.pose(0.0)
	check(swarm.target < 0 and swarm.tongue == 0.0, "no tongue strike without prey")
	swarm.enabled = true
	swarm.last_hop = -1
	frog.pose(0.0)
	var deer = v.buck
	var route = deer.trail
	route.reset()
	v.doe.trail.reset()
	var first = route.outing(0.0)
	check(route.grazed(first.goal, first.finish() + 1.0) and not route.grazed(first.goal, first.finish() + 45.0),
		"grazed grass recovers before the herd feeds there again")
	var departure: float = first.finish()
	var start: float = v.arrived[v.DEER]
	v.sample(start + departure + 0.15)
	var resting: float = v.doe.muzzle().y
	v.sample(start + departure + 1.10)
	var toward: Vector3 = v.doe.to_local(v.doe.muzzle())
	var turn: float = v.doe.trail.outing(departure + 2.4).arc
	check(v.doe.muzzle().y > resting + 0.55 and toward.x * turn > 0.0,
		"doe hears the departing buck and looks into her following turn")
	var lowest := INF
	for frame in range(256, 308):
		deer.pose(frame / 30.0)
		var tip: Vector3 = deer.muzzle()
		lowest = minf(lowest, tip.y - deer.terrain.height_at(tip.x, tip.z))
	check(lowest > -0.035 and lowest < 0.09, "grazing follows the ground (%.3f m)" % lowest)
	var camera: Camera3D = lab.landscape.view.get_camera_3d()
	var placed := true
	for patch in lab.habitats.patches:
		var pos := camera.unproject_position(patch.flowers.global_position)
		placed = placed and pos.distance_to(patch.position - Vector2(0, 11)) < 0.1
		placed = placed and not patch.flowers.no_depth_test and not route.passable(Vector2(patch.anchor.x, patch.anchor.z))
	check(placed, "all planting beds use world depth and have root clearance")
	route.reset()
	v.doe.trail.reset()


func check_roaming(v) -> void:
	var shortest := INF
	var terrain_ok := true
	var continuous := true
	var walkers := [v.doe, v.buck, v.bear]
	var previous := {}
	var stops := {}
	var span := {}
	var saved := {}
	for walker in walkers:
		stops[walker] = {}
		span[walker] = Rect2(walker.trail.outing(0.0).origin, Vector2.ZERO)
	# Sample both deer together, well past the rolling history window.
	for tick in range(3001):
		var time := tick * 0.1
		for walker in walkers:
			var trail = walker.trail
			var sample: Vector3 = trail.route(time)
			var p := Vector2(sample.x, sample.y)
			var leg = trail.outing(time)
			stops[walker][leg.goal] = true
			span[walker] = span[walker].expand(p)
			terrain_ok = terrain_ok and trail.passable(p) and trail.footing(p, sample.z)
			if previous.has(walker):
				continuous = continuous and previous[walker].distance_to(p) < 0.23
			previous[walker] = p
			if tick == 418:
				saved[walker] = sample
		shortest = minf(shortest, previous[v.doe].distance_to(previous[v.buck]))
	check(shortest > 2.65, "deer leave one another room to pass and feed (%.2f m minimum)" % shortest)
	check(terrain_ok and continuous, "five minutes of continuous travel clear rocks, water and steep banks")
	for walker in walkers:
		var trail = walker.trail
		var extent: Vector2 = span[walker].size
		check(stops[walker].size() > 12 and extent.x > 8.0 and extent.y > 2.5,
			"%s explores both axes and finds %d different stops" % [walker.name, stops[walker].size()])
		check(trail.outings.size() <= trail.HISTORY, "%s keeps a bounded route history" % walker.name)
	for walker in walkers:
		check(walker.trail.route(41.8).is_equal_approx(saved[walker]), "%s can replay after history expires" % walker.name)


func check_rustle(lab) -> void:
	var v = lab.visitors
	var sk: Skeleton3D = v.doe.skeleton
	var head := sk.find_bone("Head")
	var start: float = v.arrived[v.DEER]
	v.sample(start + 10.2)
	var low := sk.to_global(sk.get_bone_global_pose(head).origin)
	v.sample(start + 9.4)
	var cam: Camera3D = lab.landscape.view.get_camera_3d()
	var event := InputEventMouseButton.new()
	event.position = cam.unproject_position(v.doe.global_position)
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	v._unhandled_input(event)
	v.sample(start + 10.2)
	var high := sk.to_global(sk.get_bone_global_pose(head).origin)
	check(high.y - low.y > 0.45 and v.interest(v.rustle) > 0.95, "nearby click interrupts grazing")
	v.sample(start + 12.4)
	check(v.interest(v.rustle) == 0.0, "the deer settles without waiting for another click")
	lab.set_reduced(true)
	v._unhandled_input(event)
	check(v.rustle_time < 0.0, "reduced motion ignores world clicks")


func check_resume(lab) -> void:
	var v = lab.visitors
	var time: float = lab.world.time
	var before: Vector3 = v.buck.position
	lab.world.time += 43200.0
	v.present(200, false)
	check(v.buck.position.is_equal_approx(before), "the herd resumes in place after 12 quiet hours")
	v.present(70, false)
	lab.world.time += 43200.0
	v.present(200, false)
	check(v.arrived[v.BEAR] == lab.world.time and v.arrived[v.DEER] == lab.world.time,
		"returning wildlife starts at the current time after a profile switch")
	lab.world.time = time
	v.present(0, false)
	v.present(200, true)


func check_replay(deer) -> void:
	var sk: Skeleton3D = deer.skeleton
	deer.pose(1.3)
	var first: Array[Transform3D] = []
	for i in sk.get_bone_count():
		first.append(sk.get_bone_global_pose(i))
	deer.pose(deer.trail.outing(0).travel + 1.8)
	deer.pose(deer.trail.outing(0).finish() - 1.0)
	deer.pose(1.3)
	var stable := true
	for i in sk.get_bone_count():
		stable = stable and first[i].is_equal_approx(sk.get_bone_global_pose(i))
	check(stable, "%s pose is independent of playback history" % deer.name)
	var head := sk.find_bone("Head")
	deer.pose(deer.trail.outing(0).finish() - 0.001)
	var before := sk.to_global(sk.get_bone_global_pose(head).origin)
	deer.pose(deer.trail.outing(0).finish())
	var after := sk.to_global(sk.get_bone_global_pose(head).origin)
	check(before.distance_to(after) < 0.006, "%s turns back into its walk with no head snap" % deer.name)


func check_jump(pond, fps: float) -> void:
	var biggest := 0.0
	var last_pos := Vector3.ZERO
	var extended := false
	var dips := 0
	var visits := {}
	for i in 20:
		visits[pond.destination(i)] = true
	check(visits.size() == 4 and pond.jump_time(2) != 2.0 * pond.jump_time(1), "frog visits four pads at varying intervals")
	for frame in range(ceili(pond.jump_time(12) * fps) + 1):
		pond.pose(frame / fps)
		var pos: Vector3 = pond.frog.position
		if frame > 0:
			biggest = maxf(biggest, last_pos.distance_to(pos))
		last_pos = pos
		if pos.y > 0.5 and pond.legs.visible and pond.skin.get_shader_parameter("kick") > 0.8:
			extended = true
		for pad in pond.pads:
			if pad.position.y < -0.052 and pad.material_override.get_shader_parameter("wave") < 0.2:
				dips += 1
	check(extended and dips >= 2 and biggest < 0.27, "frog extends, lands and turns without teleporting (%.3f m peak/frame)" % biggest)


func check_models(wildlife) -> void:
	var frog = wildlife.near_frog
	frog.pose(0.0)
	var origin: Vector3 = frog.frog.position
	frog.pose(0.525)
	var apex: Vector3 = frog.frog.position
	frog.pose(0.95)
	check(apex.y - origin.y > 0.72 and frog.frog.position.x > origin.x + 1.4
		and frog.pads[1].material_override.get_shader_parameter("wave") < 0.5,
		"frog clears the water and lands on the second pad with a ripple")
	var bear = wildlife.bear
	bear.pose(0.5)
	var start: Vector3 = bear.position
	bear.pose(bear.trail.outing(0).travel + 1.8)
	check(bear.position.distance_to(start) > 3.5 and bear.fur.get_shader_parameter("sniff") > 0.75,
		"bear crosses the bank and investigates the ground")
	for deer in [wildlife.buck, wildlife.doe]:
		var sk: Skeleton3D = deer.skeleton
		var head := sk.find_bone("Head")
		deer.pose(1.0)
		var upright: float = deer.to_local(sk.to_global(sk.get_bone_global_pose(head).origin)).y
		deer.pose(deer.trail.outing(0).travel + 2.5)
		var grazing: float = deer.to_local(sk.to_global(sk.get_bone_global_pose(head).origin)).y
		var has_rack := false
		for mount in sk.find_children("*", "BoneAttachment3D", true, false):
			if mount.bone_idx == head and not mount.find_children("*", "MeshInstance3D", true, false).is_empty():
				has_rack = true
		check(upright - grazing > 0.55 and has_rack == (deer == wildlife.buck),
			"%s lowers its head and only the buck carries antlers" % deer.name)
		var peak := 0.0
		var first = deer.trail.outing(0)
		var second = deer.trail.outing(first.finish())
		for change in [first.travel, first.finish(), second.start + second.turn]:
			var previous := {}
			for tick in range(-4, 5):
				deer.pose(change + tick / wildlife.FPS)
				var local: Transform3D = deer.global_transform.affine_inverse() * sk.global_transform
				for bone in ["FFB.L", "FFB.R", "FF.L", "FF.R"]:
					var hoof := local * sk.get_bone_global_pose(sk.find_bone(bone)).origin
					if previous.has(bone):
						peak = maxf(peak, hoof.distance_to(previous[bone]))
					previous[bone] = hoof
		check(peak > 0.01 and peak < 0.26, "%s changes actions without a hoof jump (%.3f m)" % [deer.name, peak])


## Verify the final canvas, including rounding introduced by UI stretching.
## Runs in an isolated game window when requested on a graphical display.
func check_live_sizes(lab) -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "--window requires a graphical display")
		return
	lab.world.paused = true
	for screen in [Vector2i(1366, 768), Vector2i(600, 940), Vector2i(800, 600),
			Vector2i(1720, 720), Vector2i(1568, 441), Vector2i(1152, 648)]:
		root.size = screen
		lab.panel.show()
		lab.panel.open_journal()
		for i in 6:
			await RenderingServer.frame_post_draw
		var bounds := root.get_visible_rect()
		var fits := bounds.encloses(lab.panel.sheet.get_global_rect())
		fits = fits and bounds.encloses(lab.panel.get_child(0).get_global_rect())
		lab.panel.close_sheet()
		lab.panel.hide()
		for i in 4:
			await RenderingServer.frame_post_draw
		var pixel: int = lab.landscape.pixel_size(root.size, lab.landscape.target_rows)
		var expected: Image = lab.landscape.view.get_texture().get_image()
		expected.resize(expected.get_width() * pixel, expected.get_height() * pixel, Image.INTERPOLATE_NEAREST)
		expected = expected.get_region(Rect2i(Vector2i.ZERO, root.size))
		var actual := root.get_texture().get_image()
		for image in [expected, actual]:
			image.convert(Image.FORMAT_RGB8)
		check(fits and root.size == screen and actual.get_data() == expected.get_data(),
			"%s live resize keeps the controls in bounds and matches every world pixel" % screen)


func check_water(world) -> void:
	var falls: MeshInstance3D = world.get_node("Waterfall")
	var foam: MeshInstance3D = world.get_node("Foam")
	var vertices: PackedVector3Array = falls.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var start := falls.to_global((vertices[0] + vertices[1]) * 0.5)
	var end := falls.to_global((vertices[-2] + vertices[-1]) * 0.5)
	check(vertices.size() > 12 and start.z < falls.position.z - 3.0 and start.y > 9.0,
		"water starts upstream and curves over the cliff")
	check(end.distance_to(foam.position) < 0.2 and absf(end.y) < 0.05
		and world.terrain.height_at(end.x, end.z) < 0, "the cascade meets foam in open water")


func check_screen(lab, screen: Vector2i) -> void:
	var view = lab.landscape
	var pixel: int = view.pixel_size(screen, view.target_rows)
	var excess: Vector2i = view.view.size * pixel - screen
	var covers := excess.x >= 0 and excess.y >= 0 and excess.x < pixel and excess.y < pixel
	var camera: Camera3D = lab.world.get_node("Camera")
	var frame := Rect2(Vector2.ZERO, Vector2(screen) / pixel)
	var in_view := true
	for point: Vector3 in [Vector3(-8.6, 9.5, -15.05), lab.world.get_node("Foam").position,
			Vector3(8.6, 6.5, -1.6), Vector3(-3.4, 0.5, 7.15), Vector3(9.25, 0.5, 5.15)]:
		in_view = in_view and frame.has_point(camera.unproject_position(point))
	check(covers and in_view, "%s fills screen and keeps the waterfall, tree and deer in view" % screen)
