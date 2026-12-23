extends Node
## The tray host owns monitor geometry and process lifetime. This scene draws
## into one desktop-sized window, with one save writer regardless of layout.
const Main := preload("res://main.tscn")
const Pixels := preload("res://world/pixel_view.gd")
# The same integer scale drives the 3D camera and duplicate display tiles.
const ROWS := {"classic": 270, "sharp": 720, "native": 0}
var quality := "sharp"
var lighting := "local"
var weather := "auto"
var views := {}
var primary: Control
var channel := ""
var next_check := 0
var frame_limit := -1
var prepared_day := 0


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
	Engine.max_fps = 60
	Engine.physics_ticks_per_second = 30
	set_process(false)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	set_process(true)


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
	if primary.visitors.night and DisplayServer.get_name() != "headless" and not primary.visitors.reduced:
		warm_lighting.call_deferred()


# The compatibility renderer builds light and shadow variants on first
# draw. Prepare those variants once per new resident during scene loading.
# Nothing here advances the simulation or swaps the displayed image.
func warm_lighting() -> void:
	if not is_inside_tree() or not RenderingServer.render_loop_enabled:
		return
	var residents = primary.visitors
	if residents.reduced or not residents.night.visible:
		return
	var milestone: int = 365 if residents.ecology.day>=365 else residents.unlocked.back()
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
			var actors = scene.visitors
			actors.sample(actors.clock, true)
		if hour != original or (hour==0.0 and not stags.is_empty()):
			for node in transforms:
				node.force_update_transform()
			RenderingServer.force_sync()
			RenderingServer.force_draw(false, 0.0)
	for stag in stags:
		stag.hide()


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


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if now < next_check:
		return
	next_check = now + 240
	# Windows releases this exclusive file lock even if the tray host
	# crashes. Godot cannot reliably query a process it didn't launch.
	var unlocked := FileAccess.open(channel.path_join("owner"), FileAccess.READ)
	if unlocked:
		unlocked.close()
		get_tree().quit()
		return
	var file := FileAccess.open(channel.path_join("state"), FileAccess.READ)
	if not file:
		return
	var command := file.get_as_text().strip_edges()
	file.close()
	if command == "quit":
		get_tree().quit()
		return
	var parts := command.split(" ", false)
	if not parts.is_empty() and parts[0] in ["0", "15", "60", "90", "120"]:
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
	frame_limit = fps
	var stopped := fps == 0
	get_tree().paused = stopped
	# Paused scenes keep the last image and wake only to read tray commands.
	RenderingServer.render_loop_enabled = not stopped
	if not stopped:
		request_warmup("", [])
	Engine.max_fps = 2 if stopped else fps
	# The camera and wildlife use elapsed render time. Extra physics steps
	# at high refresh rates would only run idle collision queries.
	Engine.physics_ticks_per_second = 2 if stopped else mini(fps, 30)
	for scene in views.values():
		scene.world.paused = stopped
	print("Wallpaper fps=", fps, " views=", views.size(), " size=", get_window().size,
		" world_time=", primary.world.time, " rendering=", RenderingServer.render_loop_enabled)
