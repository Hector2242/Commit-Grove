extends Control
## The source changes which dates arrive. Both modes grow and save the same garden.
const Grove := preload("res://grove.gd")
const Garden := preload("res://garden.gd")
const Practice := preload("res://practice.gd")
const SaveStore := preload("res://save_store.gd")
const GitHub := preload("res://github_source.gd")
const Visitors := preload("res://world/wildlife/visitors.gd")
const Habitats := preload("res://world/habitats/habitats.gd")
# Keep the packed world alive through viewport teardown. Without this reference
# the standalone settings window drops the template early and the GL renderer
# reports two leaked textures on exit. The desktop already preloads the scene.
const WorldTemplate := preload("res://world/world.tscn")
const Controls := preload("res://controls.gd")
const PROFILE_FILE := "user://source.cfg"

# Only the first wallpaper view owns the profile and polls GitHub.
signal presentation_changed(reaction: String, landed: Array)
var mirror_of: Control
# Only presentation uses these. Saves and GitHub callbacks keep their real ledger.
var preview_grove: Grove
var preview_garden: Garden
## True when the current preview is a small step forward from the last one.
var preview_steps_on := false

@onready var landscape := $Landscape
@onready var world := $Landscape/View/World
# Tests and capture tools always inject a temporary store before entering the tree.
var store: SaveStore
var grove: Grove
var garden: Garden
var panel := Controls.new()
var picker := panel.picker
var habitats := Habitats.new()
var visitors := Visitors.new()
var nest := preload("res://world/nest/nesting.gd").new()
var source := GitHub.new()
var profile := {}
var pending := {}
var practice_prefix := "user://practice"
var remember_mode := false
var poll := Timer.new()
var replay_end := Timer.new()
var message := ""
var hidden_reaction := ""
var next_observation := 0.0
var previous_mode := Window.MODE_WINDOWED


func _ready() -> void:
	remember_mode = store == null and mirror_of == null
	if remember_mode:
		# The window follows the monitor. The project's own limit is only for tools.
		Engine.max_fps = 0
		profile = read_profile()
		store = SaveStore.new(profile_path(profile))
	elif not mirror_of:
		practice_prefix = store.prefix
	if remember_mode:
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--lighting="):
				world.lighting.select(arg.trim_prefix("--lighting="), world.time)
	world.add_child(visitors)
	world.add_child(habitats)
	world.add_child(nest)
	nest.habitat = habitats
	if mirror_of:
		nest.leader = mirror_of.nest
		habitats.leader = mirror_of.habitats
	else:
		nest.calls_enabled = "--chick-calls" in OS.get_cmdline_user_args()
	habitats.setup(world.terrain)
	world.light_changed.connect(light_wildlife)
	world.starting_over.connect(landscape.dissolve)
	add_child(panel)
	panel.setup(self)
	add_child(source)
	source.received.connect(receive)
	source.failed.connect(sync_failed)
	add_child(poll)
	poll.wait_time = 600.0
	poll.timeout.connect(refresh)
	add_child(replay_end)
	replay_end.one_shot = true
	replay_end.timeout.connect(show_patches.bind("silent"))
	if mirror_of:
		visitors.session_seed = mirror_of.visitors.session_seed
		mirror_of.presentation_changed.connect(mirror_world)
		mirror_world("silent", [])
		return
	load_grove()
	show_world("silent")
	if remember_mode and "--wildlife-journal" in OS.get_cmdline_user_args():
		panel.open_wildlife()
	if not profile.is_empty():
		poll.start()
		refresh()


func mirror_world(reaction: String, landed: Array) -> void:
	grove = mirror_of.grove
	garden = mirror_of.garden
	profile = mirror_of.profile
	preview_grove = mirror_of.preview_grove
	preview_garden = mirror_of.preview_garden
	show_world(reaction, landed)


func load_grove() -> void:
	grove = store.restore()
	garden = store.garden
	garden.grow_to(grove.active_days(), grove.species, world.terrain)
	message = store.warning
	hidden_reaction = ""


func _process(_delta: float) -> void:
	if mirror_of or preview_grove or world.paused or not grove or not store.writable:
		return
	if world.time<next_observation or grove.active_days()==0 or grove.sightings.size()==Grove.Wildlife.ENTRIES.size():
		return
	next_observation = world.time+0.15
	var seen := Grove.Wildlife.observe(world,visitors)
	for key in seen:
		if not grove.sightings.has(key):
			save_sightings(seen)
			break


func save_sightings(seen: Array) -> void:
	if mirror_of or preview_grove or world.paused or not store.writable:
		return
	var previous := grove.sightings.duplicate()
	var date := Time.get_date_dict_from_system()
	if not grove.record_sightings(seen,date.year*10000+date.month*100+date.day):
		return
	# A sighting never rebuilds the world, advances a day or restarts a route.
	if not store.save(grove,garden):
		grove.sightings = previous
		message = "Wildlife entry could not be saved."
		next_observation = world.time+10.
	if panel.sheet_name=="wildlife":
		panel.open_wildlife()
	elif panel.sheet_name=="journal" or not message.is_empty():
		panel.update_info()


