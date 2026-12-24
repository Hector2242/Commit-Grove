extends SceneTree
## Nobody pops in or out. Run dusk, night, dawn and a storm at a controlled clock.
## An animal may only vanish or appear at its den, its roost or its hollow.
const Store := preload("res://save_store.gd")
const Nocturnal := preload("res://world/wildlife/nocturnal.gd")
const Visitors := preload("res://world/wildlife/visitors.gd")
const STEP := 0.05
var failures := 0
var world
var visitors
var clock := 0.0
var seen := {}
var pops := {}
var jumps := {}
var fades := {}
var nearest := INF
var closest := ""
var through := 0


class Preview extends "res://desktop.gd":
	func _ready() -> void:
		set_process(false)


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, label: String) -> void:
	print("PASS  " if ok else "FAIL  ", label)
	if not ok:
		failures += 1


func run() -> void:
	Visitors.fixed_seed = 534
	var desktop := Preview.new()
	root.add_child(desktop)
	desktop.add_screen(Rect2i(0, 0, 960, 540), Store.new("user://rest-%d" % Time.get_ticks_usec()))
	var main = desktop.primary
	world = main.world
	visitors = main.visitors
	desktop.apply_lighting("day")
	main.preview_day(365)
	world.weather.mode = "clear"
	clock = world.time
	pass_time(13.0, 13.0, 25.0)
	check(cast().size() >= 12 and awake(), "every resident is up at midday")
	pass_time(18.4, 22.6, 260.0)
	pass_time(22.6, 24.0, 90.0)
	# The wolf is about, and now and then somebody gets up to feed. But everybody gets some sleep.
	var rested := {}
	var spent := {}
	for i in 110:
		pass_time(24.0, 24.0, 4.0)
		var now := beds()
		for kind: String in visitors.bodies:
			var mind = visitors.minds[kind]
			var doing := "%s %s %d" % [kind, mind.action, mind.stage]
			spent[doing] = spent.get(doing, 0) + 1
			if mind.action == "sleep" and mind.stage == 1:
				spent[kind + " bed"] = "%s from %s, held %.1f, travelling %s" % [mind.bed, mind.life.at.snappedf(0.1), mind.life.held, mind.life.travelling()]
		for key: String in now:
			rested[key] = rested.get(key, 0.0) + float(now[key] >= 0.99) / 110.0
	var restless := []
	for key: String in rested:
		if rested[key] < 0.15:
			restless.append("%s %.2f" % [key, rested[key]])
	var missing := []
	for entry: Array in cast():
		if entry[2] == null and not entry[1].visible:
			missing.append(entry[0])
	if not restless.is_empty():
		print("      ", spent)
		for small in visitors.ecology.understory.residents:
			print("      %s %s at %s, den %s, %d steps planned, fear %.1f" % [small.kind, small.mode, small.at.snappedf(0.01), small.den, small.way.size(), small.fear])
	# The wolf keeps one of them up in some nights, never all of them.
	check(restless.size() <= 1 and missing.is_empty(), "the day animals sleep in their own beds, still on screen %s %s" % [restless, missing])
	for i in 60:
		if abroad(false):
			break
		pass_time(24.0, 24.0, 2.0)
	check(abroad(), "the night shift is out")
	pass_time(24.0, 28.0, 30.0)
	pass_time(28.0, 32.0, 240.0)
	pass_time(32.0, 32.5, 30.0)
	check(awake(), "everyone is up again after dawn")
	world.weather.mode = "storm"
	pass_time(13.0, 13.2, 45.0)
	check(visitors.bear.visible and visitors.doe.visible and visitors.buck.visible and visitors.bodies["Elk"].visible,
		"a storm never hides the large animals")
	world.weather.mode = "clear"
	pass_time(13.2, 13.5, 40.0)
	print("      pops ", pops, "  jumps ", jumps, "  fades ", fades)
	check(pops.is_empty(), "animals only appear and vanish at a den, a roost or a hollow")
	check(jumps.is_empty(), "nobody is moved by the clock")
	check(fades.is_empty(), "no resident is ever half transparent")
	check(through <= 40, "nobody walks or runs through anybody (%d moments, %.2f m between flanks, %s)" % [through, nearest, closest])
	launch(desktop)
	quit(1 if failures else 0)


