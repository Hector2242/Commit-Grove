extends SceneTree
## Offline by default. Add -- --public to test an opt-in public read after fixtures pass.
const Source := preload("res://github_source.gd")
const TIP := "0123456789abcdef0123456789abcdef01234567"
const NEXT := ['Link: <https://api.github.com/repositories/12/commits?page=2>; rel="next", <https://api.github.com/repositories/12/commits?page=2>; rel="last"']
var failures := 0


# Replace only the network call. Responses flow through the real parser.
class Fixture extends Source:
	var urls := []
	var batches := []
	var errors := []

	func _init() -> void:
		received.connect(func(events): batches.append(events))
		failed.connect(func(message): errors.append(message))

	func _fetch(url: String) -> void:
		urls.append(url)

	func answer(rows: Array, headers: PackedStringArray = [], code := 200) -> void:
		_process_page(HTTPRequest.RESULT_SUCCESS, code, headers, JSON.stringify(rows).to_utf8_buffer())

	func sync() -> void:
		refresh("example/grove", "Terry", "2024-01-01")


func check(ok: bool, description: String) -> void:
	print("PASS  " if ok else "FAIL  ", description)
	if not ok:
		failures += 1


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	test_pages()
	test_history()
	test_failures()
	test_limits()
	if failures == 0 and "--public" in OS.get_cmdline_user_args():
		var public := Source.new()
		root.add_child(public)
		public.received.connect(func(events):
			check(not events.is_empty(), "public example returned %d commits" % events.size())
			quit(1 if failures else 0))
		public.failed.connect(func(reason):
			print("Public smoke check unavailable. ", reason)
			quit(2))
		public.refresh("octocat/Hello-World", "octocat", "2010-01-01")
	else:
		quit(1 if failures else 0)


func commit(index: int, stamp: String) -> Dictionary:
	return {"sha": "%040x" % index, "commit": {"author": {"date": stamp}}}


func test_pages() -> void:
	var src := Fixture.new()
	check(src.urls.is_empty(), "offline until activated")
	src.refresh("example/../other", "Terry", "2024-01-01")
	src.refresh("example/grove", "Terry&admin=on", "2024-01-01")
	src.refresh("example/grove", "Terry", "2024-02-30")
	src.refresh("example/grove\n", "Terry", "2024-02-01")
	check(src.urls.is_empty() and src.errors.size() == 4, "reject malformed repo, login and date locally")
	src.sync()
	src.sync()
	check(src.busy and src.urls == ["https://api.github.com/repos/example/grove/commits?per_page=1"], "one request to identify the current default branch")
	src.answer([{"sha": TIP}])
	check(src.urls[-1].contains("sha=" + TIP + "&author=Terry") and src.urls[-1].contains("since=2023-12-31T23%3A59%3A59Z"), "pin tip, filter author and include midnight UTC")
	var rows := []
	for i in 100:
		rows.append(commit(i, "2024-03-10T00:00:01Z"))
	src.answer(rows, NEXT)
	check(src.busy and src.batches.is_empty() and src.urls[-1].contains("page=2"), "wait for final page before emitting")
	src.answer([rows[0], commit(100, "2024-03-09T23:59:59Z"), commit(101, "2024-01-01T00:00:00Z"), commit(102, "2023-12-31T23:59:59Z"), commit(103, "9999-01-01T00:00:00Z")])
	var batch: Array = src.batches[0]
	check(not src.busy and batch.size() == 102 and batch[0].day == 20240101 and batch[1].day == 20240309 and batch[2].day == 20240310, "authored UTC days, overlap, late rows, interval and distinct IDs")
	check(batch[0].size() == 2 and batch[0].has("id"), "only ID and date retained")
	src.sync()
	src.answer([{"sha": TIP}])
	check(src.urls.size() == 4 and src.batches[-1] == batch, "unchanged tip avoids repeated download")
	src.sync()
	src.answer([{"sha": "1".repeat(40)}])
	src.answer([commit(104, "2024-02-29T22:12:00Z")])
	check(src.batches[-1].size() == 1 and src.batches[-1][0].day == 20240229, "changed branch checks for older authored commits")
	src.free()


func test_history() -> void:
	var src := Fixture.new()
	src.sync()
	src.answer([{"sha": TIP}])
	for page in 4:
		var rows := []
		for row in 100:
			var id := page * 100 + row
			rows.append(commit(id, Time.get_datetime_string_from_unix_time(1704067200 + 86400 * id) + "Z"))
		var header := 'Link: <https://example.org/commits?page=%d>; rel="next"' % (page + 2)
		src.answer(rows, [header])
	check(src.busy and src.urls[-1].begins_with(Source.API) and src.urls[-1].contains("&page=5"), "pagination stays on GitHub")
	src.answer([commit(400, "2025-02-04T00:00:00Z")])
	check(src.batches.size() == 1 and src.batches[0].size() == 401, "complete history beyond 300 commits")
	src.sync()
	src.answer([{"sha": "a".repeat(40)}])
	src.answer([commit(1, "2024-02-01T00:00:00Z")], NEXT)
	src.answer([commit(1, "2024-02-02T00:00:00Z")])
	check(not src.busy and src.batches.size() == 1 and src.errors.size() == 1, "conflicting dates for one SHA reject the batch")
	src.free()


func test_failures() -> void:
	var src := Fixture.new()
	src.sync()
	src.answer([{"sha": TIP}])
	src.answer([commit(1, "2024-01-03T12:00:00Z")], NEXT)
	src._process_page(HTTPRequest.RESULT_TIMEOUT, 0, [], PackedByteArray())
	check(not src.busy and src.batches.is_empty() and not src.errors.is_empty(), "timeout after page one publishes nothing")
	src._resume_after = 0
	src.sync()
	check(src.urls[-1] == src.urls[-2], "retry the exact failed page")
	src.answer([commit(2, "2024-01-02T12:00:00Z")])
	check(src.batches.size() == 1 and src.batches[0].size() == 2, "complete retry includes both pages once")
	src.sync()
	src.answer([{"sha": "b".repeat(40)}])
	src.answer([commit(3, "2024-02-30T00:00:00Z")])
	check(src.batches.size() == 1 and not src.busy, "invalid date discards the page")
	src.cancel()
	src._resume_after = 0
	src.sync()
	src.answer([], [], 404)
	check(src.batches.size() == 1 and not src.busy, "missing repository yields an error, never an empty update")
	src._resume_after = 0
	src.sync()
	src._process_page(HTTPRequest.RESULT_SUCCESS, 200, [], "[{".to_utf8_buffer())
	check(src.batches.size() == 1 and not src.busy, "malformed responses leave earned progress untouched")
	src._resume_after = 0
	src.sync()
	src.answer([{"sha": TIP}])
	src.cancel()
	check(not src.busy and src._days_by_id.is_empty() and src._page == 0, "cancel clears partial history")
	src.free()


func test_limits() -> void:
	var src := Fixture.new()
	src.sync()
	var reset := int(Time.get_unix_time_from_system()) + 200
	src.answer([], ["X-RateLimit-Remaining: 0", "X-RateLimit-Reset: %d" % reset, "Retry-After: 150"], 429)
	src.sync()
	check(src._resume_after > reset and src.urls.size() == 1 and not src.busy, "respect server reset even during manual refresh")
	src.free()