func advance(days: int) -> void:
	if not profile.is_empty() or days <= 0:
		return
	Practice.advance(grove, days)
	persist("day")


func extra_commit() -> void:
	if not profile.is_empty():
		return
	if grove.dates.is_empty():
		advance(1)
		return
	var date: int = grove.dates.keys().back()
	var id := "practice-%d-%d" % [date, grove.day_count(date)]
	if grove.credit([{"day": date, "id": id}]) > 0:
		persist("extra")


func change_species(index: int) -> void:
	grove.species = Grove.SPECIES[index]
	grove.legacy_cherry = false
	persist("silent")


func choose_next(index: int) -> void:
	grove.next_habitat = index - 1
	persist("silent")


func choose_variant(index: int, zone: int) -> void:
	if index <= grove.unlocked(zone):
		grove.variants[zone] = index - 1
		persist("silent")


func set_reduced(value: bool) -> void:
	grove.reduced_motion = value
	persist("silent")


## Never display earned rewards before the matching garden and ledger are durable.
func persist(reaction: String) -> bool:
	var landed := garden.grow_to(grove.active_days(), grove.species, world.terrain)
	if not store.save(grove, garden):
		load_grove()
		message = store.warning if store.warning else "Save failed. Restored the last good snapshot."
		show_world("silent")
		return false
	message = ""
	show_world(reaction, landed)
	return true


func preview_day(day: int) -> void:
	if mirror_of or day < -1 or day > 9999:
		return
	if day == (-1 if preview_grove == null else preview_grove.active_days()):
		return
	# Stepping a preview forward grows the grove from where it stands.
	var before := -1 if preview_grove == null else preview_grove.active_days()
	preview_steps_on = before >= 0 and day > before and day - before <= 45
	preview_grove = null
	preview_garden = null
	if day >= 0:
		preview_grove = Grove.new()
		preview_grove.species = grove.species
		preview_grove.reduced_motion = grove.reduced_motion
		preview_grove.variants = grove.variants.duplicate()
		Practice.advance(preview_grove, day)
		preview_garden = Garden.new()
		preview_garden.grow_to(day, preview_grove.species, world.terrain)
	hidden_reaction = ""
	next_observation = world.time+0.35
	show_world("preview" if day > 0 else "silent")
	print("Wallpaper preview=", day, " saved_day=", grove.active_days())


func show_world(reaction: String, landed: Array = []) -> void:
	replay_end.stop()
	var shown := preview_grove if preview_grove else grove
	var plants := preview_garden if preview_garden else garden
	if preview_grove:
		# Let a preview demonstrate the current planting without replaying
		# real rewards when a GitHub update arrives in the background.
		if reaction != "preview":
			reaction = "silent"
		landed = []
	if reaction != "silent" and DisplayServer.get_name() != "headless" and get_window().mode == Window.MODE_MINIMIZED:
		hidden_reaction = "day" if reaction == "day" or hidden_reaction == "day" else "extra"
		reaction = "silent"
	var stepping := preview_grove != null and reaction == "preview" and preview_steps_on
	var animate: bool = (reaction == "day" or stepping) and not shown.reduced_motion and not world.paused
	# A same-day commit can arrive while changing profiles. Reuse the
	# rendered terrain and trees only if they belong to this garden.
	if reaction != "extra" or world.garden_view.garden != plants:
		world.show_growth(shown.active_days(), shown.species, plants, landed, animate, stepping)
	# Pause foliage and petal effects independently from the lake clock.
	RenderingServer.global_shader_parameter_set("wind_strength", 0.0 if shown.reduced_motion else world.WIND_STRENGTH)
	for tree in world.garden_view.trees.values():
		for part in tree.parts:
			if part is CPUParticles3D:
				part.visible = not shown.reduced_motion
				part.set_paused(shown.reduced_motion or world.paused)
	world.lanterns.quiet = shown.reduced_motion
	world.weather.configure(visitors, nest, shown.active_days(), shown.reduced_motion)
	visitors.present(shown.active_days(), shown.reduced_motion)
	nest.present(shown.active_days(), shown.reduced_motion)
	light_wildlife(world.lighting.phase.x)
	habitats.reduced_motion = shown.reduced_motion
	show_patches("silent" if world.paused else ("day" if stepping else reaction))
	panel.update_info()
	presentation_changed.emit(reaction, landed)


func light_wildlife(daylight: float) -> void:
	# The insects are drawn flat over the scene, so hand them its light.
	# They sleep on the flowers at night and stay as dim as the petals.
	var tint := Color("33426b").lerp(Color.WHITE, daylight)
	tint = tint.lerp(Color("d99a78"), 0.42 * maxf(world.lighting.phase.y, world.lighting.phase.z) * daylight)
	for patch in habitats.patches+habitats.glades:
		patch.self_modulate = tint
	if visitors.far_frog:
		for pond in [visitors.far_frog, visitors.near_frog]:
			pond.flies.darkness = 1.0 - daylight
			pond.flies.queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_IN and hidden_reaction != "" and is_node_ready():
		show_patches(hidden_reaction)
		hidden_reaction = ""


