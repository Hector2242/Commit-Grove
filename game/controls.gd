extends Control
## High-resolution controls stay outside the pixel viewport. H hides the entire layer.
const Grove := preload("res://grove.gd")
const Card := preload("res://field_card.gd")
const TITLES := ["Butterfly", "Bumblebee", "Dragonfly"]
const BEDS := ["Daisies", "Clover", "Irises"]
const COLORS := [
	["Amber", "Blue", "Jade", "Crimson"],
	["Honey", "Copper", "White", "Citrine"],
	["Emerald", "Amethyst", "Flame", "Blue"]]
const GOLD := Color("ffdf99")
const MINT := Color("a9d6bd")
const PAPER := Color("edf3dd")
const MUTED := Color("a1bdba")
var lab
var picker := OptionButton.new()
var title: Label
var goal: Label
var info: Label
var practice: HBoxContainer
var sync: Button
var legacy: HBoxContainer
var sheet: PanelContainer
var sheet_body: VBoxContainer
var sheet_name := ""
var error: Label
var connect_btn: Button
var history := []
var cursor := 0
var only_cards := false
var date_index := 0
var date_text: Label
var illustration: Control
var record_title: Label
var record_date: Label
var number: Label
var play: Button


func box(fill: Color, border: Color, x: int, y: int, radius := 8) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = x
	style.content_margin_right = x
	style.content_margin_top = y
	style.content_margin_bottom = y
	return style


func setup(owner_lab) -> void:
	lab = owner_lab
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	theme = Theme.new()
	theme.default_font_size = 14
	for kind in ["Button", "OptionButton"]:
		theme.set_stylebox("normal", kind, box(Color("1b3c40"), Color("385657"), 11, 8))
		theme.set_stylebox("hover", kind, box(Color("2c5050"), MINT, 11, 8))
		theme.set_stylebox("pressed", kind, box(Color("122c32"), GOLD, 11, 8))
		theme.set_stylebox("focus", kind, box(Color.TRANSPARENT, MINT, 11, 8))
		theme.set_color("font_color", kind, PAPER)
	var bar := PanelContainer.new()
	add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bar.grow_horizontal = GROW_DIRECTION_BOTH
	bar.grow_vertical = GROW_DIRECTION_BEGIN
	bar.offset_top = -14
	bar.offset_bottom = -14
	bar.add_theme_stylebox_override("panel", box(Color("0b2329f5"), Color("68897d"), 16, 10, 12))
	var column := stack(bar, 6)
	legacy = row(column)
	label(legacy, "Keep the Cherry tree from your earlier save?", 14, GOLD)
	button(legacy, "Keep Cherry", lab.change_species.bind(Grove.SPECIES.find("Cherry")))
	button(legacy, "Use Oak", lab.change_species.bind(Grove.SPECIES.find("Oak")))
	info = label(column, "", 13, GOLD)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var line := row(column)
	var heading := stack(line, 0)
	heading.custom_minimum_size.x = 232
	title = label(heading, "", 17, GOLD)
	goal = label(heading, "", 13, MINT)
	for species in Grove.SPECIES:
		picker.add_item(species)
	picker.item_selected.connect(lab.change_species)
	line.add_child(picker)
	practice = row(line)
	button(practice, "+1 day", lab.advance.bind(1))
	button(practice, "+30 days", lab.advance.bind(30))
	button(practice, "+1 commit", lab.extra_commit).tooltip_text = "Practice an additional commit on the current day"
	sync = button(line, "Refresh", lab.refresh)
	button(line, "Journal", open_journal)
	button(line, "GitHub", open_source)
	button(line, "Hide  H", hide)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_bottom = -98
	center.mouse_filter = MOUSE_FILTER_IGNORE
	sheet = PanelContainer.new()
	center.add_child(sheet)
	sheet.add_theme_stylebox_override("panel", box(Color("0a2228fd"), Color("88a18a"), 22, 17, 13))
	sheet.hide()


