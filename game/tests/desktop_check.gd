extends SceneTree
## Exercise the actual monitor tiles without Explorer or the user's profile.
const Store := preload("res://save_store.gd")
const Pixels := preload("res://world/pixel_view.gd")
var failures := 0


class Preview extends "res://desktop.gd":
	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		set_process(false)


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, name: String) -> void:
	print("PASS  " if ok else "FAIL  ", name)
	if not ok:
		failures += 1


func check_lighting(desktop, main, portrait, store) -> void:
	var revision: int = store.revision
	var sky = main.world.lighting
	var sun = main.world.get_node("Sun")
	var source: float = main.world.time
	var wall := Time.get_time_dict_from_system(false)
	var seconds: float = wall.hour * 3600 + wall.minute * 60 + wall.second
	check(sky.mode == "local" and absf(wrapf(sky.hour * 3600.0 - seconds, -43200.0, 43200.0)) < 15.0,
		"first camera uses the local desktop clock")
	check(sky == portrait.world.lighting, "portrait and landscape share one clock")
	desktop.apply_lighting("night")
	check(sky.hour == 0.0 and sky.orbit.z == 0 and sky.phase.x == 0 and sun.light_color.b > sun.light_color.r,
		"night uses moon light without a sun")
	check(main.world.lanterns.visible and main.world.lanterns.lamps.size() == 3 and
		main.world.lanterns.lamps[0].light_energy > 0.0 and main.habitats.patches[0].self_modulate.v < 0.5,
		"evening replaces pollinators with local lights on the grass")
	var lanterns = main.world.lanterns
	var point: Vector3 = lanterns.lamps[0].position
	lanterns.illuminate(main.world.time+41.0,1.0)
	var moved: Vector3 = lanterns.lamps[0].position
	check(moved != point and moved.is_equal_approx(lanterns.positions[0]),"a moving firefly carries its own light")
	if DisplayServer.get_name() != "headless":
		check(moved.is_equal_approx(lanterns.multimesh.get_instance_transform(0).origin),
			"the rendered firefly matches its light position")
	desktop.apply_lighting("day")
	sky.update(source + 5400.0)
	check(sky.hour == 13.0 and sky.phase.x == 1 and not main.world.lanterns.visible and
		main.habitats.patches[0].self_modulate == Color.WHITE and sky.phase.y == 0 and sky.phase.z == 0,
		"fixed daylight stays at midday without sunset colors")
	var high: float = sky.elevation
	desktop.apply_lighting("fast")
	sky.update(source + 5.0)
	var east: float = sky.yaw
	check(is_equal_approx(sky.hour,6.0) and sky.phase.y > 0 and sky.phase.z == 0 and sky.phase.w > 0.95,
		"accelerated dawn lifts fog and pink light")
	sky.update(source + 72.5)
	check(is_equal_approx(sky.hour,19.5) and sky.phase.y == 0 and sky.phase.z > 0.8 and
		sky.elevation < high and east < 0 and sky.yaw > 0, "sunset and sunrise cast shadows in opposite directions")
	sky.update(source + 120.0)
	check(is_equal_approx(sky.hour, 5.0) and store.revision == revision and main.world.time == source,
		"two-minute cycle wraps without advancing the ledger or the animal clock")
	var isolated := true
	for minute in 1440:
		sky.sample(minute / 60.0)
		isolated = isolated and sky.phase.y * sky.phase.z == 0.0 and is_finite(sky.elevation) and sky.energy >= 0.0
	check(isolated, "no overlapping sunrise and sunset across 1440 local minutes")
	sky.sample(5.5)
	var dawn_switch: float = sky.energy
	sky.sample(20.5)
	check(dawn_switch == 0.0 and sky.energy == 0.0, "both sun and moon handovers occur at zero directional energy")
	desktop.apply_lighting("invalid")
	check(sky.mode == "fast", "unknown lighting preference is ignored")
	desktop.apply_lighting("local")


