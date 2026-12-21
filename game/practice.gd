extends RefCounted
## Fake input for the lab. Real GitHub data must use its own save prefix.
const Grove := preload("res://grove.gd")
const START := 1767225600  # January 1, 2026 UTC


static func day_at(index: int, start := START) -> int:
	var date := Time.get_date_dict_from_unix_time(start + index * 86400)
	return date.year * 10000 + date.month * 100 + date.day


static func advance(grove: Grove, count: int) -> void:
	var start := START
	if not grove.dates.is_empty():
		# Imported dates may have gaps and need not be in calendar order.
		var latest: int = grove.dates.keys().max()
		start = Time.get_unix_time_from_datetime_dict({"year": int(latest / 10000.0),
			"month": int(latest / 100.0) % 100, "day": latest % 100}) + 86400
	for index in count:
		grove.earn_day(day_at(index, start))