func update_info() -> void:
	var g: Grove = lab.grove
	var live: bool = not lab.profile.is_empty()
	practice.visible = not live
	sync.visible = live
	sync.disabled = not lab.pending.is_empty()
	legacy.visible = g.legacy_cherry
	title.text = ("GitHub" if live else "Practice") + "   /   Day %d" % g.active_days()
	title.tooltip_text = lab.profile.get("repo", "Simulated activity only")
	picker.select(Grove.SPECIES.find(g.species))
	var step := g.step() % Grove.PROJECT_DAYS
	var zone := g.habitat(int(g.active_days() / float(Grove.PROJECT_DAYS)))
	var style := g.completions(zone) % Grove.VARIANT_COUNT
	var left := Grove.PROJECT_DAYS - step
	goal.text = "%s %s  ·  %d %s left" % [COLORS[zone][style], TITLES[zone].to_lower(), left, "day" if left == 1 else "days"]
	info.visible = not lab.message.is_empty()
	info.text = lab.message
	if sheet_name == "source":
		error.text = lab.message
		connect_btn.disabled = not lab.pending.is_empty()
	elif sheet_name == "journal":
		open_journal()


func row(parent: Node, gap := 8) -> HBoxContainer:
	var result := HBoxContainer.new()
	parent.add_child(result)
	result.add_theme_constant_override("separation", gap)
	return result


func stack(parent: Node, gap := 8) -> VBoxContainer:
	var result := VBoxContainer.new()
	parent.add_child(result)
	result.add_theme_constant_override("separation", gap)
	return result


func label(parent: Node, text: String, size := 14, tint := PAPER) -> Label:
	var result := Label.new()
	result.text = text
	result.add_theme_font_size_override("font_size", size)
	result.add_theme_color_override("font_color", tint)
	parent.add_child(result)
	return result


func button(parent: Node, text: String, action: Callable) -> Button:
	var result := Button.new()
	result.text = text
	result.pressed.connect(action)
	parent.add_child(result)
	return result


func close_source() -> void:
	if sheet_name == "source":
		close_sheet()


func close_sheet() -> void:
	sheet.hide()
	sheet_name = ""
	if sheet_body:
		sheet.remove_child(sheet_body)
		sheet_body.queue_free()
		sheet_body = null


func begin(kind: String, heading: String) -> void:
	close_sheet()
	sheet_name = kind
	sheet_body = stack(sheet, 11)
	var head := row(sheet_body)
	label(head, heading, 21, GOLD).size_flags_horizontal = SIZE_EXPAND_FILL
	button(head, "Close", close_sheet)
	sheet.reset_size()
	sheet.show()


func field(hint: String, value: String) -> LineEdit:
	var input := LineEdit.new()
	input.placeholder_text = hint
	input.text = value
	input.custom_minimum_size.y = 36
	input.max_length = 140
	input.add_theme_stylebox_override("normal", box(Color("152f36"), Color("4d7270"), 10, 5))
	sheet_body.add_child(input)
	return input


func open_source() -> void:
	begin("source", "GitHub  /  Public repository")
	label(sheet_body, "Count pushed commits by one author on the default branch.\nEach UTC author date grows the grove once. Extra commits add visits.\nLocal work and unmerged branches do not count.", 14, PAPER)
	label(sheet_body, "Separate save  ·  Read only  ·  No token  ·  Checks every 10 minutes", 13, MINT)
	var repo := field("owner/repository", lab.profile.get("repo", ""))
	var author := field("GitHub username", lab.profile.get("author", ""))
	label(sheet_body, "Start date, inclusive (UTC)", 13, MUTED)
	var since := field("YYYY-MM-DD", lab.profile.get("since", Time.get_date_string_from_system(true)))
	error = label(sheet_body, lab.message, 13, GOLD)
	var actions := row(sheet_body)
	connect_btn = button(actions, "Sync GitHub", func():
		lab.connect_source({"repo": repo.text.strip_edges(), "author": author.text.strip_edges(), "since": since.text.strip_edges()}))
	connect_btn.disabled = not lab.pending.is_empty()
	button(actions, "Use offline Practice", lab.use_practice)
	sheet.reset_size()


