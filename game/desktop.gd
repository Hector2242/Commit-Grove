extends Node
## The tray host owns monitor geometry and process lifetime. This scene draws
## into one desktop-sized window, with one save writer regardless of layout.
const Main := preload("res://main.tscn")
const Pixels := preload("res://world/pixel_view.gd")
# The same integer scale drives the 3D camera and duplicate display tiles.
const ROWS := {"classic": 360, "sharp": 720, "native": 0}
## Frame limits the tray can send. 0 pauses, MATCH draws on every refresh of the screen, up to the
## point where more pictures only cost power: a 240 Hz screen gets every second one.
const MATCH := 1000
const ENOUGH := 185.0
const LIMITS := [0, 15, 30, 60, 90, 120, MATCH]
var quality := "sharp"
var lighting := "local"
var weather := "auto"
var views := {}
var primary: Control
var channel := ""
var frame_limit := -1
var prepared_day := 0
## Refreshes per second of the screen, and how many of them each picture stays up.
var refresh := 60.0
var hold := 1
## False once the driver turns out not to wait for the screen.
var synced := true
var paced_from := 0
var paced_frames := 0
var runaway := 0
## Refreshes that came and went without a new picture, and how long that has been going on. A valley
## that is too much for this computer is drawn on every second refresh instead: slower, but even.
var late := 0
var drawn := 0
var strain := 0
var ease := 0
var retry_at := 0
var patience := 45000
var last_frame := 0
var asked_hold := 1
## What each limit turned out to need on this computer, so that a wallpaper that was hidden for a
## while does not have to find out all over again: how many refreshes, and how long to wait before
## it tries for more.
var learned := {}
## The time from each picture to the next over the last second, in microseconds.
var gaps := PackedFloat32Array()
## Above this rate a limit is kept by standing still between pictures, not by sleeping. See gate().
const GATED := 24.0
var gated := false
var drawing := true
var last_drawn := 0
var listener := Thread.new()
var mail := Mutex.new()
var command := ""
var obeyed := ""
var listening := false


func _ready() -> void:
	var settings = JSON.parse_string(OS.get_environment("COMMIT_GROVE_DESKTOP"))
	if not settings is Dictionary or not settings.has_all(["channel", "screens"]):
		push_error("Start desktop mode with the Windows wallpaper launcher.")
		get_tree().quit(2)
		return
	channel = settings.channel
	if settings.get("quality") in ROWS:
		quality = settings.quality
	if settings.get("lighting") in preload("res://world/sky/daylight.gd").MODES:
		lighting = settings.lighting
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -100
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var size := Vector2i.ZERO
	for rect in settings.screens:
		var screen := Rect2i(int(rect[0]), int(rect[1]), int(rect[2]), int(rect[3]))
		size = size.max(screen.end)
		add_screen(screen)
	get_window().size = size
	primary.nest.calls_enabled = settings.get("chickCalls", false) == true
	report_quality()
	var ready := FileAccess.open(channel.path_join("window"), FileAccess.WRITE)
	if not ready:
		get_tree().quit(2)
		return
	ready.store_string(str(DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE)))
	ready.close()
	# Do not pause until the first complete frame has reached the desktop.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	refresh = screen_refresh()
	Engine.max_fps = 0
	Engine.physics_ticks_per_second = 30
	set_process(false)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	listening = true
	listener.start(listen)
	set_process(true)


func _exit_tree() -> void:
	listening = false
	if listener.is_started():
		listener.wait_to_finish()


func add_screen(rect: Rect2i, store: RefCounted = null) -> void:
	var tile := Control.new()
	tile.process_mode = Node.PROCESS_MODE_PAUSABLE
	tile.clip_contents = true
	tile.position = rect.position
	tile.size = rect.size
	add_child(tile)
	prepare_tile(tile, store)


func prepare_tile(tile: Control, store: RefCounted = null) -> void:
	var size := Vector2i(tile.size)
	var rows: int = ROWS[quality]
	var pixel := Pixels.pixel_size(size, rows)
	var resolution := Pixels.view_size(size, pixel)
	# Reuse a camera when only its scale changes. Shared displays use a
	# texture copy and need a camera only if their resolutions diverge.
	var current := tile.get_child(0) if tile.get_child_count() > 0 else null
	if views.has(resolution):
		var copy := current as TextureRect
		if not copy:
			if current:
				current.free()
			copy = TextureRect.new()
			copy.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			copy.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tile.add_child(copy)
		copy.texture = views[resolution].landscape.view.get_texture()
		# The same last touch as on the screen it copies.
		copy.material = views[resolution].landscape.material
		copy.size = resolution * pixel
		return
	if current and not (current is TextureRect):
		current.landscape.target_rows = rows
		current.landscape.fit()
		views[resolution] = current
		return
	if current:
		current.free()
	var scene := Main.instantiate()
	scene.mirror_of = primary
	scene.get_node("Landscape").display_size = size
	scene.get_node("Landscape").target_rows = rows
	scene.get_node("Landscape/View").own_world_3d = true
	if not primary:
		scene.store = store
		primary = scene
	var world = scene.get_node("Landscape/View/World")
	if scene == primary:
		world.lighting.select(lighting, 0.0)
	else:
		world.lighting = primary.world.lighting
		world.follows_primary = true
		world.time = primary.world.time
	tile.add_child(scene)
	scene.world.starting_over.connect(melt_copies.bind(scene))
	scene.world.weather.mode = weather
	if scene != primary:
		scene.world.time = primary.world.time
		scene.world.paused = primary.world.paused
	scene.set_process_unhandled_key_input(false)
	scene.panel.hide()
	scene.visitors.set_process_unhandled_input(false)
	views[resolution] = scene
	if scene == primary:
		scene.presentation_changed.connect(request_warmup)
		request_warmup("", [])