func check_birds(desktop, main, portrait, store) -> void:
	var revision: int = store.revision
	var nest = main.nest
	var sky = main.world.lighting
	var hours := {"dawn":6.0,"morning":8.75,"day":13.0,"golden":17.75,"sunset":19.5,"night":0.0}
	for mode in hours:
		desktop.apply_lighting(mode)
		sky.update(main.world.time + 9500)
		check(sky.mode == mode and sky.hour == hours[mode] and portrait.world.lighting.hour == hours[mode],
			"fixed %s stays within its selected range on both monitors" % mode)
	desktop.apply_lighting("morning")
	main.preview_day(19)
	check(not nest.visible and not portrait.nest.visible, "no early nest on either screen")
	main.preview_day(20)
	var inspected := false
	var landed := false
	for step in 180:
		nest.sample(step*0.12)
		inspected = inspected or (nest.parent.state == "forage" and nest.parent_bird.position.distance_to(nest.PERCH)>0.4)
		landed = landed or (inspected and nest.parent_bird.position == nest.PERCH and nest.parent_bird.feet.visible)
	check(nest.visible and inspected and not nest.limb.tiers[0].visible,"bird explores before nesting on an empty branch")
	check(landed,"landing folds wings and sets down feet")
	var woven := true
	for day in range(21,27):
		main.preview_day(day)
		var carried := false
		for step in 180:
			nest.sample(step*0.12)
			carried = carried or (nest.parent_bird.twig.visible and not nest.limb.tiers[day-21].visible)
		woven = woven and carried
		for i in 6:
			woven = woven and (nest.limb.tiers[i].visible == (i < day-20))
	check(woven and not nest.parent_bird.twig.visible, "each building day adds exactly one new course after delivery")
	main.preview_day(27)
	check(nest.limb.shells[0].visible and not nest.limb.shells[1].visible, "first egg laid alone")
	main.preview_day(28)
	check(nest.limb.shells[1].visible and not nest.limb.seams[0].visible, "two intact eggs")
	main.preview_day(29)
	check(nest.limb.seams[0].visible and not nest.limb.seams[1].visible, "first egg cracks before the second")
	main.preview_day(31)
	check(nest.limb.seams[1].visible and nest.limb.seams[0].scale.x == 1.0, "both shells crack progressively")
	main.preview_day(32)
	nest.sample(2.32)
	check(nest.limb.chips[0].visible and nest.chicks[0].visible and nest.limb.shells[1].visible, "hatch splits shell")
	nest.sample(4)
	check(not nest.limb.chips[0].visible and not nest.limb.shells[0].visible and not nest.chicks[1].visible, "one hatchling")
	main.preview_day(33)
	nest.sample(4)
	var size: float = nest.chicks[0].scale.x
	check(nest.chicks[1].visible and not nest.limb.shells[1].visible, "second hatchling")
	main.preview_day(36)
	var begging := false
	var meal := false
	var fed := false
	for step in 300:
		nest.sample(step*0.08)
		begging = begging or nest.chicks[0].jaw.rotation.z < 0
		meal = meal or nest.parent_bird.meal.visible
		fed = fed or (meal and not nest.parent_bird.meal.visible and minf(nest.young[0].need,nest.young[1].need)<0.6)
	check(begging and nest.chicks[0].scale.x > size and nest.voice == null,
		"growing chicks open their bills with sound off by default")
	check(meal and fed,"foraging parent returns with food and feeds a chick")
	var wave = nest.whistle()
	check(wave.get_length() > 0.14 and wave.get_length() < 0.15 and not portrait.nest.calls_enabled, "one brief mono call per peep")
	nest.present(36,true)
	var pose: Transform3D = nest.parent_bird.transform
	nest.sample(12.0)
	check(nest.parent_bird.transform == pose and not nest.is_processing(), "reduced motion holds the family still")
	desktop.apply_lighting("night")
	main.preview_day(38)
	check(nest.start_time < 0 and nest.parent_bird.asleep[0].visible, "night roost delays first flight")
	desktop.apply_lighting("day")
	nest.update_pose()
	var staggered := false
	for step in 340:
		nest.sample(step*0.12)
		staggered = staggered or (nest.young[0].state == "follow" and nest.young[1].state == "rest")
	check(staggered,"fledglings launch separately and the older chick leads")
	check(not nest.chicks[1].visible and not nest.parent_bird.visible, "family clears the branch")
	for day in [39,40]:
		main.preview_day(day)
		check(nest.limb.tiers[5].visible and not nest.parent_bird.visible, "empty nest on day %d" % day)
	main.preview_day(41)
	check(nest.age == 0 and not nest.limb.tiers[0].visible, "new cycle on day 41")
	main.preview_day(365)
	check(nest.age == 9 and portrait.nest.start_time == nest.start_time and store.revision == revision,
		"year-long progress and both cameras agree without a save write")
	desktop.apply_lighting("local")