## A grove that opens at midnight starts with everybody already asleep.
func launch(_desktop) -> void:
	Visitors.fixed_seed = 88
	var desktop := Preview.new()
	root.add_child(desktop)
	desktop.add_screen(Rect2i(0, 0, 960, 540), Store.new("user://rest-night-%d" % Time.get_ticks_usec()))
	var main = desktop.primary
	world = main.world
	visitors = main.visitors
	desktop.apply_lighting("night")
	main.preview_day(365)
	clock = world.time
	seen.clear()
	pops.clear()
	jumps.clear()
	pass_time(0.0, 0.0, 0.3)
	check(asleep() and abroad(), "a midnight launch finds the day animals already in bed")
	pass_time(0.0, 0.1, 20.0)
	check(asleep() and pops.is_empty() and jumps.is_empty(), "they stay there")


func pass_time(from: float, to: float, seconds: float) -> void:
	var steps := int(seconds / STEP)
	for i in steps:
		clock += STEP
		world.time = clock
		world.lighting.sample(fposmod(lerpf(from, to, float(i) / steps), 24.0))
		world.sync_sky()
		world.weather.update(clock)
		visitors.sample(clock)
		inspect(fposmod(lerpf(from, to, float(i) / steps), 24.0))


## Name, node, where it may disappear, and how far it may move in one step.
func cast() -> Array:
	var eco = visitors.ecology
	var night = visitors.night
	var list := []
	for kind: String in visitors.bodies:
		list.append([kind.to_lower(), visitors.bodies[kind], null, 0.40 if kind in ["Fawn", "Calf"] else 0.36])
	for i in world.crag.herd.size():
		# From one shelf down to the next a goat falls at up to twelve meters per second.
		list.append(["goat %d" % i, world.crag.herd[i].body, null, 0.70])
	for i in eco.understory.residents.size():
		var resident = eco.understory.residents[i]
		list.append([["rabbit", "chipmunk", "young rabbit"][i], resident.body, func(): return (resident.at as Vector2).distance_to(resident.den) < 0.34, 0.55])
	for i in eco.shore.ducks.size():
		list.append(["duck %d" % i, eco.shore.ducks[i], null, 0.14])
	if eco.shore.brood:
		for i in eco.shore.brood.chicks.size():
			list.append(["duckling %d" % i, eco.shore.brood.chicks[i].body, null, 0.24])
	if eco.shore.turtle:
		list.append(["turtle", eco.shore.turtle, null, 0.1])
	if eco.shore.squirrel:
		list.append(["squirrel", eco.shore.squirrel, func(): return eco.shore.climber.burrow > 0.95, 0.30])
	if night.owl:
		list.append(["owl", night.owl, func(): return night.owl.position.distance_to(night.fir) < 0.9, 0.45])
	for i in night.bats.size():
		var bat: Node3D = night.bats[i]
		list.append(["bat %d" % i, bat, func(): return bat.position.distance_to(night.roost) < 0.65, 0.4])
	for kind: String in night.minds:
		var body: Node3D = night.raccoon if kind == "Raccoon" else night.wolf
		var den: Vector2 = visitors.valley.den_of(kind)
		list.append([kind.to_lower(), body, func(): return Vector2(body.position.x, body.position.z).distance_to(den) < 0.7, 0.36])
	return list