func request_warmup(_reaction: String, _landed: Array) -> void:
	if DisplayServer.get_name() != "headless" and not primary.visitors.reduced:
		warm_lighting.call_deferred()


# The compatibility renderer builds light and shadow variants on first
# draw. Prepare those variants once per new resident during scene loading.
# Nothing here advances the simulation or swaps the displayed image.
func warm_lighting() -> void:
	if not is_inside_tree() or not RenderingServer.render_loop_enabled:
		return
	var residents = primary.visitors
	if residents.reduced:
		return
	var milestone: int = 1
	if not residents.unlocked.is_empty():
		milestone = 365 if residents.ecology and residents.ecology.day>=365 else residents.unlocked.back()
	if milestone<=prepared_day:
		return
	prepared_day = milestone
	var sky = primary.world.lighting
	var original: float = sky.hour
	# Forced draws run before the normal end-of-frame transform flush.
	# Newly loaded animal meshes must already have their scene scales.
	var transforms := []
	var stags := []
	for scene in views.values():
		# Compile the rare coat under moonlight during loading. Only the
		# offscreen draw sees it. The first sighting still needs a real visit.
		var habitat = scene.visitors.ecology
		if habitat and habitat.day>=365:
			if not habitat.year.stag:
				habitat.year.build_stag(habitat)
				habitat.year.stag.pose(0.)
				habitat.year.stag.hide()
			if not habitat.year.stag.visible:
				stags.append(habitat.year.stag)
		transforms.append(scene.world.get_node("Camera"))
		transforms.append(scene.world.get_node("Sun"))
		transforms.append_array(scene.world.find_children("*","GeometryInstance3D",true,false))
	for hour in [0.0, 5.56, 5.69, 6.25, 13.0, original]:
		for stag in stags:
			stag.visible = hour==0.0
		sky.sample(hour)
		for scene in views.values():
			scene.world.sync_sky()
			# The first rain, the first snow and the first rainbow should not stop the picture either.
			scene.world.weather.rehearse(hour == 13.0)
			if scene.visitors.ecology:
				scene.visitors.ecology.year.rehearse(hour == 13.0)
			var actors = scene.visitors
			actors.sample(actors.clock, true)
		if hour != original or hour==13.0 or (hour==0.0 and not stags.is_empty()):
			for node in transforms:
				node.force_update_transform()
			RenderingServer.force_sync()
			RenderingServer.force_draw(false, 0.0)
	for stag in stags:
		stag.hide()
	for scene in views.values():
		scene.world.weather.rehearse(false)
		if scene.visitors.ecology:
			scene.visitors.ecology.year.rehearse(false)


func apply_quality(value: String) -> void:
	if quality == value or value not in ROWS:
		return
	quality = value
	# Keep the live scene, including its simulation clock and GitHub request.
	# Secondary displays may now share a render or need a separate camera.
	views.clear()
	for tile in get_children():
		prepare_tile(tile)
	report_quality()


func report_quality() -> void:
	print("Wallpaper quality=", quality, " render=", primary.landscape.view.size,
		" display=", primary.landscape.display_size, " scale=", primary.landscape.scale)


## Reads what the tray host wrote. Opening files takes a moment and sometimes much longer, so it
## happens on a thread of its own and never holds up a frame.
func listen() -> void:
	while listening:
		var text := ""
		# Windows releases this exclusive file lock even if the tray host
		# crashes. Godot cannot reliably query a process it didn't launch.
		var unlocked := FileAccess.open(channel.path_join("owner"), FileAccess.READ)
		if unlocked:
			unlocked.close()
			text = "quit"
		else:
			var file := FileAccess.open(channel.path_join("state"), FileAccess.READ)
			if file:
				text = file.get_as_text().strip_edges()
				file.close()
		if text != "":
			mail.lock()
			command = text
			mail.unlock()
		# Hidden, it listens more closely, so that it moves again the moment it can be seen.
		OS.delay_msec(100 if frame_limit == 0 else 200)


