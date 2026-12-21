extends Node
## Public, read-only GitHub activity. Nothing runs until the owner calls refresh().
## The first request pins the current default branch tip. Every subsequent page
## uses that same SHA, so new pushes cannot shift commits between pages.
signal received(events: Array)
signal failed(reason: String)

const Grove := preload("res://grove.gd")
const API := "https://api.github.com/repos/"
const HEADERS := ["Accept: application/vnd.github+json", "User-Agent: Commit-Grove"]
const PAGE_SIZE := 100

var busy := false
var _http: HTTPRequest
var _endpoint := ""
var _author := ""
var _since := ""
var _today := 0
var _tip := ""
var _page := 0  # Zero reads the tip. Pages 1 and up read the author's commits.
var _days_by_id := {}
var _resume_after := 0
var _backoff := 15
var _stamp := RegEx.create_from_string("^[0-9]{4}-[0-9]{2}-[0-9]{2}T([01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9]Z\\z")
var _sha := RegEx.create_from_string("^[0-9a-f]{40}\\z")


static func validation_error(repo: String, author: String, since: String) -> String:
	var parts := repo.split("/")
	var login := RegEx.create_from_string("^[A-Za-z0-9][A-Za-z0-9-]{0,38}\\z")
	var name_pattern := RegEx.create_from_string("^[A-Za-z0-9_.-]{1,100}\\z")
	if parts.size() != 2 or not login.search(parts[0]) or not name_pattern.search(parts[1]) or parts[1] in [".", ".."]:
		return "Use owner/repository for a public repo."
	if not login.search(author):
		return "Enter a GitHub username."
	if not RegEx.create_from_string("^[0-9]{4}-[0-9]{2}-[0-9]{2}\\z").search(since) or not Grove.valid_date(_date(since)):
		return "Use a valid start date in YYYY-MM-DD format."
	if _date(since) > _date(Time.get_date_string_from_system(true)):
		return "Choose today or an earlier UTC date."
	return ""


static func _date(iso: String) -> int:
	return int(iso.left(10).replace("-", ""))


func refresh(repo: String, author: String, since: String) -> void:
	if busy:
		return
	var reason := validation_error(repo, author, since)
	if not reason.is_empty():
		failed.emit(reason)
		return
	if _endpoint != API + repo + "/commits" or _author != author or _since != since:
		cancel()
		_endpoint = API + repo + "/commits"
		_author = author
		_since = since
	busy = true
	# A failed page is safe to resume against the pinned tip. A fresh check
	# always probes the default branch, including after a merge or rewrite.
	_request_page()


func cancel() -> void:
	if _http != null:
		_http.cancel_request()
		_http.queue_free()
		_http = null
	busy = false
	_tip = ""
	_page = 0
	_days_by_id.clear()


func _request_page() -> void:
	var wait := _resume_after - int(Time.get_unix_time_from_system())
	if wait > 0:
		busy = false
		failed.emit("GitHub on hold. Retry in %d s." % wait)
		return
	if _page == 0:
		_fetch(_endpoint + "?per_page=1")
	else:
		var query := "?sha=%s&author=%s&per_page=%d&page=%d" % [_tip, _author, PAGE_SIZE, _page]
		# Include midnight even if the server treats its timestamp as exclusive.
		var start := Time.get_unix_time_from_datetime_string(_since + "T00:00:00")
		if start > 0:
			query += "&since=" + (Time.get_datetime_string_from_unix_time(start - 1) + "Z").uri_encode()
		_fetch(_endpoint + query)


func _fetch(url: String) -> void:
	_http = HTTPRequest.new()
	add_child(_http)
	_http.timeout = 20.0
	_http.body_size_limit = 8 * 1024 * 1024
	_http.max_redirects = 0
	_http.request_completed.connect(_on_result.bind(_http), CONNECT_ONE_SHOT)
	if _http.request(url, HEADERS) != OK:
		_http.queue_free()
		_http = null
		_fail("Could not start the GitHub request.")