func open_journal() -> void:
	var g: Grove = lab.grove
	begin("journal", "Field journal")
	var columns := row(sheet_body, 23)
	var left := stack(columns, 6)
	illustration = Card.new()
	illustration.clip_contents = true
	illustration.custom_minimum_size = Vector2(288, 144)
	left.add_child(illustration)
	record_title = label(left, "", 17, GOLD)
	record_date = label(left, "", 13, MUTED)
	var navigation := row(left, 5)
	button(navigation, "‹", turn.bind(-1))
	number = label(navigation, "", 14, PAPER)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.size_flags_horizontal = SIZE_EXPAND_FILL
	button(navigation, "›", turn.bind(1))
	play = button(navigation, "Replay", func(): lab.replay(history[cursor]))
	var filters := row(left)
	button(filters, "All discoveries", filter_cards.bind(false))
	button(filters, "Postcards", filter_cards.bind(true))
	filter_cards(only_cards)
	var right := stack(columns, 7)
	right.custom_minimum_size.x = 270
	label(right, "NEXT HABITAT", 12, MINT)
	var next := OptionButton.new()
	for item in ["Automatic rotation", "Daisies and butterflies", "Clover and bees", "Irises and dragonflies"]:
		next.add_item(item)
	next.select(g.next_habitat + 1)
	next.item_selected.connect(lab.choose_next)
	right.add_child(next)
	label(right, "Starts with the next five-day project.", 13, MUTED)
	label(right, "RESIDENTS", 12, MINT)
	for zone in Grove.ZONES:
		var line := row(right)
		label(line, TITLES[zone]).size_flags_horizontal = SIZE_EXPAND_FILL
		var options := OptionButton.new()
		line.add_child(options)
		options.custom_minimum_size.x = 133
		options.add_item("Latest" if g.unlocked(zone) else "Growing")
		for i in g.unlocked(zone):
			options.add_item(COLORS[zone][i])
		options.select(g.variants[zone] + 1)
		options.disabled = not g.unlocked(zone)
		options.item_selected.connect(lab.choose_variant.bind(zone))
	var motion := CheckBox.new()
	motion.text = "Reduce motion"
	motion.button_pressed = g.reduced_motion
	motion.toggled.connect(lab.set_reduced)
	right.add_child(motion)
	var wildlife := row(sheet_body, 22)
	label(wildlife, "WILDLIFE", 12, MINT).size_flags_horizontal = SIZE_EXPAND_FILL
	for day in lab.visitors.MILESTONES:
		var earned: bool = day in lab.visitors.unlocked
		var name_text: String = lab.visitors.MILESTONES[day]
		label(wildlife, "%s   ·   Day %d" % [name_text, day], 14, GOLD if earned else MUTED)
	var dates := row(sheet_body)
	var origin := "Simulated" if lab.profile.is_empty() else "GitHub · UTC"
	label(dates, "%s   /   %d days   ·   %d commits" % [origin, g.active_days(), g.commit_count()], 14, MINT).size_flags_horizontal = SIZE_EXPAND_FILL
	button(dates, "‹", turn_date.bind(-1))
	date_text = label(dates, "", 13)
	date_text.custom_minimum_size.x = 170
	date_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button(dates, "›", turn_date.bind(1))
	date_index = g.active_days() - 1
	turn_date(0)
	sheet.reset_size()


func turn_date(offset: int) -> void:
	var g: Grove = lab.grove
	if g.dates.is_empty():
		date_text.text = "No activity yet"
		return
	date_index = posmod(date_index + offset, g.active_days())
	var date: int = g.dates.keys()[date_index]
	var count := g.day_count(date)
	date_text.text = "%s   ·   %d %s" % [iso(date), count, "commit" if count == 1 else "commits"]


func filter_cards(postcards: bool) -> void:
	only_cards = postcards
	history = lab.grove.discoveries()
	if postcards:
		history = history.filter(func(card): return card.postcard)
	cursor = history.size() - 1
	turn(0)


func turn(offset: int) -> void:
	play.disabled = history.is_empty()
	if history.is_empty():
		illustration.set_art(lab.grove.habitat(), 0)
		illustration.modulate = Color("879f9f")
		record_title.text = "First postcard on day 30" if only_cards else "First discovery on day 5"
		record_date.text = "Preview  ·  Earned days can be weeks apart."
		number.text = "—"
		return
	cursor = posmod(cursor + offset, history.size())
	var card: Dictionary = history[cursor]
	illustration.modulate = Color.WHITE
	illustration.set_art(card.habitat, card.variant, card.earned)
	record_title.text = "%s %s  /  %s" % [COLORS[card.habitat][card.variant], TITLES[card.habitat].to_lower(), BEDS[card.habitat]]
	var kind := "Postcard" if card.postcard else "Discovery"
	if not card.postcard:
		for entry in history:
			if entry.earned >= card.earned:
				break
			if entry.habitat == card.habitat and entry.variant == card.variant:
				kind = "Return visit"
				break
	if card.reconstructed:
		kind = "Reconstructed"
	record_date.text = "%s  ·  Day %d  ·  %s" % [iso(card.day), card.earned, kind]
	number.text = "%d / %d" % [cursor + 1, history.size()]


func iso(day: int) -> String:
	var digits := str(day)
	return "%s-%s-%s" % [digits.left(4), digits.substr(4, 2), digits.right(2)]
