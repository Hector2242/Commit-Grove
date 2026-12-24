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
	# Bedtimes follow the hour, so pin it. The suite must pass at any time of day.
	lab.world.lighting.select("day",0.)
	await process_frame
	check(not lab.visitors.visible and not lab.visitors.is_processing(), "empty grove starts quiet")
	var milestones := {69: [], 70: [70], 159: [70], 160: [70, 160], 199: [70, 160], 200: [70, 160, 200]}
	for day in milestones:
		lab.advance(day - lab.grove.active_days())
		lab.extra_commit()
		check(lab.visitors.unlocked == milestones[day] and lab.visitors.visible == (day >= 70)
			and lab.grove.active_days() == day, "day %d and extra same-day commit" % day)
	check_frog(lab.visitors)
	for walker in [lab.visitors.buck, lab.visitors.doe, lab.visitors.bear]:
		check_coat(walker)
	for pond in [lab.visitors.near_frog, lab.visitors.far_frog]:
		check_jump(pond, 30.0)
	check_grazing(lab)
	check_fishing(lab)
	check_tongue(lab)
	check_beds(lab)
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
	# Bedtimes follow the hour, so pin it. The suite must pass at any time of day.
	lab.world.lighting.select("day",0.)
	check(lab.visitors.unlocked == [70, 160, 200] and lab.visitors.reduced, "reload restores animals and motion choice")
	lab.set_reduced(false)
	check(lab.visitors.is_processing(), "resuming motion restarts wildlife")
	lab.pending = {"repo": "test/grove", "author": "test", "since": "2025-01-01"}
	lab.receive([{"id": "1".repeat(40), "day": 20250102}])
	var live: String = lab.store.prefix
	check(not lab.visitors.visible and not lab.visitors.is_processing(), "fresh GitHub profile hides Practice wildlife")
	lab.use_practice()
	var residents: Array = lab.visitors.get_children()
	lab.advance(165)
	check(lab.visitors.unlocked == [70, 160, 200, 220, 240, 280], "catching up to day 365 unlocks all habitats")
	var now_here: Array = lab.visitors.get_children()
	check(residents.all(func(body): return body in now_here) and now_here.count(lab.visitors.night) == 1
		and lab.visitors.bodies.size() == 6, "catching up reuses the daytime animals and adds the late ones and the night once")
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


func check_coat(actor) -> void:
	var coat: MeshInstance3D = actor.model.find_child("GuardHairs", true, false)
	var attached := false
	if coat and coat.mesh and coat.mesh.surface_get_array_len(0) >= 1500:
		if actor.fur:
			attached = coat.material_override == actor.fur
		else:
			var body := coat.get_parent() as MeshInstance3D
			var data := coat.mesh.surface_get_arrays(0)
			attached = coat.get_node(coat.skeleton) == actor.skeleton and coat.skin == body.skin \
				and data[Mesh.ARRAY_WEIGHTS].size() == 4 * data[Mesh.ARRAY_VERTEX].size()
	check(attached, "%s has a combed coat bound to the same pose as the body" % actor.name)


func restart_habitat(v) -> void:
	v.present(0,false)
	v.world.lighting.select("day",0.)
	v.world.weather.mode = "clear"
	v.world.time = 0.
	v.present(200,false)


func run_for(lab, seconds: float) -> void:
	for i in ceili(seconds * 30.0):
		lab.world.time += 1.0 / 30.0
		lab.visitors.sample(lab.world.time)


## Lets time pass until something is true. False if it never was.
func wait_for(lab, seconds: float, done: Callable) -> bool:
	for i in ceili(seconds * 30.0):
		if done.call():
			return true
		run_for(lab, 1.0 / 30.0)
	return done.call()


func head_height(deer) -> float:
	var sk: Skeleton3D = deer.skeleton
	return deer.to_local(sk.to_global(sk.get_bone_global_pose(sk.find_bone("Head")).origin)).y


var at_home: RefCounted