func counts(ledger: Grove = grove) -> Array:
	return [ledger.completions(0), ledger.completions(1), ledger.completions(2)]


func show_patches(reaction: String) -> void:
	var shown := preview_grove if preview_grove else grove
	if reaction == "day" and not shown.reduced_motion:
		var bank: Vector2 = Habitats.BANKS[shown.habitat()]
		RenderingServer.global_shader_parameter_set("bank_gust", Vector3(bank.x, bank.y, world.shader_time()))
	elif reaction == "silent":
		RenderingServer.global_shader_parameter_set("bank_gust", Vector3(0, 0, -10))
	habitats.present(shown.active_days(), shown.habitat(), shown.step(), counts(shown), shown.variants, reaction)


func replay(card: Dictionary) -> void:
	panel.close_sheet()
	var choices := grove.variants.duplicate()
	choices[card.habitat] = card.variant
	habitats.present(card.earned, card.habitat, Grove.PROJECT_DAYS, counts(), choices, "replay")
	replay_end.start(4.5)


func profile_path(settings: Dictionary) -> String:
	if settings.is_empty():
		return practice_prefix
	var key := "%s|%s|%s" % [settings.repo, settings.author, settings.since]
	return practice_prefix + "-github-" + key.to_lower().sha256_text()


func read_profile() -> Dictionary:
	var cfg := ConfigFile.new()
	if not FileAccess.file_exists(PROFILE_FILE) or cfg.load(PROFILE_FILE) != OK:
		return {}
	var settings := {}
	for field in ["repo", "author", "since"]:
		settings[field] = str(cfg.get_value("github", field, ""))
	if GitHub.validation_error(settings.repo, settings.author, settings.since) != "":
		return {}
	return settings


func remember() -> void:
	if not remember_mode:
		return
	var cfg := ConfigFile.new()
	for field in profile:
		cfg.set_value("github", field, profile[field])
	if cfg.save(PROFILE_FILE) != OK:
		message = "Could not remember this mode for next launch."


func refresh() -> void:
	if not profile.is_empty() and pending.is_empty():
		connect_source(profile)


func connect_source(settings: Dictionary) -> void:
	if source.busy or not pending.is_empty():
		return
	pending = settings.duplicate()
	message = "Checking GitHub…"
	panel.update_info()
	source.refresh(settings.repo, settings.author, settings.since)


func sync_failed(reason: String) -> void:
	pending = {}
	message = reason
	panel.update_info()


func use_practice() -> void:
	source.cancel()
	pending = {}
	poll.stop()
	panel.close_sheet()
	if not profile.is_empty():
		profile = {}
		store = SaveStore.new(practice_prefix)
		load_grove()
		remember()
		show_world("silent")
	else:
		message = store.warning
		panel.update_info()


## A new profile replaces the displayed one only after every page and the first
## local write succeed. A stale or cancelled callback cannot credit Practice.
func receive(events: Array) -> void:
	if pending.is_empty():
		return
	var settings := pending
	pending = {}
	var switching := profile_path(settings) != store.prefix
	var target := SaveStore.new(profile_path(settings)) if switching else store
	var ledger := target.restore() if switching else grove
	if not target.writable:
		sync_failed(target.warning)
		return
	var before := ledger.active_days()
	var added := ledger.credit(events)
	var days := ledger.active_days() - before
	if added > 0 or switching:
		var plants := target.garden
		var landed := plants.grow_to(ledger.active_days(), ledger.species, world.terrain)
		if not target.save(ledger, plants):
			if not switching:
				load_grove()
				show_world("silent")
			sync_failed("Save failed. Previous progress retained.")
			return
		store = target
		garden = plants
		grove = ledger
		profile = settings
		if switching:
			hidden_reaction = ""
			poll.start()
		var reaction := "day" if days > 0 else ("extra" if added > 0 else "silent")
		show_world(reaction, landed)
	message = "Up to date" if added == 0 else "+%d commits  ·  +%d days" % [added, days]
	if switching:
		remember()
	panel.close_source()
	panel.update_info()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_H:
			panel.close_sheet()
			panel.visible = not panel.visible
		elif event.keycode == KEY_J:
			panel.show()
			if panel.sheet_name=="wildlife":
				panel.close_sheet()
			else:
				panel.open_wildlife()
		elif event.keycode == KEY_L and not panel.sheet.visible:
			var clock = world.lighting
			var next: int = (clock.MODES.find(clock.mode) + 1) % clock.MODES.size()
			clock.select(clock.MODES[next], world.time)
		elif event.keycode == KEY_F11:
			if get_window().mode == Window.MODE_FULLSCREEN:
				get_window().mode = previous_mode
			else:
				previous_mode = get_window().mode
				get_window().mode = Window.MODE_FULLSCREEN
		elif event.keycode == KEY_ESCAPE:
			if panel.sheet.visible:
				panel.close_sheet()
			elif get_window().mode == Window.MODE_FULLSCREEN:
				get_window().mode = previous_mode
