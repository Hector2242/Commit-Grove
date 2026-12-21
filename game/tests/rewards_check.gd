extends SceneTree
## Uses the same terrain and calendar as the game, with only throwaway save prefixes.
const Grove := preload("res://grove.gd")
const Store := preload("res://save_store.gd")
const Practice := preload("res://practice.gd")
const Garden := preload("res://garden.gd")
const Terrain := preload("res://world/terrain/terrain.gd")
var failures := 0
var land = Terrain.new()
var temporary_files := []


func check(ok: bool, reason: String) -> void:
	print("PASS  " if ok else "FAIL  ", reason)
	if not ok:
		failures += 1


func _initialize() -> void:
	land.load_heights(load(Terrain.HEIGHTMAP_PATH))
	check_credit()
	check_rotation()
	check_catchup()
	check_storage()
	check_migration()
	check_practice_dates()
	for file in temporary_files:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	land.free()
	quit(1 if failures else 0)


func check_credit() -> void:
	var grove := Grove.new()
	check(grove.species == "Oak" and not grove.legacy_cherry and grove.step() == 0, "fresh woodland")
	var first := {"id": "abc", "day": 20261205}
	var more := [{"id": "def", "day": 20261205}, {"id": "fea", "day": 20261205},
		{"id": "0fb", "day": 20261205}]
	check(grove.credit([first]) == 1 and grove.step() == 1, "first commit opens a project")
	check(grove.credit(more) == 3 and grove.commit_count() == 4 and grove.active_days() == 1
		and grove.day_count(20261205) == 4, "four commits earn one day and four journal entries")
	check(grove.credit([first] + more) == 0 and grove.credit([{"id":" ABC ", "day":20261207}]) == 0,
		"replaying a batch or changing the alleged date of a known ID has no effect")
	check(grove.credit([{"id":"", "day":20261201}, {"id":"ccc", "day":20260229}, null]) == 0,
		"invalid events have no side effects")
	var conflicting := [{"id":"ddd", "day":20261212}, {"id":"bbb", "day":20261210},
		{"id":" BBB ", "day":20261211}]
	check(grove.credit(conflicting) == 0 and grove.commit_count() == 4 and grove.active_days() == 1
		and grove.day_count(20261205) == 4, "conflicting dates for one new ID reject the entire batch")
	grove.credit([{"id":"ddd", "day":20261212}])
	check(grove.step() == 2 and grove.active_days() == 2, "a week away keeps both steps")
	var batch := [{"id":"a01", "day":20261217}, {"id":"a02", "day":20261216},
		{"id":"a03", "day":20261215}, {"id":"a03", "day":20261215}]
	check(grove.credit(batch) == 3 and grove.discoveries()[0].day == 20261217, "sort and deduplicate overlapping pages")
	grove.credit([{"id":"aaa", "day":20260101}])
	check(grove.active_days() == 6 and grove.discoveries()[0].day == 20261217,
		"an old commit earns the next day without redating the first discovery")


func check_rotation() -> void:
	var grove := Grove.new()
	Practice.advance(grove, 58)
	check(grove.habitat() == 2 and grove.step() == 3 and grove.completions(2) == 3,
		"day 58 opens irises on the fourth dragonfly project")
	Practice.advance(grove, 1)
	check(grove.step() == 4 and grove.discoveries().size() == 11, "day 59 visit precedes the unlock")
	Practice.advance(grove, 1)
	var cards := grove.discoveries()
	check(cards.size() == 12 and cards[11].postcard and cards[11].earned == 60 and cards[11].habitat == 2
		and cards[11].variant == 3 and cards[2].variant == 0, "day 60 postcard has a different visitor variant than day 15")
	check(grove.variant(2) == 3 and grove.unlocked(2) == 4 and grove.step() == 5,
		"latest unlocked appearance becomes visible on completion")
	grove.variants[2] = 1
	Practice.advance(grove, 940)
	check(grove.discoveries().size() == 200 and grove.unlocked(2) == 4 and grove.variant(2) == 1,
		"day 1,000 preserves chosen colors and bounded unlock counts")
	Practice.advance(grove, 1)
	check(grove.step() == 1 and grove.active_days() == 1001, "another project still opens after day 1,000")


func check_catchup() -> void:
	var one := Grove.new()
	var many := Grove.new()
	var garden_one := Garden.new()
	var garden_many := Garden.new()
	var batch := []
	for i in 30:
		var event := {"id": "demo-%d" % i, "day": Practice.day_at(i)}
		batch.push_front(event)
		one.credit([event])
		garden_one.grow_to(one.active_days(), one.species, land)
	many.credit(batch)
	garden_many.grow_to(many.active_days(), many.species, land)
	check(one.discoveries() == many.discoveries() and one.journal() == many.journal()
		and garden_one.to_dict() == garden_many.to_dict(), "one batch and thirty single advances match")


func new_store() -> Store:
	var store := Store.new("user://reward-test-%d-%d" % [Time.get_ticks_usec(), temporary_files.size()])
	temporary_files.append_array([store.slot(0), store.slot(1), store.backup_path(), store.prefix + "-v2-backup.json"])
	return store


