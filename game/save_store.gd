extends RefCounted
## Two alternating snapshots. A failed write leaves the last good slot alone.
## Version 3 adds the journal. Migrate the last good v1 or v2 snapshot only after backing it up.
const Grove := preload("res://grove.gd")
const Garden := preload("res://garden.gd")
const VERSION := 3
var prefix: String
var revision := 0
var warning := ""
var writable := true
## The garden from the snapshot restore() chose. Empty for a new save or one from version 1.
var garden := Garden.new()
## Retain the original bytes until the pre-migration backup has been verified.
var old_snapshot := ""
var old_version := 1


func _init(path := "user://practice") -> void:
	prefix = path


func slot(index: int) -> String:
	return "%s-%d.json" % [prefix, index]


func backup_path() -> String:
	return "%s-v%d-backup.json" % [prefix, old_version]


func restore() -> Grove:
	var result := Grove.new()
	revision = 0
	warning = ""
	writable = true
	old_snapshot = ""
	old_version = 1
	garden = Garden.new()
	var found_file := false
	for i in 2:
		if not FileAccess.file_exists(slot(i)):
			continue
		found_file = true
		var text := FileAccess.get_file_as_string(slot(i))
		var json := JSON.new()
		var data: Variant = null
		if json.parse(text) == OK:
			data = json.data
		if not data is Dictionary or not data.get("version") is float:
			warning = "Damaged save detected"
			continue
		if data.version != 1 and data.version != 2 and data.version != VERSION:
			writable = false
			warning = "Unknown save version. Writes disabled"
			continue
		var candidate := decode(data)
		var candidate_garden := Garden.new()
		if candidate != null and data.version >= 2:
			if not candidate_garden.read(data.get("garden")) or candidate_garden.day > candidate.active_days():
				candidate = null
			elif data.version == VERSION and candidate_garden.day != candidate.active_days():
				candidate = null
		if candidate == null:
			warning = "Damaged save detected"
		elif int(data.revision) > revision:
			result = candidate
			garden = candidate_garden
			revision = int(data.revision)
			old_snapshot = text if data.version < VERSION else ""
			old_version = int(data.version) if data.version < VERSION else 1
	if found_file and revision == 0:
		writable = false
		warning = "No usable snapshot. Writes disabled"
	return result


func decode(data: Dictionary) -> Grove:
	if data.get("species") not in Grove.SPECIES or not data.get("days") is Array:
		return null
	if not data.get("revision") is float or data.revision < 1 or data.revision != floor(data.revision):
		return null
	var result := Grove.new()
	result.species = data.species
	for day in data.days:
		if not day is float or day != floor(day) or not result.earn_day(int(day)):
			return null
	if data.version < VERSION:
		result.mark_legacy()
	elif not result.read_journal(data.get("journal")):
		return null
	return result


func save(grove: Grove, grown: Garden) -> bool:
	if not writable or grown.day != grove.active_days():
		return false
	if old_snapshot != "" and not keep_backup():
		return false
	var next := revision + 1
	var payload := JSON.stringify({"version": VERSION, "revision": next,
		"days": grove.dates.keys(), "species": grove.species,
		"garden": grown.to_dict(), "journal": grove.journal()})
	var path := slot(next % 2)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(payload)
	file.close()
	if FileAccess.get_file_as_string(path) != payload:
		return false
	revision = next
	warning = ""
	return true


## If the user restored an older snapshot manually, keep their prior backup too.
func keep_backup() -> bool:
	var path := backup_path()
	if FileAccess.file_exists(path) and FileAccess.get_file_as_string(path) != old_snapshot:
		path = "%s-v%d-rev%d-backup.json" % [prefix, old_version, revision]
	if not FileAccess.file_exists(path):
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			return false
		file.store_string(old_snapshot)
		file.close()
	if FileAccess.get_file_as_string(path) != old_snapshot:
		return false
	old_snapshot = ""
	return true