func _process(_delta: float) -> void:
	watch_pace()
	gate()
	mail.lock()
	var order := command
	command = ""
	mail.unlock()
	if order != "" and order != obeyed:
		obeyed = order
		obey(order)


func obey(order: String) -> void:
	if order == "quit":
		get_tree().quit()
		return
	# An order may arrive while the picture is being held. Nothing may stay switched off after it.
	if not drawing:
		freeze(false)
	var parts := order.split(" ", false)
	if parts.is_empty() or not parts[0].is_valid_int() or parts[0].to_int() not in LIMITS:
		return
	if parts.size() >= 2:
		apply_quality(parts[1])
	if parts.size() >= 5 and parts[4] != weather and parts[4] in primary.world.weather.MODES:
		weather = parts[4]
		for scene in views.values():
			scene.world.weather.mode = weather
		print("Wallpaper weather=",weather)
	if parts.size() >= 4:
		apply_lighting(parts[3])
	if parts.size() >= 3 and parts[2].is_valid_int():
		primary.preview_day(parts[2].to_int())
	apply_limit(parts[0].to_int())


## Every other screen that shows this view fades over together with it.
func melt_copies(scene: Control) -> void:
	var picture: Texture2D = scene.landscape.view.get_texture()
	for tile in get_children():
		var copy := tile.get_child(0) as TextureRect if tile is Control and tile.get_child_count() > 0 else null
		if copy and copy.texture == picture:
			Pixels.melt(copy, scene.landscape.view, copy.material if copy.material else scene.landscape.material)


func screen_refresh() -> float:
	var rate := DisplayServer.screen_get_refresh_rate(DisplayServer.SCREEN_PRIMARY)
	return rate if rate >= 24.0 else 60.0


## Which screen's rhythm the driver really follows. With several of them it need not be the first.
func refresh_like(measured: float) -> float:
	var best := refresh
	for i in DisplayServer.get_screen_count():
		var rate := DisplayServer.screen_get_refresh_rate(i)
		# 59.94 and 60 are the same screen, told by two different drivers.
		if absf(rate - refresh) < refresh * 0.01:
			continue
		if rate >= 24.0 and absf(rate - measured) < absf(best - measured) and absf(rate - measured) < rate * 0.03:
			best = rate
	return best


## The screen can only change its picture on a refresh. At 144 of them a second a 120 FPS limit
## would leave every fifth picture up twice as long as its neighbors, and the eye reads that as
## stutter. Hold every picture for the same whole number of refreshes, whichever comes nearest.
static func refreshes_per_frame(rate: float, limit: int) -> int:
	if limit == MATCH:
		return ceili(rate / ENOUGH - 0.02)
	return maxi(1, roundi(rate / limit)) if limit > 0 else 1


## Vertical sync sets the pace by itself. This only checks that it does. If the driver ignores it,
## a plain frame limit takes over. If pictures keep missing their refresh, fewer are drawn, evenly.
func watch_pace() -> void:
	if frame_limit <= 0 or not synced:
		return
	if hold > 1 and not gated:
		# Too slow to measure against the screen. See now and then whether it is worth a try.
		if hold > asked_hold and Time.get_ticks_msec() > retry_at:
			try_more(Time.get_ticks_msec())
		return
	var tick := Time.get_ticks_usec()
	var gap := (tick - last_frame) * refresh / 1000000.0
	gaps.append(tick - last_frame)
	last_frame = tick
	if not gated:
		# A second or more is the computer waking up or loading something, not a missed refresh.
		late += int(gap > 1.6 and gap < refresh)
		drawn += 1
	paced_frames += 1
	var now := Time.get_ticks_msec()
	if now - paced_from < 1000:
		return
	var rate := paced_frames * 1000.0 / (now - paced_from)
	var first := paced_from == 0
	var missed := float(late) / maxi(1, drawn)
	# A slower screen gives an even beat of its own. One that is only held up now and then does not.
	var uneven := 0
	for span in gaps:
		uneven += int(absf(span * rate / 1000000.0 - 1.0) > 0.15)
	var even := uneven <= 0.05 * gaps.size()
	gaps.clear()
	paced_from = now
	paced_frames = 0
	late = 0
	drawn = 0
	if first:
		return
	var steady := refresh_like(rate)
	if steady != refresh and even:
		refresh = steady
		learned.clear()
		asked_hold = refreshes_per_frame(refresh, frame_limit)
		set_hold(asked_hold)
		print("Wallpaper follows a screen at ", refresh)
		return
	runaway = runaway + 1 if rate > refresh * 1.12 else 0
	if runaway >= 3:
		synced = false
		set_hold(1)
		print("Wallpaper vsync ignored, limited to ", Engine.max_fps)
		return
	strain = strain + 1 if missed > 0.12 else 0
	ease = ease + 1 if missed < 0.02 else 0
	if strain >= 4 and refresh / (hold + 1) >= 28.0:
		if retry_at > 0 and now - retry_at < 20000:
			# It has just been tried. Wait longer before the next time.
			patience = mini(patience * 2, 1200000)
		retry_at = now + patience
		set_hold(hold + 1)
		learned[frame_limit] = [hold, patience]
		print("Wallpaper pictures come late, one every ", hold, " refreshes")
	elif hold > asked_hold and ease >= 8 and now > retry_at:
		try_more(now)