func _on_result(result: int, code: int, headers: PackedStringArray, body: PackedByteArray, request: HTTPRequest) -> void:
	if request != _http:
		return
	request.queue_free()
	_http = null
	_process_page(result, code, headers, body)


func _process_page(result: int, code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	var limits := {}
	for header in headers:
		var key := header.get_slice(":", 0).to_lower()
		limits[key] = header.substr(key.length() + 1).strip_edges()
	var now := int(Time.get_unix_time_from_system())
	if limits.get("x-ratelimit-remaining") == "0":
		_resume_after = maxi(now + 1, int(limits.get("x-ratelimit-reset", "0")) + 1)
	if limits.has("retry-after"):
		_resume_after = maxi(_resume_after, now + int(limits["retry-after"]))

	if result == HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED or code in [301, 302, 404, 422]:
		cancel()
		_fail("Check the public repository and username. It may have moved.")
	elif result != HTTPRequest.RESULT_SUCCESS:
		_fail("GitHub unavailable. Check your connection.")
	elif code in [403, 429]:
		_backoff = maxi(_backoff, 60)
		_fail("GitHub limited requests. Try again later.")
	elif code == 409:
		cancel()
		_fail("No history available. Check the repository.")
	elif code != 200:
		_fail("GitHub returned HTTP %d." % code)
	else:
		var json := JSON.new()
		if json.parse(body.get_string_from_utf8()) != OK or not json.data is Array:
			_fail("Invalid GitHub response.")
		elif _page == 0:
			_read_tip(json.data)
		else:
			_read_commits(json.data, limits.get("link", ""))


func _read_tip(rows: Array) -> void:
	if rows.size() != 1 or not rows[0] is Dictionary or not _valid_sha(rows[0].get("sha")):
		_fail("Could not identify the default branch.")
		return
	var today := _date(Time.get_date_string_from_system(true))
	if _tip == rows[0].sha and _today == today:
		_finish()
		return
	_tip = rows[0].sha
	_today = today
	_days_by_id.clear()
	_page = 1
	_request_page()


func _valid_sha(value: Variant) -> bool:
	return value is String and _sha.search(value) != null


func _read_commits(rows: Array, link: String) -> void:
	var page_events := {}
	for row in rows:
		if not row is Dictionary or not _valid_sha(row.get("sha")) or not row.get("commit") is Dictionary or not row.commit.get("author") is Dictionary:
			_fail("Invalid commit data.")
			return
		var stamp: Variant = row.commit.author.get("date")
		if not stamp is String or not _stamp.search(stamp) or not Grove.valid_date(_date(stamp)):
			_fail("Invalid commit date.")
			return
		var day := _date(stamp)
		if _days_by_id.get(row.sha, day) != day or page_events.get(row.sha, day) != day:
			_fail("Inconsistent commit dates.")
			return
		if day >= _date(_since) and day <= _today:
			page_events[row.sha] = day
	# Use only the presence of rel="next". Rebuild the URL on our fixed host.
	var has_next := link.contains('rel="next"')
	if rows.size() > PAGE_SIZE or (rows.is_empty() and (_page > 1 or has_next)):
		_fail("Incomplete GitHub page.")
		return
	_days_by_id.merge(page_events)
	if has_next:
		_page += 1
		_request_page()
	else:
		_finish()


func _finish() -> void:
	var events := []
	for id: String in _days_by_id:
		events.append({"id": id, "day": _days_by_id[id]})
	events.sort_custom(func(a, b): return a.day < b.day or (a.day == b.day and a.id < b.id))
	busy = false
	_page = 0
	_backoff = 15
	received.emit(events)


func _fail(reason: String) -> void:
	busy = false
	_resume_after = maxi(_resume_after, int(Time.get_unix_time_from_system()) + _backoff)
	_backoff = mini(2 * _backoff, 900)
	failed.emit(reason)