func run() -> void:
	preload("res://world/wildlife/visitors.gd").fixed_seed = 21
	var prefix := "user://desktop-test-%d" % Time.get_ticks_usec()
	var store := Store.new(prefix)
	var desktop := Preview.new()
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1620, 640)
	root.add_child(desktop)
	check(desktop.quality == "sharp" and Pixels.pixel_size(Vector2i(2560, 1600), desktop.ROWS[desktop.quality]) == 2,
		"sharp defaults to 1280x800 on a 2560x1600 desktop")
	desktop.quality = "classic"
	var screens := [Rect2i(0, 0, 480, 270), Rect2i(480, 0, 960, 540), Rect2i(1440, 0, 180, 320)]
	for screen in screens:
		desktop.add_screen(screen, store)
	var main = desktop.primary
	var portrait = desktop.views[Vector2i(180, 320)]
	check(desktop.views.size() == 2 and desktop.get_child_count() == 3,
		"matching pixel resolutions reuse one view")
	check(main.store == store and portrait.store == null and portrait.poll.is_stopped(),
		"only one profile writer and GitHub poller")
	main.advance(3)
	var revision: int = store.revision
	var original_garden = main.garden
	main.preview_day(200)
	check(main.visitors.unlocked == [70, 160, 200] and main.world.garden_view.garden.day == 200 and
		portrait.world.garden_view.garden == main.preview_garden,
		"day 200 shows all animals on both monitors")
	check_lighting(desktop, main, portrait, store)
	var bank = main.habitats.patches[main.preview_grove.habitat()]
	var mesh = bank.flowers.mesh
	check(bank.growth == 0 and bank.stage == 5, "preview starts the newly planted bank at soil level")
	bank._process(bank.GROW_SECONDS * 0.5)
	check(bank.growth > 2 and bank.growth < 3, "growth passes through the stem and bud stages")
	bank._process(bank.GROW_SECONDS * 0.5)
	check(bank.growth == 5 and bank.flowers.mesh == mesh, "petals open on the same rooted mesh")
	check_birds(desktop, main, portrait, store)
	main.preview_day(150)
	check(main.visitors.unlocked == [70] and not out(main.visitors.bear) and
		not out(main.visitors.buck) and main.world.garden_view.garden.day == 150,
		"day 150 keeps frogs and removes the bear and deer")
	main.preview_day(160)
	check(out(main.visitors.bear) and not out(main.visitors.buck), "day 160 adds the bear")
	main.preview_day(0)
	check(not main.visitors.visible and not portrait.visitors.visible and
		main.world.garden_view.garden.day == 0 and main.world.garden_view.garden.count("flower") == 0,
		"day zero clears the meadow and wildlife")
	main.preview_day(-2)
	check(main.preview_grove.active_days() == 0, "invalid preview ignored")
	main.preview_day(-1)
	check(main.preview_grove == null and portrait.preview_garden == null and
		main.world.garden_view.garden == original_garden and portrait.world.garden_view.garden == original_garden and
		store.revision == revision and Store.new(prefix).restore().active_days() == 3,
		"exiting restores the untouched saved grove on both screens")
	main.advance(197)
	check(portrait.garden == main.garden and portrait.grove.active_days() == 200 and
		portrait.visitors.buck != null and portrait.visitors.session_seed == main.visitors.session_seed,
		"day 200 wildlife and progress propagate to the portrait view")
	check(main.world.get_world_3d() != portrait.world.get_world_3d() and
		main.world.get_node("Environment").environment.sky.sky_material !=
		portrait.world.get_node("Environment").environment.sky.sky_material,
		"separate worlds and independent sky framing")
	check(not main.panel.visible and not portrait.panel.visible, "no settings panel on the desktop")
	for copy in desktop.find_children("*", "TextureRect", true, false):
		if copy.texture == main.landscape.view.get_texture():
			check(copy.material != null and copy.material == main.landscape.material, "a second screen gets the same contrast and color")
	if DisplayServer.get_name() != "headless":
		# The last pass over the picture sets its contrast. Without it every pixel must be the camera's own.
		var grades := {}
		for scene in desktop.views.values():
			grades[scene] = scene.landscape.material
			scene.landscape.material = null
		for rect in desktop.find_children("*", "TextureRect", true, false):
			if not grades.has(rect):
				grades[rect] = rect.material
				rect.material = null
		for i in 8:
			await RenderingServer.frame_post_draw
		var actual := root.get_texture().get_image()
		actual.convert(Image.FORMAT_RGB8)
		for screen in screens:
			var view = portrait if screen.position.x == 1440 else main
			var expected: Image = view.landscape.view.get_texture().get_image()
			expected.convert(Image.FORMAT_RGB8)
			expected.resize(screen.size.x, screen.size.y, Image.INTERPOLATE_NEAREST)
			check(expected.get_data() == actual.get_region(screen).get_data(),
				"every displayed pixel matches the intended camera at %s" % screen)
		for owner in grades:
			(owner if owner is TextureRect else owner.landscape).material = grades[owner]
	check(desktop.refreshes_per_frame(144.0, 120) == 1 and desktop.refreshes_per_frame(144.0, 60) == 2 and
		desktop.refreshes_per_frame(240.0, 120) == 2 and desktop.refreshes_per_frame(60.0, 30) == 2 and
		desktop.refreshes_per_frame(165.0, 1000) == 1 and desktop.refreshes_per_frame(240.0, 1000) == 2 and
		desktop.refreshes_per_frame(180.0, 1000) == 1 and desktop.refreshes_per_frame(360.0, 1000) == 2, "every limit becomes a whole number of refreshes")
	for screen_rate in [60.0, 144.0]:
		for cap in [60, 90, 120]:
			desktop.refresh = screen_rate
			desktop.frame_limit = -1
			desktop.apply_limit(cap)
			check(Engine.max_fps == 0 and Engine.physics_ticks_per_second == 30 and
				desktop.gated == (screen_rate > 100.0 and cap < 120), "limit %d on a %d Hz screen follows the screen" % [cap, screen_rate])
	desktop.frame_limit = -1
	desktop.apply_limit(60)
	var drawn := 0
	var tick := 1000000.0
	for i in 20:
		desktop.gate(int(tick))
		tick += 1000000.0 / 144.0
		drawn += int(not paused and main.landscape.view.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	check(drawn == 10, "at 144 Hz a 60 FPS limit draws on every second refresh (%d of 20)" % drawn)
	desktop.late = 0
	drawn = 0
	for i in 20:
		# Every picture takes the computer one and a half refreshes. The screen shows it after two.
		desktop.gate(int(tick))
		tick += (2.0 if desktop.drawing else 1.0) * 1000000.0 / 144.0
		drawn += int(desktop.drawing)
	check(drawn == 20 and desktop.late == 0, "a picture that takes two refreshes is not held back for a third, nor called late (%d, %d)" % [drawn, desktop.late])
	desktop.gate(int(tick + 2000000.0 / 144.0))
	check(desktop.late == 1, "one that takes four is late")
	# Whatever the pace and however slow the computer, the valley's clock agrees with the one on the wall.
	var drift := 0.0
	for pace: Array in [[2, 1], [2, 2], [2, 3], [3, 1], [3, 2], [3, 4], [5, 1], [5, 3], [5, 5]]:
		desktop.set_hold(pace[0])
		tick = 1000000.0
		var length := 0.0
		var valley_clock := 0.0
		var wall_clock := 0.0
		var begun := -1.0
		for i in 60:
			var scale := Engine.time_scale
			desktop.gate(int(tick))
			if desktop.drawing:
				if begun < 0.0:
					begun = tick
				else:
					valley_clock += length * scale
					wall_clock = (tick - begun) * 144.0 / 1000000.0
			var asleep: bool = not desktop.drawing and pace[0] > 3 and (tick - desktop.last_drawn) * 144.0 / 1000000.0 < 1.5
			length = float(pace[1]) if desktop.drawing else (pace[0] - 2.0 if asleep else 1.0)
			tick += length * 1000000.0 / 144.0
		drift = maxf(drift, absf(valley_clock / wall_clock - 1.0))
	check(drift < 0.001, "the valley runs neither fast nor slow at any pace (%.1f %% off)" % (100.0 * drift))
	desktop.set_hold(2)
	check(is_equal_approx(desktop.refresh_like(desktop.refresh * 1.004), desktop.refresh), "a rate within one percent is the same screen")
	# A computer that cannot keep up gets fewer pictures at an even pace, and later another chance.
	desktop.apply_limit(120)
	for second in 7:
		desktop.paced_from = Time.get_ticks_msec() - 1001
		desktop.paced_frames = 120
		desktop.late = 30
		desktop.last_frame = Time.get_ticks_usec()
		desktop.watch_pace()
	check(desktop.hold == 2, "pictures that keep coming late are halved evenly")
	desktop.apply_limit(0)
	desktop.apply_limit(120)
	check(desktop.hold == 2, "hidden and shown again, it remembers what this computer can do")
	desktop.retry_at = Time.get_ticks_msec() - 1
	desktop.gated = false
	desktop.watch_pace()
	check(desktop.hold == 1, "and later it tries the full rate again, however slow it was")
	desktop.learned.clear()
	# An order that arrives between two pictures must not leave the picture standing.
	for order in ["30 sharp", "1000 sharp", "0 sharp", "60 sharp"]:
		desktop.frame_limit = -1
		desktop.apply_limit(60)
		while desktop.drawing:
			desktop.gate()
		desktop.obey(order)
		check(desktop.drawing and main.landscape.view.render_target_update_mode == SubViewport.UPDATE_ALWAYS and
			main.world.mirror.render_target_update_mode == SubViewport.UPDATE_ALWAYS and paused == order.begins_with("0"), "nothing stays frozen after the order '%s'" % order)
	desktop.apply_limit(120)
	desktop.refresh = 60.0
	desktop.frame_limit = -1
	desktop.apply_limit(60)
	desktop.apply_limit(0)
	var clock: float = main.world.time
	await process_frame
	await process_frame
	check(paused and not RenderingServer.render_loop_enabled and main.world.time == clock and
		portrait.world.time == clock, "pause stops both simulations and the render loop")
	desktop.apply_limit(15)
	await process_frame
	await process_frame
	check(not paused and RenderingServer.render_loop_enabled and Engine.max_fps == 15 and
		main.world.time > clock and main.world.time == portrait.world.time, "both views resume in sync")
	var original_day: int = main.grove.active_days()
	desktop.apply_lighting("fast")
	desktop.apply_quality("native")
	check(desktop.views[Vector2i(960,540)].world.lighting == main.world.lighting and
		main.world.lighting.mode == "fast", "new cameras join the accelerated cycle in progress")
	desktop.apply_lighting("local")
	check(desktop.views.size() == 3 and desktop.views.has(Vector2i(960, 540)) and
		desktop.primary == main and main.grove.active_days() == original_day,
		"native quality separates different resolutions without replacing the save owner")
	desktop.apply_quality("classic")
	check(desktop.views.size() == 2 and desktop.get_child(1).get_child(0) is TextureRect and
		desktop.views[Vector2i(180, 320)].world.time == main.world.time,
		"switching back recombines matching displays and preserves time")
	desktop.apply_quality("invalid")
	check(desktop.quality == "classic", "unknown setting ignored")
	if DisplayServer.get_name() != "headless":
		await check_desktop_pixels(desktop, main)
	for path in [store.slot(0), store.slot(1), store.backup_path()]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	quit(1 if failures else 0)


func check_desktop_pixels(desktop, main) -> void:
	var screen := Vector2i(2560, 1600)
	root.size = screen
	# Keep the previously tested mirrors outside the primary screen.
	desktop.get_child(1).hide()
	desktop.get_child(2).hide()
	main.get_parent().size = screen
	main.landscape.display_size = screen
	for mode in ["sharp", "native", "classic"]:
		desktop.apply_quality(mode)
		for frame in 5:
			await RenderingServer.frame_post_draw
		var pixel: int = {"classic": 4, "sharp": 2, "native": 1}[mode]
		var grade: Material = main.landscape.material
		main.landscape.material = null
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var flies = main.visitors.near_frog.flies
		var pixels: float = Pixels.detail_scale(flies.get_viewport().get_camera_3d()) * pixel
		var bank = main.habitats.patches[0]
		var camera: Camera3D = flies.get_viewport().get_camera_3d()
		var plant_height: float = (camera.unproject_position(bank.anchor) -
			camera.unproject_position(bank.anchor + bank.flowers.perch)).length() * pixel
		var target: float = 1600 / (2.0 * tan(deg_to_rad(16.5)))
		check(absf(pixels - 1600.0 / 270.0) < 0.02 and is_equal_approx(bank.scale.x * pixel, pixels),
			"%s keeps insect and splash sizes" % mode)
		var a: Vector3 = camera.to_local(bank.anchor)
		var b: Vector3 = camera.to_local(bank.anchor + bank.flowers.perch)
		check(absf(plant_height - target * Vector2(a.x / a.z - b.x / b.z, a.y / a.z - b.y / b.z).length()) < 0.5,
			"%s bank height stays within half a desktop pixel" % mode)
		var expected: Image = main.landscape.view.get_texture().get_image()
		check(expected.get_size() == Pixels.view_size(screen, pixel) and
			main.landscape.scale == Vector2.ONE * pixel, "%s uses square pixels" % mode)
		expected.resize(expected.get_width() * pixel, expected.get_height() * pixel, Image.INTERPOLATE_NEAREST)
		expected = expected.get_region(Rect2i(Vector2i.ZERO, screen))
		var actual := root.get_texture().get_image()
		for image in [expected, actual]:
			image.convert(Image.FORMAT_RGB8)
		check(actual.get_data() == expected.get_data(), "%s matches every desktop pixel at 2560x1600" % mode)
		main.landscape.material = grade


## Whether an animal has moved in and can be seen.
func out(body: Node3D) -> bool:
	return body != null and body.visible