func try_more(now: int) -> void:
	retry_at = now
	set_hold(hold - 1)
	learned[frame_limit] = [hold, patience]
	print("Wallpaper tries one picture every ", hold, " refreshes")


## Between two pictures nothing moves and nothing is drawn, but the window still shows its last
## picture on every refresh. That keeps the driver in step with the screen. Sleeping instead drifts
## against it, and every few seconds a picture would stay up too short or too long.
func gate(now := Time.get_ticks_usec()) -> void:
	if not gated:
		return
	# By the clock and not by counting. A picture that took two refreshes to draw has used up its
	# time already and is not made to wait for more, and it is late only if it took longer still.
	var span := (now - last_drawn) * refresh / 1000000.0
	var draws := last_drawn == 0 or span > hold - 0.5
	# The step the valley takes with the next picture has to cover the refreshes it stood still for.
	# The engine measures from one turn of its loop to the next and multiplies that by the time
	# scale, which has to be set a turn ahead. If a picture follows straight on this one, the time
	# between the two is all in that turn already.
	var turn := 1.0
	if draws:
		Engine.time_scale = 1.0
		if last_drawn > 0:
			drawn += 1
			late += int(span > hold + 0.6 and span < refresh)
		last_drawn = now
	else:
		if hold > 3 and span < 1.5:
			# With a long wait ahead the computer may sleep through most of it. It is up again one
			# refresh early, to catch the beat.
			turn = hold - 2.0
			OS.delay_usec(int((hold - 2.5) * 1000000.0 / refresh))
		Engine.time_scale = (roundf(span) + turn) / turn
	if draws != drawing:
		freeze(not draws)


func freeze(still: bool) -> void:
	drawing = not still
	get_tree().paused = still
	for scene in views.values():
		var mode := SubViewport.UPDATE_DISABLED if still else SubViewport.UPDATE_ALWAYS
		scene.landscape.view.render_target_update_mode = mode
		scene.world.mirror.render_target_update_mode = mode
		scene.world.ripples.picture.render_target_update_mode = mode


func set_hold(value: int) -> void:
	hold = value
	gated = synced and hold > 1 and refresh / hold >= GATED
	strain = 0
	ease = 0
	late = 0
	drawn = 0
	paced_from = 0
	paced_frames = 0
	gaps.clear()
	last_drawn = 0
	Engine.time_scale = 1.0
	if frame_limit <= 0:
		return
	if not drawing:
		freeze(false)
	Engine.max_fps = 0 if synced and (hold == 1 or gated) else roundi(refresh / hold)


func apply_lighting(value: String) -> void:
	if value == lighting or value not in primary.world.lighting.MODES:
		return
	lighting = value
	primary.world.lighting.select(value, primary.world.time)
	for scene in views.values():
		scene.world.sync_sky()
	print("Wallpaper lighting=", lighting)
	request_warmup("", [])


func apply_limit(fps: int) -> void:
	if frame_limit == fps:
		return
	if not drawing:
		freeze(false)
	frame_limit = fps
	var stopped := fps == 0
	get_tree().paused = stopped
	# Paused scenes keep the last image and wake only to read tray commands.
	RenderingServer.render_loop_enabled = not stopped
	if not stopped:
		request_warmup("", [])
	asked_hold = refreshes_per_frame(refresh, fps)
	var known: Array = learned.get(fps, [asked_hold, 45000])
	patience = known[1]
	retry_at = Time.get_ticks_msec() + patience if known[0] > asked_hold else 0
	set_hold(maxi(asked_hold, known[0]))
	if stopped:
		Engine.max_fps = 10
		if primary.nest.voice:
			primary.nest.voice.stop()
	# The camera and wildlife use elapsed render time. Extra physics steps
	# at high refresh rates would only run idle collision queries.
	Engine.physics_ticks_per_second = 2 if stopped else mini(fps, 30)
	for scene in views.values():
		scene.world.paused = stopped
	print("Wallpaper fps=", fps, " views=", views.size(), " size=", get_window().size,
		" world_time=", primary.world.time, " rendering=", RenderingServer.render_loop_enabled,
		" screen=", refresh, " hold=", hold)