func check_grazing(lab) -> void:
	var v = lab.visitors
	restart_habitat(v)
	# The bear stays home for this one, or they would step aside for it with their mouths full.
	if v.minds.has("Bear"):
		v.valley.enter_den(v.minds["Bear"].life)
		at_home = v.minds["Bear"].life
	for kind in ["Buck", "Doe"]:
		var deer = v.bodies[kind]
		var mind = v.minds[kind]
		var sk: Skeleton3D = deer.skeleton
		var has_rack := false
		for mount in sk.find_children("*", "BoneAttachment3D", true, false):
			if mount.bone_idx == sk.find_bone("Head") and not mount.find_children("*", "MeshInstance3D", true, false).is_empty():
				has_rack = true
		mind.start("idle", 2.0)
		wait_for(lab, 6.0, func(): return mind.life.head_down() < 0.03)
		var upright := head_height(deer)
		mind.start("graze")
		var down := wait_for(lab, 40.0, func(): return mind.life.head_down() > 0.93)
		# It tugs, lifts its head a little to chew and goes down again. The lowest point of that counts.
		var gap := INF
		for i in 20:
			var tip: Vector3 = deer.muzzle()
			gap = minf(gap, tip.y - lab.world.terrain.height_at(tip.x, tip.z))
			lab.world.time += 0.1
			v.sample(lab.world.time)
		check(down and upright - head_height(deer) > 0.45 and has_rack == (kind == "Buck"),
			"%s lowers its head and only the buck carries antlers" % kind)
		check(gap > -0.07 and gap < 0.18, "%s reaches the grass, not the soil or the air (%.3f m)" % [kind, gap])


## From the bank to the meal. The fish it eats is one of the fish that swim there.
func check_fishing(lab) -> void:
	var v = lab.visitors
	restart_habitat(v)
	var run = v.ecology.salmon
	var mind = v.minds["Bear"]
	var fish: Node3D = v.bear.school.swimmer
	mind.start("fish")
	var waded := false
	var struck := false
	var caught := false
	var held := false
	var eaten := false
	for i in 30 * 400:
		run_for(lab, 1.0 / 30.0)
		if mind.action != "fish" and not caught:
			mind.start("fish")
		var school = v.bear.school
		waded = waded or lab.world.terrain.height_at(school.mouth.x, school.mouth.z) < 0.12 and mind.stage >= 2
		if school.pass_by.selected >= 0 and school.now >= school.pass_by.strike:
			struck = true
		if school.pass_by.hooked and school.now > school.pass_by.strike:
			caught = caught or run.prey_position(school.pass_by.selected) == Vector3.INF
			held = held or fish.visible and fish.global_position.distance_to(school.mouth) < 0.75
			eaten = eaten or held and not fish.visible
		if eaten:
			break
	check(waded, "the bear stands at the water's edge to fish")
	check(struck, "it strikes at a salmon that swims past")
	check(caught and held, "a caught salmon leaves the pond and hangs in its jaws")
	check(eaten, "it swallows the salmon")
	if at_home:
		v.valley.indoors.erase(at_home)
		v.valley.meet()
		at_home = null


func check_tongue(lab) -> void:
	var v = lab.visitors
	restart_habitat(v)
	var frog = v.near_frog
	var swarm = frog.flies
	var hits := 0
	var misses := 0
	var accurate := true
	var gulp := false
	var previous_meal := -INF
	var last_contact := -INF
	for tick in 3601:
		lab.world.time = tick * 0.05
		v.sample(lab.world.time)
		if swarm.resolved and swarm.contact > last_contact:
			last_contact = swarm.contact
			if swarm.hit:
				hits += 1
				accurate = accurate and swarm.now-previous_meal>=7. and swarm.point(swarm.target)==Vector3.INF
				accurate = accurate and swarm.tongue>0.8 and swarm.aim.distance_to(frog.to_local(swarm.mouth))<=swarm.RANGE+0.11
				previous_meal = swarm.now
			else:
				misses += 1
				accurate = accurate and swarm.point(swarm.target)!=Vector3.INF
		gulp = gulp or (swarm.hit and swarm.gulp>0.86)
	check(accurate and hits>0 and misses>0 and gulp,"tongue reaches prey and misses leave it alive (%d caught, %d missed)" % [hits,misses])
	check(hits<26 and swarm.swarm.size()<=swarm.COUNT and frog.visited.size()==4,"fed frogs rest and keep bounded prey and pad history")
	swarm.enabled = false
	run_for(lab, 12.0)
	check(swarm.target<0 and swarm.tongue==0.,"no tongue strike without prey")
	swarm.enabled = true