func write(path: String, content: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(content)
	file.close()


func check_storage() -> void:
	var store := new_store()
	var grove := store.restore()
	var garden := Garden.new()
	var events := []
	for i in 6:
		events.append({"id": "commit-%d" % i, "day": Practice.day_at(i)})
	events.append({"id": "extra", "day": Practice.day_at(5)})
	grove.credit(events)
	grove.next_habitat = 0
	grove.variants[0] = 0
	grove.species = "Cherry"
	grove.reduced_motion = true
	garden.grow_to(6, grove.species, land)
	check(store.save(grove, garden), "save all data together")
	var next := Store.new(store.prefix)
	var saved := next.restore()
	check(saved.species == "Cherry" and not saved.legacy_cherry and saved.reduced_motion and saved.variant(0) == 0
		and saved.credit(events) == 0 and saved.day_count(Practice.day_at(5)) == 2,
		"explicit cherry, motion preferences and commit IDs survive restart")
	check(saved.next_habitat == 0 and saved.habitat() == 1 and saved.step() == 1,
		"pending choice never resets an existing project")
	Practice.advance(saved, 5)
	check(saved.habitat() == 0 and saved.habitat(1) == 1 and saved.next_habitat == -1,
		"pending choice applies once at the next boundary")
	next.garden.grow_to(saved.active_days(), saved.species, land)
	next.save(saved, next.garden)
	write(next.slot(0), "{")
	var previous := next.restore()
	check(previous.active_days() == 6 and previous.next_habitat == 0 and previous.commit_count() == 7,
		"damaged newest snapshot recovers the previous journal")
	var bad := JSON.parse_string(FileAccess.get_file_as_string(next.slot(1))) as Dictionary
	bad.revision = 2
	var current_garden: Dictionary = bad.garden
	bad.garden = Garden.new().to_dict()
	write(next.slot(0), JSON.stringify(bad))
	check(next.restore().active_days() == 6 and next.revision == 1 and next.garden.day == 6,
		"an outdated garden invalidates its entire v3 snapshot")
	check(not next.save(previous, Garden.new()) and next.revision == 1,
		"refuse to write an inconsistent v3 snapshot")
	bad.garden = current_garden
	bad.journal.variants[2] = 3
	write(next.slot(0), JSON.stringify(bad))
	check(next.restore().active_days() == 6 and next.revision == 1, "cannot load unearned selections")
	write(next.slot(0), '{"version":4}')
	previous = next.restore()
	check(not next.save(previous, next.garden), "preserve unsupported future saves")
	var separate := new_store()
	check(separate.restore().active_days() == 0, "separate profiles never inherit rewards")


func check_migration() -> void:
	for version in [1, 2]:
		var store := new_store()
		var before := Grove.new()
		Practice.advance(before, 60)
		var data := {"version":version, "revision":1, "species":"Cherry", "days":before.dates.keys()}
		var plants := Garden.new()
		plants.grow_to(60, "Cherry", land)
		if version == 2:
			data.garden = plants.to_dict()
		var old := JSON.stringify(data)
		write(store.slot(1), old)
		var migrated := store.restore()
		check(migrated.legacy_cherry and migrated.species == "Cherry" and migrated.discoveries().size() == 12
			and migrated.discoveries()[11].reconstructed and migrated.journal().commits.is_empty(),
			"v%d restores choice and reconstructed cards without inventing commit IDs" % version)
		store.garden.grow_to(migrated.active_days(), migrated.species, land)
		var backup := store.backup_path()
		check(store.save(migrated, store.garden) and FileAccess.get_file_as_string(backup) == old,
			"v%d original bytes backed up before migration" % version)
		var fresh := Store.new(store.prefix)
		var resumed := fresh.restore()
		check(JSON.stringify(fresh.garden.to_dict()) == JSON.stringify(plants.to_dict())
			and resumed.discoveries() == migrated.discoveries(), "v%d migration preserves garden and journal" % version)
		Practice.advance(resumed, 5)
		check(not resumed.discoveries()[12].reconstructed, "v%d new cards are clearly distinguished" % version)
	var lagging := new_store()
	write(lagging.slot(1), JSON.stringify({"version": 2, "revision": 1, "species": "Oak",
		"days": [20260101], "garden": Garden.new().to_dict()}))
	var pending := lagging.restore()
	check(pending.active_days() == 1 and lagging.garden.day == 0, "allow a legacy v2 garden to catch up")


func check_practice_dates() -> void:
	var store := new_store()
	write(store.slot(1), '{"version":1,"revision":1,"days":[20260101,20260102,20260104],"species":"Oak"}')
	var grove := store.restore()
	Practice.advance(grove, 1)
	check(grove.active_days() == 4 and grove.dates.has(20260105),
		"practice resumes after the latest saved date even across gaps")
	grove.earn_day(20280228)
	grove.earn_day(20270101)
	Practice.advance(grove, 2)
	check(grove.dates.has(20280229) and grove.dates.has(20280301),
		"practice follows the latest calendar date across a leap day and a late backfill")
