extends RefCounted
## One active date grows the garden once. More commits on that date still count in the journal.
const SPECIES := ["Oak", "Cherry", "Pine"]
const PROJECT_DAYS := 5
const POSTCARD_DAYS := 30
const ZONES := 3
const VARIANT_COUNT := 4
const Wildlife := preload("res://wildlife_journal.gd")
var sightings := {}

## Dates stay in award order. A late push must not change the habitat chosen last week.
var dates: Dictionary = {}
var species := "Oak"
var legacy_cherry := false
var reduced_motion := false
var next_habitat := -1
var variants := [-1, -1, -1]
var _projects: Array[int] = []
var _commits := {}
var _historical_days := 0


## Incoming events have an immutable ID and a normalized author date, e.g. 20261220.
## Validate and group the whole batch before assigning new dates in calendar order.
func credit(events: Array) -> int:
	var fresh := {}
	for event in events:
		if not event is Dictionary or not event.get("id") is String or not event.get("day") is int:
			continue
		var id: String = event.id.strip_edges().to_lower()
		if id.is_empty() or _commits.has(id) or not valid_date(event.day):
			continue
		if fresh.has(id) and fresh[id] != event.day:
			return 0
		fresh[id] = event.day
	var ids := fresh.keys()
	ids.sort_custom(func(a, b): return fresh[a] < fresh[b])
	for id in ids:
		var day: int = fresh[id]
		if not earn_day(day):
			dates[day] += 1
		_commits[id] = day
	return ids.size()


func earn_day(day: int) -> bool:
	if dates.has(day) or not valid_date(day):
		return false
	dates[day] = 1
	if step() == 1:
		_projects.append(habitat(_projects.size()))
		next_habitat = -1
	return true


func active_days() -> int:
	return dates.size()


func day_count(day: int) -> int:
	return dates.get(day, 0)


func commit_count() -> int:
	var total := 0
	for day in dates:
		total += dates[day]
	return total


## Active days 1..5 are steps 1..5. Step 5 stays visible until a new day starts the next project.
func step() -> int:
	return 0 if dates.is_empty() else (active_days() - 1) % PROJECT_DAYS + 1


func habitat(index := -1) -> int:
	if index < 0:
		index = maxi(0, _projects.size() - 1)
	if index < _projects.size():
		return _projects[index]
	if index == _projects.size() and next_habitat >= 0:
		return next_habitat
	return index % ZONES


func completions(zone: int) -> int:
	var unfinished := step() > 0 and step() < PROJECT_DAYS and habitat() == zone
	return _projects.count(zone) - int(unfinished)


func unlocked(zone: int) -> int:
	return mini(completions(zone), VARIANT_COUNT)


func variant(zone: int) -> int:
	if variants[zone] >= 0:
		return variants[zone]
	return maxi(0, completions(zone) - 1) % VARIANT_COUNT


## Reconstruct dated cards from immutable day order and choices. No image files or timers to persist.
func discoveries() -> Array:
	var cards := []
	var earned_dates := dates.keys()
	var visits := [0, 0, 0]
	for index in _projects.size():
		var earned := (index + 1) * PROJECT_DAYS
		if earned > active_days():
			break
		var zone := _projects[index]
		cards.append({"day": earned_dates[earned - 1], "earned": earned, "habitat": zone,
			"variant": visits[zone] % VARIANT_COUNT, "postcard": earned % POSTCARD_DAYS == 0,
			"reconstructed": earned <= _historical_days})
		visits[zone] += 1
	return cards


func mark_legacy() -> void:
	_historical_days = active_days()
	legacy_cherry = species == "Cherry"


func record_sightings(seen: Array, today: int) -> bool:
	if not valid_date(today):
		return false
	var changed := false
	for key in seen:
		if key in Wildlife.ENTRIES and not sightings.has(key) and active_days()>=Wildlife.ENTRIES[key][0]:
			sightings[key] = {"day":active_days(),"date":today}
			changed = true
	return changed


func journal() -> Dictionary:
	return {"commits": _commits, "counts": dates.values(), "projects": _projects,
		"next_habitat": next_habitat, "variants": variants, "historical_days": _historical_days,
		"legacy_cherry": legacy_cherry, "reduced_motion": reduced_motion, "sightings":sightings}


## Called on a fresh Grove after restoring its ordered dates. Refuse partial or impossible records.
func read_journal(data: Variant) -> bool:
	if not data is Dictionary or not data.get("commits") is Dictionary:
		return false
	# Snapshots from before the wildlife journal have no sightings.
	var records = data.get("sightings",{})
	if not records is Dictionary:
		return false
	for key in records:
		var entry = records[key]
		if key not in Wildlife.ENTRIES or not entry is Dictionary:
			return false
		if not integer_in(entry.get("day"),Wildlife.ENTRIES[key][0],active_days()):
			return false
		if not integer_in(entry.get("date"),19700101,99991231) or not valid_date(int(entry.date)):
			return false
		sightings[key] = {"day":int(entry.day),"date":int(entry.date)}
	if not data.get("counts") is Array or data.counts.size() != active_days():
		return false
	if not data.get("projects") is Array or data.projects.size() != _projects.size():
		return false
	if not data.get("variants") is Array or data.variants.size() != ZONES:
		return false
	if not data.get("legacy_cherry") is bool or not data.get("reduced_motion") is bool:
		return false
	if not integer_in(data.get("historical_days"), 0, active_days()) or not integer_in(data.get("next_habitat"), -1, ZONES - 1):
		return false
	_historical_days = int(data.historical_days)
	legacy_cherry = data.legacy_cherry
	reduced_motion = data.reduced_motion
	next_habitat = int(data.next_habitat)
	for i in _projects.size():
		if not integer_in(data.projects[i], 0, ZONES - 1):
			return false
		_projects[i] = int(data.projects[i])
	for i in ZONES:
		if not integer_in(data.variants[i], -1, unlocked(i) - 1):
			return false
		variants[i] = int(data.variants[i])
	var counted := {}
	for id in data.commits:
		var day = data.commits[id]
		if id.is_empty() or not integer_in(day, 19700101, 99991231) or not dates.has(int(day)):
			return false
		_commits[id] = int(day)
		counted[int(day)] = counted.get(int(day), 0) + 1
	var ordered := dates.keys()
	for i in ordered.size():
		var day: int = ordered[i]
		var count: int = counted.get(day, 0)
		# Historical and practice days each have one simulated credit and no invented commit ID.
		if not integer_in(data.counts[i], maxi(1, count), count + 1):
			return false
		dates[day] = int(data.counts[i])
	return true


static func integer_in(value: Variant, low: int, high: int) -> bool:
	return value is float and value >= low and value <= high and value == floor(value)


# Only the visual stage of an individual tree is capped.
func tree_age(planted_after: int) -> int:
	return maxi(0, active_days() - planted_after)


static func valid_date(day: int) -> bool:
	if day < 19700101 or day > 99991231:
		return false
	var year := int(day / 10000.0)
	var month := int(day / 100.0) % 100
	var number := day % 100
	if month < 1 or month > 12 or number == 0:
		return false
	var leap := year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)
	var months := [31, 29 if leap else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	return number <= months[month - 1]