func check_beds(lab) -> void:
	var camera: Camera3D = lab.landscape.view.get_camera_3d()
	var land = lab.visitors.valley.land
	var placed := true
	for patch in lab.habitats.patches:
		var pos := camera.unproject_position(patch.flowers.global_position)
		placed = placed and pos.distance_to(patch.position) < 0.1
		placed = placed and patch.flowers.mesh is ArrayMesh and patch.flowers.mesh.get_surface_count() == 1
		placed = placed and not land.fits(Vector2(patch.anchor.x, patch.anchor.z), 0.3)
		for offset in patch.flowers.roots:
			var root_pos: Vector3 = patch.anchor + offset
			var ground: float = lab.world.terrain.height_at(root_pos.x, root_pos.z)
			placed = placed and absf(root_pos.y - ground) < 0.04
	check(placed, "all planting beds use world depth and nobody walks through them")


func check_rustle(lab) -> void:
	var v = lab.visitors
	restart_habitat(v)
	var mind = v.minds["Doe"]
	mind.start("graze")
	wait_for(lab, 40.0, func(): return mind.life.head_down() > 0.93)
	var low := head_height(v.doe)
	var cam: Camera3D = lab.landscape.view.get_camera_3d()
	var event := InputEventMouseButton.new()
	event.position = cam.unproject_position(v.doe.global_position)
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	v._unhandled_input(event)
	var highest := low
	for i in 60:
		run_for(lab, 1.0 / 30.0)
		highest = maxf(highest, head_height(v.doe))
	check(highest - low > 0.40, "a click nearby makes the doe look up (%.2f m)" % (highest - low))
	check(wait_for(lab, 170.0, func(): return mind.life.head_down() > 0.9), "she settles and feeds again without another click")
	lab.set_reduced(true)
	v._unhandled_input(event)
	check(v.rustle_time < 0.0, "reduced motion ignores world clicks")


func check_resume(lab) -> void:
	var v = lab.visitors
	var time: float = lab.world.time
	var before: Vector3 = v.buck.position
	lab.world.time += 43200.0
	v.present(200, false)
	check(v.buck.position.distance_to(before) < 0.25, "the herd resumes in place after 12 quiet hours")
	v.present(70, false)
	lab.world.time += 43200.0
	v.present(200, false)
	check(v.arrived[v.BEAR] == lab.world.time and v.arrived[v.DEER] == lab.world.time,
		"returning wildlife starts at the current time after a profile switch")
	lab.world.time = time
	v.present(0, false)
	v.present(200, true)


func check_frog(wildlife) -> void:
	var frog = wildlife.near_frog
	frog.pose(0.0)
	var origin: Vector3 = frog.frog.position
	var height := 0.
	var landed := false
	for i in 900:
		frog.pose(i/30.)
		height = maxf(height,frog.frog.position.y-origin.y)
		if height>0.72 and frog.frog.position.distance_to(origin)>1.4 and frog.last_landing>0.:
			landed = frog.pads[frog.hop_to].material_override.get_shader_parameter("wave")<0.5
			if landed:
				break
	check(landed,"frog clears the water and lands on a new pad with a ripple")


func check_jump(pond, fps: float) -> void:
	var biggest := 0.0
	var last_pos := Vector3.ZERO
	var extended := false
	var dips := 0
	var visits := {}
	var events := {}
	var periods := {}
	var previous := -1.
	for frame in range(ceili(140.*fps)+1):
		pond.pose(frame/fps)
		if pond.hop_start>=0. and not events.has(pond.hop_start):
			events[pond.hop_start] = true
			visits[pond.hop_to] = true
			if previous>=0.:
				periods[snappedf(pond.hop_start-previous,0.25)] = true
			previous = pond.hop_start
		var pos: Vector3 = pond.frog.position
		if frame > 0:
			biggest = maxf(biggest, last_pos.distance_to(pos))
		last_pos = pos
		if pos.y > 0.5 and pond.legs.visible and pond.skin.get_shader_parameter("kick") > 0.8:
			extended = true
		for pad in pond.pads:
			if pad.position.y < -0.052 and pad.material_override.get_shader_parameter("wave") < 0.2:
				dips += 1
	check(visits.size()==4 and periods.size()>2,"frog visits four pads at varying intervals")
	check(extended and dips >= 2 and biggest < 0.27, "frog extends, lands and turns without teleporting (%.3f m peak/frame)" % biggest)


## Verify the final canvas, including rounding introduced by UI stretching.
## Runs in an isolated game window when requested on a graphical display.
func check_live_sizes(lab) -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "--window requires a graphical display")
		return
	lab.world.paused = true
	# Compare the view itself. The final grade is a layer on top of it.
	lab.landscape.material = null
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