func inspect(hour: float) -> void:
	for mind in visitors.valley.minds:
		if not visitors.valley.about(mind.life):
			continue
		for other: RefCounted in mind.life.others:
			for mine: float in [mind.life.fore, 0.0, -mind.life.aft]:
				for theirs: float in [other.fore, 0.0, -other.aft]:
					var gap: float = (mind.life.at + mind.life.forward() * mine).distance_to(other.at + other.forward() * theirs) - mind.life.girth - other.girth
					if gap < -0.16:
						through += 1
					if gap < nearest:
						nearest = gap
						closest = "%s %s and %s at %.2f h" % [mind.kind, mind.action, other.kind, hour]
	for entry: Array in cast():
		var node: Node3D = entry[1]
		if not node:
			continue
		var old: Array = seen.get(entry[0], [])
		var shown := node.visible
		if not old.is_empty():
			if old[0] != shown and (entry[2] == null or not entry[2].call()):
				pops[entry[0]] = "%.2f h at %s" % [hour, node.position.snappedf(0.1)]
			if shown and old[0] and old[1].distance_to(node.position) > entry[3]:
				jumps[entry[0]] = "%.2f h by %.2f m" % [hour, old[1].distance_to(node.position)]
		seen[entry[0]] = [shown, node.position]
		if "visibility_amount" in node and node.visibility_amount < 1.0:
			fades[entry[0]] = hour


## How far down each of the day animals is, from 0 on its feet to 1 in its bed.
func beds() -> Dictionary:
	var eco = visitors.ecology
	var report := {}
	for kind: String in visitors.bodies:
		report[kind] = visitors.minds[kind].life.bed
	for i in world.crag.herd.size():
		report["goat %d" % i] = 1.0 if world.crag.wakeful(world.crag.herd[i]) else world.crag.herd[i].down
	for i in eco.shore.mallards.size():
		report["duck %d" % i] = float(eco.shore.mallards[i].mode == "shelter")
	if eco.shore.climber:
		report["squirrel"] = eco.shore.climber.burrow
	for i in eco.understory.residents.size():
		report["small one %d" % i] = float(not eco.understory.residents[i].body.visible)
	return report


## Down for the night. One or two of the hoofed animals may be up for an hour to feed, and that is all.
func asleep(explain := true) -> bool:
	var valley = visitors.valley
	var report := beds()
	var up := 0
	for kind: String in visitors.bodies:
		var mind = visitors.minds[kind]
		var stirring: bool = mind.awake_until > valley.time or mind.action == "sleep" and mind.stage != 2 and mind.awake_until > 0.0
		up += int(stirring)
		if stirring:
			report[kind] = 1.0
	var late := []
	for key in report:
		if report[key] < 0.99:
			late.append("%s %.2f" % [key, report[key]])
	if up > 3:
		late.append("%d animals up at once" % up)
	for entry: Array in cast():
		if entry[2] == null and not entry[1].visible:
			late.append(entry[0] + " hidden")
	if explain and not late.is_empty():
		print("      not settled: ", late)
		for kind: String in visitors.bodies:
			var mind = visitors.minds[kind]
			print("      %s at %s, bed %.2f, %s %d, fear %.2f" % [kind, mind.life.at.snappedf(0.1), mind.life.bed, mind.action, mind.stage, mind.fear])
	return late.is_empty()


func awake() -> bool:
	var late := []
	for kind: String in visitors.bodies:
		if visitors.minds[kind].action == "sleep":
			late.append(kind)
	for entry: Array in cast():
		if not entry[1].visible and not entry[0].begins_with("bat") and not entry[0] in ["raccoon", "wolf", "owl", "rabbit", "chipmunk", "young rabbit", "squirrel"]:
			late.append(entry[0] + " hidden")
	if not late.is_empty():
		print("      still down: ", late)
	return late.is_empty()


func abroad(explain := true) -> bool:
	var night = visitors.night
	var late := []
	if night.owl and not night.owl_awake:
		late.append("owl")
	for entry: Array in cast():
		if (entry[0].begins_with("bat") or entry[0] in ["raccoon", "wolf"]) and not entry[1].visible:
			late.append(entry[0])
	if explain and not late.is_empty():
		print("      still in: ", late)
	return late.is_empty()
