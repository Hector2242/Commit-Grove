extends Control
## The source changes which dates arrive. Both modes grow and save the same garden.
const Grove := preload("res://grove.gd")
const Garden := preload("res://garden.gd")
const Practice := preload("res://practice.gd")
const SaveStore := preload("res://save_store.gd")
const GitHub := preload("res://github_source.gd")
const Visitors := preload("res://world/wildlife/visitors.gd")
const Habitats := preload("res://world/habitats/habitats.gd")
const Controls := preload("res://controls.gd")
const PROFILE_FILE := "user://source.cfg"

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
var source := GitHub.new()
var profile := {}
var pending := {}
var practice_prefix := "user://practice"
var remember_mode := false
var poll := Timer.new()
var replay_end := Timer.new()
var message := ""
var hidden_reaction := ""
var previous_mode := Window.MODE_WINDOWED


func _ready() -> void:
	remember_mode = store == null
	if remember_mode:
		profile = read_profile()
		store = SaveStore.new(profile_path(profile))
	else:
		practice_prefix = store.prefix
	world.add_child(visitors)
	world.add_child(habitats)
	habitats.setup(world.terrain)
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
	load_grove()
	show_world("silent")
	if not profile.is_empty():
		poll.start()
		refresh()


func load_grove() -> void:
	grove = store.restore()
	garden = store.garden
	garden.grow_to(grove.active_days(), grove.species, world.terrain)
	message = store.warning
	hidden_reaction = ""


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


func show_world(reaction: String, landed: Array = []) -> void:
	replay_end.stop()
	if reaction != "silent" and DisplayServer.get_name() != "headless" and get_window().mode == Window.MODE_MINIMIZED:
		hidden_reaction = "day" if reaction == "day" or hidden_reaction == "day" else "extra"
		reaction = "silent"
	var animate: bool = reaction == "day" and not grove.reduced_motion and not world.paused
	# A same-day commit can arrive while changing profiles. Reuse the
	# rendered terrain and trees only if they belong to this garden.
	if reaction != "extra" or world.garden_view.garden != garden:
		world.show_growth(grove.active_days(), grove.species, garden, landed, animate)
	# Pause foliage and petal effects independently from the lake clock.
	RenderingServer.global_shader_parameter_set("wind_strength", 0.0 if grove.reduced_motion else world.WIND_STRENGTH)
	for tree in world.garden_view.trees.values():
		for part in tree.parts:
			if part is CPUParticles3D:
				part.visible = not grove.reduced_motion
				part.set_paused(grove.reduced_motion or world.paused)
	visitors.present(grove.active_days(), grove.reduced_motion)
	habitats.reduced_motion = grove.reduced_motion
	show_patches("silent" if world.paused else reaction)
	panel.update_info()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_IN and hidden_reaction != "" and is_node_ready():
		show_patches(hidden_reaction)
		hidden_reaction = ""


func counts() -> Array:
	return [grove.completions(0), grove.completions(1), grove.completions(2)]


func show_patches(reaction: String) -> void:
	if reaction == "day" and not grove.reduced_motion:
		var bank: Vector2 = Habitats.BANKS[grove.habitat()]
		RenderingServer.global_shader_parameter_set("bank_gust", Vector3(bank.x, bank.y, world.time))
	elif reaction == "silent":
		RenderingServer.global_shader_parameter_set("bank_gust", Vector3(0, 0, -10))
	habitats.present(grove.active_days(), grove.habitat(), grove.step(), counts(), grove.variants, reaction)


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
