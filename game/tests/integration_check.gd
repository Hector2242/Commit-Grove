extends SceneTree
## Exercise the real scene and persistence boundary without contacting GitHub.
const Main := preload("res://main.tscn")
const Store := preload("res://save_store.gd")
const PROFILE := {"repo": "example/test", "author": "tester", "since": "2025-01-01"}
var failures := 0


func check(ok: bool, label: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failures += 1


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	preload("res://world/wildlife/visitors.gd").fixed_seed = 21
	var prefix := "user://grove-integration-%d" % Time.get_ticks_usec()
	var lab = Main.instantiate()
	lab.store = Store.new(prefix)
	root.add_child(lab)
	await process_frame
	check(lab.grove.species == "Oak" and lab.profile.is_empty() and lab.poll.is_stopped()
		and not lab.source.busy, "fresh Practice starts offline with oak")
	lab.advance(1)
	lab.extra_commit()
	check(lab.grove.day_count(20260101) == 2 and lab.garden.day == 1, "Practice extra does not advance")
	lab.change_species(1)
	lab.advance(185)
	var planted: String = JSON.stringify(lab.garden.to_dict())
	check(Store.new(prefix).restore().species == "Cherry" and lab.world.garden_view.trees.size() > 1,
		"chosen Cherry survives restart and has offspring")
	lab.change_species(0)
	var green := true
	for tree in lab.world.garden_view.trees.values():
		green = green and tree.species != "Cherry"
		for part in tree.get_children():
			if part is CPUParticles3D and (part.visible or part.emitting):
				green = false
	check(green and planted == JSON.stringify(lab.garden.to_dict()), "green view stops petals without changing plants")
	lab.change_species(1)
	check(lab.world.garden_view.trees.values().all(func(tree): return tree.species == "Cherry"),
		"botanical identities return")
	lab.change_species(0)
	for day in [186, 365, 1000]:
		if lab.garden.day < day:
			lab.advance(day - lab.garden.day)
		check(not lab.panel.goal.text.is_empty() and lab.habitats.patches.size() == 3,
			"day %d has a goal and bounded banks" % day)
		lab.advance(1)
		check(lab.garden.day == day + 1 and lab.habitats.patches[lab.grove.habitat()].reaction == "day",
			"day %d still triggers growth" % (day + 1))
	lab.panel.open_journal()
	lab.panel.filter_cards(true)
	check(lab.panel.history.size() == 33 and lab.panel.history.back().earned == 990, "dated postcards beyond 30")
	var revision: int = lab.store.revision
	lab.replay(lab.panel.history[1])
	check(lab.store.revision == revision and lab.grove.active_days() == 1001
		and lab.habitats.patches[2].variant == 3, "replaying day 60 shows blue wings without credit")
	lab.set_reduced(true)
	check(lab.habitats.patches[0].still and Store.new(prefix).restore().reduced_motion,
		"reduced motion is saved and applied")
	var events := [{"id": "a".repeat(40), "day": 20250103}]
	lab.pending = PROFILE.duplicate()
	lab.sync_failed("offline")
	lab.receive(events)
	check(lab.store.prefix == prefix and lab.garden.day == 1001, "a rejected or stale response cannot replace Practice")
	lab.pending = PROFILE.duplicate()
	lab.receive(events)
	var live: String = lab.store.prefix
	check(live != prefix and lab.garden.day == 1 and not lab.panel.practice.visible
		and not lab.grove.reduced_motion, "GitHub has its own state and controls")
	lab.advance(30)
	lab.extra_commit()
	check(lab.grove.commit_count() == 1, "live profiles reject simulation")
	for letter in ["b", "c", "d"]:
		events.append({"id": letter.repeat(40), "day": 20250103})
	lab.pending = PROFILE.duplicate()
	lab.receive(events)
	check(lab.garden.day == 1 and lab.grove.commit_count() == 4 and lab.habitats.patches[0].reaction == "wind",
		"additional commits make one gust before the first discovery")
	revision = lab.store.revision
	lab.pending = PROFILE.duplicate()
	lab.receive(events)
	check(lab.store.revision == revision, "identical sync causes no new write")
	lab.preview_day(150)
	lab.pending = PROFILE.duplicate()
	lab.receive([{"id": "e".repeat(40), "day": 20250101}])
	check(lab.world.garden_view.garden.day == 150 and lab.garden.day == 2 and
		Store.new(live).restore().active_days() == 2, "background sync credits only the real profile during a preview")
	lab.preview_day(-1)
	check(lab.world.garden_view.garden == lab.garden and lab.world.garden_view.garden.day == 2,
		"leaving preview reveals the latest synced progress")
	check(lab.garden.day == 2 and lab.grove.dates.keys() == [20250103, 20250101], "backfill preserves award order")
	lab.pending = PROFILE.duplicate()
	lab.sync_failed("offline")
	check(lab.garden.day == 2 and lab.store.prefix == live, "offline refresh retains the live display")
	lab.use_practice()
	check(lab.garden.day == 1001 and lab.poll.is_stopped() and lab.store.prefix == prefix, "Practice resumes intact")
	lab.pending = PROFILE.duplicate()
	lab.receive(events)
	check(lab.garden.day == 2 and lab.grove.commit_count() == 5, "reconnecting reuses prior ledger")
	lab.use_practice()
	lab.pending = PROFILE.duplicate()
	lab.receive([{"id": "f".repeat(40), "day": 20250103}])
	var cover: float = lab.world.terrain.material_override.get_shader_parameter("grass_cover")
	check(lab.garden.day == 2 and lab.grove.commit_count() == 6 and not lab.visitors.visible
		and lab.world.garden_view.garden == lab.garden and is_equal_approx(cover, lab.world.meadow_cover(2)),
		"reconnecting with a same-day commit replaces Practice terrain and wildlife")
	lab.use_practice()
	lab.store.writable = false
	lab.advance(1)
	check(lab.garden.day == 1001 and lab.grove.active_days() == 1001 and lab.message != "",
		"failed save rolls back the visible reward")
	lab.queue_free()
	await process_frame
	for path in [prefix, live]:
		for slot in 2:
			var file := Store.new(path).slot(slot)
			if FileAccess.file_exists(file):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	quit(1 if failures else 0)
